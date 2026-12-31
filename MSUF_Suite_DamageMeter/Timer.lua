local _, P = ...
local S = P.Suite
-- Standalone combat timer: the Current-session duration while combat is
-- live, updated by the clock job only while visible (whole seconds,
-- memoized). After combat it hides, or keeps the frozen last duration when
-- timerKeep is on. The session duration counts whole seconds (Blizzard shows
-- it only through SecondsToClock), so tenths come from the combat clock that
-- PLAYER_REGEN_DISABLED starts (M.combatStart), live and kept alike.
local D = P.DamageMeter
local M = D.M
local floor = math.floor
local SAMPLE_SECONDS = 95
-- The timer job (Controller.lua): the tenths, every 0.1 s in combat.
function D.TimerTick()
    D.UpdateTimer()
end

function D.StyleTimer()
    local c = M.config
    local frame = M.timerFrame
    if not c.combatTime or not c.timer then
        if frame then frame:Hide() end
        return
    end
    if not frame then
        frame = D.NewTimer(UIParent)
        frame:SetClampedToScreen(true)
        frame:SetFrameStrata("HIGH")
        M.timerFrame = frame
        S.ApplyHUDLayer(frame, c.timerLayer)
    end
    D.AnchorTimer(frame, D.windows[c.timerWindow])
    D.PaintTimerStyle(frame)
    M.timerSecond = false
    D.UpdateTimer()
end

function D.UpdateTimer(liveDuration, liveResolved)
    local frame, c = M.timerFrame, M.config
    if not frame or not c.combatTime or not c.timer then return end
    if not D.TimerAnchorShown() then
        frame:Hide()
        return
    end
    -- The options page's sample fight runs the timer it shows with a previewed window: a free
    -- timer, or one docked to that window (as the page's own sample, TimerStyle.lua).
    local sample = M.preview and (c.timerAnchor == 1 or D.windows[c.timerWindow].previewed)
    if M.sessionHidden and c.toggleTimer and not M.forced and not sample then
        frame:Hide()
        return
    end
    local seconds
    -- Edit Mode needs a visible, placeable value.
    if sample then
        seconds = D.previewSample.durationSeconds
    elseif M.forced then
        seconds = M.lastDuration or SAMPLE_SECONDS
    elseif M.inCombat then
        if c.timerDecimals and M.combatStart then
            seconds = GetTime() - M.combatStart
        elseif liveResolved then
            seconds = liveDuration
        else
            seconds = D.LiveDuration()
        end
    elseif c.timerKeep then
        seconds = M.lastDuration
    end
    if not seconds then
        if frame:IsShown() then frame:Hide() end
        return
    end
    local r, g, b = frame.liveR, frame.liveG, frame.liveB
    if frame.dim and not M.inCombat and not sample then r, g, b = frame.dim, frame.dim, frame.dim end
    if frame.textR ~= r or frame.textG ~= g or frame.textB ~= b then
        frame.text:SetTextColor(r, g, b)
        frame.textR, frame.textG, frame.textB = r, g, b
    end
    local units = floor(seconds * (c.timerDecimals and 10 or 1))
    if units ~= M.timerSecond then
        M.timerSecond = units
        D.SetCombatClock(frame.text, seconds, c.timerFormat, c.timerDecimals and units % 10 or nil)
    end
    if c.timerDecimals and M.inCombat and not M.forced then D.timerJob:Request() end
    if not frame:IsShown() then frame:Show() end
end

-- Header timers: the options page's sample clock (Preview.lua), the stored
-- duration of a pinned fight, live Current duration (memoized per displayed
-- second), nothing for Overall.
function D.UpdateTimers()
    local c = M.config
    local current, currentResolved
    for i = 1, c.windowCount do
        local win = D.windows[i]
        if win and win.shown and not win.faded then
            local seconds
            if M.style.headerClock and not win.hideHeaderTimer then
                if win.previewed and not win.overall then
                    seconds = D.previewSample.durationSeconds
                elseif win.sessionID then
                    seconds = win.pinDuration
                elseif not win.overall then
                    if not currentResolved then
                        if M.inCombat then
                            current = D.LiveDuration()
                        else
                            current = D.Duration(D.CURRENT)
                        end
                        current = current or false
                        currentResolved = true
                    end
                    seconds = current or nil
                end
            end
            D.SetTimerText(win, seconds)
        end
    end
    D.UpdateTimer(current, currentResolved and M.inCombat and not M.forced)
end

-- Only Current headers and the separate combat timer need changing seconds.
-- Pinned durations and Overall have no live clock work.
function D.NeedClock()
    local c = M.config
    if not M.active or not M.inCombat or not c.combatTime then return false end
    if c.timer and D.TimerAnchorShown() and not (M.sessionHidden and c.toggleTimer) then return true end
    if not M.style.headerClock or not M.anyShown then return false end
    for i = 1, c.windowCount do
        local win = D.windows[i]
        if win and win.shown and not win.faded and not win.sessionID and not win.overall and not win.hideHeaderTimer then return true end
    end
    return false
end
