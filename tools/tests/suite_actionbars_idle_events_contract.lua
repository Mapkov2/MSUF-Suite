local root = assert(arg[1], "repository root required")
local SECRET = {}
local function IsSecret(value) return rawequal(value, SECRET) end
local function Noop() end
local reads, tints, usable, plans = 0, 0, 0, 0
local rec = { rangeSlot = 61, native = true, bar = {} }
local events, options, context = {}, {}, {}
function context:Event(event, handler, option) events[event], options[event] = handler, option end
function context:RemoveEvent(event) events[event], options[event] = nil, nil end
local module = { active = true, config = { rangeColoring = true, procGlow = 0 }, context = context }
local suite = { Public = function(value) return not IsSecret(value) end }
local actionBars = {
    M = module,
    ENUM = { PROC_GLOW = { NONE = 0, PIXEL = 2 }, BAR = { MAIN = 1, LAST_ACTION = 0 } },
    bars = {}, owned = {}, BAR_COUNT = 0,
    MarkAll = Noop, InvalidateProc = Noop,
    Painter = {
        slotMap = { [61] = { rec } }, Remap = Noop, api = { HasAction = function() return true end },
        Visible = function() reads = reads + 1 return true end,
        Tint = function() tints = tints + 1 end,
        Usable = function() usable = usable + 1 end,
    },
    Dirty = {
        slots = {}, grid = {}, protected = {}, reported = {}, gridFill = {}, gridHold = {}, spellCooldowns = {},
        Schedule = function() plans = plans + 1 end, WakeRetry = Noop, Mark = Noop, Reset = Noop,
    },
}
Constants = { SpellCooldownConsts = { GLOBAL_RECOVERY_CATEGORY = 133 } }
C_LossOfControl = { GetActiveLossOfControlDataCountByUnit = function() return 0 end }
local action = 2052
GetActionInfo = function() return "spell", action end
assert(loadfile(root .. "/MSUF_Suite_ActionBars/Events.lua"))("MSUF_Suite_ActionBars", {
    NS = { IsSecret = IsSecret, Client = { isForever = false } }, Suite = suite, ActionBars = actionBars,
})
actionBars.StartDispatcher()

local function Fire(event, ...) events[event](module, event, ...) end
local range, slot = "ACTION_RANGE_CHECK_UPDATE", "ACTIONBAR_SLOT_CHANGED"
Fire(range, 61, false, true)
assert(reads == 1 and tints == 1 and rec.outOfRange == true)
for _ = 1, 114 do Fire(range, 61, false, true) end
assert(reads == 1 and tints == 1, "unchanged range events rechecked bar visibility or painted")
Fire(range, 61, true, true)
assert(reads == 2 and usable == 1 and rec.outOfRange == nil, "a real range change failed to repaint")
Fire(range, SECRET, false, true)
assert(reads == 2 and tints == 1, "a secret slot reached a bar")

Fire(slot, 61)
for _ = 1, 114 do Fire(slot, 61) end
assert(plans == 1, "unchanged native slots queued grid work")
action = 2053
Fire(slot, 61)
assert(plans == 2, "a different slotted spell did not update its grid")
for _, event in ipairs({ range, slot }) do
    assert(options[event].direct and options[event].inCombat, "idle slot/range work entered the generic router")
end
module.config.rangeColoring = false
actionBars.SyncOptionalEvents()
assert(not events[range] and events[slot], "disabling range removed the wrong listener")
print("ActionBars idle events: 114 stable range updates skipped visibility reads; 114 stable slot events queued no grid work")

-- Unmapped cooldowns need no schedule. Both payload predicates must
-- conservatively invalidate all cooldowns for any protected field.
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local strict = Support.StrictSecrets(root)
strict.Install()
local path = root .. "/MSUF_Suite_ActionBars/Events.lua"
local hidden = strict.New("number")
local oldAny = hasanysecretvalues
for _, native in ipairs({ false, true }) do
    local singles, batches, all = 0, 0, 0
    local function Single(v)
        singles = singles + 1
        return strict.IsSecret(v)
    end
    local function Batch(a, b, c)
        batches = batches + 1
        return strict.IsSecret(a) or strict.IsSecret(b) or strict.IsSecret(c)
    end
    hasanysecretvalues = native and Batch or nil
    local first, second = {}, {}
    local marked = actionBars.Dirty.spellCooldowns
    actionBars.Painter.spellButtons = { [10] = { first }, [20] = { second }, [30] = {} }
    actionBars.Dirty.Mark = function(kind) assert(kind == "cooldown") all = all + 1 end
    assert(loadfile(path))("MSUF_Suite_ActionBars", {
        NS = { IsSecret = Single, Client = { hasSecrets = true } }, Suite = suite, ActionBars = actionBars,
    })
    actionBars.StartDispatcher()
    plans, singles, batches = 0, 0, 0
    local stop = strict.Watch(path, { strict = true })
    local event = "SPELL_UPDATE_COOLDOWN"
    Fire(event, 99)
    assert(plans == 0 and all == 0)
    if native then assert(batches == 1 and singles == 1, "batch the three fields of a named spell")
    else assert(batches == 0 and singles == 4, "every field requires a fallback guard") end
    Fire(event, 30)
    assert(plans == 0 and all == 0)
    Fire(event, 10, 20, 0, 0)
    assert(plans == 1 and marked[first] and marked[second])
    marked[first], marked[second] = nil, nil
    Fire(event, 99, 20)
    assert(plans == 2 and not marked[first] and marked[second])
    marked[second] = nil
    Fire(event, hidden, 20)
    Fire(event, 10, hidden)
    Fire(event, 10, nil, hidden)
    Fire(event, 10, nil, 0, hidden)
    local oldSingles, oldBatches = singles, batches
    Fire(event, nil)
    assert(singles == oldSingles + 1 and batches == oldBatches, "unnamed event inspected extra fields")
    Fire(event, 10, nil, 0, 133)
    Fire(event, 99, nil, 77)
    assert(all == 7 and plans == 2 and not marked[first] and not marked[second])
    local errors = stop()
    assert(#errors == 0, table.concat(errors, "\n"))
end
hasanysecretvalues = oldAny
