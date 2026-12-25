-- Buff reminders: the areas ("Where they show") follow a difficulty that
-- changes inside the instance. A keystone started in a Mythic dungeon turns
-- difficulty 23 into 8 without a loading screen or a new zone; the client says
-- so with PLAYER_DIFFICULTY_CHANGED. The event is followed only while an area
-- a difficulty can lead to is switched off, and a fight reads nothing.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local function eq(a, b, label) assert(a == b, label .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
local function No() return false end
local function Nothing() end

local function Widget()
    local w = { shown = false, attributes = {} }
    function w:SetScript(name, callback) self[name] = callback end
    function w:SetAttribute(key, value) self.attributes[key] = value end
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
local DIFFICULTIES = {
    [1] = { "Normal", "party" }, [2] = { "Heroic", "party", true },
    [23] = { "Mythic", "party", true, false, false, true }, [8] = { "Mythic Keystone", "party", true, true },
    [14] = { "Normal", "raid" }, [15] = { "Heroic", "raid", false, false, true }, [16] = { "Mythic", "raid", true, false, false, true },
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
    return "Instance", d[2], place, d[1], 5, 0, false, 2660
end
DifficultyUtil = { ID = { DungeonTimewalker = 24, RaidTimewalker = 33 } }
C_ChallengeMode = { IsChallengeModeActive = function() return keystone end, GetMapTable = function() return {} end, GetMapUIInfo = Nothing }
Enum = { SpellBookSpellBank = { Player = 0, Pet = 1 }, PowerType = { Mana = 0 },
    ItemClass = { Consumable = 0 }, ItemConsumableSubclass = { Fooddrink = 5 } }
Constants = { InventoryConstants = { NumBagSlots = 4 } }
C_SpellBook = { IsSpellKnown = No, IsSpellInSpellBook = No }
C_Spell = { GetSpellName = function(id) return "Spell " .. id end, GetSpellTexture = function(id) return id end }
C_SpecializationInfo = { GetSpecialization = function() return 1 end, GetSpecializationInfo = function() return 71 end }
C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemID = Nothing }
C_Item = { IsItemDataCachedByID = function() return true end, GetItemCount = function() return 0 end, GetItemIconByID = function(id) return id end,
    GetItemInfoInstant = function(id) return id, "Weapon", "Sword", "INVTYPE_WEAPON", 0, 2, 0 end }
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = Nothing }
C_Secrets = { ShouldAurasBeSecret = function() return combat or keystone end }
C_UnitAuras = { GetPlayerAuraBySpellID = Nothing, GetAuraDataBySpellName = Nothing }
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
        Install = function(_, installed) module = installed end, SetFont = Nothing, RegisterOwnedMover = Nothing, editMode = false,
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
            if entry and button.shown then shown[#shown + 1] = entry.slot and "oil" or "buff" end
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
print("suite buff reminders difficulty contract: ok")
