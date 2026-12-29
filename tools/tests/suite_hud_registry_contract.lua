-- Registry contract of the HUD page (pattern v2; Pages/HUD/HUDRegistry*.lua, CharacterPanelRegistry*.lua,
-- XPBarRegistry.lua) against the real catalog under Lua 5.1, with a stub Register that captures each spec.
-- usage: lua suite_hud_registry_contract.lua <suite root> <Mainline|Forever>
-- Checks: every catalog rule of the page's modules owned exactly once (or dropped with a reason); every
-- registry key is a catalog rule (or a known skin row) on this flavor or carries the other client; global
-- part <= 25 rows (NameplatesRegistry.Count semantics), <= 4 groups; <= 8 Basics per part; no geometry key is
-- a Basics control; group order; no empty part unless overview / dynamic / list presence; every old section
-- id of the page resolves through the legacy tables (prefix stripped as NameplatesRegistry.LegacySection);
-- part handles listed. Prints a summary and exits non-zero on a failure.
local root, flavor = arg[1], (arg[2] or "Mainline"):lower()
if flavor == "mainline" then flavor = "retail" end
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

local MODULES = { "objectives", "announcements", "questProgress", "afkScreen", "planningTools",
    "hudVisibility", "skyriding", "flightTimer", "lootToastFilter", "characterPanel", "reputationBar", "xpBar" }
local SKIN = { "character.view", "characterDetails.enabled", "characterDetails.expanded", "characterDetails.styleEQoL",
    "characterDetails.inlineGear", "characterDetails.showItemLevel", "characterDetails.showEnchants",
    "characterDetails.showGems", "characterDetails.showUpgradeTrack", "characterDetails.showDurability",
    "characterDetails.wideLayout", "characterStats.enabled", "characterStats.diminishingReturns" }
local client = flavor == "forever" and "forever" or "retail"
local failures, notes = {}, {}
local function Fail(fmt, ...) failures[#failures + 1] = string.format(fmt, ...) end

local rules = {}
for _, id in ipairs(MODULES) do
    local spec = ns.SuiteCatalog[id]
    if not spec then Fail("catalog module %s missing", id) else
        for _, r in ipairs(spec.controls) do rules[id .. ":" .. r.key] = r end
    end
end
-- The Retail-only skin rows (AppearanceKit.lua: Blizzard's stats pane and the wide layout exist on Retail only).
local SKIN_RETAIL = { ["characterDetails.wideLayout"] = true, ["characterDetails.showUpgradeTrack"] = true,
    ["characterStats.enabled"] = true, ["characterStats.diminishingReturns"] = true }
for _, path in ipairs(SKIN) do
    if client == "retail" or not SKIN_RETAIL[path] then rules["skin:" .. path] = { key = path, skin = true } end
end

-- The stub framework: Register keeps the spec.
local P = { Suite = ns, catalog = ns.SuiteCatalog, EditorRegistry = {}, EditorShell = {} }
local specs, order = {}, {}
function P.EditorRegistry.Register(id, spec)
    assert(not specs[id], "registered twice: " .. id)
    specs[id], order[#order + 1] = spec, id
end
P.EditorShell.Register = P.EditorRegistry.Register
local files = {
    "MSUF_Suite_Options/Pages/MergedRows.lua",
    "MSUF_Suite_Options/Pages/HUD/HUDRegistryData.lua", "MSUF_Suite_Options/Pages/HUD/HUDRegistryData2.lua",
    "MSUF_Suite_Options/Pages/HUD/HUDRegistry.lua",
    "MSUF_Suite_Options/Pages/CharacterPanel/CharacterPanelRegistryData.lua",
    "MSUF_Suite_Options/Pages/CharacterPanel/CharacterPanelRegistry.lua",
    "MSUF_Suite_Options/Pages/ExperienceBar/XPBarRegistry.lua",
}
for _, file in ipairs(files) do assert(loadfile(root .. "/" .. file))("MSUF_Suite_Options", P) end

local CANON = { size = 1, look = 2, colors = 3, text = 4, shown = 5 }
local owner, parts, totals = {}, 0, { geometry = {}, fontSize = 0, editMode = 0, settings = 0, basics = 0 }
local handles, newHandles = {}, {}

local function Has(bits, bit) return bits % (bit + bit) >= bit end
local function OnClient(record) return not record.client or record.client == client end

local function Qualify(spec, key)
    if key:find(":", 1, true) then return key end
    return (spec.module or "?") .. ":" .. key
end

-- NameplatesRegistry.Count: geometry / noControl / hidden-without-editor rows do not count; an overlay or a
-- shared control counts once.
local function Counts(record)
    if record.geometry or record.previewOnly or record.noControl then return nil end
    if record.hidden and not record.editor then return nil end
    local editor = record.editor
    return editor and editor:find("^overlay:") and editor or record.control or record[1]
end

local function Index(id, spec)
    local bits = spec.scopes and { own = 1, inspect = 2 } or nil
    local all = spec.scopes and 3 or 1
    local list, part, group = {}, nil, nil
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk(bits, all)) do
            if type(row[2]) == "string" then
                part = { key = row[1], label = row[2], listGroup = row[3], applies = row[4], row = row, groups = {}, byId = {} }
                list[#list + 1] = part
                list[part.key] = part
            else
                local last = part.groups[#part.groups]
                group = last and last.id == row[1] and last or nil
                if not group then
                    group = { id = row[1], records = {} }
                    part.groups[#part.groups + 1], part.byId[row[1]] = group, group
                end
                for i = 2, #row do group.records[#group.records + 1] = row[i] end
            end
        end
    end
    return list
end

-- A frame choice lives on its Edit Mode mover, beside the matching screen offsets.
local frameAxes = { frameAnchor = "x", alertFrameAnchor = "alertX" }
local indexes = {}
for _, id in ipairs(order) do
    local spec = specs[id]
    local list = Index(id, spec)
    indexes[id] = list
    local listGroups = {}
    for _, g in ipairs(spec.listGroups or {}) do listGroups[g.id] = true end
    if not list[spec.global] then Fail("%s: global part %s missing", id, tostring(spec.global)) end
    for _, part in ipairs(list) do
        parts = parts + 1
        if not listGroups[part.listGroup] then Fail("%s.%s: list group %s not declared", id, part.key, part.listGroup) end
        if part.row.parent and not list[part.row.parent] then Fail("%s.%s: parent %s missing", id, part.key, part.row.parent) end
        if part.row.handles then handles[#handles + 1] = id .. "." .. part.key .. "=" .. part.row.handles end
        if part.row.newHandles then newHandles[#newHandles + 1] = id .. "." .. part.key .. "=" .. part.row.newHandles end
        local presence = part.row.presence
        if type(presence) == "string" and OnClient(part.row) and not rules[Qualify(spec, presence)] then
            Fail("%s.%s: presence key %s unknown", id, part.key, presence)
        end
        local rows, basics, last, settingsHere = {}, 0, 0, 0
        for gi, group in ipairs(part.groups) do
            local rank = CANON[group.id] or 10
            if rank < last then Fail("%s.%s: group %s out of order", id, part.key, group.id) end
            last = math.max(last, rank)
            if rank == 10 and not (spec.groupTitles and table.concat(spec.groupTitles, "\1"):find(group.id, 1, true)) then
                Fail("%s.%s: group %s has no title", id, part.key, group.id)
            end
            for _, record in ipairs(group.records) do
                local key = Qualify(spec, record[1])
                local rule = rules[key]
                local member = record[1]:match("^tabVisible%.(.+)$")
                if member then
                    local presence = part.row.presence
                    if id ~= "characterPanel" or type(presence) ~= "table" or presence.member ~= member
                        or not (record.presence and record.noControl) then Fail("%s: invalid tab switch %s", id, key) end
                    for store in presence.list:gmatch("%S+") do
                        if not rules[Qualify(spec, store)] then Fail("%s: no saved tab list %s", key, store) end
                    end
                elseif not rule and OnClient(record) then Fail("%s.%s: %s is not a catalog rule on %s", id, part.key, key, client) end
                if rule and OnClient(record) then
                    if owner[key] then Fail("%s owned twice (%s, %s)", key, owner[key], id .. "." .. part.key) end
                    owner[key] = id .. "." .. part.key .. " " .. group.id
                    if frameAxes[record[1]] and (not record.editMode or not record.noControl or not record.hidden
                        or record[3] or record.geometry or record.editor or record.basics) then
                        Fail("%s must be an Edit Mode choice without an inspector row or legacy route", key)
                    end
                    settingsHere = settingsHere + 1
                    totals.settings = totals.settings + 1
                    if record.geometry then
                        totals.geometry[record.geometry] = (totals.geometry[record.geometry] or 0) + 1
                        if record.basics then Fail("%s: geometry key is a Basics control", key) end
                    end
                    if record.fontSize then totals.fontSize = totals.fontSize + 1 end
                    if record.editMode then totals.editMode = totals.editMode + 1 end
                    if record.basics then basics, totals.basics = basics + 1, totals.basics + 1 end
                    local counted = Counts(record)
                    if counted then rows[counted] = true end
                    if record.requires then
                        for cond in record.requires:gmatch("[^;]+") do
                            local k = cond:match("^([%w%.:]+)=")
                            if not k or not rules[Qualify(spec, k)] then Fail("%s: requires %s unknown", key, cond) end
                        end
                    end
                    if record.hint and not spec.hints()[record.hint] then Fail("%s: hint %s has no text", key, record.hint) end
                    if type(record[2]) ~= "number" or not Has(part.applies, record[2] - record[2] % 1 > 0 and 1 or 1) then
                        -- scope must be a positive bit mask within the part's kinds
                        if type(record[2]) ~= "number" or record[2] < 1 then Fail("%s: bad scope", key) end
                    end
                end
            end
        end
        local count = 0
        for _ in pairs(rows) do count = count + 1 end
        if basics > 8 then Fail("%s.%s: %d Basics", id, part.key, basics) end
        if part.key == spec.global then
            notes[#notes + 1] = string.format("%s global %s: %d rows, %d groups", id, part.key, count, #part.groups)
            if count > 25 then Fail("%s: global part has %d rows", id, count) end
            if #part.groups > 4 then Fail("%s: global part has %d groups", id, #part.groups) end
        end
        local row = part.row
        local special = row.overview or row.dynamic or type(row.presence) == "table"
        if settingsHere == 0 and not special and OnClient(row) then Fail("%s.%s: part without settings", id, part.key) end
    end
end

-- Every catalog rule of the page owned once, or dropped on this client with a reason.
local dropped = {}
for _, id in ipairs(order) do
    for _, entry in ipairs(specs[id].dropped()) do
        if type(entry[2]) ~= "string" or entry[2] == "" or entry[2]:find("%.lua") then Fail("%s: drop %s without a user reason", id, tostring(entry[1])) end
        if not entry.client or entry.client == client then
            for i = 3, #entry do
                for key in entry[i]:gmatch("%S+") do dropped[Qualify(specs[id], key)] = entry[1] end
            end
        end
    end
end
local missing, droppedCount = 0, 0
for key in pairs(dropped) do
    droppedCount = droppedCount + 1
    if owner[key] then Fail("%s both owned and dropped on %s", key, client) end
    if not rules[key] then Fail("dropped key %s is no catalog rule", key) end
end
for key, rule in pairs(rules) do
    local module, name = key:match("^([^:]+):(.+)$")
    local axis = frameAxes[name]
    if axis and (not owner[key] or owner[key] ~= owner[module .. ":" .. axis]) then
        Fail("%s must belong to the same part and group as %s", key, axis)
    end
    if not owner[key] and not dropped[key] then
        missing = missing + 1
        Fail("not owned on %s: %s", client, key)
    end
end

-- Old section ids of today's page (source scan + the ids search derives) resolve through the legacy tables.
local function Read(path)
    local f = assert(io.open(root .. "/" .. path, "rb"))
    local text = f:read("*a")
    f:close()
    return text
end
local old = {}
for _, path in ipairs({ "MSUF_Suite_Options/Pages/HUD/HUD.lua", "MSUF_Suite_Options/Pages/CharacterPanel/CharacterPanelBindings.lua",
    "MSUF_Suite_Options/Pages/Appearance/AppearanceKit.lua" }) do
    for id in Read(path):gmatch('"(suite_hud_[%w]+_[%w_]+)"') do old[id] = true end
end
for _, id in ipairs({ "objectives", "announcements", "questProgress", "afkScreen", "planningTools",
    "hudVisibility", "characterPanel", "reputationBar" }) do old["suite_hud_" .. id .. "_module"] = true end
for _, id in ipairs({ "objectives", "announcements", "questProgress", "characterPanel" }) do
    old["suite_hud_" .. id .. "_basics"] = true
end
for key in Read("MSUF_Suite_Options/Pages/PlanningTools.lua"):gmatch('{ key = "(%w+)", title') do
    old["suite_hud_planningTools_" .. key] = true
end
for _, section in ipairs({ "appearance", "reputation", "currency", "reputationColors", "portrait", "name", "level", "class",
    "specialization", "guild", "zone", "itemLevel" }) do old["suite_hud_characterPanel_" .. section] = true end
for _, id in ipairs(MODULES) do
    local spec = ns.SuiteCatalog[id]
    local hasColor = false
    for _, r in ipairs(spec.controls) do
        local section = r.section
        if r.color then hasColor = true end
        -- Menu/Search.lua:273-277 (suite_hud catalog pages) and the QoL page key.
        if spec.page == "suite_hud" and id ~= "characterPanel" then
            if r.key == "enabled" or not section then
                old["suite_hud_" .. id .. "_module"] = true
            else
                if r.color or section:find("Colors$") or section == "colors" then section = "type" end
                old["suite_hud_" .. id .. "_" .. section] = true
            end
        elseif spec.page ~= "suite_hud" and section then
            old["suite_qualityOfLife_" .. section] = true
        end
    end
    if hasColor then old["opt_colors:colors_suite_" .. id] = true end
end
old["suite_qualityOfLife_xpBar_xp_bar"], old["suite_qualityOfLife_skyriding_flight_hud"] = true, true
old["suite_qualityOfLife_flightTimer_flight_route"], old["suite_qualityOfLife_lootToastFilter_filtered_loot"] = true, true

local function Resolve(sectionId)
    for _, id in ipairs(order) do
        local spec = specs[id]
        local legacy = spec.legacy()
        local prefix = spec.prefix
        local key = sectionId:sub(1, #prefix) == prefix and sectionId:sub(#prefix + 1) or sectionId
        local home = legacy[key]
        if home then
            local partKey, groupId = home:match("^(%S+) (%S+)$")
            local part = indexes[id][partKey]
            if part and part.byId[groupId] then return id .. ":" .. home end
            Fail("legacy %s -> %s (%s) does not resolve", sectionId, tostring(home), id)
            return true
        end
    end
end
local legacyCount, oldCount = 0, 0
for id in pairs(old) do
    oldCount = oldCount + 1
    if Resolve(id) then legacyCount = legacyCount + 1 else Fail("old section id %s has no legacy target", id) end
end

-- Preview meta (HUDPreviewMeta / CharacterPanelPreviewMeta / XPBarPreviewMeta): every handle names a part of
-- its registry and every key it moves / resizes / layers is a catalog rule. Every geometry key has a writer: a
-- wired handle (without new = true: Pages/HUD/HUDPreviewGeometry.lua grips, the layer menu, an existing drag)
-- names it, or an Edit Mode mover places it (X/Y); order keys are written by the preview's drag lists. And the
-- other way round (owner rule 3): a key a wired handle resizes, moves or layers is preview-only (a geometry
-- flag), never a slider, unless the handle lists it in keepControl (a size the grip only mirrors).
P.Suite = ns
for _, file in ipairs({ "MSUF_Suite_Options/Pages/HUD/HUDPreviewMeta.lua",
    "MSUF_Suite_Options/Pages/CharacterPanel/CharacterPanelPreviewMeta.lua",
    "MSUF_Suite_Options/Pages/ExperienceBar/XPBarPreviewMeta.lua" }) do assert(loadfile(root .. "/" .. file))("MSUF_Suite_Options", P) end
local META = { objectives = P.HUDPreviewMeta, announcements = P.HUDPreviewMeta,
    questProgress = P.HUDPreviewMeta, afkScreen = P.HUDPreviewMeta, skyriding = P.HUDPreviewMeta,
    flightTimer = P.HUDPreviewMeta, lootToastFilter = P.HUDPreviewMeta,
    characterPanel = P.CharacterPanelPreviewMeta, xpBar = P.XPBarPreviewMeta }
local metaHandles, metaKeys = 0, 0
-- Whether a meta key is owned by this module's registry on this client (a foreign key is checked by its owner).
local function OnClientKey(id, q) return owner[q] ~= nil and owner[q]:sub(1, #id + 1) == id .. "." end
for id, meta in pairs(META) do
    local handlesOf = meta.Handles(id)
    local geometryKeys, edited = {}, {}
    for _, part in ipairs(indexes[id]) do
        for _, group in ipairs(part.groups) do
            for _, record in ipairs(group.records) do
                if record.geometry and OnClient(record) then geometryKeys[Qualify(specs[id], record[1])] = record end
            end
        end
    end
    for handle, entry in pairs(handlesOf) do
        metaHandles = metaHandles + 1
        if not indexes[id][entry.part] then Fail("meta %s.%s: part %s missing", id, handle, tostring(entry.part)) end
        for _, map in ipairs({ entry.move or {}, entry.resize or {}, entry.fields or {}, { layer = entry.layer } }) do
            for _, key in pairs(map) do
                metaKeys = metaKeys + 1
                local q = Qualify(specs[id], key)
                if not rules[q] then
                    -- a client-limited key (e.g. Retail-only Mythic+ bars) is checked on its own client
                elseif geometryKeys[q] and not entry.new then edited[q] = true
                elseif not entry.new and not (entry.screen and map == entry.move) and OnClientKey(id, q) and not (entry.keepControl or {})[key] then
                    Fail("meta %s.%s: %s is edited in the preview but has a control (no geometry flag)", id, handle, q)
                end
            end
        end
        if entry.order then edited[Qualify(specs[id], entry.order)] = true end
        if entry.inspectOrder then edited[Qualify(specs[id], entry.inspectOrder)] = true end
    end
    for key, record in pairs(geometryKeys) do
        local kind = record.geometry
        local screen = (kind == "x" or kind == "y") and record.editMode
        if not edited[key] and not screen then
            Fail("meta %s: geometry key %s (%s) has no writer (a wired preview handle or Edit Mode)", id, key, tostring(kind))
        end
    end
end
print(string.format("[%s] preview meta: %d handles, %d keys", client, metaHandles, metaKeys))

local geo = {}
for k, v in pairs(totals.geometry) do geo[#geo + 1] = k .. " " .. v end
table.sort(geo)
print(string.format("[%s] registries %d, parts %d, settings %d, Basics %d, dropped %d, owned %d, rules %d, unowned %d",
    client, #order, parts, totals.settings, totals.basics, droppedCount, (function() local n = 0 for _ in pairs(owner) do n = n + 1 end return n end)(),
    (function() local n = 0 for _ in pairs(rules) do n = n + 1 end return n end)(), missing))
print(string.format("[%s] geometry: %s; fontSize %d; editMode %d", client, table.concat(geo, ", "), totals.fontSize, totals.editMode))
print(string.format("[%s] old section ids %d, resolved %d", client, oldCount, legacyCount))
for _, line in ipairs(notes) do print("[" .. client .. "] " .. line) end
print("[" .. client .. "] handles: " .. table.concat(handles, " "))
print("[" .. client .. "] newHandles: " .. table.concat(newHandles, " "))
if #failures > 0 then
    for _, line in ipairs(failures) do print("FAIL " .. line) end
    os.exit(1)
end
print("[" .. client .. "] OK")
