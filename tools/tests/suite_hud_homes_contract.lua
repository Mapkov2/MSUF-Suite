-- Homes of the HUD page's tabs (Pages/HUD/*HomesData.lua and the tabs' registries) under Lua 5.1, for Retail and
-- Forever: every part of a tab in exactly one home, every setting that has a row in exactly one home and section,
-- no unknown part, setting, home or section, tiles on a tiles section with known keys. The check itself is shown
-- red on a copy without one rule and on a copy with an unknown key.
-- Each client loads the core, the data and the registries anew (a data file may depend on the client).
-- usage: lua suite_hud_homes_contract.lua <suite root>
local root = arg[1]
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
SlashCmdList = {}
InCombatLockdown = function() return false end

-- The Suite core, the homes data files (first, as in the TOC) and the tabs' registries, loaded anew per client: a data
-- file may read the client while it loads. Forever boots under the Classic MSUF build, which publishes MSUF_NS.Client.
local P, specs, homesFiles
local function Load(client)
    MSUF_NS = client == "forever" and { Client = { Family = "Mainline", Flavor = "Mainline", IsRetail = true, IsForever = true,
        SupportsEvent = function() return true end } } or {}
    MSUF_PixelLayoutRegion = client == "forever" and function(frame) return frame end or nil
    local ns = {}
    for _, file in ipairs(Support.TocFiles(root, "MSUF_Suite")) do
        if file:match("%.lua$") then assert(loadfile(root .. "/MSUF_Suite/" .. file))("MSUF_Suite", ns) end
        if file == "Core/Suite.lua" then break end
    end
    assert((ns.Client.isForever == true) == (client == "forever"), "the core did not boot as " .. client)
    -- A stub Register keeps each spec.
    P, specs = { Suite = ns, catalog = ns.SuiteCatalog, EditorRegistry = {}, EditorShell = {} }, {}
    function P.EditorRegistry.Register(id, spec) specs[id] = spec end
    P.EditorShell.Register = P.EditorRegistry.Register
    local files = { "MSUF_Suite_Options/Pages/MergedRows.lua" }
    for _, file in ipairs(Support.TocFiles(root, "MSUF_Suite_EditorContent")) do
        local path = file:gsub("\\", "/"):gsub("^%.%./", "")
        if path:match("Pages/HUD/[%w]+HomesData%.lua$") or path:match("Pages/ExperienceBar/[%w]+HomesData%.lua$")
            or path:match("Pages/CharacterPanel/[%w]+HomesData%.lua$") then files[#files + 1] = path end
    end
    homesFiles = #files - 1
    for _, file in ipairs({ "MSUF_Suite_Options/Pages/HUD/HUDRegistryData.lua", "MSUF_Suite_Options/Pages/HUD/HUDRegistryData2.lua",
        "MSUF_Suite_Options/Pages/HUD/HUDRegistry.lua", "MSUF_Suite_Options/Pages/CharacterPanel/CharacterPanelRegistryData.lua",
        "MSUF_Suite_Options/Pages/CharacterPanel/CharacterPanelRegistry.lua", "MSUF_Suite_Options/Pages/ExperienceBar/XPBarRegistry.lua" }) do
        files[#files + 1] = file
    end
    for _, file in ipairs(files) do assert(loadfile(root .. "/" .. file))("MSUF_Suite_Options", P) end
end

-- Parts and their records of a registry spec: { [part key] = { row, records = { [setting key] = record } } }, all clients.
local function Parts(spec)
    local bits = spec.scopes and { own = 1, inspect = 2 } or nil
    local parts, list, part = {}, {}, nil
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk(bits, spec.scopes and 3 or 1)) do
            if type(row[2]) == "string" then
                part = parts[row[1]] or { key = row[1], row = row, records = {}, order = {} }
                if not parts[row[1]] then list[#list + 1] = part end
                parts[row[1]] = part
            else
                for i = 2, #row do
                    local record = row[i]
                    part.records[record[1]] = record
                    part.order[#part.order + 1] = record
                end
            end
        end
    end
    return parts, list
end

local function OnClient(record, client)
    return not record.client or record.client == client
end

-- A setting that shows as a row in the settings column (HOMES-SEAM: the preview's settings, previewOnly, noControl,
-- catalog-hidden rows and a part's own two-state switch need no rule).
local function NeedsRule(record)
    if record.geometry or record.previewOnly or record.noControl then return false end
    if record.hidden == true and not record.editor then return false end
    if record.presence == true and record.off == nil and record.on == nil then return false end
    return true
end

local rowsPlaced = 0
local function Check(id, spec, data, client)
    local failures = {}
    local function Fail(fmt, ...) failures[#failures + 1] = id .. " " .. client .. ": " .. string.format(fmt, ...) end
    local parts, list = Parts(spec)
    local homes, homeOf, sectionsOf = {}, {}, {}
    for _, home in ipairs(data.homes or {}) do
        if homes[home.key] then Fail("home %s twice", home.key) end
        homes[home.key], sectionsOf[home.key] = home, {}
        for _, name in ipairs(home.sections or {}) do
            local title = name:gsub("^[+~]", "")
            if sectionsOf[home.key][title] then Fail("home %s: section %s twice", home.key, title) end
            sectionsOf[home.key][title] = name:sub(1, 1) ~= "~"
        end
        for _, key in ipairs(home.parts or {}) do
            if not parts[key] then Fail("home %s: unknown part %s", home.key, key)
            elseif homeOf[key] then Fail("part %s in homes %s and %s", key, homeOf[key], home.key) end
            homeOf[key] = homeOf[key] or home.key
        end
        if home.switch and not parts[home.switch] then Fail("home %s: switch of unknown part %s", home.key, home.switch) end
        for title in pairs(home.switches or {}) do
            if sectionsOf[home.key][title] == nil then Fail("home %s: switch for unknown section %s", home.key, title) end
        end
    end
    for _, part in ipairs(list) do
        if OnClient(part.row, client) and not homeOf[part.key] then Fail("part %s has no home", part.key) end
    end
    local placed = {}
    for partKey, map in pairs(data.rules or {}) do
        local part = parts[partKey]
        if not part then Fail("rules for unknown part %s", partKey) else
            for name, keys in pairs(map) do
                local homeKey, title = name:match("^([^/]+)/(.+)$")
                homeKey, title = homeKey or homeOf[partKey], title or name
                if not homes[homeKey] then Fail("%s: unknown home %s", partKey, tostring(homeKey))
                elseif not sectionsOf[homeKey][title] then Fail("%s: home %s has no open or folded section %s", partKey, homeKey, title) end
                for key in keys:gmatch("%S+") do
                    if not part.records[key] then Fail("%s: unknown setting %s", partKey, key) end
                    if placed[partKey .. ":" .. key] then Fail("%s:%s placed twice", partKey, key) end
                    placed[partKey .. ":" .. key] = homeKey .. "/" .. title
                end
            end
        end
    end
    for _, part in ipairs(list) do
        if OnClient(part.row, client) then
            for _, record in ipairs(part.order) do
                if OnClient(record, client) and NeedsRule(record) then
                    if not placed[part.key .. ":" .. record[1]] then Fail("%s:%s has no home and section", part.key, record[1]) end
                    rowsPlaced = rowsPlaced + 1
                end
            end
        end
    end
    for name, tiles in pairs(data.tiles or {}) do
        local homeKey, title = name:match("^([^/]+)/(.+)$")
        local home = homeKey and homes[homeKey]
        if not (home and home.styles and home.styles[title] == "tiles" and sectionsOf[homeKey][title]) then
            Fail("tiles %s: no tiles section", name)
        end
        for _, tile in ipairs(tiles) do
            if not tile.label or not next(tile.set or {}) then Fail("tiles %s: tile without label or values", name) end
            for key in pairs(tile.set or {}) do
                if not (P.catalog[spec.module] and P.catalog[spec.module].rules[key]) then Fail("tiles %s: unknown setting %s", name, key) end
            end
        end
    end
    return failures
end

local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, inner in pairs(value) do copy[key] = Copy(inner) end
    return copy
end

local failures, checked, mutated = {}, {}, 0
-- One tab's homes on the loaded client, then the check itself red without one rule and with an unknown key.
local function CheckTab(id, spec, client)
    local data = spec.homes()
    rowsPlaced = 0
    for _, failure in ipairs(Check(id, spec, data, client)) do failures[#failures + 1] = failure end
    checked[#checked + 1] = ("%s %s %d rows"):format(id, client, rowsPlaced)
    local parts = Parts(spec)
    local partKey, map, name
    for key, rules in pairs(data.rules or {}) do
        for section, keys in pairs(rules) do
            local part = parts[key]
            local record = part and OnClient(part.row, client) and part.records[keys:match("%S+") or ""]
            if not name and record and NeedsRule(record) and OnClient(record, client) then partKey, map, name = key, rules, section end
        end
    end
    -- A tab whose every row is a part switch has no rule to take away.
    if not name then return end
    mutated = mutated + 1
    local broken = Copy(data)
    broken.rules[partKey][name] = nil
    local unknown = Copy(data)
    unknown.rules[partKey][name] = map[name] .. " notASetting"
    if #Check(id, spec, broken, client) == 0 or #Check(id, spec, unknown, client) == 0 then
        failures[#failures + 1] = id .. " " .. client .. ": the homes check stays green without a rule or with an unknown key"
    end
end

for _, client in ipairs({ "retail", "forever" }) do
    Load(client)
    mutated = 0
    for id, spec in pairs(specs) do
        if spec.homes then CheckTab(id, spec, client) end
    end
    local rows = specs.announcements.homes().homes
    assert(rows[4].label == "Headline" and rows[5].label == "Second line", "headline and subtitle need separate homes")
    if mutated < 3 then failures[#failures + 1] = client .. ": the check was shown red on " .. mutated .. " tabs only" end
    for _, id in ipairs({ "objectives", "announcements", "questProgress" }) do
        if not (specs[id] and specs[id].homes) then failures[#failures + 1] = id .. " " .. client .. ": no homes" end
    end
end
table.sort(checked)
if #failures > 0 then
    for _, failure in ipairs(failures) do print("FAIL " .. failure) end
    os.exit(1)
end
print(("suite_hud_homes_contract ok: %d homes files, tabs with homes: %s"):format(homesFiles, table.concat(checked, ", ")))