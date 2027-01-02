local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_HUD")

-- The two HUDs own their frames. The tracker hides Blizzard's, so another
-- addon that replaces it (Kaliel's Tracker, CurseForge folder !KalielsTracker)
-- keeps the field: the module then reports "Managed by" instead of running.
B.Module("objectives", {
    title = "Objective Tracker", page = "suite_hud", core = true,
    conflicts = { "!KalielsTracker", "GW2_UI" },
    description = "An MSUF-owned objective tracker with grouped, readable entries.",
    summary = "width height entrySize objectiveSize colorStyle backgroundOpacity",
})
local objectiveContent = {
    B.Bool("quickViews", "Quick quest filters", true),
    B.Bool("autoNextQuest", "Focus the nearest quest after turn-in", false),
    B.Bool("dungeonQuestsOnly", "Only dungeon quests and scenario in dungeons", false),
    B.Bool("collapseInCity", "Collapse tracker in major cities", false),
    B.Bool("hideInPvP", "Hide tracker in battlegrounds and arenas", false),
    B.Bool("questDetails", "Show rewards and party progress on hover", true),
    B.Bool("extendedTags", "Show quest type and group size", false),
    B.Bool("collapsedProgress", "Show progress on collapsed groups", true),
    B.Bool("questProviders", "Offer installed quest guides", true),
    B.Bool("smartQuestItem", "Prioritize pinned and local quest items", true),
    B.Bool("floatingQuestItem", "Separate quest item button", false),
    B.Number("questItemSize", "Button size", 40, 24, 80, 1),
    B.Number("questItemX", "Quest item horizontal position", 150, -4000, 4000),
    B.Number("questItemY", "Quest item vertical position", -120, -4000, 4000),
    B.Bool("pauseInRaidCombat", "Pause tracker during raid combat", false),
    B.Bool("hideInRaid", "Hide tracker throughout raid instances", false),
    B.Bool("hideDuringBoss", "Hide tracker during raid boss encounters", false),
    B.Bool("showHeader", "Show tracker heading", true),
    B.Bool("groupUnderlines", "Underline tracker group headings", false),
    B.Bool("illustratedGroupHeadings", "Icons and shading for group headings", false),
    B.Tooltip(B.Bool("focusedTitleColor", "Use focus color for the focused quest title", false),
        "Uses the existing Focused quest color for its title as well as its group heading."),
    B.Bool("animateQuestCollapse", "Animate quest expansion and collapse", true),
    B.Choice("questIconStyle", "Quest type symbols", 1, { "Off", "Suite symbols", "Blizzard symbols" }),
    B.Bool("showAchievements", "Tracked achievements", true),
    B.Bool("showCollectibles", "Tracked collectibles", true),
    B.Bool("showScenario", "Scenario and delve steps", true),
    B.Bool("showZoneEvents", "Zone event progress", true),
    B.Bool("showWorldQuests", "World quests", true),
    B.Bool("groupQuestsByZone", "Group watched quests by current zone", false),
    B.Bool("groupQuestsByHeader", "Group quests by zone and dungeon name", false),
    B.Tooltip(B.Choice("questZoneSort", "Quest group order", 1, { "Quest log order", "Alphabetically", "By quest level", "Custom order" }),
        "Drag a group name in the tracker to set the custom order."),
    B.Bool("questRecentFirst", "Recently updated quests first", false),
    B.Bool("questCurrentZoneFirst", "Show the current quest zone first"),
    B.String("questZoneOrder", "Custom quest group order", "", 3800),
    B.Tooltip(B.Choice("trackerGroupSort", "Tracker group order", 1, { "Default order", "Custom order" }),
        "Drag a group heading in the tracker, or right-click it, to set the custom order."),
    B.String("trackerGroupOrder", "Custom tracker group order", "", 400),
    B.Bool("hideTrackerInCombat", "Hide quests in combat (keep Mythic+ timer)", false),
    B.Bool("focusQuestInCombat", "Show only the focused quest in combat", false),
    B.Bool("groupReadyQuests", "Group quests ready to turn in separately", false),
    B.Bool("altClickQuestCollapse", "Alt-click to expand or collapse a quest", false),
    B.Bool("showQuestLevel", "Show quest levels", false),
    B.Bool("questDifficultyColor", "Color quest titles by difficulty", false),
    B.Bool("showDungeonBadge", "Show dungeon badges", false),
    B.Bool("showQuestLogCount", "Show quest log usage", false),
    B.Tooltip(B.Bool("hideCompletedObjectives", "Hide completed quest objectives", false),
        "Quest titles, timers, items and turn-in actions stay."),
    B.Bool("showBonus", "Nearby bonus objectives", true),
    B.Bool("showQuestItems", "Usable quest items", true),
    B.Bool("showTimers", "Objective countdowns", true),
}
local function IndexOf(rules, key)
    for i, rule in ipairs(rules) do
        if rule.key == key then return i end
    end
end
if not NS.Client.isForever then
    table.insert(objectiveContent, 1,
        B.Bool("showMythicPlus", "Mythic+ timer replaces objectives in a key", true))
    -- The Traveler's Log and Housing endeavors exist on Retail only: the
    -- Traveler's Log is a Mainline-only part of the Adventure Guide and the
    -- Housing addons do not load in Forever's Camelot client. Tracked recipes
    -- (professions) are Retail only as well.
    local after = IndexOf(objectiveContent, "showCollectibles")
    table.insert(objectiveContent, after + 1, B.Bool("showTravelersLog", "Traveler's Log activities", true))
    table.insert(objectiveContent, after + 2, B.Bool("showEndeavors", "Housing endeavors", true))
    table.insert(objectiveContent, after + 3, B.Bool("showRecipes", "Tracked recipes", true))
end
B.Section("objectives", "content", "What to track", objectiveContent)
-- Settings that change nothing in some states of another setting stay greyed
-- there (MSUF_Suite_Options/Menu/Bridge.lua, P.RuleEnabled). Hiding the tracker
-- throughout a raid makes the narrower raid rules moot.
local objectiveRules = NS.SuiteCatalog.objectives.rules
objectiveRules.focusQuestInCombat.disabledBy = "hideTrackerInCombat"
objectiveRules.hideDuringBoss.disabledBy = "hideInRaid"
objectiveRules.pauseInRaidCombat.disabledBy = "hideInRaid"
objectiveRules.questItemX.hidden, objectiveRules.questItemY.hidden = true, true
objectiveRules.questItemSize.enableKey = "floatingQuestItem"
objectiveRules.smartQuestItem.enableKey = "showQuestItems"
objectiveRules.floatingQuestItem.enableKey = "showQuestItems"
objectiveRules.questZoneOrder.hidden = true
objectiveRules.trackerGroupOrder.hidden = true
objectiveRules.questZoneSort.enableKey = "groupQuestsByHeader"
objectiveRules.questCurrentZoneFirst.enableKey = "groupQuestsByHeader"
if not NS.Client.isForever then
    -- One choice names both the reference (a boss's own best or the fastest
    -- whole run) and its scope (this keystone level or any level).
    B.Section("objectives", "mythic", "Mythic+ boss pace", {
        B.Choice("bossPace", "Boss pace reference", 1, { "Off", "Best time per boss, this key level",
            "Best time per boss, any key level", "Fastest run, this key level", "Fastest run, any key level" }),
        B.Bool("bossTargets", "Show the target time of bosses still alive", false),
    })
    B.Section("objectives", "mythicBars", "Mythic+ bars", {
        B.Number("timerBarHeight", "Timer bar height", 7, 3, 22, 1),
        B.Bool("timerBarText", "Show time inside the timer bar"),
        B.Bool("timerThresholds", "Show upgrade threshold markers"),
        B.Number("chestSpacing", "Upgrade row spacing", 22, 17, 25, 1),
        B.Bool("showForcesBar", "Show the enemy forces bar", true),
        B.Bool("showForcesText", "Show the enemy forces text", true),
        B.Bool("showObservedPull", "Show observed enemy forces projection"),
        B.Number("forcesBarHeight", "Enemy forces bar height", 5, 2, 16, 1),
        B.Number("forcesBarWidth", "Enemy forces bar width (%)", 100, 30, 100, 5),
        B.Number("forcesTextSize", "Enemy forces text size", 13, 9, 20, 1),
    })
    -- Target times need a pace reference; the forces size settings need the
    -- forces bar or text they size.
    objectiveRules.bossTargets.requiresChoice = { key = "bossPace", values = { [2] = true, [3] = true, [4] = true, [5] = true } }
    objectiveRules.forcesBarHeight.enableKey = "showForcesBar"
    objectiveRules.forcesBarWidth.enableKey = "showForcesBar"
    objectiveRules.forcesTextSize.enableKey = "showForcesText"
end
-- The encounter view needs ENCOUNTER_START and ENCOUNTER_END, the boss unit
-- tokens, UNIT_HEALTH, INSTANCE_ENCOUNTER_ENGAGE_UNIT, UnitHealthPercent with
-- CurveConstants.ScaleTo100 and C_InstanceEncounter. Retail and WoW Forever
-- both document all of them (Blizzard_APIDocumentationGenerated).
B.Section("objectives", "raid", "Raid encounters", {
    B.Bool("showRaid", "Show raid encounters in the objective tracker", false),
    B.Bool("nativeOutsideRaids", "Use the Blizzard tracker outside raids", false),
})
B.Section("objectives", "layout", "Size and position", {
    B.Bool("dockBelowMinimap", "Attach below the minimap", false),
    B.Number("minimapDockGap", "Gap below the minimap", 13, 0, 80),
    B.Number("width", "Tracker width", 310, 220, 520, 5),
    B.Number("height", "Maximum tracker height", 570, 220, 900, 10),
    B.Number("scale", "Scale (%)", 100, 60, 160, 5),
    B.Number("x", "Horizontal position", -35, -8000, 8000),
    B.Number("y", "Vertical position", -290, -3000, 3000),
})
B.Section("objectives", "type", "Tracker text", {
    B.Font("font", "Font"),
    B.Number("titleSize", "Tracker title size", 18, 11, 28),
    B.Number("sectionSize", "Group heading size", 14, 9, 20),
    B.Number("entrySize", "Quest title size", 15, 10, 24),
    B.Number("objectiveSize", "Objective text size", 13, 9, 20),
    B.Bool("compactQuestRows", "Compact quest rows", false),
    B.Bool("questProgressColumn", "Align quest progress on the right", false),
    B.Tooltip(B.Bool("showQuestObjectiveIcons", "Show objective type icons", false),
        "Shows each objective's type icon next to its quest progress."),
})
objectiveRules.showQuestObjectiveIcons.enableKey = "questProgressColumn"
B.TextStyle("objectives", "type", "Tracker text", 70)
B.Section("objectives", "colors", "Tracker colors", {
    B.Choice("colorStyle", "Color source", 1, { "Suite skin + default accents", "Custom colors" }),
    B.Number("backgroundOpacity", "Background opacity (%)", 0, 0, 100, 1),
    B.Texture("backgroundTexture", "Background texture"),
    B.Color("backgroundColor", "Background", "090a0c"),
    B.Color("titleColor", "Tracker title", "f5f7fa"),
    B.Color("textColor", "Quest titles", "f2f5fa"),
})
local detailColors = {
    B.Color("mutedColor", "Objective details", "c7cfd9"),
    B.Color("completeColor", "Completed objectives", "7dc088"),
    B.Color("dividerColor", "Header divider", "b0b8c7"),
}
-- The Mythic+ timer bar turns this color once the key is over time.
if not NS.Client.isForever then
    detailColors[#detailColors + 1] = B.Color("lateColor", "Mythic+ over time", "eb5c5c")
end
B.Section("objectives", "detailColors", "Objective text colors", detailColors)
B.Section("objectives", "questColors", "Quest group colors", {
    B.Color("focusedColor", "Focused quest", "fad66b"),
    B.Color("campaignColor", "Campaign", "fac252"),
    B.Color("importantColor", "Important quest", "f085c9"),
})
B.Section("objectives", "activityColors", "Activity group colors", {
    B.Color("scenarioColor", "Scenario and delve", "63a3e6"),
    B.Color("completeGroupColor", "Ready to turn in", "63db8a"),
    B.Color("questsColor", "Regular quests", "e8ebf2"),
})
local extraColors = {
    B.Color("worldColor", "World quests", "ba94f0"),
    B.Color("bonusColor", "Bonus objectives", "78d1cc"),
    B.Color("achievementsColor", "Achievements", "d49e61"),
}
-- Tracked recipes start in the regular quest color, as they always drew.
if not NS.Client.isForever then
    local recipes = B.Color("recipesColor", "Tracked recipes", "e8ebf2")
    recipes.enableKey = "showRecipes"
    extraColors[#extraColors + 1] = recipes
end
B.Section("objectives", "extraColors", "Extra group colors", extraColors)
-- A profile saved before recipes had their own color drew them in its quest
-- color; carry that color over once so the tracker looks the same.
if not NS.Client.isForever then
    NS.SuiteCatalog.objectives.prepareConfig = function(config)
        if config.recipesColor == nil and config.questsColor ~= nil then config.recipesColor = config.questsColor end
    end
end

B.Module("announcements", {
    title = "Announcements", page = "suite_hud", core = true,
    description = "Cinematic zone and event announcements in the Suite look.",
    summary = "duration anchor titleSize subtitleSize colorStyle backgroundOpacity artStyle",
})
B.Section("announcements", "content", "Announcements", {
    B.Bool("zone", "Zone and subzone", true),
    B.Tooltip(B.Bool("hideNewAreaSubtitle", "Hide 'New Area' subtitle", false),
        "Open world only; subzone names still show."),
    B.Bool("eventToasts", "Replace Blizzard event banners", true),
    B.Bool("quests", "Quest accepted and completed", true),
    B.Bool("achievements", "Achievements", true),
    B.Bool("level", "Level up", true),
    B.Bool("scenario", "Scenario complete", true),
})
B.Section("announcements", "levelUp", "Level-up banner", {
    B.Bool("levelClean", "Minimal level-up banner", true),
    B.Bool("levelHealth", "Show health gained", true),
    B.Bool("levelPower", "Show power gained", true),
    B.Bool("levelTalents", "Show new talent points", true),
    B.Bool("levelAttributes", "Show attributes gained", false),
})
B.Section("announcements", "layout", "Timing and position", {
    B.Number("duration", "Display time (seconds)", 4, 2, 8),
    B.Bool("animateBanner", "Fade announcements in and out", true),
    B.Number("scale", "Scale (%)", 100, 60, 160, 5),
    B.Choice("anchor", "Position relative to", 1, { "Top center", "Screen center" }),
    B.FrameAnchor(),
    B.Number("x", "Horizontal position", 0, -4000, 4000),
    B.Number("y", "Vertical position", -90, -3000, 3000),
})
B.Section("announcements", "artwork", "Banner artwork", {
    B.Tooltip(B.Bool("showBoxArt", "Show box art", true),
        "The frame around the banner has its own switch."),
    B.Choice("artStyle", "Artwork style", 1, { "Classic lines", "Twin arrows", "Gilded edges", "Soft glow", "Wayfarer" }),
    B.Tooltip(B.Bool("bannerGleam", "Animate the light beam", true),
        "Adds a light sweep to quest completions and level-ups except on the minimal level-up banner."),
    B.Number("artOpacity", "Artwork opacity (%)", 100, 10, 100, 5),
})
-- The frame around the banner (MSUF_Suite/Core/AnnouncementArt.lua). Its
-- default is the gold one pixel box the banner always drew.
B.Section("announcements", "frame", "Banner frame", {
    B.Bool("showFrame", "Show frame around the banner", true),
    B.Choice("frameStyle", "Frame shape", 1, { "Full box", "Top and bottom lines", "Corner brackets" }),
    B.Number("frameThickness", "Frame thickness", 1, 1, 4, 1),
    B.Number("frameOpacity", "Frame opacity (%)", 48, 5, 100, 1),
    B.Choice("frameColorSource", "Frame color", 1, { "Classic gold", "Headline color", "Custom color" }),
    B.Color("frameColor", "Frame", "f5cf70"),
})
local announcementRules = NS.SuiteCatalog.announcements.rules
announcementRules.hideNewAreaSubtitle.enableKey = "zone"
announcementRules.artStyle.enableKey = "showBoxArt"
announcementRules.bannerGleam.enableKey = "showBoxArt"
announcementRules.bannerGleam.requiresChoice = { key = "artStyle", values = { [5] = true } }
announcementRules.artOpacity.enableKey = "showBoxArt"
for _, key in ipairs({ "frameStyle", "frameThickness", "frameOpacity", "frameColorSource", "frameColor" }) do
    announcementRules[key].enableKey = "showFrame"
end
announcementRules.frameColor.requiresChoice = { key = "frameColorSource", values = { [3] = true } }
-- Before the frame had its own switch, turning the artwork off hid it too.
-- Carry that over once, so a saved banner keeps its look.
NS.SuiteCatalog.announcements.prepareConfig = function(config)
    if config.showFrame == nil and config.showBoxArt == false then config.showFrame = false end
end
B.Section("announcements", "type", "Announcement text", {
    B.Font("font", "Font"),
    B.Number("titleSize", "Headline size", 31, 20, 42),
    B.Number("subtitleSize", "Subtitle size", 16, 10, 24),
    -- Moves from each row's usual place: right and up are positive. The menu
    -- preview drags the rows (MSUF_Suite_Options/Pages/HUD/HUDPreview.lua).
    B.Number("titleOffsetX", "Headline X", 0, -250, 250, 1),
    B.Number("titleOffsetY", "Headline Y", 0, -60, 60, 1),
    B.Number("subtitleOffsetX", "Subtitle X", 0, -250, 250, 1),
    B.Number("subtitleOffsetY", "Subtitle Y", 0, -60, 60, 1),
})
for _, key in ipairs({ "titleOffsetX", "titleOffsetY", "subtitleOffsetX", "subtitleOffsetY" }) do
    B.Tooltip(NS.SuiteCatalog.announcements.rules[key],
        "Drag the headline or subtitle in the preview, or click it and use the arrow keys.")
end
B.TextStyle("announcements", "type", "Announcement text", 70)
B.Section("announcements", "colors", "Announcement colors", {
    B.Choice("colorStyle", "Color source", 1, { "Suite skin + default accents", "Custom colors" }),
    B.Number("backgroundOpacity", "Background opacity (%)", 57, 0, 100, 1),
    B.Texture("backgroundTexture", "Background texture"),
    B.Color("backgroundColor", "Background", "050609"),
    B.Color("subtitleColor", "Subtitle", "e8edf5"),
    B.Color("zoneColor", "Zone headline", "f5e0ab"),
})
B.Section("announcements", "eventColors", "Event headline colors", {
    B.Color("questColor", "Quests", "fac965"),
    B.Color("achievementColor", "Achievements", "e0b069"),
    B.Color("levelColor", "Level up", "78cffa"),
})
B.Section("announcements", "moreEventColors", "More headline colors", {
    B.Color("scenarioColor", "Scenarios", "b094f5"),
    B.Color("noticeColor", "Other events", "a8d6fa"),
})
-- WoW Forever's biomes (some items work only in one) under a zone banner, in
-- the order the line lists them: key, color setting, name, default color.
-- The places are MSUF_Suite_HUD/AnnouncementBiomes.lua; the line is drawn by
-- MSUF_Suite/Core/AnnouncementArt.lua. Volcanic has no known place yet.
if NS.Client.isForever then
    NS.AnnouncementBiomes = {
        { "forest", "biomeForestColor", "Forest", "7dd35f" }, { "marsh", "biomeMarshColor", "Marsh", "4fb8a0" },
        { "wasteland", "biomeWastelandColor", "Wasteland", "a39e93" }, { "desert", "biomeDesertColor", "Desert", "e8c172" },
        { "snowy", "biomeSnowyColor", "Snowy", "c4e6f7" }, { "mountainous", "biomeMountainousColor", "Mountainous", "b48d65" },
        { "haunted", "biomeHauntedColor", "Haunted", "a57fe6" }, { "cavernous", "biomeCavernousColor", "Cavernous", "d9874a" },
        { "city", "biomeCityColor", "City", "e07a6a" },
    }
    local biome = {
        B.Tooltip(B.Bool("showBiome", "Show biome", true),
            "Shows the biomes of the zone, dungeon or raid under its name, when they are known."),
        B.Number("biomeSize", "Biome size", 12, 8, 20),
        B.Number("biomeOffsetX", "Biome X", 0, -250, 250, 1),
        B.Number("biomeOffsetY", "Biome Y", 0, -60, 60, 1),
    }
    for _, kind in ipairs(NS.AnnouncementBiomes) do biome[#biome + 1] = B.Color(kind[2], kind[3], kind[4]) end
    B.Section("announcements", "biome", "Biome line", biome)
    for _, rule in ipairs(biome) do rule.enableKey = rule.key == "showBiome" and "zone" or "showBiome" end
end

-- Editing any HUD color switches the color source to Custom colors.
for _, hud in ipairs({ "objectives", "announcements" }) do
    local colors = {}
    for key, rule in pairs(NS.SuiteCatalog[hud].rules) do
        if rule.color then colors[key] = true end
    end
    -- These modules read the active skin directly when the Suite source is selected.
    NS.SuiteCatalog[hud].look = { key = "colorStyle", visualKeys = colors, custom = 2, skinSource = 1 }
end
-- The heading is an independent surface. Its colors never switch the list
-- away from the Suite skin. A zero opacity keeps the original title and line.
B.Section("objectives", "colors", "Tracker colors", {
    B.Number("headerOpacity", "Header opacity (%)", 0, 0, 100),
    B.Texture("headerTexture", "Header background texture"),
    B.Color("headerColor", "Header color", "070a0f"),
    B.Number("headerGradient", "Gradient strength (%)", 18, 0, 100),
    B.Color("headerAccentColor", "Accent color", "549ae4"),
    B.Bool("headerAccent", "Show accent line", true),
})
B.HeadingStyle("objectives", "colors", "Tracker colors", "header", "tracker")
B.HeadingStyle("objectives", "colors", "Tracker colors", "groupHeader")
B.SurfaceGradient("announcements", "colors", "Announcement colors")
B.Add("announcements", B.Color("artAccentColor", "Accent color", "", function()
    return NS.RGB(NS.Suite.Config("announcements").zoneColor)
end), "colors", "Announcement colors")
-- The frame color has its own source: editing it chooses Custom color for
-- the frame alone (MSUF_Suite_Options/Menu/Bridge.lua, P.Set).
NS.SuiteCatalog.announcements.look.visualKeys.frameColor = nil
-- The biome colors are always the line's own, whatever the color source.
if NS.Client.isForever then
    for _, kind in ipairs(NS.AnnouncementBiomes) do NS.SuiteCatalog.announcements.look.visualKeys[kind[2]] = nil end
end

B.Module("questProgress", {
    title = "Quest Progress Notices", page = "suite_hud", defaultEnabled = false, optIn = true,
    conflicts = { "QuestRoll" },
    description = "Show quest objective progress in clickable notices.",
})
B.Section("questProgress", "content", "Quest progress behavior", {
    B.Tooltip(B.Bool("replaceBlizzard", "Replace Blizzard's quest progress text", true),
        "Replaces yellow objective updates for kills, items, discoveries and objective completion."),
    B.Bool("showCompleted", "Show objective completion notices", true),
    B.Bool("animate", "Animate quest progress notices", true),
    B.Bool("clickable", "Click to open the quest or dismiss the notice", true),
    B.Choice("sound", "Quest progress sound", 1, { "Off", "Completion only", "Progress and completion" }),
    B.Bool("showReady", "Show when a quest is ready to turn in"),
    B.Choice("progressTone", "Objective progress tone", 1, { "Default", "Off", "Soft click", "Quest chime", "Ready check" }),
    B.Choice("objectiveTone", "Objective completion tone", 1, { "Default", "Off", "Soft click", "Quest chime", "Ready check" }),
    B.Choice("readyTone", "Ready to turn in tone", 1, { "Default", "Off", "Soft click", "Quest chime", "Ready check" }),
})
B.Section("questProgress", "layout", "Quest progress timing and position", {
    B.Number("duration", "Quest notice duration (seconds)", 4, 1, 12, .5),
    B.Number("maxNotices", "Maximum quest notices on screen", 3, 1, 4),
    B.Number("spacing", "Spacing between notices", 5, 0, 20),
    B.Number("width", "Quest notice width", 320, 220, 520, 5),
    B.Number("scale", "Scale (%)", 100, 60, 160, 5),
    B.FrameAnchor(),
    B.Number("x", "Horizontal position", 0, -4000, 4000),
    B.Number("y", "Vertical position", -238, -2500, 2500),
})
B.Section("questProgress", "type", "Quest progress appearance", {
    B.Choice("cardStyle", "Style preset", 1, { "Card", "Compact", "Text only" }),
    B.Bool("showAccent", "Show accent line", true),
    B.Font("font", "Font"),
    B.Number("textSize", "Quest notice text size", 15, 10, 24),
    B.Bool("showQuestTitle", "Show the quest title when identified", true),
    B.Number("questTitleSize", "Quest title size", 12, 9, 24),
    B.Bool("showCount", "Show objective counter", true),
    B.Number("countSize", "Count size", 15, 10, 30),
    B.Bool("showBar", "Show a quest progress bar", true),
    B.Number("barHeight", "Bar height", 3, 1, 12),
    B.Bool("showBorder", "Show border", false),
    B.Number("borderSize", "Border thickness", 1, 1, 4),
    B.Number("backgroundOpacity", "Background opacity (%)", 88, 0, 100),
    B.Texture("backgroundTexture", "Background texture"),
    B.Number("borderOpacity", "Border opacity (%)", 75, 0, 100),
    B.Color("backgroundColor", "Background", "0f1318"),
    B.Color("borderColor", "Border color", "5b6674"),
    B.Color("textColor", "Objective", "ffffff"),
    B.Color("questTitleColor", "Quest titles", "b8c4d4"),
    B.Color("barTrackColor", "Progress bar background", "343b45"),
    B.Texture("trackTexture", "Track texture"),
    B.Number("trackOpacity", "Track opacity (%)", 100, 0, 100),
    B.Color("progressColor", "Quest progress accent", "edc979"),
    B.Color("completeColor", "Quest completion accent", "88d5bb"),
})
B.TextStyle("questProgress", "type", "Quest progress appearance")
local progressRules = NS.SuiteCatalog.questProgress.rules
progressRules.readyTone.enableKey = "showReady"
-- The objective tones play only with a sound setting that includes them (QuestProgressArt.lua).
progressRules.progressTone.requiresChoice = { key = "sound", values = { [3] = true } }
progressRules.objectiveTone.requiresChoice = { key = "sound", values = { [2] = true, [3] = true } }
local cardStyles = { key = "cardStyle", values = { [1] = true, [2] = true } }
B.SurfaceGradient("questProgress", "type", "Quest progress appearance", { requiresChoice = cardStyles })
for _, key in ipairs({ "showAccent", "showBar", "barHeight", "barTrackColor", "showBorder",
    "borderSize", "borderOpacity", "borderColor", "backgroundColor", "backgroundOpacity", "backgroundTexture", "trackTexture", "trackOpacity" }) do
    progressRules[key].requiresChoice = cardStyles
end
progressRules.questTitleSize.enableKey = "showQuestTitle"
progressRules.countSize.enableKey = "showCount"
progressRules.barHeight.enableKey = "showBar"
progressRules.trackOpacity.enableKey, progressRules.trackTexture.enableKey = "showBar", "showBar"
progressRules.borderSize.enableKey = "showBorder"
progressRules.borderOpacity.enableKey = "showBorder"

local isInTrainingRoom = type(C_TrainingRoom) == "table" and NS.PublicFunction(C_TrainingRoom.IsInTrainingRoom)
local title = isInTrainingRoom and NS.PublicText(TRAINING_ROOM_ENCOUNTER_PANEL_TITLE)
if title then
    B.Module("chamberControls", {
        title = title, description = "Move in Edit Mode", page = "suite_hud", core = true, editElement = "controls",
        isInTrainingRoom = isInTrainingRoom,
    })
    B.Section("chamberControls", "position", title, {
        B.Bool("moved", "Position", false),
        B.Number("x", "Horizontal position", 0, -4000, 4000),
        B.Number("y", "Vertical position", 0, -3000, 3000),
    }, { hidden = true })
end

-- Layout 1 keeps the original character sheet, including existing profiles.
B.Module("afkScreen", {
    title = "AFK Screen", page = "suite_hud", core = true,
    defaultEnabled = true,
    description = "A cinematic screen of your character while you are AFK.",
})

-- Each preset owns a compact set of overrides. The editor exposes the active
-- set, while profile copy, validation, undo and page reset see every layout.
local afkNames = { "Classic", "Character sheet", "Panorama", "Large clock", "Armory", "Travel journal", "Corner window" }
local afkFields = {
    { "actor", "Character model" }, { "name", "Name" }, { "spec", "Level and class" },
    { "guild", "Guild" }, { "gear", "Equipment" }, { "zone", "Zone" }, { "xp", "Experience" },
    { "rest", "Rested" }, { "job", "Professions" }, { "timer", "AFK duration" },
    { "clock", "Clock" }, { "note", "Custom text" },
}
local afkLayouts = {
    { "classic", "actor name spec gear zone", 68, "e0b06b" },
    { "sheet", "actor name spec guild zone xp rest job timer clock", 38, "ffd18b", "Profile position", { "Left", "Right" } },
    { "panorama", "actor name spec zone gear clock timer", 15, "7be0ce", "Model position", { "Center", "Left", "Right" } },
    { "clock", "actor name clock timer note", 53, "afccff", "Clock position", { "Right", "Left" } },
    { "armory", "actor name spec zone gear timer clock", 41, "c9adff", "Equipment", { "Beside model", "Edges", "Compact" } },
    { "journal", "zone xp rest job spec timer clock", 29, "ffd18b", "Zone name", { "Classic", "Modern" } },
    { "corner", "actor name timer note", 10, "7be0ce", "Position", { "Bottom left", "Bottom right", "Top left", "Top right" } },
}
NS.AFKLayouts, NS.AFKFields = afkLayouts, afkFields
B.Add("afkScreen", B.Choice("layout", "AFK layout", 1, afkNames), "module", "AFK Screen")
B.Add("afkScreen", B.Font("font", "Font"), "type", "AFK text")
B.TextStyle("afkScreen", "type", "AFK text")
B.Section("afkScreen", "type", "AFK text", {
    B.Color("textColor", "Primary text", "", function()
        if NS.Suite.Config("afkScreen").layout == 1 then return .96, .95, .91 end
        return .97, .97, .95
    end),
    B.Color("mutedColor", "Muted text", "", function()
        if NS.Suite.Config("afkScreen").layout == 1 then return .67, .72, .76 end
        return .74, .80, .84
    end),
}, { inlineColorPage = "suite_hud" })

-- A preset or live preview can change any of these fields in place.
function NS.AFKTextChanged(view, c)
    local revision = NS.Suite.FontRevision or 0
    if view.textRevision == revision and view.textFont == c.font and view.outline == c.fontOutline
        and view.rendering == c.fontRendering and view.shadow == c.fontShadow and view.opacity == c.fontShadowOpacity
        and view.distance == c.fontShadowDistance and view.textColor == c.textColor and view.mutedColor == c.mutedColor then
        return false
    end
    view.textRevision, view.textFont, view.outline = revision, c.font, c.fontOutline
    view.rendering, view.shadow = c.fontRendering, c.fontShadow
    view.opacity, view.distance = c.fontShadowOpacity, c.fontShadowDistance
    view.textColor, view.mutedColor = c.textColor, c.mutedColor
    return true
end

function NS.AFKTextRGB(hex, fallback)
    if hex and hex ~= "" then return NS.RGB(hex) end
    return fallback[1], fallback[2], fallback[3]
end

for index = 1, #afkLayouts do
    local def = afkLayouts[index]
    local prefix, mask = def[1], 0
    for bit, field in ipairs(afkFields) do
        if (" " .. def[2] .. " "):find(" " .. field[1] .. " ", 1, true) then mask = mask + 2 ^ (bit - 1) end
    end
    def.mask = mask
    local controls = {
        B.Number(prefix .. "Fields", "Contents", mask, 0, 4095),
        B.Number(prefix .. "Dim", "Dimming", def[3], 0, 90),
        B.Number(prefix .. "Scale", "Model size", 100, 60, 115),
        B.Color(prefix .. "Accent", "Accent color", def[4]),
        B.Bool(prefix .. "Camera", "Camera orbit", true),
        B.String(prefix .. "Message", "Custom text", "", 176),
    }
    if def[6] then
        controls[#controls + 1] = B.Choice(prefix .. "Variant", def[5], 1, def[6])
        controls[#controls + 1] = B.Number(prefix .. "X", "Horizontal position", -1, -1, 2040)
        controls[#controls + 1] = B.Number(prefix .. "Y", "Vertical position", -1, -1, 1120)
    end
    B.Section("afkScreen", "module", "AFK Screen", controls, { hidden = true })
end

function NS.AFKFieldOn(mask, index)
    return mask % (2 ^ index) >= 2 ^ (index - 1)
end

-- Reserve space above Classic's model only for additional rows.
function NS.AFKClassicInset(mask)
    local on = NS.AFKFieldOn
    local height = (on(mask, 10) or on(mask, 11)) and 64 or 0
    if on(mask, 4) then height = height + 48 end
    if on(mask, 7) or on(mask, 8) then height = height + 48 end
    if on(mask, 9) then height = height + 48 end
    if on(mask, 12) then height = height + 54 end
    return height
end

------------------------------------------------------------------ shared readers
-- What the HUD modules (MSUF_Suite_Modules) and their menu previews
-- (MSUF_Suite_Options) both read from these rules, defined once so a preview
-- cannot drift from the screen it shows.

-- The text style settings of a HUD as the trailing arguments of
-- S.SetStyledFont: outline, rendering, shadow, shadow opacity and distance.
-- A setting that is missing keeps the text as it was drawn before the settings
-- existed. A role gives headline text a stronger shadow than the body text.
local OUTLINES = { "", "OUTLINE", "THICKOUTLINE" }
local NO_SETTINGS = {}
local ROLE_SHADOW = {
    title = { opacity = 10, distance = 0 },
    subtitle = { opacity = 5, distance = 0 },
    banner = { opacity = 10, distance = 1 },
}
function NS.HUDTextArgs(config, role)
    config = config or NO_SETTINGS
    local bonus = role and ROLE_SHADOW[role]
    local opacity = (config.fontShadowOpacity or 70) + (bonus and bonus.opacity or 0)
    return OUTLINES[config.fontOutline] or "OUTLINE", config.fontRendering or NS.FontRendering.SMOOTH,
        config.fontShadow ~= false, math.min(100, opacity), (config.fontShadowDistance or 1) + (bonus and bonus.distance or 0)
end

-- Compact group headers share their art with the options preview.
local ICON = "Interface\\Icons\\"
NS.TrackerHeadingArt = {
    quests = ICON .. "INV_Misc_Map_01", campaign = ICON .. "INV_Misc_Book_09",
    focused = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1",
    important = "Interface\\GossipFrame\\AvailableQuestIcon",
    complete = "Interface\\GossipFrame\\ActiveQuestIcon",
    scenario = ICON .. "INV_Sword_04", achievements = ICON .. "INV_Misc_Coin_01",
    collectibles = ICON .. "INV_Misc_Bag_08", recipes = ICON .. "INV_Hammer_20",
    bonus = ICON .. "INV_Misc_Bag_10", travelersLog = ICON .. "INV_Misc_Book_09",
    backdrop = { .045, .062, .09 }, opacity = .76,
}

-- The inventory slots the AFK screen lists, in display order. The list ends
-- with slot 18, the ranged weapon, and slot 0, the ammunition: only WoW
-- Forever's character sheet has them (AFKSlotCount), Retail has neither.
NS.AFKSlots = { 1, 2, 3, 15, 5, 4, 19, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18, 0 }
NS.AFK_RANGED_ROW, NS.AFK_AMMO_ROW = 19, 20

-- How many of them the character sheet shows: the ranged slot only where
-- Blizzard's own gate shows it (C_PaperDollInfo.IsRangedSlotShown, Forever),
-- and the ammunition slot there too.
function NS.AFKSlotCount()
    return NS.Client.isForever and C_PaperDollInfo.IsRangedSlotShown() == true
        and NS.AFK_AMMO_ROW or NS.AFK_RANGED_ROW - 1
end
