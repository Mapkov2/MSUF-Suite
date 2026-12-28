local _, P = ...
-- The nameplate preview's animation plan (polish1/preview.md section 7,
-- DECISIONS.md "Live animation") on the shared driver (Menu/PreviewMotion.lua):
-- the sample animates where the game does, only while the preview shows, out
-- of combat, outside the compact strip and on request in the overview.
--   cast       the cast loop (fill and countdown), also uninterruptible and
--              while castbar parts are edited (no freeze): a Lua mover
--   interrupt  the Interrupted sample: the castbar shake (engine Translation,
--              repeats after a pause) and the feedback flash (engine Alpha)
--   threat     the aggro flash pulses (engine Alpha)
--   execute    the execute pulse below the execute health (engine Alpha)
--   auras      native aura icons sweep (engine Cooldown swipes); custom aura
--              groups count their first timer down (a Lua mover, once a second)
-- Motion.Attach(ui) once; Motion.Refresh(ui) at the end of every paint. It
-- touches only what moves, and arms nothing while nothing animates.
local Motion = {}
P.NameplatesPreviewMotion = Motion
local ID = "nameplates"
local SWIPES = { 12, 18, 9 }
local SWIPE_OFFSETS = { 2, 11, 4 }
local TIMER_FROM = 7
local SHAKE_PAUSE = 1.6

function Motion.Attach(ui)
    ui.motion = P.PreviewMotion.New(ui.body, { paused = function()
        return ui.personalPreviewEnabled or ui.compact or ui.groupPreviewEnabled and not ui.groupAnimating
    end })
end

local function Live(ui)
    if ui.personalPreviewEnabled then return end
    if ui.groupPreviewEnabled and ui.groupAnimating and ui.groupPreview then
        local first = ui.groupPreview.samples[1]
        return first and first.sample.cell:IsShown() and first.sample or nil
    end
    local s = ui.samplesByPrefix and ui.samplesByPrefix[ui.sampleKind]
    if s and not s.static and not ui.compact and not ui.groupPreviewEnabled and s.cell:IsShown() then return s end
end

local function Cast(motion, s)
    if not (s and s.animateCast and s.cast:IsShown()) then return motion:Untrack("cast") end
    s.castMover = s.castMover or function(dt)
        if not s.animateCast then return false end
        P.NameplatesPreviewLayout.TickCast(s, dt)
        return true
    end
    motion:Track("cast", s.castMover)
end

local function Flash(s)
    local region = s and s.aggroFlash
    if not (region and region:IsShown()) then return nil end
    s.flashPulse = s.flashPulse or P.PreviewMotion.Pulse(region, .2, 1, .45)
    return s.flashPulse
end

local function Interrupt(s, ui)
    local preview = s and s.interruptPreview
    if not (preview and preview.frame:IsShown()) then return nil, nil end
    local style = P.Suite.NameplateStyle.SharedCastbar(P.NameplatesPreviewState.Setting(ui.scope or ui.sampleKind, "look"))
    local strength = style and style.shakeStrength or 8
    local shake
    if style and style.interruptShake == true and strength > 0 then
        s.castShake = s.castShake or P.PreviewMotion.Shake(s.cast, strength, SHAKE_PAUSE)
        P.PreviewMotion.SetShake(s.castShake, strength)
        shake = s.castShake
    end
    local flash
    if P.NameplatesPreviewState.Value(s.metrics, "interruptFeedbackFlash") then
        s.interruptPulse = s.interruptPulse or P.PreviewMotion.Pulse(preview.fill, .3, 1, .5)
        flash = s.interruptPulse
    end
    return shake, flash
end

local function Execute(s)
    local pulse = s and s.executePulse
    return pulse and pulse.gate:IsShown() and pulse.group or nil
end

-- One engine swipe per native aura icon, made on first use.
local function Swipe(group, slot)
    if not slot.cooldown then
        local cooldown = CreateFrame("Cooldown", nil, group, "CooldownFrameTemplate")
        cooldown:SetAllPoints(slot.icon)
        cooldown:SetDrawEdge(false)
        cooldown:SetHideCountdownNumbers(true)
        slot.cooldown = cooldown
    end
    return slot.cooldown
end

local function Swipes(motion, s)
    local rows = s and { s.auras, s.buffs, s.control } or {}
    for row = 1, 3 do
        local group = rows[row]
        for index = 1, 3 do
            local slot = group and group.icons[index]
            local live = slot and group:IsShown() and slot.icon:IsShown()
            if live then
                motion:Cooldown(row * 10 + index, Swipe(group, slot), SWIPES[index], SWIPE_OFFSETS[index])
            else
                motion:Cooldown(row * 10 + index, nil)
            end
        end
    end
end

-- One representative tenth per second, matching the static 2.4 example.
local TIMER_SAMPLES = { "0.4", "1.4", "2.4", "3.4", "4.4", "5.4", "6.4" }
local function TimerGroups(s)
    local state, groups = s and s.auraPreviewState, {}
    for _, record in pairs(state and state.containers or {}) do
        local part = record.icons[1]
        if record.frame:IsShown() and part and part.frame:IsShown() and part.Time:IsShown() then groups[#groups + 1] = record end
    end
    return groups
end

local function Timers(motion, s)
    local groups = TimerGroups(s)
    if #groups == 0 then return motion:Untrack("auraTimers") end
    s.timerGroups = groups
    s.timerMover = s.timerMover or function(dt)
        s.timerClock = ((s.timerClock or 0) + dt) % TIMER_FROM
        local value = TIMER_FROM - math.floor(s.timerClock)
        if value == s.timerShown and not s.timerDirty then return true end
        s.timerShown, s.timerDirty = value, nil
        local groups = s.timerGroups
        for i = 1, #groups do
            local record = groups[i]
            record.icons[1].Time:SetText(value <= record.c.timeDecimals and TIMER_SAMPLES[value] or value)
        end
        return true
    end
    s.timerDirty = true
    motion:Track("auraTimers", s.timerMover)
end

function Motion.Refresh(ui)
    local motion = ui.motion
    if not motion then return end
    local s = Live(ui)
    Cast(motion, s)
    motion:Group("threatFlash", Flash(s))
    local pulse = s and s.healthPulse
    if pulse and pulse:IsShown() then
        s.aggroPulse = s.aggroPulse or P.PreviewMotion.Pulse(pulse, 0, 1, .45)
        motion:Group("aggroPulse", s.aggroPulse)
    else
        motion:Group("aggroPulse", nil)
    end
    local shake, flash = Interrupt(s, ui)
    motion:Group("interruptShake", shake)
    motion:Group("interruptFlash", flash)
    motion:Group("execute", Execute(s))
    Swipes(motion, s)
    Timers(motion, s)
    return motion:Refresh()
end
