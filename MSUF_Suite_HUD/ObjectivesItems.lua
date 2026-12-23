local _, P = ...
local O, S, NS = P.Objectives, P.Suite, P.NS
local Finite, Read = S.Finite, O.Read
local COMMAND = "CLICK MSUFSuiteQuestItem:LeftButton"

local function Decorate(button, large)
    if button.countText then return end
    local cd = button.Cooldown or S.CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cd:EnableMouse(false)
    cd:SetAllPoints(button)
    cd:SetHideCountdownNumbers(not large)
    cd:SetDrawEdge(false)
    local overlay = S.CreateFrame("Frame", nil, button)
    overlay:EnableMouse(false)
    overlay:SetAllPoints(button)
    overlay:SetFrameLevel(cd:GetFrameLevel() + 1)
    local key = S.CreateFontString(overlay, nil, "OVERLAY", "GameFontNormalSmall")
    local count = S.CreateFontString(overlay, nil, "OVERLAY", "GameFontHighlightSmall")
    key:SetPoint("TOPRIGHT", 1, 3)
    count:SetPoint("BOTTOMRIGHT", 1, -2)
    key:SetTextColor(1, .84, .35)
    button.hotkey, button.countText, button.cooldown = key, count, cd
end

local function Paint(button, id, key)
    button.hotkey:SetText(key or "")
    local index = id and Read(C_QuestLog.GetLogIndexForQuestID, id)
    if Finite(index) and index > 0 then
        local link, _, charges = GetQuestLogSpecialItemInfo(index)
        if S.Public(link) and link == button.itemLink then
            button.countText:SetText(Finite(charges) and charges > 1 and charges or "")
            local start, duration, enabled = GetQuestLogSpecialItemCooldown(index)
            if Finite(start) and Finite(duration) and duration > 0 and Finite(enabled) and enabled ~= 0 then
                button.cooldown:SetCooldown(start, duration)
            else
                button.cooldown:Clear()
            end
            return
        end
    end
    button.countText:SetText("")
    button.cooldown:Clear()
end

local function Key(self)
    if self.itemKey == nil then self.itemKey = S.KeyText(Read(GetBindingKey, COMMAND)) end
    return self.itemKey
end

function O.RowItem(self, button, id)
    Decorate(button, false)
    self.itemButtons = self.itemButtons or {}
    self.itemButtons[button] = id
    local action = self.questItemShortcut
    local match = action and self.boundQuest == id and action.itemLink == button.itemLink
    Paint(button, id, match and Key(self))
end

function O.RefreshItems(self, event, watched)
    local shortcut = self.questItemShortcut
    if event == "GAME_PAD_ACTIVE_CHANGED" or event == "UPDATE_BINDINGS" then
        self.itemKey = nil
        local key = Key(self)
        if shortcut and shortcut.hotkey then shortcut.hotkey:SetText(key) end
        if self.itemButtons then
            for button, id in pairs(self.itemButtons) do
                if id == self.boundQuest and shortcut and shortcut.itemLink == button.itemLink then button.hotkey:SetText(key) end
            end
        end
        return
    end
    if shortcut and shortcut:IsShown() and shortcut.hotkey and (not watched or watched == self.boundQuest) then
        Paint(shortcut, self.boundQuest, Key(self))
    end
    if not self.itemButtons then return end
    for button, id in pairs(self.itemButtons) do
        if not button:IsShown() then
            self.itemButtons[button] = nil
        elseif not watched or watched == id then
            local match = shortcut and self.boundQuest == id and shortcut.itemLink == button.itemLink
            Paint(button, id, match and Key(self))
        end
    end
end

local function ShowItem(button)
    local index = O.M.boundQuest and Read(C_QuestLog.GetLogIndexForQuestID, O.M.boundQuest)
    if not Finite(index) or index < 1 then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetQuestLogSpecialItem(index)
    GameTooltip:Show()
end

local function Setup(button)
    local icon = S.PrepareIconTexture(S.CreateTexture(button, nil, "ARTWORK"), true)
    icon:SetAllPoints(button)
    button.icon = icon
    Decorate(button, true)
    button:SetScript("OnEnter", ShowItem)
    button:SetScript("OnLeave", function(owner)
        if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    end)
end

-- Called by the protected shortcut owner out of combat only. Keep the
-- immutable ID and link, never a reference to a recycled source record.
function O.BindItem(self, entry, disabled)
    local button, c = self.questItemShortcut, self.config
    local id = entry and entry.id
    local changed = self.boundQuest ~= id or self.boundLink ~= (entry and entry.itemLink)
    self.boundQuest, self.boundLink = id, entry and entry.itemLink
    if changed then
        O.RefreshItems(self)
        if self.eventState then O.ItemEvents(self, id ~= nil and not disabled) end
    end
    if not button then return end
    if disabled or not c.floatingQuestItem or c.showQuestItems == false
        or not S.editMode and (self.contextHidden or not entry) then
        if button:IsShown() then button:Hide() end
        return
    end
    if not button.icon then Setup(button) end
    if button.itemSize ~= c.questItemSize then
        button:SetSize(c.questItemSize, c.questItemSize)
        button.itemSize = c.questItemSize
    end
    if button.lastX ~= c.questItemX or button.lastY ~= c.questItemY then
        button:ClearAllPoints()
        button:SetPoint("CENTER", UIParent, "CENTER", c.questItemX, c.questItemY)
        button.lastX, button.lastY = c.questItemX, c.questItemY
    end
    if changed or not button:IsShown() or self.retheme then
        button.icon:SetTexture(entry and entry.itemIcon or 134400)
        Paint(button, id, Key(self))
        button:Show()
    end
end
