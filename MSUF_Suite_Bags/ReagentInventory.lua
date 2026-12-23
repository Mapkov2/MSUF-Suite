local _, P = ...
local NS, S, M = P.NS, P.Suite, P.BagsModule
-- attached: Blizzard's reagent window is open and its buttons sit in the bag.
-- slots: how many buttons of the Suite's own stand in while it is closed.
local Reagent = { buttons = {}, controls = {}, pooled = setmetatable({}, { __mode = "k" }), attached = false, slots = 0 }
P.ReagentInventory = Reagent
local BAG = Enum.BagIndex.ReagentBag
local closeDelegate, mergedOnHide
local holder, own, versions, combatVersions = nil, {}, {}, {}

function Reagent.Enabled(c)
    local view, modes = c.inventoryView, NS.BagsView
    return view ~= modes.BLIZZARD_GRID and (NS.BagsViewsWithReagents[view] or c.combineReagentBag == true)
        and not S.GamepadUI()
end

local function Changed()
    if not M.active then return end
    if not P.InventoryView.active or not P.InventoryView.frame:IsVisible() then
        P.InventoryView.hiddenLayoutDirty = true
        return
    end
    P.InventoryIndex.Invalidate(P.InventoryView.index)
    P.InventoryView.positionsDirty = true
    for _, slot in pairs(P.InventoryView.slotState) do slot.x, slot.y = nil, nil end
    P.InventoryView.Request()
end

local function Property(frame, getter, setter, value)
    local ctx = Reagent.context
    local set = NS.IsCombatLocked() and ctx.UnprotectedProperty or ctx.Property
    return set(ctx, frame, getter, setter, value)
end

-- ToggleBackpack_Combined hides only the combined frame. Wait for its
-- return: closing inside OnHide would steal a bag from ToggleAllBags'
-- running count. The X and minimize already go through CloseAllBags.
local function AfterToggle()
    if not mergedOnHide then return end
    mergedOnHide = nil
    if not M.active or NS.InCombat() or M.frame:IsShown() or not Reagent.Enabled(M.config) then return end
    if not NS.Safety.CanAccessFrame(ContainerFrame6) or not ContainerFrame6:IsShown() then return end
    -- A direct Hide would rebuild Blizzard's bagsShown cache from addon
    -- code. RestrictedFrames.lua Hide(true) skips the statehidden attribute.
    if not closeDelegate then
        closeDelegate = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        closeDelegate:SetFrameRef("reagent", ContainerFrame6)
    end
    closeDelegate:Execute('self:GetFrameRef("reagent"):Hide(true)')
end

local function ReagentHidden()
    mergedOnHide = nil
    Changed()
end

-- Blizzard's buttons go back to their own window.
local function Detach()
    local layout, context = P.BagLayout, Reagent.context
    for button in pairs(Reagent.buttons) do
        layout.RestoreProperty(context, button, "SetParent")
        Reagent.buttons[button] = nil
    end
    for control in pairs(Reagent.controls) do
        layout.HideControl(context, control, false)
        Reagent.controls[control] = nil
    end
    layout.HideControl(context, ContainerFrame6, false)
    Reagent.attached = false
end

-- Keeps the first size own slots; the others are painted anew when they come
-- back. Hiding the button Blizzard's stack split window belongs to would close
-- that window from addon code.
local function Trim(size)
    local view, before = P.InventoryView, Reagent.slots
    for slot = size + 1, before do
        local button = own[slot]
        versions[slot], combatVersions[slot] = nil, nil
        if StackSplitFrame:IsShown() and StackSplitFrame.owner == button then
            button:ClearAllPoints()
            view.slotState[button] = nil
        else
            button:Hide()
        end
    end
    Reagent.slots = size
    -- Blizzard grays its own locked slots only: these need the lock event.
    if (before > 0) ~= (size > 0) and view.frame:IsVisible() then view.RegisterEvents() end
end

function Reagent.CanMoveSlots()
    for slot = 1, Reagent.slots do
        if not P.BagLayout.Frame(own[slot]) then return false end
    end
    return true
end

function Reagent.Release(windowHidden)
    mergedOnHide = nil
    if not Reagent.active then return end
    if NS.IsCombatLocked() and (Reagent.attached or not P.BagLayout.Frame(P.InventoryView.frame)
        or not Reagent.CanMoveSlots()) then
        S.Queue("bags")
        return
    end
    local attached = Reagent.attached
    Reagent.active = false
    Trim(0)
    if attached then
        Detach()
        for _, button in ContainerFrame6:EnumerateValidItems() do
            P.InventoryRendering.RestoreSlot(button)
            button:Show()
        end
        ContainerFrame6:UpdateItemLayout()
        if M.active and not NS.InCombat() and M.frame:IsShown() then M:ApplyWindowLayout() end
    end
    Changed()
    mergedOnHide = attached and windowHidden and not M.frame:IsShown()
end

-- Closing the bag ends the new state of its slots, as for Blizzard's own.
function Reagent.Close()
    for slot = 1, Reagent.slots do C_NewItems.RemoveNewItem(BAG, slot) end
    Reagent.Release(true)
end

function Reagent.OwnsBag(bag)
    return Reagent.slots > 0 and S.Finite(bag) and bag == BAG
end

local function MuteChildren(...)
    for i = 1, select("#", ...) do
        local child = select(i, ...)
        if NS.Safety.CanAccessFrame(child) and not Reagent.pooled[child] then
            P.BagLayout.HideControl(Reagent.context, child, true)
            Reagent.controls[child] = true
        end
    end
end

-- An open stack split keeps the button it belongs to until it is finished.
local function SplitHolds(view)
    local owner = StackSplitFrame:IsShown() and StackSplitFrame.owner
    if not owner or not view.visibleButtons[owner] then return false end
    view.splitPending = true
    return true
end

local function CanAttach(frame, view, inCombat)
    local host, layout = view.frame, P.BagLayout
    if inCombat and (not layout.Frame(frame) or not layout.Frame(host)
        or not frame:IsVisible() or not host:IsVisible()) then return false end
    if SplitHolds(view) then return false end
    local splitOwner = StackSplitFrame:IsShown() and StackSplitFrame.owner
    if not inCombat and not splitOwner then return true end
    for _, button in frame:EnumerateValidItems() do
        if button == splitOwner then
            view.splitPending = true
            return false
        end
        if inCombat and not layout.Frame(button) then return false end
    end
    return true
end

-- Blizzard's code reads the bag from the parent's ID and nothing the Suite
-- wrote, so a click uses the item like one on Blizzard's own slot. The
-- template's Initialize would write fields that make the client refuse it.
local function Slot(frame, slot)
    local button = own[slot]
    if not button then
        if not holder then
            holder = P.ChildFrame("Frame", frame)
            holder:SetID(BAG)
            -- The slots sit on the level of Blizzard's own, below the Suite's controls.
            holder:SetFrameLevel(frame:GetFrameLevel())
        end
        button = P.ChildFrame("ItemButton", holder, "ContainerFrameItemButtonTemplate")
        button:SetID(slot)
        own[slot] = button
    end
    return button
end

local function PaintContents(cache, button, slot)
    local info, _, version = cache.Get(BAG, slot)
    if versions[slot] == version then return end
    versions[slot] = version
    P.BagSlotAppearance.Contents(button, info, cache.questInfo[BAG * cache.KEY + slot])
    SetItemButtonCount(button, info and S.Finite(info.stackCount) and info.stackCount or 0)
    button:SetMatchesSearch(not info or not S.Public(info.isFiltered) or info.isFiltered ~= true)
    button:UpdateItemContextMatching()
end

-- The combat layout is fixed, but its Suite buttons have no Blizzard container
-- listening for changes. Update only their contents, without moving or creating slots.
function Reagent.RefreshContents()
    local cache = P.SlotCache
    cache.Sync(BAG)
    for slot = 1, Reagent.slots do
        local button = own[slot]
        local info, _, version = cache.Get(BAG, slot)
        if version ~= versions[slot] and version ~= combatVersions[slot] and NS.Safety.CanAccessFrame(button) then
            -- Only icon, count and tint on the existing slot. Repaint all overlays
            -- and the cooldown child when layout is allowed again.
            P.BagSlotAppearance.ItemIcon(button, info)
            SetItemButtonCount(button, info and S.Finite(info.stackCount) and info.stackCount or 0)
            SetItemButtonDesaturated(button, info ~= nil and S.Public(info.isLocked) and info.isLocked == true)
            M:StyleSlot(button)
            combatVersions[slot] = version
        end
    end
end

-- Opening the backpack leaves Blizzard's reagent window closed. The Suite must
-- not open it: OpenBag from addon code taints every bag slot, and the client
-- then refuses potions, food and toys. Its own buttons show the slots instead.
local function ShowOwn(view, size)
    if Reagent.attached then Detach() end
    if Reagent.slots ~= size then P.InventoryIndex.Invalidate(view.index) end
    local cache = P.SlotCache
    for slot = 1, size do
        local button = Slot(view.frame, slot)
        PaintContents(cache, button, slot)
        M:StyleSlot(button)
    end
    Trim(size)
    Reagent.active = true
end

-- The overlays (crafting quality, cosmetics) come from the item data. The next
-- pass paints a slot again that was painted without it, as Blizzard's window
-- does once its items are loaded (ContainerFrameMixin:AddItemsForRefresh).
function Reagent.ItemDataReceived(itemID)
    for slot = 1, Reagent.slots do
        local info = P.SlotCache.Get(BAG, slot)
        if info and S.Public(info.itemID) and info.itemID == itemID then versions[slot] = nil end
    end
end

-- Keep an open native reagent container shown and listening to its events.
-- Only its shell is muted; its own buttons retain Blizzard's bag/slot identity,
-- item actions, cooldowns, search, tooltips and new-item handling.
function Reagent.Prepare()
    local view, frame = P.InventoryView, ContainerFrame6
    if not Reagent.Enabled(M.config) or not view.frame:IsVisible() then
        Reagent.Release()
        return
    end
    local native = frame:IsShown()
    -- Blizzard's Open All Bags can show the reagent frame during combat. Check
    -- the whole pool before muting it, and let an open native stack split finish.
    if native and not Reagent.attached and not CanAttach(frame, view, NS.InCombat()) then
        -- If the native window cannot lend its slots, retire our movable
        -- copies. Keep a split owner and any locked buttons until safe.
        if Reagent.active and frame:IsVisible() and not StackSplitFrame:IsShown() then Reagent.Release() end
        if not Reagent.active then return end
        native = false
    elseif not native and Reagent.attached and SplitHolds(view) then
        return
    end
    local size = P.SlotCache.Sync(BAG)
    if not S.Finite(size) or size == 0 then
        Reagent.Release()
        return
    end
    if not native then return ShowOwn(view, size) end
    if NS.IsCombatLocked() and not P.BagLayout.Frame(frame) then return end
    if not Reagent.attached then
        P.InventoryIndex.Invalidate(view.index)
        Reagent.active, Reagent.attached = true, true
        Trim(0)
        if not NS.InCombat() then M:ApplyWindowLayout() end
    end
    Property(frame, "GetAlpha", "SetAlpha", 0)
    Property(frame, "IsMouseEnabled", "EnableMouse", false)
    Reagent.generation = (Reagent.generation or 0) + 1
    for _, button in frame:EnumerateValidItems() do
        if not NS.IsCombatLocked() or P.BagLayout.Frame(button) then
            Reagent.pooled[button] = true
            if Reagent.controls[button] then
                Reagent.context:HideControl(button, false)
                Reagent.controls[button] = nil
            end
            Property(button, "GetParent", "SetParent", view.frame)
            Reagent.buttons[button] = Reagent.generation
            M:StyleSlot(button)
        end
    end
    for button, generation in pairs(Reagent.buttons) do
        if generation ~= Reagent.generation and (not NS.IsCombatLocked() or P.BagLayout.Frame(button)) then
            P.BagLayout.RestoreProperty(Reagent.context, button, "SetParent")
            Reagent.buttons[button] = nil
        end
    end
    MuteChildren(frame:GetChildren())
end

function Reagent.Refresh()
    -- Only property records are used and restored explicitly: releasing a
    -- second module context would also release the main Bags skin ownership.
    Reagent.context = Reagent.context or S.NewContext("bags")
    if not Reagent.hooked then
        hooksecurefunc(ContainerFrame6, "UpdateItems", Changed)
        -- A layout only re-anchors; Bags.lua restyles the slots UpdateItemSlots moved.
        hooksecurefunc(ContainerFrame6, "UpdateItemLayout", Changed)
        ContainerFrame6:HookScript("OnHide", ReagentHidden)
        hooksecurefunc("ToggleBackpack_Combined", AfterToggle)
        Reagent.hooked = true
    end
    if not Reagent.Enabled(M.config) or not M.frame:IsShown() then Reagent.Release() end
end

function Reagent.AppendButtons(buttons, order)
    local base = BAG * P.SlotCache.KEY
    for slot = 1, Reagent.slots do
        buttons[base + slot], order[#order + 1] = own[slot], base + slot
    end
    if not Reagent.attached then return end
    for _, button in ContainerFrame6:EnumerateValidItems() do
        local slot = button:GetID()
        if S.Finite(slot) and slot > 0 and slot < P.SlotCache.KEY then
            local key = base + slot
            if not buttons[key] then order[#order + 1] = key end
            buttons[key] = button
        end
    end
end
