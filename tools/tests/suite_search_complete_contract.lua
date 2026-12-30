-- Every Suite setting a player can reach in the options window has a menu search result.
--
-- The settings come from the pages, not from the search: every key an editor registry
-- places in a part and group on any scope (minus what the page itself shows no control
-- for on this client: hidden records, dropped keys, rules the page cannot use), and every
-- catalog rule of a module without an editor. Each must have a provider row that names
-- it (its setting key, or its section and name for a host setting). Every row must lead
-- to a page that exists and, on an editor page, to a part, group or old section the
-- navigation knows. Copies of one setting on several scopes or addon parts carry one
-- foldKey with distinct foldNames, so the menu shows them as one result.
--   lua suite_search_complete_contract.lua <suiteRoot> [Mainline|Forever] [locale] [hostRoot]
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local locale = arg[3] or "enUS"
local host = (arg[4] or (root .. "/../MidnightSimpleUnitFrames-8.0")):gsub("\\", "/"):gsub("/$", "")
assert(flavor == "Mainline" or flavor == "Forever", "the Suite supports Retail and WoW Forever only")
local S = dofile(root .. "/tools/tests/suite_search_world.lua")(root, host, flavor, locale, true)
local P, Suite, M = S.P, S.Suite, S.M

local failures = {}
local function Check(condition, message)
    if not condition then failures[#failures + 1] = flavor .. " " .. locale .. ": " .. message end
    return condition
end

-- Controls the page reaches through another found control, each with why.
local REACHED_ELSEWHERE = {
    -- Shown only while "Use global visibility" is on, inside that found setting.
    { "^actionbars:bar%d+SharedVisibility%.link$" },
    -- Rows and size repeats "Show this bar"; a search opens its own row under When shown.
    { "^actionbars:bar%d+Visibility%.layout$" },
    -- The line order lists of the Tooltip lines part (found by the part and its lines).
    { "^tooltipAppearance:tooltipDetails:%a+ContentOrder$" },
    -- The keyword list lives in the "Manage keyword alerts" tool (an action row).
    { "^chat:keywordAlerts:words$" }, { "^chat:keywordAlerts:phraseOptions$" },
    -- Damage Meter window skins: the page hides them while the Damage Meter module owns those windows.
    { "^skinning:skin:hud%.damageMeter%a+$" },
}
local function ReachedElsewhere(id)
    for _, case in ipairs(REACHED_ELSEWHERE) do
        if id:find(case[1]) then return true end
    end
    return false
end

local rows = P.SearchRows()
-- Exercise the host's actual header results as well as the provider inventory.
-- Opt in to the full pass so ordinary integration runs stay small.
if arg[5] == "--questions" then
    local records, checked, first, missed = S.Ready(), 0, 0, 0
    for _, row in ipairs(records) do
        local provider, target = row.providerRow, row.exactTarget
        if provider and target and (target.settingKey or target.controlId)
            and (row.key:match("^suite_") or row.key == "gameplay" and provider.suiteModuleId) then
            local place = row.hint
            if row.group and place:sub(1, #row.group + 3) == row.group .. " > " then place = place:sub(#row.group + 4) end
            local question = "How do I change " .. place:gsub(" > ", " ") .. " " .. row.label .. "?"
            if #question > 120 then question = place .. " > " .. row.label end
            local rank
            for i, hit in ipairs(S.api.SearchPages(question)) do
                local found = hit.exactTarget
                if hit == row or found and hit.key == row.key and target.controlId and found.controlId == target.controlId
                    and found.settingKey == target.settingKey and found.prepareKind == target.prepareKind
                    and found.prepareValue == target.prepareValue then rank = i break end
            end
            checked = checked + 1
            if rank == 1 then first = first + 1 end
            if not rank or rank > 6 then
                missed = missed + 1
                if missed <= 10 then print("MISS", question, target.settingKey or target.controlId, rank) end
            end
        end
    end
    print(flavor, "English qualified queries", checked, "first", first, "outside first six", missed)
    Check(checked > 6000 and missed == 0, "qualified Suite question coverage")
end
local bySetting, byPlace = {}, {}
for _, row in ipairs(rows) do
    if row.settingKey then bySetting[row.settingKey] = true end
    if row.suiteModuleId and row.suiteRuleKey then bySetting["msufsuite." .. row.suiteModuleId .. "." .. row.suiteRuleKey] = true end
    byPlace[tostring(row.sectionId) .. "\031" .. tostring(row.label)] = true
end

------------------------------------------------------------------ every reachable setting
local client = Suite.Client.isForever and "forever" or "retail"
local editors = {}
for id, mod in pairs(P.EditorRegistry.Modules()) do
    if mod.registry and (P.catalog[id] == nil or P.Available(id)) then
        P.EditorShell.Ensure(mod)
        editors[id] = mod
    end
end
local reachable, missing, perModule = 0, {}, {}
local function Missing(id, key, label)
    local name = id .. ":" .. key
    if ReachedElsewhere(name) then return end
    missing[#missing + 1] = name .. " (" .. tostring(label) .. ")"
    perModule[id] = (perModule[id] or 0) + 1
end

local function EditorPlaces(mod)
    local spec, seen = P.EditorRegistry.Catalog(mod), {}
    local registry = mod.registry
    for _, kind in ipairs(registry.Scopes()) do
        for _, part in ipairs(registry.PartsFor(kind)) do
            for _, group in ipairs(registry.GroupsFor(part, kind)) do
                for _, key in ipairs(registry.SettingsFor(part, group, kind)) do
                    if not seen[key] then
                        seen[key] = true
                        local record = registry.Setting(key)
                        local owner, field = key:match("^([^:]+):(.+)$")
                        local rule = not owner and spec.rules[key]
                        local hasRow = record and (registry.RowId(record, key) or registry.RowId(record, key, true)) ~= nil
                        local shown = record and not record.noControl and not registry.Dropped(key)
                            and not ((record.hidden == true or record.hidden == client) and not record.editor)
                            and not (rule and rule.hidden and not hasRow)
                            and not (rule and rule.requires and P.Requires[rule.requires] and not P.Requires[rule.requires]())
                            and not (rule and spec.controlAvailable and not spec.controlAvailable(rule))
                            -- Retired settings a module keeps for old profiles (the page builds no row).
                            and not (rule and mod.adapter.Searchable and mod.adapter.Searchable(rule, key) == false)
                        if shown then
                            reachable = reachable + 1
                            local settingKey = "msufsuite." .. (owner and (owner .. "." .. field) or (mod.id .. "." .. key))
                            local entry = mod.search.EntryFor(key)
                            local label = entry and entry.label
                            if mod.page == "suite_tooltips" and entry then
                                label = entry.visible == "X" and P.Tr("Horizontal offset")
                                    or entry.visible == "Y" and P.Tr("Vertical offset") or label
                            end
                            if not (bySetting[settingKey] or entry and byPlace[tostring(entry.sectionId) .. "\031" .. tostring(label)]) then
                                Missing(mod.id, key, label or (rule and rule.label))
                            end
                        end
                    end
                end
            end
        end
    end
end
for _, mod in pairs(editors) do EditorPlaces(mod) end

-- Modules without an editor of their own (Quality of Life features, fed tools): their catalog rules.
local fed = {}
for _, mod in pairs(editors) do for _, id in ipairs(mod.spec.feeds or {}) do fed[id] = true end end
for _, id in ipairs(P.order) do
    local spec = P.catalog[id]
    if P.Available(id) and not editors[id] and not fed[id] then
        for key, rule in pairs(spec.rules) do
            local shown = not rule.hidden
                and not (rule.requires and P.Requires[rule.requires] and not P.Requires[rule.requires]())
                and not (spec.controlAvailable and not spec.controlAvailable(rule, P.S.Config(id)))
            if shown then
                reachable = reachable + 1
                if not bySetting["msufsuite." .. id .. "." .. key] then Missing(id, key, rule.label) end
            end
        end
    end
end
table.sort(missing)
Check(reachable > 7000, "only " .. reachable .. " reachable settings enumerated")
Check(#missing == 0, #missing .. " reachable settings have no search result, e.g. "
    .. table.concat(missing, "; ", 1, math.min(12, #missing)))

------------------------------------------------------------------ every row leads somewhere
local dangling = {}
local editorByPage = {}
for _, mod in pairs(editors) do
    editorByPage[mod.page] = editorByPage[mod.page] or {}
    table.insert(editorByPage[mod.page], mod)
end
local function EditorSection(pageKey, sectionId)
    for _, mod in ipairs(editorByPage[pageKey] or {}) do
        local prefix = mod.prefix
        if sectionId:sub(1, #prefix) == prefix then
            local rest = sectionId:sub(#prefix + 1)
            if mod.search.GroupFor(sectionId) or mod.search.PartFor(rest) or mod.registry.Part(rest)
                or mod.search.Source().LegacySection(sectionId) or rest:find("^more_") or rest:find("^status_offset_") then
                return true
            end
        end
    end
    return false
end
-- Quality of Life feature sections (the HUD and Gameplay pages route them to their editor parts).
local featureSections, features = {}, {}
for _, feature in ipairs(P.QualityOfLifeSearchFeatures or {}) do
    features[feature.id] = true
    for _, section in ipairs(feature.sections) do featureSections["suite_qualityOfLife_" .. feature.id .. "_" .. section] = true end
end
local function FeatureSection(sectionId)
    local rest = sectionId:match("^suite_qualityOfLife_(.+)$")
    local id = rest and rest:match("^([^_]+)_")
    return id ~= nil and features[id] == true
end
local editorRows = 0
for _, row in ipairs(rows) do
    if not (M.pages and M.pages[row.pageKey]) then
        dangling[#dangling + 1] = "page " .. tostring(row.pageKey) .. " for " .. tostring(row.label)
    elseif row.sectionId and FeatureSection(row.sectionId) then
        if not featureSections[row.sectionId] then dangling[#dangling + 1] = "feature section " .. row.sectionId end
    elseif row.sectionId and editorByPage[row.pageKey] and row.suiteModuleId and editors[row.suiteModuleId] then
        editorRows = editorRows + 1
        if not EditorSection(row.pageKey, row.sectionId) then
            dangling[#dangling + 1] = row.pageKey .. " " .. row.sectionId .. " for " .. tostring(row.label)
        end
    end
end
Check(#dangling == 0, #dangling .. " rows lead nowhere, e.g. " .. table.concat(dangling, "; ", 1, math.min(8, #dangling)))
Check(editorRows > 5000, "only " .. editorRows .. " editor rows checked for their place")

------------------------------------------------------------------ copies fold into one result
local folds, results = {}, 0
for _, row in ipairs(rows) do
    if row.foldKey then
        local fold = folds[row.foldKey]
        if not fold then
            fold = { names = {}, page = row.pageKey, label = row.label }
            folds[row.foldKey] = fold
            results = results + 1
        end
        Check(type(row.foldName) == "string" and row.foldName ~= "", "fold row without a name: " .. tostring(row.label))
        Check(not fold.names[row.foldName], "two rows of one fold share the name " .. tostring(row.foldName) .. " (" .. tostring(row.label) .. ")")
        Check(fold.page == row.pageKey and fold.label == row.label, "a fold spans pages or names: " .. tostring(row.label))
        fold.names[row.foldName or ""] = true
    else
        results = results + 1
    end
end
local function FoldSize(pageKey, label)
    label = P.Tr(label)
    local best = 0
    for _, fold in pairs(folds) do
        if fold.page == pageKey and fold.label == label then
            local count = 0
            for _ in pairs(fold.names) do count = count + 1 end
            best = math.max(best, count)
        end
    end
    return best
end
Check(FoldSize("suite_nameplates", "Show health text") >= 3, "nameplate types of one setting are not folded")
Check(FoldSize("suite_actionbars", "Rows") >= 10, "action bars of one setting are not folded")
Check(FoldSize("suite_skin", "Less opaque window") >= 10, "addon skins of one setting are not folded")

-- Report only: per module, the result labels that come from this locale's file and those shown in English
-- (no entry: the game falls back to the English text). Names (addons, bars, spells) count as English.
if locale ~= "enUS" then
    local L, translated = Suite.L, {}
    for key, value in pairs(L) do if type(value) == "string" and value ~= key then translated[value] = true end end
    local byModule, order = {}, {}
    for _, row in ipairs(rows) do
        if row.label and row.kind ~= "page" then
            local module = row.suiteModuleId or row.pageKey
            local counts = byModule[module]
            if not counts then counts = { 0, 0 }; byModule[module] = counts; order[#order + 1] = module end
            if translated[row.label] then counts[1] = counts[1] + 1 else counts[2] = counts[2] + 1 end
        end
    end
    table.sort(order)
    local total = { 0, 0 }
    for _, module in ipairs(order) do
        local counts = byModule[module]
        total[1], total[2] = total[1] + counts[1], total[2] + counts[2]
        print(string.format("  locale %s %s %s: %d translated, %d English", locale, flavor, module, counts[1], counts[2]))
    end
    print(string.format("  locale %s %s all: %d translated, %d English", locale, flavor, total[1], total[2]))
end

if #failures > 0 then error("suite_search_complete_contract failed:\n  " .. table.concat(failures, "\n  ")) end
print(string.format("suite_search_complete_contract: ok (%s %s, %d reachable settings found, %d rows, %d results after folding)",
    flavor, locale, reachable, #rows, results))
