-- What a ready check and the planner's preparation row say about group reminders, on both clients: the player's own
-- copy while its reminder is on, nothing about it once that reminder is off, and an ally reminder by its own answer.
-- The shipped reminder module evaluates the auras, PreparationStatus.lua reads its entries. In an arena or battleground a
-- kind that is off there is not missing.
-- usage: lua suite_buff_reminders_ready_check_contract.lua <root>
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
-- Only the widgets and the Suite stand-in: every login below loads the module's files anew.
local fixture = dofile(root .. "/tools/tests/suite_buff_reminders_contract.lua")
local NS, S = fixture.namespace.NS, fixture.namespace.Suite
local TimerContext = Support.ModuleTimers(root, S, NS)
local function eq(a, b, label) assert(a == b, label .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end

local INTELLECT, BRONZE, SOURCE = 1459, 364342, 369459
local NAMES = { [INTELLECT] = "Arcane Intellect", [BRONZE] = "Blessing of the Bronze", [SOURCE] = "Source of Magic" }
local class, known, auras, instance, now, place = {}, {}, {}, 0, 1000, "party"
local module, events, waiting

local function Yes() return true end
local function No() return false end
GetTime = function() return now end
NS.IsCombatLocked, NS.InCombat, S.editMode = No, No, false
C_Secrets.ShouldAurasBeSecret, C_Secrets.ShouldSpellAuraBeSecret = No, No
C_Secrets.GetSpellAuraSecrecy = function(id) return C_Secrets.ShouldSpellAuraBeSecret(id) and 2 or 0 end
C_UnitAuras.GetPlayerAuraBySpellID = function(id) return auras.player[id] end
C_UnitAuras.GetUnitAuraBySpellID = function(unit, id) return auras[unit][id] end
C_UnitAuras.GetAuraDataBySpellName = function(unit, name)
    for _, aura in pairs(auras[unit]) do if aura.name == name then return aura end end
end
C_SpellBook.IsSpellKnown = function(id) return known[id] == true end
C_SpellBook.IsSpellInSpellBook, C_SpellBook.IsSpellKnownOrInSpellBook = C_SpellBook.IsSpellKnown, C_SpellBook.IsSpellKnown
C_Spell.GetSpellName = function(id) return NAMES[id] or "Spell " .. id end
UnitClass = function(unit) return class[unit], class[unit] end
UnitExists = function(unit) return class[unit] ~= nil end
UnitIsUnit = function(unit, other) return unit == other end
UnitIsConnected, UnitIsVisible, IsInGroup = Yes, Yes, Yes
UnitIsDeadOrGhost, UnitInVehicle, UnitOnTaxi, IsMounted, IsResting, IsInRaid = No, No, No, No, No, No
GetNumGroupMembers, GetNumSubgroupMembers = function() return 2 end, function() return 1 end
GetInstanceInfo = function() return "Place", place, 1, "", 0, 0, false, 1 end
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function() end }
S.Finite = function(value) return type(value) == "number" end
S.PublicText = function(text) return type(text) == "string" and text ~= "" and text or nil end
S.ReadInfoSource = function() return 1 end
S.instances = {}
assert(loadfile(root .. "/MSUF_Suite_Modules/PreparationStatus.lua"))("MSUF_Suite_Modules", { NS = NS, Suite = S })

-- The member pass (0.1 seconds) runs at once; longer waits (the advance warning) stay out of the way.
C_Timer.After = function(delay, callback) if delay < 1 then waiting[#waiting + 1] = callback end end
local function Settle()
    while waiting[1] do table.remove(waiting, 1)() end
end

-- An event reaches the module while it is registered, a unit event for the registered units only.
local function Fire(event, unit, ...)
    local entry = events[event]
    local units = entry and entry.units
    local heard = entry and (not units or units == unit)
    for _, wanted in ipairs(type(units) == "table" and units or {}) do heard = heard or wanted == unit end
    if heard then entry.callback(module, event, unit, ...) end
    Settle()
end

local function Gain(unit, spellID, seconds)
    instance = instance + 1
    local aura = { spellId = spellID, name = NAMES[spellID], icon = 1, auraInstanceID = instance,
        expirationTime = now + (seconds or 3600), duration = 3600 }
    auras[unit][spellID] = aura
    Fire("UNIT_AURA", unit, { addedAuras = { aura } })
end

local function Lose(unit, spellID)
    local aura = auras[unit][spellID]
    auras[unit][spellID] = nil
    Fire("UNIT_AURA", unit, { removedAuraInstanceIDs = { aura.auraInstanceID } })
end

local function Enable(settings)
    if module.active then module:Disable() end
    module.config = { classBuff = true, groupBuff = true, readyCheckIssues = true, spellIDs = "", items = "",
        mainHandItem = "", offHandItem = "", instancesOnly = false, hideMounted = true, size = 38, spacing = 5, columns = 6,
        borderColor = "e8b855", point = 1, x = 0, y = 0, remindBeforeMinutes = 5 }
    for key, value in pairs(settings or {}) do module.config[key] = value end
    module.active = true
    module:Enable()
    Settle()
end

local function Login(playerClass, spells, settings)
    local registered = {}
    events, waiting = registered, {}
    Support.Load(root, "MSUF_Suite_BuffReminders", { NS = NS, Suite = S }, nil, { ["Bootstrap.lua"] = true })
    module = testModule
    module.context = TimerContext("buffReminders", module, {
        Event = function(_, event, callback, _, units) registered[event] = { callback = callback, units = units } end,
        RemoveEvent = function(_, event) registered[event] = nil end,
    })
    class = { player = playerClass, party1 = "PRIEST" }
    known, auras = {}, { player = {}, party1 = {} }
    for _, id in ipairs(spells) do known[id] = true end
    Enable(settings)
end

-- The menu writes the option, then the module refreshes.
local function Switch(key, value)
    module.config[key] = value
    module:Refresh()
    Settle()
end

-- note: the text of the ready check note; missing, unknown: the counts in the planner's row, "ready" without one.
local ROW = "%d missing buffs · 0 empty supplies · %d unavailable checks"
local function Says(note, missing, label, unknown)
    eq(S.ReadyCheckPreparation(), note, label .. ", ready check note")
    local row = S.PlanningReadiness()[1]
    eq(row.detail, ROW:format(missing, unknown or 0), label .. ", planner")
    eq(row.status, missing > 0 and "missing" or unknown and "unknown" or "ready", label .. ", planner status")
end

local function OwnCopy(client)
    Login("MAGE", { INTELLECT })
    Says("Missing Arcane Intellect", 1, client .. "the own copy is missing")
    Gain("player", INTELLECT)
    Says(nil, 0, client .. "only a member misses the buff")
    eq(module.view.shown, 1, client .. "the reminder for that member")

    -- Switched off while the own copy was missing, then everyone is buffed.
    Login("MAGE", { INTELLECT })
    Switch("classBuff", false)
    Gain("player", INTELLECT)
    Gain("party1", INTELLECT)
    local entry = module.list.entries[1]
    assert(entry.group and entry.present == true and module.view.shown == 0, client .. "everyone has the buff")
    Says(nil, 0, client .. "own reminder off, everyone has the buff")
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "SPELLS_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do
        Fire(event)
        Says(nil, 0, client .. "own reminder off, after " .. event)
    end

    -- Switched on again it reads the copy the player has now, not the one from before.
    Gain("player", INTELLECT, 1200)
    Switch("classBuff", true)
    Says(nil, 0, client .. "own reminder on again")
    eq(entry.expiresAt, now + 1200, client .. "the advance warning of the new copy")
    Switch("classBuff", false)
    eq(entry.expiresAt, nil, client .. "an advance warning without the own reminder")
    Lose("player", INTELLECT)
    Says(nil, 0, client .. "own reminder off, the own copy ran out")
    Switch("classBuff", true)
    Says("Missing Arcane Intellect", 1, client .. "own reminder on again without the buff")

    Enable({ classBuff = false })
    Says(nil, 0, client .. "a profile without the own reminder")

    -- A copy the client withholds is unknown, neither missing nor there.
    C_Secrets.ShouldAurasBeSecret, C_Secrets.ShouldSpellAuraBeSecret = Yes, Yes
    Enable()
    Says(nil, 0, client .. "withheld auras", 1)
    -- A buff flagged as never secret is read in a battleground that is on, and only there.
    C_Secrets.ShouldSpellAuraBeSecret = function(id) return id ~= INTELLECT end
    Enable()
    Says(nil, 0, client .. "withheld auras in a dungeon", 1)
    place = "pvp"
    for _, casting in ipairs({ false, true }) do
        Login("MAGE", { INTELLECT }, { showBattleground = true, castGroupBuffs = casting })
        -- Forever's name lookup can match any rank, so it stays unknown there.
        if NS.Client.isForever then Says(nil, 0, client .. "a ranked buff in a match", 1)
        else
            Says("Missing Arcane Intellect", 1, client .. "a buff that is never withheld")
            eq(module.list.entries[1].missingCount, 2, client .. "members missing a buff that is never withheld")
            Gain("party1", INTELLECT)
            eq(module.list.entries[1].missingCount, 1, client .. "a member got a buff that is never withheld")
        end
    end
    place, C_Secrets.ShouldAurasBeSecret, C_Secrets.ShouldSpellAuraBeSecret = "party", No, No
end

-- A kind that is off in this arena or battleground is not missing there, in the note and in the planner's row. What the
-- other areas say does not change.
local function Consumables()
    local function Case(where, settings, note, label)
        place = where
        local all = { classBuff = false, groupBuff = false, autoFood = true, showArena = true, showBattleground = true }
        for key, value in pairs(settings) do all[key] = value end
        Login("MAGE", { INTELLECT }, all)
        Says(note, note and 1 or 0, where .. ", " .. label)
    end
    for where, own in pairs({ arena = "consumable_showArena", pvp = "consumable_showBattleground" }) do
        Case(where, { [own] = false }, nil, "consumables off")
        Case(where, { [own] = true }, "Missing Food", "consumables on")
    end
    Case("none", { consumable_showWorld = false }, "Missing Food", "consumables off")
    place = "party"
end

-- An ally reminder is a group entry too, answered by the player's aura on the ally. Without the class buff in front of
-- it, it takes over that entry's record.
local function AllyReminder()
    Login("EVOKER", { BRONZE, SOURCE }, { classReminders = true })
    Gain("party1", SOURCE)
    Says("Missing Blessing of the Bronze", 1, "the own Blessing is missing")
    Switch("groupBuff", false)
    Switch("classBuff", false)
    local entries = module.list.entries
    assert(#entries == 1 and entries[1].ally and entries[1].present == true, "Source of Magic is on the ally")
    Says(nil, 0, "Source of Magic is on the ally")
    Lose("party1", SOURCE)
    eq(module.view.shown, 1, "the reminder for Source of Magic")
    Says("Missing Source of Magic", 1, "the ally lost Source of Magic")
    -- Source of Magic is flagged as never secret: a running match still tells it. An ally buff that is withheld is unknown.
    local settings = { classReminders = true, groupBuff = false, classBuff = false, showBattleground = true }
    C_Secrets.ShouldAurasBeSecret = Yes
    Enable(settings)
    Says(nil, 0, "a withheld ally buff in a dungeon", 1)
    place = "pvp"
    Enable(settings)
    Says("Missing Source of Magic", 1, "an ally buff that is never withheld")
    C_Secrets.ShouldSpellAuraBeSecret = Yes
    Login("EVOKER", { BRONZE, SOURCE }, settings)
    Says(nil, 0, "a withheld ally buff", 1)
    place, C_Secrets.ShouldAurasBeSecret, C_Secrets.ShouldSpellAuraBeSecret = "party", No, No
end

NS.Client.isForever, NS.Client.modernEquipment = false, true
OwnCopy("Retail: ")
AllyReminder()
Consumables()
NS.Client.isForever, NS.Client.modernEquipment = true, false
NS.Client.ForeverBuild = function() end
OwnCopy("Forever: ")
module:Disable()

print("Buff reminders at a ready check: own copy, switched off own reminder, profile change and ally reminder passed")
