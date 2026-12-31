local _, P = ...
-- Navigation of an editor page: every jump to a setting, an old section id
-- or a part goes through here.
--   Reveal(settingKey, opts)  switches the scope (opts.kind first), selects the
--     part, opens All settings and the group, scrolls the control into view,
--     flashes it and focuses it (opts.quiet: no flash). A setting the preview
--     edits (X/Y, size, layer) has no row: its element is selected in the
--     preview, on that setting's exact field (SelectInPreview).
--   RevealSection(sectionId)   <prefix><part>_<group>, an old section id
--     (registry legacy), <prefix>preview_<scope>, <prefix>status_offset_<key>.
--   SelectPart(partKey, opts)  opts.tab "basics" | "all", opts.kind, opts.group;
--     the part's element is selected in the preview (brought into the sample
--     when it hides it) unless opts.show == false: a list click, a breadcrumb,
--     a search hit and a link all select it there (owner, 2026-12-01). With
--     opts.view (a list pick, a search hit) the preview's view comes onto the part
--     (adapter.Focus; P.PreviewToolbar.FocusPart); a pick in the preview has none.
--     Without opts.kind a part the current scope lacks opens on one that holds
--     it (adapter.ScopeFor(part), else the first such scope).
--   SelectInPreview(part, key)  the part's element in the preview, focused on
--     that setting's exact field (adapter.SelectInPreview(partKey, key, ui));
--     on a page with P.PreviewFields it also focuses and flashes that field.
--   A color (catalog rule or registry flag color) lands on the part's :::; a
--   setting with registry topBar = "<ui field>" flashes that top-bar widget; a
--   part's own switch (no row: the parts list has it) flashes its switch there,
--   a checklist item's switch its checkbox in the parent's inspector.
--   Current() -> scope, partKey, tab.   SearchTarget(rule) -> sectionId, title, exact.
--   AttachPage(ctx, ui)  the editor and the page's missing-section resolver.
-- The panels build on demand inside these calls, so search and links land on
-- a cold page too. P.EditorNav.New(mod) returns mod.nav (P.NameplatesNav).
-- Module hooks (mod.adapter, optional): Select(ui, part, show) -> true when the
-- module selected it (an element of its preview), Expand(ui) (open a folded
-- editor), SetScope(scope) (the top bar's scope), Nav() (the navigation the
-- search opens through; contracts replace it), Focus(ui, part) (the view onto
-- the part, nil: the whole object; also on a new scope).
local M, HM = P.M, P.HM
-- Older hosts remember whole pages. Only a host with editor history can
-- restore shared settings separately from the overview on the same tab.
local EditorNav = { tracksSteps = HM.PageNavigation and true or false }
P.EditorNav = EditorNav
local Impl = {}

local function Scope(mod) return P.EditorRegistry.Scope(mod) end
local function GlobalPart(mod) return mod.registry.Part(mod.spec.global or "") or mod.registry.Parts()[1] end

-- The editor, building the page first when it has not been built.
function Impl.Ui(mod, build)
    local ui = mod.nav.ui
    if ui or not build or P.Combat() then return ui end
    M.SelectPage(mod.page)
    return mod.nav.ui
end

local function Expand(mod, ui)
    local hook = mod.adapter.Expand
    if hook then hook(ui) end
end

-- The scope a setting shows on: the wanted one, else the current one, else
-- the first scope it has.
local function TargetKind(mod, key, wanted)
    local registry = mod.registry
    local _, bits = registry.Setting(key)
    if wanted and registry.HasScope(bits, wanted) then return wanted end
    local current = Scope(mod)
    if current and registry.HasScope(bits, current) then return current end
    for _, kind in ipairs(registry.Scopes()) do
        if registry.HasScope(bits, kind) then return kind end
    end
end

local function SwitchKind(mod, kind)
    local hook = mod.adapter.SetScope
    if kind and hook and kind ~= Scope(mod) and mod.spec.scopes then hook(kind) end
end

-- The scope a part opens on without a wanted one: none (stay) while the
-- current scope holds it, else the module's choice, else the first that does.
local function PartKind(mod, part, wanted)
    local registry, current = mod.registry, Scope(mod)
    if wanted or not mod.spec.scopes or current == nil or registry.HasScope(part.applies, current) then return wanted end
    local hook = mod.adapter.ScopeFor
    local own = hook and hook(part)
    if own and registry.HasScope(part.applies, own) then return own end
    for _, kind in ipairs(registry.Scopes()) do
        if registry.HasScope(part.applies, kind) then return kind end
    end
end

function Impl.Current(mod)
    local ui = mod.nav.ui
    local part = ui and mod.inspector.Part(ui)
    return Scope(mod), part and part.key or GlobalPart(mod).key, ui and mod.inspector.Tab(ui, part) or "basics"
end

-- Selects a part in the editor (nil: the global part) and shows its tab in
-- the inspector (no tab: the one remembered for the part, Basics at first).
function Impl.SelectPart(mod, partKey, opts)
    opts = opts or {}
    local part = mod.registry.Part(partKey or GlobalPart(mod).key)
    local ui = mod.nav.Ui(true)
    if not (ui and part) or P.Combat() then return false end
    SwitchKind(mod, PartKind(mod, part, opts.kind))
    -- A homes page: the part's own home (a reveal may show another, EditorAllSettings), on its page tab.
    -- homePick: a pick through here (list, link, search), not a click in the preview (EditorAllSettings Show).
    ui.homeShown, ui.homeShownFor, ui.homePick = opts.listHome, opts.listHome and part, part
    P.EditorHomesList.ShowTab(mod, ui, part, opts.listHome)
    Expand(mod, ui)
    local open = mod.overlay.Current()
    if open and open.part ~= part then mod.overlay.Close() end
    local previewHost = ui.previewColumn or ui.canvas
    local interaction = P.PreviewInteraction
    local overInspector = ui.inspector and ui.inspector.IsVisible and ui.inspector:IsVisible()
        and ui.inspector.IsMouseOver and ui.inspector:IsMouseOver()
    if previewHost and not overInspector then
        interaction.SetHighlightSuppressed(previewHost, false)
    end
    local select = mod.adapter.Select
    if not (select and select(ui, part, opts.show ~= false)) then
        -- The global part, or a part without an element of its own: the
        -- inspector reads it from inspectedKey.
        ui.inspectedKey = part ~= GlobalPart(mod) and part.key or nil
        ui:RefreshSelection()
    end
    mod.inspector.ShowTab(ui, opts.tab)
    if opts.group then mod.allSettings.RevealGroup(ui, opts.group) end
    local focus = opts.view and mod.adapter.Focus
    if focus then focus(ui, part ~= GlobalPart(mod) and part or nil) end
    return true
end

-- The first active key names the switch, which can also write other keys of the same part.
local function Carries(mod, part, key, bound)
    if not bound then return false end
    if key == bound then return true end
    local keys = mod.rows.Presence(part, Scope(mod))
    if keys[1] ~= bound then return false end
    for i = 2, #keys do if keys[i] == key then return true end end
    return false
end

-- Homes have flat lists, even for the global part. Only clear a query hiding the requested
-- switch. Dimmed homes and rows without a binding cannot supply it.
local function HomeSwitch(mod, ui, part, key)
    local panel, list = ui.elementPanel, P.ElementList
    if not (panel and panel:IsVisible()) then return end
    if not panel.rowByKey[part.key] and list.BuildRest(panel) then list.Layout(panel) end
    local row, model = panel.rowByKey[part.key], panel.model
    if not (row and row.switch and model.Applies(ui, row.def)) then return end
    if not Carries(mod, part, key, model.Presence(ui, row.def)) then return end
    if panel.query and not row:IsShown() then list.ClearSearch(panel) end
    if not row.switch:IsVisible() then return end
    list.EnsureVisible(panel, row)
    return row.switch
end

-- A hit whose control is not a row of the column: a color's ::: , a top-bar widget, a part's list switch. True when
-- it landed there.
local function Outside(mod, ui, part, key, record, opts)
    local registry = mod.registry
    -- A color (a catalog one, or a host color: flag color) has no row: the hit lands on the part's ::: (a homes page:
    -- on its section's :::, through Reveal below).
    local rule = record and not record.editor and mod.rows.Rule(key)
    local homes = P.EditorHomes.Of(mod)
    if (record and record.color or rule and rule.color) and not homes then
        local inspector = ui.inspector
        if inspector and inspector.part then P.EditorChips.Paint(mod, inspector, inspector.part, inspector.kind) end
        if not opts.quiet or opts.beacon then P.EditorChips.Flash(inspector, "colors", "warning") end
        return true
    end
    -- A setting whose one control is a top-bar widget (registry topBar / topBarSwitch) flashes it.
    local topWidget = record and (record.topBar and ui[record.topBar]
        or record.control == "topBarSwitch" and ui.enableSwitch)
    if topWidget then
        if opts.quiet and not opts.beacon then return true end
        -- The module switch stands on the page's All tab only (Menu/ModuleSwitch.lua). Its setting's scope opens that
        -- tab; a page with tabs that are no scopes (Buff Reminders) opens it through the switch spec's reveal.
        if topWidget == ui.enableSwitch and not topWidget:IsShown() then
            local switch = ui.actionSpec and ui.actionSpec.switch
            if switch and switch.reveal then switch.reveal() end
            if not topWidget:IsShown() then return false end
        end
        P.EditorChips.FlashWidget(topWidget, "warning")
        return true
    end
    -- A part's own switch has no row: its switch in the parts list flashes (an item's checkbox was marked by the selection).
    -- On a homes page only a home's own switch part and a picker tile keep the switch out of the column (an item
    -- that is one of them has no checkbox either).
    local home = homes and homes.HomeOf(part)
    local carried = home and (home.picker and not home.def.auraTabs or home.switch == part.key)
    if not (record and registry.SwitchOnly(record, key) and (not homes or carried)) then return false end
    local switch = home and not home.picker and not opts.sectionOnly and HomeSwitch(mod, ui, part, key)
    if switch then
        if not opts.quiet or opts.beacon then P.EditorChips.FlashWidget(switch, "warning") end
        return true
    end
    if registry.ItemOf(key) and not carried then
        if opts.beacon or not opts.quiet then mod.allSettings.Reveal(ui, key, { focus = false, beacon = opts.beacon }) end
    elseif not opts.quiet or opts.beacon then
        -- A picker tile carries its part's switch (the pick scrolled it into view); the parts list lists the home.
        local tile = home and home.picker and mod.allSettings.Tile(ui, part)
        if tile and tile.tick then P.EditorChips.FlashWidget(tile.tick, "warning") else mod.nav.FlashListSwitch(ui, part) end
    end
    return true
end

function Impl.Reveal(mod, key, opts, visited, sourcePart)
    opts = opts or {}
    local registry = mod.registry
    local part = registry.PartOf(key)
    if not part or registry.Dropped(key) or P.Combat() then return false end
    local ui = mod.nav.Ui(true)
    -- Resolve a stale tab before selecting it. A saved link can outlive a change of window count.
    local redirect = mod.adapter.RevealTarget
    if redirect then
        local target = redirect(key, opts)
        if target then
            key, part = target, registry.PartOf(target)
            if not part or registry.Dropped(target) then return false end
        end
    end
    local kind = TargetKind(mod, key, opts.kind)
    if not (ui and kind) then return false end
    SwitchKind(mod, kind)
    local record = registry.Setting(key)
    local blocker = record and record.showWhen and P.MergedRows.HiddenBy(mod.id, record, key, kind)
    if blocker and blocker ~= key and registry.PartOf(blocker) then
        visited = visited or {}
        if not visited[blocker] then
            visited[key] = true
            return Impl.Reveal(mod, blocker, opts, visited, part)
        end
    end
    -- Keep the requested part when its own panel also shows the prerequisite.
    if sourcePart and record and record.shared and registry.InPart(key, sourcePart) then part = sourcePart end
    local overlay = mod.overlay.Current()
    if overlay and (not record or record.editor ~= "overlay:" .. overlay.overlay) then mod.overlay.Close() end
    mod.nav.SelectPart(part.key, { tab = "all", view = true })
    if Outside(mod, ui, part, key, record, opts) then return true end
    -- Position and size live in the preview: the element, on the setting's exact field when the
    -- sample can show it; the hit has landed on its part either way.
    if record and (registry.PreviewEdited(record) or record.previewOnly) then
        mod.nav.SelectInPreview(part, key)
        -- A size with a second control in the inspector keeps the preview focus and reveals its slider.
        if record.slider then mod.allSettings.Reveal(ui, key, { quiet = true }) end
        -- A layer setting: MSUF's layer overview opens with that element selected.
        if registry.GeometryKind(record, key) == "layer" then P.EditorChips.RevealLayer(mod, ui) end
        return true
    end
    -- A listed hit lands on its owning part; on a homes page a part's own switch that no list row carries is a row
    -- of its home (Outside returned for the carried ones), revealed like every row.
    local switchRow = record and P.EditorHomes.Of(mod) and registry.SwitchOnly(record, key)
    if record and record.noControl and not switchRow then return record.hidden ~= true end
    local row, group = mod.allSettings.Reveal(ui, key, opts)
    if row and row.spec.overlay then return mod.overlay.Reveal(ui, key, Scope(mod), opts) ~= nil end
    -- A homes section's color or heading switch has no row: its heading's ::: or switch pulses (the section scrolled into view).
    if not row and group then
        local quiet = opts.quiet and not opts.beacon
        return P.EditorHomesList.FlashColor(group, key, quiet) or P.EditorHomesList.FlashSwitch(group, key, quiet)
    end
    return row ~= nil
end

-- The part's switch in the parts list pulses: the list scrolls to the row. False without a row (a part
-- the list leaves out).
function Impl.FlashListSwitch(mod, ui, part)
    local panel = ui.elementPanel
    local switch = panel and P.ElementList.RevealSwitch(panel, part.key, GlobalPart(mod))
    if not switch then return false end
    return P.EditorChips.FlashWidget(switch, "warning")
end

-- The part's element in the preview, focused on `key`'s exact field when given
-- (adapter.SelectInPreview), else as a list click selects it.
function Impl.SelectInPreview(mod, part, key)
    local ui = mod.nav.ui
    part = mod.registry.Part(part)
    if P.Combat() or not (ui and part) then return false end
    local hook = mod.adapter.SelectInPreview
    if hook then
        local landed = hook(part.key, key, ui) ~= false
        -- The exact fields under the preview (P.PreviewFields) focus and flash the key's field; X/Y stay in MSUF's bar.
        if landed and key then P.PreviewFields.Reveal(key) end
        return landed
    end
    return mod.nav.SelectPart(part.key) ~= false
end

local function ParseSection(mod, sectionId)
    local prefix = mod.prefix
    local id = sectionId:sub(1, #prefix) == prefix and sectionId:sub(#prefix + 1) or sectionId
    local partKey, groupId = id:match("^([^_]+)_([^_]+)$")
    local part = partKey and mod.registry.Part(partKey)
    local group = part and part.groupById[groupId]
    if group then return part, group end
end
function Impl.ParseSection(mod, sectionId) return ParseSection(mod, sectionId) end

-- An old section id names its scope first (friendlyBasics, enemyStyle).
local function SectionKind(mod, sectionId)
    if not mod.spec.scopes then return nil end
    -- A module whose scopes are not id prefixes names the scope itself (DataTexts: bar2_slot3 -> "bar2").
    local own = mod.spec.sectionScope and mod.spec.sectionScope(sectionId)
    if own then return own end
    local id = sectionId:gsub("^" .. mod.prefix, ""):gsub("^preview_", "")
    local scopes = {}
    for _, scope in ipairs(mod.registry.Scopes()) do scopes[#scopes + 1] = scope end
    table.sort(scopes, function(a, b) return #a > #b end)
    for _, kind in ipairs(scopes) do
        if id == kind or id:sub(1, #kind) == kind and id:sub(#kind + 1, #kind + 1):match("%u") then return kind end
    end
end

function Impl.RevealSection(mod, sectionId)
    if type(sectionId) ~= "string" or P.Combat() then return false end
    local key = sectionId:match("^" .. mod.prefix .. "status_offset_(.+)$")
    if key then return mod.nav.Reveal(key, { quiet = true }) end
    local part, group = ParseSection(mod, sectionId)
    local kind
    if not part then
        part, group = mod.registry.LegacySection(sectionId)
        kind = SectionKind(mod, sectionId)
    end
    if not part then return false end
    if kind and not mod.registry.HasScope(part.applies, kind) then kind = nil end
    return mod.nav.SelectPart(part.key, { tab = "all", kind = kind, group = group and group.id, view = true })
end

------------------------------------------------------------------ search targets
-- One section per part group, for search rows and the host's exact lookup.
-- A preview-edited setting has no exact control (its hit selects the element).
function Impl.SearchTarget(mod, rule)
    local key, registry = rule.key, mod.registry
    local part, group = registry.PartOf(key)
    if not part or registry.Dropped(key) then return mod.prefix .. "more", nil, false end
    local record = registry.Setting(key)
    local exact = not (record.noControl or record.previewOnly or record.color or registry.PreviewEdited(record)
        or registry.SwitchOnly(record, key))
    return registry.SectionId(part, group), part.label, exact
end

-- Section ids the page never builds: MSUF's search rows, old ids of saved
-- favourites and links, preview_<scope>, status_offset_<key>. The search host
-- reveals them (once per hit); the frame is the group that shows, the open
-- overlay, else the inspector.
local function ResolveMissing(mod, ui, sectionId)
    if P.Combat() or type(sectionId) ~= "string" then return nil end
    local handled, shownId = mod.searchHost.ResolveSection(sectionId)
    if not handled then return nil end
    if shownId == "view.more" then return ui.topActions.more end
    if mod.overlay.IsOpen() then return mod.overlay.frame end
    if mod.adapter.searchInColumn then return ui.body end
    local panel = mod.allSettings.Current(ui)
    local part, group = ParseSection(mod, shownId)
    if not part then part, group = mod.registry.LegacySection(shownId) end
    local shown = panel and group and panel.groups[group.id]
    return shown and shown.frame or ui.inspector
end

-- One history entry for the whole editor, including a header which can
-- switch between several editors (HUD). Keep widgets on the page only.
local function Editor(state)
    if not state.currentEditor then return state.ui, state.mod end
    local ui = state.currentEditor()
    return ui, ui and ui.mod
end

local function ShownHome(ui, part)
    if ui.homeShown and ui.homeShownFor == part then return ui.homeShown.key end
end

local function Capture(state)
    local ui, mod = Editor(state)
    local view = { area = state.getArea and state.getArea() }
    if not (mod and ui and ui.inspector) then return view end
    view.module, view.scope = mod.id, Scope(mod)
    local caption = view.scope and mod.search and mod.search.KindLabel(view.scope)
    if caption then view.scopeCaption = P.Tr(caption) end
    local looks = ui.lookPage
    local holder = ui.inspector.allHolder
    if looks and looks.OpenLooks and looks.active then
        view.looks, holder = true, looks.holder
    else
        local part = mod.inspector.Part(ui)
        view.part, view.tab = (ui.checklistItem or part).key, ui.inspector.tab or mod.inspector.Tab(ui, part)
        view.home = ShownHome(ui, part)
    end
    local offset = holder and holder.offset
    if P.Suite.IsSecret(offset) then return view end
    return view, offset
end

local function ChooseArea(state, area)
    if not (area and state.getArea) or area == state.getArea() then return true end
    for _, item in ipairs(state.areas) do
        if item.value == area then
            state.setArea(area)
            return state.getArea() == area
        end
    end
    return false
end

local function RestorePart(mod, ui, view)
    if not mod.registry.Part(view.part) then return end
    local part = mod.inspector.Part(ui)
    if Scope(mod) ~= view.scope or (ui.checklistItem or part).key ~= view.part or ui.inspector.tab ~= view.tab
        or ShownHome(ui, part) ~= view.home or ui.lookPage and ui.lookPage.active then
        if not mod.nav.SelectPart(view.part, { kind = view.scope, tab = view.tab, view = true }) then return end
    end
    local home = view.home and mod.homes and mod.homes.Index().byKey[view.home]
    if home then
        P.EditorHomesList.ShowTab(mod, ui, nil, home)
        ui.homeShown, ui.homeShownFor = home, mod.inspector.Part(ui)
        mod.inspector.Refresh(ui)
        if ui.elementPanel then P.ElementList.Layout(ui.elementPanel) end
    end
end

local function Restore(state, view, offset)
    -- Profiles and the number of bars/windows can change between visits.
    if state.validScope and not state.validScope(view.scope) then return end
    if not ChooseArea(state, view.area) then return end
    local ui, mod = Editor(state)
    if not (mod and ui and mod.id == view.module) then return end
    local holder
    if view.looks then
        local looks = ui.lookPage
        if not (looks and looks.OpenLooks) then return end
        if not looks.active then looks.OpenLooks() end
        holder = looks.holder
    else
        RestorePart(mod, ui, view)
        -- Opening a part can leave an overview or switch the page tab.
        ChooseArea(state, view.area)
        holder = ui.inspector.allHolder
    end
    if holder and offset then P.BasicsPanel.Scroll(holder, offset) end
end

local function PageState(ctx)
    if not (EditorNav.tracksSteps and ctx.entry) then return end
    local state = HM.PageNavigation(ctx.entry)
    state.Capture, state.Restore = Capture, Restore
    return state
end

function EditorNav.SetScopeValidator(ctx, validate)
    local state = PageState(ctx)
    if state then state.validScope = validate end
end

function EditorNav.Tabs(ctx, get, set, areas, currentEditor)
    local state = PageState(ctx)
    if not state then return set end
    state.getArea, state.setArea, state.areas, state.currentEditor = get, set, areas, currentEditor
    return function(value) return HM.Navigate(set, value) end
end

-- The page's resolver for section ids that have no host section.
function Impl.AttachPage(mod, ctx, ui)
    mod.nav.ui = ui
    if not (ui and ctx.entry) then return end
    local state = PageState(ctx)
    if state then state.mod, state.ui = mod, ui end
    HM.SetMissingSectionResolver(ctx.entry, function(sectionId) return ResolveMissing(mod, ui, sectionId) end)
end

function EditorNav.New(mod)
    local nav = P.EditorRegistry.Bind(Impl, mod)
    if EditorNav.tracksSteps then
        nav.SelectPart = function(...) return HM.Navigate(Impl.SelectPart, mod, ...) end
        nav.Reveal = function(...) return HM.Navigate(Impl.Reveal, mod, ...) end
    end
    mod.nav = nav
    return nav
end
