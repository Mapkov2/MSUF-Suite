local _, Suite = ...
local HostBridge = Suite.HostBridge
local LoadedMenu, AppearanceAction = HostBridge.LoadedMenu, HostBridge.MenuAction

local moveTargets = setmetatable({}, { __mode = "k" })
local hookedToolbar

-- A fullscreen Suite preview borrows the same window and saved geometry
-- as a manual minimize. Never resurrect a closed window or open in combat.
function HostBridge.ParkAFKMenu()
    local menu = LoadedMenu()
    local frame = menu and menu.frame
    if not frame or not frame:IsShown() or Suite.InCombat() then return end
    local park = AppearanceAction(menu, "MinimizeSlashMenuWindow")
    local restore = AppearanceAction(menu, "RestoreMinimizedSlashMenu")
    if park and restore and menu.minimizedBar and park(frame, true) then
        return function()
            if not Suite.InCombat() and menu.frame == frame and menu.minimizedBar:IsShown() then restore(frame, true) end
        end
    end
    frame:Hide()
    return function()
        if not Suite.InCombat() and menu.frame == frame and not frame:IsShown() then frame:Show() end
    end
end

function HostBridge.MoveToolbar(menu, label)
    if label and label ~= "Move in Edit Mode" and label ~= "Edit Mode" and label ~= "Move / resize in Edit Mode" then return end
    if menu.IsMSUFEditModeActive and menu.IsEditModeCombatLocked and menu.ParkMenuForEditMode then
        return menu.dashboardToolbarEditModeButton
    end
end

local enteringMove
function HostBridge.EnteringToolbarMove() return enteringMove end

local function ReadyMove(menu)
    for widget, target in pairs(moveTargets) do
        if target.page == menu.activeKey and widget:IsVisible() and target.owner:IsVisible()
            and (not target.shown or target.shown()) and (not target.enabled or target.enabled()) then
            return target
        end
    end
end

-- Enter the selected mover directly so another host Edit Mode provider cannot take it.
-- The native button still owns toggle-off, the combat response and pages without a target.
local function WatchMoveToolbar(menu, toolbar)
    if toolbar == hookedToolbar then return end
    hookedToolbar = toolbar
    local toggle = HostBridge.ToolbarClickHandler(toolbar)
    toolbar:SetScript("OnClick", function(self, ...)
        if not menu.IsMSUFEditModeActive(true) and not Suite.InCombat() and not menu.IsEditModeCombatLocked(true) then
            local target = ReadyMove(menu)
            if target then
                enteringMove = true
                Suite.Dispatch(target.click)
                enteringMove = nil
                if menu.IsMSUFEditModeActive(true) then
                    menu.ParkMenuForEditMode()
                    return
                end
            end
        end
        return toggle(self, ...)
    end)
end

-- Each retained page owns its search identity. The highlight lands on the native button.
function HostBridge.BindMoveToolbar(menu, page, parent, label, click, enabled, meta, shown)
    local toolbar = HostBridge.MoveToolbar(menu, label)
    if not toolbar then return end
    WatchMoveToolbar(menu, toolbar)
    -- A page default adds no button and no duplicate search result.
    if not meta then
        moveTargets[parent] = { page = page, owner = parent, click = click, enabled = enabled, shown = shown }
        return
    end
    local widget = CreateFrame("Button", nil, parent)
    widget:SetAllPoints(toolbar)
    widget:EnableMouse(false)
    moveTargets[widget] = { page = page, owner = parent, click = click, enabled = enabled, shown = shown }
    widget:SetScript("OnClick", function()
        if page == menu.activeKey and parent:IsVisible() and not Suite.InCombat()
            and (not shown or shown()) and (not enabled or enabled()) then click() end
    end)
    meta.pageKey = page
    local register = AppearanceAction(menu, "RegisterControlMetadata")
    if register then register(widget, meta, label, "button") end
    HostBridge.PlaceToolbarSearchTarget(menu, page, widget, parent, toolbar)
    return widget
end

function HostBridge.OpenExactMenuSetting(menu, page, section, settingKey)
    local search = menu.SearchBridge
    if not (search and search.OpenSearchTarget) then return false end
    local target = { pageKey = page, sectionId = section, settingKey = settingKey }
    local route = { accordion = { [page .. ":" .. section] = true } }
    local called, opened, focused, exact = search.OpenSearchTarget(page, "", nil, nil, route, target)
    return called == true and opened == true and focused == true and exact == true
end

function HostBridge.OpenUnitFrameTooltipSettings()
    local menu = LoadedMenu()
    return menu and HostBridge.OpenExactMenuSetting(menu, "suite_tooltips", "suite_skin_unit_tooltips",
        "msufsuite.skin.unitTooltipMode")
end

-- MSUF's All frames > Frame shape (STYLE > Shapes, the MSUF row's ›) through the host's own Open (Back returns to
-- Shapes); false in combat or on a host without it (the row is only listed where the host hands out frame shapes).
function HostBridge.OpenFrameShapeSettings()
    local frames = HostBridge.FrameShapes()
    local open = frames and frames.Open
    return open ~= nil and open() == true
end

function HostBridge.OpenSharedAggroBorder(menu)
    local search = menu.SearchBridge
    if not (search and search.OpenSearchTarget) then return end
    local target = { pageKey = "opt_bars", sectionId = "bars_highlight",
        controlId = "menu2.opt.bars.global.highlight.border.mode.aggro.outline.mode" }
    local route = { accordion = { ["opt_bars:bars_highlight"] = true },
        general = { hpPowerTextSelectedKey = "shared" }, state = { barsHighlightTab = "modes" } }
    search.OpenSearchTarget("opt_bars", "", nil, nil, route, target)
end

local targetResolvers = {}
function HostBridge.RegisterSearchTargetResolver(menu, name, resolver)
    if menu.RegisterSearchTargetResolver then return menu.RegisterSearchTargetResolver(name, resolver) end
    local routing = menu.Search and menu.Search._RoutingAPI
    if not routing or not routing.OpenSearchTarget then return false end
    local handlers = targetResolvers[menu]
    if not handlers then
        handlers = {}
        targetResolvers[menu] = handlers
        local original = routing.OpenSearchTarget
        routing.OpenSearchTarget = function(page, query, fallback, anchor, route, target)
            if not (menu.frame and menu.frame.IsShown and menu.frame:IsShown()) then return false, false, false end
            for _, handler in pairs(handlers) do
                local nextPage, nextTarget, nextRoute = handler(page, target)
                if nextPage == false then return false, false, false end
                if nextPage then page, target, route, anchor = nextPage, nextTarget, nextRoute, nil end
            end
            return original(page, query, fallback, anchor, route, target)
        end
    end
    handlers[name] = resolver
    return true
end

-- Older supported menus already own Gameplay and its builder/history, but
-- predate page extensions. Adapt those public page callbacks only while Suite
-- is loaded; keep their settings, navigation identity and original build.
local legacyExtensions = setmetatable({}, { __mode = "k" })

local function ExtensionEnabled(record, key)
    local provider = record.provider
    return not provider.canReset or Suite.Dispatch(provider.canReset, key) == true
end

local function InstallExtensionResets(menu, records)
    local reset, warning = menu.ResetPageToDefaults, menu.BuildPageResetWarning
    menu.BuildPageResetWarning = function(key)
        local message = warning(key)
        local record = records[key]
        if record and ExtensionEnabled(record, key) and record.provider.warning then
            local extra = Suite.Dispatch(record.provider.warning, key)
            if extra then message = message and (message .. "\n\n" .. extra) or extra end
        end
        return message
    end
    menu.ResetPageToDefaults = function(key)
        local record = records[key]
        if not record or not record.provider.reset or not ExtensionEnabled(record, key) then return reset(key) end
        local provider = record.provider
        if Suite.InCombat() then return false end
        if provider.prepare and Suite.Dispatch(provider.prepare, key) ~= true then return false end
        menu.SyncExternalHistoryState()
        local label = string.format(menu.Tr("Reset %s"), menu.Tr(menu.pages[key].title))
        local translated = AppearanceAction(menu, "TranslatedHistoryLabel")
        if translated then label = translated(label) end
        local success = false
        local committed = menu.RunWithHistory(label, "page:reset:" .. key, function()
            if reset(key) ~= true then return false end
            success = Suite.Dispatch(provider.reset, key) == true
            -- The host may already have changed; retain one undo entry even
            -- when the extension reports a partial failure.
            return true
        end)
        if committed and provider.finish then Suite.Dispatch(provider.finish, key) end
        return committed == true and success
    end
end

local function GameplaySearchValue(rule)
    local db = HostBridge.CurrentFrameProfile()
    if not db or type(db.gameplay) ~= "table" then return end
    local key = rule.target.settingKey and rule.target.settingKey:match("^gameplay%.([^.]+)$")
    local value = db.gameplay[key]
    if type(value) == "boolean" or type(value) == "number" or type(value) == "string" then return value end
end

-- Use the host's client-specific control identities even when a Gameplay accordion is still closed.
function HostBridge.GameplaySearchSections(menu, builder, onReady)
    local sections, byId = {}, {}
    local getSearchMeta = HostBridge.Menu2(menu).GetControlSearchMeta
    for _, entry in ipairs(builder.collapsibles or {}) do
        local meta = entry.outer and getSearchMeta(entry.outer)
        local section = { id = entry.sectionId, title = meta and meta.label or entry.label:GetText(),
            group = "gameplay", rules = {}, read = GameplaySearchValue }
        byId[section.id], sections[#sections + 1] = section, section
    end
    local search = menu.Search
    local index = search and search.StaticIndex
    if not (index and index.GetRecords) then return sections end
    if not index.IsDecoded() then
        local api = search._CoreAPI
        return sections, api and api.WhenIndexReady and api.WhenIndexReady(onReady)
    end
    for _, row in ipairs(index.GetRecords()) do
        if row.key == "gameplay" then
            local target = row.exactTarget
            local section = target and byId[target.sectionId]
            if section then
                section.rules[#section.rules + 1] = { key = target.settingKey or target.controlId or target.actionKey,
                    label = row.label, words = row.sourceLabelNorm, target = target }
            end
        end
    end
    return sections
end

local function BuildLegacyExtension(menu, record, ctx)
    record.build(ctx)
    for _, builder in ipairs(HostBridge.MenuPageBuilders(ctx)) do
        if builder.parent == ctx.wrapper then
            Suite.Dispatch(record.provider.build, ctx, builder)
            ctx:SetContentHeight(math.abs(builder.y) + 42)
            return
        end
    end
end

local function RegisterLegacyExtension(menu, page, name, provider)
    local spec = menu.pages and menu.pages[page]
    if not AppearanceAction(spec, "build") or not AppearanceAction(menu, "ResetPageToDefaults") then return false end
    local records = legacyExtensions[menu]
    if not records then
        records = {}
        legacyExtensions[menu] = records
        InstallExtensionResets(menu, records)
    end
    local record = records[page]
    if record then
        if record.name ~= name then return false end
        if record.provider == provider then return true end
        record.provider = provider
    else
        record = { name = name, provider = provider, build = spec.build }
        records[page] = record
        local extended = {}
        for key, value in pairs(spec) do extended[key] = value end
        extended.build = function(ctx) BuildLegacyExtension(menu, record, ctx) end
        menu.RegisterPage(page, extended)
        spec = extended
    end
    spec.version = (tonumber(spec.version) or 0) + 1
    if not Suite.InCombat() and menu.activeKey == page and menu.RebuildPageKeepingScroll then
        menu.RebuildPageKeepingScroll(page)
    end
    return true
end

-- Hosts that identify Suite controls by page name alone add raw module IDs
-- to every detail after it moves to Gameplay. Suite already supplies its own
-- feature aliases and detail terms; keep that ownership on embedded pages too.
local searchContexts = setmetatable({}, { __mode = "k" })
local function KeepSuiteSearchTerms(menu)
    local text = menu.Search and menu.Search.Text
    local context = AppearanceAction(text, "ControlContext")
    if not context or searchContexts[text] then return end
    searchContexts[text] = context
    text.ControlContext = function(value, ...)
        local key = tostring(value or "")
        if key:sub(1, 10) == "msufsuite." or key:sub(1, 20) == "suite_qualityOfLife_" then return "" end
        return context(value, ...)
    end
end

function HostBridge.RegisterPageExtension(menu, page, name, provider)
    KeepSuiteSearchTerms(menu)
    if not AppearanceAction(menu, "RegisterPageExtension") or not AppearanceAction(menu, "BuildPageExtensions") then
        return RegisterLegacyExtension(menu, page, name, provider)
    end
    return menu.RegisterPageExtension(page, name, provider) == true
end

function HostBridge.HasSharedRoundedBars(menu)
    return AppearanceAction(menu, "BarsRoundedProvider") ~= nil
end

function HostBridge.HasSharedSlantedBars(menu)
    return AppearanceAction(menu, "BarsSlantedProvider") ~= nil
end

function HostBridge.SelectBarsExtension(menu, key)
    local select = AppearanceAction(menu, "SelectBarsExtension")
    return select and select(key)
end

function HostBridge.RegisterBarsScope(menu, key, label, provider)
    if not AppearanceAction(menu, "RegisterBarsScope") then return false end
    KeepSuiteSearchTerms(menu)
    return menu.RegisterBarsScope(key, label, provider) == true
end

-- A target of MSUF's "Apply slanted bars to all frames" preset: { getEnabled, setEnabled }. It draws no page,
-- row or card. Hosts without it keep the Bars scope (NameplateBarsHostScope.lua) for the preset.
function HostBridge.HasSlantedPresetTarget(menu)
    return AppearanceAction(menu, "RegisterSlantedPresetTarget") ~= nil
end

function HostBridge.RegisterSlantedPresetTarget(menu, key, target)
    local register = AppearanceAction(menu, "RegisterSlantedPresetTarget")
    return register ~= nil and register(key, target) == true
end

function HostBridge.HighlightPriorityRows(menu, parent, definitions, options)
    local build = AppearanceAction(menu.UnitSectionsShared, "MakeDragSortRows")
    if not build then return end
    local holder = build(parent, definitions, options)
    return holder, function(order, enabled, colors)
        local indexes = {}
        for slot, key in ipairs(order) do indexes[key] = slot end
        for _, row in ipairs(holder.rows) do
            row.slotIndex = indexes[row.key]
            local color = colors[row.key]
            row.frame._stripe:SetColorTexture(color[1], color[2], color[3], 1)
        end
        holder:SnapRows()
        holder:SetRowsEnabled(enabled)
    end
end

function HostBridge.RegisterPageTail(menu, page, name, provider)
    KeepSuiteSearchTerms(menu)
    return RegisterLegacyExtension(menu, page, name, provider)
end

function HostBridge.RegisterPageBack(menu, page, resolve)
    local original = AppearanceAction(menu, "GoBackPage")
    if not original or not AppearanceAction(menu, "RefreshPageHistoryNav") then return end
    local function LocalBack()
        if menu.activeKey == page then return resolve(menu.cache[page]) end
    end
    menu.GoBackPage = function(...)
        local back = LocalBack()
        if back and not Suite.InCombat() then return back() end
        return original(...)
    end
    hooksecurefunc(menu, "RefreshPageHistoryNav", function()
        if menu.pageHistoryBackButton and LocalBack() then menu.pageHistoryBackButton:SetEnabled(true) end
    end)
end

local menuStateFallbacks = setmetatable({}, { __mode = "k" })
function HostBridge.GetPersistentMenuState(menu, name)
    if AppearanceAction(menu, "GetPersistentMenuStateTable") then return menu.GetPersistentMenuStateTable(name) end
    local states = menuStateFallbacks[menu]
    if not states then states = {} menuStateFallbacks[menu] = states end
    if not states[name] then states[name] = {} end
    return states[name]
end
