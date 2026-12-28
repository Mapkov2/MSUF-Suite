local _, P = ...
local Suite, S = P.Suite, P.S
local SQUARE_MASK = "Interface\\ChatFrame\\ChatFrameBackground"
local FALLBACK_ART = "Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\PreviewBackgrounds\\silvermoon.png"
-- Alpha share of the three shadow rings, inner to outer.
local SHADOW_STRENGTH = { 0.45, 0.25, 0.12 }
-- Usual crop width in source pixels. Use the sample background if the
-- player is too close to the map edge for even a 64-pixel crop.
local TERRAIN_SPAN = 384
local MIN_TERRAIN_RADIUS = 32

-- Secret-safe reader from MSUF_Suite (always loaded, also without the runtime).
local Public = Suite.Public

local function Texture(parent, layer, sub)
    return parent:CreateTexture(nil, layer, nil, sub)
end

local function EdgeSet(parent, layer, sub)
    local out = {}
    for i = 1, 4 do out[i] = Texture(parent, layer, sub) end
    return out
end

-- Four bars framing `map` from `inner` to `outer` pixels outside its edge.
local function PaintEdges(edges, map, inner, outer, r, g, b, alpha, shown)
    local band = outer - inner
    local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
    top:ClearAllPoints()
    top:SetPoint("BOTTOMLEFT", map, "TOPLEFT", -outer, inner)
    top:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", outer, inner)
    top:SetHeight(band)
    bottom:ClearAllPoints()
    bottom:SetPoint("TOPLEFT", map, "BOTTOMLEFT", -outer, -inner)
    bottom:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", outer, -inner)
    bottom:SetHeight(band)
    left:ClearAllPoints()
    left:SetPoint("TOPRIGHT", map, "TOPLEFT", -inner, inner)
    left:SetPoint("BOTTOMRIGHT", map, "BOTTOMLEFT", -inner, -inner)
    left:SetWidth(band)
    right:ClearAllPoints()
    right:SetPoint("TOPLEFT", map, "TOPRIGHT", inner, inner)
    right:SetPoint("BOTTOMLEFT", map, "BOTTOMRIGHT", inner, -inner)
    right:SetWidth(band)
    local visible = shown and band > 0 and alpha > 0
    for i = 1, 4 do
        edges[i]:SetColorTexture(r, g, b, alpha)
        edges[i]:SetShown(visible)
    end
end

local function PositiveNumber(value)
    return Public(value) and type(value) == "number" and value > 0
end

local function UnitInterval(value)
    return Public(value) and type(value) == "number" and value >= 0 and value <= 1
end

-- Blizzard's world-map tile closest to the player gives the static canvas real
-- zone artwork. No second Minimap widget, reparenting or continuous map query.
-- The C_Map calls take plain arguments ("player" and a validated map ID) and
-- report missing data through nil or empty returns, which are checked below.
local function ReadTerrain()
    local api = C_Map
    local mapID = api.GetBestMapForUnit("player")
    if not PositiveNumber(mapID) then return nil end
    local layers = api.GetMapArtLayers(mapID)
    if not Public(layers) or type(layers) ~= "table" then return nil end
    local layer = layers[1]
    if not Public(layer) or type(layer) ~= "table" then return nil end
    local layerWidth, layerHeight = layer.layerWidth, layer.layerHeight
    local tileWidth, tileHeight = layer.tileWidth, layer.tileHeight
    if not (PositiveNumber(layerWidth) and PositiveNumber(layerHeight)
        and PositiveNumber(tileWidth) and PositiveNumber(tileHeight)) then
        return nil
    end
    local files = api.GetMapArtLayerTextures(mapID, 1)
    if not Public(files) or type(files) ~= "table" then return nil end
    -- nil where the map has no player position (instances).
    local position = api.GetPlayerMapPosition(mapID, "player")
    if not Public(position) or not position then return nil end
    local u, v = position:GetXY()
    if not (UnitInterval(u) and UnitInterval(v)) then return nil end
    local x, y = u * layerWidth, v * layerHeight
    -- Keep the player under the arrow. A centred crop may reach one tile
    -- either side, but never into the unused padding of a partial edge tile.
    local radiusX = math.min(tileWidth, x, layerWidth - x)
    local radiusY = math.min(tileHeight, y, layerHeight - y)
    if radiusX < MIN_TERRAIN_RADIUS or radiusY < MIN_TERRAIN_RADIUS then return nil end
    return {
        files = files,
        width = layerWidth,
        height = layerHeight,
        tileWidth = tileWidth,
        tileHeight = tileHeight,
        x = x, y = y,
        spanX = radiusX * 2, spanY = radiusY * 2,
    }
end

-- The player's class color, or r, g, b while the module runtime (which
-- defines S.ClassRGB) is not loaded. Shared by the preview painters.
local function PlayerClassRGB(r, g, b)
    if not S.ClassRGB then return r, g, b end
    local _, token = UnitClass("player")
    if not Public(token) then return r, g, b end
    local cr, cg, cb = S.ClassRGB(token)
    if cr then return cr, cg, cb end
    return r, g, b
end
P.MinimapPlayerClassRGB = PlayerClassRGB

-- The map clip: fallback artwork, 3x3 terrain tiles, shape mask and arrow; the map sits at the stage's centre.
local function BuildMap(art, stage, canvasLevel)
    local map = CreateFrame("Button", nil, stage)
    map:SetFrameLevel(canvasLevel + 2)
    map:SetPoint("CENTER", stage, "CENTER", 0, 0)
    map:RegisterForClicks("LeftButtonUp")
    map:SetSize(190, 190)
    art.map = map

    local clip = CreateFrame("Frame", nil, map)
    clip:SetFrameLevel(canvasLevel + 3)
    clip:EnableMouse(false)
    clip:SetAllPoints(map)
    clip:SetClipsChildren(true)
    art.clip = clip

    local fallback = Texture(clip, "BACKGROUND", -8)
    fallback:SetAllPoints(clip)
    fallback:SetTexture(FALLBACK_ART)
    art.fallback = fallback
    local tiles = {}
    for i = 1, 9 do tiles[i] = Texture(clip, "BACKGROUND", -7) end
    art.tiles = tiles

    local mask = clip:CreateMaskTexture()
    mask:SetAllPoints(clip)
    for i = 1, #tiles do tiles[i]:AddMaskTexture(mask) end
    fallback:AddMaskTexture(mask)
    art.mask = mask

    local arrow = Texture(clip, "OVERLAY", 2)
    arrow:SetPoint("CENTER", clip, "CENTER")
    arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
    art.arrow = arrow
end

-- Square border edges or a disc of the map's art, plus three shadow rings of each.
local function BuildFrame(art, canvas)
    local border = CreateFrame("Frame", nil, canvas)
    border:SetAllPoints(canvas)
    border:SetFrameLevel(canvas:GetFrameLevel() + 1)
    border:EnableMouse(false)
    art.borderSurface = border
    canvas = border
    art.edges = EdgeSet(canvas, "BORDER", 0)
    art.outerEdges = EdgeSet(canvas, "BORDER", 0)
    art.outerDisc = Texture(canvas, "BACKGROUND", -3)
    art.outerDisc:SetPoint("CENTER", art.map, "CENTER")
    art.disc = Texture(canvas, "BACKGROUND", -2)
    art.disc:SetPoint("CENTER", art.map, "CENTER")
    art.shadows = {}
    for step = 1, 3 do
        local ring = { edges = EdgeSet(canvas, "BACKGROUND", -8 + step) }
        ring.disc = Texture(canvas, "BACKGROUND", -8 + step)
        ring.disc:SetPoint("CENTER", art.map, "CENTER")
        art.shadows[step] = ring
    end
end

local function PaintTerrain(art, width, height)
    local terrain, tiles, clip = art.terrain, art.tiles, art.clip
    -- Keep the sample behind missing or transparent world-map tiles.
    art.fallback:Show()
    if not terrain then
        for i = 1, #tiles do tiles[i]:Hide() end
        return
    end
    local pixelScale = math.max(width / TERRAIN_SPAN, width / terrain.spanX, height / terrain.spanY)
    local columns = math.ceil(terrain.width / terrain.tileWidth)
    local rows = math.ceil(terrain.height / terrain.tileHeight)
    local baseCol = math.floor(terrain.x / terrain.tileWidth) + 1
    local baseRow = math.floor(terrain.y / terrain.tileHeight) + 1
    local index = 0
    for row = baseRow - 1, baseRow + 1 do
        for col = baseCol - 1, baseCol + 1 do
            index = index + 1
            local tile = tiles[index]
            local file = col >= 1 and col <= columns and row >= 1 and row <= rows
                and terrain.files[(row - 1) * columns + col]
            if Public(file) and (type(file) == "number" or type(file) == "string") then
                tile:SetTexture(file)
                tile:ClearAllPoints()
                tile:SetPoint("TOPLEFT", clip, "CENTER",
                    ((col - 1) * terrain.tileWidth - terrain.x) * pixelScale,
                    (terrain.y - (row - 1) * terrain.tileHeight) * pixelScale)
                tile:SetSize(terrain.tileWidth * pixelScale, terrain.tileHeight * pixelScale)
                tile:Show()
            else
                tile:Hide()
            end
        end
    end
end

-- Returns the scaled border width the shadow rings start from.
local function PaintBorder(art, config, scale, width, height, mapArt, shown)
    local r, g, b = P.RGB(config.borderColor)
    if config.borderClassColor then r, g, b = PlayerClassRGB(r, g, b) end
    local border = (tonumber(config.borderSize) or 0) * scale
    local alpha = (tonumber(config.borderAlpha) or 0) / 100
    PaintEdges(art.edges, art.map, 0, border, r, g, b, alpha, shown and not mapArt)
    if mapArt then
        art.disc:SetTexture(mapArt)
        art.outerDisc:SetTexture(mapArt)
    end
    art.disc:SetSize(width + border * 2, height + border * 2)
    art.disc:SetVertexColor(r, g, b, alpha)
    art.disc:SetShown(shown and mapArt ~= nil and border > 0 and alpha > 0)
    local outerSize = (config.outerBorderSize or 0) * scale
    local inner = border + (config.outerBorderGap or 0) * scale
    local outer = inner + outerSize
    local or_, og, ob = P.RGB(config.outerBorderColor or "000000")
    PaintEdges(art.outerEdges, art.map, inner, outer, or_, og, ob, 1, shown and not mapArt)
    art.outerDisc:SetSize(width + outer * 2, height + outer * 2)
    art.outerDisc:SetVertexColor(or_, og, ob, 1)
    art.outerDisc:SetShown(shown and mapArt ~= nil and outerSize > 0)
    return border
end

local function PaintShadow(art, config, scale, width, height, mapArt, border, shown)
    local r, g, b = P.RGB(config.shadowColor)
    local shadow = (tonumber(config.shadowSize) or 0) * scale
    local baseAlpha = (tonumber(config.shadowAlpha) or 0) / 100
    for step = 1, 3 do
        local ring = art.shadows[step]
        local inner = border + shadow * (step - 1) / 3
        local outer = border + shadow * step / 3
        local alpha = baseAlpha * SHADOW_STRENGTH[step]
        local visible = shown and shadow > 0 and alpha > 0
        PaintEdges(ring.edges, art.map, inner, outer, r, g, b, alpha, visible and not mapArt)
        if mapArt then ring.disc:SetTexture(mapArt) end
        ring.disc:SetSize(width + outer * 2, height + outer * 2)
        ring.disc:SetVertexColor(r, g, b, alpha)
        ring.disc:SetShown(visible and mapArt ~= nil)
    end
end

local Art = {}
Art.__index = Art

function Art:RefreshTerrain()
    self.terrain = ReadTerrain()
end

-- The map's drawn size: its size, or the mouseover size while `hover` (the
-- preview's mouseover sample) and Resize on mouseover is on, as
-- MSUF_Suite_Minimap/Host.lua MM.Dimensions sizes it.
local function MapSize(config, scale, round, wide, hover)
    if hover and config.hoverResize then
        local width = math.floor((tonumber(config.hoverWidth) or 300) * scale + 0.5)
        return width, round and width or math.floor((tonumber(config.hoverHeight) or 300) * scale + 0.5)
    end
    local size = math.max(100, tonumber(config.size) or P.catalog.minimap.rules.size.default)
    local width = math.floor(size * scale + 0.5)
    return width, wide and math.floor(width * 2 / 3 + 0.5) or width
end

local function Direction(point, low, high)
    if point:find(low, 1, true) then return -1 end
    if point:find(high, 1, true) then return 1 end
    return 0
end

-- The map stays centred. Measure both ends of a handle from that centre in unscaled units.
local function FitAxis(room, mapSize, offset, relative, point, size, minimum)
    local anchor = relative * mapSize / 2 + offset
    local reach = math.abs(anchor - point * size / 2) + size / 2
    local zoom = room / math.max(mapSize, 2 * reach)
    if minimum and size * zoom < minimum and anchor ~= 0 then
        -- The text hit area stops shrinking, while its anchor still scales with the map.
        local outward = anchor > 0 and 1 - point or 1 + point
        zoom = math.min(zoom, (room - outward * minimum) / (2 * math.abs(anchor)))
    end
    return zoom
end

-- Only the grip's anchor scales. Its gap and hit area stay in canvas pixels.
local function FitGrip(room, anchor, gap, size)
    if anchor == 0 then return 1 end
    return (room - size - (anchor > 0 and 2 or -2) * gap) / (2 * math.abs(anchor))
end

-- Measure the current sample before painting, using the same anchors and row packing.
function Art:FitZoom(ui, config, room, roomX, roomY)
    local shape = config.shape
    local width, height = MapSize(config, 1, shape == P.Suite.MinimapShape.CIRCLE,
        shape == P.Suite.MinimapShape.WIDE, ui.sample == "mouseover")
    local w, h, skinned = Suite.MinimapStyle.PreviewBounds(config, width, height)
    if not skinned then
        local border, outer = config.borderSize or 0, config.outerBorderSize or 0
        local shadow = config.shadowShown ~= false and (config.shadowAlpha or 0) > 0 and config.shadowSize or 0
        local pad = border + shadow
        if outer > 0 then
            local reach = (config.outerBorderGap or 0) + outer
            if reach > shadow then pad = border + reach end
        elseif shadow == 0 and (config.borderAlpha or 0) == 0 then pad = 0 end
        w, h = math.max(w, width + 2 * pad), math.max(h, height + 2 * pad)
    end
    local zoom = math.min(room / math.max(width, height), roomX / w, roomY / h)
    local drawerLeft
    local function Include(bw, bh, point, relative, x, y, minimum, gapX, gapY, drawer)
        if gapX then
            zoom = math.min(zoom, FitGrip(roomX, width / 2 + x, gapX, bw), FitGrip(roomY, -height / 2 + y, gapY, bh))
            return
        end
        local rx, px = Direction(relative, "LEFT", "RIGHT"), Direction(point, "LEFT", "RIGHT")
        if drawer then drawerLeft = rx * width / 2 + x - (px + 1) * bw / 2 end
        zoom = math.min(zoom,
            FitAxis(roomX, width, x, rx, px, bw),
            FitAxis(roomY, height, y, Direction(relative, "BOTTOM", "TOP"), Direction(point, "BOTTOM", "TOP"), bh, minimum))
    end
    P.MinimapPreviewData.PaintElements(ui, config, Include)
    P.MinimapPreviewExtras.PaintDayNight(ui, config, Include, width, height)
    return zoom, drawerLeft
end

-- Paints the map and its frame exactly as the settings draw them (true
-- preview: nothing is forced on, nothing hidden for the preview only). shown,
-- when given, records which of the frame's elements are drawn now.
function Art:Paint(config, scale, shown, hover)
    local shape = tonumber(config.shape) or 1
    local round = shape == P.Suite.MinimapShape.CIRCLE
    local width, height = MapSize(config, scale, round, shape == P.Suite.MinimapShape.WIDE, hover)
    self.hovered = hover and config.hoverResize and true or nil
    self.map:SetSize(width, height)
    self.width, self.height, self.scale = width, height, scale

    self.clip:Show()
    self.clip:SetAlpha((config.mapOpacity or 100) / 100)
    local mapArt = width == height and Suite.MinimapStyle.MapArt(config) or nil
    self.mask:SetTexture(mapArt or SQUARE_MASK)
    PaintTerrain(self, width, height)
    local arrowSize = math.max(1, 19 * scale)
    self.arrow:SetSize(arrowSize, arrowSize)
    self.arrow:Show()

    local skinned = self.style:PaintIconSkin(config, width, height, self.map, true)
    local border = PaintBorder(self, config, scale, width, height, mapArt, not skinned)
    local shadowed = not skinned and config.shadowShown ~= false
    PaintShadow(self, config, scale, width, height, mapArt, border, shadowed)
    -- The artwork turns as in the game while the preview's motion driver lets it (MinimapPreviewTools).
    self.style:Paint(config, scale, nil, self.animate == true, self.hovered and width or nil, self.hovered and height or nil)
    if shown then
        shown.player = true
        shown.border = skinned and true or ((config.borderSize or 0) > 0 and (config.borderAlpha or 0) > 0
            or (config.outerBorderSize or 0) > 0)
        shown.shadow = shadowed and (config.shadowSize or 0) > 0 and (config.shadowAlpha or 0) > 0
        shown.backdrop = self.style.backdrop:IsShown()
        shown.glow = self.style.glow:IsShown()
        shown.ornament = self.style.artOver:IsShown() or self.style.artUnder:IsShown()
    end
end

-- The stage is the canvas' twin that carries the map and the style art (backdrop, glow, artwork; every other element
-- hangs on the map). Pan moves it, so the part a list pick zooms onto sits at the canvas centre (MinimapPreview Focus).
function Art:Pan(x, y)
    local stage, canvas = self.stage, self.canvas
    stage:ClearAllPoints()
    stage:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, y)
    stage:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", x, y)
end

function P.CreateMinimapPreviewArt(canvas)
    local art = setmetatable({ canvas = canvas, stage = CreateFrame("Frame", nil, canvas) }, Art)
    local canvasLevel = tonumber((canvas:GetFrameLevel())) or 0
    art:Pan(0, 0)
    BuildMap(art, art.stage, canvasLevel)
    BuildFrame(art, canvas)
    art.style = Suite.MinimapStyle.Create(art.stage, canvasLevel, canvasLevel + 5)
    return art
end
