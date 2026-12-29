local root = assert(arg[1])
local Secure = dofile(root .. "/tools/tests/secure_click.lua")
local fixture = assert(loadfile(root .. "/tools/tests/suite_buff_reminders_contract.lua"))()
local NS, S = fixture.namespace.NS, fixture.namespace.Suite
local module, Fire = fixture.module, fixture.fire
local starting, combat, blocked, keyDown, restricted, raid, resting = false, false, false, false, false, false, false
local class, cast, nearby
local instance = "none"
local held = "" -- the modifier down during a click
local spellReads, auraReads, rangeReads, driverWrites, throws = 0, 0, 0, 0, 0
local member, range, phase = {}, {}, {}
local secret = { secret = true }
local registerDriver = RegisterStateDriver

local function Read(table, unit)
    auraReads = auraReads + 1
    if table[unit] == true then return { spellId = 1459 } end
    if table[unit] == secret then return secret end
end

NS.IsCombatLocked = function() return combat end
NS.InCombat = function() return combat or starting end
SecureCmdOptionParse = function() return blocked and "blocked" or nil end
SecureActionButton_ShouldUseOnKeyDown = function(button)
    local value = button:GetAttribute("useOnKeyDown")
    if value ~= nil then return value end
    return keyDown
end
RegisterStateDriver = function(frame, state, condition)
    driverWrites = driverWrites + 1
    registerDriver(frame, state, condition)
end
C_Timer.NewTicker = function() error("group casting started a ticker") end
C_SpellBook.IsSpellKnown = function(id)
    spellReads = spellReads + 1
    return id == cast
end
C_Spell.IsSpellInRange = function(_, unit)
    rangeReads = rangeReads + 1
    return range[unit]
end
C_Secrets.ShouldAurasBeSecret = function() return restricted == true end
C_Secrets.ShouldSpellAuraBeSecret = function() return restricted == secret and secret or false end
C_UnitAuras.GetUnitAuraBySpellID = function(unit) return Read(member, unit) end
C_UnitAuras.GetPlayerAuraBySpellID = function() return Read(member, "player") end
C_UnitAuras.GetAuraDataBySpellName = function(unit) return Read(member, unit) end
GetInstanceInfo = function() return "World", instance end
UnitClass = function(unit)
    if unit == "party3" then return "Rogue", "ROGUE" end
    return class, class
end
UnitExists = function(unit) return unit ~= "party4" end
UnitIsConnected = function() return true end
UnitIsVisible = function() return true end
UnitPhaseReason = function(unit) return phase[unit] end
UnitIsDeadOrGhost = function() return false end
UnitInVehicle = function() return false end
UnitCanAssist = function() return true end
UnitInRange = function() return secret, secret end
IsResting = function() return resting end
IsMounted = function() return false end
IsInRaid = function() return raid end
GetNumSubgroupMembers = function() return 4 end
GetNumGroupMembers = function() return 4 end
UnitIsUnit = function(unit, other) return (unit == "raid1" and "player" or unit) == other end
local distanceUnavailable, distanceSquared = false, 100
UnitDistanceSquared = function(unit)
    if not distanceUnavailable then return nearby == unit and distanceSquared or 20000, true end
end
-- Trade (2) reaches about 10 yards, follow (4) 28.
CheckInteractDistance = function(unit, index)
    return nearby == unit and distanceSquared <= (index == 2 and 100 or index == 4 and 784 or 0)
end

local function Click(button, mouse, down)
    if button.PreClick then button:PreClick(mouse, down) end
    local spell, unit
    if not combat and mouse == "LeftButton" and down == SecureActionButton_ShouldUseOnKeyDown(button)
        and Secure.Read(button.attributes, "type", mouse, held) == "spell" then
        spell, unit = Secure.Read(button.attributes, "spell", mouse, held), button:GetAttribute("unit")
        throws = throws + 1
    end
    if button.PostClick then button:PostClick(mouse, down) end
    return spell, unit
end

local function Start(forever)
    NS.Client.isForever, NS.Client.modernEquipment = forever, not forever
    module.active = true
    module.config = { castGroupBuffs = true, spellIDs = "", items = "", mainHandItem = "", offHandItem = "",
        size = 38, spacing = 5, columns = 6, borderColor = "e8b855", point = 1, x = 0, y = 0, remindBeforeMinutes = 0 }
    module:Enable()
end

local function Check(forever)
    assert(NS.Defaults.suite.modules.buffReminders.castGroupBuffs == false, "group buff casting must be opt-in")
    class, cast = "MAGE", forever and 10157 or 1459
    member, range, phase = { player = true, party1 = true }, { party1 = true, party2 = true, party3 = true }, {}
    local driversBefore = driverWrites
    Start(forever)
    local key = assert(module.view.selfBuffButton, "group option must enable the existing bind with reminders off")
    assert(key.name == "MSUFSuiteSelfBuff" and key.template == "InsecureActionButtonTemplate" and key.clicks[1] == "AnyUp")
    assert(driverWrites == driversBefore + 1 and not key.OnUpdate, "the group bind added background state work")
    assert(not fixture.events.UNIT_AURA and not fixture.events.GROUP_ROSTER_UPDATE, "the standalone bind added aura or roster listeners")
    assert(Secure.Read(key.attributes, "type") == nil, "the bind armed itself before a press")
    local spell = forever and C_Spell.GetSpellName(cast) or cast
    local function ExpectGroup(button, unit)
        -- A key such as SHIFT-F still has its modifier down when the button acts.
        for _, modifier in ipairs(Secure.MODIFIERS) do
            held = modifier
            local actualSpell, actualUnit = Click(button, "LeftButton", false)
            assert(actualSpell == spell and actualUnit == unit,
                "the click did not use the expected spell and missing group member (modifier '" .. modifier .. "')")
            assert(not Secure.Read(button.attributes, "type", "LeftButton", held), "the button kept a group cast armed after a click")
        end
        held = ""
    end
    ExpectGroup(key, "party2")
    member.party1, member.party2 = nil, true
    ExpectGroup(key, "party1")
    range.party1 = secret
    local _, target = Click(key, "LeftButton", false)
    assert(target == (not forever and "party3" or nil), "secret range or a non-mana class was selected")
    range.party1, member.party3 = true, true
    member.party1 = secret
    assert(not Click(key, "LeftButton", false), "an unreadable aura was treated as missing")
    member.party1 = nil
    phase.party1 = 1
    assert(not Click(key, "LeftButton", false), "a phased member was selected")
    phase.party1 = nil
    restricted = true
    if forever then
        assert(not Click(key, "LeftButton", false), "restricted ranked auras were used")
    else
        ExpectGroup(key, "party1")
        -- The fixture has learned that 1459 is never withheld; another raid buff can be.
        class, cast = "SHAMAN", 462854
        assert(Click(key, "LeftButton", false) == cast, "a readable raid buff was not cast")
        restricted = secret
        assert(not Click(key, "LeftButton", false), "a per-spell restriction was treated as absence")
        class, cast = "MAGE", 1459
    end
    restricted = false
    resting = true
    module.config.hideResting = true
    module:Refresh()
    assert(not module.view.allowed, "fixture did not hide the reminder")
    ExpectGroup(key, "party1")
    resting = false

    -- Arenas and battlegrounds: no group cast until that area is on.
    for area, option in pairs({ arena = "showArena", pvp = "showBattleground" }) do
        instance = area
        module:Refresh()
        assert(not Click(key, "LeftButton", false), area .. ": a group cast while the area is off")
        module.config[option] = true
        module:Refresh()
        ExpectGroup(key, "party1")
        module.config[option] = false
    end
    instance = "none"
    module:Refresh()

    S.editMode, blocked = true, false
    assert(not Click(key, "LeftButton", false), "edit mode accepted a cast")
    S.editMode, blocked = false, true
    assert(not Click(key, "LeftButton", false), "a pet battle or vehicle key press accepted a cast")
    blocked = false
    local spellsBefore, aurasBefore, rangeBefore, throwsBefore = spellReads, auraReads, rangeReads, throws
    starting = true
    Fire("PLAYER_REGEN_DISABLED")
    assert(not Click(key, "LeftButton", false), "a press at combat start accepted a cast")
    combat, starting = true, false
    Fire("GROUP_ROSTER_UPDATE")
    Fire("UNIT_AURA", "party1")
    assert(not Click(key, "LeftButton", false), "a press in combat accepted a cast")
    assert(throws == throwsBefore and spellReads == spellsBefore and auraReads == aurasBefore and rangeReads == rangeBefore,
        "group casting read spells, auras, or range in combat")
    combat = false
    Fire("PLAYER_REGEN_ENABLED")
    ExpectGroup(key, "party1")

    module.config.groupBuff, module.config.classBuff = true, true
    module.config.raidBuffOverview, restricted = not forever, not forever
    module:Refresh()
    local icon = module.view.buttons[1]
    assert(icon.template == "InsecureActionButtonTemplate", "icon does not use the native out-of-combat action guard")
    assert(icon.shown, "missing group buff is not represented by a clickable icon")
    member.party1, member.party2 = true, nil
    Fire("GROUP_ROSTER_UPDATE")
    ExpectGroup(icon, "party2")
    keyDown = true
    local castAtStart = throws
    local actualSpell, actualUnit = Click(icon, "LeftButton", true)
    assert(actualSpell == spell and actualUnit == "party2", "click-down client setting lost group targeting")
    assert(not Click(icon, "LeftButton", false) and throws == castAtStart + 1, "one mouse click fired twice")
    ExpectGroup(key, "party2")
    keyDown = false
    fixture.runAfter()
    Click(icon, "RightButton", false)
    assert(not icon.shown, "right-click no longer dismisses group reminders")
    ExpectGroup(key, "party2")

    module.config.castGroupBuffs, module.config.groupBuff, module.config.raidBuffOverview = false, false, false
    restricted = false
    module:Refresh()
    assert(not Click(key, "LeftButton", false), "the opt-out left an active group cast")
    module:Disable()
    module.config.selfBuffKey = true
    member.player = nil
    module:Enable()
    local ownSpell, ownUnit = Click(key, "LeftButton", false)
    assert(ownSpell == spell and ownUnit == "player", "the opt-out changed the original self-buff bind")
    module:Disable()
    assert(not Click(key, "LeftButton", false), "a disabled module accepted a bound cast")
end

Check(false)
Check(true)

class, cast, nearby = "PRIEST", 10958, "party3"
member, range, phase = { player = true, party1 = true, party2 = true }, { party3 = true }, {}
Start(true)
local shadowKey = module.view.selfBuffButton
assert(not Click(shadowKey, "LeftButton", false), "the group key cast Shadow Protection before opt-in")
module.config.foreverShadowProtection = true
module:Refresh()
local shadow, target = Click(shadowKey, "LeftButton", false)
assert(shadow == C_Spell.GetSpellName(10958) and target == "party3", "the group key missed a non-mana class")
cast = 27683
shadow, target = Click(shadowKey, "LeftButton", false)
assert(shadow == C_Spell.GetSpellName(27683) and target == "player", "Prayer must cast around the player")
module:Disable()

class, cast = "MAGE", 23028
member, nearby = { player = true, party1 = true }, "party2"
Start(true)
local variant, recipient = Click(module.view.selfBuffButton, "LeftButton", false)
assert(variant == C_Spell.GetSpellName(cast) and recipient == "player", "the raid-wide group rank must cast around the player")
distanceUnavailable = true
variant, recipient = Click(module.view.selfBuffButton, "LeftButton", false)
assert(variant == C_Spell.GetSpellName(cast) and recipient == "player", "the raid-wide group rank needs a nearby fallback in instances")
distanceUnavailable = false
module:Disable()

class, cast, raid, nearby = "WARRIOR", 6673, true, "raid3"
member = { player = true }
Start(true)
local key = module.view.selfBuffButton
local spell, unit = Click(key, "LeftButton", false)
assert(spell == C_Spell.GetSpellName(cast) and unit == "player", "Forever Battle Shout must cast from the player")
nearby = "raid2"
spell, unit = Click(key, "LeftButton", false)
assert(spell and unit == "player", "Forever Battle Shout missed a nearby member of another raid subgroup")
distanceUnavailable = true
spell, unit = Click(key, "LeftButton", false)
assert(spell and unit == "player", "Forever Battle Shout needs a nearby fallback in instances")
distanceSquared = 900
assert(not Click(key, "LeftButton", false), "only the trade distance may prove 20-yard Battle Shout coverage")
module:Disable()
raid, nearby, distanceUnavailable, distanceSquared = false, "party2", false, 6400
Start(false)
spell, unit = Click(key, "LeftButton", false)
assert(spell == 6673 and unit == "player", "Retail Battle Shout missed a member within its radius")
distanceUnavailable = true
assert(not Click(key, "LeftButton", false), "an unproven distance counted as Retail Battle Shout coverage")
distanceSquared = 625
spell, unit = Click(key, "LeftButton", false)
assert(spell == 6673 and unit == "player", "Retail Battle Shout needs the follow distance fallback in instances")
module:Disable()

-- The self-buff key casts what the reminder shows.
local known, own = {}, {}
C_SpellBook.IsSpellKnown = function(id) return known[id] == true end
C_UnitAuras.GetPlayerAuraBySpellID = function(id) return own[id] end
C_SpecializationInfo = { GetSpecialization = function() return 1 end, GetSpecializationInfo = function() return 259 end }
local function StartSelf(forever, config)
    NS.Client.isForever, NS.Client.modernEquipment = forever, not forever
    config.selfBuffKey, config.remindBeforeMinutes = true, 1
    config.spellIDs, config.items, config.mainHandItem, config.offHandItem = "", "", "", ""
    config.size, config.spacing, config.columns, config.borderColor = 38, 5, 6, "e8b855"
    config.point, config.x, config.y = 1, 0, 0
    module.active, module.config = true, config
    module:Enable()
    return module.view.buttons[1], module.view.selfBuffButton
end
class = "ROGUE"
for _, case in ipairs({
    { "missing Amplifying", 381664, { [2823] = 3600 }, { 2823, 381664 } },
    { "expiring Amplifying", 381664, { [2823] = 3600, [381664] = 20 }, { 2823, 381664 } },
    { "missing Numbing", 5761, { [381637] = 3600 }, { 381637, 5761 } },
}) do
    known, own = { [381801] = true }, {}
    for _, id in ipairs(case[4]) do known[id] = true end
    for id, left in pairs(case[3]) do
        own[id] = { spellId = id, auraInstanceID = id, duration = 3600, expirationTime = GetTime() + left }
    end
    local icon, selfKey = StartSelf(false, { autoRoguePoisons = true })
    local pressed, target = Click(selfKey, "LeftButton", false)
    assert(icon.shown and Secure.Read(icon.attributes, "spell") == case[2], case[1] .. ": the icon must offer the second poison")
    assert(pressed == case[2] and target == "player", case[1] .. ": the key cast " .. tostring(pressed) .. " instead of the shown poison")
    held = "shift-"
    assert(Click(icon, "LeftButton", false) == case[2], case[1] .. ": the icon does not cast while a modifier is held")
    assert(not Secure.Read(icon.attributes, "type", "RightButton", held), case[1] .. ": the right click has an action")
    held = ""
    module:Disable()
end

-- Group reminders without group casting keep the key on the player's own missing buff.
C_UnitAuras.GetUnitAuraBySpellID = function(unit, id) if unit == "player" then return own[id] end end
C_UnitAuras.GetAuraDataBySpellName = function(unit, name) if unit == "player" then return own[name] end end
class = "PRIEST"
for _, forever in ipairs({ false, true }) do
    local id = forever and 1243 or 21562
    local ownBuff = forever and C_Spell.GetSpellName(id) or id
    known = { [id] = true }
    local function Press(config)
        local icon, selfKey = StartSelf(forever, config)
        local pressed, target = Click(selfKey, "LeftButton", false)
        module:Disable()
        return pressed, target, icon.entry
    end
    own = {}
    for _, group in ipairs({ false, true }) do
        local pressed, target, entry = Press({ classBuff = true, groupBuff = group })
        assert(entry.group == group and pressed == ownBuff and target == "player",
            "group reminders " .. tostring(group) .. ": the key did not cast the player's own missing buff")
    end
    assert(not Press({ classBuff = false, groupBuff = true }), "the key cast a buff the player does not want reminders for")
    restricted = forever or secret
    assert(not Press({ classBuff = true, groupBuff = true }), "the key cast while the player's auras are unknown")
    restricted = false
    own[ownBuff] = { spellId = id, auraInstanceID = 1 }
    local pressed, _, entry = Press({ classBuff = true, groupBuff = true })
    assert(entry.missingCount == 3 and not pressed, "a buff only allies miss triggered a self cast")
end
print("Retail and Forever group buff casting selected fresh recipients without adding combat or timer work")
