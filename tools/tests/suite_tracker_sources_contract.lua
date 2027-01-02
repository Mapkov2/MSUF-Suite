local root = assert(arg[1], "repository root required")
local flavor = arg[2] or "Mainline"
local sourceRoot = arg[3] or root
assert(flavor == "Mainline" or flavor == "Forever")
local forever = flavor == "Forever"
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local clock = Support.Clock(1000)

-- The Suite's objective tracker must draw what Blizzard's tracker lists in the
-- modules the first sources missed: the Traveler's Log, Endeavors, the
-- Adventure Guide's tracked collectibles and the zone's widget block. Each
-- source draws its entries, hides when nothing is tracked, refreshes on its
-- events only, follows its show setting and exists only where the client has
-- the content.

------------------------------------------------------------------ frame stand-ins
local function Widget(parent, fontString)
    local w = { parent = parent, shown = true, fontString = fontString }
    function w:CreateTexture() return Widget(self) end
    function w:CreateFontString() return Widget(self, true) end
    function w:GetParent() return self.parent end
    function w:SetParent(newParent) self.parent = newParent end
    function w:SetPoint(...) self.point = { ... } end
    function w:ClearAllPoints() end
    function w:SetAllPoints() end
    function w:AddRoleset(value) self.roleset = value end
    function w:SetSize(a, b) self.width, self.height = a, b end
    function w:SetWidth(a) self.width = a end
    function w:GetWidth() return self.width or 0 end
    function w:GetHeight() return self.height or 0 end
    function w:SetHeight(a) self.height = a end
    function w:SetScale(a) self.scale = a end
    function w:GetScale() return self.scale or 1 end
    function w:SetAlpha(value) self.alpha = value end
    function w:SetFrameStrata() end
    function w:SetClampedToScreen(value) self.clamped = value end
    function w:GetFrameLevel() return self.frameLevel or 0 end
    function w:SetFrameLevel(level) self.frameLevel = level end
    function w:EnableMouse(value) self.mouse = value end
    function w:EnableMouseWheel() end
    function w:RegisterForClicks(...) self.registeredClicks = { ... } end
    function w:RegisterForDrag() end
    function w:SetScript(key, fn) self[key] = fn end
    function w:GetScript(key) return self[key] end
    function w:HookScript(key, fn)
        local inherited = self[key]
        self[key] = function(...)
            if inherited then inherited(...) end
            fn(...)
        end
    end
    function w:SetAttribute(key, value)
        self.attributes = self.attributes or {}
        self.attributes[key] = value
    end
    function w:GetAttribute(key) return self.attributes and self.attributes[key] end
    -- A region keeps its vertex color when its texture changes; the client multiplies both.
    function w:SetColorTexture(red, green, blue) self.texture, self.solid = nil, { red, green, blue } end
    function w:SetTexture(asset) self.texture, self.solid = asset, nil end
    function w:SetHighlightTexture() end
    function w:SetHideCountdownNumbers() end
    function w:SetDrawEdge() end
    function w:SetCooldown(start, duration) self.duration = duration end
    function w:Clear() self.duration = nil end
    function w:IsVisible() return self.shown end
    function w:SetAtlas(asset) self.atlas = asset end
    function w:SetTexCoord() end
    function w:SetVertexColor(red, green, blue) self.tint = { red, green, blue } end
    function w:SetText(text)
        assert(not self.fontString or self.font, "FontString text assigned before font")
        self.text = text
    end
    function w:SetTextColor() end
    function w:SetJustifyH() end
    function w:SetWordWrap() end
    function w:SetFont(_, size) self.font = true; self.fontSize = size; return true end
    function w:GetStringHeight() return (self.fontSize or 12) + 2 end
    function w:GetStringWidth() return #(self.text or "") * (self.fontSize or 10) / 2 end
    function w:SetStatusBarTexture() end
    function w:SetStatusBarColor() end
    function w:SetMinMaxValues() end
    function w:SetValue() end
    function w:SetScrollChild() end
    function w:GetVerticalScrollRange() return 0 end
    function w:GetVerticalScroll() return 0 end
    function w:SetVerticalScroll() end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:SetShown(value) self.shown = value end
    function w:IsShown() return self.shown end
    return w
end
UIParent = Widget()
CreateFrame = function(_, _, parent, template)
    local frame = Widget(parent)
    if template == "QuestObjectiveItemButtonTemplate" then
        frame.icon, frame.HotKey, frame.Cooldown = Widget(frame), Widget(frame), Widget(frame)
        frame.NormalTexture = Widget(frame)
        frame.IsMouseOver = function() return true end
        frame.UnregisterAllEvents = function() end
        frame.OnClick = function(button) button.usedIndex = button:GetAttribute("questLogIndex") end
    elseif template == "InsecureActionButtonTemplate" then
        -- The client template handles the action before addon post-hooks.
        frame.OnClick = function(button, mouseButton)
            local action = button:GetAttribute("type")
            if action == "click" then
                local delegate = button:GetAttribute("clickbutton")
                if not delegate.HasAccessConstraints or (not delegate:HasAccessConstraints()
                    and not delegate:HasAnyForbiddenAspects(Enum.ForbiddenAspect.ScriptedInput)) then
                    delegate:Click(mouseButton or "LeftButton")
                end
            end
        end
    elseif template == "UIWidgetContainerTemplate" then
        function frame:RegisterForWidgetSet(id)
            self.widgetSetID = id
            self:SetSize(id and 250 or 0, id and 80 or 0)
        end
        function frame:HasAnyWidgetsShowing() return self.widgetSetID ~= nil end
    end
    return frame
end

------------------------------------------------------------------ client stand-ins
-- What the client currently reports; the tests change it and fire events.
local world = {
    log = {}, tasks = {}, trackingEnabled = true, types = { 0, 1, 3 }, tracked = { [0] = {}, [1] = {}, [3] = {} },
    targets = {}, widgetSet = 4321, widgetsShowing = false, zone = "Dornogal",
}
local reads = { log = 0, tasks = 0, collect = 0, achievements = 0, zone = 0 }
local opened, removed, lastMenu = {}, {}, nil
local combat, gamepad, watchToggle = false, false, false

local function Forbidden(name) return function() error(name .. " read on Forever", 2) end end
C_PerksActivities = forever and { GetTrackedPerksActivities = Forbidden("Traveler's Log") } or {
    GetTrackedPerksActivities = function()
        reads.log = reads.log + 1
        local ids = {}
        for id in pairs(world.log) do ids[#ids + 1] = id end
        table.sort(ids)
        return { trackedIDs = ids }
    end,
    GetPerksActivityInfo = function(id) return world.log[id] end,
    RemoveTrackedPerksActivity = function(id) removed.log = id end,
}
C_NeighborhoodInitiative = forever and { GetTrackedInitiativeTasks = Forbidden("Endeavors") } or {
    GetTrackedInitiativeTasks = function()
        reads.tasks = reads.tasks + 1
        local ids = {}
        for id in pairs(world.tasks) do ids[#ids + 1] = id end
        table.sort(ids)
        return { trackedIDs = ids }
    end,
    GetInitiativeTaskInfo = function(id) return world.tasks[id] end,
    RemoveTrackedInitiativeTask = function(id) removed.task = id end,
}
Enum = {
    ContentTrackingType = { Appearance = 0, Mount = 1, Achievement = 2, Decor = 3 },
    ContentTrackingTargetType = { JournalEncounter = 0, Vendor = 1, Achievement = 2, Profession = 3 },
    ContentTrackingResult = { Success = 0, DataPending = 1, Failure = 2 },
    ContentTrackingStopType = { Manual = 2 },
}
local types, targets, results = Enum.ContentTrackingType, Enum.ContentTrackingTargetType, Enum.ContentTrackingResult
world.superType, world.superID = nil, nil
C_ContentTracking = {
    GetCollectableSourceTypes = function()
        reads.collect = reads.collect + 1
        return world.types
    end,
    GetTrackedIDs = function(trackableType)
        if trackableType == types.Achievement then
            reads.achievements = reads.achievements + 1
            return {}
        end
        return world.tracked[trackableType]
    end,
    GetCurrentTrackingTarget = function(trackableType, id)
        local target = world.targets[trackableType * 1000 + id]
        if target then return target.targetType, target.targetID end
    end,
    GetTitle = function(trackableType, id) return world.targets[trackableType * 1000 + id].title end,
    GetObjectiveText = function(targetType, targetID, includeHyperlinks)
        assert(includeHyperlinks == false, "the rows draw no hyperlinks")
        return world.objectives and world.objectives[targetType * 1000 + targetID]
    end,
    GetBestMapForTrackable = function(trackableType, id)
        local target = world.targets[trackableType * 1000 + id]
        return target.mapResult or results.Success, target.mapID or 2214
    end,
    IsNavigable = function() return results.Success, true end,
    GetWaypointText = function() return "Dock 4" end,
    StopTracking = function(trackableType, id, stopType) removed.content = { trackableType, id, stopType } end,
}
ContentTrackingUtil = {
    IsContentTrackingEnabled = function() return world.trackingEnabled end,
    MakeCombinedID = function(trackableType, id) return id * 1000 + trackableType end,
    OpenMapToTrackable = function() error("the Suite wrote the world map's id from its own call") end,
}
C_SuperTrack = {
    GetSuperTrackedQuestID = function() return 0 end,
    GetSuperTrackedContent = function() return world.superType, world.superID end,
}
C_UIWidgetManager = { GetObjectiveTrackerWidgetSetID = function() return world.widgetSet end }
ObjectiveTrackerUIWidgetContainer = Widget(UIParent)
function ObjectiveTrackerUIWidgetContainer:HasAnyWidgetsShowing()
    reads.zone = reads.zone + 1
    return world.widgetsShowing
end
GetRealZoneText = function() return world.zone end
-- Neutral answers of the sources the tests do not exercise.
C_Scenario = { IsInScenario = function() return false end }
C_QuestLog = { IsFailed = function() return false end, GetNumQuestWatches = function() return 0 end, GetQuestsOnMap = function() end }
C_TradeSkillUI = { GetRecipesTracked = function()
    assert(not forever, "Forever must not read Retail recipe tracking")
    return {}
end }
GetAchievementInfo = function() return nil end
IsModifiedClick = function(binding) return binding == "QUESTWATCHTOGGLE" and watchToggle end
IsShiftKeyDown = function() return false end
-- The windows the rows open, each recording its call.
EncounterJournal_LoadUI = function() opened.journalLoads = (opened.journalLoads or 0) + 1 end
MonthlyActivitiesFrame_OpenFrameToActivity = function(id) opened.log = id end
HousingFramesUtil = { OpenFrameToTaskID = function(id) opened.task = id end }
ShowAchievementFrameForAchievement = function(id) opened.achievement = id end
ProfessionsUtil = { OpenProfessionFrameToRecipe = function(id)
    opened.profession = id
    return world.professionOpens
end }
TransmogUtil = { OpenCollectionToItem = function(id) opened.collection = id end }
UIErrorsFrame = { AddExternalErrorMessage = function(_, text) opened.error = text end }
GameTooltip = { IsOwned = function() return false end, SetOwner = function() end, SetText = function(_, text) GameTooltip.text = text end, Show = function() end }
-- Blizzard's global strings.
PROFESSIONS_TRACKER_HEADER_PROFESSION = "Professions"
OBJECTIVES_VIEW_IN_TRAVELERS_LOG, OBJECTIVES_VIEW_IN_ENDEAVORS_TAB = "View in Traveler's Log", "View in Endeavors"
CONTENT_TRACKING_OPEN_JOURNAL_OPTION, OBJECTIVES_STOP_TRACKING = "View in collection", "Stop tracking"
CONTENT_TRACKING_RETRIEVING_INFO = "Retrieving info"
CONTENT_TRACKING_LOCATION_UNAVAILABLE, CONTENT_TRACKING_ROUTE_UNAVAILABLE = "Location unavailable", "Route unavailable"
OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "Next: %s"
ADVENTURE_TRACKING_OPEN_PROFESSION_ERROR_TEXT = "Cannot open the profession"
hooksecurefunc = function(object, method, callback)
    local original = assert(object[method], method .. " is not a function of the hooked object")
    object[method] = function(self, ...)
        local result = { original(self, ...) }
        callback(self, ...)
        return unpack(result)
    end
end
-- Blizzard's tracker and the module whose layout pass the zone group follows.
ObjectiveTrackerFrame = Widget(UIParent)
function ObjectiveTrackerFrame:GetChildren() end
function ObjectiveTrackerFrame:AddModule() end
if forever then
    function ObjectiveTrackerFrame:FocusGamepad() end
    function ObjectiveTrackerFrame:UnfocusGamepad() end
end
UIWidgetObjectiveTracker = Widget(UIParent)
function UIWidgetObjectiveTracker:MarkDirty() end
QuestObjectiveTracker = { AddAutoQuestPopUp = function() end, RemoveAutoQuestPopUp = function() end }
GetNumAutoQuestPopUps = function() return 0 end

------------------------------------------------------------------ the Suite's side
local secret = {}
local suite = { Client = { isMainline = true, isForever = forever }, Suite = { instances = {}, catalog = {}, editMode = false },
    Safety = { IsForbidden = function(frame) return frame.unusable == "forbidden" end }, IsCombatLocked = function() return combat end,
    InCombat = function() return combat end,
    IsSecret = function(value) return value == secret end, RestrictedNotice = function() return "restricted" end,
    HUDTextArgs = function() end, Shape = { Family = function() return "square" end } }
local S = suite.Suite
local platform = Support.LoadPlatform(root)
suite.Safety.HideOwnedTooltip, S.ApplyHUDLayer = platform.Safety.HideOwnedTooltip, platform.ApplyHUDLayer
Support.IconSampling(root, S)
S.Public = function(value) return value ~= secret end
S.Number = function(value) return S.Public(value) and type(value) == "number" and value == value end
S.Finite = function(value) return S.Number(value) and value > -math.huge and value < math.huge end
S.PublicText = function(value) return S.Public(value) and type(value) == "string" and value ~= "" and value or nil end
S.Text = function(value) return value end
S.BlizzardText = function(_, fallback) return fallback end
S.Dispatch = function(callback, ...)
    return callback(...)
end
S.CreateFrame = CreateFrame
S.CreateTexture = function(parent) return parent:CreateTexture() end
S.CreateFontString = function(parent, _, _, template)
    local label = parent:CreateFontString()
    label.font = template
    return label
end
S.PublicField = function(t, key)
    if S.Public(t) and type(t) == "table" and S.Public(t[key]) then return t[key] end
end
S.KeyText = function(k) return k or "" end
GetBindingKey = function() return "F" end
GetQuestLogSpecialItemCooldown = function() return 1, 15, 1 end
canaccesstable = function(t) return t ~= secret end
Enum.UIMapType = { Zone = 3 }
C_Map = { GetBestMapForUnit = function() return 10 end, GetMapInfo = function() return { mapType = 3 } end,
    GetUserWaypoint = function() end }
GetQuestUiMapID = function(id) return id == 41 and 10 or 20 end
S.SetStyledFont = function(widget, path, size) widget:SetFont(path, size) end
S.ResolveFont = function(key) return key ~= "" and key or nil end
S.GlobalFontPath = function() return "Interface\\AddOns\\Test\\SuiteFont.ttf" end
S.RGB = function(hex)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
S.ClockText = function(seconds) return tostring(seconds) end
S.Install = function(id, module) S.instances[id] = module end
S.Config = function(id) return S.instances[id].config end
S.GamepadUI = function() return gamepad end
S.CanOpenNativeWindow = function() return not combat and not gamepad end
S.ShowPanel = function(panel) opened.panel = panel return true end
S.PanelButton = function() return nil end
S.Print = function(text) opened.notice = text end
S.ContextMenu = function(owner, build)
    local function Menu()
        local menu = { buttons = {}, enabled = {}, submenus = {} }
        function menu:CreateTitle(title) self.title = title end
        function menu:CreateButton(label, action)
            self.buttons[#self.buttons + 1] = label
            self.buttons[label] = action
            local child = Menu()
            self.submenus[label] = child
            child.SetEnabled = function(_, value) self.enabled[label] = value end
            return child
        end
        return menu
    end
    local menu = Menu()
    build(owner, menu)
    lastMenu = menu
end
local moduleStates, character = {}, {}
S.CharacterData = function(id)
    character[id] = character[id] or {}
    return character[id]
end
S.ModuleState = function(id)
    moduleStates[id] = moduleStates[id] or {}
    return moduleStates[id]
end
suite.Public, suite.Finite, suite.Number = S.Public, S.Finite, S.Number
suite.Dispatch = S.Dispatch
MSUFSuite = suite
local TimerContext = Support.ModuleTimers(root, S, suite)
local private = { NS = suite, Suite = S }
assert(loadfile(root .. "/MSUF_Suite/Core/GlowBorder.lua"))("MSUF_Suite", suite)
for _, file in ipairs({ "QuestObjectiveLabel", "ObjectivesData", "ObjectivesQuestLog", "ObjectivesArrangement", "ObjectivesContent", "ObjectivesDetails",
    "ObjectivesActions", "ObjectivesAuctionator", "ObjectivesContentActions", "ObjectivesRows", "ObjectivesVoice", "ObjectivesViews", "ObjectivesTravel", "ObjectivesItems",
    "ObjectivesTracker", "Objectives" }) do
    assert(loadfile(dofile(sourceRoot .. "/tools/tests/runtime_files.lua")(sourceRoot, file) .. ".lua"))("MSUF_Suite_Modules", private)
end
local O = private.Objectives
local tracker = S.instances.objectives

local function Context()
    local ctx = TimerContext("objectives", tracker, { events = {}, hidden = {}, saved = {} })
    function ctx:Event(event, callback) self.events[event] = callback end
    function ctx:RemoveEvent(event) self.events[event] = nil end
    function ctx:Callback(event, callback) self[event] = callback end
    function ctx:RemoveCallback(event) self[event] = nil end
    function ctx:Skin() return nil end
    function ctx:HideControl(frame, value) self.hidden[frame] = value end
    function ctx:Scale() end
    function ctx:RestoreProperty() end
    return ctx
end

local catalogConfig, catalogNS = Support.CatalogDefaults(root, "objectives", "HUD", suite.Client)
local rules = catalogNS.SuiteCatalog.objectives.rules
assert(catalogConfig.animateQuestCollapse == true, "quest fold animation must default to on")

------------------------------------------------------------------ helpers
local function Fire(event, ...)
    local callback = assert(tracker.context.events[event], event .. " is not registered")
    callback(tracker, event, ...)
    clock.Frame()
end

local function Row(key) return tracker.rows[key] end

local function Snapshot()
    local copy = {}
    for key, value in pairs(reads) do copy[key] = value end
    return copy
end

-- Fires an event and requires that exactly the named sources were read again.
local function ExpectReads(label, changed, fire)
    local before = Snapshot()
    fire()
    for key, value in pairs(reads) do
        local expected = before[key] + (changed[key] and 1 or 0)
        assert(value == expected, string.format("%s: %s read %d times, expected %d", label, key,
            value - before[key], expected - before[key]))
    end
end

local function Activity(id, name, requirements)
    return { ID = id, activityName = name, completed = false, requirementsList = requirements }
end

------------------------------------------------------------------ the guard over Blizzard's modules
-- Blizzard's modules, from the fixture, and the Suite source that draws each
-- (the campaign quests are the quests source's campaign group).
local COVERED = {
    ScenarioObjectiveTracker = "scenario", UIWidgetObjectiveTracker = "zone",
    CampaignQuestObjectiveTracker = "quests", QuestObjectiveTracker = "quests",
    AdventureObjectiveTracker = "collectibles", AchievementObjectiveTracker = "achievements",
    MonthlyActivitiesObjectiveTracker = "travelersLog", InitiativeTasksObjectiveTracker = "endeavors",
    ProfessionsRecipeTracker = "recipes", BonusObjectiveTracker = "bonus", WorldQuestObjectiveTracker = "world",
}
-- Sources a client lacks because its game has no such content.
local RETAIL_ONLY = { recipes = true, travelersLog = true, endeavors = true }
local active = {}
for _, source in ipairs(O.SOURCES) do active[source] = true end
local fixture = dofile(root .. "/tools/fixtures/blizzard_objective_tracker_modules.lua")
local seen = {}
for ref, list in pairs(fixture) do
    assert(#list > 0, ref .. " lists no Blizzard tracker module")
    for _, name in ipairs(list) do
        seen[name] = true
        local source = COVERED[name]
        assert(source, ref .. ": Blizzard's tracker has a module the Suite does not draw: " .. name
            .. " (add a source to ObjectivesContent.lua, then list it in COVERED)")
        assert(active[source] or (forever and RETAIL_ONLY[source]),
            name .. " is not drawn by the Suite on " .. flavor .. ": source " .. source .. " is missing")
    end
end
for name in pairs(COVERED) do assert(seen[name], "COVERED lists a module Blizzard no longer registers: " .. name) end
for source in pairs(RETAIL_ONLY) do
    assert((active[source] == true) == not forever, source .. " must exist exactly where the game has its content")
end

------------------------------------------------------------------ the catalog
for _, key in ipairs({ "showCollectibles", "showZoneEvents" }) do
    assert(rules[key] and rules[key].section == "content" and catalogConfig[key] == true,
        key .. " must be a content setting that restores the group by default")
end
for _, key in ipairs({ "showTravelersLog", "showEndeavors" }) do
    assert((rules[key] ~= nil) == not forever, key .. " must be offered on Retail only")
    if not forever then assert(rules[key].section == "content" and catalogConfig[key] == true, key .. " must default on") end
end

------------------------------------------------------------------ enable: draws what is tracked
world.log[701] = Activity(701, "Slay the Dragons", {
    { completed = false, requirementText = "3 / 5 Dragons slain" },
    { completed = true, requirementText = "Find the nest" },
})
world.log[702] = { ID = 702, activityName = "Already done", completed = true, requirementsList = {} }
world.tasks[55] = { ID = 55, taskName = "Plant the garden", completed = false,
    requirementsList = { { completed = false, requirementText = "2 / 4 Seeds" } } }
world.tracked[types.Appearance] = { 9001 }
world.tracked[types.Mount] = { 12 }
world.tracked[types.Decor] = { 5, 6 }
world.targets[types.Appearance * 1000 + 9001] = { targetType = targets.Vendor, targetID = 77, title = "Mythic Helm" }
world.targets[types.Mount * 1000 + 12] = { targetType = targets.Achievement, targetID = 6006, title = "Drake Reins" }
world.targets[types.Decor * 1000 + 5] = { targetType = targets.Vendor, targetID = 78, title = "Garden Gnome",
    mapResult = results.Failure }
world.targets[types.Decor * 1000 + 6] = { targetType = targets.JournalEncounter, targetID = 90, title = "Trophy Rug",
    mapResult = results.DataPending }
world.objectives = { [targets.Vendor * 1000 + 77] = "Buy from Brann", [targets.Achievement * 1000 + 6006] = "Earn Drake Rider",
    [targets.Vendor * 1000 + 78] = "Buy from Gnomo", [targets.JournalEncounter * 1000 + 90] = "Defeat Rugsy" }
world.widgetsShowing = true

tracker.context = Context()
tracker.config = catalogConfig
tracker.config.showWorldQuests, tracker.config.showBonus, tracker.config.showScenario = false, false, false
-- The enabled preset needs the quest log count on a newly created header.
tracker.config.showQuestLogCount = true
C_QuestLog.GetNumQuestLogEntries = function() return 0, 12 end
C_QuestLog.GetMaxNumQuests = function() return 175 end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
tracker:Enable()
assert(tracker.host.clamped, "the tracker can move outside the screen")
assert(tracker.count.text == "12/40", "the first render did not show the quest log count")
tracker.config.showQuestLogCount = false
tracker:Refresh()

local function Entry(group, id) return assert(Row("entry:" .. group .. ":" .. id), group .. " entry " .. id .. " not drawn") end
local function Line(group, id, index)
    return assert(Row("line:" .. group .. ":" .. id .. ":" .. index), group .. " line " .. index .. " not drawn")
end

if not forever then
    assert(Row("section:travelersLog").text.text == "TRAVELER'S LOG", "no Traveler's Log group heading")
    assert(Entry("travelersLog", 701).text.text == "Slay the Dragons")
    assert(Line("travelersLog", 701, 1).text.text == "3/5 Dragons slain", "requirement text is not tidied")
    assert(not Row("line:travelersLog:701:2"), "a completed requirement is still listed")
    assert(not Row("entry:travelersLog:702"), "a completed activity is still listed")
    assert(Row("section:endeavors").text.text == "ENDEAVORS")
    assert(Line("endeavors", 55, 1).text.text == "2/4 Seeds")
else
    assert(not Row("section:travelersLog") and not Row("section:endeavors"), "Forever drew Retail-only groups")
end
assert(Row("section:collectibles").text.text == "COLLECTIBLES")
assert(Entry("collectibles", 9001000).text.text == "Mythic Helm")
assert(Line("collectibles", 9001000, 1).text.text == "Buy from Brann")
assert(not Row("line:collectibles:9001000:2"), "a route line appeared without a super-tracked trackable")
assert(Line("collectibles", 12001, 1).text.text == "Earn Drake Rider" and not Row("line:collectibles:12001:2"),
    "a target without a route got a route line")
assert(Line("collectibles", 5003, 2).text.text == "Location unavailable", "missing location is not explained")
assert(Line("collectibles", 6003, 1).text.text == "Defeat Rugsy" and not Row("line:collectibles:6003:2"),
    "pending location data got a route line")
assert(Row("section:zone").text.text == "ZONE EVENT" and Entry("zone", 0).text.text == "Dornogal")
assert(Entry("zone", 0).scenarioHeader and Entry("zone", 0).scenarioHeader.widgetSetID == world.widgetSet,
    "the zone widgets are not drawn through a container of their set")
assert(tracker.host.shown and tracker.count.text == (forever and "5" or "7"), "the heading counts the new entries")

-- Group order follows Blizzard's modules.
local order = { "zone", "collectibles", "travelersLog", "endeavors" }
local previous = -1
for _, group in ipairs(order) do
    local section = Row("section:" .. group)
    if section then
        assert(section.layoutY > previous, group .. " is out of Blizzard's module order")
        previous = section.layoutY
    end
end

-- The rows are not quests: no quest tooltip, quest click or quest icon.
local helm = Entry("collectibles", 9001000)
assert(helm.questID == nil and helm.achievementID == nil and helm.contentID == 9001 and helm.contentType == types.Appearance,
    "a collectible row carries the identity of a quest")
assert(Entry("zone", 0).mouse == false and Entry("zone", 0).contentID == nil, "the zone widgets answer clicks")

------------------------------------------------------------------ clicks
local function Click(row, button)
    if row.PreClick then row.PreClick(row, button or "LeftButton") end
    row.OnClick(row, button or "LeftButton")
end

if not forever then
    local log = Entry("travelersLog", 701)
    Click(log)
    assert(opened.log == 701 and opened.journalLoads == 1, "a Traveler's Log row did not open its activity")
    Click(Line("travelersLog", 701, 1))
    assert(opened.journalLoads == 2, "a requirement line does not act like its activity")
    opened.log, opened.journalLoads = nil, nil
    combat = true
    Click(log)
    assert(opened.log == nil and opened.notice == "restricted", "the Traveler's Log opened in combat")
    combat, gamepad = false, true
    opened.notice = nil
    Click(log)
    assert(opened.log == nil, "the Traveler's Log opened from the Suite under the Gamepad UI")
    gamepad = false
    watchToggle = true
    Click(log)
    assert(removed.log == 701 and opened.log == nil, "the watch-toggle click did not stop tracking the activity")
    watchToggle = false
    Click(log, "RightButton")
    assert(lastMenu.title == "Slay the Dragons" and lastMenu.buttons[1] == "View in Traveler's Log"
        and lastMenu.buttons[2] == "Stop tracking" and lastMenu.enabled["View in Traveler's Log"] == true)
    lastMenu.buttons["View in Traveler's Log"]()
    assert(opened.log == 701)
    removed.log = nil
    lastMenu.buttons["Stop tracking"]()
    assert(removed.log == 701, "the menu did not stop tracking the activity")
    Click(Entry("endeavors", 55))
    assert(opened.task == 55, "an Endeavors row did not open its task")
    Click(Entry("endeavors", 55), "RightButton")
    assert(lastMenu.buttons[1] == "View in Endeavors" and lastMenu.buttons[2] == "Stop tracking")
    lastMenu.buttons["Stop tracking"]()
    assert(removed.task == 55, "the menu did not stop tracking the task")
end
-- A map target opens from Blizzard's own block header (AdventureObjectiveTracker).
Enum.ForbiddenAspect = { ScriptedInput = 64 }
local blocks, headerClicks = {}, 0
AdventureObjectiveTracker = { GetExistingBlock = function(_, id) return blocks[id] end }
local function Block(trackableType, id)
    local block = { used = true, trackableType = trackableType, trackableID = id, HeaderButton = Widget() }
    function block.HeaderButton:HasAccessConstraints() return self.unusable == "constrained" end
    function block.HeaderButton:HasAnyForbiddenAspects(aspect)
        assert(aspect == Enum.ForbiddenAspect.ScriptedInput)
        return self.unusable == "scripted"
    end
    function block.HeaderButton:IsEnabled() return self.unusable ~= "disabled" end
    function block.HeaderButton:Click(button)
        if not self:IsEnabled() then return end
        assert(button == "LeftButton")
        headerClicks, opened.map = headerClicks + 1, { block.trackableType, block.trackableID }
    end
    blocks[id * 1000 + trackableType] = block
    return block
end
local helmBlock = Block(types.Appearance, 9001)
Click(helm)
assert(headerClicks == 1 and opened.map[1] == types.Appearance and opened.map[2] == 9001 and not opened.panel,
    "a vendor collectible did not open its map from Blizzard's header")
-- Without a header that shows this collectible the map opens on the player's zone.
for _, case in ipairs({ { "used", nil, true }, { "trackableID", 9002, 9001 }, { "trackableType", types.Mount, types.Appearance } }) do
    helmBlock[case[1]], opened.panel = case[2], nil
    Click(helm)
    assert(headerClicks == 1 and opened.panel == "worldMap", "a block with a wrong " .. case[1] .. " took the click")
    helmBlock[case[1]] = case[3]
end
helmBlock.HeaderButton:Hide()
opened.panel = nil
Click(helm)
assert(headerClicks == 1 and opened.panel == "worldMap", "a hidden header took the click")
helmBlock.HeaderButton:Show()
for _, state in ipairs({ "constrained", "scripted", "disabled", "forbidden" }) do
    helmBlock.HeaderButton.unusable, opened.panel = state, nil
    Click(helm)
    assert(headerClicks == 1 and opened.panel == "worldMap", "lost the fallback for a " .. state .. " header")
end
helmBlock.HeaderButton.unusable = nil
for _, key in ipairs({ "used", "trackableID", "trackableType", "HeaderButton" }) do
    local previous = helmBlock[key]
    helmBlock[key], opened.panel = secret, nil
    Click(helm)
    assert(headerClicks == 1 and opened.panel == "worldMap", "a restricted " .. key .. " took the click")
    helmBlock[key] = previous
end
combat, opened.panel, opened.notice = true, nil, nil
Click(helm)
assert(headerClicks == 1 and not opened.panel and opened.notice == "restricted", "a collectible opened the map in combat")
combat = false
Block(types.Mount, 12)
Click(Entry("collectibles", 12001))
assert(opened.achievement == 6006 and headerClicks == 1, "an achievement target did not open the achievement")
world.targets[types.Mount * 1000 + 12].targetType, world.targets[types.Mount * 1000 + 12].targetID = targets.Profession, 321
Click(Entry("collectibles", 12001))
assert(opened.profession == 321 and opened.error == "Cannot open the profession" and headerClicks == 1,
    "a failed profession open is not reported")
Click(helm, "RightButton")
assert(lastMenu.buttons[1] == "View in collection" and lastMenu.buttons[2] == "Stop tracking",
    "an appearance menu lacks Blizzard's two entries")
lastMenu.buttons["View in collection"]()
assert(opened.collection == 9001)
lastMenu.buttons["Stop tracking"]()
assert(removed.content[1] == types.Appearance and removed.content[2] == 9001 and removed.content[3] == 2,
    "the menu did not stop tracking the appearance manually")
Click(Entry("collectibles", 12001), "RightButton")
assert(#lastMenu.buttons == 1 and lastMenu.buttons[1] == "Stop tracking", "a mount menu offers the appearance window")
watchToggle = true
removed.content = nil
Click(helm)
assert(removed.content and removed.content[2] == 9001 and headerClicks == 1,
    "the watch-toggle click did not stop tracking the collectible")
watchToggle = false

------------------------------------------------------------------ events refresh their own sources
world.superType, world.superID = types.Appearance, 9001
ExpectReads("super tracking", { collect = true }, function() Fire("SUPER_TRACKING_CHANGED") end)
assert(Line("collectibles", 9001000, 2).text.text == "Next: Dock 4", "the super-tracked waypoint line is missing")
world.superType = nil
ExpectReads("unrelated quest event", {}, function() Fire("QUEST_LOG_UPDATE") end)
ExpectReads("achievement tracking", { achievements = true }, function()
    Fire("CONTENT_TRACKING_UPDATE", types.Achievement, 5, true)
end)
ExpectReads("collectible tracking", { collect = true }, function()
    Fire("CONTENT_TRACKING_UPDATE", types.Mount, 12, false)
end)
for _, event in ipairs({ "TRACKING_TARGET_INFO_UPDATE", "TRACKABLE_INFO_UPDATE", "CONTENT_TRACKING_IS_ENABLED_UPDATE" }) do
    ExpectReads(event, { collect = true }, function() Fire(event) end)
end
for _, event in ipairs({ "PERKS_ACTIVITIES_TRACKED_UPDATED", "PERKS_ACTIVITIES_TRACKED_LIST_CHANGED", "PERKS_ACTIVITY_COMPLETED" }) do
    if forever then
        assert(tracker.context.events[event] == nil, "Forever listens to " .. event)
    else
        ExpectReads(event, { log = true }, function() Fire(event) end)
    end
end
for _, event in ipairs({ "INITIATIVE_TASKS_TRACKED_UPDATED", "INITIATIVE_TASKS_TRACKED_LIST_CHANGED", "NEIGHBORHOOD_INITIATIVE_UPDATED" }) do
    if forever then
        assert(tracker.context.events[event] == nil, "Forever listens to " .. event)
    else
        ExpectReads(event, { tasks = true }, function() Fire(event) end)
    end
end
-- Blizzard's widget block marks itself dirty after laying its container out.
ExpectReads("widget layout", { zone = true }, function() UIWidgetObjectiveTracker:MarkDirty() clock.Frame() end)
-- A new area reads every source again.
local everything = { collect = true, achievements = true, zone = true, log = not forever, tasks = not forever }
ExpectReads("new area", everything, function() Fire("ZONE_CHANGED_NEW_AREA") end)

------------------------------------------------------------------ hide when nothing is tracked
-- The zone block leaves first, so its row reaches the pool before the content rows do.
world.widgetsShowing = false
UIWidgetObjectiveTracker:MarkDirty()
clock.Frame()
assert(not Row("section:zone") and tracker.sources.zone.count == 0, "the zone block stays after its widgets are gone")
if not forever then
    world.log[701] = nil
    Fire("PERKS_ACTIVITIES_TRACKED_LIST_CHANGED", 701, false)
    assert(not Row("section:travelersLog") and tracker.sources.travelersLog.count == 0, "an empty Traveler's Log still shows")
    world.log[701] = Activity(701, "Slay the Dragons", {})
    Fire("PERKS_ACTIVITIES_TRACKED_LIST_CHANGED", 701, true)
    assert(Entry("travelersLog", 701) and not Row("line:travelersLog:701:1"), "an activity without open requirements has lines")
    world.log[701], world.tasks[55] = nil, nil
    Fire("PERKS_ACTIVITIES_TRACKED_LIST_CHANGED", 701, false)
    Fire("INITIATIVE_TASKS_TRACKED_LIST_CHANGED", 55, false)
    assert(not Row("section:travelersLog") and not Row("section:endeavors"))
end
world.trackingEnabled = false
Fire("CONTENT_TRACKING_IS_ENABLED_UPDATE")
assert(not Row("section:collectibles"), "collectibles show while content tracking is off")
world.trackingEnabled = true
world.tracked = { [0] = {}, [1] = {}, [3] = {} }
Fire("CONTENT_TRACKING_UPDATE", types.Appearance, 9001, false)
assert(not Row("section:collectibles") and tracker.sources.collectibles.count == 0, "empty collectibles still show")
assert(tracker.count.text == "0" and not tracker.host.shown, "the tracker stays visible with nothing to show")
-- The zone block takes a pooled entry row that held a collectible: the old action must not stay on it.
assert(#tracker.freeRows > 0)
world.widgetsShowing = true
UIWidgetObjectiveTracker:MarkDirty()
clock.Frame()
assert(Entry("zone", 0).contentID == nil and Entry("zone", 0).contentType == nil, "a pooled row kept its collectible action")
world.tracked[types.Appearance] = { 9001 }

------------------------------------------------------------------ show settings
local SETTINGS = {
    { key = "showCollectibles", read = "collect", section = "section:collectibles", event = "TRACKABLE_INFO_UPDATE" },
    { key = "showZoneEvents", read = "zone", section = "section:zone", event = "ZONE_CHANGED_NEW_AREA" },
}
if not forever then
    world.log[701] = Activity(701, "Slay the Dragons", { { completed = false, requirementText = "1 / 2 Eggs" } })
    world.tasks[55] = { ID = 55, taskName = "Plant the garden", completed = false, requirementsList = {} }
    SETTINGS[#SETTINGS + 1] = { key = "showTravelersLog", read = "log", section = "section:travelersLog",
        event = "PERKS_ACTIVITIES_TRACKED_UPDATED" }
    SETTINGS[#SETTINGS + 1] = { key = "showEndeavors", read = "tasks", section = "section:endeavors",
        event = "NEIGHBORHOOD_INITIATIVE_UPDATED" }
end
tracker.config.showAchievements = false
Fire("TRACKABLE_INFO_UPDATE")
for _, setting in ipairs(SETTINGS) do
    tracker:Refresh()
    assert(Row(setting.section), setting.section .. " is missing with its setting on")
    tracker.config[setting.key] = false
    tracker:Refresh()
    assert(not Row(setting.section), setting.key .. " off still shows the group")
    local before = reads[setting.read]
    Fire(setting.event)
    assert(reads[setting.read] == before, setting.key .. " off still reads the client")
    tracker.config[setting.key] = true
    tracker:Refresh()
    assert(Row(setting.section), setting.key .. " on did not bring the group back")
end

------------------------------------------------------------------ quest log presentation and docking
do
    local accepted = 12
    local log = {
        { isHeader = true, title = "Duskwood" },
        { questID = 41, title = "The Night Watch", frequency = 1 },
        { isHeader = true, title = "The Stockade" },
        { questID = 42, title = "The Fury Runs Deep" },
    }
    Enum.QuestTag = { Dungeon = 81 }
    Enum.QuestClassification = { Normal = 1, Campaign = 2, Calling = 3, Recurring = 4, Legendary = 5, Important = 6, Meta = 7 }
    C_QuestInfoSystem = { GetQuestClassification = function() return 1 end }
    C_LFGList = C_LFGList or {}
    C_LFGList.GetActivityIDForQuestID = function() end
    C_QuestLog.GetNumQuestWatches = function() return 2 end
    C_QuestLog.GetQuestIDForQuestWatchIndex = function(index) return 40 + index end
    C_QuestLog.GetNumQuestLogEntries = function() return #log, accepted end
    C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
    C_QuestLog.GetInfo = function(index) return log[index] end
    C_QuestLog.GetLogIndexForQuestID = function(id) return (id - 40) * 2 end
    C_QuestLog.GetTitleForQuestID = function(id) return log[(id - 40) * 2].title end
    C_QuestLog.IsComplete = function() return false end
    local slain = 2
    C_QuestLog.GetQuestObjectives = function(id)
        return id == 41 and {
            { text = "Skeletons slain: " .. slain .. "/5", type = "monster", numFulfilled = slain, numRequired = 5 },
            { text = "1/2 Ribs collected", type = "item", numFulfilled = 1, numRequired = 2 },
            { text = "Investigate section 1/2", type = "event", numFulfilled = secret, numRequired = 2 },
        } or {}
    end
    C_QuestLog.GetQuestDifficultyLevel = function(id) return id == 41 and 24 or 28 end
    C_QuestLog.GetQuestTagInfo = function(id) return id == 42 and { tagID = 81 } or nil end
    GetQuestDifficultyColor = function() return { r = 1, g = .5, b = 0 } end
    -- The ID helper calls QuestCache:Get even with explicit overrides. A cold
    -- entry would be created by the HUD and reused by Blizzard's map pins.
    QuestCache = { objects = {}, Get = function() error("HUD touched Blizzard's quest object cache") end }
    QuestUtil = {
        QuestShowsItemByIndex = function(index) return index == 2 end,
        GetQuestIconActiveForQuestID = function(id) return QuestCache:Get(id) end,
        GetQuestIconActive = function(complete, legendary, frequency, recurring, campaign, calling, important, meta)
            assert(type(complete) == "boolean" and frequency ~= secret)
            if complete then return "quest-turn-in", false end
            if campaign then return "quest-campaign", true end
            if frequency == 1 and not meta then return "quest-daily", true end
            return "quest-ongoing", true
        end,
    }
    GetQuestLogSpecialItemInfo = function() return "item:8763", 1234 end

    local played
    VoiceOver = { QuestOverlayUI = {
        ShowsTrackerButton = function(_, id) return id == 41 end,
        BindPlayButton = function(_, button, id)
            button:SetScript("OnClick", function() played = id end)
        end,
    } }

    local footer = Widget(UIParent)
    local anchor = footer
    S.MinimapDock = { Anchor = function() return anchor end, mapChanged = "mapChanged", footerChanged = "footerChanged" }
    S.Apply = function() tracker:Refresh() end
    local config = tracker.config
    config.groupQuestsByHeader, config.showDungeonBadge, config.showQuestLogCount = true, true, true
    config.showQuestLevel, config.questDifficultyColor, config.compactQuestRows = true, true, true
    config.width, config.showQuestItems, config.showTimers, config.questIconStyle = 220, true, false, 3
    config.questProgressColumn = true
    config.dockBelowMinimap, config.minimapDockGap = true, 13
    tracker:Refresh()
    assert(tracker.host.point[2] == footer and tracker.host.point[5] == -13, "tracker did not follow the footer")
    assert(Row("section:questLog:Duskwood") and Row("section:questLog:The Stockade"))
    assert(Entry("quests", 41).text.text == "|cffff8000[24] The Night Watch|r")
    local row = Entry("quests", 41)
    assert(row.questIcon.atlas == "quest-daily", "native recurring quest symbol lost its frequency")
    local voice, collapse, itemButton = row.voiceButton, row.collapse, row.itemButton
    assert(voice.mouse and voice.shown and collapse.shown and itemButton.shown)
    assert(voice.point[5] == 0 and voice.height < row.height, "Play overflowed the compact row vertically")
    local textRight = row.text.point[4] + row.text.width
    assert(textRight < row.width + voice.point[4] - voice.width, "Play overlapped the quest title")
    assert(voice.point[4] < collapse.point[4] - collapse.width, "Play overlapped the collapse button")
    assert(collapse.point[4] < itemButton.point[4] - itemButton.width, "Collapse overlapped the quest item")
    Click(voice)
    assert(played == 41 and collapse.shown and Row("entry:quests:41"), "Play opened or folded the quest")
    assert(not Entry("quests", 42).voiceButton, "an unvoiced quest grew a Play button")
    local dungeon = Entry("quests", 42)
    assert(dungeon.questIcon.shown and dungeon.questBadge.shown and dungeon.questBadge.text == "Dungeon",
        "the native quest icon hid the dungeon badge")
    local objective = Row("line:quests:41:1")
    assert(objective.text.text == "Skeletons slain" and objective.questProgress.text == "2/5")
    assert(objective.text.point[4] == row.text.point[4], "the objective did not align with its quest title")
    assert(objective.text.point[4] + objective.text.width < objective.width + objective.questProgress.point[4]
        - objective.questProgress:GetStringWidth(), "the progress counter overlapped the objective text")
    local prefix = Row("line:quests:41:2")
    assert(prefix.text.text == "Ribs collected" and prefix.questProgress.text == "1/2")
    local restricted = Row("line:quests:41:3")
    assert(restricted.text.text == "Investigate section 1/2" and not restricted.questProgress)
    assert(tracker.count.text == "12/40", "watched activity count replaced actual quest log usage")
    accepted, slain = 13, 3
    Fire("QUEST_LOG_UPDATE")
    assert(tracker.count.text == "13/40")
    assert(objective.questProgress.text == "3/5", "progress changes did not repaint the counter")
    suite.TrackerHeadingArt = catalogNS.TrackerHeadingArt
    config.illustratedGroupHeadings, config.showQuestObjectiveIcons, config.groupUnderlines = true, true, true
    -- This mock usually counts every byte of a texture escape as a separate character.
    function objective.questProgress:GetStringWidth() return 12 + 4 * 7 end
    tracker:Refresh()
    local header = Row("section:questLog:Duskwood")
    assert(header.headingIcon.texture == suite.TrackerHeadingArt.quests and header.headingBand.shown)
    assert(header.headingIcon.point[4] + header.headingIcon.width < header.measureLeft)
    assert(header.measureLeft + header.measureWidth < header.width + header.collapse.point[4] - header.collapse.width)
    assert(objective.questProgress.text:find("INV_Sword_04:12:12|t 3/5", 1, true))
    assert(prefix.questProgress.text:find("INV_Misc_Bag_08:12:12|t 1/2", 1, true))
    assert(objective.measureLeft + objective.measureWidth + objective.questProgress:GetStringWidth() + 6 <= objective.width)
    local nextGroup, height = Row("section:questLog:The Stockade"), config.height
    local whole = tracker.headerHeight + nextGroup.layoutY + 5
    config.height = whole + 9
    tracker:Refresh()
    assert(tracker.host:GetHeight() == whole and tracker.content:GetHeight() > nextGroup.layoutY,
        "an illustrated heading was cut off or the remaining quests were lost")
    config.height = whole + nextGroup.layoutHeight + 4
    tracker:Refresh()
    assert(tracker.host:GetHeight() == whole, "an expanded heading was stranded without its first entry")
    config.height = height
    config.illustratedGroupHeadings, config.showQuestObjectiveIcons, config.groupUnderlines = false, false, false
    config.questProgressColumn = false
    tracker:Refresh()
    assert(objective.text.text == "Skeletons slain: 3/5" and not objective.questProgress.shown)
    Click(Row("section:questLog:Duskwood"))
    assert(not Row("entry:quests:41") and Row("entry:quests:42"), "folding one quest area affected another")
    assert(not voice.shown and not voice:GetScript("OnClick"), "folded quest retained a Play target")
    anchor = nil
    tracker.context.footerChanged()
    assert(tracker.host.point[2] == UIParent, "missing minimap did not restore screen placement")
    config.groupQuestsByHeader, config.showDungeonBadge, config.showQuestLogCount = false, false, false
    tracker:Refresh()
    assert(Row("section:quests") and not Row("section:questLog:The Stockade"))
    assert(not Entry("quests", 42).questBadge or not Entry("quests", 42).questBadge.shown)
    assert(Entry("quests", 41).questIcon.atlas == "quest-daily", "ungrouped icon lost its frequency")
    log[2].frequency = secret
    Fire("QUEST_LOG_UPDATE")
    assert(not tracker.sources.quests.known and not Entry("quests", 41).questIcon.shown, "restricted icon input reused a symbol")
    log[2].frequency = 1
    log[2].questID = secret
    Fire("QUEST_LOG_UPDATE")
    assert(not tracker.sources.quests.known and not Entry("quests", 41).questIcon.shown, "restricted log row passed as ordinary")
    log[2].questID = 41
    Fire("QUEST_LOG_UPDATE")
    assert(Entry("quests", 41).questIcon.shown and tracker.sources.quests.known)
end

------------------------------------------------------------------ quest focus (Retail and Forever)
do
    local quests, watches = {}, { 101, 102, 103, 104, 105, 106 }
    local reads, focused = 0, 0
    for _, id in ipairs(watches) do quests[id] = true end
    C_QuestLog.GetNumQuestWatches = function() reads = reads + 1 return #watches end
    C_QuestLog.GetQuestIDForQuestWatchIndex = function(index) return watches[index] end
    C_QuestLog.IsOnQuest = function(id) return quests[id] == true end
    C_QuestLog.GetTitleForQuestID = function(id) return quests[id] and ("Quest " .. id) end
    C_QuestLog.GetQuestObjectives = function() return {} end
    C_QuestLog.GetInfo = function() return { title = "Shared quest log" } end
    C_QuestLog.GetNumQuestLogEntries = function() return 0, #watches end
    C_QuestLog.GetLogIndexForQuestID = function() end
    C_QuestLog.CanAbandonQuest = function() return false end
    C_QuestLog.IsPushableQuest = function() return false end
    C_QuestLog.GetQuestDifficultyLevel = function() return 18 end
    QuestUtil.CanRemoveQuestWatch = function() return false end
    C_SuperTrack.GetSuperTrackedQuestID = function() return focused end
    C_SuperTrack.SetSuperTrackedQuestID = function(id) assert(not combat) focused = id end
    SUPER_TRACK_QUEST, STOP_SUPER_TRACK_QUEST = "Track quest", "Stop tracking quest"
    local config = tracker.config
    config.groupQuestsByHeader, config.showQuestItems, config.questIconStyle = false, false, 1
    tracker:Refresh()
    Fire("QUEST_LOG_UPDATE")

    local function Pin(id)
        Click(Entry("quests", id), "RightButton")
        assert(lastMenu.enabled["Pin quest"])
        lastMenu.buttons["Pin quest"]()
    end
    local before = reads
    Pin(102)
    Pin(101)
    local control = assert(Row("section:questFocus"))
    assert(control.text.text == "Show pinned quests only")
    assert(Entry("quests", 102).layoutY < Entry("quests", 101).layoutY)
    assert(Entry("quests", 101).layoutY < Row("section:quests").layoutY)
    Click(control)
    assert(control.text.text == "Show all objectives" and not Row("section:quests"))
    assert(Row("entry:quests:101") and Row("entry:quests:102") and not Row("entry:quests:103"))
    Click(control.collapse)
    assert(Row("entry:quests:103") and reads == before, "pinning and folding must only project the cached list")

    local log = { { isHeader = true, title = "Test zone" } }
    for _, id in ipairs(watches) do log[#log + 1] = { questID = id, title = "Quest " .. id } end
    C_QuestLog.GetNumQuestLogEntries = function() return #log, #watches end
    C_QuestLog.GetInfo = function(index) return log[index] end
    config.groupQuestsByHeader = true
    tracker:Refresh()
    assert(Row("section:questLog:Test zone"))
    local pinnedRows = 0
    for _, item in ipairs(tracker.previousFlat) do
        if item.kind == "entry" and item.questID == 101 then pinnedRows = pinnedRows + 1 end
    end
    assert(pinnedRows == 1, "zone grouping must not duplicate pinned rows")
    config.groupQuestsByHeader = false
    tracker:Refresh()

    -- Pinned clicks supertrack without forwarding to Blizzard's quest-window button.
    local pinned = Entry("quests", 101)
    pinned.PreClick(pinned, "LeftButton")
    assert(not pinned.secureWindow)
    Click(pinned)
    assert(focused == 101)
    Fire("SUPER_TRACKING_CHANGED")
    combat = true
    Click(Entry("quests", 102))
    Click(control)
    assert(focused == 101 and Row("entry:quests:103"))
    combat = false

    gamepad = forever
    Click(tracker.headerClick, "RightButton")
    assert(lastMenu.title == "Quest focus" and lastMenu.submenus["Quest 103"].enabled["Pin quest"])
    lastMenu.submenus["Quest 103"].buttons["Pin quest"]()
    gamepad = false
    Pin(104)
    Pin(105)
    Click(Entry("quests", 106), "RightButton")
    assert(lastMenu.enabled["Pin quest"] == false and #character.objectives.questFocus == 5)

    table.remove(watches, 2)
    Fire("QUEST_WATCH_LIST_CHANGED", 102, false)
    assert(Entry("quests", 102).focusPinned and not Entry("quests", 102).tracked)
    local isOnQuest = C_QuestLog.IsOnQuest
    C_QuestLog.IsOnQuest = function(id) if id == 102 then return secret end return isOnQuest(id) end
    Fire("QUEST_LOG_UPDATE")
    assert(not Row("entry:quests:102") and #character.objectives.questFocus == 5, "a secret answer dropped a pin")
    C_QuestLog.IsOnQuest = isOnQuest
    Fire("QUEST_LOG_UPDATE")
    assert(Entry("quests", 102).focusPinned)
    quests[102] = nil
    Fire("QUEST_REMOVED", 102)
    assert(not Row("entry:quests:102") and #character.objectives.questFocus == 4)
    focused = 0
    quests[101] = nil
    table.remove(watches, 1)
    Fire("QUEST_TURNED_IN", 101)
    assert(not Row("entry:quests:101") and #character.objectives.questFocus == 3)
    assert(character.objectives.questFocus[1] == 103 and Row("entry:quests:106"))

    Click(control)
    tracker:Disable()
    tracker.questFocus, tracker.questPinOrder = nil, nil
    tracker:Enable()
    assert(Row("entry:quests:103") and not Row("entry:quests:106"), "reload must restore the focused view")
    for id = 103, 105 do
        Click(Entry("quests", id), "RightButton")
        lastMenu.buttons["Unpin quest"]()
    end
    assert(not Row("section:questFocus") and Row("entry:quests:106"), "removing the last pin must restore other rows")
end

------------------------------------------------------------------ group order (Retail and Forever)
-- The player's order of the groups (ObjectivesArrangement.lua O.GroupOrder), the twin of the zone order:
-- drag a group heading onto another or use its menu; the full order is saved in one write.
do
    local DEFAULT = { "scenario", "zone", "focused", "localQuests", "campaign", "important", "complete", "quests",
        "otherQuests", "world", "bonus", "collectibles", "achievements", "travelersLog", "endeavors", "recipes" }
    -- The zone widgets moved after or before the collectibles: nine groups lie between them by default.
    local ZONE_AFTER = { "scenario", "focused", "localQuests", "campaign", "important", "complete", "quests",
        "otherQuests", "world", "bonus", "collectibles", "zone", "achievements", "travelersLog", "endeavors", "recipes" }
    local ZONE_BEFORE = { "scenario", "focused", "localQuests", "campaign", "important", "complete", "quests",
        "otherQuests", "world", "bonus", "zone", "collectibles", "achievements", "travelersLog", "endeavors", "recipes" }
    local config, writes = tracker.config, {}
    -- S.Set and S.SetMany refuse in combat (Suite.lua); a write applies and refreshes.
    local function Store(values)
        if combat then return false end
        writes[#writes + 1] = values
        for key, value in pairs(values) do config[key] = value end
        tracker:Refresh()
        return true
    end
    S.SetMany = function(id, values) assert(id == "objectives") return Store(values) end
    S.Set = function(id, key, value) assert(id == "objectives") return Store({ [key] = value }) end
    local function InUse() return table.concat(tracker.groupOrder or {}, " ") end
    local function Above(first, second)
        return assert(Row(first), first .. " is not drawn").layoutY < assert(Row(second), second .. " is not drawn").layoutY
    end
    local function Menu(key)
        lastMenu = nil
        Click(assert(Row(key), key .. " is not drawn"), "RightButton")
        return lastMenu
    end
    local function Drop(picked, target)
        local from, onto = assert(Row(picked), picked .. " is not drawn"), assert(Row(target), target .. " is not drawn")
        for _, row in pairs(tracker.rows) do
            row.IsVisible = function(self) return self.shown end
            row.IsMouseOver = function(self) return self == onto end
        end
        assert(from.OnDragStart and from.OnDragStop, picked .. " cannot be dragged")
        from.OnDragStart(from)
        from.OnDragStop(from)
    end
    local function Saved(order, count)
        local write = writes[#writes]
        assert(#writes == count + 1 and write.trackerGroupSort == 2 and write.trackerGroupOrder == table.concat(order, "\n"),
            "the move did not save the full order in one write: " .. tostring(write and write.trackerGroupOrder))
    end
    C_QuestLog.GetNumQuestWatches = function() return 0 end
    C_SuperTrack.GetSuperTrackedQuestID = function() return 0 end
    config.groupQuestsByHeader = false
    Fire("QUEST_LOG_UPDATE")

    -- The settings and the default order; an unchanged order is not rebuilt by a render.
    assert(rules.trackerGroupSort and #rules.trackerGroupSort.choices == 2 and config.trackerGroupSort == 1
        and rules.trackerGroupOrder and rules.trackerGroupOrder.hidden and config.trackerGroupOrder == "",
        "the tracker group order settings are missing")
    assert(InUse() == table.concat(DEFAULT, " ") and Above("section:zone", "section:collectibles"),
        "the default group order changed: " .. InUse())
    local inUse = tracker.groupOrder
    tracker:Refresh()
    Fire("QUEST_LOG_UPDATE")
    assert(inUse and rawequal(tracker.groupOrder, inUse), "a render rebuilt an unchanged group order")

    -- A saved order: unknown and doubled groups are dropped, the missing ones follow in default order.
    config.trackerGroupSort, config.trackerGroupOrder = 2, "endeavors\nbogus\ncollectibles\nendeavors\n\nzone"
    tracker:Refresh()
    local expected = { "endeavors", "collectibles", "zone" }
    for _, group in ipairs(DEFAULT) do
        if group ~= "endeavors" and group ~= "collectibles" and group ~= "zone" then expected[#expected + 1] = group end
    end
    assert(InUse() == table.concat(expected, " "), "the saved group order was read wrongly: " .. InUse())
    assert(Above("section:collectibles", "section:zone"), "the saved group order is not drawn")
    if not forever then
        assert(Above("section:endeavors", "section:collectibles") and Above("section:zone", "section:travelersLog"))
    end
    config.trackerGroupSort = 1
    tracker:Refresh()
    assert(InUse() == table.concat(DEFAULT, " ") and Above("section:zone", "section:collectibles"),
        "Default order did not ignore the saved order")

    -- The menu moves a group past the next group drawn and saves every group, also those not shown.
    local count = #writes
    local menu = Menu("section:zone")
    assert(menu and #menu.buttons == 1 and menu.buttons[1] == "Move group down", "the first group heading has no Move group down")
    menu.buttons["Move group down"]()
    Saved(ZONE_AFTER, count)
    assert(Above("section:collectibles", "section:zone"), "Move group down was not drawn")
    menu = Menu("section:zone")
    assert(menu.buttons[1] == "Move group up" and menu.buttons["Use default group order"]
        and (menu.buttons["Move group down"] ~= nil) == not forever, "the custom order's menu is incomplete")
    count = #writes
    menu.buttons["Move group up"]()
    Saved(ZONE_BEFORE, count)
    menu = Menu("section:zone")
    menu.buttons["Use default group order"]()
    assert(writes[#writes].trackerGroupSort == 1 and writes[#writes].trackerGroupOrder == nil
        and config.trackerGroupOrder == table.concat(ZONE_BEFORE, "\n") and InUse() == table.concat(DEFAULT, " "),
        "Use default group order did not keep the saved order for later")

    -- Dragging: below the target when moving down, above it when moving up.
    count = #writes
    Drop("section:zone", "section:collectibles")
    Saved(ZONE_AFTER, count)
    count = #writes
    Drop("section:zone", "section:collectibles")
    Saved(ZONE_BEFORE, count)
    assert(Above("section:zone", "section:collectibles"))

    -- Combat refuses the menu, the drag and a menu opened before combat.
    count = #writes
    combat = true
    assert(not Menu("section:collectibles"), "a group menu opened in combat")
    Drop("section:collectibles", "section:zone")
    combat = false
    menu = Menu("section:collectibles")
    assert(menu and menu.buttons["Move group up"], "no group menu after combat")
    combat = true
    menu.buttons["Move group up"]()
    combat = false
    assert(#writes == count, "a group moved in combat")

    -- Zone headings follow the Quests group; they and the pinned heading are not group headings.
    local log = { { isHeader = true, title = "Elwynn" }, { questID = 201, title = "Quest 201" },
        { isHeader = true, title = "Westfall" }, { questID = 202, title = "Quest 202" } }
    C_QuestLog.GetNumQuestWatches = function() return 2 end
    C_QuestLog.GetQuestIDForQuestWatchIndex = function(index) return 200 + index end
    C_QuestLog.IsOnQuest = function() return true end
    C_QuestLog.GetTitleForQuestID = function(id) return "Quest " .. id end
    C_QuestLog.GetNumQuestLogEntries = function() return #log, 2 end
    C_QuestLog.GetInfo = function(index) return log[index] end
    config.groupQuestsByHeader = true
    Fire("QUEST_LOG_UPDATE")
    assert(Above("section:questLog:Westfall", "section:zone"), "the zone headings did not follow the Quests group")
    S.editMode = true
    tracker:Refresh()
    assert(Above("section:questLog:Westfall", "section:zone"), "Edit Mode did not draw the custom group order")
    S.editMode = false
    tracker:Refresh()
    count = #writes
    Drop("section:questLog:Westfall", "section:zone")
    Drop("section:zone", "section:questLog:Elwynn")
    assert(#writes == count, "a zone heading and a group heading were moved among each other")
    menu = Menu("section:questLog:Elwynn")
    assert(menu and menu.buttons[1] == "Move group down" and not menu.buttons["Use default group order"],
        "a zone heading did not get the zone menu")
    menu.buttons["Move group down"]()
    assert(#writes == count + 1 and writes[#writes].questZoneSort == 4 and writes[#writes].questZoneOrder == "Westfall\nElwynn"
        and not writes[#writes].trackerGroupOrder, "the zone menu no longer orders the zones")
    Click(Entry("quests", 201), "RightButton")
    lastMenu.buttons["Pin quest"]()
    assert(Row("section:questFocus"), "probe: the pinned heading is not drawn")
    assert(not Menu("section:questFocus") and not Row("section:questFocus").OnDragStart, "the pinned heading moves like a group")
    Click(Entry("quests", 201), "RightButton")
    lastMenu.buttons["Unpin quest"]()

    -- The scenario heading keeps its own menu entries above the group moves.
    ToggleEncounterJournal, ENCOUNTER_JOURNAL = function() end, "Encounter Journal"
    local drawn = tracker.previousFlat
    tracker.previousFlat = { { kind = "section", group = "scenario", collapseKey = "scenario" },
        { kind = "section", group = "zone", collapseKey = "zone" } }
    lastMenu = nil
    O.QuestGroupMenu(tracker, tracker.previousFlat[1])
    tracker.previousFlat = drawn
    assert(lastMenu and lastMenu.title == "Objective" and lastMenu.buttons[1] == "Encounter Journal"
        and lastMenu.buttons[2] == "Move group down" and lastMenu.buttons["Use default group order"],
        "the scenario heading lost its entries or got no group moves")
    ToggleEncounterJournal, ENCOUNTER_JOURNAL = nil, nil

    config.trackerGroupSort, config.trackerGroupOrder, config.groupQuestsByHeader = 1, "", false
    config.questZoneSort, config.questZoneOrder = 1, ""
    C_QuestLog.GetNumQuestWatches = function() return 0 end
    Fire("QUEST_LOG_UPDATE")
end

-- The route button can narrow a previously fitting eight-glyph filter label.
do
    local config = { quickViews = true, width = 220, titleSize = 18, sectionSize = 10 }
    local quests = { readyCount = 0 }
    local view = { config = config, sources = { quests = quests }, host = Widget(), headerClick = Widget(),
        textRGB = { 1, 1, 1 }, textRevision = 1, rowFontArgs = {} }
    local text = S.Text
    S.Text = function(key) return key == "Pins" and "My goals" or text(key) end
    O.UpdateViewBar(view)
    local bar = view.viewBar
    assert(not bar.route.shown and bar.pins.label.fontSize == 10)
    quests.readyCount = 1
    O.UpdateViewBar(view)
    assert(bar.route.shown and bar.pins.label.fontSize == 9, "a narrow tab must shrink from its measured font size")
    quests.readyCount = 0
    O.UpdateViewBar(view)
    assert(bar.pins.label.fontSize == 10, "removing the route must restore the configured size")
    config.sectionSize, config.width, quests.readyCount = 12, 250, 1
    O.UpdateViewBar(view)
    assert(bar.pins.label.fontSize == 10, "a wider tab must shrink proportionally above the minimum")
    S.Text = text
end

-- Exercise the full projection and event wiring with real pooled rows.
do
    local config, bar = tracker.config, assert(tracker.viewBar)
    local completed, focus, zone, count = {}, 0, 10, 0
    local instance, cooling, bind, charges = "none", 12, "F", 3
    -- What the player sees on the route button: the green arrow starts a route, the orange square stops it.
    local function RouteIcon(running, when)
        local icon = bar.route.icon
        local solid, tint = icon.solid, icon.tint or { 1, 1, 1 }
        assert(bar.route.shown and bar.route.fill.shown == running and (solid ~= nil) == running
            and (running or icon.texture == "Interface\\Minimap\\MinimapArrow"), "wrong route icon " .. when)
        local drawn = {}
        for i = 1, 3 do drawn[i] = ("%.2f"):format((solid and solid[i] or 1) * tint[i]) end
        drawn = table.concat(drawn, " ")
        assert(drawn == (running and "1.00 0.52 0.35" or "0.65 1.00 0.80"), "route icon drawn " .. drawn .. " " .. when)
    end
    IsInInstance = function() return instance ~= "none", instance end
    C_Map.GetBestMapForUnit = function() return zone end
    C_QuestLog.GetNumQuestWatches = function() return 20 end
    C_QuestLog.GetQuestIDForQuestWatchIndex = function(i) return 40 + i end
    C_QuestLog.GetQuestObjectives = function(id)
        count = count + 1
        return { { text = "Quest " .. id, finished = completed[id] == true, type = "event" } }
    end
    C_QuestLog.GetTitleForQuestID = function(id) return "Test " .. id end
    C_QuestLog.IsComplete = function(id) return completed[id] == true end
    C_QuestLog.GetLogIndexForQuestID = function(id) return id end
    C_QuestLog.GetInfo = function(index) return { questID = index, isAutoComplete = index == 44 } end
    C_QuestLog.GetQuestTagInfo = function(id) return id == 42 and { tagID = 81, tagName = "Dungeon" } or nil end
    C_QuestLog.GetSuggestedGroupSize = function(id) return id == 42 and 5 or 0 end
    C_QuestLog.GetDistanceSqToQuest = function(id) return id == 42 and 1 or id, true end
    C_SuperTrack.GetSuperTrackedQuestID = function() return focus end
    C_SuperTrack.SetSuperTrackedQuestID = function(id) assert(not combat) focus = id end
    GetQuestLogSpecialItemInfo = function(id) return "item:" .. id, 100 + id, charges end
    QuestUtil.QuestShowsItemByIndex = function(id) return id == 41 or id == 42 end
    GetQuestLogSpecialItemCooldown = function() return 1, cooling, 1 end
    GetBindingKey = function() return bind end
    config.showQuestItems, config.floatingQuestItem, config.extendedTags = true, true, true
    config.showQuestLevel, config.questDifficultyColor = false, false
    tracker:Refresh()
    Fire("QUEST_LOG_UPDATE")
    assert(tracker.boundQuest == 41 and tracker.questItemShortcut.shown)
    -- The heading counts the entries of a collapsed group, also while its row shows no progress and stays the same.
    do
        local watches, watched = C_QuestLog.GetNumQuestWatches, 1
        C_QuestLog.GetNumQuestWatches = function() return watched end
        config.collapsedProgress = false
        Fire("QUEST_LOG_UPDATE")
        Click(Row("section:quests"))
        local flat, others = tracker.previousFlat, tracker.count.text - 1
        assert(not Row("entry:quests:41") and not config.showQuestLogCount)
        for _, now in ipairs({ 2, 3, 1 }) do
            watched = now
            Fire("QUEST_WATCH_LIST_CHANGED")
            assert(tracker.count.text == tostring(others + now), "the heading counts " .. tracker.count.text .. " entries")
        end
        assert(tracker.previousFlat == flat, "an unchanged tracker was laid out again")
        Click(Row("section:quests"))
        C_QuestLog.GetNumQuestWatches, config.collapsedProgress = watches, true
        Fire("QUEST_LOG_UPDATE")
    end
    config.questItemSize = 48
    tracker:Refresh()
    assert(tracker.questItemShortcut.itemSize == 48)
    local button = Entry("quests", 41).itemButton
    assert(button.hotkey.text == "F" and button.countText.text == 3 and button.cooldown.duration == 12)
    local other = Entry("quests", 42).itemButton
    assert(other.Cooldown == other.cooldown and other.cooldown.mouse == false)
    other:OnMouseDown("LeftButton")
    other:OnMouseUp("LeftButton")
    assert(other.registeredClicks[1] == "LeftButtonUp")
    other:OnClick("LeftButton")
    assert(other.usedIndex == 42 and tracker.boundQuest == 41, "row click used the shortcut's quest instead")
    bind, cooling = "G", 0
    Fire("UPDATE_BINDINGS")
    Fire("BAG_UPDATE_COOLDOWN")
    assert(button.hotkey.text == "G" and not button.cooldown.duration)
    assert(Entry("quests", 42).text.text:find("Dungeon 5", 1, true))
    local function Position(id)
        for i, item in ipairs(tracker.previousFlat) do
            if item.key == "entry:quests:" .. id then return i end
        end
    end
    config.questRecentFirst = true
    tracker:Refresh()
    local first, second = Position(41), Position(42)
    assert(first and second and first < second)
    count = 0
    Fire("QUEST_WATCH_UPDATE", 42)
    assert(Position(42) < Position(41) and count == 1, "recent quest did not move on narrow update")
    config.questRecentFirst = false
    tracker:Refresh()
    assert(Position(41) == first and Position(42) == second, "original order not restored")
    count, charges = 0, 2
    Fire("QUEST_WATCH_UPDATE", 41)
    assert(button.countText.text == 2 and tracker.questItemShortcut.countText.text == 2)
    assert(count == 1, "an isolated quest update read " .. count .. " objectives")
    tracker.context.events.QUEST_WATCH_UPDATE(tracker, "QUEST_WATCH_UPDATE", 42)
    Fire("QUEST_LOG_UPDATE")
    assert(count == 21, "a broader event must win over the narrow update")
    Click(bar.zone)
    assert(Row("entry:quests:41") and not Row("entry:quests:42"))
    Click(bar.ready)
    assert(tracker.host.shown and bar.shown and not Row("entry:quests:41"))
    Click(bar.all)
    assert(count == 21, "filter buttons reread objectives")
    count = 0
    tracker.context.events.QUEST_WATCH_UPDATE(tracker, "QUEST_WATCH_UPDATE", 41)
    Fire("QUEST_WATCH_UPDATE", 41)
    assert(count == 1, "same quest should coalesce")
    tracker.context.events.QUEST_WATCH_UPDATE(tracker, "QUEST_WATCH_UPDATE", 41)
    Fire("QUEST_WATCH_UPDATE", 42)
    assert(count == 21, "two different quests must not drop either update")
    Fire("QUEST_WATCH_UPDATE", secret)
    assert(count == 41, "an unreadable ID must use the full refresh")
    Click(Entry("quests", 42), "RightButton")
    lastMenu.buttons["Pin quest"]()
    assert(tracker.boundQuest == 42, "a pin did not update the shortcut")
    Click(Entry("quests", 42).pinButton)
    assert(tracker.boundQuest == 41 and not tracker.questPinOrder[42])
    Click(Entry("quests", 42).pinButton)
    assert(tracker.boundQuest == 42 and tracker.questPinOrder[42])
    -- A watched pin goes without a new collection. An unwatched one also leaves the list and its item the shortcut.
    do
        local shows, watches, watchID = QuestUtil.QuestShowsItemByIndex, C_QuestLog.GetNumQuestWatches,
            C_QuestLog.GetQuestIDForQuestWatchIndex
        count = 0
        Click(Entry("quests", 42).pinButton)
        clock.Frame()
        assert(count == 0 and Row("entry:quests:42"), "unpinning a watched quest read the quests again")
        Click(Entry("quests", 42).pinButton)
        QuestUtil.QuestShowsItemByIndex = function(id) return id == 42 end
        C_QuestLog.GetNumQuestWatches = function() return 19 end
        C_QuestLog.GetQuestIDForQuestWatchIndex = function(i) return i == 1 and 41 or 41 + i end
        Fire("QUEST_WATCH_LIST_CHANGED", 42, false)
        local shortcut = tracker.questItemShortcut
        assert(tracker.boundQuest == 42 and shortcut:GetAttribute("*item1") == "item:42"
            and tracker.sources.quests.count == 20, "a pin lost its quest with Blizzard's watch")
        Click(Entry("quests", 42).pinButton)
        clock.Frame()
        assert(not Row("entry:quests:42") and tracker.boundQuest == nil and shortcut:GetAttribute("*item1") == nil
            and not shortcut.shown and tracker.sources.quests.count == 19,
            "an unpinned quest outside the tracker kept its item on the shortcut")
        QuestUtil.QuestShowsItemByIndex, C_QuestLog.GetNumQuestWatches, C_QuestLog.GetQuestIDForQuestWatchIndex = shows, watches, watchID
        Fire("QUEST_LOG_UPDATE")
        Click(Entry("quests", 42).pinButton)
        assert(tracker.boundQuest == 42)
    end
    Click(bar.zone)
    assert(Row("entry:quests:42"), "pin lost in zone view")
    Click(bar.pins)
    assert(not Row("entry:quests:41") and Row("entry:quests:42"))
    Click(bar.all)
    combat, focus = true, 41
    Fire("SUPER_TRACKING_CHANGED")
    assert(tracker.boundQuest == 42 and tracker.questItemShortcut.itemLink == "item:42")
    combat = false
    Fire("PLAYER_REGEN_ENABLED")
    assert(tracker.boundQuest == 41)
    focus, completed[42], completed[43], completed[44] = 0, true, true, true
    Fire("QUEST_LOG_UPDATE")
    Click(bar.ready)
    assert(tracker.sources.quests.readyCount == 2 and Row("entry:complete:43") and not Row("entry:quests:41"))
    RouteIcon(false, "before the route")
    Click(bar.route)
    assert(focus == 42 and not tracker.routeIDs[44], "route must skip click-to-complete quests")
    RouteIcon(true, "after a click started the route")
    completed[42] = nil
    Fire("QUEST_TURNED_IN", 42)
    assert(focus == 43)
    RouteIcon(true, "at the second stop")
    Click(bar.route)
    assert(focus == 0 and not tracker.routeIDs)
    RouteIcon(false, "after a click stopped the route")
    Click(bar.route)
    C_Map.GetUserWaypoint = function() return { uiMapID = 10 } end
    Fire("SUPER_TRACKING_CHANGED")
    assert(not tracker.routeIDs and focus == 43, "manual waypoint must end the route without clearing the user's target")
    C_Map.GetUserWaypoint = function() end
    Click(bar.all)
    config.autoNextQuest, focus = true, 43
    Fire("SUPER_TRACKING_CHANGED")
    completed[43] = nil
    Fire("QUEST_TURNED_IN", 43)
    assert(focus == 42)
    -- A place chosen through Navigation (/way, a saved place, the last stop of a turn-in route) holds the next quest
    -- back while a pin is on the map; once the pin is gone the remembered place is no destination any more.
    do
        local read, tracking, pin = C_Map.GetUserWaypoint, Enum.SuperTrackingType, nil
        Enum.SuperTrackingType = { Quest = 0, UserWaypoint = 1, Corpse = 2, Scenario = 3, Content = 4, PartyMember = 5, MapPin = 6, Vignette = 7 }
        C_Map.GetUserWaypoint = function() return pin end
        C_Map.CanSetUserWaypointOnMap = function() return true end
        C_Map.SetUserWaypoint = function(point) pin = point return true end
        C_Map.ClearUserWaypoint = function() pin = nil end
        UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { uiMapID = map, position = { x = x, y = y } } end }
        C_SuperTrack.SetSuperTrackedUserWaypoint = function() end
        local navigationFiles = { NS = suite, Suite = S }
        for _, file in ipairs({ "NavigationModel", "NavigationSources", "NavigationTargets", "NavigationRoutes" }) do
            assert(loadfile(dofile(sourceRoot .. "/tools/tests/addon_file.lua")(sourceRoot, "MSUF_Suite_QualityOfLife", file) .. ".lua"))(
                "MSUF_Suite_QualityOfLife", navigationFiles)
        end
        local navigation, place = S.Navigation, { map = 10, x = .3, y = .4, name = "Herb spot", list = "My places" }
        local function HandIn(expected, when)
            focus = 43
            Fire("SUPER_TRACKING_CHANGED")
            Fire("QUEST_TURNED_IN", 43)
            assert(focus == expected, when .. " the next quest was " .. (expected == 42 and "not focused" or "focused"))
        end
        -- /way remembers the place also while the module Navigation is off (Waypoints.lua).
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(place.map, place.x, place.y))
        navigation.Remember(place, "manual")
        HandIn(43, "with the chosen place on the map")
        pin = secret
        HandIn(43, "with a pin the client keeps to itself")
        pin = nil
        HandIn(42, "after the chosen place's pin was removed")
        HandIn(42, "a second time after the pin was removed")
        pin = UiMapPoint.CreateFromCoordinates(10, .8, .8)
        HandIn(43, "with the player's own pin on the map")
        -- A turn-in route is a destination until its last quest is handed in; it takes its own pin with it.
        local quests = C_QuestLog.GetQuestsOnMap
        C_QuestLog.GetQuestsOnMap = function() return { { questID = 41, x = .25, y = .75 } } end
        navigation.owner = { config = {} }
        completed[41] = true
        assert(navigation.RouteQuests({ 41 }, 1) and navigation.quests.pinned and pin.position.x == .25)
        HandIn(43, "during a turn-in route")
        completed[41] = nil
        navigation.AdvanceQuests()
        assert(not navigation.quests and pin == nil, "the finished turn-in route kept its pin")
        HandIn(42, "after a turn-in route")
        C_QuestLog.GetQuestsOnMap, C_Map.GetUserWaypoint, Enum.SuperTrackingType, S.Navigation = quests, read, tracking, nil
    end
    focus = 0
    Fire("SUPER_TRACKING_CHANGED")
    config.collapseInCity = true
    -- Every capital by the client's own map IDs; the open country (1429, 10) keeps its list.
    for _, capital in ipairs(forever and { 1453, 1454, 1455, 1456, 1457, 1458 } or { 84, 85, 87, 88, 89, 90 }) do
        zone = forever and 1429 or 10
        Fire("ZONE_CHANGED_NEW_AREA")
        assert(O.ViewMode(tracker) == nil and #tracker.previousFlat > 0, "the list did not return outside the capital")
        zone = capital
        Fire("ZONE_CHANGED_NEW_AREA")
        assert(#tracker.previousFlat == 0 and tracker.host.shown, "the list stayed open in capital " .. capital)
        Click(bar.all)
        assert(#tracker.previousFlat > 0)
    end
    config.dungeonQuestsOnly, instance = true, "party"
    tracker:Refresh()
    assert(Row("entry:quests:42") and not Row("entry:quests:41"))
    config.hideInPvP, instance = true, "arena"
    tracker:Refresh()
    assert(not tracker.host.shown)
    instance, zone = "none", 10
    Fire("ZONE_CHANGED_NEW_AREA")
    assert(tracker.host.shown and Row("entry:quests:41"))
    local fav = { { id = 80, title = "A" }, { id = 81, title = "B" } }
    S.ContextMenu(nil, function(_, menu) O.FavoriteAction(tracker, menu, 81) end)
    lastMenu.buttons["Add favorite"]()
    O.SortFavorites(tracker, fav)
    assert(fav[1].id == 81 and fav[1].questLabel)
-- Reusing a row or leaving before QUEST_DATA_LOAD_RESULT must not append stale details.
    local owner, lines, pending, loaded, chain, routeCount
    GameTooltip = {
        SetOwner = function(_, row) owner, lines = row, {} end,
        GetOwner = function() return owner end,
        IsOwned = function(_, row) return row == owner end,
        SetHyperlink = function() end, Show = function() end, Hide = function() owner = nil end,
        AddDoubleLine = function(_, left, right) lines[left] = right end,
        AddLine = function(_, text) lines[text] = true end,
    }
    HaveQuestRewardData = function() return loaded == true end
    C_QuestLog.RequestLoadQuestByID = function(id) pending = id end
    GetQuestLogRewardXP = function(id) return id == 41 and 150 or 0 end
    GetQuestLogRewardHonor = function(id) return id == 41 and 12 or secret end
    C_QuestLog.GetQuestRewardCurrencies = function(id)
        assert(id == 41)
        return { { name = "Valor", totalRewardAmount = 25 }, { name = "Renown", totalRewardAmount = 1, texture = 42 },
            secret, { name = secret, totalRewardAmount = 8 } }
    end
    BreakUpLargeNumbers = tostring
    GetQuestLogRewardMoney = function() return 300 end
    GetMoneyString = function(coins) return tostring(coins) .. " copper" end
    GetNumQuestLogRewards = function() return 1 end
    GetNumQuestLogChoices = function() return 1 end
    GetQuestLogRewardInfo = function() return "Stone", nil, 2 end
    GetQuestLogChoiceInfo = function() return "Hat" end
    IsInGroup = function() return true end
    C_TooltipInfo = { GetQuestPartyProgress = function() return { lines = { { leftText = "Ally", rightText = "3/5" } } } end }
    local hover = Entry("quests", 41)
    hover.OnEnter(hover)
    assert(pending == 41 and lines.Ally == "3/5" and lines[" "] == "ID 41")
    owner, loaded = nil, true
    Fire("QUEST_DATA_LOAD_RESULT", 41, true)
    assert(not lines.Hat)
    loaded = false
    hover.OnEnter(hover)
    loaded = true
    Fire("QUEST_DATA_LOAD_RESULT", 41, true)
    assert(lines.Hat and lines["Stone × 2"] and lines["150 XP"] and lines["300 copper"])
    assert(lines["Valor × 25"] and lines["|T42:14|t Renown"] and lines["Honor × 12"], "tracker dropped currency or honor")
    C_QuestLog.GetQuestRewardCurrencies = function() return secret end
    GetQuestLogRewardHonor = function() return secret end
    hover.OnEnter(hover)
    assert(lines.Hat and not lines["Valor × 25"] and not lines["Honor × 12"], "a hidden reward leaked into the next tooltip")
    hover.OnLeave(hover)
    BtWQuestsCharacters = { GetPlayer = function() return "player" end }
    BtWQuestsDatabase = { GetQuestItem = function(_, id, player)
        assert(id == 41 and player == "player")
        return { item = 37 }
    end }
    UnitName = function() return "Player" end
    GetRealmName = function() return "Realm" end
    BtWQuestsFrame = { Show = function() end, SelectCharacter = function() end,
        SelectItem = function(_, item) chain = item end }
    Click(hover, "RightButton")
    lastMenu.buttons["Open quest chain - BtWQuests"]()
    assert(chain == 37)
    S.Navigation = { owner = { config = { trackerLinks = false } }, RouteQuests = function(ids, n)
        assert(ids[1] == 45 and n == 1, "include zero-XP turn-ins, skip auto-complete")
        S.Navigation.quests, routeCount = ids, n
        return true
    end, StopQuests = function() S.Navigation.quests = nil end }
    completed[45], count = true, 0
    Fire("QUEST_WATCH_UPDATE", 45)
    assert(count == 20 and tracker.sources.quests.readyCount == 1, "completion must refresh groups")
    Click(bar.route)
    assert(routeCount == 1 and S.Navigation.quests and not tracker.routeIDs)
    RouteIcon(true, "on a route of the Suite's navigation")
    Click(bar.route)
    assert(not S.Navigation.quests)
    RouteIcon(false, "after the Suite's navigation stopped")
    Click(bar.route)
    config.quickViews = false
    tracker:Refresh()
    assert(S.Navigation.quests and tracker.host.shown and bar.shown and tracker.barHeight == 25 and not bar.zone.shown,
        "an active Navigation route must keep its stop control without quick filters")
    RouteIcon(true, "without quick filters")
    combat = true
    Click(bar.route)
    assert(S.Navigation.quests, "combat must refuse the stop click")
    combat = false
    Click(bar.route)
    assert(not S.Navigation.quests and not bar.shown and tracker.barHeight == 0, "no start button without quick filters")
    config.quickViews = true
    tracker:Refresh()
    RouteIcon(false, "after restoring quick filters")
    local heading = { text = "Tasks" }
    O.GroupProgress(heading, { { standardQuest = true, complete = true }, { standardQuest = true } })
    assert(heading.text == "Tasks  1/2")

    if forever then
        local listener, goal
        ShortestPathForever = { API = {
            Subscribe = function(fn) listener = fn return function() listener = nil end end,
            Journey = function() return { legs = { { text = "Take the tram" } } } end,
            Navigate = function(_, map, x, y) goal = { map, x, y } return true end,
        } }
        C_QuestLog.GetQuestsOnMap = function() return { { questID = 41, x = .5, y = .2 } } end
        Fire("ADDON_LOADED", "ShortestPathForever")
        assert(listener and tracker.viewBar.stepLabel.text == "Take the tram")
        Click(Entry("quests", 41), "RightButton")
        lastMenu.buttons["Plan journey - Shortest Path Forever"]()
        assert(goal[1] == 10 and goal[2] == .5)
        Click(bar.route)
        config.quickViews = false
        tracker:Refresh()
        assert(bar.shown and not bar.zone.shown and bar.stepLabel.shown and tracker.barHeight == 25)
        RouteIcon(true, "beside the journey step")
        assert(S.Navigation.quests and bar.stepLabel.point[1] == "TOPRIGHT" and bar.stepLabel.point[4] == -30)
        Click(bar.route)
        assert(not S.Navigation.quests and not bar.route.shown and bar.stepLabel.shown and bar.stepLabel.point[4] == 0)
        config.questProviders = false
        tracker:Refresh()
        assert(not bar.shown)
        assert(not listener and not tracker.journeyStep)
    end
    S.Navigation = nil
end

-- Burning Steppes: a watched delivery belongs to this log section even if
-- its destination is in Winterspring. No marker is not evidence of locality.
do
    local config, bar = tracker.config, tracker.viewBar
    local map, watches, objectives, lookups, focus = 10, { 61, 62, 63, 64 }, 0, 0, 0
    local log = {
        { isHeader = true, title = "Blackmaw Hold" },
        { questID = 63, title = "Claws That Rend, Tusks That Gore" },
        { isHeader = true, title = "Burning Steppes" },
        { questID = 61, title = "A Taste of Flame" },
        { questID = 62, title = "Felnok Steelspring" },
        { questID = 65, title = "Dragonkin Menace", frequency = 1 },
        { isHeader = true, title = "Winterspring" },
        { questID = 64, title = "Travel back to the Steppes" },
        { questID = 66, title = "Elsewhere" },
        { questID = 67, title = "Hidden", isHidden = true },
        { questID = 68, title = "Bonus", isTask = true },
        { questID = 69, title = "Restricted", isHidden = secret },
        { questID = 70, title = "Local objective" },
    }
    local indices = { [61] = 4, [62] = 5, [63] = 2, [64] = 8, [65] = 6, [66] = 9, [70] = 13 }
    local headers = { [61] = 3, [62] = 3, [63] = 1, [64] = 7, [65] = 3, [66] = 7, [70] = 7 }
    local maps = { [10] = { mapType = 3, name = "Burning Steppes" }, [20] = { mapType = 3, name = "Winterspring" },
        [11] = { mapType = 5, parentMapID = 10, name = "Ruins of Thaurissan" } }
    C_Map.GetBestMapForUnit = function() return map end
    C_Map.GetMapInfo = function(id) return maps[id] end
    GetQuestUiMapID = function(id)
        if id == 62 or id == 66 then return 20 end
        if id ~= 63 and id ~= 65 then return 10 end
    end
    C_SuperTrack.GetSuperTrackedQuestID = function() return focus end
    C_QuestLog.GetNumQuestWatches = function() return #watches end
    C_QuestLog.GetQuestIDForQuestWatchIndex = function(i) return watches[i] end
    C_QuestLog.GetNumQuestLogEntries = function() return #log, 38 end
    local infoReads = 0
    C_QuestLog.GetInfo = function(i) infoReads = infoReads + 1 return log[i] end
    C_QuestLog.GetTitleForQuestID = function(id) return log[indices[id]].title end
    C_QuestLog.GetLogIndexForQuestID = function(id) return indices[id] end
    C_QuestLog.GetHeaderIndexForQuest = function(id) lookups = lookups + 1 return headers[id] end
    local kills = 8
    C_QuestLog.GetQuestObjectives = function(id)
        objectives = objectives + 1
        if id == 65 then return { { text = kills .. "/10 Black Dragonspawn slain", type = "monster", finished = false } } end
        return {}
    end
    C_QuestLog.IsComplete = function() return false end
    config.quickViews, config.groupQuestsByHeader, config.questCurrentZoneFirst = true, true, true
    config.collapseInCity, config.extendedTags, config.showQuestItems = false, false, false
    config.questIconStyle = 3
    config.questZoneSort, config.groupQuestsByZone = 1, false
    tracker:Refresh()
    assert(not Row("entry:quests:65") and objectives == 4, "All should only collect watched quests and pins")
    Click(bar.zone)
    assert(Row("entry:quests:61") and Row("entry:quests:62"), "Burning Steppes dropped watched Felnok Steelspring")
    local dragon = Row("entry:quests:65")
    assert(dragon and not dragon.tracked, "Zone dropped Dragonkin Menace without a Blizzard watch")
    assert(dragon.questIcon.shown and dragon.questIcon.atlas == "quest-daily", "Zone lost the unwatched quest's native icon")
    assert(infoReads == #log, "icons re-read indexed log entries")
    assert(Row("entry:quests:70") and not Row("entry:quests:66") and not Row("entry:quests:63"), "wrong zone membership")
    assert(objectives == 6 and #watches == 4, "Zone must only load two additional local quests")
    assert(tracker.sources.quests.sectionByName["Burning Steppes"].entries[3].id == 65)
    assert(not Row("entry:quests:67") and not Row("entry:quests:68") and not Row("entry:quests:69"))
    assert(Row("entry:quests:64"), "a local objective from another section disappeared")
    assert(not Row("section:questLog:Blackmaw Hold") and lookups == 0, "existing log headers should be reused")
    local before = objectives
    Click(bar.all)
    assert(Row("entry:quests:63") and not Row("entry:quests:65"), "All must retain its watched quests")
    Click(bar.zone)
    assert(objectives == before, "switching to Zone re-read quest objectives")
    -- Local objectives can belong to a different log heading and primary map.
    local oldPoints, oldAt = C_QuestLog.GetQuestsOnMap, C_Map.GetMapInfoAtPosition
    local reads = 0
    C_Map.GetMapInfoAtPosition = function(zoneID, x)
        return { mapID = x > .8 and 20 or 11 }
    end
    C_QuestLog.GetQuestsOnMap = function(zoneID)
        assert(zoneID == 10, "quest pins must use the player's own zone")
        reads = reads + 1
        return { { questID = 66, x = .4, y = .2 }, { questID = 63, x = .9, y = .3 },
            { questID = secret, x = .4, y = .2 }, { questID = 63, x = secret, y = .3 } }
    end
    Fire("QUEST_LOG_UPDATE")
    assert(Row("entry:quests:66") and not Row("entry:quests:63"), "secondary quest point missing or neighbour admitted")
    assert(tracker.sources.quests.sectionByName.Winterspring.localZone, "log section with local points stayed remote")
    for i = 1, 2 do
        Click(bar.all)
        assert(not Row("entry:quests:66") and Row("entry:quests:63"), "zone extras leaked into All")
        Click(bar.zone)
        assert(Row("entry:quests:66") and not Row("entry:quests:63"), "repeated Zone lost local objectives")
    end
    assert(reads == 1 and #watches == 4, "zone filter rescanned pins or changed watches")
    C_QuestLog.GetQuestsOnMap, C_Map.GetMapInfoAtPosition = oldPoints, oldAt
    Fire("QUEST_LOG_UPDATE")
    assert(not Row("entry:quests:66"), "stale location survived removal of the local point")
    kills, log[6].frequency = 9, nil
    Fire("QUEST_LOG_UPDATE")
    assert(Entry("quests", 65).questIcon.atlas == "quest-ongoing", "Zone reused stale icon frequency")
    assert(tracker.sources.quests.sectionByName["Burning Steppes"].entries[3].lines[1].text:find("9", 1, true))
    map = 11
    Fire("ZONE_CHANGED")
    assert(Row("entry:quests:65") and Row("entry:quests:62"), "subzone no longer uses the parent zone header")
    map = 20
    Fire("ZONE_CHANGED_NEW_AREA")
    assert(not Row("entry:quests:65") and Row("entry:quests:66"), "zone-only entries did not rotate")
    assert(not Row("entry:quests:61") and Row("entry:quests:62") and Row("entry:quests:64"), "zone change kept a stale header")
    map = 10
    local getInfo = C_QuestLog.GetInfo
    log[3].isCollapsed = true
    C_QuestLog.GetInfo = function(index)
        if index == 4 or index == 5 then return nil end
        return getInfo(index)
    end
    Fire("ZONE_CHANGED_NEW_AREA")
    assert(Row("entry:quests:62") and Row("section:questLog:Burning Steppes"), "folded log lost the quest header")
    -- Entries 61 and 62 are absent, and the gap also obscures the parent of 65.
    assert(Row("entry:quests:65") and log[3].isCollapsed and lookups == 3, "folded log lost a quest or repeated lookups")
    C_QuestLog.GetInfo, log[3].isCollapsed = getInfo, false
    config.groupReadyQuests = true
    C_QuestLog.IsComplete = function(id) return id == 62 end
    Fire("QUEST_LOG_UPDATE")
    assert(Row("entry:complete:62"), "ready group lost a delivery's real zone")
    assert(Entry("complete", 62).questIcon.texture == "quest-turn-in", "ready icon should use a texture")
    C_QuestLog.IsComplete = function() return false end
    config.groupQuestsByHeader, config.questCurrentZoneFirst = false, false
    tracker:Refresh()
    assert(Row("entry:quests:65") and Row("entry:quests:62") and not Row("entry:quests:63"), "Zone depends on header display")
    local oldLookups = lookups
    Click(bar.all)
    Click(bar.zone)
    assert(lookups == oldLookups, "filter change repeated native header lookups")
    focus = 63
    Fire("SUPER_TRACKING_CHANGED")
    assert(Row("entry:focused:63"), "Zone dropped the player's focus")
    focus, headers[62], log[3].title = 0, secret, secret
    Fire("QUEST_LOG_UPDATE")
    assert(not Row("entry:quests:62"), "old or secret quest header reused")
    headers[62], log[3].title, maps[10].name = 3, "Brennende Steppe", "Brennende Steppe"
    Fire("QUEST_LOG_UPDATE")
    assert(Row("entry:quests:62") and Row("entry:quests:65"), "localized quest header was not used")
    watches[#watches + 1] = 65
    Fire("QUEST_LOG_UPDATE")
    assert(Entry("quests", 65).tracked and tracker.sources.quests.count == 6, "duplicate after watching the zone quest")
    watches[#watches] = nil
    Fire("QUEST_LOG_UPDATE")
    assert(not Entry("quests", 65).tracked, "removing a watch should leave the zone entry")
    Click(Entry("quests", 65).pinButton)
    Click(bar.pins)
    assert(Row("entry:quests:65") and not Row("entry:quests:70"))
    Click(bar.zone)
    Fire("QUEST_LOG_UPDATE")
    Click(Entry("quests", 65).pinButton)
    clock.Frame()
    assert(Row("entry:quests:65"), "unpinning removed a local quest from Zone")
    watches = {}
    Fire("QUEST_LOG_UPDATE")
    assert(Row("entry:quests:65") and Row("entry:quests:61"), "zone requires a Blizzard watch")
    Click(bar.all)
    assert(not Row("entry:quests:65") and tracker.host.shown, "zone tab inaccessible without watches")
    local savedLog = log
    config.showCollectibles, config.showZoneEvents, config.showTravelersLog, config.showEndeavors = false, false, false, false
    tracker:Refresh()
    log = {}
    Fire("QUEST_LOG_UPDATE")
    assert(not tracker.host.shown, "empty quest log kept an unused zone button")
    log = savedLog
    Fire("QUEST_LOG_UPDATE")
    assert(tracker.host.shown, "accepting an unwatched quest did not restore the zone tab")
    Click(bar.zone)
    map = 20
    Fire("ZONE_CHANGED")
    assert(Row("entry:quests:66") and not Row("entry:quests:65"), "zone list stale with all grouping disabled")
    config.showCollectibles, config.showZoneEvents, config.showTravelersLog, config.showEndeavors = true, true, true, true
    tracker:Refresh()
end

------------------------------------------------------------------ disable
tracker:Disable()
for _, source in ipairs({ "collectibles", "zone" }) do
    assert(tracker.sources[source].count == 0, source .. " kept entries after the module was disabled")
end
print("Suite tracker sources: Traveler's Log, Endeavors, collectibles and zone widgets draw, hide, refresh, "
    .. "follow their settings and gate by client (" .. flavor .. ")")
