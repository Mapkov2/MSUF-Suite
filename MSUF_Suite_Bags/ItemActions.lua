local _, P = ...
local S, NS, M = P.Suite, P.NS, P.BagsModule
local Actions = {}
P.ItemActions = Actions

-- Item actions are specific to the visible live inventory. The ordinary
-- item buttons never change scripts, attributes, parents or slot assignments.
local DISENCHANT, UNLOCK = 13262, 1804
local mode, spell, lock, cover, toggle
local shields, used = {}, 0

local function Protected(id)
    local list = S.InventoryProtection
    return list and list.active and list.items[id] ~= nil
end

local function Change(id, enabled)
    if not M.active or NS.InCombat() or not M.config.bagTools then return end
    local config = S.Config("inventoryProtection")
    local items = NS.InventoryLists.Quantities(config.items) or {}
    items[id] = enabled and 1 or nil
    local data = NS.InventoryLists.EncodeQuantities(items)
    if not data then return S.Print(S.Text("This list is full.")) end
    if S.SetMany("inventoryProtection", { items = data, enabled = true }) then
        P.InventoryView.Request()
    end
end

local function Edit(button)
    if NS.InCombat() or not button.id then return end
    local id = button.id
    if Protected(id) then
        local profile = S.ModuleState("bags")
        S.Confirm("suite-unlock-item", { text = S.Text("Unlock %s for all copies?"), text_arg1 = button.link,
            callback = function()
                if profile == S.ModuleState("bags") then Change(id, false) end
            end })
    elseif mode == "protect" then
        Change(id, true)
    end
end

local function Tooltip(button)
    if not button or not button.link then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(button.link)
    if Protected(button.id) then
        GameTooltip:AddLine(S.Text("Locked. Click to unlock."), 1, .77, .23)
    elseif mode == "protect" then
        GameTooltip:AddLine(S.Text("Click to lock all copies."), .4, .9, 1)
    elseif button.spell then
        GameTooltip:AddLine(C_Spell.GetSpellName(button.spell), .4, .9, 1)
    end
    GameTooltip:Show()
end

local function CoverHidden()
    if cover.owner then NS.Safety.HideOwnedTooltip(cover.owner) end
end

local function Release()
    if not cover or NS.IsCombatLocked() then return end
    CoverHidden()
    cover:Hide()
    cover:SetAttribute("type1", nil)
    cover.owner = nil
end

local function Known(id)
    local known = C_SpellBook.IsSpellKnown(id)
    return S.Public(known) and known == true
end

local function HasText(bag, slot, label)
    local data = C_TooltipInfo.GetBagItem(bag, slot)
    if not S.Public(data) or not data or not S.Public(data.lines) or not data.lines then return end
    for _, line in ipairs(data.lines) do
        if not S.Public(line) or not S.Public(line.leftText) then return end
        if line.leftText == label then return true end
    end
    return false
end

local function Recipe(item)
    if item.locked or Protected(item.itemID) then return end
    if item.classID == Enum.ItemClass.Armor or item.classID == Enum.ItemClass.Weapon then
        if not spell or not item.quality or item.quality < 2 or item.quality > 4 then return end
        if item.classID == Enum.ItemClass.Armor and item.subclassID == Enum.ItemArmorSubclass.Cosmetic then return end
        local set = C_Container.GetContainerItemEquipmentSetInfo(item.bag, item.slot)
        if not S.Public(set) or set ~= false then return end
        if HasText(item.bag, item.slot, ITEM_DISENCHANT_NOT_DISENCHANTABLE) == false then return DISENCHANT end
    elseif lock and HasText(item.bag, item.slot, LOCKED) then
        return UNLOCK
    end
end

-- Arm only on a real click after verifying the same item, location, current
-- set membership and locks again. A bag update can precede the next repaint.
local function Identity(bag, slot)
    if S.QoLItemGUID then return S.QoLItemGUID(bag, slot) end
    local guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
    return S.PublicText(guid)
end

local function Arm(self)
    if NS.InCombat() then return end
    self:SetAttribute("type1", nil)
    local b = self.owner
    if not b or mode ~= "cast" or not b:IsVisible() or not b:IsMouseOver() or not b.spell then return end
    local info = C_Container.GetContainerItemInfo(b.bag, b.slot)
    if not S.Public(info) or not info or S.PublicText(info.hyperlink) ~= b.link or not S.Public(info.isLocked) or info.isLocked then return end
    if b.item.itemID ~= b.id or b.item.bag ~= b.bag or b.item.slot ~= b.slot or Recipe(b.item) ~= b.spell then return end
    if not Known(b.spell) or P.InventoryView.TransactionOpen() or CursorHasItem() then return end
    if not b.guid or Identity(b.bag, b.slot) ~= b.guid then return end
    self:SetAttribute("spell", b.spell)
    self:SetAttribute("target-bag", b.bag)
    self:SetAttribute("target-slot", b.slot)
    self:SetAttribute("type1", "spell")
end

local function Enter(button)
    Tooltip(button)
    if not button.spell or NS.InCombat() or mode ~= "cast" then return end
    if not cover then
        cover = S.CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
        cover:RegisterForClicks("LeftButtonUp")
        cover:SetAttribute("useOnKeyDown", false)
        cover:SetScript("PreClick", Arm)
        cover:SetScript("PostClick", Release)
        cover:SetScript("OnEnter", function(self) Tooltip(self.owner) end)
        cover:SetScript("OnLeave", Release)
        cover:SetScript("OnHide", CoverHidden)
        cover:Hide()
        RegisterStateDriver(cover, "visibility", "[combat] hide")
    end
    local ratio = button:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local x, y = button:GetCenter()
    if not S.Finite(x) or not S.Finite(y) then return end
    cover.owner = button
    cover:ClearAllPoints()
    cover:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * ratio, y * ratio)
    cover:SetSize(button:GetWidth() * ratio, button:GetHeight() * ratio)
    cover:SetFrameStrata(button:GetFrameStrata())
    cover:SetFrameLevel(button:GetFrameLevel() + 2)
    cover:Show()
end

local function Create(parent)
    local button = P.ChildFrame("Button", parent)
    button.icon = S.CreateTexture(button, nil, "OVERLAY")
    button.icon:SetSize(16, 16)
    button.icon:SetPoint("TOPLEFT")
    button.tint = S.CreateTexture(button, nil, "ARTWORK")
    button.tint:SetAllPoints()
    button:SetScript("OnEnter", Enter)
    button:SetScript("OnLeave", NS.Safety.HideOwnedTooltip)
    button:SetScript("OnHide", NS.Safety.HideOwnedTooltip)
    button:SetScript("OnClick", Edit)
    return button
end

function Actions.Paint(item)
    if not item.itemID or not item.link or not item.button then return end
    local protected = Protected(item.itemID)
    if not protected and not mode then return end
    used = used + 1
    local button = shields[used] or Create(P.InventoryView.chrome)
    shields[used] = button
    button.id, button.link, button.item = item.itemID, item.link, item
    button.bag, button.slot = item.bag, item.slot
    button.spell = mode == "cast" and not protected and Recipe(item) or nil
    button.guid = button.spell and Identity(item.bag, item.slot) or nil
    if not button.guid then button.spell = nil end
    button:ClearAllPoints()
    button:SetAllPoints(item.button)
    button:SetFrameLevel(item.button:GetFrameLevel() + 6)
    if protected then
        button.icon:SetTexture("Interface\\Buttons\\LockButton-Locked-Up")
        button.tint:SetColorTexture(1, .7, .14, .12)
    elseif button.spell then
        button.icon:SetTexture(C_Spell.GetSpellTexture(button.spell))
        button.tint:SetColorTexture(.15, .95, .65, .25)
    else
        button.tint:SetColorTexture(0, 0, 0, mode == "cast" and .62 or .06)
    end
    button.icon:SetShown(protected or button.spell ~= nil)
    button:Show()
end

local function SetMode(value)
    if mode == value then return end
    mode = value
    P.InventoryView.controlPanel = nil
end

function Actions.Clear(reset)
    M.itemToolsActive = nil
    if reset and mode then SetMode(nil) end
    Release()
    for i = 1, used do
        local button = shields[i]
        button:Hide()
        button.item, button.link, button.id, button.spell = nil, nil, nil, nil
    end
    used = 0
end

function Actions.Begin(view)
    local active = M.config.bagTools and not NS.InCombat() and not P.BagOffline.Active()
    Actions.Clear(not active)
    M.itemToolsActive = active
    if mode == "cast" then
        if view.TransactionOpen() then
            SetMode(nil)
        else
            spell, lock = Known(DISENCHANT), Known(UNLOCK)
        end
    end
    if active and (mode or S.InventoryProtection and S.InventoryProtection.active and next(S.InventoryProtection.items)) then
        return Actions.Paint
    end
end

local function Select(nextMode)
    if NS.InCombat() then return end
    SetMode(nextMode)
    P.InventoryView.Request()
end

function Actions.Menu(menu)
    if mode then menu:CreateButton(S.Text("Done"), function() Select(nil) end) end
    menu:CreateButton(S.Text("Lock or unlock items"), function() Select("protect") end)
    if not NS.Client.isForever and (Known(DISENCHANT) or Known(UNLOCK)) then
        local entry = menu:CreateButton(S.Text("Disenchant or pick locks"), function() Select("cast") end)
        entry:SetEnabled(not P.InventoryView.TransactionOpen())
    end
end

local function Open(button)
    if mode then return Select(nil) end
    P.BagFilterMenu.Show(button, function(_, menu) Actions.Menu(menu) end)
end

function Actions.Tool(view)
    if not view or not M.config.bagTools or P.BagOffline.Active() then
        if toggle then toggle:Hide() end
        return
    end
    if not toggle then
        toggle = P.GridView.Button(view.chrome, "", 22, Open)
        P.BagAppearance.Tool(toggle, "Quick actions", "Interface\\Icons\\INV_Misc_Key_03", nil, true)
    end
    toggle.bagTool = mode and "Done" or "Quick actions"
    toggle.bagIcon:SetTexture(mode and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Icons\\INV_Misc_Key_03")
    toggle:Show()
    view.bagToolButton = toggle
    return toggle
end
