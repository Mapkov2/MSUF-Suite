local _, P = ...
local NS, S = P.NS, P.Suite
local O = P.Objectives
local M, SOURCES = O.M, O.SOURCES
local Create, Render, CollectDirty = O.Create, O.Render, O.CollectDirty
local MythicPlus, Raid = S.MythicPlus, S.Raid
local Public, Finite = S.Public, S.Finite
local Dispatch = S.Dispatch
local ID = "objectives"
local IN_COMBAT = { inCombat = true }

-- The objective tracker module: events, the refresh flow and the lifecycle
-- (see ObjectivesData.lua for how the files fit together).

local SyncWorkEvents

------------------------------------------------------------------ refresh flow
local function Flush(self)
    self.flushJob:Clear()
    if not self.active or self.pausedForRaidCombat or self.mplusActive or self.raidActive then return end
    local itemChanged = self.watchID and O.FlushWatch(self)
    local quests = self.dirty.quests
    local items = quests or self.dirty.world or self.dirty.bonus or self.dirty.questZones or itemChanged
    CollectDirty(self)
    if quests then O.UpdateTravel(self) end
    if items then O.UpdateQuestItem(self) end
    Render(self)
end

-- Events in one frame share a single flush (self.flushJob).
local function Request(self, key)
    if self.pausedForRaidCombat or self.raidActive then return end
    self.dirty[key] = true
    self.flushJob:Request()
end

-- Native scenario headers can change height when their currencies or effects
-- change. Coalesce that layout change with the existing scenario refresh.
function O.RequestScenarioLayout()
    if M.active then
        M.layoutDirty = true
        Request(M, "scenario")
    end
end

local function MarkAllDirty(self)
    for i = 1, #SOURCES do self.dirty[SOURCES[i]] = true end
end

-- The flush and the countdown tick already due are dropped.
local function CancelPending(self)
    O.StopQuestMotion(self)
    self.watchID, self.watchEntry = nil, nil
    self.flushJob:Cancel()
    self.countdownJob:Cancel()
    self.recipeItemsPending, self.recipeItemsNeeded = nil, nil
end

local function StopMythicPlus(self)
    if not self.mplusActive then return false end
    MythicPlus.Stop(self)
    self.previousFlat = nil
    MarkAllDirty(self)
    SyncWorkEvents(self)
    return true
end

local function StopRaid(self)
    if not self.raidActive then return false end
    Raid.Stop(self)
    self.retheme = true
    self.previousFlat = nil
    MarkAllDirty(self)
    SyncWorkEvents(self)
    return true
end

local function ShowRaid(self)
    if not Raid or not Raid.Detect(self) then return false end
    if self.raidActive then
        local difficulty = self.raid and self.raid.difficultyName
        Raid.Show(self)
        if difficulty ~= self.raid.difficultyName then Render(self) end
        return true
    end
    for _, row in pairs(self.rows) do
        row:Hide()
        row.timerEnd = nil
        if row.timer then row.timer:Hide() end
    end
    CancelPending(self)
    self.timedRows, self.previousFlat = nil, nil
    self.retheme = true
    Raid.Show(self)
    SyncWorkEvents(self)
    self.scroll:SetVerticalScroll(0)
    Render(self)
    return true
end

local function StartMythicPlus(self, mapID)
    if self.mplusActive and self.mplus and self.mplus.mapID == mapID and not self.mplus.completed then
        return false
    end
    for _, row in pairs(self.rows) do
        row:Hide()
        row.timerEnd = nil
        if row.timer then row.timer:Hide() end
    end
    CancelPending(self)
    self.timedRows = nil
    self.previousFlat = nil
    self.retheme = true
    MythicPlus.Start(self, mapID)
    SyncWorkEvents(self)
    self.scroll:SetVerticalScroll(0)
    Render(self)
    return true
end

-- Which sources an event can change. Quest log updates also carry world
-- quest and bonus objective progress, like in Blizzard's own tracker.
local EVENT_SOURCES = {
    TRACKED_RECIPE_UPDATE = { "recipes" },
    BAG_UPDATE_DELAYED = { "recipes" },
    CURRENCY_DISPLAY_UPDATE = { "recipes" },
    SCENARIO_UPDATE = { "scenarioBonus", "scenario" },
    SCENARIO_CRITERIA_UPDATE = { "scenarioBonus", "scenario" },
    UPDATE_ALL_UI_WIDGETS = { "scenario" },
    ACTIVE_DELVE_DATA_UPDATE = { "scenario" },
    TRACKED_ACHIEVEMENT_UPDATE = { "achievements" },
    CRITERIA_UPDATE = { "achievements" },
    ACHIEVEMENT_EARNED = { "achievements" },
    ZONE_CHANGED = { "world", "bonus" },
    ZONE_CHANGED_INDOORS = { "world", "bonus" },
    -- The waypoint line of a super-tracked collectible follows it.
    SUPER_TRACKING_CHANGED = { "quests", "collectibles" },
    QUEST_POI_UPDATE = { "quests" },
    QUEST_AUTOCOMPLETE = { "quests" },
    QUEST_WATCH_UPDATE = { "quests", "world" },
    QUEST_WATCH_LIST_CHANGED = { "quests", "world" },
    SCENARIO_BONUS_VISIBILITY_UPDATE = { "scenarioBonus", "bonus", "scenario" },
    SCENARIO_POI_UPDATE = {},
    CHALLENGE_MODE_DEATH_COUNT_UPDATED = {},
}
local QUEST_LOG_SOURCES = { "quests", "world", "bonus" }

local function MythicPlusEvent(self, event)
    if event == "CHALLENGE_MODE_DEATH_COUNT_UPDATED" then
        MythicPlus.UpdateDeaths(self)
    elseif event == "SCENARIO_UPDATE" or event == "SCENARIO_CRITERIA_UPDATE" or event == "SCENARIO_POI_UPDATE" then
        MythicPlus.UpdateObjectives(self)
    end
end

local UpdateRaidCombatPause
local function EncounterEvent(self, event, ...)
    if event == "ENCOUNTER_START" then
        self.encounterActive = true
        UpdateRaidCombatPause(self)
        if self.pausedForRaidCombat then return end
        local encounterID, encounterName, difficultyID = ...
        if ShowRaid(self) and Raid.Start(self, encounterID, encounterName, difficultyID) then
            Render(self)
        end
        return
    elseif event == "ENCOUNTER_END" then
        self.encounterActive = false
        UpdateRaidCombatPause(self)
        if self.pausedForRaidCombat then return end
        if self.raidActive then
            Raid.End(self, ...)
            Render(self)
        end
    end
end

local function RecipeItemLoaded(self, itemID, success)
    if Public(success) and Finite(itemID)
        and self.recipeItemsPending and self.recipeItemsPending[itemID] ~= nil then
        if success == true then
            self.recipeItemsPending[itemID] = nil
            Request(self, "recipes")
        elseif success == false then
            self.recipeItemsPending[itemID] = false
        end
    end
end

local ACHIEVEMENT_SOURCES, COLLECTIBLE_SOURCES = { "achievements" }, { "collectibles" }

-- CONTENT_TRACKING_UPDATE names the trackable type: achievements and the
-- Adventure Guide's collectibles are separate sources, as in Blizzard's
-- Achievement and Adventure modules.
local function ContentTrackingSources(trackableType)
    if Public(trackableType) and trackableType == Enum.ContentTrackingType.Achievement then
        return ACHIEVEMENT_SOURCES
    end
    return COLLECTIBLE_SOURCES
end

-- The scenario's widgets update on their own events; the zone widgets
-- follow Blizzard's module (NativeWidgetsChanged).
local function WidgetEvent(self, widget)
    if Public(widget) and type(widget) == "table" and Finite(widget.widgetSetID)
        and (widget.widgetSetID == self.scenarioWidgetSetID or widget.widgetSetID == self.scenarioTopWidgetSetID) then
        Request(self, "scenario")
    end
end

local function RequestEventSources(self, event, ...)
    if self.config.questRecentFirst and (event == "QUEST_WATCH_UPDATE" or event == "QUEST_ACCEPTED") then
        O.NoteQuestActivity(self, ...)
    end
    if event == "QUEST_WATCH_UPDATE" and O.QueueWatch(self, ...) then return end
    if event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        O.ZoneContext(self)
        local list = self.sources.quests
        if self.config.groupQuestsByZone or self.config.questCurrentZoneFirst or self.questView == "zone" or list and list.scannedZone then
            Request(self, "questZones")
        end
    end
    if event == "UPDATE_UI_WIDGET" then
        WidgetEvent(self, ...)
        return
    end
    local sources = event == "CONTENT_TRACKING_UPDATE" and ContentTrackingSources(...)
        or EVENT_SOURCES[event] or QUEST_LOG_SOURCES
    for i = 1, #sources do Request(self, sources[i]) end
end

local function ScaleChanged(self)
    self.retheme = true
    if not self.pausedForRaidCombat then Render(self) end
end

local function Event(self, event, ...)
    if event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
        self.flushJob:Request()
        return
    end
    O.QuestFocusEvent(self, event, ...)
    O.NoteTravel(self, event, ...)
    if event == "ENCOUNTER_START" or event == "ENCOUNTER_END" then
        EncounterEvent(self, event, ...)
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        self.encounterActive = nil
        if UpdateRaidCombatPause(self) then return end
    elseif self.pausedForRaidCombat then
        return
    end
    -- Noted even while a key or raid view replaces the list: the next pass
    -- over the collectibles stops tracking the item.
    if O.COLLECTED_EVENTS[event] then O.NoteCollected(event, ...) end
    if event == "CHALLENGE_MODE_COMPLETED" or event == "CHALLENGE_MODE_COMPLETED_REWARDS" then
        if self.mplusActive then
            MythicPlus.Complete(self)
            Render(self)
        end
        return
    elseif event == "CHALLENGE_MODE_RESET" then
        if StopMythicPlus(self) then Flush(self) end
        return
    elseif event == "CHALLENGE_MODE_START" or event == "WORLD_STATE_TIMER_START" or event == "WORLD_STATE_TIMER_STOP" then
        local mapID = MythicPlus and MythicPlus.Detect(self)
        if mapID then
            StopRaid(self)
            StartMythicPlus(self, mapID)
        end
        if self.mplusActive then MythicPlus.Tick(self) end
        return
    end
    local newArea = event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA"
    if newArea then
        self:SuppressNative()
        local mapID = MythicPlus and MythicPlus.Detect(self)
        if mapID then
            StopRaid(self)
            StartMythicPlus(self, mapID)
        elseif Raid and Raid.Detect(self) then
            StopMythicPlus(self)
            ShowRaid(self)
        else
            local stoppedKey, stoppedRaid = StopMythicPlus(self), StopRaid(self)
            if stoppedKey or stoppedRaid then
                Flush(self)
                return
            end
        end
    end
    if self.raidActive then return end
    if self.mplusActive then
        MythicPlusEvent(self, event)
        return
    end
    if event == "ITEM_DATA_LOAD_RESULT" then
        RecipeItemLoaded(self, ...)
        return
    end
    if newArea then
        for i = 1, #SOURCES do Request(self, SOURCES[i]) end
        return
    end
    RequestEventSources(self, event, ...)
end

------------------------------------------------------------------ lifecycle
-- Blizzard's tracker is a right-managed Edit Mode frame. A SetParent or Hide
-- from here would run its OnHide (ManagedFrameMixin.OnHide, then
-- RemoveManagedFrame and the right container's Layout, which also places the
-- protected boss and arena frames) inside this addon's call and taint that
-- layout (Blizzard_ManagedFrameSystem/Shared/ManagedFrameSystem.lua). Its
-- SetScale is Blizzard code as well: EditModeSystemMixin replaces it with
-- SetScaleOverride, which re-anchors the tracker with its offsets times the
-- old scale over the new one and runs ManageFramePositions, and an Edit Mode
-- save (BreakFrameSnap) stores offsets divided by the scale
-- (Blizzard_EditMode/Shared/EditModeSystemTemplates.lua). So the tracker
-- itself only loses its alpha and its mouse. Its children (the header, the
-- modules and the Edit Mode selection) take the mouse themselves; each gets
-- a scale so small that it keeps no hit area. They are plain frames, so
-- their SetScale runs no Blizzard code, and the tracker keeps its own place
-- as the last frame of the right column (layoutIndex 50). The modules join
-- the tracker at login (ObjectiveTrackerManager:Init) through AddModule,
-- which a hook follows. The container sets the alpha back to 1 when the UI
-- is shown again; the scales stay. The context restores all of them on
-- disable.
local NATIVE_HIDDEN_SCALE = .001

local function SuppressNativeChildren(context, ...)
    for i = 1, select("#", ...) do
        local child = select(i, ...)
        if Public(child) then context:Scale(child, NATIVE_HIDDEN_SCALE) end
    end
end

local function NativeModuleAdded()
    if M.active then M:SuppressNative() end
end

-- WoW Forever's gamepad Quests shortcut gives the gamepad's focus to
-- Blizzard's tracker while it is shown (GamepadShortcutsActionBarMixin:
-- SetUpDpadTop, Blizzard_GamepadActionBars/TargetActionBars/
-- ShortcutsActionBar.lua: FrameControlsManager:FrameShown), and here it stays
-- shown, only transparent (above). While the frame controls manager focuses
-- it (ObjectiveTrackerFrameMixin:FocusGamepad and :UnfocusGamepad, which
-- FrameControlsManager.lua's FocusFrame and UnfocusFocusedFrame call; only
-- Forever's tracker has them), its alpha, mouse and children's scales come
-- back, so the player sees what the pad selects and opens. Restoring works
-- in combat; the suppression returns once the focus leaves (after combat,
-- where its writes wait). Leaving the Gamepad UI drops the focus without
-- UnfocusGamepad (GamepadFrameControlsManagerMixin:UninitializeGamepad,
-- FrameControlsManager.lua, never calls it), so the reveal also ends when
-- the Gamepad UI is off: on INPUT_DEVICE_INTERFACE_TRANSITION and at every
-- suppression.
local function RestoreNative(native)
    M.nativeSuppressed = nil
    local context = M.context
    context:HideControl(native, false)
    for _, child in ipairs({ native:GetChildren() }) do
        if Public(child) then context:RestoreProperty(child, "SetScale") end
    end
end

local function NativeFocused(native)
    if not M.active or M.nativeRevealed or M.usingNative then return end
    M.nativeRevealed = true
    if M.raidActive then M.host:Hide() end
    RestoreNative(native)
end

local function NativeUnfocused()
    if not M.nativeRevealed then return end
    M.nativeRevealed = nil
    if M.active then M:SuppressNative() end
end

-- Blizzard's widget block lays its container out one frame after the widget
-- events, then marks its module dirty (WidgetsLayout,
-- Blizzard_ObjectiveTrackerUIWidgetContainer.lua): only then does the
-- container say whether any widgets show, so the zone group re-reads then.
local function NativeWidgetsChanged()
    if M.active then Request(M, "zone") end
end

-- The post-hooks run inside Blizzard's call chains: S.Dispatch reports an
-- error in a handler and never breaks the Blizzard code that called it.
local function HookGuarded(object, method, handler)
    hooksecurefunc(object, method, function(...) Dispatch(handler, ...) end)
end

local function HookNative(self, native)
    if self.nativeModuleHook then return end
    self.nativeModuleHook = true
    HookGuarded(native, "AddModule", NativeModuleAdded)
    HookGuarded(UIWidgetObjectiveTracker, "MarkDirty", NativeWidgetsChanged)
    HookGuarded(QuestObjectiveTracker, "AddAutoQuestPopUp", O.PopUpsChanged)
    HookGuarded(QuestObjectiveTracker, "RemoveAutoQuestPopUp", O.PopUpsChanged)
    if NS.Client.isForever then
        HookGuarded(native, "FocusGamepad", NativeFocused)
        HookGuarded(native, "UnfocusGamepad", NativeUnfocused)
    end
end

function M:SuppressNative()
    if self.nativeRevealed and not S.GamepadUI() then self.nativeRevealed = nil end
    if not self.active or self.nativeRevealed or NS.IsCombatLocked() then return end
    -- Blizzard_ObjectiveTracker loads at startup on every supported client.
    local native = ObjectiveTrackerFrame
    if NS.Safety.IsForbidden(native) then return end
    if self.usingNative then
        if self.nativeSuppressed then RestoreNative(native) end
        return
    end
    HookNative(self, native)
    local resumeRaid = self.raidActive and not self.nativeSuppressed
    -- Quest pop-ups may wait in there already: from here on only this tracker can show them.
    if not self.nativeSuppressed then O.PopUpsChanged() end
    self.nativeSuppressed = true
    self.context:HideControl(native, true)
    SuppressNativeChildren(self.context, native:GetChildren())
    if resumeRaid then self.host:Show() end
end

local function LoadCollapseState(self)
    local state = S.ModuleState(ID) or {}
    if type(state.collapsedGroups) ~= "table" then state.collapsedGroups = {} end
    if type(state.collapsedEntries) ~= "table" then state.collapsedEntries = {} end
    O.MergeQuestFolds(state.collapsedEntries)
    if not self.liveEntries or self.collapsedEntries ~= state.collapsedEntries then self.liveEntries = {} end
    self.collapsedGroups, self.collapsedEntries = state.collapsedGroups, state.collapsedEntries
end

local function ContentSignature(c)
    return tostring(c.showWorldQuests) .. ":" .. tostring(c.showBonus) .. ":"
        .. tostring(c.showScenario) .. ":" .. tostring(c.showAchievements) .. ":"
        .. tostring(c.showQuestItems) .. ":" .. tostring(c.showTimers) .. ":" .. tostring(c.questIconStyle) .. ":"
        .. tostring(c.showCollectibles) .. ":" .. tostring(c.showZoneEvents) .. ":"
        .. tostring(c.showTravelersLog) .. ":" .. tostring(c.showEndeavors) .. ":" .. tostring(c.showRecipes)
        .. ":" .. tostring(c.groupQuestsByZone) .. ":" .. tostring(c.hideCompletedObjectives)
        .. ":" .. tostring(c.groupQuestsByHeader) .. ":" .. tostring(c.showQuestLevel)
        .. ":" .. tostring(c.questZoneSort) .. ":" .. tostring(c.questCurrentZoneFirst) .. ":" .. (c.questZoneOrder or "")
        .. ":" .. tostring(c.questDifficultyColor) .. ":" .. tostring(c.showDungeonBadge)
        .. ":" .. tostring(c.showQuestLogCount) .. ":" .. tostring(c.questProgressColumn)
        .. ":" .. tostring(c.extendedTags) .. ":" .. tostring(c.dungeonQuestsOnly)
        .. ":" .. tostring(c.collapseInCity) .. ":" .. tostring(c.hideInPvP)
        .. ":" .. tostring(c.quickViews) .. ":" .. tostring(c.groupReadyQuests) .. ":" .. tostring(c.showQuestObjectiveIcons)
end

local PIN_EVENTS = { "QUEST_LOG_UPDATE", "QUEST_REMOVED", "QUEST_TURNED_IN" }
local MPLUS_SCENARIO_EVENTS = { "SCENARIO_UPDATE", "SCENARIO_CRITERIA_UPDATE", "SCENARIO_POI_UPDATE" }
local ACHIEVEMENT_EVENTS = { "TRACKED_ACHIEVEMENT_UPDATE", "CRITERIA_UPDATE", "ACHIEVEMENT_EARNED" }
local RECIPE_EVENTS = not NS.Client.isForever
    and { "TRACKED_RECIPE_UPDATE", "BAG_UPDATE_DELAYED", "CURRENCY_DISPLAY_UPDATE", "ITEM_DATA_LOAD_RESULT",
        "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" } or nil
local LIST_EVENTS = {
    "QUEST_WATCH_UPDATE", "QUEST_WATCH_LIST_CHANGED",
    "QUEST_ACCEPTED", "QUEST_AUTOCOMPLETE", "SUPER_TRACKING_CHANGED", "ZONE_CHANGED",
    "ZONE_CHANGED_INDOORS", "QUEST_POI_UPDATE", "SCENARIO_BONUS_VISIBILITY_UPDATE",
    "ACTIVE_DELVE_DATA_UPDATE", "CONTENT_TRACKING_UPDATE", "ENTERED_TRAINING_ROOM", "EXITED_TRAINING_ROOM",
}
-- The events of the sources in ObjectivesContent.lua.
for event, sources in pairs(O.CONTENT_EVENTS) do
    EVENT_SOURCES[event] = sources
    LIST_EVENTS[#LIST_EVENTS + 1] = event
end
for event in pairs(O.COLLECTED_EVENTS) do EVENT_SOURCES[event] = COLLECTIBLE_SOURCES end
local MYTHIC_PLUS_EVENTS = {
    "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_COMPLETED_REWARDS", "CHALLENGE_MODE_RESET",
    "CHALLENGE_MODE_DEATH_COUNT_UPDATED", "WORLD_STATE_TIMER_START", "WORLD_STATE_TIMER_STOP",
}

-- Suite.InCombat handles PLAYER_REGEN_DISABLED before lockdown starts.
local function RaidCombatPauseWanted(self, event)
    local c = self.config
    -- Keep a running keystone and its pull history intact.
    if c.hideTrackerInCombat and NS.InCombat(event) and not (MythicPlus and MythicPlus.Detect(self)) then return true end
    if not c.hideInRaid and not c.hideDuringBoss and not c.pauseInRaidCombat then return false end
    local inside, kind = IsInInstance()
    if not Public(inside) or not Public(kind) or inside ~= true or kind ~= "raid" then return false end
    if c.hideInRaid then return true end
    if c.hideDuringBoss then
        local active = self.encounterActive
        if active == nil then active = C_InstanceEncounter.IsEncounterInProgress() end
        if Public(active) and active == true then return true end
    end
    if not c.pauseInRaidCombat or not NS.InCombat(event) then return false end
    return not Raid or not Raid.Detect(self)
end

local function SetEventGroup(self, key, list, enabled)
    local state = self.eventState
    if not state or state[key] == enabled then return end
    state[key] = enabled
    for i = 1, #list do
        if enabled then
            self.context:Event(list[i], Event, IN_COMBAT)
        else
            self.context:RemoveEvent(list[i])
        end
    end
end

local function SetSingleEvent(self, key, event, enabled, handler)
    local state = self.eventState
    if not state or state[key] == enabled then return end
    state[key] = enabled
    if enabled then
        self.context:Event(event, handler or Event, IN_COMBAT)
    else
        self.context:RemoveEvent(event)
    end
end

-- The events of collected items (ObjectivesContent.lua) are heard only while
-- collectibles are shown and the tracker works.
function O.ItemEvents(self, enabled)
    SetSingleEvent(self, "itemCooldowns", "BAG_UPDATE_COOLDOWN", enabled, O.RefreshItems)
    SetSingleEvent(self, "itemPad", "GAME_PAD_ACTIVE_CHANGED", enabled, O.RefreshItems)
    if not enabled then self.itemKey = nil end
end

local function SyncCollectedEvents(self, enabled)
    local want = enabled and self.config.showCollectibles == true
    local state = self.eventState
    if state then
        if state.collected == want then return end
        state.collected = want
    end
    for event in pairs(O.COLLECTED_EVENTS) do
        if want then
            self.context:Event(event, Event, IN_COMBAT)
        else
            self.context:RemoveEvent(event)
        end
    end
end

local WIDGET_EVENTS = { "UPDATE_UI_WIDGET", "UPDATE_ALL_UI_WIDGETS" }

SyncWorkEvents = function(self)
    local working = not self.pausedForRaidCombat
    local listMode = working and not self.raidActive and not self.mplusActive
    local c = self.config
    SyncCollectedEvents(self, working)
    SetEventGroup(self, "pin", PIN_EVENTS, working)
    SetEventGroup(self, "mplusScenario", MPLUS_SCENARIO_EVENTS, listMode or (working and self.mplusActive == true))
    SetEventGroup(self, "list", LIST_EVENTS, listMode)
    SetEventGroup(self, "achievements", ACHIEVEMENT_EVENTS, listMode and c.showAchievements == true)
    if RECIPE_EVENTS then SetEventGroup(self, "recipes", RECIPE_EVENTS, listMode and c.showRecipes == true) end
    SetEventGroup(self, "widgets", WIDGET_EVENTS, listMode and c.showScenario == true)
    if MythicPlus then SetEventGroup(self, "mplus", MYTHIC_PLUS_EVENTS, working) end
    local show = listMode and c.showQuestItems ~= false
    SetSingleEvent(self, "itemKeys", "UPDATE_BINDINGS", show, O.RefreshItems)
    O.ItemEvents(self, show and self.boundQuest ~= nil)
    SetSingleEvent(self, "rewards", "QUEST_DATA_LOAD_RESULT", listMode and c.questDetails == true, O.RewardLoaded)
    O.SyncJourney(self, not listMode)
    if not listMode then O.UpdateQuestItem(self, true) end
    SetSingleEvent(self, "roster", "GROUP_ROSTER_UPDATE", working, M.SuppressNative)
end

-- Keep the original tracker and suspend the Suite list outside the raid.
-- Edit Mode still needs a movable preview. Control writes use the same
-- lockdown guard and post-combat retry as the normal tracker.
local function UseNative(self)
    return self.config.nativeOutsideRaids == true and not S.editMode and not (Raid and Raid.Detect(self))
end

UpdateRaidCombatPause = function(self, event)
    local native = UseNative(self)
    if native ~= self.usingNative then
        self.usingNative = native
        self:SuppressNative()
    end
    local wanted = native or RaidCombatPauseWanted(self, event)
    if wanted == self.pausedForRaidCombat then return wanted end
    self.pausedForRaidCombat = wanted
    SyncWorkEvents(self)
    CancelPending(self)
    self.timedRows = nil
    self.previousFlat = nil
    MarkAllDirty(self)
    if wanted then
        if self.mplusActive then MythicPlus.Stop(self) end
        if self.raidActive then Raid.Stop(self) end
        self.host:Hide()
    else
        self.retheme = true
        self.contentSignature = ContentSignature(self.config)
        local mapID = MythicPlus and MythicPlus.Detect(self)
        if mapID then
            StartMythicPlus(self, mapID)
        elseif not ShowRaid(self) then
            Flush(self)
        end
    end
    return true
end

local function RaidCombatEvent(self, event)
    self.focusCombat = NS.InCombat(event)
    -- True while paused, and when this edge ended the pause: the list is then collected, bound and drawn again.
    local handled = UpdateRaidCombatPause(self, event)
    if event == "PLAYER_REGEN_DISABLED" then
        local moving = O.StopQuestMotion(self)
        if not handled and (moving or self.config.focusQuestInCombat) then Render(self) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:SuppressNative()
        if self.pausedForRaidCombat or self.mplusActive or self.raidActive then
            O.UpdateQuestItem(self, true)
        else
            if not handled then O.UpdateQuestItem(self) end
            if O.UpdateTravel and (self.routeAdvance or self.lastTurnIn) then Request(self, "quests") end
        end
        if not handled and self.config.focusQuestInCombat then Render(self) end
    end
end

local function NativeAddonLoaded(module, _, name)
    if not Public(name) or type(name) ~= "string" then return end
    if name == "Blizzard_ObjectiveTracker" then module:SuppressNative() end
    if name == "Auctionator" and module.eventState.recipes then module.flushJob:Request() end
    if name == "ShortestPathForever" then O.SyncJourney(module, not module.eventState.list) end
    if name:match("^Spoken") then
        module.retheme = true
        module.flushJob:Request()
    end
    if Raid and module.raidActive then Raid.Bind(module) end
end

local function RefreshMinimapDock() S.Apply(ID) end

local function UpdateMinimapDock(self)
    local dock = S.MinimapDock
    if self.config.dockBelowMinimap then
        self.context:Callback(dock.mapChanged, RefreshMinimapDock)
        self.context:Callback(dock.footerChanged, RefreshMinimapDock)
        self.wantsMapDock = true
    elseif self.wantsMapDock then
        self.context:RemoveCallback(dock.mapChanged)
        self.context:RemoveCallback(dock.footerChanged)
        self.wantsMapDock = nil
    end
end

function M:Enable()
    if Raid then Raid.PrepareClock(self) end
    UpdateMinimapDock(self)
    self.recipeItemsPending, self.recipeItemsNeeded = nil, nil
    self.flushJob = self.context:Coalesce(0, Flush)
    self.countdownJob = self.context:Coalesce(1, O.UpdateTimers)
    Create(self)
    self.active = true
    self.retheme = true
    LoadCollapseState(self)
    O.LoadQuestFocus(self)
    self.usingNative = UseNative(self)
    self.pausedForRaidCombat, self.eventState = false, {}
    self.context:Event("PLAYER_ENTERING_WORLD", Event, IN_COMBAT)
    self.context:Event("ZONE_CHANGED_NEW_AREA", Event, IN_COMBAT)
    self.context:Event("UI_SCALE_CHANGED", ScaleChanged, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_DISABLED", RaidCombatEvent, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_ENABLED", RaidCombatEvent, IN_COMBAT)
    self.context:Event("ENCOUNTER_START", Event, IN_COMBAT)
    self.context:Event("ENCOUNTER_END", Event, IN_COMBAT)
    SyncWorkEvents(self)
    self.context:Event("ADDON_LOADED", NativeAddonLoaded, IN_COMBAT)
    if NS.Client.isForever then self.context:Event("INPUT_DEVICE_INTERFACE_TRANSITION", M.SuppressNative, IN_COMBAT) end
    self:SuppressNative()
    MarkAllDirty(self)
    self.contentSignature = ContentSignature(self.config)
    if UpdateRaidCombatPause(self) then return end
    local mapID = MythicPlus and MythicPlus.Detect(self)
    if mapID then
        StartMythicPlus(self, mapID)
    elseif not ShowRaid(self) then
        Flush(self)
    end
end

function M:Refresh()
    if not self.config.questRecentFirst then self.recentQuests, self.recentRows, self.recentOutput = nil, nil, nil end
    self.focusCombat = NS.InCombat()
    if Raid then Raid.PrepareClock(self) end
    UpdateMinimapDock(self)
    self.retheme = true
    -- A profile switch swaps the folds: bind them before any path below draws or returns.
    LoadCollapseState(self)
    if UpdateRaidCombatPause(self) then return end
    SyncCollectedEvents(self, not self.pausedForRaidCombat)
    SyncWorkEvents(self)
    local c = self.config
    local mapID = MythicPlus and MythicPlus.Detect(self)
    if mapID then
        StopRaid(self)
        StartMythicPlus(self, mapID)
    end
    local raidWanted = not mapID and Raid and Raid.Detect(self)
    if raidWanted then
        StopMythicPlus(self)
        ShowRaid(self)
        Render(self)
        self:SuppressNative()
        return
    end
    local stoppedRaid = StopRaid(self)
    local stoppedMythicPlus = false
    if self.mplusActive and not mapID and (not self.mplus.completed or not c.showMythicPlus) then
        stoppedMythicPlus = StopMythicPlus(self)
    end
    if self.mplusActive then
        Render(self)
        self:SuppressNative()
        return
    end
    local signature = ContentSignature(c)
    if self.contentSignature ~= signature or stoppedMythicPlus or stoppedRaid then
        self.contentSignature = signature
        MarkAllDirty(self)
        Flush(self)
    else
        Render(self)
    end
    self:SuppressNative()
    O.UpdateQuestItem(self)
end

function M:Disable()
    self.recentQuests, self.recentRows, self.recentOutput = nil, nil, nil
    O.StopTravel(self)
    self.questView, self.itemKey, self.itemButtons = nil, nil, nil
    self.wantsMapDock, self.eventState = nil, nil
    self.scenarioWidgetSetID, self.scenarioTopWidgetSetID = nil, nil
    O.UpdateQuestItem(self, true)
    if MythicPlus then MythicPlus.Stop(self) end
    if Raid then Raid.Stop(self) end
    CancelPending(self)
    self.pausedForRaidCombat, self.nativeRevealed = false, nil
    self.usingNative, self.nativeSuppressed = nil, nil
    if self.host then self.host:Hide() end
    for i = 1, #SOURCES do
        local list = self.sources[SOURCES[i]]
        -- An emptied list is no longer what was collected (ObjectivesData.lua, QuestGroupsChanged).
        if list then list.count, list.known = 0, nil end
    end
    self.previousFlat = nil
    self.flatWork, self.grouped, self.liveEntries = nil, nil, nil
    self.previousByKey, self.usedRows, self.timedRows = nil, nil, nil
end

local function CaptureDockedPosition(self, origin)
    local frame = self.host
    if not frame or not self.config.dockBelowMinimap or not S.MinimapDock.Anchor(true) then return end
    -- The dock uses the footer's anchor. Start from the tracker's current
    -- screen position so the first drag does not jump to its saved offsets.
    local left, bottom, width, height = frame:GetScaledRect()
    local rootLeft, rootBottom, rootWidth, rootHeight = UIParent:GetScaledRect()
    local scale = frame:GetEffectiveScale()
    if not (Finite(left) and Finite(bottom) and Finite(width) and Finite(height)
        and Finite(rootLeft) and Finite(rootBottom) and Finite(rootWidth) and Finite(rootHeight)
        and Finite(scale) and scale > 0) then return end
    origin.x = (left + width - rootLeft - rootWidth) / scale
    origin.y = (bottom + height - rootBottom - rootHeight) / scale
end

local function KeepDockAtDragOrigin(self, request)
    if request.phase == "commit" or not self.host or not self.config.dockBelowMinimap then return end
    local dock = S.MinimapDock.Anchor(true)
    if not dock then return end
    -- A pointer release within half a screen pixel does not commit in Edit Mode.
    local scale = UIParent:GetEffectiveScale()
    if not Finite(scale) or scale <= 0 then return end
    if math.abs(request.deltaX or 0) * scale > .5 or math.abs(request.deltaY or 0) * scale > .5 then return end
    O.AnchorTracker(self, dock)
    return true
end

function M:RegisterMovers()
    S.RegisterOwnedMover("objectives", "questItem", {
        label = "Quest item button", order = 626, point = "CENTER",
        xKey = "questItemX", yKey = "questItemY", sizeKeys = { "questItemSize" },
        getFrame = function() return self.questItemShortcut end,
        isEnabled = function()
            return self.config.floatingQuestItem and self.config.showQuestItems ~= false
        end,
    })
    S.RegisterOwnedMover(ID, "tracker", {
        label = "Objective Tracker", order = 625, getFrame = function() return self.host end,
        xKey = "x", yKey = "y", point = "TOPRIGHT",
        capture = function(origin) CaptureDockedPosition(self, origin) end,
        move = function(_, _, request) return KeepDockAtDragOrigin(self, request) end,
        moveValues = { dockBelowMinimap = false },
        historyKeys = { "width", "height", "scale", "dockBelowMinimap" },
        resetKeys = { "dockBelowMinimap" },
        extraControls = {
            { id = "width", label = "Width", kind = "number", min = 220, max = 520, step = 5,
                get = function() return S.Config(ID).width end,
                set = function(value) return S.Set(ID, "width", value) end },
            { id = "height", label = "Maximum height", kind = "number", min = 220, max = 900, step = 10,
                get = function() return S.Config(ID).height end,
                set = function(value) return S.Set(ID, "height", value) end },
            { id = "scale", label = "Scale %", kind = "number", min = 60, max = 160, step = 1,
                get = function() return S.Config(ID).scale end,
                set = function(value) return S.Set(ID, "scale", value) end },
        },
    })
end

S.Install(ID, M)
