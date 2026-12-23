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

-- Resolve the unsnapped edges in UIParent units. Rounding each window's
-- height separately lets two stacked windows drift from an equal-height
-- neighbor. Snap the edges of the composed layout before taking differences.
local function WindowRect(win)
    local c, keys = M.config, D.KEYS[win.index]
    local scale = c[keys.Scale] / 100
    local width, height = c[keys.Width] * scale, D.WindowHeight(win) * scale
    local parent = D.AnchorParent(win.index)
    if not parent then return c[keys.X] * scale, c[keys.Y] * scale, width, height, scale end
    local anchor, gap = anchors[c[keys.AnchorSide]] or anchors[1], c[keys.AnchorGap] or 8
    local x, y, parentWidth, parentHeight = WindowRect(parent)
    local dx, dy = anchor[3], anchor[4]
    return x + dx * gap * scale + (dx > 0 and width or dx < 0 and -parentWidth or 0),
        y + dy * gap * scale + (dy > 0 and parentHeight or dy < 0 and -height or 0),
        width, height, scale, parent, anchor, gap
end

function D.WindowScreenPosition(win)
    local x, y, _, _, scale = WindowRect(win)
    return math.floor(x / scale + .5), math.floor(y / scale + .5)
end

local function Snap(value, pixel)
    return pixel and math.floor(value / pixel + .5) * pixel or value
end

function D.PlaceWindow(win)
    local c, keys, frame = M.config, D.KEYS[win.index], win.frame
    local x, y, width, height, scale, parent, anchor, gap = WindowRect(win)
    local pixel = S.PixelUnit()
    local right, bottom = Snap(x, pixel), Snap(y, pixel)
    frame:SetSize((right - Snap(x - width, pixel)) / scale, (Snap(y + height, pixel) - bottom) / scale)
    frame:ClearAllPoints()
    if parent then
        local dx, dy = anchor[3] * gap * scale, anchor[4] * gap * scale
        local edgeX, edgeY = dx > 0 and x - width or x, dy < 0 and y + height or y
        frame:SetPoint(anchor[1], parent.frame, anchor[2],
            (Snap(edgeX, pixel) - Snap(edgeX - dx, pixel)) / scale,
            (Snap(edgeY, pixel) - Snap(edgeY - dy, pixel)) / scale)
    else
        frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", right / scale, bottom / scale)
    end
    win.placedConfig, win.placedX, win.placedY = c, c[keys.X], c[keys.Y]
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
        target.shadowOpacity, target.shadowDistance = style.shadowOpacity, style.shadowDistance
        target.textAlpha = style.textAlpha
    end
end

function D.PaintSurface(texture, path, color, alpha)
    local r, g, b = S.RGB(color)
    if path then
        texture:SetTexture(path)
        texture:SetVertexColor(r, g, b, alpha / 100)
    else
        texture:SetVertexColor(1, 1, 1, 1)
        texture:SetColorTexture(r, g, b, alpha / 100)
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
    local texture = Separator(win.header, "separator", c.headerSeparator == true and c.headerVisible ~= false)
    if not texture then return end
    LineColor(texture, c)
    texture:SetPoint("BOTTOMLEFT", win.header, "BOTTOMLEFT", c.separatorInset, 0)
    texture:SetPoint("BOTTOMRIGHT", win.header, "BOTTOMRIGHT", -c.separatorInset, 0)
    texture:SetHeight(c.separatorSize)
end
