-- Options panel: Esc > Options > AddOns > SwingHider, or /swh settings.
--
-- Every control is a proxy setting over SwingHiderDB, so the slash commands
-- and the panel edit the same values. When a slash command changes something,
-- ns.NotifySettings() tells the panel to re-read it.
--
-- Defaults live with the code that uses them (SwingHider.lua for form modes,
-- Hud.lua for the HUD); the getters here only translate "unset" to those
-- defaults so the panel shows the right value.

local _, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end
if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterProxySetting
        and CreateSettingsListSectionHeaderInitializer and CreateSettingsButtonInitializer) then
    return
end

local category, layout = Settings.RegisterVerticalLayoutCategory("SwingHider")
local variables = {}

local function Proxy(key, varType, name, default, get, set)
    local variable = "SwingHider_" .. key
    variables[#variables + 1] = variable
    return Settings.RegisterProxySetting(category, variable, varType, name, default, get, set)
end

-- Dropdown choices: { { value, label, tooltip }, ... }
local function Choices(list)
    return function()
        local container = Settings.CreateControlTextContainer()
        for _, choice in ipairs(list) do container:Add(choice[1], choice[2], choice[3]) end
        return container:GetData()
    end
end

local function Header(text)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
end

local function Button(name, buttonText, onClick, tooltip)
    local initializer = CreateSettingsButtonInitializer(name, buttonText, onClick, tooltip, true)
    layout:AddInitializer(initializer)
    return initializer
end

-- Grey out a control unless every predicate holds; the first predicate's
-- control is shown as its parent (indented under it).
local function DependsOn(initializer, parent, ...)
    initializer:SetParentInitializer(parent)
    for i = 1, select("#", ...) do
        initializer:AddModifyPredicate((select(i, ...)))
    end
end

------------------------------------------------------------------------------
-- Swing timer
------------------------------------------------------------------------------

Header("Swing timer")

local MODE_CHOICES = Choices({
    { "show", "Show", "The built-in swing timer, in combat." },
    { "hide", "Hide", "No swing timer." },
    { "fun", "Fun", "The deliberately ridiculous swing timer, in combat." },
})

for _, form in ipairs(ns.FORMS) do
    local setting = Proxy("Mode_" .. form.key, Settings.VarType.String, form.name, ns.DefaultMode(form.key),
        function() return ns.ModeFor(form.key) end,
        function(value) ns.SetFormMode(form.key, value) end)
    Settings.CreateDropdown(category, setting, MODE_CHOICES,
        ("What the swing timer does in %s."):format(form.key == "other" and "forms not listed here" or form.name))
end

Button("Preview fun mode", "Preview", function() ns.PreviewFun() end,
    "Ten seconds of fun mode, anywhere, in or out of combat.")
Button("Fun bar position", "Move", function() ns.MoveFun("") end,
    "Unlock the fun bar so you can drag it (out of combat). Press again, or type /swh move, to lock it.")
Button("Reset fun bar position", "Reset", function() ns.MoveFun("reset") end,
    "Put the fun bar back in its default spot.")

------------------------------------------------------------------------------
-- Mana HUD
------------------------------------------------------------------------------

Header("Mana HUD")

local function Hud()
    return ns.db and ns.db.hud
end

-- A HUD value, or its default when unset.
local function Get(key, default)
    return function()
        local hud = Hud()
        local value = hud and hud[key]
        if value == nil then return default end
        return value
    end
end

-- Store a HUD value (nil when it equals the unset default, to keep the saved
-- file tidy) and redraw.
local function Set(key, unsetValue)
    return function(value)
        local hud = Hud()
        if not hud then return end
        if value == unsetValue then hud[key] = nil else hud[key] = value end
        ns.HudRefresh()
    end
end

local function HudSetting(key, varType, name, default)
    -- The default is also what "unset" means in SwingHiderDB.
    return Proxy("Hud_" .. key, varType, name, default, Get(key, default), Set(key, default))
end

local enabled = HudSetting("enabled", Settings.VarType.Boolean, "Show the mana HUD", true)
local enabledInit = Settings.CreateCheckbox(category, enabled,
    "While you're in a form that costs mana, show whether you can drop out, heal, and shift straight back.")
local function IsEnabled() return enabled:GetValue() end

local placement = Proxy("Hud_placement", Settings.VarType.String, "Placement", "frame",
    function() local hud = Hud(); return hud and hud.float and "float" or "frame" end,
    function(value)
        local hud = Hud()
        if not hud then return end
        hud.float = (value == "float") or nil
        ns.HudRefresh()
    end)
local placementInit = Settings.CreateDropdown(category, placement, Choices({
    { "frame", "On the player frame",
        "Cat and Bear Form: a third mana bar under Energy or Rage. Other forms: marks on the stock mana bar." },
    { "float", "Floating bar", "Its own small bar that you can move and resize." },
}), "Where the mana HUD draws.")
DependsOn(placementInit, enabledInit, IsEnabled)
local function IsFloating() return placement:GetValue() == "float" end

local ticks = HudSetting("ticks", Settings.VarType.Boolean, "Notches", true)
DependsOn(Settings.CreateCheckbox(category, ticks,
    "Gold marks on the bar at the mana you need for Rejuvenation, Healing Touch, or both, plus the form."),
    enabledInit, IsEnabled)

local dim = HudSetting("dim", Settings.VarType.Boolean, "Dim when you can't shift back", true)
DependsOn(Settings.CreateCheckbox(category, dim,
    "Darken the bar when you can't afford even Rejuvenation plus the form."
    .. " (The stock mana bar in Travel, Moonkin and other mana forms is never recolored.)"),
    enabledInit, IsEnabled)

local hover = HudSetting("hoverNumbers", Settings.VarType.Boolean, "Mana numbers on hover", true)
DependsOn(Settings.CreateCheckbox(category, hover,
    "Hover the Cat and Bear mana bar to see your mana."),
    enabledInit, IsEnabled)

local text = HudSetting("text", Settings.VarType.Boolean, "Label", false)
local textInit = Settings.CreateCheckbox(category, text,
    "Spell out what you can afford: \"Rejuv\", \"Rejuv or Touch\", \"Rejuv + Touch\", or \"Stay in form\" in red.")
DependsOn(textInit, enabledInit, IsEnabled)

local textPos = HudSetting("textPos", Settings.VarType.String, "Label position", "on")
DependsOn(Settings.CreateDropdown(category, textPos, Choices({
    { "on", "On the bar", "Inside the bar. It steps aside while mana numbers show there." },
    { "below", "Below the bar", "Just under the bar (or under the player frame)." },
}), "Where the label goes."), textInit, IsEnabled, function() return text:GetValue() end)

local scale = HudSetting("scale", Settings.VarType.Number, "Floating bar size", 1)
local scaleOptions = Settings.CreateSliderOptions(0.5, 3, 0.05)
if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
    scaleOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
        function(value) return ("%.2f"):format(value) end)
end
DependsOn(Settings.CreateSlider(category, scale, scaleOptions, "Size of the floating bar."),
    placementInit, IsEnabled, IsFloating)

DependsOn(Button("Floating bar position", "Move", function() ns.HudCommand("move") end,
    "Unlock the floating bar so you can drag it (out of combat). Press again, or type /swh hud move, to lock it."),
    placementInit, IsEnabled, IsFloating)
DependsOn(Button("Reset floating bar", "Reset", function() ns.HudCommand("reset") end,
    "Put the floating bar back in its default spot and size."),
    placementInit, IsEnabled, IsFloating)

------------------------------------------------------------------------------
-- Combo points
------------------------------------------------------------------------------

Header("Combo points")

local function Combo()
    return ns.db and ns.db.combo
end

local comboOn = Proxy("Combo_enabled", Settings.VarType.Boolean, "Show combo points", true,
    function() local c = Combo(); return not (c and c.enabled == false) end,
    function(value)
        local c = Combo()
        if not c then return end
        if value then c.enabled = nil else c.enabled = false end
        ns.ComboRefresh()
    end)
local comboInit = Settings.CreateCheckbox(category, comboOn,
    "Five small pips under your character in Cat Form while you have something to attack.")
local function ComboOn() return comboOn:GetValue() end

local comboGlow = Proxy("Combo_glow", Settings.VarType.Boolean, "Glow", true,
    function() local c = Combo(); return not (c and c.glow == false) end,
    function(value)
        local c = Combo()
        if not c then return end
        if value then c.glow = nil else c.glow = false end
        ns.ComboRefresh()
    end)
local comboGlowInit = Settings.CreateCheckbox(category, comboGlow,
    "Make the combo points glow when you have all five.")
DependsOn(comboGlowInit, comboInit, ComboOn)

local comboGlowStyle = Proxy("Combo_glowStyle", Settings.VarType.String, "Glow style", "round",
    function() local c = Combo(); return c and c.glowStyle or "round" end,
    function(value)
        local c = Combo()
        if not c then return end
        if value == "round" then c.glowStyle = nil else c.glowStyle = value end
        ns.ComboRefresh()
    end)
DependsOn(Settings.CreateDropdown(category, comboGlowStyle, Choices({
    { "round", "Proc, rounded", "The sparkle action buttons get when a spell procs, trimmed to a circle." },
    { "square", "Proc, square", "The same sparkle, as Blizzard draws it (for square buttons)." },
    { "ring", "Ring", "The round glow retail uses on druid combo points, gently pulsing." },
}), "How the combo points glow at five. Use the combo point Move button to preview it."),
    comboGlowInit, ComboOn, function() return comboGlow:GetValue() end)

local comboScale = Proxy("Combo_scale", Settings.VarType.Number, "UI scale", 1,
    function() local c = Combo(); return c and c.scale or 1 end,
    function(value)
        local c = Combo()
        if not c then return end
        c.scale = (value ~= 1) and value or nil
        ns.ComboRefresh()
    end)
local comboScaleOptions = Settings.CreateSliderOptions(0.5, 3, 0.05)
if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
    comboScaleOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
        function(value) return ("%.2f"):format(value) end)
end
DependsOn(Settings.CreateSlider(category, comboScale, comboScaleOptions, "Size of the combo points. 1 is the stock combo point size."),
    comboInit, ComboOn)
DependsOn(Button("Combo point position", "Move", function() ns.ComboCommand("move") end,
    "Unlock the combo points so you can drag them (out of combat). Press again, or type /swh cp move, to lock them."),
    comboInit, ComboOn)
DependsOn(Button("Reset combo points", "Reset", function() ns.ComboCommand("reset") end,
    "Put the combo points back in their default spot and size."),
    comboInit, ComboOn)

------------------------------------------------------------------------------
-- Aquatic Form reminder
------------------------------------------------------------------------------

Header("Aquatic Form reminder")

local function Aquatic()
    return ns.db and ns.db.aquatic
end

-- An on-by-default flag stored as false when off, nil when on.
local function AquaticFlag(key, name)
    return Proxy("Aquatic_" .. key, Settings.VarType.Boolean, name, true,
        function() local a = Aquatic(); return not (a and a[key] == false) end,
        function(value)
            local a = Aquatic()
            if not a then return end
            if value then a[key] = nil else a[key] = false end
            ns.AquaticRefresh()
        end)
end

local aquaticOn = AquaticFlag("enabled", "Remind me to use Aquatic Form")
local aquaticInit = Settings.CreateCheckbox(category, aquaticOn,
    "After a couple of seconds of swimming in any other form: \"Hey dummy, go Aquatic Form!\" Click it to shift.")
local function AquaticOn() return aquaticOn:GetValue() end
DependsOn(Settings.CreateCheckbox(category, AquaticFlag("sound", "Sound"),
    "Play one raid-warning ping when the reminder appears."), aquaticInit, AquaticOn)
DependsOn(Button("Test the reminder", "Test", function() ns.AquaticTest() end,
    "Show the reminder for five seconds (out of combat)."), aquaticInit, AquaticOn)
DependsOn(Button("Reminder position", "Move", function() ns.AquaticCommand("move") end,
    "Unlock the reminder so you can drag it (out of combat). Press again, or type /swh swim move, to lock it."),
    aquaticInit, AquaticOn)
DependsOn(Button("Reset reminder position", "Reset", function() ns.AquaticCommand("reset") end,
    "Put the reminder back in its default spot."), aquaticInit, AquaticOn)

Settings.RegisterAddOnCategory(category)

function ns.OpenSettings()
    Settings.OpenToCategory(category:GetID())
end

-- After a slash command changes a value, have the panel re-read everything.
function ns.NotifySettings()
    for _, variable in ipairs(variables) do
        Settings.NotifyUpdate(variable)
    end
end
