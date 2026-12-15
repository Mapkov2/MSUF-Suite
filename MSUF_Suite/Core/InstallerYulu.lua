local _, Suite = ...
local Yulu = {}
Suite.InstallerYulu = Yulu

-- Offer the same artwork to blank profiles before the setup wizard is opened.
-- SharedMedia names are persistent profile keys, independent of menu language.
local MEDIA = "Interface\\AddOns\\MSUF_Suite\\Media\\"
local ART = {
    ["MSUF Yulu Frame"] = MEDIA .. "YuluFrame.tga",
    ["MSUF Yulu Companion"] = MEDIA .. "YuluCompanion.tga",
    ["MSUF Yulu Party"] = MEDIA .. "YuluParty.tga",
    ["MSUF Blizzard Health"] = MEDIA .. "BlizzardFrames\\HealthFill.tga",
}
do
    local media = Suite.SharedMedia()
    if media and type(media.Register) == "function" then
        for key, path in pairs(ART) do media:Register("statusbar", key, path) end
    end
end

local floor, min, max = math.floor, math.min, math.max

-- Keep the measured 1080p spacing on the short axis. Side panels stay at
-- their screen edges, including when the player changes scale during setup.
local function Scale(view)
    return min(view.width / 1920, view.height / 1080, 1.65)
end

local function Size(n, scale, limit)
    return max(limit or 0, floor(n * scale + .5))
end

local function Main(row, s, sign, bottom)
    local w, h = Size(186, s), Size(46, s)
    local x = Size(123, s) + w / 2
    row.width, row.height = w, h
    row.offsetX, row.offsetY = sign * x, bottom + Size(234, s)
    row.powerBarHeight = Size(10, s, 4)
    row.texLayerWidth, row.texLayerHeight = Size(260, s), Size(72, s)
    row.texLayerOffsetX, row.texLayerOffsetY = sign * Size(33, s), -Size(10, s)
    row.portraitWidth, row.portraitHeight = Size(56, s), Size(56, s)
    row.portraitSizeOverride = row.portraitWidth
    row.portraitOffsetX, row.portraitOffsetY = sign * Size(127, s), row.texLayerOffsetY
    local font = Size(11, s, 8)
    row.nameFontSize, row.directNameWidth = font, Size(151, s)
    row.directNameOffsetX, row.directNameOffsetY = Size(9, s), -Size(4, s, 1)
    row.levelIndicatorSize = Size(10, s, 7)
    row.levelIndicatorOffsetX, row.levelIndicatorOffsetY = row.directNameOffsetX, -Size(19, s)
    row.hpFontSize, row.powerFontSize = font, font
    row.hpTextLeftFontSize, row.hpTextRightFontSize = font, font
    row.powerTextLeftFontSize, row.powerTextRightFontSize = font, font
    local inset, y = Size(6, s), -Size(33, s)
    row.directHealthLeftOffsetX, row.directHealthRightOffsetX = inset, -inset
    row.directPowerLeftOffsetX, row.directPowerRightOffsetX = inset, -inset
    row.directHealthLeftOffsetY, row.directHealthRightOffsetY = y, y
    row.directPowerLeftOffsetY, row.directPowerRightOffsetY = y, y
end

local function Companion(row, s, sign, bottom)
    row.width, row.height = Size(44, s), Size(10, s, 6)
    row.offsetX, row.offsetY = sign * Size(84, s), bottom + Size(216, s)
    row.texLayerWidth, row.texLayerHeight = Size(52, s), Size(72, s)
    row.texLayerOffsetY = Size(8, s)
    row.portraitWidth, row.portraitHeight = Size(42, s), Size(34, s)
    row.portraitOffsetY = Size(22, s)
    row.directNameWidth, row.nameFontSize = Size(40, s), Size(9, s, 7)
    row.hpTextCenterFontSize = row.nameFontSize
    row.directHealthCenterOffsetY, row.directNameOffsetY = -Size(15, s), -Size(15, s)
end

local function Groups(f, s, view)
    local party = f.gf_party
    party.width, party.height = Size(156, s, 92), Size(56, s, 36)
    local scale = party.height / 56
    party.spacing, party.powerHeight = Size(13, scale, 7), Size(5, scale, 3)
    party.detachedPowerBarHeight, party.detachedPowerBarWidth = party.powerHeight, party.width - 6
    party.detachedPowerBarOffsetY = Size(22, scale)
    party.nameOffsetY, party.nameFontSize = -Size(19, scale), Size(10, scale, 8)
    party.hpTextRightFontSize, party.hpTextRightOffsetY = Size(9, scale, 8), Size(11, scale)
    party.offsetX, party.offsetY = max(Size(376, s), Size(21, s) + 230), Size(325, s)
    for name, lane in pairs(party.auras) do
        if name == "buff" or name == "debuff" or name == "externals" then
            lane.size = Size(name == "debuff" and 26 or 21, s, 12)
            lane.x = Size(8, s) * (name == "debuff" and -1 or 1)
            lane.y = -Size(name == "externals" and 28 or name == "debuff" and 6 or 0, s)
        end
    end
    local tracker = Size(265, s, 220) + Size(35, s)
    for _, key in ipairs({ "gf_raid", "gf_mythicraid" }) do
        local g = f[key]
        g.width, g.height, g.spacing = Size(50, s, 45), Size(36, s, 19), Size(5, s, 3)
        g.offsetX = Size(76, s)
        g.offsetY = -min(Size(399, s), view.height - tracker - 8 * (g.height + g.spacing) - 6)
        g.nameFontSize, g.nameOffsetY = Size(9, s, 7), -Size(8, s, 4)
        g.hpTextCenterOffsetY, g.hpTextCenterFontSize = -g.nameOffsetY, g.nameFontSize
    end
end

function Yulu.Frames(source, view)
    if not (source and source.player and source.player.texLayerEnabled and source.gf_party and source.auras3) then return source end
    local f, s = Suite.CopyValue(source), Scale(view)
    local bottom = -view.height / 2
    Main(f.player, s, -1, bottom)
    Main(f.target, s, 1, bottom)
    Companion(f.pet, s, -1, bottom)
    Companion(f.targettarget, s, 1, bottom)
    local tot = f.targettarget
    tot.offsetX, tot.offsetY = tot.offsetX - f.target.offsetX, tot.height
    local bars, g = f.bars, f.general
    g.restedStateIndicatorSize = Size(29, s)
    g.restedStateIndicatorOffsetX, g.restedStateIndicatorOffsetY = -Size(30, s), Size(45, s)
    bars.classPowerWidth, bars.classPowerHeight, bars.classPowerGap = Size(252, s), Size(9, s, 4), Size(3, s, 1)
    bars.classPowerOffsetX, bars.classPowerOffsetY = f.player.width - bars.classPowerWidth - 2, Size(11, s) + 2
    for _, role in ipairs({ "Player", "Target" }) do
        local prefix = "castbar" .. role
        g[prefix .. "BarWidth"], g[prefix .. "BarHeight"] = f.player.width, Size(21, s, 10)
        g[prefix .. "OffsetY"] = -Size(91, s)
        g[prefix .. "TimeOffsetX"] = Size(32, s) * (role == "Player" and -1 or 1)
        g[prefix .. "TimeFontSize"], g[prefix .. "SpellNameFontSize"] = Size(10, s, 8), Size(10, s, 8)
        local lane = f.auras3.perUnit[role:lower()].layout
        lane.debuffGroupIconSize, lane.debuffSpacing = Size(40, s), Size(4, s)
        lane.debuffGroupOffsetY = Size(role == "Player" and 106 or 50, s)
        lane.debuffGroupOffsetX = Size(4, s) * (role == "Player" and 1 or -1)
        lane.buffGroupIconSize, lane.buffSpacing = Size(22, s), Size(3, s)
        lane.buffGroupOffsetX, lane.buffGroupOffsetY = Size(263, s), -Size(46, s)
    end
    local b = f.boss
    b.width, b.height = Size(58, s, 50), Size(18, s, 12)
    b.spacing = -b.height - Size(12, s, 11)
    b.offsetX, b.offsetY = -view.width / 2 + Size(87, s, 65), view.height / 2 - Size(324, s, 191)
    b.portraitSizeOverride, b.directNameWidth, b.nameFontSize = Size(40, s), b.width, Size(9, s, 7)
    g.bossCastbarWidth, g.bossCastbarOffsetX = b.width, 0
    g.bossCastbarHeight = Size(11, s, 8)
    Suite.Presets.ThreatBeside(f.target, false, 9)
    f.target.threatIndicatorOffsetX = Size(269, s)
    Suite.Presets.ThreatBeside(f.focus, true, 9)
    Suite.Presets.ThreatBeside(b, false, 9)
    b.threatIndicatorOffsetY = Size(63, s)
    f.focus.offsetX, f.focus.offsetY = Size(s < .95 and 364 or 488, s), -Size(60, s)
    Groups(f, s, view)
    return f
end

local function Actions(a, s)
    for i = 1, 12 do
        if i <= 7 or i >= 11 then
            local prefix = "bar" .. i
            for _, k in ipairs({ "X", "Y", "Size", "Spacing", "BackgroundPaddingX", "BackgroundPaddingY", "BackgroundX" }) do
                local field = prefix .. k
                local value = a[field]
                if value then
                    a[field] = Size(math.abs(value), s, k == "Size" and 16 or 0) * (value < 0 and -1 or 1)
                end
            end
            a[prefix .. "CooldownSize"], a[prefix .. "CountSize"] = Size(14, s, 9), Size(11, s, 8)
        end
    end
end

local function Panels(m, view, s)
    local chat, meter, tracker, map = m.chat, m.damageMeter, m.objectives, m.minimap
    if chat then
        local pad = min(16, Size(12, s))
        chat.padding, chat.windowX = pad, Size(23, s) + pad
        chat.windowWidth, chat.windowHeight = Size(409, s) - 2 * pad, Size(147, s, 90) - pad
        chat.windowY, chat.fontSize = view.height - Size(35, s) - chat.windowHeight, Size(11, s, 9)
    end
    if map then
        map.size, map.x, map.y = Size(174, s, 100), -Size(25, s), -Size(38, s)
        map.infoLocationWidth, map.infoLocationSize = map.size + 6, Size(11, s, 9)
        map.infoClockSize, map.queueStatusX = Size(12, s, 9), -floor(map.size / 2)
    end
    if meter then
        meter.w1X, meter.w1Y = -Size(20, s), Size(34, s)
        meter.w1Width, meter.w1Height = Size(224, s, 150), Size(124, s, 88)
        meter.barHeight, meter.headerHeight = Size(18, s, 12), Size(18, s, 14)
        meter.leftSize, meter.rightSize = Size(11, s, 9), Size(11, s, 9)
    end
    if tracker then
        tracker.width, tracker.height = Size(229, s, 220), Size(265, s, 220)
        tracker.x = Size(21, s) + tracker.width - view.width
        tracker.y = Size(35, s) + tracker.height - view.height
    end
end

function Yulu.Modules(m, view)
    local s, cd, aura, reminders = Scale(view), m.cooldownManager, m.playerAuras, m.buffReminders
    if m.actionbars then Actions(m.actionbars, s) end
    Panels(m, view, s)
    if cd then
        cd.pulseSize, cd.pulseY = Size(38, s, 32), Size(374, s) - view.height / 2
        cd.ess_size, cd.ess_spacing, cd.ess_y = Size(36, s), Size(4, s), Size(319, s) - view.height / 2
        cd.uti_size, cd.uti_spacing, cd.uti_y = Size(38, s), Size(5, s), Size(159, s) - view.height / 2
        cd.buf_size, cd.buf_spacing, cd.buf_gap, cd.buf_x = Size(40, s), Size(4, s), Size(20, s), Size(4, s)
    end
    local reminderX = Size(1100, s)
    if aura then
        local icon, gap = Size(31, s, 16), Size(8, s)
        aura.iconWidth, aura.iconHeight, aura.spacing = icon, icon, gap
        aura.debuffIconWidth, aura.debuffIconHeight, aura.rowSpacing = icon, icon, Size(18, s)
        local mapLeft = view.width - Size(25, s) - Size(174, s, 100)
        -- Align the right edge beside the reminders even with a partial row.
        -- The native expand button occupies 15 UI units after the last icon.
        local fullWidth = aura.perRow * (icon + gap) - gap
        local right = max(Size(1062, s), Size(440, s) + fullWidth)
        local expandRight = right + 15
        aura.x = expandRight - mapLeft
        reminderX = max(reminderX, expandRight + 4)
        aura.y, aura.debuffOffset = -Size(9, s), 2 * (icon + aura.rowSpacing)
    end
    if reminders then reminders.x, reminders.size, reminders.y = reminderX, Size(29, s, 22), -Size(46, s) end
    if m.xpBar then m.xpBar.width = min(800, Size(760, s)) end
    if m.lootRolls then
        local r = m.lootRolls
        r.scale = view.width < 1400 and 65 or 85
        r.point, r.x, r.y = 6, -math.ceil(Size(64, s) * 100 / r.scale), -64
    end
    if m.lootToastFilter then
        local t = m.lootToastFilter
        t.point, t.x = 3, -math.ceil(Size(64, s) * 100 / t.scale)
        t.y = -math.ceil((Size(212, s) + 72) * 100 / t.scale)
    end
end

-- The installer only paints sample units. Use the same dimensions and
-- offsets as the fitted profile, without creating any gameplay frames.
function Yulu.Preview(scene, f, modules, add)
    if scene.minimap then
        scene.minimap.barMask, scene.minimap.fillColor = "Interface\\Buttons\\WHITE8X8", "242421"
    end
    local cd = modules.cooldownManager
    if cd and cd.enabled and cd.uti_on and cd.uti_size then
        local size, gap, count = cd.uti_size, cd.uti_spacing, min(cd.uti_perRow, 4)
        local width = count * (size + gap) - gap
        local row = add(scene, "utilityCooldowns", "Utility cooldowns", (scene.width - width) / 2,
            scene.height / 2 - cd.uti_y, width, size, "icons", cd)
        row.count, row.columns, row.rows = count, count, 1
        row.iconWidth, row.iconHeight, row.gap = size, size, gap
    end
    for i = 1, 5 do
        local key = "bar" .. i
        local bar = scene[key]
        if bar and bar.config[key .. "Background"] then bar.panelKey = key end
    end
    if scene.keepFrames or not f or not f.player or not f.player.texLayerEnabled then return end
    if scene.party and f.gf_party.barTextureOverride then
        local texture = f.gf_party.barTexture
        scene.party.barMask = ART[texture] or texture
    end
    for _, key in ipairs({ "player", "target", "pet", "targettarget" }) do
        local rect, c = scene[key], f[key]
        if rect and c then
            rect.plate = c.texLayerSourceMode == "SHAREDMEDIA" and ART[c.texLayerTexture] or c.texLayerCustomTexturePath
            local x, y = rect.x + rect.width / 2, rect.y + rect.height / 2
            local w, h = c.portraitWidth, c.portraitHeight
            local portrait = add(scene, key .. "Portrait", rect.label, x + c.portraitOffsetX - w / 2,
                y - c.portraitOffsetY - h / 2, w, h, "bar", c)
            portrait.fillColor = "47484c"
            if c.portraitShape == "CIRCLE" then
                portrait.barMask = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Masks\\circle_mask.tga"
                portrait.barEdge = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Borders\\msuf_portrait_ring_circle.tga"
            end
            local label = add(scene, key .. "Values", rect.label, rect.x, rect.y + rect.height,
                rect.width, Size(20, Scale(scene)), "bar", c)
            label.plateLabel = true
        end
    end
end
