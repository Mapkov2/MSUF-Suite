local _, P = ...
-- The preview's hover feedback (the preview is the true plate: a part that is
-- off is not drawn).
-- Hovering a part (on the canvas or its row in the parts list) outlines it,
-- except the health bar: there the sample shows what the game shows under
-- the mouse (the mouseover wash and the mouseover ring,
-- NameplatesPreviewExtras.Hover), never a blue edit outline on that ring.
local Ghosts = {}
P.NameplatesEditorGhosts = Ghosts

function Ghosts.Hover(_, handle, entering)
    if not handle then return end
    if P.NameplatesPreviewExtras.Hover(handle, entering) then return end
    handle.outline(entering and 1 or 0, "4ebaff")
end
