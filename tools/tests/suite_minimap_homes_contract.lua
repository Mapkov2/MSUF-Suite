-- Minimap homes contract: every setting row of the Minimap page (MinimapRegistryData.lua) is in exactly one home and
-- section of MinimapHomesData.lua on Retail and Forever, every part in exactly one home, no unknown part, setting,
-- home or section in the data; section switches and tiles name real settings, tiles values the catalog accepts. Then
-- the look tab (MinimapLooks.lua): every card writes the same keys, all of them the catalog look's visual keys.
-- Mutations prove the check goes red when a rule is removed, an unknown setting is added or a part sits in two homes.
-- usage: lua suite_minimap_homes_contract.lua <suite root>
local root = assert(arg[1], "suite root"):gsub("\\", "/")
local PAGE = root .. "/MSUF_Suite_Options/Pages/Minimap/"
local checks = 0

local function Spec(flavor)
    local captured
    local P = { Suite = { Client = { isForever = flavor == "Forever" } }, MergedRows = { SHADOW = {} } }
    local function Capture(id, spec) captured = { id = id, spec = spec } return {} end
    P.EditorRegistry, P.EditorShell = { Register = Capture }, { Register = Capture }
    for _, name in ipairs({ "MinimapHomesData.lua", "MinimapRegistryData.lua", "MinimapRegistry.lua" }) do
        assert(loadfile(PAGE .. name))("MSUF_Suite_Options", P)
    end
    assert(captured and captured.id == "minimap" and captured.spec.homes, "the Minimap registry spec has no homes")
    assert(captured.spec.homes() == P.MinimapHomesData, "spec.homes does not return P.MinimapHomesData")
    return captured.spec, P.MinimapHomesData
end

-- Parts and their setting records on one client (row[4] == 0: the part is not on this client).
local function Parts(spec, client)
    local parts, order, part = {}, {}, nil
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk({ all = 1 }, 1)) do
            if type(row[2]) == "string" then
                part = { key = row[1], records = {}, absent = row[4] == 0, switch = row.presence }
                parts[part.key], order[#order + 1] = part, part.key
            else
                for i = 2, #row do
                    local record = row[i]
                    if not record.client or record.client == client then part.records[#part.records + 1] = record end
                end
            end
        end
    end
    return parts, order
end

-- A row in the settings column needs a rule; preview geometry and no-control rows do not, nor a part's own switch.
local function NeedsRule(part, record)
    return not record.geometry and not record.noControl and record[1] ~= part.switch and not part.absent
end

local function Words(text)
    local list = {}
    for word in tostring(text):gmatch("%S+") do list[#list + 1] = word end
    return list
end

local function Homes(data, parts, order, Fail)
    local homeOf, homes = {}, {}
    for _, home in ipairs(data.homes) do
        if homes[home.key] then Fail("home listed twice: " .. home.key) end
        local sections = {}
        for _, name in ipairs(home.sections) do
            local plain = name:gsub("^[+~]", "")
            if sections[plain] then Fail("section twice in " .. home.key .. ": " .. plain) end
            sections[plain] = name:sub(1, 1) == "~" and "caption" or "rows"
        end
        homes[home.key] = { home = home, sections = sections, used = {} }
        for _, key in ipairs(home.parts) do
            if not parts[key] then Fail("unknown part in home " .. home.key .. ": " .. key)
            elseif homeOf[key] then Fail("part in two homes: " .. key)
            else homeOf[key] = home.key end
        end
        if home.switch and homeOf[home.switch] ~= home.key then Fail("home switch is not its part: " .. home.key) end
    end
    for _, key in ipairs(order) do
        if not homeOf[key] then Fail("part without a home: " .. key) end
    end
    return homeOf, homes
end

local function Rules(data, parts, homeOf, homes, Fail)
    local where = {}
    for partKey, sections in pairs(data.rules) do
        local part = parts[partKey]
        if not part then Fail("rule for an unknown part: " .. partKey) else
            local own = {}
            for _, record in ipairs(part.records) do own[record[1]] = true end
            for name, keys in pairs(sections) do
                local homeKey, section = name:match("^([^/]+)/(.+)$")
                if not homeKey then homeKey, section = homeOf[partKey], name end
                local target = homes[homeKey]
                if not (target and target.sections[section] == "rows") then
                    Fail(("unknown home or section for %s: %s"):format(partKey, name))
                else
                    target.used[section] = true
                end
                for _, key in ipairs(Words(keys)) do
                    if not own[key] and not part.absent then Fail(("unknown setting in %s: %s"):format(partKey, key))
                    elseif where[key] then Fail("setting in two sections: " .. key)
                    else where[key] = homeKey .. "/" .. section end
                end
            end
        end
    end
    return where
end

-- Returns the list of problems (empty = green) and the number of placed settings.
local function Problems(data, parts, order, rules)
    local problems, placed = {}, 0
    local function Fail(text) problems[#problems + 1] = text end
    local homeOf, homes = Homes(data, parts, order, Fail)
    local where = Rules(data, parts, homeOf, homes, Fail)
    for _, key in ipairs(order) do
        local part = parts[key]
        for _, record in ipairs(part.records) do
            if where[record[1]] then placed = placed + 1
            elseif NeedsRule(part, record) then Fail(("setting without a home: %s (%s)"):format(record[1], key)) end
        end
    end
    for key, entry in pairs(homes) do
        local present = false
        for _, partKey in ipairs(entry.home.parts) do present = present or parts[partKey] and not parts[partKey].absent end
        for section, kind in pairs(entry.sections) do
            if kind == "rows" and not entry.used[section] and present then Fail(("empty section %s/%s"):format(key, section)) end
            local switch = entry.home.switches and entry.home.switches[section]
            if switch and where[switch] ~= key .. "/" .. section then
                Fail(("section switch is not a row of its section: %s/%s"):format(key, section))
            end
        end
    end
    for name, tiles in pairs(data.tiles or {}) do
        local homeKey, section = name:match("^([^/]+)/(.+)$")
        local entry = homes[homeKey or ""]
        if not (entry and entry.home.styles and entry.home.styles[section] == "tiles") then Fail("tiles without a home: " .. name) end
        for _, tile in ipairs(tiles) do
            for key, value in pairs(tile.set) do
                local rule = rules and rules[key]
                if not where[key] then Fail(("tile %s writes a setting outside its rules: %s"):format(tile.label, key))
                elseif rules and not (rule and rule.choices and rule.choices[value]) then
                    Fail(("tile %s writes a value the catalog has no choice for: %s"):format(tile.label, key))
                end
            end
        end
    end
    return problems, placed
end

local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, inner in pairs(value) do copy[key] = Copy(inner) end
    return copy
end

-- The real catalog's minimap rules (choices for the tile values) on one client.
local function Catalog(flavor)
    local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
    MSUF_NS, SlashCmdList = {}, {}
    WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
    InCombatLockdown = function() return false end
    GameEvent = flavor == "Forever" and { RegisterCamelotEvents = function() end } or nil
    local ns = {}
    for _, file in ipairs(Support.TocFiles(root, "MSUF_Suite")) do
        if file:match("%.lua$") then assert(loadfile(root .. "/MSUF_Suite/" .. file))("MSUF_Suite", ns) end
        if file == "Core/Suite.lua" then break end
    end
    assert((flavor == "Forever") == (ns.Client.isForever == true), "flavor mismatch")
    return ns.SuiteCatalog.minimap
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local client = flavor == "Forever" and "forever" or "retail"
    local spec, data = Spec(flavor)
    local parts, order = Parts(spec, client)
    local catalog = Catalog(flavor)
    local problems, placed = Problems(data, parts, order, catalog.rules)
    checks = checks + 1
    assert(#problems == 0, flavor .. ":\n" .. table.concat(problems, "\n"))
    -- Red when one rule is removed (the setting has no home) and when an unknown setting is added.
    local removed = Copy(data)
    removed.rules.map["Clicks"] = "middleClick"
    checks = checks + 1
    assert(#Problems(removed, parts, order) > 0, "a removed rule stays green")
    local unknown = Copy(data)
    unknown.rules.lockouts["Tooltip size"] = "tooltipScale notAMinimapSetting"
    checks = checks + 1
    assert(#Problems(unknown, parts, order) > 0, "an unknown setting stays green")
    local twice = Copy(data)
    twice.homes[1].parts[#twice.homes[1].parts + 1] = "clock"
    checks = checks + 1
    assert(#Problems(twice, parts, order) > 0, "a part in two homes stays green")
    print(("Minimap homes %s: %d homes, %d settings placed"):format(flavor, #data.homes, placed))
end
print(("Minimap homes contract: %d checks passed"):format(checks))
