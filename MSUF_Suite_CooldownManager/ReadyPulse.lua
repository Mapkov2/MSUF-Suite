local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- The ready pulse ("Pulse ready cooldowns in the screen center"): when a
-- cooldown on a bar that asks for it comes off cooldown, its icon pops up
-- in the middle of the screen, holds, then grows and fades away. One pooled
-- frame, made on the first pulse; an AnimationGroup plays it, so no script
-- runs per frame. Cooldown ends and individual charge returns reuse the
-- existing event reads, so no cooldown is polled; the bar's visibility does
-- not matter, a hidden bar still pulses. A pulse that arrives while one
-- plays waits in a short queue that drops its oldest first. Size, place,
-- hold time and "only in combat" are the General settings (state.pulse*).
local K = C.Const
local issecret = NS.IsSecret
local Pulse = {}
C.Pulse = Pulse
local QUEUE, POP, FADE, GROW = 3, .12, .45, 1.35
local frame, mover
local waiting, count = {}, 0 -- icons that wait their turn, and how many
local playing = false
local shown, shownAt = {}, nil

local function Label(owner, field, point, style)
    if not owner[field] then
        local text = S.CreateFontString(owner, nil, "OVERLAY", "GameFontNormal")
        text:SetTextColor(1, 1, 1)
        text:SetShadowOffset(1, -1)
        text:SetWordWrap(false)
        if point == "BOTTOMRIGHT" then
            text:SetPoint(point, owner, point, -2, 2)
        else
            text:SetPoint("TOP", owner, "BOTTOM", 0, -3)
            text:SetWidth(210)
        end
        owner[field] = text
    end
    K.NativeText(owner[field], style, GameFontNormal)
    return owner[field]
end

-- The canvas and live frame share artwork and animation, never playback state.
local function Draw(f, state, icon, name, charges, size, motion)
    local hold = state.pulseHold or .5
    motion = motion or 1
    if f.laySize ~= size then
        f.laySize = size
        f:SetSize(size, size)
    end
    if f.layHold ~= hold then
        f.layHold = hold
        f.hold:SetDuration(hold)
    end
    if f.motion ~= motion then
        local start, finish = motion == 1 and .7 or 1, motion == 1 and GROW or motion == 3 and .65 or 1
        f.pop:SetScaleFrom(start, start)
        f.grow:SetScaleTo(finish, finish)
        f.motion = motion
    end
    if state.pulseName then Label(f, "spellName", "TOP", state.pulseNameFont):SetText(name) end
    if f.spellName then f.spellName:SetShown(state.pulseName == true) end
    -- A protected charge count only goes into the native text setter.
    if state.pulseCount then Label(f, "quantity", "BOTTOMRIGHT", state.pulseCountFont):SetText(charges) end
    if f.quantity then f.quantity:SetShown(state.pulseCount == true) end
    local crop = NS.CDM.IconCrop(state.globalZoom or NS.CDM.DEFAULT_ZOOM, false, true)
    f.icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
    f.icon:SetTexture(icon)
    f:Show()
end

local function Play(slot, icon, name, charges)
    local state = C.state
    local x, y = state.pulseX or 0, state.pulseY or 120
    if frame.layY ~= y or frame.layX ~= x then
        frame.layX, frame.layY = x, y
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    end
    frame.slot = slot
    playing = true
    Draw(frame, state, icon, name, charges, state.pulseSize or 96, state.pulseMotion)
    frame.group:Play()
end

local function Remove(at)
    local old = waiting[at]
    for i = at + 1, count do waiting[i - 1] = waiting[i] end
    waiting[count] = old
    count = count - 1
    old.slot, old.icon, old.name, old.charges = nil, nil, nil, nil
end

-- No pulse starts in Edit Mode, nor outside combat while "only in combat" is on.
local function Refused()
    local state = C.state
    return S.editMode or state.pulseCombat and not state.inCombat
end

-- The next waiting icon starts when the one on screen has faded.
local function Finished()
    playing = false
    frame.slot = nil
    frame:Hide()
    if count == 0 then return end
    if Refused() then
        while count > 0 do Remove(count) end
        return
    end
    local nextIcon = waiting[1]
    local slot, icon, name, charges = nextIcon.slot, nextIcon.icon, nextIcon.name, nextIcon.charges
    Remove(1)
    Play(slot, icon, name, charges)
end

local function HideSample(group) group:GetParent():Hide() end
local function New(parent)
    local pulse = S.CreateFrame("Frame", nil, parent or UIParent)
    if not parent then pulse:SetFrameStrata("HIGH") end
    pulse:EnableMouse(false)
    pulse.icon = S.CreateTexture(pulse, nil, "ARTWORK")
    pulse.icon:SetAllPoints(pulse)
    local group = pulse:CreateAnimationGroup()
    -- Pops in, holds, then grows and fades.
    local pop = group:CreateAnimation("Scale")
    pop:SetOrder(1)
    pop:SetScaleFrom(.7, .7)
    pop:SetScaleTo(1, 1)
    pop:SetDuration(POP)
    pop:SetOrigin("CENTER", 0, 0)
    local hold = group:CreateAnimation("Alpha")
    hold:SetOrder(2)
    hold:SetFromAlpha(1)
    hold:SetToAlpha(1)
    local grow = group:CreateAnimation("Scale")
    grow:SetOrder(3)
    grow:SetScaleFrom(1, 1)
    grow:SetScaleTo(GROW, GROW)
    grow:SetDuration(FADE)
    grow:SetOrigin("CENTER", 0, 0)
    local fade = group:CreateAnimation("Alpha")
    fade:SetOrder(3)
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(FADE)
    group:SetScript("OnFinished", parent and HideSample or Finished)
    pulse.group, pulse.hold, pulse.pop, pulse.grow = group, hold, pop, grow
    pulse:Hide()
    return pulse
end

-- A cooldown on a bar with the pulse switched on became ready (entry: the
-- plan's entry; its texture is a plain value).
function Pulse.FirstEntry(plan)
    for i = 1, plan and #plan.entries or 0 do
        if not plan.entries[i].blank then return plan.entries[i] end
    end
end
local function Art(entry)
    if entry.family == K.FAMILY.COOLDOWN then
        return entry.ov and entry.ov.icon or entry.categoryTexture or entry.texture
    end
    return entry.texture
end
function Pulse.Ready(entry, charges)
    if Refused() then return end
    -- Different bars can receive the same spell update in one frame.
    -- Keep distinct spells (even with identical artwork) and separate gains.
    local spell = entry.spell
    if not issecret(spell) and spell then
        local now = GetTime()
        if now ~= shownAt then
            C.wipe(shown)
            shownAt = now
        end
        if shown[spell] and shown[spell] ~= entry then return end
        shown[spell] = entry
    end
    local icon = Art(entry) or K.QUESTION_ICON
    if not frame then
        frame = New()
        C.M.pulseFrame = frame
        local layer = C.M.config and C.M.config.readyPulseLayer
        if layer and layer > 0 then S.ApplyHUDLayer(frame, layer) end
    end
    if not playing then return Play(entry.slot, icon, entry.name, charges) end
    if count == QUEUE then Remove(1) end
    count = count + 1
    local item = waiting[count]
    if not item then item = {} waiting[count] = item end
    item.slot, item.icon, item.name, item.charges = entry.slot, icon, entry.name, charges
end

-- Turning off one bar removes its live and queued artwork without losing
-- another bar's notifications.
function Pulse.Cancel(slot)
    if not frame then return end
    for i = count, 1, -1 do
        if waiting[i].slot == slot then Remove(i) end
    end
    if playing and frame.slot == slot then
        frame.group:Stop()
        Finished()
    end
end

-- Native flashes normally come from the swipe. A filtered native flash
-- needs its own one-shot bling because the swipe ends on every charge.
local function NativeFlash(icon)
    if not icon.readyBling then
        local cd = S.CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
        cd:SetAllPoints(icon)
        cd:SetDrawSwipe(false)
        cd:SetDrawEdge(false)
        cd:SetDrawBling(true)
        cd:SetHideCountdownNumbers(true)
        cd:EnableMouse(false)
        icon.readyBling = cd
    end
    icon.readyBling:Show()
    icon.readyBling:SetCooldown(GetTime() - 1, 1.08)
end

local function NewFlash(icon)
    local f = S.CreateFrame("Frame", nil, icon)
    f:EnableMouse(false)
    f:SetAllPoints(icon)
    f:SetFrameLevel(icon:GetFrameLevel() + 10)
    f.art = S.CreateTexture(f, nil, "OVERLAY")
    f.art:SetAllPoints(f)
    f.art:SetBlendMode("ADD")
    f.group = f:CreateAnimationGroup()
    f.fade = f.group:CreateAnimation("Alpha")
    f.fade:SetToAlpha(0)
    f.group:SetScript("OnFinished", HideSample)
    icon.readyFlash = f
    return f
end

local function LightSweep(f, icon, r, g, b, duration)
    if not f.streak then
        local stripe = S.CreateTexture(f, nil, "OVERLAY")
        stripe:SetBlendMode("ADD")
        stripe:SetPoint("LEFT", f, "LEFT", 0, 0)
        f.streak = stripe
        f.travel = stripe:CreateAnimationGroup()
        f.move = f.travel:CreateAnimation("Translation")
    end
    f.streak:SetSize(math.max(2, icon:GetWidth() * .08), icon:GetHeight() * .62)
    f.streak:SetColorTexture(r, g, b, .9)
    f.move:SetOffset(math.max(0, icon:GetWidth() - f.streak:GetWidth()), 0)
    f.move:SetDuration(duration)
    f.streak:Show()
    f.travel:Play()
end

function Pulse.StopFlash(icon)
    local f = icon.readyFlash
    if f then
        if f.travel then f.travel:Stop() f.streak:Hide() end
        f.group:Stop()
        f:Hide()
    end
    if icon.readyBling then
        icon.readyBling:Hide()
        icon.readyBling:Clear()
    end
end

function Pulse.Flash(icon, view, style)
    if not icon:IsShown() then return end
    style = style or view.flashStyle or 1
    if style == 1 then return NativeFlash(icon) end
    local f = icon.readyFlash or NewFlash(icon)
    f.group:Stop()
    local r, g, b = view.flashR or 1, view.flashG or 1, view.flashB or 1
    if style == 3 and not f.edges then f.edges = K.NewEdges(f, 1) end
    if f.edges then K.PlaceEdges(f.edges, f, style == 3 and 2 or 0, r, g, b, 1) end
    if f.travel then f.travel:Stop() f.streak:Hide() end
    f.art:SetShown(style ~= 3 and style ~= 5)
    if style == 5 then
        f:Show()
        LightSweep(f, icon, r, g, b, view.flashTime or .35)
    elseif style == 4 then
        f.art:SetTexture("Interface\\Cooldown\\star4")
        f.art:SetVertexColor(r, g, b)
    elseif style == 2 then
        f.art:SetVertexColor(1, 1, 1)
        f.art:SetColorTexture(r, g, b, 1)
    end
    f.fade:SetFromAlpha(style == 2 and .6 or 1)
    local duration = view.flashTime or .35
    f.fade:SetStartDelay(style == 5 and duration * .75 or 0)
    f.fade:SetDuration(style == 5 and duration * .25 or duration)
    f:Show()
    f.group:Play()
end

-- Aura buttons can be sealed. Only flash the Suite's bar frame, never
-- inspect or attach regions to a live aura button from a sensor callback.
function Pulse.StopBar(slot)
    local bar = C.bars[slot]
    if bar and bar.frame then Pulse.StopFlash(bar.frame) end
end
function Pulse.Aura(entry, view)
    -- A shared place cannot tell which of its buffs came up: no icon to show.
    if view.readyPulse and not entry.mates then Pulse.Ready(entry) end
    local bar = view.auraFlash and C.bars[entry.slot]
    if bar and bar.frame then Pulse.Flash(bar.frame, view) end
end

function Pulse.Place(x, y)
    if not mover or not C.state.hasPulse then return false end
    mover:ClearAllPoints()
    mover:SetPoint("CENTER", UIParent, "CENTER", x, y)
    return true
end

function Pulse.EditFrame()
    if not C.state.hasPulse then return end
    if not mover then
        mover = New(UIParent)
        mover:SetFrameStrata("HIGH")
        Pulse.Place(C.state.pulseX, C.state.pulseY)
        mover:SetSize(C.state.pulseSize, C.state.pulseSize)
    end
    return mover
end

function Pulse.Edit()
    local state = C.state
    if not S.editMode or not state.hasPulse then
        if mover and mover:IsShown() then mover:Hide() end
        return
    end
    local target = Pulse.EditFrame()
    if C.M.config and C.M.config.readyPulseLayer then S.ApplyHUDLayer(target, C.M.config.readyPulseLayer) end
    Pulse.Place(state.pulseX, state.pulseY)
    for slot, plan in pairs(C.plans) do
        local view = C.views[slot]
        local entry = view and view.on and view.readyPulse and Pulse.FirstEntry(plan)
        if entry and Art(entry) then
            return Draw(target, state, Art(entry), entry.name, 1, state.pulseSize, state.pulseMotion)
        end
    end
    Draw(target, state, K.QUESTION_ICON, S.Text("Ready pulse"), 1, state.pulseSize, state.pulseMotion)
end

-- Samples never consume a live slot, enqueue an alert or play its sound.
function Pulse.Sample(host, view, state, sample)
    local f = host.readyPulse
    if f then
        f.group:Stop()
        f:Hide()
    end
    if host.readyTarget then
        Pulse.StopFlash(host.readyTarget)
        host.readyTarget = nil
    end
    if not sample then return end
    if not sample.still and not sample.motion and view.bling and not view.numbers and sample.target then
        host.readyTarget = sample.target
        Pulse.Flash(sample.target, view, sample.flashStyle)
    end
    if sample.flashStyle or not view.readyPulse then return end
    if not f then
        f = New(host)
        f:SetPoint("CENTER")
        host.readyPulse = f
    end
    Draw(f, state, sample.texture, sample.name, sample.count, sample.size, sample.motion or state.pulseMotion)
    if not sample.still then f.group:Play() end
end

-- Both swipes can end for the first gain. Prefer the public start of the
-- next recharge. If that too is hidden, allow a short grace period only
-- for a trailing charge callback after the main swipe became ready.
-- Observe the main cooldown before Time holds its presentation until full.
-- With hidden counts the first available charge ends the real main timer,
-- the last ends recharging and middle charges finish the recharge swipe.
-- A bind or a different spell/maximum starts a baseline, never a pulse.
function Pulse.Charges(entry, icon, charges, maximum, active, cooling, exact, reason)
    if active == nil or issecret(entry.spell) then return end
    local current = charges.currentCharges
    if issecret(current) or type(current) ~= "number" then current = nil end
    local same = icon.pulseSpell == entry.spell and icon.pulseLimit == maximum
    local empty, settling = icon.pulseEmpty, same and icon.pulseAwaitMain
    if current then empty = current == 0 elseif not same or exact then empty = cooling end
    -- The charge callback may arrive before the first main swipe clears.
    -- A stale main update between those callbacks cannot arm a second gain.
    if not active or current or exact and not cooling then
        settling = false
    elseif same and reason == "chargeDone" and icon.pulseEmpty then
        settling = true
    end
    if settling or not active or reason == "chargeDone" then empty = false end
    -- Confirm an ambiguous middle gain below, using the same sample we store for the next callback.
    local gained = false
    if same and icon.pulseActive then
        if current and icon.pulseCount then
            gained = current > icon.pulseCount
        else
            gained = not active or icon.pulseEmpty and not empty
                or maximum > 2 and reason == "chargeDone" and not icon.pulseAwaitMain and "middle"
        end
    end
    if not same then icon.pulseStart, icon.pulseUntil = nil, nil end
    local first = icon.pulseEmpty
    icon.pulseSpell, icon.pulseLimit, icon.pulseCount = entry.spell, maximum, current
    icon.pulseActive, icon.pulseEmpty, icon.pulseAwaitMain = active, empty, settling
    if gained then
        if maximum > 2 then
            local start = charges.cooldownStartTime
            if issecret(start) or type(start) ~= "number" or not (start > 0) then start = nil end
            local now
            if gained == "middle" then
                if start and icon.pulseStart then
                    if start == icon.pulseStart then return end
                elseif icon.pulseUntil then
                    now = GetTime()
                    if now <= icon.pulseUntil then return end
                end
            end
            icon.pulseStart = start
            now = now or GetTime()
            if first and reason ~= "chargeDone" then now = now + .25 end
            icon.pulseUntil = now
        end
        local view = C.views[entry.slot]
        if view.readyTrigger == 2 and not first or view.readyTrigger == 3 and active then return end
        if icon.customFlash then Pulse.Flash(icon, view) end
        if view.readyPulse then Pulse.Ready(entry, charges.currentCharges) end
    end
end

-- The module let go (Effects.ReleaseAll): what is on screen and what waits go.
function Pulse.Release()
    if mover then mover:Hide() end
    for slot, view in pairs(C.views) do
        if view.auraFlash then Pulse.StopBar(slot) end
    end
    if not frame then return end
    C.wipe(shown)
    while count > 0 do Remove(count) end
    playing, frame.slot = false, nil
    frame.group:Stop()
    frame:Hide()
end
