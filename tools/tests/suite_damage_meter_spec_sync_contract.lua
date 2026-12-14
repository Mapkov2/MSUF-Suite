local root = assert(arg[1])
MSUF_DM_FEATURE_TESTS = true
dofile(root .. "/tools/tests/suite_damage_meter_contract.lua")
local f = assert(MSUF_DM_FIXTURE)
local D, S, api = f.D, f.S, f.api
local blood, frost, unholy = 100001, 100002, 100003
local dk = { name = "DK", class = "DEATHKNIGHT", guid = "Player-DK", total = 2000, pps = 200, spec = blood }
local units = { player = "Player-1", party1 = dk.guid }
local requests, id, hooks = {}, 251, 0
UnitGUID = function(unit) return units[unit] end
UnitTokenFromGUID = function(guid)
    for unit, current in pairs(units) do if current == guid then return unit end end
end
UnitInAnyGroup = function(unit) return units[unit] ~= nil end
CanInspect = function() return true end
NotifyInspect = function(unit) requests[#requests + 1] = units[unit] end
ClearInspectPlayer = function() end
hooksecurefunc = function(name, hook)
    local orig = _G[name]
    hooks = hooks + 1
    _G[name] = function(...) orig(...); hook(...) end
end
C_SpecializationInfo = { GetInspectSpecialization = function() return id end }
GetSpecializationInfoByID = function(n) return n, "Spec", "", ({ [250] = blood, [251] = frost, [252] = unholy })[n] end
CLASS_ICON_TCOORDS.DEATHKNIGHT = { 0, .25, 0, .25 }
f.SetRoster({ dk, { name = "Me", class = "MAGE", guid = "Player-1", total = 500, pps = 50, spec = 135932, isLocal = true } })
f.SetCombat(false)
f.SetZone("none")
f.SetGroup(true)
api.secret, api.empty = false, false
local function Icon()
    local win = D.windows[1]
    win.dirty = true
    D.PaintDirty()
    return win.rows[1].icon.texture
end
local function Change()
    f.Event("PLAYER_SPECIALIZATION_CHANGED", "party1")
    f.RunAfters(.1)
end
local function Ready() f.Event("INSPECT_READY", dk.guid) end
local function Check(ptr)
    f.NS.Client.requiresQuantityTag = ptr
    local start = ptr and 2000 or 1000
    f.SetTime(start)
    requests, dk.spec, id = {}, blood, 251
    assert(S.SetMany("damageMeter", { enabled = true, windowCount = 1, visibility = D.VISIBILITY.ALWAYS,
        inspectRemoteSpecs = false, iconStyle = D.ICON.SPEC, w1Type = 1, w1Session = D.SESSION.CURRENT,
        w1HideWorld = false, w1RoleTank = 1, w1RoleHealer = 1, w1RoleDamager = 1 }))
    assert(Icon() == blood)
    assert(f.Registered("PLAYER_SPECIALIZATION_CHANGED"), "spec switch ignored without automation")
    Change()
    assert(type(Icon()) == "string" and #requests == 0, "known stale Blood must fall back to class without sending inspect")
    dk.spec = frost
    D.SelectSession(D.windows[1], D.SESSION.OVERALL)
    assert(Icon() == frost, "a newly opened session must not lose its first correct native spec")
    D.SelectSession(D.windows[1], D.SESSION.CURRENT)
    dk.spec = unholy
    assert(Icon() == unholy, "native correction was hidden")
    InspectFrame = { unit = "party1", IsShown = function() return true end }
    f.Event("INSPECT_READY", f.Secret("guid"))
    Ready()
    InspectFrame = nil
    assert(Icon() == frost and #requests == 0, "manual inspect should correct the row without automation")
    if not ptr then assert(hooks == 0, "passive mode installed inspect hooks") end

    dk.spec = blood
    InspectFrame = { unit = "target", IsShown = function() return true end }
    assert(S.Set("damageMeter", "inspectRemoteSpecs", true))
    f.RunAfters(.1)
    assert(#requests == 0, "join inspect interrupted the native UI")
    InspectFrame = nil
    ClearInspectPlayer()
    f.SetTime(start + 5)
    f.RunAfters(5)
    assert(#requests == 1 and requests[1] == dk.guid, "already grouped DK never inspected")
    Ready()
    assert(Icon() == frost, "stale Blood after initial inspect")
    for i = 1, 10 do f.Event("GROUP_ROSTER_UPDATE") end
    f.SetTime(start + 10)
    f.RunAfters(5)
    f.RunAfters(.1)
    assert(#requests == 1, "stable roster inspected twice")
    dk.spec = unholy
    assert(Icon() == unholy, "cached Frost masked a later native change")
    Change()
    id = 0
    Ready()
    f.SetTime(start + 15)
    f.RunAfters(5)
    assert(#requests == 3, "missing retry after empty inspect")
    id = 251
    Ready()
    assert(Icon() == frost)
    f.SetTime(start + 20)
    Change()
    f.SetTime(start + 30)
    f.RunAfters(10)
    f.RunAfters(.1)
    assert(#requests == 5, "timeout must retry once")
    f.SetTime(start + 40)
    f.RunAfters(10)
    f.RunAfters(.1)
    f.Event("GROUP_ROSTER_UPDATE")
    f.RunAfters(.1)
    assert(#requests == 5, "timeout retried indefinitely")
    f.SetTime(start + 50)
    Change()
    Change()
    Ready()
    assert(type(Icon()) == "string", "pre-switch reply accepted")
    f.SetTime(start + 55)
    f.RunAfters(5)
    id = 250
    Ready()
    assert(Icon() == blood and #requests == 7)
    f.SetTime(start + 60)
    units.party2 = "Player-New"
    CanInspect = function() return false end
    f.Event("GROUP_ROSTER_UPDATE")
    f.RunAfters(.1)
    assert(#requests == 7)
    CanInspect = function() return true end
    f.SetTime(start + 65)
    f.RunAfters(5)
    assert(#requests == 8 and requests[8] == units.party2, "initially unavailable group member was skipped")
    units.party2 = nil
    f.Event("GROUP_ROSTER_UPDATE")
    f.SetTime(start + 70)
    dk.spec = f.Secret("native spec")
    Icon()
    Change()
    assert(type(Icon()) == "string", "readable GUID must suppress the stale restricted icon during an active switch")
    id = 251
    Ready()
    assert(Icon() == frost, "public GUID with restricted spec did not take verified inspection")
    api.secret = true
    assert(rawequal(Icon(), dk.spec), "hidden GUID must stay on the native texture")
    api.secret = false
    assert(S.Set("damageMeter", "enabled", false))
    assert(not f.Registered("INSPECT_READY"))
end
Check(false)
Check(true)
print("Damage meter live spec corrections and bounded inspections passed with both quantity tag modes")
