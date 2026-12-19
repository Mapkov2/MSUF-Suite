local _, P = ...
if not P.NS.Client.isForever then return end
local S = P.Suite

-- WoW Forever's biomes per place, for the zone banner's biome line
-- (Announcements.lua). The game tells addons no biome, so these lists come
-- from the published WoW Forever guides and warcraft.wiki.gg's Template:Biome
-- (December 2026): only places where at least two of them give the same set. A place they
-- disagree on is left out and shows no line. Towns the guides list on their
-- own (Booty Bay, Gadgetzan, Everlook, Thalanaar) have no id of their own, so
-- they show their zone's line.
-- Outdoor zones by uiMapID, instances by instance ID: UiMap and Map of build
-- 1.60.1.71091 (wago.tools/db2), unchanged in 1.60.2.71347.
local ZONES = {
    [1411] = "wasteland desert", -- Durotar
    [1412] = "forest mountainous", -- Mulgore
    [1413] = "wasteland desert mountainous", -- The Barrens
    [1416] = "snowy mountainous", -- Alterac Mountains
    [1417] = "forest mountainous", -- Arathi Highlands
    [1418] = "wasteland desert mountainous", -- Badlands
    [1419] = "wasteland desert", -- Blasted Lands
    [1420] = "forest wasteland haunted", -- Tirisfal Glades
    [1421] = "forest wasteland haunted", -- Silverpine Forest
    [1422] = "forest wasteland haunted", -- Western Plaguelands
    [1423] = "forest wasteland haunted", -- Eastern Plaguelands
    [1424] = "forest mountainous", -- Hillsbrad Foothills
    [1425] = "forest mountainous", -- The Hinterlands
    [1426] = "forest snowy mountainous", -- Dun Morogh
    [1427] = "wasteland mountainous", -- Searing Gorge
    [1428] = "wasteland mountainous", -- Burning Steppes
    [1429] = "forest", -- Elwynn Forest
    [1430] = "wasteland mountainous haunted", -- Deadwind Pass
    [1431] = "forest haunted", -- Duskwood
    [1432] = "forest mountainous", -- Loch Modan
    [1433] = "forest mountainous", -- Redridge Mountains
    [1434] = "forest mountainous", -- Stranglethorn Vale
    [1435] = "forest marsh haunted", -- Swamp of Sorrows
    [1436] = "forest wasteland", -- Westfall
    [1437] = "forest marsh", -- Wetlands
    [1438] = "forest", -- Teldrassil
    [1439] = "forest marsh", -- Darkshore
    [1440] = "forest", -- Ashenvale
    [1441] = "desert mountainous", -- Thousand Needles
    [1442] = "forest mountainous", -- Stonetalon Mountains
    [1443] = "wasteland desert", -- Desolace
    [1444] = "forest marsh", -- Feralas
    [1445] = "forest marsh", -- Dustwallow Marsh
    [1446] = "wasteland desert", -- Tanaris
    [1447] = "forest mountainous", -- Azshara
    [1448] = "forest wasteland haunted", -- Felwood
    [1449] = "forest marsh", -- Un'Goro Crater
    [1450] = "forest", -- Moonglade
    [1451] = "wasteland desert", -- Silithus
    [1452] = "forest snowy mountainous", -- Winterspring
    [1453] = "forest city", -- Stormwind City
    [1454] = "wasteland desert city", -- Orgrimmar
    [1455] = "cavernous city", -- Ironforge
    [1456] = "mountainous city", -- Thunder Bluff
    [1457] = "forest city", -- Darnassus
    [1458] = "wasteland haunted cavernous city", -- Undercity
    [2482] = "forest mountainous", -- Mount Hyjal
    [2548] = "forest marsh", -- Riverglades
    [2652] = "forest wasteland haunted", -- Shen'dralas
}

local INSTANCES = {
    [30] = "forest snowy mountainous", -- Alterac Valley
    [33] = "forest haunted city", -- Shadowfang Keep
    [34] = "cavernous city", -- The Stockade
    [36] = "cavernous city", -- The Deadmines
    [43] = "marsh cavernous", -- Wailing Caverns
    [47] = "wasteland city", -- Razorfen Kraul
    [48] = "city", -- Blackfathom Deeps
    [70] = "desert cavernous city", -- Uldaman
    [90] = "cavernous city", -- Gnomeregan
    [109] = "marsh haunted city", -- The Temple of Atal'Hakkar
    [129] = "wasteland haunted city", -- Razorfen Downs
    [189] = "haunted city", -- Scarlet Monastery
    [209] = "wasteland desert haunted city", -- Zul'Farrak
    [249] = "cavernous", -- Onyxia's Lair
    [289] = "haunted city", -- Scholomance
    [309] = "forest haunted city", -- Zul'Gurub
    [329] = "wasteland haunted city", -- Stratholme
    [349] = "marsh haunted cavernous", -- Maraudon
    [389] = "cavernous", -- Ragefire Chasm
    [409] = "cavernous", -- Molten Core
    [429] = "forest haunted city", -- Dire Maul
    [469] = "cavernous city", -- Blackwing Lair
    [489] = "forest city", -- Warsong Gulch
    [509] = "desert city", -- Ruins of Ahn'Qiraj
    [529] = "forest mountainous", -- Arathi Basin
    [531] = "desert city", -- Temple of Ahn'Qiraj
    [533] = "haunted city", -- Naxxramas
    [2959] = "city", -- City of Dalaran
    [2970] = "marsh haunted city", -- The Drowned City
    [2974] = "forest mountainous cavernous city", -- Blackmaw Hold
    [2994] = "cavernous city", -- Alcaz Prison
    [2997] = "forest", -- Darkspear Islands
    [2998] = "forest marsh", -- Excavation Site: Wetlands
    [2999] = "wasteland haunted city", -- Ruins of Lordaeron
    [3001] = "forest marsh", -- The Shaper's Terrace
    [3039] = "forest mountainous city", -- Krol'dok Stronghold
    [3065] = "haunted cavernous city", -- The Hall of Thanes
}

-- The biome keys of the player's place, or nil. Inside an instance its ID
-- decides, outdoors the map; both are plain reads (InstanceDocumentation,
-- MapDocumentation), asked once per zone banner.
function P.AnnouncementBiomes()
    local _, kind, _, _, _, _, _, instance = GetInstanceInfo()
    if not S.Public(kind) then return nil end
    if kind ~= "none" then return S.Number(instance) and INSTANCES[instance] or nil end
    local map = C_Map.GetBestMapForUnit("player")
    return S.Number(map) and ZONES[map] or nil
end
