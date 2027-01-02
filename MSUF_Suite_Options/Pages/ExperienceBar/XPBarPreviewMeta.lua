local _, P = ...
-- Preview geometry of the Experience bar tab (Suite pattern v2). Data only, built on the first call;
-- Pages/HUD/HUDIndicatorPreview.lua feeds it to Pages/HUD/HUDPreviewGeometry.lua (grips, exact values) and the
-- layer popup (Menu/PreviewLayerMenu.lua). Field format: Pages/HUD/HUDPreviewMeta.lua. The sample is the runtime
-- painter (S.DrawExperienceBarPreview, MSUF_Suite_QualityOfLife/Experience/ExperienceBar.lua); the seven texts are
-- handles (XPBarPreviewEditor.lua Add: the ids of MSUF_Suite/Core/ExperienceBarLayout.lua Texts), the whole bar is
-- the hit target "displayStyle".
-- Motion: none. The runtime repaints on events only (PLAYER_XP_UPDATE, zone change, hover); no OnUpdate,
-- ticker or animation group, so this tab never arms the animation driver.
local Meta = {}
P.XPBarPreviewMeta = Meta

local function Handles()
    local list = {
        displayStyle = { part = "whole", move = { x = "x", y = "y" }, screen = true,
            resize = { width = "width", height = "height" }, layer = "layer", grow = "@point", limits = "catalog",
            step = { width = 5 }, note = "grip deltas divide by the host's scale in the stage (HUDIndicatorPreview HostUnit); "
                .. "scale stays a control; layer -1 = Auto (the layer popup)" },
        petXP = { part = "petXP", move = { x = "petX", y = "petY" }, screen = true,
            resize = { width = "petWidth", height = "petHeight" }, grow = "@petPoint", limits = "catalog",
            step = { width = 5 } },
        panel = { part = "background" }, fill = { part = "fill" },
        rested = { part = "rested" }, segments = { part = "divisions" },
        questXPStrip = { part = "questXP" }, edges = { part = "outline",
            note = "borderSize stays a number field (line thickness)" },
    }
    for _, spec in ipairs(P.Suite.ExperienceBarLayout.Texts) do
        list[spec.id] = { part = spec.id, move = { x = spec.prefix .. "X", y = spec.prefix .. "Y" },
            resize = { size = spec.prefix .. "Size" }, font = true, grow = spec.point, limits = "catalog",
            note = "size 0 = automatic: the grip writes a number, the selection bar field also takes 0" }
    end
    return list
end

-- The handle table, made once; nothing animates on this tab (Motion has no entries).
Meta.Motion = function() end
function Meta.Handles()
    if not Meta.list then Meta.list = Handles() end
    return Meta.list
end
