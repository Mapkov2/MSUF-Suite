local _, P = ...
local A = P.NS.AFKView

-- Geometry only. The screen and its preview supply the same visible fields.
local function Header(v, d)
    A.Status(v, d, 84, 68, 392)
    A.Clock(v, d, 1564, 62, 392, 46, "RIGHT")
end

local function IdentityHeight(d)
    return (d.name and 76 or 0) + (d.spec and 46 or 0) + (d.guild and 44 or 0)
end

local function Identity(v, d, x, y, width, align)
    if d.name then
        A.Text(v, d.name, x, y, width, 54, A.White, align)
        y = y + 76
    end
    if d.spec then
        A.Text(v, d.spec, x, y, width, 32, d.accent, align)
        y = y + 46
    end
    A.Text(v, d.guild, x, y, width, 30, A.Muted, align)
end

-- Relative widths leave space for a long place name and both professions.
local stats = {
    { "zone", "Zone", 4 },
    { "xp", "Experience", 3 },
    { "rest", "Rested", 3 },
    { "job", "Professions", 6 },
}

local function StatLine(v, d, first, bottom, width)
    local weight = 0
    for i = first, #stats do
        local entry = stats[i]
        if d[entry[1]] then weight = weight + entry[3] end
    end
    if weight == 0 then return bottom end
    local unit = math.min(146, width / weight)
    local x = 1020 - weight * unit / 2
    for i = first, #stats do
        local entry = stats[i]
        local value = d[entry[1]]
        if value then
            local w = unit * entry[3]
            A.Stat(v, entry[2], value, x + 24, bottom - 42, w - 48, 28)
            x = x + w
        end
    end
    return bottom - 60
end

function A.Armory(v, d)
    Header(v, d)
    local top = d.actor and 72 or 260
    local bottom = d.actor and 1064 or 860
    if not d.actor and not d.gear then
        top = 530 - IdentityHeight(d)
        bottom = 650
    end
    Identity(v, d, 500, top, 1040, "CENTER")
    bottom = StatLine(v, d, 1, bottom, 1900)
    if d.note then
        bottom = bottom - 60
        A.Text(v, d.note, 96, bottom, 1848, 36, A.White, "CENTER")
    end
    if not d.actor then
        A.Gear(v, d, 1020, 526, 68, 12)
        return
    end

    -- Reserve up to ten rows per rail for Forever, including ammo.
    top = math.max(144, top + IdentityHeight(d) + 18)
    local height = bottom - top - 18
    local center = top + height / 2
    local size = math.min(66, math.floor((height - 72) / 10))
    local inset = d.variant == 2 and 100 or d.variant == 3 and 694 or 612
    A.Actor(v, d, 1020, center, math.min(768, height), false)
    A.Rails(v, d, inset, 2040 - inset - size, center, size, 8)
end

local function JournalSize(zone, width, maximum)
    -- Count UTF-8 leading bytes, reserving extra width for CJK names.
    local units = 0
    for i = 1, #zone do
        local byte = zone:byte(i)
        if byte >= 224 then units = units + 1.5
        elseif byte < 128 or byte >= 192 then units = units + 1 end
    end
    return math.floor(math.min(maximum, math.max(44, width * 1.5 / math.max(1, units))))
end

function A.RefreshZone(v, zone)
    local index = v.zoneIndex
    if not index then return end
    local label = v.labels[index]
    if v.journalWidth then
        local size = JournalSize(zone, v.journalWidth, v.journalMax)
        if size ~= v.fonts[index] then
            P.Suite.SetFont(label, nil, size, "OUTLINE")
            v.fonts[index] = size
        end
    end
    label:SetText(zone)
end

local function JournalTitle(v, d, cx, y, width)
    local modern = d.variant == 2
    local maximum = modern and 94 or 112
    local size = JournalSize(d.zone, width, maximum)
    local title = A.Text(v, d.zone, cx - width / 2, y, width, size, A.White, "CENTER")
    v.zoneIndex, v.journalWidth, v.journalMax = v.lines, width, maximum
    title:SetSize(width, math.ceil(maximum * 1.4))
    local line = y + math.floor(maximum * 1.4) + 8
    if modern then
        A.Box(v, cx - 86, line, 172, 5, d.accent, 1)
    else
        A.Box(v, cx - 326, line, 302, 2, d.accent, .85)
        A.Box(v, cx + 24, line, 302, 2, d.accent, .85)
        A.Box(v, cx - 7, line - 6, 14, 14, d.accent, 1)
    end
    return line + 36
end

function A.Journal(v, d)
    Header(v, d)
    local bottom = 1056
    if d.gear then
        bottom = bottom - 68
        A.Gear(v, d, 1020, bottom, 68, 12)
        bottom = bottom - 26
    end
    if d.xp and d.progress then
        bottom = bottom - 12
        A.Box(v, 200, bottom, 1640, 12, A.White, .24)
        if d.progress > 0 then A.Box(v, 200, bottom, 1640 * d.progress, 12, d.accent, 1) end
        bottom = bottom - 16
    end
    bottom = StatLine(v, d, 2, bottom, 1688)
    local center = (144 + bottom) / 2
    local cx, width = 1020, 1800
    if d.actor then
        A.Actor(v, d, 282, center, math.min(688, bottom - 164), false)
        cx, width = 1220, 1392
    end
    local height = IdentityHeight(d)
    local y = center - (height + (d.zone and 196 or 0) + (d.note and 68 or 0)) / 2
    if d.zone then y = JournalTitle(v, d, cx, y, width) end
    Identity(v, d, cx - width / 2, y, width, "CENTER")
    A.Text(v, d.note, cx - width / 2, y + height + 14, width, 32, A.White, "CENTER")
end

local function CornerStats(v, d, x, y)
    for i = 1, #stats do
        local entry = stats[i]
        local value = d[entry[1]]
        if value then
            A.Stat(v, entry[2], value, x, y, 944, 30)
            y = y + 48
        end
    end
    return y
end

function A.Corner(v, d)
    local identity = IdentityHeight(d)
    local head = math.max(identity, d.actor and 164 or 0)
    local height = 120 + (head > 0 and head + 24 or 0) + (d.note and 60 or 0) + (d.gear and 66 or 0)
    for i = 1, #stats do
        if d[stats[i][1]] then height = height + 48 end
    end
    local x = (d.variant == 2 or d.variant == 4) and 960 or 56
    local y = (d.variant == 3 or d.variant == 4) and 72 or 1048 - height
    A.Box(v, x, y, 1024, height, A.Dark, .92)
    A.Box(v, x, y, 7, height, d.accent, 1)
    x, y = x + 40, y + 30
    A.Status(v, d, x, y, 560)
    A.Clock(v, d, x + 584, y, 360, 38, "RIGHT")
    y = y + 60
    if head > 0 then
        local offset = d.actor and 198 or 0
        if d.actor then A.Actor(v, d, x + 82, y + head / 2, 164, true) end
        Identity(v, d, x + offset, y + (head - identity) / 2, 944 - offset, "LEFT")
        y = y + head + 24
    end
    if d.note then
        A.Text(v, d.note, x, y, 944, 31, A.White)
        y = y + 60
    end
    y = CornerStats(v, d, x, y)
    A.Gear(v, d, x + 472, y + 24, 42, 5)
end
