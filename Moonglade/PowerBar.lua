-- Power bar: an energy bar under your character in Cat Form, with a combo
-- point bar below it.
--
-- Energy: the stock energy bar art. Thin ticks mark what each ability costs
-- (Shred, Claw, Ferocious Bite, Rip; only the ones you know, at the cost the
-- game reports, so talents count). A tick is muted until you can afford the
-- ability, then turns white. Builder ticks reach up past the bar, finisher
-- ticks reach down toward the combo points.
--
-- Combo points: five segments in a rectangle under the energy bar. At five,
-- a soft gold glow pulses around the whole combo bar.
--
-- In combat the client hands addons energy and combo points as "secret
-- values": they can be displayed but not compared. So nothing here compares
-- them in Lua:
--   - The energy bar takes the secret value as-is.
--   - Ticks get their color from curves the game evaluates against your
--     energy (UnitPowerPercent), like the mana HUD's notches. Costs and max
--     energy aren't secret.
--   - Each combo segment is a StatusBar ranged i-1..i fed the count, so it's
--     full at i or more points and empty below.
--   - The glow is four StatusBars ranged 4..5 (one per side), whose fills are
--     the glow itself: drawn at five points, empty below. Their parent frame
--     carries the pulse.
--
-- Settings (ns.db.bar): enabled, ticks and glow (off only when false), pos,
-- scale. /mg bar [on|off|ticks|glow|move|reset|scale N], or the options panel.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
local MAX_POINTS = 5
local WIDTH = 124                      -- same as the stock player power bars
local ENERGY_HEIGHT = 10
local COMBO_HEIGHT = 6
local INSET = 3                        -- frame thickness around each bar
local BAR_GAP = 2                      -- between the energy and combo frames
local SEGMENT_GAP = 2
local GLOW = 6                         -- how far the full-combo glow reaches
local TICK_REACH = 3                   -- how far a tick sticks out past the bar
local DEFAULT_X, DEFAULT_Y = 0, -140   -- just under your character
local DEFAULT_SCALE = 1
local MIN_SCALE, MAX_SCALE = 0.5, 3

local WHITE = "Interface\\Buttons\\WHITE8X8"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local ENERGY_FILL = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Energy"   -- the stock energy bar
local BRONZE = { 0.80, 0.52, 0.22 }
local BACKGROUND = { 0.10, 0.08, 0.06, 0.9 }
local COMBO_RED = { 0.85, 0.16, 0.10 }
local GLOW_GOLD = { 1.00, 0.82, 0.20 }
local TICK_MUTED = { 0.85, 0.72, 0.40, 0.55 }   -- the mana HUD's notch gold
local TICK_READY = { 1.00, 1.00, 1.00, 1.00 }

-- The abilities that get a tick. kind "builder" ticks reach up, "finisher"
-- ticks reach down.
local ABILITIES = {
    { name = "Shred",          kind = "builder" },
    { name = "Claw",           kind = "builder" },
    { name = "Ferocious Bite", kind = "finisher" },
    { name = "Rip",            kind = "finisher" },
}

local root, energyFrame, energyBar, comboFrame, glowLayer, moveLabel
local segments, glowSides, ticks = {}, {}, {}
local moving, dragging = false, false
local tickCurves, curveKey
local lastEnergy = "hidden"

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function Settings()
    return ns.db and ns.db.bar
end

local function Scale()
    return Settings() and Settings().scale or DEFAULT_SCALE
end

local function BaseOffset()
    local pos = Settings() and Settings().pos
    if pos then return pos.x, pos.y end
    return DEFAULT_X, DEFAULT_Y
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

-- Energy cost of a spell you know (by name), or nil.
local function EnergyCost(name)
    if not (C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellPowerCost) then return nil end
    local ok, info = pcall(C_Spell.GetSpellInfo, name)
    if not ok or not info then return nil end
    local ok2, costs = pcall(C_Spell.GetSpellPowerCost, name)
    if not ok2 or type(costs) ~= "table" then return nil end
    for _, cost in ipairs(costs) do
        if cost.type == ENERGY and (not cost.requiredAuraID or cost.requiredAuraID == 0 or cost.hasRequiredAura) then
            local value = cost.minCost or cost.cost
            if IsSecret(value) or not value or value <= 0 then return nil end
            return value
        end
    end
    return nil
end

-- A bronze-bordered frame like the floating mana HUD's, holding a bar.
local function Framed(parent, height)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    frame:SetSize(WIDTH + INSET * 2, height + INSET * 2)
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = WHITE, edgeFile = BORDER, edgeSize = 8,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        frame:SetBackdropColor(BACKGROUND[1], BACKGROUND[2], BACKGROUND[3], BACKGROUND[4])
        frame:SetBackdropBorderColor(BRONZE[1], BRONZE[2], BRONZE[3])
    end
    return frame
end

-- One side of the full-combo glow: a StatusBar ranged 4..5 whose fill is a
-- gold gradient, fading out away from the combo bar.
local function GlowSide(orientation, fadeTowardMin)
    local side = CreateFrame("StatusBar", nil, glowLayer)
    side:SetStatusBarTexture(WHITE)
    side:SetMinMaxValues(MAX_POINTS - 1, MAX_POINTS)
    side:SetValue(0)
    local fill = side:GetStatusBarTexture()
    if fill and fill.SetGradient and CreateColor then
        local solid = CreateColor(GLOW_GOLD[1], GLOW_GOLD[2], GLOW_GOLD[3], 0.75)
        local clear = CreateColor(GLOW_GOLD[1], GLOW_GOLD[2], GLOW_GOLD[3], 0)
        if fadeTowardMin then
            fill:SetGradient(orientation, clear, solid)
        else
            fill:SetGradient(orientation, solid, clear)
        end
    end
    glowSides[#glowSides + 1] = side
    return side
end

local function Build()
    local comboTotal = COMBO_HEIGHT + INSET * 2
    local energyTotal = ENERGY_HEIGHT + INSET * 2
    root = CreateFrame("Frame", "MoongladePowerBar", UIParent)
    root:SetSize(WIDTH + INSET * 2, energyTotal + BAR_GAP + comboTotal)
    root:SetFrameStrata("MEDIUM")
    root:EnableMouse(false)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:Hide()

    -- The glow's layer sits under both framed bars, so the part that reaches
    -- up toward the energy bar tucks behind it. Its sides are added below.
    glowLayer = CreateFrame("Frame", nil, root)
    glowLayer:SetFrameLevel(root:GetFrameLevel() + 1)

    -- Energy.
    energyFrame = Framed(root, ENERGY_HEIGHT)
    energyFrame:SetFrameLevel(root:GetFrameLevel() + 5)
    energyFrame:SetPoint("TOP", root, "TOP", 0, 0)
    energyBar = CreateFrame("StatusBar", nil, energyFrame)
    energyBar:SetPoint("TOPLEFT", INSET, -INSET)
    energyBar:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    energyBar:SetStatusBarTexture(ENERGY_FILL)
    energyBar:SetMinMaxValues(0, 100)
    energyBar:SetValue(0)

    -- Ticks sit on their own frame above the fill and the frame's border.
    local tickLayer = CreateFrame("Frame", nil, energyFrame)
    tickLayer:SetAllPoints(energyBar)
    tickLayer:SetFrameLevel(energyBar:GetFrameLevel() + 2)
    for i, ability in ipairs(ABILITIES) do
        local tick = tickLayer:CreateTexture(nil, "OVERLAY")
        tick:SetTexture(WHITE)
        tick:SetSize(1, ENERGY_HEIGHT + TICK_REACH)
        tick:SetVertexColor(TICK_MUTED[1], TICK_MUTED[2], TICK_MUTED[3], TICK_MUTED[4])
        tick:Hide()
        ticks[i] = tick
    end

    -- Combo points.
    comboFrame = Framed(root, COMBO_HEIGHT)
    comboFrame:SetFrameLevel(root:GetFrameLevel() + 5)
    comboFrame:SetPoint("TOP", energyFrame, "BOTTOM", 0, -BAR_GAP)
    local segmentWidth = (WIDTH - (MAX_POINTS - 1) * SEGMENT_GAP) / MAX_POINTS
    for i = 1, MAX_POINTS do
        local segment = CreateFrame("StatusBar", nil, comboFrame)
        segment:SetSize(segmentWidth, COMBO_HEIGHT)
        segment:SetPoint("TOPLEFT", comboFrame, "TOPLEFT", INSET + (i - 1) * (segmentWidth + SEGMENT_GAP), -INSET)
        segment:SetStatusBarTexture(BAR_TEXTURE)
        segment:SetStatusBarColor(COMBO_RED[1], COMBO_RED[2], COMBO_RED[3])
        segment:SetMinMaxValues(i - 1, i)
        segment:SetValue(0)
        segments[i] = segment
    end

    -- The full-combo glow, around the outside of the combo frame. Top and
    -- bottom run the full width plus the corners; left and right fill in
    -- between.
    glowLayer:SetAllPoints(comboFrame)
    local top = GlowSide("VERTICAL", false)       -- solid at the bottom (the bar), clear at the top
    top:SetPoint("BOTTOMLEFT", comboFrame, "TOPLEFT", -GLOW, 0)
    top:SetPoint("BOTTOMRIGHT", comboFrame, "TOPRIGHT", GLOW, 0)
    top:SetHeight(GLOW)
    local bottom = GlowSide("VERTICAL", true)
    bottom:SetPoint("TOPLEFT", comboFrame, "BOTTOMLEFT", -GLOW, 0)
    bottom:SetPoint("TOPRIGHT", comboFrame, "BOTTOMRIGHT", GLOW, 0)
    bottom:SetHeight(GLOW)
    local left = GlowSide("HORIZONTAL", true)     -- clear at the left, solid at the bar
    left:SetPoint("TOPRIGHT", comboFrame, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMRIGHT", comboFrame, "BOTTOMLEFT", 0, 0)
    left:SetWidth(GLOW)
    local right = GlowSide("HORIZONTAL", false)
    right:SetPoint("TOPLEFT", comboFrame, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMLEFT", comboFrame, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(GLOW)

    local pulse = glowLayer:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.35)
    fade:SetDuration(0.8)
    fade:SetSmoothing("IN_OUT")
    -- Keep the pulse running whenever the bar is up (hiding stops it).
    root:HookScript("OnShow", function() pulse:Play() end)
    pulse:Play()

    moveLabel = root:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    moveLabel:SetPoint("BOTTOM", root, "TOP", 0, 4)
    moveLabel:SetText("Power bar: drag me, /mg bar move to lock")
    moveLabel:Hide()

    PlaceAtBase()
end

local function ShouldShow()
    local settings = Settings()
    if not settings or settings.enabled == false then return false end
    return ns.CurrentFormKey() == "cat"
end

-- One color curve per tick: muted below the ability's cost, white from it on.
-- Rebuilt only when max energy or a cost changes.
local function UpdateTickCurves(maxEnergy, costs)
    local parts = { maxEnergy }
    for i = 1, #ABILITIES do parts[#parts + 1] = costs[i] or "-" end
    local key = table.concat(parts, ":")
    if key == curveKey then return end
    curveKey = key
    tickCurves = {}
    local step = 0.25 / maxEnergy   -- a quarter energy: switch between whole values
    local muted = CreateColor(TICK_MUTED[1], TICK_MUTED[2], TICK_MUTED[3], TICK_MUTED[4])
    local ready = CreateColor(TICK_READY[1], TICK_READY[2], TICK_READY[3], TICK_READY[4])
    for i = 1, #ABILITIES do
        local cost = costs[i]
        if cost then
            local x = cost / maxEnergy
            local curve = C_CurveUtil.CreateColorCurve()
            curve:SetType(Enum.LuaCurveType.Linear)
            curve:AddPoint(0, muted)
            if x - step > 0 then curve:AddPoint(x - step, muted) end
            curve:AddPoint(x, ready)
            if x < 1 then curve:AddPoint(1, ready) end
            tickCurves[i] = curve
        end
    end
end

local function UpdateTicks(maxEnergy)
    local show = Settings() and Settings().ticks ~= false
    local costs = {}
    for i, ability in ipairs(ABILITIES) do costs[i] = EnergyCost(ability.name) end
    local canColor = C_CurveUtil and UnitPowerPercent and CreateColor and Enum and Enum.LuaCurveType
    if canColor then UpdateTickCurves(maxEnergy, costs) end
    local width = WIDTH
    for i, ability in ipairs(ABILITIES) do
        local tick, cost = ticks[i], costs[i]
        if show and cost and cost <= maxEnergy then
            tick:ClearAllPoints()
            local x = (cost / maxEnergy) * width
            if ability.kind == "finisher" then
                tick:SetPoint("TOP", energyBar, "TOPLEFT", x, 0)
            else
                tick:SetPoint("BOTTOM", energyBar, "BOTTOMLEFT", x, 0)
            end
            if canColor and tickCurves[i] then
                -- May be secret in combat; SetVertexColor accepts it.
                tick:SetVertexColor(UnitPowerPercent("player", ENERGY, false, tickCurves[i]):GetRGBA())
            end
            tick:Show()
        else
            tick:Hide()
        end
    end
end

local function SetPoints(count)
    for _, segment in ipairs(segments) do segment:SetValue(count) end
    for _, side in ipairs(glowSides) do side:SetValue(count) end
    glowLayer:SetShown(not (Settings() and Settings().glow == false))
end

local function Update()
    if not (moving or ShouldShow()) then
        root:Hide()
        lastEnergy = "hidden"
        return
    end
    root:Show()
    moveLabel:SetShown(moving)

    local maxEnergy = UnitPowerMax("player", ENERGY)
    if IsSecret(maxEnergy) or not maxEnergy or maxEnergy <= 0 then maxEnergy = 100 end
    -- Energy may be secret in combat; the bar accepts it as-is.
    local energy = UnitPower("player", ENERGY)
    energyBar:SetMinMaxValues(0, maxEnergy)
    energyBar:SetValue(energy)
    lastEnergy = IsSecret(energy) and "secret" or tostring(energy)
    UpdateTicks(maxEnergy)

    -- Full while you place it, so you see the glow.
    SetPoints(moving and MAX_POINTS or GetComboPoints("player", "target"))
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

-- Called from Moonglade.lua once saved settings are loaded.
function ns.BarLoaded()
    local db = ns.db
    -- The combo point pips came first; carry their settings over.
    if db.combo and not db.bar then
        local old = db.combo
        db.bar = { enabled = old.enabled, glow = old.glow, pos = old.pos, scale = old.scale }
    end
    db.combo = nil
    db.bar = db.bar or {}
    PlaceAtBase()
    Update()
end

-- Re-read the settings (the options panel calls this after a change).
function ns.BarRefresh()
    if not Settings() then return end
    PlaceAtBase()
    Update()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" and moving then
        SetMoving(false)
        print("Moonglade: combat started, power bar locked where it was.")
    end
    Update()
end)
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
events:RegisterEvent("SPELLS_CHANGED")
pcall(events.RegisterEvent, events, "COMBO_TARGET_CHANGED")   -- points moved to a new target
events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
events:RegisterUnitEvent("UNIT_MAXPOWER", "player")

local function Toggle(settings, key, label)
    if settings[key] == false then settings[key] = nil else settings[key] = false end
    print(("Moonglade: %s %s."):format(label, settings[key] == false and "|cffff0000off|r" or "|cff00ff00on|r"))
    Update()
end

local function Command(arg)
    local settings = Settings()
    if not settings then return end
    local scaleArg = arg:match("^scale%s*(.*)$")
    if scaleArg then
        local n = tonumber(scaleArg)
        if not n then
            print(("Moonglade: power bar UI scale is %.2f. Use /mg bar scale 1.2 (%.1f to %.1f)."):format(Scale(), MIN_SCALE, MAX_SCALE))
            return
        end
        settings.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, n))
        PlaceAtBase()
        print(("Moonglade: power bar UI scale set to %.2f."):format(settings.scale))
        return
    end
    if arg == "ticks" then
        Toggle(settings, "ticks", "power bar ticks")
        return
    elseif arg == "glow" then
        Toggle(settings, "glow", "power bar glow at five combo points")
        return
    elseif arg == "move" then
        if moving then
            SetMoving(false)
            print("Moonglade: power bar locked. Position saved.")
        elseif InCombatLockdown() or UnitAffectingCombat("player") then
            print("Moonglade: can't move the power bar in combat. Try again after the fight.")
        else
            SetMoving(true)
            print("Moonglade: power bar unlocked. Drag it, then type /mg bar move to lock it.")
        end
        return
    elseif arg == "reset" then
        settings.pos, settings.scale = nil, nil
        PlaceAtBase()
        print("Moonglade: power bar is back in its default spot and size.")
        return
    elseif arg == "on" then
        settings.enabled = nil
    elseif arg == "off" then
        settings.enabled = false
    else
        if settings.enabled == false then settings.enabled = nil else settings.enabled = false end
    end
    print(("Moonglade: power bar %s."):format(settings.enabled == false and "|cffff0000off|r" or "|cff00ff00on|r"))
    Update()
end

-- /mg bar [on|off|ticks|glow|move|reset|scale N]
function ns.BarCommand(arg)
    Command(arg)
    if ns.NotifySettings then ns.NotifySettings() end
end

function ns.BarStatus()
    local x, y = BaseOffset()
    local settings = Settings()
    local costs = {}
    for _, ability in ipairs(ABILITIES) do
        costs[#costs + 1] = ("%s=%s"):format(ability.name, tostring(EnergyCost(ability.name)))
    end
    return ("shown=%s enabled=%s ticks=%s glow=%s energy=%s moving=%s pos=%d,%d scale=%.2f costs: %s"):format(
        tostring(root:IsShown()), tostring(not (settings and settings.enabled == false)),
        tostring(not (settings and settings.ticks == false)), tostring(not (settings and settings.glow == false)),
        lastEnergy, tostring(moving), x, y, Scale(), table.concat(costs, " "))
end
