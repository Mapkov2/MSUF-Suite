-- Tooltips homes contract: every setting row of the Tooltips page (TooltipsRegistryData.lua) is in exactly one
-- home and section of TooltipsHomesData.lua on Retail and Forever and on every tab (scope) that shows it, every
-- part in exactly one home, no unknown part, setting, home or section in the data; section switches name real
-- settings. Mutations prove the check goes red when a rule is removed or an unknown setting is added.
-- usage: lua suite_tooltips_homes_contract.lua <suite root>
local root = assert(arg[1], "suite root"):gsub("\\", "/")
local PAGE = root .. "/MSUF_Suite_Options/Pages/Appearance/"
local checks = 0

local function Spec(flavor)
    local captured
    local P = { Suite = { Client = { isForever = flavor == "Forever" } } }
    P.EditorShell = { Register = function(id, spec) captured = { id = id, spec = spec } return {} end }
    assert(loadfile(PAGE .. "TooltipsHomesData.lua"))("MSUF_Suite_Options", P)
    assert(loadfile(PAGE .. "TooltipsRegistryData.lua"))("MSUF_Suite_Options", P)
    assert(loadfile(PAGE .. "TooltipsRegistry.lua"))("MSUF_Suite_Options", P)
    assert(captured and captured.id == "tooltipAppearance" and captured.spec.homes, "the Tooltips registry spec has no homes")
    assert(captured.spec.homes() == P.TooltipsHomesData, "spec.homes does not return P.TooltipsHomesData")
    return captured.spec, P.TooltipsHomesData
end

-- The scopes a record or part reaches (bits against the registry's scope bits).
local function Has(bits, bit) return bits % (bit + bit) >= bit end

-- Parts and their records on one client; each record knows the scopes it shows on.
local function Parts(spec, client)
    local B, ALL = {}, 0
    for index, scope in ipairs(spec.scopes) do B[scope] = 2 ^ (index - 1) ALL = ALL + B[scope] end
    local parts, order, any, part = {}, {}, {}, nil
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk(B, ALL)) do
            if type(row[2]) == "string" then
                part = { key = row[1], applies = row[4], records = {} }
                parts[part.key], order[#order + 1] = part, part.key
            else
                for i = 2, #row do
                    local record, scopes = row[i], {}
                    any[record[1]] = part.key
                    local bits = record[2]
                    for _, scope in ipairs(spec.scopes) do
                        local on = false
                        if type(bits) == "table" then
                            for m = 2, #bits, 2 do on = on or Has(bits[m], B[scope]) end
                        else
                            on = Has(bits, B[scope])
                        end
                        if on then scopes[#scopes + 1] = scope end
                    end
                    if not record.client or record.client == client then
                        part.records[#part.records + 1] = { key = record[1], record = record, scopes = scopes }
                    end
                end
            end
        end
    end
    return parts, order, any
end

-- A row in the settings column needs a rule; preview geometry and no-control rows do not.
local function NeedsRule(record) return not record.geometry and not record.noControl end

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
    return homes, homeOf
end

-- Returns the list of problems (empty = green) and the placed settings per scope.
local function Problems(data, parts, order, any)
    local problems, placed = {}, {}
    local function Fail(text) problems[#problems + 1] = text end
    local homes, homeOf = Homes(data, parts, order, Fail)
    local where = {}
    for partKey, sections in pairs(data.rules) do
        if not parts[partKey] then Fail("rule for an unknown part: " .. partKey) else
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
                    if any[key] ~= partKey then Fail(("unknown setting in %s: %s"):format(partKey, key))
                    elseif where[key] then Fail("setting in two sections: " .. key)
                    else where[key] = homeKey .. "/" .. section end
                end
            end
        end
    end
    for _, key in ipairs(order) do
        for _, entry in ipairs(parts[key].records) do
            if where[entry.key] then
                for _, scope in ipairs(entry.scopes) do placed[scope] = (placed[scope] or 0) + 1 end
            elseif NeedsRule(entry.record) then
                Fail(("setting without a home: %s (%s)"):format(entry.key, key))
            end
        end
    end
    for key, entry in pairs(homes) do
        for section, kind in pairs(entry.sections) do
            if kind == "rows" and not entry.used[section] then Fail(("empty section %s/%s"):format(key, section)) end
            local switch = entry.home.switches and entry.home.switches[section]
            if switch and where[switch] ~= key .. "/" .. section then
                Fail(("section switch is no setting of that section: %s/%s"):format(key, section))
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

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local client = flavor == "Forever" and "forever" or "retail"
    local spec, data = Spec(flavor)
    local parts, order, any = Parts(spec, client)
    local problems, placed = Problems(data, parts, order, any)
    checks = checks + 1
    assert(#problems == 0, flavor .. ":\n" .. table.concat(problems, "\n"))
    -- The Units tab lists the nine homes of the picture MSUF-Tooltips-Units.png (the frame is the shared look).
    local units = {}
    for _, home in ipairs(data.homes) do
        for _, key in ipairs(home.parts) do
            local applies = parts[key].applies
            if Has(applies, 2 ^ 3) then units[#units + 1] = home.key break end
        end
    end
    checks = checks + 1
    assert(table.concat(units, " ") == "style place shown title lines health power background border", "Units tab homes: " .. table.concat(units, " "))
    -- Red when one rule is removed (the setting has no home) and when an unknown setting is added.
    local removed = Copy(data)
    removed.rules.power.Bar = "skin:theme.tooltipLayout.unitPowerTexture"
    checks = checks + 1
    assert(#Problems(removed, parts, order, any) > 0, "a removed rule stays green")
    local unknown = Copy(data)
    unknown.rules.border.Frame = unknown.rules.border.Frame .. " skin:theme.tooltipLayout.notASetting"
    checks = checks + 1
    assert(#Problems(unknown, parts, order, any) > 0, "an unknown setting stays green")
    local twice = Copy(data)
    twice.homes[1].parts[#twice.homes[1].parts + 1] = "border"
    checks = checks + 1
    assert(#Problems(twice, parts, order, any) > 0, "a part in two homes stays green")
    local counts = {}
    for _, scope in ipairs(spec.scopes) do counts[#counts + 1] = ("%s=%d"):format(scope, placed[scope] or 0) end
    print(("Tooltips homes %s: %d homes, settings placed per tab: %s"):format(flavor, #data.homes, table.concat(counts, " ")))
end
print(("Tooltips homes contract: %d checks passed"):format(checks))
