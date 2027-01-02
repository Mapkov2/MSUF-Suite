local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local Number, Bool, Choice = B.Number, B.Bool, B.Choice

B.Module("groupDeathAlert", {
    title = "Group death alert",
    description = "Reports group member deaths in chat during combat.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    editElement = "notice",
})
B.Section("groupDeathAlert", "group_death_alert", "Group death alert", {
    Bool("includePlayer", "Include your own death"),
    Bool("chat", "Show deaths in local chat", true),
    B.Tooltip(Bool("screen", "Show deaths on screen"),
        "Large red death notices with a skull appear near the center of the screen, including during combat."),
    Bool("sound", "Play a sound for group deaths"),
    B.Font("font", "Font"),
    B.Color("textColor", "Text color", "ff3333"),
    Number("scale", "On-screen notice scale (%)", 100, 50, 200, 5),
    Choice("point", "Anchor on screen", 5, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", 55, -3000, 3000),
})
B.TextStyle("groupDeathAlert", "group_death_alert", "Group death alert", 100)
do
    local rules = NS.SuiteCatalog.groupDeathAlert.rules
    rules.fontShadowDistance.default = 2
    for _, key in ipairs({ "font", "textColor", "fontOutline", "fontRendering", "fontShadow" }) do
        rules[key].enableKey = "screen"
    end
    -- MSUF Edit Mode places the on-screen notice; the position stays for its
    -- mover, profile import and undo.
    for _, key in ipairs({ "point", "x", "y" }) do rules[key].hidden = true end
    rules.scale.enableKey = "screen"
end

B.Module("releaseProtection", {
    title = "Release spirit protection",
    description = "Require a held modifier key before clicking Release Spirit in the death dialog.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
})
B.Section("releaseProtection", "release_protection", "Release spirit protection", {
    Choice("modifier", "Hold to release", 1, { "Shift", "Ctrl", "Alt" }),
    Bool("openWorld", "Protect release in the open world", true),
    Bool("party", "Protect release in dungeons and delves", true),
    Bool("raid", "Protect release in raids", true),
    Bool("pvp", "Protect release in battlegrounds and arenas", true),
})

B.Module("groupFinderLocations", {
    title = "Group Finder locations",
    description = "Show the group leader's area in Group Finder rows, outside instances and combat.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if not NS.Client.isForever then return false, "Group Finder locations are available only in WoW Forever" end
        return true
    end,
})

B.Module("groupFinderDoubleClick", {
    title = "Group Finder double-click",
    description = "Double-click a search result to open Blizzard's normal application dialog.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Group Finder double-click is available only in Retail" end
        return true
    end,
})

B.Section("groupFinderDoubleClick", "group_finder_double_click", "Group Finder double-click", {
    B.Tooltip(B.Automation(Bool("quickApply", "Sign up on double-click")),
        "Hold Shift while double-clicking to open the application dialog instead."),
    B.Tooltip(Bool("showNote", "Show a saved note beside the dialog"),
        "Shows your saved note beside Blizzard's application dialog."),
    B.String("noteName1", "Name of template 1", "", 24),
    B.String("note", "Saved application note", "", 63),
    B.String("noteName2", "Name of template 2", "", 24),
    B.String("note2", "Application note 2", "", 63),
    B.String("noteName3", "Name of template 3", "", 24),
    B.String("note3", "Application note 3", "", 63),
    B.Tooltip(B.Bool("exportNote", "Include saved notes in exports", false), "Includes all three templates and their names."),
})
-- A typed note is the player's own text; ProfileIO exports it only when the
-- player chose to. The choice itself stays with this profile.
local groupFinder = NS.SuiteCatalog.groupFinderDoubleClick
groupFinder.rules.note.personal, groupFinder.rules.exportNote.personal = true, true
for _, key in ipairs({ "note2", "note3", "noteName1", "noteName2", "noteName3" }) do groupFinder.rules[key].personal = true end
groupFinder.personalExport = "exportNote"

B.Module("groupFinderApplicantSort", {
    title = "Mythic+ applicant score sorting",
    description = "Show a Mythic+ applicant list sorted by average member dungeon score.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Applicant score sorting is available only in Retail" end
        return true
    end,
})

B.Module("mythicAutoQueue", {
    title = "Mythic+ auto queue",
    description = "Confirm Mythic+ role checks automatically and remind you of active invitations.",
    optIn = true, automation = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Mythic+ Auto Queue is available only in Retail" end
        return true
    end,
})
B.Section("mythicAutoQueue", "mythic_auto_queue", "Mythic+ auto queue", {
    Bool("roleCheck", "Automatically confirm Mythic+ role checks", true),
    Bool("invites", "Remind me to accept Mythic+ invitations", true),
})

B.Module("groupFinderExitReminder", {
    title = "Active application reminder",
    description = "Show a local reminder when you leave group listings with active applications.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Group listing reminders are available only in Retail" end
        return true
    end,
})

B.Module("trustedPartyInvites", {
    title = "Trusted party invites",
    description = "Accept ordinary party invites from selected friends or guild members.",
    optIn = true, automation = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Trusted party invites are available only in Retail" end
        return true
    end,
})
B.Section("trustedPartyInvites", "trusted_invites", "Trusted party invites", {
    Bool("battleNet", "Accept Battle.net friends", true),
    Bool("wowFriends", "Accept WoW friends", true),
    Bool("guild", "Accept guild members"),
})

B.Module("autoResponses", {
    title = "Automatic responses",
    description = "Accept summons and resurrections, decline duels and invites from strangers, out of combat.",
    optIn = true, automation = true, defaultEnabled = false, page = "suite_qualityOfLife",
})
B.Section("autoResponses", "auto_responses", "Automatic responses", {
    B.Tooltip(B.Automation(Bool("acceptSummon", "Accept summons")),
        "A summon that skips a starting area stays yours to answer."),
    B.Tooltip(B.Automation(Bool("acceptResurrect", "Accept resurrections")),
        "During a boss encounter, or while Blizzard makes you wait, the dialog stays yours."),
    B.Tooltip(B.Automation(Bool("declineDuel", "Decline duel requests")),
        "In combat the request stays yours to answer."),
    B.Automation(Bool("declinePetDuel", "Decline pet battle duel requests")),
    B.Tooltip(B.Automation(Bool("declineInvite", "Decline party invites from strangers")),
        "Never declines friends or guild members, nor invites that ask for a role."),
    Bool("report", "Show a chat line for each response", true),
})

B.Module("groupRaidShortcuts", {
    title = "Raid shortcuts",
    description = "Open Blizzard's raid tools, start a pull countdown, or mark one party tank or healer.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    editElement = "tools",
})
B.Module("bonusRollReminder", {
    title = "Bonus roll reminder", description = "Show unearned bonus rolls on entering a seasonal raid or dungeon outside Mythic+.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Available only in Retail" end
        return true
    end,
})
B.Section("bonusRollReminder", "bonus_roll_reminder", "Bonus roll reminder", {})

local function RaidMarker(key, label, default)
    -- Blizzard raid-target IDs; keep this order for existing saved profiles.
    local rule = Choice(key, label, default, { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" })
    rule.choiceIcons = {}
    for index = 1, #rule.choices do
        rule.choiceIcons[index] = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index
    end
    return rule
end
B.Section("groupRaidShortcuts", "raid_shortcuts", "Raid shortcuts", {
    Bool("showPanel", "Show the collapsible raid tools panel"),
    Bool("panelCompact", "Compact raid control tab"),
    Number("panelPullSeconds", "Pull countdown (seconds)", 10, 1, 60, 1),
    Number("panelColumns", "Panel columns", 3, 1, 3, 1),
    Number("panelScale", "Raid tools scale (%)", 100, 60, 160, 5),
    Choice("panelPoint", "Anchor on screen", 5, NS.AnchorLabels),
    Number("panelX", "Raid tools horizontal position", 0, -4000, 4000),
    Number("panelY", "Raid tools vertical position", 160, -3000, 3000),
    RaidMarker("tankMarker", "Tank raid marker", 4),
    RaidMarker("healerMarker", "Healer raid marker", 6),
    B.Automation(Bool("autoMarkTank", "Automatically mark the party tank")),
    B.Automation(Bool("autoMarkHealer", "Automatically mark the party healer")),
})
do
    local rules = NS.SuiteCatalog.groupRaidShortcuts.rules
    for _, key in ipairs({ "panelCompact", "panelPullSeconds", "panelColumns", "panelScale", "panelPoint", "panelX", "panelY" }) do
        rules[key].enableKey = "showPanel"
    end
    -- MSUF Edit Mode's popup sets X and Y; the screen anchor keeps its row (the popup does not offer it).
    rules.panelX.hidden, rules.panelY.hidden = true, true
end

if not NS.Client.isForever then
    B.Section("groupRaidShortcuts", "vantus_check", "Vantus runes", {
        Bool("vantus", "Vantus rune check (/msufvantus)"),
    })
end

B.Module("keystoneReadyCheck", {
    title = "Keystone ready check and countdown",
    description = "Add ready check and countdown buttons below the keystone window.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Keystone preparation is available only in Retail" end
        return true
    end,
})
B.Section("keystoneReadyCheck", "keystone_preparation", "Keystone preparation", {
    Number("countdownSeconds", "Left-click countdown (seconds)", 10, 1, 60, 1),
    Number("shortCountdownSeconds", "Right-click countdown (seconds)", 5, 1, 60, 1),
})

B.Module("mythicKeyShare", {
    title = "Keystone command",
    description = "Show or share your key with /keys; /keys group requests keys from Suite users in your group.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Keystone sharing is available only in Retail" end
        return true
    end,
})

B.Section("mythicKeyShare", "keystone_command", "Keystone overview", {
    B.Tooltip(B.Automation(Bool("insertKey", "Insert your keystone at the pedestal")),
        "Hold Shift while opening the pedestal to skip it."),
    B.Tooltip(Bool("otherAddons", "Also read keys from other keystone addons", true),
        "Also asks LibKeystone or LibOpenRaid, so players without the Suite are listed."),
    B.Font("font", "Font"),
    Number("fontSize", "Keystone text size", 14, 10, 20, 1),
    B.Color("textColor", "Text color", "ffffff"),
    B.Color("statusColor", "Status", "ffffff"),
    Number("windowScale", "Keystone window scale (%)", 100, 60, 160, 5),
})
B.TextStyle("mythicKeyShare", "keystone_command", "Keystone overview", 70)

B.Module("delveSolePower", {
    title = "Single Delve power",
    description = "Automatically choose a Delve power when exactly one safe option is available.",
    optIn = true, automation = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Delve power choices are available only in Retail" end
        return true
    end,
})

B.Module("mythicResetReminder", {
    title = "Mythic+ reset reminder",
    description = "Show a local reminder when Blizzard reports a Mythic+ reset.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Mythic+ reset reminders are available only in Retail" end
        return true
    end,
})

B.Section("mythicResetReminder", "mythic_reset", "Instance reset notices", {
    B.Tooltip(B.Automation(Bool("announceReset", "Announce instance resets to the group")),
        "Only a reset Blizzard confirms after your own request."),
})

B.Module("groupBloodlust", {
    title = "Bloodlust lockout",
    description = "Show your Bloodlust exhaustion or ready state while grouped.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Bloodlust lockout is available only in Retail" end
        return true
    end,
    editElement = "lockout",
})
B.Section("groupBloodlust", "bloodlust_lockout", "Bloodlust lockout", {
    Bool("onlyWhenLocked", "Show only while exhausted"),
    B.Font("font", "Font"),
    B.Color("textColor", "Label text color", "", function()
        return NS.RGB(NS.QoLCardPalette.Style(NS.Suite.Config("groupBloodlust")).muted)
    end),
    B.Color("lockedColor", "Locked", "ffa64d"),
    B.Color("readyColor", "Ready", "61e08c"),
    Number("width", "Display width", 172, 160, 350),
    Number("height", "Display height", 42, 42, 80),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    Choice("point", "Anchor on screen", 5, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", 120, -3000, 3000),
})
B.TextStyle("groupBloodlust", "bloodlust_lockout", "Bloodlust lockout")
NS.AddQoLVisualStyle("groupBloodlust", "bloodlust_lockout", "Bloodlust lockout")
for _, key in ipairs({ "point", "x", "y" }) do
    NS.SuiteCatalog.groupBloodlust.rules[key].hidden = true
end

B.Module("dungeonPortals", {
    title = "Dungeon portals", page = "suite_qualityOfLife", optIn = true, defaultEnabled = false,
    description = "Learned dungeon teleports beside the minimap, with an optional group-join suggestion.",
    available = function()
        if NS.Client.isForever then return false, "Dungeon portals are available only in Retail" end
        return true
    end,
})
-- Which learned portals the minimap flyout and the DataText portal and
-- travel menus list (MSUF_Suite_QualityOfLife/DungeonPortals.lua). Saved
-- profiles store the choice index, so this order never changes.
NS.DungeonPortalSet = { ALL = 1, SEASON = 2, CUSTOM = 3 }
B.Section("dungeonPortals", "dungeon_portals", "Dungeon portals", {
    B.Tooltip(Choice("portalSet", "Portals to show", NS.DungeonPortalSet.SEASON,
        { "All learned portals", "Current season", "Custom set" }),
        "Current season follows the game; an empty custom set lists every learned portal."),
    Bool("showMinimap", "Show dungeon portals beside the minimap", true),
    Bool("travelHearths", "Show Hearthstones in the portal menu", false),
    Bool("favoriteHearths", "Prefer favorite Hearthstones", true),
    Number("flyoutScale", "Dungeon portal flyout scale (%)", 100, 60, 160, 5),
    Bool("joinPopup", "Suggest a portal when joining a dungeon group"),
    Number("popupScale", "Dungeon portal suggestion scale (%)", 100, 60, 160, 5),
    -- Spell IDs, set through the portal picker (Options Pages/ComfortPickers.lua).
    B.String("customPortals", "Custom portal set", "", 1200),
})
NS.SuiteCatalog.dungeonPortals.rules.favoriteHearths.enableKey = "travelHearths"
NS.SuiteCatalog.dungeonPortals.rules.customPortals.hidden = true
