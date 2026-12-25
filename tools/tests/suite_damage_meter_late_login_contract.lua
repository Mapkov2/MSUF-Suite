-- Runtime startup may follow the session's first PLAYER_ENTERING_WORLD.
local root = assert(arg[1])
MSUF_DM_FEATURE_TESTS = true
dofile(root .. "/tools/tests/suite_damage_meter_contract.lua")
local f = assert(MSUF_DM_FIXTURE)
local D, S, NS, M = f.D, f.S, f.NS, f.M
local TYPE = D.TYPE
local roleReads = 0
C_SpecializationInfo = {
    GetSpecialization = function() roleReads = roleReads + 1 return 1 end,
    GetSpecializationInfo = function() return 1, "Spec", "", 0, "HEALER" end,
}
C_ChallengeMode = { IsChallengeModeActive = function() return false end }
local function Enabled(on) assert(S.Set("damageMeter", "enabled", on)) end
Enabled(false)
assert(S.SetMany("damageMeter", { windowCount = 1, w1Type = TYPE.DamageDone + 1,
    w1RoleHealer = TYPE.HealingDone + 2, w1MythicType = 1 }))
NS.loginKind = "reload"
NS.startingModules = true
Enabled(true)
NS.startingModules = nil
f.RunAfters(0)
assert(D.windows[1].meterType == TYPE.DamageDone, "reload replaced the player's last meter pick")

Enabled(false)
NS.loginKind = "login"
Enabled(true)
f.RunAfters(0)
assert(D.windows[1].meterType == TYPE.DamageDone, "enabling later in a session overwrote that profile's pick")
Enabled(false)
NS.startingModules = true
Enabled(true)
NS.startingModules = nil
Enabled(false)
f.RunAfters(0)
assert(M.config.w1Type == TYPE.DamageDone + 1, "disabling before the login callback failed to cancel its writes")
Enabled(true)
assert(D.windows[1].meterType == TYPE.DamageDone, "a cancelled startup callback changed a later manual activation")
Enabled(false)
local enable, enableCalls = M.Enable, 0
M.Enable = function(self)
    enableCalls = enableCalls + 1
    return enable(self)
end
NS.startingModules = true
roleReads = 0
Enabled(true)
NS.startingModules = nil
assert(enableCalls == 1 and D.windows[1].meterType == TYPE.DamageDone,
    "login role selection re-entered Enable before activation completed")
f.RunAfters(0)
assert(enableCalls == 1, "applying login roles enabled the module a second time")
assert(roleReads == 1, "deferred login read the role more than once")
assert(D.windows[1].meterType == TYPE.HealingDone and M.config.w1Type == TYPE.HealingDone + 1,
    "late module startup lost the first world entry's role selection")
D.SetWindowType(D.windows[1], TYPE.Absorbs)
f.Event("PLAYER_ENTERING_WORLD", true, false)
assert(D.windows[1].meterType == TYPE.Absorbs, "a later world-entry delivery applied login roles twice")
Enabled(false)
Enabled(true)
f.RunAfters(0)
assert(D.windows[1].meterType == TYPE.Absorbs, "re-enabling in the same session overwrote a manual pick")

-- A start without a login only notes the role: from then on another role moves a hand-picked meter, the same one never.
do
    local role, named, keyActive = "HEALER", true, false
    C_SpecializationInfo.GetSpecializationInfo = function() return 1, "Spec", "", 0, named and role or nil end
    C_ChallengeMode.IsChallengeModeActive = function() return keyActive end
    assert(S.Set("damageMeter", "w1RoleTank", TYPE.DamageTaken + 2))
    local function Pick() D.SetWindowType(D.windows[1], TYPE.Absorbs) end
    local function Reload()
        Enabled(false)
        M.role = nil -- the module's table is new after a reload
        NS.loginKind, NS.startingModules = "reload", true
        Enabled(true)
        NS.startingModules = nil
    end
    local function Spec(newRole, meter, message)
        role = newRole
        f.Event("PLAYER_SPECIALIZATION_CHANGED", "player")
        assert(D.windows[1].meterType == meter and M.config.w1Type == meter + 1, message)
    end
    Pick()
    Reload()
    Spec("HEALER", TYPE.Absorbs, "after a reload a change inside one role replaced the manual pick")
    named = false
    Spec("HEALER", TYPE.Absorbs, "a role the client did not name moved the manual pick")
    named = true
    Spec("HEALER", TYPE.Absorbs, "a role missing for one event replaced the manual pick")
    Spec("TANK", TYPE.DamageTaken, "after a reload another role did not bring its meter")

    Pick()
    Enabled(false)
    role = "HEALER"
    Enabled(true)
    Spec("HEALER", TYPE.Absorbs, "the role left before the module was off replaced the manual pick")

    named = false
    Reload()
    f.Event("PLAYER_ENTERING_WORLD", false, true)
    named = true
    Spec("HEALER", TYPE.Absorbs, "a role the client named late replaced the manual pick")
    Spec("TANK", TYPE.DamageTaken, "a role change after a late name did not bring its meter")

    Pick()
    named = false
    Reload()
    named = true
    f.Event("PLAYER_ENTERING_WORLD", false, true)
    Spec("HEALER", TYPE.HealingDone, "the world entry of a reload did not note the role")

    -- With all choices off, even a same-role spec switch after rearming must keep a manual pick.
    assert(S.SetMany("damageMeter", { w1RoleTank = 1, w1RoleHealer = 1 }))
    assert(S.Set("damageMeter", "w1RoleHealer", TYPE.HealingDone + 2))
    Pick()
    Spec("HEALER", TYPE.Absorbs, "a same-role spec switch after rearming replaced the manual pick")

    -- Without a role choice nobody listens: the role from before must not hide the way back to it.
    assert(S.SetMany("damageMeter", { w1RoleTank = 1, w1RoleHealer = 1 }))
    role = "TANK"
    assert(S.SetMany("damageMeter", { w1RoleTank = TYPE.DamageTaken + 2, w1RoleHealer = TYPE.HealingDone + 2 }))
    Pick()
    Spec("HEALER", TYPE.HealingDone, "the role from before the choices were off hid the next change")

    Pick()
    keyActive = true
    assert(S.Set("damageMeter", "w1MythicType", TYPE.Interrupts + 2))
    Reload()
    Spec("TANK", TYPE.Absorbs, "a role meter moved a window that belongs to the running key")
end
print("Damage meter late login: role applied once after missed world entry; reload and manual picks retained")
