local _, P = ...
-- The shared preview tools on the minimap preview (pattern v2 items 8 and 9),
-- fed by MinimapPreviewMeta.HANDLES:
--   resize grips (Menu/PreviewResize.lua): the selected element's sizes in the
--     preview's sample (map size, a text's font size on the corners and its
--     width on the sides, the mouseover W/H, the button row, the eye, the
--     artwork and glow scale, the backdrop padding, the weather icon); one
--     write on release, one history step;
--   layer (MSUF's layer overview, Menu/PreviewLayerMenu.lua): the artwork in front of
--     or behind the map (stylePlacement: a two-state layer, 0 behind and 1 above), from
--     the layer icon on the preview toolbar (MinimapPreview BuildToolbar) while the
--     artwork is selected, and from the inspector's Layer chip (MinimapAdapter);
--   motion (Menu/PreviewMotion.lua): the artwork turns, the clock ticks,
--     in the queued sample the group finder eye searches and on WoW Forever
--     the day/night sky keeps the game's hour and weather (its engine groups,
--     MinimapPreviewExtras.Motion), as in the game, while the preview shows,
--     out of combat.
-- Nothing runs while idle: the grips attach on a selection, the driver arms
-- only while something moves; Refresh follows the preview's paint.
local Tr = P.Tr
local ID = "minimap"
local Tools = {}
P.MinimapPreviewTools = Tools
local Methods = {}
Methods.__index = Methods
-- Blizzard's searching eye (Blizzard_LFGUtil LFGEye.xml): 11 columns, 8 rows; MinimapStyle.lua draws its first cell.
local EYE, EYE_COLUMNS, EYE_ROWS, EYE_FRAMES, EYE_SECONDS = "groupfinder-eye-flipbook-searching", 11, 8, 80, 2

local function Rule(key) return P.catalog[ID].rules[key] end
local function Value(key) return P.Get(ID, key) end
local function HoverSize(key) return key == "hoverWidth" or key == "hoverHeight" end

-- Start the first resize at the map size actually visible in the mouseover sample.
function Tools.SizeValue(key)
    if HoverSize(key) and not P.Get(ID, "hoverResize") then
        local size = P.Get(ID, "size")
        if key == "hoverHeight" and P.Get(ID, "shape") == P.Suite.MinimapShape.WIDE then return math.floor(size * 2 / 3 + .5) end
        return size
    end
    return Value(key)
end

-- A selection belongs to this preview and this profile only. The map is the
-- parent of the canvas, and the zoom grip already moves both zoom buttons.
local Native = P.Suite.MinimapElements
local function Movable(ui, handle)
    if not handle or not handle:IsShown() then return end
    local key = handle.previewKey
    if key == "map" or key == "zoomGroup" or key:find("^ornament") then return end
    if key == "infoWeatherIcon" then handle = ui.weatherIcon.item.button end
    if P.MinimapPreviewData.OffsetKeys(handle.previewKey) then return handle end
end

Tools.CanGroup = Movable

function Tools.ClearGroup(ui)
    Tools.EndGroup(ui)
    if not ui.group then return end
    for handle in pairs(ui.group) do P.PreviewInteraction.Outline(handle, false) end
    ui.group, ui.groupConfig = nil, nil
end

function Tools.CheckGroup(ui)
    if not ui.group then return end
    if P.Combat() or ui.groupConfig ~= P.S.Config(ID) then return Tools.ClearGroup(ui) end
    for member in pairs(ui.group) do
        if not member:IsShown() then return Tools.ClearGroup(ui) end
    end
end

function Tools.Toggle(ui, handle)
    if P.Combat() then return end
    local current = Movable(ui, ui.kit:Selected())
    handle = Movable(ui, handle)
    if not handle or not current then return end
    local group = ui.group or { [current] = true }
    if group[handle] then
        group[handle] = nil
        local first = next(group)
        if not first then
            ui.ClearSelection()
            return true
        end
        handle = group[current] and current or first
        if not next(group, first) then Tools.ClearGroup(ui) end
    else
        group[handle] = true
        ui.group, ui.groupConfig = group, P.S.Config(ID)
    end
    ui.SelectElement(handle, nil, false, true)
    return true
end

-- Snapshot both offsets and screen anchors once. The intersection of the
-- allowed deltas keeps the distance between members even at a slider limit.
local function Capture(ui, lead)
    local group = ui.group
    local member = group and Movable(ui, lead)
    if not member or not group[member] then return end
    local move = { lead = lead, group = group, config = ui.groupConfig, left = -math.huge,
        right = math.huge, bottom = -math.huge, top = math.huge }
    for handle in pairs(group) do
        local key = handle.previewKey
        local a, b = P.MinimapPreviewData.OffsetKeys(key)
        local x, y = ui.kit.entries[handle].read()
        local xr, yr = Rule(a), Rule(b)
        move.left, move.right = math.max(move.left, xr.min - x), math.min(move.right, xr.max - x)
        move.bottom, move.top = math.max(move.bottom, yr.min - y), math.min(move.top, yr.max - y)
        if handle == member then move.x, move.y = x, y end
        if key == "zoomIn" or key == "zoomOut" then move.zoom = true end
        local anchor, parent, relative, ox, oy = handle:GetPoint(1)
        move[#move + 1] = { handle = handle, x = x, y = y, a = a, b = b,
            anchor = anchor, parent = parent, relative = relative, ox = ox or 0, oy = oy or 0 }
    end
    return move
end

local function Delta(move, dx, dy)
    return math.max(move.left, math.min(move.right, math.floor(dx + .5))),
        math.max(move.bottom, math.min(move.top, math.floor(dy + .5)))
end

function Tools.BeginGroup(ui, handle)
    Tools.EndGroup(ui)
    local move = Capture(ui, handle)
    if not move then return end
    ui.groupMove = move
    local entry = ui.kit.entries[handle]
    move.follow = entry.follow
    entry.follow = function(_, dx, dy)
        dx, dy = Delta(move, dx, dy)
        local scale = ui.art.scale or 1
        for _, item in ipairs(move) do
            if item.anchor then
                item.handle:ClearAllPoints()
                item.handle:SetPoint(item.anchor, item.parent, item.relative, item.ox + dx * scale, item.oy + dy * scale)
            end
        end
    end
end

function Tools.EndGroup(ui)
    local move = ui.groupMove
    if move then ui.kit.entries[move.lead].follow = move.follow end
    ui.groupMove = nil
end

function Tools.WriteGroup(ui, handle, x, y)
    local move = ui.groupMove or Capture(ui, handle)
    if not move then return nil end
    local c = P.S.Config(ID)
    if move.group ~= ui.group or c ~= move.config or P.Combat() then return false end
    local dx, dy = Delta(move, x - move.x, y - move.y)
    if dx == 0 and dy == 0 then return false end
    local values = {}
    if move.zoom and c.zoomLayout ~= P.Suite.MinimapZoomLayout.FREE then
        values.zoomInX, values.zoomInY, values.zoomOutX, values.zoomOutY = Native.ZoomOffsets(c, Native.ZoomButtons())
        values.zoomLayout = P.Suite.MinimapZoomLayout.FREE
    end
    for _, item in ipairs(move) do
        local ox, oy = ui.kit.entries[item.handle].read()
        if not item.handle:IsShown() or ox ~= item.x or oy ~= item.y then return false end
        values[item.a], values[item.b] = math.floor(ox + dx + .5), math.floor(oy + dy + .5)
    end
    return P.SetMany(ID, values) ~= false
end

-- One P.SetMany (one history step).
local function Write(values)
    if values.hoverWidth or values.hoverHeight then values.hoverResize = true end
    return P.SetMany(ID, values)
end
function Tools.WriteSize(key, value) return Write({ [key] = value }) end
local function Meta(handle) return handle and P.MinimapPreviewMeta.HANDLES[handle.previewKey] end

local function Round(value, rule)
    local step = rule.step or 1
    value = math.floor((tonumber(value) or 0) / step + 0.5) * step
    if rule.min then value = math.max(rule.min, value) end
    if rule.max then value = math.min(rule.max, value) end
    return value
end

-- Whether a size entry applies now: the preview's sample, the weather display,
-- the setting's own switch (the mouseover size needs Resize on mouseover) and
-- a round map's mouseover height (the width sizes both).
local function Applies(ui, entry, display)
    if (entry.sample or "default") ~= (ui.sample or "default") then return false end
    if entry.display and not entry.display:find(display, 1, true) then return false end
    local rule = Rule(entry[2])
    if not rule or rule.enableKey and not P.Get(ID, rule.enableKey) then return false end
    return entry[2] ~= "hoverHeight" or P.Get(ID, "shape") ~= P.Suite.MinimapShape.CIRCLE
end

-- The size entries a handle's grips edit now: { size =, width =, height = } (the exact fields under the
-- preview show the same keys, MinimapPreviewFields.lua).
local function Entries(ui, handle)
    local meta = Meta(handle)
    if not (meta and meta.resize) then return nil end
    local display, keys = tostring(P.Get(ID, "infoWeatherDisplay") or ""), {}
    for _, entry in ipairs(meta.resize) do
        if not keys[entry[1]] and Applies(ui, entry, display) then keys[entry[1]] = entry end
    end
    return keys, meta
end

-- The point that stays fixed: the centre, the anchor the setting names, or the handle's own first point.
local function Grow(meta)
    local grow = meta.grow
    if grow == "CENTER" then return { 0.5, 0.5 } end
    local key = type(grow) == "string" and grow:match("^anchor:(.+)$")
    local point = key and P.Get(ID, key)
    if type(point) == "string" then return { P.PreviewResize.Fraction(point) } end
    if type(grow) == "string" and not key and grow ~= "row" then return { P.PreviewResize.Fraction(grow) } end
end

-- Width and/or height in preview units (the setting times the preview's zoom),
-- written once in setting units: the group finder button, the mouseover map,
-- a text's field width (the side grips beside its font size).
local function WHSpec(meta, wEntry, hEntry, scale)
    local wKey, hKey = wEntry and wEntry[2], hEntry and hEntry[2]
    local wRule, hRule = wKey and Rule(wKey), hKey and Rule(hKey)
    local function Units(value, rule) return Round(value / scale(), rule) end
    local function Limit(value, rule) return value == rule.min or value == rule.max end
    return { mode = "wh", axes = wKey and hKey and "xy" or wKey and "x" or "y", grow = Grow(meta), live = "size",
        read = function()
            local s = scale()
            return wKey and (tonumber(Tools.SizeValue(wKey)) or wRule.default) * s or nil,
                hKey and (tonumber(Tools.SizeValue(hKey)) or hRule.default) * s or nil
        end,
        clamp = function(a, b)
            local limit = false
            if wKey then
                local w = Units(a, wRule)
                a, limit = w * scale(), Limit(w, wRule)
            end
            if hKey then
                local h = Units(b, hRule)
                b, limit = h * scale(), limit or Limit(h, hRule)
            end
            return a, b, limit, false
        end,
        text = function(a, b)
            if wKey and hKey then return Tr("W %d \194\183 H %d", true):format(Units(a, wRule), Units(b, hRule)) end
            if wKey then return Tr("W %d"):format(Units(a, wRule)) end
            return Tr("H %d"):format(Units(b, hRule))
        end,
        write = function(a, b)
            local values = {}
            if wKey then values[wKey] = Units(a, wRule) end
            if hKey then values[hKey] = Units(b, hRule) end
            return Write(values)
        end }
end

-- One value that scales the element (a font size, a size, a percent).
local function UniformSpec(entry, meta)
    local key, rule = entry[2], Rule(entry[2])
    local tag = entry.font and "Font %d" or entry.percent and "%d%%" or "Size %d"
    return { mode = "uniform", grow = Grow(meta), live = entry.font and "scale" or "size",
        read = function() return tonumber(Value(key)) or rule.default end,
        clamp = function(value, _, free, tolerance)
            local rounded = Round(value, rule)
            local look = P.EditorRegistry.Module(ID).rows.LookValue(key)
            if not free and type(look) == "number" and math.abs(rounded - look) <= (tolerance or 0) then rounded = look end
            return rounded, nil, rounded == rule.min or rounded == rule.max, rounded == look
        end,
        text = function(value) return Tr(tag):format(value) end,
        write = function(value) return Write({ [key] = value }) end }
end

-- A padding around the map (the backdrop plate): every grip grows both sides
-- by the same padding; the map's drawn size stays.
local function PadSpec(entry, ui)
    local key, rule = entry[2], Rule(entry[2])
    local last
    local function Base() return ui.art.width or 0, ui.art.height or 0, ui.art.scale or 1 end
    return { mode = "wh", axes = "xy", grow = { 0.5, 0.5 }, live = "size",
        read = function()
            local w, h, s = Base()
            local pad = (tonumber(Value(key)) or rule.default) * s
            return w + 2 * pad, h + 2 * pad
        end,
        clamp = function(a, b)
            local w, h, s = Base()
            local current = tonumber(Value(key)) or rule.default
            local pa, pb = (a - w) / 2 / s, (b - h) / 2 / s
            last = Round(math.abs(pa - current) >= math.abs(pb - current) and pa or pb, rule)
            return w + 2 * last * s, h + 2 * last * s, last == rule.min or last == rule.max, false
        end,
        text = function() return Tr("Size %d"):format(last or 0) end,
        write = function() return last ~= nil and Write({ [key] = last }) or false end }
end

local function Spec(ui, handle)
    local keys, meta = Entries(ui, handle)
    if not keys then return nil end
    local function Scale() return ui.art.scale or 1 end
    local size = keys.size
    if size and size.pad then return PadSpec(size, ui) end
    if size then
        local spec = UniformSpec(size, meta)
        if keys.width then spec.edges = WHSpec(meta, keys.width, nil, Scale) end
        return spec
    end
    if keys.width or keys.height then return WHSpec(meta, keys.width, keys.height, Scale) end
end

Tools.Spec = Spec
Tools.Entries = Entries

------------------------------------------------------------------ layer
function Tools.LayerOptions(ui)
    local selected = ui and ui.body._selectedHandle
    local meta = Meta(selected)
    if not (meta and meta.layer) then return nil end
    return { module = ID, selected = selected,
        candidates = function()
            local list = {}
            for _, handle in ipairs(ui.handles) do if handle:IsShown() then list[#list + 1] = handle end end
            return list
        end,
        layer = function(handle)
            local layer = Meta(handle) and Meta(handle).layer
            if not layer then return nil end
            return { key = layer[1], value = P.Get(ID, layer[1]) == layer.front, base = 0, toggle = true, on = 1 }
        end,
        label = function(handle) return Tr(handle._label or "") end,
        scope = function() return Tr("Minimap") end,
        write = function(handle, value)
            local layer = Meta(handle).layer
            return P.SetMany(ID, { [layer[1]] = value and layer.front or layer.back })
        end,
        select = function(handle) ui.SelectElement(handle) end }
end

-- The Suite's own layer menu (an older host) for the selected element.
function Tools.OpenLayer(ui, anchor)
    local opts = not P.Combat() and Tools.LayerOptions(ui)
    return opts and P.PreviewLayerMenu.Open(anchor or ui.toolbar.actions.layer, opts) or false
end

-- Whether the selected element has a layer (the toolbar's layer icon shows then).
function Tools.HasLayer(ui)
    local meta = Meta(ui.body._selectedHandle)
    return meta ~= nil and meta.layer ~= nil
end

------------------------------------------------------------------ motion
local function Item(list, key)
    for _, item in ipairs(list or {}) do
        if item.spec[1] == key then return item end
    end
end

-- The clock repaints once a second while it shows (seconds, the minute).
local function ClockMover(ui)
    local item, elapsed = Item(ui.textItems, "Clock"), 1
    return function(dt)
        if not (item and item.button:IsShown()) then return false end
        elapsed = elapsed + dt
        -- A drag or a grip gesture draws the clock itself: the repaint waits.
        if elapsed < 1 or ui.resizing or ui.kit.drag then return true end
        elapsed = 0
        P.MinimapPreviewData.PaintText(ui, P.S.Config(ID), item)
        return true
    end
end

-- One cell of the searching eye on a texture, cut as MinimapStyle cuts the first.
local function EyeCell(texture, index)
    local col, row = index % EYE_COLUMNS, math.floor(index / EYE_COLUMNS)
    local info = C_Texture.GetAtlasInfo(EYE)
    info = P.Suite.Public(info) and type(info) == "table" and info or nil
    local file = info and (info.file or info.filename)
    if info and (type(file) == "number" or type(file) == "string") and tonumber(info.leftTexCoord) then
        local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
        texture:SetTexture(file)
        texture:SetTexCoord(l + (r - l) * col / EYE_COLUMNS, l + (r - l) * (col + 1) / EYE_COLUMNS,
            t + (b - t) * row / EYE_ROWS, t + (b - t) * (row + 1) / EYE_ROWS)
        return
    end
    texture:SetAtlas(EYE)
    texture:SetTexCoord(col / EYE_COLUMNS, (col + 1) / EYE_COLUMNS, row / EYE_ROWS, (row + 1) / EYE_ROWS)
end

-- The eyes the queued sample animates: the queue status eye, and the group
-- finder button while it shows Blizzard's eye.
local function Eyes(ui)
    local list = {}
    local queue, finder = Item(ui.iconItems, "queueStatus"), Item(ui.iconItems, "dungeon")
    if queue and queue.button:IsShown() then list[#list + 1] = queue.button.previewIcon end
    local blizzard = P.Suite.MinimapGroupFinderSymbol.BLIZZARD
    if finder and finder.button:IsShown() and P.Get(ID, "dungeonIcon") == blizzard then
        list[#list + 1] = finder.button.previewIcon
    end
    return list
end

local function EyeMover(ui, eyes)
    local clock, shown = 0, -1
    return function(dt)
        if ui.sample ~= "queued" then return false end
        clock = (clock + dt) % EYE_SECONDS
        local index = math.floor(clock / EYE_SECONDS * EYE_FRAMES) % EYE_FRAMES
        if index ~= shown then
            shown = index
            for _, texture in ipairs(eyes) do EyeCell(texture, index) end
        end
        return true
    end
end

local function RefreshMotion(self, ui)
    local motion = self.motion
    local turning = (tonumber(P.Get(ID, "styleRotation")) or 0) ~= 0
    for _, name in ipairs({ "artUnder", "artOver" }) do
        local texture = ui.art.style[name]
        local group = texture and rawget(texture, "_msufStyleRotation")
        motion:Group(name, group and turning and texture:IsShown() and group or nil)
    end
    local clock = Item(ui.textItems, "Clock")
    if not (clock and clock.button:IsShown()) then
        motion:Untrack("clock")
    elseif not motion.movers.clock then
        motion:Track("clock", ClockMover(ui))
    end
    -- A paint drew the eyes' first cell again: the mover starts over on the shown eyes.
    local eyes = ui.sample == "queued" and Eyes(ui) or {}
    if #eyes > 0 then motion:Track("eye", EyeMover(ui, eyes)) else motion:Untrack("eye") end
    P.MinimapPreviewExtras.Motion(ui, motion)
    motion:Refresh()
end

------------------------------------------------------------------ tools
-- After every paint: the grips and the exact size fields follow the selection, the driver what moves.
function Methods:Refresh()
    local ui = self.ui
    local selected = ui.body._selectedHandle
    if ui.looks then selected = nil end
    self.grips:Attach(selected)
    P.MinimapPreviewFields.Show(ui, selected)
    RefreshMotion(self, ui)
    -- The next paint starts the turn again only out of combat (the driver stops it in combat).
    ui.art.animate = not P.Combat()
end

function Tools.Attach(ui)
    local tools = setmetatable({ ui = ui }, Methods)
    tools.grips = P.PreviewResize.New({ layer = ui.canvas, spec = function(handle) return Spec(ui, handle) end,
        begin = function() ui.resizing = true end,
        finish = function()
            ui.resizing = nil
            ui.Paint()
        end })
    tools.motion = P.PreviewMotion.New(ui.body, { paused = function() return ui.motionPaused end })
    ui.art.animate = true
    return tools
end
