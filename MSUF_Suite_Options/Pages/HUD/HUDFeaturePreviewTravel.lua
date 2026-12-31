local _, P = ...
-- The travel displays reuse their installed module's painter. Only sample route / item
-- facts belong to the editor. Geometry goes through the normal Suite profile bindings.
local F, S, Tr = P.HUDFeaturePreview, P.S, P.Tr
local ADDON = "MSUF_Suite_QualityOfLife"
local Flight = { global = "flightTimer", initial = "timed", samples = {
        { id = "timed", label = "Remaining time" }, { id = "learning", label = "Learning flight time" } },
    clickSetting = { flightTimer = "backgroundOpacity" },
    move = { flightTimer = true }, meta = { flightTimer = { width = "width" }, flightBar = { height = "barHeight" } },
    fields = { flightTimer = { "x", "y", "width", "fontSize" }, flightBar = { "barHeight" } } }
F.scenes.flightTimer = Flight

local function Place(ui, host, anchor, config)
    local own = config.scale / 100
    local maxW, maxH = math.max(1, ui.width - 18), ui.stage:GetHeight() - 18
    local scale = math.min(own, maxW / math.max(1, host:GetWidth()), maxH / math.max(1, host:GetHeight()))
    ui:Place(host, anchor, config.x, config.y, scale, own)
end

function Flight.build(ui)
    local destination = Tr("Darkshire")
    ui.route = { names = { Tr("Stormwind"), Tr("Lakeshire"), destination }, destination = destination }
end

function Flight.paint(ui, config)
    if not P.PreviewCanvas.Runtime(ADDON, "DrawFlightTimerPreview") then return end
    local host = S.DrawFlightTimerPreview(ui.stage, config, ui.route, ui.sample == "learning")
    Place(ui, host, "CENTER", config)
    ui:Target("flightTimer", host)
    ui:Target("flightBar", host:IsShown() and host.bar, 16)
end

local Loot = { global = "lootNotice", initial = "loot", samples = {
        { id = "loot", label = "Item" }, { id = "mount", label = "Mount item" }, { id = "pet", label = "Pet item" },
        { id = "listed", label = "Item list" }, { id = "goal", label = "Item goals" } },
    move = { lootNotice = true }, meta = { lootNotice = { size = "scale" } },
    fields = { lootNotice = { "x", "y", "scale" } } }
F.scenes.lootToastFilter = Loot
local ITEMS = {
    loot = { id = 19019, kind = "loot", quality = 5, name = "Thunderfury, Blessed Blade of the Windseeker", icon = 135349 },
    mount = { id = 32458, kind = "mount", quality = 4, name = "Ashes of Al'ar", icon = 132188 },
    pet = { id = 8491, kind = "pet", quality = 1, name = "Cat Carrier (Black Tabby)", icon = 132599 },
}

function Loot.build(ui)
    ui.item = {}
    ui.noLoot = ui.stage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.noLoot:SetPoint("CENTER")
    ui.noLoot:SetPoint("LEFT", ui.stage, "LEFT", 12, 0)
    ui.noLoot:SetPoint("RIGHT", ui.stage, "RIGHT", -12, 0)
    ui.noLoot:SetJustifyH("CENTER")
    ui.noLoot:SetText(Tr("No matching loot"))
end

local function SampleItem(ui, config)
    local item, sample = ui.item, ITEMS[ui.sample]
    if sample then
        item.id, item.kind, item.quality = sample.id, sample.kind, sample.quality
        item.name, item.icon, item.quantity = Tr(sample.name), sample.icon, 1
        return item
    end
    local input = ui.sample == "goal" and config.itemGoals or config.itemIDs
    local id = input and tonumber(input:match("^%s*(%d+)"))
    if not id then return end
    local name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
    if not S.Finite(quality) then
        ui.waitingItem = id
        ui.stage:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    end
    local kind = "loot"
    local mount = C_MountJournal.GetMountFromItem(id)
    if S.Finite(mount) and mount > 0 then kind = "mount" end
    local species = C_PetJournal.GetPetInfoByItemID(id)
    if S.Public(species) and species then kind = "pet" end
    -- A goal can show any quality; a list item with unknown quality waits for the client's item cache.
    if ui.sample ~= "goal" and not S.Finite(quality) then return end
    item.id, item.quality, item.kind = id, S.Finite(quality) and quality or 0, kind
    item.icon, item.name, item.quantity = S.Finite(icon) and icon or nil, S.PublicText(name) or Tr("Item %d"):format(id), 2
    return item
end

function Loot.paint(ui, config)
    if not P.PreviewCanvas.Runtime(ADDON, "DrawLootToastFilterPreview") then return end
    if ui.waitingItem then
        ui.stage:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        ui.waitingItem = nil
    end
    local item = SampleItem(ui, config)
    local host
    if item then
        host = S.DrawLootToastFilterPreview(ui.stage, config, item)
        Place(ui, host, P.Suite.AnchorPoints[config.point] or "TOPRIGHT", config)
    elseif ui.display then
        ui.display:Hide()
    end
    ui:Target("lootNotice", host and host:IsShown() and host)
    ui.noLoot:SetShown(not host or not host:IsShown())
end

function Loot.event(ui, event, id, loaded)
    if event ~= "GET_ITEM_INFO_RECEIVED" then return true end
    if id ~= ui.waitingItem then return false end
    ui.stage:UnregisterEvent(event)
    ui.waitingItem = nil
    return loaded == true
end
