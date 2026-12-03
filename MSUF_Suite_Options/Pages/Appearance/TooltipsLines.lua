local _, P = ...
-- The lines MSUF adds to a tooltip, as the Tooltips editor's one "lines" row (registry flag
-- editor = "lines", TooltipsRegistryData.lua): a checkbox per line in the order the tooltip draws
-- them. A line the kind lets you reorder (the unit's guild rank, target, zone, threat and
-- "targeted by" lines, the item's stack size and icon ID) has Move earlier / Move later beside it;
-- the buttons write the kind's saved order (TooltipContentOrder.lua), the list follows it. A line
-- that a hide rule keeps (Faction line ...) shows while its checkbox is on. Built once per row;
-- a page refresh repaints the checks, the buttons and, when the saved order changed, the places.
local M, T, W, Tr = P.M, P.T, P.W, P.Tr
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local ID, DETAILS, ORDER_KEYS = "tooltipAppearance", "tooltipDetails", "ContentOrder$"
local mod = P.EditorRegistry.Module(ID)
local rows, registry = mod.rows, mod.registry
local Keys, Content, Adapter = P.TooltipsKeys, P.Suite.TooltipContent, P.TooltipsAdapter
local LINE_HEIGHT, MOVE_WIDTH, MOVE_HEIGHT, GAP, EDGE, TOGGLE_LABEL = 28, 22, 20, 4, 16, 36

-- The Tooltip details field of a line key ("tooltipDetails:target" -> "target"), else nil.
local function FieldOf(key) return key:match("^" .. DETAILS .. ":(.+)$") end

-- The name the preview's samples know a line by: its field, or its module ("tooltipIDs:enabled" -> "tooltipIDs").
local function SampleKey(key) return FieldOf(key) or key:match("^(%w+):enabled$") end

-- The reorderable group of each line field of a kind (Content groups), built once per kind.
local groupMaps = {}
local function GroupMap(kind)
    local map = groupMaps[kind]
    if map then return map end
    map = {}
    for _, group in ipairs(Content.Groups(kind) or {}) do
        for _, field in ipairs(group[3]) do map[field] = group[1] end
    end
    groupMaps[kind] = map
    return map
end

local function IsOrdered(kind, key)
    local field = FieldOf(key)
    return field ~= nil and Content.Fields[kind] ~= nil and GroupMap(kind)[field] ~= nil
end

-- The line keys of a row (the registry's order setting keys hold the saved order, they are no lines).
local function LineKeys(keys)
    local lines = {}
    for _, key in ipairs(keys) do
        if not key:find(ORDER_KEYS) then lines[#lines + 1] = key end
    end
    return lines
end

-- The lines in the order the preview draws them: the reorderable lines fill the places the
-- reorderable lines take, sorted by their group's saved rank (TooltipPreviewBody.lua does the same).
local function Sequence(kind, keys)
    if not Content.Fields[kind] then return keys end
    local ranks = Content.Priorities(kind, P.TooltipLineOrder.Saved(kind))
    local slots, moved = {}, {}
    for index, key in ipairs(keys) do
        local rank = IsOrdered(kind, key) and ranks[FieldOf(key)]
        if rank then
            slots[#slots + 1] = index
            moved[#moved + 1] = { key = key, rank = rank, index = index }
        end
    end
    table.sort(moved, function(a, b)
        if a.rank == b.rank then return a.index < b.index end
        return a.rank < b.rank
    end)
    local result = { unpack(keys) }
    for position, entry in ipairs(moved) do result[slots[position]] = entry.key end
    return result
end

------------------------------------------------------------------ gate
-- Why a line cannot be changed now (a reason, "" without one), or nil when it can.
local function Blocked(line)
    if not line.rule then return Tr("Unavailable on this client.") end
    local enabled, reason = P.RuleEnabled(ID, line.rule, nil, true)
    if not enabled then return reason or "" end
    local need = line.record.needs
    if need and not Adapter.Holds(need) then
        local needed = registry.Setting(need:match("^([^=]+)="))
        return Tr("Turn on \"%s\" to change this."):format(Tr(needed.label))
    end
end

local function Gate(line, widget)
    if W.SetControlDisabledReason then W.SetControlDisabledReason(widget, function() return Blocked(line) end) end
    return function() W.SetControlEnabled(widget, Blocked(line) == nil) end
end

------------------------------------------------------------------ one line
local function Toggle(env, line, frame, width)
    local key, label = line.key, Tr(line.record.label)
    local _, module, rule = Keys.Split(key)
    local meta = P.Meta(mod.page, module, rule, "setting", env.sectionId)
    meta.label = label
    return M.BindToggleAt(env.ctx, frame, label, EDGE, -2, width,
        function() return Adapter.LineOn(key) end,
        function(on)
            if Adapter.WriteLine(key, on) ~= false then P.TooltipsPage.RevealLine(SampleKey(key)) end
        end, meta)
end

-- A line whose setting is a choice (Targeted by: Off, Group, Visible nameplates) is its rule's own dropdown.
local function Choice(env, line, frame, width)
    local module = select(2, Keys.Split(line.key))
    local y, entries = P.RuleGrid(env.ctx, frame, mod.page, module, { rows.Proxy(line.rule) }, 0, width, nil, env.sectionId, 1)
    return -y, entries and entries[1] and entries[1].widget
end

local function MoveButton(env, frame, direction, x, step)
    local button = T.Button(frame, "", MOVE_WIDTH, MOVE_HEIGHT, { noSearch = true, history = false })
    button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -4)
    P.ArrowIcon(button, direction)
    P.HM.SkipHistoryCheckpoint(button)
    M.AddTooltip(button, direction == "up" and "Move earlier" or "Move later", nil, { hook = true })
    button:SetScript("OnClick", step)
    return button
end

local function BuildLine(env, row, kind, key)
    local rule = rows.Rule(key)
    local line = { key = key, rule = rule, record = registry.Setting(key), height = LINE_HEIGHT, refreshers = {} }
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, row.frame))
    frame:SetSize(env.controlWidth + EDGE, LINE_HEIGHT)
    line.frame = frame
    local ordered = IsOrdered(kind, key)
    local reserve = ordered and 2 * MOVE_WIDTH + GAP or 0
    local width = env.controlWidth - reserve
    local widget
    if rule and rule.choices then
        line.height, widget = Choice(env, line, frame, width)
    else
        widget = Toggle(env, line, frame, width - TOGGLE_LABEL)
        line.refreshers[1] = Gate(line, widget)
    end
    if widget then row.widgets[#row.widgets + 1] = widget end
    frame:SetHeight(line.height)
    if ordered then
        local field, left = FieldOf(key), EDGE + env.controlWidth - 2 * MOVE_WIDTH - GAP
        line.up = MoveButton(env, frame, "up", left, function() P.TooltipLineOrder.Move(kind, field, -1) end)
        line.down = MoveButton(env, frame, "down", left + MOVE_WIDTH + GAP, function() P.TooltipLineOrder.Move(kind, field, 1) end)
    end
    return line
end

------------------------------------------------------------------ the list
-- The reorder buttons: enabled while the line's group can still move that way (and Tooltip details is on).
local function PaintMoves(kind, line)
    if not line.up then return end
    local place, count = P.TooltipLineOrder.Place(kind, FieldOf(line.key))
    local free = place ~= nil and not P.Combat() and Adapter.Holds(DETAILS .. ":enabled=true")
    line.up:SetEnabled(free and place > 1 or false)
    line.down:SetEnabled(free and place < count or false)
end

local function Place(row, order, lines)
    local y = 0
    for _, key in ipairs(order) do
        local line = lines[key]
        line.frame:ClearAllPoints()
        line.frame:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 0, y)
        y = y - line.height
    end
    return y
end

-- The row builder of editor = "lines": every line on the scope in its place, then the repaints.
local function Build(env, row, spec)
    local kind, keys, lines = env.scope, LineKeys(spec.keys), {}
    for _, key in ipairs(keys) do lines[key] = BuildLine(env, row, kind, key) end
    local y = Place(row, Sequence(kind, keys), lines)
    local placed = P.TooltipLineOrder.Saved(kind) or ""
    M.TrackRefresh(env.ctx, function()
        local saved = P.TooltipLineOrder.Saved(kind) or ""
        if saved ~= placed then
            placed = saved
            Place(row, Sequence(kind, keys), lines)
        end
        for _, key in ipairs(keys) do
            local line = lines[key]
            for _, refresh in ipairs(line.refreshers) do refresh() end
            PaintMoves(kind, line)
        end
    end)
    return y
end

rows.EDITORS.lines = Build
