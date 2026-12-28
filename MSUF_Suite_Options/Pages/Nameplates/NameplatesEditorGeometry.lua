local _, P = ...
-- The nameplate preview's geometry adapter (polish1/geometry-design.md): what
-- each preview handle moves, resizes and layers, per plate kind, wired to the
-- shared tools (Menu/PreviewResize.lua grips, Menu/PreviewLayerMenu.lua).
--   Geometry.Keys(handle)       { x =, y =, size = { first, second }, layer = } keys of a handle
--   Geometry.LayerInfo(handle)  the handle's runtime layer { key, value, base, toggle } or nil (fixed)
--   Geometry.Spec(ui, handle)   the resize spec for PreviewResize (nil: no size of its own)
--   Geometry.Attach(ui)         the grips of the editor (built on the first resizable selection)
--   Geometry.Refresh(ui)        after a selection change
--   Geometry.FocusKey(ui, key)  selects the element of a setting and lights up its X / Y / size /
--                               layer field in the selection bar; returns that field (or nil).
--                               P.NameplatesPreviewFocusKey(key) calls it (stream A's
--                               "Select in preview" and the search on a geometry key).
--   Geometry.ToggleArrowPair(ui) the "Both arrows" switch: the target arrow pair moves together.
--   Geometry.LayerOptions(ui)   the selected part's layer for MSUF's layer overview (nil: nothing selected; a
--                               part without a layer names none, the older menu says Blizzard orders it)
--   Geometry.OpenLayer(ui, button) the Suite's own layer menu of the selected part (an older host).
--   Geometry.Number(key, base), Geometry.Foreground(key), Geometry.BASE, Geometry.PlateLabel(kind)
--                               what the layer rows (NameplatesLayerRows.lua) share with LayerInfo.
-- Single-axis handles (a Y key only, a percent X only) are bound by the
-- editor; this file names no slider: X/Y/size/layer are preview-only.
-- Every key here is the stored key of the plate type the handle's sample draws as (handle._npScope).
local Geometry = {}
P.NameplatesEditorGeometry = Geometry
local ID = "nameplates"
local Tr = P.Tr
local Style, Auras, X = P.Suite.NameplateStyle, P.Suite.NameplateAuraDisplay, P.Suite.NameplateExtensions
-- The runtime bases a layer value adds to (critic B4): status items and the
-- threat text on the unit frame, custom aura groups on their wrapper (uf + 5),
-- native aura rows on their own level, the castbar foreground at uf + 10.
local BASE = { status = 0, text = 0, native = 1, custom = 5, power = 0 }
local CAST_FOREGROUND = 10
Geometry.BASE = BASE

local function State() return P.NameplatesPreviewState end
local function Rule(key) return key and P.catalog[ID].rules[key] end
local function Parts(handle)
    local id = handle and handle._key
    if not id then return end
    return id:match("^(%a+)%.(%a+)$")
end

local function Number(key, base)
    if not Rule(key) then return nil end
    return { key = key, value = tonumber(P.Get(ID, key)) or 0, base = base, min = Rule(key).min or 0,
        max = Rule(key).max or 30 }
end

Geometry.Number = Number

-- The castbar foreground switch: a two-state layer (the plate's own level, or the castbar in front).
function Geometry.Foreground(key)
    if not Rule(key) then return nil end
    return { key = key, value = P.Get(ID, key) == true, base = 0, toggle = true, on = CAST_FOREGROUND }
end

-- The name of a plate type (the tab's).
function Geometry.PlateLabel(kind) return Tr(P.EditorRegistry.Module(ID).spec.scopeLabels[kind]) end

-- The stored key of a setting (by legacy name) for the plate type the handle's sample draws as.
local function Key(handle, legacy) return State().SettingKey(handle._npScope, legacy) end

function Geometry.LayerInfo(handle)
    local side, element = Parts(handle)
    if not side or State().Setting(handle._npScope or side, "look") == 2 then return nil end
    if Style.StatusByKey and Style.StatusByKey[element] then
        return Number(Key(handle, side .. element .. "Layer"), BASE.status)
    end
    if element:match("^ExtraText") and handle._npSettingKey then
        return Number(handle._npSettingKey .. "Layer", BASE.text)
    end
    local auraScope, container = Auras.Element(handle._key)
    if container then return Number(Key(handle, Auras.Prefix(auraScope, container) .. "Layer"), BASE.custom) end
    local native = Auras.NativeElement(element)
    if native and Auras.Scope(side) then
        return Number(Key(handle, Auras.Prefix(Auras.Scope(side), native) .. "Layer"), BASE.native)
    end
    if handle._key == "enemy.Power" and State().Setting(handle._npScope, "enemyPowerDetached") then
        return Number(Key(handle, "enemyPowerDetachedLayer"), BASE.power)
    end
    return element == "Cast" and Geometry.Foreground(Key(handle, side .. "CastForeground")) or nil
end

function Geometry.Keys(handle)
    local first, second = P.NameplatesSize.Keys(handle)
    local layer = Geometry.LayerInfo(handle)
    return { x = handle.keyX, y = handle.keyY, size = { first, second }, layer = layer and layer.key }
end

------------------------------------------------------------------ resize
local FONT_LIVE = { Font = true, ["Size %"] = true }
local TAGS = { W = "W %d", H = "H %d", Size = "Size %d", Font = "Font %d", ["Size %"] = "%d%%" }

local function LookPull(handle, key, value, free, tolerance)
    local rows = P.NameplatesSettingRows
    local look = not free and rows and rows.LookValue and rows.LookValue(key)
    if tonumber(look) then
        local drawn = P.NameplatesSize.Absolute(handle, key, look)
        if math.abs(value - drawn) <= tolerance then return drawn, true end
    end
    return value, false
end

-- One axis: pull, step, clamp, and back to the drawn size. A part the runtime
-- draws no larger than another (a duration bar: its icon's height) stops at
-- handle._npSizeLimit.
local function ClampAxis(handle, key, value, free, tolerance)
    local Size = P.NameplatesSize
    local pulled, look = LookPull(handle, key, value, free, tolerance)
    local cap = handle._npSizeLimit
    if cap and pulled > cap then pulled, look = cap, false end
    local stored, limit = Size.Snap(handle, key, pulled, true)
    if stored == nil then return value, false, false end
    local drawn = Size.Absolute(handle, key, stored)
    return drawn, limit or cap ~= nil and drawn >= cap, look
end

local function Drawn(handle, key)
    local value, cap = P.NameplatesSize.Resolved(handle, key), handle._npSizeLimit
    return cap and math.min(value, cap) or value
end

local function WHSpec(ui, handle, first, second, labelX)
    local Size = P.NameplatesSize
    local wKey, hKey = labelX == "W" and first or nil, labelX == "H" and first or second
    return {
        usesAlt = true, mode = "wh", apart = true, axes = wKey and hKey and "xy" or wKey and "x" or "y", grow = handle._npGrow,
        read = function()
            return wKey and Drawn(handle, wKey) or nil, hKey and Drawn(handle, hKey) or nil
        end,
        clamp = function(w, h, free, tolerance)
            local wLimit, hLimit, wLook, hLook
            if wKey and w then w, wLimit, wLook = ClampAxis(handle, wKey, w, free, tolerance) end
            if hKey and h then h, hLimit, hLook = ClampAxis(handle, hKey, h, free, tolerance) end
            return w, h, wLimit or hLimit, wLook or hLook
        end,
        text = function(w, h)
            if w and h then return Tr("W %d · H %d", true):format(math.floor(w + .5), math.floor(h + .5)) end
            return Tr(TAGS[w and "W" or "H"]):format(math.floor((w or h) + .5))
        end,
        write = function(w, h)
            ui.dragging = nil
            local sizes = {}
            if wKey then sizes[wKey] = w end
            if hKey then sizes[hKey] = h end
            return Size.WriteMany(ui, handle, sizes, true)
        end,
    }
end

local function UniformSpec(ui, handle, key, label)
    local Size = P.NameplatesSize
    return {
        usesAlt = true, mode = "uniform", grow = handle._npGrow,
        live = (FONT_LIVE[label] or handle.previewText) and "scale" or "size",
        read = function() return Size.Resolved(handle, key) end,
        clamp = function(value, _, free, tolerance)
            local snapped, limit, look = ClampAxis(handle, key, value, free, tolerance)
            return snapped, nil, limit, look
        end,
        text = function(value) return Tr(TAGS[label] or "%d"):format(math.floor(value + .5)) end,
        write = function(value)
            ui.dragging = nil
            return Size.WriteMany(ui, handle, { [key] = value }, true)
        end,
    }
end

-- A custom aura group's icons follow its grips live (the specs' step:
-- NameplatesAuraPreview's LiveSize lays out only that group's icons, once per
-- changed value).
local function FollowIcons(handle, size, percent)
    P.NameplatesAdvancedAuras.LiveSize(handle, size, percent)
end

-- A custom aura group's top and bottom edges: the icon height in percent of
-- its size (HeightPercent) over the group's rows of icons. The outline box
-- and the icons follow live.
local function PercentEdges(ui, handle, sizeKey, key)
    local Size, prefix = P.NameplatesSize, sizeKey:sub(1, -5)
    local size = math.max(1, tonumber(P.Get(ID, sizeKey)) or 1)
    local gap, pad = tonumber(P.Get(ID, prefix .. "Gap")) or 0, 2 * (tonumber(P.Get(ID, prefix .. "Padding")) or 0)
    local function Icon(percent) return math.max(1, math.floor(size * percent / 100 + .5)) end
    local rows = math.max(1, math.floor((handle:GetHeight() - pad + gap) / (Icon(Size.Value(handle, key)) + gap) + .5))
    local function Height(percent) return rows * (Icon(percent) + gap) - gap + pad end
    local function IconHeight(height) return (height - pad + gap) / rows - gap end
    local last = Size.Value(handle, key)
    return {
        usesAlt = true, mode = "wh", axes = "y", grow = handle._npGrow,
        read = function() return nil, Height(Size.Value(handle, key)) end,
        clamp = function(w, h, free, tolerance)
            local percent, limit, look = ClampAxis(handle, key, IconHeight(h) * 100 / size, free, tolerance * 100 / (rows * size))
            last = percent
            return w, Height(percent), limit, look
        end,
        step = function() FollowIcons(handle, size, last) end,
        text = function() return Tr("H %d%%"):format(math.floor(last + .5)) end,
        write = function()
            ui.dragging = nil
            return Size.WriteMany(ui, handle, { [key] = last }, true)
        end,
    }
end

function Geometry.Spec(ui, handle)
    if not handle or not ui:CanMoveHandle(handle) then return nil end
    local first, second, labelX, labelY = P.NameplatesSize.Keys(handle)
    if not first or not Rule(first) or second and not Rule(second) then return nil end
    if labelX == "W" or labelX == "H" then return WHSpec(ui, handle, first, second, labelX) end
    local spec = UniformSpec(ui, handle, first, labelX)
    if labelY == "H%" and second then
        spec.edges = PercentEdges(ui, handle, first, second)
        -- The corner grips: the icon size, at the group's height percent.
        spec.step = function(size) FollowIcons(handle, size, P.NameplatesSize.Value(handle, second)) end
    end
    return spec
end

function Geometry.Attach(ui)
    ui.grips = P.PreviewResize.New({
        layer = ui.canvas,
        spec = function(handle) return Geometry.Spec(ui, handle) end,
        begin = function() ui.dragging = true end,
        finish = function(_, wrote)
            ui.dragging = nil
            if not wrote then ui:Paint() end
        end,
    })
end

function Geometry.Refresh(ui)
    local grips = ui.grips
    if not grips then return end
    local handle = ui.body._selectedHandle
    local free = handle and not ui.compact and not ui.groupPreviewEnabled and ui:CanMoveHandle(handle)
    grips:Attach(free and handle or nil)
end

------------------------------------------------------------------ the arrow pair
local ARROWS = { target = true, targetRight = true, targetPair = true }

function Geometry.IsArrow(handle)
    local _, element = Parts(handle)
    return element ~= nil and ARROWS[element] == true
end

function Geometry.ToggleArrowPair(ui)
    if P.Combat() then return end
    local pair = ui.statusOffsetSample ~= "targetPair"
    ui.statusOffsetSample = pair and "targetPair" or nil
    ui:Paint()
    local entry = ui.kit.entries[ui.sampleKind .. (pair and ".targetPair" or ".target")]
    if entry and ui:CanMoveHandle(entry.region) then ui:Select(entry.region) end
end

------------------------------------------------------------------ layer menu
local function SampleHandles(ui)
    local list, side, scope = {}, ui.sampleKind, ui.scope or ui.sampleKind
    for _, handle in ipairs(ui.handles) do
        local prefix = handle._key and handle._key:match("^(%a+)%.")
        if (prefix == side or prefix == scope) and handle:IsVisible() then list[#list + 1] = handle end
    end
    return list
end

local function Label(handle)
    local def = P.NameplatesElements.ForHandle(handle)
    if def and def.auraContainer and def.auraContainer.kind == "custom" then
        local name = P.NameplatesRegistry.CustomName(def, handle._npScope)
        if name then return name, true end
        return Tr(P.NameplatesRegistry.Part(def.key).label)
    end
    return Tr(P.NameplatesElements.Label(def, handle))
end

function Geometry.LayerOptions(ui)
    local selected = ui.body._selectedHandle
    if not selected then return nil end
    return {
        module = ID, selected = selected, candidates = function() return SampleHandles(ui) end,
        layer = Geometry.LayerInfo, label = Label,
        scope = function(handle) return Geometry.PlateLabel(handle._npScope) end,
        select = function(handle) ui:Select(handle) end,
        write = function(handle, value)
            local info = Geometry.LayerInfo(handle)
            if not info or P.Combat() then return false end
            local wrote = P.SetMany(ID, { [info.key] = value })
            ui:Paint()
            return wrote
        end,
    }
end

-- The Suite's own layer menu (an older host).
function Geometry.OpenLayer(ui, button)
    local opts = not P.Combat() and Geometry.LayerOptions(ui)
    return opts and P.PreviewLayerMenu.Open(button, opts) or false
end

------------------------------------------------------------------ focus a key
local function Owns(handle, key)
    if handle.keyX == key then return "x" end
    if handle.keyY == key then return "y" end
    local first, second = P.NameplatesSize.Keys(handle)
    if first == key then return "size1" end
    if second == key then return "size2" end
    local layer = Geometry.LayerInfo(handle)
    if layer and layer.key == key then return "layer" end
end

local function Find(ui, key)
    for _, handle in ipairs(ui.handles) do
        local field = ui:CanMoveHandle(handle) and Owns(handle, key)
        if field then return handle, field end
    end
end

-- The sub-mode a key needs before its handle shows (geometry-design.md §5).
local function OpenSubMode(ui, key, part)
    if key:match("^%a+TargetOffset[XY]$") then
        ui.statusOffsetSample = "targetPair"
        return true
    end
    local text = key:match("^aura.-(Time)[XYS]") or key:match("^aura.-(Stack)[XYS]")
        or key:match("^%a+Aura(Time)[XYS]") or key:match("^%a+Aura(Stack)[XYS]")
    if text and part then
        local shared = key:match("^%a+Aura" .. text) ~= nil
        local element = shared and "CustomOne" or part.key
        ui:Edit("auras", element .. text, false, shared or nil)
        return true
    end
end

local function Field(ui, field, key)
    local bar = ui.selection
    if field == "x" then return bar and bar.axisX end
    if field == "y" then return bar and bar.axisY end
    if field == "size1" or field == "size2" then
        return ui.sizeBar and ui.sizeBar:FocusField(key)
    end
    return ui.selectedTools and ui.selectedTools.layer
end

local function Light(frame)
    if not frame then return end
    if frame.MSUF2Pulse then return frame:MSUF2Pulse() end
    if P.T.PlayAlpha then P.T.PlayAlpha(frame, .35, 1, .5) end
end

function Geometry.FocusKey(ui, key)
    if not key or P.Combat() then return nil end
    -- A key another plate type owns opens that type's tab first (keys every type shares stay where they are).
    local Registry = P.NameplatesRegistry
    local owner = Registry.Stored(State().Scope(ui), key) ~= key and Registry.ScopeOf(key)
    if owner then P.NameplatesWorkspace.Open(owner) end
    if ui.groupPreviewEnabled then P.NameplatesMultiPreview.Set(ui, false) end
    local expander = ui.expander
    if expander and not expander.expanded then expander:Open("NAMEPLATES_PREVIEW") end
    local handle, field = Find(ui, key)
    if not handle then
        local part = P.NameplatesRegistry.PartOf(key)
        local def = part and P.NameplatesElements.BY_KEY[part.key]
        if not OpenSubMode(ui, key, part) and def then P.NameplatesElements.Inspect(ui, def, true) end
        ui:Paint()
        handle, field = Find(ui, key)
    end
    if not handle then return nil end
    if ui.body._selectedHandle ~= handle then ui:Select(handle) end
    local frame = Field(ui, field, key)
    Light(frame)
    ui.previewFocusFrame = frame
    return frame or ui.selection
end
