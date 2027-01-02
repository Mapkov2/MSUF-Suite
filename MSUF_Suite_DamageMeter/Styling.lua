local _, P = ...
local NS, D, S = P.NS, P.DamageMeter, P.Suite
local M = D.M
local WHITE = "Interface\\Buttons\\WHITE8X8"
local SHAPE_ID, ROW_BORDER = "damageMeter", NS.DamageMeterRowBorder
-- Optional row accents use only public source fields. Clear recycled rows
-- when the source changes, or when the meter enters restricted combat.
function D.Emphasize(row, source, session, kind)
    local style = row.menuStyle or M.style
    local mine = style.markSelf and S.Public(source.isLocalPlayer) and source.isLocalPlayer == true or false
    if mine and not row.marker then
        local stripe = S.CreateTexture(row.bar, nil, "OVERLAY")
        stripe:SetPoint("TOPLEFT", row.bar, "TOPLEFT", 0, 0)
        stripe:SetPoint("BOTTOMLEFT", row.bar, "BOTTOMLEFT", 0, 0)
        stripe:SetWidth(3)
        stripe:SetColorTexture(1, 1, 1, .95)
        row.marker = stripe
    end
    if row.marked ~= mine and row.marker then row.marker:SetShown(mine) end
    row.marked = mine
    local amount, peak = source.totalAmount, session.maxAmount
    if style.valueHeat and kind ~= D.THREAT and kind ~= D.TYPE.Deaths and S.Finite(amount) and S.Finite(peak) and peak > 0 then
        local step = math.floor(math.max(0, math.min(1, amount / peak)) * 100)
        if row.heat ~= step or row.heatGen ~= M.styleGen or row.heatClass ~= row.class then
            D.ValueColor(row, math.min(1, 1.95 - .016 * step), math.min(1, .32 + .014 * step), .35)
            row.heat, row.heatGen, row.heatClass = step, M.styleGen, row.class
        end
    elseif row.heat then
        row.heat = nil
        D.RowColors(row, row.class)
    end
end

local FILES = {
    [2] = "Interface\\Tooltips\\UI-Tooltip-Border",
    [3] = "Interface\\DialogFrame\\UI-DialogBox-Border",
    [4] = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
}
local OUTLINE = { [2] = "OUTLINE", [3] = "THICKOUTLINE", [5] = "OUTLINE", [6] = "THICKOUTLINE" }
local SHADOW = { [1] = true, [5] = true, [6] = true }
local ROLES = { "names", "values", "header", "details", "timer" }
local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
local ADJACENT = { { 1, 3 }, { 1, 4 }, { 2, 3 }, { 2, 4 } }
-- Blizzard's common edge-file layout. Fixed UVs and native anchors stretch
-- the strips: no OnSizeChanged handler or reads of a secret bar-fill width.
local UV = {
    { .2578125, .9375, .3671875, .9375, .2578125, .0625, .3671875, .0625 },
    { .3828125, .9375, .4921875, .9375, .3828125, .0625, .4921875, .0625 },
    { .0078125, .0625, .0078125, .9375, .1171875, .0625, .1171875, .9375 },
    { .1328125, .0625, .1328125, .9375, .2421875, .0625, .2421875, .9375 },
}

local anchors = {
    { "TOPRIGHT", "BOTTOMRIGHT", 0, -1 }, { "BOTTOMRIGHT", "TOPRIGHT", 0, 1 },
    { "BOTTOMLEFT", "BOTTOMRIGHT", 1, 0 }, { "BOTTOMRIGHT", "BOTTOMLEFT", -1, 0 },
}

function D.WindowHeight(win)
    local rows, style = D.RaidRows(win), win.menuStyle or M.style
    local height = rows and (style.headerSpace + 2 + rows * style.barHeight + (rows - 1) * style.spacing)
        or (win.menuConfig or M.config)[D.KEYS[win.index].Height]
    return height, rows
end

local floor, max, min = math.floor, math.max, math.min
-- Explicit offsets can precede the next placement while the window is disabled.
local function Rescaled(rule, offset, from, to)
    return max(rule.min, min(rule.max, floor(offset * from / to + .5)))
end
local function RescaledOffsets(c, keys, previous, scale)
    local rules = S.catalog[M.id].rules
    return Rescaled(rules[keys.X], c[keys.X], previous, scale),
        Rescaled(rules[keys.Y], c[keys.Y], previous, scale)
end
function D.ApplyScale(win, c, keys, scale)
    local pending = win.pendingOffsetScale
    local previous = pending or win.cfgScale
    if win.placedConfig == c then D.RememberOffsetScale(win) end
    if scale ~= win.cfgScale then
        win.cfgScale = scale
        win.frame:SetScale(scale)
    end
    if not previous or previous == scale or win.placedConfig ~= c or win.zoomOffsetScale then return end
    local x, y = pending and win.pendingX or win.placedX, pending and win.pendingY or win.placedY
    if x == c[keys.X] and y == c[keys.Y] then
        c[keys.X], c[keys.Y] = RescaledOffsets(c, keys, previous, scale)
    end
end

-- Resolve the unsnapped edges in UIParent units. Rounding each window's
-- height separately lets two stacked windows drift from an equal-height
-- neighbor. Snap the edges of the composed layout before taking differences.
local function WindowRect(win)
    local c, keys = M.config, D.KEYS[win.index]
    local scale = c[keys.Scale] / 100
    local width, height = c[keys.Width] * scale, D.WindowHeight(win) * scale
    local parent = D.AnchorParent(win.index)
    if not parent then
        -- A zoom-only variant owns the scale but neither offset. Project the saved
        -- pair for layout only, so copies and the next patch still see its exact units.
        local base = win.zoomOffsetScale
        if base and base ~= scale then
            local x, y = RescaledOffsets(c, keys, base, scale)
            return x * scale, y * scale, width, height, scale
        end
        return c[keys.X] * scale, c[keys.Y] * scale, width, height, scale
    end
    local anchor, gap = anchors[c[keys.AnchorSide]] or anchors[1], c[keys.AnchorGap] or 8
    local x, y, parentWidth, parentHeight = WindowRect(parent)
    local dx, dy = anchor[3], anchor[4]
    return x + dx * gap * scale + (dx > 0 and width or dx < 0 and -parentWidth or 0),
        y + dy * gap * scale + (dy > 0 and parentHeight or dy < 0 and -height or 0),
        width, height, scale, parent, anchor, gap
end

-- Project inherited offsets for the map, keeping drag deltas in the saved pair's units.
function D.PreviewWindowOffsets(index, c, keys, scale)
    local live, base = D.windows[index]
    if live and live.placedConfig == M.config then
        base = live.zoomOffsetScale
    else
        -- Before first placement, resolve the saved pair's unit just as PlaceWindow will.
        local variants = NS.ProfileVariants
        if not variants or not variants.InitialMeterScale or variants.IsRecording() then return end
        local explicit
        base, explicit = variants.InitialMeterScale(keys, M.config[keys.Scale] / 100)
        if explicit then return end
    end
    if not base or base == scale then return end
    if c ~= M.config and (c[keys.X] ~= M.config[keys.X] or c[keys.Y] ~= M.config[keys.Y]) then return end
    local x, y = RescaledOffsets(c, keys, base, scale)
    return x, y, base
end

function D.WindowScreenPosition(win)
    local x, y, _, _, scale = WindowRect(win)
    return math.floor(x / scale + .5), math.floor(y / scale + .5)
end

local function Snap(value, pixel)
    return pixel and math.floor(value / pixel + .5) * pixel or value
end

-- A variant can consume a dormant window's offsets before its base is restored.
-- Save the unit on the first change, independently of the already overlaid zoom.
function D.RememberOffsetScale(win)
    if win.recordedOffsetScale == nil and NS.ProfileVariants and NS.ProfileVariants.IsRecording() then
        win.recordedOffsetScale = win.pendingOffsetScale or win.cfgScale
    end
end

-- Bind the unit to its pair. Core can replace that pair again before the next placement.
local function PendingPosition(win, scale, x, y)
    win.pendingOffsetScale, win.pendingX, win.pendingY = scale, x, y
end

local function WriteOffsetScale(win, keys, config, values)
    local scale = (values[keys.Scale] or config[keys.Scale]) / 100
    local x, y = values[keys.X] or config[keys.X], values[keys.Y] or config[keys.Y]
    if not win.pendingOffsetScale and scale == win.cfgScale and x == win.placedX and y == win.placedY then return end
    D.RememberOffsetScale(win)
    PendingPosition(win, scale, x, y)
end

-- Core has already replaced the previous overlay. The original unit follows
-- inherited offsets across zoom changes, even when the frame stays hidden.
function M:ApplyVariantOffsets(source, entry)
    local c = self.config
    for i = 1, D.MAX do
        local win, keys = D.windows[i], D.KEYS[i]
        if win and win.placedConfig == c then
            local base = win.variantBaseScale or win.zoomOffsetScale
            local explicit, zoom
            if source then explicit, zoom = source(entry, keys.X, keys.Y, keys.Scale) end
            if zoom then
                win.zoomOffsetScale = base or win.pendingOffsetScale or win.cfgScale
                win.variantBaseScale = nil
            else
                if win.zoomOffsetScale then win.zoomOffsetScale = nil end
                -- Recording temporarily lifts the live overlay. Its own restore is separate.
                if base and (entry or not explicit) then
                    PendingPosition(win, base, c[keys.X], c[keys.Y])
                    win.variantBaseScale = nil
                end
                if explicit then
                    if not entry then win.variantBaseScale = base or win.pendingOffsetScale or win.cfgScale end
                    WriteOffsetScale(win, keys, c, c)
                end
            end
        end
    end
end

function M:BeforeSettingsWrite(config, values, restoring, bundle)
    local all, byIndex = restoring or bundle, D.KEYS
    for i = 1, D.MAX do
        local keys = byIndex[i]
        local offset = values[keys.X] or values[keys.Y]
        local win = (all or offset) and D.windows[i]
        if win and win.placedConfig == config then
            if restoring then
                local scale
                if bundle then
                    -- The rejected batch may have created or first bound this frame.
                    scale = bundle[keys.Scale] or values[keys.Scale] / 100
                else
                    -- A displayed base was already placed at its saved zoom. Hidden windows can still owe a conversion.
                    if not values.enabled or i > (values.windowCount or 0) then
                        scale = win.recordedOffsetScale
                        if scale == nil then scale = win.pendingOffsetScale or win.cfgScale end
                    end
                    scale = scale or values[keys.Scale] and values[keys.Scale] / 100
                    win.recordedOffsetScale = nil
                end
                PendingPosition(win, scale, values[keys.X], values[keys.Y])
            else
                if bundle then bundle[keys.Scale] = win.zoomOffsetScale or win.pendingOffsetScale or win.cfgScale end
                if offset then WriteOffsetScale(win, keys, config, values) end
            end
        end
    end
end

-- The map owns the attachment. Never replace the window's saved screen
-- offsets or its other-meter anchor when the map takes it over.
local mapEdges = {
    { "TOPRIGHT", "TOPLEFT", "LEFT", -1, 0, "RIGHT" },
    { "TOPRIGHT", "BOTTOMRIGHT", "BOTTOM", 0, -1, "TOP" },
    { "TOPLEFT", "TOPRIGHT", "RIGHT", 1, 0, "LEFT" },
    { "BOTTOMRIGHT", "TOPRIGHT", "TOP", 0, 1, "BOTTOM" },
}
-- The tab stays on the map. Moving the meter parallel to the edge or
-- farther out must not cover the tab, even on a scaled window.
local function MapOffsets(side, x, y, bounds)
    if bounds and bounds.mapMinX then
        x = math.max(bounds.mapMinX, math.min(bounds.mapMaxX, x))
        y = math.max(bounds.mapMinY, math.min(bounds.mapMaxY, y))
    end
    if side == 1 then x = math.min(0, x)
    elseif side == 2 then y = math.min(0, y)
    elseif side == 3 then x = math.max(0, x)
    else y = math.max(0, y) end
    return x, y
end

-- Capture the visible origin after a side flip or a screen clamp. Keep the
-- stored pair untouched in the history snapshot, including on cancel.
function D.CaptureMapPosition(win, keys, origin)
    local dock, side = S.MinimapDock, M.mapSide
    local map, scale = dock.Anchor(), win.cfgScale
    local right, bottom = map:GetRight(), (side == 2 and dock.footer or map):GetBottom()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if S.Finite(right) and S.Finite(bottom) and S.Finite(sw) and S.Finite(sh) then
        local width, height = win.frame:GetWidth() * scale, win.frame:GetHeight() * scale
        local gap = side == 2 and dock.footer and math.max(13, dock.gap) or dock.gap
        local left = right - width
        local top = bottom + map:GetHeight()
        if side == 1 then left = left - map:GetWidth() - gap
        elseif side == 2 then top = bottom - gap
        elseif side == 3 then left = right + gap
        else top = top + gap + height end
        origin.mapMinX, origin.mapMaxX = -left, sw - width - left
        origin.mapMinY, origin.mapMaxY = height - top, sh - top
    end
    origin.mapSide = side
    origin[keys.X], origin[keys.Y] = MapOffsets(side, win.mapPointX, win.mapPointY, origin)
end

local function AnchorToMap(win, scale, x, y)
    local dock, side = S.MinimapDock, M.mapSide
    local edge = mapEdges[side]
    local target = side == 2 and dock.footer or dock.Anchor()
    local gap = side == 2 and dock.footer and math.max(13, dock.gap) or dock.gap
    win.frame:SetPoint(edge[1], target, edge[2], (edge[4] * gap + x) / scale, (edge[5] * gap + y) / scale)
    win.mapPointX, win.mapPointY = x, y
end

-- The previous meter's free position can be exactly on the dock. Extend
-- an untouched dock past occupied slots without editing any free window.
local function FreeDockPoint(win, side, gap, left, bottom, width, height, sw, sh)
    local x, y = left, bottom
    for pass = 1, M.config.windowCount - 1 do
        local moved = false
        for i = 1, M.config.windowCount do
            local other = D.windows[i]
            if other and other ~= win and not D.AnchorParent(i) then
                local r, b, w, h = WindowRect(other)
                r, b = max(w, min(sw, sw + r)), max(0, min(sh - h, b))
                if x < r and x + width > r - w and y < b + h and y + height > b then
                    if side == 1 then x = r - w - gap - width
                    elseif side == 2 then y = b - gap - height
                    elseif side == 3 then x = r + gap
                    else y = b + h + gap end
                    moved = true
                end
            end
        end
        if not moved then break end
    end
    if x < 0 or y < 0 or x + width > sw or y + height > sh then return 0, 0 end
    return x - left, y - bottom
end

local function PlaceOnMap(win, width, height, scale)
    local dock = S.MinimapDock
    local map, side, gap = dock.Anchor(), dock.side, dock.gap
    local tail = dock.footer or map
    -- Reserve the whole tab between a clickable data bar and the meter.
    local below = tail ~= map and math.max(13, gap) or gap
    -- At a screen edge clamping alone would cover the map. Prefer the
    -- opposite edge if the requested side has no room for this window.
    local right, bottom = map:GetRight(), map:GetBottom()
    local keys = D.KEYS[win.index]
    local x, y = M.config[keys.MapX], M.config[keys.MapY]
    local w, h = map:GetWidth(), map:GetHeight()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if S.Finite(right) and S.Finite(bottom) and S.Finite(w) and S.Finite(h) and S.Finite(sw) and S.Finite(sh) then
        local left, top = right - w, sh - bottom - h
        if tail ~= map then
            local edge = tail:GetBottom()
            if S.Finite(edge) then bottom = edge end
        end
        if side == 1 and left < width + gap and sw - right >= width + gap then side = 3
        elseif side == 3 and sw - right < width + gap and left >= width + gap then side = 1
        elseif side == 2 and bottom < height + below and top >= height + gap then side = 4
        elseif side == 4 and top < height + gap and bottom >= height + below then side = 2 end
        if x == 0 and y == 0 and M.config.windowCount > 1 then
            local l, b = right - width, sh - top - height
            if side == 1 then l = left - gap - width
            elseif side == 2 then b = bottom - below - height
            elseif side == 3 then l = right + gap
            else b = sh - top + gap end
            x, y = FreeDockPoint(win, side, gap, l, b, width, height, sw, sh)
        end
    end
    local edge = mapEdges[side]
    local target = side == 2 and tail or map
    if side == 2 then gap = below end
    M.mapBelow, M.mapWindow, M.mapSide = side == 2, win, side
    AnchorToMap(win, scale, MapOffsets(side, x, y))
    local tab = M.mapTab
    tab:SetFrameLevel(map:GetFrameLevel() + 16)
    tab:ClearAllPoints()
    tab:SetSize(edge[4] == 0 and 34 or 13, edge[5] == 0 and 34 or 13)
    local distance = math.min(gap - 13, 0)
    tab:SetPoint(edge[6], target, edge[3], edge[4] * distance, edge[5] * distance)
end

function D.PlaceWindow(win, journal)
    local c, keys, frame = M.config, D.KEYS[win.index], win.frame
    if win.placedConfig ~= c then
        win.variantBaseScale, win.recordedOffsetScale, win.zoomOffsetScale = nil, nil, nil
        local variants = NS.ProfileVariants
        if variants and variants.IsRecording() then
            win.recordedOffsetScale = false
        elseif variants and variants.InitialMeterScale and journal ~= false then
            local target = c[keys.Scale] / 100
            local base, explicit
            base, explicit, journal = variants.InitialMeterScale(keys, target, journal)
            if explicit then win.variantBaseScale = base
            elseif base then win.zoomOffsetScale = base end
        end
    end
    local x, y, width, height, scale, parent, anchor, gap = WindowRect(win)
    local pixel = S.PixelUnit()
    local right, bottom = Snap(x, pixel), Snap(y, pixel)
    frame:SetSize((right - Snap(x - width, pixel)) / scale, (Snap(y + height, pixel) - bottom) / scale)
    frame:ClearAllPoints()
    if win.index == M.mapIndex then
        PlaceOnMap(win, width, height, scale)
    elseif parent then
        local dx, dy = anchor[3] * gap * scale, anchor[4] * gap * scale
        local edgeX, edgeY = dx > 0 and x - width or x, dy < 0 and y + height or y
        frame:SetPoint(anchor[1], parent.frame, anchor[2],
            (Snap(edgeX, pixel) - Snap(edgeX - dx, pixel)) / scale,
            (Snap(edgeY, pixel) - Snap(edgeY - dy, pixel)) / scale)
    else
        right, bottom = right / scale, bottom / scale
        frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", right, bottom)
    end
    -- Keep the actual snapped point separately from the exact profile pair.
    -- A parent-relative drag already captures its own screen origin.
    if not parent and win.index ~= M.mapIndex and win.zoomOffsetScale and win.zoomOffsetScale ~= scale then
        win.zoomPointX, win.zoomPointY = right, bottom
    elseif win.zoomPointX then
        win.zoomPointX, win.zoomPointY = nil, nil
    end
    win.placedConfig, win.placedX, win.placedY = c, c[keys.X], c[keys.Y]
    if win.pendingOffsetScale then win.pendingOffsetScale, win.pendingX, win.pendingY = nil, nil, nil end
    return journal
end

-- Both inputs report frame units. Preserve the exact stored value on an
-- unchanged axis, even if its projected point needed a second, pixel-grid rounding.
function D.StoredWindowPosition(win, keys, x, y)
    local base, scale = win.zoomOffsetScale, win.cfgScale
    if not base or base == scale then return floor(x + .5), floor(y + .5) end
    local oldX, oldY = win.zoomPointX, win.zoomPointY
    local c = M.config
    return oldX and floor(x + .5) == floor(oldX + .5) and c[keys.X] or floor(x * scale / base + .5),
        oldY and floor(y + .5) == floor(oldY + .5) and c[keys.Y] or floor(y * scale / base + .5)
end

function D.MoveWindow(win, keys, x, y, request)
    local origin = request.state.origin
    local side = win.index == M.mapIndex and M.mapSide or nil
    if (origin and origin.mapSide) ~= side then return false end
    if side then
        -- Edit Mode deltas are in UIParent units. Apply the window scale
        -- exactly once, at the anchor, and never write during a preview.
        local px, py = origin[keys.X] + (request.deltaX or 0), origin[keys.Y] + (request.deltaY or 0)
        local dx, dy = MapOffsets(side, px, py, origin)
        local blocked = math.abs(px - dx) > .5 or math.abs(py - dy) > .5
        if request.phase == "commit" then
            -- A grouped follower receives the leader's full delta even if
            -- the last preview was blocked. Keep its last accepted point.
            if blocked and request.centerX then dx, dy = win.mapPointX, win.mapPointY end
            return S.CommitEditPosition(M.id, { [keys.MapX] = dx, [keys.MapY] = dy })
        end
        -- The host draws its selection at the requested center. Decline
        -- blocked steps so the outline cannot outrun the real frame.
        if blocked then return false end
        win.frame:ClearAllPoints()
        AnchorToMap(win, win.cfgScale, dx, dy)
        return true
    end
    if (request.deltaX or 0) == 0 and (request.deltaY or 0) == 0 and D.AnchorParent(win.index) then
        D.PlaceWindow(win)
        return true
    end
    if not win.zoomOffsetScale or win.zoomOffsetScale == win.cfgScale then return end
    -- Edit Mode adds a frame-space delta to the saved origin. Apply that
    -- same delta to the displayed point, leaving the undo snapshot intact.
    if win.zoomPointX then
        local origin = request.state.origin or request.state.values
        x, y = win.zoomPointX + (x - origin[keys.X]), win.zoomPointY + (y - origin[keys.Y])
    end
    if request.phase == "commit" then
        x, y = D.StoredWindowPosition(win, keys, x, y)
        return S.CommitEditPosition(M.id, { [keys.X] = x, [keys.Y] = y, [keys.AnchorWindow] = 1 })
    end
    if win.zoomPointX then
        win.frame:ClearAllPoints()
        win.frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", x, y)
        return true
    end
end

-- Another row count repaints from the cache.
function D.SetCapacity(win, capacity)
    win.capacity = capacity
    if not win.shown then return end
    if win.bd.open then D.RenderBreakdown(win) else D.Render(win) end
end

-- A drag that saved nothing: the window goes back to its settings, and so does the row count of a resize.
function D.RestoreWindow(win)
    D.PlaceWindow(win)
    local capacity = D.Capacity((D.WindowHeight(win)))
    if capacity ~= win.capacity then D.SetCapacity(win, capacity) end
end

function D.PlaceWindows()
    for index = 1, M.config.windowCount do
        local win = D.windows[index]
        if win and not win.moving and not win.sizing then D.PlaceWindow(win) end
    end
end

local function BorderSpec(c, prefix, size, color)
    local r, g, b = S.RGB(c[color])
    return { style = c[prefix .. "Style"] or 1, size = c[size], r = r, g = g, b = b,
        alpha = (c[prefix .. "Alpha"] or 100) / 100, gap = c[prefix .. "Gap"] or 0,
        c[prefix .. "Top"] ~= false, c[prefix .. "Bottom"] ~= false,
        c[prefix .. "Left"] ~= false, c[prefix .. "Right"] ~= false }
end

-- STYLE > Shapes (Core/Shape.lua target "damageMeter"): the window, its header and the timer are panels, the rows'
-- bars and tracks bars, the row icons icons; square (nil materials) keeps today's art. Materials are shared and
-- immutable: each window, row and timer repaints only when its material changed, so a refresh with the same shape
-- makes no shape client call and the rows' value updates never come here.
local function BuildShapeStyle(style, c)
    local Shape, ShapeArt = NS.Shape, NS.ShapeArt
    local family = Shape.Family(SHAPE_ID, c ~= M.config and c.uiShape)
    local size, lean = Shape.Strength(family), Shape.Lean(SHAPE_ID)
    style.shapeRevision, style.shapeFamily, style.shapeLean = Shape.Revision(), family, lean
    style.windowShape = NS.Skin.GetWindowShape(family, size, lean)
    style.barShape = ShapeArt.BarMaterial(family, size, lean, true)
    style.iconShape = ShapeArt.IconShape(family, lean, size)
end

function D.BuildDecorationStyle(style, c)
    BuildShapeStyle(style, c)
    style.headerClock = c.combatTime and c.headerTimer and c.headerVisible ~= false
    style.headerSpace = c.headerVisible ~= false and not c.headerOutside and c.headerHeight or 0
    style.windowBorder = BorderSpec(c, "border", "borderSize", "borderColor")
    style.rowBorder = BorderSpec(c, "rowBorder", "rowBorderSize", "rowBorderColor")
    style.iconBorder = c.iconBorderCustom and BorderSpec(c, "iconBorder", "iconBorderSize", "iconBorderColor") or style.rowBorder
    style.bgTexture = c.bgTextured and S.ResolveTexture(c.bgTexture, WHITE) or nil
    style.headerTexture = c.headerTextured and S.ResolveTexture(c.headerTexture, WHITE) or nil
    style.fonts = style.fonts or {}
    for _, role in ipairs(ROLES) do
        local target = style.fonts[role] or {}
        style.fonts[role] = target
        local custom = c[role .. "FontCustom"]
        if custom then target.font = S.ResolveFont(c[role .. "Font"]) else target.font = style.font end
        target.outline = custom and (OUTLINE[c[role .. "Outline"]] or "") or style.outline
        target.rendering = custom and c[role .. "Rendering"] or style.rendering
        target.shadow = custom and SHADOW[c[role .. "Outline"]] == true or not custom and style.shadow
        target.shadow = target.shadow and target.rendering ~= P.NS.FontRendering.SLUG
        local opacity = custom and c[role .. "ShadowOpacity"] or 0
        local distance = custom and c[role .. "ShadowDistance"] or 1
        target.shadowOpacity = opacity > 0 and opacity or style.shadowOpacity
        target.shadowDistance = distance > 1 and distance - 1 or style.shadowDistance
        target.textAlpha = style.textAlpha
    end
end

function D.PaintSurface(texture, path, color, alpha)
    if not alpha or alpha <= 0 then
        texture:Hide()
        return
    end
    texture:Show()
    local r, g, b = S.RGB(color)
    if path then
        texture:SetTexture(path)
        texture:SetVertexColor(r, g, b, alpha / 100)
    else
        texture:SetVertexColor(1, 1, 1, 1)
        texture:SetColorTexture(r, g, b, alpha / 100)
    end
end

function D.SetHeaderButtonVisualsShown(button, shown)
    if button.iconScale then button.icon:SetShown(shown) end
    if button.label then button.label:SetShown(shown) end
    if button.bars then
        for i = 1, #button.bars do button.bars[i]:SetShown(shown) end
    end
end

function D.StyleHeadingEdges(win, c)
    local active = (c.headerGradient or 0) > 0 or (c.headerLine or 1) >= 3 or (c.headerBorderSize or 0) > 0
    if active or win.headerStyled then
        win.headerStyled = active
        NS.PaintHeadingEdges(win.header, win.headerBg, c, c.headerAlpha / 100)
        NS.ClipSurface(win.headerBg, win.headerShape and win.headerMask or win.bodyMask)
    end
end

function D.SyncFadedHeaderChrome(win, c, faded)
    win.headerBg:SetShown(not faded and (c.headerAlpha or 0) > 0)
    if win.headerStyled then
        if faded then NS.HideSurfaceEdges(win.headerBg)
        else NS.PaintHeadingEdges(win.header, win.headerBg, c, c.headerAlpha / 100) end
    end
    win.title:SetShown(not faded and c.showTitle ~= false)
    win.timer:SetShown(not faded)
    if win.header.separator then
        win.header.separator:SetShown(not faded and c.headerSeparator == true and (c.headerLine or 1) == 1 and c.headerVisible ~= false)
    end
end

local function MaterialPieces(owner)
    if owner.materialEdges then return owner.materialEdges end
    local pieces = {}
    for i = 1, 8 do pieces[i] = S.CreateTexture(owner, nil, "OVERLAY") end
    owner.materialEdges = pieces
    return pieces
end

local function MaterialEdge(texture, box, index, size)
    texture:ClearAllPoints()
    if index <= 2 then
        local point = index == 1 and "TOP" or "BOTTOM"
        texture:SetPoint(point .. "LEFT", box, point .. "LEFT", size, 0)
        texture:SetPoint(point .. "RIGHT", box, point .. "RIGHT", -size, 0)
        texture:SetHeight(size)
    else
        local point = index == 3 and "LEFT" or "RIGHT"
        texture:SetPoint("TOP" .. point, box, "TOP" .. point, 0, -size)
        texture:SetPoint("BOTTOM" .. point, box, "BOTTOM" .. point, 0, size)
        texture:SetWidth(size)
    end
    texture:SetTexCoord(unpack(UV[index]))
end

function D.PaintBorder(owner, edges, box, spec)
    local path = FILES[spec.style]
    local pieces = owner.materialEdges
    if not path or spec.size <= 0 then
        if pieces then for _, texture in ipairs(pieces) do texture:Hide() end end
        S.PlaceEdges(edges, box, spec.size, spec.r, spec.g, spec.b, spec.alpha)
        for i = 1, 4 do if not spec[i] then edges[i]:Hide() end end
        return
    end
    for _, texture in ipairs(edges) do texture:Hide() end
    pieces = MaterialPieces(owner)
    for i, texture in ipairs(pieces) do
        texture:SetTexture(path)
        texture:SetVertexColor(spec.r, spec.g, spec.b, spec.alpha)
        local visible
        if i <= 4 then
            MaterialEdge(texture, box, i, spec.size)
            visible = spec[i]
        else
            local corner = i - 4
            texture:ClearAllPoints()
            texture:SetPoint(CORNERS[corner], box, CORNERS[corner], 0, 0)
            texture:SetSize(spec.size, spec.size)
            texture:SetTexCoord((corner + 3) / 8 + .0078125, (corner + 4) / 8 - .0078125, .0625, .9375)
            visible = spec[ADJACENT[corner][1]] and spec[ADJACENT[corner][2]]
        end
        texture:SetShown(visible)
    end
end

function D.ShapeTip(tip, style)
    local shape = style.windowShape
    if tip.shape == shape then return end
    tip.bodyMask = NS.Skin.MaskOwnedWindow(tip, tip.bodyMask, shape, tip.bg)
    if not shape or tip.bodyMask and tip.bodyMask.active then tip.shape = shape end
end

-- The window's shape: one mask over the body and, with the header inside, the header too; a header above the
-- window is a strip with the control shape of its height. A refused mask keeps the square look until the next pass.
function D.ShapeWindow(win)
    local c, style, skin = win.menuConfig or M.config, win.menuStyle or M.style, NS.Skin
    local shape = style.windowShape
    local strip = shape and c.headerVisible ~= false and c.headerOutside
        and skin.GetOwnedControlGeometry(c.headerHeight, style.shapeFamily, style.shapeLean) or nil
    if win.shape == shape and win.headerShape == strip then return end
    win.bodyMask = skin.MaskOwnedWindow(win.frame, win.bodyMask, nil)
    win.headerMask = skin.MaskOwnedWindow(win.header, win.headerMask, nil)
    if shape then
        win.bodyMask = skin.MaskOwnedWindow(win.frame, win.bodyMask, shape, win.bg, not strip and win.headerBg or nil)
    end
    if strip then win.headerMask = skin.MaskOwnedWindow(win.header, win.headerMask, strip, win.headerBg) end
    if (not shape or win.bodyMask and win.bodyMask.active) and (not strip or win.headerMask and win.headerMask.active) then
        win.shape, win.headerShape = shape, strip
    end
end

-- A shaped window draws a plain border as an outline of its shape (true) instead of D.PaintBorder's straight
-- strips; the Blizzard border looks keep their art.
function D.ShapeBorder(win, spec)
    local shape = (win.menuStyle or M.style).windowShape
    -- A closed ring cannot omit a side. The Skins painter supports nine
    -- nested two-unit rings. Keep straight strips for thicker borders.
    if not shape or spec.size <= 0 or FILES[spec.style] or spec.size > 10
        or not (spec[1] and spec[2] and spec[3] and spec[4]) then
        if win.outlined then win.outline:Hide() end
        win.outlined = nil
        return false
    end
    local o = win.outlined
    if o and o.shape == shape and o.size == spec.size and o.r == spec.r and o.g == spec.g and o.b == spec.b
        and o.alpha == spec.alpha then return true end
    for _, texture in ipairs(win.edges) do texture:Hide() end
    for _, texture in ipairs(win.border.materialEdges or {}) do texture:Hide() end
    win.outline = NS.Skin.PaintRoundedWindowOutline(win.frame, win.outline, spec.size, spec.r, spec.g, spec.b, spec.alpha,
        nil, win.border:GetFrameLevel(), true, true, shape)
    -- The outer box tracks area and gap even on a memo hit. Its parent
    -- stays the window because borderBox itself is a hidden texture.
    if win.outline then
        win.outline:ClearAllPoints()
        win.outline:SetAllPoints(win.borderBox)
    end
    win.outlined = { shape = shape, size = spec.size, r = spec.r, g = spec.g, b = spec.b, alpha = spec.alpha }
    return true
end

-- The gloss reflections (GlossMaterial.Bar, painted before this) lie over the fill: while the bar is shaped they
-- take its fill mask too, and give it back when it turns square. A row that never showed a gloss skips this.
local function MaskGloss(row)
    if not (row.glossActive or row.glossMask) then return end
    local upper, lower = NS.GlossMaterial.BarRegions(row.bar)
    local mask, old = upper and NS.ShapeArt.BarFillMask(row.bar) or nil, row.glossMask
    if mask == old then return end
    if old then
        upper:RemoveMaskTexture(old)
        if lower then lower:RemoveMaskTexture(old) end
    end
    if mask then
        upper:AddMaskTexture(mask)
        if lower then lower:AddMaskTexture(mask) end
    end
    row.glossMask = mask
end

-- From D.StyleRowSurfaces, before the row border: the bar, its track and gloss take the bar shape and the icon the
-- icon shape. A shaped bar draws a plain row border with its rim; row.rimBorder tells StyleRowBorder to skip the
-- strips.
function D.ShapeRow(row)
    local style, bar = row.menuStyle or M.style, row.bar
    NS.ShapeArt.ShapeBar(bar, style.barShape, bar:GetStatusBarTexture(), row.track)
    MaskGloss(row)
    local rim = style.barShape and NS.ShapeArt.BarRim(bar)
    local spec = style.rowBorder
    local rimmed = rim and (row.menuConfig or M.config).rowBorderMode ~= ROW_BORDER.NONE and spec.size > 0 and not FILES[spec.style] or nil
    if rim and row.rimBorder ~= rimmed then rim:SetShown(rimmed == true) end
    if rimmed and (row.rimR ~= spec.r or row.rimG ~= spec.g or row.rimB ~= spec.b or row.rimA ~= spec.alpha) then
        rim:SetVertexColor(spec.r, spec.g, spec.b, spec.alpha)
        row.rimR, row.rimG, row.rimB, row.rimA = spec.r, spec.g, spec.b, spec.alpha
    end
    row.rimBorder = rimmed
    local icon = style.iconShape
    if row.iconShape ~= icon then
        NS.HostBridge.ApplyIconShape(row.iconHost or row, icon or NS.IconShapeIds[1], row.icon, nil, row.icon)
        row.iconShape = icon
    end
end

local function Separator(owner, key, enabled, parent)
    local texture = owner[key]
    if enabled and not texture then
        texture = S.CreateTexture(parent or owner, nil, "OVERLAY")
        owner[key] = texture
    end
    if texture then texture:SetShown(enabled) end
    return texture
end

local function LineColor(texture, c)
    local r, g, b = S.RGB(c.separatorColor)
    texture:SetColorTexture(r, g, b, c.separatorAlpha / 100)
    texture:ClearAllPoints()
end

function D.StyleRowSeparators(row, hasIcon)
    local c = row.menuConfig or M.config
    local texture = Separator(row, "rowSeparator", c.rowSeparators == true, row.bar)
    if texture then
        LineColor(texture, c)
        texture:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", c.separatorInset, -c.barSpacing / 2)
        texture:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -c.separatorInset, -c.barSpacing / 2)
        texture:SetHeight(c.separatorSize)
    end
    texture = Separator(row, "iconSeparator", c.iconSeparator == true and hasIcon, row.bar)
    if texture then
        LineColor(texture, c)
        local inset = math.min(c.separatorInset, (row:GetHeight() - 1) / 2)
        texture:SetPoint("TOPLEFT", row.bar, "TOPLEFT", -1, -inset)
        texture:SetPoint("BOTTOMLEFT", row.bar, "BOTTOMLEFT", -1, inset)
        texture:SetWidth(c.separatorSize)
    end
end

function D.StyleHeaderSeparator(win)
    local c = win.menuConfig or M.config
    local texture = Separator(win.header, "separator", c.headerSeparator == true and (c.headerLine or 1) == 1 and c.headerVisible ~= false)
    if not texture then return end
    LineColor(texture, c)
    texture:SetPoint("BOTTOMLEFT", win.header, "BOTTOMLEFT", c.separatorInset, 0)
    texture:SetPoint("BOTTOMRIGHT", win.header, "BOTTOMRIGHT", -c.separatorInset, 0)
    texture:SetHeight(c.separatorSize)
end
