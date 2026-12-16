local _, P = ...
-- What moves on a bar in the game, played on the action bar preview's one
-- motion driver (Menu/PreviewMotion.lua; ActionBarsPreviewEditor.lua makes it):
--   cooldown  the first button with an action runs a sample cooldown while no
--             live one runs on the bar: swipe and countdown as the bars draw them
--   recharge  the last other button of an action bar is a spell with two
--             charges while no live recharge runs: the count "1", the recharge
--             edge (Blizzard's chargeCooldown draws no swipe) and, with recharge
--             numbers on, its countdown; its ready flash follows "Flash when
--             cooldown ends" (MSUF_Suite_ActionBars/Style.lua StyleAnimations)
--   fade      a mouseover bar rests at "Opacity without mouseover" and moves to
--             its bar opacity while the pointer is over the bar, over "Fade
--             duration" (MSUF_Suite_ActionBars/Visibility.lua UpdateAlpha and
--             StartFade: one linear Alpha animation from where a running fade
--             stands; 0 seconds is instant)
-- Engine Cooldown frames and one AnimationGroup: no Lua runs per frame, and
-- the driver stops them while the preview hides and in combat. MSUF's reduced
-- motion snaps them: the samples hold a still frame, the fade jumps.
-- The preview stays an editor: a resting mouseover bar shows as a ghost of at
-- least GHOST opacity (the selection bar names its real opacity), and it shows
-- at its bar opacity while one of its elements is selected (anything but the
-- whole bar) or a drag or grip runs. With the whole bar selected the fade plays.
local Suite, Tr = P.Suite, P.Tr
local Preview = P.ActionBarPreview
local Motion = {}
P.ActionBarsPreviewMotion = Motion
local ID, WHOLE_BAR = "actionbars", "canvas"
local GHOST = .25
-- Sample loops: length and the point a loop starts at (and a still frame shows), in seconds.
local COOLDOWN, COOLDOWN_AT = 9, 3
local RECHARGE, RECHARGE_AT = 12, 4
local RESTING, EDITING = "Mouseover bar: %d%% until you point at it", "Mouseover bar: shown while you edit"

local function Reduced() return Suite.HostBridge.MenuReducedMotion() == true end

------------------------------------------------------------------ cooldown and recharge
-- One looping sample swipe, restarted where it was after every paint
-- (Preview.Read clears the swipes), so writes and action events never reset it.
local function Loop(ui, key, cooldown, duration, at)
    ui.motion:Cooldown(key, nil)
    if not cooldown then
        ui.loops[key] = nil
        return
    end
    local now = GetTime()
    ui.loops[key] = ui.loops[key] or now - at
    if Reduced() then
        -- A still frame without timer or driver; Preview.Read releases it before the next read.
        cooldown:SetCooldown(now - at, duration)
        cooldown:Pause()
        cooldown.abStill = true
        return
    end
    ui.motion:Cooldown(key, cooldown, duration, (now - ui.loops[key]) % duration)
end

function Motion.Samples(ui)
    local cooldown, recharge = Preview.CooldownSample(ui), Preview.RechargeSample(ui)
    Loop(ui, "cooldown", cooldown and cooldown.cooldown, COOLDOWN, COOLDOWN_AT)
    Loop(ui, "recharge", recharge and recharge.chargeCooldown, RECHARGE, RECHARGE_AT)
end

------------------------------------------------------------------ mouseover fade
local function Editing(ui)
    return ui.frozen == true or ui.selectedHandle ~= nil and ui.selectedHandle ~= WHOLE_BAR
end

-- The canvas's one Alpha animation, made on first use; it leaves the driver when it ends.
local function Group(ui)
    local fade = ui.fade
    if fade.group then return fade.group end
    local group = ui.canvas:CreateAnimationGroup()
    fade.ramp = group:CreateAnimation("Alpha")
    local function Ended()
        fade.startedAt = nil
        ui.motion:Group("fade", nil)
    end
    group:SetScript("OnFinished", Ended)
    group:SetScript("OnStop", Ended)
    fade.group = group
    return group
end

local function Halt(ui)
    local fade = ui.fade
    if fade.startedAt then
        fade.startedAt = nil
        fade.group:Stop()
    end
    ui.motion:Group("fade", nil)
end

-- The canvas holds its final opacity at once, as the bars' header does; a pointer
-- change on the same bar ramps the drawing there over `seconds`.
local function Apply(ui, bar, alpha, seconds, animate)
    local fade = ui.fade
    ui.canvas:SetAlpha(alpha)
    if fade.bar == bar and fade.to == alpha then return end
    local now = GetTime()
    local from = fade.bar == bar and Suite.ActionBarFadeAlpha(fade, now, fade.to) or nil
    fade.bar, fade.to = bar, alpha
    Halt(ui)
    if not (animate and from and seconds > 0 and not Reduced() and ui.motion:Allowed()) then return end
    local group = Group(ui)
    fade.ramp:SetFromAlpha(from)
    fade.ramp:SetToAlpha(alpha)
    fade.ramp:SetDuration(seconds)
    fade.from, fade.seconds, fade.startedAt = from, seconds, now
    ui.motion:Group("fade", group)
    ui.motion:Refresh()
end

-- The selection bar names a mouseover bar's real resting opacity.
local function Hint(ui, text)
    local bar = ui.selection
    if bar.hint == text then return end
    bar.hint = text
    P.PreviewInteraction.Refresh(bar)
end

-- The bar's opacity after a paint, a selection or a gesture; `animate`: the pointer moved.
function Motion.Fade(ui, animate)
    if not ui.fade then return end
    local c, bar = P.S.Config(ID), ui.selected()
    local p = "bar" .. bar
    local alpha, text = Preview.BarAlpha(c, p), nil
    if Suite.ActionBarHoverFade(c, bar) then
        local rest, editing = c[p .. "FadeAlpha"], Editing(ui) or ui.sampleState ~= nil
            or ui.shell and ui.shell.actionBarLooks and not ui.explicitDefault
                and (not ui.shell.inspectedKey or ui.shell.inspectedKey == "actionBar")
        text = editing and Tr(EDITING) or Tr(RESTING):format(rest)
        if not (editing or ui.hover) then alpha = math.max(GHOST, rest / 100) end
    end
    Hint(ui, text)
    Apply(ui, bar, alpha, c[p .. "FadeDuration"], animate)
end

-- Every button of the preview reports the pointer (ActionBarsPreview.lua Target):
-- over the bar's button grid is "over the bar", as the bars' header decides.
function Preview.Pointer(ui)
    if not ui.fade then return end
    local over = ui.canvas:IsVisible() and ui.canvas:IsMouseOver() == true
    if over == ui.hover then return end
    ui.hover = over
    Motion.Fade(ui, true)
end

function Motion.Attach(ui)
    ui.fade, ui.loops, ui.hover = {}, {}, false
    -- A hidden preview starts again from rest, without a ramp.
    ui.host:HookScript("OnHide", function()
        ui.hover, ui.fade.bar = false, nil
    end)
end
