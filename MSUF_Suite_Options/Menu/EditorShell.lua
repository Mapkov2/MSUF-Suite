local _, P = ...
-- The editor shell every Suite module page uses (pattern v2): Parts | Preview
-- | Inspector (Parts | Inspector, inspector wider, without a preview), the top
-- bar with the scope tabs, the parts list with its search field (parts and
-- settings; Ctrl+F), the inspector (Basics | All settings), the wide overlay,
-- the shortcut and action chips and the navigation that MSUF's sidebar search,
-- the list's search and old links share.
-- The parts list is always docked on the left. A part's on/off lives in
-- the list only (the pinned row of the whole object carries the module's own
-- switch; the inspector has none); a switch-only part can be an item of a
-- parent's checklist instead (registry part field checklist, EditorRegistry.lua).
-- Nameplates (Pages/Nameplates) is the first module; its files are thin
-- aliases of these parts plus its own adapter.
--
-- A module port provides three things:
--  1. A registry data file (Pages/<Folder>/<Module>Registry.lua), loaded with
--     the page's files:
--       P.EditorShell.Register("<catalogId>", spec, adapter)
--     spec (Menu/EditorRegistry.lua has the row format and the flags):
--       page = "suite_<page>", prefix = "suite_<page>_", global = "<part>",
--       scopes = { ... } | function, scopeLabels = { [scope] = "Label" },
--       data = { function(BITS, ALL) return { rows } end, ... } (BITS[scope] = its bit;
--       spec.unpack(BITS, ALL) -> the data functions' own arguments, as Nameplates' E, N, F, FN),
--       legacy = function() -> { [oldSectionId] = "<part> <group>" },
--       dropped = function() -> { [key] = "reason" }, hints = function() -> { [code] = { kind =, text = } },
--       groupTitles = { "<id>", "<Title>", ... }, retired = { [old] = new },
--       listGroups = { { id, title }, ... } (parts list order), appliesAll / appliesOne
--       scopeTabs = false (no top-bar scope tabs: the page draws its own scope picker),
--       ("Applies to" texts), differText, searchTexts = { otherKinds } (the title of the other scopes in the search results),
--       inspectorState / searchResolver (menu state and resolver names).
--     Settings flagged geometry/position/size/layer have no row and never a
--     slider (the element in the preview and its selection bar edit them);
--     `number` settings a number field; anchors stay rule rows (the shared 3x3
--     anchor grid renders them). Register builds
--     nothing: the indexes build on the first lookup. It
--     creates the module's parts (rows, All settings, inspector, overlay,
--     navigation, search and the MSUF sidebar search feed) at load, so the
--     menu search finds every setting before the page was ever opened.
--     P.EditorRegistry.Register(id, spec) (REGISTRY_FORMAT) works too: the
--     parts are then created on the first menu search (EditorSearchHost) or
--     by Attach, whichever comes first.
--  2. An adapter (all optional; the Register call takes it, Attach adds to it):
--       SelectInPreview(partKey, settingKey, ui)  select the element in the
--         preview, focused on that setting's X/Y/size/layer field (a search hit)
--       Select(ui, part, show) -> true      the module selected the part itself;
--         show: bring its element into the preview and select it there (every
--         selection asks with show, unless SelectPart got show = false)
--       CurrentPart(ui) -> partKey, handle  what the preview has selected
--       Scope() / SetScope(scope) / OnScope(scope)   the top bar's scope
--       The part's switch is its registry presence settings: Presence(part,
--         scope) -> on|nil and SetPresence(part, scope, on) -> result|nil override
--         the whole part (REGISTRY_FORMAT); PresenceOn(key, record, scope),
--         WritePresence(part, scope, on, keys) (SetPresence's other name) and
--         Gate(part) adjust single settings; PresenceKey(part) -> key, rule
--         names the list switch of a part whose switch is another module's rule
--       Colors(part, scope), Outline(part, scope), Layer(part, scope)  the chips;
--         HostColor(key, record) -> the ::: picker's target of a host color (registry flag color);
--         ColorsNote(part, scope) -> why the part's colors are not used now (the ::: tooltip says it)
--       Actions(part, scope) -> { { id, label | icon, tooltip = { title, text }, click(button),
--         enabled() | bool, meta = "<action id>" }, ... }: the part's action chips, left of the
--         shared chips (EditorChips; asked again after every write)
--       PartLabel(part, scope) -> the part's name on a scope when it follows the data (registry.Label; the
--         parts list reads it for every row, the pinned row of the whole object included)
--       ScopeFor(part) -> the scope a part opens on when the current one lacks it (EditorNav.SelectPart)
--       LayerOptions(ui) -> P.PreviewLayerMenu opts for the selected element (nil: it has no layer); the Layer chip
--         opens MSUF's layer overview with that element selected (a search hit on a layer key does too)
--       OpenLayer(ui, anchor)  the same for an older host: the Suite's own layer menu (P.PreviewLayerMenu.Open)
--       Editors = { [id] = builder(env, row, spec) } (registry flag editor = id;
--         they join rows.EDITORS); Overlays[id] = build(ui, holder, variant,
--         y, width) (editor = "overlay:<id>"); OverlayVariant(id, scope)
--       PreviewHandle(partKey), Samples: the module's preview reads them (the
--         shared preview tools, Menu/Preview*.lua); the shell passes them on
--       Words = { [partKey] = "extra search words" } (or a function)
--       HostLabels / LinkLabels / HostAvailable(key) for host settings
--       SuiteFont() (font = "suite" rows), Proxy(proxy, rule), KeyFn(key)
--       Blocker(ui, part) -> reason, ReasonText(reason): what keeps a part that is on from showing; the
--         inspector says it as "Set in <setting> >" (a link) when the reason is a setting key, else ReasonText
--       Hover(ui, partKey, entering) (outline the part in the preview)
--  3. Its preview (optional): P.EditorShell.Attach(ctx, spec) on page build:
--       spec.module = "<catalogId>", spec.preview = function(ui, parent) ->
--       { frame = <canvas frame> } (built in parent, the preview column) or nil;
--       a preview taller than its column declares its height with
--       P.EditorShell.PreviewHeight(ui, px) and the column scrolls it,
--       spec.adapter = { ... } (merged), spec.height (the editor's height before the page has a size, 640:
--       the editor then fills the page's visible height, at least EDITOR_MIN_HEIGHT),
--       spec.requestResize(ui) (optional, schedules the page's own width and layout pass),
--       spec.title (page title), spec.actions(head, ui, width) (top bar buttons),
--       spec.room(width) (px the top bar's right side needs; default min(360, 40%)).
--     Attach builds the top bar, the parts list, the inspector and the
--     columns, attaches the navigation and returns the shell (`ui`):
--       ui.body, ui.elementPanel, ui.inspector, ui.preview, ui.columns,
--       ui:Paint(), ui:RefreshSelection(), ui:Layout(), ui.inspectedKey.
--     A page with its own editor (Nameplates) passes spec.ui instead: Attach
--     then only attaches the navigation to it. A page that hosts several
--     modules under its own top bar (HUD) passes spec.body (a sized frame):
--     Attach then builds the columns into it, without a top bar or section.
-- Contracts: tools/tests/suite_editor_shell_contract.lua <root> <flavor> <host>
-- <moduleId> (list, fold, filter, live state, chips, no row for preview-edited
-- settings, search hit lands, every setting revealable, list <-> preview selection) plus the module's registry and inspector
-- contracts (REGISTRY_FORMAT.md).
-- Performance: nothing per frame; parts build on first use, panels are cached,
-- repaints follow writes (page refreshers) and selection changes only.
local M, Tr = P.M, P.Tr
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Shell = {}
local shared = P.HM.EditorShell
P.EditorShell = Shell

-- Resolve the host's layout support once. Older Core 8 hosts apply the saved
-- order on click and have no temporary anchors to restore.
local layoutButton = shared and shared.DynamicLayoutButton
Shell.ResetLayoutMotion = shared and shared.ResetLayoutMotion or function() end
Shell.LayoutButton = layoutButton or function(head, resolve)
    return shared.LayoutButton(head, function()
        local editor = resolve(true)
        if editor then editor:Layout() end
    end)
end

local LIST_WIDTH, LIST_NARROW, LIST_MIN, GAP, MIN_PREVIEW = 240, 200, 160, 8, 420
local INSPECTOR_WIDE, INSPECTOR_NARROW, INSPECTOR_MIN = 432, 400, 320
local WHEEL_STEP = 40
-- The editor's least height, and what the page keeps below it (the section gap and the page's bottom margin).
local EDITOR_MIN_HEIGHT, PAGE_BOTTOM = 480, 48

function Shell.Module(id) return P.EditorRegistry.Module(id) end

-- Creates the editor parts a module does not have yet.
function Shell.Ensure(mod)
    if not mod.rows then P.EditorSettingRows.New(mod) end
    if not mod.allSettings then P.EditorAllSettings.New(mod) end
    if not mod.inspector then P.EditorInspector.New(mod) end
    if not mod.overlay then P.EditorOverlay.New(mod) end
    if not mod.nav then P.EditorNav.New(mod) end
    if not mod.search then P.EditorSearch.New(mod) end
    if not mod.searchHost then P.EditorSearchHost.New(mod) end
    return mod
end

-- Adds the adapter's hooks; its Editors become row builders (rows.EDITORS).
local SEARCH_HOOKS = { Words = true, PartLabel = true, HostLabels = true, HostAvailable = true,
    Searchable = true, SearchHidden = true, SidebarSearchable = true }

local function Merge(mod, adapter)
    local indexed = mod.searchState and mod.searchState.index
    local refresh
    for name, value in pairs(adapter or {}) do
        if indexed and SEARCH_HOOKS[name] and mod.adapter[name] ~= value then refresh = true end
        mod.adapter[name] = value
    end
    if refresh then
        mod.searchState.index = nil
        P.InvalidateSearch()
    end
    if mod.rows then
        for id, build in pairs(mod.adapter.Editors or {}) do mod.rows.EDITORS[id] = build end
    end
end

-- Registers a module (registry data and adapter) and creates its parts.
function Shell.Register(id, spec, adapter)
    local registry = P.EditorRegistry.Register(id, spec)
    local mod = P.EditorRegistry.Module(id)
    Shell.Ensure(mod)
    Merge(mod, adapter)
    return registry, mod
end

------------------------------------------------------------------ parts list model
local function Global(mod) return mod.registry.Part(mod.spec.global or "") or mod.registry.Parts()[1] end
local function Scope(mod) return P.EditorRegistry.Scope(mod) end

local function ListGroups(mod)
    if mod.listGroups then return mod.listGroups end
    local groups, seen = {}, {}
    for _, group in ipairs(mod.spec.listGroups or {}) do
        groups[#groups + 1], seen[group.id] = { id = group.id, title = group.title }, true
    end
    for _, part in ipairs(mod.registry.Parts()) do
        if part ~= Global(mod) and part.listGroup and not seen[part.listGroup] then
            groups[#groups + 1], seen[part.listGroup] = { id = part.listGroup, title = part.listGroup }, true
        end
    end
    mod.listGroups = groups
    return groups
end

-- Every part but the global one (the pinned row) and the items of a checklist (their parent's inspector holds them).
local function ListDefs(mod)
    if mod.listDefs then return mod.listDefs end
    local defs = {}
    for _, part in ipairs(mod.registry.Parts()) do
        if part ~= Global(mod) and not part.checklistParent then
            local presence = mod.registry.HasAnyPresence(part)
            defs[#defs + 1] = { key = part.key, group = part.listGroup, parent = part.parent, locked = part.locked,
                presence = presence, label = part.label, part = part }
        end
    end
    mod.listDefs = defs
    return defs
end

local function Presence(mod, def)
    local keys, on = mod.rows.Presence(def.part, Scope(mod))
    local key, rule = keys[1], nil
    if key then
        rule = mod.rows.Rule(key)
    elseif mod.adapter.PresenceKey then
        -- A switch on another catalog module's rule (adapter.Presence gives its state).
        key, rule = mod.adapter.PresenceKey(def.part)
    end
    if not key then return nil end
    return key, on == true, rule
end

local function Blocker(mod, ui, def)
    local hook = mod.adapter.Blocker
    return hook and hook(ui, def.part) or nil
end

local function BindMove(mod, model)
    if not mod.adapter.MovePart then return end
    function model.CanDrag(_, def)
        local check = mod.adapter.CanDragPart
        return not check or check(def.part, Scope(mod) or "all") == true
    end
    function model.MovePart(_, fromDef, toDef)
        return mod.adapter.MovePart(fromDef.part, toDef.part, Scope(mod) or "all")
    end
end

local function BindSelection(mod, model)
    -- The row of the part the inspector shows: the element selected in the preview
    -- (adapter.CurrentPart), else a part picked without one; nil for the global part.
    function model.Current(ui)
        local part = mod.inspector.Part(ui)
        local key = part and part.key
        for _, def in ipairs(model.LIST) do if def.key == key then return def end end
    end
    model.ToggleSelection = mod.adapter.ToggleSelection
    model.IsMarked = mod.adapter.IsMarked
    model.SelectionHelp = mod.adapter.SelectionHelp
    function model.Inspect(_, def, show) return mod.nav.SelectPart(def.key, { show = show, view = show }) end
    -- A preview with a group: the list's Shift-click joins its element (Menu/PreviewGroup.lua).
    local groupHandle = mod.adapter.GroupHandle
    if groupHandle then P.PreviewGroup.List(model, groupHandle) end
end

-- From the inspector the preview's marks are hidden; a list row is not the inspector (as a list pick, EditorNav).
local function ShowPreviewMarks(ui)
    local inspector = ui.inspector
    if ui.previewColumn and inspector and not (inspector:IsVisible() and inspector:IsMouseOver()) then
        P.PreviewInteraction.SetHighlightSuppressed(ui.previewColumn, false)
    end
end

-- Only index edited keys. Composite stores own their change tracking and
-- provide ResetValues, so use their registered keys and the same Changed check as Reset.
local function ListChanges(mod, model)
    local scope = Scope(mod) or "all"
    local state = P.catalog[mod.id] and P.S.ModuleState(mod.id)
    local keys = mod.rows.ResetValues and mod.index.owner or state and state.edited
    if type(keys) ~= "table" or not next(keys) then model.changeMap, model.changeSource = nil, nil return end
    if model.changeMap and model.changeRevision == P.dataRevision and model.changeScope == scope
        and model.changeSource == keys and model.changeIndex == mod.index then return model.changeMap end
    local changes, registry = {}, mod.registry
    for key in pairs(keys) do
        local record, bits = registry.Setting(key)
        if record and registry.HasScope(bits, scope) and not registry.Dropped(key) and mod.rows.Changed(key) then
            local part = registry.HomeOf(key)
            local target = part
            if part and mod.homes then target = select(2, mod.homes.Place(part, key)) end
            if target then
                local list = changes[target] or {}
                changes[target], list[#list + 1] = list, key
            end
        end
    end
    for _, list in pairs(changes) do table.sort(list) end
    model.changeMap, model.changeRevision, model.changeScope = changes, P.dataRevision, scope
    model.changeSource, model.changeIndex = keys, mod.index
    return changes
end

local function Model(mod)
    local model = { GROUPS = ListGroups(mod), LIST = ListDefs(mod), FOLD_STATE = "MSUF_Suite_EditorParts_" .. mod.id,
        SEARCH = mod.search.List(), GROUP_BUTTONS = mod.adapter.groupButtons,
        OPTIONS = { switches = true, global = true, dimOff = true, filter = true, indent = true, keyboard = true,
            fold = true, noEye = true } }
    -- The pinned row has the module's own switch when the global part has one (the inspector has none).
    local global = Global(mod)
    model.GLOBAL = { key = global.key, part = global, label = global.label, presence = mod.registry.HasAnyPresence(global) }
    -- adapter.Listed(part, scope) == false keeps a part out of the list (search still finds it).
    function model.Applies(_, def)
        local scope = Scope(mod) or "all"
        local listed = mod.adapter.Listed
        return mod.registry.HasScope(def.part.applies, scope) and not (listed and listed(def.part, scope) == false)
    end
    function model.Presence(_, def) return Presence(mod, def) end
    -- key, on, rule: Presence's values when the parts list just read them (a nil key reads them here).
    function model.On(ui, def, key, on)
        if key == nil then key, on = Presence(mod, def) end
        if key and not on then return false, key end
        local blocker = Blocker(mod, ui, def)
        if blocker then return false, blocker end
        return true
    end
    function model.Blocker(ui, def) return Blocker(mod, ui, def) end
    function model.Locked(_, def, key, _, rule)
        if key == nil then key, _, rule = Presence(mod, def) end
        if not key then return nil end
        if P.Combat() then return true end
        -- A switch without a catalog rule (a module store) is held only by combat.
        if not rule then return nil end
        local enabled, reason = P.RuleEnabled(mod.id, rule, nil, true)
        if enabled then return nil end
        return reason or true
    end
    BindSelection(mod, model)
    function model.Control(def) return def.locked and "lock" or def.presence and "switch" or nil end
    function model.SetPresence(ui, def, on)
        if mod.rows.SetPresence(def.part, Scope(mod), on) == false then return false end
        ui:Paint()
        return true
    end
    function model.ReasonText(reason)
        local hook = mod.adapter.ReasonText
        if hook then return hook(reason) end
        local rule = type(reason) == "string" and mod.rows.Rule(reason)
        return rule and Tr("Off because: %s"):format(Tr(rule.label)) or nil
    end
    function model.SelectGlobal() return mod.nav.SelectPart(Global(mod).key, { view = true }) end
    function model.Hover(ui, def, entering)
        local hover = mod.adapter.Hover
        if not hover then return end
        if entering then ShowPreviewMarks(ui) end
        hover(ui, def.key, entering)
    end
    BindMove(mod, model)
    function model.Enter(ui) mod.inspector.Focus(ui) end
    -- The part's name on the shown scope (adapter.PartLabel), read on every list layout.
    function model.Label(def)
        if not def.part then return def.label end
        return mod.registry.Label(def.part, Scope(mod) or "all") or def.label
    end
    function model.OpenLayer(_, key) return mod.nav.SelectPart(key, { tab = "all" }) end
    -- A right click opens All settings: more than a left click only on a part with Basics | All settings tabs.
    function model.RightClickDiffers(ui, def) return mod.inspector.Split(ui, def.part) end
    function model.Register() end
    -- A homes page lists its homes (EditorHomesList.lua) around this parts model.
    local homes = P.EditorHomes.Of(mod)
    local result = homes and homes.ListModel(model) or model
    function result.Changes() return ListChanges(mod, result) end
    function result.ChangeHelp(keys) return P.EditorTopBar.ChangeHelp(mod, keys) end
    return result
end

local function ListTexts(mod)
    return { title = "Parts", rowHelp = "Right-click opens the full list.", global = Global(mod).label, shortGlobal = mod.adapter.shortGlobalLabel,
        presenceTitle = "On", presenceHelp = "Turning it off keeps its settings.",
        filterAll = { "All parts", "Lists every part, including the ones that are off." },
        filterOn = { "Parts that are on", "Lists only the parts that are on." } }
end

------------------------------------------------------------------ columns
-- On preview pages, shrink the inspector from 432 to 320 menu units before narrowing the list from
-- 240 to 160. Then the gaps shrink to four units. The preview target is 420 physical pixels.
-- Without a preview the inspector takes the remaining width. Column steps let cached panels reuse a width.
-- Returns { list, inspector, preview, previewX, inspectorX } (px; X: left edges in the body).
local Layout, AnchorPreviewColumn, ScrollPreview
if shared and shared.LayoutButton then
    -- Core 8 owns layout, preview scrolling and preferences. Suite keeps its registry and row adapters.
    function Shell.Columns(width, preview, gap, frame)
        return shared.Columns(width, preview, gap, frame, true, layoutButton ~= nil)
    end
    Shell.PlaceList, Shell.PreviewHeight = shared.PlaceList, shared.PreviewHeight
    Layout, AnchorPreviewColumn, ScrollPreview = shared.Layout, shared.AnchorPreviewColumn, shared.ScrollPreview
else
-- Standalone fallback for older hosts.
local function Measure(list, inspector, preview, gap)
    local previewX = list + gap
    return { list = list, inspector = inspector, preview = preview, previewX = previewX,
        inspectorX = preview > 0 and previewX + preview + gap or previewX }
end

local function Plain(width, gap)
    local list = width >= 1000 and LIST_WIDTH or LIST_NARROW
    local inspector = width - list - gap
    if inspector < INSPECTOR_NARROW then
        list = math.max(LIST_MIN, math.min(LIST_WIDTH, width - gap - INSPECTOR_NARROW))
        inspector = math.max(INSPECTOR_MIN, width - list - gap)
    end
    return Measure(list, inspector, 0, gap)
end

local COLUMN_STEPS = { { LIST_WIDTH, INSPECTOR_WIDE }, { LIST_WIDTH, INSPECTOR_NARROW }, { LIST_WIDTH, 360 },
    { LIST_NARROW, 360 }, { LIST_WIDTH, INSPECTOR_MIN }, { LIST_NARROW, INSPECTOR_MIN }, { LIST_MIN, INSPECTOR_MIN } }
local PREVIEW_COMFORT = 600

function Shell.Columns(width, hasPreview, gap, frame)
    gap = gap or GAP
    if not hasPreview then return Plain(width, gap) end
    local minimum = P.EditorPreviewUnits(frame)
    local room = width - 2 * gap
    -- Prefer keeping a comfortable 600px preview before growing inspector/list past 360/200 (matching 8.0).
    for _, step in ipairs(COLUMN_STEPS) do
        local preview = room - step[1] - step[2]
        if preview >= PREVIEW_COMFORT then return Measure(step[1], step[2], preview, gap) end
    end
    for _, step in ipairs(COLUMN_STEPS) do
        local preview = room - step[1] - step[2]
        if preview >= minimum then return Measure(step[1], step[2], preview, gap) end
    end
    local available = width - LIST_MIN - INSPECTOR_MIN
    gap = math.max(4, math.min(gap, math.floor((available - minimum) / 2)))
    return Measure(LIST_MIN, INSPECTOR_MIN, math.max(1, available - 2 * gap), gap)
end

------------------------------------------------------------------ the parts list
-- The list stands beside the preview at every width. The editor places it on every layout; a page that
-- lays out its own columns (Nameplates) calls this with its own bottom gap, and hides the list itself
-- while it shows no parts.
function Shell.PlaceList(ui, columns, bottom)
    local panel, body = ui.elementPanel, ui.body
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    panel:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, bottom)
    panel:SetWidth(columns.list)
    panel:Show()
end

-- The page's frame in the column: the column's width, its height or the declared content height
-- (Shell.PreviewHeight), whichever is taller; a taller one clips to the column and scrolls (the
-- mouse wheel, only then: a preview that fits leaves the wheel to the menu).
local function FitPreview(ui)
    local column, columns = ui.previewColumn, ui.columns
    local frame = ui.preview and ui.preview.frame
    if not (column and frame and columns) then return end
    local visible = math.max(0, columns.visible or 0)
    local height = math.max(visible, ui.previewContentHeight or 0)
    local overflow = height > visible
    ui.previewOffset = overflow and math.max(0, math.min(height - visible, ui.previewOffset or 0)) or 0
    -- Narrower than MIN_PREVIEW (the narrowest windows) the column clips too: a sample wider than
    -- its column never overlaps the inspector or the list.
    column:SetClipsChildren(overflow or columns.preview < MIN_PREVIEW)
    column:EnableMouseWheel(overflow)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", column, "TOPLEFT", 0, ui.previewOffset)
    frame:SetSize(columns.preview, height)
    P.BasicsPanel.Thumb(column, column, height, ui.previewOffset)
end

-- A preview taller than its column (Skinning: a vertical micro bar and a toast) declares its
-- content height; the column then scrolls it. nil or 0: the content fits the column again.
function Shell.PreviewHeight(ui, height)
    height = math.floor((tonumber(height) or 0) + 0.5)
    if not ui or ui.previewContentHeight == height then return end
    ui.previewContentHeight = height
    FitPreview(ui)
end

function ScrollPreview(ui, delta)
    ui.previewOffset = (ui.previewOffset or 0) - delta * WHEEL_STEP
    FitPreview(ui)
end

function AnchorPreviewColumn(ui, columns)
    local column = ui.previewColumn
    column:ClearAllPoints()
    column:SetPoint("TOPLEFT", ui.body, "TOPLEFT", columns.previewX, 0)
    column:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", columns.previewX, columns.stacked and ui.laidHeight - columns.visible or 0)
    column:SetWidth(columns.preview)
end

local function PlacePreview(ui, columns, height)
    if not (ui.previewColumn and ui.preview) then return end
    columns.visible = columns.visible or height
    AnchorPreviewColumn(ui, columns)
    FitPreview(ui)
end

function Layout(ui)
    ui.laidWidth, ui.laidHeight = ui.body:GetWidth(), ui.body:GetHeight()
    local width = math.floor(ui.laidWidth or 0)
    -- Laid out by size (the body's OnSizeChanged; ui:Layout() after a resize).
    if width < 200 then return end
    local columns = Shell.Columns(width, ui.preview ~= nil, nil, ui.body)
    if ui.noStack == false and ui.preview then
        columns = Plain(width, GAP)
        columns.preview, columns.stacked, columns.visible = columns.inspector, true, math.floor(ui.laidHeight * 0.4)
    end
    ui.columns = columns
    Shell.PlaceList(ui, columns, 0)
    local inspector = ui.inspector
    inspector:ClearAllPoints()
    local top = columns.stacked and columns.visible + GAP or 0
    inspector:SetPoint("TOPLEFT", ui.body, "TOPLEFT", columns.inspectorX, -top)
    inspector:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", columns.inspectorX, 0)
    inspector:SetWidth(columns.inspector)
    PlacePreview(ui, columns, math.floor(ui.laidHeight or 0))
    ui:Paint()
end

end
Shell.Layout = Layout

-- Menu2 detaches a retired page wrapper. Its queued size events can still arrive after a replacement
-- has claimed the same module. Hidden wrappers which are still attached can lay out before display.
function Shell.PageAttached(ui)
    local wrapper = ui.ctx.wrapper
    return not wrapper or wrapper:GetParent() ~= nil
end

------------------------------------------------------------------ the shell
local function NewUi(mod, ctx, body)
    local ui = { ctx = ctx, body = body, mod = mod, layerButtons = {}, scope = Scope(mod),
        editorHost = P, noStack = true, previewThumb = P.BasicsPanel.Thumb }
    function ui:Paint()
        if self.elementPanel:IsShown() then P.ElementList.Layout(self.elementPanel) end
        mod.inspector.Refresh(self)
    end
    function ui:RefreshSelection() self:Paint() end
    function ui:Layout() Shell.Layout(self) end
    function ui:LayerOn() return true end
    function ui:LayerActive() return true end
    return ui
end

-- A part picked without an element (ui.inspectedKey) that the new scope does
-- not hold gives way to the global part (after the module's OnScope).
local function DropInspected(mod, ui, scope)
    local part = ui and ui.inspectedKey and mod.registry.Part(ui.inspectedKey)
    if part and not mod.registry.HasScope(part.applies, scope) then ui.inspectedKey = nil end
end

-- The part the inspector keeps on the new scope stays selected in its preview.
local function SelectInspected(mod, ui)
    local select, part = mod.adapter.Select, ui and ui.inspectedKey and mod.registry.Part(ui.inspectedKey)
    if select and part then select(ui, part, true) end
end

local function SetScope(mod, ui, scope)
    if mod.scope == scope then return end
    mod.overlay.LeaveScope(scope)
    local restore = ui and mod.adapter.FramePlace and mod.adapter.FramePlace(ui, mod.scope, scope)
    mod.scope = scope
    if ui then ui.scope = scope end
    local onScope = mod.adapter.OnScope
    if onScope then onScope(scope) end
    DropInspected(mod, ui, scope)
    SelectInspected(mod, ui)
    -- A new scope shows the whole object again (8.0's editors release a part's zoom on a scope change).
    local focus = ui and mod.adapter.Focus
    if focus then focus(ui, nil) end
    if ui and ui.selector then ui.selector:Refresh() end
    if ui and ui.elementPanel then ui:Paint() end
    if restore and ui.inspector and ui.inspector.allHolder then P.BasicsPanel.Scroll(ui.inspector.allHolder, restore) end
end

local function Header(ctx, builder, mod, spec, ui)
    local values, labels = {}, mod.spec.scopeLabels
    local dynamicLabels = labels and type(labels) ~= "table"
    -- spec.scopeTabs = false: the module draws its own scope picker (Cooldown manager's bar strip).
    if mod.spec.scopes and mod.spec.scopeTabs ~= false then
        for _, scope in ipairs(mod.registry.Scopes()) do
            local label = dynamicLabels and labels(scope) or labels and labels[scope] or scope
            values[#values + 1] = { value = scope, text = Tr(label) }
        end
        mod.scope = mod.scope or values[1] and values[1].value
    end
    return P.EditorTopBar.Header(ctx, builder, mod, { ui = ui, values = values, title = spec.title,
        oneRow = spec.oneRow, compact = spec.compactScopesAbove and #values > spec.compactScopesAbove,
        get = function() return Scope(mod) end, set = function(scope) SetScope(mod, ui, scope) end,
        getLabel = dynamicLabels and labels or nil,
        renameScope = mod.adapter.RenameScope, canRenameScope = mod.adapter.CanRenameScope,
        meta = P.Meta(mod.page, mod.id, "view.scope", "ephemeral"),
        room = spec.room or spec.actions and function(width) return math.min(360, math.floor(width * 0.4)) end,
        actions = spec.actions })
end

------------------------------------------------------------------ page height
-- The editor fills the page: its section is as tall as the scrolling area under the fixed head, so no part
-- of it hangs below the window and no room stays empty below 640 px. A host without the fixed head keeps
-- spec.height (the head then scrolls in the page's flow).
local function FitPage(ctx, ui, builder, section)
    local scroll = M.scrollFrame
    local visible = scroll and math.floor(scroll:GetHeight() or 0) or 0
    if visible <= 0 or not ui.head then return end
    local height = math.max(EDITOR_MIN_HEIGHT, visible - PAGE_BOTTOM)
    if ui.stackPreview and ui.columns and ui.columns.stacked then height = height + ui.columns.visible + GAP end
    local old = section:GetHeight() or 0
    if math.floor(old + 0.5) == height then return end
    section:SetHeight(height)
    -- The flow below the section and the page's scroll height follow (the builder's own FinishSection step).
    builder.y = builder.y - (height - old)
    if ctx.SetContentHeight then ctx:SetContentHeight(math.abs(builder.y) + 28) end
end

-- The fixed head can change the scrolling area after the page was built (tabs that wrap, the header
-- settling when the page opens): one hook on the shared scroll frame fits the shown page again; a page
-- built anew replaces its own entry.
local fitters, scrollHooked = {}, false
local function WatchScroll()
    local scroll = M.scrollFrame
    if scrollHooked or not scroll then return end
    scrollHooked = true
    scroll:HookScript("OnSizeChanged", function()
        if M.frame and M.frame._msuf2WindowLayoutAnim then return end
        for _, fit in pairs(fitters) do fit() end
    end)
end

local function FillPage(ctx, ui, builder, section, module)
    local function Fit() FitPage(ctx, ui, builder, section) end
    ui.fitPage = Fit
    local function FitShown() if section:IsVisible() then Fit() end end
    Fit()
    if ctx.AddResizeCallback then ctx:AddResizeCallback(Fit) end
    -- Maximize builds a second copy of the page and Restore shows the first again: the copy on screen fits.
    section:HookScript("OnShow", function()
        fitters[module] = FitShown
        Fit()
    end)
    fitters[module] = FitShown
    WatchScroll()
end

-- The same for the editor: the copy on screen is the one the parts list, the inspector and the search drive.
local function AttachShown(mod, ctx, ui, frame)
    mod.nav.AttachPage(ctx, ui)
    if layoutButton then
        frame:HookScript("OnHide", function() Shell.ResetLayoutMotion(ui) end)
    end
    frame:HookScript("OnShow", function()
        mod.nav.ui = ui
        if shared and shared.RestoreLayout then shared.RestoreLayout(ui) end
    end)
end

Shell.FillPage = FillPage

local function BuildPreviewColumn(ctx, ui, body, spec)
    local column = PixelLayoutRegion(CreateFrame("Frame", nil, body))
    ui.previewColumn = column
    local width = math.floor(body:GetWidth() or 0)
    if width >= 200 then
        AnchorPreviewColumn(ui, Shell.Columns(width, true, nil, body))
    else
        column:SetAllPoints(body)
    end
    column:SetScript("OnMouseWheel", function(_, delta) ScrollPreview(ui, delta) end)
    column:EnableMouse(true)
    ui.preview = spec.preview(ui, column)
    column:SetShown(ui.preview ~= nil)

end

local workspace = shared and shared.Mount and {
    header = Header, thumb = P.BasicsPanel.Thumb, expandedLayout = layoutButton ~= nil,
    list = function(body, ui, mod) P.ElementList.Build(body, ui, Model(mod), ListTexts(mod)) end,
}
local function LegacyMount(ctx, mod, spec)
    local ui = NewUi(mod, ctx, nil)
    local body = spec.body
    if not body then
        local builder = spec.builder or P.W.PageBuilder(ctx)
        Header(ctx, builder, mod, spec, ui)
        local section = builder:Section(Tr(spec.title or "Settings"), spec.height or 640)
        if section.title then section.title:Hide() end
        body = PixelLayoutRegion(CreateFrame("Frame", nil, section))
        body:SetPoint("TOPLEFT", section, "TOPLEFT", 12, -8)
        body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", -12, 8)
        FillPage(ctx, ui, builder, section, spec.module)
    end
    ui.body = body
    P.ElementList.Build(body, ui, Model(mod), ListTexts(mod))
    mod.inspector.Build(ui)
    if type(spec.preview) == "function" then BuildPreviewColumn(ctx, ui, body, spec) end
    return ui
end

-- The host can keep a wider page canvas during zoom or a retained resize.
-- Measure these editors against the visible scroll area, including the sticky head.
function Shell.FitViewport(ui, minimum, header, inset)
    header = header or ui
    local ctx, body, head, builder = ui.ctx, ui.body, header.head, header.builder
    if not (head and M.scrollFrame) then return end
    local section = body:GetParent()
    body.minPreviewUnits = minimum
    local function Fit()
        if not body:IsVisible() or P.Combat() or not Shell.PageAttached(ui) or ui.fittingWidth then return end
        local visible = M.scrollFrame:GetWidth()
        if visible < 480 then return end
        ui.fittingWidth = true
        local width = math.floor(visible - 2 * builder.x)
        local stack = Shell.Columns(width - (inset or 24), true, nil, body).preview < minimum
        local changed = (ui.stackPreview == true) ~= stack
        ui.stackPreview = stack
        -- Sticky reactivation restores the recorded width on every header height change.
        if header.stickyHeader then header.stickyHeader.originalWidth = width end
        -- The pinned preview is a second sticky section. Its size hook reactivates both records.
        -- Store both widths before resizing either frame so the host cannot undo this fit.
        local fixed = ui.expander and ui.expander.fixedHeaderRecord
        if fixed and fixed.section == section then fixed.originalWidth = width end
        if head:GetWidth() ~= width then head:SetWidth(width) end
        if section:GetWidth() ~= width then section:SetWidth(width) end
        if header.fitHeader then header.fitHeader() end
        if changed then ui:Layout() end
        ui.fittingWidth = nil
    end
    ui.fitViewport = Fit
    -- An editor with a deferred resize pass fits the width from that pass.
    -- The entry refresh below can still fit immediately after the wrapper shows.
    local resize = ui.requestResize or Fit
    local function Shown()
        fitters[ctx.key .. ".width"] = resize
        resize()
    end
    body:HookScript("OnShow", Shown)
    section:HookScript("OnSizeChanged", resize)
    head:HookScript("OnSizeChanged", resize)
    if ctx.AddResizeCallback and not ui.requestResize then ctx:AddResizeCallback(Fit) end
    M.TrackRefresh(ctx, Fit)
    WatchScroll()
    Shown()
end

function Shell.StackedColumns(body, width, height)
    local c = Shell.Columns(math.floor(width), false, GAP, body)
    if width >= LIST_WIDTH + GAP + INSPECTOR_NARROW then
        c.list, c.inspector = LIST_WIDTH, math.floor(width) - LIST_WIDTH - GAP
        if c.inspectorX == 0 then c.listX = c.inspector + GAP else c.inspectorX = c.list + GAP end
    end
    c.gap, c.stacked, c.previewX, c.preview, c.visible = GAP, true, 0, math.floor(width), height
    return c
end

-- HUD tabs share their page section and header. Only the visible editor sets its height.
local function StackLayout(ui, page)
    local body, section = ui.body, page.body:GetParent()
    function ui:Layout()
        if not page.stackPreview then
            if self.columns and self.columns.stacked then FitPage(page.ctx, page, page.builder, section) end
            return Layout(self)
        end
        if not body:IsVisible() or P.Combat() then return end
        local width, height = body:GetWidth(), body:GetHeight()
        if width < 200 or not height or height <= 0 then return end
        self.laidWidth, self.laidHeight = width, height
        Shell.ResetLayoutMotion(self)
        local c = Shell.StackedColumns(body, width, math.max(self.compactHeight or 300, self.previewContentHeight or 0))
        self.columns, page.columns = c, c
        local bottom = c.visible + GAP
        Shell.PlaceList(self, c, bottom)
        local inspector = self.inspector
        inspector:ClearAllPoints()
        inspector:SetPoint("TOPLEFT", body, "TOPLEFT", c.inspectorX, 0)
        inspector:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", c.inspectorX, bottom)
        inspector:SetWidth(c.inspector)
        local column = self.previewColumn
        column:ClearAllPoints()
        column:SetPoint("TOPLEFT", body, "TOPLEFT", 0, c.visible - height)
        column:SetSize(c.preview, c.visible)
        ScrollPreview(self, 0)
        FitPage(page.ctx, page, page.builder, section)
        self:Paint()
    end
end

-- Builds the editor of a module page (see the top of this file).
function Shell.Attach(ctx, spec)
    local mod = Shell.Ensure(P.EditorRegistry.Module(spec.module))
    Merge(mod, spec.adapter)
    if spec.ui then
        AttachShown(mod, ctx, spec.ui, spec.ui.body)
        return spec.ui
    end
    if not mod.adapter.SetScope then mod.adapter.SetScope = function(scope) SetScope(mod, mod.nav.ui, scope) end end
    local ui = workspace and shared.Mount(P, ctx, mod, spec, workspace) or LegacyMount(ctx, mod, spec)
    local body, column = ui.body, ui.previewColumn
    if ui.preview then
        P.PreviewInteraction.AttachHighlightAutoHide(ctx, column, ui.inspector, {
            surfaces = { ui.preview.frame, ui.preview.viewport, ui.preview.canvas, ui.preview.stage,
                ui.preview.body, ui.preview.backdrop },
        })
    end
    AttachShown(mod, ctx, ui, body)
    -- Menu2 runs a page's refreshers once right after building it (SelectPage); the build's Layout below has
    -- laid the list out by then, so that run skips. A refresher run at once (no build in progress) never skips.
    local skipFirst
    M.TrackRefresh(ctx, function()
        local skip = skipFirst
        skipFirst = false
        if not skip and ui.elementPanel:IsVisible() then P.ElementList.Layout(ui.elementPanel) end
    end)
    -- A layout may change the height of the section that anchors this body.
    -- Let pages with their own resize pass coalesce both notifications.
    local request = spec.requestResize
    if request then ui.requestResize = function() request(ui) end end
    body:SetScript("OnSizeChanged", ui.requestResize or function()
        if not Shell.PageAttached(ui) then return end
        if M.frame and M.frame._msuf2WindowLayoutAnim then return end
        -- The size the last Layout used (the build's own): the list stands, the inspector (cleared on show) repaints as Paint would.
        if body:GetWidth() == ui.laidWidth and body:GetHeight() == ui.laidHeight then
            if ui.laidWidth >= 200 then mod.inspector.Refresh(ui) end
            return
        end
        ui:Layout()
    end)
    if ctx.AddResizeCallback then
        ctx:AddResizeCallback(ui.requestResize or function()
            if not Shell.PageAttached(ui) or (M.frame and M.frame._msuf2WindowLayoutAnim) then return end
            if body:GetWidth() ~= ui.laidWidth or body:GetHeight() ~= ui.laidHeight then ui:Layout() end
        end)
    end
    if ui.preview and M.scrollFrame then
        if spec.previewPage then
            StackLayout(ui, spec.previewPage)
        elseif spec.previewMinimum and ui.head then
            ui.compactHeight = spec.compactHeight or ui.compactHeight
            StackLayout(ui, ui)
            Shell.FitViewport(ui, spec.previewMinimum)
        end
    end
    ui:Layout()
    if skipFirst == nil and ui.elementPanel.contentHeight then skipFirst = true end
    ui.building = nil
    return ui
end
