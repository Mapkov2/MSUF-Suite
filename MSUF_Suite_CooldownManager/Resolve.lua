local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Settings, spell lists and the Blizzard snapshot -> one plan per shown bar.
-- Built-ins use spec categories or Blizzard layouts; legacy lists append
-- and imports replace them. Custom lists skip incompatible families.
local type, pairs = type, pairs
local EMPTY = C.EMPTY
local wipe = C.wipe
local CDM = NS.CDM
-- Shared choices with this specialization's overrides, cached per data and spec.
local choiceData, choiceSpec, choiceMap
function C.Choices()
    local spec = C.state.specID
    if choiceData ~= C.spells or choiceSpec ~= spec then
        choiceData, choiceSpec = C.spells, spec
        choiceMap = CDM.EffectiveSpells(choiceData, spec)
    end
    return choiceMap or EMPTY
end
-- A build after a spec change refreshes the choices of entries that kept their place (Compare), as does one
-- that lands later than the flush new choices marked: they came while it staged (ResolveStages.lua).
local buildSpec, buildChoices, choicesLate, overrideScopeChanged
local SLOTS = CDM.SLOTS
local Catalog = C.Catalog
local Resolve = {}
C.Resolve = Resolve
local conditionKnown, conditionsPending, conditionSpec = {}, false, nil
local REQUIRE = { "requireSpell1", "requireSpell2", "requireSpell3" }
local EXCLUDE = { "excludeSpell1", "excludeSpell2", "excludeSpell3" }
-- Healthstones (Presets.CONSUMABLES): an item key and Blizzard's record of
-- its category name the same healthstone (Canon). Keys are built once.
local CONSUMABLES = C.Presets.CONSUMABLES
local consumableKeys, consumable, itemCategory = {}, {}, {}
for i = 1, #CONSUMABLES do
    local item, category = CONSUMABLES[i].item, CONSUMABLES[i].category
    local key = "i" .. item
    consumableKeys[i], itemCategory[key] = key, category
    consumable[key] = true
end
local KIND = CDM.KIND
local FAMILY, NO_OVERFLOW = C.Const.FAMILY, C.Const.OVERFLOW.OFF
local KIND_FAMILY = { [KIND.COOLDOWN] = FAMILY.COOLDOWN, [KIND.AURA_ICON] = FAMILY.AURA, [KIND.AURA_BAR] = FAMILY.AURA }
local PLACEHOLDER_TEXTURE, PLACEHOLDER_COUNT = C.Const.QUESTION_ICON, 3
local placeholderKeys = {}
for i = 1, #SLOTS do
    local slot, keys = SLOTS[i].key, {}
    for n = 1, PLACEHOLDER_COUNT do keys[n] = "p" .. slot .. "_" .. n end
    placeholderKeys[slot] = keys
end
-- One entry key's fields (EntryFill.lua loads first).
local EntryFill = C.EntryFill
local Parse, FamilyOf, Known, BaseSpell = EntryFill.Parse, EntryFill.FamilyOf, EntryFill.Known, EntryFill.BaseSpell
local OverrideOf, Charged, KeySpell = EntryFill.OverrideOf, EntryFill.Charged, EntryFill.KeySpell
local Fill, Clear, SetOverride, ChosenUnit = EntryFill.Fill, EntryFill.Clear, EntryFill.SetOverride, EntryFill.ChosenUnit

-- Defer changes to known spells and talent choices until combat ends.
local function Selected(id)
    if type(id) == "string" then return EntryFill.HasTalent(id) end
    return Known(id)
end
local function ConditionKnown(id)
    local value = conditionKnown[id]
    if value ~= nil then return value end
    value = Selected(id)
    conditionKnown[id] = value
    if NS.IsCombatLocked() then conditionsPending = true end
    return value
end
function Resolve.ConditionsAllow(ov)
    if not ov then return true end
    for i = 1, 3 do
        local required, excluded = ov[REQUIRE[i]], ov[EXCLUDE[i]]
        if required and ConditionKnown(required) ~= true then return false end
        if excluded and ConditionKnown(excluded) ~= false then return false end
    end
    return true
end
------------------------------------------------------------------ presets
-- Catalog and spellbook entries share one key per rank family.
-- covered and standIn pair each learned category with its fallback item.
local presetKeys, presetGen, presetSpec, presetRaid, presetSeen, spellKey, presetSpell = {}, nil, nil, nil, {}, {}, {}
-- twins: a spell's second record -> the one that stands for both, also by the player's lists and choices (Ranks.Index).
-- twinMap: the same table, nil for most specializations, which have none: their lists pay nothing for it.
local covered, standIn, twins, listed, twinMap, twinLists, twinChoices = {}, {}, {}, {}, nil, nil, nil
local function AddPreset(out, n, key)
    if not presetSeen[key] then
        presetSeen[key] = true
        n = n + 1
        out[n] = key
    end
    return n
end
local function Consumables(out, specID, raid)
    local n = 0
    for i = 1, #CONSUMABLES do
        local category = CONSUMABLES[i].category
        if not covered[category] and C.Presets.IncludeConsumable(category, specID, raid) then
            local key = consumableKeys[i]
            standIn[category] = key
            n = AddPreset(out, n, key)
        end
    end
    return n
end
local function PresetLists()
    local gen, raid = Catalog.content, C.state.raidEssentials ~= false
    local spec, lists, choices = C.state.specID, C.lists, C.Choices()
    if presetGen == gen and presetSpec == spec and presetRaid == raid and twinLists == lists and twinChoices == choices then return presetKeys end
    presetGen, presetSpec, presetRaid, twinLists, twinChoices = gen, spec, raid, lists, choices
    local specID = CDM.BaseSpec(spec)
    C.Ranks.Index(spellKey, twins, Catalog.records, Catalog.order, lists.hidden[spec] or EMPTY, choices)
    twinMap = next(twins) and twins or nil
    wipe(presetSpell)
    wipe(covered)
    wipe(standIn)
    for _, rec in pairs(Catalog.records) do
        local category = rec.known and rec.spellCategory
        local held = category and covered[category]
        if category and (not held or rec.id < held.id) then covered[category] = rec end
    end
    local Presets = C.Presets
    if C.FOREVER_PRESETS and Presets.RAID_ESSENTIALS[specID] then Presets.SelectBuild(raid) end
    -- The unit's combat flag can outlast the lockdown: the next build asks again.
    if Presets.buildHeld and not NS.IsCombatLocked() then presetGen = nil end
    for i = 1, #SLOTS do
        local def = SLOTS[i]
        local ids = def.key == "ess" and raid and Presets.RaidEssentials(specID, C.state.foreverBuild)
            or def.key == "uti" and raid and Presets.UTILITY[specID]
            or def.preset == "defensives" and Presets.Defensives()
            or def.preset == "racials" and Presets.RACIALS or nil
        if ids then
            local out = presetKeys[def.key] or {}
            wipe(presetSeen)
            local n = def.preset == "racials" and Consumables(out, specID, raid) or 0
            if def.key == "uti" and not C.FOREVER_PRESETS then
                for _, key in ipairs(Catalog.defaultByBar.uti) do n = AddPreset(out, n, key) end
            end
            for j = 1, #ids do
                local id = ids[j]
                local key = spellKey[id]
                if not key then
                    -- A replaced spell and its replacement share one entry.
                    local base = KeySpell(id)
                    key = spellKey[base]
                    if not key then
                        key = "s" .. base
                        presetSpell[key] = base
                    end
                end
                n = AddPreset(out, n, key)
            end
            if def.key == "uti" and C.FOREVER_PRESETS then
                for _, key in ipairs(Catalog.defaultByBar.uti) do n = AddPreset(out, n, key) end
            end
            for j = #out, n + 1, -1 do out[j] = nil end
            presetKeys[def.key] = out
        elseif def.key == "ess" or def.key == "uti" then
            presetKeys[def.key] = nil
        end
    end
    return presetKeys
end
-- Whether the character knows a preset-only spell (every race's racial,
-- every spec's defensives): read once and kept until the spellbook may have
-- changed (Resolve.SpellsChanged, from the catalog and loading-screen
-- events). A module that is off gets no such events and reads live.
local presetKnown = {}
-- learnedStale: a spellbook change in combat whose inputs are not read again
-- yet (RefillChanged, or the next build). By ID, what the last build read:
-- for every plain spell entry its base spell, learned state, override (false:
-- none) and charges flag (FillSpell); for every item key its icon (false: no
-- item data yet), spell and name (FillItem); a staged build swaps in its own.
local learnedStale = false
local refill = { base = {}, known = {}, override = {}, charges = {}, icon = {}, item = {}, name = {} }
local function PresetKnown(key)
    local active = C.M.active == true
    local known
    if active then known = presetKnown[key] end
    if known == nil then
        known = Known(presetSpell[key])
        if active then presetKnown[key] = known end
    end
    return known
end
-- True when the change came in combat: the caller then asks RefillChanged
-- instead of building, and the end of combat reads everything the fight held
-- back again (ResumeConditions).
function Resolve.SpellsChanged()
    C.Ranks.Invalidate()
    if NS.IsCombatLocked() then
        conditionsPending, learnedStale = true, true
        C.Presets.buildHeld = C.FOREVER_PRESETS ~= nil
        return true
    end
    if C.FOREVER_PRESETS then presetGen = nil end
    wipe(presetKnown)
    wipe(conditionKnown)
    return false
end
-- Whether an input the last build read outside the catalog moved: a
-- preset-only spell's learned state, a plain spell entry's base, learned
-- state, override or charges, an item key's data. The catalog compares its
-- own records (Catalog.Rebuild); icons follow SPELL_UPDATE_ICON, gear and
-- settings mark their own builds.
local function RefillMoved()
    for key, known in pairs(presetKnown) do
        local spell = presetSpell[key]
        if spell and Known(spell) ~= known then return true end
    end
    local r = refill
    for id, base in pairs(r.base) do
        local now = BaseSpell(id)
        local override = OverrideOf(now)
        if now ~= base or Known(now) ~= r.known[id] or (override or false) ~= r.override[id]
            or Charged(override or now) ~= r.charges[id] then
            return true
        end
    end
    for id, icon in pairs(r.icon) do
        if (Catalog.ItemIcon(id) or false) ~= icon then return true end
        if icon and ((Catalog.ItemSpell(id) or false) ~= r.item[id] or (Catalog.ItemName(id) or false) ~= r.name[id]) then
            return true
        end
    end
    return false
end
-- A spellbook change in combat with an unchanged catalog needs a build only
-- when a refill input moved (RefillMoved). 2026-10-26 M+ trace: 121 builds in
-- 18.7 min of combat after SPELLS_CHANGED, none of them changed an entry.
function Resolve.RefillChanged()
    if not learnedStale then return false end
    if RefillMoved() then return true end
    learnedStale = false
    return false
end
-- The end of combat reads the conditions and the talent build the fight held
-- back again; a build follows only when one of them or a refill input moved
-- (2026-10-26 M+ trace: every combat end after a spellbook change built, about
-- 2 ms raw, unchanged).
function Resolve.ResumeConditions()
    local moved = C.Presets.BuildMoved()
    if moved then presetGen = nil end
    if not conditionsPending then return moved end
    conditionsPending = false
    for id, known in pairs(conditionKnown) do moved = moved or Selected(id) ~= known end
    wipe(conditionKnown)
    if moved or RefillMoved() then return true end
    learnedStale = false
    return false
end
-- Share one healthstone key. Return a known family to avoid parsing a preset or viewer key twice.
local function Canon(key)
    if presetSpell[key] then return key, nil, FAMILY.COOLDOWN end
    local category = itemCategory[key]
    if category then
        local rec = covered[category]
        return rec and rec.key or key
    end
    local src, id = Parse(key)
    if src == "e" then return key, id end
    if src == "b" then
        local rec = Catalog.records[id]
        local stand = rec and not rec.known and rec.spellCategory and standIn[rec.spellCategory]
        if stand then return stand end
        if rec then return key, nil, rec.family end
    end
    return key
end
------------------------------------------------------------------ claims and collection
local claimed, used, keys, tmp, placed, planCache, shownNow = {}, {}, {}, {}, {}, {}, {}
-- usedSlot: equipment slots collected on one bar; slotHome: claimed bar per listed slot.
local usedSlot, slotHome = {}, {}
Resolve.slotHome = slotHome

local route
local function SpecData(base)
    local specID, lists = C.state.specID, base or C.lists
    local specLists, hidden, replaced = nil, EMPTY, EMPTY
    if specID ~= nil and type(lists) == "table" then
        local specs = lists.specs
        specLists = type(specs) == "table" and specs[specID] or nil
        if type(specLists) ~= "table" then specLists = nil end
        local h = type(lists.hidden) == "table" and lists.hidden[specID]
        if type(h) == "table" then hidden = h end
        local r = type(lists.replace) == "table" and lists.replace[specID]
        if type(r) == "table" then replaced = r end
    end
    route = lists and lists.autoBars and EntryFill.AutoBar(lists.autoBars[specID]) or nil
    return specLists, hidden, replaced
end
local function KindOf(i)
    local def = SLOTS[i]
    local view = C.views[def.key]
    return view and view.kind or def.kind or KIND.COOLDOWN
end
-- The list a bar holds first: the user's list for this spec, then Suite
-- defaults for Essential, Utility, Defensives and both buff rows.
local function ListOf(i, specLists, presets, defaultsOnly)
    local def = SLOTS[i]
    local slot = def.key
    local view = def.custom and C.views[slot]
    if view and view.shareContents then return C.lists and C.lists.shared and C.lists.shared[slot] or EMPTY, true end
    local list = specLists and specLists[slot]
    if list and type(list) == "table" and not (defaultsOnly and list.inherit) then return list, true end
    if slot == "ess" or def.preset == "defensives" then return presets[slot], false end
    if presets.ess then return slot == "uti" and presets.uti or Catalog.defaultByBar[slot], false end
end
-- Shared rows own native aliases. Ordinary lists suppress only unclaimed automatic additions.
local sharedClaims, hasSharedClaims = {}, false
local function ClaimKey(key, shared)
    local src, id = Parse(key)
    local native = src == "s" and (spellKey[id] or spellKey[BaseSpell(id)]) or nil
    if shared and native then sharedClaims[native], hasSharedClaims = true, true end
    return native and sharedClaims[native] and native or key, native
end
local function ClaimList(list, slot, family, shared, map)
    for j = 1, #list do
        local key, equip, fam = Canon(map and map[list[j]] or list[j])
        fam = fam or FamilyOf(key)
        local claim = (shared or hasSharedClaims) and ClaimKey(key, shared and fam == family) or key
        if claimed[claim] == nil and fam == family then
            claimed[claim] = slot
            if equip and slotHome[equip] == nil then slotHome[equip] = slot end
        end
    end
end
-- A key is claimed by the first bar (menu order) whose list holds it and whose
-- kind can show it, so a bar switched to another kind releases its entries.
-- User lists claim first. Among Suite defaults, the dedicated Defensives row
-- owns its spells before stock/guide Essential and Utility categories do.
local function Claim(specLists, presets)
    wipe(sharedClaims)
    hasSharedClaims = false
    wipe(claimed)
    wipe(slotHome)
    for i, def in ipairs(SLOTS) do
        local view = C.views[def.key]
        if def.custom and view and view.shareContents then
            ClaimList(C.lists and C.lists.shared and C.lists.shared[def.key] or EMPTY, def.key, KIND_FAMILY[KindOf(i)], true)
        end
    end
    for pass = 1, 2 do
        local defaultsOnly = pass == 2
        if defaultsOnly then
            C.Ranks.List(listed, twins, claimed)
            if presets.ess then
                C.Presets.ClaimTargetDots(CDM.BaseSpec(C.state.specID), claimed)
                -- The bar that collects Blizzard's buff bars takes the defaults of the built-in one, on or off.
                if route then ClaimList(Catalog.defaultByBar.bar, route, FAMILY.AURA) end
            end
            local i = CDM.SLOT_INDEX.def
            local list, explicit = ListOf(i, specLists, presets, true)
            local view = C.views.def
            if list and not explicit and view and view.on then ClaimList(list, "def", KIND_FAMILY[KindOf(i)]) end
        end
        for i = 1, #SLOTS do
            local def = SLOTS[i]
            local view = C.views[def.key]
            local list, explicit = ListOf(i, specLists, presets, defaultsOnly)
            if not (defaultsOnly and def.preset == "defensives") and list and explicit ~= defaultsOnly then
                -- A preset only claims while its bar is shown; switched off,
                -- its spells go back to their Blizzard bars.
                if explicit or (view and view.on) then ClaimList(list, def.key, KIND_FAMILY[KindOf(i)], false, defaultsOnly and twinMap) end
            end
            if defaultsOnly and def.preset == "racials" and presets[def.key] and view and view.on then
                ClaimList(presets[def.key], def.key, KIND_FAMILY[KindOf(i)])
            end
        end
    end
    C.Ranks.Settle(listed, twins, claimed, presets.ess ~= nil)
end
-- A Blizzard entry joins a built-in bar unless another bar claims it, it is
-- hidden or already placed. A trinket record follows its equipment slot like
-- a claimed spell: a bar that lists the slot (e13) is its one home, so the
-- record stays off every other bar and off that one (the e13 icon shows it).
-- Trinket buff records (family 2) are not slots and stay on Buffs. An
-- unlearned healthstone record yields to its claimed stand-in item.
local function Offer(rec, slot, hidden, out, n)
    local key = rec.key
    local owner = claimed[key]
    local equip = rec.family == FAMILY.COOLDOWN and rec.equipSlot
    local home = equip and slotHome[equip]
    local stand = rec.spellCategory and standIn[rec.spellCategory]
    if not used[key] and not hidden[key] and not (equip and hidden["e" .. equip]) and (owner == nil or owner == slot)
        and not (equip and (usedSlot[equip] or (home ~= nil and home ~= slot)))
        and not (stand and claimed[stand] ~= nil) then
        used[key] = true
        n = n + 1
        out[n] = key
    end
    return n
end
local function CollectList(list, explicit, def, hidden, out, n)
    local slot, aliases, map = def.key, hasSharedClaims or explicit and def.builtin, not explicit and twinMap
    for j = 1, #list do
        local key, equip = Canon(map and map[list[j]] or list[j])
        local claim, native = key, nil
        if aliases then claim, native = ClaimKey(key) end
        if claimed[claim] == slot and not used[claim] and (explicit or not hidden[key]) then
            used[claim] = true
            if native and not claimed[native] then used[native] = true end
            n = n + 1
            out[n] = key
            if equip then usedSlot[equip] = true end
        end
    end
    return n
end
-- Blizzard's entries of the built-in bar `from` after the slot's list.
local function CollectBlizzard(slot, from, family, preview, hidden, out, n)
    local records = Catalog.records
    if preview then
        -- Unlearned entries too, in Blizzard's global order; pool entries
        -- (trinkets on Essential) after the bar's own, as in byBar.
        local order, tail = Catalog.order, Catalog.TAIL
        for pass = 1, 2 do
            for j = 1, #order do
                local rec = records[order[j]]
                if rec and rec.bar == from and rec.family == family and (tail[rec.category] == true) == (pass == 2) then
                    n = Offer(rec, slot, hidden, out, n)
                end
            end
        end
    else
        local source = Catalog.byBar[from] or EMPTY
        for j = 1, #source do
            local rec = records[source[j]]
            if rec and rec.bar == from and rec.family == family then n = Offer(rec, slot, hidden, out, n) end
        end
    end
    return n
end
-- Some talent variants are absent from the short raid preset. Fill a
-- sparse Essential row with up to four learned spells from the guide and
-- Blizzard's Essential category, after the preferred raid buttons. Keep
-- dedicated Defensives claims and explicit user lists authoritative.
local function FillEssential(slot, family, hidden, out, n)
    local knownCount = 0
    for j = 1, n do
        local key = out[j]
        local src, id = Parse(key)
        local rec = src == "b" and Catalog.records[id]
        if rec and rec.known and not rec.equipSlot
            or src == "s" and presetSpell[key] and PresetKnown(key) then
            knownCount = knownCount + 1
        end
    end
    local defaults = Catalog.defaultByBar.ess or EMPTY
    for j = 1, #defaults do
        if knownCount >= 4 then break end
        local key = defaults[j]
        local src, id = Parse(key)
        local rec = src == "b" and Catalog.records[id]
        if rec and rec.known and not rec.equipSlot
            and rec.family == family then
            local before = n
            n = Offer(rec, slot, hidden, out, n)
            if n > before then knownCount = knownCount + 1 end
        end
    end
    -- An equipped on-use trinket still belongs at the end of Essential.
    -- User lists and imported layouts remain exact, including removals.
    local order, records = Catalog.order, Catalog.records
    for j = 1, #order do
        local rec = records[order[j]]
        if rec and rec.equipSlot and rec.bar == slot and rec.family == family then
            n = Offer(rec, slot, hidden, out, n)
        end
    end
    return n
end
-- Only unassigned Blizzard buff bars move. A hand-placed or removed
-- entry keeps its existing owner, including a shared list's claim.
local function Collect(i, kind, specLists, hidden, replaced, preview, out, presets)
    local def = SLOTS[i]
    local slot, family = def.key, KIND_FAMILY[kind]
    local n = 0
    wipe(used)
    wipe(usedSlot)
    local list, explicit = ListOf(i, specLists, presets)
    local inherited
    if explicit and list.inherit then inherited = ListOf(i, specLists, presets, true) end
    if inherited then n = CollectList(inherited, false, def, hidden, out, n) end
    if list then n = CollectList(list, explicit, def, hidden, out, n) end
    -- Suite spec defaults and explicitly imported Blizzard lists are complete
    -- selections. Other user lists retain the older append-new-spells rule.
    local strict = inherited ~= nil or (list ~= nil and not explicit and
        (slot == "ess" or Catalog.defaultByBar[slot] ~= nil))
        or replaced[slot] == true
    if slot == route then
        n = CollectList(Catalog.defaultByBar.bar, false, def, hidden, out, n)
        n = CollectBlizzard(slot, "bar", family, preview, hidden, out, n)
    elseif def.builtin and family and not strict and not (route and slot == "bar") then
        n = CollectBlizzard(slot, slot, family, preview, hidden, out, n)
    elseif slot == "ess" and (not explicit or inherited) then
        n = FillEssential(slot, family, hidden, out, n)
    end
    -- Potions and racials: the Healthstones, then the racial, after
    -- Blizzard's entries (and after a user list, which they survive). Other
    -- races' racials stop here, as Materialize would drop them.
    local extra = def.preset == "racials" and presets[slot]
    if extra then
        for j = 1, #extra do
            local key = extra[j]
            if claimed[key] == slot and not used[key] and not hidden[key]
                and not (presetSpell[key] and not PresetKnown(key)) then
                used[key] = true
                n = n + 1
                out[n] = key
            end
        end
    end
    for j = #out, n + 1, -1 do out[j] = nil end
    return n
end
------------------------------------------------------------------ refill changes
-- An entry that stays on its bar can still change on refill (a talent swaps
-- the override or the texture, a trinket swap changes the item). Those are
-- collected so the controller refreshes just them instead of every bar:
-- touched = entries whose filled fields changed, auraTouched = the subset
-- whose aura IDs or watched unit changed (their containers need a sync).
local touched, auraTouched, snapshot, savedIDs = {}, {}, {}, {}
local SameSet, CopySet = C.Const.SameSet, C.Const.CopySet
Resolve.touched, Resolve.auraTouched = touched, auraTouched
Resolve.stage = { on = false, stale = false }

-- Only in-place fills overwrite the comparison source. A staged fill
-- writes a shadow and can compare it against the live entry directly.
local function Snapshot(e)
    local s = snapshot
    s.slot, s.ov, s.spell, s.base, s.override, s.tooltip = e.slot, e.ov, e.spell, e.base, e.override, e.tooltip
    s.texture, s.name, s.charges, s.hasRange, s.known = e.texture, e.name, e.charges, e.hasRange, e.known
    s.hasAura, s.selfAura, s.unit, s.equipSlot = e.hasAura, e.selfAura, e.unit, e.equipSlot
    s.itemID, s.spellCategory, s.linked, s.family, s.category = e.itemID, e.spellCategory, e.linked, e.family, e.category
    s.auraIDs = e.auraIDs and CopySet(savedIDs, e.auraIDs)
end
local function Compare(entry, live, stage)
    local old = stage and live or snapshot
    -- Changed choices or charges can free a capped slot for an overlay.
    local choicesChanged = overrideScopeChanged and old.ov ~= entry.ov
    local view = choicesChanged and C.views[old.slot]
    local ids, previous = entry.auraIDs, old.auraIDs
    local aura = old.unit ~= entry.unit or old.hasAura ~= entry.hasAura
        or (ids ~= previous and not SameSet(ids or EMPTY, previous or EMPTY))
        or (choicesChanged and entry.hasAura) or (view and not view.cooldownFixed and (view.maxIcons or 0) > 0)
    if aura or choicesChanged or old.spell ~= entry.spell or old.base ~= entry.base or old.override ~= entry.override
        or old.tooltip ~= entry.tooltip or old.texture ~= entry.texture or old.name ~= entry.name
        or old.charges ~= entry.charges or old.hasRange ~= entry.hasRange or old.known ~= entry.known
        or old.selfAura ~= entry.selfAura or old.equipSlot ~= entry.equipSlot or old.itemID ~= entry.itemID
        or old.spellCategory ~= entry.spellCategory or old.linked ~= entry.linked or old.family ~= entry.family
        or old.category ~= entry.category then
        if aura then
            auraTouched[live] = true
        elseif old.charges ~= entry.charges then
            view = C.views[old.slot]
            if view and view.hideNoCharges and not view.cooldownFixed and (view.maxIcons or 0) > 0 then auraTouched[live] = true end
        end
        touched[#touched + 1] = live
    -- A field outside the refresh set can still require publication.
    elseif stage and old.ov == entry.ov and old.timer == entry.timer and old.slot == entry.slot and old.index == entry.index
        and old.src == entry.src and old.id == entry.id and old.hideEmpty == entry.hideEmpty
        and old.prevOverride == entry.prevOverride and old.auraHelpful == entry.auraHelpful and (ids == nil) == (previous == nil) then
        stage.Keep(live)
    end
end
-- Stage only learned or preview entries. Shadow fields publish on landing.
local function Materialize(key, slot, index, preview, spells, stage)
    if placed[key] then return nil end
    local ov = spells[key]
    if ov and not preview and not Resolve.ConditionsAllow(ov) then return nil end
    local src, id = Parse(key)
    if src == "b" then
        local rec = Catalog.records[id]
        if not (rec and (rec.known or preview and Catalog.Exists(rec))) then return nil end
    elseif presetSpell[key] and not PresetKnown(key) then
        return nil
    end
    local entries = C.entries
    local old = entries[key]
    local entry = stage and old and stage.Shadow(old) or old or { key = key }
    if old and not stage then Snapshot(old) end
    local filled = Fill(entry, key)
    local r = stage and stage.refill or refill
    if filled and src == "s" then
        r.base[id], r.known[id] = entry.base, entry.known
        r.override[id], r.charges[id] = entry.override or false, entry.charges
    elseif src == "i" then
        r.icon[id] = filled and entry.texture or false
        if filled then r.item[id], r.name[id] = entry.spell or false, entry.name or false end
    end
    if not filled or not (entry.known or preview and not presetSpell[key]) then return nil end
    ov = type(ov) == "table" and ov or EMPTY
    if ov.replaceAura then C.EntryFill.ApplyReplacement(entry, ov) end
    local chosen = entry.unit and ChosenUnit(ov.auraUnit, entry.auraHelpful)
    if chosen then entry.unit = chosen end
    if entry.ov ~= ov or entry.slot ~= slot then entry.cooldownRules, entry.indexedShowGCD = nil, nil end
    entry.ov = ov
    C.AuraTimers.Classify(entry)
    entry.slot, entry.index = slot, index
    if old then Compare(entry, old, stage) end
    placed[key] = true
    if stage then return old or entry end
    entries[key] = entry
    return entry
end
local function Placeholder(slot, n, family)
    local key = placeholderKeys[slot][n]
    local entry = C.entries[key] or { key = key }
    Clear(entry, "p", n, family)
    SetOverride(entry, nil)
    entry.base, entry.spell, entry.known = nil, nil, true
    entry.texture, entry.name, entry.auraIDs = PLACEHOLDER_TEXTURE, nil, nil
    if family == FAMILY.AURA then entry.unit = "player" end
    entry.slot, entry.index, entry.ov = slot, n, EMPTY
    C.entries[key], placed[key] = entry, true
    return entry
end
local function Fold(plan, kind, n)
    local list = plan.entries
    plan.hasTimers, plan.hasRecipients = false, false
    local diff = plan.kind ~= kind or #list ~= n or plan.regrouped == true
    plan.regrouped = nil
    for j = 1, n do
        local entry = tmp[j]
        if entry.timer then plan.hasTimers = true end
        if entry.unit == "group" then plan.hasRecipients = true end
        if list[j] ~= entry then
            list[j] = entry
            diff = true
        end
    end
    for j = #list, n + 1, -1 do list[j] = nil end
    plan.kind = kind
    if diff then plan.gen = plan.gen + 1 end
    return diff
end
-- "Send excess cooldowns to": the bar that takes a shown cooldown bar's entries
-- past Maximum icons. One hop only: the destination must be another shown cooldown
-- bar without its own overflow (no cycles, no order-dependent chains); anything
-- else routes nothing. The build and the options rows (Exports) share this rule.
function Resolve.OverflowTarget(slot)
    local i = CDM.SLOT_INDEX[slot]
    local view = i and C.views[slot]
    local cap = view and view.maxIcons
    if not (view and view.on and KindOf(i) == KIND.COOLDOWN and type(cap) == "number" and cap > 0) then return nil end
    local target = SLOTS[(view.overflow or NO_OVERFLOW) - NO_OVERFLOW]
    local key = target and target.key
    local targetView = key and key ~= slot and C.views[key]
    if targetView and targetView.on and KindOf(CDM.SLOT_INDEX[key]) == KIND.COOLDOWN
        and (targetView.overflow or NO_OVERFLOW) == NO_OVERFLOW then
        return key
    end
end
local function RouteOverflow(plans)
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local plan = plans[slot]
        local target = plan and Resolve.OverflowTarget(slot)
        local targetPlan = target and plans[target]
        if targetPlan then
            local cap = C.views[slot].maxIcons
            local source, destination = plan.staging, targetPlan.staging
            for j = cap + 1, #source do destination[#destination + 1] = source[j] end
            for j = #source, cap + 1, -1 do source[j] = nil end
        end
    end
end
-- The end of a build: every staged list (after the overflow routing) becomes
-- its plan's entry list, and entries that left every bar lose their place;
-- Icons releases their frames. Returns whether any entry list changed.
local function Commit(plans, entries)
    local any = false
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local plan = plans[slot]
        if plan then
            local staging = plan.staging
            for j = 1, #staging do
                local entry = staging[j]
                entry.slot, entry.index, tmp[j] = slot, j, entry
            end
            for j = #tmp, #staging + 1, -1 do tmp[j] = nil end
            if Fold(plan, plan.stagingKind, #staging) then any = true end
        end
    end
    for key, entry in pairs(entries) do
        if not placed[key] then
            entries[key] = nil
            entry.slot, entry.index = nil, nil
        end
    end
    return any
end
-- The inputs of a build: conditions, presets and claims. A staged one
-- keeps its refill inputs apart until it lands (Publish).
local function Prepare(stage)
    local state = C.state
    if not NS.IsCombatLocked() and (conditionsPending or conditionSpec ~= state.specID) then
        wipe(conditionKnown)
        conditionsPending, conditionSpec = false, state.specID
    end
    if learnedStale then wipe(presetKnown) end
    learnedStale = false
    local r = stage and stage.refill or refill
    wipe(r.base)
    wipe(r.icon)
    local spells = C.Choices()
    choicesLate = choicesLate or stage ~= nil and buildChoices ~= spells
    overrideScopeChanged = choicesLate or buildSpec ~= state.specID
    if not stage then
        buildSpec, buildChoices, choicesLate = state.specID, spells, false
        -- The options canvas redraws only when entries may have changed.
        state.entryGen = (state.entryGen or 0) + 1
    end
    local specLists, hidden, replaced = SpecData()
    local presets = PresetLists()
    Claim(specLists, presets)
    wipe(placed)
    wipe(touched)
    wipe(auraTouched)
    return state.preview == true, spells, specLists, hidden, replaced, presets
end
local function PlanOf(slot)
    local plan = planCache[slot]
    if not plan then
        plan = { slot = slot, entries = {}, staging = {}, gen = 0 }
        planCache[slot] = plan
    end
    return plan
end
-- The switch of a build: a staged one applies its shadows and refill
-- inputs first; shown bars take their plans, hidden ones lose theirs.
local function Publish(shown, stage)
    local plans, any, state = C.plans, false, C.state
    if stage then
        refill, stage.refill = stage.refill, refill
        stage.Apply()
        buildSpec, buildChoices, choicesLate = state.specID, stage.spells, false
        state.entryGen = (state.entryGen or 0) + 1
    end
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local plan = shown[slot] and planCache[slot]
        if plan then
            if plans[slot] ~= plan then any = true end
            plans[slot] = plan
        elseif plans[slot] then
            plans[slot] = nil
            any = true
        end
    end
    RouteOverflow(plans)
    if C.sharedPlaces then Resolve.Share(plans) end
    if Commit(plans, C.entries) then any = true end
    return plans, any
end
Resolve.parts = { Prepare = Prepare, Collect = Collect, KindOf = KindOf, Materialize = Materialize, PlanOf = PlanOf,
    Publish = Publish, SpecData = SpecData, PresetLists = PresetLists, Claim = Claim, PresetKnown = PresetKnown,
    presetSpell = presetSpell, consumable = consumable, Canon = Canon }

-- Returns C.plans and whether any bar's entry list changed. Each plan's gen
-- increments when its list changes; Resolve.touched lists entries that kept
-- their place but changed on refill. view.maxIcons is applied by the layout.
-- sliced (combat): a staged build (ResolveStages.lua), nil until it lands;
-- fresh: a resolve request since the last call. Other builds run now.
function Resolve.Build(sliced, fresh)
    if sliced and Resolve.Stage then
        local plans, any = Resolve.Stage(fresh)
        if plans ~= false then return plans, any end
    end
    Resolve.stage.on = false
    local preview, spells, specLists, hidden, replaced, presets = Prepare()
    wipe(shownNow)
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local view = C.views[slot]
        if view and view.on then
            local kind, plan = KindOf(i), PlanOf(slot)
            local count = Collect(i, kind, specLists, hidden, replaced, preview, keys, presets)
            local n = 0
            for j = 1, count do
                local entry = Materialize(keys[j], slot, n + 1, preview, spells)
                if entry then
                    n = n + 1
                    tmp[n] = entry
                end
            end
            if preview and n == 0 then
                local family = KIND_FAMILY[kind] or FAMILY.COOLDOWN
                for p = 1, PLACEHOLDER_COUNT do
                    n = n + 1
                    tmp[n] = Placeholder(slot, p, family)
                end
            end
            for j = #tmp, n + 1, -1 do tmp[j] = nil end
            local staging = plan.staging
            for j = 1, n do staging[j] = tmp[j] end
            for j = #staging, n + 1, -1 do staging[j] = nil end
            plan.stagingKind, shownNow[slot] = kind, true
        end
    end
    return Publish(shownNow)
end
