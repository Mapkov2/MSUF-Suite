local _, NS = ...

-- Independent, bounded equipment snapshots. No addon dependency or UI hooks.
-- APIs: wow-ui-source upstream/live 8ea15b61, ItemDocumentation.lua and
-- TooltipInfoSharedDocumentation.lua (typed enchant/socket/upgrade lines).
-- Factual current enchant IDs/ranks and inventory masks verified against
-- SimulationCraft's extracted client data, build 12.1.0.69587, commit
-- cebc6c6d7408b694afda47de38d2737ec5783e96, permanent_enchant.inc.
-- No external addon implementation, localized names or assets are included.
local Info = {}
NS.EquipmentInfo = Info
MSUFSuite.Skin.EquipmentReader = Info

local Public = NS.Safety.Public
-- Blizzard getters called with valid arguments; secret results read as nil.
local Read = NS.AdapterKit.ReadValues
local Accessible = NS.AdapterKit.PublicValue

local MAX_GEM_SLOTS = 4
local MAX_TOOLTIP_LINES = 80

-- Each rank-1 id is followed by its rank-2 id; every pair individually
-- verified in that snapshot.
local rank = {}
for _, id in ipairs({
    7934, 7936, 7938, 7956, 7958, 7960, 7962, 7964, 7966, 7968, 7970, 7972,
    7974, 7976, 7978, 7980, 7982, 7984, 7986, 7988, 7990, 7992, 7994, 7996, 7998, 8000, 8002,
    8004, 8006, 8008, 8010, 8012, 8014, 8016, 8018, 8020, 8022, 8024, 8026, 8028, 8030, 8032,
    8034, 8036, 8038, 8040, 8158, 8160, 8162, 8612, 8614, 8688,
}) do
    rank[id], rank[id + 1] = 1, 2
end

local armorEnchants = {
    INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_CHEST = true,
    INVTYPE_ROBE = true, INVTYPE_LEGS = true, INVTYPE_FEET = true, INVTYPE_FINGER = true,
}
local weapons = {
    INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true,
    INVTYPE_2HWEAPON = true, INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true,
}
-- Subclasses covered by the current weapon enchant mask 0x000ebfff.
local weaponClasses = {
    [0] = true, true, true, true, true, true, true, true, true, true, true, true, true, true,
    [15] = true, [17] = true, [18] = true, [19] = true,
}
local statKeys = {
    "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_MASTERY_RATING_SHORT",
    "ITEM_MOD_VERSATILITY", "ITEM_MOD_CR_LIFESTEAL_SHORT", "ITEM_MOD_CR_AVOIDANCE_SHORT",
    "ITEM_MOD_CR_SPEED_SHORT", "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT",
    "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_STAMINA_SHORT",
}
Info.statKeys = statKeys

local function Number(value)
    value = Accessible(value)
    return type(value) == "number" and value == value and value >= 0 and value < 1e9 and value or nil
end

local function Text(value)
    value = Accessible(value)
    return type(value) == "string" and value or nil
end

local function Field(object, key)
    object = Accessible(object)
    return type(object) == "table" and Accessible(object[key]) or nil
end

local function ItemIdentity(link, result)
    local name, _, quality, _, _, _, _, _, equip, texture, _, class, subclass, _, expansion =
        C_Item.GetItemInfo(link)
    result.name, result.quality = Text(name), Number(quality)
    result.equip, result.texture = Text(equip), Number(texture)
    result.class, result.subclass, result.expansion = Number(class), Number(subclass), Number(expansion)
end

-- Clears a reused snapshot but keeps its nested tables.
local function Reset(result, sameItem)
    local gems, stats = result.gemInfo or {}, result.stats or {}
    for key in pairs(result) do result[key] = nil end
    result.gemInfo, result.stats = gems, stats
    for _, gem in ipairs(gems) do
        for key in pairs(gem) do
            if key ~= "requestedID" or not sameItem then gem[key] = nil end
        end
    end
    for key in pairs(stats) do stats[key] = nil end
end

local function ReadGems(link, result)
    result.gems = 0
    for index = 1, math.min(result.sockets or 0, MAX_GEM_SLOTS) do
        local gem = result.gemInfo[index]
        if not gem then
            gem = {}
            result.gemInfo[index] = gem
        end
        local id = C_Item.GetItemGemID(link, index)
        gem.known = Public(id)
        if not gem.known then result.gemsRestricted = true end
        gem.id = Number(id)
        if gem.id == 0 then gem.id = nil end
        if gem.id and gem.id > 0 then
            result.gems = result.gems + 1
            local name, gemLink = Read(C_Item.GetItemGem, link, index)
            gem.name, gem.link = Text(name), Text(gemLink)
            gem.texture = Number(Read(C_Item.GetItemIconByID, gem.id))
            -- Gem item data loads asynchronously; missing parts are read again.
            gem.pending = not gem.link or not gem.texture
            result.gemsPending = result.gemsPending or gem.pending
            if gem.pending and gem.requestedID ~= gem.id then
                gem.requestedID = gem.id
                C_Item.RequestLoadItemDataByID(gem.id)
            end
        end
    end
    if result.gemsRestricted or not result.sockets or result.sockets > MAX_GEM_SLOTS then result.gems = nil end
end

local function ReadUpgrade(link, result)
    local upgrade = Read(C_Item.GetItemUpgradeInfo, link)
    result.upgradeCurrent = Number(Field(upgrade, "currentLevel"))
    result.upgradeMax = Number(Field(upgrade, "maxLevel"))
    result.upgradeTrack = Text(Field(upgrade, "trackString"))
    if result.upgradeCurrent and result.upgradeMax and result.upgradeMax > 0
        and result.upgradeCurrent <= result.upgradeMax then
        result.upgradeText = string.format("%d/%d", result.upgradeCurrent, result.upgradeMax)
    end
end

local function StripMarkup(text)
    return text and text:gsub("|A:.-|a", ""):gsub("|T.-|t", "")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

-- Returns the tooltip line table (nil when unavailable).
local function ReadTooltip(unit, slot, result)
    local tooltip
    if unit then tooltip = Read(C_TooltipInfo.GetInventoryItem, unit, slot)
    else tooltip = Read(C_TooltipInfo.GetHyperlink, result.link) end
    local lines = Field(tooltip, "lines")
    if type(lines) ~= "table" then return lines end
    local types = Enum.TooltipDataLineType
    local socketLines = 0
    for index = 1, math.min(#lines, MAX_TOOLTIP_LINES) do
        local line = Field(lines, index)
        local kind = Field(line, "type")
        if kind and kind == types.ItemEnchantmentPermanent then
            result.enchantText = StripMarkup(Text(Field(line, "leftText")))
        elseif kind and kind == types.GemSocket then
            socketLines = socketLines + 1
        end
    end
    if socketLines > (result.sockets or 0) then result.sockets = socketLines end
    return lines
end

function Info.Invalidate(result)
    if result then result.settled = false end
end

-- Missing inventory links keep one request per occupied identity until the
-- owning view closes. These helpers touch metadata, never the record's UI objects.
function Info.RequestMissingLink(unit, slot, record, pending)
    local itemID = Number(Read(GetInventoryItemID, unit, slot))
    if not itemID or itemID <= 0 then record.pendingItemID = nil return end
    local request = record.pendingItemID ~= itemID
    record.pendingItemID, pending[itemID] = itemID, true
    if request then C_Item.RequestLoadItemDataByID(itemID) end
end

-- Aggregate one cached audit and its outstanding item/gem data.
function Info.Summarize(result, pending, missingItemID)
    if missingItemID then pending[missingItemID] = true end
    if not result or not result.link then return 0, 0, 0, 0 end
    if result.pending and result.itemID then pending[result.itemID] = true end
    for _, gem in ipairs(result.gemInfo) do
        if gem.pending and gem.id then pending[gem.id] = true end
    end
    return result.missingEnchant and 1 or 0, result.lowEnchant and 1 or 0,
        result.emptySockets or 0, result.unknown and 1 or 0
end

-- Releasing requests must remain possible when native parents protect the UI.
function Info.ClearPending(records, pending)
    for id in pairs(pending) do pending[id] = nil end
    for _, record in ipairs(records) do
        record.pendingItemID = nil
        if record.failedLinkID then record.failedLinkID = nil end
    end
end

-- Only the character panel separates its summary from slot details.
-- Other consumers still need the complete audit, including raw stats.
function Info.Read(link, unit, slot, result, identity, detail)
    result = result or {}
    link = Text(link)
    local sameItem = result.link == link and result.identity == identity
    if sameItem and result.settled and (result.detail == detail or result.detail == nil) then return result end
    Reset(result, sameItem)
    result.link, result.identity = link, identity
    if not link then
        result.settled = true
        result.detail = detail
        result.detailsLoaded = true
        return result
    end
    result.itemID = tonumber(link:match("item:(%d+):"))
    ItemIdentity(link, result)
    result.itemLevel = Number(Read(C_Item.GetDetailedItemLevelInfo, link))
    if detail == "cosmetic" then
        result.enchantID, result.enchanted = 0, false
        result.sockets, result.gems, result.emptySockets, result.gemSlotsKnown = 0, 0, 0, true
        result.pending = not result.name or not result.itemLevel
        result.settled = not result.pending
        result.detail = detail
        result.detailsLoaded = true
        return result
    end
    local enchantID = link:match("item:%d+:(%d*):")
    result.enchantID = enchantID and (tonumber(enchantID) or 0) or nil
    result.enchanted = result.enchantID and result.enchantID > 0 or false
    result.enchantRank = result.enchantID and rank[result.enchantID]
    result.sockets = Number(Read(C_Item.GetItemNumSockets, link))
    local lines
    if not NS.Client.isForever then
        if not detail then
            ReadUpgrade(link, result)
            local stats = Read(C_Item.GetItemStats, link)
            if type(stats) == "table" then
                for _, key in ipairs(statKeys) do result.stats[key] = Number(Field(stats, key)) end
            end
            lines = ReadTooltip(unit, slot, result)
        elseif result.sockets == nil then
            lines = ReadTooltip(unit, slot, result)
        end
    end
    ReadGems(link, result)
    if result.sockets and result.gems and result.sockets >= result.gems then
        result.emptySockets = result.sockets - result.gems
    end
    result.gemSlotsKnown = result.sockets ~= nil and not result.gemsRestricted
    -- No socketability guess: actual empty sockets are not the same thing as
    -- optional sockets that a season-specific consumable might add later.
    result.pending = not result.name or not result.itemLevel or result.gemsPending
        or result.gemsRestricted or result.sockets == nil
        or (not NS.Client.isForever and not detail and type(lines) ~= "table")
    result.settled = not result.pending
    result.detail = detail
    result.detailsLoaded = not detail or NS.Client.isForever
    return result
end

-- Loads click-only upgrade and enchant text for a panel snapshot on demand.
function Info.ReadDetails(result, unit, slot)
    if not result or not result.link or result.detailsLoaded or result.detail == "cosmetic" or NS.Client.isForever then
        return result
    end
    ReadUpgrade(result.link, result)
    local needTooltip = result.enchanted and not result.enchantText or result.sockets == nil
    local lines
    if needTooltip then
        lines = ReadTooltip(unit, slot, result)
        if type(lines) ~= "table" and unit then
            lines = ReadTooltip(nil, slot, result)
        end
    end
    if result.enchantText and not result.missingEnchant then
        result.enchantLabel = result.enchantText
    end
    result.detailsLoaded = not needTooltip or type(lines) == "table"
    return result
end

function Info.Check(result, level)
    result.missingEnchant, result.lowEnchant, result.enchantApplicable = nil, false, nil
    result.warning = false
    if not result.link then
        result.unknown = false
        return result
    end
    -- Gear from unsupported expansions/unknown item metadata stays unverified.
    -- Modern cloak, wrist, neck, trinkets and shields must not get false alerts.
    if result.expansion == 11 and result.equip and result.class and result.subclass
        and level and level >= 90 then
        result.enchantApplicable = (result.class == 4 and armorEnchants[result.equip] == true
                and result.subclass <= 4
                and (result.equip ~= "INVTYPE_LEGS" or result.subclass >= 1))
            or (result.class == 2 and weapons[result.equip] == true
                and weaponClasses[result.subclass] == true)
        result.missingEnchant = result.enchantApplicable and result.enchantID == 0 or false
    end
    result.lowEnchant = result.enchantRank == 1
    result.unknown = result.pending or result.enchantID == nil or result.emptySockets == nil
        or result.enchantApplicable == nil or (result.enchanted and not result.enchantRank)
    result.warning = result.missingEnchant or result.lowEnchant
        or (result.emptySockets and result.emptySockets > 0)
    result.enchantLabel = result.missingEnchant and NS.L.GEAR_ENCHANT_MISSING or result.enchantText
        or (result.enchanted and NS.L.DOSSIER_ENCHANTED
            or result.enchantApplicable == nil and NS.L.GEAR_UNVERIFIED or "")
    result.enchantToken = result.missingEnchant and "danger" or result.lowEnchant and "warning"
        or result.enchanted and "success" or "muted"
    return result
end

function Info.SpecializationName(kind, unit)
    if NS.Client.isForever then return nil end
    local sex = Number(Read(UnitSex, unit))
    if kind == "character" then
        local index = Number(Read(C_SpecializationInfo.GetSpecialization))
        if not index then return nil end
        local _, name = Read(C_SpecializationInfo.GetSpecializationInfo, index, false, false, nil, sex)
        return Text(name)
    end
    local id = Number(Read(C_SpecializationInfo.GetInspectSpecialization, unit))
    if not id or id <= 0 then return nil end
    local _, name = Read(GetSpecializationInfoByID, id, sex)
    return Text(name)
end

function Info.AverageItemLevel(kind, unit)
    if kind == "character" then
        local _, equipped = Read(GetAverageItemLevel)
        return Number(equipped)
    end
    if not NS.Client.isForever then return Number(Read(C_PaperDollInfo.GetInspectItemLevel, unit)) end
end

function Info.AddTooltip(result)
    if not result then return end
    GameTooltip:AddLine(" ")
    -- AddLine(text, r, g, b, wrap): the theme colour's alpha is no wrap flag.
    local tr, tg, tb = NS.Theme.GetColor("accent")
    GameTooltip:AddLine(NS.L.GEAR_TOOLTIP_TITLE, tr, tg, tb)
    local quality = result.quality and _G["ITEM_QUALITY" .. result.quality .. "_DESC"]
    if type(quality) == "string" then GameTooltip:AddLine(quality, .8, .8, .8) end
    if result.enchantLabel and result.enchantLabel ~= "" then
        local r, g, b = NS.Theme.GetColor(result.enchantToken or "muted")
        GameTooltip:AddLine(result.enchantLabel, r, g, b, true)
    end
    if result.enchantRank then
        GameTooltip:AddLine(string.format(NS.L.GEAR_ENCHANT_RANK, result.enchantRank, 2), 1, .82, 0)
    end
    if result.sockets and result.gems then
        GameTooltip:AddLine(string.format(NS.L.GEAR_SOCKET_DETAIL, result.gems, result.sockets,
            result.emptySockets or 0), .8, .8, .8, true)
    end
    if result.upgradeText then
        GameTooltip:AddLine((result.upgradeTrack or NS.L.GEAR_UPGRADE) .. " " .. result.upgradeText,
            .8, .8, .8, true)
    end
    if result.unknown then GameTooltip:AddLine(NS.L.GEAR_CHECK_SCOPE, .7, .7, .7, true) end
    -- These are the current item's raw bonuses, not derived character totals.
    for _, key in ipairs(statKeys) do
        local value = result.stats and result.stats[key]
        local label = value and value > 0 and _G[key]
        if label then
            GameTooltip:AddLine(string.format("%s: %d", label, value), .7, .8, .9)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(NS.L.GEAR_STATUS_LEGEND, .7, .75, .8, true)
end

return Info
