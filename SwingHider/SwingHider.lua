-- SwingHider: show WoW Forever's built-in swing timer only in Bear Form, in combat.
--
-- The built-in timer (Blizzard_SwingTimer) is not one frame but three separate
-- Edit Mode "windows", each with its own position, size, opacity and visibility:
--   SwingTimerMainHandFrame, SwingTimerOffHandFrame, SwingTimerRangedFrame
-- so every rule here is applied to all three.
--
-- How it hides: alpha, never Hide(). The frames live in the bottom managed-frame
-- container next to the action bars; calling Hide()/Show() on them from addon
-- code would re-run that container's layout from tainted code, which can block
-- protected action bar moves in combat. Alpha changes nothing about layout.
--
-- The one Blizzard code path that sets these frames' alpha is the Edit Mode
-- Opacity setting (EditModeSwingTimerSystemMixin:UpdateSystemSettingOpacity).
-- A SetAlpha hook records that value as the "wanted" alpha, so showing the bar
-- again restores the player's chosen opacity rather than forcing 100%.
--
-- In Edit Mode the bars always show, so they can still be moved and sized.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local FRAME_NAMES = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }

-- GetShapeshiftFormID(): 5 = Bear Form, 8 = Dire Bear Form.
local BEAR_FORM_IDS = { [5] = true, [8] = true }
-- Fallback by the form's spell: 5487 = Bear Form, 9634 = Dire Bear Form.
local BEAR_SPELL_IDS = { [5487] = true, [9634] = true }

-- GetShapeshiftFormID(): 1 = Cat Form. Spell 768 = Cat Form. (Used by Fun.lua.)
local CAT_FORM_IDS = { [1] = true }
local CAT_SPELL_IDS = { [768] = true }

local tracked = {}   -- frame -> { wanted = alpha the game/Edit Mode wants }
local applying = false

local function InForm(formIDs, spellIDs)
    if formIDs[GetShapeshiftFormID() or 0] then return true end
    local index = GetShapeshiftForm()
    if index and index > 0 then
        local _, _, _, spellID = GetShapeshiftFormInfo(index)
        if spellID and spellIDs[spellID] then return true end
    end
    return false
end

local function InBearForm()
    return InForm(BEAR_FORM_IDS, BEAR_SPELL_IDS)
end

function ns.InCatForm()
    return InForm(CAT_FORM_IDS, CAT_SPELL_IDS)
end

local function ShouldShow()
    return UnitAffectingCombat("player") and InBearForm()
end

local function ApplyFrame(frame, state, show)
    local alpha = (show or frame.isInEditMode) and state.wanted or 0
    applying = true
    frame:SetAlpha(alpha)
    applying = false
end

local function ApplyAll()
    local show = ShouldShow()
    for frame, state in pairs(tracked) do
        ApplyFrame(frame, state, show)
    end
end

local function Track(frame)
    if tracked[frame] then return end
    local state = { wanted = frame:GetAlpha() }
    tracked[frame] = state

    hooksecurefunc(frame, "SetAlpha", function(self, alpha)
        if applying then return end
        state.wanted = alpha
        ApplyFrame(self, state, ShouldShow())
    end)
    if frame.SetIsInEditMode then
        hooksecurefunc(frame, "SetIsInEditMode", function(self)
            ApplyFrame(self, state, ShouldShow())
        end)
    end
end

local function Setup()
    for _, name in ipairs(FRAME_NAMES) do
        local frame = _G[name]
        if frame then Track(frame) end
    end
    ApplyAll()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == "Blizzard_SwingTimer" then Setup() end
        return
    end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        Setup()
        return
    end
    ApplyAll()
end)

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
events:RegisterUnitEvent("UNIT_FLAGS", "player")
-- The event the built-in timer itself uses for its "In Combat" visibility.
pcall(events.RegisterEvent, events, "PLAYER_IN_COMBAT_CHANGED")

Setup()

-- /swinghider: print what the addon sees, for troubleshooting.
-- /swinghider fun: toggle fun mode. /swinghider preview: 10 s demo.
-- /swinghider move: unlock/lock the fun bar for dragging (move reset: default spot).
SLASH_SWINGHIDER1 = "/swinghider"
SLASH_SWINGHIDER2 = "/swh"
SlashCmdList.SWINGHIDER = function(msg)
    local cmd, arg = strlower(strtrim(msg or "")):match("^(%S*)%s*(.-)$")
    if cmd == "fun" or cmd == "chaos" then
        if ns.ToggleFun then ns.ToggleFun() end
        return
    elseif cmd == "preview" then
        if ns.PreviewFun then ns.PreviewFun() end
        return
    elseif cmd == "move" then
        if ns.MoveFun then ns.MoveFun(arg) end
        return
    elseif cmd ~= "" then
        print("SwingHider: /swh (status), /swh fun (toggle), /swh preview (10 s demo),"
            .. " /swh move (drag the fun bar), /swh move reset")
        return
    end
    local index = GetShapeshiftForm()
    local spellID = index and index > 0 and select(4, GetShapeshiftFormInfo(index)) or nil
    print(("SwingHider: formID=%s form=%s spell=%s bear=%s combat=%s -> %s"):format(
        tostring(GetShapeshiftFormID()), tostring(index), tostring(spellID),
        tostring(InBearForm()), tostring(UnitAffectingCombat("player") and true or false),
        ShouldShow() and "SHOW" or "HIDE"))
    if ns.FunStatus then
        print(("  cat=%s %s"):format(tostring(ns.InCatForm()), ns.FunStatus()))
    end
    for _, name in ipairs(FRAME_NAMES) do
        local frame = _G[name]
        local state = frame and tracked[frame]
        if not frame then
            print(("  %s: not found"):format(name))
        else
            print(("  %s: shown=%s alpha=%.2f wanted=%s"):format(name, tostring(frame:IsShown()),
                frame:GetAlpha(), state and ("%.2f"):format(state.wanted) or "untracked"))
        end
    end
end
