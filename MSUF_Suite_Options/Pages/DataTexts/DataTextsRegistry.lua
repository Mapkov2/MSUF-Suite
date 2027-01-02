local _, P = ...
-- The DataTexts editor registry (Suite pattern v2; row format and flags: Menu/EditorRegistry.lua):
-- every dataTexts setting sits in exactly one part and group, or is dropped with a reason. The rows
-- are in DataTextsRegistryData.lua (generated from the suite2 mapping; it loads first). This file
-- registers them and holds the DataTexts key rules the page adapter needs. Data only until the
-- first lookup; nothing runs per frame.
--
-- Scopes: "allBars" first (the shared settings only), then "bar<N>" (one per configured bar, in bar
-- order: that bar's own settings only). The data rows hold templates; Register expands every bar key
-- into one family member per configured bar (the framework's family scope), so each stored key
-- (bar2Width) has one owner and the menu search finds every bar's settings. Templates:
--   "clockSource"      a module key: All bars only
--   "backgroundColor"  a style key: All bars, plus a copy on each bar with its own style.
--                      Text settings can also be edited directly on a linked bar.
--   "bar*Width"        a bar key: "*" is the bar id
--   "bar*Slot3Scale"   a key of the part place3 (places 1..12 are parts place1..place12, on every
--                      bar, so both searches find and open every place's settings); the parts list
--                      shows filled places (PlaceListed) and a button to add data
-- Fields beyond the shared format (the page adapter or the framework reads them):
--   spec.keyFor(key, scope[, bar]) -> the stored key; spec.templateOf(key) -> template, bar, place;
--   spec.legacyTarget(sectionId) -> part, group, { scope, bar, slot, overlay }; spec.sectionScope(id)
--   -> the scope an old section id names (EditorNav); Registry.Sync() re-registers when the bars change;
--   part rows: scopeLabel = { [scope] = label }, index (the place number for "Place %d"; its switch is
--   its data: off removes it and the places after it move up); Registry.PlaceLabel adds the data name;
--   settings: sources = "<data keys>" (a place row shown only for that data), editMode (MSUF Edit
--   Mode also moves it), anchor = "grid", keep (survives a part reset); editor / control / label / choices
--   (a row of several settings, Pages/MergedRows.lua; DataTextsShellEditors "position"); showWhen (a row that shows
--   only while "key=value" holds; "*" is the row's bar; MergedRows.RowShown through Adapter.RowShown).
local Registry = {}
P.DataTextsRegistry = Registry
local Data = P.DataTextsRegistryData
local ID, PREFIX = "dataTexts", "suite_dataTexts_"
local SLOT_LIMIT = 12
Registry.MAX_BARS = P.Suite.DataTextBarLimit
local state = { bar = nil, bars = {}, own = {}, signature = nil }
local styled, legacy

-- The style keys (shared style of every bar), read once from the catalog.
local function Styled()
    if styled then return styled end
    styled = {}
    for _, key in ipairs(P.Suite.DataTextStyleKeys) do styled[key] = true end
    return styled
end

local function Forever() return P.Suite.Client.isForever == true end

local function Legacy()
    legacy = legacy or Data.Legacy()
    return legacy
end

local function BarOf(scope) return type(scope) == "string" and tonumber(scope:match("^bar(%d+)$")) or nil end
Registry.BarOf = BarOf

local function Value(config, key)
    local value = config[key]
    if value ~= nil then return value end
    local rule = P.Suite.SuiteCatalog[ID].rules[key]
    return rule and rule.default
end

-- The data a place holds (a source key), or nil while it is empty.
local function PlaceSource(config, bar, slot)
    return P.Suite.DataTextSourceKeys[Value(config, "bar" .. bar .. "Slot" .. slot)] or nil
end
Registry.PlaceSource = function(bar, slot) return PlaceSource(P.S.Config(ID), bar, slot) end
function Registry.FirstFreePlace(bar)
    local config = P.S.Config(ID)
    for slot = 1, P.Suite.DataTextSlotLimit do
        if not PlaceSource(config, bar, slot) then return slot end
    end
end


-- Empty places remain searchable. The list offers one Add data button below the filled places.
function Registry.PlaceListed(bar, slot)
    return not (bar and slot) or Registry.PlaceSource(bar, slot) ~= nil
end

-- The configured bars the editor lists (one scope each), in bar order, and the bars with their
-- own style. The signature changes with either.
local function ConfiguredBars()
    local config = P.S.Config(ID)
    local bars, own, parts = {}, {}, {}
    for _, bar in ipairs(config and P.Suite.DataTextBarIDs(config) or {}) do
        bars[#bars + 1] = bar
        own[bar] = Value(config, "bar" .. bar .. "StyleOverride") == true
        parts[#parts + 1] = bar .. (own[bar] and "o" or "s")
    end
    return bars, table.concat(parts, ","), own
end

local function Read()
    state.bars, state.signature, state.own = ConfiguredBars()
end

-- The bar the current scope edits (nil on All bars).
function Registry.Bar()
    local scope = P.EditorRegistry.Scope(P.EditorRegistry.Module(ID))
    if scope == "allBars" then return nil end
    return BarOf(scope) or state.bar
end
function Registry.SetBar(bar) state.bar = tonumber(bar) end
function Registry.Bars() return state.bars end

-- The stored key of a template on a scope ("bar<N>", "allBars", or "bar" with the bar given):
-- nil when the key has no meaning there (a bar key on All bars, or no bar chosen). Plain keys
-- (shared settings and their own-style copies, which are bar keys) are stored as named.
function Registry.KeyFor(template, scope, bar)
    if type(template) ~= "string" then return nil end
    bar = bar or BarOf(scope) or scope ~= "allBars" and Registry.Bar() or nil
    if template:find("*", 1, true) then
        if scope == "allBars" or not bar then return nil end
        return (template:gsub("%*", tostring(bar), 1))
    end
    return template
end

-- The key a bar draws a style setting from: its own copy while it has its own style, else the shared key.
function Registry.StyleKey(bar, key)
    if bar and Styled()[key] and P.S.Config(ID)["bar" .. bar .. "StyleOverride"] then
        return P.Suite.DataTextBarStyleKey(bar, key)
    end
    return key
end

-- Whether a bar uses its own style (as last read; Sync reads it after every write).
function Registry.OwnStyle(bar) return bar ~= nil and state.own[bar] == true end

-- A stored key -> its registry template, the bar and the place.
function Registry.TemplateOf(key)
    if type(key) ~= "string" then return nil end
    local bar, suffix = key:match("^bar(%d+)(.+)$")
    if not bar then return key end
    return "bar*" .. suffix, tonumber(bar), tonumber(suffix:match("^Slot(%d+)"))
end

-- True when the editor lists this bar (an old id of a removed bar opens nothing).
local function Listed(bar)
    if not state.signature then Read() end
    for _, id in ipairs(state.bars) do if id == bar then return true end end
    return false
end

-- An old section id (suite_dataTexts_<id>, a favourite or a link) -> part key, group id and what the
-- page switches first: { scope = "bar" | "allBars" | nil, bar = id, slot = place, overlay = id }.
function Registry.LegacyTarget(sectionId)
    if type(sectionId) ~= "string" then return nil end
    local id = sectionId:sub(1, #PREFIX) == PREFIX and sectionId:sub(#PREFIX + 1) or sectionId
    local tables = Legacy()
    local home = tables.static[id]
    if home then
        local extra = tables.extra[id] or {}
        if extra.forever and Forever() then home = extra.forever end
        local part, group = home:match("^(%S+) (%S+)$")
        -- Module-wide settings live on All bars only.
        return part, group, { scope = extra.scope or "allBars", overlay = extra.overlay }
    end
    for _, entry in ipairs(tables.patterns) do
        local bar, slot = id:match(entry.pattern)
        local place = tonumber(slot)
        if bar and Listed(tonumber(bar)) and (not slot or place >= 1 and place <= SLOT_LIMIT) then
            local part, group = entry.target:format(place):match("^(%S+) (%S+)$")
            return part, group, { scope = "bar", bar = tonumber(bar), slot = place, overlay = entry.overlay }
        end
    end
end

-- The scope an old section id names: its bar (bar2_appearance -> "bar2"), or All bars.
function Registry.SectionScope(sectionId)
    local _, _, info = Registry.LegacyTarget(sectionId)
    if not info then return nil end
    if info.bar then return "bar" .. info.bar end
    return info.scope
end

-- The framework's legacy table: the static ids, and the per-bar ids on demand.
local function LegacyMap()
    local map = {}
    for id in pairs(Legacy().static) do
        local part, group = Registry.LegacyTarget(id)
        map[id] = part .. " " .. group
    end
    return setmetatable(map, { __index = function(_, id)
        local part, group = Registry.LegacyTarget(id)
        if part then return part .. " " .. group end
    end })
end

local function ScopeLabel(scope)
    if scope == "allBars" then return "All data bars" end
    local bar = BarOf(scope) or state.bar
    if bar then return P.DataTextPage.BarName(bar) end
    return "Bar"
end

-- "All bars" is always the first tab, then the bars.
local function Scopes()
    -- The first index build (a menu search before the page opened) reads the bars itself.
    if not state.signature then Read() end
    local list = { "allBars" }
    for _, bar in ipairs(state.bars) do list[#list + 1] = "bar" .. bar end
    return list
end

-- "Place 2 · Clock" on a bar (the parts list); "Place 3 · Add data" while it holds none; "Place 2" without a bar.
function Registry.PlaceLabel(slot, bar)
    local label = P.Tr("Place %d"):format(slot)
    local source = bar and PlaceSource(P.S.Config(ID), bar, slot)
    if not source then return bar and label .. " - " .. P.Tr("Add data") or label end
    local name = P.Suite.DataTextSources[P.Suite.DataTextSourceIndex[source]]
    return name and label .. " - " .. P.Tr(name) or label
end

-- Settings whose All settings row carries more than the catalog control (DataTextsShellEditors).
local ROW_EDITORS = { trackAltGold = "goldRow" }

local function Capital(key) return key:sub(1, 1):upper() .. key:sub(2) end

-- A shared style setting's own-style copy: the bar's key, its conditions on the bar's own keys.
function Registry.Twin(record, scope)
    local twin = {}
    for field, value in pairs(record) do twin[field] = value end
    twin[1], twin[2], twin[3], twin.style, twin.own = "bar*" .. Capital(record[1]), scope, "bar*_appearance", nil, true
    local key, value = (record.requires or ""):match("^([^=~]+)(.*)$")
    if key and Styled()[key] then twin.requires = "bar*" .. Capital(key) .. value end
    if record.showWhen then
        twin.showWhen = record.showWhen:gsub("([%w_]+)(!?=)", function(name, operator)
            if Styled()[name] then return "bar*" .. Capital(name) .. operator end
        end)
    end
    return twin
end

-- Bar keys ("*") become one family member per configured bar; a style setting gets its own-style
-- copy right after it.
local function Expand(rows, families)
    for _, row in ipairs(rows) do
        if type(row[2]) == "string" then
            if row.index then row[2] = P.Tr(row[2]):format(row.index) end
        else
            local count = #row
            for i = 2, count do
                local record = row[i]
                if record[1]:find("*", 1, true) then record[2] = families.bar end
                -- Only inline rows follow the source. Icon color stays searchable behind the section dots.
                if record.sources and not record[1]:find("IconColor$") then
                    local indices = {}
                    for source in record.sources:gmatch("%S+") do
                        indices[#indices + 1] = P.Suite.DataTextSourceIndex[source]
                    end
                    record.showWhen = record[1]:match("^bar%*Slot%d+") .. "=" .. table.concat(indices, "|")
                end
                if record.control == "hideWhen" then record.editor = "hideWhen" end
                record.editor = record.editor or ROW_EDITORS[record[1]]
                if record.style then
                    local direct = P.LinkedText and P.LinkedText.BarText(record[1])
                    row[#row + 1] = Registry.Twin(record, direct and families.bar or families.own)
                end
            end
        end
    end
    return rows
end

-- The bits and families of the configured bars: every bar, and the bars with their own style.
local function Families(bits, wide)
    local all, own, families = 0, 0, { bar = { byBit = {} }, own = { byBit = {} } }
    local styledBits = wide and { [bits.allBars] = true }
    local function Add(list, bar, bit)
        local token = tostring(bar)
        list[#list + 1], list[#list + 2], list.byBit[bit] = token, bit, token
    end
    for _, bar in ipairs(state.bars) do
        local bit = bits["bar" .. bar]
        if not wide then all = all + bit end
        Add(families.bar, bar, bit)
        if state.own[bar] then
            if wide then styledBits[bit] = true else own = own + bit end
            Add(families.own, bar, bit)
        end
    end
    -- Each single bar's power of two remains exact. A sum of more than 52 such bits does not.
    if wide then
        return { bar = function(bit) return bit ~= bits.allBars end, allBars = bits.allBars,
            style = function(bit) return styledBits[bit] == true end }, families
    end
    return { bar = all, allBars = bits.allBars, style = bits.allBars + own }, families
end

local function Chunk(raw)
    return function(bits, all)
        local scoped, families = Families(bits, type(all) == "function")
        return Expand(raw(scoped, all), families)
    end
end

local chunks = {}
for index, raw in ipairs(Data) do chunks[index] = Chunk(raw) end

Registry.spec = {
    page = "suite_dataTexts", prefix = PREFIX, global = "bar",
    homes = function() return P.DataTextsHomesData end,
    scopes = Scopes, scopeLabels = ScopeLabel, wideScopes = true,
    data = chunks, raw = Data,
    keyFor = function(key, scope, bar) return Registry.KeyFor(key, scope, bar) end,
    templateOf = Registry.TemplateOf, legacyTarget = Registry.LegacyTarget, sectionScope = Registry.SectionScope,
    storedScope = function(key) return key:match("^(bar%d+)%u") end,
    groupTitles = function() return Data.Layout().groupTitles end,
    -- The data file loads first (the Options TOC lists it before this file).
    listGroups = Data.Layout().listGroups,
    legacy = LegacyMap, dropped = function() return Data.Dropped() end, hints = function() return Data.Hints() end,
    inspectorState = "MSUF_Suite_DataTextsInspector", searchResolver = "MSUF_Suite.DataTextsSearch",
    searchTexts = { otherKinds = "Other bars" },
}

-- Registers the data again when the configured bars changed (a bar added or removed, a profile
-- switch): the indexes and the shell's cached lists rebuild on the next lookup. True when changed.
function Registry.Sync(force)
    local bars, signature, own = ConfiguredBars()
    if signature == state.signature and not force then return false end
    state.bars, state.signature, state.own = bars, signature, own
    Registry.registry = P.EditorRegistry.Register(ID, Registry.spec)
    local mod = P.EditorRegistry.Module(ID)
    mod.listDefs, mod.listGroups, mod.presenceCache = nil, nil, nil
    mod.homesIndex = nil -- section plans refer to the old bars and style scopes
    if mod.searchState then mod.searchState.index = nil end
    if mod.scope and mod.scope ~= "allBars" and not BarOf(mod.scope) then mod.scope = nil end
    return true
end

Registry.registry = P.EditorRegistry.Register(ID, Registry.spec)
