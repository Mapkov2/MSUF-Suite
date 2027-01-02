local _, NS = ...

-- GenericWindows frame passes (see GenericWindows.lua): named controls that
-- are not descendants, the bounded child traversal, the per-frame state of
-- each pass and the pooled ScrollBox rows it registers.
local GenericWindows = NS.GenericWindows
local Shared = NS.GenericWindowsShared

local Safety = NS.Safety
local Field = Safety.Field
local Call = Safety.Call
local Kit = NS.AdapterKit

local DEFAULT_OWNER = Shared.DEFAULT_OWNER
local frameStates = Shared.frameStates
local ScrollRowMode = Shared.ScrollRowMode
local graphicsRowModes = Shared.graphicsRowModes
local childPanelSpecs = Shared.childPanelSpecs
local menuRowSpecs = Shared.menuRowSpecs
local OwnerState = Shared.OwnerState
local OwnerKey = Shared.OwnerKey
local CanSkin = Shared.CanSkin
local ObjectName = Shared.ObjectName
local Attach = Shared.Attach
local HasChrome = Shared.HasChrome
local FadeChrome = Shared.FadeChrome
local ChildPanelRole = Shared.ChildPanelRole
local AttachChildSurface = Shared.AttachChildSurface
local SkinButton = Shared.SkinButton
local SkinIconButtonBase = Shared.SkinIconButtonBase
local SkinInput = Shared.SkinInput
local SkinScrollBar = Shared.SkinScrollBar
local SkinNode = Shared.SkinNode
local EnsureThemeListener = Shared.EnsureThemeListener

local ModeValue = Shared.ModeValue
local NewMetrics, ReleaseWorkingSets = Shared.NewMetrics, Shared.ReleaseWorkingSets

local function PublicNumber(target, method)
    local value = Safety.Read(target, method)
    return type(value) == "number" and value or nil
end

-- A full-screen UIParent child must never receive a generic opaque root
-- surface. Several Blizzard managers (notably MotionSicknessFrame) are
-- permanently shown and use setAllPoints even when their own artwork is
-- currently empty. Size detection is an additional runtime fail-safe on top
-- of catalog modes, so one bad source classification cannot black out WoW.
local function IsFullscreenRoot(frame)
    local uiParent = UIParent
    if frame == uiParent or not Kit.ParentIs(frame, uiParent) then
        return false
    end
    local width, height = PublicNumber(frame, "GetWidth"), PublicNumber(frame, "GetHeight")
    local uiWidth, uiHeight = PublicNumber(uiParent, "GetWidth"), PublicNumber(uiParent, "GetHeight")
    if not width or not height or not uiWidth or not uiHeight
        or uiWidth <= 0 or uiHeight <= 0 then
        return false
    end
    return width >= uiWidth * 0.9 and height >= uiHeight * 0.9
end

local function RootRole(mode)
    if type(mode) == "table" and type(mode.role) == "string" then
        return mode.role
    end
    if mode == "popup" or mode == "dialog" or mode == "tooltip" then
        return "popup"
    end
    if mode == "panel" then
        return "panel"
    end
    return "shell"
end

-- Catalog modes are static, so each converted mode is built once.
local catalogModes = Kit.WeakSet()
local NO_MODE = {}

local function CatalogMode(mode)
    local key = mode == nil and NO_MODE or mode
    local result = catalogModes[key]
    if result then return result end
    result = { allowImplicitProtected = true }
    if type(mode) == "table" then
        for modeKey, value in pairs(mode) do
            result[modeKey] = value
        end
    elseif type(mode) == "string" then
        result.role = RootRole(mode)
    end
    catalogModes[key] = result
    return result
end

-- Several Blizzard windows expose important controls as named regions or
-- mixin members which are not descendants (or whose internal child tree is
-- intentionally opaque). Probe only this fixed field vocabulary; this gives
-- Settings, AddOnList, ColorPicker and similar dialogs useful full coverage
-- without a global scan or semantic-art guessing.
local explicitButtonFields = {
    "OkayButton", "OKButton", "CancelButton", "ApplyButton", "CloseButton", "DoneButton", "AcceptButton",
    "DeclineButton", "ResetButton", "EnableAllButton", "DisableAllButton", "RefreshButton", "SearchButton",
    "BackButton", "NextButton", "PreviousButton", "MinimizeButton", "MaximizeButton",
    "CollapseButton", "ExpandButton", "PlusButton", "MinusButton",
}
local explicitTabFields = { "GameTab", "AddOnsTab", "GeneralTab", "AdvancedTab" }
local explicitInputFields = {
    "SearchBox", "SearchEditBox", "FilterBox", "NameEditBox", "EditBox", "HexBox", "HexEditBox",
}
local explicitScrollFields = { "ScrollBar", "Scrollbar", "ScrollBoxScrollBar", "CategoryListScrollBar" }
local explicitPanelFields = {
    "Inset", "Content", "Container", "Footer", "Header", "CategoryList",
    "SearchPreviewContainer", "LeftInset", "RightInset", "MainPanel", "GameTimeTutorial",
}

-- Named parentKey chains are not globals and are therefore invisible to the
-- catalog. Keep this list exact and source-reviewed instead of searching
-- arbitrary descendants for dialog-like names.
local explicitPanelPaths = {
    { "WoWTokenResults", "GameTimeTutorial" },
}

local LEGACY_DROPDOWN_BUTTON_LIMIT = 64

local function SkinExplicitPanel(panel, fieldName, owner, metrics)
    if not panel or not CanSkin(panel, metrics.allowImplicitProtected) or not HasChrome(panel) then
        return false
    end
    AttachChildSurface(owner, panel, childPanelSpecs[ChildPanelRole(fieldName)], metrics)
    FadeChrome(panel, owner)
    return true
end

-- Legacy Retail dropdown lists (currently retained by a small PvP path)
-- expose their native backdrops as Border/MenuBackdrop and their rows as
-- Button1..N rather than children of the opening dropdown control.
local function SkinLegacyDropdownList(frame, owner, metrics)
    local border = Field(frame, "Border")
    local backdrop = Field(frame, "MenuBackdrop")
    if border then FadeChrome(border, owner) end
    if backdrop then FadeChrome(backdrop, owner) end
    local count = math.max(tonumber((Field(frame, "numButtons"))) or 0, 1)
    count = math.min(count, LEGACY_DROPDOWN_BUTTON_LIMIT)
    local frameName = ObjectName(frame)
    for index = 1, count do
        local button = Field(frame, "Button" .. index)
            or (frameName ~= "" and _G[frameName .. "Button" .. index])
        if button and CanSkin(button, metrics.allowImplicitProtected) then
            NS.Checkmarks.TrackFrame(button, owner)
            Attach(owner, button, menuRowSpecs[metrics.allowImplicitProtected], metrics)
        end
    end
end

local function ExplicitControl(frame, key, allowImplicitProtected)
    local control = Field(frame, key)
    if control and CanSkin(control, allowImplicitProtected) then return control end
    return nil
end

local function SkinExplicitFields(frame, owner, metrics, nativeListChrome)
    local allowImplicitProtected = metrics.allowImplicitProtected
    if frame == LootFrame then
        local close = Field(frame, "ClosePanelButton")
        if Safety.Public(close) and Kit.ParentIs(close, frame) then
            SkinIconButtonBase(close, owner, metrics, "CloseButton")
        end
    end
    if metrics.legacyDropdown then
        SkinLegacyDropdownList(frame, owner, metrics)
    end

    for index = 1, #explicitButtonFields do
        local control = ExplicitControl(frame, explicitButtonFields[index], allowImplicitProtected)
        if control and control ~= metrics.nativeButton and Kit.ObjectType(control) == "Button"
            and not SkinButton(control, owner, metrics) then
            SkinIconButtonBase(control, owner, metrics, explicitButtonFields[index])
        end
    end

    for index = 1, #explicitTabFields do
        local tab = ExplicitControl(frame, explicitTabFields[index], allowImplicitProtected)
        if tab and Kit.ObjectType(tab) == "Button" then
            SkinButton(tab, owner, metrics)
        end
    end

    for index = 1, #explicitInputFields do
        local input = ExplicitControl(frame, explicitInputFields[index], allowImplicitProtected)
        if input then SkinInput(input, owner, metrics) end
    end

    if not nativeListChrome then
        for index = 1, #explicitScrollFields do
            local scrollBar = ExplicitControl(frame, explicitScrollFields[index], allowImplicitProtected)
            if scrollBar then SkinScrollBar(scrollBar, owner, metrics) end
        end
    end

    for index = 1, #explicitPanelFields do
        local fieldName = explicitPanelFields[index]
        SkinExplicitPanel(Field(frame, fieldName), fieldName, owner, metrics)
    end

    for index = 1, #explicitPanelPaths do
        local path = explicitPanelPaths[index]
        SkinExplicitPanel(Kit.PathOf(frame, path), path[#path], owner, metrics)
    end
end

local function AppendOneChild(child, queue, depths, depth, limit)
    if #queue >= limit then return true, true end
    if Safety.Public(child) and type(child) == "table" then
        local nextIndex = #queue + 1
        queue[nextIndex], depths[nextIndex] = child, depth
    end
    return false, false
end

-- Appends the given children for the next traversal depth. True when the
-- node limit cut the list short. A secret child is skipped: it is never
-- compared, used as a key or skinned.
local function AppendChildren(queue, depths, depth, limit, ...)
    return Safety.ReduceArgs(AppendOneChild, queue, depths, depth, limit, false, ...)
end

-- Checkmarks already reads this tuple. Share it inside this node visit only.
local function CollectChild(pass, child)
    local index = #pass.queue + 1
    if index > pass.limit then
        pass.truncated, pass.nodeLimited = true, true
    elseif type(child) == "table" then
        pass.queue[index], pass.depths[index] = child, pass.childDepth
    end
end

local function IsOwnedEquipmentHost(frame)
    -- Owned equipment UI has its own styling and lifecycle. Do not rescan its
    -- subtree as if it were Blizzard-authored chrome.
    return NS.CharacterDetails.IsHost(frame) or NS.CharacterStats.IsHost(frame)
        or NS.EQoLCharacter.IsHost(frame)
end

function GenericWindows.IsPrivateMenuBranch(frame)
    return IsOwnedEquipmentHost(frame) or NS.WindowControls.IsPrivateControl(frame)
end

local walkQueue, walkDepths, walkBusy = setmetatable({}, { __mode = "v" }), {}, false
local function RunTraversal(queue, depths, root, owner, metrics, maxDepth, maxNodes, rootIsNode)
    queue[1], depths[1] = root, 0
    metrics.queue, metrics.depths, metrics.limit = queue, depths, maxNodes
    local head = 1
    while head <= #queue and metrics.nodes < maxNodes do
        local current, depth = queue[head], depths[head]
        head = head + 1
        if IsOwnedEquipmentHost(current) then
            -- Skipped deliberately; see IsOwnedEquipmentHost.
        elseif current == metrics.nativeButton then
            -- The Shop's close button and a mode's nativeButton keep their complete artwork.
        elseif not CanSkin(current, metrics.allowImplicitProtected) then
            metrics.protected = metrics.protected + 1
        elseif depth == 1 and metrics.pages and Shared.DeferPage(root, current, metrics.pages) then
            -- A hidden page catches up on its native show signal.
        else
            metrics.nodes = metrics.nodes + 1
            metrics.append, metrics.collected, metrics.childDepth = depth < maxDepth and CollectChild or nil, false, depth + 1
            SkinNode(current, owner, metrics, current == root and not rootIsNode, current ~= root)
            if depth < maxDepth then
                if not metrics.collected and AppendChildren(queue, depths, depth + 1, maxNodes, Call(current, "GetChildren")) then
                    metrics.truncated, metrics.nodeLimited = true, true
                end
            elseif (Safety.Read(current, "GetNumChildren") or 0) > 0 then
                metrics.truncated = true
            end
        end
    end
    if head <= #queue or #queue >= maxNodes then metrics.truncated, metrics.nodeLimited = true, true end
    metrics.queue, metrics.depths, metrics.limit, metrics.childDepth, metrics.collected, metrics.append = nil, nil, nil, nil, nil, nil
end

local function TraverseTree(root, owner, metrics, maxDepth, maxNodes, rootIsNode)
    if walkBusy then return RunTraversal({}, {}, root, owner, metrics, maxDepth, maxNodes, rootIsNode) end
    walkBusy = true
    RunTraversal(walkQueue, walkDepths, root, owner, metrics, maxDepth, maxNodes, rootIsNode)
    for index = #walkQueue, 1, -1 do walkQueue[index], walkDepths[index] = nil, nil end
    walkBusy = false
end

local function TraversalLimits(mode)
    local maxDepth = tonumber(ModeValue(mode, "maxDepth", nil)) or GenericWindows.maxDepth
    local maxNodes = tonumber(ModeValue(mode, "maxNodes", nil)) or GenericWindows.maxNodes
    return math.max(0, math.min(12, math.floor(maxDepth))), math.max(1, math.min(1200, math.floor(maxNodes)))
end

local metricWorkingSets = {
    "surfaceTargets", "childSurfaceTargets", "controlTargets", "scrollTargets",
    "dynamicScrollBoxes", "allowImplicitProtected", "menuPopup", "legacyDropdown",
    "preserveRootArt", "accentOnly", "childSurfaces", "rootChromeTargets", "_scratch",
}

local function StoreFrameState(frame, owner, mode, metrics, previousState, rootSurfaceAttached)
    local state = previousState or {}
    if state.pageRefs or state.pageMode or type(mode) == "table" and mode.pages then Shared.RememberPages(state, frame, owner, mode, metrics) end
    state.owner, state.mode, state.bagPass, state.preparedShell = owner, mode, nil, nil
    state.rootSurfaceAttached, state.active = rootSurfaceAttached, true
    state.childSurfaceTargets, state.rootChromeTargets = metrics.childSurfaceTargets, metrics.rootChromeTargets
    ReleaseWorkingSets(metrics)
    for index = 1, #metricWorkingSets do metrics[metricWorkingSets[index]] = nil end
    frameStates[frame] = state
end

-- Fullscreen roots and preserveRootArt modes keep Blizzard's own backdrop,
-- including any art an earlier pass of this owner faded.
local function ResolveRootArt(frame, owner, metrics, wantsRootSurface, previous, isListItem)
    metrics.fullscreenGuarded = wantsRootSurface and not metrics.accentOnly and not isListItem
        and (previous and previous.preparedShell and Kit.WindowShellFits(frame) ~= true or IsFullscreenRoot(frame)) or false
    if metrics.fullscreenGuarded then
        metrics.preserveRootArt = true
    end
    if metrics.preserveRootArt and previous and previous.rootChromeTargets then
        for region in pairs(previous.rootChromeTargets) do
            NS.Cosmetics.Restore(region, owner)
        end
    end
end

-- Modes are shared, unchanged tables or strings, so each root spec is built
-- once per mode and shared by every frame (and pooled row) using it.
local rootSpecs = Kit.WeakSet()

local function RootSpec(mode, allowImplicitProtected)
    local key = mode == nil and NO_MODE or mode
    local spec = rootSpecs[key]
    if not spec then
        spec = {
            role = RootRole(mode),
            windowCorners = ModeValue(mode, "windowCorners", nil),
            motion = ModeValue(mode, "motion", nil),
            fadeOnly = ModeValue(mode, "fadeOnly", nil),
            radius = ModeValue(mode, "radius", 8),
            inset = ModeValue(mode, "inset", 0),
            border = ModeValue(mode, "border", nil),
            fillVisible = ModeValue(mode, "fillVisible", true) ~= false,
            fillAlphaScale = ModeValue(mode, "fillAlphaScale", nil),
            keepGlassFill = ModeValue(mode, "keepGlassFill", nil),
            solidScope = ModeValue(mode, "solidScope", nil),
            listItem = ModeValue(mode, "listItem", false) == true,
            allowImplicitProtected = allowImplicitProtected,
        }
        if ModeValue(mode, "menuPopup", false) then spec.appearanceToken, spec.resolveFill = "dropdown", NS.DropdownFill end
        rootSpecs[key] = spec
    end
    return spec
end

local RegisterDynamicScrollBox

-- While the Bags module paints the combined and reagent bag shell, the skin
-- keeps only the window's contents: no root surface and Blizzard's root art
-- left to the module. One derived mode per incoming mode.
local bagShellModes = Kit.WeakSet()
-- The dedicated adapter supplies CharacterFrame's art. The generic skin must
-- never register row or motion callbacks on Blizzard's native stats lists.
local characterShellMode = {
    rootSurface = false, accentOnly = true, maxDepth = 0, registerDynamicRows = false,
    allowImplicitProtected = true,
}

local function BagShellMode(mode)
    local key = mode == nil and NO_MODE or mode
    local result = bagShellModes[key]
    if result then return result end
    result = {}
    if type(mode) == "table" then
        for modeKey, value in pairs(mode) do result[modeKey] = value end
    elseif type(mode) == "string" then
        result.role = RootRole(mode)
    end
    result.rootSurface = false
    result.preserveRootArt = true
    bagShellModes[key] = result
    return result
end

local function OwnedMode(frame, mode)
    if frame == Safety.Field(_G, "CharacterFrame") then return characterShellMode end
    local ownership = NS.SuiteOwnership
    if ownership.IsBagShell(frame) and ownership.Owns("bagWindows") then
        return BagShellMode(mode)
    end
    return mode
end

local primaryButtonSpec = { role = "buttonPrimary", motion = false }
local function StylePrimaryButton(frame, owner, mode)
    local key = ModeValue(mode, "primaryButton", nil)
    if not key or NS.IsCombatLocked() then return end
    local section = ModeValue(mode, "primarySection", nil)
    local parent = frame
    if section then parent = Field(frame, section) end
    if not Safety.Public(parent) then return end
    local button = Field(parent, key)
    if Safety.Public(button) and button == nil and not section then button = Field(_G, key) end
    if Safety.Public(button) and Safety.CanDecorate(button) then
        NS.ControlSkin.ApplyButton(button, owner, primaryButtonSpec)
    end
end

local windowBorderSpec = { role = "shell", parentShell = true, fillVisible = false, motion = false, radius = 4 }
local browserChromeSpec = { role = "shell", parentShell = true, opaqueFill = true, motion = false, radius = 4 }
local windowTitleSpec = { role = "shell", border = 0, motion = false, radius = 0, hideWhenRounded = true }
local shopClosePath = { "CloseButton" }
local windowTitleBands = Kit.WeakSet()
local shopLogos = Kit.WeakSet()

local function CanPaintWindowRegion(region)
    return Safety.Public(region) and Safety.CanDecorate(region)
end

local function SkinShopLogo(portrait, band, owner)
    local native = Field(portrait, "portrait")
    if not CanPaintWindowRegion(native) or not Kit.ParentIs(native, portrait) then return end
    local logo = shopLogos[band]
    if not logo then
        logo = band:CreateTexture(nil, "ARTWORK")
        logo:SetSize(16, 16)
        logo:SetPoint("LEFT", band, "LEFT", 6, 0)
        logo:SetTexture("Interface\\Icons\\UI_Shop")
        local mask = band:CreateMaskTexture(nil, "ARTWORK")
        mask:SetAllPoints(logo)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        logo:AddMaskTexture(mask)
        logo:Hide()
        shopLogos[band] = logo
    end
    if not NS.Cosmetics.Fade(native, owner) then return end
    local state = OwnerState(owner)
    if not state.windowArt then state.windowArt = Kit.WeakSet() end
    state.windowArt[logo] = true
    logo:Show()
end

-- Keep the Shop's title text, portrait and controls above the static band.
local function AttachWindowTitle(frame, nineSlice, owner, metrics)
    local title = Field(frame, "TitleContainer")
    if not Safety.Public(title) or not CanSkin(title) or not Kit.ParentIs(title, frame) then return false end
    local borderLevel = PublicNumber(nineSlice, "GetFrameLevel")
    local titleLevel = PublicNumber(title, "GetFrameLevel")
    local portrait = Field(frame, "PortraitContainer")
    if not Safety.Public(portrait) then return end
    local portraitLevel = PublicNumber(portrait, "GetFrameLevel")
    if not borderLevel or not titleLevel or (portrait and not portraitLevel) then return end
    local level = math.min(borderLevel, titleLevel, portraitLevel or titleLevel) - 1
    if level < 0 then return end

    local record = windowTitleBands[frame]
    if not record then
        record = { band = Safety.CreateChildFrame("Frame", frame) }
        record.band:EnableMouse(false)
        windowTitleBands[frame] = record
    end
    local band = record.band
    if PublicNumber(band, "GetFrameLevel") ~= level then band:SetFrameLevel(level) end
    -- Owned relative anchors follow movement and scale. The title can change.
    if record.title ~= title then
        band:ClearAllPoints()
        band:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -1)
        band:SetPoint("BOTTOMRIGHT", title, "BOTTOMRIGHT", 22, -2)
        record.title = title
    end
    if not Attach(owner, band, windowTitleSpec, metrics) then return false end
    if CanPaintWindowRegion(portrait) and Kit.ParentIs(portrait, frame) then SkinShopLogo(portrait, band, owner) end
    return true
end

local function FadeBrowserDecor(frame, owner)
    local background = Field(frame, "Bg")
    if CanPaintWindowRegion(background) then NS.Cosmetics.Fade(background, owner) end

    local browser = Field(frame, "Browser")
    if not Safety.Public(browser) or not Kit.ParentIs(browser, frame) then return end
    local inset = Field(browser, "BrowserInset")
    if CanPaintWindowRegion(inset) and Kit.ParentIs(inset, browser) then NS.Cosmetics.Fade(inset, owner) end
end

local function SkinWindowChrome(frame, owner, metrics, kind)
    if NS.IsCombatLocked() then return end
    local nineSlice = Field(frame, "NineSlice")
    if not Safety.Public(nineSlice) or not CanSkin(nineSlice) or not Kit.ParentIs(nineSlice, frame) then return end
    -- HelpFrame's browser and spinner render at HIGH. One shell under them
    -- joins the title and body and covers the unequal native browser margins.
    local browser = kind == "browser"
    if not Attach(owner, nineSlice, browser and browserChromeSpec or windowBorderSpec, metrics) then return end
    if browser then
        FadeBrowserDecor(frame, owner)
    elseif not AttachWindowTitle(frame, nineSlice, owner, metrics) then
        NS.Surface.SetVisible(nineSlice, false)
        return
    end

    NS.Cosmetics.FadeNineSlice(nineSlice, owner, CanPaintWindowRegion)
    local streaks = Field(frame, "TopTileStreaks")
    if CanPaintWindowRegion(streaks) then NS.Cosmetics.Fade(streaks, owner) end
end

local function TrackRootMotion(frame, owner, mode, nativeListChrome, wantsRootSurface, metrics)
    if nativeListChrome then return end
    GenericWindows.TrackCollapseMotion(frame, owner)
    if wantsRootSurface and not metrics.accentOnly and not metrics.fullscreenGuarded then
        local role = RootRole(mode)
        local pages = frameStates[frame].pageRefs and mode.pages
        GenericWindows.TrackMenuMotion(frame, owner, role == "shell" or role == "panel", ModeValue(mode, "contentOnlyMotion", false), pages)
    end
end

local function EnsureRoot(frame, spec)
    return NS.Surface.Ensure(frame, spec, nil, true)
end

local function ApplyFrameNow(frame, owner, mode)
    if not frame then return false, "invalid", nil end
    -- A pooled row owns its contents. Window chrome, focus and motion belong to the enclosing window.
    local isListItem = ModeValue(mode, "listItem", false) == true
    if not isListItem then
        NS.WindowControls.TrackFocus(frame, owner)
        mode = OwnedMode(frame, mode)
    end
    local allowImplicitProtected = ModeValue(mode, "allowImplicitProtected", false) == true
    if not CanSkin(frame, allowImplicitProtected) then
        local compositor = Safety.CanAccessFrame(frame) and Safety.IsCompositorManaged(frame)
        return false, compositor and "compositor" or "protected", nil
    end
    if type((Field(frame, "CreateTexture"))) ~= "function" then return false, "invalid", nil end

    local previousState = frameStates[frame]
    local previous = previousState and previousState.owner == owner and previousState or nil
    local metrics = NewMetrics(mode, allowImplicitProtected)
    if previous and previous.active and previous.pageRefs and previous.mode == mode then metrics.pages = previous end
    local wantsRootSurface = ModeValue(mode, "rootSurface", true) ~= false
    ResolveRootArt(frame, owner, metrics, wantsRootSurface, previous, isListItem)

    local rootSurfaceAttached = false
    if wantsRootSurface and not metrics.fullscreenGuarded then
        if not Attach(owner, frame, RootSpec(mode, allowImplicitProtected), metrics, EnsureRoot) then
            ReleaseWorkingSets(metrics)
            return false, "surface", metrics
        end
        rootSurfaceAttached = true
        metrics.rootTextTracked = true
    elseif previous and previous.rootSurfaceAttached == true then
        NS.Surface.SetVisible(frame, false)
    end

    local chrome = ModeValue(mode, "windowChrome")
    local path = chrome == "shop" and shopClosePath or ModeValue(mode, "nativeButton")
    local button = path and Kit.PathOf(frame, path)
    if Safety.Public(button) and Kit.IsDescendantOf(button, frame) then metrics.nativeButton = button end
    if chrome then SkinWindowChrome(frame, owner, metrics, chrome) end
    local nativeListChrome = ModeValue(mode, "nativeListChrome", false)
    if not metrics.accentOnly and not isListItem then
        SkinExplicitFields(frame, owner, metrics, nativeListChrome)
    end
    if nativeListChrome then
        Shared.SkinNativeListRoot(frame, owner, metrics)
    else
        TraverseTree(frame, owner, metrics, TraversalLimits(mode))
    end
    if not isListItem then
        Shared.FinishWindowControls(frame, owner, metrics)
        StylePrimaryButton(frame, owner, mode)
    end

    local ownerState = OwnerState(owner)
    ownerState.active = true
    if ModeValue(mode, "registerDynamicRows", true) ~= false then
        for scrollBox in pairs(metrics.dynamicScrollBoxes) do
            RegisterDynamicScrollBox(scrollBox, owner, allowImplicitProtected, metrics.menuPopup)
        end
    end
    if not metrics.childSurfaces and previous and previous.childSurfaceTargets then
        for target in pairs(previous.childSurfaceTargets) do
            NS.Surface.SetVisible(target, false)
        end
    end

    StoreFrameState(frame, owner, mode, metrics, previousState, rootSurfaceAttached)
    ownerState.frames[frame] = true
    -- LootFrame animates both the window and its pooled rows; even a content
    -- motion scan can reach those rows after the shell-only pass.
    if frame == LootFrame then return true, "applied", metrics end
    if not isListItem then
        TrackRootMotion(frame, owner, mode, nativeListChrome, wantsRootSurface, metrics)
        metrics.windowControls = NS.WindowControls.Attach(frame, owner) == true
    end
    return true, "applied", metrics
end

-- Rows usually keep their text in child frames (a name or detail frame), so
-- the yellow refresh follows the row's own subtree within the depth and node
-- bounds of its first pass (the row mode). Varargs keep the walk
-- allocation-free; children the full pass skips are skipped here too.
local CollectRowChildren

local function CollectRowTree(nodes, frame, mode, depth, budget)
    nodes[#nodes + 1] = frame
    if depth >= mode.maxDepth or budget <= 0 then return budget end
    return CollectRowChildren(nodes, mode, depth + 1, budget, Call(frame, "GetChildren"))
end

local function CollectOneRowChild(child, nodes, mode, depth, _, budget)
    if budget <= 0 then return 0, true end
    if Safety.Public(child) and type(child) == "table" and not IsOwnedEquipmentHost(child)
        and CanSkin(child, mode.allowImplicitProtected) then
        budget = CollectRowTree(nodes, child, mode, depth, budget - 1)
    end
    return budget, budget <= 0
end

CollectRowChildren = function(nodes, mode, depth, budget, ...)
    if budget <= 0 then return 0 end
    return Safety.ReduceArgs(CollectOneRowChild, nodes, mode, depth, nil, budget, ...)
end

-- Blizzard initializes pooled ScrollBox rows on every scroll and data
-- refresh. A recycled row keeps every surface and faded region from its
-- first pass, so only element-dependent state is refreshed: Blizzard's
-- yellow text, the selected menu entry and the native check/expand glyphs.
local function RefreshRowText(row, mode, nodes)
    local yellow = NS.BlizzardYellow
    yellow.TrackFrames(nodes, #nodes)
    if mode.menuPopup then yellow.TrackMenuSelection(row) end
end

-- Descendant refreshes walk afresh (their pools can add children); the
-- scratch list keeps them allocation-free.
local scratchNodes = {}

local function RefreshTrackedRow(row, owner, mode)
    for index = #scratchNodes, 1, -1 do scratchNodes[index] = nil end
    CollectRowTree(scratchNodes, row, mode, 0, mode.maxNodes - 1)
    RefreshRowText(row, mode, scratchNodes)
    NS.Checkmarks.TrackFrame(row, owner, nil, nil, #scratchNodes == 1)
end

-- Graphics.xml puts Base and Raid quality controls in the same pooled row,
-- including the hidden tab's children. Keep its budget separate from ordinary rows.
local function RowSkinMode(row, mode)
    if mode.menuPopup then return mode end
    local base = Field(row, "BaseQualityControls")
    if not Safety.Public(base) or type(base) ~= "table" then return mode end
    local raid = Field(row, "RaidQualityControls")
    if Safety.Public(raid) and type(raid) == "table" then
        return graphicsRowModes[mode.allowImplicitProtected]
    end
    return mode
end

-- Use the public children already visited for glyphs. Rebuild only this row
-- on a changed identity, order, owner or generation. Never retain a secret.
local rowNodes = setmetatable({}, { __mode = "k" })
local function RecordRowChild(nodes, child)
    local i = nodes.seen + 1
    nodes.seen = i
    if i > 480 then nodes.overflow = true return end
    if nodes.direct[i] ~= child then nodes.direct[i], nodes.dirty = child, true end
end

local function RefreshRecycledRow(row, registration)
    local generation = registration.ownerState.generation
    local nodes = rowNodes[row]
    if not nodes or nodes.generation ~= generation or nodes.registration ~= registration then
        nodes = { generation = generation, registration = registration, direct = {}, append = RecordRowChild, dirty = true }
        rowNodes[row] = nodes
    end
    nodes.seen, nodes.collected = 0, false
    NS.Checkmarks.TrackFrame(row, registration.owner, nil, nodes, nodes.count == 0)
    if nodes.dirty or nodes.seen ~= nodes.count then
        for i = #nodes, 2, -1 do nodes[i] = nil end
        for i = #nodes.direct, nodes.seen + 1, -1 do nodes.direct[i] = nil end
        nodes.count, nodes.dirty = nodes.seen, nil
        local mode = RowSkinMode(row, registration.mode)
        if nodes.collected and not nodes.overflow then
            nodes[1] = row
            CollectRowChildren(nodes, mode, 1, mode.maxNodes - 1, unpack(nodes.direct, 1, nodes.count))
        else
            nodes[1] = nil
            CollectRowTree(nodes, row, mode, 0, mode.maxNodes - 1)
            if nodes.overflow then rowNodes[row] = nil end
        end
    end
    RefreshRowText(row, registration.mode, nodes)
end

local RefreshVisibleRows

-- Registered once per ScrollBox as callback(registration, row).
local function OnRowInitialized(registration, row)
    local ownerState = registration.ownerState
    -- Native row initialization can overwrite text and check colors in combat.
    -- Refresh only safe targets; never queue a job for every pooled row.
    if not ownerState.active or not Safety.Public(row) or not row then return end
    if Kit.IsHidden(registration.box[1]) then
        registration.catchUp = true
        Kit.DeferHidden(registration.box[1], registration, RefreshVisibleRows, registration)
        return
    end
    if NS.IsCombatLocked() and not CanSkin(row, false) then return end
    if registration.catchUp then
        RefreshVisibleRows(registration)
        return
    end
    if ownerState.skinnedRows[row] == ownerState.generation then
        RefreshRecycledRow(row, registration)
    elseif not Shared.IsSpacer(row) and ApplyFrameNow(row, registration.owner, RowSkinMode(row, registration.mode)) then
        ownerState.skinnedRows[row] = ownerState.generation
    end
end

RefreshVisibleRows = function(registration)
    local ownerState = registration.ownerState
    if not ownerState.active then return end
    local scrollBox = registration.box[1]
    if not scrollBox or Kit.DeferHidden(scrollBox, registration, RefreshVisibleRows, registration) then return end
    -- A protected ScrollBox keeps one continuation for its hidden obligation.
    if NS.IsCombatLocked() and not CanSkin(scrollBox, false) then
        ownerState.deferred[registration.key] = true
        NS.CombatGate.RunOrDefer(registration.key, registration.refreshRows)
        return
    end
    NS.CombatGate.Cancel(registration.key)
    ownerState.deferred[registration.key] = nil
    registration.catchUp = false
    Kit.ForEachRow(scrollBox, registration.visitRow)
end

RegisterDynamicScrollBox = function(scrollBox, owner, allowImplicitProtected, menuPopup)
    GenericWindows.TrackScrollMotion(scrollBox, owner)
    local ownerState = OwnerState(owner)
    if ownerState.scrollBoxes[scrollBox] then return false end
    local registration = {
        ownerState = ownerState,
        owner = owner,
        mode = ScrollRowMode(scrollBox, allowImplicitProtected == true, menuPopup == true),
    }
    registration.box = setmetatable({ scrollBox }, { __mode = "v" })
    registration.catchUp = true
    registration.key = "generic-rows:" .. OwnerKey(owner) .. ":" .. tostring(scrollBox)
    registration.refreshRows = function() RefreshVisibleRows(registration) end
    registration.visitRow = function(row) OnRowInitialized(registration, row) end
    registration.event = Kit.RegisterRowCallback(scrollBox, OnRowInitialized, registration)
    if not registration.event then return false end
    ownerState.scrollBoxes[scrollBox] = registration
    EnsureThemeListener()
    if not Kit.DeferHidden(scrollBox, registration, RefreshVisibleRows, registration) then
        RefreshVisibleRows(registration)
    end
    return true
end

-- A pooled frame that Blizzard acquires after a root's pass (from its own
-- pools, not a ScrollBox) takes the node pass that root's traversal gives
-- every descendant: no root surface, root chrome or frame state of its own.
-- mode is the root's mode with limits for the frame's own subtree. Each
-- target retains its own combat guard; hidden pools perform no work.
function GenericWindows.ApplyDescendant(frame, owner, mode)
    owner = owner or DEFAULT_OWNER
    if not Safety.Public(frame) or not frame or Kit.IsHidden(frame) then return false end
    local allowImplicitProtected = ModeValue(mode, "allowImplicitProtected", false) == true
    if not CanSkin(frame, allowImplicitProtected) then return false end
    local metrics = Shared.AcquireDescendant(mode, allowImplicitProtected)
    local maxDepth, maxNodes = TraversalLimits(mode)
    TraverseTree(frame, owner, metrics, maxDepth, maxNodes, true)
    OwnerState(owner).active = true
    if ModeValue(mode, "registerDynamicRows", true) ~= false then
        for scrollBox in pairs(metrics.dynamicScrollBoxes) do
            RegisterDynamicScrollBox(scrollBox, owner, allowImplicitProtected, metrics.menuPopup)
        end
    end
    local complete = not metrics.nodeLimited and metrics.protected == 0 and metrics.errors == 0
    Shared.ReturnDescendant(metrics)
    return true, complete
end

-- The same refresh for a pooled frame Blizzard filled again after its node
-- pass (ApplyDescendant): its surfaces and faded regions stay, while
-- Blizzard's gold text and native glyphs are tracked again. Allocation-free.
function GenericWindows.RefreshDescendant(frame, owner, mode)
    if not Safety.Public(frame) or not frame or Kit.IsHidden(frame)
        or not CanSkin(frame, ModeValue(mode, "allowImplicitProtected", false)) then return false end
    RefreshTrackedRow(frame, owner or DEFAULT_OWNER, mode)
    return true
end

function GenericWindows.ApplyFrame(frame, owner, mode, deferToOwner)
    owner = owner or DEFAULT_OWNER
    if NS.IsCombatLocked() and not deferToOwner then
        local ownerState = OwnerState(owner)
        local key = "generic-frame:" .. OwnerKey(owner) .. ":" .. tostring(frame)
        ownerState.deferred[key] = true
        NS.CombatGate.RunOrDefer(key, function()
            ownerState.deferred[key] = nil
            if ownerState.active then
                if not Kit.DeferHidden(frame, ownerState, GenericWindows.ApplyFrame, frame, owner, mode) then
                    ApplyFrameNow(frame, owner, mode)
                end
            end
        end)
        if CanSkin(frame) then return ApplyFrameNow(frame, owner, mode) end
        return false, "combat"
    end
    return ApplyFrameNow(frame, owner, mode)
end

Shared.CatalogMode = CatalogMode
Shared.OwnedMode, Shared.RootSpec = OwnedMode, RootSpec
Shared.ApplyFrameNow = ApplyFrameNow

return GenericWindows
