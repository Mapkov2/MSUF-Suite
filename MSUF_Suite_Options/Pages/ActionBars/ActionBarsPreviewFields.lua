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
-- Only a percent names its unit: the button height and the scales.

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

local function Unit(key)
    return key:find("Scale$") and P.PreviewFields.PERCENT or P.PreviewFields.UnitOf(key)
end

-- A stored -1 is a background side's "shared": the box says Auto and, focused, holds the shared padding.
local function Automatic(key)
    local shared = key:match("^(bar%d+BackgroundPadding)[XY]$")
    if shared then return function() return P.Get(ID, key) == -1 and P.Get(ID, shared) or nil end end
end

local function Data(handle, entry)
    local labels = HANDLE_LABELS[handle]
    return P.PreviewFields.Rule(ID, entry.key, { label = Tr(labels and labels[entry.kind] or LABELS[entry.kind]),
        unit = Unit(entry.key), auto = Automatic(entry.key) })
end

-- The fields under the single-bar preview.
function Fields.Build(ctx, ui, parent)
    local bar = P.PreviewFields.New(ctx, parent, { columns = function(width)
        return width >= 450 and 3 or P.PreviewFields.Columns(width)
    end })
    bar.barLabel = P.T.Font(parent, "GameFontNormal", "", P.T.colors.accent, "editorLabel")
    bar.barLabel:SetJustifyH("LEFT")
    bar.barLabel:SetWordWrap(false)
    bar.resetBar = P.T.Button(parent, "Reset size and position", 200, 22)
    bar.barLabel:Hide()
    bar.resetBar:Hide()
    P.HM.SkipHistoryCheckpoint(bar.resetBar)
    bar.resetBar:SetScript("OnClick", function()
        if P.Combat() then return end
        local keys = {}
        for _, field in ipairs(bar.visibleFields) do
            if P.RuleEnabled(ID, Rule(field.id)) then
                keys[#keys + 1] = field.id
                -- X and Y count from the bar's screen anchor: the default place is all three.
                local prefix = field.id:match("^(bar%d+)X$")
                if prefix then keys[#keys + 1] = prefix .. "Point" end
            end
        end
        if #keys > 0 then P.ResetRules(ID, nil, nil, keys) end
    end)
    bar:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", PAD, PAD)
    ui.fields, ui.fieldsHeight = bar, 0
    return bar
end

-- Shows the handle's fields of the open tab; focus = a key whose box takes the cursor. The preview
-- fits the room the fields leave (ui.onFields).
function Fields.Show(ui, handle, bar, focus, resizing)
    local fields = ui.fields
    if not fields then return nil end
    local entries, onTab = {}, P.ActionBarsAdapter.OnTab
    for _, entry in ipairs(Fields.Keys(handle, bar)) do
        if onTab(entry.key) then entries[#entries + 1] = entry end
    end
    local width = math.max(100, math.floor(ui.column:GetWidth() or 0) - 2 * PAD)
    if handle == "canvas" and onTab("bar" .. bar .. "Size") then
        local key = "bar" .. bar .. "Size"
        table.insert(entries, 1, { id = key, kind = "size", key = key })
    end
    local height = fields:Show(entries, function(entry) return Data(handle, entry) end, width)
    local adapter = P.ActionBarsAdapter
    local name = P.ActionBarsScopeLabel("bar" .. bar)
    local info = P.ActionBarsPreviewMeta.handles[handle]
    local registry = P.EditorRegistry.Module(ID).registry
    local part = info and registry.Part(info.part)
    if adapter.AllBars() then
        name = Tr("All bars") .. "  ·  " .. Tr("Preview") .. " " .. name
    end
    if handle ~= "canvas" and part and #entries > 0 then name = name .. "  ·  " .. Tr(part.label) end
    local reset = handle == "canvas" and #entries > 0
    local stacked = reset and width < 330
    fields.barLabel:ClearAllPoints()
    fields.barLabel:SetPoint("BOTTOMLEFT", ui.column, "BOTTOMLEFT", PAD, PAD + height + (stacked and 32 or 6))
    fields.barLabel:SetWidth(math.max(1, width - (reset and not stacked and 212 or 0)))
    P.SetTranslatedText(fields.barLabel, name)
    fields.barLabel:Show()
    fields.resetBar:ClearAllPoints()
    fields.resetBar:SetPoint("BOTTOMRIGHT", ui.column, "BOTTOMRIGHT", -PAD, PAD + height + 3)
    fields.resetBar:SetWidth(math.min(200, width))
    fields.resetBar:SetShown(reset)
    height = height + (stacked and 54 or 28)
    if ui.fieldsHeight ~= height then
        ui.fieldsHeight = height
        if not resizing and ui.onFields then ui.onFields() end
    end
    if not focus or P.Combat() then return nil end
    local box = fields:FocusField(focus)
    return box
end
