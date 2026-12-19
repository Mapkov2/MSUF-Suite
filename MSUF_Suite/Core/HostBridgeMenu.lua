local _, Suite = ...

-- The Suite's half of Menu2's widget protocol: the per-widget fields MSUF's
-- menu reads and writes on its own controls, sections and navigation (undo
-- checkpoints, combat clicks, exact search preparation, section header
-- reserves, layout cursors, nav icons). This file is the only place in the
-- Suite that knows those field names. A Menu2 with host API v2
-- (M.HOST_API_VERSION >= 2, MSUF_Menu2_HostProtocol.lua) owns them behind its
-- own functions; an older Menu2 gets the Suite's previous field writes, kept
-- here unchanged. Both give the same fields, so a page behaves the same on
-- every host. Menu/Bridge.lua requests one adapter per Menu2 table.
local HostBridge = Suite.HostBridge
Suite.HostBridge = HostBridge

-- Installer chrome can open before the load-on-demand options. Resolve at
-- paint time: caching an absent Menu2 would miss the menu loaded later.
local function LoadedMenu() return _G.MSUF2 end

HostBridge.LoadedMenu = LoadedMenu
-- The styled wheel and thumb share the host's cached range. A layout can precede OnScrollRangeChanged.
function HostBridge.SyncScrollRange(clip, limit)
    if clip._msuf2RefreshScrollBar and clip._msuf2MaxScroll ~= limit then clip:_msuf2RefreshScrollBar() end
end

function HostBridge.RegisterOutlineOverview(menu, id, collect)
    if menu.RegisterOutlineOverviewProvider then menu.RegisterOutlineOverviewProvider(id, collect) end
end

function HostBridge.RegisterOutlineSettingResolver(menu, id, resolve)
    if not menu.RegisterOutlineSettingResolver then return false end
    menu.RegisterOutlineSettingResolver(id, resolve)
    return true
end

function HostBridge.AttachOutlineOverview(menu, control, focus, besideControl)
    if menu.AttachOutlineOverview then return menu.AttachOutlineOverview(control, focus, besideControl) end
end

function HostBridge.ConsiderOutlineControl(control, label, key, anchor, offsetX, focus)
    local menu = LoadedMenu()
    if menu and menu.ConsiderOutlineOverview then
        return menu.ConsiderOutlineOverview(control, { label = label, settingKey = key, outlineFocus = focus }, anchor, offsetX)
    end
end

function HostBridge.ConsiderOutlineColorShortcut(control, key, label, getTarget, focus)
    local menu = LoadedMenu()
    if menu and menu.ConsiderOutlineColorShortcut then
        return menu.ConsiderOutlineColorShortcut(control, key, label, getTarget, focus)
    end
    return HostBridge.ConsiderOutlineControl(control, label, key, control, -36, focus)
end

local MENU_API_VERSION = 2
local pairs, rawget, tonumber, type = pairs, rawget, tonumber, type

-- Every v2 entry point the adapter binds; a host that lacks one gets the
-- legacy adapter as a whole.
local NAMES = {
    "SkipHistoryCheckpoint", "AllowCombatClick", "SetSearchTargetPrepare", "GetSearchTargetPrepare",
    "SetCommandAction", "GetControlTitle", "GetControlLabel", "GetControlSearchMeta", "GetRawSetText",
    "ReleaseColorShortcut",
    "GetSectionEntry", "SetSectionEntry", "GetSectionWidth", "SetSectionWidth", "GetSectionCursor",
    "SetSectionCursor", "MarkContextColorHost", "SetFixedPreviewHeight", "SetBuilderInsets",
    "SetSectionEnsureVisible", "GetSectionEnsureVisible", "SetSectionRefreshState", "GetSectionRefreshState",
    "SetMissingSectionResolver", "GetMissingSectionResolver", "ReserveSectionActions", "RefreshSectionLayout",
    "SetSectionPopupGetter", "AddNavIcon",
}
HostBridge.MENU_NAMES = NAMES

------------------------------------------------------------------ legacy
-- The previous field writes, one function per protocol step.
local L = {}
function L.SkipHistoryCheckpoint(widget)
    widget._msuf2SkipHistoryCheckpoint = true
    return widget
end
function L.AllowCombatClick(widget)
    widget._msuf2AllowCombatClick = true
    return widget
end
function L.SetSearchTargetPrepare(widget, prepare)
    widget._msuf2PrepareExactSearchTarget = prepare
    return widget
end
function L.GetSearchTargetPrepare(widget) return widget._msuf2PrepareExactSearchTarget end
function L.SetCommandAction(widget, action)
    widget._msuf2CommandAction = action
    return widget
end
function L.GetControlTitle(widget) return widget._msuf2Title end
function L.GetControlLabel(widget) return rawget(widget, "_msuf2Label") end
local function HookToggleHover(toggle, onEnter, onLeave)
    toggle:HookScript("OnEnter", onEnter)
    toggle:HookScript("OnLeave", onLeave)
    local hit = rawget(toggle, "_msuf2LabelHit")
    if hit and hit ~= toggle then
        hit:HookScript("OnEnter", onEnter)
        hit:HookScript("OnLeave", onLeave)
    end
end
-- Responsive selectors can use the host's themed segment cue on their own buttons.
function L.MarkSegmentChoice(button)
    button._msuf2SegmentChoice = true
end
function L.GetControlSearchMeta(widget) return widget._msuf2SearchMeta end
function L.GetRawSetText(fontString) return fontString._msuf2RawSetText end
function L.ReleaseColorShortcut(shortcut) shortcut._msuf2BoundColorShortcut = nil end

-- Stage expensive writes during Menu2 interactions, preserving its transaction, keyboard and Cancel callbacks.
function L.TrackControlInteraction(widget, kind, started, finished)
    local color = kind == "color"
    local beginKey = color and "_msuf2BeginColorInteraction" or "_msuf2BeginSliderHistory"
    local finishKey = color and "_msuf2CommitColorInteraction" or "_msuf2CommitSliderHistory"
    local finish = widget[finishKey]
    if widget[beginKey] then hooksecurefunc(widget, beginKey, started) end
    widget[finishKey] = function(self)
        finished()
        if finish then finish(self) end
    end
    widget:HookScript("OnHide", finished)
    return function()
        return widget._msuf2SliderActive == true or widget._msuf2HistoryTransaction == true
            or widget._msuf2ColorHistoryTransaction == true
    end
end

function L.IsWindowLayoutAnimating(window) return not not window._msuf2WindowLayoutAnim end
function L.GetSectionEntry(frame) return frame._msuf2CollapsibleEntry end
function L.SetSectionEntry(frame, entry) frame._msuf2CollapsibleEntry = entry end
function L.GetSectionWidth(frame) return frame._msuf2Width end
function L.SetSectionWidth(frame, width) frame._msuf2Width = width end
function L.GetSectionCursor(frame) return frame._msuf2CursorY end
function L.SetSectionCursor(frame, y) frame._msuf2CursorY = y end
function L.MarkContextColorHost(frame) frame._msuf2ContextColorHost = true end
function L.SetFixedPreviewHeight(frame, height) frame._msuf2FixedPreviewActiveHeight = height end
-- A page with multiple editor selectors needs a larger compact reservation.
-- Keep the sticky host and its expander on the same size on old/v2 hosts.
function L.SetFixedPreviewCompactHeight(frame, height)
    frame._msuf2FixedPreviewActiveHeight = height
    frame._msuf2FixedPreviewHeight = height
    frame._msuf2FixedPreviewCompactHeight = height
    local record = frame._msuf2FixedPagePreviewRecord
    if record then
        record.fixedHeight = height
        -- Closing the expander clears ActiveHeight; the host's original
        -- resolver otherwise falls back to its smaller, clamped height.
        record.heightResolver = function() return tonumber(frame._msuf2FixedPreviewActiveHeight) or height end
    end
    frame:SetHeight(height)
end
function L.SetBuilderInsets(ctx, contentX, topInset)
    ctx._msuf2ContentX, ctx._msuf2TopInset = contentX, topInset
    return ctx
end

function L.SetSectionEnsureVisible(entry, ensure) entry._msuf2EnsureVisible = ensure end
function L.GetSectionEnsureVisible(entry) return entry._msuf2EnsureVisible end
function L.SetSectionRefreshState(entry, refresh) entry._msuf2RefreshState = refresh end
function L.GetSectionRefreshState(entry) return entry._msuf2RefreshState end
function L.SetMissingSectionResolver(entry, resolve) entry._msuf2ResolveMissingSection = resolve end
function L.GetMissingSectionResolver(entry) return entry._msuf2ResolveMissingSection end
-- MSUF's header layout keeps the reserve right of the feature switch; a
-- header without a summary row places it by the swatch reserve alone.
function L.ReserveSectionActions(entry, button, width)
    entry._msuf2SectionActions = button
    entry._msuf2ActionReserve = width
    if not entry._msuf2UXSummary then
        entry._msuf2ColorSwatchReserve = (entry._msuf2ColorSwatchReserve or 0) + width
    end
end
function L.RefreshSectionLayout(entry)
    if entry._msuf2RefreshLayout then entry._msuf2RefreshLayout() end
end
function L.SetSectionPopupGetter(button, getPopup) button._msuf2GetSectionPopup = getPopup end
-- MSUF's preview selection bar on a Suite editor page names every selection
-- and keeps X/Y off where its deps.IsMovable says no. An older bar lacks both;
-- it goes read-only while such an element is selected (box: its preview box).
function L.EditorSelectionBar(bar, box)
    if bar.MSUF2SetNamesAnySelection then return bar:MSUF2SetNamesAnySelection(true) end
    local deps, setEnabled = box and box._msuf2SelectionDeps, bar.MSUF2SetEnabled
    local movable = deps and deps.IsMovable
    if not (movable and setEnabled) then return end
    function bar:MSUF2SetEnabled(enabled)
        local handle = box._selectedHandle
        return setEnabled(self, enabled and not (handle and movable(box, handle) == false))
    end
end

-- The module switch's label stands left of its track (SwitchAt "LEFT", 8 px): its click area and hover cover the
-- label, the gap and the track, where the host's own bounds reach right of the track.
local function LeftLabelBounds(switch)
    local width, height = switch.text:GetWidth() + 8 + switch:GetWidth() + 8, switch:GetHeight() + 4
    for _, region in ipairs({ switch._msuf2LabelHit, switch._msuf2ToggleRowHover }) do
        region:ClearAllPoints()
        region:SetPoint("RIGHT", switch, "RIGHT", 4, 0)
        region:SetSize(width, height)
    end
end
-- A host switch at another size (the module switch, Options Menu/ModuleSwitch.lua): the host paints its knob and
-- the knob's travel from these fields.
function L.SizeSwitch(switch, width, height, knob, pad)
    switch:SetSize(width, height)
    switch._msuf2SwitchKnobSize, switch._msuf2SwitchKnobPad = knob, pad
    switch._msuf2UpdateToggleProxyBounds = LeftLabelBounds
    LeftLabelBounds(switch)
    switch:SetChecked(switch:GetChecked())
end

-- The HD atlas (version 2) has a cell per Suite page; older atlases keep
-- the page's own cell. A key MSUF already styles keeps its icon and color.
local function LegacyNavIcon(T, pageKey, spec)
    local grid, colors = T.navIconGrid, T.navIconColors
    if type(grid) ~= "table" or type(colors) ~= "table" then return false end
    local neutral = colors.gameplay or colors.profiles
    local accent = colors.home or neutral
    local icon = (tonumber(T.navIconAtlasVersion) or 0) >= 2 and spec.hdIcon or spec.icon
    local added = false
    if icon and grid[pageKey] == nil then
        grid[pageKey] = icon
        added = true
    end
    if colors[pageKey] == nil then
        colors[pageKey] = spec.accent and accent or neutral
        added = true
    end
    return added
end

-- A dropdown's title reads from the field's left edge and never wraps onto
-- it. A host without the 26 px field (Widgets.DROPDOWN_FIELD_H) keeps its
-- field 24 px below the title; 24 px instead of 22 still ends 48 px below it.
local LEGACY_DROPDOWN_FIELD_H, COMPAT_DROPDOWN_FIELD_H = 22, 24
local function DropdownFieldStyler(M)
    local widgets = M.Widgets
    local lift = not (type(widgets) == "table" and widgets.DROPDOWN_FIELD_H)
    return function(widget)
        if not widget or rawget(widget, "_msuf2ControlKind") ~= "dropdown" then return widget end
        local title = rawget(widget, "_msuf2Title")
        if title then
            title:SetJustifyH("LEFT")
            if title.SetWordWrap then title:SetWordWrap(false) end
        end
        local height = lift and widget.GetHeight and tonumber(widget:GetHeight())
        if height and math.abs(height - LEGACY_DROPDOWN_FIELD_H) < 0.5 then widget:SetHeight(COMPAT_DROPDOWN_FIELD_H) end
        return widget
    end
end

-- A second view of a page's controls (the nameplate inspector) is part of its
-- panel: no search hit or catalog record, so search keeps the section's control.
local function SearchExclusion(M)
    return function(widget, owner)
        if M.MarkRuntimeControlComponent then M.MarkRuntimeControlComponent(widget, owner)
        else widget._msuf2ControlPartOf = owner end
        if M.UnregisterSearchWidget then M.UnregisterSearchWidget(widget) end
    end
end

------------------------------------------------------------------ resolution
local function HasMenuAPI(M)
    if type(M.HOST_API_VERSION) ~= "number" or M.HOST_API_VERSION < MENU_API_VERSION then return false end
    for index = 1, #NAMES do
        if type(M[NAMES[index]]) ~= "function" then return false end
    end
    return true
end

local function Build(M)
    local markSegmentChoice = M.Theme and M.Theme.StyleTabButton or L.MarkSegmentChoice
    if not HasMenuAPI(M) then
        local adapter, T = { mode = "legacy", HookToggleHover = HookToggleHover }, M.Theme
        for name, step in pairs(L) do adapter[name] = step end
        adapter.MarkSegmentChoice = markSegmentChoice
        adapter.AddNavIcon = function(pageKey, spec) return LegacyNavIcon(T, pageKey, spec) end
        adapter.StyleDropdownField = DropdownFieldStyler(M)
        adapter.ExcludeFromSearch = SearchExclusion(M)
        return adapter
    end
    local adapter = { mode = "host", EditorShell = M.EditorShell, SetFixedPreviewCompactHeight = L.SetFixedPreviewCompactHeight,
        IsWindowLayoutAnimating = L.IsWindowLayoutAnimating,
        TrackControlInteraction = L.TrackControlInteraction, EditorSelectionBar = L.EditorSelectionBar, SizeSwitch = L.SizeSwitch,
        MarkSegmentChoice = markSegmentChoice, HookToggleHover = HookToggleHover,
        StyleDropdownField = DropdownFieldStyler(M), ExcludeFromSearch = SearchExclusion(M) }
    for index = 1, #NAMES do adapter[NAMES[index]] = M[NAMES[index]] end
    return adapter
end

local adapters = setmetatable({}, { __mode = "k" })

-- One adapter per Menu2 table, with adapter.mode "host" or "legacy".
function HostBridge.Menu2(M)
    local adapter = adapters[M]
    if not adapter then
        adapter = Build(M)
        adapter.PageNavigation = M.PageNavigation
        adapter.Navigate = M.PageNavigation and M.NavigateMenu or function(action, ...) return action(...) end
        adapter.ScopedSearch = function(text)
            local search = M.Search and M.Search.Text
            if not (search and search.ScopedQuery) then return end
            local subject, clauses = search.ScopedQuery(text)
            return subject, clauses, search.ScopedTarget(text)
        end
        adapters[M] = adapter
    end
    return adapter
end

-- MSUF's Icon Skins page (Style > Icon Skins, MSUF 7.0: M.IconSkinsPage)
-- lists the Suite's icon areas under "Where It Applies" (Page.RegisterArea;
-- spec fields in MSUF_Menu2_IconSkins.lua). Older hosts have no page, and a
-- host with the page but without the painter the Suite draws with
-- (HostBridge.IconSkins) gets no areas either: nothing there could show the
-- skin. Returns how many areas the page took.
function HostBridge.HasIconSkinAreas(M)
    local page = M and M.IconSkinsPage
    return not not (page and page.RegisterArea and HostBridge.IconSkins())
end
function HostBridge.RegisterIconSkinAreas(M, specs)
    if not HostBridge.HasIconSkinAreas(M) then return 0 end
    local register = M.IconSkinsPage.RegisterArea
    local added = 0
    for i = 1, #specs do
        if register(specs[i]) then added = added + 1 end
    end
    return added
end

-- The row MSUF's Icon Skins page offers module pages (Page.StatusRow): the
-- skin an area shows, a hint and the button to the page; skins are chosen
-- only there. `key` is an area key. Returns the row's height, or 0 where the
-- host offers none (also without the painter: the row would name a skin no
-- Suite icon shows), then the host's button and its two texts.
function HostBridge.IconSkinStatusRow(M, ctx, parent, x, y, width, key)
    local page = M and M.IconSkinsPage
    local row = page and page.StatusRow
    if not row or not HostBridge.IconSkins() then return 0 end
    local height, open, value, hint = row(ctx, parent, x, y, width, key)
    return height or 0, open, value, hint
end

-- The same for a page with a bar selector: keyFn returns the selected bar's
-- area key; only hosts that mark Page.STATUS_ROW_KEY_FUNCTION take one.
function HostBridge.IconSkinStatusRowFor(M, ctx, parent, x, y, width, keyFn)
    local page = M and M.IconSkinsPage
    if not (page and page.STATUS_ROW_KEY_FUNCTION) then return 0 end
    return HostBridge.IconSkinStatusRow(M, ctx, parent, x, y, width, keyFn)
end

-- Only hosts offering the optional Aura appearance slot receive this menu.
-- A private reset key uses the host's validated provider protocol without
-- claiming any of its existing Buff/Debuff pages.
function HostBridge.HasPlayerAuraMenu(M)
    local page = M.AurasPage
    return not not (page and page.RegisterAppearanceType)
end
function HostBridge.RegisterPlayerAuraMenu(M, spec)
    local page = M.AurasPage
    if not (page and page.RegisterAppearanceType) then return false end
    M.RegisterPageResetProvider("MSUF_Suite.PlayerAuras", {
        pages = { suite_playerAuras = true }, canReset = spec.canReset,
        warning = spec.warning, historyLabel = spec.historyLabel, prepare = spec.prepare, finish = spec.finish,
        reset = function()
            if not M.ResetBlizzardAuraVisibility() then return false end
            return spec.reset()
        end,
    })
    return page.RegisterAppearanceType("blizzardPlayer", {
        text = spec.text, description = spec.description, build = spec.build,
        blizzardVisibility = true, resetProvider = M.PageResetProviders.suite_playerAuras,
    })
end
function HostBridge.SelectPlayerAuraMenu(M, visibilitySetting, legacyControl)
    local page = M.AurasPage
    if not (page and page.AppearanceType and page.AppearanceType("blizzardPlayer")) then return false end
    M.SetMenuStateValue("auraAppearanceContainer", "blizzardPlayer")
    if (not visibilitySetting or visibilitySetting == "") and legacyControl then
        if legacyControl:match("%.hide%-buffs$") then visibilitySetting = "auras3.shared.hideBlizzardBuffFrame"
        elseif legacyControl:match("%.hide%-debuffs$") then visibilitySetting = "auras3.shared.hideBlizzardDebuffFrame" end
    end
    return true, visibilitySetting and page.BlizzardVisibilityControlId(visibilitySetting)
end

function HostBridge.CloseHostMenu()
    local menu = LoadedMenu()
    if menu and menu.HideSlashMenuAndMinibar then menu.HideSlashMenuAndMinibar(menu.frame) end
end

-- A pending welcome lives in Options; until its menu opens it owns no screen.
-- nil denotes a host without the shared setup entry.
function HostBridge.OpenUnitFrameSetup(freshOnly)
    local host = HostBridge.Namespace()
    local api = host and host.HostAPI
    if api and api.OpenUnitFrameSetup then return api.OpenUnitFrameSetup(freshOnly) end
end

function HostBridge.FirstRunVisible()
    local menu = LoadedMenu()
    return menu and menu.frame and menu.frame:IsShown() and HostBridge.FirstRunPending() or false
end

-- A cold skin action need not load Options. A shown menu supplies history;
-- its result, including nil, is final and never runs the callback twice.
-- With the window closed a record would cost two full profile snapshots.
function HostBridge.WithMenuHistory(label, source, callback)
    local menu = LoadedMenu()
    if menu and type(menu.RunWithHistory) == "function" and menu.frame and menu.frame:IsShown() then
        return menu.RunWithHistory(label, source, callback)
    end
    return callback()
end

function HostBridge.MenuAppearance()
    local menu = LoadedMenu()
    if type(menu) == "table" and type(menu.Theme) == "table" then return menu.Theme end
    local ui = _G.MSUF_UI
    return type(ui) == "table" and ui or nil
end

-- Core shared UI and Menu2 have different public renderer sets; older
-- hosts may expose only colors. Keep those capabilities at this boundary,
-- resolving on each cold paint so a late Options load can provide them.
local function AppearanceAction(theme, name)
    local action = theme and theme[name]
    if type(action) == "function" then return action end
end

HostBridge.MenuAction = AppearanceAction

function HostBridge.MenuPageBuilders(ctx)
    return ctx._msuf2PageBuilders or {}
end

function HostBridge.MenuColor(token, alternate)
    local theme = HostBridge.MenuAppearance()
    local colors = theme and theme.colors
    local color = colors and (colors[token] or colors[alternate])
    local get = AppearanceAction(theme, "Color")
    return color or (get and get(token))
end

function HostBridge.MenuMaterial(frame, material)
    local apply = AppearanceAction(HostBridge.MenuAppearance(), "ApplyMaterial")
    if not apply then return false end
    apply(frame, material)
    return true
end

local FOCUS_TEXTURES = {
    "_msuf2FocusDim", "_msuf2FocusHaze", "_msuf2FocusSmearA",
    "_msuf2FocusSmearB", "_msuf2FocusWash", "_msuf2FocusGrain",
}

-- The translucent veil bypasses the material adapter, which paints panels.
-- A cold host never loads Options just to supply this optional painter.
function HostBridge.MenuFocusVeil(frame, variant)
    local apply = AppearanceAction(HostBridge.MenuAppearance(), "ApplyFocusVeil")
    if apply then apply(frame, variant or "dropdown") return true end
    for index = 1, #FOCUS_TEXTURES do
        local texture = frame[FOCUS_TEXTURES[index]]
        if texture then texture:Hide() end
    end
    return false
end

function HostBridge.MenuButton(parent, width, height)
    local create = AppearanceAction(HostBridge.MenuAppearance(), "Button")
    return create and create(parent, "", width, height) or nil
end

function HostBridge.MenuFont(label, color, role)
    local theme = HostBridge.MenuAppearance()
    local style = AppearanceAction(theme, "StyleFontString")
    if style then
        style(label, color, nil, role)
        return true
    end
    local apply = AppearanceAction(theme, "ApplyFontRole")
    if apply then apply(label, role, nil, "") end
    return false
end

-- Older and current descriptions expose their help affordance on the label.
-- A larger Suite role can truncate text that fit at the host's original size.
function HostBridge.RefreshMenuDescriptionHelp(label, details)
    local help = label and label._msuf2HelpTarget
    if help then help:SetShown(details ~= nil or not label.IsTruncated or label:IsTruncated()) end
end

-- Public UI buttons own their hover/selection painter and the skin's
-- corresponding control material. The label's legacy fields stay here.
function HostBridge.MenuButtonLabel(button)
    local menu = LoadedMenu()
    local get = type(menu) == "table" and menu.GetControlLabel
    return type(get) == "function" and get(button) or button._msuf2Label or button._label
end

-- Both renderers build MSUF's window close button from the parent alone.
function HostBridge.MenuCloseButton(parent)
    local create = AppearanceAction(HostBridge.MenuAppearance(), "CloseButton")
    return create and create(parent) or nil
end

------------------------------------------------------------------ menu kit
-- Suite windows (the Adventure planner) wear Menu2's own chrome: its shell,
-- rail and host surfaces, navigation pills with atlas icons, collapse arrows
-- and search field. Menu2's theme ships in MSUF's load-on-demand options
-- addon; a window loads it on an explicit open only, never in combat.
local HOST_OPTIONS = "MidnightSimpleUnitFrames_Options"

local function MenuTheme()
    local menu = LoadedMenu()
    local theme = type(menu) == "table" and menu.Theme
    return type(theme) == "table" and theme or nil, menu
end

function HostBridge.EnsureMenuTheme()
    if MenuTheme() then return true end
    if InCombatLockdown() or Suite.Client.IsAddOnLoaded(HOST_OPTIONS) then return false end
    C_AddOns.LoadAddOn(HOST_OPTIONS)
    return MenuTheme() ~= nil
end

-- Reuse the complete MSUF toggle, including checked/disabled/hover feedback.
function HostBridge.MenuCheckbox(parent, label)
    local _, menu = MenuTheme()
    local create = AppearanceAction(menu and menu.Widgets, "ToggleAt")
    return create and create(parent, label or "", 0, 0, 320) or nil
end

function HostBridge.MenuInput(edit)
    local skin = AppearanceAction(HostBridge.MenuAppearance(), "SkinEditBox")
    if not skin then return false end
    skin(edit)
    return true
end

-- Menu2's backdrop textures and logo watermark across shell, host and rail.
function HostBridge.MenuAtmosphere(frame, host, rail)
    local apply = AppearanceAction(MenuTheme(), "ApplyMenuAtmosphere")
    if apply then apply(frame, host, rail) end
    return apply ~= nil
end

-- A rail pill as Menu2 builds its own: the nav-item painter (no fill at
-- rest, Menu2's hover and selected pill), with room for an atlas icon
-- (MenuNavIcon). List rows use it too.
function HostBridge.MenuNavButton(parent, width, height)
    local create = AppearanceAction(MenuTheme(), "Button")
    if not create then return nil end
    local button = create(parent, "", width, height)
    button._msuf2NavItem, button._msuf2SkipHistoryCheckpoint = true, true
    if button.RefreshVisual then button:RefreshVisual() end
    return button
end

-- Shows the icon of MSUF's HD atlas cell { column, row } on a rail pill,
-- registered under key like the Suite's own pages.
function HostBridge.MenuNavIcon(button, key, cell)
    local theme, menu = MenuTheme()
    local attach = AppearanceAction(theme, "AttachNavIcon")
    if not attach or not menu then return false end
    HostBridge.Menu2(menu).AddNavIcon(key, { hdIcon = cell })
    attach(button, key, false, true)
    return true
end

-- The host's selected rail fill is a shared animated frame. Its foreground remains at full
-- opacity. Keep ordinary host pages at the driver's original opacity when leaving the Suite.
function HostBridge.InstallNavigationContrast(menu, pages)
    if not AppearanceAction(menu, "UpdateNav") then return end
    local previous, originalAlpha
    local function Refresh(key)
        local navKey = menu.navPrimaryForKey and menu.navPrimaryForKey[key] or key
        local button = pages[navKey] and menu.navButtons and menu.navButtons[navKey]
        local motion = button and button._msuf2SelectionMotion
        local driver = motion and motion.selected == button and motion.driver or nil
        if driver == previous then return end
        if previous then previous:SetAlpha(originalAlpha) end
        previous = driver
        if driver then
            originalAlpha = driver:GetAlpha()
            driver:SetAlpha(originalAlpha * 0.18)
        end
    end
    hooksecurefunc(menu, "UpdateNav", Refresh)
    if menu.activeKey then Refresh(menu.activeKey) end
end

-- Menu2's caret texture; kind "nav" paints a rail group title, otherwise a
-- section header. Returns false when Menu2 is absent.
function HostBridge.MenuArrow(arrow, open, kind)
    local theme = MenuTheme()
    local media = theme and theme.media
    if not (media and media.collapseArrow and theme.colors) then return false end
    if arrow.plannerArrowTexture ~= theme.media.collapseArrow then
        arrow:SetTexture(theme.media.collapseArrow)
        arrow.plannerArrowTexture = theme.media.collapseArrow
    end
    if kind ~= "nav" then
        local apply = AppearanceAction(theme, "ApplyCollapseVisual")
        if apply then apply(arrow, nil, open) end
        return apply ~= nil
    end
    local c = open and theme.colors.navArrowOpen or theme.colors.navArrowClosed
    local turn = AppearanceAction(theme, "ApplyCollapseRotation")
    if turn then turn(arrow, open) else arrow:SetRotation(open and (math.pi * 0.5) or 0) end
    if c then arrow:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
    return true
end

-- Menu2's rounded search input (the rail's own recipe).
function HostBridge.MenuEditBox(edit)
    local theme = MenuTheme()
    local skin, layers = AppearanceAction(theme, "SkinEditBox"), AppearanceAction(theme, "CreateSuperellipseLayers")
    if not skin then return false end
    skin(edit)
    if layers then
        local fill, edge = layers(edit, "_msuf2SearchEdit", 2, "BACKGROUND", "BORDER")
        edit._msuf2RoundedEditFill, edit._msuf2RoundedEditEdge = fill, edge
        if edit._msuf2PaintEditBox then edit._msuf2PaintEditBox(edit, false) end
    end
    return true
end

-- Sizes a public pill to its translated label within [minimum, maximum].
function HostBridge.MenuFitButton(button, minimum, maximum)
    local fit = AppearanceAction(MenuTheme(), "FitButtonWidth")
    if fit then fit(button, minimum, maximum) end
    return fit ~= nil
end

-- MSUF's reduced-motion preference: Menu2's reader once it is loaded, before
-- that the profile fields MSUF's core reads too.
function HostBridge.MenuReducedMotion()
    local reduced = AppearanceAction(HostBridge.MenuAppearance(), "ReducedMotionEnabled")
    if reduced then return reduced() == true end
    local db = HostBridge.CurrentFrameProfile()
    local general = type(db) == "table" and db.general
    return type(general) == "table" and (general.reduceMotion == true or general.reducedMotion == true)
end

-- A visible runtime surface can follow the menu setting even when the optional skin is inactive.
-- Menu2 loads on demand. The secure callback remains installed once, with a consumer only while in use.
local motionObserver, motionHooked, motionPending
local function MenuMotionWritten(key)
    if motionObserver and (key == "reduceMotion" or key == "reducedMotion") then motionObserver() end
end

local function HookMenuMotion()
    motionPending = nil
    local menu = LoadedMenu()
    if not motionHooked and motionObserver and AppearanceAction(menu, "SetGeneralValue") then
        hooksecurefunc(menu, "SetGeneralValue", MenuMotionWritten)
        motionHooked = true
    end
end

function HostBridge.SetMenuMotionObserver(callback)
    motionObserver = callback
    if not callback or motionHooked or motionPending then return end
    HookMenuMotion()
    if not motionHooked then
        motionPending = true
        EventUtil.ContinueOnAddOnLoaded("MidnightSimpleUnitFrames_Options", HookMenuMotion)
    end
end

local appearanceListeners = setmetatable({}, { __mode = "k" })
function HostBridge.WatchMenuAppearance(owner, callback)
    local watched = appearanceListeners[owner]
    if not watched then
        watched = {}
        appearanceListeners[owner] = watched
    end
    -- The already loaded skin's public listener signals look, palette and
    -- profile changes on both cold shared UI and the loaded Menu2.
    -- Querying its API neither loads the optional addon nor activates it.
    local skin = _G.MapkoSkin
    if type(skin) ~= "table" or type(skin.GetAPI) ~= "function" then return end
    local api = skin.GetAPI(2, 1)
    if type(api) == "table" and type(api.OnAppearanceChanged) == "function" then
        if not watched[api] then
            -- OnAppearanceChanged follows the skin's queued palette changes.
            -- The view coalesces repaint after core listeners finish too.
            hooksecurefunc(api, "OnAppearanceChanged", callback)
            watched[api] = true
        end
        return
    end
    api = skin.GetAPI(1, 0)
    if type(api) == "table" and type(api.OnThemeChanged) == "function" and not watched[api] then
        api.OnThemeChanged(owner, callback)
        watched[api] = true
    end
end

-- Menu2's GetScript returns the theme dispatcher, which reads the current handler at click time.
function HostBridge.ToolbarClickHandler(button)
    return button._msuf2OnClickHandler or button:GetScript("OnClick")
end

-- Menu2 draws an exact-search highlight in the target's parent and clips it there.
-- Keep it in the toolbar while its page is visible and return it to its owner on hide.
function HostBridge.PlaceToolbarSearchTarget(menu, page, widget, owner, toolbar)
    local entry = menu.cache and menu.cache[page]
    if not entry then return end
    widget._msuf2PageOwnerWrapper = entry.wrapper
    local function Dock() widget:SetParent(toolbar) end
    owner:HookScript("OnShow", Dock)
    owner:HookScript("OnHide", function() widget:SetParent(owner) end)
    Dock()
end

-- Install once on the already loaded Menu2. Pending search skeletons never
-- fade; the completed renderer signal follows the final result paint.
local contentWatchers = setmetatable({}, { __mode = "k" })
function HostBridge.WatchMenuContent(menu, callback, register)
    if contentWatchers[menu] or not AppearanceAction(menu, "SelectPage") then return end
    local serial, lastPage, lastResults, lastTarget = 0
    local watched = setmetatable({}, { __mode = "k" })
    local function Shown(frame)
        local key = watched[frame]
        if key == "search" then
            if menu.searchResultsPending then callback(frame, false) return end
            lastResults = menu.searchResults
        end
        lastPage, lastTarget, serial = key, frame, serial + 1
        callback(frame, serial)
    end
    local function Watch(frame, key)
        if watched[frame] then return end
        watched[frame] = key
        frame:HookScript("OnShow", Shown)
    end
    local function Painted()
        local key = menu.activeKey
        local entry = menu.cache and menu.cache[key]
        if not entry then return end
        local target, token = entry.wrapper, entry
        if key == "search" then
            local view = entry._msuf2SearchView
            target, token = view and view.results, menu.searchResults
            if menu.searchResultsPending then
                if target then callback(target, false) end
                return
            end
            if token == lastResults and key == lastPage and target == lastTarget then return end
            lastResults = token
        elseif key == lastPage and target == lastTarget then return end
        if not target then return end
        Watch(target, key)
        lastPage, lastTarget, serial = key, target, serial + 1
        callback(target, serial)
    end
    hooksecurefunc(menu, "SelectPage", Painted)
    local widgets = menu.Widgets
    if register and AppearanceAction(widgets, "SegmentTabs") then
        hooksecurefunc(widgets, "SegmentTabs", function(_, _, options)
            for _, frame in pairs(options and options.frames or {}) do register(frame) end
        end)
    end
    local render = menu.Search and menu.Search._Render
    if AppearanceAction(render, "ShowSearchPage") then
        hooksecurefunc(render, "ShowSearchPage", Painted)
    end
    contentWatchers[menu] = true
end

-- Only the Options window refuses every combat open and hides at the combat
-- edge. Its hidden art can wait for OnShow; Edit Mode and other public skin
-- clients retain eager preparation, including controls first shown in combat.
-- Walked afresh on every call: Menu2 reparents its rows between calls.
function HostBridge.IsOptionsSurface(frame)
    local root = _G.MSUF2_Window
    if not root then return false end
    local uiParent, IsSecret = UIParent, Suite.IsSecret
    for _ = 1, 32 do
        if IsSecret(frame) or type(frame) ~= "table" then return false end
        if frame == root then return true end
        if frame == uiParent then return false end
        local isForbidden = frame.IsForbidden
        if isForbidden then
            local forbidden = isForbidden(frame)
            if IsSecret(forbidden) or forbidden then return false end
        end
        local getParent = frame.GetParent
        if not getParent then return false end
        frame = getParent(frame)
    end
    return false
end

-- Unpainted layout blocks let embedded options use the host's own accordions.
-- They participate in the same flow as existing sections without a second card.
function HostBridge.MenuFlowSection(builder, height, gap)
    local frame = CreateFrame("Frame", nil, builder.parent)
    frame:SetPoint("TOPLEFT", builder.parent, "TOPLEFT", builder.x or 0, builder.y)
    frame:SetSize(builder.width, height)
    frame._msuf2Width, frame._msuf2CursorY = builder.width, -height
    builder._collapsibleStartY = builder._collapsibleStartY or builder.y
    builder.layoutEntries[#builder.layoutEntries + 1] = { kind = "section", frame = frame, gap = gap or 8 }
    builder.y = builder.y - height - (gap or 8)
    return frame
end

-- Filter only the flow list, retaining each native accordion and its state.
function HostBridge.SetMenuFlowEntries(builder, entries)
    local layout = builder.layoutEntries
    local count = #entries
    -- Released hosts fall back to all collapsibles when the flow list is empty.
    -- Keep an invisible zero-height entry so an empty filter stays empty.
    if count == 0 and not builder._msufSuiteEmptyFlow then
        local frame = CreateFrame("Frame", nil, builder.parent)
        frame:SetSize(builder.width, 0)
        frame:Hide()
        builder._msufSuiteEmptyFlow = { kind = "section", frame = frame, gap = 0 }
    end
    count = math.max(1, count)
    local changed = #layout ~= count
    for index = 1, count do
        local entry = entries[index] or builder._msufSuiteEmptyFlow
        if layout[index] ~= entry then changed = true end
        layout[index] = entry
    end
    for index = #layout, count + 1, -1 do layout[index] = nil end
    if changed or builder._msuf2RelayoutPending then builder:RelayoutCollapsibles() end
end

return HostBridge
