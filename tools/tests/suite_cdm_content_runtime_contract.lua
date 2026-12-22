local root = assert(arg[1], "repository root required")
-- Cooldown manager content (package cdm11-D), runtime half, on the runtime
-- contract's harness (the module is active, its bars live):
--  * The haste buff entry: one aura entry that looks for every Bloodlust
--    source in one group of one container (EntryFill.FillGroup), keeps the
--    plain a<spellID> entry of the same spell unchanged, drops out on a
--    client that knows none of the sources, and survives the foreign
--    specialization editor.
--  * The spell groups of the picker (Presets.CATEGORY_*, S.CooldownManagerGroupKeys):
--    well-formed data for every class and specialization, only known spells,
--    Blizzard's entry key where the catalog tracks the spell, plain spell
--    keys for shared groups, each key once.
--  * The ready pulse (ReadyPulse.lua): off costs nothing (no frame), on
--    builds one pooled frame lazily, honors "only in combat", queues at most
--    three behind the one on screen, writes size, place and hold time only
--    when they change, has no OnUpdate, pulses for a hidden bar and lets go
--    with the module.
--   lua suite_cdm_content_runtime_contract.lua <suiteRoot>
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
local CDM, KEYS = Suite.CDM, Suite.CDM.KEYS
local config = S.Config(ID)
module.config = config
module.context = S.NewContext(ID)
module.active = true
module:Enable()
Run()
do (function()
local spec = C.state.specID
local checks, failures = 0, {}
local function Check(value, message)
    checks = checks + 1
    if not value then failures[#failures + 1] = message end
end

------------------------------------------------------------------ the haste buff entry
local KEY = CDM.HASTE_KEY
local group = CDM.AURA_GROUPS[CDM.EntryID(KEY)]
Check(group and CDM.ValidEntryKey(KEY) and KEY == "a" .. CDM.EntryID(KEY), "the haste key is a valid aura key")
Check(CDM.EntryID(KEY) > 1000000000, "its number is not a spell ID")
local seen, set = {}, {}
for i = 1, #group.ids do
    local id = group.ids[i]
    Check(type(id) == "number" and id > 0 and id == math.floor(id) and not seen[id], "source IDs are positive integers, once each")
    seen[id] = true
end
for _, id in ipairs({ 2825, 32182, 80353, 90355, 264667, 309658, 390386 }) do
    Check(seen[id], "the haste buff lacks source " .. id)
end
Check(seen[group.spell], "the group's icon spell is one of its sources")
for _, lockout in ipairs({ 57723, 57724, 80354, 95809, 160455, 264689, 390435 }) do
    Check(not seen[lockout], "the Sated lockout " .. lockout .. " is no haste source")
end

-- The client knows some sources: fake names and icons for them.
local nameOf, textureOf = C_Spell.GetSpellName, C_Spell.GetSpellTexture
local fake = {}
C_Spell.GetSpellName = function(id) return fake[id] and ("Source " .. id) or nameOf(id) end
C_Spell.GetSpellTexture = function(id)
    if fake[id] then return 7000 + id, 7000 + id end
    return textureOf(id)
end
local function Know(...)
    for id in pairs(fake) do fake[id] = nil end
    for i = 1, select("#", ...) do fake[(select(i, ...))] = true end
end
local out = {}
Know(2825, 32182, 80353, 390386)
Check(C.Resolve.Describe(KEY, out) == out, "the haste entry resolves")
Check(out.src == "a" and out.family == 2 and out.unit == "player" and out.auraHelpful and out.hasAura and out.selfAura,
    "it is a helpful player aura entry")
Check(out.id == CDM.EntryID(KEY) and out.spell == 2825 and out.base == 2825, "its spell is the group's, its id the key's")
Check(out.name == "Bloodlust (any source)" and out.texture == 9825, "one name for the group, the icon of the first known source")
local count = 0
for id in pairs(out.auraIDs) do
    count = count + 1
    Check(seen[id], "a foreign aura ID in the set: " .. id)
end
Check(count == #group.ids, "every source is looked for, known to this client or not (" .. count .. ")")
-- The same table filled with the plain aura entry of Bloodlust alone.
local plain = C.Resolve.Describe("a2825", out)
Check(plain == out and out.name == "Source 2825" and out.spell == 2825, "a plain a2825 entry is unchanged")
local plainCount = 0
for _ in pairs(out.auraIDs) do plainCount = plainCount + 1 end
Check(plainCount == 1 and out.auraIDs[2825], "a plain aura entry looks for its own spell only, and the reused set was wiped")
-- A source other than Bloodlust gives the icon when the first is unknown.
Know(80353)
Check(C.Resolve.Describe(KEY, {}).texture == 7000 + 80353, "the first known source gives the icon")
-- A client that knows none of the sources (WoW Forever) has no such entry.
Know()
Check(C.Resolve.Describe(KEY, {}) == nil, "no source known: no entry")

-- On a bar: one entry, one group of the player's container with every source.
Know(2825, 32182, 80353, 390386)
local lists = config.listsData
config.listsData = assert(Codec.EncodeLists({ v = 1, specs = { [spec] = { buf = { KEY } } } }))
module:Refresh()
Run()
local live = C.entries[KEY]
Check(live and live.slot == "buf" and live.src == "a" and live.name == "Bloodlust (any source)", "the entry sits on its bar")
local rows = S.CooldownManagerBarEntries("buf")
local found = 0
for _, row in ipairs(rows) do
    if row.key == KEY then
        found = found + 1
        Check(row.family == 2 and row.hasAura and row.known and row.name == "Bloodlust (any source)", "the page's row of the entry")
    end
end
Check(found == 1, "the entry is listed once")
local frame = C.bars.buf.frame
local host = C.bars.buf.auraHost or frame
local player
for i = 1, #all do
    local w = all[i]
    if w.kind == "AuraContainer" and (w.parent == host or w.parent == frame) and w.shown and w.enabled and w.unit == "player" then
        player = w
    end
end
Check(player, "the bar has its player container")
local holders = 0
for _, g in pairs(player.groups or {}) do
    if g.on and g.ids and g.ids[2825] then
        holders = holders + 1
        local n = 0
        for _ in pairs(g.ids) do n = n + 1 end
        for _, id in ipairs(group.ids) do Check(g.ids[id], "the group looks for source " .. id) end
        Check(n == #group.ids, "the group looks for the sources and nothing else (" .. n .. ")")
    end
end
Check(holders == 1, "exactly one group carries the haste sources, so one icon shows (" .. holders .. ")")

-- The foreign specialization editor draws the entry by its own name.
config.listsData = assert(Codec.EncodeLists({ v = 1, specs = { [266] = { bar = { KEY } } }, replace = { [266] = { bar = true } } }))
module:Refresh()
Run()
local context = S.CooldownManagerEditorContext(266, 9)
local row = context.bars.bar[1]
Check(row and row.key == KEY and row.family == 2 and not row.unavailable and row.name == "Bloodlust (any source)",
    "the editor describes the haste entry")
Check(row.texture == 9825 or row.texture == 7000 + 2825, "the editor shows a source's icon (" .. tostring(row.texture) .. ")")
Know()
config.listsData = lists
C_Spell.GetSpellName, C_Spell.GetSpellTexture = nameOf, textureOf

------------------------------------------------------------------ spell groups: data
local Presets = C.Presets
local CLASSES = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13 }
local SPECS = { 62, 63, 64, 65, 66, 70, 71, 72, 73, 102, 103, 104, 105, 250, 251, 252, 253, 254, 255, 256, 257, 258, 259, 260,
    261, 262, 263, 264, 265, 266, 267, 268, 269, 270, 577, 581, 1467, 1468, 1473, 1480 }
local isClass, isSpec = {}, {}
for _, id in ipairs(CLASSES) do isClass[id] = true end
for _, id in ipairs(SPECS) do isSpec[id] = true end
local function WellFormed(label, list)
    Check(type(list) == "table" and #list > 0, label .. " is a non-empty list")
    local ids = {}
    for i = 1, #list do
        local id = list[i]
        Check(type(id) == "number" and id > 0 and id == math.floor(id) and id < 2147483648, label .. " holds a spell ID")
        Check(not ids[id], label .. " lists " .. id .. " twice")
        ids[id] = true
    end
end
Check(#Presets.CATEGORY_ORDER == 6, "six groups")
local groupNames = {}
for _, name in ipairs(Presets.CATEGORY_ORDER) do
    Check(not groupNames[name], "group " .. name .. " once")
    groupNames[name] = true
    local byClass, bySpec = Presets.CATEGORY_CLASS[name], Presets.CATEGORY_SPEC[name]
    Check(byClass or bySpec, "group " .. name .. " has data")
    for classID, list in pairs(byClass or {}) do
        Check(isClass[classID], name .. " names the unknown class " .. tostring(classID))
        WellFormed(name .. " of class " .. classID, list)
    end
    for specID, list in pairs(bySpec or {}) do
        Check(isSpec[specID], name .. " names the unknown specialization " .. tostring(specID))
        WellFormed(name .. " of specialization " .. specID, list)
    end
end
for _, classID in ipairs(CLASSES) do
    for _, name in ipairs({ "interrupts", "crowdcontrol", "movement" }) do
        Check(Presets.CATEGORY_CLASS[name][classID], "every class has " .. name .. " (class " .. classID .. ")")
    end
end
for _, specID in ipairs(SPECS) do
    Check(Presets.CATEGORY_SPEC.offensive[specID], "every specialization has offensive cooldowns (" .. specID .. ")")
end
Check(Presets.CATEGORY_CLASS.battlerez[6] and Presets.CATEGORY_CLASS.battlerez[9] and Presets.CATEGORY_CLASS.battlerez[11]
    and Presets.CATEGORY_CLASS.battlerez[2], "the four classes with a combat resurrection")
Check(Presets.CATEGORY_CLASS.interrupts[8][1] == 2139 and Presets.CATEGORY_CLASS.interrupts[1][1] == 6552,
    "interrupts lead with the class's main kick")
local a, b = Presets.Category("interrupts", 8, 63)
Check(a == Presets.CATEGORY_CLASS.interrupts[8] and b == C.EMPTY, "a class list answers with an empty specialization list")
a, b = Presets.Category("offensive", 8, 63)
Check(a == C.EMPTY and b == Presets.CATEGORY_SPEC.offensive[63], "offensive cooldowns answer per specialization")
a, b = Presets.Category("nothing", 8, 63)
Check(a == C.EMPTY and b == C.EMPTY, "an unknown group answers empty")

------------------------------------------------------------------ spell groups: the character's known spells
-- Mage (class 8). Known: Counterspell (a Blizzard entry here), Frost Nova,
-- Polymorph, Blink, and the offensive cooldown of the other specialization.
local isKnown = C_SpellBook.IsSpellKnownOrInSpellBook
local mine = { [2139] = true, [122] = true, [118] = true, [1953] = true, [190319] = true, [365350] = true }
C_SpellBook.IsSpellKnownOrInSpellBook = function(id) return mine[id] == true end
local records, order = C.Catalog.records, C.Catalog.order
records[9991] = { id = 9991, key = "b9991", spell = 2139, linked = C.EMPTY, family = 1, known = true }
order[#order + 1] = 9991
local texture = C_Spell.GetSpellTexture
C_Spell.GetSpellTexture = function(id) return 5000 + id end
local groups = S.CooldownManagerGroupKeys()
local function List(list) return table.concat(list, ",") end
Check(List(groups.interrupts) == "b9991" and groups.interrupts.icon == 5000 + 2139, "a tracked spell gives Blizzard's key and its icon")
Check(List(groups.crowdcontrol) == "s118,s122", "known spells in the group's order, unknown ones dropped (" .. List(groups.crowdcontrol) .. ")")
Check(List(groups.movement) == "s1953" and #groups.dispels == 0 and #groups.battlerez == 0, "no known spell: an empty group")
local offensive = spec == 62 and "s365350" or spec == 63 and "s190319" or ""
Check(List(groups.offensive) == offensive, "offensive cooldowns follow the specialization (" .. spec .. ": " .. List(groups.offensive) .. ")")
Check(List(S.CooldownManagerGroupKeys(true).interrupts) == "s2139", "shared groups take spell keys only")
-- An edited Warlock takes the spells of its own catalog, not the Mage's.
local target = { classID = 9, base = 266, knownSpells = { [30283] = true, [710] = false }, spellKey = { [19647] = "b71", [5484] = "b72" },
    records = { b71 = { known = true }, b72 = { known = false } } }
groups = S.CooldownManagerGroupKeys(false, 1, false, target)
Check(List(groups.interrupts) == "b71", "an edited class got another class's interrupts: " .. List(groups.interrupts))
Check(List(groups.crowdcontrol) == "s30283", "an edited class takes the spells it is known to have: " .. List(groups.crowdcontrol))
Check(List(S.CooldownManagerGroupKeys(true, 1, false, target).interrupts) == "s19647", "an edited class's shared bar takes spell keys only")
-- A spell listed twice, or once as a replaced base and once as its
-- replacement, counts once.
local dispels = Presets.CATEGORY_CLASS.dispels[8]
Presets.CATEGORY_CLASS.dispels[8] = { 475, 475, 30449 }
mine[475] = true
Check(List(S.CooldownManagerGroupKeys().dispels) == "s475", "a spell listed twice is one key")
Presets.CATEGORY_CLASS.dispels[8] = dispels
-- A sacrificed Felhunter exposes only the player Spell Lock in the picker.
local originalClass = UnitClass
UnitClass = function() return "Warlock", "WARLOCK", 9 end
mine = { [132409] = true }
Check(List(S.CooldownManagerGroupKeys().interrupts) == "s132409", "sacrifice missing from the interrupt group")
Check(List(S.CooldownManagerGroupKeys(true).interrupts) == "s132409", "sacrifice missing from shared interrupt groups")
records[9992] = { id = 9992, key = "b9992", spell = 132409, linked = C.EMPTY, family = 1, known = true }
order[#order + 1] = 9992
Check(List(S.CooldownManagerGroupKeys().interrupts) == "b9992", "sacrifice group ignored its native catalog entry")
records[9992], order[#order] = nil, nil
mine = { [19647] = true }
Check(List(S.CooldownManagerGroupKeys().interrupts) == "s19647", "pet Spell Lock lost or unknown sacrifice added")
-- Crowd control of one specialization, known on its own.
for classID, id in pairs({ [3] = 474421, [10] = 198898, [12] = 1234195 }) do
    UnitClass = function() return nil, nil, classID end
    mine = { [id] = true }
    Check(List(S.CooldownManagerGroupKeys().crowdcontrol) == "s" .. id, "the crowd control group misses spell " .. id)
end
-- As the replacement of the listed spell it stays one entry, Blizzard's own.
local baseOf, overrideOf = C_Spell.GetBaseSpell, C_SpellBook.FindSpellOverrideByID
C_Spell.GetBaseSpell = function(id) return id == 474421 and 19577 or id end
local asked = 0
C_SpellBook.FindSpellOverrideByID = function(id)
    asked = asked + 1
    return id == 19577 and 474421 or id
end
UnitClass = function() return "Hunter", "HUNTER", 3 end
mine = { [19577] = true, [474421] = true }
records[9992] = { id = 9992, key = "b9992", spell = 474421, linked = C.EMPTY, family = 1, known = true }
order[#order + 1] = 9992
Check(List(S.CooldownManagerGroupKeys().crowdcontrol) == "b9992", "a replaced spell is listed beside Blizzard's entry")
asked = 0
Check(List(S.CooldownManagerGroupKeys(true).crowdcontrol) == "s19577", "shared groups list a replaced spell once")
Check(asked == 0, "shared groups ask for replacements they never use")
records[9992], order[#order] = nil, nil
C_Spell.GetBaseSpell, C_SpellBook.FindSpellOverrideByID = baseOf, overrideOf
UnitClass = originalClass
-- A client that knows none of them (WoW Forever) adds nothing.
for id in pairs(mine) do mine[id] = nil end
groups = S.CooldownManagerGroupKeys()
for _, name in ipairs(Presets.CATEGORY_ORDER) do Check(#groups[name] == 0, name .. " adds nothing when nothing is known") end
records[9991], order[#order] = nil, nil
C_SpellBook.IsSpellKnownOrInSpellBook, C_Spell.GetSpellTexture = isKnown, texture

------------------------------------------------------------------ the ready pulse
local rules = S.catalog[ID].rules
Check(rules[KEYS.ess.readyPulse].default == false and rules[KEYS.c1.readyPulse].default == false, "the pulse is off by default")
Check(rules.pulseCombat.default == true and rules.pulseSize.default == 96 and rules.pulseHold.default == 0.5
    and rules.pulseY.default == 120, "the pulse's General settings and their defaults")
Check(KEYS.buf.readyPulse and KEYS.bar.readyPulse and not KEYS.buf.readyTrigger, "buff gains have effects without a charge selector")
-- The client's scale animation and its order, origin and hold.
local Widget = getmetatable(UIParent)
for _, name in ipairs({ "SetOrder", "SetScaleFrom", "SetScaleTo", "SetOrigin" }) do
    Widget[name] = Widget[name] or function(self, ...)
        self.calls[name] = (self.calls[name] or 0) + 1
    end
end
local setDuration = Widget.SetDuration
Widget.SetDuration = function(self, seconds)
    self.duration = seconds
    return setDuration(self, seconds)
end
local function Ready(texture, slot)
    C.Alerts.Ready({ slot = slot or "ess", family = 1, texture = texture, ov = C.EMPTY, key = "s" .. texture })
end
local function Combat(on)
    C.state.inCombat = on
end
-- The pulse frame is the one frame of UIParent with an animation group and a hold.
local function Pulse()
    local count, first = 0, nil
    for i = 1, #UIParent.children do
        local w = UIParent.children[i]
        if w.group and w.hold then
            count, first = count + 1, first or w
        end
    end
    return first, count
end
-- Off: nothing is made, however often a cooldown comes back.
Check(not C.views.ess.readyPulse and not C.views.c1.readyPulse, "no bar pulses by default")
Combat(true)
for i = 1, 50 do Ready(100 + i) end
Check(not Pulse(), "a bar without the pulse makes no frame")
-- The common ready edge must be no more expensive than before the effects
-- editor. Count the real event path, including resource and sound gating.
do
    local entry = assert(C.entries.b12)
    local mode, available = entry.resourceMode, entry.resourcesAvailable
    local function End()
        steady.info.isActive = false
        Fire("SPELL_UPDATE_COOLDOWN", 102)
    end
    local function Cost(fn)
        local n = 0
        collectgarbage("stop")
        debug.sethook(function() n = n + 1 end, "", 1)
        fn()
        debug.sethook()
        collectgarbage("restart")
        return n
    end
    steady = { info = { isActive = true, isOnGCD = false, isEnabled = true, startTime = now, duration = 12 },
        duration = NewDuration(false, now, 12) }
    local function FinishCost(resources, enough)
        entry.resourceMode, entry.resourcesAvailable = resources, enough
        steady.info.isActive = true
        Fire("SPELL_UPDATE_COOLDOWN", 102)
        now = now + 4
        assert(entry.cooling)
        local used = Cost(End)
        assert(not entry.cooling)
        return used
    end
    FinishCost(false, true)
    -- Counts from the pre-feature Lua 5.1 fixture. No percentage allowance.
    Check(FinishCost(false, true) <= 593, "off added work at cooldown completion")
    Check(FinishCost(true, false) <= 566, "off called the ready handler while resource-starved")
    Check(FinishCost(true, true) <= 595, "off added work at completion with enough energy")
    entry.resourceMode, entry.resourcesAvailable, steady = mode, available, nil
end
-- On, out of combat: "Pulse only in combat" holds it back, still no frame.
config[KEYS.ess.readyPulse] = true
config.pulseSize, config.pulseY, config.pulseHold = 80, 150, 1.5
module:Refresh()
Run()
Check(C.views.ess.readyPulse == true and C.state.pulseCombat == true and C.state.pulseSize == 80 and C.state.pulseY == 150
    and C.state.pulseHold == 1.5, "the bar's switch and the General settings reach the view and the state")
Combat(false)
Ready(201)
Check(not Pulse(), "out of combat nothing pulses while 'Pulse only in combat' is on")
-- A bar without the switch stays silent even in combat.
Combat(true)
Ready(202, "uti")
Check(not Pulse(), "another bar makes no pulse")
-- In combat: one pooled frame, made now.
Combat(true)
Ready(301)
local frame, made = Pulse()
Check(frame and made == 1, "the first pulse makes one frame")
Check(frame.shown and frame.group.playing and frame.icon.tex == 301, "it shows the spell's icon and plays")
Check(frame.w == 80 and frame.h == 80 and frame.point[1] == "CENTER" and frame.point[2] == UIParent and frame.point[5] == 150,
    "size and place come from the General settings, in the screen center")
Check(frame.hold.duration == 1.5 and frame.strata == "HIGH" and not frame.scripts.OnUpdate, "hold time, layer, no OnUpdate")
Check(frame.calls.EnableMouse >= 1, "the pulse takes no clicks")
NoOnUpdate()
-- Three wait behind it; a fourth drops the oldest.
for _, id in ipairs({ 302, 303, 304, 305, 306 }) do Ready(id) end
Check(frame.icon.tex == 301, "a pulse that arrives while one plays waits")
local sizeCalls, placeCalls = frame.calls.SetSize, frame.calls.SetPoint
local function Finish()
    frame.group.playing = false
    frame.group.scripts.OnFinished(frame.group)
end
local shownIcons = {}
for _ = 1, 3 do
    Finish()
    shownIcons[#shownIcons + 1] = frame.icon.tex
    Check(frame.shown and frame.group.playing, "the next pulse starts when the last one has faded")
end
Check(table.concat(shownIcons, ",") == "304,305,306", "at most three wait, the oldest dropped first (" .. table.concat(shownIcons, ",") .. ")")
Finish()
Check(not frame.shown and not frame.group.playing, "the queue ran dry: the frame hides")
Check(frame.calls.SetSize == sizeCalls and frame.calls.SetPoint == placeCalls and frame.hold.calls.SetDuration == 1,
    "size, place and hold time are written once while they stay the same")
Check(select(2, Pulse()) == 1, "pulses reuse the frame")
-- What still waits when the fight ends is dropped like a pulse that arrives after it, also for the next fight.
for _, id in ipairs({ 321, 322, 323 }) do Ready(id) end
Combat(false)
Check(frame.shown and frame.icon.tex == 321, "the pulse on screen at the combat end finishes")
Finish()
Check(not frame.shown and not frame.group.playing, "a waiting pulse started out of combat")
Combat(true)
Ready(324)
Check(frame.icon.tex == 324, "the first pulse of the next fight plays at once")
Finish()
Check(not frame.shown, "a pulse of the last fight waited for the next one")
-- A change of the settings applies to the next pulse, and only then.
config.pulseSize, config.pulseY, config.pulseHold = 120, 40, 0.25
module:Refresh()
Run()
Check(frame.w == 80 and frame.calls.SetSize == sizeCalls, "a settings change writes nothing by itself")
Combat(true)
Ready(307)
Check(frame.w == 120 and frame.h == 120 and frame.point[5] == 40 and frame.hold.duration == 0.25 and frame.icon.tex == 307,
    "the next pulse uses the new size, place and hold time")
-- A hidden bar still pulses, an entry without an icon pulses with the question mark.
config[KEYS.ess.vis] = CDM.VIS.HIDDEN
module:Refresh()
Run()
Finish()
Combat(true)
Ready(308)
Check(frame.shown and frame.icon.tex == 308, "a bar its conditions hide still pulses")
Finish()
Combat(true)
C.Alerts.Ready({ slot = "ess", family = 1, ov = C.EMPTY })
Check(frame.icon.tex == C.Const.QUESTION_ICON, "a spell without an icon pulses with the question mark")
-- Out of combat when the General switch allows it; aura entries never pulse.
Finish()
config.pulseCombat = false
module:Refresh()
Run()
Combat(false)
Ready(309)
Check(frame.shown and frame.icon.tex == 309, "'Pulse only in combat' off: pulses out of combat too")
Ready(325)
Finish()
Check(frame.shown and frame.icon.tex == 325, "'Pulse only in combat' off: the waiting pulse follows out of combat")
Finish()
C.Alerts.Ready({ slot = "ess", family = 2, texture = 310, ov = C.EMPTY })
Check(not frame.shown, "buffs do not pulse")
C.Alerts.Ready({ slot = "ess", family = 1, src = "t", id = 1, texture = 4444, ov = C.EMPTY, key = "t1" })
Check(not frame.shown, "a totem slot that empties does not pulse")
-- The module lets go: the pulse on screen and the queue disappear.
Combat(false)
Ready(311)
Ready(312)
C.Alerts.ReleaseAll()
Check(not frame.shown and not frame.group.playing, "releasing the module stops the pulse")
Ready(313)
Check(frame.shown and frame.icon.tex == 313 and select(2, Pulse()) == 1, "the queue was cleared with it")
Finish()
Check(not frame.shown, "nothing waited behind it")
-- Drive the live time layer too. Resource recovery is a sound/glow edge,
-- even on auto-detected spenders, but never a cooldown completion.
do
    local oldBling = Widget.SetDrawBling
    Widget.SetDrawBling = function(self, on) self.bling = on end
    config[KEYS.ess.bling] = true
    module:Refresh()
    Run()
    local normal, charged = C.entries.b12, C.entries.b11
    local time = C.Time
    local function ExpectPulse(expected, message)
        Check(frame.shown == expected, message)
        if frame.shown then Finish() end
        Check(not frame.shown, message .. " (duplicate in queue)")
        C.Pulse.Release()
    end
    normal.resourceMode = true
    for i = 1, 3 do
        time.Resources(normal, true, true)
        time.Resources(normal, false, true)
    end
    ExpectPulse(false, "energy cycles alone never pulse")
    cdState[102] = { start = now, length = 1.5, gcd = true }
    time.Refresh(normal, "cooldown")
    Check(not normal.icon.cd.bling, "a GCD cannot flash the main timer")
    now = now + 3
    cdState[102] = nil
    time.Refresh(normal, "cooldown")
    ExpectPulse(false, "a GCD never pulses")
    cdState[102] = { start = now, length = 8 }
    time.Refresh(normal, "cooldown")
    now = now + 8
    normal.resourcesAvailable = false
    cdState[102] = nil
    time.Refresh(normal, "cooldown")
    time.Done(normal.icon, normal.icon.cd)
    ExpectPulse(true, "the cooldown itself pulses once even without energy")
    time.Resources(normal, true, true)
    time.Resources(normal, false, true)
    ExpectPulse(false, "later energy recovery does not repeat the pulse")

    local icon = charged.icon
    Check(icon.chargeCd.bling and not icon.cd.bling and normal.icon.cd.bling,
        "only the recharge timer flashes for spells with charges")
    local charge = { maxCharges = 2, isActive = false, currentCharges = 2 }
    local reads = setmetatable({ charges = function() return charge end }, { __index = time.LiveReads })
    local function Update(count, running, empty)
        charge.currentCharges, charge.isActive = count, running
        cdState[101] = empty and { start = now, length = 10 } or nil
        time.Refresh(charged, "cooldown", nil, reads)
        time.Refresh(charged, "recharge", nil, reads)
    end
    Update(2, false)
    Update(1, true)
    Update(0, true, true)
    ExpectPulse(false, "binding and spending charges stay quiet")
    now = now + 10
    Update(1, true)
    ExpectPulse(true, "0 to 1 pulses before the second charge")
    now = now + 10
    Update(2, false)
    ExpectPulse(true, "1 to 2 pulses once, without the aggregate ready edge")
    Update(1, true)
    now = now + 10
    Update(2, false)
    ExpectPulse(true, "a single spent charge returns with the main cooldown clear")
    for mode = 2, 3 do
        C.views.ess.readyTrigger = mode
        Update(0, true, true)
        now = now + 10
        Update(1, true)
        ExpectPulse(mode == 2, "first available trigger " .. mode)
        now = now + 10
        Update(2, false)
        ExpectPulse(mode == 3, "fully charged trigger " .. mode)
    end
    C.views.ess.readyTrigger = 1
    charge.maxCharges = 10
    Update(5, true)
    Update(6, true)
    ExpectPulse(true, "a middle charge pulses without waiting for all ten")
    local oldRead = time.LiveReads.charges
    time.LiveReads.charges = reads.charges
    Update(SECRET_NUM, true)
    now = now + 10
    time.Done(icon, icon.chargeCd)
    time.Done(icon, icon.chargeCd)
    Update(SECRET_NUM, true)
    ExpectPulse(true, "the native timer signals a middle charge with a hidden count")
    now = now + 10
    charge.maxCharges = 3
    Update(SECRET_NUM, true, true)
    now = now + 10
    cdState[101], combat = nil, true
    time.Done(icon, icon.cd)
    now = now + .01
    time.Done(icon, icon.chargeCd)
    now = now + .19
    time.Done(icon, icon.chargeCd)
    ExpectPulse(true, "a delayed recharge callback must not repeat the first of three charges")
    now = now + 10
    time.Done(icon, icon.chargeCd)
    ExpectPulse(true, "the later middle charge still pulses")
    charge.maxCharges, charge.cooldownStartTime = 4, SECRET_NUM
    Update(SECRET_NUM, true)
    now = now + 10
    time.Done(icon, icon.chargeCd)
    ExpectPulse(true, "a hidden intermediate charge pulses")
    now = now + .04
    time.Done(icon, icon.chargeCd)
    ExpectPulse(true, "two fast intermediate gains do not share the first-charge grace period")
    Update(SECRET_NUM, true, true)
    now = now + 10
    charge.cooldownStartTime, cdState[101] = now, nil
    time.Done(icon, icon.cd)
    now = now + 1
    time.Done(icon, icon.chargeCd)
    ExpectPulse(true, "the same public recharge start identifies even a late duplicate")
    charge.cooldownStartTime = now
    time.Done(icon, icon.chargeCd)
    ExpectPulse(true, "a new public recharge start identifies the next gain")
    charge.cooldownStartTime = nil
    combat = false
    time.LiveReads.charges = oldRead
    charge.maxCharges = 2
    Update(SECRET_NUM, true, true)
    now = now + 10
    chargeState[101].isActive, combat = true, true
    cdState[101] = nil
    time.Done(icon, icon.cd)
    time.Done(icon, icon.chargeCd)
    Update(SECRET_NUM, true)
    ExpectPulse(true, "two swipes finishing the same secret charge pulse only once")
    now = now + 10
    chargeState[101].isActive = false
    time.Done(icon, icon.chargeCd)
    Update(SECRET_NUM, false)
    ExpectPulse(true, "the public recharge end settles the last secret charge once")
    chargeState[101].isActive = true
    Update(SECRET_NUM, true, true)
    now = now + 10
    cdState[101] = { start = now, length = .01 }
    time.Done(icon, icon.chargeCd)
    Update(SECRET_NUM, true, true) -- the main timer still reports the old cooldown
    now = now + .01
    cdState[101] = nil
    time.Done(icon, icon.cd)
    Update(SECRET_NUM, true)
    ExpectPulse(true, "a recharge callback preceding the main cooldown end also pulses once")
    charged.spell = 104
    charge.maxCharges = 1
    cdState[104] = { start = now, length = 10 }
    time.Refresh(charged, "cooldown", nil, reads)
    Check(icon.cd.bling and not icon.chargeCd.bling, "a normal override restores the main flash")
    now = now + 10
    cdState[104] = nil
    time.Refresh(charged, "cooldown", nil, reads)
    ExpectPulse(true, "a normal override restores the main pulse")
    C.Alerts.Ready(normal)
    C.Alerts.Ready({ slot = "ess", family = 1, spell = normal.spell, texture = normal.texture, ov = C.EMPTY })
    ExpectPulse(true, "two copies of the same spell produce one screen pulse")
    charged.spell = 101
    combat, Widget.SetDrawBling = false, oldBling
end
do
    local old, spec = S.RegisterOwnedMover
    S.RegisterOwnedMover = function(_, element, value)
        if element == "readyPulse" then spec = value end
    end
    module:RegisterMovers()
    S.RegisterOwnedMover = old
    Check(spec and spec.isEnabled() and spec.xKey == "pulseX" and spec.yKey == "pulseY", "shared pulse mover")
    S.editMode = true
    C.Pulse.Edit()
    Check(spec.getFrame().shown and spec.place(120, -20), "drag a steady edit sample")
    S.editMode = false
    C.Pulse.Edit()
    Check(not spec.getFrame().shown, "leaving Edit Mode hides the sample")
    config.pulseName, config.pulseCount, config.pulseMotion = true, true, 3
    config[KEYS.ess.flashStyle] = 2
    module:Refresh()
    Run()
    local host = CreateFrame("Frame", nil, UIParent)
    Widget.SetBlendMode = Widget.SetBlendMode or function() end
    local example = { texture = 198, name = "Shadow Dance", count = 1, size = 51, target = host }
    S.CooldownManagerPreviewReady(host, "ess", example)
    Check(host.readyPulse.group.playing and host.readyPulse.quantity.text == 1 and host.readyPulse.motion == 3
        and host.readyPulse.spellName.text == "Shadow Dance" and not frame.shown, "one isolated preview")
    Check(host.readyFlash and host.readyFlash.group.playing, "bar flash in preview")
    local original = host.readyPulse
    for motion = 1, 3 do
        example.motion = motion
        S.CooldownManagerPreviewReady(host, "ess", example)
        Check(host.readyPulse == original and original.group.playing and original.motion == motion,
            "hover plays animation " .. motion .. " on the same preview frame")
        Check(not host.readyFlash.shown, "hovering over a screen animation must not replay the bar flash")
        Check(config.pulseMotion == 3 and C.state.pulseMotion == 3 and not frame.shown,
            "hover has no effect on saved or live animation")
    end
    example.motion = 1
    S.CooldownManagerPreviewReady(host, "ess", example)
    example.motion = nil
    S.CooldownManagerPreviewReady(host, "ess", example)
    Check(original.motion == 3, "the next regular test uses the saved animation")
    local flash, oldCooldown, bling = host.readyFlash, Widget.SetCooldown
    Widget.SetCooldown = function(self, start, duration)
        if start < now and start + duration > now then bling = self end
    end
    for _, style in ipairs({ 1, 3, 4, 2 }) do
        example.flashStyle = style
        S.CooldownManagerPreviewReady(host, "ess", example)
        Check(not original.shown and not frame.shown, "flash hover never starts a screen pulse")
        Check(config[KEYS.ess.flashStyle] == 2 and C.views.ess.flashStyle == 2, "flash hover keeps the live style")
        if style == 1 then
            Check(bling and bling == host.readyBling and bling.shown and not flash.shown, "hover plays native bling")
        else
            Check(not host.readyBling.shown and host.readyFlash == flash and flash.group.playing,
                "hover reuses the custom flash on the preview icon")
            Check(flash.art.shown == (style ~= 3), "only the border hides the flash texture")
        end
    end
    Widget.SetCooldown, example.flashStyle = oldCooldown, nil
    S.CooldownManagerPreviewReady(host, "ess")
    Check(not host.readyPulse.shown and not host.readyFlash.shown, "sample cancellation")
    Ready(314)
    Ready(315)
    config[KEYS.ess.readyPulse], config[KEYS.ess.bling] = false, false
    module:Refresh()
    Run()
    Check(not frame.shown and not spec.isEnabled() and not spec.getFrame(), "off stops the queue and mover")
    Check(not C.entries.b11.icon.watchCharges and not C.entries.b11.icon.customFlash, "off disarms charge tracking")
    local key = "aReadyTest"
    local gate = {}
    C.entries[key] = { key = key, family = CDM.FAMILY.AURA, slot = "buf", texture = 633 }
    config[KEYS.buf.on], config[KEYS.buf.readyPulse], config.muteSounds = true, true, true
    module:Refresh()
    Run()
    now = now + 5
    Check(C.Alerts.PlayAura(key, "gain", gate), "aura gain uses the existing sensor while sounds are muted")
    Run()
    Check(frame.shown and frame.icon.tex == 633, "buff gain pulses")
    Finish()
    C.Alerts.PlayAura(key, "loss", gate)
    C.Alerts.PlayAura(key, "gain", gate)
    Run()
    Check(not frame.shown, "rebinding an aura does not pulse")
    C.Alerts.PlayAura(key, "gain", gate)
    C.Alerts.Hush(gate)
    Run()
    Check(not frame.shown, "a visibility change does not pulse")
    config[KEYS.buf.readyPulse] = false
    module:Refresh()
    Run()
    Check(not C.Alerts.PlayAura(key, "gain", gate) and not C.state.hasPulse, "no visual listener while off")
    C.entries[key] = nil
end
Widget.SetDuration = setDuration
module.active = false; module:Disable(); module.context:Release(); Run(5)
if #failures > 0 then error("suite_cdm_content_runtime_contract failed:\n  " .. table.concat(failures, "\n  ")) end
print("suite_cdm_content_runtime_contract: " .. checks .. " checks passed")
end)() end
]=], "------------------------------------------------------------------ enable: capture")
