local _, P = ...
-- Anchor choices as a 3x3 point grid. A catalog choice rule whose English
-- labels are the nine anchor points (NS.AnchorLabels, SuiteCatalog.lua) plus
-- at most two other options ("Default", "Above the map", ...) is drawn as a
-- grid of points instead of a dropdown. Its row stays a dropdown row: kind,
-- values, get and set are untouched, so saved choice indexes, search, undo,
-- gates, resets and the collapsed summary read it as before. The control
-- speaks Menu2's dropdown protocol (AnchorGridWidget.lua builds it).
--
-- Two decorators reach every page: P.RuleRow marks the anchor rows, and
-- P.W.SettingsRows draws the marked rows and hands every other row to the
-- host grid with the host's own column arithmetic. Opt-outs: rule.anchorGrid
-- = false in the catalog, row.anchorGrid = false on a built row; a Menu2
-- without the widget exports the grid needs keeps every row a dropdown.
local Suite, M, HM = P.Suite, P.M, P.HM
local Grid = {}
P.AnchorGrid = Grid

local LABELS = Suite.AnchorLabels
-- More named options than this keep the dropdown (the nameplate text anchors).
local MAX_EXTRAS = 2
local POINT_OF = {}
for point, label in ipairs(LABELS) do POINT_OF[label] = point end

------------------------------------------------------------------ detection
-- The grid of one choices table, read from its English labels by content,
-- so a leading "Default", trailing extras and permuted orders all place each
-- stored index on its own point:
--   pointOf[value] = point (index into NS.AnchorPoints), valueAt[point] = value,
--   extras = the other values in choice order, extraOf[value] = their order.
local maps = setmetatable({}, { __mode = "k" })
local function BuildMap(choices)
    local map, seen, found = { pointOf = {}, valueAt = {}, extras = {}, extraOf = {} }, {}, 0
    for value = 1, #choices do
        local label = choices[value]
        if label == nil or seen[label] then return nil end
        seen[label] = true
        local point = POINT_OF[label]
        if point then
            map.pointOf[value], map.valueAt[point], found = point, value, found + 1
        else
            map.extras[#map.extras + 1] = value
            map.extraOf[value] = #map.extras
        end
    end
    if found ~= #LABELS or #map.extras > MAX_EXTRAS then return nil end
    return map
end

-- Cached per choices table (shared label lists are read once); nil when the
-- choices are not an anchor grid.
function Grid.Map(choices)
    if type(choices) ~= "table" then return nil end
    local map = maps[choices]
    if map == nil then
        map = BuildMap(choices) or false
        maps[choices] = map
    end
    return map or nil
end

-- The widget and theme exports the grid builds on (MSUF 7.0's Menu2); older
-- Menu2 builds keep dropdowns.
function Grid.Supported()
    local widgets, theme = M.Widgets, M.Theme
    return type(widgets) == "table" and widgets.DROPDOWN_FIELD_OFFSET ~= nil
        and widgets.RegisterSearchObject ~= nil and widgets.MoveWidget ~= nil
        and widgets.DisabledReasonText ~= nil and M.BindDropdownWidget ~= nil
        and M.MarkRuntimeControlComponent ~= nil and type(theme) == "table" and theme.MeasureTabWidth ~= nil
        and theme.TrackZoomTabLayout ~= nil and HM.AdoptChoiceControl ~= nil and Grid.New ~= nil
end

-- A row's choices as the dropdown would list them (a page may give a function).
function Grid.Values(row)
    local values = row.values
    if values ~= nil and type(values) ~= "table" then values = values() end
    return type(values) == "table" and values or nil
end

-- Checked again when the row is drawn: a later wrapper may have replaced the
-- row's values, so each listed value must still be a point or an extra.
function Grid.Usable(row)
    local map = row.anchorGrid
    if type(map) ~= "table" or row.kind ~= "dropdown" or row.reset ~= nil then return false end
    local values = Grid.Values(row)
    if not values then return false end
    for index = 1, #values do
        local item = values[index]
        local value = type(item) == "table" and item.value
        if not (map.pointOf[value] or map.extraOf[value]) then return false end
    end
    return true
end

------------------------------------------------------------------ marking
-- The four Nameplates decorators load later and wrap this one; each returns
-- the same row table, so the mark survives them.
local RuleRow = P.RuleRow
function P.RuleRow(pageKey, id, rule, keyFn, sectionId)
    local row = RuleRow(pageKey, id, rule, keyFn, sectionId)
    local bridge = row and rule.key == "anchorTarget" and Suite.HostBridge
    if bridge and bridge.FrameAnchors and P.catalog[id].rules.frameAnchor and bridge.FrameAnchors() then
        local exclude = "external:msufsuite." .. id:lower() .. ":" .. P.catalog[id].editElement
        bridge.FrameAnchorSetting(row, id, "frameAnchor", exclude, P.Get, P.Set, P.SetMany, rule.choices[2])
        row.previewModule, row.previewKey = nil, nil
    elseif row and row.kind == "dropdown" and rule.choices and type(rule.default) ~= "boolean"
        and rule.anchorGrid ~= false and row.anchorGrid == nil then
        row.anchorGrid, row.anchorNote = Grid.Map(rule.choices), rule.tooltip
    end
    return row
end

------------------------------------------------------------------ layout
-- Bridge.lua's grid builder: it builds and styles the host's widgets. The
-- calls below go to it directly, so a wrapper installed later (a test) still
-- sees one call per logical grid.
local Rows = P.W.SettingsRows
-- Cell heights of the host grid (CARD_ROW_HEIGHT in MSUF_Menu2_Widgets_PageBuilder.lua); a slider takes the Suite's
-- cell (Menu/Bridge.lua's P.W.SettingsRows).
local HOST_HEIGHT = { toggle = 30, switch = 30, button = 30, color = 34, slider = P.T.sliderRow, dropdown = 48, segment = 48,
    textinput = 50 }
local function HostHeight(row) return row.height or HOST_HEIGHT[row.kind or row.type] or 30 end

-- The host grid's arithmetic (W.SettingsRows defaults; the column gap is the one Menu/Bridge.lua gives every grid).
local function Geometry(parent, spec)
    local width = spec.width or ((HM.GetSectionWidth(parent) or 400) - 32)
    local columns, colGap = math.max(1, spec.columns or 2), spec.colGap or P.T.spacing.lg
    return { width = width, columns = columns, colGap = colGap, rowGap = spec.rowGap or 6, x0 = spec.x or 16,
        colW = math.floor((width - colGap * (columns - 1)) / columns) }
end

local function Slice(rows, first, last)
    local slice = {}
    for index = first, last do slice[#slice + 1] = rows[index] end
    return slice
end

-- Adds one host grid's widgets in row order; returns its bottom.
local function Merge(out, grid)
    for id, widget in pairs(grid.controls or {}) do out.controls[id] = widget end
    for _, widget in ipairs(grid.list or {}) do out.list[#out.list + 1] = widget end
    for _, reset in ipairs(grid.resets or {}) do out.resets[#out.resets + 1] = reset end
    return grid.bottomY
end

local function CloseLine(flow)
    flow.y = flow.y - flow.lineH - flow.geo.rowGap
    flow.col, flow.lineH = 0, 0
end

-- Host rows first..last as one host grid on a fresh line. The host adds the
-- group gap only after its own first row.
local function HostRun(flow, first, last)
    local geo, rows = flow.geo, flow.rows
    local y = first > 1 and rows[first].startsGroup and flow.y - 4 or flow.y
    local grid = Rows(flow.ctx, flow.parent, { x = geo.x0, y = y, width = geo.width, columns = geo.columns,
        colGap = geo.colGap, rowGap = geo.rowGap, rows = Slice(rows, first, last) })
    if grid then flow.y = Merge(flow.out, grid) end
end

local function PlaceAnchor(flow, index)
    local geo, row, out = flow.geo, flow.rows[index], flow.out
    if flow.col > 0 and (row.fullWidth or row.startsGroup) then CloseLine(flow) end
    if index > 1 and row.startsGroup then flow.y = flow.y - 4 end
    local x = geo.x0 + flow.col * (geo.colW + geo.colGap)
    local set = row.write and M.ControlSchema.Setter(row) or row.set
    local holder = Grid.New(flow.ctx, flow.parent, row, set, x, flow.y, row.fullWidth and geo.width or geo.colW)
    if row.id then out.controls[row.id] = holder end
    out.list[#out.list + 1] = holder
    flow.lineH = math.max(flow.lineH, holder:Height())
    flow.col = flow.col + (row.fullWidth and geo.columns or 1)
    if flow.col >= geo.columns then CloseLine(flow) end
end

-- Height of host rows first..last flowed into `free` columns.
local function StackHeight(rows, first, last, free, gap)
    local total, line, col = 0, 0, 0
    for index = first, last do
        line, col = math.max(line, HostHeight(rows[index])), col + 1
        if col == free or index == last then total, line, col = total + line + gap, 0, 0 end
    end
    return total - gap
end

-- The host rows after an anchor run fill the free columns beside it while
-- they fit its height: "Anchor, X offset, Y offset" read as one block.
local function SideStack(flow, first)
    local geo, rows = flow.geo, flow.rows
    local free, last = geo.columns - flow.col, first - 1
    while last < #rows do
        local row = rows[last + 1]
        if flow.anchors[last + 1] or row.fullWidth or row.startsGroup
            or StackHeight(rows, first, last + 1, free, geo.rowGap) > flow.lineH then break end
        last = last + 1
    end
    if last < first then return first end
    local grid = Rows(flow.ctx, flow.parent, { x = geo.x0 + flow.col * (geo.colW + geo.colGap), y = flow.y,
        width = free * geo.colW + (free - 1) * geo.colGap, columns = free, colGap = geo.colGap,
        rowGap = geo.rowGap, rows = Slice(rows, first, last) })
    if grid then flow.lineH = math.max(flow.lineH, flow.y - Merge(flow.out, grid) - geo.rowGap) end
    CloseLine(flow)
    return last + 1
end

-- Anchor rows share a line with each other or with their side stack; runs of
-- other rows go to the host grid. The result is the host grid's contract.
local function Flow(ctx, parent, spec, rows, anchors)
    local flow = { ctx = ctx, parent = parent, rows = rows, anchors = anchors, geo = Geometry(parent, spec),
        out = { controls = {}, list = {}, resets = {} }, y = spec.y or -34, col = 0, lineH = 0 }
    local index = 1
    while index <= #rows do
        if anchors[index] then
            PlaceAnchor(flow, index)
            index = index + 1
            if flow.col > 0 and index <= #rows and not anchors[index] then index = SideStack(flow, index) end
        else
            if flow.col > 0 then CloseLine(flow) end
            local last = index
            while last < #rows and not anchors[last + 1] do last = last + 1 end
            HostRun(flow, index, last)
            index = last + 1
        end
    end
    if flow.col > 0 then CloseLine(flow) end
    flow.out.bottomY = flow.y
    return flow.out
end

function P.W.SettingsRows(ctx, parent, spec)
    local rows = parent and type(spec) == "table" and spec.rows
    if not rows or not Grid.Supported() then return Rows(ctx, parent, spec) end
    local anchors
    for index = 1, #rows do
        if Grid.Usable(rows[index]) then
            anchors = anchors or {}
            anchors[index] = true
        end
    end
    if not anchors then return Rows(ctx, parent, spec) end
    return Flow(ctx, parent, spec, rows, anchors)
end
