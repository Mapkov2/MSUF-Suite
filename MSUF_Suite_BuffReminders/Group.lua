local _, P = ...
local NS, S = P.NS, P.Suite
local R = P.BuffReminders
local Public = S.Public
local Clear = R.Clear
local CLASSES = { "DRUID", "MAGE", "PRIEST", "SHAMAN", "WARRIOR", "EVOKER" }
R.BUFF_CLASSES = CLASSES
-- Settings whose change forces a full group refresh.
local GROUP_OPTIONS = { "foreverTankThorns", "groupBuff", "classBuff", "otherClassBuffs", "healthstoneFromWarlock",
    "soulstoneOnAlly", "beaconOnAlly", "onlyInRange", "foreverShadowProtection" }
-- Member events arrive in bursts (buffing before a pull, a busy city, a
-- roster storm). They only mark their unit; one pass this much later
-- refreshes the marked units and the display once, without item counts.
local FLUSH_DELAY = 0.1
local RANGE_EVENT = "UNIT_IN_RANGE_UPDATE"
local RANGE_DELAY = 2
local RANGE_SQUARED = 40 * 40
-- CheckInteractDistance indexes: about 10 and 28 yards, readable where exact distance is withheld.
local TRADE_DISTANCE, FOLLOW_DISTANCE = 2, 4

function R.WantsGroup(self)
    local c = self.config
    return c.groupBuff == true or self.group.thornsSpell ~= nil
        or c.otherClassBuffs == true or c.healthstoneFromWarlock == true
        or c.soulstoneOnAlly == true or c.beaconOnAlly == true and not NS.Client.isForever or R.WantsAllies(self) or c.raidBuffOverview == true
end

-- The group options that read the members' auras (R.RefreshGroup), the ally
-- class reminders among them; only these follow the members' aura,
-- connection, flag and phase events. The other group options need the roster
-- alone.
function R.WantsMemberAuras(self)
    local c = self.config
    return c.groupBuff == true or self.group.thornsSpell ~= nil
        or c.soulstoneOnAlly == true or c.beaconOnAlly == true and not NS.Client.isForever or R.WantsAllies(self)
        or c.raidBuffOverview == true and self.group.unitList and #self.group.unitList > 1
end

local function NewRoster()
    return { units = {}, list = {} }
end

local function RosterTokens()
    local raid = IsInRaid()
    if not Public(raid) then return nil, 0 end
    local count
    if raid then count = GetNumGroupMembers() else count = GetNumSubgroupMembers() end
    if not Public(count) or type(count) ~= "number" then return nil, 0 end
    return raid and "raid" or "party", math.min(count, raid and 40 or 4)
end

-- The members are built into the idle one of two roster buffers, so a
-- rebuild can tell a changed membership apart without allocating.
local function FillRoster(roster)
    local units, list = roster.units, roster.list
    units.player = true
    list[1] = "player"
    local prefix, count = RosterTokens()
    for i = 1, count do
        local unit = prefix .. i
        local player = UnitIsUnit(unit, "player")
        if Public(player) and player == false then
            units[unit] = true
            list[#list + 1] = unit
        end
    end
end

-- The ready check needs the roster now, even when no aura rule watches it.
-- Do not change the unit filters or wait for the next roster refresh.
function R.ReadyRoster()
    local roster = NewRoster()
    FillRoster(roster)
    return roster.list
end

local function SameMembers(previous, roster)
    if not previous then return false end
    local count = 0
    for unit in pairs(previous) do
        if not roster.units[unit] then return false end
        count = count + 1
    end
    return count == #roster.list
end

-- Reuse the personal reminder's ranked spells even if its own toggle is off.
local thorns
local function TankThorns(config)
    if not NS.Client.isForever or not config.foreverTankThorns or R.PlayerClass() ~= "DRUID" then return end
    if not thorns then
        for _, def in ipairs(NS.BuffReminderClassReminders) do
            if def.key == "classThorns" then
                thorns = def.forever
                break
            end
        end
    end
    return R.RaidBuffCast(thorns)
end

-- Roster work is cold; individual member events refresh only their unit.
-- group.unitList ("player" first) is the unit filter of the member events.
function R.GroupRoster(self)
    local group = self.group
    local settings = group.settings or {}
    group.settings = settings
    for _, key in ipairs(GROUP_OPTIONS) do
        local enabled = self.config[key] == true
        if settings[key] ~= enabled then
            self.list.needsFullRefresh = true
            settings[key] = enabled
        end
    end
    local buffers = group.buffers or { NewRoster(), NewRoster() }
    group.buffers = buffers
    local roster = group.units == buffers[1].units and buffers[2] or buffers[1]
    Clear(roster.units)
    Clear(roster.list)
    local classes = group.classes or {}
    group.classes = classes
    Clear(classes)
    group.allies = R.WantsAllies(self)
    local spell = TankThorns(self.config)
    if spell ~= group.thornsSpell then
        group.thornsSpell = spell
        self.list.needsFullRefresh = true
        if not spell then self.notices.tankThorns = nil end
    end
    if R.WantsGroup(self) then FillRoster(roster) end
    if not SameMembers(group.units, roster) then
        group.listChanged = true
        self.list.needsFullRefresh = true
    end
    group.units, group.unitList = roster.units, roster.list
    local manaUnits
    if NS.Client.isForever then
        manaUnits = group.manaUnits or {}
        Clear(manaUnits)
    end
    group.manaUnits = manaUnits
    for unit in pairs(roster.units) do
        local _, class = UnitClass(unit)
        if Public(class) and type(class) == "string" then
            classes[class] = true
            if manaUnits then manaUnits[unit] = R.ManaClass(class) end
        end
    end
    -- Spell/class changes already compile the roster. Keep this selection
    -- off member aura events, which only need to refresh the cached buff.
    local class = self.config.groupBuff and R.PlayerClass()
    local buff = class and R.ClassBuff(class)
    group.buff = buff and R.RaidBuffCast(buff) and buff or nil
    local extras = R.ExtraClassBuffs(class, self.config)
    local activeExtras = group.extraBuffs
    if activeExtras then Clear(activeExtras) end
    if #extras > 0 then
        activeExtras = activeExtras or {}
        for _, extra in ipairs(extras) do
            if R.RaidBuffCast(extra) then activeExtras[#activeExtras + 1] = extra end
        end
        group.extraBuffs = activeExtras
    end
end

-- Combat end after a roster change in combat (Controller.lua
-- CompileAfterCombat): reads the roster and tells whether a class another
-- class's buff notice depends on (otherClassBuffs) came or went, or the group
-- itself, which the coverage row needs (raidBuffOverview): the only roster
-- inputs of the reminder list.
local hadClass = {}
function R.RosterChanged(self)
    local watched, classes = self.config.otherClassBuffs == true or self.config.raidBuffOverview == true, self.group.classes
    local overview = self.config.raidBuffOverview == true
    local grouped = overview and #self.group.unitList > 1
    for i = 1, #CLASSES do hadClass[i] = classes ~= nil and classes[CLASSES[i]] == true end
    R.GroupRoster(self)
    if not watched then return false end
    if overview and (#self.group.unitList > 1) ~= grouped then return true end
    classes = self.group.classes
    for i = 1, #CLASSES do
        if (classes[CLASSES[i]] == true) ~= hadClass[i] then return true end
    end
    return false
end

local function Eligible(unit)
    local exists, connected, visible, dead = UnitExists(unit), UnitIsConnected(unit), UnitIsVisible(unit), UnitIsDeadOrGhost(unit)
    return Public(exists) and exists == true and Public(connected) and connected == true
        and Public(visible) and visible == true and Public(dead) and dead == false
end

local function RangeEligible(unit)
    if not Eligible(unit) then return false end
    local phase = UnitPhaseReason(unit)
    return Public(phase) and phase == nil
end

-- nil where the client withholds the exact distance (instances).
local function WithinDistance(unit, squared)
    local distance, checked = UnitDistanceSquared(unit)
    if Public(checked) and checked == true and Public(distance) and type(distance) == "number" then
        return distance <= squared
    end
end

local function WithinInteract(unit, index)
    local nearby = CheckInteractDistance(unit, index)
    return Public(nearby) and nearby == true
end

local function SpellReaches(spellID, unit)
    local inRange = C_Spell.IsSpellInRange(spellID, unit)
    return Public(inRange) and inRange == true
end

-- A self-centered cast has no range and proves nothing.
local function AddProbe(probes, spellID)
    local ranged = C_Spell.SpellHasRange(spellID)
    if Public(ranged) and ranged == true then probes[#probes + 1] = spellID end
end

-- The ranged spells of the ally reminders, the same for every member until
-- the next full refresh. Forever's Soulstone spells only create the stone.
local function RangeProbes(self)
    local group = self.group
    local probes = group.rangeProbes or {}
    if probes.ready then return probes end
    group.rangeProbes, probes.ready = probes, true
    for _, entry in ipairs(self.list.entries) do
        if entry.group then AddProbe(probes, entry.id) end
    end
    if group.thornsSpell then AddProbe(probes, group.thornsSpell) end
    if group.beaconLightKnown then AddProbe(probes, R.BEACON_OF_LIGHT) end
    if group.beaconFaithKnown then AddProbe(probes, R.BEACON_OF_FAITH) end
    if group.soulstoneKnown and not NS.Client.isForever then AddProbe(probes, R.SOULSTONE_AURA) end
    return probes
end

-- UnitInRange is secret, so range is proven by distance, else by a reminder's
-- spell, else by the follow distance. nil: unavailable, perhaps without an
-- aura snapshot.
local function ReadMemberRange(self, unit)
    if unit == "player" or not RangeEligible(unit) then return nil end
    local within = WithinDistance(unit, RANGE_SQUARED)
    if within ~= nil then return within end
    local probes = RangeProbes(self)
    for i = 1, #probes do
        if SpellReaches(probes[i], unit) then return true end
    end
    return WithinInteract(unit, FOLLOW_DISTANCE)
end

-- A member entering or leaving sight changes which aura snapshots can count.
local function ReadRanges(self, recover)
    local units, range = self.group.unitList, self.group.range
    local changed = false
    for i = 2, #units do
        local unit = units[i]
        local before, inRange = range[unit], ReadMemberRange(self, unit)
        if before ~= inRange then
            range[unit], changed = inRange, true
            if recover and (before == nil or inRange == nil) then
                if self.config.raidBuffOverview then R.MarkRaidOverview(self, unit, RANGE_EVENT) end
                R.RefreshGroup(self, unit)
            end
        end
    end
    return changed
end

-- Keep the aura snapshot when a tank crosses the range boundary.
local function ShowThorns(self)
    local missing = self.group.thornsMissing
    if not self.config.onlyInRange or missing.player then return next(missing) ~= nil end
    local range = self.group.range
    if range then
        for unit in pairs(missing) do
            if range[unit] then return true end
        end
    end
    return false
end

-- The event keeps its unit and direction secret and fires on the edge itself.
-- One look at the roster RANGE_DELAY later finds a moving member clearly on
-- one side; an event during that wait asks for one more look.
local function RangePass(self)
    local group = self.group
    if not group.range or NS.IsCombatLocked() then return end
    if group.rangeMoved then
        group.rangeMoved = false
        group.rangePass:Request()
    end
    if ReadRanges(self, true) then
        if group.thornsSpell then self.notices.tankThorns = ShowThorns(self) end
        self:Update("visual")
    end
end

local function RangeChanged(self)
    local group = self.group
    if group.rangePass.pending then
        group.rangeMoved = true
    else
        group.rangePass:Request()
    end
end

local function HasRangeReminder(self)
    local group = self.group
    if group.thornsSpell or group.soulstoneKnown or group.beaconLightKnown or group.beaconFaithKnown then return true end
    for _, entry in ipairs(self.list.entries) do
        if entry.group then return true end
    end
    return false
end

function R.SyncRange(self, allowed)
    local group = self.group
    if allowed and self.config.onlyInRange and self.listen.aura == "group" and #group.unitList > 1
        and HasRangeReminder(self) then
        if group.range then return end
        group.range, group.rangeMoved = {}, false
        group.rangePass = self.context:Coalesce(RANGE_DELAY, RangePass)
        R.Listen(self, RANGE_EVENT, RangeChanged, group.unitList)
    elseif group.range then
        group.rangePass:Cancel()
        group.range = nil
        self.context:RemoveEvent(RANGE_EVENT)
    end
end

function R.CanRemindAlly(self)
    if not self.config.onlyInRange then return true end
    local range = self.group.range
    if range then
        for _, inRange in pairs(range) do
            if inRange == true then return true end
        end
    end
    return false
end

local function Listed(ids, id)
    for i = 1, #ids do
        if ids[i] == id then return true end
    end
    return false
end

-- Whether a member has one of the auras: true, false, or nil while that is
-- unknown. The lookups return nothing instead of raising while aura data is
-- restricted, which R.AurasRestricted reports.
--
-- The player's own Soulstone or Beacon, looked up by name with the PLAYER
-- filter: it selects the caster natively, also when another caster has the
-- same aura on this unit (no first-instance guess). A member that is
-- offline, out of sight or dead cannot be read and holds none (false), so
-- one such raid member does not silence that notice for everyone.
-- An ally reminder (ally) counts the other members only, and only its own
-- spells: Earth Shield on the shaman (Elemental Orbit, 383648) shares the
-- name of the ally spell 974. The roster holds the player as "player" alone
-- (FillRoster).
local function OwnAuraOn(unit, aliases, ally)
    if ally and unit == "player" then return false end
    if R.AurasRestricted() and not R.MatchReadable(aliases, NS.Client.isForever) then return nil end
    if not Eligible(unit) then return false end
    for i = 1, #aliases do
        local known, data = R.RankAura(unit, aliases[i], R.OWN_HELPFUL)
        if not known or not Public(data) then return nil end
        if data then
            if not ally then return true end
            local spellID = data.spellId
            if not Public(spellID) then return nil end
            if Listed(aliases, spellID) then return true end
        end
    end
    return false
end

-- The group buff on a member, by name for Forever's ranked buffs, else by
-- spell ID. A member that cannot be read is skipped (nil).
local function BuffOn(unit, aliases, ranked)
    if not Eligible(unit) then return nil end
    for i = 1, #aliases do
        local known, data = true, nil
        if ranked then
            known, data = R.RankAura(unit, aliases[i], R.HELPFUL)
        else
            data = C_UnitAuras.GetUnitAuraBySpellID(unit, aliases[i])
        end
        if not known or not Public(data) then return nil end
        if data then return true, data end
    end
    return false
end
local function GroupBuffReadable(aliases, ranked, checkSpell)
    -- Retail can expose a particular raid buff even with general aura
    -- restrictions. Forever's name lookup can match any rank of the aura.
    if not checkSpell or ranked or R.matchReads then return not R.AurasRestricted() or R.MatchReadable(aliases, ranked) end
    for _, spellID in ipairs(aliases) do
        local secret = C_Secrets.ShouldSpellAuraBeSecret(spellID)
        if not Public(secret) or secret ~= false then return false end
    end
    return true
end

function R.GroupBuffOn(unit, aliases, ranked, checkSpell)
    if GroupBuffReadable(aliases, ranked, checkSpell) then return BuffOn(unit, aliases, ranked) end
end

local function CastInRange(unit, spellID, radiusSquared)
    if not RangeEligible(unit) then return false end
    local friendly = UnitCanAssist("player", unit)
    if not Public(friendly) or friendly ~= true then return false end
    if radiusSquared then
        local within = WithinDistance(unit, radiusSquared)
        if within ~= nil then return within end
        -- Trade distance is a conservative check for Forever's 20-yard
        -- Battle Shout, follow distance for the 100-yard casts.
        return WithinInteract(unit, radiusSquared == 400 and TRADE_DISTANCE or FOLLOW_DISTANCE)
    end
    return SpellReaches(spellID, unit)
end

-- Resolve the current roster and auras at the click. A coalesced reminder
-- update may still describe the previous occupant of a party or raid slot.
function R.MissingGroupCastUnit(buff, spellID, includePlayer)
    local ranked = NS.Client.isForever
    if not GroupBuffReadable(buff.auras, ranked, true) then return end
    -- Forever's learned group ranks apply around the caster (SpellEffect
    -- implicit target 56, radius 100), as do the spells with castRadius.
    local radius = buff.castRadius or (buff.groupCasts and Listed(buff.groupCasts, spellID) and 100)
    local radiusSquared = radius and radius * radius
    local prefix, count = RosterTokens()
    for i = 1, count do
        local unit = prefix .. i
        local isPlayer = UnitIsUnit(unit, "player")
        if Public(isPlayer) and isPlayer == false then
            local _, class
            if buff.manaOnly then _, class = UnitClass(unit) end
            if (not buff.manaOnly or Public(class) and R.ManaClass(class)) and CastInRange(unit, spellID, radiusSquared)
                and BuffOn(unit, buff.auras, ranked) == false then
                return radiusSquared and "player" or unit
            end
        end
    end
    if includePlayer and BuffOn("player", buff.auras, ranked) == false then return "player" end
end

-- Whether the player's own aura is on no member: true, false, or nil while
-- a member is unknown. The members' answers are kept in group[key], or in
-- group.allyStates[key] for an ally reminder (ally).
local function OwnMissing(self, key, aliases, changedUnit, ally)
    local group = self.group
    local parent = ally and group.allyStates or group
    local states = parent[key] or {}
    parent[key] = states
    if changedUnit then
        states[changedUnit] = OwnAuraOn(changedUnit, aliases, ally)
    else
        Clear(states)
        for unit in pairs(group.units) do states[unit] = OwnAuraOn(unit, aliases, ally) end
    end
    local unknown = false
    for unit in pairs(group.units) do
        if states[unit] == true then return false end
        if states[unit] == nil then unknown = true end
    end
    if not unknown then return true end
end

local function SoulstoneKnown()
    if not NS.Client.isForever then return R.Known(R.SOULSTONE_AURA) end
    for _, id in ipairs(R.FOREVER_SOULSTONE_SPELLS) do if R.Known(id) then return true end end
    return false
end

local SOULSTONE, LIGHT, FAITH = { R.SOULSTONE_AURA }, { R.BEACON_OF_LIGHT }, { R.BEACON_OF_FAITH }
local function RefreshOwnBuffs(self, changedUnit)
    local c, group, notices = self.config, self.group, self.notices
    notices.soulstoneMissing, notices.beaconMissing = nil, nil
    local beacon = c.beaconOnAlly and not NS.Client.isForever
    if not (c.soulstoneOnAlly or beacon) then
        group.soulstoneKnown, group.beaconLightKnown, group.beaconFaithKnown = nil, nil, nil
        return
    end
    if not changedUnit then
        group.soulstoneKnown = c.soulstoneOnAlly and SoulstoneKnown() or false
        group.beaconLightKnown = beacon and R.Known(R.BEACON_OF_LIGHT) or false
        group.beaconFaithKnown = beacon and R.Known(R.BEACON_OF_FAITH) or false
    end
    if c.soulstoneOnAlly and group.soulstoneKnown then
        notices.soulstoneMissing = OwnMissing(self, "soulstonePresence", SOULSTONE, changedUnit)
    end
    if not beacon then return end
    if group.beaconLightKnown and OwnMissing(self, "beaconLightPresence", LIGHT, changedUnit) then
        notices.beaconMissing = true
    end
    if group.beaconFaithKnown and OwnMissing(self, "beaconFaithPresence", FAITH, changedUnit) then
        notices.beaconMissing = true
    end
end

-- The ally class reminders: each one's allyMissing says whether the player's
-- own aura is on no other member. Alone in the group, nobody can be buffed.
local function RefreshAllies(self, changedUnit)
    local entries = self.list.entries
    if not entries then return end
    local group = self.group
    local alone = #group.unitList < 2
    group.allyStates = group.allyStates or {}
    for _, entry in ipairs(entries) do
        local def = entry.ally
        if def then
            entry.allyMissing = not alone and OwnMissing(self, def.key, entry.aliases, changedUnit, true)
        end
    end
end

-- Present while the player's aura is on a member; nil while unknown.
function R.AllyPresent(entry)
    local missing = entry.allyMissing
    if missing == nil then return nil end
    return not missing
end

local function RefreshBuff(self, buff, states, changedUnit)
    if self.config.raidBuffOverview then
        local shared = R.RaidBuffPresence(self, buff)
        if shared then return shared end
    end
    states = states or {}
    local ranked = NS.Client.isForever
    local readable = GroupBuffReadable(buff.auras, ranked, self.config.castGroupBuffs)
    if changedUnit then
        if readable then
            states[changedUnit] = BuffOn(changedUnit, buff.auras, ranked)
        else
            states[changedUnit] = nil
        end
    else
        Clear(states)
        if readable then
            for unit in pairs(self.group.units) do states[unit] = BuffOn(unit, buff.auras, ranked) end
        end
    end
    return states
end

local function NeedsThorns(unit)
    local role = UnitGroupRolesAssigned(unit)
    if not Public(role) then return false end
    return role == "TANK" and R.GroupBuffOn(unit, thorns.auras, true) == false
end

-- Maintain a set of missing tanks. A member delta only reads that member.
local function CheckThorns(self, changedUnit)
    local group = self.group
    local missing = group.thornsMissing or {}
    group.thornsMissing = missing
    if changedUnit then
        missing[changedUnit] = NeedsThorns(changedUnit) or nil
    else
        Clear(missing)
        for unit in pairs(group.units) do
            if NeedsThorns(unit) then missing[unit] = true end
        end
    end
end

function R.RefreshGroup(self, changedUnit)
    local group = self.group
    local units = group.units
    if NS.IsCombatLocked() or not units then return end
    if changedUnit and not units[changedUnit] then return end
    RefreshOwnBuffs(self, changedUnit)
    if group.allies then RefreshAllies(self, changedUnit) end
    local config = self.config
    if config.raidBuffOverview then R.RefreshRaidOverview(self, changedUnit) end
    if not changedUnit and (config.onlyInRange or group.range) then
        R.SyncRange(self, true)
        local range = group.range
        if range then
            if group.rangeProbes then Clear(group.rangeProbes) end
            Clear(range)
            ReadRanges(self)
        end
    end
    if group.thornsSpell then
        CheckThorns(self, changedUnit)
        self.notices.tankThorns = ShowThorns(self)
    end
    if not config.groupBuff then return end
    local buff, extras = group.buff, group.extraBuffs
    if buff then group.presence = RefreshBuff(self, buff, group.presence, changedUnit) end
    if extras and #extras > 0 then
        local presence = group.extraPresence or {}
        group.extraPresence = presence
        for _, extra in ipairs(extras) do
            local aliases = extra.auras
            presence[aliases] = RefreshBuff(self, extra, presence[aliases], changedUnit)
        end
    end
end

-- The advance warning (remindBeforeMinutes) of the group buff entry follows
-- the player's own copy, as it does for the class buff without the group
-- option; the member count alone has no expiration. entry.own is the
-- player's aura record, kept apart so the group presence does not decide
-- which aura deltas need a fresh lookup. It is there only while the class buff
-- option keeps it current: ready checks read it (PreparationStatus.lua).
function R.OwnGroupBuffTiming(self, entry, fullRefresh, updateInfo)
    if entry.ally then return end
    if not self.config.classBuff then
        if entry.own then entry.own, entry.expiresAt, entry.totalDuration = nil, nil, nil end
        return
    end
    local own = entry.own
    if not own then
        own = {}
        entry.own = own
    end
    if own.aura ~= entry.aura or own.aliases ~= entry.aliases or own.ranked ~= entry.ranked then
        own.aura, own.aliases, own.ranked, own.present = entry.aura, entry.aliases, entry.ranked, nil
    end
    if fullRefresh or R.AuraChangeAffects(own, updateInfo) then
        own.present, own.auraInstanceID, own.expiresAt, own.instanceIDs, own.totalDuration = R.AuraPresent(own)
    end
    if own.present == true then
        entry.expiresAt, entry.totalDuration = own.expiresAt, own.totalDuration
    else
        entry.expiresAt, entry.totalDuration = nil, nil
    end
end

local function FirstMissing(self, presence, manaUnits)
    if self.config.classBuff and presence.player == false and (not manaUnits or manaUnits.player) then return "player" end
    local group, onlyInRange = self.group, self.config.onlyInRange
    for i = 2, #group.unitList do
        local unit = group.unitList[i]
        if presence[unit] == false and (not manaUnits or manaUnits[unit])
            and (not onlyInRange or group.range and group.range[unit] == true) then
            return unit
        end
    end
end

function R.BindGroupTarget(button, entry, unit)
    unit = unit or "player"
    if entry.boundUnit == unit then return end
    entry.boundUnit = unit
    button:SetAttribute("unit", unit)
end

function R.GroupPresent(self, entry)
    if entry.ally then
        if not R.CanRemindAlly(self) then return true end
        return R.AllyPresent(entry)
    end
    local group = self.group
    local presence = group.presence
    if R.EXTRA_CLASS_AURAS[entry.aliases] then
        presence = group.extraPresence and group.extraPresence[entry.aliases]
    end
    local manaUnits = entry.manaOnly and group.manaUnits
    local missing = 0
    if presence then
        local config = self.config
        local classBuff = config.classBuff
        if config.onlyInRange then
            if classBuff and presence.player == false and (not manaUnits or manaUnits.player) then missing = 1 end
            if group.range then
                for unit, inRange in pairs(group.range) do
                    if inRange == true and presence[unit] == false and (not manaUnits or manaUnits[unit]) then missing = missing + 1 end
                end
            end
        else
            for unit, present in pairs(presence) do
                if present == false and (unit ~= "player" or classBuff) and (not manaUnits or manaUnits[unit]) then missing = missing + 1 end
            end
        end
    end
    entry.missingCount = missing
    if entry.groupTarget and missing > 0 then return false, FirstMissing(self, presence, manaUnits) end
    return missing == 0
end

-- A join can expose the unit token before its class. Retry those tokens
-- only on the existing connection/phase/flag events, never on aura deltas.
local function ResolvedClass(group, dirty)
    for unit, memberChanged in pairs(dirty) do
        if memberChanged and group.manaUnits[unit] == nil and group.units[unit] then
            local _, class = UnitClass(unit)
            if Public(class) and type(class) == "string" then return true end
        end
    end
    return false
end

-- The pass runs only while the module is active (a context job).
local function Flush(self)
    local group = self.group
    local dirty = group.dirty
    if self.listen.suspended or NS.IsCombatLocked() then
        Clear(dirty)
        group.rosterDirty = false
        return
    end
    if group.rosterDirty or group.manaUnits and ResolvedClass(group, dirty) then
        -- Membership and newly readable classes can change buff coverage.
        group.rosterDirty = false
        Clear(dirty)
        self:Compile()
        self:Update("all")
        return
    end
    local range = group.range
    for unit, refreshRange in pairs(dirty) do
        dirty[unit] = nil
        if range and refreshRange and group.units[unit] then range[unit] = ReadMemberRange(self, unit) end
        R.RefreshGroup(self, unit)
    end
    self:Update("visual")
end

-- The set of marked members and the pass (a context job), made on first use.
local function NewDirty(self, group)
    local dirty = {}
    group.dirty = dirty
    group.pass = self.context:Coalesce(FLUSH_DELAY, Flush)
    return dirty
end

-- Marks one member for the next pass. Member events come in bursts, so the
-- common case only marks the unit.
function R.QueueMemberWork(self, unit, refreshRange)
    local group = self.group
    local dirty = group.dirty or NewDirty(self, group)
    if unit then dirty[unit] = dirty[unit] or refreshRange or false end
    group.pass:Request()
end

-- Marks the roster for the next pass, which recompiles.
function R.QueueRosterWork(self)
    local group = self.group
    if not group.dirty then NewDirty(self, group) end
    group.rosterDirty = true
    group.pass:Request()
end

function R.CancelGroupWork(self)
    local group = self.group
    if group.dirty then Clear(group.dirty) end
    group.rosterDirty = false
end
