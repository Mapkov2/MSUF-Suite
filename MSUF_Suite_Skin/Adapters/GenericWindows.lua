local _, NS = ...

-- Catalog-driven, conservative coverage for Blizzard windows which do not
-- need a purpose-built adapter. The catalog supplies roots; this module only
-- walks their bounded child trees once when the root (or its LoD addon) is
-- available. It never scans the global frame list or polls. The shared
-- Surface layer attaches enter/leave hooks only to safe, skinned menu buttons.
--
-- Four files, in TOC order:
--   GenericWindows.lua         owner state, native chrome and its fading,
--                              the theme listener and disabling an owner
--   GenericWindowsNodes.lua    the skinning of single nodes
--   GenericWindowsFrames.lua   frame passes: named controls, the bounded
--                              child traversal and pooled ScrollBox rows
--   GenericWindowsCatalog.lua  catalog entries, load-on-demand and status
local GenericWindows = {
    maxDepth = 6,
    maxNodes = 480,
}
NS.GenericWindows = GenericWindows
local TrackScrollMotion, ReleaseScrollMotion = function() end, function() end
function GenericWindows.SetScrollMotionProvider(track, release)
    TrackScrollMotion, ReleaseScrollMotion = track, release
end
local TrackCollapseMotion, ReleaseCollapseMotion = function() end, function() end
function GenericWindows.SetCollapseMotionProvider(track, release) TrackCollapseMotion, ReleaseCollapseMotion = track, release end
function GenericWindows.TrackCollapseMotion(target, owner) TrackCollapseMotion(target, owner) end
local TrackMenuMotion, ReleaseMenuMotion, PrepareWindowMotion = function() end, function() end, function() end
function GenericWindows.SetMenuMotionProvider(track, release, prepare)
    TrackMenuMotion, ReleaseMenuMotion, PrepareWindowMotion = track, release, prepare
end
function GenericWindows.TrackMenuMotion(target, owner, window, contentOnly, pages)
    return TrackMenuMotion(target, owner, contentOnly == true, window, pages)
end
function GenericWindows.PrepareWindowMotion(target, owner) PrepareWindowMotion(target, owner) end
local TrackContentMotion, ReleaseContentMotion = function() end, function() end
function GenericWindows.SetContentMotionProvider(track, release)
    TrackContentMotion, ReleaseContentMotion = track, release
end
function GenericWindows.TrackScrollMotion(target, owner)
    TrackContentMotion(target, owner)
    return TrackScrollMotion(target, owner)
end

local Safety = NS.Safety
local Field = Safety.Field
local Kit = NS.AdapterKit

local DEFAULT_OWNER = "blizzardWindows"

local frameStates = Kit.WeakSet()
local themeListenerRegistered = false

local backgroundFields = {
    "Bg", "BG", "Background", "background", "Backdrop",
    "bg", "ClassBackground", "BuybackBG", "TopBarBg", "TextBackground",
    "ModelBackground", "InboxFrameBg", "evergreenBg", "LoreBackground",
    "PageBackground", "PanelBackground", "ListBackground", "BlackBG",
    "BackgroundOverlay", "BackgroundTopLeft", "BackgroundTopRight",
    "BackgroundBotLeft", "BackgroundBotRight", "BgTop", "BgMiddle", "BgBottom",
    "ModelNameBackground", "ShadowOverlay",
    "InsetBorderBottomLeft", "InsetBorderBottomRight", "InsetBorderBottom",
    "InsetBorderLeft", "InsetBorderRight",
    "TopTileStreaks", "BottomTileStreaks", "BackgroundTile",
    "BackgroundTexture", "TitleBg", "TitleBG", "HeaderBg", "HeaderBG",
    "FooterBg", "FooterBG", "InsetBg", "InsetBG", "PortraitOverlay",
}

local nineSliceFields = {
    "NineSlice", "Border", "InsetBorder", "BackgroundNineSlice",
}

local nineSlicePieceFields = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center",
}


local dialogHeaderFields = { "LeftBG", "CenterBG", "RightBG" }
local flatBackgroundFields = { "BottomLeft", "BottomRight", "BottomEdge", "TopSection" }
-- Retail TranslucentFrameTemplate predates NineSlicePanelTemplate. Its dialog
-- border is eight direct texture members on the frame instead of a NineSlice
-- child. Require the complete inherited contract (including Bg) so similarly
-- named semantic corners or item borders fail closed.
local translucentFrameBorderFields = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopBorder", "BottomBorder", "LeftBorder", "RightBorder",
}

-- Shared/Dialog/DialogTemplates.xml gives every non-secure DialogBorder*
-- variant the "Dialog" NineSlice layout. Require that key-value plus all
-- eight direct DiamondMetal pieces so arbitrary semantic NineSlices are never
-- consumed. SecureDialogBorder* writes similar pieces manually but has no
-- layoutType and therefore deliberately fails this contract.
local dialogBorderFields = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
}

-- Pooled ScrollBox rows share one mode per protection/menu variant.
local ROW_NODE_LIMIT = 120
local GRAPHICS_ROW_NODE_LIMIT = 224
local function RowMode(allowImplicitProtected, menuPopup, maxNodes, rootSurface)
    return {
        role = "card",
        radius = 4,
        inset = 0,
        listItem = true,
        maxDepth = 4,
        maxNodes = maxNodes,
        allowImplicitProtected = allowImplicitProtected,
        menuPopup = menuPopup,
        rootSurface = rootSurface,
    }
end

local rowModes = {
    [true] = { [true] = RowMode(true, true, ROW_NODE_LIMIT), [false] = RowMode(true, false, ROW_NODE_LIMIT) },
    [false] = { [true] = RowMode(false, true, ROW_NODE_LIMIT), [false] = RowMode(false, false, ROW_NODE_LIMIT) },
}
local graphicsRowModes = {
    [true] = RowMode(true, false, GRAPHICS_ROW_NODE_LIMIT),
    [false] = RowMode(false, false, GRAPHICS_ROW_NODE_LIMIT),
}
-- LegacyWindowsAchievements paints the card of these rows, and a row holds one surface.
local achievementRowModes = {
    [true] = RowMode(true, false, ROW_NODE_LIMIT, false),
    [false] = RowMode(false, false, ROW_NODE_LIMIT, false),
}

local function ScrollRowMode(scrollBox, allowImplicitProtected, menuPopup)
    local achievements = not NS.Client.isForever and Safety.Field(_G, "AchievementFrameAchievements")
    if achievements and Safety.Field(achievements, "ScrollBox") == scrollBox then
        return achievementRowModes[allowImplicitProtected]
    end
    return rowModes[allowImplicitProtected][menuPopup]
end

local function CanSkin(frame, allowImplicitProtected)
    return Safety.CanCreateRegions(frame, allowImplicitProtected and not NS.IsCombatLocked())
end

local function ObjectName(object)
    local name = Safety.Read(object, "GetName")
    return type(name) == "string" and name or ""
end

local function HasAnyFieldTable(object, fields)
    for index = 1, #fields do
        if object[fields[index]] ~= nil then return true end
    end
    return false
end

-- Owner states are never forgotten: a disabled owner keeps its generation.
local Owners = Kit.NewOwners({
    default = DEFAULT_OWNER,
    active = true,
    surfaces = true,
    init = function(state)
        state.frames = Kit.WeakSet()
        state.glyphs = Kit.WeakSet()
        state.glyphRoles = Kit.WeakSet()
        state.scrollBoxes = Kit.WeakSet()
        -- row -> generation of its last full skin pass
        state.skinnedRows = Kit.WeakSet()
        state.generation = 1
    end,
})
local ownerStates, OwnerState = Owners.owners, Owners.State

local function OwnerKey(owner)
    return tostring(owner or DEFAULT_OWNER)
end

local function TrackSurface(owner, target)
    OwnerState(owner).surfaces[target] = true
end

local function CountControl(owner, control, metrics)
    TrackSurface(owner, control)
    if not metrics.controlTargets[control] then
        metrics.controlTargets[control] = true
        metrics.controls = metrics.controls + 1
    end
end

local function Attach(owner, target, spec, metrics, apply)
    if not target or not CanSkin(target, spec.allowImplicitProtected) then
        return false
    end
    if not (apply or NS.Surface.Attach)(target, spec) then
        metrics.errors = metrics.errors + 1
        return false
    end
    TrackSurface(owner, target)
    if not metrics.surfaceTargets[target] then
        metrics.surfaceTargets[target] = true
        metrics.surfaces = metrics.surfaces + 1
    end
    return true
end

-- targets collects regions faded on a root so a later preserveRootArt pass
-- can restore exactly those.
local function Fade(owner, region, targets)
    if NS.IsCombatLocked() and not Safety.CanDecorate(region) then return end
    if type(region) == "table" and NS.Cosmetics.Fade(region, owner) and targets then
        targets[region] = true
    end
end

-- Fade over Field(object, key) for each key, with both inlined: every
-- traversal node takes this pass over the separator fields.
local function FadeFields(owner, object, fields, targets)
    if type(object) ~= "table" then return end
    for index = 1, #fields do
        local region = object[fields[index]]
        if type(region) == "table" and Safety.Public(region) and (not NS.IsCombatLocked() or Safety.CanDecorate(region))
            and NS.Cosmetics.Fade(region, owner) and targets then
            targets[region] = true
        end
    end
end

local function HasDirectTextureMember(frame, key)
    local region = frame[key]
    return type(region) == "table" and Kit.ObjectType(region) == "Texture" and Kit.ParentIs(region, frame)
end

local function HasTranslucentFrameChrome(frame)
    if type(frame) ~= "table" or not HasDirectTextureMember(frame, "Bg") then return false end
    for index = 1, #translucentFrameBorderFields do
        if not HasDirectTextureMember(frame, translucentFrameBorderFields[index]) then
            return false
        end
    end
    return true
end

local function HasDialogBorderChrome(frame)
    if type(frame) ~= "table" then return false end
    local layout = frame.layoutType
    if not Safety.Public(layout) or layout ~= "Dialog" then return false end
    for index = 1, #dialogBorderFields do
        if not HasDirectTextureMember(frame, dialogBorderFields[index]) then
            return false
        end
    end
    return true
end

local function HasChrome(frame)
    if type(frame) ~= "table" then return false end
    if HasAnyFieldTable(frame, backgroundFields) or HasAnyFieldTable(frame, nineSliceFields) then
        return true
    end
    return HasTranslucentFrameChrome(frame) or HasDialogBorderChrome(frame)
end

local function FadeDialogBorderChrome(owner, frame, targets)
    FadeFields(owner, frame, dialogBorderFields, targets)
    Fade(owner, Field(frame, "Center"), targets)
    Fade(owner, Field(frame, "Bg"), targets)
end

local function FadeChrome(frame, owner, targets)
    FadeFields(owner, frame, backgroundFields, targets)
    if HasTranslucentFrameChrome(frame) then
        FadeFields(owner, frame, translucentFrameBorderFields, targets)
    end
    if HasDialogBorderChrome(frame) then
        FadeDialogBorderChrome(owner, frame, targets)
    end
    for index = 1, #nineSliceFields do
        local nineSlice = Field(frame, nineSliceFields[index])
        if nineSlice then
            FadeFields(owner, nineSlice, nineSlicePieceFields, targets)
            Fade(owner, Field(nineSlice, "Bg"), targets)
            Fade(owner, Field(nineSlice, "Background"), targets)
        end
    end
    FadeFields(owner, Field(frame, "Header"), dialogHeaderFields, targets)
    FadeFields(owner, Field(frame, "FlatBackground"), flatBackgroundFields, targets)
end

local function ConcealField(parent, key, owner, targets)
    local region = Field(parent, key)
    if Kit.ParentIs(region, parent) and NS.Cosmetics.FadeDecoration(region, owner) then
        targets[region] = true
    end
end

local function ConcealPanelArt(panel, owner, targets)
    ConcealField(panel, "Bg", owner, targets)
    local nine = Field(panel, "NineSlice")
    if Kit.ParentIs(nine, panel) and Safety.CanDecorate(nine, true) then
        for index = 1, #nineSlicePieceFields do
            ConcealField(nine, nineSlicePieceFields[index], owner, targets)
        end
    end
end

-- PortraitFrameBaseTemplate is shared by merchants, questgivers and other
-- Blizzard panels. Native theme and layout code can reveal its artwork after
-- the shell was painted. Only its named decorative textures are concealed.
local function ConcealPortraitChrome(frame, owner, targets)
    local layout = Field(frame, "layoutType")
    if not Safety.Public(layout) or (layout ~= "PortraitFrameTemplate" and layout ~= "PortraitFrameTemplateMinimizable") then return end
    if not Kit.ParentIs(Field(frame, "NineSlice"), frame) then return end
    ConcealPanelArt(frame, owner, targets)
    ConcealField(frame, "TopTileStreaks", owner, targets)
    local inset = Field(frame, "Inset")
    if Kit.ParentIs(inset, frame) and Safety.CanDecorate(inset, true) then
        ConcealPanelArt(inset, owner, targets)
    end
    if frame == GossipFrame then ConcealField(frame, "Background", owner, targets) end
end

local function FadeAtlasRegion(region, owner, targets, atlases)
    local atlas = Safety.Read(region, "GetAtlas")
    if atlas ~= nil and atlases[atlas] then Fade(owner, region, targets) end
end

local function FadeAtlasRegions(frame, owner, targets, atlases)
    Kit.ForEachRegion(frame, FadeAtlasRegion, owner, targets, atlases)
end

local themeDomains = {
    theme = true, color = true, appearance = true, geometry = true, profile = true,
}

-- An arrow on a disabled button (a pager on its first or last page) reads
-- muted, as Blizzard greys its own arrow there.
local function GlyphColor(button, role)
    if role == "accentBright" and Safety.Read(button, "IsEnabled") == false then role = "muted" end
    return NS.Theme.GetColor(role)
end

local function PaintGlyph(ownerState, button, glyph)
    glyph:SetTextColor(GlyphColor(button, ownerState.glyphRoles[button] or "accentBright"))
end

local function RecolorText()
    for _, ownerState in pairs(ownerStates) do
        if ownerState.textColors then Kit.RefreshTextColors(ownerState.textColors) end
        for button, glyph in pairs(ownerState.glyphs) do PaintGlyph(ownerState, button, glyph) end
    end
end

-- Blizzard enables and disables a pager's buttons on every page.
local watchedGlyphs = Kit.WeakSet()
local function OnGlyphButtonEnabled(button)
    for _, ownerState in pairs(ownerStates) do
        local glyph = ownerState.active and ownerState.glyphs[button]
        if glyph then PaintGlyph(ownerState, button, glyph) end
    end
end

local function WatchGlyph(button)
    if watchedGlyphs[button] then return end
    watchedGlyphs[button] = true
    NS.PublicWidgets.WatchEnabled(button, OnGlyphButtonEnabled)
end

-- Repaints the glyphs and parchment labels, once per frame of settings
-- writes. A theme change also makes every pooled row take one full skin pass
-- again on its next initialization.
local function OnThemeChanged(_, domain)
    if themeDomains[domain] == true then
        for _, ownerState in pairs(ownerStates) do ownerState.generation = ownerState.generation + 1 end
    end
    NS.Registry.QueueJob(RecolorText)
end

local function EnsureThemeListener()
    if not themeListenerRegistered then
        NS.Registry.AddListener(GenericWindows, OnThemeChanged)
        themeListenerRegistered = true
    end
end

-- Quest fonts are black. A window whose root pass hides the parchment under
-- them lists the labels by theme role (mode.parchmentLabels): global names,
-- or paths from the window.
local function PaintParchmentLabels(frame, owner, labels)
    local ownerState = OwnerState(owner)
    local colors = ownerState.textColors or Kit.NewTextColors()
    ownerState.textColors = colors
    for role, list in pairs(labels) do
        for index = 1, #list do
            local label = list[index]
            if type(label) == "table" then label = Kit.PathOf(frame, label) else label = Field(_G, label) end
            if Safety.HasMethod(label, "GetFontString") then label = Safety.Call(label, "GetFontString") end
            Kit.SetTextColor(colors, label, role)
        end
    end
    EnsureThemeListener()
end

-- Shared ControlSkin, IconSkin, Checkmarks, ScrollBarSkin and Cosmetics
-- state of this owner, restored exactly once per disable.
local function RestoreOwnerSkins(owner)
    ReleaseScrollMotion(owner)
    ReleaseCollapseMotion(owner)
    ReleaseContentMotion(owner)
    ReleaseMenuMotion(owner)
    NS.IconSkin.DisableOwner(owner)
    NS.ControlSkin.DisableOwner(owner)
    NS.Checkmarks.UntrackOwner(owner)
    NS.ScrollBarSkin.DisableOwner(owner)
    NS.Cosmetics.RestoreOwner(owner)
end

local function DeactivateOwnerState(owner, ownerState)
    ownerState.active = false
    Kit.CancelDeferred(ownerState)
    if ownerState.catalogRequests then
        for _, request in pairs(ownerState.catalogRequests) do Kit.CancelHidden(request) end
    end
    for scrollBox, registration in pairs(ownerState.scrollBoxes) do
        Kit.CancelHidden(registration)
        Kit.UnregisterRowCallback(scrollBox, registration.event, registration)
    end
    ownerState.scrollBoxes = Kit.WeakSet()
    ownerState.skinnedRows = Kit.WeakSet()
    ownerState.generation = ownerState.generation + 1

    RestoreOwnerSkins(owner)
    for target in pairs(ownerState.surfaces) do
        NS.Surface.SetVisible(target, false)
    end
    if ownerState.windowArt then
        for texture in pairs(ownerState.windowArt) do texture:Hide() end
    end
    for _, glyph in pairs(ownerState.glyphs) do
        glyph:Hide()
    end
    if ownerState.textColors then Kit.RestoreTextColors(ownerState.textColors) end
    for frame in pairs(ownerState.frames) do
        local state = frameStates[frame]
        if state and state.owner == owner then
            if state.pageMode then Kit.CancelHidden(state) end
            state.active = false
        end
    end
end

local function RevealPage(state, root, page)
    if not state.active or not state.pageMode or frameStates[root] ~= state or not Kit.ParentIs(page, root) then return end
    local present = false
    for _, key in ipairs(state.mode.pages) do
        local child = Safety.Field(root, key)
        if Safety.Public(child) and child == page then present = true break end
    end
    if not present then return end
    if NS.IsCombatLocked() then
        GenericWindows.ApplyFrame(root, state.owner, state.mode)
    else
        GenericWindows.ApplyDescendant(page, state.owner, state.pageMode)
    end
end

-- Only previously painted direct pages with a native show handler qualify.
-- Unknown child trees and newly adopted roots take the normal bounded pass.
local function DeferPage(root, page, state)
    if Safety.Read(page, "IsShown") ~= false or not Kit.ParentIs(page, root) then return false end
    local keys = state.mode.pages
    for i = 1, #keys do
        local child = Safety.Field(root, keys[i])
        if Safety.Public(child) and child == page and state.pageRefs[i] == page
            and Kit.HasShowHandler(page) then
            if not state.pageMode then
                local mode = {}
                for key, value in pairs(state.mode) do mode[key] = value end
                mode.maxDepth, mode.pages = state.mode.maxDepth - 1, nil
                state.pageMode = mode
            end
            return Kit.DeferHidden(page, state, RevealPage, state, root, page)
        end
    end
end

local function RememberPages(state, frame, owner, mode, metrics)
    metrics.pages = nil
    if state.pageMode and (state.mode ~= mode or state.owner ~= owner) then Kit.CancelHidden(state) state.pageMode = nil end
    if type(mode) ~= "table" or not mode.pages or metrics.nodeLimited or metrics.protected > 0 or metrics.errors > 0 then
        state.pageRefs = nil
        return
    end
    state.pageRefs = state.pageRefs or {}
    for i = 1, #mode.pages do
        local child = Safety.Field(frame, mode.pages[i])
        state.pageRefs[i] = Safety.Public(child) and child or nil
    end
end

-- Undoes every frame pass of this owner, exactly once per disable.
local function DeactivateOwner(owner)
    local ownerState = ownerStates[owner]
    if ownerState then
        DeactivateOwnerState(owner, ownerState)
    else
        RestoreOwnerSkins(owner)
    end
end

local function ModeValue(mode, key, fallback)
    if type(mode) == "table" and mode[key] ~= nil then
        return mode[key]
    end
    return fallback
end

local scratchSurfaceTargets, scratchControlTargets = Kit.WeakSet(), Kit.WeakSet()
local scratchScrollTargets, scratchDynamicScrollBoxes = Kit.WeakSet(), Kit.WeakSet()
local metricsBusy = false

local function WipeTable(target)
    for key in pairs(target) do target[key] = nil end
end

local function ReleaseWorkingSets(metrics)
    if not metrics._scratch then return end
    WipeTable(scratchSurfaceTargets)
    WipeTable(scratchControlTargets)
    WipeTable(scratchScrollTargets)
    WipeTable(scratchDynamicScrollBoxes)
    metrics.surfaceTargets, metrics.controlTargets = nil, nil
    metrics.scrollTargets, metrics.dynamicScrollBoxes = nil, nil
    metrics._scratch, metricsBusy = nil, false
end

local function NewMetrics(mode, allowImplicitProtected)
    local useScratch = not metricsBusy
    if useScratch then metricsBusy = true end
    return {
        nodes = 0, surfaces = 0, controls = 0, scrollBars = 0, protected = 0, errors = 0,
        truncated = false, nodeLimited = false, _scratch = useScratch or nil,
        surfaceTargets = useScratch and scratchSurfaceTargets or {},
        controlTargets = useScratch and scratchControlTargets or {},
        scrollTargets = useScratch and scratchScrollTargets or {},
        dynamicScrollBoxes = useScratch and scratchDynamicScrollBoxes or {},
        childSurfaceTargets = Kit.WeakSet(), rootChromeTargets = Kit.WeakSet(),
        allowImplicitProtected = allowImplicitProtected,
        menuPopup = ModeValue(mode, "menuPopup", false) == true,
        legacyDropdown = ModeValue(mode, "legacyDropdown", false) == true,
        preserveRootArt = ModeValue(mode, "preserveRootArt", false) == true,
        accentOnly = ModeValue(mode, "accentOnly", false) == true,
        childSurfaces = ModeValue(mode, "childSurfaces", true) ~= false,
    }
end


-- Descendant passes never expose their metrics. Lend the complete workspace
-- to one pass, so an error or a nested callback cannot share its live sets.
local spare
local function AcquireDescendant(mode, implicit)
    local pass = spare
    spare = nil
    if not pass then
        pass = {
            surfaceTargets = {}, controlTargets = {}, scrollTargets = {}, dynamicScrollBoxes = {},
            childSurfaceTargets = {}, rootChromeTargets = {},
        }
    end
    pass.nodes, pass.controls, pass.scrollBars, pass.surfaces, pass.protected, pass.errors = 0, 0, 0, 0, 0, 0
    pass.truncated, pass.nodeLimited, pass.allowImplicitProtected = false, false, implicit
    pass.menuPopup = ModeValue(mode, "menuPopup", false) == true
    pass.legacyDropdown = ModeValue(mode, "legacyDropdown", false) == true
    pass.preserveRootArt = ModeValue(mode, "preserveRootArt", false) == true
    pass.accentOnly = ModeValue(mode, "accentOnly", false) == true
    pass.childSurfaces = ModeValue(mode, "childSurfaces", true) ~= false
    return pass
end

local function ReturnDescendant(pass)
    WipeTable(pass.surfaceTargets)
    WipeTable(pass.controlTargets)
    WipeTable(pass.scrollTargets)
    WipeTable(pass.dynamicScrollBoxes)
    WipeTable(pass.childSurfaceTargets)
    WipeTable(pass.rootChromeTargets)
    spare = pass
end

-- Private to the GenericWindows files that load next (TOC order); the last
-- of them, GenericWindowsCatalog.lua, takes it off NS again.
-- GenericWindowsNodes.lua adds the node skinners and the specs they share.
NS.GenericWindowsShared = {
    ModeValue = ModeValue,
    ReleaseWorkingSets = ReleaseWorkingSets,
    NewMetrics = NewMetrics,
    AcquireDescendant = AcquireDescendant,
    ReturnDescendant = ReturnDescendant,
    DeferPage = DeferPage,
    RememberPages = RememberPages,
    DEFAULT_OWNER = DEFAULT_OWNER,
    frameStates = frameStates,
    ScrollRowMode = ScrollRowMode,
    graphicsRowModes = graphicsRowModes,
    OwnerState = OwnerState,
    OwnerKey = OwnerKey,
    CanSkin = CanSkin,
    ObjectName = ObjectName,
    CountControl = CountControl,
    Attach = Attach,
    Fade = Fade,
    FadeFields = FadeFields,
    HasTranslucentFrameChrome = HasTranslucentFrameChrome,
    HasDialogBorderChrome = HasDialogBorderChrome,
    HasChrome = HasChrome,
    FadeDialogBorderChrome = FadeDialogBorderChrome,
    FadeChrome = FadeChrome,
    ConcealPanelArt = ConcealPanelArt,
    ConcealPortraitChrome = ConcealPortraitChrome,
    FadeAtlasRegions = FadeAtlasRegions,
    EnsureThemeListener = EnsureThemeListener,
    PaintParchmentLabels = PaintParchmentLabels,
    GlyphColor = GlyphColor,
    WatchGlyph = WatchGlyph,
    DeactivateOwner = DeactivateOwner,
}

return GenericWindows
