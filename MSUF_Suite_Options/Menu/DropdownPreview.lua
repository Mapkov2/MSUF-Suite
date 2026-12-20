local _, P = ...
local Suite, S, widgets = P.Suite, P.S, P.M.Widgets

-- Registrations live on their frame. Index by module so a hover only visits its
-- own canvases, even on a page made up of several independent previews.
local surfaces, choice = {}
function P.PreviewChoice(id, frame, paint, ui, extra)
    if frame and P.supportsDropdownPreview then
        local group = surfaces[id]
        if not group then
            group = setmetatable({}, { __mode = "k" })
            surfaces[id] = group
        end
        local samples = frame._suiteDropdownSample
        if not samples then
            samples = {}
            frame._suiteDropdownSample = samples
        end
        local target = samples[id]
        if not target then
            target = {}
            samples[id], group[frame] = target, true
        end
        target.paint, target.ui, target.extra = paint, ui, extra
    end
    if choice and choice.id == id and choice.revision == P.dataRevision and choice.source == S.Config(id) then return choice end
end

function P.PreviewConfig(id, frame, paint, ui, extra)
    local draft = P.PreviewChoice(id, frame, paint, ui, extra)
    return draft and draft.config or S.Config(id)
end

-- Used only by renderers whose scene combines multiple modules.
function P.PreviewValue(id, key)
    local draft = P.PreviewChoice(id)
    if draft and draft.config[key] ~= nil then return draft.config[key] end
    return P.Get(id, key)
end

-- Compound rows translate a list item once, independently of the write path.
-- A second result names a single-setting edit (preserve its existing undo label).
function P.MapDropdown(row, id, key, edits)
    row.previewModule, row.previewKey, row.previewValues = id, function() return key end, edits
    row.set = function(value)
        local values, single = edits(value)
        if not values then return end
        if single then return P.Set(id, single, values[single]) end
        return P.SetMany(id, values)
    end
end

-- Some renderers enumerate settings. Keep a plain copy for the open list and
-- reset only the last pick's fields before applying the next one.
local function Draft(widget, row, value)
    local id, key = row.previewModule, row.previewKey()
    local values
    if row.previewValues then
        local single
        values, single = row.previewValues(value)
        if not values then return end
        if single then values = P.ChoiceEdits(id, single, values[single]) or values end
        values = P.WithCustomLooks(id, values)
    else
        local rule = P.catalog[id].rules[key]
        if not rule then return end
        if type(rule.default) == "boolean" then value = tonumber(value) == 2
        elseif rule.choices then value = tonumber(value) or rule.default end
        values = P.ChoiceEdits(id, key, value)
    end
    local source = S.Config(id)
    if not source then return end
    local draft = choice
    if not draft or draft.owner ~= widget or draft.key ~= key or draft.source ~= source or draft.revision ~= P.dataRevision then
        local config = {}
        for field, stored in pairs(source) do config[field] = stored end
        draft = { id = id, key = key, source = source, config = config, owner = widget, revision = P.dataRevision }
    elseif draft.edits then
        for field in pairs(draft.edits) do draft.config[field] = source[field] end
    else
        draft.config[key] = source[key]
    end
    draft.edits = values
    if values then
        for field, stored in pairs(values) do draft.config[field] = stored end
    else
        draft.config[key] = value
    end
    return draft
end

function P.BindDropdownPreview(widget, row)
    local id = row.previewModule
    widgets.BindDropdownPreview(widget, function(value)
        local group = surfaces[id]
        if value == nil and (not choice or choice.owner ~= widget) then return end
        if not group or P.Combat() then choice = nil return end
        local started = false
        for frame in pairs(group) do
            if frame:IsVisible() then
                if not started then
                    started = true
                    choice = value ~= nil and Draft(widget, row, value) or nil
                end
                local target = frame._suiteDropdownSample[id]
                Suite.Dispatch(target.paint, target.ui, target.extra)
            end
        end
        if not started then choice = nil end
    end)
end
