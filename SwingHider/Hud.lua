-- Shapeshift mana HUD: while you're in a form that costs mana to enter, shows
-- whether you have enough mana to drop out, heal, and shift straight back.
--
-- Gold notches mark what you can afford: Rejuv, Healing Touch, or both. When
-- you can't afford even Rejuvenation plus the form, our own bar dims: the one
-- state that's meant to catch your eye. /swh hud text adds a label saying the
-- same ("Rejuv", "Rejuv or Touch", "Rejuv + Touch", "Stay in form" in red);
-- it's off by default. The options panel (Options.lua) also turns notches,
-- dimming and hover numbers off, and puts the label on or below the bar.
--
-- Where it draws (a "host"):
--   frame  Cat/Bear (power is Energy/Rage): our own mana bar as a third bar on
--          the player frame, under the power bar, with the stock frame art
--          that has room for it (the same trick as Leatrix Plus's "Show druid
--          power bar", which this replaces). Hover it for your mana
--          numbers.
--   stock  Travel/Aquatic/Moonkin/Tree (power stays mana): notches and label
--          over the stock mana bar. Blizzard's bar isn't recolored. A label on
--          the bar steps aside while the game shows its own numbers there.
--   float  /swh hud float, or no player frame to dock to: the standalone bar
--          you can drag (/swh hud move) and size (/swh hud scale N).
--
-- Costs come from the game (C_Spell.GetSpellPowerCost by name, so the highest
-- rank you know, and talents like Natural Shapeshifter are already applied).
-- It doesn't count mana regen, so it errs on the safe side.
--
-- In combat the client hands addons your current mana as a "secret value": it
-- can be displayed but not compared. So the tier isn't worked out in Lua.
-- Instead the thresholds (from spell costs and max mana, which aren't secret)
-- go into curves, and the game evaluates them against your mana with
-- UnitPowerPercent: a color curve for the bar, and one 0/1 curve per label
-- for its alpha, so only the matching label shows. The bar and widgets all
-- accept secret values. Out of combat the same path works with plain numbers.
--
-- Taint: the docked bars are our own frames parented to PlayerFrame; nothing
-- anchors Blizzard frames to them. The only Blizzard objects touched are
-- textures (the frame art and the mana bar's mask), which have no layout or
-- protection, and PlayerFrame_ToPlayerArt is hooked with hooksecurefunc so we
-- can reapply the art after Blizzard resets it.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local DEFAULT_X, DEFAULT_Y = 0, -170
local WIDTH, HEIGHT = 124, 10      -- the floating bar; same as the stock player mana bar
local INSET = 3                    -- frame thickness around the floating bar
local MIN_SCALE, MAX_SCALE = 0.5, 3
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local BRONZE = { 0.80, 0.52, 0.22 }
local BACKGROUND = { 0.10, 0.08, 0.06, 0.9 }
-- The player frame's own mana bar art, for the docked bar.
local DOCK_FILL = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana"
local DOCK_MASK = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask"
local MANA_MASK_THIRD_BAR = "Unit_BarMask"   -- the mana bar's mask when a third bar sits under it

local MANA_BLUE = { 0.18, 0.44, 0.85 }   -- close to the stock mana bar (floating bar's plain texture)
local SLATE = { 0.33, 0.37, 0.43 }
local AS_IS = { 1, 1, 1 }                -- docked bar: the atlas is already mana blue
local DOCK_DIM = { 0.42, 0.44, 0.50 }    -- docked bar, tinted toward slate
local GOLD = { 1.00, 0.82, 0.00 }        -- GameFontNormal's gold
local NOTCH = { 0.85, 0.72, 0.40, 0.55 } -- muted gold, half see-through
local SOFT_RED = { 1.00, 0.38, 0.32 }

-- fill = floating bar color, dock = docked bar tint, text = label color. The
-- "touch" label is set in UpdateCurves, since it depends on whether you know
-- Rejuvenation.
local TIERS = {
    none  = { label = "Stay in form",  fill = SLATE,     dock = DOCK_DIM, text = SOFT_RED },
    rejuv = { label = "Rejuv",         fill = MANA_BLUE, dock = AS_IS,    text = GOLD },
    touch = { label = "Healing Touch", fill = MANA_BLUE, dock = AS_IS,    text = GOLD },
    both  = { label = "Rejuv + Touch", fill = MANA_BLUE, dock = AS_IS,    text = GOLD },
}
local REJUV, TOUCH = "Rejuvenation", "Healing Touch"

local TIER_ORDER = { "none", "rejuv", "touch", "both" }
local HOST_ORDER = { "float", "frame", "stock" }

-- hosts[key] = { frame (shown/hidden), bar (StatusBar we drive, or nil),
-- tickParent, ticks, labelsFrame, labels, style ("fill"/"dock"), Width() }
local hosts = {}
local root, moveLabel                     -- the floating host's frame and its "drag me" hint
local moving, dragging = false, false
local activeHost
local lastTier = "hidden"
local lastPowerIsMana = true
local artOn = false
local hoverFrame, hoverStock = false, false
local warnedLeatrix = false
local colorCurves, alphaCurves, curveKey
local RefreshLabels   -- defined below the hosts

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

-- Whether your main power is mana (Travel, Moonkin...) rather than Energy or
-- Rage. A secret read keeps the last answer.
local function PowerIsMana()
    local pt = UnitPowerType and UnitPowerType("player")
    if pt ~= nil and not IsSecret(pt) then lastPowerIsMana = (pt == MANA) end
    return lastPowerIsMana
end

-- The stock player frame's mana bar, if the frame is the one we know how to
-- dock to, else nil.
local function DockManaBar()
    if not (PlayerFrame and PlayerFrame.PlayerFrameContainer and PlayerFrame_GetManaBar) then return nil end
    local container = PlayerFrame.PlayerFrameContainer
    if not (container.FrameTexture and container.AlternatePowerFrameTexture) then return nil end
    local ok, manaBar = pcall(PlayerFrame_GetManaBar)
    if ok and manaBar and manaBar.ManaBarMask then return manaBar end
end

-- Docking is on and there's a visible player frame to dock to.
local function CanDock()
    local settings = Settings()
    if settings and settings.float then return nil end
    local manaBar = DockManaBar()
    if manaBar and PlayerFrame:IsVisible() then return manaBar end
end

local function AtlasSize()
    return TextureKitConstants and TextureKitConstants.UseAtlasSize
end

-- Swap the player frame art to the version with room for a third bar, or back.
local function SetDockArt(on)
    if on == artOn then return end
    local manaBar = DockManaBar()
    if not manaBar then
        artOn = false
        return
    end
    if on and (PlayerFrame.state == "vehicle" or PlayerFrame.activeAlternatePowerBar or UNIT_FRAME_SHOW_HEALTH_ONLY) then
        return
    end
    local container = PlayerFrame.PlayerFrameContainer
    container.FrameTexture:SetShown(not on)
    container.AlternatePowerFrameTexture:SetShown(on)
    manaBar.ManaBarMask:SetAtlas(on and MANA_MASK_THIRD_BAR or DOCK_MASK, AtlasSize())
    artOn = on
end

local function MakeTicks(parent, height)
    local ticks = {}
    for _, key in ipairs({ "rejuv", "touch", "both" }) do
        local tick = parent:CreateTexture(nil, "OVERLAY")
        tick:SetTexture(WHITE)
        tick:SetSize(1, height - 4)   -- thin, and short of the bar's top and bottom edges
        tick:SetVertexColor(NOTCH[1], NOTCH[2], NOTCH[3], NOTCH[4])
        tick:Hide()
        ticks[key] = tick
    end
    return ticks
end

local function TextBelow()
    return Settings() and Settings().textPos == "below"
end

-- Put a host's labels on its bar or just below it (the textPos setting).
-- On the bar they use the stock bar-text font; below, the small gold one.
local function PlaceLabels(host)
    local below = TextBelow()
    local font = below and GameFontNormalSmall or TextStatusBarText
    for _, fs in pairs(host.labels) do
        fs:ClearAllPoints()
        if below then
            fs:SetPoint("TOP", host.belowAnchor, "BOTTOM", 0, host.belowGap)
        else
            fs:SetPoint("CENTER", host.tickParent, "CENTER", 0, 0)
        end
        if font then fs:SetFontObject(font) end
    end
end

-- One label per tier in the same spot, on their own frame above the bar; the
-- curves set which one is visible. belowAnchor/belowGap: where "below the
-- bar" is for this host.
local function MakeLabels(host, parent, belowAnchor, belowGap)
    local labelsFrame = CreateFrame("Frame", nil, parent)
    labelsFrame:SetAllPoints(parent)
    labelsFrame:SetFrameLevel(parent:GetFrameLevel() + 3)
    host.labelsFrame, host.labels = labelsFrame, {}
    host.belowAnchor, host.belowGap = belowAnchor, belowGap
    for _, key in ipairs(TIER_ORDER) do
        local tier = TIERS[key]
        local fs = labelsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetText(tier.label)
        fs:SetTextColor(tier.text[1], tier.text[2], tier.text[3])
        fs:SetAlpha(0)
        host.labels[key] = fs
    end
    PlaceLabels(host)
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

-- The standalone bar: rounded bronze frame, label underneath.
local function BuildFloat()
    root = CreateFrame("Frame", "SwingHiderManaHud", UIParent, "BackdropTemplate")
    root:SetSize(WIDTH + INSET * 2, HEIGHT + INSET * 2)
    root:SetFrameStrata("MEDIUM")
    root:EnableMouse(false)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:Hide()
    PlaceAtBase()

    if root.SetBackdrop then
        root:SetBackdrop({
            bgFile = WHITE, edgeFile = BORDER, edgeSize = 8,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        root:SetBackdropColor(BACKGROUND[1], BACKGROUND[2], BACKGROUND[3], BACKGROUND[4])
        root:SetBackdropBorderColor(BRONZE[1], BRONZE[2], BRONZE[3])
    end

    local bar = CreateFrame("StatusBar", nil, root)
    bar:SetPoint("TOPLEFT", INSET, -INSET)
    bar:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    bar:SetStatusBarTexture(BAR_TEXTURE)
    bar:SetMinMaxValues(0, 1)

    local host = { frame = root, bar = bar, tickParent = bar, style = "fill" }
    host.ticks = MakeTicks(bar, HEIGHT)
    host.Width = function() return WIDTH end
    MakeLabels(host, root, root, -1)
    hosts.float = host

    moveLabel = root:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    moveLabel:SetPoint("BOTTOM", root, "TOP", 0, 2)
    moveLabel:SetText("Mana HUD: drag me, /swh hud move to lock")
    moveLabel:Hide()

    root:SetScript("OnDragStart", function(self)
        if not moving then return end
        dragging = true
        self:StartMoving()
    end)
end

local function ShowNumbers(host)
    host.numbers:SetFormattedText("%s / %s", UnitPower("player", MANA), UnitPowerMax("player", MANA))
end

-- Our mana bar as a third bar on the player frame, under its power bar.
local function BuildFrame(manaBar)
    local bar = CreateFrame("StatusBar", "SwingHiderManaHudDocked", PlayerFrame)
    bar:SetPoint("TOPLEFT", manaBar, "BOTTOMLEFT", 0, -1)
    bar:SetFrameLevel(manaBar:GetFrameLevel() + 1)
    bar:SetStatusBarTexture(DOCK_FILL)
    bar:SetMinMaxValues(0, 1)
    bar:Hide()

    -- Mask the fill so it fits the frame art, like the stock bar.
    local fill = bar:GetStatusBarTexture()
    if fill then
        fill:SetTexelSnappingBias(0)
        fill:SetSnapToPixelGrid(false)
        local mask = bar:CreateMaskTexture()
        mask:SetAtlas(DOCK_MASK, AtlasSize())
        mask:SetPoint("TOPLEFT", -2, 2)
        fill:AddMaskTexture(mask)
    end

    local host = { frame = bar, bar = bar, tickParent = bar, style = "dock" }
    host.ticks = MakeTicks(bar, manaBar:GetHeight() > 0 and manaBar:GetHeight() or HEIGHT)
    host.Width = function() return bar:GetWidth() end
    MakeLabels(host, bar, bar, -4)   -- below: clear of the frame art's rim

    -- Hover: the label steps aside for your mana numbers. Clicks still go to
    -- the player frame.
    local numbersFrame = CreateFrame("Frame", nil, bar)
    numbersFrame:SetAllPoints(bar)
    numbersFrame:SetFrameLevel(bar:GetFrameLevel() + 3)
    host.numbers = numbersFrame:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
    host.numbers:SetPoint("CENTER", bar, "CENTER", 0, 0)
    host.numbers:Hide()
    bar:SetMouseMotionEnabled(true)
    bar:SetMouseClickEnabled(false)
    bar:SetScript("OnEnter", function()
        if Settings() and Settings().hoverNumbers == false then return end
        hoverFrame = true
        RefreshLabels()
        ShowNumbers(host)
        host.numbers:Show()
    end)
    bar:SetScript("OnLeave", function()
        if not hoverFrame then return end
        hoverFrame = false
        host.numbers:Hide()
        RefreshLabels()
    end)
    hosts.frame = host
end

-- Notches and label over the stock mana bar. Our own frame above it; the
-- stock bar itself isn't changed.
local function BuildStock(manaBar)
    local overlay = CreateFrame("Frame", nil, PlayerFrame)
    overlay:SetAllPoints(manaBar)
    overlay:SetFrameLevel(manaBar:GetFrameLevel() + 2)
    overlay:Hide()
    local host = { frame = overlay, tickParent = overlay, style = "fill" }
    host.ticks = MakeTicks(overlay, manaBar:GetHeight() > 0 and manaBar:GetHeight() or HEIGHT)
    host.Width = function() return manaBar:GetWidth() end
    MakeLabels(host, overlay, overlay, -4)
    -- The stock bar shows its numbers on hover (or always, per Status Text).
    manaBar:HookScript("OnEnter", function()
        hoverStock = true
        RefreshLabels()
    end)
    manaBar:HookScript("OnLeave", function()
        hoverStock = false
        RefreshLabels()
    end)
    hosts.stock = host
end

-- Whether the game is drawing its own numbers on the stock mana bar.
function ns.HudStockTextShown()
    if hoverStock then return true end
    local get = C_CVar and C_CVar.GetCVar
    local mode = get and get("statusTextDisplay")
    if not mode then mode = (get and get("statusText") == "1") and "NUMERIC" or "NONE" end
    return mode ~= "NONE"
end

-- The label shows only with /swh hud text on (off by default), and steps
-- aside for mana numbers: ours on hover, or the game's on the stock bar.
function RefreshLabels()
    local on = Settings() and Settings().text and true or false
    local onBar = not TextBelow()
    for key, host in pairs(hosts) do
        local show = on
        if onBar and key == "frame" and hoverFrame then show = false end
        if onBar and key == "stock" and ns.HudStockTextShown() then show = false end
        host.labelsFrame:SetShown(show)
    end
end

local function TierAt(mana, needRejuv, needTouch, needBoth)
    if needBoth and mana >= needBoth then return "both" end
    if needTouch and mana >= needTouch then return "touch" end
    if needRejuv and mana >= needRejuv then return "rejuv" end
    return "none"
end

local function SetTouchLabel(text)
    for _, host in pairs(hosts) do host.labels.touch:SetText(text) end
end

-- Rebuild the curves when max mana or any cost changes. Each tier's range is a
-- pair of points (start, just before the next start) on a linear curve, so the
-- value is flat inside a range and jumps at each threshold.
local function UpdateCurves(maxMana, needRejuv, needTouch, needBoth)
    -- At the Healing Touch tier you can also afford Rejuvenation, if you know it.
    SetTouchLabel((needRejuv and needTouch and needRejuv <= needTouch) and "Rejuv or Touch" or "Healing Touch")

    local dim = Settings().dim ~= false
    local key = table.concat({ maxMana, needRejuv or "-", needTouch or "-", needBoth or "-", tostring(dim) }, ":")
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

    colorCurves = {}
    for _, style in ipairs({ "fill", "dock" }) do
        colorCurves[style] = C_CurveUtil.CreateColorCurve()
        colorCurves[style]:SetType(Enum.LuaCurveType.Linear)
    end
    alphaCurves = {}
    for _, tierKey in ipairs(TIER_ORDER) do
        alphaCurves[tierKey] = C_CurveUtil.CreateCurve()
        alphaCurves[tierKey]:SetType(Enum.LuaCurveType.Linear)
    end

    for i, x in ipairs(starts) do
        local endX = starts[i + 1] and (starts[i + 1] - step) or 1
        local tier = TierAt(x * maxMana + 0.5, needRejuv, needTouch, needBoth)
        for _, px in ipairs(endX > x and { x, endX } or { x }) do
            for style, curve in pairs(colorCurves) do
                -- With dimming off, "can't shift back" keeps the normal fill.
                local c = TIERS[(tier == "none" and not dim) and "rejuv" or tier][style]
                curve:AddPoint(px, CreateColor(c[1], c[2], c[3], 1))
            end
            for _, k in ipairs(TIER_ORDER) do
                alphaCurves[k]:AddPoint(px, k == tier and 1 or 0)
            end
        end
    end
end

local function PlaceTick(host, key, needed, maxMana)
    local tick = host.ticks[key]
    if not needed or needed > maxMana or Settings().ticks == false then
        tick:Hide()
        return
    end
    tick:ClearAllPoints()
    tick:SetPoint("CENTER", host.tickParent, "LEFT", (needed / maxMana) * host.Width(), 0)
    tick:Show()
end

-- Which host to draw on right now, or nil for none. Builds docked hosts on
-- first use.
local function PickHost(formCost)
    if moving then return "float" end
    local settings = Settings()
    if not settings or settings.enabled == false or not formCost then return nil end
    local manaBar = CanDock()
    if not manaBar then return "float" end
    if PowerIsMana() then
        if not hosts.stock then BuildStock(manaBar) end
        return "stock"
    end
    if not hosts.frame then BuildFrame(manaBar) end
    -- Match the power bar above it (it can change size with the frame).
    hosts.frame.bar:SetSize(manaBar:GetWidth(), manaBar:GetHeight())
    return "frame"
end

local function Update()
    local formCost = FormCost()
    if moving then formCost = formCost or 0 end
    local key = PickHost(formCost)
    for _, k in ipairs(HOST_ORDER) do
        if k ~= key and hosts[k] then hosts[k].frame:Hide() end
    end
    SetDockArt(key == "frame")
    activeHost = key
    if not key then
        lastTier = "hidden"
        return
    end
    local host = hosts[key]
    host.frame:Show()
    moveLabel:SetShown(moving)

    local maxMana = UnitPowerMax("player", MANA)
    if IsSecret(maxMana) or not maxMana or maxMana <= 0
            or not (C_CurveUtil and UnitPowerPercent and CreateColor) then
        -- Never expected for the player's own max mana; show nothing rather than guess.
        if host.bar then host.bar:SetValue(0) end
        for _, fs in pairs(host.labels) do fs:SetAlpha(0) end
        for _, tick in pairs(host.ticks) do tick:Hide() end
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
    if host.bar then
        host.bar:SetMinMaxValues(0, maxMana)
        host.bar:SetValue(mana)
        host.bar:SetStatusBarColor(UnitPowerPercent("player", MANA, false, colorCurves[host.style]):GetRGBA())
    end
    for _, k in ipairs(TIER_ORDER) do
        host.labels[k]:SetAlpha(UnitPowerPercent("player", MANA, false, alphaCurves[k]))
    end
    lastTier = IsSecret(mana) and "secret" or TierAt(mana, needRejuv, needTouch, needBoth)

    if key == "frame" and hoverFrame then ShowNumbers(host) end
    RefreshLabels()

    PlaceTick(host, "rejuv", needRejuv, maxMana)
    PlaceTick(host, "touch", needTouch, maxMana)
    PlaceTick(host, "both", needBoth, maxMana)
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

BuildFloat()
root:SetScript("OnDragStop", function()
    if dragging then SavePosition() end
end)

-- Blizzard puts the stock frame art back when it redraws the player frame.
if hooksecurefunc and PlayerFrame_ToPlayerArt then
    hooksecurefunc("PlayerFrame_ToPlayerArt", function()
        artOn = false
        Update()
    end)
end

-- Re-read every HUD setting (the options panel calls this after a change).
function ns.HudRefresh()
    if not Settings() then return end
    PlaceAtBase()
    for _, host in pairs(hosts) do PlaceLabels(host) end
    Update()
end

-- Called from SwingHider.lua once saved settings are loaded.
function ns.HudLoaded()
    ns.db.hud = ns.db.hud or {}
    PlaceAtBase()
    Update()
end

-- Leatrix Plus's druid power bar would sit in the same spot as ours.
local function WarnLeatrix()
    if warnedLeatrix then return end
    warnedLeatrix = true
    local settings = Settings()
    if LeaPlusDB and LeaPlusDB.ShowDruidPowerBar == "On" and settings and settings.enabled ~= false
            and not settings.float and DockManaBar() then
        print("SwingHider: Leatrix Plus's \"Show druid power bar\" is on, so two mana bars will stack."
            .. " Turn it off in Leatrix Plus and /reload, or use /swh hud float.")
    end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" and moving then
        SetMoving(false)
        print("SwingHider: combat started, mana HUD locked where it was.")
    elseif event == "PLAYER_ENTERING_WORLD" then
        WarnLeatrix()
    end
    Update()
end)
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("CVAR_UPDATE")
events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
events:RegisterUnitEvent("UNIT_MAXPOWER", "player")
events:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")

-- /swh hud [move|reset|on|off|float|text [on|off]|scale N]
local HudCommand
function ns.HudCommand(arg)
    HudCommand(arg)
    if ns.NotifySettings then ns.NotifySettings() end
end

function HudCommand(arg)
    local settings = Settings()
    if not settings then return end
    local scaleArg = arg:match("^scale%s*(.*)$")
    if scaleArg then
        local n = tonumber(scaleArg)
        if not n then
            print(("SwingHider: floating mana HUD scale is %.2f. Use /swh hud scale 1.2 (%.1f to %.1f)."):format(Scale(), MIN_SCALE, MAX_SCALE))
            return
        end
        settings.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, n))
        PlaceAtBase()
        print(("SwingHider: floating mana HUD scale set to %.2f."):format(settings.scale))
        return
    end
    local textArg = arg:match("^text%s*(.*)$")
    if textArg then
        if textArg == "on" then
            settings.text = true
        elseif textArg == "off" then
            settings.text = nil
        else
            settings.text = not settings.text or nil
        end
        print(("SwingHider: mana HUD text (Rejuv, Stay in form...) %s."):format(settings.text and "|cff00ff00on|r" or "|cffff0000off|r"))
        Update()
        return
    end
    if arg == "float" then
        settings.float = not settings.float or nil
        if moving then SetMoving(false) end
        print(settings.float
            and "SwingHider: mana HUD floats on its own. /swh hud move to place it, /swh hud float to dock it again."
            or "SwingHider: mana HUD is back on the player frame.")
        Update()
        return
    end
    if arg == "move" then
        if moving then
            SetMoving(false)
            print("SwingHider: mana HUD locked. Position saved.")
        elseif not settings.float and DockManaBar() then
            print("SwingHider: the mana HUD is on the player frame, so it moves with it (Edit Mode)."
                .. " Use /swh hud float to give it its own spot.")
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
        print("SwingHider: floating mana HUD is back in its default spot and size.")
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
    return ("tier=%s host=%s enabled=%s float=%s text=%s formCost=%s rejuv=%s touch=%s pos=%d,%d scale=%.2f"):format(
        lastTier, tostring(activeHost), tostring(not (Settings() and Settings().enabled == false)),
        tostring(Settings() and Settings().float or false), tostring(Settings() and Settings().text or false),
        tostring(FormCost()), tostring(KnownCost(REJUV)), tostring(KnownCost(TOUCH)), x, y, Scale())
end
