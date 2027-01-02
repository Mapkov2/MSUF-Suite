local _, P = ...
-- The homes of an editor page (spec.homes; the format: the scratch HOMES-SEAM.md). The parts list shows one row
-- per home (EditorHomesList.lua) and the settings column the whole home: its sections in the data's order, each
-- with the setting rows of one or more parts. rules[part key][section] lists the part's setting keys (the registry
-- data's keys, "*Suffix" templates included); "<home key>/<section>" puts them in another home. A setting without a
-- rule shows in a section named after its part at the end of its home, never hidden. On a homes page a section's colors
-- sit behind the ::: of its heading (a data.palette page's colors stay rows: there they
-- are the content) and the switch of a part that is not its home's own is a row. The inspected part stays the one in
-- focus (preview selection, samples, search); EditorAllSettings shows the home that holds it (Impl.Sections).
-- Built on the first open of a home on a scope and kept; nothing runs per frame or while the menu is closed.
-- P.EditorHomes.Of(mod) -> the module's homes (nil without spec.homes).
local M, T, Tr = P.M, P.T, P.Tr
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Homes = {}
P.EditorHomes = Homes
local Impl = {}
-- EditorAllSettings' heading styles: an open section or caption has a title that does not fold.
local TITLE, FOLD, NONE_STYLE = "title", "fold", "none"
local NONE = {}
local TILE_H, TILE_GAP, SWATCH_H = 44, 6, 10
local CELL_H, SWATCH_W = 30, 16
local Editors

------------------------------------------------------------------ index
local function Parse(home, data)
    local def = home.def
    for _, name in ipairs(def.sections or NONE) do
        local mark = name:sub(1, 1)
        local plain = mark ~= "+" and mark ~= "~"
        local title = plain and name or name:sub(2)
        local style = def.styles and def.styles[title]
        local section = { id = title, title = title, home = home, style = plain and FOLD or TITLE, caption = mark == "~" or nil,
            closed = plain and style ~= "open", switch = def.switches and def.switches[title],
            switchBlocker = def.switchBlockers and def.switchBlockers[title],
            tiles = style == "tiles" and (data.tiles or NONE)[def.key .. "/" .. title] or nil, swatches = style == "tiles" or nil }
        home.sections[#home.sections + 1], home.byName[title] = section, section
    end
end

local function NewHome(def)
    local home = { key = def.key, label = def.label, sub = def.sub, switch = def.switch, value = def.value, parts = def.parts or {},
        sharedScope = def.sharedScope,
        tab = def.tab, picker = def.picker == true or nil, def = def, sections = {}, byName = {}, plans = {}, hasRows = {}, guests = {} }
    home.panel = { key = "home:" .. def.key, home = home, label = def.label, row = NONE }
    return home
end

-- rules[part][key] = { home key or nil (its own), section name }.
local function Rules(index, data)
    for partKey, map in pairs(data.rules or NONE) do
        local rules = {}
        for name, keys in pairs(map) do
            local homeKey, section = name:match("^([^/]+)/(.+)$")
            local place = { homeKey, section or name }
            for key in keys:gmatch("%S+") do rules[key] = place end
            local guest = homeKey and index.byKey[homeKey]
            if guest and not guest.guestSet then guest.guestSet = {} end
            if guest and not guest.guestSet[partKey] then
                guest.guestSet[partKey] = true
                guest.guests[#guest.guests + 1] = partKey
            end
        end
        index.rules[partKey] = rules
    end
end

local function Index(mod)
    local index = mod.homesIndex
    if index then return index end
    local data = mod.spec.homes()
    index = { list = {}, byKey = {}, ofPart = {}, rules = {}, data = data }
    for _, def in ipairs(data.homes or NONE) do
        local home = NewHome(def)
        Parse(home, data)
        index.list[#index.list + 1], index.byKey[home.key] = home, home
        for _, key in ipairs(home.parts) do index.ofPart[key] = index.ofPart[key] or home end
    end
    Rules(index, data)
    -- Settings a tile writes (template keys): a part switch among them is carried by its tile, not a switch row.
    index.tileKeys = {}
    for _, tiles in pairs(data.tiles or NONE) do
        for _, tile in ipairs(tiles) do
            for template in pairs(tile.set) do index.tileKeys[template] = true end
        end
    end
    mod.homesIndex = index
    return index
end
function Impl.Index(mod) return Index(mod) end
function Impl.Data(mod) return Index(mod).data end

-- The home that holds a part (a checklist item: its parent's); a part no home names gets one of its own at the end.
function Impl.HomeOf(mod, part, scope)
    part = mod.registry.Part(part)
    if not part then return nil end
    local index = Index(mod)
    local home = index.ofPart[part.key] or part.checklistParent and index.ofPart[part.checklistParent.key]
    if home and home.def.resolve then
        local key = home.def.resolve(part.key, scope or P.EditorRegistry.Scope(mod))
        if key then return index.byKey[key] end
    end
    if home then return home end
    home = NewHome({ key = part.key, label = part.label, switch = part.key, parts = { part.key } })
    index.ofPart[part.key], index.byKey[home.key] = home, home
    index.list[#index.list + 1] = home
    return home
end

-- Every home in list order (each registry part placed first).
function Impl.List(mod)
    for _, part in ipairs(mod.registry.Parts()) do Impl.HomeOf(mod, part) end
    return Index(mod).list
end

-- The parts of a home on a scope: its own, then those with rules into it (a picker home's column: the focused part,
-- then those). Kept per home and scope (the list repaints ask often); callers never change the list.
local function PartsOn(mod, home, scope, focus)
    local picked = home.picker and focus
    local cache = home.partsOn
    local def = home.def
    local cacheKey = not picked and (tostring(scope) .. (def.signature and def.signature(scope) or ""))
    if not picked and cache and cache[cacheKey] then return cache[cacheKey] end
    local registry, parts, seen = mod.registry, {}, {}
    local shared = picked and home.def.sharedPart and registry.Part(home.def.sharedPart)
    if shared then parts[1], seen[shared] = shared, true end
    if picked and not seen[focus] then parts[#parts + 1], seen[focus] = focus, true end
    -- A picker can assign a part to a different home on each scope and show supporting controls with a tab.
    local own = def.partsFor and def.partsFor(home, focus) or not picked and home.parts
    for pass = own and 1 or 2, 2 do
        for _, key in ipairs(pass == 1 and own or home.guests) do
            local part = registry.Part(key)
            if part and not seen[part] and registry.HasScope(part.applies, scope)
                and (pass == 2 or not def.partsFor or Impl.HomeOf(mod, part, scope) == home) then
                seen[part], parts[#parts + 1] = true, part
            end
        end
    end
    if not picked then
        home.partsOn = cache or {}
        home.partsOn[cacheKey] = parts
    end
    return parts
end
function Impl.PartsOn(mod, home, scope) return PartsOn(mod, home, scope) end

------------------------------------------------------------------ sections
local function Fallback(home, part)
    local id = "part:" .. part.key
    local section = home.byName[id]
    if section then return section end
    section = { id = id, title = part.label, home = home, style = FOLD, closed = true, fallback = true }
    home.sections[#home.sections + 1], home.byName[id] = section, section
    return section
end

-- The section a setting key of a part lands in: its rule's (in this home or another), else the part's own at the
-- end of the part's home. Returns the section and its home.
function Impl.Place(mod, part, key, scope)
    local registry = mod.registry
    local owner = registry.PartOf(key) or part
    local rules = Index(mod).rules[owner.key]
    local record = registry.Setting(key)
    local place = rules and (record and rules[record[1]] or rules[key])
    local home = place and place[1] and Index(mod).byKey[place[1]] or Impl.HomeOf(mod, owner.checklistParent and part or owner, scope)
    local section = place and home.byName[place[2]]
    if section then return section, home end
    home = Impl.HomeOf(mod, part, scope)
    return Fallback(home, part), home
end

local function Client() return P.Suite.Client.isForever and "forever" or "retail" end

-- A color the registry gives no row (a catalog color or a host color: flag color): its section's ::: (Group) holds it.
local function ColorRow(mod, key, record, variant)
    if record.previewOnly or record.noControl or mod.registry.PreviewEdited(record) then return false end
    local hidden = record.hidden
    if hidden == true or type(hidden) == "string" and hidden:lower() == Client() then return false end
    if record.font == "suite" and variant ~= true or record.font == "shared" and variant == true then return false end
    if record.color then return true end
    local rule = not record.editor and mod.rows.Rule(key)
    return rule and rule.color and not rule.hidden or false
end

-- A picker carries its main switches. Auxiliary parts keep a switch in their own section.
local function SwitchSpec(mod, home, part, scope)
    if (home.picker and not (home.def.auxiliary and home.def.auxiliary[part.key])) or home.switch == part.key or part.locked or part.checklistParent then return nil end
    local keys = mod.registry.PresenceFor(part, scope)
    local record = keys[1] and mod.registry.Setting(keys[1])
    if not (record and mod.registry.SwitchOnly(record, keys[1])) or mod.registry.Dropped(keys[1]) then return nil end
    -- shortcut: a tile that names the switch carries it on every scope, even where that tile is left out (a scope
    -- without one of its other settings); no page has such a tile yet.
    local tileKeys = Index(mod).tileKeys
    if tileKeys[record[1]] or tileKeys[keys[1]] then return nil end
    return { id = "switch:" .. part.key, keys = keys, record = record, editor = "homeSwitch", presencePart = part }
end

-- One group's planned rows (rows.Plan) and its colors, every spec marked with its part and group.
local function GroupPlan(mod, part, group, scope, variant)
    local registry, ofPart = mod.registry, Index(mod).ofPart
    local plan, colors = {}, nil
    local rows, rowless = mod.rows.Plan(part, group, scope, variant)
    for _, spec in ipairs(rows) do
        -- A checklist item whose switch a list row or a picker tile carries (its own home's) has no checkbox here.
        local own = spec.checklist and ofPart[spec.checklist.key]
        if not (own and (own.picker or own.switch == spec.checklist.key)) then plan[#plan + 1] = spec end
    end
    for _, key in ipairs(rowless or registry.RowKeys(part, group, scope)) do
        local record = registry.Setting(key)
        if (rowless or record and not registry.Dropped(key) and not registry.RowId(record, key, variant))
            and ColorRow(mod, key, record, variant) then
            local id = "color:" .. (record.control or key)
            colors = colors or {}
            local spec = colors[id]
            if spec then
                spec.keys[#spec.keys + 1] = key
            else
                spec = { id = id, keys = { key }, record = record, editor = "homeColor", group = group.id }
                colors[id], plan[#plan + 1] = spec, spec
            end
        end
    end
    for _, spec in ipairs(plan) do spec.part, spec.registryGroup = part, group end
    return plan
end

local function Add(sorted, section, spec)
    local list = sorted[section]
    if not list then list = {} sorted[section] = list end
    list[#list + 1] = spec
end

-- The rows of the home's parts on a scope by section: { [section] = { spec, ... } }. A setting another part shows too
-- (registry shared) stays with its own part; a note (the hint of a setting the preview edits) follows the row before
-- it in its group, else the next one. any: only whether a section gets a row (true at the first one).
local function Sort(mod, home, parts, scope, variant, any)
    local registry, sorted = mod.registry, not any and {}
    for _, part in ipairs(parts) do
        local switch = SwitchSpec(mod, home, part, scope)
        if switch then
            switch.part = part
            local section, into = Impl.Place(mod, part, switch.keys[1], scope)
            if into == home then
                if any and not section.caption then return true end
                if not any then Add(sorted, section, switch) end
            end
        end
        for _, group in ipairs(registry.ShownGroupsFor(part, scope)) do
            local last, waiting = nil, not any and {}
            for _, spec in ipairs(GroupPlan(mod, part, group, scope, variant)) do
                if registry.HomeOf(spec.keys[1]) == part then
                    if spec.note then
                        if not any then
                            if last then Add(sorted, last, spec) else waiting[#waiting + 1] = spec end
                        end
                    else
                        local section, into = Impl.Place(mod, part, spec.keys[1], scope)
                        last = into == home and section or nil
                        if any then
                            if last and not last.caption then return true end
                        elseif last then
                            for i = 1, #waiting do Add(sorted, last, waiting[i]) end
                            Add(sorted, last, spec)
                            if #waiting > 0 then waiting = {} end
                        end
                    end
                end
            end
        end
    end
    return not any and sorted
end

-- A stored key of a template on a scope among the home's parts (tiles and section switches name templates).
local function KeyOn(mod, parts, template, scope)
    local registry = mod.registry
    for _, part in ipairs(parts) do
        for _, group in ipairs(registry.GroupsFor(part, scope)) do
            for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
                if key == template or registry.Setting(key)[1] == template then return key end
            end
        end
    end
end

function Impl.KeyOn(mod, home, template, scope) return KeyOn(mod, PartsOn(mod, home, scope), template, scope) end

-- A tiles section: its tiles (each tile's values on the scope; a tile whose settings the scope lacks is left out),
-- the rows of the tiles' settings folded into the tiles row, colors stay with the section picker.
local function Tiled(mod, section, plan, parts, scope)
    if not section.swatches then return plan end
    local tiles, keys, values, taken = {}, {}, {}, {}
    for _, tile in ipairs(section.tiles or NONE) do
        local set, whole = {}, true
        for template, value in pairs(tile.set) do
            local key = KeyOn(mod, parts, template, scope)
            if key then set[key] = value else whole = false end
        end
        if whole then
            tiles[#tiles + 1], values[#values + 1] = tile, set
            for key in pairs(set) do if not taken[key] then taken[key], keys[#keys + 1] = true, key end end
        end
    end
    local out = {}
    if #tiles > 0 then out[1] = { id = "tiles:" .. section.id, keys = keys, editor = "homeTiles",
        heading = section.title, tiles = tiles, values = values, record = NONE } end
    for _, spec in ipairs(plan) do
        -- A preset can set a color, but search and reset belong to the color control.
        if spec.editor == "homeColor" then
            for _, key in ipairs(spec.keys) do taken[key] = nil end
        end
        local folded = taken[spec.keys[1]]
        if not folded then
            out[#out + 1] = spec
        end
    end
    if out[1] and out[1].editor == "homeTiles" then out[1].part, out[1].registryGroup = plan[1].part, plan[1].registryGroup end
    for i = #keys, 1, -1 do
        if not taken[keys[i]] then table.remove(keys, i) end
    end
    return out
end

-- A hint or requirement several rows of a section share shows once, under the first (rows of several parts and
-- groups meet in one section), as rows.Plan does inside one group.
local function Said(mod, spec)
    local record = spec.record
    if not record or record == NONE then return nil end
    if record.hint then
        local text, kind = mod.registry.Hint(record.hint)
        return kind ~= "tag" and text or nil
    end
    return not spec.note and record.requires or nil
end

local function OnceSaid(mod, plan)
    local said, out = {}, {}
    for _, spec in ipairs(plan) do
        local text = Said(mod, spec)
        if not (text and said[text]) then
            out[#out + 1] = spec
        elseif not spec.note then
            local copy = {}
            for field, value in pairs(spec) do copy[field] = value end
            copy.sameNote, out[#out + 1] = true, copy
        end
        if text then said[text] = true end
    end
    return out
end

-- A shortcut mirrors only the value of the first ordinary row, while its full control is folded away.
-- Never use the translated value: a choice like Blizzard / On / Off must keep all three options.
function Homes.HeadingValue(mod, group, scope)
    local key = group.registry.switchKey
    if not key and group.style == FOLD and not group.open then
        local spec = group.plan and group.plan[1]
        local first = spec and not spec.note and not spec.editor and spec.keys[1]
        if first and not first:find(".", 1, true) and not (mod.adapter.RowShown and mod.adapter.RowShown(spec, scope) == false) then
            key = first
        end
    end
    local rule = key and mod.rows.Rule(key)
    local choices = rule and rule.choices
    local binary = choices and #choices == 2 and choices[1] == "Off" and choices[2] == "On"
    return key, rule, binary or rule and type(rule.default) == "boolean" and not choices
end

-- A setting that is no part's switch: its real row, so the page's own read, write and gate of it hold in the heading too.
function Homes.HeadingRow(mod, header)
    local key = header.homeKey
    if header.homeRowKey ~= key then
        local keyFn, proxy = mod.adapter.KeyFn, mod.rows.Proxy(mod.rows.Rule(key))
        local row = P.RuleRow(mod.page, mod.id, proxy, keyFn)
        if proxy.choices then
            -- Catalog Off/On choices store indices, including boolean rules exposed as a dropdown.
            local get, set = row.get, row.set
            row.get = function() return get() == 2 end
            row.set = function(on) set(on and 2 or 1) end
        end
        row.isEnabled = function() return P.RuleEnabled(mod.id, proxy, keyFn) == true end
        header.homeRow, header.homeRowKey = row, key
    end
    return header.homeRow
end

-- A section's group: its rows' plan, its colors behind the heading's ::: (dotColors = { specs, keys }: one picker,
-- EditorHomesList.PaintColors; a page whose colors are its content, data.palette, keeps them as rows) and all its
-- keys (the inspector's Reset reads them). headed: the heading carries a part's switch (the section shows without rows).
local function Group(section, plan, switchKey, palette)
    local keys, rows, colors, headed = {}, {}, nil, nil
    for _, spec in ipairs(plan) do
        if spec.editor == "homeColor" and not palette then
            colors = colors or { specs = {}, keys = {} }
            colors.specs[#colors.specs + 1] = spec
            for _, key in ipairs(spec.keys) do colors.keys[#colors.keys + 1] = key end
        elseif spec.editor == "homeSwitch" and spec.keys[1] == switchKey then
            -- A part's switch that the heading carries shows once, in the heading (owner 2026-12-19).
            headed = true
        else
            rows[#rows + 1] = spec
        end
        for _, key in ipairs(spec.note and NONE or spec.keys) do keys[#keys + 1] = key end
    end
    return { id = section.id, title = section.title, style = section.style, closed = section.closed, section = section,
        caption = section.caption, plan = rows, dotColors = colors, switchKey = switchKey, headed = headed, keys = keys }
end

local function PlanKey(home, scope, variant, focus)
    local signature = home.def.signature and home.def.signature(scope) or ""
    return tostring(scope) .. (variant and ":suite" or "") .. (home.picker and ":" .. tostring(focus and focus.key) or "") .. signature, signature
end

-- Whether Sections has a group with content besides the picker, kept like its plans: every row ends in a shown group
-- (Tiled and Group only fold it), so the first one answers. def.arrange may fill an empty home, never empty one.
function Impl.HasRows(mod, home, parts, scope, variant)
    local key = PlanKey(home, scope, variant)
    local has = home.hasRows[key]
    if has ~= nil then return has end
    has = Sort(mod, home, parts, scope, variant, true)
    if not has and home.def.arrange then
        for _, group in ipairs(Impl.Sections(mod, home.panel, scope, variant)) do
            has = has or group.id ~= "picker" and (#group.plan > 0 or group.dotColors ~= nil or group.headed == true)
        end
    end
    home.hasRows[key] = has
    return has
end

-- The groups the settings column shows for a home on a scope (EditorAllSettings takes them as a part's groups):
-- a picker home's tiles first, then every section with rows, a caption only above a shown section.
function Impl.Sections(mod, panelPart, scope, variant, focus)
    local home = panelPart.home
    local planKey, signature = PlanKey(home, scope, variant, focus)
    local list = home.plans[planKey]
    if list then return list end
    Editors(mod)
    local parts = PartsOn(mod, home, scope, focus)
    local sorted = Sort(mod, home, parts, scope, variant)
    list = {}
    if home.picker then
        -- The row's id names the scope: its tiles and switches are that scope's parts (a row is cached by id).
        list[1] = { id = "picker", title = "", style = NONE_STYLE, keys = NONE, plan = { { id = "picker:" .. home.key .. ":" .. tostring(scope) .. signature,
            keys = {}, editor = "homePicker", home = home, record = NONE, part = focus, registryGroup = { id = "picker" } } } }
    end
    local caption, palette = nil, Index(mod).data.palette
    for _, section in ipairs(home.sections) do
        local plan = sorted[section]
        if section.caption then
            caption = section
        elseif plan then
            if caption then list[#list + 1], caption = Group(caption, {}), nil end
            local switchKey = section.switch and KeyOn(mod, parts, section.switch, scope)
            local group = Group(section, OnceSaid(mod, Tiled(mod, section, plan, parts, scope)), switchKey, palette)
            list[#list + 1] = group
            -- A color-only section can use the inspector header. Keep the section for search and reset.
            if section.id == home.def.headerColors and group.dotColors and #group.plan == 0 then list.headerColors = group end
        end
    end
    if home.def.arrange then home.def.arrange(list, scope, mod, focus, home) end
    home.plans[planKey] = list
    return list
end

-- The section group of a home on a scope that holds `key` (nil: none there): its own row's (or its :::) before a tiles
-- row that also writes it (a tile writes a combination) or a hint's note. The second result marks a tile-only target.
function Impl.GroupOf(mod, panelPart, key, scope, variant, focus)
    local tiled, note, headed
    for _, group in ipairs(Impl.Sections(mod, panelPart, scope, variant, focus)) do
        for _, candidate in ipairs(group.dotColors and group.dotColors.keys or NONE) do
            if candidate == key then return group end
        end
        for _, spec in ipairs(group.plan) do
            for _, candidate in ipairs(spec.keys) do
                if candidate == key then
                    if spec.editor == "homeTiles" then tiled = tiled or group
                    elseif spec.note then note = note or group
                    else return group end
                end
            end
        end
        -- A part's switch its heading carries has no row there (Group): the heading holds it.
        if group.headed and group.switchKey == key then headed = headed or group end
    end
    return tiled or note or headed, tiled ~= nil
end

-- The section group that holds a legacy group of a part (its first setting's), for RevealGroup.
function Impl.GroupOfGroup(mod, panelPart, part, groupId, scope, variant, focus)
    local group = part and part.groupById[groupId]
    for _, key in ipairs(group and mod.registry.SettingsFor(part, group, scope) or NONE) do
        local found = Impl.GroupOf(mod, panelPart, key, scope, variant, focus)
        if found then return found end
    end
end

-- Only grids that supply their own layout and rows with known local geometry can reflow.
function Homes.CanResizeRow(row)
    if row.resizeCell then return #row.widgets == 1 or row.resizeActions ~= nil end
    return row.spec.note or row.overlayButton or row.inputBottom or row.box and not row.spec.editor
end

local function ResizeLine(frame, line, width, y)
    line:SetPoint("TOPLEFT", frame, "TOPLEFT", T.indent, y)
    line:SetWidth(width)
    return y - math.ceil(line:GetStringHeight() or 12)
end

function Homes.ResizeRow(row, width)
    local frame, y = row.frame, 0
    local room = width - P.EditorSettingRows.RESET_SLOT - T.indent
    frame:SetWidth(width)
    if row.resizeCell or row.inputBottom then
        local widget = row.widgets[1]
        if row.wrappedTitle then
            -- Release the previous wrap before the host measures the next width.
            row.wrappedTitle:SetHeight(0)
            row.wrappedTitle = nil
        end
        if row.inputBottom then
            local place = P.W.PlaceSettingsField or P.W.MoveWidget
            place(widget, frame, T.indent, 0, room)
            y = row.inputBottom
        else
            y = row.resizeCell(widget, frame, T.indent, 0, room, row.baseHeight)
        end
        y = P.EditorSettingRows.FitFieldCaption(row, y)
        if row.resizeActions then y = row.resizeActions(row, room, y) end
    elseif row.box then
        row.label:SetWidth(math.max(60, room - 120))
        y = -math.max(T.controlHeights.inputCompact + T.spacing.md - T.spacing.xs, math.ceil(row.label:GetStringHeight() or 12) + 10)
    elseif row.overlayButton then
        row.overlayButton:SetWidth(room)
        y = -P.EditorSettingRows.BUTTON_LINE
    end
    local shortcut = frame.previewLink
    if shortcut then
        shortcut:SetWidth(room)
        shortcut:SetPoint("TOPLEFT", frame, "TOPLEFT", T.indent, y - 4)
        y = y - shortcut:GetHeight() - 8
    end
    local bareHeight = math.max(24, math.ceil(-y) + T.spacing.xs)
    if row.costTag then
        row.costTag:SetPoint("TOPLEFT", frame, "TOPLEFT", T.indent + 6, y - 2)
        y = y - math.ceil(row.costTag:GetStringHeight() or 12) - 6
    end
    if row.hint then y = ResizeLine(frame, row.hint, room, y) end
    if row.hintLink then
        local link = row.hintLink
        link.text:SetWidth(room)
        link:SetPoint("TOPLEFT", frame, "TOPLEFT", T.indent, y)
        link:SetSize(room, math.ceil(link.text:GetStringHeight() or 12))
        y = y - link:GetHeight()
    end
    if row.applies then y = ResizeLine(frame, row.applies, room, y) end
    if row.hint or row.applies then y = y - T.spacing.xs end
    row.height, row.placedLinkHeight = math.max(24, math.ceil(-y) + T.spacing.xs), nil
    if row.tag then row.fullHeight, row.bareHeight = row.height, bareHeight end
    frame:SetHeight(row.height)
end

------------------------------------------------------------------ editors
-- Color cells: the swatch, its name after it on one line, in the tiles' grid. The host's color row puts the name in
-- a 100 px box left of the swatch, which wraps long names and runs past the column at three a line.
local function ColorCells(row, widgets, width, columns)
    local cell = math.floor((width - TILE_GAP * (columns - 1)) / columns)
    local edge = T.colors.borderSoft or T.colors.muted
    for index, widget in ipairs(widgets) do
        local column, line = (index - 1) % columns, math.floor((index - 1) / columns)
        local x, y = 16 + column * (cell + TILE_GAP), -line * (CELL_H + TILE_GAP)
        local fill = PixelLayoutRegion(row.frame:CreateTexture(nil, "BACKGROUND"))
        fill:SetPoint("TOPLEFT", row.frame, "TOPLEFT", x, y)
        fill:SetSize(cell, CELL_H)
        fill:SetColorTexture(edge[1], edge[2], edge[3], 0.18)
        widget:ClearAllPoints()
        widget:SetSize(SWATCH_W, SWATCH_W)
        widget:SetPoint("TOPLEFT", row.frame, "TOPLEFT", x + 8, y - (CELL_H - SWATCH_W) / 2)
        local title = widget._msuf2Title
        if title then
            title:ClearAllPoints()
            title:SetPoint("LEFT", widget, "RIGHT", 8, 0)
            title:SetWidth(cell - SWATCH_W - 24)
            title:SetJustifyH("LEFT")
            title:SetWordWrap(false)
        end
    end
    return -(math.ceil(#widgets / columns) * (CELL_H + TILE_GAP))
end

local function RuleColors(mod, env, row, keys, columns)
    local proxies = {}
    for _, key in ipairs(keys) do
        local proxy = mod.rows.Proxy(mod.rows.Rule(key))
        proxy.inlineColorPage = mod.page
        proxies[#proxies + 1] = proxy
    end
    local _, entries = P.RuleGrid(env.ctx, row.frame, mod.page, mod.id, proxies, 0, env.controlWidth, mod.adapter.KeyFn,
        env.sectionId, columns)
    local swatches = {}
    for _, entry in ipairs(entries or NONE) do
        if entry.widget then
            swatches[#swatches + 1], row.widgets[#row.widgets + 1] = entry.widget, entry.widget
        end
    end
    return ColorCells(row, swatches, env.controlWidth, columns)
end

-- A host color (registry flag color): its picker target comes from adapter.HostColor(key, record) on every use.
local function HostColor(mod, env, row, spec)
    local key, record = spec.keys[1], spec.record
    local function Target()
        local hook = mod.adapter.HostColor
        return hook and hook(key, record) or nil
    end
    local first = Target()
    local data = { kind = "color", id = "home." .. key, label = Tr(first and first.label or record.label or "Color"),
        get = function()
            local target = Target()
            if target then return target.get() end
            return 1, 1, 1
        end,
        -- A target with opacity (P.SkinColorTarget) takes the alpha too.
        set = function(...)
            local target = Target()
            if target then return target.set(...) end
        end,
        hasOpacity = first and first.hasOpacity or nil,
        getOpacity = function()
            local target = Target()
            return target and target.getOpacity and target.getOpacity()
        end }
    local bottom = mod.rows.PlainRows(env, row, { data }, spec.keys)
    -- The inline RGB picker alone cannot restore the look when a color edit is cancelled.
    if first and first.captureState and first.restoreState then
        row.widgets[1]:SetScript("OnClick", function(self)
            if P.Combat() or not self:IsEnabled() then return end
            local target = Target()
            local open = target and target.openPicker or P.W.OpenContextColors
            if target then open(self, { title = data.label, maxTargets = 1 }, { target }) end
        end)
    end
    return bottom
end

local function SwitchRow(mod, env, row, spec)
    local part, scope = spec.presencePart, env.scope
    local data = { kind = "toggle", id = "home.switch." .. part.key, label = Tr(mod.registry.Label(part, scope) or part.label),
        get = function() return select(2, mod.rows.Presence(part, scope)) == true end,
        set = function(on) return mod.rows.SetPresence(part, scope, on == true) end }
    return mod.rows.PlainRows(env, row, { data }, spec.keys)
end

local function Matches(mod, values)
    for key, value in pairs(values) do
        if P.Get(mod.id, key) ~= value then return false end
    end
    return true
end

local function PaintTile(tile, on)
    local accent = T.colors.accent or T.colors.text
    tile.fill:SetColorTexture(accent[1], accent[2], accent[3], on and 0.22 or 0)
end

-- One picture tile: its swatches over its name; selected while every value it writes is set.
local function Tile(mod, parent, def, values, width, section)
    local button = T.Button(parent, def.label, width, def.height or def.paint and 68 or TILE_H)
    button.fill = button:CreateTexture(nil, "BACKGROUND", nil, 2)
    button.fill:SetAllPoints(button)
    local colors = def.colors or NONE
    local strip = (width - 16) / math.max(1, #colors)
    for index, color in ipairs(colors) do
        local swatch = PixelLayoutRegion(button:CreateTexture(nil, "ARTWORK"))
        swatch:SetSize(strip, SWATCH_H)
        swatch:SetPoint("TOPLEFT", button, "TOPLEFT", 8 + (index - 1) * strip, -6)
        swatch:SetColorTexture(color[1], color[2], color[3], 1)
    end
    local label = P.HM.GetControlLabel(button)
    if def.paint then def.paint(button, width, values, def) end
    if label and (#colors > 0 or def.paint) then
        label:ClearAllPoints()
        label:SetPoint("BOTTOM", button, "BOTTOM", 0, 6)
    end
    if def.blocked then
        button.blocked = def.blocked
        P.W.SetControlDisabledReason(button, def.blocked)
        button:HookScript("OnHide", P.Suite.Safety.HideOwnedTooltip)
    end
    button:SetScript("OnClick", function()
        if P.Combat() or def.blocked and def.blocked() or Matches(mod, values) then return end
        local label = Tr(def.label)
        if def.scope then
            label = Tr(def.scope) .. ": " .. label
        elseif mod.adapter.tabLabel then
            label = Tr(mod.adapter.tabLabel) .. ", " .. Tr(section) .. ": " .. label
        end
        P.SetMany(mod.id, values, P.TranslatedStepLabel(label))
    end)
    button.values = values
    return button
end

-- The tiles of a tiles section, up to three a line; a click writes the tile's settings in one step.
local function TilesRow(mod, env, row, spec)
    local count = #spec.tiles
    local columns = spec.columns or math.min(3, count)
    local height = spec.tiles[1].height or spec.tiles[1].paint and 68 or TILE_H
    local width = math.floor((env.controlWidth - TILE_GAP * (columns - 1)) / columns)
    local tiles = {}
    for index, def in ipairs(spec.tiles) do
        local tile = Tile(mod, row.frame, def, spec.values[index], width, mod.adapter.tileHeading or spec.heading)
        local column, line = (index - 1) % columns, math.floor((index - 1) / columns)
        tile:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16 + column * (width + TILE_GAP), -line * (height + TILE_GAP))
        tiles[index], row.widgets[#row.widgets + 1] = tile, tile
    end
    local function Paint()
        for _, tile in ipairs(tiles) do
            local reason = tile.blocked and tile.blocked()
            if tile.blocked then P.W.SetControlEnabled(tile, not reason) end
            PaintTile(tile, not reason and Matches(mod, tile.values))
        end
    end
    Paint()
    M.TrackRefresh(env.ctx, Paint)
    return -(math.ceil(count / columns) * (height + TILE_GAP))
end

function Editors(mod)
    local editors = mod.rows.EDITORS
    if editors.homeColor then return end
    editors.homeColor = function(env, row, spec)
        if spec.record.color then return HostColor(mod, env, row, spec) end
        return RuleColors(mod, env, row, spec.keys, 1)
    end
    editors.homeSwitch = function(env, row, spec) return SwitchRow(mod, env, row, spec) end
    editors.homeTiles = function(env, row, spec) return TilesRow(mod, env, row, spec) end
    -- adapter.PickerRow(mod, env, row, spec): a page's own picker tiles (Buff Reminders) instead of the part tiles.
    editors.homePicker = function(env, row, spec)
        local own = mod.adapter.PickerRow
        if own then return own(mod, env, row, spec) end
        return P.EditorHomesList.PickerRow(mod, env, row, spec)
    end
end

------------------------------------------------------------------ module
-- The home the column shows for the part in focus: the one a reveal opened for a setting placed in another home
-- (EditorAllSettings sets ui.homeShown while the part stays in focus), else the part's own.
function Impl.Shown(mod, ui, part)
    if ui and ui.homeShown and ui.homeShownFor == part then return ui.homeShown end
    return Impl.HomeOf(mod, part)
end

-- The name of the home the column shows, for the inspector's title and its Reset question.
function Impl.Label(mod, part, ui)
    local home = Impl.Shown(mod, ui, part)
    return home and Tr(home.def.titles and home.def.titles[P.EditorRegistry.Scope(mod)] or home.label)
end

function Homes.Of(mod)
    if not (mod and mod.spec and mod.spec.homes) then return nil end
    local homes = mod.homes
    if homes then return homes end
    homes = P.EditorRegistry.Bind(Impl, mod)
    mod.homes = homes
    P.EditorHomesList.Bind(mod, homes)
    return homes
end
