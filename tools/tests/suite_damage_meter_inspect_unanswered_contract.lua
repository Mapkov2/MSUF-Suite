-- A hidden Inspect window can open when a queued party member becomes the target
-- while a specialization request is in flight. Resume only after Blizzard releases its unit.
local root = assert(arg[1], "repository root required")
MSUF_DM_FEATURE_TESTS = true
dofile(root .. "/tools/tests/suite_damage_meter_contract.lua")
local f = assert(MSUF_DM_FIXTURE)
local D, S = f.D, f.S
local clock = dofile(root .. "/tools/tests/suite_test_support.lua").Clock(10000)
local units = {}
UnitGUID = function(unit) return units[unit] end
UnitTokenFromGUID = function(guid)
    for unit, current in pairs(units) do if current == guid and unit:find("^party") then return unit end end
end
UnitInAnyGroup = function(unit) return units[unit] ~= nil end
hooksecurefunc = function(name, hook)
    local original = _G[name]
    _G[name] = function(...) original(...) hook(...) end
end
C_SpecializationInfo = { GetInspectSpecialization = function() return 0 end }
GetSpecializationInfoByID = function() end
local forever
local window, server = dofile(root .. "/tools/tests/inspect_window.lua")(function() return forever end, function(guid)
    if f.Registered("INSPECT_READY") then f.Event("INSPECT_READY", guid) end
end)
f.SetRoster({ { name = "Me", class = "MAGE", guid = "Player-Me", total = 500, pps = 50, spec = 135932, isLocal = true } })
f.SetCombat(false)
f.SetZone("none")
f.SetGroup(true)
f.api.secret, f.api.empty = false, false

local function Run(client)
    forever = client == "Forever"
    f.NS.Client.isForever = forever
    units = { player = "Player-Me" }
    server.requests, server.answers = {}, .2
    assert(S.SetMany("damageMeter", { enabled = true, windowCount = 1, visibility = D.VISIBILITY.ALWAYS, w1HideWorld = false,
        inspectRemoteSpecs = true, iconStyle = D.ICON.SPEC, w1Type = 1, w1Session = D.SESSION.CURRENT }))
    -- A member joins (Retail asks on its own) and changes the specialization (both clients).
    local function Change(unit, guid)
        units[unit] = guid
        f.Event("GROUP_ROSTER_UPDATE")
        f.Event("PLAYER_SPECIALIZATION_CHANGED", unit)
    end
    local function Check(value, message) assert(value, client .. ": " .. message) end
    Change("party1", "Player-One")
    clock.Advance(30)
    Check(server.Count("Player-One") > 0, "a changed member was not inspected")

    -- A window that is open keeps its buffer; the queue goes on when it closes.
    units.target = "Player-Stranger"
    InspectUnit("target")
    clock.Advance(1)
    Check(window.shown, "/inspect did not open the native window")
    Change("party2", "Player-Two")
    clock.Advance(60)
    Check(server.Count("Player-Two") == 0, "an open Inspect window lost its priority")
    window:Close()
    clock.Advance(10)
    Check(server.Count("Player-Two") > 0, "closing the window did not resume the queue")
    clock.Advance(60)

    -- The next target is chosen before the answer: the window stays hidden, its unit stays set.
    InspectUnit("target")
    clock.Advance(.1)
    units.target = "Player-Four"
    Change("party3", "Player-Three")
    Change("party4", "Player-Four")
    clock.Advance(8.9)
    Check(not window.shown and window.unit == "target", "the client model opened its window for another player")
    Check(server.Count("Player-Three") == 0, "the queue took the buffer while the native answer could still come")
    clock.Advance(1.1)
    units.target = "Player-Three"
    clock.Advance(120)
    Check(not window.shown and server.Count("Player-Three") == 0, "the meter opened Inspect after a late target change")
    units.target = nil
    f.Event("GROUP_ROSTER_UPDATE")
    clock.Advance(120)
    Check(server.Count("Player-Four") == 0, "an empty target can acquire a player before the answer")
    units.target = "Player-Stranger"
    InspectUnit("target")
    clock.Advance(1)
    Check(window.shown, "the next manual inspect did not open")
    window:Close()
    clock.Advance(60)
    Check(server.Count("Player-Three") > 0 and server.Count("Player-Four") > 0, "closing the window lost queued members")
    assert(S.Set("damageMeter", "enabled", false))
end
Run("Retail")
Run("Forever")

-- Turning the automatic inspects on cannot tell how old a leftover unit is: it waits as if the /inspect were new.
units, server.requests = { player = "Player-Me", party1 = "Player-Five", target = "Player-Stranger" }, {}
server.answers = 4
InspectUnit("target")
assert(S.Set("damageMeter", "enabled", true))
f.Event("PLAYER_SPECIALIZATION_CHANGED", "party1")
clock.Advance(3)
assert(server.Count("Player-Five") == 0, "turning the automatic inspects on interrupted a running /inspect")
clock.Advance(2)
assert(window.shown, "a running /inspect lost its answer")
print("Damage meter inspects after an unanswered native Inspect: passed on Retail and Forever")
