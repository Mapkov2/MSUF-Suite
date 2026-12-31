local _, P = ...
local V, Tr, Art = P.HUDPreview, P.Tr, P.Suite.AnnouncementArt
local DrawText, Fill, Color, Tag, Area = V.Label, V.Fill, V.Color, V.Tag, V.Area
local WHITE, TEXT, MUTED = { .96, .97, .99 }, { .95, .96, .98 }, { .78, .81, .85 }
V.Choices = {
    objectives = { { "quests", "QUESTS" }, { "world", "WORLD QUESTS" }, { "scenario", "SCENARIO" },
        { "achievements", "ACHIEVEMENTS" }, { "collectibles", "COLLECTIBLES" }, { "zone", "ZONE EVENT" },
        { "focused", "FOCUSED" }, { "campaign", "CAMPAIGN" }, { "important", "IMPORTANT" },
        { "complete", "READY TO TURN IN" }, { "bonus", "BONUS OBJECTIVES" } },
    announcements = { { "zone", "Zone and subzone" }, { "quest", "Quest accepted and completed" }, { "achievement", "Achievements" },
        { "level", "Level up" }, { "scenario", "Scenario complete" }, { "notice", "Other events" } },
    questProgress = { { "progress", "Progress" }, { "complete", "Completed objectives" }, { "stack", "Multiple notices" } },
    afkScreen = { { "character", "Character" } },
}
if not P.Suite.Client.isForever then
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

function V.TrackerColor(id)
    local group = TRACKER_GROUPS[id]
    return Color(P.S.Config("objectives"), group[2], group[3])
end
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
    local shown = c.showHeader or title == "RAID"
    P.Suite.PaintTrackerHeading(ui.canvas, c, shown)
    if not shown then return -12 end
    Tag(ui, "heading")
    DrawText(ui, Tr(title), 11, -7, width - 40, c.titleSize, { Color(c, "titleColor", WHITE, "title") })
    DrawText(ui, Tr(count), width - 56, -10, 45, c.sectionSize, { Color(c, "mutedColor", MUTED, "muted") })
        :SetJustifyH("RIGHT")
    local bottom = math.max(33, c.titleSize + 16)
    if P.Suite.HeadingStyled(c) then Area(ui, "heading", 0, 0, width, bottom) end
    if (c.headerLine or 1) == 1 and ((c.headerOpacity or 0) == 0 or not c.headerAccent) then
        Fill(ui, 11, -bottom, width - 22, 1, { Color(c, "dividerColor", MUTED, "borderSoft") }, .35)
    end
    return -bottom - 13
end

local function DrawQuestObjective(ui, label, progress, y, color, icon)
    local c = ui.config
    if c.questProgressColumn then
        if c.showQuestObjectiveIcons then progress = "|TInterface\\Icons\\" .. icon .. ":12:12|t " .. progress end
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
local function QuestItem(ui, id, y, secondary)
    local c = ui.config
    if c.showQuestItems == false or not ITEM_GROUPS[id] then return 0 end
    Tag(ui, secondary or "questItem")
    V.Icon(ui, ITEM_ICON, c.width - 11 - ITEM_SIZE, y - (c.entrySize + 4) / 2 + ITEM_SIZE / 2, ITEM_SIZE)
    return ITEM_STEP
end

-- One group: its heading in the group color, an entry and its objectives.
-- Rows carry a stripe in the group color or, with group underlines on, a line
-- under the heading.
local QUEST_NAMES = { complete = "Defending the Gates", quests = "The Lost Expedition", world = "Arathi Signal Fires" }
local LOG_QUEST = { quests = true, focused = true, campaign = true, important = true, complete = true }

local function QuestTitle(c, id)
    local symbol = c.questIconStyle == 1 and "" or c.questIconStyle == 2 and "! "
        or "|TInterface\\GossipFrame\\AvailableQuestIcon:16:16|t "
    if c.extendedTags and id == "quests" then symbol = symbol .. "[" .. Tr("Dungeon") .. " 5] " end
    local level = c.showQuestLevel and "[24] " or ""
    local title = Tr(QUEST_NAMES[id] or "Example Quest")
    if c.questDifficultyColor and LOG_QUEST[id] then return symbol .. "|cffff8000" .. level .. title .. "|r" end
    return symbol .. level .. title
end

local function GroupBackdrop(ui, c, id, y, width, height, color)
    local x, labelY = 11, y
    if c.illustratedGroupHeadings then
        local art = P.Suite.TrackerHeadingArt
        height = math.max(26, height)
        if not P.Suite.HeadingStyled(c, true) then Fill(ui, 9, y - 2, width - 20, height - 3, art.backdrop, art.opacity) end
        V.Icon(ui, art[id] or art.quests, 15, y - (height - 18) / 2, 18)
        x, labelY = 39, y - (height - c.sectionSize - 4) / 2
    end
    if P.Suite.HeadingStyled(c, true) then
        local fill = Fill(ui, 9, y - 2, width - 20, height - 3, color, 0)
        fill:SetDrawLayer("BACKGROUND", 1)
        P.Suite.PaintGroupHeading(ui.canvas, fill, c)
    end
    return x, labelY, height
end

local function Group(ui, group, y, id, extraHeading)
    local c, width = ui.config, ui.config.width
    local secondary = extraHeading and id
    local compact = c.compactQuestRows
    local color = { Color(c, group[2], group[3]) }
    local top = y
    Tag(ui, extraHeading or "groupHeading")
    local height = compact and math.max(18, c.sectionSize + 6) or c.sectionSize + 14
    local x, labelY, adjusted = GroupBackdrop(ui, c, id, y, width, height, color)
    height = adjusted
    DrawText(ui, Tr(group[1]), x, labelY, width - x - (compact and 31 or 11), c.sectionSize, color)
    if compact then DrawText(ui, "-", width - 26, labelY, 10, c.sectionSize, color) end
    y = y - height
    if c.groupUnderlines and (c.groupHeaderLine or 1) == 1 then
        Fill(ui, 13, y + UNDERLINE_HEIGHT, width - 17, UNDERLINE_HEIGHT, { P.RGB(c.dividerColor) }, .55)
    end
    local text = { Color(c, "textColor", TEXT, "text") }
    local titleColor = group == TRACKER_GROUPS.focused and c.focusedTitleColor and color or text
    local hasInlineTimer = compact and c.showTimers and id ~= "complete"
    local item = QuestItem(ui, id, y, secondary)
    local inset = (compact and 52 or 36) + (hasInlineTimer and 52 or 0) + item
    Tag(ui, secondary or "questTitle")
    if c.quickViews and (id == "complete" or ITEM_GROUPS[id] and id ~= "world" and id ~= "bonus") then
        V.Icon(ui, "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1", width - inset - 1, y - 2, 14)
        inset = inset + 20
    end
    DrawText(ui, QuestTitle(c, id), 18, y, width - inset, c.entrySize, titleColor)
    if compact then DrawText(ui, "-", width - (hasInlineTimer and 78 or 26) - item, y, 10, c.entrySize, color) end
    if hasInlineTimer then
        Tag(ui, secondary or "countdown")
        DrawText(ui, Countdown(ui), width - 58 - item, y, 44, c.objectiveSize, { Color(c, "mutedColor", MUTED, "muted") })
            :SetJustifyH("RIGHT")
    end
    y = y - (compact and math.max(23, c.entrySize + 8) or c.entrySize + 9)
    local entryBottom = y
    local lineHeight = compact and math.max(16, c.objectiveSize + 5) or c.objectiveSize + 7
    if id ~= "complete" then
        Tag(ui, secondary or "objective")
        local label = id == "world" and "Signal fires lit" or id == "quests" and "Ironforge Relics collected" or "Collect supplies"
        local progress = id == "world" and "1/4" or id == "quests" and "3/5" or "3/8"
        DrawQuestObjective(ui, Tr(label), progress, y, { Color(c, "mutedColor", MUTED, "muted") }, "INV_Misc_Bag_08")
        y = y - lineHeight
    end
    if id ~= "complete" and id ~= "world" and not c.hideCompletedObjectives then
        DrawQuestObjective(ui, Tr(id == "quests" and "Explore the Old Quarry" or "Defeat enemies"), id == "quests" and "1/1" or "5/5", y,
            { Color(c, "completeColor", { .49, .75, .53 }) }, "INV_Sword_04")
        y = y - lineHeight
    end
    if id ~= "complete" and c.showTimers and not hasInlineTimer then
        Tag(ui, secondary or "countdown")
        DrawText(ui, Countdown(ui), 28, y, width - 42, c.objectiveSize, { Color(c, "mutedColor", MUTED, "muted") })
        y = y - lineHeight
    end
    if not c.groupUnderlines then
        Tag(ui, id)
        Fill(ui, 2, top + 2, 2, top + 2 - entryBottom, color, .95)
        if entryBottom > y then Fill(ui, 2, entryBottom, 2, entryBottom - y, color, .35) end
    end
    -- The group's block (its color and switch) under its texts.
    Area(ui, id, 0, top + 2, width, top + 2 - y)
    return y
end

-- The Mythic+ and raid views exist only while their switch is on; an off
-- view falls back to the regular tracker, as the game shows it then.
local VIEW_SWITCH = { mythic = "showMythicPlus", mythicLate = "showMythicPlus", raid = "showRaid" }

local function FilterBar(ui, y, ready)
    local c = ui.config
    local width = c.width - 16
    local unit = (width - (ready and 28 or 0)) / 4.45
    local top = y + (c.showHeader and 9 or 7)
    local text = { Color(c, "textColor", TEXT, "text") }
    local labels = { Tr("All"), Tr("Zone"), Tr("Pins"), Tr("Ready") .. (ready and " 1" or " 0") }
    Tag(ui, "tracker")
    Fill(ui, 8, top, unit, 22, { .28, .44, .64 }, .3)
    for i, label in ipairs(labels) do
        DrawText(ui, label, 8 + (i - 1) * unit, top - 4, i == 4 and unit * 1.45 or unit,
            math.min(13, c.sectionSize), i == 1 and { 1, .84, .44 } or text):SetJustifyH("CENTER")
    end
    if ready then V.Icon(ui, "Interface\\Minimap\\MinimapArrow", c.width - 31, top - 2, 18) end
end

local function Tracker(ui, mode)
    local c, width = ui.config, ui.config.width
    local view = V.Views[mode]
    if view and not c[VIEW_SWITCH[mode]] then view = nil end
    local questing = mode == "quests" or mode == "complete" and c.groupReadyQuests
    local count = questing and 1 + (c.groupReadyQuests and 1 or 0) + (c.showWorldQuests and 1 or 0) or 1
    local y = Header(ui, view and view.title or "OBJECTIVES", view and view.count or c.showQuestLogCount and "12/25" or tostring(count))
    local id = TRACKER_GROUPS[mode] and mode or "quests"
    if questing then id = "quests" end
    local group = TRACKER_GROUPS[id]
    local showGroup = not view and (not group[4] or c[group[4]])
    local filterTop = showGroup and c.quickViews and y
    if filterTop then y = y - 25 end
    if view then
        y = view.draw(ui, y)
    elseif showGroup then
        -- Separate heading rectangles keep the space between them available for the quest rows.
        if questing and c.groupReadyQuests then y = Group(ui, TRACKER_GROUPS.complete, y, "complete", "groupHeadingReady") end
        y = Group(ui, group, y, id)
        if questing and c.showWorldQuests then y = Group(ui, TRACKER_GROUPS.world, y, "world", "groupHeadingWorld") end
    end
    if filterTop then FilterBar(ui, filterTop, id == "complete" or questing and c.groupReadyQuests) end
    local height = math.min(c.height, math.max(70, -y + 10))
    Tag(ui, "tracker")
    local color, alpha = { Color(c, "backgroundColor", { .035, .039, .047 }, "surface") }, c.backgroundOpacity / 100
    local panel = Fill(ui, 0, 0, width, height, color, alpha)
    local background, shape = V.ShapePanel(panel, color[1], color[2], color[3], alpha, c.uiShape, c.backgroundTexture)
    P.Suite.ClipTrackerHeading(ui.canvas, background, shape)
    background:SetDrawLayer("BACKGROUND", -1)
    if showGroup and c.floatingQuestItem and c.showQuestItems and ITEM_GROUPS[id] then
        local size = c.questItemSize
        Tag(ui, "floatingItem")
        V.Icon(ui, ITEM_ICON, (width - size) / 2, -height - 8, size)
        height = height + 8 + size
    end
    return width, height
end

-- One banner of each kind, including an unrestricted zone without a subzone.
-- The runtime's painter draws it (MSUF_Suite/Core/AnnouncementArt.lua).
local ANNOUNCEMENTS = {
    zone = { title = "Dornogal", subtitle = "Isle of Dorn" },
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
    else
        subtitle = Tr(sample.subtitle)
    end
    Art.Theme(art, ui.config, V.Skin(), level)
    Art.Show(art, ui.config, kind, title, subtitle, Art.SAMPLE_BIOMES)
    ui.levelDetails = level and subtitle or nil
    return Art.WIDTH, art.cleanLevel and Art.LEVEL_HEIGHT or Art.HEIGHT
end

V.Render = { objectives = Tracker, announcements = Announcement }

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
