-- The Minimap editor registry (pattern v2) against the real catalog, one flavor per run:
-- every minimap rule (and the expansion shortcuts this page owns) in exactly one part and
-- group or dropped with a reason on that client, the global part first with at most 25
-- rows, at most 8 basics per part, geometry keys only with a preview handle that edits
-- them (MinimapPreviewMeta), presence keys, retired element keys and every old section id
-- landing; then the real Menu/EditorRegistry.lua answers the same.
-- usage: lua suite_minimap_registry_contract.lua <suite root> [Mainline|Forever]
-- (generated data: suite2/minimap/gen_registry.py; this file was its verify_registry.lua)
local root = arg[1]
local flavor = (arg[2] == "Forever" or arg[2] == "forever") and "forever" or "retail"
local framework = root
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
local catalog = ns.SuiteCatalog
assert((flavor == "forever") == (ns.Client.isForever == true), "flavor mismatch")

local errors = {}
local function Fail(text) errors[#errors + 1] = text end
local function Check(ok, text) if not ok then Fail(text) end end

-- The page files, loaded as the Options addon would (data first, then the registry).
local captured
local function Capture(id, spec) captured = { id = id, spec = spec } end
local P = { Suite = ns, EditorRegistry = { Register = Capture }, EditorShell = { Register = Capture },
    catalog = catalog }
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/MergedRows.lua"))("Options", P)
local folder = root .. "/MSUF_Suite_Options/Pages/Minimap/"
for _, name in ipairs({ "MinimapRegistryData.lua", "MinimapRegistry.lua", "MinimapPreviewMeta.lua" }) do
    assert(loadfile(folder .. name))("MSUF_Suite_Options", P)
end
assert(captured and captured.id == "minimap", "Register was not called with the catalog id")
local spec = captured.spec
local client = flavor == "forever" and "forever" or "retail"
Check(spec.page == "suite_minimap" and spec.prefix == "suite_minimap_" and spec.global == "minimap", "spec header")

------------------------------------------------------------------ rows
local BASE = { size = 1, look = 2, colors = 3, text = 4, shown = 5 }
local titles, listGroups = {}, {}
for i = 1, #spec.groupTitles, 2 do titles[spec.groupTitles[i]] = spec.groupTitles[i + 1] end
for _, group in ipairs(spec.listGroups) do listGroups[group.id] = group end
Check(listGroups.global and listGroups.global.title == nil, "global list group must have no title (N2)")
-- Owner 2026-12-11: Frame, Text and one Buttons group for Blizzard's and the Suite's buttons.
local groupNames = {}
for _, group in ipairs(spec.listGroups) do groupNames[#groupNames + 1] = group.id .. "=" .. tostring(group.title) end
Check(table.concat(groupNames, " ") == "global=nil map=Frame texts=Text buttons=Buttons",
    "list groups: " .. table.concat(groupNames, " "))
local parts, byKey, owner, listedCount = {}, {}, {}, {}
local part
for _, chunk in ipairs(spec.data) do
    for _, row in ipairs(chunk({ all = 1 }, 1)) do
        if type(row[2]) == "string" then
            part = { key = row[1], label = row[2], listGroup = row[3], row = row, groups = {}, groupById = {} }
            parts[#parts + 1], byKey[part.key] = part, part
            Check(listGroups[row[3]], part.key .. ": unknown list group " .. tostring(row[3]))
        else
            local last = part.groups[#part.groups]
            local group = last and last.id == row[1] and last
            if not group then
                group = { id = row[1], part = part, records = {} }
                Check(not part.groupById[row[1]], part.key .. ": group " .. row[1] .. " split")
                part.groups[#part.groups + 1], part.groupById[row[1]] = group, group
                Check(BASE[row[1]] or titles[row[1]], part.key .. ": group " .. row[1] .. " has no title")
            end
            for i = 2, #row do
                local record = row[i]
                record.group = group
                group.records[#group.records + 1] = record
                listedCount[record[1]] = (listedCount[record[1]] or 0) + 1
                owner[record[1]] = record
                Check(record[2] == 1, record[1] .. ": scope must be ALL")
            end
        end
    end
end
Check(parts[1] and parts[1].key == spec.global and parts[1].listGroup == "global", "global part must come first")
local buttons = {}
for _, p in ipairs(parts) do
    if p.listGroup == "buttons" and not p.row.checklist then buttons[#buttons + 1] = p.key end
end
Check(table.concat(buttons, " ") == "tracking calendar mail crafting difficulty queueStatus portals zoom dayNight externalEvent folio drawer specialization",
    "buttons order: " .. table.concat(buttons, " "))
for key, count in pairs(listedCount) do Check(count == 1, key .. " listed " .. count .. " times") end

------------------------------------------------------------------ dropped, hints, catalog keys
local dropped = {}
for _, entry in ipairs(spec.dropped()) do
    Check(type(entry[2]) == "string" and #entry[2] > 20 and not entry[2]:find("%.lua"), "drop " .. entry[1] .. " reason")
    for i = 3, #entry do
        for key in entry[i]:gmatch("%S+") do
            if not entry.client or entry.client == client then dropped[key] = entry end
            Check(catalog.minimap.rules[key], "dropped key " .. key .. " is no minimap rule")
        end
    end
end
local hints = spec.hints()
local function RuleOf(key)
    local module, rule = key:match("^(%w+):(%w+)$")
    if module then return catalog[module] and catalog[module].rules[rule], module end
    return catalog.minimap.rules[key], "minimap"
end
local function Here(record) return not record.client or record.client == client end

local mapped, otherClient, droppedHere = 0, 0, 0
local function Cover(module, prefix)
    for _, rule in ipairs(catalog[module].controls) do
        local key = prefix .. rule.key
        local record = owner[key]
        if record then
            if Here(record) then
                mapped = mapped + 1
                Check(not dropped[key], key .. " is mapped and dropped here")
            elseif dropped[key] then
                droppedHere = droppedHere + 1
            else
                otherClient = otherClient + 1
                Check(rule.hidden or module ~= "minimap", key .. " kept for " .. record.client .. " but shown here")
            end
        elseif dropped[key] then
            droppedHere = droppedHere + 1
        else
            Fail(key .. " is neither mapped nor dropped")
        end
    end
end
Cover("minimap", "")
Cover("mapLandingShortcuts", "mapLandingShortcuts:")
Check(catalog.dungeonPortals.rules.portalSet.default == 2, "current season must be the default for portal menus")
Check(owner["dungeonPortals:showMinimap"].presence and owner["dungeonPortals:portalSet"].editor == "qolRule",
    "the portal button must edit the existing portal module")
for key, record in pairs(owner) do
    Check(RuleOf(key) or not Here(record), key .. " is listed but no catalog rule here")
    if record.hint then Check(hints[record.hint], key .. ": unknown hint " .. record.hint) end
end

------------------------------------------------------------------ limits and flags
local GEOMETRY = { x = true, y = true, width = true, height = true, size = true, layer = true }
-- Count as the framework does (EditorRegistry Impl.Count): no row for a preview-edited setting
-- (owner 2026-12-01), one row per overlay or shared control, no noControl/previewOnly, no hidden
-- without editor, and no catalog color (MSUF's ::: in the inspector header is a color's one entry point).
local function RowId(record, key)
    if record.noControl or record.previewOnly then return nil end
    if (record.hidden == true or record.hidden == client) and not record.editor then return nil end
    local rule = not record.editor and catalog.minimap.rules[key]
    if rule and rule.color then return nil end
    if record.geometry then return nil end
    if record.editor and record.editor:find("^overlay:") then return record.editor end
    return record.control or key
end
local counts, geometryCount, basicsTotal = {}, {}, 0
for index, p in ipairs(parts) do
    Check(#p.groups > 0, p.key .. " has no groups")
    local rows, count, basics, order, presence, groupsHere = {}, 0, 0, 0, {}, 0
    for _, group in ipairs(p.groups) do
        Check(#group.records > 0, p.key .. "." .. group.id .. " is empty")
        local rank = BASE[group.id] or 9
        Check(rank >= order, p.key .. ": group " .. group.id .. " out of order")
        order = rank
        local any = false
        for _, record in ipairs(group.records) do
            local key = record[1]
            if Here(record) and not dropped[key] then
                any = true
                local rule = RuleOf(key)
                local switch = record.presence and not p.row.locked and not record.editor and not record.gate
                    and rule and (rule.choices and #rule.choices <= 2 or type(rule.default) == "boolean")
                local row = not switch and RowId(record, key)
                if row and not rows[row] then rows[row], count = true, count + 1 end
                if record.basics then basics = basics + 1 end
                if record.presence then presence[#presence + 1] = key end
            end
            if record.geometry then
                Check(GEOMETRY[record.geometry], key .. ": geometry " .. tostring(record.geometry))
                Check(not record.number and not record.hidden, key .. ": geometry with number/hidden")
                if Here(record) then geometryCount[record.geometry] = (geometryCount[record.geometry] or 0) + 1 end
            end
            if record.off ~= nil then Check(record.presence, key .. ": off without presence") end
            if record.editor then Check(record.editor:match("^[%w:]+$"), key .. ": editor id") end
        end
        if any then groupsHere = groupsHere + 1 end
    end
    for _, child in ipairs(parts) do
        if child.row.checklist == p.key and Here(child.row) then count = count + 1 end
    end
    -- A setting another part shares here (shared = "<part> ...") has its row here too (EditorRegistry Borrow).
    for _, other in ipairs(parts) do
        for _, group in ipairs(other ~= p and other.groups or {}) do
            for _, record in ipairs(group.records) do
                local key, shared = record[1], " " .. (type(record.shared) == "string" and record.shared or "") .. " "
                local row = shared:find(" " .. p.key .. " ", 1, true) and Here(record) and not dropped[key]
                    and not record.presence and RowId(record, key)
                if row and not rows[row] then rows[row], count = true, count + 1 end
            end
        end
    end
    counts[p.key] = count
    basicsTotal = basicsTotal + basics
    Check(basics <= 8, p.key .. " has " .. basics .. " basics")
    local want = p.row.presence
    if want then
        local found = false
        for _, key in ipairs(presence) do found = found or key == want end
        Check(found or (p.row.client and p.row.client ~= client), p.key .. ": presence " .. want .. " is no presence setting")
    end
    if index == 1 then
        Check(count <= 25, "global part has " .. count .. " rows")
        Check(groupsHere <= 4, "global part has " .. groupsHere .. " groups")
    end
    Check(p.row.parent == nil or byKey[p.row.parent], p.key .. ": parent " .. tostring(p.row.parent))
    Check(groupsHere > 0 or (p.row.client and p.row.client ~= client), p.key .. " is empty on " .. client)
end
for old, new in pairs(spec.retired) do Check(byKey[new] and not byKey[old], "retired " .. old .. " -> " .. new) end

------------------------------------------------------------------ legacy section ids
local legacy = spec.legacy()
local function Resolve(id)
    local partKey, groupId = id:match("^([^_]+)_([^_]+)$")
    if partKey and byKey[partKey] and byKey[partKey].groupById[groupId] then return true end
    local home = legacy[id]
    if not home then return false end
    local p, g = home:match("^(%S+) (%S+)$")
    return byKey[p] ~= nil and byKey[p].groupById[g] ~= nil
end
local oldIds = { "minimap_module", "style_presets", "navigation", "information", "info_colors", "preview",
    "suite_qualityOfLife_mapLandingShortcuts_expansion_shortcuts" }
for _, rule in ipairs(catalog.minimap.controls) do
    if rule.section then oldIds[#oldIds + 1] = rule.section end
    if rule.previewOnly then oldIds[#oldIds + 1] = "preview_offset_" .. rule.key end
end
local legacyChecked, checkedIds = 0, {}
for _, id in ipairs(oldIds) do
    if not checkedIds[id] then
        checkedIds[id] = true
        if not Resolve(id) then Fail("old section id " .. id .. " does not land") else legacyChecked = legacyChecked + 1 end
    end
end
for id, home in pairs(legacy) do Check(Resolve(id), "legacy " .. id .. " -> " .. home .. " has no part/group") end
for key, record in pairs(owner) do
    local section = record[3]
    if type(section) == "string" and not section:find(":", 1, true) then
        Check(Resolve(section), key .. ": section " .. section .. " does not land")
    end
end

------------------------------------------------------------------ preview handles and PreviewMeta
local function Read(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end
local preview = Read(folder .. "MinimapPreview.lua") .. Read(folder .. "MinimapPreviewPaint.lua")
local extras = Read(folder .. "MinimapPreviewExtras.lua")
local existing = { ornament = true }
-- MinimapPreviewExtras.lua: the rings, the weather icon, the day/night ring.
for key in (extras:match("local RINGS = {(.-)}%s") or ""):gmatch('{ "(%w+)", "') do existing[key] = true end
for key in extras:gmatch('ui%.Target%("(%w+)"') do existing[key] = true end
for key in extras:gmatch('SelectOnly%(ui, %w+, "(%w+)"') do existing[key] = true end
for key in extras:gmatch('ui%.BindHandle%(%w+, "(%w+)"') do existing[key] = true end
for key in preview:gmatch('Target%(ui, "(%w+)"') do existing[key] = true end
for key in preview:gmatch('BindHandle%(ui, map, "(%w+)"') do existing[key] = true end
for key in preview:gmatch('{ "(zoom%w+)", "Zoom') do existing[key] = true end
for key in preview:gmatch('\n%s+{ "(%w+)", "[^"]+", "[%w_]+", ') do existing[key] = true end
for key in preview:gmatch('ICONS%[#ICONS %+ 1%] = { "(%w+)"') do existing[key] = true end
for name in preview:gmatch('{ "(%w+)", "[^"]*", "%w+" }') do existing["info" .. name] = true end
local edges = preview:match('ORNAMENT_EDGES = {([^}]+)}')
for point in (edges or ""):gmatch('"(%u+)"') do if point ~= "TOP" then existing["ornament_" .. point:lower()] = true end end
local Meta = P.MinimapPreviewMeta
for id, handle in pairs(Meta.HANDLES) do
    Check(existing[id] or handle.new, "PreviewMeta handle " .. id .. " is neither in the preview nor new")
    Check(byKey[handle.part], "PreviewMeta handle " .. id .. ": unknown part " .. tostring(handle.part))
end
for _, p in ipairs(parts) do
    for id in (p.row.handles or ""):gmatch("%S+") do
        Check(Meta.HANDLES[id] and Meta.HANDLES[id].part == p.key, p.key .. ": handle " .. id .. " not in PreviewMeta")
        Check(existing[id] or (Meta.HANDLES[id] and Meta.HANDLES[id].new), p.key .. ": handle " .. id .. " is not a preview handle")
    end
end
-- Every geometry key has a handle that edits it, and PreviewMeta names no other key.
local edited = {}
for id, handle in pairs(Meta.HANDLES) do
    if not handle.pending then
        for _, key in ipairs(handle.move or {}) do edited[key] = edited[key] or {} edited[key][id] = "move" end
        for _, entry in ipairs(handle.resize or {}) do edited[entry[2]] = edited[entry[2]] or {} edited[entry[2]][id] = entry[1] end
        if handle.layer then edited[handle.layer[1]] = edited[handle.layer[1]] or {} edited[handle.layer[1]][id] = "layer" end
    end
end
for key, record in pairs(owner) do
    if record.geometry then
        Check(edited[key], key .. ": geometry key no preview handle edits")
        for id in pairs(edited[key] or {}) do
            local handle = Meta.HANDLES[id]
            Check(handle.part == record.group.part.key or handle.shared, key .. " edited by " .. id .. " of another part")
        end
    end
end
-- Every size PreviewMeta gives a grip (text widths, the mouseover size, glow and plate, the weather
-- icon included) is preview geometry: no number field or slider for it.
for key in pairs(edited) do
    Check(owner[key] and owner[key].geometry and not owner[key].number, "PreviewMeta edits " .. key .. ", no geometry key")
end

------------------------------------------------------------------ the real framework registry (optional)
local frameworkNote = "skipped"
if framework then
    local path = framework .. "/MSUF_Suite_Options/Menu/EditorRegistry.lua"
    local chunk = loadfile(path)
    if chunk then
        local P2 = { Suite = ns, catalog = catalog }
        assert(loadfile(root .. "/MSUF_Suite_Options/Pages/MergedRows.lua"))("Options", P2)
        chunk("MSUF_Suite_Options", P2)
        P2.EditorShell = { Register = function(id, spec) return P2.EditorRegistry.Register(id, spec) end }
        for _, name in ipairs({ "MinimapRegistryData.lua", "MinimapRegistry.lua" }) do
            assert(loadfile(folder .. name))("MSUF_Suite_Options", P2)
        end
        local R = assert(P2.EditorRegistry.Get("minimap"), "the real registry did not register minimap")
        Check(#R.Duplicates() == 0, "real registry: duplicates")
        Check(R.Parts()[1].key == "minimap" and R.Count("minimap") == counts.minimap, "real registry: global count "
            .. tostring(R.Count("minimap")) .. " vs " .. tostring(counts.minimap))
        for _, p in ipairs(R.Parts()) do
            Check(R.Count(p) == counts[p.key], "real registry: count of " .. p.key .. " " .. R.Count(p) .. " vs " .. counts[p.key])
        end
        local fps = R.LegacySection("suite_minimap_info_fps")
        Check(fps and fps.key == "fps", "real registry: info_fps does not land on FPS")
        local offset = R.LegacySection("suite_minimap_preview_offset_infoClockX")
        Check(offset and offset.key == "clock", "real registry: the clock's X target does not land")
        Check(R.PartOf("captured").key == "minimap", "real registry: captured")
        Check((R.Dropped("landingX") ~= nil) == (flavor == "forever"), "real registry: landing drop on the wrong client")
        Check(R.PreviewEdited(R.Setting("infoClockSize")), "real registry: text sizes are not preview-edited")
        -- The text widths, the mouseover size, the glow scale, the plate padding and the weather icon size
        -- have grips (owner review 2026-12-01): preview-edited, no number field.
        for _, key in ipairs({ "infoClockWidth", "infoWeatherWidth", "hoverWidth", "hoverHeight", "styleGlowScale",
            "styleBackdropPadding", "infoWeatherIconSize" }) do
            Check(R.PreviewEdited(R.Setting(key)) and not R.Setting(key).number, "real registry: " .. key .. " is not preview geometry")
        end
        Check(not R.PreviewEdited(R.Setting("borderSize")), "real registry: border thickness became geometry")
        Check(R.Part("ornament") and R.Part("ornament").key == "artwork", "real registry: retired element keys")
        -- Owner 2026-12-11: the outer frame is a group of the border, the shortcuts live on the expansion button.
        Check(R.Part("outerBorder") and R.Part("outerBorder").key == "border", "real registry: outer frame not on the border")
        Check(flavor == "forever" or R.Part("landingShortcuts") and R.Part("landingShortcuts").key == "folio",
            "real registry: shortcuts not on folio")
        frameworkNote = "ok (" .. path .. ")"
    else
        frameworkNote = "not found"
    end
end

------------------------------------------------------------------ report
local partCount, groupCount = #parts, 0
for _, p in ipairs(parts) do groupCount = groupCount + #p.groups end
local geometry = {}
for kind, n in pairs(geometryCount) do geometry[#geometry + 1] = kind .. " " .. n end
table.sort(geometry)
print(("%s: %d parts, %d groups; rules mapped here %d, kept for the other client %d, dropped here %d;"
    .. " global rows %d; basics %d; geometry %s; old section ids landing %d; framework %s")
    :format(flavor, partCount, groupCount, mapped, otherClient, droppedHere, counts.minimap, basicsTotal,
        table.concat(geometry, ", "), legacyChecked, frameworkNote))
if #errors > 0 then
    for _, text in ipairs(errors) do print("ERROR " .. text) end
    os.exit(1)
end
print("ok minimap registry " .. flavor)
