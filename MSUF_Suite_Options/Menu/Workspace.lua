local _, P = ...
local suite = P.Suite
local PixelLayoutRegion = suite and suite.PixelLayoutRegion or function(region) return region end
local W, M, HM, Tr = P.W, P.M, P.HM, P.Tr
local Workspace, selections = {}, {}
P.MenuWorkspace = Workspace

function Workspace.PlaceTabDivider(toolbar, selector)
    local divider = toolbar and rawget(toolbar, "divider")
    if not divider then return end
    divider:ClearAllPoints()
    divider:SetPoint("TOPLEFT", selector, "BOTTOMLEFT", -4, -3)
    divider:SetPoint("TOPRIGHT", selector, "BOTTOMRIGHT", 4, -3)
end

function Workspace.SetHeaderHeight(header, height)
    if header:GetHeight() == height then return end
    HM.SetFixedPreviewHeight(header, height)
    header:SetHeight(height)
    if M.RelayoutPageHeaderHost then M.RelayoutPageHeaderHost() end
end

function Workspace.FitHeader(ui, required)
    Workspace.SetHeaderHeight(ui.header, math.max(ui.spec.height or 62, required))
end

local function RuleSwitch(ctx, body, page, module, section, rule, opts)
    local row = P.RuleRow(page, module, rule, opts.keyFn, section)
    local toggle = P.BindSectionSwitch(ctx, body, {
        label = row.label, displayLabel = Tr(opts.switchLabel or "Enable"), dim = opts.dimSwitch,
        get = row.get, meta = row,
        set = function(value)
            if P.RuleEnabled(module, rule, opts.keyFn, false, opts.editWhileOff) then row.set(value) end
        end,
    })
    local entries = { { rule = rule, widget = toggle, meta = row, label = row.label } }
    P.GateControls(ctx, module, entries, opts.keyFn, opts.editWhileOff)
    Workspace.Prepare(body, entries)
    P.AttachRowsSummary(ctx, body)
end

function Workspace.Rules(ctx, builder, page, module, section, title, rules, opts)
    opts = opts or {}
    if opts.switchKey and W.SectionSwitch then
        local bodyRules, switch = {}, nil
        for _, rule in ipairs(rules) do
            if rule.key == opts.switchKey then switch = rule else bodyRules[#bodyRules + 1] = rule end
        end
        if switch then
            local head = opts.head
            opts.head = function(body)
                if head then head(body) end
                RuleSwitch(ctx, body, page, module, section, switch, opts)
            end
            opts.resetRules = opts.resetRules or rules
            rules = bodyRules
        end
    end
    local before = opts.onBuilt
    opts.onBuilt = function(body, entries)
        Workspace.Prepare(body, entries, module)
        if before then before(body, entries) end
    end
    return P.RuleSection(ctx, builder, page, module, section, title, rules, opts)
end

-- Basics view (opt-in; BasicsView.lua): spec.basicsView = { state, texts,
-- available(ui), endVisit(ui), refresh(ui, all) }. While the page's inspector
-- shows (available), the tabs and the settings body stay hidden and the line
-- under the preview switches to All settings, which shows them as before. A
-- search hit or a jump into a hidden section shows them for the visit.
function Workspace.AttachView(ui)
    local options = ui.spec.basicsView
    local View, builder = P.BasicsView, ui.builder
    if not (options and View and builder.layoutEntries) then return ui end
    View.Attach(ui, { state = options.state, texts = options.texts, available = options.available,
        endVisit = options.endVisit, apply = Workspace.ApplyView })
    ui.viewStrip = View.Strip(ui, builder, ui.spec.page, ui.spec.module)
    return ui
end

-- The tabs and the body show for All settings; the line shows while Basics
-- is possible at all.
function Workspace.ApplyView(ui)
    if not (ui.view and ui.finished) then return end
    local View, strip = P.BasicsView, ui.viewStrip
    local all = View.ShowsAll(ui)
    ui.viewAll = all
    local available = ui.view.available == nil or ui.view.available(ui)
    ui.viewAvailable = available
    local selector = ui.tabs or ui.selector
    if selector then selector:SetShown(all) end
    local divider = ui.toolbar and rawget(ui.toolbar, "divider")
    if divider then divider:SetShown(all) end
    ui.body:SetShown(all)
    local flow = {}
    strip.frame:SetShown(available)
    if available then
        flow[1] = strip.entry
        View.PaintStrip(ui, strip, all)
    end
    if all then flow[#flow + 1] = ui.bodyEntry end
    P.Suite.HostBridge.SetMenuFlowEntries(ui.builder, flow)
    if ui.spec.basicsView.refresh then ui.spec.basicsView.refresh(ui, all) end
end

-- A page refresh: the view changes only when what decides it did. A saved All
-- choice keeps ShowsAll true while the page's available(ui) changes (a module
-- switched off or on), and the line follows available(ui).
function Workspace.RefreshView(ui)
    if not (ui.view and ui.finished) then return end
    local available = ui.view.available == nil or ui.view.available(ui)
    if ui.viewAll ~= P.BasicsView.ShowsAll(ui) or ui.viewAvailable ~= available then Workspace.ApplyView(ui) end
end

-- Every section for this visit: a jump or a search hit lands in a hidden one.
function Workspace.Reveal(ui)
    local View = P.BasicsView
    if ui.view and ui.finished and not View.ShowsAll(ui) then View.Reveal(ui) end
end

local function Height(ui)
    local group = ui.groups[ui.selected]
    HM.SetSectionCursor(ui.body, -(group and group.height or 80) + 12)
    ui.builder:FinishSection(ui.body, 12)
end

local function Choose(ui, key)
    if not ui.groups[key] then return false end
    ui.selected, selections[ui.spec.page] = key, key
    for id, group in pairs(ui.groups) do group.frame:SetShown(id == key) end
    if ui.selector then ui.selector:SetValue(key) end
    Height(ui)
    if ui.refreshPreview then ui.refreshPreview() end
    return true
end

local function Child(ui, id)
    if ui.groups[id] then return ui.groups[id].builder end
    local panel = PixelLayoutRegion(CreateFrame("Frame", nil, ui.body))
    panel:SetPoint("TOPLEFT")
    panel:SetWidth(ui.width)
    panel:SetShown(id == ui.selected)
    -- The group is also its builder context: height updates belong to this tab.
    local group = HM.SetBuilderInsets({ wrapper = panel, frame = panel, height = 80, width = ui.width }, 0, 0)
    setmetatable(group, { __index = ui.ctx })
    ui.groups[id] = group
    function group:SetContentHeight(height)
        self.height = math.max(80, height)
        self.frame:SetHeight(self.height)
        if ui.finished and ui.selected == id then Height(ui) end
    end
    group:SetContentHeight(80)
    group.builder = W.PageBuilder(group)
    return group.builder
end

-- The tab a section belongs to and its place in the tab list (unlisted
-- sections join the first tab, after its listed ones).
local FLAT = "all"
local function Route(ui, sectionId)
    local suffix = sectionId:sub(#ui.spec.page + 2)
    for index, tab in ipairs(ui.spec.tabs) do
        local position = 0
        for name in tab.sections:gmatch("%S+") do
            position = position + 1
            if name == suffix or name == sectionId then return tab.id, index * 1000 + position end
        end
    end
    return ui.spec.tabs[1].id, 1999
end

-- A page with the Basics view has no tabs: All settings is one accordion
-- list, as on the Nameplates page, in the order the tabs listed them.
local function OrderFlat(ui)
    local builder = ui.groups[FLAT].builder
    local orders, keyed = {}, {}
    for _, section in pairs(ui.sections) do
        local entry = HM.GetSectionEntry(section)
        if entry then orders[entry] = section._suiteWorkspaceOrder end
    end
    local last = 0
    for index, entry in ipairs(builder.layoutEntries) do
        -- An entry that is no section (a heading block) stays with the one before it.
        last = orders[entry] or last
        keyed[index] = { entry = entry, order = last, index = index }
    end
    table.sort(keyed, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.index < b.index
    end)
    local flow = {}
    for index, item in ipairs(keyed) do flow[index] = item.entry end
    P.Suite.HostBridge.SetMenuFlowEntries(builder, flow)
end

function Workspace.Prepare(body, entries, module)
    local ui = body._suiteWorkspace
    if not ui then return end
    for _, entry in ipairs(entries or {}) do
        local widget = entry.widget
        if widget then
            local before = HM.GetSearchTargetPrepare(widget)
            local function Reveal()
                Workspace.Reveal(ui)
                ui.select(body._suiteWorkspaceTab)
                if before then before() end
                return true
            end
            HM.SetSearchTargetPrepare(widget, Reveal)
            local meta = entry.meta or P.Meta(ui.spec.page, module or ui.spec.module, entry.rule.key,
                "setting", body._suiteWorkspaceSection)
            P.RegisterWorkspaceSearch(widget, meta, entry.rule, "suiteWorkspace", Reveal, entry.label)
        end
    end
end

function Workspace.Builder(ctx, spec)
    local builder = spec.builder or W.PageBuilder(ctx)
    if not builder.Section then return builder, nil end
    local height = spec.height or 62
    local ui
    local header, toolbar = spec.header, spec.toolbar
    if W.FixedPreviewSection and not header then
        header, toolbar = W.FixedPreviewSection(ctx, builder, {
            title = Tr(spec.title), height = height,
            onActivate = function()
                if ui and ui.refreshPreview then ui.refreshPreview() end
                -- OnShow can resize the preview before its sticky record is active.
                if M.RelayoutPageHeaderHost then M.RelayoutPageHeaderHost() end
            end,
        })
    end
    header = header or builder:Section(Tr(spec.title), height)
    HM.SetFixedPreviewHeight(header, height)
    header:SetHeight(height)
    -- The Basics view's line comes first in the flow (see Workspace.AttachView).
    ui = Workspace.AttachView({ ctx = ctx, spec = spec, builder = builder, header = header, toolbar = toolbar,
        groups = {}, sections = {}, selected = selections[spec.page] or spec.tabs[1].id })
    local body = builder:Section(Tr("Settings"), 120)
    if header.title then header.title:Hide() end
    if body.title then body.title:Hide() end
    ui.body, ui.width = body, HM.GetSectionWidth(body) or builder.width or 720
    if ui.view then ui.bodyEntry = builder.layoutEntries[#builder.layoutEntries] end
    -- With the Basics view, All settings is one list (OrderFlat).
    ui.flat = ui.view ~= nil
    if ui.flat then ui.selected = FLAT end
    ctx.suiteWorkspace = ui
    ui.select = function(key)
        if ui.flat then return Choose(ui, FLAT) end
        if ui.chooseTab then return ui.chooseTab(key) else return Choose(ui, key) end
    end
    function ui:Focus(sectionId)
        local section = self.sections[sectionId]
        if not section then return false end
        Workspace.Reveal(self)
        self.select(section._suiteWorkspaceTab)
        P.EnsureSectionContent(section)
        if W.FocusCollapsibleSection then W.FocusCollapsibleSection(section, { flash = true }) end
        return true
    end
    if ui.flat then Child(ui, FLAT) else
        for _, tab in ipairs(spec.tabs) do Child(ui, tab.id) end
    end
    if not ui.groups[ui.selected] then ui.selected = spec.tabs[1].id end
    local facade = {}
    function facade:CollapsibleSection(sectionId, title, sectionHeight, open)
        local id, order = Route(ui, sectionId)
        if ui.flat then id = FLAT end
        local owner = Child(ui, id)
        local section = owner:CollapsibleSection(sectionId, title, sectionHeight, open)
        section._suiteWorkspace, section._suiteWorkspaceTab, section._suiteWorkspaceOrder = ui, id, order
        section._suiteWorkspaceSection, section._suiteWorkspaceBuilder = sectionId, owner
        ui.sections[sectionId] = section
        return section
    end
    function facade:FinishSection(section, pad)
        return section._suiteWorkspaceBuilder:FinishSection(section, pad)
    end
    facade.LazyCollapsibleSection = P.TabLazySection(builder, function() return true end)
    return setmetatable(facade, { __index = builder }), ui
end

local function LayoutSelector(row)
    local available = row.owner:GetWidth()
    local width = math.max(1, (available > 32 and available or row.widthHint) - 32)
    local x, y = 0, 0
    for _, item in ipairs(row.items) do
        local size = math.min(width, item.width)
        if x > 0 and x + size > width then x, y = 0, y - 32 end
        item.button:ClearAllPoints()
        item.button:SetPoint("TOPLEFT", row, "TOPLEFT", x, y)
        item.button:SetSize(size, 26)
        x = x + size + 8
    end
    if W.RefreshSelectionMotion then W.RefreshSelectionMotion(row, true) end
    local height = 26 - y
    if row.layoutWidth == width and row.layoutHeight == height then return end
    row.layoutWidth, row.layoutHeight = width, height
    row:SetSize(width, height)
end

function Workspace.TabWidth(button, minimum)
    local label = HM.GetControlLabel(button)
    if label then
        local measure = label.GetUnboundedStringWidth or label.GetStringWidth
        local width = measure(label)
        if width and width > 0 then
            local _, leftOwner, _, left = label:GetPoint(1)
            local _, rightOwner, _, right = label:GetPoint(2)
            if leftOwner ~= button or rightOwner ~= button then
                if P.T.MeasureButtonWidth then return P.T.MeasureButtonWidth(button, minimum) end
                return math.max(minimum, math.ceil(width) + 26)
            end
            return math.max(minimum, math.ceil(width + (left or 12) - (right or -12)) + 2)
        end
    end
    return P.T.MeasureTabWidth and P.T.MeasureTabWidth(button:GetText(), minimum) or minimum
end

local function MeasureSelector(row)
    for _, item in ipairs(row.items) do item.width = Workspace.TabWidth(item.button, 56) end
    LayoutSelector(row)
end

function Workspace.TrackZoomLayout(owner, refresh)
    owner:HookScript("OnShow", refresh)
    if P.T.TrackZoomTabLayout then
        P.T.TrackZoomTabLayout(owner, refresh)
        return
    end
    if P.T.TrackTabLayout then P.T.TrackTabLayout(owner, refresh) end
    -- The UIParent span changes in menu-local coordinates on older hosts.
    local probe = CreateFrame("Frame", nil, owner)
    probe:SetAllPoints(UIParent)
    probe:SetScript("OnSizeChanged", function() if owner:IsVisible() then refresh(owner) end end)
end

-- Both supported hosts get visible measured-label wrapping, including older
-- Menu2 versions whose segmented control only offers a single fixed row.
function Workspace.WrappingTabs(ui, values, apply)
    local row = PixelLayoutRegion(CreateFrame("Frame", nil, ui.header))
    row.owner, row.items, row.widthHint = ui.header, {}, ui.width
    row:SetPoint("TOPLEFT", ui.header, "TOPLEFT", 16, -12)
    local function RefreshSelected()
        for _, item in ipairs(row.items) do item.button:SetActive(ui.selected == item.id) end
    end
    local function Choose(id)
        local selected = apply(id)
        RefreshSelected()
        return selected
    end
    local buttons = {}
    for index, value in ipairs(values) do
        local button = P.T.Button(row, value.text, 56, 26)
        P.HM.MarkSegmentChoice(button)
        row.items[#row.items + 1] = { id = value.value, button = button }
        buttons[index] = button
        button:SetScript("OnClick", function() Choose(value.value) end)
        if P.M.RegisterControlMetadata then
            local meta = value.meta or P.Meta(ui.spec.page, ui.spec.module, "view.topic." .. value.value, "ephemeral")
            P.M.RegisterControlMetadata(button, meta, value.text, "button")
        end
    end
    if W.AttachSelectionMotion then W.AttachSelectionMotion(row, buttons, false) end
    Workspace.TrackZoomLayout(row, MeasureSelector)
    ui.header:HookScript("OnSizeChanged", function() MeasureSelector(row) end)
    P.M.TrackRefresh(ui.ctx, RefreshSelected)
    MeasureSelector(row)
    RefreshSelected()
    return row, Choose
end

-- Settings inside one accordion keep the preview and section actions above
-- the tabs. Report only the selected panel's height to the accordion.
function Workspace.FeatureTabPanels(body, width, tabs)
    local values, panels = {}, {}
    for _, tab in ipairs(tabs) do
        local key = tab[1]
        local panel = CreateFrame("Frame", nil, body)
        panel:SetWidth(width + 32)
        panels[key] = panel
        values[#values + 1] = { value = key, text = P.Tr(tab[2]) }
    end
    return values, panels
end

function Workspace.FeatureTabs(ctx, body, page, module, width, y, values, panels, resize, selectShared)
    local picker = { ctx = ctx, header = body, width = width + 32, selected = values[1].value,
        spec = { page = page, module = module } }
    local row, top, bottom
    local function Layout()
        local nextTop = y - row:GetHeight() - 10
        if nextTop ~= top then
            top = nextTop
            for _, panel in pairs(panels) do
                panel:ClearAllPoints()
                panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, top)
            end
        end
        local nextBottom = top - panels[picker.selected]:GetHeight()
        if nextBottom == bottom then return end
        local ready = bottom ~= nil
        bottom = nextBottom
        if ready and resize then resize(bottom) end
    end
    local function ShowTab(key)
        picker.selected = key
        for id, panel in pairs(panels) do panel:SetShown(id == key) end
        Layout()
        if selectShared then selectShared(key) end
        return true
    end
    local choose
    row, choose = Workspace.WrappingTabs(picker, values, ShowTab)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", body, "TOPLEFT", 16, y)
    row:HookScript("OnSizeChanged", Layout)
    ShowTab(picker.selected)
    return bottom, choose
end

local function TabPicker(ui)
    local function Pick(id) return HM.Navigate(Choose, ui, id) end
    if not ui.flat and HM.PageNavigation and ui.ctx.entry then
        local state = HM.PageNavigation(ui.ctx.entry)
        state.Capture = function() return { area = ui.selected } end
        state.Restore = function(_, view)
            if ui.groups[view.area] then ui.select(view.area) end
        end
    end
    return Pick
end

function Workspace.Finish(ui)
    if not ui then return end
    local entry = ui.ctx.entry or ui.ctx
    local previousResolver = HM.GetMissingSectionResolver(entry)
    HM.SetMissingSectionResolver(entry, function(sectionId)
        local section = ui.sections[sectionId]
        if not section then return previousResolver and previousResolver(sectionId) end
        Workspace.Reveal(ui)
        ui.select(section._suiteWorkspaceTab)
        P.EnsureSectionContent(section)
        return section
    end)
    local values, panels = {}, {}
    for _, tab in ipairs(ui.flat and {} or ui.spec.tabs) do
        values[#values + 1] = { value = tab.id, text = Tr(tab.label) }
        panels[tab.id] = ui.groups[tab.id].frame
    end
    for _, body in pairs(ui.sections) do
        local entry = HM.GetSectionEntry(body)
        if entry then
            local before = HM.GetSectionEnsureVisible(entry)
            HM.SetSectionEnsureVisible(entry, function(...)
                Workspace.Reveal(ui)
                ui.select(body._suiteWorkspaceTab)
                if before then return before(...) end
            end)
        end
    end
    local Pick = TabPicker(ui)
    -- Keep page areas directly selectable; the shared tabs fit the header width.
    if ui.flat then
        OrderFlat(ui)
    elseif ui.spec.buildSelector then
        ui.tabs, ui.chooseTab = ui.spec.buildSelector(ui, values, Pick)
    elseif W.SegmentTabs then
        local tabs, refresh, _, choose = W.SegmentTabs(ui.ctx, ui.header, {
            label = "", compact = true, wrap = true, values = values, frames = panels, width = ui.width - 32,
            defaultTab = ui.selected, get = function() return ui.selected end,
            set = Pick, afterRefresh = function(id) Choose(ui, id) end,
            x = 16, y = ui.spec.tabY or 12,
        })
        P.HideControlTitle(tabs)
        ui.tabs, ui.chooseTab = tabs, choose
        if not ui.layoutTabContent then
            local function FitTabsHeader()
                Workspace.FitHeader(ui, (ui.spec.height or 62) + tabs:GetHeight() - 26)
            end
            tabs:HookScript("OnSizeChanged", FitTabsHeader)
            FitTabsHeader()
        end
        refresh()
    else
        ui.selector = M.BindDropdownAt(ui.ctx, ui.header, ui.spec.title, 16, ui.spec.tabY or 12, values, ui.width - 32,
            function() return ui.selected end, Pick,
            P.Meta(ui.spec.page, ui.spec.module, "view.topic", "ephemeral"))
        P.HideControlTitle(ui.selector)
    end
    if ui.tabs or ui.selector then Workspace.PlaceTabDivider(ui.toolbar, ui.tabs or ui.selector) end
    if ui.tabs and ui.layoutTabContent then
        ui.tabs:HookScript("OnSizeChanged", ui.layoutTabContent)
        ui.layoutTabContent()
    end
    ui.finished = true
    Choose(ui, ui.selected)
    if ui.view then
        -- A reveal lasts for the visit: leaving the page or closing the menu ends it.
        P.BasicsView.EndVisitOnHide(ui, ui.ctx.wrapper)
        Workspace.ApplyView(ui)
    end
    if M.RelayoutPageHeaderHost then M.RelayoutPageHeaderHost() end
end
