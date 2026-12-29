local _, Suite = ...
-- Factory modules and skins live in the core. The gallery, frame presets
-- and other layouts load on demand from MSUF_Suite_Presets.
local Presets = { addon = "MSUF_Suite_Presets" }
Suite.Presets = Presets
local published, attempted = false, false

-- MSUF_Suite_Presets/Register.lua passes its table once all presets ran.
function Presets.Publish(source)
    for key, value in pairs(source) do
        if type(value) == "string" then Suite[key] = value end
    end
    Presets.blizzardLooks = source.BlizzardLooks
    Presets.samples = source.InstallerSamples
    published = true
end

-- True once the presets are available. The first call loads the addon; its
-- completed registration, not LoadAddOn's result, decides (some Forever builds
-- report a diagnostic after the addon ran). A missing or disabled addon leaves
-- the strings unset, which every caller treats as an unavailable preset.
function Presets.Load()
    if published or attempted or Suite.InCombat() then return published end
    attempted = true
    if not Suite.Client.IsAddOnLoaded(Presets.addon) then C_AddOns.LoadAddOn(Presets.addon) end
    return published
end

-- A preset string by its Suite name, such as "ModernDarkUnitFramesCompact".
function Presets.Get(key)
    if Suite[key] == nil then Presets.Load() end
    return Suite[key]
end

-- Installer layout id -> the name its preset strings start with. Pre-Midnight
-- has a WoW Forever edition, which the Forever client prefers.
local LAYOUTS = { modernDark = "ModernDark", blizzard = "Blizzard", darkRaid = "DarkRaid",
    preMidnight = "PreMidnight", wayfarer = "Wayfarer", centered = "Centered", deck = "Deck",
    nexus = "Nexus", glow = "Glow", cinematic = "Cinematic", yulu = "Yulu", sha = "Sha" }

function Presets.IsLayout(layout)
    return LAYOUTS[layout] ~= nil
end

-- part: "Frames", "Module" or "Skin". Nil when the layout is no preset or its
-- presets could not load.
function Presets.Layout(layout, part)
    local name = LAYOUTS[layout]
    if not name then return nil end
    local suffix = part .. "Compact"
    if layout == "preMidnight" and Suite.Client.isForever then
        return Presets.Get("PreMidnightForever" .. suffix) or Presets.Get(name .. suffix)
    end
    return Presets.Get(name .. suffix)
end

local function Shallow(source)
    local result = {}
    for key, value in pairs(source) do result[key] = value end
    return result
end

-- Loot style IDs are saved in profiles. Keep Wayfarer at 6 and append new
-- entries without reordering. These colors describe surfaces, not gameplay
-- states such as class, item quality, completed quests or expiring rolls.
local themes = {}
Suite.PresetLootStyles = {}
local function Theme(key, label, background, border, accent, text, muted, header, title)
    local list = Suite.PresetLootStyles
    local theme = { label = label, look = 6 + #list, background = background, border = border,
        accent = accent, text = text, muted = muted, header = header, title = title }
    list[#list + 1], themes[key] = theme, theme
end
Theme("wayfarer", "Wayfarer", "181816", "a28655", "efc67d", "f5e8cb", "c9b99b", "262119", "f1dfb8")
Theme("preMidnight", "Modern Raid UI", "0e0e10", "39393e", "b6b0cc", "f1f1ed", "c0bfc9", "19191d", "f1f1ed")
Theme("blizzard", "MSUF Blizzard", "10131b", "ad8542", "ffd15d", "fff5dc", "d8ccad", "1a1e2b", "ffd682")
Theme("modernDark", "Modern Dark", "090e10", "284a49", "68c7ba", "f0f7f7", "bacac8", "122021", "a6e2d9")
Theme("nexus", "Nexus", "10151e", "394f6c", "8bb8df", "f0f6ff", "b7c8dd", "192334", "d3e6fa")
Theme("centered", "Centered UI", "0b121b", "324762", "78b7e9", "f2f8ff", "b3c4d6", "142030", "b9defa")
Theme("deck", "Steam Deck", "101216", "715137", "f1b269", "fff8ec", "d7ccbd", "251e19", "ffcf8f")
Theme("glow", "Portrait Focused Glow", "14121c", "684983", "59e3db", "f7edff", "d1c5e1", "241930", "dab9ff")
Theme("yulu", "Yulu Style", "030304", "080809", "ffca48", "ffffff", "c0bec0", "141415", "ffdb6d")
Theme("cinematic", "Cinematic", "14110f", "59472f", "e3ba73", "f5ead6", "c1b6a4", "211c18", "f5dfb7")
Theme("sha", "Sha Season 1", "090a0b", "202324", "28dfac", "ffffff", "b2b6b5", "101313", "e5cc82")

local function MeterColors(c, theme, layout)
    c.bgColor, c.headerColor, c.borderColor = theme.background, theme.header, theme.border
    c.barColor, c.titleColor = theme.accent, theme.title
    -- Give the bars a known backing, even on snow. Preserve class tint and
    -- leave enough contrast for pale labels across a full white priest bar.
    c.trackColor, c.trackAlpha = "08090b", 100
    -- Rows already anchor the single-line name to the left of the value.
    -- Let the available width truncate it instead of cutting every name at nine.
    c.nameMaxChars, c.showRealm = 0, false
    c.barAlpha = (layout == "wayfarer" or layout == "cinematic") and 35 or 40
    if layout == "deck" then
        c.leftSize, c.rightSize, c.titleSize = 13, 13, 13
    elseif layout == "blizzard" then
        c.leftSize, c.rightSize = 12, 12
    end
end

local function SetupColors(m, layout)
    local theme = themes[layout]
    if not theme then return end
    for _, id in ipairs({ "lootWindow", "lootToastFilter", "lootRolls" }) do
        if m[id] then m[id].look = theme.look end
    end
    if m.damageMeter then MeterColors(m.damageMeter, theme, layout) end
    if m.buffReminders and (layout == "modernDark" or layout == "blizzard") then
        local r = m.buffReminders
        r.borderColor, r.reminderGlowColor = theme.border, theme.accent
        r.class_glow, r.class_glowColor = 3, theme.accent
    end
    local chat, tracker, banner, quest = m.chat, m.objectives, m.announcements, m.questProgress
    if chat and layout ~= "wayfarer" then
        chat.accentColor = theme.accent
        if layout ~= "blizzard" then
            chat.panelColor, chat.borderColor, chat.inputColor = theme.background, theme.border, theme.background
            chat.tabActiveColor, chat.tabInactiveColor = theme.title, theme.muted
        end
    end
    if tracker and layout ~= "wayfarer" and layout ~= "nexus" then
        tracker.backgroundColor, tracker.mutedColor = theme.background, theme.muted
        tracker.titleColor, tracker.questsColor, tracker.focusedColor = theme.title, theme.accent, theme.accent
        tracker.textColor, tracker.dividerColor = theme.text, theme.border
        if layout == "modernDark" or layout == "blizzard" then tracker.backgroundOpacity = 58 end
    end
    if m.minimap and layout ~= "wayfarer" and layout ~= "nexus" then m.minimap.infoLocationColor = theme.title end
    if banner and layout ~= "wayfarer" and layout ~= "nexus" then
        banner.colorStyle, banner.backgroundColor = 2, theme.background
        banner.zoneColor, banner.subtitleColor = theme.title, theme.text
        banner.questColor, banner.noticeColor = theme.accent, theme.accent
    end
    if quest and layout ~= "nexus" then
        quest.backgroundColor, quest.borderColor, quest.barTrackColor = theme.background, theme.border, theme.header
        quest.questTitleColor, quest.textColor, quest.progressColor = theme.title, theme.text, theme.accent
    end
end

-- Generate independent cards only for a setup choice or its reset snapshot.
-- Modern Raid and Wayfarer already carry authored colors and dimensions.
local function SetupTooltips(m, layout)
    local t
    if layout == "preMidnight" or layout == "wayfarer" then
        local saved = m.tooltipAppearance
        if not saved or not saved.configured then return end
        -- The only nested layout fields are flat RGBA arrays.
        t = Shallow(saved.tooltipLayout)
        for key, value in pairs(t) do
            if type(value) == "table" then t[key] = Shallow(value) end
        end
    elseif layout == "blizzard" then
        t = { height = 48, iconSize = 32, x = 10, cardSurface = "split", unitHealthHeight = 14,
            fillColor = { .045, .066, .118, .98 }, endColor = { .014, .022, .049, .98 },
            headerColor = { .112, .133, .193, .91 }, borderColor = { .68, .52, .26, .93 },
            titleColor = { 1, .84, .51, 1 }, accentColor = { .84, .70, .36, 1 } }
    elseif layout == "modernDark" then
        t = { height = 42, iconSize = 26, x = 8, unitHealthHeight = 10,
            fillColor = { .036, .048, .057, .98 }, borderColor = { .17, .24, .26, .90 },
            titleColor = { .94, .97, .97, 1 }, accentColor = { .345, .725, .69, 1 } }
    elseif layout == "nexus" then
        t = { height = 44, iconSize = 30, x = 9, unitHealthHeight = 12,
            fillColor = { .065, .103, .164, .98 }, endColor = { .021, .036, .071, .98 },
            borderColor = { .27, .45, .68, .90 }, titleColor = { .87, .94, 1, 1 },
            accentColor = { .44, .68, .90, 1 } }
    elseif layout == "centered" then
        t = { height = 40, iconSize = 24, x = 7, rule = false, unitHealthHeight = 9,
            fillColor = { .042, .054, .069, .96 }, borderColor = { .33, .42, .53, .78 },
            titleColor = { .95, .97, 1, 1 }, accentColor = { .65, .79, .92, 1 } }
    elseif layout == "deck" then
        t = { height = 48, iconSize = 36, x = 10, borderWidth = 2,
            unitHealthHeight = 20, unitHealthTextSize = 13, unitHealthTextFormat = "percent",
            fillColor = { .027, .035, .051, 1 }, borderColor = { .80, .54, .24, 1 },
            titleColor = { 1, 1, 1, 1 }, accentColor = { .95, .65, .31, 1 } }
    elseif layout == "glow" then
        t = { height = 46, iconSize = 32, x = 10, paletteDirection = "HORIZONTAL", unitHealthHeight = 12,
            fillColor = { .109, .061, .165, .98 }, endColor = { .024, .106, .126, .98 },
            borderColor = { .63, .41, .83, .91 }, titleColor = { .97, .93, 1, 1 },
            accentColor = { .35, .89, .86, 1 } }
    elseif layout == "sha" then
        t = { height = 40, iconSize = 24, x = 8, rule = false, unitHealthHeight = 8,
            fillColor = { .035, .039, .043, .96 }, borderColor = { .125, .137, .141, 1 },
            titleColor = { .898, .8, .51, 1 }, accentColor = { .157, .875, .675, 1 } }
    elseif layout == "yulu" then
        t = { height = 40, iconSize = 24, x = 9, rule = false, unitHealthHeight = 12,
            fillColor = { 0, 0, 0, .98 }, borderColor = { .025, .025, .025, 1 },
            titleColor = { 1, .84, .32, 1 }, accentColor = { 1, .8, .28, 1 } }
    elseif layout == "cinematic" then
        t = { height = 38, iconSize = 22, x = 7, rule = false, unitHealthHeight = 8,
            fillColor = { .086, .071, .057, .94 }, endColor = { .026, .024, .023, .94 },
            borderColor = { .68, .54, .32, .62 }, titleColor = { .99, .91, .75, 1 },
            accentColor = { .89, .73, .45, 1 } }
    else
        return
    end
    if layout ~= "preMidnight" and layout ~= "wayfarer" then
        t.palette, t.paletteGradient = true, t.endColor ~= nil
        t.endColor = t.endColor or Shallow(t.fillColor)
        t.borderMode, t.unitHealth = "custom", "show"
        t.unitHealthTexture, t.unitHealthBackground = "Solid", "Solid"
    end
    t.preset, t.lootSurface = "custom", "match"
    t.itemStyle, t.spellStyle, t.unitStyle, t.questStyle, t.lootStyle = "custom", "custom", "custom", "custom", "custom"
    m.tooltipAppearance = { enabled = true, configured = true, itemTooltipStyle = "card", tooltipLayout = t }
end

-- The host owns the unit-frame provider. Only a full install calls this,
-- once the new profile is active and before committing the UI scale.
function Presets.ApplyFrameTooltips(profile, colors)
    local config = profile.suite.modules.tooltipAppearance
    if not config or not config.enabled or colors and colors.unit == "blizzard" then return true end
    if not Suite.Client.AddOnEnabled("MSUF_Suite_Tooltips") then return true end
    local host = Suite.HostBridge.UnitFrameTooltipAPI()
    if not host then return true end
    return host.SetUnitFrameTooltipSetting("unitTooltipProvider", "MSUF")
        and host.SetUnitFrameTooltipSetting("unitTooltipAnchor", "CURSOR")
end

-- Keep the cached decoder result pristine. Only the setup defaults below
-- change before a full private copy is made by PreparedProfile at install.
function Presets.SetupProfile(source, layout)
    local profile, suite = Shallow(source), Shallow(source.suite)
    local modules = Shallow(suite.modules)
    profile.suite, suite.modules = suite, modules
    for _, key in ipairs({ "lootRolls", "objectives", "announcements", "questProgress",
        "characterPanel", "xpBar", "lootToastFilter", "flightTimer", "damageMeter", "minimap", "chat", "lootWindow", "actionbars",
        "bags", "merchantQuestNeeds", "keyAudit", "dailyComfort", "buffReminders", "groupFinderExitReminder",
        "battleRes", "waypointLists", "tooltipDetails", "cursorEffects" }) do
        if modules[key] then modules[key] = Shallow(modules[key]) end
    end
    Presets.SetupDefaults(modules, layout)
    return profile
end

-- Used only for fresh installer choices and their reset snapshot. Never
-- rewrite a live profile or a saved opt-out when an addon update loads.
function Presets.SetupDefaults(m, layout)
    SetupTooltips(m, layout)
    SetupColors(m, layout)
    Suite.InstallerProfiles.SetupUtilities(m, layout)
    if layout == "yulu" and Suite.Client.isForever and m.cursorEffects then m.cursorEffects.enabled = false end
    if m.actionbars and (layout == "cinematic" or layout == "glow") then
        -- Keep a spell alert border but leave the central cooldown proc as the focal point.
        m.actionbars.procGlow, m.actionbars.cooldownReadyFlash = 2, false
    end
    for _, key in ipairs({ "lootRolls", "objectives", "announcements", "questProgress",
        "characterPanel", "xpBar", "lootToastFilter" }) do
        if m[key] then m[key].enabled = true end
    end
    if m.flightTimer then
        m.flightTimer.enabled = Suite.Client.isForever == true
        m.flightTimer.routePreview, m.flightTimer.showStops = true, true
    end
    if m.characterPanel then m.characterPanel.mode = Suite.CharacterPanelMode.SUITE end
    if m.objectives then
        m.objectives.nativeOutsideRaids = false
        m.objectives.animateQuestCollapse, m.objectives.showQuestItems = true, true
    end
    if m.announcements then
        m.announcements.animateBanner = true
        m.announcements.quests, m.announcements.eventToasts, m.announcements.zone = true, true, true
    end
    if m.questProgress then
        m.questProgress.animate, m.questProgress.showCompleted = true, true
        m.questProgress.replaceBlizzard, m.questProgress.showReady = true, true
    end
    if m.lootRolls then
        local r = m.lootRolls
        r.showCounts, r.showResults, r.epicGlow, r.urgentTimer = true, true, true, true
        if layout ~= "wayfarer" then
            r.width, r.rowHeight, r.rowGap, r.maxRows, r.growth = 320, 52, 4, 2, 2
            r.point, r.x, r.y, r.scale = 7, 18, 262, 90
        end
    end
    if m.lootToastFilter then
        local t = m.lootToastFilter
        t.minQuality, t.point, t.x, t.y, t.scale = 3, 1, 16, -100, 90
        if layout == "cinematic" then
            t.minQuality, t.displaySeconds, t.fadeIn, t.fadeOut = 2, 4, .25, .6
        end
    end
    Suite.ExperienceBarLayout.Style(m.xpBar, layout)
    if layout == "blizzard" or layout == "preMidnight" then
        local xp = m.xpBar
        if xp then
            xp.point, xp.width, xp.height, xp.x, xp.y, xp.scale = 2, 320, 16, 0, -6, 100
            xp.displayStyle, xp.hideBlizzard, xp.hideBlizzardTracking = 4, true, true
        end
    end
end

-- Two rows of seven native micro buttons share the meter's width. Reserve
-- their full click area even when the mouseover artwork is hidden.
local function DeckMenuScale(width)
    return math.max(.5, math.min(1, math.floor(100 * width / (7 * 40)) / 100))
end

function Presets.FitPanelMenu(menu, skinText, m)
    if skinText == Suite.GlowSkinCompact and m.minimap then
        local map = m.minimap
        menu.layoutY, menu.layoutWidth = map.y - map.size - 8, map.size
        menu.buttonSize = math.min(21, math.floor(map.size / 7))
    elseif skinText == Suite.CinematicSkinCompact and m.minimap then
        local map, xp = m.minimap, m.xpBar
        menu.layoutWidth, menu.layoutX = (xp or map).width or map.size, (xp or map).x
        menu.layoutY = (xp and xp.y - xp.height or map.y - map.size) - 8
        menu.buttonsPerLine = 7
        menu.scale, menu.padding = Suite.InstallerCinematic.MenuMetrics(menu.layoutWidth)
    elseif (skinText == Suite.ShaSkinCompact or skinText == Suite.NexusSkinCompact or skinText == Suite.YuluSkinCompact) and m.minimap then
        local map = m.minimap
        menu.layoutY, menu.layoutWidth = map.y - map.size - 20, math.max(150, map.size)
        if menu.layoutWidth < 280 then menu.buttonsPerLine, menu.scale = 7, .5 end
    elseif skinText == Suite.ModernDarkSkinCompact then
        -- Between the footer and the mouseover action row.
        menu.layoutY, menu.scale = 26, .5
    elseif skinText == Suite.BlizzardSkinCompact and m.damageMeter then
        local width = math.max(160, m.damageMeter.w1Width)
        menu.layoutWidth, menu.spacing = width, 0
        if width < 280 then menu.buttonsPerLine, menu.scale = 7, .5 end
    end
end

function Presets.FitDeckMenu(menu, meter)
    menu.layoutPoint, menu.layoutRelativePoint, menu.orientation = "BOTTOMRIGHT", "BOTTOMRIGHT", "horizontal"
    menu.layoutX, menu.layoutY, menu.layoutWidth = meter.w1X, 12, meter.w1Width
    menu.buttonsPerLine, menu.scale = 7, DeckMenuScale(meter.w1Width)
end

function Presets.FitDeckMeter(meter, view, scale, width)
    meter.w1Width = math.max(190, meter.w1Width)
    meter.w1X = -width - 48
    meter.w1Y = 20 + math.ceil(80 * DeckMenuScale(meter.w1Width))
    local room = math.floor(view.height / 2 - 306 * scale) - meter.w1Y
    meter.w1Height = math.max(73, math.min(room, math.floor(126 * scale)))
    if meter.w1Height < 81 then meter.headerHeight, meter.barHeight = 18, 17 end
    meter.w1LoadVisibility = 5
end

function Presets.ModernPanelHeight(view)
    return math.max(160, math.min(250, math.floor(view.height - 652)))
end

function Presets.CompactDark(view)
    return view.height < 1080 or view.width < 1600
end

-- Reserve a full raid independently from the five-player party. Use the
-- same cell geometry for the smaller Mythic roster, where it is enabled.
function Presets.RaidGrid(f, view, layout)
    local wide, h, width = view.width >= 1450, view.height, view.width
    local x, y, cols, w, height = 12, 0, 8, 92, 40
    if layout == "deck" then
        local scale = Suite.InstallerLayout.CompactScale(view)
        local room = width / 2 + f.player.offsetX - f.player.width / 2 - 22
        cols, y = room < 360 and 4 or 5, h - math.max(70, math.ceil(82 * scale))
        w = math.min(94, math.floor(room / cols) - 2)
        height = math.max(22, math.min(39, math.floor((y - 110 - 278 * scale - (wide and 139 or 116)) / (40 / cols)) - 2))
        y = y - (height + 2) * (40 / cols) + (height == 22 and 12 or 2)
    elseif layout == "centered" then
        cols, y = h < 920 and 8 or 5, math.max(wide and 238 or 200, math.floor(h / 2) - 250)
        w = math.min(94, math.floor((width / 2 + 120) / cols) - 2)
        height = math.min(39, math.floor((h / 2 + 32 - y) / (40 / cols)) - 2)
    elseif layout == "modernDark" then
        y = -f.focus.offsetY + 38
        local room = math.max(h - 490, math.min(412, h - 400)) - y - 6
        cols = room < 8 * 30 and 8 or 5
        w = Presets.CompactDark(view) and math.min(91, math.floor((f.boss.offsetX - 20) / cols) - 2) or 94
        height = math.max(26, math.min(42, math.floor(room / (40 / cols)) - 2))
    elseif layout == "preMidnight" then
        -- Two indicator rows, one aura row and a name strip. Keep the
        -- bottom edge fixed above the player's defensives and resources.
        height = width >= 1500 and h >= 900 and 58 or 46
        local drop = Suite.InstallerProfiles.RaidFocus(f, view, height)
        y = math.floor(h / 2) + 108 + drop - 5 * (height + 2)
        w = math.max(46, math.min(94, math.floor((width / 2 - 110) / 8) - 2))
    else
        y = wide and h >= 800 and 238 or 200
        local room = width + f.boss.offsetX - f.boss.width - 22
        cols = room < 8 * 82 and 10 or 8
        w = math.min(102, math.floor(room / cols) - 2)
        height = math.max(w < 73 and 31 or 22, math.min(46, math.floor((h / 2 - y - 8) / (40 / cols)) - 2))
    end
    w, height = math.max(45, w), math.max(17, height)
    for _, key in ipairs({"gf_raid", "gf_mythicraid"}) do
        local g = f[key]
        if g and g.enabled then
            g.anchorToFrame, g.anchorPoint, g.point, g.relativePoint = "UIParent", "TOPLEFT", "TOPLEFT", "TOPLEFT"
            g.offsetX, g.offsetY, g.spacing, g.width, g.height = x, -y, 2, w, height
            local rows = 40 / cols
            if key == "gf_mythicraid" then rows = math.ceil(20 / cols) end
            if g.growth == "RIGHT" then g.maxColumns, g.unitsPerColumn = rows, cols
            else g.maxColumns, g.unitsPerColumn = cols, rows end
            g.nameFontSize = math.min(g.nameFontSize or 11, height < 26 and 9 or 11)
        end
    end
end

-- Narrow Nexus screens use five columns, with space below the grid for the player.
function Presets.NexusGrid(g)
    g.maxColumns, g.unitsPerColumn, g.offsetY, g.spacing = 5, 8, 36, 2
    g.height, g.nameFontSize, g.powerHeight = 38, 9, 3
end

-- Leave room for Forever threat above 100% and the adjacent HP value.
local function Threat(row, anchor, x, y, size)
    row.showThreatIndicator, row.threatIndicatorBackground = true, true
    row.threatIndicatorSize, row.threatIndicatorAnchor = size, anchor
    row.threatIndicatorOffsetX, row.threatIndicatorOffsetY = x, y
end

function Presets.ThreatBeside(row, left, font)
    Threat(row, left and "RIGHT" or "LEFT", (left and -1 or 1) * (row.width + 7), 0, math.min(12, font))
end

-- In narrow columns the neighbours are portraits, lists or other units.
-- Keep HP and threat at opposite ends above the embedded resource strip.
local function SplitHealth(row)
    local lift = row.showPowerBar and math.ceil((row.powerBarHeight or 0) / 2) or 0
    local font = math.min(12, row.hpTextCenterFontSize or row.hpFontSize or 10)
    local size = (row.width < 110 or row.textCenter == "NONE") and 9 or 10
    local inset = row.width < 110 and 3 or 4
    Threat(row, "LEFT", inset, lift, size)
    if row.textCenter == "NONE" then return end
    row.directHealthCenterPoint, row.directHealthCenterRelativePoint = "RIGHT", "RIGHT"
    row.directHealthCenterOffsetX, row.directHealthCenterOffsetY = -inset, lift
    row.hpTextCenterFontSize = font
    if row.width < 6 * size + 8 * font + 16 then row.textCenter = "PERCENT" end
end

-- These styles keep the name inside the bar. Bound the text between the
-- existing marker space, the threat label and the right-aligned values.
local function InlineValues(row, inset)
    row.directTextLayout = true
    local power = row.showPowerText
    local hp = power and 9 or 11
    local right = power and 41 or 6
    local threat = right + 4 * hp + 5
    row.textRight = "PERCENT"
    Threat(row, "RIGHT", -threat, 1, 9)
    row.directNamePoint, row.directNameRelativePoint = "LEFT", "LEFT"
    row.directNameOffsetX, row.directNameOffsetY = inset, 1
    row.directNameWidth = row.width - inset - threat - 54
    row.nameFontSize = math.min(power and 10 or 12, row.nameFontSize or 12)
    row.directHealthRightPoint, row.directHealthRightRelativePoint = "RIGHT", "RIGHT"
    row.directHealthRightOffsetX, row.directHealthRightOffsetY, row.hpTextRightFontSize = -right, 1, hp
    if power then
        row.directPowerRightPoint, row.directPowerRightRelativePoint = "RIGHT", "RIGHT"
        row.directPowerRightOffsetX, row.directPowerRightOffsetY = -4, 1
        row.powerTextRight, row.powerTextRightFontSize = "PERCENT", 9
    end
end

function Presets.FitCombatText(f, layout)
    local t, focus, boss = f.target, f.focus, f.boss
    if not (t and focus and boss and t.width and focus.width and boss.width) then return f end
    if layout == "modernDark" then
        t.directNameWidth = math.min(t.directNameWidth or t.width, t.width - 4 * (t.hpTextLeftFontSize or 20) - 24)
    end
    if not Suite.Client.isForever then return f end
    if layout == "blizzard" then
        SplitHealth(t)
        SplitHealth(focus)
        SplitHealth(boss)
    elseif layout == "modernDark" then
        Threat(t, "CENTER", 6, 0, 10)
        InlineValues(focus, 6)
        InlineValues(boss, 6)
    elseif layout == "preMidnight" then
        -- Leave room for threat on the first line of the two-line target.
        t.directNameWidth = math.min(t.directNameWidth or t.width, t.width - 64)
        -- Both frames use the player's top left. Keep focus above the party column.
        local party = f.gf_party
        if party and party.anchorToFrame == "MSUF_player" and focus.anchorToUnitframe == "player" then
            focus.offsetY = math.max(focus.offsetY, party.offsetY + focus.height + 8)
        end
        InlineValues(focus, 5)
        InlineValues(boss, 5)
    elseif layout == "wayfarer" then
        -- The target already has a slot beside its combat icon.
        Presets.ThreatBeside(focus, true, 10)
        InlineValues(boss, 32)
    elseif layout == "nexus" then
        -- The portrait and target of target occupy the right edge.
        Threat(t, "BOTTOM", 0, -17, 10)
        local lane = f.auras3 and f.auras3.perUnit and f.auras3.perUnit.target
        if lane and lane.layout then
            lane.layout.buffGroupOffsetY, lane.layout.debuffGroupOffsetY = -t.height - 21, -t.height - 21
        end
        Presets.ThreatBeside(focus, true, 10)
        Presets.ThreatBeside(boss, true, 10)
    elseif layout == "deck" then
        Presets.ThreatBeside(t, true, 10)
        SplitHealth(focus)
        Presets.ThreatBeside(boss, true, 10)
    elseif layout == "centered" then
        Presets.ThreatBeside(t, false, 10)
        Presets.ThreatBeside(focus, false, 10)
        SplitHealth(boss)
    elseif layout == "glow" then
        Presets.ThreatBeside(t, false, 10)
        Presets.ThreatBeside(focus, false, 10)
        Presets.ThreatBeside(boss, true, 10)
    end
    return f
end

function Presets.CopyCombatText(source, layout)
    if not source or not source.target then return source end
    return Presets.FitCombatText(Suite.CopyValue(source), layout)
end

function Presets.BlizzardFrames(source, view)
    if not source or not source.general or not source.boss or not source.focus
        or not source.player or not source.target or not source.gf_party then return source end
    local f = Suite.CopyValue(source)
    local g, boss, focus = f.general, f.boss, f.focus
    local x = view.width < 1200 and 246 or 350
    f.player.offsetX, f.target.offsetX = -x, x
    f.player.offsetY, f.target.offsetY = -130, -130
    f.player.detachedPowerBarOffsetX, f.player.detachedPowerBarOffsetY = x, -26
    focus.point, focus.relativePoint, focus.offsetX = "TOPLEFT", "TOPLEFT", 28
    focus.offsetY = -math.floor(view.height / 2)
    boss.point, boss.relativePoint = "TOPRIGHT", "TOPRIGHT"
    boss.offsetX, boss.offsetY, boss.spacing = -382, -175, -62
    g.bossCastbarWidth, g.bossCastbarHeight = boss.width, 13
    g.bossCastbarOffsetX, g.bossCastbarOffsetY = 0, 0
    for _, key in ipairs({ "Player", "Target", "Focus" }) do
        local p, row = "castbar" .. key, f[key:lower()]
        g[p .. "BarWidth"], g[p .. "OffsetX"] = row.width, 0
        g[p .. "OffsetY"] = -row.height - (g[p .. "BarHeight"] or 18) - 5
    end
    Presets.RaidGrid(f, view, "blizzard")
    return Presets.FitCombatText(f, "blizzard")
end

function Presets.RaidFrames(source, view)
    if not source or not source.general or not source.focus then return source end
    local f = view.width < 1200 and Suite.InstallerLayout.NarrowFrames(source, "preMidnight") or Suite.CopyValue(source)
    Presets.RaidGrid(f, view, "preMidnight")
    f.general.castbarFocusOffsetY = 8
    if f.boss and view.width < 1410 and view.height < 860 then
        f.boss.height, f.boss.spacing, f.general.bossCastbarHeight = 25, -41, 12
    end
    if view.height < 760 then
        f.general.castbarTargetOffsetY = view.width < 1270 and -49 or view.height < 740 and 22 or 32
        if view.width < 1270 then
            f.general.castbarTargetBarHeight = 13
            f.general.castbarTargetBarWidth = math.min(209, math.floor(view.width / 2 - 318))
        end
    end
    return Presets.FitCombatText(f, "preMidnight")
end

-- Keep the five party members in the same column as focus. Leave room
-- above the cast for the maximum three personal loot notifications.
function Presets.ModernParty(frames, view)
    local p, focus = frames.gf_party, frames.focus
    local h = view.height
    local y = h < 750 and 111 or h < 810 and 128 or h < 1020 and 150 or 180
    focus.point, focus.relativePoint, focus.offsetX, focus.offsetY = "TOPLEFT", "TOPLEFT", 16, -y
    if not p then return end
    p.point, p.relativePoint, p.offsetX, p.offsetY = "TOPLEFT", "TOPLEFT", 16, -y - 38
    p.width, p.spacing = focus.width, 2
    p.height = h < 750 and 31 or h < 810 and 33 or h < 1020 and 41 or 55
end

-- Match type to the fitted columns. These are private layout copies, so
-- resizing a preview never ratchets down a saved font or the next preview.
local function ColumnType(m, layout)
    local chat, meter, rolls = m.chat, m.damageMeter, m.lootRolls
    if layout == "modernDark" then
        if chat and chat.windowWidth and chat.windowWidth < 480 then
            local size = chat.windowWidth < 320 and 14 or 16
            chat.fontSize, chat.tabFontSize = size, size
        end
        if meter and meter.w1Width and meter.w1Width < 400 then
            local size = meter.w1Width < 260 and 12 or 14
            meter.leftSize, meter.rightSize, meter.titleSize = size, size, size
            meter.headerIconSize, meter.headerHeight = 18, 24
        end
    end
    if rolls and rolls.scale and layout ~= "wayfarer" and (layout == "deck" or rolls.scale < 85) then
        local size = rolls.scale < 70 and 16 or 14
        rolls.nameSize, rolls.remainingSize = size, size
    end
end

-- Applied after the individual layout, including the authored Nexus colors.
-- Only darken the area occupied by the tracker. Leave light gameplay colors alone.
local function FitReading(m, view, layout)
    if not themes[layout] then return end
    local q, meter = m.objectives, m.damageMeter
    if q and q.backgroundOpacity and q.entrySize then
        local opacity = layout == "cinematic" and 69 or layout == "wayfarer" and 67 or 72
        q.backgroundOpacity = math.max(q.backgroundOpacity, opacity)
        q.objectiveSize, q.entrySize = math.max(12, q.objectiveSize), math.max(13, q.entrySize)
        q.sectionSize = math.max(q.entrySize, q.sectionSize)
        q.titleSize = math.max(q.titleSize, q.sectionSize)
        q.fontOutline, q.fontShadow, q.fontShadowOpacity = 2, true, math.max(85, q.fontShadowOpacity)
    end
    if not meter or not meter.w1Width then return end
    if layout == "preMidnight" and view.width >= 1500 and view.height >= 850 then
        -- Two equal columns. Keep the adjacent stacked windows at the right edge.
        local width = math.min(205, math.floor(view.width / 4) - 157)
        meter.w1X = meter.w1X + meter.w2Width - width
        meter.w1Width, meter.w2Width, meter.w3Width = width, width, width
    end
    if meter.w1Width < 190 and meter.headerIconSize then meter.headerIconSize = 14 end
end

function Presets.FitTopRows(m, view, layout)
    ColumnType(m, layout)
    FitReading(m, view, layout)
    Suite.InstallerProfiles.FitUtilities(m, view, layout)
    if layout == "wayfarer" and view.width < 1100 and view.height < 740 and m.actionbars then
        m.actionbars.bar11Size, m.actionbars.bar12Size = 16, 16
    end
    local map, a = m.minimap, m.playerAuras
    if not map or not a then return end
    local raid = layout == "preMidnight"
    local dark = layout == "modernDark"
    if not raid and not dark and layout ~= "blizzard" then return end
    if dark and map.enabled and a.enabled then
        local size = view.height < 900 and 22 or 26
        a.iconWidth, a.iconHeight, a.debuffIconWidth, a.debuffIconHeight = size, size, size, size
        a.x, a.y = map.size, -map.size - 6
        a.spacing, a.rowSpacing, a.debuffOffset = 4, 4, 2 * (size + 4)
        a.perRow = math.floor((map.size - 15) / (size + 4))
        local q = m.objectives
        if q and not (Presets.CompactDark(view) and view.width < 2080) then
            local delta = a.debuffOffset + size - 18
            q.y, q.height = q.y - delta, math.max(220, q.height - delta)
            if view.width < 2080 then q.width = math.max(220, math.min(q.width, math.floor(view.width / 2 - 576))) end
        end
    elseif not dark then
        if raid and view.height < 760 and m.damageMeter then
            m.damageMeter.w1Height = math.min(m.damageMeter.w1Height, 150)
        end
        if not raid and m.objectives then
            local q = m.objectives
            q.height = math.max(220, math.min(q.height, math.floor(view.height / 2 + 90 + q.y)))
            q.y = math.max(q.y, q.height - math.floor(view.height / 2 + 90))
        end
        a.x = -map.elementSize - map.elementDistance - 8
        local room = view.width / 2 + map.x - map.size + a.x - 187
        a.perRow = math.max(2, math.min(a.perRow, math.floor(room / (math.max(a.iconWidth, a.debuffIconWidth) + a.spacing))))
        if raid and m.buffReminders then
            local r = m.buffReminders
            r.point, r.x, r.y, r.size, r.columns = 2, 0, -30, 24, 6
        end
    end
    a.debuffX = -15

end

-- The native input is clamped to the screen. Give it a real slot even
-- during combat, when repositioning message lines is deferred.
function Presets.FitChatInput(chat, layout, view)
    if not (chat and chat.lockWindowPosition and chat.lockWindowSize and chat.padding) or chat.inputTop then return end
    if layout == "wayfarer" or layout == "cinematic" or layout == "darkRaid" then return end
    local height, bottom = 32, 8
    if layout == "deck" then
        -- The first loot notice starts 20 units below the old panel.
        chat.windowY = math.floor(view.height - chat.windowHeight - 58)
    else
        if layout == "modernDark" then
            height, bottom = 30, 28
        elseif layout == "blizzard" then
            height, bottom = 30, 38
        elseif layout == "preMidnight" then
            height, bottom = 28, 6
        end
        local y = math.max(chat.windowY, bottom + height + 2 + chat.padding)
        if layout == "modernDark" or layout == "preMidnight" then
            chat.windowHeight = math.max(80, chat.windowHeight - math.max(0, y - chat.windowY))
        end
        chat.windowY = y
    end
    chat.inputY, chat.inputHeight, chat.inputPushMessages = 0, height, false
end

local function FitLayout(modules, layout, view)
    if not Suite.Finite(view.width) or not Suite.Finite(view.height) or view.width <= 0 or view.height <= 0 then
        -- Older installations of the fixed layouts saved no viewport.
        -- Honor their authored geometry when resetting a single page.
        if layout ~= "nexus" and layout ~= "wayfarer" and layout ~= "centered" and layout ~= "deck"
            and layout ~= "glow" and layout ~= "cinematic" and layout ~= "yulu" and layout ~= "sha" then return end
        view = Suite.InstallerPreviewModel.Viewport()
    end
    local fit = Suite.InstallerLayout
    if layout == "nexus" then fit.PrepareNexus(modules, view)
    elseif layout == "wayfarer" then fit.PrepareWayfarer(modules, view)
    elseif fit.IsCompact(layout) then fit.PrepareCompact(modules, view, layout) end
    fit.PrepareNotices(modules, view, layout)
    Suite.IndicatorLayout.Fit(modules, view)
end

-- Use the native rows. Blizzard wraps debuffs using the global icon scale,
-- so leave the individual rows at their natural size and avoid duplicate lists.
local function SetupPlateAuras(p, layout)
    if not p then return end
    -- Keep native visibility switches intact. Only visible friendlies use names.
    p.friendlyNamesOnly, p.friendlyNPCs = 2, 5
    if layout == "darkRaid" then return end
    for _, group in ipairs(Suite.NameplateStyle.AuraGroups) do
        local key = group.key
        p[key .. "AuraMode"] = 2
        p[key .. "Buffs"], p[key .. "Debuffs"], p[key .. "Control"] = true, true, true
    end
    p.personalAuras, p.friendlyNpcDebuffs = 2, 2
    p.plateStackEnemy, p.plateStackFriendly = 2, 2
    p.auraScaleMode = 2
    p.auraScalePercent = layout == "deck" and 120 or p.nativeSize == 2 and 110 or 100
    p.auraDebuffPadding = layout == "deck" and 7 or 5
end

-- Borrow only the symbol pair from a map style. The layout still owns
-- visibility, the date text and its frame art. Glow and Cinematic supply
-- their own symbols in their bundled profiles.
local MAP_SYMBOL_STYLE = {
    preMidnight = 6, blizzard = 7, modernDark = 9, wayfarer = 10,
    nexus = 12, centered = 8, deck = 2, yulu = 7,
}

-- Apply settings only to private installation and page reset copies.
-- Reset keeps current enable switches, even when setup chose different ones.
function Presets.ApplyLayout(modules, preset)
    if type(preset.overrides) == "table" then
        for id, enabled in pairs(preset.overrides) do
            if modules[id] and type(enabled) == "boolean" then modules[id].enabled = enabled end
        end
    end
    local layout = preset.layout
    if not Presets.IsLayout(layout) then return end
    -- An explicit installer color choice still owns the surface and trim.
    local tooltip = modules.tooltipAppearance
    if layout == "modernDark" and preset.look and tooltip and tooltip.tooltipLayout then
        local t = Shallow(tooltip.tooltipLayout)
        t.palette, t.borderMode, tooltip.tooltipLayout = false, "suite", t
    end
    local style = MAP_SYMBOL_STYLE[layout]
    if modules.minimap and style and not preset.look then
        local pair = Suite.MinimapStylePresets[style]
        modules.minimap.trackingIcon, modules.minimap.calendarIcon = pair.trackingIcon, pair.calendarIcon
    end
    FitLayout(modules, layout, preset)
    -- Apply after geometry and optional looks, including Nexus plate styling.
    SetupPlateAuras(modules.nameplates, layout)
end

-- A workbench restore retains the local setup choice; shared profile strings carry no installer metadata.
function Presets.ResetSelection(preset)
    if type(preset) ~= "table" or not LAYOUTS[preset.layout] then return end
    local clean, looks = { layout = preset.layout }, Suite.SuiteLooks.indexes
    if looks[preset.look] then clean.look = preset.look end
    if looks[preset.skin] or preset.skin == "blizzard" then clean.skin = preset.skin end
    if Suite.Finite(preset.width) and Suite.Finite(preset.height) and preset.width > 0 and preset.height > 0 then
        clean.width, clean.height = preset.width, preset.height
    end
    if type(preset.overrides) == "table" then
        clean.overrides = {}
        for id, enabled in pairs(preset.overrides) do
            if Suite.SuiteCatalog[id] and type(enabled) == "boolean" then clean.overrides[id] = enabled end
        end
    end
    return clean
end

function Presets.PrepareLayout(preset)
    preset = Presets.ResetSelection(preset)
    if not preset then return end
    local text = Presets.Layout(preset.layout, "Module")
    if not text then return end
    local profile = Suite.ProfileIO.PrepareProfile(text, false)
    if not profile then return end
    if preset.width then Presets.SetupDefaults(profile.suite.modules, preset.layout)
    else SetupTooltips(profile.suite.modules, preset.layout) end
    local look = preset.look
    if look then Suite.Suite.StyleProfile(profile, look, true) end
    Presets.ApplyLayout(profile.suite.modules, preset)
    profile = Suite.ProfileIO.PrepareTable(profile, false)
    if profile then return Suite.Database.PrepareFactory(profile), preset.layout, look end
end

-- The module settings of a setup layout as the installer would set them ("modernDark"), or nil when the client
-- has no such preset. The two plate cards only need their appearance keys from the bundled layouts.
function Presets.LayoutModules(layout, plateKeys)
    if plateKeys and (layout == "modernDark" or layout == "blizzard") then
        local plates = Suite.NameplateProfiles.PresetLook(layout, plateKeys)
        if plates then return { nameplates = plates } end
    end
    local profile = Presets.PrepareLayout({ layout = layout })
    return profile and profile.suite.modules or nil
end

-- Multi-module pages share one pristine decode. Only copied module data
-- goes into live settings, never a reference into this snapshot.
local cached, selection, client, layout, palette
function Presets.PageDefaults()
    local preset = Suite.DB.suite.resetPreset
    if not cached or selection ~= preset or client ~= Suite.Client.isForever then
        cached, layout, palette = Presets.PrepareLayout(preset)
        if not cached then cached = Suite.Database.CreateFactoryProfile() end
        selection, client = preset, Suite.Client.isForever
    end
    -- Authored layouts can have a global look without an explicit palette choice.
    return cached.suite.modules, layout, palette, cached.suite.globalLook
end
