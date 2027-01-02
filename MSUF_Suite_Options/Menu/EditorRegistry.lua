local _, P = ...
-- The editor registry of a Suite module page (pattern v2): every setting of
-- the module in exactly one part and group. A page registers its data once
-- (P.EditorRegistry.Register, the format is in the scratch REGISTRY_FORMAT and
-- at the top of Menu/EditorShell.lua); the indexes build on the first lookup,
-- so nothing here runs at load or per frame.
--
-- Data rows: a part row, then that part's group rows.
-- Part row:  { key, label, listGroup, applies, parent =, checklist =, locked =, presence =, handles =, sharedHandle =, client = }
--            applies: the scopes the part has settings for (bits over spec.scopes; ALL without scopes).
--            checklistTitle names a parent part's checklist group. checklist = "<parentKey>": a part that is only a switch (its presence setting and, maybe, a
--            position the preview edits) becomes an item of the parent part's checklist. It has no row in
--            the parts list; the parent's inspector gets a "Checklist" group (title: spec.groupTitles
--            "checklist") with one checkbox per item on the scope, in registry order, named by the item's
--            label (registry.Label); its hint stays under the checkbox. The item keeps its key, groups and
--            handles, so the page adapter and the preview still know it: where it has an element in the
--            preview, a click there selects the parent and marks the item's checkbox (drag and grips
--            work as before), and a search hit on the item's switch lands on the checkbox. Give an item
--            no parent = of its own, and keep it to its switch: other settings belong to a part.
-- Group row: { id, setting, setting, ... } in the order size, look, colors, text, shown, then the part's
--            own groups. A row with the id of the part's last group continues that group.
-- Setting:   { key, scope, section, flags }
--            key: a catalog rule key, or a host setting id (it has a dot). A family keeps one template:
--            key "*Suffix" (or "prefix*Suffix") and scope { token, bits, token, bits, ... }.
--            section: the old page section (false = none; "offset" = <prefix>status_offset_<key>; a list
--            gives one section per family member; "*" is the member's scope, spec.memberScope maps tokens).
--            flags: basics; geometry ("x" | "y" | "size" | "width" | "height" | "layer") or the short
--            forms position / size / layer (all preview-only: no row and never a slider; the element in
--            the preview and its selection bar edit them, a hint stays as a note); number (a number field
--            without a slider: line thickness, a whole-object
--            scale or size the preview has no frame for); previewOnly; presence (the part's switch; off/on
--            values when not false/true; gate "key=value", "@" is the scope); hidden (true or the client it
--            is hidden on); noControl; client; editor ("<id>" or "overlay:<id>"); control (settings sharing
--            one row); readOnly; requires "key=value"; font ("shared" | "suite": the variant the adapter's
--            SuiteFont picks); hint (code, HINT_KINDS); searchWords (extra search words, translated, for
--            the help a setting no longer shows); shared (other parts it affects: its row shows there too,
--            RowKeys, with "Applies to"); color (a host setting
--            without a catalog rule that is a color: no row, its hit lands on the :::,
--            adapter.HostColor(key, record) gives the picker its target); topBar = "<ui field>" (a
--            setting without a row whose control is a top-bar widget of the shell, e.g. the module
--            switch: its hit flashes ui[topBar]).
-- A part's own presence setting with two states (a switch, or a choice of two) has no row in the
-- inspector: the parts list's switch is its one entry (a search hit on it flashes that switch and its
-- hint becomes a note). A presence with more states (Action bars' "Show this bar") keeps its dropdown.
-- PartLabel supplies a catalog label. DisplayLabel also accepts scoped, untranslated player names.
local Registry = {}
P.EditorRegistry = Registry
Registry.GROUP_ORDER = { "size", "look", "colors", "text", "shown" }
-- spec.hints: { [code] = { kind = <a HINT_KINDS value>, text = "..." } }. A hint shows under its control only
-- where the player would otherwise make a mistake: one sentence of at most 80 characters. Any other help is
-- the catalog rule's tooltip (one short sentence) or nothing.
-- "tag" is the muted scope line of a setting every instance shares (all nameplates, Blizzard): it shows on every row
-- that carries it, where the other kinds show once per group.
Registry.HINT_KINDS = { WARNING = "warning", OVERRIDE = "override", REQUIRES = "requires", TAG = "tag", COST = "cost" }
local INLINE_KINDS = {}
for _, kind in pairs(Registry.HINT_KINDS) do INLINE_KINDS[kind] = true end
local CHECKLIST = "checklist"
local BASE_TITLES = { "size", "Size and position", "look", "Look", "colors", "Colors", "text", "Text",
    "shown", "When shown", CHECKLIST, "Show" }
local NO_SCOPES, NO_ITEMS, modules, Impl = { "all" }, {}, {}, {}

-- The companion registers all modules together. Bind a method only when its
-- module actually uses it. Further calls and explicit overrides are plain fields.
local function BindMethod(obj, name)
    local binding = getmetatable(obj)
    local method = binding.impl[name]
    if type(method) ~= "function" then return nil end
    local mod = binding.mod
    local function Bound(...) return method(mod, ...) end
    obj[name] = Bound
    return Bound
end
function Registry.Bind(impl, mod, obj)
    return setmetatable(obj or {}, { __index = BindMethod, impl = impl, mod = mod })
end

-- The record every editor part of a module shares, created on the first ask:
-- id, spec, page, prefix, adapter, registry and the parts the shell attaches
-- (rows, allSettings, inspector, overlay, nav, search, searchHost, chips).
function Registry.Module(id)
    local mod = modules[id]
    if not mod then
        mod = { id = id, spec = {}, adapter = {}, page = "suite_" .. id }
        mod.prefix = mod.page .. "_"
        modules[id] = mod
    end
    return mod
end

-- The registered modules, by id.
function Registry.Modules() return modules end
-- The module's catalog entry (P.catalog[id]). A page whose settings live in a
-- store of its own (Skinning: MapkoSkin.DB) has none: spec.catalog or an empty
-- one, so its settings have no rule and go through the adapter's hooks.
local NO_CATALOG = { rules = {} }
function Registry.Catalog(mod) return P.catalog[mod.id] or mod.spec.catalog or NO_CATALOG end
-- The module's current scope (adapter.Scope(), else the shell's), nil without scopes.
function Registry.Scope(mod)
    local hook = mod.adapter.Scope
    return hook and hook() or mod.scope
end

local function Client() return P.Suite.Client.isForever and "forever" or "retail" end
local function OnClient(value, client) return type(value) == "string" and (value == client or value:lower() == client) end
local function Has(bits, bit)
    if type(bits) == "function" then return bits(bit) end
    return type(bits) == "number" and bits % (bit + bit) >= bit
end

local function EveryScope() return true end
local function ScopeList(spec)
    local scopes = spec.scopes
    if type(scopes) == "function" then scopes = scopes() end
    return type(scopes) == "table" and #scopes > 0 and scopes or NO_SCOPES
end

------------------------------------------------------------------ build
local function AnyScope(index, mb)
    for i = 1, #index.scopes do if Has(mb, index.bits[index.scopes[i]]) then return true end end
    return false
end
local function AddGroup(index, part, row)
    local group = part.groupById[row[1]]
    if not group then
        group = { id = row[1], title = index.titles[row[1]], part = part, records = {}, keys = {}, entries = {} }
        part.groups[#part.groups + 1], part.groupById[group.id] = group, group
    end
    local records, owner, memberMap, duplicates, client = group.records, index.owner, index.member, index.duplicates, index.client
    for i = 2, #row do
        local record = row[i]
        record.group, records[#records + 1] = group, record
        local scope = record[2]
        local checkPres = record.presence and not part.hasAnyPresence and (not record.client or OnClient(record.client, client))
        if type(scope) == "table" then
            local template = record[1]
            -- Every family member is indexed here. Keep only the expanded
            -- keys this record needs, without retaining template fragments.
            local pos = template:find("*", 1, true)
            local pre, post = pos and template:sub(1, pos - 1), pos and template:sub(pos + 1)
            local keys = {}
            record.expanded = keys
            for member = 1, #scope, 2 do
                local token = scope[member]
                local key = pre and (pre .. token .. post) or template
                if scope.byBit then keys[token] = key else keys[(member + 1) / 2] = key end
                if owner[key] then duplicates[#duplicates + 1] = key else owner[key], memberMap[key] = record, member end
                if checkPres and AnyScope(index, scope[member + 1]) then part.hasAnyPresence, checkPres = true, false end
            end
        else
            local key = record[1]
            if owner[key] then duplicates[#duplicates + 1] = key else owner[key], memberMap[key] = record, nil end
            if checkPres and AnyScope(index, scope) then part.hasAnyPresence = true end
        end
    end
end

local function AddPart(index, row)
    local part = { key = row[1], label = row[2], listGroup = row[3], applies = row[4] or index.all, parent = row.parent,
        locked = row.locked == true, sharedHandle = row.sharedHandle, presenceKey = row.presence, row = row,
        handles = {}, groups = {}, groupById = {}, counts = {}, groupsFor = {}, itemsFor = {}, presenceFor = {},
        checklist = row.checklist }
    if row.handles then
        for handle in row.handles:gmatch("%S+") do part.handles[#part.handles + 1] = handle end
    end
    -- A part of one client only (row.client): its settings keep their owner, the part is not listed elsewhere.
    if row.client and not OnClient(row.client, index.client) then return part end
    index.parts[#index.parts + 1], index.byKey[part.key] = part, part
    return part
end

-- Dropped settings: a list of { code, reason, keys..., client = } or a map key -> reason.
local function DropIndex(index, dropped)
    for key, entry in pairs(dropped) do
        if type(key) == "string" then
            index.dropped[key] = { "", entry }
        else
            for i = 3, #entry do
                for member in entry[i]:gmatch("%S+") do index.dropped[member] = entry end
            end
        end
    end
end

local function Titles(index, spec)
    for i = 1, #BASE_TITLES, 2 do index.titles[BASE_TITLES[i]] = BASE_TITLES[i + 1] end
    local extra = spec.groupTitles
    if type(extra) == "function" then extra = extra() end
    for i = 1, #(extra or {}), 2 do index.titles[extra[i]] = extra[i + 1] end
end

-- An item of a parent's checklist (part row field checklist): the parent keeps the items in order and
-- gets one "checklist" group, which holds no records of its own (its keys are the items' switches).
local function AddItem(index, parent, item)
    item.checklistParent = parent
    parent.items = parent.items or {}
    parent.items[#parent.items + 1] = item
    if parent.checklistGroup then return end
    local group = { id = CHECKLIST, title = parent.row.checklistTitle or index.titles[CHECKLIST], part = parent,
        records = {}, keys = {}, entries = {}, checklist = true }
    parent.checklistGroup = group
    parent.groups[#parent.groups + 1], parent.groupById[CHECKLIST] = group, group
end

local function Checklists(index)
    for _, part in ipairs(index.parts) do
        local parent = part.checklist and index.byKey[part.checklist]
        if parent and parent ~= part and not parent.checklist then
            AddItem(index, parent, part)
        else
            part.checklist = nil
        end
    end
end

-- A setting with shared = "<part> ..." shows in those parts too: its record goes into their group of the same id
-- as a borrowed one (group.borrowed, which only RowKeys, ShownGroupsFor and Count read: what a part's view shows).
-- The key keeps its one owner and group, so its search identity, its home, the part's own settings and groups,
-- its switch, chips and reset stay as they were. A group made for it keeps the group order (GROUP_ORDER first).
local RANK = {}
for rank, id in ipairs(Registry.GROUP_ORDER) do RANK[id] = rank end
local function Into(target, group)
    local into = target.groupById[group.id]
    if not into then
        into = { id = group.id, title = group.title, part = target, records = {}, keys = {}, entries = {} }
        local at, rank = #target.groups + 1, RANK[group.id]
        for i, other in ipairs(target.groups) do
            if rank and not (RANK[other.id] and RANK[other.id] < rank) then at = i break end
        end
        table.insert(target.groups, at, into)
        target.groupById[group.id] = into
    end
    -- Group-shaped (records), so GroupEntries flattens and caches the borrowed settings like a group's own.
    into.borrowed, into.rowKeys = into.borrowed or { records = {} }, into.rowKeys or {}
    target.shownGroupsFor = target.shownGroupsFor or {}
    return into
end

local function Borrow(index)
    for _, part in ipairs(index.parts) do
        for _, group in ipairs(part.groups) do
            for _, record in ipairs(group.records) do
                if type(record.shared) == "string" then
                    for name in record.shared:gmatch("%S+") do
                        local target = index.byKey[name]
                        if target and target ~= part then
                            local borrowed = Into(target, group).borrowed.records
                            borrowed[#borrowed + 1] = record
                        end
                    end
                end
            end
        end
    end
end

local function Build(mod)
    local spec = mod.spec
    local scopes = ScopeList(spec)
    local index = { parts = {}, byKey = {}, owner = {}, member = {}, duplicates = {}, dropped = {}, titles = {}, kinds = {},
        scopes = scopes, bits = {}, all = 0, client = Client(),
        legacy = spec.legacy and spec.legacy() or {}, hints = spec.hints and spec.hints() or {} }
    local wide = spec.wideScopes and #scopes > 52
    for i, scope in ipairs(scopes) do
        index.bits[scope] = 2 ^ (i - 1)
        if not wide then index.all = index.all + index.bits[scope] end
    end
    if wide then index.all = EveryScope end
    Titles(index, spec)
    local part
    for _, chunk in ipairs(spec.data or {}) do
        local rows = spec.unpack and chunk(spec.unpack(index.bits, index.all)) or chunk(index.bits, index.all)
        for _, row in ipairs(rows) do
            if type(row[2]) == "string" then part = AddPart(index, row) else AddGroup(index, part, row) end
        end
    end
    Checklists(index)
    Borrow(index)
    DropIndex(index, spec.dropped and spec.dropped() or {})
    mod.index = index
    if mod.registry then mod.registry.KINDS = scopes end
    return index
end

-- The record, scope bits and old section of one key (nil when unknown).
local function Member(mod, key)
    local index = mod.index or Build(mod)
    local record = index.owner[key]
    if not record then return nil end
    local member, scope, section = index.member[key], record[2], record[3]
    if not member then
        if section == "offset" then section = "status_offset_" .. key end
        return record, scope, section or nil
    end
    local token = scope[member]
    if type(section) == "table" then section = section[(member + 1) / 2] end
    if section == "offset" then
        section = "status_offset_" .. key
    elseif section then
        local memberScope = mod.spec.memberScope
        section = section:gsub("%*", memberScope and memberScope[token] or token, 1)
    end
    return record, scope[member + 1], section or nil
end

-- The scope a lookup means: the given one, or the module's only scope.
local function ScopeOf(index, scope) return scope == nil and index.scopes == NO_SCOPES and "all" or scope end

-- Flat cached { key, record, ... } list for one group on one scope and this client.
local function GroupEntries(index, group, scope)
    local map = group.entries
    if not map then map = {} group.entries = map end
    local list = map[scope]
    if list then return list end
    local bit, client = index.bits[scope], index.client
    if not bit then return NO_ITEMS end
    local twoBit, records, count = bit + bit, group.records, 0
    list = {}
    for idx = 1, #records do
        local record = records[idx]
        if not record.client or OnClient(record.client, client) then
            local members = record[2]
            local kind = type(members)
            if kind == "number" then
                if members % twoBit >= bit then list[count + 1], list[count + 2], count = record[1], record, count + 2 end
            elseif kind == "table" then
                if members.byBit then
                    local token = members.byBit[bit]
                    if token then list[count + 1], list[count + 2], count = record.expanded[token], record, count + 2 end
                else
                    local keys = record.expanded
                    for m = 1, #members, 2 do
                        local mb = members[m + 1]
                        if (type(mb) == "number" and mb % twoBit >= bit) or (type(mb) ~= "number" and Has(mb, bit)) then
                            list[count + 1], list[count + 2], count = keys[(m + 1) / 2], record, count + 2
                        end
                    end
                end
            elseif Has(members, bit) then list[count + 1], list[count + 2], count = record[1], record, count + 2 end
        end
    end
    map[scope] = list
    return list
end

-- Lookups resolve retired part keys to their replacements.
function Impl.Part(mod, key)
    if type(key) == "table" then return key end
    local index, retired = mod.index or Build(mod), mod.spec.retired
    return index.byKey[key] or retired and index.byKey[retired[key]]
end
function Impl.Parts(mod) return (mod.index or Build(mod)).parts end
function Impl.Label(mod, part, scope)
    part = Impl.Part(mod, part)
    if not part then return nil end
    local hook = mod.adapter.PartLabel
    return hook and hook(part, scope) or part.label
end
function Registry.DisplayLabel(mod, part, scope)
    local hook = mod.adapter.CustomName
    return hook and hook(part, scope) or P.Tr(mod.registry.Label(part, scope) or part.label)
end
function Impl.Scopes(mod) return (mod.index or Build(mod)).scopes end
function Impl.Bit(mod, scope) return (mod.index or Build(mod)).bits[scope] end
function Impl.AllBits(mod) return (mod.index or Build(mod)).all end
function Impl.HasScope(mod, bits, scope)
    local index = mod.index or Build(mod)
    local bit = index.bits[ScopeOf(index, scope)]
    return bit ~= nil and Has(bits, bit)
end
function Impl.PartsFor(mod, scope)
    local index = mod.index or Build(mod)
    scope = ScopeOf(index, scope)
    local list = index.kinds[scope]
    if list then return list end
    list = {}
    local bit = index.bits[scope]
    for _, part in ipairs(index.parts) do if bit and Has(part.applies, bit) then list[#list + 1] = part end end
    index.kinds[scope] = list
    return list
end
local function Group(mod, part, group)
    if type(group) == "table" then return group end
    part = Impl.Part(mod, part)
    return part and part.groupById[group]
end
function Impl.HasAnyPresence(mod, part)
    part = Impl.Part(mod, part)
    return part ~= nil and part.hasAnyPresence == true
end

-- The part's switch settings on one scope (two keys: the switch writes both).
function Impl.PresenceFor(mod, part, scope)
    local index = mod.index or Build(mod)
    scope = ScopeOf(index, scope)
    part = Impl.Part(mod, part)
    if not part then return NO_ITEMS end
    local cached = part.presenceFor[scope]
    if cached then return cached end
    local keys = {}
    for _, group in ipairs(part.groups) do
        local entries = GroupEntries(index, group, scope)
        for i = 1, #entries, 2 do
            if entries[i + 1].presence then keys[#keys + 1] = entries[i] end
        end
    end
    part.presenceFor[scope] = keys
    return keys
end

-- The items of a part's checklist on one scope (part row field checklist), in registry order: those that
-- apply there and have a switch.
function Impl.Checklist(mod, part, scope)
    local index = mod.index or Build(mod)
    scope = ScopeOf(index, scope)
    part = Impl.Part(mod, part)
    local bit = part and index.bits[scope]
    if not (bit and part.items) then return NO_ITEMS end
    local list = part.itemsFor[scope]
    if list then return list end
    list = {}
    for _, item in ipairs(part.items) do
        if Has(item.applies, bit) and #Impl.PresenceFor(mod, item, scope) > 0 then list[#list + 1] = item end
    end
    part.itemsFor[scope] = list
    return list
end

-- The catalog keys (and host setting ids) of a group on one scope, in order. A checklist group lists
-- its items' switches.
function Impl.SettingsFor(mod, part, group, scope)
    local index = mod.index or Build(mod)
    scope = ScopeOf(index, scope)
    group = Group(mod, part, group)
    if not group or not index.bits[scope] then return {} end
    local keys = group.keys[scope]
    if keys then return keys end
    keys = {}
    if group.checklist then
        for _, item in ipairs(Impl.Checklist(mod, group.part, scope)) do
            for _, key in ipairs(Impl.PresenceFor(mod, item, scope)) do keys[#keys + 1] = key end
        end
    else
        local entries = GroupEntries(index, group, scope)
        for i = 1, #entries, 2 do keys[#keys + 1] = entries[i] end
    end
    group.keys[scope] = keys
    return keys
end

-- The keys the group's rows show on that scope: its own settings (SettingsFor), then those of other parts it
-- shows too (a setting's shared, Borrow), built when that part is shown.
function Impl.RowKeys(mod, part, group, scope)
    local index = mod.index or Build(mod)
    scope = ScopeOf(index, scope)
    group = Group(mod, part, group)
    local own, bit = Impl.SettingsFor(mod, part, group, scope), index.bits[scope]
    if not (group and group.borrowed and bit) then return own end
    local keys = group.rowKeys[scope]
    if keys then return keys end
    keys = {}
    local entries = GroupEntries(index, group.borrowed, scope)
    for i = 1, #entries, 2 do if entries[i + 1].sharedFirst then keys[#keys + 1] = entries[i] end end
    for i = 1, #own do keys[#keys + 1] = own[i] end
    for i = 1, #entries, 2 do if not entries[i + 1].sharedFirst then keys[#keys + 1] = entries[i] end end
    group.rowKeys[scope] = keys
    return keys
end

-- The groups of a part that hold settings on that scope, in order.
function Impl.GroupsFor(mod, part, scope)
    local index = mod.index or Build(mod)
    scope = ScopeOf(index, scope)
    part = Impl.Part(mod, part)
    if not part or not index.bits[scope] then return {} end
    local list = part.groupsFor[scope]
    if list then return list end
    list = {}
    for _, group in ipairs(part.groups) do
        if #Impl.SettingsFor(mod, part, group, scope) > 0 then list[#list + 1] = group end
    end
    part.groupsFor[scope] = list
    return list
end

-- The groups the part's view shows on that scope (RowKeys), in order: GroupsFor, with those only settings of
-- other parts stand in (Borrow) where the part shows any.
function Impl.ShownGroupsFor(mod, part, scope)
    local index = mod.index or Build(mod)
    scope = ScopeOf(index, scope)
    part = Impl.Part(mod, part)
    if not (part and part.shownGroupsFor) then return Impl.GroupsFor(mod, part, scope) end
    if not index.bits[scope] then return {} end
    local list = part.shownGroupsFor[scope]
    if list then return list end
    list = {}
    for _, group in ipairs(part.groups) do
        if #Impl.RowKeys(mod, part, group, scope) > 0 then list[#list + 1] = group end
    end
    part.shownGroupsFor[scope] = list
    return list
end

-- The part and group that own a setting key (catalog key or host setting id).
function Impl.PartOf(mod, key)
    local record = key and (mod.index or Build(mod)).owner[key]
    if record then return record.group.part, record.group end
end

-- The checklist item whose switch the setting is (nil for any other setting).
function Impl.ItemOf(mod, key)
    local record = key and (mod.index or Build(mod)).owner[key]
    local part = record and record.presence and record.group.part
    return part and part.checklistParent and part or nil
end

-- Where the setting's control is: its own part and group, or for a checklist item's switch the
-- parent part and its checklist group.
function Impl.HomeOf(mod, key)
    local record = key and (mod.index or Build(mod)).owner[key]
    if not record then return end
    local group = record.group
    local parent = record.presence and group.part.checklistParent
    if parent then return parent, parent.checklistGroup end
    return group.part, group
end

-- The setting's record (its flags), scope bits and old section id.
function Impl.Setting(mod, key) return Member(mod, key) end

------------------------------------------------------------------ geometry
-- Whether the preview alone edits the setting (X/Y, size, layer): never a slider.
function Impl.PreviewEdited(_, record)
    return type(record) == "table" and (record.geometry ~= nil or record.position == true or record.size == true
        or record.layer == true) or false
end

-- "x" | "y" | "size" | "width" | "height" | "layer", or nil for other settings.
function Impl.GeometryKind(_, record, key)
    if type(record) ~= "table" then return nil end
    if record.geometry then return record.geometry end
    if record.layer then return "layer" end
    if record.size then
        if type(key) == "string" and (key:find("Width") or key:find("Height")) then
            return key:find("Height") and "height" or "width"
        end
        return "size"
    end
    if record.position then return type(key) == "string" and key:find("Y$") and "y" or "x" end
end

------------------------------------------------------------------ rows
-- Whether a setting shows on this client and variant at all (hidden, font variants).
local function Shows(mod, record, variant)
    local hidden, client = record.hidden, (mod.index or Build(mod)).client
    if (hidden == true or OnClient(hidden, client)) and not record.editor then return false end
    if record.font == "suite" and variant ~= true then return false end
    if record.font == "shared" and variant == true then return false end
    return true
end

local function RuleOf(mod, key)
    local rows = mod.rows
    return rows and rows.Rule(key) or Registry.Catalog(mod).rules[key]
end

local function TwoStates(rule)
    local choices = rule.choices
    if choices then return #choices <= 2 end
    return type(rule.default) == "boolean"
end

-- Whether the setting is a part's own presence setting with two states (a switch, a choice of two):
-- the parts list's switch is its one entry, so it gets no row. A gated one (it decides only while
-- another setting says so) and one of a locked part (the list shows a lock) keep their row.
function Impl.IsSwitch(mod, record, key)
    if not (type(record) == "table" and record.presence and not record.gate and not record.editor) then return false end
    local rule = RuleOf(mod, key)
    local group = record.group
    return rule ~= nil and TwoStates(rule) and not (group and group.part.locked)
end

-- A part's presence setting without a control of its own in the inspector (IsSwitch, or flagged noControl):
-- its entry is the parts list's switch (a checklist item's: its checkbox), where a search hit lands.
function Impl.SwitchOnly(mod, record, key)
    return type(record) == "table" and record.presence == true and (record.noControl == true or Impl.IsSwitch(mod, record, key))
end

-- The All settings row a setting gets on this client and variant (nil: none):
-- one per overlay, one per shared control, else the key itself. Preview-only settings (X/Y, size, layer)
-- have none unless flagged slider (the nameplate class resource's width and height).
function Impl.RowId(mod, record, key, variant)
    -- A host color (flag color) has no row either: the ::: is its entry, as for a catalog color.
    if record.noControl or record.previewOnly or record.color or (Impl.PreviewEdited(mod, record) and not record.slider) then return nil end
    -- A part's own two-state switch has none: the parts list's switch is its entry (an item's: the checklist).
    if not Shows(mod, record, variant) or Impl.IsSwitch(mod, record, key) then return nil end
    -- A catalog color has no row: MSUF's color shortcut (:::) in the inspector
    -- header is its one entry point (EditorChips), as on every Suite page.
    -- The module's own rules first (a page with a store of its own, Tooltips).
    local rule = not record.editor and RuleOf(mod, key)
    if rule and rule.color then return nil end
    local editor = record.editor
    if editor and editor:find("^overlay:") then return editor end
    return record.control or key
end

-- The note a setting without a row (preview-edited, or a part's own switch) leaves in its group:
-- the condition its hint names ("note:<code>"), nil without a hint text (Hint: only an inline kind has one).
function Impl.NoteId(mod, record, variant, key)
    if not record.hint then return nil end
    local rowless = Impl.PreviewEdited(mod, record) or key ~= nil and Impl.IsSwitch(mod, record, key)
    if not (rowless and Shows(mod, record, variant)) then return nil end
    if not Impl.Hint(mod, record.hint) then return nil end
    return "note:" .. record.hint
end

-- The rows "All settings (N)" shows: an overlay and the settings of one
-- control count once per group; hidden, no-control and preview-edited
-- settings and the notes do not. variant: the adapter's SuiteFont() (font = "suite" rows).
function Impl.Count(mod, part, scope, variant)
    local index = mod.index or Build(mod)
    scope = ScopeOf(index, scope)
    part = Impl.Part(mod, part)
    if not part or not index.bits[scope] then return 0 end
    local cacheKey = variant and scope .. ":suite" or scope
    -- adapter.RowShown(spec, scope) (rows that come and go with a value) counts as All settings shows.
    local rowShown = mod.adapter.RowShown
    if part.counts[cacheKey] and not rowShown then return part.counts[cacheKey] end
    local count = 0
    for _, group in ipairs(part.groups) do
        if group.checklist then
            count = count + #Impl.Checklist(mod, part, scope)
        else
            local rows = {}
            -- Its own settings, then those it shows of other parts (Borrow).
            for pass = 1, group.borrowed and 2 or 1 do
                local entries = GroupEntries(index, pass == 1 and group or group.borrowed, scope)
                for i = 1, #entries, 2 do
                    local key, record = entries[i], entries[i + 1]
                    if not Impl.Dropped(mod, key) then
                        -- A borrowed setting counts as its row is planned: by its owner's record (rows.Plan).
                        record = index.owner[key] or record
                        local row = Impl.RowId(mod, record, key, variant)
                        if row and not rows[row] then
                            rows[row] = true
                            if not rowShown or rowShown({ record = record, keys = { key } }, scope) ~= false then
                                count = count + 1
                            end
                        end
                    end
                end
            end
        end
    end
    part.counts[cacheKey] = count
    return count
end

-- An old section id (<prefix><id>, a favourite or a link) -> part, group.
function Impl.LegacySection(mod, sectionId)
    if type(sectionId) ~= "string" then return nil end
    local index, prefix = mod.index or Build(mod), mod.prefix
    local id = sectionId:sub(1, #prefix) == prefix and sectionId:sub(#prefix + 1) or sectionId
    local key = id:match("^status_offset_(.+)$")
    if key then return Impl.PartOf(mod, key) end
    -- Today's ids name the part and group (<prefix><part>_<group>).
    local partKey, groupId = id:match("^([^_]+)_([^_]+)$")
    local own = partKey and index.byKey[partKey]
    if own and own.groupById[groupId] then return own, own.groupById[groupId] end
    local home = index.legacy[id] or id:match("^preview_") and index.legacy.preview_current
    if not home then return nil end
    local homePart, homeGroup = home:match("^(%S+) (%S+)$")
    local part = index.byKey[homePart]
    return part, part and part.groupById[homeGroup]
end

-- Why a setting has no place on the page (user-facing reason, code), or nil.
function Impl.Dropped(mod, key)
    local index = mod.index or Build(mod)
    local entry = key and index.dropped[key]
    if not entry or entry.client and entry.client ~= index.client then return nil end
    return entry[2], entry[1]
end

-- The inline text of a hint code (setting field hint) and its kind; nil for a
-- code without a known kind, so no other text reaches a row.
function Impl.Hint(mod, code)
    local hint = code and (mod.index or Build(mod)).hints[code]
    if type(hint) ~= "table" or not INLINE_KINDS[hint.kind] then return nil end
    return hint.text, hint.kind
end

-- Whether a setting's row stands in that part: its home, or a part its shared names (Borrow).
function Impl.InPart(mod, key, part)
    local home = key and Impl.HomeOf(mod, key)
    if not home or not part then return false end
    if home == part then return true end
    local shared = (mod.index or Build(mod)).owner[key].shared
    return type(shared) == "string" and (" " .. shared .. " "):find(" " .. part.key .. " ", 1, true) ~= nil
end

-- "Applies to: <parts>" of a shared setting (its home, then the parts its shared names; past 80 characters the rest
-- as "and N more"), nil for another.
function Impl.AppliesTo(mod, key, scope)
    local index = mod.index or Build(mod)
    local record = index.owner[key]
    if not (record and type(record.shared) == "string") then return nil end
    if record.appliesText then return P.Tr("Applies to: %s"):format(P.Tr(record.appliesText)) end
    local home = record.group.part
    local names = { P.Tr(Impl.Label(mod, home, scope) or home.label) }
    for name in record.shared:gmatch("%S+") do
        local part = index.byKey[name]
        if part and part ~= home then names[#names + 1] = P.Tr(Impl.Label(mod, part, scope) or part.label) end
    end
    if #names < 2 then return nil end
    local text
    for count = #names, 1, -1 do
        local list = table.concat(names, ", ", 1, count)
        if count < #names then list = list .. " " .. P.Tr("and %d more"):format(#names - count) end
        text = P.Tr("Applies to: %s"):format(list)
        if #text <= 80 then break end
    end
    return text
end

-- One condition of a registry `requires` ("key=value", "|" between allowed values): the setting's name as its row
-- shows it (another catalog module's setting through the page's rows.Rule), its values as the menu shows them
-- joined with "or", and whether they are the choices it must not have (three or more allowed values of a longer
-- list read shorter that way).
local function Condition(mod, condition)
    local key, values = condition:match("^([^=]+)=(.+)$")
    local rule = key and RuleOf(mod, key)
    local record = rule and Member(mod, key)
    local label = record and record.label or rule and rule.label
    if not label then return nil end
    local allowed = {}
    for value in values:gmatch("[^|]+") do
        local typed = tonumber(value)
        if typed == nil then typed = value == "true" or (value ~= "false" and value) end
        allowed[#allowed + 1] = typed
    end
    local choices, negate, shown = rule.choices, false, allowed
    if choices and #allowed >= 3 and #allowed * 2 > #choices then
        local wanted = {}
        for _, value in ipairs(allowed) do wanted[value] = true end
        negate, shown = true, {}
        for index = 1, #choices do
            if not wanted[index] then shown[#shown + 1] = index end
        end
    end
    for index, value in ipairs(shown) do shown[index] = mod.rows.Format(key, value) end
    return P.Tr(label), table.concat(shown, " " .. P.Tr("or") .. " "), negate, key
end

-- The requirement line of a row in a part: one or two conditions (";" between them), one sentence. A condition whose
-- setting stands in another part also gives its key and "Set in <that part> ›" (a link line that opens it there).
function Impl.RequiresText(mod, requires, part, scope)
    local first, second = requires:match("^([^;]+);?(.*)$")
    local label, values, negate, key = Condition(mod, first or "")
    if not label then return nil end
    local label2, values2, negate2, key2 = Condition(mod, second or "")
    local text
    if negate then
        text, key2 = P.Tr("Works only while \"%s\" is not \"%s\"."):format(label, values), nil
    elseif label2 and not negate2 then
        text = P.Tr("Works only while \"%s\" is \"%s\" and \"%s\" is \"%s\"."):format(label, values, label2, values2)
    else
        text, key2 = P.Tr("Works only while \"%s\" is \"%s\"."):format(label, values), nil
    end
    local away = not Impl.InPart(mod, key, part) and key or key2 and not Impl.InPart(mod, key2, part) and key2 or nil
    local home = away and Impl.HomeOf(mod, away)
    if not home then return text end
    return text, away, P.StatusLine("set", P.Tr(Impl.Label(mod, home, scope) or home.label))
end

-- Keys the data lists twice (the contracts expect none).
function Impl.Duplicates(mod) return (mod.index or Build(mod)).duplicates end

-- The section id of a part and group (<prefix><part>_<group>).
function Impl.SectionId(mod, part, group)
    return mod.prefix .. (type(part) == "table" and part.key or part) .. "_" .. (type(group) == "table" and group.id or group)
end

-- Registers a module's data (spec: REGISTRY_FORMAT; also unpack(bits, all)
-- for data functions with their own arguments, memberScope, groupTitles).
-- Returns the module's registry; later lookups build its indexes once. The
-- editor parts follow on the first menu search or Attach (EditorShell).
function Registry.Register(id, spec)
    local mod = Registry.Module(id)
    mod.spec, mod.index = spec, nil
    mod.page = spec.page or mod.page
    mod.prefix = spec.prefix or (mod.page .. "_")
    local registry = Registry.Bind(Impl, mod)
    registry.GROUP_ORDER, registry.id, registry.page, registry.prefix = Registry.GROUP_ORDER, id, mod.page, mod.prefix
    if type(spec.scopes) == "table" then registry.KINDS = spec.scopes end
    mod.registry = registry
    return registry
end

function Registry.Get(id)
    local mod = modules[id]
    return mod and mod.registry
end
