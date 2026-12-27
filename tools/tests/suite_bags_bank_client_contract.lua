-- The Suite bank view with the FULL Bags TOC loaded (client model of
-- suite_bags_harness.lua): the mode switch leaves Blizzard's bank controls
-- free, item actions never drive BankFrame, refunds are confirmed, arriving
-- item data reads no tab again and renamed tabs show their new names.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")

local function Overlaps(W, a, b)
    local al, ab, aw, ah = W.Rect(a)
    local bl, bb, bw, bh = W.Rect(b)
    return al < bl + bw and bl < al + aw and ab < bb + bh and bb < ab + ah
end

local function Bank(options)
    local W = H.New(root, options)
    W.sizes[0], W.sizes[6], W.sizes[12] = 4, 6, 6
    W.bankTabs[Enum.BankType.Character] = { { ID = 6, name = "Bank tab" } }
    W.bankTabs[Enum.BankType.Account] = { { ID = 12, name = "Warband tab" } }
    W.Define(10, { name = "Potion", class = 0, maxStack = 20 })
    W.Define(40, { name = "Vendor trinket", class = 15 })
    W.Put(6, 1, 10, 4)
    W.Put(12, 1, 10, 6)
    W.Put(0, 1, 40, 1, { refundable = true })
    W.Apply()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    return W
end

local function Button(W, bag, slot)
    for _, button in ipairs(W.P.BankInventory.buttons) do
        local record = button.record
        if button.shown and record and record.bag == bag and record.slot == slot then return button end
    end
end

local function Click(W, button, mouseButton) W.Insecure(button.scripts.OnClick, button, mouseButton or "LeftButton") end

---------------------------------------------------------------- the mode switch
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = Bank({ client = client, config = { bankView = 1 } })
    local bank, B = W.BankFrame, W.P.BankInventory
    assert(B.modeButton and B.modeButton.shown, "the bank view switch is missing in Blizzard's own bank view")
    assert(not Overlaps(W, B.modeButton, bank.BankItemSearchBox)
        and not Overlaps(W, B.modeButton, bank.BankPanel.AutoSortButton),
        "the bank view switch covers Blizzard's bank search box or Clean Up button")
    -- Camelot's visible panel is narrower than the outer BankFrame.
    W.Native(function()
        bank:SetWidth(738)
        bank:SetScale(1.28)
    end)
    local panelLeft, panelBottom, panelWidth = W.Rect(bank.BankPanel)
    local top = panelBottom + 2 * bank:GetEffectiveScale()
    local function BelowPanel(button)
        local left, bottom, width, height = W.Rect(button)
        return button:IsVisible() and left >= panelLeft and left + width <= panelLeft + panelWidth
            and math.abs(bottom + height - top) < 0.001
    end
    assert(BelowPanel(B.modeButton), client .. " bank view switch is outside the visible bank panel's width")
    Click(W, B.modeButton)
    W.Settle()
    assert(B.active and BelowPanel(B.modeButton) and BelowPanel(B.listButton)
        and not Overlaps(W, B.modeButton, B.listButton), "organized bank view switches are missing or overlap")
    Click(W, B.listButton)
    W.Settle()
    assert(W.P.BagsModule.config.bankListView == true, "the bank list switch does not change the view")
end

---------------------------------------------------------------- item actions
do
    local W = Bank({ config = { bankView = 4 } })
    local B = W.P.BankInventory
    assert(B.active and B.frame.shown, "the Suite bank view did not open")
    local warband = Button(W, 12, 1)
    Click(W, warband)
    assert(not W.cursor and W.errors[#W.errors]:find("Warband Bank", 1, true),
        "a warband item must not move while Blizzard's Bank tab is selected")
    -- Hovering it out of combat lays one secure overlay over it that clicks
    -- Blizzard's Warband Bank tab from secure code, then picks the item up.
    W.RunScript(warband, "OnEnter")
    local tab = assert(W.P.BankActions.tabOverlay, "hovering a warband item attached no secure tab overlay")
    assert(tab.protected and tab.parent == W.UIParent and tab.shown and tab.points[1][2] == warband
        and tab:GetAttribute("type1") == "click" and tab:GetAttribute("useOnKeyDown") == false
        and tab:GetAttribute("clickbutton1") == W.BankFrame:GetTabButton(2),
        "the tab overlay is not a secure Warband Bank tab click over the hovered item")
    assert(tab.stateDrivers and tab.stateDrivers.visibility == "[combat] hide", "the tab overlay shows in combat")
    -- Moving onto the overlay keeps the item's tooltip.
    W.RunScript(tab, "OnEnter")
    assert(W.GameTooltip.owner == warband, "the tab overlay hid the warband item's tooltip")
    W.SecureClick(tab)
    assert(W.BankFrame:GetActiveBankType() == Enum.BankType.Account and W.cursor and W.cursor.id == 10,
        "clicking a warband item did not switch to the Warband Bank tab and pick it up")
    assert(not tab.shown and #tab.points == 0 and W.calls.setTab == 1 and #W.taint == 0,
        "the tab switch ran from Suite code or the overlay stayed on the item: " .. table.concat(W.taint, ", "))
    -- With the Warband Bank tab selected no overlay is needed.
    W.RunScript(warband, "OnEnter")
    assert(not tab.shown, "the tab overlay attached while the Warband Bank tab was selected")
    Click(W, warband)
    assert(not W.cursor and W.Item(12, 1).id == 10, "the item goes back on a second click")
    -- A refundable item entering the warband bank asks first.
    W.cursor = { id = 40, link = "item:40", count = 1, refundable = true, location = { bag = 0, slot = 1 } }
    local empty = Button(W, 12, 2)
    local pickups = #W.calls.pickups
    Click(W, empty)
    assert(#W.calls.pickups == pickups and W.cursor, "a refundable item entered the warband bank unasked")
    local confirm
    for _, frame in ipairs(W.frames) do
        if frame.text == END_REFUND then confirm = frame.parent end
    end
    assert(confirm and confirm.shown, "the refund question did not show Blizzard's END_REFUND text")
    local okay
    for _, child in ipairs(confirm.children) do if child.text == OKAY then okay = child end end
    W.Insecure(okay.scripts.OnClick, okay, "LeftButton")
    assert(#W.calls.pickups == pickups + 1 and W.Item(12, 2) and W.Item(12, 2).id == 40,
        "accepting the refund question must deposit the item")
    Click(W, Button(W, 6, 1), "RightButton")
    assert(W.calls.uses[#W.calls.uses][1] == 6, "a right click must withdraw the item")
    -- Splitting uses the Suite panel; Blizzard's split window stays closed.
    W.modified = "SPLITSTACK"
    Click(W, Button(W, 6, 1))
    W.modified = nil
    assert(W.P.StackSplitter.frame.shown and not StackSplitFrame:IsShown(),
        "a Suite bank stack must split in the Suite panel")
    -- Standing alone the panel takes any amount, like Blizzard's split
    -- window: arrows step it and a typed number sets it, within the stack.
    local panel = W.P.StackSplitter
    local function Child(text)
        for _, child in ipairs(panel.frame.children) do if child.text == text then return child end end
        error("no split panel control " .. text)
    end
    assert(panel.box.shown and panel.frame.height == 97 and panel.amount == 1 and panel.box.text == "1",
        "the Suite bank split panel offers no free amount")
    W.Insecure(Child(">").scripts.OnClick, Child(">"), "LeftButton")
    assert(panel.amount == 2 and panel.box.text == "2" and panel.take.text == "Pick up 2", "the up arrow did not step")
    panel.box.text = "3"
    W.Insecure(panel.box.scripts.OnTextChanged, panel.box, true)
    assert(panel.amount == 3 and panel.box.text == "3" and panel.take.text == "Pick up 3", "a typed amount was ignored")
    panel.box.text = "9"
    W.Insecure(panel.box.scripts.OnTextChanged, panel.box, true)
    assert(panel.amount == 4 and panel.box.text == "4", "a typed amount above the stack was not clamped")
    W.Insecure(Child("<").scripts.OnClick, Child("<"), "LeftButton")
    assert(panel.amount == 3, "the down arrow did not step")
    W.Insecure(panel.take.scripts.OnClick, panel.take, "LeftButton")
    assert(W.cursor and W.cursor.count == 3 and not panel.frame.shown, "the chosen amount was not picked up")
    W.cursor = nil
    assert(W.calls.setTab == 1 and #W.taint == 0,
        "Suite bank actions drove BankFrame or Blizzard's split window: " .. table.concat(W.taint, ", "))
    -- PLAYER_REGEN_DISABLED comes before the lockdown: the overlay lets go.
    W.BankFrame.BankPanel.bankType = Enum.BankType.Character
    local tab = W.P.BankActions.tabOverlay
    W.RunScript(Button(W, 12, 1), "OnEnter")
    assert(tab.shown, "the tab overlay did not attach again")
    W.Fire("PLAYER_REGEN_DISABLED")
    assert(not tab.shown and #tab.points == 0, "the combat start left the tab overlay on the bank view")
    W.combat = true
    W.RunScript(Button(W, 12, 1), "OnEnter")
    assert(not tab.shown, "a hover in combat attached the tab overlay")
    W.combat = false
    -- Closing the bank releases it too.
    W.RunScript(Button(W, 12, 1), "OnEnter")
    W.Native(function() W.BankFrame:Hide() end)
    assert(not tab.shown and #tab.points == 0, "a closed bank kept the tab overlay")
end

---------------------------------------------------------------- the native bag split can still be open behind the bank split
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = Bank({ client = client, config = { bankView = 2, stackSplitter = false } })
    W.Define(11, { name = "Flask", class = 0, maxStack = 20 })
    W.Put(0, 2, 11, 8)
    W.BagChanged(0)
    W.OpenBags()
    W.Settle()
    local bag, bank, panel = nil, Button(W, 6, 1), W.P.StackSplitter
    for _, button in W.CF:EnumerateValidItems() do
        if button:GetBagID() == 0 and button:GetID() == 2 then bag = button end
    end
    assert(bag:IsVisible() and bank:IsVisible())
    W.ShiftClick(bag)
    W.ShiftClick(bank)
    assert(StackSplitFrame:IsShown() and StackSplitFrame.owner == bag and panel.owner == bank and panel.box:IsVisible())
    panel.box.text = "3"
    W.Insecure(panel.box.scripts.OnTextChanged, panel.box, true)
    assert(panel.amount == 3 and W.P.Suite.Set("bags", "stackSplitter", true))
    W.Settle()
    assert(panel.owner == bank and not panel.attached and panel.amount == 3 and panel.auto:IsVisible() and panel.box:IsVisible(),
        client .. ": enabling presets switched the bank split to the older bag stack")
    assert(StackSplitFrame:IsShown() and StackSplitFrame.owner == bag and StackSplitFrame.split == 1)
    Click(W, panel.take)
    assert(W.cursor and W.cursor.id == 10 and W.cursor.count == 3 and W.Item(6, 1).count == 1 and W.Item(0, 2).count == 8)
    assert(#W.taint == 0)
end

---------------------------------------------------------------- optional bank split controls
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = Bank({ client = client, config = { bankView = 2, stackSplitter = false } })
    local panel = W.P.StackSplitter
    local function Extras(enabled)
        assert(panel.box:IsVisible() and panel.take:IsVisible() and panel.close:IsVisible() and not StackSplitFrame:IsShown())
        local count = 0
        for _, child in ipairs(panel.frame.children) do
            if child:IsVisible() and (child.amount or child.half or child == panel.auto or child.text == "Stop") then
                count = count + 1
            end
        end
        assert(count == (enabled and 7 or 0), client .. ": the bank ignored the split presets and automatic splitting setting")
    end
    W.ShiftClick(Button(W, 6, 1))
    Extras(false)
    assert(not panel.auto, "manual splitting built the automatic controls")
    panel.box.text = "3"
    W.Insecure(panel.box.scripts.OnTextChanged, panel.box, true)
    assert(W.P.Suite.Set("bags", "stackSplitter", true))
    Extras(true)
    assert(panel.amount == 3 and panel.auto.text == "Auto split by 3", "enabling presets lost the manual amount")
    for _, child in ipairs(panel.frame.children) do
        if child.text == "Half" then Click(W, child) end
    end
    assert(panel.amount == 2 and #W.calls.splits == 0)
    Click(W, panel.auto)
    assert(W.P.AutoSplit.job and #W.calls.splits == 1)
    assert(W.P.Suite.Set("bags", "stackSplitter", false))
    Extras(false)
    assert(not W.P.AutoSplit.job and panel.amount == 2)
    W.Settle()
    assert(W.cursor and W.cursor.count == 2 and not W.Item(6, 2), "a disabled job kept placing items")
    W.cursor = nil
    Click(W, panel.close)
    assert(not panel.frame:IsShown())
    W.ShiftClick(Button(W, 6, 1))
    Extras(false)
    assert(W.P.Suite.Set("bags", "stackSplitter", true))
    Extras(true)
    assert(W.P.Suite.Set("bags", "stackSplitter", false))
    Click(W, panel.take)
    assert(W.cursor and W.cursor.count == 1 and not panel.frame:IsShown() and #W.taint == 0)
end

---------------------------------------------------------------- a replaced stack
-- The slot keeps its button while another stack enters it: the open panel
-- must not split that one.
for _, client in ipairs({ "Mainline", "Forever" }) do
    for _, action in ipairs({ "take", "auto" }) do
        local W = Bank({ client = client, config = { bankView = 2, bankHideEmptySlots = false, sortMode = 1 } })
        W.Define(11, { name = "Tonic", class = 0, maxStack = 20 })
        W.Put(6, 2, 11, 3)
        W.Fire("BAG_UPDATE", 6)
        W.Settle()
        local panel, first = W.P.StackSplitter, Button(W, 6, 1)
        W.ShiftClick(first)
        assert(panel.frame:IsVisible() and panel.stack == 4, "the split panel did not open")
        for _, slot in ipairs({ 2, 1, 2 }) do
            Click(W, Button(W, 6, slot))
            W.Settle()
        end
        assert(not W.cursor and first.record.itemID == 11 and panel.frame:IsVisible(), "the stacks did not change places")
        Click(W, panel[action])
        W.Settle()
        assert(#W.calls.splits == 0 and not W.cursor and W.Item(6, 1).count == 3,
            client .. ": the split panel split the stack that replaced its own (" .. action .. ")")
        assert(not panel.frame:IsShown(), "the split panel of a replaced stack stayed open")
        assert(#W.taint == 0, "closing the split panel tainted: " .. table.concat(W.taint, ", "))
    end
end

---------------------------------------------------------------- incremental bank reads
do
    local W = Bank({ config = { bankView = 4 } })
    W.Define(50, { name = "Late item", class = 15, cached = false })
    W.Put(12, 3, 50, 1)
    W.Fire("BAG_UPDATE", 12)
    W.Settle()
    local B = W.P.BankInventory
    local late = Button(W, 12, 3)
    assert(late and late.record.name == "50", "an uncached bank item shows its ID until its data arrives")
    W.data[50].cached = true
    local reads = W.calls.info
    W.Fire("GET_ITEM_INFO_RECEIVED", 50, true)
    W.Settle()
    assert(Button(W, 12, 3).record.name == "Late item" and W.calls.info == reads,
        "arriving item data must update the bank view without reading its tabs again")
    W.bankTabs[Enum.BankType.Account][1].name = "Renamed"
    W.Fire("BANK_TAB_SETTINGS_UPDATED", Enum.BankType.Account)
    W.Settle()
    local named = false
    for _, button in ipairs(B.categories) do
        if button.shown and button.text == "Renamed" then named = true end
    end
    assert(named, "a renamed bank tab kept its old name in the sidebar")
end

---------------------------------------------------------------- filters without a sidebar
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = Bank({ client = client, config = { bankView = 4, showBankItemLevel = false } })
    W.bankTabs[Enum.BankType.Character][2] = { ID = 7, name = "Second tab" }
    W.sizes[7] = 2
    W.Put(7, 1, 10, 2)
    W.moduleState.pinned = { [10] = true }
    W.Fire("BANK_TABS_CHANGED", Enum.BankType.Character)
    W.Settle()
    local B = W.P.BankInventory
    local function Filter(key)
        for _, button in ipairs(B.categories) do
            if button.shown and button.key == key then
                Click(W, button)
                W.Settle()
                assert(B.selected == key, client .. ": the sidebar did not filter to " .. key)
                return
            end
        end
        error(client .. ": the sidebar has no " .. key)
    end
    local function Unfiltered(why)
        local rows = 0
        for _, group in ipairs(B.model.groups) do
            if group.visible then rows = rows + #group.displayRows end
        end
        assert(B.selected == "all" and B.renderedTab == nil and rows == #B.index.items,
            client .. ": " .. why .. " still shows " .. rows .. " of " .. #B.index.items .. " slots (" .. B.selected .. ")")
    end
    for key, view in pairs({ ["tab:7"] = 2, ["tab:12"] = 3, pinned = 2 }) do
        Filter(key)
        assert(W.S.Set("bags", "bankView", view))
        W.Settle()
        Unfiltered("a bank view without a sidebar")
        W.CloseBank()
        W.Settle()
        W.OpenBank(Enum.BankType.Character)
        W.Settle()
        Unfiltered("the reopened bank")
        assert(W.S.Set("bags", "bankView", 4))
        W.Settle()
    end
    Filter("tab:7")
    W.Fire("BAG_UPDATE", 7)
    W.Settle()
    assert(B.renderedTab == 7, client .. ": a refresh dropped a filter the sidebar shows")
    assert(W.S.Set("bags", "showBankTabs", false))
    W.Settle()
    Unfiltered("the sidebar without bank tabs")
end

print("bank view client model: mode switch, item actions, refunds, splits, replaced stacks, incremental reads, tab names and filters passed")
