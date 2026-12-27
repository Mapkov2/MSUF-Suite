-- Bags state changes on the two native clients. Each case starts with a fresh module.
local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local cases = {}

local function World(client, config, protected, isSecret)
    local W = H.New(root, { client = client, catalogPresentation = true, reducedMotion = true,
        unprotectedBags = not protected, config = config or {}, isSecret = isSecret })
    W.sizes[0], W.sizes[5], W.sizes[6], W.sizes[12] = 16, 8, 8, 8
    W.Define(1, { name = "Potion", class = 0, maxStack = 20 })
    W.Define(2, { name = "Cloth", class = 7, maxStack = 200 })
    W.Define(3, { name = "Helm", class = 4, equipLoc = "INVTYPE_HEAD", level = 600 })
    W.Put(0, 1, 1, 10)
    W.Put(0, 2, 3)
    W.Put(5, 1, 2, 20)
    W.Put(6, 1, 3)
    W.Put(12, 1, 1)
    W.bankTabs[Enum.BankType.Character] = { { ID = 6, name = "Mine" } }
    W.bankTabs[Enum.BankType.Account] = { { ID = 12, name = "Shared" } }
    return W
end

local function Open(W)
    W.Apply()
    W.OpenBags()
    W.Settle()
    return W.P.InventoryView
end

local function Set(W, key, value)
    W.S.Set("bags", key, value)
    W.Settle()
end

function cases.wide(client)
    local W = World(client)
    local rules = W.NS.SuiteCatalog.bags.rules
    for _, key in ipairs({ "windowX", "windowY", "bankWindowX", "bankWindowY", "reagentWindowX", "reagentWindowY" }) do
        assert(rules[key].min <= -11816 and rules[key].max >= 11816, "8K offset truncated for " .. key)
    end
end

function cases.presentation(client)
    local W = World(client, { inventoryView = 3 })
    local V = Open(W)
    local plate = V.labels[1].plate
    local x = select(4, plate.edge:GetPoint(1))
    Set(W, "windowPresentation", 1)
    local marker = V.selectionView.tabSelection
    assert(marker.frame:GetWidth() == marker.selected:GetWidth(), "selection width")
    assert(select(3, V.manage:GetPoint(1)) == "TOPRIGHT", "settings must align with Previous")
    Set(W, "windowPresentation", 2)
    assert(select(4, plate.edge:GetPoint(1)) == x, "heading rule moved")
    Set(W, "collapseCategorySidebar", true)
    assert(math.abs(W.Rect(W.P.BagFinance.button) - W.Rect(V.previous)) < 1, "currency row retained a hidden rail")
    Set(W, "inventoryView", 4)
    assert(not plate:IsVisible(), "heading left behind")
    for _, slot in pairs(V.slotState) do assert(not slot.x and not slot.y, "released slot has a remembered place") end
end

function cases.combat(client)
    local W = World(client, { combineReagentBag = true }, true)
    Open(W)
    W.EnterCombat()
    W.LeaveCombat()
    W.Settle()
    assert(W.P.BagCaption.states[W.CF].maximize:IsMouseEnabled(), "maximize disabled")
    W.EnterCombat()
    W.CloseBags()
    W.Native(function() W.Reagent:Hide() end)
    W.LeaveCombat()
    if W.queuedApply then W.Apply() end
    W.Settle()
    assert(not W.P.ReagentInventory.active and W.Reagent:GetAlpha() == 1, "deferred handback")
end

function cases.reagents(client)
    local W = World(client, { combineReagentBag = true, windowMoved = true, windowX = -2800, windowY = 100,
        hideEmptySlots = true, showRecent = true, showRecentGains = true })
    W.Reagent:SetSize(178, 430)
    local open = OpenBag
    OpenBag = function(bag) open(bag) UpdateContainerFrameAnchors() end
    Open(W)
    assert(math.abs(W.Rect(W.CF)) < 1, "merged panel reserved room for a companion")
    W.items[5][1] = nil
    W.Put(0, 3, 2, 20)
    W.Fire("BAG_UPDATE", 5)
    W.Fire("BAG_UPDATE", 0)
    W.Fire("BAG_UPDATE_DELAYED")
    W.Settle()
    assert(not W.P.InventoryIndex.Recent().items[2], "moving a stack was counted as loot")
    Set(W, "combineReagentBag", false)
    for _, button in W.Reagent:EnumerateValidItems() do
        assert(button:GetParent() == W.Reagent and button:IsShown(), "handed back a hidden reagent slot")
    end
end

function cases.positions(client)
    local W = World(client, { inventoryView = 3, combineReagentBag = true, holdGrid = true, hideEmptySlots = false, showRecent = false })
    local V = Open(W)
    local hold = assert(V.model.hold)
    Set(W, "combineReagentBag", false)
    assert(V.model.hold ~= hold, "held positions include departed bags")
end

function cases.search(client)
    local W = World(client)
    local V = Open(W)
    local edit = V.smartSearch
    edit:SetText("potion || helm")
    W.RunScript(edit, "OnTextChanged", true)
    W.Settle()
    assert(V.smartQuery == "potion | helm" and V.model.typedRule, "typed OR")
    Set(W, "hideSearchBar", true)
    assert(V.smartQuery == "" and not edit:IsShown(), "hidden filter")
    local editor = W.P.InventoryEditor
    editor.Show()
    assert(editor.name.maxBytes == 65, "name exceeds storage limit")
    assert(W.P.GridView.texts[editor.status], "status does not follow font changes")
    W.RunScript(editor.add, "OnClick")
    editor.rule:SetText("potion || helm")
    W.RunScript(editor.save, "OnClick")
    assert(W.P.InventoryModel.DecodeCategories(W.config.customCategories)[1].query == "potion | helm", "category OR")
end

function cases.sharedSearch(client)
    local W = World(client)
    Open(W)
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    BagItemSearchBox:SetText("cloth")
    W.Fire("INVENTORY_SEARCH_UPDATE")
    W.Settle()
    assert(BagItemSearchBox:GetText() == "cloth", "cleared a usable native search")
    W.CloseBank()
    W.Settle()
    assert(BagItemSearchBox:GetText() == "", "bank search left on covered bag box")
end

function cases.actions(client)
    local W = World(client, { bagTools = true })
    local V = Open(W)
    local entries, menu = {}, {}
    function menu:CreateButton(label, fn) entries[label] = fn return self end
    function menu:CreateTitle() end
    function menu:SetEnabled() end
    W.P.ItemActions.Menu(menu)
    entries["Lock or unlock items"]()
    W.Settle()
    assert(V.bagToolButton.bagTool == "Done")
    W.CloseBags()
    W.OpenBags()
    W.Settle()
    assert(V.bagToolButton.bagTool == "Quick actions")
    W.S.ContextMenu = function(owner, build) build(owner, menu) end
    W.P.InventoryActions.SortMenu(V.filterButton)
    assert(entries["Clean up bags"]() == nil, "cleanup returned a menu response")
    assert(entries["Sort bag slots"]() == nil, "sort returned a menu response")
end

function cases.merchantLocks(client)
    local secrets = dofile(root .. "/tools/tests/suite_test_support.lua").StrictSecrets(root)
    local secret, hidden = secrets.New("number"), secrets.New("boolean")
    local W = World(client, { bagTools = true, inventoryView = 2, mergeStacks = false, hideEmptySlots = true }, false,
        function(value) return rawequal(value, secret) or rawequal(value, hidden) end)
    local frames, create = {}, W.P.ChildFrame
    W.P.ChildFrame = function(...)
        local b = create(...)
        frames[#frames + 1] = b
        return b
    end
    W.S.InventoryProtection = { active = true, items = { [3] = 1 } }
    local reads, denied, rebinding = 0, false, false
    C_Container.GetContainerItemID = function(bag, slot)
        assert(bag == 0 or rebinding, "queried a different bag")
        reads = reads + 1
        if denied and slot == 1 then return secret end
        local item = W.Item(bag, slot)
        return item and item.id
    end
    local V = Open(W)
    local function Check(slot, unavailable)
        local found
        for _, b in ipairs(frames) do
            if b.bag == 0 and b.slot and b.tint and b:IsVisible() then
                local _, owner = b:GetPoint()
                assert(not found and b.slot == slot and owner:GetID() == slot and owner:GetBagID() == 0, "stale merchant shield")
                if not unavailable then assert(b.id == 3 and b.link == "item:3") end
                found = b
            end
        end
        return assert(found, "missing merchant shield")
    end
    W.Fire("BAG_UPDATE", 0)
    assert(reads == 0, "scanned without a merchant")
    MerchantFrame.selectedTab = 1
    MerchantFrame:Show()
    W.Fire("MERCHANT_SHOW")
    W.Settle()
    Check(2)
    assert(not W.P.PhysicalSort.Start() and not W.P.PhysicalSort.Cleanup())
    rebinding = true
    do
        local shown, forbidden, checks = MerchantFrame.IsShown, MerchantFrame.IsForbidden, 0
        MerchantFrame.IsShown = function(self)
            checks = checks + 1
            return shown(self)
        end
        W.S.BagsProtectionChanged()
        assert(checks == 1, "one protection change queried the merchant more than once")
        Check(2)
        local before = reads
        MerchantFrame.IsForbidden = function() return true end
        W.S.BagsProtectionChanged()
        assert(checks == 1 and reads == before, "a forbidden merchant was inspected")
        MerchantFrame.IsForbidden = forbidden
        MerchantFrame.IsShown = function() return hidden end
        secrets.GUARD_NAMES.falsy.Public = true
        local stop = secrets.Watch(root .. "/MSUF_Suite_Bags/ItemActions.lua",
            { strict = true, secretCalls = { "MerchantFrame:IsShown" } })
        W.S.BagsProtectionChanged()
        local errors = stop()
        assert(#errors == 0, table.concat(errors, ", "))
        assert(reads == before, "secret merchant visibility triggered a slot scan")
        MerchantFrame.IsShown = shown
        W.S.BagsProtectionChanged()
        W.Settle()
        Check(2)
    end
    local function Resize(size)
        W.sizes[0] = size
        W.Native(function() W.CF:UpdateItemSlots(); W.CF:UpdateItems(); W.CF:UpdateItemLayout() end)
        W.Fire("BAG_UPDATE", 0)
        Check(2)
        V.MoveScroll(0)
        Check(2)
        W.Settle()
        Check(2)
    end
    Resize(20)
    Resize(10)
    W.sizes[0], W.reversePool = 16, 16
    W.Native(function() W.CF:UpdateItemSlots(); W.CF:UpdateItems(); W.CF:UpdateItemLayout() end)
    Check(2)
    assert(not V.index.ordered, "the native slot reassignment did not invalidate the index")
    W.S.BagsProtectionChanged()
    Check(2)
    W.items[0][1], W.items[0][2] = W.items[0][2], W.items[0][1]
    W.Fire("BAG_UPDATE", 0)
    Check(1)
    W.items[0][1], W.items[0][2] = W.items[0][2], W.items[0][1]
    W.Fire("BAG_UPDATE", 0)
    Check(2)
    W.Settle()
    rebinding = false
    -- Keep a slot with missing item data visible for the unreadable-link case below.
    Set(W, "hideEmptySlots", false)
    W.items[0][1], W.items[0][2] = W.items[0][2], W.items[0][1]
    local before = W.calls.info
    W.Fire("BAG_UPDATE", 0)
    Check(1)
    assert(W.calls.info == before, "a lock change scanned full item data")
    V.MoveScroll(0)
    Check(1)
    W.Fire("BAG_UPDATE_DELAYED")
    W.Settle()
    Check(1)
    denied = true
    secrets.GUARD_NAMES.falsy.Public = true
    local stop = secrets.Watch(root .. "/MSUF_Suite_Bags/ItemActions.lua", { strict = true })
    W.Fire("BAG_UPDATE", 0)
    local errors = stop()
    assert(#errors == 0, table.concat(errors, ", "))
    Check(1, true)
    denied = false
    W.S.Confirm = function() error("unknown item offered an unlock") end
    W.items[0][1].link = nil
    W.Fire("BAG_UPDATE", 0)
    W.RunScript(Check(1, true), "OnClick")
    W.Fire("BAG_UPDATE_DELAYED")
    W.Settle()
    W.RunScript(Check(1, true), "OnClick")
    W.items[0][1].link = "item:3"
    W.Fire("BAG_UPDATE", 0)
    Check(1)
    W.CloseBags()
    reads = 0
    W.Fire("BAG_UPDATE", 0)
    assert(reads == 0, "closed bags still scanned")
end

function cases.bank(client)
    local W = World(client, { bankView = 3 })
    local B = W.P.BankInventory
    W.Apply()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    assert(B.index.tabs[1].id == 6 and B.title:GetText() == "Combined bank", "hidden deposit target")
    W.Native(W.BankFrame.BankPanel.SetBankType, W.BankFrame.BankPanel, Enum.BankType.Account)
    W.Settle()
    assert(B.index.tabs[1].id == 12 and B.title:GetText() == "Combined warbank", "ignored native tab")
    W.CloseBank()
    W.Settle()
    W.bankAccess = { [Enum.BankType.Account] = false }
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    assert(B.index.tabs[1].id == 6 and W.config.bankView == 3, "single-type bank changed the profile")
    W.CloseBank()
    Set(W, "bankView", 1)
    W.EnterCombat()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    W.LeaveCombat()
    W.Settle()
    assert(B.modeButton:GetText() == "Bank tabs" and not B.watching, "deferred bank controls")
end

-- Lockdown has ended but the player's combat flag can outlast the first bank pass.
function cases.bankCombatEnd(client)
    for view = client == "Forever" and 2 or 1, 2 do
        local W = World(client, { bankView = view })
        for _, name in ipairs({ "Bootstrap", "Safety", "CombatGate" }) do
            assert(loadfile(root .. "/MSUF_Suite/Appearance/" .. name .. ".lua"))("MSUF_Suite", W.NS)
        end
        Open(W)
        W.OpenBank(view == 1 and Enum.BankType.Account or Enum.BankType.Character)
        W.Settle()
        local bank, actions = W.P.BankInventory, W.P.BankActions
        local button = bank.modeButton
        function button:IsMouseOver() return self:IsVisible() end
        W.RunScript(button, "OnEnter")
        local clock = dofile(root .. "/tools/tests/suite_test_support.lua").Clock()
        local function Fight()
            W.EnterCombat()
            clock.Frame()
            W.combat = false
            W.Fire("PLAYER_REGEN_ENABLED")
            clock.Advance(.1)
            assert(not bank.active and not (actions.tabOverlay and actions.tabOverlay.owner), "bank resumed in combat")
        end
        Fight()
        W.fighting = false
        clock.Advance(.5)
        if view == 2 then
            assert(bank.active and bank.frame:IsVisible(), client .. " lost the combined bank after combat")
        end
        if client == "Mainline" then
            assert(actions.tabOverlay.owner == button and actions.tabOverlay:IsShown(), "lost the bank tab click after combat")
        end
        if view == 2 then
            local revision = bank.index.revision
            Fight()
            W.fighting = false
            W.Fire("BANK_TABS_CHANGED")
            clock.Advance(.5)
            assert(bank.index.revision == revision + 1, "deferred combat work repainted a settled bank")
        end
        Fight()
        Fight() -- A second lockdown starts before the first combat flag has cleared.
        W.fighting = false
        clock.Advance(.5)
        assert(W.NS.CombatGate.GetPendingCount() == 0, "bank resume stranded across consecutive fights")
        if view == 2 then
            assert(bank.active and bank.frame:IsVisible(), "combined bank still hidden after the second fight")
        end
        if client == "Mainline" then
            assert(actions.tabOverlay.owner == button and actions.tabOverlay:IsShown(), "bank click missing after the second fight")
        end
        Fight()
        W.CloseBank()
        assert(W.NS.CombatGate.GetPendingCount() == 0, "a closed bank kept its combat job")
        W.fighting = false
        clock.Advance(.5)
        assert(not bank.active and not (actions.tabOverlay and actions.tabOverlay.owner), "bank reopened after combat")
        if view == 2 then
            Fight()
            W.OpenBank(Enum.BankType.Character)
            clock.Advance(.1)
            assert(not bank.active, "bank opened before the combat flag cleared")
            W.fighting = false
            clock.Advance(.5)
            assert(bank.active and bank.frame:IsVisible(), client .. " lost a bank opened just after combat")
        end
        assert(#W.errors == 0 and #W.taint == 0 and #W.combatLayout == 0, W.errors[1] or W.taint[1] or "unsafe bank layout")
    end
end

-- The pointer rests on the view button: only its first arrival sends OnEnter.
function cases.viewClicks(client)
    local W = World(client, { bankView = 1 })
    W.Apply()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    local button, actions, views = W.P.BankInventory.modeButton, W.P.BankActions, {}
    function button:IsMouseOver() return true end
    W.RunScript(button, "OnEnter")
    for i = 1, 8 do
        local before, overlay = button:GetText(), actions.tabOverlay
        if overlay and overlay.shown and overlay.owner == button then W.SecureClick(overlay, "LeftButton")
        else W.Insecure(button.scripts.OnClick, button, "LeftButton") end
        W.Settle()
        views[i] = button:GetText()
        assert(views[i] ~= before, client .. ": click " .. i .. " on the view button kept " .. before)
    end
    local round = client == "Forever" and "Combined bank > Bank categories > Bank tabs"
        or "Combined bank > Combined warbank > Bank categories > Bank tabs"
    assert(table.concat(views, " > "):sub(1, #round) == round, client .. ": wrong round " .. table.concat(views, " > "))
    assert(#W.taint == 0, W.taint[1])
end

function cases.restrictedHover(client)
    if client ~= "Mainline" then return end
    local secrets = dofile(root .. "/tools/tests/suite_test_support.lua").StrictSecrets(root)
    local secret = secrets.New("boolean")
    local W = World(client, { bankView = 1 }, false, function(value) return rawequal(value, secret) end)
    W.Apply()
    W.OpenBank(Enum.BankType.Account)
    W.Settle()
    local button, actions = W.P.BankInventory.modeButton, W.P.BankActions
    function button:IsMouseOver() return secret end
    secrets.GUARD_NAMES.falsy.Public = true
    local stop = secrets.Watch(root .. "/MSUF_Suite_Bags/BankActions.lua", { strict = true })
    W.Apply()
    W.Settle()
    local errors = stop()
    assert(#errors == 0, table.concat(errors, ", "))
    assert(not actions.tabOverlay and #W.taint == 0, "a restricted mouse result offered a bank switch")
end

-- The pointer still rests on the view button after a fight or a settings
-- refresh: both released its secure overlay, and neither brings an OnEnter.
function cases.viewRest(client)
    if client ~= "Mainline" then return end
    for name, interrupt in pairs({
        ["a fight"] = function(W) W.EnterCombat() W.Settle() W.LeaveCombat() end,
        ["a refresh"] = function(W) W.Apply() end,
    }) do
        for view, nextView in pairs({ [1] = "Combined bank", [2] = "Combined warbank" }) do
            local W = World(client, { bankView = view })
            W.Apply()
            W.OpenBank(view == 1 and Enum.BankType.Account or Enum.BankType.Character)
            W.Settle()
            local button, actions = W.P.BankInventory.modeButton, W.P.BankActions
            function button:IsMouseOver() return true end
            W.RunScript(button, "OnEnter")
            local requests, request = 0, W.P.BankInventory.Request
            W.P.BankInventory.Request = function() requests = requests + 1 request() end
            interrupt(W)
            W.Settle()
            assert(requests == 0, "restoring the tab overlay requested a bank repaint")
            local overlay = actions.tabOverlay
            assert(overlay.shown and overlay.owner == button, name .. " left view " .. view .. " without its tab switch")
            W.SecureClick(overlay, "LeftButton")
            W.Settle()
            assert(button:GetText() == nextView and #W.taint == 0,
                W.taint[1] or name .. ": the next view after " .. view .. " was " .. button:GetText())
        end
    end
    local W = World(client, { bankView = 1 })
    W.Apply()
    W.OpenBank(Enum.BankType.Account)
    W.Settle()
    local button, actions = W.P.BankInventory.modeButton, W.P.BankActions
    function button:IsMouseOver() return true end
    W.RunScript(button, "OnEnter")
    W.BankFrame.BankPanel:Hide()
    assert(not actions.tabOverlay.owner and not actions.tabOverlay.shown, "hidden panel kept a secure tab switch")
    W.RunScript(button, "OnEnter")
    assert(not actions.tabOverlay.shown, "the native panel was hidden but the switch came back")
    W.BankFrame.BankPanel:Show()
    W.Settle()
    W.EnterCombat()
    W.BankFrame.BankPanel:Hide()
    W.LeaveCombat()
    W.Settle()
    assert(not actions.tabOverlay.owner and not actions.tabOverlay.shown, "regen armed a hidden bank panel")
end

-- The pointer rests on one place of Bank categories while the wheel turns a
-- warband item under it; the pooled button there gets no new OnEnter.
function cases.wheelItem(client)
    if client ~= "Mainline" then return end
    local W = World(client, { bankView = 4 })
    for tab, prefix in pairs({ [6] = "A", [12] = "B" }) do
        W.sizes[tab] = 98
        for slot = 1, 98 do
            local id = tab * 1000 + slot
            W.Define(id, { name = ("%s%03d"):format(prefix, slot), class = 0, maxStack = 1 })
            W.Put(tab, slot, id)
        end
    end
    W.Apply()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    local B, actions, focus = W.P.BankInventory, W.P.BankActions, nil
    for _, button in ipairs(B.buttons) do if button.shown then focus = button end end
    local x, y, asked = focus.x, focus.y, 0
    local function MouseOver(button)
        asked = asked + 1
        return button.shown and button.x == x and button.y == y
    end
    local function Under()
        local under
        for _, button in ipairs(B.buttons) do
            button.IsMouseOver = MouseOver
            if MouseOver(button) then under = button end
        end
        return under
    end
    W.RunScript(Under(), "OnEnter")
    for _ = 1, 40 do
        asked = 0
        W.RunScript(B.frame, "OnMouseWheel", -1)
        assert(asked <= 1, "a wheel step asked " .. asked .. " buttons for the pointer")
        local now = assert(Under(), "fixture: the pointer left the items")
        if now ~= focus then
            focus = now
            W.RunScript(now, "OnEnter")
        elseif now.record.bankType == Enum.BankType.Account then
            break
        end
    end
    local overlay = actions.tabOverlay
    assert(focus.record.bankType == Enum.BankType.Account and overlay and overlay.shown and overlay.owner == focus,
        "a warband item under a resting pointer got no tab switch")
    W.EnterCombat()
    W.Settle()
    asked = 0
    W.LeaveCombat()
    W.Settle()
    assert(overlay.shown and overlay.owner == focus and asked <= 1, "a fight left the resting item without its tab switch")
    W.SecureClick(overlay, "LeftButton")
    assert(W.cursor and #W.taint == 0, W.taint[1] or "the click after the wheel did not pick the warband item up")
    W.CloseBank()
    W.Settle()
    assert(not actions.entered and not overlay.owner and not overlay.shown, "closed bank retained its last hover")
end

function cases.switch(client)
    if client ~= "Mainline" then return end
    local W = World(client, { bankView = 2 })
    local B = W.P.BankInventory
    W.Apply()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    W.RunScript(B.modeButton, "OnEnter")
    W.SecureClick(W.P.BankActions.tabOverlay, "LeftButton")
    W.Settle()
    assert(W.BankFrame:GetActiveBankType() == Enum.BankType.Account and B.index.tabs[1].id == 12)
    assert(W.config.bankView == 3 and #W.taint == 0, "combined warbank needs a native tab click")
end

function cases.bankFilter(client)
    local W = World(client, { bankView = 2 })
    local B = W.P.BankInventory
    W.Apply()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    local button = B.buttons[1]
    button:Hide()
    W.Fire("INVENTORY_SEARCH_UPDATE")
    assert(not button.suiteVersion, "hidden button kept stale search")
    Set(W, "bankView", 1)
    local panel = W.BankFrame.BankPanel
    local native = CreateFrame("ItemButton", nil, panel, "BankItemButtonTemplate")
    function panel:EnumerateValidItems() return pairs({ [native] = true }) end
    native:Init(Enum.BankType.Character, 6, 1)
    W.M:UpdateBank()
    local label = W.M.bankOverlays[native].label
    assert(label:IsShown())
    W.items[6][1].filtered = true
    W.M:UpdateBank()
    assert(not label:IsShown(), "native overlay read stale itemInfo")
end

function cases.fit(client)
    if client ~= "Mainline" then return end
    local W = World(client, { bankWindowScale = 1.25 })
    UpdateScaleForFitForOpenPanels = function() W.BankFrame:SetScale(1) end
    W.Apply()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    W.Native(UpdateScaleForFitForOpenPanels)
    assert(W.BankFrame:GetScale() == 1.25, "lost custom bank scale")
    UpdateScaleForFitForOpenPanels = nil
end

function cases.gamepad(client)
    if client ~= "Forever" then return end
    local W = World(client, { stackSplitter = true })
    W.S.GamepadUI = function() return true end
    local V = Open(W)
    assert(not V.active and BagItemSearchBox:GetAlpha() == 1, "pad targets must remain in the native grid")
    for _, button in W.CF:EnumerateValidItems() do
        if button:GetBagID() == 0 and button:GetID() == 1 then
            W.Native(function() W.StackSplitFrame:OpenStackSplitFrame(10, button, "BOTTOMRIGHT", "TOPRIGHT") end)
        end
    end
    local panel = W.P.StackSplitter.frame
    assert(W.StackSplitStore.shown and not (panel and panel:IsShown()), "covered split prompts")
end

function cases.vendor(client)
    if client ~= "Forever" then return end
    local W = World(client)
    local V = Open(W)
    local hit = V.labels[1].hit
    for _, row in ipairs(hit.group.rows) do if row.item.itemID then row.item.sellPrice = 10 end end
    local value
    GameTooltip.AddLine = function(_, line) value = line end
    W.RunScript(hit, "OnEnter")
    assert(value and not value:find("Known", 1, true), "empty slot counted as missing vendor price")
end

function cases.archive(client)
    if client ~= "Mainline" then return end
    local slots = { { itemLink = "|Hbattlepet:42|h[Water Spirit]|h" }, { itemLink = "|Hkeystone:180653:1|h[Keystone]|h" } }
    Syndicator = { API = {
        IsReady = function() return true end,
        GetAllCharacters = function() return { "Alt-Realm" } end,
        GetByCharacterFullName = function() return { details = {}, bags = { { slots = slots } } } end,
    } }
    local W = World(client, { useSyndicator = true })
    W.Define(82800, { name = "Pet Cage", class = 17 })
    W.Define(180653, { name = "Keystone", class = 5 })
    C_Item.GetItemIconByID = function() return 134400 end
    local V, menu, open = Open(W), {}
    function menu:CreateTitle() end
    function menu:CreateDivider() end
    function menu:SetEnabled() end
    function menu:CreateButton(label, fn) if label:find("^Alt%-Realm") then open = fn end return self end
    W.P.BagFilterMenu.Show = function(owner, build) build(owner, menu) end
    W.RunScript(V.archiveButton, "OnClick")
    open()
    W.Settle()
    local names = {}
    for _, group in ipairs(V.model.groups) do
        for _, row in ipairs(group.rows) do names[row.item.itemID] = row.item.name end
    end
    assert(names[82800]:find("Water Spirit") and names[180653], "recorded pet or keystone lost")
    Syndicator = nil
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    for name, run in pairs(cases) do if not arg[2] or arg[2] == name then run(client) end end
end
print("Bag layout, searches, handback and bank transitions passed")
