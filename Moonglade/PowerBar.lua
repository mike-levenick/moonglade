-- Power bar: under your character in Cat Form, your energy in one bronze
-- frame with your combo points in a second one right below it.
--
-- Energy: the stock energy bar art. Thin ticks mark what Claw and Ferocious
-- Bite cost (only if you know them, at the cost the game reports, so talents
-- count), inside the bar like the mana HUD's notches. A tick is muted until
-- you can afford the ability, then turns white. Below the cheapest of them,
-- the whole bar dims (tinted toward slate), like the mana HUD does.
--
-- Combo points: five segments, each a faint red slot that fills in. At five,
-- a gold glow (Blizzard's rounded button glow) pulses around the combo frame.
--
-- Clearcasting: while it's up the game reports Claw and Ferocious Bite as
-- free, so a known ability costing 0 is how it's spotted (the aura itself
-- can be hidden from addons in combat; spell costs aren't). Then a blue glow
-- pulses around the energy frame, the energy fill turns pale blue with a
-- soft shimmer, the ticks stay where they were (the last real cost) and show
-- white, and the bar doesn't dim.
--
-- Each state belongs to its own frame (gold around the combo points, blue
-- around and inside the energy bar), so the two never look alike.
--
-- In combat the client hands addons energy and combo points as "secret
-- values": they can be displayed but not compared. So nothing here compares
-- them in Lua:
--   - The energy bar takes the secret value as-is.
--   - Ticks and the dim tint get their color from curves the game evaluates
--     against your energy (UnitPowerPercent), like the mana HUD. Costs and
--     max energy aren't secret.
--   - Each combo segment is a StatusBar ranged i-1..i fed the count, so it's
--     full at i or more points and empty below.
--   - The glow is three StatusBars ranged 4..5 (left end, middle, right end of
--     Blizzard's button glow), whose fills are the glow itself: drawn at five
--     points, empty below. Their parent frame carries the pulse.
--
-- Settings (ns.db.bar): enabled, ticks, dim, glow and clearcast (off only
-- when false), pos, scale. /mg bar [on|off|ticks|dim|glow|clearcast|move|
-- reset|scale N], or the options panel.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
local MAX_POINTS = 5
local WIDTH = 150
local ENERGY_HEIGHT = 12
local COMBO_HEIGHT = 8
local INSET = 3                        -- frame thickness around the bars
local FRAME_GAP = 2                    -- between the energy and combo frames
local SEGMENT_GAP = 2
-- The full-combo glow: Blizzard's three-piece yellow button glow (the one
-- around the talent frame's buttons), drawn around a 22-tall button with
-- 12 to spare at each end. Scaled to the combo frame's height.
local GLOW_LEFT = "newplayertutorial-yellowGlow-redbutton-left"
local GLOW_MIDDLE = "newplayertutorial-yellowGlow-redbutton-middle"
local GLOW_RIGHT = "newplayertutorial-yellowGlow-redbutton-right"
local GLOW_BUTTON_HEIGHT, GLOW_OUTSET = 22, 12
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
local COMBO_SLOT = { 0.30, 0.07, 0.05, 0.8 }    -- an empty combo point
local CLEARCAST_FILL = { 0.55, 0.82, 1.00 }     -- the energy art, desaturated, tinted pale blue
local CLEARCAST_SHEEN = { 0.60, 0.85, 1.00, 0.45 }
local CLEARCAST_GLOW = { 0.45, 0.75, 1.00 }     -- the gold glow's art, desaturated and tinted
local TICK_MUTED = { 0.85, 0.72, 0.40, 0.55 }   -- the mana HUD's notch gold
local TICK_READY = { 1.00, 1.00, 1.00, 1.00 }
local ENERGY_NORMAL = { 1, 1, 1 }               -- the energy art as it is
local ENERGY_DIM = { 0.42, 0.44, 0.50 }         -- tinted toward slate, like the mana HUD's dim

-- The abilities that get a tick.
local ABILITIES = {
    { name = "Claw" },
    { name = "Ferocious Bite" },
}

local root, energyFrame, comboFrame, energyBar, energyFill, sheenLayer, glowLayer, clearcastLayer, moveLabel
local segments, glowPieces, ticks = {}, {}, {}
local moving, dragging = false, false
local tickCurves, dimCurve, curveKey
local lastCosts = {}                  -- each ability's last real (non-zero) cost
local lastEnergy = "hidden"
local clearcasting = false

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

-- Energy cost of a spell you know (by name): the cost, or nil. The second
-- result is true when you know it but it costs nothing right now
-- (Clearcasting), whether the game lists a 0 cost or no energy cost at all.
local function EnergyCost(name)
    if not (C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellPowerCost) then return nil, false end
    local ok, info = pcall(C_Spell.GetSpellInfo, name)
    if not ok or not info then return nil, false end
    local ok2, costs = pcall(C_Spell.GetSpellPowerCost, name)
    if not ok2 or type(costs) ~= "table" then return nil, false end
    for _, cost in ipairs(costs) do
        if cost.type == ENERGY and (not cost.requiredAuraID or cost.requiredAuraID == 0 or cost.hasRequiredAura) then
            local value = cost.minCost or cost.cost
            if IsSecret(value) or not value then return nil, false end
            if value <= 0 then return nil, true end
            return value, false
        end
    end
    return nil, true
end

-- A bronze-bordered frame, like the floating mana HUD's.
local function Framed(parent, height)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    frame:SetSize(WIDTH + INSET * 2, height)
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

-- An atlas's own size, or nil if the game can't say.
local function AtlasSize(atlas)
    if not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
    local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
    if ok and info and info.width and info.height and info.width > 0 and info.height > 0 then
        return info.width, info.height
    end
end

-- One piece of the full-combo glow: a StatusBar ranged 4..5 whose fill is
-- the glow art, so it's drawn at five points and empty below.
local function GlowPiece(atlas)
    local piece = CreateFrame("StatusBar", nil, glowLayer)
    piece:SetStatusBarTexture(atlas)
    piece:SetMinMaxValues(MAX_POINTS - 1, MAX_POINTS)
    piece:SetValue(0)
    local fill = piece:GetStatusBarTexture()
    if fill then fill:SetBlendMode("ADD") end
    glowPieces[#glowPieces + 1] = piece
    return piece
end

-- A looping alpha pulse on a layer, running whenever the layer is shown
-- (hiding stops it).
local function Pulse(layer, low, seconds)
    local group = layer:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(low)
    fade:SetDuration(seconds)
    fade:SetSmoothing("IN_OUT")
    layer:HookScript("OnShow", function() group:Play() end)
    group:Play()
end

local function Build()
    local energyH = INSET * 2 + ENERGY_HEIGHT
    local comboH = INSET * 2 + COMBO_HEIGHT
    root = CreateFrame("Frame", "MoongladePowerBar", UIParent)
    root:SetSize(WIDTH + INSET * 2, energyH + FRAME_GAP + comboH)
    root:SetFrameStrata("MEDIUM")
    root:EnableMouse(false)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:Hide()

    -- The glow's layer sits under both frames, so its inner part tucks under
    -- the combo frame and the part reaching up tucks under the energy frame.
    glowLayer = CreateFrame("Frame", nil, root)
    glowLayer:SetFrameLevel(root:GetFrameLevel() + 1)
    -- Clearcasting's glow, likewise under both frames (its lower part tucks
    -- under the combo frame). Plain textures, shown from Lua: spell costs
    -- aren't secret.
    clearcastLayer = CreateFrame("Frame", nil, root)
    clearcastLayer:SetFrameLevel(root:GetFrameLevel() + 2)
    clearcastLayer:Hide()

    -- Energy, on top.
    energyFrame = Framed(root, energyH)
    energyFrame:SetFrameLevel(root:GetFrameLevel() + 5)
    energyFrame:SetPoint("TOP", root, "TOP", 0, 0)
    energyBar = CreateFrame("StatusBar", nil, energyFrame)
    energyBar:SetPoint("TOPLEFT", energyFrame, "TOPLEFT", INSET, -INSET)
    energyBar:SetSize(WIDTH, ENERGY_HEIGHT)
    energyBar:SetStatusBarTexture(ENERGY_FILL)
    energyBar:SetMinMaxValues(0, 100)
    energyBar:SetValue(0)
    energyFill = energyBar:GetStatusBarTexture()

    -- Clearcasting's shimmer: a soft pale blue sheen over the filled part of
    -- the bar (anchored to the fill, so it follows your energy).
    sheenLayer = CreateFrame("Frame", nil, energyFrame)
    sheenLayer:SetAllPoints(energyBar)
    sheenLayer:SetFrameLevel(energyBar:GetFrameLevel() + 1)
    sheenLayer:Hide()
    local sheen = sheenLayer:CreateTexture(nil, "ARTWORK")
    sheen:SetTexture(WHITE)
    sheen:SetBlendMode("ADD")
    sheen:SetVertexColor(CLEARCAST_SHEEN[1], CLEARCAST_SHEEN[2], CLEARCAST_SHEEN[3], CLEARCAST_SHEEN[4])
    if energyFill then sheen:SetAllPoints(energyFill) else sheen:SetAllPoints(energyBar) end
    Pulse(sheenLayer, 0.15, 0.6)

    -- Ticks sit on their own frame above the fill, short of the bar's top and
    -- bottom edges (like the mana HUD's notches).
    local tickLayer = CreateFrame("Frame", nil, energyFrame)
    tickLayer:SetAllPoints(energyBar)
    tickLayer:SetFrameLevel(energyBar:GetFrameLevel() + 2)
    for i in ipairs(ABILITIES) do
        local tick = tickLayer:CreateTexture(nil, "OVERLAY")
        tick:SetTexture(WHITE)
        tick:SetSize(1, ENERGY_HEIGHT - 4)
        tick:SetVertexColor(TICK_MUTED[1], TICK_MUTED[2], TICK_MUTED[3], TICK_MUTED[4])
        tick:Hide()
        ticks[i] = tick
    end

    -- Combo points, in their own frame right below: an empty slot per point,
    -- filled in as you gain them.
    comboFrame = Framed(root, comboH)
    comboFrame:SetFrameLevel(root:GetFrameLevel() + 5)
    comboFrame:SetPoint("TOP", energyFrame, "BOTTOM", 0, -FRAME_GAP)
    local segmentWidth = (WIDTH - (MAX_POINTS - 1) * SEGMENT_GAP) / MAX_POINTS
    for i = 1, MAX_POINTS do
        local segment = CreateFrame("StatusBar", nil, comboFrame)
        segment:SetSize(segmentWidth, COMBO_HEIGHT)
        segment:SetPoint("TOPLEFT", comboFrame, "TOPLEFT", INSET + (i - 1) * (segmentWidth + SEGMENT_GAP), -INSET)
        local slot = segment:CreateTexture(nil, "BACKGROUND")
        slot:SetTexture(WHITE)
        slot:SetVertexColor(COMBO_SLOT[1], COMBO_SLOT[2], COMBO_SLOT[3], COMBO_SLOT[4])
        slot:SetAllPoints()
        segment:SetStatusBarTexture(BAR_TEXTURE)
        segment:SetStatusBarColor(COMBO_RED[1], COMBO_RED[2], COMBO_RED[3])
        segment:SetMinMaxValues(i - 1, i)
        segment:SetValue(0)
        segments[i] = segment
    end

    -- The full-combo glow around the combo frame, sized like Blizzard's
    -- around a button: the combo frame stands in for their 22-tall button,
    -- so everything scales by its height / 22. Fallback sizes if the atlas
    -- can't be measured.
    local k = comboH / GLOW_BUTTON_HEIGHT
    local capW, glowH = AtlasSize(GLOW_LEFT)
    capW, glowH = (capW or 24) * k, (glowH or 48) * k
    local outset = GLOW_OUTSET * k
    glowLayer:SetPoint("LEFT", comboFrame, "LEFT", -outset, 0)
    glowLayer:SetPoint("RIGHT", comboFrame, "RIGHT", outset, 0)
    glowLayer:SetHeight(glowH)
    local left = GlowPiece(GLOW_LEFT)
    left:SetPoint("LEFT", glowLayer, "LEFT", 0, 0)
    left:SetSize(capW, glowH)
    local right = GlowPiece(GLOW_RIGHT)
    right:SetPoint("RIGHT", glowLayer, "RIGHT", 0, 0)
    right:SetSize((AtlasSize(GLOW_RIGHT) or capW / k) * k, glowH)
    local middle = GlowPiece(GLOW_MIDDLE)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
    Pulse(glowLayer, 0.35, 0.8)

    -- Clearcasting's glow around the energy frame: the same art, scaled to
    -- that frame, desaturated and tinted blue. A quicker pulse than the gold.
    local k2 = energyH / GLOW_BUTTON_HEIGHT
    local ccCapW, ccH = AtlasSize(GLOW_LEFT)
    ccCapW, ccH = (ccCapW or 24) * k2, (ccH or 48) * k2
    local ccOutset = GLOW_OUTSET * k2
    clearcastLayer:SetPoint("LEFT", energyFrame, "LEFT", -ccOutset, 0)
    clearcastLayer:SetPoint("RIGHT", energyFrame, "RIGHT", ccOutset, 0)
    clearcastLayer:SetHeight(ccH)
    local function BluePiece(atlas)
        local tex = clearcastLayer:CreateTexture(nil, "ARTWORK")
        tex:SetAtlas(atlas)
        tex:SetDesaturated(true)
        tex:SetVertexColor(CLEARCAST_GLOW[1], CLEARCAST_GLOW[2], CLEARCAST_GLOW[3])
        tex:SetBlendMode("ADD")
        return tex
    end
    local ccLeft = BluePiece(GLOW_LEFT)
    ccLeft:SetPoint("LEFT", clearcastLayer, "LEFT", 0, 0)
    ccLeft:SetSize(ccCapW, ccH)
    local ccRight = BluePiece(GLOW_RIGHT)
    ccRight:SetPoint("RIGHT", clearcastLayer, "RIGHT", 0, 0)
    ccRight:SetSize((AtlasSize(GLOW_RIGHT) or ccCapW / k2) * k2, ccH)
    local ccMiddle = BluePiece(GLOW_MIDDLE)
    ccMiddle:SetPoint("TOPLEFT", ccLeft, "TOPRIGHT", 0, 0)
    ccMiddle:SetPoint("BOTTOMRIGHT", ccRight, "BOTTOMLEFT", 0, 0)
    Pulse(clearcastLayer, 0.4, 0.5)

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

-- A color curve that's `below` under x (a fraction of max energy) and
-- `from` at x and above. A quarter energy below x it still reads `below`, so
-- it switches between whole energy values.
local function StepCurve(x, step, below, from)
    local curve = C_CurveUtil.CreateColorCurve()
    curve:SetType(Enum.LuaCurveType.Linear)
    curve:AddPoint(0, below)
    if x - step > 0 then curve:AddPoint(x - step, below) end
    curve:AddPoint(x, from)
    if x < 1 then curve:AddPoint(1, from) end
    return curve
end

-- One curve per tick (muted below its cost, white from it on) and one for
-- the bar (dim below the cheapest cost). Rebuilt only when max energy or a
-- cost changes.
local function UpdateCurves(maxEnergy, costs)
    local parts = { maxEnergy }
    for i = 1, #ABILITIES do parts[#parts + 1] = costs[i] or "-" end
    local key = table.concat(parts, ":")
    if key == curveKey then return end
    curveKey = key
    local step = 0.25 / maxEnergy
    local muted = CreateColor(TICK_MUTED[1], TICK_MUTED[2], TICK_MUTED[3], TICK_MUTED[4])
    local ready = CreateColor(TICK_READY[1], TICK_READY[2], TICK_READY[3], TICK_READY[4])
    tickCurves = {}
    local cheapest
    for i = 1, #ABILITIES do
        local cost = costs[i]
        if cost and cost <= maxEnergy then
            tickCurves[i] = StepCurve(cost / maxEnergy, step, muted, ready)
            if not cheapest or cost < cheapest then cheapest = cost end
        end
    end
    dimCurve = cheapest and StepCurve(cheapest / maxEnergy, step,
        CreateColor(ENERGY_DIM[1], ENERGY_DIM[2], ENERGY_DIM[3], 1),
        CreateColor(ENERGY_NORMAL[1], ENERGY_NORMAL[2], ENERGY_NORMAL[3], 1)) or nil
end

-- Ticks and the bar's tint. Values from UnitPowerPercent may be secret in
-- combat; SetVertexColor and SetStatusBarColor accept them.
local function UpdateCostMarks(maxEnergy, inCat)
    local settings = Settings()
    local costs, free = {}, false
    for i, ability in ipairs(ABILITIES) do
        local cost, isFree = EnergyCost(ability.name)
        costs[i] = cost
        if cost then lastCosts[i] = cost end
        if isFree then
            free = true
            costs[i] = lastCosts[i]   -- keep the tick where it normally sits
        end
    end
    clearcasting = free and inCat
    local showClearcast = clearcasting and not (settings and settings.clearcast == false)
    sheenLayer:SetShown(showClearcast)
    clearcastLayer:SetShown(showClearcast)
    if energyFill and energyFill.SetDesaturated then energyFill:SetDesaturated(showClearcast) end
    local canColor = C_CurveUtil and UnitPowerPercent and CreateColor and Enum and Enum.LuaCurveType
    if canColor then UpdateCurves(maxEnergy, costs) end

    if showClearcast then
        energyBar:SetStatusBarColor(CLEARCAST_FILL[1], CLEARCAST_FILL[2], CLEARCAST_FILL[3])
    elseif clearcasting then
        energyBar:SetStatusBarColor(ENERGY_NORMAL[1], ENERGY_NORMAL[2], ENERGY_NORMAL[3])
    elseif canColor and dimCurve and not (settings and settings.dim == false) then
        energyBar:SetStatusBarColor(UnitPowerPercent("player", ENERGY, false, dimCurve):GetRGBA())
    else
        energyBar:SetStatusBarColor(ENERGY_NORMAL[1], ENERGY_NORMAL[2], ENERGY_NORMAL[3])
    end

    local show = not (settings and settings.ticks == false)
    for i in ipairs(ABILITIES) do
        local tick, cost = ticks[i], costs[i]
        if show and cost and cost <= maxEnergy then
            tick:ClearAllPoints()
            tick:SetPoint("CENTER", energyBar, "LEFT", (cost / maxEnergy) * WIDTH, 0)
            if clearcasting then
                tick:SetVertexColor(TICK_READY[1], TICK_READY[2], TICK_READY[3], TICK_READY[4])
            elseif canColor and tickCurves[i] then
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
    for _, piece in ipairs(glowPieces) do piece:SetValue(count) end
    glowLayer:SetShown(not (Settings() and Settings().glow == false))
end

local function Update()
    if not (moving or ShouldShow()) then
        root:Hide()
        lastEnergy = "hidden"
        clearcasting = false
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
    UpdateCostMarks(maxEnergy, ShouldShow())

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
events:RegisterUnitEvent("UNIT_AURA", "player")                -- Clearcasting comes and goes
pcall(events.RegisterEvent, events, "SPELL_UPDATE_USABLE")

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
    elseif arg == "dim" then
        Toggle(settings, "dim", "power bar dimming below your cheapest ability")
        return
    elseif arg == "clearcast" or arg == "cc" then
        Toggle(settings, "clearcast", "power bar Clearcasting shimmer")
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

-- /mg bar [on|off|ticks|dim|glow|clearcast|move|reset|scale N]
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
    return ("shown=%s enabled=%s ticks=%s dim=%s glow=%s clearcast=%s(up=%s) energy=%s moving=%s pos=%d,%d scale=%.2f costs: %s"):format(
        tostring(root:IsShown()), tostring(not (settings and settings.enabled == false)),
        tostring(not (settings and settings.ticks == false)), tostring(not (settings and settings.dim == false)),
        tostring(not (settings and settings.glow == false)),
        tostring(not (settings and settings.clearcast == false)), tostring(clearcasting),
        lastEnergy, tostring(moving), x, y, Scale(), table.concat(costs, " "))
end
