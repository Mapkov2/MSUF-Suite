local _, Suite = ...
local Cinematic = {}
Suite.InstallerCinematic = Cinematic
local floor, max, min = math.floor, math.max, math.min

-- Anchor the combat cluster to the lower edge so extra horizontal space
-- never pulls the frames or the cast bar away from the character.
local function Scale(view)
    return max(.54, min(1.6, view.width / 1880, view.height / 1209))
end

local function Size(v, s, minimum)
    return max(minimum or 0, floor(v * s + .5))
end

-- Keep both names on the outside and reserve the inner ends for 100%.
-- The gap is based on the actual font floor, even at small UI scales.
function Cinematic.Frames(source, view)
    local f = Suite.InstallerGlow.BaseFrames(source, view)
    if f == source then return source end
    local s = Scale(view)
    local x, y = Size(196, s, 144), view.height / 2 - Size(260, s)
    local w, h = min(220, Size(172, s, 128)), min(24, Size(18, s, 16))
    local font, power = min(14, Size(11, s, 10)), min(4, Size(3, s, 2))
    local pad, lift = Size(6, s, 5), math.ceil(power / 2)
    for _, key in ipairs({ "player", "target" }) do
        local row, sign = f[key], key == "player" and -1 or 1
        row.offsetX, row.offsetY, row.width, row.height = sign * x, -y, w, h
        row.powerBarHeight = power
        row.directNameWidth, row.directNameOffsetX = w - 4 * font - 2 * pad - 8, -sign * pad
        row.directNameOffsetY, row.directHealthRightOffsetY, row.directHealthLeftOffsetY = lift, lift, lift
        row.directHealthRightOffsetX, row.directHealthLeftOffsetX = -pad, pad
        row.nameFontSize, row.hpTextLeftFontSize, row.hpTextRightFontSize = font, font, font
        local lane = f.auras3.perUnit[key].layout
        local icon = min(floor((w - 22) / 8), Size(16, s, 12))
        lane.buffGroupIconSize, lane.debuffGroupIconSize = icon, icon
        lane.buffGroupOffsetY, lane.debuffGroupOffsetY = icon + 4, icon + 4
    end
    local bars, g = f.bars, f.general
    bars.classPowerWidth, bars.classPowerHeight = w - 24, Size(4, s, 3)
    bars.classPowerOffsetX, bars.classPowerOffsetY = 10, -h - 2
    g.castbarPlayerBarWidth, g.castbarPlayerBarHeight = Size(164, s, 118), Size(14, s, 12)
    g.castbarPlayerOffsetY = -y
    g.castbarTargetBarWidth, g.castbarTargetBarHeight = w, Size(13, s, 12)
    g.castbarTargetOffsetY = -h - g.castbarTargetBarHeight - 4
    local pet, tot = f.pet, f.targettarget
    pet.width, pet.height = Size(96, s, 78), Size(14, s, 13)
    pet.offsetX, pet.offsetY = -x, -y - h / 2 - bars.classPowerHeight - pet.height / 2 - 9
    tot.width, tot.height, tot.offsetX = min(144, Size(112, s, 96)), pet.height, 0
    tot.offsetY = -g.castbarTargetBarHeight - 9
    pet.directNameWidth, tot.directNameWidth = pet.width - 6, tot.width - 6
    local party = f.gf_party
    party.width, party.height, party.spacing, party.offsetX = Size(98, s, 84), Size(22, s, 28), Size(6, s, 5), 12
    local focus, boss = f.focus, f.boss
    focus.width, focus.height = Size(134, s, 104), Size(18, s, 16)
    boss.width, boss.height = Size(130, s, 104), focus.height
    focus.directNameWidth, boss.directNameWidth = focus.width - 6, boss.width - 6
    if Suite.Client.isForever then
        Suite.Presets.ThreatBeside(f.target, false, font)
        Suite.Presets.ThreatBeside(focus, false, font)
        Suite.Presets.ThreatBeside(boss, true, font)
    end
    g.castbarFocusBarWidth, g.bossCastbarWidth = focus.width, boss.width
    g.castbarFocusOffsetY = -focus.height - g.castbarFocusBarHeight - 4
    for i = 0, 5 do
        local lane = f.auras3.perUnit[i == 0 and "focus" or "boss" .. i].layout
        local icon = min(floor((boss.width - 22) / 8), Size(14, s, 10))
        local dy = i == 0 and g.castbarFocusOffsetY - 3 or -boss.height - g.bossCastbarHeight - 6
        lane.buffGroupIconSize, lane.debuffGroupIconSize = icon, icon
        lane.buffGroupOffsetY, lane.debuffGroupOffsetY = dy, dy
    end
    return f
end

-- OwnedMicroBar measures native hit boxes, not the smaller line artwork.
-- Budget two rows on both clients, including the shell and hover padding.
function Cinematic.MenuMetrics(width)
    local padding = 4
    local scale = min(.8, floor(100 * (width - 2 * padding) / (7 * 40)) / 100)
    return scale, padding, math.ceil(2 * 40 * scale) + 2 * padding
end

local function Sidebar(m, s, view)
    local map, xp, tracker = m.minimap, m.xpBar, m.objectives
    local size, gap = min(232, Size(196, s, 174)), 8
    local xpY, xpHeight = -12 - size - 10, Size(14, s, 14)
    -- XP and tracker both clamp to 220. Center the smaller map over their shared column.
    local column = max(220, size)
    if map then
        map.size, map.infoLocationWidth = size, size - 16
        map.x, map.y = -10 - floor((column - size) / 2), -12
    end
    if xp then xp.width, xp.y, xp.height = column, xpY, xpHeight end
    local meter, bars = m.damageMeter, m.actionbars
    if meter then
        meter.w1Width, meter.w1X = column, -10
        -- On narrow screens the auxiliary buttons fit above the meter, clear of the pet bar.
        if bars and (bars.bar4Point == 9 or bars.bar4X + 3 * bars.bar4Size + 26 > view.width / 2 - column) then
            bars.bar4Point, bars.bar4X, bars.bar4Y = 9, -10, meter.w1Y + meter.w1Height + 8
        end
    end
    if tracker then
        local _, _, menuHeight = Cinematic.MenuMetrics(column)
        tracker.y = xpY - xpHeight - 2 * gap - menuHeight
        tracker.width = column
        tracker.height = max(220, min(Size(300, s), view.height + tracker.y - Size(196, s, 102) - 108))
    end
    local a = m.playerAuras
    if a then
        local icon = Size(25, s, 18)
        a.iconWidth, a.iconHeight, a.debuffIconWidth, a.debuffIconHeight = icon, icon, icon, icon
        a.debuffOffset = 2 * (icon + a.rowSpacing) + 4
        a.perRow = max(3, min(19, floor((view.width / 2 - column - 170) / (icon + a.spacing))))
    end
end

function Cinematic.Modules(m, view)
    Suite.InstallerGlow.BaseModules(m, view)
    local s, a, cd = Scale(view), m.actionbars, m.cooldownManager
    if a then
        local size, gap = Size(26, s, 18), Size(2, s, 1)
        for i = 1, 3 do
            local k = "bar" .. i
            a[k .. "Size"], a[k .. "Spacing"] = size, gap
            a[k .. "X"], a[k .. "Y"] = 0, Size(18, s) + (i - 1) * (size + gap)
            a[k .. "KeybindSize"], a[k .. "CountSize"] = Size(10, s, 8), Size(11, s, 8)
        end
        local aux = Size(20, s, 16)
        local narrow = view.width / 2 < 6 * (size + gap) + 10 * aux + Size(420, s) + 55
        local columns = narrow and 5 or 10
        a.bar11Rows, a.bar12Rows = 10 / columns, 10 / columns
        local side = 6 * (size + gap) + math.ceil(columns * (aux + 2) / 2) + 4
        a.bar11X, a.bar12X, a.bar11Size, a.bar12Size = -side, side, aux, aux
        a.bar11Y, a.bar12Y = a.bar1Y, a.bar1Y
    end
    if cd then
        cd.ess_size, cd.uti_size = Size(24, s, 17), Size(24, s, 17)
        cd.ess_y = Size(352, s) - view.height / 2
        cd.uti_gap = Size(3, s, 2)
    end
    Sidebar(m, s, view)
    if m.hudVisibility then m.hudVisibility.alertY = -Size(96, s) end
end
