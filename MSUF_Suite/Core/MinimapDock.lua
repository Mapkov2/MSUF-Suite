local _, NS = ...
local S = NS.Suite

-- Owned Minimap layout anchors stay alive when their owners are moved.
local dock = { mapChanged = "MSUFSuite.MinimapDock.MapChanged", footerChanged = "MSUFSuite.MinimapDock.FooterChanged" }
S.MinimapDock = dock
function dock.Anchor(includeFooter)
    if dock.map then return includeFooter and (dock.meterFooter or dock.footer) or dock.map end
end

-- The tracker follows the last panel. The meter itself can only follow
-- the data bars, never the tracker or its own previous position.
function dock.SetMeterFooter(frame)
    if dock.meterFooter == frame then return end
    dock.meterFooter = frame
    EventRegistry:TriggerEvent(dock.footerChanged)
end

-- A map can be claimed before or after the load-on-demand meter.
function dock.SetMeter(window, side, gap)
    local previous = dock.meter
    dock.meter = window and window > 1 and window - 1 or nil
    dock.side, dock.gap = side, gap
    if dock.map and (previous or dock.meter) and S.RefreshMinimapMeter then S.RefreshMinimapMeter() end
end

function dock.SetMap(frame)
    if dock.map == frame then return end
    dock.map, dock.footer, dock.meterFooter = frame, nil, nil
    EventRegistry:TriggerEvent(dock.mapChanged)
    if dock.meter and S.RefreshMinimapMeter then S.RefreshMinimapMeter() end
end

function dock.SetFooter(frame)
    if dock.footer == frame then return end
    dock.footer = frame
    EventRegistry:TriggerEvent(dock.footerChanged)
    if dock.meter and (dock.side == 2 or dock.side == 4) and S.RefreshMinimapMeter then S.RefreshMinimapMeter() end
end
