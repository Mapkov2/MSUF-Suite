-- Buff reminders: the areas ("Where they show") follow a difficulty that
-- changes inside the instance. A keystone started in a Mythic dungeon turns
-- difficulty 23 into 8 without a loading screen or a new zone; the client says
-- so with PLAYER_DIFFICULTY_CHANGED. The event is followed only while an area
-- a difficulty can lead to is switched off, and a fight reads nothing.
-- Arenas and battlegrounds start switched off. A match withholds every aura but
-- the ones Blizzard flags as never secret, also out of combat.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local function eq(a, b, label) assert(a == b, label .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
local function No() return false end
local function Nothing() end

local function Widget()
    local w = { shown = false, attributes = {} }
    function w:SetScript(name, callback) self[name] = callback end
    function w:SetAttribute(key, value) self.attributes[key] = value end
    function w:GetAttribute(key) return self.attributes[key] end
    function w:CreateTexture() return Widget() end
    function w:CreateFontString() return Widget() end
    function w:SetShown(value) self.shown = value end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:GetFrameLevel() return 1 end
    for _, name in ipairs({ "SetTexCoord", "SetColorTexture", "SetVertexColor", "SetDrawLayer", "SetAllPoints", "SetText",
        "SetTexture", "SetDesaturated", "SetAlpha", "RegisterForClicks", "SetPoint", "ClearAllPoints", "SetSize",
        "SetFrameLevel", "SetTextColor", "SetWidth", "SetHeight" }) do
        w[name] = Nothing
    end
    return w
end
UIParent, GameTooltip, CreateFrame = Widget(), Widget(), Widget
RegisterStateDriver, UnregisterStateDriver = Nothing, Nothing

-- The player: a warrior whose main hand lacks its oil and whose own buff 777
-- is missing. Auras are withheld in combat and in a running keystone, the
-- enchant of a weapon is not.
local combat, keystone, place, places = false, false, nil, 0
-- match: the PvP match runs (its restriction is active). known: the player's spells; worn: their auras.
local match, known, worn, auraReads = false, {}, {}, 0
local NEVER_SECRET = { [6673] = true, [2823] = true, [315584] = true, [8679] = true, [381664] = true }
local DIFFICULTIES = {
    [1] = { "Normal", "party" }, [2] = { "Heroic", "party", true },
    [23] = { "Mythic", "party", true, false, false, true }, [8] = { "Mythic Keystone", "party", true, true },
    [14] = { "Normal", "raid" }, [15] = { "Heroic", "raid", false, false, true }, [16] = { "Mythic", "raid", true, false, false, true },
    arena = { "", "arena" }, pvp = { "", "pvp" },
    [5] = { "10 Player (Heroic)", "raid", true, false, false, false, 3 }, [9] = { "40 Player", "raid", true }, [242] = { "20 Player", "raid", true },
}
GetDifficultyInfo = function(id)
    local d = DIFFICULTIES[id]
    if d then return d[1], d[2], d[3] or false, d[4] or false, d[5] or false, d[6] or false, d[7], false end
end
GetInstanceInfo = function()
    places = places + 1
    local d = DIFFICULTIES[place]
    if not d then return "World", "none", 0, "", 0, 0, false, 0 end
    return "Instance", d[2], type(place) == "number" and place or 0, d[1], 5, 0, false, 2660
end
DifficultyUtil = { ID = { DungeonTimewalker = 24, RaidTimewalker = 33 } }
C_ChallengeMode = { IsChallengeModeActive = function() return keystone end, GetMapTable = function() return {} end, GetMapUIInfo = Nothing }
Enum = { SpellBookSpellBank = { Player = 0, Pet = 1 }, PowerType = { Mana = 0 },
    ItemClass = { Consumable = 0 }, ItemConsumableSubclass = { Fooddrink = 5 },
    AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 },
    AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2 },
    SecrecyLevel = { NeverSecret = 0, AlwaysSecret = 1, ContextuallySecret = 2 } }
Constants = { InventoryConstants = { NumBagSlots = 4 } }
C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end, IsSpellInSpellBook = No }
C_Spell = { GetSpellName = function(id) return "Spell " .. id end, GetSpellTexture = function(id) return id end }
C_SpecializationInfo = { GetSpecialization = function() return 1 end, GetSpecializationInfo = function() return 71 end }
C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemID = Nothing }
C_Item = { IsItemDataCachedByID = function() return true end, GetItemCount = function() return 0 end, GetItemIconByID = function(id) return id end,
    GetItemInfoInstant = function(id) return id, "Weapon", "Sword", "INVTYPE_WEAPON", 0, 2, 0 end }
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = Nothing }
C_Secrets = { ShouldAurasBeSecret = function() return combat or keystone or match end,
    ShouldSpellAuraBeSecret = function(id) return (combat or keystone or match) and not NEVER_SECRET[id] end,
    GetSpellAuraSecrecy = function(id) return NEVER_SECRET[id] and 0 or 2 end }
-- RequiresNonSecretAura: a withheld aura is no value, exactly like a missing one.
local function Worn(id)
    auraReads = auraReads + 1
    if not worn[id] or C_Secrets.ShouldSpellAuraBeSecret(id) then return end
    local left = type(worn[id]) == "number" and worn[id] -- seconds of an hour
    return { spellId = id, auraInstanceID = id, duration = left and 3600 or 0, expirationTime = left and GetTime() + left or 0 }
end
C_UnitAuras = { GetPlayerAuraBySpellID = Worn, GetUnitAuraBySpellID = function(_, id) return Worn(id) end,
    GetAuraDataBySpellName = function(_, name) return Worn(tonumber(name:match("%d+"))) end }
C_Timer = { After = Nothing }
GetTime = function() return 100 end
UnitClass = function() return "Warrior", "WARRIOR" end
UnitIsUnit = function(unit, other) return unit == other end
UnitExists = function(unit) return unit == "player" end
UnitOnTaxi, UnitIsDeadOrGhost, UnitInVehicle, IsMounted, IsResting, IsInRaid = No, No, No, No, No, No
GetNumSubgroupMembers = function() return 0 end
GetInventoryItemID = function() return 900001 end

-- Loads the shipped module on one client. The client delivers an event only to
-- a frame that registered it, so Fire says whether anybody heard it.
local function Client(isForever)
    local config, catalog = Support.CatalogDefaults(root, "buffReminders", nil, { isForever = isForever })
    local client, events, module, compiles = {}, {}, nil, 0
    local S = {
        PixelUnit = function() return 1 end, Public = catalog.Public, Text = catalog.Text, RGB = function() return 1, 1, 1 end,
        Install = function(_, installed) module = installed end, SetFont = Nothing, SetStyledFont = Nothing,
        RegisterOwnedMover = Nothing, editMode = false,
        ResolveFont = function(value) return value end,
        CreateFrame = function(...) return CreateFrame(...) end,
        CreateTexture = function(parent, ...) return parent:CreateTexture(...) end,
        CreateFontString = function(parent, ...) return parent:CreateFontString(...) end,
    }
    local NS = { Safety = Support.LoadPlatform(root).Safety, IsCombatLocked = function() return combat end, InCombat = function() return combat end,
        Client = { isForever = isForever, modernEquipment = not isForever, ForeverBuild = Nothing, SupportsEvent = function() return true end },
        AnchorPoints = catalog.AnchorPoints, BuffReminderClassReminders = catalog.BuffReminderClassReminders,
        BuffReminderDemons = catalog.BuffReminderDemons, Dispatch = function(callback, ...) return callback(...) end }
    catalog.Defaults = {}
    catalog.FinalizeCatalog()
    NS.Defaults, NS.IconShapeIds = catalog.Defaults, catalog.IconShapeIds
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", NS)
    Support.IconSampling(root, S)
    Support.SquareShape(root, NS)
    local private = Support.Load(root, "MSUF_Suite_BuffReminders", { NS = NS, Suite = S }, nil, { ["Bootstrap.lua"] = true })
    local compile = module.Compile
    module.Compile = function(...)
        compiles = compiles + 1
        return compile(...)
    end
    module.context = Support.ModuleTimers(root, S, NS)("buffReminders", module, {
        Event = function(_, event, callback, _, unit) events[event] = { callback, unit } end,
        RemoveEvent = function(_, event) events[event] = nil end,
    })
    client.module, client.events, client.R = module, events, private.BuffReminders
    function client.Fire(event, ...)
        local heard = events[event]
        if not heard or type(heard[2]) == "string" and heard[2] ~= ... then return false end
        heard[1](module, event, ...)
        return true
    end
    -- Enters `difficulty` through a loading screen, with every other automatic reminder off.
    function client.Enter(difficulty, choices)
        if module.active then module:Disable() end
        module.config = {}
        for key, value in pairs(config) do module.config[key] = value end
        for key in pairs(config) do
            if key:find("^forever") or key:find("^auto") or key == "classBuff" then module.config[key] = false end
        end
        module.config.mainHandItem, module.config.spellIDs = "243738", "777"
        for key, value in pairs(choices) do module.config[key] = value end
        combat, keystone, place, module.active = false, false, difficulty, true
        module:Enable()
        client.Fire("PLAYER_ENTERING_WORLD")
        places, compiles = 0, 0
    end
    function client.Shown()
        local shown = {}
        for index, button in ipairs(module.view.buttons) do
            local entry = module.list.entries[index]
            if entry and button.shown then
                shown[#shown + 1] = entry.slot and "oil" or entry.id == 6673 and "shout" or entry.poison and "poison" or "buff"
            end
        end
        return table.concat(shown, "+")
    end
    function client.Compiles() return compiles end
    -- The difficulty changes in place, and the events the client sends along with it.
    function client.Switch(difficulty)
        place = difficulty
        client.Fire("PLAYER_DIFFICULTY_CHANGED")
        client.Fire("UPDATE_INSTANCE_INFO")
    end
    return client
end

for _, name in ipairs({ "Mainline", "Forever" }) do
    local client = Client(name == "Forever")
    local module = client.module
    local function Case(from, choices, before, to, after, label)
        client.Enter(from, choices)
        eq(client.Shown(), before, name .. ", " .. label .. ", on entering")
        client.Switch(to)
        eq(client.Shown(), after, name .. ", " .. label .. ", after the difficulty changed")
        eq(client.Compiles(), 0, name .. ", " .. label .. ": the change compiled the list again")
    end
    -- One switch for all reminders, and one for a single kind of them.
    Case(1, { showDungeonNormal = false }, "", 2, "buff+oil", "Normal dungeons off, Heroic on")
    Case(1, { showDungeonHeroic = false }, "buff+oil", 2, "", "Normal dungeons on, Heroic off")
    Case(1, { consumable_showDungeonHeroic = false }, "buff+oil", 2, "buff", "consumables off in Heroic dungeons")
    Case(1, { personal_showDungeonNormal = false }, "oil", 2, "buff+oil", "personal reminders off in Normal dungeons")
    Case(14, { showRaidNormal = false }, "", 15, "buff+oil", "Normal raids off, Heroic on")
    Case(15, { showRaidMythic = false }, "buff+oil", 16, "", "Heroic raids on, Mythic off")
    Case(14, { showRaidHeroic = false }, "buff+oil", 15, "", "Normal raids on, Heroic off")
    Case(14, { showRaidHeroic = false }, "buff+oil", 5, "", "legacy Heroic raid, Heroic off")
    -- Forever marks its raids isHeroic for their lockout; they are Normal raids.
    Case(9, { showRaidNormal = false }, "", 242, "", "Forever raids follow the Normal switch")
    Case(9, { showRaidHeroic = false }, "buff+oil", 242, "buff+oil", "Forever raids ignore the Heroic switch")

    -- Nobody listens for a choice the difficulty cannot change: with every
    -- area on, and with only the open world or scenarios off.
    for label, choices in pairs({ default = {}, world = { showWorld = false, class_showWorld = false },
        scenarios = { personal_showScenarios = false } }) do
        client.Enter(1, choices)
        eq(client.events.PLAYER_DIFFICULTY_CHANGED, nil, name .. ": the difficulty is followed for nothing (" .. label .. ")")
    end
    -- The choice made in the menu and taken back.
    module.config.class_showTimewalking = false
    module:Refresh()
    assert(client.events.PLAYER_DIFFICULTY_CHANGED, name .. ": an area switched off does not follow the difficulty")
    module.config.class_showTimewalking = true
    module:Refresh()
    eq(client.events.PLAYER_DIFFICULTY_CHANGED, nil, name .. ": the difficulty is followed after the area is on again")

    -- A fight reads no instance; its end shows the new difficulty's choice.
    client.Enter(1, { showDungeonHeroic = false })
    client.Fire("PLAYER_REGEN_DISABLED")
    combat = true
    client.Switch(2)
    eq(places, 0, name .. ": the difficulty was read in combat")
    combat = false
    client.Fire("PLAYER_REGEN_ENABLED")
    eq(client.Shown(), "", name .. ": the combat end missed the new difficulty")
    client.Switch(1)
    eq(client.Shown(), "buff+oil", name .. ": the difficulty is not followed after a fight")
    module:Disable()
    eq(next(client.events), nil, name .. ": disabled, the module still listens")
end

-- A keystone. The start hides the auras, so the oil is what can remain.
local client = Client(false)
local function StartKeystone()
    keystone = true
    client.Switch(8)
    client.Fire("CHALLENGE_MODE_START", 503)
    client.Fire("UNIT_AURA", "player", { isFullUpdate = true })
end
for cover = 1, 3 do -- "Before a keystone starts, buffs must last": the default and both others
    local label = "keystone cover " .. cover
    client.Enter(23, { showMythicPlus = false, keystoneCover = cover })
    eq(client.Shown(), "buff+oil", label .. ": Mythic dungeons are on")
    StartKeystone()
    eq(client.Shown(), "", label .. ": Mythic+ is off, and the started keystone kept a reminder")
    client.Enter(23, { showDungeonMythic = false, keystoneCover = cover })
    eq(client.Shown(), "", label .. ": Mythic dungeons are off")
    StartKeystone()
    eq(client.Shown(), "oil", label .. ": Mythic+ is on, and the started keystone shows nothing")
    client.Enter(23, { consumable_showMythicPlus = false, keystoneCover = cover })
    StartKeystone()
    assert(not client.Shown():find("oil"), label .. ": consumables are off in Mythic+")
end
-- The active state can follow the start event late. A difficulty event in
-- between must not bring the longer warning before a keystone back.
client.Enter(23, { showDungeonHeroic = false, keystoneCover = 3, keystoneMinutes = 30, remindBeforeMinutes = 5 })
eq(client.R.Threshold(client.module), 1800, "before the keystone the longer warning counts")
client.Fire("CHALLENGE_MODE_START", 503)
eq(client.R.Threshold(client.module), 300, "the started keystone keeps the longer warning")
client.Switch(8)
eq(client.R.Threshold(client.module), 300, "the difficulty event forgot the started keystone")
-- "Class buff warning (seconds)" gives way before a keystone only while the chosen coverage sets the time itself.
do
    local maps = C_ChallengeMode.GetMapTable
    known = { [6673] = true }
    local function Warns(place, general, class, left, cover, expected, label)
        worn = { [6673] = left }
        client.Enter(place, { classBuff = true, spellIDs = "", mainHandItem = "", remindBeforeMinutes = general,
            personalBuffWarningSeconds = class, keystoneCover = cover, keystoneMinutes = 10 })
        eq(client.Shown(), expected and "shout" or "", label .. ", " .. left .. " s left")
    end
    for place, name in pairs({ [2] = "Heroic", [23] = "Mythic without a key, normal warning time" }) do
        Warns(place, 3, 30, 120, 1, false, name .. ", 3 min and 30 s")
        Warns(place, 3, 30, 25, 1, true, name .. ", 3 min and 30 s")
        Warns(place, 0, 60, 40, 1, true, name .. ", only missing buffs and 60 s")
    end
    Warns(23, 3, 30, 120, 2, false, "the dungeon's timer, which is unknown")
    Warns(23, 3, 30, 500, 3, true, "10 minutes before a keystone")
    C_ChallengeMode.GetMapTable = function() return { 503 } end
    C_ChallengeMode.GetMapUIInfo = function() return "Dungeon", 503, 1800, 1, 1, 2660 end
    Warns(23, 3, 30, 500, 2, true, "the dungeon's timer of 30 minutes")
    C_ChallengeMode.GetMapTable, C_ChallengeMode.GetMapUIInfo, known, worn = maps, Nothing, {}, {}
end
-- A raid buff the client never withholds stays unread in a keystone, also with the PvP areas on.
known = { [6673] = true }
for _, on in ipairs({ false, true }) do
    client.Enter(23, { classBuff = true, showArena = on, showBattleground = on })
    eq(client.Shown(), "shout+buff+oil", "before the keystone starts")
    StartKeystone()
    eq(client.Shown(), "oil", "the PvP reads reached a keystone, PvP areas on: " .. tostring(on))
end
known = {}

-- Arenas and battlegrounds: each has its own switch, off until the player turns it on.
local RESTRICTION, TYPE, STATE = "ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType, Enum.AddOnRestrictionState
-- What UNIT_AURA carries while auras are withheld: nothing may look inside.
local SECRET = setmetatable({}, { __index = function(_, key) error("a secret payload was read: " .. tostring(key)) end })
issecretvalue = function(value) return rawequal(value, SECRET) end
for _, name in ipairs({ "Mainline", "Forever" }) do
    local forever = name == "Forever"
    local pvp = Client(forever)
    local module, defaults = pvp.module, nil
    local function Shows(area, choices, expected, label)
        pvp.Enter(area, choices)
        eq(pvp.Shown(), expected, name .. ", " .. area .. ", " .. label)
    end
    known, worn = { [6673] = true }, {}
    for _, area in ipairs({ "arena", "pvp" }) do Shows(area, {}, "", "a default profile") end
    defaults = module.config
    assert(defaults.showArena == false and defaults.showBattleground == false, name .. ": the PvP areas are not off by default")
    eq(pvp.events[RESTRICTION], nil, name .. ": the match restriction is followed with both areas off")
    -- Retail's PvP instances disable flasks, food, runes and oils: that kind starts off there, Forever's starts on.
    local items = forever and "+oil" or ""
    eq(defaults.consumable_showBattleground, forever, name .. ": the consumables' own battleground choice")
    Shows("pvp", { showBattleground = true, classBuff = true }, "shout+buff" .. items, "battlegrounds on")
    Shows("pvp", { showBattleground = true, consumable_showBattleground = true }, "buff+oil", "battlegrounds on, consumables chosen")
    Shows("pvp", { showBattleground = true, personal_showBattleground = false, classBuff = true }, "shout" .. items, "personal reminders off")
    Shows("pvp", { showArena = true }, "", "only arenas on")
    Shows("arena", { showBattleground = true }, "", "only battlegrounds on")
    Shows("arena", { showArena = true, class_showArena = true, classBuff = true }, "shout+buff" .. items, "arenas on")
    Shows("pvp", { showBattleground = true, instancesOnly = true }, "", "only dungeons and raids")

    -- The switch in the menu, inside the battleground.
    Shows("pvp", { classBuff = true }, "", "before the choice")
    module.config.showBattleground = true
    module:Refresh()
    eq(pvp.Shown(), "shout+buff" .. items, name .. ": the choice made in the battleground")
    module.config.showBattleground = false
    module:Refresh()
    eq(pvp.Shown(), "", name .. ": the choice taken back in the battleground")
    eq(pvp.events[RESTRICTION], nil, name .. ": the match restriction is still followed")

    -- The match withholds the auras. Retail's raid buff stays readable, an ordinary buff never reads as missing.
    -- Forever looks its ranks up by name, which cannot tell a withheld rank from a missing one.
    pvp.Enter("pvp", { showBattleground = true, classBuff = true })
    eq(pvp.Shown(), "shout+buff" .. items, name .. ": before the match")
    assert(pvp.Fire(RESTRICTION, TYPE.PvPMatch, STATE.Activating), name .. ": the match restriction is not followed")
    match = true
    pvp.Fire("UNIT_AURA", "player", SECRET)
    local running = (forever and "" or "shout") .. items
    running = running:gsub("^%+", "")
    eq(pvp.Shown(), running, name .. ": in the running match")
    worn[6673] = true
    pvp.Fire("UNIT_AURA", "player", SECRET)
    eq(pvp.Shown(), forever and "oil" or "", name .. ": the raid buff cast in the running match")
    worn[6673] = nil

    -- A fight reads nothing; its end reads again while the match still runs.
    pvp.Fire("PLAYER_REGEN_DISABLED")
    combat, auraReads, places = true, 0, 0
    pvp.Fire("UNIT_AURA", "player", SECRET)
    pvp.Fire(RESTRICTION, TYPE.Combat, STATE.Active)
    pvp.Fire(RESTRICTION, TYPE.PvPMatch, STATE.Inactive)
    combat = false
    pvp.Fire(RESTRICTION, TYPE.PvPMatch, STATE.Inactive)
    eq(auraReads + places, 0, name .. ": a fight in a battleground read auras or the instance")
    pvp.Fire("PLAYER_REGEN_ENABLED")
    eq(pvp.Shown(), running, name .. ": after the fight")

    -- The match ends: the lifted restriction reads everything again, any other restriction reads nothing.
    auraReads = 0
    pvp.Fire(RESTRICTION, TYPE.Combat, STATE.Inactive)
    pvp.Fire(RESTRICTION, TYPE.PvPMatch, STATE.Active)
    eq(auraReads, 0, name .. ": an unrelated restriction read auras")
    match = false
    pvp.Fire(RESTRICTION, TYPE.PvPMatch, STATE.Inactive)
    eq(pvp.Shown(), "shout+buff" .. items, name .. ": after the match")

    -- The match withholds the auras from the door on (the preparation area).
    match = true
    -- With the area off nothing is read for it.
    auraReads = 0
    Shows("pvp", { classBuff = true }, "", "withheld on entering, off")
    eq(auraReads, 0, name .. ": a battleground that is off read auras")
    Shows("pvp", { showBattleground = true, classBuff = true }, running, "withheld on entering")
    match = false
    module:Disable()
    eq(next(pvp.events), nil, name .. ": disabled, the module still listens")
end

-- Retail's other raid buffs, with the auras Blizzard flags (SpellMisc 12.1.7.71586): a variant that no player casts
-- (432778, 432661) is withheld and must not silence the buff.
do
    local player = UnitClass
    for class, id in pairs({ MAGE = 1459, DRUID = 1126, PRIEST = 21562, SHAMAN = 462854 }) do
        local client = Client(false)
        UnitClass = function() return class, class end
        NEVER_SECRET[id], known, worn, match = true, { [id] = true }, {}, true
        client.Enter("arena", { showArena = true, classBuff = true, spellIDs = "", mainHandItem = "" })
        eq(client.Shown(), "buff", class .. ": the raid buff is missing in the arena match")
        worn[id] = true
        client.Fire("UNIT_AURA", "player", SECRET)
        eq(client.Shown(), "", class .. ": the raid buff was cast in the arena match")
        NEVER_SECRET[id] = nil
    end
    UnitClass, known, worn, match = player, {}, {}, false
end

-- Rogue poisons are flagged as never secret too: a running match still tells the missing ones.
do
    local rogue, player, spec = Client(false), UnitClass, C_SpecializationInfo.GetSpecializationInfo
    UnitClass = function() return "Rogue", "ROGUE" end
    C_SpecializationInfo.GetSpecializationInfo = function() return 260 end
    known, worn = { [2823] = true, [315584] = true, [3408] = true }, { [3408] = true }
    NEVER_SECRET[3408], NEVER_SECRET[5761], NEVER_SECRET[381637] = true, true, true
    rogue.Enter("arena", { showArena = true, autoRoguePoisons = true, spellIDs = "", mainHandItem = "" })
    eq(rogue.Shown(), "poison", "the lethal poison is missing before the arena match")
    match = true
    rogue.Fire("UNIT_AURA", "player", SECRET)
    eq(rogue.Shown(), "poison", "the lethal poison is missing in the arena match")
    worn[315584] = true
    rogue.Fire("UNIT_AURA", "player", SECRET)
    eq(rogue.Shown(), "", "the poison applied in the arena match")
    match, NEVER_SECRET[3408], worn[3408] = false, nil, nil
    rogue = Client(false)
    match = true
    rogue.Enter("arena", { showArena = true, autoRoguePoisons = true, spellIDs = "", mainHandItem = "" })
    eq(rogue.Shown(), "", "a poison kind with a withheld aura read as missing")
    match, UnitClass, C_SpecializationInfo.GetSpecializationInfo, known, worn = false, player, spec, {}, {}
end
-- "Cast missing group buffs" in a running keystone, between two pulls: the raid buff of a party member who lost it.
-- The same variants are withheld there and must not keep the buff unknown.
do
    local player, exists, members, unitAura = UnitClass, UnitExists, GetNumSubgroupMembers, C_UnitAuras.GetUnitAuraBySpellID
    local lost = false
    UnitExists = function(unit) return unit == "player" or unit == "party1" end
    UnitIsConnected, UnitIsVisible, UnitCanAssist = function() return true end, function() return true end, function() return true end
    UnitDistanceSquared, UnitPhaseReason = function() return 100, true end, Nothing
    GetNumSubgroupMembers, C_Spell.IsSpellInRange = function() return 1 end, function() return true end
    SecureCmdOptionParse = Nothing
    C_UnitAuras.GetUnitAuraBySpellID = function(unit, id)
        if unit ~= "party1" or not lost then return Worn(id) end
    end
    for class, id in pairs({ MAGE = 1459, DRUID = 1126, PRIEST = 21562, WARRIOR = 6673 }) do
        local client = Client(false)
        UnitClass = function() return class, class end
        NEVER_SECRET[id], known, worn, lost = true, { [id] = true }, { [id] = true }, false
        client.Enter(23, { groupBuff = true, castGroupBuffs = true, spellIDs = "", mainHandItem = "" })
        keystone = true
        client.Switch(8)
        client.Fire("CHALLENGE_MODE_START", 503)
        local key = client.module.view.selfBuffButton
        local function Press()
            key:PreClick("LeftButton", false)
            local spell = key.attributes["*type1"] == "spell" and key.attributes["*spell1"] or nil
            key:PostClick("LeftButton", false)
            return spell
        end
        eq(client.Shown(), "", class .. ": everyone has the raid buff in the running keystone")
        eq(Press(), nil, class .. ": the key casts a raid buff nobody lacks")
        client.Fire("PLAYER_REGEN_DISABLED")
        lost = true
        client.Fire("PLAYER_REGEN_ENABLED")
        assert(client.module.view.buttons[1].shown, class .. ": no reminder for the member who lost the raid buff in a running keystone")
        eq(Press(), id, class .. ": the key casts nothing for the member who lost the raid buff")
        client.module:Disable()
        NEVER_SECRET[id] = nil
    end
    UnitClass, UnitExists, GetNumSubgroupMembers, C_UnitAuras.GetUnitAuraBySpellID = player, exists, members, unitAura
    known, worn, keystone = {}, {}, false
end
print("suite buff reminders difficulty contract: ok")
