local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- What one entry key stands for: the key parsed once per string, plain
-- spell lookups, and the fill of an entry table per source (a Blizzard
-- record, a spell, an item, an equipment slot, a totem slot, a custom aura) from
-- read-only APIs and the catalog, and WoW Forever's spell rank families
-- (C.Ranks). Resolve.lua builds the bars' plans from these and Exports.lua
-- describes keys for the options page. Cold path.
local Public = S.Public
local type, tonumber = type, tonumber
local EMPTY = C.EMPTY
local wipe = C.wipe
local CDM = NS.CDM
local AURA_GROUPS = CDM.AURA_GROUPS
local Catalog = C.Catalog
local Num = Catalog.Num
local EntryFill = {}
C.EntryFill = EntryFill

-- Healthstones (Presets.CONSUMABLES): their item entries and Blizzard's
-- records of their categories hide while the bags hold none (hideEmpty,
-- read by Time). Potion categories stay visible by default: their item lists may miss a
-- rank. WoW Forever's health potion item entry (potion) hides like a
-- healthstone; Blizzard's record of its category stays a potion category.
local CONSUMABLES = C.Presets.CONSUMABLES
local hideItem, hideCategory = {}, {}
for i = 1, #CONSUMABLES do
    local consumable = CONSUMABLES[i]
    hideItem[consumable.item] = true
    if not consumable.potion then hideCategory[consumable.category] = true end
end
local FAMILY = C.Const.FAMILY
local COOLDOWN_FAMILY, AURA_FAMILY = FAMILY.COOLDOWN, FAMILY.AURA
local SOURCE_FAMILY = { x = COOLDOWN_FAMILY, s = COOLDOWN_FAMILY, i = COOLDOWN_FAMILY, e = COOLDOWN_FAMILY, t = COOLDOWN_FAMILY,
    a = AURA_FAMILY, d = AURA_FAMILY, g = AURA_FAMILY }

-- Keys are parsed once per distinct string.
local srcOf, idOf = {}, {}
local function Parse(key)
    local src = srcOf[key]
    if src == nil then
        src = false
        if type(key) == "string" and CDM.ValidEntryKey(key) then src, idOf[key] = key:sub(1, 1), tonumber(key:sub(2)) end
        srcOf[key] = src
    end
    return src, idOf[key]
end
local function FamilyOf(key)
    local src, id = Parse(key)
    if src == "b" then
        local rec = Catalog.records[id]
        return rec and rec.family
    end
    return src and SOURCE_FAMILY[src] or nil
end

------------------------------------------------------------------ spell ranks
-- WoW Forever: every rank is a spell of its own, and Rogues and Warriors
-- unlearn a rank when they learn the next one (no base rank for the next to
-- override). A key, a preset or an aura ID that names one rank would lose
-- its spell on a rank-up, and the choices saved under it with it. A family
-- (RankData.lua, Enhance QoL's list) names every rank of one spell, first
-- rank first; the first rank is its identity. Keys stay as saved, so their
-- choices stay too: a spell entry reads the highest learned rank (BaseSpell),
-- keys and presets the first rank (KeySpell), routing takes every rank
-- (Index.lua), aura filters every rank's aura (AuraSet) and a rank of a
-- spell finds Blizzard's entry of that spell (Claim). Retail has no
-- families: Ranks.on is false and every function answers as if no spell
-- had ranks. The IDs are plain numbers (the callers' Num and Public reads).
-- Credits: R41z0r (Enhance QoL) for the rank families and this approach
-- (the first rank as identity, the highest learned rank at runtime).
local FAMILIES = C.RANK_FAMILIES or {}
local Ranks = { on = next(FAMILIES) ~= nil }
C.Ranks = Ranks
local baseOf, learned, scratch = {}, {}, {}
for base, family in pairs(FAMILIES) do
    for i = 1, #family do baseOf[family[i]] = base end
end
-- The family's first rank, else the ID itself.
function Ranks.Canon(id) return baseOf[id] or id end
-- Every rank of the ID's family, first rank first; nil outside the families.
function Ranks.Family(id)
    local base = baseOf[id]
    return base and FAMILIES[base] or nil
end
-- The highest learned rank of the ID's family: the player's spell book, then
-- the pet's (Bite, Claw, Spell Lock). IsSpellKnown, as Enhance QoL reads it:
-- a rank the book lists but the character has not learned does not count.
-- Kept per family until the spell book may have changed (Invalidate, from
-- Resolve.SpellsChanged).
local function Highest(family, bank)
    local known = C_SpellBook.IsSpellKnown
    for i = #family, 1, -1 do
        local value = known(family[i], bank)
        if Public(value) and value == true then return family[i] end
    end
end
function Ranks.Learned(id)
    local base = baseOf[id]
    if not base then return nil end
    local rank = learned[base]
    if rank == nil then
        local family, bank = FAMILIES[base], Enum.SpellBookSpellBank
        rank = Highest(family, bank.Player) or Highest(family, bank.Pet) or false
        learned[base] = rank
    end
    return rank or nil
end
-- The learned rank an entry of the ID follows, when it is another rank.
function Ranks.Override(id)
    local rank = Ranks.Learned(id)
    if rank ~= id then return rank end
end
-- The action bar visitor resolves one slot ID at a time.
function Ranks.Visit(visit, spell, callback)
    local family = Ranks.on and Ranks.Family(spell)
    if not family then return visit(spell, callback) end
    for i = #family, 1, -1 do visit(family[i], callback) end
end
function Ranks.Invalidate() wipe(learned) end
-- map[id] = key unless id is taken, and the same for every rank of its
-- family: a preset, a picked ID or an event naming any rank of a spell
-- finds the entry kept for that spell.
function Ranks.Claim(map, id, key)
    if id == nil then return end
    if not map[id] then map[id] = key end
    local family = FAMILIES[baseOf[id]]
    for i = 1, #(family or EMPTY) do
        local rank = family[i]
        if not map[rank] then map[rank] = key end
    end
end
-- map[spell] = the entry key of every cooldown row: rows' own spells before the
-- overrides and linked spells of others, in `order` (never a table's hash order).
-- Blizzard lists a few spells twice (Vanish on Subtlety: b31509 and b54263). One
-- row stands for such a spell: a learned one, then the one a saved removal or
-- choice names, then the lower ID. twins[key] names it for the other one.
-- rows: the catalog's records by ID or the editor's rows by key.
local stands = {}
local function Rank(row, hidden, choices)
    return (row.known and 4 or 0) + (hidden[row.key] and 2 or 0) + (choices[row.key] and 1 or 0)
end
function Ranks.Index(map, twins, rows, order, hidden, choices)
    wipe(map)
    wipe(twins)
    wipe(stands)
    for i = 1, #order do
        local row = rows[order[i]]
        local spell = row.family == COOLDOWN_FAMILY and not row.equipSlot and (row.base or row.spell)
        local held = spell and stands[spell]
        if held then
            local rank, best = Rank(row, hidden, choices), Rank(held, hidden, choices)
            if rank > best or rank == best and CDM.EntryID(row.key) < CDM.EntryID(held.key) then stands[spell] = row end
        elseif spell then
            stands[spell] = row
        end
    end
    for i = 1, #order do
        local row = rows[order[i]]
        if row.family == COOLDOWN_FAMILY then
            local spell = row.base or row.spell
            local held = not row.equipSlot and stands[spell] or row
            if held ~= row then twins[row.key] = held.key end
            Ranks.Claim(map, spell, held.key)
        end
    end
    for i = 1, #order do
        local row = rows[order[i]]
        if row.family == COOLDOWN_FAMILY then
            local key, linked = twins[row.key] or row.key, row.linked
            Ranks.Claim(map, row.override, key)
            for j = 1, math.min(#(linked or EMPTY), 600) do Ranks.Claim(map, Num(linked[j]), key) end
        end
    end
end
-- One place for a spell with two rows, by claims alone. List (after the player's
-- claims) holds the one that stands for a spell with a listed row, so no default
-- adds it. Settle (after all claims) keeps the twins of a claimed one off the
-- automatic rows. Without the spec defaults it gives back what List held:
-- Blizzard's own rows keep both beside a list, as in its layout.
-- listed[stand]: the player's claim on it, false for a claim on its twin only.
function Ranks.List(listed, twins, claims)
    wipe(listed)
    for key, stand in pairs(twins) do
        if listed[stand] == nil and (claims[stand] or claims[key]) then
            listed[stand] = claims[stand] or false
            claims[stand] = claims[stand] or true
        end
    end
end
function Ranks.Settle(listed, twins, claims, defaults)
    for key, stand in pairs(twins) do
        local own = listed[stand]
        if not defaults and own ~= nil then
            claims[stand] = own or nil
        elseif claims[stand] then
            claims[key] = claims[key] or true
        end
    end
end
-- Adds every rank of each family the aura set names: an aura carries the ID
-- of the rank that was cast (Rend rank 7 is 11574, not 772).
function Ranks.Expand(set)
    local n = 0
    for id in pairs(set) do
        if baseOf[id] then
            n = n + 1
            scratch[n] = id
        end
    end
    for i = 1, n do
        local family = FAMILIES[baseOf[scratch[i]]]
        for j = 1, #family do set[family[j]] = true end
        scratch[i] = nil
    end
    return set
end

------------------------------------------------------------------ plain lookups
-- WoW Forever has no C_Spell.SpellHasRange; its global SpellHasRange takes the spell name.
local function HasRange(spell)
    if not spell then return false end
    if C_Spell.SpellHasRange then
        local result = C_Spell.SpellHasRange(spell)
        return Public(result) and result == true
    end
    local name = SpellHasRange and C_Spell.GetSpellName(spell)
    if not (Public(name) and type(name) == "string") then return false end
    local result = SpellHasRange(name)
    return Public(result) and (result == true or result == 1)
end
-- maxCharges is NeverSecret; checked anyway.
local function Charged(spell)
    local info = spell and C_Spell.GetSpellCharges(spell)
    if not (Public(info) and type(info) == "table") then return false end
    local max = info.maxCharges
    return Public(max) and type(max) == "number" and max > 1
end
-- The player's spell book, then the pet's.
local function Known(spell)
    local check = C_SpellBook.IsSpellKnownOrInSpellBook
    local known = check(spell)
    if Public(known) and known == true then return true end
    known = check(spell, Enum.SpellBookSpellBank.Pet)
    return Public(known) and known == true
end
local function BaseSpell(id)
    return Num(C_Spell.GetBaseSpell(id)) or id
end
local function OverrideOf(base)
    local id = Num(C_SpellBook.FindSpellOverrideByID(base))
    if id and id ~= base then return id end
end
-- The first rank of a spell's family keys it (presets, group adds); a spell
-- entry reads the family's highest learned rank, which shares the family's
-- cooldown, and the family is known while any rank is. Retail: both are
-- the base spell.
local KeySpell = BaseSpell
if Ranks.on then
    local plainKnown, plainBase, Canon, Learned = Known, BaseSpell, Ranks.Canon, Ranks.Learned
    KeySpell = function(id) return Canon(plainBase(id)) end
    BaseSpell = function(id)
        local base = plainBase(id)
        return Learned(base) or Canon(base)
    end
    Known = function(spell) return Learned(spell) ~= nil or plainKnown(spell) end
end

------------------------------------------------------------------ entry fill
local function SetOverride(entry, override)
    if entry.override ~= override then
        entry.prevOverride = entry.override
        entry.override = override
        entry.cooling, entry.mainCooling, entry.coolStart = nil, nil, nil
    end
end
local function AuraSet(set, a, b, c, linked)
    if set then
        wipe(set)
    else
        set = {}
    end
    if a then set[a] = true end
    if b then set[b] = true end
    if c then set[c] = true end
    if linked then
        for i = 1, #linked do
            set[linked[i]] = true
        end
    end
    if Ranks.on then Ranks.Expand(set) end
    return set
end
-- Resets the source fields; auraIDs is left for the caller so its table is reused.
local function Clear(entry, src, id, family)
    entry.src, entry.id, entry.family, entry.category = src, id, family, nil
    entry.selfAura, entry.hasAura, entry.charges, entry.hasRange = false, false, false, false
    entry.equipSlot, entry.itemID, entry.spellCategory, entry.tooltip = nil, nil, nil, nil
    entry.linked, entry.unit, entry.hideEmpty = EMPTY, nil, false
end

-- The unit a Blizzard aura entry is looked for on: the target when any of its
-- aura IDs is a harmful spell (a DoT, Deathstalker's Mark), else the player
-- (a buff). Native group buffs follow their recipient. Mixed damage/buff
-- spells need their aura unit explicitly.
-- Blizzard's selfAura flag is not used for aura lookups by
-- Blizzard itself. Cold: cached per spell ID.
local harmfulCache = {}
local function Harmful(id)
    if not id then return false end
    local known = harmfulCache[id]
    if known ~= nil then return known end
    local result = C_Spell.IsSpellHarmful(id)
    known = Public(result) and result == true or false
    harmfulCache[id] = known
    return known
end
-- The same viewer ID can name a different effect on another client.
local FOREVER_PLAYER_AURAS = {
    [199342] = { [400573] = true, [1337226] = true }, -- Arcane Blast stacks
    [200237] = { [14278] = true }, -- Ghostly Strike dodge
}
local function AuraUnit(base, override, tooltip, linked, recordID, ids)
    -- A cast can damage enemies while every aura it supplies is on its caster.
    -- Apply audited native metadata only while the complete identity set agrees;
    -- a changed override, tooltip or linked alias falls back to the normal route.
    local player = (NS.Client.isForever and FOREVER_PLAYER_AURAS or C.Const.PLAYER_AURA_IDS)[recordID]
    if player and C.Const.SameSet(player, ids) then return "player" end
    if Harmful(base) or Harmful(override) or Harmful(tooltip) then return "target" end
    for i = 1, #(linked or EMPTY) do
        if Harmful(linked[i]) then
            return "target"
        end
    end
    local rec = Catalog.records[recordID]
    if rec and rec.groupAura then return "group" end
    return "player"
end
-- Per-spell "Track on" (auraUnit): 2 me, 3 target, 4 both, 5 group buffs.
local AURA_UNIT = { nil, "player", "target", "both", "group" }
local function ChosenUnit(choice, helpful)
    local unit = AURA_UNIT[choice]
    if unit == "group" and not helpful then return "target" end
    return unit
end
EntryFill.ChosenUnit = ChosenUnit

local function RefreshAuraUnit(entry, choices)
    if choices and EntryFill.ApplyReplacement(entry, entry.ov or EMPTY) then return end
    entry.auraIDs = AuraSet(entry.auraIDs, entry.base, entry.override, entry.tooltip, entry.linked)
    local unit = AuraUnit(entry.base, entry.override, entry.tooltip, entry.linked, entry.id, entry.auraIDs)
    entry.auraHelpful = unit ~= "target"
    entry.unit = choices and ChosenUnit((entry.ov or EMPTY).auraUnit, entry.auraHelpful) or unit
    if not entry.unit then entry.unit = unit end
end

-- The chosen aura only changes the native overlay. Cooldown identity,
-- charges and timing continue to belong to the original spell.
function EntryFill.ApplyReplacement(entry, choices)
    if entry.family ~= COOLDOWN_FAMILY or (entry.src ~= "b" and entry.src ~= "s") then return end
    local id = choices.replaceAura
    if not Public(id) or type(id) ~= "number" or id <= 0 or id >= 2147483648 or id % 1 ~= 0 then return end
    if not Catalog.SpellName(id) then return end
    entry.auraIDs = AuraSet(entry.auraIDs, id)
    entry.hasAura = true
    entry.auraHelpful = not Harmful(id)
    entry.selfAura = entry.auraHelpful
    entry.unit = ChosenUnit(choices.auraUnit, entry.auraHelpful) or (entry.auraHelpful and "player" or "target")
    return true
end

-- Without Blizzard's own override a record of a ranked spell reads its
-- learned rank (Ranks.Override; Catalog.OnOverride keeps to the same rule).
local function FillBlizzard(entry, rec)
    local base, override, family = rec.spell, rec.override or Ranks.on and Ranks.Override(rec.spell) or nil, rec.family
    Clear(entry, "b", rec.id, family)
    SetOverride(entry, override)
    entry.base, entry.tooltip, entry.spell, entry.linked, entry.category = base, rec.tooltip, override or base, rec.linked, rec.category
    entry.selfAura, entry.hasAura, entry.charges, entry.known = rec.selfAura, rec.hasAura, rec.charges, rec.known
    entry.equipSlot, entry.spellCategory, entry.hideEmpty = rec.equipSlot, rec.spellCategory, hideCategory[rec.spellCategory] == true
    entry.itemID = rec.equipSlot and Catalog.EquipItem(rec.equipSlot) or nil
    entry.hasRange = family == COOLDOWN_FAMILY and base ~= nil and HasRange(base)
    entry.texture, entry.name = Catalog.RecordTexture(rec), Catalog.RecordName(rec)
    if family == AURA_FAMILY or rec.hasAura then
        RefreshAuraUnit(entry, false)
    else
        entry.auraIDs = nil
    end
    return true
end
local function FillSpell(entry, id)
    local name = Catalog.SpellName(id)
    if not name then return false end
    local base = BaseSpell(id)
    local override = OverrideOf(base)
    local spell = override or base
    Clear(entry, "s", id, COOLDOWN_FAMILY)
    SetOverride(entry, override)
    entry.base, entry.spell = base, spell
    entry.charges, entry.known, entry.hasRange = Charged(spell), Known(base), HasRange(base)
    entry.texture, entry.name = Catalog.SpellTexture(base), Catalog.SpellName(spell) or name
    entry.auraIDs = nil
    return true
end
-- "Show active buff duration" of an item or equipment slot (itemAura, the
-- choice in effect: C.Choices): the buff its use spell puts on the player,
-- shown on the icon by the aura overlay like a spell's (Auras.lua). Static
-- item data only; the buff's presence and time stay in Blizzard's aura
-- container.
local function ItemAura(entry)
    if entry.src ~= "i" and entry.src ~= "e" then return end
    local spell = entry.spell
    local category = entry.src == "i" and NS.Client.isForever and C.Presets.STOCK[entry.itemID]
    if not spell and not category then return end
    local ids = AuraSet(entry.auraIDs, spell)
    if category then
        -- A macro can consume any potion in the family. Build one static filter for them all.
        for _, item in ipairs(C.Presets.CATEGORY_ITEMS[category]) do
            local use = Catalog.ItemSpell(item)
            if use then ids[use] = true else C.Events.RequestItem(item) end
        end
        if not next(ids) then return end
    end
    entry.hasAura, entry.selfAura, entry.auraHelpful, entry.unit = true, true, true, "player"
    entry.auraIDs = ids
end
local function OwnAura(entry, key)
    local ov = C.Choices()[key]
    if type(ov) == "table" and ov.itemAura then ItemAura(entry) end
end
local function FillItem(entry, id, key)
    local icon = Catalog.ItemIcon(id)
    if not icon then
        C.Events.RequestItem(id)
        return false
    end
    local spell = Catalog.ItemSpell(id)
    Clear(entry, "i", id, COOLDOWN_FAMILY)
    SetOverride(entry, nil)
    entry.base, entry.spell, entry.itemID, entry.known, entry.hideEmpty = spell, spell, id, true, hideItem[id] == true
    entry.texture, entry.name = icon, Catalog.ItemName(id)
    if not entry.name or not spell then C.Events.RequestItem(id) end
    entry.auraIDs = nil
    OwnAura(entry, key)
    return true
end
-- Slot names (FillEquip, FillTotem, the editor and the picker's
-- S.CooldownManagerSlotLabel). An equipment slot goes by Blizzard's own name
-- of it (the character sheet's, read once), the rings numbered, trinkets and
-- anything else as the catalog names them. A totem slot goes by number: Retail fills
-- the slots in any order. On WoW Forever a Shaman keeps one totem per
-- element in a fixed slot (Blizzard's FIRE_TOTEM_SLOT, EARTH_, WATER_ and
-- AIR_TOTEM_SLOT, the order of its totem bar), so those go by element.
local slotNames
local function SlotLabel(slot)
    if slot == 11 then return S.Text("Ring 1") end
    if slot == 12 then return S.Text("Ring 2") end
    slotNames = slotNames or { HEADSLOT, NECKSLOT, SHOULDERSLOT, SHIRTSLOT, CHESTSLOT, WAISTSLOT, LEGSSLOT, FEETSLOT,
        WRISTSLOT, HANDSSLOT, nil, nil, nil, nil, BACKSLOT, MAINHANDSLOT, SECONDARYHANDSLOT, RANGEDSLOT, TABARDSLOT }
    local text = slotNames[slot]
    if Public(text) and type(text) == "string" and text ~= "" then return text end
    return Catalog.SlotLabel(slot)
end
EntryFill.TOTEM_ICON = 136099
local ELEMENT = {}
if NS.Client.isForever then
    local slots = { FIRE_TOTEM_SLOT, EARTH_TOTEM_SLOT, WATER_TOTEM_SLOT, AIR_TOTEM_SLOT }
    local names = { "Fire totem", "Earth totem", "Water totem", "Air totem" }
    for i = 1, #names do
        if type(slots[i]) == "number" then ELEMENT[slots[i]] = names[i] end
    end
end
local function TotemLabel(slot)
    local _, class = UnitClass("player")
    local element = class == "SHAMAN" and ELEMENT[slot]
    if element then return S.Text(element) end
    return S.Text("Totem slot %d"):format(slot)
end
EntryFill.SlotLabel, EntryFill.TotemLabel = SlotLabel, TotemLabel

local function FillEquip(entry, slot, key)
    local item = Catalog.EquipItem(slot)
    local spell = item and Catalog.ItemSpell(item) or nil
    Clear(entry, "e", slot, COOLDOWN_FAMILY)
    SetOverride(entry, nil)
    entry.base, entry.spell, entry.equipSlot, entry.itemID, entry.known = spell, spell, slot, item, item ~= nil
    entry.texture = Catalog.EquipTexture(slot)
    entry.name = item and Catalog.ItemName(item) or SlotLabel(slot)
    if not spell and item then C.Events.RequestItem(item) end
    entry.auraIDs = nil
    OwnAura(entry, key)
    return true
end
-- A totem slot (t1..t4), on both clients: whatever totem, statue or
-- ground effect the game puts in that slot, any spell and any rank (Time
-- reads the slot's duration object, Icons its icon). It hides while the slot
-- is empty (hideEmpty). Known while this character has the slot.
local function FillTotem(entry, slot)
    local count = GetNumTotemSlots()
    Clear(entry, "t", slot, COOLDOWN_FAMILY)
    SetOverride(entry, nil)
    entry.base, entry.spell, entry.hideEmpty = nil, nil, true
    entry.known = Public(count) and type(count) == "number" and slot <= count
    entry.texture, entry.name = EntryFill.TOTEM_ICON, TotemLabel(slot)
    entry.auraIDs = nil
    return true
end
-- An aura group (CDM.AURA_GROUPS): one entry that looks for every aura of
-- the group; the first one this client knows gives the icon. A client that
-- knows none of them (WoW Forever has no Bloodlust) has no such entry.
local function FillGroup(entry, id, group)
    local ids, texture = group.ids, nil
    for i = 1, #ids do
        texture = texture or Catalog.SpellTexture(ids[i])
    end
    if not texture then return false end
    Clear(entry, "a", id, AURA_FAMILY)
    SetOverride(entry, nil)
    entry.base, entry.spell, entry.known = group.spell, group.spell, true
    entry.selfAura, entry.hasAura = true, true
    entry.texture, entry.name = texture, S.Text(group.name)
    entry.auraIDs = AuraSet(entry.auraIDs, nil, nil, nil, ids)
    entry.unit, entry.auraHelpful = "player", true
    return true
end
local function FillAura(entry, src, id)
    local group = src == "a" and AURA_GROUPS[id]
    if group then return FillGroup(entry, id, group) end
    local name, texture = Catalog.SpellName(id), Catalog.SpellTexture(id)
    if not (name or texture) then return false end
    Clear(entry, src, id, AURA_FAMILY)
    SetOverride(entry, nil)
    entry.base, entry.spell, entry.known = id, id, true
    entry.selfAura, entry.hasAura = src == "a", true
    entry.texture, entry.name = texture, name
    entry.auraIDs = AuraSet(entry.auraIDs, id)
    entry.unit = src == "g" and "group" or src == "a" and "player" or "target"
    entry.auraHelpful = src ~= "d"
    return true
end
local function Fill(entry, key)
    local src, id = Parse(key)
    if src == "b" then
        local rec = Catalog.records[id]
        return rec ~= nil and FillBlizzard(entry, rec)
    elseif src == "s" then
        return FillSpell(entry, id)
    elseif src == "i" then
        return FillItem(entry, id, key)
    elseif src == "e" then
        return FillEquip(entry, id, key)
    elseif src == "t" then
        return FillTotem(entry, id)
    elseif src == "a" or src == "d" or src == "g" then
        return FillAura(entry, src, id)
    elseif src == "x" then
        Clear(entry, "p", id, COOLDOWN_FAMILY)
        entry.blank = true
        entry.texture, entry.name, entry.known = C.Const.QUESTION_ICON, S.Text("Empty space"), true
        return true
    end
    return false
end

-- Direct talent overrides can change the aura route without rebuilding the
-- plan. Keep its consumer flag current for the following aura sync.
function EntryFill.RefreshRecipients(entry)
    local plan = C.plans[entry.slot]
    if not plan then return end
    if entry.unit == "group" then
        plan.hasRecipients = true
        return
    end
    if not plan.hasRecipients then return end
    plan.hasRecipients = false
    for i = 1, #plan.entries do
        if plan.entries[i].unit == "group" then
            plan.hasRecipients = true
            return
        end
    end
end

EntryFill.Parse, EntryFill.FamilyOf, EntryFill.Known, EntryFill.BaseSpell = Parse, FamilyOf, Known, BaseSpell
EntryFill.Fill, EntryFill.Clear, EntryFill.SetOverride, EntryFill.AURA_UNIT = Fill, Clear, SetOverride, AURA_UNIT
EntryFill.RefreshAuraUnit, EntryFill.ItemAura = RefreshAuraUnit, ItemAura
EntryFill.OverrideOf, EntryFill.Charged, EntryFill.KeySpell = OverrideOf, Charged, KeySpell

function C.EntryFill.HasTalent(value)
    if NS.Client.isForever then return false end
    local _, node, wanted = NS.CDM.TalentParts(value)
    local config = C_ClassTalents.GetActiveConfigID()
    if not node or not S.Public(config) or not config then return false end
    local info = C_Traits.GetNodeInfo(config, node)
    if not S.Public(info) or not info then return false end
    if not S.Public(info.subTreeID) or info.subTreeID and (not S.Public(info.subTreeActive) or not info.subTreeActive) then return false end
    local rank, active = info.currentRank, info.activeEntry
    return S.Public(rank) and rank and rank > 0 and S.Public(active) and active
        and S.Public(active.entryID) and active.entryID == wanted or false
end
function C.EntryFill.AutoBar(slot)
    local view = slot and C.views[slot]
    if view and view.on and not view.shareContents and view.kind == NS.CDM.KIND.AURA_BAR then return slot end
end
