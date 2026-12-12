local _, P = ...
-- The exact number fields under a preview's selection bar (owner rule 3: X, Y and sizes are
-- dragged and gripped in the preview; their exact numbers, their changed state and their reset
-- live here only, the inspector has no geometry line). Bags, Chat, Damage meter, Tooltips and
-- the Quality of Life previews share it. A field is the label, the value box with - and +
-- (EditorSettingRows.NumberField), the setting's limits and step (a typed or stepped value is
-- clamped; an unchanged one writes nothing), one undo step per change (the page's write: P.Set,
-- P.SetMany and Kit.Change each make one MSUF history entry), the changed dot and the reset
-- (texture icons, as the inspector rows draw them), "Auto" while a stored 0 means automatic (the
-- box takes the drawn size to edit, - and + step from it), locked in combat (no input, dimmed),
-- and repainted when the value changes elsewhere (one page refresher paints the shown fields; a
-- focused box keeps what is being typed).
--   local bar = P.PreviewFields.New(ctx, parent, opts)   a frame; the page anchors it under its
--     selection bar. opts.width: a field's width in a flow (196); opts.columns(width) -> n: equal
--     cells instead (n per line); opts.indent: the labels' x in the bar (0).
--   bar:Field(id, data) -> field (built once per id; bar.fields[id]). data: label, unit (Fields.PX or
--     Fields.PERCENT: named in the label, "Width (px)"), get(field),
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
--   P.PreviewFields.UnitOf(kind, key) -> "px" | "%" | nil for a geometry kind (a count, a text size or a
--     layer names no unit).
-- HUD's value strip (HUDPreviewGeometry Values) is the same thing: one bar under the HUD
-- selection bar with opts.columns = function() return 3 end and data get = geo:Read(key),
-- set = geo:Write({ [key] = value }) gives it the steps, the limits, the reset and the combat lock.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Fields = {}
P.PreviewFields = Fields
-- NumberField draws its label LABEL_X px into the field's frame and keeps its right edge free for
-- the reset (EditorSettingRows.ResetButton).
local ROW_H, GAP, FIELD_W, LABEL_X, BOX_ROOM = 26, 6, 196, 16, 120
local WIDE_WIDTH, TWO_WIDTH = 640, 420
Fields.PX, Fields.PERCENT = "px", "%"
local PIXEL_KINDS = { x = true, y = true, width = true, height = true }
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
        set = function(value) return data.set(value, field) end,
        enabled = function() return not P.Combat() and (not data.enabled or data.enabled(field) == true) end }
end

-- The changed dot and the reset (MSUF's undo mark), the "Auto" text and the search flash.
local function Decorate(field)
    local frame, data = field.frame, field.source
    field.dot = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
    field.dot:SetSize(5, 5)
    field.dot:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -9)
    field.dot:SetColorTexture(Accent())
    local reset = P.EditorSettingRows.ResetButton(frame, function()
        if not P.Combat() and data.reset then data.reset(field) end
    end)
    M.AddTooltip(reset, function() return Tr(data.module == "nameplates" and "Reset to Look" or "Reset to default") end)
    field.resetButton = reset
    field.flash = frame:CreateTexture(nil, "BACKGROUND")
    field.flash:SetAllPoints(frame)
    field.flash:SetColorTexture(Accent())
    field.flash:SetAlpha(0)
    local box = field.box
    -- Automatic: the box says so; focused, it holds the drawn size to edit.
    box:HookScript("OnEditFocusGained", function(self)
        local drawn = Drawn(field)
        if drawn then
            self:SetText(tostring(drawn))
            self:HighlightText()
        end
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
    -- One line per field: a long setting name is cut at the field (search keeps it whole).
    if field.label then field.label:SetWordWrap(false) end
    Decorate(field)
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

local function Place(bar, field, x, y, width)
    local frame = field.frame
    -- A page's own frame (a button) has no label inset: it starts where the labels start.
    local own = field.label == nil
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", bar, "TOPLEFT", own and x + LABEL_X or x, y)
    if width then
        frame:SetWidth(own and width - LABEL_X or width)
        if field.label then field.label:SetWidth(math.max(40, width - BOX_ROOM)) end
    end
    frame:Show()
    bar.visibleFields[#bar.visibleFields + 1] = field
end

-- Equal cells, n per line (Chat, Damage meter, Tooltips); returns the height.
local function Cells(bar, list, width, count)
    local cell = math.floor((width - (count - 1) * GAP) / count)
    for index, field in ipairs(list) do
        local column, line = (index - 1) % count, math.floor((index - 1) / count)
        Place(bar, field, bar.indent - LABEL_X + column * (cell + GAP), -line * ROW_H, cell + LABEL_X)
    end
    return math.ceil(#list / count) * ROW_H
end

-- Left to right, a new line when the next one does not fit (Bags, QoL); returns the height.
local function Flow(bar, list, width)
    local x, y = 0, 0
    for _, field in ipairs(list) do
        local w = field.frame:GetWidth() or bar.fieldWidth
        if x > 0 and x + w > width then x, y = 0, y - ROW_H end
        Place(bar, field, bar.indent - LABEL_X + x, y)
        x = x + w + GAP
    end
    return ROW_H - y
end

function Bar:ShowFields(ids, width)
    width = math.max(self.fieldWidth, math.floor(width or self:GetWidth() or 0))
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
    if #list > 0 then
        local count = self.columns and self.columns(width)
        height = count and Cells(self, list, width, count) or Flow(self, list, width)
    end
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
    T.PlayAlpha(field.flash, 0.45, 0, 1.2)
    return box, field
end

function Bar:FocusField(id)
    if not self:BoxFor(id) then return nil end
    return Light(self.fields[id])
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

function Fields.Columns(width)
    if width >= WIDE_WIDTH then return 3 end
    return width >= TWO_WIDTH and 2 or 1
end

function Fields.UnitOf(kind, key)
    if key and key:find("Percent", 1, true) then return Fields.PERCENT end
    if PIXEL_KINDS[kind] then return Fields.PX end
    return nil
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
    bar.fieldWidth, bar.indent, bar.columns = opts.width or FIELD_W, opts.indent or 0, opts.columns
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
