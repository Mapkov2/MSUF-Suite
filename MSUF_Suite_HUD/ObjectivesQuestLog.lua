local _, P = ...
local O, S = P.Objectives, P.Suite
local Finite, Public = S.Finite, S.Public
local Read = O.Read
local MIN = math.min
local DUNGEON = S.BlizzardText("DUNGEON", "Dungeon")

local function ReadableTable(value)
    return Public(value) and type(value) == "table" and canaccesstable(value)
end

-- Gethe forever 733304dd and live ff5f9e75, QuestUtils.lua. The ID helper
-- creates or refreshes QuestCache entries that POIButton.lua reads while
-- building map pins. Pass the same public inputs to the icon selector.
function O.SetQuestIcon(entry, index, complete, frequency)
    local kind = C_QuestInfoSystem.GetQuestClassification(entry.id)
    if not Finite(kind) then return end
    if frequency == nil and index then
        local info = C_QuestLog.GetInfo(index)
        if not Public(info) then return end
        if info ~= nil then
            if not ReadableTable(info) or not Public(info.questID) or info.questID ~= entry.id then return end
            frequency = info.frequency
            if not Public(frequency) then return end
        end
    end
    local kinds = Enum.QuestClassification
    local asset, atlas = QuestUtil.GetQuestIconActive(complete, kind == kinds.Legendary, frequency or nil, kind == kinds.Recurring,
        kind == kinds.Campaign, kind == kinds.Calling, kind == kinds.Important, kind == kinds.Meta)
    if not Public(asset) or type(asset) ~= "string" or not Public(atlas) or type(atlas) ~= "boolean" then return end
    entry.questIcon, entry.questIconAtlas = asset, atlas
    return true
end

-- Blizzard's tracker uses the static flag on a fully populated QuestMixin.
-- Read an existing record without creating one from addon code.
function O.CachedAutoComplete(questID)
    local cache = QuestCache
    if not ReadableTable(cache) or not issecurevariable or not issecurevariable("QuestCache")
        or not issecurevariable(cache, "objects") then return end
    local objects = rawget(cache, "objects")
    if not ReadableTable(objects) then return end
    local row = rawget(objects, questID)
    if not ReadableTable(row) or not issecurevariable(row, "questID") or not issecurevariable(row, "hasQuestLogInfo")
        or not issecurevariable(row, "isAutoComplete") then return end
    local id, loaded = rawget(row, "questID"), rawget(row, "hasQuestLogInfo")
    if not Public(id) or id ~= questID or not Public(loaded) or loaded ~= true then return end
    local auto = rawget(row, "isAutoComplete")
    if Public(auto) and type(auto) == "boolean" then return auto end
end

-- Compare Blizzard's localized zone name with its localized quest-log heading.
-- Gethe live ff5f9e75a and forever 733304ddc, MapDocumentation.lua and
-- QuestLogDocumentation.lua (GetHeaderIndexForQuest takes a quest ID).
function O.QuestZoneTitle(mapID)
    if not Finite(mapID) or mapID <= 0 then return end
    local info = Read(C_Map.GetMapInfo, mapID)
    if ReadableTable(info) and Public(info.name) and type(info.name) == "string" and info.name ~= "" then return info.name end
end

function O.QuestLogHeader(list, id)
    local headers = list.questHeaders
    if headers and headers[id] ~= nil then return headers[id] or nil end
    local index = Read(C_QuestLog.GetHeaderIndexForQuest, id)
    local info = Finite(index) and index > 0 and Read(C_QuestLog.GetInfo, index)
    local title
    if ReadableTable(info) and Public(info.isHeader) and info.isHeader == true
        and Public(info.title) and type(info.title) == "string" and info.title ~= "" then
        title = info.title
    end
    if headers then headers[id] = title or false end
    return title
end

-- Keep the log order and native headings together. Zone can then look up
-- ordinary quests without opening categories or changing the watch list.
local function IndexLog(list, count)
    if not Finite(count) then return end
    local headers, ids = list.questHeaders or {}, list.logIDs or {}
    local frequencies = list.iconFrequencies
    for i = #ids, 1, -1 do ids[i] = nil end
    list.logIDs, list.logIndexed, list.questHeaders = ids, true, headers
    local header
    for index = 1, MIN(count, 512) do
        local info = Read(C_QuestLog.GetInfo, index)
        if not ReadableTable(info) or not Public(info.isHeader) then
            header = nil
        elseif info.isHeader then
            header = Public(info.title) and type(info.title) == "string" and info.title ~= "" and info.title or nil
        elseif Finite(info.questID) and info.questID > 0 then
            headers[info.questID] = header
            -- A missing frequency is valid. Reserve nil for quests outside this snapshot.
            if frequencies and Public(info.frequency) then frequencies[info.questID] = info.frequency or false end
            if Public(info.isHidden) and not info.isHidden and Public(info.isTask) and not info.isTask then
                ids[#ids + 1] = info.questID
            end
        end
    end
end

local function ZoneLogIDs(list)
    if not list.logIndexed then IndexLog(list, C_QuestLog.GetNumQuestLogEntries()) end
    if list.logIndexed then return list.logIDs end
end

function O.HasZoneCandidates(list)
    local ids = ZoneLogIDs(list)
    return ids and #ids > 0
end

-- One set per quest snapshot. A quest's primary map and log heading can
-- both be elsewhere while the player has an objective on this map.
local function IndexZonePoints(list, zone)
    if not zone or list.pointZone == zone then return end
    list.pointZone = zone
    local ids = list.zonePoints
    if ids then for id in pairs(ids) do ids[id] = nil end end
    local inside = IsInInstance()
    if not Public(inside) or inside ~= false then return end
    local points = Read(C_QuestLog.GetQuestsOnMap, zone)
    if not ReadableTable(points) then return end
    ids = ids or {}
    list.zonePoints = ids
    for i = 1, #points do
        local point = points[i]
        if ReadableTable(point) and Finite(point.questID) and Finite(point.x) and Finite(point.y) then
            -- Adjacent zones can have pins drawn on the edge of this map.
            local area = C_Map.GetMapInfoAtPosition and Read(C_Map.GetMapInfoAtPosition, zone, point.x, point.y)
            if not C_Map.GetMapInfoAtPosition or (ReadableTable(area) and Finite(area.mapID) and O.QuestZoneMap(area.mapID) == zone) then
                ids[point.questID] = true
            end
        end
    end
end

-- A first click on Zone extends the existing snapshot. Do not query
-- objectives again for watches, pins, or quests outside the current zone.
function O.AppendZoneQuests(self, seen, add, zoneGroup)
    local list, c = self.sources.quests, self.config
    if not list or list.scannedZone then return end
    local zone = O.QuestZoneMap(Read(C_Map.GetBestMapForUnit, "player"))
    if not zone then return end
    list.scannedZone = zone
    IndexZonePoints(list, zone)
    local ids = ZoneLogIDs(list)
    if not ids or #ids == 0 then return end
    local name = O.QuestZoneTitle(zone)
    for id in pairs(seen) do seen[id] = nil end
    local first = list.count + 1
    for i = 1, list.count do seen[list[i].id] = true end
    -- A waiting pop-up already shows its quest.
    local popUps = self.popUps
    for i = 1, popUps and popUps.count or 0 do seen[popUps[i].id] = true end
    local now = GetTime()
    for i = 1, #ids do
        local id = ids[i]
        if not seen[id] then
            seen[id] = true
            if (name and O.QuestLogHeader(list, id) == name) or zoneGroup(id, zone, list) == "localQuests" then
                add(list, c, id, false, true)
            end
        end
    end
    if list.count < first then return end
    list.hasZoneExtras = true
    for i = first, list.count do
        local entry = list[i]
        entry.timerEnd = Finite(entry.timeLeft) and entry.timeLeft > 0 and now + entry.timeLeft or nil
    end
    O.PrepareQuests(self, list, c, first)
    O.SortQuestGroups(list, c)
end

-- Snapshots keep the quest log's actual headers. A collapsed section can omit
-- its quests, so those entries can fall back to the quest's own map.
function O.ReadQuestLog(list, c)
    list.scannedZone, list.hasZoneExtras, list.pointZone = nil, nil, nil
    IndexZonePoints(list, list.zone)
    list.logUsage, list.namedSections, list.sectionByName, list.logIndexed = nil, nil, nil, nil
    local headers = list.questHeaders
    if headers then for id in pairs(headers) do headers[id] = nil end end
    local frequencies = c.questIconStyle == 3 and (list.iconFrequencies or {}) or nil
    if frequencies then for id in pairs(frequencies) do frequencies[id] = nil end end
    list.iconFrequencies = frequencies
    if not (c.groupQuestsByHeader or c.showQuestLogCount) then return end
    local count, accepted = C_QuestLog.GetNumQuestLogEntries()
    if c.showQuestLogCount then
        -- The total quota also covers hidden quests and world quests.
        local limit = Read(C_QuestLog.GetMaxNumQuestsCanAccept)
        if Finite(accepted) and Finite(limit) and limit > 0 then
            list.logUsage = ("%d/%d"):format(accepted, limit)
        end
    end
    if not c.groupQuestsByHeader then return end
    list.localZone = c.questCurrentZoneFirst and O.QuestZoneMap(Read(C_Map.GetBestMapForUnit, "player")) or nil
    list.localZoneName = O.QuestZoneTitle(list.localZone)
    IndexZonePoints(list, list.localZone)
    list.namedSections, list.sectionByName = {}, {}
    IndexLog(list, count)
end

local function Header(list, id)
    return O.QuestLogHeader(list, id) or O.QuestZoneTitle(Read(GetQuestUiMapID, id, true))
end

local function DifficultyColor(level)
    local color = Read(GetQuestDifficultyColor, level)
    if type(color) ~= "table" or not Finite(color.r) or not Finite(color.g) or not Finite(color.b) then return end
    local floor = math.floor
    return ("|cff%02x%02x%02x"):format(floor(color.r * 255 + .5), floor(color.g * 255 + .5), floor(color.b * 255 + .5))
end

local function AddToSection(list, entry, level)
    local header = Header(list, entry.id)
    if not header or header == "" then return end
    local section = list.sectionByName[header]
    if not section then
        local key = "questLog:" .. header
        section = { key = key, rowKey = "section:" .. key, title = header, entries = {},
            level = math.huge, ordinal = #list.namedSections + 1, localZone = false }
        list.sectionByName[header] = section
        list.namedSections[#list.namedSections + 1] = section
    end
    if Finite(level) and level > 0 and level < section.level then section.level = level end
    if list.localZone and not section.localZone then
        section.localZone = header == list.localZoneName
            or (list.zonePoints and list.zonePoints[entry.id] == true)
            or O.QuestZoneMap(Read(GetQuestUiMapID, entry.id, true)) == list.localZone
    end
    entry.questHeader = header
    section.entries[#section.entries + 1] = entry
end

-- A complete list can keep its rows across subzone changes while the player,
-- focused quest and individual quest groups still match. Incomplete reads
-- retry on every zone event so newly public objectives reappear.
function O.QuestGroupsChanged(self, PlayerZone, ZoneGroup)
    local list = self.sources.quests
    if not list or not list.known then return true end
    if (list.scannedZone or self.questView == "zone" and self.config.quickViews)
        and O.QuestZoneMap(Read(C_Map.GetBestMapForUnit, "player")) ~= list.scannedZone then return true end
    local zone = PlayerZone(self.config)
    if self.config.groupQuestsByHeader and self.config.questCurrentZoneFirst
        and O.QuestZoneMap(Read(C_Map.GetBestMapForUnit, "player")) ~= list.localZone then return true end
    if zone ~= list.zone or Read(C_SuperTrack.GetSuperTrackedQuestID) ~= list.focus then return true end
    if not zone then return false end
    for i = 1, list.count do
        local entry = list[i]
        local group = entry.group
        if group ~= "focused" and not (self.config.groupReadyQuests and group == "complete") then
            local collected = (group == "localQuests" or group == "otherQuests") and group or nil
            if ZoneGroup(entry.id, zone, list) ~= collected then return true end
        end
    end
    return false
end

function O.ApplyQuestLog(list, entry, c)
    local id = entry.id
    local readLevel = c.showQuestLevel or c.questDifficultyColor or c.groupQuestsByHeader and c.questZoneSort == 3
    local level = readLevel and Read(C_QuestLog.GetQuestDifficultyLevel, id)
    if c.groupQuestsByHeader and (entry.tracked or entry.zoneOnly) and not (c.groupReadyQuests and entry.group == "complete") then
        AddToSection(list, entry, level)
    end
    if c.showQuestLevel or c.questDifficultyColor then
        if Finite(level) and level > 0 then
            local label = c.showQuestLevel and ("[%d] %s"):format(level, entry.title) or entry.title
            local color = c.questDifficultyColor and DifficultyColor(level)
            entry.questLabel = color and (color .. label .. "|r") or label
        end
    end
    if c.showDungeonBadge then
        local tag = Read(C_QuestLog.GetQuestTagInfo, id)
        if type(tag) == "table" and Finite(tag.tagID) and tag.tagID == Enum.QuestTag.Dungeon then
            entry.dungeonBadge = DUNGEON
        end
    end
end

function O.PaintQuestBadge(self, row, item, inset)
    local badge = row.questBadge
    if not item.dungeonBadge then
        if badge then badge:Hide() end
        return inset
    end
    if not badge then
        badge = S.CreateFontString(row, nil, "OVERLAY")
        badge:SetJustifyH("RIGHT")
        row.questBadge = badge
    end
    S.SetStyledFont(badge, self.font, math.max(9, self.config.objectiveSize - 1), P.NS.HUDTextArgs(self.config))
    badge:SetText(item.dungeonBadge)
    badge:SetTextColor(unpack(self.mutedRGB))
    badge:ClearAllPoints()
    badge:SetPoint("RIGHT", row, "RIGHT", -inset, 0)
    badge:Show()
    local width = badge:GetStringWidth()
    return inset + (Finite(width) and width or 40) + 6
end

local OBJECTIVE_ICONS = {
    monster = "|TInterface\\Icons\\INV_Sword_04:12:12|t ",
    item = "|TInterface\\Icons\\INV_Misc_Bag_08:12:12|t ",
}

function O.IconQuestProgress(kind, text)
    local icon = OBJECTIVE_ICONS[kind]
    return icon and icon .. text or text
end

function O.PaintQuestProgress(self, row, item, inset, size)
    local label = row.questProgress
    if not item.progressText then
        if label then label:Hide() end
        return inset
    end
    if not label then
        label = S.CreateFontString(row, nil, "OVERLAY")
        label:SetJustifyH("RIGHT")
        row.questProgress = label
    end
    if row.progressTextRevision ~= self.textRevision then
        S.SetStyledFont(label, self.font, size, P.NS.HUDTextArgs(self.config))
        row.progressTextRevision = self.textRevision
    end
    label:SetText(item.progressText)
    label:SetTextColor(unpack(item.done and self.completeRGB or self.textRGB))
    label:ClearAllPoints()
    label:SetPoint("RIGHT", row, "RIGHT", -inset, 0)
    label:Show()
    local width = label:GetStringWidth()
    return inset + (Finite(width) and width or 40) + 8
end
