local _, P = ...
-- The Bags page (Suite editor pattern v2): Parts | Preview | Inspector on the
-- shared editor shell (Menu/EditorShell.lua). BagsRegistry.lua registers the
-- parts and settings at load, BagsAdapter.lua the module hooks; this file
-- keeps the page's gates, the top bar actions and the preview hookup.
local S, M, W, Tr = P.S, P.M, P.W, P.Tr
local PAGE, ID = "suite_bags", "bags"

-- Bags opened from the Suite's call leave their item buttons tainted, so Open
-- bags clicks Blizzard's own bag buttons from the page's secure overlay
-- (S.OpenBagsMacro, MicroMenu.lua, which an enabled Bags module has loaded;
-- P.SecureClick, Menu/Bridge.lua). Under WoW Forever's Gamepad UI that is the
-- backpack button (S.PanelButton). It needs a pointer click: the pad's A or
-- the keyboard on the page button is an addon call and opens nothing.
local function OpensBags()
    return not (S.GamepadUI and S.GamepadUI())
end

local function BagButton()
    return not OpensBags() and S.PanelButton("bags") or nil
end

local function BagsMacro() return S.OpenBagsMacro() end
local function SecureOpen(button, hover) P.SecureClick(button, BagButton, hover, BagsMacro) end

-- The built-in category switches, the equipment set grouping and the hiding of
-- empty categories act in the Categories view of the bags and, on Retail, in
-- the bank's Categories view too (BankInventory.lua copies them into its
-- model), so the catalog's single requiresChoice link cannot grey them. The
-- three grouping options with bank twins are linked there.
local SHARED_WITH_BANK = { groupEquipmentSets = true, hideEmptyCategories = true }

local function CategoriesInUse()
    local Suite = P.Suite
    return P.Get(ID, "inventoryView") == Suite.BagsView.CATEGORIES
        or OpensBags() and P.Get(ID, "bankView") == Suite.BagsBankView.CATEGORIES
end

local function ReagentPositionBlocker()
    local view, modes = P.Get(ID, "inventoryView"), P.Suite.BagsView
    if view == modes.BLIZZARD_GRID or not OpensBags() then return end
    if P.Suite.BagsViewsWithReagents[view] then return "inventoryView" end
    if P.Get(ID, "combineReagentBag") then return "combineReagentBag" end
end
-- The parts list greys the reagent window part with this reason (BagsAdapter.Blocker).
P.BagsReagentBlocker = ReagentPositionBlocker

local function Choose(choice, setting) return string.format(Tr("Choose %s for \"%s\"."), Tr(choice), Tr(setting)) end

P.Gates[ID] = function(rule)
    -- Bags and bank share the item level's size and colors.
    if (rule.key == "itemLevelSize" or rule.key == "qualityColor" or rule.key == "itemLevelColor") and not P.Get(ID, "showItemLevel")
        and not P.Get(ID, "showBankItemLevel") then
        return false, Tr("Turn on \"%s\" to change this."):format(Tr(P.catalog[ID].rules.showItemLevel.label)), "showItemLevel", false
    end
    local sidePanel = P.Get(ID, "windowPresentation") == P.Suite.BagsPresentation.PANEL
    local panel = sidePanel and P.Get(ID, "inventoryView") ~= P.Suite.BagsView.BLIZZARD_GRID
    if rule.key == "panelFullHeight" and not panel then
        if not sidePanel then
            return false, Choose("Side panel", "Bag presentation"), "windowPresentation", "choice"
        end
        return false, Choose("All items", "Default inventory view"), "inventoryView", "choice"
    end
    if rule.key == "combineReagentBag" and not OpensBags() then
        return false, Tr("Not available while the Gamepad UI is on.")
    end
    if rule.key == "markReagentBagOrigin" and not ReagentPositionBlocker() then
        if not OpensBags() then return false, Tr("Not available while the Gamepad UI is on.") end
        if P.Get(ID, "inventoryView") == P.Suite.BagsView.BLIZZARD_GRID then
            return false, Choose("All items", "Default inventory view"), "inventoryView", "choice"
        end
        return false, Tr("Turn on \"%s\" to change this."):format(Tr(P.catalog[ID].rules.combineReagentBag.label)),
            "combineReagentBag", false
    end
    if rule.section == "reagentWindow" then
        local blocker = ReagentPositionBlocker()
        if blocker == "combineReagentBag" then
            return false, Tr("Turn off reagent bag integration to position its separate window."),
                "combineReagentBag", true
        end
        if blocker then
            return false, Tr("The chosen inventory view already shows the reagent bag."), "inventoryView", "choice"
        end
    end
    if (rule.key == "inventoryRows" or rule.key == "autoSizeWindow") and panel and P.Get(ID, "panelFullHeight") then
        return false, string.format(Tr("Turn off \"%s\" to change this."), Tr("Use full screen height")),
            "panelFullHeight", true
    end
    if rule.key == "compactGroups" and panel then
        return false, Choose("Compact window", "Bag presentation"), "windowPresentation", "choice"
    end
    if rule.section ~= "categories" and not SHARED_WITH_BANK[rule.key] or CategoriesInUse() then return true end
    if not OpensBags() then
        return false, Tr("Choose Categories for \"Default inventory view\"."), "inventoryView", "choice"
    end
    return false, Tr("Choose Categories for \"Default inventory view\" or Bank categories for \"Default bank view\"."),
        "inventoryView", "choice"
end

------------------------------------------------------------------ actions
local function Ready() return P.Get(ID, "enabled") and S.Availability(ID) end

-- The old module card's shortcuts, now in the top bar (same action ids, so
-- favourites and search hits of "Open bags" land). The bag windows move in
-- MSUF Edit Mode (the menu's own Edit Mode button, top right).
local ACTIONS = {
    { "Open bags", "open", function() end,
        function() return Ready() and (OpensBags() or BagButton() ~= nil) end },
    { "Edit categories", "categories", function() if S.OpenBagCategoryEditor then S.OpenBagCategoryEditor() end end,
        function() return P.Get(ID, "enabled") and S.OpenBagCategoryEditor ~= nil end },
}

local function More(menu)
    for _, action in ipairs(ACTIONS) do
        local item = menu:CreateButton(Tr(action[1]), function()
            if not P.Combat() and action[4]() then action[3]() end
        end)
        item:SetEnabled(action[4]() == true)
        if action[2] == "open" and action[4]() and item.SetOnEnter then
            item:SetOnEnter(function(row) SecureOpen(row, true) end)
        end
    end
end

local CurrentTab -- the shown tab (below); the module switch stands on Looks
local function TopActions()
    local buttons = {}
    for index, action in ipairs(ACTIONS) do
        buttons[index] = { id = action[2], label = action[1], click = action[3], enabled = action[4],
            meta = P.Meta(PAGE, ID, "action." .. action[2], "action", PAGE .. "_more_" .. action[2]),
            shown = function() return false end,
            after = action[2] == "open" and SecureOpen or nil }
    end
    buttons[#buttons + 1] = { id = "resetBags", label = "Reset Bags", role = "destructive",
        click = function() M.ShowPageResetConfirm(PAGE) end,
        enabled = function() return M.ShowPageResetConfirm and M.PageHasReset(PAGE) end,
        meta = P.Meta(PAGE, ID, "action.resetBags", "action", PAGE .. "_window_shown") }
    return { page = PAGE, module = ID, buttons = buttons, more = More, searchMore = true, flow = true,
        switch = { page = PAGE, shown = function() return CurrentTab() == "looks" end,
            meta = P.Meta(PAGE, ID, "enabled", "setting", PAGE .. "_window_shown") } }
end

local MARK_LABELS = { qualityColor = "Color by quality", showBankItemLevel = "Also in the bank",
    mergeStacks = "Add up equal stacks" }
function P.BagsAdapter.Editors.markSwitch(env, row, spec)
    local key = spec.keys[1]
    local rule = P.catalog[ID].rules[key]
    local function Enabled() return not P.Combat() and P.RuleEnabled(ID, rule) == true end
    local control = M.BindSwitchAt(env.ctx, row.frame, Tr(MARK_LABELS[key]), 16, -6, env.controlWidth,
        function() return P.Get(ID, key) end,
        function(on) if Enabled() then P.Set(ID, key, on) end end,
        P.Meta(PAGE, ID, key, "setting", env.sectionId))
    row.widgets[#row.widgets + 1] = control
    M.TrackRefresh(env.ctx, function() W.SetControlEnabled(control, Enabled()) end)
    if W.SetControlDisabledReason then
        W.SetControlDisabledReason(control, function() return select(2, P.RuleEnabled(ID, rule, nil, true)) end)
    end
    if rule.tooltip then M.AddTooltip(control, Tr(MARK_LABELS[key]), Tr(rule.tooltip), { hook = true }) end
    return -40
end

-- The finance part's currency row: the setting, then its picker and the gold clear.
local function CurrencyRow(env, row, spec)
    local mod = P.EditorRegistry.Module(ID)
    local y = mod.rows.CatalogRow(env, row, spec)
    local half = math.floor((env.controlWidth - 8) / 2)
    local section = env.sectionId
    local choose = P.Button(env.ctx, row.frame, "Choose currencies", 16, y - 4, half, function(button)
        if S.BagCurrencyMenu then S.BagCurrencyMenu(button) end
    end, Ready, P.Meta(PAGE, ID, "action.currencies", "action", section))
    choose:SetScript("OnClick", function(button)
        if not P.Combat() and S.BagCurrencyMenu then S.BagCurrencyMenu(button) end
    end)
    local clear = P.Button(env.ctx, row.frame, "Clear saved character gold", 24 + half, y - 4, half, P.ClearCharacterGold,
        function() return type(P.Suite.RootDB) == "table" end, P.Meta(PAGE, ID, "action.clearGold", "action", section))
    row.widgets[#row.widgets + 1] = choose
    row.widgets[#row.widgets + 1] = clear
    return y - 34
end
P.BagsAdapter.Editors.currencyPicker = CurrencyRow

-- The window border's one control (registry editor borderThickness, keys = { style, width }): its
-- thickness. 0 is the skin's own border (style Default); 1 and up a custom border (style Custom), whose
-- opacity and color show only then. -1 represents a custom border of width 0 (invisible).
local function BorderThickness(env, row, spec)
    local mod = P.EditorRegistry.Module(ID)
    local style, width = spec.keys[1], spec.keys[2]
    local rule = mod.rows.Rule(width)
    if not rule then return 0 end
    local styles, proxy = P.Suite.BagsBorderStyle, mod.rows.Proxy(rule)
    local label = Tr(rule.label)
    local function Enabled(explain) return P.RuleEnabled(ID, proxy, nil, explain) end
    local y = mod.rows.NumberField(env, row, { label = label, min = -1, max = rule.max, step = 1,
        enabled = function() return Enabled() == true end,
        get = function()
            if P.Get(ID, style) ~= styles.CUSTOM then return 0 end
            local thickness = P.Get(ID, width)
            return thickness == 0 and -1 or thickness
        end,
        set = function(value)
            if value == 0 then
                P.Set(ID, style, styles.DEFAULT)
            else
                P.SetMany(ID, { [style] = styles.CUSTOM, [width] = math.max(0, value) })
            end
        end })
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(row.box, P.Meta(PAGE, ID, width, "setting", env.sectionId), label, "textinput")
    end
    if rule.tooltip then M.AddTooltip(row.box, label, Tr(rule.tooltip), { hook = true }) end
    if W.SetControlDisabledReason then
        W.SetControlDisabledReason(row.box, function() return select(2, Enabled(true)) end)
    end
    return y
end
P.BagsAdapter.Editors.borderThickness = BorderThickness
-- Tool rows' changed marker and reset on their own module (BagsAdapter.ForeignValues).
P.BagsAdapter.ForeignValues(P.EditorRegistry.Module(ID).rows)

------------------------------------------------------------------ tabs
-- Looks | Bags | Bank (BagsHomesData tabs): Looks is the look page (BagsLooks.lua), Bags and Bank list their
-- homes and show that sample in the preview. The first visit opens Looks, later the tab shown last.
local TABS = { { value = "looks", text = "Looks" }, { value = "bags", text = "Bags" }, { value = "bank", text = "Bank" } }

local function TabState() return P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_BagsTabs") end
function CurrentTab()
    local tab = TabState().tab
    return (tab == "bags" or tab == "bank") and tab or "looks"
end

-- building: the page's first show (the shell has just painted the list).
local function ShowTab(page, tab, building)
    TabState().tab, page.tab = tab, tab
    if page.looks then page.looks:SetActive(tab == "looks", tab ~= "looks" and not building) end
    local view = page.ui.preview
    local actions = page.ui.topActions
    actions.resetBags:SetShown(tab == "bags")
    if page.ui.refreshActions then page.ui.refreshActions() end
    if page.ui.layoutButton then
        page.ui.layoutButton:ClearAllPoints()
        page.ui.layoutButton:SetPoint("RIGHT", tab == "bags" and actions.resetBags or actions.more, "LEFT", -6, 0)
    end
    view:SetSample(tab == "bank" and "bank" or "bags")
    -- Looks selects nothing: no field under the preview may edit a window the bag sample does not show.
    if tab == "looks" then view:Select(nil) end
    if page.selector then page.selector:Refresh() end
    if tab ~= "looks" and not building then page.ui:Paint() end
end

-- A tab the player picks, a page copy shown again on another tab and the first build select that tab's window
-- (inspector, outline and fields); a jump (search hit, preview click) keeps its own target (SetHomesTab).
local WINDOW_PART = { bags = "window", bank = "bank" }
-- building: only when the shell starts on another part (the page open stays as cheap as before on Bags).
local function SelectWindow(tab, building)
    local nav, part = P.EditorRegistry.Module(ID).nav, WINDOW_PART[tab]
    if part and not (building and select(2, nav.Current()) == part) then nav.SelectPart(part) end
end

local function PickTab(page, tab)
    ShowTab(page, tab)
    SelectWindow(tab)
end

local function TabBar(ctx, head, page)
    if not W.ScopeOverrideBar then return end
    local values = {}
    for index, tab in ipairs(TABS) do values[index] = { value = tab.value, text = Tr(tab.text) } end
    local Pick = P.EditorNav.Tabs(ctx, CurrentTab, function(tab) PickTab(page, tab) end, values)
    page.selector = W.ScopeOverrideBar(ctx, head, { values = values, width = 360, maxRight = 360, label = "",
        labelWidth = 0, startX = 16, getValue = CurrentTab, setValue = Pick })
    if M.BindSegment then M.BindSegment(ctx, page.selector, CurrentTab, Pick, P.Meta(PAGE, ID, "view.tab", "ephemeral")) end
end

-- The homes layer asks for the tab and opens the one of a jump's home (search hit, preview click, nav). The
-- shell copied the adapter when the registry registered, so its copy gets the hooks too.
-- P.BagsAdapter.page: the page copy on screen (Maximize builds a second one).
for _, adapter in ipairs({ P.BagsAdapter, P.EditorRegistry.Module(ID).adapter }) do
    adapter.HomesTitle = function() return CurrentTab() == "bank" and "Bank" or "Bags" end
    adapter.HomesTab = function() return CurrentTab() end
    adapter.SetHomesTab = function(_, tab)
        local page = P.BagsAdapter.page
        if page then ShowTab(page, tab) end
    end
end

------------------------------------------------------------------ page
local function Build(ctx)
    local page = {}
    page.ui = P.EditorShell.Attach(ctx, { module = ID, previewMinimum = 320, compactHeight = 560, title = "Bags", height = 640,
        actions = function(head, shell)
            TabBar(ctx, head, page)
            P.EditorTopBar.Actions(ctx, head, shell, TopActions())
        end,
        room = function(width)
            return P.EditorTopBar.Room(width, { more = More, buttons = { { label = "Reset Bags" } }, switch = { page = PAGE } })
        end,
        preview = function(shell, parent)
            local view = P.BagsPreviewPane.New(shell, parent, true)
            -- On Bags or Bank, a preview jump to the other sample (a bank part) opens its tab.
            view.onSample = function(sample)
                local tab = CurrentTab()
                if tab ~= "looks" and tab ~= sample and P.BagsAdapter.page == page then ShowTab(page, sample) end
            end
            return view
        end })
    P.BagsAdapter.page = page
    if page.ui then
        page.looks = P.LookPage.AttachShell(page.ui, P.BagsLooks.Spec())
        -- The other copy may have changed the tab meanwhile (Maximize, then the normal window again).
        page.ui.body:HookScript("OnShow", function()
            P.BagsAdapter.page = page
            if page.tab ~= CurrentTab() then PickTab(page, CurrentTab()) end
        end)
        M.TrackRefresh(ctx, function() page.looks:Refresh() end)
        ShowTab(page, CurrentTab(), true)
        SelectWindow(CurrentTab(), true)
    end
    P.MergedRows.Watch(ctx, ID)
end

P.RegisterPage({ key = PAGE, label = "Bags", title = "Bags", build = Build, icon = { 3, 2 },
    nav = "interface", navOrder = 4,
    aliases = { "bags", "bag", "inventory", "itemlevel", "item_level" } })
