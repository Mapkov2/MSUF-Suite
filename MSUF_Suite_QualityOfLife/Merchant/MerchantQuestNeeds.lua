local _, P = ...
local NS, S = P.NS, P.Suite
local M = { labels = {}, needed = {} }

local function Table(value)
    return S.Public(value) and type(value) == "table" and canaccesstable(value)
end

local function ReadOffers()
    local offers = {}
    local count = GetMerchantNumItems()
    if not S.Finite(count) then return offers end
    for index = 1, count do
        local itemID = GetMerchantItemID(index)
        if S.Finite(itemID) and itemID > 0 then
            local info = C_MerchantFrame.GetItemInfo(index)
            local name = Table(info) and S.PublicText(info.name)
            if name then
                local old = offers[name]
                if old == nil then
                    offers[name] = itemID
                elseif old ~= itemID then
                    offers[name] = false
                end
            end
        end
    end
    return offers
end

-- QuestObjectiveInfo has text and counts, but no item ID. Match an exact
-- localized item label and require the quest and carried counts to agree.
local function Need(offers, objective)
    if not Table(objective) or not S.Public(objective.type) or objective.type ~= "item"
        or not S.Public(objective.finished) or objective.finished ~= false then return end
    local text = S.PublicText(objective.text)
    local current, required = objective.numFulfilled, objective.numRequired
    if not text or not S.Finite(current) or not S.Finite(required) or current < 0 or current >= required then return end
    local name = S.QuestObjectiveLabel(text, current, required) or text
    local itemID = offers[name]
    if not itemID then return end
    local carried = C_Item.GetItemCount(itemID)
    if not S.Finite(carried) or carried ~= current then return end
    return itemID, required - current
end

local function ReadNeeds(offers)
    local needed = {}
    local count = C_QuestLog.GetNumQuestLogEntries()
    if not next(offers) or not S.Finite(count) then return needed end
    for index = 1, count do
        local info = C_QuestLog.GetInfo(index)
        local quest = Table(info) and info.questID
        if S.Finite(quest) and quest > 0 then
            local objectives = C_QuestLog.GetQuestObjectives(quest)
            if Table(objectives) then
                for _, objective in ipairs(objectives) do
                    local item, count = Need(offers, objective)
                    if item then needed[item] = math.max(needed[item] or 0, count) end
                end
            end
        end
    end
    return needed
end

function S.MerchantQuestNeed(itemID)
    if M.active and M.open and S.Finite(itemID) then return M.needed[itemID] end
end

local function PaintLabel(self, slot, count)
    local label = self.labels[slot]
    if count then
        if not label then
            local button = _G["MerchantItem" .. slot .. "ItemButton"]
            if not button then return end
            label = S.CreateFontString(button, nil, "OVERLAY", nil, 4)
            label:SetPoint("TOPRIGHT", button, "TOPRIGHT", -1, -1)
            S.SetFont(label, nil, 11, "OUTLINE")
            label:SetTextColor(1, .82, .33)
            self.labels[slot] = label
        end
        label:SetText("! " .. count)
        label:Show()
    elseif label then
        label:Hide()
    end
end

local function Paint(self)
    if NS.InCombat() then return end
    local frame = MerchantFrame
    local page, tab = frame.page, frame.selectedTab
    local show = self.open and frame:IsShown() and S.Finite(page) and S.Finite(tab) and tab == 1
    local count, size = GetMerchantNumItems(), MERCHANT_ITEMS_PER_PAGE
    if not S.Finite(size) then return end
    for slot = 1, size do
        local index = show and (page - 1) * size + slot
        local item = index and S.Finite(count) and index <= count and GetMerchantItemID(index)
        PaintLabel(self, slot, S.MerchantQuestNeed(item))
    end
end

local function Rebuild(self)
    if not self.open then return end
    if NS.InCombat() then
        S.Queue("merchantQuestNeeds")
        return
    end
    self.needed = ReadNeeds(ReadOffers())
    Paint(self)
    S.RepaintMerchant()
end

local function Closed(self)
    self.open, self.needed = false, {}
    self.rebuild:Cancel()
    self.context:RemoveEvent("QUEST_LOG_UPDATE")
    self.context:RemoveEvent("BAG_UPDATE_DELAYED")
    self.context:RemoveEvent("MERCHANT_UPDATE")
    for _, label in pairs(self.labels) do label:Hide() end
end

local function Opened(self)
    self.open = true
    self.context:Event("QUEST_LOG_UPDATE", self.rebuild)
    self.context:Event("BAG_UPDATE_DELAYED", self.rebuild)
    self.context:Event("MERCHANT_UPDATE", self.rebuild)
    self.rebuild:Request()
end

function M:Enable()
    self.rebuild = self.context:Coalesce(0, Rebuild)
    self.context:Event("MERCHANT_SHOW", Opened)
    self.context:Event("MERCHANT_CLOSED", Closed, { inCombat = true })
    S.WatchMerchant(self, Paint)
    if MerchantFrame:IsShown() then Opened(self) end
end

function M:Refresh()
    if MerchantFrame:IsShown() then Opened(self) end
end

function M:Disable()
    Closed(self)
    S.UnwatchMerchant(self)
    S.RepaintMerchant()
end

S.Install("merchantQuestNeeds", M)
