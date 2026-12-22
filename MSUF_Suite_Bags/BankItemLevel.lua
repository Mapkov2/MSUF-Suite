local _, P = ...
local NS, S = P.NS, P.Suite
local M = assert(P.BagsModule, "Bags.lua must load before BankItemLevel.lua")
local Loads = P.ItemLoads

M.bankOverlays = setmetatable({}, { __mode = "k" })
M.bankPending, M.bankLoads = {}, Loads.New()

-- The native bank owns its pooled buttons, search and tab handling. Only
-- attach a label to a visible native button after Blizzard has refreshed it
-- (upstream/live BankPanelItemButtonMixin:Refresh).
function M:HideBankLevels()
    for _, record in pairs(self.bankOverlays) do
        if record.label then record.label:Hide() end
    end
    if next(self.bankPending) then
        for itemID in pairs(self.bankPending) do self.bankPending[itemID] = nil end
        self:ResumeItemInfo()
    end
    Loads.Reset(self.bankLoads)
end

-- Blizzard_UIPanels_Game creates BankFrame at startup. Retail and WoW Forever
-- both have its BankPanel (Forever: Camelot/BankFrame.xml, BankPanelTemplate
-- with the same panel and item button mixins; its button only adds artwork
-- after the native Refresh).
local function BankVisible(self)
    return self.active and not self.organizedBankActive and self.config.showBankItemLevel
        and BankFrame.BankPanel:IsVisible()
end

-- Reads the item level of a bank button's item, or asks for its item data
-- once; OnBankItemInfoReceived repaints the buttons waiting for it. False
-- when that data failed to load: the label then stays hidden.
local function BankLevel(self, button, record, link, itemID)
    local level = C_Item.GetDetailedItemLevelInfo(link)
    if S.Finite(level) and level > 0 then
        record.level = math.floor(level)
        record.label:SetText(tostring(record.level))
        return true
    end
    if not Loads.Request(self.bankLoads, itemID) then return false end
    local pending = self.bankPending[itemID]
    if not pending then
        pending = {}
        self.bankPending[itemID] = pending
    end
    pending[button] = true
    return true
end

local function PaintBankButton(self, button, info)
    local record = self.bankOverlays[button]
    if not button or NS.Safety.IsForbidden(button)
        or not button:IsShown() or not S.Public(info) or not info
        or (S.Public(info.isFiltered) and info.isFiltered) then
        if record and record.label then record.label:Hide() end
        return
    end
    local link, itemID, quality = info.hyperlink, info.itemID, info.quality
    if not S.Public(link) or type(link) ~= "string" or not S.Finite(itemID)
        or not S.Public(quality) then
        if record and record.label then record.label:Hide() end
        return
    end
    if not record then
        record = {}
        self.bankOverlays[button] = record
    end
    if record.link ~= link then
        record.link, record.level, record.gear, record.quality = link, nil, nil, nil
    end
    if record.gear == nil then
        local equippable = C_Item.IsEquippableItem(link)
        if not S.Public(equippable) then
            if record.label then record.label:Hide() end
            return
        end
        record.gear = equippable == true
    end
    if not record.gear then
        if record.label then record.label:Hide() end
        return
    end
    if not record.label then
        if NS.IsCombatLocked() then
            self.needsBankRefresh = true
            S.Queue("bags")
            return
        end
        record.label = self.OverlayText(button, "TOPRIGHT", -2, -2, "RIGHT")
    end
    self:StyleItemLevel(record)
    if record.level == nil and not BankLevel(self, button, record, link, itemID) then
        record.label:Hide()
        return
    end
    if not record.level then
        record.label:Hide()
        return
    end
    self:PaintItemLevelQuality(record, quality)
    record.label:Show()
end


function M:OnBankItemInfoReceived(itemID, success, waiting)
    self.bankPending[itemID] = nil
    local loaded = S.Public(success) and success == true
    Loads.Received(self.bankLoads, itemID, loaded)
    if loaded and BankVisible(self) then
        for button in pairs(waiting) do
            local info = C_Container.GetContainerItemInfo(button:GetBankTabID(), button:GetContainerSlotID())
            if S.Public(info) and info and S.Public(info.itemID) and info.itemID == itemID then
                PaintBankButton(self, button, info)
            end
        end
    end
end

local BankButtonRefreshed

local function HookBankButton(self, button)
    if not button or NS.Safety.IsForbidden(button) then return end
    local record = self.bankOverlays[button]
    if not record then
        record = {}
        self.bankOverlays[button] = record
    end
    if record.refreshHooked then return end
    hooksecurefunc(button, "Refresh", BankButtonRefreshed)
    record.refreshHooked = true
end

function M:UpdateBank(searchChanged)
    if not self.active or self.organizedBankActive or not self.config.showBankItemLevel then
        self:HideBankLevels()
        return
    end
    local panel = BankFrame.BankPanel
    if not panel:IsVisible() then return end
    for button in panel:EnumerateValidItems() do
        HookBankButton(self, button)
        -- Native Refresh has already fetched itemInfo. A search change only
        -- updates MatchesSearch, so ask for current filter state in that case.
        local info = button.itemInfo
        if searchChanged then
            info = C_Container.GetContainerItemInfo(button:GetBankTabID(), button:GetContainerSlotID())
        end
        PaintBankButton(self, button, info)
    end
    if next(self.bankPending) then self:ResumeItemInfo() end
end

BankButtonRefreshed = function(button)
    if not BankVisible(M) then return end
    PaintBankButton(M, button, button.itemInfo)
    if next(M.bankPending) then M:ResumeItemInfo() end
end

local function BankSearchUpdated(panel)
    if M.active and M.config.showBankItemLevel and panel == BankFrame.BankPanel then
        M:UpdateBank(true)
    end
end

local function BankPanelShown(panel)
    if M.active and M.config.showBankItemLevel and panel == BankFrame.BankPanel then
        M:UpdateBank()
    end
end

local function InstallBankHooks(self)
    if self.bankHooked then return end
    local panel = BankFrame.BankPanel
    -- XML already copied BankPanelMixin into this native panel before the
    -- Suite loaded. Follow the instance: existing/new pooled buttons get their
    -- label after the client has shown them. Forever 1.60.2 shows all tabs in a
    -- paged grid, which reports each page; other clients generate one tab.
    local grid = panel.PaginatedContainerGrid
    if grid then
        grid:RegisterCallback(PagedContentFrameBaseMixin.Event.OnUpdate, function() BankPanelShown(panel) end, self)
    else
        hooksecurefunc(panel, "GenerateItemSlotsForSelectedTab", BankPanelShown)
    end
    hooksecurefunc(panel, "UpdateSearchResults", BankSearchUpdated)
    panel:HookScript("OnShow", BankPanelShown)
    self.bankHooked = true
end

-- Never run on a settings refresh. The event fires for an actual bank visit.
local function BalanceGold(c)
    if NS.Client.isForever or not c.balanceGold or NS.InCombat() or not S.Finite(c.keepGold) or c.keepGold < 1 then return end
    local account = Enum.BankType.Account
    local carried = GetMoney()
    if not S.Finite(carried) then return end
    local delta = carried - math.floor(c.keepGold) * 10000
    if delta == 0 then return end
    if delta > 0 then
        local allowed = C_Bank.CanDepositMoney(account)
        if S.Public(allowed) and allowed == true then C_Bank.DepositMoney(account, delta) end
    else
        local allowed = C_Bank.CanWithdrawMoney(account)
        if not S.Public(allowed) or allowed ~= true then return end
        local stored = C_Bank.FetchDepositedMoney(account)
        if S.Finite(stored) and stored > 0 then C_Bank.WithdrawMoney(account, math.min(-delta, stored)) end
    end
end

local function BankOpened(self)
    BalanceGold(self.config)
    if not self.config.showBankItemLevel then return end
    Loads.Retry(self.bankLoads)
    InstallBankHooks(self)
    self:UpdateBank()
end

function M:ApplyBankLevels()
    if not self.config.showBankItemLevel then
        if self.config.balanceGold and not NS.Client.isForever then
            self.context:Event("BANKFRAME_OPENED", BankOpened)
        else
            self.context:RemoveEvent("BANKFRAME_OPENED")
        end
        self:HideBankLevels()
        if not next(self.pending) then self.context:RemoveEvent("GET_ITEM_INFO_RECEIVED") end
        return
    end
    InstallBankHooks(self)
    self.context:Event("BANKFRAME_OPENED", BankOpened)
    self:UpdateBank()
end
