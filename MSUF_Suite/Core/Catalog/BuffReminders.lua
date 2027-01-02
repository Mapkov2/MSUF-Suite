local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_BuffReminders")
local Bool, Number, Choice, String, Color = B.Bool, B.Number, B.Choice, B.String, B.Color

B.Module("buffReminders", {
    title = "Buff Reminders",
    description = "Clickable reminders for missing buffs, consumables and weapon enchants, outside combat.",
    optIn = true, page = "suite_buffReminders",
    conflicts = { "EllesmereUIAuraBuffReminders" },
    summary = "size columns remindBeforeMinutes instancesOnly point classBuff",
})

local id = "buffReminders"
-- The Warlock demons the demon check knows: their summon spells and the
-- creature family UnitCreatureFamily reports for them (Imp 23, Voidwalker 16,
-- Felhunter 15, Succubus 17, Felguard 29). Other families are never judged.
NS.BuffReminderDemons = {
    { key = "demonImp", label = "Imp", spells = { 688 }, family = 23 },
    { key = "demonVoidwalker", label = "Voidwalker", spells = { 697 }, family = 16 },
    { key = "demonFelhunter", label = "Felhunter", spells = { 691 }, family = 15 },
    { key = "demonSayaad", label = "Succubus or Incubus", spells = { 366222, 712, 713 }, family = 17 },
    { key = "demonFelguard", label = "Felguard", spells = { 30146 }, family = 29 },
}
-- The class reminders: the buffs a class and specialization keep up. The
-- runtime (Entries.lua) compiles them; retail and forever hold the behaviour
-- on each client, and no table there means the reminder does not exist on it.
-- A plan is one of three kinds:
--   aura  a spell whose aura sits on the player; casts are tried in order
--         (prefer[specID] first), and any listed aura satisfies the reminder;
--   imbue weapon or shield enchants, one rule per slot: { slot, spell, equip,
--         specs }, where equip is the item the slot must hold;
--   ally  the player's own aura on a group member (casts, auras and specs as
--         for aura; the icon casts on the player's target).
-- specs is a set of specialization IDs. WoW Forever keeps only the reminders
-- whose spells are available; ranked plans resolve aura and click names.
local PALADIN_AURAS = { 465, 317920, 32223 }
-- Forever's Paladin auras, the lists of EllesmereUI and Enhance QoL checked
-- against SpellName 1.60.1.70888: each line's ranks, highest first, under its
-- rank 1. Lines in fallback order: Devotion, Retribution, Concentration,
-- Sanctity, Shadow, Frost and Fire Resistance Aura.
local FOREVER_PALADIN_AURAS = { 465, 7294, 19746, 20218, 19876, 19888, 19891 }
local FOREVER_PALADIN_AURA_RANKS = {
    [465] = { 10293, 10292, 1032, 10291, 643, 10290, 465 },
    [7294] = { 10301, 10300, 10299, 10298, 7294 },
    [19746] = { 19746 },
    [20218] = { 20218 },
    [19876] = { 19896, 19895, 19876 },
    [19888] = { 19898, 19897, 19888 },
    [19891] = { 19900, 19899, 19891 },
}
local WARRIOR_STANCES = { 386164, 386208, 386196 }
local FOREVER_STANCES = { 2457, 71, 2458 }
local SHAMAN_SHIELDS = { 192106, 52127 }
-- Forever SpellName 1.60.1.70009: Water Shield is 408510, not Retail's 52127.
-- The casts list every Lightning Shield rank (SpellName 1.60.1.70888), so a
-- character that knows only a higher rank still gets the reminder. Earth
-- Shield (408514, Enhance QoL's shield list) on the shaman also counts.
local FOREVER_SHIELD_CASTS = { 408510, 10432, 10431, 8134, 945, 905, 325, 324 }
local FOREVER_SHIELDS = { 408510, 324, 408514 }
-- Every rank of Windfury, Flametongue, Rockbiter and Frostbrand Weapon, highest
-- first within each (EllesmereUI's lists, SpellName 1.60.1.70888); the click
-- casts the rank's name, so the game uses the highest rank known.
local FOREVER_IMBUES = { 16362, 10486, 8235, 8232, 16342, 16341, 16339, 8030, 8027, 8024,
    16316, 16315, 16314, 10399, 8019, 8018, 8017, 16356, 16355, 10456, 8038, 8033 }
-- Fallback order only: an observed armor keeps the player's own choice.
local MAGE_ARMORS = { 6117, 7302, 168 }
local MAGE_ARMOR_RANKS = {
    [6117] = { 22783, 22782, 6117 },
    [7302] = { 10220, 10219, 7320, 7302 },
    [168] = { 7301, 7300, 168 },
}
-- Forever's aspect lines, ordered by their fallback choice. A groupmate's
-- aspect is not the Hunter's own stance.
local HUNTER_ASPECTS = { 469145, 13165, 13163, 34074, 13161, 20043, 5118, 13159 }
local HUNTER_ASPECT_RANKS = {
    [469145] = { 469145 },
    [13165] = { 25296, 14322, 14321, 14320, 14319, 14318, 13165 },
    [13163] = { 13163 },
    [34074] = { 34074, 415423 },
    [13161] = { 1299447, 1299446, 1299445, 13161 },
    [20043] = { 20190, 20043 },
    [5118] = { 5118 },
    [13159] = { 13159 },
}
local ELEMENTAL, ENHANCEMENT, RESTORATION = { [262] = true }, { [263] = true }, { [264] = true }
local SHIELD_SPECS, AUGMENTATION = { [262] = true, [263] = true }, { [1473] = true }
NS.BuffReminderClassReminders = {
    { key = "classMageArmor", label = "Mage: armor (Forever)", class = "MAGE", default = NS.Client.isForever == true, standalone = true,
        forever = { kind = "aura", ranked = true, casts = MAGE_ARMORS, auras = MAGE_ARMORS,
            remember = "mageArmor", ranks = MAGE_ARMOR_RANKS, missingOnly = true } },
    { key = "classInnerFire", label = "Priest: Inner Fire (Forever)", class = "PRIEST", default = NS.Client.isForever == true, standalone = true,
        forever = { kind = "aura", ranked = true, casts = { 10952, 10951, 1006, 602, 7128, 588 },
            auras = { 588 }, missingOnly = true } },
    -- Forever SpellName 1.60.1.70009: the six player ranks of Thorns, highest first.
    { key = "classThorns", label = "Druid: Thorns (Forever)", class = "DRUID", default = NS.Client.isForever == true, standalone = true,
        forever = { kind = "aura", ranked = true, casts = { 9910, 9756, 8914, 1075, 782, 467 }, auras = { 467 } } },
    { key = "classFearWard", label = "Fear Ward (Focus)", class = "PRIEST", default = false, standalone = true,
        help = "Remind me when my friendly focus is missing Fear Ward.",
        forever = { kind = "aura", casts = { 6346 }, auras = { 6346 }, auraUnit = "focus", unit = "focus", missingOnly = true } },
    { key = "classShadowform", label = "Priest: Shadowform", class = "PRIEST",
        retail = { kind = "aura", casts = { 232698 }, auras = { 232698, 194249 } },
        forever = { kind = "aura", casts = { 15473 }, auras = { 15473 } } },
    { key = "classPaladinAura", label = "Paladin: an aura", class = "PALADIN",
        retail = { kind = "aura", casts = PALADIN_AURAS, auras = PALADIN_AURAS },
        forever = { kind = "aura", ranked = true, casts = FOREVER_PALADIN_AURAS, auras = FOREVER_PALADIN_AURAS,
            own = true, remember = "paladinAura", ranks = FOREVER_PALADIN_AURA_RANKS } },
    { key = "classHunterAspect", label = "Hunter: an aspect", class = "HUNTER",
        forever = { kind = "aura", ranked = true, own = true, casts = HUNTER_ASPECTS,
            auras = HUNTER_ASPECTS, remember = "hunterAspect", ranks = HUNTER_ASPECT_RANKS } },
    { key = "classTrueshotAura", label = "Hunter: Trueshot Aura", class = "HUNTER",
        forever = { kind = "aura", ranked = true, own = true,
            casts = { 20906, 20905, 19506, 1299348, 1299346 }, auras = { 19506 } } },
    { key = "classPaladinBlessing", label = "Paladin: a blessing", class = "PALADIN",
        forever = { kind = "aura", ranked = true,
            casts = { 20217, 25291, 19838, 19837, 19836, 19835, 19834, 19740,
                25290, 19854, 19853, 19852, 19850, 19742, 25898, 25916, 25782, 25918, 25894 },
            auras = { 20217, 19740, 19742, 25898, 25782, 25894 } } },
    { key = "classRighteousFury", label = "Paladin: Righteous Fury", class = "PALADIN", default = false,
        forever = { kind = "aura", casts = { 25780 }, auras = { 25780 } } },
    -- Soul Link's cast is a server-side dummy; the actual pet aura is 25228 in Forever.
    { key = "classSoulLink", label = "Warlock: Soul Link", class = "WARLOCK", default = false, standalone = true,
        help = "Remind me when my living demon is missing Soul Link.",
        forever = { kind = "aura", casts = { 19028 }, auras = { 25228 }, auraUnit = "pet", unit = "player", missingOnly = true } },
    { key = "classDemonArmor", label = "Warlock: Demon Skin or Demon Armor", class = "WARLOCK",
        forever = { kind = "aura", ranked = true, casts = { 11735, 11734, 11733, 1086, 706, 696, 687 },
            auras = { 706, 687 } } },
    { key = "classPaladinRite", label = "Paladin: a weapon rite", class = "PALADIN",
        retail = { kind = "imbue", imbues = {
            { slot = 16, spell = 433568, equip = "weapon" }, { slot = 16, spell = 433583, equip = "weapon" } } } },
    { key = "classWarriorStance", label = "Warrior: a stance", class = "WARRIOR",
        retail = { kind = "aura", casts = WARRIOR_STANCES, auras = WARRIOR_STANCES,
            prefer = { [72] = 386196, [73] = 386208 } },
        forever = { kind = "aura", casts = FOREVER_STANCES, auras = FOREVER_STANCES } },
    { key = "classShamanImbues", label = "Shaman: weapon and shield imbues", class = "SHAMAN",
        retail = { kind = "imbue", imbues = {
            { slot = 16, spell = 33757, equip = "weapon", specs = ENHANCEMENT },
            { slot = 17, spell = 318038, equip = "weapon", specs = ENHANCEMENT },
            { slot = 16, spell = 318038, equip = "weapon", specs = ELEMENTAL },
            { slot = 16, spell = 382021, equip = "weapon", specs = RESTORATION },
            { slot = 17, spell = 462757, equip = "shield", specs = SHIELD_SPECS },
            { slot = 17, spell = 457481, equip = "shield", specs = RESTORATION } } },
        forever = { kind = "imbue", ranked = true, imbues = {
            { slot = 16, spells = FOREVER_IMBUES, equip = "weapon", layer = "imbue" },
            { slot = 17, spells = FOREVER_IMBUES, equip = "weapon", layer = "imbue" } } } },
    { key = "classShamanShield", label = "Shaman: Lightning Shield or Water Shield", class = "SHAMAN",
        retail = { kind = "aura", casts = SHAMAN_SHIELDS, auras = SHAMAN_SHIELDS, prefer = { [264] = 52127 } },
        forever = { kind = "aura", ranked = true, casts = FOREVER_SHIELD_CASTS, auras = FOREVER_SHIELDS } },
    { key = "classEarthShield", label = "Shaman: Earth Shield on an ally", class = "SHAMAN",
        retail = { kind = "ally", casts = { 974 }, auras = { 974 }, specs = RESTORATION } },
    { key = "classSourceOfMagic", label = "Evoker: Source of Magic on an ally", class = "EVOKER",
        retail = { kind = "ally", casts = { 369459 }, auras = { 369459 } } },
    { key = "classBlisteringScales", label = "Evoker: Blistering Scales on an ally", class = "EVOKER",
        retail = { kind = "ally", casts = { 360827 }, auras = { 360827 } } },
    -- Retail SpellName, SpellEffect and TraitDefinition (12.1.5.70961).
    { key = "classBestowWeyrnstone", label = "Evoker: Bestow Weyrnstone", class = "EVOKER", default = false,
        retail = { kind = "ally", casts = { 408233 }, auras = { 410318 }, specs = AUGMENTATION } },
    { key = "classTimelessness", label = "Evoker: Timelessness", class = "EVOKER", default = false,
        retail = { kind = "ally", casts = { 412710 }, auras = { 412710 }, specs = AUGMENTATION } },
    { key = "classSymbiosis", label = "Druid: Symbiotic Relationship with an ally", class = "DRUID",
        retail = { kind = "ally", casts = { 474750 }, auras = { 474750, 474754 } } },
    { key = "classArcaneFamiliar", label = "Mage: Arcane Familiar", class = "MAGE",
        retail = { kind = "aura", casts = { 205022 }, auras = { 210126 } } },
}
-- A global look recolors the icon border from its palette.
NS.SuiteCatalog[id].look = {
    extra = function(values, lookIndex)
        values.borderColor = NS.DataTextLooks[lookIndex].border
    end,
}
local DEFAULT_SIZE_TIP = "0 = default size"
local PVP_TIP = "Blizzard hides most buffs from addons in PvP matches, so some reminders stay off there."
local shortBuffWarning = B.Tooltip(Number("personalBuffWarningSeconds", "Class buff warning (seconds)", 0, 0, 300),
    "0 = use the general warning time")
B.Section(id, "tracking", "General reminders", {
    shortBuffWarning,
    B.Tooltip(Bool("selfBuffKey", "Enable next missing self-buff key", false),
        "Bind the key under Miscellaneous > Key bindings: MSUF Suite > Cast next missing self-buff."),
    Bool("classBuff", "Remind me of my known class raid buff", true),
    Bool("foreverShadowProtection", "Shadow Protection reminders", false),
    Bool("groupBuff", "Remind me when others need my group buff", false),
    B.Tooltip(Bool("castGroupBuffs", "Cast missing group buffs", false),
        "Click a group buff reminder outside combat, or use the next missing self-buff key."),
    Bool("otherClassBuffs", "Remind me of missing buffs from classes in my group", false),
    B.Tooltip(Bool("raidBuffOverview", "Show raid buff coverage", false),
        "Shows buffed and total players per raid buff, with a mark for players it cannot read."),
    Bool("recuperate", "Remind me to use Recuperate outside combat", false),
    Number("recuperatePercent", "Remind below health (%)", 70, 5, 95, 5),
    Bool("petPassiveWarning", "Tell me when my pet is set to passive", false),
    B.Tooltip(Bool("foreverPetHappiness", "Pet happiness", false), "Tell me when my pet is unhappy"),
    Bool("foreverTankThorns", "Thorns on tanks", false),
    Bool("foreverManaGem", "Mana gem reminder", false),
    Bool("healthstoneFromWarlock", "Healthstone check: none in my bags while a Warlock is grouped with me", false),
    Bool("soulstoneOnAlly", "Tell me while my Soulstone is on nobody in the group", false),
    Bool("beaconOnAlly", "Tell me while one of my Beacons is on nobody in the group", false),
    Bool("campfireBuff", "Tell me while my campfire buff is missing", false),
    B.Tooltip(Bool("foreverSleepingBag", "Well-Rested (Cozy Sleeping Bag)", false),
        "Below max level: when Well-Rested is missing, under three stacks or expiring."),
    Bool("foreverWellFed", "Food buff (Well Fed)", false),
    Bool("foreverGatherTracking", "Gathering tracking", false),
    Bool("foreverFindTreasure", "Find Treasure", false),
    -- A potion for maps the player picks; Inky Black Potion (item 124640) by default.
    Bool("mapPotion", "Remind me of a potion on maps I pick", false),
    String("mapPotionItem", "Potion for those maps (item ID)", "124640", 10),
    String("mapPotionMaps", "Maps for the potion (map IDs)", "", 500),
    String("spellIDs", "Additional self-buff spell IDs", "", 240),
    String("items", "Consumables (item ID:aura ID)", "", 320),
    String("mainHandItem", "Main-hand enchant item ID", "", 10),
    String("offHandItem", "Off-hand enchant item ID", "", 10),
})
local classRules = { Bool("classReminders", "Remind me of my class and specialization buffs", false) }
for _, def in ipairs(NS.BuffReminderClassReminders) do
    local rule = Bool(def.key, def.label, def.default ~= false)
    if def.help then B.Tooltip(rule, def.help) end
    if def.standalone then B.Add(id, rule, "tracking") else classRules[#classRules + 1] = rule end
end
classRules[#classRules + 1] = Bool("classDemonicSacrifice", "Warlock: Demonic Sacrifice", false)
B.Section(id, "classReminders", "Class reminders", classRules)
B.Tooltip(NS.SuiteCatalog[id].rules.classMageArmor,
    "Shows while no Frost, Ice or Mage Armor is active; a click casts your last armor.")
B.Tooltip(NS.SuiteCatalog[id].rules.classInnerFire,
    "Shows when Inner Fire expires or runs out of charges.")
B.Tooltip(NS.SuiteCatalog[id].rules.classThorns,
    "Shows when Thorns is missing or about to expire.")
B.Section(id, "demons", "Warlock demon choice", {
    Bool("demonChoiceWarning", "Tell me when my demon is not one of the demons below", false),
})
for _, demon in ipairs(NS.BuffReminderDemons) do
    B.Add(id, Bool(demon.key, demon.label, true), "demons")
end
B.Section(id, "recommended", "Recommended consumables", {
    Bool("autoRoguePoisons", "Rogue poisons for my specialization", true),
    Bool("autoFlask", "Flask from my bags", true),
    Bool("autoFood", "Food buff (Well Fed)", true),
    Bool("autoRune", "Augment rune from my bags", true),
    Bool("autoWeapon", "Weapon oils for equipped weapons", true),
    Bool("restockNotice", "Show a gray reminder when none is left in my bags", false),
    String("flaskChoice", "Flask to use first (item ID)", "", 10),
    String("foodChoice", "Food to eat first (item ID)", "", 10),
    String("runeChoice", "Augment rune to use first (item ID)", "", 10),
    String("oilChoice", "Weapon oil to use first (item ID)", "", 10),
}, { requires = "modernEquipment" })
B.Section(id, "foreverConsumables", "Consumables", {
    Bool("foreverRaidFlask", "Raid flask", true),
    Bool("foreverRaidElixirs", "Raid elixirs by talent build", true),
    Bool("foreverMagicalAwareness", "Magical Awareness in dungeons", false),
    Bool("foreverWeaponItems", "Weapon stones and oils", false),
    Bool("foreverWeaponImbues", "Rogue poisons and Warlock stones", false),
    Bool("foreverIntellect", "Intellect", false),
    Bool("foreverStrength", "Strength", false),
    Bool("foreverAgility", "Agility", false),
    Bool("foreverStamina", "Stamina", false),
    Bool("foreverSpirit", "Spirit", false),
    Bool("foreverHealth", "Maximum health", false),
    Bool("foreverArmor", "Armor", false),
}, { requires = "foreverEquipment" })
B.Section(id, "visibility", "All reminders", {
    Bool("instancesOnly", "Show only in dungeons and raids", false),
    Bool("hideMounted", "Hide while mounted", true),
    B.Tooltip(Bool("hideResting", "Hide while resting", false),
        "Cities and inns count as resting."),
    B.Tooltip(Number("remindBeforeMinutes", "Remind before expiration (minutes)", 5, 0, 60), "0 = only missing buffs"),

    B.Tooltip(Bool("onlyInRange", "Only remind for allies in range", false),
        "Uses the unit frames' range check; personal reminders still show."),
    -- Before a keystone starts, buffs can be asked to last the dungeon's own
    -- timer (C_ChallengeMode) or a number of minutes.
    Choice("keystoneCover", "Before a keystone starts, buffs must last", 1,
        { "The normal warning time", "The dungeon's timer", "The minutes below" }),
    Number("keystoneMinutes", "Minutes buffs must last before a keystone", 30, 1, 120),
    Bool("showWorld", "Open world", true),
    Bool("showDungeonNormal", "Normal dungeons", true),
    Bool("showDungeonHeroic", "Heroic dungeons", true),
    Bool("showDungeonMythic", "Mythic dungeons", true),
    Bool("showMythicPlus", "Mythic+ dungeons", true),
    Bool("showRaidNormal", "Normal and legacy raids", true),
    Bool("showRaidHeroic", "Heroic raids", true),
    Bool("showRaidMythic", "Mythic raids", true),
    Bool("showRaidFinder", "Raid Finder", true),
    Bool("showTimewalking", "Timewalking", true),
    Bool("showScenarios", "Scenarios and delves", true),
    B.Tooltip(Bool("showBattleground", "Battlegrounds", false), PVP_TIP),
    B.Tooltip(Bool("showArena", "Arenas", false), PVP_TIP),
})
B.Section(id, "readycheck", "Ready check", {
    Bool("readyCheckIssues", "Ready checks: show missing preparation", false),
    Bool("readyCheckRaidBuffNames", "Ready checks: show who is missing raid buffs", false),
    B.Tooltip(Bool("readyCheckMana", "Healer mana", false),
        "At a ready check before combat, show which healers are low on mana, including you."),
    Number("readyCheckManaPercent", "Low mana below (%)", 70, 1, 100),
    Number("readyCheckDuration", "Show the mana note for (seconds)", 8, 3, 30),
    -- Size 0 keeps Blizzard's own font object, which is today's look.
    B.Tooltip(Number("readyCheckSize", "Mana note text size", 0, 0, 40), DEFAULT_SIZE_TIP),
    B.Font("readyCheckFont", "Ready check font"),
    Color("readyCheckColor", "Ready check text color", "ffd100"),
    Color("readyCheckCriticalColor", "Critical mana color", "ff4d40"),
})
local function ReadyStyle(rule) B.Add(id, rule, "readycheck", "Ready check") end
B.AddTextStyle(ReadyStyle, "readyCheckFont", 100, 1)
local AREAS = {
    { "showWorld", "Open world" }, { "showDungeonNormal", "Normal dungeons" },
    { "showDungeonHeroic", "Heroic dungeons" }, { "showDungeonMythic", "Mythic dungeons" },
    { "showMythicPlus", "Mythic+ dungeons" }, { "showRaidNormal", "Normal and legacy raids" },
    { "showRaidHeroic", "Heroic raids" }, { "showRaidMythic", "Mythic raids" },
    { "showRaidFinder", "Raid Finder" }, { "showTimewalking", "Timewalking" },
    { "showScenarios", "Scenarios and delves" },
    { "showBattleground", "Battlegrounds" }, { "showArena", "Arenas" },
}
-- Retail's PvP instances disable flasks, food, runes and oils, so that kind starts off there.
local OFF_BY_DEFAULT = {
    consumable_showBattleground = not NS.Client.isForever, consumable_showArena = not NS.Client.isForever,
}
for _, group in ipairs({ { "class", "Class and group reminders" }, { "personal", "Personal spell reminders" },
    { "consumable", "Consumable and weapon reminders" } }) do
    local rules = {
        Choice(group[1] .. "_glow", "Reminder border effect", 1, { "Global setting", "Normal", "Highlight", "Pulse" }),
        Color(group[1] .. "_glowColor", "Reminder highlight color", "ffd200"),
    }
    for _, area in ipairs(AREAS) do
        local key = group[1] .. "_" .. area[1]
        rules[#rules + 1] = Bool(key, area[2], not OFF_BY_DEFAULT[key])
    end
    B.Section(id, group[1] .. "Visibility", group[2], rules)
end
B.Section(id, "appearance", "Icons", {
    -- Saved profiles store the index: new sounds go at the end.
    Choice("reminderSound", "New reminder sound", 1,
        { "None", "Raid warning", "Ready check", "Quest log", "Alarm clock", "Map ping", "Whisper" }),
    Choice("reminderSoundChannel", "Reminder sound channel", 1, { "Master", "Sound effects", "Dialog" }),
    Choice("reminderGlow", "Reminder border effect", 1, { "Normal", "Highlight", "Pulse" }),
    Color("reminderGlowColor", "Reminder highlight color", "ffd200"),
    String("iconSkin", "Icon skin", "CUSTOM", 64),
    Choice("iconShape", "Icon shape", 1, NS.IconShapeLabels),
    Number("size", "Icon size", 38, 22, 72),
    Number("spacing", "Icon spacing", 5, 0, 20),
    Number("columns", "Icons per row", 6, 1, 12),
    Color("borderColor", "Border color", NS.Client.isForever and "d8b66a" or "e8b855"),
    B.Font("countFont", "Item count font"),
    Color("countColor", "Item count color", "ffffff"),
    Color("raidCoveredColor", "Full coverage color", "59ff66"),
    Color("raidMissingColor", "Missing buffs color", "ff8c40"),
    Color("raidUnknownColor", "Unknown coverage color", "bfbfbf"),
    Number("countSize", "Item count size", 12, 8, 32),
    Choice("countPosition", "Item count position", 9, NS.AnchorLabels),
    Number("countX", "Item count X", -2, -40, 40),
    Number("countY", "Item count Y", 2, -40, 40),
    B.Tooltip(Number("noticeSize", "Notice text size", 0, 0, 40), DEFAULT_SIZE_TIP),
    B.Font("noticeFont", "Notice font"),
    Color("noticeColor", "Notice text color", "", function()
        if GameFontNormal and GameFontNormal.GetTextColor then return GameFontNormal:GetTextColor() end
        return 1, .82, 0
    end),
})
local function IconStyle(rule) B.Add(id, rule, "appearance", "Icons") end
B.AddTextStyle(IconStyle, "countFont")
B.AddTextStyle(IconStyle, "noticeFont", 100, 1)
-- Every anchor the Suite offers. Saved profiles stored 1 = Center and 2 = Top
-- when those were the only two, so they stay first and the other seven follow
-- in the Suite's order (the runtime lists the same order: R.ScreenPoint).
local screenAnchors = { "Center", "Top" }
for index, point in ipairs(NS.AnchorPoints) do
    if point ~= "CENTER" and point ~= "TOP" then screenAnchors[#screenAnchors + 1] = NS.AnchorLabels[index] end
end
B.Section(id, "position", "Position", {
    Bool("followCursor", "Keep the reminders beside the cursor outside combat", false),
    Number("cursorOffsetX", "Distance from the cursor, horizontal", 24, -300, 300),
    Number("cursorOffsetY", "Distance from the cursor, vertical", 24, -300, 300),
    B.String("anchorTarget", "Attach to", "", 160),
    Choice("point", "Anchor on screen", 2, screenAnchors),
    Choice("relativePoint", "Anchor on the attached frame", 5, NS.AnchorLabels),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", -145, -3000, 3000),
})

local rules = NS.SuiteCatalog[id].rules
rules.iconSkin.hidden = true
rules.spellIDs.spells = true
rules.mainHandItem.items = true
rules.offHandItem.items = true
rules.mapPotionItem.items = true
-- The reminders' place is typed in the fields under the page's preview or set in Edit Mode (drag or popup).
rules.x.help = "Set in Edit Mode: drag the reminders or type X and Y in their popup."
rules.y.help = rules.x.help
-- Typed lists the item and spell picker does not fill show their form.
rules.mapPotionMaps.placeholder = "2339, 2248"
rules.items.placeholder = "12345:67890, 23456:78901"
rules.keystoneCover.hidden = NS.Client.isForever or nil
rules.keystoneMinutes.hidden = NS.Client.isForever or nil
rules.beaconOnAlly.hidden = NS.Client.isForever or nil
rules.recuperate.hidden, rules.recuperatePercent.hidden = rules.beaconOnAlly.hidden, rules.beaconOnAlly.hidden
rules.recuperatePercent.enableKey = "recuperate"
rules.foreverSleepingBag.hidden = not NS.Client.isForever or nil
rules.foreverTankThorns.hidden = rules.foreverSleepingBag.hidden
rules.foreverTankThorns.foreverClass = "DRUID"
rules.foreverManaGem.hidden = rules.foreverSleepingBag.hidden
rules.foreverManaGem.foreverClass = "MAGE"
rules.foreverPetHappiness.hidden = rules.foreverSleepingBag.hidden
rules.foreverPetHappiness.foreverClass = "HUNTER"
rules.foreverWellFed.hidden = rules.foreverSleepingBag.hidden
rules.foreverGatherTracking.hidden = rules.foreverSleepingBag.hidden
rules.foreverFindTreasure.hidden = rules.foreverSleepingBag.hidden
rules.classDemonicSacrifice.hidden = rules.foreverSleepingBag.hidden
rules.classDemonicSacrifice.enableKey = "classReminders"
rules.classDemonicSacrifice.foreverClass = "WARLOCK"
rules.foreverShadowProtection.hidden = rules.foreverSleepingBag.hidden
rules.foreverShadowProtection.foreverClass = "PRIEST"
-- PvP is no dungeon or raid, and a kind's own PvP choice matters once that area is on. WoW Forever has no arenas.
for _, area in ipairs({ "showBattleground", "showArena" }) do
    for _, kind in ipairs({ "", "class_", "personal_", "consumable_" }) do
        local rule = rules[kind .. area]
        rule.disabledBy, rule.enableKey = "instancesOnly", kind ~= "" and area or nil
        rule.hidden = area == "showArena" and NS.Client.isForever or nil
    end
end
rules.keystoneMinutes.requiresChoice = { key = "keystoneCover", values = { [3] = true } }
-- Presentation dependencies for the menu: a setting that only matters while
-- its switch is on (or a sound is chosen) is greyed otherwise. Greying never
-- changes a stored value.
-- Each consumable choice follows its category's switch.
for key, switch in pairs({ flaskChoice = "autoFlask", foodChoice = "autoFood", runeChoice = "autoRune",
    oilChoice = "autoWeapon" }) do
    rules[key].items = true
    rules[key].enableKey = switch
end
for _, key in ipairs({ "mapPotionItem", "mapPotionMaps" }) do rules[key].enableKey = "mapPotion" end
rules.readyCheckManaPercent.enableKey = "readyCheckMana"
rules.readyCheckFont.defaultLabel, rules.noticeFont.defaultLabel = "Blizzard font", "Blizzard font"
for _, key in ipairs({ "raidCoveredColor", "raidMissingColor", "raidUnknownColor" }) do
    rules[key].enableKey = "raidBuffOverview"
end
for _, key in ipairs({ "cursorOffsetX", "cursorOffsetY" }) do rules[key].enableKey = "followCursor" end
-- A demon's tick counts only while the demon warning is on.
for _, demon in ipairs(NS.BuffReminderDemons) do rules[demon.key].enableKey = "demonChoiceWarning" end
-- The sound channel matters once a sound is chosen (1 is None).
local sounds = {}
for choice = 2, #rules.reminderSound.choices do sounds[choice] = true end
rules.reminderSoundChannel.requiresChoice = { key = "reminderSound", values = sounds }
-- Shared class reminders follow their master; client-specific choices stay hidden elsewhere.
for _, def in ipairs(NS.BuffReminderClassReminders) do
    rules[def.key].enableKey = not def.standalone and "classReminders" or nil
    rules[def.key].onlyClass = def.class
    if def.forever and not def.retail then rules[def.key].foreverClass = def.class end
    rules[def.key].hidden = (NS.Client.isForever and not def.forever or not NS.Client.isForever and not def.retail) or nil
end
