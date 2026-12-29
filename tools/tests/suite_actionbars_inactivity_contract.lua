-- Real paint, native hooks and native walks; public activity gates secret times.
local root = assert(arg[1])
local function New(isolate, direct)
    local w = { duration = 0, desat = 0, alpha = 1, evaluations = 0, writes = 0,
        remaining = 0, hooks = {}, scripts = {}, secret = {}, secretChecks = 0, checks = 0, boundaries = 0,
        stateReads = 0, stateWrites = 0, decorWrites = 0, tints = 0 }
    setmetatable(w.secret, { __index = function() error("secret field read") end,
        __eq = function() error("secret comparison") end })
    local function IsSecret(value)
        w.checks = w.checks + 1
        if rawequal(value, w.secret) then w.secretChecks = w.secretChecks + 1; return true end
        return false
    end
    local S = { Public = function(value) return not IsSecret(value) end,
        Dispatch = function(fn, ...)
            w.boundaries = w.boundaries + 1
            if not isolate then return fn(...) end
            local ok, result = pcall(fn, ...)
            if not ok then w.errors = (w.errors or 0) + 1; return end
            return result
        end,
        USABLE = { USABLE = 1, NO_POWER = 2, UNUSABLE = 3, OUT_OF_RANGE = 4 }, USABLE_TINT = {} }
    local M = { active = true, config = { desaturateCooldown = not direct, cooldownAlpha = direct and 100 or 40,
        castHighlight = true, hideEmptyCharges = false, procGlow = 1 } }
    local AB = { M = M, records = {}, bars = {}, owned = {}, Diagnostics = {}, UpdateAssist = function() end,
        ENUM = { PROC_GLOW = { BLIZZARD = 1, PIXEL = 2, NONE = 3 }, BAR = { MAIN = 1 }, BORDER_ART = { BLIZZARD = 1 } } }
    local duration = {}
    function duration:EvaluateRemainingDuration(curve)
        w.evaluations = w.evaluations + 1
        if w.secretTime then return w.secret end
        local result = curve.points[1][2]
        for i = 2, #curve.points do
            if w.remaining >= curve.points[i][1] then result = curve.points[i][2] end
        end
        return result
    end
    local env = setmetatable({ C_Spell = {}, C_SpellActivationOverlay = {},
        Enum = { LuaCurveType = { Step = 1 } },
        C_ActionBar = { GetActionCooldownDuration = function(slot, ignoreGCD)
            assert(slot == w.rec.slot and ignoreGCD == true, "duration slot/GCD contract")
            w.duration = w.duration + 1
            if not w.noObject then return duration end
        end },
        C_CurveUtil = { CreateCurve = function()
            return { points = {}, SetType = function() end, ClearPoints = function(self) self.points = {} end,
                AddPoint = function(self, x, y) self.points[#self.points + 1] = { x, y } end }
        end },
        ActionButtonSpellAlertManager = {},
        hooksecurefunc = function(target, method, fn)
            if type(target) == "string" then fn, method = method, target end
            local key = type(target) == "string" and target or method
            assert(not w.hooks[key], "duplicate native hook " .. key)
            w.hooks[key] = fn
        end,
    }, { __index = _G })
    AB.ENUM.VISIBILITY = { ALWAYS = 1, COMBAT = 2, OUT_OF_COMBAT = 3,
        MOUSEOVER = 4, MOUSEOVER_OR_COMBAT = 5, NEVER = 6 }
    local P = { NS = { IsSecret = IsSecret, Safety = {}, Client = {} }, Suite = S, ActionBars = AB }
    local function Load(path)
        local chunk = assert(loadfile(path)); setfenv(chunk, env); chunk("MSUF_Suite_ActionBars", P)
    end
    Load(root .. "/MSUF_Suite_ActionBars/RangeText.lua")
    Load(root .. "/MSUF_Suite_ActionBars/Paint.lua")
    AB.ResolveAPI(); AB.UpdateCurves()
    local button = { cooldown = {}, chargeCooldown = {}, lossOfControlCooldown = {}, icon = {}, checked = false,
        IsVisible = function() return true end,
        HookScript = function(_, script, fn) w.scripts[script] = fn end }
    function button.icon:SetDesaturation(value) w.desat = value; w.writes = w.writes + 1 end
    function button:SetAlpha(value) w.alpha = value; w.writes = w.writes + 1 end
    function button:GetChecked() w.stateReads = w.stateReads + 1; return self.checked end
    function button:SetChecked(value) w.stateWrites = w.stateWrites + 1; self.checked = value end
    function button.icon:SetVertexColor(r, g, b)
        w.tints = w.tints + 1; w.tintR, w.tintG, w.tintB = r, g, b
    end
    local bar = { native = true, index = 2, buttons = {}, header = { IsVisible = function() return true end } }
    local rec = { native = true, slot = 61, button = button, bar = bar, filled = true }
    bar.buttons[1], AB.records[button], AB.bars[2], AB.owned[1] = rec, rec, bar, rec
    w.ab, w.rec, w.button = AB, rec, button
    AB.style = { rr = 1, rg = 0, rb = 0 }
    rec.stateArt = { SetShown = function(_, shown) w.decorWrites = w.decorWrites + 1; w.decorShown = shown end }
    Load(root .. "/MSUF_Suite_ActionBars/Decorations.lua")
    Load(os.getenv("SUITE_ACTIONBARS_NATIVE_SOURCE") or root .. "/MSUF_Suite_ActionBars/NativeButtons.lua")
    -- Other native painters are outside this contract; their actual feedback is used.
    AB.Painter.api.InRange = function() return w.inRange end
    AB.Painter.api.Usable = function() return true, false end
    AB.RefreshNativeBar(bar)
    setmetatable(button, { __newindex = function() error("Blizzard button field write") end })
    function w:Paint(normal, charge, loss)
        local hook = self.hooks.ActionButton_ApplyCooldown
        if hook then hook(button.cooldown, normal, button.chargeCooldown, charge, button.lossOfControlCooldown, loss) end
    end
    function w:Walk(count)
        for _ = 1, count or 1 do AB.Painter.WalkNative(AB.NativeButtons.Feedback) end
    end
    function w:Reset()
        self.duration, self.evaluations, self.writes, self.checks, self.boundaries = 0, 0, 0, 0, 0
        self.stateReads, self.stateWrites, self.decorWrites, self.tints = 0, 0, 0, 0
    end
    function w:Fade(value, hover)
        if not AB.UpdateAlpha then
            Load(root .. "/MSUF_Suite_ActionBars/Visibility.lua")
            bar.key = { Alpha = "testAlpha", FadeAlpha = "testFade" }
            M.config.testAlpha = 100
            function bar.header:GetAttribute(name)
                if name == "state-vis" then return self.state or "fade" end
            end
            function bar.header:SetAlpha(value) self.alpha = value end
        end
        M.config.testFade, bar.hover = value, hover
        AB.UpdateAlpha(bar)
    end
    function w:Invalidate(kind)
        local hook = kind == "show" and self.scripts.OnShow or self.hooks.UpdateAction
        assert(hook, "missing native invalidation hook"); hook(button)
    end
    return w
end
local function Info(active)
    return setmetatable({ isActive = active }, { __index = function(_, key)
        error("gate read cooldown timing or GCD field " .. key)
    end })
end
local idle, active = Info(false), Info(true)
do
    local flat = New()
    local ab, rec, button = flat.ab, flat.rec, flat.button
    button.checked = true
    flat:Reset()
    for _ = 1, 100 do flat.hooks.UpdateState(button) end
    assert(flat.stateReads == 0 and flat.boundaries == 0 and flat.stateWrites == 0,
        "a flat native button observed Blizzard's checked state without a Suite overlay")
    local noop = function() end
    local shape = setmetatable({}, { __index = function() return noop end })
    rawset(button, "GetWidth", function() return 32 end)
    rawset(button, "GetHeight", button.GetWidth)
    button.cooldown.SetSwipeTexture, button.chargeCooldown.SetSwipeTexture = noop, noop
    button.lossOfControlCooldown.SetSwipeTexture = noop
    rec.borderArt = shape
    setmetatable(rec.stateArt, getmetatable(shape))
    ab.DecorationHost, ab.ShowEdges = noop, noop
    local config = ab.M.config
    config.borderArt, config.borderExpansion, config.borderScale, config.borderSize = 1, 0, 100, 1
    ab.StyleDecoration(rec, 32)
    assert(flat.stateReads == 1 and flat.decorShown == true,
        "enabling a Suite overlay did not show the already checked native button")
    button.checked = flat.secret
    flat.hooks.UpdateState(button)
    assert(flat.decorShown == false, "restricted native checked state was used as decoration")
    config.borderArt, config.castHighlight = 2, false
    ab.StyleDecoration(rec, 32)
    flat:Reset()
    button.checked = true
    flat.hooks.UpdateState(button)
    assert(flat.stateWrites == 1 and not button.checked and flat.stateReads == 0,
        "flat button failed to suppress Blizzard's highlight or queried its own write")
end
do
    local direct = New(false, true)
    assert(not direct.hooks.ActionButton_ApplyCooldown and not direct.hooks.UpdateAction and not direct.scripts.OnShow,
        "native cooldowns registered feedback observers with both effects disabled")
    direct.ab.M.config.desaturateCooldown = true
    direct.ab.UpdateCurves()
    direct.ab.RefreshNativeBar(direct.rec.bar)
    direct:Paint(idle, idle, idle)
    assert(direct.rec.feedbackInactive and direct.hooks.UpdateAction and direct.scripts.OnShow,
        "enabling native feedback did not install its complete observer set")
end
local function Neutral(w, label)
    assert(w.desat == 0 and w.alpha == 1, label .. ": neutral sinks differ")
end
local function Dynamic(w, label)
    assert(w.desat == 1 and w.alpha == .4, label .. ": active sinks differ")
end

-- This is the old-code red assertion: a normal native walk used a duration
-- getter and both evaluations on every inactive button, even with secret times.
local w = New()
w:Paint(idle, idle, idle); w:Reset(); w:Walk(100)
assert(w.duration == 0 and w.evaluations == 0, "inactive native walk exceeded zero duration/evaluation budget")
assert(w.writes == 2, "inactive native walk must paint neutral exactly once")
assert(w.checks == 0 and w.boundaries == 0, "inactive walk added native secret tests or boundaries")
Neutral(w, "inactive")
w:Reset(); w:Paint(idle, idle, idle)
assert(w.checks == 7 and w.boundaries == 1 and w.duration == 0 and w.writes == 0,
    "native paint hook must only check frame/info/activity secrecy and enter one boundary")
w:Walk(100)
assert(w.writes == 0, "repeated native inactive paint reset the neutral gate")
assert(w.hooks.ActionButton_ApplyCooldown and w.hooks.UpdateAction and w.scripts.OnShow, "native hooks absent")
collectgarbage("collect"); collectgarbage("stop")
local memory = collectgarbage("count")
for _ = 1, 1000 do w:Paint(idle, idle, idle); w:Walk() end
local growth = collectgarbage("count") - memory
collectgarbage("restart")
assert(growth < .01, "native inactivity hook/walk allocated per call")

-- Count only instructions in the two actual product chunks. Hook overhead
-- is separate from walks; their native calls are budgeted separately above.
local nativeSource = debug.getinfo(w.ab.NativeButtons.Feedback, "S").source
local paintSource = debug.getinfo(w.ab.Painter.CooldownFeedback, "S").source
local decorSource = debug.getinfo(w.ab.UpdateDecorState, "S").source
local function Instructions(fn)
    local count = 0
    debug.sethook(function()
        local source = debug.getinfo(2, "S").source
        if source == nativeSource or source == paintSource or source == decorSource then count = count + 1 end
    end, "", 1)
    fn()
    debug.sethook()
    return count
end
local idleVM = Instructions(function() w:Walk(100) end)
local hookVM = Instructions(function() for _ = 1, 100 do w:Paint(idle, idle, idle) end end)
w:Paint(active, idle, idle)
local fallbackVM = Instructions(function() w:Walk(100) end)
assert(idleVM < fallbackVM, "inactive walk failed to reduce product VM instructions")
assert(hookVM <= 8300, "native paint hook exceeded its 83-instruction idle budget")
print("ActionBars activity VM/100: idle=" .. idleVM .. " hook=" .. hookVM .. " fallback=" .. fallbackVM)

-- Blizzard's UpdateUsable can write desaturation for a level-link lock.
w:Paint(idle, idle, idle); w:Walk(); w.desat = 1
w.hooks.UpdateUsable(w.button); w:Reset(); w:Walk(10)
Neutral(w, "native usability repaint")
assert(w.writes == 2 and w.duration == 0, "native usable paint kept an obsolete neutral stamp")

-- Start, expiry, recharge and LoC retain today's duration-based outputs.
for _, state in ipairs({ { active, idle, idle }, { idle, active, idle }, { idle, idle, active } }) do
    w.remaining = 5; w:Paint(unpack(state)); w:Reset(); w:Walk(2)
    assert(w.duration == 2 and w.evaluations == 4 and w.writes == 4, "active/charge/LoC fallback call budget")
    Dynamic(w, "active/charge/LoC")
    w.remaining = 0; w:Walk(); Neutral(w, "expiry before native paint")
    w:Paint(idle, idle, idle); w:Reset(); w:Walk(50)
    assert(w.duration == 0 and w.writes == 2, "expiry failed to re-arm neutral gate")
    Neutral(w, "expiry")
end

-- Secret timing fields are never accessed; public inactive flags suffice.
w.secretTime = true; w:Paint(idle, idle, idle); w:Reset(); w:Walk(10)
assert(w.duration == 0 and w.writes == 0, "secret time disabled a public inactive gate")
-- Unknown/secret flags and whole payloads always discard previous inactivity.
for _, payload in ipairs({ w.secret, {}, { isActive = w.secret }, { isActive = 0 } }) do
    for index = 1, 3 do
        w:Paint(idle, idle, idle); w:Walk()
        local args = { idle, idle, idle }; args[index] = payload
        local checks = w.secretChecks
        w:Paint(unpack(args)); w:Reset(); w:Walk()
        if rawequal(payload, w.secret) or rawequal(payload.isActive, w.secret) then
            assert(w.secretChecks > checks, "secret payload was used without testing secrecy")
        end
        assert(w.duration == 1 and w.evaluations == 2, "unknown/secret state kept an inactive gate")
        assert(rawequal(w.desat, w.secret) and rawequal(w.alpha, w.secret), "secret sink values changed")
    end
end
for index = 1, 3 do
    w:Paint(idle, idle, idle); w:Walk()
    local args = { idle, idle, idle }; args[index] = nil
    w:Paint(args[1], args[2], args[3]); w:Reset(); w:Walk()
    assert(w.duration == 1, "nil info was treated as public inactive")
end
w.secretTime = false; w.remaining = 5

-- A slot value change is detected even before its native UpdateAction hook.
w:Paint(idle, idle, idle); w:Walk(); w.rec.slot = 62; w:Reset(); w:Walk()
assert(w.duration == 1, "slot remap reused old inactivity"); Dynamic(w, "slot remap")
w:Paint(idle, idle, idle); w:Reset(); w:Walk()
assert(w.duration == 0 and w.writes == 2, "new slot kept old neutral stamp")
for _, kind in ipairs({ "action", "page", "show" }) do
    w:Paint(idle, idle, idle); w:Walk(); w:Invalidate(kind); w:Reset(); w:Walk()
    assert(w.duration == 1, kind .. " did not invalidate native feedback")
    Dynamic(w, kind)
end
-- A nested native paint precedes UpdateAction's post-hook in Blizzard.
w:Paint(idle, idle, idle); w:Invalidate("action"); w:Reset(); w:Walk()
assert(w.duration == 1, "UpdateAction retained a nested stale native paint")

-- Setting refreshes clear the stamp, while disabled feedback cleans up once.
w:Paint(idle, idle, idle); w:Walk()
w.ab.M.config.cooldownAlpha = 25; w.ab.UpdateCurves(); w:Reset(); w.ab.RefreshNativeBar(w.rec.bar)
assert(w.duration == 1 and w.alpha == .25, "settings refresh reused old inactivity")
w.ab.M.config.desaturateCooldown = false; w.ab.M.config.cooldownAlpha = 100
w.ab.UpdateCurves(); w:Reset(); w.ab.RefreshNativeBar(w.rec.bar)
Neutral(w, "disabled feedback"); assert(w.duration == 0 and w.writes == 2, "disabled cleanup budget")
local boundaries, checks = w.boundaries, w.checks
w:Paint(active, active, active); w:Walk(10)
assert(w.duration == 0 and w.writes == 2, "disabled native walk gained work")
assert(w.boundaries == boundaries and w.checks == checks, "disabled feedback entered the native paint observer")
w.ab.M.config.desaturateCooldown = true; w.ab.M.config.cooldownAlpha = 40
w.ab.UpdateCurves(); w.ab.RefreshNativeBar(w.rec.bar); Dynamic(w, "reenable")

-- Existing LoC replacement and missing duration behavior remain unchanged.
w.ab.Painter.api.LoC = function() return { isActive = true, shouldReplaceNormalCooldown = true } end
w.ab.locActive = true; w:Paint(active, idle, active); w:Reset(); w:Walk()
Neutral(w, "LoC replacement"); assert(w.duration == 0, "LoC replacement queried duration")
w.ab.locActive = false; w.noObject = true; w:Paint(active, idle, idle); w:Walk()
Neutral(w, "missing duration")

-- Unregistered cooldown frames, secret frame arguments and disabled modules
-- cannot seed or reset an owned native button's inactivity.
w.noObject = false; w:Paint(idle, idle, idle); w:Walk()
local hook = w.hooks.ActionButton_ApplyCooldown
hook({}, active, {}, active, {}, active)
local checks = w.secretChecks
hook(w.secret, active, {}, active, {}, active)
assert(w.secretChecks == checks + 1, "secret cooldown frame was used without testing secrecy")
w.ab.M.active = false; w:Paint(active, active, active); w.ab.M.active = true
w:Reset(); w:Walk(10)
assert(w.duration == 0 and w.writes == 0, "foreign/disabled hook changed owned inactivity")
-- Alpha-only mouseover hiding leaves IsVisible true. Native cooldown events
-- must not observe payloads or paint until the existing hover path reveals it.
w = New()
w.remaining = 5
w:Paint(active, idle, idle); w:Walk()
w:Fade(0, false); w:Reset()
for _ = 1, 100 do w:Paint(active, idle, idle); w:Walk() end
assert(w.duration == 0 and w.evaluations == 0 and w.writes == 0,
    "zero-fade mouseover bar performed cooldown paint")
assert(w.boundaries == 0 and w.checks == 0,
    "all dormant native bars still entered a boundary or native secret check")
local dormantWalkVM = Instructions(function() w:Walk(100) end)
print("ActionBars dormant native walk VM/100=" .. dormantWalkVM)
assert(dormantWalkVM <= 500, "an all-dormant native walk inspected the bars")
local dormantVM = Instructions(function() for _ = 1, 100 do w:Paint(active, idle, idle) end end)
assert(dormantVM <= 600, "all-dormant hook exceeded its early-return budget")
print("ActionBars dormant native hook VM/100=" .. dormantVM .. "; native checks=0; boundaries=0")
-- Curves can change while all bars sleep. Waking a direct-duration bar
-- must not arm its old post-hook. Desaturation alone can enable it again.
do
    local mode = New()
    mode:Fade(0, false)
    mode.ab.M.config.desaturateCooldown = false
    mode.ab.M.config.cooldownAlpha = 100
    mode.ab.UpdateCurves()
    mode:Fade(1, false); mode:Reset(); mode:Paint(active, idle, idle)
    assert(mode.checks == 0 and mode.boundaries == 0, "wake revived a disabled cooldown observer")
    mode.ab.M.config.desaturateCooldown = true
    mode.ab.UpdateCurves(); mode:Reset(); mode:Paint(active, idle, idle)
    assert(mode.boundaries == 1, "same-alpha change did not restore native cooldown feedback")
    mode:Fade(0, false); mode:Reset(); mode:Paint(active, idle, idle)
    assert(mode.checks == 0 and mode.boundaries == 0, "second fade did not suspend feedback")
end
-- One visible native bar must not wake the observer of a different hidden bar.
w.ab.bars[3] = { native = true, buttons = {}, header = { IsVisible = function() return true end } }
w:Fade(1, false); w:Fade(0, false); w:Reset()
w:Paint(active, idle, idle)
assert(w.boundaries == 0 and w.checks == 1, "visible neighbor woke a dormant native observer")
w.ab.bars[3] = nil
w:Fade(1, false); w:Fade(0, false); w:Reset()
-- A slot and activity change while asleep cannot reuse the old neutral stamp.
w.rec.slot = 62; w.remaining = 0; w:Paint(idle, idle, idle)
w:Fade(0, true)
Neutral(w, "first reveal after cooldown expiry")
assert(w.duration == 1, "reveal did not synchronously refresh native feedback exactly once")
w:Reset(); w:Fade(0, true)
assert(w.duration == 0, "unchanged hover repeated the reveal refresh")
w:Fade(0, false); w:Reset()
w.rec.bar.header.state = "hide"
w:Fade(0, false); w:Paint(active, idle, idle)
assert(w.duration == 0 and w.boundaries == 0, "fade-to-hidden performed a reveal repaint or observer")
w.rec.bar.header.state = "fade"
w:Fade(0, false); w.remaining = 5; w:Paint(active, idle, idle); w:Reset()
w:Fade(1, false)
Dynamic(w, "one-percent fade is still visible")
assert(w.duration == 1, "changing zero fade to partial visibility did not wake native feedback")
w:Reset(); w:Paint(active, idle, idle); w:Walk()
assert(w.duration == 1, "partial fade stopped live cooldown feedback")
print("ActionBars native inactivity: sink equivalence, invalidations, secret fallbacks and dormant mouseover budgets pass")

-- Native state and usable post-hooks must honor the same dormant flag as
-- normal paint walks. Catch up before the existing reveal raises opacity.
do
    local native = New(true)
    native.rec.usable, native.rec.feedbackNeutral = 1, true
    native:Reset()
    local vm = Instructions(function()
        for i = 1, 100 do native.hooks.UpdateUsable(native.button) end
    end)
    print(("Neutral native usability x100: VM=%d; boundaries=%d; tints=%d"):format(vm, native.boundaries, native.tints))
    assert(native.boundaries == 0 and native.tints == 0 and not native.rec.usable and not native.rec.feedbackNeutral,
        "neutral native usability entered a painter or left a stale cache")
    native.rec.outOfRange = true
    native.ab.Painter.Tint = function() error("test: invalid renderer") end
    native.hooks.UpdateUsable(native.button, nil, true, false)
    assert(native.errors == 1 and native.boundaries == 1, "native usability painter escaped its error boundary")
    native.rec.usable = 1
    native.hooks.UpdateUsable(native.secret)
    native.ab.M.active = false
    native.hooks.UpdateUsable(native.button)
    assert(native.rec.usable == 1 and native.boundaries == 1,
        "a restricted button or disabled permanent hook entered native usability")
end
w = New(true)
w.ab.M.config.castHighlight = false
w.ab.M.config.rangeColoring = true
w.rec.decorFancy = true
w.inRange = false
w.ab.RefreshNativeBar(w.rec.bar)
w.button.checked = true
w.hooks.UpdateState(w.button)
assert(w.button.checked == false and w.decorShown == false, "visible native state contract")
local function NativeBurst()
    for _ = 1, 100 do
        w.button.checked = true -- Blizzard rewrote its native state.
        w.hooks.UpdateState(w.button)
        w.hooks.UpdateUsable(w.button)
    end
end
w:Reset()
-- Steady-state checked repair still reads and writes the secure button.
-- The owned texture needs no visibility write while its state stays hidden.
local visibleVM = Instructions(NativeBurst)
assert(w.stateReads == 100 and w.stateWrites == 100 and w.decorWrites == 0 and w.tints == 100,
    "visible native post-hook changed its native call budget")
assert(visibleVM <= 12000, "visible native post-hook VM overhead exceeded budget")
print("ActionBars visible state/usable x100: VM=" .. visibleVM .. "; native calls=300")
w:Fade(0, false)
NativeBurst() -- Warm table capacities before the repeatable budget.
local memoryMin, vm = math.huge
for _ = 1, 2 do
    collectgarbage("collect"); collectgarbage("stop")
    local before = collectgarbage("count")
    NativeBurst()
    memoryMin = math.min(memoryMin, collectgarbage("count") - before)
    collectgarbage("restart")
end
w:Reset()
vm = Instructions(NativeBurst)
print(("ActionBars dormant state/usable x100: VM=%d checkedReads=%d checkedWrites=%d decor=%d tint=%d KB=%.3f"):format(
    vm, w.stateReads, w.stateWrites, w.decorWrites, w.tints, memoryMin))
assert(w.stateReads == 0 and w.stateWrites == 0 and w.decorWrites == 0 and w.tints == 0,
    "dormant native state/usable post-hooks painted")
assert(memoryMin < .01 and vm <= 6500, "dormant native post-hook allocation/VM budget")
assert(w.boundaries == 100, "dormant state lost isolation or usability entered its painter")
assert(w.rec.feedbackNeutral == nil, "dormant usability lost feedback invalidation")
local header = w.rec.bar.header
local setAlpha = header.SetAlpha
local expectedChecked = false
header.SetAlpha = function(self, alpha)
    if alpha > .01 then
        assert(w.button.checked == expectedChecked and w.decorShown == expectedChecked, "native reveal exposed stale checked art")
        assert(w.tintR == 1 and w.tintG == 0 and w.tintB == 0, "native reveal exposed stale range tint")
    end
    setAlpha(self, alpha)
end
w:Reset(); w:Fade(0, true)
assert(w.stateReads == 1 and w.stateWrites == 1 and w.decorWrites == 0 and w.tints == 1,
    "native reveal must catch state/range up exactly once")
assert(not w.rec.nativeStateDirty, "successful native state catch-up remained dirty")
w:Fade(0, false); w:Reset(); w:Fade(0, true)
assert(w.stateReads == 0 and w.decorWrites == 0 and w.stateWrites == 1,
    "clean fade/reveal repeated state catch-up")
-- Cold refreshes retain the previous unchecked write even while dormant or
-- inactive. A visible repair uses its record directly, not a second lookup.
w:Fade(0, false); w.button.checked = true; w.hooks.UpdateState(w.button); w:Reset()
w.ab.RefreshNativeBar(w.rec.bar)
assert(w.stateWrites == 1 and w.stateReads == 0 and w.button.checked == false and w.rec.nativeStateDirty,
    "dormant settings refresh lost baseline unchecked write")
w.rec.bar.paintDormant = false
w.ab.M.active = false; w.button.checked = true; w:Reset(); w.ab.RefreshNativeBar(w.rec.bar)
assert(w.stateWrites == 1 and w.stateReads == 0 and w.button.checked == false and w.rec.nativeStateDirty,
    "inactive refresh lost baseline unchecked write")
w.ab.M.active = true; w.rec.bar.paintDormant = false; w.ab.records[w.button] = nil
w:Reset(); w.ab.RefreshNativeBar(w.rec.bar)
assert(w.stateReads == 1 and w.decorWrites == 0 and not w.rec.nativeStateDirty,
    "direct record catch-up depended on a second registry lookup")
w.ab.records[w.button] = w.rec
-- A genuinely visible one-percent fade stays live, including secret checked
-- results. Only the normal Public reader decides the decoration state.
w:Fade(0, false); w.ab.M.config.castHighlight = true
expectedChecked = true
w.button.checked = true; w.hooks.UpdateState(w.button); w:Fade(2, false)
assert(w.decorShown == true, "partial fade failed checked-state catch-up")
header.SetAlpha = setAlpha
w.button.checked = w.secret; w:Reset(); w.hooks.UpdateState(w.button)
assert(w.decorShown == false and w.stateReads == 1, "secret checked state reached a Lua comparison")
w.button.checked = true; w.hooks.UpdateState(w.button)
assert(w.decorShown == true, "visible post-hook stopped tracking native state")
-- Full hide, disabled/re-enabled module, and a failed decorator still leave
-- a repairable state. No extra timer or driver is needed.
header.state = "hide"; w:Fade(0, false); w.button.checked = false
w.hooks.UpdateState(w.button); w.ab.M.active = false
w.button.checked = true; w.hooks.UpdateState(w.button); w.ab.M.active = true
header.state = "fade"; w:Fade(0, true)
assert(w.decorShown == true and not w.rec.nativeStateDirty, "hidden disable/re-enable lost current state")
w:Fade(0, false); w.hooks.UpdateState(w.button)
local second = { cooldown = {}, icon = { SetDesaturation = w.button.icon.SetDesaturation }, checked = true,
    GetChecked = w.button.GetChecked, SetChecked = w.button.SetChecked, SetAlpha = w.button.SetAlpha }
local sibling = { native = true, nativeHooks = true, nativeFeedbackHooks = true, slot = w.rec.slot, bar = w.rec.bar, button = second,
    filled = true, nativeStateDirty = true, decorFancy = true,
    stateArt = { SetShown = function(_, shown) w.siblingShown = shown end } }
w.rec.bar.buttons[2], w.ab.records[second] = sibling, sibling
local update = w.ab.UpdateDecorState
w.ab.UpdateDecorState = function(rec)
    if rec == w.rec then error("test decorator failure") end
    update(rec)
end
w.rec.bar.paintDormant = false; w.ab.M.config.rangeColoring = false
w.rec.outOfRange, w.rec.tint = nil, nil
local errors = w.errors or 0
w:Reset(); w.ab.RefreshNativeBar(w.rec.bar)
assert((w.errors or 0) == errors + 1 and w.rec.nativeStateDirty,
    "failed native catch-up lost isolated error or retry state")
assert(w.siblingShown == true and not sibling.nativeStateDirty and w.boundaries == 2 and w.duration == 2,
    "failed native repair aborted sibling state or feedback")
w.ab.UpdateDecorState = update; w.ab.RefreshNativeBar(w.rec.bar)
assert(not w.rec.nativeStateDirty and w.decorShown, "native state retry failed")
print("ActionBars native dormant post-hooks: immediate reveal, visibility, secrets and retry pass")

-- Use the real native hook and tint walk after selecting a different painter.
-- Key-only warnings preserve Blizzard's just-painted usability color without
-- reading it a second time; a cold mode change must clear an old icon warning.
w = New()
local AB, rec = w.ab, w.rec
local keyWrites, keyR, queries = 0, nil, 0
rec.keyText = { SetTextColor = function(_, r) keyWrites, keyR = keyWrites + 1, r end }
AB.style.tints = { { 1, 1, 1 }, { .5, .5, 1 }, { .4, .4, .4 } }
AB.style.kr, AB.style.kg, AB.style.kb = .8, .8, .8
AB.style.rangeKey, AB.style.rangeIcon, AB.styleGen = true, false, 1
AB.M.config.rangeColoring, w.inRange = true, false
AB.Painter.api.Usable = function() queries = queries + 1; return false, true end
AB.ConfigureRangeTint()
rec.tint = 4
AB.NativeButtons.Color(rec)
assert(w.tintR == .5 and w.tintB == 1 and keyR == 1 and queries == 1,
    "key-only mode change retained range icon tint or lost mana color")
local nativeTintWrites = w.tints
w.tintR, w.tintG, w.tintB = .4, .4, .4 -- Blizzard's native unusable paint.
w.hooks.UpdateUsable(w.button)
assert(w.tintR == .4 and w.tints == nativeTintWrites and queries == 1,
    "key-only native post-hook overwrote usability or duplicated its query")
rec.native, rec.usable = false, nil
AB.NativeButtons.Retint(rec)
assert(w.tintR == .5 and queries == 2, "owned key-only tint failed to resolve unknown usability")
rec.native, rec.usable, rec.tint = true, nil, nil
AB.style.rangeIcon, AB.styleGen = true, 2
w.hooks.UpdateUsable(w.button)
assert(w.tintR == 1 and w.tintB == 0 and queries == 2,
    "combined mode did not reach the selected painter in the native hook")
rec.outOfRange, rec.usable = nil, 2
AB.NativeButtons.Retint(rec)
assert(w.tintR == .5 and keyR == .8 and keyWrites == 3,
    "native tint walk retained a warning in range")
AB.style.rangeIcon, w.inRange = false, false
AB.NativeButtons.Color(rec)
assert(keyR == 1, "key-only warning did not become active")
AB.M.config.rangeColoring = false
AB.NativeButtons.Color(rec)
assert(keyR == .8 and rec.outOfRange == nil and w.tintR == .5,
    "disabling range coloring retained a native hotkey warning")
print("ActionBars selected native range painter preserves usability and query budgets")
