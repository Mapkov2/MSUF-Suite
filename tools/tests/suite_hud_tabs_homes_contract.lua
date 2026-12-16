-- HUD tabs homes contract (Experience bar, Skyriding, Flight timer, Loot notice, Fade out, Planner, Character; the AFK
-- screen keeps the plain list, its one row is its switch): on Mainline and Forever every setting row of each tab's registry sits in exactly one home and section
-- of its homes data (spec.homes); every part of the client is in exactly one home; rules name only known parts,
-- their own settings and existing sections ("<home>/<Section>" for another home's section); no section holds more
-- than 12 rows; every tile writes settings of its home's parts with values their catalog rules accept. The checks go
-- red when a rule is removed, an unknown key is added, a home is dropped or a rule names a missing section (each is
-- tried at the end).
-- usage: lua suite_hud_tabs_homes_contract.lua <root>
local root = assert(arg[1]):gsub("\\", "/")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local MAX_ROWS = 12
-- Tab registry -> catalog module of its plain keys ("store:key" rows name their own store).
local MODULES = { "xpBar", "skyriding", "flightTimer", "lootToastFilter", "hudVisibility", "planningTools", "characterPanel" }
local CLIENT_ONLY = { skyriding = "retail", flightTimer = "forever" }
-- Registered in their own files (XPBarRegistry.lua, CharacterPanelRegistry.lua); the rest in HUDRegistry.lua.
local OWN_REGISTRY = { xpBar = true, characterPanel = true }
local FILES = { "CharacterPanel/CharacterPanelHomesData.lua", "CharacterPanel/CharacterPanelRegistryData.lua",
    "CharacterPanel/CharacterPanelRegistry.lua", "ExperienceBar/XPBarHomesData.lua", "ExperienceBar/XPBarRegistry.lua",
    "HUD/PlanningToolsHomesData.lua", "HUD/HudVisibilityHomesData.lua",
    "HUD/SkyridingHomesData.lua", "HUD/FlightTimerHomesData.lua", "HUD/LootToastFilterHomesData.lua",
    "HUD/HUDRegistryData.lua", "HUD/HUDRegistryData2.lua", "HUD/HUDRegistry.lua" }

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

-- The tabs' files in the client's load order (EditorContent TOC), with a stand-in registry.
local function LoadPages(ns)
    local P, specs = { Suite = ns, catalog = ns.SuiteCatalog }, {}
    P.EditorShell = { Register = function(id, given) specs[id] = given end }
    P.EditorRegistry = { Register = P.EditorShell.Register }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/MergedRows.lua"))("MSUF_Suite_Options", P)
    local wanted, order = {}, {}
    for _, file in ipairs(FILES) do wanted[file] = true end
    for _, line in ipairs(Support.TocFiles(root, "MSUF_Suite_EditorContent")) do
        local file = line:match("^%.%./MSUF_Suite_Options/Pages/(.+%.lua)$")
        if file and wanted[file] then order[#order + 1] = file end
    end
    assert(table.concat(order, " ") == table.concat(FILES, " "),
        "the client must load each homes data file before its registry: " .. table.concat(order, " "))
    for _, file in ipairs(order) do assert(loadfile(root .. "/MSUF_Suite_Options/Pages/" .. file))("MSUF_Suite_Options", P) end
    return specs, P
end

local function OnClient(record, client) return not record.client or record.client:lower() == client end

-- parts[key] = { key, row, records = { key = record }, shown } for this client; known = keys on any client.
local function Parts(spec, client)
    local parts, known, current = {}, { parts = {}, keys = {} }, nil
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk({}, 1)) do
            if type(row[2]) == "string" then
                current = { key = row[1], row = row, records = {}, shown = OnClient(row, client) }
                known.parts[row[1]], known.keys[row[1]] = true, known.keys[row[1]] or {}
                if current.shown then parts[row[1]] = current end
            else
                for i = 2, #row do
                    known.keys[current.key][row[i][1]] = true
                    if OnClient(row[i], client) then current.records[row[i][1]] = row[i] end
                end
            end
        end
    end
    return parts, known
end

-- The catalog rule of a registry key: "<store>:<key>" names its module, a skin or tab switch row has none.
local function Rule(ns, module, key)
    local store, plain = key:match("^(%a+):(.+)$")
    local spec = ns.SuiteCatalog[store or module]
    return spec and spec.rules[plain or key]
end

local function TwoState(rule)
    if not rule then return true end
    if rule.choices then return #rule.choices <= 2 end
    return type(rule.default) == "boolean"
end

local function Dropped(spec, client)
    local set = {}
    for _, entry in ipairs(spec.dropped()) do
        if not entry.client or entry.client == client then
            for i = 3, #entry do for key in entry[i]:gmatch("%S+") do set[key] = true end end
        end
    end
    return set
end

-- A setting that has a row in the settings column on this client and so needs a rule (registry RowId / IsSwitch).
local function NeedsRule(ctx, part, record, home)
    if record.geometry or record.previewOnly or record.noControl or ctx.dropped[record[1]] then return false end
    if (record.hidden == true or record.hidden == ctx.client) and not record.editor then return false end
    local two = record.presence and not record.editor and not record.gate and TwoState(Rule(ctx.ns, ctx.module, record[1]))
    if two and not part.row.locked and home and (home.switch == part.key or home.picker) then return false end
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

-- Homes: unique keys, known parts, each part of the client in one home, the switch a part of its home.
local function CheckHomes(ctx, need)
    local byKey, homeOf = {}, {}
    for _, home in ipairs(ctx.data.homes) do
        need(not byKey[home.key], "home listed twice: " .. home.key)
        byKey[home.key] = home
        Sections(home, need)
        for _, key in ipairs(home.parts) do
            -- A part of the other client only is no part here (the registry has none of that key).
            need(ctx.parts[key], home.key .. ": " .. (ctx.known.parts[key] and "part of the other client only " or "unknown part ") .. key)
            need(not homeOf[key], "part in two homes: " .. key)
            homeOf[key] = home
        end
        need(not home.switch or homeOf[home.switch] == home, home.key .. ": its switch is no part of it")
    end
    for key in pairs(ctx.parts) do need(homeOf[key], "part in no home: " .. key) end
    return byKey, homeOf
end

-- One part's rules: an existing section with rows (open or accordion), its own settings, each setting once.
local function PlacePart(ctx, partKey, sections, placed, rows, need)
    local part = ctx.parts[partKey]
    for name, keys in pairs(sections) do
        local homeKey, section = name:match("^(%w+)/(.+)$")
        local home = homeKey and ctx.byKey[homeKey] or not homeKey and ctx.homeOf[partKey]
        section = section or name
        local kind = home and Sections(home, need)[section]
        if need(kind == "+" or kind == "", ctx.module .. "." .. partKey .. ": no section " .. name) then
            if homeKey then ctx.guests[homeKey .. ":" .. partKey] = true end
            for key in keys:gmatch("%S+") do
                need(ctx.known.keys[partKey][key], partKey .. ": unknown setting " .. key)
                need(not placed[key], "setting in two sections: " .. key)
                placed[key] = home.key .. "/" .. section
                local record = part and part.records[key]
                if record and NeedsRule(ctx, part, record, ctx.homeOf[partKey]) then
                    local row = record.editor and record.editor:find("^overlay:") and record.editor or record.control or key
                    rows[placed[key]] = rows[placed[key]] or {}
                    rows[placed[key]][row] = true
                end
            end
        end
    end
end

local function PlaceRules(ctx, need)
    local placed, rows = {}, {}
    for partKey, sections in pairs(ctx.data.rules) do
        if need(ctx.known.parts[partKey], ctx.module .. ": rules of an unknown part: " .. partKey) then
            PlacePart(ctx, partKey, sections, placed, rows, need)
        end
    end
    return placed, rows
end

-- A tile writes settings of its home's parts (its own or those with rules into it), each a value its rule takes.
local function CheckTile(ctx, homeKey, target, tile, need)
    if not need(type(tile.label) == "string" and next(tile.set), target .. ": a tile without label or values") then return end
    for key, value in pairs(tile.set) do
        local owner
        for partKey, part in pairs(ctx.parts) do
            if part.records[key] and (ctx.homeOf[partKey] and ctx.homeOf[partKey].key == homeKey
                or ctx.guests[homeKey .. ":" .. partKey]) then owner = part end
        end
        local rule = Rule(ctx.ns, ctx.module, key)
        if need(owner and rule, target .. " " .. tile.label .. ": no setting " .. key .. " in the home") then
            if rule.choices then
                need(type(value) == "number" and rule.choices[value] ~= nil, tile.label .. ": " .. key .. " has no choice " .. tostring(value))
            else
                need(type(value) == type(rule.default), tile.label .. ": " .. key .. " takes a " .. type(rule.default))
            end
        end
    end
end

local function CheckTiles(ctx, need)
    for target, tiles in pairs(ctx.data.tiles or {}) do
        local homeKey, section = target:match("^(%w+)/(.+)$")
        local home = ctx.byKey[homeKey]
        if need(home, "tiles of an unknown home: " .. target) then
            need(Sections(home, need)[section] and home.styles and home.styles[section] == "tiles", "tiles without a tile section: " .. target)
            for _, tile in ipairs(tiles) do CheckTile(ctx, homeKey, target, tile, need) end
        end
    end
end

local function Check(ns, module, spec, data, client)
    local problems, need = NewCheck()
    local ctx = { ns = ns, module = module, data = data, client = client, guests = {}, dropped = Dropped(spec, client) }
    ctx.parts, ctx.known = Parts(spec, client)
    ctx.byKey, ctx.homeOf = CheckHomes(ctx, need)
    local placed, rows = PlaceRules(ctx, need)
    for partKey, part in pairs(ctx.parts) do
        for key, record in pairs(part.records) do
            need(placed[key] or not NeedsRule(ctx, part, record, ctx.homeOf[partKey]),
                module .. ": setting without a home and section: " .. partKey .. "." .. key)
        end
    end
    for section, set in pairs(rows) do
        local count = 0
        for _ in pairs(set) do count = count + 1 end
        need(count <= MAX_ROWS, module .. " " .. section .. " has " .. count .. " rows")
    end
    CheckTiles(ctx, need)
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
    local _, problems = Check(ns, "xpBar", spec, copy, client)
    assert(#problems > 0, "the check stays green when " .. what)
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local ns = Catalog(flavor)
    local specs, P = LoadPages(ns)
    local client = flavor == "Forever" and "forever" or "retail"
    local total, failed = 0, 0
    for _, module in ipairs(MODULES) do
        local spec = assert(specs[module], "no registry " .. module)
        -- The tabs of HUDRegistry.lua get spec.homes from its Register (P.<Id>HomesData); the other two name theirs.
        local own = P[module:sub(1, 1):upper() .. module:sub(2) .. "HomesData"]
        local data = spec.homes and spec.homes() or own
        assert(type(spec.homes) == "function" or not OWN_REGISTRY[module], module .. ": the registry spec has no homes")
        assert(type(data) == "table" and (own == nil or own == data), module .. ": no homes data, or not the file's table")
        if not CLIENT_ONLY[module] or CLIENT_ONLY[module] == client then
            local count, problems = Check(ns, module, spec, data, client)
            for _, problem in ipairs(problems) do print("FAIL " .. flavor .. ": " .. problem) end
            failed, total = failed + #problems, total + count
            print(("%s %s: %d settings placed in %d homes"):format(flavor, module, count, #data.homes))
        end
    end
    assert(failed == 0, failed .. " problems on " .. flavor)
    local spec, data = specs.xpBar, P.XPBarHomesData
    MustFail(ns, spec, data, client, "a rule is removed", function(copy) copy.rules.whole.Track = nil end)
    MustFail(ns, spec, data, client, "an unknown setting is added",
        function(copy) copy.rules.whole.Track = "track noSuchSetting" end)
    MustFail(ns, spec, data, client, "a part loses its home", function(copy) table.remove(copy.homes, 2) end)
    MustFail(ns, spec, data, client, "a rule names a missing section", function(copy)
        copy.rules.fill["whole/No such section"], copy.rules.fill.Texture = copy.rules.fill.Texture, nil
    end)
    MustFail(ns, spec, data, client, "a tile writes a choice that does not exist",
        function(copy) copy.tiles["whole/Layout"][1].set.displayStyle = 9 end)
    print(("HUD tabs homes: %s %d settings placed, every row once"):format(flavor, total))
end
