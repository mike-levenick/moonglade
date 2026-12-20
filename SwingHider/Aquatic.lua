-- Aquatic Form reminder: after a couple of seconds of swimming in any other
-- form, a popup above your character says "Hey dummy, go Aquatic Form!",
-- with the form's icon and (optionally) one raid-warning ping. Click it to
-- shift. It goes away the moment you shift, or leave the water.
--
-- Addons can't shapeshift for you, but a secure action button can cast a
-- spell when *you* click it, so the popup is one (SecureActionButtonTemplate,
-- type "spell", Aquatic Form).
--
-- The catch: in combat, addon code can't show or hide a secure button. So
-- the game decides, through a state driver with the macro condition
-- "[swimming,noform:N] show; hide" (N is Aquatic Form's slot on the stance
-- bar), which it keeps evaluating in combat. Addon code only sets the
-- button's alpha, which is allowed in combat: it stays invisible for the
-- first couple of seconds of swimming (so a quick dip doesn't nag), then
-- fades in with the ping. The driver is rebuilt out of combat when your
-- forms or the settings change.
--
-- Settings (ns.db.aquatic): enabled and sound (off only when false), pos.
-- /swh swim [on|off|sound|test|move|reset], or the options panel.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local AQUATIC_FORM = 1066
local AQUATIC_ICON = "Interface\\Icons\\Ability_Druid_AquaticForm"
local MESSAGE = "Hey dummy, go Aquatic Form!"
local HINT = "click to shift"
local CHECK_EVERY = 0.25    -- seconds between alpha checks
local GRACE = 2             -- seconds of swimming before it shows
local TEST_SECONDS = 5
local ICON_SIZE = 40
local DEFAULT_X, DEFAULT_Y = 0, 160   -- above your character
local RAID_WARNING_SOUND = (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959

local root, art, moveLabel, pulse
local moving, dragging = false, false
local testUntil = 0
local swimmingSince
local visible = false        -- alpha 1 (past the grace), as last set
local driverPending = false  -- a driver change waiting for combat to end
local driverCondition = "hide"

local function Settings()
    return ns.db and ns.db.aquatic
end

local function BaseOffset()
    local pos = Settings() and Settings().pos
    if pos then return pos.x, pos.y end
    return DEFAULT_X, DEFAULT_Y
end

local function InCombat()
    return InCombatLockdown()
end

-- Aquatic Form's slot on the stance bar, or nil if you don't know it.
local function AquaticIndex()
    for i = 1, (GetNumShapeshiftForms and GetNumShapeshiftForms() or 0) do
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        if spellID == AQUATIC_FORM then return i end
    end
    return nil
end

local function PlaceAtBase()
    if InCombat() then return end
    local x, y = BaseOffset()
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

-- Hand visibility to the game. Only out of combat; otherwise it waits.
local function ApplyDriver()
    if InCombat() then
        driverPending = true
        return
    end
    driverPending = false
    local settings = Settings()
    local index = AquaticIndex()
    if settings and settings.enabled ~= false and index then
        driverCondition = ("[swimming,noform:%d] show; hide"):format(index)
    else
        driverCondition = "hide"
    end
    RegisterStateDriver(root, "visibility", driverCondition)
end

-- Take visibility back from the game (test and move), out of combat.
local function HoldShown()
    UnregisterStateDriver(root, "visibility")
    root:Show()
end

local function SetVisible(on, ping)
    if on and not visible then
        pulse:Play()
        if ping and not (Settings() and Settings().sound == false) then
            PlaySound(RAID_WARNING_SOUND, "Master")
        end
    elseif not on and visible then
        pulse:Stop()
    end
    visible = on
    root:SetAlpha(on and 1 or 0)
end

local function Build()
    root = CreateFrame("Button", "SwingHiderAquaticReminder", UIParent, "SecureActionButtonTemplate")
    root:SetFrameStrata("HIGH")
    root:SetAttribute("type", "spell")
    root:SetAttribute("spell", AQUATIC_FORM)
    root:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:SetAlpha(0)
    root:Hide()

    -- The looks live on a plain child frame, so the throb animates that
    -- rather than the secure button.
    art = CreateFrame("Frame", nil, root)
    art:SetAllPoints()

    local icon = art:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(AQUATIC_ICON)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("LEFT", art, "LEFT", 0, 0)

    local text = art:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    text:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    text:SetText(MESSAGE)

    local hint = art:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -2)
    hint:SetText(HINT)

    -- Mouseover glow on the icon, like an action button.
    local highlight = root:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    highlight:SetBlendMode("ADD")
    highlight:SetAllPoints(icon)

    local width = (text.GetStringWidth and text:GetStringWidth() or 0)
    root:SetSize(ICON_SIZE + 10 + math.max(width, 300), ICON_SIZE)

    pulse = art:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local grow = pulse:CreateAnimation("Scale")
    grow:SetScaleFrom(1, 1)
    grow:SetScaleTo(1.05, 1.05)
    grow:SetDuration(0.6)
    grow:SetSmoothing("IN_OUT")

    moveLabel = art:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    moveLabel:SetPoint("BOTTOM", root, "TOP", 0, 4)
    moveLabel:SetText("Aquatic Form reminder: drag me, /swh swim move to lock")
    moveLabel:Hide()

    PlaceAtBase()
end

-- Runs a few times a second: the game shows the button while you swim; this
-- keeps it invisible for the grace period, then fades it in with the ping.
local function Tick()
    if moving then return end
    if testUntil > 0 then
        if GetTime() < testUntil then return end
        testUntil = 0
        SetVisible(false)
        ApplyDriver()
        return
    end
    if not root:IsShown() then
        swimmingSince = nil
        if visible then SetVisible(false) end
        return
    end
    swimmingSince = swimmingSince or GetTime()
    SetVisible(GetTime() - swimmingSince >= GRACE, true)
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

-- Out of combat only (callers check).
local function SetMoving(on)
    if not on and dragging then SavePosition() end
    moving = on
    moveLabel:SetShown(on)
    if on then
        testUntil = 0
        root:SetAttribute("type", nil)   -- a click while placing it shouldn't shift you
        HoldShown()
        SetVisible(true, false)
    else
        root:SetAttribute("type", "spell")
        SetVisible(false)
        ApplyDriver()
    end
end

local function StartTest()
    if moving then return end
    testUntil = GetTime() + TEST_SECONDS
    HoldShown()
    visible = false
    SetVisible(true, true)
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
function ns.AquaticLoaded()
    ns.db.aquatic = ns.db.aquatic or {}
    PlaceAtBase()
    ApplyDriver()
end

-- Re-read the settings (the options panel calls this after a change).
function ns.AquaticRefresh()
    if not Settings() then return end
    PlaceAtBase()
    if not moving and testUntil == 0 then ApplyDriver() end
end

local ticker = CreateFrame("Frame")
local sinceTick = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
    sinceTick = sinceTick + elapsed
    if sinceTick < CHECK_EVERY then return end
    sinceTick = 0
    Tick()
end)

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        -- Last moment protected changes are allowed: give visibility back.
        if moving then
            SetMoving(false)
            print("SwingHider: combat started, Aquatic Form reminder locked where it was.")
        elseif testUntil > 0 then
            testUntil = 0
            SetVisible(false)
            ApplyDriver()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if driverPending then ApplyDriver() end
        PlaceAtBase()
    elseif not moving and testUntil == 0 then
        -- Learned or lost a form: its stance bar slot may have moved.
        ApplyDriver()
    end
end)
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
events:RegisterEvent("SPELLS_CHANGED")

local function Command(arg)
    local settings = Settings()
    if not settings then return end
    if arg == "sound" then
        if settings.sound == false then settings.sound = nil else settings.sound = false end
        print(("SwingHider: Aquatic Form reminder sound %s."):format(settings.sound == false and "|cffff0000off|r" or "|cff00ff00on|r"))
        return
    end
    if arg == "test" or arg == "move" or arg == "reset" then
        if InCombat() then
            print("SwingHider: can't do that with the Aquatic Form reminder in combat. Try again after the fight.")
            return
        end
    end
    if arg == "test" then
        StartTest()
        return
    elseif arg == "move" then
        if moving then
            SetMoving(false)
            print("SwingHider: Aquatic Form reminder locked. Position saved.")
        else
            SetMoving(true)
            print("SwingHider: Aquatic Form reminder unlocked. Drag it, then type /swh swim move to lock it.")
        end
        return
    elseif arg == "reset" then
        settings.pos = nil
        PlaceAtBase()
        print("SwingHider: Aquatic Form reminder is back in its default spot.")
        return
    elseif arg == "on" then
        settings.enabled = nil
    elseif arg == "off" then
        settings.enabled = false
    elseif settings.enabled == false then
        settings.enabled = nil
    else
        settings.enabled = false
    end
    print(("SwingHider: Aquatic Form reminder %s.%s"):format(settings.enabled == false and "|cffff0000off|r" or "|cff00ff00on|r",
        InCombat() and " (takes effect after combat)" or ""))
    ApplyDriver()
end

-- /swh swim [on|off|sound|test|move|reset]
function ns.AquaticCommand(arg)
    Command(arg)
    if ns.NotifySettings then ns.NotifySettings() end
end

function ns.AquaticTest()
    Command("test")
end

function ns.AquaticStatus()
    local x, y = BaseOffset()
    return ("shown=%s visible=%s enabled=%s sound=%s swimming=%s slot=%s driver=%q pos=%d,%d"):format(
        tostring(root:IsShown()), tostring(visible),
        tostring(not (Settings() and Settings().enabled == false)),
        tostring(not (Settings() and Settings().sound == false)),
        tostring(IsSwimming() and true or false), tostring(AquaticIndex()), driverCondition, x, y)
end
