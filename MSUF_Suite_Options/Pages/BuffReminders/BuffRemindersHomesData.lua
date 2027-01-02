local _, P = ...
-- The homes of the Buff Reminders page (format: Menu/EditorHomes.lua, HOMES-SEAM): the rows of the flat list on
-- the tabs "Icons and place" and "When shown", the sections each home's settings column shows, and the look tiles.
-- The tab "Reminders" is one picker home: every tile is a part, the picked tile's sections show under the tiles.
-- Data only, keyed on registry part and setting keys (BuffRemindersRegistryData.lua). Built on the first ask
-- (P.BuffRemindersHomes()), so the class look reads the class color of the logged-in character.
local TABS = { "reminders", "Reminders", "icons", "Icons and place", "shown", "When shown" }
-- The shared looks (Suite.SuiteLooks) as the module reads them: the border color, and whether it follows the class.
local LOOKS = { { "Midnight Blue", 1 }, { "Midnight Dark", 2 }, { "MSUF Forever", 3 }, { "Clean Modern", 5 },
    { "Class Style", 6 } }

local function Rgb(hex)
    local value = tonumber(hex, 16) or 0
    return { math.floor(value / 65536) / 255, math.floor(value / 256) % 256 / 255, value % 256 / 255 }
end

-- One tile per look: the border color it gives, the Class Style switch and the look itself (the keys
-- SuiteLooks.ApplyToConfig writes).
local function LookTiles()
    local tiles, looks = {}, P.Suite.DataTextLooks
    for _, look in ipairs(LOOKS) do
        local palette = looks[look[2]]
        if palette then
            tiles[#tiles + 1] = { label = look[1], colors = { Rgb(palette.border) },
                set = { borderColor = palette.border, classStyle = look[2] == 6, palette = look[2] } }
        end
    end
    return tiles
end

-- The kinds of reminder and their home: border effect, then where it shows (PvP has a section of its own).
local function KindHome(key, label, sub)
    return { key = key, label = label, sub = sub, tab = "shown", parts = { key },
        sections = { "+Border effect", "+Where to show", "+PvP" } }
end

local function FontKeys(prefix)
    local key = prefix .. "Font"
    return key .. " " .. key .. "Outline " .. key .. "Rendering " .. key .. "Shadow "
        .. key .. "ShadowOpacity " .. key .. "ShadowDistance " .. prefix .. "Color"
end

local function Data()
    local present, tiles = P.BuffRemindersPartKeys()
    local kinds = { kindClass = { "Class and group reminders", "Raid buffs, class buffs, allies" },
        kindPersonal = { "Personal spell reminders", "Your own spells, tracking" },
        kindConsumable = { "Consumable and weapon reminders", "Food, flasks, oils, potions" } }
    local homes = {
        { key = "reminders", label = "What should I remind you of?", tab = "reminders", picker = true,
            parts = tiles,
            sections = { "+Warning time", "+Click to cast", "+Extra buffs", "+Coverage", "+Item to use first",
                "+Weapon items", "+Health threshold", "+Demons to accept", "+Potion and maps", "+My spells and items", "+Mana note" } },
        { key = "module", label = "Buff Reminders", tab = "icons", parts = { "module" }, sections = {} },
        { key = "icons", label = "Icon look", sub = "Shape, size, border, skin", tab = "icons", parts = { "icons" },
            sections = { "+Shape and spacing", "+Border", "Icon skin", "Notice text" },
            styles = { ["Border"] = "tiles" } },
        { key = "count", label = "Item count", sub = "Font, size, place", tab = "icons", parts = { "count" },
            sections = { "+Count text", "Count place", "Coverage" } },
        { key = "alerts", label = "Glow and sound", sub = "Border effect, new reminder sound", tab = "icons",
            parts = { "alerts" }, sections = { "+Border effect", "+Sound" } },
        { key = "place", label = "Position", sub = "Anchor, beside the cursor", tab = "icons", parts = { "place" },
            sections = { "+Anchor", "Beside the cursor" } },
        { key = "hide", label = "Hide when", sub = "Dungeons only, mounted, resting", tab = "shown", parts = { "hide" },
            sections = { "+Hide the reminders", "Allies" } },
        { key = "areas", label = "Where they show", sub = "World, dungeons, raids, PvP", tab = "shown", parts = { "areas" },
            sections = { "+PvP", "+Areas" } },
        { key = "timing", label = "How early", sub = "Warning time, keystones", tab = "shown", parts = { "timing" },
            sections = { "+Warning time", "Before a keystone" } },
    }
    for _, key in ipairs({ "kindClass", "kindPersonal", "kindConsumable" }) do
        homes[#homes + 1] = KindHome(key, kinds[key][1], kinds[key][2])
    end
    local rules = {
        classBuff = { ["Warning time"] = "personalBuffWarningSeconds", ["Click to cast"] = "selfBuffKey",
            ["Extra buffs"] = "foreverShadowProtection" },
        groupBuff = { ["Click to cast"] = "castGroupBuffs" },
        otherClassBuffs = { ["Coverage"] = "raidBuffOverview" },
        autoFood = { ["Item to use first"] = "foodChoice" },
        autoFlask = { ["Item to use first"] = "flaskChoice" },
        autoRune = { ["Item to use first"] = "runeChoice" },
        autoWeapon = { ["Item to use first"] = "oilChoice", ["Weapon items"] = "mainHandItem offHandItem" },
        foreverWeaponItems = { ["Weapon items"] = "mainHandItem offHandItem" },
        recuperate = { ["Health threshold"] = "recuperatePercent" },
        demonChoiceWarning = { ["Demons to accept"] = "demonImp demonVoidwalker demonFelhunter demonSayaad demonFelguard" },
        mapPotion = { ["Potion and maps"] = "mapPotionItem mapPotionMaps" },
        ownReminders = { ["My spells and items"] = "spellIDs items" },
        readyCheckMana = { ["Mana note"] = "readyCheckManaPercent readyCheckDuration readyCheckSize "
            .. FontKeys("readyCheck") .. " readyCheckCriticalColor" },
        icons = { ["Shape and spacing"] = "uiShape iconShape spacing columns", ["Border"] = "borderColor",
            ["Icon skin"] = "iconSkin", ["Notice text"] = "noticeSize " .. FontKeys("notice") },
        count = { ["Count text"] = FontKeys("count"), ["Count place"] = "countPosition",
            ["Coverage"] = "raidCoveredColor raidMissingColor raidUnknownColor" },
        alerts = { ["Border effect"] = "reminderGlow reminderGlowColor", ["Sound"] = "reminderSound reminderSoundChannel" },
        place = { ["Anchor"] = "anchorTarget point relativePoint", ["Beside the cursor"] = "followCursor" },
        hide = { ["Hide the reminders"] = "instancesOnly hideMounted hideResting", ["Allies"] = "onlyInRange" },
        areas = { ["Areas"] = "showWorld showDungeonNormal showDungeonHeroic showDungeonMythic showMythicPlus"
            .. " showRaidNormal showRaidHeroic showRaidMythic showRaidFinder showTimewalking showScenarios",
            ["PvP"] = "showBattleground showArena" },
        timing = { ["Warning time"] = "remindBeforeMinutes", ["Before a keystone"] = "keystoneCover keystoneMinutes" },
    }
    -- The rules of a part this client lacks (a Retail tile on Forever and the other way round) stay out.
    for partKey in pairs(rules) do
        if not present[partKey] then rules[partKey] = nil end
    end
    for kind in pairs(kinds) do
        local prefix = kind:sub(5):lower() .. "_"
        local areas, pvp = {}, {}
        for _, area in ipairs(P.BuffRemindersRegistryData.AREAS) do areas[#areas + 1] = prefix .. area end
        for _, area in ipairs(P.BuffRemindersRegistryData.PVP_AREAS) do pvp[#pvp + 1] = prefix .. area end
        rules[kind] = { ["Border effect"] = prefix .. "glow " .. prefix .. "glowColor",
            ["Where to show"] = table.concat(areas, " "),
            ["PvP"] = table.concat(pvp, " ") }
    end
    return { tabs = TABS, homes = homes, rules = rules, tiles = { ["icons/Border"] = LookTiles() } }
end

local data
function P.BuffRemindersHomes()
    data = data or Data()
    return data
end
