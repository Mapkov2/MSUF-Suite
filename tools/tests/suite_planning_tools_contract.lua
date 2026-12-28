local root = arg[1] or "."
local checks = 0
local function equal(actual, expected, label)
    checks = checks + 1
    assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local secret = setmetatable({}, { __tostring = function() error("secret string") end })
local function Fixture()
    local state = { combat = false, time = 1000, guid = "player-a", name = "Alice", realm = "Realm", reset = 900, region = "EU",
        instance = 100, kind = "party", roles = { false, false, true }, roleWrites = 0, requests = 0, notifications = 0,
        characters = {}, config = {}, equipment = 1, build = 7, loot = 8 }
    local NS = { RootDB = {}, DB = {}, Client = { isForever = false } }
    NS.InCombat = function() return state.combat end
    assert(loadfile(root .. "/MSUF_Suite/Core/InventoryRules.lua"))("MSUF_Suite", NS)
    local S = { instances = {} }
    S.Public = function(v) return v ~= secret end
    S.PublicText = function(v) if v ~= secret and type(v) == "string" and v ~= "" then return v end end
    S.Finite = function(v) return v ~= secret and type(v) == "number" and v == v and v > -math.huge and v < math.huge end
    S.Text = function(v) return v end
    S.Print = function(v) state.printed = v end
    S.ClockText = function(v) return tostring(v) end
    S.CharacterData = function(key)
        state.characters[state.guid] = state.characters[state.guid] or {}
        local data = state.characters[state.guid]
        data[key] = data[key] or {}
        return data[key]
    end
    S.Config = function(key) return state.config[key] or {} end
    S.SetMany = function(key, values)
        if state.combat then return false end
        local c = S.Config(key)
        for k, v in pairs(values) do c[k] = v end
        state.config[key] = c
        return true
    end
    S.Notifications = { Push = function() state.notifications = state.notifications + 1 end }
    S.ToolListWindow = { Refresh = function() end, RefreshFonts = function() end, Close = function() state.closed = true end,
        IsEditing = function() return false end,
        Open = function(_, spec) state.window = spec return {} end,
        Edit = function(_, spec) state.editor = spec end }
    S.LoadoutSnapshot = function()
        return state.build, "Build " .. state.build, state.loot, "Loot " .. state.loot, state.spec, state.specName, state.lootPreference
    end
    S.ReadInfoSource = function() return .75 end
    S.PlanningReadiness = function() return {} end
    S.Raid = { AttemptProgress = function() end }
    S.Open = function(id) state.opened = id end
    S.InstanceKind = function() return state.kind end
    S.ContextMenu = function(_, callback)
        state.menu = {}
        callback(nil, { CreateTitle = function() end,
            CreateButton = function(_, _, action) state.menu[#state.menu + 1] = action end })
    end
    S.Install = function(id, m) S.instances[id] = m end
    _G.GetServerTime = function() return state.time end
    _G.GetTime = function() return state.time end
    _G.UnitGUID = function() return state.guid end
    _G.UnitName = function() return state.name, state.surname end
    _G.GetUnitName = function() return state.fullName or state.name end
    _G.UnitNameUnmodified = function() return state.unmodifiedName or state.name, state.unmodifiedSurname end
    _G.Constants = _G.Constants or {}
    Constants.CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " }
    _G.UnitClass = function() return "Warrior", "WARRIOR" end
    _G.GetRealmName = function() return state.realm end
    _G.GetCurrentRegionName = function() return state.region end
    _G.GetInstanceInfo = function() return "Dungeon", state.kind, 8, nil, nil, nil, nil, state.instance end
    _G.GetNumSavedInstances = function() return state.lockoutCount or 1 end
    _G.GetDifficultyInfo = function(id) return "Difficulty " .. id end
    _G.GetSavedInstanceInfo = function() return "Raid", 1, 3600, 16, true, false, 0, true, 20, nil, state.bosses, state.defeated end
    _G.GetSavedInstanceEncounterInfo = function(_, index) return "Boss " .. index, nil, index <= (state.defeated or 0) end
    _G.GetNumSavedWorldBosses = function() return 1 end
    _G.GetSavedWorldBossInfo = function() return "World Boss", 1, 7200 end
    _G.UnitLevel = function() return 80 end
    _G.GetAverageItemLevel = function() return 715, 712.44 end
    _G.GetMoney = function() return state.money or 1234567 end
    _G.GetRealZoneText = function() return "Dornogal" end
    _G.BreakUpLargeNumbers = function(value) return tostring(value) end
    _G.GOLD_AMOUNT_SYMBOL = "g"
    _G.RequestRaidInfo = function() state.requests = state.requests + 1 end
    _G.GetLFGRoles = function() return false, unpack(state.roles) end
    _G.SetLFGRoles = function(_, tank, healer, damage) state.roles = { tank, healer, damage } state.roleWrites = state.roleWrites + 1 end
    _G.UnitGetAvailableRoles = function() return false, true, true end
    _G.date = os.date
    _G.C_DateAndTime = { GetWeeklyResetStartTime = function() return state.reset end }
    _G.Enum = { WeeklyRewardChestThresholdType = { Raid = 1, Activities = 2, World = 3 } }
    _G.DifficultyUtil = { ID = { PrimaryRaidLFR = 17, PrimaryRaidNormal = 14,
        PrimaryRaidHeroic = 15, PrimaryRaidMythic = 16, DungeonHeroic = 2, DungeonMythic = 23 } }
    _G.C_WeeklyRewards = { GetActivities = function() return state.activities or { { type = 2, index = 1, progress = 2, threshold = 4 } } end,
        HasAvailableRewards = function() return state.reward or false end }
    _G.C_LFGList = { GetOwnedKeystoneActivityAndGroupAndLevel = function() return 1, 1, 10 end,
        GetActivityInfoTable = function() return { fullName = "Dungeon" } end,
        ApplyToGroup = function() error("protected application") end, AcceptInvite = function() error("protected invitation") end }
    _G.C_EquipmentSet = { GetEquipmentSetIDs = function() return { 1, 2 } end,
        GetEquipmentSetInfo = function(id) return "Set " .. id, nil, id, id == state.equipment end }
    _G.C_MythicPlus = { GetSeasonBestForMap = function() return state.best, state.overtime end,
        GetCurrentSeason = function() return 15 end, RequestMapInfo = function() state.mapRequests = (state.mapRequests or 0) + 1 end,
        GetRunHistory = function() return state.runs or {} end }
    _G.C_ChallengeMode = { GetMapTable = function() return { 1 } end, GetMapUIInfo = function() return "Dungeon" end,
        GetOverallDungeonScore = function() return 2450 end, GetDungeonScoreRarityColor = function() return nil end }
    local P = { NS = NS, Suite = S, GroupFinderFilters = { Eligible = function() return state.eligible end,
        Apply = function() state.applied = true return true end } }
    local names = { "PlanningTools", "PlanningHistory", "PlanningWeekly", "PlanningLoadouts", "PlanningLoot", "PlanningNotes", "PlanningLFG",
        "PlanningWindow", "PlanningWindowHistory", "PlanningWindowActions", "PlanningController" }
    for _, name in ipairs(names) do
        assert(loadfile(root .. "/MSUF_Suite_AdventurePlanner/" .. name .. ".lua"))("test", P)
        if name == "PlanningTools" then
            P.PlanningTools.Board = { Open = S.ToolListWindow.Open,
                Refresh = S.ToolListWindow.Refresh, Restyle = function() end, Close = S.ToolListWindow.Close }
        end
    end
    local Plan, owner = P.PlanningTools, S.instances.planningTools
    owner.active = true
    owner.config = { weekly = true, raidHistory = true, keepAttempts = 20, loadouts = true, entryNotes = true, preparation = true }
    owner.context = { callbacks = {}, Event = function(self, event, callback) self.callbacks[event] = callback end,
        RemoveEvent = function(self, event) self.callbacks[event] = nil end,
        After = function(self, delay, callback)
            state.scheduled = (state.scheduled or 0) + 1
            state.pending = callback
        end,
        Cancel = function() state.pending = nil end }
    function state.Event(event, ...)
        if event == "PLAYER_REGEN_DISABLED" then state.combat = true
        elseif event == "PLAYER_REGEN_ENABLED" then state.combat = false end
        local callback = owner.context.callbacks[event]
        if callback then callback(owner, event, ...) return true end
        return false
    end
    function state.Flush()
        local callback = state.pending
        state.pending = nil
        if callback then callback(owner) return true end
        return false
    end
    Plan.owner = owner
    return state, NS, S, Plan, owner, P
end

if arg[2] == "--fixture" then return Fixture end

local function ForeverNameChecks()
    local st, NS, _, Plan, owner = Fixture()
    NS.Client.isForever = true
    equal(Plan.Match("цЕЛЬ été", "Цель ÉTÉ"), true, "localized history match")
    _G.Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = "-" } }
    _G.GetRealmName = function() error("Forever planner must not read the realm") end
    local savedLockouts = { { name = "Saved Raid", expires = st.time + 600, difficulty = 16 } }
    local characters = {
        [st.guid] = { name = "Alice - Internal Realm", character = "Alice", realm = "Internal Realm",
            lockouts = savedLockouts, money = 12, at = st.time },
        ["offline"] = { name = "Bob - Another Realm", realm = "Another Realm", money = 20, at = st.time },
    }
    Plan.Account().characters = characters
    local rows = Plan.Weekly.Rows(false)
    equal(rows[1].label, "Alice", "old snapshot shows the known name")
    equal(rows[2].label, "Bob", "older snapshots without a character field drop the realm")
    equal(characters[st.guid].name, "Alice - Internal Realm", "reading does not rewrite saved snapshots")

    owner:Enable()
    st.Flush()
    equal(characters[st.guid].name, "Alice", "first name is visible while surname is pending")
    st.surname = "Ash"
    st.Event("UNIT_NAME_UPDATE", "target")
    equal(st.Flush(), false, "other units' name events do not schedule a capture")
    equal(st.Event("UNIT_NAME_UPDATE", "player"), true, "late player name queues a refresh")
    st.Flush()
    equal(characters[st.guid].name, "Alice Ash", "late surname relabels the same character")
    equal(characters[st.guid].lockouts, savedLockouts, "relabeling preserves existing lockouts")
    equal(characters[st.guid].realm, nil, "Forever snapshots have no realm label")
    st.surname = secret
    Plan.Weekly.Capture()
    equal(characters[st.guid].name, "Alice Ash", "restricted surname does not overwrite a known name")
    _G.UNKNOWNOBJECT = "Unknown"
    st.name, st.surname = UNKNOWNOBJECT, nil
    equal(Plan.Weekly.Capture(), false, "placeholder identity does not overwrite an existing snapshot")
    equal(characters[st.guid].name, "Alice Ash", "known name survives the placeholder")

    st.guid, st.name, st.surname, st.money = "player-b", "Alice-Oak", nil, 54
    Plan.Weekly.Capture()
    equal(characters["player-b"].name, "Alice Oak", "combined name splits on the native separator")
    equal(characters["player-b"].money, 54, "shared first name retains independent vitals")
    equal(characters["player-a"].name, "Alice Ash", "shared first name retains independent saved name")
    st.surname = "Oak"
    Plan.Weekly.Capture()
    equal(characters["player-b"].name, "Alice Oak", "surname is not duplicated if the name is already combined")
    st.guid, st.name, st.surname, st.unmodifiedSurname = "player-c", "Alice", "", "Birch"
    Plan.Weekly.Capture()
    equal(characters["player-c"].name, "Alice Birch", "unmodified name can supply the surname")
    st.name, st.unmodifiedName = "Alyssa", "Alice"
    Plan.Weekly.Capture()
    equal(characters["player-c"].name, "Alyssa", "a new first name cannot inherit the old surname")
    st.guid, st.name, st.unmodifiedName, st.unmodifiedSurname = "player-d", "Alice", nil, nil
    st.fullName = "Alice-Cedar"
    Plan.Weekly.Capture()
    equal(characters["player-d"].name, "Alice Cedar", "the native display name fills an absent surname")
    st.guid, st.fullName = "player-e", "Bella-Cedar"
    Plan.Weekly.Capture()
    equal(characters["player-e"].name, "Alice", "the native display name must match the known first name")
    st.surname = "Alice"
    Plan.Weekly.Capture()
    equal(characters["player-e"].name, "Alice Alice", "the same first name and surname are valid")
    st.Event("PLAYER_REGEN_DISABLED")
    equal(st.Event("UNIT_NAME_UPDATE", "player"), false, "the name event is suspended in combat")
    equal(characters["offline"].name, "Bob - Another Realm", "unvisited character remains stored")
end

local function WeeklyChecks()
    local st, NS, S, Plan, owner = Fixture()
    equal(Plan.Weekly.Capture(), true, "weekly capture")
    local row = Plan.Weekly.Rows()[1]
    equal(row.checked, true, "same reset fresh")
    equal(row.label, "Alice - Realm", "Retail retains the name and realm label")
    equal(row.detail:find("waiting for the server", 1, true) ~= nil, true, "lockout pending honest")
    Plan.Weekly.lockoutsReady = true
    Plan.Weekly.Capture()
    equal(Plan.Weekly.Rows()[1].detail:find("Raid (difficulty 16)", 1, true) ~= nil, true, "lockout captured")
    local known = NS.RootDB.suitePlanning.characters[st.guid].lockouts[1]
    Plan.Weekly.Request()
    Plan.Weekly.Capture()
    local pending = NS.RootDB.suitePlanning.characters[st.guid].lockouts
    equal(pending and pending[1] and pending[1].name, known.name, "pending request preserves known lockout")
    equal(pending and pending[1] and pending[1].expires, known.expires, "pending request preserves lockout expiry")
    st.lockoutCount, Plan.Weekly.lockoutsReady = 0, true
    Plan.Weekly.Capture()
    equal(#NS.RootDB.suitePlanning.characters[st.guid].lockouts, 0, "authoritative empty reply clears old lockouts")
    st.lockoutCount = nil
    st.reset = 1900
    equal(Plan.Weekly.Rows()[1].checked, false, "new reset stale")
    st.activities = secret
    Plan.Weekly.Capture()
    equal(NS.RootDB.suitePlanning.characters[st.guid].vault, nil, "secret vault unavailable")
    st.activities = { { type = 1, index = 1, progress = secret, threshold = 1 } }
    Plan.Weekly.Capture()
    equal(#NS.RootDB.suitePlanning.characters[st.guid].vault, 0, "secret progress skipped")
    for i = 1, 205 do st.guid = "p" .. i st.time = st.time + 1 Plan.Weekly.Capture() end
    equal(#Plan.Weekly.Rows(), 200, "all-character snapshot bound")
    st.combat = true
    equal(Plan.Weekly.Capture(), false, "combat snapshot blocked")
    st.combat = false owner.active = false
    equal(Plan.Weekly.Capture(), false, "disabled snapshot blocked")
    owner.active = true NS.Client.isForever = true st.activities = secret
    Plan.Weekly.Capture()
    equal(NS.RootDB.suitePlanning.characters[st.guid].vault, nil, "Forever has no vault")
end

-- A snapshot keeps the reset of the region it was taken in, and regions reset
-- their week at different times: another region's characters are not judged
-- (and marked "past") against this region's reset.
local function RegionChecks()
    local st, NS, S, Plan = Fixture()
    equal(Plan.Weekly.Capture(), true, "weekly capture")
    local characters = NS.RootDB.suitePlanning.characters
    equal(characters[st.guid].region, "EU", "snapshot records its region")
    characters["us-guid"] = { name = "Bob - Realm", at = st.time, reset = st.reset - 3600, region = "US" }
    characters["old-guid"] = { name = "Old - Realm", at = st.time, reset = st.reset }
    local labels = {}
    for _, row in ipairs(Plan.Weekly.Rows()) do labels[row.label] = row.checked end
    equal(labels["Bob - Realm"], nil, "another region's character stays out of the list")
    equal(labels["Alice - Realm"], true, "this region's character is listed")
    equal(labels["Old - Realm"], true, "a snapshot from before regions were recorded stays listed")
end

local function SnapshotChecks()
    local st, NS, S, Plan = Fixture()
    equal(Plan.Weekly.Capture(), true, "weekly capture")
    local entry = NS.RootDB.suitePlanning.characters[st.guid]
    equal(entry.level, 80, "character level captured")
    equal(entry.ilvl, 712.4, "equipped item level rounded to a tenth")
    equal(entry.money, 1234567, "gold captured")
    equal(entry.zone, "Dornogal", "location captured")
    equal(entry.dungeons, nil, "season bests wait for the Mythic+ map data")
    equal(entry.worldBosses, nil, "world bosses wait for the raid info reply")
    st.best, st.overtime = { level = 10, dungeonScore = 200 }, { level = 12, dungeonScore = 210 }
    st.runs = { { mapChallengeModeID = 1, level = 9, completed = true }, { mapChallengeModeID = 1, level = 14, completed = false },
        secret, { mapChallengeModeID = secret, level = 3 } }
    Plan.Weekly.seasonReady = true
    Plan.Weekly.Capture()
    entry = NS.RootDB.suitePlanning.characters[st.guid]
    equal(entry.season, 15, "season recorded with its bests")
    equal(entry.rating, 2450, "rating captured")
    equal(entry.dungeons[1].level, 12, "the better-scored season best wins")
    equal(entry.dungeons[1].timed, false, "an overtime best is marked")
    equal(#entry.runs, 2, "this week's readable runs captured, secrets skipped")
    equal(entry.runs[1].level, 14, "runs sorted highest first")
    Plan.Weekly.Request()
    Plan.Weekly.Capture()
    equal(NS.RootDB.suitePlanning.characters[st.guid].dungeons[1].level, 12, "a pending map request keeps known bests")
    equal(st.mapRequests, 1, "the refresh asks for Mythic+ map data")
    st.money = secret
    Plan.Weekly.Vitals()
    equal(NS.RootDB.suitePlanning.characters[st.guid].money, 1234567, "unreadable gold keeps the last value")
    st.money = 99
    equal(Plan.Weekly.Vitals(), true, "vitals refresh the current snapshot")
    equal(NS.RootDB.suitePlanning.characters[st.guid].money, 99, "vitals update gold")
    st.money = nil
    st.bosses, st.defeated = 3, 2
    Plan.Weekly.lockoutsReady = true
    Plan.Weekly.Capture()
    entry = NS.RootDB.suitePlanning.characters[st.guid]
    equal(#entry.worldBosses, 1, "world bosses captured")
    equal(#entry.lockouts[1].encounters, 3, "every boss of a lockout captured")
    equal(entry.lockouts[1].encounters[3].killed, false, "alive bosses stay marked")
end

local function KeystoneChecks()
    local st, NS, S, Plan, owner = Fixture()
    Plan.Weekly.Capture()
    local entry = NS.RootDB.suitePlanning.characters[st.guid]
    owner:Enable()
    st.Flush()
    entry = NS.RootDB.suitePlanning.characters[st.guid]
    local currentLevel, timewalking = 14, false
    C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel = function(alternate)
        if timewalking and not alternate then return nil end
        return 7, 1, currentLevel
    end
    C_LFGList.GetActivityInfoTable = function() return { fullName = "Another dungeon" } end
    local vault = entry.vault
    C_WeeklyRewards.GetActivities = function() error("key-only refresh must not reread vault") end
    owner.context.callbacks.BAG_UPDATE_DELAYED(owner, "BAG_UPDATE_DELAYED")
    st.Flush()
    entry = NS.RootDB.suitePlanning.characters[st.guid]
    equal(entry.key.name, "Another dungeon", "bag change refreshes owned key name")
    equal(entry.key.level, 14, "bag change refreshes owned key level")
    equal(entry.vault, vault, "bag refresh preserves weekly snapshot")
    local stable, before = entry.key, Plan.generation
    owner.context.callbacks.BAG_UPDATE_DELAYED(owner, "BAG_UPDATE_DELAYED")
    st.Flush()
    equal(entry.key, stable, "unchanged bag event keeps key table")
    equal(Plan.generation, before, "unchanged bag event does not invalidate planner")
    local info = C_LFGList.GetActivityInfoTable
    C_LFGList.GetActivityInfoTable = function() return nil end
    owner.context.callbacks.BAG_UPDATE_DELAYED(owner, "BAG_UPDATE_DELAYED")
    st.Flush()
    equal(entry.key, stable, "pending activity name preserves saved key")
    equal(entry.keyPending, true, "pending name is marked unknown rather than authoritative")
    C_LFGList.GetActivityInfoTable = info
    timewalking, currentLevel = true, 9
    owner.context.callbacks.BAG_UPDATE_DELAYED(owner, "BAG_UPDATE_DELAYED")
    st.Flush()
    equal(entry.key.level, 9, "timewalking key is captured")
    equal(entry.keyPending, nil, "readable key clears pending state")
    C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel = function() return nil end
    owner.context.callbacks.BAG_UPDATE_DELAYED(owner, "BAG_UPDATE_DELAYED")
    st.Flush()
    equal(entry.key, nil, "a removed key clears the character key")
    st.combat = true
    equal(Plan.Weekly.UpdateKeystone(), false, "combat key writes refused")
end

local function LoadoutChecks()
    local st, NS, S, Plan, owner = Fixture()
    equal(Plan.Loadouts.Save(), true, "context loadout saved")
    Plan.Loadouts.Check()
    equal(st.notifications, 0, "matching loadout silent")
    st.build = 9
    Plan.Loadouts.Check() Plan.Loadouts.Check()
    equal(st.notifications, 1, "mismatch deduplicated")
    st.build = 7 Plan.Loadouts.Check() st.equipment = 2 Plan.Loadouts.Check()
    equal(st.notifications, 2, "equipment mismatch")
    st.instance = 200 Plan.Loadouts.Check()
    equal(st.notifications, 2, "another instance no expectation")
    st.guid = "other"
    equal(#Plan.Loadouts.Rows(), 0, "character loadouts isolated")
    st.combat = true
    equal(Plan.Loadouts.Save(), false, "combat save blocked")
    st.combat = false owner.active = false
    equal(Plan.Loadouts.Save(), false, "disabled save blocked")
    owner.active = true NS.Client.isForever = true
    equal(Plan.Loadouts.Current(), nil, "Forever no retail talents")
end

local function HistoryChecks()
    local st, NS, S, Plan, owner = Fixture()
    for i = 1, 25 do Plan.History.Attempt(1, "Boss", 16, 0, i, { remaining = 10 }) end
    equal(#Plan.Bucket("attempts"), 20, "writer bounds the stored attempts")
    equal(#Plan.History.Attempts(""), 20, "attempt bound")
    equal(Plan.History.Attempts("")[1].attempt.duration, 25, "chronology latest first")
    Plan.History.Attempt(secret, "Bad", 16, 0, 20)
    equal(#Plan.History.Attempts(""), 20, "secret outcome rejected")
    owner.active = false Plan.History.Attempt(1, "Disabled", 16, 0, 50)
    equal(Plan.History.Attempts("")[1].label, "Boss", "disabled history silent")
    owner.active = true
    equal(Plan.History.SaveGoal(1, "Dungeon", 15), true, "goal saved")
    equal(Plan.History.Goals("")[1].checked, false, "no season best yet")
    st.best = { level = 16 }
    equal(Plan.History.Goals("")[1].checked, true, "native timed best")
    equal(Plan.History.SaveGoal(1, "Dungeon", 2.5), false, "fractional goal rejected")
end

local function ArchiveChecks(forever)
    local st, NS, _, Plan, owner = Fixture()
    NS.Client.isForever = forever
    local saved = Plan.Bucket("attempts")
    for i = 1, 25 do
        saved[i] = { id = 26 - i, at = st.time, name = i == 25 and "Oldest" or "Boss", success = 0, remaining = i }
    end
    local oldest = saved[25]
    Plan.Window.tab = "raid"
    owner.config.keepAttempts = 100
    equal(#Plan.Window.Rows(), 25, "all saved attempts in range")
    owner.config.keepAttempts = 20
    local rows = Plan.Window.Rows()
    equal(#rows, 20, "lower limit applies without recording another pull")
    equal(rows[1].key, "25", "most recent attempt stays first")
    equal(rows[20].key, "6", "the archive keeps the newest attempts in view")
    equal(rows[20].attempt.remaining, 20, "saved progress stays with the attempt")
    equal(#Plan.History.Attempts("Oldest"), 0, "search respects the archive limit")
    owner.config.raidHistory = false
    equal(#Plan.Window.Rows(), 0, "archive off hides every attempt")
    owner.config.raidHistory = true
    equal(#Plan.Window.Rows(), 20, "archive on restores the configured limit")
    equal(#saved, 25, "a slider change must not trim character data")
    owner.config.keepAttempts = 100
    equal(Plan.Window.Rows()[25].attempt, oldest, "raising the limit reveals the same saved attempt")
    for i = 26, 201 do saved[i] = { id = -i, at = st.time, name = "Older", success = 0 } end
    owner.config.keepAttempts = nil
    equal(#Plan.History.Attempts(""), 100, "missing limit uses the catalog default")
    owner.config.keepAttempts = 250
    equal(#Plan.History.Attempts(""), 200, "legacy oversized archive respects the hard cap")
end

local function WorkspaceChecks()
    local st, NS, S, Plan, owner = Fixture()
    st.config.groupFinderTools = { difficulty = 5, minimumRating = 2000, activities = "1,2", needsRole = true, hasTank = true, hasHealer = false }
    st.config.groupFinderDoubleClick = { note = "Hello" }
    S.instances.groupFinderTools = { active = true, config = { filters = true },
        CanApplyFilters = function() return st.eligible end, ApplyFilters = function() st.applied = true return true end }
    equal(Plan.LFG.Save("Push"), true, "workspace save")
    equal(Plan.LFG.Save("Push"), false, "duplicate name rejected")
    equal(Plan.LFG.Apply("Push"), false, "inactive native search rejects")
    equal(st.roleWrites, 0, "no side effects before eligibility")
    st.eligible = true
    equal(Plan.LFG.Apply("Push"), true, "explicit apply")
    equal(st.roleWrites, 1, "one manual role update")
    equal(st.applied, true, "existing filter engine used")
    st.combat = true
    equal(Plan.LFG.Apply("Push"), false, "combat apply denied")
    equal(st.roleWrites, 1, "no combat native writes")
    st.combat = false NS.Client.isForever = true
    equal(Plan.LFG.Save("Forever"), false, "Forever workspace disabled")
end

local function NotesAndWindowChecks()
    local st, NS, S, Plan, owner = Fixture()
    equal(Plan.Notes.Save("100", "Dungeon", "[ ] Flask\n[x] Food\nStrategy", 100), true, "note saved")
    equal(Plan.Notes.Toggle("100", 1), true, "manual task tick")
    equal(Plan.Notes.Rows()[1].note.text, "[x] Flask\n[x] Food\nStrategy", "line preservation")
    equal(Plan.Notes.Toggle("100", 3), false, "plain note not toggled")
    local searchable = Plan.Notes.Rows()[1].search:lower()
    equal(searchable:find("dungeon", 1, true) ~= nil, true, "the note title is searchable")
    equal(searchable:find("flask", 1, true) ~= nil, true, "the note text is searchable")
    Plan.Notes.Entry() Plan.Notes.Entry()
    equal(st.notifications, 1, "entry cue once")
    st.instance = 200
    equal(#Plan.Notes.Rows(true), 0, "context notes filter")
    equal(Plan.Window.Open("notes"), true, "normal window reachable")
    equal(#st.window.tabs, 7, "loot goals and existing tabs are reachable; Mythic+ goals stay hidden")
    st.window.selectTab(owner, "raid")
    equal(st.window.currentTab(), "raid", "tab change")
    equal(#st.window.actions, 1, "tab actions installed")
    st.combat = true
    equal(Plan.Notes.Toggle("100", 1), false, "combat checklist blocked")
    equal(Plan.Window.Open(), false, "combat window blocked")
    st.combat = false
    owner:Enable()
    equal(st.requests, 1, "single raid info request at enable")
    st.pending(owner)
    Plan.History.Attempt(9, "Saved boss", 16, 0, 30)
    local saved = Plan.History.Attempts("")[1].attempt
    equal(saved.duration, 30, "saved archive duration retained")
    equal(saved.remaining, nil, "no fabricated archive HP")
    equal(owner.context.callbacks.ENCOUNTER_START, nil, "planner registers no encounter-start work")
    equal(owner.context.callbacks.ENCOUNTER_END, nil, "planner registers no encounter-end work")
    st.Event("PLAYER_REGEN_DISABLED")
    st.Event("ENCOUNTER_START", 9, "Boss", 16)
    st.time = st.time + 30
    st.Event("ENCOUNTER_END", 9, "Boss", 16, 20, 0)
    st.Event("PLAYER_REGEN_ENABLED")
    st.Flush()
    equal(#Plan.History.Attempts(""), 1, "combat adds no automatic archive entry")
    equal(Plan.History.Attempts("")[1].attempt, saved, "legacy archive survives combat suspension")
    owner:Disable()
    equal(Plan.owner, nil, "owner released")
    equal(st.closed, true, "owned window closed")
end

local function StaleEditorChecks()
    local st, NS, S, Plan = Fixture()
    Plan.Notes.Save("100", "Dungeon", "Old", 100)
    Plan.Window.Remove("notes", Plan.Notes.Rows()[1])
    equal(st.editor.valid(), true, "current deletion permitted")
    Plan.Notes.Save("100", "Dungeon", "New", 100)
    equal(st.editor.valid(), false, "replacement prevents stale deletion")
    Plan.Window.Remove("notes", Plan.Notes.Rows()[1])
    Plan.Bucket("notes")["100"].text = "Changed checklist"
    equal(st.editor.valid(), false, "in-place edit prevents stale deletion")
    Plan.History.SaveGoal(1, "Dungeon", 10)
    Plan.Window.GoalActions()[2].run(nil, Plan.History.Goals("")[1])
    equal(st.editor.valid(), true, "current goal editor permitted")
    Plan.History.SaveGoal(1, "Dungeon", 15)
    equal(st.editor.valid(), false, "replacement prevents stale goal edit")
    Plan.Window.AddGoal(nil, nil, { actions = {} })
    local editor = st.editor
    NS.DB = {}
    st.menu[1]()
    equal(st.editor, editor, "old profile goal menu cannot open editor")
end

local function CorrectionChecks()
    local st, NS, S, Plan = Fixture()
    st.build, st.spec, st.specName, st.lootPreference = 0, 1, "Arms", 0
    equal(Plan.Loadouts.Save(), true, "starter config saved with its specialization")
    st.spec, st.specName, st.lootPreference, st.equipment = 2, "Fury", st.loot, 2
    local issues = S.PlanningLoadoutIssues()
    equal(#issues, 3, "spec, loot mode and set differences all visible")
    equal(issues[1], "Talents: Fury — Build 0 -> Arms — Build 0", "starter config IDs are distinct across specs")
    equal(issues[3], "Equipment: Set 2 -> Set 1", "equipment delta shows both sets")
    equal(Plan.Loadouts.Rows()[1].differences.talents, true, "different talents get a correction action")
    local setInfo = C_EquipmentSet.GetEquipmentSetInfo
    C_EquipmentSet.GetEquipmentSetInfo = function(id) return "Set " .. id, nil, id, true end
    C_EquipmentSet.GetEquipmentSetIDs = function() return { 2, 1 } end
    equal(#S.PlanningLoadoutIssues(), 2, "another matching set hid the saved equipment")
    C_EquipmentSet.GetEquipmentSetInfo = setInfo
    C_EquipmentSet.GetEquipmentSetIDs = function() return { 1, 2 } end
    local setIDs = C_EquipmentSet.GetEquipmentSetIDs
    C_EquipmentSet.GetEquipmentSetIDs = function() return secret end
    equal(#S.PlanningLoadoutIssues(), 2, "unknown equipment does not claim a mismatch")
    C_EquipmentSet.GetEquipmentSetIDs = setIDs
    S.CanOpenNativeWindow = function() return not st.gamepad end
    S.Dispatch = function(callback, ...) return callback(...) end
    S.Finish = function(callback, ...) return true, callback(...) end
    -- Blizzard's own button opens the window, which loads on demand: opened or switched by addon code, it would taint the
    -- talent and spellbook keys in combat.
    local native, usable = {}, true
    local talents = { TrySetTab = function() error("the planner chose a tab in Blizzard's talents window") end }
    function talents.IsShown() return talents.shown == true end
    function talents.IsInspecting() return talents.inspecting == true end
    talents.TalentsFrame = { IsShown = function() return talents.tab == 2 end }
    _G.PlayerSpellsFrame, S.PanelButton = nil, function(panel) return panel == "talents" and usable and native or nil end
    _G.PlayerSpellsFrame_LoadUI = function() error("the planner loaded the talents window") end
    _G.PlayerSpellsUtil = { OpenToClassTalentsTab = function() talents:TrySetTab(2) end }
    _G.ShowUIPanel = function() error("the planner opened the talents window") end
    _G.HideUIPanel = function(frame) frame.shown, frame.inspecting = false, nil end
    _G.KeybindFrames_InQuickKeybindMode = function() return false end
    _G.UnitPopup_OpenMenu = function(kind, context)
        equal(kind, "SELF", "native player menu")
        equal(context.unit, "player", "menu uses player context")
        st.opened = "loot"
    end
    _G.ToggleCharacter = function(tab, onlyShow)
        equal(tab, "PaperDollFrame", "gear opens native paper doll")
        equal(onlyShow, true, "already open paper doll stays open")
    end
    _G.PaperDollFrame = { IsVisible = function() return true end }
    _G.PaperDollFrame_SetSidebar = function(_, tab) st.opened = tab end
    equal(Plan.Loadouts.TalentsButton(), native, "the talents window is not loaded yet")
    equal(Plan.Loadouts.Open("talents"), false, "a click that opened nothing is no success")
    _G.PlayerSpellsFrame, talents.shown, talents.tab = talents, true, 3
    equal(Plan.Loadouts.TalentsButton(), native, "the spellbook tab still needs the click")
    equal(Plan.Loadouts.Open("talents"), false, "the spellbook tab is not the talents")
    talents.tab = 2
    equal(Plan.Loadouts.TalentsButton(), nil, "a second click would close the player's talents")
    equal(Plan.Loadouts.Open("talents"), true, "the player's talents show")
    talents.inspecting = true
    equal(Plan.Loadouts.Open("talents"), false, "somebody else's talents are no success")
    equal(Plan.Loadouts.TalentsButton(), native, "somebody else's talents still need the click")
    equal(talents.shown, false, "the click would only have closed somebody else's talents")
    usable, talents.shown, talents.inspecting = false, true, true
    equal(Plan.Loadouts.TalentsButton(), nil, "a disabled native button was offered")
    equal(talents.shown, true, "somebody else's talents closed although nothing can open instead")
    usable = true
    equal(Plan.Loadouts.Open("loot"), true, "loot native action")
    equal(st.opened, "loot", "loot menu only")
    equal(Plan.Loadouts.Open("gear"), true, "equipment native action")
    equal(st.opened, 3, "equipment manager selected")
    st.gamepad = true
    equal(Plan.Loadouts.Open("gear"), false, "cannot open protected panel from gamepad mode")
    st.combat, st.gamepad = true, false
    equal(Plan.Loadouts.Open("talents"), false, "no correction action in combat")
    equal(Plan.Loadouts.TalentsButton(), nil, "no native click in combat")
    equal(S.PlanningLoadoutIssues(), nil, "no combat stat reads")
    st.combat, NS.Client.isForever = false, true
    equal(Plan.Loadouts.Open("loot"), false, "no Retail correction on Forever")
end

local function LootChecks()
    local st, NS, _, Plan = Fixture()
    local link = "|cffa335ee|Hitem:4321:0:0|h[Testing Sword]|h|r"
    local entry = Plan.Loot.New("prefix " .. link .. " suffix", "  Raid  ")
    equal(entry.link, link, "save only the actual item hyperlink")
    equal(entry.source, "Raid", "manual source trimmed")
    equal(Plan.Loot.New("|Hspell:4321|h[Spell]|h"), nil, "non-item hyperlinks refused")
    equal(Plan.Loot.New(secret), nil, "secret item link rejected")
    -- The quality icon of a crafted item stays in the link, not in the name.
    local icon = " |A:Professions-ChatIcon-Quality-Tier5:17:17::1|a"
    for _, color in ipairs({ "|cffa335ee", "|cnIQ4:" }) do
        local crafted = color .. "|Hitem:222442:0|h[Forged Plate" .. icon .. "]|h|r"
        local goal = Plan.Loot.New("prefix " .. crafted .. " suffix") or {}
        equal(goal.id, 222442, "a crafted item with its quality icon is accepted")
        equal(goal.name, "Forged Plate", "the quality icon is no part of the name")
        equal(goal.link, crafted, "the crafted link keeps its icon and color")
    end
    equal(Plan.Loot.New("|Hitem:4321|h[]|h"), nil, "an item without a name is refused")
    equal(Plan.Loot.New("|Hitem:4321|h[" .. icon .. "]|h"), nil, "an icon alone is no name")
    equal(Plan.Loot.New("|Hitem:4321|h[A |Hspell:1|h[B]|h]|h"), nil, "a nested hyperlink is refused")
    equal(Plan.Loot.New("|Hitem:4321|h[A |TInterface\\Icons\\x:0|t]|h"), nil, "other markup in the name is refused")
    _G.C_Item = { IsEquippedItem = function(id) return id == st.equipped end }
    NS.Client.isForever = true
    equal(Plan.Loot.Save(entry), true, "Forever saves manually entered item")
    equal(#Plan.Loot.Rows(true), 1, "unequipped remains visible")
    st.equipped = entry.id
    equal(#Plan.Loot.Rows(true), 0, "filter hides equipped item")
    equal(Plan.Loot.Rows()[1].detail:find("Item equipped", 1, true) ~= nil, true, "equipped badge remains in all filter")
    equal(Plan.Loot.JournalRows(), nil, "Forever never queries Retail journal")
    equal(Plan.Window.Open("loot"), true, "Forever loot page is reachable")
    equal(Plan.Delete("loot", "4321"), true, "remove saved loot goal")
    st.window.actions[1].run()
    _G.GetCursorInfo = function() return "item", 4321, link end
    local dropped = st.editor.receive("\nMy source")
    equal(dropped, link .. "\nMy source", "item drop preserves the optional source")
    equal(st.editor.onSave(nil, dropped), true, "the item editor saves an explicit confirmation")
    equal(Plan.Loot.Rows()[1].loot.source, "My source", "manual source saved from editor")
    NS.Client.isForever = false
    equal(Plan.Loot.JournalRows(), nil, "a guide that was never opened is not read")
    -- Blizzard_EncounterJournal.xml keeps the Loot page two frames below the window.
    local lootPage = { IsVisible = function() return st.journal end }
    _G.EncounterJournal = { instanceID = 15, encounter = { info = { LootContainer = lootPage } } }
    for _, name in ipairs({ "EJ_SelectInstance", "EJ_SelectEncounter", "EJ_SetDifficulty", "EJ_SetLootFilter" }) do
        _G[name] = function() error("the import changes the page the player has open") end
    end
    _G.EJ_GetInstanceInfo = function(id) return id == 15 and "Raid" end
    _G.EJ_GetDifficulty = function() return 16 end
    _G.EJ_GetNumLoot = function() return 2 end
    _G.EJ_GetNumEncountersForLootByIndex = function() return 1 end
    _G.EJ_GetEncounterInfo = function() return "Boss" end
    _G.C_EncounterJournal = { GetLootInfoByIndex = function() return { link = link, encounterID = 20 } end }
    equal(Plan.Loot.JournalRows(), nil, "hidden loot page is not read")
    st.journal = true
    local rows = Plan.Loot.JournalRows()
    equal(rows ~= nil, true, "the visible loot page is read")
    equal(#rows, 1, "current journal loot is deduplicated")
    equal(rows[1].loot.source, "Raid — Boss — Difficulty 16", "native source includes boss and difficulty")
    equal(Plan.Loot.Save(rows[1].loot), true, "explicit save of selected journal loot")
    equal(Plan.Loot.Rows()[1].detail:find("lockout", 1, true), nil, "pending lockout not guessed")
    Plan.Weekly.lockoutsReady = true
    equal(Plan.Weekly.Capture(), true, "weekly lockout captured")
    equal(Plan.Loot.Rows()[1].detail:find("Saved instance lockout", 1, true) ~= nil, true, "exact difficulty lockout shown")
    st.time = st.time + 3700
    equal(Plan.Loot.Rows()[1].detail:find("lockout", 1, true), nil, "expired lockout omitted")
    st.guid = "other"
    equal(#Plan.Loot.Rows(), 0, "loot wishlist is character-specific")
    local crafted = "|cffa335ee|Hitem:222442:0|h[Forged Plate" .. icon .. "]|h|r"
    _G.GetCursorInfo = function() return "item", 222442, crafted end
    st.window.actions[1].run()
    equal(st.editor.receive("\nBench"), crafted .. "\nBench", "a crafted item can be dropped")
    equal(st.editor.onSave(nil, crafted .. "\nBench"), true, "a crafted item can be saved")
    local goal = Plan.Loot.Rows()[1] or {}
    equal(goal.label, "Forged Plate", "the saved crafted goal is listed")
    equal(goal.loot and goal.loot.link, crafted, "the saved crafted goal keeps its link")
    st.combat = true
    equal(Plan.Loot.Save(entry), false, "loot save blocked during combat")
    equal(Plan.Loot.JournalRows(), nil, "no journal reads during combat")
end

WeeklyChecks()
ForeverNameChecks()
KeystoneChecks()
RegionChecks()
SnapshotChecks()
LoadoutChecks()
CorrectionChecks()
LootChecks()
HistoryChecks()
ArchiveChecks(false)
ArchiveChecks(true)
WorkspaceChecks()
NotesAndWindowChecks()
StaleEditorChecks()
print("suite_planning_tools_contract: " .. checks .. " checks passed")
