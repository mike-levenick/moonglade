-- Moonglade, a druid toolkit for WoW Forever (formerly SwingHider). This file
-- is the core: saved settings, the slash commands, and the per-form swing
-- timer. Pick, per druid form, how WoW Forever's swing timer behaves:
--   show  the built-in swing timer, in combat
--   hide  no swing timer at all
--   fun   the deliberately awful one from Fun.lua, in combat
-- Defaults: Bear Form shows, every other form hides. /mg show|hide|fun sets
-- the form you're in; add a form name (or "all") to set another.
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

local addonName, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local FRAME_NAMES = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }

-- Forms, in the order /mg lists them. "caster" is no form; "other" catches any
-- form this table doesn't recognize.
local FORMS = {
    { key = "caster",  name = "Caster",       aliases = { "human", "none", "normal", "humanoid" } },
    { key = "cat",     name = "Cat Form",     aliases = {} },
    { key = "bear",    name = "Bear Form",    aliases = { "direbear" } },
    { key = "moonkin", name = "Moonkin Form", aliases = { "boomkin", "owl" } },
    { key = "tree",    name = "Tree of Life", aliases = {} },
    { key = "travel",  name = "Travel Form",  aliases = {} },
    { key = "aquatic", name = "Aquatic Form", aliases = { "aqua", "seal" } },
    { key = "flight",  name = "Flight Form",  aliases = { "bird", "swiftflight" } },
    { key = "other",   name = "Other forms",  aliases = {} },
}
local FORM_BY_NAME = {}
for _, form in ipairs(FORMS) do
    FORM_BY_NAME[form.key] = form
    for _, alias in ipairs(form.aliases) do FORM_BY_NAME[alias] = form end
end

-- GetShapeshiftFormID() values.
local FORM_BY_ID = {
    [1] = "cat", [5] = "bear", [8] = "bear", [31] = "moonkin", [35] = "moonkin",
    [2] = "tree", [36] = "tree", [3] = "travel", [4] = "aquatic", [27] = "flight", [29] = "flight",
}
-- Fallback by the form's spell ID.
local FORM_BY_SPELL = {
    [768] = "cat", [5487] = "bear", [9634] = "bear", [24858] = "moonkin", [33891] = "tree",
    [783] = "travel", [1066] = "aquatic", [33943] = "flight", [40120] = "flight",
}

local MODES = { show = true, hide = true, fun = true }
local DEFAULT_MODES = { bear = "show" }   -- everything else: "hide"

local tracked = {}   -- frame -> { wanted = alpha the game/Edit Mode wants }
local applying = false

function ns.CurrentFormKey()
    local key = FORM_BY_ID[GetShapeshiftFormID() or 0]
    if key then return key end
    local index = GetShapeshiftForm()
    if not index or index == 0 then return "caster" end
    local _, _, _, spellID = GetShapeshiftFormInfo(index)
    return spellID and FORM_BY_SPELL[spellID] or "other"
end

local function ModeFor(key)
    local modes = ns.db and ns.db.modes
    return modes and modes[key] or DEFAULT_MODES[key] or "hide"
end

-- For the options panel (Options.lua).
ns.FORMS = FORMS
ns.ModeFor = ModeFor
function ns.DefaultMode(key)
    return DEFAULT_MODES[key] or "hide"
end

-- The current form's mode: "show", "hide" or "fun". Fun.lua reads this too.
function ns.CurrentMode()
    return ModeFor(ns.CurrentFormKey())
end

local function ShouldShow()
    return UnitAffectingCombat("player") and ns.CurrentMode() == "show"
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

local function RefreshAll()
    ApplyAll()
    if ns.FunRefresh then ns.FunRefresh() end
end

function ns.SetFormMode(key, mode)
    if not (ns.db and FORM_BY_NAME[key] and MODES[mode]) then return end
    ns.db.modes[key] = mode
    RefreshAll()
end

local function LoadDB()
    MoongladeDB = MoongladeDB or {}
    local db = MoongladeDB
    db.modes = db.modes or {}
    -- Before per-form modes, fun mode was an on/off switch for Cat Form (and was
    -- once called "obnoxious"). Carry a saved "on" over as Cat Form = fun.
    if db.fun or db.obnoxious then
        if db.modes.cat == nil then db.modes.cat = "fun" end
    end
    db.fun, db.obnoxious = nil, nil
    ns.db = db
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            LoadDB()
            if ns.HudLoaded then ns.HudLoaded() end
            if ns.BarLoaded then ns.BarLoaded() end
            if ns.AquaticLoaded then ns.AquaticLoaded() end
            RefreshAll()
        elseif arg1 == "Blizzard_SwingTimer" then
            Setup()
        end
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

local MODE_COLORS = { show = "|cff33ff33show|r", hide = "|cff999999hide|r", fun = "|cffff33ccfun|r" }

local function ModeList()
    local parts = {}
    for _, form in ipairs(FORMS) do
        parts[#parts + 1] = ("%s: %s"):format(form.name, MODE_COLORS[ModeFor(form.key)])
    end
    return table.concat(parts, ", ")
end

local function SetMode(mode, formArg)
    if not ns.db then return end
    if formArg == "all" then
        for _, form in ipairs(FORMS) do ns.db.modes[form.key] = mode end
        print(("Moonglade: every form set to %s."):format(MODE_COLORS[mode]))
    else
        local form = formArg == "" and FORM_BY_NAME[ns.CurrentFormKey()] or FORM_BY_NAME[formArg]
        if not form then
            print(("Moonglade: no form called \"%s\". Forms: caster, cat, bear, moonkin, tree,"
                .. " travel, aquatic, flight, other, or all."):format(formArg))
            return
        end
        ns.db.modes[form.key] = mode
        print(("Moonglade: %s set to %s."):format(form.name, MODE_COLORS[mode]))
    end
    RefreshAll()
    if ns.NotifySettings then ns.NotifySettings() end
end

local function PrintHelp()
    print("Moonglade: /mg settings opens the options panel."
        .. " /mg show | hide | fun [form|all] sets the swing timer for your"
        .. " current form (or the one named). /mg preview: 10 s of fun mode."
        .. " /mg move: drag the fun bar (/mg move reset)."
        .. " /mg hud: mana HUD on/off (/mg hud text: labels; /mg hud float: its own bar, then /mg hud move)."
        .. " /mg bar: cat energy + combo point bar on/off (/mg bar ticks, /mg bar dim, /mg bar glow, /mg bar move)."
        .. " /mg swim: Aquatic Form reminder on/off (/mg swim test, /mg swim sound). /mg: status.")
end

-- /moonglade (or /mg): status. See PrintHelp for the rest.
SLASH_MOONGLADE1 = "/moonglade"
SLASH_MOONGLADE2 = "/mg"
SlashCmdList.MOONGLADE = function(msg)
    local cmd, arg = strlower(strtrim(msg or "")):match("^(%S*)%s*(.-)$")
    if MODES[cmd] then
        SetMode(cmd, arg)
        return
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        if ns.OpenSettings then ns.OpenSettings() end
        return
    elseif cmd == "preview" then
        if ns.PreviewFun then ns.PreviewFun() end
        return
    elseif cmd == "move" then
        if ns.MoveFun then ns.MoveFun(arg) end
        return
    elseif cmd == "hud" then
        if ns.HudCommand then ns.HudCommand(arg) end
        return
    elseif cmd == "bar" then
        if ns.BarCommand then ns.BarCommand(arg) end
        return
    elseif cmd == "swim" or cmd == "aquatic" then
        if ns.AquaticCommand then ns.AquaticCommand(arg) end
        return
    elseif cmd ~= "" then
        PrintHelp()
        return
    end

    local key = ns.CurrentFormKey()
    local index = GetShapeshiftForm()
    local spellID = index and index > 0 and select(4, GetShapeshiftFormInfo(index)) or nil
    print(("Moonglade: %s (formID=%s spell=%s), mode %s, combat=%s"):format(
        FORM_BY_NAME[key].name, tostring(GetShapeshiftFormID()), tostring(spellID),
        MODE_COLORS[ns.CurrentMode()], tostring(UnitAffectingCombat("player") and true or false)))
    print("  " .. ModeList())
    if ns.FunStatus then print("  fun bar: " .. ns.FunStatus()) end
    if ns.HudStatus then print("  mana HUD: " .. ns.HudStatus()) end
    if ns.BarStatus then print("  power bar: " .. ns.BarStatus()) end
    if ns.AquaticStatus then print("  aquatic reminder: " .. ns.AquaticStatus()) end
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
