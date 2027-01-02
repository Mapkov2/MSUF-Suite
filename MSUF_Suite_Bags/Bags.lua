local _, Private = ...
local NS, S = Private.NS, Private.Suite
local Slots, Loads = Private.SlotCache, Private.ItemLoads
-- The controller restores the player's combinedBags CVar when disabled.
local M = { overlays = setmetatable({}, { __mode = "k" }), pending = {}, pendingPool = {}, loads = Loads.New() }
local OUTLINES = { "OUTLINE", "THICKOUTLINE", "" }
local IN_COMBAT = { inCombat = true }
-- Surface sits below native item buttons; see upstream/live ContainerFrame.xml.
local function WindowTexture(frame, layer, sublevel)
    return S.CreateTexture(frame, nil, layer, nil, sublevel)
end
M.WindowTexture = WindowTexture

local function Hide(record)
    if not record then return end
    if record.label then record.label:Hide() end
    if record.bindBadge then record.bindBadge:Hide() end
    record.link, record.level, record.quality, record.gear, record.bindLink, record.bindType = nil, nil, nil, nil, nil, nil
end

local function ClearPending(self)
    local pending, pool = self.pending, self.pendingPool
    for itemID, buttons in pairs(pending) do
        for i = #buttons, 1, -1 do buttons[i] = nil end
        pending[itemID] = nil
        pool[#pool + 1] = buttons
    end
end

-- An empty slot shows a quiet Suite surface instead of the bag artwork, and
-- Blizzard's item button keeps all its handlers. Forever bebcb6bf enables
-- EmptyBagIcon for combined bags (Camelot/ContainerFrame.lua). Its ARTWORK
-- region sits above the empty atlas painted in the BORDER icon on both clients
-- (Mainline/ContainerFrame.xml and Blizzard_ItemButton/Shared/ItemButtonTemplate.xml).
-- Empty slots lift the opaque Suite plate above both. Filled slots keep it
-- below the item icon and native highlights in either state.
local SURFACE_BELOW_ICON = { "BACKGROUND", -5, -4 }
local SURFACE_OVER_ICON = { "ARTWORK", 1, 2 }

local function LayerSurface(record, empty)
    record.slotEmpty = empty
    local layer = empty and SURFACE_OVER_ICON or SURFACE_BELOW_ICON
    record.slotOuter:SetDrawLayer(layer[1], layer[2])
    record.slotInner:SetDrawLayer(layer[1], layer[3])
end

function M:StyleSlot(button)
    local record = self.overlays[button]
    if record and record.slotNativeActive and record.slotEmpty and record.slotStyle == self.slotStyle
        and record.nativeBg == button.ItemSlotBackground and not button:HasItem() then return end
    if not record then
        record = {}
        self.overlays[button] = record
    end
    local activating = not record.slotNativeActive
    if not record.slotOuter or activating then
        if NS.IsCombatLocked() and not Private.BagLayout.Frame(button) then
            self.needsItemRefresh = true
            S.Queue("bags")
            return
        end
        if not record.slotOuter then
            local below = SURFACE_BELOW_ICON
            local outer = WindowTexture(button, below[1], below[2])
            outer:SetAllPoints(button)
            local inner = WindowTexture(button, below[1], below[3])
            inner:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
            inner:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
            record.slotOuter, record.slotInner, record.slotEmpty = outer, inner, false
        end
        record.slotNativeActive = true
    end
    if activating then
        record.slotOuter:Show()
        record.edgeWidth = nil -- disabling hides every stroke
    end
    -- Our own textures: their layer may change in combat, as items are used.
    -- HasItem is 1 or nil (ContainerFrameItemButtonMixin:SetHasItem), never secret.
    local empty = not button:HasItem()
    if record.slotEmpty ~= empty then
        LayerSurface(record, empty)
        record.slotStyle = nil
    end
    if button.ItemSlotBackground and (activating or record.nativeBg ~= button.ItemSlotBackground) then
        Private.BagLayout.Alpha(self.context, button.ItemSlotBackground, 0)
        record.nativeBg = button.ItemSlotBackground
    end
    if record.slotStyle ~= self.slotStyle or not empty and record.strokeVersion ~= Slots.version[record.strokeKey] then
        Private.BagSlotAppearance.Native(self, button, record, empty, activating)
        record.slotStyle = self.slotStyle
    end
    if record.iconShape ~= self.slotShape then Private.BagSlotAppearance.Shape(record, button, self.slotShape) end
end

local function StyleVisibleSlots(self, frame)
    if not frame:IsVisible() then return end
    local synced
    for _, button in frame:EnumerateValidItems() do
        local bag = button:GetBagID()
        if S.Finite(bag) and bag ~= synced then
            Slots.Sync(bag)
            synced = bag
        end
        self:StyleSlot(button)
    end
end

-- A text on a Blizzard item button, above its count and icon art and with a
-- hard shadow: the item level (both bags and bank) and the bind badge.
-- point is the button corner it sits in.
local function OverlayText(button, point, x, y, justify)
    local text = S.CreateFontString(button, nil, "OVERLAY")
    text:SetDrawLayer("OVERLAY", 7)
    text:SetPoint(point, button, point, x, y)
    text:SetJustifyH(justify)
    text:SetShadowOffset(1, -1)
    text:SetShadowColor(0, 0, 0, 1)
    return text
end
M.OverlayText = OverlayText

local function EnsureLabel(self, button)
    local record = self.overlays[button]
    if record and record.label then return record end
    if NS.IsCombatLocked() and not Private.BagLayout.Frame(button) then
        self.needsItemRefresh = true
        S.Queue("bags")
        return nil
    end
    record = record or {}
    record.label = OverlayText(button, "TOPRIGHT", -2, -2, "RIGHT")
    self.overlays[button] = record
    return record
end

function S.BagsStyleText(label, c, font, size, color)
    S.SetStyledFont(label, font or S.ResolveFont(c.font), size, OUTLINES[c.fontOutline] or "OUTLINE",
        c.fontRendering, c.fontShadow, c.fontShadowOpacity, c.fontShadowDistance)
    if color then label:SetTextColor(S.RGB(color)) end
end

function S.BagsStylePreviewLabel(label, c, font, readable)
    if readable == nil and S.ReadableValues then readable = S.ReadableValues() end
    S.BagsStyleText(label, c, font, c.itemLevelSize + (readable and 2 or 0), not c.qualityColor and c.itemLevelColor)
end

local function Style(self, record)
    if record.style == self.labelStyle then return end
    local c = self.config
    S.BagsStylePreviewLabel(record.label, c, self.fontPath, self.readableValues)
    record.style = self.labelStyle
    record.quality = nil
end

-- Item data loads (ItemLoads.lua): a failed load is not asked again until
-- the bag opens next (CombinedShown).

-- Queues a button until its item data arrives (GET_ITEM_INFO_RECEIVED).
local function WaitForItem(self, pending, itemID, button)
    if Loads.Failed(self.loads, itemID) then return end
    local waiting = pending[itemID]
    if not waiting then
        local pool = self.pendingPool
        waiting = pool[#pool]
        if waiting then pool[#pool] = nil else waiting = {} end
        pending[itemID] = waiting
    end
    if waiting[#waiting] ~= button then waiting[#waiting + 1] = button end
    Loads.Request(self.loads, itemID)
end

local function PaintQuality(self, record, quality)
    if record.quality == quality or not self.config.qualityColor then return end
    local r, g, b = 1, 1, 1
    -- WoW Forever has no global GetItemQualityColor; C_Item has it on both clients.
    if type(quality) == "number" then
        r, g, b = C_Item.GetItemQualityColor(quality)
        if not S.Public(r) or not S.Public(g) or not S.Public(b) then r, g, b = 1, 1, 1 end
    end
    record.label:SetTextColor(r, g, b)
    record.quality = quality
end

-- info: the slot's cached read (SlotCache.lua); callers checked bag and slot.
local function Paint(self, button, pending, info)
    local record = self.overlays[button]
    if not self.config.showItemLevel or not info or not S.Public(info) then
        Hide(record)
        return
    end
    if S.Public(info.isFiltered) and info.isFiltered then
        Hide(record)
        return
    end
    local link, itemID, quality = info.hyperlink, info.itemID, info.quality
    if not S.Public(link) or not link or not S.Public(itemID) or not S.Public(quality) then
        Hide(record)
        return
    end
    if not record then
        record = {}
        self.overlays[button] = record
    end
    if record.link ~= link then
        record.link, record.level, record.gear, record.unknownLink = link, nil, nil, nil
    end
    if record.gear == nil then
        local equippable = C_Item.IsEquippableItem(link)
        if not S.Public(equippable) then
            Hide(record)
            return
        end
        record.gear = equippable == true
    end
    if not record.gear then
        if record.label then record.label:Hide() end
        return
    end
    record = EnsureLabel(self, button)
    if not record then return end
    Style(self, record)
    if record.level == nil then
        local level = C_Item.GetDetailedItemLevelInfo(link)
        if S.Public(level) and type(level) == "number" and level > 0 then
            record.level = level
            record.label:SetText(tostring(level))
        elseif type(itemID) == "number" then
            WaitForItem(self, pending, itemID, button)
        end
    end
    if not record.level then
        if not self.readableValues then
            record.label:Hide()
            return
        end
        if record.unknownLink ~= link then
            record.unknownLink = link
            record.label:SetText("?")
        end
    end
    PaintQuality(self, record, quality)
    record.label:Show()
end

-- SlotCache resolves the current instance's binding before choosing a badge.
-- Account-bound items keep WB; Warbound until equipped uses its own WuE badge.
local BIND = Enum.ItemBind
local BIND_BADGES = {
    [BIND.OnEquip] = "BoE", [BIND.ToWoWAccount] = "WB", [BIND.ToBnetAccount] = "WB",
    [BIND.ToBnetAccountUntilEquipped] = "WuE",
}

local function PaintBindBadge(self, button, pending, info)
    local record = self.overlays[button]
    if not self.config.showBindBadge or NS.Client.isForever or not info or not S.Public(info)
        or not S.Public(info.hyperlink) or not S.Public(info.itemID)
        or (S.Public(info.isFiltered) and info.isFiltered) then
        if record and record.bindBadge then record.bindBadge:Hide() end
        return
    end
    record = record or {}
    self.overlays[button] = record
    local link = info.hyperlink
    if record.bindLink ~= link then
        record.bindLink, record.bindType = link, nil
    end
    if record.bindType == nil then
        local bindType = select(14, C_Item.GetItemInfo(link))
        if not S.Finite(bindType) then
            if S.Finite(info.itemID) then WaitForItem(self, pending, info.itemID, button) end
            if record.bindBadge then record.bindBadge:Hide() end
            return
        end
        record.bindType = bindType
    end
    if record.bindInfo ~= info then
        record.binding = Slots.Binding(button:GetBagID(), button:GetID(), record.bindType)
        if record.binding ~= nil then record.bindInfo = info end
    end
    local text = BIND_BADGES[record.binding]
    if not text then
        if record.bindBadge then record.bindBadge:Hide() end
        return
    end
    if not record.bindBadge then
        if NS.IsCombatLocked() and not Private.BagLayout.Frame(button) then
            self.needsItemRefresh = true
            S.Queue("bags")
            return
        end
        record.bindBadge = OverlayText(button, "BOTTOMLEFT", 2, 2, "LEFT")
    end
    if not record.bindStyled then
        S.BagsStyleText(record.bindBadge, self.config, self.fontPath, 10)
        record.bindStyled = true
    end
    -- A refresh repaints only a badge whose text changed.
    if record.bindText ~= text then
        record.bindBadge:SetText(text)
        record.bindBadge:SetTextColor(text == "BoE" and .55 or .92, text == "BoE" and .85 or .76, .98)
        record.bindText = text
    end
    record.bindBadge:Show()
end

local function ItemInfoReceived(module, _, itemID, success)
    if not S.Public(itemID) then return end
    local waiting = module.pending[itemID]
    local bankWaiting = module.bankPending[itemID]
    if not waiting and not bankWaiting then return end
    local loaded = S.Public(success) and success == true
    module.pending[itemID] = nil
    -- A failure nothing waits for is not remembered.
    Loads.Received(module.loads, itemID, loaded or not waiting)
    if waiting and module.frame and module.frame:IsVisible() then
        for i = 1, #waiting do
            local button = waiting[i]
            local bag, slot = button:GetBagID(), button:GetID()
            local info = S.Finite(bag) and S.Finite(slot) and Slots.Get(bag, slot)
            if module.config.showItemLevel then Paint(module, button, module.pending, info) end
            PaintBindBadge(module, button, module.pending, info)
        end
    end
    if waiting then
        for i = #waiting, 1, -1 do waiting[i] = nil end
        module.pendingPool[#module.pendingPool + 1] = waiting
    end
    if bankWaiting then module:OnBankItemInfoReceived(itemID, success, bankWaiting) end
    module:ResumeItemInfo()
end
M.ItemInfoReceived = ItemInfoReceived
M.StyleItemLevel = Style

-- The bag and native bank share one listener but own separate load requests.
-- The client may finish a request while its window has no listener.
function M:PauseItemInfo()
    if self.loads.count > 0 and not self.frame:IsVisible() then Loads.Reset(self.loads) end
    if (self.bankLoads.count > 0 or next(self.bankPending)) and not BankFrame.BankPanel:IsVisible() then
        for itemID in pairs(self.bankPending) do self.bankPending[itemID] = nil end
        Loads.Reset(self.bankLoads)
    end
    self:ResumeItemInfo()
end

function M:ResumeItemInfo()
    if next(self.pending) and self.frame:IsVisible()
        or next(self.bankPending) and BankFrame.BankPanel:IsVisible() then
        self.context:Event("GET_ITEM_INFO_RECEIVED", ItemInfoReceived, IN_COMBAT)
    else
        self.context:RemoveEvent("GET_ITEM_INFO_RECEIVED")
    end
end
M.PaintItemLevelQuality = PaintQuality

local function HideItemLevels(self)
    if self.itemLevelsHidden then return end
    for _, record in pairs(self.overlays) do
        if record.label then record.label:Hide() end
    end
    self.itemLevelsHidden = true
end

local function HideBindBadges(self)
    if self.bindBadgesHidden then return end
    for _, record in pairs(self.overlays) do
        if record.bindBadge then record.bindBadge:Hide() end
    end
    self.bindBadgesHidden = true
end

-- Bags.lua, the inventory view and the bank view read slots through the
-- shared cache (SlotCache.lua): an unchanged bag costs no client call.
function M:UpdateVisible()
    local frame = self.frame
    if not self.active or not frame or not frame:IsVisible() then return end
    if NS.IsCombatLocked() then self.needsItemRefresh = true end
    if not self.config.showItemLevel then
        HideItemLevels(self)
    else
        self.itemLevelsHidden = false
    end
    if not self.config.showBindBadge then
        HideBindBadges(self)
    else
        self.bindBadgesHidden = false
    end

    if not self.config.showItemLevel and not self.config.showBindBadge then
        if next(self.pending) or self.loads.count > 0 then
            ClearPending(self)
            Loads.Reset(self.loads)
            self:ResumeItemInfo()
        end
        StyleVisibleSlots(self, frame)
        return
    end
    local pending = self.pending
    ClearPending(self)
    for bag = 0, Constants.InventoryConstants.NumBagSlots do Slots.Sync(bag) end
    for _, button in frame:EnumerateValidItems() do
        self:StyleSlot(button)
        local bag, slot = button:GetBagID(), button:GetID()
        local info = S.Finite(bag) and S.Finite(slot) and Slots.Get(bag, slot)
        if not info then
            Hide(self.overlays[button])
        else
            if self.config.showItemLevel then Paint(self, button, pending, info) end
            PaintBindBadge(self, button, pending, info)
        end
    end
    Loads.Prune(self.loads, pending)
    self:ResumeItemInfo()
end

local function RefreshMovers()
    if M.active and S.editMode then S.RefreshOwnedMovers("bags") end
end

local function CombinedItemsUpdated()
    if M.active then M:UpdateVisible() end
end

-- A native show is followed by Blizzard's anchor pass, whose post-hook lays the
-- window out; a stale open-bag list marks that pass as due (BagWindow.lua).
-- ContainerFrame_GenerateFrame, and on Forever also the combined bag's OnShow,
-- run it (ContainerFrame.lua, forever d9c22e32 1295-1318 and 2857-2862).
local function ShownWindowLayout()
    if NS.IsCombatLocked() or not M.NativeAnchorPassDue() then M:RefreshWindowLayout() end
end

local function CombinedShown()
    if not M.active then return end
    Loads.Retry(M.loads)
    local style = M.windows and M.windows[M.frame]
    if style then Private.BagMotion.Play(style.shell, M.config) end
    M:UpdateVisible()
    ShownWindowLayout()
    RefreshMovers()
end

local function CombinedHidden()
    if M.active and (next(M.pending) or M.loads.count > 0) then M:PauseItemInfo() end
    RefreshMovers()
end

local function ReagentItemsUpdated()
    if M.active then StyleVisibleSlots(M, ContainerFrame6) end
end

local function ReagentHidden()
    if M.active then Private.InventoryView.Request() end
    RefreshMovers()
end

local function ReagentShown()
    if not M.active then return end
    StyleVisibleSlots(M, ContainerFrame6)
    Private.InventoryView.Request()
    ShownWindowLayout()
    RefreshMovers()
end

-- A pooled item button can be reassigned to a different bag or slot. The pool
-- hands its buttons out in hash order (Blizzard_SharedXMLBase/Pools.lua), so
-- each open moves a few: only a button whose slot changed is styled again.
local function NativeSlotsAssigned(frame)
    if not M.active then return end
    local rebind = Slots.onBagChanged and (frame == M.frame or frame == ContainerFrame6 and Private.ReagentInventory.attached)
        and Private.ItemActions.BeginRebind()
    for _, button in frame:EnumerateValidItems() do
        local record = M.overlays[button]
        if record or rebind then
            local bag, slot = button:GetBagID(), button:GetID()
            local valid = S.Finite(bag) and S.Finite(slot)
            if record and (not valid or record.strokeKey ~= bag * Slots.KEY + slot) then
                record.slotStyle, record.strokeKey = nil, nil
            end
            if rebind and valid then rebind(button, bag, slot) end
        end
    end
end

local function StandaloneItemsUpdated(frame)
    if M.active and M.windows and M.windows[frame] then StyleVisibleSlots(M, frame) end
end

-- Blizzard's accessibility palette changed (ColorManager.lua UpdateColorData,
-- run for every colorblind override change): the quality strokes ask again.
local function SlotColorsChanged(module)
    module.slotPaintRevision = (module.slotPaintRevision or 0) + 1
    module.slotStyle = (module.slotStyle or 0) + 1
    StyleVisibleSlots(module, module.frame)
    StyleVisibleSlots(module, ContainerFrame6)
    if module.standaloneFrames then
        for _, frame in ipairs(module.standaloneFrames) do StandaloneItemsUpdated(frame) end
    end
    -- The keyring's own buttons (KeyringInventory.lua) restyle in the view's pass.
    if Private.InventoryView.active then Private.InventoryView.Request() end
end

local function StandaloneShown(frame)
    if M.active then M:StyleStandaloneWindow(frame) end
end

local function InstallStandaloneHooks(self)
    local container = NS.Client.isForever and ContainerFrameContainer
    local frames = container and container.ContainerFrames
    if not frames then return end
    -- The keyring uses the first available individual frame. The backpack
    -- only takes bag 0 and the reagent template is already handled above.
    -- Forever 3d8abb1d: Mainline/ContainerFrame.lua and ContainerFrame.xml.
    local standalone = {}
    for _, frame in ipairs(frames) do
        if frame ~= ContainerFrame1 and frame ~= ContainerFrame6 then
            standalone[#standalone + 1] = frame
            hooksecurefunc(frame, "UpdateItemSlots", NativeSlotsAssigned)
            hooksecurefunc(frame, "UpdateItems", StandaloneItemsUpdated)
            frame:HookScript("OnShow", StandaloneShown)
        end
    end
    self.standaloneFrames = standalone
end

local function InstallHooks(self)
    if self.hooked then return end
    local frame = self.frame
    hooksecurefunc(frame, "UpdateItemSlots", NativeSlotsAssigned)
    hooksecurefunc(frame, "UpdateItems", CombinedItemsUpdated)
    if frame.UpdateSearchBox then hooksecurefunc(frame, "UpdateSearchBox", Private.InventoryView.NativeSearchMoved) end
    if ContainerFrame1 and ContainerFrame1.UpdateSearchBox then
        hooksecurefunc(ContainerFrame1, "UpdateSearchBox", Private.InventoryView.NativeSearchMoved)
    end
    frame:HookScript("OnShow", CombinedShown)
    frame:HookScript("OnHide", CombinedHidden)
    -- GenerateFrame also reassigns the reagent pool.
    hooksecurefunc(ContainerFrame6, "UpdateItemSlots", NativeSlotsAssigned)
    hooksecurefunc(ContainerFrame6, "UpdateItems", ReagentItemsUpdated)
    ContainerFrame6:HookScript("OnShow", ReagentShown)
    ContainerFrame6:HookScript("OnHide", ReagentHidden)
    hooksecurefunc("UpdateContainerFrameAnchors", M.AfterNativeWindowLayout)
    InstallStandaloneHooks(self)
    self.hooked = true
end

-- CVar events can run before GetCVar exposes the committed value. Never
-- write from that event stack; an owned write also suppresses its own event.
local function SetCombinedMode(module)
    module.writingCombinedMode = true
    local applied = module.context:CVar("combinedBags", 1)
    module.writingCombinedMode = nil
    return applied
end

local function ApplyCombinedMode(module)
    if NS.InCombat() then
        S.Queue("bags")
        return
    end
    local mode = C_CVar.GetCVar("combinedBags")
    if S.Public(mode) and mode == "0" then
        SetCombinedMode(module)
        mode = C_CVar.GetCVar("combinedBags")
    end
    module.combinedBagConfigured = S.Public(mode) and mode == "1" or nil
end

local function CombinedModeChanged(module, _, useCombinedBags)
    if module.writingCombinedMode then return end
    if S.Public(useCombinedBags) and useCombinedBags == true then
        module.combinedBagConfigured = true
        if module.combinedModeJob then module.combinedModeJob:Cancel() end
        return
    end
    module.combinedBagConfigured = nil
    if NS.InCombat() then
        S.Queue("bags")
        return
    end
    module.combinedModeJob = module.combinedModeJob or module.context:Coalesce(0, ApplyCombinedMode)
    module.combinedModeJob:Request()
end

local function CombatEnded(module)
    module:RefreshWindowLayout()
    -- Organised views already handle regen. Plain tabs only need their click target back.
    local bank = Private.BankInventory
    if bank.modeButton and not bank.watching and not NS.Client.isForever and BankFrame.BankPanel:IsVisible() then
        if NS.InCombat() then bank.DeferResume() else Private.BankActions.Reenter(bank.modeButton) end
    end
end

-- The Bags sub-modules, run in this order after this file's own refresh and
-- stop. Each entry: the Private table its file exports, its refresh method,
-- its stop method (nil: nothing to do there); retail: the file loads on
-- Retail only. Their files load after this one.
local SUBMODULES = {
    { "PlayerGear", "Refresh", "Disable" },                   -- cached character eligibility
    { "BagTransmog", "Refresh", "Disable" },                  -- item collection labels and tooltip lines
    { "UpgradeMarker", "Refresh", "Disable" },                -- worn equipment, for the upgrade arrow
    { "PhysicalSort", nil, "Stop" },
    { "ReagentInventory", "Refresh", "Release" },             -- native reagent slots in the Suite grid
    { "InventoryView", "Refresh", "Disable" },                -- the Suite grid of the combined bag
    { "BankInventory", "Refresh", "Disable" }, -- the organized bank view
    { "BankWindow", "Refresh", "Disable", retail = true },    -- the bank window's size and place
    { "BagFinance", "Enable", "Disable" },                    -- the currency and gold history line
    { "AutoSplit", nil, "Stop" },                             -- a running automatic split
    { "StackSplitter", "Refresh", "Close" },                  -- split presets beside Blizzard's window
    { "SortDirection", "Refresh", "Restore" },                -- Blizzard's bag sorting direction
    { "BuybackSearch", "Refresh", "Disable" },                -- search the merchant buyback tab
    { "BagCaption", "Refresh", "Release" },                   -- the windows' minimize, maximize and close
    { "NativeBagBar", "Refresh", "Disable" },                 -- bottom-screen native bag buttons
    { "BagsIdle", "Refresh", "Disable" },                     -- pauses the listeners above in a fight with the bags closed
}
M.SUBMODULES = SUBMODULES
local REFRESH, STOP = 2, 3

local function RunSubmodules(slot)
    for i = 1, #SUBMODULES do
        local entry = SUBMODULES[i]
        local method = entry[slot]
        if method and not (entry.retail and NS.Client.isForever) then Private[entry[1]][method]() end
    end
end

function M:WatchBackpackBindings(active)
    if not NS.Client.isForever then return end
    if active then
        local equipped = Private.EquippedBags
        self.context:Event("UPDATE_BINDINGS", equipped.RefreshBackpackBindings, IN_COMBAT)
        self.context:Event("BAG_UPDATE", equipped.BackpackBagsChanged, IN_COMBAT)
        self.context:Event("CVAR_UPDATE", equipped.BackpackStyleChanged, IN_COMBAT)
    else
        self.context:RemoveEvent("UPDATE_BINDINGS")
        self.context:RemoveEvent("BAG_UPDATE")
        self.context:RemoveEvent("CVAR_UPDATE")
    end
end

function M:Enable()
    self.frame = ContainerFrameCombinedBags
    Slots.Start()
    InstallHooks(self)
    self.context:Event("USE_COMBINED_BAGS_CHANGED", CombinedModeChanged, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_ENABLED", CombatEnded, IN_COMBAT)
    if NS.Client.isForever then self.context:Event("INPUT_DEVICE_INTERFACE_TRANSITION", M.Refresh) end
    self.context:Callback("ColorManager.OnColorDataUpdated", SlotColorsChanged)
    self:WatchBackpackBindings(true)
    self:Refresh() -- also applies the bank's item levels, once their font is known
end

-- The settings each refresh step repaints from. The item level text reads
-- every setting of the catalog section "itemLevels" (MSUF_Suite/Core/Catalog/
-- Bags.lua) except its switches, so a new text option joins it on its own.
local SLOT_KEYS = { "backgroundColor", "accentColor", "slotBorderWidth", "emptySlotBorderWidth" }
local WINDOW_KEYS = { "look", "backgroundOpacity", "windowPresentation",
    "backpackBorderStyle", "backpackBorderColor", "backpackBorderWidth", "backpackBorderOpacity" }
local LEVEL_KEYS = { "balanceGold", "showItemLevel", "showBindBadge", "showBankItemLevel" }
local GOLD_KEYS = { "showSessionGold", "goldPeriod" }
local LABEL_KEYS, VISUAL_KEYS = {}, {}
do
    local switches = {}
    for i = 1, #LEVEL_KEYS do switches[LEVEL_KEYS[i]] = true end
    for _, rule in ipairs(NS.SuiteCatalog.bags.controls) do
        if rule.section == "itemLevels" and not switches[rule.key] then LABEL_KEYS[#LABEL_KEYS + 1] = rule.key end
    end
    for _, keys in ipairs({ SLOT_KEYS, WINDOW_KEYS, LABEL_KEYS, LEVEL_KEYS, GOLD_KEYS }) do
        for i = 1, #keys do VISUAL_KEYS[#VISUAL_KEYS + 1] = keys[i] end
    end
end

local function Changed(c, last, keys)
    for i = 1, #keys do
        if last[keys[i]] ~= c[keys[i]] then return true end
    end
    return false
end

-- slot, window, label, level and gold: whether each step must run again.
local function VisualChanges(c, last)
    if not last then return true, true, true, true, true end
    local slot = Changed(c, last, SLOT_KEYS)
    local window = slot or Changed(c, last, WINDOW_KEYS) or last.editMode ~= S.editMode
    return slot, window, Changed(c, last, LABEL_KEYS), Changed(c, last, LEVEL_KEYS), Changed(c, last, GOLD_KEYS)
end

local function RememberVisuals(self, c)
    local last = self.appliedVisual or {}
    for i = 1, #VISUAL_KEYS do last[VISUAL_KEYS[i]] = c[VISUAL_KEYS[i]] end
    last.editMode = S.editMode
    self.appliedVisual = last
end

function M:Refresh()
    Private.BagMotion.StopAll()
    if not self.combinedBagConfigured then
        if NS.InCombat() then
            -- An already combined native bag needs no CVar change on reload.
            local mode = NS.startingBeforeLockdown and not NS.IsCombatLocked() and C_CVar.GetCVar("combinedBags")
            if not S.Public(mode) or mode ~= "1" then
                S.Queue("bags")
                return
            end
        elseif not SetCombinedMode(self) then
            error("MSUF Suite Bags could not enable Blizzard's combined bag")
        end
        self.combinedBagConfigured = true
    end
    local c, last = self.config, self.appliedVisual
    local slotChanged, windowChanged, labelChanged, levelChanged, goldChanged = VisualChanges(c, last)
    local border, shape = Private.BagAppearance.DefaultBorder(c), Private.BagAppearance.WindowShape()
    windowChanged = windowChanged or self.defaultBorder ~= border or self.windowShape ~= shape
    slotChanged = slotChanged or self.slotShape ~= Private.BagAppearance.shapes.slot
    self.defaultBorder, self.windowShape, self.slotShape = border, shape, Private.BagAppearance.shapes.slot
    local fontPath, fontRevision = S.ResolveFont(c.font) or S.GlobalFontPath(), S.FontRevision
    local readable = S.ReadableValues and S.ReadableValues() or false
    if self.fontPath ~= fontPath or self.fontRevision ~= fontRevision or self.readableValues ~= readable then
        self.readableValues = readable
        self.fontPath, self.fontRevision = fontPath, fontRevision
        labelChanged = true
    end
    local deferredWindow = self.needsStandaloneWindow or self.needsRoundedWindow
    self.needsRoundedWindow = nil
    if windowChanged or deferredWindow then self:StyleWindows() end
    if goldChanged then self:ApplyGoldEvents() end
    if labelChanged then
        self.stackFlags = S.FontFlags(OUTLINES[c.fontOutline] or "OUTLINE", c.fontRendering)
        self.countR, self.countG, self.countB = S.RGB(c.itemCountColor)
        Private.GridView.ForgetFonts()
        for _, record in pairs(self.overlays) do record.bindStyled = nil end
        if self.windows then
            for _, textures in pairs(self.windows) do
                if textures.goldLabel then S.BagsStyleText(textures.goldLabel, c, fontPath, 11) end
                if textures.dailyGoldLabel then S.BagsStyleText(textures.dailyGoldLabel, c, fontPath, 11) end
                if textures.heading then S.BagsStyleText(textures.heading, c, fontPath, 22) end
            end
        end
        self.labelStyle = (self.labelStyle or 0) + 1
    end
    if slotChanged then
        self.slotPaintRevision = (self.slotPaintRevision or 0) + 1
        self.slotStyle = (self.slotStyle or 0) + 1
    end
    local deferredItems = self.needsItemRefresh
    if slotChanged or labelChanged or levelChanged or deferredItems then self:UpdateVisible() end
    if labelChanged or levelChanged or self.needsBankRefresh then
        self:ApplyBankLevels()
        self.needsBankRefresh = nil
    end
    if slotChanged or deferredItems then StyleVisibleSlots(self, ContainerFrame6) end
    if self.standaloneFrames and (slotChanged or deferredItems or deferredWindow) then
        for _, frame in ipairs(self.standaloneFrames) do StandaloneItemsUpdated(frame) end
    end
    self.needsItemRefresh = nil
    self:RefreshWindowLayout()
    RememberVisuals(self, c)
    Private.BagWidgets.Refresh()
    RunSubmodules(REFRESH)
    if NS.Client.isForever then Private.EquippedBags.RefreshBackpackBindings(self) end
end


function M:Disable()
    if NS.Client.isForever then Private.EquippedBags.ClearBackpackBindings() end
    Private.CurrencyPicker.Close()
    self:CancelWindowDrag()
    self.combinedBagConfigured, self.writingCombinedMode = nil, nil
    if self.combinedModeJob then self.combinedModeJob:Cancel() end
    self.appliedVisual, self.needsStandaloneWindow = nil, nil
    self.context:RemoveEvent("PLAYER_MONEY")
    NS.GoldLedger.WatchToday(self, nil)
    self.context:RemoveEvent("PLAYER_ENTERING_WORLD")
    for button, record in pairs(self.overlays) do
        Hide(record)
        if record.slotOuter then
            if record.iconShape then Private.BagSlotAppearance.Shape(record, button, nil) end
            record.slotOuter:Hide()
            record.slotInner:Hide()
            if record.slotEdges then
                for i = 1, #record.slotEdges do record.slotEdges[i]:Hide() end
            end
            record.slotNativeActive = false
            record.nativeBg = nil
        end
    end
    self:HideBankLevels()
    self.context:RemoveEvent("BANKFRAME_OPENED")
    self:RestoreWindows()
    Slots.Stop()
    ClearPending(self)
    self.pending, self.pendingPool = {}, {}
    Loads.Reset(self.loads)
    M.NativeAnchorPass()
    self.nativeScale = nil
    self.frame = nil
    RunSubmodules(STOP)
end

Private.BagsModule = M
S.Install("bags", M)
