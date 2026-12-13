local _, NS = ...

-- Retail (12.1+) and WoW Forever share Mainline/ChatConfigFrame.xml:
-- DialogBorderTemplate + DialogHeaderTemplate for the shell, TooltipBackdrop
-- panes/rows, pooled ChatTabArtTemplate tabs, CombatConfigTab sub-tabs and
-- file-based checkboxes. Blizzard owns clicks, selection and color swatches;
-- this adapter owns reversible chrome, surfaces, text roles and check tints.
local ChatConfigSkin = {}
NS.ChatConfigSkin = ChatConfigSkin

local Safety = NS.Safety
local Field, Read, Public = Safety.Field, Safety.Read, Safety.Public
local Kit = NS.AdapterKit
local Surface, Cosmetics, Checkmarks = NS.Surface, NS.Cosmetics, NS.Checkmarks

local REFRESH_KEY = "chat-config-skin"
local CATEGORY_COUNT = 7
local COMBAT_TAB_COUNT = 5

local paneNames = {
    "ChatConfigCategoryFrame", "ChatConfigBackgroundFrame", "ChatConfigCombatSettingsFilters",
}
local filterGroups = {
    ChatConfigChatSettingsLeft = true, ChatConfigChannelSettingsLeft = true,
    ChatConfigOtherSettingsCombat = true, ChatConfigOtherSettingsPVP = true,
    ChatConfigOtherSettingsSystem = true, ChatConfigOtherSettingsCreature = true,
    ChatConfigTextToSpeechChannelSettingsLeft = true,
    CombatConfigMessageSourcesDoneBy = true, CombatConfigMessageSourcesDoneTo = true,
}
local swatchGroups = {
    ChatConfigOtherSettingsAdditionalColors = true,
    CombatConfigColorsUnitColors = true,
}
local boxGroups = {
    ChatConfigChannelSettingsAvailable = true,
}
local tieredGroups = {
    CombatConfigMessageTypesLeft = true, CombatConfigMessageTypesRight = true, CombatConfigMessageTypesMisc = true,
}
local staticBoxNames = {
    "CombatConfigColorsHighlighting",
    "CombatConfigColorsColorizeUnitName",
    "CombatConfigColorsColorizeSpellNames",
    "CombatConfigColorsColorizeDamageNumber",
    "CombatConfigColorsColorizeDamageSchool",
    "CombatConfigColorsColorizeEntireLine",
}
local staticCheckParents = {
    "CombatConfigFormatting",
    "CombatConfigSettings",
    "ChatConfigTextToSpeechMessageSettings",
}
local actionButtonNames = {
    "ChatConfigFrameDefaultButton",
    "ChatConfigFrameRedockButton",
    "CombatLogDefaultButton",
    "TextToSpeechDefaultButton",
    "ChatConfigFrameCancelButton",
    "ChatConfigCombatSettingsFiltersDeleteButton",
    "ChatConfigCombatSettingsFiltersAddFilterButton",
    "ChatConfigCombatSettingsFiltersCopyFilterButton",
    "CombatConfigSettingsSaveButton",
}
local arrowButtonNames = {
    "ChatConfigMoveFilterUpButton",
    "ChatConfigMoveFilterDownButton",
}
local scrollOwnerNames = {
    "ChatConfigCombatSettingsFilters",
    "ChatConfigTextToSpeechSettings",
    "ChatConfigTextToSpeechMessageSettingsScroll",
}
local nineSlicePieces = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center",
}
local headerArt = { "LeftBG", "CenterBG", "RightBG" }
local tabArt = {
    "Left", "Middle", "Right",
    "ActiveLeft", "ActiveMiddle", "ActiveRight",
    "HighlightLeft", "HighlightMiddle", "HighlightRight",
    "glow",
}
local combatTabArt = { "Left", "Middle", "Right" }

local shellSpec = { role = "shell", radius = 8, inset = 0, allowImplicitProtected = true }
local headerSpec = {
    role = "navigationActive", shape = "continuous",
    radius = 6, inset = 4, allowImplicitProtected = true,
}
local paneSpec = { role = "panel", radius = 4, inset = 0, allowImplicitProtected = true }
local tabSpec = {
    role = "button", activeRole = "navigationActive",
    activeEdge = true, forceEdge = true,
    radius = 4, inset = 2, interactive = true, motion = false,
    allowImplicitProtected = true,
}
local categorySpec = {
    role = "navigation", activeRole = "navigationActive", activeEdge = true,
    listItem = true, radius = 4, inset = 1, interactive = true,
    allowImplicitProtected = true,
}
local checkSpec = {
    role = "button", shape = "round", radius = 4, inset = 3,
    interactive = true, allowImplicitProtected = true,
}
local smallCheckSpec = {
    role = "button", shape = "round", radius = 4, inset = 2,
    interactive = true, allowImplicitProtected = true,
}
local largeCheckSpec = {
    role = "button", shape = "round", radius = 4, inset = 5,
    interactive = true, allowImplicitProtected = true,
}
local buttonSpec = {
    role = "button", activeRole = "buttonPrimary",
    useControlShape = true, pillHeight = 22, inset = 1,
    allowImplicitProtected = true,
}
local primaryButtonSpec = {
    role = "buttonPrimary",
    useControlShape = true, pillHeight = 22, inset = 1,
    allowImplicitProtected = true,
}
local iconButtonSpec = {
    role = "button", shape = "round", radius = 4, inset = 1,
    interactive = true, allowImplicitProtected = true,
}
local inputSpec = {
    role = "input", useControlShape = true, pillHeight = 26, inset = 1,
    nineSlices = { "NineSlice" }, allowImplicitProtected = true,
}

local root, activeOwner, tabManager, selectedCombatTab
local hookedRoots = Kit.WeakSet()
local hookedManagers = Kit.WeakSet()
local hookedHeaders = Kit.WeakSet()
local hookedGlobals = {}
local targets = Kit.WeakSet()
local tabAlphas = Kit.WeakSet()
local tabVertexColors = Kit.WeakSet()
local textColors = Kit.NewTextColors and Kit.NewTextColors() or nil
local themeListenerRegistered = false

local function AllowImplicit()
    return not NS.IsCombatLocked()
end

local function Global(name)
    return _G[name]
end

local function CanSkin(target)
    return target ~= nil and Safety.CanCreateRegions(target, AllowImplicit())
end

local function CanDecorate(target)
    return target ~= nil and Safety.CanDecorate(target, AllowImplicit())
end

local function Attach(target, spec)
    if not CanSkin(target) then return false end
    local surface = NS.Registry.GetSurface(target)
    if not surface or surface.visible == false or surface.spec ~= spec then
        if not Surface.Attach(target, spec) then return false end
    end
    targets[target] = true
    return true
end

local function FadeRegion(region)
    if Public(region) and CanDecorate(region) then
        Cosmetics.Fade(region, activeOwner)
    end
end

-- Fixed window/pane chrome uses FadeDecoration when the texture exposes a real
-- Texture visibility contract so native retints/shows cannot reveal it again.
local function ConcealRegion(region)
    if not Public(region) or not CanDecorate(region) then return end
    Cosmetics.Fade(region, activeOwner)
    if Cosmetics.FadeDecoration and Read(region, "GetObjectType") == "Texture"
        and type(Read(region, "IsShown")) == "boolean" then
        Cosmetics.FadeDecoration(region, activeOwner)
    end
end

local function ConcealPieces(container, pieces)
    if not Public(container) or type(container) ~= "table" then return end
    for index = 1, #pieces do
        ConcealRegion(Field(container, pieces[index]))
    end
end

local function FadeBackdrop(target, conceal)
    if not CanDecorate(target) then return end
    local nineSlice = Field(target, "NineSlice")
    if conceal then
        ConcealPieces(nineSlice, nineSlicePieces)
    else
        Cosmetics.FadeNineSlice(nineSlice, activeOwner)
    end
end

local function SetRoleColor(fontString, role)
    if textColors and Kit.SetTextColor and Public(fontString) and fontString then
        Kit.SetTextColor(textColors, fontString, role, true)
    end
end

local function LiftTabAlpha(tab)
    if not CanDecorate(tab) or not Safety.HasMethod(tab, "SetAlpha") then return end
    local alpha = tonumber(Read(tab, "GetAlpha"))
    if alpha == nil then return end
    if tabAlphas[tab] == nil and alpha < 1 then
        tabAlphas[tab] = alpha
    end
    if alpha ~= 1 then tab:SetAlpha(1) end
end

local function RestoreTabAlphas()
    for tab, alpha in pairs(tabAlphas) do
        if CanDecorate(tab) and Safety.HasMethod(tab, "SetAlpha")
            and tonumber(Read(tab, "GetAlpha")) == 1 then
            tab:SetAlpha(alpha)
        end
        tabAlphas[tab] = nil
    end
end

local function NeutralizeVertexColor(label)
    if not Public(label) or not CanDecorate(label)
        or not Safety.HasMethod(label, "SetVertexColor") then return end
    local r, g, b, a = Safety.ReadColor(label, "GetVertexColor")
    if r and not Safety.SameColor(r, g, b, a, 1, 1, 1, 1, Safety.COLOR_OWN) then
        tabVertexColors[label] = { r, g, b, a }
        label:SetVertexColor(1, 1, 1, 1)
    end
end

local function RestoreTabVertexColors()
    for label, color in pairs(tabVertexColors) do
        if CanDecorate(label) and Safety.HasMethod(label, "SetVertexColor") then
            local r, g, b, a = Safety.ReadColor(label, "GetVertexColor")
            if r and Safety.SameColor(r, g, b, a, 1, 1, 1, 1, Safety.COLOR_OWN) then
                label:SetVertexColor(color[1], color[2], color[3], color[4])
            end
        end
        tabVertexColors[label] = nil
    end
end

local function FitTabRegion(region, tab)
    if region and Safety.HasMethod(region, "ClearAllPoints")
        and Safety.HasMethod(region, "SetPoint") then
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -9)
        region:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 1)
    end
end

-- Both ChatWindowTab and CombatConfigTab are 32px tall with text at y=-5
-- because native tab art reserves transparent top padding. Trim our owned
-- surface textures to a 22px pill centered around the native label.
local function FitTabSurface(tab)
    local surface = NS.Registry.GetSurface(tab)
    if not surface then return end
    FitTabRegion(surface.fill, tab)
    FitTabRegion(surface.edge, tab)
    FitTabRegion(surface.hoverOverlay, tab)
end

local function ReleaseControlSkin(control)
    local controlSkin = NS.ControlSkin
    if controlSkin and controlSkin.states and controlSkin.states[control]
        and controlSkin.Disable then
        controlSkin.Disable(control)
    end
end

local function SkinPanelButton(button, spec)
    local controlSkin = NS.ControlSkin
    if not button or not controlSkin or not controlSkin.ApplyButton or not CanSkin(button) then
        return false
    end
    return controlSkin.ApplyButton(button, activeOwner, spec) ~= nil
end

local function PaintHeader()
    local header = Field(root, "Header")
    if not Public(header) or not header then return end
    ConcealPieces(header, headerArt)
    Attach(header, headerSpec)
    SetRoleColor(Field(header, "Text"), "title")
end

local function PaintShell()
    Attach(root, shellSpec)
    local border = Field(root, "Border")
    if Public(border) and border then
        ConcealPieces(border, nineSlicePieces)
        ConcealRegion(Field(border, "Bg"))
    end
    PaintHeader()
end

local function CheckSpecFor(button)
    local width = tonumber(Read(button, "GetWidth"))
    if width and width <= 22 then return smallCheckSpec end
    if width and width >= 28 then return largeCheckSpec end
    return checkSpec
end

local function PaintCheckmark(texture)
    if texture and not Checkmarks.StillApplied(texture, activeOwner, "checkmark") then
        Checkmarks.TrackTexture(texture, activeOwner, "checkmark")
    end
end

local function PaintCheckButton(button)
    if not Public(button) or Read(button, "GetObjectType") ~= "CheckButton"
        or not CanDecorate(button) then return false end
    Attach(button, CheckSpecFor(button))
    FadeRegion(Read(button, "GetNormalTexture"))
    FadeRegion(Read(button, "GetPushedTexture"))
    FadeRegion(Read(button, "GetHighlightTexture"))
    -- These two native states use file-based checkbox art, which the generic
    -- atlas scan cannot identify when the client exposes only a file ID.
    PaintCheckmark(Read(button, "GetCheckedTexture"))
    PaintCheckmark(Read(button, "GetDisabledCheckedTexture"))
    return true
end

local function PaintRows(...)
    for index = 1, select("#", ...) do
        local row = select(index, ...)
        if Public(row) and CanDecorate(row) and Field(row, "layoutType") == "TooltipDefaultLayout" then
            local check = Field(row, "CheckButton")
            if PaintCheckButton(check) then
                Cosmetics.FadeNineSlice(Field(row, "NineSlice"), activeOwner)
            end
        end
    end
end

local function PaintFilterGroup(group)
    FadeBackdrop(group, true)
    PaintRows(Safety.Call(group, "GetChildren"))
end

local function PaintBackdropRows(skinButtons, ...)
    for index = 1, select("#", ...) do
        local row = select(index, ...)
        if Public(row) and CanDecorate(row) and Field(row, "NineSlice") then
            Cosmetics.FadeNineSlice(Field(row, "NineSlice"), activeOwner)
            if skinButtons then SkinPanelButton(Field(row, "Button"), buttonSpec) end
        end
    end
end

local function PaintSwatchGroup(group)
    FadeBackdrop(group, true)
    PaintBackdropRows(false, Safety.Call(group, "GetChildren"))
end

local function PaintBoxGroup(group)
    FadeBackdrop(group, true)
    PaintBackdropRows(true, Safety.Call(group, "GetChildren"))
end

local function PaintChecks(...)
    for index = 1, select("#", ...) do PaintCheckButton(select(index, ...)) end
end

local function PaintTieredRow(row)
    if PaintCheckButton(row) then PaintChecks(Safety.Call(row, "GetChildren")) end
end

local function PaintTieredRows(...)
    for index = 1, select("#", ...) do PaintTieredRow(select(index, ...)) end
end

local function PaintTieredGroup(group)
    PaintTieredRows(Safety.Call(group, "GetChildren"))
end

local function PaintStaticBoxes()
    for index = 1, #staticBoxNames do
        local box = Global(staticBoxNames[index])
        if Public(box) and box then
            if Attach(box, paneSpec) then FadeBackdrop(box, true) end
            PaintChecks(Safety.Call(box, "GetChildren"))
        end
    end
    for index = 1, #staticCheckParents do
        local parent = Global(staticCheckParents[index])
        if Public(parent) and parent then PaintChecks(Safety.Call(parent, "GetChildren")) end
    end
    local ttsContainer = Field(Global("TextToSpeechFrame"), "PanelContainer")
    if Public(ttsContainer) and ttsContainer then
        PaintChecks(Safety.Call(ttsContainer, "GetChildren"))
    end
    PaintCheckButton(Global("TextToSpeechCharacterSpecificButton"))
end

local function PaintChatTab(tab)
    local selectedArt = Public(tab) and not Safety.IsForbidden(tab) and Field(tab, "ActiveMiddle")
    if not selectedArt or Read(tab, "IsShown") ~= true then return end
    ReleaseControlSkin(tab)
    if not Attach(tab, tabSpec) then return end
    FitTabSurface(tab)
    -- FCFTab_UpdateColors changes the visible piece and repaints its vertex
    -- color, so restore our alpha suppression and text role after each update.
    for piece = 1, #tabArt do
        FadeRegion(Field(tab, tabArt[piece]))
    end
    LiftTabAlpha(tab)
    local selected = Read(selectedArt, "IsShown") == true
    Surface.SetActive(tab, selected)
    SetRoleColor(Field(tab, "Text") or Read(tab, "GetFontString"), selected and "title" or "muted")
end

local function PaintTabs()
    if not Public(tabManager) or not tabManager then return end
    local pool = Field(tabManager, "tabPool")
    if Public(pool) and Safety.HasMethod(pool, "EnumerateActive") then
        for tab in pool:EnumerateActive() do PaintChatTab(tab) end
        return
    end
    local tabs = Field(tabManager, "Tabs")
    if not Public(tabs) or type(tabs) ~= "table" then return end
    for index = 1, #tabs do PaintChatTab(tabs[index]) end
end

local function CombatTabSelected(index, tab, nativeAlpha)
    if selectedCombatTab ~= nil then
        return selectedCombatTab == index, selectedCombatTab == 0
    end
    local list = Global("COMBAT_CONFIG_TABS")
    local entry = type(list) == "table" and list[index]
    local page = type(entry) == "table" and type(entry.frame) == "string" and Global(entry.frame)
    if page and Public(page) then
        return Read(page, "IsShown") == true, false
    end
    return nativeAlpha == 1, false
end

local function PaintCombatTabs(selectedID)
    if selectedID ~= nil then selectedCombatTab = selectedID end
    for index = 1, COMBAT_TAB_COUNT do
        local tab = Global("CombatConfigTab" .. index)
        if Public(tab) and tab and not Safety.IsForbidden(tab) then
            local nativeAlpha = tonumber(Read(tab, "GetAlpha"))
            ReleaseControlSkin(tab)
            if Attach(tab, tabSpec) then
                FitTabSurface(tab)
                for piece = 1, #combatTabArt do FadeRegion(Field(tab, combatTabArt[piece])) end
                FadeRegion(Read(tab, "GetHighlightTexture"))
                LiftTabAlpha(tab)
                local selected, disabled = CombatTabSelected(index, tab, nativeAlpha)
                Surface.SetActive(tab, selected)
                local role = disabled and "disabled" or (selected and "title" or "muted")
                local label = Field(tab, "Text") or Read(tab, "GetFontString")
                NeutralizeVertexColor(label)
                SetRoleColor(label, role)
            end
        end
    end
end

local function PaintCategoryButton(button, locked)
    if type(locked) ~= "boolean" or not Attach(button, categorySpec) then return end
    FadeRegion(Field(button, "Highlight"))
    Surface.SetActive(button, locked)
    SetRoleColor(Field(button, "NormalText") or Read(button, "GetFontString"), locked and "title" or "text")
end

local function PaintCategories(selected)
    for index = 1, CATEGORY_COUNT do
        local button = Global("ChatConfigCategoryFrameButton" .. index)
        local locked = Read(button, "IsHighlightLocked")
        if selected then locked = selected == button end
        PaintCategoryButton(button, locked)
    end
end

local function PaintFilterListRow(row)
    if not Public(row) or not row then return end
    PaintCategoryButton(row, Read(row, "IsHighlightLocked") == true)
end

local function PaintControls()
    SkinPanelButton(Global("ChatConfigFrameOkayButton"), primaryButtonSpec)
    for index = 1, #actionButtonNames do
        SkinPanelButton(Global(actionButtonNames[index]), buttonSpec)
    end
    for index = 1, #arrowButtonNames do
        Attach(Global(arrowButtonNames[index]), iconButtonSpec)
    end
    local editBox = Global("CombatConfigSettingsNameEditBox")
    if editBox and NS.ControlSkin and NS.ControlSkin.ApplySearchBox and CanSkin(editBox) then
        NS.ControlSkin.ApplySearchBox(editBox, activeOwner, inputSpec)
    end
    local scrollSkin = NS.ScrollBarSkin
    if scrollSkin and scrollSkin.Apply then
        for index = 1, #scrollOwnerNames do
            local bar = Field(Global(scrollOwnerNames[index]), "ScrollBar")
            if bar and CanSkin(bar) then scrollSkin.Apply(bar, activeOwner) end
        end
    end
    local filterBox = Field(Global("ChatConfigCombatSettingsFilters"), "ScrollBox")
    if filterBox and Kit.ForEachRow then Kit.ForEachRow(filterBox, PaintFilterListRow) end
end

local function Refresh()
    if not activeOwner or NS.IsCombatLocked() or Kit.IsHidden(root) then return end
    PaintShell()
    for index = 1, #paneNames do
        local pane = Global(paneNames[index])
        if Attach(pane, paneSpec) then FadeBackdrop(pane, true) end
    end
    for name in pairs(filterGroups) do PaintFilterGroup(Global(name)) end
    for name in pairs(swatchGroups) do PaintSwatchGroup(Global(name)) end
    for name in pairs(boxGroups) do PaintBoxGroup(Global(name)) end
    for name in pairs(tieredGroups) do PaintTieredGroup(Global(name)) end
    PaintStaticBoxes()
    PaintTabs()
    PaintCombatTabs()
    PaintCategories()
    PaintControls()
end

local function CanRefresh()
    if not activeOwner or Kit.IsHidden(root) then return false end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(REFRESH_KEY, Refresh)
        return false
    end
    return true
end

local function OnRootShow(frame)
    if frame == root and CanRefresh() then Safety.Dispatch(Refresh) end
end

local function OnHeaderSetup(header)
    if Public(header) and header == Field(root, "Header") and CanRefresh() then
        Safety.Dispatch(PaintHeader)
    end
end

local function OnSelectionUpdated(manager)
    if Public(manager) and manager == tabManager and CanRefresh() then Safety.Dispatch(PaintTabs) end
end

local function OnCategoryClicked(button)
    if Public(button) and CanRefresh() then Safety.Dispatch(PaintCategories, button) end
end

local function OnCategoryRefresh()
    if CanRefresh() then
        Safety.Dispatch(PaintHeader)
        Safety.Dispatch(PaintCategories)
    end
end

local function OnCombatTabsUpdated(selectedID)
    if Public(selectedID) and type(selectedID) == "number" and CanRefresh() then
        Safety.Dispatch(PaintCombatTabs, selectedID)
    end
end

local function OnFilterListButtonInit(button)
    if Public(button) and CanRefresh() then Safety.Dispatch(PaintFilterListRow, button) end
end

local function GroupName(group, groups)
    if not activeOwner or not Public(group) then return nil end
    local name = Read(group, "GetName")
    if groups[name] and Global(name) == group then return name end
end

local function OnFilterRowsChanged(group)
    if GroupName(group, filterGroups) and CanRefresh() then Safety.Dispatch(PaintFilterGroup, group) end
end

local function OnSwatchGroupChanged(group)
    if GroupName(group, swatchGroups) and CanRefresh() then Safety.Dispatch(PaintSwatchGroup, group) end
end

local function OnBoxGroupChanged(group)
    if GroupName(group, boxGroups) and CanRefresh() then Safety.Dispatch(PaintBoxGroup, group) end
end

local function OnTieredGroupCreated(group)
    if GroupName(group, tieredGroups) and CanRefresh() then Safety.Dispatch(PaintTieredGroup, group) end
end

local function OnTieredRowChanged(group, index)
    local name = GroupName(group, tieredGroups)
    if name and Public(index) and type(index) == "number" and CanRefresh() then
        Safety.Dispatch(PaintTieredRow, Global(name .. "Checkbox" .. index))
    end
end

local configHooks = {
    ChatConfig_CreateCheckboxes = OnFilterRowsChanged,
    ChatConfig_UpdateCheckboxes = OnFilterRowsChanged,
    ChatConfig_CreateColorSwatches = OnSwatchGroupChanged,
    ChatConfig_UpdateSwatches = OnSwatchGroupChanged,
    ChatConfig_CreateBoxes = OnBoxGroupChanged,
    ChatConfig_CreateTieredCheckboxes = OnTieredGroupCreated,
    ChatConfig_UpdateTieredCheckboxes = OnTieredRowChanged,
    ChatConfigCategory_OnClick = OnCategoryClicked,
    ChatConfigCategoryFrame_Refresh = OnCategoryRefresh,
    ChatConfig_UpdateCombatTabs = OnCombatTabsUpdated,
    ChatConfigCombat_InitButton = OnFilterListButtonInit,
}

local function RefreshThemeColors()
    if activeOwner and textColors and Kit.RefreshTextColors then
        Kit.RefreshTextColors(textColors)
    end
end

local function EnsureThemeListener()
    if themeListenerRegistered or not NS.Registry or not NS.Registry.AddListener then return end
    themeListenerRegistered = true
    NS.Registry.AddListener(ChatConfigSkin, function()
        if NS.Registry.QueueJob then NS.Registry.QueueJob(RefreshThemeColors) else RefreshThemeColors() end
    end)
end

local function HookFrame(frame)
    if not hookedRoots[frame] and Safety.HasMethod(frame, "HookScript") then
        Safety.HookScript(frame, "OnShow", OnRootShow)
        hookedRoots[frame] = true
    end
    local header = Field(frame, "Header")
    if header and not hookedHeaders[header] and Kit.HookFunction(header, "Setup", OnHeaderSetup) then
        hookedHeaders[header] = true
    end
    if tabManager and not hookedManagers[tabManager] then
        local hookedSelection = Kit.HookFunction(tabManager, "UpdateSelection", OnSelectionUpdated)
        local hookedDisplay = Kit.HookFunction(tabManager, "UpdateTabDisplay", OnSelectionUpdated)
        if hookedSelection or hookedDisplay then hookedManagers[tabManager] = true end
    end
    for name, callback in pairs(configHooks) do
        if not hookedGlobals[name] then hookedGlobals[name] = Kit.HookGlobal(name, callback) end
    end
end

function ChatConfigSkin.Apply(frame, owner)
    if NS.IsCombatLocked() or not CanSkin(frame) then return end
    root, activeOwner, tabManager = frame, owner, Field(frame, "ChatTabManager")
    HookFrame(frame)
    EnsureThemeListener()
    Refresh()
    return true
end

function ChatConfigSkin.Disable(owner)
    if activeOwner ~= owner then return end
    root, activeOwner, tabManager, selectedCombatTab = nil, nil, nil, nil
    NS.CombatGate.Cancel(REFRESH_KEY)
    RestoreTabAlphas()
    RestoreTabVertexColors()
    if textColors and Kit.RestoreTextColors then Kit.RestoreTextColors(textColors) end
    for target in pairs(targets) do
        Surface.SetVisible(target, false)
        targets[target] = nil
    end
end

return ChatConfigSkin
