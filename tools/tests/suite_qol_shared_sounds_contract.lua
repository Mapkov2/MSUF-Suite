-- A sound that another addon registered with LibSharedMedia, picked for a Quality of Life warning or a keyword alert, on
-- both clients. The complete real core, shared runtime and Quality of Life addon load on MSUF 8.0 with the library MSUF
-- brings: the library is the core's to find (MSUFSuite), and the module controller is another table, as in the client.
local root = assert(arg[1], "suite root required")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local World = assert(loadfile(host .. "/tools/tests/client_world.lua"), "an MSUF 8.0 checkout is required")()
local AIRHORN, RAID_WARNING = "Interface\\AddOns\\SoundPack\\airhorn.ogg", 8959
local function Noop() end

-- The player is a hunter without a pet whose Blink is ready. played lists the sounds, window what the list window got.
local function Client(flavor)
    local world = World.New(host, flavor)
    local env = world.env
    -- Both clients load MSUF's Mainline TOC; its options are load on demand and stay out.
    world:LoadGraph("MidnightSimpleUnitFrames", World.Graph(world.root, World.CoreTOC("Mainline"), "enUS",
        flavor == "Forever" and "camelot" or nil), world.core)
    assert(not world:FirstFailure(), "MSUF did not load")
    local Support = setfenv(assert(loadfile(root .. "/tools/tests/suite_test_support.lua")), env)()
    local C = { retail = flavor == "Mainline", played = {}, clock = Support.Clock() }
    function C.Fire(...) world:FireEvent(...) end
    local function Play(sound) C.played[#C.played + 1] = sound end
    env.PlaySound, env.PlaySoundFile, env.SOUNDKIT = Play, Play, { RAID_WARNING = RAID_WARNING, READY_CHECK = 8960 }
    getmetatable(env.UIParent).__index.SetDrawBling = Noop -- a cooldown method the host's client lacks
    env.DEFAULT_CHAT_FRAME = { AddMessage = Noop }
    env.NUM_BAG_SLOTS, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4, 5
    env.UnitClassBase = function() return "HUNTER", 3 end
    env.C_SpellBook = { IsSpellKnown = function() return true end }
    env.C_Spell = { GetSpellName = function() return "Blink" end, GetSpellTexture = function() return 135736 end,
        IsSpellUsable = function() return true, false end,
        GetSpellCooldown = function() return { isActive = false, isEnabled = true } end }

    local loaded = {}
    local function Load(addon)
        if loaded[addon] then return true end
        loaded[addon] = true
        local namespace = {}
        for _, file in ipairs(Support.TocFiles(root, addon)) do
            if file:find("%.lua$") then assert(world:LoadFile(root .. "/" .. addon .. "/" .. file, addon, namespace)) end
        end
        return true
    end
    env.C_AddOns = { LoadAddOn = Load, GetAddOnMetadata = Noop, GetNumAddOns = function() return 0 end,
        IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end, GetAddOnEnableState = function() return 2 end }
    Load("MSUF_Suite")
    assert(env.MSUFSuite.Database.Initialize(nil), "the Suite profile did not initialize")
    local S = env.MSUFSuite.Suite
    for _, id in ipairs(S.order) do S.Config(id).enabled = false end
    S.Start()
    Load("MSUF_Suite_Modules")
    -- The list window has its own contracts; here only what a tool hands it counts.
    S.ToolListWindow = { Open = function(_, spec) C.window = spec end, Refresh = Noop, Close = Noop }
    env.LibStub("LibSharedMedia-3.0"):Register("sound", "Airhorn", AIRHORN)
    C.S = S
    return C
end

-- The three warnings show and play the picked shared sound; without it (its addon is gone) they play the raid warning.
local function Warnings(C, choice, expected)
    local S = C.S
    local function Warn(id, values, ...)
        C.played = {}
        values.enabled, values.sound, values.soundChoice = true, true, choice
        assert(S.SetMany(id, values))
        if ... then C.Fire(...) end
        assert(#C.played == 1 and C.played[1] == expected, id .. " did not play " .. expected .. " for " .. choice)
        assert(S.instances[id].host:IsShown(), id .. " did not show with the sound " .. choice)
    end
    Warn("combatPetStatus", {})
    Warn("procAlerts", {}, "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 1953)
    if C.retail then -- the catalog offers the movement cue only there
        Warn("combatMovementCue", { spellIDs = "1953", combatOnly = false, duration = 2 }, "PLAYER_STARTED_MOVING")
        C.clock.Advance(3)
        assert(not S.instances.combatMovementCue.host:IsShown(), "the movement cue stayed after its duration")
        assert(S.Set("combatMovementCue", "enabled", false))
    end
    assert(S.Set("combatPetStatus", "enabled", false) and S.Set("procAlerts", "enabled", false))
    C.clock.Advance(30) -- past the pause between two cues
end

-- "Manage keyword alerts" > Sound lists the shared sound, plays a sample and keeps the pick; a matching line then plays it,
-- also after the module starts anew with the saved choice.
local function KeywordSounds(C)
    local S = C.S
    assert(S.SetMany("keywordAlerts", { enabled = true, words = "mythic" }))
    local alerts = S.instances.keywordAlerts
    local function Run(label, row)
        for _, action in ipairs(C.window.actions) do
            if action.label == label then return action.run(alerts, row, C.window) end
        end
        error("the list has no action " .. label)
    end
    local function Matches(message)
        C.played = {}
        C.Fire("CHAT_MSG_PARTY", "one more for mythic", "Roller")
        assert(#C.played == 1 and C.played[1] == AIRHORN, message)
    end
    alerts:Open()
    Run("Sound", C.window.rows()[1])
    local airhorn
    for _, row in ipairs(C.window.rows()) do
        if row.label == "Airhorn" then airhorn = row end
    end
    assert(C.window.title == "Choose a sound" and airhorn, "the sound list does not offer the shared sound")
    C.played = {}
    Run("Play", airhorn)
    assert(#C.played == 1 and C.played[1] == AIRHORN, "Play did not play the shared sound")
    Run("Select", airhorn)
    assert(C.window.rows()[1].sound == airhorn.key, "Select did not keep the shared sound")
    Matches("a matching line did not play the shared sound")
    assert(S.Set("keywordAlerts", "enabled", false) and S.Set("keywordAlerts", "enabled", true))
    C.clock.Advance(S.Config("keywordAlerts").cooldown + 1)
    Matches("a saved shared sound did not play after the module started again")
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local C = Client(flavor)
    Warnings(C, "lsm:Airhorn", AIRHORN)
    Warnings(C, "lsm:Removed", RAID_WARNING)
    KeywordSounds(C)
end
print("ok shared media sounds play in warnings and keyword alerts on Retail and WoW Forever")
