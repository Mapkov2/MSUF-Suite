local root = assert(arg[1], "repository root required")
local logOn, instanceType, difficulty = false, "none", 0
local events, messages, calls = {}, {}, {}
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")

LoggingCombat = function(value)
    if value == nil then return logOn end
    logOn = value
    calls[#calls + 1] = value
    return logOn
end
-- Blizzard's /combatlog command uses the same global for reads and writes.
C_ChatInfo = {}
local instanceID
GetInstanceInfo = function() return "test", instanceType, difficulty, nil, nil, nil, nil, instanceID end
local inDelve = false
C_DelvesUI = { HasActiveDelve = function() return inDelve end }
local clock, waits = Support.Clock(), 0
local NativeAfter = C_Timer.After
C_Timer.After = function(seconds, callback)
    assert(seconds == 30)
    waits = waits + 1
    return NativeAfter(seconds, callback)
end
local secret = {}
issecretvalue = function(value) return value == secret end

local suite = { instances = {}, combatLogAtLogin = true } -- S.Start records whether the helper was on at login
suite.Public = function(value) return not issecretvalue(value) end
suite.Text = function(value) return value end
suite.Finite = function(value) return suite.Public(value) and type(value) == "number" end
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/SharedItems.lua"))("Test", { Suite = suite })
function suite.Install(id, module)
    assert(id == "combatLog" and not suite.instances[id])
    suite.instances[id] = module
end
local owner = { Print = function(message) messages[#messages + 1] = message end,
    Dispatch = function(callback, ...) return callback(...) end }
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Combat/CombatLog.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = owner, Suite = suite })
local module = assert(suite.instances.combatLog)
module.active = true
module.config = {
    dungeonMythicPlus = true, raidNormal = true, raidHeroic = true,
    raidMythic = true, stopPolicy = 2, chatNotice = true,
}
module.context = Support.ModuleTimers(root, suite, owner)("combatLog", module, {
    Event = function(_, name, callback, allowCombat)
        assert(Support.InCombatOption(allowCombat) and not events[name], "duplicate event")
        events[name] = callback
    end,
})
local function Fire(name)
    assert(events[name], "missing event " .. name)(module, name)
end
local function Place(kind, id)
    instanceType, difficulty = kind, id or 0
    Fire("ZONE_CHANGED_NEW_AREA")
end

-- Enabling outside selected content does not touch Blizzard's logging state.
module:Enable()
assert(not logOn and #calls == 0 and events.CHALLENGE_MODE_START)

-- A Keystone starts the log. Leaving schedules one stop; returning cancels it.
Place("party", 23)
assert(not logOn, "ordinary Mythic was selected as Mythic+")
instanceType, difficulty = "party", 8
Fire("CHALLENGE_MODE_START")
assert(logOn and module.startedBySuite and #calls == 1)
Place("none")
assert(waits == 1 and logOn)
Place("party", 8)
clock.Advance(31)
assert(logOn, "canceled timer stopped logging after re-entry")
Place("none")
assert(waits == 2)
clock.Advance(29)
assert(logOn, "the delayed stop ran before its delay")
clock.Advance(2)
assert(not logOn and not module.startedBySuite and #calls == 2)

-- A log already running before MSUF enters is always owned by the player.
logOn = true
Place("raid", 14)
assert(not module.startedBySuite)
-- Stopping that log inside the raid is the player's choice too.
logOn = false
Fire("UPDATE_INSTANCE_INFO")
Fire("UPDATE_INSTANCE_INFO")
assert(not logOn and module.manualStop and #calls == 2, "a log the player started and stopped by hand came back")
logOn = true
Place("none")
assert(logOn and waits == 2 and #calls == 2)

-- Selected difficulties are separate, and unclassified content is untouched.
logOn = false
Place("raid", 17)
assert(not logOn)
Place("raid", 15)
assert(logOn and module.startedBySuite)
Place("raid", 999)
assert(logOn and waits == 2, "unknown difficulty stopped an owned log")
Place("none")
module.config.stopPolicy = 1
module:Refresh()
assert(not logOn and #calls == 4, "immediate stop ignored")

-- A user turning logging off in a selected instance is not overruled by
-- later zone or difficulty events inside that same selected category.
Place("party", 8)
assert(logOn)
logOn = false
Fire("UPDATE_INSTANCE_INFO")
assert(not logOn and module.manualStop)
Fire("PLAYER_DIFFICULTY_CHANGED")
assert(not logOn)
Place("none")
Place("party", 8)
assert(logOn and not module.manualStop)

-- Leave-on policy transfers ownership; disabling does not stop that log.
module.config.stopPolicy = 3
Place("none")
assert(logOn and not module.startedBySuite)
module.active = false
module:Disable()
assert(logOn and #calls == 6)
module.active = true
events = {}
module:Enable()

-- Delves report the scenario instance type; the Delves switch decides them.
module.config.stopPolicy, module.config.delve, module.config.scenario = 1, true, false
logOn, module.startedBySuite, module.manualStop = false, false, nil
inDelve = true
Place("scenario", 208)
assert(logOn and module.startedBySuite, "a delve followed the Scenarios switch")
Place("none")
assert(not logOn)
inDelve = false
Place("scenario", 208)
assert(logOn, "difficulty 208 alone did not identify the delve")
Place("none")
Place("scenario", 12)
assert(not logOn, "an ordinary scenario followed the Delves switch")
module.config.delve, module.config.scenario = false, true
inDelve = true
Place("scenario", 208)
assert(not logOn, "a delve followed the Scenarios switch")
inDelve = false
Place("scenario", 12)
assert(logOn, "the Scenarios switch did not start the log")
Place("none")
inDelve, difficulty = secret, secret
Place("scenario", secret)
assert(logOn, "an unreadable delve state must fall back to the Scenarios switch")
Place("none")
inDelve = false
local delveCalls = #calls

-- Unknown logging state is not permission to start or stop recording.
local query = LoggingCombat
for _, bad in ipairs({ secret, "unreadable" }) do
    LoggingCombat = function(value)
        assert(value == nil, "changed combat logging without a readable state")
        return bad
    end
    Place("raid", 14)
    Place("none")
end
LoggingCombat = query

-- No secret or unknown instance result may be indexed or compared.
logOn = false
module.active = true
events = {}
module:Enable()
instanceType = secret
Fire("ZONE_CHANGED_NEW_AREA")
assert(not logOn and #calls == delveCalls)
module.active = false
module:Disable()
assert(#messages == delveCalls and #calls == delveCalls)
-- Retail and WoW Forever always have the APIs combat logging calls.
for _, name in ipairs({ "CombatLog" }) do
    local file = assert(io.open(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_QualityOfLife", name) .. ".lua", "rb"))
    local source = file:read("*a")
    file:close()
    local guarded = source:match("type%(([^)]*)%)%s*[~=]=%s*\"function\"") or source:match("(C_%w+) and C_%w+%.")
    assert(not guarded, name .. ".lua guards " .. tostring(guarded) .. " as if a client lacked it")
end
module.active, module.config.raidNormal = true, true
module.startedBySuite, module.manualStop, logOn = false, nil, false
for _, raidDifficulty in ipairs({242, 243}) do
    Place("raid", raidDifficulty)
    assert(logOn and module.startedBySuite, "Forever normal raid difficulty did not start logging")
    Place("none")
    assert(not logOn)
end
-- A /reload inside a selected raid keeps the log running: the Suite still owns what it started and stops it on leaving.
module.config.stopPolicy, module.config.raidNormal = 1, true
logOn, module.startedBySuite, module.manualStop = false, false, nil
Place("raid", 14)
assert(logOn and module.startedBySuite)
module.startedBySuite, events = nil, {} -- the new Lua state knows nothing of it
module:Enable()
assert(logOn and module.startedBySuite, "a reload forgot that the Suite started the log")
Place("none")
assert(not logOn, "the log kept running after leaving the raid following a reload")
-- A log the player runs outside selected content stays theirs after a reload.
logOn, events = true, {}
module:Enable()
assert(logOn and not module.startedBySuite, "a reload took over the player's own log")
Place("none")
assert(logOn, "a reload stopped the player's own log")
module.active = false
module:Disable()
-- Switched on (or brought by a profile change) during the player's own recording: no reload, so the log stays theirs.
module.startedBySuite, suite.combatLogAtLogin, events = nil, false, {}
instanceType, difficulty = "raid", 14
local writes = #calls
module.active = true
module:Enable()
assert(logOn and not module.startedBySuite, "switching the helper on took over the player's own log")
module.active = false
module:Disable()
-- The same later in a session that began with the helper on.
suite.combatLogAtLogin, module.active, events = true, true, {}
module:Enable()
module.active = false
module:Disable()
assert(logOn and #calls == writes, "switching the helper off stopped the player's own log")

-- Only leaving selected content starts the delay. Edits use the original deadline.
logOn, instanceType, events, module.active = false, "none", {}, true
module.config.stopPolicy, module.config.chatNotice = 2, false
module:Enable()
Place("raid", 14)
Place("none")
local scheduled, notices = waits, #messages
clock.Frame(25)
module.config.chatNotice = true
module:Refresh()
clock.Frame(4)
module.config.pvp = true
module:Refresh()
assert(logOn, "a settings edit stopped logging early")
clock.Frame(1)
assert(not logOn and waits == scheduled, "chat notices moved the delayed stop past 30 seconds")
assert(#messages == notices + 1 and messages[#messages] == "Combat logging stopped.")

-- A refresh with unreadable state must still discard the previous stop.
for _, unknownZone in ipairs({ true, false }) do
    Place("raid", 14)
    Place("none")
    assert(module.stopJob:Pending())
    if unknownZone then instanceType = secret else logOn = secret end
    module:Refresh()
    instanceType, logOn = "none", true
    clock.Frame(30)
    assert(logOn, "an unreadable refresh left a stale stop armed")
end
module.active = false
module:Disable()
events, logOn, instanceID, instanceType, module.active = {}, false, 77, "none", true
module.config.stopPolicy, module.config.logAlways, module.config.logNever = 1, "77, 88", "88"
module:Enable()
Place("party", 23)
assert(logOn and module.startedBySuite, "instance inclusion did not override difficulty")
instanceID = secret
Place("raid", 14)
assert(logOn, "a hidden instance ID changed the current log")
instanceID = 88
Place("raid", 14)
assert(not logOn, "instance exclusion must win over inclusion and difficulty")
logOn = true
module:Refresh()
assert(logOn and not module.startedBySuite, "an exclusion took ownership of a manual log")
module:Disable()
print("Combat logging: event routing, difficulty choices, ownership, timer and manual override passed")
