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
    slant1 = true, slant2 = true, slantcap1 = true, slantcap2 = true, square = true }
local assets = {}
local STRETCHED = Enum.UITextureSliceMode.Stretched
local abs, tonumber, tostring = math.abs, tonumber, tostring
local borderSetSource, borderSet = nil, nil
local radiusSetSource, radiusSet = nil, nil

-- The Suite's Shapes page (MapkoSkin.lua Skin.ApplySuiteShapes): the family
-- of windows and of controls and whether it is their own choice. nil keeps
-- today's look; "square" (always own, Shape.lua PushSkin) draws the square_r0
-- assets, no corner at all. An own choice wins over the Skin's shape settings.
-- Corner px per strength step (Roundness, Slant strength): 16 px is step 3.
local SUITE_WINDOW_RADII = { rounded = { 6, 8, 16, 20, 24 }, slanted = { 8, 12, 16, 20, 24 } }
local SLANT_SHAPES, CAP_SHAPES = { "slant1", "slant2" }, { "slantcap1", "slantcap2" }
local suiteWindowRadius, suiteWindowShape, suiteControlShape, suiteControlRoundness
local suiteWindowOwn, suiteControlOwn = false, false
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

-- The 12 px asset needs 31 px for its two slice margins. Shorter controls start
-- with a tighter squircle and stop at 8 px before the full-height pill.
local ROUND_RADII, COMPACT_RADII = { 4, 6, 8, 12 }, { 4, 4, 6, 8 }
local function RoundedControl(step, height)
    if step == 5 then return "pill" end
    if (height or 24) >= 31 then return "round", ROUND_RADII[step] end
    return step == 1 and "squircle" or "round", COMPACT_RADII[step]
end

-- skinControlShape: the Skin's own control shape, never the Suite's. A
-- control shape the Skin user changed from the look's wins over a Suite
-- family the controls only follow; their own choice wins over it.
local function ShapeFor(spec, geometry)
    local shape = spec.shape
    if spec.roundness then return RoundedControl(spec.roundness, spec.pillHeight) end
    if spec.useControlShape then
        shape = geometry.controlShape
        if suiteControlShape and not spec.skinControlShape and (suiteControlOwn or shape == Geometry.LookControlShape()) then
            if suiteControlRoundness then return RoundedControl(suiteControlRoundness, spec.pillHeight) end
            shape = suiteControlShape
        end
    end
    shape = shape or geometry.family
    if shape == "square" and spec.roundedWindow then return "round" end
    if not validShapes[shape] then shape = "continuous" end
    return shape
end

-- Windows take shaped corners: the Skin's Round all windows or the Suite's Shapes, never under an own Square.
local function Shaped(geometry)
    return suiteWindowShape ~= "square" and (geometry.roundWindows == true or suiteWindowRadius ~= nil)
end

-- Windows and menus: the Suite's own Square drops the corner, then the
-- Skin's Round all windows wins over a family the windows only follow (an
-- own one wins over it; the Skin's switch stays as set), then the Suite's
-- Shapes (slanted replaces the corner family, the page's strength), then
-- Forever's global radius. Square chrome (radius 0) keeps its corners; a
-- window that asks for square (a Suite window's own Square) keeps that.
local function WindowCorner(spec, geometry, shape)
    if spec.shape == "square" then return shape, nil end
    if suiteWindowShape == "square" and not capShapes[shape] then return "square", nil end
    if geometry.roundWindows == true and spec.radius ~= 0 and not suiteWindowOwn then
        return shape == "square" and "round" or shape, geometry.windowRadius
    end
    if suiteWindowRadius and spec.radius ~= 0 then
        return not capShapes[shape] and (suiteWindowShape or shape == "square" and "round") or shape, suiteWindowRadius
    end
    if forever and not spec.windowCorners then return shape, geometry.radius end
    return shape, nil
end

-- spec.outside: a shell the Suite paints itself also gets the inverse mask
-- the window focus cuts out with (MapkoSkin.lua GetWindowShape).
function Geometry.Resolve(spec)
    spec = spec or emptySpec
    local db = NS.DB
    local geometry = db and db.geometry or NS.Defaults.geometry
    local border = spec.listItem == true and 0 or spec.border
    if spec.appearanceToken == "dropdown" then
        local theme = db and db.theme or NS.Defaults.theme
        local radius, rim = theme.dropdownRadius, theme.dropdownBorder
        if rim ~= -1 then border = rim end
        if theme.dropdownStyle ~= "theme" then
            if radius == -1 then radius = theme.dropdownStyle == "glass" and 8 or 0 end
            if border == nil then border = 1 end
        end
        if radius ~= -1 then
            return Build(radius == 0 and "square" or "round", radius, border or geometry.border, true, radius > 0, false)
        end
    end
    if border == nil then border = geometry.border end
    local borderSource = NS.GeometryBorders
    if borderSetSource ~= borderSource then
        borderSetSource = borderSource
        borderSet = BuildExactSet(borderSource)
    end
    border = borderSet[border] or ClosestValue(borderSource, border)

    local family, controlRadius = ShapeFor(spec, geometry)
    local shape, windowRadius = family
    if spec.role == "shell" or spec.role == "popup" or spec.windowCorners then
        shape, windowRadius = WindowCorner(spec, geometry, family)
    end
    local cap = capShapes[shape]
    local extent
    if cap then
        local requested = spec.pillHeight or 24
        extent = pillHeightSet[requested] or ClosestValue(pillHeights, requested)
    elseif shape == "square" then
        extent = 0
    else
        local radiusSource = NS.ShapeRadii
        if radiusSetSource ~= radiusSource then
            radiusSetSource = radiusSource
            radiusSet = BuildExactSet(radiusSource)
        end
        local radius = windowRadius or controlRadius or spec.radius or geometry.radius
        extent = radiusSet[radius] or ClosestValue(radiusSource, radius)
    end
    local slice = spec.slice ~= false
    local shaped = Shaped(geometry)
    -- A square window has nothing outside its rectangle for the focus to cut.
    local wantOutside = (shaped and windowRadius ~= nil or spec.outside == true) and spec.radius ~= 0 and extent ~= 0
        and not cap and slice
    return Build(shape, extent, border, slice, shaped, wantOutside)
end

-- Dropdowns keep their own material even under a square, solid window
-- preset. Returning no channels delegates the Theme option to Surface.
function NS.DropdownFill()
    local theme = NS.DB.theme
    if theme.dropdownStyle == "theme" then return end
    local r, g, b, a = NS.Theme.GetColor(theme.dropdownColorSource)
    local opacity = theme.dropdownOpacity
    if theme.dropdownStyle == "square" then
        if theme.dropdownColorSource == "dropdown" then opacity = opacity * a end
        return r, g, b, opacity, r, g, b, opacity, false, "VERTICAL"
    end
    local strength = theme.dropdownGlassStrength
    local shade, light, tint = 1 - .28 * strength, 1 - .06 * strength, .045 * strength
    a = a * opacity
    return r * shade, g * shade, b * shade, a * (1 - .02 * strength),
        r * light + tint, g * light + tint, b * light + tint, a * (1 - .13 * strength), strength > 0, theme.dropdownDirection
end

-- The same shape with another rim (window outlines draw the 1 or 2 px edge).
function Geometry.WithBorder(geometry, border)
    return Build(geometry.shape, geometry.extent, border, geometry.slice, geometry.roundWindows, false)
end

-- The corner px of a Suite window in `family` ("rounded", "slanted") at strength `step` (1-5, else 3); with `most`,
-- of the largest step at most `step` whose corner is at most `most` px (else step 1). nil for any other family.
function Geometry.SuiteWindowRadius(family, step, most)
    local radii = SUITE_WINDOW_RADII[family]
    if not radii then return nil end
    step = radii[step] and step or 3
    while most and step > 1 and radii[step] > most do step = step - 1 end
    return radii[step]
end

-- Returns whether the shapes changed; size: the windows' strength step (SuiteWindowRadius), lean 1-2;
-- ownWindows, ownControls: the family is the target's own choice.
function Geometry.SetSuiteShapes(windowFamily, controlFamily, size, lean, ownWindows, ownControls, roundness)
    local slant = lean == 2 and 2 or 1
    local radius = Geometry.SuiteWindowRadius(windowFamily, size)
    local windowShape = windowFamily == "slanted" and SLANT_SHAPES[slant] or windowFamily == "square" and "square" or nil
    roundness = controlFamily == "rounded" and (roundness or size or 3) or nil
    local controlShape = roundness and "round" or controlFamily == "slanted" and CAP_SHAPES[slant]
        or controlFamily == "square" and "square" or nil
    local windowOwn = (radius or windowShape) ~= nil and ownWindows == true
    local controlOwn = controlShape ~= nil and ownControls == true
    if radius == suiteWindowRadius and windowShape == suiteWindowShape and controlShape == suiteControlShape
        and windowOwn == suiteWindowOwn and controlOwn == suiteControlOwn and roundness == suiteControlRoundness then
        return false
    end
    suiteWindowRadius, suiteWindowShape, suiteControlShape = radius, windowShape, controlShape
    suiteControlRoundness = roundness
    suiteWindowOwn, suiteControlOwn = windowOwn, controlOwn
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
    return Shaped(db and db.geometry or NS.Defaults.geometry)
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

-- Keep the opaque shape under the selected texture, including transparent
-- media. Anchor both regions to the fill so they follow insets and motion.
local function NewPattern(state)
    local pattern = state.target:CreateTexture(nil, "BACKGROUND", nil, -6)
    pattern:SetAllPoints(state.fill)
    local mask = state.target:CreateMaskTexture(nil, "BACKGROUND")
    mask:SetAllPoints(state.fill)
    pattern:AddMaskTexture(mask)
    state.pattern, state.patternMask = pattern, mask
    state.patternSlices = NS.Safety.HasMethod(mask, "SetTextureSliceMargins")
        and NS.Safety.HasMethod(mask, "ClearTextureSlice") and NS.Safety.HasMethod(mask, "SetTextureSliceMode")
    return pattern
end

local function PatternMask(state, geometry)
    if state.patternShape == geometry then return end
    state.patternShape = geometry
    local mask = state.patternMask
    if state.patternSlices then
        Geometry.ConfigureShape(mask, geometry.fill, geometry)
    else
        mask:SetTexture(geometry.fill, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    end
end

-- Keep the optional relief above the texture. Plain surfaces retain their
-- usual sublevel so existing adapters paint in the same order.
local function PatternDepth(state, active)
    if state.depth and state.patternDepth ~= active then
        state.depth:SetDrawLayer("BACKGROUND", active and -5 or -6)
        state.patternDepth = active
    end
end

local function SetPatternAsset(state, asset)
    if state.patternAsset == asset then return true end
    if state.pattern:SetTexture(asset) == false then
        state.patternAsset = nil
        state.pattern:Hide()
        return false
    end
    state.patternAsset = asset
    return true
end

-- Some adapters paint an opaque band over the shell. Its owner supplies the
-- clipping and visibility of the fill and its optional texture together.
function Geometry.PaintBand(state, target, solid, layer, level, r, g, b)
    local asset = solid and NS.SharedMedia.SolidTexture()
    state.patternActive = false
    if not asset then return end
    if not state.pattern then
        if not NS.Safety.CanCreateRegions(target, not NS.IsCombatLocked()) then return end
        state.pattern = target:CreateTexture(nil, layer, nil, level)
        state.pattern:SetAllPoints(state.fill)
    end
    if SetPatternAsset(state, asset) then
        state.pattern:SetVertexColor(r, g, b, 1)
        state.patternActive = true
    end
end

local barBackground = { microBar = true, microBarForever = true, microBarModern = true, microBarDark = true }

-- A navigation material may be a window header or a tab. Only the adapter
-- knows which non-structural surfaces form part of the window background.
local function IsBackground(state, structural)
    local spec = state.spec
    if state.kind == "button" or spec.listItem or spec.interactive or spec.activeRole
        or spec.resolveFill or spec.fillVisible == false then return false end
    if not (structural or spec.backgroundSurface or barBackground[spec.role]) then return false end
    -- The preview uses clickable handles even for its sample window and panels.
    if spec.ownedArt then return true end
    local kind = NS.Safety.Read(state.target, "GetObjectType")
    return kind ~= "Button" and kind ~= "CheckButton" and kind ~= "EditBox"
end

-- Cropping changes UVs, never the size or anchors of the Blizzard window.
local function WindowCrop(state, art)
    local x, y = 1 / art.zoom, 1 / art.zoom
    if art.keep then
        local width = NS.Safety.Read(state.target, "GetWidth")
        local height = NS.Safety.Read(state.target, "GetHeight")
        if NS.Safety.Public(width) and NS.Safety.Public(height) and width and height and width > 0 and height > 0 then
            local ratio = width / height / art.aspect
            if ratio < 1 then x = x * ratio else y = y / ratio end
        end
    end
    local u, v = (1 - x) * art.x, (1 - y) * art.y
    state.pattern:SetTexCoord(u, u + x, v, v + y)
end

function Geometry.WindowArtwork(state)
    local art = NS.DB.theme.windowArt
    if not art or not next(art) or state.kind == "button" then return end
    local name = state.spec.artWindow or state.artWindowName
    if name == nil then
        name = NS.Safety.Read(state.target, "GetName")
        if not NS.Safety.Public(name) then return end
        name = name and NS.ArtworkWindowKeys[name] or false
        state.artWindowName = name
    end
    if name and art[name] and art[name].texture ~= "" then return art[name] end
end

function Geometry.OpenWindowArt(state)
    local art = state.windowSettings
    if not art or not state.patternActive or not state.pattern then return end
    WindowCrop(state, art)
    if not art.fade or NS.DB.theme.reduceMotion or NS.IsCombatLocked() then return end
    if not state.artIntro then
        state.artIntro = state.pattern:CreateAnimationGroup()
        local fade = state.artIntro:CreateAnimation("Alpha")
        fade:SetDuration(.22)
        fade:SetFromAlpha(0)
        state.artFade = fade
    end
    state.artIntro:Stop()
    state.artFade:SetToAlpha(art.opacity)
    state.artIntro:Play()
end

-- The observer is our own passive child. No script is installed on a Blizzard frame.
local function ObserveWindowArt(state)
    if state.artObserver then
        state.artObserver:Show()
        return
    end
    local child = CreateFrame("Frame", nil, state.target)
    state.artObserver = child
    child:EnableMouse(false)
    child:SetAllPoints(state.fill)
    child:SetScript("OnSizeChanged", function()
        if state.windowSettings and state.patternActive then WindowCrop(state, state.windowSettings) end
    end)
    child:SetScript("OnShow", function() Geometry.OpenWindowArt(state) end)
    child:SetScript("OnHide", function()
        if state.artIntro then state.artIntro:Stop() end
    end)
    if child:IsVisible() then Geometry.OpenWindowArt(state) end
end

function Geometry.PaintPattern(state, material, structural, art)
    local dropdown = state.spec.appearanceToken == "dropdown"
    local asset = art and NS.SharedMedia.SolidTexture(art.texture)
    if dropdown then
        local theme = NS.DB.theme
        asset = theme.dropdownTexture ~= "" and theme.dropdownTextureOpacity > 0 and theme.dropdownOpacity > 0
            and NS.SharedMedia.DropdownTexture()
    elseif not asset then
        art = nil
        asset = NS.Theme.IsSolidScope(state.solidScope) and IsBackground(state, structural) and NS.SharedMedia.SolidTexture()
    end
    if state.artIntro then state.artIntro:Stop() end
    if state.windowSettings and not art then state.pattern:SetTexCoord(0, 1, 0, 1) end
    state.windowSettings = art
    if not art and state.artObserver then state.artObserver:Hide() end
    state.patternActive = false
    if not asset then
        if state.pattern then
            state.pattern:Hide()
            PatternDepth(state, false)
        end
        return
    end
    local pattern = state.pattern or NewPattern(state)
    PatternMask(state, state.geometry)
    if not SetPatternAsset(state, asset) then
        PatternDepth(state, false)
        return
    end
    if dropdown then
        -- Use vertex alpha so the opening animation can still own region alpha.
        local theme = NS.DB.theme
        local color = NS.Theme.GetColorTable(theme.dropdownColorSource)
        local alpha = theme.dropdownTextureOpacity * theme.dropdownOpacity * color[4]
        pattern:SetVertexColor(color[1] * .79 + .21, color[2] * .79 + .21, color[3] * .79 + .21, alpha)
    elseif art then
        WindowCrop(state, art)
        local brightness = 1 - art.shade
        state.artTint = NS.Theme.ReuseColor(state.artTint, brightness, brightness, brightness, 1)
        pattern:SetVertexColor(1, 1, 1, 1)
        pattern:SetGradient("VERTICAL", state.artTint, state.artTint)
    elseif state.gradientFrom then
        local theme = NS.DB.theme
        local finish = theme.gradient and state.gradientTo or state.gradientFrom
        pattern:SetVertexColor(1, 1, 1, 1)
        pattern:SetGradient(theme.gradientDirection or "VERTICAL", state.gradientFrom, finish)
    else
        local color = NS.Theme.GetColorTable(material.from)
        pattern:SetVertexColor(color[1], color[2], color[3], 1)
    end
    state.patternActive = true
    PatternDepth(state, true)
    pattern:SetAlpha(art and art.opacity or state.fill:GetAlpha())
    pattern:SetShown(state.fill:IsShown())
    if art then ObserveWindowArt(state) end
end
