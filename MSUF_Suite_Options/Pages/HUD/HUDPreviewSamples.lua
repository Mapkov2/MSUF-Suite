local _, P = ...
local V, Tr, Art = P.HUDPreview, P.Tr, P.Suite.AnnouncementArt
local DrawText, Fill, Color, Tag, Area = V.Label, V.Fill, V.Color, V.Tag, V.Area
local WHITE, TEXT, MUTED = { .96, .97, .99 }, { .95, .96, .98 }, { .78, .81, .85 }
local GREEN = { .39, .86, .54 }
V.Choices = {
    objectives = { { "quests", "QUESTS" }, { "world", "WORLD QUESTS" }, { "scenario", "SCENARIO" },
        { "achievements", "ACHIEVEMENTS" }, { "collectibles", "COLLECTIBLES" }, { "zone", "ZONE EVENT" },
        { "focused", "FOCUSED" }, { "campaign", "CAMPAIGN" }, { "important", "IMPORTANT" },
        { "complete", "READY TO TURN IN" }, { "bonus", "BONUS OBJECTIVES" } },
    runSummary = { { "raid", "Preview raid result" } },
    announcements = { { "zone", "Zone and subzone" }, { "quest", "Quest accepted and completed" }, { "achievement", "Achievements" },
        { "level", "Level up" }, { "scenario", "Scenario complete" }, { "notice", "Other events" } },
    questProgress = { { "progress", "Progress" }, { "complete", "Completed objectives" }, { "stack", "Multiple notices" } },
    afkScreen = { { "character", "Character" } },
}
if not P.Suite.Client.isForever then
    V.Choices.runSummary[#V.Choices.runSummary + 1] = { "mythic", "Preview Mythic+ result" }
    for _, choice in ipairs({ { "travelersLog", "TRAVELER'S LOG" }, { "endeavors", "ENDEAVORS" },
        { "recipes", "PROFESSIONS" }, { "mythic", "MYTHIC+" }, { "mythicLate", "MYTHIC+ OVER TIME" } }) do
        V.Choices.objectives[#V.Choices.objectives + 1] = choice
    end
end
V.Choices.objectives[#V.Choices.objectives + 1] = { "raid", "RAID" }
-- The heading, color setting, default color and show setting of each group;
-- the colors match MSUF_Suite_HUD/ObjectivesTracker.lua. Tracked recipes
-- are headed by Blizzard's own profession tracker header there.
local TRACKER_GROUPS = {
    quests = { "QUESTS", "questsColor", { .91, .92, .95 } },
    world = { "WORLD QUESTS", "worldColor", { .73, .58, .94 }, "showWorldQuests" },
    scenario = { "SCENARIO", "scenarioColor", { .39, .64, .90 }, "showScenario" },
    achievements = { "ACHIEVEMENTS", "achievementsColor", { .83, .62, .38 }, "showAchievements" },
    collectibles = { "COLLECTIBLES", "achievementsColor", { .93, .66, .40 }, "showCollectibles" },
    zone = { "ZONE EVENT", "scenarioColor", { .45, .72, .95 }, "showZoneEvents" },
    travelersLog = { "TRAVELER'S LOG", "questsColor", { .60, .82, .70 }, "showTravelersLog" },
    endeavors = { "ENDEAVORS", "questsColor", { .86, .60, .72 }, "showEndeavors" },
    focused = { "FOCUSED", "focusedColor", { .98, .84, .42 } },
    campaign = { "CAMPAIGN", "campaignColor", { .98, .76, .32 } },
    important = { "IMPORTANT", "importantColor", { .94, .52, .79 } },
    complete = { "READY TO TURN IN", "completeGroupColor", { .39, .86, .54 }, "groupReadyQuests" },
    bonus = { "BONUS OBJECTIVES", "bonusColor", { .47, .82, .80 }, "showBonus" },
    recipes = { PROFESSIONS_TRACKER_HEADER_PROFESSION or "PROFESSIONS", "recipesColor", { .91, .92, .95 }, "showRecipes" },
}
-- The Mythic+ and raid views of the tracker (HUDPreviewViews.lua).
V.Views = {}
-- The group underline is as tall as the tracker draws it.
local UNDERLINE_HEIGHT = 1

-- The sample countdown ticks with the preview's clock (HUDPreviewTools.lua: one repaint a second).
local COUNTDOWN = 154
local function Countdown(ui)
    local left = COUNTDOWN - (ui.clock or 0) % COUNTDOWN
    return string.format("%d:%02d", math.floor(left / 60), left % 60)
end

-- The tracker heading with its title and entry count; returns the next row.
-- Every drawn element is tagged with its HUDPreviewMeta handle (V.Tag): its hit target covers it.
local function Header(ui, title, count)
    local c, width = ui.config, ui.config.width
    if not c.showHeader then return -12 end
    Tag(ui, "heading")
    DrawText(ui, Tr(title), 11, -7, width - 40, c.titleSize, { Color(c, "titleColor", WHITE, "title") })
    DrawText(ui, Tr(count), width - 56, -10, 45, c.sectionSize, { Color(c, "mutedColor", MUTED, "muted") })
        :SetJustifyH("RIGHT")
    Fill(ui, 11, -33, width - 22, 1, { Color(c, "dividerColor", MUTED, "borderSoft") }, .35)
    return -46
end

local function DrawQuestObjective(ui, label, progress, y, color)
    local c = ui.config
    if c.questProgressColumn then
        local inset = c.questIconStyle == 1 and 25 or 38
        DrawText(ui, label, inset, y, c.width - inset - 64, c.objectiveSize, color)
        DrawText(ui, progress, c.width - 64, y, 52, c.objectiveSize, color):SetJustifyH("RIGHT")
    else
        DrawText(ui, progress .. "  " .. label, 28, y, c.width - 42, c.objectiveSize, color)
    end
end

-- The quest item button of a quest entry (MSUF_Suite_HUD/ObjectivesTracker.lua PaintRowWidgets): 22 px, the
-- rightmost row widget (4 px inside the row, which is 7 px inside the tracker), centred on the title row;
-- the timer and the collapse mark move 27 px left of it. Quests, world quests and bonus objectives carry
-- items (ObjectivesDetails.lua ITEM_SOURCES); a ready quest usually hides its item.
local ITEM_GROUPS = { quests = true, world = true, focused = true, campaign = true, important = true, bonus = true }
local ITEM_SIZE, ITEM_STEP, ITEM_ICON = 22, 27, "Interface\\Icons\\INV_Misc_Bag_10"
local function QuestItem(ui, id, y)
    local c = ui.config
    if c.showQuestItems == false or not ITEM_GROUPS[id] then return 0 end
    Tag(ui, "questItem")
    V.Icon(ui, ITEM_ICON, c.width - 11 - ITEM_SIZE, y - (c.entrySize + 4) / 2 + ITEM_SIZE / 2, ITEM_SIZE)
    return ITEM_STEP
end

-- One group: its heading in the group color, an entry and its objectives.
-- Rows carry a stripe in the group color or, with group underlines on, a line
-- under the heading.
local function Group(ui, group, y, id)
    local c, width = ui.config, ui.config.width
    local compact = c.compactQuestRows
    local color = { Color(c, group[2], group[3]) }
    local top = y
    Tag(ui, "groupHeading")
    DrawText(ui, Tr(group[1]), 11, y, width - (compact and 42 or 22), c.sectionSize, color)
    if compact then DrawText(ui, "-", width - 26, y, 10, c.sectionSize, color) end
    y = y - (compact and math.max(18, c.sectionSize + 6) or c.sectionSize + 14)
    if c.groupUnderlines then
        Tag(ui, id)
        Fill(ui, 13, y + UNDERLINE_HEIGHT, width - 17, UNDERLINE_HEIGHT, { P.RGB(c.dividerColor) }, .55)
    end
    local text = { Color(c, "textColor", TEXT, "text") }
    local symbol = c.questIconStyle == 1 and "" or c.questIconStyle == 2 and "! "
        or "|TInterface\\GossipFrame\\AvailableQuestIcon:16:16|t "
    local titleColor = group == TRACKER_GROUPS.focused and c.focusedTitleColor and color or text
    local hasInlineTimer = compact and c.showTimers
    local item = QuestItem(ui, id, y)
    local inset = (compact and 52 or 36) + (hasInlineTimer and 52 or 0) + item
    Tag(ui, "questTitle")
    DrawText(ui, symbol .. Tr("Example Quest"), 18, y, width - inset, c.entrySize, titleColor)
    if compact then DrawText(ui, "-", width - (hasInlineTimer and 78 or 26) - item, y, 10, c.entrySize, color) end
    if hasInlineTimer then
        Tag(ui, "countdown")
        DrawText(ui, Countdown(ui), width - 58 - item, y, 44, c.objectiveSize, { Color(c, "mutedColor", MUTED, "muted") })
            :SetJustifyH("RIGHT")
    end
    y = y - (compact and math.max(23, c.entrySize + 8) or c.entrySize + 9)
    local entryBottom = y
    local lineHeight = compact and math.max(16, c.objectiveSize + 5) or c.objectiveSize + 7
    Tag(ui, "objective")
    DrawQuestObjective(ui, Tr("Collect supplies"), "3/8", y, { Color(c, "mutedColor", MUTED, "muted") })
    y = y - lineHeight
    if not c.hideCompletedObjectives then
        DrawQuestObjective(ui, Tr("Defeat enemies"), "5/5", y,
            { Color(c, "completeColor", { .49, .75, .53 }) })
        y = y - lineHeight
    end
    if c.showTimers and not hasInlineTimer then
        Tag(ui, "countdown")
        DrawText(ui, Countdown(ui), 28, y, width - 42, c.objectiveSize, { Color(c, "mutedColor", MUTED, "muted") })
        y = y - lineHeight
    end
    if not c.groupUnderlines then
        Tag(ui, id)
        Fill(ui, 2, top + 2, 2, top + 2 - entryBottom, color, .95)
        Fill(ui, 2, entryBottom, 2, entryBottom - y, color, .35)
    end
    -- The group's block (its color and switch) under its texts.
    Area(ui, id, 0, top + 2, width, top + 2 - y)
    return y
end

-- The Mythic+ and raid views exist only while their switch is on; an off
-- view falls back to the regular tracker, as the game shows it then.
local VIEW_SWITCH = { mythic = "showMythicPlus", mythicLate = "showMythicPlus", raid = "showRaid" }

local function Tracker(ui, mode)
    local c, width = ui.config, ui.config.width
    local view = V.Views[mode]
    if view and not c[VIEW_SWITCH[mode]] then view = nil end
    local y = Header(ui, view and view.title or "OBJECTIVES", view and view.count or "1")
    local id = TRACKER_GROUPS[mode] and mode or "quests"
    local group = TRACKER_GROUPS[id]
    if view then
        y = view.draw(ui, y)
    elseif not group[4] or c[group[4]] then
        y = Group(ui, group, y, id)
    end
    local height = math.min(c.height, math.max(70, -y + 10))
    Tag(ui, "tracker")
    local background = Fill(ui, 0, 0, width, height,
        { Color(c, "backgroundColor", { .035, .039, .047 }, "surface") }, c.backgroundOpacity / 100)
    background:SetDrawLayer("BACKGROUND", -1)
    return width, height
end

-- The runtime's value separator (MSUF_Suite_HUD/RunSummary.lua).
local SEPARATOR = "  -  "
local function ResultRows(c, mode)
    local rows = {}
    local function Add(key, label, value) if c[key] then rows[#rows + 1] = { Tr(label), value, "row" .. key:sub(5) } end end
    if mode == "mythic" then
        Add("showDuration", "Run time", "23:42")
        Add("showTimer", "Timer", Tr("In time") .. SEPARATOR .. "-6:18")
        Add("showDeaths", "Deaths", "2")
        Add("showPenalty", "Time penalty", "+0:10")
        Add("showUpgrades", "Keystone", Tr("+%d upgrades"):format(2))
        Add("showScore", "Rating", "+18")
        Add("showRecord", "Record", Tr("New dungeon record"))
    else
        Add("showDuration", "Kill time", "4:34")
        Add("showBest", "Fastest kill", "4:34" .. SEPARATOR .. Tr("New best"))
        Add("showGroupSize", "Group size", "20")
        Add("showKills", "Kills recorded", "1")
    end
    return rows
end

-- The Mythic+ card's party table and history buttons (Retail; MSUF_Suite_HUD/RunSummaryParty.lua and
-- RunSummary.lua): the runtime's own sample party, its columns by the detail level, its row height; the
-- history buttons of a recorded run.
local PARTY_COLUMNS = { { "Character", 132, 2 }, { "Build", 128, 2 }, { "Score", 98, 2 }, { "Damage", 148, 3 },
    { "Taken", 76, 3 }, { "Kicks", 54, 3 }, { "Deaths", 56, 3 }, { "Loot", 210, 4 } }
local PARTY_SIZE, HISTORY = 5, { "Previous run", "Next run", "Delete run" }
local function PartyColumns(c, mode)
    local level, columns, width = tonumber(c.partyDetails) or 3, {}, 0
    if mode ~= "mythic" or P.Suite.Client.isForever or level <= 1 then return columns, 0 end
    for _, column in ipairs(PARTY_COLUMNS) do
        if column[3] <= level then columns[#columns + 1], width = column, width + column[2] end
    end
    return columns, width + 36
end

local function Amount(value) return tostring(AbbreviateLargeNumbers(math.floor(value + .5))) end

-- The runtime preview's players (RunSummary.lua PreviewResult), one cell text per column. The build cell shows
-- the item level alone, as the runtime shows a player whose specialization is unknown (the preview's dash
-- placeholder is a glyph the menu fonts may lack).
local function PartyCell(index, column)
    local dps = 58000 - index * 6000
    if column == 1 then return Tr("Player %d"):format(index) end
    if column == 2 then return tostring(220 + index) end
    if column == 3 then return string.format("%.0f (%+.0f)", 2100 + index * 35, 18) end
    if column == 4 then return Tr("%s  (%s/s)"):format(Amount(1422 * dps), Amount(dps)) end
    if column == 5 then return Amount(2400000 + index * 320000) end
    if column == 6 then return tostring(14 - index * 2) end
    if column == 7 then return index == 3 and "2" or "0" end
    return "|TInterface\\Icons\\INV_Misc_QuestionMark:18|t"
end

local function Party(ui, columns, top, color)
    local c = ui.config
    if #columns == 0 then return top end
    local rowHeight = tonumber(c.playerRowHeight) or 25
    -- With the loot column (the last detail level) a row is at least as tall as its loot icon line.
    if #columns == #PARTY_COLUMNS then rowHeight = math.max(rowHeight, 28) end
    Tag(ui, "party")
    local x = 18
    -- The columns are the first ones of PARTY_COLUMNS (each detail level adds the next ones).
    for index, column in ipairs(columns) do
        DrawText(ui, Tr(column[1]), x, top, column[2] - 5, 10, WHITE)
        for player = 1, PARTY_SIZE do
            DrawText(ui, PartyCell(player, index), x, top - player * rowHeight, column[2] - 5,
                math.min(13, c.detailSize or 14), color)
        end
        x = x + column[2]
    end
    Area(ui, "party", 18, top, x - 18, (PARTY_SIZE + 1) * rowHeight)
    return top - (PARTY_SIZE + 1) * rowHeight - 8
end

-- The three history buttons along the card's bottom edge (110 x 26 each, 12 px text).
local function History(ui, height)
    local top = -(height - 34)
    Tag(ui, "history")
    for index, label in ipairs(HISTORY) do
        DrawText(ui, Tr(label), 14 + (index - 1) * 115, top - 5, 110, 12, WHITE):SetJustifyH("CENTER")
    end
    Area(ui, "history", 14, top, 340, 26)
end

local function Summary(ui, mode)
    local c = ui.config
    local columns, tableWidth = PartyColumns(c, mode)
    local width = math.max(c.width, tableWidth)
    local title = { Color(c, "titleColor", WHITE) }
    local text = { Color(c, "textColor", { .88, .92, .97 }, "text") }
    local accent = { Color(c, "accentColor", GREEN) }
    Tag(ui, "title")
    DrawText(ui, Tr(mode == "mythic" and "MYTHIC+ COMPLETE" or "RAID BOSS DEFEATED"), 18, -17, width - 62, c.titleSize,
        title, "title")
    local subtitle = mode == "mythic" and string.format(Tr("Example Dungeon  +%d"), 15)
        or Tr("Example Boss") .. SEPARATOR .. Tr("Mythic")
    Tag(ui, "accent")
    DrawText(ui, subtitle, 18, -51, width - 36, c.detailSize, accent, "subtitle")
    local y = -91
    local labelWidth = math.floor(math.max(95, math.min(142, c.width * .38)))
    for _, row in ipairs(ResultRows(c, mode)) do
        Tag(ui, row[3])
        DrawText(ui, row[1], 18, y, labelWidth, c.detailSize, text)
        DrawText(ui, row[2], 26 + labelWidth, y, width - labelWidth - 44, c.detailSize, title):SetJustifyH("RIGHT")
        y = y - math.max(27, c.detailSize + 6)
    end
    if y < -91 then Area(ui, "rows", 0, -91, width, -91 - y) end
    y = Party(ui, columns, y - 6, text)
    local recorded = mode == "mythic" and not P.Suite.Client.isForever
    local height = -y + (recorded and 46 or 12)
    if recorded then History(ui, height) end
    Tag(ui, "card")
    Fill(ui, 0, 0, width, height, { Color(c, "backgroundColor", { .05, .07, .10 }, "surface") }, c.backgroundOpacity / 100)
    Tag(ui, "accent")
    Fill(ui, 0, 0, width, 3, accent)
    return width, height
end

-- One banner of each kind, including an unrestricted zone without a subzone.
-- The runtime's painter draws it (MSUF_Suite/Core/AnnouncementArt.lua).
local ANNOUNCEMENTS = {
    zone = { title = "Example Zone", subtitle = "NEW AREA" },
    quest = { title = "Example Quest", subtitle = "QUEST COMPLETE" },
    achievement = { title = "Example Achievement", subtitle = "ACHIEVEMENT EARNED" },
    level = { title = "LEVEL %d" },
    scenario = { title = "SCENARIO COMPLETE", subtitle = "Example Scenario" },
    notice = { title = "Example Event", subtitle = "Example Dungeon" },
}
local SAMPLE_LEVEL = 28
-- Each banner type's switch, in sample order. An off type never shows a
-- banner, so its sample falls back to the first type that is on; with every
-- type off the game shows none, and neither does the preview.
local TYPE_SWITCH = { { "zone", "zone" }, { "quest", "quests" }, { "achievement", "achievements" },
    { "level", "level" }, { "scenario", "scenario" }, { "notice", "eventToasts" } }
local function SampleKind(c, mode)
    local kind = ANNOUNCEMENTS[mode] and mode or "zone"
    for _, entry in ipairs(TYPE_SWITCH) do
        if entry[1] == kind and c[entry[2]] ~= false then return kind end
    end
    for _, entry in ipairs(TYPE_SWITCH) do
        if c[entry[2]] ~= false then return entry[1] end
    end
end

local function Announcement(ui, mode)
    local kind = SampleKind(ui.config, mode)
    local art = ui.bannerArt
    ui.bannerKind = kind
    if not kind then
        Art.Clear(art)
        ui.levelDetails = nil
        return Art.WIDTH, Art.HEIGHT
    end
    local sample = ANNOUNCEMENTS[kind]
    local level = kind == "level"
    local title = Tr(sample.title)
    local subtitle
    if level then
        title = title:format(SAMPLE_LEVEL)
        local gains = Art.LevelGains(38, 24, 1, 0, 1, 2, 3, 2, P.Suite.Client.isForever and 1 or nil)
        subtitle = Art.LevelDetails(ui.config, gains)
    elseif kind ~= "zone" or not ui.config.hideNewAreaSubtitle then
        subtitle = Tr(sample.subtitle)
    end
    Art.Theme(art, ui.config, V.Skin(), level)
    Art.Show(art, ui.config, kind, title, subtitle)
    ui.levelDetails = level and subtitle or nil
    return Art.WIDTH, art.cleanLevel and Art.LEVEL_HEIGHT or Art.HEIGHT
end

V.Render = { objectives = Tracker, runSummary = Summary, announcements = Announcement }

-- Whether a Sample menu choice shows anything with these settings: the menu lists only what is on
-- (HUDPreviewTools.lua), as the game shows no tracker group, banner type or notice that is off.
function V.SampleOn(id, c, value)
    if id == "objectives" then
        if VIEW_SWITCH[value] then return c[VIEW_SWITCH[value]] and true or false end
        local group = TRACKER_GROUPS[value]
        return not (group and group[4]) or c[group[4]] and true or false
    elseif id == "announcements" then
        for _, entry in ipairs(TYPE_SWITCH) do
            if entry[1] == value then return c[entry[2]] ~= false end
        end
    elseif id == "questProgress" then
        if value == "complete" then return c.showCompleted and true or false end
        if value == "stack" then return (tonumber(c.maxNotices) or 1) > 1 end
    end
    return true
end
