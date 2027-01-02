-- Buff Reminders homes contract: on Mainline and Forever every setting the old page showed (the catalog's rules of
-- buffReminders) has exactly one row in exactly one part of BuffRemindersRegistryData.lua, sits in exactly one home
-- and section of P.BuffRemindersHomes(), every part is in exactly one home, and the tiles of the tab "Reminders"
-- are the parts of the reminder groups. Rules name only known parts, their own settings and existing sections; no
-- section holds more than 12 rows; every look tile writes known settings with values their rules accept.
-- The checks go red when a rule is removed or an unknown key is added (both are tried at the end).
-- usage: lua suite_buff_reminders_homes_contract.lua <root>
local root = assert(arg[1]):gsub("\\", "/")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local PAGE_DIR = root .. "/MSUF_Suite_Options/Pages/BuffReminders/"
local MAX_ROWS = 12
local ID = "buffReminders"
-- Shown on one client only now: the old page showed them greyed on the other client; sections the old page left
-- out on a client (it skipped "recommended" without modern equipment, "foreverConsumables" off Forever).
local OTHER_CLIENT = { retail = { campfireBuff = true }, forever = { readyCheckRaidBuffNames = true } }
local SKIPPED_SECTION = { retail = "foreverConsumables", forever = "recommended" }
local TILE_GROUPS = { buffs = true, classes = true, consumables = true, helpers = true, ready = true }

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

-- The page's data files in the client's load order (EditorContent TOC), with a stand-in registry.
local function LoadPage(ns)
    local P, spec = { Suite = ns, catalog = ns.SuiteCatalog }, nil
    P.EditorShell = { Register = function(id, given) assert(id == ID) spec = given end }
    local order = {}
    for _, line in ipairs(Support.TocFiles(root, "MSUF_Suite_EditorContent")) do
        local file = line:match("^%.%./MSUF_Suite_Options/Pages/BuffReminders/(BuffReminders%a*%.lua)$")
        if file == "BuffRemindersRegistryData.lua" or file == "BuffRemindersHomesData.lua" or file == "BuffRemindersRegistry.lua" then
            order[#order + 1] = file
        end
    end
    assert(table.concat(order, " ") == "BuffRemindersRegistryData.lua BuffRemindersHomesData.lua BuffRemindersRegistry.lua",
        "the client must load the homes data after the registry data and before the registry: " .. table.concat(order, " "))
    for _, file in ipairs(order) do assert(loadfile(PAGE_DIR .. file))("MSUF_Suite_Options", P) end
    assert(spec and type(spec.homes) == "function", "the Buff Reminders registry spec has no homes")
    return spec, assert(spec.homes(), "spec.homes returned nothing"), P
end

local function OnClient(record, client) return not record.client or record.client:lower() == client end

-- parts[key] = { row, records = { key = record } } for this client; a part of the other client only is not listed
-- here (the registry has no entry for it), so no home may name it.
local function Parts(spec, client)
    local parts, current = {}, nil
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk({ all = 1 }, 1)) do
            if type(row[2]) == "string" then
                current = { key = row[1], row = row, records = {}, listGroup = row[3] }
                if OnClient(row, client) then parts[row[1]] = current end
            else
                for i = 2, #row do current.records[row[i][1]] = row[i] end
            end
        end
    end
    return parts
end

local function TwoState(ns, key)
    local rule = ns.SuiteCatalog[ID].rules[key]
    return not (rule and rule.choices and #rule.choices > 2)
end

-- A setting that has a row in the settings column on this client and so needs a rule.
local function NeedsRule(ns, record, home, client)
    if not OnClient(record, client) then return false end
    if record.geometry or record.previewOnly or record.noControl then return false end
    if record.hidden == true or record.hidden == client then return false end
    local rule = ns.SuiteCatalog[ID].rules[record[1]]
    if rule and rule.hidden and not record.editor then return false end
    if record.presence and TwoState(ns, record[1]) and home and home.picker then return false end
    return true
end

-- The checks collect their problems (no raise), so the red cases below can run them on broken copies.
local function NewCheck()
    local problems = {}
    return problems, function(ok, message)
        if not ok then problems[#problems + 1] = message end
        return ok
    end
end

local function Sections(home, need)
    local set = {}
    for _, name in ipairs(home.sections) do
        local kind, title = name:match("^([+~]?)(.+)$")
        need(not set[title], home.key .. ": section listed twice: " .. title)
        set[title] = kind
    end
    return set
end

local function CheckTile(ns, records, target, tile, need)
    if not need(type(tile.label) == "string" and next(tile.set), target .. ": a tile without label or values") then return end
    for key, value in pairs(tile.set) do
        local rule = ns.SuiteCatalog[ID].rules[key]
        if need(records[key] and rule, target .. " " .. tile.label .. ": unknown setting " .. key) then
            if rule.choices then
                need(type(value) == "number" and rule.choices[value] ~= nil, tile.label .. ": " .. key .. " has no choice " .. tostring(value))
            else
                need(type(value) == type(rule.default), tile.label .. ": " .. key .. " takes a " .. type(rule.default))
            end
        end
    end
end

local function CheckTiles(ns, data, byKey, records, need)
    for target, tiles in pairs(data.tiles or {}) do
        local homeKey, section = target:match("^(%w+)/(.+)$")
        local home = byKey[homeKey]
        if need(home, "tiles of an unknown home: " .. target) then
            need(Sections(home, need)[section] and home.styles and home.styles[section] == "tiles", "tiles without a tile section: " .. target)
            for _, tile in ipairs(tiles) do CheckTile(ns, records, target, tile, need) end
        end
    end
end

-- Homes: unique keys, known tabs and parts, each part in one home.
local function CheckHomes(data, parts, need)
    local byKey, homeOf, tabs = {}, {}, {}
    for i = 1, #data.tabs, 2 do tabs[data.tabs[i]] = true end
    for _, home in ipairs(data.homes) do
        need(not byKey[home.key], "home listed twice: " .. home.key)
        byKey[home.key] = home
        need(tabs[home.tab], home.key .. ": unknown tab " .. tostring(home.tab))
        Sections(home, need)
        for _, key in ipairs(home.parts) do
            need(parts[key], home.key .. ": unknown part " .. key)
            need(not homeOf[key], "part in two homes: " .. key)
            homeOf[key] = home
        end
    end
    for key in pairs(parts) do need(homeOf[key], "part in no home: " .. key) end
    return byKey, homeOf
end

-- Rules: known part, own setting, an existing section with rows (open or accordion), each setting once.
local function PlaceRules(ns, data, parts, byKey, homeOf, client, need)
    local placed, rows = {}, {}
    for partKey, sections in pairs(data.rules) do
        local part = parts[partKey]
        if need(part, "rules of an unknown part: " .. partKey) then
            for name, keys in pairs(sections) do
                local homeKey, section = name:match("^(%w+)/(.+)$")
                local home = homeKey and byKey[homeKey] or not homeKey and homeOf[partKey]
                section = section or name
                local kind = home and Sections(home, need)[section]
                if need(kind == "+" or kind == "", partKey .. ": no section " .. name) then
                    for key in keys:gmatch("%S+") do
                        local record = part.records[key]
                        need(record, partKey .. ": unknown setting " .. key)
                        need(not placed[key], "setting in two sections: " .. key)
                        placed[key] = home.key .. "/" .. section
                        if record and NeedsRule(ns, record, homeOf[partKey], client) then
                            rows[placed[key]] = (rows[placed[key]] or 0) + 1
                        end
                    end
                end
            end
        end
    end
    return placed, rows
end

-- The catalog's settings against the parts: each one row on its client, none a part makes up.
local function Inventory(ns, parts, client, need)
    local rules, owner = ns.SuiteCatalog[ID].rules, {}
    for _, part in pairs(parts) do
        for key, record in pairs(part.records) do
            if OnClient(record, client) then
                need(not owner[key], "setting with two rows: " .. key)
                owner[key] = part.key
                need(rules[key], "a row for an unknown setting: " .. key)
            end
        end
    end
    for key, rule in pairs(rules) do
        local hidden = rule.hidden == true or type(rule.hidden) == "string" and rule.hidden:lower() == client
        local skipped = rule.section == SKIPPED_SECTION[client] or OTHER_CLIENT[client][key]
        need(owner[key] or hidden or skipped, "catalog setting without a row on " .. client .. ": " .. key)
        need(not (skipped and not hidden and owner[key]), "setting shown that the old page left out on " .. client .. ": " .. key)
    end
end

local function CheckPicker(data, parts, need)
    local tiles = {}
    for key, part in pairs(parts) do
        if TILE_GROUPS[part.listGroup] then tiles[key] = true end
    end
    local picker
    for _, home in ipairs(data.homes) do if home.picker then picker = home end end
    if not need(picker, "no picker home") then return end
    local listed = {}
    for _, key in ipairs(picker.parts) do listed[key] = true end
    for key in pairs(tiles) do need(listed[key], "a reminder without a tile: " .. key) end
    for key in pairs(listed) do need(tiles[key], "a tile that is no reminder: " .. key) end
end

local function Check(ns, spec, data, client)
    local problems, need = NewCheck()
    local parts, records = Parts(spec, client), {}
    for _, part in pairs(parts) do for key in pairs(part.records) do records[key] = part end end
    Inventory(ns, parts, client, need)
    local byKey, homeOf = CheckHomes(data, parts, need)
    CheckPicker(data, parts, need)
    local placed, rows = PlaceRules(ns, data, parts, byKey, homeOf, client, need)
    for partKey, part in pairs(parts) do
        for key, record in pairs(part.records) do
            need(placed[key] or not NeedsRule(ns, record, homeOf[partKey], client), "setting without a home and section: " .. key)
        end
    end
    for section, count in pairs(rows) do need(count <= MAX_ROWS, section .. " has " .. count .. " rows") end
    CheckTiles(ns, data, byKey, records, need)
    local count = 0
    for _ in pairs(placed) do count = count + 1 end
    return count, problems
end

local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = Copy(v) end
    return out
end

local function MustFail(ns, spec, data, client, what, mutate)
    local copy = Copy(data)
    mutate(copy)
    local _, problems = Check(ns, spec, copy, client)
    assert(#problems > 0, "the check stays green when " .. what)
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local ns = Catalog(flavor)
    local spec, data = LoadPage(ns)
    local client = flavor == "Forever" and "forever" or "retail"
    local count, problems = Check(ns, spec, data, client)
    local rules = ns.SuiteCatalog[ID].rules
    for _, prefix in ipairs({ "count", "readyCheck", "notice" }) do
        local key = prefix .. "Font"
        assert(rules[key].font and rules[prefix .. "Color"].color)
        assert(rules[key .. "Outline"].default == (prefix == "count" and 2 or 1))
        assert(rules[key .. "Shadow"].requiresChoice.key == key .. "Rendering")
        assert(rules[key .. "ShadowDistance"].enableKey == key .. "Shadow")
        assert(rules[key .. "ShadowOpacity"].enableKey == key .. "Shadow")
    end
    for _, problem in ipairs(problems) do print("FAIL " .. flavor .. ": " .. problem) end
    assert(#problems == 0, #problems .. " problems on " .. flavor)
    MustFail(ns, spec, data, client, "a rule is removed", function(copy) copy.rules.classBuff["Click to cast"] = nil end)
    MustFail(ns, spec, data, client, "an unknown setting is added",
        function(copy) copy.rules.hide["Allies"] = "onlyInRange noSuchSetting" end)
    MustFail(ns, spec, data, client, "a part loses its home", function(copy) table.remove(copy.homes) end)
    MustFail(ns, spec, data, client, "a home names a part of the other client", function(copy)
        local parts = copy.homes[1].parts
        parts[#parts + 1] = client == "forever" and "autoFood" or "foreverWellFed"
    end)
    MustFail(ns, spec, data, client, "a rule names a missing section", function(copy)
        copy.rules.icons["No such section"] = copy.rules.icons["Border"]
        copy.rules.icons["Border"] = nil
    end)
    MustFail(ns, spec, data, client, "a reminder loses its tile", function(copy)
        table.remove(copy.homes[1].parts, 1)
    end)
    print(("Buff Reminders homes: %s %d settings placed in %d homes, every row once"):format(flavor, count, #data.homes))
end
