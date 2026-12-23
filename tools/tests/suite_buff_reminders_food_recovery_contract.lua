local root = assert(arg[1], "repository root required")
-- The Food reminder after aura data was unreadable. Both clients restrict
-- auras in combat and in a boss fight (SecretWhenAurasRestricted): a player
-- who died leaves combat, but his UNIT_AURA stays secret and every lookup
-- answers nothing until the others are done. From then on the reminder has to
-- know again whether Well Fed is there, like the reminders of other buffs.
local fixture = dofile(root .. "/tools/tests/suite_buff_reminders_contract.lua")
local module, NS = fixture.module, fixture.namespace.NS
local FOREVER, combat, encounter, dead, auras, reads
local OTHER = 777
local function No() return false end
local function Restricted() return combat or encounter end
local SECRET = setmetatable({ secret = true }, { __index = function(_, key) error("a secret value was used: " .. tostring(key)) end })

NS.IsCombatLocked, NS.InCombat = function() return combat end, function() return combat end
C_Secrets.ShouldAurasBeSecret, C_Secrets.ShouldSpellAuraBeSecret = Restricted, Restricted
-- RequiresNonSecretAura: no value instead of an error while restricted.
local function Lookup(matches)
    reads = reads + 1
    if Restricted() then return end
    for _, aura in pairs(auras) do if matches(aura) then return aura end end
end
C_UnitAuras.GetPlayerAuraBySpellID = function(id) return Lookup(function(aura) return aura.spellId == id end) end
C_UnitAuras.GetUnitAuraBySpellID = function(_, id) return Lookup(function(aura) return aura.spellId == id end) end
C_UnitAuras.GetAuraDataBySpellName = function(_, name) return Lookup(function(aura) return aura.name == name end) end
C_Spell.GetSpellName = function(id) return (id == 104280 or id == 19705) and "Well Fed" or "Spell " .. id end
UnitIsDeadOrGhost = function() return dead end
UnitInVehicle, UnitOnTaxi, IsMounted, IsResting, IsInRaid, IsInGroup = No, No, No, No, No, No
GetNumGroupMembers, GetNumSubgroupMembers = function() return 0 end, function() return 0 end
GetInstanceInfo = function() return "Raid", "raid", 14, "", 0, 0, false, 1 end
UnitClass = function() return "Warrior", "WARRIOR" end

-- The client sends an event only to a frame that registered it.
local function Send(event, ...)
    if fixture.events[event] then fixture.fire(event, ...) end
end
local function Gain(id, spellID, icon, name)
    local aura = { spellId = spellID, icon = icon, name = name, auraInstanceID = id }
    auras[id] = aura
    Send("UNIT_AURA", "player", Restricted() and SECRET or { isFullUpdate = false, addedAuras = { aura } })
end
local function Lose(id)
    auras[id] = nil
    Send("UNIT_AURA", "player", Restricted() and SECRET or { isFullUpdate = false, removedAuraInstanceIDs = { id } })
end
local function Shown(what)
    for index, entry in ipairs(module.list.entries) do
        if entry.kind == what or entry.id == what then return module.view.buttons[index].shown == true end
    end
    error("no reminder for " .. tostring(what))
end
local function Expect(food, other, label)
    label = (FOREVER and "Forever: " or "Retail: ") .. label
    assert(Shown(OTHER) == other, label .. ": wrong reminder for another buff")
    assert(Shown("food") == food, label .. (food and ": the lost food buff has no reminder" or ": a false Food reminder"))
end

-- A raider with Well Fed and a buff from his own spell list.
local function Start()
    if module.active then module:Disable() end
    module.active = false
    combat, encounter, dead, auras, reads = false, false, false, {}, 0
    module.config = { classBuff = false, spellIDs = tostring(OTHER), items = "", mainHandItem = "", offHandItem = "",
        autoFood = true, foreverWellFed = true, instancesOnly = false, hideMounted = true, size = 38, spacing = 5,
        columns = 6, borderColor = "e8b855", point = 1, x = 0, y = 0, remindBeforeMinutes = 5 }
    Gain(11, FOREVER and 19705 or 104280, 136000, "Well Fed")
    Gain(12, OTHER, 777, "Spell 777")
    module.active = true
    module:Enable()
    Expect(false, false, "both buffs are up")
end
local function Pull()
    encounter = true
    Send("PLAYER_REGEN_DISABLED")
    combat = true
end
local function LeaveCombat()
    combat = false
    Send("PLAYER_REGEN_ENABLED")
end
-- Dying takes the buffs and the player out of the fight the others go on with.
local function Die()
    dead, auras = true, {}
    LeaveCombat()
    Send("PLAYER_DEAD")
end
local function Resurrect()
    dead = false
    Send("PLAYER_ALIVE")
end
-- An aura that is no food comes and goes; what it cost in aura lookups.
local function OtherAura()
    local before = reads
    Gain(70, 7, 7, "Spell 7")
    Lose(70)
    return reads - before
end

-- Everything a restricted UNIT_AURA can hide: all of it, or one value in it.
local UNREADABLE = {
    { "a secret payload", SECRET },
    { "a secret update kind", { isFullUpdate = SECRET } },
    { "a secret list", { isFullUpdate = false, addedAuras = SECRET } },
    { "a secret added aura", { isFullUpdate = false,
        addedAuras = { { spellId = SECRET, icon = SECRET, name = SECRET, auraInstanceID = 501 } } } },
    { "a secret removed aura", { isFullUpdate = false, removedAuraInstanceIDs = { SECRET } } },
    { "a secret updated aura", { isFullUpdate = false, updatedAuraInstanceIDs = { SECRET } } },
}

for _, forever in ipairs({ false, true }) do
    FOREVER = forever
    NS.Client.isForever, NS.Client.modernEquipment = forever, not forever
    for _, case in ipairs(UNREADABLE) do
        -- Death in the boss fight, an aura event while the others fight on,
        -- and a resurrection at the boss: no loading screen, no new zone.
        Start()
        Pull()
        Die()
        Send("UNIT_AURA", "player", case[2])
        encounter = false
        Resurrect()
        Expect(true, true, case[1] .. " while dead")

        -- The others pull while the player is out of combat and stays alive.
        Start()
        encounter = true
        Send("UNIT_AURA", "player", case[2])
        auras = {}
        Expect(false, false, case[1] .. " in the fight of the others")
        encounter = false
        OtherAura()
        Expect(true, true, case[1] .. " followed by a readable aura event")
        assert(OtherAura() == 0, case[1] .. ": the food was looked up again after it was known")
    end

    -- Alive again while the others still fight: unknown is not missing, and
    -- nothing is looked up. The first readable aura event brings the answer.
    for _, unreadable in ipairs({ false, true }) do
        Start()
        Pull()
        Die()
        reads = 0
        Resurrect()
        if unreadable then OtherAura() end
        module:Refresh()
        Expect(false, false, "auras are still restricted")
        assert(reads == 0, "auras were looked up while they are restricted")
        encounter = false
        OtherAura()
        Expect(true, true, "alive again before the boss fight ended")
        assert(OtherAura() == 0, "a known food state was looked up again")
    end

    -- Combat can end before the boss fight does, without a death.
    Start()
    Pull()
    auras = {}
    LeaveCombat()
    Expect(false, false, "combat ended before the boss fight")
    encounter = false
    OtherAura()
    Expect(true, true, "the boss fight ended after combat")

    -- Food that outlasts the fight stays satisfied, also a buff known only by
    -- its icon, and its end is noticed.
    Start()
    Lose(11)
    Gain(13, 990001, 136000, "Feast")
    Expect(false, false, "a food buff with an unlisted spell ID")
    Pull()
    LeaveCombat()
    OtherAura()
    encounter = false
    OtherAura()
    Expect(false, false, "the food buff outlasted the boss fight")
    Lose(13)
    Expect(true, false, "the food buff ran out after the boss fight")
end
module:Disable()

print("Suite buff reminders: the Food reminder knows the food buff again once auras are readable, on both clients")
