local _, NS = ...

local Safety = NS.Safety
local Field = Safety.Field
local Call = Safety.Call
local Public = Safety.Public
local HasMethod = Safety.HasMethod

-- Owner state, deferral and the shared PaperDoll primitives live in
-- PaperDollChrome.lua, which loads right before this file.
local Chrome = NS.PaperDollChrome
local SkinTabViews = NS.SkinCharacterTabViews

---------------------------------------------------------------------------------------------
-- CharacterPanel
--
-- Clean-room Character/PaperDoll coverage verified against
-- Gethe/wow-ui-source upstream/live at
-- 027d26c3406d3de2cbd2b1f67d468fe033a1bcd4:
--
--   Blizzard_UIPanels_Game/Mainline/CharacterFrame.xml
--   Blizzard_UIPanels_Game/Mainline/PaperDollFrame.xml
--   Blizzard_UIPanels_Game/Mainline/PaperDollFrame.lua
-- Forever uses upstream/forever c6e89983 Camelot/CharacterFrame.xml: its native
-- LeftPaneHost, RightPaneHost and ModeTabs remain responsible for content,
-- sizing, selection and click behavior.
--
-- Blizzard keeps ownership of the model scene, equipment slots, scripts,
-- item/state data and pooled stat lifecycle. Wide equipment geometry is owned
-- reversibly by GearAnnotations, after the exact native UpdateSize completion.
---------------------------------------------------------------------------------------------
local DEFAULT_OWNER = "blizzardWindows"
local MAX_STAT_ROWS = 64

local modelArtNames = {
    "CharacterModelFrameBackgroundTopLeft",
    "CharacterModelFrameBackgroundTopRight",
    "CharacterModelFrameBackgroundBotLeft",
    "CharacterModelFrameBackgroundBotRight",
    "CharacterModelFrameBackgroundOverlay",
    "PaperDollInnerBorderTopLeft",
    "PaperDollInnerBorderTopRight",
    "PaperDollInnerBorderBottomLeft",
    "PaperDollInnerBorderBottomRight",
    "PaperDollInnerBorderLeft",
    "PaperDollInnerBorderRight",
    "PaperDollInnerBorderTop",
    "PaperDollInnerBorderBottom",
    "PaperDollInnerBorderBottom2",
}
-- The first four entries of modelArtNames: Forever tints them instead of fading.
local MODEL_BACKGROUND_COUNT = 4

-- Runtime state lives in weak-keyed side tables, never in fields on
-- Blizzard's frames: the Forever tab rail per CharacterFrame, the label and
-- rule the skin adds to each native mode tab, and the model backdrop
-- colours it replaced.
local foreverNavs = setmetatable({}, { __mode = "k" })
local tabParts = setmetatable({}, { __mode = "k" })
local modelColors = setmetatable({}, { __mode = "k" })

local slotNames = {
    "CharacterHeadSlot",
    "CharacterNeckSlot",
    "CharacterShoulderSlot",
    "CharacterBackSlot",
    "CharacterChestSlot",
    "CharacterShirtSlot",
    "CharacterTabardSlot",
    "CharacterWristSlot",
    "CharacterHandsSlot",
    "CharacterWaistSlot",
    "CharacterLegsSlot",
    "CharacterFeetSlot",
    "CharacterFinger0Slot",
    "CharacterFinger1Slot",
    "CharacterTrinket0Slot",
    "CharacterTrinket1Slot",
    "CharacterMainHandSlot",
    "CharacterSecondaryHandSlot",
    -- Forever only (Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml:863, :868);
    -- Retail has neither global, so they are skipped there.
    "CharacterRangedSlot",
    "CharacterAmmoSlot",
}

local statCategoryFields = { "ItemLevelCategory", "AttributesCategory", "EnhancementsCategory" }

local FOREVER_TAB_FALLBACKS = {
    "Character", "Reputation", "Skills", "PvP", "Currency", "Statistics",
}

local PANE_SPEC = Chrome.Spec("panel", 4, 0)
local NAVIGATION_TAB_SPEC = Chrome.Spec("navigation", 5, 1, false, "navigationActive")
local FOREVER_TAB_SPEC = {
    role = "navigation", activeRole = "navigationActive",
    fillVisible = false, border = 0, radius = 2, inset = 0,
    allowImplicitProtected = true,
}
local STAT_ROW_SPEC = Chrome.Spec("card", 2, 1, true)
local STATS_CARD_SPEC = Chrome.Spec("card", 5, 0)
local STATS_PANEL_SPEC = Chrome.Spec("panel", 5, 0)
local STAT_HEADER_SPEC = Chrome.Spec("card", 3, 1, false)
local MODEL_SPEC = Chrome.Spec("card", 6, 0)
local SIDEBAR_TAB_SPEC = Chrome.Spec("navigation", 5, 1, true)
-- ControlSkin copies these; one per native selection state.
local sidebarControlSpecs = {}
for _, active in ipairs({ true, false }) do
    sidebarControlSpecs[active] = NS.ControlSkin.MarkFixedButtonSpec({
        role = "navigation",
        activeRole = "navigationActive",
        active = active,
        useControlShape = true,
        pillHeight = 32,
        radius = 5,
        inset = 1,
        regions = { "TabBg", "Hider", "Highlight" },
        allowImplicitProtected = true,
    }, true)
end

local Fade, Attach, Track = Chrome.Fade, Chrome.Attach, Chrome.Track

-- nil when the region cannot answer (missing, forbidden or secret).
local function IsShown(region)
    local shown = Call(region, "IsShown")
    if shown == nil or not Public(shown) then return nil end
    return shown == true
end

local function ForeverLook()
    return NS.Client.isForever and NS.DB and NS.DB.theme
        and NS.DB.theme.look == "foreverGlass"
end

-- Forever Glass lays the mode tabs out as a row above the content, except under
-- the Gamepad UI: its LB/RB prompts sit above the first and below the last tab
-- of the native vertical rail (CharacterFrameTabIndicators isVertical, Camelot/
-- CharacterFrame.xml:606-610; Tab/TabIndicators.lua:66-72), so there the rail stays.
local function ForeverTabRow()
    return ForeverLook() and not NS.Client.IsGamepadUI()
end

-- Forever mode tabs ------------------------------------------------------------------------

local function CaptureGeometry(frame)
    if not HasMethod(frame, "GetNumPoints") or not HasMethod(frame, "GetWidth")
        or not HasMethod(frame, "GetHeight") or not HasMethod(frame, "ClearAllPoints")
        or not HasMethod(frame, "SetPoint") or not HasMethod(frame, "SetSize") then
        return nil
    end
    local count = Safety.Read(frame, "GetNumPoints")
    local width, height = Safety.Read(frame, "GetWidth"), Safety.Read(frame, "GetHeight")
    if type(count) ~= "number" or count > 4 or type(width) ~= "number" or type(height) ~= "number" then return nil end
    local snapshot = { width = width, height = height, points = {} }
    snapshot.strata = Safety.Read(frame, "GetFrameStrata")
    if HasMethod(frame, "GetFrameLevel") then snapshot.level = Safety.Read(frame, "GetFrameLevel") end
    for index = 1, count do
        local point, relativeTo, relativePoint, x, y = frame:GetPoint(index)
        if not Public(point) or not Public(relativeTo) or not Public(relativePoint) or not Public(x) or not Public(y) then return nil end
        snapshot.points[index] = { point, relativeTo, relativePoint, x, y }
    end
    return snapshot
end

local function CanMoveForever(frame)
    return frame ~= nil and NS.Safety.CanCreateRegions(frame, true)
        and not NS.Safety.GetProtection(frame)
end

local function RestoreGeometry(frame, snapshot)
    if not frame or not snapshot or not Safety.CanDecorate(frame, not NS.IsCombatLocked()) then return end
    frame:ClearAllPoints()
    for index = 1, #snapshot.points do
        frame:SetPoint(unpack(snapshot.points[index]))
    end
    frame:SetSize(snapshot.width, snapshot.height)
    if snapshot.strata and HasMethod(frame, "SetFrameStrata") then
        frame:SetFrameStrata(snapshot.strata)
    end
    if snapshot.level and HasMethod(frame, "SetFrameLevel") then
        frame:SetFrameLevel(snapshot.level)
    end
end

local function RestoreTitle(state, root)
    local title = Field(root, "TitleText")
    if Safety.CanDecorate(title, not NS.IsCombatLocked()) then NS.Cosmetics.Restore(title, state.owner) end
end

local function SafeNav(nav)
    if not CanMoveForever(nav.container) then return false end
    for _, tab in ipairs(nav.tabs) do if not CanMoveForever(tab) then return false end end
    return true
end
local function RestoreForeverTabs(state, root)
    local nav = root and foreverNavs[root]
    if not nav or not nav.active or not SafeNav(nav) then return end
    nav.active, nav.restoring = false, true
    for index, tab in ipairs(nav.tabs) do
        RestoreGeometry(tab, nav.tabGeometry[index])
        local parts = tabParts[tab]
        if parts then
            parts.label:Hide()
            parts.rule:Hide()
        end
        local icon = Field(tab, "Icon")
        if icon then NS.Cosmetics.Restore(icon, state.owner) end
    end
    RestoreGeometry(nav.container, nav.containerGeometry)
    if not NS.IsCombatLocked() and HasMethod(root, "UpdateTabLayout") then root:UpdateTabLayout() end
    if nav.header then nav.header:Hide() end
    if nav.headerRule then nav.headerRule:Hide() end
    RestoreTitle(state, root)
    nav.restoring = false
end

-- Captures the native tab geometry once; nil when a tab cannot be moved.
local function EnsureForeverNav(root, container, tabs)
    local nav = foreverNavs[root]
    if nav then return nav end
    local original = CaptureGeometry(container)
    if not original or not CanMoveForever(container) then return nil end
    nav = { container = container, containerGeometry = original, tabs = {}, tabGeometry = {} }
    for index = 1, #tabs do
        local tab = tabs[index]
        local geometry = CaptureGeometry(tab)
        if not geometry or not CanMoveForever(tab) then return nil end
        nav.tabs[index], nav.tabGeometry[index] = tab, geometry
    end
    foreverNavs[root] = nav
    return nav
end

local function PlaceForeverTab(state, root, container, tab, index, visualIndex, tabWidth)
    tab:ClearAllPoints()
    tab:SetPoint("TOPLEFT", container, "TOPLEFT", (visualIndex - 1) * tabWidth, 0)
    tab:SetSize(tabWidth, 30)
    local icon = Field(tab, "Icon")
    if icon then Fade(state, icon) end
    local parts = tabParts[tab]
    if not parts then
        parts = { label = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"),
            rule = tab:CreateTexture(nil, "OVERLAY") }
        parts.label:SetPoint("CENTER", tab, "CENTER", 0, 1)
        parts.rule:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 10, 1)
        parts.rule:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -10, 1)
        parts.rule:SetHeight(2)
        tabParts[tab] = parts
    end
    local labelText = Field(tab, "tooltipText")
    if not Public(labelText) then labelText = nil end
    parts.label:SetText(type(labelText) == "string" and labelText ~= "" and labelText
        or FOREVER_TAB_FALLBACKS[index] or tostring(index))
    parts.label:SetWidth(tabWidth - 4)
    parts.label:Show()
    local selectedTab = Field(root, "selectedTab")
    local selected = Public(selectedTab) and selectedTab == index
    parts.token = selected and "accent" or "text"
    parts.label:SetTextColor(NS.Theme.GetColor(parts.token))
    parts.rule:SetColorTexture(NS.Theme.GetColor("accent"))
    parts.rule:SetShown(selected)
end

local function PositionForeverTabs(state, root)
    if not ForeverTabRow() or not CanMoveForever(root) then
        RestoreForeverTabs(state, root)
        return false
    end
    local container = Field(root, "ModeTabs")
    local tabs = Field(container, "Tabs")
    local width = Safety.Read(root, "GetWidth")
    local level = Safety.Read(root, "GetFrameLevel")
    if type(tabs) ~= "table" or #tabs < 3 or #tabs > 8
        or type(width) ~= "number" or width < 550
        or not HasMethod(container, "SetFrameStrata")
        or not HasMethod(container, "SetFrameLevel")
        or type(level) ~= "number" then
        RestoreForeverTabs(state, root)
        return false
    end
    local nav = EnsureForeverNav(root, container, tabs)
    if not nav or nav.restoring or not SafeNav(nav) then return false end
    if not nav.header then
        nav.header = container:CreateTexture(nil, "ARTWORK", nil, -7)
        nav.headerRule = container:CreateTexture(nil, "ARTWORK", nil, -6)
        nav.headerRule:SetHeight(1)
    end
    nav.header:SetColorTexture(NS.Theme.GetColor("microBarFill"))
    nav.headerRule:SetColorTexture(NS.Theme.GetColor("microBarBorder"))

    local visibleCount = 0
    for _, tab in ipairs(nav.tabs) do
        if IsShown(tab) ~= false then visibleCount = visibleCount + 1 end
    end
    if visibleCount == 0 then
        nav.header:Hide()
        nav.headerRule:Hide()
        return false
    end
    nav.header:Show()
    nav.headerRule:Show()
    nav.active = true
    -- The native pane toggle occupies the last 34 px of the left pane.
    local leftWidth = Safety.Read(Field(root, "LeftPaneHost"), "GetWidth")
    if type(leftWidth) ~= "number" or leftWidth < 100 then leftWidth = 398 end
    local usable = math.min(384, leftWidth - 48, width - 24)
    local tabWidth = math.min(64, math.floor(usable / visibleCount))
    -- The native reputation/currency lists use HIGH strata. Keep their native
    -- tabs above those panes when presenting the tabs inside the window.
    container:SetFrameStrata("HIGH")
    container:SetFrameLevel(math.max(520, level + 50))
    container:ClearAllPoints()
    container:SetPoint("TOPLEFT", root, "TOPLEFT", 8, -26)
    container:SetSize(tabWidth * visibleCount, 30)
    nav.header:ClearAllPoints()
    nav.header:SetPoint("TOPLEFT", container, "TOPLEFT", -4, 2)
    nav.header:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 4, -2)
    nav.headerRule:ClearAllPoints()
    nav.headerRule:SetPoint("BOTTOMLEFT", nav.header, "BOTTOMLEFT", 0, 0)
    nav.headerRule:SetPoint("BOTTOMRIGHT", nav.header, "BOTTOMRIGHT", 0, 0)
    local visualIndex = 0
    for index, tab in ipairs(nav.tabs) do
        if IsShown(tab) ~= false then
            visualIndex = visualIndex + 1
            PlaceForeverTab(state, root, container, tab, index, visualIndex, tabWidth)
        end
    end
    RestoreTitle(state, root)
    return true
end

local function SkinForeverPanes(state, root)
    if not NS.Client.isForever then return end
    local left = Field(root, "LeftPaneHost")
    local right = Field(root, "RightPaneHost")
    if Attach(state, left, PANE_SPEC, true) then
        NS.AdapterKit.FadeAtlas(state, left, "UI-Character-Info-General-BG")
    end
    if Attach(state, right, PANE_SPEC, true) then
        NS.AdapterKit.FadeAtlas(state, right, "UI-Character-Info-Stat-BG")
        Chrome.Conceal(state, Field(right, "StoneBg"))
        local divider = Safety.Read(right, "GetChildren")
        NS.AdapterKit.FadeAtlas(state, divider, "common-framedivider")
    end
    local strip = Field(_G.PaperDollFrame, "TopBackgroundStripHost")
    Chrome.Conceal(state, Field(strip, "TopBackgroundStrip"))
    Chrome.Conceal(state, Field(strip, "TopBackgroundStripBottomEdge"))
end

local function SkinWindowArt(state, root)
    -- PortraitFrameBaseTemplate (both Retail and Forever) gives the native
    -- metal frame and portrait dedicated art hosts; conceal both the texture
    -- pieces (FadeDecoration) and hosts so native refreshes cannot bleed back.
    Chrome.FadeNineSlice(state, root)
    Chrome.FadePortraits(state, root, _G.CharacterFramePortrait)
    Chrome.Conceal(state, Field(root, "Bg"))
    Chrome.Conceal(state, Field(root, "TopTileStreaks"))
    Chrome.Conceal(state, Field(root, "Background"))
    Chrome.SkinInset(state, Field(root, "Inset"))
    Chrome.SkinInset(state, Field(root, "InsetRight") or _G.CharacterFrameInsetRight)
    SkinForeverPanes(state, root)
end

local function SkinModeTabs(state, root)
    if not state.active then return end
    if not NS.Client.isForever then
        Chrome.PanelTabs(state, root, CharacterFrameTab1, CharacterFrameTab2, CharacterFrameTab3)
        return
    end
    local container = Field(root, "ModeTabs")
    local tabs = Field(container, "Tabs")
    if type(tabs) ~= "table" then return end
    local tabRow = PositionForeverTabs(state, root)
    local selectedTab = Field(root, "selectedTab")
    if not Public(selectedTab) then selectedTab = nil end
    for index = 1, #tabs do
        local tab = tabs[index]
        if tab then
            local attached, surface
            if tabRow then
                attached = Safety.CanCreateRegions(tab, not NS.IsCombatLocked())
                    and NS.Surface.Ensure(tab, FOREVER_TAB_SPEC) ~= nil
                if attached then Track(state, tab) end
            else
                attached, surface = Attach(state, tab, NAVIGATION_TAB_SPEC, true)
                if attached then NS.AdapterKit.FitSideTab(tab, surface) end
            end
            if attached then
                Fade(state, Field(tab, "Background"))
                Fade(state, Field(tab, "SelectedTexture"))
                if not tabRow then Fade(state, Field(tab, "HighlightTexture")) end
                NS.Surface.SetActive(tab, selectedTab == index)
            end
        end
    end
end

-- Stats, model, slots and sidebar ------------------------------------------------------

local function SkinStatRow(state, row)
    if not row then return false end
    Fade(state, Field(row, "Background"))
    if row.Label and row.Value and NS.CharacterStats.StylesRows(_G.CharacterStatsPane) then
        -- The stat-card pass supplies the final spec once for these exact rows.
        Track(state, row)
        return true
    end
    return Attach(state, row, STAT_ROW_SPEC, true)
end

local function SkinStatHeader(state, frame, modern)
    Fade(state, Field(frame, "Background"))
    -- The dedicated pass owns the final section spec; do not paint a boxed
    -- header only to replace it again in the same update.
    if modern then
        Track(state, frame)
    else
        Attach(state, frame, STAT_HEADER_SPEC, true)
    end
end

local function FormatItemLevel(state, frame)
    local value = Field(frame, "Value")
    if not HasMethod(value, "SetText") or not Safety.CanDecorate(value, not NS.IsCombatLocked()) then return end
    -- upstream/live 09b9db79 Mainline/PaperDollFrame.lua and upstream/forever
    -- Camelot/PaperDollFrame.lua use the first two native results for available
    -- and equipped level. Keep their precision; native stat updates also cover
    -- bag/equipment changes, so no inventory scan or extra event loop is needed.
    local available, equipped = NS.AdapterKit.ReadValues(GetAverageItemLevel)
    if type(equipped) ~= "number" or equipped ~= equipped or equipped < 0 then return end
    local text = string.format("%.2f", equipped)
    if type(available) == "number" and available > equipped then
        local maximum = string.format("%.2f", available)
        if maximum ~= text then text = text .. " / " .. maximum end
    end
    -- Blizzard's text from this update, unless the skin's own text is still
    -- shown (a skin pass without a native update in between).
    local shown = Safety.Read(value, "GetText")
    if shown ~= state.itemLevelText or frame ~= state.itemLevelFrame then
        state.itemLevelNative = shown
    end
    value:SetText(text)
    state.itemLevelFrame, state.itemLevelText = frame, text
end

local function SkinStats(state)
    if state.active and NS.GearGeometry.DeferStats(SkinStats, state) then return true end
    local pane = CharacterStatsPane
    if not state.active or not Safety.CanDecorate(pane, not NS.IsCombatLocked()) then return false end
    -- The pane keeps its keys when another addon moves the art to its own window.
    local Inside = NS.AdapterKit.IsDescendantOf
    local crest, itemLevel = Field(pane, "ClassBackground"), Field(pane, "ItemLevelFrame")
    if Inside(crest, pane) then Fade(state, crest) end
    Attach(state, pane, NS.GearAnnotations.IsWide() and STATS_CARD_SPEC or STATS_PANEL_SPEC, true)
    local pool = Field(pane, "statsFramePool")
    local enumerable = HasMethod(pool, "EnumerateActive")
    local modern = enumerable and NS.CharacterStats.StylesRows(pane)
    for index = 1, #statCategoryFields do
        local category = Field(pane, statCategoryFields[index])
        if category then SkinStatHeader(state, category, modern) end
    end
    if itemLevel then
        SkinStatHeader(state, itemLevel, modern)
        if Inside(itemLevel, pane) then FormatItemLevel(state, itemLevel) end
    end

    if enumerable then
        -- ObjectPoolMixin:EnumerateActive() returns object -> true. Only the
        -- object key is touched; Blizzard owns every value. Retail has far
        -- fewer than 64 active rows; the bound keeps a foreign pool finite.
        local iterator, invariant, control = pool:EnumerateActive()
        for _ = 1, MAX_STAT_ROWS do
            local row = iterator(invariant, control)
            if row == nil then break end
            control = row
            SkinStatRow(state, row)
        end
    end
    NS.CharacterStats.Apply(pane, state.owner)
    return true
end

local function RestoreModelColors(model)
    local colors = modelColors[model]
    if not colors then return end
    for region, color in pairs(colors) do
        local r, g, b, a = Safety.ReadColor(region, "GetVertexColor")
        if Safety.CanDecorate(region, true) then
            if Safety.SameColor(r, g, b, a, 0.36, 0.44, 0.54, color[4]) then
                region:SetVertexColor(unpack(color))
            end
            colors[region] = nil
        end
    end
    if not next(colors) then modelColors[model] = nil end
end

local function RestoreCurrentModelColors()
    if not ForeverLook() then RestoreModelColors(CharacterModelScene) end
end

local function SkinModelArt(state)
    if not state.active then return false end
    local model = CharacterModelScene
    local foreverLook = ForeverLook()
    if foreverLook then
        local saved = modelColors[model]
        if not saved then
            saved = {}
            modelColors[model] = saved
        end
        for index = 1, MODEL_BACKGROUND_COUNT do
            local region = _G[modelArtNames[index]]
            if region and NS.Safety.CanDecorate(region, not NS.IsCombatLocked())
                and HasMethod(region, "GetVertexColor") and HasMethod(region, "SetVertexColor") then
                NS.Cosmetics.Restore(region, state.owner)
                local r, g, b, a = Safety.ReadColor(region, "GetVertexColor")
                local previous = saved[region]
                if r and (not previous or not Safety.SameColor(r, g, b, a, 0.36, 0.44, 0.54, previous[4])) then
                    previous = previous or {}
                    previous[1], previous[2], previous[3], previous[4] = r, g, b, a
                    saved[region] = previous
                end
                if r and previous then region:SetVertexColor(0.36, 0.44, 0.54, previous[4]) end
            end
        end
    elseif not NS.IsCombatLocked() then
        RestoreModelColors(model)
    elseif modelColors[model] then
        NS.CombatGate.RunOrDefer("character-model-colors", RestoreCurrentModelColors)
    end
    for index = foreverLook and MODEL_BACKGROUND_COUNT + 1 or 1, #modelArtNames do
        Fade(state, _G[modelArtNames[index]])
    end
    if NS.Client.isForever then Fade(state, Field(model, "BackgroundOverlay")) end
end

local function SkinModel(state)
    if not state.active or NS.GearGeometry.Owns(CharacterFrame) then return false end
    SkinModelArt(state)
    return Attach(state, CharacterModelScene, MODEL_SPEC)
end

local function FadeForeverSidebarArt(state, tab)
    if not NS.Client.isForever then return end
    NS.AdapterKit.FadeAtlas(state, tab, "UI-Character-Info-StatTab")
    Fade(state, Safety.Read(tab, "GetCheckedTexture"))
end

local function SkinSidebarTab(state, tab)
    if NS.Safety.CanControl(tab, not NS.IsCombatLocked())
        and NS.ControlSkin.ApplyButton(tab, state.owner, sidebarControlSpecs[Chrome.SidebarActive(tab)]) then
        FadeForeverSidebarArt(state, tab)
        Track(state, tab)
        return true
    end
    Fade(state, Field(tab, "TabBg"))
    Fade(state, Field(tab, "Hider"))
    Fade(state, Field(tab, "Highlight"))
    FadeForeverSidebarArt(state, tab)
    return Attach(state, tab, SIDEBAR_TAB_SPEC, true)
end

local function CharacterRoot() return _G.CharacterFrame end
local function SidebarCount() local sidebars = _G.PAPERDOLL_SIDEBARS return sidebars and #sidebars or 3 end
local function SidebarTab(index) return _G["PaperDollSidebarTab" .. index] end
local function SidebarKey() return Chrome.SidebarKey(SidebarCount(), SidebarTab) end

local function SkinSidebar(state)
    if not state.active then return false end
    local container = _G.PaperDollSidebarTabs
    Fade(state, Field(container, "DecorLeft"))
    Fade(state, Field(container, "DecorRight"))
    SkinTabViews.SkinSidebarPanes(state, CharacterRoot())
    local applied = false
    for index = 1, SidebarCount() do
        local tab = SidebarTab(index)
        if tab then applied = SkinSidebarTab(state, tab) or applied end
    end
    return applied
end

local function StatsPane() return _G.CharacterStatsPane end
local function CharacterView() return NS.CharacterDetails.views[CharacterRoot()] end
local function SkinTabsAndViews(state)
    local root = CharacterRoot()
    SkinWindowArt(state, root)
    SkinModeTabs(state, root)
    SkinTabViews.Apply(state, root)
end
local function RepositionForeverTabs(state) SkinModeTabs(state, CharacterRoot()) end
local function RefreshForeverLook(state)
    local root = CharacterRoot()
    SkinModeTabs(state, root)
    SkinTabViews.Apply(state, root, true)
    SkinModel(state)
end

-- UpdateSize finishes the native PaperDoll resize. ShowSubFrame assigns
-- activeSubframe AFTER showing the PaperDoll child, so reflow the existing
-- snapshots here; do not perform another inventory/tooltip scan.
local function RelayoutPaperDoll(state)
    local view = CharacterView()
    NS.GearAnnotations.ApplyLayout(view)
    if view and view.wide then
        for _, row in ipairs(view.rows) do
            NS.GearAnnotations.Update(view, row, row.slotName)
        end
        NS.GearAnnotations.UpdateSummary(view)
    end
    NS.EQoLCharacter.Refresh()
    SkinStats(state)
end

local CharacterPanel
local panel
local InstallHooks

local function ApplyNow(state)
    panel:ForgetPasses()
    local root = CharacterRoot()
    if not root or not state.active then return false, "missing" end
    if Safety.IsForbidden(root) then return false, "forbidden" end
    NS.SuiteOwnership.Owns("characterDossier")
    InstallHooks()
    if NS.AdapterKit.DeferHidden(root, state, ApplyNow, state) then
        -- The native root exists at login. Its shell and header have no
        -- dependency on the model, equipment, or currently selected tab.
        if not NS.IsCombatLocked() and Safety.CanCreateRegions(root) then
            if NS.AdapterKit.WindowShellFits(root) == true then Chrome.Window(state, root, true) end
        end
        return true, "hidden"
    end
    if NS.IsCombatLocked() then panel:RunOrDefer(state, "apply", ApplyNow) end
    if not Safety.CanCreateRegions(root, not NS.IsCombatLocked()) then return false, "protected" end

    if state.preparedWindow == root and NS.AdapterKit.WindowShellFits(root) ~= true then
        if not NS.IsCombatLocked() then NS.AdapterKit.WaitForWindowSize(root, state, ApplyNow, state) end
        return false, "geometry"
    end
    Chrome.Window(state, root)
    SkinWindowArt(state, root)
    Chrome.Action(state, Field(root, "RightPaneToggleButton"))

    SkinModeTabs(state, root)
    SkinTabViews.Apply(state, root, true)
    NS.CharacterDetails.Apply(root, "character", state.owner)

    SkinModel(state)
    SkinStats(state)
    panel:SkinAllSlots(state)
    SkinSidebar(state)
    if not NS.IsCombatLocked() then NS.EQoLCharacter.Apply(state.owner) end
    InstallHooks()
    return true, "applied"
end

-- Blizzard_UIPanels_Game is not load-on-demand (12.1.0, 12.1.5, Forever), so
-- CharacterFrame exists before this skin loads: no wait for its addon.
panel = Chrome.New({
    prefix = "character-panel",
    safeCombatApply = true,
    addon = "Blizzard_UIPanels_Game",
    rootName = "CharacterFrame",
    slotNames = slotNames,
    applyNow = ApplyNow,
    applyOrWait = ApplyNow,
})
panel.skinAllSlots = function(state) return panel:SkinAllSlots(state) end

CharacterPanel = {
    owners = panel.owners,
    tabParts = tabParts,
    exactSlots = panel.exactSlots,
    hooks = {},
}
NS.CharacterPanel = CharacterPanel

-- Native hooks must repaint safe targets immediately; only protected layout
-- waits for combat end. A hidden panel has no work to catch up until it shows.
-- keyOf(target): the pass key; a repeat with that key in the same frame is skipped.
local function RefreshShownOwners(suffix, callback, target, keyOf)
    if Safety.Read(target, "IsVisible") == false or Safety.Read(target, "IsShown") == false then return end
    if NS.IsCombatLocked() and not Safety.CanDecorate(target, false) then
        panel:ForActiveOwners(suffix, callback)
        return
    end
    if keyOf and panel:RepeatedPass(suffix, keyOf(target)) then return end
    for _, state in pairs(panel.owners) do
        if state.active then Safety.Dispatch(callback, state) end
    end
end

local function OnUpdateSize()
    if Safety.Read(CharacterRoot(), "IsVisible") == false then return end
    if NS.IsCombatLocked() then
        Safety.Dispatch(NS.GearAnnotations.FollowNativeSize, CharacterView())
        RefreshShownOwners("stats", SkinStats, StatsPane())
    end
    panel:ForActiveOwners("layout", RelayoutPaperDoll)
end
local function OnStatsUpdated()
    if NS.IsCombatLocked() then Safety.Dispatch(NS.CharacterStats.SyncDetails, StatsPane()) end
    RefreshShownOwners("stats", SkinStats, StatsPane())
end
local function OnSlotUpdated(slot) panel:RefreshSlot(slot) end
local function OnSidebarUpdated() RefreshShownOwners("sidebar", SkinSidebar, CharacterRoot(), SidebarKey) end
local function OnModeTabSelected() RefreshShownOwners("mode-tabs", SkinTabsAndViews, CharacterRoot(), Chrome.ModeTabKey) end
local function OnSubFrame() RefreshShownOwners("subframe", SkinTabsAndViews, CharacterRoot()) end
local function OnTabLayout() RefreshShownOwners("mode-tabs-layout", RepositionForeverTabs, CharacterRoot()) end

local function OnPaperDollBackground(model)
    if model == _G.CharacterModelScene and not NS.GearGeometry.Owns(CharacterFrame) then
        for _, state in pairs(panel.owners) do
            if state.active then Safety.Dispatch(SkinModelArt, state) end
        end
    end
end

local function HookOnce(key, target, method, callback)
    local hooks = CharacterPanel.hooks
    if hooks[key] then return end
    if target == nil then
        if type(_G[method]) ~= "function" then return end
        hooksecurefunc(method, callback)
    else
        if not HasMethod(target, method) then return end
        hooksecurefunc(target, method, callback)
    end
    hooks[key] = true
end

InstallHooks = function()
    local root = CharacterRoot()
    if root and CharacterPanel.layoutRoot ~= root and HasMethod(root, "UpdateSize") then
        hooksecurefunc(root, "UpdateSize", OnUpdateSize)
        CharacterPanel.layoutRoot = root
    end
    HookOnce("stats", nil, "PaperDollFrame_UpdateStats", OnStatsUpdated)
    HookOnce("slots", nil, "PaperDollItemSlotButton_Update", OnSlotUpdated)
    HookOnce("sidebar", nil, "PaperDollFrame_UpdateSidebarTabs", OnSidebarUpdated)
    -- SetPaperDollBackground rewrites the native race background and its
    -- overlay alpha every time the paper doll opens. Re-assert only our
    -- cosmetic suppression after that native update; the model and textures
    -- remain Blizzard-owned.
    HookOnce("modelBackground", nil, "SetPaperDollBackground", OnPaperDollBackground)
    if root then HookOnce("subframe", root, "ShowSubFrame", OnSubFrame) end
    if NS.Client.isForever and root then
        HookOnce("modeTabs", root, "SetSelectedModeTabByFrame", OnModeTabSelected)
        HookOnce("tabLayout", root, "UpdateTabLayout", OnTabLayout)
    elseif root then
        HookOnce("modeTabs", root, "RefreshDisplay", OnModeTabSelected)
    end
end

function CharacterPanel.Apply(owner)
    return panel:Activate(owner or DEFAULT_OWNER)
end

function CharacterPanel.Disable(owner)
    owner = owner or DEFAULT_OWNER
    local state = panel.owners[owner]
    if not state then return true end
    if NS.IsCombatLocked() then return false, "combat" end

    state.active = false
    state.nativeLists = nil
    SkinTabViews.Disable(state)
    RestoreModelColors(_G.CharacterModelScene)
    RestoreForeverTabs(state, CharacterRoot())
    NS.EQoLCharacter.Disable(owner)
    NS.CharacterStats.Disable(StatsPane(), owner)
    NS.CharacterDetails.Disable(CharacterRoot(), owner)
    -- Gives back Blizzard's own item-level text from its last update rather
    -- than running PaperDoll code (which writes the stat frame's tooltip
    -- fields) from the skin.
    local itemLevel, native = state.itemLevelFrame, state.itemLevelNative
    local value = itemLevel and Field(itemLevel, "Value")
    if type(native) == "string" and Safety.Read(value, "GetText") == state.itemLevelText then
        value:SetText(native)
    end
    state.itemLevelFrame, state.itemLevelText, state.itemLevelNative = nil, nil, nil
    panel:Release(state)
    -- The parent blizzardWindows adapter restores the shared IconSkin,
    -- ControlSkin and Cosmetics owner exactly once through GenericWindows.
    return true
end
local function RefreshForeverLooks() panel:ForActiveOwners("mode-tabs-theme", RefreshForeverLook) end
local previousLook
local function RefreshTabColors()
    for _, parts in pairs(tabParts) do
        parts.label:SetTextColor(NS.Theme.GetColor(parts.token))
        parts.rule:SetColorTexture(NS.Theme.GetColor("accent"))
    end
end
NS.Registry.AddListener(CharacterPanel, function(_, domain, key)
    local look = NS.DB and NS.DB.theme and NS.DB.theme.look
    local changed = previousLook ~= look
    previousLook = look
    if not NS.Client.isForever then return end
    if domain == "profile" or changed or domain == "theme" and key == "look" then
        NS.Registry.QueueJob(RefreshForeverLooks)
    elseif domain == "color" and (key == "text" or key == "accent") then
        NS.Registry.QueueJob(RefreshTabColors)
    end
end)
return CharacterPanel
