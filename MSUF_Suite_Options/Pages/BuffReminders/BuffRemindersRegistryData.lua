local _, P = ...
-- Buff Reminders editor registry data (format: BuffRemindersRegistry.lua, Menu/EditorRegistry.lua): every
-- setting of the module in exactly one part and group. A tile is a part whose switch is its presence setting;
-- the tile's other settings are its part's rows. Each function runs once, on the first registry lookup, and
-- returns rows in list order: a part row, then that part's group rows. Section ids are the old page's
-- (the catalog's own), so old links and search hits still land.
local Data = {}
P.BuffRemindersRegistryData = Data
local KINDS = { "class", "personal", "consumable" }
-- The areas a reminder shows in: All reminders have them as "<area>", each kind of reminder as "<kind>_<area>".
local AREAS = { "showWorld", "showDungeonNormal", "showDungeonHeroic", "showDungeonMythic", "showMythicPlus",
    "showRaidNormal", "showRaidHeroic", "showRaidMythic", "showRaidFinder", "showTimewalking", "showScenarios" }
Data.AREAS, Data.PVP_AREAS = AREAS, { "showBattleground", "showArena" }

local function Section(key) return P.catalog.buffReminders.rules[key].section or false end

-- A setting row: { key, scope, old section, flags }.
local function Row(ALL, key, flags)
    local row = { key, ALL, Section(key) }
    for name, value in pairs(flags or {}) do row[name] = value end
    return row
end

-- A tile: the part row (list group = the tile group) and its switch row; `settings` are the tile's other rows.
local function Tile(ALL, key, label, group, client, settings)
    local part = { key, label, group, ALL, presence = key, client = client }
    local rows = { part, { "shown", Row(ALL, key, { presence = true, client = client }) } }
    if #settings > 0 then rows[#rows + 1] = { "options", unpack(settings) } end
    return rows
end

local function Join(...)
    local rows = {}
    for _, list in ipairs({ ... }) do
        for _, row in ipairs(list) do rows[#rows + 1] = row end
    end
    return rows
end

local function Rows(ALL, flags, ...)
    local rows = {}
    for index, key in ipairs({ ... }) do rows[index] = Row(ALL, key, flags) end
    return rows
end

local function FontRows(ALL, prefix)
    local key = prefix .. "Font"
    return Row(ALL, key), Row(ALL, key .. "Outline"), Row(ALL, key .. "Rendering"), Row(ALL, key .. "Shadow"),
        Row(ALL, key .. "ShadowOpacity"), Row(ALL, key .. "ShadowDistance"), Row(ALL, prefix .. "Color")
end

-- The PvP areas of All reminders ("") or of one kind ("<kind>_"). WoW Forever has no arenas.
local function PvPRows(ALL, prefix)
    return { Row(ALL, prefix .. "showBattleground"), Row(ALL, prefix .. "showArena", { client = "retail" }) }
end

-- The parts this client has (a set) and the tiles among them in registry order (the picker home's parts).
local TILE_GROUPS = { buffs = true, classes = true, consumables = true, helpers = true, ready = true }
function P.BuffRemindersPartKeys()
    local client, all, tiles = P.Suite.Client.isForever and "forever" or "retail", {}, {}
    for _, chunk in ipairs(Data) do
        for _, row in ipairs(chunk({}, 1)) do
            if type(row[2]) == "string" and (not row.client or row.client == client) then
                all[row[1]] = true
                if TILE_GROUPS[row[3]] then tiles[#tiles + 1] = row[1] end
            end
        end
    end
    return all, tiles
end

-- The tiles of "Buffs": the raid buffs and the class and specialization buffs.
Data[#Data + 1] = function(_, ALL)
    return Join(
        Tile(ALL, "classBuff", "My class buff", "buffs", nil,
            -- Setup layouts store this warning time on both clients, so both show it.
            { Row(ALL, "personalBuffWarningSeconds"), Row(ALL, "selfBuffKey"),
                Row(ALL, "foreverShadowProtection", { client = "forever" }) }),
        Tile(ALL, "groupBuff", "Buffs my group needs", "buffs", nil, { Row(ALL, "castGroupBuffs") }),
        Tile(ALL, "otherClassBuffs", "Buffs from other classes", "buffs", nil, { Row(ALL, "raidBuffOverview") }),
        Tile(ALL, "classReminders", "Class and specialization buffs", "classes", nil, {}))
end

-- One tile per class reminder (the catalog's NS.BuffReminderClassReminders), on the client that has its plan.
Data[#Data + 1] = function(_, ALL)
    local rows = {}
    for _, def in ipairs(P.Suite.BuffReminderClassReminders) do
        local client = def.retail and not def.forever and "retail" or def.forever and not def.retail and "forever" or nil
        rows = Join(rows, Tile(ALL, def.key, def.label, "classes", client, {}))
    end
    return Join(rows, Tile(ALL, "classDemonicSacrifice", "Warlock: Demonic Sacrifice", "classes", "forever", {}))
end

-- Food, flask and weapon: Retail's automatic consumables, then Forever's.
Data[#Data + 1] = function(_, ALL)
    local retail, forever = "retail", P.Suite.Client.isForever == true
    -- The two typed weapon enchant items belong to the weapon tile of the client that shows them (a setting has one owner).
    local weapons = { Row(ALL, "mainHandItem", { editor = "idField" }), Row(ALL, "offHandItem", { editor = "idField" }) }
    return Join(
        Tile(ALL, "autoFood", "Food", "consumables", retail, { Row(ALL, "foodChoice", { editor = "idField", client = retail }) }),
        Tile(ALL, "autoFlask", "Flask", "consumables", retail, { Row(ALL, "flaskChoice", { editor = "idField", client = retail }) }),
        Tile(ALL, "autoRune", "Augment rune", "consumables", retail, { Row(ALL, "runeChoice", { editor = "idField", client = retail }) }),
        Tile(ALL, "autoWeapon", "Weapon oil", "consumables", retail,
            Join({ Row(ALL, "oilChoice", { editor = "idField", client = retail }) }, forever and {} or weapons)),
        Tile(ALL, "autoRoguePoisons", "Poisons", "consumables", retail, {}),
        Tile(ALL, "restockNotice", "None left in my bags", "consumables", retail, {}),
        Tile(ALL, "foreverWellFed", "Food buff", "consumables", "forever", {}),
        Tile(ALL, "foreverRaidFlask", "Raid flask", "consumables", "forever", {}),
        Tile(ALL, "foreverRaidElixirs", "Raid elixirs by talent build", "consumables", "forever", {}),
        Tile(ALL, "foreverSleepingBag", "Well-Rested", "consumables", "forever", {}),
        Tile(ALL, "foreverMagicalAwareness", "Magical Awareness in dungeons", "consumables", "forever", {}),
        Tile(ALL, "foreverWeaponItems", "Weapon stones and oils", "consumables", "forever", forever and weapons or {}),
        Tile(ALL, "foreverWeaponImbues", "Rogue poisons and Warlock stones", "consumables", "forever", {}),
        Tile(ALL, "foreverIntellect", "Intellect", "consumables", "forever", {}),
        Tile(ALL, "foreverStrength", "Strength", "consumables", "forever", {}),
        Tile(ALL, "foreverAgility", "Agility", "consumables", "forever", {}),
        Tile(ALL, "foreverStamina", "Stamina", "consumables", "forever", {}),
        Tile(ALL, "foreverSpirit", "Spirit", "consumables", "forever", {}),
        Tile(ALL, "foreverHealth", "Maximum health", "consumables", "forever", {}),
        Tile(ALL, "foreverArmor", "Armor", "consumables", "forever", {}))
end

-- Pet and helpers, the ready check and the player's own spells and items.
Data[#Data + 1] = function(_, ALL)
    local demons = {}
    for _, demon in ipairs(P.Suite.BuffReminderDemons) do demons[#demons + 1] = Row(ALL, demon.key) end
    return Join(
        Tile(ALL, "recuperate", "Recuperate", "helpers", "retail",
            { Row(ALL, "recuperatePercent", { client = "retail" }) }),
        Tile(ALL, "petPassiveWarning", "Pet is passive", "helpers", nil, {}),
        Tile(ALL, "foreverTankThorns", "Thorns on tanks", "helpers", "forever", {}),
        Tile(ALL, "foreverManaGem", "Mana gem reminder", "helpers", "forever", {}),
        Tile(ALL, "foreverPetHappiness", "Pet happiness", "helpers", "forever", {}),
        Tile(ALL, "demonChoiceWarning", "Wrong demon", "helpers", nil, demons),
        Tile(ALL, "healthstoneFromWarlock", "Healthstone", "helpers", nil, {}),
        Tile(ALL, "soulstoneOnAlly", "Soulstone", "helpers", nil, {}),
        Tile(ALL, "beaconOnAlly", "Beacon on an ally", "helpers", "retail", {}),
        Tile(ALL, "campfireBuff", "Campfire buff", "helpers", "forever", {}),
        Tile(ALL, "foreverGatherTracking", "Gathering tracking", "helpers", "forever", {}),
        Tile(ALL, "foreverFindTreasure", "Find Treasure", "helpers", "forever", {}),
        Tile(ALL, "mapPotion", "Potion on this map", "helpers", nil,
            { Row(ALL, "mapPotionItem", { editor = "idField" }), Row(ALL, "mapPotionMaps", { editor = "potionMaps" }) }),
        { { "ownReminders", "My own spell or item", "helpers", ALL },
            -- The composer writes both lists; the typed form of each list is the second row (a list longer than the
            -- composer shows stays editable as text).
            { "options", Row(ALL, "items", { editor = "ownList", control = "own" }),
                Row(ALL, "spellIDs", { editor = "typedLists", control = "typed" }) } },
        Tile(ALL, "readyCheckIssues", "Missing preparation", "ready", nil, {}),
        Tile(ALL, "readyCheckRaidBuffNames", "Who misses a raid buff", "ready", "retail", {}),
        Tile(ALL, "readyCheckMana", "Healer mana", "ready", nil,
            { Row(ALL, "readyCheckManaPercent"), Row(ALL, "readyCheckDuration"), Row(ALL, "readyCheckSize"),
                Row(ALL, "readyCheckCriticalColor"), FontRows(ALL, "readyCheck") }))
end

-- Icons and place: the look of an icon, its count, the border effect and sound, the position. Sizes and places
-- (geometry) have no row: their exact fields stand under the preview (BuffRemindersFields.lua).
Data[#Data + 1] = function(_, ALL)
    local function Geometry(key, kind) return Row(ALL, key, { geometry = kind }) end
    return {
        { "module", "Buff Reminders", "global", ALL, locked = true },
        { "shown", { "enabled", ALL, "buffReminders_module", noControl = true, keep = true, control = "topBarSwitch" } },
        { "icons", "Icon look", "icons", ALL, locked = true },
        { "look",
            Row(ALL, "uiShape"), Row(ALL, "iconShape"), Geometry("size", "size"), Row(ALL, "spacing"), Row(ALL, "columns"), Row(ALL, "borderColor"),
            Row(ALL, "classStyle", { noControl = true }), Row(ALL, "palette", { noControl = true }),
            Row(ALL, "iconSkin", { editor = "iconSkin" }),
            Row(ALL, "noticeSize"), FontRows(ALL, "notice") },
        { "count", "Item count", "icons", ALL, locked = true },
        { "text", Geometry("countSize", "size"), Row(ALL, "countPosition"), Geometry("countX", "x"),
            Geometry("countY", "y"), Row(ALL, "raidCoveredColor"), Row(ALL, "raidMissingColor"), Row(ALL, "raidUnknownColor"),
            FontRows(ALL, "count") },
        { "alerts", "Glow and sound", "icons", ALL, locked = true },
        { "look", Row(ALL, "reminderGlow"), Row(ALL, "reminderGlowColor") },
        { "sound", Row(ALL, "reminderSound", { editor = "soundChoice" }), Row(ALL, "reminderSoundChannel") },
        { "place", "Position", "icons", ALL, locked = true },
        { "size", Geometry("x", "x"), Geometry("y", "y"), Row(ALL, "followCursor"), Geometry("cursorOffsetX", "x"),
            Geometry("cursorOffsetY", "y"), Row(ALL, "anchorTarget", { editor = "anchorTarget" }), Row(ALL, "point"),
            Row(ALL, "relativePoint") },
    }
end

-- When shown: the hide rules, the areas, the warning time and the same per kind of reminder.
Data[#Data + 1] = function(_, ALL)
    local rows = {
        { "hide", "Hide when", "shown", ALL, locked = true },
        { "shown", Row(ALL, "instancesOnly"), Row(ALL, "hideMounted"), Row(ALL, "hideResting"), Row(ALL, "onlyInRange") },
        { "areas", "Where they show", "shown", ALL, locked = true },
        Join({ "shown" }, Rows(ALL, nil, unpack(AREAS)), PvPRows(ALL, "")),
        { "timing", "How early", "shown", ALL, locked = true },
        { "shown", Row(ALL, "remindBeforeMinutes"), Row(ALL, "keystoneCover", { client = "retail" }),
            Row(ALL, "keystoneMinutes", { client = "retail" }) },
    }
    local titles = { class = "Class and group reminders", personal = "Personal spell reminders",
        consumable = "Consumable and weapon reminders" }
    for _, kind in ipairs(KINDS) do
        rows[#rows + 1] = { "kind" .. kind:sub(1, 1):upper() .. kind:sub(2), titles[kind], "shown", ALL, locked = true }
        local group = { "shown", Row(ALL, kind .. "_glow"), Row(ALL, kind .. "_glowColor") }
        for _, area in ipairs(AREAS) do
            group[#group + 1] = Row(ALL, kind .. "_" .. area, { editor = "kindAreas", control = kind .. "Areas" })
        end
        rows[#rows + 1] = Join(group, PvPRows(ALL, kind .. "_"))
    end
    return rows
end
