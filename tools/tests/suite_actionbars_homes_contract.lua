-- Action Bars homes contract: on Mainline and Forever every setting row of the Action Bars page (registry data,
-- ActionBarsRegistryData.lua) sits in exactly one home and section of P.ActionBarsHomesData, on every tab (a rule
-- names the template "*Suffix" once, so each bar's own key lands in the same place); every part is in exactly one
-- home; rules name only known parts, their own settings and existing sections ("<home>/<Section>" for another
-- home's); no section holds more than 12 rows. The check goes red when a rule is removed or an unknown key is added.
-- usage: lua suite_actionbars_homes_contract.lua <root>
local root = assert(arg[1]):gsub("\\", "/")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local PAGE_DIR = root .. "/MSUF_Suite_Options/Pages/ActionBars/"
local MAX_ROWS = 12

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
    local P, spec = { Suite = ns, catalog = ns.SuiteCatalog, Tr = function(text) return text end }, nil
    P.EditorRegistry = { Register = function(id, given) assert(id == "actionbars") spec = given end }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/MergedRows.lua"))("MSUF_Suite_Options", P)
    local order, wanted = {}, { ActionBarsRegistryData = true, ActionBarsHomesData = true, ActionBarsRegistry = true }
    for _, line in ipairs(Support.TocFiles(root, "MSUF_Suite_EditorContent")) do
        local name = line:match("^%.%./MSUF_Suite_Options/Pages/ActionBars/(%a+)%.lua$")
        if wanted[name] then order[#order + 1] = name end
    end
    assert(table.concat(order, " ") == "ActionBarsRegistryData ActionBarsHomesData ActionBarsRegistry",
        "the homes data must load after the registry data and before the registry: " .. table.concat(order, " "))
    for _, name in ipairs(order) do assert(loadfile(PAGE_DIR .. name .. ".lua"))("MSUF_Suite_Options", P) end
    assert(spec and type(spec.homes) == "function", "the Action Bars registry spec has no homes")
    return spec, assert(spec.homes(), "spec.homes returned nothing")
end

-- parts[key] = { key, shown, records = { [key] = record } } for this client (scope bits as the framework's).
local function Parts(spec, client)
    local BITS, ALL = {}, 0
    for index, scope in ipairs(spec.scopes) do BITS[scope] = 2 ^ (index - 1) ALL = ALL + BITS[scope] end
    local parts, current = {}, nil
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk(BITS, ALL)) do
            if type(row[2]) == "string" then
                current = { key = row[1], records = {}, shown = row[4] ~= 0 and (not row.client or row.client == client) }
                parts[row[1]] = current
            else
                for i = 2, #row do current.records[row[i][1]] = row[i] end
            end
        end
    end
    return parts
end

-- The catalog rule of a registry key: a bar's own template through bar 1 (or the first bar that has it),
-- "<module>:<rule>" for a hosted module, nil for a row the page builds itself ("allBars.keybind").
local function CatalogRule(ns, key)
    local id, name = key:match("^([^:]+):(.+)$")
    if id then return ns.SuiteCatalog[id] and ns.SuiteCatalog[id].rules[name] end
    local rules = ns.SuiteCatalog.actionbars.rules
    if key:sub(1, 1) ~= "*" then return rules[key] end
    for bar = 1, ns.ActionBarCount do
        local rule = rules[key:gsub("%*", "bar" .. bar, 1)]
        if rule then return rule end
    end
end

-- A setting with a row in the settings column on this client, so it needs a rule.
local function NeedsRule(ns, part, record, home, client)
    if not part.shown or record.client and record.client ~= client then return false end
    if record.geometry or record.previewOnly or record.noControl then return false end
    if record.hidden == true or record.hidden == client then return false end
    local rule = CatalogRule(ns, record[1])
    if rule and rule.hidden == true then return false end
    local twoState = not (rule and rule.choices and #rule.choices > 2)
    if record.presence and twoState and home and home.switch == part.key then return false end
    return true
end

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

local function CheckHomes(data, parts, need)
    local byKey, homeOf = {}, {}
    for _, home in ipairs(data.homes) do
        need(not byKey[home.key], "home listed twice: " .. home.key)
        byKey[home.key] = home
        for _, key in ipairs(home.parts) do
            need(parts[key], home.key .. ": unknown part " .. key)
            need(not homeOf[key], "part in two homes: " .. key)
            homeOf[key] = home
        end
        need(not home.switch or homeOf[home.switch] == home, home.key .. ": its switch is no part of it")
    end
    for key, part in pairs(parts) do need(homeOf[key] or not part.shown, "part in no home: " .. key) end
    return byKey, homeOf
end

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
                        if record and NeedsRule(ns, part, record, homeOf[partKey], client) then
                            rows[placed[key]] = (rows[placed[key]] or 0) + 1
                        end
                    end
                end
            end
        end
    end
    return placed, rows
end

local function Check(ns, spec, data, client)
    local problems, need = NewCheck()
    local parts = Parts(spec, client)
    local byKey, homeOf = CheckHomes(data, parts, need)
    local placed, rows = PlaceRules(ns, data, parts, byKey, homeOf, client, need)
    local count = 0
    for partKey, part in pairs(parts) do
        for key, record in pairs(part.records) do
            local needed = NeedsRule(ns, part, record, homeOf[partKey], client)
            need(placed[key] or not needed, "setting without a home and section: " .. key)
            if needed then count = count + 1 end
        end
    end
    for section, total in pairs(rows) do need(total <= MAX_ROWS, section .. " has " .. total .. " rows") end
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
    for _, problem in ipairs(problems) do print("FAIL " .. flavor .. ": " .. problem) end
    assert(#problems == 0, #problems .. " problems on " .. flavor)
    MustFail(ns, spec, data, client, "a rule is removed", function(copy) copy.rules.keybind["Keybind text"] = "shortKeybinds" end)
    MustFail(ns, spec, data, client, "a bar's own setting loses its rule",
        function(copy) copy.rules.anchor["First button"] = nil end)
    MustFail(ns, spec, data, client, "an unknown setting is added",
        function(copy) copy.rules.count["Stack count"] = "hideEmptyCharges *CountPoint noSuchSetting" end)
    MustFail(ns, spec, data, client, "a part loses its home", function(copy) table.remove(copy.homes) end)
    MustFail(ns, spec, data, client, "a rule names a missing section",
        function(copy) copy.rules.usable["No such section"], copy.rules.usable["Button colors"] = copy.rules.usable["Button colors"], nil end)
    print(("Action Bars homes: %s %d settings in %d homes, every row once"):format(flavor, count, #data.homes))
end
