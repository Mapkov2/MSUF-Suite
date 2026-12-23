local _, P = ...
-- Sorting and user moves operate on headers from the existing quest snapshot.
local O, S, NS = P.Objectives, P.Suite, P.NS
local ALPHABET, LEVEL, CUSTOM = 2, 3, 4
local DEFAULT_GROUPS, CUSTOM_GROUPS = 1, 2
local PIN_LIMIT = 5
O.PIN_LIMIT = PIN_LIMIT

-- Character data keeps the pins when a layout profile or specialization changes.
function O.LoadQuestFocus(self)
    if self.questFocus then return end
    local data = S.CharacterData("objectives")
    if not data then return end
    local saved = type(data.questFocus) == "table" and data.questFocus or {}
    local pins, order = {}, {}
    for i = 1, PIN_LIMIT do
        local id = saved[i]
        if S.Finite(id) and id > 0 and id == math.floor(id) and not order[id] then
            pins[#pins + 1], order[id] = id, #pins + 1
        end
    end
    pins.compact = #pins > 0 and saved.compact == true or nil
    data.questFocus = pins
    self.questFocus, self.questPinOrder = pins, order
end

function O.RemoveQuestPin(self, id)
    local order = self.questPinOrder
    if not order or not S.Finite(id) or not order[id] then return false end
    local pins = self.questFocus
    table.remove(pins, order[id])
    order[id] = nil
    for i = 1, #pins do order[pins[i]] = i end
    if #pins == 0 then pins.compact = nil end
    return true
end

function O.QuestFocusEvent(self, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        self.questLogUpdated = nil
        O.LoadQuestFocus(self)
    elseif event == "QUEST_LOG_UPDATE" then
        self.questLogUpdated = true
    elseif event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then
        local id = ...
        if self.collapsedEntries and S.Finite(id) then self.collapsedEntries["quests:" .. id] = nil end
        O.RemoveQuestPin(self, id)
    end
end

-- Pins remain tracked by the Suite if Blizzard's watch list rotates them out.
-- A normal quest-log update confirms pins left behind while the tracker was off.
function O.CollectQuestPins(list, c, self, seen, add)
    local pins = self and self.questFocus
    if not pins or #pins == 0 then return end
    for i = #pins, 1, -1 do
        local id = pins[i]
        if not seen[id] then
            local onQuest = C_QuestLog.IsOnQuest(id)
            if S.Public(onQuest) then
                if onQuest == true then
                    add(list, c, id, false)
                elseif onQuest == false and self.questLogUpdated and not NS.InCombat() then
                    O.RemoveQuestPin(self, id)
                end
            end
        end
    end
end

function O.ToggleQuestPin(self, id)
    if not self.active or NS.InCombat() then return end
    local source = self.sources.quests
    if O.RemoveQuestPin(self, id) then
        -- A pinned quest outside Blizzard's watches was collected for its pin
        -- only. Collect again so that it leaves the list, or stays as a Zone entry.
        if source then
            for i = 1, source.count do
                local entry = source[i]
                if entry.id == id and not entry.tracked and not entry.zoneOnly then
                    self.dirty.quests = true
                    self.flushJob:Request()
                    return
                end
            end
        end
    else
        local pins = self.questFocus
        if not pins or #pins >= PIN_LIMIT or not source then return end
        for i = 1, source.count do
            if source[i].id == id then
                pins[#pins + 1], self.questPinOrder[id] = id, #pins + 1
                break
            end
        end
    end
    if self.config.smartQuestItem or source and source.hasZoneExtras then O.UpdateQuestItem(self) end
    O.Render(self)
end

function O.AddQuestPinAction(self, root, id)
    local pins = self.questFocus
    if not pins then return end
    local pinned = self.questPinOrder[id] ~= nil
    local action = root:CreateButton(pinned and S.Text("Unpin quest") or S.Text("Pin quest"),
        function() O.ToggleQuestPin(self, id) end)
    action:SetEnabled(pinned or #pins < PIN_LIMIT)
end

-- The tracker header provides the same actions when Gamepad UI delegates a
-- quest row's context menu to Blizzard.
function O.ShowQuestPinMenu(self, button)
    local source = self.sources.quests
    if NS.InCombat() or not self.questFocus or not source or source.count == 0 then return end
    S.ContextMenu(button, function(_, root)
        root:CreateTitle(S.Text("Quest focus"))
        for i = 1, source.count do
            local entry = source[i]
            O.AddQuestPinAction(self, root:CreateButton(entry.title), entry.id)
        end
    end)
end

local function CustomOrder(config)
    local names, positions = {}, {}
    for title in (config.questZoneOrder or ""):gmatch("[^\n]+") do
        if not positions[title] and #names < 40 then
            names[#names + 1] = title
            positions[title] = #names
        end
    end
    return names, positions
end

function O.SortQuestGroups(source, config)
    local sections, mode = source.namedSections, config.questZoneSort
    if not sections or #sections < 2 then return end
    if (not mode or mode == 1) and not config.questCurrentZoneFirst then return end
    local _, positions
    if mode == CUSTOM then _, positions = CustomOrder(config) end
    table.sort(sections, function(a, b)
        if config.questCurrentZoneFirst and a.localZone ~= b.localZone then return a.localZone end
        if mode == ALPHABET and a.title ~= b.title then
            local compare = strcmputf8i(a.title, b.title)
            if compare and compare ~= 0 then return compare < 0 end
            return a.title < b.title
        end
        if mode == LEVEL and a.level ~= b.level then return a.level < b.level end
        if positions then
            local first, second = positions[a.title] or 41, positions[b.title] or 41
            if first ~= second then return first < second end
        end
        return a.ordinal < b.ordinal
    end)
end

local function Move(self, picked, target)
    local source = self.sources.quests
    local sections = source and source.namedSections
    if not sections or NS.InCombat() or picked == target then return end
    local names, seen, at, to = {}, {}
    for index, section in ipairs(sections) do
        names[index], seen[section.title] = section.title, true
        if section.key == picked then at = index end
        if section.key == target then to = index end
    end
    if not at or not to then return end
    if self.config.questCurrentZoneFirst and sections[at].localZone ~= sections[to].localZone then return end
    table.insert(names, to, table.remove(names, at))
    local saved = CustomOrder(self.config)
    for _, title in ipairs(saved) do
        if not seen[title] and #names < 40 then names[#names + 1] = title end
    end
    S.SetMany("objectives", { questZoneSort = CUSTOM, questZoneOrder = table.concat(names, "\n") })
end

-- The group order in use (BuildFlat): the default order, or the saved one without unknown or doubled
-- groups and with the groups it lacks after it in default order (a profile from the other client, a
-- group added later). Rebuilt only when the mode or the saved text changed.
function O.GroupOrder(self, config, order)
    local text = config.trackerGroupSort == CUSTOM_GROUPS and config.trackerGroupOrder or ""
    if text == self.groupOrderText then return self.groupOrder end
    local open, names = {}, {}
    for _, group in ipairs(order) do open[group] = true end
    for group in text:gmatch("[^\n]+") do
        if open[group] then names[#names + 1], open[group] = group, nil end
    end
    for _, group in ipairs(order) do
        if open[group] then names[#names + 1] = group end
    end
    self.groupOrderText, self.groupOrder = text, names
    return names
end

-- Saves every group of the order in use, also those not shown now.
local function MoveGroup(self, picked, target)
    local order = self.groupOrder
    if not order or NS.InCombat() or picked == target then return end
    local names, at, to = {}
    for index, group in ipairs(order) do
        names[index] = group
        if group == picked then at = index end
        if group == target then to = index end
    end
    if not at or not to then return end
    table.insert(names, to, table.remove(names, at))
    S.SetMany("objectives", { trackerGroupSort = CUSTOM_GROUPS, trackerGroupOrder = table.concat(names, "\n") })
end

-- What a heading moves among: a zone heading the zones inside Quests, a group heading the groups. The
-- pinned-quests heading is neither. Rows and the drawn items carry the same fields.
local function Heading(button)
    local key = button.kind == "section" and button.collapseKey
    if not key then return end
    if key == button.group then return key, MoveGroup end
    if key:sub(1, 9) == "questLog:" then return key, Move end
end

local function AddMoves(self, root, move, key, earlier, later)
    if earlier then root:CreateButton(S.Text("Move group up"), function() move(self, key, earlier) end) end
    if later then root:CreateButton(S.Text("Move group down"), function() move(self, key, later) end) end
end

-- A group moves past the next group heading drawn; the scenario heading keeps its own entries above.
local function GroupMenu(self, button, group)
    local shown, at = {}, nil
    for _, item in ipairs(self.previousFlat or {}) do
        local key, move = Heading(item)
        if move == MoveGroup then
            shown[#shown + 1] = key
            if key == group then at = #shown end
        end
    end
    if not at then return false end
    local earlier, later = shown[at - 1], shown[at + 1]
    local custom = self.config.trackerGroupSort == CUSTOM_GROUPS
    if not earlier and not later and not custom then return false end
    local function Entries(root)
        AddMoves(self, root, MoveGroup, group, earlier, later)
        if custom then
            root:CreateButton(S.Text("Use default group order"), function() S.Set("objectives", "trackerGroupSort", DEFAULT_GROUPS) end)
        end
    end
    if group == "scenario" then
        O.ShowContextMenu(button, Entries)
    else
        S.ContextMenu(button, function(_, root) Entries(root) end)
    end
    return true
end

function O.QuestGroupMenu(self, button)
    local key, move = Heading(button)
    if not key or NS.InCombat() then return false end
    if move == MoveGroup then return GroupMenu(self, button, key) end
    local source = self.sources.quests
    local sections = source and source.namedSections
    if not sections or #sections < 2 then return false end
    for index, section in ipairs(sections) do
        if section.key == key then
            local earlier, later = sections[index - 1], sections[index + 1]
            if self.config.questCurrentZoneFirst then
                if earlier and earlier.localZone ~= section.localZone then earlier = nil end
                if later and later.localZone ~= section.localZone then later = nil end
            end
            if not earlier and not later then return false end
            S.ContextMenu(button, function(_, root)
                AddMoves(self, root, Move, key, earlier and earlier.key, later and later.key)
            end)
            return true
        end
    end
    return false
end

local function Start(self, button)
    if NS.InCombat() then return end
    self.dragHeading, self.dragMove = Heading(button)
end

-- Each move ignores a target outside its own list: a zone heading dropped on a group heading does nothing.
local function Stop(self)
    local key, move = self.dragHeading, self.dragMove
    self.dragHeading, self.dragMove = nil, nil
    if not key or NS.InCombat() then return end
    for _, row in pairs(self.rows) do
        local target = Heading(row)
        if target and row:IsVisible() and row:IsMouseOver() then
            move(self, key, target)
            return
        end
    end
end

function O.BindQuestGroupDrag(self, button)
    local enabled = Heading(button) ~= nil
    if enabled == (button.questDrag == true) then return end
    button.questDrag = enabled or nil
    if enabled then
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnDragStart", function(row) Start(self, row) end)
        button:SetScript("OnDragStop", function() Stop(self) end)
    else
        button:RegisterForDrag()
        button:SetScript("OnDragStart", nil)
        button:SetScript("OnDragStop", nil)
    end
end

function O.CombatFocus(self, source, config)
    if not config.focusQuestInCombat or not self.focusCombat or S.editMode or not source then return end
    local focus = source.focus
    if focus == nil then return end
    for i = 1, source.count do
        if source[i].id == focus then
            self.focusRows = self.focusRows or {}
            self.focusRows[1] = source[i]
            return self.focusRows
        end
    end
end
