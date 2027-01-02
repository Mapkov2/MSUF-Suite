local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local PAGES = { keyAudit = "suite_actionbars", currencyGoals = "suite_bags", keywordAlerts = "suite_chat" }
local function Module(id, title, description)
    B.Module(id, { title = title, description = description, optIn = true,
        defaultEnabled = false, page = PAGES[id] or "suite_qualityOfLife" })
end
Module("keyAudit", "Action and key review", "Review action slots, missing key bindings and overridden keys without changing your bindings.")
B.Section("keyAudit", "key_review", "Action and key review", {
    B.Bool("onlyIssues", "Show only entries that need review", false),
})
Module("currencyGoals", "Currency goals", "Choose a currency, set a target and receive one notice when you reach it or approach its cap.")
B.Section("currencyGoals", "currency_goals", "Currency goals", {
    B.Bool("notifyGoal", "Notify when a currency goal is reached", true),
    B.Bool("notifyCap", "Notify when near a currency cap", true),
    B.Number("capPercent", "Currency cap warning (%)", 90, 50, 100, 5),
})
Module("keywordAlerts", "Chat keyword notices", "Get a notice when chosen words appear in selected chat channels.")
B.Section("keywordAlerts", "keyword_notices", "Chat keyword notices", {
    B.String("words", "Words or phrases, one per line", "", 6500),
    B.String("phraseOptions", "Keyword alert rules", "", 32000),
    B.Bool("party", "Watch party chat", true), B.Bool("raid", "Watch raid chat", true),
    B.Bool("guild", "Watch guild chat"), B.Bool("say", "Watch nearby chat"),
    B.Bool("channels", "Watch public channels"),
    B.Number("cooldown", "Time between notices per phrase (seconds)", 30, 5, 300, 5),
    B.Bool("sound", "Play a sound for matching messages"),
})
NS.SuiteCatalog.keywordAlerts.rules.words.hidden = true
NS.SuiteCatalog.keywordAlerts.rules.phraseOptions.hidden = true
Module("waypointLists", "Saved waypoint lists", "Save named map points and activate the next stop with a click.")
B.Section("waypointLists", "saved_waypoints", "Saved waypoint lists", {
    B.Bool("superTrack", "Track the selected saved waypoint", true),
})
Module("soundProfiles", "Context sound profiles",
    "Choose music, ambience and effects volumes for each activity.")
NS.SuiteCatalog.soundProfiles.cvars = {
    Sound_MusicVolume = true, Sound_AmbienceVolume = true, Sound_SFXVolume = true,
}
-- Muting sound files needs no volume profile: this switch stays on for
-- everyone who used the helper before it existed.
B.Section("soundProfiles", "sound_volumes", "Volume profiles", {
    B.Bool("applyVolumes", "Apply volume profiles", true),
})
-- Battlegrounds and arenas keep the player's own volumes until their profile
-- is switched on (the key pvpProfile, SoundProfiles.lua).
local SOUND_AREAS = {
    { "world", "Open world" }, { "party", "Dungeon" }, { "raid", "Raid" },
    { "pvp", "Battleground and arena", B.Bool("pvpProfile", "Use a profile in battlegrounds and arenas") },
}
for _, area in ipairs(SOUND_AREAS) do
    local rules = {
        B.Number(area[1] .. "Music", "Music volume (%)", 30, 0, 100, 5),
        B.Number(area[1] .. "Ambience", "Ambience volume (%)", 50, 0, 100, 5),
        B.Number(area[1] .. "Effects", "Effects volume (%)", 100, 0, 100, 5),
    }
    if area[3] then table.insert(rules, 1, area[3]) end
    B.Section("soundProfiles", "sound_" .. area[1], area[2], rules)
end
do
    local rules = NS.SuiteCatalog.soundProfiles.rules
    for _, area in ipairs(SOUND_AREAS) do
        local switch = area[3] and area[3].key or "applyVolumes"
        for _, suffix in ipairs({ "Music", "Ambience", "Effects" }) do rules[area[1] .. suffix].enableKey = switch end
    end
    rules.pvpProfile.enableKey = "applyVolumes"
end
-- FileDataIDs handed to MuteSoundFile while the helper runs (SoundProfiles.lua).
local mutedFiles = B.String("mutedFileIDs", "Sound file IDs to mute", "", 2000)
local group1IDs = B.String("muteGroup1IDs", "Sound IDs for group 1", "", 600)
local group2IDs = B.String("muteGroup2IDs", "Sound IDs for group 2", "", 600)
local group3IDs = B.String("muteGroup3IDs", "Sound IDs for group 3", "", 600)
mutedFiles.ids, group1IDs.ids, group2IDs.ids, group3IDs.ids = true, true, true, true
B.Section("soundProfiles", "sound_files", "Muted sound files", {
    B.Tooltip(mutedFiles,
        "Up to 200 IDs separated by commas, listed on wago.tools under Files; remove one to hear it again."),
    B.String("muteGroup1Name", "Name of sound group 1", "", 36),
    group1IDs,
    B.Bool("muteGroup1", "Mute sound group 1", false),
    B.String("muteGroup2Name", "Name of sound group 2", "", 36),
    group2IDs,
    B.Bool("muteGroup2", "Mute sound group 2", false),
    B.String("muteGroup3Name", "Name of sound group 3", "", 36),
    group3IDs,
    B.Bool("muteGroup3", "Mute sound group 3", false),
})

-- The history runs in the shared runtime addon (MSUF_Suite_Modules/SuiteNotices.lua);
-- naming Quality of Life here would load that whole addon for it.
local Shared = NS.CatalogBuild.ForAddon("MSUF_Suite_Modules")
Shared.Module("notificationHistory", { title = "Suite notice history",
    description = "Keep a bounded local history of Suite notices, combine repeats and open the related settings.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife" })
Shared.Section("notificationHistory", "notice_history", "Suite notice history", {
    Shared.Number("limit", "Maximum saved notices", 60, 10, 100, 10),
    Shared.Number("mergeSeconds", "Combine repeated notices within (seconds)", 60, 5, 300, 5),
})
Shared.Module("worldQuestTab", { title = "World quests",
    description = "Browse world quests and their rewards for the area shown on your map.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function() return not NS.Client.isForever, "Available only in Retail" end,
})
Shared.Section("worldQuestTab", "world_quest_tab", "World quests", {
    Shared.Bool("hideRaces", "Hide skyriding races", false),
    Shared.Bool("markNewQuests", "Mark new quests since the last visit this session", false),
})
