local _, Suite = ...
local Sha = {}
Suite.InstallerSha = Sha
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max

-- Final walkthrough at 36:34, normalized to 1920 x 1080. All adjustments
-- run on private setup copies, never on a combat event or a live viewer.
local function Scale(view)
    return min(view.width / 1920, view.height / 1080, 1.65)
end

local function Size(n, s, minimum)
    return max(minimum or 1, floor(n * s + .5))
end

-- Round a single icon first, then use its exact row width on every layer.
local function Center(s)
    local icon, strip = Size(31, s, 16), Size(8, s, 5)
    local height, y = 2 * Size(17, s, 11), -Size(167, s)
    local cast, gap = Size(16, s, 12), Size(1.25, s)
    local top = y + height / 2
    local text = Size(12, s, 9)
    return { icon = icon, strip = strip, height = height, width = 9 * icon, y = y, cast = cast, gap = gap,
        essential = top + icon + gap, utility = top - height - cast - 2 * gap,
        text = text, buffs = top + icon + 3 * gap + strip + text + 2 + Size(25, s, 16) }
end

local function Rail(row, width, height, x, y, power, s)
    row.width, row.height, row.offsetX, row.offsetY = width, height, x, y
    row.powerBarHeight = power
    local size, inset = Size(13, s, 9), Size(4, s, 2)
    row.hpFontSize, row.hpTextRightFontSize, row.nameFontSize = size, size, size
    row.directNameWidth = max(20, width - 5 * size - 3 * inset)
    row.directNameOffsetX, row.directHealthRightOffsetX = inset, -inset
    row.directNameOffsetY, row.directHealthRightOffsetY = floor(power / 2), floor(power / 2)
end

local function Cast(g, prefix, row, height, s)
    g[prefix .. "BarWidth"], g[prefix .. "BarHeight"] = row.width, height
    g[prefix .. "OffsetY"] = -row.height - height - Size(1.25, s)
    local size = min(height - 2, Size(12, s, 9))
    g[prefix .. "TimeFontSize"], g[prefix .. "SpellNameFontSize"] = size, size
end

local function Groups(f, s)
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local c, party = f[key], key == "gf_party"
        c.width = party and Size(144, s, 89) or Size(67, s, 45)
        c.height = party and Size(43, s, 30) or Size(32, s, 20)
        c.spacing, c.offsetX, c.offsetY = Size(4, s, 2), Size(16, s), Size(30, s)
        c.nameFontSize, c.powerHeight = Size(11, s, 8), Size(4, s, 2)
        c.nameMaxChars = party and 10 or 6
        local size = min(floor((c.width - 6) / 4), c.height - c.powerHeight - c.nameFontSize - 3)
        c.roleIconSize, c.roleIconY = size, c.powerHeight
        for index, name in ipairs({ "debuff", "externals", "buff" }) do
            local lane = c.auras[name]
            lane.size, lane.x, lane.y = size, 2 + index * (size + 1), c.powerHeight
        end
    end
end

local function UnitAuras(f, unit, s)
    local c, lane = f[unit], f.auras3.perUnit[unit].layout
    local size = min(Size(20, s, 10), floor((c.width - 10) / (unit == "target" and 10 or 6)))
    lane.buffGroupIconSize, lane.debuffGroupIconSize = size, size
    lane.buffGroupOffsetY, lane.debuffGroupOffsetY = size + 2, size + 2
    lane.buffCooldownTextSize, lane.debuffCooldownTextSize = Size(10, s, 8), Size(10, s, 8)
end

-- UIParent offsets on the free tracker are measured in its own scale.
local function TrackerScale(s)
    return min(160, Size(100, s, 65))
end

local function Target(f, view, s)
    local t, tot, focus = f.target, f.targettarget, f.focus
    local width, h, gap = Size(244, s, 132), Size(33, s, 22), Size(4, s, 3)
    local right = view.width / 2 - 240 * TrackerScale(s) / 100 - 5
    local x = min(Size(389, s), floor(right - width / 2))
    Rail(t, width, h, x, -Size(17, s), Size(5, s, 3), s)
    Rail(focus, Size(188, s, 105), Size(28, s, 20), x, Size(115, s), Size(4, s, 3), s)
    Cast(f.general, "castbarTarget", t, Size(16, s, 12), s)
    Cast(f.general, "castbarFocus", focus, Size(16, s, 12), s)
    UnitAuras(f, "target", s)
    UnitAuras(f, "focus", s)
    local portrait = Size(31, s, 18)
    local available = floor(right - x - width / 2 - portrait - 2 * gap)
    local beside = available >= Size(132, s, 100)
    local w = beside and min(available, Size(215, s)) or width - portrait - gap
    local dx = portrait + gap + (beside and 0 or -width)
    local dy = beside and 0 or -f.general.castbarTargetBarHeight - portrait - 2 * gap
    Rail(tot, w, Size(26, s, 18), dx, dy, 0, s)
    tot.portraitSizeOverride, tot.portraitWidth, tot.portraitHeight = portrait, portrait, portrait
    Suite.Presets.ThreatBeside(t, true, 9)
    Suite.Presets.ThreatBeside(focus, true, 9)
end

function Sha.Frames(source, view)
    if not (source and source.player and source.gf_party and source.auras3) then return source end
    local f, s = Suite.CopyValue(source), Scale(view)
    local c, b, g = Center(s), f.bars, f.general
    g.combatStateIndicatorSize = Size(12, s, 8)
    g.combatStateIndicatorOffsetX, g.combatStateIndicatorOffsetY = Size(3, s), Size(3, s)
    g.restedStateIndicatorSize, g.restedStateIndicatorOffsetX = Size(18, s, 12), -Size(22, s, 16)
    Rail(f.player, c.width, c.height, 0, c.y, Size(7, s, 4), s)
    f.player.hpFontSize, f.player.hpTextRightFontSize = Size(16, s, 11), Size(16, s, 11)
    Cast(g, "castbarPlayer", f.player, c.cast, s)
    if Suite.Client.isForever then b.classPowerTextMode = "AUTO" end
    b.classPowerWidth, b.classPowerHeight, b.classPowerFontSize = c.width, c.strip, c.text
    b.classPowerOffsetY = c.icon + c.strip + 2 * c.gap + 2
    b.classPowerTextOffsetY = ceil((c.text + c.strip) / 2) + c.gap
    Target(f, view, s)
    Rail(f.pet, Size(161, s, 99), Size(26, s, 19), -Size(390, s), -Size(116, s), Size(4, s, 3), s)
    local boss = f.boss
    Rail(boss, Size(138, s, 90), Size(24, s, 18), -Size(285, s), Size(275, s), Size(4, s, 3), s)
    g.bossCastbarWidth, g.bossCastbarHeight = boss.width, Size(14, s, 10)
    boss.spacing = -boss.height - g.bossCastbarHeight - Size(10, s, 7)
    Suite.Presets.ThreatBeside(boss, false, 9)
    Groups(f, s)
    return f
end

local function Actions(a, s)
    local size, y = Size(32, s, 16), Size(33, s)
    local extra = Size(20, s, 16)
    for _, i in ipairs({ 1, 2, 11, 12 }) do
        local p = "bar" .. i
        a[p .. "Size"] = i < 11 and size or extra
        a[p .. "CooldownSize"], a[p .. "CountSize"] = Size(13, s, 9), Size(10, s, 8)
        a[p .. "X"] = i == 2 and -6 * (size + 1) - 6 or 0
        a[p .. "Y"] = i < 11 and y or y + 2 * size + 6 + (i - 11) * (extra + 3)
    end
end

local function Footer(m, view, s)
    local chat, meter, tracker = m.chat, m.damageMeter, m.actionTracker
    if chat then
        chat.windowWidth, chat.windowHeight = Size(388, s, 200), Size(108, s, 80)
        chat.windowX, chat.windowY, chat.fontSize = Size(16, s), Size(36, s, 36), Size(11, s, 9)
    end
    local width, height = Size(200, s, 154), Size(124, s, 78)
    if meter then
        meter.w1X, meter.w2X, meter.w1Y, meter.w2Y = -width - 7, -5, 4, 4
        meter.w1Width, meter.w2Width, meter.w1Height, meter.w2Height = width, width, height, height
        meter.barHeight, meter.headerHeight = Size(20, s, 13), Size(16, s, 16)
        meter.headerIconSize = min(meter.headerHeight - 2, Size(14, s, 14))
        meter.leftSize, meter.rightSize, meter.titleSize = Size(11, s, 9), Size(11, s, 9), Size(10, s, 9)
        meter.totalColumnWidth, meter.rateColumnWidth = Size(39, s, 33), Size(38, s, 31)
    end
    if tracker then
        local scale = Size(70, s, 60)
        tracker.scale, tracker.width = scale, floor(width * 100 / scale)
        tracker.x, tracker.y = -ceil(500 / scale), ceil((height + 7) * 100 / scale)
    end
    if m.objectives then
        local q = m.objectives
        q.scale = TrackerScale(s)
        local k = q.scale / 100
        q.width, q.x, q.y = 232, -8, -max(246, ceil(188 / k))
        local room = (view.height - height - 19 - 144 * Size(70, s, 60) / 100) / k
        q.height = min(510, floor(room + q.y))
    end
end

function Sha.Modules(m, view)
    local s, cd, aura, map = Scale(view), m.cooldownManager, m.playerAuras, m.minimap
    if m.actionbars then Actions(m.actionbars, s) end
    Footer(m, view, s)
    if cd then
        local c = Center(s)
        cd.ess_size, cd.ess_y = c.icon, c.essential
        cd.uti_size, cd.uti_y = Size(28, s, 16), c.utility
        cd.buf_size, cd.buf_y = Size(25, s, 16), c.buffs
        for _, name in ipairs({ "ess", "uti", "buf" }) do
            cd[name .. "_stackSize"], cd[name .. "_cdSize"] = Size(11, s, 8), Size(12, s, 8)
        end
    end
    if map then
        map.size, map.x, map.y = Size(144, s, 100), -Size(16, s), -Size(26, s, 21)
        map.infoLocationWidth = map.size
    end
    if aura then
        local size = Size(26, s, 16)
        aura.iconWidth, aura.iconHeight, aura.spacing = size, size, Size(5, s)
        aura.debuffIconWidth, aura.debuffIconHeight, aura.rowSpacing = size, size, Size(10, s, 9)
        aura.x, aura.y, aura.debuffX, aura.debuffOffset = -Size(9, s), Size(26, s, 21) - 3, -15, 2 * (size + aura.rowSpacing)
    end
    if m.xpBar then m.xpBar.width = Size(384, s, 240) end
    local r, t = m.lootRolls, m.lootToastFilter
    if r then
        r.scale, r.point, r.x, r.y = view.width < 1440 and 65 or 80, 1, 18, -99
    end
    if t then
        t.scale, t.point, t.x = view.width < 1440 and 60 or 75, 7, 18
        t.y = ceil((Size(108, s, 80) + Size(36, s, 36) + 52) * 100 / t.scale)
    end
end

function Sha.Preview(scene, f, modules, add)
    local cd = modules.cooldownManager
    if cd and cd.enabled then
        for _, k in ipairs({ "uti", "buf" }) do
            if cd[k .. "_on"] then
                local utility, size, n = k == "uti", cd[k .. "_size"], cd[k .. "_perRow"]
                local row = add(scene, utility and "utilityCooldowns" or "trackedBuffs", utility and "Utility cooldowns" or "Buffs",
                    (scene.width - n * size) / 2, scene.height / 2 - cd[k .. "_y"], n * size, size, "icons", cd)
                row.count, row.columns, row.rows, row.module = n, n, 1, "cooldownManager"
                row.iconWidth, row.iconHeight, row.gap = size, size, 0
            end
        end
    end
    local a = modules.actionTracker
    if a and a.enabled then
        local scale = a.scale / 100
        add(scene, "actions", "Action tracker", scene.width + (a.x - a.width) * scale,
            scene.height - (a.y + a.rows * a.rowHeight) * scale, a.width * scale, a.rows * a.rowHeight * scale, "list", a)
    end
    if scene.minimap then scene.minimap.barMask = "Interface\\Buttons\\WHITE8X8" end
    if scene.keepFrames or not f then return end
    if scene.player then scene.player.powerStripe = "fff540" end
    local tot = scene.targettarget
    if tot then
        local size = tot.config.portraitSizeOverride
        add(scene, "targetPortrait", tot.label, tot.x - size, tot.y + (tot.height - size) / 2, size, size, "bar", tot.config)
    end
end
