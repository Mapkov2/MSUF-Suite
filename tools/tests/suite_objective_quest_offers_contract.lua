-- Quest pop-ups in the objective tracker. Blizzard opens no window for a quest that a looted item or an area offers:
-- QuestFrame_OnEvent (Blizzard_UIPanels_Game/Mainline/QuestFrame.lua, QUEST_DETAIL) calls QuestObjectiveTracker:AddAutoQuestPopUp and
-- closes the quest. The pop-up then waits in Blizzard's own tracker, which the Suite hides, so the Suite's tracker must show it.
-- Runs the shipped tracker files with the catalog's defaults, on each client: once all the way, and once for each of FIGHTS.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Find = dofile(root .. "/tools/tests/runtime_files.lua")
local OFFER, TITLE, DONE = 900, "The Lost Letter", 950
local HINT = "Quest Discovered! Click to view quest"

------------------------------------------------------------------ frames
local SILENT = { "AddRoleset", "SetFrameStrata", "SetClampedToScreen", "EnableMouseWheel", "RegisterForDrag", "SetPoint", "ClearAllPoints",
    "SetAllPoints", "SetHighlightTexture",
    "SetTexture", "SetAtlas", "SetTexCoord", "SetVertexColor", "SetColorTexture", "SetJustifyH", "SetWordWrap", "SetTextColor",
    "SetStatusBarTexture", "SetStatusBarColor", "SetMinMaxValues", "SetValue", "SetScrollChild", "SetVerticalScroll", "RegisterForClicks" }
local widgets
local function Widget(parent, kind)
    local w = { parent = parent, kind = kind, shown = true, alpha = 1, attributes = {} }
    widgets[#widgets + 1] = w
    for _, name in ipairs(SILENT) do w[name] = function() end end
    function w:CreateTexture() return Widget(self, "Texture") end
    function w:CreateFontString() return Widget(self, "FontString") end
    function w:SetSize(width, height) self.width, self.height = width, height end
    function w:SetWidth(width) self.width = width end
    function w:SetHeight(height) self.height = height end
    function w:GetFrameLevel() return self.level or 0 end
    function w:SetFrameLevel(level) self.level = level end
    function w:SetScale(scale) self.scale = scale end
    function w:EnableMouse(value) self.mouse = value end
    function w:SetScript(key, handler) self[key] = handler end
    function w:HookScript(key, handler)
        local before = self[key]
        self[key] = function(...)
            if before then before(...) end
            handler(...)
        end
    end
    function w:SetAttribute(key, value) self.attributes[key] = value end
    function w:GetAttribute(key) return self.attributes[key] end
    function w:SetText(text) self.text = text end
    function w:SetFont(_, size) self.size = size return true end
    function w:GetStringHeight() return self.size or 12 end
    function w:GetStringWidth() return 40 end
    function w:GetHeight() return self.height end
    function w:GetVerticalScroll() return 0 end
    function w:GetVerticalScrollRange() return 0 end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:SetShown(value) self.shown = value end
    function w:IsShown() return self.shown end
    function w:IsProtected() return false end
    function w:IsVisible()
        local frame = self
        while frame do
            if not frame.shown or frame.alpha == 0 then return false end
            frame = frame.parent
        end
        return true
    end
    return w
end

-- In combat Blizzard's tracker cannot be hidden: it keeps showing the offer until the fight ends.
local FIGHTS = { "an offer from before a start in combat", "an offer during the fight the tracker started in",
    "Blizzard's tracker switched off in combat" }

local function Run(forever, fight)
    local flavor = forever and "Forever" or "Retail"
    local clock = Support.Clock(1000)
    widgets = {}
    local combat, gamepad, shift, focus, lastMenu, notice = false, false, false, 0, nil, nil
    local function None() end
    local function No() return false end
    local function Zero() return 0 end
    local function Empty() return {} end

    ------------------------------------------------------------------ the client
    -- log: what the player is on; popups: the client's own list, which only these client functions change.
    local log, popups, titles = {}, {}, { [OFFER] = TITLE }
    local bounty, task, instance, map = {}, {}, "none", 10
    local reads, opened = 0, {}
    local function Quest(id)
        for index, quest in ipairs(log) do if quest.id == id then return quest, index end end
    end
    local function Watch(index)
        for _, quest in ipairs(log) do
            if quest.watched then index = index - 1 end
            if index == 0 then return quest.id end
        end
    end
    function AddAutoQuestPopUp(id, kind)
        for _, popup in ipairs(popups) do if popup[1] == id then return false end end
        popups[#popups + 1] = { id, kind }
        return true
    end
    function RemoveAutoQuestPopUp(id)
        for index = #popups, 1, -1 do if popups[index][1] == id then table.remove(popups, index) end end
    end
    function GetNumAutoQuestPopUps() reads = reads + 1 return #popups end
    function GetAutoQuestPopUp(index) return unpack(popups[index]) end
    function ShowQuestOffer(id) opened[#opened + 1] = "OFFER:" .. id end
    function ShowQuestComplete(id) opened[#opened + 1] = "COMPLETE:" .. id end
    QUEST_WATCH_POPUP_QUEST_DISCOVERED, QUEST_WATCH_POPUP_CLICK_TO_VIEW = "Quest Discovered!", "Click to view quest"
    QUEST_WATCH_CLICK_TO_COMPLETE = "(click to complete)"
    Enum = {
        ContentTrackingType = { Appearance = 0, Mount = 1, Achievement = 2, Decor = 3 },
        ContentTrackingTargetType = { JournalEncounter = 0, Vendor = 1, Achievement = 2, Profession = 3 },
        UIMapType = { Zone = 3 }, QuestTag = { Dungeon = 81, Heroic = 85 }, QuestFrequency = { Daily = 1, Weekly = 2 },
        QuestClassification = { Important = 0, Legendary = 1, Campaign = 2 },
    }
    C_QuestLog = {
        IsFailed = No,
        GetNumQuestWatches = function()
            local count = 0
            for _, quest in ipairs(log) do if quest.watched then count = count + 1 end end
            return count
        end,
        GetQuestIDForQuestWatchIndex = Watch,
        GetNumQuestLogEntries = function() return #log, #log end,
        GetInfo = function(index)
            local quest = log[index]
            return quest and { questID = quest.id, title = quest.title, isHeader = false, isHidden = false, isTask = false,
                isAutoComplete = quest.auto == true }
        end,
        GetHeaderIndexForQuest = None, GetQuestTagInfo = None, GetTimeAllowed = None, GetSuggestedGroupSize = Zero,
        GetLogIndexForQuestID = function(id) return (select(2, Quest(id))) end,
        GetTitleForQuestID = function(id) return Quest(id) and Quest(id).title or titles[id] end,
        IsComplete = function(id) return Quest(id) ~= nil and Quest(id).ready == true end,
        IsOnQuest = function(id) return Quest(id) ~= nil end,
        IsQuestBounty = function(id) return bounty[id] == true end,
        IsQuestTask = function(id) return task[id] == true end,
        GetQuestObjectives = function() return { { text = "0/8 Boars", finished = false, type = "monster" } } end,
        GetQuestsOnMap = Empty, GetNumWorldQuestWatches = Zero,
    }
    C_QuestInfoSystem = { GetQuestClassification = None }
    C_SuperTrack = { GetSuperTrackedQuestID = function() return focus end, GetSuperTrackedContent = None }
    C_LFGList = { GetActivityIDForQuestID = None }
    C_TaskQuest = { GetQuestTimeLeftSeconds = None, GetQuestInfoByQuestID = None }
    C_Scenario = { IsInScenario = No, GetInfo = None }
    C_PerksActivities = { GetTrackedPerksActivities = Empty }
    C_NeighborhoodInitiative = { GetTrackedInitiativeTasks = Empty }
    C_ContentTracking = { GetCollectableSourceTypes = Empty, GetTrackedIDs = Empty }
    ContentTrackingUtil = { IsContentTrackingEnabled = No }
    C_TradeSkillUI = { GetRecipesTracked = Empty }
    C_Map = { GetBestMapForUnit = function() return map end, GetUserWaypoint = None,
        GetMapInfo = function(id) return { mapType = 3, name = "Zone " .. id } end }
    QuestUtil = { QuestShowsItemByIndex = No }
    GetQuestUiMapID, GetTasksTable, QuestUtils_IsQuestWorldQuest = Zero, Empty, No
    IsInInstance = function() return instance ~= "none", instance end
    IsModifiedClick = function(binding) return binding == "QUESTWATCHTOGGLE" and shift end
    IsShiftKeyDown = function() return shift end
    GetBindingKey, canaccesstable = None, function() return true end
    GameTooltip = Widget()
    function GameTooltip:SetOwner(owner) self.owner = owner end
    function GameTooltip:GetOwner() return self.owner end
    function GameTooltip:IsOwned(owner) return self.owner == owner end
    ChatFrameUtil = { GetActiveWindow = None }
    hooksecurefunc = function(object, method, callback)
        local original = assert(object[method], method .. " is not a function of the hooked object")
        object[method] = function(...)
            local result = original(...)
            callback(...)
            return result
        end
    end
    UIParent = Widget()
    CreateFrame = function(kind, _, parent) return Widget(parent, kind) end
    SplashFrame = Widget(UIParent)
    SplashFrame:Hide()
    -- Blizzard's tracker: its quest module owns both pop-up methods (Blizzard_AutoQuestPopUpTracker.lua). They mark that tracker dirty, so
    -- they must not run inside the Suite's own click.
    local suiteCall = false
    ObjectiveTrackerFrame = Widget(UIParent)
    QuestObjectiveTracker, UIWidgetObjectiveTracker = Widget(ObjectiveTrackerFrame), Widget(ObjectiveTrackerFrame)
    ObjectiveTrackerUIWidgetContainer = { HasAnyWidgetsShowing = No }
    function ObjectiveTrackerFrame:GetChildren() return QuestObjectiveTracker, UIWidgetObjectiveTracker end
    ObjectiveTrackerFrame.AddModule, ObjectiveTrackerFrame.FocusGamepad, ObjectiveTrackerFrame.UnfocusGamepad = None, None, None
    UIWidgetObjectiveTracker.MarkDirty = None
    function QuestObjectiveTracker:AddAutoQuestPopUp(id, kind)
        assert(not suiteCall, "the Suite called Blizzard's tracker method from addon code")
        AddAutoQuestPopUp(id, kind)
    end
    function QuestObjectiveTracker:RemoveAutoQuestPopUp(id)
        assert(not suiteCall, "the Suite called Blizzard's tracker method from addon code")
        RemoveAutoQuestPopUp(id)
    end
    function QuestObjectiveTracker:GetExistingBlock() end

    ------------------------------------------------------------------ the Suite
    local entering = false
    local suite = { Client = { isMainline = true, isForever = forever }, Suite = { instances = {}, catalog = {}, editMode = false },
        Safety = { IsForbidden = No, CanAccessFrame = function(frame) return frame ~= nil end,
            Field = function(owner, key) return type(owner) == "table" and owner[key] or nil end },
        IsCombatLocked = function() return combat end, InCombat = function() return combat or entering end,
        IsSecret = No, RestrictedNotice = function() return "restricted" end, HUDTextArgs = None }
    Support.SquareShape(root, suite)
    local S = suite.Suite
    S.ApplyHUDLayer = Support.LoadPlatform(root).ApplyHUDLayer
    S.Public = function() return true end
    S.Finite = function(value) return type(value) == "number" and value == value end
    S.PublicText = function(value) return type(value) == "string" and value ~= "" and value or nil end
    S.Text = function(value) return value end
    S.BlizzardText = function(_, fallback) return fallback end
    S.Dispatch = function(callback, ...) return callback(...) end
    S.CreateFrame = CreateFrame
    S.CreateTexture = function(parent) return parent:CreateTexture() end
    S.CreateFontString = function(parent) return parent:CreateFontString() end
    S.PublicField = function(value, key) return type(value) == "table" and value[key] or nil end
    S.KeyText, S.PanelButton = function() return "" end, None
    S.SetStyledFont = function(widget, path, size) widget:SetFont(path, size) end
    S.ResolveFont, S.GlobalFontPath = None, function() return "Font.ttf" end
    S.RGB = function() return 1, 1, 1 end
    S.ClockText = tostring
    S.Install = function(id, module) S.instances[id] = module end
    S.GamepadUI = function() return gamepad end
    S.CanOpenNativeWindow = function() return not combat and not gamepad end
    S.Print = function(text) notice = text end
    -- Runs the menu's generator once, like Blizzard's menu when it opens; the entries act when they are clicked.
    S.ContextMenu = function(owner, generator)
        lastMenu = {}
        local root = {}
        function root:CreateTitle(title) lastMenu.title = title end
        function root:CreateButton(text, click) lastMenu[text] = click return { SetEnabled = None } end
        generator(owner, root)
    end
    local character, state = {}, {}
    S.CharacterData, S.ModuleState = function() return character end, function() return state end
    suite.Public, suite.Finite, suite.Dispatch = S.Public, S.Finite, S.Dispatch
    local TimerContext = Support.ModuleTimers(root, S, suite)
    local private = { NS = suite, Suite = S }
    assert(loadfile(root .. "/MSUF_Suite/Core/GlowBorder.lua"))("MSUF_Suite", suite)
    for _, file in ipairs({ "QuestObjectiveLabel", "ObjectivesData", "ObjectivesQuestLog", "ObjectivesArrangement", "ObjectivesContent",
        "ObjectivesDetails", "ObjectivesActions", "ObjectivesAuctionator", "ObjectivesContentActions", "ObjectivesRows", "ObjectivesVoice",
        "ObjectivesViews", "ObjectivesTravel", "ObjectivesItems", "ObjectivesTracker", "Objectives" }) do
        assert(loadfile(Find(root, file) .. ".lua"))("MSUF_Suite_HUD", private)
    end
    local O, tracker = private.Objectives, S.instances.objectives
    local ctx = TimerContext("objectives", tracker, { events = {} })
    function ctx:Event(event, callback) self.events[event] = callback end
    function ctx:RemoveEvent(event) self.events[event] = nil end
    function ctx:HideControl(frame, hidden) frame.alpha = hidden and 0 or 1 end
    ctx.Skin, ctx.Scale, ctx.RestoreProperty = None, None, None
    tracker.context, tracker.config = ctx, Support.CatalogDefaults(root, "objectives", "HUD", suite.Client)
    local config = tracker.config

    ------------------------------------------------------------------ helpers
    local function Fire(event, ...)
        assert(ctx.events[event], event .. " is not registered")(tracker, event, ...)
        clock.Frame()
    end
    -- What QuestFrame_OnEvent does with an offer from an item or an area. No client event follows.
    local function Offer(id) QuestObjectiveTracker:AddAutoQuestPopUp(id or OFFER, "OFFER") clock.Frame() end
    local function Withdraw(id) QuestObjectiveTracker:RemoveAutoQuestPopUp(id or OFFER) clock.Frame() end
    -- The row a player sees with this text, and how many of them there are.
    local function Seen(text)
        local found, count = nil, 0
        for _, widget in ipairs(widgets) do
            if widget.kind == "FontString" and widget.text == text and widget:IsVisible() then found, count = widget.parent, count + 1 end
        end
        return found, count
    end
    local function Click(row, button)
        assert(row.mouse, flavor .. ": the row takes no click")
        suiteCall, opened, notice, lastMenu = true, {}, nil, nil
        row.PreClick(row, button or "LeftButton")
        assert(not row.attributes.clickbutton, flavor .. ": the click went to a Blizzard button")
        row.OnClick(row, button or "LeftButton")
        suiteCall = false
        clock.Frame()
        return table.concat(opened, " ")
    end
    local function Expect(shown, message)
        local _, count = Seen(TITLE)
        assert(count == (shown and 1 or 0), ("%s: %s: %d rows show the offered quest"):format(flavor, message, count))
        assert((Seen(HINT) ~= nil) == shown, flavor .. ": " .. message .. ": the hint does not match")
    end

    ------------------------------------------------------------------ 1. an offer that waits when the tracker starts
    log = { { id = 41, title = "A watched quest", watched = true } }
    if fight then
        combat, config.nativeOutsideRaids = fight ~= 3, fight == 3
        if fight == 1 then Offer() end
        tracker:Enable()
        clock.Frame()
        if fight ~= 1 then Offer() end
        if fight == 3 then
            combat, config.nativeOutsideRaids = true, false
            tracker:Refresh()
            clock.Frame()
        end
        assert(QuestObjectiveTracker:IsVisible() and #popups == 1, flavor .. ": probe: Blizzard's tracker shows the offer in combat")
        combat = false
        Fire("PLAYER_REGEN_ENABLED")
        assert(not QuestObjectiveTracker:IsVisible(), flavor .. ": probe: Blizzard's tracker is hidden after the fight")
        Expect(true, FIGHTS[fight])
        return
    end
    AddAutoQuestPopUp(OFFER, "OFFER")
    tracker:Enable()
    clock.Frame()
    assert(not QuestObjectiveTracker:IsVisible() and Seen("A watched quest"), flavor .. ": probe: the Suite's tracker replaced Blizzard's")
    Expect(true, "an offer from before the tracker started")
    assert(Seen(TITLE).layoutY == 0 and Seen("A watched quest").layoutY > Seen(HINT).layoutY, flavor .. ": the offer is not above the quests")
    assert(Seen(TITLE).questID == nil and not Seen(TITLE).collapse:IsVisible(), flavor .. ": an offer is no quest of the log and has nothing to fold")

    -- 2. Blizzard's quest window took the offer over (QuestFrame_OnHide).
    Withdraw()
    Expect(false, "a withdrawn offer")

    -- 3. Without a pop-up the frequent quest events ask the client for none, nor do the events that keep Blizzard's tracker hidden.
    reads = 0
    for _, event in ipairs({ "QUEST_LOG_UPDATE", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "QUEST_LOG_UPDATE" }) do Fire(event) end
    assert(reads == 0, flavor .. ": " .. reads .. " pop-up reads although none waits")

    -- 4. A looted item offers a quest while the player plays: shown on the next frame, opened by a click on either row.
    Offer()
    Expect(true, "a new offer")
    entering = true
    assert(Click(Seen(TITLE)) == "" and #popups > 0, "offer lost while entering combat")
    entering = false
    assert(Click(Seen(TITLE)) == "OFFER:" .. OFFER and #popups == 0, flavor .. ": a click did not open the offer")
    Expect(false, "an opened offer")
    Offer()
    shift = true
    assert(Click(Seen(HINT)) == "OFFER:" .. OFFER and #popups == 0, flavor .. ": Shift-click on the hint did not open the offer")
    shift = false
    if forever then
        -- Under the Gamepad UI no Blizzard button stands for a pop-up: the client opens the quest window itself.
        gamepad = true
        Offer()
        assert(Click(Seen(TITLE)) == "OFFER:" .. OFFER, "a click under the Gamepad UI did not open the offer")
        gamepad = false
    end
    Offer()
    assert(Click(Seen(TITLE), "RightButton") == "" and not lastMenu and #popups == 1, flavor .. ": an offer has a tracking menu")
    Seen(TITLE).OnEnter(Seen(TITLE))
    assert(GameTooltip.text == TITLE, flavor .. ": the offer's tooltip lacks the quest")

    -- 5. Clicks that cannot open the quest window keep the offer: in combat, and under Blizzard's splash screen.
    combat = true
    assert(Click(Seen(TITLE)) == "" and notice == "restricted" and #popups == 1, flavor .. ": a click in combat lost the offer")
    combat = false
    SplashFrame:Show()
    assert(Click(Seen(TITLE)) == "" and #popups == 1, flavor .. ": a click under the splash screen lost the offer")
    SplashFrame:Hide()
    Expect(true, "after the refused clicks")

    -- 6. Neither a fold nor a view of the tracker hides it.
    for _, group in ipairs({ "quests", "localQuests", "otherQuests", "important", "campaign", "complete" }) do
        tracker.collapsedGroups[group] = true
    end
    config.quickViews = true
    for _, view in ipairs({ "zone", "ready", "all" }) do
        O.SelectView(tracker, view ~= "all" and view or nil)
        Expect(true, "view " .. view)
    end
    O.ToggleQuestPin(tracker, 41)
    O.SelectView(tracker, "pins")
    Expect(true, "view pins")
    assert(tracker.count.text == "2", flavor .. ": the heading counts " .. tostring(tracker.count.text) .. " entries for a pin and an offer")
    O.SelectView(tracker)
    config.dungeonQuestsOnly, instance = true, "party"
    Fire("PLAYER_ENTERING_WORLD")
    assert(O.ViewMode(tracker) == "dungeon", "probe: the dungeon view")
    Expect(true, "view dungeon")
    config.dungeonQuestsOnly, instance, config.collapseInCity, map = false, "none", true, 84
    Fire("PLAYER_ENTERING_WORLD")
    assert(O.ViewMode(tracker) == "city" and not Seen("A watched quest"), "probe: the collapsed tracker of a city")
    Expect(true, "view city")
    config.collapseInCity, map = false, 10
    Fire("PLAYER_ENTERING_WORLD")
    -- The combat focus shows one quest for the length of a fight; the offer is back after it.
    config.focusQuestInCombat, focus, combat = true, 41, true
    Fire("SUPER_TRACKING_CHANGED")
    Fire("PLAYER_REGEN_DISABLED")
    assert(Seen("A watched quest"), "probe: the focused quest")
    Expect(false, "the combat focus")
    combat = false
    Fire("PLAYER_REGEN_ENABLED")
    Expect(true, "after the fight")
    config.focusQuestInCombat, focus = false, 0

    -- 7. The offer alone keeps the tracker open, and a tracker paused in a raid brings it afterwards.
    log = {}
    Fire("QUEST_LOG_UPDATE")
    Expect(true, "nothing else tracked")
    Withdraw()
    assert(not tracker.host:IsShown(), flavor .. ": an empty tracker stays open")
    config.hideInRaid, instance = true, "raid"
    Fire("PLAYER_ENTERING_WORLD")
    Offer()
    Expect(false, "a tracker hidden in raids")
    instance = "none"
    Fire("PLAYER_ENTERING_WORLD")
    Expect(true, "after the raid")

    -- 8. An accepted quest is no offer any more, however long the client keeps the pop-up.
    log = { { id = OFFER, title = TITLE } }
    Fire("QUEST_ACCEPTED", OFFER)
    Expect(false, "an accepted quest")
    log = {}
    Withdraw()

    -- 9. Like Blizzard: no row without a title, which a later quest event brings, and none for a bounty.
    titles[OFFER] = nil
    Offer()
    Expect(false, "an offer without a title")
    assert(not Seen(HINT))
    titles[OFFER] = TITLE
    Fire("QUEST_LOG_UPDATE")
    Expect(true, "the title arrived")
    Withdraw()
    bounty[OFFER] = true
    Offer()
    Expect(false, "a bounty")
    bounty[OFFER] = nil
    Withdraw()

    -- 10. The pop-up of a finished quest nobody watches opens its reward; a watched one keeps its single row.
    log = { { id = DONE, title = "Paperwork", ready = true, auto = true } }
    QuestObjectiveTracker:AddAutoQuestPopUp(DONE, "COMPLETE")
    Fire("QUEST_AUTOCOMPLETE", DONE)
    local row, count = Seen("Paperwork")
    assert(count == 1 and Seen(QUEST_WATCH_CLICK_TO_COMPLETE), flavor .. ": the finished quest cannot be turned in from the tracker")
    assert(Click(row) == "COMPLETE:" .. DONE and #popups == 0, flavor .. ": a click did not open the reward")
    assert(not Seen("Paperwork"), flavor .. ": a finished quest stays after its pop-up is gone")
    log[1].watched, tracker.collapsedGroups.complete = true, nil
    QuestObjectiveTracker:AddAutoQuestPopUp(DONE, "COMPLETE")
    Fire("QUEST_AUTOCOMPLETE", DONE)
    row, count = Seen("Paperwork")
    assert(count == 1 and row.questID == DONE, flavor .. ": a watched finished quest is listed " .. count .. " times")
    O.ToggleQuestPin(tracker, DONE)
    log[1].watched = nil
    Fire("QUEST_LOG_UPDATE")
    row, count = Seen("Paperwork")
    assert(count == 1 and row.questID == DONE, flavor .. ": a pinned finished quest is listed " .. count .. " times")
    O.ToggleQuestPin(tracker, DONE)
    Fire("QUEST_LOG_UPDATE")
    assert(Seen("Paperwork").contentID == DONE, flavor .. ": the pop-up did not return with the watch gone")
    -- The Zone view adds the unwatched quests of the zone: the pop-up already stands for this one.
    C_QuestLog.GetQuestsOnMap = function() return { { questID = DONE, x = 0.5, y = 0.5 } } end
    Fire("QUEST_LOG_UPDATE")
    for _, step in ipairs({ "opened", "refreshed" }) do
        if step == "opened" then O.SelectView(tracker, "zone") else Fire("QUEST_LOG_UPDATE") end
        row, count = Seen("Paperwork")
        assert(count == 1 and row.contentID == DONE, flavor .. ": the Zone view, " .. step .. ", lists a finished quest " .. count .. " times")
    end
    Withdraw(DONE)
    assert(Seen("Paperwork").questID == DONE, flavor .. ": the Zone view lost the quest with its pop-up")
    QuestObjectiveTracker:AddAutoQuestPopUp(DONE, "COMPLETE")
    C_QuestLog.GetQuestsOnMap = Empty
    O.SelectView(tracker)
    task[DONE] = true
    Fire("QUEST_LOG_UPDATE")
    assert(not Seen("Paperwork"), flavor .. ": a task got a quest pop-up")
    task[DONE], titles[DONE], log = nil, "Paperwork", {}
    Fire("QUEST_REMOVED", DONE)
    assert(#popups == 1 and not Seen("Paperwork"), flavor .. ": an abandoned quest can still be turned in")
    Withdraw(DONE)

    -- 11. The hooks stay after the module is off; an offer from that time waits for its next start.
    tracker.active = false
    tracker:Disable()
    local request, requests = tracker.flushJob.Request, 0
    tracker.flushJob.Request = function() requests = requests + 1 end
    Offer()
    Expect(false, "the tracker is off")
    assert(requests == 0, flavor .. ": the hook asked a tracker that is off for a refresh")
    tracker.flushJob.Request = request
    tracker:Enable()
    clock.Frame()
    Expect(true, "the tracker is on again")

    -- 12. Blizzard's tracker outside raids shows its own pop-up.
    config.nativeOutsideRaids = true
    tracker:Refresh()
    clock.Frame()
    assert(ObjectiveTrackerFrame.alpha == 1, "probe: Blizzard's tracker is back")
    Expect(false, "Blizzard's tracker shows the offer")
    config.nativeOutsideRaids = false
    tracker:Refresh()
    clock.Frame()
    Expect(true, "the Suite's tracker is back")
    Withdraw()

    -- 13. A menu acts on the entry it was opened for. The tracker hands the row of an entry that leaves to one that joins in
    -- the same update; the row is shown again before Blizzard's menu looks at its owner, so the menu stays open.
    OBJECTIVES_STOP_TRACKING, PROFESSIONS_UNTRACK_RECIPE, PROFESSIONS_TRACKING_VIEW_RECIPE = "Stop tracking", "Untrack recipe", "View recipe"
    OBJECTIVES_VIEW_IN_TRAVELERS_LOG, SUPER_TRACK_QUEST, STOP_SUPER_TRACK_QUEST = "View in log", "Focus", "Stop focusing"
    local did, listed = {}, {}
    local function Did(what) return function(id) did[#did + 1] = what .. id end end
    local function Listed(kind) return function() return listed.kind == kind and { listed.id } or {} end end
    local function Name(id) return "Entry " .. id end
    QuestUtil.CanRemoveQuestWatch, C_QuestLog.RemoveQuestWatch = function() return true end, Did("quest ")
    C_QuestLog.IsPushableQuest, C_QuestLog.CanAbandonQuest = No, No
    C_ContentTracking.GetTrackedIDs = Listed("achievement")
    C_ContentTracking.StopTracking = function(_, id) Did("achievement ")(id) end
    Enum.ContentTrackingStopType = { Manual = 2 }
    GetAchievementInfo = function(id) return id, Name(id) end
    GetAchievementNumCriteria = Zero
    C_TradeSkillUI.GetRecipesTracked = function(recraft) return not recraft and Listed("recipe")() or {} end
    C_TradeSkillUI.GetRecipeSchematic = function(id) return { name = Name(id) } end
    C_TradeSkillUI.SetRecipeTracked, C_TradeSkillUI.OpenRecipe = Did("recipe "), Did("view recipe ")
    C_TradeSkillUI.IsRecipeProfessionLearned = function() return true end
    ProfessionsFrame_LoadUI, EncounterJournal_LoadUI = None, None
    C_PerksActivities.GetTrackedPerksActivities = function() return { trackedIDs = Listed("activity")() } end
    C_PerksActivities.GetPerksActivityInfo = function(id) return { activityName = Name(id), completed = false } end
    C_PerksActivities.RemoveTrackedPerksActivity, MonthlyActivitiesFrame_OpenFrameToActivity = Did("activity "), Did("view activity ")
    config.showAchievements, config.showRecipes, config.showTravelersLog = true, true, true
    for group in pairs(tracker.collapsedGroups) do tracker.collapsedGroups[group] = nil end
    tracker:Refresh()
    clock.Frame()
    local menus = { { "quest", "QUEST_LOG_UPDATE", "Stop tracking" }, { "achievement", "TRACKED_ACHIEVEMENT_UPDATE", "Stop tracking" } }
    if not forever then
        menus[3] = { "recipe", "TRACKED_RECIPE_UPDATE", "Untrack recipe", "View recipe" }
        menus[4] = { "activity", "PERKS_ACTIVITIES_TRACKED_LIST_CHANGED", "Stop tracking", "View in log" }
    end
    for _, menu in ipairs(menus) do
        local kind, event, untrack, view = unpack(menu)
        local function List(id)
            listed.kind, listed.id = kind, id
            log = kind == "quest" and { { id = id, title = Name(id), watched = true } } or {}
            Fire(event)
            return assert(Seen(Name(id)), flavor .. ": probe: no row for the " .. kind)
        end
        did = {}
        local owner = List(71)
        Click(owner, "RightButton")
        assert(lastMenu.title == Name(71), flavor .. ": probe: the menu of the " .. kind)
        assert(List(72) == owner and owner:IsVisible(), flavor .. ": probe: the next " .. kind .. " took over the row")
        lastMenu[untrack]()
        if view then lastMenu[view]() end
        local acted, wanted = table.concat(did, ", "), kind .. " 71" .. (view and ", view " .. kind .. " 71" or "")
        assert(acted == wanted, ("%s: the menu of entry 71 acted on: %s"):format(flavor, acted))
    end
end

for _, forever in ipairs({ false, true }) do
    Run(forever)
    for fight = 1, #FIGHTS do Run(forever, fight) end
end
print("suite objective quest offers contract: passed")
