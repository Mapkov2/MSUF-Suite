local _, P = ...
-- The exact size fields of the selected element, under the preview's selection bar (pattern v2:
-- sizes are edited in the preview only; X / Y are the selection bar's own fields; the layer is
-- MSUF's layer overview). Number fields (value box, - and +), never sliders. What a handle sizes
-- comes from DamageMeterPreviewMeta.lua (HANDLES[id].resize); "w*" keys are the selected window's. A size
-- of 0 means "use" another setting (inherit): the field shows "Auto" and edits from the drawn size, as the
-- grips do. One field per key (Menu/PreviewFields.lua: its
-- columns, the unit in the label), built on its first selection.
local R, ID = {}, "damageMeter"
P.MeterPreviewProperties = R
local Tr, Window = P.Tr, P.DamageMeterWindow
local LABELS = { width = "Width", height = "Height", size = "Size", scale = "Scale" }

-- The field's kind: the Breakdown's size is a scale (tooltipScale), like the window's.
local function Kind(entry)
    return entry.key:find("Scale$") and "scale" or entry.field
end

local function Unit(entry)
    return Kind(entry) == "scale" and P.PreviewFields.PERCENT or nil
end

local function Meta(handle)
    local meta = P.DamageMeterPreviewMeta
    return handle and handle.metaId and meta and meta.HANDLES[handle.metaId] or nil
end

local function Resolve(preview, key)
    if not key then return nil end
    if key:sub(1, 2) == "w*" then return "w" .. preview.selected() .. key:sub(3) end
    return key
end

-- The keys of a handle's fields, in order: { field, key, inherit, cap, label } entries. The
-- window's height has no field while "In a raid" sizes it by rows; a column width is named. The
-- window's own fields are on its tab (none on All windows).
function R.Fields(preview, handle)
    local meta, list = Meta(handle), {}
    if not meta or meta.window and not Window.OwnTab() then return list end
    local resize, geometry = meta.resize, P.DamageMeterPreviewGeometry
    if resize then
        local columns = resize.edges and geometry.Columns(handle) and resize.edges.width or nil
        for _, field in ipairs({ "width", "height", "size", "scale" }) do
            local key = Resolve(preview, resize[field])
            if field == "height" and handle.metaId == "body" and geometry.RaidHeight(preview) then key = nil end
            if key then list[#list + 1] = { field = field, key = key, inherit = resize.inherit, cap = resize.cap } end
        end
        if handle.metaId == "barHit" then list[#list + 1] = { field = "space", key = "barSpacing", label = "Space" } end
        if columns then list[#list + 1] = { field = "width", key = columns } end
        if meta.part == "value" then
            for _, entry in ipairs(list) do
                if entry.field == "width" then entry.label = P.catalog[ID].rules[entry.key].label end
            end
        end
    end
    return list
end

-- The drawn value of a key: a size of 0 reads its inherited setting, capped as the runtime does.
-- A button's own positive size is drawn as stored (D.StyleHeader).
function R.Read(entry)
    local value = P.Get(ID, entry.key) or 0
    if value ~= 0 and entry.inherit then return value end
    if entry.inherit then value = P.Get(ID, entry.inherit) or 0 end
    if entry.cap and entry.field == "size" then value = math.min(value, P.Get(ID, entry.cap) or value) end
    return value
end

local function Writable(preview)
    local handle = preview.viewport._selectedHandle
    return handle and handle:IsVisible() and not preview.inCombat and not P.Combat() and preview.viewport:IsVisible()
end

local function Field(preview, entry)
    local bar = preview.properties
    local field = bar.fields[entry.key]
    if field then return field end
    local data = P.PreviewFields.Rule(ID, entry.key, { label = Tr(entry.label or LABELS[Kind(entry)]), unit = Unit(entry),
        get = function() return R.Read(entry) end,
        set = function(value) if Writable(preview) then return P.Set(ID, entry.key, value) end end,
        enabled = function() return Writable(preview) == true end,
        -- 0 uses the inherited size: "Auto", the drawn size to edit.
        auto = function() return entry.inherit and (P.Get(ID, entry.key) or 0) == 0 and R.Read(entry) or nil end })
    -- The registry names a window's key "*Width"; the field edits the selected window's "w1Width".
    data.entry, data.keys = entry, { entry.key, (entry.key:gsub("^w%d+", "*")) }
    return bar:Field(entry.key, data)
end

function R.Build(preview)
    preview.properties = P.PreviewFields.New(preview.ui.ctx, preview.ui.header, { columns = P.PreviewFields.Columns })
    preview.propertiesHeight = 0
end

-- After every selection change and paint: the selected element's fields.
function R.Refresh(preview)
    local bar = preview.properties
    if not bar then return end
    local handle = preview.viewport._selectedHandle
    local list = handle and handle:IsVisible() and R.Fields(preview, handle) or {}
    local ids = {}
    for index, entry in ipairs(list) do ids[index] = Field(preview, entry).id end
    local width = math.max(200, preview.availableWidth or 200)
    local bars = list[2] and list[2].key == "barSpacing"
    if bars and not bar.resetSize then
        local reset = P.T.Button(bar, "Reset size", 100, 24)
        reset:SetScript("OnClick", function()
            if Writable(preview) and preview.viewport._selectedHandle.metaId == "barHit" then
                local rules = P.catalog[ID].rules
                P.ResetRules(ID, { rules.barHeight, rules.barSpacing })
            end
        end)
        bar.resetSize = reset
    end
    local inline = bars and width >= 510
    local height = bar:ShowFields(ids, inline and width - 110 or width)
    if bar.resetSize then bar.resetSize:SetShown(bars == true) end
    if bars then
        bar.resetSize:ClearAllPoints()
        bar.resetSize:SetPoint("TOPRIGHT", bar, "TOPRIGHT", inline and 110 or 0, inline and 0 or -height)
        if not inline then height = height + 28 end
    end
    preview.propertiesHeight = height > 0 and height + 8 or 0
end

-- The field of a key while its element is selected (search and "Select in preview" light it).
function R.FieldFor(preview, key)
    local bar = preview.properties
    return bar and bar:BoxFor(key) or nil
end
