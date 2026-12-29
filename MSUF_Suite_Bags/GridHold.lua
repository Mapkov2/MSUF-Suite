local _, P = ...

-- Coordinates are independent of pooled layout records. A removal may leave
-- a hole, but a new slot, resort, filter or view change always repacks. A
-- shown empty slot stays where its item was.
local function Coordinates(state, cell)
    if not cell.row then
        local header = state.headers[cell.group.key]
        return header and header.collapsed == cell.group.collapsed and header
    end
    local item = cell.row.item
    local saved = state.slots[item.key]
    if not item.itemID then
        if saved and saved.id then saved.id, saved.link = nil, nil end -- refilled, it counts as a new item
        return saved
    end
    if saved and saved.group == cell.group.key and saved.link == item.link and saved.id == item.itemID then return saved end
end

local function Remember(state, model, columns, compact)
    state.columns, state.compact, state.lines = columns, compact, model.lineCount
    state.count = #model.layout
    local pool, slots, headers = state.pool, state.slots, state.headers
    for key in pairs(slots) do slots[key] = nil end
    for key in pairs(headers) do headers[key] = nil end
    for i, cell in ipairs(model.layout) do
        local point = pool[i] or { index = i }
        pool[i] = point
        point.line, point.column, point.width, point.height = cell.line, cell.column, cell.width, cell.height
        if cell.row then
            local item = cell.row.item
            if not item.key then
                model.hold = nil
                return
            end
            slots[item.key] = point
            point.group, point.id, point.link, point.count = cell.group.key, item.itemID, item.link, cell.row.count
        else
            headers[cell.group.key], point.collapsed = point, cell.group.collapsed
        end
    end
end

function P.HoldGrid(model, columns, compact)
    local state, layout = model.hold, model.layout
    if not state then
        state = { pool = {}, slots = {}, headers = {} }
        model.hold = state
    end
    if state.columns ~= columns or state.compact ~= compact or #layout == 0 then
        return Remember(state, model, columns, compact)
    end
    local last = 0
    for i = 1, #layout do
        local cell = layout[i]
        local row, saved = cell.row, Coordinates(state, cell)
        if not saved then
            -- The heading of a group's first empty slots has no place: they stand among the items.
            if row or cell.group.collapsed or state.headers[cell.group.key] then
                return Remember(state, model, columns, compact)
            end
        elseif not row or row.item.itemID and not (model.holdByCount and row.count ~= saved.count) then
            -- Moved categories and late item data sort anew. An emptied slot or a used stack may stand apart.
            if saved.index < last then return Remember(state, model, columns, compact) end
            last = saved.index
        end
    end
    local skipped = 0
    for i = 1, #layout do
        local cell = layout[i]
        local saved = cell.row and state.slots[cell.row.item.key] or state.headers[cell.group.key]
        if saved then
            layout[i - skipped] = cell
            cell.line, cell.column = saved.line, saved.column
            if not cell.row then cell.width, cell.height = saved.width, saved.height end
        else
            skipped = skipped + 1
        end
    end
    for i = #layout, #layout - skipped + 1, -1 do layout[i] = nil end
    model.lineCount = state.lines
    -- A hidden vacancy has no cell to clear its old item identity.
    if model.holdEmpty and #layout < state.count then Remember(state, model, columns, compact) end
end
