-- Combo point HUD: five small pips under your character while you're in Cat
-- Form with something to attack, using the stock combo point art (an empty
-- socket, filled with the red gem).
--
-- In combat the client hands addons your combo points as a "secret value":
-- they can be displayed but not compared, so "is pip 3 lit?" can't be asked
-- in Lua. Instead each pip's gem is a tiny StatusBar whose range is i-1 to i.
-- The bar takes the secret count as its value and the game does the rest:
-- at least i points fills it, fewer leaves it empty (combo points are whole
-- numbers, so it's never part-filled).
--
-- Glow: at full combo points every pip glows. Same trick: each glow is
-- switched by a StatusBar ranged 4..5, so only a full count lights it. Three
-- styles (glowStyle):
--   round   Blizzard's proc glow (the sparkle an action button gets when a
--           spell procs: ActionButtonSpellAlertTemplate's looping flipbook,
--           same art and timing), clipped to a circle so it fits a round
--           pip. The default.
--   square  the same proc glow, unclipped (it's drawn for square buttons).
--   ring    the glow retail draws on its round druid combo points, with a
--           slow pulse. Blizzard only flashes it, so the pulse is ours.
-- The proc glow is a plain texture in a frame clipped to the switch bar's
-- fill (see Build), because the game ignores masks on a bar's fill texture.
--
-- Settings (ns.db.combo): enabled and glow (off only when false), glowStyle,
-- pos, scale.
-- /mg cp [on|off|glow [round|square|ring]|move|reset|scale N], or the
-- options panel.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local MAX_POINTS = 5
local PIP = 20                         -- the stock combo point's size
local GAP = 4                          -- the stock bar's spacing
local DEFAULT_X, DEFAULT_Y = 0, -140   -- just under your character
local DEFAULT_SCALE = 1
local MIN_SCALE, MAX_SCALE = 0.5, 3
local EMPTY = "uf-roguecp-bg-dis"      -- unlit socket
local SOCKET = "uf-roguecp-bg"         -- lit socket, under the gem
local GEM = "uf-roguecp-icon-red"
-- Blizzard's proc glow loop: a 6x5 flipbook of 30 frames, played over one
-- second, drawn at 1.4x the button it surrounds.
local GLOW = "UI-HUD-ActionBar-Proc-Loop-Flipbook"
local GLOW_ROWS, GLOW_COLUMNS, GLOW_FRAMES, GLOW_SECONDS = 6, 5, 30, 1
local GLOW_SIZE = PIP * 1.4
-- "round": a circular mask, a bit smaller than the glow so its square
-- corners are trimmed off.
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local ROUND_MASK_SIZE = PIP * 1.3
local GATE = "Interface\\Buttons\\WHITE8X8"   -- the switch bar's fill, drawn invisible
local RING = "UF-DruidCP-Ring-Glow"
local RING_SIZE = PIP * 1.5
local GLOW_STYLES = { round = true, square = true, ring = true }
local DEFAULT_GLOW_STYLE = "round"

local root, moveLabel
local pips = {}
local moving, dragging = false, false

local function Settings()
    return ns.db and ns.db.combo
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

local function Build()
    root = CreateFrame("Frame", "MoongladeComboPoints", UIParent)
    root:SetSize(MAX_POINTS * PIP + (MAX_POINTS - 1) * GAP, PIP)
    root:SetFrameStrata("MEDIUM")
    root:EnableMouse(false)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:Hide()

    -- The glows sit over the pips, like the proc glow over an action button.
    local glowLayer = CreateFrame("Frame", nil, root)
    glowLayer:SetAllPoints()
    glowLayer:SetFrameLevel(root:GetFrameLevel() + 6)
    local glowAnims = {}
    -- The ring glows get their own layer, so one slow pulse fades them all.
    local ringLayer = CreateFrame("Frame", nil, root)
    ringLayer:SetAllPoints()
    ringLayer:SetFrameLevel(root:GetFrameLevel() + 6)
    local ringPulse = ringLayer:CreateAnimationGroup()
    ringPulse:SetLooping("BOUNCE")
    local fade = ringPulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.4)
    fade:SetDuration(0.8)
    fade:SetSmoothing("IN_OUT")
    glowAnims[#glowAnims + 1] = ringPulse

    for i = 1, MAX_POINTS do
        local pip = CreateFrame("Frame", nil, root)
        pip:SetSize(PIP, PIP)
        pip:SetPoint("LEFT", root, "LEFT", (i - 1) * (PIP + GAP), 0)
        pip:SetFrameLevel(root:GetFrameLevel() + 2)

        local empty = pip:CreateTexture(nil, "BACKGROUND")
        empty:SetAtlas(EMPTY)
        empty:SetAllPoints()

        -- Lit socket + gem: two bars over the same range, so both follow the count.
        local socket = CreateFrame("StatusBar", nil, pip)
        socket:SetAllPoints()
        socket:SetStatusBarTexture(SOCKET)
        socket:SetMinMaxValues(i - 1, i)
        socket:SetValue(0)

        local gem = CreateFrame("StatusBar", nil, pip)
        gem:SetPoint("CENTER")
        gem:SetSize(PIP * 0.6, PIP * 0.6)
        gem:SetFrameLevel(socket:GetFrameLevel() + 1)
        gem:SetStatusBarTexture(GEM)
        gem:SetMinMaxValues(i - 1, i)
        gem:SetValue(0)

        -- The proc glow. The game ignores masks on a status bar's fill, so
        -- the flipbook can't be the fill itself (as it once was), or "round"
        -- couldn't clip it. Instead a status bar ranged 4..5 with an invisible
        -- fill acts as the switch: a clipping frame spans from the bar's left
        -- edge to the end of its fill, so it's zero wide below five points and
        -- the full glow at five. The glow is a plain texture inside it.
        local gate = CreateFrame("StatusBar", nil, glowLayer)
        gate:SetPoint("CENTER", pip, "CENTER")
        gate:SetSize(GLOW_SIZE, GLOW_SIZE)
        gate:SetStatusBarTexture(GATE)
        gate:SetStatusBarColor(0, 0, 0, 0)
        gate:SetMinMaxValues(MAX_POINTS - 1, MAX_POINTS)
        gate:SetValue(0)

        local clip = CreateFrame("Frame", nil, gate)
        clip:SetPoint("TOPLEFT", gate, "TOPLEFT")
        clip:SetPoint("BOTTOMRIGHT", gate:GetStatusBarTexture(), "BOTTOMRIGHT")
        clip:SetClipsChildren(true)

        -- Anchored by its top left only, so it never stretches with the clip.
        local art = CreateFrame("Frame", nil, clip)
        art:SetPoint("TOPLEFT", clip, "TOPLEFT")
        art:SetSize(GLOW_SIZE, GLOW_SIZE)
        local glow = art:CreateTexture(nil, "ARTWORK")
        glow:SetAllPoints()
        glow:SetAtlas(GLOW)
        local loop = art:CreateAnimationGroup()
        loop:SetLooping("REPEAT")
        local flip = loop:CreateAnimation("FlipBook")
        flip:SetTarget(glow)
        flip:SetFlipBookRows(GLOW_ROWS)
        flip:SetFlipBookColumns(GLOW_COLUMNS)
        flip:SetFlipBookFrames(GLOW_FRAMES)
        flip:SetFlipBookFrameWidth(0)
        flip:SetFlipBookFrameHeight(0)
        flip:SetDuration(GLOW_SECONDS)
        glowAnims[#glowAnims + 1] = loop

        -- For "round": added to or removed from the glow by SetPoints.
        local mask = art:CreateMaskTexture()
        mask:SetTexture(ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetSize(ROUND_MASK_SIZE, ROUND_MASK_SIZE)
        mask:SetPoint("CENTER", art, "CENTER")

        local ring = CreateFrame("StatusBar", nil, ringLayer)
        ring:SetPoint("CENTER", pip, "CENTER")
        ring:SetSize(RING_SIZE, RING_SIZE)
        ring:SetStatusBarTexture(RING)
        ring:SetMinMaxValues(MAX_POINTS - 1, MAX_POINTS)
        ring:SetValue(0)

        pips[i] = { socket = socket, gem = gem, gate = gate, glow = glow, mask = mask, ring = ring }
    end

    -- Keep the loops running whenever the counter is up (hiding stops them).
    local function PlayGlows()
        for _, loop in ipairs(glowAnims) do loop:Play() end
    end
    root:HookScript("OnShow", PlayGlows)
    PlayGlows()

    moveLabel = root:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    moveLabel:SetPoint("BOTTOM", root, "TOP", 0, 4)
    moveLabel:SetText("Combo points: drag me, /mg cp move to lock")
    moveLabel:Hide()

    PlaceAtBase()
end

local function ShouldShow()
    local settings = Settings()
    if not settings or settings.enabled == false then return false end
    if ns.CurrentFormKey() ~= "cat" then return false end
    return UnitExists("target") and UnitCanAttack("player", "target") and true or false
end

local function GlowStyle()
    local style = Settings() and Settings().glowStyle
    return GLOW_STYLES[style] and style or DEFAULT_GLOW_STYLE
end

local maskedStyle   -- whether the masks are on the fills right now
local function SetPoints(count)
    local glowOn = not (Settings() and Settings().glow == false)
    local style = GlowStyle()
    local masked = style == "round"
    for _, pip in ipairs(pips) do
        pip.socket:SetValue(count)
        pip.gem:SetValue(count)
        pip.gate:SetValue(count)
        pip.ring:SetValue(count)
        pip.gate:SetShown(glowOn and style ~= "ring")
        pip.ring:SetShown(glowOn and style == "ring")
        if masked ~= maskedStyle then
            if masked then pip.glow:AddMaskTexture(pip.mask) else pip.glow:RemoveMaskTexture(pip.mask) end
        end
    end
    maskedStyle = masked
end

local function Update()
    if moving then
        root:Show()
        moveLabel:Show()
        SetPoints(MAX_POINTS)   -- full, so you see the glow while placing it
        return
    end
    moveLabel:Hide()
    if not ShouldShow() then
        root:Hide()
        return
    end
    root:Show()
    -- May be secret in combat; the status bars accept it as-is.
    SetPoints(GetComboPoints("player", "target"))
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
function ns.ComboLoaded()
    ns.db.combo = ns.db.combo or {}
    PlaceAtBase()
    Update()
end

-- Re-read the settings (the options panel calls this after a change).
function ns.ComboRefresh()
    if not Settings() then return end
    PlaceAtBase()
    Update()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" and moving then
        SetMoving(false)
        print("Moonglade: combat started, combo points locked where they were.")
    end
    Update()
end)
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
pcall(events.RegisterEvent, events, "COMBO_TARGET_CHANGED")   -- points moved to a new target
events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
events:RegisterUnitEvent("UNIT_FACTION", "target")              -- a target turning hostile

local function Command(arg)
    local settings = Settings()
    if not settings then return end
    local scaleArg = arg:match("^scale%s*(.*)$")
    if scaleArg then
        local n = tonumber(scaleArg)
        if not n then
            print(("Moonglade: combo point UI scale is %.2f. Use /mg cp scale 1.2 (%.1f to %.1f)."):format(Scale(), MIN_SCALE, MAX_SCALE))
            return
        end
        settings.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, n))
        PlaceAtBase()
        print(("Moonglade: combo point UI scale set to %.2f."):format(settings.scale))
        return
    end
    local glowArg = arg:match("^glow%s*(.*)$")
    if glowArg then
        if GLOW_STYLES[glowArg] then
            settings.glowStyle = (glowArg ~= DEFAULT_GLOW_STYLE) and glowArg or nil
            settings.glow = nil
            print(("Moonglade: combo point glow style: %s."):format(glowArg))
        elseif glowArg ~= "" then
            print("Moonglade: glow styles are round, square and ring, e.g. /mg cp glow ring.")
            return
        else
            if settings.glow == false then settings.glow = nil else settings.glow = false end
            print(("Moonglade: combo point glow %s."):format(settings.glow == false and "|cffff0000off|r" or "|cff00ff00on|r"))
        end
        Update()
        return
    end
    if arg == "move" then
        if moving then
            SetMoving(false)
            print("Moonglade: combo points locked. Position saved.")
        elseif InCombatLockdown() or UnitAffectingCombat("player") then
            print("Moonglade: can't move the combo points in combat. Try again after the fight.")
        else
            SetMoving(true)
            print("Moonglade: combo points unlocked. Drag them, then type /mg cp move to lock them.")
        end
        return
    elseif arg == "reset" then
        settings.pos, settings.scale = nil, nil
        PlaceAtBase()
        print("Moonglade: combo points are back in their default spot and size.")
        return
    elseif arg == "on" then
        settings.enabled = nil
    elseif arg == "off" then
        settings.enabled = false
    else
        if settings.enabled == false then settings.enabled = nil else settings.enabled = false end
    end
    print(("Moonglade: combo points %s."):format(settings.enabled == false and "|cffff0000off|r" or "|cff00ff00on|r"))
    Update()
end

-- /mg cp [on|off|glow [round|square|ring]|move|reset|scale N]
function ns.ComboCommand(arg)
    Command(arg)
    if ns.NotifySettings then ns.NotifySettings() end
end

function ns.ComboStatus()
    local x, y = BaseOffset()
    return ("shown=%s enabled=%s glow=%s style=%s moving=%s pos=%d,%d scale=%.2f"):format(tostring(root:IsShown()),
        tostring(not (Settings() and Settings().enabled == false)),
        tostring(not (Settings() and Settings().glow == false)), GlowStyle(), tostring(moving), x, y, Scale())
end
