-- Registry contract of the damage meter page (pattern v2, phase 1): DamageMeterRegistry.lua +
-- DamageMeterRegistryData.lua + DamageMeterPreviewMeta.lua against the real catalog, on Retail and
-- WoW Forever. A stub Register captures the spec and this file builds the index with the
-- framework's rules independently (a second reading of Menu/EditorRegistry.lua's semantics):
--   every damageMeter catalog rule mapped exactly once or dropped (with a reason) on this client,
--   no unknown or duplicate key, global part <= 25 rows and <= 4 groups, basics <= 8 per part,
--   no empty part or group, group order, every old section id of the page lands on an existing
--   part and group, part handles are preview handle ids (DamageMeterPreviewMeta.lua), every
--   geometry key is edited by its part's handle, geometry never in basics.
-- usage: lua suite_damage_meter_registry_contract.lua <suite root>
local root = assert(arg[1]):gsub("\\", "/")
local function Check(flavor)
    local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
    MSUF_NS = {}
    WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
    SlashCmdList = {}
    InCombatLockdown = function() return false end
    local ns, addon = {}, "MSUF_Suite"
    for _, file in ipairs(Support.TocFiles(root, addon)) do
        if file:match("%.lua$") then assert(loadfile(root .. "/" .. addon .. "/" .. file))(addon, ns) end
        if file == "Core/Suite.lua" then break end
    end
    local catalog = assert(ns.SuiteCatalog.damageMeter, "no damageMeter catalog")
    local client = flavor == "forever" and "forever" or "retail"
    assert((ns.Client.isForever and "forever" or "retail") == client, "flavor stub did not take")

    -- The Options namespace the registry files see.
    local captured
    local P = { Tr = function(s) return s end, DamageMeterWindow = { ALL = "all" } }
    -- The page registers through the shell (P.EditorShell.Register(id, spec, adapter)); the real
    -- registry, rows and navigation are checked by suite_editor_shell_contract.lua (damageMeter)
    -- and suite_damage_meter_inspector_contract.lua.
    local function Capture(id, spec, adapter) captured = { id = id, spec = spec, adapter = adapter } return {} end
    local mod = { nav = { Reveal = function() return false end } }
    P.EditorRegistry, P.EditorShell = { Register = Capture, Module = function() return mod end }, { Register = Capture }
    local dir = root .. "/MSUF_Suite_Options/Pages/DamageMeter/"
    for _, file in ipairs({ "DamageMeterRegistryData.lua", "DamageMeterRegistry.lua", "DamageMeterPreviewMeta.lua" }) do
        assert(loadfile(dir .. file))("MSUF_Suite_Options", P)
    end
    assert(captured and captured.id == "damageMeter", "Register was not called for damageMeter")
    local spec, fails = captured.spec, {}
    local function Fail(text) fails[#fails + 1] = text end

    -- Build the index as the framework does.
    local scopes = spec.scopes
    local bits, all = {}, 0
    for i, scope in ipairs(scopes) do bits[scope] = 2 ^ (i - 1); all = all + bits[scope] end
    local titles = {}
    local base = { "size", "look", "colors", "text", "shown" }
    for _, id in ipairs(base) do titles[id] = true end
    local extra = spec.groupTitles()
    for i = 1, #extra, 2 do titles[extra[i]] = extra[i + 1] end
    local parts, byKey, owner, records = {}, {}, {}, {}
    local part
    local function Expand(template, token) return (template:gsub("%*", token, 1)) end
    local function Has(value, bit) return value % (bit + bit) >= bit end
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk(spec.unpack(bits, all))) do
            if type(row[2]) == "string" then
                part = { key = row[1], label = row[2], listGroup = row[3], applies = row[4], row = row, groups = {}, byId = {} }
                if byKey[part.key] then Fail("part twice: " .. part.key) end
                parts[#parts + 1], byKey[part.key] = part, part
            else
                local last = part.groups[#part.groups]
                local group = last and last.id == row[1] and last
                if not group then
                    if part.byId[row[1]] then Fail("group split in " .. part.key .. ": " .. row[1]) end
                    group = { id = row[1], part = part, records = {} }
                    part.groups[#part.groups + 1], part.byId[row[1]] = group, group
                end
                if not titles[row[1]] then Fail("group without title: " .. row[1]) end
                for i = 2, #row do
                    local record = row[i]
                    record.group = group
                    group.records[#group.records + 1] = record
                    records[#records + 1] = record
                    local members = {}
                    if type(record[2]) == "table" then
                        for m = 1, #record[2], 2 do members[#members + 1] = { Expand(record[1], record[2][m]), record[2][m] } end
                    else
                        members[1] = { record[1] }
                    end
                    for _, member in ipairs(members) do
                        if owner[member[1]] then Fail("key twice: " .. member[1]) end
                        owner[member[1]] = { record = record, token = member[2] }
                    end
                end
            end
        end
    end

    -- Drops on this client.
    local dropped = {}
    for _, entry in ipairs(spec.dropped()) do
        assert(type(entry[2]) == "string" and #entry[2] > 20, "drop without a user-facing reason")
        if not entry.client or entry.client == client then
            for i = 3, #entry do for key in entry[i]:gmatch("%S+") do dropped[key] = entry[1] end end
        end
    end

    -- 1. Coverage: every catalog rule once (mapped on this client, or dropped here).
    local mapped, droppedCount, catalogCount = 0, 0, 0
    for _, rule in ipairs(catalog.controls) do
        catalogCount = catalogCount + 1
        local own = owner[rule.key]
        local onClient = own and (not own.record.client or own.record.client == client)
        if dropped[rule.key] then
            droppedCount = droppedCount + 1
            if onClient then Fail("mapped and dropped on " .. client .. ": " .. rule.key) end
        elseif onClient then
            mapped = mapped + 1
        else
            Fail("not covered on " .. client .. ": " .. rule.key)
        end
    end
    for key in pairs(owner) do
        if not catalog.rules[key] then Fail("registry key not in the catalog: " .. key) end
    end

    -- 2. Counting (framework RowId semantics) and limits.
    local function OnClient(record) return not record.client or record.client == client end
    local function Geometry(record) return record.geometry ~= nil end
    local function RowId(record, key)
        if record.noControl or record.previewOnly then return nil end
        if (record.hidden == true or record.hidden == client) and not record.editor then return nil end
        if Geometry(record) then return nil end
        if record.editor and record.editor:find("^overlay:") then return record.editor end
        return record.control or key
    end
    local function EachKey(group, scope, visit)
        for _, record in ipairs(group.records) do
            if OnClient(record) then
                if type(record[2]) == "table" then
                    for m = 1, #record[2], 2 do
                        if Has(record[2][m + 1], bits[scope]) then visit(Expand(record[1], record[2][m]), record) end
                    end
                elseif Has(record[2], bits[scope]) then
                    visit(record[1], record)
                end
            end
        end
    end
    local function Count(p, scope)
        local rows, count, basics, groups = {}, 0, 0, 0
        for _, group in ipairs(p.groups) do
            local any = false
            EachKey(group, scope, function(key, record)
                if dropped[key] then return end
                any = true
                local row = RowId(record, key)
                if row and not rows[row] then rows[row], count = true, count + 1 end
                if record.basics and not Geometry(record) then basics = basics + 1 end
            end)
            if any then groups = groups + 1 end
        end
        return count, basics, groups
    end
    local ORDER = { size = 1, look = 2, colors = 3, text = 4, shown = 5 }
    assert(parts[1].key == spec.global and parts[1].listGroup == "global", "the global part is not first")
    local summary = {}
    for _, p in ipairs(parts) do
        local last = 0
        for _, group in ipairs(p.groups) do
            if #group.records == 0 then Fail("empty group " .. p.key .. " " .. group.id) end
            local rank = ORDER[group.id] or 6
            if rank < last then Fail("group order in " .. p.key .. ": " .. group.id) end
            last = rank
        end
        for _, scope in ipairs(scopes) do
            local count, basics, groups = Count(p, scope)
            if count == 0 and #p.groups == 0 then Fail("empty part " .. p.key) end
            if basics > 8 then Fail("basics > 8 in " .. p.key .. " (" .. basics .. ")") end
            if p.key == spec.global and (count > 25 or groups > 4) then
                Fail("global part over its limits: " .. count .. " rows, " .. groups .. " groups")
            end
            if scope == "w1" then summary[#summary + 1] = p.key .. "=" .. count .. "/" .. basics end
        end
    end

    -- 3. Flags: geometry never basics or a slider; hidden only with an editor or no control.
    local GEOMETRY = { x = true, y = true, width = true, height = true, size = true, layer = true }
    local geometryCount, numberCount = {}, 0
    for _, record in ipairs(records) do
        local width = type(record[2]) == "table" and #record[2] / 2 or 1
        if record.geometry then
            if not GEOMETRY[record.geometry] then Fail("geometry value " .. tostring(record.geometry)) end
            if record.basics or record.editor or record.number then Fail("geometry with basics/editor/number: " .. record[1]) end
            geometryCount[record.geometry] = (geometryCount[record.geometry] or 0) + width
        end
        if record.number then numberCount = numberCount + width end
        if record.hidden and not (record.editor or record.noControl) then Fail("hidden without a home: " .. record[1]) end
        if record.presence and record.group.part.row.presence ~= record[1] then
            Fail("presence key differs from the part row: " .. record[1])
        end
    end

    -- 4. Old section ids: every section the old page built still lands (framework LegacySection).
    local legacy, prefix = spec.legacy(), spec.prefix
    local function Land(id)
        local partKey, groupId = id:match("^([^_]+)_([^_]+)$")
        local own = partKey and byKey[partKey]
        if own and own.byId[groupId] then return own, own.byId[groupId] end
        local home = legacy[id] or id:match("^preview_") and legacy.preview_current
        if not home then return nil end
        local hp, hg = home:match("^(%S+) (%S+)$")
        return byKey[hp], byKey[hp] and byKey[hp].byId[hg]
    end
    local old = { "damageMeter_module", "look", "windows", "loadConditions", "globalVisibility", "preview",
        "button_settings", "button_reset", "button_session", "button_type", "button_target", "colors_suite_damageMeter" }
    for _, rule in ipairs(catalog.controls) do
        if rule.section and not rule.section:match("^w%d$") then old[#old + 1] = rule.section end
        if rule.previewOnly then old[#old + 1] = "preview_offset_" .. rule.key end
    end
    local landed = 0
    for _, id in ipairs(old) do
        local p, g = Land(id)
        if not (p and g) then Fail("old section id does not land: " .. prefix .. id) else landed = landed + 1 end
        if id:match("^preview_offset_") then
            local key = id:sub(16)
            local own = owner[key]
            if own and p ~= own.record.group.part then Fail("offset id lands on another part: " .. id) end
        end
    end
    for key, own in pairs(owner) do
        local section = own.record[3]
        if type(section) == "string" then
            section = own.token and section:gsub("%*", own.token, 1) or section
            if not Land(section) then Fail("setting section unknown: " .. key .. " -> " .. section) end
        end
    end

    -- 5. Handles: part handles are preview handle ids; geometry keys are written by their handle.
    local Meta = assert(P.DamageMeterPreviewMeta, "no preview meta")
    local handleKeys = {}
    for id, handle in pairs(Meta.HANDLES) do
        if not byKey[handle.part] then Fail("meta handle " .. id .. " names no part: " .. tostring(handle.part)) end
        -- resize.scale: the whole-object scale Shift + a corner sets; resize.edges.width: the
        -- edge grip's width beside a uniform size (value columns).
        local edges = handle.resize and handle.resize.edges or {}
        for _, field in ipairs({ handle.move or {}, handle.resize or {}, handle.layer or {}, edges }) do
            for name, key in pairs(field) do
                if (name == "x" or name == "y" or name == "width" or name == "height" or name == "size" or name == "key"
                    or name == "scale") and type(key) == "string" then
                    local real = key:gsub("^w%*", "w1")
                    handleKeys[real] = handleKeys[real] or {}
                    handleKeys[real][id] = true
                end
            end
        end
    end
    for _, p in ipairs(parts) do
        for id in (p.row.handles or ""):gmatch("%S+") do
            if not Meta.HANDLES[id] then Fail("part " .. p.key .. " names an unknown handle: " .. id) end
            if Meta.HANDLES[id] and Meta.HANDLES[id].part ~= p.key then Fail("handle " .. id .. " belongs to " .. Meta.HANDLES[id].part) end
        end
        if p.row.sharedHandle and not Meta.HANDLES[p.row.sharedHandle] then Fail("unknown shared handle in " .. p.key) end
    end
    for key, own in pairs(owner) do
        local record = own.record
        if record.geometry and (not own.token or own.token == "w1") then
            local edits = handleKeys[key]
            if not edits then Fail("geometry key no handle edits: " .. key) end
            local p = record.group.part
            local ok = false
            for id in pairs(edits or {}) do
                if Meta.HANDLES[id].part == p.key or Meta.HANDLES[id].shares then ok = true end
            end
            if not ok then Fail("geometry key edited outside its part: " .. key) end
        elseif not record.geometry and handleKeys[key] then
            Fail("a handle edits a non-geometry key: " .. key)
        end
    end

    local kinds = {}
    for _, kind in ipairs({ "x", "y", "width", "height", "size", "layer" }) do kinds[#kinds + 1] = kind .. " " .. (geometryCount[kind] or 0) end
    print(("%s: %d catalog rules, %d mapped, %d dropped (%d keys listed), %d parts, %d old section ids land"):format(
        client, catalogCount, mapped, droppedCount, (function() local n = 0 for _ in pairs(owner) do n = n + 1 end return n end)(),
        #parts, landed))
    print("geometry rules: " .. table.concat(kinds, ", ") .. "; number rules " .. numberCount)
    print("rows/basics on w1: " .. table.concat(summary, " "))
    if #fails > 0 then
        for _, text in ipairs(fails) do print("FAIL " .. text) end
        error("damage meter registry contract failed on " .. client)
    end
    print("REGISTRY_OK " .. client)
end
Check("retail")
GameEvent = { RegisterCamelotEvents = function() end }
Check("forever")
GameEvent = nil
print("DAMAGE_METER_REGISTRY_PASS")
