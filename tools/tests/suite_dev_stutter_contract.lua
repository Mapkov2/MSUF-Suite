-- Suite Dev Mode stutter monitor: the old/new host matrix, the page controls,
-- /msufdev stutter and off, the probe source contract, and the selected MSUF
-- monitor wrapping and restoring the Suite's own event and timer slots.
local root = assert(arg[1], "Suite root required")
local core = assert(arg[2], "MSUF host root required"):gsub("\\", "/"):gsub("/$", "")
local secret = newproxy()
local prints, opened, created, timers = {}, {}, 0, 0
local function Unused() error("Dev Mode started background work") end
local function Noop() end

CreateFrame, hooksecurefunc = function() created = created + 1 error("frame made at load") end, Unused
C_Timer = setmetatable({}, { __index = function() timers = timers + 1 return Unused end })
SlashCmdList = {}
EventRegistry = { RegisterCallback = Noop }
C_CVar = { GetCVar = function() return nil end, GetCVarInfo = Noop, SetCVar = Unused }
local combat = false
local function Identity(value) return value end
local Suite = {
    IsSecret = function(value) return rawequal(value, secret) end,
    Public = function(value) return not rawequal(value, secret) end,
    IsCombatLocked = function() return combat end,
    InCombat = function() return combat end,
    Dispatch = function(fn, ...) return fn(...) end,
    Text = Identity,
    Print = function(message) prints[#prints + 1] = message end,
    Menu = { Open = function(page) opened[#opened + 1] = page return true end },
    Client = { isForever = false },
    RootDB = {},
}
assert(loadfile(root .. "/MSUF_Suite/Core/DevBarAnimationText.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/DevBarAnimation.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/DevMode.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
local Dev, Run = Suite.DevMode, assert(SlashCmdList.MSUFSUITEDEVMODE)

local switches, actions, texts, spec
local P = {
    Suite = Suite, Tr = Identity, Meta = function() end, FinishBody = Noop,
    W = { PageBuilder = function() return { Section = function() return {} end, width = 720 } end },
    HM = { GetSectionWidth = function() end },
    M = {
        AddTooltip = function(widget, title) widget.tooltipTitle = title end,
        BindDropdownAt = Noop,
        BindSwitchAt = function(_, _, label, _, _, _, get, set) switches[label] = { get, set } end,
    },
    RegisterPage = function(page) spec = page end,
    Description = function() return { GetStringHeight = function() return 14 end } end,
    Text = function(_, text) texts[#texts + 1] = text return { GetStringHeight = function() return 14 end } end,
    Button = function(_, _, label, _, _, _, click)
        actions[label] = click
        return { GetHeight = function() return 26 end }
    end,
}
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/DevMode.lua"))("MSUF_Suite_Options", P)
local function Build()
    switches, actions, texts = {}, {}, {}
    spec.build({})
end
assert(created == 0 and timers == 0, "loading Dev Mode made a frame or timer")

------------------------------------------------------------------ older host
MSUF_HostAPI = { version = 1, GetTaintReport = function() end }
Build()
assert(not actions["Start or stop stutter monitor"] and not actions["Stutter Report"], "an older host got monitor controls")
assert(texts[#texts] == "Update MSUF to use the stutter monitor.", "an older host got no note")
assert(Dev.GetStutterMonitor() == nil and Dev.SetStutter(true) == false)
Run("stutter on")
assert(prints[#prints] == "Not available on this client.", tostring(prints[#prints]))
combat = true
Run("stutter report")
assert(prints[#prints] == "Not available in combat.", "a combat refusal was reported as unsupported")
combat = false
assert(Dev.SetAll(false) == false, "turning diagnostics off failed on an older host")
MSUF_HostAPI = nil
Build()
assert(texts[#texts] == "Update MSUF to use the stutter monitor.")

------------------------------------------------------------------ newer host, recorded monitor
local loads, calls, running = {}, {}, false
local fake = {
    version = 1,
    Start = function() calls[#calls + 1] = "start" running = true return true end,
    Stop = function() calls[#calls + 1] = "stop" local was = running running = false return was end,
    IsRunning = function() return running end,
    ShowReport = function() calls[#calls + 1] = "show" return true end,
}
local served = fake
MSUF_HostAPI = { version = 1, GetStutterMonitor = function(load) loads[#loads + 1] = load return served end }
Build()
local toggle = assert(actions["Start or stop stutter monitor"], "the Dev Mode page has no monitor button")
assert(actions["Stutter Report"] and not switches["Monitor frame spikes"], "the monitor still has a switch")
toggle()
assert(running and calls[#calls] == "start" and loads[#loads - 1] == true, "the button did not load and start the monitor")
assert(prints[#prints]:find("Stutter monitor on", 1, true))
toggle()
assert(not running and calls[#calls] == "stop" and prints[#prints] == "Stutter monitor off.")
-- The monitor ended by itself: the next click reads that state, starts a new
-- run and says so at once.
toggle()
running = false
toggle()
assert(running and calls[#calls] == "start" and prints[#prints]:find("Stutter monitor on", 1, true),
    "a click after an automatic stop did not act on the actual state")
actions["Stutter Report"]()
assert(calls[#calls] == "show" and loads[#loads] == true)
actions["Turn off all diagnostics"]()
assert(not running and calls[#calls] == "stop" and loads[#loads] == false,
    "Turn off all diagnostics did not stop the monitor or loaded it")
Run("stutter")
assert(running and prints[#prints]:find("Stutter monitor on", 1, true))
Run("stutter")
assert(not running and prints[#prints] == "Stutter monitor off.")
Run("stutter on")
Run("off")
assert(not running and loads[#loads] == false, "/msufdev off did not stop the monitor")
Run("stutter report")
assert(calls[#calls] == "show")
-- The verbs of /msuf stutter work here too.
Run("stutter start")
assert(running and calls[#calls] == "start", "/msufdev stutter start did not start the monitor")
Run("stutter stop")
assert(not running and calls[#calls] == "stop", "/msufdev stutter stop did not stop the monitor")
local before = #calls
Run("stutter sideways")
assert(#calls == before and prints[#prints]:find("/msufdev stutter start | stop | report", 1, true)
    and prints[#prints]:find("/msuf stutter)", 1, true), "an unknown word was not answered or does not name /msuf stutter")
served = { version = 2, Start = Unused, Stop = Unused, IsRunning = Unused, ShowReport = Unused }
Build()
assert(not actions["Start or stop stutter monitor"] and Dev.SetAll(false) == false, "an unknown monitor version was used")
served = fake

------------------------------------------------------------------ probe source
local probes = assert(Suite.API.GetStutterProbes())
assert(probes.version == 1 and probes == Suite.API.GetStutterProbes(), "the probe source is not one versioned table")
local function Route(name, log)
    return function(module, event, keys)
        log[#log + 1] = { name, module, event, keys }
        return name, nil, event
    end
end
local log = {}
local bagEvent, bagTimer, cdmEvent, otherEvent = Route("bagEvent", log), Route("bagTimer", log),
    Route("cdmEvent", log), Route("otherEvent", log)
local bagHandle = setmetatable({ fn = bagTimer }, { __index = {} })
local bags = { active = true, context = { callbacks = { BAG_UPDATE = bagEvent }, timers = { [bagTimer] = bagHandle } } }
local cdm = { active = true, context = { callbacks = { SPELL_UPDATE_COOLDOWN = cdmEvent } } }
local other = { active = true, context = { callbacks = { PLAYER_MONEY = otherEvent } } }
Suite.Suite = { instances = { bags = bags, cooldownManager = cdm, chat = other } }
local added = {}
probes.Collect(function(owner, key, label) added[label] = { owner, key } end)
assert(added["Bags: BAG_UPDATE"] and added["Bags: BAG_UPDATE"][1] == bags.context.callbacks)
assert(added["Bags: deferred work"] and added["Bags: deferred work"][1] == bagHandle and added["Bags: deferred work"][2] == "fn")
assert(added["Cooldown Manager: SPELL_UPDATE_COOLDOWN"] and not added["chat: PLAYER_MONEY"])
local count = 0
for _ in pairs(added) do count = count + 1 end
assert(count == 3, "the probe source offered slots outside Bags and the Cooldown Manager")
assert(rawequal(bags.context.callbacks.BAG_UPDATE, bagEvent), "the probe source changed a slot itself")

------------------------------------------------------------------ real MSUF monitor
local now, reads = 0, 0
GetTimePreciseSec = function() reads = reads + 1 return now / 1000 end
local frames = {}
CreateFrame = function(kind, name)
    assert(kind == "Frame" and name == nil)
    local frame = { scripts = {}, events = {} }
    function frame:SetScript(script, fn) self.scripts[script] = fn end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterAllEvents() self.events = {} end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    frames[#frames + 1] = frame
    return frame
end
GetBuildInfo = function() return "12.2.0", "71601", "", 120200 end
local MSUF = {
    MSUF2 = { RegisterMenuCommand = function() return true end },
    L = setmetatable({}, { __index = function(_, key) return key end }),
    Util = { IsSecret = Suite.IsSecret, InCombat = function() return false end },
    Client = { SupportsEvent = function() return true end, Flavor = "Mainline", Interface = select(4, GetBuildInfo()) },
    GetAddonVersion = function() return "test" end,
    UF = { attachedFrameList = {} },
    SuiteLink = { StutterProbes = function() return Suite.API.GetStutterProbes() end },
    RunHostAPIStep = function(_, step, ...) return pcall(step, ...) end,
}
assert(loadfile(core .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_StutterMonitor.lua"))(
    "MidnightSimpleUnitFrames_Options", MSUF)
local monitor = assert(MSUF.StutterMonitor)
MSUF_HostAPI = { version = 1, GetStutterMonitor = function() return monitor end }
local function RouteEvent(module, event, ...)
    local callback = module.context.callbacks[event]
    if callback then return callback(module, event, ...) end
end
local function Fire(handle, module) return handle.fn(module, "keys") end

Build()
actions["Start or stop stutter monitor"]()
assert(monitor.IsRunning() and #frames == 1, "the page did not start the MSUF monitor")
assert(not rawequal(bags.context.callbacks.BAG_UPDATE, bagEvent) and not rawequal(rawget(bagHandle, "fn"), bagTimer))
assert(not rawequal(cdm.context.callbacks.SPELL_UPDATE_COOLDOWN, cdmEvent))
assert(rawequal(other.context.callbacks.PLAYER_MONEY, otherEvent), "a module outside the probe set was wrapped")
for index = #log, 1, -1 do log[index] = nil end
local first, second, third = RouteEvent(bags, "BAG_UPDATE", 3)
assert(first == "bagEvent" and second == nil and third == "BAG_UPDATE" and log[1][2] == bags and log[1][4] == 3)
local name = Fire(bagHandle, bags)
assert(name == "bagTimer" and log[2][2] == bags and log[2][3] == "keys", "a wrapped timer function changed its call")
-- A module enabled while the monitor runs is found after ADDON_LOADED.
local lateEvent = Route("lateEvent", log)
cdm.context.callbacks.SPELL_UPDATE_CHARGES = lateEvent
frames[1].scripts.OnEvent(frames[1], "ADDON_LOADED", "MSUF_Suite_CooldownManager")
for _ = 1, 40 do
    now = now + 10
    frames[1].scripts.OnUpdate(frames[1], 0.01)
end
assert(not rawequal(cdm.context.callbacks.SPELL_UPDATE_CHARGES, lateEvent), "a late module slot was not wrapped")
-- A module that re-registers its event during the run keeps its new function.
local replaced = Route("replaced", log)
bags.context.callbacks.BAG_UPDATE = replaced
Run("off")
assert(not monitor.IsRunning() and frames[1].scripts.OnUpdate == nil and next(frames[1].events) == nil)
assert(rawequal(bags.context.callbacks.BAG_UPDATE, replaced), "stop overwrote a module's newer callback")
assert(rawequal(rawget(bagHandle, "fn"), bagTimer) and rawequal(cdm.context.callbacks.SPELL_UPDATE_COOLDOWN, cdmEvent))
assert(rawequal(cdm.context.callbacks.SPELL_UPDATE_CHARGES, lateEvent), "a late slot kept its wrapper")
before = reads
RouteEvent(bags, "BAG_UPDATE")
Fire(bagHandle, bags)
RouteEvent(cdm, "SPELL_UPDATE_COOLDOWN")
assert(reads == before, "the monitor sampled after /msufdev off")
local report = monitor.GetReport()
assert(report:find("Suite probes on", 1, true), "the report lost the Suite probes")
assert(report:find("Mainline 12.2.0 (build 71601, interface 120200)", 1, true), "wrong client in the report")
assert(created == 0 and timers == 0, "Dev Mode made a frame or timer of its own")
print("Suite Dev Mode stutter monitor: host matrix, page, commands and Suite slot lifecycle passed")
