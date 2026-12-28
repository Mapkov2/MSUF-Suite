local _, P = ...
local NS, S = P.NS, P.Suite

-- The socket API validates a gem only after it is proposed in a socket.
-- This panel lists carried gems without guessing which ones will fit.
local M = {}
local FIRST_BAG, LAST_BAG = 0, 5 -- upstream/live BagIndexConstantsDocumentation.lua
local MAX_ROWS = 6

local function CarriedGems()
    local gems = {}
    local gemClass = Enum.ItemClass.Gem
    if not S.Finite(gemClass) then return gems end
    for bag = FIRST_BAG, LAST_BAG do
        local slots = C_Container.GetContainerNumSlots(bag)
        if S.Finite(slots) and slots >= 0 and slots <= 200 and slots == math.floor(slots) then
            for slot = 1, slots do
                local item = C_Container.GetContainerItemInfo(bag, slot)
                if S.Public(item) and type(item) == "table"
                    and S.Public(item.hyperlink) and type(item.hyperlink) == "string"
                    and S.Finite(item.itemID) and item.itemID > 0
                    and S.Finite(item.stackCount) and item.stackCount > 0
                    and S.Finite(item.iconFileID) and item.iconFileID > 0 then
                    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(item.hyperlink)
                    if S.Public(classID) and classID == gemClass then
                        local gem = gems[item.itemID]
                        if not gem then
                            local name = item.itemName
                            if not S.Public(name) or type(name) ~= "string" then name = tostring(item.itemID) end
                            gem = { id = item.itemID, name = name, icon = item.iconFileID,
                                count = 0, bag = bag, slot = slot, link = item.hyperlink }
                            gems[item.itemID] = gem
                        end
                        gem.count = gem.count + item.stackCount
                    end
                end
            end
        end
    end
    local list = {}
    for _, gem in pairs(gems) do list[#list + 1] = gem end
    table.sort(list, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    return list
end

local function ShownSocketFrame()
    local owner = _G.ItemSocketingFrame
    if owner and not NS.Safety.IsForbidden(owner) and owner:IsShown() then return owner end
end

-- 12.2 ItemSocketingUI: propose a gem only from the user's click. The
-- native frame validates compatibility and owns all irreversible decisions.
local function Ready(row, gem)
    if not M.active or NS.InCombat() or not gem or row.gem ~= gem then return false end
    local panel = M.panel
    if not panel or not panel:IsShown() then return false end
    local frame = ShownSocketFrame()
    return frame and panel:GetParent() == frame
end

local function Propose(row, gem, index)
    if not Ready(row, gem) or GetCursorInfo() then return end
    local item = C_Container.GetContainerItemInfo(gem.bag, gem.slot)
    if not S.Public(item) or not item or not S.Public(item.isLocked) or item.isLocked then return end
    if not S.Finite(item.itemID) or item.itemID ~= gem.id or S.PublicText(item.hyperlink) ~= gem.link then return end
    local count = C_ItemSocketInfo.GetNumSockets()
    if not S.Finite(count) or index > count then return end
    C_Container.PickupContainerItem(gem.bag, gem.slot)
    local kind, id = GetCursorInfo()
    if S.Public(kind) and kind == "item" and S.Finite(id) and id == gem.id then
        C_ItemSocketInfo.ClickSocketButton(index)
        if CursorHasItem() then ClearCursor() end
    end
end

local function ChooseSocket(row)
    local gem = row.gem
    if not Ready(row, gem) then return end
    local count = C_ItemSocketInfo.GetNumSockets()
    if not S.Finite(count) or count < 1 then return end
    S.ContextMenu(row, function(_, menu)
        menu:CreateTitle(gem.name)
        for i = 1, math.min(3, count) do
            local link = S.PublicText(C_ItemSocketInfo.GetNewSocketLink(i))
                or S.PublicText(C_ItemSocketInfo.GetExistingSocketLink(i))
            menu:CreateButton(i .. "  " .. (link or S.Text("Empty socket")), function() Propose(row, gem, i) end)
        end
    end)
end

local function Paint(panel, offset)
    local gems = panel.gems
    panel.offset = math.max(0, math.min(offset, #gems - MAX_ROWS))
    for i, row in ipairs(panel.rows) do
        local gem = gems[panel.offset + i]
        local tip = row.tooltipGem
        if tip and gem and (tip.id ~= gem.id or tip.bag ~= gem.bag or tip.slot ~= gem.slot) then
            row.tooltipGem = nil
            NS.Safety.HideOwnedTooltip(row)
        end
        row.gem = gem
        if gem then
            row.icon:SetTexture(gem.icon)
            row.name:SetText(gem.name)
            row.count:SetText(gem.count > 1 and tostring(gem.count) or "")
            row:Show()
        else
            row:Hide()
        end
    end
end

local function Scroll(panel, delta)
    if panel.gems and not NS.InCombat() then Paint(panel, panel.offset - delta) end
end

local function RowLeave(self)
    self.tooltipGem = nil
    self.hover:Hide()
    NS.Safety.HideOwnedTooltip(self)
end

local function CreatePanel(owner)
    local panel = CreateFrame("Frame", nil, owner)
    panel:SetSize(194, 215)
    panel:SetPoint("TOPLEFT", owner, "TOPRIGHT", 8, -28)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.055, 0.065, 0.08, 0.94)
    panel.back = bg
    local title = panel:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(GameFontNormalSmall)
    title:SetPoint("TOPLEFT", 9, -9)
    title:SetText(S.Text("Gems in bags"))
    local note = panel:CreateFontString(nil, "OVERLAY")
    note:SetFontObject(GameFontDisableSmall)
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    note:SetText(S.Text("Check the native socket before applying"))
    note:SetWidth(176)
    note:SetJustifyH("LEFT")
    panel.rows = {}
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", Scroll)
    for i = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, panel)
        row:SetScript("OnClick", ChooseSocket)
        row:SetSize(176, 22)
        row:SetPoint("TOPLEFT", 9, -48 - (i - 1) * 23)
        row:EnableMouse(true)
        local hover = row:CreateTexture(nil, "BACKGROUND")
        hover:SetAllPoints()
        hover:SetColorTexture(0.8, 0.63, 0.21, 0.14)
        hover:Hide()
        row.hover = hover
        local icon = S.PrepareIconTexture(row:CreateTexture(nil, "ARTWORK"), true)
        icon:SetSize(20, 20)
        icon:SetPoint("LEFT", 1, 0)
        row.icon = icon
        local name = row:CreateFontString(nil, "OVERLAY")
        name:SetFontObject(GameFontHighlightSmall)
        name:SetPoint("LEFT", icon, "RIGHT", 5, 0)
        name:SetWidth(121)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        row.name = name
        local count = row:CreateFontString(nil, "OVERLAY")
        count:SetFontObject(GameFontNormalSmall)
        count:SetPoint("RIGHT", -1, 0)
        row.count = count
        row:SetScript("OnEnter", function(self)
            local gem = self.gem
            if not gem or NS.Safety.IsForbidden(_G.GameTooltip) then return end
            local item = C_Container.GetContainerItemInfo(gem.bag, gem.slot)
            if not S.Public(item) or type(item) ~= "table"
                or not S.Finite(item.itemID) or item.itemID ~= gem.id then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetBagItem(gem.bag, gem.slot)
            self.tooltipGem = gem
            GameTooltip:Show()
            self.hover:Show()
        end)
        row:SetScript("OnLeave", RowLeave)
        row:SetScript("OnHide", RowLeave)
        panel.rows[i] = row
    end
    local more = panel:CreateFontString(nil, "OVERLAY")
    more:SetFontObject(GameFontDisableSmall)
    more:SetPoint("BOTTOMLEFT", 9, 7)
    panel.more = more
    return panel
end

local function Closed(self)
    self.context:RemoveEvent("BAG_UPDATE_DELAYED")
    self.context:RemoveEvent("PLAYER_REGEN_ENABLED")
    if self.panel then
        self.panel:Hide()
        self.panel.offset, self.panel.gems = 0, nil
    end
end

local function Refresh(self)
    if not self.active then return end
    local frame = ShownSocketFrame()
    if not frame then return Closed(self) end
    self.context:Event("BAG_UPDATE_DELAYED", Refresh)
    if NS.IsCombatLocked() then
        if self.panel then self.panel:Hide() end
        self.context:Event("PLAYER_REGEN_ENABLED", Refresh)
        return
    end
    self.context:RemoveEvent("PLAYER_REGEN_ENABLED")
    local gems = CarriedGems()
    if #gems == 0 then
        if self.panel then self.panel:Hide() end
        return
    end
    if not self.panel or self.panel:GetParent() ~= frame then self.panel = CreatePanel(frame) end
    S.QoLShapePanel("windows", self.panel, self.panel.back)
    self.panel.gems = gems
    Paint(self.panel, self.panel.offset or 0)
    if #gems > MAX_ROWS then
        self.panel.more:SetText(string.format(S.Text("More gems in your bags (%d)"), #gems - MAX_ROWS))
        self.panel.more:Show()
    else
        self.panel.more:Hide()
    end
    self.panel:Show()
end

function M:Enable()
    -- Blizzard loads and shows its frame during SOCKET_INFO_UPDATE: the event
    -- requests a refresh on the next frame (the job is its callback).
    self.context:Event("SOCKET_INFO_UPDATE", self.context:Coalesce(0, Refresh))
    self.context:Event("SOCKET_INFO_CLOSE", Closed)
    Refresh(self)
end

-- The context's Release drops a refresh still due.
function M:Disable()
    self.context:RemoveEvent("SOCKET_INFO_UPDATE")
    self.context:RemoveEvent("SOCKET_INFO_CLOSE")
    Closed(self)
end

S.Install("socketGemSuggestions", M)
