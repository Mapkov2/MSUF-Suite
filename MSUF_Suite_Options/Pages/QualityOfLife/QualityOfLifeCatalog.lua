local _, P = ...
-- Aliases name feature switches; keywords also describe their detail controls.
local GROUPS = {
    { id = "navigation", title = "Navigation and waypoints", switch = "enabled",
        sections = { "navigation_basics", "navigation_appearance", "navigation_sources", "navigation_audio", "navigation_integrations" },
        aliases = { "waypoint", "navigation", "navigator", "pinpoint", "route", "wegpunkt", "zielfuehrung" } },
    { id = "navigationHUD", title = "Map overlay and compass", switch = "enabled", sections = { "navigation_hud" },
        aliases = { "overlay map", "compass", "minimap", "map keybind", "kartenoverlay", "kompass", "übersichtskarte" } },
    { id = "foreverFlightPoints", title = "Show all flight points (Forever)", switch = "enabled",
        sections = { "forever_flight_points" },
        aliases = { "flight paths", "flight masters", "undiscovered flight points", "flugpunkte", "flugmeister" } },
    { id = "foreverWorldMap", title = "World map information (Forever)", switch = "enabled",
        sections = { "forever_world_map" },
        aliases = { "zone levels", "travel markers", "world map", "unexplored", "fog of war", "map reveal", "unerforscht" } },
    { id = "foreverPartyMap", title = "Party members on the world map (Forever)", switch = "enabled",
        sections = { "forever_party_map" }, aliases = { "party map", "group marker", "gruppenmitglieder", "weltkarte" } },
    { id = "foreverTracking", title = "Keep tracking on (Forever)", switch = "enabled",
        sections = { "forever_tracking" }, aliases = { "find herbs", "find minerals", "minimap tracking", "suche nach" } },
    { id = "battlegroundTimers", title = "Battleground timers (Forever)", switch = "enabled",
        sections = { "battleground_timers" },
        aliases = { "alterac valley", "arathi basin", "base timer", "tower timer", "schlachtfeld", "basen", "türme" } },
    { id = "igniteTracker", title = "Ignite tracker (Forever Mage)", switch = "enabled",
        sections = { "ignite_tracker" }, aliases = { "ignite", "entzünden" } },
    { id = "powershiftPreview", title = "Powershift preview (Forever Druid)", switch = "enabled",
        sections = { "powershift_preview" }, aliases = { "powershift", "furor", "cat form", "katzengestalt" } },
    { id = "totemSets", title = "Totem sets (Forever Shaman)", switch = "enabled",
        sections = { "totem_sets" }, aliases = { "totem bar", "call of the elements", "ruf der elemente", "totemleiste" } },
    { id = "gatheringTooltips", title = "Gathering tooltips (Forever)", switch = "enabled",
        sections = { "gathering_tooltips" }, aliases = { "herbalism", "mining", "gathering skill" } },
    { id = "auctionPriceTooltip", title = "Auction house price comparison", switch = "enabled",
        sections = { "auction_price_tooltip" },
        aliases = { "auction price", "ah price", "vendor sell price", "net upgrade cost",
            "auktionshaus", "ah preis", "händlererlös", "haendlererloes", "aufpreis" } },
    { id = "selfCombatText", title = "Own combat text", switch = "enabled", sections = { "self_combat_text" },
        keywords = { "SCT", "FCT", "floating combat text", "Kampftext", "Schadenszahlen", "Heilungszahlen" } },
    { id = "floatingCombatText", title = "Floating combat text", switch = "enabled",
        sections = { "floating_combat_text", "floating_combat_text_hits", "floating_combat_text_gains" },
        keywords = { "SCT", "FCT", "scrolling combat text", "damage numbers", "nameplate damage",
            "critical hit", "dodge", "parry", "XP gained", "Kampftext", "Schadenszahlen", "Ausweichen", "Parieren" } },
    -- Keep the visible feature names alphabetic; section IDs stay stable for search and history.
    { id = "actionTracker", title = "Action tracker", switch = "enabled",
        sections = { "action_tracker", "action_tracker_visibility", "action_tracker_colors" },
        aliases = { "cast history", "spell history", "last casts", "zauberverlauf" } },
    { id = "dungeonPortals", title = "Dungeon portals (Retail)", switch = "enabled", sections = { "dungeon_portals" } },
    { id = "enemyCastStack", title = "Dungeon cast stack (Retail)", switch = "enabled",
        sections = { "dungeon_casts" }, exactAliases = true, aliases = { "enemy casts", "cast list" } },
    { id = "groupFinderExitReminder", title = "Active application reminder (Retail)", switch = "enabled",
        sections = { "group_finder_exit" } },
    { id = "trustedPartyInvites", title = "Trusted party invites (Retail)", switch = "enabled",
        sections = { "trusted_invites" } },
    { id = "battleRes", title = "Battle resurrection (Retail)", switch = "enabled",
        sections = { "battle_res" }, aliases = { "combat resurrection", "brez", "kampfwiederbelebung" } },
    { id = "bnetToast", title = "Battle.net toast", switch = "enabled", sections = { "bnet_toast" },
        aliases = { "bnet toast", "battle.net", "battlenet", "friend online", "friend toast",
            "freund online", "freunde benachrichtigung", "bnet benachrichtigung" } },
    { id = "groupBloodlust", title = "Bloodlust lockout (Retail)", switch = "enabled", sections = { "bloodlust_lockout" },
        aliases = { "bloodlust timer", "heroism timer", "exhaustion timer", "kampfrausch timer" } },
    { id = "loot", title = "Collecting loot", switch = "quickLoot", other = "manageHistory", sections = { "collection" } },
    { id = "collectionNewMarkers", title = "Collection new markers (Retail)", switch = "enabled", sections = { "collection_markers" } },
    { id = "combatLog", title = "Combat logging", switch = "enabled",
        sections = { "log_dungeons", "log_raids", "log_other", "log_exit" } },
    { id = "cursorEffects", title = "Cursor highlight", switch = "enabled",
        sections = { "cursor_effects", "cursor_trail", "cursor_progress", "cursor_gcd", "cursor_when" },
        aliases = { "cursor ring", "gcd ring", "mouse trail", "cursor trail", "Mausspur", "Mauszeiger", "Wisch" } },
    { id = "dailyComfort", title = "Daily UI comforts", switch = "enabled",
        sections = { "daily_comfort", "daily_cvars", "daily_moments" } },
    { id = "delveSolePower", title = "Delve single power (Retail)", switch = "enabled",
        sections = { "delve_sole_power" } },
    { id = "cheapestItem", title = "Delete cheapest item", switch = "enabled", sections = { "cheapestItem" },
        aliases = { "delete junk", "full bags", "cheapest item", "dci", "müll löschen", "taschen voll", "billigstes item" } },
    { id = "playerAuras", title = "Player aura layout", switch = "enabled", sections = { "player_auras" },
        aliases = { "player buffs", "minimap auras" } },
    { id = "playerAuraSkins", title = "Player aura skins", switch = "enabled", sections = { "player_aura_skins" }, aliases = { "buff skins" } },
    { id = "xpBar", title = "Experience bar", switch = "enabled", sections = { "xp_bar" },
        aliases = { "exp bar", "erfahrungsleiste" } },
    { id = "mapLandingShortcuts", title = "Expansion shortcuts (Retail)", switch = "enabled",
        sections = { "expansion_shortcuts" } },
    { id = "vaultSpec", title = "Great Vault loot spec (Retail)", switch = "enabled", sections = { "vault_spec" } },
    { id = "groupDeathAlert", title = "Group death alert", switch = "enabled", sections = { "group_death_alert" },
        aliases = { "death announcer", "death announce", "death announcements", "death alert",
            "Todesmelder", "Todesansage", "Todesmeldungen" } },
    { id = "releaseProtection", title = "Release spirit protection", switch = "enabled", sections = { "release_protection" },
        keywords = { "freilassen", "releasen", "geist freilassen", "release schutz", "release-schutz", "anti release" } },
    { id = "groupFinderLocations", title = "Group Finder locations (Forever)", switch = "enabled",
        sections = { "group_finder_locations" }, aliases = { "player location", "leader location", "zone", "lfg standort", "gebiet" } },
    { id = "groupFinderDoubleClick", title = "Group Finder double-click (Retail)", switch = "enabled",
        sections = { "group_finder_double_click" } },
    { id = "groupFinderApplicantSort", title = "Mythic+ applicant score sorting (Retail)", switch = "enabled",
        sections = { "group_finder_applicant_sort" } },
    { id = "mythicAutoQueue", title = "Mythic+ auto queue (Retail)", switch = "enabled", sections = { "mythic_auto_queue" },
        aliases = { "auto queue", "auto que", "auto accept", "auto invite", "auto role check", "rollenabfrage", "automatisch annehmen" } },
    { id = "guildChatPrivacy", title = "Guild chat privacy cover (Retail)", switch = "enabled",
        sections = { "guild_privacy" } },
    { id = "innervateCue", title = "Innervate whisper cue (Retail Druid)", switch = "enabled", sections = { "innervate_cue" } },
    { id = "itemCounts", title = "Item counts in tooltips", switch = "enabled", sections = { "item_counts" } },
    { id = "socketGemSuggestions", title = "Gems in bags (Retail)", switch = "enabled", sections = { "socket_gems" } },
    { id = "tooltipSpellCopy", title = "Copy spell ID", aliases = { "Copy Anything", "copy item ID", "copy NPC ID" },
        switch = "enabled", sections = { "copy_spell_id" } },
    { id = "tooltipMPlusScore", title = "Mythic+ score in tooltips (Retail)", switch = "enabled", sections = { "mplus_score" } },
    { id = "tooltipClassColors", title = "Class-colored player names", switch = "enabled", sections = { "class_colors" } },
    { id = "macroBuilder", title = "Consumable macros", switch = "enabled",
        sections = { "macro_builder", "consumable_health", "consumable_drink", "consumable_flask" },
        aliases = { "macro", "macros", "makro", "makros", "healthstone", "healing potion", "food", "drink",
            "flask", "phial", "bandage", "heiltrank", "essen", "trinken", "fläschchen", "flaeschchen", "verband" } },
    { id = "chatProfileLinks", title = "Character profile links (Retail)", switch = "enabled", sections = { "profile_links" },
        aliases = { "raider io", "raiderio", "warcraft logs", "warcraftlogs", "wcl", "applicant profiles",
            "group finder profile links", "lfg profile links", "right click profiles", "bewerber profile",
            "bewerber rechtsklick", "gruppensuche profile", "rechtsklick links", "raid progress", "raidprogress",
            "raid fortschritt", "raidfortschritt", "progressstand", "bewerber fortschritt" } },
    { id = "bonusRollReminder", title = "Bonus roll reminder", switch = "enabled", sections = { "bonus_roll_reminder" } },
    { id = "keystoneReadyCheck", title = "Keystone ready check and countdown", switch = "enabled",
        sections = { "keystone_preparation" },
        aliases = { "ready check", "readycheck", "pull timer", "countdown", "keystone window", "bereitschaftscheck", "schlüsselstein" } },
    { id = "mythicKeyShare", title = "Keystone command (Retail)", switch = "enabled", sections = { "keystone_command" },
        keywords = { "bigwigs", "libkeystone" } },
    { id = "autoUprank", title = "Auto-uprank (Forever)", switch = "enabled", sections = { "auto_uprank" } },
    { id = "trainerLearnAll", title = P.Suite.Client.isForever and "Trainer budget" or "Learn all at trainer (Retail)",
        switch = "enabled", sections = P.Suite.Client.isForever and { "trainer_budget" } or { "trainer_all" },
        aliases = { "trainer budget", "training costs", "lehrerkosten" } },
    { id = "characterUpgradeWindow", title = "Equipment window at upgrades (Retail)", switch = "enabled",
        sections = { "upgrade_equipment" } },
    { id = "mythicResetReminder", title = "Mythic+ reset reminder (Retail)", switch = "enabled",
        sections = { "mythic_reset" } },
    { id = "loadoutReminder", title = "Loadout reminder (Retail)", switch = "enabled",
        sections = { "loadout_reminder", "loadout_details", "loadout_expectation" } },
    { id = "lootRolls", title = "Loot roll window", switch = "enabled", sections = { "loot_rolls" },
        aliases = { "loot rolls", "need greed pass", "roll window", "würfelfenster", "beute würfeln" } },
    { id = "manualRolls", title = "Manual rolls", switch = "enabled", sections = { "manual_rolls" } },
    { id = "loot", title = "Loot history", switch = "manageHistory", other = "quickLoot", sections = { "history" } },
    { id = "durabilityAlert", title = "Low durability warning", switch = "enabled",
        sections = { "durability_warning" } },
    { id = "merchantLevel", title = "Merchant item levels (Retail)", switch = "enabled", sections = { "merchant_level" } },
    { id = "merchantQuestNeeds", title = "Quest items at merchants", switch = "enabled", sections = { "merchant_quest_needs" } },
    { id = "lootWindow", title = "Minimal loot window", switch = "enabled", sections = { "loot_window", "loot_feed" },
        aliases = { "loot window", "loot frame", "loot list", "loot feed", "looted items", "beutefenster", "plünderfenster" } },
    { id = "lootContainers", title = "Open new containers (Retail)", switch = "enabled",
        sections = { "open_containers" } },
    { id = "quests", title = "Quest helpers", switch = "enabled", sections = { "automation", "filters" } },
    { id = "worldQuestTab", title = "World quests", switch = "enabled", sections = { "world_quest_tab" },
        aliases = { "world quest tab", "world quest rewards", "weltquest", "weltquestbelohnungen" } },
    { id = "quietPopups", title = "Quiet Blizzard popups", switch = "enabled", sections = { "quiet_popups" } },
    { id = "uiErrorFilter", title = "Quiet repeated errors", switch = "enabled", sections = { "ui_error_filter" } },
    { id = "groupRaidShortcuts", title = "Raid shortcuts", switch = "enabled",
        sections = { "raid_shortcuts", "vantus_check" }, keywords = { "raid manager", "/msufraid", "/msufpull", "/msufmark" } },
    { id = "combatPetStatus", title = "Pet status warning", switch = "enabled", sections = { "pet_status" } },
    { id = "professionAppearance", title = "Profession appearance remover (Retail)", switch = "enabled",
        sections = { "profession_outfits" } },
    { id = "professionHints", title = "Profession hints (Forever)", switch = "enabled",
        sections = { "profession_hints" }, aliases = { "profession leveling", "skill bar", "berufshinweise", "berufe leveln" } },
    { id = "combatMovementCue", title = "Movement ability cue (Retail)", switch = "enabled",
        sections = { "movement_cue" } },
    { id = "burningRushCue", title = "Burning Rush cue (Retail Warlock)", switch = "enabled",
        sections = { "burning_rush_cue" } },
    { id = "qol", title = "Repair", switch = "repair", other = "autoJunk", sections = { "repair" } },
    { id = "castEnhancements", title = "Castbar enhancements", switch = "enabled", sections = { "cast_extras" } },
    { id = "targetDotEstimate", title = "Target DoT estimate", switch = "enabled", sections = { "target_dot_estimate" } },
    { id = "procAlerts", title = "Proc alerts", switch = "enabled", sections = { "proc_alerts" } },
    { id = "combatStatsHUD", title = "Secondary stats (Retail)", switch = "enabled",
        sections = { "secondary_stats", "stats_numbers", "stats_fps" } },
    { id = "targetDistance", title = "Target spell-range estimate (Retail)", switch = "enabled", sections = { "target_distance" },
        aliases = { "range finder", "zielreichweite" } },
    { id = "qol", title = "Sell junk", switch = "autoJunk", other = "repair", sections = { "junk" } },
    { id = "lootVendorRules", title = "Sell marked items (Retail)", switch = "enabled", sections = { "marked_sales" } },
    { id = "lootToastFilter", title = "Filtered loot notice (Retail)", switch = "enabled",
        sections = { "filtered_loot" } },
    { id = "skyriding", title = "Skyriding HUD (Retail)", switch = "enabled",
        sections = { "flight_hud", "flight_typography", "flight_colors" } },
    { id = "glimmer", title = "Glimmer (Forever)", switch = "enabled",
        sections = { "glimmer_objects", "glimmer_appearance" },
        aliases = { "glimmer", "glimmern", "questhelp", "quest help", "questhelper", "quest helper", "questhilfe",
            "quest hilfe", "questobjekte", "questgegenstände", "questgegenstaende", "sammelobjekte", "funkeln",
            "quest sparkle", "quest sparkles", "loot sparkle", "loot sparkles", "quest glow", "gathering",
            "erz", "erze", "kräuter", "kraeuter", "ore", "herbs" } },
    { id = "flightTimer", title = "Flight route timer (Forever)", switch = "enabled", sections = { "flight_route", "flight_bar" },
        aliases = { "taxi timer", "flight path timer", "flight bar", "flugleiste" } },
    { id = "characterExtras", title = "Character sheet additions (Retail)", switch = "enabled",
        sections = { "character_extras", "character_model", "character_flyouts" },
        keywords = { "charakterfenster", "character window" } },
    { id = "merchantList", title = "Scrollable merchant offers (Retail)", switch = "enabled", sections = { "merchant_list" },
        keywords = { "buyback", "refund" } },
    { id = "tooltipDetails", title = "Tooltip details and anchor", switch = "enabled", sections = { "tooltip_details" } },
    { id = "popupAttention", title = "Dialogs and loot toasts (Retail)", switch = "enabled",
        sections = { "popup_attention", "popup_revive", "popup_toasts" } },
    { id = "tooltipIDs", title = "Tooltip IDs", switch = "enabled", sections = { "tooltip_ids" } },
    { id = "tooltipVisibility", title = "Tooltip visibility", switch = "enabled", sections = { "tooltip_visibility" } },
    { id = "waypoints", title = "Waypoint command", switch = "enabled", sections = { "waypoint_command" } },
}
-- Keep registration cheap: only identities are collected while Options loads.
-- Feature widgets and translated sorting belong to the selected page.
-- The host aura menu takes these identities out of the list; their category keeps them as signposts.
local RELOCATED = {}
for _, group in ipairs(GROUPS) do
    if P.PlayerAurasPage.Relocated(group.id) then RELOCATED[group.id] = group end
end
P.PlayerAurasPage.FilterQualityOfLife(GROUPS, {})
P.ExtendQoLTools(GROUPS, {})
local V = {}
P.QoLView = V
local CATEGORIES = {
    { id = "character", title = "Character" },
    { id = "lootMerchants", title = "Loot and merchants" },
    { id = "questsProfessions", title = "Quests and professions" },
    { id = "groups", title = "Groups" },
    { id = "travel", title = "Travel" },
    { id = "interface", title = "Interface" },
}
V.GameplayCategory = { id = "gameplay", title = "Gameplay" }
local initialized = false
local function Subgroup(id, title, keys)
    return { id = id, title = title, keys = keys, features = {} }
end
local function Definitions()
return {
    { id = "character", title = "Character", subgroups = {
        Subgroup("character", "Character",
            "chatProfileLinks xpBar loadoutReminder characterExtras collectionNewMarkers autoUprank macroBuilder playerAuras playerAuraSkins"),
        Subgroup("gear", "Gear", "characterUpgradeWindow socketGemSuggestions durabilityAlert"),
    } },
    { id = "lootMerchants", title = "Loot and merchants", subgroups = {
        Subgroup("loot", "Loot", "loot.quickLoot lootWindow lootRolls manualRolls lootToastFilter vaultSpec loot.manageHistory lootContainers cheapestItem"),
        Subgroup("merchants", "Merchants", "merchantLevel qol.repair qol.autoJunk lootVendorRules merchantList merchantQuestNeeds inventoryProtection"),
    } },
    { id = "questsProfessions", title = "Quests and professions", subgroups = {
        Subgroup("quests", "Quests", "quests dialogKeys questRewardValue worldQuestTab preyHelper"),
        Subgroup("professions", "Professions", "trainerLearnAll fishingComfort professionAppearance gatheringTooltips professionHints"),
    } },
    { id = "groups", title = "Groups", subgroups = {
        Subgroup("groupRaid", "Group and raid", "groupRaidShortcuts trustedPartyInvites autoResponses releaseProtection"),
        Subgroup("groupFinder", "Group Finder",
            "groupFinderLocations groupFinderExitReminder groupFinderDoubleClick groupFinderTools groupFinderApplicantSort"),
        Subgroup("mythic", "Dungeons and raids",
            "keystoneReadyCheck mythicKeyShare mythicAutoQueue mythicResetReminder combatLog delveSolePower bonusRollReminder"),
    } },
    { id = "travel", title = "Travel", subgroups = {
        Subgroup("travel", "Map and travel",
            "navigationHUD navigation mapLandingShortcuts skyriding waypoints flightTimer glimmer waypointLists "
                .. "dungeonPortals foreverFlightPoints foreverWorldMap foreverPartyMap foreverTracking"),
    } },
    { id = "interface", title = "Interface", subgroups = {
        Subgroup("interface", "Interface", "dailyComfort soundProfiles"),
        Subgroup("chat", "Chat and mail", "mailRecipients mailTemplates mailReceipts guildChatPrivacy"),
        Subgroup("notifications", "Notifications", "quietPopups uiErrorFilter popupAttention bonusRollConfirm bnetToast notificationHistory"),
        Subgroup("tooltips", "Tooltips",
            "auctionPriceTooltip tooltipClassColors tooltipSpellCopy itemCounts tooltipIDs tooltipVisibility tooltipDetails tooltipMPlusScore"),
    } },
}
end
local function GameplayGroups()
return {
    Subgroup("combatInformation", "Combat information",
        "actionTracker selfCombatText floatingCombatText combatStatsHUD targetDistance targetDotEstimate castEnhancements"),
    Subgroup("combatCues", "Combat cues", "burningRushCue igniteTracker powershiftPreview totemSets combatMovementCue combatPetStatus cursorEffects procAlerts"),
    Subgroup("groupCombat", "Group combat", "battleRes groupBloodlust groupDeathAlert innervateCue enemyCastStack battlegroundTimers"),
}
end
V.LegacyCategories = {
    characterGear = "character", everydayAutomation = "questsProfessions", groupRaid = "groups",
    groupFinderMythic = "groups", combatAlerts = "gameplay", mapTravel = "travel",
    interfaceChat = "interface", tooltips = "interface",
}

local function Resolve(category, byKey)
    category.features, category.relocated = {}, {}
    for _, subgroup in ipairs(category.subgroups) do
        for key in subgroup.keys:gmatch("%S+") do
            local group = byKey[key] or assert(RELOCATED[key], "Unknown Quality of Life feature: " .. key)
            assert(not group.category, "Duplicate Quality of Life feature: " .. key)
            group.category, group.categoryTitle = category.id, category.title
            group.tab, group.tabTitle = subgroup.id, subgroup.title
            if byKey[key] then
                subgroup.features[#subgroup.features + 1] = group
                category.features[#category.features + 1] = group
            else
                category.relocated[#category.relocated + 1] = group
            end
        end
        subgroup.keys = nil
    end
end
local function Initialize()
    if initialized then return end
    local byKey = {}
    for _, group in ipairs(GROUPS) do
        local key = group.switch == "enabled" and group.id or group.id .. "." .. group.switch
        byKey[key] = group
        -- Titles are static and a language change needs a reload: one translation per record holds the session.
        group.sortTitle = P.Tr(group.title)
    end
    for _, group in pairs(RELOCATED) do group.sortTitle = P.Tr(group.title) end
    -- A layer editor's sections follow the feature's own (Pages/QoLLayerEditor.lua).
    for _, group in ipairs(GROUPS) do
        local spec = group.switch == "enabled" and P.catalog[group.id]
        for _, layer in ipairs(spec and spec.layers or {}) do group.sections[#group.sections + 1] = layer.section end
    end
    for index, definition in ipairs(Definitions()) do
        CATEGORIES[index].subgroups = definition.subgroups
        Resolve(CATEGORIES[index], byKey)
    end
    V.GameplayCategory.subgroups = GameplayGroups()
    Resolve(V.GameplayCategory, byKey)
    for _, group in ipairs(GROUPS) do assert(group.category, "Uncategorized Quality of Life feature: " .. group.title) end
    initialized = true
end

function V.FindFeature(id, switch)
    Initialize()
    for _, group in ipairs(GROUPS) do
        if group.id == id and group.switch == (switch or "enabled") then return group end
    end
end

function V.GetFeaturePage(group)
    if P.GameplayPage.Relocated(group.id) then return "gameplay" end
    if P.PlayerAurasPage.Relocated(group.id) then return P.PlayerAurasPage.page end
    return P.QoLOwners.PageFor(group.id) or "suite_qualityOfLife"
end

-- A category's moved list holds the features another page owns now; the QoL page shows them as signposts.
function V.GetCategories()
    Initialize()
    local result = {}
    for _, category in ipairs(CATEGORIES) do
        local view = { id = category.id, title = category.title, features = {}, subgroups = {}, moved = {} }
        for _, subgroup in ipairs(category.subgroups) do
            local group = { id = subgroup.id, title = subgroup.title, features = {} }
            for _, feature in ipairs(subgroup.features) do
                if V.GetFeaturePage(feature) == "suite_qualityOfLife" then
                    group.features[#group.features + 1] = feature
                    view.features[#view.features + 1] = feature
                else
                    view.moved[#view.moved + 1] = feature
                end
            end
            if #group.features > 0 then view.subgroups[#view.subgroups + 1] = group end
        end
        for _, feature in ipairs(category.relocated) do view.moved[#view.moved + 1] = feature end
        table.sort(view.features, P.QoLTitleLess)
        table.sort(view.moved, P.QoLTitleLess)
        if #view.features > 0 then result[#result + 1] = view end
    end
    if not P.GameplayPage.registered then result[#result + 1] = V.GameplayCategory end
    return result
end

local function SortCategory(category)
    table.sort(category.features, P.QoLTitleLess)
    for _, subgroup in ipairs(category.subgroups) do table.sort(subgroup.features, P.QoLTitleLess) end
end

-- The order holds for the session (see sortTitle); page keys refresh on every call because a host page
-- (Gameplay, the QoL owner pages) can take features over later.
function P.SortQualityOfLifeCategories()
    Initialize()
    if not P.qualityOfLifeSorted then
        table.sort(GROUPS, P.QoLTitleLess)
        for _, category in ipairs(CATEGORIES) do SortCategory(category) end
        SortCategory(V.GameplayCategory)
        P.qualityOfLifeSorted = true
    end
    for _, group in ipairs(GROUPS) do group.pageKey = V.GetFeaturePage(group) end
end
P.QualityOfLifeCategories = CATEGORIES
P.QualityOfLifeSearchFeatures = GROUPS
