local _, P = ...
-- The exact values of the selected preview element (pattern v2 item 8): X, Y, size, width and height
-- as number fields under the action bar preview, in the shared fields of every editor page
-- (Menu/PreviewFields.lua: its columns, the unit in the label, the changed mark with a reset, "Auto"
-- for a stored -1). The layer is no field here: MSUF's layer overview edits it. The keys come from the handle (ActionBarsPreviewMeta.lua) for the selected bar,
-- only those of the open tab (a bar's own on its tab, the shared ones on All bars). A commit writes
-- one setting (one history step); nothing runs per frame, the fields repaint with the page and on
-- selection.
local Tr = P.Tr
local ID = "actionbars"
local Fields = {}
P.ActionBarsPreviewFields = Fields
local PAD = 8
local LABELS = { x = "X", y = "Y", size = "Size", width = "Width", height = "Height" }
-- A handle whose own words name its sizes (the background's room around the buttons, per side).
local HANDLE_LABELS = {
    button = { size = "Button size" },
    background = { size = "Space around", width = "Left and right", height = "Above and below" },
}
-- Text sizes name no unit; lengths and offsets are px, the button height a percent.
local TEXT_HANDLES = { key = true, name = true, count = true, cooldown = true }

local function Rule(key) return P.catalog[ID].rules[key] end

-- The handle's keys in order: move (X then Y), size, width, height.
function Fields.Keys(handle, bar)
    local info = P.ActionBarsPreviewMeta.handles[handle]
    local list = {}
    if not info then return list end
    local function Add(kind, template)
        local key = template and template:gsub("%*", "bar" .. bar, 1)
        if key and Rule(key) and not Rule(key).hidden then list[#list + 1] = { id = key, kind = kind, key = key } end
    end
    local x, y = (info.move or ""):match("^(%S+)%s+(%S+)$")
    Add("x", x)
    Add("y", y)
    for _, kind in ipairs({ "size", "width", "height" }) do Add(kind, info[kind]) end
    return list
end

local function Unit(handle, kind, key)
    if kind == "size" and TEXT_HANDLES[handle] then return nil end
    if key:find("Scale$") then return P.PreviewFields.PERCENT end
    return P.PreviewFields.UnitOf(kind == "size" and "width" or kind, key)
end

-- A stored -1 is a background side's "shared": the box says Auto and, focused, holds the shared padding.
local function Automatic(key)
    local shared = key:match("^(bar%d+BackgroundPadding)[XY]$")
    if shared then return function() return P.Get(ID, key) == -1 and P.Get(ID, shared) or nil end end
end

local function Data(handle, entry)
    local labels = HANDLE_LABELS[handle]
    return P.PreviewFields.Rule(ID, entry.key, { label = Tr(labels and labels[entry.kind] or LABELS[entry.kind]),
        unit = Unit(handle, entry.kind, entry.key), auto = Automatic(entry.key) })
end

-- The fields under the preview column (column = the shell's preview frame).
function Fields.Build(ctx, ui, column)
    local bar = P.PreviewFields.New(ctx, column, { columns = P.PreviewFields.Columns })
    bar:SetPoint("BOTTOMLEFT", column, "BOTTOMLEFT", PAD, PAD)
    ui.fields, ui.column, ui.fieldsHeight = bar, column, 0
    return bar
end

-- Shows the handle's fields of the open tab; focus = a key whose box takes the cursor. The preview
-- fits the room the fields leave (ui.onFields).
function Fields.Show(ui, handle, bar, focus)
    local fields = ui.fields
    if not fields then return nil end
    local entries, onTab = {}, P.ActionBarsAdapter.OnTab
    for _, entry in ipairs(Fields.Keys(handle, bar)) do
        if onTab(entry.key) then entries[#entries + 1] = entry end
    end
    local width = math.max(100, math.floor(ui.column:GetWidth() or 0) - 2 * PAD)
    local height = fields:Show(entries, function(entry) return Data(handle, entry) end, width)
    if ui.fieldsHeight ~= height then
        ui.fieldsHeight = height
        if ui.onFields then ui.onFields() end
    end
    if not focus or P.Combat() then return nil end
    local box = fields:FocusField(focus)
    return box
end
