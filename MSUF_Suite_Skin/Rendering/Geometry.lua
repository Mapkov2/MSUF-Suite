local _, NS = ...

local emptySpec = {}
local forever = (rawget(NS, "Client") or emptySpec).isForever
local Geometry = {}
NS.Geometry = Geometry

local shapePath = NS.path .. "Media\\Shapes\\"
local pillHeights = { 20, 24, 28, 32 }
local pillHeightSet = { [20] = 20, [24] = 24, [28] = 28, [32] = 32 }
local validShapes = { pill = true, round = true, continuous = true, squircle = true }
local assets = {}
local STRETCHED = Enum.UITextureSliceMode.Stretched
local abs, tonumber, tostring = math.abs, tonumber, tostring
local borderSetSource, borderSet = nil, nil
local radiusSetSource, radiusSet = nil, nil

local function BuildExactSet(values)
    local set = {}
    for index = 1, #values do
        local value = values[index]
        set[value] = value
    end
    return set
end

local function ClosestValue(values, requested)
    requested = tonumber(requested) or values[1]
    local best = values[1]
    local distance = abs(requested - best)
    for index = 2, #values do
        local candidateDistance = abs(requested - values[index])
        if candidateDistance < distance then
            best = values[index]
            distance = candidateDistance
        end
    end
    return best
end

-- Finite asset combinations, never keyed by a frame or an arbitrary spec.
local function GetAssets(shape, extent, border)
    local family = assets[shape]
    if not family then
        family = {}
        assets[shape] = family
    end
    local size = family[extent]
    if not size then
        size = {}
        family[extent] = size
    end
    local result = size[border]
    if not result then
        local stem = shape == "pill" and ("pill_h" .. tostring(extent))
            or (shape .. "_r" .. tostring(extent))
        result = {
            fill = shapePath .. stem .. "_fill.png",
            edge = border > 0 and shapePath .. stem .. "_edge" .. tostring(border) .. ".png" or nil,
            hoverEdge = shapePath .. stem .. "_edge" .. tostring(border > 0 and border or 1) .. ".png",
            outside = shapePath .. stem .. "_outside.png",
        }
        size[border] = result
    end
    return result
end

-- Slice the asset through its middle row and column. Radii through 8 share
-- the factory size of 20 pixels; larger assets grow with their radius.
local function CornerMargin(radius)
    local size = radius <= 8 and 20 or radius * 2 + 8
    return (size - 1) / 2
end

-- These textures are owned by the skin. Their tint and visibility can change
-- independently of the asset and slice applied here.
local appliedShapes = setmetatable({}, { __mode = "k" })
local assetSlices = {}

local function SliceToken(asset, left, top, right, bottom)
    local slice = assetSlices[asset]
    if not slice then
        slice = { left, top, right, bottom }
        assetSlices[asset] = slice
    elseif slice[1] ~= left or slice[2] ~= top or slice[3] ~= right or slice[4] ~= bottom then
        -- Assets use fixed margins. A different slice still paints and clears
        -- the previous token without creating another retained variant.
        return nil
    end
    return slice
end

function Geometry.Resolve(spec)
    spec = spec or emptySpec
    local db = NS.DB
    local geometry = db and db.geometry or NS.Defaults.geometry
    local shape = spec.shape
    if spec.useControlShape then shape = geometry.controlShape end
    shape = shape or geometry.family
    if not validShapes[shape] then shape = "continuous" end

    local border = spec.listItem == true and 0 or spec.border
    if border == nil then border = geometry.border end
    local borderSource = NS.GeometryBorders
    if borderSetSource ~= borderSource then
        borderSetSource = borderSource
        borderSet = BuildExactSet(borderSource)
    end
    border = borderSet[border] or ClosestValue(borderSource, border)

    local pill = shape == "pill"
    local role = spec.role
    local windowRadius
    if role == "shell" or role == "popup" then
        if geometry.roundWindows == true and spec.radius ~= 0 then
            windowRadius = geometry.windowRadius
        elseif forever then
            windowRadius = geometry.radius
        end
    end
    local extent
    if pill then
        local requested = spec.pillHeight or 24
        extent = pillHeightSet[requested] or ClosestValue(pillHeights, requested)
    else
        local radiusSource = NS.ShapeRadii
        if radiusSetSource ~= radiusSource then
            radiusSetSource = radiusSource
            radiusSet = BuildExactSet(radiusSource)
        end
        local radius = windowRadius or spec.radius or geometry.radius
        extent = radiusSet[radius] or ClosestValue(radiusSource, radius)
    end
    local asset = GetAssets(shape, extent, border)
    local slice = spec.slice ~= false
    local roundWindows = geometry.roundWindows == true
    local wantOutside = roundWindows and windowRadius ~= nil and spec.radius ~= 0 and not pill and slice
    local key = (slice and 1 or 0) + (roundWindows and 2 or 0) + (wantOutside and 4 or 0)
    local resolved = asset[key]
    if not resolved then
        local margin = pill and extent / 2 or CornerMargin(extent)
        local vMargin = pill and 0 or margin
        local fillToken = slice and SliceToken(asset.fill, margin, vMargin, margin, vMargin) or nil
        local edgeToken = asset.edge and slice and SliceToken(asset.edge, margin, vMargin, margin, vMargin) or nil
        local hoverEdgeToken = slice and SliceToken(asset.hoverEdge, margin, vMargin, margin, vMargin) or nil
        if not slice then
            fillToken, edgeToken, hoverEdgeToken = asset.fill, asset.edge, asset.hoverEdge
        end
        resolved = {
            fill = asset.fill, edge = asset.edge, hoverEdge = asset.hoverEdge,
            margins = { margin, vMargin, margin, vMargin },
            shape = shape, radius = not pill and extent or nil,
            border = border, slice = slice, roundWindows = roundWindows,
            outside = wantOutside and asset.outside or nil,
            fillToken = fillToken, edgeToken = edgeToken, hoverEdgeToken = hoverEdgeToken,
        }
        asset[key] = resolved
    end
    return resolved
end

function Geometry.ConfigureShape(texture, asset, geometry, alwaysApply)
    if not texture or not asset then return end
    local token
    if not alwaysApply then
        if asset == geometry.fill then
            token = geometry.fillToken
        elseif asset == geometry.edge then
            token = geometry.edgeToken
        elseif asset == geometry.hoverEdge then
            token = geometry.hoverEdgeToken
        end
        if token and appliedShapes[texture] == token then return end
    end
    local margins = geometry.slice and geometry.margins
    local left, top, right, bottom
    if margins then
        left, top, right, bottom = margins[1], margins[2], margins[3], margins[4]
        if not alwaysApply and not token then token = SliceToken(asset, left, top, right, bottom) end
    elseif not alwaysApply and not token then
        token = asset
    end
    if token and appliedShapes[texture] == token then return end
    if alwaysApply or appliedShapes[texture] ~= nil then
        texture:ClearTextureSlice()
    end
    texture:SetTexture(asset)
    if margins then
        texture:SetTextureSliceMargins(left, top, right, bottom)
        texture:SetTextureSliceMode(STRETCHED)
    end
    -- A nonstandard slice has no reusable token, but the next assignment must still clear it.
    -- Only nil denotes a fresh texture. False never satisfies a token cache hit.
    appliedShapes[texture] = token or false
end
