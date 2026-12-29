local _, P = ...
-- What the tooltip preview's sample shows besides its header: the body rows,
-- the unit details and their order, and the name.
local Tr = P.Tr

function P.TooltipPreviewUsesPanel(preview)
    if preview and preview.nativeUnit and not (preview.positionSource == "unitFrame"
        and P.TooltipPreview.AnchorEditing(preview)) then return false end
    if preview and preview.sampleField == "unitTooltipProvider" then return preview.sampleValue == "MSUF" end
    local host = P.Suite.HostBridge.UnitFrameTooltipAPI()
    return host and host.GetUnitFrameTooltipSetting("unitTooltipProvider") == "MSUF"
end

function P.TooltipDetailsEnabled()
    return P.Available("tooltipDetails") and P.Get("tooltipDetails", "enabled")
end

-- Lines previews the checked tiles even when the master switch locks them.
local function ShowDetails(preview)
    local ui = preview.ui
    if P.TooltipDetailsEnabled() then return true, false end
    local locked = ui and ui.LinesInspected and ui.LinesInspected() and P.Available("tooltipDetails") or false
    return locked, locked
end

local function ShowsNativePlayerDetails(preview, sample)
    return sample.id == "unit" and not sample.enemy and not sample.nonPlayer and not preview.restricted
        and not P.TooltipPreviewUsesPanel(preview) and ShowDetails(preview)
end
P.TooltipShowsNativePlayer = ShowsNativePlayerDetails

function P.TooltipPreviewName(preview, sample)
    local name = sample.name()
    if not ShowsNativePlayerDetails(preview, sample) then return name end
    if not P.Suite.Client.isForever and not P.Get("tooltipDetails", "hideRealm") then name = name .. "-Ysera" end
    if P.Get("tooltipDetails", "titles") then name = name .. ", " .. Tr("Keeper of Trees") end
    return name
end

local function PaintUnitPreviewDetails(preview, sample, nativePlayer, Add, Append)
    local combat = P.Get("tooltipDetails", "unitCombatStatus") and "|A:UI-HUD-UnitFrame-Player-CombatIcon:14:14|a" or ""
    local identity = ""
    if not sample.enemy and not sample.nonPlayer and P.Get("tooltipDetails", "unitIdentityIcons") then
        local bridge = P.Suite.HostBridge
        identity = bridge.ClassTag("DRUID", 14, bridge.ClassPack()) or "|A:classicon-druid:14:14|a"
    end
    if combat ~= "" or identity ~= "" then
        -- One row for both icons, as in the game: the combat icon names it, the class icon is a part of it.
        Append(combat ~= "" and "unitCombatStatus" or "unitIdentityIcons", "Unit status", combat .. identity, true,
            combat ~= "" and identity ~= "" and "unitIdentityIcons" or nil)
    end
    local target = Tr("Mapko")
    if sample.enemy and P.Get("tooltipDetails", "selfTarget") then target = "<" .. Tr("You") .. "> " .. target end
    Add("target", "Target", target)
    if sample.nonPlayer then return end
    if sample.enemy then
        Add("unitClassification", "Classification", Tr("Elite"))
        Add("unitThreatStatus", "Threat status", "!")
        Add("unitThreatPercent", "Threat", "100%")
        if sample.keystone and P.Suite.Client.modernEquipment then Add("mythicForces", "Forces", "+1.25%") end
    else
        if not P.Get("tooltipDetails", "hideFaction") then Add("unitFaction", "Faction", Tr("Alliance")) end
        if not P.Get("tooltipDetails", "hideGuild") then Add("guildRank", "Guild rank", Tr("Officer") .. " (3)") end
        -- Item level and spec: yours always; another player's only through the confirmed inspect (in combat too).
        if sample.own then
            Add("itemLevel", "Item level", "642")
            if P.Get("tooltipDetails", "itemLevel") then
                Add("spec", "Specialization", Tr("Balance") .. (P.Suite.Client.isForever and " (40/11/0)" or ""))
            end
        elseif P.Get("tooltipDetails", "inspectHovered") then
            Add("itemLevel", "Item level", "638")
            if P.Get("tooltipDetails", "itemLevel") then Add("spec", "Specialization", Tr("Restoration")) end
        end
        -- Other group members expose only the map name.
        if (sample.own or sample.group) and P.Get("tooltipDetails", "unitLocation") then
            Append("unitLocation", "Zone", Tr("Dornogal"), true)
            if sample.own then Append("unitLocation", "Subzone", Tr("The Forgegrounds"), true) end
        end
        if nativePlayer then
            Add("unitMount", "Mount", Tr("Swift Cat"))
            Add("unitMountOwned", "Mount collection", Tr("Collected"))
        end
    end
    local scope = P.PreviewValue("tooltipDetails", "unitTargeters")
    if not preview.restricted and scope and scope > 1 then
        Append("unitTargeters", "Targeted by", Tr("3 players"), true)
    end
end

local function OrderPreviewDetails(sample, details)
    local content = P.Suite.TooltipContent
    local kind = sample.id == "unit" and sample.enemy and "creature" or sample.id
    local field = content and content.Fields[kind]
    if not field then return end
    local saved = P.Get("tooltipDetails", field)
    if kind == "creature" and (not saved or saved == "") then
        kind, saved = "unit", P.Get("tooltipDetails", content.Fields.unit)
    end
    local ranks, slots, ordered = content.Priorities(kind, saved), {}, {}
    for i = 1, #details do
        local row = details[i]
        if ranks[row[1]] then
            slots[#slots + 1] = i
            ordered[#ordered + 1] = row
            row.rank, row.index = ranks[row[1]], i
        end
    end
    table.sort(ordered, function(a, b)
        if a.rank == b.rank then return a.index < b.index end
        return a.rank < b.rank
    end)
    for i = 1, #ordered do details[slots[i]] = ordered[i] end
end

-- The lines other Tooltips modules add: IDs, item counts, the Mythic+ score and auction prices.
-- Each shows while its module is on (the module's switch is its element's switch).
local IDS = { item = { "Item ID", "6948" }, spell = { "Spell ID", "116" }, creature = { "Creature ID", "3296" },
    quest = { "Quest ID", "26418" } }

local function PaintModuleLines(preview, sample, Append)
    local kind = sample.enemy and "creature" or sample.id
    local function On(module)
        return P.Available(module) == true and P.Get(module, "enabled") == true
    end
    local id = IDS[kind]
    if id and On("tooltipIDs") and (kind ~= "quest" or P.Get("tooltipIDs", "showQuestCurrency")) then
        Append("tooltipIDs", id[1], id[2], true)
        -- The spell's icon file ID (TooltipIDs.lua Spell); Tooltip details' Icon ID draws the same line.
        if kind == "spell" and P.Get("tooltipIDs", "showSpellIcon") and sample.icon
            and not (ShowDetails(preview) and P.Get("tooltipDetails", "iconID")) then
            Append("tooltipIDs", "Spell icon ID", tostring(sample.icon), true)
        end
    end
    if kind == "item" then
        if On("itemCounts") then
            Append("itemCounts", "Owned", "12", true)
            if P.Get("itemCounts", "byLocation") then
                Append("itemCounts", "Bags", "8", true)
                Append("itemCounts", "Bank", "4", true)
            end
        end
        if On("auctionPriceTooltip") then Append("auctionPriceTooltip", "AH buyout price", "12g 50s", true) end
    elseif kind == "unit" and not sample.nonPlayer and On("tooltipMPlusScore") then
        Append("tooltipMPlusScore", "Mythic+ score", sample.own and "2,814" or "2,503", true)
    elseif kind == "quest" and On("gatheringTooltips") and P.Get("gatheringTooltips", "worldTooltips") then
        -- A gathering node's skill line (GatheringTooltips.lua): what it needs and what you have.
        Append("gatheringTooltips", "Herbalism", Tr("Required: %d - Current: %d"):format(1, 75), true)
    end
end

-- The lines Tooltip IDs adds beside the ID itself: the temporary weapon enchant's ID (on an
-- enchanted weapon's buff button) and the currency held across characters (Retail). Every line
-- that is on shows in its kind's sample (the composite samples of the true preview).
local function PaintIDExtras(kind, Append)
    if P.Available("tooltipIDs") ~= true or not P.Get("tooltipIDs", "enabled") then return end
    if kind == "item" and P.Get("tooltipIDs", "showTempEnchant") then Append("tooltipIDs", "Enchant ID", "6188", true) end
    if kind == "quest" and P.Get("tooltipIDs", "showAccountCurrency") then
        Append("tooltipIDs", "Known across characters", "1250", true)
    end
end

function P.PaintTooltipPreviewBody(preview, sample)
    local rows = sample.rows
    local lines = {}
    local panel = sample.id == "unit" and P.TooltipPreviewUsesPanel(preview)
    local show, locked = ShowDetails(preview)
    preview.lockedLines = locked
    local details = rows and show and not panel
    local nativePlayer = ShowsNativePlayerDetails(preview, sample)
    local function Row(index, label, value, detail, key)
        local row = preview.rows[index]
        if preview.rowSettings then preview.rowSettings[index] = nil end
        if preview.rowAlias then preview.rowAlias[index] = nil end
        row[1]:SetText(label)
        row[1]:SetTextColor(detail and .65 or 1, detail and .81 or 1, detail and .87 or 1)
        row[2]:SetText(value)
        if not detail then
            row[2]:SetTextColor(.62, .83, 1)
        elseif key == "gatheringTooltips" then
            -- Skill 75 against 1 is green with or without margin colors (GatheringTooltips.lua).
            row[2]:SetTextColor(.25, 1, .35)
        else
            row[2]:SetTextColor(.9, .9, .9)
        end
    end
    local function Append(key, label, value, detail, alias)
        lines[#lines + 1] = { key, label, value, detail, alias }
    end
    local function Add(key, label, value)
        if P.Get("tooltipDetails", key) then return Append(key, label, value, true) end
    end
    if not rows then return 0 end
    for i, data in ipairs(rows) do
        local value = data[2]
        Row(i, Tr(data[1]), type(value) == "function" and value() or value, false)
    end
    if nativePlayer then
        if P.Get("tooltipDetails", "hideFaction") then Row(2, "", "", false) end
        if not P.Get("tooltipDetails", "hideGuild") then Row(3, Tr("Moonlight Order"), "", false) end
        if not P.Get("tooltipDetails", "hidePvP") then Append("hidePvP", "PvP", "", false) end
    end
    if details then
        if sample.id == "unit" then
            PaintUnitPreviewDetails(preview, sample, nativePlayer, Add, Append)
        elseif sample.id == "item" and not preview.restricted then
            Add("maxStack", "Maximum stack", sample.stack or "20")
            Add("iconID", "Item icon ID", tostring(sample.icon))
        elseif sample.id == "spell" and not preview.restricted then
            Add("ownedMount", "Mount collection", Tr("Collected"))
            if not sample.mount then Add("iconID", "Spell icon ID", tostring(sample.icon)) end
        end
    end
    if rows and not panel and not preview.restricted then
        PaintModuleLines(preview, sample, Append)
        PaintIDExtras(sample.enemy and "creature" or sample.id, Append)
    end
    OrderPreviewDetails(sample, lines)
    for i, line in ipairs(lines) do
        local index, key = 3 + i, line[1]
        Row(index, Tr(line[2]), line[3], line[4], key)
        if preview.rowSettings then preview.rowSettings[index] = key end
        if preview.rowAlias then preview.rowAlias[index] = line[5] end
        if key == "unitThreatStatus" then preview.rows[index][2]:SetTextColor(1, .2, .2) end
    end
    for i = 4 + #lines, #preview.rows do Row(i, "", "", false) end
    return #lines * 19
end

-- Lines the runtime adds to the header that the sample draws while they are on: the item
-- icon after a Suite-style item name (TooltipVisibility.lua ItemIcon) and the class color of
-- a player's name (TooltipClassColors.lua; the Units sample is a Druid, Blizzard's Druid color).
local DRUID = { r = 1, g = .49, b = .04 }
function P.TooltipPreviewHeaderName(preview, sample, name, rich)
    if rich or sample.id ~= "item" or preview.restricted or not sample.icon then return name end
    if P.Available("tooltipVisibility") ~= true or not P.Get("tooltipVisibility", "enabled")
        or not P.Get("tooltipVisibility", "itemHeaderIcon") then return name end
    return name .. ("  |T%d:15:15|t"):format(sample.icon)
end

-- The border color Tooltip details gives the sample ("Tooltip border color": 2 items, 3 units,
-- 4 both; TooltipBorder.lua): the item's quality, a player's class, another unit's reaction.
local RARE, COMMON, HOSTILE = { r = 0, g = .44, b = .87 }, { r = 1, g = 1, b = 1 }, { r = .8, g = .3, b = .22 }
function P.TooltipPreviewBorderColor(preview, sample)
    if preview.restricted or not P.TooltipDetailsEnabled() then return nil end
    local mode, color = P.PreviewValue("tooltipDetails", "borderColor")
    if sample.id == "item" and (mode == 2 or mode == 4) then color = sample.color == 3 and RARE or COMMON end
    if sample.id == "unit" and not preview.usesPanel and (mode == 3 or mode == 4) then
        color = sample.enemy and HOSTILE or sample.nonPlayer and sample.color or DRUID
    end
    if color then return color.r, color.g, color.b end
end

-- The kind's tooltip does not show out of combat (4: unless the key is held, 5: never). Returns true and the
-- key's name, or nil.
local SHOWS = { item = "showItems", spell = "showSpells", unit = "showUnits" }
function P.TooltipPreviewHidden(preview, sample)
    local rule = SHOWS[sample.id]
    if rule == "showUnits" and preview.anchorEditor and preview.positionSource == "unitFrame" then
        local host = P.Suite.HostBridge.UnitFrameTooltipAPI()
        if host then
            local mode = host.GetUnitFrameTooltipSetting("unitTooltipMode")
            if mode == "NEVER" then return true end
            if mode ~= "MODIFIER" then return nil end
            local key = host.GetUnitFrameTooltipSetting("unitTooltipModifier")
            return true, key == "CTRL" and "Ctrl" or key == "SHIFT" and "Shift" or "Alt"
        end
    end
    if not rule or preview.usesPanel or P.Available("tooltipVisibility") ~= true
        or not P.Get("tooltipVisibility", "enabled") then return nil end
    local choice = P.PreviewValue("tooltipVisibility", rule)
    if choice < 4 then return nil end
    return true, choice == 4
        and P.catalog.tooltipVisibility.rules.revealModifier.choices[P.PreviewValue("tooltipVisibility", "revealModifier")] or nil
end

local function NameColor(preview, sample)
    if sample.id ~= "unit" or sample.enemy or sample.nonPlayer or P.Available("tooltipClassColors") ~= true
        or not P.Get("tooltipClassColors", "enabled") then return nil end
    return DRUID
end

function P.PaintTooltipPreviewSample(preview, sample, rich, matching, sampling)
    local card, loot, header = preview.card, sample.id == "loot", preview.header
    local unified = P.TooltipPreview.Setting(preview, "cardSurface") == "unified"
    local native = P.TooltipPreview.Setting(preview, "borderMode") == "native"
    -- The Spell sample represents an action button with a displayable icon.
    local metadata = not preview.restricted or sample.id ~= "item" and sample.id ~= "spell"
    local icon = not loot and (metadata or sample.id == "spell") and sample.icon or nil
    local name, classColor = P.TooltipPreviewName(preview, sample), NameColor(preview, sample)
    header.frame:SetPoint("TOPLEFT", preview.frame, "TOPLEFT", loot and 44 or 0, loot and -2 or 0)
    header.frame:SetPoint("TOPRIGHT", preview.frame, "TOPRIGHT", loot and -1 or 0, loot and -2 or 0)
    if rich then
        card.SetUnifiedHeader(header, matching or not loot and unified)
        local kind = (metadata or sample.id == "spell") and sample.kind and sample.kind() or nil
        local level = metadata and sample.level and Tr("Item level %d"):format(sample.level) or nil
        card.Draw(header, name, icon, kind, level, not preview.usesPanel and classColor or metadata and sample.color or nil, loot and 42 or nil,
            preview.dragSize)
        -- MSUF's own panel keeps its frame and accent line; only the name takes the class color.
        if classColor and preview.usesPanel then header.title:SetTextColor(classColor.r, classColor.g, classColor.b) end
    end
    header.frame:SetShown(rich)
    header.icon:SetShown(rich and icon ~= nil and card.Setting("icon"))
    header.title:SetShown(rich)
    header.meta:SetShown(rich)
    header.rule:SetShown(rich and card.Setting("rule"))
    preview.compact:SetPoint("TOPLEFT", loot and 50 or 14, loot and -14 or -11)
    preview.compact:SetText(P.TooltipPreviewHeaderName(preview, sample, name, rich))
    if classColor then preview.compact:SetTextColor(classColor.r, classColor.g, classColor.b)
    else preview.compact:SetTextColor(preview.palette.Title()) end
    preview.compact:SetShown(not rich)
    local customOutline = (rich or matching or not loot and preview.palette.IsActive()) and not native
    local spec = (loot or customOutline) and preview.paintFill or preview.paintChrome
    if preview.surfaceSpec ~= spec then
        preview.skin.Surface.Attach(preview.frame, spec)
        preview.surfaceSpec = spec
    end
    if sampling then
        preview.skin.Surface.RefreshSample(preview.frame)
        preview.skin.Surface.RefreshSample(header.frame)
    end
    preview.skin.Surface.SetVisible(preview.frame, not loot or matching)
    -- The card the game shapes (ItemTooltipCard.lua cardShape): a unified card with the Suite's own edge.
    local shape = rich and not loot and customOutline and unified and card.Shape(preview.shapeTrial) or nil
    preview.skin.Surface.Shape(preview.frame, shape)
    preview.skin.Surface.Shape(header.frame, shape, header.background)
    preview.cardShape = shape
    preview.lootFill:SetShown(loot and not matching)
    preview.lootEdge:SetShown(loot and (not rich and not matching or native))
    preview.lootIcon:SetShown(loot)
    if loot then preview.lootIcon:SetTexture(sample.icon) end
    local height = rich and (preview.dragSize and preview.dragSize.height or card.HeaderHeight()) or 24
    preview.body:SetPoint("TOPLEFT", 14, -height - 10)
    preview.body:SetShown(not loot)
    local extra = P.PaintTooltipPreviewBody(preview, sample)
    if not sampling then P.TooltipPositionPreview.PaintDetailHandles(preview, not loot) end
    preview.frame:SetHeight(loot and 46 or height + 80 + extra)
    return extra
end
