local _, P = ...
-- The Chat preview's live samples (pattern v2 item 9) on ONE shared driver
-- (Menu/PreviewMotion.lua): it runs only while the preview is visible, out of
-- combat and while one of them is on; nothing runs while idle. Preview-only
-- replicas of the runtime (never MSUF_Suite_Chat's live Fade/Unread/Clock
-- code), on the preview's own regions (ChatPreviewMeta.motion):
--   demo line    a new line arrives (the newest line appears) and another
--                tab gets the unread marker (Color unread tabs)
--   message fade lines fade after "Message visibility" over the real
--                "Message fade duration" (Fade individual messages)
--   idle fade    window, tabs and sidebar fade to "Idle panel opacity" over
--                the real "Idle fade duration"; an unread tab stays bright
--   clock        the header clock's text follows the minute
--   minimal      Minimal chat style: background, tab strip and header tools
--                show only while the pointer is over the chat (at rest: off)
-- The long waits (message visibility up to 120 s, idle up to 300 s) are
-- compressed to WAIT seconds (owner default); the fades keep their length.
-- The pointer over the preview wakes everything, as it does in the game.
local Motion, ID = {}, "chat"
P.ChatPreviewMotion = Motion
local WAIT, DEMO, HOLD, CLOCK_STEP = 3, .8, 1.5, 1

local function Config() return P.PreviewConfig(ID) end

-- Which samples run now.
local function Features(c)
    return { fade = c.messageFading == true, idle = (c.idleSeconds or 0) > 0, unread = c.coloredUnreadTabs == true,
        clock = c.headerClock == true, minimal = c.minimalChrome == true or c.headerToolbar and c.toolbarHoverOnly }
end

-- The loop's length: the demo line, the waits and the fades, then a pause.
local function CycleLength(c, f)
    local finish = 0
    if f.fade then finish = math.min(c.messageTimeVisible, WAIT) + c.messageFadeDuration end
    if f.idle then finish = math.max(finish, math.min(c.idleSeconds, WAIT) + (c.idleFadeDuration or 0)) end
    if f.unread then finish = math.max(finish, WAIT) end
    return DEMO + finish + HOLD
end

local function Ramp(t, start, duration, from, to)
    if t < start then return from end
    if duration <= 0 or t >= start + duration then return to end
    return from + (to - from) * (t - start) / duration
end

-- Alphas at time t of the loop (t = DEMO: the demo line just arrived). demo: the newest line arrives even while
-- no sample is on ("Show me: New message").
function Motion.Alphas(c, t, demo, woken, f)
    f = f or Features(c)
    local lines = f.fade and Ramp(t - DEMO, math.min(c.messageTimeVisible, WAIT), c.messageFadeDuration, 1, 0) or 1
    -- Compare in loop time: subtracting DEMO at an instant fade can round below the wait.
    local idle = f.idle and Ramp(t, DEMO + math.min(c.idleSeconds, WAIT), c.idleFadeDuration or 0, 1, c.idleAlpha / 100) or 1
    if f.idle and not woken and (c.idleFadeIn or 0) > 0 and t < DEMO + c.idleFadeIn then
        local progress = Ramp(t, DEMO, c.idleFadeIn, 0, 1)
        local alpha = c.idleAlpha / 100
        idle = alpha + (1 - alpha) * progress * progress * (3 - 2 * progress)
    end
    local arrived = not (demo or f.fade or f.idle or f.unread) or t >= DEMO
    return lines, idle, arrived
end

local function SetAlpha(region, alpha)
    if region and region:GetAlpha() ~= alpha then region:SetAlpha(alpha) end
end

local function Hovered(ui)
    local viewport = ui.viewport
    return viewport.IsMouseOver ~= nil and viewport:IsMouseOver() == true
end

-- Held poses and live samples share the same regions and chrome rules.
local function Apply(ui, c, hovered, lines, idle, arrived)
    local parts = ui.parts
    SetAlpha(parts.sample, idle)
    SetAlpha(parts.sidebar, idle)
    SetAlpha(parts.textClip, lines)
    SetAlpha(parts.messageLines[1], arrived and 1 or 0)
    local unread = parts.unreadLine
    if unread then unread:SetShown(arrived) end
    for _, tab in ipairs(parts.tabs) do
        SetAlpha(tab, unread and arrived and parts.unreadMarks[tab] == unread and 1 or idle)
    end
    local chrome = (not c.minimalChrome or hovered) and 1 or 0
    local visual = parts.visual
    if visual then
        SetAlpha(visual.panel, chrome)
        SetAlpha(visual.gradientLeft, chrome)
        SetAlpha(visual.gradientRight, chrome)
    end
    -- The custom header inherits idle opacity from its parent sample.
    if parts.activeStrip then SetAlpha(parts.activeStrip, chrome) else SetAlpha(parts.strip, chrome * idle) end
    SetAlpha(parts.toolbar, not hovered and c.headerToolbar and c.toolbarHoverOnly and 0 or chrome)
    ui.liveState = { lines = lines, idle = idle, arrived = arrived, chrome = chrome }
end

-- The chat is already awake. Restart the wait, leaving the entrance for the next cycle.
function Motion.Wake(ui, hovered, c)
    if not ui.parts then return end
    ui.liveTime, ui.liveWoken = DEMO, true
    Apply(ui, c or Config(), hovered, 1, 1, true)
end

-- "Show me: New message" plays the demo line even while the pointer is over the preview (its chips are there).
local function Demo(ui) return ui.showMe == "message" end
local function Held(ui) return ui.showMe == "typing" or ui.showMe == "faded" end

local function Play(ui, c, f, dt)
    local demo = Demo(ui)
    if not demo and Hovered(ui) then return Motion.Wake(ui, true, c) end
    local t = ui.liveTime or 0
    if dt then
        t = t + dt
        if t >= CycleLength(c, f) then t, ui.liveWoken = 0, nil end
        ui.liveTime = t
    end
    Apply(ui, c, false, Motion.Alphas(c, t, demo, ui.liveWoken, f))
end

local function Tick(ui)
    return function(dt)
        local c = Config()
        local f = Features(c)
        if not (f.fade or f.idle or f.unread or f.clock or f.minimal or Demo(ui)) then return false end
        Play(ui, c, f, dt)
        if f.clock then
            ui.clockWait = (ui.clockWait or 0) - dt
            if ui.clockWait <= 0 then
                ui.clockWait = CLOCK_STEP
                P.ChatPreviewText.ApplyClock(ui.parts, c)
            end
        end
        return true
    end
end

-- After every paint: (re)starts the samples that are on, or wakes the preview.
function Motion.Refresh(ui)
    if not ui.parts then return end
    if not ui.motion then
        -- Only running samples need to wake on stop. A held pose can return without a repaint.
        ui.motion = P.PreviewMotion.New(ui.viewport, { combat = function() return ui.inCombat or P.Combat() end,
            paused = function() return ui.view ~= nil and ui.view ~= "chat" end,
            rest = function() if not Held(ui) then Motion.Wake(ui) end end })
        ui.liveTick = Tick(ui)
    end
    local c = Config()
    local f = Features(c)
    if Held(ui) then
        -- A held endpoint has no timestamp: an overlapping entrance must never override it.
        ui.motion:Untrack("chat")
        local faded = ui.showMe == "faded"
        Apply(ui, c, not faded, faded and f.fade and 0 or 1, faded and f.idle and c.idleAlpha / 100 or 1, true)
        return
    end
    if not (f.fade or f.idle or f.unread or f.clock or f.minimal or Demo(ui)) then
        ui.motion:Untrack("chat")
        Motion.Wake(ui, false, c)
        return
    end
    ui.motion:Track("chat", ui.liveTick)
    if ui.motion:Refresh() then Play(ui, c, f) end
end

-- "Show me" under the preview: normal (the live samples as they are), message (a new line arrives, again and
-- again), typing (awake, chrome and hover-only tools shown; the input animation plays when it is on), faded (the
-- end of the fades that are on). Kept across repaints until another pick or the tab changes.
function Motion.Show(ui, state)
    if ui.showMe == "typing" and state ~= "typing" and ui.parts.fontReady then
        P.S.ChatStopPreviewInputAnimation(ui.parts.input, ui.parts)
    end
    ui.showMe = state ~= "normal" and state or nil
    ui.liveTime, ui.liveWoken = 0, nil
    Motion.Refresh(ui)
end
