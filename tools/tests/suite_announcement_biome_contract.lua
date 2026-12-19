-- WoW Forever's biome line under the zone banner: the settings (MSUF_Suite/Core/Catalog/HUD.lua), the places
-- (MSUF_Suite_HUD/AnnouncementBiomes.lua) and the painter both the banner and the menu sample use
-- (MSUF_Suite/Core/AnnouncementArt.lua). The runtime's zone banner is checked in suite_hud_contract.lua.
-- usage: lua suite_announcement_biome_contract.lua <suite root> [Mainline|Forever]
local root, flavor = assert(arg[1], "repository root required"), arg[2] or "Mainline"
local forever = flavor == "Forever"
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local SECRET = setmetatable({}, { __tostring = function() return "secret" end })
issecretvalue = function(value) return value == SECRET end
MSUF_NS = forever and { Client = { Family = "Mainline", Flavor = "Mainline", IsRetail = true, IsForever = true,
    SupportsEvent = function() return true end } } or {}
MSUF_PixelLayoutRegion = forever and function(frame) return frame end or nil
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
SlashCmdList = {}
InCombatLockdown = function() return false end
local Suite = Support.Load(root, "MSUF_Suite", {}, "Core/Suite.lua")
assert((Suite.Client.isForever == true) == forever, "the core did not boot as " .. flavor)
local Art = assert(Suite.AnnouncementArt, "AnnouncementArt did not load")
local spec = Suite.SuiteCatalog.announcements
local rules = spec.rules
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

-- The places file as the HUD's TOC loads it; it reads the client's place APIs only when asked.
local instance, map, mapReads = { "World", "none", 0, "", 5, 0, false, 0 }, 1422, 0
GetInstanceInfo = function() return unpack(instance, 1, 8) end
C_Map = { GetBestMapForUnit = function(unit)
    assert(unit == "player", "the biome lookup asked for another unit")
    mapReads = mapReads + 1
    return map
end }
local P = { NS = Suite, Suite = Suite }
assert(loadfile(root .. "/MSUF_Suite_HUD/AnnouncementBiomes.lua"))("MSUF_Suite_HUD", P)
local Biomes = P.AnnouncementBiomes

-- Fonts and font strings record what they draw.
Suite.Suite.SetStyledFont = function(text, _, size) text.size = size end
local function Region()
    local region = { shown = true, points = {} }
    function region:SetPoint(point, x, y) self.points[point] = { x, y } end
    function region:ClearAllPoints() self.points = {} end
    function region:SetText(value) self.text = value end
    function region:SetTextColor(r, g, b) self.color = { r, g, b } end
    function region:Show() self.shown = true end
    function region:Hide() self.shown = false end
    function region:SetShown(value) self.shown = value and true or false end
    for _, name in ipairs({ "SetJustifyH", "SetWordWrap", "SetSize", "SetColorTexture", "SetAtlas", "SetTexture",
        "SetTexCoord", "SetVertexColor", "SetBlendMode", "SetAlpha" }) do region[name] = function() end end
    return region
end
C_Texture = { GetAtlasInfo = function() return {} end }
local art = Art.Create({}, Region, Region)

if not forever then
    ------------------------------------------------------------------ other clients
    -- Retail: no setting, no place table, no line, even when a caller passes biome keys.
    Check(not rules.showBiome and not rules.biomeForestColor and not Suite.AnnouncementBiomes,
        "Retail has biome settings")
    Check(Biomes == nil and mapReads == 0, "the places file defined its lookup off WoW Forever")
    Check(art.biome == nil and Art.OFFSET_KEYS.biome, "Retail's banner made a biome line")
    Art.Theme(art, {}, nil)
    Art.Show(art, { showBiome = true }, "zone", "Dornogal", "Isle of Dorn", Art.SAMPLE_BIOMES)
    Art.Clear(art)
    Check(art.title.text == "Dornogal", "a zone banner with biome keys failed on Retail")
    print(("suite announcement biome contract [%s]: %d checks passed"):format(flavor, checks))
    return
end

------------------------------------------------------------------ settings
Check(rules.showBiome.default == true and rules.showBiome.section == "biome" and rules.showBiome.enableKey == "zone",
    "the biome switch is not on by default under the zone banners")
for key, range in pairs({ biomeSize = { 12, 8, 20 }, biomeOffsetX = { 0, -250, 250 }, biomeOffsetY = { 0, -60, 60 } }) do
    local rule = rules[key]
    Check(rule.default == range[1] and rule.min == range[2] and rule.max == range[3] and rule.enableKey == "showBiome",
        key .. " has the wrong default, range or switch")
end
local DEFAULTS = { forest = "7dd35f", marsh = "4fb8a0", wasteland = "a39e93", desert = "e8c172", snowy = "c4e6f7",
    mountainous = "b48d65", haunted = "a57fe6", cavernous = "d9874a", city = "e07a6a" }
local NAMES, kinds = {}, 0
for _, kind in ipairs(Suite.AnnouncementBiomes) do
    local rule = rules[kind[2]]
    kinds = kinds + 1
    Check(rule and rule.color and rule.default == DEFAULTS[kind[1]] and rule.enableKey == "showBiome"
        and rule.section == "biome", kind[2] .. " is not the biome's own color")
    -- A biome color must not turn the banner's color source custom.
    Check(spec.look.visualKeys[kind[2]] == nil, kind[2] .. " switches the announcement color source")
    NAMES[kind[1]] = kind[3]
end
Check(kinds == 9, "the biome kinds changed")
-- Saved profiles and presets without the setting get the line (catalog defaults).
local config = {}
for key, rule in pairs(rules) do config[key] = rule.default end
Check(config.showBiome == true, "a profile without the biome setting does not show the line")

------------------------------------------------------------------ places
Check(Biomes() == "forest wasteland haunted" and mapReads == 1, "Western Plaguelands lost its biomes")
map = 999999
Check(Biomes() == nil, "an unknown zone got a biome line")
map = nil
Check(Biomes() == nil, "a missing map got a biome line")
map = SECRET
Check(Biomes() == nil, "a secret map was used as a key")
-- Inside an instance its ID decides; the map is not read.
instance[2], instance[8], map, mapReads = "party", 36, 1422, 0
Check(Biomes() == "cavernous city" and mapReads == 0, "The Deadmines lost its biomes or read the map")
instance[2], instance[8] = "raid", 469
Check(Biomes() == "cavernous city", "Blackwing Lair lost its biome line")
instance[2], instance[8] = "party", 230
Check(Biomes() == nil, "Blackrock Depths (the guides disagree) got a biome line")
instance[8] = SECRET
Check(Biomes() == nil, "a secret instance ID was used as a key")
instance[2] = SECRET
Check(Biomes() == nil, "a secret instance type was compared")
-- Every listed place names known biomes only, each once.
local places = 0
for _, kind in ipairs({ "none", "party" }) do
    instance[2] = kind
    for id = 1, 4000 do
        map, instance[8] = id, id
        local keys = Biomes()
        if keys then
            places = places + 1
            local seen = {}
            for key in keys:gmatch("%S+") do
                Check(NAMES[key] and not seen[key], ("place %d (%s) lists %s"):format(id, kind, key))
                seen[key] = true
            end
        end
    end
end
Check(places == 86, "the place list changed: " .. places .. " places")

------------------------------------------------------------------ line
local DOT = " \194\183 "
Check(Art.BiomeLine(config, "forest wasteland haunted")
    == "|cff7dd35fForest|r" .. DOT .. "|cffa39e93Wasteland|r" .. DOT .. "|cffa57fe6Haunted|r",
    "the biome line lost its names, colors or separators")
config.biomeCityColor = "00ff00"
Check(Art.BiomeLine(config, "cavernous city") == "|cffd9874aCavernous|r" .. DOT .. "|cff00ff00City|r",
    "a custom biome color was not used")
Check(Art.BiomeLine(config, "volcanic") == nil and Art.BiomeLine(config, "") == nil, "an unknown biome drew a line")

-- The banner: under a zone banner while the switch is on, never for other kinds.
Check(art.biome and Art.OFFSET_KEYS.biome[1] == "biomeOffsetX", "the banner has no biome line")
Art.Theme(art, config, nil)
Check(art.biome.size == 12 and art.biome.points.TOPLEFT[1] == 18 and art.biome.points.TOPLEFT[2] == -101,
    "the biome line is not under the second line")
Art.Show(art, config, "zone", "Chillwind Camp", "Western Plaguelands", "forest wasteland haunted")
Check(art.biome.shown and art.biome.text == Art.BiomeLine(config, "forest wasteland haunted"),
    "a zone banner hid its biome line")
Art.Show(art, config, "zone", "Somewhere", "Elsewhere", nil)
Check(not art.biome.shown and art.biome.text == "", "a place without biomes kept the last line")
Art.Show(art, config, "quest", "Example Quest", "QUEST COMPLETE", "forest")
Check(not art.biome.shown, "a quest banner showed a biome line")
config.showBiome = false
Art.Show(art, config, "zone", "Chillwind Camp", "Western Plaguelands", "forest")
Check(not art.biome.shown, "the switched-off biome line showed")
config.showBiome = true
-- It follows the second line (PreMidnight moves it up and makes it smaller) and its own offsets and size.
config.subtitleOffsetY, config.subtitleSize, config.biomeOffsetX, config.biomeOffsetY, config.biomeSize = 32, 14, 10, -4, 15
Art.Theme(art, config, nil)
Check(art.biome.size == 15 and art.biome.points.TOPLEFT[1] == 28 and art.biome.points.TOPLEFT[2] == -71,
    "the biome line did not follow the second line or its own offsets")
Art.Show(art, config, "zone", "Chillwind Camp", "Western Plaguelands", Art.SAMPLE_BIOMES)
Art.Clear(art)
Check(not art.biome.shown, "the biome line leaked into another preview")

print(("suite announcement biome contract [%s]: %d checks passed"):format(flavor, checks))
