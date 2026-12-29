local _, private = ...
local S = private.Suite
local Finite = S.Finite
local IsSecret = private.NS.IsSecret or function(value) return not S.Public(value) end
local RoleKey = private.RoleKey
local Kinds, PlateScope = private.NS.NameplateKinds, private.PlateScope
local views = Kinds.Views
-- The plate types whose NPCs take a type role color (Roles.Base): their own switches and context rules.
local ROLE_SCOPES = { "enemy", "neutral" }
local allowedFor = {}
-- lieutenants: the lieutenant levels seen in this context. Lieutenants of
-- one instance can differ in level, so it is a set; learnedLieutenant tells
-- the plate owner that a new level arrived (Roles.Classify).
local Roles = { quests = {}, pendingQuests = {}, lieutenants = {}, learnedLieutenant = false, allowedFor = allowedFor }
private.Roles = Roles

-- The first result of a unit query, or nil while it is restricted.
local function Read(api, ...)
    local value = api(...)
    if not IsSecret(value) then return value end
end

local function Level(unit)
    local level = Read(UnitEffectiveLevel, unit)
    if not Finite(level) then
        level = Read(UnitLevel, unit)
    elseif level == -1 and private.NS.Client.isForever then
        -- Forever can report an unknown effective level for an ordinary high-level enemy.
        local actual = Read(UnitLevel, unit)
        if Finite(actual) and actual > 0 then level = actual end
    end
    if Finite(level) then return level end
end

-- Whether plates of a type can show the unit frames' NPC colors: in a name MSUF's own text paints, or with
-- enemyUnitFrameColors as the type roles and as the type color of enemies shown by name only.
local function ShowsNPCColors(scope)
    local c = views[scope]
    if c[Kinds.Side[scope]] and private.NS.NameplateText.UsesSharedFont(c) then return true end
    if scope == "friendlyNpc" or c.enemyUnitFrameColors ~= true then return false end
    return Kinds.Skinned[scope] and c.enemyRoleColors
        or scope == "enemy" and c.enemyPlateNameOnly and c.enemyPlateNameTypeColor
end

-- npcColors: the NPC colors the plates were painted with, nil while no plate type can show them. True when they changed.
function Roles.ReadNPCColors()
    local bridge, previous = private.NS.HostBridge, Roles.npcColors
    local shown = ShowsNPCColors("enemy") or ShowsNPCColors("neutral") or ShowsNPCColors("friendlyNpc")
    Roles.npcColors = shown and bridge.NPCColoring() and bridge.NPCColorKey() or nil
    return Roles.npcColors ~= previous
end

function Roles.Configure()
    Roles.ReadNPCColors()
    Roles.RefreshContext()
end

local IN_COMBAT = { inCombat = true }

local function WantsQuests()
    for _, scope in ipairs(Kinds.List) do
        local c, side = views[scope], Kinds.Side[scope]
        if Kinds.Skinned[scope] and c[side] and (c[side .. "QuestMarker"] or side == "enemy" and c.enemyRoleColors
            and c.enemyQuestColors and c.enemyQuestEnabled ~= false) then return true end
    end
    return false
end

function Roles.SyncQuestEvents(module, callback, metadata)
    local quest = WantsQuests()
    if module.usesQuests ~= quest then Roles.ClearQuest() end
    module.usesQuests = quest
    local listen = quest or metadata or false
    if listen == (module.questListening or false) then return end
    module.questListening = listen
    if listen then
        module.context:Event("QUEST_LOG_UPDATE", callback, IN_COMBAT)
    else
        module.context:RemoveEvent("QUEST_LOG_UPDATE")
    end
end

-- The other tanks of the player's group (unit tokens), read on group and role
-- events only. Threat events then ask at most these units per plate. Returns
-- a key that changes whenever the list does.
local otherTanks, RAID_UNITS, PARTY_UNITS = {}, {}, {}
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end
for i = 1, 4 do PARTY_UNITS[i] = "party" .. i end

local function ReadOtherTanks()
    for i = #otherTanks, 1, -1 do otherTanks[i] = nil end
    local raid = Read(IsInRaid) == true
    local units = raid and RAID_UNITS or PARTY_UNITS
    for i = 1, #units do
        local unit = units[i]
        -- partyN never names the player; raidN can.
        if Read(UnitExists, unit) == true and (not raid or Read(UnitIsUnit, unit, "player") ~= true)
            and Read(UnitGroupRolesAssigned, unit) == "TANK" then
            otherTanks[#otherTanks + 1] = unit
        end
    end
    return table.concat(otherTanks)
end

-- World/group changes are infrequent. Never rediscover this context per plate
-- health update. LFG scaling uses the same reference level as EQoL. Returns
-- true when a fact the plate colors depend on changed.
function Roles.RefreshContext(event)
    local known, wasInside = Roles.contextKnown, Roles.inInstance
    local wasAllowed, wasInstanced, wasTank, wasGrouped, wasReference, wasTanks =
        Roles.allowed, Roles.instanced, Roles.tank, Roles.grouped, Roles.reference, Roles.otherTanks
    local wasEnemy, wasNeutral = allowedFor.enemy, allowedFor.neutral
    local _, instanceType = IsInInstance()
    local public = S.Public(instanceType)
    Roles.inInstance = not public or instanceType ~= "none"
    Roles.inGroupInstance = public and (instanceType == "party" or instanceType == "raid")
    Roles.instanced = public and (instanceType == "party" or instanceType == "raid" or instanceType == "scenario")
    local pvp = Read(C_PvP.GetZonePVPInfo)
    -- Zone PvP flags describe the outdoor zone and can remain "combat" while
    -- inside a party/raid/scenario instance. Instance type is authoritative.
    local zoneAllowed = public and instanceType ~= "pvp" and instanceType ~= "arena"
        and (Roles.instanced or pvp ~= "arena" and pvp ~= "combat" and pvp ~= "ffapvp")
    -- Roles.allowed: some plate type takes type roles here; allowedFor holds each type's answer.
    Roles.allowed, Roles.tank = false, Read(PlayerUtil.IsPlayerEffectivelyTank) == true
    Roles.grouped = Read(UnitInParty, "player") == true or Read(IsInRaid) == true
    local tankMode = false
    for _, scope in ipairs(ROLE_SCOPES) do
        local c = views[scope]
        local allowed = zoneAllowed and ((Roles.instanced and c.enemyColorsInDungeons ~= false)
            or (not Roles.instanced and c.enemyColorsOutside ~= false)) or false
        allowedFor[scope] = allowed
        Roles.allowed = Roles.allowed or allowed
        tankMode = tankMode or c.enemyTankMode and c.enemyOtherTankEnabled ~= false
    end
    -- Only a tank in a group with tank mode on asks for the others.
    local wantsTanks = Roles.tank and Roles.grouped and tankMode
    Roles.otherTanks = wantsTanks and ReadOtherTanks() or nil
    if not wantsTanks then for i = #otherTanks, 1, -1 do otherTanks[i] = nil end end
    Roles.reference = Level("player")
    if Roles.instanced then
        local _, _, _, _, _, _, _, _, _, lfg = GetInstanceInfo()
        if S.Public(lfg) and lfg then
            local expansion = Read(GetMaximumExpansionLevel)
            local maximum = expansion and Read(GetMaxLevelForExpansionLevel, expansion)
            if S.Finite(maximum) then Roles.reference = maximum end
        end
    end
    -- A settings refresh (no event) and a new world or zone start over, even with the same facts. Any other event, a
    -- subzone or a change of role for example, keeps the lieutenant levels until one of these facts changes.
    local fresh = not event or event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA"
    if not known or fresh or wasInside ~= Roles.inInstance or wasInstanced ~= Roles.instanced
        or wasReference ~= Roles.reference then
        for level in pairs(Roles.lieutenants) do Roles.lieutenants[level] = nil end
        Roles.learnedLieutenant = false
    end
    Roles.contextKnown = true
    -- Friendly NPC Name only uses world names inside instances (CVars.lua).
    if known and wasInside ~= Roles.inInstance then private.CVars.InstanceChanged() end
    return not known or wasAllowed ~= Roles.allowed or wasInstanced ~= Roles.instanced
        or wasEnemy ~= allowedFor.enemy or wasNeutral ~= allowedFor.neutral
        or wasTank ~= Roles.tank or wasGrouped ~= Roles.grouped or wasReference ~= Roles.reference
        or wasTanks ~= Roles.otherTanks
end

local lastTipTime, lastTipUnit, lastTipInfo

function Roles.ClearQuest(unit)
    if unit then
        Roles.quests[unit], Roles.pendingQuests[unit] = nil, nil
        if lastTipUnit == unit then lastTipTime, lastTipUnit, lastTipInfo = nil, nil, nil end
    else
        for key in pairs(Roles.quests) do Roles.quests[key] = nil end
        for key in pairs(Roles.pendingQuests) do Roles.pendingQuests[key] = nil end
        lastTipTime, lastTipUnit, lastTipInfo = nil, nil, nil
    end
end

function Roles.TakeTooltip(unit)
    if lastTipUnit == unit and lastTipInfo ~= nil and lastTipTime == GetTime() then
        local info = lastTipInfo
        lastTipTime, lastTipUnit, lastTipInfo = nil, nil, nil
        return info
    end
end

local function PendingQuest(unit)
    Roles.pendingQuests[unit] = true
    return nil
end

function Roles.RetryQuests()
    if not next(Roles.pendingQuests) then return false end
    Roles.ClearQuest()
    return true
end

local function Incomplete(text, remaining)
    if not S.Public(text) or type(text) ~= "string" then return nil end
    local have, need = text:match("(%d+)%s*/%s*(%d+)")
    if have then
        have, need = tonumber(have), tonumber(need)
        if have >= need then return false end
        if remaining then return true, tostring(need - have) end
        return true
    end
    local percent = text:match("(%d+[.,]?%d*)%s*%%")
    if not percent then return true end
    local progress = tonumber(percent) or tonumber((percent:gsub(",", ".")))
    if progress >= 100 then return false end
    if remaining then return true, (100 - progress) .. "%" end
    return true
end
Roles.QuestObjectiveIncomplete = Incomplete

-- Tooltip lines distinguish our unfinished objectives from completed
-- objectives and party quests. nil while a line is restricted.
local function TooltipQuest(info)
    local types = Enum.TooltipDataLineType
    local player, ours = Read(UnitName, "player"), true
    for _, line in ipairs(info.lines) do
        if not S.Public(line) then return nil end
        if type(line) == "table" then
            if not S.Public(line.type) then return nil end
            if line.type == types.QuestTitle then ours = true
            elseif line.type == types.QuestPlayer then
                ours = S.Public(line.leftText) and player ~= nil and line.leftText == player
            elseif ours and line.type == types.QuestObjective then
                local incomplete = Incomplete(line.leftText)
                if incomplete == nil then return nil end
                if incomplete then return true end
            end
        end
    end
    return false
end

function Roles.Quest(unit)
    -- EQoL scans world quest objectives only. No tooltip work in dungeons.
    if Roles.inInstance or Roles.pendingQuests[unit] then return nil end
    if Roles.quests[unit] ~= nil then return Roles.quests[unit] end
    if Read(C_Secrets.ShouldUnitIdentityBeSecret, unit) ~= false then return PendingQuest(unit) end
    -- Direct API is a cheap negative gate.
    local related = Read(C_QuestLog.UnitIsRelatedToActiveQuest, unit)
    if related == false then
        Roles.quests[unit] = false
        return false
    end
    local raw = C_TooltipInfo.GetUnit(unit)
    local info = not IsSecret(raw) and raw or nil
    lastTipTime, lastTipUnit, lastTipInfo = GetTime(), unit, info
    if type(info) ~= "table" or not S.Public(info.lines) or type(info.lines) ~= "table" then
        if type(related) == "boolean" then
            Roles.quests[unit] = related
            return related
        end
        return PendingQuest(unit) -- not a cached absent objective
    end
    local found = TooltipQuest(info)
    if found == nil then return PendingQuest(unit) end
    Roles.quests[unit] = found
    return found
end

-- Blizzard's rule (CompactUnitFrame_IsOnThreatListWithPlayer,
-- CompactUnitFrame.lua:565-572 on live, ptr2 and forever): on the list while
-- the player has a threat status on the unit. Read here directly: that body
-- compares the status, which is secret while threat values are restricted
-- (UnitDetailedThreatSituation, SecretWhenUnitThreatValuesRestricted in
-- UnitDocumentation.lua), and from addon code the compare throws. A secret
-- status is unknown: not on the list, as before.
local function OnThreatList(unit)
    local _, status = UnitDetailedThreatSituation("player", unit)
    return not IsSecret(status) and status ~= nil
end

-- Blizzard live CompactUnitFrame_GetThreatSituation: tanks use lead status
-- (0 = safe); damage/healers use regular status (3 = taking aggro).
local function Threat(uf, unit)
    if not Roles.grouped then return nil end
    local explicit = uf.explicitThreatSituation
    if Finite(explicit) and explicit > 0 then return explicit end
    local displayed = uf.displayedUnit
    if not IsSecret(displayed) and type(displayed) == "string" then unit = displayed end
    local options = uf.optionTable
    local usePlayer = not IsSecret(options) and type(options) == "table"
        and not IsSecret(options.usePlayerForAggroHighlightThreat)
        and options.usePlayerForAggroHighlightThreat == true
    local status
    if usePlayer then
        status = (Roles.tank and UnitThreatLeadSituation or UnitThreatSituation)("player", unit)
    else
        status = UnitThreatSituation(unit)
    end
    if not IsSecret(status) and type(status) == "number" and status - status == 0 and status > 0 then
        return status
    end
end

-- Another tank of the group tanks the unit (EQoL 13.8 "other tank" color).
-- A restricted (secret) answer counts as not tanking, like OnThreatList.
local function HeldByOtherTank(unit)
    for i = 1, #otherTanks do
        local tanking = UnitDetailedThreatSituation(otherTanks[i], unit)
        if not IsSecret(tanking) and tanking == true then return true end
    end
    return false
end

-- The unit's type role (Boss, Miniboss, Trivial, Caster, Melee) or nil.
-- Level, classification and power display change it; threat never does.
-- An elite one level above a lieutenant seen in this context is a boss; a
-- newly seen lieutenant level sets learnedLieutenant, so the plates
-- classified before it are classified again.
function Roles.Classify(unit, classification, cachedLevel)
    if Read(UnitIsBossMob, unit) == true or classification == "worldboss" then return "Boss" end
    if classification == "elite" or classification == "rare" or classification == "rareelite" then
        local level, reference = cachedLevel or Level(unit), Roles.reference
        if Read(UnitIsLieutenant, unit) == true or (level and reference and level == reference + 1) then
            if level and not Roles.lieutenants[level] then
                Roles.lieutenants[level] = true
                Roles.learnedLieutenant = true
            end
            return "Miniboss"
        end
        if level == -1 or (level and reference and level == reference + 2)
            or (level and Roles.lieutenants[level - 1]) then return "Boss" end
        if not Roles.instanced then return "Miniboss" end
    end
    if classification == "trivial" or classification == "minus" or Read(UnitIsTrivial, unit) == true then
        return "Trivial"
    end
    if classification ~= nil and classification ~= "normal" and classification ~= "elite"
        and classification ~= "rare" and classification ~= "rareelite" then return nil end
    local mana = Enum.PowerType.Mana
    -- Match Platynator's Jundies classifier: mana capability takes precedence
    -- over the displayed power type, which can differ on NPCs.
    local usesMana = Read(UnitHasPowerType, unit, mana)
    if type(usesMana) == "boolean" then return usesMana and "Caster" or "Melee" end
    local power, token = UnitPowerType(unit)
    -- These results can be restricted independently. Keep any public hint.
    if IsSecret(power) then power = nil end
    if IsSecret(token) then token = nil end
    if token == "MANA" or power == mana then return "Caster" end
    -- A restricted or absent power hint cannot identify a caster. EQoL's
    -- normal-NPC rule falls back to melee in this case as well.
    return "Melee"
end

-- The parts of an enemy NPC's color role that threat cannot change, stored
-- in facts: eligible (the plate takes a role color at all), focus, neutral
-- (the reaction rule, whose threat-list part stays live) and rest (the role
-- below the threat rules: Tapped, Quest or the type role; false for none).
-- Read on plate setup and on flag, level, classification and quest changes.
function Roles.Base(facts, unit, uf, kind, scope, isFocus)
    facts.eligible, facts.focus, facts.neutral, facts.rest = false, false, false, false
    facts.questNeutral, facts.npcHex = nil, nil
    scope = scope or PlateScope(uf)
    local c = scope and views[scope]
    if not allowedFor[scope] or not c.enemyRoleColors then return end
    kind = kind or private.NS.NameplateExtensions.UnitKind(uf, unit)
    if kind ~= "enemyNpc" and kind ~= "neutralNpc" then return end
    local controlled = UnitPlayerControlled(unit)
    if not IsSecret(controlled) and controlled == true then return end
    if Read(UnitIsDead, unit) == true or Read(UnitIsConnected, unit) == false then return end
    facts.eligible = true
    if c.enemyFocusEnabled ~= false and (isFocus == true or isFocus == nil and Read(UnitIsUnit, unit, "focus") == true) then
        facts.focus = true
        return
    end
    if Read(UnitIsTapDenied, unit) == true then
        facts.rest = c.enemyTappedEnabled ~= false and "Tapped"
    elseif c.enemyQuestColors and c.enemyQuestEnabled ~= false and facts.quest == true then
        facts.rest = "Quest"
        if c.questReactionColors then facts.questNeutral = kind == "neutralNpc" end
        return
    elseif kind == "neutralNpc" then
        facts.neutral = true
    elseif Read(UnitCanAttack, "player", unit) ~= false then
        local role = facts.kind
        facts.rest = role and c[RoleKey[role].enabled] ~= false and role
    end
    -- The type roles' fill when the plates share the unit frames' NPC colors.
    if Roles.npcColors and c.enemyUnitFrameColors == true and (facts.neutral or facts.rest) then
        local npcKind = private.NS.HostBridge.UnitNPCKind(unit)
        facts.npcHex = npcKind and private.NS.HostBridge.NPCKindHex(npcKind) or nil
    end
end

-- The color role of a plate from its facts and the current threat. Threat
-- events call only this.
function Roles.Get(facts, unit, uf)
    if not facts.eligible then return nil end
    if facts.focus then return "Focus" end
    local c = views[PlateScope(uf)]
    -- A secret threat value only removes the threat override. It must not
    -- suppress the ordinary NPC role color.
    local threat = Threat(uf, unit)
    if c.enemyTankMode and Roles.tank then
        if not threat and OnThreatList(unit) then return "TankMode" end
        if otherTanks[1] and c.enemyOtherTankEnabled ~= false and HeldByOtherTank(unit) then return "OtherTank" end
    end
    if threat then
        local role = threat >= 3 and "ThreatLost" or "ThreatWarning"
        -- Native level 2 is orange in both the ordinary threat state and
        -- the tank's lead state. Keep the combined legacy warning by default.
        if threat == 2 and c.enemyThreatTransitionEnabled then role = "ThreatTransition" end
        if c[RoleKey[role].enabled] ~= false then return role end
        return nil
    end
    if facts.neutral then
        return not OnThreatList(unit) and c.enemyNeutralEnabled ~= false and "Neutral" or nil
    end
    return facts.rest or nil
end

function Roles.Marker(unit, classification)
    if classification == "worldboss" then return "boss" end
    if classification == "rare" then return "rare" end
    if classification ~= "elite" and classification ~= "rareelite" then return nil end
    local level = Level(unit)
    if level == -1 or (level and Roles.reference and level == Roles.reference + 2) then return "boss", level end
    return "elite", level
end
