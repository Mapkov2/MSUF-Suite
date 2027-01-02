local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local NO_SLOT = "INVTYPE_NON_EQUIP_IGNORE" -- what the client names as the slot of an item nobody can wear

local function Click(W, button, mouseButton)
    W.Insecure(assert(button:GetScript("OnClick")), button, mouseButton or "LeftButton")
end

local function Search(edit, text)
    edit:SetText(text)
    edit:GetScript("OnTextChanged")(edit)
end

local function World(config, reagent)
    local W = Harness.New(root, { client = flavor, config = config })
    W.sizes[0], W.sizes[6], W.sizes[12] = 8, 6, 6
    if reagent then W.sizes[Enum.BagIndex.ReagentBag] = 4 end
    W.bankTabs[Enum.BankType.Character] = { { ID = 6, name = "Bank tab" } }
    W.bankTabs[Enum.BankType.Account] = { { ID = 12, name = "Warband tab" } }
    W.Define(10, { name = "Potion", class = 0, maxStack = 20, equipLoc = NO_SLOT })
    W.Define(40, { name = "Trinket", class = 2, equipLoc = "INVTYPE_WEAPON" })
    W.Put(0, 1, 10, 4)
    W.Put(0, 2, 10, 6)
    W.Put(0, 3, 40, 1)
    W.Put(6, 1, 10, 3)
    W.Put(12, 1, 40, 1)
    W.Apply()
    W.OpenBags()
    W.Settle()
    return W
end

-- Page navigation must survive an unchanged search and work without wheel input.
do
    local W = Harness.New(root, { client = flavor, unprotectedBags = true, config = {
        inventoryView = 5, inventoryColumns = 10, inventoryRows = 6, autoSizeWindow = false, mergeStacks = false } })
    for bag = 0, 3 do W.sizes[bag] = 30 end
    W.Apply()
    W.OpenBags()
    W.Settle()
    local V = W.P.InventoryView
    local presentation, NS = W.P.BagPresentation, W.P.NS
    local config = { inventoryView = 5, inventoryRows = 6, windowPresentation = NS.BagsPresentation.WINDOW }
    local function Measure(columns)
        config.inventoryColumns = columns
        return W.S.BagsPreviewGeometry({}, config, 1600, 900, 24)
    end
    for _, columns in ipairs({ 8, 12, 14, 15, 20 }) do
        local g = Measure(columns)
        assert(g.sidebar * 2 + columns * 40 == g.width, "compact bag grid is off-center at " .. columns .. " columns")
        local resized = presentation.Resize({}, config, g, 624, g.height)
        assert(resized.columns == 15 and resized.width == 624, "centering changed the grip's column calculation")
    end
    config.inventoryView = NS.BagsView.CATEGORIES
    local categories = Measure(8)
    assert(categories.sidebar - 178 == categories.width - categories.sidebar - 8 * 40 - 12, "category rail lost its inset")
    config.windowPresentation = NS.BagsPresentation.PANEL
    local panel = Measure(8)
    assert(panel.sidebar == panel.rail + 16 and panel.width == panel.rail + 8 * 40 + 32, "panel grid moved")
    assert(V.maxScroll > 0 and V.next:IsEnabled(), "fixture needs a second page")
    Click(W, V.next)
    local page = V.scroll
    assert(page > 0, "Next must work without the wheel")
    W.Fire("INVENTORY_SEARCH_UPDATE")
    W.Settle()
    assert(V.scroll == page, "unchanged search jumped back to the first bag page")
    W.NativeSearch:SetText("Potion")
    W.Fire("INVENTORY_SEARCH_UPDATE")
    W.Settle()
    assert(V.scroll == 0, "new search did not start at the first page")
    assert(not W.CF:IsMouseWheelEnabled() and not W.CF:GetScript("OnMouseWheel"),
        "Suite claimed the whole native window for scrolling")
    assert(not V.wheel or not V.wheel:IsVisible(), "wheel scrolling should start off")
    assert(W.S.Set("bags", "bagWheel", true))
    W.Settle()
    local wheel = V.wheel
    local function CheckWheel(band)
        local _, _, _, x, y = wheel:GetPoint()
        assert(wheel:IsVisible() and wheel:IsMouseWheelEnabled() and x == V.geometry.sidebar
            and y == -V.geometry.top - band and wheel:GetWidth() == V.geometry.columns * 40
            and wheel:GetHeight() == V.visibleRows * 40, "wheel capture extends outside item rows")
        W.RunScript(wheel, "OnMouseWheel", -1)
        assert(V.scroll > 0 and V.previous:IsEnabled(), "wheel did not advance")
        W.RunScript(wheel, "OnMouseWheel", 1)
        assert(V.scroll == 0, "wheel did not return to the first row")
    end
    CheckWheel(0)
    assert(W.S.Set("bags", "inventoryColumns", 20))
    W.Settle()
    assert(V.maxScroll == 0 and not wheel:IsVisible(), "one-page bag still captures wheel input")
    assert(W.S.Set("bags", "inventoryRows", 4))
    W.Settle()
    CheckWheel(0)
    assert(W.S.Set("bags", "listView", true))
    W.Settle()
    CheckWheel(40)
    assert(W.S.Set("bags", "bagWheel", false))
    W.Settle()
    assert(not wheel:IsVisible(), "wheel still captures input after disabling")
    Click(W, V.next)
    assert(V.scroll > 0, "turning off the wheel disabled paging")
    Click(W, V.previous)
    assert(V.scroll == 0 and #W.errors == 0 and #W.taint == 0, "paging after disabling the wheel")
    assert(W.S.Set("bags", "bagWheel", true))
    W.Settle()
    CheckWheel(40)
    assert(W.S.Set("bags", "inventoryView", W.NS.BagsView.BLIZZARD_GRID))
    W.Settle()
    assert(not wheel:IsVisible() and not W.CF:IsMouseWheelEnabled(), "wheel leaked into the native grid")
end

-- Blizzard knows the combined bag's size before its first open assigns item buttons.
do
    local W = Harness.New(root, { client = flavor, config = { hideEmptySlots = true } })
    local view = W.NS.BagsView
    W.sizes[0], W.sizes[1], W.sizes[2], W.sizes[3], W.sizes[4] = 18, 12, 12, 12, 12
    W.Define(10, { name = "Potion", class = 0, maxStack = 20 })
    W.Put(0, 1, 10, 4)
    W.Apply()
    assert(W.P.InventoryView.active and not W.CF:IsShown() and W.CF:GetBagSize() == 66 and not next(W.CF.Items),
        "cold handoff fixture needs a closed bag with no assigned buttons")

    local function CheckNativeGrid()
        for _, button in W.CF:EnumerateValidItems() do
            local point, owner = button:GetPoint()
            assert(button:IsShown() and point == "BOTTOMRIGHT" and owner == W.CF, "native handoff lost a physical slot")
        end
        assert(not W.P.InventoryView.active and #W.errors == 0 and #W.taint == 0, "native handoff left Suite ownership or errors")
    end

    assert(W.S.Set("bags", "inventoryView", view.BLIZZARD_GRID))
    assert(not W.CF:IsShown() and not next(W.CF.Items), "changing the view built a closed bag")
    W.OpenBags()
    W.Settle()
    CheckNativeGrid()

    assert(W.S.Set("bags", "inventoryView", view.ALL))
    W.Settle()
    assert(not W.CF.Items[1]:IsShown(), "the Suite fixture did not hide empty slots")
    assert(W.S.Set("bags", "inventoryView", view.BLIZZARD_GRID))
    W.Settle()
    CheckNativeGrid()

    assert(W.S.Set("bags", "inventoryView", view.ALL))
    W.Settle()
    assert(not W.CF.Items[1]:IsShown(), "the populated fixture needs hidden Suite slots")
    W.CloseBags()
    assert(W.S.Set("bags", "inventoryView", view.BLIZZARD_GRID))
    W.EnterCombat()
    W.OpenBags()
    W.Settle()
    CheckNativeGrid()
    W.LeaveCombat()
    W.Settle()
    CheckNativeGrid()
    assert(#W.combatLayout == 0 and not W.P.InventoryView.restorePending, "native reopen left a protected layout or pending restore")

    assert(W.S.Set("bags", "inventoryView", view.ALL))
    W.Settle()
    -- The iterator can yield a valid index before its button has been assigned.
    W.CF.Items[2] = nil
    local reads = W.calls.info
    assert(W.S.Set("bags", "inventoryView", view.BLIZZARD_GRID))
    assert(W.calls.info == reads, "a partial native pool was handed to UpdateItems")
    -- A native generation can also refresh a bag that is already open.
    W.OpenBags()
    W.Settle()
    CheckNativeGrid()
end

for _, presentation in ipairs({ 1, 2 }) do
    local W = World({ inventoryView = 1, windowPresentation = presentation })
    local handle = assert(W.M.windows[W.CF].dragHandle)
    local portrait = W.CF.PortraitButton
    local onClick = handle:GetScript("OnClick")
    if onClick then W.Insecure(onClick, handle, "RightButton") end
    assert(not portrait:IsMenuOpen(), "right click opened the native Backpack sorting options")
    assert(not W.backpackRouter:IsMouseEnabled(), "the native title can still route mouse input to the dropdown")
    assert(handle:GetScript("OnDragStart"), "the heading lost its left drag handler")
    W.S.Set("bags", "enabled", false)
    W.Settle()
    assert(W.backpackRouter:IsMouseEnabled(), "disabling Suite Bags did not restore the native title router")
end

-- A native relayout also moves the slots the Suite has hidden during a search.
-- Once the query clears, every slot must return to the Suite grid.
do
    local W = World({ inventoryView = 1, hideEmptySlots = false })
    local V = W.P.InventoryView
    local positions = {}
    for _, button in W.CF:EnumerateValidItems() do
        assert(button:IsShown(), "the unfiltered slot is missing")
        positions[button] = { button:GetPoint() }
    end

    Search(V.smartSearch, "Potion")
    W.Settle()
    local hidden = 0
    for button in pairs(positions) do
        if not button:IsShown() then hidden = hidden + 1 end
    end
    assert(hidden == 6, "the search must hide the six non-matching slots")
    W.Native(function()
        W.CF:UpdateFrameSize()
        W.CF:UpdateItemLayout()
        UpdateContainerFrameAnchors()
    end)
    W.Settle()
    Search(V.smartSearch, "")
    W.Settle()

    for button, expected in pairs(positions) do
        local point, frame, relative, x, y = button:GetPoint()
        assert(button:IsShown(), "the cleared search left a slot hidden")
        assert(point == expected[1] and frame == expected[2] and relative == expected[3]
            and x == expected[4] and y == expected[5], "the cleared search left a slot at its native position")
    end
    assert(#W.errors == 0 and #W.taint == 0, "the search relayout raised an error or caused taint")
end

do
    local W = World({ inventoryView = 1, hideEmptySlots = false, mergeStacks = false })
    W.sizes[1], W.sizes[2] = 4, 3
    W.Put(1, 2, 40, 1)
    W.Put(2, 3, 10, 5)
    if flavor == "Forever" then
        local recent = W.P.InventoryIndex.Recent()
        recent.items[10] = GetServerTime()
        recent.order[1] = 10
        W.P.InventoryView.State().pinned[40] = true
        W.S.Set("bags", "sortMode", W.NS.BagsSort.QUALITY)
        W.S.Set("bags", "mergeStacks", true)
        W.S.Set("bags", "sortDirection", W.NS.BagsSortDirection.FROM_TOP)
    end
    W.OpenBags()
    W.Settle()
    local V = W.P.InventoryView
    if flavor == "Forever" then
        local rows = V.model.groupsByKey.all.displayRows
        assert(#rows == 15 and rows[1].item.button == V.index.buttons[1] and rows[2].item.button == V.index.buttons[2],
            "Forever One Bag keeps every native slot in place even for pinned, recent or identical items")
        assert(not V.model.groupsByKey.pinned and not V.model.groupsByKey.recent,
            "pinned and recent items must stay in their slots in One Bag")
    end
    local last = V.index.buttons[2002]
    local _, _, _, x, y = last:GetPoint()
    local function UseSlot(button)
        W.Native(button:GetScript("OnClick"), button, "LeftButton")
        W.Settle()
    end
    UseSlot(V.index.buttons[1002])
    UseSlot(last)
    local rows = V.model.groupsByKey.all.displayRows
    local _, _, _, dropX, dropY = last:GetPoint()
    assert(W.Item(2, 2).id == 40 and rows[14].item.button == last and dropX == x and dropY == y,
        "the last native slot must stay under the drop position after a manual move")
    local pickups = #W.calls.pickups
    if flavor == "Forever" then
        -- Model displaced stacks returning to the original slot on ClearCursor.
        local pickup = C_Container.PickupContainerItem
        C_Container.PickupContainerItem = function(bag, slot)
            local held = W.cursor
            pickup(bag, slot)
            if held and W.cursor then W.cursor.from = held.from end
        end
        ClearCursor = function()
            local held = assert(W.cursor)
            W.Put(held.from[1], held.from[2], held.id, held.count)
            W.cursor = nil
            W.BagChanged(held.from[1])
        end
        -- Cursor links can differ from slot links, and the second bag's item
        -- may have arrived before the client loaded its metadata.
        local cursorInfo = GetCursorInfo
        GetCursorInfo = function()
            local kind, id = cursorInfo()
            if kind then return kind, id, "cursor:" .. id end
        end
        W.Define(10, { name = "Potion", class = 0, maxStack = 20, cached = false })
        W.S.Set("bags", "sortDirection", W.NS.BagsSortDirection.BLIZZARD)
        W.sortRightToLeft = true
        C_Container.SortBags = function() error("Blizzard cleanup is broken in Forever") end
    end
    Click(W, V.cleanup)
    W.Settle()
    local occupied
    if flavor == "Forever" then
        assert(#W.calls.pickups > pickups and not W.cursor, "One Bag cleanup must move items using the Suite sorter")
        assert(W.Item(0, 4).id == 40 and W.Item(0, 5).id == 40, "equipment is grouped after consumables")
        occupied = 5
        local potionCount = 0
        for slot = 1, 3 do
            assert(W.Item(0, slot).id == 10, "potions belong together at the start of the grid")
            potionCount = potionCount + W.Item(0, slot).count
        end
        assert(potionCount == 15, "cleanup preserves every item")
    else
        assert(W.calls.cleanup == 1 and #W.calls.pickups == pickups and not W.cursor,
            "Mainline Cleanup must call Blizzard once without picking up items")
        assert(W.Item(2, 2).id == 40, "the view waits for actual native slot updates")
        occupied = 3
        W.Put(0, 1, 40, 1)
        W.Put(0, 2, 40, 1)
        W.Put(0, 3, 10, 15)
        W.items[2][2], W.items[2][3] = nil, nil
        W.Fire("BAG_UPDATE", 0)
        W.Fire("BAG_UPDATE", 2)
        W.Native(function() W.CF:UpdateItems() end)
        W.Settle()
        assert(V.model.groupsByKey.all.displayRows[3].count == 15)
    end
    rows = V.model.groupsByKey.all.displayRows
    assert(#rows == 15)
    for i = 1, #rows do
        assert((rows[i].item.itemID ~= nil) == (i <= occupied), "free slots must follow the occupied slots")
    end
    pickups = #W.calls.pickups
    if flavor == "Forever" then
        Click(W, V.cleanup)
        W.Settle()
        assert(#W.calls.pickups == pickups, "already sorted slots require no moves")
    end
    UseSlot(V.index.buttons[flavor == "Forever" and 4 or 1])
    UseSlot(last)
    W.Advance(10)
    W.BagChanged(2)
    W.Settle()
    assert(W.Item(2, 2).id == 40 and V.model.groupsByKey.all.displayRows[14].item.button == last,
        "a later manual move stays where it was placed")
    Click(W, V.tabs[W.NS.BagsView.BY_BAG])
    W.Settle()
    local individual = V.model.groupsByKey["bag:2"].displayRows
    if flavor == "Forever" then
        assert(V.model.groupsByKey.pinned and V.model.groupsByKey.recent, "the other views retain item grouping")
        assert(W.Item(2, 2).id == 40, "grouping in another view does not move items")
    else
        assert(not individual[1].item.itemID and individual[2].item.itemID == 40, "By bag retains physical slot order")
    end
    assert(W.calls.cleanup == (flavor ~= "Forever" and 1 or nil) and not W.cursor and #W.errors == 0 and #W.taint == 0,
        "bag updates and timers must not reissue cleanup")
end

local function Menus(W)
    local rows = {}
    local menu = {}
    function menu:CreateTitle() end
    function menu:CreateDivider() end
    function menu:CreateButton(label, action)
        rows[label] = action
        return self
    end
    function menu:SetEnabled() end
    W.P.BagFilterMenu.Show = function(owner, generator)
        for label in pairs(rows) do rows[label] = nil end
        generator(owner, menu)
    end
    return rows
end

for _, presentation in ipairs({ 1, 2 }) do
    local W = World({ inventoryView = 3, windowPresentation = presentation, showPinned = true, showRecent = true }, true)
    local V, modes = W.P.InventoryView, W.NS.BagsView
    local menus = Menus(W)
    assert(V.sidebar:IsVisible() and V.sidebarToggle:IsVisible(), "category controls are missing")
    local expanded = V.geometry.width
    Click(W, V.sidebarToggle)
    W.Settle()
    assert(W.config.collapseCategorySidebar and not V.sidebar:IsVisible() and V.geometry.width < expanded,
        "collapsing the category sidebar did not reclaim its width")
    assert(V.selected == "all" and not V.model.flat, "collapsing the sidebar changed the grouping mode")
    Click(W, V.manage)
    assert(menus["One bag"], "the gear has no one-bag entry")
    menus["One bag"]()
    W.Settle()
    assert(W.config.inventoryView == modes.SINGLE and V.model.flat and #V.model.groups == 1,
        "one bag did not flatten the inventory")
    assert(not V.sidebar:IsVisible() and not V.sidebarToggle:IsVisible() and not V.tabs[modes.ALL]:IsVisible(),
        "single view retained category and view controls")
    assert(V.model.layout[1].row and V.model.layout[1].line == 0, "single view inserted a section header")
    assert(W.P.ReagentInventory.active, "single view did not integrate the equipped reagent bag")
    W.EnterCombat()
    W.LeaveCombat()
    W.Settle()
    assert(V.model.flat and #W.taint == 0 and #W.combatLayout == 0, "one bag lost its combat recovery")
    Click(W, V.manage)
    local sectionedLabel = W.NS.Client.isForever and "One bag, reagent bag and keyring" or "One bag with reagent section"
    assert(menus[sectionedLabel], "the gear did not show the catalog's sectioned view label")()
    W.Settle()
    assert(W.config.inventoryView == modes.REAGENT_SECTION and V.model.groupsByKey.reagentBag,
        "the labelled option did not open the sectioned view")
    Click(W, V.manage)
    assert(menus["Categories"], "one bag has no way back to categories")
    menus["Categories"]()
    W.Settle()
    assert(not V.sidebar:IsVisible() and V.sidebarToggle:IsVisible(), "the profile forgot the collapsed sidebar")
    Click(W, V.sidebarToggle)
    W.Settle()
    assert(V.sidebar:IsVisible() and V.tabs[modes.CATEGORIES]:IsVisible(), "could not restore the category sidebar")
end

-- The settings can change the view under a sidebar filter: without the sidebar
-- nothing could undo it.
do
    local W = World({ inventoryView = 3, showPinned = true, showRecent = true, hideEmptySlots = false })
    local V, modes, recent = W.P.InventoryView, W.NS.BagsView, W.P.InventoryIndex.Recent()
    W.moduleState.pinned[40] = true
    recent.items[10], recent.order[1] = GetServerTime(), 10
    for _, view in ipairs({ modes.BY_BAG, modes.ALL }) do
        for _, key in ipairs({ "pinned", "recent" }) do
            assert(W.S.Set("bags", "inventoryView", modes.CATEGORIES))
            W.Settle()
            local row
            for _, button in ipairs(V.buttons) do
                if button:IsShown() and button.categoryKey == key then row = button end
            end
            Click(W, assert(row, "the sidebar has no " .. key))
            W.Settle()
            W.BagChanged(0)
            W.Settle()
            assert(V.selected == key, "a refresh dropped the filter of a shown sidebar")
            assert(W.S.Set("bags", "inventoryView", view))
            W.Settle()
            for _, why in ipairs({ "after the view change", "after reopening" }) do
                local hidden = 0
                for _, button in W.CF:EnumerateValidItems() do
                    if not button:IsShown() then hidden = hidden + 1 end
                end
                assert(V.selected == "all" and hidden == 0, key .. " still filters view " .. view .. " " .. why .. ": "
                    .. hidden .. " slots hidden")
                W.CloseBags()
                W.OpenBags()
                W.Settle()
            end
        end
    end
end

do
    local W = World({ inventoryView = 5 })
    local V = W.P.InventoryView
    local menus = Menus(W)
    local recorded = GetServerTime()
    W.S.InventoryArchive = {
        active = true,
        RecordedAt = function() return recorded end,
        RecordedCharacters = function() return { { guid = "alt", address = "Alt", bags = recorded } } end,
        VisitRecorded = function(_, _, _, visit) visit(10, 7); return recorded end,
    }
    W.S.BagsToolsChanged()
    W.Settle()
    assert(V.archiveButton and V.archiveButton:IsVisible(), "the archive has no direct character picker")
    Click(W, V.archiveButton)
    local action
    for label, callback in pairs(menus) do
        if label:match("^Bags %(") then action = callback end
    end
    assert(action, "the direct picker did not list the recorded character")
    action()
    W.Settle()
    assert(W.P.BagOffline.Active() and V.model.flat, "the character picker did not open its read-only inventory")
    Click(W, V.archiveButton)
    menus["Back to live items"]()
    W.Settle()
    assert(not W.P.BagOffline.Active(), "the picker did not return to the live bags")
end

-- A cleared search box leaves "" or blanks behind: kept positions still survive a removal.
do
    local W = World({ inventoryView = 2, sortMode = 1, holdGrid = true, hideEmptySlots = true, mergeStacks = false,
        showRecent = false })
    local V = W.P.InventoryView
    local function Column()
        for _, cell in ipairs(V.model.layout) do
            if cell.row and cell.row.item.itemID == 40 then return cell.column end
        end
    end
    for slot, cleared in ipairs({ "", "  " }) do
        Search(V.smartSearch, "Trinket")
        W.Settle()
        assert(Column() == 0, "an active search kept the gaps of its hidden items")
        Search(V.smartSearch, cleared)
        W.Settle()
        local column = Column()
        W.items[0][slot] = nil
        W.BagChanged(0)
        W.Settle()
        assert(column > 0 and Column() == column, "a cleared search let the grid close the gap of a removed item")
    end
end

-- An item lookup that failed is asked again when the bags reopen, not before.
do
    local W = World({ inventoryView = 1 })
    local recorded = GetServerTime()
    W.Define(20, { name = "Alt helm", cached = false })
    C_Item.GetItemIconByID = function() return 1 end
    W.S.InventoryArchive = {
        active = true,
        RecordedAt = function() return recorded end,
        RecordedCharacters = function() return {} end,
        VisitRecorded = function(_, _, _, visit) visit(20, 1); return recorded end,
    }
    local offline = W.P.BagOffline
    local function Show()
        assert(offline.Enter("alt", "bank", "Alt"))
        W.Settle()
        return offline.Items()[1]
    end
    Show()
    W.Fire("GET_ITEM_INFO_RECEIVED", 20, false)
    W.Settle()
    offline.Leave()
    Show()
    assert(W.requested[20] == 1, "a failed item lookup was repeated while the bags stayed open")
    W.CloseBags()
    W.OpenBags()
    W.Settle()
    local item = Show()
    assert(W.requested[20] == 2 and not item.loaded, "reopening the bags did not ask for the failed item again")
    W.data[20].cached = true
    W.Fire("GET_ITEM_INFO_RECEIVED", 20, true)
    W.Settle()
    assert(item.loaded and item.name == "Alt helm", "the recorded item kept its number after its data arrived")
end

if flavor ~= "Forever" then
    Syndicator = { API = {
        IsReady = function() return true end,
        GetAllCharacters = function() return { "Alt-Realm" } end,
        GetByCharacterFullName = function()
            return { details = {}, bags = { { slots = { { itemLink = "item:40", itemCount = 1 } } } } }
        end,
    } }
    local W = World({ inventoryView = 1, useSyndicator = true })
    local V, offline = W.P.InventoryView, W.P.BagOffline
    local menus = Menus(W)
    Click(W, V.archiveButton)
    for label, callback in pairs(menus) do
        if label:match("^Alt%-Realm") then callback() end
    end
    W.Settle()
    assert(offline.Active() and not V.index.buttons[1]:IsVisible(), "the other character's inventory did not open")
    assert(W.S.Set("bags", "useSyndicator", false))
    W.Settle()
    assert(not offline.Active() and V.index.buttons[1]:IsVisible(),
        "switching Syndicator off left the other character's inventory in the bags")
    Syndicator = nil
end

do
    local W = World({ inventoryView = 1, showRecent = true })
    local V, index = W.P.InventoryView, W.P.InventoryIndex
    local menus, clears = Menus(W), 0
    index.ClearRecent = function(recent)
        assert(type(recent.order) == "table", "the gear did not target the recent-item list")
        clears = clears + 1
    end
    Click(W, V.manage)
    assert(menus["Edit categories"] and menus["Clear recent items"] and not V.clearRecent,
        "the gear did not consolidate category and recent-item actions")
    menus["Clear recent items"]()
    assert(clears == 1, "the gear did not clear recent items")
    W.EnterCombat()
    menus["Clear recent items"]()
    assert(clears == 1, "a stale menu action cleared recent items in combat")
    W.LeaveCombat()
    local active = W.P.BagOffline.Active
    W.P.BagOffline.Active = function() return true end
    menus["Clear recent items"]()
    assert(clears == 1, "a stale menu action cleared recent items in the archive")
    Click(W, V.manage)
    assert(menus["Edit categories"] and not menus["Clear recent items"], "the archive offered to clear live recent items")
    W.P.BagOffline.Active = active
    W.S.Set("bags", "showRecent", false)
    W.Settle()
    Click(W, V.manage)
    assert(menus["Edit categories"] and not menus["Clear recent items"], "the gear displayed a disabled recent-items feature")
end

-- Item tools act on live slots alone: the gear names them only where the toolbar does.
do
    local W = World({ inventoryView = 1, bagTools = true })
    local at, V, offline, menus = GetServerTime(), W.P.InventoryView, W.P.BagOffline, Menus(W)
    W.S.InventoryArchive = { active = true, RecordedAt = function() return at end,
        RecordedCharacters = function() return {} end,
        VisitRecorded = function(_, _, _, visit) visit(10, 7); return at end }
    C_SpellBook.IsSpellKnown = function() return true end
    local function Offered(live)
        Click(W, V.manage)
        assert(menus["Edit categories"] and V.bagToolButton:IsVisible() == live, "the recorded inventory did not switch the toolbar")
        assert((menus["Lock or unlock items"] ~= nil) == live
            and (menus["Disenchant or pick locks"] ~= nil) == (live and flavor ~= "Forever"),
            "the gear offers item tools where they do nothing")
    end
    Offered(true)
    assert(offline.Enter("alt", "bags", "Alt"))
    W.Settle()
    Offered(false)
    offline.Leave()
    W.Settle()
    Offered(true)
end

do
    local W = World({ inventoryView = 3, bankView = 4, mergeStacks = true })
    local V = W.P.InventoryView
    local menus = Menus(W)
    local moved, archiveScope, sortOpened
    W.S.instances.bankTransfer = {
        CanBatch = function() return BankFrame:IsShown(), BankFrame:GetActiveBankType() end,
        Batch = function(_, items, direction) moved = { items = items, direction = direction } end,
    }
    W.S.InventoryArchive = { active = true, Browse = function(_, scope) archiveScope = scope end }
    W.P.InventoryActions.SortMenu = function() sortOpened = true end

    Click(W, V.filterButton)
    assert(not menus["Deposit matching stacks"], "closed bank exposed a transfer action")
    menus["Inventory archive"]()
    menus["Sort bag slots"]()
    assert(archiveScope == "bags" and sortOpened, "bag actions were not available in the search menu")

    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    Click(W, V.filterButton)
    assert(not menus["Deposit matching stacks"], "an unfiltered inventory would transfer by default")
    Search(V.smartSearch, "Potion")
    Click(W, V.filterButton)
    assert(not menus["Deposit matching stacks"], "stale search results were offered for transfer")
    W.Settle()
    Click(W, V.filterButton)
    menus["Deposit matching stacks"]()
    assert(moved.direction == "deposit" and #moved.items == 2, "expected both physical matching stacks")
    assert(moved.items[1].slot ~= moved.items[2].slot and moved.items[2].itemID == 10, "unexpected deposit candidates")
    assert(V.transferButton and V.transferButton:IsVisible(), "bank search has no direct transfer")
    moved = nil
    Click(W, V.transferButton)
    assert(moved and #moved.items == 2, "direct transfer did not use the same scope")
    moved = nil
    Search(V.smartSearch, "Trinket")
    Click(W, V.transferButton)
    assert(not moved, "direct transfer accepted a search that had not been laid out")

    Search(V.smartSearch, "")
    W.Settle()
    for _, group in ipairs(V.model.groups) do
        if group.key ~= "all" and group.rows[1] and group.rows[1].item.itemID == 10 then V.selected = group.key break end
    end
    V.Request()
    W.Settle()
    Click(W, V.filterButton)
    menus["Deposit matching stacks"]()
    assert(moved.direction == "deposit" and #moved.items == 2, "selected category included a different item's stack")

    local B = assert(W.P.BankInventory)
    assert(B.active and B.frame:IsShown(), "organized bank did not open")
    if flavor == "Forever" then
        for _, button in ipairs(B.buttons) do
            if button:IsShown() and button.record.bag == 12 then W.P.BankActions.Enter(button) end
        end
    end
    W.EnterCombat()
    assert(not B.active and not B.frame:IsShown(), "organized bank covered the native bank in combat")
    W.LeaveCombat()
    W.Settle()
    assert(B.active and B.frame:IsShown(), "organized bank did not recover after combat")
    Search(B.smartSearch, "Potion")
    W.Settle()
    assert(B.transferButton and B.transferButton:IsVisible(), "bank search has no direct withdrawal")
    moved = nil
    Click(W, B.transferButton)
    assert(moved and moved.direction == "withdraw" and #moved.items == 1, "direct withdrawal chose the wrong stacks")
    Click(W, B.filterButton)
    menus["Withdraw matching stacks"]()
    assert(moved.direction == "withdraw" and #moved.items == 1 and moved.items[1].bag == 6, "bank search chose the wrong stacks")
    menus["Inventory archive"]()
    assert(archiveScope == "bank", "bank launcher opened the wrong archive scope")
    W.CloseBank()
    W.Settle()
    assert(not B.active and not B.watching, "closed bank kept its update subscriptions")
    W.S.instances.lootVendorRules = {
        CanSellMatches = function() return MerchantFrame:IsShown() and MerchantFrame.selectedTab == 1 end,
        SellMatches = function(_, items) moved = { items = items, direction = "sell" } end,
    }
    MerchantFrame.selectedTab = 1
    MerchantFrame:Show()
    W.Fire("MERCHANT_SHOW")
    Search(V.smartSearch, "Potion")
    W.Settle()
    assert(V.transferButton:IsVisible(), "marked search has no direct merchant action")
    moved = nil
    Click(W, V.transferButton)
    assert(moved and moved.direction == "sell" and #moved.items == 2, "merchant action did not use the current search")
    moved = nil
    MerchantFrame.selectedTab = 2
    Click(W, V.transferButton)
    assert(not moved, "stale merchant action used items from the buyback tab")
    assert(#W.errors == 0 and #W.taint == 0, "modeled native bank failure")
end

do
    local W = World({ inventoryView = 3, showRecentGains = true, showRecent = true, mergeStacks = true })
    local index = W.P.InventoryIndex
    local recent = index.Recent()
    index.ClearRecent(recent)
    W.Put(0, 1, 10, 5)
    W.BagChanged(0)
    W.Settle()
    local gains = assert(recent.gains and recent.gains[10], "a new item was not counted")
    assert(gains.count == 11 and gains.added == 1, "existing stack pickup recorded the wrong quantity")
    W.Put(0, 1, 10, 2)
    W.Put(0, 2, 10, 9)
    W.BagChanged(0)
    W.Settle()
    assert(recent.gains[10] == gains, "moving items between stacks counted as a pickup")
    W.S.Set("bags", "recentNewTypesOnly", true)
    W.Settle()
    assert(not W.P.InventoryView.model.groupsByKey.recent, "a gain of an already owned stack was kept in Recent")
    W.P.BagRecentCounts.Event(W.M.config, "TRADE_ACCEPT_UPDATE", 1, 1)
    W.Put(0, 1, 10, 3)
    W.BagChanged(0)
    W.Settle()
    assert(recent.gains[10].fromTransfer and W.P.InventoryView.model.groupsByKey.recent,
        "an accepted transfer did not stay in Recent")

    W.Define(11, { name = "Tonic", class = 0, maxStack = 20, equipLoc = NO_SLOT })
    W.Put(0, 4, 11, 1)
    W.BagChanged(0)
    W.Settle()
    W.Put(0, 4, 11, 2)
    W.BagChanged(0)
    W.Settle()
    assert(recent.gains[11].added == 2 and W.P.InventoryView.model.groupsByKey.recent,
        "a repeat pickup lost part of the recent gain")

    W.worn[16] = "item:40"
    W.items[0][3] = nil
    W.BagChanged(0)
    W.Settle()
    W.worn[16] = nil
    W.Put(0, 3, 40, 1)
    W.BagChanged(0)
    W.Settle()
    assert(not recent.gains[40], "unequipping an item was counted as a new gain")

    W.EnterCombat()
    W.Put(0, 4, 11, 3)
    W.BagChanged(0)
    assert(recent.gains[11].added == 2, "the count advanced while bags were restricted")
    W.LeaveCombat()
    W.Settle()
    assert(recent.gains[11].added == 3, "the count did not reconcile after combat")
end

-- Loot with "Skip stacks I already carry" off and on: more of a carried stack is left out, everything else
-- is not. The client may or may not flag a stack as new that only grew.
for _, skip in ipairs({ false, true }) do
    for _, flagged in ipairs({ true, false }) do
        local W = World({ inventoryView = 3, showRecent = true, mergeStacks = true, recentNewTypesOnly = skip })
        W.Define(11, { name = "Tonic", class = 0, maxStack = 20, equipLoc = NO_SLOT })
        W.Define(12, { name = "Throwing axe", class = 2, maxStack = 200, equipLoc = "INVTYPE_THROWN" })
        W.Define(13, { name = "Charm", class = 15, equipLoc = NO_SLOT })
        W.Put(0, 4, 12, 50)
        W.Put(0, 5, 13, 1)
        W.BagChanged(0)
        W.Settle()
        W.P.InventoryIndex.ClearRecent(W.P.InventoryIndex.Recent())
        W.BagChanged(0)
        W.Settle()
        assert(not W.P.InventoryView.model.groupsByKey.recent, "something was recent before the loot")

        W.Put(0, 1, 10, 5)
        W.Put(0, 4, 12, 51)
        W.Put(0, 6, 13, 1)
        W.Put(0, 7, 11, 1)
        W.newItems[1], W.newItems[4], W.newItems[6], W.newItems[7] = flagged, flagged, true, true
        W.BagChanged(0)
        W.Settle()
        local names = {}
        for _, row in ipairs(W.P.InventoryView.model.groupsByKey.recent.rows) do names[row.item.name] = true end
        local where = " (skip=" .. tostring(skip) .. ", grown stacks flagged as new=" .. tostring(flagged) .. ")"
        assert(names.Tonic, "a new kind of item is not recent" .. where)
        assert(names.Charm, "an item that does not stack is not recent" .. where)
        assert((names.Potion == true) == (flagged and not skip), "one more potion: recent=" .. tostring(names.Potion) .. where)
        assert(names["Throwing axe"] or not flagged, "stackable equipment is not recent" .. where)
        assert(#W.errors == 0, W.errors[1])
    end
end

-- What the player takes off is no pickup, on Retail also from the first and last profession slot.
do
    local retail = flavor == "Mainline"
    local W = World({ inventoryView = 3, showRecent = true, mergeStacks = true })
    local worn = retail and { 10, 19, 20, 30 } or { 10, 19 }
    for _, slot in ipairs(worn) do
        W.Define(100 + slot, { name = "Worn " .. slot, class = 4, equipLoc = "INVTYPE_HAND" })
        W.worn[slot] = "item:" .. 100 + slot
    end
    W.BagChanged(0)
    W.Settle()
    assert(not W.professionReads, "profession slots were read while pickups are not counted")
    W.S.Set("bags", "showRecentGains", true)
    W.Settle()
    local recent = W.P.InventoryIndex.Recent()
    for index, slot in ipairs(worn) do
        W.worn[slot] = nil
        W.Put(0, 3 + index, 100 + slot, 1)
        W.Fire("PLAYER_EQUIPMENT_CHANGED", slot, true)
        W.BagChanged(0)
        W.Settle()
        assert(not (recent.gains and recent.gains[100 + slot]) and not recent.items[100 + slot],
            "an item taken off slot " .. slot .. " counted as a pickup")
    end
    W.Put(0, 8, 100 + worn[#worn], 1)
    W.BagChanged(0)
    W.Settle()
    local gain = recent.gains[100 + worn[#worn]]
    assert(gain.added == 1 and gain.count == 2, "a second piece of the same gear was not counted as a pickup")
    assert(W.professionReads == (retail and 1 or nil), "the profession slots were not read exactly once on Retail only")
end


-- A pickup joins the earlier ones only as long as those are recent, also while the bag stays closed.
for pause, text in pairs({ [3600] = "0 + 12", [3601] = "10 + 2" }) do
    local W = World({ inventoryView = 3, showRecentGains = true, showRecent = true, recentHours = 1 })
    W.Define(11, { name = "Tonic", class = 0, maxStack = 20, equipLoc = NO_SLOT })
    W.CloseBags()
    W.Put(0, 4, 11, 10)
    W.BagChanged(0)
    W.Settle()
    W.serverTime = GetServerTime() + pause
    W.Put(0, 4, 11, 12)
    W.BagChanged(0)
    W.Settle()
    W.OpenBags()
    W.Settle()
    local shown = W.P.InventoryView.model.groupsByKey.recent.rows[1].recentCountText
    assert(shown == text, "a pickup " .. pause .. " s after the last one shows " .. tostring(shown) .. ", not " .. text)
    assert(W.S.Set("bags", "recentNewTypesOnly", true))
    W.Settle()
    local grouped = W.P.InventoryView.model.groupsByKey.recent ~= nil
    assert(grouped == (pause == 3600), "skip-existing after " .. pause .. " s: recent=" .. tostring(grouped))
end

print("bag workflows: title routing, bag settings, filtered transfers, archive navigation and bank lifecycle passed (" .. flavor .. ")")
