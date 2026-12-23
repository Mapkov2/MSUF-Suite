local _, P = ...
local NS, S, M = P.NS, P.Suite, P.BagsModule
local Reagent = { buttons = {}, controls = {}, pooled = setmetatable({}, { __mode = "k" }) }
P.ReagentInventory = Reagent
local BAG = Enum.BagIndex.ReagentBag
local closeDelegate, mergedOnHide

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

function Reagent.Release(windowHidden)
    mergedOnHide = nil
    if not Reagent.active then return end
    if NS.IsCombatLocked() then
        S.Queue("bags")
        return
    end
    for button in pairs(Reagent.buttons) do
        Reagent.context:RestoreProperty(button, "SetParent")
        Reagent.buttons[button] = nil
    end
    for control in pairs(Reagent.controls) do
        Reagent.context:HideControl(control, false)
        Reagent.controls[control] = nil
    end
    Reagent.context:HideControl(ContainerFrame6, false)
    Reagent.active = false
    for _, button in ContainerFrame6:EnumerateValidItems() do button:Show() end
    ContainerFrame6:UpdateItemLayout()
    if M.active and M.frame:IsShown() then M:ApplyWindowLayout() end
    Changed()
    mergedOnHide = windowHidden and not M.frame:IsShown()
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

local function CanAttach(frame, view, inCombat)
    local host, layout = view.frame, P.BagLayout
    if inCombat and (not layout.Frame(frame) or not layout.Frame(host)
        or not frame:IsVisible() or not host:IsVisible()) then return false end
    local splitOwner = StackSplitFrame:IsShown() and StackSplitFrame.owner
    if splitOwner and view.visibleButtons[splitOwner] then
        view.splitPending = true
        return false
    end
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

-- Keep the native reagent container shown and listening to its events. Only
-- its shell is muted; its own buttons retain Blizzard's bag/slot identity,
-- item actions, cooldowns, search, tooltips and new-item handling.
function Reagent.Prepare()
    local view, frame = P.InventoryView, ContainerFrame6
    if not Reagent.Enabled(M.config) or not view.frame:IsVisible() then
        Reagent.Release()
        return
    end
    local inCombat = NS.InCombat()
    -- Blizzard's Open All Bags can show the reagent frame during combat. Check
    -- the whole pool before muting it, and let an open native stack split finish.
    if not Reagent.active and not CanAttach(frame, view, inCombat) then return end
    local size = P.SlotCache.Sync(BAG)
    if not S.Finite(size) or size == 0 then
        Reagent.Release()
        return
    end
    if not frame:IsShown() then
        if inCombat then return end
        OpenBag(BAG)
    end
    if not frame:IsShown() then return end
    if NS.IsCombatLocked() and not P.BagLayout.Frame(frame) then return end
    if not Reagent.active then
        P.InventoryIndex.Invalidate(view.index)
        Reagent.active = true
        if not inCombat then M:ApplyWindowLayout() end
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
    if not Reagent.active then return end
    for _, button in ContainerFrame6:EnumerateValidItems() do
        local slot = button:GetID()
        if S.Finite(slot) and slot > 0 and slot < P.SlotCache.KEY then
            local key = BAG * P.SlotCache.KEY + slot
            if not buttons[key] then order[#order + 1] = key end
            buttons[key] = button
        end
    end
end
