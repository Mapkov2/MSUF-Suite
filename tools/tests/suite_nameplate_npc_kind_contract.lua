-- The nameplates' NPC kind is the unit frames' kind (HostBridge.UnitNPCKind "mirrors the unit frames' bar and name
-- rule"): the real MSUF 8.0 core and the real Suite bridge answer for the same elite on both clients.
local root = assert(arg[1]):gsub("\\", "/")
local host = arg[2] or (root .. "/../MidnightSimpleUnitFrames-8.0")
local World = dofile(host .. "/tools/tests/client_world.lua")
-- effective level, real level, mana, lieutenant
local CASES = {
    { "a high elite whose effective level is unknown", -1, 48 },
    { "a high elite caster whose effective level is unknown", -1, 48, true },
    { "a miniboss whose effective level is unknown", -1, 31 },
    { "a boss whose effective level is unknown", -1, 32 },
    { "a real skull", -1, -1 },
    { "a skull whose real level reads zero", -1, 0 },
    { "a readable elite", 29, 29 },
    { "a readable elite with a different real level", 30, 60, true },
    { "a lieutenant whose effective level is unknown", -1, 60, false, true },
    { "the boss above that lieutenant", -1, 61 },
}
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local world = World.New(host, flavor)
    local env, mob = world.env, nil
    local function Fixed(value) return function() return value end end
    env.UnitEffectiveLevel = function(unit) return unit == "player" and 30 or mob[2] end
    env.UnitLevel = function(unit) return unit == "player" and 30 or mob[3] end
    env.UnitHasPowerType = function() return mob[4] == true end
    env.UnitIsLieutenant = function() return mob[5] == true end
    env.UnitIsPlayer = function(unit) return unit == "player" end
    env.UnitClassification, env.UnitIsBossMob, env.UnitSelectionType = Fixed("elite"), Fixed(false), Fixed(0)
    env.UnitIsTapDenied, env.UnitPlayerControlled, env.UnitIsDeadOrGhost = Fixed(false), Fixed(false), Fixed(false)
    env.UnitExists, env.UnitReaction = Fixed(true), Fixed(2)
    env.IsInInstance = function() return false, "none" end
    world:Boot()
    assert(not world:FirstFailure(), "MSUF did not start")
    world.core.UF.Config.GetSettingsCache() -- binds the profile table
    local general = env.MSUF_DB.general
    general.npcColorMode, general.npcTypeColorBar = "type", true
    local Suite = { Client = { isForever = flavor == "Forever" }, IsSecret = Fixed(false), Public = Fixed(true),
        Finite = function(value) return type(value) == "number" and value - value == 0 end,
        HostBridge = { Namespace = function() return world.core end, CurrentFrameProfile = function() return env.MSUF_DB end } }
    local bridge = setfenv(assert(loadfile(root .. "/MSUF_Suite/Core/NameplateHostSettings.lua")), setmetatable({}, { __index = env }))
    bridge("MSUF_Suite", Suite)
    local spec = { key = "target", health = { npcColorMode = "type" }, text = { npcColorMode = "type" } }
    for _, case in ipairs(CASES) do
        mob = case
        local frame, plate = world.core.UFBarTextCommon.UnitNPCKind({}, "target", spec, false), Suite.HostBridge.UnitNPCKind("target")
        assert(plate == frame, ("%s: %s is %s on the unit frame and %s on the nameplate"):format(flavor, case[1], tostring(frame), tostring(plate)))
    end
end
print("Suite nameplate NPC kind: nameplates and unit frames agree on both clients")
