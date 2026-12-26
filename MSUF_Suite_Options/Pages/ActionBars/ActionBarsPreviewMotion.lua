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
-- The samples leave their buttons before a paint: it reads the live cooldowns into the same frames.
function Motion.Release(ui)
    ui.motion:Cooldown("cooldown", nil)
    ui.motion:Cooldown("recharge", nil)
end

-- One looping sample swipe, restarted where it was after every paint
-- (Release cleared it), so writes and action events never reset it.
local function Loop(ui, key, cooldown, duration, at)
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
        ui.motion:Group(ui.index or "fade", nil)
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
    ui.motion:Group(ui.index or "fade", nil)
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
    ui.motion:Group(ui.index or "fade", group)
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
    local c, bar = P.PreviewConfig(ID), ui.selected()
    local p = "bar" .. bar
    local alpha, text = Preview.BarAlpha(c, p), nil
    if Suite.ActionBarHoverFade(c, bar) then
        local rest, editing = c[p .. "FadeAlpha"], Editing(ui) or ui.sampleState ~= nil
            or ui.shell and ui.shell.actionBarLooks and not ui.explicitDefault
                and (not ui.shell.inspectedKey or ui.shell.inspectedKey == "actionBar")
        text = editing and Tr(EDITING) or Tr(RESTING):format(rest)
        if not (editing or ui.hover) then alpha = math.max(GHOST, rest / 100) end
    end
    if ui.sampleNote and ui.sampleNote.key then text = nil end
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

-- All bars uses the same visibility owner and alpha ramp as a single bar. The sample
-- has no live inputs: solo outdoors, on foot, a hostile target only during combat.
local E = Suite.ActionBarEnum
local V = E.VISIBILITY
local customIdle = { inInstance = false, casting = false, skyriding = false }
local customKeys = { "CondCombat", "CondTarget", "CondMounted", "CondFocus", "CondFlying", "CondGroup", "CondHousing" }

local function Match(suffix, choice, combat)
    if suffix == "CondCombat" then return (choice == E.CONDITION.YES) == combat end
    if suffix == "CondTarget" then
        if not combat then return choice == E.TARGET_CONDITION.NONE end
        return choice == E.TARGET_CONDITION.EXISTS or choice == E.TARGET_CONDITION.HOSTILE
    end
    if suffix == "CondGroup" then return choice == 3 or choice == 6 or choice == 7 end
    return choice == E.CONDITION.NO
end

-- Resolve the solo sample once per phase. A matching ANY context can still
-- accept hover, unlike a direct show or hide from the visibility driver.
local function SampleRule(c, index, mode, combat)
    if mode == V.MOUSEOVER_OR_COMBAT then return combat, not combat end
    if mode == V.MOUSEOVER then return false, true end
    if mode == V.COMBAT then return combat, false end
    if mode == V.OUT_OF_COMBAT then return not combat, false end
    if mode ~= V.CUSTOM then return mode == V.ALWAYS, false end
    local p = Suite.ActionBarVisibilityPrefix(c, index)
    local all = c[p .. "CondCombine"] == E.COMBINE.ALL
    local has = false
    for _, suffix in ipairs(customKeys) do
        local choice = c[p .. suffix] or 1
        if choice > 1 and (suffix ~= "CondHousing" or not Suite.Client.isForever) then
            has = true
            if Match(suffix, choice, combat) ~= all then return not all, false end
        end
    end
    local context = Suite.ActionBarHasContext(c, index)
    local hover = c[p .. "CondMouseover"] == true
    if all then
        if context and not Suite.ActionBarContextPasses(c, index, customIdle) then return false, false end
        return not hover, hover
    end
    if context and Suite.ActionBarContextPasses(c, index, customIdle) then return true, hover end
    return not (has or context or hover), hover
end

local function SampleAlpha(c, index, mode, combat, opacity, rest)
    local shown, hover = SampleRule(c, index, mode, combat)
    if shown then return opacity, opacity, hover end
    if hover then return rest, opacity, true end
    return 0, 0, false
end

-- Cache the four outcomes at paint time. No config walk or new label on a motion tick.
local labels = { "Always", "In combat", "Out of combat", "Mouseover", "Mouseover or combat", "Never", "Custom conditions" }
function Motion.OverviewRule(bar, c, key)
    local index = bar.index
    local mode = Suite.ActionBarVisibilityMode(c, index)
    local sampleMode = c[key .. "GroupOnly"] and V.NEVER or mode
    local hover = Suite.ActionBarHoverFade(c, index, sampleMode)
    local opacity, rest = c[key .. "Alpha"] / 100, hover and c[key .. "FadeAlpha"] / 100 or 0
    bar.atRest, bar.overRest, bar.hoverRest = SampleAlpha(c, index, sampleMode, false, opacity, rest)
    bar.inCombat, bar.overCombat, bar.hoverCombat = SampleAlpha(c, index, sampleMode, true, opacity, rest)
    bar.fadeTime = hover and c[key .. "FadeDuration"] or 0
    bar.rule = Tr(labels[mode])
    bar.custom = mode == V.CUSTOM
end

local function Display(o, animate)
    local combat = o.phase >= 3
    local focus = o.pointer or o.phase == 1 and o.demo or o.phase == 4 and o.combatDemo
    local together = focus and o.together and focus[combat and "hoverCombat" or "hoverRest"]
    for _, bar in pairs(o.bars) do
        if bar:IsShown() then
            local over = bar == focus or together
            local alpha
            if combat then alpha = over and bar.overCombat or bar.inCombat
            else alpha = over and bar.overRest or bar.atRest end
            Apply(bar, bar.index, alpha, bar.fadeTime, animate)
            bar.rest:SetShown(alpha == 0)
            if bar == focus then bar.tag:SetTextColor(0.39, 0.9, 0.83, 1)
            elseif alpha == 0 then bar.tag:SetTextColor(.72, .77, .8, 1)
            else bar.tag:SetTextColor(1, 1, 1, 1) end
        end
    end
    local label = combat and o.fighting or o.peace
    if focus then label = combat and focus.combatLabel or o.pointer and focus.description or focus.demoLabel end
    P.SetTranslatedText(o.status, label)
end

-- Visit each mouseover bar in screen configuration order. Some custom rules
-- require both combat and hover, so only demonstrate those during combat.
local function NextDemo(o, previous, combat)
    local count = Suite.ActionBarCount
    local start = previous and previous.index or 0
    for i = 1, count do
        local bar = o.bars[(start + i - 1) % count + 1]
        if bar and bar:IsShown() then
            local normal = bar.atRest ~= bar.overRest
            if combat and not normal and bar.inCombat ~= bar.overCombat then return bar end
            if not combat and normal then return bar end
        end
    end
end

local function Advance(dt, driver)
    local o = driver.overview
    if o.pointer then return true end
    o.elapsed = o.elapsed + dt
    if o.elapsed < 2 then return true end
    o.elapsed = 0
    local previous = o.phase
    o.phase = (previous + 1) % 5
    if o.phase == 1 and not o.demo then o.phase = 3 end
    if previous == 1 then o.demo = NextDemo(o, o.demo, false) end
    if previous == 4 then o.combatDemo = NextDemo(o, o.combatDemo, true) end
    if o.phase == 2 and not o.battle or o.phase == 4 and not o.combatDemo then o.phase = 0 end
    Display(o, previous == 1 or o.phase == 1 or o.phase == 4)
    return true
end

function Motion.OverviewPointer(bar, entered)
    local o = bar.overview
    if not entered and o.pointer ~= bar then return end
    o.pointer = entered and bar or nil
    if o.phase == 1 then o.phase = 0 end
    if o.phase == 4 then o.phase = 3 end
    o.elapsed = 0
    Display(o, true)
end

function Motion.Overview(o, c)
    if not o.motion then
        o.motion = P.PreviewMotion.New(o, { fps = 4 })
        o.motion.overview = o
        o.peace, o.fighting = Tr("Out of combat"), Tr("In combat")
    end
    o.demo, o.combatDemo = NextDemo(o, nil, false), NextDemo(o, nil, true)
    o.together, o.battle, o.custom = c.mouseoverShowAll, o.combatDemo ~= nil, false
    for index = 1, Suite.ActionBarCount do
        local bar = o.bars[index]
        if bar and bar:IsShown() then
            bar.motion = o.motion
            bar.combatLabel = bar.demoLabel .. " · " .. o.fighting
            if bar.custom then o.custom = true end
            if bar.inCombat ~= bar.atRest then o.battle = true end
        end
    end
    if o.pointer and not o.pointer:IsShown() then o.pointer = nil end
    o.phase, o.elapsed = 0, 0
    Display(o, false)
    local animate = not Reduced() and (o.demo or o.battle)
    o.status:SetShown(o.demo ~= nil or o.battle or o.custom)
    if animate then o.motion:Track("visibility", Advance) else o.motion:Untrack("visibility") end
    o.motion:Refresh()
end
