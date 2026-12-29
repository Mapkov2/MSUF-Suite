local _, P = ...
-- The exact number fields under a preview's selection bar (owner rule 3: X, Y and sizes are
-- dragged and gripped in the preview; their exact numbers, their changed state and their reset
-- live here only, the inspector has no geometry line). Bags, Chat, Damage meter, Tooltips and
-- the Quality of Life previews share it. A field is the label, the value box with - and +
-- (EditorSettingRows.NumberField; - and + go by the setting's step, a typed value reaches set as it is.
-- Three pages' own writes round it to the step like their grips, and the field then shows that: HUD,
-- the Nameplates sizes, Chat), the setting's limits (an unchanged value writes nothing), one undo step
-- per change (the page's write: P.Set, P.SetMany and Kit.Change each make one MSUF history entry), the
-- changed dot and the reset
-- (texture icons, as the inspector rows draw them), "Auto" while a stored 0 means automatic (the
-- box takes the drawn size to edit, - and + step from it), locked in combat (no input, dimmed),
-- and repainted when the value changes elsewhere (one page refresher paints the shown fields; a
-- focused box keeps what is being typed).
--   local bar = P.PreviewFields.New(ctx, parent, opts)   a frame; the page anchors it under its
--     selection bar. opts.width: a field's width before the bar is laid out (196); opts.columns(width)
--     -> n: equal cells, n per line (Fields.Columns); opts.indent: the labels' x in the bar (0).
--   bar:Field(id, data) -> field (built once per id; bar.fields[id]). data: label, unit
--     (Fields.PERCENT: named in the label, "Width (%)"; a length names none), get(field),
--     set(value, field), min, max, step, enabled(field) -> bool, changed(field) -> bool and
--     reset(field) (the marker and the reset; without them none), auto(field) -> the drawn size
--     while the stored value means automatic, else nil; keys = { setting keys } (Reveal; default
--     { id }); entry (kept as field.entry for the callbacks); search = { page, module, key,
--     section, keywords, prepare } (a search identity of its own: the QoL accordions).
--   bar:Show(entries, make, width) -> height   entries = { { id, ... } } in order; make(entry) -> data of
--                                   a field not built yet; builds, lays out and hides the rest
--   bar:Own(id, frame)              a page's own frame (parented to the bar) in the flow (Bags:
--                                   Reset position)
--   bar:ShowFields(ids, width) -> height   lays those out in order, hides the rest (0: none)
--   bar:PaintFields()   bar:BoxFor(id) -> the shown value box   bar:FocusField(id) -> box
--   P.PreviewFields.Reveal(settingKey) -> box, field | nil: focuses and flashes the shown field that
--     edits settingKey (a search hit on a geometry key, after adapter.SelectInPreview selected
--     its element); nil while no shown field edits it.
--   P.PreviewFields.Rule(module, key, opts) -> data for a catalog setting: its label and limits,
--     P.Get / P.Set, on while its rule is, changed against its Look value and reset to it (one
--     undo step); opts.get, set, enabled, label replace, opts.auto is data.auto, opts.unit data.unit;
--     data.module names the reset ("Reset to Look" on Nameplates, else "Reset to default").
--   P.PreviewFields.PartKeys(mod, partKey, scope) -> { { key, kind } }: the settings of a part that only the
--     preview edits (X, Y, sizes, layer; the registry's geometry flags), in registry order.
--   P.PreviewFields.Columns(width) -> n: how many fields a line holds under a preview (every page's
--     selection bar uses it, so the fields sit the same way on every page).
--   P.PreviewFields.UnitOf(key) -> "%" | nil for a geometry key (only a percent names its unit).
-- HUD's value strip (HUDPreviewGeometry Values) is the same thing: one bar under the HUD
-- selection bar with opts.columns = function() return 3 end and data get = geo:Read(key),
-- set = geo:Write({ [key] = value }) gives it the steps, the limits, the reset and the combat lock.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Fields = {}
P.PreviewFields = Fields
-- NumberField draws its label LABEL_X px into the field's frame; its value cluster (-, box, +, reset:
-- EditorSettingRows.FIELD_ROOM) stands at the right edge. Stack only when the actual label does not fit.
local ROW_H, GAP, FIELD_W, LABEL_X = 26, 6, 196, T.indent
local LABEL_GAP, LINE_PAD, STACK_GAP, BOX_MIN = T.spacing.xs, 10, T.spacing.sm, 28
local WIDE_WIDTH, TWO_WIDTH = 640, 420
Fields.ROW_HEIGHT = ROW_H
Fields.PERCENT = "%"
local Bar = {}
local bars = setmetatable({}, { __mode = "k" })

local function Accent()
    local color = T.colors.accent or T.colors.text
    return color[1], color[2], color[3]
end

-- The drawn size while the stored value means automatic, else nil.
local function Drawn(field)
    local auto = field.source.auto
    return auto and auto(field) or nil
end

-- The page's callbacks get the field; combat always locks it; automatic reads the drawn size.
local function Wrap(field, data)
    local label = data.unit and ("%s (%s)"):format(data.label, data.unit) or data.label
    return { label = label, min = data.min, max = data.max, step = data.step or 1,
        get = function() return Drawn(field) or data.get(field) end,
        drawn = function() return Drawn(field) end,
        set = function(value) return data.set(value, field) end,
        enabled = function() return not P.Combat() and (not data.enabled or data.enabled(field) == true) end }
end

-- The changed dot and the reset (MSUF's undo mark), the "Auto" text and the search flash.
local function Decorate(field)
    local frame, data = field.frame, field.source
    field.dot = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
    field.dot:SetSize(5, 5)
    field.dot:SetPoint("RIGHT", field.label, "LEFT", -5, 0)
    field.dot:SetColorTexture(Accent())
    local reset = P.EditorSettingRows.ResetButton(frame, function()
        if not P.Combat() and data.reset then data.reset(field) end
    end)
    local hasLook = data.module and P.catalog[data.module] and P.catalog[data.module].look ~= nil
    M.AddTooltip(reset, function() return Tr(hasLook and "Reset to Look" or "Reset to default") end)
    field.resetButton = reset
    field.flash = frame:CreateTexture(nil, "BACKGROUND")
    field.flash:SetAllPoints(frame)
    field.flash:SetColorTexture(Accent())
    field.flash:SetAlpha(0)
    local box = field.box
    -- Automatic: the box says so; focused, it holds the drawn size to edit.
    box:HookScript("OnEditFocusLost", function(self)
        if Drawn(field) then self:SetText(Tr("Auto")) end
    end)
    field.paints[#field.paints + 1] = function()
        if not box:HasFocus() and Drawn(field) then box:SetText(Tr("Auto")) end
        local changed = data.changed ~= nil and data.changed(field) == true
        field.dot:SetShown(changed)
        reset:SetShown(changed and not P.Combat())
    end
end

local function Search(field, search)
    local box = field.box
    if not search then return end
    local meta = P.Meta(search.page, search.module, search.key, "setting", search.section)
    meta.pageKey, meta.label, meta.kind = search.page, field.source.label, "textinput"
    meta.keywords = search.keywords
    if search.prepare then HM.SetSearchTargetPrepare(box, search.prepare) end
    M.RegisterSearchWidget(box, meta)
end

function Bar:Field(id, data)
    local field = self.fields[id]
    if field then return field end
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, self))
    frame:SetSize(self.fieldWidth, ROW_H)
    frame:Hide()
    field = { id = id, frame = frame, widgets = {}, entry = data.entry, source = data, keys = data.keys or { id },
        paints = {} }
    field.data = Wrap(field, data)
    -- The field's repaints join its own list (not the page's): a page refresh paints shown fields only.
    P.EditorSettingRows.NumberField({ ctx = { refreshers = field.paints }, controlWidth = self.fieldWidth }, field,
        field.data)
    Decorate(field)
    -- A word wider than the label's room breaks inside the word rather than being cut. Place moves the value box
    -- (built at field.boxX, field.boxY) under a label that takes the line and may narrow it.
    if field.label then
        field.label:SetNonSpaceWrap(true)
        field.boxWidth = field.box:GetWidth()
    end
    Search(field, data.search)
    self.fields[id] = field
    return field
end

function Bar:Own(id, frame)
    frame:Hide()
    self.fields[id] = { id = id, frame = frame, keys = {}, paints = {} }
    return frame
end

function Bar:PaintFields()
    for _, field in ipairs(self.visibleFields) do
        for _, paint in ipairs(field.paints) do paint() end
    end
end

-- A stacked label can wrap up to the reset, with the value cluster below it at the field's right edge.
local function Place(bar, field, x, y, width)
    local frame, label = field.frame, field.label
    -- A page's own frame (a button) has no label inset: it starts where the labels start.
    local own = label == nil
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", bar, "TOPLEFT", own and x + LABEL_X or x, y)
    frame:SetWidth(own and width - LABEL_X or width)
    local height = ROW_H
    if label then
        local rows = P.EditorSettingRows
        local room = width - LABEL_X - LABEL_GAP - rows.FIELD_ROOM
        local measure = label.GetUnboundedStringWidth or label.GetStringWidth
        local natural = math.ceil(measure(label))
        local stacked = natural > room
        label:ClearAllPoints()
        label:SetJustifyH(stacked and "LEFT" or "RIGHT")
        if stacked then
            label:SetPoint("TOPLEFT", frame, "TOPLEFT", LABEL_X, -6)
        else
            label:SetPoint("RIGHT", field.box, "LEFT", -rows.STEPPER_ROOM / 2 - LABEL_GAP, 0)
        end
        label:SetWidth(math.max(1, stacked and width - LABEL_X - rows.RESET_SLOT or math.min(room, natural + 2)))
        local text = math.ceil(label:GetStringHeight() or 0)
        local drop = stacked and text + STACK_GAP or 0
        field.box:ClearAllPoints()
        field.box:SetPoint("TOPRIGHT", frame, "TOPRIGHT", field.boxX + (stacked and rows.RESET_SLOT or 0), field.boxY - drop)
        -- In a field narrower than its stacked cluster the box gives the difference up, down to BOX_MIN.
        local box = stacked and math.min(field.boxWidth, width - LABEL_X - rows.STEPPER_ROOM) or field.boxWidth
        field.box:SetWidth(math.max(BOX_MIN, box))
        height = math.max(ROW_H, stacked and drop + ROW_H or text + LINE_PAD)
        frame:SetHeight(height)
    end
    frame:Show()
    bar.visibleFields[#bar.visibleFields + 1] = field
    return height
end

-- Equal cells, n per line; a line is as high as its highest field. Returns the height.
local function Cells(bar, list, width, count)
    local cell = math.floor((width - bar.indent - (count - 1) * GAP) / count)
    local y, line = 0, 0
    for index, field in ipairs(list) do
        local column = (index - 1) % count
        if column == 0 then y, line = y - line, 0 end
        line = math.max(line, Place(bar, field, bar.indent - LABEL_X + column * (cell + GAP), y, cell + LABEL_X))
    end
    return line - y
end

function Bar:ShowFields(ids, width)
    -- The bar is as wide as the room it is given, never wider: a narrow column stacks its fields instead.
    width = math.floor(width or self:GetWidth() or 0)
    if width < 1 then width = self.fieldWidth end
    local list = {}
    for _, id in ipairs(ids or {}) do
        local field = self.fields[id]
        if field then
            field.wanted = true
            list[#list + 1] = field
        end
    end
    for index = #self.visibleFields, 1, -1 do
        local field = self.visibleFields[index]
        if not field.wanted then
            -- A selection change retires this editor. An unfinished number belongs to its old target.
            if field.box and field.box:HasFocus() then
                field.box:SetText("")
                field.box:ClearFocus()
            end
            field.frame:Hide()
        end
        self.visibleFields[index] = nil
    end
    for _, field in ipairs(list) do field.wanted = nil end
    local height = 0
    if #list > 0 then height = Cells(self, list, width, math.min(#list, self.columns(width))) end
    self:SetWidth(width)
    self:SetHeight(math.max(1, height))
    self:SetShown(height > 0)
    self:PaintFields()
    return height
end

function Bar:Show(entries, make, width)
    local ids = {}
    for index, entry in ipairs(entries or {}) do
        if not self.fields[entry.id] then self:Field(entry.id, make(entry)) end
        ids[index] = entry.id
    end
    return self:ShowFields(ids, width)
end

function Bar:BoxFor(id)
    local field = self.fields[id]
    return field and field.frame:IsShown() and field.box or nil
end

local function Light(field)
    local box = field.box
    box:SetFocus()
    box:HighlightText()
    if T.PlayNeonFlash then
        T.PlayNeonFlash(field.frame, "warning", { beacon = true })
    else
        T.PlayAlpha(field.flash, 0.45, 0, 1.2)
    end
    return box, field
end

function Bar:FocusField(id)
    if not self:BoxFor(id) then return nil end
    return Light(self.fields[id])
end

-- The host exposes an axis as a frame around a separate number input.
function Fields.FocusAxis(axis)
    local edit = axis and axis.edit
    if not edit or P.Combat() or not edit:IsVisible() or not edit:IsEnabled() then return false end
    edit:SetFocus()
    edit:HighlightText()
    axis:MSUF2Pulse()
    return true
end

function Fields.Reveal(key)
    for bar in pairs(bars) do
        if bar:IsVisible() then
            for _, field in ipairs(bar.visibleFields) do
                for _, own in ipairs(field.keys) do
                    if own == key and field.box then return Light(field) end
                end
            end
        end
    end
end

function Fields.RowShortcut(mod, env, row, y)
    local record = row.spec.record
    local key = record.previewShortcut
    if not key or not P.EditorHomes.Of(mod) then return y end
    return Fields.Shortcut(mod, row.frame, mod.registry.HomeOf(key), env.scope, y, env.controlWidth, key, record.shortcutLabel)
end

-- A shortcut to the existing selection bar. Only the preview edits the value.
function Fields.Shortcut(mod, panel, part, scope, y, width, target, label)
    local ui = mod.nav.ui
    if not ui or not ui.preview and not (ui.columns and (ui.columns.preview or 0) > 0) then return y end
    local key = target or part.row.previewLink:gsub("%*", scope)
    local registry = mod.registry
    local record, bits = registry.Setting(key)
    if not (record and registry.HasScope(bits, scope) and registry.PreviewEdited(record)) or registry.Dropped(key) then return y end
    local rule = mod.rows.Rule(key)
    if not (rule and rule.label and mod.adapter.SelectInPreview) then return y end
    local button = T.Button(panel, "", width, T.controlHeights.tab)
    P.SetButtonText(button, Tr(label or rule.label) .. "  ›  " .. Tr("Preview"))
    button:SetPoint("TOPLEFT", panel, "TOPLEFT", T.indent, y - 4)
    button:SetScript("OnClick", function() mod.nav.SelectInPreview(part, key) end)
    if mod.adapter.BindPreviewLink then mod.adapter.BindPreviewLink(ui, button) end
    panel.previewLink = button
    return y - button:GetHeight() - 8
end

function Fields.Columns(width)
    if width >= WIDE_WIDTH then return 3 end
    return width >= TWO_WIDTH and 2 or 1
end

function Fields.UnitOf(key)
    return key and key:find("Percent", 1, true) and Fields.PERCENT or nil
end

function Fields.PartKeys(mod, partKey, scope)
    local registry, list = mod.registry, {}
    local part = registry.Part(partKey)
    for _, group in ipairs(part and registry.GroupsFor(part, scope) or {}) do
        for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
            local record = registry.Setting(key)
            if registry.PreviewEdited(record) then
                list[#list + 1] = { key = key, kind = registry.GeometryKind(record, key), record = record }
            end
        end
    end
    return list
end

function Fields.New(ctx, parent, opts)
    opts = opts or {}
    local bar = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    for name, method in pairs(Bar) do bar[name] = method end
    bar.fields, bar.visibleFields = {}, {}
    bar.fieldWidth, bar.indent, bar.columns = opts.width or FIELD_W, opts.indent or 0, opts.columns or Fields.Columns
    bar:SetSize(bar.fieldWidth, 1)
    bar:Hide()
    bars[bar] = true
    M.TrackRefresh(ctx, function() if bar:IsVisible() then bar:PaintFields() end end)
    return bar
end

function Fields.Rule(module, key, opts)
    opts = opts or {}
    local rule = P.catalog[module].rules[key]
    return { label = opts.label or Tr(rule.label), min = rule.min, max = rule.max, step = rule.step or 1,
        get = opts.get or function() return P.Get(module, key) end,
        set = opts.set or function(value) return P.Set(module, key, value) end,
        enabled = opts.enabled or function() return P.RuleEnabled(module, rule) == true end,
        changed = function() return P.EditorSettingRows.Changed(module, key) end,
        reset = function() return P.ResetRules(module, nil, nil, { key }) end,
        auto = opts.auto, unit = opts.unit, keys = { key }, module = module }
end
