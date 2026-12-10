local _, P = ...
-- The Bags page (Suite editor pattern v2): Parts | Preview | Inspector on the
-- shared editor shell (Menu/EditorShell.lua). BagsRegistry.lua registers the
-- parts and settings at load, BagsAdapter.lua the module hooks; this file
-- keeps the page's gates, the top bar actions and the preview hookup.
local S, M, W, Tr = P.S, P.M, P.W, P.Tr
local PAGE, ID = "suite_bags", "bags"

-- OpenAllBags from these buttons runs in the Suite's call. Under WoW
-- Forever's Gamepad UI that would run Blizzard's frame controls manager in it
-- (ContainerFrame.OpenBag; S.GamepadUI, MSUF_Suite_Modules/Dialogs.lua, which
-- an enabled Bags module has loaded). There Open bags clicks Blizzard's own
-- backpack button from the page's secure overlay instead (S.PanelButton,
-- MicroMenu.lua; P.SecureClick, Menu/Bridge.lua), which needs a pointer
-- click: the pad's A on the page button is an addon call and opens nothing.
-- Move in Edit Mode only opens Edit Mode there.
local function OpensBags()
    return not (S.GamepadUI and S.GamepadUI())
end

local function BagButton()
    return not OpensBags() and S.PanelButton("bags") or nil
end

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

P.Gates[ID] = function(rule)
    local panel = P.Get(ID, "windowPresentation") == P.Suite.BagsPresentation.PANEL
        and P.Get(ID, "inventoryView") ~= P.Suite.BagsView.BLIZZARD_GRID
    if rule.key == "panelFullHeight" and not panel then return false, Tr("Unavailable with the current settings.") end
    if rule.key == "combineReagentBag" and not OpensBags() then
        return false, Tr("Unavailable with the current settings.")
    end
    if rule.section == "reagentWindow" then
        local blocker = ReagentPositionBlocker()
        if blocker == "combineReagentBag" then return false, Tr("Turn off reagent bag integration to position its separate window.") end
        if blocker then return false, Tr("Unavailable with the current settings.") end
    end
    if (rule.key == "inventoryRows" or rule.key == "autoSizeWindow") and panel and P.Get(ID, "panelFullHeight") then
        return false, string.format(Tr("Turn off \"%s\" to change this."), Tr("Use full screen height"))
    end
    if rule.key == "compactGroups" and P.Get(ID, "windowPresentation") == P.Suite.BagsPresentation.PANEL
        and P.Get(ID, "inventoryView") ~= P.Suite.BagsView.BLIZZARD_GRID then
        return false, string.format(Tr("Choose %s for \"%s\"."), Tr("Compact window"), Tr("Bag presentation"))
    end
    if rule.section ~= "categories" and not SHARED_WITH_BANK[rule.key] or CategoriesInUse() then return true end
    if not OpensBags() then return false, Tr("Choose Categories for \"Default inventory view\".") end
    return false, Tr("Choose Categories for \"Default inventory view\" or Bank categories for \"Default bank view\".")
end

------------------------------------------------------------------ actions
local function Ready() return P.Get(ID, "enabled") and S.Availability(ID) end

-- MSUF Edit Mode with a bag window selected (the combined bags open first).
function P.BagsOpenEditMode(element)
    if element == "combined" and OpensBags() then OpenAllBags() end
    return P.OpenEditMode(ID, element)
end

-- The old module card's shortcuts, now in the top bar (same action ids, so
-- favourites and search hits of "Open bags" and "Move in Edit Mode" land).
-- The window toolbar uses the selected bag window when it has a mover.
local ACTIONS = {
    { "Open bags", "open", function() if OpensBags() then OpenAllBags() end end,
        function() return Ready() and (OpensBags() or BagButton() ~= nil) end },
    { "Edit categories", "categories", function() if S.OpenBagCategoryEditor then S.OpenBagCategoryEditor() end end,
        function() return P.Get(ID, "enabled") and S.OpenBagCategoryEditor ~= nil end },
    { "Move in Edit Mode", "move", function()
        local preview = P.MoveToolbar() and P.BagsAdapter.preview
        local part = preview and preview.selectedPart
        local element = (part == "bank" and "bank") or (part == "reagentWindow" and "reagent") or "combined"
        P.BagsOpenEditMode(element)
    end,
        function() return P.EditModeReady() and Ready() end },
}

local function TopActions()
    local buttons, section = {}, PAGE .. "_window_shown"
    for index, action in ipairs(ACTIONS) do
        buttons[index] = { id = action[2], label = action[1], click = action[3], enabled = action[4],
            meta = P.Meta(PAGE, ID, "action." .. action[2], "action", section),
            after = action[2] == "open" and function(button) P.SecureClick(button, BagButton) end or nil }
    end
    return { page = PAGE, module = ID, buttons = buttons }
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
    if W.SetControlDisabledReason then
        W.SetControlDisabledReason(row.box, function() return select(2, Enabled(true)) end)
    end
    return y
end
P.BagsAdapter.Editors.borderThickness = BorderThickness
-- Tool rows' changed marker and reset on their own module (BagsAdapter.ForeignValues).
P.BagsAdapter.ForeignValues(P.EditorRegistry.Module(ID).rows)

------------------------------------------------------------------ page
local function Build(ctx)
    P.EditorShell.Attach(ctx, { module = ID, title = "Bags", height = 640,
        actions = function(head, shell) P.EditorTopBar.Actions(ctx, head, shell, TopActions()) end,
        room = function(width) return P.EditorTopBar.Room(width, TopActions()) end,
        preview = function(shell, parent) return P.BagsPreviewPane.New(shell, parent) end })
    P.MergedRows.Watch(ctx, ID)
end

P.RegisterPage({ key = PAGE, label = "Bags", title = "Bags", build = Build, icon = { 3, 2 },
    nav = "interface", navOrder = 4,
    aliases = { "bags", "bag", "inventory", "itemlevel", "item_level" } })
