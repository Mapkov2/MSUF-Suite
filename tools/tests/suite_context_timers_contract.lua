-- Context timers (MSUF_Suite_Modules/Timers.lua): ctx:After, ctx:Coalesce,
-- ctx:Ticker, ctx:Cancel and S.Debounce against the client's C_Timer and
-- frame clock (Support.Clock). Covers restarts, coalescing, Release,
-- combat, raising callbacks and steady-state allocation.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")

local reported = {}
local locked = false
local S = { instances = {}, catalog = {} }
local NS = {
    Suite = S, Dispatch = Support.Dispatcher(reported),
    Finish = function(callback, ...) return true, callback(...) end,
    IsCombatLocked = function() return locked end,
    Client = { SupportsEvent = function() return true end },
    Skin = { Release = function() end, Acquire = function() return nil end },
    Safety = { IsForbidden = function() return false end },
}
_G.MSUFSuite = NS
CreateFrame = function()
    local frame = { events = {} }
    function frame:SetScript(name, fn) self[name] = fn end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterAllEvents() self.events = {} end
    return frame
end
InCombatLockdown = function() return locked end
local clock = Support.Clock()
local files = Support.TocFiles(root, "MSUF_Suite_Modules")
local runtimeAt
for i, file in ipairs(files) do
    if file == "Runtime.lua" then runtimeAt = i end
end
assert(runtimeAt and files[runtimeAt + 1] == "SlashCommands.lua" and files[runtimeAt + 2] == "Timers.lua",
    "the shared runtime must load Runtime, SlashCommands and Timers in order")
local private = Support.Load(root, "MSUF_Suite_Modules", {}, "Timers.lua")
assert(private.Context and S.NewContext and S.Debounce, "the timer primitives did not load")

local module = { active = true }
S.instances.timed = module
local ctx = S.NewContext("timed")

local function Reported(count, why)
    assert(#reported == count, why .. " (" .. #reported .. " reported: " .. tostring(reported[#reported]) .. ")")
end

------------------------------------------------------------------ After
local runs, lastOwner = 0, nil
local function Once(owner)
    runs = runs + 1
    lastOwner = owner
end
local handle = ctx:After(.5, Once)
assert(handle:Pending() and ctx:After(.5, Once) == handle, "one handle per callback")
clock.Advance(.4)
assert(runs == 0, "After ran before its delay")
clock.Advance(.15)
assert(runs == 1 and lastOwner == module and not handle:Pending(), "After did not run once with the module")
clock.Advance(2)
assert(runs == 1, "After ran twice")

-- A restart moves the deadline. One that extends it keeps the armed tick and
-- arms again once for the rest; one that shortens it arms a new wait.
local native = clock.native
ctx:After(.5, Once)
clock.Advance(.3)
for _ = 1, 20 do ctx:After(.5, Once) end
assert(clock.native == native + 1, "extending restarts called C_Timer again")
clock.Advance(.45)
assert(runs == 1, "a restart did not move the deadline")
clock.Advance(.1)
assert(runs == 2, "the restarted deadline did not run")
ctx:After(5, Once)
ctx:After(.1, Once)
clock.Advance(.15)
assert(runs == 3, "a shorter restart waited for the old deadline")
clock.Advance(6)
assert(runs == 3, "the abandoned long wait ran")
ctx:After(0, Once)
assert(runs == 3, "a zero delay ran inside the call")
clock.Frame()
assert(runs == 4, "a zero delay did not run on the next frame")

-- A deadline never runs early: GetTime() has reached it when fn runs.
local dueAt, exact = 0, 0
local function Exact()
    assert(GetTime() >= dueAt, "After ran before its deadline")
    exact = exact + 1
end
for _, delay in ipairs({ .1, 1 / 3, 2.7, .05, 0 }) do
    dueAt = GetTime() + delay
    ctx:After(delay, Exact)
    clock.Advance(delay + .05)
end
Reported(0, "a deadline ran early")
assert(exact == 5, "a deadline did not run")

-- Inactive modules get no callback; ctx:Cancel drops the run.
module.active = false
ctx:After(.1, Once)
clock.Advance(.2)
module.active = true
assert(runs == 4, "After ran for an inactive module")
ctx:After(.1, Once)
ctx:Cancel(Once)
clock.Advance(.2)
assert(runs == 4 and not handle:Pending(), "ctx:Cancel did not drop the pending run")

------------------------------------------------------------------ Coalesce
local seen, flushes = {}, 0
local requeue = false
local job
local function Flush(owner, keys)
    assert(owner == module)
    flushes = flushes + 1
    for key in pairs(keys) do
        seen[#seen + 1] = key
        keys[key] = nil
    end
    if requeue then
        requeue = false
        job:Add("again")
    end
end
local keys = {}
job = ctx:Coalesce(.25, Flush, keys)
assert(job.pending == false and not job:Pending(), "a new job is idle")
native = clock.native
job:Add("a")
job:Add("b")
job:Add("a")
job:Request()
assert(job.pending and clock.native == native + 1, "a burst armed more than one wait")
clock.Advance(.2)
assert(flushes == 0, "the job ran before its delay")
clock.Advance(.1)
table.sort(seen)
assert(flushes == 1 and #seen == 2 and seen[1] == "a" and seen[2] == "b" and not next(keys),
    "the burst did not run once with every key")
-- A request from inside the run waits a full delay again.
requeue = true
job:Add("first")
clock.Advance(.3)
assert(flushes == 2 and job.pending, "a request made by the run was lost")
clock.Advance(.3)
assert(flushes == 3 and seen[#seen] == "again", "the run's own request did not run")
-- Clear forgets the request; a new one rides on the wait in flight.
job:Add("x")
clock.Advance(.1)
job:Clear()
job:Add("y")
clock.Advance(.16)
assert(flushes == 4, "a request after Clear did not ride on the wait in flight")
-- Cancel makes the wait in flight stale; the next request waits the full delay.
job:Add("z")
clock.Advance(.1)
job:Cancel()
job:Add("w")
clock.Advance(.2)
assert(flushes == 4, "a cancelled wait in flight still ran the job")
clock.Advance(.1)
assert(flushes == 5, "the request after Cancel did not wait the full delay")
assert(ctx:Coalesce(.25, Flush) == job and job.keys == keys, "Coalesce lost the job or its key set")
-- A job is an event callback too (ctx:Event(event, job)): the event requests
-- it. The event runs through Dispatch (securecallfunction), which takes
-- functions only, so the context registers the job's event function.
local refusedBefore = #reported
ctx:Event("UNIT_AURA", job)
assert(type(ctx.callbacks.UNIT_AURA) == "function", "a job was registered as a table")
ctx.frame.OnEvent(ctx.frame, "UNIT_AURA", "player")
ctx.frame.OnEvent(ctx.frame, "UNIT_AURA", "player")
Reported(refusedBefore, "the event callback of a job raised")
assert(job.pending, "an event did not request the job")
clock.Advance(.3)
assert(flushes == 6 and not job.pending, "event requests did not coalesce into one run")
-- Handles keep the module their context belongs to: one must be installed.
assert(not pcall(S.NewContext("missing").After, S.NewContext("missing"), 1, Once),
    "a context without an installed module made a timer")

------------------------------------------------------------------ Ticker
local ticks = 0
local function Tick(owner)
    assert(owner == module)
    ticks = ticks + 1
end
local ticker = ctx:Ticker(1, Tick)
assert(ticker:Running() and ctx:Ticker(1, Tick) == ticker and clock.tickers == 1, "a running ticker restarted")
clock.Advance(3.05)
assert(ticks == 3, "the ticker did not tick every interval")
ctx:Ticker(.5, Tick)
assert(clock.tickers == 2, "a new interval did not restart the ticker")
clock.Advance(1.02)
assert(ticks == 5, "the restarted ticker kept the old interval")
ctx:Cancel(Tick)
clock.Advance(3)
assert(ticks == 5 and not ticker:Running(), "a cancelled ticker kept ticking")

------------------------------------------------------------------ one kind per callback
local ok = pcall(ctx.Coalesce, ctx, 1, Once)
assert(not ok, "one callback served two kinds of timer")

------------------------------------------------------------------ errors
local raises = 0
local function Raise()
    raises = raises + 1
    error("timer callback raised")
end
local function RaiseJob() Raise() end
local function RaiseTick() Raise() end
ctx:After(.1, Raise)
clock.Advance(.2)
Reported(1, "a raising After was not reported")
ctx:After(.1, Raise)
clock.Advance(.2)
assert(raises == 2, "a raising After could not run again")
Reported(2, "the second raise was not reported")
local raisingJob = ctx:Coalesce(.1, RaiseJob)
raisingJob:Request()
clock.Advance(.2)
assert(raises == 3 and not raisingJob.pending, "a raising job stayed pending")
raisingJob:Request()
clock.Advance(.2)
assert(raises == 4, "a raising job could not run again")
ctx:Ticker(1, RaiseTick)
clock.Advance(2.05)
assert(raises == 6, "a raising ticker stopped ticking")
ctx:Cancel(RaiseTick)
Reported(6, "raising callbacks were not reported once each")

------------------------------------------------------------------ combat
-- Timers are not protected: they run in combat, and Release cancels in combat.
locked = true
ctx:After(.1, Once)
clock.Advance(.2)
assert(runs == 5, "After did not run in combat")
job:Add("combat")
clock.Advance(.3)
assert(flushes == 7, "a job did not run in combat")

------------------------------------------------------------------ Release
ctx:After(.2, Once)
job:Add("released")
ctx:Ticker(1, Tick)
ctx:Release()
assert(not job.pending and not ticker:Running() and not handle:Pending(), "Release left a timer pending")
clock.Advance(3)
assert(runs == 5 and flushes == 7 and ticks == 5, "a timer ran after Release")
locked = false
-- The context and its handles stay usable after Release (the next Enable).
ctx:After(.1, Once)
job:Add("next")
ctx:Ticker(1, Tick)
clock.Advance(1.05)
assert(runs == 6 and flushes == 8 and ticks == 6, "timers did not work again after Release")
ctx:Release()
-- A context that never made a timer releases without one.
S.NewContext("timed"):Release()
Reported(6, "Release raised")

------------------------------------------------------------------ S.Debounce
local debounced = 0
local debounce = S.Debounce(.3, function() debounced = debounced + 1 end)
debounce:Request()
clock.Advance(.2)
debounce:Request()
clock.Advance(.2)
assert(debounced == 0 and debounce:Pending(), "a debounce ran before the last request settled")
clock.Advance(.15)
assert(debounced == 1 and not debounce:Pending(), "the debounce did not run once")
debounce:Request()
debounce:Cancel()
clock.Advance(1)
assert(debounced == 1, "a cancelled debounce ran")
local failing = S.Debounce(.1, function() error("debounce raised") end)
failing:Request()
clock.Advance(.2)
Reported(7, "a raising debounce was not reported")

------------------------------------------------------------------ cancel and restart
-- A cancel and a restart while the wait is in flight reuse it: no new tick
-- and no second C_Timer wait, and the restart still runs once, on time.
local restarted = 0
local function Restarted() restarted = restarted + 1 end
local wait = ctx:After(1, Restarted)
clock.Advance(.2)
local firstTick, armed = wait.tick, clock.native
for _ = 1, 10 do
    ctx:Cancel(Restarted)
    ctx:After(1, Restarted)
end
assert(wait.tick == firstTick and clock.native == armed, "a cancel and restart armed a new wait")
clock.Advance(.95)
assert(restarted == 0, "the restart ran at the cancelled deadline")
clock.Advance(.1)
assert(restarted == 1 and not wait:Pending(), "the restart did not run once at its deadline")
ctx:After(1, Restarted)
ctx:Cancel(Restarted)
clock.Advance(2)
assert(restarted == 1, "a cancelled wait ran")
-- A cancelled job's next request waits the full delay on the job's second
-- tick, so cancels and requests while armed use two ticks at most.
local runsAfterCancel, ticks, distinct = 0, {}, 0
local cancelled = ctx:Coalesce(.5, function() runsAfterCancel = runsAfterCancel + 1 end)
for round = 1, 6 do
    cancelled:Request()
    clock.Advance(.1)
    cancelled:Cancel()
    cancelled:Request()
    if not ticks[cancelled.tick] then ticks[cancelled.tick], distinct = true, distinct + 1 end
    clock.Advance(.45)
    assert(runsAfterCancel == round - 1, "the request after Cancel ran on the cancelled wait")
    clock.Advance(.1)
    assert(runsAfterCancel == round, "the request after Cancel did not run after its full delay")
end
assert(distinct <= 2, "cancels and requests made " .. distinct .. " ticks")
-- Two cancels inside one delay leave both ticks in flight: a third serves.
cancelled:Request()
clock.Advance(.1)
cancelled:Cancel()
cancelled:Request()
clock.Advance(.1)
cancelled:Cancel()
cancelled:Request()
clock.Advance(.45)
assert(runsAfterCancel == 6, "a request ran on a cancelled wait")
clock.Advance(.1)
assert(runsAfterCancel == 7, "the last request did not run after its full delay")

------------------------------------------------------------------ steady state allocates nothing
local function Kilobytes(count)
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, count do
        ctx:After(10, Once)
        job:Add("warm")
        job:Request()
    end
    local used = collectgarbage("count") - before
    collectgarbage("restart")
    return used
end
ctx:After(10, Once)
job:Add("warm")
local idle, used = Kilobytes(0), Kilobytes(500)
assert(used - idle < .001, string.format("restarts and pending requests allocated %.3f KB", used - idle))
ctx:Release()
print("suite_context_timers_contract: OK")
