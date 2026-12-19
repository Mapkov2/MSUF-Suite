local _, Suite = ...
-- More steps of Menu2's widget protocol (HostBridgeMenu.lua) for controls the
-- Suite draws itself: a choice control (the 3x3 anchor grid,
-- MSUF_Suite_Options/Menu/AnchorGrid*.lua), which Menu2 reads as one of its
-- dropdowns (kind, title and search text, and the value handler its list rows
-- and older runtime catalogs call), the row a dropdown's list has in focus,
-- and the click a fold plays. Every adapter
-- gets the same functions, on a v2 host and on the legacy field writes alike,
-- and they stay out of HostBridge.MENU_NAMES, so a current v2 host keeps its
-- host adapter.
local HostBridge = Suite.HostBridge

-- A Suite-drawn control speaking Menu2's dropdown protocol: Menu2's own
-- dropdown sets these three fields when it builds (MSUF_Menu2_Dropdowns.lua).
local function AdoptChoiceControl(widget, title, label)
    widget._msuf2ControlKind, widget._msuf2Title = "dropdown", title
    title._msuf2SearchText = label
    return widget
end

-- Menu2's dropdown keeps its bound handler in this field.
local function SetChoiceHandler(widget, handler)
    widget._msuf2OnValueChanged = handler
    return widget
end

-- Menu2's open list calls focus(item) with the row under the pointer or the
-- keyboard (its value entry) and focus(nil, leaving) when none is: leaving is
-- true when the pointer left a row, nil when the list closes or loses focus.
-- Moving through the list writes nothing (MSUF_Menu2_Dropdowns.lua
-- FocusDropdownRow). A host without it never calls focus.
local function SetDropdownFocus(widget, focus)
    widget._msuf2DropdownFocus = focus
    return widget
end

-- The click Menu2 plays when one of its folds opens or closes
-- (MSUF_Menu2_Widgets.lua W.PlayMenuClickSound, which honours the host's
-- "mute menu sounds" option), for the folds the Suite draws itself. A host
-- without it plays the same sound kit.
local CLICK_SOUND = "IG_MAINMENU_OPTION_CHECKBOX_ON"
local function MenuClickSound(M)
    local widgets = M.Widgets
    local hostClick = type(widgets) == "table" and widgets.PlayMenuClickSound or nil
    return function()
        if hostClick then return hostClick() end
        local kit = SOUNDKIT[CLICK_SOUND]
        if kit then PlaySound(kit) end
    end
end

-- The adapter accessor stays the one HostBridgeMenu.lua defines; each adapter
-- it builds (once per Menu2 table) gains these steps on first use.
local Menu2 = HostBridge.Menu2
function HostBridge.Menu2(M)
    local adapter = Menu2(M)
    if adapter.AdoptChoiceControl == nil then
        adapter.AdoptChoiceControl, adapter.SetChoiceHandler = AdoptChoiceControl, SetChoiceHandler
        adapter.SetDropdownFocus = SetDropdownFocus
        adapter.PlayMenuClickSound = MenuClickSound(M)
    end
    return adapter
end
