local _, P = ...
local Suite, S, widgets = P.Suite, P.S, P.M.Widgets

-- Only preview painters register here. Ordinary getters, the live module and the
-- history provider always see S.Config. One host list can try one value at a time.
local surfaces = setmetatable({}, { __mode = "k" })
local choice
function P.PreviewChoice(id, frame, paint, ui, extra)
    if frame and P.supportsDropdownPreview then
        local target = frame._suiteDropdownSample
        if not target then
            target = {}
            frame._suiteDropdownSample = target
        end
        surfaces[frame] = id
        target.paint, target.ui, target.extra = paint, ui, extra
    end
    if choice and choice.id == id and choice.source == S.Config(id) then return choice end
end

function P.PreviewConfig(id, frame, paint, ui, extra)
    local draft = P.PreviewChoice(id, frame, paint, ui, extra)
    return draft and draft.config or S.Config(id)
end

local function DrawChoice(id)
    if P.Combat() then return end
    for frame, module in pairs(surfaces) do
        if module == id and frame:IsVisible() then
            local target = frame._suiteDropdownSample
            Suite.Dispatch(target.paint, target.ui, target.extra)
        end
    end
end

local function HasPreview(id)
    for frame, module in pairs(surfaces) do
        if module == id and frame:IsVisible() then return true end
    end
end

function P.BindDropdownPreview(widget, row)
    local id = row.previewModule
    widgets.BindDropdownPreview(widget, function(value)
        if value == nil then
            if choice and choice.owner == widget then
                choice = nil
                DrawChoice(id)
            end
            return
        end
        if P.Combat() or not HasPreview(id) then return end
        local key = row.previewKey()
        local source = S.Config(id)
        local rule = P.catalog[id].rules[key]
        if not rule or not source then return end
        local config = {}
        for field, stored in pairs(source) do config[field] = stored end
        if type(rule.default) == "boolean" then value = tonumber(value) == 2
        elseif rule.choices then value = tonumber(value) or rule.default end
        config[key] = value
        choice = { id = id, key = key, source = source, config = config, owner = widget }
        DrawChoice(id)
    end)
end
