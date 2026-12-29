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
local function ReadOffset()
    local moves = Meta("actionClose").moves
    local rowX, rowY = Store.Row(moves.x), Store.Row(moves.y)
    return tonumber(rowX and rowX.get()) or 0, tonumber(rowY and rowY.get()) or 0
end

-- An offset clamped to its range and to the room the glyph has in its cell.
local function ClampOffset(record, x, y)
    local moves = Meta("actionClose").moves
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
    local moves = Meta("actionClose").moves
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

local function SkinPart(target)
    local spec = P.SkinningPreviewMeta.handles[target.skinHandle]
    return spec and spec.part or target.skinHandle
end

function Grips.Pick(preview, frame)
    P.PreviewInteraction.Pick(frame, preview.pickTargets, function(target)
        preview.links[target]("LeftButton")
    end, function(target)
        return P.PreviewInteraction.PartLabel("skinning", SkinPart(target))
    end, SkinPart, preview.selectedFrame)
end

local function GlyphKit(ui, preview)
    local Kit, Interaction = P.Suite.PreviewKit, P.PreviewInteraction
    if not (Kit.NewHost and Interaction and preview.captions and preview.captions[1]) then return end
    local host = Kit.NewHost(nil, { frame = preview.section, paint = function() preview.Paint() end })
    local kit = Interaction.Handles(host, { owner = preview.section, keep = true, steps = { shift = 10, ctrl = 10 },
        ownsCommitPaint = true,
        click = function(region, button, moved)
            local record = RecordOf(preview, region)
            if not record or moved then return end
            if button == "RightButton" and preview.OnContext(record.id, record.cell) then return end
            if button == "LeftButton" then return Grips.Pick(preview, record.cell) end
            preview.links[record.cell](button)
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
    local moves = Meta("actionClose").moves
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

-- A toast at Blizzard's spot is placed by neither saved offset: both of its fields start from where it stands.
local function ToastSpot()
    local Spot = P.S.BattleNetToastSpot
    if not Spot then return end
    local x, y = Spot()
    return x and { ["bnetToast:x"] = x, ["bnetToast:y"] = y }
end

local function FieldData(key)
    local rule, name = Store.ToastRule(key)
    if rule then
        local offset = name == "x" or name == "y"
        return { label = Tr(rule.label), min = rule.min, max = rule.max, step = rule.step or 1,
            get = function()
                local spot = offset and ToastSpot()
                return spot and spot[key] or P.Get("bnetToast", name)
            end,
            unit = name == "scale" and P.PreviewFields.PERCENT or nil,
            set = function(value)
                local values = offset and ToastSpot() or {}
                values[key] = value
                if offset then values["bnetToast:moved"] = true end
                return Store.Write(rule.label, values)
            end,
            enabled = function() return Writable(key) end,
            changed = function() return P.SkinningEditor.KeyChanged(key) end,
            reset = function() return Reset(key) end, keys = { key } }
    end
    local row = Store.Row(key)
    return row and { label = row.label, min = row.min, max = row.max, step = row.step or 1,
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
    local input = P.PreviewCanvas.BindView(preview.viewZoom, preview.section, {
        busy = function() return preview.gripDrag or preview.offNote:IsShown() end,
    })
    if ui.glyphKit then input:Handles(ui.glyphKit) end
    for _, target in ipairs(preview.pickTargets) do
        if target == preview.grip then input:Surface(target) else input:Button(target) end
    end
    for _, action in ipairs(preview.viewZoom.actions) do
        action.shown = function() return not preview.offNote:IsShown() end
    end
    -- The Micro Bar and the Battle.net toast move in MSUF Edit Mode (the menu's own Edit Mode button, top right).
    local bar = P.PreviewToolbar.New(holder, {
        page = "suite_skin",
        sample = { tip = "Choose what the sample window shows: inactive, an open dropdown, minimized or maximized.",
            items = SampleItems(preview),
            get = function() return preview.demo or preview.sample ~= "active" and preview.sample or nil end,
            set = function(id) preview.SetSample(id or "active") end,
            shown = function() return preview.stage == "window" and not preview.showMerchant end },
        actions = preview.viewZoom.actions,
        onHeight = function(height) preview.SetToolbarHeight(height) end,
    })
    bar:SetPoint("TOPLEFT", holder, "TOPLEFT", 8, -8)
    preview.toolbar = bar
    ui.skinToolbar = bar
    preview.onStage = function() bar:Refresh() end
    bar:Refresh()
end

------------------------------------------------------------------ style picker & hover UX
local STYLE_PARTS = {
    skin = { label = "Whole style", handle = "stage" },
    window = { label = "Window frame", handle = "shell" },
    material = { label = "Glass and surfaces", handle = "panel" },
    titleButtons = { label = "Window buttons", handle = "actionClose" },
    grip = { label = "Resize grip", handle = "grip" },
    buttons = { label = "Buttons", handle = "hoverSample" },
    controls = { label = "Checkboxes, arrows and fields", handle = "controlsSample" },
    menus = { label = "Menus and dropdowns", handle = "search" },
    lists = { label = "Lists and scrolling", handle = "nav" },
    text = { label = "Text and values", handle = "card" },
    fonts = { label = "Fonts", handle = "fontSample" },
    itemIcons = { label = "Item icon border", handle = "item" },
}
local FRAME_CHOICES = { "window", "material", "skin", "titleButtons", "grip" }
local RELATED_PARTS = {
    shell = FRAME_CHOICES,
    panel = { "material", "window", "skin", "titleButtons", "grip" },
    stage = { "skin", "window", "material", "titleButtons", "grip", "buttons", "controls", "menus", "lists", "text", "fonts", "itemIcons" },
    hoverSample = { "buttons", "controls", "fonts", "material" },
    controlsSample = { "controls", "buttons", "material" },
    actionMinimize = { "titleButtons", "window", "grip", "skin" },
    actionMaximize = { "titleButtons", "window", "grip", "skin" },
    actionClose = { "titleButtons", "window", "grip", "skin" },
    grip = { "grip", "window", "titleButtons" },
    nav = { "lists", "material", "text", "fonts" },
    card = { "text", "fonts", "itemIcons", "material" },
    fontSample = { "fonts", "text", "buttons" },
    item = { "itemIcons", "text" },
}
local QUICK_TOGGLES = {
    { "skin:theme.solidSurfaces", "Solid backgrounds" },
    { "skin:theme.gradient", "Shaded surfaces" },
    { "skin:geometry.roundWindows", "Round all windows and menus" },
}
local STYLE_HOVER_HANDLES = {
    "shell", "panel", "nav", "search", "menu", "card", "item", "fontSample",
    "hoverSample", "controlsSample", "grip", "actionMinimize", "actionMaximize", "actionClose",
}

local function HandleTipBody(id)
    if id == "shell" or id == "panel" then
        return Tr("Click to choose Window frame, Glass and surfaces, Whole style or quick surface toggles.")
    elseif id == "search" or id == "menu" then
        return Tr("Click to edit Menus and dropdowns. Right-click to toggle the open dropdown.")
    elseif id == "grip" then
        return Tr("Click to edit Resize grip. Drag to test window resizing. Right-click for related parts.")
    elseif id == "stage" then
        return Tr("Click to edit Whole style (style preset and color palette).")
    end
    return Tr("Click to edit this part. Right-click for related parts.")
end

local function ToggleQuickRow(key)
    local row = Store.Row(key)
    if not (row and row.get and row.set) or P.Combat() then return end
    row.set(not row.get())
end

local function PickerTitle(id)
    if id == "shell" or id == "panel" then return Tr("Frame and surfaces") end
    local spec = Meta(id)
    local info = spec and STYLE_PARTS[spec.part]
    return Tr(info and info.label or "Whole style")
end

local function OpenStylePicker(ui, preview, id, owner)
    if P.Combat() or preview.scope ~= "style" or preview.stage ~= "window" then return false end
    local list = RELATED_PARTS[id]
    if not (list and owner and owner:IsVisible()) then return false end
    local mod = P.EditorRegistry.Module(ID)
    local current = ui.inspectedKey or mod.spec.global
    local isFrame = id == "shell" or id == "panel" or id == "stage"
    P.AnchoredContextMenu(owner, function(_, menu)
        menu:CreateTitle(PickerTitle(id))
        for _, partKey in ipairs(list) do
            local info = STYLE_PARTS[partKey]
            local part = info and mod.registry.Part(partKey)
            if part and (partKey ~= "grip" or preview.handles.grip) then
                menu:CreateRadio(Tr(info.label), function() return current == partKey end, function()
                    if P.Combat() then return end
                    ui.previewPick, ui.previewPickFrame = info.handle, preview.handles[info.handle]
                    mod.nav.SelectPart(partKey)
                    Grips.Refresh(ui)
                end)
            end
        end
        if isFrame then
            menu:CreateDivider()
            menu:CreateTitle(Tr("Quick toggles"))
            for _, item in ipairs(QUICK_TOGGLES) do
                local key, label = item[1], item[2]
                local row = Store.Row(key)
                if row and row.get then
                    menu:CreateCheckbox(Tr(label), function() return row.get() == true end, function() ToggleQuickRow(key) end)
                end
            end
            menu:CreateDivider()
            menu:CreateButton(Tr("Replay opening"), function()
                if not P.Combat() then preview.ReplayWindow() end
            end)
        end
    end)
    return true
end

local function AttachStyleHover(preview)
    for _, id in ipairs(STYLE_HOVER_HANDLES) do
        local frame = preview.handles[id]
        local spec = Meta(id)
        local info = spec and STYLE_PARTS[spec.part]
        if frame and info then
            frame:HookScript("OnEnter", function()
                if preview.scope == "style" and frame ~= preview.selectedFrame then
                    P.PreviewInteraction.Outline(frame, true, 1)
                end
            end)
            frame:HookScript("OnLeave", function()
                if frame ~= preview.selectedFrame then P.PreviewInteraction.Outline(frame, false) end
            end)
            if P.M.AddTooltip then
                P.M.AddTooltip(frame, Tr(info.label), HandleTipBody(id), {
                    hook = true,
                    enabled = function() return preview.scope == "style" and preview.stage == "window" and not P.Combat() end,
                })
            end
        end
    end
end

function Grips.OpenStylePicker(ui, preview, id, owner)
    return OpenStylePicker(ui, preview, id, owner)
end

------------------------------------------------------------------ public
-- Builds the tools for the editor's preview (SkinningEditor.lua Preview).
function Grips.Attach(ui, preview, holder)
    if preview.section then
        ui.grips = P.PreviewResize.New({ layer = preview.section, spec = function() return Spec(preview) end,
            finish = function() preview.Paint() end })
    end
    GlyphKit(ui, preview)
    AttachStyleHover(preview)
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
