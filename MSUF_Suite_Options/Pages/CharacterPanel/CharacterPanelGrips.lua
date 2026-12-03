local _, P = ...
-- The Character Panel tab's resize grips and exact values (Suite pattern v2, owner rule 3), on the full
-- preview's header fields: the selected field (portrait, name, level ...) shows the grips of its size
-- (Pages/HUD/HUDPreviewGeometry.lua with CharacterPanelPreviewMeta) and its X, Y and size as number
-- fields in the row under the preview. The fields stay the preview kit's handles (drag and arrow keys
-- move them, CharacterPreviewHandles.lua); the grips only resize. The reputation bars' 2-8 px height stays
-- a number field (a line thickness: no frame to grab).
--   P.CharacterPanelGrips.Attach(ui, repaint)  once, with the full preview (CharacterPanelEditor.lua)
--   ui.grips.Sync(ui, handle)                  after every selection change of the preview's handles
-- Performance: nothing per frame; the grips run only during a gesture.
local Grips = {}
P.CharacterPanelGrips = Grips
local ID, FIELD, GAP = "characterPanel", "field", 4

function Grips.Sync(ui, handle)
    local geo = ui.grips and ui.grips.geo
    if not geo then return end
    local id = handle and handle.group == FIELD and handle:IsVisible() and handle.spec and handle.spec.id or nil
    local entry = id and geo.opts.meta[id]
    if not entry then id = nil end
    -- The kit's field is the geometry handle itself (no second hit target over it: it would eat the drag).
    if id then handle.id, handle.entry, geo.buttons[id] = id, entry, handle end
    if geo.selected == id then geo:Refresh() else geo:Select(id, true) end
end

function Grips.Attach(ui, repaint, onHeight)
    local Geometry = P.HUDPreviewGeometry
    if ui.grips or not (Geometry and P.CharacterPanelPreviewMeta and P.PreviewResize) then return end
    local geo = Geometry.New({ module = ID, meta = P.CharacterPanelPreviewMeta.Handles(), layer = ui.host,
        paint = repaint })
    local strip = geo:Values(ui.ctx, ui.host, ui.host:GetWidth(), onHeight)
    strip:SetPoint("TOPLEFT", ui.earlier, "BOTTOMLEFT", 0, -GAP)
    ui.grips = { geo = geo, Sync = Grips.Sync }
end
