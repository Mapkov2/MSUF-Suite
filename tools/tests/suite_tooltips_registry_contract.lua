-- Tooltips editor registry contract (pattern v2, REGISTRY_FORMAT.md): the registry data
-- (TooltipsRegistryData.lua, TooltipsRegistry.lua) against the real catalog of the client.
-- usage: lua suite_tooltips_registry_contract.lua <suite root> <Mainline|Forever>
-- Loads the Suite catalog, the framework's Menu/EditorRegistry.lua and the registry files, then
-- checks: every catalog rule of the ten tooltip modules mapped exactly once or dropped with a
-- reason, every card field and host key owned, no unknown or duplicate keys, client tags agree
-- with the catalog's hidden / unavailable state, no empty part per kind, the global part <= 25
-- rows and <= 4 groups, basics <= 8 and never a geometry key, groups in order with titles, every
-- legacy id and record section resolves, part handles are preview handle ids, PreviewMeta keys
-- and parts exist, and the framework's PartOf / Count / LegacySection / Dropped agree.
local root = arg[1]
local flavor = (arg[2] == "Forever" or arg[2] == "forever") and "forever" or "retail"
local frameworkFile = root .. "/MSUF_Suite_Options/Menu/EditorRegistry.lua"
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
local isForever = flavor == "forever"
local client = isForever and "forever" or "retail"
local failures, notes = {}, {}
local function Fail(fmt, ...) failures[#failures + 1] = string.format(fmt, ...) end

-- ------------------------------------------------------------ P stub + registry
local P = { Suite = { Client = { isForever = isForever } }, catalog = ns.SuiteCatalog }
local captured
assert(loadfile(frameworkFile))("MSUF_Suite_Options", P)
P.EditorShell = { Register = function(id, spec)
    captured = { id = id, spec = spec }
    return P.EditorRegistry.Register(id, spec)
end }
local dir = root .. "/MSUF_Suite_Options/Pages/Appearance/"
assert(loadfile(dir .. "TooltipsRegistryData.lua"))("MSUF_Suite_Options", P)
assert(loadfile(dir .. "TooltipsRegistry.lua"))("MSUF_Suite_Options", P)
assert(captured and captured.id == "tooltipAppearance", "Register was not called with the catalog id")
local spec = captured.spec
assert(ns.SuiteCatalog.tooltipAppearance, "catalog id tooltipAppearance missing")

-- ------------------------------------------------------------ expand the rows ourselves
local KINDS = spec.scopes
local B, ALL = {}, 0
for i, kind in ipairs(KINDS) do B[kind] = 2 ^ (i - 1); ALL = ALL + B[kind] end
local function Has(bits, bit) return bits % (bit + bit) >= bit end
local parts, owner, partOf, order = {}, {}, {}, {}
local current
for _, chunk in ipairs(spec.data) do
    local rows = chunk(B, ALL)
    for _, row in ipairs(rows) do
        if type(row[2]) == "string" then
            current = { key = row[1], label = row[2], listGroup = row[3], applies = row[4], row = row, groups = {}, groupById = {} }
            parts[#parts + 1], parts[row[1]] = current, current
        else
            local group = current.groups[#current.groups]
            if not (group and group.id == row[1]) then
                group = { id = row[1], records = {} }
                current.groups[#current.groups + 1], current.groupById[row[1]] = group, group
            end
            for i = 2, #row do
                local record = row[i]
                group.records[#group.records + 1] = record
                local scope = record[2]
                local function Own(key, bits)
                    if owner[key] then Fail("duplicate key %s", key) end
                    owner[key], partOf[key] = { record = record, bits = bits, part = current, group = group }, current
                    order[#order + 1] = key
                end
                if type(scope) == "table" then
                    for m = 1, #scope, 2 do Own((record[1]:gsub("%*", scope[m], 1)), scope[m + 1]) end
                else
                    Own(record[1], scope)
                end
                if record[3] ~= false and type(record[3]) ~= "string" then Fail("bad section on %s", record[1]) end
            end
        end
    end
end

-- dropped
local dropped = {}
for _, entry in ipairs(spec.dropped()) do
    assert(type(entry[2]) == "string" and #entry[2] > 20, "drop reason missing")
    for i = 3, #entry do for key in entry[i]:gmatch("%S+") do dropped[key] = entry end end
end

-- ------------------------------------------------------------ coverage
local IDS = { "tooltipAppearance", "tooltipDetails", "tooltipIDs", "tooltipVisibility", "itemCounts", "tooltipSpellCopy",
    "tooltipMPlusScore", "tooltipClassColors", "auctionPriceTooltip", "gatheringTooltips" }
local known, catalogRules, mapped, droppedCount = {}, 0, 0, 0
local function KeyOf(id, rule) return id == "tooltipAppearance" and rule or id .. ":" .. rule end
for _, id in ipairs(IDS) do
    local module = ns.SuiteCatalog[id]
    local available = not module.available or module.available() == true
    for _, rule in ipairs(module.controls) do
        local key = KeyOf(id, rule.key)
        known[key] = true
        catalogRules = catalogRules + 1
        local own, drop = owner[key], dropped[key]
        if own and drop then Fail("%s is mapped and dropped", key) end
        if not own and not drop then Fail("%s is neither mapped nor dropped", key) end
        if own then
            mapped = mapped + 1
            local rc = own.record.client
            local shownHere = rc == nil or rc == client
            -- a rule the catalog shows on this client must be on the page here (custom-row rules are hidden on both)
            local hiddenHere = rule.hidden == true
            if not shownHere and not hiddenHere and available then
                Fail("%s is tagged client=%s but the %s catalog shows it", key, tostring(rc), client)
            end
            if shownHere and not available and not own.record.noControl then
                Fail("%s shows on %s but its module is unavailable there", key, client)
            end
        else
            droppedCount = droppedCount + 1
        end
    end
end
local layout = ns.TooltipAppearance.defaults.tooltipLayout
local cardFields = 0
for field in pairs(layout) do
    local key = "skin:theme.tooltipLayout." .. field
    known[key] = true
    cardFields = cardFields + 1
    if not owner[key] then Fail("card field %s is not mapped", key) end
end
for _, field in ipairs({ "unitTooltipProvider", "unitTooltipAnchor", "unitTooltipMode", "unitTooltipModifier" }) do
    known["general." .. field] = true
    if not owner["general." .. field] then Fail("host key general.%s is not mapped", field) end
end
for key in pairs(owner) do if not known[key] then Fail("unknown key %s", key) end end
for key in pairs(dropped) do if not known[key] then Fail("dropped key %s is not a catalog rule", key) end end

-- ------------------------------------------------------------ structure
local titles = {}
for _, id in ipairs({ "size", "look", "colors", "text", "shown" }) do titles[id] = true end
local extra = spec.groupTitles()
for i = 1, #extra, 2 do titles[extra[i]] = true end
local listGroups = {}
for _, g in ipairs(spec.listGroups) do listGroups[g.id] = true end
local HANDLES = {}
-- The preview's handle ids (TooltipsPreviewMeta.Handles mirrors them; both must agree).
assert(loadfile(dir .. "TooltipsPreviewMeta.lua"))("MSUF_Suite_Options", P)
local meta = P.TooltipsPreviewMeta.Handles()
for id in ("header title icon data rule border background health healthText power " ..
    "anchorSurface scale detailRow detailPart"):gmatch("%S+") do
    HANDLES[id] = true
    if not meta[id] then Fail("PreviewMeta has no handle %s", id) end
end
for id, spec in pairs(meta) do
    if not HANDLES[id] then Fail("PreviewMeta handle %s is no preview handle", id) end
    local function Check(key)
        if type(key) == "string" and not key:find("[<*]") and not owner[key] then Fail("PreviewMeta %s: unknown key %s", id, key) end
    end
    for _, field in ipairs({ "move", "resize" }) do
        for axis, key in pairs(spec[field] or {}) do
            if axis ~= "keys" then
                if type(key) == "table" then for _, k in ipairs(key) do Check(k) end else Check(key) end
            end
        end
    end
    Check(spec.lockWidth)
    for p in (spec.part or ""):gmatch("%S+") do if not p:find("[<*]") and not parts[p] then Fail("PreviewMeta %s: part %s", id, p) end end
end
assert(parts[1].key == spec.global and parts[1].listGroup == "global", "the global part is not first")
local RANK = { size = 1, look = 2, colors = 3, text = 4, shown = 5 }
for _, part in ipairs(parts) do
    if not listGroups[part.listGroup] then Fail("part %s: unknown list group %s", part.key, part.listGroup) end
    if part.row.parent and not parts[part.row.parent] then Fail("part %s: unknown parent", part.key) end
    for handle in (part.row.handles or ""):gmatch("%S+") do
        if not HANDLES[handle] then Fail("part %s: handle %s is no preview handle id", part.key, handle) end
    end
    local last = 0
    for _, group in ipairs(part.groups) do
        if not titles[group.id] then Fail("part %s: group %s has no title", part.key, group.id) end
        local rank = RANK[group.id] or 6
        if rank < last then Fail("part %s: group %s out of order", part.key, group.id) end
        last = rank
        for _, record in ipairs(group.records) do
            if record.geometry and record.basics then Fail("%s: geometry key with basics", record[1]) end
            if record.geometry and not ({ x = 1, y = 1, size = 1, width = 1, height = 1, layer = 1 })[record.geometry] then
                Fail("%s: geometry %s", record[1], record.geometry)
            end
            if record.hint and not spec.hints()[record.hint] then Fail("%s: hint %s unknown", record[1], record.hint) end
            if record.shared then
                for p in record.shared:gmatch("%S+") do if not parts[p] then Fail("%s: shared part %s unknown", record[1], p) end end
            end
        end
    end
end

-- per kind on this client: no empty part, global <= 25 rows / <= 4 groups, basics <= 8
local function OnClient(record) return record.client == nil or record.client == client end
local function KeysOf(part, kind)
    local keys = {}
    for _, group in ipairs(part.groups) do
        for _, record in ipairs(group.records) do
            if OnClient(record) then
                local scope = record[2]
                if type(scope) == "table" then
                    for m = 1, #scope, 2 do
                        if Has(scope[m + 1], B[kind]) then keys[#keys + 1] = { (record[1]:gsub("%*", scope[m], 1)), record, group } end
                    end
                elseif Has(scope, B[kind]) then
                    keys[#keys + 1] = { record[1], record, group }
                end
            end
        end
    end
    return keys
end
local function Count(part, kind)
    local rows, count, groups, basics = {}, 0, {}, {}
    for _, entry in ipairs(KeysOf(part, kind)) do
        local key, record, group = entry[1], entry[2], entry[3]
        groups[group.id] = true
        local row
        if not (record.noControl or record.hidden) then
            if record.geometry then row = "geometry:" .. group.id
            elseif record.editor and record.editor:find("^overlay:") then row = record.editor
            else row = record.control or key end
        end
        if row and not rows[row] then rows[row], count = true, count + 1 end
        if record.basics then basics[record.control or key] = true end
    end
    local ng, nb = 0, 0
    for _ in pairs(groups) do ng = ng + 1 end
    for _ in pairs(basics) do nb = nb + 1 end
    return count, ng, nb
end
local listed = {}
for _, kind in ipairs(KINDS) do
    local names = {}
    for _, part in ipairs(parts) do
        if Has(part.applies, B[kind]) and (part.row.client == nil or part.row.client == client) then
            local rows, ng, nb = Count(part, kind)
            if rows == 0 then Fail("%s/%s: part %s is empty", client, kind, part.key) end
            if nb > 8 then Fail("%s/%s: part %s has %d basics", client, kind, part.key, nb) end
            if part.key == spec.global then
                if rows > 25 then Fail("%s/%s: global part has %d rows", client, kind, rows) end
                if ng > 4 then Fail("%s/%s: global part has %d groups", client, kind, ng) end
                notes[#notes + 1] = string.format("%s global rows=%d groups=%d basics=%d", kind, rows, ng, nb)
            end
            names[#names + 1] = part.key
        end
    end
    listed[#listed + 1] = string.format("%s=%d", kind, #names)
end

-- ------------------------------------------------------------ legacy ids
local legacy = spec.legacy()
local OLD = { "suite_tooltips_tooltipAppearance_module", "suite_skin_tooltips", "suite_skin_tooltip_builder",
    "suite_skin_tooltip_layout", "suite_skin_tooltip_source_positions", "suite_tooltip_content_order",
    "suite_skin_unit_tooltips", "suite_tooltips_preview", "tooltips", "tooltip_builder", "tooltip_layout",
    "tooltip_source_positions", "unit_tooltips", "opt_misc:misc_tooltips",
    "suite_qualityOfLife_tooltipDetails_tooltip_details", "suite_qualityOfLife_tooltipIDs_tooltip_ids",
    "suite_qualityOfLife_tooltipVisibility_tooltip_visibility", "suite_qualityOfLife_itemCounts_item_counts",
    "suite_qualityOfLife_tooltipSpellCopy_copy_spell_id", "suite_qualityOfLife_tooltipMPlusScore_mplus_score",
    "suite_qualityOfLife_tooltipClassColors_class_colors",
    "suite_qualityOfLife_auctionPriceTooltip_auction_price_tooltip",
    "suite_qualityOfLife_gatheringTooltips_gathering_tooltips", "suite_qualityOfLife_category_tooltips",
    "suite_qualityOfLife_category_opt_misc" }
local prefix = spec.prefix
local function Resolve(id)
    local short = id:sub(1, #prefix) == prefix and id:sub(#prefix + 1) or id
    local home = legacy[short]
    if not home then return nil end
    local p, g = home:match("^(%S+) (%S+)$")
    return parts[p] and parts[p].groupById[g] and home
end
for _, id in ipairs(OLD) do if not Resolve(id) then Fail("old section %s does not resolve", id) end end
for id in pairs(legacy) do if not Resolve(id) then Fail("legacy %s -> %s does not resolve", id, legacy[id]) end end
-- every section a record names resolves as well
for key, own in pairs(owner) do
    local section = own.record[3]
    if section and not Resolve(section) then Fail("section %s of %s does not resolve", section, key) end
end

-- ------------------------------------------------------------ framework build (when given)
if frameworkFile then
    local registry = P.EditorRegistry.Get("tooltipAppearance")
    if #registry.Duplicates() > 0 then Fail("framework duplicates: %s", table.concat(registry.Duplicates(), " ")) end
    for key in pairs(owner) do
        local part = registry.PartOf(key)
        if not part or part.key ~= partOf[key].key then Fail("framework PartOf(%s) differs", key) end
    end
    for _, kind in ipairs(KINDS) do
        local global = registry.Part(spec.global)
        local rows = registry.Count(global, kind)
        if rows > 25 then Fail("framework Count(global, %s) = %d", kind, rows) end
    end
    for _, id in ipairs(OLD) do
        local part, group = registry.LegacySection(id)
        if not (part and group) then Fail("framework LegacySection(%s) does not land", id) end
    end
    for key in pairs(dropped) do if not registry.Dropped(key) then Fail("framework Dropped(%s) is nil", key) end end
    notes[#notes + 1] = "framework EditorRegistry build: ok"
end

local geometry = { x = 0, y = 0, size = 0, width = 0, height = 0 }
local geoKeys, numbers, overlays = 0, 0, {}
for key, own in pairs(owner) do
    local g = own.record.geometry
    if g then geometry[g], geoKeys = geometry[g] + 1, geoKeys + 1 end
    if own.record.number then numbers = numbers + 1 end
    if own.record.editor then overlays[own.record.editor] = true end
end
-- WoW Forever shares Retail's tooltip data and APIs and loads no Mythic+ (Gethe forever d3c9f5a2):
-- every other tooltip option is on both clients, and the catalog of each client agrees (above).
for _, key in ipairs({ "tooltipDetails:titles", "tooltipDetails:unitMount", "tooltipDetails:unitMountOwned",
    "tooltipDetails:ownedMount", "tooltipDetails:maxStack", "tooltipDetails:iconID", "tooltipDetails:borderColor",
    "tooltipDetails:hideHealth", "tooltipDetails:hideFaction", "tooltipDetails:hidePvP", "tooltipDetails:hideRealm",
    "tooltipDetails:hideGuild", "tooltipClassColors:enabled", "tooltipSpellCopy:enabled", "tooltipIDs:showAccountCurrency" }) do
    if not owner[key] or owner[key].record.client ~= nil then Fail("%s is not offered on both clients", key) end
end
for _, key in ipairs({ "tooltipDetails:mythicForces", "tooltipMPlusScore:enabled" }) do
    if not owner[key] or owner[key].record.client ~= "retail" then Fail("%s is not Retail-only", key) end
end
local owned = 0
for _ in pairs(owner) do owned = owned + 1 end
print(string.format("[%s] catalog rules %d (mapped %d, dropped %d) + card fields %d + host 4 = %d keys owned; parts %d",
    client, catalogRules, mapped, droppedCount, cardFields, owned, #parts))
print(string.format("[%s] geometry %d (x %d, y %d, size %d, width %d, height %d), number fields %d; parts per kind: %s",
    client, geoKeys, geometry.x, geometry.y, geometry.size, geometry.width, geometry.height, numbers, table.concat(listed, " ")))
for _, line in ipairs(notes) do print("[" .. client .. "] " .. line) end
if #failures > 0 then
    for _, f in ipairs(failures) do print("FAIL " .. f) end
    os.exit(1)
end
print("[" .. client .. "] OK")
