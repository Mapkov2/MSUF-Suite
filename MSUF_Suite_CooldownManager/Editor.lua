local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Isolated options data for an inactive specialization. No runtime state,
-- spellbook knowledge or equipment of the current character is substituted.
local CDM = NS.CDM
local Editor = {}
C.Editor = Editor
local EMPTY, Public = C.EMPTY, S.Public
local function Plain(value) if Public(value) then return value end end
local function Number(value)
    value = Plain(value)
    if type(value) == "number" and value > 0 and value < 2147483648 and value == math.floor(value) then return value end
end
local function Text(value)
    value = Plain(value)
    if type(value) == "string" and #value <= 240 then return value end
end

-- Remember replaces the whole spec. Share only identical cold observations
-- and detach them before handing their original linked list to an editor.
-- The temporary key index dies after load. The markers never keep rows alive.
local shared
do
    local function PlainTable(value)
        if not Public(value) or type(value) ~= "table" then return end
        local mt = getmetatable(value)
        if not Public(mt) then return end
        if mt == nil then return value end
    end

    local function ValidLinks(ids, size)
        local index = next(ids)
        while Public(index) do
            if index == nil then return true end
            if not Number(index) or index > size then return false end
            index = next(ids, index)
        end
    end

    local fields = { key = "string", name = "string", slot = "string", texture = "number", spell = "number",
        override = "number", family = "number", equipSlot = "number", spellCategory = "number",
        tail = "boolean", known = "boolean", hasAura = "boolean", linked = "table" }
    local function SameRow(a, b)
        -- Compare the whole schema, distinguishing absence from explicit false.
        -- Reject unknown fields on either side, including extra linked keys.
        local count = 0
        local field, value = next(a)
        while Public(field) do
            if field == nil then break end
            if not Public(value) or fields[field] ~= type(value) then return false end
            if field ~= "linked" then
                local other = b[field]
                if not Public(other) then return false end
                if value ~= other then return false end
                if type(value) == "number" and not (value > 0 and value < 2147483648 and value == math.floor(value)) then return false end
                if type(value) == "string" and #value > 240 then return false end
            end
            count = count + 1
            field, value = next(a, field)
        end
        if not Public(field) then return false end
        field = next(b)
        while Public(field) do
            if field == nil then break end
            count = count - 1
            if count < 0 then return false end
            field = next(b, field)
        end
        if not Public(field) or count ~= 0 then return false end
        local left, right = PlainTable(a.linked), PlainTable(b.linked)
        if not left or not right then return false end
        local size = #left
        -- The native reader below captures at most 32 linked spells.
        -- Leave larger or nonstandard arrays exactly as they arrived.
        if size > 32 or size ~= #right then return false end
        for i = 1, size do
            local id = Number(left[i])
            if not id or id ~= Number(right[i]) then return false end
        end
        return ValidLinks(left, size) and ValidLinks(right, size)
    end
    local function MarkShared(value)
        shared = shared or setmetatable({}, { __mode = "k" })
        shared[value] = true
    end
    local function FindMatch(pool, sig, item, same)
        local bucket = pool[sig]
        if not bucket then
            pool[sig] = { item }
            return nil
        end
        for i = 1, #bucket do if same(bucket[i], item) then return bucket[i] end end
        bucket[#bucket + 1] = item
    end
    local function SameSeq(a, b)
        local n = #a
        if n ~= #b then return false end
        for i = 1, n do if a[i] ~= b[i] then return false end end
        return true
    end
    local function SameMap(a, b)
        local n = 0
        for k, v in pairs(a) do
            if b[k] ~= v then return false end
            n = n + 1
        end
        for _ in pairs(b) do n = n - 1 end
        return n == 0
    end
    local function SameSpec(a, b)
        if a.foreverBuild ~= b.foreverBuild or a.defaults ~= b.defaults
            or a.knownSpells ~= b.knownSpells or a.presetBases ~= b.presetBases then return false end
        return SameSeq(a, b)
    end
    local function ShareLinked(linkedSeen, row)
        local ids = PlainTable(row.linked)
        if not ids then return end
        local size = #ids
        if size > 32 or not ValidLinks(ids, size) then return end
        local parts = {}
        for i = 1, size do
            local id = Number(ids[i])
            if not id then return end
            parts[i] = id
        end
        local old = FindMatch(linkedSeen, table.concat(parts, ","), ids, SameSeq)
        if old then
            MarkShared(old)
            row.linked = old
        end
    end
    local function ShareRow(seen, linkedSeen, rows, i)
        local row = PlainTable(rows[i])
        if not row then return end
        local key, family, slot = Plain(row.key), Plain(row.family), row.slot
        if not CDM.ValidEntryKey(key) or (family ~= 1 and family ~= 2) or not Public(slot) then return end
        if slot ~= nil and (type(slot) ~= "string" or not CDM.SLOT_INDEX[slot]) then return end
        local old = seen[key]
        if not old then
            ShareLinked(linkedSeen, row)
            seen[key] = row
        elseif SameRow(old, row) then
            MarkShared(old)
            rows[i] = old
        else
            ShareLinked(linkedSeen, row)
        end
    end
    local function ShareFlatMap(pool, tbl, kind, budget)
        if not PlainTable(tbl) then return tbl end
        local keys, k, v = {}, next(tbl)
        while Public(k) do
            if k == nil then break end
            budget.rem = budget.rem - 1
            if budget.rem < 0 or not Number(k) or not Public(v) then return tbl end
            if (kind == "bool" and type(v) ~= "boolean") or (kind == "num" and not Number(v)) then return tbl end
            keys[#keys + 1] = k
            k, v = next(tbl, k)
        end
        if not Public(k) then return tbl end
        table.sort(keys)
        local parts = {}
        for i = 1, #keys do parts[i] = keys[i] .. "=" .. tostring(tbl[keys[i]]) end
        return FindMatch(pool, table.concat(parts, ","), tbl, SameMap) or tbl
    end
    local function ShareDefaults(barPool, defPool, defaults, budget)
        if not PlainTable(defaults) then return defaults end
        local slots, slotSigs, slot, list = {}, {}, next(defaults)
        while Public(slot) do
            if slot == nil then break end
            if type(slot) ~= "string" or not CDM.SLOT_INDEX[slot] or not PlainTable(list) or #list > 600 then return defaults end
            local size = #list
            if not ValidLinks(list, size) then return defaults end
            local keys = {}
            for i = 1, size do
                budget.rem = budget.rem - 1
                local entry = Plain(list[i])
                if budget.rem < 0 or not CDM.ValidEntryKey(entry) then return defaults end
                keys[i] = entry
            end
            local bsig = table.concat(keys, ",")
            defaults[slot] = FindMatch(barPool, bsig, list, SameSeq) or list
            slots[#slots + 1], slotSigs[slot] = slot, bsig
            slot, list = next(defaults, slot)
        end
        if not Public(slot) then return defaults end
        table.sort(slots)
        local parts = {}
        for i = 1, #slots do parts[i] = slots[i] .. ":" .. slotSigs[slots[i]] end
        return FindMatch(defPool, table.concat(parts, "|"), defaults, SameMap) or defaults
    end
    local function ShareSpecTable(specPool, rowIds, rows, size)
        local k, count = next(rows), 0
        while Public(k) do
            if k == nil then break end
            if type(k) == "number" then
                if not Number(k) or k > size then return rows end
                count = count + 1
            elseif k ~= "foreverBuild" and k ~= "defaults" and k ~= "knownSpells" and k ~= "presetBases" then return rows end
            k = next(rows, k)
        end
        if not Public(k) or count ~= size then return rows end
        if not Public(rows.foreverBuild) or not Public(rows.defaults)
            or not Public(rows.knownSpells) or not Public(rows.presetBases) then return rows end
        local build = rows.foreverBuild
        if build ~= nil and type(build) ~= "string" then return rows end
        local parts = { build ~= nil and ("s:" .. build) or "n", tostring(rows.defaults),
            tostring(rows.knownSpells), tostring(rows.presetBases) }
        for i = 1, size do
            local row = Plain(rows[i])
            if row == nil then return rows end
            local id = rowIds[row]
            if not id then
                id = rowIds.n + 1
                rowIds.n, rowIds[row] = id, id
            end
            parts[4 + i] = id
        end
        local old = FindMatch(specPool, table.concat(parts, ","), rows, SameSpec)
        if old then MarkShared(old) return old end
        return rows
    end
    local function ShareCatalog(all)
        local seen, linkedSeen, barPool, defPool = {}, {}, {}, {}
        local knownPool, basePool, specPool, rowIds = {}, {}, {}, { n = 0 }
        local budget, containers = { rem = 16384 }, 256
        local profile, mine = next(all)
        while Public(profile) do
            if profile == nil then break end
            containers = containers - 1
            if containers < 0 then return end
            if type(profile) == "string" and PlainTable(mine) then
                local spec, rows = next(mine)
                while Public(spec) do
                    if spec == nil then break end
                    containers = containers - 1
                    if containers < 0 then return end
                    if Number(spec) and PlainTable(rows) and #rows <= 600 then
                        local size = #rows
                        for i = 1, size do
                            budget.rem = budget.rem - 1
                            if budget.rem < 0 then return end
                            ShareRow(seen, linkedSeen, rows, i)
                        end
                        if Public(rows.defaults) and rows.defaults ~= nil then
                            rows.defaults = ShareDefaults(barPool, defPool, rows.defaults, budget)
                        end
                        if Public(rows.knownSpells) and rows.knownSpells ~= nil then
                            rows.knownSpells = ShareFlatMap(knownPool, rows.knownSpells, "bool", budget)
                        end
                        if Public(rows.presetBases) and rows.presetBases ~= nil then
                            rows.presetBases = ShareFlatMap(basePool, rows.presetBases, "num", budget)
                        end
                        if budget.rem < 0 then return end
                        mine[spec] = ShareSpecTable(specPool, rowIds, rows, size)
                    end
                    spec, rows = next(mine, spec)
                end
            end
            profile, mine = next(all, profile)
        end
    end
    local root = PlainTable(NS.RootDB)
    local all = root and PlainTable(root.cdmEditorCatalog)
    if all and not NS.InCombat() then ShareCatalog(all) end
end

-- Metadata only, separate from profile settings and undo. Capture while the
-- options page asks for data, never from a cooldown or combat event.
local rememberedProfile, rememberedSpec, rememberedGeneration, rememberedBuild
function Editor.Remember()
    local root = NS.RootDB
    local spec = C.state.specID
    local profile = NS.Database and NS.Database.GetActiveProfileName()
    if not root or not spec or not profile or NS.InCombat() then return end
    local generation = C.Catalog.generation
    if rememberedProfile == profile and rememberedSpec == spec and rememberedGeneration == generation
        and rememberedBuild == C.state.foreverBuild then return end
    rememberedProfile, rememberedSpec, rememberedGeneration = profile, spec, generation
    rememberedBuild = C.state.foreverBuild
    local rows = { foreverBuild = rememberedBuild }
    for i = 1, math.min(#C.Catalog.order, 600) do
        local rec = C.Catalog.records[C.Catalog.order[i]]
        if rec and CDM.ValidEntryKey(rec.key) and C.Catalog.Exists(rec) then
            rows[#rows + 1] = { key = rec.key, name = Text(C.Catalog.RecordName(rec)), texture = Number(C.Catalog.RecordTexture(rec)),
                spell = Number(rec.spell), override = Number(rec.override), family = rec.family, slot = rec.bar,
                tail = C.Catalog.TAIL[rec.category] == true, known = rec.known == true, equipSlot = Number(rec.equipSlot),
                spellCategory = Number(rec.spellCategory), hasAura = rec.hasAura == true, linked = {} }
            local copy = rows[#rows].linked
            for j = 1, #(rec.linked or EMPTY) do
                local id = Number(rec.linked[j])
                if id then copy[#copy + 1] = id end
            end
        end
    end
    if #rows == 0 then return end
    rows.defaults, rows.knownSpells = {}, {}
    for slot, list in pairs(C.Catalog.defaultByBar) do
        local copy = {}
        for i = 1, #list do if CDM.ValidEntryKey(list[i]) then copy[#copy + 1] = list[i] end end
        rows.defaults[slot] = copy
    end
    local _, _, classID = UnitClass("player")
    local base = CDM.BaseSpec(spec)
    local presets = { C.Presets.RaidEssentials(base, rememberedBuild) or EMPTY, C.Presets.Defensives(classID),
        C.Presets.RACIALS, C.Presets.UTILITY[base] or EMPTY }
    for _, ids in ipairs(presets) do
        for i = 1, #ids do
            local id = ids[i]
            local spell = C.EntryFill.KeySpell(id)
            rows.knownSpells[id] = C.EntryFill.Known(spell) == true
            if spell ~= id then
                rows.presetBases = rows.presetBases or {}
                rows.presetBases[id] = spell
            end
        end
    end
    root.cdmEditorCatalog = root.cdmEditorCatalog or {}
    local mine = root.cdmEditorCatalog[profile] or {}
    root.cdmEditorCatalog[profile] = mine
    mine[spec] = rows
end

local function Describe(key, family, saved, info)
    local kind, id = CDM.EntryKind(key), CDM.EntryID(key)
    local spell, base, override, linked, texture, name, hasAura, category
    local equip = kind == "e" and id or nil
    saved = type(saved) == "table" and saved or EMPTY
    if kind == "b" and saved ~= EMPTY then
        -- Saved absence of an override, linked spell or aura belongs to this spec too.
        base, override = Number(saved.spell), Number(saved.override)
        spell = override or base
        equip = Number(saved.equipSlot)
        name, texture = Text(saved.name), Number(saved.texture) or C.Const.CATEGORY_ICONS[saved.spellCategory]
    elseif kind == "b" then
        info = info or Plain(C_CooldownViewer.GetCooldownViewerCooldownInfo(id))
        if type(info) == "table" then
            base, override = Number(info.spellID), Number(info.overrideSpellID)
            spell = override or base
            local ids = Plain(info.linkedSpellIDs)
            if type(ids) == "table" then
                linked = {}
                for i = 1, math.min(#ids, 32) do
                    local value = Number(ids[i])
                    if value then linked[#linked + 1] = value end
                end
            end
            hasAura, category, equip = Plain(info.hasAura) == true, Number(info.spellCategoryID), Number(info.equipSlot)
            -- Potions and healthstones have no spell, only Blizzard's category.
            if category and not spell then
                name, texture = C.Catalog.RecordName({ spellCategory = category }), C.Const.CATEGORY_ICONS[category]
            end
        end
    elseif kind == "a" and CDM.AURA_GROUPS[id] then
        -- A group's own name; its icon is the first source this client knows.
        local group = CDM.AURA_GROUPS[id]
        name = S.Text(group.name)
        for i = 1, #group.ids do
            texture = texture or Number(C_Spell.GetSpellTexture(group.ids[i]))
        end
    elseif kind == "s" or CDM.IsAuraKey(key) then
        spell = id
    elseif kind == "i" then
        name, texture = Text(C.Catalog.ItemName(id)), Number(C_Item.GetItemIconByID(id))
    elseif kind == "t" then
        name, texture = C.EntryFill.TotemLabel(id), C.EntryFill.TOTEM_ICON
    elseif kind == "x" then
        name = S.Text("Empty space")
    end
    if spell then
        name, texture = name or Text(C_Spell.GetSpellName(spell)), texture or Number(C_Spell.GetSpellTexture(spell))
    end
    if equip then
        -- The slot itself: the item worn now is not this specialization's.
        name = name or (equip == 13 or equip == 14) and string.format(S.Text("Trinket slot %d"), equip - 12) or C.EntryFill.SlotLabel(equip)
        texture = texture or C.Catalog.SlotArt(equip)
    end
    name, texture = name or Text(saved.name), texture or Number(saved.texture)
    return { key = key, family = family, spell = spell or Number(saved.spell), base = Number(saved.spell) or base,
        override = Number(saved.override) or override, linked = type(saved.linked) == "table" and saved.linked or linked, name = name or key,
        texture = texture or C.Const.QUESTION_ICON, known = true, hasAura = hasAura or saved.hasAura == true, unavailable = name == nil,
        spellCategory = category, equipSlot = kind == "b" and equip or nil }
end

local CATEGORY = C.Catalog.BAR_OF
local function Add(context, key, slot, family, saved, info)
    -- Blizzard-hidden records have no slot but can belong to a Suite default.
    if not CDM.ValidEntryKey(key) or not (CDM.SLOT_INDEX[slot] or saved and slot == nil) then return end
    local row = context.records[key]
    if not row then
        row = Describe(key, family, saved, info)
        context.records[key] = row
        if row.unavailable and CDM.EntryKind(key) == "i" then
            context.missingItems = context.missingItems or {}
            context.missingItems[key] = CDM.EntryID(key)
        end
        context.order[#context.order + 1] = key
        row.slot = slot
        if saved then
            row.known, row.equipSlot = saved.known, Number(saved.equipSlot)
            row.tail, row.spellCategory = saved.tail == true, Number(saved.spellCategory)
        end
    end
    return row
end
-- Cached observations may predate the current guide. Reapply priority
-- moves to the observed records without rewriting the snapshot or user lists.
local function SavedDefaults(context, defaults)
    local guide = C.GuideProfiles[context.base]
    local original, moved = {}, {}
    if guide and guide.moves then
        for slot, list in pairs(defaults) do
            if CDM.SLOT_INDEX[slot] and type(list) == "table" then
                for i = 1, math.min(#list, 600) do
                    local key = Plain(list[i])
                    if context.records[key] then original[key] = slot end
                end
            end
        end
        for _, id in ipairs(guide.order or EMPTY) do
            local key, move = "b" .. id, guide.moves[id]
            local slot = move == nil and original[key] or CATEGORY[move]
            if context.records[key] and (slot or move) then
                moved[key] = true
                if slot then
                    local list = context.defaultByBar[slot] or {}
                    list[#list + 1] = key
                    context.defaultByBar[slot] = list
                end
            end
        end
    end
    for slot, list in pairs(defaults) do
        if CDM.SLOT_INDEX[slot] and type(list) == "table" then
            local copy = context.defaultByBar[slot] or {}
            for i = 1, math.min(#list, 600) do
                local key = Plain(list[i])
                if context.records[key] and not moved[key] then copy[#copy + 1] = key end
            end
            context.defaultByBar[slot] = copy
        end
    end
end
local function SavedCatalog(context)
    local root = NS.RootDB
    local all = root and root.cdmEditorCatalog
    local mine = type(all) == "table" and all[context.profile]
    -- A talent group never active yet shows what its specialization knew.
    local direct = type(mine) == "table" and Plain(mine[context.spec])
    local specKey = type(mine) == "table" and (direct ~= nil and context.spec or context.base)
    local rows = specKey and Plain(mine[specKey])
    if type(rows) ~= "table" then return end
    if shared and shared[rows] then
        rows = NS.CopyValue(rows)
        mine[specKey] = rows
    end
    for i = 1, math.min(#rows, 600) do
        local row = Plain(rows[i])
        local family = type(row) == "table" and Plain(row.family)
        if family == 1 or family == 2 then
            local slot = Plain(row.slot)
            local linked = Plain(row.linked)
            if shared and (shared[row] or (linked ~= nil and shared[linked])) then
                row = NS.CopyValue(row)
                rows[i] = row
            end
            Add(context, Plain(row.key), slot, family, row)
        end
    end
    context.observed = #context.order > 0
    context.foreverBuild = Text(rows.foreverBuild)
    context.knownSpells = type(rows.knownSpells) == "table" and rows.knownSpells or EMPTY
    context.presetBases = type(rows.presetBases) == "table" and rows.presetBases or EMPTY
    if type(rows.defaults) == "table" then SavedDefaults(context, rows.defaults) end
end
local function GuideCatalog(context)
    local guide = C.GuideProfiles[context.base]
    if not guide then return end
    local order, moves = guide.order or EMPTY, guide.moves or EMPTY
    for i = 1, math.min(#order, 600) do
        local id = order[i]
        local info = Plain(C_CooldownViewer.GetCooldownViewerCooldownInfo(id))
        if type(info) == "table" then
            local flags = Number(info.flags)
            local hidden = flags and math.floor(flags / 2) % 2 == 1
            local category = moves[id] or not hidden and Plain(info.category)
            local slot = CATEGORY[category]
            -- Includes GroupBuff, which also maps to the icon row.
            if slot then Add(context, "b" .. id, slot, (slot == "buf" or slot == "bar") and 2 or 1, nil, info) end
        end
    end
end
local function Preset(context, ids, slot, spellKey)
    if not ids then return end
    local bases = context.presetBases or EMPTY
    local list, seen = {}, {}
    context.presets[slot] = list
    for i = 1, #ids do
        local id = ids[i]
        local base = spellKey[id] and id or Number(bases[id]) or id
        local key = spellKey[base] or "s" .. base
        local row = Add(context, key, slot, 1)
        local known = Plain(context.knownSpells[id])
        local needsKnown = slot == "ext" or slot == "uti" and context.observed and not spellKey[base]
        if row and not row.unavailable and not seen[key] and (spellKey[base] or known ~= false)
            and (not needsKnown or known == true) then
            row.preset = true
            seen[key] = true
            list[#list + 1] = key
        end
    end
end
local function Defaults(context)
    SavedCatalog(context)
    if not context.observed then GuideCatalog(context) end
    context.catalogCount = #context.order
    context.catalogUnavailable = not context.observed and context.catalogCount == 0
    local spellKey = {}
    context.spellKey = spellKey
    for i = 1, #context.order do
        local row = context.records[context.order[i]]
        if not context.observed and row.slot ~= "ext" then
            local list = context.defaultByBar[row.slot]
            if not list then
                list = {}
                context.defaultByBar[row.slot] = list
            end
            list[#list + 1] = row.key
        end
    end
    C.Ranks.Index(spellKey, context.twins, context.records, context.order, context.lists.hidden[context.spec] or EMPTY, context.choices)
    local guide = C.GuideProfiles[context.base]
    if guide and guide.auras then
        local buffs = context.defaultByBar.buf or {}
        local count = C.AddPresetAuras(guide, buffs, context.records)
        for i = 1, count do Add(context, buffs[i], "buf", 2) end
        context.defaultByBar.buf = buffs
    end
    if context.config.raidEssentials ~= false then
        Preset(context, C.Presets.RaidEssentials(context.base, context.foreverBuild), "ess", spellKey)
        Preset(context, C.Presets.UTILITY[context.base], "uti", spellKey)
        if context.presets.ess then
            local defaults = context.defaultByBar
            defaults.uti = context.presets.uti or defaults.uti
            defaults.buf = C.PresetBuffs(context.base, context.foreverBuild, defaults.buf, context.records, {})
        end
    end
    Preset(context, C.Presets.Defensives(context.classID), "def", spellKey)
    -- A foreign character's race cannot be inferred from its class.
    Preset(context, C.Presets.RACIALS, "ext", spellKey)
end
-- Item/native healthstone aliases have one owner, as in Resolve.Canon.
-- Only saved knowledge may establish the learned native record.
local function Aliases(context)
    local covered = {}
    for i = 1, context.catalogCount do
        local row = context.records[context.order[i]]
        local category = row.spellCategory
        local old = category and covered[category]
        if context.observed and row.known == true and category
            and (not old or CDM.EntryID(row.key) < CDM.EntryID(old)) then covered[category] = row.key end
    end
    local extra = context.presets.ext or {}
    context.presets.ext = extra
    for i = #C.Presets.CONSUMABLES, 1, -1 do
        local item = C.Presets.CONSUMABLES[i]
        local key, native = "i" .. item.item, covered[item.category]
        if native then
            context.alias[key] = native
        else
            context.stand[item.category] = key
            Add(context, key, "ext", 1)
            if C.Presets.IncludeConsumable(item.category, context.base, context.raid ~= false) then
                table.insert(extra, 1, key)
            end
        end
    end
    for i = 1, context.catalogCount do
        local row = context.records[context.order[i]]
        local stand = row.known == false and row.spellCategory and context.stand[row.spellCategory]
        if stand then context.alias[row.key] = stand end
    end
end
local function Family(context, slot)
    local def = CDM.SLOTS[CDM.SLOT_INDEX[slot]]
    local kind = def.custom and context.config[CDM.KEYS[slot].kind] or def.kind
    return kind == CDM.KIND.COOLDOWN and 1 or 2
end
local function ListOf(context, def, defaultsOnly)
    local slot = def.key
    if def.custom and context.config[CDM.KEYS[slot].shareContents] then
        return context.lists.shared[slot] or EMPTY, true
    end
    local list = (context.lists.specs[context.spec] or EMPTY)[slot]
    if list and not (defaultsOnly and list.inherit) then return list, true end
    if slot == "ess" or def.preset == "defensives" then return context.presets[slot], false end
    -- As Resolve: spec defaults only with the spec's profile row.
    if context.presets.ess then return context.defaultByBar[slot], false end
end
-- Resolve the shared row against this specialization's saved catalog only.
local function ClaimKey(context, key, shared)
    local native = CDM.EntryKind(key) == "s" and context.spellKey[CDM.EntryID(key)] or key
    if (shared or context.sharedClaims[native]) and key:byte(2) ~= 48 then
        context.sharedClaims[native] = true
        return native, native
    end
    return key, native
end
-- A duplicate of a Blizzard record (b011) shows what this specialization saved for the record.
local function SavedCopy(context, key, slot)
    local record = CDM.EntryKind(key) == "b" and context.records["b" .. CDM.EntryID(key)]
    if not record then return end
    local row = NS.CopyValue(record)
    row.key, row.slot, context.records[key] = key, slot, row
    return row
end
local function Claim(context, list, slot, shared, default)
    for i = 1, list and #list or 0 do
        local key = context.alias[list[i]] or default and context.twins[list[i]] or list[i]
        -- A key's own family, as in Resolve. An unknown Blizzard record takes the bar's.
        local family = CDM.EntryKind(key) ~= "b" and C.EntryFill.FamilyOf(key) or Family(context, slot)
        local row = context.records[key] or SavedCopy(context, key, slot) or Add(context, key, slot, family)
        local claim = ClaimKey(context, key, shared and row and row.family == Family(context, slot))
        if row and row.family == Family(context, slot) and not context.claims[claim] then
            context.claims[claim] = slot
            if CDM.EntryKind(key) == "e" then context.slotHome[CDM.EntryID(key)] = slot end
        end
    end
end
-- The bar that collects Blizzard's buff bars, while it can show them (EntryFill.AutoBar).
local function Route(context)
    local slot = context.lists.autoBars and context.lists.autoBars[context.spec]
    local keys = slot and CDM.KEYS[slot]
    if keys and context.config[keys.on] and not context.config[keys.shareContents] and context.config[keys.kind] == CDM.KIND.AURA_BAR then return slot end
end
local function Claims(context)
    for _, def in ipairs(CDM.SLOTS) do
        if def.custom and context.config[CDM.KEYS[def.key].shareContents] then Claim(context, ListOf(context, def), def.key, true) end
    end
    for _, def in ipairs(CDM.SLOTS) do
        local list, explicit = ListOf(context, def)
        if explicit then Claim(context, list, def.key) end
    end
    C.Ranks.List(context.listed, context.twins, context.claims)
    context.route = Route(context)
    if context.presets.ess then
        C.Presets.ClaimTargetDots(context.base, context.claims, context)
        if context.route then Claim(context, context.defaultByBar.bar, context.route) end
    end
    local list, explicit = ListOf(context, CDM.SLOTS[CDM.SLOT_INDEX.def], true)
    if not explicit and context.config[CDM.KEYS.def.on] then Claim(context, list, "def") end
    for _, def in ipairs(CDM.SLOTS) do
        local list, explicit = ListOf(context, def, true)
        if def.key ~= "def" and not explicit and context.config[CDM.KEYS[def.key].on] then Claim(context, list, def.key, nil, true) end
        if def.preset == "racials" and context.config[CDM.KEYS[def.key].on] then Claim(context, context.presets[def.key], def.key) end
    end
    C.Ranks.Settle(context.listed, context.twins, context.claims, context.presets.ess ~= nil)
end
local function Offer(context, slot, key, seen, rows, explicit, listed)
    key = listed and (context.alias[key] or not explicit and context.twins[key]) or key
    local claim, native = ClaimKey(context, key)
    local row, owner = context.records[key], context.claims[claim]
    local hiddenKeys = context.lists.hidden[context.spec] or EMPTY
    local hidden = hiddenKeys[key]
    if not row or row.family ~= Family(context, slot) or seen[claim] or (owner and owner ~= slot) then return end
    if listed and owner ~= slot or hidden and not explicit then return end
    local stand = row.spellCategory and context.stand[row.spellCategory]
    if not listed and stand and context.claims[stand] then return end
    local equip = row.family == CDM.FAMILY.COOLDOWN and row.equipSlot
    if equip and (not explicit and hiddenKeys["e" .. equip]
        or seen["e" .. equip] or context.slotHome[equip] and context.slotHome[equip] ~= slot) then return end
    seen[claim] = true
    -- Suppress automatic additions only. Two explicitly listed aliases keep both places.
    if native ~= claim and not context.claims[native] then seen[native] = true end
    rows[#rows + 1] = row
end
local function CollectList(context, slot, list, explicit, seen, rows)
    for i = 1, list and #list or 0 do Offer(context, slot, list[i], seen, rows, explicit, true) end
end
local function FillEssential(context, slot, seen, rows)
    local count = 0
    for _, row in ipairs(rows) do
        local src = CDM.EntryKind(row.key)
        if row.known ~= false and not row.equipSlot and (src == "b" or src == "s" and row.preset) then count = count + 1 end
    end
    for _, key in ipairs(context.defaultByBar.ess or EMPTY) do
        if count >= 4 then break end
        local row = context.records[key]
        if row and row.known ~= false and not row.equipSlot then
            local before = #rows
            Offer(context, slot, key, seen, rows)
            if #rows > before then count = count + 1 end
        end
    end
end
local function Bars(context)
    local replace = context.lists.replace[context.spec] or EMPTY
    local route = context.route
    for _, def in ipairs(CDM.SLOTS) do
        local slot, rows, seen = def.key, {}, {}
        context.bars[slot] = rows
        local list, explicit = ListOf(context, def)
        local inherited = explicit and list.inherit and ListOf(context, def, true) or nil
        CollectList(context, slot, inherited, false, seen, rows)
        CollectList(context, slot, list, explicit, seen, rows)
        local strict = inherited ~= nil or list ~= nil and not explicit and (slot == "ess" or context.defaultByBar[slot] ~= nil) or replace[slot]
        if route == slot then
            CollectList(context, slot, context.defaultByBar.bar, false, seen, rows)
            for i = 1, context.catalogCount do
                local key = context.order[i]
                if context.records[key].slot == "bar" then Offer(context, slot, key, seen, rows) end
            end
        elseif def.builtin and not strict and not (route and slot == "bar") then
            for pass = 1, 2 do
                for i = 1, context.catalogCount do
                    local key = context.order[i]
                    local row = context.records[key]
                    if row.slot == slot and (row.tail == true) == (pass == 2) then Offer(context, slot, key, seen, rows) end
                end
            end
        elseif slot == "ess" and (not explicit or inherited) then
            FillEssential(context, slot, seen, rows)
        end
        if def.preset == "racials" then CollectList(context, slot, context.presets[slot], false, seen, rows) end
    end
end

local lastContext
local function Signature(config)
    local sig, weight = 0, 1
    for _, def in ipairs(CDM.SLOTS) do
        local keys = CDM.KEYS[def.key]
        local kind = def.custom and config[keys.kind] or def.kind
        sig = sig + ((kind or 1) + (config[keys.on] and 4 or 0) + (def.custom and config[keys.shareContents] and 8 or 0)) * weight
        weight = weight * 16
    end
    return sig
end
function Editor.Context(spec, classID, config, classToken, base)
    local cache = lastContext
    local variant = base and "" or config.variantLists
    local profile = NS.Database and NS.Database.GetActiveProfileName()
    local signature = Signature(config)
    if cache and cache.spec == spec and cache.classToken == classToken and cache.profile == profile and cache.config == config
        and cache.listsText == config.listsData and cache.variantText == variant and cache.spellsText == config.spellsData
        and cache.generation == C.Catalog.generation and cache.raid == config.raidEssentials
        and cache.signature == signature then
        if cache.missingItems then
            for _, item in pairs(cache.missingItems) do
                if Text(C.Catalog.ItemName(item)) then cache = nil break end
            end
        end
        if cache then return cache end
    end
    cache = { spec = spec, classID = classID, classToken = Text(classToken), views = {}, profile = profile, config = config, generation = C.Catalog.generation,
        listsText = config.listsData, variantText = variant, spellsText = config.spellsData, raid = config.raidEssentials,
        records = {}, order = {}, claims = {}, sharedClaims = {}, alias = {}, twins = {}, listed = {}, stand = {}, slotHome = {}, presets = {},
        defaultByBar = {}, knownSpells = EMPTY, bars = {}, signature = signature }
    cache.base = CDM.BaseSpec(spec)
    cache.lists = CDM.Codec.DecodeLists(config.listsData)
    -- Like activation, seed from stored data before applying specialization-specific variants.
    local spells = CDM.Codec.DecodeSpells(config.spellsData)
    CDM.SeedGroup(cache.lists, spells, spec)
    CDM.VariantLists(cache.lists, cache.variantText)
    cache.choices = CDM.EffectiveSpells(spells, spec)
    Defaults(cache)
    Aliases(cache)
    Claims(cache)
    Bars(cache)
    -- Only construction uses the catalog's original slot. The picker needs actual homes, a removal the buff bars.
    for _, row in pairs(cache.records) do row.buffBar, row.slot = row.slot == "bar", nil end
    for _, key in ipairs(cache.presets.ess and cache.defaultByBar.bar or EMPTY) do cache.records[key].buffBar = true end
    for slot, rows in pairs(cache.bars) do
        for _, row in ipairs(rows) do row.slot, row.ov = slot, cache.choices[row.key] end
    end
    -- Foreign edits still need the displayed context for item aliases.
    if not base then lastContext = cache end
    return cache
end
-- Preview-only view: native class coloring follows the selected class.
-- The live view is never swapped, and warm paints reuse the copied view.
function Editor.View(context, slot, source)
    local r, g, b = S.ClassRGB(context.classToken)
    local view = context.views[slot]
    if not view then
        view = {}
        context.views[slot] = view
    end
    if view.editorPreview ~= source.previewGen or view.editorStyle ~= source.styleGen or view.editorLayout ~= source.layoutGen
        or view.editorBehavior ~= source.behaviorGen or view.editorR ~= r or view.editorG ~= g or view.editorB ~= b then
        local restyle = view.editorStyle ~= source.styleGen or view.editorR ~= r or view.editorG ~= g or view.editorB ~= b
        local generation = (view.styleGen or 0) + (restyle and 1 or 0)
        for key, value in pairs(source) do view[key] = value end
        view.styleGen, view.editorPreview = generation, source.previewGen
        if r then
            if source.swipeClass then view.swipeClass, view.swipeR, view.swipeG, view.swipeB = false, r, g, b end
            if source.borderClass then view.borderClass, view.borderR, view.borderG, view.borderB = false, r, g, b end
            if source.barClass then view.barClass, view.barR, view.barG, view.barB = false, r, g, b end
        end
        -- The fields a live view can drop, then the decoration made from this
        -- view, so the skinned icon style reads its own colors.
        view.skin, view.borderArt, view.barMaterial = source.skin, source.borderArt, source.barMaterial
        view.barW, view.matchW = source.barW, source.matchW
        C.Const.Decor(view)
        view.editorStyle, view.editorLayout, view.editorBehavior = source.styleGen, source.layoutGen, source.behaviorGen
        view.editorR, view.editorG, view.editorB = r, g, b
    end
    return view
end
function S.CooldownManagerRememberCatalog()
    Editor.Remember()
end
function S.CooldownManagerEditorContext(spec, classID, classToken, base)
    if not Number(spec) or not Number(classID) then return nil end
    C.Cold()
    Editor.Remember()
    return Editor.Context(spec, classID, S.Config("cooldownManager"), classToken, base)
end
