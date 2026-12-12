local _, P = ...
local Samples = {}
P.MenuSamples = Samples
-- The damage meter's sample lives in its editor page now (DamageMeterPreviewNav.lua).

-- A part the preview has no handle for (a list pick, an element a setting hid): the host's selection bar names it
-- until a handle takes the selection; nil or the page's whole-object part drops the name. A host without
-- SB.NamePart keeps saying "No element selected". The Minimap, Chat and Damage Meter previews call it.
function P.NamePreviewPart(box, mod, partKey)
    local bar = P.M.PreviewSelectionBar
    if not (bar and bar.NamePart) then return end
    bar.NamePart(box, partKey and partKey ~= mod.spec.global and mod.registry.Label(partKey) or nil)
end
