local _, P = ...
-- The Skinning preview's editing tools (pattern v2 item 8, owner rule 3):
--  * resize grips (Menu/PreviewResize.lua) on every element with resizes in
--    SkinningPreviewMeta: the window-button glyphs (every cell, both clients),
--    the Micro Bar (corners: scale; right edge: width, horizontal bars), its
--    buttons and icons, the Battle.net toast (scale) and its text (size);
--  * the window-button glyph offset: drag the glyph inside its cell, or nudge
--    it with the arrow keys (the Suite preview kit through
--    Menu/PreviewInteraction.lua Handles), clamped to its range and the cell;
--  * the exact values of the selected element: the shared number fields
--    (Menu/PreviewFields.lua) under the stage, never sliders;
--  * the shared preview toolbar (Menu/PreviewToolbar.lua) above the stage with
--    the Sample menu of the sample window (active, inactive, an open dropdown,
--    minimized, maximized).
-- Every write is one history step (SkinningStore.Write). Nothing runs while
-- idle: the grips and the kit act on mouse and key input only.
local Tr = P.Tr
local Store = P.SkinningStore
local Grips = {}
P.SkinningPreviewGrips = Grips
local ID = "skinning"

local function Meta(id) return id and P.SkinningPreviewMeta.handles[id] or nil end

local function Label(key)
    local labels = P.EditorRegistry.Module(ID).adapter.HostLabels
    return labels and labels[key] or "Size"
end

-- The range of a key: its row's (skin rows, toast rules), else the meta's.
local function Range(key, fallback)
    local row = Store.ToastRule(key) or Store.Row(key)
    local step = tonumber(row and row.step) or fallback.step or 1
    return tonumber(row and row.min) or fallback.min, tonumber(row and row.max) or fallback.max, step
end

-- Whether a key can be written now (combat, its row's gate, the toast rule's).
local function Writable(key)
    if P.Combat() then return false end
    local rule = Store.ToastRule(key)
    if rule then return P.RuleEnabled("bnetToast", rule) == true end
    local row = Store.Row(key)
    return row ~= nil and not (row.unavailable and row.unavailable() ~= nil)
end

local function Snap(value, min, max, step)
    local snapped = math.floor(value / step + 0.5) * step
    local limited = math.max(min, math.min(max, snapped))
    return limited, limited ~= snapped
end

local function Tag(resize, value)
    if resize.tag == "ratio" then return ("%d%%"):format(math.floor(value * 100 + 0.5)) end
    if resize.tag == "percent" then return ("%d%%"):format(math.floor(value + 0.5)) end
    return Tr(resize.tag == "font" and "Font %d" or "Size %d"):format(math.floor(value + 0.5))
end

------------------------------------------------------------------ resize grips
local function Uniform(resize)
    local key = resize.key
    local min, max, step = Range(key, resize)
    return { mode = "uniform", live = resize.live,
        read = function() return tonumber(Store.Value(key)) or min end,
        clamp = function(value)
            local limited, atLimit = Snap(value, min, max, step)
            return limited, nil, atLimit, false
        end,
        text = function(value) return Tag(resize, value) end,
        write = function(value) return Store.Write(Label(key), { [key] = value }) end,
    }
end

-- The edge grips of a width (0 = automatic: the drawn width is the start).
local function Width(resize)
    local key = resize.key
    local min, max, step = Range(key, resize)
    return { mode = "wh", axes = "x",
        read = function()
            local value = tonumber(Store.Value(key)) or 0
            return value > 0 and value or nil, nil
        end,
        clamp = function(a, b)
            local limited, atLimit = Snap(a, min, max, step)
            return limited, b, atLimit, false
        end,
        text = function(a) return Tr("W %d"):format(math.floor(a + 0.5)) end,
        write = function(a) return Store.Write(Label(key), { [key] = a }) end,
    }
end

local function Horizontal()
    local skin = Store.Loaded()
    return skin ~= nil and skin.DB.icons.microMenu.orientation ~= "vertical"
end

-- The grips of the selected element, or nil (no size, or not writable now).
local function Spec(preview)
    local meta = Meta(preview.selected)
    local resizes = meta and meta.resizes
    local first = resizes and resizes[1]
    if not first or not Writable(first.key) then return nil end
    local spec = Uniform(first)
    if meta.glyph then spec.grow = { 0.5, 0.5 } end
    local edge = resizes[2]
    if edge and edge.axis == "width" and Writable(edge.key) and (not edge.horizontal or Horizontal()) then
        spec.edges = Width(edge)
    end
    return spec
end

-- The frame the grips sit on: a window button's glyph, else the element.
local function Target(preview)
    local frame = preview.selectedFrame
    if not (frame and Meta(preview.selected) and Meta(preview.selected).glyph) then return frame end
    for _, record in ipairs(preview.captions or {}) do
        if record.cell == frame then return record.glyph end
    end
end

------------------------------------------------------------------ glyph offset
local function OffsetRows()
    local moves = Meta("actionClose").moves
    return Store.Row(moves.x), Store.Row(moves.y), moves
end

local function ReadOffset()
    local rowX, rowY = OffsetRows()
    return tonumber(rowX and rowX.get()) or 0, tonumber(rowY and rowY.get()) or 0
end

-- An offset clamped to its range and to the room the glyph has in its cell.
local function ClampOffset(record, x, y)
    local _, _, moves = OffsetRows()
    local cell, glyph = record.cell, record.glyph
    local roomX = math.max(0, (cell:GetWidth() - glyph:GetWidth() * 1.04) / 2)
    local roomY = math.max(0, (cell:GetHeight() - glyph:GetHeight() * 1.04) / 2)
    x = math.max(moves.min, math.max(-roomX, math.min(moves.max, roomX, math.floor(x + 0.5))))
    y = math.max(moves.min, math.max(-roomY, math.min(moves.max, roomY, math.floor(y + 0.5))))
    return math.floor(x + 0.5), math.floor(y + 0.5)
end

local function RecordOf(preview, region)
    for _, record in ipairs(preview.captions or {}) do
        if record.glyph == region then return record end
    end
end

local function WriteOffset(preview, region, x, y)
    local record = RecordOf(preview, region)
    local _, _, moves = OffsetRows()
    if not (record and Writable(moves.x)) then return false end
    x, y = ClampOffset(record, x, y)
    local oldX, oldY = ReadOffset()
    if x == oldX and y == oldY then return false end
    return Store.Write("Glyph offset", { [moves.x] = x, [moves.y] = y })
end

-- The drag draws the glyph frame at the offset it would write; the glyph
-- itself repaints on release.
local function Follow(preview)
    return function(region, dx, dy)
        local record = RecordOf(preview, region)
        if not record then return end
        local ox, oy = ReadOffset()
        local x, y = ClampOffset(record, ox + dx, oy + dy)
        record.moving = dx ~= 0 or dy ~= 0 or nil
        region:ClearAllPoints()
        region:SetPoint("CENTER", record.cell, "CENTER", x, y)
    end
end

local function GlyphKit(ui, preview)
    local Kit, Interaction = P.Suite.PreviewKit, P.PreviewInteraction
    if not (Kit.NewHost and Interaction and preview.captions and preview.captions[1]) then return end
    local host = Kit.NewHost(nil, { frame = preview.section, paint = function() preview.Paint() end })
    local kit = Interaction.Handles(host, { owner = preview.section, keep = true, steps = { shift = 10, ctrl = 10 },
        ownsCommitPaint = true,
        click = function(region, _, moved)
            local record = RecordOf(preview, region)
            if record and not moved then preview.links[record.cell]() end
        end,
        tip = function(region, entering)
            local record = RecordOf(preview, region)
            if record then record.hover = entering or nil record.paint() end
        end,
        drag = function(region, phase)
            local record = RecordOf(preview, region)
            if record and (phase == "done" or phase == "cancel") then
                record.moving = nil
                record.paint()
            end
        end,
    })
    local _, _, moves = OffsetRows()
    for _, record in ipairs(preview.captions) do
        kit:Add(record.id, record.glyph, ReadOffset, function(x, y) return WriteOffset(preview, record.glyph, x, y) end,
            { follow = Follow(preview), can = function() return Writable(moves.x) end })
    end
    ui.glyphKit = kit
end

------------------------------------------------------------------ exact values
-- One number field per key the preview edits (Menu/PreviewFields.lua: the value, its changed dot and its
-- reset); the bar under the stage shows the selected element's (its moves, then its sizes).
local FIELDS_GAP = 8

local function Reset(key) return P.EditorRegistry.Module(ID).rows.Reset({ key }) end

local function FieldData(key)
    local rule, name = Store.ToastRule(key)
    if rule then
        return { label = Tr(rule.label), min = rule.min, max = rule.max, step = rule.step or 1,
            get = function() return P.Get("bnetToast", name) end,
            unit = name == "scale" and P.PreviewFields.PERCENT or (name == "x" or name == "y") and P.PreviewFields.PX or nil,
            set = function(value)
                local values = { [key] = value }
                if name == "x" or name == "y" then values["bnetToast:moved"] = true end
                return Store.Write(rule.label, values)
            end,
            enabled = function() return Writable(key) end,
            changed = function() return P.SkinningEditor.KeyChanged(key) end,
            reset = function() return Reset(key) end, keys = { key } }
    end
    local row = Store.Row(key)
    return row and { label = row.label, min = row.min, max = row.max, step = row.step or 1,
        unit = (key:match("layout[XY]$") or key:match("Size$") or key:match("Width$")) and P.PreviewFields.PX or nil,
        get = row.get, set = row.set, enabled = function() return Writable(key) end,
        changed = function() return P.SkinningEditor.KeyChanged(key) end,
        reset = function() return Reset(key) end, keys = { key } }
end

local function KeysOf(meta)
    local keys = {}
    if meta and meta.moves then keys[1], keys[2] = meta.moves.x, meta.moves.y end
    for _, resize in ipairs(meta and meta.resizes or {}) do keys[#keys + 1] = resize.key end
    return keys
end

-- The fields of the selected element, while it is on screen.
local function PaintFields(ui, preview)
    local bar = ui.fieldBar
    if not bar then return end
    local ids, frame = {}, preview.selectedFrame
    for _, key in ipairs(frame and frame:IsVisible() and KeysOf(Meta(preview.selected)) or {}) do
        local data = not bar.fields[key] and FieldData(key)
        if data then bar:Field(key, data) end
        if bar.fields[key] then ids[#ids + 1] = key end
    end
    -- The section's width without its margins, also in a narrow column (the fields stack there).
    local width = math.max(60, (preview.section:GetWidth() or 0) - 2 * P.T.spacing.lg)
    ui.fieldsHeight = bar:ShowFields(ids, width)
    preview.Layout()
end

-- The bar sits under the stage (AppearancePreview Layout asks where): the room it takes.
local function FieldBar(ui, holder, preview)
    local bar = P.PreviewFields.New(ui.ctx, holder, { columns = P.PreviewFields.Columns })
    ui.fieldBar, ui.fieldsHeight = bar, 0
    preview.PlaceFields = function(bottom)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", preview.section, "TOPLEFT", 16, -(bottom + FIELDS_GAP))
        return ui.fieldsHeight > 0 and ui.fieldsHeight + FIELDS_GAP or 0
    end
end

------------------------------------------------------------------ toolbar
-- The shared preview toolbar (Menu/PreviewToolbar.lua) above the stage: the Sample menu of the sample window
-- (inactive, an open dropdown, minimized, maximized; a view choice without a setting or history step), shown
-- while the window is the stage. The plain sample is the active window: choosing a state again returns to it.
local function SampleItems(preview)
    local items = {}
    for _, sample in ipairs(preview.Samples) do
        if sample.id ~= "active" then items[#items + 1] = sample end
    end
    return items
end

local function Toolbar(ui, holder, preview)
    preview.viewZoom = P.PreviewToolbar.NewZoom(function()
        preview.Layout()
        preview.toolbar:Refresh()
    end)
    for _, action in ipairs(preview.viewZoom.actions) do
        action.shown = function() return not preview.offNote:IsShown() end
    end
    local actions = {
        { id = "moveMicro", label = "Move in Edit Mode", shown = function() return preview.stage == "micro" end,
            state = function()
                if not P.MoveToolbar() then return true end
                local skin = Store.Loaded()
                return skin and skin.DB.skins.microMenu and skin.DB.icons.microMenu.layoutMode == "owned" or false
            end,
            moveMeta = function() return P.Meta("suite_skin", "skin", "micro.move", "action", "suite_skin_micro") end,
            run = function() local skin = Store.Loaded() if skin then P.SkinPageKit.MoveMicroBar(skin) end end },
        { id = "moveToast", label = "Move in Edit Mode", shown = function() return preview.stage == "toast" end,
            moveMeta = function() return P.Meta("suite_skin", "bnetToast", "action.edit", "action", "suite_skin_notifications") end,
            run = function() P.OpenEditMode("bnetToast", P.catalog.bnetToast.editElement) end,
            state = function() return P.EditModeReady() and P.S.Status("bnetToast") == "Active" end },
    }
    for _, action in ipairs(preview.viewZoom.actions) do actions[#actions + 1] = action end
    local bar = P.PreviewToolbar.New(holder, {
        page = "suite_skin",
        sample = { tip = "Choose what the sample window shows: inactive, an open dropdown, minimized or maximized.",
            items = SampleItems(preview),
            get = function() return preview.sample ~= "active" and preview.sample or nil end,
            set = function(id) preview.SetSample(id or "active") end,
            shown = function() return preview.stage == "window" end },
        actions = actions,
        onHeight = function(height) preview.SetToolbarHeight(height) end,
    })
    bar:SetPoint("TOPLEFT", holder, "TOPLEFT", 8, -8)
    preview.toolbar = bar
    ui.skinToolbar = bar
    preview.onStage = function() bar:Refresh() end
    bar:Refresh()
end

------------------------------------------------------------------ public
-- Builds the tools for the editor's preview (SkinningEditor.lua Preview).
function Grips.Attach(ui, preview, holder)
    if preview.section then
        ui.grips = P.PreviewResize.New({ layer = preview.section, spec = function() return Spec(preview) end,
            finish = function() preview.Paint() end })
    end
    GlyphKit(ui, preview)
    FieldBar(ui, holder, preview)
    Toolbar(ui, holder, preview)
end

-- After every selection change: the grips, the kit's keyboard target and the
-- exact values follow the selected element.
function Grips.Refresh(ui)
    local preview = ui.skinPreview
    if not preview then return end
    local target = Target(preview)
    if ui.grips then ui.grips:Attach(target) end
    if ui.glyphKit then
        local meta = Meta(preview.selected)
        ui.glyphKit:Select(meta and meta.glyph and target or nil)
    end
    PaintFields(ui, preview)
end
