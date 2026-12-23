local _, P = ...
local C = P.CDM
-- Default contents of the Defensives bar: personal defensive cooldowns per
-- class (classID), strongest first, then the class's raid-wide damage
-- reduction. Talent choices and replaced spells are listed side by side:
-- the bar only shows spells the character knows, so an entry for another
-- build costs nothing. Healer throughput cooldowns and externals stay on the
-- Blizzard bars. A user list for the bar replaces this default.
local Presets = {}
C.Presets = Presets
local SPELL_CATEGORY = C.Const.SPELL_CATEGORY

local DEFENSIVES = {
    [1] = { -- Warrior
        871,     -- Shield Wall
        12975,   -- Last Stand
        118038,  -- Die by the Sword
        184364,  -- Enraged Regeneration
        202168,  -- Impending Victory
        383762,  -- Bitter Immunity
        23920,   -- Spell Reflection
        392966,  -- Spell Block
        1160,    -- Demoralizing Shout
        97462,   -- Rallying Cry
    },
    [2] = { -- Paladin
        642,     -- Divine Shield
        31850,   -- Ardent Defender
        86659,   -- Guardian of Ancient Kings
        212641,  -- Guardian of Ancient Kings (glyphed)
        389539,  -- Sentinel
        387174,  -- Eye of Tyr
        498,     -- Divine Protection
        403876,  -- Divine Protection (Retribution)
        184662,  -- Shield of Vengeance
        205191,  -- Eye for an Eye
        633,     -- Lay on Hands
    },
    [3] = { -- Hunter
        186265,  -- Aspect of the Turtle
        264735,  -- Survival of the Fittest
        109304,  -- Exhilaration
    },
    [4] = { -- Rogue
        31224,   -- Cloak of Shadows
        5277,    -- Evasion
        199754,  -- Riposte
        1966,    -- Feint
        185311,  -- Crimson Vial
    },
    [5] = { -- Priest
        47585,   -- Dispersion
        19236,   -- Desperate Prayer
        586,     -- Fade
        15286,   -- Vampiric Embrace
    },
    [6] = { -- Death Knight
        48792,   -- Icebound Fortitude
        55233,   -- Vampiric Blood
        48707,   -- Anti-Magic Shell
        49039,   -- Lichborne
        48743,   -- Death Pact
        219809,  -- Tombstone
        194679,  -- Rune Tap
        51052,   -- Anti-Magic Zone
    },
    [7] = { -- Shaman
        108271,  -- Astral Shift
        108270,  -- Stone Bulwark Totem
        198103,  -- Earth Elemental
    },
    [8] = { -- Mage
        45438,   -- Ice Block
        414658,  -- Ice Cold
        342245,  -- Alter Time
        110959,  -- Greater Invisibility
        55342,   -- Mirror Image
        235450,  -- Prismatic Barrier
        235313,  -- Blazing Barrier
        11426,   -- Ice Barrier
        414660,  -- Mass Barrier
    },
    [9] = { -- Warlock
        104773,  -- Unending Resolve
        108416,  -- Dark Pact
        132413,  -- Shadow Bulwark
        17767,   -- Shadow Bulwark (pet)
    },
    [10] = { -- Monk
        115203,  -- Fortifying Brew
        243435,  -- Fortifying Brew
        122470,  -- Touch of Karma
        115176,  -- Zen Meditation
        122278,  -- Dampen Harm
        122783,  -- Diffuse Magic
    },
    [11] = { -- Druid
        61336,   -- Survival Instincts
        22812,   -- Barkskin
        102558,  -- Incarnation: Guardian of Ursoc
        200851,  -- Rage of the Sleeper
        108238,  -- Renewal
        22842,   -- Frenzied Regeneration
    },
    [12] = { -- Demon Hunter
        198589,  -- Blur
        196555,  -- Netherwalk
        187827,  -- Metamorphosis (Vengeance)
        204021,  -- Fiery Brand
        203720,  -- Demon Spikes
        263648,  -- Soul Barrier
        196718,  -- Darkness
    },
    [13] = { -- Evoker
        363916,  -- Obsidian Scales
        374348,  -- Renewing Blaze
        374227,  -- Zephyr
    },
}

-- Retail 12.1.7 and 12.2. Wowhead, Method and Icy Veins rotations checked
-- against Warcraft Logs, both hero trees and the live and Eclipse catalogs.
-- Burst windows first, then rotational cooldowns, charges and replacements.
-- Resolve matches the learned cast or native override. Buff and proc IDs
-- belong to GuideProfiles, not to these cast lists.
local RAID_ESSENTIALS = {
    [62] = { 365350, 321507, 153626, 12051, 1241462, 205025 },                      -- Arcane Mage
    [63] = { 190319, 153561, 108853, 319836, 31661, 257541 },                       -- Fire Mage
    [64] = { 205021, 1247777, 153595, 84714, 44614, 190356, 1248829, 120, 157997 }, -- Frost Mage
    [65] = { 31884, 375576, 31821, 20473, 200025, 6940, 114165, 275773, 432459, 26573, 216331, 432472, 1241413 }, -- Holy Paladin
    [66] = { 31884, 389539, 375576, 432472, 31935, 275779, 432459, 26573, 53600, 35395, 1241413 }, -- Protection Paladin
    [70] = { 31884, 375576, 343527, 255937, 427453, 184575, 20271, 35395, 24275, 26573 }, -- Retribution Paladin
    [71] = { 107574, 167105, 227847, 1269383, 12294, 7384, 436358, 228920, 260708, 845, 376079, 163201, 6343 }, -- Arms Warrior
    [72] = { 1719, 107574, 227847, 385059, 23881, 85288, 5308, 6343, 376079, 335097, 335096, 435222 }, -- Fury Warrior
    [73] = { 107574, 385952, 2565, 23922, 6343, 436358, 228920, 376079, 163201, 190456, 435222 }, -- Protection Warrior
    [102] = { 194223, 102560, 202770, 205636, 391528, 1233346, 88747, 274281, 1233272 }, -- Balance Druid
    [103] = { 106951, 102543, 274837, 5217, 391528, 1244258, 1243807 },             -- Feral Druid
    [104] = { 50334, 204066, 391528, 1261870, 33917, 77758, 155835, 1253799, 1252871, 1269658 }, -- Guardian Druid
    [105] = { 740, 33891, 391528, 132158, 102342, 18562, 48438, 426784 },           -- Restoration Druid
    [250] = { 49028, 439843, 50842, 43265, 1263824, 195292, 1263569, 46585 },       -- Blood Death Knight
    [251] = { 51271, 439843, 47568, 279302, 1249658, 196770, 207230, 49184, 46585, 343294 }, -- Frost Death Knight
    [252] = { 42650, 1233448, 1247378, 343294, 43265, 77575, 46584, 46585 }, -- Unholy Death Knight
    [253] = { 19574, 34026, 466930, 217200, 1264359, 1308188 }, -- Beast Mastery Hunter
    [254] = { 288613, 19434, 257044, 212431, 260243, 466930, 53351 },               -- Marksmanship Hunter
    [255] = { 1250646, 259495, 1261193, 259489 },                                   -- Survival Hunter
    [256] = { 472433, 421453, 194509, 47540, 62618, 33206, 17, 8092, 32379, 10060, 1253593 }, -- Discipline Priest
    [257] = { 64843, 47788, 200183, 120517, 10060, 33076, 2050, 34861, 88625, 14914 }, -- Holy Priest
    [258] = { 10060, 228260, 263165, 120644, 8092, 1227280, 32379, 200174 },        -- Shadow Priest
    [259] = { 360194, 385627, 1856, 5938, 703, 381623, 1298826, 1293340, 1247227 }, -- Assassination Rogue
    [260] = { 13750, 1214909, 315508, 315341, 13877, 51690, 271877, 1277933, 1856, 381623, 1298826, 381989 }, -- Outlaw Rogue
    [261] = { 185313, 121471, 280719, 426591, 1856, 381623, 1298826, 1293340 },     -- Subtlety Rogue
    [262] = { 191634, 114050, 198067, 443454, 51505, 470411, 378081, 470057, 117014 }, -- Elemental Shaman
    [263] = { 384352, 114051, 197214, 444995, 17364, 60103, 187874, 470411, 470057 }, -- Enhancement Shaman
    [264] = { 114052, 98008, 108280, 444995, 61295, 5394, 73685, 73920, 378081, 443454, 51505, 470411, 1267068 }, -- Restoration Shaman
    [265] = { 1257052, 442726, 205180, 48181, 385899 },                             -- Affliction Warlock
    [266] = { 265187, 104316, 1276452, 1276467, 1276672, 264130, 196277, 385899 },  -- Demonology Warlock
    [267] = { 1122, 80240, 152108, 442726, 6353, 17962, 17877, 196447, 385899 },    -- Destruction Warlock
    [268] = { 132578, 325153, 1241059, 119582, 121253, 115181, 205523, 322507, 115399, 322109, 455139, 123986, 322101, 116847 }, -- Brewmaster Monk
    [269] = { 1249625, 123904, 113656, 1251001, 322109, 443028, 107428, 392983, 1217413, 152175, 1250566, 100784 }, -- Windwalker Monk
    [270] = { 116680, 115310, 388615, 322118, 325197, 116849, 443028, 115151, 107428, 100784, 115294, 467307, 124081 }, -- Mistweaver Monk
    [577] = { 191427, 198013, 188499, 258860, 370965, 258920, 232893, 198793, 185123, 210152, 452497 }, -- Havoc Demon Hunter
    [581] = { 212084, 207407, 390163, 204596, 258920, 263642, 247454 },             -- Vengeance Demon Hunter
    [1467] = { 375087, 357210, 433874, 357208, 359073, 370553, 360995, 355913, 368847 }, -- Devastation Evoker
    [1468] = { 370537, 359816, 363534, 370553, 357170, 360995, 355936, 373861, 366155, 370960, 357208, 357210, 355913 }, -- Preservation Evoker
    [1473] = { 395152, 403631, 409311, 404977, 370553, 396286, 357208, 360827, 357210 }, -- Augmentation Evoker
    [1480] = { 1217605, 473728, 1221150, 1246167, 1226019, 1245412, 1241937, 1259431, 1245453, 1245483 }, -- Devourer Demon Hunter
}
-- Forever 1.60.1 (71619), Hyjal Summit and Barrow Deeps. Use the build
-- for priority, including reachable off-tree cooldowns in hybrid builds.
-- Timed effects and procs are listed separately in GuideProfiles.
-- The client reports the class specialization even after a talent change.
local FOREVER = C.FOREVER_PRESETS
local builds, utility = {}, {}
if FOREVER then
    builds = {
        [1482] = { -- Mage
            arcane = { 12042, 12043, 1326079, 12051, 2136, 120, 1318827, 1312002, 11113, 12472 },
            fire = { 11129, 2136, 11113, 12043, 12051, 120, 1318827, 1312002, 12472 },
            frost = { 12472, 120, 122, 12043, 12051, 1312002, 2136, 1318827, 11113 },
        },
        [1484] = { -- Druid
            balance = { 16914, 29166, 17116, 740, 16689, 408120, 18562, 414924 },
            feral = { 1322605, 414924, 407995, 29166, 1238122, 5229, 16689, 5209 },
            guardian = { 407995, 6795, 5229, 5209, 1322605, 1238122, 414924, 16689 },
            restoDruid = { 408120, 18562, 17116, 29166, 740, 16689, 16914, 414924 },
        },
        [1485] = { -- Hunter
            beasts = { 19574, 1293241, 3045, 2643, 3044, 19434, 13813, 13795, 1510, 1495, 2973 },
            marks = { 1310687, 19434, 2643, 3045, 1293241, 3044, 13813, 13795, 1510, 1495, 2973 },
            survival = { 1317257, 2973, 19306, 13813, 3045, 2643, 1495, 1293241, 19434, 3044, 13795, 1510 },
        },
        [1486] = { -- Paladin
            holyPaladin = { 1311606, 1310911, 20216, 633, 20271, 26573, 879, 24275, 2812, 415068, 679 },
            protPaladin = { 20925, 26573, 20271, 1310994, 679, 879, 24275, 2812, 1311606, 415068 },
            ret = { 20271, 679, 26573, 24275, 1310994, 879, 2812, 1311606, 20216, 415068 },
        },
        [1487] = { -- Priest
            discipline = { 402174, 10060, 14751, 401859, 17, 8092, 1309595, 2944, 10797 },
            holyPriest = { 401859, 14751, 402174, 17, 10060, 8092, 1309595, 2944, 10797, 724 },
            shadow = { 8092, 1309595, 15286, 14751, 2944, 17, 10060, 10797, 402174, 401859 },
        },
        [1488] = { -- Rogue
            assassination = { 14177, 1329283, 13877, 14183, 14185, 14278, 14251, 1316709 },
            combat = { 13750, 13877, 1329283, 14251, 14177, 14278, 14185, 14183, 1316709 },
            subtlety = { 1316709, 14183, 14185, 14278, 1329283, 14177, 13877, 14251 },
        },
        [1489] = { -- Shaman
            elemental = { 16166, 421, 8050, 408341, 16188, 408490, 8056, 17364 },
            enhancement = { 17364, 425336, 8050, 408341, 421, 408490, 8056, 16188 },
            restoShaman = { 408521, 16188, 16190, 5394, 408341, 8050, 408490, 421, 8056 },
        },
        [1490] = { -- Warlock
            affliction = { 18288, 17877, 1122, 603, 18708, 6353, 1293817, 1225228 },
            demonology = { 18708, 18788, 17877, 1122, 603, 6353, 1293817, 1225228 },
            destruction = { 1293817, 17877, 1225228, 1122, 18708, 6353, 603 },
        },
        [1491] = { -- Warrior
            arms = { 12294, 1310222, 12292, 7384, 1719, 2687, 1240193, 1680, 1329555, 6343, 12328, 2565, 6572 },
            fury = { 23881, 1680, 12328, 1329555, 1719, 2687, 1240193, 7384, 1310222, 6343, 12292, 2565, 6572 },
            protWarrior = { 23922, 6572, 2565, 355, 2687, 6343, 12809, 7384, 1680, 1240193, 12292, 12328, 1329555, 1310222 },
        },
    }
    -- Stable class fallback for leveling, tied trees and unobserved groups.
    RAID_ESSENTIALS = {
        [1482] = { 12042, 11129, 12472, 12043, 1326079, 2136, 12051, 1312002, 120, 11113, 1318827 },
        [1484] = { 408120, 18562, 407995, 1322605, 16914, 29166, 1238122, 414924, 5229, 17116, 740, 16689, 6795 },
        [1485] = { 19574, 1310687, 1317257, 1293241, 19434, 2643, 3045, 13813, 13795, 3044, 2973, 1510, 19306, 1495 },
        [1486] = { 1311606, 20925, 20271, 679, 26573, 20216, 1310994, 879, 415068, 24275, 2812, 1310911 },
        [1487] = { 402174, 401859, 10060, 14751, 8092, 1309595, 17, 2944, 10797, 15286, 724 },
        [1488] = { 13750, 14177, 1316709, 13877, 14185, 1329283, 14183, 14251, 14278 },
        [1489] = { 408521, 16166, 17364, 425336, 16188, 16190, 421, 408490, 408341, 8050, 5394, 8056 },
        [1490] = { 1293817, 18288, 18708, 17877, 1122, 603, 6353, 1225228, 18788 },
        [1491] = { 12294, 23881, 23922, 12328, 12292, 1680, 1719, 2687, 1240193, 1310222, 1329555, 2565, 6572, 7384, 6343, 12809 },
    }
    utility = {
        [1482] = { 2139, 1953, 475, 122 },
        [1484] = { 20484, 16979, 1850, 5211, 2782, 2893, 2637, 5209, 8998 },
        [1485] = { 19801, 19577, 19503, 1499, 781, 5116, 5384, 19263, 1543, 1513 },
        [1486] = { 425609, 853, 4987, 1022, 1044, 6940, 633, 1310897, 2878, 19752 },
        [1487] = { 15487, 527, 552, 8122, 6346, 10060 },
        [1488] = { 1766, 2983, 2094, 408, 1776, 1725, 1784 },
        [1489] = { 8042, 8143, 8170, 8166, 370, 2484, 5678, 437009, 20608 },
        [1490] = { 19244, 19505, 5484, 710, 1098, 6358 },
        [1491] = { 6552, 72, 100, 20252, 1161, 5246, 694, 676, 12809 },
    }
    -- Phase 1 additions to the imported snapshot. Keep the generated input intact.
    local ranks = C.RANK_FAMILIES
    if ranks then
        ranks[100] = { 100, 1240287, 6178, 1240288, 11578, 1240289 } -- Charge, including Defensive Stance
        ranks[543] = { 543, 8457, 8458, 10223, 10225, 412232 } -- Fire Ward rank 5 variants
        ranks[1856] = { 1856, 1857, 1285372 } -- Vanish
        ranks[1316709] = { 1316709, 1325756, 1325757, 1325758 } -- Death Mark
        ranks[1329283] = { 1329283, 1329549 } -- Shank
    end
    FOREVER.defensives[1] = { 871, 12975, 18499, 20230 }
    FOREVER.defensives[2] = { 642, 498, 1311015 }
    FOREVER.defensives[4] = { 5277, 1856, 1966 }
    FOREVER.defensives[5] = { 1277462, 13908, 586, 2651 }
    FOREVER.defensives[7] = { 8177, 5730 } -- Grounding and Stoneclaw Totems
    FOREVER.defensives[9] = { 6229, 7812, 6789 }
    FOREVER.offensive[4][#FOREVER.offensive[4] + 1] = 14278 -- Ghostly Strike
else
    -- Alternate talents and utility missing from some viewer catalogs.
    -- The learned spell or its native record owns the slot, never both.
    utility = {
        [64] = { 235219, 31687 },      -- Cold Snap, Summon Water Elemental
        [65] = { 440013, 391054 },     -- Cleanse Toxins, Intercession
        -- Heroic Throw and one timer for the shared stance cooldown.
        [71] = { 57755, 386208 },
        [72] = { 57755, 386208 },
        [73] = { 57755, 386208 },
        -- Include the learned Bear Form attacks when the viewer omits them.
        [102] = { 48438, 22570, 33917, 77758 },
        [103] = { 48438, 197626, 33917, 77758 },
        [104] = { 48438, 197626 },
        [105] = { 440015, 33917, 77758 },
        [251] = { 444347 },            -- Death Charge
        [252] = { 444347, 210128 },    -- Death Charge, Zombify
        [253] = { 1543 },              -- Flare
        [254] = { 1543 },
        [255] = { 1543 },
        [256] = { 440006 },            -- Purify Disease
        [257] = { 440006, 32379 },     -- Purify Disease, Shadow Word: Death
        [263] = { 79206, 378081 },     -- Spiritwalker's Grace, Nature's Swiftness
        [264] = { 440012 },            -- Cleanse Spirit
        [265] = { 108503, 48018 },     -- Grimoire of Sacrifice, Demonic Circle
        [266] = { 48018 },
        [267] = { 108503, 48018 },
        [268] = { 115315 },            -- Summon Black Ox Statue
        [270] = { 115313 },            -- Summon Jade Serpent Statue
        [577] = { 185245 },            -- Torment
        [581] = { 204157 },            -- Throw Glaive
        [1468] = { 390386, 365585, 378441, 364342 }, -- Fury of the Aspects, Expunge, Time Stop, Bronze
        [1473] = { 390386, 364342 },
        [1480] = { 185245 },
    }
end
Presets.RAID_ESSENTIALS = RAID_ESSENTIALS
Presets.UTILITY = utility

function Presets.RaidEssentials(specID, build)
    local rows = builds[specID]
    return rows and rows[build] or RAID_ESSENTIALS[specID]
end

-- Older Modern Raid UI exports track these DoTs by aura spellID. Reserve
-- their native twins only after explicit lists have chosen their own homes.
local targetDots = {
    [103] = { d155722 = "b91905", d1079 = "b91924" },
    [258] = { d589 = "b108367", d34914 = "b108366" },
    [259] = { d703 = "b91850", d1943 = "b105314" },
    [262] = { d188389 = "b142075" },
    [263] = { d188389 = "b113506" },
    [265] = { d980 = "b125986" },
}
function Presets.ClaimTargetDots(spec, claims, editor)
    local dots = targetDots[spec]
    if not dots or not next(claims) then return end
    for key, native in pairs(dots) do
        local slot = claims[key]
        if slot and not claims[native] then
            local enabled
            if editor then
                enabled = editor.config[P.NS.CDM.KEYS[slot].on]
            else
                local view = C.views[slot]
                enabled = view and view.on and (C.state.preview or C.Resolve.ConditionsAllow(C.Choices()[key]))
            end
            if enabled then claims[native] = true end
        end
    end
end

-- Preserve the pool key (2459) and one shared cooldown. The familiar
-- item changes with the role only while the MSUF defaults are selected.
local preferences = {}
if FOREVER then
    local strength = { 13442, 250943, 5633, 250942, 250941, 250940, 250939, 250938 }
    local tank = { 13455, 4623, 250943, 250942, 250941, 250940, 250939, 250938 }
    local melee = { 250943, 250942, 250941, 250940, 250939, 250938 }
    local healing = { 250949, 250948, 250947, 250946, 250945, 250944 }
    local spell = { 250937, 250936, 250935, 250934, 250933, 250932 }
    preferences = {
        arms = strength, fury = strength, feral = strength,
        guardian = tank, protWarrior = tank, protPaladin = tank,
        assassination = melee, combat = melee, subtlety = melee, beasts = melee, survival = melee, marks = melee,
        enhancement = melee, ret = melee, restoShaman = healing, holyPriest = healing, discipline = healing,
        restoDruid = healing, holyPaladin = healing, shadow = spell, elemental = spell, balance = spell,
        arcane = spell, fire = spell, frost = spell, affliction = spell, demonology = spell, destruction = spell,
    }
    local items = FOREVER.combatPotions
    for _, id in ipairs({ 250950, 250951, 250953, 250954, 250955 }) do items[#items + 1] = id end
    -- When no role potion is available, prefer utility and protection over
    -- an unrelated stat potion. Explicit item keys still work for every item.
    for _, list in ipairs({ strength, tank, melee, healing, spell }) do
        for i = #items, 1, -1 do
            local item = items[i]
            if item ~= 13442 and item ~= 5633 then list[#list + 1] = item end
        end
    end
    for id = 250932, 250949 do items[#items + 1] = id end -- Spellblasting, Frenzy and Mender's
end

function Presets.IncludeConsumable(category, specID, raid)
    return category ~= SPELL_CATEGORY.MANA_POTION or not raid or (specID ~= 1488 and specID ~= 1491)
end

function Presets.StockedPotion(preferred, count)
    for _, item in ipairs(preferred) do
        if (count(item) or 0) > 0 then return item end
    end
end

-- buildHeld: a fight held the talent read back; its end reads (BuildMoved).
function Presets.SelectBuild(enabled)
    local state = C.state
    Presets.buildHeld = P.NS.InCombat()
    if not Presets.buildHeld then state.foreverBuild = P.NS.Client.ForeverBuild() end
    Presets.preferredPotions = enabled and preferences[state.foreverBuild] or nil
end
-- For PLAYER_REGEN_ENABLED only. Whether the held read found another build.
function Presets.BuildMoved()
    if not Presets.buildHeld then return false end
    local state, before = C.state, C.state.foreverBuild
    Presets.buildHeld, state.foreverBuild = false, P.NS.Client.ForeverBuild("PLAYER_REGEN_ENABLED")
    return state.foreverBuild ~= before
end

-- Active racial abilities, appended to the Potions and racials bar. Retail's
-- Blizzard catalog does not list them; only the character's own racial is
-- known. WoW Forever has its own list (Enhance QoL's, ForeverPresets.lua,
-- below); its catalog lists the racial as a Utility record hidden by default
-- (Perception 20600, in game): the preset claims that record for this bar.
local RETAIL_RACIALS = {
    7744,    -- Will of the Forsaken
    20549,   -- War Stomp
    20572, 33697, 33702, -- Blood Fury
    28730, 25046, 50613, 69179, 80483, 129597, 155145, 202719, 232633, -- Arcane Torrent
    20594,   -- Stoneform
    26297,   -- Berserking
    28880, 59542, 59543, 59544, 59545, 59547, 59548, 121093, 370626, 416250, -- Gift of the Naaru
    58984,   -- Shadowmeld
    59752,   -- Will to Survive
    265221,  -- Fireblood
    20589,   -- Escape Artist
    255654,  -- Bull Rush
    68992,   -- Darkflight
    69070,   -- Rocket Jump
    107079,  -- Quaking Palm
    274738,  -- Ancestral Call
    255647,  -- Light's Judgment
    256948,  -- Spatial Rift
    260364,  -- Arcane Pulse
    287712,  -- Haymaker
    291944,  -- Regeneratin'
    312411,  -- Bag of Tricks
    312924,  -- Hyper Organic Light Originator
    357214,  -- Wing Buffet
    368970,  -- Tail Swipe
    436344,  -- Azerite Surge
    1237885, 1287685, -- Haranir racial
    -- WoW Forever (Vanilla IDs)
    20600,   -- Perception
    20580,   -- Shadowmeld
    20577,   -- Cannibalize
    20554, 26296, -- Berserking
}
Presets.RACIALS = FOREVER and FOREVER.racials or RETAIL_RACIALS

-- Bag consumables on the Potions and racials bar, in this order after
-- Blizzard's entries and before the racial. Warlocks with Pact of Gluttony
-- create the Demonic Healthstone. Each one stands in for Blizzard's record
-- of its spellCategory while the catalog has no learned record, and shows
-- only while the bags hold it (hideEmpty).
local CONSUMABLES = {
    { item = 5512, category = SPELL_CATEGORY.HEALTHSTONE },
    { item = 224464, category = SPELL_CATEGORY.DEMONIC_HEALTHSTONE },
}

-- Bag items behind Blizzard's potion and healthstone entries (spellCategory).
-- The generic icon shows a category total; a stocked potion shows its own count.
-- Prefer current-season potions and the higher quality when first picking one.
-- PAIRS: Retail crafts a potion in two ranks, listed side by side, the higher
-- one first; a potion without ranks comes last. The higher rank's ID is not
-- always the higher number (CraftingDataItemQuality.db2, item levels).
local PAIRS = { [SPELL_CATEGORY.COMBAT_POTION] = true, [SPELL_CATEGORY.HEALTH_POTION] = true }
local CATEGORY_ITEMS = {
    [SPELL_CATEGORY.COMBAT_POTION] = { 271887, 271886, 274764, 274763, 271890, 271889,
        241308, 241309, 245898, 245897, 241288, 241289, 245902, 245903, 241296, 241297, 241292, 241293 },
    [SPELL_CATEGORY.HEALTH_POTION] = { 288946, 288945, 271884, 271883, 241304, 241305, 241306, 241307, 241298, 241299, 258138 },
    [SPELL_CATEGORY.HEALTHSTONE] = { 5512 },
    [SPELL_CATEGORY.DEMONIC_HEALTHSTONE] = { 224464 },
}
local foreverHealing = { 118, 282011, 268881, 2456, 858, 268882, 929, 268883, 1710, 9144,
    3928, 18839, 274935, 13446, 23579, 18253 }
local picker = C.FOREVER_PICKER or C.EMPTY
Presets.PICKER_POTIONS = { CATEGORY_ITEMS[SPELL_CATEGORY.COMBAT_POTION], CATEGORY_ITEMS[SPELL_CATEGORY.HEALTH_POTION],
    { 241286, 241287, 241294, 241295, 241300, 241301, 241302, 241303, 241338, 245916, 245917,
        191378, 191379, 191380, 211878, 211879, 211880,
        212239, 212240, 212241, 212242, 212243, 212244, 212245, 212246, 212247 },
    foreverHealing, picker.manaPotions, picker.combatPotions }
Presets.PICKER_RACIALS = { RETAIL_RACIALS, picker.racials or C.EMPTY, { 69041 } } -- Rocket Barrage shares Rocket Jump's cooldown.

-- WoW Forever has no single Healthstone or health potion item: every rank
-- is an item of its own (Improved Healthstone adds two per rank), all on
-- one shared cooldown. The item identities are the ones reviewed for the
-- consumable macros (MacroConsumableData.lua, 2026-10-31), weakest first.
-- The first item names the family (its entry key, shared with Retail for
-- the Healthstone); the icon follows the strongest rank the bags hold and
-- counts every rank (Time.lua). Rejuvenation potions heal as well and share
-- the potion cooldown. There is no Demonic Healthstone. The potion list may
-- miss a potion, so Blizzard's own record stays visible by default
-- (potion: EntryFill.lua); the item entry needs a listed potion in the bags.
-- Mana potions, the other potions (Free Action, Mighty Rage, protection
-- potions, ...) and bandages follow as families of their own: Enhance QoL's
-- Forever lists (ForeverPresets.lua). Their categories are the Suite's own
-- (Const.SPELL_CATEGORY, negative), so no Blizzard record stands in for them.
-- RANKED: families that are one thing in many ranks, unlike the combat
-- potions. Retail's combat potions do not exist there.
local RANKED = {}
if P.NS.Client.isForever then
    PAIRS, CATEGORY_ITEMS[SPELL_CATEGORY.COMBAT_POTION] = {}, nil
    RANKED = { [SPELL_CATEGORY.HEALTHSTONE] = true, [SPELL_CATEGORY.HEALTH_POTION] = true,
        [SPELL_CATEGORY.MANA_POTION] = true, [SPELL_CATEGORY.BANDAGE] = true }
    CONSUMABLES = {
        { item = 5512, category = SPELL_CATEGORY.HEALTHSTONE },
        { item = 118, category = SPELL_CATEGORY.HEALTH_POTION, potion = true },
    }
    local own = {
        { FOREVER and FOREVER.manaPotions, SPELL_CATEGORY.MANA_POTION, true },
        { FOREVER and FOREVER.combatPotions, SPELL_CATEGORY.FOREVER_COMBAT_POTION, true },
        { FOREVER and FOREVER.bandages, SPELL_CATEGORY.BANDAGE, false },
    }
    for i = 1, #own do
        local items, category, potion = own[i][1], own[i][2], own[i][3]
        if items and items[1] then
            CONSUMABLES[#CONSUMABLES + 1] = { item = items[1], category = category, potion = potion }
            CATEGORY_ITEMS[category] = items
        end
    end
    CATEGORY_ITEMS[SPELL_CATEGORY.HEALTHSTONE] = { 5512, 19004, 19005, 19006, 5511, 19007, 19008, 5509, 19009,
        19010, 5510, 19011, 19012, 9421, 19013 }
    CATEGORY_ITEMS[SPELL_CATEGORY.HEALTH_POTION] = foreverHealing
end
Presets.CONSUMABLES, Presets.CATEGORY_ITEMS, Presets.PAIRS, Presets.RANKED = CONSUMABLES, CATEGORY_ITEMS, PAIRS, RANKED

-- The strongest item of a category in the bags, or the first of the build's
-- preferred ones (count: Time's cached count).
function Presets.Best(category, count, preferred)
    if preferred then return Presets.StockedPotion(preferred, count) end
    local items = CATEGORY_ITEMS[category]
    for i = 1, #items do
        local item = items[PAIRS[category] and i or #items + 1 - i]
        if (count(item) or 0) > 0 then return item end
    end
end
-- A choice per icon (ov.potionItem) names an item of the icon's own category;
-- OTHER_RANK steps in while a Retail potion is used up.
local LISTED, OTHER_RANK = {}, {}
for category, items in pairs(CATEGORY_ITEMS) do
    for i = 1, #items do
        LISTED[items[i]] = category
        if PAIRS[category] then OTHER_RANK[items[i]] = items[i % 2 == 1 and i + 1 or i - 1] end
    end
end
Presets.LISTED, Presets.OTHER_RANK = LISTED, OTHER_RANK

-- Families of more than one item (WoW Forever): the family's first item ->
-- its category. Empty on Retail, where one item is one consumable.
Presets.STOCK = {}
for i = 1, #CONSUMABLES do
    local consumable = CONSUMABLES[i]
    if #CATEGORY_ITEMS[consumable.category] > 1 then Presets.STOCK[consumable.item] = consumable.category end
end

-- Spell IDs of the player's class, strongest first; C.EMPTY when unknown.
function Presets.Defensives(classID)
    classID = classID or select(3, UnitClass("player"))
    return classID and DEFENSIVES[classID] or C.EMPTY
end

-- Spell groups the picker adds to a bar in one step (Page.AddGroup): the
-- character's known spells of one kind. Class lists (classID) hold every
-- spell of the kind a class can know, talent and specialization choices side
-- by side: only known spells are added, so an entry for another build costs
-- nothing. Major offensive cooldowns are per specialization (specID), taken
-- from RAID_ESSENTIALS above and from the cooldown type table of LibOpenRaid
-- (LGPL; spell IDs only). Interrupts follow MSUF's interrupt table.
-- Retail 12.1 IDs; WoW Forever has its own lists (below).
local CATEGORY_CLASS = {
    interrupts = {
        [1] = { 6552, 386071 },            -- Pummel, Disrupting Shout
        [2] = { 96231, 31935 },            -- Rebuke, Avenger's Shield
        [3] = { 147362, 187707 },          -- Counter Shot, Muzzle
        [4] = { 1766 },                    -- Kick
        [5] = { 15487 },                   -- Silence
        [6] = { 47528 },                   -- Mind Freeze
        [7] = { 57994 },                   -- Wind Shear
        [8] = { 2139 },                    -- Counterspell
        [9] = { 19647, 132409, 119914, 89766 }, -- Spell Lock (pet, sacrifice), Axe Toss (command, pet)
        [10] = { 116705 },                 -- Spear Hand Strike
        [11] = { 106839, 78675 },          -- Skull Bash, Solar Beam
        [12] = { 183752, 202137 },         -- Disrupt, Sigil of Silence
        [13] = { 351338 },                 -- Quell
    },
    crowdcontrol = {
        [1] = { 5246, 46968, 107570 },     -- Intimidating Shout, Shockwave, Storm Bolt
        [2] = { 853, 115750, 20066, 10326 }, -- Hammer of Justice, Blinding Light, Repentance, Turn Evil
        -- Freezing Trap, Binding Shot, Intimidation (also Marksmanship's), Scatter Shot, Bursting Shot, Implosive Trap, Tar Trap
        [3] = { 187650, 109248, 19577, 474421, 213691, 186387, 462031, 187698 },
        [4] = { 408, 1833, 1776, 2094, 6770 }, -- Kidney Shot, Cheap Shot, Gouge, Blind, Sap
        [5] = { 8122, 64044, 88625, 9484, 108920, 205364 }, -- Psychic Scream, Psychic Horror, Holy Word: Chastise, Shackle Undead, Void Tendrils, Dominate Mind
        [6] = { 108194, 221562, 207167, 49576 }, -- Asphyxiate (two), Blinding Sleet, Death Grip
        [7] = { 51514, 192058, 51490, 51485, 305483, 197214 }, -- Hex, Capacitor Totem, Thunderstorm, Earthgrab Totem, Lightning Lasso, Sundering
        -- Polymorph, Frost Nova, Ring of Frost, Dragon's Breath, Supernova, Blast Wave, Mass Polymorph, Snowdrift
        [8] = { 118, 122, 113724, 31661, 157980, 157981, 383121, 389794 },
        [9] = { 5782, 30283, 5484, 6789, 710, 6358 }, -- Fear, Shadowfury, Howl of Terror, Mortal Coil, Banish, Seduction
        [10] = { 115078, 116844, 119381, 198898 }, -- Paralysis, Ring of Peace, Leg Sweep, Song of Chi-Ji
        -- Mighty Bash, Incapacitating Roar, Mass Entanglement, Typhoon, Cyclone, Entangling Roots, Hibernate, Ursol's Vortex, Maim
        [11] = { 5211, 99, 102359, 132469, 33786, 339, 2637, 102793, 22570 },
        [12] = { 179057, 1234195, 217832, 211881, 202138, 207684 }, -- Chaos Nova, Void Nova, Imprison, Fel Eruption, Sigil of Chains, Sigil of Misery
        [13] = { 360806, 358385, 372048 }, -- Sleep Walk, Landslide, Oppressing Roar
    },
    movement = P.NS.CDM.MovementSpells, -- core Catalog/CooldownManagerData.lua
    battlerez = {
        [2] = { 391054 },                  -- Intercession
        [6] = { 61999 },                   -- Raise Ally
        [9] = { 20707 },                   -- Soulstone
        [11] = { 20484 },                  -- Rebirth
    },
    dispels = {
        [2] = { 4987, 213644 },            -- Cleanse, Cleanse Toxins
        [3] = { 19801 },                   -- Tranquilizing Shot
        [5] = { 527, 528, 213634, 32375 }, -- Purify, Dispel Magic, Purify Disease, Mass Dispel
        [7] = { 77130, 51886, 370, 378773, 383013 }, -- Purify Spirit, Cleanse Spirit, Purge, Greater Purge, Poison Cleansing Totem
        [8] = { 475, 30449 },              -- Remove Curse, Spellsteal
        [9] = { 89808, 132411, 19505 },    -- Singe Magic (two), Devour Magic
        [10] = { 115450, 218164 },         -- Detox (healer, other)
        [11] = { 2782, 88423, 2908 },      -- Remove Corruption, Nature's Cure, Soothe
        [12] = { 278326 },                 -- Consume Magic
        [13] = { 360823, 365585, 374251 }, -- Naturalize, Expunge, Cauterizing Flame
    },
}
local CATEGORY_SPEC = {
    offensive = {
        [62] = { 365350, 321507 },                     -- Arcane Surge, Touch of the Magi
        [63] = { 190319, 153561 },                     -- Combustion, Meteor
        [64] = { 12472, 205021, 153595, 84714 },       -- Icy Veins, Ray of Frost, Comet Storm, Frozen Orb
        [65] = { 31884, 375576, 216331 },              -- Avenging Wrath, Divine Toll, Avenging Crusader
        [66] = { 31884, 389539, 375576, 327193 },      -- Avenging Wrath, Sentinel, Divine Toll, Moment of Glory
        -- Wrath, Toll, Execution Sentence, Wake of Ashes, Hammer of Light, Crusade, Final Reckoning
        [70] = { 31884, 375576, 343527, 255937, 427453, 231895, 343721 },
        [71] = { 107574, 167105, 227847, 1269383, 152277 }, -- Avatar, Colossus Smash, Bladestorm, Ravager
        [72] = { 1719, 107574, 227847, 385059, 46924 }, -- Recklessness, Avatar, Bladestorm, Odyn's Fury
        [73] = { 107574, 228920 },                     -- Avatar, Ravager
        [102] = { 194223, 102560, 202770, 205636, 391528 }, -- Celestial Alignment, Incarnation, Fury of Elune, Force of Nature, Convoke
        [103] = { 106951, 102543, 274837, 5217, 391528 }, -- Berserk, Incarnation, Feral Frenzy, Tiger's Fury, Convoke
        [104] = { 50334, 204066, 391528 },             -- Berserk, Lunar Beam, Convoke
        [105] = { 33891, 391528 },                     -- Incarnation: Tree of Life, Convoke
        [250] = { 49028, 439843 },                     -- Dancing Rune Weapon, Reaper's Mark
        -- Pillar of Frost, Reaper's Mark, Empower Rune Weapon, Frostwyrm's Fury, Breath of Sindragosa, Remorseless Winter
        [251] = { 51271, 439843, 47568, 279302, 1249658, 196770 },
        [252] = { 42650, 1233448, 1247378, 275699, 207289 }, -- Army of the Dead, Apocalypse, Unholy Assault
        [253] = { 19574, 34026, 466930, 359844, 193530, 201430 }, -- Bestial Wrath, Kill Command, Call of the Wild, Aspect of the Wild, Stampede
        [254] = { 288613, 19434, 257044, 212431, 260243, 466930 }, -- Trueshot, Aimed Shot, Rapid Fire, Explosive Shot, Volley
        [255] = { 1250646, 259495, 1261193, 266779, 186289 }, -- Wildfire Bomb, Coordinated Assault, Aspect of the Eagle
        [256] = { 472433, 421453, 194509, 10060, 123040, 34433 }, -- Evangelism, Ultimate Penitence, Radiance, Power Infusion, Mindbender, Shadowfiend
        [257] = { 200183, 10060 },                     -- Apotheosis, Power Infusion
        -- Power Infusion, Void Eruption, Void Torrent, Halo, Mindbender, Shadowfiend, Dark Ascension, Voidwraith
        [258] = { 10060, 228260, 263165, 120644, 200174, 34433, 391109, 451235 },
        [259] = { 360194, 385627, 79140 },             -- Deathmark, Kingsbane, Vendetta
        [260] = { 13750, 1214909, 315508, 1277933, 51690, 13877, 381989 }, -- Adrenaline Rush, Roll the Bones, Killing Spree, Blade Flurry, Keep It Rolling
        [261] = { 185313, 121471, 280719, 426591, 384631 }, -- Shadow Dance, Shadow Blades, Secret Technique, Flagellation
        [262] = { 191634, 114050, 198067, 443454, 192249 }, -- Stormkeeper, Ascendance, Fire Elemental, Storm Elemental
        [263] = { 384352, 114051, 197214, 444995, 51533 }, -- Doom Winds, Ascendance, Sundering, Feral Spirit
        [264] = { 114052 },                            -- Ascendance
        [265] = { 1257052, 442726, 205180, 386997 },   -- Malevolence, Summon Darkglare, Soul Rot
        [266] = { 265187, 104316, 1276452, 1276467, 1276672, 267217, 111898 }, -- Demonic Tyrant, Call Dreadstalkers, Nether Portal, Grimoire: Felguard
        [267] = { 1122, 80240, 152108, 442726, 113858 }, -- Summon Infernal, Havoc, Cataclysm, Malevolence, Dark Soul: Instability
        [268] = { 132578, 325153, 1241059 },           -- Invoke Niuzao, Exploding Keg
        [269] = { 1249625, 123904, 1251001, 322109, 443028, 137639, 152173 }, -- Zenith, Xuen, Touch of Death, Celestial Conduit, Storm Earth and Fire, Serenity
        [270] = { 322118, 325197, 443028 },            -- Invoke Yu'lon, Invoke Chi-Ji, Celestial Conduit
        [577] = { 191427, 198013, 258860, 370965 },    -- Metamorphosis, Eye Beam, Essence Break, The Hunt
        [581] = { 212084, 207407, 390163 },            -- Fel Devastation, Soul Carver, Elysian Decree
        [1467] = { 375087, 357210, 433874, 357208, 359073, 370553 }, -- Dragonrage, Deep Breath (two), Fire Breath, Eternity Surge, Tip the Scales
        [1468] = { 357208, 359073, 370553 },           -- Fire Breath, Eternity Surge, Tip the Scales
        [1473] = { 395152, 403631, 409311, 404977, 370553, 442204 }, -- Ebon Might, Breath of Eons, Prescience, Time Skip, Tip the Scales
        [1480] = { 1217605, 473728, 1221150, 1246167 }, -- Devourer: the casts, not the 1217607 aura
    },
}
Presets.CATEGORY_ORDER = { "interrupts", "crowdcontrol", "movement", "battlerez", "dispels", "offensive" }

-- WoW Forever lacks most Retail IDs above: Enhance QoL's reviewed Forever
-- groups (ForeverPresets.lua) take their place. They fill the Defensives
-- bar's default and the picker groups by class (Forever lists no group per
-- specialization); its racials and consumables are set above.
-- Credits: R41z0r (Enhance QoL) for these Forever groups.
if FOREVER then
    DEFENSIVES = FOREVER.defensives
    for _, name in ipairs(Presets.CATEGORY_ORDER) do CATEGORY_CLASS[name] = FOREVER[name] or C.EMPTY end
    CATEGORY_SPEC = {}
end
Presets.DEFENSIVES = DEFENSIVES
Presets.CATEGORY_CLASS, Presets.CATEGORY_SPEC = CATEGORY_CLASS, CATEGORY_SPEC

-- The spell IDs of one group for a class and specialization: the class's
-- list, then the specialization's; C.EMPTY for a kind the class lacks.
function Presets.Category(name, classID, specID)
    local byClass, bySpec = CATEGORY_CLASS[name], CATEGORY_SPEC[name]
    return byClass and byClass[classID] or C.EMPTY, bySpec and bySpec[specID] or C.EMPTY
end
