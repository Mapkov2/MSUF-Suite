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
assert(W.map.mask:match("Minimap\\Rounded2%.tga$"), "the minimap's own Rounded did not cut the map")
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

assert(S.Set("minimap", "uiShape", 1) and S.Set("shapes", "family", 3) and S.Set("shapes", "size", 3))
W.Step()
assert(W.map.mask:match("Minimap\\Slant1_3%.tga$"), "Like everything did not follow the global Slanted, Large")

assert(S.Set("minimap", "shape", 2))
W.Step()
assert(W.map.mask == MM.MASKS[2], "the own Circle lost to the global family")
assert(S.Set("minimap", "shape", 3))
W.Step()
assert(W.map.mask == MM.MASKS[3], "the own Wide lost to the global family")
print("Minimap Shapes: family masks and rings on change, own Circle and Wide, no re-cut on other edits passed")
