local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
-- The minimap target of STYLE > Shapes: a Square map takes its family's mask and ring art once per shape change,
-- Circle and Wide keep their own, and an unrelated edit re-cuts nothing.
local W = H.New(root, "Mainline")
H.Enable(W, { captured = true, size = 200, shape = 1, borderSize = 2, borderAlpha = 100 })
W.Step()
local MM, S = W.MM, W.S
local SQUARE_MASK = MM.MASKS[1]
assert(W.map.mask == SQUARE_MASK and not MM.disc:IsShown(), "Square changed while every shape is Square")

assert(S.Set("minimap", "uiShape", 3))
W.Step()
assert(W.map.mask:match("Minimap\\Rounded16%.tga$"), "the minimap's own Rounded did not cut the map")
assert(MM.disc:IsShown() and MM.disc.texture == W.map.mask, "the border ring did not follow the map's corners")
local cuts = W.calls.mask
assert(S.Set("minimap", "mapOpacity", 80))
W.Step()
assert(W.calls.mask == cuts, "an unrelated edit cut the map again")
-- Plates and rings repaint only when their shape or colour changed (MinimapStyle.PaintPlate, PaintRing).
do
    local Style, Skin, paints = W.Suite.MinimapStyle, W.Suite.Skin, 0
    local fill, shapeTexture = Skin.PaintPanelFill, Skin.ShapeOwnedTexture
    Skin.PaintPanelFill = function() paints = paints + 1 end
    Skin.ShapeOwnedTexture = function() paints = paints + 1 end
    local plate, geometry, ring = MM.host:CreateTexture(), {}, nil
    for _ = 1, 3 do
        Style.PaintPlate(plate, geometry, .1, .2, .3, 1)
        ring = Style.PaintRing(MM.host, ring, geometry, .1, .2, .3)
    end
    assert(paints == 2 and ring:IsShown(), "an unchanged minimap plate or ring painted again")
    Style.PaintPlate(plate, geometry, .4, .2, .3, 1)
    assert(paints == 3, "a new plate colour was not painted")
    Skin.PaintPanelFill, Skin.ShapeOwnedTexture = fill, shapeTexture
end

assert(S.Set("minimap", "uiShape", 1) and S.Set("shapes", "family", 3) and S.Set("shapes", "slant", 5))
W.Step()
assert(W.map.mask:match("Minimap\\Slant1_24%.tga$"), "Like everything did not follow the global Slanted, Steep")

assert(S.Set("minimap", "shape", 2))
W.Step()
assert(W.map.mask == MM.MASKS[2], "the own Circle lost to the global family")
assert(S.Set("minimap", "shape", 3))
W.Step()
assert(W.map.mask == MM.MASKS[3], "the own Wide lost to the global family")

-- An icon skin on a shaped map: the skin's art for the map's shape, else the map's own ring of the shape, never a
-- square frame; Square and Circle keep today's looks.
do
    local paints, looks = {}, { RECTANGLE = { "RECTANGLE" }, CIRCLE = { "CIRCLE" }, ROUNDED = { "ROUNDED" } }
    local SW = H.New(root, "Mainline", { beforeModules = function(world)
        local bridge = world.Suite.HostBridge
        bridge.IconSkins = function() return { SHAPES = { "RECTANGLE", "CIRCLE", "ROUNDED", "SLANTED", "SLANTED_MIRROR" } } end
        bridge.IconSkinLook = function(choice, shape) return choice ~= "CUSTOM" and looks[shape] or nil end
        bridge.PaintIconSkin = function(_, look) paints[#paints + 1] = look or false return look ~= nil end
        bridge.IconSkinOutset = function() return 0, 0 end
        bridge.WatchIconSkins = function() end
    end })
    H.Enable(SW, { captured = true, size = 200, shape = 1, borderSize = 2, borderAlpha = 100, iconSkin = "DEFAULT" })
    SW.Step()
    local SM = SW.MM
    assert(paints[#paints] == looks.RECTANGLE and SW.map.mask == SM.MASKS[1] and not SM.disc:IsShown(),
        "a skinned Square map changed")
    assert(SW.S.Set("minimap", "uiShape", 3))
    SW.Step()
    assert(paints[#paints] == looks.ROUNDED and SW.map.mask:match("Rounded16%.tga$") and not SM.disc:IsShown(),
        "a Rounded map did not take the skin's rounded art")
    local count = #paints
    SW.M:Refresh()
    SW.Step()
    assert(#paints == count, "an unchanged skinned Rounded map painted its skin again")
    assert(SW.S.Set("minimap", "uiShape", 4))
    SW.Step()
    assert(paints[#paints] == false and SW.map.mask:match("Slant1_16%.tga$") and SM.disc:IsShown()
        and SM.disc.texture == SW.map.mask, "a Slanted map without skin art kept a square frame or lost its ring")
    assert(SW.S.Set("minimap", "shape", 2))
    SW.Step()
    assert(paints[#paints] == looks.CIRCLE and SW.map.mask == SM.MASKS[2], "a skinned Circle map changed")
end
print("Minimap Shapes: family masks and rings on change, own Circle and Wide, icon skins, no re-cut on other edits passed")
