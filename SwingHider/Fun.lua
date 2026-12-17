-- Fun mode: a deliberately awful swing timer, shown only in Cat Form while
-- in combat. Toggle with /swh fun, try it anywhere with /swh preview.
--
-- This is its own frame, not Blizzard's bars, so none of it touches the
-- managed action bar layout (see the taint note in SwingHider.lua). Mouse is
-- disabled on everything so it can never eat a click. Its OnUpdate only runs
-- while it is shown, so with the mode off it costs nothing.
--
-- /swh move unlocks it for dragging (out of combat only) and saves the spot;
-- it locks itself again when combat starts so it never eats a click in a fight.
--
-- Swing timing comes from PLAYER_SWING, the same event the built-in timer uses.
-- (The combat log is restricted for addons on this client, so it's not used.)
--
-- The full-screen flash is capped at about 3 per second and sits under the
-- rest of the UI. Ugly is the goal, a seizure risk on stream is not.

local addonName, ns = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then return end

local WHITE = "Interface\\Buttons\\WHITE8X8"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local SPARK_TEXTURE = "Interface\\CastingBar\\UI-CastingBar-Spark"
local CAT_ICON = "Interface\\Icons\\Ability_Druid_CatForm"
local FONTS = { "Fonts\\SKURRI.TTF", "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF" }

local MAIN_HAND = (Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand) or 0
local DEFAULT_X, DEFAULT_Y = 0, 180   -- offset from screen center
local PREVIEW_SECONDS = 10
local PREVIEW_SPEED = 1.0
local FLASH_MIN_GAP = 0.34   -- seconds; keeps the full-screen flash under 3 per second
local FLASH_PEAK = 0.35

-- Sound kit IDs (not SOUNDKIT names, so they work whichever table the client loads):
-- raid warning, ready check, group invite, whisper, alarm clock, quest complete, coins.
local SWING_SOUNDS = { 8959, 8960, 880, 3081, 12867, 878, 120 }

local POP_WORDS = {
    "SWING!!", "SCRATCH!", "MEOW", "BONK", "RAWR!!1", "CLAW", "NYA~", "WHAP",
    "*hiss*", "POW", "AUTO ATTACK!!!", "swing :)", "MROWR", "BAP",
}

local FACTS = {
    "Fun fact: cats sleep 16 hours a day. This bar does not.",
    "This UI passed zero (0) design reviews.",
    "Kerning? Never heard of her.",
    "Contrast ratio: yes.",
    "Design system: vibes.",
    "Padding: whatever was left over.",
    "Swing timers are a social construct.",
    "Pro tip: blink less.",
    "Accessibility audit scheduled for never.",
    "Now in four fonts at once.",
    "Have you tried turning your eyes off and on again?",
    "Alignment is a suggestion.",
    "Every pixel was placed with spite.",
    "Brought to you by Fonts\\MORPHEUS.TTF",
}

local random, sin, floor, min, max = math.random, math.sin, math.floor, math.min, math.max

local db
local root, bar, spark, catIcon, title, countdown, combo, ticker, barText
local flashFrame, flashTex
local borders = {}
local pops = {}
local confetti = {}

local swingStart, swingDuration
local lastDuration = PREVIEW_SPEED
local comboCount = 0
local kick = 0
local spin = 0
local clock = 0
local flashAlpha, lastFlash = 0, 0
local previewUntil, nextFakeSwing = 0, 0
local moving, dragging = false, false

-- Hue 0..1 at full saturation and value.
local function Hue(h)
    h = (h % 1) * 6
    local i, f = floor(h), h - floor(h)
    if i == 0 then return 1, f, 0
    elseif i == 1 then return 1 - f, 1, 0
    elseif i == 2 then return 0, 1, f
    elseif i == 3 then return 0, 1 - f, 1
    elseif i == 4 then return f, 0, 1
    end
    return 1, 0, 1 - f
end

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function BaseOffset()
    local pos = db and db.pos
    if pos then return pos.x, pos.y end
    return DEFAULT_X, DEFAULT_Y
end

local function PlaceAtBase()
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", BaseOffset())
end

-- Called when a drag ends: store the bar's center as an offset from screen center.
local function SavePosition()
    dragging = false
    root:StopMovingOrSizing()
    pcall(root.SetUserPlaced, root, false)   -- we save it ourselves; keep it out of layout-cache
    local cx, cy = root:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (cx and ux) then return end
    local scale = root:GetScale()
    db.pos = { x = floor(cx * scale - ux + 0.5), y = floor(cy * scale - uy + 0.5) }
    PlaceAtBase()
end

-- A font object first, so the string always has a font even if SetFont fails.
local function Text(parent, path, size, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    fs:SetFont(path, size, flags)
    return fs
end

local function Rect(parent, layer)
    local tex = parent:CreateTexture(nil, layer)
    tex:SetTexture(WHITE)
    return tex
end

local function Build()
    root = CreateFrame("Frame", "SwingHiderFunFrame", UIParent)
    root:SetSize(440, 40)
    root:SetPoint("CENTER", UIParent, "CENTER", DEFAULT_X, DEFAULT_Y)
    root:SetFrameStrata("HIGH")
    root:EnableMouse(false)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:SetScript("OnDragStart", function(self)
        if not moving then return end
        dragging = true
        self:StartMoving()
    end)
    root:SetScript("OnDragStop", function()
        if dragging then SavePosition() end
    end)
    root:Hide()

    local bg = Rect(root, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetVertexColor(0.08, 0, 0.12, 0.9)

    -- A border where every side is a different thickness. On purpose.
    local top = Rect(root, "BORDER")
    top:SetPoint("BOTTOMLEFT", root, "TOPLEFT", -9, 0)
    top:SetPoint("BOTTOMRIGHT", root, "TOPRIGHT", 2, 0)
    top:SetHeight(5)
    local bottom = Rect(root, "BORDER")
    bottom:SetPoint("TOPLEFT", root, "BOTTOMLEFT", -9, 0)
    bottom:SetPoint("TOPRIGHT", root, "BOTTOMRIGHT", 2, 0)
    bottom:SetHeight(3)
    local left = Rect(root, "BORDER")
    left:SetPoint("TOPRIGHT", root, "TOPLEFT")
    left:SetPoint("BOTTOMRIGHT", root, "BOTTOMLEFT")
    left:SetWidth(9)
    local right = Rect(root, "BORDER")
    right:SetPoint("TOPLEFT", root, "TOPRIGHT")
    right:SetPoint("BOTTOMLEFT", root, "BOTTOMRIGHT")
    right:SetWidth(2)
    borders = { top, right, bottom, left }

    bar = CreateFrame("StatusBar", nil, root)
    bar:SetPoint("TOPLEFT", 3, -3)
    bar:SetPoint("BOTTOMRIGHT", -3, 3)
    bar:SetStatusBarTexture(BAR_TEXTURE)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)

    local fill = bar:GetStatusBarTexture()
    spark = bar:CreateTexture(nil, "OVERLAY")
    spark:SetTexture(SPARK_TEXTURE)
    spark:SetBlendMode("ADD")
    spark:SetSize(40, 100)
    spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)

    catIcon = bar:CreateTexture(nil, "OVERLAY", nil, 7)
    catIcon:SetTexture(CAT_ICON)
    catIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    catIcon:SetSize(58, 58)
    catIcon:SetPoint("CENTER", fill, "RIGHT", 0, 0)

    local overlay = CreateFrame("Frame", nil, root)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(bar:GetFrameLevel() + 5)
    root.overlay = overlay

    title = Text(overlay, "Fonts\\MORPHEUS.TTF", 26, "OUTLINE")
    title:SetPoint("BOTTOMLEFT", root, "TOPLEFT", -4, 8)
    title:SetText("~*~ SWING TIMER ~*~")

    countdown = Text(overlay, "Fonts\\SKURRI.TTF", 34, "THICKOUTLINE")
    countdown:SetPoint("BOTTOMRIGHT", root, "TOPRIGHT", 11, 2)

    barText = Text(overlay, "Fonts\\SKURRI.TTF", 20, "OUTLINE")
    barText:SetPoint("CENTER", root, "CENTER", 7, -1)

    combo = Text(overlay, "Fonts\\FRIZQT__.TTF", 18, "OUTLINE")
    combo:SetPoint("TOPLEFT", root, "BOTTOMLEFT", 17, -9)

    ticker = Text(overlay, "Fonts\\ARIALN.TTF", 13, "")
    ticker:SetPoint("TOP", root, "BOTTOM", -23, -36)
    ticker:SetTextColor(1, 1, 0.2)

    for i = 1, 5 do
        local holder = CreateFrame("Frame", nil, overlay)
        holder:SetSize(1, 1)
        holder:Hide()
        holder.text = Text(holder, FONTS[1], 30, "THICKOUTLINE")
        holder.text:SetPoint("CENTER")
        pops[i] = holder
    end

    for i = 1, 48 do
        local tex = Rect(overlay, "OVERLAY")
        tex:SetSize(7, 7)
        tex:Hide()
        confetti[i] = { tex = tex, life = 0 }
    end

    -- Under every other UI element, over the game world.
    flashFrame = CreateFrame("Frame", nil, UIParent)
    flashFrame:SetAllPoints(UIParent)
    flashFrame:SetFrameStrata("BACKGROUND")
    flashFrame:EnableMouse(false)
    flashFrame:Hide()
    flashTex = flashFrame:CreateTexture(nil, "BACKGROUND")
    flashTex:SetAllPoints()
    flashTex:SetTexture(WHITE)
    flashTex:SetBlendMode("ADD")
    flashTex:SetAlpha(0)
end

local function ClearEffects()
    for _, holder in ipairs(pops) do holder:Hide(); holder.life = nil end
    for _, c in ipairs(confetti) do c.tex:Hide(); c.life = 0 end
    flashAlpha = 0
    flashTex:SetAlpha(0)
end

local function ResetCombat()
    swingStart, swingDuration = nil, nil
    comboCount = 0
    combo:SetText("COMBO x0")
    ticker:SetText(FACTS[random(#FACTS)])
end

local function Pop()
    local holder
    for _, h in ipairs(pops) do
        if not h.life then holder = h; break end
    end
    holder = holder or pops[random(#pops)]
    holder.life, holder.age = 0.9, 0
    holder.x, holder.y = random(-220, 220), random(30, 110)
    holder.text:SetFont(FONTS[random(#FONTS)], random(44, 60), "THICKOUTLINE")
    holder.text:SetText(POP_WORDS[random(#POP_WORDS)])
    holder.text:SetTextColor(Hue(random()))
    holder:Show()
end

local function Burst()
    local x = root:GetWidth() / 2 - 6
    local emitted = 0
    for _, c in ipairs(confetti) do
        if c.life <= 0 then
            c.life = 0.6 + random() * 0.6
            c.x, c.y = x, 0
            c.vx, c.vy = -350 + random() * 500, 150 + random() * 380
            c.tex:SetVertexColor(Hue(random()))
            c.tex:Show()
            emitted = emitted + 1
            if emitted >= 18 then break end
        end
    end
end

local function CanShow()
    if moving then return true end
    if GetTime() < previewUntil then return true end
    return db ~= nil and db.fun and UnitAffectingCombat("player") and ns.InCatForm()
end

local function Refresh()
    local show = CanShow() and true or false
    if show == root:IsShown() then return end
    if show then
        root:Show()
        flashFrame:Show()
    else
        root:Hide()
        flashFrame:Hide()
        ClearEffects()
    end
end

local function Swing(duration)
    if IsSecret(duration) or type(duration) ~= "number" or duration <= 0 then
        duration = lastDuration
    end
    lastDuration = duration
    local now = GetTime()
    swingStart, swingDuration = now, duration

    Refresh()
    if not root:IsShown() then return end

    comboCount = comboCount + 1
    combo:SetFont(FONTS[random(#FONTS)], random(15, 27), "OUTLINE")
    combo:SetFormattedText("COMBO x%d", comboCount)
    combo:SetTextColor(Hue(random()))
    ticker:SetText(FACTS[random(#FACTS)])
    kick = 18

    if now - lastFlash >= FLASH_MIN_GAP then
        flashTex:SetVertexColor(Hue(random()))
        flashAlpha = FLASH_PEAK
        lastFlash = now
    end

    Pop()
    Burst()
    pcall(PlaySound, SWING_SOUNDS[random(#SWING_SOUNDS)], "Master")
end

local function OnUpdate(_, elapsed)
    clock = clock + elapsed
    local now = GetTime()

    if previewUntil > 0 then
        if now >= previewUntil then
            previewUntil = 0
            Refresh()
            if not root:IsShown() then ResetCombat(); return end
        elseif now >= nextFakeSwing then
            nextFakeSwing = now + PREVIEW_SPEED
            Swing(PREVIEW_SPEED)
        end
    end

    local progress, remaining = 0, nil
    if swingStart then
        remaining = swingStart + swingDuration - now
        progress = min(1, (now - swingStart) / swingDuration)
    end

    bar:SetValue(progress)
    bar:SetStatusBarColor(Hue(clock * 0.9))
    spark:SetAlpha(0.5 + 0.5 * sin(clock * 25))

    if not remaining then
        countdown:SetText("???")
        barText:SetText("WAITING FOR VIOLENCE")
    elseif remaining >= 0 then
        countdown:SetFormattedText("%.3fs", remaining)
        barText:SetFormattedText("%.1f%% SWUNG", progress * 100)
    else
        countdown:SetFormattedText("LATE %.3fs", remaining)
        barText:SetText("SWING OVERDUE!!")
    end
    if moving then
        barText:SetText("DRAG ME  /swh move to lock")
    end
    countdown:SetTextColor(Hue(clock * 1.7 + 0.5))
    title:SetTextColor(Hue(clock * 0.5 + 0.25))
    barText:SetTextColor(Hue(clock * 2.3))

    for i, tex in ipairs(borders) do
        tex:SetVertexColor(Hue(clock * (0.3 + i * 0.37)))
    end

    spin = spin + elapsed * (4 + 30 * progress * progress)
    catIcon:SetRotation(spin)

    -- Shake harder as the swing comes due, with a big jolt on every hit.
    -- Held still while it's being moved, so it can be dragged and placed precisely.
    kick = max(0, kick - elapsed * 40)
    if not moving then
        local amp = 1.5 + 9 * progress * progress * progress + kick
        local x, y = BaseOffset()
        root:ClearAllPoints()
        root:SetPoint("CENTER", UIParent, "CENTER", x + (random() * 2 - 1) * amp, y + (random() * 2 - 1) * amp)
        root:SetScale(1 + 0.06 * sin(clock * 9))
    end

    flashAlpha = max(0, flashAlpha - elapsed * 2.2)
    flashTex:SetAlpha(flashAlpha)

    for _, holder in ipairs(pops) do
        if holder.life then
            holder.age = holder.age + elapsed
            local f = holder.age / holder.life
            if f >= 1 then
                holder.life = nil
                holder:Hide()
            else
                local scale = 0.5 + 2.5 * f
                holder:SetScale(scale)
                holder:ClearAllPoints()
                holder:SetPoint("CENTER", root, "CENTER", holder.x / scale, (holder.y + 90 * f) / scale)
                holder:SetAlpha(f < 0.5 and 1 or (1 - f) * 2)
            end
        end
    end

    for _, c in ipairs(confetti) do
        if c.life > 0 then
            c.life = c.life - elapsed
            if c.life <= 0 then
                c.tex:Hide()
            else
                c.vy = c.vy - 900 * elapsed
                c.x, c.y = c.x + c.vx * elapsed, c.y + c.vy * elapsed
                c.tex:ClearAllPoints()
                c.tex:SetPoint("CENTER", root, "CENTER", c.x, c.y)
            end
        end
    end
end

Build()
ResetCombat()
root:SetScript("OnUpdate", OnUpdate)

local TAG = "|cffff33ccS|cff33ffccw|cffffff33i|cff33ccffn|cffff9933g|cffcc33ffH|cff66ff33i|cffff3366d|cff33ffffe|cffffcc00r|r"

local function SetMoving(on)
    if not on and dragging then SavePosition() end
    moving = on
    root:EnableMouse(on)
    if on then
        root:SetScale(1)
        PlaceAtBase()
    end
    Refresh()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end
        SwingHiderDB = SwingHiderDB or {}
        db = SwingHiderDB
        -- This mode used to be called "obnoxious"; carry the saved setting over.
        if db.fun == nil and db.obnoxious ~= nil then db.fun = db.obnoxious end
        db.obnoxious = nil
        Refresh()
    elseif event == "PLAYER_SWING" then
        if arg2 == MAIN_HAND then Swing(arg1) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if moving then
            SetMoving(false)
            print(TAG .. ": combat started, fun bar locked where it was.")
        end
        Refresh()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if GetTime() >= previewUntil then ResetCombat() end
        Refresh()
    else
        Refresh()
    end
end)
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
pcall(events.RegisterEvent, events, "PLAYER_SWING")
pcall(events.RegisterEvent, events, "PLAYER_IN_COMBAT_CHANGED")

function ns.ToggleFun()
    if not db then return end
    db.fun = not db.fun
    if db.fun then
        print(TAG .. ": fun mode |cff00ff00ON|r. Cat Form + combat. Your friend has been notified (not really).")
    else
        print(TAG .. ": fun mode |cffff0000OFF|r. Good taste restored. Boring.")
    end
    Refresh()
end

function ns.PreviewFun()
    local now = GetTime()
    previewUntil = now + PREVIEW_SECONDS
    nextFakeSwing = now
    print(TAG .. (": previewing fun mode for %d seconds."):format(PREVIEW_SECONDS))
    Refresh()
end

-- /swh move: unlock for dragging, or lock again. /swh move reset: back to default.
function ns.MoveFun(arg)
    if not db then return end
    if arg == "reset" then
        db.pos = nil
        PlaceAtBase()
        print(TAG .. ": fun bar is back in its default spot.")
        return
    end
    if moving then
        SetMoving(false)
        print(TAG .. ": fun bar locked. Position saved.")
        return
    end
    if InCombatLockdown() or UnitAffectingCombat("player") then
        print(TAG .. ": can't move the bar in combat. Try again after the fight.")
        return
    end
    SetMoving(true)
    print(TAG .. ": fun bar unlocked. Drag it anywhere, then type /swh move to lock it.")
end

function ns.FunStatus()
    local x, y = BaseOffset()
    return ("fun=%s shown=%s moving=%s pos=%d,%d"):format(tostring(db and db.fun or false),
        tostring(root:IsShown()), tostring(moving), x, y)
end
