local _, NS = ...

local emptySpec = {}
local forever = (rawget(NS, "Client") or emptySpec).isForever
local Geometry = {}
NS.Geometry = Geometry

local shapePath = NS.path .. "Media\\Shapes\\"
local pillHeights = { 20, 24, 28, 32 }
local pillHeightSet = { [20] = 20, [24] = 24, [28] = 28, [32] = 32 }
-- Pills and slanted caps take the control's height; every other shape a corner radius.
local capShapes = { pill = true, slantcap1 = true, slantcap2 = true }
local validShapes = { pill = true, round = true, continuous = true, squircle = true,
    slant1 = true, slant2 = true, slantcap1 = true, slantcap2 = true }
local assets = {}
local STRETCHED = Enum.UITextureSliceMode.Stretched
local abs, tonumber, tostring = math.abs, tonumber, tostring
local borderSetSource, borderSet = nil, nil
local radiusSetSource, radiusSet = nil, nil

-- The Suite's Shapes page (MapkoSkin.lua Skin.ApplySuiteShapes): the family
-- of windows and of controls. nil keeps today's look.
local SUITE_WINDOW_RADII = { 8, 16, 24 }
local SLANT_SHAPES, CAP_SHAPES = { "slant1", "slant2" }, { "slantcap1", "slantcap2" }
local suiteWindowRadius, suiteWindowShape, suiteControlShape
local suiteRevision = 0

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
        local stem = shape .. (capShapes[shape] and "_h" or "_r") .. tostring(extent)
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

-- One shared table per asset and flags: painters compare its identity.
-- roundWindows: every window takes a shaped corner (the Skin's Round all
-- windows or the Suite's Shapes).
local function Build(shape, extent, border, slice, shaped, wantOutside)
    local asset = GetAssets(shape, extent, border)
    local key = (slice and 1 or 0) + (shaped and 2 or 0) + (wantOutside and 4 or 0)
    local resolved = asset[key]
    if resolved then return resolved end
    local cap = capShapes[shape]
    local margin = cap and extent / 2 or CornerMargin(extent)
    local vMargin = cap and 0 or margin
    local fillToken, edgeToken, hoverEdgeToken = asset.fill, asset.edge, asset.hoverEdge
    if slice then
        fillToken = SliceToken(asset.fill, margin, vMargin, margin, vMargin)
        edgeToken = asset.edge and SliceToken(asset.edge, margin, vMargin, margin, vMargin) or nil
        hoverEdgeToken = SliceToken(asset.hoverEdge, margin, vMargin, margin, vMargin)
    end
    resolved = {
        fill = asset.fill, edge = asset.edge, hoverEdge = asset.hoverEdge,
        margins = { margin, vMargin, margin, vMargin },
        shape = shape, radius = not cap and extent or nil, extent = extent,
        border = border, slice = slice, roundWindows = shaped,
        outside = wantOutside and asset.outside or nil,
        fillToken = fillToken, edgeToken = edgeToken, hoverEdgeToken = hoverEdgeToken,
    }
    asset[key] = resolved
    return resolved
end

-- The active look's control shape, the value a look's preset counts as no
-- hand edit. Custom keeps the one of the look it came from (theme.
-- lookControlShape, Theme.lua DetachLook); without one, or with no look, the
-- Skin default. Read again only when the profile, the look or that key changes.
local lookDB, lookName, lookKept, lookControlShape
function Geometry.LookControlShape()
    local db = NS.DB
    local theme = db and db.theme
    local name, kept = theme and theme.look, theme and theme.lookControlShape
    if db ~= lookDB or name ~= lookName or kept ~= lookKept or not lookControlShape then
        local look = NS.LookPresets[name]
        lookDB, lookName, lookKept = db, name, kept
        lookControlShape = look and look.geometry and look.geometry.controlShape or name == "custom" and kept
            or NS.Defaults.geometry.controlShape
    end
    return lookControlShape
end

-- skinControlShape: the Skin's own control shape, never the Suite's. A
-- control shape the Skin user changed from the look's also wins over the
-- Suite's (Shapes keeps a changed legacy setting).
local function ShapeFor(spec, geometry)
    local shape = spec.shape
    if spec.useControlShape then
        shape = geometry.controlShape
        if suiteControlShape and not spec.skinControlShape and shape == Geometry.LookControlShape() then
            shape = suiteControlShape
        end
    end
    shape = shape or geometry.family
    if not validShapes[shape] then shape = "continuous" end
    return shape
end

-- Windows and menus: the Skin's Round all windows wins, then the Suite's
-- Shapes (slanted replaces the corner family), then Forever's global radius.
-- Square chrome (radius 0) keeps its corners.
local function WindowCorner(spec, geometry, shape)
    local role = spec.role
    if role ~= "shell" and role ~= "popup" then return shape, nil end
    if geometry.roundWindows == true and spec.radius ~= 0 then return shape, geometry.windowRadius end
    if suiteWindowRadius and spec.radius ~= 0 then
        return not capShapes[shape] and suiteWindowShape or shape, suiteWindowRadius
    end
    if forever then return shape, geometry.radius end
    return shape, nil
end

-- spec.outside: a shell the Suite paints itself also gets the inverse mask
-- the window focus cuts out with (MapkoSkin.lua GetWindowShape).
function Geometry.Resolve(spec)
    spec = spec or emptySpec
    local db = NS.DB
    local geometry = db and db.geometry or NS.Defaults.geometry
    local border = spec.listItem == true and 0 or spec.border
    if border == nil then border = geometry.border end
    local borderSource = NS.GeometryBorders
    if borderSetSource ~= borderSource then
        borderSetSource = borderSource
        borderSet = BuildExactSet(borderSource)
    end
    border = borderSet[border] or ClosestValue(borderSource, border)

    local shape, windowRadius = WindowCorner(spec, geometry, ShapeFor(spec, geometry))
    local cap = capShapes[shape]
    local extent
    if cap then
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
    local slice = spec.slice ~= false
    local shaped = geometry.roundWindows == true or suiteWindowRadius ~= nil
    local wantOutside = (shaped and windowRadius ~= nil or spec.outside == true) and spec.radius ~= 0 and not cap and slice
    return Build(shape, extent, border, slice, shaped, wantOutside)
end

-- The same shape with another rim (window outlines draw the 1 or 2 px edge).
function Geometry.WithBorder(geometry, border)
    return Build(geometry.shape, geometry.extent, border, geometry.slice, geometry.roundWindows, false)
end

-- Returns whether the shapes changed; size 1-3 (window radius 8/16/24), lean 1-2.
function Geometry.SetSuiteShapes(windowFamily, controlFamily, size, lean)
    local slant = lean == 2 and 2 or 1
    local shaped = windowFamily == "rounded" or windowFamily == "slanted"
    local radius = shaped and (SUITE_WINDOW_RADII[size] or SUITE_WINDOW_RADII[2]) or nil
    local windowShape = windowFamily == "slanted" and SLANT_SHAPES[slant] or nil
    local controlShape = controlFamily == "rounded" and "pill" or controlFamily == "slanted" and CAP_SHAPES[slant] or nil
    if radius == suiteWindowRadius and windowShape == suiteWindowShape and controlShape == suiteControlShape then
        return false
    end
    suiteWindowRadius, suiteWindowShape, suiteControlShape = radius, windowShape, controlShape
    suiteRevision = suiteRevision + 1
    return true
end

-- A number that changes with every SetSuiteShapes change (painter caches).
function Geometry.SuiteRevision()
    return suiteRevision
end

-- Whether windows and menus take shaped corners instead of their adapter's.
function Geometry.ShapedWindows()
    local db = NS.DB
    return (db and db.geometry or NS.Defaults.geometry).roundWindows == true or suiteWindowRadius ~= nil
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
