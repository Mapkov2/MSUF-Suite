local _, NS = ...
local S = NS.Suite

-- Owned Minimap layout anchors stay alive when their owners are moved.
local dock = { mapChanged = "MSUFSuite.MinimapDock.MapChanged", footerChanged = "MSUFSuite.MinimapDock.FooterChanged" }
S.MinimapDock = dock
function dock.Anchor(includeFooter)
    if dock.map then return includeFooter and dock.footer or dock.map end
end

function dock.SetMap(frame)
    if dock.map == frame then return end
    dock.map, dock.footer = frame, nil
    EventRegistry:TriggerEvent(dock.mapChanged)
end

function dock.SetFooter(frame)
    if dock.footer == frame then return end
    dock.footer = frame
    EventRegistry:TriggerEvent(dock.footerChanged)
end
