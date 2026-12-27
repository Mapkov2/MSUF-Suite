-- Registry contract of the DataTexts editor (Suite pattern v2): DataTextsRegistryData.lua,
-- DataTextsRegistry.lua and DataTextsPreviewMeta.lua against the real catalog, on Mainline and
-- WoW Forever (both load here, one after the other). Until Menu/EditorRegistry.lua is in this
-- tree, a stand-in Register keeps the spec and this file builds the index the way the shared
-- registry does. Checked:
--  * every dataTexts catalog rule (registered bars, a legacy bar, a dynamic bar with places 7-12)
--    has exactly one home, or a drop reason on this client; every listed key is a catalog rule;
--  * the global part keeps <= 25 rows, <= 4 groups and <= 8 Basics; every part <= 8 Basics;
--    groups keep their order and are never empty; geometry flags use the shared vocabulary;
--  * every old section id of the page (static, per bar, per place, and the old search targets of
--    every rule) still lands on a part and group;
--  * the part handles are the preview's handle ids and the preview metadata names registry keys;
--  * All bars holds the shared settings only, a bar only its own (a style setting's own-style copy
--    only on a bar with its own style); "All bars" is the first scope.
-- usage: lua suite_datatexts_registry_contract.lua <root> [verbose]
local root = assert(arg[1]):gsub("\\", "/")
local verbose = arg[2] == "verbose"
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local PAGE_DIR = root .. "/MSUF_Suite_Options/Pages/DataTexts/"
local ORDER = { size = 1, look = 2, colors = 3, text = 4, shown = 5 }
local GEOMETRY = { x = true, y = true, width = true, height = true, size = true, layer = true }
-- Scopes: bar = a bar on the shared style, allBars, own = a bar with its own style.
local BITS, ALL = { bar = 1, allBars = 2, own = 4 }, 7
local RAW_BITS = { bar = 5, allBars = 2, style = 6 }
local function Has(bits, bit) return bits % (bit + bit) >= bit end

local function LoadCatalog(flavor)
    MSUF_NS, SlashCmdList = {}, SlashCmdList or {}
    WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
    InCombatLockdown = function() return false end
    GameEvent = flavor == "Forever" and { RegisterCamelotEvents = function() end } or nil
    local ns = {}
    for _, file in ipairs(Support.TocFiles(root, "MSUF_Suite")) do
        if file:match("%.lua$") then assert(loadfile(root .. "/MSUF_Suite/" .. file))("MSUF_Suite", ns) end
        if file == "Core/Suite.lua" then break end
    end
    assert(ns.Client.isForever == (flavor == "Forever"), "fixture: wrong client for " .. flavor)
    return ns
end

local function LoadPage(ns, config)
    local P, captured = { Suite = ns, S = { Config = function() return config end } }, {}
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/MergedRows.lua"))("MSUF_Suite_Options", P)
    P.EditorRegistry = { Register = function(id, spec)
        captured.id, captured.spec = id, spec
        return { id = id }
    end, Module = function() return {} end }
    P.Tr = function(text) return text end
    for _, name in ipairs({ "DataTextsRegistryData", "DataTextsHomesData", "DataTextsRegistry", "DataTextsPreviewMeta", "DataTextsPreviewIcons" }) do
        assert(loadfile(PAGE_DIR .. name .. ".lua"))("MSUF_Suite_Options", P)
    end
    assert(captured.id == "dataTexts" and captured.spec == P.DataTextsRegistry.spec, "the registry did not register dataTexts")
    return P, captured.spec
end

-- The index the shared registry builds (Menu/EditorRegistry.lua Build): parts, groups, owners.
local function Index(spec, client, R)
    local index = { parts = {}, byKey = {}, owner = {}, duplicates = {}, client = client, dropped = {} }
    local part
    -- spec.raw: the template rows (spec.data expands bar keys into one family member per bar).
    for _, chunk in ipairs(spec.raw or spec.data) do
        for _, row in ipairs(chunk(RAW_BITS, ALL)) do
            if type(row[2]) == "string" then
                part = { key = row[1], label = row[2], listGroup = row[3], applies = row[4], row = row, groups = {} }
                assert(not index.byKey[part.key], "part listed twice: " .. part.key)
                index.parts[#index.parts + 1], index.byKey[part.key] = part, part
            else
                local last = part.groups[#part.groups]
                local group = last and last.id == row[1] and last or { id = row[1], part = part, records = {} }
                if group ~= last then part.groups[#part.groups + 1] = group end
                local records = {}
                for i = 2, #row do
                    records[#records + 1] = row[i]
                    -- The own-style copy the registry adds (DataTextsRegistry Expand).
                    if row[i].style then records[#records + 1] = R.Twin(row[i], BITS.own) end
                end
                for _, record in ipairs(records) do
                    record.group = group
                    group.records[#group.records + 1] = record
                    if index.owner[record[1]] then index.duplicates[#index.duplicates + 1] = record[1] end
                    index.owner[record[1]] = record
                end
            end
        end
    end
    for _, entry in ipairs(spec.dropped()) do
        for i = 3, #entry do
            for key in entry[i]:gmatch("%S+") do index.dropped[key] = entry end
        end
    end
    return index
end

local function OnClient(record, client) return not record.client or record.client == client end
local function Dropped(index, key)
    local entry = index.dropped[key]
    if entry and (not entry.client or entry.client == index.client) then return entry[2], entry[1] end
end

-- The shared registry's row id (Registry.RowId): nil = no row; geometry = one row per group.
local function RowId(record, client)
    if record.noControl or record.previewOnly then return nil end
    local hidden = record.hidden
    if (hidden == true or hidden == client) and not record.editor then return nil end
    if record.geometry then return "geometry:" .. record.group.id end
    local editor = record.editor
    if editor and editor:find("^overlay:") then return editor end
    return record.control or record[1]
end

local function Limits(index, part, client)
    for scope, bit in pairs(BITS) do
        if Has(part.applies, bit) then
            local rows, count, basics, groups = {}, 0, 0, 0
            for _, group in ipairs(part.groups) do
                local used = false
                for _, record in ipairs(group.records) do
                    if Has(record[2], bit) and OnClient(record, client) then
                        used = true
                        if record.basics then basics = basics + 1 end
                        local row = RowId(record, client)
                        if row and not rows[row] then rows[row], count = true, count + 1 end
                    end
                end
                if used then groups = groups + 1 end
            end
            assert(basics <= 8, ("%s has %d Basics on %s"):format(part.key, basics, scope))
            if part.listGroup == "global" then
                assert(count <= 25 and groups <= 4, ("global part: %d rows, %d groups on %s"):format(count, groups, scope))
                if verbose then print(("  global on %s: %d rows, %d groups, %d Basics"):format(scope, count, groups, basics)) end
            end
        end
    end
end

local function Shape(index, P, client)
    local titles, lists = {}, {}
    local groupTitles = P.DataTextsRegistry.spec.groupTitles()
    for i = 1, #groupTitles, 2 do titles[groupTitles[i]] = groupTitles[i + 1] end
    for _, group in ipairs(P.DataTextsRegistry.spec.listGroups) do lists[group.id] = true end
    assert(index.parts[1].key == P.DataTextsRegistry.spec.global and index.parts[1].listGroup == "global",
        "the global part is not first")
    for _, part in ipairs(index.parts) do
        assert(lists[part.listGroup], part.key .. " sits in an unknown list group " .. tostring(part.listGroup))
        assert(not part.row.parent or index.byKey[part.row.parent], part.key .. " has an unknown parent")
        local rank, presence = 0, {}
        for _, group in ipairs(part.groups) do
            assert(#group.records > 0, part.key .. " " .. group.id .. " is empty")
            local own = ORDER[group.id] or 6
            assert(own >= rank, part.key .. ": group " .. group.id .. " is out of order")
            rank = own
            assert(ORDER[group.id] or titles[group.id], "group " .. group.id .. " has no title")
            for _, record in ipairs(group.records) do
                assert(not record.geometry or GEOMETRY[record.geometry] and not record.number and not record.basics,
                    record[1] .. ": bad geometry flags")
                assert(not record.anchor or record.anchor == "grid", record[1] .. ": anchor flag")
                assert(not record.hint or P.DataTextsRegistry.spec.hints()[record.hint], record[1] .. ": unknown hint")
                for scope, bit in pairs(BITS) do
                    if record.presence and OnClient(record, client) and Has(record[2], bit) then
                        presence[scope] = (presence[scope] or 0) + 1
                    end
                end
            end
        end
        for scope, count in pairs(presence) do
            assert(count <= 1, part.key .. " has two switches on " .. scope)
            assert(not part.row.locked, part.key .. " is locked but has a switch")
        end
        Limits(index, part, client)
    end
end

-- The catalog rules of the module: registered (bars 1-3, places 1-6), a legacy bar (7) and a
-- dynamic bar (13), each with places 1-12.
local function CatalogKeys(ns, config)
    local spec, keys = ns.SuiteCatalog.dataTexts, {}
    for _, rule in ipairs(spec.controls) do keys[rule.key] = rule end
    for _, bar in ipairs({ 1, 7, 13 }) do
        for _, rule in ipairs(ns.DataTextBarControls(config, bar)) do keys[rule.key] = rule end
    end
    return keys, spec.rules
end

local function Coverage(index, P, ns, config, client)
    local R = P.DataTextsRegistry
    local keys, rules = CatalogKeys(ns, config)
    local mapped, dropped, used = 0, 0, {}
    for key in pairs(keys) do
        local template = R.TemplateOf(key)
        local record = index.owner[template]
        local reason = Dropped(index, key)
        if record and OnClient(record, client) then
            assert(not reason, key .. " is mapped and dropped")
            mapped, used[template] = mapped + 1, true
        else
            assert(reason and reason ~= "", key .. " is neither mapped nor dropped with a reason")
            assert(not reason:find("%.lua") and not reason:find("/", 1, true), key .. ": drop reason holds a path")
            dropped = dropped + 1
        end
    end
    for template, record in pairs(index.owner) do
        if OnClient(record, client) then
            assert(used[template], "the registry lists " .. template .. ", which no catalog rule reaches")
            for _, scope in ipairs({ "bar", "allBars", "own" }) do
                local key = Has(record[2], BITS[scope]) and R.KeyFor(template, scope == "own" and "bar" or scope, 13)
                if key then assert(rules[key], template .. " resolves to " .. key .. ", which the catalog lacks") end
            end
        end
    end
    assert(#index.duplicates == 0, "keys listed twice: " .. table.concat(index.duplicates, ", "))
    return mapped, dropped
end

local function KeyRoundTrip(P, config)
    local R = P.DataTextsRegistry
    assert(R.TemplateOf("bar13Slot12Scale") == "bar*Slot12Scale" and select(3, R.TemplateOf("bar13Slot12Scale")) == 12,
        "place keys lost their place")
    assert(R.TemplateOf("bar400000Width") == "bar*Width" and select(2, R.TemplateOf("bar400000Width")) == 400000)
    assert(R.TemplateOf("bar13BackgroundColor") == "bar*BackgroundColor", "own-style keys did not reach their own row")
    assert(R.TemplateOf("bar13Layout") == "bar*Layout" and R.TemplateOf("barIds") == "barIds")
    assert(R.KeyFor("bar*Width", "allBars", 13) == nil and R.KeyFor("bar*Slot3Scale", "bar", 13) == "bar13Slot3Scale")
    assert(R.KeyFor("bar*BackgroundColor", "bar13") == "bar13BackgroundColor" and R.KeyFor("backgroundColor", "bar13") == "backgroundColor")
    -- The preview draws a bar from its own copy only while it has its own style.
    config.bar13StyleOverride = false
    assert(R.StyleKey(13, "backgroundColor") == "backgroundColor", "a shared-style bar draws its own key")
    config.bar13StyleOverride = true
    assert(R.StyleKey(13, "backgroundColor") == "bar13BackgroundColor", "an own-style bar draws the shared key")
    assert(R.StyleKey(13, "clockSource") == "clockSource" and R.StyleKey(nil, "backgroundColor") == "backgroundColor")
    config.bar13StyleOverride = nil
    -- Per-bar scopes (one scope per configured bar): the scope names its bar.
    assert(R.KeyFor("bar*Width", "bar13") == "bar13Width" and R.KeyFor("bar*Slot2Scale", "bar7") == "bar7Slot2Scale",
        "a bar scope did not name its bar")
    assert(R.BarOf("bar13") == 13 and R.BarOf("allBars") == nil and R.BarOf("bar") == nil)
    assert(R.SectionScope("suite_dataTexts_bar2_slot3_details") == "bar2" and R.SectionScope("suite_dataTexts_bar13") == "bar13",
        "an old per-bar section id did not name its bar scope")
    assert(R.SectionScope("suite_dataTexts_appearance") == "allBars" and R.SectionScope("suite_dataTexts_clock") == "allBars",
        "a module-wide old id did not open All bars")
end

-- The section id the old page gave each rule (P.DataTextSearchTarget, DataTextsWorkspace.lua).
local function OldSection(rule)
    local bar, slot = rule.key:match("^bar(%d+)Slot(%d+)")
    if bar then
        local block = "bar" .. bar .. "Slot" .. slot
        local data = rule.key == block or rule.key == block .. "MenuLabel" or rule.key == block .. "MenuSound"
        return "suite_dataTexts_bar" .. bar .. "_slot" .. slot .. (data and "" or "_details")
    end
    bar = rule.key:match("^bar(%d+)")
    if not bar then return rule.section and "suite_dataTexts_" .. rule.section end
    if rule.key:find("LoadCond", 1, true) or rule.key == "bar" .. bar .. "Visibility" then
        return "suite_dataTexts_bar" .. bar .. "_visibility"
    end
    if rule.key == "bar" .. bar .. "Name" or rule.key == "bar" .. bar .. "Enabled" then return "suite_dataTexts_bar" .. bar end
    return "suite_dataTexts_bar" .. bar .. "_appearance"
end

local function Lands(index, P, id, client)
    local R = P.DataTextsRegistry
    local part, group, info = R.LegacyTarget(id)
    assert(part and index.byKey[part], id .. " lands on no part")
    local home
    for _, candidate in ipairs(index.byKey[part].groups) do if candidate.id == group then home = candidate end end
    assert(home, id .. " lands on no group of " .. part)
    local any = false
    for _, record in ipairs(home.records) do any = any or OnClient(record, client) end
    assert(any, id .. " lands on " .. part .. " " .. group .. ", which is empty on this client")
    local short = id:gsub("^suite_dataTexts_", "")
    assert(R.spec.legacy()[short] == part .. " " .. group, id .. ": the framework table disagrees")
    return part, group, info
end

local function Legacy(index, P, ns, config, client)
    local R = P.DataTextsRegistry
    local statics = { "dataTexts_module", "presets", "minimizedWindows", "appearance", "textStyle", "clock",
        "warnings", "coordinates", "sources", "gold" }
    if client == "forever" then statics[#statics + 1] = "supplies" end
    for _, id in ipairs(statics) do Lands(index, P, "suite_dataTexts_" .. id, client) end
    -- Old ids of bars the editor does not list (removed, never configured) open nothing.
    for _, id in ipairs({ "bar400000", "bar5", "bar5_slot3", "bar400000_presets", "bar6_appearance" }) do
        assert(R.LegacyTarget("suite_dataTexts_" .. id) == nil, id .. " opened a bar that is not configured")
    end
    for _, bar in ipairs({ 1, 13 }) do
        for _, suffix in ipairs({ "", "_presets", "_appearance", "_visibility", "_slot1", "_slot12", "_slot6_details" }) do
            local _, _, info = Lands(index, P, "suite_dataTexts_bar" .. bar .. suffix, client)
            assert(info.bar == bar and info.scope == "bar", "bar" .. bar .. suffix .. " lost its bar")
        end
    end
    local part, group, info = Lands(index, P, "suite_dataTexts_bar2_slot12", client)
    assert(part == "place12" and group == "data" and info.slot == 12, "bar2_slot12 did not land on Bar 2 > Place 12")
    assert(select(3, Lands(index, P, "suite_dataTexts_appearance", client)).scope == "allBars", "shared style lost its scope")
    assert(select(3, Lands(index, P, "suite_dataTexts_bar3_presets", client)).overlay == "presets")
    assert(R.LegacyTarget("suite_dataTexts_bar2_slot13") == nil and R.LegacyTarget("suite_dataTexts_nothing") == nil)
    local keys = CatalogKeys(ns, config)
    local count = 0
    for key, rule in pairs(keys) do
        local id = OldSection(rule)
        if id and not Dropped(index, key) then
            Lands(index, P, id, client)
            count = count + 1
        end
    end
    if verbose then print(("  %d old search targets land"):format(count)) end
end

local function Handles(index, P)
    local meta, seen = P.DataTextsPreviewMeta.handles, {}
    for _, part in ipairs(index.parts) do
        for handle in (part.row.handles or ""):gmatch("%S+") do
            local id = handle:gsub("%d+$", "#")
            local entry = assert(meta[id] or meta[handle], part.key .. ": handle " .. handle .. " is not a preview handle")
            assert(entry.part:gsub("#", handle:match("%d+$") or "") == part.key, handle .. " selects " .. entry.part)
            seen[id] = true
        end
    end
    local function Key(template, wanted)
        local slot = template:find("#", 1, true) and "3" or nil
        local key = slot and template:gsub("#", slot) or template
        local record = assert(index.owner[key], "preview metadata names " .. template .. ", which the registry lacks")
        assert(wanted == "number" and record.number or record.geometry == wanted, template .. " is not registered as " .. wanted)
    end
    for id, entry in pairs(meta) do
        assert(seen[id], "preview handle " .. id .. " belongs to no part")
        local move, resize = entry.move or {}, entry.resize or {}
        for axis in ("x y"):gmatch("%S+") do if move[axis] then Key(move[axis], axis) end end
        if move.docked then Key(move.docked, "y") end
        for _, name in ipairs({ "width", "height", "size" }) do if resize[name] then Key(resize[name], name) end end
        if entry.layer then Key(entry.layer.key, "layer") end
        if entry.thickness then Key(entry.thickness, "number") end
    end
end

-- The real expansion on the configured bars: All bars first; a bar lists its places with data and
-- the next free one; own-style copies only on the bars with their own style.
local function Scoped(P, config)
    local R, spec = P.DataTextsRegistry, P.DataTextsRegistry.spec
    config.bar7StyleOverride = true
    R.Sync()
    local scopes = spec.scopes()
    assert(scopes[1] == "allBars" and scopes[2] == "bar1", "All bars is not the first tab")
    local bits, all = {}, 0
    for i, scope in ipairs(scopes) do
        bits[scope] = 2 ^ (i - 1)
        all = all + bits[scope]
    end
    local parts, owners = {}, {}
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk(bits, all)) do
            if type(row[2]) == "string" then
                parts[row[1]] = row[4]
            else
                for i = 2, #row do
                    local record = row[i]
                    if type(record[2]) == "table" then
                        for member = 1, #record[2], 2 do owners[record[1]:gsub("%*", record[2][member])] = record[2][member + 1] end
                    else
                        owners[record[1]] = record[2]
                    end
                end
            end
        end
    end
    -- Filled places appear as rows. Empty places stay in both searches and the add button targets the first.
    assert(R.PlaceListed(1, 3) and not R.PlaceListed(1, 4) and R.FirstFreePlace(1) == 4, "bar 1 lists the wrong places")
    assert(not R.PlaceListed(13, 1) and R.FirstFreePlace(13) == 1, "an empty bar lists a placeholder")
    assert(Has(parts.place12, bits.bar13) and owners.bar13Slot1Scale and owners.bar13Slot12Scale, "a place lost its settings")
    assert(owners.bar7BackgroundColor == bits.bar7 and owners.bar1BackgroundColor == nil, "own-style copies on the wrong bars")
    assert(owners.backgroundColor == bits.allBars and owners.clockSource == bits.allBars, "a shared setting shows on a bar")
    assert(Has(parts.background, bits.bar7) and not Has(parts.background, bits.bar1), "style parts on a shared-style bar")
    assert(not Has(parts.dataOptions, bits.bar1) and Has(parts.dataOptions, bits.allBars), "module settings on a bar")
    assert(R.PlaceLabel(1, 1):find("Place 1", 1, true) and R.PlaceLabel(4, 1):find("Add data", 1, true), "place labels")
    config.bar7StyleOverride = nil
    R.Sync()
end

-- The catalog coverage above is independent of the homes. Count every registry key on
-- each scope, including the header switches, preview fields and all twelve places.
local function CheckHomes(index, spec, client)
    local data = assert(spec.homes(), "missing homes")
    local homes, owners, sections, assigned = {}, {}, {}, {}
    for _, home in ipairs(data.homes) do
        assert(not homes[home.key], home.key)
        homes[home.key], sections[home.key] = home, {}
        for _, name in ipairs(home.sections) do
            local title = name:gsub("^[+~]", "")
            assert(not sections[home.key][title], title)
            sections[home.key][title] = true
        end
        for _, part in ipairs(home.parts) do
            assert(index.byKey[part] and not owners[part], part)
            owners[part] = home
        end
    end
    for part, rules in pairs(data.rules) do
        local home = assert(owners[part], part)
        for name, keys in pairs(rules) do
            local dest, title = name:match("^([^/]+)/(.+)$")
            assert(sections[dest or home.key][title or name], name)
            for key in keys:gmatch("%S+") do
                local record = assert(index.owner[key], "unknown setting " .. key)
                assert(record.group.part.key == part and not assigned[key], "wrong or duplicate home " .. key)
                assigned[key] = name
            end
        end
    end
    for _, part in ipairs(index.parts) do assert(owners[part.key], part.key) end
    for scope, bit in pairs(BITS) do
        local count = 0
        for key, record in pairs(index.owner) do
            if OnClient(record, client) and Has(record[2], bit) then
                local part = record.group.part
                assert(Has(part.applies, bit), key)
                local dest = assigned[key]
                if record.geometry or record.noControl or record.presence and owners[part.key].switch == part.key then
                    assert(not dest, "duplicate preview, header or switch " .. key)
                else
                    assert(dest, scope .. " missing setting " .. key)
                end
                count = count + 1
            end
        end
        assert(count > 0, scope)
    end
end

local function Homes(index, spec, client)
    CheckHomes(index, spec, client)
    local rules = spec.homes().rules.bar
    local saved = rules.Style
    for _, change in ipairs({ "", saved .. " unknownKey" }) do
        rules.Style = change
        local thread = coroutine.create(CheckHomes)
        local ok, message = coroutine.resume(thread, index, spec, client)
        assert(not ok and message:find("setting"), "bad homes accepted: " .. tostring(message))
    end
    rules.Style = saved
end

local totals = {}
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local ns = LoadCatalog(flavor)
    local config = { barIds = "1,2,3,7,13", bar7Enabled = true, bar13Enabled = true }
    local P, spec = LoadPage(ns, config)
    local client = ns.Client.isForever and "forever" or "retail"
    -- The native simulator preserves a matched placeholder when the replacement is a number.
    -- Require the registry to render the slot and the bar as text on either Lua implementation.
    local gsub = string.gsub
    string.gsub = function(input, pattern, replacement, ...)
        assert(type(replacement) ~= "number", "numeric replacement leaves a literal registry placeholder")
        return gsub(input, pattern, replacement, ...)
    end
    local index = Index(spec, client, P.DataTextsRegistry)
    assert(index.byKey.place3 and index.owner["bar*Slot3"])
    assert(P.DataTextsRegistry.KeyFor("bar*Slot3", "bar1") == "bar1Slot3")
    string.gsub = gsub
    local sources = " " .. index.owner["bar*Slot3IconColor"].sources .. " "
    for _, source in ipairs({ "specialization", "specLoot", "clock" }) do
        local expected = source == "specialization" or (source == "specLoot" and flavor == "Mainline")
        local allowed = sources:find(" " .. source .. " ", 1, true) ~= nil
        local width = P.DataTextsPreviewIcons.Width(source)
        assert(allowed == expected and width == (expected and 18 or 0),
            ("%s %s: icon color %s, preview width %d"):format(flavor, source, tostring(allowed), width))
    end
    if verbose then print(flavor .. ":") end
    Shape(index, P, client)
    Homes(index, spec, client)
    local mapped, dropped = Coverage(index, P, ns, config, client)
    KeyRoundTrip(P, config)
    Legacy(index, P, ns, config, client)
    Handles(index, P)
    Scoped(P, config)
    totals[#totals + 1] = ("%s %d mapped, %d dropped, %d parts"):format(flavor, mapped, dropped, #index.parts)
    if verbose then print("  " .. totals[#totals]) end
end
print("suite_datatexts_registry_contract: ok (" .. table.concat(totals, "; ") .. ")")
