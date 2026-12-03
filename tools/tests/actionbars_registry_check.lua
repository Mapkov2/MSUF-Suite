-- Action bars registry contract (editor pattern v2), one flavor per run; driven by
-- suite_actionbars_registry_contract.py for retail and forever.
-- usage: lua actionbars_registry_check.lua <suite root> <retail|forever>
-- Until the shared framework (Menu/EditorRegistry.lua) loads with the page, a stub
-- P.EditorRegistry.Register captures the spec, loads the real Suite catalog the way
-- the W1 dump scripts do, expands every row and checks: every catalog rule of actionbars (and
-- the hosted keyAudit/autoUprank rules) owned exactly once or dropped with a reason, no
-- duplicates, no owned+dropped overlap, limits (global <= 25 rows with and without the extra
-- geometry row, <= 4 groups, basics <= 8 per part on every bar), group order, legacy ids,
-- geometry keys without basics, client flags matching the catalog's hidden state, handles
-- known to ActionBarsPreviewMeta.lua.
local root, flavor = arg[1], arg[2] or "retail"
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
MSUF_NS = {}
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
SlashCmdList = {}
InCombatLockdown = function() return false end
if flavor == "forever" then GameEvent = { RegisterCamelotEvents = function() end } end
local ns = {}
for _, file in ipairs(Support.TocFiles(root, "MSUF_Suite")) do
    if file:match("%.lua$") then assert(loadfile(root .. "/MSUF_Suite/" .. file))("MSUF_Suite", ns) end
    if file == "Core/Suite.lua" then break end
end
local client = ns.Client and ns.Client.isForever and "forever" or "retail"
assert(client == flavor, "flavor detection: " .. client .. " vs " .. flavor)

local captured = {}
local P = { Suite = ns, Tr = function(text) return text end, MergedRows = { SHADOW = {} },
    EditorRegistry = { Register = function(id, spec) captured[id] = spec end } }
local page = root .. "/MSUF_Suite_Options/Pages/ActionBars/"
assert(loadfile(page .. "ActionBarsRegistryData.lua"))("MSUF_Suite_Options", P)
assert(loadfile(page .. "ActionBarsRegistry.lua"))("MSUF_Suite_Options", P)
assert(loadfile(page .. "ActionBarsPreviewMeta.lua"))("MSUF_Suite_Options", P)
local spec = assert(captured.actionbars, "Register was not called for actionbars")

local failures = {}
local function Fail(fmt, ...) failures[#failures + 1] = string.format(fmt, ...) end

-- Scope bits as the framework computes them from spec.scopes.
local BITS, ALL = {}, 0
for i, scope in ipairs(spec.scopes) do BITS[scope] = 2 ^ (i - 1); ALL = ALL + BITS[scope] end
local function Has(bits, bit) return bits % (bit + bit) >= bit end

-- Expand rows exactly as NameplatesRegistry.Build (continuation by group id).
local parts, byKey, owner, member, duplicates = {}, {}, {}, {}, {}
local titles = { size = "Size and position", look = "Look", colors = "Colors", text = "Text", shown = "When shown" }
for i = 1, #spec.groupTitles, 2 do titles[spec.groupTitles[i]] = spec.groupTitles[i + 1] end
local function Own(key, record, scope)
    if owner[key] then duplicates[#duplicates + 1] = key return end
    owner[key], member[key] = record, scope
end
local part
for _, chunk in ipairs(spec.data) do
    for _, row in ipairs(chunk(BITS, ALL)) do
        if type(row[2]) == "string" then
            part = { key = row[1], label = row[2], listGroup = row[3], applies = row[4], row = row, groups = {}, byId = {} }
            parts[#parts + 1], byKey[part.key] = part, part
        else
            local last = part.groups[#part.groups]
            local group = last and last.id == row[1] and last
            if not group then
                group = { id = row[1], records = {} }
                part.groups[#part.groups + 1], part.byId[row[1]] = group, group
                if not titles[row[1]] then Fail("group %s of %s has no title", row[1], part.key) end
            end
            for i = 2, #row do
                local record = row[i]
                record.group, record.part = group, part
                group.records[#group.records + 1] = record
                if type(record[2]) == "table" then
                    for m = 1, #record[2], 2 do
                        local key = spec.keyFor(record[1], record[2][m])
                        if key ~= record[1]:gsub("%*", record[2][m], 1) then Fail("keyFor differs for %s", record[1]) end
                        Own(key, record, record[2][m + 1])
                    end
                else
                    Own(record[1], record, record[2])
                end
            end
        end
    end
end
for _, key in ipairs(duplicates) do Fail("duplicate key %s", key) end

-- Catalog keys: actionbars rules bare, hosted modules as module:key.
local catalog, rules = {}, {}
for _, rule in ipairs(ns.SuiteCatalog.actionbars.controls) do catalog[#catalog + 1] = rule.key; rules[rule.key] = rule end
local unavailable = {}
-- The client APIs Auto-uprank checks for (WoW Forever ships them).
C_SpellBook = C_SpellBook or { IsSpellBookItemLowRank = function() end }
Enum = Enum or {}
Enum.ActionBarSet = Enum.ActionBarSet or {}
for _, id in ipairs({ "keyAudit", "autoUprank" }) do
    local hosted = ns.SuiteCatalog[id]
    -- A module unavailable on this client (Auto-uprank on Retail) hides all its rules.
    local off = hosted.available and not hosted.available()
    for _, rule in ipairs(hosted.controls) do
        local key = id .. ":" .. rule.key
        catalog[#catalog + 1] = key; rules[key] = rule
        if off then unavailable[key] = true end
    end
end
local dropped = spec.dropped()
local mapped, droppedCount = 0, 0
local known = {}
for _, key in ipairs(catalog) do
    known[key] = true
    local reason = dropped[key]
    if owner[key] and reason then Fail("%s is mapped and dropped", key)
    elseif owner[key] then mapped = mapped + 1
    elseif type(reason) == "string" and #reason > 20 and not reason:find("%.lua") then droppedCount = droppedCount + 1
    else Fail("%s is neither mapped nor dropped with a reason", key) end
end
-- A dotted id is a row the page builds itself over several catalog rules ("allBars.keybind"), not a setting.
local legacyAliases = { pagingTarget = "targetPage", pagingModifiers = "modifierPage" }
for key in pairs(owner) do
    local alias = legacyAliases[key] and owner[key].control == legacyAliases[key]
    if not known[key] and not alias and not key:find(".", 1, true) then Fail("registry key %s is not a catalog rule", key) end
end
for key in pairs(dropped) do if not known[key] then Fail("dropped key %s is not a catalog rule", key) end end

-- Client flags against the catalog's hidden state (catalog rules hidden on this client are client-only,
-- noControl, hidden+editor, or another client's).
local hiddenNotFlagged = 0
for key, record in pairs(owner) do
    local rule = rules[key]
    local hidden = rule and (rule.hidden or unavailable[key])
    if hidden and not (record.client and record.client ~= client) and not record.noControl
        and not (record.hidden and record.editor) then
        hiddenNotFlagged = hiddenNotFlagged + 1
        Fail("%s is hidden in the %s catalog but listed", key, client)
    end
    if rule and not hidden and record.client and record.client ~= client then
        Fail("%s is shown in the %s catalog but flagged client=%s", key, client, record.client)
    end
end

-- Counting (Nameplates Count), per part and bar, plus the framework's geometry row per group.
local function OnClient(record) return not record.client or record.client == client end
local function Rows(target, scope)
    local bit, seen, rows, basics, geoGroups = BITS[scope], {}, 0, 0, {}
    for _, group in ipairs(target.groups) do
        for _, record in ipairs(group.records) do
            local listed = false
            if OnClient(record) then
                if type(record[2]) == "table" then
                    for m = 1, #record[2], 2 do if record[2][m] == scope then listed = true end end
                else listed = Has(record[2], bit) end
            end
            if listed then
                if record.geometry then geoGroups[group.id] = true
                    if record.basics then Fail("geometry key %s has basics", record[1]) end
                end
                local editor = record.editor or ""
                local row = not (record.geometry or record.noControl or (record.hidden and not record.editor))
                    and (editor:find("^overlay:") and editor or record.control or record[1])
                if row and not seen[row] then seen[row] = true; rows = rows + 1 end
                if record.basics then basics = basics + 1 end
            end
        end
    end
    local extra = 0
    for _ in pairs(geoGroups) do extra = extra + 1 end
    return rows, rows + extra, basics
end
local order = { size = 1, look = 2, colors = 3, text = 4, shown = 5 }
local globalRows, globalWithGeometry = 0, 0
for _, p in ipairs(parts) do
    local last = 0
    for _, group in ipairs(p.groups) do
        local rank = order[group.id] or 6
        if rank < last then Fail("group order in %s: %s", p.key, group.id) end
        last = rank
        if #group.records == 0 then Fail("empty group %s.%s", p.key, group.id) end
    end
    for _, scope in ipairs(spec.scopes) do
        if Has(p.applies, BITS[scope]) and (not p.row.client or p.row.client == client) then
            local rows, withGeo, basics = Rows(p, scope)
            if basics > 8 then Fail("%s has %d basics on %s", p.key, basics, scope) end
            if rows == 0 and withGeo == 0 then Fail("%s lists nothing on %s", p.key, scope) end
            if p.key == spec.global then
                if withGeo > 25 then Fail("global part %d rows on %s", withGeo, scope) end
                globalRows, globalWithGeometry = math.max(globalRows, rows), math.max(globalWithGeometry, withGeo)
            end
        end
    end
end
if not byKey[spec.global] then Fail("global part %s missing", tostring(spec.global)) end
if #byKey[spec.global].groups > 4 then
    local ids = {}
    for _, g in ipairs(byKey[spec.global].groups) do ids[g.id] = true end
    local n = 0
    for _ in pairs(ids) do n = n + 1 end
    if n > 4 then Fail("global part has %d groups", n) end
end

-- Legacy ids land on an existing part and group.
local legacy = spec.legacy()
local legacyCount = 0
for id, home in pairs(legacy) do
    legacyCount = legacyCount + 1
    local partKey, groupId = home:match("^(%S+) (%S+)$")
    if not (byKey[partKey] and byKey[partKey].byId[groupId]) then Fail("legacy %s -> %s does not resolve", id, home) end
    local own, ownGroup = id:match("^([^_]+)_([^_]+)$")
    if own and byKey[own] and byKey[own].byId[ownGroup] and (own .. " " .. ownGroup) ~= home then
        Fail("legacy %s is shadowed by part %s group %s", id, own, ownGroup)
    end
end
for _, old in ipairs({ "actionbars_module", "look", "appearance", "cooldowns", "text", "behavior", "global_visibility",
    "bar_visibility", "bar_paging", "bar_paging_guided", "bar_layout", "bar_text", "bar_ornaments", "bar_background",
    "editor", "flyouts", "keyAudit_module" }) do
    if not legacy[old] then Fail("old section %s has no legacy home", old) end
end
for key, record in pairs(owner) do
    local section = record[3]
    if section and not legacy[section] and not section:match("^[^_]+_[^_]+$") then
        Fail("section %s of %s is not a legacy id", section, key)
    end
end

-- Hints referenced exist; handles are preview handles of the meta table.
local hints = spec.hints()
for key, record in pairs(owner) do
    if record.hint and not hints[record.hint] then Fail("hint %s of %s missing", record.hint, key) end
end
local meta = assert(P.ActionBarsPreviewMeta, "ActionBarsPreviewMeta.lua did not define P.ActionBarsPreviewMeta")
local handleCount = 0
for _, p in ipairs(parts) do
    for handle in (p.row.handles or ""):gmatch("%S+") do
        handleCount = handleCount + 1
        local entry = meta.handles[handle]
        if not entry then Fail("part %s handle %s is not in ActionBarsPreviewMeta", p.key, handle)
        elseif entry.part ~= p.key then Fail("handle %s names part %s, not %s", handle, tostring(entry.part), p.key) end
    end
end
-- The owner's tab model (2026-12-01): "All bars" is the first tab and holds only shared settings; a
-- bar tab holds only that bar's own settings (barN* keys, and bar 1's own behaviour keys). No key is on
-- both, a part lists only on tabs it has settings for, and every part lists somewhere.
if spec.scopes[1] ~= "all" then Fail("the first tab is %s, not All bars", tostring(spec.scopes[1])) end
local BAR1_OWN = { pageArrows = true, pageArrowSide = true, disableFormPaging = true, disableMoonkinPaging = true,
    disableSkyridingPaging = true, pagingTarget = true, pageFriendly = true, pageHostile = true, pagingModifiers = true,
    pageShift = true, pageCtrl = true, pageAlt = true, savedPageFriendly = true, savedPageHostile = true,
    savedPageShift = true, savedPageCtrl = true, savedPageAlt = true }
for key, bits in pairs(member) do
    local index = tonumber(key:match("^bar(%d+)%u"))
    local shared = Has(bits, BITS.all)
    if index and (shared or bits ~= BITS["bar" .. index]) then Fail("bar key %s is not on its own bar tab only", key) end
    if BAR1_OWN[key] and bits ~= BITS.bar1 then Fail("bar 1's own %s is not on the Bar 1 tab only", key) end
    if not index and not BAR1_OWN[key] and bits ~= BITS.all then Fail("shared key %s is not on All bars only", key) end
end
for _, p in ipairs(parts) do
    local seen = 0
    for _, scope in ipairs(spec.scopes) do
        local has = false
        for _, group in ipairs(p.groups) do
            for _, record in ipairs(group.records) do
                local scopeBits = record[2]
                if type(scopeBits) == "table" then
                    for m = 1, #scopeBits, 2 do has = has or Has(scopeBits[m + 1], BITS[scope]) end
                else
                    has = has or Has(scopeBits, BITS[scope])
                end
            end
        end
        local listed = p.applies ~= 0 and Has(p.applies, BITS[scope])
        if p.applies ~= 0 and has ~= listed then Fail("part %s lists on tab %s: %s, has settings there: %s", p.key, scope,
            tostring(listed), tostring(has)) end
        if listed then seen = seen + 1 end
    end
    if seen == 0 and (not p.row.client or p.row.client == client) then Fail("part %s lists on no tab", p.key) end
end
local tabs = {}
for _, scope in ipairs(spec.scopes) do tabs[#tabs + 1] = spec.scopeLabels(scope) end
if table.concat(tabs, ",") ~= "All bars,Bar 1,Bar 2,Bar 3,Bar 4,Bar 5,Bar 6,Bar 7,Bar 8,Bar 9,Bar 10,Stance,Pet" then
    Fail("tab titles %s", table.concat(tabs, ","))
end

-- Every geometry key of the registry is moved, resized or layered by a preview handle (or editMode).
local function MetaKeys(entry)
    local set = {}
    for _, field in ipairs({ "move", "size", "width", "height", "layer" }) do
        for key in (entry[field] or ""):gmatch("%S+") do set[key] = true end
    end
    return set
end
for key, record in pairs(owner) do
    if record.geometry then
        local covered = false
        for handle in (record.part.row.handles or ""):gmatch("%S+") do
            local entry = meta.handles[handle]
            if entry and MetaKeys(entry)[record[1]] then covered = true end
        end
        if not covered then Fail("geometry key %s (%s) has no preview handle in the meta table", key, record[1]) end
    end
end

local geometry = {}
for key, record in pairs(owner) do
    if record.geometry then geometry[record.geometry] = (geometry[record.geometry] or 0) + 1 end
end
local partCount = 0
for _, p in ipairs(parts) do if not p.row.client or p.row.client == client then partCount = partCount + 1 end end
print(string.format("%s: %d catalog rules, %d mapped, %d dropped, %d parts (%d on this client), global rows %d (%d with "
    .. "the geometry row), legacy ids %d, handles %d, geometry x %d y %d size %d width %d height %d layer %d",
    client, #catalog, mapped, droppedCount, #parts, partCount, globalRows, globalWithGeometry, legacyCount, handleCount,
    geometry.x or 0, geometry.y or 0, geometry.size or 0, geometry.width or 0, geometry.height or 0, geometry.layer or 0))
if #failures > 0 then
    for _, failure in ipairs(failures) do print("FAIL " .. failure) end
    os.exit(1)
end
print("ok")
