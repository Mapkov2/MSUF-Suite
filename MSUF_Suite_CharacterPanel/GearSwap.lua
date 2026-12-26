local _, NS = ...
local Host, Suite, Text = NS.Host, NS.Suite, NS.Text
local Number, String, Public = NS.Number, NS.String, NS.Public
local Swap = {}
NS.GearSwap = Swap

local scratch = {}
local candidates = {}
local swapGroup = { title = Text("Equip from bags"), rows = {} }

local function LocationData(packed)
    if not Public(packed) or type(packed) ~= "number" then return end
    if EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION and packed >= EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION then return end
    if type(EquipmentManager_GetLocationData) == "function" then
        local data = EquipmentManager_GetLocationData(packed)
        if Public(data) and type(data) == "table" and Public(data.isBags) and data.isBags == true then
            local bag, bagSlot = Number(data.bag), Number(data.slot)
            if bag and bagSlot then return bag, bagSlot end
        end
        return
    end
    if type(EquipmentManager_UnpackLocation) == "function" then
        local _, _, bags, _, bagSlot, bag = EquipmentManager_UnpackLocation(packed)
        if Public(bags) and bags == true then
            bag, bagSlot = Number(bag), Number(bagSlot)
            if bag and bagSlot then return bag, bagSlot end
        end
    end
end

local function ReadBagItem(bag, bagSlot)
    local link = C_Container and C_Container.GetContainerItemLink and String(C_Container.GetContainerItemLink(bag, bagSlot))
    if not link then return end
    local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, bagSlot)
    local icon = Public(info) and type(info) == "table" and Number(info.iconFileID) or nil
    local name, _, quality, itemLevel, _, _, _, _, _, infoIcon = C_Item.GetItemInfo(link)
    local detailed = C_Item.GetDetailedItemLevelInfo and Number(C_Item.GetDetailedItemLevelInfo(link))
    name = String(name) or link:match("%[(.-)%]")
    if not name then return end
    return name, detailed or Number(itemLevel), Number(quality), icon or Number(infoIcon), link
end

local function CompareCandidates(a, b)
    local al, bl = a.level or 0, b.level or 0
    if al ~= bl then return al > bl end
    if a.name ~= b.name then return a.name < b.name end
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.bagSlot < b.bagSlot
end

function Swap.Candidates(slot)
    wipe(candidates)
    if Host.InCombat() or not Number(slot) or type(GetInventoryItemsForSlot) ~= "function" then return candidates end
    wipe(scratch)
    GetInventoryItemsForSlot(slot, scratch)
    local seen = {}
    for packed in pairs(scratch) do
        local bag, bagSlot = LocationData(packed)
        if bag and bagSlot then
            local key = bag * 256 + bagSlot
            if not seen[key] then
                seen[key] = true
                local name, level, quality, icon, link = ReadBagItem(bag, bagSlot)
                if name then
                    candidates[#candidates + 1] = {
                        slot = slot, packed = packed, bag = bag, bagSlot = bagSlot,
                        name = name, level = level, quality = quality, icon = icon, link = link,
                    }
                end
            end
        end
    end
    table.sort(candidates, CompareCandidates)
    return candidates
end

local function Busy()
    if Host.InCombat() then return true end
    local casting = UnitCastingInfo and UnitCastingInfo("player")
    if not Public(casting) or casting ~= nil then return true end
    return false
end

local function RunEquipAction(packed, slot)
    local action = EquipmentManager_EquipItemByLocation(packed, slot)
    if action then EquipmentManager_RunAction(action) end
end

local function RunPickupSwap(bag, bagSlot, slot)
    C_Container.PickupContainerItem(bag, bagSlot)
    PickupInventoryItem(slot)
end

function Swap.EquipItem(entry)
    if not entry or Busy() then return false end
    -- The place is all Blizzard's swap takes: another item may lie there by now.
    if String(C_Container.GetContainerItemLink(entry.bag, entry.bagSlot)) ~= entry.link then return false end
    if type(EquipmentManager_EquipItemByLocation) == "function" and type(EquipmentManager_RunAction) == "function"
        and entry.packed then
        Suite.Dispatch(RunEquipAction, entry.packed, entry.slot)
        return true
    end
    if C_Container and type(C_Container.PickupContainerItem) == "function" and type(PickupInventoryItem) == "function" then
        Suite.Dispatch(RunPickupSwap, entry.bag, entry.bagSlot, entry.slot)
        return true
    end
    return false
end

local function RunUnequipAction(slot)
    local action = EquipmentManager_UnequipItemInSlot(slot)
    if action then EquipmentManager_RunAction(action) end
end

local function RunBackpackUnequip(slot)
    PickupInventoryItem(slot)
    if type(PutItemInBackpack) == "function" then PutItemInBackpack() end
end

function Swap.Unequip(slot)
    if not Number(slot) or Busy() then return false end
    if type(EquipmentManager_UnequipItemInSlot) == "function" and type(EquipmentManager_RunAction) == "function" then
        Suite.Dispatch(RunUnequipAction, slot)
        return true
    end
    if type(PickupInventoryItem) == "function" then
        Suite.Dispatch(RunBackpackUnequip, slot)
        return true
    end
    return false
end

function Swap.EquipCursor(slot)
    if not Number(slot) or Host.InCombat() or type(CursorHasItem) ~= "function"
        or type(PickupInventoryItem) ~= "function" then return false end
    local held = CursorHasItem()
    if not Public(held) or held ~= true then return false end
    Suite.Dispatch(PickupInventoryItem, slot)
    return true
end

function Swap.PickupSlot(slot)
    if not Number(slot) or Host.InCombat() or type(GetCursorInfo) ~= "function"
        or type(PickupInventoryItem) ~= "function" then return false end
    local held = GetCursorInfo()
    if not Public(held) or held ~= nil then return false end
    Suite.Dispatch(PickupInventoryItem, slot)
    return true
end

function Swap.HandleAction(action)
    if type(action) ~= "table" then return false end
    if action.swapKind == "equip" then return Swap.EquipItem(action) end
    if action.swapKind == "unequip" then return Swap.Unequip(action.slot) end
    return false
end

local function BagItemTooltip(tip, entry)
    if not entry or Host.InCombat() then return end
    if type(tip.SetBagItem) == "function" then tip:SetBagItem(entry.bag, entry.bagSlot) end
end

function Swap.AppendDetailGroup(groups, slot, hasEquipped)
    if Host.InCombat() then return end
    local list = Swap.Candidates(slot)
    local rows = swapGroup.rows
    wipe(rows)
    for i = 1, #list do
        local entry = list[i]
        entry.swapKind = "equip"
        rows[#rows + 1] = {
            label = entry.name,
            value = entry.level and string.format("%.0f", entry.level) or "—",
            action = entry,
            tooltip = BagItemTooltip,
            tooltipArgument = entry,
        }
    end
    if hasEquipped then
        rows[#rows + 1] = {
            label = Text("Unequip to bags"),
            value = "",
            action = { swapKind = "unequip", slot = slot },
        }
    end
    if #rows > 0 then groups[#groups + 1] = swapGroup end
end

local function MenuLabel(entry)
    local label = entry.name
    local color = entry.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
    if color and color.hex then label = color.hex .. label .. "|r" end
    if entry.level then label = label .. " (" .. math.floor(entry.level) .. ")" end
    if entry.icon then label = ("|T%d:16|t %s"):format(entry.icon, label) end
    return label
end

-- Blizzard's menu stays open for an entry that returns a value.
local function MenuEquip(entry) Swap.EquipItem(entry) end
local function MenuUnequip(slot) Swap.Unequip(slot) end

function Swap.OpenMenu(owner, slot, hasEquipped)
    if Host.InCombat() or not owner then return false end
    local list = Swap.Candidates(slot)
    if #list == 0 and not hasEquipped then return false end
    Suite.ContextMenu(owner, function(_, root)
        root:CreateTitle(Text("Equip from bags"))
        for i = 1, #list do
            local entry = list[i]
            root:CreateButton(MenuLabel(entry), MenuEquip, entry)
        end
        if hasEquipped then
            root:CreateButton(Text("Unequip to bags"), MenuUnequip, slot)
        end
    end)
    return true
end

function Swap.HandleClick(player, slot, button, mouse, row, combat)
    if player and mouse == "RightButton" then
        if not combat then Swap.OpenMenu(button, slot, row and row.link ~= nil) end
        return true
    end
    if player and not combat and Swap.EquipCursor(slot) then return true end
    if not combat and row and row.link and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then
        HandleModifiedItemClick(row.link)
        return true
    end
    return false
end

function Swap.AppendForPlayer(details, model, slot, player, combat)
    if not player or not slot or #details == 0 or combat then return end
    local row = model.bySlot[slot]
    Swap.AppendDetailGroup(details, slot, row and row.link ~= nil)
end
