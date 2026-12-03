local _, P = ...
-- The exact sizes of the selected element under the Minimap preview's selection bar (pattern v2 item 8,
-- owner rule 3): its size, width, height, a text's size, a scale or a padding as number fields in the
-- shared fields of every editor page (Menu/PreviewFields.lua: its columns, the unit in the label, the
-- changed mark with a reset). X and Y are the selection bar's own fields. The keys are the grips'
-- (MinimapPreviewTools.Entries applies the sample, the weather display and the setting's own switch,
-- so a field shows exactly where a grip does); an element without a size has no field. Nothing runs
-- per frame: the fields follow the preview's paint.
local Tr = P.Tr
local Fields = {}
P.MinimapPreviewFields = Fields
local KINDS = { "size", "width", "height" }
local LABELS = { size = "Size", width = "Width", height = "Height" }

local function Label(entry, kind)
    if entry.font then return "Text size" end
    if entry.percent then return "Scale" end
    if entry.pad then return "Padding" end
    return LABELS[kind]
end

-- A text size names no unit, a scale is a percent, every other size a length in px.
local function Unit(entry)
    if entry.font then return nil end
    return entry.percent and P.PreviewFields.PERCENT or P.PreviewFields.PX
end

local function Data(item)
    local module, key = P.MinimapPreviewMeta.Split(item.id)
    local opts = { label = Tr(Label(item.entry, item.kind)), unit = Unit(item.entry) }
    if item.entry.sample == "mouseover" then
        opts.get = function() return P.MinimapPreviewTools.SizeValue(key) end
        opts.set = function(value) return P.MinimapPreviewTools.WriteSize(key, value) end
    end
    return P.PreviewFields.Rule(module, key, opts)
end

-- The fields of the selected handle (none without one); returns their height.
function Fields.Show(ui, handle)
    local bar = ui.fields
    local keys = handle and handle:IsShown() and P.MinimapPreviewTools.Entries(ui, handle)
    local items = {}
    for _, kind in ipairs(KINDS) do
        local entry = keys and keys[kind]
        if entry then items[#items + 1] = { id = entry[2], kind = kind, entry = entry } end
    end
    local height = bar:Show(items, Data, math.floor(ui.body:GetWidth() or 0))
    if ui.fieldsHeight ~= height then
        ui.fieldsHeight = height
        ui.Place()
    end
    return height
end

function Fields.Build(ui)
    ui.fields = P.PreviewFields.New(ui.ctx, ui.body, { columns = P.PreviewFields.Columns })
    ui.fieldsHeight = 0
end
