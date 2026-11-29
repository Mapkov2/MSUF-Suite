local _, P = ...
local O, S = P.Objectives, P.Suite
local Finite, Public = S.Finite, S.Public
local Read = O.Read
local MIN = math.min
local DUNGEON = S.BlizzardText("DUNGEON", "Dungeon")

-- Blizzard's tracker uses the static flag on a fully populated QuestMixin.
-- Read an existing record without creating one from addon code.
local function ReadableTable(value)
    return Public(value) and type(value) == "table" and canaccesstable(value)
end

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

-- Snapshots keep the quest log's actual headers. A collapsed section can omit
-- its quests, so those entries can fall back to the quest's own map.
function O.ReadQuestLog(list, c)
    list.logUsage, list.namedSections, list.sectionByName = nil, nil, nil
    local headers = list.questHeaders
    if headers then for id in pairs(headers) do headers[id] = nil end end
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
    list.namedSections, list.sectionByName = {}, {}
    if not Finite(count) then return end
    headers = headers or {}
    list.questHeaders = headers
    local header
    for index = 1, MIN(count, 512) do
        local info = Read(C_QuestLog.GetInfo, index)
        if type(info) == "table" then
            if Public(info.isHeader) and info.isHeader then
                header = Public(info.title) and type(info.title) == "string" and info.title or nil
            elseif Finite(info.questID) and info.questID > 0 then
                headers[info.questID] = header
            end
        end
    end
end

local function Header(list, id)
    local header = list.questHeaders and list.questHeaders[id]
    if header then return header end
    local mapID = Read(GetQuestUiMapID, id, true)
    if not Finite(mapID) or mapID <= 0 then return end
    local info = Read(C_Map.GetMapInfo, mapID)
    if type(info) == "table" and Public(info.name) and type(info.name) == "string" then return info.name end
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
        section.localZone = O.QuestZoneMap(Read(GetQuestUiMapID, entry.id, true)) == list.localZone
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
            if ZoneGroup(entry.id, zone) ~= collected then return true end
        end
    end
    return false
end

function O.ApplyQuestLog(list, entry, c)
    local id = entry.id
    local readLevel = c.showQuestLevel or c.questDifficultyColor or c.groupQuestsByHeader and c.questZoneSort == 3
    local level = readLevel and Read(C_QuestLog.GetQuestDifficultyLevel, id)
    if c.groupQuestsByHeader and entry.tracked and not (c.groupReadyQuests and entry.group == "complete") then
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
