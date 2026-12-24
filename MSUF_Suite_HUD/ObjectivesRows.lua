local _, P = ...
local O, S = P.Objectives, P.Suite

-- Reused display records for the objective tracker.
local function FlatSlot(flat, index, kind)
    local item = flat[index]
    if not item then
        item = {}
        flat[index] = item
        return item
    end
    -- A regular row writes all its fields on reuse. The preview and kind changes clear the old fields.
    if kind and item.kind == kind then return item end
    item.key, item.kind, item.group, item.text, item.height = nil, nil, nil, nil, nil
    item.collapsed, item.menuTitle, item.tracked, item.itemIcon, item.itemLink = nil, nil, nil, nil, nil
    item.progressText = nil
    item.findGroup, item.questGroupSearch, item.dungeonBadge = nil, nil, nil
    item.questIcon, item.questIconAtlas = nil, nil
    item.focusPinned, item.canPin = nil, nil
    item.scenarioHeaderSetID = nil
    item.timerEnd, item.hasLines, item.collapseKey = nil, nil, nil
    item.questID, item.achievementID, item.scenarioID = nil, nil, nil
    item.recipeID, item.isRecraft, item.recipeSearch = nil, nil, nil
    item.contentID, item.contentType = nil, nil
    item.done, item.percent = nil, nil
    return item
end

-- The groups whose entries are not quests: their ids are no quest ids.
local NOT_QUEST_GROUPS = {
    achievements = true, scenario = true, recipes = true,
    travelersLog = true, endeavors = true, collectibles = true, zone = true,
}

-- The groups a watched quest moves between (focus, zone, ready to turn in). Its fold stays with the quest.
local WATCHED_QUEST_GROUPS = {
    quests = true, focused = true, campaign = true, important = true,
    complete = true, localQuests = true, otherQuests = true,
}

-- Older profiles saved the fold of a watched quest under its group.
function O.MergeQuestFolds(folds)
    local moved = {}
    for key, folded in pairs(folds) do
        local group, id = tostring(key):match("^(%a+)(:%d+)$")
        if group ~= "quests" and WATCHED_QUEST_GROUPS[group] then
            folds[key], moved["quests" .. id] = nil, folded
        end
    end
    for key, folded in pairs(moved) do folds[key] = folded end
end

-- Ignore another character's folds. Prune only an entry that disappeared
-- from this character's list since the previous render of this profile.
function O.PruneFolds(self)
    local live, quests = self.liveEntries, self.sources.quests
    for key in pairs(self.collapsedEntries) do
        if live[key] == false then
            if quests and not quests.known and type(key) == "string" and key:sub(1, 7) == "quests:" then
                live[key] = true
            else
                self.collapsedEntries[key] = nil
            end
        end
    end
end

-- Row keys are cached per entry so an unchanged tracker builds no strings.
local function EntryCollapseKey(entry, group)
    if entry.keyGroup ~= group or entry.keyID ~= entry.id then
        entry.keyGroup, entry.keyID = group, entry.id
        entry.base = group .. ":" .. tostring(entry.id)
        entry.collapseKey = WATCHED_QUEST_GROUPS[group] and "quests:" .. entry.id or entry.base
        entry.entryKey = "entry:" .. entry.base
        local lineKeys = entry.lineKeys or {}
        for j = #lineKeys, 1, -1 do lineKeys[j] = nil end
        entry.lineKeys = lineKeys
    end
    return entry.collapseKey
end

local function ProjectSection(section, group, c, collapsedGroups, groups, sectionKeys, zone)
    local groupKey = zone and zone.key or group
    local focusPinned = groupKey == "questFocus" or nil
    section.key, section.kind, section.group = zone and zone.rowKey or sectionKeys[group], "section", group
    section.collapseKey, section.collapsed = groupKey, collapsedGroups[groupKey] == true
    if focusPinned then section.collapsed = zone.compact end
    section.text = zone and zone.title or groups[group][1]
    section.recipeSearch = group == "recipes" and O.RecipeSearchAction() ~= nil
    local compact = c.compactQuestRows
    section.height = math.max(compact and 18 or 23, (c.sectionSize or 14) + (compact and 6 or 12))
    if c.illustratedGroupHeadings then section.height = math.max(26, section.height) end
    return focusPinned
end

local function AddFlat(flat, index, group, items, c, collapsedGroups, collapsedEntries, groups, sectionKeys, closingKey, zone)
    if #items == 0 then return index end
    index = index + 1
    local section = FlatSlot(flat, index, "section")
    local focusPinned = ProjectSection(section, group, c, collapsedGroups, groups, sectionKeys, zone)
    local compact = c.compactQuestRows
    if section.collapsed and not focusPinned then
        if c.collapsedProgress then O.GroupProgress(section, items) end
        return index
    end
    local entryHeight = math.max(compact and 23 or 32, (c.entrySize or 15) + (compact and 8 or 19))
    local objectiveSize = c.objectiveSize or 13
    local objectiveHeight = compact and math.max(16, objectiveSize + 5) or math.max(24, objectiveSize + 13)
    local progressHeight = math.max(28, objectiveSize + 17)
    for i = 1, #items do
        local entry = items[i]
        local group = zone and entry.group or group
        local collapseKey = EntryCollapseKey(entry, group)
        local questID = not NOT_QUEST_GROUPS[group] and entry.id > 0 and entry.id or nil
        local achievementID = group == "achievements" and entry.id or nil
        local scenarioID = group == "scenario" and entry.scenarioID or nil
        local lines = entry.lines
        index = index + 1
        local item = flat[index]
        if not item or item.kind ~= "entry" then item = FlatSlot(flat, index) end
        item.key, item.kind, item.group = entry.entryKey, "entry", group
        item.focusPinned, item.canPin = focusPinned, entry.standardQuest
        item.text, item.height = entry.questLabel or entry.title, entryHeight
        item.dungeonBadge = entry.dungeonBadge
        item.menuTitle, item.tracked = entry.title, entry.tracked
        item.itemIcon, item.itemLink, item.timerEnd = entry.itemIcon, entry.itemLink, entry.timerEnd
        item.questIcon, item.questIconAtlas = entry.questIcon, entry.questIconAtlas
        item.scenarioHeaderSetID = entry.scenarioHeaderSetID
        item.findGroup, item.questGroupSearch = entry.findGroup, entry.questGroupSearch
        local collapsed = collapsedEntries[collapseKey] == true and collapseKey ~= closingKey
        item.hasLines, item.collapsed, item.collapseKey = lines.count > 0, collapsed, collapseKey
        -- A quest reused for another quest already has all non-quest action IDs cleared.
        if not questID or not item.questID then
            item.achievementID, item.scenarioID = achievementID, scenarioID
            item.recipeID, item.isRecraft = entry.recipeID, entry.isRecraft
            item.contentID, item.contentType = entry.contentID, entry.contentType
        end
        item.questID = questID
        if not collapsed then
            local lineKeys = entry.lineKeys
            for j = 1, lines.count do
                local line = lines[j]
                local key = lineKeys[j]
                if not key then
                    key = "line:" .. entry.base .. ":" .. j
                    lineKeys[j] = key
                end
                index = index + 1
                item = flat[index]
                if not item or item.kind ~= "line" then item = FlatSlot(flat, index) end
                item.key, item.kind, item.group = key, "line", group
                item.text, item.done, item.percent, item.progressText = line.text, line.done, line.percent, line.progressText
                item.menuTitle, item.tracked = entry.title, entry.tracked
                if not questID or not item.questID then
                    item.achievementID, item.scenarioID = achievementID, scenarioID
                    item.recipeID, item.isRecraft = entry.recipeID, entry.isRecraft
                    item.contentID, item.contentType = entry.contentID, entry.contentType
                end
                item.questID = questID
                item.height = line.percent and progressHeight or objectiveHeight
            end
        end
    end
    return index
end

-- The quest pop-ups (ObjectivesContent.lua) come first and without a heading, so
-- that no fold and no view hides a quest that only this row opens. Only the
-- combat focus leaves them out: their click has to wait for its end as well.
local function AddPopUps(flat, popUps, c)
    local compact, index = c.compactQuestRows, 0
    for i = 1, popUps.count do
        local entry = popUps[i]
        EntryCollapseKey(entry, "popUp")
        local item = FlatSlot(flat, index + 1)
        item.key, item.kind, item.text = entry.entryKey, "entry", entry.title
        item.height = math.max(compact and 23 or 32, (c.entrySize or 15) + (compact and 8 or 19))
        local line = FlatSlot(flat, index + 2)
        line.key, line.kind, line.text, line.done = entry.base, "line", entry.lines[1].text, true
        line.height = math.max(compact and 16 or 24, (c.objectiveSize or 13) + (compact and 5 or 13))
        for row = index + 1, index + 2 do
            item = flat[row]
            item.group, item.menuTitle = entry.group, entry.title
            item.contentID, item.contentType = entry.contentID, entry.contentType
        end
        index = index + 2
    end
    return index
end

local function SameItem(a, b, ignoreDeadline)
    if not b or a.key ~= b.key or a.kind ~= b.kind or a.group ~= b.group
        or a.text ~= b.text or a.height ~= b.height then return false end
    if a.kind == "section" then return a.collapsed == b.collapsed and a.recipeSearch == b.recipeSearch end
    if a.tracked ~= b.tracked or a.menuTitle ~= b.menuTitle or a.questID ~= b.questID then return false end
    if a.achievementID ~= b.achievementID or a.recipeID ~= b.recipeID or a.isRecraft ~= b.isRecraft
        or a.contentID ~= b.contentID or a.contentType ~= b.contentType or a.scenarioID ~= b.scenarioID then return false end
    if a.kind == "line" then return a.done == b.done and a.percent == b.percent and a.progressText == b.progressText end
    return a.itemIcon == b.itemIcon and a.itemLink == b.itemLink
        and a.focusPinned == b.focusPinned and a.canPin == b.canPin
        and (a.timerEnd == b.timerEnd or (ignoreDeadline and a.timerEnd and b.timerEnd))
        and a.questIcon == b.questIcon and a.questIconAtlas == b.questIconAtlas
        and a.scenarioHeaderSetID == b.scenarioHeaderSetID
        and a.findGroup == b.findGroup and a.questGroupSearch == b.questGroupSearch and a.dungeonBadge == b.dungeonBadge
        and a.hasLines == b.hasLines and a.collapsed == b.collapsed and a.collapseKey == b.collapseKey
end

-- Projection uses just the rows already read for the watched quests.
local SHOW_ALL = S.Text("Show all objectives")
local SHOW_PINNED = S.Text("Show pinned quests only")
-- Project to scratch so clearing the option immediately restores the
-- original order. Pins, group order and the source snapshot never move.
local function RecentFirst(self, entries)
    local recent = self.recentQuests
    if not recent or not entries or #entries < 2 then return entries end
    local sorted = self.recentRows or {}
    self.recentRows = sorted
    local n = 0
    for i = 1, #entries do
        local entry = entries[i]
        sorted[entry.id] = entry
    end
    local output = self.recentOutput or {}
    self.recentOutput = output
    for i = 1, #recent do
        local entry = sorted[recent[i]]
        if entry then
            n = n + 1
            output[n] = entry
            sorted[entry.id] = nil
        end
    end
    for i = 1, #entries do
        local entry = entries[i]
        if sorted[entry.id] then
            n = n + 1
            output[n] = entry
            sorted[entry.id] = nil
        end
    end
    for i = #output, n + 1, -1 do output[i] = nil end
    return output
end

local function ProjectPins(self)
    local pins = self.questFocus
    if not pins or #pins == 0 then return end
    local descriptor = self.pinSection or { key = "questFocus", rowKey = "section:questFocus", entries = {} }
    self.pinSection = descriptor
    local entries, count = descriptor.entries, 0
    local list = self.sources.quests
    for _, id in ipairs(pins) do
        for i = 1, list and list.count or 0 do
            local entry = list[i]
            if entry.id == id then
                count = count + 1
                entries[count] = entry
                break
            end
        end
    end
    for i = #entries, count + 1, -1 do entries[i] = nil end
    if count == 0 then return end
    local compact = pins.compact == true
    -- Edit Mode still displays the full layout.
    if S.editMode then compact = false end
    descriptor.title, descriptor.compact = compact and SHOW_ALL or SHOW_PINNED, compact
    return compact, descriptor
end

local function SectionEntries(self, entries, mode)
    local remaining = self.unpinnedSection or {}
    self.unpinnedSection = remaining
    local count = 0
    for i = 1, #entries do
        local entry = entries[i]
        if not (self.questPinOrder and self.questPinOrder[entry.id]) and (not entry.zoneOnly or mode == "zone") then
            count = count + 1
            remaining[count] = entry
        end
    end
    for i = #remaining, count + 1, -1 do remaining[i] = nil end
    return remaining
end

-- The rows to show, in order, from the grouped entries (an Edit Mode preview
-- line while nothing is tracked). Returns the list, its length and the
-- number of entries.
function O.BuildFlat(self, c, grouped, closingKey, order, groups, sectionKeys)
    local flat, flatCount, totalEntries = self.flatWork or {}, 0, 0
    local questSource = self.sources.quests
    local named = questSource and questSource.namedSections
    local mode = O.ViewMode(self)
    local focus = mode ~= "dungeon" and O.CombatFocus(self, questSource, c)
    if focus then
        flatCount = AddFlat(flat, flatCount, "focused", focus, c, self.collapsedGroups,
            self.collapsedEntries, groups, sectionKeys, closingKey)
        for i = #flat, flatCount + 1, -1 do flat[i] = nil end
        return flat, flatCount, 1
    end
    local compact, pinnedRows = ProjectPins(self)
    local popUps = self.popUps
    if popUps then flatCount, totalEntries = AddPopUps(flat, popUps, c), popUps.count end
    if mode == "city" then
        for i = #flat, flatCount + 1, -1 do flat[i] = nil end
        return flat, flatCount, totalEntries
    end
    local pins = pinnedRows and pinnedRows.entries
    if mode and pins then pins = O.FilterRows(self, pins, mode) end
    local pinnedCount = pins and #pins or 0
    if pinnedCount > 0 then
        flatCount = AddFlat(flat, flatCount, "focused", pins, c, self.collapsedGroups,
            self.collapsedEntries, groups, sectionKeys, closingKey, pinnedRows)
        totalEntries = totalEntries + pinnedCount
        if compact and mode ~= "dungeon" then
            for i = #flat, flatCount + 1, -1 do flat[i] = nil end
            return flat, flatCount, totalEntries
        end
    end
    for i = 1, #order do
        local group = order[i]
        if named and group == "quests" then
            for _, section in ipairs(named) do
                local entries = section.entries
                if pinnedRows or questSource.hasZoneExtras and mode ~= "zone" then
                    entries = SectionEntries(self, entries, mode)
                end
                if mode then entries = O.FilterRows(self, entries, mode, group) end
                if c.questRecentFirst then entries = RecentFirst(self, entries) end
                flatCount = AddFlat(flat, flatCount, group, entries, c, self.collapsedGroups,
                    self.collapsedEntries, groups, sectionKeys, closingKey, section)
                totalEntries = totalEntries + #entries
            end
        end
        local entries = mode and O.FilterRows(self, grouped[group], mode, group) or grouped[group]
        if c.questRecentFirst and WATCHED_QUEST_GROUPS[group] then entries = RecentFirst(self, entries) end
        flatCount = AddFlat(flat, flatCount, group, entries, c, self.collapsedGroups,
            self.collapsedEntries, groups, sectionKeys, closingKey)
        totalEntries = totalEntries + #entries
    end
    if flatCount == 0 and S.editMode then
        flatCount = 1
        local preview = FlatSlot(flat, 1)
        preview.key, preview.kind, preview.group = "preview", "line", "quests"
        preview.text, preview.height = S.Text("Tracked objectives appear here"), 24
    end
    for i = #flat, flatCount + 1, -1 do flat[i] = nil end
    return flat, flatCount, totalEntries
end

function O.StyleRowText(self, text, size)
    if text.msufRowSize == size and text.msufRowFont == self.textRevision then return end
    text.msufRowSize, text.msufRowFont = size, self.textRevision
    S.SetStyledFont(text, self.font, size, unpack(self.rowFontArgs, 1, 5))
end

function O.AnchorRowWidget(widget, row, inset)
    if widget.msufRowInset == inset then return end
    widget.msufRowInset = inset
    widget:ClearAllPoints()
    widget:SetPoint("RIGHT", row, "RIGHT", -inset, 0)
end

function O.AnchorRow(self, row, width, y)
    local styleChanged = row.layoutRevision ~= self.textRevision
    if styleChanged or row.layoutY ~= y then
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
    end
    if styleChanged or row.layoutWidth ~= width then row:SetWidth(width) end
    row.layoutY, row.layoutWidth, row.layoutRevision = y, width, self.textRevision
end

function O.MeasureRowText(self, row, item, width, left, right)
    local textWidth = math.max(1, width - left - right - 2)
    local styleChanged = row.measureRevision ~= self.textRevision or row.measureSize ~= row.text.msufRowSize
    if styleChanged or row.measureLeft ~= left then
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT", left, 0)
    end
    -- An explicit width lets the height read measure the current wrap.
    if styleChanged or row.measureWidth ~= textWidth then row.text:SetWidth(textWidth) end
    if styleChanged or row.measureWidth ~= textWidth or row.measureText ~= item.text or not row.measureHeight then
        local height = row.text:GetStringHeight()
        row.measureHeight = S.Finite(height) and height > 0 and height + self.rowPadding or nil
        row.measureText, row.measureRevision = item.text, self.textRevision
        row.measureSize, row.measureWidth = row.text.msufRowSize, textWidth
    end
    row.measureLeft = left
    return math.max(item.height, row.measureHeight or 0)
end

O.FlatSlot, O.EntryCollapseKey, O.AddFlat, O.SameItem = FlatSlot, EntryCollapseKey, AddFlat, SameItem
