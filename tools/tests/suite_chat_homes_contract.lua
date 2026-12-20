-- Chat homes contract: every setting row of the Chat page (ChatRegistryData.lua) is in exactly one home and
-- section of ChatHomesData.lua on Retail and Forever, every part in exactly one home, no unknown part, setting,
-- home or section in the data; switches and tiles name real settings. Mutations prove the check goes red when a
-- rule is removed or an unknown setting is added.
-- usage: lua suite_chat_homes_contract.lua <suite root>
local root = assert(arg[1], "suite root"):gsub("\\", "/")
local PAGE = root .. "/MSUF_Suite_Options/Pages/Chat/"
local checks = 0

local function Spec(flavor)
    local captured
    local P = { Suite = { Client = { isForever = flavor == "Forever" } }, ChatEditor = { adapter = {}, Install = function() end } }
    local function Capture(id, spec) captured = { id = id, spec = spec } return {} end
    P.EditorRegistry, P.EditorShell = { Register = Capture }, { Register = Capture }
    assert(loadfile(PAGE .. "ChatHomesData.lua"))("MSUF_Suite_Options", P)
    assert(loadfile(PAGE .. "ChatRegistryData.lua"))("MSUF_Suite_Options", P)
    assert(loadfile(PAGE .. "ChatRegistry.lua"))("MSUF_Suite_Options", P)
    assert(captured and captured.spec.homes, "the Chat registry spec has no homes")
    assert(captured.spec.homes() == P.ChatHomesData, "spec.homes does not return P.ChatHomesData")
    return captured.spec, P.ChatHomesData
end

-- Parts and their setting records as the registry lists them on one client (row[4] == 0: not on this client).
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

-- A row in the settings column needs a rule; preview geometry and no-control rows do not.
local function NeedsRule(record) return not record.geometry and not record.noControl end

local function Words(text)
    local list = {}
    for word in tostring(text):gmatch("%S+") do list[#list + 1] = word end
    return list
end

-- Returns the list of problems (empty = green) and the number of placed settings.
local function Problems(data, parts, order)
    local problems, placed = {}, 0
    local function Fail(text) problems[#problems + 1] = text end
    local homeOf, homes, tabs = {}, {}, {}
    for i = 1, #(data.tabs or {}), 2 do tabs[data.tabs[i]] = true end
    for _, home in ipairs(data.homes) do
        if homes[home.key] then Fail("home listed twice: " .. home.key) end
        local sections = {}
        for _, name in ipairs(home.sections) do
            local plain = name:gsub("^[+~]", "")
            if sections[plain] then Fail("section twice in " .. home.key .. ": " .. plain) end
            sections[plain] = name:sub(1, 1) == "~" and "caption" or "rows"
        end
        homes[home.key] = { home = home, sections = sections, used = {} }
        if data.tabs and not tabs[home.tab] then Fail("home without a page tab: " .. home.key) end
        for _, key in ipairs(home.parts) do
            if not parts[key] then Fail("unknown part in home " .. home.key .. ": " .. key)
            elseif homeOf[key] then Fail("part in two homes: " .. key)
            else homeOf[key] = home.key end
        end
        if home.switch and homeOf[home.switch] ~= home.key then Fail("home switch is not its part: " .. home.key) end
    end
    for _, key in ipairs(order) do
        -- A part this client does not have (row[4] == 0) lists nowhere and needs no home.
        if not homeOf[key] and not parts[key].absent then Fail("part without a home: " .. key) end
    end
    local where = {}
    for partKey, sections in pairs(data.rules) do
        local part = parts[partKey]
        if not part then Fail("rule for an unknown part: " .. partKey) else
            local own = {}
            for _, record in ipairs(part.records) do own[record[1]] = record end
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
                    else where[key] = name end
                end
            end
        end
    end
    -- A tile's settings live in its tiles section (as the homes layer places them), unless a rule gives one its own
    -- row elsewhere (the tile writes a combination; Boxes turns the tab strip's tabPanel on too).
    for name, tiles in pairs(data.tiles or {}) do
        local tileKeys = {}
        for _, tile in ipairs(tiles) do
            for key in pairs(tile.set) do tileKeys[key] = true end
        end
        for key in pairs(tileKeys) do
            where[key] = where[key] or name
        end
    end
    for _, key in ipairs(order) do
        local part = parts[key]
        for _, record in ipairs(part.records) do
            if where[record[1]] then placed = placed + 1
            -- A part's own switch needs no rule only where it is its home's list switch.
            elseif (NeedsRule(record) or record[1] == part.switch) and not part.absent
                and not (record[1] == part.switch and homes[homeOf[key]].home.switch == key) then
                Fail(("setting without a home: %s (%s)"):format(record[1], key))
            end
        end
    end
    for key, entry in pairs(homes) do
        for section, kind in pairs(entry.sections) do
            local switch = entry.home.switches and entry.home.switches[section]
            if kind == "rows" and not entry.used[section] then Fail(("empty section %s/%s"):format(key, section)) end
            if switch and not where[switch] then
                local known = false
                for _, partKey in ipairs(entry.home.parts) do known = known or parts[partKey].switch == switch end
                if not known then Fail(("section switch is no setting here: %s/%s"):format(key, section)) end
            end
        end
    end
    for name, tiles in pairs(data.tiles or {}) do
        local homeKey, section = name:match("^([^/]+)/(.+)$")
        local entry = homes[homeKey or ""]
        if not (entry and entry.home.styles and entry.home.styles[section] == "tiles") then Fail("tiles without a home: " .. name) end
        for _, tile in ipairs(tiles) do
            for key in pairs(tile.set) do
                local known = false
                for _, part in pairs(parts) do
                    for _, record in ipairs(part.records) do known = known or record[1] == key end
                end
                if not known then Fail(("tile %s writes an unknown setting: %s"):format(tile.label, key)) end
            end
        end
    end
    return problems, placed, where
end

local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, inner in pairs(value) do copy[key] = Copy(inner) end
    return copy
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local client = flavor == "Forever" and "forever" or "retail"
    local spec, data = Spec(flavor)
    local parts, order = Parts(spec, client)
    local problems, placed, where = Problems(data, parts, order)
    checks = checks + 1
    assert(#problems == 0, flavor .. ":\n" .. table.concat(problems, "\n"))
    -- Existence alone does not detect a silent move between two valid sections.
    local function CheckTabLocation(locations)
        assert(locations.hideCombatLogTab == "Style" and locations.hideTabArt == "Style"
            and locations.tabPanelGap == "More", flavor .. ": chat tab settings changed section")
    end
    CheckTabLocation(where)
    local moved = Copy(data)
    local tabs = moved.rules.tabs
    tabs.Style = tabs.Style:gsub("%f[%w]hideCombatLogTab%f[%W]", "")
    tabs.More = tabs.More .. " hideCombatLogTab"
    local issues, _, shifted = Problems(moved, parts, order)
    assert(#issues == 0 and not pcall(CheckTabLocation, shifted), "a valid but misplaced setting stayed green")
    checks = checks + 2
    -- Red when one rule is removed (the setting has no home) and when an unknown setting is added.
    local removed = Copy(data)
    removed.rules.history["How much"] = "saveHistory maxLines"
    checks = checks + 1
    assert(#Problems(removed, parts, order) > 0, "a removed rule stays green")
    local unknown = Copy(data)
    unknown.rules.links.Links = "linkURLs notAChatSetting"
    checks = checks + 1
    assert(#Problems(unknown, parts, order) > 0, "an unknown setting stays green")
    local twice = Copy(data)
    twice.homes[1].parts[#twice.homes[1].parts + 1] = "history"
    checks = checks + 1
    assert(#Problems(twice, parts, order) > 0, "a part in two homes stays green")
    print(("Chat homes %s: %d homes, %d settings placed"):format(flavor, #data.homes, placed))
end
print(("Chat homes contract: %d checks passed"):format(checks))
