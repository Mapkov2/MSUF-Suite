local _, P = ...

-- Coordinates are independent of pooled layout records. A removal may leave
-- a hole, but a new slot, resort, filter or view change always repacks.
local function Coordinates(state, cell)
    local group = state.groups[cell.group.key]
    if not group then return end
    if not cell.row then
        local header = group.header
        return header and header.collapsed == cell.group.collapsed and header
    end
    local item = cell.row.item
    local saved = group[item.key]
    if saved and saved.link == item.link and saved.id == item.itemID then return saved end
end

local function Remember(state, model, columns, compact)
    state.columns, state.compact, state.lines = columns, compact, model.lineCount
    state.count = #model.layout
    state.groups = {}
    local pool = state.pool
    for i, cell in ipairs(model.layout) do
        local group = state.groups[cell.group.key]
        if not group then
            group = {}
            state.groups[cell.group.key] = group
        end
        local point = pool[i] or {}
        pool[i] = point
        point.line, point.column, point.width, point.height = cell.line, cell.column, cell.width, cell.height
        if cell.row then
            local item = cell.row.item
            if not item.key then
                model.hold = nil
                return
            end
            group[item.key] = point
            point.id, point.link = item.itemID, item.link
        else
            group.header, point.collapsed = point, cell.group.collapsed
        end
    end
end

function P.HoldGrid(model, columns, compact)
    local state, layout = model.hold, model.layout
    if not state then
        state = { pool = {} }
        model.hold = state
    end
    if state.columns == columns and state.compact == compact and #layout <= state.count and #layout > 0 then
        local i = 1
        while i <= #layout and Coordinates(state, layout[i]) do i = i + 1 end
        if i > #layout then
            for j = 1, #layout do
                local cell = layout[j]
                local saved = Coordinates(state, cell)
                cell.line, cell.column = saved.line, saved.column
                if not cell.row then cell.width, cell.height = saved.width, saved.height end
            end
            model.lineCount = state.lines
            return
        end
    end
    Remember(state, model, columns, compact)
end
