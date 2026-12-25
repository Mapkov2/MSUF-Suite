local _, Suite = ...
-- Layout profiles and palette choices are independent. Default palettes keep
-- each author's settings; changing colors only restyles the staged copy.
local Picker = {}
Suite.InstallerProfiles = Picker
local Text = Suite.Text
local COLORS = {
    { "authored", "Same as preset" },
    { "midnight", "Midnight Blue" },
    { "midnightDark", "Midnight Dark" },
    { "foreverGlass", "MSUF Forever" },
    { "cleanModern", "Clean Modern" },
    { "classColor", "Class Style" },
}

Picker.DefaultLayout = "preMidnight"
Picker.Layouts = {
    { "preMidnight", "Modern Raid UI", "Dark minimal HUD, compact side panels and narrow action bars." },
    { "blizzard", "MSUF Blizzard", "Gold portraits, centered cooldowns and a familiar Blizzard layout." },
    { "modernDark", "Modern Dark", "Dark unit frames, class colors and square cooldown icons." },
    { "wayfarer", "Wayfarer", "Brass frames, three action rows and a quest tracker below the map." },
    { "nexus", "Nexus", "Central power bar, square portraits and two action rows." },
    { "centered", "Centered UI", "Health, power and actions in one compact stack." },
    { "deck", "Steam Deck", "Large frames, fading chat and a lower-right map." },
    { "glow", "Portrait Focused Glow", "Centered portraits, mirrored health bars and split action bars." },
    { "cinematic", "Cinematic", "Explore with a quiet HUD. Combat or a target brings your bars back." },
    { "yulu", "Yulu Style", "Round class portraits, split action bars and chat at the top left." },
}

function Picker.LayoutName(layout)
    for _, entry in ipairs(Picker.Layouts) do
        if entry[1] == layout then return entry[2] end
    end
    return Picker.Layouts[1][2]
end

-- The layout of a preset key from MSUF's first-run card: the key GetSetupFramePresets supplies, or the name an
-- older host passes. nil for anything else.
function Picker.Find(key)
    if key == "Pre-Midnight" then return Picker.DefaultLayout end
    for _, entry in ipairs(Picker.Layouts) do
        if key == entry[1] or key == entry[2] then return entry[1] end
    end
end

function Picker.HasPaletteChoice(layout)
    return layout == "modernDark"
end

-- One column beside the loot stack, above both the party and the full
-- five-row raid. Focus follows the player's top left, even on a short HUD.
function Picker.RaidFocus(f, view, height)
    local compact = view.width < 1500 or view.height < 850
    local edge = (view.width < 1450 or view.height < 850) and 216 or 254
    local playerLeft = (view.width - 287) / 2 - 20 - f.player.width
    f.focus.offsetX = math.max(f.focus.offsetX, edge - playerLeft)
    f.focus.offsetY = compact and 401 or 334 + 5 * (height - 46)
    if height > 46 then f.gf_party.height = 46 end
end

-- A two-digit minute timer such as 30M can need 14 pixels even at size 6.
-- Use the swipe on smaller icons and keep stacks clear of the timer.
local function FitAuraText(style, size, timer)
    local font = math.max(6, math.floor(size * .45))
    style.cooldownSize, style.stackSize = math.min(style.cooldownSize or 10, font), math.min(style.stackSize or 10, font)
    style.cooldownDecimalSeconds = 0
    if style.showStacks ~= false then
        style.stackAnchor, style.stackX, style.stackY = "BOTTOMRIGHT", 0, 0
        style.cooldownAnchor, style.cooldownX, style.cooldownY = "TOP", 0, 0
    end
    if size < 14 then style[timer], style.showCooldownSwipe = false, true end
end

-- These are the authored Modern Raid UI indicator grids. Keep each spell
-- in its own slot (including optional spells) and preserve squares/borders.
local function FitHealerIcons(si, party, size, bottom)
    FitAuraText(si.style, size, "showCooldownText")
    local pitch = party and 15 or 16
    for _, entries in pairs(si.specs) do
        for _, entry in pairs(entries) do
            local p = entry.placed
            if p and (p.type == "square" or p.type == "icon") then
                local col, row = math.floor(p.x / pitch), math.floor(p.y / pitch)
                -- Timed icons use the cell their shared text was sized for.
                p.size = p.type == "icon" and size or math.min(p.size, size)
                local inset = math.floor((size - p.size) / 2)
                p.anchor, p.x, p.y = "BOTTOMLEFT", 1 + col * (size + 1) + inset, bottom + row * (size + 1) + inset
            end
        end
    end
end

local function FitGroupLane(lane, size, x, y)
    lane.anchor, lane.growth, lane.x, lane.y = "BOTTOMLEFT", "RIGHTUP", x, y
    lane.perRow, lane.size, lane.spacing, lane.iconScale = lane.max, size, 1, 100
    FitAuraText(lane, size, "showCooldown")
    return x + lane.max * (size + 1)
end

local function FitGroupHeader(g, power, font)
    local role = g.roleIcon and font + 1 or 0
    local lead = (g.leaderIcon or g.assistIcon) and font + 1 or 0
    local health = g.showHPText and (g.textRight ~= "NONE" and g.textRight or g.textCenter)
    local hp = math.min(font, g.width < 65 and 8 or 11)
    local right = lead + 1
    local y = math.floor((g.height - power - font) / 2) - 1
    if health and health ~= "NONE" then
        g.textRight, g.textCenter = health, "NONE"
        g.hpOffsetX, g.hpOffsetY, g.hpTextRightFontSize = 0, 0, hp
        g.hpTextRightOffsetX, g.hpTextRightOffsetY = -right, y
        if g.width < 100 then
            g.healthTextDecimals, g.hpTextDecimals = false, false
            if g.width < 65 then g.hpTextRightHidePercentSymbol = true end
        end
        right = right + hp * (health == "DEFICIT" and 5 or g.width < 65 and 2 or g.healthTextDecimals and 4 or 3)
    end
    -- Some layouts inherit global font settings. Own just the cutoff so Core
    -- does not replace the per-cell limit with the global name format.
    g.fontStyle = g.fontStyle or {}
    g.fontStyle.nameFormat, g.fontStyle.nameMaxChars = true, true
    g.nameFontSize, g.nameRightInset = font, right
    g.nameMaxChars = math.max(3, math.floor((g.width - role - right - 5) / (font * .8)))
    g.nameShortenEnabled, g.nameNoEllipsis, g.nameFormat = true, true, "CUT"
    if g.nameAnchor == "CENTER" and right == role + 1 then
        g.nameOffsetX, g.nameOffsetY = 0, y
    else
        g.nameAnchor, g.nameOffsetX, g.nameOffsetY = "TOPLEFT", role + 1, -1
    end
    local icon = g.width < 55 and 8 or font
    g.roleIconAnchor, g.roleIconX, g.roleIconY, g.roleIconSize = "TOPLEFT", 1, -1, icon
    g.leaderIconAnchor, g.leaderIconX, g.leaderIconY, g.leaderIconSize = "TOPRIGHT", -1, -1, icon
    g.assistIconAnchor, g.assistIconX, g.assistIconY, g.assistIconSize = "TOPRIGHT", -1, -1, icon
end

-- The marker and transient status icons use the free end of the aura row.
-- Status labels stay in the header, never over a debuff or a healer icon.
local function FitGroupStatus(g, x, y, size, font)
    local badge = math.min(12, size)
    if g.width - x >= 16 then badge = math.min(badge, math.floor((g.width - x) / 2) - 1) end
    local slots = math.floor((g.width - x) / (badge + 1))
    -- Keep the permanent subgroup number apart from a simultaneous raid marker.
    local first = g.showGroupNumber and 1 or 0
    if g.showGroupNumber then
        g.groupNumberAnchor, g.groupNumberX, g.groupNumberY, g.groupNumberSize = "BOTTOMRIGHT", -1, y, badge
        slots = slots - 1
    end
    local left = g.roleIcon and g.roleIconSize + 1 or 0
    local right = (g.leaderIcon or g.assistIcon) and g.leaderIconSize + 1 or 0
    local pitch = math.floor((g.width - 2 - left - right) / math.max(1, 6 - slots))
    local topSize = math.min(font, pitch)
    for index, key in ipairs({"raidMarker", "readyCheck", "resurrect", "summon", "phase", "pvpIcon"}) do
        local field = (key == "resurrect" or key == "summon" or key == "phase") and key .. "IconSize" or key .. "Size"
        if index <= slots then
            g[key .. "Anchor"], g[key .. "X"], g[key .. "Y"] = "BOTTOMRIGHT", -1 - (first + index - 1) * (badge + 1), y
            g[field] = badge
        else
            local col = index - slots - 1
            g[key .. "Anchor"], g[key .. "X"], g[key .. "Y"] = "TOPRIGHT", -1 - right - col * pitch, -1
            g[field] = topSize
        end
    end
    for _, key in ipairs({"status", "statusGhost", "statusAFK", "statusDND", "statusAFKTimer", "statusConsumption"}) do
        g[key .. "TextAnchor"], g[key .. "TextSize"] = "TOP", font
        g[key .. "OffsetX"], g[key .. "OffsetY"] = 0, -1
    end
end

local function FitGroup(g, party)
    local a = g and g.auras
    if not (a and a.buff and a.debuff and a.externals and g.height and g.width) then return end
    -- The offsets already use the selected viewport. In particular Forever
    -- must not scale them again from the factory capture's screen height.
    g.screenPositionHeight, g.screenPositionMode = nil, nil
    local buff, debuff, external = a.buff, a.debuff, a.externals
    buff.max, debuff.max, external.max = math.max(1, buff.max), math.max(1, debuff.max), math.max(1, external.max)
    local power = g.powerBarEnabled and g.powerHeight or 0
    local font = math.min(g.nameFontSize, g.width < 65 and 9 or 12)
    local header = g.nameBarEnabled and g.nameBarHeight or font + 1
    local bottom = power + 1
    local si = g.spellIndicators
    local rows = si and si.enabled and (party and 1 or 2) or 0
    local split = g.nameBarEnabled and g.height >= 31 or debuff.max >= 5
    local columns = buff.max + debuff.max + external.max + 1
    if split then
        columns = g.nameBarEnabled and math.max(buff.max + 1, debuff.max + external.max) or math.max(debuff.max, buff.max + external.max + 1)
    end
    local height = math.floor((g.height - header - bottom) / (rows + (split and 2 or 1))) - 1
    local size = math.min(height, math.floor((g.width - 1) / columns) - 1, party and 18 or 16)
    if columns == 4 and (g.width < 55 or g.showGroupNumber) then size = math.min(size, math.floor((g.width - 17) / 3) - 1) end
    if rows > 0 then
        local icon = math.min(height, math.floor((g.width - 1) / (party and 10 or 5)) - 1)
        FitHealerIcons(si, party, icon, bottom)
        bottom = bottom + rows * (icon + 1)
    end
    local x = FitGroupLane(debuff, size, 1, bottom)
    if split and not g.nameBarEnabled then x, bottom = 1, bottom + size + 1 end
    x = FitGroupLane(external, size, x, bottom)
    if split and g.nameBarEnabled then x, bottom = 1, bottom + size + 1 end
    x = FitGroupLane(buff, size, x, bottom)
    FitGroupHeader(g, g.powerBarDetached and 0 or power, font)
    FitGroupStatus(g, x, bottom, size, font)
end

-- Native frame presets can also come from the host or a nested export.
-- Normalize the private setup copy once. Never touch the current profile.
local FONT_SCOPES = { "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget",
    "boss", "arena", "nameplates", "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }
function Picker.UseSharedFont(frames)
    local general = frames.general
    if general then general._fontScopeKey, general.menuFontKey = "shared", "GLOBAL" end
    for _, key in ipairs(FONT_SCOPES) do
        local unit = frames[key]
        if unit then
            -- A class-colored group name is part of the layout. It must not
            -- take ownership of the font face, size, outline or shadow.
            local classNames = unit.fontOverride and unit.nameColorMode == "CLASS" and key:sub(1, 3) == "gf_"
            unit.fontKey, unit.fontOverride, unit.fontStyle = nil, false, nil
            if classNames and general and not general.nameClassColor then unit.fontStyle = { nameColorMode = true } end
        end
    end
end

-- Older hosts couple each group's name cutoff to its entire font override.
-- Keep the shared font and use the narrowest fitted header on those hosts.
local function FitSharedNameLimit(frames)
    local general = frames.general
    if not general or Suite.HostBridge.HasScopedFrameFonts() then return end
    local limit
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local group = frames[key]
        local count = group and group.nameShortenEnabled and group.nameMaxChars
        if count and count > 0 and (not limit or count < limit) then limit = count end
    end
    if limit then
        frames.shortenNames, general.shortenNameMaxChars = true, limit
        general.shortenNameClipSide, general.shortenNameShowDots = "RIGHT", false
    end
end

-- These rows belong to the factory copy. Keep the preset's filters, timers
-- and colours, and fit both directions of growth inside the available space.
local function PairRows(lane, count, size, y)
    local row, shared = lane.layout, lane.layoutShared
    lane.overrideLayout, lane.overrideSharedLayout = true, true
    row.buffAnchor, row.debuffAnchor = "TOPRIGHT", "TOPLEFT"
    row.buffGroupIconSize, row.debuffGroupIconSize = size, size
    row.buffIconHeightPercent, row.debuffIconHeightPercent = 100, 100
    row.buffSpacing, row.debuffSpacing = 2, 2
    -- A 14px inherited timer would be wider than a compact icon.
    local text = math.max(6, math.floor(size * .45))
    for _, kind in ipairs({ "buff", "debuff" }) do
        row[kind .. "CooldownTextSize"] = math.min(row[kind .. "CooldownTextSize"] or text, text)
        row[kind .. "StackTextSize"] = math.min(row[kind .. "StackTextSize"] or text, text)
        shared[kind .. "CooldownDecimalSeconds"] = 0
        shared[kind .. "CooldownTextAnchor"] = "TOP"
        shared[kind .. "StackCountAnchor"] = "BOTTOMRIGHT"
        if size < 14 then
            shared[kind .. "ShowCooldownText"] = false
            shared[kind .. "ShowCooldownSwipe"] = true
        end
    end
    row.buffGroupOffsetX, row.debuffGroupOffsetX = 0, 0
    row.buffGroupOffsetY, row.debuffGroupOffsetY = y, y
    shared.buffGrowthX, shared.debuffGrowthX = "LEFT", "RIGHT"
    shared.buffGrowthY, shared.debuffGrowthY = "DOWN", "DOWN"
    shared.buffPerRow, shared.debuffPerRow = count, count
    shared.maxBuffs, shared.maxDebuffs = count, count
    return row
end

local function FitPetAuras(units, pet, layout)
    -- An unconfigured pet otherwise inherits a player-sized twelve-icon lane.
    local lane = units.pet
    if not pet or pet.enabled == false or not pet.width or not pet.height or lane and (lane.overrideLayout or lane.overrideSharedLayout) then return end
    lane = lane or {}
    units.pet = lane
    lane.layout, lane.layoutShared = lane.layout or {}, lane.layoutShared or {}
    if layout == "wayfarer" then
        -- The player and raid occupy the rows above and below the pet.
        local row = PairRows(lane, 2, 12, 0)
        row.buffGroupOffsetX, row.debuffGroupOffsetX = 29, -29
    elseif layout == "modernDark" or layout == "yulu" then
        -- Keep the external name clear. On narrow Modern Dark only one
        -- pair fits between the pet and the left edge of the action bars.
        local row = PairRows(lane, 2, 10, 0)
        row.buffAnchor = "TOPLEFT"
        row.debuffGroupOffsetX = pet.width + 3
        row.buffGroupOffsetX = layout == "modernDark" and pet.width + 3 or pet.width + 27
        if layout == "modernDark" then row.buffGroupOffsetY = 12 end
    else
        local size = math.min(14, math.floor((pet.width - 8) / 4))
        if layout == "glow" then size = 10 end
        PairRows(lane, 2, size, layout == "glow" and size + 2 or -pet.height - 3)
    end
end

function Picker.FitUnitDetails(frames, layout)
    local g = frames.general
    if layout == "blizzard" and g then
        -- A separate label below the cast would cover the next boss name
        -- and the first row of target auras.
        if g.bossCastSpellNamePosition == "BELOW" then g.bossCastSpellNamePosition = "LEFT" end
        if g.castbarTargetSpellNamePosition == "BELOW" then g.castbarTargetSpellNamePosition = "LEFT" end
    elseif g and g.castbarTargetIconSize and g.castbarTargetBarHeight
        and layout ~= "modernDark" and (g.castbarTargetIconSize > g.castbarTargetBarHeight
            or g.castbarTargetIconOffsetY and g.castbarTargetIconOffsetY ~= 0) then
        -- Only Modern Dark reserves space for the tall, offset spell icon.
        g.castbarTargetIconSize = math.min(g.castbarTargetIconSize, g.castbarTargetBarHeight)
        g.castbarTargetIconOffsetY = 0
    end
    local units = frames.auras3 and frames.auras3.perUnit
    if not units then return end
    FitPetAuras(units, frames.pet, layout)
    if layout == "centered" and units.player then
        -- Place both lanes inside the gap from the detached cast to the class bar.
        local row, player = units.player.layout, frames.player
        local y = math.floor(g.castbarPlayerOffsetY - player.offsetY - (player.height + g.castbarPlayerBarHeight) / 2 - 2)
        row.buffGroupOffsetY, row.debuffGroupOffsetY = y, y
    elseif layout == "wayfarer" and units.player then
        -- Leave the rightmost 48 pixels free for the focus frame.
        local row = units.player.layout
        row.buffGroupIconSize, row.debuffGroupIconSize = 22, 22
        row.buffSpacing, row.debuffSpacing, row.debuffGroupOffsetX = 2, 2, -52
    elseif layout == "blizzard" then
        -- Name above, portrait to the right. Only the space below the
        -- target cast and to the left of the boss stack is actually free.
        if units.target then
            local y = -frames.target.height - (frames.general.castbarTargetBarHeight or 18) - 9
            PairRows(units.target, 3, 17, y)
        end
        for i = 1, 5 do
            local lane = units["boss" .. i]
            if lane then
                local row = PairRows(lane, 3, 13, 0)
                row.buffAnchor, row.buffGroupOffsetX, row.debuffGroupOffsetX = "TOPLEFT", -48, -48
                row.debuffGroupOffsetY = -15
            end
        end
    elseif layout == "yulu" and frames.boss then
        -- Horizontal stack. Each boss gets two rows below its own cast.
        local size = math.min(16, math.floor((frames.boss.width - 4) / 3))
        local y = -frames.boss.height - frames.general.bossCastbarHeight - 6
        for i = 1, 5 do
            local lane = units["boss" .. i]
            if lane then
                local row = PairRows(lane, 3, size, y)
                row.debuffGroupOffsetY = y - size - 2
            end
        end
    end
end

local function FrameFit(layout, view)
    local Layout = Suite.InstallerLayout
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

-- Apply the exact same final geometry to the setup card, preview and install.
-- Wayfarer and full-scale Nexus can otherwise return the cached source itself.
function Picker.FitFrames(source, request)
    if not source then return end
    local layout, view = request.layout, request.view or request
    local transform, options = FrameFit(layout, view)
    if layout == "nexus" then
        transform, options = Suite.InstallerLayout.NexusFrames, request.scale or Suite.InstallerLayout.NexusScale(view)
    end
    local frames = transform and transform(source, options) or source
    if frames == source then frames = Suite.CopyValue(source) end
    local boss = frames.boss
    if layout == "blizzard" and boss and boss.portraitMode == "RIGHT" then
        -- A full-sized elite dragon exceeds the fitted 62px row pitch.
        boss.portraitSizeOverride, boss.portraitWidth, boss.portraitHeight = 40, 40, 40
        boss.portraitOffsetX, boss.portraitOffsetY = -8, 3
    end
    Picker.FitUnitDetails(frames, layout)
    Picker.UseSharedFont(frames)
    FitGroup(frames.gf_party, true)
    FitGroup(frames.gf_raid, false)
    FitGroup(frames.gf_mythicraid, false)
    FitSharedNameLimit(frames)
    return frames
end

-- Only edit private setup copies, before the installer's module choices.
local function SetupGroupTools(m, layout)
    local dark, raid = layout == "modernDark", layout == "preMidnight"
    local nexus, wayfarer = layout == "nexus", layout == "wayfarer"
    local reminders = m.buffReminders
    if reminders then
        reminders.enabled = true
        if dark or layout == "blizzard" then
            reminders.point, reminders.x, reminders.y = 3, 16, -8
            reminders.size, reminders.spacing, reminders.columns, reminders.countSize = 24, 3, 6, 11
            reminders.classBuff, reminders.classReminders, reminders.personalBuffWarningSeconds = true, true, 30
            reminders.groupBuff, reminders.onlyInRange, reminders.consumable_showWorld = true, true, false
            if Suite.Client.isForever then reminders.foreverWellFed, reminders.foreverWeaponImbues = true, true end
        end
        if raid or dark or nexus or wayfarer or layout == "glow" then
            reminders.readyCheckIssues, reminders.readyCheckSize = true, 14
        end
    end
    local battle = m.battleRes
    if Suite.Client.isForever then
        if battle then battle.enabled = false end
        return
    end
    if m.groupFinderExitReminder and (raid or nexus) then m.groupFinderExitReminder.enabled = true end
    if battle and (dark or nexus or wayfarer or layout == "blizzard" or layout == "centered") then
        battle.enabled, battle.visibility, battle.textOnly, battle.textFormat = true, 1, true, 2
        battle.width, battle.height, battle.scale, battle.fontSize = 86, 16, 100, 11
        battle.anchorTarget, battle.point, battle.x, battle.y = 2, 7, 12, 180
    end
end

function Picker.SetupUtilities(m, layout)
    if not Picker.Find(layout) then return end
    SetupGroupTools(m, layout)
    if m.bags then m.bags.showRecent, m.bags.showRecentGains, m.bags.desaturateJunk = true, true, true end
    if m.characterPanel then m.characterPanel.currencyCaps = true end
    if m.merchantQuestNeeds then m.merchantQuestNeeds.enabled = true end
    if m.keyAudit then m.keyAudit.enabled, m.keyAudit.onlyIssues = true, true end
    if m.dailyComfort then m.dailyComfort.rememberMapView = true end

    local dark, cinematic = layout == "modernDark", layout == "cinematic"
    if dark and m.damageMeter then m.damageMeter.inlineRecap = true end
    if (dark or layout == "preMidnight") and m.chat then m.chat.copyOnTimestamp = true end
    if layout == "wayfarer" and m.waypointLists then m.waypointLists.enabled = true end
    if layout == "glow" and m.lootRolls then m.lootRolls.highlightExtremeRolls = true end
    if cinematic and m.lootWindow then
        -- Filtered loot notices already provide the personal gain feed.
        local loot = m.lootWindow
        loot.enabled, loot.window, loot.feed = true, true, false
        loot.fadeIn, loot.fadeOut = .2, .35
    end
    local q = m.objectives
    if q and (dark or layout == "blizzard") then
        q.groupQuestsByHeader, q.questCurrentZoneFirst, q.groupReadyQuests = true, true, true
    elseif q and (layout == "deck" or cinematic or layout == "centered") then
        q.focusQuestInCombat = true
        q.collapseInCity = layout ~= "centered"
    end
    local t = m.tooltipDetails
    if t and (layout == "blizzard" or layout == "glow" or layout == "centered") then
        t.enabled, t.target, t.selfTarget, t.unitClassification = true, true, true, true
        t.inspectHovered, t.spec, t.itemLevel, t.guildRank, t.titles = false, false, false, false, false
        t.unitMount, t.unitMountOwned, t.ownedMount, t.mythicForces = false, false, false, false
    end
end

-- Keep the second row clear of the first boss even on short widescreen windows.
function Picker.DarkBossLeft(view)
    return math.min(506, view.width - 628)
end

-- Keep the expanded Modern Raid UI rows clear of the raid grid and class bars.
local function FitRaidCooldowns(cd, view)
    if not cd or not cd.ess_y then return end
    -- The player frame is 209 wide. A second row fits above it except on the shortest screens.
    cd.def_perRow, cd.def_laterSize = 8, 18
    if view.height < 740 then cd.def_perRow, cd.def_size = 11, 18 end
    -- At most three rows for 33 aura icons, clear of the last boss cast.
    if view.width < 1840 then cd.buf_perRow, cd.buf_size = 11, 17 end
    if view.height < 812 then
        -- Two rows of 16 preserve the 287px width. Above stance reserve 130 + cast 18 + rows 35 + gap 4 + 31.
        cd.uti_size, cd.uti_perRow = 17, 16
        cd.ess_y = math.max(cd.ess_y, 218 - math.floor(view.height / 2))
    end
end

function Picker.FitUtilities(m, view, layout)
    if layout == "preMidnight" then return FitRaidCooldowns(m.cooldownManager, view) end
    local battle, data = m.battleRes, m.dataTexts
    if layout == "nexus" and battle and data and data.bar1Y and data.bar1Height and not Suite.Client.isForever then
        -- The loot rolls use the chat header. Follow the scaled footer instead.
        battle.anchorTarget, battle.point = 1, 9
        battle.x, battle.y = data.bar1X, data.bar1Y + data.bar1Height + 4
    end
    local row, xp = m.buffReminders, m.xpBar
    -- Older previews may have no XP geometry. Reserve the strip even if
    -- reminders are unchecked so re-enabling them doesn't cover the loot.
    if layout ~= "modernDark" and layout ~= "blizzard" then return end
    if not row or row.point ~= 3 or not xp or not xp.width then return end
    local width = row.columns * (row.size + row.spacing) - row.spacing
    local edge = math.floor((view.width - xp.width) / 2)
    if layout == "modernDark" then
        local toast = m.lootToastFilter
        -- Reserve the whole personal loot stack plus six units on either side.
        local left = toast and toast.x and toast.scale and math.ceil((toast.x + 258) * toast.scale / 100) or 0
        edge = math.max(edge, left + width + 12)
        xp.width = math.min(xp.width, math.max(300, math.floor(view.width - 2 * edge)))
        if Suite.Presets.CompactDark(view) then edge = math.min(edge, Picker.DarkBossLeft(view)) end
    end
    row.x = edge - width - 6
end

local function ExistingRows(window, button, choose)
    local names = Suite.SuiteProfiles.Names()
    local height = math.max(177, #names * 36)
    window.existingProfileContent:SetHeight(height)
    for index, name in ipairs(names) do
        local row = window.existingProfileRows[index]
        if not row then
            row = button(window.existingProfileContent, 0, 0, 484, "", function(self)
                if window:IsShown() and window.existingProfilesOpen then choose(self.profileName) end
            end)
            window.existingProfileRows[index] = row
        end
        row.profileName = name
        row.caption:SetText(Text("Use profile: %s"):format(name))
        row:ClearAllPoints()
        row:SetPoint("BOTTOMLEFT", window.existingProfileContent, "BOTTOMLEFT", 0, height - index * 36 + 6)
        row:Show()
    end
    for index = #names + 1, #window.existingProfileRows do window.existingProfileRows[index]:Hide() end
    window.existingProfiles:SetVerticalScroll(0)
    return #names > 0
end

function Picker.BuildExisting(window, button, choose)
    window.existingProfileRows = {}
    local scroll = CreateFrame("ScrollFrame", nil, window, "ScrollFrameTemplate")
    scroll:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 36, 110)
    scroll:SetSize(484, 177)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(484, 177)
    scroll:SetScrollChild(content)
    scroll:Hide()
    window.existingProfiles, window.existingProfileContent = scroll, content
    window.existingProfileButton = button(window, 36, 300, 508, Text("Use an existing profile"), function()
        window.existingProfilesOpen = not window.existingProfilesOpen and ExistingRows(window, button, choose) or false
        Suite.Installer.Refresh()
        Suite.Client.ResumeControllerWindow(window)
    end)
end

function Picker.ShowExisting(window, shown)
    if not shown then window.existingProfilesOpen = false end
    window.existingProfileButton:SetShown(shown and #Suite.SuiteProfiles.Names() > 0)
    window.existingProfileButton.caption:SetText(window.existingProfilesOpen and Text("Back") or Text("Use an existing profile"))
    window.existingProfiles:SetShown(shown and window.existingProfilesOpen)
end

function Picker.LookLabel(look)
    for _, choice in ipairs(COLORS) do
        if choice[1] == look then return Text(choice[2]) end
    end
    return Text(COLORS[1][2])
end

-- Only a temporary module-sized palette is restyled. Previewing never
-- activates profiles, loads the meter runtime or writes the saved settings.
local function Colors(profile, look)
    local config = profile and profile.suite.modules.damageMeter
    if not config then return nil end
    local colors = { bgColor = config.bgColor, barColor = config.barColor,
        borderColor = config.borderColor, leftColor = config.leftColor, bgAlpha = config.bgAlpha }
    if look ~= "authored" then Suite.SuiteLooks.ApplyToConfig("damageMeter", colors, look) end
    return colors
end

local function Tint(region, hex, alpha)
    local r, g, b = Suite.RGB(hex)
    region:SetVertexColor(r, g, b, alpha or 1)
end

local function Sample(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(104, 17)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 279, -1)
    frame.edge = frame:CreateTexture(nil, "BACKGROUND")
    frame.edge:SetTexture("Interface\\Buttons\\WHITE8X8")
    frame.edge:SetAllPoints(frame)
    frame.background = frame:CreateTexture(nil, "ARTWORK")
    frame.background:SetTexture("Interface\\Buttons\\WHITE8X8")
    frame.background:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    frame.background:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    frame.fill = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    frame.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
    frame.fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    -- Keep the sample text on the background, clear of light class colors.
    frame.fill:SetSize(22, 15)
    frame.caption = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.caption:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -1)
    frame.caption:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    frame.caption:SetText(Text("Preview"))
    return frame
end

local function PaintSample(frame, colors)
    frame:SetShown(colors ~= nil)
    if not colors then return end
    Tint(frame.edge, colors.borderColor)
    Tint(frame.background, colors.bgColor, colors.bgAlpha / 100)
    Tint(frame.fill, colors.barColor)
    frame.caption:SetTextColor(Suite.RGB(colors.leftColor))
end

local function Swatches(control)
    control.swatches = {}
    control:SetSize(80, 38)
    control.caption:ClearAllPoints()
    control.caption:SetPoint("CENTER", control, "CENTER", 0, 5)
    control.caption:SetSize(74, 24)
    for index = 1, 4 do
        local texture = control:CreateTexture(nil, "ARTWORK")
        texture:SetTexture("Interface\\Buttons\\WHITE8X8")
        texture:SetSize(15, 5)
        texture:SetPoint("BOTTOMLEFT", control, "BOTTOMLEFT", 8 + (index - 1) * 16, 4)
        control.swatches[index] = texture
    end
end

local function PaintPreviews(window, layout, look)
    local selectedProfile
    if not window.setupPreview then
        for _, card in ipairs(window.layoutCards) do
            local profile = window.previewProfile(card.layout)
            local palette = Picker.HasPaletteChoice(card.layout) and look or "authored"
            PaintSample(card.preview, Colors(profile, palette))
            if card.layout == layout then selectedProfile = profile end
        end
    end
    if not Picker.HasPaletteChoice(layout) then return end
    if window.setupPreview then selectedProfile = window.previewProfile(layout) end
    local keys = { "bgColor", "borderColor", "barColor", "leftColor" }
    for _, control in ipairs(window.colors) do
        local colors = Colors(selectedProfile, control.look)
        for index, texture in ipairs(control.swatches) do
            texture:SetShown(colors ~= nil)
            if colors then Tint(texture, colors[keys[index]]) end
        end
    end
end

function Picker.Build(window, label, card, button, style, chooseLayout, chooseLook, previewProfile)
    local cards = {}
    window.chooseLayout = chooseLayout
    for index, entry in ipairs(Picker.Layouts) do
        local layout, name, description = entry[1], entry[2], entry[3]
        local title = layout == Picker.DefaultLayout and Text("%s (recommended)"):format(Text(name)) or Text(name)
        local function Choose() chooseLayout(layout) end
        local control
        if window.setupPreview then
            control = window.setupPreview.PresetRow(window, index, card, button, title, Choose,
                function() Suite.InstallerPreview.TryLayout(window, layout) end)
        else
            control = card(window, 36, 343 - (index - 1) * 20, Choose)
            control.title:SetText(title)
            control:SetHeight(19)
            control.title:SetSize(256, 17)
            control.mark:SetPoint("TOPLEFT", control, "TOPLEFT", 388, -1)
            control.title:SetPoint("TOPLEFT", control, "TOPLEFT", 16, -1)
            control.preview = Sample(control)
        end
        control.layout = layout
        control.detail:SetText(Text(description))
        control.detail:Hide()
        control:HookScript("OnEnter", function(self)
            if not Suite.Safety.IsForbidden(GameTooltip) then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetText(Text(name))
                GameTooltip:AddLine(Text(description), .82, .87, .92, true)
                GameTooltip:Show()
            end
            if (window.quick or window.setupPreview) and window.hoverPreset then window.hoverPreset(layout) end
        end)
        control:HookScript("OnLeave", function(self)
            Suite.Safety.HideOwnedTooltip(self)
            if (window.quick or window.setupPreview) and window.hoverPreset then window.hoverPreset() end
        end)
        control:HookScript("OnHide", Suite.Safety.HideOwnedTooltip)
        cards[index], window[layout] = control, control
    end
    window.layoutCards, window.previewProfile = cards, previewProfile
    window.colorLabel = label(window, "GameFontNormalSmall", 36, -342, 508, 12)
    window.colorLabel:SetText(Text("Style"))
    window.colorFixedNote = label(window, "GameFontHighlightSmall", 36, -344, 508, 28, "muted")
    window.colorFixedNote:SetText(Text("This preset uses its own style."))
    window.colorFixedNote:Hide()
    window.colors, window.colorStyle = {}, style
    for index, choice in ipairs(COLORS) do
        local key = choice[1]
        local control = button(window, 36 + (index - 1) * 85, 104, 80, Text(choice[2]),
            function() chooseLook(key ~= "authored" and key or nil) end)
        control.look = key
        control.caption:SetSize(74, 28)
        control.caption:SetFontObject("GameFontHighlightSmall")
        control.caption:SetJustifyH("CENTER")
        Swatches(control)
        window.colors[index] = control
    end
end

function Picker.Show(window, shown, layout, look)
    window.colorChoice = look
    for _, card in ipairs(window.layoutCards) do
        local selected = card.layout == layout
        card:SetShown(shown)
        window.colorStyle(card, selected)
        card.mark:SetText(selected and Text("Selected") or "")
    end
    if shown then PaintPreviews(window, layout, look) end
    local palettes = shown and Picker.HasPaletteChoice(layout)
    window.colorLabel:SetShown(palettes)
    if window.colorFixedNote then window.colorFixedNote:SetShown(shown and not palettes) end
    for _, control in ipairs(window.colors) do
        control:SetShown(palettes)
        window.colorStyle(control, control.look == look)
    end
end

-- preview (page text): an unloaded Skin addon is not loaded just to read its profile names.
function Picker.NextFactoryName(base, preview)
    local name, index = base, 2
    local skin = not preview or Suite.Client.IsAddOnLoaded("MSUF_Suite_Skin")
    while Suite.Database.HasProfile(name) or Suite.HostBridge.FrameProfile(name) or skin and Suite.SuiteProfiles.SkinProfileExists(name) do
        name = base .. " " .. index
        index = index + 1
    end
    return name
end

function Picker.PrepareCooldowns(cooldowns, selected, keepFrames, useRaidEssentials)
    if cooldowns and not Suite.Client.isForever then
        cooldowns.raidEssentials = useRaidEssentials
        if keepFrames or Suite.InstallerLayout.IsCompact(selected) or selected == "wayfarer" or selected == "modernDark"
            or selected == "nexus" or selected == "sha" or selected == "yulu" or selected == "glow" or selected == "cinematic" then
            local active = Suite.Database.GetProfile(Suite.Database.GetActiveProfileName())
            local old = active and active.suite and active.suite.modules and active.suite.modules.cooldownManager
            if old and type(old.listsData) == "string" then cooldowns.listsData = old.listsData end
            if old and type(old.spellsData) == "string" then cooldowns.spellsData = old.spellsData end
        end
    end
end

-- At login, give a visible MSUF welcome/Quick Setup/import priority.
-- Unopened Options must not hold setup; the host still hands off with MaybeShow().
local function HostFirstRunPending()
    if Suite.Host.build ~= "Classic" then return false end
    return Suite.HostBridge.FirstRunVisible()
end

function Picker.MaybeShow(reason)
    local Installer, DB = Suite.Installer, Suite.Database
    if not IsLoggedIn() then return false end
    if Installer.IsOpen() then return false end
    local pending = Suite.RootDB and Suite.RootDB.installerEditor
    if reason == "login" and type(pending) == "table" then
        if Suite.InCombat() then return false end
        local _, guid = DB.GetCharacterInstallationStatus()
        if guid and pending.guid == guid then
            Suite.RootDB.installerEditor = nil
            if pending.profile == DB.GetActiveProfileName() then return Suite.Menu.Open() end
        end
    end
    if Suite.SuiteProfiles.NewCharacterDefault() then
        DB.SetCharacterInstallationStatus("complete")
        return false
    end
    if not Installer.IsFirstRunPending() or (reason == "login" and HostFirstRunPending()) then return false end
    if reason == "login" then
        -- Only 8.0 can distinguish an unconfigured account from a twink or an upgrade.
        local offer = Suite.HostBridge.OpenUnitFrameSetup(true, function(session)
            if Installer.IsOpen() then return true end
            if not Installer.IsFirstRunPending() then return false end
            return Installer.Open(nil, false, Picker.DefaultLayout, session)
        end)
        if offer ~= nil then
            if not offer then Installer.deferred = true end
            return offer
        end
        if Suite.Client.isForever and Suite.HostBridge.HasFreshFrameSetup() then return Installer.Open() end
        local opened = Suite.HostBridge.OpenUnitFrameSetup(true)
        if opened == true then return true end
        if opened == false then return Installer.Open(nil, true) end
    end
    return Installer.OpenKeepingFramesInUse()
end
