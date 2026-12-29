local root = assert(arg[1], "repository root required")
local measureOnly = arg[2] == "measure"
local checks = 0
local function Check(value, message)
    checks = checks + 1
    assert(value, message)
end
local noop = function() end
local function wipe(t) for k in pairs(t) do t[k] = nil end end
local idChecks = 0
local secrets = setmetatable({}, { __mode = "k" })
local secret = {}
secrets[secret] = true
local calls = { spell = 0, item = 0, secret = 0, overlay = 0, writes = 0, timers = 0 }
issecretvalue = function(value)
    calls.secret = calls.secret + 1
    if type(value) == "number" then idChecks = idChecks + 1 end
    return secrets[value] == true
end
local function Public(value) return not issecretvalue(value) end
local answer, power, itemAnswer, itemPower = true, false, false, true
C_Spell = {
    GetSpellPowerCost = function() return nil end,
    IsSpellUsable = function() calls.spell = calls.spell + 1; return answer, power end,
    IsSpellInRange = function() error("unexpected range query") end }
C_Item = { IsUsableItem = function() calls.item = calls.item + 1; return itemAnswer, itemPower end }
C_SpellActivationOverlay = { IsSpellOverlayed = function() calls.overlay = calls.overlay + 1; return false end }
local queued
C_Timer = { After = function(delay, callback)
    Check(delay == 0 and queued == nil, "new timer or uncoalesced scheduling")
    calls.timers = calls.timers + 1
    queued = callback
end }
local function Run()
    local fn = queued
    queued = nil
    if fn then fn() end
end
local S = { Public = Public, USABLE = { USABLE = 1, OUT_OF_RANGE = 2, UNUSABLE = 3, NO_POWER = 4 },
    USABLE_TINT = { [1] = { 1, 1, 1 }, [3] = { .4, .4, .4 }, [4] = { .4, .4, 1 } },
    NewUnitRunner = function()
        -- Error/retry behavior is exercised by the full boot contract with
        -- the real module Runtime; the budget counts Effects/Flush/Const.
        return function(_, _, _, fn, a, b) fn(a, b) end, function() return false end, noop
    end }
local C = { M = { active = true }, EMPTY = {}, wipe = wipe, plans = {}, views = {}, bars = {}, state = {},
    Const = { KIND = { COOLDOWN = 1 }, FAMILY = { AURA = 2 }, GLOW = {} },
    Index = { bags = {}, usable = {} }, Layout = { dirty = {}, Request = noop },
    Time = { BeginQueries = noop, Refresh = function() return false end }, Icons = { Texture = noop },
    Preview = { Glows = noop }, Diagnostics = {} }
-- Execute the production choice provider, including strict true semantics.
local source = assert(io.open(root .. "/MSUF_Suite_CooldownManager/Const.lua", "rb"))
local constText = source:read("*a"):gsub("\r\n", "\n"); source:close()
local pick = assert(constText:match("function K%.Pick%(ov, view, field%).-\nend"))
assert(loadstring("local K = ...\n" .. pick, "@" .. root .. "/MSUF_Suite_CooldownManager/Const.lua"))(C.Const)
local P = { NS = { CDM = { SLOTS = {} } }, Suite = S, CDM = C }
assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Effects.lua"))("contract", P)
assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Flush.lua"))("contract", P)
local view = { usable = true, behaviorGen = 1 }
C.views.a, C.views.b = view, view
C.bars.a, C.bars.b = { hidden = false }, { hidden = false }
local function Texture()
    return { SetVertexColor = function(_, r, g, b)
        Check(Public(r) and Public(g) and Public(b), "secret reached color")
        calls.writes = calls.writes + 1
    end }
end
local function Entry(id, slot, src)
    local entry = { key = tostring(id) .. slot .. (src or "s"), spell = id, base = id, id = id,
        src = src or "s", slot = slot, ov = {}, family = 1, cooling = false }
    entry.icon = { tex = Texture(), entry = entry }
    return entry
end
local entries = {}
for i = 1, 6 do
    entries[#entries + 1] = Entry(i, "a")
    entries[#entries + 1] = Entry(i, "b")
end
C.Index.usable = entries
local capturedSpell, capturedItem
local originalUsable = C.Effects.Usable
local originalUsableShown, eligibilityCalls = C.Effects.UsableShown, 0
C.Effects.UsableShown = function(entry)
    eligibilityCalls = eligibilityCalls + 1
    return originalUsableShown(entry)
end
C.Effects.Usable = function(entry, cache, shownOnly)
    if cache then
        if entry.src == "i" then capturedItem = cache else capturedSpell = cache end
    end
    return originalUsable(entry, cache, shownOnly)
end
local function Empty(cache)
    return cache and next(cache.seen) == nil and next(cache.usable) == nil and next(cache.noPower) == nil
end
local function Pass(rebind, broadcast)
    if rebind then
        for i = 1, #entries do
            local entry = entries[i]
            entry.icon.fxEntry = nil
            C.Flush.Mark(entry, "full")
        end
    end
    if broadcast then C.Flush.dirty.usable = true; C.Schedule() end
    Run()
end
Pass(true, true)
if not measureOnly then Check(calls.spell == 6, "rebind/broadcast must read once per exact spell") end
Check(Empty(capturedSpell), "answers retained after pass")
answer, power = false, true
local before = calls.spell
Pass(false, true)
Check(calls.spell == before + 6 and entries[1].usableCode == 4
    and entries[1].resourcesAvailable == nil, "new pass did not read current state")
-- Same numeric ID in the item domain cannot reuse a spell answer.
local item = Entry(1, "a", "i")
entries[#entries + 1] = item
answer, power, itemAnswer, itemPower = true, false, false, true
local itemBefore = calls.item
Pass(true, false) -- no later broadcast may hide a cross-domain bind error
Check(entries[1].usableCode == 1 and item.usableCode == 4, "spell/item answers collided")
if not measureOnly then Check(calls.item == itemBefore + 1, "item rebind repeated its own query") end
Check(Empty(capturedItem), "item answers retained after pass")
entries[#entries] = nil
-- Secret results remain uninterpreted and are discarded before returning.
answer, power = secret, secret
Pass(true, true)
Check(entries[1].usableCode == 1 and entries[1].resourcesAvailable == nil
    and Empty(capturedSpell), "secret result was interpreted or retained")
-- No broadcast: full rebinds still share, then discard their answers.
answer, power = false, false
before = calls.spell
Pass(true, false)
if not measureOnly then Check(calls.spell == before + 6, "rebind-only scope did not share") end
Check(Empty(capturedSpell), "rebind-only scope retained answers")
-- Direct callers, including show/target/range catch-up, never inherit it.
answer = true
before = calls.spell
originalUsable(entries[1]); originalUsable(entries[1])
Check(calls.spell == before + 2 and entries[1].usableCode == 1, "direct reader inherited batch state")
-- Native queries distinguish the actual selected spell, not base/override.
entries[2].spell = 77
before = calls.spell
Pass(true, true)
if not measureOnly then Check(calls.spell == before + 7, "override was merged with base") end
entries[2].spell = 1
entries[2].spellCategory, entries[2].catSpell = 4, 88
before = calls.spell
Pass(true, true)
if not measureOnly then Check(calls.spell == before + 7, "category used the wrong query key") end
entries[2].spellCategory, entries[2].catSpell = nil, nil
-- Secret identities never become table keys in the reusable query maps.
local secretEntry = Entry(100, "a")
secretEntry.spell = secret
local cache = { seen = {}, usable = {}, noPower = {} }
before = calls.spell
originalUsable(secretEntry, cache); originalUsable(secretEntry, cache)
Check(calls.spell == before + 2 and Empty(cache), "secret identity was cached")
do
    local queries = { spells = cache, items = { seen = {}, usable = {}, noPower = {} } }
    C.Effects.GateUsable(secretEntry, queries)
    C.Effects.GateUsable(secretEntry, queries)
    Check(calls.spell == before + 4 and Empty(cache), "gate cached a secret identity")
    secretEntry.spell = nil
    C.Effects.GateUsable(secretEntry, queries)
    originalUsable(secretEntry, cache)
    Check(calls.spell == before + 4 and Empty(cache), "missing identity caused a query")
    secretEntry.spell = 101
    C.Effects.GateUsable(secretEntry, queries)
    originalUsable(secretEntry, cache)
    Check(calls.spell == before + 5 and cache.seen[101], "gate and tint did not share the public answer")
end
-- Preserve tint and resource semantics for all combinations of answers.
local values = { true, false, secret }
local e = entries[1]
for _, tint in ipairs({ false, true }) do
    for _, resources in ipairs({ false, true }) do
        for _, usable in ipairs(values) do
            for _, noPower in ipairs(values) do
                view.usable, view.readyResources = tint, resources
                answer, power = usable, noPower
                local code = 1
                if (tint or resources) and tint and usable == false then
                    code = noPower ~= secret and noPower and 4 or 3
                end
                local available = (tint or resources) and noPower == false or nil
                Pass(true, true)
                Check(e.usableCode == code and e.resourcesAvailable == available,
                    "tint/resource matrix changed")
                Check(Empty(capturedSpell), "matrix retained answers")
            end
        end
    end
end
view.usable, view.readyResources = true, false
answer, power = true, false
e.outOfRange = true
before = calls.spell
originalUsable(e)
Check(calls.spell == before, "out-of-range consumer queried usability")
view.readyResources = true
originalUsable(e)
Check(calls.spell == before + 1 and e.resourcesAvailable == true, "range suppressed resource consumer")
e.outOfRange, view.readyResources = nil, false

-- An absent, hidden or unrendered icon cannot consume an ordinary broadcast.
-- The visibility check must still live on the sweep after fusing the call.
do
    local all, unrendered = entries, Entry(101, "a")
    local hiddenBar, hiddenEntry, missingBar = Entry(102, "b"), Entry(103, "a"), Entry(104, "c")
    unrendered.icon, hiddenEntry.hidden, C.bars.b.hidden = nil, true, true
    entries = { e, unrendered, hiddenBar, hiddenEntry, missingBar }
    C.Index.usable = entries
    local reads, probes = calls.spell, eligibilityCalls
    Pass(false, true)
    Check(calls.spell == reads + 1 and hiddenEntry.usablePending == true,
        "broadcast must query only its visible rendered consumer")
    if not measureOnly then Check(eligibilityCalls == probes, "broadcast called the event eligibility probe per entry") end
    C.bars.b.hidden, entries, C.Index.usable = false, all, all
end

-- "Show only when usable": a revealed icon paints from the answer that showed
-- it, and an item never paints from the spell of the same ID.
do
    local all, spell, both = entries, Entry(105, "a"), Entry(105, "a", "i")
    entries = { spell, both }
    C.Index.usable, C.Index.gated = entries, entries
    for i = 1, 2 do entries[i].ov, entries[i].icon.gate = { usableOnly = true }, true end
    C.Flush.Gated(true)
    answer, power, itemAnswer, itemPower = false, false, false, true
    Pass(false, true)
    Check(spell.hidden and both.hidden and spell.icon.tint == 3 and both.icon.tint == 4, "unusable icons did not hide")
    answer, itemAnswer, itemPower = true, true, false
    local spells, items = calls.spell, calls.item
    Pass(false, true)
    Check(not spell.hidden and not both.hidden and spell.icon.tint == 1 and both.icon.tint == 1, "revealed icons kept the unusable tint")
    if not measureOnly then Check(calls.spell == spells + 1 and calls.item == items + 1, "a reveal repeated its query") end
    C.Flush.Gated(false)
    itemAnswer, itemPower, entries, C.Index.usable, C.Index.gated = false, true, all, all, nil
end

-- The same no-power answer drives both resource and tint state.
answer, power = false, true
originalUsable(e)
local secretBefore, idsBefore = calls.secret, idChecks
originalUsable(e)
if not measureOnly then
    Check(idChecks == idsBefore + 1, "an uncached ID needs a guard before its first test")
    Check(calls.secret - secretBefore - (idChecks - idsBefore) == 2, "one answer repeated its no-power guard")
end
Check(e.usableCode == 4 and e.resourcesAvailable == nil, "no-power tint lost its resource state")

-- The shared object contains raw native answers, never one bar's derived
-- tint or resource policy. Ordered broadcast visits both possible readers.
do
    local all, first, second = entries, entries[1], entries[2]
    local other = { usable = false, readyResources = true, behaviorGen = 7 }
    C.views.b = other
    for _, reversed in ipairs({ false, true }) do
        entries = reversed and { second, first } or { first, second }
        C.Index.usable = entries
        answer, power = false, true
        local reads = calls.spell
        Pass(true, true)
        Check(first.usableCode == 4 and second.usableCode == 1
            and second.resourcesAvailable == nil, "shared query merged different bar policies")
        if not measureOnly then Check(calls.spell == reads + 1, "mixed bars repeated a query") end
        answer, power = true, false
        reads = calls.spell
        Pass(false, true)
        Check(calls.spell == reads + 1 and second.resourcesAvailable == true,
            "resource consumer did not interpret shared answer independently")
        first.outOfRange = true
        reads = calls.spell
        Pass(false, true)
        Check(calls.spell == reads + 1 and second.resourcesAvailable == true,
            "range-hidden first reader suppressed the next bar's query")
        first.outOfRange = nil
    end
    entries, C.Index.usable, C.views.b = all, all, view
end

-- The time reader is isolated in this fixture, but the measured entries
-- get their actual cooldown rules from the cold routing index.
local routingIndex
do
    local mockIndex = C.Index
    C.Const.FAMILY.COOLDOWN = 1
    C.Const.Choice, C.Const.BarStacks = noop, noop
    C.Ranks = { on = false }
    P.NS.CDM.SLOTS = { { key = "a" }, { key = "b" } }
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Index.lua"))("contract", P)
    routingIndex, C.Index = C.Index, mockIndex
end
local function PrepareMeasuredEntries()
    local plans = C.plans
    C.plans = { a = { kind = 1, entries = {} }, b = { kind = 1, entries = {} } }
    for _, entry in ipairs(entries) do
        entry.linked = {}
        local list = C.plans[entry.slot].entries
        list[#list + 1] = entry
    end
    routingIndex.Rebuild()
    C.Index = routingIndex
    C.plans = plans
end

-- A saved resource condition without a ready effect or a tint has no
-- consumer. Re-enable, per-spell override and actual resource mode must
-- repopulate the same arrays without depending on another login.
do
    local old, dormant, active = entries, Entry(61, "a"), Entry(62, "b")
    entries = { dormant, active }
    C.views.a = { readyResources = true, usable = false }
    PrepareMeasuredEntries()
    if not measureOnly then
        Check(#C.Index.usable == 1 and C.Index.usable[1] == active, "dormant resource condition subscribed")
        local count = calls.spell
        Pass(false, true)
        Check(calls.spell == count + 1, "inactive resource condition received an event")
    end
    dormant.spell, dormant.spellCategory, dormant.catSpell = nil, 4, 610
    C.views.a.usable = true
    PrepareMeasuredEntries()
    Check(#C.Index.usable == 2, "visible category lost the dynamic spell tint")
    dormant.spell, dormant.spellCategory, dormant.catSpell = 61, nil, nil
    C.views.a.usable = false
    active.ov = { usableOnly = true }
    C.routedChoices = true
    PrepareMeasuredEntries()
    Check(#C.Index.gated == 1 and C.Index.usableInterval == .1, "dormant condition slowed an active visibility gate")
    C.routedChoices, active.ov = nil, {}
    dormant.ov = { fullChargeGlow = true }
    PrepareMeasuredEntries()
    Check(#C.Index.usable == 2 and #C.Index.fastUsable == 1, "full charge lost its resource check")
    dormant.ov = { readyGlow = true, readyResources = false }
    PrepareMeasuredEntries()
    Check(#C.Index.usable == 1, "explicit false lost")
    C_Spell.GetSpellPowerCost = function() return { { cost = 1 } } end
    dormant.ov = {}
    PrepareMeasuredEntries()
    Check(dormant.resourceMode and #C.Index.fastUsable == 1, "automatic resource feedback omitted")
    dormant.resourcesAvailable = true
    local broken = setmetatable({}, { __index = function() error("interrupted native query") end })
    Check(not pcall(originalUsable, dormant, { seen = broken }) and dormant.resourcesAvailable == nil,
        "an interrupted lookup left the previous ready state active")
    C_Spell.GetSpellPowerCost = function() end
    entries, C.views.a = old, view
end

-- Separate resource and tint broadcasts use disjoint lists. A dynamic
-- source on one must not force plain spells on the other through the maps.
if not measureOnly then
    local old = entries
    local fast, other = Entry(10, "a"), Entry(11, "a")
    fast.ov.readyResources, other.ov.readyResources = true, true
    local tint, item = Entry(12, "b"), Entry(12, "b", "i")
    entries = { fast, other, tint, item }
    local function Sweep(list, spells, items, shared)
        local sr, ir = calls.spell, calls.item
        capturedSpell, capturedItem = nil, nil
        C.Flush.dirty.usable = list
        C.Schedule()
        Run()
        Check(calls.spell - sr == spells and calls.item - ir == items, "mixed sweep lost a distinct query")
        Check((capturedSpell ~= nil) == shared, "wrong query scope for this usability list")
        Check(not capturedSpell or Empty(capturedSpell), "spell answers escaped their sweep")
        Check(not capturedItem or Empty(capturedItem), "item answers escaped their sweep")
    end
    PrepareMeasuredEntries()
    local index = C.Index
    Check(index.mixedUsable and #index.fastUsable == 2 and #index.tintUsable == 2, "wrong mixed fixture")
    Sweep(index.fastUsable, 2, 0, false)
    Sweep(index.tintUsable, 1, 1, true)
    Sweep(true, 3, 1, true)

    -- An override sharing an ID invalidates a previously direct partial list.
    other.spell = fast.spell
    index.AddSpell(other, other.spell)
    Sweep(index.fastUsable, 1, 0, true)
    other.spell = other.base
    PrepareMeasuredEntries()
    Sweep(index.fastUsable, 2, 0, false)
    -- Same-pass virtual buttons and rebinds still share the actual answers.
    C.ActionUsableGlows = { Virtual = function(q)
        Check(q.seen[10] and q.seen[11], "virtual buttons missed the mixed sweep")
    end }
    C.Flush.dirty.virtual = true
    Sweep(index.fastUsable, 2, 0, true)
    fast.icon.fxEntry = nil
    C.Flush.Mark(fast, "full")
    Sweep(index.fastUsable, 2, 0, true)

    -- Reverse the roles. The tint pass skips the visibility gates.
    entries = { fast, other, tint }
    fast.ov.usableOnly, C.routedChoices = true, true
    PrepareMeasuredEntries()
    C.Flush.Gated(true)
    Sweep(index.tintUsable, 1, 0, false)
    Sweep(index.fastUsable, 2, 0, true)
    Sweep(true, 3, 0, true)
    C.Flush.Gated(false)
    C.routedChoices, fast.ov.usableOnly = nil, nil
    PrepareMeasuredEntries()
    Sweep(true, 3, 0, false)
    entries = old
end

-- Product-only VM count; stubs have their native calls counted separately.
-- 200 passes, 12 icons of six exact spells in two bars. Cold rebind/broadcast,
-- ordinary broadcast and warm full refresh are budgeted separately.
local function Measure(label, rebind, broadcast, invalidate)
    PrepareMeasuredEntries()
    local function Batch()
        for _ = 1, 200 do
            if rebind and not invalidate then
                local reason = label == "non-full" and "charges" or "full"
                for i = 1, #entries do C.Flush.Mark(entries[i], reason) end
                if broadcast then C.Flush.dirty.usable = true end
                Run()
            else Pass(rebind, broadcast) end
        end
    end
    Batch()
    local vm = 0
    local function Tick()
        local info = debug.getinfo(2, "S")
        if info and info.source:find("/MSUF_Suite_CooldownManager/", 1, true) then vm = vm + 1 end
    end
    local spells, items, timers = calls.spell, calls.item, calls.timers
    local secretsBefore, overlays, writes = calls.secret, calls.overlay, calls.writes
    debug.sethook(Tick, "", 1)
    Batch()
    debug.sethook()
    local reads, itemReads, timerCalls = calls.spell - spells, calls.item - items, calls.timers - timers
    local secretCalls, overlayCalls, paintCalls = calls.secret - secretsBefore, calls.overlay - overlays, calls.writes - writes
    local function Allocation()
        collectgarbage("collect"); collectgarbage("stop")
        -- Lua 5.1 can shrink its call stack during a full collection. Rewarm
        -- that stack before measuring repeated work, with GC still stopped.
        Batch()
        local start = collectgarbage("count")
        Batch()
        local used = collectgarbage("count") - start
        collectgarbage("restart")
        return used
    end
    local allocation = math.min(Allocation(), Allocation())
    print(string.format("usable scope %s: vm=%d spell=%d item=%d timers=%d secret=%d overlay=%d paints=%d allocationKiB=%.6f",
        label, vm, reads, itemReads, timerCalls, secretCalls, overlayCalls, paintCalls, allocation))
    Check(itemReads == 0 and timerCalls == 200, "new native query domain or timer")
    Check(allocation <= .01, "batch allocated after warm-up")
    if not measureOnly then
        local traceShape = label == "eight-distinct"
        Check(reads == (traceShape and 1600 or broadcast and 1200 or 0), "native query budget exceeded")
        -- Indexed broadcasts read the ready-resource rule directly. The
        -- eight-spell case reuses the query map on a miss.
        local budget = label == "rebind+broadcast" and 999000
            or label == "broadcast" and 273000
            or traceShape and 201000
            or label == "non-full" and 122400 or 489600
        Check(vm <= budget, "VM work budget exceeded")
        -- Exact query identities need one extra secret guard per rebind.
        -- This replaces 2400 expensive usability queries with 2400 secret
        -- checks in the cold batch; total native count alone is insufficient.
        Check(secretCalls == (label == "rebind+broadcast" and 16800 or label == "broadcast" and 7200 or traceShape and 4800 or 0),
            "secret-check budget changed")
        Check(overlayCalls == (invalidate and 2400 or 0) and paintCalls == 0,
            "extra native overlay queries or widget writes")
    end
end
Measure("rebind+broadcast", true, true, true)
Measure("broadcast", false, true)
Measure("warm-full", true, false, false)
Measure("non-full", true, false, false)
entries = {}
for id = 1, 8 do entries[id] = Entry(id, "a") end
C.Index.usable = entries
Measure("eight-distinct", false, true)
if not measureOnly then
    Check(C.Index.usable.directCount == 8, "unique spells unnecessarily populate query maps")
    entries[2].spell = entries[1].spell
    C.Index.AddSpell(entries[2], entries[2].spell)
    local count = calls.spell
    Pass(false, true)
    Check(calls.spell == count + 7, "combat override repeated a common query")
    entries[2].spell = entries[2].base
    PrepareMeasuredEntries()
    Check(C.Index.usable.directCount == 8, "unique routing not restored")
    C.Flush.dirty.virtual = true
    C.ActionUsableGlows = { Virtual = function(queries)
        Check(queries.seen[1] and queries.seen[8], "virtual glow did not share the broadcast")
    end }
    Pass(false, true)
    count = calls.spell
    Pass(true, true)
    Check(calls.spell == count + 8, "unique spell rebind repeated broadcast queries")
    entries = { Entry(72, "a"), Entry(72, "a"), Entry(73, "b") }
    C_Spell.GetSpellPowerCost = function(id) if id == 73 then error("interrupted index") end end
    Check(not pcall(PrepareMeasuredEntries), "fixture did not interrupt the rebuild")
    count = calls.spell
    Pass(false, true)
    Check(calls.spell == count + 1, "incomplete index used old uniqueness proof")
end
-- A capped icon can still own automatic resource feedback, gate visibility or
-- drive an action glow. Exercise the native scrubber and the older fallback.
if not measureOnly then
    local host = os.getenv("MSUF_SUITE_TEST_HOST") or root .. "/../MidnightSimpleUnitFrames-8.0"
    local strict = dofile(host .. "/tools/tests/classpower_secrets.lua")
    local path = root .. "/MSUF_Suite_CooldownManager/Effects.lua"
    local protected, sanitized = strict.New("boolean"), 0
    secrets[protected] = true
    local function Scrub(value, low)
        sanitized = sanitized + 1
        if secrets[value] then value = nil end
        if secrets[low] then low = nil end
        return value, low
    end
    C.Time.Resources = function(entry, low, notify)
        Check(not secrets[low] and notify, "unsafe or silent resource transition")
        entry.resourceLow = low
    end
    C_Spell.GetSpellPowerCost = function(id) if id == 91 then return { { cost = 1 } } end end
    for _, native in ipairs({ false, true }) do
        scrubsecretvalues = native and Scrub or nil
        assert(loadfile(path))("contract", P)
        local entry = Entry(91, "a")
        entries, entry.icon.layShown = { entry }, false
        PrepareMeasuredEntries()
        Check(entry.resourceMode, "fixture did not bind a resource spell")
        local before, reads = sanitized, calls.spell
        local stop = strict.Watch(path, { strict = true })
        for _, pair in ipairs({ { false, true, 4 }, { protected, protected, 1 },
            { false, protected, 3 }, { protected, false, 1 }, { true, false, 1 } }) do
            answer, power = pair[1], pair[2]
            Pass(false, true)
            Check(entry.usableCode == pair[3] and entry.resourcesAvailable == (power == false or nil)
                and not secrets[entry.resourceLow] and not entry.usablePending, "capped resource state drifted")
        end
        local violations = stop()
        Check(#violations == 0, table.concat(violations, "\n"))
        Check(calls.spell == reads + 5 and sanitized == before + (native and 5 or 0), "unexpected scrub or resource query count")
        entry.spell, entry.base = 92, 92
        PrepareMeasuredEntries()
        Check(not entry.resourceMode, "rebind kept the old resource consumer")
        reads = calls.spell
        Pass(false, true)
        Check(calls.spell == reads and entry.usablePending, "capped tint ran after rebind")
        C.state.preview = true
        Pass(false, true)
        C.state.preview = nil
        Check(calls.spell == reads + 1 and not entry.usablePending, "preview did not catch up")
        for _, key in ipairs({ "usableOnly", "actionUsableGlow" }) do
            entry.ov = { [key] = true }
            PrepareMeasuredEntries()
            reads = calls.spell
            Pass(false, true)
            Check(calls.spell == reads + 1, "capped icon lost " .. key)
        end
    end
end
print("CDM usable scope: " .. checks .. " checks passed")
