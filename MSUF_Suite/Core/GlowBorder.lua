local _, Suite = ...
-- Shared background painter for Suite-owned HUD regions. A custom texture
-- needs a mask where the original solid fill uses a sliced shape asset.
-- Clear both the mask and tint when a preview region is reused.
function Suite.HUDBackgroundPath(key)
    if key and key ~= "" then return Suite.ResolveTexture(key) end
end

function Suite.PaintHUDBackground(fill, path, r, g, b, alpha, shape)
    local mask = fill.hudBackgroundMask
    if path and shape or mask and mask.active then
        local state = Suite.Skin.MaskOwnedWindow(fill:GetParent(), mask, path and shape, fill)
        if state and not mask then
            state.mask:ClearAllPoints()
            state.mask:SetAllPoints(fill)
            fill.hudBackgroundMask = state
        end
        if shape and not (state and state.active) then path = nil end
    end
    if path then
        if fill.shaped then
            Suite.Skin.ShapeOwnedTexture(fill, nil)
            fill.shaped = nil
        end
        fill:SetTexture(path)
        fill:SetVertexColor(r, g, b, alpha)
        fill.hudTextured = true
        return
    end
    if fill.hudTextured then
        fill:SetVertexColor(1, 1, 1, 1)
        fill.hudTextured = nil
    end
    if shape or fill.shaped then
        fill.shaped = Suite.Skin.PaintPanelFill(fill, shape or false, fill.shaped, r, g, b, alpha)
    else
        fill:SetColorTexture(r, g, b, alpha)
    end
end

-- Direction bits are shared with the options pad. A surface pays for the
-- edges it has actually used. Color objects are rebuilt only on a style change.
local axes = { [1] = "HORIZONTAL", [2] = "HORIZONTAL", [4] = "VERTICAL", [8] = "VERTICAL" }
local bits = { 1, 2, 4, 8 }
local function Mask(tex, mask)
    if tex.surfaceMask == mask then return end
    if tex.surfaceMask then tex:RemoveMaskTexture(tex.surfaceMask) end
    if mask then tex:AddMaskTexture(mask) end
    tex.surfaceMask = mask
end

function Suite.ClipSurface(fill, state)
    local mask = state and state.active and state.mask or nil
    if fill.surfaceEdges then
        for _, tex in pairs(fill.surfaceEdges) do Mask(tex, mask) end
    end
    if fill.surfaceBorder then
        for i = 1, 4 do Mask(fill.surfaceBorder[i], mask) end
    end
    if fill.line then Mask(fill.line, mask) end
end

local function Gradient(host, fill, direction, tint, alpha)
    local edges = fill.surfaceEdges
    if not alpha or alpha <= 0 then
        if edges and fill.surfaceBits then
            for _, tex in pairs(edges) do tex:Hide() end
            fill.surfaceBits = nil
        end
        return
    end
    direction = direction or 8
    if fill.surfaceBits == direction and fill.surfaceTint == tint and fill.surfaceAlpha == alpha then return end
    if not edges then edges = {} fill.surfaceEdges = edges end
    local changed = fill.surfaceTint ~= tint or fill.surfaceAlpha ~= alpha
    if changed then
        local r, g, b = Suite.RGB(tint)
        fill.surfaceClear, fill.surfaceColor = CreateColor(r, g, b, 0), CreateColor(r, g, b, alpha)
        fill.surfaceTint, fill.surfaceAlpha = tint, alpha
    end
    for i = 1, 4 do
        local bit = bits[i]
        local edge = edges[bit]
        if direction % (bit * 2) >= bit then
            if not edge then
                edge = host:CreateTexture(nil, "BACKGROUND", nil, 2)
                edge:SetColorTexture(1, 1, 1, 1)
                edge:SetAllPoints(fill)
                edges[bit] = edge
            end
            local first, last = fill.surfaceClear, fill.surfaceColor
            if bit == 1 or bit == 8 then first, last = last, first end
            edge:SetGradient(axes[bit], first, last)
            edge:Show()
        elseif edge then edge:Hide() end
    end
    fill.surfaceBits = direction
end

function Suite.PaintSurfaceGradient(host, fill, c, opacity, mask)
    local strength = c.surfaceGradient or 0
    if strength == 0 and not fill.surfaceBits then return end
    Gradient(host, fill, c.surfaceDirection, c.surfaceTint or c.backgroundFadeColor, opacity * strength / 100)
    if mask or fill.surfaceClipped then
        Suite.ClipSurface(fill, mask)
        fill.surfaceClipped = mask ~= nil
    end
end

local points = { "TOPLEFT", "BOTTOMLEFT", "TOPLEFT", "TOPRIGHT" }
local ends = { "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
local function Border(host, fill, size, color)
    local border = fill.surfaceBorder
    if not border and size == 0 then return end
    if not border then border = {} fill.surfaceBorder = border end
    local r, g, b
    if size > 0 then r, g, b = Suite.RGB(color) end
    for i = 1, 4 do
        local edge = border[i]
        if not edge then
            edge = host:CreateTexture(nil, "BORDER")
            edge:SetPoint(points[i], fill, points[i])
            edge:SetPoint(ends[i], fill, ends[i])
            border[i] = edge
        end
        if size > 0 then
            if i <= 2 then edge:SetHeight(size) else edge:SetWidth(size) end
            edge:SetColorTexture(r, g, b, 1)
        end
        edge:SetShown(size > 0)
    end
end

-- Keep the native divider for a default style. Explicit lines and borders
-- stay independent of the content and of the heading background opacity.
function Suite.PaintHeadingEdges(host, fill, c, alpha, group, legacy)
    local prefix = group and "groupHeader" or "header"
    local strength = c[prefix .. "Gradient"] or 0
    local accent = c[prefix .. "AccentColor"]
    local tint = c[prefix .. "Tint"]
    local line = c[prefix .. "Line"] or 1
    local size = c[prefix .. "BorderSize"] or 0
    Gradient(host, fill, c[prefix .. "Direction"], tint and tint ~= "" and tint or accent, alpha * strength / 100)
    Border(host, fill, size, c[prefix .. "BorderColor"])
    local on = line >= 3 or line == 1 and legacy and alpha > 0
    if not on then
        if fill.line then fill.line:Hide() end
        return
    end
    if not fill.line then
        fill.line = host:CreateTexture(nil, "BORDER", nil, 1)
        fill.line:SetHeight(1)
    end
    local side = line == 3 and 1 or 2
    local y = side == 1 and -size or size
    fill.line:ClearAllPoints()
    fill.line:SetPoint(points[side], fill, points[side], size, y)
    fill.line:SetPoint(ends[side], fill, ends[side], -size, y)
    local r, g, b = Suite.RGB(accent)
    fill.line:SetColorTexture(r, g, b, line == 1 and alpha or 1)
    fill.line:Show()
end

function Suite.HideSurfaceEdges(fill)
    if fill.surfaceBits then Gradient(nil, fill) end
    if fill.line then fill.line:Hide() end
    if fill.surfaceBorder then Border(nil, fill, 0) end
end

function Suite.HeadingStyled(c, group)
    if group then
        return (c.groupHeaderOpacity or 0) > 0 or (c.groupHeaderLine or 1) >= 3 or (c.groupHeaderBorderSize or 0) > 0
    end
    return (c.headerOpacity or 0) > 0 or (c.headerLine or 1) >= 3 or (c.headerBorderSize or 0) > 0
end

function Suite.PaintTrackerHeading(host, c, shown)
    local band = host.suiteTrackerHeading
    if not shown or not Suite.HeadingStyled(c) then
        if band then band:Hide() Suite.HideSurfaceEdges(band) end
        return
    end
    if not band then
        band = host:CreateTexture(nil, "BACKGROUND", nil, 1)
        band:SetPoint("TOPLEFT")
        band:SetPoint("TOPRIGHT")
        host.suiteTrackerHeading = band
    end
    local alpha = c.headerOpacity / 100
    local r, g, b = Suite.RGB(c.headerColor)
    band:SetHeight(math.max(33, (c.titleSize or 18) + 16))
    Suite.PaintHUDBackground(band, Suite.HUDBackgroundPath(c.headerTexture), r, g, b, alpha)
    band:Show()
    Suite.PaintHeadingEdges(host, band, c, alpha, false, c.headerAccent)
end

-- The header is the top of the tracker, so only its outer corners follow
-- the panel shape. The preview canvas can include a floating quest item.
function Suite.ClipTrackerHeading(host, panel, shape)
    local band = host.suiteTrackerHeading
    if not band or not (shape or band.trackerMask) then return end
    local state = Suite.Skin.MaskOwnedWindow(host, band.trackerMask, shape, band)
    if state and band.maskPanel ~= panel then
        state.mask:ClearAllPoints()
        state.mask:SetAllPoints(panel)
        band.maskPanel = panel
    end
    band.trackerMask = state
    Suite.ClipSurface(band, state)
end

function Suite.PaintGroupHeading(host, fill, c)
    local r, g, b = Suite.RGB(c.groupHeaderColor)
    local alpha = c.groupHeaderOpacity / 100
    fill:SetColorTexture(r, g, b, alpha)
    fill:Show()
    Suite.PaintHeadingEdges(host, fill, c, alpha, true)
end

-- Keep the corners and the dark inner line at a constant size as panels
-- resize. The middle stays empty so a transparent host stays transparent.
local TEXTURE = "Interface\\AddOns\\MSUF_Suite\\Media\\GlowTrim.tga"
local U, V = { 0, 24/256, 232/256, 1 }, { 0, 24/64, 40/64, 1 }
local X, Y = { "LEFT", "LEFT", "RIGHT", "RIGHT" }, { "TOP", "TOP", "BOTTOM", "BOTTOM" }

local function Fit(owner, parent, box, small)
    local inset, reach = small and 5 or 7, small and 4 or 5
    local offset = { -reach, inset, -inset, reach }
    local edges = owner.glowEdges or {}
    local i = 0
    for y = 1, 3 do
        for x = 1, 3 do
            if x ~= 2 or y ~= 2 then
                i = i + 1
                local edge = edges[i]
                if not edge then
                    edge = parent:CreateTexture(nil, "OVERLAY", nil, 6)
                    edge:SetTexture(TEXTURE)
                    edge:SetTexCoord(U[x], U[x+1], V[y], V[y+1])
                    edges[i] = edge
                end
                edge:ClearAllPoints()
                edge:SetPoint("TOPLEFT", box, Y[y] .. X[x], offset[x], -offset[y])
                edge:SetPoint("BOTTOMRIGHT", box, Y[y+1] .. X[x+1], offset[x+1], -offset[y+1])
            end
        end
    end
    edges.box, owner.glowEdges = box, edges
    return edges
end

function Suite.PaintGlowBorder(owner, parent, box, enabled, small)
    local preset = Suite.DB and Suite.DB.suite and Suite.DB.suite.resetPreset
    local show = enabled and preset and preset.layout == "glow" or false
    local edges = owner.glowEdges
    if show and (not edges or edges.box ~= box) then edges = Fit(owner, parent, box, small) end
    if not edges or edges.shown == show then return end
    for i = 1, #edges do edges[i]:SetShown(show) end
    edges.shown = show
end
