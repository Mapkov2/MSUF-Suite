local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Holds the settings canvas in one situation, so every choice of the page has
-- a picture: ready, on cooldown, out of power, with the buff running, the bar
-- hidden and so on. The page picks the situation in which the setting just
-- changed acts (CooldownManagerSamples.lua). Canvas samples only: nothing
-- here reads or paints a live icon, a unit or an aura.
local Preview, K, EMPTY = C.Preview, C.Const, C.EMPTY
local KIND = K.KIND
local ceil, max, min, type = math.ceil, math.max, math.min, type
-- An icon its own rules hide stays this visible, so it can still be clicked.
local DIM = .18
-- Situations of the whole bar: its icons rest, a hidden bar stays faintly visible.
local BAR = { incombat = true, ooc = true, hidden = true, hover = true, rows = true, anchor = true }
local FAINT = .12
-- Samples in which hidden icons leave their place.
local LAYOUT = { combat = true, gaps = true, missing = true }
local AURA_STATES = { active = true, pandemic = true, ending = true, missing = true, new = true, unmet = true }

------------------------------------------------------------------ what a sample shows
local function IsAura(fake) return K.AURA_KINDS[fake.sampleView.kind] == true end
local function Fade(icon, alpha)
    icon.fbAlpha = nil
    icon:SetAlpha(alpha)
end
local function Gray(icon, amount)
    icon.fbDesat = nil
    icon.tex:SetDesaturation(amount)
end
-- Each icon stands at another point of its 30 s cooldown.
local function Ago(n) return (n * 7) % 24 end

-- The stacks a sample needs to show a stack rule: the changed one first (setting).
function Preview.StackCount(ov, setting)
    local glow, swap = Preview.StackGoal(ov.stackGlow, ov.stackGlowOp), Preview.StackGoal(ov.stackIcon, ov.stackIconOp)
    local color = (ov.stackColorAt or 0) > 0 and ov.stackColorAt or nil
    if setting == "stackColor" or setting == "stackColorAt" then return color or swap or glow end
    if setting == "stackGlow" or setting == "stackGlowOp" then return glow or swap or color end
    return swap or glow or color
end

-- Seconds left at which the changed countdown choice shows; five without one.
local function Near(ov, setting)
    local at, tenths = K.CountdownSettings(ov)
    if setting == "tenthsSeconds" then at = tenths end
    if setting == "urgentSeconds" or setting == "urgentColor" then at = C.state.urgent or 0 end
    return at > 0 and at or 5
end

-- A rule that can hide this spell's icon.
local function HasRule(ov)
    if (ov.formRule or 0) > 0 or ov.usableOnly or ov.procOnly then return true end
    for i = 1, 3 do
        if ov["requireSpell" .. i] or ov["excludeSpell" .. i] then return true end
    end
    return false
end

-- Whether the running buff shows on a cooldown icon with these choices.
local function ShowsAura(fake)
    local kind = fake.sampleKey and fake.sampleKey:sub(1, 1)
    if kind == "i" or kind == "e" then return fake.ov.itemAura == true end
    return K.Pick(fake.ov, fake.sampleView, "showAura")
end

------------------------------------------------------------------ the icons a situation is about
local FITS = {
    recharge = function(fake) return Preview.MaxCharges(fake) ~= nil end,
    stock = function(fake) return C.DisplayRules.HasStock(fake.real or fake) and true or false end,
    buff = function(fake) return fake.real and fake.real.hasAura == true end,
    kick = function(fake) return fake.real and fake.real.kickSlot ~= nil end,
    unmet = function(fake) return HasRule(fake.ov) end,
    gaps = function(_, i) return i % 2 == 1 end, -- the first one too: its neighbours move up
}
FITS.spent, FITS.pandemic, FITS.missing = FITS.recharge, FITS.buff, FITS.gaps
local FIRST = { assist = true, kick = true }

-- The spell being edited (focus), else every icon the situation fits, else the
-- first one: a choice is never without a picture.
local function Mark(holder, state, focus)
    local marks, fits, any = holder.marks or {}, FITS[state], false
    holder.marks = marks
    for i = 1, holder.count do
        local on
        if focus and not FIRST[state] then
            on = holder.keys[i] == focus
        elseif FIRST[state] then
            on = not any and fits and fits(holder.fakes[i], i) or false
        else
            on = not fits or fits(holder.fakes[i], i) == true
        end
        marks[i] = on
        any = any or on
    end
    if not any then marks[1] = true end
    return marks
end

------------------------------------------------------------------ the running buff
-- The aura layer's own button look (AuraButtons), built on a plain frame over a
-- sample icon and filled with sample values: border, swipe, stack glow and
-- refresh highlight are painted by the code that paints them in play.
local function NewPart(icon, role)
    local button, over = S.CreateFrame("Frame", nil, icon), role == "over"
    button:SetAllPoints(icon)
    button:SetFrameLevel(icon:GetFrameLevel() + K.LEVEL.cd)
    local part = C.AuraButtons.NewPart({ role = role, lk = {}, fixed = true, held = false, pandemic = true, panLines = true,
        stack = over, swap = over, glowLines = over, parts = {}, on = {}, entry = {}, anchors = { icon } }, button, 1)
    if over then part.dur = part.cd:GetCountdownFontString() end
    part.rec.parts[1] = part
    return part
end
-- 12.1 stops a hidden region's loops: a glow that appears starts them again.
-- fresh: its button or canvas was hidden meanwhile.
local function Replay(glow, on, fresh)
    if on and glow.anim and (fresh or not glow.pvOn) then glow.anim:Play() end
    glow.pvOn = on
end
local function ShowPandemic(part, on, fresh)
    part.pan.region:SetShown(on)
    Replay(part.pan, on, fresh)
end
local function FillStacks(part, count)
    local stack = part.stack
    if not stack or not stack.cap then return end
    stack.bar:SetMinMaxValues(0, stack.cap)
    stack.bar:SetValue(min(count, stack.cap))
end

local function ShowPart(fake, pandemic, count)
    local icon, view, ov = fake.icon, fake.sampleView, fake.ov
    local role = IsAura(fake) and "icon" or "over"
    icon.pvParts = icon.pvParts or {}
    local part = icon.pvParts[role]
    if not part then
        part = NewPart(icon, role)
        icon.pvParts[role] = part
    end
    local rec, button, glows, fresh = part.rec, part.button, C.AuraGlows, icon.pvPart ~= part
    button:Show()
    C.AuraContainers.BarChoices(rec, view)
    local look = C.AuraButtons.Look(rec, view)
    if part.pvLook ~= look or part.pvView ~= view then
        part.pvLook, part.pvView = look, view
        C.AuraButtons.Style(rec, part)
        button:SetMouseMotionEnabled(false)
    end
    local texture = (ov.replaceAura or 0) > 0 and C_Spell.GetSpellTexture(ov.replaceAura) or nil
    if not S.Public(texture) or not texture then texture = icon.lastTex end
    part.icon:SetTexture(texture)
    C.AuraLooks.Apply(rec, part, ov, false)
    glows.ApplyPandemic(rec, part, ov, false)
    ShowPandemic(part, pandemic, fresh)
    if part.stack then
        glows.ApplyStack(rec, part, ov, false)
        FillStacks(part, count)
        Replay(part.stack.glow, part.stack.on == true, fresh)
    end
    local swipe = role == "icon" and ov.swipe or K.SWIPE.NORMAL
    part.cd:SetReverse(swipe ~= K.SWIPE.REVERSED)
    part.cd:SetDrawSwipe(swipe ~= K.SWIPE.HIDDEN)
    local duration = Preview.Duration(icon)
    if role == "over" then
        local source = ov.auraCountdown or NS.CDM.AURA_COUNTDOWN.AURA
        C.IconFrames.PlaceTimers(icon, view, ov, source)
        part.cd:SetHideCountdownNumbers(not icon.lastTime or source == NS.CDM.AURA_COUNTDOWN.COOLDOWN)
        if fake.pvSetting == "auraCountdown" then duration = Preview.Duration(fake) end
    end
    part.cd:SetCooldownFromDurationObject(duration, true)
    -- The effect owns the colored swipe with either number.
    if icon.lastSwipe ~= K.SWIPE.HIDDEN then
        icon.lastSwipe = K.SWIPE.HIDDEN
        icon.cd:SetDrawSwipe(false)
    end
    icon.pvPart = part
end
local function HidePart(fake)
    local icon = fake.icon
    local part = icon.pvPart
    if not part then return end
    icon.pvPart = nil
    ShowPandemic(part, false)
    part.button:Hide()
    icon.lastSwipe, icon.esEntry = nil, nil
    C.Icons.Apply(fake, fake.sampleView)
end

local function ColorCount(icon, ov, count)
    local at = ov.stackColorAt or 0
    if at <= 0 or count < at then return end
    local hex = ov.stackColor
    icon.count:SetTextColor(K.HexRGB(hex ~= nil and hex ~= "" and hex or NS.CDM.SPELL_DEFAULTS.stackColor))
    icon.pvCount = true
end

-- A buff icon draws its own buff; it borrows the part for what only that draws.
local function Buff(fake, pandemic)
    local icon, view, ov = fake.icon, fake.sampleView, fake.ov
    local aura = IsAura(fake)
    local count = Preview.StackCount(ov, fake.pvSetting) or fake.sampleCount
    if aura or ShowsAura(fake) then
        C.Time.SimulateCount(fake, count)
        ColorCount(icon, ov, count)
    end
    local wanted
    if aura then
        wanted = pandemic or ov.activeBorder ~= nil and ov.activeBorder ~= ""
    else
        wanted = ShowsAura(fake) and not view.cooldownDuration
    end
    if wanted and not view.numbers then ShowPart(fake, pandemic, count) else HidePart(fake) end
end

------------------------------------------------------------------ starting a situation
local function Cooldown(fake, n)
    if fake.pvSetting == "auraCountdown" then
        Preview.Duration(fake):SetTimeFromStart(GetTime(), 12)
        return Preview.Cast(fake, false, 0, 10)
    end
    Preview.Cast(fake, IsAura(fake), Ago(n))
end
-- One charge back (or none: spent) on a spell with charges.
local function Charge(fake, n, spent)
    local icon = fake.icon
    if not fake.pvMarked then return end
    local maximum, duration = icon.simMax or 2, Preview.Duration(icon)
    duration:SetTimeFromStart(GetTime() - Ago(n), Preview.HOLD_LENGTH)
    -- Both black-icon modes look the same at zero. Compare them with a
    -- running main cooldown and one charge still available.
    local compare = not spent and fake.pvSetting == "blackNoCharges"
    icon.simMax, icon.simFull, icon.simCooling = maximum, false, spent == true or compare
    if icon.simCooling then C.Time.Simulate(fake, duration) end
    C.Time.SimulateCharges(fake, spent and 0 or compare and 1 or maximum - 1, maximum, duration)
end

local START = { cooldown = Cooldown, combat = Cooldown, active = Cooldown, buff = Cooldown, pandemic = Cooldown, recharge = Charge }
function START.spent(fake, n) Charge(fake, n, true) end
function START.ready(fake)
    if fake.sampleView.numbers and not fake.icon.simMax then C.Time.SimulateCount(fake, fake.id % 3 + 1) end
end
function START.alert(fake) fake.icon.simProc = true end
function START.stock(fake) if fake.pvMarked then C.Time.SimulateCount(fake, 0) end end
function START.missing(fake, n) if not fake.pvMarked then Cooldown(fake, n) end end
-- The swipe of the global cooldown, again and again.
function START.gcd(fake)
    local icon, on = fake.icon, fake.ov.showGCD
    if on == nil then on = C.state.showGCD end
    if not on then return end
    local duration = Preview.Duration(icon)
    duration:SetTimeFromStart(GetTime(), 1.5)
    icon.cd:SetCooldownFromDurationObject(duration, true)
    icon.cdSet = true
end
function START.ending(fake)
    local left = max(.5, Near(fake.ov, fake.pvSetting) - .2)
    local length = max(Preview.HOLD_LENGTH, left * 1.5)
    Preview.Cast(fake, IsAura(fake), length - left, length)
end
function START.press(fake) if C.state.pressFeedback then C.Effects.Press(fake) end end
local function FadeIn(region)
    if not C.state.animateNewIcons then return end
    region.pvNew = region.pvNew or C.Icons.NewIconFade(region, 0, 1)
    region.pvNew:Play()
end
function START.new(fake) FadeIn(fake.icon) end

------------------------------------------------------------------ painting a situation
-- After the glows of every repaint: writes the same picture each time.
local SHOW = {}
function SHOW.ready(fake, icon, view, ov)
    if not ov.hideCooling and K.Pick(ov, view, "hideReady") then Fade(icon, DIM) end
end
function SHOW.power(fake, icon, view, ov)
    fake.usableCode = view.usable and S.USABLE.NO_POWER or nil
    C.Effects.Tint(fake)
    -- A spell the character has not learned counts as one that costs something.
    local costs = ov.readyMode ~= NS.CDM.READY_MODE.COOLDOWN
    if fake.real then costs = C.Index.ResourceMode(fake.real, ov.readyMode) end
    if costs then
        Gray(icon, icon.lowDesat)
        Fade(icon, icon.lowAlpha)
    end
    if costs or K.Pick(ov, view, "readyResources") then C.Effects.SetGlow(icon, "ready", false) end
    if ov.usableOnly then Fade(icon, DIM) end
end
function SHOW.unmet(fake, icon, _, ov) if fake.pvMarked and HasRule(ov) then Fade(icon, DIM) end end
function SHOW.recharge(fake, icon, _, ov) if fake.pvMarked and ov.hideAvailableCharges then Fade(icon, DIM) end end
function SHOW.stock(fake, icon, view) if fake.pvMarked and view.hideOutOfStock then Fade(icon, DIM) end end
function SHOW.buff(fake) if fake.pvMarked then Buff(fake, false) end end
function SHOW.pandemic(fake) if fake.pvMarked or IsAura(fake) then Buff(fake, true) end end
function SHOW.active(fake) Buff(fake, false) end
function SHOW.kick(fake, icon, view) if fake.pvMarked and view.kickMark then C.Effects.SetGlow(icon, "ready", true) end end
function SHOW.assist(fake, icon, view) C.Effects.Ants(icon, fake.pvMarked and view.assist == true) end
function SHOW.gaps(fake, _, view) fake.pvHide, fake.pvKeep = fake.pvMarked, C.Layout.KeepGap(fake, view) end

local function MissingLook(ov, view)
    local show = ov.showMissing
    if show == nil then show = view.showMissing == true end
    return show or ov.missingGlow == true, ov.missingGlow == true
end
function SHOW.missing(fake, icon, view, ov)
    local shown, glow = MissingLook(ov, view)
    fake.pvHide, fake.pvKeep = fake.pvMarked and not shown, fake.pvFixed
    if not fake.pvMarked then return end
    Gray(icon, 1)
    Fade(icon, .5)
    C.Effects.SetGlow(icon, "aura", glow)
end

local function Paint(fake, state)
    local icon, view, ov = fake.icon, fake.sampleView, fake.ov
    Preview.Glows(fake)
    if fake.blank then return end
    local show = SHOW[state]
    if show then show(fake, icon, view, ov) end
    if ov.procOnly and not icon.simProc and state ~= "combat" and not IsAura(fake) then Fade(icon, DIM) end
end

-- Whether buffs keep their places while others are missing, as on the live bar.
local function Fixed(holder)
    local plan = C.plans[holder.slot]
    return (C.Layout.FixedAuras(holder.layoutView, holder.editorRows or plan and plan.entries or EMPTY)) == true
end

------------------------------------------------------------------ the whole bar
local function Percent(value) return type(value) == "number" and max(0, min(1, value / 100)) or 1 end
local function BarOpacity(view, state)
    local full, hidden = Percent(view.alpha), min(Percent(view.alpha), Percent(view.hiddenAlpha or 0))
    local vis = view.vis or K.VIS.ALWAYS
    if state == "incombat" then return vis == K.VIS.OUT_OF_COMBAT and hidden or full end
    if state == "hidden" then return hidden end
    if state == "hover" then return view.hoverShow and full or hidden end
    if state ~= "ooc" then return 1 end
    return (vis == K.VIS.ALWAYS or vis == K.VIS.OUT_OF_COMBAT) and Percent(view.oocAlpha) or min(Percent(view.oocAlpha), hidden)
end
local function BarFade(holder, from, seconds)
    local group = holder.pvFade
    if not group then
        group = holder:CreateAnimationGroup()
        group.alpha = group:CreateAnimation("Alpha")
        holder.pvFade = group
    end
    group:Stop()
    if not from or from == holder.pvAlpha or type(seconds) ~= "number" or seconds <= 0 then return end
    group.alpha:SetFromAlpha(from)
    group.alpha:SetToAlpha(holder.pvAlpha)
    group.alpha:SetDuration(seconds)
    group:Play()
end
local function PaintBar(holder, view, state, fresh)
    local alpha = max(FAINT, BarOpacity(view, state))
    if holder.pvAlpha ~= alpha then
        holder.pvAlpha = alpha
        holder:SetAlpha(alpha)
    end
    if not fresh then return end
    local from
    if state == "hidden" or state == "ooc" then from = Percent(view.alpha) end
    if state == "hover" then from = max(FAINT, BarOpacity(view, "hidden")) end
    if from or holder.pvFade then BarFade(holder, from, view.fadeTime) end
end

-- "Attachment": a stand-in for what the bar is attached to, on its side and at its gap.
local GHOST_H = 24
local GHOST = { -- the stand-in's point, the bar's, the way the gap goes
    [K.SIDE.BELOW] = { "BOTTOM", "TOP", 0, 1 }, [K.SIDE.ABOVE] = { "TOP", "BOTTOM", 0, -1 },
    [K.SIDE.LEFT] = { "LEFT", "RIGHT", 1, 0 }, [K.SIDE.RIGHT] = { "RIGHT", "LEFT", -1, 0 },
}
local function NewGhost(holder)
    local ghost = S.CreateFrame("Frame", nil, holder)
    local fill = S.CreateTexture(ghost, nil, "BACKGROUND")
    fill:SetAllPoints(ghost)
    fill:SetColorTexture(1, 1, 1, .12)
    ghost.label = S.CreateFontString(ghost, nil, "OVERLAY", "GameFontHighlightSmall")
    ghost.label:SetPoint("CENTER", ghost, "CENTER", 0, 0)
    ghost.label:SetWordWrap(false)
    holder.pvGhost = ghost
    return ghost
end
local function PaintGhost(holder, view, on)
    local anchor = view.anchor or K.ANCHOR.FREE
    on = on and anchor ~= K.ANCHOR.FREE and not view.followCursor
    local ghost = holder.pvGhost
    if not on then
        if ghost and ghost:IsShown() then
            ghost:Hide()
            if not view.followCursor then holder.cursorPadX, holder.cursorPadY = nil, nil end
        end
        return
    end
    ghost = ghost or NewGhost(holder)
    local place, gap = GHOST[view.side] or GHOST[K.SIDE.BELOW], view.gap or 0
    local name = anchor == NS.CDM.OTHER_ANCHOR and view.anchorFrame ~= "" and view.anchorFrame or S.Text(NS.CDM.ANCHOR_LABELS[anchor])
    local width = max(90, place[3] == 0 and min(holder.pvW, 220) or 0)
    ghost.label:SetWidth(width - 8)
    ghost.label:SetText(name)
    ghost:SetSize(width, GHOST_H)
    ghost:ClearAllPoints()
    ghost:SetPoint(place[1], holder, place[2], place[3] * gap, place[4] * gap)
    ghost:Show()
    -- The page keeps this much room free on the stand-in's side.
    holder.cursorPadX, holder.cursorPadY = -place[3] * (width + gap), -place[4] * (GHOST_H + gap)
end

------------------------------------------------------------------ buff bars
-- A row gets its glows with the first choice that needs them; the live ones paint them.
local function PaintRow(row, pandemic, fresh)
    local rec, part, view, ov, glows = row.rec, row.part, row.sampleView, row.sampleOv, C.AuraGlows
    local level = row:GetFrameLevel() + 1
    C.AuraContainers.BarChoices(rec, view)
    if K.Pick(ov, view, "auraGlow") then part.glow = part.glow or glows.NewGlow(row, row, level, part.icon, nil, true) end
    if (ov.stackGlow or 0) > 0 then part.stack = part.stack or glows.NewStack(row, row, level, true) end
    if pandemic then part.pan = part.pan or glows.NewPandemic(row, level, part.icon, true) end
    glows.Reshape(part, rec.lk.shape, view)
    if part.glow then
        glows.ApplyGlow(rec, part, ov, false)
        Replay(part.glow, part.gOn == true, fresh)
    end
    if part.stack then
        glows.ApplyStack(rec, part, ov, false)
        FillStacks(part, row.sampleAmount)
        Replay(part.stack.glow, part.stack.on == true, fresh)
    end
    if part.pan then
        glows.ApplyPandemic(rec, part, ov, false)
        ShowPandemic(part, pandemic, fresh)
    end
end
-- A missing buff's bar stands dimmed, or leaves its place to the next one.
local function MissingRows(holder, marks)
    local view, fixed, out, n = holder.layoutView, Fixed(holder), holder.reflowOut or {}, 0
    holder.reflowOut = out
    for i = 1, holder.count do
        local row = holder.rows[i]
        local shown = not marks[i] or MissingLook(row.sampleOv, row.sampleView)
        row:SetAlpha(not marks[i] and 1 or shown and .5 or 0)
        row.pvGone = not shown and not fixed
        if not row.pvGone then n = n + 1 end
    end
    local width, height = C.Layout.Offsets(view, n, out)
    local x, y = Preview.GridOffset(holder, view, width, height)
    n = 0
    for i = 1, holder.count do
        local row = holder.rows[i]
        if not row.pvGone then
            n = n + 1
            Preview.Place(row, holder, x + out[2 * n - 1], y + out[2 * n])
        end
    end
end
local function HoldRows(holder, state, focus, setting, fresh)
    local marks = Mark(holder, state == "missing" and state or nil, focus)
    local unmet = state == "unmet"
    for i = 1, holder.count do
        local row = holder.rows[i]
        local ov = row.sampleOv
        local count = Preview.StackCount(ov, setting)
        local value = type(state) == "number" and state or row.rec.stackFill and count or nil
        local phase = state == "ending" and 10 - max(0, ceil(Near(ov, setting)) - 1) or nil
        C.AuraButtons.SampleProgress(row, value, phase, count)
        PaintRow(row, state == "pandemic", fresh)
        row:SetAlpha(unmet and marks[i] and HasRule(ov) and DIM or 1)
        if fresh and state == "new" then FadeIn(row) end
    end
    if state == "missing" then MissingRows(holder, marks) end
end

------------------------------------------------------------------ holding
-- Everything a held state added to a sample icon (Preview Unsim).
function Preview.ClearState(fake)
    local icon = fake.icon
    icon.pvHold, icon.pvHoldOv, icon.pvHoldGen, icon.pvHoldStamp = nil, nil, nil, nil
    icon.pvView, icon.pvStyle = nil, nil
    fake.pvHide, fake.pvKeep, fake.pvFixed, fake.pvSetting, fake.pvMarked = nil, nil, nil, nil, nil
    if fake.usableCode then
        fake.usableCode = nil
        C.Effects.Tint(fake)
    end
    if icon.antsOn then C.Effects.Ants(icon, false) end
    if icon.pvCount then
        icon.pvCount = nil
        icon.count:SetTextColor(C.state.stackR or 1, C.state.stackG or 1, C.state.stackB or 1)
    end
    HidePart(fake)
end

local function Release(fake)
    if not Preview.touched[fake] then return end
    Preview.touched[fake] = nil
    Preview.Unsim(fake)
end
local function Hold(fake, state, n, marked, stamp, setting, fixed)
    local icon, view = fake.icon, fake.sampleView
    Preview.Unsim(fake)
    fake.pvMarked, fake.pvSetting, fake.pvFixed = marked, setting, fixed
    Preview.Claim(fake, IsAura(fake))
    icon.pvHold, icon.pvHoldOv, icon.pvHoldGen, icon.pvHoldStamp = state, fake.ov, view.behaviorGen, stamp
    icon.pvView, icon.pvStyle = view, view.styleGen
    if START[state] and not fake.blank then START[state](fake, n) end
    fake.outOfRange = state == "range" and view.range == true or nil
    C.Effects.Tint(fake)
end
local function Same(fake, state, marked, stamp, setting)
    local icon = fake.icon
    return icon.pvHold == state and icon.simReal == fake.real and icon.simSlot == fake.slot and icon.pvHoldOv == fake.ov
        and icon.pvView == fake.sampleView and icon.pvStyle == fake.sampleView.styleGen
        and icon.pvHoldGen == fake.sampleView.behaviorGen and icon.pvHoldStamp == stamp
        and fake.pvMarked == marked and fake.pvSetting == setting
end

-- Outside combat the two "only in combat" switches hold the glows back.
local function OutOfCombat(icon)
    if C.state.allGlowsCombat then
        C.Effects.SetGlow(icon, "proc", false)
        C.Effects.SetGlow(icon, "aura", false)
    end
    if C.state.allGlowsCombat or C.state.readyGlowCombat then C.Effects.SetGlow(icon, "ready", false) end
end
local function HoldIcons(holder, state, focus, stamp, setting)
    local icons = state
    if holder.kind ~= KIND.COOLDOWN then
        if state == "ooc" then icons = "active" elseif not AURA_STATES[state] then icons = nil end
    elseif BAR[state] then
        icons = "ready"
    end
    if holder.compacted and not LAYOUT[state] then Preview.RestoreReflow(holder) end
    local marks, fixed = Mark(holder, icons, focus), icons == "missing" and Fixed(holder)
    for i = 1, holder.count do
        local fake = holder.fakes[i]
        if not icons then
            Release(fake)
        else
            if not Same(fake, icons, marks[i], stamp, setting) then Hold(fake, icons, i, marks[i], stamp, setting, fixed) end
            Paint(fake, icons)
            if state == "ooc" then OutOfCombat(fake.icon) end
        end
    end
    if LAYOUT[icons] then Preview.CombatLayout(holder, Preview.Place) end
end

-- S.CooldownManagerPreviewState: state nil rests; a number fills buff bars.
function Preview.Hold(parent, state, focus, stamp, setting)
    local holder = Preview.canvases[parent]
    if not holder or not holder.shown or not holder.layoutView then return end
    if Preview.sim then state = nil end
    local fresh = holder.holdState ~= state or holder.holdStamp ~= stamp
    holder.holdState, holder.holdStamp = state, stamp
    local view = holder.layoutView
    PaintBar(holder, view, state, fresh)
    PaintGhost(holder, view, state == "anchor")
    if Preview.sim then
        if holder.kind == KIND.AURA_BAR then for i = 1, holder.count do holder.rows[i]:SetAlpha(1) end end
        return
    end
    -- A buff on another one's place (Resolve.Share) shows there.
    if holder.placeStyles or holder.placeFocus then
        local owner = holder.hosts and holder.hosts[focus]
        local place = owner and holder.placeStyles and holder.placeStyles[owner]
        local key = place and (place.partner == focus or place.master) and focus or nil
        if key ~= holder.placeFocus then
            holder.placeFocus = key
            Preview.DrawItems(holder, holder.layoutMeta.__index, holder.kind, holder.count, holder.slot)
        end
    end
    if holder.hosts then focus = holder.hosts[focus] or focus end
    if holder.kind == KIND.AURA_BAR then return HoldRows(holder, state, focus, setting, fresh) end
    HoldIcons(holder, state, focus, stamp, setting)
end

-- A held cooldown ran out (Time.Done): it starts again, so the sample stays.
function Preview.Rearm(entry)
    local held = entry.icon.pvHold
    if Preview.sim or not START[held] then return end
    START[held](entry, 0)
    Paint(entry, held)
end
