local root = assert(arg[1], "repository root required")
-- WoW Forever spell ranks (RankData.lua, EntryFill.lua's C.Ranks, Catalog,
-- Resolve and Index on the shared data world). Every rank is a spell of its
-- own, and Rogues and Warriors unlearn a rank when they learn the next one.
-- This contract holds:
--   * Retail has no families and every rank function answers as before;
--   * RankData.lua (Enhance QoL's list) loads on Forever only: every family
--     starts with its key and no rank is in two families;
--   * the learned rank is the highest one the player's (else the pet's)
--     spell book knows, kept until Resolve.SpellsChanged;
--   * a saved key of any rank keeps its key and reads the learned rank, and
--     follows a rank-up (the refill compare asks for a build in combat);
--   * Blizzard's record of an unlearned first rank reads the learned rank,
--     also after an override event without Blizzard's own override;
--   * every rank routes to the entry, an aura entry matches every rank's
--     aura, and a preset rank finds Blizzard's record of another rank;
--   * ForeverPresets.lua (Enhance QoL's Forever data) replaces the Retail
--     Defensives, picker groups and racials on Forever and adds mana potion,
--     other potion and bandage families after the Healthstone and the
--     health potion on Potions and racials; Retail keeps its lists;
--   * an unlearned Blizzard record of a spell the client lacks (no name, no
--     icon: Forever's Retail rows) stays out of the previews and the picker,
--     while an unlearned record of a spell the client has still shows there.
local World = dofile(root .. "/tools/tests/cdm_data_world.lua")
local DATA = { "RankData.lua", "ForeverPresets.lua", "Presets.lua", "GuideProfiles.lua", "Catalog.lua", "CatalogImport.lua", "CatalogSlices.lua",
    "EntryFill.lua", "Resolve.lua", "ResolveStages.lua", "Index.lua" }
local checks = 0
local function Check(value, message)
    checks = checks + 1
    assert(value, message)
end
local function Info(id, category, spell, known, flags)
    return { cooldownID = id, spellID = spell, linkedSpellIDs = {}, selfAura = false, hasAura = false, charges = false,
        isKnown = known ~= false, isInvisible = false, flags = flags or 0, category = category }
end
local function Keys(entries)
    local out = {}
    for i = 1, #entries do out[i] = entries[i].key end
    return table.concat(out, ",")
end
local function Has(list, value)
    for i = 1, #(list or {}) do
        if list[i] == value then return true end
    end
    return false
end
-- The player's and the pet's spell books (W.known, W.pet), read the way
-- Enhance QoL reads them (C_SpellBook.IsSpellKnown with a bank).
local function Load(forever)
    local W = World(root)
    W.pet = {}
    C_SpellBook.IsSpellKnown = function(id, bank)
        if bank == Enum.SpellBookSpellBank.Pet then return W.pet[id] == true end
        return W.known[id] == true
    end
    if forever then
        W.NS.Client.isForever = true
        UnitAffectingCombat = function() return W.combat or W.flagged or false end
        assert(loadfile(root .. "/MSUF_Suite/Core/ForeverTalents.lua"))("MSUF_Suite", W.NS)
        W.infos[101], W.sets[0] = Info(101, 0, 5001), { 101 }
        for _, file in ipairs(DATA) do
            assert(loadfile(root .. "/MSUF_Suite_CooldownManager/" .. file))("MSUF_Suite_CooldownManager", W.P)
        end
    end
    return W
end

-- Rotation decisions, including alternate talents and the actual group
-- recipient rather than an identically named personal buff.
local required = {
    [62] = { 198929, 122628 }, [63] = { 161645, 35689, 154602 }, [64] = { 115888 }, [65] = { 198756 }, [66] = { 198051, 90184, 50107 },
    [70] = { 111053 }, [71] = { 162171 }, [72] = { 48610, 198798 }, [73] = { 198948 },
    [102] = { 323, 525, 526 }, [103] = { 1419, 1520 }, [104] = { 90196, 90206 }, [105] = { 9185, 9038, 198275, 198276 },
    [250] = { 198928 }, [251] = { 103756, 86027, 86391 }, [252] = { 73542, 141686, 86710, 70766 },
    [253] = { 96353, 96356 }, [254] = { 96405 }, [255] = { 83630, 96444 }, [256] = { 145613, 198771 },
    [257] = { 198779 }, [258] = { 108367, 108366 }, [259] = { 31334, 91852 }, [260] = { 11872 }, [261] = { 193713 },
    [262] = { 79884 }, [263] = { 175622 }, [264] = { 94737, 198750, 198752 }, [265] = { 128510 },
    [266] = { 172289, 172288, 760 }, [267] = { 171412, 171413 }, [268] = { 140502 }, [269] = { 49805, 120762 },
    [270] = { 198709, 198710 }, [577] = { 195248 }, [581] = { 20811 }, [1467] = { 36471 },
    [1468] = { 89388, 70130, 147775, 64313 }, [1473] = { 94196, 198819 }, [1480] = { 101902, 91116 },
    arcane = { 199342, 199270 }, fire = { 199184, 199270 }, frost = { 199271, 199270, 199260 },
    balance = { 199506 }, feral = { 199480, 199499 }, guardian = { 199554 }, restoDruid = { 200442, 200443, 200444 },
    beasts = { 200356 }, marks = { 200398 }, survival = { 200415 }, holyPaladin = { 200476 },
    protPaladin = { 200296 }, ret = { 200341 }, discipline = { 200454 }, holyPriest = { 200456 }, shadow = { 200000 },
    assassination = { 200227 }, combat = { 200252 }, subtlety = { 200252 }, elemental = { 200331 },
    enhancement = { 200560 }, restoShaman = { 200508 }, affliction = { 199820 }, demonology = { 200561 },
    destruction = { 199805 }, arms = { 199688, 200557 }, fury = { 199688, 200557 }, protWarrior = { 199614 },
}
local totals = { retail = 0, builds = 0, fallback = 0 }
local function CompactGuide(C, spec, build)
    local records, seen = {}, {}
    local guide = C.GuideProfiles[spec]
    for _, id in ipairs(guide.order) do
        -- Moves only list changes to the native category, not every icon.
        if not guide.moves[id] or guide.moves[id] == 2 or guide.moves[id] == 4 then
            records[id] = { key = "b" .. id, family = C.Const.FAMILY.AURA, known = true }
        end
    end
    local icons = C.PresetBuffs(spec, build, {}, records, {})
    local bucket = build and "builds" or C.FOREVER_PRESETS and "fallback" or "retail"
    totals[bucket] = totals[bucket] + #icons
    Check(#icons >= 4 and #icons < #guide.order, "missing or unfiltered combat buffs for " .. (build or spec))
    for position, key in ipairs(icons) do
        Check(not seen[key], "duplicate combat buff " .. key)
        seen[key] = position
    end
    for _, id in ipairs(required[build or spec] or {}) do
        Check(seen["b" .. id], (build or spec) .. " missing priority buff " .. id)
    end
    if build == "fire" then
        Check(icons[1] == "b199184" and seen.b200201 and seen.b200201 > 6, "Heating Up leads and Eureka stays in overflow")
    elseif spec == 261 then
        Check(icons[1] == "b92865" and icons[2] == "b92866" and seen.b42633, "Dance and Blades lead without losing Silent Storm")
    elseif spec == 251 then
        Check(icons[1] == "b50939" and icons[2] == "b86099" and seen.b27648 and seen.b27648 <= 6,
            "Killing Machine and Rime lead, followed by Pillar in the first row")
    elseif build == "demonology" or build == "elemental" then
        local proc = build == "demonology" and "a440873" or "a16166"
        local withProc = C.PresetBuffs(spec, build, { proc }, records, {})
        Check(withProc[1] == icons[1] and withProc[2] == proc and #withProc == #icons + 1,
            "priority proc must follow the opener without replacing a native buff: " .. build)
    end
    local utility = C.Presets.UTILITY[spec]
    Check(utility and #utility >= 4 and #utility <= (build and 6 or 7), "unexpected utility count for " .. spec)
    return table.concat(icons, ",")
end

------------------------------------------------------------------ Retail
do
    local W = Load(false)
    local C = W.C
    local Ranks, Fill = C.Ranks, C.EntryFill
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/RankData.lua"))("MSUF_Suite_CooldownManager", W.P)
    Check(C.RANK_FAMILIES == nil and Ranks.on == false, "Retail loads no rank families")
    W.known[1769] = true
    Check(Ranks.Canon(1768) == 1768 and Ranks.Family(1768) == nil and Ranks.Learned(1766) == nil
        and Ranks.Override(1766) == nil, "a Retail spell ID stands for itself")
    Check(Fill.KeySpell == Fill.BaseSpell and Fill.BaseSpell(1768) == 1768, "Retail keys and reads the base spell")
    local map = { [1767] = "b9" }
    Ranks.Claim(map, 1766, "b1")
    Ranks.Claim(map, 1767, "b2")
    Check(map[1766] == "b1" and map[1767] == "b9" and map[1768] == nil, "a Retail claim takes the ID only, first claim wins")
    local set = Ranks.Expand({ [772] = true })
    Check(set[772] and next(set, 772) == nil and next(set) == 772, "a Retail aura set stays as listed")
    local name = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) if id ~= 999001 then return name(id) end end
    Check(C.Catalog.Exists({ id = 304, spell = 999001, known = false }), "Retail keeps every unlearned record")
    C_Spell.GetSpellName = name
    local Presets = C.Presets
    local count = 0
    for spec in pairs(Presets.RAID_ESSENTIALS) do
        CompactGuide(C, spec)
        count = count + 1
    end
    Check(count == 40, "missing Retail specialization")
    Check(totals.retail >= 474, "Retail buff ordering lost candidates: " .. totals.retail)
    Check(C.FOREVER_PRESETS == nil and Has(Presets.Defensives(4), 31224) and Has(Presets.Category("interrupts", 4), 1766)
        and #select(2, Presets.Category("offensive", 4, 260)) > 0 and Has(Presets.RACIALS, 58984),
        "Retail keeps its own preset lists")
    Check(#Presets.CONSUMABLES == 2 and Presets.CONSUMABLES[2].item == 224464 and next(Presets.STOCK) == nil,
        "Retail keeps its two Healthstones")
end

------------------------------------------------------------------ Forever: the list
local W = Load(true)
local C, NS = W.C, W.NS
local CDM = NS.CDM
local Ranks, Fill, Catalog, Resolve, Index = C.Ranks, C.EntryFill, C.Catalog, C.Resolve, C.Index
do
    Check(Ranks.on == true, "Forever loads the rank families")
    local count, owner = 0, {}
    for base, family in pairs(C.RANK_FAMILIES) do
        count = count + 1
        Check(family[1] == base and #family > 1, "family " .. base .. " starts with its key and has ranks")
        for i = 1, #family do
            local id = family[i]
            Check(type(id) == "number" and id > 0 and id % 1 == 0 and owner[id] == nil, "rank " .. tostring(id) .. " listed once")
            owner[id] = base
            Check(Ranks.Canon(id) == base and Ranks.Family(id) == family, "rank " .. id .. " finds its family")
        end
    end
    Check(count > 250, "Enhance QoL's families are all there: " .. count)
    Check(table.concat(Ranks.Family(1768), ",") == "1766,1767,1768,1769", "Kick's four ranks, first rank first")
    Check(table.concat(Ranks.Family(19647), ",") == "19244,19647", "a pet ability's ranks (Spell Lock)")
    Check(owner[99133] == nil and Ranks.Canon(99133) == 99133 and Ranks.Family(99133) == nil,
        "an ID outside every family stands for itself")
end

------------------------------------------------------------------ Forever: the presets
do
    local Presets, FOREVER = C.Presets, C.FOREVER_PRESETS
    Check(FOREVER and Presets.Defensives(4) == FOREVER.defensives[4] and Has(Presets.Defensives(4), 5277)
        and not Has(Presets.Defensives(4), 31224), "Forever's Defensives default is its own list")
    local byClass, bySpec = Presets.Category("interrupts", 4, 260)
    Check(byClass == FOREVER.interrupts[4] and Has(byClass, 1766) and #bySpec == 0, "the picker groups by class only")
    for _, name in ipairs(Presets.CATEGORY_ORDER) do
        Check(Presets.CATEGORY_CLASS[name] == (FOREVER[name] or C.EMPTY), "group " .. name .. " is Forever's")
    end
    Check(Presets.RACIALS == FOREVER.racials and Has(Presets.RACIALS, 20600) and Has(Presets.RACIALS, 1259718)
        and Has(Presets.RACIALS, 1259823) and not Has(Presets.RACIALS, 58984), "Forever's racials are its own list")
    -- Every listed cast ID is its spell's first rank.
    for _, name in ipairs(Presets.CATEGORY_ORDER) do
        for _, list in pairs(FOREVER[name]) do
            for _, id in ipairs(list) do Check(Ranks.Canon(id) == id, name .. " lists the first rank of " .. id) end
        end
    end
    for _, id in ipairs(FOREVER.racials) do Check(Ranks.Canon(id) == id, "racials list the first rank of " .. id) end
    -- Potions and racials: the Healthstone and the health potion, then the
    -- mana potions, the other potions and the bandages, each one family.
    local K, Catalog = C.Const.SPELL_CATEGORY, C.Catalog
    local FAMILIES = { { 5512, K.HEALTHSTONE }, { 118, K.HEALTH_POTION }, { 2455, K.MANA_POTION, FOREVER.manaPotions },
        { 2459, K.FOREVER_COMBAT_POTION, FOREVER.combatPotions }, { 1251, K.BANDAGE, FOREVER.bandages } }
    Check(#Presets.CONSUMABLES == #FAMILIES, "Forever has five consumable families")
    local seen = {}
    for i, family in ipairs(FAMILIES) do
        local consumable = Presets.CONSUMABLES[i]
        local items = Presets.CATEGORY_ITEMS[family[2]]
        Check(consumable.item == family[1] and consumable.category == family[2] and items[1] == family[1]
            and Presets.STOCK[family[1]] == family[2] and (family[3] == nil or items == family[3]),
            "consumable family " .. i .. " is item " .. family[1])
        for _, item in ipairs(items) do
            Check(not seen[item], "item " .. item .. " is in one family")
            seen[item] = true
        end
    end
    Check(K.MANA_POTION < 0 and K.FOREVER_COMBAT_POTION < 0 and K.BANDAGE < 0, "the Suite's own categories are negative")
    Check(Catalog.ItemName(2455) == "Mana potion" and Catalog.ItemName(2459) == "Combat potion"
        and Catalog.ItemName(1251) == "Bandage", "the new families go by their titles")
    Check(Has(FOREVER.combatPotions, 13442) and not Has(FOREVER.combatPotions, 13446) and not Has(FOREVER.combatPotions, 13444)
        and Has(FOREVER.manaPotions, 13444) and Has(FOREVER.bandages, 14530), "each potion is in its own family")
end

------------------------------------------------------------------ Forever: the learned rank
do
    -- A Rogue with Kick rank 4: rank 1 is unlearned.
    W.known = { [1769] = true }
    Resolve.SpellsChanged()
    Check(Ranks.Learned(1766) == 1769 and Ranks.Learned(1767) == 1769, "the highest learned rank stands for the family")
    Check(Ranks.Override(1766) == 1769 and Ranks.Override(1769) == nil, "an entry of rank 1 follows rank 4")
    Check(Fill.Known(1766) == true, "the family is known while any rank is")
    Check(Fill.KeySpell(1768) == 1766 and Fill.BaseSpell(1768) == 1769, "keys take the first rank, reads the learned one")
    -- Kept until the spell book may have changed.
    W.known = { [1768] = true }
    Check(Ranks.Learned(1766) == 1769, "the learned rank is kept until the spell book changes")
    Resolve.SpellsChanged()
    Check(Ranks.Learned(1766) == 1768, "Resolve.SpellsChanged reads the spell book again")
    -- The pet's book after the player's (Spell Lock is the Felhunter's).
    W.pet[19647] = true
    Resolve.SpellsChanged()
    Check(Ranks.Learned(19244) == 19647 and Fill.Known(19244) == true, "a pet ability's rank comes from the pet's book")
    -- Nothing learned: the family keys and reads its first rank, unknown.
    Check(Ranks.Learned(1752) == nil and Fill.BaseSpell(1757) == 1752 and Fill.Known(1757) == false,
        "an unlearned family reads its first rank and is unknown")
end

------------------------------------------------------------------ Forever: spell and aura entries
do
    -- A Sinister Strike key saved at rank 2 while the Rogue knows rank 5.
    W.known = { [1760] = true }
    Resolve.SpellsChanged()
    local entry = { key = "s1757" }
    Check(Fill.Fill(entry, "s1757"), "a saved rank fills")
    Check(entry.key == "s1757" and entry.id == 1757 and entry.base == 1760 and entry.spell == 1760 and entry.known == true,
        "a saved rank keeps its key and reads the learned rank")
    W.known = { [8621] = true }
    Resolve.SpellsChanged()
    Check(Fill.Fill(entry, "s1757") and entry.base == 8621 and entry.spell == 8621 and entry.known == true,
        "it follows the next rank-up")
    -- An aura: Rend rank 7 carries 11574.
    W.known = {}
    Resolve.SpellsChanged()
    local rend = { key = "d772" }
    Check(Fill.Fill(rend, "d772"), "a debuff key fills")
    local family = Ranks.Family(772)
    for i = 1, #family do Check(rend.auraIDs[family[i]], "the debuff matches rank " .. family[i]) end
    local fireball = { key = "a99133" }
    Check(Fill.Fill(fireball, "a99133") and fireball.auraIDs[99133] and next(fireball.auraIDs, 99133) == nil
        and next(fireball.auraIDs) == 99133, "an aura outside every family keeps its one ID")
end

do
    -- Both attacks grant the caster a buff. Death Mark stays on the enemy.
    local harmful = C_Spell.IsSpellHarmful
    C_Spell.IsSpellHarmful = function(id) return id == 400573 or id == 14278 or id == 1316709 end
    W.sets[2] = { 199342, 200237, 200554 }
    W.infos[199342], W.infos[200237], W.infos[200554] = Info(199342, 2, 400573), Info(200237, 2, 14278), Info(200554, 2, 1316709)
    W.infos[199342].linkedSpellIDs = { 1337226 }
    Catalog.Rebuild()
    local entry = {}
    Check(Fill.Fill(entry, "b199342") and entry.unit == "player" and entry.auraIDs[1337226], "Arcane Blast stacks tracked on enemy")
    Check(Fill.Fill(entry, "b200237") and entry.unit == "player", "Ghostly Strike dodge buff tracked on enemy")
    Check(Fill.Fill(entry, "b200554") and entry.unit == "target", "Death Mark lost its target")
    W.infos[199342].linkedSpellIDs = { 99133 }
    Catalog.Rebuild()
    Check(Fill.Fill(entry, "b199342") and entry.unit == "target", "new aliases must use native targeting")
    C_Spell.IsSpellHarmful = harmful
    W.sets[2], W.infos[199342], W.infos[200237], W.infos[200554] = {}, nil, nil, nil
end

do
    local expected = {
        [1482] = { arcane = 12042, fire = 11129, frost = 12472 },
        [1484] = { balance = 16914, feral = 1322605, guardian = 407995, restoDruid = 408120 },
        [1485] = { beasts = 19574, marks = 1310687, survival = 1317257 },
        [1486] = { holyPaladin = 1311606, protPaladin = 20925, ret = 20271 },
        [1487] = { discipline = 402174, holyPriest = 401859, shadow = 8092 },
        [1488] = { assassination = 14177, combat = 13750, subtlety = 1316709 },
        [1489] = { elemental = 16166, enhancement = 17364, restoShaman = 408521 },
        [1490] = { affliction = 18288, demonology = 18708, destruction = 1293817 },
        [1491] = { arms = 12294, fury = 23881, protWarrior = 23922 },
    }
    local cooldown = {
        arcane = 120, fire = 1318827, frost = 1312002,
        balance = 16689, feral = 1238122, guardian = 1238122,
        restoDruid = 16689, beasts = 19434, marks = 3044,
        survival = 1495, holyPaladin = 26573, protPaladin = 879,
        ret = 2812, discipline = 8092, holyPriest = 10060,
        shadow = 17, assassination = 14185, combat = 14278,
        subtlety = 13877, elemental = 408490, enhancement = 408490,
        restoShaman = 408490, affliction = 6353, demonology = 6353,
        destruction = 6353, arms = 1240193, fury = 1240193,
        protWarrior = 12809,
    }
    for spec, builds in pairs(expected) do
        local guide = C.GuideProfiles[spec]
        Check(guide and guide.moves[guide.order[1]] == 2, "missing Forever aura priorities " .. spec)
        local priorities = { [CompactGuide(C, spec)] = true }
        for build, first in pairs(builds) do
            local icons = CompactGuide(C, spec, build)
            Check(not priorities[icons], "Forever build lacks its own buff priority: " .. build)
            priorities[icons] = true
            local row = C.Presets.RaidEssentials(spec, build)
            Check(row and row[1] == first, "missing Forever build: " .. build)
            Check(Has(C.Presets.RaidEssentials(spec), first), "no fallback for " .. build)
            Check(Has(row, cooldown[build]), "missing rotation cooldown for " .. build)
            local unique = {}
            for _, spell in ipairs(row) do
                Check(not unique[spell] and Ranks.Canon(spell) == spell, "duplicate or non-base preset " .. spell)
                unique[spell] = true
            end
        end
    end
    Check(totals.builds >= 218 and totals.fallback >= 73,
        "Forever buff ordering lost candidates: " .. totals.builds .. " builds, " .. totals.fallback .. " fallback")
    -- These 21-point talents are reachable with 30 points in a different tree.
    for build, extra in pairs({arms={12328}, fury={12292}, protWarrior={12292,12328}}) do
        for _, spell in ipairs(extra) do
            Check(Has(C.Presets.RaidEssentials(1491, build), spell), build .. " lost a hybrid talent")
        end
    end
    Check(Has(C.Presets.RaidEssentials(1487, "holyPriest"), 724), "Holy lost Lightwell")
    Check(Has(C.Presets.RaidEssentials(1487), 724), "Priest fallback lost Lightwell")
    Check(C.GuideProfiles[1482].moves[199308] == 2, "Pyroblast ranks need a target timer")
    Check(C.GuideProfiles[1486].moves[200383] == 2, "Iron Creed missing")
    Check(C.GuideProfiles[1489].moves[200335] == 2, "Water Shield missing")
    local records = { [199888] = { key = "b199888", family = 2, known = true },
        [200456] = { key = "b200456", family = 2, known = true } }
    local defaults = { "b199888", "b200456" }
    Check(#C.PresetBuffs(1487, "shadow", defaults, records, {}) == 0, "Shadow took Holy's Prayer of Mending icons")
    Check(table.concat(C.PresetBuffs(1487, "holyPriest", defaults, records, {})) == "b200456", "Prayer of Mending doubled")
    records[200456].known = false
    Check(table.concat(C.PresetBuffs(1487, "holyPriest", defaults, records, {})) == "b199888", "personal Prayer of Mending lost")
    Check(Has(C.GuideProfiles[1489].auras, "a1238931") and Has(C.GuideProfiles[1489].auras, "a16257")
        and Has(C.GuideProfiles[1490].auras, "a440873"), "Forever passives displaced active procs")
    Check(Ranks.Canon(1285372) == 1856, "Vanish must include rank 3")
    Check(Ranks.Canon(1325758) == 1316709 and Ranks.Canon(1329549) == 1329283, "missing rogue ranks")
    for _, item in ipairs({ 250937, 250943, 250949, 250954 }) do
        Check(Has(C.FOREVER_PRESETS.combatPotions, item), "missing combat potion " .. item)
    end
end

------------------------------------------------------------------ Forever: Blizzard's records, routing and presets
W.Views()
W.classID = 8
C.state.specID = 63
-- Blizzard's Kick record names rank 1, its Ice Barrier record rank 3.
-- Perception (the Human racial) is a Utility record hidden by default.
W.infos[301], W.infos[302], W.infos[303] = Info(301, 0, 1766), Info(302, 1, 13032), Info(303, 1, 20600, true, 2)
W.sets[0], W.sets[1] = { 101, 301 }, { 302, 303 }
W.known = { [1769] = true, [1760] = true, [13033] = true, [20600] = true }
Resolve.SpellsChanged()
Check(Catalog.Ready() and Catalog.Rebuild() == true, "the catalog reads")
C.views.c1.on = true
C.lists = CDM.CleanLists({ specs = { [63] = { c1 = { "b301", "s1757" } } } })
local plans = Resolve.Build()
local E = C.entries
do
    Check(plans.c1 and Keys(plans.c1.entries) == "b301,s1757", "the custom bar: " .. (plans.c1 and Keys(plans.c1.entries) or "none"))
    local kick, strike = E.b301, E.s1757
    Check(kick.base == 1766 and kick.override == 1769 and kick.spell == 1769, "Blizzard's rank 1 record reads rank 4")
    Check(strike.base == 1760 and strike.spell == 1760, "the saved rank reads the learned one")
    Index.Rebuild()
    for _, id in ipairs(Ranks.Family(1766)) do Check(Has(Index.bySpell[id], kick), "Kick rank " .. id .. " routes to the entry") end
    for _, id in ipairs(Ranks.Family(1752)) do
        Check(Has(Index.bySpell[id], strike), "Sinister Strike rank " .. id .. " routes to the entry")
    end
    local calls = 0
    Index.ForSpell(1768, nil, function(entry) calls = calls + (entry == kick and 1 or 0) end)
    Check(calls == 1, "an event of another rank reaches the entry once")
    -- Blizzard's override wins; without one the entry keeps the learned rank.
    Catalog.OnOverride(1766, 1768)
    Check(kick.spell == 1768 and kick.override == 1768, "Blizzard's own override wins")
    Catalog.OnOverride(1766, nil)
    Check(kick.spell == 1769 and kick.override == 1769, "without Blizzard's override the learned rank comes back")
    Check(Catalog.OnOverride(1766, nil) == false, "an unchanged override event changes nothing")
    -- Potions and racials: the five families, then the racial's record.
    Check(plans.ext and Keys(plans.ext.entries) == "i5512,i118,i2455,i2459,i1251,b303",
        "Potions and racials: " .. (plans.ext and Keys(plans.ext.entries) or "no bar"))
    -- Ice Barrier (the Mage's Defensives preset 11426, rank 1) finds
    -- Blizzard's rank 3 record.
    local defensives = plans.def and Keys(plans.def.entries) or "no bar"
    Check(("," .. defensives .. ","):find(",b302,", 1, true) and E.s11426 == nil,
        "the Defensives preset takes Blizzard's Ice Barrier record: " .. defensives)
end
-- Forever lists Retail rows on Potions and racials whose spell it lacks: no
-- name and no icon. Unlearned, they stay out of the preview and the picker
-- (a question mark and "b200345" before); an unlearned real spell stays in.
do
    local name, texture = C_Spell.GetSpellName, C_Spell.GetSpellTexture
    C_Spell.GetSpellName = function(id) if id ~= 999001 then return name(id) end end
    C_Spell.GetSpellTexture = function(id) if id ~= 999001 then return texture(id) end end
    W.infos[304], W.infos[305] = Info(304, 5, 999001, false), Info(305, 5, 9484, false)
    W.sets[5] = { 304, 305 }
    Check(Catalog.Rebuild() == true, "the Potions rows arrive")
    C.state.preview = true
    local preview = Resolve.Build()
    local keys = "," .. Keys(preview.ext.entries) .. ","
    Check(not keys:find(",b304,", 1, true) and keys:find(",b305,", 1, true), "the preview leaves out the void row only: " .. keys)
    local listed = {}
    for _, row in ipairs(Catalog.List(1)) do listed[row.key] = true end
    Check(not listed.b304 and listed.b305 and listed.b301, "the picker leaves out the void row only")
    Check(not Catalog.Exists(C.Catalog.records[304]) and Catalog.Exists(C.Catalog.records[305]), "Catalog.Exists tells them apart")
    W.infos[304].isKnown = true
    Check(Catalog.Rebuild() == true and Catalog.Exists(C.Catalog.records[304]), "a learned record always counts")
    C.state.preview = false
    W.infos[304], W.infos[305], W.sets[5] = nil, nil, nil
    C_Spell.GetSpellName, C_Spell.GetSpellTexture = name, texture
    Check(Catalog.Rebuild() == true, "the rows leave again")
    plans = Resolve.Build()
end
-- A rank-up in combat asks for a build; an unchanged spell book does not.
do
    W.combat = true
    Check(Resolve.SpellsChanged() == true and Resolve.RefillChanged() == false, "an unchanged spell book needs no build")
    W.known[1760], W.known[8621] = nil, true
    Check(Resolve.SpellsChanged() == true and Resolve.RefillChanged() == true, "a rank-up in combat asks for a build")
    W.combat = false
    Resolve.SpellsChanged()
    plans = Resolve.Build()
    Check(E.s1757.base == 8621 and E.s1757.spell == 8621, "the build reads the new rank")
end

-- Exercise the runtime with the native currency rows out of display order.
do
    local world = Load(true)
    local c, client = world.C, world.NS.Client
    world.Views()
    local group, tree, class = 1, 1, "MAGE"
    UnitClass = function() return class, class, world.classID end
    C_SpecializationInfo.GetActiveSpecGroup = function() return group end
    C_SpecializationInfo.GetCombatConfigIDForSpecGroup = function(g) return g + 10 end
    C_Traits = {
        GetConfigInfo = function(id) assert(id == 10 + group) return { treeIDs = { 201 } } end,
        GetGroupDisplayInfoByTreeID = function(id)
            assert(id == 201)
            return { { groupID = 5 }, { groupID = 7 }, { groupID = 8 } }
        end,
        GetGroupCurrencyInfo = function(_, ids)
            local rows = {}
            for i = 3, 1, -1 do
                local points = tree == -1 and world.Secret() or tree == i and 31 or 10
                rows[#rows + 1] = { traitNodeGroupID = ids[i], currencyInfos = { { spent = points } } }
            end
            return rows
        end,
    }
    local display = C_Traits.GetGroupDisplayInfoByTreeID
    C_Traits.GetGroupDisplayInfoByTreeID = nil
    Check(client.ForeverBuild() == nil, "missing display metadata must keep the class fallback")
    C_Traits.GetGroupDisplayInfoByTreeID = display
    world.known = { [12042] = true, [2139] = true, [11958] = true, [11129] = true }
    world.sets[2] = { 199184, 199271, 199342, 199187, 199206, 199272, 199273, 199297, 199316, 199233, 199234, 199270 }
    for _, id in ipairs(world.sets[2]) do
        local aura = Info(id, 2, id + 50000, true)
        aura.hasAura, aura.selfAura = true, true
        world.infos[id] = aura
    end
    world.sets[1] = { 119001, 119002 }
    world.infos[119001], world.infos[119002] = Info(119001, 1, 500001, true), Info(119002, 1, 500002, true)
    c.state.specID, c.state.raidEssentials = 1482, true
    c.Catalog.Rebuild()
    local plan = c.Resolve.Build()
    Check(plan.ess.entries[1].key == "s12042" and plan.uti.entries[1].key == "s2139"
        and plan.def.entries[1].key == "s11958", "raid, interrupt and defense split")
    Check(c.Presets.preferredPotions[1] == 250937, "caster stock priority")
    Check(Keys(plan.uti.entries) == "s2139", "Forever Utility appended unrelated viewer entries")
    Check(Keys(plan.buf.entries) == "b199342,b199273,b199184,b199270,b199233,b199234", "Arcane buff priority")
    tree = 2
    c.Resolve.SpellsChanged()
    Check(c.Resolve.Build().ess.entries[1].key == "s11129", "same group respec")
    Check(c.entries.b199270 and c.entries.b199270.slot == "buf" and Keys(c.plans.buf.entries):find("b199270", 1, true),
        "Fire lost Clearcasting after the talent switch")
    Check(not Keys(c.plans.buf.entries):find("b199233", 1, true), "Fire retained Arcane buffs")
    tree, world.known[1240047] = 3, true
    c.Resolve.SpellsChanged()
    c.Resolve.Build()
    Check(c.entries.s1312002 and c.entries.s1312002.spell == 1240047 and c.entries.s1312002.slot == "ess",
        "learned Ice Lance rank missing without a native cooldown record")
    world.known[1240047] = nil
    group, tree, c.state.specID = 2, 1, 51482
    Check(c.Resolve.Build().ess.entries[1].key == "s12042", "secondary group kept the old talent build")
    c.lists = world.CDM.CleanLists({ specs = { [51482] = { ess = { "s2139" } } }, replace = { [51482] = { ess = true } } })
    Check(Keys(c.Resolve.Build().ess.entries) == "s2139", "explicit bar lost to preset")
    c.lists, c.state.raidEssentials = world.CDM.CleanLists(nil), false
    Check(Keys(c.Resolve.Build().ess.entries) == "b101" and not c.Presets.preferredPotions, "opt-out did not restore Blizzard")
    tree = 0
    Check(not client.ForeverBuild(), "tied trees picked a role")
    tree = -1
    Check(not client.ForeverBuild(), "secret points picked a role")
    class, tree = "DRUID", 2
    Check(client.ForeverBuild() == "feral", "default Feral tree")
    world.known[1238070] = true
    Check(client.ForeverBuild() == "guardian", "highest Primal Bite rank must identify a bear")
    c.state.raidEssentials = true
    c.Presets.SelectBuild(true)
    local function Count(item) return (item == 13455 or item == 250943) and 1 or 0 end
    Check(c.Presets.StockedPotion(c.Presets.preferredPotions, Count) == 13455, "bear prefers Stoneshield")
    class, tree, c.state.specID = "ROGUE", 2, 1488
    Check(not Keys(c.Resolve.Build().ext.entries):find("i2455", 1, true), "Rogues cannot spend mana")
    local function Mixed(item) return (item == 250938 or item == 250949) and 1 or 0 end
    Check(c.Presets.StockedPotion(c.Presets.preferredPotions, Mixed) == 250938, "lowest Frenzy before Mender's")
    c.state.raidEssentials = false
    Check(Keys(c.Resolve.Build().ext.entries):find("i2455", 1, true), "opt-out lost a stock family")

    -- A /reload in combat: the first build stages on the class fallback and
    -- the end of the fight brings the talent build's list and its potion.
    class, tree, c.state.specID, c.state.raidEssentials = "MAGE", 1, 1482, true
    c.state.foreverBuild, c.Presets.preferredPotions = nil, nil
    c.Resolve.SpellsChanged()
    world.combat = true
    c.Resolve.Build(true, true)
    local staged
    while not staged do staged = c.Resolve.Build(true, false) end
    Check(Keys(staged.ess.entries) == "s12042,s11129,b101" and not c.Presets.preferredPotions, "combat reads no talents")
    -- The unit's combat flag can still be set in PLAYER_REGEN_ENABLED.
    world.combat, world.flagged = false, true
    Check(c.Resolve.ResumeConditions() == true, "the end of combat did not ask for the talent build's list")
    Check(Keys(c.Resolve.Build().ess.entries) == "s12042,b101" and c.Presets.preferredPotions[1] == 250937,
        "the end of combat kept the class fallback")
    -- A build under the lingering flag keeps the known talents, and the next one reads them.
    tree = 2
    c.Resolve.SpellsChanged()
    Check(Keys(c.Resolve.Build().ess.entries) == "s12042,b101", "the combat flag alone erased the known talent build")
    world.flagged = false
    Check(Keys(c.Resolve.Build().ess.entries) == "s11129,b101", "the build after the combat flag kept the old talents")
    -- An unchanged fight builds nothing; a respec event in combat waits for its end.
    world.combat = true
    c.Resolve.SpellsChanged()
    c.Resolve.Build()
    world.combat = false
    Check(c.Resolve.ResumeConditions() == false and c.Resolve.ResumeConditions() == false, "an unchanged fight asked for a build")
    world.combat = true
    c.Resolve.SpellsChanged()
    world.combat, tree = false, 1
    Check(c.Resolve.ResumeConditions() == true and Keys(c.Resolve.Build().ess.entries) == "s12042,b101", "a respec in combat was lost")
    -- An own list and the opt-out stay as they are.
    local own = world.CDM.CleanLists({ specs = { [1482] = { ess = { "s2139" } } }, replace = { [1482] = { ess = true } } })
    for _, case in ipairs({ { own, true, "s2139" }, { world.CDM.CleanLists(nil), false, "b101" } }) do
        c.lists, c.state.raidEssentials, c.state.foreverBuild = case[1], case[2], nil
        world.combat = true
        c.Resolve.SpellsChanged()
        Check(Keys(c.Resolve.Build().ess.entries) == case[3], "in combat: " .. case[3])
        world.combat = false
        c.Resolve.ResumeConditions()
        Check(Keys(c.Resolve.Build().ess.entries) == case[3], "after combat: " .. case[3])
    end
    c.lists, c.state.raidEssentials = world.CDM.CleanLists(nil), true

    -- The new preference reaches the shown potion: its entry changes no
    -- field, so the flush refreshes the item entries once.
    local noop, queue, refreshed = function() end, {}, {}
    C_Timer = { After = function(_, fn) queue[#queue + 1] = fn end }
    local function Frame()
        local fns = queue
        queue = {}
        for i = 1, #fns do fns[i]() end
    end
    world.S.NewUnitRunner = function() return function(_, _, _, fn, a, b) fn(a, b) end, noop, noop end
    world.S.Dispatch = function(fn, ...) return fn(...) end
    c.Layout = { dirty = {}, Request = noop, Flush = noop, ApplyAll = noop, Apply = noop }
    c.Preview, c.ActionGlows, c.ActionUsableGlows = { Decorate = noop }, { Refresh = noop }, {}
    c.Icons = { Texture = noop, Sync = function(slot)
        for _, entry in ipairs(c.plans[slot] and c.plans[slot].entries or {}) do entry.icon = entry.icon or {} end
    end }
    c.Auras, c.Native = { Sync = noop, Restyle = noop }, { Apply = noop }
    c.Visibility = { ApplyAll = noop, Apply = noop, SyncVisualAll = noop }
    c.Time = { Refresh = function(entry, reason) refreshed[entry.key] = reason end, BeginQueries = noop, EndQueries = noop }
    c.Effects = { Update = noop, Usable = noop, CombatChanged = noop }
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Flush.lua"))("MSUF_Suite_CooldownManager", world.P)
    local F = c.Flush
    F.BindDataUnits(noop, c.Index.Rebuild, noop, noop, noop)
    local function Resolved()
        for key in pairs(refreshed) do refreshed[key] = nil end
        F.dirty.resolve = true
        F.Schedule()
        Frame()
    end
    Resolved()
    Resolved()
    Check(c.entries.i2459.icon and next(refreshed) == nil, "an unchanged build refreshed an entry")
    tree = 3
    c.Resolve.SpellsChanged()
    Resolved()
    Check(next(refreshed) == nil, "a build with the same potions refreshed an entry")
    class, tree, c.state.specID = "DRUID", 3, 1484
    c.Resolve.SpellsChanged()
    Resolved()
    Check(c.Presets.preferredPotions[1] == 250949 and refreshed.i2459 == "item", "the shown potion missed the new talent build")

    -- Check the learned cast rank even without a native viewer record.
    class, tree, c.state.specID, world.classID = "WARRIOR", 3, 1491, 1
    world.known = { [1240289] = true, [1329555] = true }
    c.Resolve.SpellsChanged()
    c.Resolve.Build()
    Check(c.entries.s100 and c.entries.s100.spell == 1240289 and c.entries.s100.slot == "uti",
        "Defensive Stance Charge must share the Charge timer")
    Check(c.entries.s1329555 and c.entries.s1329555.slot == "ess", "Protection lost Reckless Swings")
    class, tree, c.state.specID, world.classID = "HUNTER", 2, 1485, 3
    world.known = { [14266] = true }
    c.Resolve.SpellsChanged()
    c.Resolve.Build()
    Check(not c.entries.s2973, "Marksmanship put a melee filler on Essential")
    tree = 3
    c.Resolve.SpellsChanged()
    c.Resolve.Build()
    Check(c.entries.s2973 and c.entries.s2973.spell == 14266, "Survival lost Raptor Strike")
end

-- Offline reorder of an unobserved Forever class stores plain spell keys on Utility;
-- once Blizzard supplies native records, the live bar and editor keep the requested
-- order with one entry per spell and still append other native Utility spells.
do
    local world = Load(true)
    world.Views()
    local c, cdm = world.C, world.CDM
    world.NS.Client.ForeverBuild = function() return nil end
    world.NS.Database.GetActiveProfileName = function() return "main" end
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Editor.lua"))("CDM", world.P)
    local config = { listsData = "", spellsData = "", raidEssentials = true, uti_on = true, ess_on = true }
    local function Ctx() return c.Editor.Context(1482, 8, config, "MAGE") end
    local page = { ID = "cooldownManager", Spec = function() return 1482 end,
        SlotInfo = function(k) return cdm.SLOTS[cdm.SLOT_INDEX[k]] end, Family = function() return 1 end,
        EntryKey = function(e) return e.key end, Entries = function(k) return Ctx().bars[k] end,
        Catalog = function() return {} end }
    local opts = { CDMPage = page, Suite = world.NS, S = { CooldownManagerBarEntries = function() end },
        Get = function(_, k) return config[k] end, Set = function(_, k, v) config[k] = v; return true end,
        Combat = function() return false end, WithHistory = function(_, _, fn) fn() end }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/CooldownManager/CooldownManagerLists.lua"))("options", opts)
    Check(page.MoveEntry("s1953", "uti", "s2139", 1), "offline Utility reorder failed")
    c.lists = cdm.Codec.DecodeLists(config.listsData)
    world.known = { [1953] = true, [2139] = true, [475] = true, [122] = true, [118] = true }
    world.sets[1] = { 199185, 199235, 199264, 199500 }
    world.infos[199185] = Info(199185, 1, 1953, true, 1)
    world.infos[199235] = Info(199235, 1, 122, true, 4)
    world.infos[199264] = Info(199264, 1, 2139, true, 0)
    world.infos[199500] = Info(199500, 1, 118, true, 0)
    c.state.specID, c.state.raidEssentials = 1482, true
    c.Catalog.Rebuild()
    local live = Keys(c.Resolve.Build().uti.entries)
    Check(live == "s1953,s2139,s475,s122,b199500", "offline reordered Utility duplicated native records: " .. live)
    local rows = {}
    for _, id in ipairs(world.sets[1]) do
        local rec = c.Catalog.records[id]
        rows[#rows + 1] = { key = rec.key, name = rec.key, texture = rec.spell, spell = rec.spell,
            family = rec.family, slot = rec.bar, known = rec.known }
    end
    rows.defaults = { ess = {}, uti = c.Catalog.defaultByBar.uti, buf = {}, bar = {} }
    world.NS.RootDB = { cdmEditorCatalog = { main = { [1482] = rows } } }
    c.Catalog.content = c.Catalog.content + 1
    local edited = Keys(Ctx().bars.uti)
    Check(edited == live, "editor Utility differed from live after catalog load: " .. edited)
end

-- Forever form/stance rules must keep matching after training a higher rank
-- (Devotion Aura 465 -> 10290, Bear Form 5487 -> Dire Bear Form 9634).
do
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/DisplayRules.lua"))("MSUF_Suite_CooldownManager",
        { NS = W.NS, Suite = W.S, CDM = C })
    local prevForm, prevFormInfo = _G.GetShapeshiftForm, _G.GetShapeshiftFormInfo
    local activeSpell = 10290
    rawset(_G, "GetShapeshiftForm", function() return 1 end)
    rawset(_G, "GetShapeshiftFormInfo", function() return nil, nil, nil, activeSpell end)
    Check(not C.DisplayRules.FormHidden({ formRule = 465 }), "rank 2 Devotion Aura must match saved rank 1 form rule")
    Check(C.DisplayRules.FormHidden({ formRule = 465, formOutside = true }), "outside rule must hide on higher rank")
    activeSpell = 9634
    Check(not C.DisplayRules.FormHidden({ formRule = 5487 }), "Dire Bear Form must match saved Bear Form rule")
    activeSpell = 768
    Check(C.DisplayRules.FormHidden({ formRule = 5487 }), "Cat Form must stay hidden under Bear Form rule")
    rawset(_G, "GetShapeshiftForm", prevForm)
    rawset(_G, "GetShapeshiftFormInfo", prevFormInfo)
end

print(("CDM Forever spell ranks: %d checks passed"):format(checks))
