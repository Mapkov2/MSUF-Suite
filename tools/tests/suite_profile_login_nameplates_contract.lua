-- Blizzard's nameplate settings belong to the Suite profile that applied them. The client keeps them per character
-- and MSUFSuiteDB is one table for the account, so every login starts on the profile the last character played: the
-- values found at that moment are not that profile's and must never be saved into it. Every load here runs the
-- complete core in TOC order and is driven through the client's own events, on Retail and on WoW Forever.
local root = assert(arg[1], "suite root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
-- Many loads of the same files: compile each once.
local compiled, compile = {}, loadfile
loadfile = function(path)
    compiled[path] = compiled[path] or compile(path)
    return compiled[path]
end
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = Copy(item) end
    return out
end

------------------------------------------------------------------ the client
local client, checks = nil, 0
local function Check(value, reason)
    checks = checks + 1
    if not value then error(client .. ": " .. reason, 2) end
end
local errors, messages, frames, timers, player = {}, {}, nil, nil, nil
local locked, fighting, refused = false, false, nil
securecallfunction = Support.Dispatcher(errors)
InCombatLockdown = function() return locked end
UnitAffectingCombat = function() return fighting or locked end
UnitGUID = function(unit) return unit == "player" and "Player-1-" .. player.name or nil end
UnitName = function() return player.name end
GetRealmName = function() return "Realm" end
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
EventRegistry = { RegisterCallback = function() end, RegisterFrameEventAndCallback = function() end }
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) messages[#messages + 1] = text end }
Minimap = { SetMaskTexture = function() end }
UIParent = { GetSize = function() return 1920, 1080 end, GetWidth = function() return 1920 end,
    GetHeight = function() return 1080 end, GetEffectiveScale = function() return 1 end }
GetPhysicalScreenSize = function() return 1920, 1080 end
GetMoney = function() return 0 end
IsLoggedIn = function() return false end
-- The module addons are switched off: a profile carries the Blizzard settings without them too.
C_AddOns = { DoesAddOnExist = function() return false end, IsAddOnLoaded = function() return false end,
    GetAddOnMetadata = function() return "0" end, GetAddOnEnableState = function() return 0 end,
    LoadAddOn = function() return false, "DISABLED" end }
C_CVar = {
    GetCVar = function(key) return player.cvars[key] end,
    GetCVarDefault = function() return "0" end,
    SetCVar = function(key, value)
        if key == refused then return false end
        player.cvars[key] = tostring(value)
        return true
    end,
}
C_Timer = { After = function(delay, callback) timers[#timers + 1] = { delay = delay, callback = callback } end }
local function NextFrame()
    local due = timers
    timers = {}
    for _, timer in ipairs(due) do
        if timer.delay == 0 then timer.callback() else timers[#timers + 1] = timer end
    end
end
-- MSUF's codec reads the bundled factory; one Blizzard setting stands for the ones the factory carries.
MSUF_TryDecodeCompactString = function()
    return { addon = "MSUF_Suite", format = 1, profile = { suite = { schema = 1, modules = {} },
        nameplateCVars = { nameplateDebuffPadding = "6" } } }
end

local KEYS = { "nameplateShowAll", "nameplateShowEnemyMinions", "UnitNameNPC", "nameplateDebuffPadding" }
local function Values(all, minions, names, padding)
    return { nameplateShowAll = all, nameplateShowEnemyMinions = minions, UnitNameNPC = names, nameplateDebuffPadding = padding }
end
local function Same(left, right)
    for _, key in ipairs(KEYS) do
        if left[key] ~= right[key] then return false end
    end
    return true
end
local function Character(name, profile, ...) return { name = name, profile = profile, cvars = Values(...) } end

local Suite
local function CreateRegion()
    return { SetFont = function() return true end, GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end,
        SetText = function() end, Hide = function() end }
end
-- One load of the interface. A reload in combat reports the combat flag at the world entry and is locked a frame later.
local function Login(character, inCombat)
    player, fighting, frames, timers = character, inCombat == true, Support.EventFrames(), {}
    CreateFrame = function()
        local frame = frames.Create()
        frame.CreateFontString, frame.Hide = CreateRegion, function() end
        return frame
    end
    MSUF_NS, MSUF_GlobalDB = {}, { profiles = { Default = {}, Raid = {}, Alt = {} } }
    MSUF_ActiveProfile = character.profile
    Suite = Support.Load(root, "MSUF_Suite", {})
    frames.Fire("ADDON_LOADED", "MSUF_Suite")
    frames.Fire("PLAYER_LOGIN")
    frames.Fire("PLAYER_ENTERING_WORLD", not inCombat, inCombat == true)
    locked = inCombat == true
    NextFrame()
    Check(Suite.Suite.started and Suite.Database.GetActiveProfileName() == character.profile,
        character.name .. " did not start on the MSUF profile " .. character.profile)
end
-- The client writes the saved variables after this event; the next load reads new tables.
local function Logout()
    frames.Fire("PLAYER_LOGOUT")
    MSUFSuiteDB = Copy(MSUFSuiteDB)
end
local function Switch(name)
    MSUF_ActiveProfile = name
    MSUFSuite.API.OnMSUFProfileChanged(name, "PROFILE_SWITCH")
    Check(Suite.Database.GetActiveProfileName() == name, "the Suite did not follow MSUF to " .. name)
end
local function Stored(name) return Suite.Database.ReadProfile(name).nameplateCVars end
local function Account()
    MSUFSuiteDB = { schema = 1, activeProfile = "Default", profiles = { Default = { suite = { schema = 1, modules = {} } } },
        installation = { revision = 3, status = "complete", profile = "custom", frameProfileName = "Default" } }
end

for _, name in ipairs({ "Retail", "Forever" }) do
    client = name
    -- Blizzard_Game defines this only on WoW Forever, before any addon loads.
    GameEvent = client == "Forever" and { RegisterCamelotEvents = function() end } or nil

    -- Two characters with their own MSUF profiles and their own Blizzard settings take turns.
    Account()
    local main, twink = Character("Main", "Raid", "1", "1", "1", "12"), Character("Twink", "Alt", "0", "0", "0", "3")
    Login(main)
    Check(Suite.Client.isForever == (client == "Forever"), "the harness loaded the wrong client")
    main.cvars.nameplateDebuffPadding = "20" -- the player, in Blizzard's options
    Logout()
    local own = Values("1", "1", "1", "20")
    Check(Same(Stored("Raid"), own), "the logout did not save the player's settings in the profile")
    Login(twink)
    Check(Same(Stored("Raid"), own), "a login on another character overwrote the last character's profile")
    twink.cvars = Values("0", "1", "0", "4")
    Logout()
    for round = 1, 2 do
        Login(main)
        Check(Same(main.cvars, own), "the first character has the other one's Blizzard settings in round " .. round)
        Logout()
        Login(twink)
        Check(Same(twink.cvars, Values("0", "1", "0", "4")), "the second character has the other one's Blizzard settings in round " .. round)
        Check(Same(Stored("Raid"), own) and Same(Stored("Alt"), twink.cvars), "the profiles swapped their settings in round " .. round)
        Logout()
    end

    -- Within a session the profile being left keeps what the player changed, the one from before the login included.
    Login(main)
    main.cvars.nameplateDebuffPadding = "21"
    Switch("Alt")
    Check(Stored("Raid").nameplateDebuffPadding == "21" and main.cvars.nameplateDebuffPadding == "4",
        "a profile switch did not save the player's change or did not apply the new profile")
    main.cvars.nameplateDebuffPadding = "5"
    Switch("Raid")
    Check(Stored("Alt").nameplateDebuffPadding == "5" and main.cvars.nameplateDebuffPadding == "21",
        "the profile played before this login no longer takes the player's changes")
    Logout()

    -- Blizzard refuses a stored value: the settings on screen stay and are what the profile saves, as nothing would ever clear it.
    main.cvars.nameplateDebuffPadding, refused, messages = "8", "nameplateDebuffPadding", {}
    Login(main)
    Check(Same(main.cvars, Values("1", "1", "1", "8")) and table.concat(messages, "\n"):find("Blizzard rejected", 1, true),
        "a refused setting was not reported or changed the others")
    Logout()
    Check(Stored("Raid").nameplateDebuffPadding == "8", "a refused setting stops the profile from ever saving again")
    refused = nil

    -- A staged factory reset: the load after it copies "Default" for the MSUF profile in use and leaves the factory values in it.
    Login(main)
    Check(MSUFSuite.API.StageFactoryReset(), "the factory reset was refused")
    Logout()
    Login(main)
    Check(main.cvars.nameplateDebuffPadding == "6" and Stored("Default").nameplateDebuffPadding == "6",
        "the load after a factory reset saved the old Blizzard settings into the factory profile")
    Logout()

    -- The same reset, but the player is attacked while the interface reloads: the stored values wait for the end of combat.
    main.profile, main.cvars.nameplateDebuffPadding = "Default", "13"
    Login(main)
    main.cvars.nameplateDebuffPadding = "14"
    Check(MSUFSuite.API.StageFactoryReset(), "the second factory reset was refused")
    Logout()
    Login(main, true)
    Check(main.cvars.nameplateDebuffPadding == "14" and Stored("Default").nameplateDebuffPadding == "6",
        "a reload in combat wrote Blizzard settings or lost the stored ones")
    locked, fighting = false, false
    -- MSUF's own switch waited for the same moment and comes before the retry.
    Switch("Raid")
    Check(Stored("Default").nameplateDebuffPadding == "6", "a switch right after combat saved foreign settings into the waiting profile")
    Switch("Default")
    Check(main.cvars.nameplateDebuffPadding == "6", "the switch back did not apply the waiting profile")
    main.cvars.nameplateDebuffPadding = "7"
    Switch("Raid")
    Check(Stored("Default").nameplateDebuffPadding == "7", "a profile applied by a switch does not take the player's changes")
    frames.Fire("PLAYER_REGEN_ENABLED")
    NextFrame()
    for _, frame in ipairs(frames.list) do
        Check(not frame.events.PLAYER_REGEN_ENABLED, "a retry for the end of combat stayed registered")
    end
    main.cvars.nameplateDebuffPadding = "15"
    Logout()
    Check(Stored("Raid").nameplateDebuffPadding == "15", "the logout after the retry did not save the player's change")

    -- A refused first attempt after combat must not turn a pending reset into a snapshot of the old character.
    main.profile = "Default"
    Login(main)
    main.cvars.nameplateDebuffPadding = "14"
    Check(MSUFSuite.API.StageFactoryReset(), "the deferred reset was refused")
    Logout()
    Login(main, true)
    locked, fighting, refused, messages = false, false, "nameplateDebuffPadding", {}
    frames.Fire("PLAYER_REGEN_ENABLED")
    NextFrame()
    Check(main.cvars.nameplateDebuffPadding == "14" and table.concat(messages, "\n"):find("Blizzard rejected", 1, true),
        "the post-combat refusal did not leave the live value alone")
    Logout()
    Check(Stored("Default").nameplateDebuffPadding == "6", "a refused retry overwrote the pending factory profile")
    refused = nil
    Login(main)
    Check(main.cvars.nameplateDebuffPadding == "6", "the next login lost the deferred factory settings")
    Logout()
end
Check(#errors == 0, "the core raised: " .. tostring(errors[1]))
print("Suite nameplate settings at login: " .. checks .. " checks passed")
