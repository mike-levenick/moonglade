-- Shapeshift mana HUD: while you're in a form that costs mana to enter, shows
-- whether you have enough mana to drop out, heal, and shift straight back.
--
--   green   enough for Rejuvenation + the form
--   blue    enough for Healing Touch + the form
--   purple  enough for both + the form
--   grey    not enough for either
--
-- Costs come from the game (C_Spell.GetSpellPowerCost by name, so the highest
-- rank you know, and talents like Natural Shapeshifter are already applied).
-- It doesn't count mana regen, so it errs on the safe side.
--
-- /swh hud toggles it, /swh hud move drags it (out of combat), /swh hud reset
-- puts it back. Like the fun bar, it only takes the mouse while being moved.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local DEFAULT_X, DEFAULT_Y = 0, -170
local WIDTH, HEIGHT = 170, 14
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"

-- Item-quality colors: uncommon, rare, epic.
local TIERS = {
    rejuv = { label = "Rejuv", r = 0.12, g = 1.00, b = 0.00 },
    touch = { label = "Healing Touch", r = 0.00, g = 0.44, b = 0.87 },
    both  = { label = "Both", r = 0.64, g = 0.21, b = 0.93 },
    none  = { label = "No heal", r = 0.45, g = 0.45, b = 0.45 },
}
local REJUV, TOUCH = "Rejuvenation", "Healing Touch"

local root, bar, label, ticks
local moving, dragging = false, false
local lastTier = "hidden"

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

local function PlaceAtBase()
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", BaseOffset())
end

local function Build()
    root = CreateFrame("Frame", "SwingHiderManaHud", UIParent)
    root:SetSize(WIDTH, HEIGHT)
    root:SetFrameStrata("MEDIUM")
    root:EnableMouse(false)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:Hide()
    PlaceAtBase()

    local bg = root:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(WHITE)
    bg:SetVertexColor(0, 0, 0, 0.6)

    bar = CreateFrame("StatusBar", nil, root)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(BAR_TEXTURE)
    bar:SetMinMaxValues(0, 1)

    -- Tick marks where each tier starts.
    ticks = {}
    for _, key in ipairs({ "rejuv", "touch", "both" }) do
        local tick = bar:CreateTexture(nil, "OVERLAY")
        tick:SetTexture(WHITE)
        tick:SetSize(2, HEIGHT + 6)
        local tier = TIERS[key]
        tick:SetVertexColor(tier.r, tier.g, tier.b)
        tick:Hide()
        ticks[key] = tick
    end

    label = root:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("BOTTOM", root, "TOP", 0, 3)
end

local function PlaceTick(tick, needed, maxMana)
    if not needed or needed > maxMana then
        tick:Hide()
        return
    end
    tick:ClearAllPoints()
    tick:SetPoint("CENTER", bar, "LEFT", (needed / maxMana) * bar:GetWidth(), 0)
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

    local mana, maxMana = UnitPower("player", MANA), UnitPowerMax("player", MANA)
    if IsSecret(mana) or IsSecret(maxMana) or not maxMana or maxMana <= 0 then
        bar:SetValue(0)
        label:SetText("?")
        lastTier = "unknown"
        label:SetTextColor(TIERS.none.r, TIERS.none.g, TIERS.none.b)
        for _, tick in pairs(ticks) do tick:Hide() end
        return
    end

    local rejuv, touch = KnownCost(REJUV), KnownCost(TOUCH)
    local needRejuv = rejuv and rejuv + formCost
    local needTouch = touch and touch + formCost
    local needBoth = rejuv and touch and rejuv + touch + formCost

    local tier
    if needBoth and mana >= needBoth then tier = "both"
    elseif needTouch and mana >= needTouch then tier = "touch"
    elseif needRejuv and mana >= needRejuv then tier = "rejuv"
    else tier = "none" end

    lastTier = tier
    local color = TIERS[tier]
    bar:SetValue(mana / maxMana)
    bar:SetStatusBarColor(color.r, color.g, color.b)
    label:SetText(moving and "Mana HUD: drag me, /swh hud move to lock" or color.label)
    label:SetTextColor(color.r, color.g, color.b)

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
    Settings().pos = { x = math.floor(cx - ux + 0.5), y = math.floor(cy - uy + 0.5) }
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

-- /swh hud [move|reset|on|off]
function ns.HudCommand(arg)
    local settings = Settings()
    if not settings then return end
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
        settings.pos = nil
        PlaceAtBase()
        print("SwingHider: mana HUD is back in its default spot.")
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
    return ("tier=%s enabled=%s shown=%s formCost=%s rejuv=%s touch=%s pos=%d,%d"):format(
        lastTier, tostring(not (Settings() and Settings().enabled == false)), tostring(root:IsShown()),
        tostring(FormCost()), tostring(KnownCost(REJUV)), tostring(KnownCost(TOUCH)), x, y)
end
