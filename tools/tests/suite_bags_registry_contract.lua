-- Bags editor registry contract (Suite editor pattern v2): on Mainline and
-- Forever every catalog rule the Bags page shows or owns (bags and the eight
-- helper modules) sits in exactly one part and group or is dropped with a
-- reason; the global part keeps <= 25 rows and <= 4 groups, no part has more
-- than 8 Basics, groups keep their order and are never empty, geometry keys
-- are never controls, every old section id of the page lands on a group with
-- settings, and every part handle and geometry key is in P.BagsPreviewMeta.
-- Loads the real catalog. Uses Menu/EditorRegistry.lua when the copy has it,
-- else a stand-in Register that only captures the spec.
-- usage: lua suite_bags_registry_contract.lua <root> [verbose]
local root = assert(arg[1]):gsub("\\", "/")
local verbose = arg[2] == "verbose"
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local PAGE_DIR = root .. "/MSUF_Suite_Options/Pages/Bags/"
local IDS = { "bags", "inventoryArchive", "restockPlanner", "craftShopping", "bankTransfer", "currencyGoals",
    "inventoryProtection", "lootVendorRules", "cheapestItem" }
local CANONICAL = { size = 1, look = 2, colors = 3, text = 4, shown = 5 }
local GEOMETRY = { x = true, y = true, width = true, height = true, size = true, layer = true }
local TEXT_SIZES = { itemLevelSize = true, itemCountSize = true, upgradeTextSize = true, equipmentSetNameSize = true,
    keystoneLevelSize = true, keystoneDungeonSize = true }
local SCALES = { windowScale = true, bankWindowScale = true }
local CELLS = { inventoryColumns = true, inventoryRows = true }
local LINES = { backpackBorderWidth = true, slotBorderWidth = true, emptySlotBorderWidth = true }

local function Catalog(flavor)
    local env = setmetatable({ MSUF_NS = {}, WOW_PROJECT_ID = 1, WOW_PROJECT_MAINLINE = 1, SlashCmdList = {},
        UnitClass = function() return "Hunter", "HUNTER" end,
        InCombatLockdown = function() return false end }, { __index = _G })
    env._G = env
    if flavor == "Forever" then env.GameEvent = { RegisterCamelotEvents = function() end } end
    local ns = {}
    for _, file in ipairs(Support.TocFiles(root, "MSUF_Suite")) do
        if file:match("%.lua$") then
            local chunk = assert(loadfile(root .. "/MSUF_Suite/" .. file))
            setfenv(chunk, env)
            chunk("MSUF_Suite", ns)
        end
        if file == "Core/Suite.lua" then break end
    end
    assert(ns.Client.isForever == (flavor == "Forever"), "catalog loaded for the wrong client: " .. flavor)
    return ns
end

local function LoadPage(isForever, order, ns)
    -- The framework reads the catalog (a catalog color has no row).
    local P, captured = { Suite = { Client = { isForever = isForever }, BagsBorderStyle = ns.BagsBorderStyle },
        catalog = ns.SuiteCatalog }, nil
    local framework = io.open(root .. "/MSUF_Suite_Options/Menu/EditorRegistry.lua", "rb")
    if framework then
        framework:close()
        assert(loadfile(root .. "/MSUF_Suite_Options/Menu/EditorRegistry.lua"))("MSUF_Suite_Options", P)
        local register = P.EditorRegistry.Register
        P.EditorRegistry.Register = function(id, spec)
            captured = { id = id, spec = spec, registry = register(id, spec) }
            return captured.registry
        end
    else
        P.EditorRegistry = { Register = function(id, spec) captured = { id = id, spec = spec } end }
    end
    -- The page registers through the editor shell (it makes the editor parts at load);
    -- the stand-in keeps the data path and the adapter it hands over.
    P.EditorShell = { Register = function(id, spec, adapter)
        local registry = P.EditorRegistry.Register(id, spec)
        captured.adapter = adapter
        return registry
    end }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/MergedRows.lua"))("MSUF_Suite_Options", P)
    for _, name in ipairs(order) do assert(loadfile(PAGE_DIR .. name))("MSUF_Suite_Options", P) end
    return assert(captured, "the page never registered its editor data"), P
end

local function OnClient(record, client) return not record.client or record.client:lower() == client end

-- Parts in order with their groups and records, as the framework reads them.
local function Index(spec, client)
    local parts, byKey, owner, current = {}, {}, {}, nil
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk({ all = 1 }, 1)) do
            if type(row[2]) == "string" then
                local classHidden = row[1] == "petFood" and row[4] == 0
                assert((row[4] == 1 or classHidden) and not byKey[row[1]], "part row " .. row[1] .. " is malformed or listed twice")
                current = { key = row[1], row = row, groups = {}, byId = {} }
                parts[#parts + 1], byKey[row[1]] = current, current
            else
                local id, last = row[1], current.groups[#current.groups]
                local group = last and last.id == id and last
                assert(group or not current.byId[id], current.key .. ": group " .. id .. " appears twice")
                if not group then
                    group = { id = id, records = {}, total = 0 }
                    current.groups[#current.groups + 1], current.byId[id] = group, group
                end
                for i = 2, #row do
                    local record = row[i]
                    assert(not owner[record[1]], "key listed twice: " .. record[1])
                    owner[record[1]] = { part = current, group = group, record = record }
                    group.total = group.total + 1
                    if OnClient(record, client) then group.records[#group.records + 1] = record end
                end
            end
        end
    end
    return parts, byKey, owner
end

local function CheckCoverage(ns, owner, dropped, flavor)
    local seen = {}
    for _, id in ipairs(IDS) do
        for _, rule in ipairs(assert(ns.SuiteCatalog[id], "missing catalog module " .. id).controls) do
            local key = id == "bags" and rule.key or id .. ":" .. rule.key
            assert(owner[key] or dropped[key], flavor .. ": catalog rule not mapped or dropped: " .. key)
            assert(not (owner[key] and dropped[key]), flavor .. ": rule mapped and dropped: " .. key)
            seen[key] = true
        end
    end
    for key in pairs(owner) do assert(seen[key], flavor .. ": registry key is no catalog rule: " .. key) end
end

local function Rows(part)
    local rows, count, basics = {}, 0, 0
    for _, group in ipairs(part.groups) do
        for _, record in ipairs(group.records) do
            local row = record.geometry and "geometry:" .. group.id or not (record.noControl or record.hidden) and record[1]
            if row and not rows[row] then rows[row], count = true, count + 1 end
            if record.basics then basics = basics + 1 end
        end
    end
    return count, basics
end

local function CheckRecord(part, record, meta)
    local key, geometry = record[1], record.geometry
    assert(not geometry or GEOMETRY[geometry], key .. ": unknown geometry " .. tostring(geometry))
    assert(not (geometry and (record.number or record.basics or record.presence)), key .. ": a geometry key is a control")
    -- Owner rule 3 (P3, 2026-12-01; replaces CONSISTENCY G2 here): a size with a frame in the
    -- preview is edited there (text grips over the drawn text, window and bank grips), never an
    -- inspector control; the window's cells name themselves on the geometry line (kind size).
    assert(not (TEXT_SIZES[key] or SCALES[key] or CELLS[key]) or geometry == "size",
        key .. ": a text size, window size or cell count must be a preview-edited size")
    assert(not LINES[key] or record.number and not geometry, key .. ": line thickness stays a number field")
    assert(not record.noControl or record.keep or record.presence and part.row.presence == key, key .. ": a data key without a control must survive a part reset")
    if geometry then
        local found = false
        for _, handle in pairs(meta.handles) do
            for _, axis in pairs(handle.resize or {}) do found = found or axis.key == key end
            for _, value in pairs(handle.move or {}) do found = found or value == key end
        end
        assert(found, key .. ": geometry key missing from P.BagsPreviewMeta")
    end
end

local function CheckParts(spec, parts, byKey, meta, flavor)
    local listGroups = {}
    for _, group in ipairs(spec.listGroups) do listGroups[group.id] = true end
    assert(parts[1].key == spec.global and parts[1].row[3] == "global", "the global part is not pinned first")
    for _, part in ipairs(parts) do
        local row = part.row
        assert(part == parts[1] or listGroups[row[3]], part.key .. ": unknown list group " .. tostring(row[3]))
        assert(not row.parent or byKey[row.parent], part.key .. ": unknown parent " .. tostring(row.parent))
        assert(not row.checklist or byKey[row.checklist], part.key .. ": unknown checklist parent " .. tostring(row.checklist))
        for handle in (row.handles or ""):gmatch("%S+") do
            assert(meta.handles[handle] and meta.handles[handle].part == part.key, part.key .. ": handle " .. handle)
        end
        local last, shown = 0, 0
        for _, group in ipairs(part.groups) do
            local order = CANONICAL[group.id] or 6
            assert(order >= last, part.key .. ": group " .. group.id .. " out of order")
            last = order
            for _, record in ipairs(group.records) do
                CheckRecord(part, record, meta)
                if record.presence then assert(row.presence == record[1], part.key .. ": presence mismatch") end
            end
            if #group.records > 0 then shown = shown + 1 end
        end
        local count, basics = Rows(part)
        assert(basics <= 8, flavor .. ": " .. part.key .. " has " .. basics .. " Basics")
        assert(row.client and row.client:lower() ~= (flavor == "Forever" and "forever" or "retail") or shown > 0,
            flavor .. ": " .. part.key .. " has no settings")
        if part == parts[1] then
            assert(count <= 25 and #part.groups <= 4, flavor .. ": global part " .. count .. " rows, " .. #part.groups .. " groups")
        end
        if verbose then print(flavor, part.key, count, basics, #part.groups) end
    end
end

-- Every section id the page builds today (catalog sections, module cards,
-- tool cards, QoL helpers, workspace tabs) lands on a group with settings.
local function OldSections(ns)
    local ids = { "suite_bags_bags_module", "tab:bags", "tab:appearance", "tab:layout", "tab:inventory", "tab:bank" }
    for _, id in ipairs(IDS) do
        local spec = ns.SuiteCatalog[id]
        for _, rule in ipairs(spec.controls) do
            if spec.page == "suite_bags" then
                ids[#ids + 1] = rule.section and "suite_bags_" .. rule.section or "suite_bags_" .. id .. "_module"
            else
                ids[#ids + 1] = "suite_qualityOfLife_" .. id .. "_" .. (rule.section or "module")
            end
        end
        if id ~= "bags" and spec.page == "suite_bags" then ids[#ids + 1] = "suite_bags_" .. id .. "_module" end
    end
    return ids
end

local function CheckLegacy(spec, ns, byKey, flavor, client)
    local legacy = spec.legacy()
    for _, sectionId in ipairs(OldSections(ns)) do
        local id = sectionId:sub(1, #spec.prefix) == spec.prefix and sectionId:sub(#spec.prefix + 1) or sectionId
        local home = assert(legacy[id], flavor .. ": old section id does not land: " .. sectionId)
        local partKey, groupId = home:match("^(%S+) (%S+)$")
        local part = assert(byKey[partKey], sectionId .. ": unknown part " .. tostring(partKey))
        local group = assert(part.byId[groupId], sectionId .. ": unknown group " .. tostring(groupId))
        -- A group of the other client's records only (craftShopping, lootVendorRules) has no settings here either.
        assert(#group.records > 0 or group.total > 0 or not OnClient(part.row, client),
            flavor .. ": " .. sectionId .. " lands on an empty group " .. home)
    end
end

local function CheckFramework(captured, parts, byKey, client)
    local registry = captured.registry
    if not registry then return end
    assert(#registry.Duplicates() == 0, "the framework found duplicate keys")
    assert(registry.Count(parts[1].key) <= 25, "the framework counts more than 25 global rows")
    for id, home in pairs(captured.spec.legacy()) do
        local part, group = registry.LegacySection(captured.spec.prefix .. id)
        local homePart = byKey[home:match("^(%S+)")]
        if OnClient(homePart.row, client) then
            assert(part and group and part.key .. " " .. group.id == home, "framework legacy lookup: " .. id)
        else
            -- A part of the other client only is not listed here (part row client).
            assert(part == nil and registry.Part(homePart.key) == nil, "the framework lists an other-client part: " .. id)
        end
    end
end

local function Run(flavor, order)
    local ns = Catalog(flavor)
    local captured, P = LoadPage(flavor == "Forever", order, ns)
    local spec = captured.spec
    assert(captured.id == "bags" and spec.page == "suite_bags" and spec.prefix == "suite_bags_" and spec.global == "window",
        "registration ids")
    assert(loadfile(PAGE_DIR .. "BagsPreviewMeta.lua"))("MSUF_Suite_Options", P)
    local client = flavor == "Forever" and "forever" or "retail"
    local parts, byKey, owner = Index(spec, client)
    assert(byKey.petFood.row[4] == (ns.SuiteCatalog.bags.rules.showPetFood.hidden and 0 or 1),
        "Pet food must be visible only for a Forever hunter")
    local dropped = spec.dropped()
    for key, reason in pairs(dropped) do
        assert(type(key) == "string" and type(reason) == "string" and reason ~= "", "drop without a reason: " .. tostring(key))
    end
    CheckCoverage(ns, owner, dropped, flavor)
    CheckParts(spec, parts, byKey, P.BagsPreviewMeta, flavor)
    CheckLegacy(spec, ns, byKey, flavor, client)
    CheckFramework(captured, parts, byKey, client)
    local keys = 0
    for _ in pairs(owner) do keys = keys + 1 end
    return keys, #parts
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local order = {}
    for _, line in ipairs(Support.TocFiles(root, "MSUF_Suite_EditorContent")) do
        local file = line:match("^%.%./MSUF_Suite_Options/Pages/Bags/(BagsRegistry%a*%.lua)$")
        if file then order[#order + 1] = file end
    end
    assert(#order == 2 and order[1] == "BagsRegistryData.lua" and order[2] == "BagsRegistry.lua",
        "the client must load the Bags registry data before registering its editor")
    local keys, parts = Run(flavor, order)
    print(("Bags registry: %s %d keys in %d parts, every rule once"):format(flavor, keys, parts))
end
