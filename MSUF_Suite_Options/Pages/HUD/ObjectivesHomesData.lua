local _, P = ...
-- The Quest tracker tab's homes (format: Menu/EditorHomes.lua). Keys only: parts of HUDRegistryData.lua and their
-- setting keys; the preview edits sizes and places (no rule).
P.ObjectivesHomesData = {
    homes = {
        { key = "tracker", label = "Whole tracker", sub = "Place, width, background, font", switch = "tracker",
            parts = { "tracker", "anchor" }, sections = { "+Size and place", "Colors", "Background", "Font", "Rows" } },
        { key = "shown", label = "When shown", sub = "City, PvP, raid, combat", parts = { "visibility" },
            sections = { "+Where it hides", "+In combat" } },
        { key = "heading", label = "Heading", sub = "Text, size, line", switch = "heading", parts = { "heading" },
            sections = { "+Heading", "+Background", "Gradient", "Accent line", "Border" } },
        { key = "tracks", label = "What it tracks", sub = "Quests, world quests, recipes and more", picker = true,
            parts = { "readyGroup", "focused", "campaign", "important", "regular", "world", "bonus", "scenario", "zoneEvents",
                "achievements", "collectibles", "travelersLog", "endeavors", "recipes" },
            sections = { "~Quests", "Grouped by zone", "Show quest level", "Symbols for the quest type",
                "Dungeon quests only in dungeons", "+Color" },
            switches = { ["Grouped by zone"] = "groupQuestsByZone", ["Show quest level"] = "showQuestLevel",
                ["Dungeon quests only in dungeons"] = "dungeonQuestsOnly" } },
        { key = "order", label = "Order and groups", sub = "By zone, by name, your order", parts = { "groupHeadings" },
            sections = { "+Group order", "+Group headings", "Background", "Gradient", "Accent line", "Border", "+Quests by zone", "Focus" } },
        { key = "titles", label = "Quest titles", sub = "Level, color, type symbols", parts = { "questTitles" },
            sections = { "+Title", "Details on hover", "Expand and collapse" } },
        { key = "objectives", label = "Objectives", sub = "Text, countdown, finished ones", parts = { "objectiveLines", "countdowns" },
            sections = { "+Objectives", "Countdowns" }, switches = { Countdowns = "showTimers" } },
        { key = "items", label = "Quest items", sub = "Button, its own place", switch = "questItems", parts = { "questItems" },
            sections = { "+Quest item button" } },
        { key = "mythic", label = "Mythic+ timer", sub = "Forces, bosses, pace", switch = "mythic",
            parts = { "mythic", "mythicTimer", "mythicForcesText", "mythicForcesBar", "observedPull", "mythicBosses" },
            sections = { "+Timer bar", "+Enemy forces", "Boss pace" } },
        { key = "raid", label = "Raid bosses", sub = "Raid encounters in the tracker", switch = "raid", parts = { "raid" },
            sections = { "+Raid bosses" } },
    },
    rules = {
        tracker = {
            ["Size and place"] = "height scale",
            ["Colors"] = "colorStyle",
            ["Background"] = "backgroundOpacity backgroundTexture backgroundColor uiShape",
            ["Font"] = "font fontOutline fontRendering fontShadow fontShadowOpacity fontShadowDistance",
            ["Rows"] = "compactQuestRows quickViews",
            ["order/Group order"] = "trackerGroupSort trackerGroupOrder",
            ["order/Focus"] = "autoNextQuest",
            ["shown/Where it hides"] = "collapseInCity hideInPvP",
            ["tracks/Dungeon quests only in dungeons"] = "dungeonQuestsOnly",
            ["shown/In combat"] = "hideTrackerInCombat focusQuestInCombat",
        },
        anchor = { ["Size and place"] = "dockBelowMinimap" },
        visibility = { ["Where it hides"] = "hideInRaid hideDuringBoss pauseInRaidCombat" },
        heading = { ["Heading"] = "showQuestLogCount titleColor dividerColor",
            ["Background"] = "headerOpacity headerTexture headerColor",
            ["Gradient"] = "headerGradient headerTint headerDirection",
            ["Accent line"] = "headerLine headerAccent headerAccentColor",
            ["Border"] = "headerBorderSize headerBorderColor" },
        groupHeadings = { ["Group headings"] = "groupUnderlines illustratedGroupHeadings",
            ["Background"] = "groupHeaderOpacity groupHeaderColor",
            ["Gradient"] = "groupHeaderGradient groupHeaderTint groupHeaderDirection",
            ["Accent line"] = "groupHeaderLine groupHeaderAccentColor",
            ["Border"] = "groupHeaderBorderSize groupHeaderBorderColor" },
        readyGroup = { ["Color"] = "completeGroupColor" },
        focused = { ["Color"] = "focusedColor focusedTitleColor" },
        campaign = { ["Color"] = "campaignColor" },
        important = { ["Color"] = "importantColor" },
        regular = { ["Color"] = "questsColor",
            ["tracks/Grouped by zone"] = "groupQuestsByZone",
            ["order/Quests by zone"] = "questRecentFirst groupQuestsByHeader questZoneSort questCurrentZoneFirst questZoneOrder" },
        world = { ["Color"] = "worldColor" },
        bonus = { ["Color"] = "bonusColor" },
        scenario = { ["Color"] = "scenarioColor" },
        achievements = { ["Color"] = "achievementsColor" },
        recipes = { ["Color"] = "recipesColor" },
        questTitles = {
            ["tracks/Show quest level"] = "showQuestLevel",
            ["tracks/Symbols for the quest type"] = "questIconStyle",
            ["Title"] = "questDifficultyColor showDungeonBadge textColor",
            ["Details on hover"] = "questDetails extendedTags collapsedProgress questProviders",
            ["Expand and collapse"] = "animateQuestCollapse altClickQuestCollapse",
        },
        objectiveLines = { ["Objectives"] = "questProgressColumn showQuestObjectiveIcons hideCompletedObjectives mutedColor completeColor" },
        countdowns = { ["Countdowns"] = "showTimers" },
        questItems = { ["Quest item button"] = "smartQuestItem floatingQuestItem" },
        mythicTimer = { ["Timer bar"] = "chestSpacing timerThresholds lateColor timerBarText" },
        mythicForcesText = { ["Enemy forces"] = "showForcesText" },
        mythicForcesBar = { ["Enemy forces"] = "showForcesBar" },
        observedPull = { ["Enemy forces"] = "showObservedPull" },
        mythicBosses = { ["Boss pace"] = "bossPace bossTargets" },
        raid = { ["Raid bosses"] = "nativeOutsideRaids" },
    },
}

-- Forever has no Traveler's Log, Endeavors, tracked recipes or Mythic+: their parts are Retail only.
if P.Suite.Client.isForever then
    local data, retail = P.ObjectivesHomesData, { travelersLog = true, endeavors = true, recipes = true }
    for _, key in ipairs({ "recipes", "mythicTimer", "mythicForcesText", "mythicForcesBar", "observedPull", "mythicBosses" }) do
        data.rules[key] = nil
    end
    for index = #data.homes, 1, -1 do
        local home = data.homes[index]
        if home.key == "mythic" then table.remove(data.homes, index) end
        for part = #home.parts, 1, -1 do
            if retail[home.parts[part]] then table.remove(home.parts, part) end
        end
    end
end
