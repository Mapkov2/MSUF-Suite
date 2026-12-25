local _, P = ...
local NS, S = P.NS, P.Suite
-- Item clicks of the Suite bank view (BankInventory.lua). Blizzard's
-- BankPanelItemButtonMixin decides refund confirmations from BankFrame's
-- active bank type; switching that type from Suite code (BankFrame:SetTab)
-- would taint BankPanel, whose state bank tab purchases read. The Suite
-- makes the same container calls itself and never drives BankFrame:
--  * a refundable item entering the warband bank asks first (END_REFUND);
--  * a warband item is picked up only while Blizzard's Warband Bank tab is
--    selected, so Blizzard's own bag clicks still confirm refundable swaps;
--    a click on one switches that tab first through a secure overlay;
--  * stacks split in the Suite panel (StackSplitter.lua).
local BankActions = {}
P.BankActions = BankActions
local ACCOUNT = Enum.BankType.Account

local function CanUse(bankType)
    local allowed = C_Bank.CanUseBank(bankType)
    return S.Public(allowed) and allowed == true
end

local function ItemGUID(location)
    if S.Public(location) and location then return S.PublicText(C_Item.GetItemGUID(location)) end
end

local function Usable(button)
    local record = button.record
    if not record or NS.InCombat() or not BankFrame:IsShown() or not CanUse(record.bankType) then
        return nil
    end
    return record
end

local function ConfirmButton(frame, text, x, callback)
    local button = S.CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(100, 22)
    button:SetPoint("BOTTOM", x, 12)
    button:SetText(text)
    button:SetScript("OnClick", callback)
    return button
end

local confirm
local function CloseConfirm()
    local record, guid = confirm.record, confirm.guid
    confirm.record, confirm.guid = nil, nil
    confirm:Hide()
    return record, guid
end

local function Accept()
    local record, guid = CloseConfirm()
    -- The cursor still holds the item the player was asked about.
    if not record or not guid or not P.BagsModule.active or not P.BankInventory.active
        or NS.InCombat() or not BankFrame:IsShown() or not CanUse(ACCOUNT)
        or ItemGUID(C_Cursor.GetCursorItem()) ~= guid then
        return
    end
    C_Container.PickupContainerItem(record.bag, record.slot)
end

local function Cancel()
    local _, guid = CloseConfirm()
    -- The player may have replaced the cursor item while the question was open.
    if not NS.InCombat() and guid and ItemGUID(C_Cursor.GetCursorItem()) == guid then ClearCursor() end
end

local function Confirm(record, location)
    local guid = ItemGUID(location)
    if not guid then return end
    if not confirm then
        confirm = S.CreateFrame("Frame", nil, UIParent)
        confirm:SetFrameStrata("DIALOG")
        confirm:SetSize(320, 96)
        confirm:SetPoint("CENTER", 0, 120)
        confirm:EnableMouse(true)
        local background = S.CreateTexture(confirm, nil, "BACKGROUND")
        background:SetAllPoints(confirm)
        background:SetColorTexture(0.06, 0.07, 0.08, 0.96)
        confirm.text = P.GridView.Font(confirm, 12)
        confirm.text:SetPoint("TOP", 0, -14)
        confirm.text:SetWidth(290)
        confirm.text:SetJustifyH("CENTER")
        ConfirmButton(confirm, OKAY, -54, Accept)
        ConfirmButton(confirm, CANCEL, 54, Cancel)
    end
    confirm.text:SetText(END_REFUND)
    confirm.record, confirm.guid = record, guid
    confirm:Show()
end
-- The bank closed: the refund question and the warband tab overlay go.
BankActions.Cancel = function()
    BankActions.entered = nil
    if confirm and confirm:IsShown() then Cancel() end
    BankActions.TabDetach()
end

local function Place(record)
    local location = C_Cursor.GetCursorItem()
    if record.bankType == ACCOUNT then
        if not S.Public(location) or not location then return end
        local refundable = C_Item.CanBeRefunded(location)
        if not S.Public(refundable) then return end
        if refundable == true then
            Confirm(record, location)
            return
        end
    end
    C_Container.PickupContainerItem(record.bag, record.slot)
end

local function PickUp(record)
    if record.itemID and record.bankType == ACCOUNT and BankFrame:GetActiveBankType() ~= ACCOUNT then
        UIErrorsFrame:AddExternalErrorMessage(S.Text("Select Blizzard's Warband Bank tab to move warband items."))
        return
    end
    C_Container.PickupContainerItem(record.bag, record.slot)
end

------------------------------------------------------------------ warband tab
-- A click on a warband item while Blizzard's Bank tab is selected switches
-- to the Warband Bank tab first, as the player's own tab click would: one
-- secure overlay in UIParent covers the hovered item out of combat and its
-- SecureActionButtonTemplate "click" clicks Blizzard's Warband Bank tab
-- button, so Blizzard switches the tab from its own secure code; PostClick
-- then runs the item click. The Suite never calls BankFrame:SetTab. Leaving
-- the item, the bank closing and PLAYER_REGEN_DISABLED (before the lockdown)
-- release the overlay; a "[combat] hide" state driver backs that up.
local tab
local function TabDetach()
    if not tab or not tab.owner or NS.IsCombatLocked() then return end
    tab.owner = nil
    tab:Hide()
    tab:ClearAllPoints()
end
BankActions.TabDetach = TabDetach

local function Forward(owner, script)
    local handler = owner and owner:GetScript(script)
    if handler then handler(owner) end
end

local function TabOverlay()
    if tab then return tab end
    tab = S.CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    tab:RegisterForClicks("AnyUp")
    tab:RegisterForDrag("LeftButton")
    -- SecureActionButton_OnClick acts on the press while ActionButtonUseKeyDown
    -- is on; the overlay registers the release, which must be the click.
    tab:SetAttribute("useOnKeyDown", false)
    -- Unmodified left clicks only: modified and right clicks need no tab.
    tab:SetAttribute("type1", "click")
    tab:SetScript("OnEnter", function(self) Forward(self.owner, "OnEnter") end)
    tab:SetScript("OnLeave", function(self)
        local owner = self.owner
        TabDetach()
        Forward(owner, "OnLeave")
    end)
    tab:SetScript("PostClick", function(self, mouseButton)
        local owner = self.owner
        TabDetach()
        if owner and owner == P.BankInventory.modeButton then
            if mouseButton == "LeftButton" then Forward(owner, "OnClick") end
        elseif owner then
            BankActions.Click(owner, mouseButton)
        end
    end)
    tab:SetScript("OnDragStart", function(self) if self.owner and self.owner.record then BankActions.Drag(self.owner) end end)
    tab:SetScript("OnReceiveDrag", function(self) if self.owner and self.owner.record then BankActions.Receive(self.owner) end end)
    tab:SetScript("OnEvent", TabDetach)
    tab:RegisterEvent("PLAYER_REGEN_DISABLED")
    tab:Hide()
    RegisterStateDriver(tab, "visibility", "[combat] hide")
    BankActions.tabOverlay = tab
    return tab
end

local function OfferTab(button, kind)
    if NS.InCombat() or not BankFrame.BankPanel:IsVisible() or not CanUse(kind) then
        return
    end
    local current = BankFrame:GetActiveBankType()
    if not S.Public(current) or current == kind then return end
    -- Camelot's side page tabs handle native OnMouseUp; there is no TabSystem click target.
    if NS.Client.isForever then return end
    -- 12.2 dropped BankFrame.accountBankTabID; the tab map exists on 12.1 and 12.2 (BankFrameTemplates.lua).
    local target
    for tabID, bankType in pairs(BankFrame.TabIDToBankType) do
        if bankType == kind then target = BankFrame:GetTabButton(tabID) break end
    end
    if not target then return end
    local overlay = TabOverlay()
    if overlay.owner == button and overlay:IsShown() then return end
    overlay.owner = button
    overlay:SetAttribute("clickbutton1", target)
    overlay:SetFrameStrata(button:GetFrameStrata())
    overlay:SetFrameLevel(button:GetFrameLevel() + 5)
    overlay:ClearAllPoints()
    overlay:SetAllPoints(button)
    overlay:Show()
end

function BankActions.ModeEnter(button)
    local mode = P.BagsModule.config.bankView
    if mode == NS.BagsBankView.TABS then
        OfferTab(button, Enum.BankType.Character)
    elseif mode == NS.BagsBankView.CHARACTER then
        OfferTab(button, ACCOUNT)
    end
end

-- A Suite bank item gained the pointer.
function BankActions.Enter(button)
    BankActions.entered = button
    local record = button.record
    if record and record.itemID and record.bankType == ACCOUNT then OfferTab(button, ACCOUNT) end
end

-- Rebinding or losing the secure button in combat does not generate another OnEnter.
function BankActions.Reenter(button)
    local over = button:IsMouseOver()
    if not S.Public(over) or not over then return end
    if button == P.BankInventory.modeButton then BankActions.ModeEnter(button) else BankActions.Enter(button) end
end

-- A pooled item button left the page.
function BankActions.Hidden(button)
    if tab and tab.owner == button then TabDetach() end
end

local function ModifiedClick(button, record)
    if HandleModifiedItemClick(C_Container.GetContainerItemLink(record.bag, record.slot),
        ItemLocation:CreateFromBagAndSlot(record.bag, record.slot)) then
        return
    end
    if not CursorHasItem() and IsModifiedClick("SPLITSTACK") and not record.locked and (record.count or 0) > 1 then
        P.StackSplitter.OpenFor(button, record.count)
    end
end

function BankActions.Click(button, mouseButton)
    local record = Usable(button)
    if not record then return end
    if IsModifiedClick() then
        ModifiedClick(button, record)
    elseif mouseButton ~= "LeftButton" then
        -- Like Blizzard's right click: the item moves into the bags.
        C_Container.UseContainerItem(record.bag, record.slot)
    elseif CursorHasItem() then
        Place(record)
    else
        PickUp(record)
    end
end

function BankActions.Drag(button)
    local record = Usable(button)
    if not record then return end
    if CursorHasItem() then Place(record) else PickUp(record) end
end

function BankActions.Receive(button)
    local record = Usable(button)
    if record and CursorHasItem() then Place(record) end
end
