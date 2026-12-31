-- Shared check of a homes page (Menu/EditorHomes.lua, spec.homes): every setting the settings column shows (rows,
-- colors, part switches outside their home's row) sits in exactly one home and section on every scope and both font
-- variants of this client, through a rule (a setting that only reached its part's own end section has none); every
-- part is in exactly one home; the data names no unknown home, part, section or setting; a home is listed on a
-- scope exactly when it shows a setting there (shared-only homes stay off a single-frame scope).
-- local Homes = dofile(root .. "/tools/tests/suite_homes_support.lua")
-- local failures = Homes.Check(P, "nameplates")   -- a list of messages, empty when it holds
local Support = {}

local function Templates(registry, part)
    local known = {}
    for _, group in ipairs(part.groups) do
        for _, record in ipairs(group.records) do known[record[1]] = true end
    end
    return known
end

-- The data itself: homes, parts, rule keys and section names.
local function CheckData(mod, fail)
    local registry, data, owner = mod.registry, mod.spec.homes(), {}
    local homes = {}
    for _, home in ipairs(data.homes) do
        homes[home.key] = home
        for _, key in ipairs(home.parts or {}) do
            if not registry.Part(key) then fail("home %s names unknown part %s", home.key, key) end
            if owner[key] then fail("part %s is in homes %s and %s", key, owner[key], home.key) end
            owner[key] = home.key
        end
    end
    for _, part in ipairs(registry.Parts()) do
        if not owner[part.key] then fail("part %s is in no home", part.key) end
    end
    local sections = {}
    for key, home in pairs(homes) do
        sections[key] = {}
        for _, name in ipairs(home.sections or {}) do sections[key][(name:gsub("^[+~]", ""))] = true end
    end
    for partKey, map in pairs(data.rules or {}) do
        local part = registry.Part(partKey)
        local known = part and Templates(registry, part) or {}
        if not part then fail("rules name unknown part %s", partKey) end
        for name, keys in pairs(map) do
            local homeKey, section = name:match("^([^/]+)/(.+)$")
            homeKey, section = homeKey or owner[partKey], section or name
            if not (sections[homeKey] and sections[homeKey][section]) then
                fail("rules of %s name unknown section %s", partKey, name)
            end
            for key in keys:gmatch("%S+") do
                if part and not known[key] then fail("rules of %s name unknown setting %s", partKey, key) end
            end
        end
    end
end

-- Where each key of the column sits on one scope and variant: { [key] = { "home/section", ... } }. Inside one section a
-- key has one row (a color a tile also writes is the swatch row's: its search hit and its Reset).
local function OneRow(group, where, fail)
    local owner = {}
    for _, spec in ipairs(group.plan) do
        for _, key in ipairs(spec.note and {} or spec.keys) do
            if owner[key] and owner[key] ~= spec.id then fail("%s: %s is in rows %s and %s", where, key, owner[key], spec.id) end
            owner[key] = spec.id
        end
    end
end

local function Placed(mod, homes, scope, variant, fail)
    local placed, seen, tiles = {}, {}, {}
    for _, home in ipairs(homes.List()) do
        local focuses = { false }
        if home.picker then
            focuses = {}
            for _, part in ipairs(homes.PartsOn(home, scope)) do
                if homes.HomeOf(part, scope) == home then focuses[#focuses + 1] = part end
            end
        end
        for _, focus in ipairs(focuses) do
            for _, group in ipairs(homes.Sections(home.panel, scope, variant, focus or nil)) do
                local where, tiled = home.key .. "/" .. group.id, {}
                OneRow(group, scope .. " " .. where, fail)
                for _, spec in ipairs(group.plan) do
                    for _, key in ipairs(spec.editor == "homeTiles" and spec.keys or {}) do tiled[key] = true end
                end
                for _, key in ipairs(group.keys) do
                    local id = key .. "@" .. where
                    if not seen[id] then
                        seen[id] = true
                        local list = tiled[key] and tiles or placed
                        list[key] = list[key] or {}
                        list[key][#list[key] + 1] = group.section and group.section.fallback and "no rule: " .. where or where
                    end
                end
            end
        end
    end
    -- A tile writes a combination: a setting it writes is placed there only when no row of its own sits elsewhere.
    for key, where in pairs(tiles) do placed[key] = placed[key] or where end
    return placed
end

-- The keys the column must show on one scope and variant: every planned row of a part's own settings, its colors
-- and the part switches no home row or tile carries.
local function Wanted(mod, homes, scope, variant, client)
    local registry, wanted = mod.registry, {}
    for _, part in ipairs(registry.PartsFor(scope)) do
        local home = homes.HomeOf(part, scope)
        for _, group in ipairs(registry.ShownGroupsFor(part, scope)) do
            for _, spec in ipairs(mod.rows.Plan(part, group, scope, variant)) do
                -- A checklist item that is a picker tile or its own home's list switch has no checkbox.
                local own = spec.checklist and homes.Index().ofPart[spec.checklist.key]
                local carried = own and (own.picker or own.switch == spec.checklist.key)
                if not spec.note and not carried and registry.HomeOf(spec.keys[1]) == part then
                    for _, key in ipairs(spec.keys) do wanted[key] = part end
                end
            end
            for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
                local record = registry.Setting(key)
                local rule = not record.editor and mod.rows.Rule(key)
                local color = (record.color or rule and rule.color and not rule.hidden) and not registry.Dropped(key)
                    and not registry.PreviewEdited(record) and not record.noControl and not record.previewOnly
                local hidden = record.hidden == true or type(record.hidden) == "string"
                    and record.hidden:lower() == client
                local font = record.font == "suite" and variant ~= true or record.font == "shared" and variant == true
                if color and not hidden and not font then wanted[key] = part end
                local switch = record.presence and registry.SwitchOnly(record, key) and not registry.Dropped(key)
                if switch and not (home.picker or home.switch == part.key or part.locked or part.checklistParent) then
                    wanted[key] = part
                end
            end
        end
    end
    return wanted
end

-- A home is listed on a scope (EditorHomesList Shows) exactly when a setting of the column sits in it there.
local function Listed(list, mod, homes, placed, scope, variant, fail)
    local filled = {}
    for _, list in pairs(placed) do
        for _, where in ipairs(list) do filled[where:gsub("^no rule: ", ""):match("^[^/]+")] = true end
    end
    for _, home in ipairs(homes.List()) do
        local switch = home.switch and mod.registry.Part(home.switch)
        if switch and mod.registry.HasScope(switch.applies, scope) and #mod.registry.PresenceFor(switch, scope) > 0 then
            filled[home.key] = true
        end
        local shows = list.Shows(mod, home, scope, variant)
        if shows ~= (filled[home.key] == true) then
            fail("%s %s: home %s is %s but holds %s", scope, tostring(variant), home.key, shows and "listed" or "not listed",
                filled[home.key] and "settings" or "none")
        end
    end
end

function Support.Check(P, id)
    local mod = P.EditorRegistry.Module(id)
    local homes = P.EditorHomes.Of(mod)
    local failures = {}
    local function fail(text, ...) failures[#failures + 1] = text:format(...) end
    if not homes then
        fail("%s has no homes", id)
        return failures
    end
    local client = P.Suite.Client.isForever and "forever" or "retail"
    CheckData(mod, fail)
    for _, scope in ipairs(mod.registry.Scopes()) do
        for _, variant in ipairs({ false, true }) do
            local placed, wanted = Placed(mod, homes, scope, variant, fail), Wanted(mod, homes, scope, variant, client)
            Listed(P.EditorHomesList, mod, homes, placed, scope, variant, fail)
            for key, part in pairs(wanted) do
                local where = placed[key]
                if not where then
                    fail("%s %s %s (%s): in no section", scope, tostring(variant), key, part.key)
                elseif #where ~= 1 or where[1]:find("^no rule") then
                    fail("%s %s %s (%s): %s", scope, tostring(variant), key, part.key, table.concat(where, ", "))
                end
            end
        end
    end
    return failures
end

-- The homes index built again (a test that changed the data).
function Support.Reset(P, id)
    local mod = P.EditorRegistry.Module(id)
    mod.homesIndex = nil
end

return Support
