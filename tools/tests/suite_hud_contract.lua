local root = assert(arg[1], "repository root required")
local flavor = arg[2] or "Mainline"
assert(flavor == "Mainline" or flavor == "Forever")
local scheduled, frames, movers = {}, {}, {}
local setPoints = 0
local function Widget(parent, fontString)
    local w = { parent = parent, shown = true, fontString = fontString }
    function w:CreateTexture() return Widget(self) end
    function w:CreateFontString(_, _, template)
        local label = Widget(self, true)
        if template == "GameFontNormalSmall" or template == "GameFontHighlightSmall" then label.font = true end
        return label
    end
    function w:CreateAnimationGroup()
        local group = Widget(self)
        function group:CreateAnimation() return Widget(self) end
        function group:Play() self.playing = true end
        function group:Stop() self.playing = false end
        return group
    end
    function w:SetFromAlpha() end
    function w:SetVertexColor(...) self.tint = { ... } end
    function w:SetGradient(direction, from, to) self.gradient = { direction, from, to } end
    function w:SetBlendMode() end
    function w:SetStartDelay() end
    function w:SetOffset() end
    function w:SetToAlpha() end
    function w:SetDuration() end
    function w:SetAlpha(value) self.alpha = value end
    function w:GetAlpha() return self.alpha or 1 end
    function w:GetParent() return self.parent end
    function w:SetParent(parent) self.parent = parent end
    function w:SetPoint(...)
        self.point = { ... }
        self.pointCalls = (self.pointCalls or 0) + 1
        setPoints = setPoints + 1
    end
    function w:ClearAllPoints() end
    function w:SetAllPoints() end
    function w:SetClipsChildren(value) self.clipsChildren = value end
    function w:SetClampedToScreen(value) self.clamped = value end
    function w:SetSize(a, b) self.width, self.height = a, b end
    function w:SetWidth(a) self.width = a end
    function w:GetWidth() return self.width or 0 end
    function w:GetHeight() return self.height or 0 end
    function w:SetHeight(a) self.height = a end
    function w:SetScale(a) self.scale = a end
    function w:GetScale() return self.scale or 1 end
    function w:SetFrameStrata(value) self.strata = value end
    function w:GetFrameStrata() return self.strata or "LOW" end
    function w:EnableMouse(value) self.mouse = value end
    function w:SetHideCountdownNumbers(value) self.hiddenCountdown = value end
    function w:SetDrawEdge(value) self.drawEdge = value end
    function w:GetFrameLevel() return self.level or 0 end
    function w:SetFrameLevel(level) self.level = level end
    function w:Clear() self.cooldown = nil end
    function w:SetCooldown(start, duration) self.cooldown = {start, duration} end
    function w:IsMouseEnabled() return self.mouse ~= false end
    function w:EnableMouseWheel() end
    function w:RegisterForClicks(...) self.registeredClicks = { ... } end
    function w:RegisterForDrag() end
    function w:SetScript(key, fn) self[key] = fn end
    function w:HookScript(key, fn)
        local inherited = self[key]
        self[key] = function(...)
            if inherited then inherited(...) end
            fn(...)
        end
    end
    function w:Click(mouseButton)
        if self.PreClick then self:PreClick(mouseButton or "LeftButton") end
        if self.OnClick then self:OnClick(mouseButton or "LeftButton") end
    end
    function w:SetAttribute(key, value)
        self.attributes = self.attributes or {}
        self.attributes[key] = value
    end
    function w:GetAttribute(key) return self.attributes and self.attributes[key] end
    function w:SetColorTexture(...) self.color, self.atlas = { ... }, nil end
    function w:SetTexture(value) self.texture = value end
    function w:SetAtlas(value) self.atlas = value end
    function w:SetTexCoord() end
    function w:SetText(text)
        assert(not self.fontString or self.font, "FontString text assigned before font")
        self.text = text
    end
    function w:SetTextColor(...) self.textColor = { ... } end
    -- A C sink: it may receive secret values, which the stand-in only keeps.
    function w:SetFormattedText(format, ...)
        assert(not self.fontString or self.font, "FontString text assigned before font")
        self.text, self.format, self.formatArgs = nil, format, { n = select("#", ...), ... }
    end
    function w:SetJustifyH() end
    function w:SetJustifyV(value) self.justifyV = value end
    function w:SetWordWrap() end
    function w:SetFont(_, size) self.font = true; self.fontSize = size; return true end
    function w:GetStringWidth() return #(self.text or "") * (self.fontSize or 12) * .5 end
    function w:GetStringHeight()
        return #(self.text or "") > 30 and 50 or (self.fontSize or 12) + 2
    end
    function w:SetShadowColor() end
    function w:SetShadowOffset() end
    function w:SetStatusBarTexture() end
    function w:SetStatusBarColor() end
    function w:SetMinMaxValues() end
    function w:SetValue(value) self.value = value end
    function w:SetScrollChild() end
    function w:GetVerticalScrollRange() return 0 end
    function w:GetVerticalScroll() return self.offset or 0 end
    function w:SetVerticalScroll(value) self.offset = value end
    function w:AddRoleset(value) self.roleset = value end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:SetShown(value) self.shown = value end
    function w:IsShown() return self.shown end
    function w:IsProtected() return false end
    function w:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    return w
end
UIParent = Widget()
CreateFrame = function(_, name, parent, template)
    local frame = Widget(parent)
    frame.template = template
    if template == "QuestObjectiveItemButtonTemplate" then
        frame.icon, frame.HotKey, frame.Cooldown = Widget(frame), Widget(frame), Widget(frame)
        frame.NormalTexture = Widget(frame)
        frame.IsMouseOver = function() return true end
        frame.UnregisterAllEvents = function() end
        frame.OnClick = function(button)
            local index = assert(button:GetAttribute("questLogIndex"), "no quest index for native item click")
            button.usedIndex, button.uses = index, (button.uses or 0) + 1
        end
        frame.inheritedClick = frame.OnClick
    elseif template == "InsecureActionButtonTemplate" then
        -- The client template handles the action before addon post-hooks:
        -- a click on another button, a macro or the item.
        frame.OnClick = function(button, mouseButton)
            if InCombatLockdown and InCombatLockdown() then return end
            local action = button:GetAttribute("type")
            if action == "click" then
                button:GetAttribute("clickbutton"):Click(mouseButton or "LeftButton")
                return
            elseif action == "macro" then
                button.secureMacro = button:GetAttribute("macrotext")
                return
            end
            if (mouseButton == nil or mouseButton == "LeftButton")
                and not IsModifiedClick("QUESTWATCHTOGGLE") and not IsShiftKeyDown() then
                button.secureUsedItem = button:GetAttribute("item1")
            end
        end
    elseif template == "UIWidgetContainerTemplate" then
        function frame:RegisterForWidgetSet(id)
            if self.widgetSetID == id then return end
            self.widgetSetID = id
            self.registrations = (self.registrations or 0) + 1
            self:SetSize(id and 250 or 0, id and 80 or 0)
        end
        function frame:HasAnyWidgetsShowing() return self.widgetSetID ~= nil end
    end
    frames[#frames + 1] = frame
    return frame
end
local clock = 100
GetTime = function() return clock end
GetDifficultyInfo = function(id) return id == 16 and "Mythic" or "Normal" end
GetZoneText = function() return "Dornogal" end
GetSubZoneText = function() return "" end
GetTasksTable = function() return {} end
GetAchievementInfo = function() return nil end
local openedLog, openedQuest = 0, nil
OpenQuestLog = function() openedLog = openedLog + 1 end
-- Blizzard's function opens the quest log on the quest's details.
QuestMapFrame_OpenToQuestDetails = function(id)
    openedLog = openedLog + 1
    openedQuest = id
end
local questDetailsButton = Widget(UIParent)
function questDetailsButton:Click() QuestMapFrame_OpenToQuestDetails(42) end
QuestObjectiveTracker = { GetExistingBlock = function(_, id)
    return id == 42 and { used = true, HeaderButton = questDetailsButton } or nil
end, AddAutoQuestPopUp = function() end, RemoveAutoQuestPopUp = function() end }
GetNumAutoQuestPopUps = function() return 0 end
QuestLogMicroButton = Widget(UIParent)
function QuestLogMicroButton:Click() OpenQuestLog() end
function QuestLogMicroButton:IsEnabled() return true end
local lastMenu, stoppedQuest, stoppedWorld, stoppedAchievement, superTracked, shared, abandoned
local modifiedWatchClick, shiftDown = false, false
IsModifiedClick = function(binding)
    return binding == "QUESTWATCHTOGGLE" and modifiedWatchClick
end
IsShiftKeyDown = function() return shiftDown end
MenuUtil = { CreateContextMenu = function(owner, build)
    local root = { owner = owner, buttons = {} }
    function root:CreateTitle(title) self.title = title end
    function root:CreateButton(label, action)
        self.buttons[label] = action
        return { SetEnabled = function() end }
    end
    build(owner, root)
    lastMenu = root
end }
QuestUtil = {
    CanRemoveQuestWatch = function() return true end,
    UntrackWorldQuest = function(id) stoppedWorld = id end,
    ShareQuest = function(id) shared = id end,
}
IsInGroup = function() return true end
QuestMapQuestOptions_AbandonQuest = function(id) abandoned = id end
ShowAchievementFrameForAchievement = function(id) openedAchievement = id end
ToggleEncounterJournal = function() openedJournal = true end
-- Called from addon code, this writes the LFG list state that
-- C_LFGList.Search (restricted) reads (ObjectivesActions.lua).
LFGListUtil_FindScenarioGroup = function()
    error("the Suite ran Blizzard's scenario group search from addon code")
end
local questActivity, openedFinder, foundQuest
C_LFGList = { CanCreateScenarioGroup = function() return true end,
    GetActivityIDForQuestID = function(id) return id == 77 and questActivity or nil end }
-- Insecure calls of these would taint the LFG list (ObjectivesActions.lua).
PVEFrame_ShowFrame = function() openedFinder = openedFinder and openedFinder + 1 or 1 end
LFGListUtil_FindQuestGroup = function(id) foundQuest = id end
PVEFrame = Widget(UIParent)
PVEFrame:Hide()
local shownPanel
ShowUIPanel = function(frame) shownPanel = frame end
QuestObjectiveFindGroupButtonMixin = { SetUp = function(self, id) self:SetAttribute("questID", id) end }
-- The scenario stage block creates its find-group button on first use.
ScenarioObjectiveTracker = { StageBlock = {} }
C_Timer = { After = function(_, callback) scheduled[#scheduled + 1] = callback end }
local function Drain()
    local pending = scheduled
    scheduled = {}
    for _, callback in ipairs(pending) do callback() end
end
local questUpdates = 0
C_QuestLog = {
    GetQuestsOnMap = function() end,
    GetNumQuestWatches = function() questUpdates = questUpdates + 1; return 1 end,
    GetQuestIDForQuestWatchIndex = function() return 42 end,
    GetNumWorldQuestWatches = function() return 0 end,
    GetTitleForQuestID = function(id) return id == 42 and "A New Hope" or nil end,
    GetQuestObjectives = function() return { { text = "Collect 3 items", type = "monster", finished = false } } end,
    IsComplete = function() return false end,
    RemoveQuestWatch = function(id) stoppedQuest = id end,
    IsPushableQuest = function() return true end,
    CanAbandonQuest = function() return true end,
}
C_SuperTrack = { GetSuperTrackedQuestID = function() return 0 end,
    SetSuperTrackedQuestID = function(id) superTracked = id end }
C_Scenario = { GetInfo = function() return nil end, IsInScenario = function() return false end }
Enum = { ContentTrackingType = { Achievement = 1 }, ContentTrackingStopType = { Manual = 2 } }
Enum.UIWidgetVisualizationType = { ScenarioHeaderTimer = 20 }
Enum.WidgetShownState = { Hidden = 0, Shown = 1 }
local widgetTime, widgetSetLookups, lastWidgetSetID = nil, 0, nil
C_UIWidgetManager = {
    GetTopCenterWidgetSetID = function() return nil end,
    GetAllWidgetsBySetID = function(setID)
        widgetSetLookups, lastWidgetSetID = widgetSetLookups + 1, setID
        return setID == 777 and widgetTime and { { widgetID = 901, widgetType = 20 } } or {}
    end,
    GetScenarioHeaderTimerWidgetVisualizationInfo = function()
        return widgetTime and { shownState = 1, timerMin = 0, timerMax = 180, timerValue = widgetTime }
    end,
}
C_ContentTracking = { GetTrackedIDs = function() return {} end }
C_ContentTracking.StopTracking = function(_, id) stoppedAchievement = id end
-- Neutral answers of the other quest APIs Retail and Forever both have: no
-- timers, quest items, classification, tasks or achievement criteria.
C_QuestLog.IsFailed = function() return false end
C_QuestLog.GetTimeAllowed = function() return nil end
GetQuestLogSpecialItemCooldown = function() return 0, 0, 0 end
GetBindingKey = function() end
C_QuestLog.GetLogIndexForQuestID = function() return nil end
C_QuestLog.GetInfo = function() return nil end
C_QuestInfoSystem = { GetQuestClassification = function() return nil end }
C_TaskQuest = { GetQuestTimeLeftSeconds = function() return nil end,
    GetQuestInfoByQuestID = function() return nil end, GetQuestZoneID = function() return nil end }
C_ScenarioInfo = { GetCriteriaInfo = function() return nil end }
C_Scenario.GetStepInfo = function() return nil end
QuestUtil.QuestShowsItemByIndex = function() return false end
QuestUtils_IsQuestWorldQuest = function() return false end
GetQuestProgressBarPercent = function() return nil end
GetAchievementNumCriteria = function() return 0 end
GetAchievementCriteriaInfo = function() return nil end
GetTaskInfo = function() return nil end
GetQuestObjectiveInfo = function() return nil end
GetQuestLogSpecialItemInfo = function() return nil end
UseQuestLogSpecialItem = function() end
-- Blizzard's global strings for the context menu labels.
OBJECTIVES_VIEW_ACHIEVEMENT, OBJECTIVES_STOP_TRACKING = "View achievement", "Stop tracking"
ENCOUNTER_JOURNAL, FIND_A_GROUP = "Adventure Guide", "Find group"
OBJECTIVES_SHOW_QUEST_MAP, OBJECTIVES_VIEW_IN_QUESTLOG = "Show on map", "View in Quest Log"
STOP_SUPER_TRACK_QUEST, SUPER_TRACK_QUEST = "Stop super tracking", "Super track quest"
SHARE_QUEST, ABANDON_QUEST_ABBREV = "Share quest", "Abandon quest"
QUEST_WATCH_CLICK_TO_COMPLETE = "(click to complete)"
-- No keystone runs until the Mythic+ section below replaces this.
C_ChallengeMode = { IsChallengeModeActive = function() return false end }
-- Blizzard_GameTooltip builds GameTooltip, with its data accessors, at startup
-- on every supported client.
GameTooltip = { shown = false }
function GameTooltip:SetOwner(owner) self.owner, self.link, self.achievement, self.item, self.text = owner end
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:IsOwned(owner) return self.owner == owner end
function GameTooltip:SetHyperlink(link) self.link = link end
function GameTooltip:SetAchievementByID(id) self.achievement = id end
function GameTooltip:SetQuestLogSpecialItem(index) self.item = index end
function GameTooltip:SetText(text) self.text = text end
function GameTooltip:Show() self.shown = true end
function GameTooltip:Hide() self.shown = false end
EventRegistry = { TriggerEvent = function() end }
IsInInstance = function() return false end
Enum.EventToastEventType = { QuestTurnedIn = 12, Scenario = 14, LevelUp = 0,
    LevelUpSpell = 1, LevelUpDungeon = 2, LevelUpRaid = 3, LevelUpPvP = 4,
    LevelUpOther = 15, FlightpointDiscovered = 25 }
hooksecurefunc = function(object, method, callback)
    local original = assert(object[method])
    object[method] = function(self, ...)
        local result = { original(self, ...) }
        callback(self, ...)
        return unpack(result)
    end
end
-- A distinct media path proves the modules read MSUF's shared font constant.
local SUITE_FONT = "Interface\\AddOns\\Test\\SuiteFont.ttf"
local suite = { Client = { isMainline = true, isForever = flavor == "Forever" },
    MSUFMedia = { font = SUITE_FONT }, Shape = { Family = function() return "square" end },
    ShapeArt = { Follow = function() end },
    Suite = { instances = {}, editMode = false, catalog = flavor == "Mainline" and { chamberControls = { isInTrainingRoom = function() return false end } } or {} },
    Safety = { HideOwnedTooltip = dofile(root .. "/tools/tests/suite_test_support.lua").LoadPlatform(root).Safety.HideOwnedTooltip,
        IsForbidden = function() return false end,
        CanAccessFrame = function(frame) return type(frame) == "table" and not frame.inaccessible end,
        Field = function(owner, key) return type(owner) == "table" and owner[key] or nil end },
    IsCombatLocked = function() return false end,
    -- The HUD text style reader (catalog HUD.lua); this contract draws no real fonts.
    HUDTextArgs = function() end }
local S = suite.Suite
local layerPlatform, coreLayers = dofile(root .. "/tools/tests/suite_test_support.lua").LayerPlatform(root)
S.ApplyHUDLayer = layerPlatform.ApplyHUDLayer
dofile(root .. "/tools/tests/suite_test_support.lua").IconSampling(root, suite)
suite.InCombat = suite.IsCombatLocked
S.KeyText = function(key) return key or '' end
S.GlobalFontPath = function() return SUITE_FONT end
-- The modules capture the readers when they load; this value stands in for a
-- secret one.
local secret = {}
secret.name = {}
S.Public = function(value) return value ~= secret and value ~= secret.name end
-- Platform.lua's IsSecret: the client's issecretvalue.
suite.IsSecret = function(value) return value == secret or value == secret.name end
-- Readable-number helpers as defined by MSUF_Suite_Modules/Runtime.lua.
S.Number = function(value) return S.Public(value) and type(value) == "number" and value == value end
S.Finite = function(value) return S.Number(value) and value > -math.huge and value < math.huge end
-- Shared text readers as defined by MSUF_Suite_Modules/Runtime.lua.
S.PublicText = function(value)
    return S.Public(value) and type(value) == "string" and value ~= "" and value or nil
end
-- The translation lookup (MSUF_Suite_Modules/Runtime.lua); English here.
S.Text = function(value) return value end
-- The Suite's one nameplate token list (MSUF_Suite_Modules/Runtime.lua).
S.NameplateUnits, S.NameplateUnit = dofile(root .. "/tools/tests/suite_test_support.lua").NameplateUnits(root)
S.ReadText = function(fn, ...)
    if type(fn) ~= "function" then return nil end
    return S.PublicText((fn(...)))
end
-- The client's securecallfunction (S.Dispatch) reports an error and returns
-- nothing; the caller goes on.
local reported = {}
S.Dispatch = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2)
end
-- MSUF_Suite/Core/Platform.lua: Dispatch(Finish, fn, ...) tells a call that
-- raised (nothing returned) from one that returned nothing.
suite.Finish = function(callback, ...) return true, callback(...) end
S.CreateFrame = CreateFrame
S.CreateTexture = function(parent) return parent:CreateTexture() end
S.CreateFontString = function(parent, ...) return parent:CreateFontString(...) end
S.SetStyledFont = function(widget, path, size) widget.fontPath = path; widget:SetFont(path, size) end
S.ResolveFont = function(key) return key ~= "" and key or nil end
S.RGB = function(hex)
    return tonumber(hex:sub(1, 2), 16) / 255,
        tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255
end
S.RegisterOwnedMover = function(id, element, spec) movers[id] = { element = element, spec = spec } end
S.Install = function(id, module) S.instances[id] = module end
S.Config = function(id) return S.instances[id].config end
S.Set = function(id, key, value) S.Config(id)[key] = value; return true end
local moduleStates = {}
S.ModuleState = function(id) moduleStates[id] = moduleStates[id] or {}; return moduleStates[id] end
-- Splits and raid records belong to the character (MSUF_Suite/Core/CharacterData.lua).
local characterData = {}
S.CharacterData = function(id) characterData[id] = characterData[id] or {}; return characterData[id] end
MutedHost = Widget(UIParent)
-- The shipped context timers (MSUF_Suite_Modules/Timers.lua) on a stub
-- context of module id.
local TimerContext
local function Context(id, module)
    local ctx = TimerContext(id, module, { events = {}, eventUnits = {}, hidden = {}, saved = {}, muted = {} })
    function ctx:Event(event, callback, _, unit) self.events[event], self.eventUnits[event] = callback, unit end
    function ctx:RemoveEvent(event) self.events[event] = nil end
    function ctx:Skin() return nil end
    function ctx:HideControl(frame, value) self.hidden[frame] = value end
    -- Like MSUF_Suite_Modules/Runtime.lua: the first value seen is the one
    -- to restore.
    function ctx:Property(frame, getter, setter, value)
        local saved = self.saved[frame] or {}
        self.saved[frame] = saved
        if saved[setter] == nil then saved[setter] = frame[getter](frame) end
        frame[setter](frame, value)
    end
    function ctx:Scale(frame, value) self:Property(frame, "GetScale", "SetScale", value) end
    -- Runtime.lua mutes a native frame under a shown, invisible host; it works
    -- in combat because only unprotected frames are muted.
    function ctx:Mute(frame)
        self.muted[frame] = self.muted[frame] or frame:GetParent()
        frame:SetParent(MutedHost)
        return true
    end
    function ctx:Unmute(frame)
        if self.muted[frame] and frame:GetParent() == MutedHost then frame:SetParent(self.muted[frame]) end
        self.muted[frame] = nil
    end
    ctx.HideUnprotected = ctx.HideControl
    function ctx:RestoreProperty(frame, setter)
        assert(S.Public(frame), "a restricted tracker child was used as a restore key")
        local saved = self.saved[frame]
        if saved and saved[setter] ~= nil then
            frame[setter](frame, saved[setter])
            saved[setter] = nil
        end
    end
    return ctx
end
-- The HUD files load in TOC order and share the runtime's private table.
-- The shared module helpers (S.ClockText, S.PublicField) come from the real
-- Surfaces.lua; this contract keeps its own frame and font stand-ins.
do
    local stubs = {}
    for _, key in ipairs({ "CreateFrame", "CreateTexture", "CreateFontString", "SetStyledFont", "RGB",
        "ResolveFont", "GlobalFontPath" }) do stubs[key] = S[key] end
    suite.Public, suite.Finite, suite.Number = S.Public, S.Finite, S.Number
    suite.RGB, suite.ResolveFont, suite.GlobalFontPath = S.RGB, S.ResolveFont, S.GlobalFontPath
    MSUFSuite = suite
    assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", MSUFSuite)
    assert(loadfile(root .. "/MSUF_Suite_Modules/Surfaces.lua"))("MSUF_Suite_Modules", {})
    for key, value in pairs(stubs) do S[key] = value end
end
suite.Dispatch = S.Dispatch
TimerContext = dofile(root .. "/tools/tests/suite_test_support.lua").ModuleTimers(root, S, suite)
local private = { NS = suite, Suite = S }
-- WoW Forever's biome line: the catalog's biome kinds for the painter and a counted place lookup
-- (MSUF_Suite_HUD/AnnouncementBiomes.lua has its own contract) for the zone banner.
local biomeReads = 0
if flavor == "Forever" then
    local _, catalog = dofile(root .. "/tools/tests/suite_test_support.lua").CatalogDefaults(root, "announcements", "HUD", suite.Client)
    suite.AnnouncementBiomes, suite.Text = assert(catalog.AnnouncementBiomes), S.Text
    private.AnnouncementBiomes = function() biomeReads = biomeReads + 1 return "forest city" end
end
assert(loadfile(root .. "/MSUF_Suite/Core/AnnouncementArt.lua"))("MSUF_Suite", suite)
assert(loadfile(root .. "/MSUF_Suite/Core/GlowBorder.lua"))("MSUF_Suite", suite)
-- Native recipe tracking remains separate from watched quest identities.
local trackedRecipes, trackedRecrafts, recipeReads = {}, {}, 0
local recipeInventory, recipeName = 0, "Glimmering Gemdust"
local recipeSchematic = { name = "Masterwork Sin'dorei Band", reagentSlotSchematics = {} }
local ingredient = { itemID = 1234 }
recipeSchematic.reagentSlotSchematics[1] = { required = true, reagentType = 0,
    quantityRequired = 5, reagents = { ingredient }, variableQuantities = {} }
C_TradeSkillUI = {
    GetRecipesTracked = function(recraft)
        assert(flavor ~= "Forever", "Forever must not read Retail recipe tracking")
        recipeReads = recipeReads + 1
        return recraft and trackedRecrafts or trackedRecipes
    end,
    GetRecipeSchematic = function() return recipeSchematic end,
}
C_Item = { GetItemNameByID = function() return recipeName end, RequestLoadItemDataByID = function() end }
ItemUtil = { GetCraftingReagentCount = function() return recipeInventory end }
PROFESSIONS_TRACKER_HEADER_PROFESSION = "Professions"
PROFESSIONS_CRAFTING_FORM_RECRAFTING_HEADER = "Recraft %s"
PROFESSIONS_TRACKER_REAGENT_FORMAT = "%s %s"
PROFESSIONS_TRACKER_REAGENT_COUNT_FORMAT = "%d/%d"
PROFESSIONS_TRACKER_REAGENT_RANGE_FORMAT = "%d-%d"
PROFESSIONS_TRACKING_VIEW_RECIPE, PROFESSIONS_UNTRACK_RECIPE = "View Recipe", "Untrack Recipe"
Enum.CraftingReagentType = { Basic = 0, Modifying = 1, Finishing = 2 }
-- Dialogs.lua and MicroMenu.lua: S.ContextMenu, S.GamepadUI and S.CanOpenNativeWindow.
for _, file in ipairs({ "Dialogs", "MicroMenu", "MythicPlusPull", "MythicPlus", "RaidRecords", "Raid", "QuestObjectiveLabel", "ObjectivesData",
    "ObjectivesQuestLog", "ObjectivesArrangement", "ObjectivesContent", "ObjectivesDetails", "ObjectivesActions",
    "ObjectivesAuctionator", "ObjectivesContentActions", "ObjectivesRows",
    "ObjectivesVoice", "ObjectivesViews", "ObjectivesTravel", "ObjectivesItems", "ObjectivesTracker", "Objectives", "Announcements" }) do
    assert(loadfile(dofile(root .. "/tools/tests/runtime_files.lua")(root, file) .. ".lua"))("MSUF_Suite_Modules", private)
end
local tracker = S.instances.objectives
tracker.context = Context("objectives", tracker)
tracker.config = { width = 310, height = 570, scale = 100, x = -40, y = -240,
    showWorldQuests = true, showBonus = true, showAchievements = true, showScenario = true, showRecipes = true }
-- Blizzard's tracker is a right-managed Edit Mode frame: a SetParent or Hide
-- from addon code runs its OnHide (RemoveManagedFrame and the container
-- layout that also places the protected boss frames) inside that call.
-- Its SetScale is EditModeSystemMixin:SetScaleOverride, Blizzard code that
-- re-anchors it and runs ManageFramePositions; an Edit Mode save then stores
-- offsets divided by that scale (Blizzard_EditMode/Shared/
-- EditModeSystemTemplates.lua). Its children are plain frames: the header,
-- the Edit Mode selection, and the modules ObjectiveTrackerManager:Init adds
-- through AddModule (ObjectiveTrackerModuleMixin:SetContainer reparents them).
ObjectiveTrackerFrame = Widget(UIParent)
local nativeTrackerChildren = {}
do
    local native = ObjectiveTrackerFrame
    function native:SetParent() error("the Suite reparented Blizzard's managed objective tracker") end
    function native:Hide() error("the Suite hid Blizzard's managed objective tracker") end
    function native:SetScale() error("the Suite scaled Blizzard's Edit Mode objective tracker") end
    function native:GetChildren() return secret, unpack(nativeTrackerChildren) end
    function native:AddModule(module)
        module:SetParent(self)
        nativeTrackerChildren[#nativeTrackerChildren + 1] = module
    end
    -- WoW Forever's tracker takes the gamepad's focus from its frame
    -- controls manager (Blizzard_ObjectiveTracker.lua there).
    if flavor == "Forever" then
        function native:FocusGamepad() self.gamepadFocused = true end
        function native:UnfocusGamepad() self.gamepadFocused = false end
    end
    for _, key in ipairs({ "Header", "Selection" }) do
        native[key] = Widget(native)
        nativeTrackerChildren[#nativeTrackerChildren + 1] = native[key]
    end
end
local nativeQuestModule = Widget(UIParent)
-- Blizzard's zone widget block, which the Suite follows (suite_tracker_sources_contract.lua).
UIWidgetObjectiveTracker = Widget(UIParent)
function UIWidgetObjectiveTracker:MarkDirty() end
local function NativeTrackerSuppressed()
    if tracker.context.hidden[ObjectiveTrackerFrame] ~= true or ObjectiveTrackerFrame:GetScale() ~= 1
        or ObjectiveTrackerFrame:GetParent() ~= UIParent or #nativeTrackerChildren < 2 then
        return false
    end
    for _, child in ipairs(nativeTrackerChildren) do
        if child:GetScale() >= .01 then return false end
    end
    return true
end
tracker:Enable()
assert(tracker.host.roleset == "objectives", "tracker must follow native visibility in pet battles")
assert(tracker.host.clamped and not ObjectiveTrackerFrame.clamped,
    "only the Suite tracker must stay on screen when the display shrinks")
do
    local c, host = tracker.config, tracker.host
    local originalX, originalY = c.x, c.y
    c.x, c.y = -2300, -1200
    private.Objectives.AnchorTracker(tracker)
    assert(host.clamped and host.point[2] == UIParent and host.point[4] == -2300 and host.point[5] == -1200
        and c.x == -2300 and c.y == -1200, "tracker recovery replaced the saved screen anchor")
    local dock, gap = Widget(UIParent), c.minimapDockGap
    c.minimapDockGap = 9
    private.Objectives.AnchorTracker(tracker, dock)
    assert(host.clamped and host.point[2] == dock and host.point[5] == -9, "tracker lost its minimap dock")
    c.minimapDockGap = gap
    c.x, c.y = originalX, originalY
    private.Objectives.AnchorTracker(tracker)
end
tracker:RegisterMovers() -- the controller registers movers after Enable
assert(NativeTrackerSuppressed(),
    "native objective tracker must lose alpha, mouse and hit area without a parent or scale change")
-- Modules join the tracker after the Suite's first suppression.
ObjectiveTrackerFrame:AddModule(nativeQuestModule)
assert(nativeQuestModule:GetScale() < .01 and NativeTrackerSuppressed(),
    "a module Blizzard adds to its tracker kept its hit area")
-- The right container sets the alpha back when the UI is shown again.
ObjectiveTrackerFrame.Header:SetScale(1)
tracker.context.events.GROUP_ROSTER_UPDATE(tracker, "GROUP_ROSTER_UPDATE")
assert(NativeTrackerSuppressed(), "raid roster changes must restore native tracker suppression")
local combatLocked = false
suite.IsCombatLocked = function() return combatLocked end
-- MSUF_Suite/Core/Platform.lua: the combat edge events decide by themselves.
suite.InCombat = function(event)
    if event == "PLAYER_REGEN_DISABLED" then return true end
    if event == "PLAYER_REGEN_ENABLED" then return false end
    return combatLocked
end
combatLocked = true
ObjectiveTrackerFrame.Header:SetScale(1)
tracker.context.events.GROUP_ROSTER_UPDATE(tracker, "GROUP_ROSTER_UPDATE")
assert(ObjectiveTrackerFrame.Header:GetScale() == 1,
    "protected combat transitions must defer native tracker changes")
combatLocked = false
tracker.context.events.PLAYER_REGEN_ENABLED(tracker, "PLAYER_REGEN_ENABLED")
assert(NativeTrackerSuppressed(), "native tracker must be hidden after combat ends")
-- FV-6: Forever's gamepad Quests shortcut focuses Blizzard's tracker while it
-- is shown (ShortcutsActionBar.lua SetUpDpadTop). While it holds the focus it
-- is visible and reachable again; the suppression returns with the focus.
if flavor == "Forever" then
    local gamepadUI = true
    InputUtil = { IsGamepadUIEnabled = function() return gamepadUI end }
    ObjectiveTrackerFrame:FocusGamepad()
    assert(not tracker.context.hidden[ObjectiveTrackerFrame] and ObjectiveTrackerFrame.Header:GetScale() == 1
        and nativeQuestModule:GetScale() == 1, "the gamepad's focus went to Blizzard's invisible tracker")
    tracker.context.events.GROUP_ROSTER_UPDATE(tracker, "GROUP_ROSTER_UPDATE")
    assert(not tracker.context.hidden[ObjectiveTrackerFrame], "a refresh hid the tracker the gamepad focuses")
    ObjectiveTrackerFrame:UnfocusGamepad()
    assert(NativeTrackerSuppressed(), "the native tracker stayed visible after the gamepad's focus left")
    -- Leaving the Gamepad UI never calls UnfocusGamepad
    -- (GamepadFrameControlsManagerMixin:UninitializeGamepad): the input
    -- switch ends the reveal, after combat when it comes in combat, and so
    -- does any later suppression outside the Gamepad UI.
    local transition = assert(tracker.context.events.INPUT_DEVICE_INTERFACE_TRANSITION,
        "Forever's tracker does not follow the input device switch")
    ObjectiveTrackerFrame:FocusGamepad()
    gamepadUI = false
    transition(tracker, "INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
    assert(NativeTrackerSuppressed(), "leaving the Gamepad UI left Blizzard's tracker shown over the Suite's")
    gamepadUI = true
    ObjectiveTrackerFrame:FocusGamepad()
    gamepadUI = false
    combatLocked = true
    transition(tracker, "INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
    assert(not tracker.context.hidden[ObjectiveTrackerFrame], "the input switch changed the tracker in combat")
    combatLocked = false
    tracker.context.events.PLAYER_REGEN_ENABLED(tracker, "PLAYER_REGEN_ENABLED")
    assert(NativeTrackerSuppressed(), "the reveal stayed after combat although the Gamepad UI was off")
    gamepadUI = true
    ObjectiveTrackerFrame:FocusGamepad()
    gamepadUI = false
    tracker.context.events.GROUP_ROSTER_UPDATE(tracker, "GROUP_ROSTER_UPDATE")
    assert(NativeTrackerSuppressed(), "a suppression outside the Gamepad UI kept the reveal")
    InputUtil = nil
else
    assert(tracker.context.events.INPUT_DEVICE_INTERFACE_TRANSITION == nil, "Retail listens for Forever's input switch")
end
assert(movers.objectives.element == "tracker" and tracker.rows["entry:quests:42"])
assert(tracker.host.shown and tracker.count.text == "1" and questUpdates == 1)
tracker.rows["entry:quests:42"]:Click()
assert(openedLog == 1 and openedQuest == 42, "quest title did not open its quest details")
openedQuest = nil
tracker.rows["line:quests:42:1"]:Click()
assert(openedLog == 2 and openedQuest == 42, "objective line did not open its quest details")
tracker.headerClick:Click()
assert(openedLog == 3, "tracker header did not open the quest log")
local questRow = tracker.rows["entry:quests:42"]
-- Row data clicked through a live row's handler. On Forever the rows are
-- InsecureActionButtonTemplate buttons, whose template reads attributes first.
local function RowData(data)
    function data:GetAttribute() end
    return data
end
-- The row height is read from the text's wrap at its own width, which is set
-- before the read instead of following anchors resolved later.
assert(questRow.text.width and questRow.text.width > 0 and questRow.text.width < questRow.width,
    "the objective text height was read before its width was known")
-- Hovering a row shows the quest link, the achievement, or the title.
questRow.OnEnter(questRow)
assert(GameTooltip.shown and GameTooltip.owner == questRow and GameTooltip.link == "quest:42",
    "a quest row did not show its quest tooltip")
questRow.OnHide(questRow)
assert(not GameTooltip.shown, "hidden quest row kept its tooltip")
questRow.OnEnter(questRow)
questRow.OnLeave(questRow)
assert(not GameTooltip.shown, "leaving a quest row kept its tooltip")
local achievementHover = { achievementID = 99, menuTitle = "Heroic" }
questRow.OnEnter(achievementHover)
assert(GameTooltip.owner == achievementHover and GameTooltip.achievement == 99 and not GameTooltip.link,
    "an achievement row did not show its achievement tooltip")
local scenarioHover = { menuTitle = "Delve" }
questRow.OnEnter(scenarioHover)
assert(GameTooltip.owner == scenarioHover and GameTooltip.text == "Delve", "a scenario row did not show its title")
questRow.OnLeave(questRow)
assert(GameTooltip.shown, "leaving another row hid a tooltip it does not own")
questRow.OnLeave(scenarioHover)
questRow:Click("RightButton")
assert(lastMenu.title == "A New Hope" and lastMenu.buttons["Stop tracking"]
    and lastMenu.buttons["Share quest"] and lastMenu.buttons["Abandon quest"]
    and openedLog == 3, "quest right-click did not open its context menu")
lastMenu.buttons["Stop tracking"]()
lastMenu.buttons["Share quest"]()
lastMenu.buttons["Abandon quest"]()
lastMenu.buttons["Super track quest"]()
assert(stoppedQuest == 42 and shared == 42 and abandoned == 42 and superTracked == 42)
stoppedQuest = nil
shiftDown = true
questRow.OnClick(questRow, "LeftButton")
assert(stoppedQuest == 42 and openedLog == 3,
    "Shift-left-click must untrack a quest without opening the quest log")
stoppedQuest = nil
shiftDown, modifiedWatchClick = false, true
questRow.OnClick(questRow, "LeftButton")
assert(stoppedQuest == 42 and openedLog == 3,
    "the configured quest-watch modifier must also untrack")
modifiedWatchClick = false
do
    local oldModifiedClick, oldChat, oldGetLink = IsModifiedClick, ChatFrameUtil, GetQuestLink
    local oldChatLocked = suite.ChatLocked
    local activeChat, locked, customModifier = {}, false, false
    local link, lookups, inserts = "|Hquest:42|h[A New Hope]|h", 0, 0
    IsModifiedClick = function(binding)
        return binding == "CHATLINK" and (shiftDown or customModifier) or oldModifiedClick(binding)
    end
    ChatFrameUtil = {
        GetActiveWindow = function() return activeChat end,
        InsertLink = function(value)
            assert(value == "|Hquest:42|h[A New Hope]|h")
            inserts = inserts + 1
            return true
        end,
    }
    GetQuestLink = function(id)
        assert(id == 42)
        lookups = lookups + 1
        return link
    end
    suite.ChatLocked = function() return locked end
    stoppedQuest, shiftDown = nil, true
    questRow:Click("LeftButton")
    assert(lookups == 1 and inserts == 1 and stoppedQuest == nil and openedLog == 3,
        "Shift-click with chat open must insert the quest link instead of untracking")
    shiftDown, customModifier = false, true
    tracker.rows["line:quests:42:1"]:Click("LeftButton")
    assert(lookups == 2 and inserts == 2 and openedLog == 3,
        "the configured chat-link modifier on an objective line must bypass the native quest window")
    questRow:Click("RightButton")
    assert(lastMenu.title == "A New Hope" and lookups == 2 and inserts == 2,
        "the chat-link modifier must preserve the right-click menu")
    customModifier, shiftDown, locked = false, true, true
    questRow:Click("LeftButton")
    assert(lookups == 2 and inserts == 2 and stoppedQuest == nil and openedLog == 3,
        "a blocked chat-link click must not insert, untrack or open the quest")
    locked, link = false, secret
    questRow:Click("LeftButton")
    link = nil
    questRow:Click("LeftButton")
    assert(lookups == 4 and inserts == 2 and stoppedQuest == nil and openedLog == 3,
        "a missing or secret link must not be inserted or fall through to another quest action")
    activeChat = nil
    questRow:Click("LeftButton")
    assert(lookups == 4 and inserts == 2 and stoppedQuest == 42 and openedLog == 3,
        "Shift-click with chat closed must still untrack without requesting a link")
    shiftDown = false
    IsModifiedClick, ChatFrameUtil, GetQuestLink = oldModifiedClick, oldChat, oldGetLink
    suite.ChatLocked = oldChatLocked
end
lastMenu = nil
questRow.collapse.OnClick(questRow.collapse, "RightButton")
assert(lastMenu and lastMenu.title == "A New Hope"
    and lastMenu.buttons["Super track quest"],
    "the quest collapse button must preserve the right-click context menu")
lastMenu = nil
local superTrackGetter = C_SuperTrack.GetSuperTrackedQuestID
C_SuperTrack.GetSuperTrackedQuestID = function() return nil end
questRow.OnClick(questRow, "RightButton")
assert(lastMenu and lastMenu.buttons["Super track quest"],
    "the context menu must offer focus when the current focus is unavailable")
C_SuperTrack.GetSuperTrackedQuestID = function() return 42 end
questRow.OnClick(questRow, "RightButton")
assert(lastMenu and lastMenu.buttons["Stop super tracking"],
    "the focused quest must offer a stop-focus action")
lastMenu.buttons["Stop super tracking"]()
assert(superTracked == 0, "stop-focus must clear Blizzard super tracking")
C_SuperTrack.GetSuperTrackedQuestID = superTrackGetter
tracker.rows["line:quests:42:1"]:Click("RightButton")
assert(lastMenu.title == "A New Hope", "objective line must use its parent quest menu")
questRow.OnClick(RowData { questID = 77, group = "world", tracked = true, menuTitle = "World Task" }, "RightButton")
assert(lastMenu.buttons["Stop tracking"] and not lastMenu.buttons["Abandon quest"])
lastMenu.buttons["Stop tracking"]()
assert(stoppedWorld == 77 and stoppedQuest == 42, "world quest used the wrong untrack API")
stoppedWorld = nil
shiftDown = true
questRow.OnClick(RowData { questID = 77, group = "world", tracked = true }, "LeftButton")
assert(stoppedWorld == 77 and openedLog == 3,
    "Shift-left-click must use the world quest untrack API")
shiftDown = false
questRow.OnClick(RowData { questID = 88, group = "bonus", menuTitle = "Bonus" }, "RightButton")
assert(lastMenu.buttons["Super track quest"] and not lastMenu.buttons["Stop tracking"],
    "automatic bonus objective must not offer an invalid untrack action")
questRow.OnClick(RowData { achievementID = 99, group = "achievements", menuTitle = "Heroic" }, "RightButton")
assert(lastMenu.buttons["View achievement"] and lastMenu.buttons["Stop tracking"])
lastMenu.buttons["Stop tracking"]()
assert(stoppedAchievement == 99, "achievement menu did not use content tracking")
stoppedAchievement = nil
shiftDown = true
questRow.OnClick(RowData { achievementID = 99, group = "achievements", tracked = true }, "LeftButton")
assert(stoppedAchievement == 99 and openedLog == 3,
    "Shift-left-click must untrack an achievement")
shiftDown = false
questRow.OnClick(RowData { group = "scenario", scenarioID = 123, menuTitle = "Delve" }, "RightButton")
assert(lastMenu.buttons["Adventure Guide"] and not lastMenu.buttons["Find group"],
    "the scenario menu must leave the group search to the row's secure group button")
if flavor == "Mainline" then
    lastMenu.buttons["Open group finder"]()
    assert(shownPanel == PVEFrame and not openedFinder,
        "the scenario menu must open the group finder through the secure panel delegate")
    shownPanel = nil
else
    assert(not lastMenu.buttons["Open group finder"], "Forever has no group finder menu action")
end
-- KS-2: in combat Blizzard's panel manager refuses the Suite's ShowUIPanel
-- (CheckProtectedFunctionsAllowed: "Interface action failed because of an
-- AddOn"). A row click then opens nothing and says why; its menu offers the
-- window actions switched off.
local printed = {}
S.Print = function(text) printed[#printed + 1] = text end
suite.RestrictedNotice = function() return "Blizzard blocks this right now." end
combatLocked = true
local logBefore = openedLog
questRow:Click("LeftButton")
tracker.headerClick:Click("LeftButton")
assert(openedLog == logBefore and printed[1] == "Blizzard blocks this right now.",
    "a row or header click in combat ran Blizzard's panel manager from the Suite (KS-2)")
local enabled = {}
MenuUtil.CreateContextMenu = function(owner, build)
    local root = { owner = owner, buttons = {} }
    function root:CreateTitle(title) self.title = title end
    function root:CreateButton(label, action)
        self.buttons[label] = action
        return { SetEnabled = function(_, value) enabled[label] = value end }
    end
    build(owner, root)
    lastMenu = root
end
questRow.OnClick(questRow, "RightButton")
assert(not lastMenu.buttons[OBJECTIVES_VIEW_IN_QUESTLOG], "the quest menu offered its window action in combat")
assert(enabled["Abandon quest"] ~= false, "Abandon quest must stay available outside the Gamepad UI")
combatLocked = false
-- WoW Forever's Gamepad UI: a row's left click clicks Blizzard's own button
-- from the row's InsecureActionButtonTemplate handler (PreClick sets it up):
-- the native tracker's quest header, the quest log micro button for the
-- header; the menu is the Suite's own list (S.ContextMenu).
if flavor == "Forever" then
    InputUtil = { IsGamepadUIEnabled = function() return true end }
    local clicked = {}
    local function NativeButton(name)
        local button = Widget(UIParent)
        button.name = name
        function button:Click() clicked[#clicked + 1] = name end
        function button:IsEnabled() return true end
        return button
    end
    QuestLogMicroButton = NativeButton("QuestLogMicroButton")
    local header = NativeButton("HeaderButton")
    QuestObjectiveTracker = { GetExistingBlock = function(_, id)
        return id == 42 and { used = true, HeaderButton = header } or nil
    end }
    logBefore = openedLog
    assert(questRow.template == "InsecureActionButtonTemplate" and questRow.PreClick,
        "a Forever row is not an InsecureActionButtonTemplate button with a PreClick")
    questRow.PreClick(questRow, "LeftButton")
    questRow.OnClick(questRow, "LeftButton")
    tracker.headerClick.PreClick(tracker.headerClick, "LeftButton")
    tracker.headerClick.OnClick(tracker.headerClick, "LeftButton")
    assert(clicked[1] == "HeaderButton" and clicked[2] == "QuestLogMicroButton" and openedLog == logBefore,
        "the Gamepad UI opened a quest window from the Suite's code instead of Blizzard's buttons")
    -- A right click clicks the native header with the right button from the
    -- template's handler: Blizzard's own quest menu (QuestObjectiveTrackerMixin:
    -- OnBlockHeaderClick, Abandon quest included) opens from secure code.
    local buttons = {}
    function header:Click(mouseButton)
        clicked[#clicked + 1] = "HeaderButton"
        buttons[#buttons + 1] = mouseButton
    end
    lastMenu = nil
    local listOwner, contextMenu = nil, S.ContextMenu
    S.ContextMenu = function(owner, generator)
        listOwner = owner
        return contextMenu ~= nil and generator ~= nil
    end
    questRow.PreClick(questRow, "RightButton")
    questRow.OnClick(questRow, "RightButton")
    assert(clicked[3] == "HeaderButton" and buttons[1] == "RightButton" and listOwner == nil and lastMenu == nil,
        "a right click did not open Blizzard's quest menu through the native header")
    -- Without a native header the menu is the Suite's own list (the list
    -- itself is suite_gamepad_openers_contract's menus case).
    local blocks = QuestObjectiveTracker
    QuestObjectiveTracker = nil
    questRow.PreClick(questRow, "RightButton")
    questRow.OnClick(questRow, "RightButton")
    assert(#clicked == 3 and lastMenu == nil and listOwner == questRow,
        "the Gamepad UI opened Blizzard's context menu from the Suite's call")
    QuestObjectiveTracker = blocks
    -- World quests and threat quests: their own modules' headers open the
    -- task map (left) and Blizzard's stop-tracking menu (right, while
    -- watched), not the quest log; a plain bonus objective's header answers
    -- nothing, so it keeps the quest log and the Suite's menu.
    local function TaskRow(data)
        data = RowData(data)
        function data:SetAttribute(key, value)
            self.attributes = self.attributes or {}
            self.attributes[key] = value
        end
        function data:GetAttribute(key) return self.attributes and self.attributes[key] end
        return data
    end
    local worldHeader, bonusHeader = NativeButton("WorldHeader"), NativeButton("BonusHeader")
    WorldQuestObjectiveTracker = { showWorldQuests = true, GetExistingBlock = function(_, id)
        return id == 77 and { used = true, HeaderButton = worldHeader } or nil
    end }
    BonusObjectiveTracker = { GetExistingBlock = function(_, id)
        return (id == 88 or id == 89) and { used = true, HeaderButton = bonusHeader } or nil
    end }
    local zone, watched, threat = C_TaskQuest.GetQuestZoneID, QuestUtils_IsQuestWatched, C_QuestLog.IsThreatQuest
    C_TaskQuest.GetQuestZoneID = function(id) return (id == 77 or id == 89) and 2022 or nil end
    QuestUtils_IsQuestWatched = function(id) return id == 77 end
    C_QuestLog.IsThreatQuest = function(id) return id == 89 end
    local function Press(data, mouseButton)
        local row = TaskRow(data)
        listOwner = nil
        questRow.PreClick(row, mouseButton)
        questRow.OnClick(row, mouseButton)
        return clicked[#clicked], row
    end
    local count = #clicked
    assert(Press({ questID = 77, group = "world", tracked = true }, "LeftButton") == "WorldHeader"
        and #clicked == count + 1, "a world quest row did not open its task map through the native header")
    Press({ questID = 77, group = "world", tracked = true, menuTitle = "World Task" }, "RightButton")
    assert(clicked[#clicked] == "WorldHeader" and #clicked == count + 2 and listOwner == nil,
        "a world quest row's right click did not open Blizzard's menu through the native header")
    assert(Press({ questID = 89, group = "bonus" }, "LeftButton") == "BonusHeader" and #clicked == count + 3,
        "a threat quest row did not open its task map through the native header")
    local _, threatRow = Press({ questID = 89, group = "bonus", menuTitle = "Threat" }, "RightButton")
    assert(#clicked == count + 3 and listOwner == threatRow, "a threat quest's right click took a header without a menu")
    assert(Press({ questID = 88, group = "bonus" }, "LeftButton") == "QuestLogMicroButton" and #clicked == count + 4,
        "a bonus objective's left click went to a header that answers nothing")
    local _, bonusRow = Press({ questID = 88, group = "bonus", menuTitle = "Bonus" }, "RightButton")
    assert(#clicked == count + 4 and listOwner == bonusRow, "a bonus objective's right click lost the Suite's menu")
    C_TaskQuest.GetQuestZoneID, QuestUtils_IsQuestWatched, C_QuestLog.IsThreatQuest = zone, watched, threat
    WorldQuestObjectiveTracker, BonusObjectiveTracker = nil, nil
    -- In combat the template acts on nothing: the Suite's menu (KS-2 rules).
    combatLocked = true
    questRow.PreClick(questRow, "RightButton")
    questRow.OnClick(questRow, "RightButton")
    assert(#clicked == count + 4 and listOwner == questRow, "a combat right click went to Blizzard's header")
    combatLocked = false
    S.ContextMenu = contextMenu
    InputUtil, QuestLogMicroButton, QuestObjectiveTracker = nil, nil, nil
end
local before = setPoints
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
tracker.context.events.QUEST_WATCH_UPDATE(tracker, "QUEST_WATCH_UPDATE")
assert(#scheduled == 1, "burst should schedule one objective refresh")
Drain()
assert(questUpdates == 2 and setPoints == before, "unchanged objectives should not lay out again")
-- Refreshes reuse collected entry tables and one shared flush callback.
local questEntry, questLine = tracker.sources.quests[1], tracker.sources.quests[1].lines[1]
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
local flushCallback = scheduled[1]
Drain()
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
assert(scheduled[1] == flushCallback, "each refresh request allocated a new callback")
Drain()
assert(tracker.sources.quests[1] == questEntry and tracker.sources.quests[1].lines[1] == questLine
    and questUpdates == 4 and setPoints == before, "a quest refresh allocated new entry tables")
questUpdates = 2
tracker.config.colorStyle = 2
tracker.config.backgroundColor = "224466"
tracker.config.titleColor = "ffffff"
tracker.config.textColor = "ffffff"
tracker.config.mutedColor = "aaaaaa"
tracker.config.completeColor = "00ff00"
tracker.config.dividerColor = "bbbbbb"
for _, key in ipairs({ "scenarioColor", "focusedColor", "campaignColor", "importantColor",
    "completeGroupColor", "questsColor", "worldColor", "bonusColor", "achievementsColor", "recipesColor" }) do
    tracker.config[key] = "ff0000"
end
tracker.config.entrySize = 18
tracker:Refresh()
assert(questUpdates == 2, "tracker color and font changes must reuse collected objectives")
assert(math.abs(tracker.background.color[1] - 34 / 255) < .001
    and tracker.rows["entry:quests:42"].text.textColor[1] == 1
    and tracker.rows["entry:quests:42"].text.fontSize == 18,
    "tracker custom colors must reach its owned frame")
do
    local c, resolve, create = tracker.config, suite.ResolveTexture, CreateColor
    local oldAlpha, oldHeader = c.backgroundOpacity, c.showHeader
    suite.ResolveTexture = function(key) return "hud/" .. key end
    CreateColor = function(...) return { ... } end
    c.showHeader, c.backgroundOpacity, c.backgroundTexture = true, 0, "list"
    c.headerOpacity, c.headerColor, c.headerTexture = 70, "001122", "title"
    c.headerGradient, c.headerAccent, c.headerAccentColor = 25, true, "1166ff"
    tracker:Refresh()
    local band = assert(tracker.host.suiteTrackerHeading, "missing independent tracker heading")
    assert(tracker.background.texture == "hud/list" and tracker.background.tint[4] == 0)
    assert(band.texture == "hud/title" and band.tint[4] == .70 and band.line:IsShown())
    assert(band.surfaceEdges[8].gradient[1] == "VERTICAL" and band.surfaceEdges[8].gradient[2][4] == .70 * .25)
    c.headerTint, c.headerDirection, c.headerBorderSize, c.headerBorderColor = "ff0000", 9, 2, "00ff00"
    tracker:Refresh()
    local left = assert(band.surfaceEdges and band.surfaceEdges[1], "left and lower edge must be independently selectable")
    assert(left.gradient[1] == "HORIZONTAL" and left.gradient[2][1] == 1 and band.line.color[3] == 1)
    assert(band.surfaceBorder[1]:IsShown() and band.surfaceBorder[1].color[2] == 1)
    c.headerDirection, c.headerBorderSize = 8, 0
    tracker:Refresh()
    assert(not left:IsShown() and not band.surfaceBorder[1]:IsShown())
    c.headerDirection = 9
    tracker:Refresh()
    assert(left == band.surfaceEdges[1] and left:IsShown(), "gradient recreated on repaint")
    c.headerTint, c.headerDirection = "", 8
    c.showHeader = false
    tracker:Refresh()
    assert(not band:IsShown() and not band.line:IsShown() and not band.surfaceEdges[8]:IsShown() and not left:IsShown())
    c.showHeader, c.backgroundOpacity, c.backgroundTexture = true, 34, ""
    c.headerOpacity, c.headerTexture = 0, ""
    tracker:Refresh()
    assert(not band:IsShown() and tracker.background.color[4] == .34 and tracker.background.tint[1] == 1)
    c.groupHeaderOpacity, c.groupHeaderColor, c.groupHeaderTint = 50, "111122", "ff5500"
    c.groupHeaderGradient, c.groupHeaderDirection, c.groupHeaderLine = 40, 6, 3
    c.groupHeaderAccentColor, c.groupHeaderBorderSize, c.groupHeaderBorderColor = "11cc11", 1, "1144ee"
    tracker:Refresh()
    local group = assert(tracker.rows["section:quests"].customHeading)
    assert(group.surfaceEdges[4].gradient[3][4] == .2 and group.surfaceEdges[2].gradient[3][1] == 1)
    assert(group.line:IsShown() and group.surfaceBorder[1]:IsShown() and not tracker.rows["entry:quests:42"].customHeading)
    c.groupHeaderOpacity, c.groupHeaderLine, c.groupHeaderBorderSize = 0, 1, 0
    tracker:Refresh()
    assert(not group:IsShown() and not group.line:IsShown() and not group.surfaceEdges[4]:IsShown())
    c.backgroundOpacity, c.showHeader = oldAlpha, oldHeader
    suite.ResolveTexture, CreateColor = resolve, create
    tracker:Refresh()
end
local sectionRow, entryRow = tracker.rows["section:quests"], tracker.rows["entry:quests:42"]
do
    local defaults, ns = dofile(root .. "/tools/tests/suite_test_support.lua").CatalogDefaults(root, "objectives", "HUD", suite.Client)
    assert(defaults.illustratedGroupHeadings == false and not sectionRow.headingIcon)
    suite.TrackerHeadingArt = ns.TrackerHeadingArt
    local icon
    for _, enabled in ipairs({ true, false, true, false }) do
        tracker.config.illustratedGroupHeadings = enabled
        tracker:Refresh()
        assert(sectionRow.headingIcon and sectionRow.headingIcon:IsShown() == enabled
            and sectionRow.headingBand:IsShown() == enabled and not entryRow.headingBand)
        assert(not icon or icon == sectionRow.headingIcon, "repaint recreated group art")
        icon = sectionRow.headingIcon
        assert(sectionRow.measureLeft == (enabled and 32 or 12))
        if enabled then
            assert(icon.texture == ns.TrackerHeadingArt.quests and sectionRow.layoutHeight >= 26)
        end
    end
    assert(questUpdates == 2, "heading decoration must not rescan the quest log")
end
for _, underlines in ipairs({ true, false, true, false }) do
    tracker.config.groupUnderlines = underlines
    tracker:Refresh()
    assert(sectionRow.stripe.point[1] == (underlines and "BOTTOMRIGHT" or "BOTTOMLEFT")
        and sectionRow.stripe:IsShown() and entryRow.stripe:IsShown() == not underlines,
        "tracker group underline toggle lost its geometry or leaked onto quest rows")
    assert(not underlines or math.abs(sectionRow.stripe.color[1] - 187 / 255) < .001,
        "tracker underline ignored its authored divider color")
end
local sectionPoints, entryPoints = sectionRow.pointCalls, entryRow.pointCalls
C_QuestLog.GetQuestObjectives = function()
    return { { text = "Collect 4 items", type = "monster", finished = false } }
end
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
Drain()
assert(tracker.rows["line:quests:42:1"].text.text == "Collect 4 items"
    and sectionRow.pointCalls == sectionPoints and entryRow.pointCalls == entryPoints,
    "changing one objective should leave unchanged row geometry alone")
do
    local oldFailed = FAILED
    FAILED = "Failed"
    C_QuestLog.IsFailed = function(id) return id == 42 end
    tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
    Drain()
    assert(tracker.rows["line:quests:42:1"].text.text == FAILED, "failed quests still displayed active objectives")
    C_QuestLog.IsFailed, FAILED = function() return false end, oldFailed
    tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
    Drain()
    assert(tracker.rows["line:quests:42:1"].text.text == "Collect 4 items")
end
-- Global criteria can fire on each kill. Only a known empty list can ignore them.
do
    local events, tracked, earned, progress = tracker.context.events, true, false, "One"
    local oldIDs, oldCount, oldLine = C_ContentTracking.GetTrackedIDs, GetAchievementNumCriteria, GetAchievementCriteriaInfo
    local reads = 0
    C_ContentTracking.GetTrackedIDs = function()
        reads = reads + 1
        if tracked == nil then return secret end
        return tracked and { 98 } or {}
    end
    GetAchievementInfo = function(id) return id, "Test", 10, false, nil, nil, nil, nil, nil, nil, nil, nil, earned end
    GetAchievementNumCriteria = function() return 1 end
    GetAchievementCriteriaInfo = function() return progress, 1, false end
    assert(not events.CRITERIA_UPDATE, "unrelated criteria must not rebuild the objective tracker")
    events.TRACKED_ACHIEVEMENT_LIST_CHANGED(tracker, "TRACKED_ACHIEVEMENT_LIST_CHANGED")
    Drain()
    local key = "line:achievements:98:1"
    assert(tracker.rows[key].text.text == "One" and reads == 1)
    assert(events.CRITERIA_UPDATE, "tracked criteria must keep their fallback")
    progress = "Two"
    events.TRACKED_ACHIEVEMENT_UPDATE(tracker, "TRACKED_ACHIEVEMENT_UPDATE", 98)
    events.TRACKED_ACHIEVEMENT_UPDATE(tracker, "TRACKED_ACHIEVEMENT_UPDATE", 98)
    Drain()
    assert(tracker.rows[key].text.text == "Two" and reads == 2, "tracked progress must coalesce and repaint")
    earned = true
    events.ACHIEVEMENT_EARNED(tracker, "ACHIEVEMENT_EARNED", 98)
    Drain()
    assert(not tracker.rows[key] and events.CRITERIA_UPDATE, "earned but still tracked is not an empty list")
    earned = false
    events.CONTENT_TRACKING_UPDATE(tracker, "CONTENT_TRACKING_UPDATE", Enum.ContentTrackingType.Achievement, 98, true)
    Drain()
    assert(tracker.rows[key])
    tracked = false
    events.TRACKED_ACHIEVEMENT_LIST_CHANGED(tracker, "TRACKED_ACHIEVEMENT_LIST_CHANGED")
    Drain()
    assert(not tracker.rows[key] and reads == 5 and not events.CRITERIA_UPDATE, "removed achievement still active")
    tracked = nil
    events.TRACKED_ACHIEVEMENT_LIST_CHANGED(tracker, "TRACKED_ACHIEVEMENT_LIST_CHANGED")
    Drain()
    assert(events.CRITERIA_UPDATE, "unknown list must keep listening")
    tracked = false
    events.CRITERIA_UPDATE(tracker, "CRITERIA_UPDATE")
    Drain()
    assert(not events.CRITERIA_UPDATE and reads == 7, "failed to recover after restriction")
    C_ContentTracking.GetTrackedIDs, GetAchievementNumCriteria, GetAchievementCriteriaInfo = oldIDs, oldCount, oldLine
end
GetAchievementInfo = function(id) return id, "Heroic", 10, false end
C_ContentTracking.GetTrackedIDs = function() return { 99 } end
SCENARIO_STAGE_STATUS = "Stage %d of %d"
C_Scenario.GetInfo = function()
    return "Delve", 1, 2, nil, nil, nil, nil, nil, nil, nil, nil, nil, 123
end
C_Scenario.GetStepInfo = function() return "Stage one", "Do the thing", 0 end
do
    local main, done = C_Scenario.GetStepInfo, false
    C_Scenario.IsInScenario = function() return true end
    C_Scenario.GetBonusSteps = function() return { 5, 6, 7 } end
    C_Scenario.GetSupersededObjectives = function() return { { 6, 5 } } end
    C_Scenario.GetStepInfo = function(index)
        if index then return "Bonus", "", 1, false, true, false, index ~= 7 end
        return main()
    end
    C_ScenarioInfo.GetCriteriaInfoByStep = function(step)
        return { description = "Collect", quantity = 2, totalQuantity = 4, completed = done and step == 5 }
    end
    tracker.context.events.SCENARIO_BONUS_VISIBILITY_UPDATE(tracker, "SCENARIO_BONUS_VISIBILITY_UPDATE")
    Drain()
    assert(tracker.rows["line:bonus:-5:1"].text.text == "2/4 Collect" and not tracker.rows["entry:bonus:-5"].questID)
    assert(not tracker.rows["entry:bonus:-6"] and not tracker.rows["entry:bonus:-7"])
    done = true
    tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
    Drain()
    assert(not tracker.rows["entry:bonus:-5"] and tracker.rows["entry:bonus:-6"])
    C_Scenario.GetStepInfo, C_Scenario.IsInScenario = main, function() return false end
    C_Scenario.GetBonusSteps, C_Scenario.GetSupersededObjectives, C_ScenarioInfo.GetCriteriaInfoByStep = nil, nil, nil
end
-- The event names the trackable type; achievements are one of two sources it feeds.
tracker.context.events.CONTENT_TRACKING_UPDATE(tracker, "CONTENT_TRACKING_UPDATE",
    Enum.ContentTrackingType.Achievement, 99, true)
tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
Drain()
local achievementRow = tracker.rows["entry:achievements:99"]
local scenarioRow = tracker.rows["entry:scenario:0"]
assert(achievementRow and achievementRow.mouse and achievementRow.achievementID == 99
    and scenarioRow and scenarioRow.mouse and scenarioRow.scenarioID == 123
    and tracker.rows["line:scenario:0:1"].mouse
    and tracker.rows["line:scenario:0:1"].text.text == "Stage 1 of 2: Stage one",
    "achievement and scenario objectives must be interactive rows")
C_Scenario.GetStepInfo = function()
    return "Void Cleansing", "Kill the Void-Enraged beasts.", 2, nil, nil, nil, nil, nil, nil, 37.5
end
C_ScenarioInfo.GetCriteriaInfo = function() error("step-wide progress must replace criteria") end
tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
Drain()
local stageProgress = tracker.rows["line:scenario:0:2"]
assert(stageProgress and stageProgress.text.text == "Kill the Void-Enraged beasts.  38%"
    and stageProgress.progress.shown and stageProgress.progress.value == 37.5
    and not tracker.rows["line:scenario:0:3"],
    "first scenario stage omitted its native weighted percentage")
do
    local measure, measurements, points = stageProgress.text.GetStringHeight, 0, stageProgress.pointCalls
    function stageProgress.text:GetStringHeight()
        measurements = measurements + 1
        return measure(self)
    end
    C_Scenario.GetStepInfo = function()
        return "Void Cleansing", "Kill the Void-Enraged beasts.", 2, nil, nil, nil, nil, nil, nil, 37.9
    end
    tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
    Drain()
    assert(stageProgress.progress.value == 37.9 and stageProgress.text.text == "Kill the Void-Enraged beasts.  38%"
        and stageProgress.pointCalls == points and measurements == 0,
        "stable text and geometry were remeasured when only live progress changed")
    stageProgress.text.GetStringHeight = measure
end
C_Scenario.GetStepInfo = function()
    return "Void Cleansing", "Kill the Void-Enraged beasts.", 2, nil, nil, nil, nil, nil, nil, 0
end
tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
Drain()
assert(stageProgress.text.text == "Kill the Void-Enraged beasts.  0%"
    and stageProgress.progress.shown and stageProgress.progress.value == 0,
    "the first stage must show a real zero-percent progress bar")
C_Scenario.GetStepInfo = function() return "Make Way", "Unbind the sentries.", 2 end
C_ScenarioInfo.GetCriteriaInfo = function(index)
    if index == 1 then return { description = "Sentry activated", quantity = 1, totalQuantity = 3 } end
    return { description = "Void Forces cleared", quantity = 40, isWeightedProgress = true }
end
tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
Drain()
assert(tracker.rows["line:scenario:0:1"].text.text == "Stage 1 of 2: Make Way"
    and tracker.rows["line:scenario:0:3"].text.text == "1/3 Sentry activated"
    and tracker.rows["line:scenario:0:4"].text.text == "Void Forces cleared  40%"
    and tracker.rows["line:scenario:0:4"].progress.value == 40,
    "first-stage criteria lost native counts or weighted progress")
local ordinaryWidgets = C_UIWidgetManager.GetAllWidgetsBySetID
Enum.UIWidgetVisualizationType.ScenarioHeaderDelves = 29
C_UIWidgetManager.GetAllWidgetsBySetID = function(setID)
    if setID == 888 then return { { widgetID = 902, widgetType = 29 } } end
    return ordinaryWidgets(setID)
end
C_UIWidgetManager.GetScenarioHeaderDelvesWidgetVisualizationInfo = function()
    return { shownState = 1 }
end
C_Scenario.GetStepInfo = function()
    return "Twilight Crypts", nil, 1, nil, nil, nil, nil, nil, nil, nil, nil, 888
end
local hostages, hostagesDone = 0, false
C_ScenarioInfo.GetCriteriaInfo = function()
    return { description = "Hostages freed", quantity = hostages, totalQuantity = 20,
        isFormatted = false, isWeightedProgress = false, completed = hostagesDone }
end
tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
Drain()
local delveRow = tracker.rows["entry:scenario:0"]
local delveHeader = assert(delveRow.scenarioHeader)
local hostageRow = tracker.rows["line:scenario:0:2"]
assert(delveHeader.template == "UIWidgetContainerTemplate" and delveHeader.widgetSetID == 888
    and delveHeader.shown and not delveRow.text.shown and delveRow.layoutHeight >= 80
    and hostageRow.text.text == "0/20 Hostages freed",
    "Delves must retain the native header and the initial scenario count")
local headerRegistrations, beforeHostages = delveHeader.registrations, questUpdates
hostages = 1
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
Drain()
assert(hostageRow.text.text == "1/20 Hostages freed" and delveRow.scenarioHeader == delveHeader
    and delveHeader.registrations == headerRegistrations and questUpdates == beforeHostages,
    "criterion progress must update without rebuilding the native header or quest sources")
local oldHostageY = hostageRow.layoutY
delveHeader:SetHeight(110)
delveHeader.OnSizeChanged(delveHeader)
Drain()
assert(delveRow.layoutHeight >= 110 and hostageRow.layoutY > oldHostageY,
    "a changing native header height must reposition the criteria below it")
hostages, hostagesDone = 20, true
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
Drain()
assert(hostageRow.text.text == "20/20 Hostages freed"
    and hostageRow.text.textColor[2] == 1,
    "completed scenario criteria must retain their count and completion color")
delveHeader.OnHide(delveHeader)
assert(delveHeader.widgetSetID == nil, "a hidden tracker must unregister its native widget set")
delveHeader.OnShow(delveHeader)
assert(delveHeader.widgetSetID == 888, "showing the tracker must restore its active native widget set")
C_UIWidgetManager.GetAllWidgetsBySetID = ordinaryWidgets
C_Scenario.GetStepInfo = function() return "Stage one", "Do the thing", 0 end
C_ScenarioInfo.GetCriteriaInfo = function() return nil end
tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
Drain()
assert(delveHeader.widgetSetID == nil and not delveHeader.shown and delveRow.text.shown,
    "leaving a Delve must remove the native header and restore the ordinary title")
achievementRow.OnClick(achievementRow, "RightButton")
assert(lastMenu.buttons["View achievement"], "achievement row did not expose its menu")
scenarioRow.OnClick(scenarioRow, "RightButton")
assert(lastMenu.buttons["Adventure Guide"]
    and (flavor ~= "Mainline" or lastMenu.buttons["Open group finder"]), "scenario row did not expose its menu")
assert(movers.objectives.spec.xKey == "x" and movers.objectives.spec.yKey == "y")
assert(#movers.objectives.spec.extraControls == 3
    and movers.objectives.spec.extraControls[1].id == "width"
    and movers.objectives.spec.extraControls[2].id == "height"
    and movers.objectives.spec.extraControls[3].id == "scale",
    "objective tracker popup omitted its scale control")
assert(movers.objectives.spec.extraControls[3].set(125) and tracker.config.scale == 125)
assert(movers.objectives.spec.extraControls[3].set(100))
local banner = S.instances.announcements
banner.context = Context("announcements", banner)
banner.config = { zone = true, eventToasts = true, quests = false,
    achievements = true, level = false, scenario = false,
    duration = 4, scale = 100, anchor = 1, x = 0, y = -90 }
ZoneTextFrame = Widget(UIParent)
SubZoneTextFrame = Widget(UIParent)
-- Mists-flavor banners: Retail and Forever never build them, so the
-- announcements never look them up.
local mistsBanners = {}
for _, name in ipairs({ "LevelUpDisplay", "LevelUpDisplaySide", "WorldQuestCompleteBannerFrame" }) do
    mistsBanners[name] = true
end
local globalLookups = setmetatable({}, { __index = function(_, key)
    assert(not mistsBanners[key], "the announcements looked up the Mists-only banner " .. tostring(key))
end })
setmetatable(_G, { __index = globalLookups })
EventToastManagerFrame = Widget(UIParent)
function EventToastManagerFrame:DisplayToast(info)
    self.currentDisplayingToast = info and { toastInfo = info } or nil
end
local achievement = Widget(UIParent)
AchievementAlertSystem = { alertFramePool = {
    EnumerateActive = function()
        local used = false
        return function() if not used then used = true; return achievement end end
    end,
} }
function AchievementAlertSystem.setUpFunction(frame, id) frame.id = id end
function AchievementAlertSystem:ShowAlert(id)
    self.setUpFunction(achievement, id)
    achievement:SetParent(UIParent)
end
local worldQuest, scenarioAlert = Widget(UIParent), Widget(UIParent)
WorldQuestCompleteAlertSystem = { alertFramePool = {
    EnumerateActive = function()
        local used = false
        return function() if not used then used = true; return worldQuest end end
    end,
} }
function WorldQuestCompleteAlertSystem:ShowAlert() worldQuest:SetParent(UIParent) end
ScenarioAlertSystem = { alertFramePool = {
    EnumerateActive = function()
        local used = false
        return function() if not used then used = true; return scenarioAlert end end
    end,
} }
function ScenarioAlertSystem:ShowAlert() scenarioAlert:SetParent(UIParent) end
banner:Enable()
banner:RegisterMovers() -- the controller registers movers after Enable
assert(movers.announcements.element == "banner" and ZoneTextFrame:GetParent() == MutedHost)
setmetatable(_G, nil)
assert(movers.announcements.spec.extraControls[1].id == "scale"
    and movers.announcements.spec.extraControls[1].set(125)
    and banner.config.scale == 125,
    "announcements popup omitted its scale control")
assert(movers.announcements.spec.extraControls[1].set(100))
assert(SubZoneTextFrame:GetParent() == MutedHost and EventToastManagerFrame:GetParent() == UIParent)
AchievementAlertSystem:ShowAlert()
assert(achievement:GetParent() == UIParent, "unreadable achievement must retain its native fallback")
-- Unreadable native achievements keep their fallback in combat too; other
-- represented toasts remain suppressed alongside the owned banner.
combatLocked = true
AchievementAlertSystem:ShowAlert()
EventToastManagerFrame:DisplayToast(nil)
combatLocked = false
assert(achievement:GetParent() == UIParent and EventToastManagerFrame:GetParent() == UIParent,
    "combat lost the native fallback or restored a represented toast")
banner.context.events.QUEST_ACCEPTED(banner, "QUEST_ACCEPTED", 42)
assert(not banner.host.shown and #banner.queue == 0, "optional quest alerts must stay off")
GetSubZoneText = function() return "The Coreway" end
banner.context.events.ZONE_CHANGED(banner, "ZONE_CHANGED")
banner.context.events.ZONE_CHANGED_INDOORS(banner, "ZONE_CHANGED_INDOORS")
assert(#scheduled == 1, "zone burst should be coalesced")
Drain()
assert(banner.host.shown and banner.title.text == "The Coreway")
assert(banner.title.fontPath == SUITE_FONT and tracker.font == SUITE_FONT,
    "HUD text must default to MSUF's shared font")
assert(banner.subtitle.text == "Dornogal" and movers.announcements.spec.point() == "TOP"
    and banner.host.point[1] == "TOP", "new announcements should start at top center")
do
    local current, expires = banner.current, banner.expiresAt
    local art = banner.art
    local top, bottom = unpack(art.accents)
    assert(art.background.shown and top.shown and bottom.shown,
        "missing artwork setting must preserve existing announcement art")
    local resolve = suite.ResolveTexture
    suite.ResolveTexture = function(key) return "hud/" .. key end
    banner.config.backgroundTexture, banner.config.backgroundOpacity = "zone", 29
    banner:Refresh()
    assert(art.background.texture == "hud/zone" and art.background.tint[4] == .29)
    local create = CreateColor
    CreateColor = function(...) return { ... } end
    banner.config.surfaceGradient, banner.config.surfaceDirection, banner.config.surfaceTint = 50, 12, "00ff00"
    banner.config.artAccentColor = "ff0000"
    banner:Refresh()
    assert(art.background.surfaceBits == 12 and art.background.surfaceEdges[4].gradient[3][2] == 1)
    assert(top.color[1] == 1 and top.color[2] == 0 and banner.expiresAt == expires, "banner accent changed the active announcement")
    banner.config.surfaceGradient, banner.config.artAccentColor = 0, ""
    banner:Refresh()
    assert(not art.background.surfaceEdges[4]:IsShown())
    CreateColor = create
    banner.config.backgroundTexture, banner.config.backgroundOpacity = nil, nil
    suite.ResolveTexture = resolve
    banner:Refresh()
    assert(art.background.tint[1] == 1 and art.background.tint[4] == 1)
    for _, enabled in ipairs({ false, true, false, true }) do
        banner.config.showBoxArt = enabled
        banner:Refresh()
        assert(art.background.shown and top.shown == enabled and bottom.shown == enabled,
            "artwork toggle must leave the runtime background visible")
        for _, edge in ipairs(art.border) do
            assert(edge.shown == enabled, "runtime frame did not follow the artwork toggle")
        end
        assert(banner.host.shown and banner.title.shown and banner.subtitle.shown
            and banner.title.text == "The Coreway" and banner.subtitle.text == "Dornogal",
            "announcement artwork switch hid or changed its text")
        assert(banner.current == current and banner.expiresAt == expires,
            "announcement artwork switch restarted the active announcement")
    end
    for _, enabled in ipairs({ false, true }) do
        banner.config.showBoxArt = enabled
        banner.config.backgroundOpacity = 0
        banner:Refresh()
        assert(not art.background.shown and top.shown == enabled and bottom.shown == enabled,
            "zero background opacity must leave artwork visibility independent")
        assert(#art.border == 4, "runtime banner has no dedicated frame")
        for _, edge in ipairs(art.border) do
            assert(edge.shown == enabled and edge.color[4] > 0,
                "background opacity changed the runtime frame")
        end
        assert(banner.current == current and banner.expiresAt == expires,
            "background opacity edit restarted the active announcement")
    end
    banner.config.showBoxArt, banner.config.backgroundOpacity = nil, nil
    local oldTexture = C_Texture
    C_Texture = { GetAtlasInfo = function() return {} end }
    for _, choice in ipairs({
        { 2, "NPE_ArrowRight", "NPE_ArrowLeft", 65 },
        { 3, "levelup-bar-gold", "levelup-bar-gold", 14 },
        { 4, "levelup-glow-gold", nil, 14 },
        { 1, nil, nil, 14 },
    }) do
        banner.config.artStyle = choice[1]
        banner.config.artAccentColor = choice[1] == 2 and "ff0000" or ""
        banner:Refresh()
        assert(top.tint[2] == (choice[1] == 2 and 0 or 1), "announcement artwork retained the previous tint")
        assert(top == art.accents[1] and bottom == art.accents[2]
            and top.atlas == choice[2] and bottom.atlas == choice[3],
            "live banner did not reuse its textures for the selected artwork")
        assert(art.inset == choice[4] and banner.title.point[2] == -choice[4],
            "banner headline did not reserve space for the arrows")
        assert(banner.current == current and banner.expiresAt == expires,
            "artwork selection restarted the current banner")
    end
    C_Texture = { GetAtlasInfo = function() return nil end }
    banner.config.artStyle = 2
    banner:Refresh()
    assert(art.style == 1 and art.inset == 14 and not top.atlas, "missing atlas did not fall back to classic lines")
    banner.config.artStyle = nil
    C_Texture = oldTexture
end
banner.config.anchor, banner.config.y = 2, -170
banner:Refresh()
assert(movers.announcements.spec.point() == "CENTER" and banner.host.point[1] == "CENTER",
    "saved center-anchored announcements should keep their position")
banner.config.colorStyle = 2
banner.config.backgroundColor = "112233"
banner.config.subtitleColor = "ffffff"
banner.config.zoneColor = "00ff00"
for _, key in ipairs({ "questColor", "achievementColor", "levelColor", "scenarioColor", "noticeColor" }) do
    banner.config[key] = "ff0000"
end
local expires = banner.expiresAt
banner:Refresh()
-- The banner's one wait is its dismiss (ctx:After, one handle per function).
local function DismissPending()
    for _, handle in pairs(banner.context.timers) do
        if handle.due ~= nil then return true end
    end
    return false
end
assert(banner.expiresAt == expires and DismissPending() and banner.title.textColor[2] == 1
    and math.abs(banner.art.background.color[1] - 17 / 255) < .001,
    "announcement color changes must repaint without restarting the display timer")
EventToastManagerFrame:DisplayToast({ eventType = 25, eventToastID = 7,
    title = "Flight point discovered", subtitle = "Dornogal" })
assert(EventToastManagerFrame:GetParent() == MutedHost and #banner.queue == 1,
    "native toast must be hidden and its content queued in MSUF")
do
    local manager = EventToastManagerFrame
    manager.hideAutomatically = false
    manager:DisplayToast({ title = "Final score", eventType = 25 })
    assert(manager:GetParent() == UIParent and #banner.queue == 1, "the native score board lost its close button")
    banner:ApplyNative()
    assert(manager:GetParent() == UIParent, "settings muted an interactive score board")
    manager.hideAutomatically = true
    local types, oldClock, item, level = Enum.EventToastDisplayType, SecondsToClock, C_Item, ITEM_LEVEL
    Enum.EventToastDisplayType = { ChallengeMode = 5, WeeklyRewardUpgrade = 6 }
    SecondsToClock = function(time, hours) assert(time == 60 and hours) return "1:00" end
    ITEM_LEVEL = "Level %d"
    C_Item = { GetDetailedItemLevelInfo = function(link) if link == "item:1" then return 259 end end }
    manager:DisplayToast({ title = "Record", displayType = 5, subtitle = "Time: %s", time = 60000 })
    assert(manager:GetParent() == MutedHost and banner.queue[2].subtitle == "Time: 1:00")
    manager:DisplayToast({ title = "Upgrade", displayType = 6, subtitle = "item:1" })
    assert(banner.queue[3].subtitle == "Level 259")
    manager:DisplayToast({ title = "Pending", displayType = 6, subtitle = "item:2" })
    assert(not banner.queue[4].subtitle)
    Enum.EventToastDisplayType, SecondsToClock, C_Item, ITEM_LEVEL = types, oldClock, item, level
    for i = 4, 2, -1 do banner.queue[i] = nil end
    banner.config.level = true
    manager:DisplayToast({ title = "Level", eventType = Enum.EventToastEventType.LevelUp })
    manager:DisplayToast({ title = "New spell", eventType = Enum.EventToastEventType.LevelUpSpell })
    assert(#banner.queue == 2 and banner.queue[2].title == "New spell", "only the direct level banner is a duplicate")
    banner.config.level = false
    banner.queue[2] = nil
end
banner.config.quests, banner.config.scenario = true, true
banner:Refresh()
WorldQuestCompleteAlertSystem:ShowAlert({ taskName = "World task" })
ScenarioAlertSystem:ShowAlert({ name = "Scenario reward" })
-- The hooks run inside Blizzard's DisplayToast and ShowAlert: an error in
-- them is reported and Blizzard's call still completes.
local broken = setmetatable({}, { __index = function() error("unreadable Blizzard data") end })
local toastCompleted = pcall(EventToastManagerFrame.DisplayToast, EventToastManagerFrame, broken)
EventToastManagerFrame.currentDisplayingToast = nil
local alertCompleted = pcall(WorldQuestCompleteAlertSystem.ShowAlert, WorldQuestCompleteAlertSystem, broken)
assert(toastCompleted and alertCompleted and #reported == 2,
    "a raising announcement hook broke Blizzard's toast or alert call")
assert(worldQuest:GetParent() == MutedHost
    and scenarioAlert:GetParent() == MutedHost and #banner.queue == 3,
    "quest and scenario alerts must be hidden and represented in MSUF")
banner.config.eventToasts, banner.config.achievements = false, false
banner.config.quests, banner.config.scenario = false, false
banner:Refresh()
assert(EventToastManagerFrame:GetParent() == UIParent
    and achievement:GetParent() == UIParent and worldQuest:GetParent() == UIParent
    and scenarioAlert:GetParent() == UIParent,
    "disabling replacements must restore Blizzard alerts")
local mutedQueue = #banner.queue
EventToastManagerFrame:DisplayToast({ eventType = 25, eventToastID = 8,
    title = "Muted toast", subtitle = "Dornogal" })
assert(#banner.queue == mutedQueue and EventToastManagerFrame:GetParent() == UIParent,
    "a disabled toast replacement must leave Blizzard's toast alone")
banner.config.eventToasts, banner.config.achievements = true, true
banner:Refresh()
S.editMode = true
banner:Refresh()
assert(banner.host.shown and banner.title.text == "ANNOUNCEMENTS")
assert(flavor ~= "Forever" or banner.art.biome.shown and banner.art.biome.text:find("Haunted", 1, true),
    "the Edit Mode sample hides the biome line")
banner.config.showBoxArt = false
banner:Refresh()
assert(banner.art.background.shown and not banner.art.accents[1].shown and not banner.art.accents[2].shown
    and not banner.art.border[1].shown and banner.host.shown and banner.title.shown and banner.subtitle.shown,
    "Edit Mode artwork switch must keep the background and text visible")
banner.config.showBoxArt = nil
banner:Refresh()
assert(banner.art.background.shown and banner.art.accents[1].shown and banner.art.accents[2].shown,
    "legacy artwork default did not restore the Edit Mode preview")
tracker:Refresh()
assert(tracker.host.shown, "tracker must remain visible for placement in Edit Mode")
S.editMode = false
banner:Refresh()
assert(banner.title.text == "The Coreway", "leaving Edit Mode must restore the active announcement")
banner.queue = {}
local resumedDismiss = assert(table.remove(scheduled), "Edit Mode exit did not rearm the banner timer")
local resumedAt = clock
clock = banner.expiresAt + .01
resumedDismiss()
clock = resumedAt
assert(banner.leave.playing, "a banner resumed from Edit Mode never started fading out")
banner.leave.OnFinished()
assert(not banner.showing and not banner.host.shown and not banner.current,
    "a resumed banner must finish and release its current announcement")
local zoneBeforeEdit, subzoneBeforeEdit = GetZoneText, GetSubZoneText
GetSubZoneText = function() return "Expired area" end
banner.context.events.ZONE_CHANGED(banner, "ZONE_CHANGED")
Drain()
S.editMode = true
banner:Refresh()
local editStart = clock
clock = clock + banner.config.duration + 1
Drain()
assert(banner.title.text == "ANNOUNCEMENTS" and banner.host.shown,
    "an old dismissal callback must not hide the Edit Mode preview")
S.editMode = false
banner:Refresh()
assert(not banner.showing and not banner.host.shown and not banner.current,
    "a banner that expired in Edit Mode must not become permanent on exit")
clock = editStart
S.editMode = true
banner:Refresh()
GetZoneText = function() return "Silvermoon City" end
GetSubZoneText = function() return "The Bazaar" end
banner.context.events.ZONE_CHANGED_NEW_AREA(banner, "ZONE_CHANGED_NEW_AREA")
Drain()
GetZoneText = function() return "Zul'Aman" end
GetSubZoneText = function() return "Broken Throne" end
banner.context.events.ZONE_CHANGED_NEW_AREA(banner, "ZONE_CHANGED_NEW_AREA")
Drain()
assert(#banner.queue == 1 and banner.queue[1].title == "Broken Throne",
    "moving during Edit Mode must replace announcements from areas already left")
S.editMode = false
banner:Refresh()
assert(banner.current.title == "Broken Throne" and banner.subtitle.text == "Zul'Aman",
    "Edit Mode exit must show the current area instead of the old Bazaar banner")
GetZoneText, GetSubZoneText = zoneBeforeEdit, subzoneBeforeEdit
banner.queue, banner.current, banner.showing = {}, nil, false
banner.host:Hide()
-- The biome line: asked once per new area while it is on, never while it is off; Retail has no line.
if flavor == "Forever" then
    local reads = biomeReads
    for index, shown in ipairs({ true, false }) do
        banner.config.showBiome = shown
        GetSubZoneText = function() return "Biome area " .. index end
        banner.context.events.ZONE_CHANGED(banner, "ZONE_CHANGED")
        Drain()
        assert(banner.current.title == "Biome area " .. index and biomeReads == reads + 1
            and banner.art.biome.shown == shown, "the biome line did not follow its switch")
    end
    assert(banner.art.biome.text == "", "a switched-off biome line kept its text")
    banner.config.showBiome = nil
    GetSubZoneText = subzoneBeforeEdit
    banner.queue, banner.current, banner.showing = {}, nil, false
    banner.host:Hide()
else
    assert(banner.art.biome == nil and biomeReads == 0, "Retail drew or looked up a biome line")
end
banner.config.scenario = true
EventToastManagerFrame:DisplayToast({ eventType = Enum.EventToastEventType.Scenario,
    eventToastID = 91, title = "Wave 2", subtitle = "New Stage" })
EventToastManagerFrame:DisplayToast({ eventType = Enum.EventToastEventType.Scenario,
    eventToastID = 92, title = "Wave 3", subtitle = "New Stage" })
assert(banner.showing and banner.title.text == "Wave 2" and #banner.queue == 1,
    "active scenario stages must still use the announcement queue")
local activeScenarioInfo = C_Scenario.GetInfo
C_Scenario.GetInfo = function() return nil end
banner.context.events.ZONE_CHANGED_NEW_AREA(banner, "ZONE_CHANGED_NEW_AREA")
assert(not banner.showing and not banner.host.shown and #banner.queue == 0,
    "leaving a scenario area kept its active or queued wave announcement")
EventToastManagerFrame:DisplayToast({ eventType = Enum.EventToastEventType.Scenario,
    eventToastID = 93, title = "Wave 3", subtitle = "New Stage" })
assert(not banner.showing and #banner.queue == 0,
    "a late scenario toast appeared after the scenario ended")
C_Scenario.GetInfo = activeScenarioInfo
EventToastManagerFrame:DisplayToast({ eventType = 25, eventToastID = 94,
    title = "Flight point discovered", subtitle = "Silvermoon" })
assert(banner.showing and banner.title.text == "Flight point discovered",
    "scenario cleanup suppressed an unrelated announcement")
-- QUEST_TURNED_IN carries questID, xpReward, moneyReward; QUEST_ACCEPTED
-- only the questID (QuestLogDocumentation.lua).
banner.config.quests, banner.queue = true, {}
banner.context.events.QUEST_TURNED_IN(banner, "QUEST_TURNED_IN", 42, 1500, 300)
assert(#banner.queue == 1 and banner.queue[1].title == "A New Hope"
    and banner.queue[1].subtitle == "QUEST COMPLETE",
    "a turned-in quest must announce its own title, not the quest named by its XP reward")
do
    banner.config.artStyle, banner.config.bannerGleam = 5, true
    banner:Refresh()
    banner.leave.OnFinished()
    local pass = banner.art.gleam
    assert(pass and pass.playing and banner.art.light.shown, "quest completion missed the Wayfarer sweep")
    banner.leave.OnFinished()
    assert(not pass.playing and not banner.art.light.shown)
    banner.context.events.QUEST_ACCEPTED(banner, "QUEST_ACCEPTED", 42)
    assert(banner.showing and not pass.playing, "quest acceptance played a completion sweep")
    banner.leave.OnFinished()
    banner.config.bannerGleam = false
    banner.context.events.QUEST_TURNED_IN(banner, "QUEST_TURNED_IN", 42, 1500, 300)
    assert(banner.showing and banner.enter.playing and not pass.playing, "beam switch changed the fade")
    banner.leave.OnFinished()
    banner.config.artStyle, banner.config.bannerGleam = nil, nil
    banner:Refresh()
end
banner.config.quests, banner.queue = false, {}
for _, frame in ipairs(frames) do assert(frame.OnUpdate == nil, "HUD registered an OnUpdate") end
tracker.config.colorStyle = 1
tracker.config.backgroundOpacity = nil
tracker:Refresh()
assert(tracker.background.color[4] == 0, "standard objective tracker must have no backdrop")
tracker.config.questItemLayer = 19
local questItemLink = "item:777"
GetQuestLogSpecialItemInfo = function(index)
    if index == 42 or index == 43 then return questItemLink, 1234, 1, true end
end
UseQuestLogSpecialItem = function() error("addon called protected UseQuestLogSpecialItem") end
QuestUtil.QuestShowsItemByIndex = function() return true end
C_QuestLog.GetLogIndexForQuestID = function(id) return id end
do
    local tasks, area, names, world = GetTasksTable, GetTaskInfo, C_QuestLog.GetTitleForQuestID, QuestUtils_IsQuestWorldQuest
    GetTasksTable = function() return { 43, 73 } end
    GetTaskInfo = function(id) return id == 43, false, 1, "Bonus" end
    C_QuestLog.GetTitleForQuestID = function(id) if id == 73 then return "Remote" end return names(id) end
    QuestUtils_IsQuestWorldQuest = function(id) return id == 73 end
    tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
    Drain()
    assert(not tracker.rows["entry:world:73"], "a remote unwatched world quest remained visible")
    assert(tracker.rows["entry:bonus:43"].itemButton.itemLink == questItemLink, "bonus quest item missing")
    if coreLayers and coreLayers.ApplyHUDLayer and tracker.questItemShortcut then
        assert(tracker.questItemShortcut:GetFrameLevel() == coreLayers.ElementLevel(19, 0), "late quest item missed its layer")
    end
    GetTasksTable, GetTaskInfo, C_QuestLog.GetTitleForQuestID, QuestUtils_IsQuestWorldQuest = tasks, area, names, world
end
C_QuestLog.GetTimeAllowed = function() return 120, clock - 70 end
C_QuestLog.GetQuestObjectives = function()
    local lines = {}
    for i = 1, 6 do lines[i] = { text = i == 6 and string.rep("Long objective text ", 5)
        or "Objective " .. i, type = "monster", finished = false } end
    if tracker.config.questProgressColumn then
        lines[1].text, lines[1].numFulfilled, lines[1].numRequired = "Defeat foes: 3/8", 3, 8
    end
    return lines
end
tracker.config.questProgressColumn, tracker.config.showQuestObjectiveIcons = true, true
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
Drain()
local objectiveProgress = tracker.rows["line:quests:42:1"].questProgress
assert(objectiveProgress and objectiveProgress.text:find("INV_Sword_04", 1, true)
    and objectiveProgress.text:find("3/8", 1, true), "the monster icon did not accompany the aligned counter")
tracker.config.questProgressColumn, tracker.config.showQuestObjectiveIcons = false, false
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
Drain()
assert(tracker.rows["line:quests:42:6"], "all quest objectives must remain visible")
assert(tracker.rows["line:quests:42:6"].height > 50,
    "long objective text must receive enough height after wrapping")
local activeQuest = tracker.rows["entry:quests:42"]
assert(activeQuest.itemButton and activeQuest.itemButton.shown and activeQuest.timer.text == "1:30",
    "quest item and time remaining must be visible on the active quest")
do
    local button = activeQuest.itemButton
    local previousLock, originalIndex = InCombatLockdown, C_QuestLog.GetLogIndexForQuestID
    InCombatLockdown = function() return combatLocked end
    local function Press(mouse)
        if button.OnMouseDown then button:OnMouseDown(mouse) end
        if button.OnMouseUp then button:OnMouseUp(mouse) end
        for _, when in ipairs(button.registeredClicks) do
            if when == "AnyUp" or when == mouse .. "Up" then button:OnClick(mouse) end
        end
    end
    combatLocked = true
    Press("LeftButton")
    assert(button.usedIndex == 42 and button.uses == 1, "combat click did not use this row's quest item")
    combatLocked = false
    assert(button.template == "QuestObjectiveItemButtonTemplate" and button.OnClick == button.inheritedClick)
    assert(not button.OnUpdate and not button.Cooldown.mouse and button.mouse)
    button:OnEnter()
    assert(GameTooltip.shown and GameTooltip.owner == button and GameTooltip.item == 42)
    button:OnHide()
    assert(not GameTooltip.shown, "hidden quest item button kept its tooltip")
    button:OnEnter()
    button:OnLeave()
    assert(not GameTooltip.shown, "leaving the quest item button kept its tooltip")
    Press("RightButton")
    assert(lastMenu.title == "A New Hope" and button.uses == 1, "item right-click must only open the quest menu")
    stoppedQuest, shiftDown = nil, true
    Press("LeftButton")
    assert(stoppedQuest == 42 and button.uses == 1, "Shift-left-click must only untrack")
    shiftDown, modifiedWatchClick, stoppedQuest = false, true, nil
    Press("LeftButton")
    assert(stoppedQuest == 42 and button.uses == 1, "custom quest watch key used the item")
    modifiedWatchClick = false
    button:OnMouseDown("LeftButton")
    C_QuestLog.GetLogIndexForQuestID = function() end
    button:OnMouseUp("LeftButton")
    assert(not button.registeredClicks[1], "the quest was removed between press and release")
    C_QuestLog.GetLogIndexForQuestID = function(id) assert(id == 42) return 43 end
    Press("LeftButton")
    assert(button.usedIndex == 43 and button.uses == 2, "stale log index after quest log reorder")
    questItemLink = "item:778"
    Press("LeftButton")
    assert(button.uses == 2, "the native action used an item different from the one on screen")
    C_QuestLog.GetLogIndexForQuestID = function() end
    Press("LeftButton")
    assert(button.uses == 2, "abandoned quest still had a click action")
    InCombatLockdown, C_QuestLog.GetLogIndexForQuestID = previousLock, originalIndex
    tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
    Drain()
    activeQuest = tracker.rows["entry:quests:42"]
    button = activeQuest.itemButton
    Press("LeftButton")
    assert(button.itemLink == "item:778" and button.usedIndex == 42 and button.uses == 3,
        "an updated quest item with the same icon kept the stale action")
end
clock = 101
Drain()
assert(activeQuest.timer.text == "1:29", "visible quest timer must update without rebuilding rows")
do
    local function ToggleQuest()
        activeQuest.collapse.OnClick(activeQuest.collapse, "LeftButton")
    end

    tracker.config.altClickQuestCollapse = true
    local nativeAlt, previousOpenedLog = IsAltKeyDown, openedLog
    IsAltKeyDown = function() return true end
    activeQuest:Click("LeftButton")
    tracker.config.altClickQuestCollapse, IsAltKeyDown = false, nativeAlt
    assert(openedLog == previousOpenedLog, "Alt-click delegated to the quest log")
    local motion = assert(tracker.questMotion, "quest folding should animate by default")
    local objective = assert(tracker.rows["line:quests:42:1"])
    local heightBeforeFold = tracker.content:GetHeight()
    assert(motion.clipsChildren and objective:GetParent() == motion and not objective:IsMouseEnabled()
        and activeQuest.itemButton:GetParent() == activeQuest and motion.OnUpdate,
        "only objective rows should enter the clipped animation body")
    local pointsBeforeStep = setPoints
    tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
    Drain()
    assert(motion.OnUpdate and setPoints == pointsBeforeStep,
        "unchanged quest events must leave a closing animation alone")
    local readTime, deadline = C_QuestLog.GetTimeAllowed, activeQuest.timerEnd
    C_QuestLog.GetTimeAllowed = function()
        local total, elapsed = readTime()
        return total, elapsed - .25
    end
    tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
    Drain()
    assert(motion.OnUpdate and activeQuest.timerEnd == deadline,
        "a countdown deadline update must not interrupt the fold")
    motion.OnUpdate(motion, .075)
    local partialHeight = motion:GetHeight()
    assert(partialHeight > 0 and partialHeight < motion.fullHeight and setPoints == pointsBeforeStep
        and tracker.content:GetHeight() < heightBeforeFold,
        "the animation tick should shrink the body without rewriting row anchors")
    ToggleQuest()
    assert(motion.startHeight == partialHeight and motion.targetHeight == motion.fullHeight,
        "reversing a click should continue from the current animated height")
    motion.OnUpdate(motion, .25)
    assert(not motion.OnUpdate and objective:GetParent() == tracker.content and objective:IsMouseEnabled()
        and tracker.content:GetHeight() == heightBeforeFold,
        "motion completion should restore regular anchors and stop ticking")
    assert(activeQuest.timerEnd == deadline + .25, "motion completion must apply the current countdown deadline")
    C_QuestLog.GetTimeAllowed = readTime
    tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
    Drain()

    ToggleQuest()
    motion.OnUpdate(motion, .2)
    assert(not motion.OnUpdate and not motion:IsShown(), "finished collapse should release the animation body")
    assert(not tracker.rows["line:quests:42:1"] and moduleStates.objectives.collapsedEntries["quests:42"]
        and tracker.config.collapsedEntries == nil,
        "quest collapse must hide only its objective lines")
    ToggleQuest()
    assert(motion.OnUpdate and motion.startHeight == 0 and motion.targetHeight == motion.fullHeight,
        "opening should grow the clipped body from its collapsed height")
    motion.OnUpdate(motion, .25)
    assert(tracker.rows["line:quests:42:6"], "quest expansion must restore every objective")

    local oldBridge = suite.HostBridge
    suite.HostBridge = { MenuReducedMotion = function() return true end }
    ToggleQuest()
    assert(not motion.OnUpdate and not tracker.rows["line:quests:42:1"], "host reduced motion did not disable sliding")
    ToggleQuest()
    suite.HostBridge = oldBridge
    tracker.config.animateQuestCollapse = false
    ToggleQuest()
    assert(not motion.OnUpdate and not tracker.rows["line:quests:42:1"], "disabled motion should collapse instantly")
    ToggleQuest()
    assert(not motion.OnUpdate and tracker.rows["line:quests:42:6"], "disabled motion should expand instantly")
    tracker.config.animateQuestCollapse = true

    ToggleQuest()
    assert(motion.OnUpdate and not combatLocked)
    tracker.context.events.PLAYER_REGEN_DISABLED(tracker, "PLAYER_REGEN_DISABLED")
    assert(not motion.OnUpdate and not tracker.rows["line:quests:42:1"],
        "combat entry should finish motion before lockdown")
    combatLocked = true
    ToggleQuest()
    assert(not motion.OnUpdate and tracker.rows["line:quests:42:6"], "combat should use instant layout")
    combatLocked = false
end
-- A fold stays with its quest while focus, zone or turn-in state moves the quest to another group.
do
    local superTrack, questLog, questMap = C_SuperTrack, C_QuestLog, GetQuestUiMapID
    local focus, zone, ready, watched = 0, 10, false, 1
    C_SuperTrack = setmetatable({ GetSuperTrackedQuestID = function() return focus end }, { __index = superTrack })
    C_QuestLog = setmetatable({ IsComplete = function() return ready end,
        GetNumQuestWatches = function() return watched end }, { __index = questLog })
    C_Map = { GetBestMapForUnit = function() return zone end, GetMapInfo = function() return { mapType = 3 } end }
    Enum.UIMapType, GetQuestUiMapID = { Zone = 3 }, function() return 10 end
    tracker.config.animateQuestCollapse = false
    local folds = moduleStates.objectives.collapsedEntries
    local function Update()
        tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
        Drain()
    end
    local function Folded(group)
        Update()
        assert(tracker.rows["entry:" .. group .. ":42"], "the quest did not move to " .. group)
        assert(folds["quests:42"] and not tracker.rows["line:" .. group .. ":42:1"], "the quest opened again in " .. group)
    end
    local collapse = tracker.rows["entry:quests:42"].collapse
    collapse.OnClick(collapse, "LeftButton")
    Folded("quests")
    focus = 42
    Folded("focused")
    focus, tracker.config.groupQuestsByZone = 0, true
    Folded("localQuests")
    zone = 11
    Folded("otherQuests")
    zone, tracker.config.groupQuestsByZone, tracker.config.groupReadyQuests, ready = 10, nil, true, true
    Folded("complete")
    collapse = tracker.rows["entry:complete:42"].collapse
    collapse.OnClick(collapse, "LeftButton")
    ready, tracker.config.groupReadyQuests = false, nil
    Update()
    assert(tracker.rows["line:quests:42:1"] and next(folds) == nil, "opening the quest in one group kept a fold in another")
    folds["campaign:42"] = true
    tracker:Refresh()
    Folded("quests")
    folds["quests:777"] = true
    watched = 0
    Update()
    assert(folds["quests:777"], "this character deleted a fold from a different quest list")
    folds["quests:777"] = nil
    assert(next(folds) == nil, "a quest that is no longer tracked kept its fold")
    local mixed = { ["important:7"] = true, ["world:7"] = true, ["achievements:7"] = true }
    private.Objectives.MergeQuestFolds(mixed)
    assert(mixed["quests:7"] and mixed["world:7"] and mixed["achievements:7"] and not mixed["important:7"],
        "only the folds of watched quests move to the quest")
    C_SuperTrack, C_QuestLog, C_Map, GetQuestUiMapID, Enum.UIMapType = superTrack, questLog, nil, questMap, nil
    tracker.config.animateQuestCollapse = true
    Update()
end
tracker.scroll:SetVerticalScroll(900)
tracker.rows["section:quests"].OnClick(tracker.rows["section:quests"])
assert(tracker.scroll:GetVerticalScroll() < 900, "folding left the tracker scrolled past the end")
assert(not tracker.rows["entry:quests:42"] and moduleStates.objectives.collapsedGroups.quests
    and tracker.config.collapsedGroups == nil,
    "group collapse must hide its entries and persist the group state")
tracker.rows["section:quests"].OnClick(tracker.rows["section:quests"])
local rowFrameCount = #frames
activeQuest = tracker.rows["entry:quests:42"]
activeQuest.collapse.OnClick(activeQuest.collapse, "LeftButton")
assert(tracker.questMotion.OnUpdate, "quest should be folding when the watch changes")
C_QuestLog.GetQuestIDForQuestWatchIndex = function() return 43 end
C_QuestLog.GetTitleForQuestID = function(id) return id == 43 and "Another Quest" or nil end
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
Drain()
assert(tracker.rows["entry:quests:43"] and not tracker.rows["entry:quests:42"]
    and #frames == rowFrameCount and not tracker.questMotion.OnUpdate,
    "quest churn must stop motion before recycling old row frames")
assert(tracker.rows["line:quests:43:1"]:GetParent() == tracker.content,
    "a recycled objective must leave the previous quest's clipping body")
C_QuestLog.GetNumWorldQuestWatches = function() return 1 end
C_QuestLog.GetQuestIDForWorldQuestWatchIndex = function() return 77 end
C_QuestLog.GetTitleForQuestID = function(id)
    return id == 43 and "Another Quest" or id == 77 and "World Task" or nil
end
C_TaskQuest.GetQuestTimeLeftSeconds = function(id) return id == 77 and 300 or nil end
C_Scenario.GetStepInfo = function()
    return "Stage one", "Do the thing", 1, nil, nil, nil, nil, nil, nil, nil, nil, 777
end
C_ScenarioInfo = { GetCriteriaInfo = function()
    return { description = "Finish before time runs out", completed = false,
        duration = 60, elapsed = 10 }
end }
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
Drain()
assert(tracker.rows["entry:world:77"].timer.text == "5:00"
    and tracker.rows["entry:scenario:0"].timer.text == "0:50",
    "world and scenario countdowns must use their matching Blizzard data")
do
    local collapse = tracker.rows["entry:quests:43"].collapse
    local following = tracker.rows["section:world"]
    collapse.OnClick(collapse, "LeftButton")
    local motion = tracker.questMotion
    assert(following.point[2] == motion and following.point[3] == "BOTTOMLEFT",
        "the next group should follow the animated body height")
    motion.OnUpdate(motion, .2)
    assert(following.point[2] == tracker.content and following.point[3] == "TOPLEFT",
        "the next group should return to the normal layout after closing")
    collapse.OnClick(collapse, "LeftButton")
    motion.OnUpdate(motion, .25)
end
if flavor == "Mainline" then
    -- A hardware click runs PreClick, then the template's own OnClick.
    local function Click(button)
        if button.PreClick then button.PreClick(button, "LeftButton") end
        button.OnClick(button, "LeftButton")
    end
    local groupButton = tracker.rows["entry:world:77"].findGroupButton
    assert(groupButton and groupButton.icon.atlas == "socialqueuing-icon-eye"
        and groupButton.template == "InsecureActionButtonTemplate",
        "world quests need a group finder button even without a quest activity")
    Click(groupButton)
    assert(groupButton.secureMacro == "/click LFDMicroButton\n/click PVEFrameTab1\n/click GroupFinderFrameGroupButton3"
        and not openedFinder and not foundQuest,
        "a world quest without a quest activity must open Premade Groups through Blizzard's buttons")
    PVEFrame:Show()
    Click(groupButton)
    assert(groupButton.secureMacro == "/click PVEFrameTab1\n/click GroupFinderFrameGroupButton3",
        "an open group finder must only switch to Premade Groups")
    PVEFrame:Hide()
    questActivity = 123
    -- The hidden native tracker keeps Blizzard's green-eye button per quest.
    local nativeEye = Widget(UIParent)
    nativeEye.SetUp, nativeEye.used = QuestObjectiveFindGroupButtonMixin.SetUp, true
    nativeEye:SetUp(77)
    function nativeEye:Click() self.clickedQuest = self:GetAttribute("questID") end
    WorldQuestObjectiveTracker = { usedRightEdgeFrames = { eye = nativeEye } }
    tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
    Drain()
    groupButton = tracker.rows["entry:world:77"].findGroupButton
    Click(groupButton)
    assert(nativeEye.clickedQuest == 77 and not foundQuest and not openedFinder,
        "a groupable quest must run Blizzard's own quest search")
    local worldRow = tracker.rows["entry:world:77"]
    worldRow.OnClick(worldRow, "RightButton")
    lastMenu.buttons["Open group finder"]()
    assert(shownPanel == PVEFrame and not foundQuest and not openedFinder,
        "the menu must open the group finder through the secure panel delegate")
    WorldQuestObjectiveTracker = nil
end
do
    -- A groupable scenario row gets the same secure group button: it clicks
    -- the find-group button of the hidden native tracker's stage block.
    local function Click(button)
        if button.PreClick then button.PreClick(button, "LeftButton") end
        button.OnClick(button, "LeftButton")
    end
    local scenarioButton = tracker.rows["entry:scenario:0"].findGroupButton
    assert(scenarioButton and scenarioButton.shown and scenarioButton.template == "InsecureActionButtonTemplate",
        "a groupable scenario needs the row's secure group finder button")
    Click(scenarioButton)
    assert(scenarioButton.secureMacro == "/click LFDMicroButton\n/click PVEFrameTab1\n/click GroupFinderFrameGroupButton3"
        and not openedFinder, "without Blizzard's stage button the scenario row must open Premade Groups")
    local stageEye = Widget(UIParent)
    stageEye.scenarioID = 123
    function stageEye:Click() self.clicks = (self.clicks or 0) + 1 end
    ScenarioObjectiveTracker.StageBlock.findGroupButton = stageEye
    Click(scenarioButton)
    assert(stageEye.clicks == 1 and not openedFinder,
        "a groupable scenario must run Blizzard's own scenario search")
    stageEye.scenarioID = 456
    Click(scenarioButton)
    assert(stageEye.clicks == 1, "a stage button set up for another scenario must not be clicked")
    stageEye.scenarioID = 123
    stageEye:Hide()
    Click(scenarioButton)
    assert(stageEye.clicks == 1, "a hidden stage button must not be clicked")
    ScenarioObjectiveTracker.StageBlock.findGroupButton = nil
end
widgetTime = 90
C_ScenarioInfo.GetCriteriaInfo = function() return { description = "Defend", completed = false } end
local previousLookups = widgetSetLookups
tracker.context.events.UPDATE_UI_WIDGET(tracker, "UPDATE_UI_WIDGET", { widgetSetID = 999 })
Drain()
assert(widgetSetLookups == previousLookups,
    "unrelated widget updates must not re-read the scenario")
tracker.context.events.UPDATE_UI_WIDGET(tracker, "UPDATE_UI_WIDGET", { widgetSetID = 777 })
Drain()
assert(tracker.rows["entry:scenario:0"].timer.text == "1:30"
    and widgetSetLookups == previousLookups + 1 and lastWidgetSetID == 777,
    "scenario header widgets must supply the phase timer when criteria do not")
C_Scenario.GetStepInfo = function() return "Stage one", "Do the thing", 1 end
C_ScenarioInfo.GetCriteriaInfo = function()
    return { description = "Defend", completed = false, duration = 60, elapsed = 10 }
end
previousLookups = widgetSetLookups
tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
Drain()
assert(tracker.rows["entry:scenario:0"].timer.text == "0:50"
    and tracker.scenarioWidgetSetID == nil and widgetSetLookups == previousLookups,
    "a phase without a widget set must retain the criterion timer fallback")
-- Public Altar Contribution belongs to the native top-center widget set,
-- independently of the scenario header and the weekly Abundance quest.
do
    local oldWidgets, oldTop = C_UIWidgetManager.GetAllWidgetsBySetID, C_UIWidgetManager.GetTopCenterWidgetSetID
    local oldStep, oldInfo, oldCriteria = C_Scenario.GetStepInfo, C_Scenario.GetInfo, C_ScenarioInfo.GetCriteriaInfo
    local oldObjectives = C_QuestLog.GetQuestObjectives
    local topSet, stageSet, active = 888, 777, true
    local contribution = { shownState = 1, text = "Public Altar Contribution", barMin = 0,
        barMax = 4500, barValue = 0, partitionValues = { 1500, 3000 } }
    local nativeInfo = setmetatable({}, { __index = contribution, __newindex = function() error("native widget write") end })
    local topWidgets = { { widgetID = 9301, widgetType = 2 } }
    local stageWidgets = { { widgetID = 901, widgetType = 20 } }
    Enum.UIWidgetVisualizationType.StatusBar = 2
    C_UIWidgetManager.GetTopCenterWidgetSetID = function() return topSet end
    C_UIWidgetManager.GetAllWidgetsBySetID = function(id)
        widgetSetLookups, lastWidgetSetID = widgetSetLookups + 1, id
        return id == 777 and stageWidgets or id == 888 and topWidgets or {}
    end
    C_UIWidgetManager.GetStatusBarWidgetVisualizationInfo = function(id)
        assert(id == 9301, "contribution identity must come from the discovered set")
        return nativeInfo
    end
    C_Scenario.GetStepInfo = function()
        return "Abundance cave", "Harvest herbs", 1, nil, nil, nil, nil, nil, nil, nil, nil, stageSet
    end
    C_Scenario.GetInfo = function()
        if active then return "Abundance", 1, 1, nil, nil, nil, nil, nil, nil, nil, nil, nil, 123 end
    end
    C_ScenarioInfo.GetCriteriaInfo = function()
        return { description = "Complete Event", quantity = 0, totalQuantity = 1,
            isFormatted = false, isWeightedProgress = false, completed = false }
    end
    C_QuestLog.GetQuestObjectives = function() return { { text = "0/20000 Abundance earned", finished = false } } end
    local function Contribution()
        for _, row in pairs(tracker.rows) do
            if row.text and type(row.text.text) == "string" and row.text.text:find("Public Altar Contribution", 1, true) then return row end
        end
    end
    local function Update()
        tracker.context.events.UPDATE_UI_WIDGET(tracker, "UPDATE_UI_WIDGET", { widgetSetID = tracker.scenarioTopWidgetSetID or 888 })
        Drain()
    end
    tracker.context.events.PLAYER_ENTERING_WORLD(tracker, "PLAYER_ENTERING_WORLD"); Drain()
    local row = assert(Contribution(), "top-center contribution omitted from the scenario")
    assert(row.text.text == "Public Altar Contribution  0/1500" and row.progress.value == 0 and row.progress.shown,
        "zero contribution must show Blizzard's first milestone")
    local weekly
    for _, item in pairs(tracker.rows) do
        if item.text and item.text.text == "0/20000 Abundance earned" then weekly = item end
    end
    assert(weekly, "the weekly quest must remain independent")
    for _, value in ipairs({ 1499, 1500, 2999, 3000, 4500 }) do
        contribution.barValue = value
        local beforeQuests = questUpdates
        Update()
        local goal = value < 1500 and 1500 or value < 3000 and 3000 or 4500
        assert(Contribution() == row and row.text.text == string.format("Public Altar Contribution  %d/%d", value, goal)
            and row.progress.value == 100 * value / 4500, "contribution milestones must follow native progress")
        assert(weekly.text.text == "0/20000 Abundance earned" and questUpdates == beforeQuests,
            "contribution changes must not reread or replace the weekly quest")
    end
    tracker.config.showTimers = false; Update()
    assert(Contribution() and not tracker.rows["entry:scenario:0"].timerEnd,
        "disabling clocks must retain contribution progress")
    local before = widgetSetLookups
    tracker.context.events.UPDATE_UI_WIDGET(tracker, "UPDATE_UI_WIDGET", { widgetSetID = 999 })
    tracker.context.events.UPDATE_UI_WIDGET(tracker, "UPDATE_UI_WIDGET", { widgetSetID = secret })
    Drain()
    assert(widgetSetLookups == before, "unrelated and secret set IDs must not reread scenario widgets")
    for _, field in ipairs({ "shownState", "text", "barMin", "barMax", "barValue", "partitionValues" }) do
        local previous = contribution[field]
        contribution[field] = secret; Update()
        assert(not Contribution(), "secret contribution field must retire the owned row: " .. field)
        contribution[field] = previous; Update()
        assert(Contribution(), "public contribution must return after opaque data")
    end
    for _, bad in ipairs({ { secret }, { "1500" }, false }) do
        contribution.partitionValues = bad; Update()
        assert(not Contribution(), "malformed partitions must not manufacture milestones")
    end
    contribution.partitionValues = { 3000, 1500 }
    contribution.barValue = 0; Update()
    assert(Contribution().text.text == "Public Altar Contribution  0/1500", "partition order must not affect the next milestone")
    contribution.partitionValues = nil; Update()
    assert(Contribution().text.text == "Public Altar Contribution  0/4500", "an unpartitioned native bar uses its native maximum")
    contribution.barMax = 0; Update()
    assert(not Contribution(), "an invalid native range must retire contribution")
    contribution.barMin, contribution.barMax, contribution.barValue = 4500, 4500, 4500; Update()
    assert(Contribution().text.text == "Public Altar Contribution  4500/4500" and Contribution().progress.value == 100,
        "native equal nonzero range represents a completed full bar")
    contribution.barMin, contribution.barValue = 0, 0
    contribution.barMax, contribution.shownState = 4500, 0; Update()
    assert(not Contribution(), "a hidden contribution must not remain stale")
    contribution.shownState = 1
    stageWidgets[2] = topWidgets[1]; Update()
    local count = 0
    for _, line in ipairs(tracker.sources.scenario[1].lines) do
        if line.text and line.text:find("Public Altar Contribution", 1, true) then count = count + 1 end
    end
    assert(count == 1, "overlapping stage and top-center sets must not duplicate contribution")
    topSet = 777; before = widgetSetLookups; Update()
    assert(widgetSetLookups == before + 1 and Contribution(), "identical native sets must be queried once")
    -- A native Delve header already renders its whole stage set.
    topSet = 888; stageWidgets[3] = { widgetID = 902, widgetType = 29 }; Update()
    assert(not Contribution() and tracker.rows["entry:scenario:0"].scenarioHeader.shown,
        "native Delve header widgets must not be duplicated in owned progress rows")
    stageWidgets[2], stageWidgets[3] = nil, nil
    stageSet = nil; Update()
    assert(Contribution() and tracker.scenarioWidgetSetID == nil and tracker.scenarioTopWidgetSetID == 888,
        "a scenario without a stage set still discovers top-center contribution")
    active = false; Update()
    assert(not Contribution() and tracker.scenarioTopWidgetSetID == nil and tracker.scenarioWidgetSetID == nil,
        "leaving the scenario retires progress and event membership")
    before = widgetSetLookups; Update()
    assert(widgetSetLookups == before, "former scenario widgets must be inert after leaving")
    active = true; tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE"); Drain()
    assert(Contribution(), "reentering discovers current contribution")
    tracker:Disable()
    assert(tracker.scenarioTopWidgetSetID == nil and tracker.scenarioWidgetSetID == nil,
        "disable must clear widget event membership")
    C_UIWidgetManager.GetAllWidgetsBySetID, C_UIWidgetManager.GetTopCenterWidgetSetID = oldWidgets, oldTop
    C_Scenario.GetStepInfo, C_Scenario.GetInfo, C_ScenarioInfo.GetCriteriaInfo = oldStep, oldInfo, oldCriteria
    C_QuestLog.GetQuestObjectives = oldObjectives
    tracker:Enable()
end
tracker.config.showTimers = false
tracker:Refresh()
assert(not tracker.rows["entry:quests:43"].timerEnd,
    "disabling countdowns must stop active timer rows")
if flavor == "Mainline" then
local activeKey, elapsed, deaths, penalty = true, 600, 2, 10
local ticker
C_Timer.NewTicker = function(interval, callback)
    assert(interval == 1, "M+ clock must update once per second")
    ticker = { callback = callback }
    function ticker:Cancel() self.cancelled = true end
    function ticker:Fire() if not self.cancelled then self.callback() end end
    return ticker
end
Enum.WorldElapsedTimerTypes = { ChallengeMode = 1 }
C_ChallengeMode = {
    IsChallengeModeActive = function() return activeKey end,
    GetActiveChallengeMapID = function() return activeKey and 500 or nil end,
    GetMapUIInfo = function() return "The Test Dungeon", nil, 1800 end,
    GetActiveKeystoneInfo = function() return 15, { 1, 2 } end,
    GetAffixInfo = function(id) return id == 1 and "Fortified" or "Bursting" end,
    GetDeathCount = function() return deaths, penalty end,
    GetChallengeCompletionInfo = function()
        return { mapChallengeModeID = 500, level = 15, time = 1100000, keystoneUpgradeLevels = 2, onTime = true }
    end,
}
local priorSubzone = GetSubZoneText
GetSubZoneText = function() return "Keystone Hall" end
local zoneQueue = #banner.queue
banner.context.events.ZONE_CHANGED(banner, "ZONE_CHANGED")
Drain()
assert(banner.lastZone == "Dornogal/Keystone Hall" and #banner.queue <= zoneQueue,
    "keystone subzone added a zone banner")
for _, item in ipairs(banner.queue) do
    assert(item.kind ~= "zone", "keystone subzone retained a banner from an area already left")
end
GetSubZoneText = priorSubzone
GetWorldElapsedTimers = function() return 7 end
GetWorldElapsedTime = function(id)
    assert(id == 7, "the challenge timer ID must come from Blizzard")
    return "Challenge", elapsed, Enum.WorldElapsedTimerTypes.ChallengeMode
end
C_Scenario.GetStepInfo = function() return "Dungeon", "", 3 end
local secondBossDone, forces = false, 63
C_ScenarioInfo.GetCriteriaInfo = function(index)
    if index == 1 then return { description = "First boss", completed = true, elapsed = 200 } end
    if index == 2 then return { description = "Second boss", completed = secondBossDone,
        elapsed = secondBossDone and 100 or nil } end
    return { description = "Enemy forces", isWeightedProgress = true,
        quantity = forces, totalQuantity = 500 }
end
tracker.config.showMythicPlus = true
local splitRecords = S.CharacterData("objectives")
splitRecords.mythicSplits = { ["500:15"] = { time = 1200, individual = { ["First boss"] = 380, ["Second boss"] = 990 },
    run = { ["First boss"] = 390, ["Second boss"] = 990 }, serial = 1 },
    ["500:all"] = { time = 1000, individual = { ["First boss"] = 300 }, run = { ["First boss"] = 310 }, serial = 2 } }
local beforeKeyUpdates = questUpdates
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
tracker.context.events.CHALLENGE_MODE_START(tracker, "CHALLENGE_MODE_START")
Drain()
assert(tracker.mplusActive and ticker and tracker.mplus.frame.shown
    and tracker.title.text == "MYTHIC+" and tracker.count.text == "+15"
    and tracker.mplus.clock.text == "10:00 / 30:00"
    and tracker.mplus.chests[1].label.text == "+3  18:00"
    and tracker.mplus.deaths.text == "DEATHS  2     TIME PENALTY  +0:10"
    and tracker.mplus.forces.text == "ENEMY FORCES  63.0%"
    and tracker.mplus.bosses[1].time.text == "6:40"
    and not tracker.rows["entry:quests:43"].shown
    and questUpdates == beforeKeyUpdates,
    "active M+ must replace quest rows and cancel pending quest work")
do
    local c, v = tracker.config, tracker.mplus
    local oldWidth, oldPercent = c.width, c.forcesBarWidth
    local getWidth, setPoint = v.bar.GetWidth, v.forcesBar.SetPoint
    -- The timer follows the current content until PlaceHost applies the new tracker width.
    function v.bar:GetWidth() return tracker.content:GetWidth() - 8 end
    local offsets = {}
    function v.forcesBar:SetPoint(point, x, y)
        offsets[point] = x
        setPoint(self, point, x, y)
    end
    local function CheckForcesWidth(width, percent, expected)
        c.width, c.forcesBarWidth = width, percent
        tracker:Refresh()
        local span = tracker.content:GetWidth() + offsets.TOPRIGHT - offsets.TOPLEFT
        assert(offsets.TOPLEFT == -offsets.TOPRIGHT and math.abs(span - expected) < .001,
            ("enemy forces at %d / %d%%: expected %.1f, got %.1f"):format(width, percent, expected, span))
    end
    CheckForcesWidth(220, 100, 198)
    CheckForcesWidth(220, 30, 59.4)
    CheckForcesWidth(520, 30, 149.4)
    CheckForcesWidth(220, 30, 59.4)
    v.bar.GetWidth = getWidth
    CheckForcesWidth(310, 30, 86.4)
    v.forcesBar.SetPoint = setPoint
    c.width, c.forcesBarWidth = oldWidth, oldPercent
    tracker:Refresh()
end
tracker.mplus.bar.OnSizeChanged(tracker.mplus.bar, 400)
assert(tracker.mplus.thresholds[1].point[4] == 240 and tracker.mplus.thresholds[2].point[4] == 320,
    "timer threshold markers must follow the actual native bar width")
-- WoW's stock fonts have no check mark glyph: a defeated boss shows Blizzard's atlas.
assert(tracker.mplus.bosses[1].name.text:find("|A:common-icon-checkmark:12:12|a", 1, true) == 1
    and not tracker.mplus.bosses[2].name.text:find("|A:", 1, true), "defeated boss mark is not the check mark atlas")
-- Boss pace: 2 best time per boss at this level, 4 fastest run at this
-- level, 5 fastest run at any level; target times only when asked for.
tracker.config.bossPace = 2
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(tracker.mplus.bosses[1].time.text == "6:40  +0:20" and tracker.mplus.bosses[2].time.text == "",
    "a boss still alive showed a target time by default")
tracker.config.bossTargets = true
tracker:Refresh()
assert(tracker.mplus.bosses[1].time.text == "6:40  +0:20" and tracker.mplus.bosses[2].time.text == "16:30")
tracker.config.bossPace = 4
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(tracker.mplus.bosses[1].time.text == "6:40  +0:10")
tracker.config.bossPace = 5
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(tracker.mplus.bosses[1].time.text == "6:40  +1:30")
tracker.config.bossPace = 3
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(tracker.mplus.bosses[1].time.text == "6:40  +1:40")
tracker.config.bossTargets = false
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(tracker.mplus.bosses[2].time.text == "")
-- A boss row is anchored when it is made and when the pace comparison turns on or off,
-- not on every criteria update.
local bossRow = tracker.mplus.bosses[1]
local anchored = bossRow.name.pointCalls
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(bossRow.name.pointCalls == anchored and bossRow.time.width == 116 and bossRow.name.point[4] == -120,
    "a criteria update anchored the boss row again")
tracker.config.bossPace = 1
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(bossRow.name.pointCalls == anchored + 2 and bossRow.time.width == 55 and bossRow.name.point[4] == -57,
    "turning the pace comparison off did not narrow the time column")
tracker.config.bossPace = 3
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(bossRow.name.pointCalls == anchored + 4 and bossRow.time.width == 116 and bossRow.name.point[4] == -120,
    "turning the pace comparison on did not widen the time column")
-- Every bucket of this run is held: criteria updates read no records again.
local readCharacter, characterReads = S.CharacterData, 0
S.CharacterData = function(id) characterReads = characterReads + 1; return readCharacter(id) end
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
S.CharacterData = readCharacter
assert(characterReads == 0, "boss pace read the character records again for a bucket it holds")
tracker.config.bossPace = 1
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
assert(questUpdates == beforeKeyUpdates, "quest updates must not rebuild the hidden tracker")
elapsed = 1100
ticker:Fire()
assert(tracker.mplus.clock.text == "18:20 / 30:00"
    and tracker.mplus.chests[1].remaining.text == "missed"
    and tracker.mplus.chests[2].remaining.text == "5:40 left",
    "chest cutoffs must track Blizzard's elapsed challenge time")
deaths, penalty, secondBossDone, forces = 3, 15, true, 80
tracker.context.events.CHALLENGE_MODE_DEATH_COUNT_UPDATED(tracker, "CHALLENGE_MODE_DEATH_COUNT_UPDATED")
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(tracker.mplus.deaths.text == "DEATHS  3     TIME PENALTY  +0:15"
    and tracker.mplus.forces.text == "ENEMY FORCES  80.0%"
    and tracker.mplus.bosses[2].time.text == "16:40",
    "deaths, penalty, forces and boss progress must update from their own events")
C_ChallengeMode.GetDeathCount = function() return secret, secret end
forces = secret
tracker.context.events.CHALLENGE_MODE_DEATH_COUNT_UPDATED(tracker, "CHALLENGE_MODE_DEATH_COUNT_UPDATED")
tracker.context.events.SCENARIO_CRITERIA_UPDATE(tracker, "SCENARIO_CRITERIA_UPDATE")
assert(tracker.mplus.deaths.text == "DEATHS  --     TIME PENALTY  +--:--"
    and tracker.mplus.forces.text == "ENEMY FORCES  --",
    "unreadable challenge values must stay unknown")
C_ChallengeMode.GetDeathCount = function() return deaths, penalty end
forces = 80
activeKey = false
tracker.context.events.CHALLENGE_MODE_COMPLETED(tracker, "CHALLENGE_MODE_COMPLETED")
assert(ticker.cancelled and tracker.mplus.remaining.text == "COMPLETE  +2"
    and not tracker.rows["entry:quests:43"].shown,
    "completed run must freeze its result without waking the ticker")
assert(splitRecords.mythicSplits["500:15"].time == 1100
    and splitRecords.mythicSplits["500:15"].run["Second boss"] == 1000
    and splitRecords.mythicSplits["500:15"].individual["First boss"] == 380
    and splitRecords.mythicSplits["500:all"].time == 1000)
local splitSerial = splitRecords.mythicSplitSerial
C_ChallengeMode.GetChallengeCompletionInfo = function()
    return { mapChallengeModeID = 500, level = 15, time = 1100000, keystoneUpgradeLevels = 3, onTime = true }
end
tracker.context.events.CHALLENGE_MODE_COMPLETED_REWARDS(tracker, "CHALLENGE_MODE_COMPLETED_REWARDS")
assert(tracker.mplus.remaining.text == "COMPLETE  +3" and ticker.cancelled,
    "late completion rewards must refresh the result without restarting the clock")
assert(splitRecords.mythicSplitSerial == splitSerial, "reward event duplicated split persistence")
tracker.context.events.PLAYER_ENTERING_WORLD(tracker, "PLAYER_ENTERING_WORLD")
assert(not tracker.mplusActive and not tracker.mplus.frame.shown
    and tracker.rows["entry:quests:43"].shown and questUpdates > beforeKeyUpdates,
    "leaving a completed key must restore normal objectives")
tracker.config.entrySize = 23
tracker:Refresh()
activeKey = true
C_ChallengeMode.GetMapUIInfo = function() return nil end
C_Scenario.GetStepInfo = function() return nil end
tracker.context.events.CHALLENGE_MODE_START(tracker, "CHALLENGE_MODE_START")
assert(tracker.mplus.dungeon.fontSize == 23, "the second key kept a stale font")
tracker.config.entrySize = nil
assert(tracker.mplusActive and tracker.mplus.remaining.text == "WAITING FOR TIMER"
    and tracker.mplus.chests[1].label.text == "+3  --:--"
    and tracker.mplus.forces.text == "ENEMY FORCES  --"
    and not tracker.mplus.bosses[1].shown,
    "a new run with late data must not show the previous run's values")
C_ChallengeMode.GetMapUIInfo = function() return "The Test Dungeon", nil, 1800 end
C_Scenario.GetStepInfo = function() return "Dungeon", "", 3 end
elapsed = 610
ticker:Fire()
tracker.context.events.SCENARIO_UPDATE(tracker, "SCENARIO_UPDATE")
assert(tracker.mplus.clock.text == "10:10 / 30:00"
    and tracker.mplus.dungeon.text == "The Test Dungeon  +15",
    "the active timer must pick up dungeon data when it becomes available")
local disabledTicker = ticker
tracker.config.showMythicPlus = false
tracker:Refresh()
assert(not tracker.mplusActive and disabledTicker.cancelled
    and tracker.rows["entry:quests:43"].shown,
    "turning off the M+ replacement must cancel its ticker and show quests")
activeKey = false
end
local insideRaid, instanceKind = false, nil
IsInInstance = function() return insideRaid, instanceKind end
GetInstanceInfo = function()
    return "Test Raid", instanceKind, 16, "Mythic", 20, 0, false, insideRaid and 2000 or 0
end
C_InstanceEncounter = { IsEncounterInProgress = function() return false end }
tracker.config.hideInRaid = true
insideRaid, instanceKind = true, "raid"
tracker:Refresh()
assert(tracker.pausedForRaidCombat and not tracker.host.shown and not tracker.context.events.QUEST_LOG_UPDATE,
    "entire-raid hiding must apply outside combat and suspend ordinary work")
insideRaid, instanceKind = false, "none"
tracker.context.events.ZONE_CHANGED_NEW_AREA(tracker, "ZONE_CHANGED_NEW_AREA")
assert(not tracker.pausedForRaidCombat and tracker.host.shown, "leaving the raid must restore the tracker")
tracker.config.hideInRaid, tracker.config.hideDuringBoss = false, true
insideRaid, instanceKind = true, "raid"
tracker:Refresh()
assert(not tracker.pausedForRaidCombat, "boss-only hiding must leave raid trash visible")
tracker.context.events.ENCOUNTER_START(tracker, "ENCOUNTER_START", 800, "Test", 16)
assert(tracker.pausedForRaidCombat and not tracker.host.shown, "boss start must hide independently of generic combat")
tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Test", 16, 20, 1)
assert(not tracker.pausedForRaidCombat and tracker.host.shown, "boss end must restore the tracker")
tracker.config.hideDuringBoss, tracker.config.showHeader = false, false
tracker:Refresh()
assert(not tracker.title.shown and not tracker.count.shown and not tracker.headerClick.shown
    and tracker.headerHeight == 8, "hidden heading must release its layout space")
tracker.config.showHeader = true
tracker:Refresh()
assert(tracker.title.shown and tracker.headerClick.shown and tracker.headerHeight >= 40,
    "restoring the heading must restore its layout and click target")
insideRaid, instanceKind = false, nil
tracker.config.pauseInRaidCombat = true
tracker.config.showTimers = true
tracker:Refresh()
assert(tracker.countdownJob.pending, "visible objective timers should schedule before raid combat")
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
-- The client sends PLAYER_REGEN_DISABLED before InCombatLockdown() turns true.
insideRaid, instanceKind = true, "raid"
tracker.context.events.PLAYER_REGEN_DISABLED(tracker, "PLAYER_REGEN_DISABLED")
combatLocked = true
assert(tracker.pausedForRaidCombat and not tracker.host.shown
    and not tracker.countdownJob.pending
    and not tracker.context.events.QUEST_LOG_UPDATE
    and not tracker.context.events.SCENARIO_UPDATE
    and not tracker.context.events.GROUP_ROSTER_UPDATE
    and tracker.context.events.PLAYER_ENTERING_WORLD,
    "raid combat must hide the Suite tracker and unregister its work events")
local beforeRaidReads = questUpdates
tracker.context.events.ZONE_CHANGED_NEW_AREA(tracker, "ZONE_CHANGED_NEW_AREA")
Drain()
assert(questUpdates == beforeRaidReads and not tracker.countdownJob.pending,
    "raid combat must cancel queued tracker reads and countdown ticks")
combatLocked = false
tracker.context.events.PLAYER_REGEN_ENABLED(tracker, "PLAYER_REGEN_ENABLED")
assert(not tracker.pausedForRaidCombat and tracker.host.shown
    and tracker.context.events.QUEST_LOG_UPDATE
    and questUpdates == beforeRaidReads + 1,
    "leaving raid combat must register events and rebuild current objectives")
-- The quest item leaves its key and its button with the pause and is back on the same combat edge.
do
    local quest = tracker.sources.quests[1].id
    tracker.config.floatingQuestItem, tracker.config.questItemSize = true, 40
    tracker.config.questItemX, tracker.config.questItemY = 150, -120
    local function Bound(link, when)
        local button = assert(tracker.questItemShortcut)
        assert(button:GetAttribute("*item1") == link and button.shown == (link ~= nil)
            and tracker.boundQuest == (link and quest) and (tracker.context.events.BAG_UPDATE_COOLDOWN ~= nil) == (link ~= nil),
            "the tracked quest item is wrong " .. when)
    end
    tracker:Refresh()
    Bound("item:778", "before raid combat")
    local binding, text, style = GetBindingKey, S.KeyText, "Generic"
    GetBindingKey = function() return "PAD1" end
    S.KeyText = function(key) assert(key == "PAD1") return style end
    tracker.context.events.UPDATE_BINDINGS(tracker, "UPDATE_BINDINGS")
    assert(tracker.questItemShortcut.hotkey.text == "Generic")
    style = "Letter"
    tracker.context.events.GAME_PAD_ACTIVE_CHANGED(tracker, "GAME_PAD_ACTIVE_CHANGED", true)
    assert(tracker.questItemShortcut.hotkey.text == "Letter", "item key retained the old pad label")
    GetBindingKey, S.KeyText = binding, text
    tracker.context.events.UPDATE_BINDINGS(tracker, "UPDATE_BINDINGS")
    for _, pause in ipairs({ false, true }) do
        tracker.config.pauseInRaidCombat = pause
        tracker.context.events.PLAYER_REGEN_DISABLED(tracker, "PLAYER_REGEN_DISABLED")
        combatLocked = true
        Bound(not pause and "item:778" or nil, "in raid combat")
        combatLocked = false
        local reads = questUpdates
        tracker.context.events.PLAYER_REGEN_ENABLED(tracker, "PLAYER_REGEN_ENABLED")
        Bound("item:778", "after raid combat")
        Drain()
        Bound("item:778", "a frame after raid combat")
        assert(questUpdates == reads + (pause and 1 or 0), "the end of raid combat collected the quests again")
    end
    tracker.config.floatingQuestItem = false
    tracker:Refresh()
end
tracker.context.events.PLAYER_REGEN_DISABLED(tracker, "PLAYER_REGEN_DISABLED")
combatLocked = true
insideRaid, instanceKind = false, "none"
tracker.context.events.PLAYER_ENTERING_WORLD(tracker, "PLAYER_ENTERING_WORLD")
assert(not tracker.pausedForRaidCombat and tracker.context.events.QUEST_LOG_UPDATE,
    "leaving a raid instance in combat must wake the tracker")
combatLocked = false
tracker.config.pauseInRaidCombat = false
tracker:Refresh()
insideRaid, instanceKind = true, "raid"
tracker.context.events.PLAYER_REGEN_DISABLED(tracker, "PLAYER_REGEN_DISABLED")
combatLocked = true
assert(not tracker.pausedForRaidCombat and tracker.context.events.QUEST_LOG_UPDATE,
    "an off toggle must leave raid combat tracker updates enabled")
combatLocked = false
-- Blizzard's encounter panel takes the tracker's place in Retail 12.2's Training Room: the list and the quest item button
-- make way, but not in Edit Mode. Other clients have no such room.
if S.catalog.chamberControls then
    local inRoom = false
    S.catalog.chamberControls.isInTrainingRoom = function() return inRoom end
    local function Fire(event)
        assert(tracker.context.events[event], event .. " is not heard")(tracker, event)
        Drain()
    end
    local function Shown(value, when)
        assert(tracker.host.shown == value and tracker.questItemShortcut.shown == value, "wrong tracker visibility " .. when)
    end
    tracker.config.floatingQuestItem = true
    tracker:Refresh()
    Fire("QUEST_LOG_UPDATE")
    Shown(true, "outside the Training Room")
    inRoom = true
    Fire("ENTERED_TRAINING_ROOM")
    Shown(false, "in the Training Room")
    Fire("ZONE_CHANGED_NEW_AREA")
    Fire("QUEST_LOG_UPDATE")
    Shown(false, "after ordinary updates in the Training Room")
    S.editMode = true
    tracker:Refresh()
    Shown(true, "in Edit Mode in the Training Room")
    S.editMode = false
    tracker:Refresh()
    Shown(false, "after Edit Mode in the Training Room")
    combatLocked, inRoom = true, false
    Fire("EXITED_TRAINING_ROOM")
    assert(tracker.host.shown and not tracker.questItemShortcut.shown, "the protected button changed in combat")
    combatLocked = false
    Fire("PLAYER_REGEN_ENABLED")
    Shown(true, "after the Training Room")
    tracker.config.floatingQuestItem = false
    tracker:Refresh()
end
do
    local raidTicker
    C_Timer.NewTicker = function(interval, callback)
        assert(interval == 1, "raid clock must tick once per second")
        raidTicker = { callback = callback }
        function raidTicker:Cancel() self.cancelled = true end
        function raidTicker:Fire() if not self.cancelled then self.callback() end end
        return raidTicker
    end
    local activeBoss = "First Guardian"
    UnitExists = function(unit) return unit == "boss1" and activeBoss == "First Guardian"
        or unit == "boss2" and activeBoss == "Second Guardian" end
    UnitName = function() return activeBoss end
    -- UnitHealthPercent returns 0..1; Blizzard's ScaleTo100 curve maps it
    -- to display percent (Blizzard_SharedXMLBase/CurveConstants.lua).
    CurveConstants = { ScaleTo100 = {} }
    local function HealthPercent(percent, curve)
        return curve == CurveConstants.ScaleTo100 and percent or percent / 100
    end
    UnitHealthPercent = function(_, _, curve) return HealthPercent(70, curve) end
    local dbmCallbacks, dbmUnbound = {}, {}
    local bigWigsStage, unboundBigWigs
    local function dbmStage(...) return dbmCallbacks.DBM_SetStage(...) end
    local initialDBMStage = true
    local dbm = {
        GetStage = function() if initialDBMStage then return 1, 1, 800 end end,
        RegisterCallback = function(_, event, callback)
            assert(not dbmCallbacks[event], "DBM callback registered twice: " .. event)
            dbmCallbacks[event] = callback
        end,
        UnregisterCallback = function(_, event, callback)
            assert(callback == dbmCallbacks[event])
            dbmCallbacks[event], dbmUnbound[event] = nil, true
        end,
    }
    BigWigsLoader = {
        RegisterMessage = function(_, event, callback)
            assert(event == "BigWigs_SetStage")
            bigWigsStage = callback
        end,
        UnregisterMessage = function(_, event)
            assert(event == "BigWigs_SetStage")
            unboundBigWigs = true
        end,
    }
    -- The one-time move from profiles converted old 0..1 fractions
    -- (suite_character_data_contract); the store holds display percent.
    characterData.objectives = { raidRecords = {
        ["900:16"] = {
            best = { defeated = 0, remaining = 16, boss = "Zul'jan" },
            bestPhases = { BigWigs = { stage = 1, step = 1, remaining = 16, boss = "Zul'jan" } },
        },
    } }
    tracker.config.showRaid, tracker.config.showHeader = true, false
    tracker.config.pauseInRaidCombat = true
    local oldHeight = tracker.config.height
    tracker.config.height = 220
    tracker.config.nativeOutsideRaids = true
    insideRaid, instanceKind = false, "none"
    tracker:Refresh()
    assert(not tracker.host.shown and not tracker.context.events.QUEST_LOG_UPDATE
        and not tracker.context.hidden[ObjectiveTrackerFrame] and ObjectiveTrackerFrame.Header:GetScale() == 1,
        "the Blizzard preset should return the native tracker outside raids")
    S.editMode = true
    tracker:Refresh()
    assert(NativeTrackerSuppressed() and tracker.host.shown, "the native preset lost its Edit Mode handle")
    S.editMode = false
    tracker:Refresh()
    assert(not tracker.host.shown and not tracker.context.hidden[ObjectiveTrackerFrame])
    do -- a profile switch that ends the pause: one refresh binds the new profile's folds
        local old, new = moduleStates.objectives, { collapsedEntries = {}, collapsedGroups = {} }
        old.collapsedEntries["quests:777"] = true
        moduleStates.objectives, tracker.config.nativeOutsideRaids = new, false
        tracker:Refresh()
        assert(tracker.host.shown and tracker.collapsedEntries == new.collapsedEntries
            and tracker.collapsedGroups == new.collapsedGroups, "the tracker kept the previous profile's folds")
        assert(old.collapsedEntries["quests:777"], "the tracker deleted folds of the previous profile")
        old.collapsedEntries["quests:777"] = nil
        moduleStates.objectives, tracker.config.nativeOutsideRaids = old, true
        tracker:Refresh()
    end
    insideRaid, instanceKind, combatLocked = true, "raid", true
    tracker.context.events.PLAYER_ENTERING_WORLD(tracker, "PLAYER_ENTERING_WORLD")
    assert(tracker.raidActive and not tracker.host.shown and not tracker.context.hidden[ObjectiveTrackerFrame],
        "raid entry during lockdown drew both trackers")
    combatLocked = false
    tracker.context.events.PLAYER_REGEN_ENABLED(tracker, "PLAYER_REGEN_ENABLED")
    assert(tracker.host.shown, "raid tracker stayed hidden after combat")
    assert(tracker.raidActive and not tracker.boundQuest and not tracker.questItemShortcut:GetAttribute("*item1"),
        "the raid view got a quest item on its key after combat")
    if flavor == "Forever" then
        InputUtil = { IsGamepadUIEnabled = function() return true end }
        ObjectiveTrackerFrame:FocusGamepad()
        assert(not tracker.host.shown and not tracker.context.hidden[ObjectiveTrackerFrame])
        ObjectiveTrackerFrame:UnfocusGamepad()
        assert(tracker.host.shown)
        InputUtil = nil
    end
    assert(NativeTrackerSuppressed() and tracker.title.shown and tracker.count.shown and tracker.headerHeight >= 40,
        "a hidden quest title must not hide the raid name and difficulty")
    assert(tracker.headerHeight + tracker.raid.height + 5 <= tracker.config.height,
        "a short preset tracker cut off the fastest kill")
    assert(-tracker.raid.fastest.point[3] + tracker.raid.fastest.fontSize <= tracker.raid.height)
    assert(tracker.raid.current.point[3] - tracker.raid.best.point[3] >= 2 * tracker.raid.current.fontSize + 6)
    for _, pair in ipairs({ { "current", "best" }, { "best", "fastest" } }) do
        local row, below = tracker.raid[pair[1]], tracker.raid[pair[2]]
        assert(row.justifyV == "TOP" and row.height >= 2 * row.fontSize and row.point[3] - row.height > below.point[3],
            "long encounter results can run into the next row")
    end
    insideRaid, instanceKind = true, "party"
    tracker.context.events.ZONE_CHANGED_NEW_AREA(tracker, "ZONE_CHANGED_NEW_AREA")
    assert(not tracker.raidActive and not tracker.host.shown and not tracker.context.hidden[ObjectiveTrackerFrame],
        "leaving a raid kept the encounter tracker active in a dungeon")
    tracker.config.nativeOutsideRaids = false
    tracker.config.height = oldHeight
    tracker:Refresh()
    assert(NativeTrackerSuppressed() and not tracker.title.shown and tracker.headerHeight == 8,
        "the regular tracker did not restore its compact heading")
    insideRaid, instanceKind = true, "raid"
    tracker.context.events.ZONE_CHANGED_NEW_AREA(tracker, "ZONE_CHANGED_NEW_AREA")
    assert(tracker.title.shown and tracker.count.shown and tracker.headerHeight >= 40)
    assert(tracker.raid.height == 230 and tracker.raid.fastest.point[3] == -205)
    tracker:Refresh()
    assert(tracker.raidActive and tracker.title.text == "RAID"
        and tracker.raid.name.text == "Waiting for raid encounter",
        "raid option must provide its own objective HUD view")
    do
        local elapsedClock, durationUtil = S.ElapsedClock, C_DurationUtil
        local created, attempts = 0, 0
        local binding = {}
        function binding:SetEnabled(value) self.enabled = value end
        function binding:SetFontString(value) self.text = value end
        function binding:SetTextFormat() end
        function binding:SetUpdateInterval() end
        S.ElapsedClock = function()
            attempts = attempts + 1
            return {}
        end
        C_DurationUtil = {
            CreateDurationTextBinding = function() created = created + 1; return binding end,
            CreateDuration = function() created = created + 1; return {} end,
        }
        tracker:Refresh()
        tracker:Refresh()
        assert(attempts == 1 and created == 2 and tracker.raid.clock == binding
            and binding.enabled == false and binding.text == tracker.raid.elapsed,
            "the eligible raid view did not prepare exactly one inactive native clock")
        S.ElapsedClock, C_DurationUtil = elapsedClock, durationUtil
        tracker.raid.clock, tracker.raid.clockDuration = nil, nil
    end
    assert(tracker.raid.records == characterData.objectives.raidRecords
        and tracker.raid.records["900:16"].best.remaining == 16
        and tracker.raid.records["900:16"].bestPhases.BigWigs.remaining == 16,
        "raid records must come from the character's store")
    tracker:Refresh()
    assert(tracker.raid.records["900:16"].best.remaining == 16,
        "stored raid records must never be rescaled at runtime")
    tracker.context.events.PLAYER_REGEN_DISABLED(tracker, "PLAYER_REGEN_DISABLED")
    combatLocked = true
    assert(not tracker.pausedForRaidCombat and tracker.raidActive,
        "raid view must stay visible when objective pause is enabled")
    assert(not dbmCallbacks.DBM_Pull, "the tracker must open even if DBM has not loaded")
    DBM = dbm
    tracker.context.events.ADDON_LOADED(tracker, "ADDON_LOADED", "DBM-Core")
    clock = 200
    tracker.context.events.ENCOUNTER_START(tracker, "ENCOUNTER_START", 800, "Twin Guardians", 16, 20)
    assert(tracker.raid.pull and tracker.raid.name.text == "Twin Guardians"
        and tracker.count.shown and tracker.count.text == "Mythic"
        and tracker.raid.current.text:find("First Guardian 70.0%%", 1, false)
        and tracker.context.events.UNIT_HEALTH and raidTicker and dbmStage and bigWigsStage,
        "raid pull must show its boss and subscribe to live health only while active")
    assert(tracker.raid.phase.text == "PHASE  1  -  DBM",
        "raid view must recover a stage that DBM reported before ENCOUNTER_START")
    dbmStage("DBM_SetStage", {}, "test-mod", 1, 800, 1)
    dbmStage("DBM_SetStage", { multiEncounterPullDetection = { 802, 803 } }, "other-mod", 4, 802, 4)
    assert(tracker.raid.phase.text == "PHASE  1  -  DBM", "a different DBM boss must not change the phase")
    dbmStage("DBM_SetStage", { multiEncounterPullDetection = { 801, 800 } }, "test-mod", 2, 801, 2)
    assert(tracker.raid.phase.text == "PHASE  2  -  DBM",
        "DBM uses the first encounter ID for every phase of a multi-ID boss module")
    clock = 211
    raidTicker:Fire()
    assert(tracker.raid.elapsed.text == "0:11", "raid clock did not advance")
    local bossUnits = tracker.context.eventUnits.UNIT_HEALTH
    assert(type(bossUnits) == "table" and #bossUnits == 5 and bossUnits[1] == "boss1" and bossUnits[5] == "boss5",
        "live boss health must subscribe to the five boss tokens, not every raid member")
    -- Health storms share one native read and one deferred redraw. Other full
    -- paints still drain pending health before showing a stage or clock update.
    local livePercent, pendingCallbacks, healthReads = 70, #scheduled, 0
    UnitHealthPercent = function(_, _, curve)
        healthReads = healthReads + 1
        return HealthPercent(livePercent, curve)
    end
    tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "raid7")
    assert(#scheduled == pendingCallbacks, "a raid member's health tick reached the raid view")
    for _, value in ipairs({ 60, 55, 50 }) do
        livePercent = value
        tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "boss1")
    end
    assert(#scheduled == pendingCallbacks + 1 and healthReads == 0
        and tracker.raid.current.text:find("First Guardian 70.0%%", 1, false),
        "boss health events fetched snapshots before their shared redraw")
    table.remove(scheduled)()
    assert(healthReads == 1 and tracker.raid.live[1].percent == 50
        and tracker.raid.current.text:find("First Guardian 50.0%%", 1, false),
        "the deferred redraw did not show the latest boss health")
    pendingCallbacks=#scheduled
    tracker.context.events.UNIT_HEALTH(tracker,"UNIT_HEALTH","boss1")
    collectgarbage("collect");collectgarbage("stop")
    local healthMemory=collectgarbage("count")
    for _=1,1000 do tracker.context.events.UNIT_HEALTH(tracker,"UNIT_HEALTH","boss1") end
    local healthAllocated=collectgarbage("count")-healthMemory
    collectgarbage("restart")
    assert(healthAllocated<1,"raid health storms allocated per event")
    assert(#scheduled==pendingCallbacks+1 and healthReads==1,"a health storm repeated native reads")
    -- Budget of one boss health event while the live redraw is due (shipped
    -- code only; measured 2026-10-02 on the hand-rolled pending flag, +2 %).
    local healthInstructions = 0
    debug.sethook(function()
        local source = debug.getinfo(2, "S").source:gsub("\\", "/")
        if source:find("/MSUF_Suite[%w_]*/") and not source:find("/tools/", 1, true) then
            healthInstructions = healthInstructions + 1
        end
    end, "", 1)
    tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "boss1")
    debug.sethook()
    local HEALTH_BUDGET = 22
    assert(healthInstructions <= math.floor(HEALTH_BUDGET * 1.02),
        "a boss health event cost " .. healthInstructions .. " instructions, budget " .. HEALTH_BUDGET)
    livePercent=40;raidTicker:Fire()
    assert(healthReads==2 and tracker.raid.current.text:find("First Guardian 40.0%%"),
        "the clock paint did not drain the latest pending health")
    table.remove(scheduled)()
    assert(healthReads==2,"an already drained boss was fetched again")
    UnitHealthPercent = function() return secret end
    tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "boss1")
    table.remove(scheduled)()
    local current = tracker.raid.current
    assert(not tracker.raid.live[1].percent and current.format == "ACTIVE BOSSES  First Guardian %.1f%%"
        and current.formatArgs.n == 1 and current.formatArgs[1] == secret,
        "secret boss health must reach only SetFormattedText, never Lua formatting or comparisons")
    raidTicker:Fire()
    assert(current.format and current.formatArgs[1] == secret,
        "the one-second paint must keep secret boss health in its C sink")
    -- A secret fight reuses its row format: a live repaint only collects the
    -- secret percentages (SecretFormat cost 143 B per paint in the
    -- 2026-10-02 raid trace). String building is counted at the string
    -- library, which the format and gsub methods reach through.
    do
        local stringFormat, stringGsub, built = string.format, string.gsub, 0
        string.format = function(...) built = built + 1; return stringFormat(...) end
        string.gsub = function(...) built = built + 1; return stringGsub(...) end
        for _ = 1, 5 do
            tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "boss1")
            table.remove(scheduled)()
        end
        string.format, string.gsub = stringFormat, stringGsub
        assert(built == 0 and current.format == "ACTIVE BOSSES  First Guardian %.1f%%"
            and current.formatArgs[1] == secret,
            "a secret repaint rebuilt the unchanged row format (" .. built .. " string builds)")
        -- Budget of one secret live repaint (shipped code, +2 %; measured
        -- 2026-10-02: 232 instructions plus a gsub, a format and a concat per
        -- paint while the format was rebuilt, 218 and none with it kept).
        tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "boss1")
        local repaint, repaintInstructions = table.remove(scheduled), 0
        debug.sethook(function()
            local source = debug.getinfo(2, "S").source:gsub("\\", "/")
            if source:find("/MSUF_Suite[%w_]*/") and not source:find("/tools/", 1, true) then
                repaintInstructions = repaintInstructions + 1
            end
        end, "", 1)
        repaint()
        debug.sethook()
        local REPAINT_BUDGET = 218
        assert(repaintInstructions <= math.floor(REPAINT_BUDGET * 1.02),
            "a secret live repaint cost " .. repaintInstructions .. " instructions, budget " .. REPAINT_BUDGET)
        -- A new name in the same secret fight rebuilds the row.
        activeBoss = "Renamed Guardian"
        UnitExists = function(unit) return unit == "boss1" end
        tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "boss1")
        table.remove(scheduled)()
        assert(current.format == "ACTIVE BOSSES  Renamed Guardian %.1f%%" and current.formatArgs[1] == secret,
            "a boss renamed while its health is secret kept the old row format")
        activeBoss = "First Guardian"
        UnitExists = function(unit) return unit == "boss1" and activeBoss == "First Guardian"
            or unit == "boss2" and activeBoss == "Second Guardian" end
        tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "boss1")
        table.remove(scheduled)()
        assert(current.format == "ACTIVE BOSSES  First Guardian %.1f%%", "the restored boss name was not drawn")
    end
    -- The client hides a boss name in a pull; the row hands it to the C sink too.
    do
        local exists, name, health = UnitExists, UnitName, UnitHealthPercent
        local names, percents = { boss1 = secret.name }, { boss1 = secret }
        UnitExists = function(unit) return names[unit] ~= nil end
        UnitName = function(unit) return names[unit] end
        UnitHealthPercent = function(unit) return percents[unit] end
        local function Shows(format, ...)
            tracker.context.events.INSTANCE_ENCOUNTER_ENGAGE_UNIT(tracker, "INSTANCE_ENCOUNTER_ENGAGE_UNIT")
            assert(current.format == "ACTIVE BOSSES  " .. format and current.formatArgs.n == select("#", ...),
                "a hidden boss name is missing from the row: " .. tostring(current.format or current.text))
            for i = 1, current.formatArgs.n do
                assert(current.formatArgs[i] == select(i, ...), "boss names and health went to the wrong places")
            end
        end
        Shows("%s %.1f%%", secret.name, secret)
        Shows("%s %.1f%%", secret.name, secret)
        names.boss2, percents.boss2 = "100% Guard", 40
        names.boss3, percents.boss3 = secret.name, 25
        Shows("%s %.1f%% - 100%% Guard 40.0%% - %s 25.0%%", secret.name, secret, secret.name)
        names.boss1 = nil
        Shows("100%% Guard 40.0%% - %s 25.0%%", secret.name)
        UnitExists, UnitName, UnitHealthPercent = exists, name, health
        Shows("First Guardian %.1f%%", secret)
    end
    UnitHealthPercent = function(_, _, curve) return HealthPercent(35, curve) end
    tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "boss1")
    table.remove(scheduled)()
    assert(current.text and current.text:find("First Guardian 35.0%", 1, true),
        "readable boss health must return to plain text after a secret reading")
    tracker.context.events.UNIT_HEALTH(tracker,"UNIT_HEALTH","boss1")
    local existsBeforeEnd=UnitExists
    UnitExists=function() return false end
    clock = 220
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 0,
        { { creatureName = "First Guardian", remainingHealthPercent = .16 },
          { creatureName = "Previous Phase", remainingHealthPercent = .9 } })
    assert(raidTicker.cancelled and not tracker.context.events.UNIT_HEALTH
        and tracker.raid.records["800:16"].best.remaining == 16
        and tracker.raid.records["800:16"].bestPhases.DBM.stage == 2
        and tracker.raid.current.text:find("16.0%", 1, true)
        and tracker.raid.best.text:find("16.0%", 1, true),
        "first wipe must display 0.16 encounter-end health as 16.0 percent")
    UnitExists=function() error("a stopped raid callback fetched boss data") end
    table.remove(scheduled)()
    UnitExists=existsBeforeEnd
    initialDBMStage = false
    activeBoss = "Second Guardian"
    clock = 230
    tracker.context.events.ENCOUNTER_START(tracker, "ENCOUNTER_START", 800, "Twin Guardians", 16, 20)
    dbmStage("DBM_SetStage", {}, "test-mod", 3, 800, 3)
    bigWigsStage("BigWigs_SetStage", { IsEncounterID = function(_, id) return id == 800 end }, 4)
    tracker.context.events.INSTANCE_ENCOUNTER_ENGAGE_UNIT(tracker, "INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    assert(tracker.raid.current.text:find("Second Guardian", 1, true)
        and tracker.raid.phase.text == "PHASE  3  -  DBM",
        "a later boss phase must replace the active boss row")
    clock = 250
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 0,
        { { creatureName = "First Guardian", remainingHealthPercent = 0 },
          { creatureName = "Second Guardian", remainingHealthPercent = .75 } })
    local best = tracker.raid.records["800:16"].best
    assert(best.defeated == 1 and best.remaining == 75 and best.boss == "Second Guardian",
        "a later phase must beat an earlier boss at 16 percent")
    assert(tracker.raid.records["800:16"].bestPhases.DBM.stage == 3
        and tracker.raid.best.text:find("PHASE 3", 1, true),
        "a later phase of the same boss must beat an earlier phase at 16 percent")
    clock = 251
    DBM.GetStage = function() return 3, 0, 800 end
    tracker.context.events.ENCOUNTER_START(tracker, "ENCOUNTER_START", 800, "Twin Guardians", 16, 20)
    assert(tracker.raid.phase.text == "PHASE  --", "a DBM phase left over from the previous pull must be ignored")
    bigWigsStage("BigWigs_SetStage", { IsEncounterID = function(_, id) return id == 800 end }, 4)
    clock = 256
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 0,
        { { creatureName = "First Guardian", remainingHealthPercent = .60 },
          { creatureName = "Second Guardian", remainingHealthPercent = .50 } })
    assert(tracker.raid.records["800:16"].bestPhases.BigWigs.stage == 4
        and tracker.raid.records["800:16"].bestPhases.BigWigs.remaining == 50
        and tracker.raid.records["800:16"].bestPhases.DBM.stage == 3,
        "a phased-out boss must not replace the current boss percent in phase records")
    clock = 260
    tracker.context.events.ENCOUNTER_START(tracker, "ENCOUNTER_START", 800, "Twin Guardians", 16, 20)
    clock = 285
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 1, {})
    assert(tracker.raid.records["800:16"].fastest == 25,
        "successful encounter must save fastest kill time")
    -- A raising boss mod is reported through Dispatch and never stops the
    -- encounter view; its stage stays unknown.
    local reportedBefore = #reported
    DBM.GetStage = function() error("DBM stage API changed") end
    clock = 300
    tracker.context.events.ENCOUNTER_START(tracker, "ENCOUNTER_START", 800, "Twin Guardians", 16, 20)
    assert(tracker.raid.pull and tracker.raid.phase.text == "PHASE  --" and #reported == reportedBefore + 1
        and raidTicker and not raidTicker.cancelled, "a raising DBM stage read stopped the encounter start")
    bigWigsStage("BigWigs_SetStage", { IsEncounterID = function() error("BigWigs module API changed") end }, 2)
    assert(tracker.raid.phase.text == "PHASE  --" and #reported == reportedBefore + 2,
        "a raising BigWigs module changed the stage or its error escaped")
    BigWigs = { IterateBossModules = function()
        return function(_, key) if not key then return 1, { IsEncounterID = function() error("broken") end } end end
    end }
    clock = 320
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 0, {})
    tracker.context.events.ENCOUNTER_START(tracker, "ENCOUNTER_START", 800, "Twin Guardians", 16, 20)
    assert(tracker.raid.pull and #reported == reportedBefore + 4,
        "a raising BigWigs module during the initial stage read stopped the encounter start")
    BigWigs = nil
    clock = 330
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 0, {})
    DBM.GetStage = function() end
    local inEncounter = false
    C_InstanceEncounter.IsEncounterInProgress = function() return inEncounter end
    local dbmBoss = {
        encounterId = 800, inCombat = true, combatInfo = { pull = 310 },
        IsInCombat = function(self) return self.inCombat end,
        GetStage = function() return 2, 2 end,
        GetLocalizedStrings = function() return { name = "Twin Guardians" } end,
    }
    assert(dbmCallbacks.DBM_Pull, "raid HUD must listen for DBM pull recovery")
    dbm.Mods = { dbmBoss }
    dbmCallbacks.DBM_Pull("DBM_Pull", dbmBoss, 20)
    Drain()
    assert(not tracker.raid.pull, "a DBM pull alone must not create a Blizzard raid attempt")
    inEncounter = true
    clock = 340
    local multiBoss = {
        encounterId = 800, multiEncounterPullDetection = { 800, 801 },
        inCombat = true, combatInfo = { pull = 320 }, IsInCombat = dbmBoss.IsInCombat,
    }
    dbm.Mods = { multiBoss }
    dbmCallbacks.DBM_Pull("DBM_Pull", multiBoss, 20)
    Drain()
    assert(not tracker.raid.pull, "DBM's default ID is ambiguous when the Blizzard start event is missing")
    dbm.Mods = { dbmBoss, multiBoss }
    dbmCallbacks.DBM_Pull("DBM_Pull", multiBoss, 20)
    dbmCallbacks.DBM_Pull("DBM_Pull", dbmBoss, 20)
    Drain()
    assert(not tracker.raid.pull, "a DBM_Pull callback must not select one of several engaged modules")
    dbm.Mods = { dbmBoss }
    clock = 350
    dbmCallbacks.DBM_Pull("DBM_Pull", dbmBoss, 20)
    tracker.context.events.ENCOUNTER_START(tracker, "ENCOUNTER_START", 800, "Native name", 16, 20)
    Drain()
    assert(tracker.raid.pull.started == 350 and tracker.raid.name.text == "Native name"
        and tracker.raid.phase.text == "PHASE  2  -  DBM",
        "DBM-before-Blizzard must give the live stage to the native pull without restarting its clock")
    clock = 380
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Native name", 16, 20, 0, {})
    clock = 390
    dbmBoss.combatInfo.pull = 370
    dbmCallbacks.DBM_Pull("DBM_Pull", dbmBoss, 20)
    Drain()
    assert(tracker.raid.pull and tracker.raid.name.text == "Twin Guardians" and tracker.count.text == "Mythic"
        and tracker.raid.phase.text == "PHASE  2  -  DBM" and tracker.raid.elapsed.text == "0:20"
        and tracker.context.events.UNIT_HEALTH,
        "DBM recovery must restore the raid HUD during a confirmed encounter after a missed start")
    clock = 391
    inEncounter = false
    local priorKills = tracker.raid.records["800:16"].kills
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 1, {})
    assert(not tracker.raid.pull and not tracker.context.events.UNIT_HEALTH
        and tracker.raid.records["800:16"].kills == priorKills + 1 and tracker.raid.records["800:16"].fastest == 25,
        "a recovered kill must count once without setting a fastest-kill time")
    local bestTimed, newBestTimed, killsTimed = S.RaidRecords.Kill(tracker.raid.records, "800:16", 20)
    assert(bestTimed == 20 and newBestTimed and killsTimed == priorKills + 1,
        "a timed report of the same kill must set its time without counting it again")
    inEncounter = true
    clock = 420
    dbmBoss.encounterId = 801
    dbmBoss.combatInfo.pull = 419
    dbmCallbacks.DBM_Pull("DBM_Pull", dbmBoss, 1)
    Drain()
    assert(tracker.raid.pull and tracker.raid.encounterID == 801, "DBM must supply the recovered encounter ID")
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 1, {})
    assert(tracker.raid.pull and tracker.raid.encounterID == 801, "another encounter can end while the recovered pull is still live")
    inEncounter = false
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 1, {})
    assert(not tracker.raid.pull and not tracker.raid.records["801:16"],
        "if Blizzard ends another encounter, the recovered pull must be cleared without recording it")
    tracker.config.showRaid = false
    tracker:Refresh()
    inEncounter = true
    dbmBoss.encounterId, dbmBoss.combatInfo.pull = 800, 430
    dbm.Mods = { dbmBoss }
    clock = 450
    tracker.config.showRaid = true
    tracker:Refresh()
    Drain()
    assert(tracker.raid.pull and tracker.raid.elapsed.text == "0:20" and tracker.raid.phase.text == "PHASE  2  -  DBM",
        "opening the tracker mid-encounter must recover the DBM pull without waiting for another callback")
    inEncounter = false
    tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 800, "Twin Guardians", 16, 20, 0, {})
    do
        -- The Coiled Altar, Mythic. DBM can engage before Blizzard reports
        -- the state change, even if the tracker missed ENCOUNTER_START.
        tracker.config.showRaid = false
        tracker:Refresh()
        characterData.objectives.raidLastEncounter = nil
        tracker.config.showRaid = true
        tracker:Refresh()
        local view, id = tracker.raid, 3429
        assert(view.name.text == "Waiting for raid encounter" and tracker.count.text == "")
        local reads, stage, step = 0, 1, 1
        local boss = {
            id = "2883", encounterId = id, inCombat = true, combatInfo = { pull = 500 },
            IsInCombat = dbmBoss.IsInCombat, GetLocalizedStrings = function() return { name = "The Coiled Altar" } end,
            GetStage = function() reads = reads + 1; return stage, step end,
        }
        local record = { fastest = 483, best = { defeated = 0, remaining = 46 },
            bestPhases = { BigWigs = { stage = 2, step = 2, remaining = 46, defeated = 0 } } }
        view.records["3429:16"] = record
        dbm.Mods = { boss }
        dbm.GetStage = function() reads = reads + 1; return stage, step, id end
        clock = 500
        dbmCallbacks.DBM_Pull("DBM_Pull", boss, 0, false, 90)
        dbmStage("DBM_SetStage", boss, boss.id, 1, id, 1)
        Drain()
        assert(not view.pull, "an unconfirmed DBM pull started a raid")
        clock, inEncounter = 502, true
        assert(tracker.context.events.ENCOUNTER_STATE_CHANGED, "DBM missed Blizzard's later confirmation of combat")
        tracker.context.events.ENCOUNTER_STATE_CHANGED(tracker, "ENCOUNTER_STATE_CHANGED", true)
        Drain()
        assert(view.pull and view.pull.started == 500 and view.name.text == "The Coiled Altar"
            and tracker.count.text == "Mythic" and view.elapsed.text == "0:02" and view.phase.text == "PHASE  1  -  DBM"
            and view.fastest.text == "FASTEST KILL  8:03", "confirmed DBM pull remained on Waiting for raid encounter")
        local initialReads = reads
        for i = 1, 200 do tracker.context.events.UNIT_HEALTH(tracker, "UNIT_HEALTH", "boss1") end
        Drain()
        raidTicker:Fire()
        assert(reads == initialReads and reads <= 2, "clock or health updates queried DBM again")
        stage, step = 3, 3
        dbmStage("DBM_SetStage", boss, boss.id, stage, id, step)
        assert(view.phase.text == "PHASE  3  -  DBM" and not view.best.text:find("PHASE 2", 1, true),
            "a DBM pull borrowed a BigWigs phase")
        clock, inEncounter, boss.inCombat = 961, false, false
        local status = { { creatureName = "Hex Lord Malacrass", remainingHealthPercent = .358 } }
        for i = 2, 5 do status[i] = { creatureName = "Add", remainingHealthPercent = 0 } end
        dbmCallbacks.DBM_Wipe("DBM_Wipe", boss)
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", id, "The Coiled Altar", 16, 20, 0, status)
        assert(not view.pull and view.elapsed.text == "7:41" and view.current.text:find("4 defeated", 1, true)
            and view.current.text:find("Hex Lord Malacrass  35.8%", 1, true) and view.best.text:find("PHASE 3", 1, true)
            and record.bestPhases.DBM.stage == 3 and record.bestPhases.BigWigs.stage == 2,
            "the confirmed DBM wipe lost its duration, progress or phase record")
        -- A stage alone can be the first observed signal after a missed pull.
        clock, inEncounter, boss.inCombat, boss.combatInfo.pull = 990, true, true, 980
        dbmStage("DBM_SetStage", boss, boss.id, stage, id, step)
        Drain()
        assert(view.pull.estimated and view.pull.started == 980 and view.stage == 3,
            "a late DBM stage did not recover the confirmed raid")
        clock, inEncounter, boss.inCombat = 1010, false, false
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", id, "The Coiled Altar", 16, 20, 1, {})
        assert(record.kills == 1 and record.fastest == 483)
        -- A complete native result is still authoritative when neither start
        -- reached the view. DBM clears its phase counter after the wipe callback.
        clock, inEncounter, boss.combatInfo.pull = 1500, true, 1039
        dbmCallbacks.DBM_Wipe("DBM_Wipe", boss)
        step = 0
        status[1].remainingHealthPercent = .306
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", id, "The Coiled Altar", 16, 20, 0, status)
        assert(view.elapsed.text == "7:41" and view.phase.text == "PHASE  3  -  DBM"
            and view.best.text:find("30.6%", 1, true) and not tracker.context.events.UNIT_HEALTH,
            "the DBM result snapshot was discarded before the matching native end")
        tracker:Refresh()
        assert(view.elapsed.text == "7:41" and view.stage == 3, "a late state change cleared the completed attempt")
        inEncounter, clock = false, 1501
        tracker.context.events.ENCOUNTER_STATE_CHANGED(tracker, "ENCOUNTER_STATE_CHANGED", false)
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", id, "The Coiled Altar", 16, 20, 0, status)
        assert(view.elapsed.text == "7:41" and view.stage == 3, "a duplicate end erased the actual result")
        -- DBM's global query names only the first active module and primary ID.
        clock, inEncounter, boss.inCombat = 1550, true, true
        boss.multiEncounterPullDetection = { id, 3446 }
        dbm.Mods = { dbmBoss, boss }
        stage, step = 2.5, 4
        dbm.GetStage = function() return 2, 2, dbmBoss.encounterId end
        tracker.context.events.ENCOUNTER_START(tracker, "ENCOUNTER_START", 3446, "Alternate", 16, 20)
        Drain()
        assert(view.phase.text == "PHASE  2.5  -  DBM" and view.stageStep == 4 and view.pull.started == 1550,
            "the native encounter ID did not resolve DBM's missed multi-boss callback")
        clock, inEncounter, boss.inCombat = 1575, false, false
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 3446, "Alternate", 16, 20, 1, {})
        -- DBM also ships modules without SetStage. No invented phase, no stale record.
        clock, inEncounter, boss.inCombat, boss.combatInfo.pull = 1600, true, true, 1590
        reads, stage, step, boss.multiEncounterPullDetection = 0, 0, 0, nil
        dbm.Mods = { boss }
        dbm.GetStage = function() reads = reads + 1; return 0, 0, id end
        dbmCallbacks.DBM_Pull("DBM_Pull", boss, 10)
        Drain()
        local recoveryReads = reads
        Drain()
        assert(view.pull.estimated and reads == recoveryReads and reads <= 2 and not view.stage,
            "unphased DBM recovery scheduled a second module walk")
        clock, inEncounter, boss.inCombat = 1625, false, false
        status[1].remainingHealthPercent = .08
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", id, "The Coiled Altar", 16, 20, 0, status)
        assert(view.best.text:find("8.0%", 1, true) and not view.best.text:find("PHASE", 1, true)
            and record.bestPhases.BigWigs.stage == 2 and record.bestPhases.DBM.stage == 3,
            "old phase records hid the new unphased best")
        -- Native end before DBM's result callback. Resolve the matching
        -- module while it is still engaged, without starting live jobs.
        clock, inEncounter, boss.inCombat, boss.combatInfo.pull = 1800, true, true, 1650
        stage, step = 3, 3
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", id, "The Coiled Altar", 16, 20, 1, {})
        assert(view.elapsed.text == "2:30" and view.stage == 3 and record.kills == 2 and record.fastest == 483)
        inEncounter, boss.inCombat = false, false
        dbmCallbacks.DBM_Kill("DBM_Kill", boss)
        Drain()
        assert(record.kills == 2 and not view.pull and not tracker.context.events.UNIT_HEALTH)
        -- A native result alone still identifies the encounter, even without
        -- a DBM clock. A foreign difficulty or a secret result cannot.
        clock = 1820
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 3421, "Other", 15, 20, 1, {})
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 3421, "Other", 16, 20, secret, {})
        assert(view.encounterID == id and not view.records["3421:15"] and not view.records["3421:16"])
        tracker.context.events.ENCOUNTER_END(tracker, "ENCOUNTER_END", 3421, "The Twin Fangs", 16, 20, 0, status)
        assert(view.name.text == "The Twin Fangs" and view.elapsed.text == "--:--" and view.phase.text == "PHASE  --"
            and view.current.text:find("8.0%", 1, true) and view.best.text:find("8.0%", 1, true))
    end
    -- Re-entering another raid revalidates both the selected best and its
    -- enclosing difficulty label, even while the raid HUD stays active.
    local originalInstanceInfo = GetInstanceInfo
    GetInstanceInfo = function() return "Other Raid", "raid", 17, "Other", 20, 0, false, 2001 end
    tracker.context.events.ZONE_CHANGED_NEW_AREA(tracker, "ZONE_CHANGED_NEW_AREA")
    assert(tracker.raidActive and tracker.raid.encounterID == nil and tracker.raid.difficultyName == nil
        and tracker.count.text == "", "a raid transition left the previous difficulty in the tracker header")
    GetInstanceInfo = originalInstanceInfo
    combatLocked = false
    tracker.context.events.PLAYER_REGEN_ENABLED(tracker, "PLAYER_REGEN_ENABLED")
    tracker.config.showRaid = false
    tracker:Refresh()
    assert(not tracker.raidActive and not tracker.raid.frame.shown
        and tracker.rows["entry:quests:43"].shown and dbmUnbound.DBM_SetStage and dbmUnbound.DBM_Pull
        and dbmUnbound.DBM_Kill and dbmUnbound.DBM_Wipe and not next(dbmCallbacks) and unboundBigWigs
        and not tracker.context.events.ENCOUNTER_STATE_CHANGED,
        "disabling raid view must restore objectives without losing records")
    assert(not tracker.title.shown and not tracker.count.shown and tracker.headerHeight == 8)
    tracker.config.showHeader = true
    tracker:Refresh()
end
-- Community Engagement (95413) completes from the tracker without an NPC.
-- Keep reward selection in Blizzard's dialog; only completed auto quests use
-- that action, and clicks must re-read state instead of trusting a painted row.
local autoComplete, questComplete = true, true
C_QuestLog.GetQuestIDForQuestWatchIndex = function() return 95413 end
C_QuestLog.GetTitleForQuestID = function() return "Community Engagement" end
C_QuestLog.GetQuestObjectives = function()
    return { { text = "1/1 Buy an item from an endeavor trader", type = "monster", finished = questComplete } }
end
C_QuestLog.GetLogIndexForQuestID = function(id) return id == 95413 and 1 or nil end
C_QuestLog.GetInfo = function(index) return index == 1 and { isAutoComplete = autoComplete } or nil end
C_QuestLog.IsComplete = function(id) return id == 95413 and questComplete or false end
local completionActions, offeredRewards = {}, nil
-- The tracker method also marks Blizzard's tracker dirty in the caller's
-- code; the client function only removes the popup.
local completedQuestDetails = Widget(UIParent)
function completedQuestDetails:Click() QuestMapFrame_OpenToQuestDetails(95413) end
QuestObjectiveTracker = { GetExistingBlock = function(_, id)
    return id == 95413 and { used = true, HeaderButton = completedQuestDetails } or nil
end, RemoveAutoQuestPopUp = function()
    error("the Suite called Blizzard's tracker method from addon code")
end }
RemoveAutoQuestPopUp = function(id)
    completionActions[#completionActions + 1] = "remove:" .. id
end
ShowQuestComplete = function(id)
    completionActions[#completionActions + 1] = "show:" .. id
    offeredRewards = id
end
assert(tracker.context.events.QUEST_AUTOCOMPLETE, "auto-completion event is not registered")
Drain()
local pendingCompletion = #scheduled
for _ = 1, 3 do tracker.context.events.QUEST_AUTOCOMPLETE(tracker, "QUEST_AUTOCOMPLETE", 95413) end
assert(#scheduled == pendingCompletion + 1, "completion burst did not coalesce into one refresh")
Drain()
local completedRow = assert(tracker.rows["entry:complete:95413"])
local completeLine = assert(tracker.rows["line:complete:95413:2"])
assert(completeLine.text.text == QUEST_WATCH_CLICK_TO_COMPLETE and completeLine.shown,
    "completed auto quest lacks Blizzard's click-to-complete hint")
local logBeforeComplete = openedLog
completedRow.OnClick(completedRow, "LeftButton")
assert(offeredRewards == 95413 and openedLog == logBeforeComplete
    and completionActions[1] == "remove:95413" and completionActions[2] == "show:95413",
    "auto quest opened the map instead of Blizzard's reward dialog")
offeredRewards = nil
completeLine.OnClick(completeLine, "LeftButton")
assert(offeredRewards == 95413 and openedLog == logBeforeComplete,
    "objective line did not open its auto quest's reward dialog")
offeredRewards, stoppedQuest = nil, nil
shiftDown = true
completedRow.OnClick(completedRow, "LeftButton")
shiftDown = false
assert(stoppedQuest == 95413 and not offeredRewards and openedLog == logBeforeComplete,
    "Shift-click completed an auto quest instead of untracking it")
completedRow:Click("RightButton")
assert(not offeredRewards and openedLog == logBeforeComplete and not lastMenu.buttons["View in Quest Log"],
    "the auto-quest menu opened a protected window")
autoComplete = false
completedRow:Click("LeftButton")
assert(not offeredRewards and openedLog == logBeforeComplete + 1,
    "completed NPC quest incorrectly used automatic turn-in")
autoComplete, questComplete = true, false
completedRow:Click("LeftButton")
assert(not offeredRewards and openedLog == logBeforeComplete + 2,
    "stale completed row offered rewards for an incomplete auto quest")
questComplete = secret
assert(not private.Objectives.CanCompleteQuest(95413), "secret completion enabled automatic turn-in")
questComplete, autoComplete = true, secret
assert(not private.Objectives.CanCompleteQuest(95413), "secret auto-completion flag enabled turn-in")
C_QuestLog.GetInfo = function() return secret end
assert(not private.Objectives.CanCompleteQuest(95413), "secret quest metadata enabled turn-in")
C_QuestLog.GetInfo = function() return nil end
assert(not private.Objectives.CanCompleteQuest(95413), "missing quest metadata enabled turn-in")
C_QuestLog.GetLogIndexForQuestID = function() return nil end
assert(not private.Objectives.CanCompleteQuest(95413), "removed quest enabled turn-in")
tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
Drain()
assert(tracker.sources.quests[1].lines.count == 1 and not completeLine.shown,
    "reused completed rows retained a stale turn-in hint")
if flavor == "Mainline" then
    local function RecipeEvent(event, ...)
        assert(tracker.context.events[event], "recipe event is missing: " .. event)(tracker, event, ...)
        Drain()
    end
    trackedRecipes[1], trackedRecrafts[1] = 42, 42
    RecipeEvent("TRACKED_RECIPE_UPDATE", 42, true)
    local recipe = assert(tracker.rows["entry:recipes:42"], "tracked crafting-order recipe is absent from Suite Objectives")
    local recraft = assert(tracker.rows["entry:recipes:-42"], "recraft tracking overwrote regular recipe")
    local material = assert(tracker.rows["line:recipes:42:1"])
    assert(recipe.recipeID == 42 and recipe.isRecraft == false and recipe.mouse and material.mouse
        and not recipe.questID and not material.questID and recraft.isRecraft == true
        and material.text.text == "0/5 Glimmering Gemdust", "recipe action identity or reagent count is incorrect")
    do
        local oldAuctionator, oldAuctionHouse = Auctionator, AuctionHouseFrame
        local searches, startRecipeReads, craftingInfo = 0, recipeReads, true
        local compact = tracker.config.compactQuestRows
        tracker.config.compactQuestRows = true
        tracker:Refresh()
        local recipeSection = assert(tracker.rows["section:recipes"])
        local title = recipeSection.text.text
        AuctionHouseFrame = Widget(UIParent)
        AuctionHouseFrame:Hide()
        Auctionator = nil
        RecipeEvent("AUCTION_HOUSE_SHOW")
        assert(not recipeSection.recipeSearch or not recipeSection.recipeSearch.shown)
        AuctionHouseFrame:Show()
        Auctionator = {
            CraftingInfo = { DoTrackedRecipesSearch = function() searches = searches + 1 end },
            Config = { Get = function(key) assert(key == "crafting"); return craftingInfo end,
                Options = { CRAFTING_INFO_SHOW = "crafting" } },
        }
        RecipeEvent("ADDON_LOADED", "UnrelatedAddon")
        assert(not recipeSection.recipeSearch or not recipeSection.recipeSearch.shown)
        RecipeEvent("ADDON_LOADED", "Auctionator")
        local search = assert(recipeSection.recipeSearch, "Auctionator search is missing on the tracker")
        local text = recipeSection.text
        assert(search.shown and text.text == title and search.height <= recipeSection.height)
        assert(search.point[4] < recipeSection.collapse.point[4] - recipeSection.collapse.width)
        assert(text.point[4] + text.width < recipeSection.width + search.point[4] - search.width)
        local oldHide = search.Hide
        function search:Hide()
            local shown = self.shown
            oldHide(self)
            if shown then self.OnHide(self) end -- The harness frame does not emit OnHide.
        end
        search.OnEnter(search)
        assert(GameTooltip:GetOwner() == search and GameTooltip.shown)
        search.OnClick(search)
        assert(searches == 1, "search did not delegate to Auctionator")
        combatLocked = true
        search.OnClick(search)
        combatLocked = false
        assert(searches == 1, "search ran during combat")
        craftingInfo = false
        search.OnClick(search)
        RecipeEvent("AUCTION_HOUSE_SHOW")
        assert(searches == 1 and not search.shown, "Auctionator's crafting-info opt-out was ignored")
        craftingInfo, AuctionHouseFrame.inaccessible = true, true
        RecipeEvent("AUCTION_HOUSE_SHOW")
        assert(not search.shown, "an inaccessible native auction frame exposed a search")
        AuctionHouseFrame.inaccessible = nil
        RecipeEvent("AUCTION_HOUSE_SHOW")
        search.OnEnter(search)
        AuctionHouseFrame:Hide()
        RecipeEvent("AUCTION_HOUSE_CLOSED")
        assert(not search.shown and not GameTooltip.shown,
            "closing the auction house left the search button or its tooltip visible")
        search.OnClick(search)
        assert(searches == 1, "a stale click ran after the auction house closed")
        AuctionHouseFrame:Show()
        RecipeEvent("AUCTION_HOUSE_SHOW")
        assert(search.shown, "reopening the auction house failed to restore the search")
        search.OnEnter(search)
        trackedRecipes[1], trackedRecrafts[1] = nil, nil
        RecipeEvent("TRACKED_RECIPE_UPDATE", 42, false)
        assert(not search.shown and not GameTooltip.shown and not tracker.rows["section:recipes"],
            "a released recipe heading kept its button or tooltip")
        trackedRecipes[1], trackedRecrafts[1] = 42, 42
        RecipeEvent("TRACKED_RECIPE_UPDATE", 42, true)
        assert(tracker.rows["section:recipes"].recipeSearch == search and search.shown)
        assert(recipeReads == startRecipeReads + 4, "auction and addon events unnecessarily rescanned recipes")
        -- A quest heading that takes the first place from Professions does not take its search button along.
        local watches, config = C_QuestLog.GetNumQuestWatches, tracker.config
        C_QuestLog.GetNumQuestWatches = function() return 0 end
        config.showScenario, config.showWorldQuests, config.showAchievements = false, false, false
        tracker:Refresh()
        assert(tracker.previousFlat[1].key == "section:recipes" and search.shown)
        AuctionHouseFrame:Hide()
        RecipeEvent("AUCTION_HOUSE_CLOSED")
        C_QuestLog.GetNumQuestWatches = watches
        RecipeEvent("QUEST_WATCH_LIST_CHANGED")
        local flat = tracker.previousFlat
        assert(flat[1].kind == "section" and flat[1].group ~= "recipes")
        for _ = 1, 3 do
            for key, row in pairs(tracker.rows) do
                assert(not row.recipeSearch or not row.recipeSearch.shown, "a recipe search shows on " .. key)
            end
            RecipeEvent("BAG_UPDATE_DELAYED")
            assert(tracker.previousFlat == flat, "an unchanged tracker was laid out again")
        end
        config.showScenario, config.showWorldQuests, config.showAchievements = true, true, true
        Auctionator, AuctionHouseFrame = oldAuctionator, oldAuctionHouse
        RecipeEvent("AUCTION_HOUSE_CLOSED")
        tracker.config.compactQuestRows = compact
        tracker:Refresh()
        recipe, recraft = tracker.rows["entry:recipes:42"], tracker.rows["entry:recipes:-42"]
        material = tracker.rows["line:recipes:42:1"]
    end
    local collected, positions, questReads = tracker.sources.recipes[1], setPoints, questUpdates
    local reads, queued = recipeReads, #scheduled
    for _ = 1, 5 do tracker.context.events.BAG_UPDATE_DELAYED(tracker, "BAG_UPDATE_DELAYED") end
    assert(#scheduled == queued + 1, "bag bursts must share one recipe flush")
    Drain()
    assert(recipeReads == reads + 2 and questUpdates == questReads and setPoints == positions
        and tracker.sources.recipes[1] == collected, "unchanged recipes rescanned quests, allocated entries or relaid out")
    recipeInventory = 5
    RecipeEvent("BAG_UPDATE_DELAYED")
    assert(material.text.text == "5/5 Glimmering Gemdust"
        and material.text.textColor[1] == tracker.completeRGB[1], "material count/completion did not update")
    local opened, inspected, loaded, stopped, learned = nil, nil, 0, nil, false
    ProfessionsFrame_LoadUI = function() loaded = loaded + 1 end
    Professions = { InspectRecipe = function(id) inspected = id end }
    C_TradeSkillUI.IsRecipeProfessionLearned = function() return learned end
    C_TradeSkillUI.OpenRecipe = function(id) opened = id end
    C_TradeSkillUI.SetRecipeTracked = function(id, tracked, isRecraft) stopped = { id, tracked, isRecraft } end
    recipe.OnClick(recipe, "LeftButton")
    assert(inspected == 42 and loaded == 1 and not opened, "customer-order recipe must open native inspection")
    learned = true
    material.OnClick(material, "LeftButton")
    assert(opened == 42 and loaded == 2, "learned recipe did not open from its material row")
    combatLocked, opened = true, nil
    recipe.OnClick(recipe, "LeftButton")
    combatLocked = false
    assert(not opened and loaded == 2, "recipe click opened a protected panel in combat")
    recraft.OnClick(recraft, "LeftButton")
    assert(not opened and loaded == 2, "recraft row opened an ordinary recipe")
    recipe.OnClick(recipe, "RightButton")
    assert(lastMenu.buttons["View Recipe"] and lastMenu.buttons["Untrack Recipe"]
        and not lastMenu.buttons["View in Quest Log"], "recipe context menu used quest actions")
    lastMenu.buttons["View Recipe"]()
    assert(opened == 42, "recipe context action failed")
    lastMenu.buttons["Untrack Recipe"]()
    assert(stopped[1] == 42 and stopped[2] == false and stopped[3] == false, "menu did not untrack ordinary recipe")
    shiftDown = true
    recraft.OnClick(recraft, "LeftButton")
    shiftDown = false
    assert(stopped[1] == 42 and stopped[2] == false and stopped[3] == true, "Shift-click did not untrack recraft independently")
    local oldModified = IsModifiedClick
    IsModifiedClick = function(binding) return binding == "RECIPEWATCHTOGGLE" end
    recipe.OnClick(recipe, "LeftButton")
    IsModifiedClick = oldModified
    assert(stopped[3] == false, "rebound recipe watch modifier was ignored")
    local requests = 0
    C_Item.RequestLoadItemDataByID = function(id) assert(id == 1234) requests = requests + 1 end
    recipeName = nil
    RecipeEvent("BAG_UPDATE_DELAYED")
    assert(requests == 1 and not tracker.rows["line:recipes:42:1"], "uncached material was not requested once")
    RecipeEvent("ITEM_DATA_LOAD_RESULT", 1234, false)
    assert(requests == 1 and not tracker.flushJob.pending, "failed item loads created an unbounded retry")
    RecipeEvent("BAG_UPDATE_DELAYED")
    assert(requests == 2, "a later inventory event could not retry a failed material load")
    RecipeEvent("ITEM_DATA_LOAD_RESULT", 1234, false)
    recipeName = "Glimmering Gemdust"
    RecipeEvent("ITEM_DATA_LOAD_RESULT", 1234, true)
    local loadedMaterial = tracker.rows["line:recipes:42:1"]
    assert(loadedMaterial and loadedMaterial.text.text == "5/5 Glimmering Gemdust",
        "successful item loads from another requester were ignored after a failure")
    local slot = recipeSchematic.reagentSlotSchematics[1]
    slot.reagents[2] = { itemID = 1235 }
    RecipeEvent("BAG_UPDATE_DELAYED")
    assert(tracker.rows["line:recipes:42:1"].text.text == "10/5 Glimmering Gemdust", "reagent quality tiers were not combined")
    slot.reagents[2] = nil
    slot.reagents[1] = { currencyID = 77 }
    local oldCurrency = C_CurrencyInfo
    C_CurrencyInfo = { GetCurrencyInfo = function() return { name = "Artisan's Acuity", quantity = 2 } end }
    RecipeEvent("CURRENCY_DISPLAY_UPDATE")
    assert(tracker.rows["line:recipes:42:1"].text.text == "2/5 Artisan's Acuity", "currency reagent did not refresh")
    C_CurrencyInfo = oldCurrency
    slot.reagents[1] = ingredient
    recipeInventory = secret
    RecipeEvent("BAG_UPDATE_DELAYED")
    assert(tracker.rows["line:recipes:42:1"].text.text == "?/5 Glimmering Gemdust", "secret reagent quantity was compared or formatted")
    recipeInventory = 5
    slot.variableQuantities = { { quantity = 2 }, { quantity = 7 } }
    RecipeEvent("BAG_UPDATE_DELAYED")
    assert(tracker.rows["line:recipes:42:1"].text.text == "2-7 Glimmering Gemdust", "variable reagent range was lost")
    slot.variableQuantities = {}
    recipeSchematic.reagentSlotSchematics[2] = { required = true, reagentType = Enum.CraftingReagentType.Modifying,
        quantityRequired = 2, reagents = { ingredient }, slotInfo = { slotText = "Spark" }, variableQuantities = {} }
    recipeSchematic.reagentSlotSchematics[3] = { required = false, reagentType = Enum.CraftingReagentType.Basic,
        quantityRequired = 1, reagents = { ingredient }, variableQuantities = {} }
    RecipeEvent("BAG_UPDATE_DELAYED")
    assert(tracker.rows["line:recipes:42:1"].text.text == "5/2 Spark"
        and tracker.rows["line:recipes:42:2"].text.text == "5/5 Glimmering Gemdust"
        and not tracker.rows["line:recipes:42:3"], "required/optional slot filtering or native order is incorrect")
    recipeSchematic.reagentSlotSchematics[4] = { required = true, reagentType = Enum.CraftingReagentType.Modifying,
        quantityRequired = 3, reagents = { ingredient }, slotInfo = { slotText = "Seal" }, variableQuantities = {} }
    RecipeEvent("BAG_UPDATE_DELAYED")
    assert(tracker.rows["line:recipes:42:1"].text.text == "5/3 Seal"
        and tracker.rows["line:recipes:42:2"].text.text == "5/2 Spark", "multiple modifying slots differ from native order")
    recipeSchematic.reagentSlotSchematics[4] = nil
    recipeSchematic.reagentSlotSchematics[2], recipeSchematic.reagentSlotSchematics[3] = nil, nil
    recipeName = nil
    RecipeEvent("BAG_UPDATE_DELAYED")
    local requestsBeforePause = requests
    tracker.config.hideInRaid = true
    insideRaid, instanceKind = true, "raid"
    tracker:Refresh()
    assert(not tracker.context.events.TRACKED_RECIPE_UPDATE and not tracker.context.events.BAG_UPDATE_DELAYED
        and not tracker.context.events.CURRENCY_DISPLAY_UPDATE and not tracker.context.events.ITEM_DATA_LOAD_RESULT,
        "raid pause left recipe work events running")
    trackedRecrafts[1] = nil
    insideRaid, instanceKind, tracker.config.hideInRaid = false, nil, false
    tracker.context.events.ZONE_CHANGED_NEW_AREA(tracker, "ZONE_CHANGED_NEW_AREA")
    Drain()
    assert(tracker.context.events.TRACKED_RECIPE_UPDATE and tracker.rows["entry:recipes:42"]
        and not tracker.rows["entry:recipes:-42"], "resume did not refresh tracked recipes")
    assert(requests == requestsBeforePause + 1, "a load event lost during raid suspension prevented material recovery")
    recipeName = "Glimmering Gemdust"
    RecipeEvent("ITEM_DATA_LOAD_RESULT", 1234, true)
    trackedRecipes[1] = nil
    RecipeEvent("TRACKED_RECIPE_UPDATE", 42, false)
    assert(not next(tracker.recipeItemsPending), "removed recipes retained obsolete item requests")
    trackedRecipes[1] = 43
    RecipeEvent("TRACKED_RECIPE_UPDATE", 43, true)
    local reused = assert(tracker.rows["entry:recipes:43"])
    assert(reused.recipeID == 43 and not reused.questID, "reused quest row retained quest actions")
    tracker:Disable()
    tracker:Enable()
    Drain()
    assert(tracker.rows["entry:recipes:43"], "already tracked recipe did not return when the tracker enabled")
    trackedRecipes[1] = secret
    RecipeEvent("TRACKED_RECIPE_UPDATE")
    assert(tracker.sources.recipes.count == 0, "secret recipe ID was used as a key")
    trackedRecipes[1] = nil
    tracker.context.events.QUEST_LOG_UPDATE(tracker, "QUEST_LOG_UPDATE")
    Drain()
    for _, row in pairs(tracker.rows) do
        if row.group ~= "recipes" then assert(not row.recipeID and row.isRecraft == nil, "pooled recipe action leaked") end
    end
else
    assert(recipeReads == 0 and not tracker.context.events.TRACKED_RECIPE_UPDATE
        and not tracker.context.events.BAG_UPDATE_DELAYED, "Retail recipe path leaked into Forever")
end
tracker:Disable()
Drain()
for _, child in ipairs(nativeTrackerChildren) do tracker.context:RestoreProperty(child, "SetScale") end
for _, child in ipairs(nativeTrackerChildren) do
    assert(child:GetScale() == 1, "disabling the MSUF tracker must restore Blizzard's original scales")
end
assert(ObjectiveTrackerFrame:GetScale() == 1 and ObjectiveTrackerFrame:GetParent() == UIParent,
    "disabling the MSUF tracker must leave Blizzard's tracker in place")
for _, frame in ipairs(frames) do assert(frame.OnUpdate == nil, "HUD registered an OnUpdate") end
print("Suite HUD: owned frames, full objectives, clicks, timers, collapse, row reuse and movers passed: " .. flavor)
