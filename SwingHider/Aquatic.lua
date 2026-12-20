-- Aquatic Form reminder: after a couple of seconds of swimming in any other
-- form, a popup above your character says "Hey dummy, go Aquatic Form!",
-- with the form's icon and (optionally) one raid-warning ping. It goes away
-- the moment you shift, or leave the water.
--
-- Addons can't shapeshift for you, so it only nags. There's no event for
-- starting to swim, so a small timer checks IsSwimming() twice a second.
--
-- Settings (ns.db.aquatic): enabled and sound (off only when false), pos.
-- /swh swim [on|off|sound|test|move|reset], or the options panel.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local AQUATIC_FORM = 1066
local AQUATIC_ICON = "Interface\\Icons\\Ability_Druid_AquaticForm"
local MESSAGE = "Hey dummy, go Aquatic Form!"
local CHECK_EVERY = 0.5     -- seconds between swim checks
local GRACE = 2             -- seconds of swimming before it nags
local TEST_SECONDS = 5
local DEFAULT_X, DEFAULT_Y = 0, 160   -- above your character
local RAID_WARNING_SOUND = (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959

local root, moveLabel, pulse
local moving, dragging = false, false
local swimmingSince, testUntil = nil, 0
local wasShown = false

local function Settings()
    return ns.db and ns.db.aquatic
end

local function BaseOffset()
    local pos = Settings() and Settings().pos
    if pos then return pos.x, pos.y end
    return DEFAULT_X, DEFAULT_Y
end

local function PlaceAtBase()
    local x, y = BaseOffset()
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function KnowsAquaticForm()
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = pcall(C_SpellBook.IsSpellKnown, AQUATIC_FORM)
        if ok then return known and true or false end
    end
    return C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo("Aquatic Form") ~= nil or false
end

-- Swimming, out of Aquatic Form, and you could shift into it.
local function ShouldNag()
    local settings = Settings()
    if not settings or settings.enabled == false then return false end
    if not IsSwimming() or ns.CurrentFormKey() == "aquatic" then return false end
    if UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return false end
    return KnowsAquaticForm()
end

local function Build()
    root = CreateFrame("Frame", "SwingHiderAquaticReminder", UIParent)
    root:SetSize(360, 40)
    root:SetFrameStrata("HIGH")
    root:EnableMouse(false)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:Hide()

    local text = root:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    text:SetPoint("CENTER", root, "CENTER", 18, 0)
    text:SetText(MESSAGE)

    local icon = root:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(AQUATIC_ICON)
    icon:SetSize(32, 32)
    icon:SetPoint("RIGHT", text, "LEFT", -8, 0)

    -- A gentle throb, so it reads as "do something" without flashing.
    pulse = root:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local grow = pulse:CreateAnimation("Scale")
    grow:SetScaleFrom(1, 1)
    grow:SetScaleTo(1.06, 1.06)
    grow:SetDuration(0.6)
    grow:SetSmoothing("IN_OUT")

    moveLabel = root:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    moveLabel:SetPoint("BOTTOM", root, "TOP", 0, 4)
    moveLabel:SetText("Aquatic Form reminder: drag me, /swh swim move to lock")
    moveLabel:Hide()

    PlaceAtBase()
end

local function SetShown(show)
    if show == root:IsShown() then return end
    root:SetShown(show)
    if show then
        pulse:Play()
    else
        pulse:Stop()
    end
end

local function Update()
    if moving then
        moveLabel:Show()
        SetShown(true)
        return
    end
    moveLabel:Hide()

    local show = GetTime() < testUntil
    if not show and ShouldNag() then
        swimmingSince = swimmingSince or GetTime()
        show = GetTime() - swimmingSince >= GRACE
    elseif not show then
        swimmingSince = nil
    end

    -- One ping each time it appears, not on every check.
    if show and not wasShown and not (Settings() and Settings().sound == false) then
        PlaySound(RAID_WARNING_SOUND, "Master")
    end
    wasShown = show
    SetShown(show)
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
    wasShown = true   -- no ping for the move preview, nor right after it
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
function ns.AquaticLoaded()
    ns.db.aquatic = ns.db.aquatic or {}
    PlaceAtBase()
    Update()
end

function ns.AquaticRefresh()
    if not Settings() then return end
    PlaceAtBase()
    Update()
end

local ticker = CreateFrame("Frame")
local elapsedSince = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
    elapsedSince = elapsedSince + elapsed
    if elapsedSince < CHECK_EVERY then return end
    elapsedSince = 0
    Update()
end)

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" and moving then
        SetMoving(false)
        print("SwingHider: combat started, Aquatic Form reminder locked where it was.")
    end
    Update()
end)
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")   -- hide at once when you shift

local function Command(arg)
    local settings = Settings()
    if not settings then return end
    if arg == "test" then
        testUntil = GetTime() + TEST_SECONDS
        wasShown = false
        Update()
        return
    elseif arg == "sound" then
        if settings.sound == false then settings.sound = nil else settings.sound = false end
        print(("SwingHider: Aquatic Form reminder sound %s."):format(settings.sound == false and "|cffff0000off|r" or "|cff00ff00on|r"))
        return
    elseif arg == "move" then
        if moving then
            SetMoving(false)
            print("SwingHider: Aquatic Form reminder locked. Position saved.")
        elseif InCombatLockdown() or UnitAffectingCombat("player") then
            print("SwingHider: can't move the Aquatic Form reminder in combat. Try again after the fight.")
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
    else
        if settings.enabled == false then settings.enabled = nil else settings.enabled = false end
    end
    print(("SwingHider: Aquatic Form reminder %s."):format(settings.enabled == false and "|cffff0000off|r" or "|cff00ff00on|r"))
    Update()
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
    return ("shown=%s enabled=%s sound=%s swimming=%s known=%s pos=%d,%d"):format(tostring(root:IsShown()),
        tostring(not (Settings() and Settings().enabled == false)),
        tostring(not (Settings() and Settings().sound == false)),
        tostring(IsSwimming() and true or false), tostring(KnowsAquaticForm()), x, y)
end
