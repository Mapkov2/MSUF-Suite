local _, P = ...
local NS, S = P.NS, P.Suite
if not NS.Client.isForever then return end
local Data, Pins, Labels, Locations = P.ForeverMapData, P.ForeverMapPins, P.ForeverMapLabels, P.ForeverMapLocations
local Layer = P.ForeverMapLayer
local M = { mapNames = {}, areaNames = {}, titles = {}, rects = {} }
local Flights = {}
local hookedMap, refreshQueued, mapContext
local FLIGHT, FIRST_TRANSPORT, LAST_TRANSPORT, ROAD, APPROACH, ENTRANCE = 1, 2, 4, 6, 7, 8
local KIND_TEXT = { "Flight point", "Boat", "Zeppelin", "Skycutter", [APPROACH] = "Dungeon approach" }
local IN_COMBAT = { inCombat = true }
local ABANDON_QUESTION = "forever-map-abandon-marked"

local function MapName(mapID)
    local name = M.mapNames[mapID]
    if name == nil then
        local info = C_Map.GetMapInfo(mapID)
        name = S.Public(info) and type(info) == "table" and canaccesstable(info) and S.PublicText(info.name) or false
        M.mapNames[mapID] = name
    end
    return name
end

local function AreaName(areaID)
    local name = M.areaNames[areaID]
    if name == nil then
        name = areaID > 0 and S.PublicText(C_Map.GetAreaInfo(areaID)) or false
        M.areaNames[areaID] = name
    end
    return name
end

local function Title(record)
    local title = M.titles[record]
    if title then return title end
    local kind = record[4]
    local targets = record.destinations
    local destination = targets and MapName(targets[1])
    local transport = kind >= FIRST_TRANSPORT and kind <= LAST_TRANSPORT
    local place = transport and MapName(record[1]) or AreaName(record[5]) or MapName(record[1])
    place = place or S.Text("Travel marker")
    if kind == ROAD then
        title = S.Text("Road to %s"):format(destination or place)
    elseif destination then
        title = S.Text("%s to %s"):format(S.Text(KIND_TEXT[kind]), destination)
    else
        title = S.Text("%s: %s"):format(S.Text(KIND_TEXT[kind]), place)
    end
    if targets and #targets > 1 then
        record.tooltipLines = {}
        for i = 2, #targets do
            local target = MapName(targets[i])
            if target then
                local line = kind == ROAD and S.Text("Road to %s"):format(target)
                    or S.Text("%s to %s"):format(S.Text(KIND_TEXT[kind]), target)
                record.tooltipLines[#record.tooltipLines + 1] = line
            end
        end
    end
    M.titles[record] = title
    return title
end

local function Project(record, shownMap, mapType)
    if record[1] == shownMap then return record[2], record[3] end
    if mapType == Enum.UIMapType.Zone and (shownMap < 1453 or shownMap > 1458) then return end
    local rect = M.rects[record[1]]
    if rect == nil then
        local left, right, top, bottom = C_Map.GetMapRectOnMap(record[1], shownMap)
        if S.Finite(left) and S.Finite(right) and S.Finite(top) and S.Finite(bottom)
            and right > left and bottom > top then
            rect = { left, right - left, top, bottom - top }
        else
            rect = false
        end
        M.rects[record[1]] = rect
    end
    if not rect then return end
    local x, y = rect[1] + record[2] * rect[2], rect[3] + record[3] * rect[4]
    if x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

local function Wanted(record, mapType, faction)
    local kind, config = record[4], M.config
    if config.onlyOwnFaction and record[6] ~= 3 and record[6] ~= faction then return false end
    if kind == FLIGHT then return not Flights.active and config.flightPoints and mapType == Enum.UIMapType.Zone end
    if kind == ROAD then return config.zoneRoutes and mapType == Enum.UIMapType.Zone end
    if kind == APPROACH then return config.dungeonEntrances end
    return config.transports
end

-- The map-level taxi flag does not say which nodes Blizzard actually renders.
local function VisibleTaxiNodes(map)
    local seen = {}
    for pin in map:EnumeratePinsByTemplate("FlightPointPinTemplate") do
        if S.Public(pin) and pin:IsShown() then
            local _, id = pin:GetSuperTrackData()
            if S.Finite(id) then seen[id] = true end
        end
    end
    return seen
end

local function AddClientFlights(owner, mapID, seen)
    local nodes = C_TaxiMap.GetTaxiNodesForMap(mapID)
    if not S.Public(nodes) or type(nodes) ~= "table" or not canaccesstable(nodes) then return end
    for i = 1, #nodes do
        local node = nodes[i]
        if S.Public(node) and type(node) == "table" and canaccesstable(node) then
            local id, position = node.nodeID, node.position
            if S.Finite(id) and not seen[id] and S.Public(position) and position then
                local x, y = position:GetXY()
                if S.Finite(x) and S.Finite(y) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                    local record = { mapID, x, y, FLIGHT, 0, 3, id }
                    local name = S.PublicText(node.name) or S.Text("Flight point")
                    Pins.Add(owner, record, x, y, name, FLIGHT)
                    seen[id] = true
                end
            end
        end
    end
end

local function AddAllFlights(map, mapID, mapType)
    if mapType ~= Enum.UIMapType.Zone and mapType ~= Enum.UIMapType.Continent then return end
    local owner = M.active and M or Flights
    local seen = VisibleTaxiNodes(map)
    AddClientFlights(owner, mapID, seen)
    for i = 1, #Data.pins do
        local record = Data.pins[i]
        local id = record[7]
        if record[4] == FLIGHT and not seen[id] then
            local x, y = Project(record, mapID, mapType)
            if x then
                Pins.Add(owner, record, x, y, Title(record), FLIGHT)
                seen[id] = true
            end
        end
    end
end

local function NativeEntrances(mapID)
    if not M.config.dungeonEntrances then return false end
    local entries = C_EncounterJournal.GetDungeonEntrancesForMap(mapID)
    if not S.Public(entries) or type(entries) ~= "table" or #entries == 0 then return false end
    -- Blizzard already paints these exact records when its map filter is on.
    if GetCVarBool("showDungeonEntrancesOnMap") then return true end
    for i = 1, #entries do
        local entry = entries[i]
        if S.Public(entry) and type(entry) == "table" and canaccesstable(entry) then
            local position = entry.position
            local name = S.PublicText(entry.name)
            if S.Public(position) and position and name then
                local x, y = position:GetXY()
                if S.Finite(x) and S.Finite(y) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                    local record = { mapID, x, y }
                    Pins.Add(M, record, x, y, name, ENTRANCE)
                end
            end
        end
    end
    return true
end

local function AddWorldMarkers(mapID, mapType)
    local factionName = S.PublicText(UnitFactionGroup("player"))
    local faction = factionName == "Alliance" and 1 or factionName == "Horde" and 2 or 3
    local entrances = NativeEntrances(mapID)
    local nativeFlights = C_TaxiMap.ShouldMapShowTaxiNodes(mapID)
    nativeFlights = S.Public(nativeFlights) and nativeFlights == true
    M.records = M.records or Locations.Build(Data.pins)
    for i = 1, #M.records do
        local record = M.records[i]
        local nativeFlight = record[4] == FLIGHT and nativeFlights and (record[6] == 3 or record[6] == faction)
        if Wanted(record, mapType, faction) and not (record[4] == APPROACH and entrances)
            and not nativeFlight then
            local x, y = Project(record, mapID, mapType)
            if x then Pins.Add(M, record, x, y, Title(record), record[4]) end
        end
    end
end

local function RefreshVisible()
    refreshQueued = false
    local map = M.map
    if not mapContext or not map or not map:IsShown() then return end
    Pins.Release()
    local mapID = map:GetMapID()
    local info = S.Finite(mapID) and C_Map.GetMapInfo(mapID)
    if not S.Public(info) or type(info) ~= "table" or not canaccesstable(info) then return end
    local mapType = info.mapType
    if not S.Finite(mapType) then return end
    if M.projectedMap ~= mapID then
        M.projectedMap = mapID
        wipe(M.rects)
    end
    if Flights.active then AddAllFlights(map, mapID, mapType) end
    if M.active then
        AddWorldMarkers(mapID, mapType)
        Labels.Attach(M)
        P.ForeverMapReveal.Refresh(map, M.config, mapID)
    end
    Pins.Layout(map)
end

-- Blizzard iterates its providers inside the protected quest-pin refresh.
-- Paint after that pass in Suite's own callback and keep its tables untouched.
local function QueueRefresh(map)
    if not mapContext or map ~= M.map or refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0, RefreshVisible)
end

local function MapEvent(_, event, name)
    if event == "CVAR_UPDATE" and (not S.Public(name)
        or name ~= "showDungeonEntrancesOnMap" and name ~= "showdungeonentrancesonmap") then return end
    if event == "PLAYER_LEVEL_CHANGED" then Labels.Refresh(M) else QueueRefresh(M.map) end
end

local FILTERS = {
    { "flightPoints", "Show flight points" },
    { "transports", "Show boats, zeppelins and skycutters" },
    { "dungeonEntrances", "Show dungeon entrances and approaches" },
    { "zoneRoutes", "Show roads to nearby zones" },
    { "unexplored", "Show unexplored areas" },
}

local function FilterMenu(owner)
    if not M.active or NS.InCombat() then return end
    S.ContextMenu(owner, function(_, root)
        for i = 1, #FILTERS do
            local key, label = FILTERS[i][1], FILTERS[i][2]
            root:CreateCheckbox(S.Text(label), function() return M.config[key] == true end, function()
                if M.active and M.map and M.map:IsShown() and not NS.InCombat() then
                    S.Set("foreverWorldMap", key, not M.config[key])
                end
            end)
        end
    end)
end

local function CanAbandonMarkedQuest(questID)
    if not S.Finite(questID) or questID <= 0 then return false end
    local watchType = C_QuestLog.GetQuestWatchType(questID)
    if not S.Finite(watchType) then return false end
    local canAbandon = C_QuestLog.CanAbandonQuest(questID)
    local disabled = C_QuestLog.IsQuestDisabledForSession(questID)
    return S.Public(canAbandon) and canAbandon == true and S.Public(disabled) and disabled == false
end

local function QuestLogOpen()
    return M.active and M.map and M.map:IsShown() and not NS.InCombat()
        and M.map.QuestLog and M.map.QuestLog:IsShown()
end

local function CanAbandonFromMap()
    return QuestLogOpen() and not StaticPopup_Visible("ABANDON_QUEST")
        and not StaticPopup_Visible("ABANDON_QUEST_WITH_ITEMS")
end

local function AbandonMarkedQuests(questIDs)
    if not CanAbandonFromMap() then return end
    local selectedQuest = C_QuestLog.GetSelectedQuest()
    if not S.Finite(selectedQuest) then selectedQuest = nil end
    for _, questID in ipairs(questIDs) do
        if CanAbandonMarkedQuest(questID) then
            C_QuestLog.SetSelectedQuest(questID)
            C_QuestLog.SetAbandonQuest()
            local abandonQuest = C_QuestLog.GetAbandonQuest()
            if S.Finite(abandonQuest) and abandonQuest == questID then
                C_QuestLog.AbandonQuest()
                if questID == selectedQuest then selectedQuest = nil end
            end
        end
    end
    if selectedQuest then C_QuestLog.SetSelectedQuest(selectedQuest) end
end

local function ConfirmAbandonMarkedQuests()
    if not CanAbandonFromMap() then return end
    local count = C_QuestLog.GetNumQuestWatches()
    if not S.Finite(count) then return end
    -- The quest-log checkmarks are watch states, including rows hidden by search or collapsed headers.
    local questIDs = {}
    for index = 1, count do
        local questID = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
        if CanAbandonMarkedQuest(questID) then questIDs[#questIDs + 1] = questID end
    end
    if #questIDs == 0 then
        NS.Print(S.Text("No marked quests can be abandoned."))
        return
    end
    S.Confirm(ABANDON_QUESTION, {
        text = S.Text("Abandon marked quests (%d)? This may remove related quest items."),
        text_arg1 = #questIDs,
        acceptText = ABANDON_QUEST,
        cancelText = CANCEL,
        showAlert = true,
        callback = function() AbandonMarkedQuests(questIDs) end,
    })
end

local function UpdateAbandonButton()
    if not M.abandon then return end
    local shown = QuestLogOpen() == true
    M.abandon:SetShown(shown)
    if not shown then S.HideQuestion(ABANDON_QUESTION) end
end

local function ShowMapButtons(map, event)
    if NS.InCombat(event) or not map.BorderFrame then return end
    local border = map.BorderFrame
    if not M.filters then
        -- Leatrix Maps hides the border's children, so the spacer beside it owns both buttons.
        local button = S.CreateFrame("Button", nil, map.TitleCanvasSpacerFrame, "UIPanelButtonTemplate")
        button:SetFrameStrata("HIGH")
        button:SetTextToFit(S.Text("Map filters"))
        button:SetScript("OnClick", FilterMenu)
        M.filters = button

        local abandon = S.CreateFrame("Button", nil, map.TitleCanvasSpacerFrame, "UIPanelButtonTemplate")
        abandon:SetFrameStrata("HIGH")
        abandon:SetPoint("TOPRIGHT", button, "TOPLEFT", -4, 0)
        abandon:SetTextToFit(S.Text("Abandon all marked quests"))
        abandon:SetScript("OnClick", ConfirmAbandonMarkedQuests)
        M.abandon = abandon
    end
    -- The title drag strip sits 15 levels above the border or its NineSlice.
    local borderLevel = border:GetFrameLevel()
    local sliceLevel = border.NineSlice and border.NineSlice:GetFrameLevel()
    local titleLevel = border.TitleContainer:GetFrameLevel()
    local level = math.max(S.Finite(borderLevel) and borderLevel or 0,
        S.Finite(sliceLevel) and sliceLevel or 0, S.Finite(titleLevel) and titleLevel or 0) + 16
    M.filters:SetFrameLevel(level)
    M.abandon:SetFrameLevel(level)
    -- Stay above the quest pane and clear the native and Suite window controls.
    -- Mapster's options button ends 167 from the edge at the same height.
    local mapster = NS.Safety.Read(NS.Safety.Field(_G, "MapsterOptionsButton"), "IsVisible") == true
    M.filters:SetPoint("TOPRIGHT", border, "TOPRIGHT", mapster and -171 or -84, -1)
    M.filters:Show()
    UpdateAbandonButton()
end

local function HideMapButtons()
    if not M.filters then return end
    S.CloseOwnedContextMenu(M.filters)
    S.HideQuestion(ABANDON_QUESTION)
    M.filters:Hide()
    M.abandon:Hide()
end

local function ButtonCombat(_, event)
    if event == "PLAYER_REGEN_ENABLED" and M.map:IsShown() then
        ShowMapButtons(M.map, event)
    else
        HideMapButtons()
    end
end

local function MapShown(map)
    if not mapContext or map ~= M.map then return end
    mapContext:Event("TAXI_NODE_STATUS_CHANGED", MapEvent, IN_COMBAT)
    if M.active then
        ShowMapButtons(map)
        mapContext:Event("PLAYER_REGEN_DISABLED", ButtonCombat, IN_COMBAT)
        mapContext:Event("PLAYER_REGEN_ENABLED", ButtonCombat, IN_COMBAT)
        mapContext:Event("PLAYER_LEVEL_CHANGED", MapEvent, IN_COMBAT)
        mapContext:Event("CVAR_UPDATE", MapEvent, IN_COMBAT)
        Layer.Sync(M)
    end
    QueueRefresh(map)
end

local function MapHidden(map)
    if not mapContext or map ~= M.map then return end
    mapContext:RemoveEvent("PLAYER_REGEN_DISABLED")
    mapContext:RemoveEvent("PLAYER_REGEN_ENABLED")
    HideMapButtons()
    mapContext:RemoveEvent("TAXI_NODE_STATUS_CHANGED")
    mapContext:RemoveEvent("PLAYER_LEVEL_CHANGED")
    mapContext:RemoveEvent("CVAR_UPDATE")
    Layer.Stop(M)
    Pins.Release()
    P.ForeverMapReveal.Hide()
    if M.label then M.label:Hide() end
end

local function LayoutChanged(map)
    if map == M.map then Pins.Layout(map) end
end

local function GamepadCursorChanged(map)
    if map == M.map then Pins.UpdateGamepadCursor(map) end
end

local function GamepadClicked(map)
    if map == M.map and S.GamepadUI() then Pins.ClickHovered() end
end

local function ObserveMap(map)
    if hookedMap == map then return end
    hookedMap = map
    map:HookScript("OnShow", MapShown)
    map:HookScript("OnHide", MapHidden)
    if map.QuestLog then
        map.QuestLog:HookScript("OnShow", UpdateAbandonButton)
        map.QuestLog:HookScript("OnHide", UpdateAbandonButton)
    end
    hooksecurefunc(map, "RefreshAllDataProviders", QueueRefresh)
    hooksecurefunc(map, "OnMapChanged", QueueRefresh)
    hooksecurefunc(map, "OnCanvasSizeChanged", LayoutChanged)
    hooksecurefunc(map, "OnCanvasScaleChanged", LayoutChanged)
    hooksecurefunc(map, "SetGlobalPinScale", LayoutChanged)
    hooksecurefunc(map, "UpdateGamepadCursor", GamepadCursorChanged)
    hooksecurefunc(map, "ClickHoveredPins", GamepadClicked)
end

local function Attach()
    -- Blizzard_WorldMap loads its native canvas before ADDON_LOADED.
    if M.map or not mapContext or not NS.Client.IsAddOnLoaded("Blizzard_WorldMap") then return end
    M.map = WorldMapFrame
    ObserveMap(M.map)
    mapContext:RemoveEvent("ADDON_LOADED")
    if M.map:IsShown() then MapShown(M.map) end
end

local function MapLoaded(_, _, addon)
    if addon == "Blizzard_WorldMap" then Attach() end
end

-- Both switches share one pin pool. Let the active module own the map events
-- so its context can release them normally when the profile changes.
local function SyncMap()
    local context = M.active and M.context or Flights.active and Flights.context or nil
    if context ~= mapContext then
        if M.map then MapHidden(M.map) end
        if mapContext then mapContext:RemoveEvent("ADDON_LOADED") end
        M.map, M.labelRaw, mapContext = nil, nil, context
    end
    if not context then return end
    Attach()
    if M.map then QueueRefresh(M.map) else context:Event("ADDON_LOADED", MapLoaded, IN_COMBAT) end
end

function M:Refresh()
    SyncMap()
    if not self.map then return end
    self.labelRaw = nil
    Layer.Sync(self)
    if not self.config.zoneLevels and self.label then self.label:Hide() end
end

M.Enable, M.Disable = SyncMap, SyncMap
Flights.Enable, Flights.Refresh, Flights.Disable = SyncMap, SyncMap, SyncMap
S.Install("foreverWorldMap", M)
S.Install("foreverFlightPoints", Flights)
