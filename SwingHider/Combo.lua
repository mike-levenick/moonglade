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
-- Glow: at full combo points every pip glows (the stock combo point glow,
-- pulsing gently). Same trick: each glow is a StatusBar ranged 4..5, so only
-- a full count lights it.
--
-- Settings (ns.db.combo): enabled and glow (off only when false), pos, scale.
-- /swh cp [on|off|glow|move|reset|scale N], or the options panel.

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
local GLOW = "uf-roguecp-frame-glow"
local GLOW_SIZE = PIP * 1.6            -- spills a little past the socket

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
    root = CreateFrame("Frame", "SwingHiderComboPoints", UIParent)
    root:SetSize(MAX_POINTS * PIP + (MAX_POINTS - 1) * GAP, PIP)
    root:SetFrameStrata("MEDIUM")
    root:EnableMouse(false)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:Hide()

    -- The glows live on their own layer under the pips, so the pulse fades
    -- only them.
    local glowLayer = CreateFrame("Frame", nil, root)
    glowLayer:SetAllPoints()
    glowLayer:SetFrameLevel(root:GetFrameLevel())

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

        -- Under the pip, so the glow rings it rather than covering the gem.
        local glow = CreateFrame("StatusBar", nil, glowLayer)
        glow:SetPoint("CENTER", pip, "CENTER")
        glow:SetSize(GLOW_SIZE, GLOW_SIZE)
        glow:SetStatusBarTexture(GLOW)
        glow:SetMinMaxValues(MAX_POINTS - 1, MAX_POINTS)
        glow:SetValue(0)

        pips[i] = { socket = socket, gem = gem, glow = glow }
    end

    -- One slow pulse for every glow; they only show while filled. Restarted
    -- on show, since hiding the frame stops it.
    local pulse = glowLayer:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.45)
    fade:SetDuration(0.8)
    fade:SetSmoothing("IN_OUT")
    glowLayer:SetScript("OnShow", function() pulse:Play() end)
    root:HookScript("OnShow", function() pulse:Play() end)

    moveLabel = root:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    moveLabel:SetPoint("BOTTOM", root, "TOP", 0, 4)
    moveLabel:SetText("Combo points: drag me, /swh cp move to lock")
    moveLabel:Hide()

    PlaceAtBase()
end

local function ShouldShow()
    local settings = Settings()
    if not settings or settings.enabled == false then return false end
    if ns.CurrentFormKey() ~= "cat" then return false end
    return UnitExists("target") and UnitCanAttack("player", "target") and true or false
end

local function SetPoints(count)
    local glowOn = not (Settings() and Settings().glow == false)
    for _, pip in ipairs(pips) do
        pip.socket:SetValue(count)
        pip.gem:SetValue(count)
        pip.glow:SetValue(count)
        pip.glow:SetShown(glowOn)
    end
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

-- Called from SwingHider.lua once saved settings are loaded.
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
        print("SwingHider: combat started, combo points locked where they were.")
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
            print(("SwingHider: combo point UI scale is %.2f. Use /swh cp scale 1.2 (%.1f to %.1f)."):format(Scale(), MIN_SCALE, MAX_SCALE))
            return
        end
        settings.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, n))
        PlaceAtBase()
        print(("SwingHider: combo point UI scale set to %.2f."):format(settings.scale))
        return
    end
    if arg == "glow" then
        if settings.glow == false then settings.glow = nil else settings.glow = false end
        print(("SwingHider: combo point glow %s."):format(settings.glow == false and "|cffff0000off|r" or "|cff00ff00on|r"))
        Update()
        return
    end
    if arg == "move" then
        if moving then
            SetMoving(false)
            print("SwingHider: combo points locked. Position saved.")
        elseif InCombatLockdown() or UnitAffectingCombat("player") then
            print("SwingHider: can't move the combo points in combat. Try again after the fight.")
        else
            SetMoving(true)
            print("SwingHider: combo points unlocked. Drag them, then type /swh cp move to lock them.")
        end
        return
    elseif arg == "reset" then
        settings.pos, settings.scale = nil, nil
        PlaceAtBase()
        print("SwingHider: combo points are back in their default spot and size.")
        return
    elseif arg == "on" then
        settings.enabled = nil
    elseif arg == "off" then
        settings.enabled = false
    else
        if settings.enabled == false then settings.enabled = nil else settings.enabled = false end
    end
    print(("SwingHider: combo points %s."):format(settings.enabled == false and "|cffff0000off|r" or "|cff00ff00on|r"))
    Update()
end

-- /swh cp [on|off|glow|move|reset|scale N]
function ns.ComboCommand(arg)
    Command(arg)
    if ns.NotifySettings then ns.NotifySettings() end
end

function ns.ComboStatus()
    local x, y = BaseOffset()
    return ("shown=%s enabled=%s glow=%s moving=%s pos=%d,%d scale=%.2f"):format(tostring(root:IsShown()),
        tostring(not (Settings() and Settings().enabled == false)),
        tostring(not (Settings() and Settings().glow == false)), tostring(moving), x, y, Scale())
end
