-- Shapeshift mana HUD: while you're in a form that costs mana to enter, shows
-- whether you have enough mana to drop out, heal, and shift straight back.
--
-- The fill stays the stock mana blue and the label (gold, like stock text)
-- says what you can afford: "Rejuv", "Rejuv or Touch", "Rejuv + Touch". Gold
-- notches mark where each starts. When you can't afford even Rejuvenation
-- plus the form, the fill dims to slate and the label says "Stay in form" in
-- red: the one state that's meant to catch your eye.
--
-- Costs come from the game (C_Spell.GetSpellPowerCost by name, so the highest
-- rank you know, and talents like Natural Shapeshifter are already applied).
-- It doesn't count mana regen, so it errs on the safe side.
--
-- In combat the client hands addons your current mana as a "secret value": it
-- can be displayed but not compared. So the tier isn't worked out in Lua.
-- Instead the thresholds (from spell costs and max mana, which aren't secret)
-- go into curves, and the game evaluates them against your mana with
-- UnitPowerPercent: one color curve for the bar, and one 0/1 curve per label
-- for its alpha, so only the matching label shows. The bar and widgets all
-- accept secret values. Out of combat the same path works with plain numbers.
--
-- /swh hud toggles it, /swh hud move drags it (out of combat), /swh hud reset
-- puts it back, /swh hud scale N resizes it. Like the fun bar, it only takes
-- the mouse while being moved.
--
-- Looks: sized like the stock player mana bar (124x10) in a rounded bronze
-- frame, label underneath, so it sits naturally under the player frame.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local DEFAULT_X, DEFAULT_Y = 0, -170
local WIDTH, HEIGHT = 124, 10      -- the bar itself; same as the stock player mana bar
local INSET = 3                    -- frame thickness around the bar
local MIN_SCALE, MAX_SCALE = 0.5, 3
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local BRONZE = { 0.80, 0.52, 0.22 }
local BACKGROUND = { 0.10, 0.08, 0.06, 0.9 }

local MANA_BLUE = { 0.18, 0.44, 0.85 }   -- close to the stock mana bar
local SLATE = { 0.33, 0.37, 0.43 }
local GOLD = { 1.00, 0.82, 0.00 }        -- GameFontNormal's gold
local NOTCH = { 0.85, 0.72, 0.40, 0.55 }   -- muted gold, half see-through
local SOFT_RED = { 1.00, 0.38, 0.32 }

-- fill = bar color, text = label color. The "touch" label is set in
-- UpdateCurves, since it depends on whether you know Rejuvenation.
local TIERS = {
    none  = { label = "Stay in form", fill = SLATE, text = SOFT_RED },
    rejuv = { label = "Rejuv", fill = MANA_BLUE, text = GOLD },
    touch = { label = "Healing Touch", fill = MANA_BLUE, text = GOLD },
    both  = { label = "Rejuv + Touch", fill = MANA_BLUE, text = GOLD },
}
local REJUV, TOUCH = "Rejuvenation", "Healing Touch"

local TIER_ORDER = { "none", "rejuv", "touch", "both" }

local root, bar, ticks, moveLabel
local labels = {}
local moving, dragging = false, false
local lastTier = "hidden"
local colorCurve, alphaCurves, curveKey

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function Settings()
    return ns.db and ns.db.hud
end

-- Mana cost of a spell (by name or ID), or nil if unknown / not castable.
local function ManaCost(spell)
    if not spell or not (C_Spell and C_Spell.GetSpellPowerCost) then return nil end
    local ok, costs = pcall(C_Spell.GetSpellPowerCost, spell)
    if not ok or type(costs) ~= "table" or #costs == 0 then return nil end
    for _, info in ipairs(costs) do
        if info.type == MANA and (not info.requiredAuraID or info.requiredAuraID == 0 or info.hasRequiredAura) then
            local cost = info.minCost or info.cost
            if IsSecret(cost) then return nil end
            return cost
        end
    end
    return 0
end

local function KnownCost(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if not ok or not info then return nil end
    end
    return ManaCost(name)
end

-- The form you're in and what it costs to get back into it, or nil when
-- you're in caster form or the form costs no mana.
local function FormCost()
    local index = GetShapeshiftForm()
    if not index or index == 0 then return nil end
    local _, _, _, spellID = GetShapeshiftFormInfo(index)
    local cost = spellID and ManaCost(spellID)
    if not cost or cost <= 0 then return nil end
    return cost
end

local function BaseOffset()
    local pos = Settings() and Settings().pos
    if pos then return pos.x, pos.y end
    return DEFAULT_X, DEFAULT_Y
end

local function Scale()
    return Settings() and Settings().scale or 1
end

-- Positions are saved in screen (UIParent) units; SetPoint offsets are in the
-- frame's own scale, so divide.
local function PlaceAtBase()
    local x, y = BaseOffset()
    local scale = Scale()
    root:SetScale(scale)
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", x / scale, y / scale)
end

local function Build()
    root = CreateFrame("Frame", "SwingHiderManaHud", UIParent, "BackdropTemplate")
    root:SetSize(WIDTH + INSET * 2, HEIGHT + INSET * 2)
    root:SetFrameStrata("MEDIUM")
    root:EnableMouse(false)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:Hide()
    PlaceAtBase()

    -- Rounded bronze frame and dark background, like the stock bars.
    if root.SetBackdrop then
        root:SetBackdrop({
            bgFile = WHITE, edgeFile = BORDER, edgeSize = 8,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        root:SetBackdropColor(BACKGROUND[1], BACKGROUND[2], BACKGROUND[3], BACKGROUND[4])
        root:SetBackdropBorderColor(BRONZE[1], BRONZE[2], BRONZE[3])
    end

    bar = CreateFrame("StatusBar", nil, root)
    bar:SetPoint("TOPLEFT", INSET, -INSET)
    bar:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    bar:SetStatusBarTexture(BAR_TEXTURE)
    bar:SetMinMaxValues(0, 1)

    -- Tick marks where each tier starts.
    ticks = {}
    for _, key in ipairs({ "rejuv", "touch", "both" }) do
        local tick = bar:CreateTexture(nil, "OVERLAY")
        tick:SetTexture(WHITE)
        tick:SetSize(1, HEIGHT - 4)   -- thin, and short of the bar's top and bottom edges
        tick:SetVertexColor(NOTCH[1], NOTCH[2], NOTCH[3], NOTCH[4])
        tick:Hide()
        ticks[key] = tick
    end

    -- One label per tier in the same spot; curves set which one is visible.
    for _, key in ipairs(TIER_ORDER) do
        local tier = TIERS[key]
        local fs = root:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOP", root, "BOTTOM", 0, -1)
        fs:SetText(tier.label)
        fs:SetTextColor(tier.text[1], tier.text[2], tier.text[3])
        fs:SetAlpha(0)
        labels[key] = fs
    end

    moveLabel = root:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    moveLabel:SetPoint("BOTTOM", root, "TOP", 0, 2)
    moveLabel:SetText("Mana HUD: drag me, /swh hud move to lock")
    moveLabel:Hide()
end

local function TierAt(mana, needRejuv, needTouch, needBoth)
    if needBoth and mana >= needBoth then return "both" end
    if needTouch and mana >= needTouch then return "touch" end
    if needRejuv and mana >= needRejuv then return "rejuv" end
    return "none"
end

-- Rebuild the curves when max mana or any cost changes. Each tier's range is a
-- pair of points (start, just before the next start) on a linear curve, so the
-- value is flat inside a range and jumps at each threshold.
local function UpdateCurves(maxMana, needRejuv, needTouch, needBoth)
    local key = table.concat({ maxMana, needRejuv or "-", needTouch or "-", needBoth or "-" }, ":")
    if key == curveKey then return end
    curveKey = key

    local step = 0.25 / maxMana   -- a quarter mana: tiers switch between whole mana values
    local raw = { 0 }
    for _, need in ipairs({ needRejuv or false, needTouch or false, needBoth or false }) do
        if need and need > 0 and need <= maxMana then raw[#raw + 1] = need / maxMana end
    end
    table.sort(raw)
    local starts = {}
    for _, x in ipairs(raw) do
        if #starts == 0 or x - starts[#starts] > step * 2 then starts[#starts + 1] = x end
    end

    colorCurve = C_CurveUtil.CreateColorCurve()
    colorCurve:SetType(Enum.LuaCurveType.Linear)
    alphaCurves = {}
    for _, tierKey in ipairs(TIER_ORDER) do
        alphaCurves[tierKey] = C_CurveUtil.CreateCurve()
        alphaCurves[tierKey]:SetType(Enum.LuaCurveType.Linear)
    end

    -- At the Healing Touch tier you can also afford Rejuvenation, if you know it.
    labels.touch:SetText((needRejuv and needTouch and needRejuv <= needTouch) and "Rejuv or Touch" or "Healing Touch")

    for i, x in ipairs(starts) do
        local endX = starts[i + 1] and (starts[i + 1] - step) or 1
        local tierKey = TierAt(x * maxMana + 0.5, needRejuv, needTouch, needBoth)
        local fill = TIERS[tierKey].fill
        local color = CreateColor(fill[1], fill[2], fill[3], 1)
        for _, px in ipairs(endX > x and { x, endX } or { x }) do
            colorCurve:AddPoint(px, color)
            for _, k in ipairs(TIER_ORDER) do
                alphaCurves[k]:AddPoint(px, k == tierKey and 1 or 0)
            end
        end
    end
end

local function PlaceTick(tick, needed, maxMana)
    if not needed or needed > maxMana then
        tick:Hide()
        return
    end
    tick:ClearAllPoints()
    tick:SetPoint("CENTER", bar, "LEFT", (needed / maxMana) * WIDTH, 0)
    tick:Show()
end

local function Update()
    local settings = Settings()
    local formCost = FormCost()
    if moving then
        formCost = formCost or 0
    elseif not settings or settings.enabled == false or not formCost then
        root:Hide()
        lastTier = "hidden"
        return
    end
    root:Show()
    moveLabel:SetShown(moving)

    local maxMana = UnitPowerMax("player", MANA)
    if IsSecret(maxMana) or not maxMana or maxMana <= 0
            or not (C_CurveUtil and UnitPowerPercent and CreateColor) then
        -- Never expected for the player's own max mana; show nothing rather than guess.
        bar:SetValue(0)
        for _, fs in pairs(labels) do fs:SetAlpha(0) end
        for _, tick in pairs(ticks) do tick:Hide() end
        lastTier = "unknown"
        return
    end

    local rejuv, touch = KnownCost(REJUV), KnownCost(TOUCH)
    local needRejuv = rejuv and rejuv + formCost
    local needTouch = touch and touch + formCost
    local needBoth = rejuv and touch and rejuv + touch + formCost
    UpdateCurves(maxMana, needRejuv, needTouch, needBoth)

    -- These may be secret in combat; the widgets accept them as-is.
    local mana = UnitPower("player", MANA)
    bar:SetMinMaxValues(0, maxMana)
    bar:SetValue(mana)
    bar:SetStatusBarColor(UnitPowerPercent("player", MANA, false, colorCurve):GetRGBA())
    for _, key in ipairs(TIER_ORDER) do
        labels[key]:SetAlpha(UnitPowerPercent("player", MANA, false, alphaCurves[key]))
    end
    lastTier = IsSecret(mana) and "secret" or TierAt(mana, needRejuv, needTouch, needBoth)

    PlaceTick(ticks.rejuv, needRejuv, maxMana)
    PlaceTick(ticks.touch, needTouch, maxMana)
    PlaceTick(ticks.both, needBoth, maxMana)
end

local function SavePosition()
    dragging = false
    root:StopMovingOrSizing()
    pcall(root.SetUserPlaced, root, false)
    local cx, cy = root:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (cx and ux) then return end
    local scale = root:GetScale()
    Settings().pos = { x = math.floor(cx * scale - ux + 0.5), y = math.floor(cy * scale - uy + 0.5) }
    PlaceAtBase()
end

local function SetMoving(on)
    if not on and dragging then SavePosition() end
    moving = on
    root:EnableMouse(on)
    Update()
end

Build()
root:SetScript("OnDragStart", function(self)
    if not moving then return end
    dragging = true
    self:StartMoving()
end)
root:SetScript("OnDragStop", function()
    if dragging then SavePosition() end
end)

-- Called from SwingHider.lua once saved settings are loaded.
function ns.HudLoaded()
    ns.db.hud = ns.db.hud or {}
    PlaceAtBase()
    Update()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" and moving then
        SetMoving(false)
        print("SwingHider: combat started, mana HUD locked where it was.")
    end
    Update()
end)
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
events:RegisterUnitEvent("UNIT_MAXPOWER", "player")
events:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")

-- /swh hud [move|reset|on|off|scale N]
function ns.HudCommand(arg)
    local settings = Settings()
    if not settings then return end
    local scaleArg = arg:match("^scale%s*(.*)$")
    if scaleArg then
        local n = tonumber(scaleArg)
        if not n then
            print(("SwingHider: mana HUD scale is %.2f. Use /swh hud scale 1.2 (%.1f to %.1f)."):format(Scale(), MIN_SCALE, MAX_SCALE))
            return
        end
        settings.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, n))
        PlaceAtBase()
        print(("SwingHider: mana HUD scale set to %.2f."):format(settings.scale))
        return
    end
    if arg == "move" then
        if moving then
            SetMoving(false)
            print("SwingHider: mana HUD locked. Position saved.")
        elseif InCombatLockdown() or UnitAffectingCombat("player") then
            print("SwingHider: can't move the mana HUD in combat. Try again after the fight.")
        else
            SetMoving(true)
            print("SwingHider: mana HUD unlocked. Drag it, then type /swh hud move to lock it.")
        end
        return
    elseif arg == "reset" then
        settings.pos, settings.scale = nil, nil
        PlaceAtBase()
        print("SwingHider: mana HUD is back in its default spot and size.")
        return
    elseif arg == "on" then
        settings.enabled = true
    elseif arg == "off" then
        settings.enabled = false
    else
        settings.enabled = settings.enabled == false
    end
    print(("SwingHider: mana HUD %s."):format(settings.enabled == false and "|cffff0000off|r" or "|cff00ff00on|r"))
    Update()
end

function ns.HudStatus()
    local x, y = BaseOffset()
    return ("tier=%s enabled=%s shown=%s formCost=%s rejuv=%s touch=%s pos=%d,%d scale=%.2f"):format(
        lastTier, tostring(not (Settings() and Settings().enabled == false)), tostring(root:IsShown()),
        tostring(FormCost()), tostring(KnownCost(REJUV)), tostring(KnownCost(TOUCH)), x, y, Scale())
end
