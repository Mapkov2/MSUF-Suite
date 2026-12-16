local _, P = ...
-- The HUD page (Suite pattern v2): one sticky top bar with the HUD tabs ("All HUD", then P.HUDRegistryTabs) and the
-- selected tab's actions, and below it per tab the editor shell of that tab's registry
-- (Parts | Preview | Inspector; Menu/EditorShell.lua, spec.body). "All HUD" is the overview (HUDOverview.lua); it
-- opens on the first visit, afterwards the tab shown last.
-- A tab's shell builds on its first visit and stays cached; the page's missing-section resolver asks every
-- tab's registry, so the MSUF sidebar search, the page search, favourites and old section ids land on the
-- right tab, part and group. Each module's navigation selects its tab first (Nav.Ui below).
-- Performance: nothing per frame; a hidden tab repaints nothing (the shells' refreshers check visibility).
local M, W, Tr = P.M, P.W, P.Tr
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Page = {}
P.HUDMenu = Page
local PAGE = "suite_hud"
local OVERVIEW = { id = "all", label = "All HUD", overview = true }
local selected = OVERVIEW.id

local function Client() return P.Suite.Client.isForever and "forever" or "retail" end
local function Module(tab) return P.EditorRegistry.Modules()[tab.registry] end

-- A tab shows when its catalog module exists on this client and its registry is there.
local function Available(tab)
    if tab.overview then return true end
    if tab.client and tab.client ~= Client() then return false end
    local mod = Module(tab)
    return P.catalog[tab.registry] ~= nil and mod ~= nil and mod.registry ~= nil
end

function Page.Tabs()
    local list = { OVERVIEW }
    for _, tab in ipairs(P.HUDRegistryTabs) do
        if Available(tab) then list[#list + 1] = tab end
    end
    return list
end

local function TabById(id)
    if id == OVERVIEW.id then return OVERVIEW end
    for _, tab in ipairs(P.HUDRegistryTabs) do
        if tab.id == id or tab.registry == id then return tab end
    end
end

------------------------------------------------------------------ reset (toolbar Reset, per tab)
local function CharacterSkinEnabled() return P.Suite.Client.AddOnEnabled("MSUF_Suite_Skin") end

local function ResetFeature(tab)
    if not P.S.Reset(tab.registry) then return false end
    if tab.id == "characterPanel" and CharacterSkinEnabled() then P.SkinPageKit.ResetCharacter() end
    return true
end

function Page.ResetKey() return PAGE .. ":" .. selected end

Page.ResetTargets = {}
for _, tab in ipairs(P.HUDRegistryTabs) do
    local target = { key = PAGE .. ":" .. tab.id, title = tab.label, ownerPage = PAGE,
        resetPage = function() return ResetFeature(tab) end,
        canReset = function() return Available(tab) end }
    if tab.id == "characterPanel" then
        target.prepareReset = function() return not CharacterSkinEnabled() or P.SkinPageKit.Engine() ~= nil end
    end
    Page.ResetTargets[#Page.ResetTargets + 1] = target
end

------------------------------------------------------------------ tabs
local Choose
local function Resolve(ui, sectionId)
    if P.Combat() or type(sectionId) ~= "string" then return nil end
    local id = sectionId:match("^suite_hud_([%w]+)_module$")
    local owner = id and TabById(id)
    if owner and Available(owner) then
        local shell = Choose(ui, owner.id)
        return shell and shell.inspector
    end
    for _, tab in ipairs(ui.tabs) do
        local mod = not tab.overview and Module(tab)
        local handled, shownId
        if mod then handled, shownId = mod.searchHost.ResolveSection(sectionId) end
        if handled then
            local shell = mod.nav.ui
            if not shell then return nil end
            if mod.overlay.IsOpen() then return mod.overlay.frame end
            local panel = mod.allSettings.Current(shell)
            local part, group = mod.nav.ParseSection(shownId)
            if not part then part, group = mod.registry.LegacySection(shownId) end
            local shown = panel and group and panel.groups[group.id]
            return shown and shown.frame or shell.inspector
        end
    end
end

-- Every Attach sets its module's resolver on the page; the page's own asks all tabs.
local function InstallResolver(ui)
    local entry = ui.ctx.entry
    if entry then P.HM.SetMissingSectionResolver(entry, function(sectionId) return Resolve(ui, sectionId) end) end
end

local function Shell(ui, tab)
    local shell = ui.shells[tab.id]
    if shell then return shell end
    local panel = PixelLayoutRegion(CreateFrame("Frame", nil, ui.body))
    panel:SetAllPoints(ui.body)
    ui.panels[tab.id] = panel
    if tab.overview then
        local tabs = {}
        for index = 2, #ui.tabs do tabs[#tabs + 1] = ui.tabs[index] end
        shell = P.HUDOverview.Build(Page, ui, panel, tabs)
        ui.shells[tab.id] = shell
        -- Old section ids and search hits land on their tab from All HUD too (no editor attached yet).
        InstallResolver(ui)
        return shell
    end
    local mod = Module(tab)
    if mod.spec.scopes and not mod.scope then mod.scope = mod.registry.Scopes()[1] end
    local preview = tab.preview and P.HUDPagePreview.For(ui, tab) or nil
    shell = P.EditorShell.Attach(ui.ctx, { module = tab.registry, body = panel, title = tab.label, preview = preview,
        adapter = P.HUDPageAdapter.For(tab) or nil })
    if mod.adapter.RowShown then P.MergedRows.Watch(ui.ctx, tab.registry) end
    shell.hudTab = tab
    ui.shells[tab.id] = shell
    InstallResolver(ui)
    return shell
end

local ShowActions
local DIRECT_ACTIONS = 1

local function HeaderActions(tab)
    local direct, overflow, count = {}, {}, 0
    for _, action in ipairs(Page.Actions(tab.id)) do
        local move = P.MoveToolbar(action[1])
        if not move then count = count + 1 end
        local list = (move or count <= DIRECT_ACTIONS) and direct or overflow
        list[#list + 1] = action
    end
    return direct, overflow
end
Choose = function(ui, id)
    local tab = TabById(id)
    if not (tab and Available(tab)) then tab = ui.tabs[1] end
    if not tab then return end
    local changed = selected ~= tab.id
    -- The tab that hides stops its sample's playback (the timers of a played notice or banner).
    local leaving = ui.hudPreviews and ui.hudPreviews[ui.selected]
    if leaving and ui.selected ~= tab.id then P.HUDPreview.Stop(leaving.preview) end
    selected, ui.selected = tab.id, tab.id
    local shell = Shell(ui, tab)
    for key, panel in pairs(ui.panels) do panel:SetShown(key == tab.id) end
    if ui.head and ui.head.selector then ui.head.selector:Fit() end
    ShowActions(ui, tab)
    if tab.overview then shell:Layout() else P.EditorShell.Layout(shell) end
    if changed and M.RefreshToolbarPageReset then M.RefreshToolbarPageReset() end
    return shell
end
Page.Choose = Choose

-- Direct actions share the top-bar layout of other editors. Secondary actions stay in More.
local function AddOverflow(menu, overflow)
    for _, action in ipairs(overflow) do
        local entry = menu:CreateButton(Tr(action[1]), function()
            if not P.Combat() and (not action[3] or action[3]()) then action[2]() end
        end)
        if action[3] then entry:SetEnabled(action[3]()) end
    end
end

ShowActions = function(ui, tab)
    if not ui.actionParent then return end
    local holder = ui.actionBars[tab.id]
    if not holder then
        holder = CreateFrame("Frame", nil, ui.actionParent)
        holder:SetAllPoints(ui.actionParent)
        ui.actionBars[tab.id] = holder
        local buttons = {}
        local direct, overflow = HeaderActions(tab)
        for _, action in ipairs(direct) do
            buttons[#buttons + 1] = { id = action.key, label = action[1], click = action[2], enabled = action[3],
                meta = P.Meta(PAGE, tab.registry, "action." .. action.key, "action", PAGE .. "_" .. tab.registry .. "_module") }
        end
        P.EditorTopBar.Actions(ui.ctx, holder, holder, { page = PAGE, module = tab.registry, buttons = buttons,
            more = #overflow > 0 and function(menu) AddOverflow(menu, overflow) end or nil })
        if tab.registry == "characterPanel" then
            ui.scopeBar = P.HUDPageScope.Build(ui, holder, holder.topActions.resetOrder)
        end
    end
    if ui.activeActions and ui.activeActions ~= holder then ui.activeActions:Hide() end
    ui.activeActions = holder
    holder:Show()
    if ui.scopeBar then ui.scopeBar:Refresh() end
end

-- A secondary action's saved search or favourite focuses the actual More button on its own tab.
local function ResolveAction(page, target)
    if page ~= PAGE or type(target) ~= "table" or target.settingKey or not target.controlId then return end
    local id = target.suiteModuleId or (target.sectionId or ""):match("^suite_hud_([%w]+)_module$")
    local tab = id and TabById(id)
    if not tab or not Available(tab) then return end
    local sectionId = PAGE .. "_" .. tab.registry .. "_module"
    local _, overflow = HeaderActions(tab)
    for _, action in ipairs(overflow) do
        if target.controlId == P.Meta(PAGE, tab.registry, "action." .. action.key, "action", sectionId).controlId then
            return PAGE, P.Meta(PAGE, tab.registry, "view.more", "ephemeral", sectionId), {}
        end
    end
end
P.EditorTargets.HUDOverflowAction = ResolveAction

local function TabHeaderRoom(tab, width)
    if not tab then return 24 end
    local direct, overflow = HeaderActions(tab)
    local buttons = {}
    for _, action in ipairs(direct) do buttons[#buttons + 1] = { label = action[1] } end
    if tab.registry == "characterPanel" then
        buttons[#buttons + 1] = { label = "Own character" }
        buttons[#buttons + 1] = { label = "Inspect" }
    end
    return P.EditorTopBar.Room(width, { buttons = buttons, more = #overflow > 0 })
end

local function Header(ctx, builder, ui)
    local values = {}
    for _, tab in ipairs(ui.tabs) do
        values[#values + 1] = { value = tab.id, text = Tr(tab.label) }
    end
    ui.head = P.EditorTopBar.Header(ctx, builder, nil, { values = values, title = "HUD", oneRow = true,
        get = function() return ui.selected end, set = function(id) Choose(ui, id) end,
        meta = P.Meta(PAGE, "objectives", "view.feature", "ephemeral"),
        currentEditor = function() return ui.shells[ui.selected] end,
        room = function(w) return TabHeaderRoom(TabById(ui.selected) or ui.tabs[1], w) end,
        actions = function(head)
            ui.actionParent, ui.actionBars = head, {}
        end })
end

-- Each HUD module's navigation opens its tab (building the page and the tab's shell first).
local function NavUi(tab, mod)
    return function(build)
        local ui = Page.ui
        if ui and ui.selected == tab.id and mod.nav.ui then return mod.nav.ui end
        if not build or P.Combat() or not Available(tab) then return mod.nav.ui end
        if not (ui and ui.body:IsVisible()) then
            M.SelectPage(PAGE)
            ui = Page.ui
        end
        if ui then Choose(ui, tab.id) end
        return mod.nav.ui
    end
end

for _, tab in ipairs(P.HUDRegistryTabs) do
    local mod = Module(tab)
    if mod and mod.nav then mod.nav.Ui = NavUi(tab, mod) end
end

function Page.Build(ctx)
    local builder = W.PageBuilder(ctx)
    local ui = { ctx = ctx, builder = builder, tabs = Page.Tabs(), shells = {}, panels = {}, selected = selected }
    Page.ui = ui
    Header(ctx, builder, ui)
    local section = builder:Section(Tr("Settings"), 660)
    if section.title then section.title:Hide() end
    local body = PixelLayoutRegion(CreateFrame("Frame", nil, section))
    body:SetPoint("TOPLEFT", section, "TOPLEFT", 12, -8)
    body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", -12, 8)
    ui.body = body
    -- Maximize builds its own copy of the page: the copy that shows is the one the tabs' adapters drive.
    body:HookScript("OnShow", function() Page.ui = ui end)
    P.EditorShell.FillPage(ctx, ui, builder, section, PAGE)
    Choose(ui, selected)
    return ui
end

-- The shell of a HUD tab (built on demand), for previews and contracts.
function Page.Shell(id)
    local ui, tab = Page.ui, TabById(id)
    if not (ui and tab and Available(tab)) then return nil end
    return Shell(ui, tab)
end
