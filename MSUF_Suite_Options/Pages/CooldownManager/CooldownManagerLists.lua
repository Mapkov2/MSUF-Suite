local _, P = ...
-- Cooldown manager page, lists and per-spell choices: read-only views decoded
-- from the stored strings (cached by string) and every list or spell edit,
-- one MSUF history entry per gesture (Page.Commit). Builds on the page state
-- of CooldownManagerData.lua, which loads first.
local Page = P.CDMPage
local S, Tr = P.S, P.Tr
local CDM = P.Suite.CDM
local FAMILY = CDM.FAMILY
local ID = Page.ID
local SLOTS, KEYS = CDM.SLOTS, CDM.KEYS
local EMPTY = {}
local EntryKey = Page.EntryKey

------------------------------------------------------------------ data
-- Read-only decoded views, cached by the stored string.
local cache = {}
local function StoredLists()
    local text = P.Get(ID, "listsData")
    if cache.listsText ~= text then cache.listsText, cache.lists = text, CDM.Codec.DecodeLists(text) end
    return cache.lists
end
local function StoredSpells()
    local text = P.Get(ID, "spellsData")
    if cache.spellsText ~= text then cache.spellsText, cache.spells = text, CDM.Codec.DecodeSpells(text) end
    return cache.spells
end
-- The offline editor previews the first copy even after Undo or a profile switch.
-- Cache a separate view so checking a menu action never opens the group.
local function Unopened(spec) return CDM.SpecGroup(spec) == 2 and not StoredSpells().s[spec] end
local function Preview()
    local spec = Page.targetSpec
    if not spec or not Unopened(spec) or not Page.ForeignSpec() then return end
    local lists, spells = P.Get(ID, "listsData"), P.Get(ID, "spellsData")
    if cache.target ~= spec or cache.sourceLists ~= lists or cache.sourceSpells ~= spells then
        cache.target, cache.sourceLists, cache.sourceSpells = spec, lists, spells
        cache.previewLists, cache.previewSpells = CDM.Codec.DecodeLists(lists), CDM.Codec.DecodeSpells(spells)
        CDM.SeedGroup(cache.previewLists, cache.previewSpells, spec)
    end
    return cache
end
function Page.ListsView()
    return Preview() and cache.previewLists or StoredLists()
end
function Page.SpellOverrides()
    return Preview() and cache.previewSpells or StoredSpells()
end
function Page.SpellField(key, field)
    local fields = Page.SpellFields(key)
    if fields then return fields[field] end
end
-- Every spell's choices in effect for the current specialization (shared
-- choices with this specialization's on top), as the runtime reads them.
local effectiveData, effectiveSpec, effectiveChoices
function Page.EffectiveSpells()
    local data = Page.SpellOverrides()
    local spec = Page.Spec()
    if not spec then return data.e end
    if effectiveData ~= data or effectiveSpec ~= spec then
        effectiveData, effectiveSpec = data, spec
        effectiveChoices = CDM.EffectiveSpells(data, spec)
    end
    return effectiveChoices
end
-- The shared choices over the Suite's own for this specialization
-- (CDM.SPEC_SPELLS): what the shared scope edits and shows.
local sharedData, sharedSpec, sharedChoices
local function SharedSpells()
    local data, spec = Page.SpellOverrides(), Page.Spec()
    if not spec then return data.e end
    if sharedData ~= data or sharedSpec ~= spec then
        sharedData, sharedSpec = data, spec
        sharedChoices = CDM.EffectiveSpells({ e = data.e }, spec)
    end
    return sharedChoices
end
function Page.SpellFields(key, currentSpec)
    if not (currentSpec or Page.spellSpecScope) then return SharedSpells()[key] end
    return Page.EffectiveSpells()[key]
end
local function SpellEditMap(data, create)
    if not Page.spellSpecScope then return data.e end
    local spec = Page.Spec()
    if not spec then return nil end
    data.s = data.s or {}
    if not data.s[spec] and create then data.s[spec] = {} end
    return data.s[spec]
end
function Page.OwnSpellFields(key)
    local map = SpellEditMap(Page.SpellOverrides())
    return map and map[key]
end
function Page.SharedList(slot)
    return Page.SlotInfo(slot).custom and P.Get(ID, KEYS[slot].shareContents) == true
end
-- The Suite's spec defaults (raid essentials, spec Utility and buff rows)
-- need the profile option and a profile row for the spec, as the runtime
-- resolves them; a spec without a row follows Blizzard's
-- layout on every built-in bar. Without the runtime the option decides.
local function SpecDefaults(spec)
    if P.Get(ID, "raidEssentials") == false then return false end
    local row = S.CooldownManagerProfileRow
    return not row or row(spec) == true
end
local function ListSlots(lists, spec, slot, create)
    if Page.SharedList(slot) then
        if create and not lists.shared then lists.shared = {} end
        return lists.shared
    end
    if create and not lists.specs[spec] then lists.specs[spec] = {} end
    return lists.specs[spec]
end
function Page.HasList(slot)
    local spec = Page.Spec()
    local slots = spec and ListSlots(Page.ListsView(), spec, slot)
    return slots ~= nil and slots[slot] ~= nil
end
-- The bar's list holds spells or items the player added (not Blizzard's).
function Page.HasOwnEntries(slot)
    local spec = Page.Spec()
    local slots = spec and ListSlots(Page.ListsView(), spec, slot)
    local list = slots and slots[slot]
    for i = 1, list and #list or 0 do
        if CDM.EntryKind(list[i]) ~= "b" then return true end
    end
    return false
end
function Page.HiddenCount()
    local spec = Page.Spec()
    local hidden = spec and Page.ListsView().hidden[spec]
    local count = 0
    if hidden then for _ in pairs(hidden) do count = count + 1 end end
    return count
end
-- Bar of an explicitly listed entry for the current specialization.
function Page.WhereIs(key)
    local spec = Page.Spec()
    if not spec then return end
    local lists = Page.ListsView()
    for _, info in ipairs(SLOTS) do
        local slots = ListSlots(lists, spec, info.key)
        local list = slots and slots[info.key]
        for i = 1, list and #list or 0 do if list[i] == key then return info.key end end
    end
end

local function IndexOf(list, key)
    if not list then return nil end
    for i = 1, #list do if list[i] == key then return i end end
end
local function Prune(lists, spec)
    local slots = lists.specs[spec]
    if slots then
        local replace = lists.replace and lists.replace[spec]
        for slot, list in pairs(slots) do
            if #list == 0 and not (replace and replace[slot]) then slots[slot] = nil end
        end
        if next(slots) == nil then lists.specs[spec] = nil end
    end
    local hidden = lists.hidden[spec]
    if hidden and next(hidden) == nil then lists.hidden[spec] = nil end
    local replace = lists.replace and lists.replace[spec]
    if replace and next(replace) == nil then lists.replace[spec] = nil end
end
Page.PruneLists = Prune
-- A healthstone is one entry with two names: the item, and Blizzard's record while that is learned.
local function ItemNames(key)
    local names = S.CooldownManagerItemNames
    return names and names(key, Page.TargetContext())
end
local function NamedAt(list, names)
    for i = 1, list and names and #list or 0 do if names[list[i]] then return i end end
end
-- The name the lists hold for an entry a bar shows.
local function ListedName(lists, spec, key)
    local names = key and ItemNames(key)
    for i = 1, names and #SLOTS or 0 do
        local slots = ListSlots(lists, spec, SLOTS[i].key)
        local list = slots and slots[SLOTS[i].key]
        local at = NamedAt(list, names)
        if at then return list[at] end
    end
    return key
end
-- An explicit order that matches what the bar shows now, followed by listed
-- entries it cannot show right now (unlearned talents keep their place).
local function BarList(lists, spec, slot)
    local slots = ListSlots(lists, spec, slot)
    local old, list = slots and slots[slot], {}
    local shown = Page.Entries(slot) or EMPTY
    for i = 1, #shown do
        local key = EntryKey(shown[i])
        if key and not IndexOf(list, key) then list[#list + 1] = key end
    end
    if old then
        for i = 1, #old do
            if not IndexOf(list, old[i]) then list[NamedAt(list, ItemNames(old[i])) or #list + 1] = old[i] end
        end
    end
    return list, old
end

local function StoreList(lists, spec, slot, list, old)
    local slots = ListSlots(lists, spec, slot, true)
    slots[slot] = list
    if slot == "ess" and (not old or old.inherit) and SpecDefaults(spec) then
        local replace = lists.replace[spec] or {}
        replace.ess = true
        lists.replace[spec] = replace
    end
    return list
end

local function Materialize(lists, spec, slot)
    local list, old = BarList(lists, spec, slot)
    return StoreList(lists, spec, slot, list, old)
end
-- One home per entry: drop it from the other bars and from the removed set.
-- inUse: a list that sharing its bar set aside keeps the entry.
local function Unclaim(lists, spec, key, keep, inUse)
    local slots = lists.specs[spec]
    if slots then
        for slot, list in pairs(slots) do
            if slot ~= keep and not (inUse and Page.SharedList(slot)) then
                local at = IndexOf(list, key)
                if at then table.remove(list, at) end
            end
        end
    end
    for slot, list in pairs(lists.shared or EMPTY) do
        if slot ~= keep and P.Get(ID, KEYS[slot].shareContents) then
            local at = IndexOf(list, key)
            if at then table.remove(list, at) end
        end
    end
    local hidden = lists.hidden[spec]
    if hidden then hidden[key] = nil end
end

local COMBAT = "Finish combat before editing the suite"
-- Every list or spell gesture is one MSUF history entry.
function Page.Commit(label, lists, spells)
    if P.Combat() then return false, COMBAT end
    local values, err = {}, nil
    if lists then
        values.listsData, err = CDM.Codec.EncodeLists(lists)
        if not values.listsData then return false, err end
    end
    if spells then
        values.spellsData, err = CDM.Codec.EncodeSpells(spells)
        if not values.spellsData then return false, err end
    end
    local ok, reason
    P.WithHistory(label, "suite:cooldownManager.spells", function()
        if lists and spells then
            ok, reason = P.SetMany(ID, values)
        elseif lists then
            ok, reason = P.Set(ID, "listsData", values.listsData)
        else
            ok, reason = P.Set(ID, "spellsData", values.spellsData)
        end
        return ok
    end)
    if ok == nil then ok, reason = false, COMBAT end
    return ok == true, reason
end

local function Ready()
    if P.Combat() then return nil, COMBAT end
    local spec = Page.Spec()
    if not spec then return nil, "Your specialization is not known yet." end
    if not S.CooldownManagerBarEntries then return nil, "Cooldown Manager is not loaded." end
    return spec
end
local function WrongFamily(family, slot)
    if family ~= FAMILY.COOLDOWN and family ~= FAMILY.AURA then return nil end
    if family == Page.Family(slot) then return nil end
    return Page.FamilyError(family)
end
-- A secondary talent group nobody opened yet (CDM.SeedGroup). A write into it
-- stores the primary group's copy it starts as, too: a group with data is not
-- copied later. Fills lists and returns the spell choices to store with them.
local function OpenGroup(lists, spec, spells)
    if not Unopened(spec) then return spells end
    local choices = spells or CDM.Codec.DecodeSpells(P.Get(ID, "spellsData"))
    return CDM.SeedGroup(lists, choices, spec) and choices or spells
end
Page.OpenGroup = OpenGroup
-- Only the offline editor shows such a group as that copy, so only its edits
-- store it; the group active in the game shows its own bars.
local function OpensOnEdit()
    local spec = Page.targetSpec
    return spec and Unopened(spec) and Page.ForeignSpec() and spec or nil
end
-- One list gesture: decode, edit, prune, one history entry. `edit` returns
-- the history label to commit, true when nothing changes, or false and why.
local function EditLists(edit)
    local spec, err = Ready()
    if not spec then return false, err end
    local lists = CDM.Codec.DecodeLists(P.Get(ID, "listsData"))
    local spells = OpensOnEdit() and OpenGroup(lists, spec) or nil
    local label, reason = edit(lists, spec)
    if type(label) ~= "string" then return label == true, reason end
    Prune(lists, spec)
    return Page.Commit(label, lists, spells)
end

-- A tracked equipment slot and Blizzard's cooldown record name the same
-- item. Keep one selectable entry and remove both names in one gesture.
local function EquipmentKeys(key)
    local kind, names = CDM.EntryKind(key), ItemNames(key)
    if names or kind ~= "e" and kind ~= "b" then return names end
    local rows = Page.Catalog(FAMILY.COOLDOWN) or EMPTY
    local equip = kind == "e" and CDM.EntryID(key) or nil
    if not equip then
        for _, row in ipairs(rows) do
            if EntryKey(row) == key then
                equip = Page.Plain(row.equipSlot)
                break
            end
        end
    end
    if type(equip) ~= "number" then return end
    local aliases = { [key] = true, ["e" .. equip] = true }
    for _, row in ipairs(rows) do
        local alias = EntryKey(row)
        if alias and Page.Plain(row.equipSlot) == equip then aliases[alias] = true end
    end
    return aliases
end

-- Remove alternate identities while preserving an insertion point.
local function StripAliases(list, aliases, keep, index)
    local first, removed = nil, 0
    for i = #list, 1, -1 do
        if list[i] ~= keep and aliases[list[i]] then
            table.remove(list, i)
            first, removed = i, removed + 1
            if index and i < index then index = index - 1 end
        end
    end
    return first, removed, index
end

local function UnclaimAliases(lists, spec, aliases, keep)
    for key in pairs(aliases) do Unclaim(lists, spec, key, keep) end
end

function Page.AddEntry(slot, key, family)
    return EditLists(function(lists, spec)
        if not CDM.ValidEntryKey(key) then return false, "Invalid spell or item." end
        if KEYS[slot].shareContents and P.Get(ID, KEYS[slot].shareContents) and CDM.EntryKind(key) == "b" then
            return false, "Shared groups take explicit IDs; add this spell by name or ID."
        end
        local wrong = WrongFamily(family, slot)
        if wrong then return false, wrong end
        local hidden = lists.hidden[spec]
        local list = Materialize(lists, spec, slot)
        local aliases = EquipmentKeys(key)
        local insertAt = aliases and StripAliases(list, aliases, key)
        if IndexOf(list, key) and not insertAt and not (hidden and hidden[key]) then return true end
        if not IndexOf(list, key) then
            if #list >= CDM.LIMITS.entries then return false, "This bar is full." end
            table.insert(list, insertAt or #list + 1, key)
        end
        if aliases then
            UnclaimAliases(lists, spec, aliases, slot)
        else
            Unclaim(lists, spec, key, slot)
        end
        return "Add to cooldown bar"
    end)
end

-- A spell group (the picker's group rows) in one history entry: the keys the
-- bar does not hold yet join its end, each leaving its old bar (one home per
-- entry); the rest stay where they are. A full bar takes none of them.
-- Returns true and how many joined.
function Page.AddGroup(slot, keys, family)
    local added = 0
    local ok, reason = EditLists(function(lists, spec)
        local wrong = WrongFamily(family or FAMILY.COOLDOWN, slot)
        if wrong then return false, wrong end
        local hidden = lists.hidden[spec]
        local list = Materialize(lists, spec, slot)
        for i = 1, #keys do
            local key = keys[i]
            if not CDM.ValidEntryKey(key) then return false, "Invalid spell or item." end
            local listed = IndexOf(list, key)
            if not listed or hidden and hidden[key] then
                if not listed then
                    if #list >= CDM.LIMITS.entries then return false, "This bar is full." end
                    list[#list + 1] = key
                end
                Unclaim(lists, spec, key, slot)
                added = added + 1
            end
        end
        return added > 0 and "Add to cooldown bar" or true
    end)
    return ok, ok and added or reason
end


function Page.ShowsShamanSetup()
    if not P.Suite.Client.isForever then return false end
    local _, class = UnitClass("player")
    return Page.Public(class) and class == "SHAMAN"
end

local function SetupPlaced(lists, spec)
    local placed = {}
    for key in pairs(lists.hidden[spec] or EMPTY) do placed[key] = true end
    for _, info in ipairs(SLOTS) do
        local slot = info.key
        local own = ListSlots(lists, spec, slot)
        for _, key in ipairs(own and own[slot] or EMPTY) do placed[key] = true end
        for _, row in ipairs(S.CooldownManagerBarEntries(slot, true) or EMPTY) do
            local key = EntryKey(row)
            if key then placed[key] = true end
            for alias in pairs(row.starterAuraKeys or EMPTY) do placed[alias] = true end
        end
    end
    return placed
end

local function SetupEntries(lists, spec, slot, choices, placed)
    if not choices or #choices == 0 or not Page.IsOn(slot) then return end
    local list, old, added
    for _, key in ipairs(choices) do
        if not placed[key] then
            if not list then list, old = BarList(lists, spec, slot) end
            if #list >= CDM.LIMITS.entries then break end
            list[#list + 1] = key
            Unclaim(lists, spec, key, slot)
            placed[key] = true
            added = added or {}
            added[#added + 1] = key
        end
    end
    if added then StoreList(lists, spec, slot, list, old) end
    return added
end

local function SetupPlan(spec)
    local groups = S.CooldownManagerGroupKeys
    local cd = groups(false, FAMILY.COOLDOWN, true) or EMPTY
    local aura = groups(false, FAMILY.AURA, true) or EMPTY
    local needs = { { "ess", cd.shamanCooldowns }, { "buf", aura.shamanBuffs }, { "buf", aura.shamanDebuffs } }
    local count = GetNumTotemSlots()
    if P.Suite.Finite(count) and count >= 1 then
        local totems = {}
        for i = 1, math.min(count, CDM.TOTEM_SLOTS) do totems[i] = "t" .. i end
        needs[#needs + 1] = { "uti", totems }
    end
    local lists = CDM.Codec.DecodeLists(P.Get(ID, "listsData"))
    local spells = CDM.Codec.DecodeSpells(P.Get(ID, "spellsData"))
    local placed, rows = SetupPlaced(lists, spec), {}
    for _, need in ipairs(needs) do
        local added = SetupEntries(lists, spec, need[1], need[2], placed)
        if added then rows[#rows + 1] = { slot = need[1], keys = added } end
    end
    local fields = SpellEditMap(spells, true)
    for _, row in ipairs(rows) do
        for _, key in ipairs(row.keys) do
            local kind, id = CDM.EntryKind(key), CDM.EntryID(key)
            if fields[key] == nil then
                if kind == "t" and id == WATER_TOTEM_SLOT then
                    fields[key] = { totemPulse = true }
                elseif kind == "t" and (id == AIR_TOTEM_SLOT or id == EARTH_TOTEM_SLOT) then
                    fields[key] = { totemCoverage = true }
                elseif key == "a408505" then
                    fields[key] = { stackGlow = 5 }
                end
            end
        end
    end
    Prune(lists, spec)
    return lists, spells, rows
end

local function Outline(plan)
    local byKey, lines = {}, {}
    for _, family in ipairs({ FAMILY.COOLDOWN, FAMILY.AURA }) do
        for _, row in ipairs(Page.Catalog(family) or EMPTY) do
            local key, name = EntryKey(row), P.Suite.PublicText(row.name)
            if key and name then byKey[key] = name end
        end
    end
    for _, row in ipairs(plan) do
        local names = {}
        for _, key in ipairs(row.keys) do
            local kind = CDM.EntryKind(key)
            local name = byKey[key]
            if not name and kind == "t" then name = P.Suite.PublicText(S.CooldownManagerSlotLabel(key)) end
            if not name and kind ~= "b" then name = C_Spell.GetSpellName(CDM.EntryID(key)) end
            names[#names + 1] = P.Suite.PublicText(name) or key
        end
        lines[#lines + 1] = Page.BarName(row.slot) .. " — " .. table.concat(names, ", ")
    end
    return table.concat(lines, "\n\n")
end

function Page.OpenShamanSetup()
    local spec, reason = Ready()
    if not spec then return Page.Fail(reason) end
    if Page.ForeignSpec() or not Page.ShowsShamanSetup() or not S.CooldownManagerGroupKeys then return end
    local lists, spells, rows = SetupPlan(spec)
    if #rows == 0 then return Page.Note(Tr("Your enabled bars already have these entries or are full.")) end
    local presetText = Outline(rows)
    local config = S.Config(ID)
    local oldLists, oldSpells = P.Get(ID, "listsData"), P.Get(ID, "spellsData")
    P.Confirm("suite.cdm.shaman", Tr("Add these entries to your existing bars?") .. "\n\n" .. presetText, function()
        if P.Combat() or Page.ForeignSpec() or Page.EditorBlocked() then return Page.Fail(COMBAT) end
        if S.Config(ID) ~= config or Page.Spec() ~= spec or oldLists ~= P.Get(ID, "listsData") or oldSpells ~= P.Get(ID, "spellsData") then
            return Page.Fail("Your bars changed. Review the setup again.")
        end
        for _, row in ipairs(rows) do
            if not Page.IsOn(row.slot) then return Page.Fail("Your bars changed. Review the setup again.") end
        end
        local ok, why = Page.WithUndo(Tr("Shaman starter entries added."), { "listsData", "spellsData" }, function()
            return Page.Commit("Shaman starter setup", lists, spells)
        end)
        if not ok then Page.Fail(why) end
        return ok
    end, Tr("Add"), Tr("Cancel"))
end

-- Built-in bars refill from Blizzard's list and the Suite's spec defaults, so
-- an entry removed there is hidden for this specialization. Elsewhere it only
-- leaves the list (a Blizzard entry then returns to its own bar).
function Page.RemoveEntry(slot, key)
    return EditLists(function(lists, spec)
        local slots = ListSlots(lists, spec, slot)
        local list = slots and slots[slot]
        local aliases = EquipmentKeys(key)
        local removed = aliases or { [key] = true }
        local at
        for i = list and #list or 0, 1, -1 do
            if removed[list[i]] then
                table.remove(list, i)
                at = i
            end
        end
        local default = slot == "ess"
        if slot == "uti" and CDM.EntryKind(key) == "s" then
            -- Overflow also shows spells here that another cooldown bar lists.
            local owner = Page.WhereIs(key)
            default = not owner or Page.Family(owner) ~= FAMILY.COOLDOWN
        end
        -- Both names must stay hidden when the built-in list fills again.
        local info = Page.SlotInfo(slot)
        if not info.custom and (aliases or CDM.EntryKind(key) == "b" or info.preset
            or not at and default and SpecDefaults(spec)) then
            local hidden = lists.hidden[spec] or {}
            local count = 0
            for _ in pairs(hidden) do count = count + 1 end
            for alias in pairs(removed) do if not hidden[alias] then count = count + 1 end end
            if count > CDM.LIMITS.hidden then return false, "Too many removed spells." end
            for alias in pairs(removed) do hidden[alias] = true end
            lists.hidden[spec] = hidden
        elseif not at then
            return false, "It is not on this bar."
        end
        return "Remove from cooldown bar"
    end)
end

-- Moves (or reorders) an entry so it sits before `beforeKey` on `slot`, or last.
function Page.MoveEntry(key, slot, beforeKey, family)
    return EditLists(function(lists, spec)
        if not CDM.ValidEntryKey(key) then return false, "Invalid spell or item." end
        key, beforeKey = ListedName(lists, spec, key), ListedName(lists, spec, beforeKey)
        if KEYS[slot].shareContents and P.Get(ID, KEYS[slot].shareContents) and CDM.EntryKind(key) == "b" then
            return false, "Shared groups take explicit IDs; add this spell by name or ID."
        end
        local wrong = WrongFamily(family, slot)
        if wrong then return false, wrong end
        local aliases = EquipmentKeys(key)
        if beforeKey == key and not aliases then return true end
        local list = Materialize(lists, spec, slot)
        local at = IndexOf(list, key)
        local anchor = beforeKey and IndexOf(list, beforeKey) or #list + 1
        aliases = aliases or { [key] = true }
        local _, removed, index = StripAliases(list, aliases, nil, anchor)
        if #list >= CDM.LIMITS.entries then return false, "This bar is full." end
        local hidden = lists.hidden[spec]
        if at and removed == 1 and index == at and not (hidden and hidden[key]) then return true end
        table.insert(list, index, key)
        UnclaimAliases(lists, spec, aliases, slot)
        return at and "Reorder cooldown bar" or "Move to another bar"
    end)
end

-- What dropping a bar's own list does: the Suite profile restores its spec
-- defaults; with it off, built-ins follow the active Blizzard layout.
function Page.ClearLabel(slot)
    local info = Page.SlotInfo(slot)
    if info.custom then return "Remove all spells" end
    if SpecDefaults((Page.Spec())) then
        if slot == "ess" then return "Restore raid essentials" end
        if slot == "uti" or slot == "buf" or slot == "bar" then return "Restore spec defaults" end
    end
    return info.preset == "defensives" and "Restore default spells" or "Reset to Blizzard's list"
end
function Page.ClearList(slot)
    return EditLists(function(lists, spec)
        local slots = ListSlots(lists, spec, slot)
        local replace = lists.replace and lists.replace[spec]
        if not (slots and slots[slot]) and not (replace and replace[slot]) then return true end
        if slots then slots[slot] = nil end
        if replace then replace[slot] = nil end
        return Page.ClearLabel(slot)
    end)
end

-- Transfer the active Blizzard CDM order and category assignments for the
-- current specialization. Other specs and Suite custom/defensive bars stay as
-- they are. A complete selection is marked so new Blizzard entries do not
-- silently append after import; the user can restore a Suite spec default later.
function Page.ImportBlizzard(pasted)
    if Page.ForeignSpec() then return false, "Log into this specialization to import its Blizzard layout." end
    local spec, err = Ready()
    if not spec then return false, err end
    local bars = pasted
    if not bars then
        local snapshot = S.CooldownManagerBlizzardSnapshot
        if not snapshot then return false, "Blizzard's cooldown list is not ready yet." end
        local reason
        bars, reason = snapshot()
        if not bars then return false, reason end
    end
    local lists = CDM.Codec.DecodeLists(P.Get(ID, "listsData"))
    local slots = lists.specs[spec] or {}
    local reserved = {}
    local imported = {}
    for slot, list in pairs(slots) do
        if slot == "def" or (type(slot) == "string" and slot:match("^c[1-6]$")) then
            for i = 1, #list do reserved[list[i]] = true end
        end
    end
    local replace = lists.replace[spec] or {}
    for _, slot in ipairs({ "ess", "uti", "buf", "bar", "ext" }) do
        local source = bars[slot] or EMPTY
        local list = {}
        for i = 1, #source do
            local key = source[i]
            if not reserved[key] then
                list[#list + 1] = key
                imported[key] = true
            end
        end
        if #list > CDM.LIMITS.entries then return false, "Blizzard's list has too many entries for one bar." end
        slots[slot], replace[slot] = list, true
    end
    lists.specs[spec], lists.replace[spec] = slots, replace
    -- Blizzard's active layout is authoritative for copied entries. Keep
    -- removals of Suite-only entries and custom/defensive bar entries.
    local hidden = lists.hidden[spec]
    if hidden then
        for key in pairs(imported) do hidden[key] = nil end
    end
    Prune(lists, spec)
    return Page.Commit("Import Blizzard cooldown layout", lists)
end
function Page.RestoreHidden()
    return EditLists(function(lists, spec)
        if not lists.hidden[spec] then return true end
        lists.hidden[spec] = nil
        return "Show removed spells"
    end)
end
-- Puts key on bar `slot` of specialization `spec`, its one home there. A
-- full bar takes nothing, and the entry stays on its old bar. True when added;
-- opened: also when it came with the group's first copy (OpenGroup).
local function CopyEntry(lists, spec, slot, key, opened)
    local slots = lists.specs[spec] or {}
    lists.specs[spec] = slots
    local list = slots[slot]
    if not list and (slot == "def" or SpecDefaults(spec)
        and (slot == "ess" or slot == "uti" or slot == "buf" or slot == "bar")) then
        list = { inherit = true }
    end
    list = list or {}
    slots[slot] = list
    local present = IndexOf(list, key)
    if not present and #list >= CDM.LIMITS.entries then return false, "full" end
    Unclaim(lists, spec, key, slot, true)
    if present then
        local stored = opened and Page.ListsView().specs[spec]
        return opened ~= nil and not IndexOf(stored and stored[slot], key)
    end
    list[#list + 1] = key
    return true
end
-- Custom entries only: Blizzard entries follow each specialization's own list.
function Page.CopyToSpecs(slot, key)
    local spec, err = Ready()
    if not spec then return false, err end
    if CDM.EntryKind(key) == "b" then return false, "Blizzard entries follow each specialization's own list." end
    -- A shared group's one list already applies to every specialization;
    -- its per-specialization lists are unused and other bars keep theirs.
    if KEYS[slot].shareContents and P.Get(ID, KEYS[slot].shareContents) then return true, 0 end
    local lists, spells = CDM.Codec.DecodeLists(P.Get(ID, "listsData")), nil
    local changed, refused = 0, nil
    for _, other in ipairs(Page.ClassSpecs({})) do
        if other ~= spec then
            spells = OpenGroup(lists, other, spells)
            local added, reason = CopyEntry(lists, other, slot, key, spells)
            if added then changed = changed + 1 end
            refused = refused or reason
            Prune(lists, other)
        end
    end
    if changed == 0 and refused then return false, refused == "full" and "This bar is full." or refused end
    if changed == 0 then return true, 0 end
    local ok, reason = Page.Commit("Copy to all specializations", lists, spells)
    return ok, ok and changed or reason
end
-- Every spell and item the player added to the bar goes to the same bar in
-- the other specializations, in its order, as one history entry. Returns
-- true plus the number of entries added and of specializations changed.
function Page.CopyListToSpecs(slot)
    local spec, err = Ready()
    if not spec then return false, err end
    if KEYS[slot].shareContents and P.Get(ID, KEYS[slot].shareContents) then return true, 0, 0 end
    local lists, spells = CDM.Codec.DecodeLists(P.Get(ID, "listsData")), nil
    local source = Page.ListsView().specs[spec]
    local own, keys = source and source[slot], {}
    for i = 1, own and #own or 0 do
        if CDM.EntryKind(own[i]) ~= "b" then keys[#keys + 1] = own[i] end
    end
    if #keys == 0 then return false, "This bar has no spells or items you added." end
    local added, specs, skipped = 0, 0, 0
    for _, other in ipairs(Page.ClassSpecs({})) do
        if other ~= spec then
            local before, full = added, false
            spells = OpenGroup(lists, other, spells)
            for i = 1, #keys do
                local copied, reason = CopyEntry(lists, other, slot, keys[i], spells)
                if copied then added = added + 1 end
                if reason == "full" then full = true end
            end
            if added > before then specs = specs + 1 end
            if full then skipped = skipped + 1 end
            Prune(lists, other)
        end
    end
    if added == 0 and skipped > 0 then return false, "This bar is full." end
    if added == 0 then return true, 0, 0 end
    local ok, reason = Page.Commit("Copy bar to all specializations", lists, spells)
    if not ok then return false, reason end
    return true, added, specs, skipped
end

-- Off (0) is stored where a cleared field would fall back to an on value: in
-- a specialization's choices and over a Suite choice (CDM.SPEC_SPELLS).
function Page.StoresOff(key, field)
    if Page.spellSpecScope then return true end
    local suite = CDM.SPEC_SPELLS[CDM.BaseSpec(Page.Spec())]
    return suite ~= nil and suite[key] ~= nil and suite[key][field] ~= nil
end
Page.SpellEditMap, Page.CopyEntry = SpellEditMap, CopyEntry
-- The stored spell choices to edit, and the lists to store with them when the
-- edit opens a talent group.
local function EditSpells()
    local spells = CDM.Codec.DecodeSpells(P.Get(ID, "spellsData"))
    local spec = Page.spellSpecScope and OpensOnEdit()
    if not spec then return spells end
    local lists = CDM.Codec.DecodeLists(P.Get(ID, "listsData"))
    return spells, CDM.SeedGroup(lists, spells, spec) and lists or nil
end
Page.EditSpells = EditSpells
function Page.SetSpellField(key, field, value)
    if P.Combat() then return false, COMBAT end
    local valid = CDM.SPELL_FIELDS[field]
    if not CDM.ValidEntryKey(key) or not valid or (value ~= nil and not valid(value)) then return false, "Invalid value." end
    local spells, lists = EditSpells()
    local map = SpellEditMap(spells, value ~= nil)
    if not map then return value == nil, "Your specialization is not known yet." end
    local fields = map[key]
    if value == nil then
        if not fields or fields[field] == nil then return true end
        fields[field] = nil
        if next(fields) == nil then map[key] = nil end
    else
        if fields and fields[field] == value and not lists then return true end
        if not fields then
            local count = 0
            for _ in pairs(map) do count = count + 1 end
            if count >= CDM.LIMITS.spells then return false, "Too many spell choices." end
            fields = {}
            map[key] = fields
        end
        fields[field] = value
    end
    return Page.Commit("Spell option", lists, spells)
end
function Page.ResetSpell(key)
    if P.Combat() then return false, COMBAT end
    local spells, lists = EditSpells()
    local map = SpellEditMap(spells)
    if not map or not map[key] then return true end
    map[key] = nil
    return Page.Commit("Reset this spell", lists, spells)
end
-- A popover row that edits two fields resets both in one history entry.
function Page.ClearSpellFields(key, names)
    if P.Combat() then return false, COMBAT end
    local spells, lists = EditSpells()
    local map = SpellEditMap(spells)
    local fields = map and map[key]
    if not fields then return true end
    local changed = false
    for i = 1, #names do
        if fields[names[i]] ~= nil then fields[names[i]], changed = nil, true end
    end
    if not changed then return true end
    if next(fields) == nil then map[key] = nil end
    return Page.Commit("Spell option", lists, spells)
end
