local _, P = ...
-- The Bags preview's selection bar and grips (pattern v2 item 8, owner rule
-- 3): size and position are edited in the preview, never with a slider or an
-- inspector field. The bar sits under the sample (as on every editor page, in
-- Menu/PreviewFields.lua's columns) and shows the exact values of the selected
-- part's preview-edited settings (window size, items per row, visible rows, X,
-- Y, text sizes) as number fields with their units, a reset each, plus Reset
-- position for the windows placed on the screen (their screen position stays
-- an Edit Mode move: the preview shows the window, not the screen). The grips
-- (Menu/PreviewResize.lua) resize the selected element: items per row and
-- visible rows in 40 px cells on the Suite views, Window size on Blizzard's
-- grid, Bank window size on the bank sample, and a text size on the frame
-- laid over that text (TextProxy: item level, stack count, upgrade track,
-- equipment set name; P.BagsPreviewMeta.handles).
-- Fields build per part on its first selection and are cached; values repaint
-- with the page refresh; a grip runs an OnUpdate only during its drag.
local Tr = P.Tr
local ID = "bags"
local BUTTON_W, FIELD_PAD = 132, 12
local Fields = {}
P.BagsPreviewFields = Fields

local function Module() return P.EditorRegistry.Module(ID) end
local function Rule(key) return P.catalog[ID].rules[key] end

-- The part's preview-edited keys on this client with their kind (registry order) and its *Moved flag.
local function Plan(partKey)
    local registry = Module().registry
    local part, keys, moved = registry.Part(partKey), {}, nil
    for _, group in ipairs(part and registry.GroupsFor(part) or {}) do
        for _, key in ipairs(registry.SettingsFor(part, group)) do
            local record = registry.Setting(key)
            if registry.PreviewEdited(record) and Rule(key) then
                keys[#keys + 1] = { key = key, kind = registry.GeometryKind(record, key) }
            end
            if record.action == "resetPosition" and Rule(key) then moved = key end
        end
    end
    return keys, moved
end

-- The window sizes are stored as a factor (0.65-1.5); their fields show percent like the grip's tag.
local PERCENT_SCALES = { windowScale = true, bankWindowScale = true }

-- Both axes a typed X/Y starts from, in the whole units the settings keep: an unmoved
-- window's are where it stands, not the saved pair.
local function Position(key)
    -- The shared runtime can load after this editor opens. Resolve its mover on each edit.
    local moverPosition = P.S.MoverPosition
    local values = moverPosition and moverPosition(ID, key) or { [key] = P.Get(ID, key) }
    for axis, offset in pairs(values) do values[axis] = math.floor(offset + 0.5) end
    return values
end

-- A field's write: a typed X/Y places the window like a drag in Edit Mode does (its *Moved flag).
local CAPTIONS = { windowX = "X", windowY = "Y", bankWindowX = "X", bankWindowY = "Y",
    bankWindowScale = "Size", itemCountSize = "Stack count", itemLevelSize = "Item level  Size", upgradeTextSize = "Upgrade rank",
    equipmentSetNameSize = "Equipment set", keystoneLevelSize = "Keystone", keystoneDungeonSize = "Dungeon" }
local function Data(entry, moved)
    local key = entry.key
    local opts = { unit = P.PreviewFields.UnitOf(key), set = function(value) return P.SetMany(ID, { [key] = value }) end }
    if moved and Module().registry.Setting(key).editMode then
        opts.get = function() return Position(key)[key] end
        opts.set = function(value)
            local values = Position(key)
            values[key], values[moved] = value, true
            return P.SetMany(ID, values)
        end
    end
    local data = P.PreviewFields.Rule(ID, key, opts)
    if CAPTIONS[key] then data.label = Tr(CAPTIONS[key]) end
    if PERCENT_SCALES[key] then
        local set = data.set
        data.min, data.max, data.step, data.unit = data.min * 100, data.max * 100, data.step * 100, P.PreviewFields.PERCENT
        data.get = function() return math.floor(P.Get(ID, key) * 100 + 0.5) end
        data.set = function(value) return set(value / 100) end
    end
    return data
end

-- A button of the bar, as wide as its text needs (the bar stretches it to its cell).
local function Button(view, id, text, onClick, enabled)
    local bar = view.fieldBar
    local button = P.Button(view.ctx, bar, text, 0, 0, BUTTON_W, onClick, enabled, nil, { height = 22 })
    return bar:Own(id, P.PreviewCanvas.FitToolbarButton(button))
end

-- A part's set: its fields and buttons in order (ids), the fields by key (rows), every frame.
local function Build(view, partKey)
    local keys, moved = Plan(partKey)
    local bar, set = view.fieldBar, { ids = {}, rows = {}, frames = {} }
    for _, entry in ipairs(keys) do
        local field = bar:Field(entry.key, Data(entry, moved))
        set.ids[#set.ids + 1], set.rows[entry.key], set.frames[#set.frames + 1] = entry.key, field, field.frame
    end
    local function Add(text, onClick, enabled)
        local id = partKey .. "|" .. text
        set.frames[#set.frames + 1] = Button(view, id, text, onClick, enabled)
        set.ids[#set.ids + 1] = id
        return set.frames[#set.frames]
    end
    if not moved and keys[1] and CAPTIONS[keys[1].key] then
        local sizes = {}
        for i, entry in ipairs(keys) do sizes[i] = entry.key end
        set.resetSize = Add("Reset size", function() Module().rows.Reset(sizes) end, function()
            for _, key in ipairs(sizes) do if Module().rows.Changed(key) then return true end end
            return false
        end)
    end
    if moved then
        Add("Reset position", function() P.Set(ID, moved, false) end, function() return P.Get(ID, moved) == true end)
    end
    return set
end

-- Shows the exact values of a part; focuses the field of key (search, Select in preview).
function Fields.Show(view, partKey, key)
    view.fieldSets = view.fieldSets or {}
    view.fieldBar = view.fieldBar or P.PreviewFields.New(view.ctx, view.fieldsBar, { columns = P.PreviewFields.Columns })
    local width = math.floor(view.frame:GetWidth() or 0) - 2 * FIELD_PAD
    if view.fieldPart ~= partKey or view.fieldWidth ~= width then
        local set = partKey and view.fieldSets[partKey]
        if partKey and not set then
            set = Build(view, partKey)
            view.fieldSets[partKey] = set
        end
        view.fieldPart, view.fieldWidth = partKey, width
        local bar = view.fieldBar
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", view.fieldsBar, "TOPLEFT", 0, 0)
        view.fieldsBar:SetHeight(math.max(1, bar:ShowFields(set and set.ids, width)))
        if view.Reflow then view:Reflow() end
    end
    if key and partKey and view.fieldBar:FocusField(key) then view.focusedKey = key end
end

------------------------------------------------------------------ grips
local function Clamp(value, rule)
    local step = rule.step or 1
    value = math.floor(value / step + 0.5) * step
    local clamped = math.max(rule.min, math.min(rule.max, value))
    return clamped, clamped ~= value
end

-- Items per row and visible rows in 40 px cells (WindowResize.lua:186-235 writes the same keys).
-- A drag starts at the drawn cells: rows can follow the contents or the screen's height, and
-- a narrow screen draws fewer columns than are stored. Those stay unless the width changes.
local function CellSpec(view)
    local cell, drawn = 40 * (view.preview.content:GetScale() or 1), view.preview.geometry
    local columns, rows = Rule("inventoryColumns"), Rule("inventoryRows")
    local spec = { mode = "wh", axes = "xy", grow = { 0, 1 } }
    function spec.read()
        spec.from = Clamp(drawn.columns, columns)
        return drawn.columns * cell, drawn.rows * cell
    end
    function spec.clamp(a, b)
        local c, limitA = Clamp(a / cell, columns)
        local r, limitB = Clamp((b or 0) / cell, rows)
        spec.columns, spec.rows = c, r
        return c * cell, r * cell, limitA or limitB, false
    end
    function spec.text()
        return ("%s %d - %s %d"):format(Tr(columns.label), spec.columns or 0, Tr(rows.label), spec.rows or 0)
    end
    function spec.write()
        return P.SetMany(ID, { inventoryColumns = spec.columns ~= spec.from and spec.columns or nil,
            inventoryRows = spec.rows, autoSizeWindow = false, panelFullHeight = false })
    end
    return spec
end

-- A whole-window size (Window size on Blizzard's grid, Bank window size).
local function ScaleSpec(key)
    local rule = Rule(key)
    local spec = { mode = "uniform", live = "scale", grow = { 0, 1 } }
    function spec.read() return P.Get(ID, key) end
    function spec.clamp(value)
        local clamped, limit = Clamp(value, rule)
        return clamped, nil, limit, false
    end
    function spec.text(value) return ("%s %d%%"):format(Tr(rule.label), math.floor((value or 1) * 100 + 0.5)) end
    function spec.write(value) return P.Set(ID, key, value) end
    return spec
end

-- A text size (uniform): the grip scales the frame over the text from the
-- runtime's anchor (BagsPreviewMeta grow); the value tag reads "Size 12".
local function TextSpec(key, point)
    local rule = Rule(key)
    local fx, fy = P.PreviewResize.Fraction(point)
    local spec = { usesAlt = true, mode = "uniform", live = "scale", grow = { fx, fy } }
    function spec.read() return P.Get(ID, key) end
    function spec.clamp(value, _, free)
        local clamped, limit = Clamp(value, rule)
        if not free and math.abs(value - rule.default) < 1 and P.PreviewSnap.Enabled() then
            clamped = rule.default
        end
        return clamped, nil, limit, false
    end
    function spec.text(value) return Tr("Size %d"):format(value or 0) end
    function spec.write(value) return P.Set(ID, key, value) end
    return spec
end

-- The grip handle of a text size: one frame laid over the drawn text of a
-- sample slot (a FontString takes no grips); built on the first text
-- selection, re-laid on every selection and paint. It takes no mouse: a
-- click goes to the slot, which selects the text's part (BagsPreview.lua).
function Fields.TextProxy(view, label, handle)
    local proxy = view.textProxy
    if not proxy then
        proxy = CreateFrame("Frame", nil, view.preview.content)
        proxy:EnableMouse(false)
        view.textProxy = proxy
    end
    local size = handle.resize.size
    proxy.key, proxy.grow = size.key, size.grow
    proxy:SetFrameLevel(label:GetParent():GetFrameLevel() + 2)
    local justify = label.GetJustifyH and label:GetJustifyH() or "CENTER"
    local point = (justify == "RIGHT" or justify == "LEFT") and justify or "CENTER"
    local width = math.ceil(label:GetStringWidth() or 0) + 2
    local height = math.ceil(label.GetStringHeight and label:GetStringHeight() or 0) + 2
    proxy:ClearAllPoints()
    proxy:SetPoint(point, label, point, 0, 0)
    proxy:SetSize(math.max(6, width), math.max(6, height))
    proxy:Show()
    return proxy
end

-- The grip spec of the selected handle, or nil (P.BagsPreviewMeta: window,
-- bank and text resize).
function Fields.GripSpec(view, handle)
    local preview = view.preview
    if not preview or not handle then return nil end
    if handle == view.textProxy then
        local rule = Rule(handle.key)
        return rule and P.RuleEnabled(ID, rule) == true and TextSpec(handle.key, handle.grow) or nil
    end
    if handle ~= preview.window or P.RuleEnabled(ID, Rule("windowScale")) ~= true then return nil end
    -- The window is also the Border part's outline: only the window and bank parts resize it.
    if view.selectedPart ~= "window" and view.selectedPart ~= "bank" then return nil end
    if view.selected == "bank" then
        return Rule("bankWindowScale") and not P.Suite.Client.isForever and ScaleSpec("bankWindowScale") or nil
    end
    if preview.geometry.nativeBackpack then return ScaleSpec("windowScale") end
    return CellSpec(view)
end

function Fields.Grips(view)
    view.grips = P.PreviewResize.New({ layer = view.frame,
        spec = function(handle) return Fields.GripSpec(view, handle) end,
        begin = function() view.resizing = true end,
        finish = function() view.resizing = nil end })
    return view.grips
end
