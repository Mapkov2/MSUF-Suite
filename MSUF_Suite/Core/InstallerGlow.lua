local _, Suite = ...
-- Portrait Focused Glow. All fitted values are computed on the installer
-- copies only. The original 4K capture used a 2150 x 1209 UIParent.
local Glow = {}
Suite.InstallerGlow = Glow
local floor, min, max = math.floor, math.min, math.max

local function Scale(view)
    return max(.54, min(1.6, view.width / 1880, view.height / 1209))
end

local function Size(v, s, low)
    return max(low or 0, floor(v * s + .5))
end

local function ActionSize(s)
    return Size(32, s, 18)
end

local function MapSize(s)
    return Size(264, s, 220)
end

-- Spell tiles flank the cast, class resource and power strips vertically.
-- Keep their individual minimum sizes on short screens.
local function Stack(s)
    local resource = Size(180, s) + Size(32, s, 17) + 3
    local cast = resource + Size(7, s, 4) + 3
    local power = cast + Size(15, s, 10) + 3
    return resource, cast, power, power + Size(18, s, 12) + 5
end

local function Groups(f, s)
    local p = f.gf_party
    p.width, p.height, p.spacing = Size(115, s, 92), Size(40, s, 32), Size(16, s, 10)
    p.portraitSizeOverride = p.height + 5
    p.offsetX, p.offsetY = p.portraitSizeOverride + 10, -Size(304, s, 158)
    for _, key in ipairs({ "gf_raid", "gf_mythicraid" }) do
        local g = f[key]
        g.offsetY, g.spacing = -Size(155, s, 146), Size(4, s, 2)
        g.width, g.height = Size(50, s, 45), Size(22, s, 18)
        g.nameMaxChars = max(3, floor((g.width - 6) / g.nameFontSize))
        if key == "gf_mythicraid" then
            g.width, g.height, g.maxColumns = Size(84, s, 68), Size(40, s, 28), 4
        end
    end
end

local function SideFrames(f, view, s)
    local g, b, focus = f.general, f.boss, f.focus
    local h = view.height
    focus.point, focus.relativePoint = "TOPLEFT", "TOPLEFT"
    focus.offsetX, focus.offsetY = 12, -floor(h * .48)
    focus.height, focus.width = Size(34, s, 24), Size(160, s, 110)
    g.castbarFocusBarHeight, g.castbarFocusBarWidth = Size(17, s, 12), focus.width
    g.castbarFocusOffsetY = -focus.height - g.castbarFocusBarHeight - 4
    b.point, b.relativePoint = "TOPRIGHT", "TOPRIGHT"
    b.offsetX, b.offsetY = -max(220, MapSize(s)) - 32, -Size(318, s, 178)
    b.width, b.height, b.spacing = Size(156, s, 112), Size(32, s, 22), -Size(78, s, 57)
    g.bossCastbarWidth, g.bossCastbarHeight = b.width, Size(14, s, 10)
    for i = 1, 5 do
        local lane = f.auras3.perUnit["boss" .. i].layout
        local y = -b.height - g.bossCastbarHeight - 5
        lane.buffGroupOffsetY, lane.debuffGroupOffsetY = y, y
        lane.buffGroupIconSize, lane.debuffGroupIconSize = Size(16, s, 11), Size(16, s, 11)
    end
    local lane = f.auras3.perUnit.focus.layout
    lane.buffGroupOffsetY, lane.debuffGroupOffsetY = g.castbarFocusOffsetY - 2, g.castbarFocusOffsetY - 2
    lane.buffGroupIconSize, lane.debuffGroupIconSize = Size(16, s, 11), Size(16, s, 11)
end

function Glow.BaseFrames(source, view)
    if not source or not source.player or not source.bars or not source.gf_raid or not source.auras3 then return source end
    local f, s = Suite.CopyValue(source), Scale(view)
    local p, t, g = f.player, f.target, f.general
    local x, y = Size(188, s), Size(407, s)
    local h, w, head = Size(44, s), Size(276, s), Size(88, s)
    for _, key in ipairs({ "player", "target" }) do
        local row = f[key]
        row.width, row.height, row.offsetY = w, h, -y
        row.offsetX = key == "player" and -x or x
        row.portraitOffsetX = -row.offsetX
        row.portraitSizeOverride = key == "player" and Size(54, s) or head
        row.portraitWidth, row.portraitHeight = row.portraitSizeOverride, row.portraitSizeOverride
        local halo = row.portraitSizeOverride + 2 * Size(key == "player" and 20 or 27, s)
        row.texLayerWidth, row.texLayerHeight = halo, halo
        local lane = f.auras3.perUnit[key].layout
        local icon = Size(27, s, 13)
        lane.buffGroupIconSize, lane.debuffGroupIconSize = icon, icon
        lane.buffGroupOffsetY, lane.debuffGroupOffsetY = icon + 4, icon + 4
    end
    p.portraitOffsetY = y - view.height / 2 + Size(29, s) + ActionSize(s) / 2
    t.portraitOffsetY = -Size(2, s)
    t.directNameWidth, t.nameFontSize = Size(190, s), Size(16, s, 10)
    t.hpTextLeftFontSize, t.levelIndicatorSize = Size(15, s, 9), Size(13, s, 9)
    t.powerBarHeight, p.hpTextCenterFontSize = Size(7, s, 4), Size(20, s, 12)
    local resourceY, castY, powerY = Stack(s)
    local width, power = Size(201, s), Size(18, s, 12)
    p.detachedPowerBarWidth, p.detachedPowerBarHeight = width, power
    p.detachedPowerBarOffsetX, p.detachedPowerBarOffsetY = x, y + h / 2 - powerY
    p.powerTextCenterFontSize = min(power - 1, 16)
    local bars = f.bars
    bars.classPowerWidth, bars.classPowerHeight = width, Size(7, s, 4)
    bars.classPowerOffsetX, bars.classPowerOffsetY = x + (w - width) / 2 - 2, y - h / 2 + 2 - resourceY
    g.castbarPlayerBarWidth, g.castbarPlayerBarHeight = width, Size(15, s, 10)
    g.castbarPlayerOffsetY = -castY - g.castbarPlayerBarHeight / 2
    g.castbarTargetBarWidth, g.castbarTargetBarHeight = w, Size(30, s, 15)
    g.castbarTargetOffsetY = -h - g.castbarTargetBarHeight - Size(14, s)
    local tot = f.targettarget
    tot.width, tot.height = Size(74, s, 48), Size(22, s, 14)
    tot.offsetX, tot.offsetY = -x, -floor((head - h) / 2) - Size(9, s)
    tot.directNameWidth, tot.nameFontSize = tot.width - 4, Size(12, s, 9)
    f.pet.width, f.pet.height = Size(122, s, 76), Size(23, s, 16)
    f.pet.offsetX, f.pet.offsetY, f.pet.directNameWidth = -x, -Size(470, s), f.pet.width - 4
    SideFrames(f, view, s)
    Groups(f, s)
    return f
end

function Glow.Frames(source, view)
    local f = Glow.BaseFrames(source, view)
    if f == source then return source end
    local s, p, t = Scale(view), f.player, f.target
    -- The edge textures have transparent margins. Fit the opening exactly
    -- to the underlying status bar, including at fractional user scales.
    for _, row in ipairs({ p, t }) do
        row.texLayer2Width = Size(row.width * 512 / 476, 1)
        row.texLayer2Height = Size(row.height * 128 / 92, 1)
    end
    p.texLayer3Width = Size(p.detachedPowerBarWidth * 512 / 492, 1)
    p.texLayer3Height = Size(p.detachedPowerBarHeight * 64 / 44, 1)
    t.directHealthLeftOffsetX, t.hpTextLeftFontSize = Size(8, s, 5), Size(20, s, 11)
    t.levelIndicatorOffsetX, t.levelIndicatorOffsetY = -Size(10, s, 6), Size(6, s, 4)
    t.directNameWidth, t.nameFontSize = Size(162, s), Size(15, s, 10)
    local left = t.directHealthLeftOffsetX + t.hpTextLeftFontSize * 4 + 3
    local right = 2 * t.levelIndicatorSize - t.levelIndicatorOffsetX + 3
    t.directNameWidth = min(t.directNameWidth, t.width - left - right)
    t.directNameOffsetX = floor((left - right) / 2)
    p.hpTextCenterFontSize = Size(17, s, 10)
    return Suite.Presets.FitCombatText(f, "glow")
end

local function Actions(m, s, view)
    local a, cd = m.actionbars, m.cooldownManager
    if a then
        local size, gap = ActionSize(s), max(1, floor(s))
        local x = (12 * size + 11 * gap + Size(54, s)) / 2
        a.bar1Size, a.bar2Size, a.bar1Spacing, a.bar2Spacing = size, size, gap, gap
        a.bar1Y, a.bar2Y = Size(29, s), Size(29, s)
        a.bar1X, a.bar2X = -math.ceil(x + 2), math.ceil(x + 2)
        a.bar1KeybindSize, a.bar2KeybindSize = Size(10, s, 8), Size(10, s, 8)
        a.bar11Y, a.bar12Y = Size(78, s), Size(78, s)
        a.bar11Size, a.bar12Size = Size(20, s, 16), Size(20, s, 16)
        local side = min(Size(380, s, 170), floor(view.width / 2 - Size(420, s, 200) - 117))
        a.bar11X, a.bar12X = -side, side
        a.bar4Size, a.bar4X, a.bar4Y = Size(29, s, 16), Size(650, s), Size(16, s)
        if a.bar4X + 3 * a.bar4Size + 26 > view.width / 2 - Size(247, s, 168) then
            a.bar4Point, a.bar4X, a.bar4Y = 9, -12, Size(22, s) + Size(196, s, 102) + 6
        end
    end
    if cd then
        cd.ess_size, cd.uti_size = Size(32, s, 17), Size(32, s, 17)
        cd.ess_spacing, cd.uti_spacing = Size(2, s, 1), Size(2, s, 1)
        cd.ess_y = -Size(180, s)
        local _, _, _, utility = Stack(s)
        cd.uti_gap = utility + cd.ess_y - cd.ess_size
    end
end

function Glow.BaseModules(m, view)
    local s, height = Scale(view), view.height
    Actions(m, s, view)
    local map, a, xp, reminders = m.minimap, m.playerAuras, m.xpBar, m.buffReminders
    local size, edge = MapSize(s), max(MapSize(s), 220)
    if map then map.size, map.infoLocationWidth = size, size - 16 end
    if xp then xp.width, xp.y, xp.height = size, -size - 16, Size(12, s, 10) end
    if a then
        local icon = Size(32, s, 20)
        a.iconWidth, a.iconHeight, a.debuffIconWidth, a.debuffIconHeight = icon, icon, icon, icon
        a.spacing, a.rowSpacing = Size(4, s, 2), Size(4, s, 2)
        a.debuffOffset = 2 * (icon + a.rowSpacing) + 4
        a.perRow = max(3, min(19, floor((view.width / 2 - size - 170) / (icon + a.spacing))))
    end
    if reminders then reminders.size, reminders.y = Size(29, s, 22), -12 end
    local meter, chat, q = m.damageMeter, m.chat, m.objectives
    local meterHeight = Size(196, s, 102)
    if meter then
        meter.w1Width, meter.w1Height = Size(247, s, 168), meterHeight
        meter.w1X, meter.w1Y = -12, Size(22, s)
    end
    if chat then
        chat.windowWidth = min(Size(420, s, 200), floor(view.width / 2 - Size(495, s)) - 26)
        chat.windowHeight, chat.windowX = Size(185, s, 96), 12
    end
    if q then
        q.width, q.y = edge, -size - 68
        q.height = max(220, min(Size(474, s), height + q.y - meterHeight - Size(22, s) - 2 * Size(29, s, 16) - 20))
    end
    local r, t = m.lootRolls, m.lootToastFilter
    if r then
        r.scale = view.width < 1360 and 70 or 85
        r.point, r.x, r.y = 1, 14, -math.ceil(height * 61 / r.scale)
    end
    if t then t.y, t.scale = -8, height < 940 and 62 or 85 end
end

function Glow.Modules(m, view)
    Glow.BaseModules(m, view)
    local s, map, meter, xp, tracker = Scale(view), m.minimap, m.damageMeter, m.xpBar, m.objectives
    local size, right = MapSize(s), -10
    local xpHeight = Size(14, s, 12)
    local top = 10 + xpHeight + 9
    local meterHeight = Size(210, s, 110)
    if xp then
        xp.x, xp.y, xp.height, xp.width = right, -10, xpHeight, size
        xp.percentTextSize = Size(10, s, 9)
    end
    if map then map.x, map.y = right, -top end
    if meter then
        meter.w1X, meter.w1Y = right, 12
        meter.w1Width, meter.w1Height = size, meterHeight
    end
    local a = m.actionbars
    local aux = a and a.bar4Point == 9
    if a then
        if a.bar4X + 3 * a.bar4Size + 26 > view.width / 2 - size then aux = true end
        if aux then a.bar4Point, a.bar4X, a.bar4Y = 9, right, 12 + meterHeight + 10 end
    end
    if tracker then
        local offset = top + size + 38
        local bottom = 12 + meterHeight + (aux and (2 * a.bar4Size + 14) or 0)
        tracker.x, tracker.y, tracker.width = right, -offset, size
        tracker.height = max(220, min(Size(396, s), view.height - offset - bottom - 12))
    end
end
