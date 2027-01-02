local _, NS = ...

-- Bar and icon shapes for every Suite addon: Nameplates (runtime and menu
-- preview) and the modules the Shapes page shapes. A bar material is a core
-- slant direction (RIGHT_DOWN ...), one of its Slant strength steps
-- (RIGHT_DOWN_S1 ...), another string for the Suite's own slant, or an
-- interned rounded table { mask, edge }. Materials never change, so painters
-- compare them by identity.
local Art = {}
NS.ShapeArt = Art

local SLANT_MEDIA = "Interface\\AddOns\\MSUF_Suite\\Media\\Nameplates\\SlantedHealth"
local CORE_MASKS = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Masks\\"
local SUITE_MASK, SUITE_EDGE = SLANT_MEDIA .. "Mask.tga", SLANT_MEDIA .. "Edge.tga"
local SUFFIX = { RIGHT_DOWN = "", RIGHT_UP = "_right_up", LEFT_DOWN = "_left_down", LEFT_UP = "_left_up",
    BOTH_DOWN = "_both_down", BOTH_UP = "_both_up" }
local SLANT_MASKS, SLANT_EDGES = {}, {}
for direction, suffix in pairs(SUFFIX) do
    SLANT_MASKS[direction] = CORE_MASKS .. "slanted_bar_mask" .. suffix .. ".png"
    SLANT_EDGES[direction] = CORE_MASKS .. "slanted_bar_edge" .. suffix .. ".png"
end
-- The side a one-sided slant keeps on the fill's leading edge; BOTH slants span the fill.
local LEAD = { LEFT_DOWN = "LEFT", LEFT_UP = "LEFT", BOTH_DOWN = false, BOTH_UP = false }
local TOP, BOTTOM = { LEFT = "TOPLEFT", RIGHT = "TOPRIGHT" }, { LEFT = "BOTTOMLEFT", RIGHT = "BOTTOMRIGHT" }
-- Shapes page lean 1 cuts like the core's default slant. Slant strength 3 is the plain direction (today's cut, the
-- string nameplates hold); the other steps are the core's _s<step> masks (a version 2 core's, MSUF_FrameShapes.lua).
local SLANT_BARS, SLANT_ICONS, ROUNDED_ICONS = {}, {}, {}
for step = 1, 5 do
    SLANT_BARS[step], SLANT_ICONS[step] = {}, {}
    for lean, direction in ipairs({ "RIGHT_DOWN", "RIGHT_UP" }) do
        local material = step == 3 and direction or direction .. "_S" .. step
        local suffix = SUFFIX[direction] .. (step == 3 and "" or "_s" .. step)
        SLANT_MASKS[material] = CORE_MASKS .. "slanted_bar_mask" .. suffix .. ".png"
        SLANT_EDGES[material] = CORE_MASKS .. "slanted_bar_edge" .. suffix .. ".png"
        SLANT_BARS[step][lean] = material
        SLANT_ICONS[step][lean] = (lean == 1 and "SLANTED" or "SLANTED_MIRROR") .. (step == 3 and "" or "_S" .. step)
    end
    -- Rounded icon ids follow the core's corner strength steps (D-S2 = yes); step 3 stays ROUNDED.
    local roundedId = step == 3 and "ROUNDED" or "ROUNDED_S" .. step
    ROUNDED_ICONS[step] = { roundedId, roundedId }
end
local ICON_SHAPES = { rounded = ROUNDED_ICONS, slanted = SLANT_ICONS }

function Art.IsCoreSlant(direction)
    return SUFFIX[direction] ~= nil
end

local roundedMaterials = {}
function Art.RoundedMaterial(mask, edge)
    local material = roundedMaterials[mask]
    if not material then
        material = { mask = mask, edge = edge }
        roundedMaterials[mask] = material
    end
    return material
end

-- Shapes page Roundness (1-5) -> the core's rounded corner strength, one to one.
local ROUNDED_BARS, ROUNDED_FILLS = {}, {}
for strength = 1, 5 do
    ROUNDED_BARS[strength] = Art.RoundedMaterial(CORE_MASKS .. "rounded_clean_mask_s" .. strength .. ".png",
        CORE_MASKS .. "rounded_clean_edge_s" .. strength .. ".png")
    local bar = ROUNDED_BARS[strength]
    ROUNDED_FILLS[strength] = { mask = bar.mask, edge = bar.edge, followFill = true }
end

-- A Shapes page family at its strength `size` (1-5) as a bar material; nil
-- draws square. Without the core's masks rounded bars and the second lean
-- stay square; a core before frame shapes version 2 has only today's slant.
function Art.BarMaterial(family, size, lean, followFill)
    if family ~= "slanted" and family ~= "rounded" then return nil end
    local bridge = NS.HostBridge
    local core = bridge and bridge.HasBarShapeMedia()
    if family == "slanted" then
        if not core then return lean ~= 2 and "DEFAULT" or nil end
        local frames = bridge.FrameShapes()
        local steps = frames and (tonumber(frames.version) or 1) >= 2 and SLANT_BARS[size] or SLANT_BARS[3]
        return steps[lean == 2 and 2 or 1]
    end
    return core and (followFill and ROUNDED_FILLS or ROUNDED_BARS)[size] or nil
end

local function Listed(shapes, id)
    for index = 1, #shapes do
        if shapes[index] == id then return true end
    end
    return false
end

-- The host icon shape of a family at its strength `size` (1-5)
-- (HostBridge.ApplyIconShape); a step the host does not list draws step 3's,
-- nil for square and on a host that draws neither.
function Art.IconShape(family, lean, size)
    local ids = ICON_SHAPES[family]
    local bridge = ids and NS.HostBridge
    local skins = bridge and bridge.IconSkins()
    local shapes = skins and skins.SHAPES
    if not shapes then return nil end
    local side = lean == 2 and 2 or 1
    local id = (ids[size] or ids[3])[side]
    if Listed(shapes, id) then return id end
    id = ids[3][side]
    if Listed(shapes, id) then return id end
end

-- What the target `id` draws, resolved again only after a shape setting changed (Shape.Revision): a warm read costs
-- one compare.
local follows = {}
local function Followed(id, trial)
    local Shape = NS.Shape
    if trial then
        local family = Shape.Family(id, trial)
        return { family = family, size = Shape.Strength(family), lean = Shape.Lean(id), explicit = trial ~= 1, revision = false }
    end
    local follow = follows[id]
    if not follow then
        follow = {}
        follows[id] = follow
    end
    local revision = Shape.Revision()
    if follow.revision ~= revision then
        follow.revision, follow.family, follow.size, follow.lean = revision, Shape.Family(id), Shape.Size(id), Shape.Lean(id)
        follow.explicit = Shape.IsExplicit(id)
    end
    return follow
end

-- The icon shape (IconShape) and bar material (BarMaterial) the target `id` follows. nil, nil: square. Resolved
-- apart from the window getters, which ask MSUF's media nothing.
function Art.Follow(id, trial)
    local follow = Followed(id, trial)
    if follow.art ~= follow.revision then
        follow.art, follow.icon = follow.revision, Art.IconShape(follow.family, follow.lean, follow.size)
        follow.bar = Art.BarMaterial(follow.family, follow.size, follow.lean)
    end
    return follow.icon, follow.bar
end

-- The window of a window-type module with its own target (Bags, Character panel, Group finder; lead decision D-W1)
-- as a Skin geometry, nil for square (the caller paints today's square art). An explicit own choice wins; Like
-- everything keeps the Skin's Round all windows (Skin.GetRoundedWindowGeometry, as before Shapes) unless Windows
-- and menus has an own shape (Shape.RoundsAllWindows), else the global family (Skin.GetWindowShape, nil without the
-- Skin or with Skin Suite windows off).
function Art.WindowFor(id, trial)
    local follow, skin = Followed(id, trial), NS.Skin
    if not follow.explicit and NS.Shape.RoundsAllWindows() then return skin.GetRoundedWindowGeometry() end
    return skin.GetWindowShape(follow.family, follow.size, follow.lean)
end

-- Its controls `height` px tall (Skin.GetOwnedControlGeometry): a Square it follows keeps the Skin's own control
-- shape (today's look), an own Square is nil (plain square art), Rounded follows Roundness, Slanted takes the lean.
-- Round all windows never shaped controls.
function Art.ControlFor(id, height, trial)
    local follow = Followed(id, trial)
    if follow.explicit and follow.family == "square" then return nil end
    return NS.Skin.GetOwnedControlGeometry(height, follow.family, follow.lean, follow.size)
end

local sliced = setmetatable({}, { __mode = "k" })
local function ApplySlice(region, path, rounded)
    if not rounded and not sliced[region] then return end
    local bridge = NS.HostBridge
    if bridge then bridge.ApplyBarShapeSlice(region, path) end
    sliced[region] = rounded or nil
end

function Art.SetMaskMedia(mask, material)
    local rounded = type(material) == "table"
    local texture = rounded and material.mask or SLANT_MASKS[material] or SUITE_MASK
    mask:SetTexture(texture, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    ApplySlice(mask, texture, rounded)
end

function Art.CreateMask(owner, material)
    local mask = owner:CreateMaskTexture()
    Art.SetMaskMedia(mask, material)
    mask:SetAllPoints(owner)
    return mask
end

function Art.SetRimMedia(rim, material)
    local rounded = type(material) == "table"
    local path = rounded and material.edge or SLANT_EDGES[material] or SUITE_EDGE
    rim:SetTexture(path)
    ApplySlice(rim, path, rounded)
end

function Art.CreateRim(owner, layer, sublevel, material)
    local rim = owner:CreateTexture(nil, layer, nil, sublevel)
    Art.SetRimMedia(rim, material)
    rim:SetAllPoints(owner)
    rim:Hide()
    return rim
end

-- Rounded fills can follow the native texture while the track stays full width. One-sided slants keep their
-- full-width taper and track the corresponding edge of the filled region.
function Art.FitFillMask(state, owner, fill)
    local direction = state.direction
    if type(direction) == "table" then
        local anchor = direction.followFill and fill or owner
        if state.fillAnchor ~= anchor or state.fillEdge then
            state.fillMask:ClearAllPoints()
            state.fillMask:SetAllPoints(anchor)
            state.fillAnchor, state.fillEdge, state.fillWidth = anchor, nil, nil
        end
        return
    end
    local edge = LEAD[direction]
    local width = edge ~= false and owner:GetWidth()
    if not NS.Finite(width) or width <= 0 then width = nil end
    edge = edge or "RIGHT"
    local mask = state.fillMask
    if state.fillAnchor ~= fill or state.fillEdge ~= edge or (width == nil) ~= (state.fillWidth == nil) then
        mask:ClearAllPoints()
        if width then
            mask:SetPoint(TOP[edge], fill, TOP[edge])
            mask:SetPoint(BOTTOM[edge], fill, BOTTOM[edge])
        else
            mask:SetAllPoints(fill)
        end
        state.fillAnchor, state.fillEdge = fill, edge
    end
    if width and state.fillWidth ~= width then mask:SetWidth(width) end
    state.fillWidth = width
end

local function Mask(texture, mask, enabled)
    if not texture then return end
    if enabled then texture:AddMaskTexture(mask) else texture:RemoveMaskTexture(mask) end
end

-- Masks `fill` and `pattern` to the moving fill and `...` to the whole bar,
-- creating the masks and rim on `owner` once. Returns true when the shape
-- turned on or off; the caller fits the fill mask (FitFillMask).
function Art.ApplyBar(owner, state, enabled, fill, pattern, material, ...)
    if enabled then
        if not state.mask then
            state.mask = Art.CreateMask(owner, material)
            state.fillMask = Art.CreateMask(owner, material)
            state.slantRim = Art.CreateRim(owner, "OVERLAY", 7, material)
        elseif state.direction ~= material then
            Art.SetMaskMedia(state.mask, material)
            Art.SetMaskMedia(state.fillMask, material)
            Art.SetRimMedia(state.slantRim, material)
        end
        state.direction = material
    end
    if enabled == (state.slanted == true) then return false end
    Mask(fill, state.fillMask, enabled)
    Mask(pattern, state.fillMask, enabled)
    for index = 1, select("#", ...) do
        Mask(select(index, ...), state.mask, enabled)
    end
    state.slanted = enabled
    if not enabled then state.slantRim:Hide() end
    return true
end

local bars = setmetatable({}, { __mode = "k" })
local observedBars = setmetatable({}, { __mode = "k" })

local function Refit(observer)
    local bar = observedBars[observer]
    local state = bars[bar]
    if state.slanted then Art.FitFillMask(state, bar, state.shapeFill) end
end

-- A bar whose regions combat refused: its latest request (fill and extras stay
-- the same for a bar), run by the one gate entry it queued once combat ends.
local pendingBars = setmetatable({}, { __mode = "k" })
local function ShapeAfterCombat(bar)
    local job = pendingBars[bar]
    pendingBars[bar] = nil
    if job then Art.ShapeBar(bar, unpack(job, 1, job.n)) end
end

-- Shapes a Suite bar with a BarMaterial (nil: square). `fill` is the moving
-- texture (a StatusBar's texture or a plain one) and `...` the textures that
-- span the bar; both stay the same for a bar. The same material again costs
-- one compare, and the fill mask of a one-sided slant refits when the bar's
-- size changes (rounded masks follow their anchors directly). A
-- bar combat refused takes the latest request after combat by itself.
function Art.ShapeBar(bar, material, fill, ...)
    local job = pendingBars[bar]
    if job then
        job[1], job[2] = material, fill
        return
    end
    local state = bars[bar]
    if state and state.shapeMaterial == material then return end
    local needObserve = type(material) == "string" and LEAD[material] ~= false
    local observe = needObserve and not (state and state.observer)
    if not state or observe then
        if not state and material == nil then return end
        local primitives = NS.AppearancePrimitives
        local combat = primitives.IsCombatLocked()
        if not primitives.Safety.CanCreateRegions(bar, not combat) then
            if combat then
                pendingBars[bar] = { n = select("#", ...) + 2, material, fill, ... }
                primitives.CombatGate.Initialize().RunOrDefer(bar, function() ShapeAfterCombat(bar) end)
            end
            return
        end
        state = state or { shapeFill = fill }
        bars[bar] = state
        if observe then
            local observer = CreateFrame("Frame", nil, bar)
            observer:SetAllPoints(bar)
            state.observer, observedBars[observer] = observer, bar
        end
    end
    if state.observer and state.observing ~= needObserve then
        state.observer:SetScript("OnSizeChanged", needObserve and Refit or nil)
        state.observing = needObserve
    end
    -- A size change refits the fill shaped last (a client may replace a StatusBar's fill texture).
    state.shapeMaterial, state.shapeFill = material, fill
    Art.ApplyBar(bar, state, material ~= nil, fill, nil, material, ...)
    if material ~= nil then Art.FitFillMask(state, bar, fill) end
end

-- The rim a shaped bar draws its border with (hidden until the caller shows it).
function Art.BarRim(bar)
    local state = bars[bar]
    return state and state.slantRim
end

-- Full track, including its empty part, for dividers created after ShapeBar.
function Art.BarTrackMask(bar)
    local state = bars[bar]
    return state and state.slanted and state.mask or nil
end

-- The mask of a shaped bar's moving fill, nil while the bar is square: an overlay drawn over the fill (a gloss)
-- adds it to keep the fill's shape.
function Art.BarFillMask(bar)
    local state = bars[bar]
    return state and state.slanted and state.fillMask or nil
end

-- Border textures of Suite icons and timer rows, drawn by MSUF's border styles. The band stays inside the owner's
-- rectangle, so neighbours never overlap; the art moves in by the look's inset. Where its eight pieces go:
local BORDER_PLACES = {
    behind = { layer = "BORDER", sublevel = -1 },               -- a glow: its inner half hides under the art
    front = { layer = "ARTWORK", sublevel = 7 },                -- over the art's edges
    masked = { layer = "ARTWORK", sublevel = 7 },               -- a shade, cut to a rounded icon
    row = { layer = "BACKGROUND", sublevel = -8, over = true }, -- over a timer row's fill
}
-- Border art draws its line in the outer 3/8 of its edge.
local LINE, HALF = .375, .5
local borderLooks = {}

-- Shared media borders asked for before their addon registered them: the modules that draw them refresh when they
-- arrive (S.Apply waits for the end of a fight). One no longer chosen costs one needless refresh.
local missing, listening = {}, false
local function BorderRegistered(_, kind, name)
    local key = kind == "border" and "LSM:" .. name
    if not key or not missing[key] then return end
    missing[key] = nil
    NS.Suite.Apply("cooldownManager")
    NS.Suite.Apply("playerAuras")
end
local function Await(key)
    missing[key] = true
    local media = not listening and NS.SharedMedia()
    if not media then return end
    listening = true
    media.RegisterCallback(Art, "LibSharedMedia_Registered", BorderRegistered)
end

-- The look of a border style key (MSUF's: SOLID, GLOW, LSM:<name>, ...) at a thickness in pixels for icons of
-- `shape`, or for a timer row (nil). One table per look, so readers compare looks by identity. nil draws the solid
-- border: SOLID, no thickness, an older host, missing media, or a shape square corners do not fit (its rings stay).
function Art.BorderLook(key, thickness, shape)
    if key == "" or key == "SOLID" or thickness <= 0 or not (shape == nil or Art.FitsBorder(shape)) then return nil end
    local styles = NS.HostBridge.BorderStyles()
    local texture = styles and styles.Resolve(key)
    if not texture then
        if styles and key:sub(1, 4) == "LSM:" then Await(key) end
        return nil
    end
    local glow, shade = key == "GLOW", styles.Placement(key) == "inner"
    local place = glow and "behind" or not shape and "row" or shade and shape ~= "RECTANGLE" and "masked" or "front"
    local edge, mask = styles.EdgeSize(key, thickness), place == "masked" and shape or nil
    local inset = shade and 0 or math.floor(edge * (glow and HALF or LINE) + .5)
    local row = shape == nil
    local signature = table.concat({ texture, edge, inset, place, mask or "", row and "row" or "" }, "\031")
    local look = borderLooks[signature]
    if not look then
        look = { texture = texture, edge = edge, inset = inset, place = place, shape = mask, row = row, signature = signature }
        borderLooks[signature] = look
    end
    return look
end

-- Whether icons of `shape` take a border texture.
function Art.FitsBorder(shape)
    return shape == "RECTANGLE" or shape:sub(1, 7) == "ROUNDED"
end

-- The edge of a look on an owner this big, and how far the art moves in for it, both in pixels: the corners of a
-- thick border never cross, and the art stays on a low row. A timer row's fill starts after its square icon and the
-- gap (2): the band leaves it a third of that length.
function Art.FitBorder(look, width, height, px)
    local short = math.min(width, height)
    local room = short / 2
    if look.row then room = math.min(room, (math.max(width, height) - short - 2) * 2 / 3) end
    local edge = math.min(look.edge, math.max(1, math.floor(room / px)))
    return edge, edge == look.edge and look.inset or math.floor(look.inset * edge / look.edge)
end

-- Draws `look` on a surface { owner, anchor (the icon texture), over (a frame above a row's fill), layer (one layer
-- for every place) }, which keeps the pieces of each place; nil hides them. width, height: the owner's size, px: one
-- pixel, all in UI units.
function Art.PaintBorder(surface, look, width, height, px, r, g, b, a)
    local shown, place = surface.shown, look and look.place
    if shown and shown ~= place then
        NS.HostBridge.BorderStyles().Hide(surface[shown])
        surface.shown = nil
    end
    if not look then return end
    local styles, spec, pieces = NS.HostBridge.BorderStyles(), BORDER_PLACES[place], surface[place]
    if spec.over and not surface.over then spec = BORDER_PLACES.front end
    if pieces then
        styles.SetTexture(pieces, look.texture)
    else
        pieces = styles.Create(spec.over and surface.over or surface.owner, surface.layer or spec.layer, spec.sublevel, look.texture)
        surface[place] = pieces
    end
    local edge = px * (Art.FitBorder(look, width, height, px))
    styles.Apply(pieces, surface.owner, edge, width, height, r, g, b, a, edge / 2)
    if look.shape then NS.HostBridge.ApplyIconShape(surface.owner, look.shape, surface.anchor, nil, unpack(pieces, 1, 8)) end
    surface.shown = place
end
