local _, P = ...
local O, S, NS = P.Objectives, P.Suite, P.NS
local Public, Finite, Read = S.Public, S.Finite, O.Read
-- Blizzard hides its own tracker in Retail 12.2's Training Room: the encounter panel takes that place.
local trainingRoom = S.catalog.chamberControls
local cities = { [84]=true, [85]=true, [87]=true, [88]=true, [89]=true, [90]=true,
    [103]=true, [110]=true, [111]=true, [125]=true, [126]=true, [381]=true, [382]=true,
    [321]=true, [322]=true, [393]=true, [394]=true, [627]=true, [628]=true, [1161]=true,
    [1165]=true, [1670]=true, [1671]=true, [1672]=true, [1673]=true, [2112]=true, [2339]=true, [2393]=true,
    -- WoW Forever numbers its six capitals differently.
    [1453]=true, [1454]=true, [1455]=true, [1456]=true, [1457]=true, [1458]=true }

local function SetContext(self)
    local c = self.config
    local kind, city
    if c.hideInPvP or c.dungeonQuestsOnly or c.collapseInCity then
        local inside, instance = IsInInstance()
        if Public(inside) and inside == true and Public(instance) then kind = instance end
        if not kind and c.collapseInCity then
            local map = Read(C_Map.GetBestMapForUnit, "player")
            city = Finite(map) and cities[map] or nil
        end
    end
    if city ~= self.inCity then self.cityExpanded = nil end
    self.inCity = city
    self.inDungeon = c.dungeonQuestsOnly and kind == "party"
    self.contextHidden = c.hideInPvP and (kind == "pvp" or kind == "arena")
        or trainingRoom and Read(trainingRoom.isInTrainingRoom) == true
end

function O.ZoneContext(self)
    local list = self.sources.quests
    if self.config.collapseInCity then
        SetContext(self)
        self.layoutDirty = true
    end
    if list then list.playerZone, list.playerZoneName = nil, nil end
end

local function QuestZone(id)
    return O.QuestZoneMap(Read(GetQuestUiMapID, id, true))
end

function O.LocalQuest(list, entry)
    if entry.zoneID == nil then entry.zoneID = QuestZone(entry.id) or false end
    if list.playerZone == nil then
        list.playerZone = O.QuestZoneMap(Read(C_Map.GetBestMapForUnit, "player")) or false
    end
    if list.pointZone and list.pointZone == list.playerZone and list.zonePoints and list.zonePoints[entry.id] then return true end
    if not list.playerZone or not entry.zoneID then return nil end
    return list.playerZone == entry.zoneID
end

-- A delivery can be filed under the player's zone while pointing to an NPC
-- elsewhere. Keep both local objectives and quests filed here. A missing
-- quest marker alone does not put a foreign dungeon in the current zone.
local function InZone(list, entry)
    if O.LocalQuest(list, entry) or not list.playerZone then return true end
    if list.playerZoneName == nil then list.playerZoneName = O.QuestZoneTitle(list.playerZone) or false end
    if not list.playerZoneName then return false end
    if entry.logZone == nil then entry.logZone = O.QuestLogHeader(list, entry.id) or false end
    return entry.logZone == list.playerZoneName
end

local function Tag(id)
    local tag = Read(C_QuestLog.GetQuestTagInfo, id)
    if type(tag) == "table" and canaccesstable(tag) and Finite(tag.tagID) then
        return tag.tagID, S.PublicText(tag.tagName)
    end
end

local function Label(entry, name)
    local size = Read(C_QuestLog.GetSuggestedGroupSize, entry.id)
    if Finite(size) and size > 1 then
        name = (name or S.BlizzardText("GROUP", "Group")) .. " " .. size
    end
    local index = Read(C_QuestLog.GetLogIndexForQuestID, entry.id)
    local info = Finite(index) and index > 0 and Read(C_QuestLog.GetInfo, index)
    if type(info) == "table" and canaccesstable(info) and Finite(info.frequency) then
        if info.frequency == Enum.QuestFrequency.Daily then name = name or S.BlizzardText("DAILY", "Daily")
        elseif info.frequency == Enum.QuestFrequency.Weekly then name = name or S.BlizzardText("WEEKLY", "Weekly") end
    end
    if name and name ~= "" then
        entry.questLabel = "[" .. name .. "] " .. (entry.questLabel or entry.title)
        entry.dungeonBadge = nil
    end
end

function O.PrepareQuests(self, list, c, first)
    if not first then
        SetContext(self)
        list.playerZone, list.playerZoneName = nil, nil
    end
    local ready, turnIns = list.completedCount, list.readyCount
    local needTags = self.inDungeon or c.extendedTags
    for i = first or 1, list.count do
        local entry = list[i]
        entry.standardQuest, entry.zoneID, entry.dungeon, entry.logZone = true, nil, nil, nil
        if entry.complete and not entry.zoneOnly then
            ready = ready + 1
            if not entry.autoComplete then turnIns = turnIns + 1 end
        end
        if needTags then
            local id, name = Tag(entry.id)
            entry.dungeon = id ~= nil and (id == Enum.QuestTag.Dungeon or id == Enum.QuestTag.Heroic)
            if c.extendedTags then Label(entry, name) end
        end
    end
    list.readyCount, list.completedCount = turnIns, ready
end

-- A bounded recency list, independent of the pooled entry objects.
function O.NoteQuestActivity(self, id)
    if not Finite(id) or id <= 0 then return end
    local recent = self.recentQuests or {}
    self.recentQuests = recent
    if recent[1] == id then return end
    local pos = 1
    while pos < 40 and recent[pos] and recent[pos] ~= id do pos = pos + 1 end
    for i = pos, 2, -1 do recent[i] = recent[i - 1] end
    recent[1] = id
end

-- A watch update is narrow only when every other event in the batch agrees.
function O.QueueWatch(self, id)
    if not Finite(id) or id <= 0 or self.dirty.quests or self.dirty.world then return false end
    if self.watchID and self.watchID ~= id then self.watchID, self.watchEntry = nil, nil return false end
    local list = self.sources.quests
    if not list or not list.known then return false end
    for i = 1, list.count do
        if list[i].id == id and (list[i].tracked or list[i].zoneOnly) and not list[i].complete then
            self.watchID, self.watchEntry = id, list[i]
            self.flushJob:Request()
            return true
        end
    end
    return false
end

function O.FlushWatch(self)
    local id, entry = self.watchID, self.watchEntry
    self.watchID, self.watchEntry = nil, nil
    if not id then return end
    local dirty = self.dirty
    local previousLink = entry.itemLink
    if not dirty.quests and not dirty.world and not dirty.questZones and entry.id == id
        and O.RefreshProgress(entry, self.config) then
        if entry.itemLink ~= previousLink then return true end
        if previousLink then O.RefreshItems(self, nil, id) end
        return
    end
    dirty.quests, dirty.world = true, true
end

function O.ViewMode(self)
    if S.editMode then return end
    if self.inCity and not self.cityExpanded then return "city" end
    if self.inDungeon then return "dungeon" end
    if self.questFocus and self.questFocus.compact and #self.questFocus > 0 then return "pins" end
    if self.config.quickViews then return self.questView end
end

local function Accept(self, entry, mode)
    if entry.zoneOnly and mode ~= "zone" and not (self.questPinOrder and self.questPinOrder[entry.id]) then return false end
    if mode == "ready" then return entry.complete end
    if mode == "dungeon" then return entry.dungeon end
    if mode == "zone" then
        local list = self.sources.quests
        return list.focus == entry.id or self.questPinOrder and self.questPinOrder[entry.id]
            or entry.zoneOnly or InZone(list, entry)
    end
    return true
end

-- The scratch list is consumed by AddFlat before the next group is filtered.
function O.FilterRows(self, entries, mode, group)
    if not mode or #entries == 0 then return entries end
    if mode == "dungeon" and group == "scenario" then return entries end
    local result, n = self.viewRows or {}, 0
    self.viewRows = result
    for i = 1, #entries do
        local entry = entries[i]
        if entry.standardQuest and Accept(self, entry, mode) then
            n = n + 1
            result[n] = entry
        elseif mode == "zone" and not entry.standardQuest then
            n = n + 1
            result[n] = entry
        end
    end
    for i = #result, n + 1, -1 do result[i] = nil end
    return result
end

function O.GroupProgress(section, items)
    local complete, total = 0, 0
    for i = 1, #items do
        local entry = items[i]
        if entry.standardQuest then
            total = total + 1
            if entry.complete then complete = complete + 1 end
        else
            for j = 1, entry.lines.count do
                total = total + 1
                if entry.lines[j].done then complete = complete + 1 end
            end
        end
    end
    if total > 0 then section.text = section.text .. "  " .. complete .. "/" .. total end
end

local function Favorites(self)
    local data = S.CharacterData("objectives")
    if not data then return end
    if type(data.achievementFavorites) ~= "table" then data.achievementFavorites = {} end
    return data.achievementFavorites
end

function O.FavoriteAction(self, root, id)
    local favorites = Favorites(self)
    if not favorites then return end
    root:CreateButton(favorites[id] and S.Text("Remove favorite") or S.Text("Add favorite"), function()
        if not self.active or NS.InCombat() then return end
        favorites[id] = not favorites[id] or nil
        O.Render(self)
    end)
end

function O.SortFavorites(self, items)
    if not items or #items == 0 then return end
    local favorites = Favorites(self)
    if not favorites then return end
    local first = 1
    for i = 1, #items do
        local entry = items[i]
        entry.questLabel = nil
        if favorites[entry.id] then
            entry.questLabel = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:13|t " .. entry.title
            if i ~= first then table.remove(items, i) table.insert(items, first, entry) end
            first = first + 1
        end
    end
end

local function SelectView(self, mode)
    if NS.InCombat() or S.editMode then return end
    if self.inCity then self.cityExpanded = true end
    if self.questFocus then self.questFocus.compact = mode == "pins" or nil end
    self.questView = mode ~= "pins" and mode or nil
    if mode == "zone" then O.LoadZoneQuests(self) end
    if self.sources.quests and self.sources.quests.hasZoneExtras then O.UpdateQuestItem(self) end
    self.scroll:SetVerticalScroll(0)
    self.layoutDirty = true
    O.Render(self)
end
O.SelectView = SelectView

local function HideTip(button)
    NS.Safety.HideOwnedTooltip(button)
end

local function ControlTip(button)
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText(button.tip)
    GameTooltip:Show()
end

local function PinClick(button)
    local self = O.M
    if NS.InCombat() or S.editMode then return end
    HideTip(button)
    if not self.questPinOrder[button.questID] and #self.questFocus >= O.PIN_LIMIT then
        O.ShowQuestPinMenu(self, button)
        return
    end
    O.ToggleQuestPin(self, button.questID)
end

function O.PaintPin(self, row, item, inset)
    local button = row.pinButton
    if not self.config.quickViews or not item.canPin or not self.questFocus then
        if button then button:Hide() end
        return inset
    end
    if not button then
        button = S.CreateFrame("Button", nil, row)
        button:SetSize(18, 19)
        local star = S.CreateTexture(button, nil, "ARTWORK")
        star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
        star:SetSize(14, 14)
        star:SetPoint("CENTER")
        button.star = star
        button:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
        button:SetScript("OnEnter", ControlTip)
        button:SetScript("OnLeave", HideTip)
        button:SetScript("OnHide", HideTip)
        button:SetScript("OnClick", PinClick)
        row.pinButton = button
    end
    button.questID = item.questID
    button.tip = item.focusPinned and S.Text("Unpin quest") or S.Text("Pin quest")
    button.star:SetVertexColor(1, 1, 1, item.focusPinned and 1 or .35)
    O.AnchorRowWidget(button, row, inset)
    button:Show()
    return inset + 20
end

local function NewControl(self, bar, action, tip)
    local button = S.CreateFrame("Button", nil, bar)
    button:SetHeight(22)
    if tip then
        button.tip = tip
        button:SetScript("OnEnter", ControlTip)
    end
    button:SetScript("OnLeave", HideTip)
    button:SetScript("OnHide", HideTip)
    local label = S.CreateFontString(button, nil, "OVERLAY")
    label:SetPoint("LEFT", 1, 0)
    label:SetPoint("RIGHT", -1, 0)
    label:SetWordWrap(false)
    button.label = label
    local fill = S.CreateTexture(button, nil, "BACKGROUND")
    fill:SetAllPoints(button)
    fill:SetColorTexture(.28, .44, .64, .3)
    button.fill = fill
    button:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    button:SetScript("OnClick", function()
        if not NS.InCombat() then HideTip(button) action(self, button) end
    end)
    return button
end

local function CreateBar(self)
    local bar = S.CreateFrame("Frame", nil, self.host)
    bar:SetHeight(24)
    bar:SetFrameLevel(self.headerClick:GetFrameLevel() + 2)
    bar.all = NewControl(self, bar, function(m) SelectView(m) end, S.Text("Show all objectives"))
    bar.zone = NewControl(self, bar, function(m) SelectView(m, "zone") end, S.Text("Current zone"))
    bar.pins = NewControl(self, bar, function(m, button)
        if m.questFocus and #m.questFocus > 0 then SelectView(m, "pins")
        else O.ShowQuestPinMenu(m, button) end
    end, S.Text("Show pinned quests only"))
    bar.ready = NewControl(self, bar, function(m) SelectView(m, "ready") end, S.Text("Ready to turn in"))
    bar.route = NewControl(self, bar, O.ToggleRoute)
    bar.route:SetScript("OnEnter", function(button) O.RouteTip(self, button) end)
    local icon = S.CreateTexture(bar.route, nil, "ARTWORK")
    icon:SetPoint("CENTER")
    bar.route.icon = icon
    self.viewBar = bar
    return bar
end

local function RouteIcon(button, running)
    local icon = button.icon
    if running then
        icon:SetSize(10, 10)
        -- The arrow's tint stays on the texture and would color the square too.
        icon:SetVertexColor(1, 1, 1)
        icon:SetColorTexture(1, .52, .35, 1)
    else
        icon:SetSize(18, 18)
        icon:SetTexture("Interface\\Minimap\\MinimapArrow")
        icon:SetVertexColor(.65, 1, .8)
    end
end

local function Tab(self, button, text, active, left, width, size)
    button:ClearAllPoints()
    button:SetPoint("LEFT", left, 0)
    button:SetWidth(width)
    button.fill:SetShown(active == true)
    O.StyleRowText(self, button.label, size)
    button.label:SetText(text)
    local length = button.label:GetStringWidth()
    if Finite(length) and length > width - 3 then
        O.StyleRowText(self, button.label, math.max(9, math.floor(size * (width - 3) / length)))
    end
    if active then button.label:SetTextColor(1, .84, .44)
    else button.label:SetTextColor(unpack(self.textRGB)) end
    button:Show()
end

function O.UpdateViewBar(self, special)
    local mode, c = O.ViewMode(self), self.config
    local tabs = c.quickViews or mode == "city"
    local shown = not special and (tabs or self.journeyStep or self.routeIDs) and mode ~= "dungeon"
        and not (self.focusCombat and c.focusQuestInCombat and not S.editMode)
    local bar = self.viewBar
    if not shown then
        if bar then bar:Hide() end
        return 0
    end
    bar = bar or CreateBar(self)
    local list = self.sources.quests
    local ready = list and (list.completedCount or list.readyCount) or 0
    local route = list and list.readyCount > 0 or false
    local running = O.RouteActive(self)
    route = running or route
    local extra = self.journeyStep and tabs and mode ~= "city" and 20 or 0
    if bar.hasRoute == route and bar.mode == mode and bar.step == self.journeyStep
        and bar.readyCount == ready and bar.running == running and bar.revision == self.textRevision
        and bar.width == c.width then bar:Show() return 25 + extra end
    bar.mode, bar.readyCount, bar.running, bar.revision, bar.width = mode, ready, running, self.textRevision, c.width
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", 8, c.showHeader ~= false and -math.max(32, c.titleSize + 15) or -2)
    bar:Show()
    local width = c.width - 16
    bar:SetWidth(width)
    bar.hasRoute = route
    local city = mode == "city"
    local size = (tabs or running) and math.min(13, c.sectionSize or 13)
    local unit = (width - (route and 28 or 0)) / 4.45
    if tabs then
        Tab(self, bar.all, city and S.Text("Show all objectives") or S.Text("All"), mode == nil, 0, city and width or unit, size)
    else
        bar.all:Hide()
    end
    if tabs and not city then
        Tab(self, bar.zone, S.Text("Zone"), mode == "zone", unit, unit, size)
        Tab(self, bar.pins, S.Text("Pins"), mode == "pins", unit * 2, unit, size)
        Tab(self, bar.ready, S.Text("Ready") .. " " .. ready, mode == "ready", unit * 3, unit * 1.45, size)
    else
        bar.zone:Hide() bar.pins:Hide() bar.ready:Hide()
    end
    if not city and (tabs and route or self.routeIDs) then
        Tab(self, bar.route, "", running, width - 28, 28, size)
        RouteIcon(bar.route, running)
    else
        bar.route:Hide()
    end
    bar.step = self.journeyStep
    if self.journeyStep and not city then
        if not bar.stepLabel then
            local line = S.CreateFontString(bar, nil, "OVERLAY")
            line:SetWordWrap(false)
            line:SetTextColor(.62, .85, 1)
            bar.stepLabel = line
        end
        local anchor = tabs and "BOTTOM" or "TOP"
        bar.stepLabel:ClearAllPoints()
        bar.stepLabel:SetPoint("TOPLEFT", bar, anchor .. "LEFT", 0, -3)
        bar.stepLabel:SetPoint("TOPRIGHT", bar, anchor .. "RIGHT", not tabs and self.routeIDs and -30 or 0, -3)
        O.StyleRowText(self, bar.stepLabel, 12)
        bar.stepLabel:SetText(self.journeyStep)
        bar.stepLabel:Show()
    elseif bar.stepLabel then bar.stepLabel:Hide() end
    return 25 + extra
end
