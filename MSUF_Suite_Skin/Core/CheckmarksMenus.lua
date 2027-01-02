local _, NS = ...

-- Checkmarks in Blizzard's menus (see Checkmarks.lua): modern dropdown
-- popups, the Settings category list, tabs and control rows, and the legacy
-- UIDropDownMenu lists. Each registration is reversible and bound to the
-- owner that asked for it.
local Checkmarks = NS.Checkmarks
-- Checkmarks.lua's private helpers: taken off NS again, so nothing internal
-- stays reachable through _G.MapkoSkin.
local Shared = NS.CheckmarksShared
NS.CheckmarksShared = nil
local Safety = NS.Safety
local BlizzardYellow = NS.BlizzardYellow
local Field = Shared.Field
local Getter = Shared.Getter
local CanTrack = Shared.CanTrack
local OwnerSet = Shared.OwnerSet
local WalkControlTree = Shared.WalkControlTree
local Noop = function() end
local ApplyTexture = Shared.ApplyTexture or Noop
local RestoreOwnedTexture = Shared.RestoreOwnedTexture or Noop
local FocusOpen, FocusClose, FocusRelease = function() end, function() end, function() end
local focusSerial = 0
function Checkmarks.SetMenuFocusProvider(open, close, release)
    FocusOpen, FocusClose, FocusRelease = open, close, release
end

local function LooksLikeDropdown(button)
    return button and type(button.RegisterCallback) == "function"
        and type(button.UnregisterCallback) == "function"
        and type(button.IsMenuOpen) == "function"
        and type(button.GetMenuDescription) == "function"
end

Checkmarks.IsDropdown = LooksLikeDropdown

------------------------------------------------------------------ dropdown popups
-- Blizzard pools the same MenuTemplateBase frames across unrelated dropdowns.
-- A shared owner prevents disabling dropdown A from hiding a pooled popup
-- currently reused by dropdown B.
local DROPDOWN_MENU_OWNER = "blizzard-dropdown-menus"

local DROPDOWN_POPUP_SPEC = {
    role = "popup",
    radius = 6,
    inset = 0,
    maxDepth = 6,
    maxNodes = 320,
    menuPopup = true,
    fadeOnly = true,
    registerDynamicRows = true,
    allowImplicitProtected = true,
}

-- DropdownButtonMixin passes the registration owner (the state) first.
local function OnMenuOpen(state, dropdown)
    if not NS.DB or not NS.DB.enabled then return end
    dropdown = dropdown or state.button
    BlizzardYellow.TrackDropdown(dropdown)
    ApplyTexture(Field(dropdown, "Arrow"), state.owner)
    local menu = Field(dropdown, "menu")
    focusSerial = focusSerial + 1
    FocusOpen(state, dropdown, menu)
    if not menu or not CanTrack(menu) then return end
    -- Modern Blizzard_Menu proxies are compositor-managed: existing
    -- check/text regions remain safe to tint, but owned Surface creation is
    -- forbidden for their lifetime.
    if not Safety.IsCompositorManaged(menu) then
        NS.GenericWindows.ApplyFrame(menu, state.menuOwner, DROPDOWN_POPUP_SPEC)
    end
    if Safety.IsCompositorManaged(menu)
        and NS.NativeMenuRows.Track(dropdown, menu, state.menuOwner) then return end
    Checkmarks.TrackFrame(menu, state.menuOwner)
end

local function OnMenuClose(state, _, menu)
    NS.NativeMenuRows.Close(state.button)
    FocusClose(state, menu)
end

function Checkmarks.UntrackDropdown(button)
    local state = Checkmarks.dropdowns[button]
    if not state then return false end
    NS.NativeMenuRows.Close(button, true)
    FocusRelease(state)
    RestoreOwnedTexture(Field(button, "Arrow"), state.owner)
    if type(button.UnregisterCallback) == "function" then
        button:UnregisterCallback(state.event, state)
        button:UnregisterCallback(state.closeEvent, state)
    end
    Checkmarks.dropdowns[button] = nil
    local ownerSet = Checkmarks.owners[state.owner]
    if ownerSet then ownerSet[button] = nil end
    if not next(Checkmarks.dropdowns) then
        NS.GenericWindows.Disable(DROPDOWN_MENU_OWNER)
    end
    return true
end

-- Native dropdowns restore their normal gold on hover, press and menu edges.
-- Keep the hook installation separate from its current Settings owner.
local settingsOwners = setmetatable({}, { __mode = "kv" })
local function ActiveSettings(control)
    local state = settingsOwners[control]
    if state and state.active and NS.DB and NS.DB.enabled and CanTrack(control) then return state end
end

local function PaintSettingButton(state, button)
    local label = Field(button, "Text") or Getter(button, "GetFontString")
    if label then
        local role = Safety.Read(button, "IsEnabled") == false and "disabled" or "text"
        BlizzardYellow.SetSettingsText(state.labels, label, role)
    end
end

-- Keep one post-hook per adopted control; released owners leave it inert.
local dropdownStateHooks = setmetatable({}, { __mode = "k" })
local function OnDropdownStateChanged(button)
    local settings = ActiveSettings(button)
    if settings then PaintSettingButton(settings, button) end
    local state = Checkmarks.dropdowns[button]
    if not state or not CanTrack(button) or not NS.DB or not NS.DB.enabled then return end
    BlizzardYellow.TrackDropdown(button)
    ApplyTexture(Field(button, "Arrow"), state.owner)
end

local function TrackDropdownState(button)
    if dropdownStateHooks[button] or not Safety.HasMethod(button, "OnButtonStateChanged") then return end
    hooksecurefunc(button, "OnButtonStateChanged", Safety.Isolated(OnDropdownStateChanged))
    dropdownStateHooks[button] = true
end

function Checkmarks.TrackDropdown(button, owner)
    -- The second result is the shape for this visit. A refused access
    -- supplies no classification. Do not retain it across visits.
    if not CanTrack(button) then return false end
    if not LooksLikeDropdown(button) then return false, false end
    -- Blizzard_Menu (DropdownButton.lua) loads first on Retail and Forever.
    local event = DropdownButtonMixin.Event.OnMenuOpen
    local closeEvent = DropdownButtonMixin.Event.OnMenuClose
    BlizzardYellow.TrackDropdown(button)
    ApplyTexture(Field(button, "Arrow"), owner)
    TrackDropdownState(button)
    local existing = Checkmarks.dropdowns[button]
    if existing and existing.owner == owner and existing.event == event then
        return true, true
    end
    if existing then Checkmarks.UntrackDropdown(button) end

    local state = { owner = owner, event = event, closeEvent = closeEvent, menuOwner = DROPDOWN_MENU_OWNER, button = button }
    button:RegisterCallback(event, OnMenuOpen, state)
    button:RegisterCallback(closeEvent, OnMenuClose, state)
    Checkmarks.dropdowns[button] = state
    local ownerSet = OwnerSet(owner)
    if ownerSet then ownerSet[button] = true end
    return true, true
end

------------------------------------------------------------------ Settings panel
local SETTINGS_CATEGORY_EVENT = "Settings.CategoryChanged"
local SETTINGS_TAB_KEYS = { "GameTab", "AddOnsTab" }

-- ControlSkin loads after this file. Bind both immutable selections on first
-- use so SwitchFixedSelection can toggle warm rows without rebuilding surfaces.
local categorySpecs = {}
local function EnsureCategorySpecs()
    if categorySpecs[true] then return categorySpecs end
    for _, active in ipairs({ false, true }) do
        categorySpecs[active] = NS.ControlSkin.MarkFixedButtonSpec({
            role = "navigation",
            activeRole = "navigationActive",
            active = active,
            useControlShape = true,
            pillHeight = 20,
            radius = 4,
            inset = 2, -- Leave room for the scrollbar anchored at the viewport edge.
            listItem = true,
            activeEdge = true,
            allowImplicitProtected = true,
        }, true)
    end
    return categorySpecs
end

local function CategorySelected(texture)
    if Safety.Read(texture, "GetAtlas") ~= "Options_List_Active" then return false end
    local shown = Safety.Read(texture, "IsShown")
    return shown == nil or shown == true
end

-- Only watch the Settings templates. Pooled menu entries and global font
-- objects have no Settings owner and never receive any of these hooks.
local settingsTextHooks = setmetatable({}, { __mode = "k" })
local sliderLabels = { "LeftText", "RightText", "TopText", "MinText", "MaxText" }

local function WatchSetting(state, control, method, handler)
    if not CanTrack(control) or NS.IsCombatLocked() then return end
    if settingsTextHooks[control] and settingsOwners[control] == state then return end
    if not settingsTextHooks[control] then
        if not Safety.HasMethod(control, method) then return end
        hooksecurefunc(control, method, Safety.Isolated(handler))
        settingsTextHooks[control] = true
    end
    settingsOwners[control] = state
end

local function OnSettingButtonChanged(button)
    local state = ActiveSettings(button)
    if state then PaintSettingButton(state, button) end
end

local function TrackSettingButton(state, button)
    if not CanTrack(button) then return end
    PaintSettingButton(state, button)
    if NS.IsCombatLocked() then return end
    settingsOwners[button] = state
    if not settingsTextHooks[button] and Safety.HasMethod(button, "HookScript") then
        local handler = Safety.Isolated(OnSettingButtonChanged)
        button:HookScript("OnEnter", handler)
        button:HookScript("OnLeave", handler)
        if Safety.Read(button, "GetScript", "OnEnable") ~= nil then button:HookScript("OnEnable", handler) end
        if Safety.Read(button, "GetScript", "OnDisable") ~= nil then button:HookScript("OnDisable", handler) end
        settingsTextHooks[button] = true
    end
end

local function PaintSlider(state, slider, enabled)
    local role = enabled == false and "disabled" or "text"
    for i = 1, #sliderLabels do
        local label = Field(slider, sliderLabels[i])
        if label then BlizzardYellow.SetSettingsText(state.labels, label, role, true) end
    end
end

local function PaintSettingsControl(state, root, enabled)
    local role = enabled == false and "disabled" or "text"
    local text = Field(root, "Text")
    if text then BlizzardYellow.SetSettingsText(state.labels, text, role) end
    local title = Field(root, "Title")
    if title then BlizzardYellow.SetSettingsText(state.labels, title, "title") end
    local button = Field(root, "Button")
    if button then TrackSettingButton(state, button) end
    local button1 = Field(root, "Button1")
    if button1 then
        local label = Field(root, "Label")
        if label then BlizzardYellow.SetSettingsText(state.labels, label, role) end
        TrackSettingButton(state, button1)
        local button2 = Field(root, "Button2")
        if button2 then TrackSettingButton(state, button2) end
    end
    local control = Field(root, "Control")
    if control then
        local label = Field(control, "Label")
        if label then BlizzardYellow.SetSettingsText(state.labels, label, role) end
    end
    local dropdown = (control and Field(control, "Dropdown")) or Field(root, "Dropdown")
    if dropdown and CanTrack(dropdown) then
        PaintSettingButton(state, dropdown)
        if not NS.IsCombatLocked() then
            settingsOwners[dropdown] = state
            TrackDropdownState(dropdown)
        end
    end
end

local function OnCategoryStateChanged(row)
    local state = ActiveSettings(row)
    if state then BlizzardYellow.SetSettingsText(state.labels, Field(row, "Label"), "text") end
end

local function SkinSettingsCategoryRow(state, row, full)
    if not state.active or not NS.DB or not NS.DB.enabled
        or not row or not CanTrack(row) then
        return false
    end
    local label = Field(row, "Label")
    if label then
        WatchSetting(state, row, "UpdateStateInternal", OnCategoryStateChanged)
        BlizzardYellow.SetSettingsText(state.labels, label, "text")
    end
    -- The Settings ScrollBox dispatches its header and spacer Frame templates
    -- through the same initializer callback as actual category Buttons. Only
    -- SettingsCategoryListButtonTemplate owns this selection texture.
    local texture = Field(row, "Texture")
    if not CanTrack(texture) then return false end
    local selected = CategorySelected(texture)
    local specs = EnsureCategorySpecs()
    local spec = specs[selected]
    -- Blizzard can reset slots, colors and the selection texture independently.
    -- Only reuse a current surface if its native bindings can be repaired.
    if not NS.IsCombatLocked() then
        local warm = NS.ControlSkin.IsWarm(row, state.owner, spec)
        if (warm or NS.ControlSkin.SwitchFixedSelection(row, state.owner, specs, selected))
            and NS.ControlSkin.RepairBindings(row) then
            if full or not warm or Safety.Read(texture, "GetAlpha") ~= 0 then NS.Cosmetics.Fade(texture, state.owner) end
            if full then Checkmarks.TrackButton(Field(row, "Toggle"), state.owner) end
            return true
        end
    end
    NS.Cosmetics.Fade(texture, state.owner)
    Checkmarks.TrackButton(Field(row, "Toggle"), state.owner)
    return NS.ControlSkin.ApplyButton(row, state.owner, spec) ~= nil
end

local function TrackSettingsButton(button, owner)
    return Checkmarks.TrackButton(button, owner)
end

local function OnSettingsTextStateChanged(control, enabled)
    if not Safety.Public(enabled) then return end
    local state = ActiveSettings(control)
    if state then PaintSettingsControl(state, control, enabled) end
end

local function OnSliderStateChanged(slider, enabled)
    if not Safety.Public(enabled) then return end
    local state = ActiveSettings(slider)
    if state then PaintSlider(state, slider, enabled) end
end

local function TrackSettingsControlTree(state, root)
    if not state or not state.active or not CanTrack(root) then return false end
    WatchSetting(state, root, "DisplayEnabled", OnSettingsTextStateChanged)
    local slider = Field(root, "SliderWithSteppers")
    if slider then WatchSetting(state, slider, "SetEnabled", OnSliderStateChanged) end
    local control = Field(root, "Control")
    local dropdown = (control and Field(control, "Dropdown")) or Field(root, "Dropdown")
    local enabled = Safety.Read(Field(root, "Checkbox") or dropdown or Field(root, "Button"), "IsEnabled")
    if slider then
        local active = Safety.Read(slider, "IsSliderEnabled")
        PaintSlider(state, slider, active)
        if enabled == nil then enabled = active end
    end
    PaintSettingsControl(state, root, enabled)
    return (WalkControlTree(root, state.owner, 4, 96, false, TrackSettingsButton))
end

-- ScrollBox:ForEachFrame passes only the row; the walked state rides along
-- here instead of in a closure per walk.
local walkingState, skipFreshRows, walkingFull

local function SkinWalkedCategoryRow(row)
    SkinSettingsCategoryRow(walkingState, row, walkingFull)
end

local function TrackWalkedControlRow(row)
    if skipFreshRows and skipFreshRows[row] then return end
    TrackSettingsControlTree(walkingState, row)
end

-- A row visit that raises is reported and the walked state is restored.
local function ForEachStateRow(state, scrollBox, visit, skipRows, full)
    local previous, prevSkip, prevFull = walkingState, skipFreshRows, walkingFull
    walkingState, skipFreshRows, walkingFull = state, skipRows, full
    Safety.Dispatch(scrollBox.ForEachFrame, scrollBox, visit)
    walkingState, skipFreshRows, walkingFull = previous, prevSkip, prevFull
end

local function RefreshSettingsCategories(state, full)
    if not state or not state.active then return false end
    local scrollBox = state.scrollBox
    if type(Field(scrollBox, "ForEachFrame")) ~= "function" then return false end
    ForEachStateRow(state, scrollBox, SkinWalkedCategoryRow, nil, full)
    return true
end

local function RefreshSettingsControls(state, skipFresh)
    if not state or not state.active then return false end
    local scrollBox = state.settingsScrollBox
    if type(Field(scrollBox, "ForEachFrame")) ~= "function" then return false end
    local skip = skipFresh and state.freshRows
    if skip and state.freshTime ~= GetTime() then skip = nil end
    ForEachStateRow(state, scrollBox, TrackWalkedControlRow, skip)
    if state.freshRows then wipe(state.freshRows) end
    return true
end

local function RefreshSettingsTabs(state)
    if not state or not state.active then
        return false
    end
    local panel = state.settingsPanel
    if not panel then return false end
    local changed = false
    local header = state.settingsHeader
    local title = Field(Field(panel, "NineSlice"), "Text")
    if title then BlizzardYellow.SetSettingsText(state.labels, title, "title") end
    if header then
        BlizzardYellow.SetSettingsText(state.labels, Field(header, "Title"), "title")
        TrackSettingButton(state, Field(header, "DefaultsButton"))
    end
    TrackSettingButton(state, Field(panel, "CloseButton"))
    TrackSettingButton(state, Field(panel, "ApplyButton"))
    for index = 1, #SETTINGS_TAB_KEYS do
        local tab = Field(panel, SETTINGS_TAB_KEYS[index])
        TrackSettingButton(state, tab)
        if tab and NS.ControlSkin.IsApplied(tab) then
            changed = NS.ControlSkin.Refresh(tab) == true or changed
        end
    end
    return changed
end

local SettingsMotion, ReleaseSettingsMotion = function() end, function() end
function Checkmarks.SetSettingsMotionProvider(changed, release)
    SettingsMotion, ReleaseSettingsMotion = changed, release
end

-- Callback registries pass the registration owner (the state) first.
local function OnCategoryChanged(state, category)
    RefreshSettingsCategories(state, category == nil)
    -- Blizzard finishes DisplayCategory (including ScrollBox row
    -- initialization) before this event. Revisit only rows not already
    -- initialized during this exact DisplayCategory frame.
    RefreshSettingsControls(state, category ~= nil)
    RefreshSettingsTabs(state)
    if category ~= nil then SettingsMotion(state, category) end
end

local function OnTabSelected(state)
    RefreshSettingsTabs(state)
end

local function OnCategoryRowInitialized(state, row)
    SkinSettingsCategoryRow(state, row, true)
end

local function OnSettingsRowInitialized(state, row)
    TrackSettingsControlTree(state, row)
    if state and state.active and row then
        local now = GetTime()
        if state.freshTime ~= now then
            state.freshTime = now
            state.freshRows = state.freshRows or setmetatable({}, { __mode = "k" })
            wipe(state.freshRows)
        end
        state.freshRows[row] = true
    end
end

-- For the Settings panel's own callback registries (ScrollBoxes, tab group).
local function CanRegister(registry)
    return type(Field(registry, "RegisterCallback")) == "function"
end

local function CanUnregister(registry)
    return type(Field(registry, "UnregisterCallback")) == "function"
end

function Checkmarks.UntrackSettingsCategories(categoryList)
    local state = Checkmarks.settingsCategoryLists[categoryList]
    if not state then return false end
    ReleaseSettingsMotion(state)
    state.active = false
    if next(state.labels) then BlizzardYellow.ReleaseSettings(state.labels) end
    EventRegistry:UnregisterCallback(SETTINGS_CATEGORY_EVENT, state)
    if state.scrollRegistered and CanUnregister(state.scrollBox) then
        state.scrollBox:UnregisterCallback(state.scrollEvent, state)
    end
    if state.settingsScrollRegistered and CanUnregister(state.settingsScrollBox) then
        state.settingsScrollBox:UnregisterCallback(state.scrollEvent, state)
    end
    if state.tabRegistered and CanUnregister(state.tabGroup) then
        state.tabGroup:UnregisterCallback(state.tabEvent, state)
    end
    Checkmarks.settingsCategoryLists[categoryList] = nil
    local ownerSet = Checkmarks.owners[state.owner]
    if ownerSet then ownerSet[categoryList] = nil end
    return true
end

local function ResolveSettingsList(settingsPanel)
    return Getter(settingsPanel, "GetSettingsList")
        or Field(Field(settingsPanel, "Container"), "SettingsList")
end

-- TrackSettingsCategories has checked that the category ScrollBox takes
-- callbacks.
local function RegisterSettingsCallbacks(state)
    EventRegistry:RegisterCallback(SETTINGS_CATEGORY_EVENT, OnCategoryChanged, state)
    state.scrollBox:RegisterCallback(state.scrollEvent, OnCategoryRowInitialized, state)
    state.scrollRegistered = true
    local settingsScrollBox = state.settingsScrollBox
    if CanRegister(settingsScrollBox)
        and type(Field(settingsScrollBox, "ForEachFrame")) == "function" then
        settingsScrollBox:RegisterCallback(state.scrollEvent, OnSettingsRowInitialized, state)
        state.settingsScrollRegistered = true
    end
    if CanRegister(state.tabGroup) then
        state.tabGroup:RegisterCallback(state.tabEvent, OnTabSelected, state)
        state.tabRegistered = true
    end
end

function Checkmarks.TrackSettingsCategories(categoryList, owner, settingsPanel)
    if not NS.DB or not NS.DB.enabled or not CanTrack(categoryList) then
        return false
    end
    local scrollBox = Field(categoryList, "ScrollBox")
    if not CanRegister(scrollBox) or type(Field(scrollBox, "ForEachFrame")) ~= "function" then
        return false
    end
    local existing = Checkmarks.settingsCategoryLists[categoryList]
    if existing and existing.owner == owner then
        OnCategoryChanged(existing)
        return true
    elseif existing then
        Checkmarks.UntrackSettingsCategories(categoryList)
    end

    -- The row and tab events come from Blizzard_SharedXML (ScrollBox.lua,
    -- ButtonGroup.lua), loaded on Retail and Forever before any addon.
    local state = {
        owner = owner,
        categoryList = categoryList,
        scrollBox = scrollBox,
        scrollEvent = ScrollBoxListMixin.Event.OnInitializedFrame,
        settingsPanel = settingsPanel,
        active = true,
    }
    local list = ResolveSettingsList(settingsPanel)
    state.labels = setmetatable({}, { __mode = "k" })
    state.settingsHeader = Field(list, "Header")
    state.settingsScrollBox = Field(list, "ScrollBox")
    state.tabGroup = Field(settingsPanel, "tabsGroup")
    state.tabEvent = ButtonGroupBaseMixin.Event.Selected
    RegisterSettingsCallbacks(state)

    Checkmarks.settingsCategoryLists[categoryList] = state
    local ownerSet = OwnerSet(owner)
    if ownerSet then ownerSet[categoryList] = true end
    OnCategoryChanged(state)
    return true
end

------------------------------------------------------------------ legacy dropdowns
local LEGACY_DROPDOWN_OWNER = "legacy-dropdown-menu"
local LEGACY_DROPDOWN_EVENT = "UIDropDownMenu.Show"
local legacyFocus = setmetatable({}, { __mode = "k" })

local function LegacyHidden(listFrame)
    local state = legacyFocus[listFrame]
    if not state then return end
    state.active = false
    FocusClose(state, listFrame)
end

local function OpenLegacyFocus()
    for listFrame, state in pairs(legacyFocus) do
        if state.pending then
            state.pending = false
            local dropdown = Field(listFrame, "dropdown")
            -- ToggleDropDownMenu sets the final strata after OnShow. Recheck
            -- the pooled owner after that native call has finished.
            if state.active and state.serial == focusSerial and Checkmarks.legacyRegistered
                and Safety.Read(listFrame, "IsShown") == true
                and Safety.Public(dropdown) and dropdown == state.dropdown then
                FocusOpen(state, state.dropdown, listFrame)
            end
        end
    end
end

local function TrackLegacyFocus(listFrame)
    if Safety.Read(listFrame, "GetID") ~= 1 then return end
    local dropdown = Field(listFrame, "dropdown")
    if not Safety.Public(dropdown) or type(dropdown) ~= "table" then return end
    local state = legacyFocus[listFrame]
    if not state then
        state = {}
        legacyFocus[listFrame] = state
        Safety.HookScript(listFrame, "OnHide", LegacyHidden)
    end
    state.active, state.dropdown = true, dropdown
    focusSerial = focusSerial + 1
    state.serial = focusSerial
    if not state.pending then
        state.pending = true
        C_Timer.After(0, OpenLegacyFocus)
    end
end

local LEGACY_DROPDOWN_SPEC = {
    role = "popup",
    radius = 6,
    inset = 0,
    maxDepth = 5,
    maxNodes = 260,
    menuPopup = true,
    legacyDropdown = true,
    registerDynamicRows = false,
    allowImplicitProtected = true,
}

function Checkmarks:OnLegacyDropdownShown(listFrame)
    if not NS.DB or not NS.DB.enabled or not CanTrack(listFrame) then return end
    NS.GenericWindows.ApplyFrame(listFrame, LEGACY_DROPDOWN_OWNER, LEGACY_DROPDOWN_SPEC)
    Checkmarks.TrackFrame(listFrame, LEGACY_DROPDOWN_OWNER)
    TrackLegacyFocus(listFrame)
end

function Checkmarks.RegisterLegacyDropdowns()
    if NS.DB.blizzardWindowsEnabled == false then
        if Checkmarks.legacyRegistered then Checkmarks.ReleaseLegacyDropdowns() end
        return false
    end
    if Checkmarks.legacyRegistered then return true end
    EventRegistry:RegisterCallback(LEGACY_DROPDOWN_EVENT, Checkmarks.OnLegacyDropdownShown, Checkmarks)
    Checkmarks.legacyRegistered = true
    return true
end

local function Keys(set)
    local keys = {}
    for key in pairs(set) do keys[#keys + 1] = key end
    return keys
end

-- Releases every dropdown, every Settings list and the legacy dropdown skin
-- (part of Checkmarks.Restore).
function Checkmarks.ReleaseMenus()
    focusSerial = focusSerial + 1
    local dropdowns = Keys(Checkmarks.dropdowns)
    for index = 1, #dropdowns do Checkmarks.UntrackDropdown(dropdowns[index]) end
    local categoryLists = Keys(Checkmarks.settingsCategoryLists)
    for index = 1, #categoryLists do
        Checkmarks.UntrackSettingsCategories(categoryLists[index])
    end
    Checkmarks.ReleaseLegacyDropdowns()
end

function Checkmarks.ReleaseLegacyDropdowns()
    if Checkmarks.legacyRegistered then
        EventRegistry:UnregisterCallback(LEGACY_DROPDOWN_EVENT, Checkmarks)
    end
    for _, state in pairs(legacyFocus) do
        state.active, state.pending = false, false
        FocusRelease(state)
    end
    Checkmarks.legacyRegistered = false
    NS.GenericWindows.Disable(LEGACY_DROPDOWN_OWNER)
end
