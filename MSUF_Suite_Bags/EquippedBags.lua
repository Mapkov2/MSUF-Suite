local _, P = ...
local NS, S = P.NS, P.Suite
local Equipped = { buttons = {} }
P.EquippedBags = Equipped
local BAG_SLOTS = Constants.InventoryConstants.NumBagSlots
local TOTAL = BAG_SLOTS + Constants.InventoryConstants.NumReagentBagSlots
local EMPTY = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
local REAGENT_BAG = Enum.BagIndex.ReagentBag
local keyringClick, reagentClick
local bindingOwner, firstKey, secondKey, bindingsDirty

local function HasReagentBag()
    local slots = C_Container.GetContainerNumSlots(REAGENT_BAG)
    return S.Finite(slots) and slots > 0
end

local function FinishBackpackBindings()
    local module = P.BagsModule
    if module.active and not NS.InCombat() then Equipped.RefreshBackpackBindings(module) end
end

function Equipped.ClearBackpackBindings()
    bindingsDirty = nil
    if NS.CombatGate then NS.CombatGate.Cancel("bags:backpack-bindings") end
    if not bindingOwner or not (firstKey or secondKey) then return end
    firstKey, secondKey = nil, nil
    ClearOverrideBindings(bindingOwner)
end

-- Forever's Backpack binding leaves the reagent window closed. Use Blizzard's
-- open-all binding in every keyboard layout, including the Blizzard grid.
function Equipped.RefreshBackpackBindings(module)
    if not module.active then return end
    local first, second
    if not S.GamepadUI() and HasReagentBag() then
        first, second = GetBindingKey("TOGGLEBACKPACK")
        if not S.Public(first) then first = nil end
        if not S.Public(second) then second = nil end
    end
    if first == firstKey and second == secondKey then
        bindingsDirty = nil
        return
    end
    if NS.InCombat() then
        bindingsDirty = true
        return
    end
    bindingsDirty = nil
    local hadBindings = firstKey or secondKey
    -- Publish the new keys before client calls that may notify binding listeners.
    firstKey, secondKey = first, second
    if hadBindings then ClearOverrideBindings(bindingOwner) end
    if not (first or second) then return end
    bindingOwner = bindingOwner or S.CreateFrame("Frame")
    if first then SetOverrideBinding(bindingOwner, false, first, "OPENALLBAGS") end
    if second then SetOverrideBinding(bindingOwner, false, second, "OPENALLBAGS") end
end

function Equipped.ResumeBackpackBindings(module, force)
    if not (NS.Client.isForever and module and module.active) then return end
    if not force and not bindingsDirty then return end
    if NS.InCombat() then
        bindingsDirty = true
        if not NS.IsCombatLocked() and NS.CombatGate then
            NS.CombatGate.RunOrDefer("bags:backpack-bindings", FinishBackpackBindings)
        end
        return
    end
    if NS.CombatGate then NS.CombatGate.Cancel("bags:backpack-bindings") end
    Equipped.RefreshBackpackBindings(module)
end

function Equipped.BackpackBagsChanged(module, _, bag)
    if S.Finite(bag) and bag == REAGENT_BAG then Equipped.RefreshBackpackBindings(module) end
end

function Equipped.BackpackStyleChanged(module, _, name)
    if S.Public(name) and name == "InputDeviceInterfaceStyle" then Equipped.RefreshBackpackBindings(module) end
end

-- Leave the native bags' protection and item actions with Blizzard: opened
-- from addon code, their slots refuse potions, food and toys. A separate
-- secure button covers the icon only while hovered and clicks Blizzard's own.
local function Detach(cover)
    if not cover or not cover.owner then return end
    if NS.Safety.IsTooltipOwned(cover) or NS.Safety.IsTooltipOwned(cover.owner) then GameTooltip_Hide() end
    if NS.IsCombatLocked() then
        if not cover:IsEventRegistered("PLAYER_REGEN_ENABLED") then
            cover:UnregisterEvent("PLAYER_REGEN_DISABLED")
            cover:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
        return
    end
    cover.owner = nil
    cover:UnregisterEvent("PLAYER_REGEN_DISABLED")
    cover:UnregisterEvent("PLAYER_REGEN_ENABLED")
    cover:Hide()
    cover:ClearAllPoints()
end

-- action: the attribute that holds the click ("type1" leaves modified clicks out).
local function CreateCover(action)
    local cover = S.CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    cover:RegisterForClicks("LeftButtonUp")
    cover:SetAttribute("useOnKeyDown", false)
    cover:SetAttribute(action, "click")
    cover:SetScript("OnLeave", Detach)
    cover:SetScript("OnEvent", Detach)
    cover:Hide()
    RegisterStateDriver(cover, "visibility", "[combat] hide")
    return cover
end

local function Attach(cover, button, target)
    if not cover.owner then cover:RegisterEvent("PLAYER_REGEN_DISABLED") end
    cover.owner = button
    cover:SetAttribute("clickbutton", target)
    cover:SetFrameStrata(button:GetFrameStrata())
    cover:SetFrameLevel(button:GetFrameLevel() + 5)
    cover:SetAllPoints(button)
    cover:Show()
end

local function Covered(cover, button)
    return cover ~= nil and cover.owner == button and cover:IsMouseOver()
end

local function KeyringTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(KEYRING)
    GameTooltip:Show()
end

local function KeyringLeave(button)
    if not Covered(keyringClick, button) then Detach(keyringClick) end
end

local function NativeKeyring()
    -- The Gamepad UI provides the keyring in the combined bag itself.
    if S.GamepadUI() then return end
    local button = _G.KeyRingButton
    if not button or NS.Safety.IsForbidden(button) or not C_ActionBar.ShouldShowKeyring() then return end
    if not GetCVarBool("showKeyring") then return end
    local enabled = button:IsEnabled()
    if S.Public(enabled) and enabled == true then return button end
end

local function KeyringEnter(button)
    if not P.BagsModule.active or S.editMode or NS.InCombat() then return end
    local target = NativeKeyring()
    if not target then return end
    if not keyringClick then
        keyringClick = CreateCover("type")
        keyringClick:SetScript("OnEnter", KeyringTooltip)
    end
    Attach(keyringClick, button, target)
    KeyringTooltip(keyringClick)
end

local function KeyringHidden() Detach(keyringClick) end

local function CreateKeyring(parent)
    local button = P.GridView.Button(parent, "", 34, nil, 34)
    P.BagAppearance.Tool(button, KEYRING, nil, "UI-HUD-ActionBar-Keyring-Small", true)
    button.bagTool = nil
    button:HookScript("OnEnter", KeyringEnter)
    button:HookScript("OnLeave", KeyringLeave)
    button:HookScript("OnHide", KeyringHidden)
    button:Hide()
    return button
end

local function CanChange()
    return P.BagsModule.active and not NS.InCombat()
end

local function Drag(button)
    if CanChange() then PickupBagFromSlot(button.inventoryID) end
end

local function Receive(button)
    if CanChange() then PutItemInBag(button.inventoryID) end
end

local function Click(button)
    if not CanChange() then return end
    local kind = GetCursorInfo()
    if not S.Public(kind) then return end
    if kind == "item" then
        PutItemInBag(button.inventoryID)
    elseif kind == nil and IsModifiedClick("PICKUPITEM") then
        PickupBagFromSlot(button.inventoryID)
    end
end

local function EndHover(button)
    P.BagHover.Leave(button)
    if NS.Safety.IsTooltipOwned(button) then GameTooltip_Hide() end
    if button.bagID == REAGENT_BAG then Detach(reagentClick) end
end

local function Leave(button)
    if not Covered(reagentClick, button) then EndHover(button) end
end

local function CoverLeave(cover)
    P.BagHover.Leave(cover.owner)
    Detach(cover)
end

-- The secure click equips a held bag or toggles the reagent window.
local function CoverReagentBag(button)
    if not CanChange() or S.GamepadUI() or not HasReagentBag() then
        Detach(reagentClick)
        return
    end
    if not reagentClick then
        reagentClick = CreateCover("type1")
        reagentClick:RegisterForDrag("LeftButton")
        reagentClick:SetScript("OnLeave", CoverLeave)
        reagentClick:SetScript("OnEvent", CoverLeave)
        reagentClick:SetScript("OnDragStart", function(cover) Drag(cover.owner) end)
        reagentClick:SetScript("OnReceiveDrag", function(cover) Receive(cover.owner) end)
        reagentClick:SetScript("PostClick", function(cover)
            if IsModifiedClick() then Click(cover.owner) end
        end)
    end
    Attach(reagentClick, button, CharacterReagentBag0Slot)
end

local function Enter(button)
    if button.bagID == REAGENT_BAG then CoverReagentBag(button) end
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    if not GameTooltip:SetInventoryItem("player", button.inventoryID) then
        GameTooltip:SetText(S.Text(button.bagID > BAG_SLOTS and "Reagent bag" or "Empty bag slot"))
    end
    P.BagHover.Tooltip(button)
    GameTooltip:AddLine(S.Text("Drop a bag here to equip it. Drag an equipped bag to replace it."), .72, .78, .85, true)
    GameTooltip:Show()
    P.BagHover.Enter(button)
end

local function CreateButton(parent, bag)
    -- BaseBagSlotButtonTemplate registers with Blizzard's manager at OnLoad.
    -- ItemButton is an intrinsic type and needs no inherited template node.
    local button = P.ChildFrame("ItemButton", parent)
    button:SetSize(34, 34)
    button.icon:SetAllPoints(button)
    button.bagID = bag
    button.inventoryID = C_Container.ContainerIDToInventoryID(bag)
    button:SetPoint("LEFT", 12 + (bag - 1) * 42, 0)
    button:RegisterForDrag("LeftButton")
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", Click)
    button:SetScript("OnDragStart", Drag)
    button:SetScript("OnReceiveDrag", Receive)
    button:SetScript("OnEnter", Enter)
    button:SetScript("OnLeave", Leave)
    button:SetScript("OnHide", EndHover)
    return button
end

function Equipped.Create(parent)
    if Equipped.frame then return Equipped.frame end
    local frame = P.ChildFrame("Frame", parent)
    frame:SetPoint("TOPLEFT", 12, -118)
    frame:SetPoint("TOPRIGHT", -12, -118)
    frame:SetHeight(46)
    frame:Hide()
    for bag = 1, TOTAL do Equipped.buttons[bag] = CreateButton(frame, bag) end
    local hint = P.GridView.Font(frame, 11)
    hint:SetPoint("LEFT", Equipped.buttons[TOTAL], "RIGHT", 14, 0)
    hint:SetPoint("RIGHT", -8, 0)
    hint:SetText(S.Text("Drop a bag here to equip it. Drag an equipped bag to replace it."))
    Equipped.hint = hint
    if NS.Client.isForever and C_ActionBar.ShouldShowKeyring then
        Equipped.keyring = CreateKeyring(frame)
    end
    Equipped.frame = frame
    return frame
end

-- Runs only while the drawer is visible, on a bag change or its first open.
function Equipped.Refresh()
    if not Equipped.frame or not Equipped.frame:IsShown() then return end
    if Equipped.keyring then
        local shown = NativeKeyring() ~= nil
        if Equipped.keyring:IsShown() ~= shown then
            Equipped.keyring:SetShown(shown)
            Equipped.hint:SetPoint("LEFT", shown and Equipped.keyring or Equipped.buttons[TOTAL], "RIGHT", 14, 0)
        end
    end
    for i = 1, #Equipped.buttons do
        local button = Equipped.buttons[i]
        local texture = GetInventoryItemTexture("player", button.inventoryID)
        if not S.Public(texture) then texture = nil end
        SetItemButtonTexture(button, texture or EMPTY)
        local free, total = C_Container.GetContainerNumFreeSlots(i), C_Container.GetContainerNumSlots(i)
        if S.Finite(free) and S.Finite(total) then
            button.Count:SetText(total > 0 and tostring(free) or "")
            button.Count:SetShown(total > 0)
        end
        if P.BagHover.IsOwner(button) and NS.Safety.IsTooltipOwned(button) and GameTooltip:IsShown() then Enter(button) end
    end
end

function Equipped.Toggle()
    if NS.InCombat() or not Equipped.frame then return end
    if Equipped.frame:IsShown() then
        Equipped.Close()
    else
        Equipped.frame:Show()
        Equipped.Refresh()
    end
    P.BagsModule:RefreshWindowLayout()
    P.InventoryView.Request()
end

function Equipped.Layout(panel)
    for i = 1, #Equipped.buttons do
        local button = Equipped.buttons[i]
        button:ClearAllPoints()
        button:SetPoint("LEFT", (panel and 4 or 12) + (i - 1) * (panel and 36 or 42), 0)
        button:SetSize(panel and 32 or 34, panel and 32 or 34)
    end
    if Equipped.keyring then
        Equipped.keyring:ClearAllPoints()
        Equipped.keyring:SetPoint("LEFT", Equipped.buttons[TOTAL], "RIGHT", panel and 4 or 8, 0)
        Equipped.keyring:SetSize(panel and 32 or 34, panel and 32 or 34)
    end
    Equipped.hint:SetShown(not panel)
end

function Equipped.Close()
    P.BagHover.Clear()
    Detach(keyringClick)
    Detach(reagentClick)
    if Equipped.frame then Equipped.frame:Hide() end
end
