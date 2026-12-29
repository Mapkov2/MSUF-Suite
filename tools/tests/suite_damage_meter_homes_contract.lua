-- Homes of the damage meter page (DamageMeterHomesData.lua) against its registry data and the real catalog, on Retail
-- and WoW Forever: every part in exactly one home; every setting a tab shows as a row is in exactly one section of its
-- part's home on every scope that lists it; every section a rule names is one of its home's sections; no rule names an
-- unknown part, a key of another part, a key the client drops or a key twice; the tiles name their home's section and
-- settings of it; a window tab lists the shared styling and not the meter-wide settings (look, data), All windows the
-- reverse for the window's own ones. Red when a rule is removed or an unknown key is added.
-- usage: lua suite_damage_meter_homes_contract.lua <suite root>
local root = assert(arg[1]):gsub("\\", "/")

local function Load(flavor)
    local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
    MSUF_NS = {}
    WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
    SlashCmdList = {}
    InCombatLockdown = function() return false end
    GameEvent = flavor == "forever" and { RegisterCamelotEvents = function() end } or nil
    local ns, addon = {}, "MSUF_Suite"
    for _, file in ipairs(Support.TocFiles(root, addon)) do
        if file:match("%.lua$") then assert(loadfile(root .. "/" .. addon .. "/" .. file))(addon, ns) end
        if file == "Core/Suite.lua" then break end
    end
    assert((ns.Client.isForever and "forever" or "retail") == flavor, "flavor stub did not take")
    local captured
    local P = { Tr = function(s) return s end, DamageMeterWindow = { ALL = "all" }, Suite = ns }
    local function Capture(id, spec) captured = spec return {} end
    local mod = { nav = { Reveal = function() return false end } }
    P.EditorRegistry, P.EditorShell = { Register = Capture, Module = function() return mod end }, { Register = Capture }
    local dir = root .. "/MSUF_Suite_Options/Pages/DamageMeter/"
    for _, file in ipairs({ "DamageMeterRegistryData.lua", "DamageMeterHomesData.lua", "DamageMeterRegistry.lua" }) do
        assert(loadfile(dir .. file))("MSUF_Suite_Options", P)
    end
    assert(captured and captured.homes, "the registry spec has no homes")
    return captured, ns.SuiteCatalog.damageMeter, captured.homes()
end

local function Check(flavor, mutate)
    local spec, catalog, data = Load(flavor)
    if mutate then mutate(data) end
    local fails = {}
    local function Fail(text) fails[#fails + 1] = text end
    local bits, all = {}, 0
    for i, scope in ipairs(spec.scopes) do bits[scope] = 2 ^ (i - 1) all = all + bits[scope] end
    local function Has(value, bit) return value % (bit + bit) >= bit end
    local dropped = {}
    for _, entry in ipairs(spec.dropped()) do
        if not entry.client or entry.client == flavor then
            for i = 3, #entry do for key in entry[i]:gmatch("%S+") do dropped[key] = true end end
        end
    end
    -- The registry's parts and their settings: template ("*Type") -> { record, keys by scope }.
    local parts, partOf, part = {}, {}, nil
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk(spec.unpack(bits, all))) do
            if type(row[2]) == "string" then
                part = { key = row[1], applies = row[4], row = row, settings = {} }
                parts[#parts + 1], parts[row[1]] = part, part
            else
                for i = 2, #row do
                    local record = row[i]
                    part.settings[#part.settings + 1] = record
                    partOf[record[1]] = part
                end
            end
        end
    end
    -- Homes: each part in one.
    local homeOf, homes = {}, {}
    for _, home in ipairs(data.homes) do
        homes[home.key] = home
        home.names = {}
        for _, name in ipairs(home.sections or {}) do
            local plain = name:gsub("^[+~]", "")
            if home.names[plain] then Fail("section twice in " .. home.key .. ": " .. plain) end
            home.names[plain] = name:sub(1, 1) == "~" and "caption" or "section"
        end
        for _, key in ipairs(home.parts) do
            if not parts[key] then Fail("home " .. home.key .. " names an unknown part: " .. key) end
            if homeOf[key] then Fail("part in two homes: " .. key) end
            homeOf[key] = home
        end
        if home.switch and not homeOf[home.switch] then Fail("home switch is not one of its parts: " .. home.key) end
    end
    for _, p in ipairs(parts) do
        if not homeOf[p.key] then Fail("part without a home: " .. p.key) end
    end
    -- Rules: setting key -> its section.
    local placed = {}
    for partKey, map in pairs(data.rules) do
        local owner = parts[partKey]
        if not owner then Fail("rules for an unknown part: " .. partKey) end
        for name, keys in pairs(map) do
            local homeKey, section = name:match("^([^/]+)/(.+)$")
            local home = homes[homeKey or ""] or homeOf[partKey]
            section = section or name
            if not (home and home.names[section] == "section") then
                Fail(("rule section %s of %s is not a section of its home"):format(name, partKey))
            end
            for key in keys:gmatch("%S+") do
                if placed[key] then Fail("key in two sections: " .. key) end
                placed[key] = { home = home, section = section }
                if partOf[key] ~= owner then Fail(("rule key %s is not a setting of %s"):format(key, partKey)) end
                if dropped[key] then Fail("rule for a setting " .. flavor .. " drops: " .. key) end
            end
        end
    end
    -- Only Edit Mode owns the frame picker. The corner selector keeps its existing Place row.
    if partOf.timerFrameAnchor ~= parts.floatingTimer or placed.timerFrameAnchor
        or not placed.timerAnchor or placed.timerAnchor.home ~= homes.clock or placed.timerAnchor.section ~= "Place" then
        Fail("floating timer frame and corner anchors do not have distinct homes")
    end
    -- Every setting with a row on a scope: in a section (geometry, previewOnly, noControl and the part's own switch
    -- excepted), on every scope.
    local function OnClient(record) return not record.client or record.client == flavor end
    local rows, onWindow, onAll = 0, {}, {}
    for _, p in ipairs(parts) do
        for _, record in ipairs(p.settings) do
            local template = record[1]
            local first = type(record[2]) == "table" and template:gsub("%*", "w1", 1) or template
            local rule = catalog.rules[first]
            -- A part's own switch is carried by its home's list row only when the part is that home's switch.
            local own = record.presence and p.row.presence == template and type(rule and rule.default) == "boolean"
                and homeOf[p.key] and homeOf[p.key].switch == p.key
            local exempt = record.geometry or record.previewOnly or record.noControl or own
                or (record.hidden == true or record.hidden == flavor) and not record.editor
            local key = type(record[2]) == "table" and template or template
            local scopeBits = type(record[2]) == "table" and record[2][2] or record[2]
            if template == "timerFrameAnchor" and (not record.editMode or not record.hidden or not record.noControl
                or record[3] or scopeBits ~= all or record.geometry or record.editor) then
                Fail("timer frame picker must be shared and reachable only in Edit Mode")
            end
            if OnClient(record) and not dropped[first] and not exempt then
                rows = rows + 1
                if not placed[key] then Fail("setting without a home section: " .. key .. " (" .. p.key .. ")") end
                if Has(scopeBits, bits.w1) then onWindow[key] = true end
                if Has(scopeBits, bits.all) then onAll[key] = true end
            end
        end
    end
    -- A home that holds a window's own settings on a window tab says which of its sections every window shares:
    -- they come after the caption "~Same for all windows" (the part's chip names the window there).
    local own, shared = {}, {}
    for key, at in pairs(placed) do
        if onWindow[key] then
            local id = at.home.key .. "/" .. at.section
            if key:find("*", 1, true) then own[at.home.key] = true else shared[id] = true end
        end
    end
    for _, home in ipairs(data.homes) do
        local captioned = false
        for _, name in ipairs(home.sections or {}) do
            if name == "~Same for all windows" then captioned = true end
            local plain = name:gsub("^[+~]", "")
            if own[home.key] and shared[home.key .. "/" .. plain] and not captioned then
                Fail(("window tab: shared section %s of %s is not under \"Same for all windows\""):format(plain, home.key))
            end
        end
    end
    if homes.background.switch ~= "windowBg" or parts.windowBg.row.presence ~= "bgAlpha" then Fail("background has no opacity switch") end
    if homes.icons.value ~= "iconStyle" or homes.icons.switch then Fail("icon style missing") end
    if homes.shown.value ~= "*LoadVisibility" then Fail("window visibility missing") end
    for label, key in pairs({ ["Always show me"] = "showPlayer", ["Rank numbers"] = "rank", ["Lines between bars"] = "rowSeparators" }) do
        if homes.bars.switches[label] ~= key or placed[key].section ~= label then Fail("missing switch: " .. label) end
    end
    if placed.separatorAlpha.section ~= "Lines between bars" then Fail("line options outside their fold") end
    -- Tiles: in a tiles section of their home, writing settings of that section.
    for id, list in pairs(data.tiles or {}) do
        local homeKey, section = id:match("^([^/]+)/(.+)$")
        local home = homes[homeKey or ""]
        if not (home and home.names[section] and home.styles and home.styles[section] == "tiles") then
            Fail("tiles for no tiles section: " .. id)
        end
        for _, tile in ipairs(list) do
            for key in pairs(tile.set) do
                local at = placed[key]
                if not (at and at.home == home and at.section == section) then Fail("tile writes outside its section: " .. key) end
            end
        end
    end
    -- What the tabs list: the window tab has the bars and not the look; All windows the look and not the meter type.
    for key, wanted in pairs({ barTexture = true, classColors = true, font = true, look = false, windowCount = false,
        visibility = false, ["*Type"] = true }) do
        if (onWindow[key] == true) ~= wanted then Fail(("window tab lists %s: %s"):format(key, tostring(onWindow[key]))) end
    end
    for key, wanted in pairs({ barTexture = true, look = true, windowCount = true, ["*Type"] = false, ["*LoadVisibility"] = false }) do
        if (onAll[key] == true) ~= wanted then Fail(("All windows lists %s: %s"):format(key, tostring(onAll[key]))) end
    end
    return fails, rows, #data.homes, #parts
end

for _, flavor in ipairs({ "retail", "forever" }) do
    local fails, rows, homes, parts = Check(flavor)
    for _, text in ipairs(fails) do print("FAIL " .. text) end
    assert(#fails == 0, "damage meter homes contract failed on " .. flavor)
    print(("%s: %d homes, %d parts, %d setting rows each in one section"):format(flavor, homes, parts, rows))
    -- Mutations: a removed rule and an unknown key must fail.
    local removed = Check(flavor, function(data) data.rules.bars["Texture"] = nil end)
    assert(#removed > 0 and removed[1]:find("barTexture", 1, true), "a removed rule did not fail")
    local unknown = Check(flavor, function(data) data.rules.bars["Texture"] = "barTexture noSuchSetting" end)
    assert(#unknown > 0 and unknown[1]:find("noSuchSetting", 1, true), "an unknown key did not fail")
end
GameEvent = nil
print("DAMAGE_METER_HOMES_PASS")
