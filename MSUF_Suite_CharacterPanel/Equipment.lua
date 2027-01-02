local _, NS = ...
local Text, Number, String = NS.Text, NS.Number, NS.String
local Gear = {}
NS.Gear = Gear

Gear.Events = {
    "PLAYER_EQUIPMENT_CHANGED", "PLAYER_AVG_ITEM_LEVEL_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_SPECIALIZATION_CHANGED",
    "UPDATE_INVENTORY_DURABILITY", "UNIT_INVENTORY_CHANGED", "SOCKET_INFO_SUCCESS",
    "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED",
}

-- The order is the Character Panel's visual order. C_PaperDollInfo
-- supplies the native slot identifier and empty-slot icon on this client.
local LEFT = { "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "ShirtSlot", "TabardSlot", "WristSlot" }
local RIGHT = { "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot" }
local WEAPONS = { "MainHandSlot", "SecondaryHandSlot" }
local FOREVER_WEAPONS = { "MainHandSlot", "SecondaryHandSlot", "RangedSlot" }
-- Both can carry an item level, but the client's own averages leave them out. Neither takes an enchantment or a gem.
local COSMETIC = { ShirtSlot = true, TabardSlot = true }

local function AddSlots(model, output, names)
    for i = 1, #names do
        local token = names[i]
        local id, texture = C_PaperDollInfo.GetInventorySlotInfo(token)
        id = Number(id)
        if id then
            local label = _G[token:upper()]
            local row = {
                slot = id, token = token, label = String(label) or Text("Slot"),
                emptyIcon = NS.Public(texture) and texture or nil, audit = {}, cosmetic = COSMETIC[token],
            }
            output[#output + 1], model.rows[#model.rows + 1], model.bySlot[id] = row, row, row
        end
    end
end

function Gear.New()
    local model = { left = {}, right = {}, weapons = {}, rows = {}, bySlot = {}, pending = {} }
    AddSlots(model, model.left, LEFT)
    AddSlots(model, model.right, RIGHT)
    AddSlots(model, model.weapons, NS.Host.Client.isForever and FOREVER_WEAPONS or WEAPONS)
    return model
end

local function ReadRow(reader, model, row, unit, identity, level)
    local slot = row.slot
    local rawLink = GetInventoryItemLink(unit, slot)
    local link = String(rawLink)
    local icon = GetInventoryItemTexture(unit, slot)
    local publicIcon = NS.Public(icon)
    if not publicIcon then icon = nil end
    -- Closed panels have no inventory listeners. Validate each public link
    -- and texture, including newly occupied slots whose link has yet to load.
    local audit = row.audit
    if audit.settled and unit == "player" and identity and audit.identity == identity
        and row.checkedLevel == level and not row.missingLink and publicIcon and (link or NS.Public(rawLink))
        and row.link == link and row.nativeIcon == icon then return false end
    audit = reader.Read(link, unit, slot, audit, identity, row.cosmetic and "cosmetic" or "panel")
    row.checkedLevel, row.nativeIcon = level, icon
    if not NS.Host.Client.isForever and not row.cosmetic then reader.Check(audit, level) end
    if not link and (icon or unit ~= "player") then reader.RequestMissingLink(unit, slot, row, model.pending)
    else row.pendingItemID = nil end
    if row.failedLinkID and (row.link ~= link or audit.itemLevel or not link and row.failedLinkID ~= row.pendingItemID) then
        row.failedLinkID = nil
    end
    row.link, row.icon, row.quality = link, icon or audit.texture or row.emptyIcon, audit.quality
    row.missingLink = not link and (icon ~= nil or row.pendingItemID ~= nil or not publicIcon or not NS.Public(rawLink))
    row.name = audit.name or Text((link or row.missingLink) and "Loading item…" or "Empty slot")
    row.level = audit.itemLevel
    return true
end

local function Summarize(reader, model)
    wipe(model.pending)
    local enchants, sockets, unknown, total, count, missingLinks = 0, 0, 0, 0, 0, false
    for i = 1, #model.rows do
        local row = model.rows[i]
        local missing, _, empty, unverified = reader.Summarize(row.audit, model.pending, row.pendingItemID)
        enchants, sockets, unknown = enchants + missing, sockets + empty, unknown + unverified
        local level = row.level
        if level and level > 0 and not row.cosmetic then total, count = total + level, count + 1 end
        if row.missingLink then missingLinks = true end
    end
    model.missingEnchants, model.emptySockets, model.unverified = enchants, sockets, unknown
    model.visibleAverage = count > 0 and total / count or nil
    model.missingLinks = missingLinks
end

-- A failed level can leave no pending IDs even when every link is present.
local function ReleaseRequests(reader, model)
    if model.missingLinks or model.clearFailedLevels or next(model.pending) then
        reader.ClearPending(model.rows, model.pending)
        model.clearFailedLevels = nil
    end
end

function Gear.Read(reader, model, unit, identity, level, slot)
    local affected = model.bySlot[slot]
    if model.identity ~= identity then
        ReleaseRequests(reader, model)
        model.identity, affected = identity, nil
    end
    local changed = model.missingLinks
    if affected then
        changed = ReadRow(reader, model, affected, unit, identity, level) or changed
    else
        for i = 1, #model.rows do
            if ReadRow(reader, model, model.rows[i], unit, identity, level) then changed = true end
        end
    end
    if changed then Summarize(reader, model) end
end

-- Keep the request ID for deduplication, but stop waiting for this slot until its link or item changes.
function Gear.FailPendingLevel(model, id)
    model.pending[id] = nil
    for i = 1, #model.rows do
        local row = model.rows[i]
        if not row.level and (row.pendingItemID or row.audit.itemID) == id then
            row.failedLinkID = id
            model.clearFailedLevels = true
        end
    end
end

-- Compare only displays levels. Pending gems and audit details belong to the full character view.
function Gear.FilterPendingLevels(model)
    local pending = model.pending
    wipe(pending)
    for i = 1, #model.rows do
        local row = model.rows[i]
        local id = not row.level and (row.pendingItemID or row.audit.itemID)
        if id and not row.failedLinkID then pending[id] = true end
    end
    return next(pending) ~= nil
end

local function Loaded(audit, ids)
    if ids[audit.itemID] then return true end
    for i = 1, #audit.gemInfo do
        if ids[audit.gemInfo[i].id] then return true end
    end
    return false
end

-- Native Inspect clears the unit cache when it closes. Pending items can
-- still resolve from their captured links without a second Inspect request.
function Gear.UpdateSnapshot(reader, model, ids, level)
    for i = 1, #model.rows do
        local row = model.rows[i]
        if row.link and not row.audit.settled and Loaded(row.audit, ids) then
            local audit = reader.Read(row.link, nil, row.slot, row.audit, model.identity, row.cosmetic and "cosmetic" or "panel")
            if not NS.Host.Client.isForever and not row.cosmetic then reader.Check(audit, level) end
            row.level, row.quality = audit.itemLevel, audit.quality
            if row.icon == row.emptyIcon and audit.texture then row.icon = audit.texture end
            if audit.name then row.name = audit.name end
        end
    end
    Summarize(reader, model)
end

function Gear.Close(reader, model)
    ReleaseRequests(reader, model)
    model.identity = nil
    if model.auditFocus then Gear.Mark(model, nil) end
end

function Gear.Durability(model)
    local currentTotal, maximumTotal, wornSlots = 0, 0, 0
    for i = 1, #model.rows do
        local row = model.rows[i]
        local current, maximum = GetInventoryItemDurability(row.slot)
        current, maximum = Number(current), Number(maximum)
        row.durability, row.worn = nil, nil
        if current and maximum and maximum > 0 then
            row.durability = math.floor(current * 100 / maximum + .5)
            row.worn = current < maximum
            if row.worn then wornSlots = wornSlots + 1 end
            currentTotal, maximumTotal = currentTotal + current, maximumTotal + maximum
        end
    end
    model.durability = maximumTotal > 0 and math.floor(currentTotal * 100 / maximumTotal + .5) or nil
    model.wornSlots = wornSlots
end

local function MatchesAudit(row, focus)
    if focus == "durability" then return row.worn end
    if focus == "enchants" then return row.audit.missingEnchant end
    if focus == "sockets" then return (row.audit.emptySockets or 0) > 0 end
end

function Gear.Mark(model, focus)
    local marked = false
    for i = 1, #model.rows do
        local row = model.rows[i]
        row.marked = MatchesAudit(row, focus) == true
        marked = marked or row.marked
    end
    model.auditFocus = marked and focus or nil
end

-- U+2192 is missing from WoW fonts (renders as a box); use an ASCII separator.
local COMPARE_SEPARATOR = " > "

local function ItemLevel(row)
    return row and row.level and string.format("%.0f", row.level) or "—"
end

-- `marked`: only the items of the chosen audit row. For a report that shows the rows which clear it again.
function Gear.EquipmentList(groups, model, marked)
    local group = model.equipmentList
    if not group then
        group = { title = Text("Your equipment"), rows = {} }
        model.equipmentList = group
    end
    wipe(group.rows)
    for i = 1, #model.rows do
        local item = model.rows[i]
        if item.name and (not marked or not model.auditFocus or item.marked) then
            local row = item.listRow
            if not row then
                row = { label = item.label, action = item.slot }
                item.listRow = row
            end
            row.value = item.name
            group.rows[#group.rows + 1] = row
        end
    end
    if #group.rows > 0 then groups[#groups + 1] = group end
end

function Gear.ListReport(groups, details, model, reader)
    if #details > 0 then return details end
    wipe(groups)
    if reader then Gear.EquipmentList(groups, model) end
    return groups
end

function Gear.Demand(tab, custom)
    local equipment = tab == "overview" or tab == "gear"
    return equipment or custom and custom.audit, equipment or custom and custom.durability
end

function Gear.SyncPlayer(state)
    local custom, model = state.custom, state.gear
    local wantsGear, wantsDurability = Gear.Demand(state.tab, custom)
    local refreshGear = wantsGear and state.reader and state.gearStale
    local refreshDurability = wantsDurability and state.durabilityStale
    if refreshGear then
        state.dirtyAll, state.dirtySlot = nil, nil
        local level = NS.Number(UnitLevel("player"))
        Gear.Read(state.reader, model, state.unit, state.guid, level)
    end
    if refreshDurability then
        state.dirtyDurability = nil
        Gear.Durability(model)
    end
    if model.auditFocus and (refreshGear or refreshDurability) then Gear.Mark(model, model.auditFocus) end
    state.gearStale, state.durabilityStale = not wantsGear or not state.reader, not wantsDurability
end

function Gear.Compare(groups, own, inspect)
    local group = inspect.comparison
    if not group then
        group = { title = Text("Your equipment") .. COMPARE_SEPARATOR .. Text("Inspected equipment"), rows = {} }
        inspect.comparison = group
    end
    for i = 1, #inspect.rows do
        local row = inspect.rows[i]
        local ownRow = own.bySlot[row.slot]
        local ownLevel, inspectLevel = ownRow and ownRow.level, row.level
        local comparison = group.rows[i]
        if not comparison then
            comparison = { label = row.label }
            group.rows[i] = comparison
        end
        if not comparison.value or comparison.own ~= ownLevel or comparison.inspect ~= inspectLevel then
            local value = ItemLevel(ownRow) .. COMPARE_SEPARATOR .. ItemLevel(row)
            if ownLevel and inspectLevel then value = value .. string.format(" - %+.0f", inspectLevel - ownLevel) end
            comparison.own, comparison.inspect, comparison.value = ownLevel, inspectLevel, value
        end
    end
    groups[#groups + 1] = group
end

local SOCKET_SIZE, SOCKET_GAP = 9, 1
local EMPTY_SOCKET_ATLAS = "character-emptysocket"
local UNKNOWN_GEM_TEXTURE = "Interface\\Icons\\INV_Misc_QuestionMark"

function Gear.PaintSlotSockets(button, audit)
    local gems = audit and audit.gemInfo
    local count = gems and math.min(audit.sockets or 0, #gems) or 0
    local previous = button.socketCount
    if previous == nil or (previous > 0) ~= (count > 0) then
        button.level:ClearAllPoints()
        button.level:SetPoint("RIGHT", -7, count > 0 and 7 or 0)
    end
    button.socketCount = count
    previous = previous or 0
    if count == 0 and previous == 0 then return end

    local icons = button.socketIcons or {}
    button.socketIcons = icons
    -- Positions are anchored from the right. Keep the gems in left-to-right socket order.
    for offset = 1, count do
        local icon = icons[offset]
        if not icon then
            icon = NS.Suite.CreateTexture(button, nil, "OVERLAY")
            icon:SetSize(SOCKET_SIZE, SOCKET_SIZE)
            icon:SetPoint("BOTTOMRIGHT", -6 - (offset - 1) * (SOCKET_SIZE + SOCKET_GAP), 5)
            icons[offset] = icon
        end
        local gem = gems[count - offset + 1]
        local art = gem.texture or (gem.known and not gem.id and EMPTY_SOCKET_ATLAS or UNKNOWN_GEM_TEXTURE)
        if icon.socketArt ~= art then
            icon.socketArt = art
            if art == EMPTY_SOCKET_ATLAS then icon:SetAtlas(art) else icon:SetTexture(art) end
        end
        if offset > previous then icon:Show() end
    end
    for offset = count + 1, previous do icons[offset]:Hide() end
end

function Gear.Details(groups, model, slot, inspect, reader, unit)
    local row = model.bySlot[slot]
    if not row then return end
    local audit = row.audit
    if reader and reader.ReadDetails then
        reader.ReadDetails(audit, not inspect and unit or nil, slot)
    end
    local rows = { { label = Text("Slot"), value = row.label }, { label = Text("Item Level"), value = ItemLevel(row) } }
    if audit.upgradeText then
        local upgrade = audit.upgradeTrack and audit.upgradeTrack .. " " .. audit.upgradeText or audit.upgradeText
        rows[#rows + 1] = { label = Text("Upgrade"), value = upgrade }
    end
    if audit.enchantLabel and audit.enchantLabel ~= "" then
        rows[#rows + 1] = { label = Text("Enchantment"), value = audit.enchantLabel }
    end
    if audit.sockets and audit.sockets > 0 then
        local filled = audit.gems and tostring(audit.gems) or "—"
        rows[#rows + 1] = { label = Text("Sockets"), value = string.format("%s / %d", filled, audit.sockets) }
    end
    if not inspect and row.durability then
        rows[#rows + 1] = { label = Text("Durability"), value = string.format("%d%%", row.durability) }
    end
    groups[1] = { title = row.name, rows = rows }
end
