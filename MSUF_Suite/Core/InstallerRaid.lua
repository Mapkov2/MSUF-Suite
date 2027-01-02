local _, Suite = ...
-- Modern Raid UI. The two imports (Suite and Core) can be prepared in
-- either order. Derive their reserved screen areas from the same viewport.
local Raid = {}
Suite.InstallerRaid = Raid
local floor, min, max = math.floor, math.min, math.max

local function TrackerSize(view)
    -- Keep the tracker's minimum logical height above the target aura rows.
    local room = floor(view.height / 2) + 60 - 198 -- map, labels and gap above the list
    local scale = max(60, min(100, floor(room * 20 / 220) * 5))
    return max(220, min(260, floor(view.width * .19))), scale
end

local function Columns(view)
    local tracker, scale = TrackerSize(view)
    local right = math.ceil(tracker * scale / 100) + 40
    local available = floor(view.width / 2) + 82 - right - 24
    local arena = max(152, min(228, floor((available + 18) / 2)))
    return right, arena, max(140, min(192, available - arena))
end

function Raid.GridRoom(view)
    local right, arena, boss = Columns(view)
    local left = view.width - right - arena - 24 - boss
    return min(view.width / 2 - 110, left - 20)
end

local function Compact(view)
    return view.height < 820 or view.width < 1250
end

function Raid.ChatSize(view, width, height)
    if view.width >= 1500 and view.height >= 850 then return width, height end
    return min(width, max(200, floor(view.width / 2 - 397))),
        min(height, max(80, floor(view.height / 2 - 254)))
end

function Raid.Panels(m, view)
    local map, a, q = m.minimap, m.playerAuras, m.objectives
    if view.height < 760 and m.damageMeter and m.damageMeter.w1Height then
        m.damageMeter.w1Height = min(m.damageMeter.w1Height, 150)
        -- At high UI scale the target bottom is only 184 above the screen edge.
        local actions = m.actionTracker
        local meter = m.damageMeter
        if view.height < 700 and actions and actions.anchorTarget == 1 and meter.w3Height then
            actions.y = 154
            meter.w3Height = min(meter.w3Height, actions.y - meter.w3Y - 1)
        end
    end
    local r = m.buffReminders
    if r then
        r.point, r.x, r.y = 2, min(0, floor(view.width / 2) - 516), view.height < 720 and -8 or -30
        r.size, r.columns = 24, 6
    end
    if not map or not map.size then return end
    -- The three labels have their own hit rectangles below the map.
    local cell = floor(map.size / 3)
    for i, prefix in ipairs({ "infoClock", "infoFPS", "infoLatency" }) do
        map[prefix .. "Anchor"] = Suite.MinimapTextAnchor.BELOW
        map[prefix .. "X"], map[prefix .. "Y"] = (i - 2) * cell, -3
        map[prefix .. "Width"], map[prefix .. "Size"] = cell - 8, 10
        map[prefix .. "Box"] = Suite.MinimapTextBox.BORDER
    end
    map.landingX, map.landingY = 0, 0
    map.buttonMailX, map.buttonMailY = 0, -28
    if q and q.height then
        q.width, q.scale = TrackerSize(view)
        q.minimapDockGap = math.ceil(2800 / q.scale)
        local bottom = view.height - 202
        if view.width < 1320 then bottom = min(bottom, floor(view.height / 2) + 60) end
        q.height = max(220, min(q.height, floor((bottom + map.y - map.size) * 100 / q.scale) - q.minimapDockGap))
    end
    if not a then return end
    -- Four full buff lines, a gutter and two debuff lines. The first
    -- 15 units on the right are the native buff collapse button.
    local size = Compact(view) and 18 or 24
    a.iconWidth, a.iconHeight, a.spacing, a.rowSpacing = size, size, 2, 2
    a.debuffIconWidth, a.debuffIconHeight = size + 2, size + 2
    a.x, a.y, a.debuffX = -map.elementSize - map.elementDistance - 8, -2, -15
    a.perRow, a.debuffOffset = Compact(view) and 10 or 12, 4 * (size + 2) + 4
end

-- Reserve one complete cast and a pair of four-icon lanes below each HP bar.
-- Arena trinkets use the separate gutter on the right.
local function Column(f, unit, count, right, top, bottom, width, pair)
    local bar, g = f[unit], f.general
    if not bar then return end
    local pitch = min(96, floor((bottom - top) / count))
    local hp, cast = min(36, floor(pitch * .39)), min(14, floor(pitch * .18))
    local size = min(24, floor((width - 20) / 8), pitch - hp - cast - 11)
    bar.anchorToUnitframe, bar.anchorFrameName = "FREE", "UIParent"
    bar.point, bar.relativePoint, bar.bossLayoutMode = "TOPRIGHT", "TOPRIGHT", "VERTICAL_DOWN"
    bar.screenPositionMode, bar.screenPositionHeight, bar._screenRefH = nil, nil, nil
    bar.offsetX, bar.offsetY, bar.spacing = -right, -top, -pitch
    bar.width, bar.height = width, hp
    bar.directNameWidth = min(bar.directNameWidth or 110, width - 94)
    g[unit .. "CastbarWidth"], g[unit .. "CastbarHeight"] = width, cast
    g[unit .. "CastbarOffsetX"], g[unit .. "CastbarOffsetY"] = 0, 0
    local units = f.auras3 and f.auras3.perUnit
    if not units or not units[unit .. "1"] then return end
    for i = 1, count do
        local key = unit .. i
        -- Some Forever exports predate the fourth and fifth opponents.
        local lane = units[key] or Suite.CopyValue(units[unit .. "1"])
        units[key] = lane
        if lane.layout and lane.layoutShared then pair(lane, 4, size, -hp - cast - 6) end
    end
end

function Raid.Opponents(f, view, pair)
    if not f.general then return end
    local top = Compact(view) and 144 or 178
    local bottom = max(top + 250, floor(view.height / 2) + (view.height < 760 and 36 or 64))
    local right, width, boss = Columns(view)
    Column(f, "arena", Suite.Client.isForever and 5 or 3, right, top, bottom, width, pair)
    Column(f, "boss", 5, right + width + 24, top, bottom, boss, pair)
    local units = f.auras3 and f.auras3.perUnit
    local row = units and units.target and units.target.layout
    if row and row.buffGroupIconSize and row.debuffGroupIconSize then
        local g = f.general
        local cast = (g.castbarTargetOffsetY or 0) > 0 and g.castbarTargetOffsetY + g.castbarTargetBarHeight + 3 or 0
        row.debuffGroupOffsetY = cast + math.ceil(row.debuffGroupIconSize) + 2
        row.buffGroupOffsetY = row.debuffGroupOffsetY + math.ceil(row.buffGroupIconSize) + 3
    end
end
