local _, Suite = ...
local Layout = {}
Suite.InstallerLayout = Layout
-- The supplied Modern layout was authored with a 2560-unit UIParent.
-- Move its right-hand groups to the right edge, preserving their distances
-- and dimensions rather than relying on the destination's screen width.
local MODERN_WIDTH = 2560

function Layout.Prepare(modules)
    local texts, bars = modules.dataTexts, modules.actionbars
    if texts and texts.bar1Point == 8 and texts.bar1X == 1020 then
        texts.bar1Point, texts.bar1X = 9, 0
    end
    if not bars then return end
    for _, index in ipairs({ 3, 5 }) do
        local prefix = "bar" .. index
        local sourceX = index == 3 and 2480 or 2520
        if bars[prefix .. "Point"] == 7 and bars[prefix .. "X"] == sourceX then
            local count = math.max(1, bars[prefix .. "Buttons"])
            local rows = math.min(count, math.max(1, bars[prefix .. "Rows"]))
            local columns = math.ceil(count / rows)
            local width = columns * bars[prefix .. "Size"] + (columns - 1) * bars[prefix .. "Spacing"]
            bars[prefix .. "Point"], bars[prefix .. "X"] = 9, sourceX + width - MODERN_WIDTH
        end
    end
end

-- Keep the compact Wayfarer panel clear of the action bars. Heights below
-- 100 use the single-row header in Chat.Shared. Reserve one full loot row.
local function WayfarerChat(chat, viewport, room, feed)
    local outside = math.min(352, math.max(248, math.floor(viewport.width / 2) - 214 - 16 - 18))
    chat.windowWidth = outside - chat.padding * 2
    local reserve = feed and (room < 358 and 28 or 36) + feed.subtitleSize + 6 or 0
    local free = room - reserve - 4 - chat.windowY
    local chrome = 30 + 4 + chat.tabHeight
    chat.windowHeight = math.max(80, math.min(96, free - chrome))
    chat.inputHeight = 20
    if feed and room < 358 then feed.rowHeight, feed.iconSize = 28, 24 end
    return chat.windowY + chat.windowHeight + chrome + 4
end

-- A full Wayfarer raid ends at y=459. Stack completed loot above the
-- chat input and manual decisions above the feed, keeping the player clear.
local function WayfarerLoot(modules, viewport)
    local loot, rolls = modules.lootWindow, modules.lootRolls
    if not loot or not rolls then return end
    local room = math.floor(viewport.height) - 462
    local showRolls = rolls.enabled ~= false
    local showFeed = loot.enabled ~= false and loot.feed
    -- Leave the native tab strip and the focused edit box unobstructed.
    local bottom = 252
    local chat = modules.chat
    if chat and chat.enabled and chat.separateHeader and chat.headerToolbar then
        bottom = WayfarerChat(chat, viewport, room, showFeed and loot)
    elseif showFeed and (not chat or chat.enabled == false) then
        bottom = math.max(0, math.min(bottom, room - loot.rowHeight - loot.subtitleSize - 6))
    elseif showFeed then
        chat.inputHeight = 24
        if room < bottom + loot.rowHeight + loot.subtitleSize + 6 then
            loot.rowHeight, loot.iconSize = 28, 24
            chat.inputHeight = 20
            local chrome = chat.windowY + chat.inputY + 2 + chat.inputHeight + 4
            local oneRow = loot.rowHeight + loot.subtitleSize + 6
            chat.windowHeight = math.max(80, math.min(chat.windowHeight, room - chrome - oneRow))
            bottom = chrome + chat.windowHeight
        end
    end
    local step = rolls.rowHeight + rolls.rowGap
    local two = 2 * step - rolls.rowGap
    local feedStep = loot.rowHeight + loot.rowGap
    local extra = loot.subtitleSize + 6 - loot.rowGap -- overflow count
    local first = showFeed and feedStep + extra + 8 or 0
    local stack = room >= bottom + two + first
    if showFeed then
        local limit = room - (stack and showRolls and two + 8 or 0)
        loot.feedY = bottom
        loot.feedRows = math.min(3, math.max(1, math.floor((limit - loot.feedY - extra) / feedStep)))
        bottom = loot.feedY + loot.feedRows * feedStep + extra + 8
    end
    if not showRolls then return end
    if stack then
        rolls.y = bottom
        rolls.maxRows = math.min(4, math.floor((room - bottom + rolls.rowGap) / step))
        return
    end
    -- Never cover the target, announcement banner or center with roll buttons.
    -- The right column fits two decisions at 90%. Additional actionable rolls
    -- stay with the native window, as in LootRolls.SelectRows.
    rolls.point, rolls.x, rolls.growth = 9, -32, 2
    rolls.width, rolls.scale, rolls.maxRows = 320, 90, 2
    if viewport.width < 1100 then rolls.width, rolls.x = 300, -22 end
    return rolls, math.ceil(two * rolls.scale / 100) + 10
end

-- Keep the full quest list and two readable meter headings. Reduce the map
-- only by the missing height. The footer and tracker already dock to it.
local function FitWayfarerMap(modules, viewport, gap)
    local map, tracker = modules.minimap, modules.objectives
    if not map or map.enabled == false or not tracker or tracker.enabled == false then return end
    local meter = modules.damageMeter
    local minimum = meter and meter.enabled ~= false and 148 or 8
    local missing = math.ceil(-tracker.y + 220 + gap + minimum - viewport.height)
    if missing > 0 then
        local shrink = math.min(missing, math.max(0, map.size - 178))
        map.size, tracker.y = map.size - shrink, tracker.y + shrink
    end
end

-- Preview and install both work on a private copy. Reserve the right column
-- below the map, footer and quest list, and leave the centered action rows clear.
function Layout.PrepareWayfarer(modules, viewport)
    local rolls, gap = WayfarerLoot(modules, viewport)
    gap = gap or 6
    if rolls then FitWayfarerMap(modules, viewport, gap) end
    local meter, tracker = modules.damageMeter, modules.objectives
    if not meter or meter.enabled == false then
        if rolls then
            rolls.y = 15
            if tracker then
                local remaining = viewport.height + tracker.y - gap - 8
                tracker.height = math.min(tracker.height, math.max(220, math.floor(remaining / 10) * 10))
            end
        end
        return
    end
    local width = math.min(290, math.max(150, math.floor(viewport.width / 2) - 214 - 16 + meter.w1X))
    local top = tracker and tracker.enabled ~= false and -tracker.y or 0
    local reserved = top > 0 and top + 220 + gap or 0
    if rolls and top == 0 then reserved = 336 + gap end
    local available = (viewport.height - reserved - meter.w1Y - meter.w2AnchorGap) / 2
    local header = meter.headerHeight + 2 - meter.barSpacing
    local step = meter.barHeight + meter.barSpacing
    local rows = math.max(2, math.min(7, math.floor((available - header) / step)))
    local height = header + rows * step
    meter.w1Width, meter.w2Width = width, width
    meter.w1Height, meter.w2Height = height, height
    meter.w2Y = meter.w1Y + height + meter.w2AnchorGap
    if rolls then rolls.y = math.ceil((meter.w2Y + height + 5) * 100 / rolls.scale) end
    if top > 0 then
        local remaining = viewport.height - meter.w2Y - height - top - gap
        tracker.height = math.min(tracker.height, math.max(220, math.floor(remaining / 10) * 10))
    end
end

-- Nexus measures 2133 x 1200 UI units at the authored scale. Fit a new
-- installation to smaller viewports without changing the user's UI scale.
function Layout.NexusScale(view)
    return math.max(.48, math.min(1, view.width / 2133, math.max(.6, view.height / 1200)))
end

local function Fit(config, scale, keys, minimum)
    if not config then return end
    for key in keys:gmatch("%S+") do
        local value = config[key]
        if type(value) == "number" then
            local fitted = math.floor(value * scale + .5)
            config[key] = minimum and math.max(minimum, fitted) or fitted
        end
    end
end

-- Buffs and debuffs grow inwards from opposite ends of each unit.
-- Wrap before they meet. Boss stacks have room for a single row.
local function FitNexusAuras(frames, scale)
    local lanes = frames.auras3 and frames.auras3.perUnit
    if not lanes then return end
    for _, key in ipairs({ "player", "target", "focus", "boss1", "boss2", "boss3", "boss4", "boss5" }) do
        local lane, unit = lanes[key], frames[key] or frames.boss
        if lane and unit then
            local row, shared = lane.layout, lane.layoutShared
            local size = math.max(16, math.floor(row.buffGroupIconSize * scale + .5))
            local gap = math.floor(row.buffSpacing * scale + .5)
            local count = math.max(1, math.floor((unit.width / 2 - 1 + gap) / (size + gap)))
            row.buffGroupIconSize, row.debuffGroupIconSize = size, size
            row.buffSpacing, row.debuffSpacing = gap, gap
            local offset = -unit.height - 4
            if unit == frames.boss then offset = offset - frames.general.bossCastbarHeight - 4 end
            row.buffGroupOffsetY, row.debuffGroupOffsetY = offset, offset
            shared.buffPerRow, shared.debuffPerRow = count, count
            if unit == frames.boss then
                shared.maxBuffs, shared.maxDebuffs = count, count
                -- Leave room above the next boss for its name and level.
                unit.spacing = math.min(unit.spacing, offset - size - unit.levelIndicatorOffsetY - 2)
            end
        end
    end
end

-- Returns a private copy for preview and the Core import. Keep the two
-- resource bars aligned even on classes with no secondary resource.
function Layout.NexusFrames(source, scale)
    if not source or not source.player or not source.bars then return source end
    if scale == 1 then return Suite.Client.isForever and Suite.Presets.CopyCombatText(source, "nexus") or source end
    local frames = Suite.CopyValue(source)
    for _, key in ipairs({ "player", "target", "targettarget", "pet", "focus", "boss" }) do
        local row = frames[key]
        Fit(row, scale, "offsetX offsetY width height spacing powerBarHeight directNameWidth directNameOffsetX")
        Fit(row, scale, "portraitWidth portraitHeight portraitSizeOverride levelIndicatorOffsetY")
        Fit(row, scale, "nameFontSize hpFontSize hpTextCenterFontSize levelIndicatorSize powerTextCenterFontSize", 9)
        -- At the font size floor a six-digit value and percentage need
        -- about seven font heights, including clearance from the portrait.
        if (key == "pet" or key == "targettarget") and row.textCenter == "CURPERCENT"
            and row.width < 7 * row.hpTextCenterFontSize then
            row.textCenter = "PERCENT"
        end
        if row.showPowerBar and not row.powerBarDetached then
            row.directHealthCenterOffsetY = math.ceil(row.powerBarHeight / 2)
        end
        if row.showLevelIndicator then
            -- The level anchors by its top edge, the name by its bottom.
            -- At the font size floor reserve a full line and three digits.
            row.levelIndicatorOffsetY = math.ceil(row.levelIndicatorSize * 1.2) + row.directNameOffsetY
            local levelWidth = math.abs(row.levelIndicatorOffsetX) + 2 * row.levelIndicatorSize + 3
            row.directNameWidth = math.min(row.directNameWidth, row.width + math.abs(row.directNameOffsetX) - levelWidth)
        end
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local group = frames[key]
        if group then
            Fit(group, scale, "offsetX offsetY width height powerHeight spacing")
            Fit(group, scale, "nameFontSize", 10)
            group.width, group.height = math.max(96, group.width), math.max(54, group.height)
            group.nameMaxChars = math.floor((group.width - 33) / group.nameFontSize)
            local edge = math.floor(group.width / 2) - 9
            group.readyCheckX, group.resurrectX, group.summonX = edge, -edge, edge - 14
            if key == "gf_party" and scale < .57 then group.offsetY = group.offsetY + 28 end
            if key == "gf_raid" and group.offsetX + group.width * 8 + group.spacing * 7 >= 1066 * scale then
                Suite.Presets.NexusGrid(group)
            end
        end
    end
    local player, bars = frames.player, frames.bars
    Fit(player, scale, "detachedPowerBarWidth detachedPowerBarHeight detachedPowerBarOffsetY")
    player.detachedPowerBarOffsetX = -player.offsetX
    Fit(bars, scale, "classPowerHeight classPowerGap")
    bars.classPowerWidth = player.detachedPowerBarWidth
    bars.classPowerOffsetX = -player.offsetX + (player.width - bars.classPowerWidth) / 2 - 2
    Fit(frames.general, scale, "bossCastbarWidth bossCastbarHeight bossCastbarOffsetX")
    -- Reserve the tracker's minimum width, the outer portraits and all five
    -- boss rows, including the cast and aura lines above the focus frame.
    local limit = 1066 * scale - math.max(220, 300 * scale) - 20
    for _, unit in ipairs({ frames.boss, frames.focus }) do
        unit.offsetX = math.min(unit.offsetX, math.floor(limit - unit.width / 2 - unit.portraitWidth))
    end
    local boss = frames.boss
    boss.spacing = math.min(-65, boss.spacing)
    FitNexusAuras(frames, scale)
    local reserve = math.ceil((boss.height + frames.focus.height) / 2) + frames.general.bossCastbarHeight + 36
    boss.offsetY = math.max(boss.offsetY, reserve - 4 * boss.spacing + frames.focus.offsetY)
    for _, unit in ipairs({ "Player", "Target", "Focus" }) do
        local p = "castbar" .. unit
        Fit(frames.general, scale, p .. "OffsetY " .. p .. "BarWidth " .. p .. "BarHeight")
        Fit(frames.general, scale, p .. "TimeFontSize " .. p .. "SpellNameFontSize", 9)
    end
    frames.general.castbarTargetOffsetY = math.max(frames.general.castbarTargetOffsetY, frames.target.levelIndicatorOffsetY + 3)
    return Suite.Presets.FitCombatText(frames, "nexus")
end

-- Health Focus anchors the native health text above the bar on Retail.
-- Forever already puts it inside. Leave the threat slot clear of that text.
local function NexusPlates(p, upgrade)
    if type(p) ~= "table" or upgrade and (p.nativeStyle ~= 5 or p.enemyTextMode ~= 2 or p.enemyTargetStyle ~= 10
        or p.enemyTargetColor ~= "fff14a" or p.enemyRoleColors or p.enemyQuestMarker) then return end
    p.enemyTextMode = 4
    if not upgrade or p.targetScalePercent == 130 then p.targetScalePercent = 112 end
    if not upgrade or p.auraScaleMode == 2 and p.auraScalePercent == 70 then
        p.auraScaleMode, p.auraScalePercent = 2, 90
        if not upgrade or p.auraDebuffPadding == -1 then p.auraDebuffPadding = 5 end
    end
    for _, key in ipairs({ "enemyNpc", "enemyPlayer" }) do
        p[key .. "Buffs"], p[key .. "Debuffs"], p[key .. "Control"] = true, true, true
    end
    local style = {
        TargetMarker = true, TargetStyle = 1, TargetLayout = 2, TargetColor = "ffffff", TargetMarkerSize = 18, TargetOffsetX = 0,
        BarsOverride = true, BarsOverrideSaved = true, BorderColor = "65554b", BackdropAlpha = 88, BackdropColor = "17151a",
        NativeHealthFillTexture = "Solid", NativeHealthBackgroundTexture = "Solid", NativeCastFillTexture = "Solid",
        HealthHeightDelta = 2, HealthTextSize = 11, HealthTextSizeOverride = 11, HealthTextOffsetY = Suite.Client.isForever and 0 or -18,
        CenterName = true, NameSize = 13, NameSizeOverride = 13, NameColorEnabled = true, NameColor = "ffffff",
        LevelEnabled = true, LevelSize = 11, LevelColor = true, LevelAnchor = 2, LevelOffsetX = -12, LevelOffsetY = 11,
        -- A long localized name can fill the entire header up to the quest icon.
        RaidIcon = true, RaidIconSize = 13, RaidRelativeAnchor = 5, RaidIconOffsetX = -72,
        QuestMarker = true, QuestMarkerAnchor = 4, QuestMarkerSize = 18, QuestOffsetX = 11, QuestOffsetY = 11,
        CastSize = 11, CastSizeOverride = 11, CastTimeSize = 11, CastHeight = 14, CastTextOffsetY = 0, CastTimeOffsetY = 0,
        ExtraTextThreat = true, ExtraTextThreatAnchor = 3, ExtraTextThreatX = -12, ExtraTextThreatY = 0,
        ExtraTextThreatSize = 10, ExtraTextThreatColor = "f6d66b", ExtraTextThreatUnknown = false,
        RoleColors = true, ColorsOutside = true, ColorsInDungeons = true, UnitFrameColors = false,
        MeleeColor = "a42026", CasterColor = "952231", TrivialColor = "a42026", BossColor = "861e28",
        MinibossColor = "9c2432", NeutralColor = "d8b640", FocusColor = "85b8ef", QuestColors = false,
        TankMode = true, TankModeColor = "268f95", ThreatWarningColor = "ffc35a", ThreatLostColor = "ed6135",
    }
    local original = upgrade and {
        TargetOffsetX = 2, TargetMarkerSize = 22, TargetStyle = 10, TargetColor = "fff14a",
        NameSize = 14, HealthTextSize = 12, HealthTextOffsetY = -12, BorderColor = "807865",
        RaidIconOffsetX = 0, QuestMarker = false, QuestOffsetX = 0,
        RoleColors = false, ColorsOutside = false, ColorsInDungeons = false,
        CastSize = 13, CastHeight = 12, CastTextOffsetY = -12, CastTimeOffsetY = -12,
    }
    for _, side in ipairs({ "enemy", "neutral" }) do
        if not upgrade or p[side .. "TargetStyle"] == 10 and not p[side .. "QuestMarker"] then
            for suffix, value in pairs(style) do
                local key = side .. suffix
                local expected = original and original[suffix]
                if upgrade and expected == nil then expected = Suite.SuiteCatalog.nameplates.rules[key].default end
                if not upgrade or p[key] == expected then p[key] = value end
            end
        end
    end
end

-- Keep the banner panel (530 of the 660 artwork units) and notice cards
-- aligned. On narrow screens the raid can reach the middle of the screen.
local function CompactHeader(view)
    return view.width < 1550 or view.height < 900
end

local function NexusNotices(m, view, upgrade)
    local b, q, narrow, width = m.announcements, m.questProgress, CompactHeader(view), view.width
    if type(b) == "table" and (not upgrade or b.anchor == 2 and b.x == 10 and b.y == 483 and b.scale == 100) then
        b.anchor, b.x, b.y, b.scale = 1, 0, narrow and -60 or -54, narrow and 60 or 75
        if not upgrade or b.colorStyle == 1 and b.titleSize == 31 and b.showBoxArt then
            b.showBoxArt, b.bannerGleam, b.levelClean, b.colorStyle = false, false, false, 2
            b.showFrame, b.frameStyle, b.frameColorSource, b.frameOpacity = true, 2, 2, 55
            b.titleSize, b.subtitleSize = narrow and 31 or 26, narrow and 18 or 15
            b.backgroundColor, b.backgroundOpacity, b.zoneColor = "17131e", 74, "f6d66b"
            b.questColor, b.levelColor, b.noticeColor = "f6d66b", "8bb8df", "8bb8df"
        end
    end
    if type(q) ~= "table" or upgrade and (q.x ~= 0 or q.y ~= -238 or q.width ~= 320 or q.cardStyle ~= 1
        or q.backgroundColor ~= "0f1318" or q.progressColor ~= "edc979" or q.scale ~= 100) then return end
    -- Setup has already applied the player's module switches at this point.
    if upgrade then q.enabled = true end
    local look = { cardStyle = 2, showBorder = true, showAccent = false, barHeight = 2, duration = 3.5, maxNotices = narrow and 1 or 2,
        spacing = 5, textSize = 13, countSize = 14, questTitleSize = 11, backgroundColor = "17131e", backgroundOpacity = 86,
        borderColor = "394557", questTitleColor = "f6d66b", progressColor = "8bb8df", completeColor = "83d896", barTrackColor = "292932" }
    -- An upgrade changes only what still has its default: every other value is the player's.
    for key, value in pairs(look) do
        if not upgrade or q[key] == nil or q[key] == Suite.SuiteCatalog.questProgress.rules[key].default then q[key] = value end
    end
    q.width, q.y = narrow and math.max(220, math.min(320, math.floor(width / 2 - 222))) or 398, narrow and -40 or -146
    q.x = narrow and math.floor((q.width - width) / 2 + 12) or 0
    local reminders = m.buffReminders
    -- Keep this space even when setup turns the icons off. They can come back independently.
    if narrow and type(reminders) == "table" and reminders.point == 3 and reminders.y == -36
        and type(reminders.size) == "number" then q.y = reminders.y - reminders.size - 6 end
end

-- Before the outside-raid option, this preset kept the whole tracker off.
-- Normalization fills the option once. Never re-enable a later opt-out.
function Layout.UpgradeBlizzardTracker(c, db)
    local preset = db.resetPreset
    if type(preset) ~= "table" or preset.layout ~= "blizzard" or not c.showRaid or c.hideInRaid or c.hideDuringBoss
        or c.titleColor ~= "ffd54a" or c.dividerColor ~= "b69a36" or not c.groupUnderlines then return end
    if type(preset.overrides) == "table" and preset.overrides.objectives == false then return end
    local state = db.moduleState and db.moduleState.objectives
    local edited = type(state) == "table" and state.edited
    if type(edited) == "table" and (edited.enabled or edited.showRaid) then return end
    c.enabled, c.nativeOutsideRaids = true, true
end

Layout.NexusTracker = {
    groupQuestsByHeader = true, questCurrentZoneFirst = true, questZoneSort = 2,
    groupReadyQuests = true, illustratedGroupHeadings = true, groupUnderlines = true,
    questProgressColumn = true, showQuestObjectiveIcons = true, focusedTitleColor = true,
    sectionSize = 15, entrySize = 14, backgroundColor = "10151e", backgroundOpacity = 24,
    mutedColor = "c7d2df", dividerColor = "7899b8", focusedColor = "8bb8df",
    completeColor = "83d896", completeGroupColor = "83d896",
}

function Layout.UpgradeNexusHud(m)
    NexusNotices(m, Suite.InstallerPreviewModel.Viewport(), true)
    NexusPlates(m.nameplates, true)
end

-- Work only on the prepared profile or on private preview module tables.
function Layout.PrepareNexus(modules, view)
    local scale = Layout.NexusScale(view)
    local reminders = modules.buffReminders
    if reminders then
        Fit(reminders, scale, "size", 22)
        Fit(reminders, scale, "spacing", 3)
        Fit(reminders, scale, "countSize", 10)
    end
    NexusNotices(modules, view)
    NexusPlates(modules.nameplates)
    if modules.objectives then
        for key, value in pairs(Layout.NexusTracker) do modules.objectives[key] = value end
    end
    if scale == 1 then return end
    local actions, cooldowns = modules.actionbars, modules.cooldownManager
    for _, index in ipairs({ 1, 2, 4, 5, 11, 12 }) do
        local p = "bar" .. index
        Fit(actions, scale, p .. "X " .. p .. "Y " .. p .. "Spacing")
        Fit(actions, scale, p .. "Size", 16)
        Fit(actions, scale, p .. "KeybindSize " .. p .. "CountSize " .. p .. "CooldownSize", 8)
    end
    if actions then
        local half = 5 * (actions.bar11Size + actions.bar11Spacing) + 1
        actions.bar11X, actions.bar12X = -half, half
        -- Wrap the mouseover bars before they run into chat on narrow windows.
        local pitch = actions.bar1Size + actions.bar1Spacing
        local room = view.width / 2 - 16 - math.floor(479 * scale + .5) - 6 * pitch
        local cols = room >= 6 * pitch and 6 or room >= 4 * pitch and 4 or room >= 3 * pitch and 3
            or room >= 2 * pitch and 2 or 1
        actions.bar4Rows, actions.bar5Rows = 12 / cols, 12 / cols
        local side = math.floor((6 + cols / 2) * pitch + .5)
        actions.bar4X, actions.bar5X = side, -side
    end
    for _, p in ipairs({ "ess_", "uti_", "buf_" }) do
        Fit(cooldowns, scale, p .. "y " .. p .. "size " .. p .. "spacing " .. p .. "gap")
        Fit(cooldowns, scale, p .. "cdSize " .. p .. "stackSize", 10)
    end
    Fit(modules.chat, scale, "windowWidth windowHeight")
    Fit(modules.damageMeter, scale, "w1Width w1Height")
    if modules.damageMeter then modules.damageMeter.w1Height = math.max(81, modules.damageMeter.w1Height) end
    Fit(modules.dataTexts, scale, "bar1Width bar1Y")
    Fit(modules.objectives, scale, "width height y")
    if modules.objectives then modules.objectives.width = math.max(220, modules.objectives.width) end
    Fit(modules.minimap, scale, "size infoLocationWidth")
    local map, auras, xp = modules.minimap, modules.playerAuras, modules.xpBar
    if map then
        map.size = math.max(120, map.size)
        map.infoLocationWidth = math.min(map.size - 10, map.infoLocationWidth)
        local quests = modules.objectives
        -- The Nexus menu starts 20 below the map. Its 21-unit artwork
        -- still uses the native 40-unit buttons on both clients. Preserve
        -- the full-size preset's three-unit gap below their hit boxes.
        if quests then quests.y = math.min(quests.y, map.y - map.size - 20 - 40 - 3) end
    end
    Fit(auras, scale, "iconWidth iconHeight debuffIconWidth debuffIconHeight", 16)
    Fit(auras, scale, "spacing")
    Fit(xp, scale, "width")
    if auras and map and xp then
        auras.debuffOffset = 2 * (auras.iconHeight + auras.rowSpacing)
        local room = (view.width - math.max(xp.width, CompactHeader(view) and 396 or 495)) / 2 + map.x - map.size + auras.x - 20
        auras.perRow = math.max(1, math.min(auras.perRow, math.floor(room / (auras.iconWidth + auras.spacing))))
    end
end

-- Both compact layouts use the same virtual height. Fit the frame import
-- and all screen-relative modules to the same viewport, including 16:10.
function Layout.IsCompact(layout)
    return layout == "deck" or layout == "centered"
end

function Layout.CompactScale(view)
    return math.max(.60, math.min(1.45, view.height / 1000, view.width / 1600))
end
local function FitCompactGroups(frames, view, scale, deck)
    Suite.Presets.RaidGrid(frames, view, deck and "deck" or "centered")
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local group = frames[key]
        local party = key == "gf_party"
        if party then
            Fit(group, scale, "offsetX offsetY spacing")
            Fit(group, scale, "width", 91)
            Fit(group, scale, "height", 34)
            Fit(group, scale, "nameFontSize", 9)
        end
        group.nameMaxChars = math.max(3, math.floor((group.width - 30) / group.nameFontSize))
        local edge = math.floor(group.width / 2) - 8
        group.readyCheckX, group.summonX, group.resurrectX = edge, edge - 14, -edge
        group.pvpIconX = group.width - 14
        if not deck and party then
            group.offsetX = math.floor(view.width / 2 - 300 * scale)
        end
    end
end

function Layout.CompactFrames(source, view)
    if not source or not source.player or not source.bars then return source end
    local frames, scale = Suite.CopyValue(source), Layout.CompactScale(view)
    local player, bars = frames.player, frames.bars
    local deck = not player.powerBarDetached
    for _, key in ipairs({ "player", "target", "targettarget", "pet", "focus", "boss" }) do
        local row = frames[key]
        Fit(row, scale, "offsetX offsetY width height spacing powerBarHeight directNameWidth directHealthCenterOffsetY")
        Fit(row, scale, "nameFontSize hpFontSize hpTextCenterFontSize powerTextCenterFontSize", 9)
        local lane = frames.auras3.perUnit[key]
        if lane then
            Fit(lane.layout, scale, "buffGroupOffsetY debuffGroupOffsetY")
            Fit(lane.layout, scale, "buffGroupIconSize debuffGroupIconSize", 10)
        end
    end
    if not deck then
        player.width = 12 * math.max(16, math.floor(24 * scale + .5)) + 11
        player.detachedPowerBarWidth = player.width
        local x = math.ceil((player.width + frames.focus.width) / 2) + 6
        frames.target.offsetX, frames.focus.offsetX = math.max(x, frames.target.offsetX), math.max(x, frames.focus.offsetX)
        Fit(player, scale, "detachedPowerBarHeight", 10)
        player.detachedPowerBarOffsetY = player.height + player.detachedPowerBarHeight + 2
    end
    -- A 4:3 viewport still needs a complete quest column beside all five bosses.
    local boss = frames.boss
    local reserved = math.max(220, math.floor((deck and 302 or 228) * scale + .5)) + 22
    boss.offsetX = math.min(boss.offsetX, math.floor((view.width - boss.width) / 2 - reserved))
    for index = 1, 5 do
        local lane = frames.auras3.perUnit["boss" .. index]
        if lane then
            Fit(lane.layout, scale, "buffGroupOffsetY debuffGroupOffsetY")
            Fit(lane.layout, scale, "buffGroupIconSize debuffGroupIconSize", 10)
        end
    end
    bars.classPowerWidth = player.width
    Fit(bars, scale, "classPowerHeight", 5)
    bars.classPowerOffsetY = deck and -player.height - 2 or player.detachedPowerBarHeight + bars.classPowerHeight + 7
    FitCompactGroups(frames, view, scale, deck)
    for _, key in ipairs({ "Player", "Target", "Focus" }) do
        local p = "castbar" .. key
        Fit(frames.general, scale, p .. "OffsetY " .. p .. "BarWidth " .. p .. "BarHeight")
        Fit(frames.general, scale, p .. "TimeFontSize " .. p .. "SpellNameFontSize", 9)
    end
    if deck then frames.general.castbarFocusOffsetY = math.max(15, frames.focus.nameFontSize + 5) end
    Fit(frames.general, scale, "bossCastbarWidth bossCastbarHeight bossCastbarOffsetX")
    return Suite.Presets.FitCombatText(frames, deck and "deck" or "centered")
end
local function CompactControls(m, scale, deck)
    local actions, cooldowns = m.actionbars, m.cooldownManager
    for _, index in ipairs({ 1, 2, 3, 4, 5, 11, 12 }) do
        local p = "bar" .. index
        Fit(actions, scale, p .. "X " .. p .. "Y")
        Fit(actions, scale, p .. "Size", 16)
        Fit(actions, scale, p .. "KeybindSize " .. p .. "CountSize " .. p .. "CooldownSize", 8)
    end
    if actions and deck then
        local pitch = 12 * (actions.bar1Size + 1) + 6
        actions.bar3X, actions.bar4X = actions.bar1X + pitch, actions.bar1X + pitch
        actions.bar5X = actions.bar3X + pitch
        actions.bar11X, actions.bar12X = actions.bar5X, actions.bar5X
        actions.bar12Y = actions.bar11Y + actions.bar11Size + 3
    end
    for _, p in ipairs({ "ess_", "uti_", "buf_" }) do
        Fit(cooldowns, scale, p .. "y " .. p .. "size " .. p .. "spacing " .. p .. "gap")
        Fit(cooldowns, scale, p .. "cdSize " .. p .. "stackSize", 9)
    end
    if not deck and actions and m.xpBar then
        local size = actions.bar1Size
        local top = math.floor(240 * scale + .5) + math.ceil(10 * scale) + 3
        actions.bar2Y = -top - math.ceil(size / 2)
        actions.bar1Y = actions.bar2Y - size - 2
        local edge = top + 2 * size + 5
        m.xpBar.width = math.max(220, 12 * size + 11)
        m.xpBar.y = -edge - math.ceil(m.xpBar.height / 2)
        if cooldowns then cooldowns.ess_y = m.xpBar.y - math.ceil(m.xpBar.height / 2) - 3 end
    end
end

-- Keep the vertical mouseover menu clear even with mail, crafting and event icons.
function Layout.CenteredMenuY(map)
    return map.y - 5 * (map.elementSize + map.elementSpacing) - 8
end
function Layout.PrepareCompact(m, view, layout)
    local deck, scale = layout == "deck", Layout.CompactScale(view)
    Fit(m.xpBar, scale, "width", 220)
    Fit(m.xpBar, scale, "height", deck and 16 or 10)
    CompactControls(m, scale, deck)
    Fit(m.chat, scale, "windowWidth windowHeight")
    if deck and m.chat then m.chat.windowY = math.floor(view.height - m.chat.windowHeight - 78) end
    local map, tracker, data, meter = m.minimap, m.objectives, m.dataTexts, m.damageMeter
    local width = math.max(220, math.floor((deck and 302 or 228) * scale + .5))
    if map then map.size = width end
    if data then
        data.bar1Width = width
        data.bar1Y = deck and 12 + width or -28 - width
    end
    if tracker then
        tracker.width = width
        tracker.y = deck and -68 or -52 - width
        tracker.height = math.max(220, math.min(900, math.floor(view.height + tracker.y - (deck and width + 60 or 174))))
    end
    if meter then
        local room = math.floor((view.width / 2 - 304 * scale - 22) / 2)
        meter.w1Width = math.max(150, math.min(190, room), math.floor(222 * scale))
        meter.w2Width, meter.w2X = meter.w1Width, -11 - meter.w1Width
        if deck then
            Suite.Presets.FitDeckMeter(meter, view, scale, width)
        elseif Suite.Client.isForever then
            meter.w2Type = Suite.DamageMeterThreatType + 1
        end
    end
    local a = m.playerAuras
    if a and map then
        -- Deck's map is at the bottom. Line the first row up with the XP strip at the top.
        if deck then a.y = map.enabled == false and 0 or math.floor(view.height - map.y - width - 12) end
        -- SeatFrame uses Minimap.TOPLEFT. Only the available row width is screen-relative.
        -- Two buff rows and one debuff row must fit above the first boss.
        if view.height < 820 then
            a.iconWidth, a.iconHeight, a.debuffIconWidth, a.debuffIconHeight = 24, 24, 26, 26
        end
        a.debuffOffset = 2 * (a.iconHeight + a.rowSpacing)
        local room = view.width / 2 + map.x - width + a.x - 100
        a.perRow = math.max(2, math.min(8, math.floor(room / (math.max(a.iconWidth, a.debuffIconWidth) + a.spacing))))
    end
    if m.buffReminders then m.buffReminders.columns = view.width < 1300 and 4 or 6 end
end

-- At 4:3 the fixed HUD wings and outer anchors leave UIParent.
function Layout.NarrowFrames(source, layout)
    if not source or not source.player or not source.focus then return source end
    local f = Suite.CopyValue(source)
    if layout == "preMidnight" and f.gf_party then
        f.focus.offsetX, f.gf_party.offsetX, f.pet.offsetX = -125, -125, 92
    elseif layout == "modernDark" and f.auras3 then
        for _, name in ipairs({ "player", "target" }) do
            local row = f.auras3.perUnit[name].layout
            row.buffGroupIconSize, row.debuffGroupIconSize = 42, 42
            f[name].width, f[name].directNameWidth = 278, 182
        end
        f.general.castbarTargetBarWidth = 284
    end
    return f
end

-- Keep the five boss stacks beside the tracker. On a short canvas give
-- each its own single aura row so even the last cast stays above the HUD.
function Layout.ModernFrames(source, view)
    if not source or not source.player or not source.focus or not source.boss then return source end
    local frames = view.width < 1230 and Layout.NarrowFrames(source, "modernDark") or Suite.CopyValue(source)
    local boss = frames.boss
    frames.general.castbarFocusOffsetY = 5
    Suite.Presets.ModernParty(frames, view)
    boss.point, boss.relativePoint = "TOPRIGHT", "TOPRIGHT"
    boss.offsetX = -math.min(430, math.floor(view.width * .23) + 32)
    boss.offsetY = -40
    if Suite.Presets.CompactDark(view) and frames.auras3 and frames.auras3.perUnit then
        boss.point, boss.relativePoint, boss.offsetX = "TOPLEFT", "TOPLEFT", Suite.InstallerProfiles.DarkBossLeft(view)
        local short = view.height < 900
        boss.spacing, boss.height = short and -55 or -66, short and 21 or 27
        frames.general.bossCastbarHeight = short and 10 or 12
        for i = 1, 5 do
            local row = frames.auras3.perUnit["boss" .. i]
            if row and row.layout and row.layoutShared then
                local y = -boss.height - frames.general.bossCastbarHeight - 6
                row.layout.buffGroupOffsetY, row.layout.debuffGroupOffsetY = y, y
                row.layout.buffGroupIconSize, row.layout.debuffGroupIconSize = 14, 14
                row.layoutShared.maxBuffs, row.layoutShared.maxDebuffs = 4, 4
            end
        end
    end
    Suite.Presets.RaidGrid(frames, view, "modernDark")
    return Suite.Presets.FitCombatText(frames, "modernDark")
end
function Layout.FrameFit(layout, view)
    if layout == "sha" then return Suite.InstallerSha.Frames, view or Suite.InstallerPreviewModel.Viewport() end
    if layout == "yulu" then return Suite.InstallerYulu.Frames, view or Suite.InstallerPreviewModel.Viewport() end
    if layout == "cinematic" then return Suite.InstallerCinematic.Frames, view or Suite.InstallerPreviewModel.Viewport() end
    if layout == "glow" then return Suite.InstallerGlow.Frames, view or Suite.InstallerPreviewModel.Viewport() end
    if Layout.IsCompact(layout) then return Layout.CompactFrames, view or Suite.InstallerPreviewModel.Viewport() end
    if not view then return end
    if layout == "wayfarer" and Suite.Client.isForever then return Suite.Presets.CopyCombatText, layout end
    if layout == "modernDark" then return Layout.ModernFrames, view end
    if layout == "blizzard" then return Suite.Presets.BlizzardFrames, view end
    if layout == "preMidnight" then return Suite.Presets.RaidFrames, view end
end

local function FitHud(m, view, layout)
    local chat, meter, data, bars = m.chat, m.damageMeter, m.dataTexts, m.actionbars
    local narrow = view.width < 1500
    if layout == "nexus" and meter and data and meter.w1Y and meter.w1Height then
        data.bar1Y = meter.w1Y + meter.w1Height + 2
    elseif layout == "modernDark" then
        local height = Suite.Presets.ModernPanelHeight(view)
        if chat and chat.lockWindowSize then chat.windowHeight = math.min(chat.windowHeight, height - 10) end
        if meter and meter.w1Height then meter.w1Height = math.min(meter.w1Height, height) end
        local cd = m.cooldownManager
        if cd and cd.ess_y then cd.ess_y = math.max(cd.ess_y, height + 178 - math.floor(view.height / 2)) end
        if bars and view.width < 1130 then bars.bar1Size, bars.bar2Size = 41, 41 end
        if bars then bars.bar3Point, bars.bar3X, bars.bar3Y, bars.bar3Rows = 8, 0, 48, 1 end
    elseif layout == "blizzard" and (view.width < 1660 or view.height < 760) then
        local width = math.max(200, math.min(496, math.floor(view.width / 2 - 314)))
        if chat and chat.lockWindowSize then
            chat.windowWidth = math.min(chat.windowWidth, width)
            chat.windowHeight = math.min(chat.windowHeight, math.max(80, math.floor(view.height / 2 - 278)))
        end
        if data then data.bar1Width = width end
    elseif layout == "preMidnight" and (view.width < 1500 or view.height < 850) then
        if chat and chat.lockWindowSize then
            chat.windowWidth = math.min(chat.windowWidth, math.max(200, math.floor(view.width / 2 - 397)))
            chat.windowHeight = math.min(chat.windowHeight, math.max(80, math.floor(view.height / 2 - 254)))
        end
        if bars and view.width < 1160 then
            for i = 1, 4 do
                bars["bar" .. i .. "Size"] = 16
                bars["bar" .. i .. "X"] = i % 2 == 1 and -102 or 102
            end
            bars.bar1Y, bars.bar2Y = 31, 31
        end
        if m.objectives and view.width < 1270 then m.objectives.height = math.min(m.objectives.height, 288) end
        if m.actionTracker then m.actionTracker.anchorTarget, m.actionTracker.x = 1, -6 end
    end
end
-- Reserve the right column for a readable quest list, with the meters
-- beneath it. The original profiles use fixed heights on a tall canvas.
local function FitRightColumn(m, view, layout)
    local map, tracker, meter = m.minimap, m.objectives, m.damageMeter
    if not map or not tracker or not meter or tracker.dockBelowMinimap then return end
    if layout ~= "modernDark" and layout ~= "blizzard" then return end
    if type(map.size) ~= "number" or type(meter.w1Height) ~= "number" then return end
    local modern = layout == "modernDark"
    local height = math.floor(view.height)
    local short = height < 900
    if short or modern and view.width < 1200 then map.size = math.min(map.size, 180) end
    local top = -(map.y or 0) + map.size + 32
    tracker.y = -top
    tracker.width = math.max(220, math.min(tracker.width, math.floor(view.width * .23)))
    local bottom = meter.w1Y
    local cutoff = math.max(112, height - top - 236 - bottom)
    if modern then
        meter.w1Height = math.min(meter.w1Height, cutoff)
        local side = math.max(210, math.floor(view.width / 2 - 332))
        meter.w1Width = math.min(meter.w1Width, side)
        local chat = m.chat
        if chat and chat.lockWindowSize then
            chat.windowWidth = math.max(200, math.min(chat.windowWidth, side - 2 * chat.padding))
        end
        bottom = bottom + meter.w1Height
    else
        local width = math.min(meter.w1Width, math.max(150, math.floor(view.width / 2 - (view.width < 1200 and 350 or 454))))
        meter.w1Width, meter.w2Width = width, width
        meter.w1Height = math.min(meter.w1Height, math.floor(cutoff * .55))
        meter.w2Height = math.min(meter.w2Height, cutoff - meter.w1Height - 8)
        meter.w2Y = math.min(meter.w2Y, bottom + cutoff - meter.w2Height)
        bottom = meter.w2Y + meter.w2Height
    end
    if modern and view.width < 2080 then
        -- The cast and aura rails extend further right than the target.
        -- On short screens fit the list next to the map, above those rails.
        if Suite.Presets.CompactDark(view) then
            tracker.x, tracker.y = -map.size - 30, -40
            tracker.width = math.max(220, math.min(tracker.width, math.floor(view.width / 2 - map.size - 202)))
            top = 40
        end
        bottom = math.max(bottom, Suite.Presets.ModernPanelHeight(view) + 272)
    end
    tracker.height = math.max(220, math.min(tracker.height, height - top - bottom - 12))
end

-- Notices are transient. Keep their lanes clear of permanent controls,
-- including the XP strip while levelling and the handheld chat header.
function Layout.PrepareNotices(m, view, layout)
    FitHud(m, view, layout)
    FitRightColumn(m, view, layout)
    local narrow, deck, chat = view.width < 1450, layout == "deck", m.chat
    local rolls, toast, quest, banner = m.lootRolls, m.lootToastFilter, m.questProgress, m.announcements
    if rolls and layout ~= "wayfarer" then
        local top = chat and chat.enabled and chat.lockWindowPosition and (chat.windowY + chat.windowHeight + 48) or 220
        rolls.scale = narrow and 80 or 90
        if deck then
            rolls.point, rolls.x, rolls.y = 8, 0, math.ceil((12 + 60 * Layout.CompactScale(view)) * 100 / rolls.scale)
            if view.width < 1200 then rolls.x = view.width < 1100 and -100 or -64 end
        elseif layout == "blizzard" and (narrow or view.height < 860) then
            rolls.point, rolls.x, rolls.y, rolls.scale = 1, 208, -math.ceil((view.height / 2 + 5) / .8), 80
        elseif layout == "preMidnight" and (view.width < 1500 or view.height < 850) then
            rolls.point, rolls.x, rolls.y, rolls.scale = 2, view.width < 1200 and -235 or narrow and -310 or -240, -338, 80
            if view.width < 1100 then rolls.width, rolls.x, rolls.scale, rolls.y = 300, -304, 70, -387 end
        elseif layout == "modernDark" and (view.width < 1820 or view.height < 900) then
            rolls.point, rolls.width, rolls.scale = 1, 300, view.width < 1120 and 55 or 70
            rolls.x, rolls.y = math.ceil((not Suite.Presets.CompactDark(view) and 25400 or 21400) / rolls.scale), -math.ceil(6500 / rolls.scale)
        else
            if layout == "nexus" and (view.width < 1600 or view.height < 900) then
                rolls.scale, rolls.width = (view.width < 1240 or view.height < 790) and 55 or 70, 310
            end
            rolls.y = math.ceil(math.min(view.height - 120, top) * 100 / rolls.scale)
        end
    end
    if toast then
        toast.scale = narrow and 75 or 90
        if deck then
            local y = chat and chat.enabled and chat.lockWindowSize and chat.windowHeight + 102 or 84
            toast.point, toast.x, toast.y = 1, 18, -math.ceil(y * 100 / toast.scale)
        elseif layout == "modernDark" then
            toast.y = -10
            if Suite.Presets.CompactDark(view) then toast.scale = view.height < 750 and 50 or (view.height < 810 or view.width < 1054) and 60 or 75 end
        elseif layout == "wayfarer" then
            toast.x, toast.y = math.ceil(42000 / toast.scale), -math.ceil(34800 / toast.scale)
            if view.width < 1100 then
                toast.x, toast.y, toast.scale = 564, -924, 50
            elseif view.width < 1180 then
                toast.x, toast.y, toast.scale = 746, -636, 55
            end
        elseif layout == "nexus" and (narrow or view.height < 900) then
            toast.point, toast.x, toast.y, toast.scale = 7, math.ceil((24 + 479 * Layout.NexusScale(view)) / .55), 148, 55
        end
    end
    local custom = { sha = Suite.InstallerSha, cinematic = Suite.InstallerCinematic, glow = Suite.InstallerGlow, yulu = Suite.InstallerYulu }
    if custom[layout] then custom[layout].Modules(m, view) end
    Suite.Presets.FitTopRows(m, view, layout)
    Suite.Presets.FitChatInput(m.chat, layout, view)
    if layout == "nexus" then return end
    if layout == "wayfarer" then
        if quest then quest.x, quest.y, quest.scale, quest.maxNotices = 0, -282, 100, 1 end
        return
    end
    if banner then
        banner.anchor, banner.x, banner.y = 1, 0, -55
        banner.scale = narrow and 60 or 75
    end
    if quest then
        quest.x, quest.y, quest.scale = 0, narrow and -122 or -146, 100
        quest.maxNotices, quest.duration = view.height < 850 and 1 or 2, 3.5
        if layout == "cinematic" then quest.maxNotices, quest.duration = 1, 3 end
        if layout == "preMidnight" then
            if banner then banner.y = -math.ceil(6200 / banner.scale) end
            quest.x, quest.y, quest.width = math.floor(164 - view.width / 2), -44, 300
            quest.maxNotices = 1
            if toast then toast.y = -130 end
        else
            quest.cardStyle = 2
        end
    end
end
