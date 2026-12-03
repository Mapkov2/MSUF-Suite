local _, Suite = ...
-- MSUF 7.0's one layer system (MSUF_Menu2_LayerOverview.lua): the addon-wide 0-30 layer overview and the
-- two-squares shortcut button that opens it with one element selected. The Suite draws no layer popup of its
-- own on a host that has them: HM.LayerShortcut(parent, focus, opts) builds the host's button and
-- HM.ShowLayers(anchor, focus) opens the overview. Both are nil on an older host (the Suite keeps its own
-- layer menu there). focus is what the host takes: a row id, a descriptor with its related rows, or
-- { resolve = function() ... end } (HOST_API_SPEC.md, "Optional layer shortcut and focused layer overview").
local HostBridge = Suite.HostBridge

-- The adapter accessor stays the one HostBridgeMenu.lua defines (HostBridgeChoice.lua wraps it the same way);
-- each adapter it builds (once per Menu2 table) gains the two steps when the host has them.
local Menu2 = HostBridge.Menu2
function HostBridge.Menu2(M)
    local adapter = Menu2(M)
    if adapter.layerBridge then return adapter end
    adapter.layerBridge = true
    local create, show = M.CreateLayerShortcut, M.ShowLayerOverview
    if create and show then
        adapter.LayerShortcut, adapter.ShowLayers = create, show
        -- A shortcut toggles on a second click. An exact search result always opens with its own focus.
        adapter.FocusLayers = function(anchor, focus)
            local popup = show(anchor, focus)
            if popup and popup.IsShown and not popup:IsShown() then show(anchor, focus) end
        end
    end
    return adapter
end
