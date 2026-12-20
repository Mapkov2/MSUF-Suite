local _, P = ...
local A = P.NS.AFKView
local guild = { .62, .88, .75 }
local stats = { { "zone", "Zone" }, { "xp", "Experience" }, { "rest", "Rested" }, { "job", "Professions" } }

-- Classic retains its own model scene and two full equipment rails. The
-- optional rows fit in the central lane without covering either rail.
function A.Classic(v, d)
    local y = 28
    if d.timer or d.clock then
        if d.timer then v.timer = A.Text(v, "00:00", 580, y, 400, 40, d.accent) end
        A.Clock(v, d, 1060, y, 400, 40, "RIGHT")
        y = y + 64
    end
    if d.guild then
        A.Text(v, d.guild, 580, y, 880, 30, guild, "CENTER")
        y = y + 48
    end
    if d.xp or d.rest then
        A.Stat(v, "Experience", d.xp, 580, y, 410, 28)
        A.Stat(v, "Rested", d.rest, 1050, y, 410, 28)
        y = y + 48
    end
    if d.job then
        A.Stat(v, "Professions", d.job, 580, y, 880, 28)
        y = y + 48
    end
    A.Text(v, d.note, 580, y, 880, 32, A.White, "CENTER")
end

local function StatCount(d)
    local n = 0
    for _, field in ipairs(stats) do if d[field[1]] then n = n + 1 end end
    return n
end

local function Stats(v, d, x, y, width, row)
    for _, field in ipairs(stats) do
        local value = d[field[1]]
        if value then
            A.Stat(v, field[2], value, x, y, width, 34)
            if field[1] == "xp" and d.progress then
                A.Box(v, x, y + 49, width, 7, A.White, .24)
                if d.progress > 0 then A.Box(v, x, y + 49, width * d.progress, 7, d.accent, 1) end
            end
            y = y + row
        end
    end
end

local function Identity(v, d, x, y, w, align, size)
    if d.name then
        A.Text(v, d.name, x, y, w, size, A.White, align)
        y = y + math.ceil(size * 1.4)
    end
    if d.spec then
        A.Text(v, d.spec, x, y, w, 39, d.accent, align)
        y = y + 58
    end
    if d.guild then
        A.Text(v, d.guild, x, y, w, 34, guild, align)
        y = y + 50
    end
    if d.note then
        A.Text(v, d.note, x, y + 12, w, 34, A.White, align)
        y = y + 66
    end
    return y
end

local function Height(d, size)
    return (d.name and math.ceil(size * 1.4) or 0) + (d.spec and 58 or 0) + (d.guild and 50 or 0) + (d.note and 66 or 0)
end

local function Column(v, d, watch)
    local right = (d.variant == 1) == watch
    local x, align = right and 1020 or 100, right and "RIGHT" or "LEFT"
    if not d.actor then x, align = 560, "CENTER" end
    local count, size = StatCount(d), watch and 64 or 94
    local timeSize = count > 2 and 136 or 200
    local timeHeight = watch and d.clock and timeSize * 1.32 or 0
    local h = timeHeight + Height(d, size) + (count > 0 and 50 + count * 68 or 0)
    local center = d.gear and 538 or 578
    local y = math.floor(center - h / 2)
    A.Status(v, d, 96, 59, 420)
    if watch then
        A.Clock(v, d, x, y, 920, timeSize, align)
        y = y + timeHeight
    else
        A.Clock(v, d, 1496, 54, 444, 46, "RIGHT")
    end
    y = Identity(v, d, x, y, 920, align, size)
    if count > 0 then
        if d.name or d.spec or d.guild or d.note or timeHeight > 0 then A.Box(v, x, y + 23, 920, 2, A.White, .32) end
        Stats(v, d, x, y + 50, 920, 68)
    end
    A.Actor(v, d, right and 510 or 1530, center, d.gear and 770 or 852)
    A.Gear(v, d, 1020, 1000, 68, 12)
end

function A.Sheet(v, d) Column(v, d, false) end
function A.Watch(v, d) Column(v, d, true) end

function A.Panorama(v, d)
    A.Status(v, d, 90, 62, 420)
    A.Clock(v, d, 1480, 48, 470, 68, "RIGHT")
    local count = StatCount(d)
    local info = Height(d, 64)
    local top = (d.gear and 966 or 1060) - math.max(info, count * 62)
    local cx = d.variant == 2 and 484 or d.variant == 3 and 1556 or 1020
    A.Actor(v, d, cx, (top + 52) / 2, math.min(752, top - 160))
    if info > 0 or count > 0 or d.gear then
        A.Box(v, 0, top - 38, 2040, 1158 - top, A.Dark, .78)
        A.Box(v, 84, top - 38, 1872, 2, A.White, .3)
    end
    Identity(v, d, 88, top, count > 0 and 930 or 1864, "LEFT", 64)
    Stats(v, d, 1080, top, 870, 62)
    A.Gear(v, d, 1020, 1000, 68, 12)
end
