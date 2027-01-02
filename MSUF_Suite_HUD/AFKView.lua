local _, P = ...
local NS, S = P.NS, P.Suite
-- One lazily populated surface per viewer, including Classic's optional rows.
-- Except for the two time labels, a visible scene is a snapshot.
local A = {
    White = { .97, .97, .95 }, Muted = { .74, .80, .84 }, Dark = { .018, .035, .054 },
}
NS.AFKView = A
local function Rule(c, suffix)
    local prefix = NS.AFKLayouts[c.layout or 1][1]
    local key = prefix .. suffix
    local value = c[key]
    if value == nil then return S.catalog.afkScreen.rules[key].default end
    return value
end

function A.Dim(c) return Rule(c, "Dim") / 100 end

local function Profession(id)
    if not S.Number(id) or id <= 0 then return end
    local name, _, rank = GetProfessionInfo(id)
    if S.PublicText(name) then return S.Number(rank) and (name .. " " .. rank) or name end
end

local function Professions()
    local first, second = GetProfessions()
    local a, b = Profession(first), Profession(second)
    if a and b then return a .. " / " .. b end
    return a or b
end

local function Class()
    local level = UnitLevel("player")
    local race = S.PublicText((UnitRace("player")))
    local class = S.PublicText((UnitClass("player")))
    local parts = {}
    if S.Number(level) and level > 0 then parts[1] = S.Text("LEVEL %d"):format(level) end
    if race then parts[#parts + 1] = race end
    if class then parts[#parts + 1] = class end
    return table.concat(parts, " · ")
end

local function Experience(d)
    if not (d.xp or d.rest) then return end
    local maximum = UnitXPMax("player")
    local current = d.xp and UnitXP("player")
    local rested = d.rest and GetXPExhaustion()
    d.xp, d.rest = nil, nil
    if not S.Number(maximum) or maximum <= 0 then return end
    if S.Number(current) and current >= 0 then
        d.progress = math.min(current / maximum, 1)
        d.xp = string.format("%.0f%%", d.progress * 100)
    end
    if S.Number(rested) and rested > 0 then d.rest = string.format("%.0f%%", rested * 100 / maximum) end
end

local function Snapshot(c, name)
    local classic = (c.layout or 1) == 1
    local d = { accent = { NS.RGB(Rule(c, "Accent")) }, variant = not classic and Rule(c, "Variant") }
    local mask = Rule(c, "Fields")
    for i, field in ipairs(NS.AFKFields) do
        if NS.AFKFieldOn(mask, i) then d[field[1]] = true end
    end
    if classic then
        -- The original scene owns these fields, including native form selection.
        d.actor, d.name, d.spec, d.zone, d.gear = nil, nil, nil, nil, nil
    end
    if d.actor then
        d.scale, d.x, d.y = Rule(c, "Scale") / 100, Rule(c, "X"), Rule(c, "Y")
    end
    if d.name then d.name = name or S.PublicText((UnitName("player"))) end
    if d.spec then d.spec = Class() end
    if d.guild then d.guild = S.PublicText((GetGuildInfo("player"))) end
    if d.zone then d.zone = S.PublicText(GetZoneText()) end
    if d.job then d.job = Professions() end
    if d.note then
        local message = Rule(c, "Message")
        if message == "" then message = S.Text("Be right back.") end
        d.note = message:gsub("|", "||"):gsub("%c", " ")
    end
    Experience(d)
    return d
end

local function Place(widget, parent, x, y, width, height)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    widget:SetSize(width, height)
    widget:Show()
end

function A.Font(v, label, size)
    S.SetStyledFont(label, v.fontPath, size, NS.HUDTextArgs(v.config))
end

local function TextColor(v, label, color)
    local hex = color == A.White and v.config.textColor or color == A.Muted and v.config.mutedColor
    label:SetTextColor(NS.AFKTextRGB(hex, color))
end

function A.RefreshText(v, config)
    v.config = config
    if not NS.AFKTextChanged(v, config) then return end
    v.fontPath = S.ResolveFont(config.font) or S.GlobalFontPath()
    for i = 1, v.lines do
        A.Font(v, v.labels[i], v.fonts[i])
        TextColor(v, v.labels[i], v.colors[i])
    end
    for i = v.lines + 1, #v.fonts do v.fonts[i] = nil end
end

function A.Text(v, text, x, y, width, size, color, align)
    if not text then return end
    v.lines = v.lines + 1
    local index = v.lines
    local label = v.labels[index]
    if not label then
        label = S.CreateFontString(v.frame, nil, "OVERLAY")
        label:SetWordWrap(false)
        v.labels[index] = label
    end
    color = color or A.White
    if color == v.previewAccent then v.tint[label] = true end
    if v.fonts[index] ~= size then
        A.Font(v, label, size)
        v.fonts[index] = size
    end
    v.colors[index] = color
    TextColor(v, label, color)
    label:SetJustifyH(align or "LEFT")
    label:SetText(text)
    Place(label, v.frame, x, y, width, math.ceil(size * 1.4))
    return label
end

function A.Box(v, x, y, width, height, color, alpha)
    v.blocks = v.blocks + 1
    local box = v.boxes[v.blocks]
    if not box then
        box = S.CreateTexture(v.frame, nil, "BACKGROUND")
        v.boxes[v.blocks] = box
    end
    box:SetColorTexture(color[1], color[2], color[3], alpha)
    if color == v.previewAccent then v.tint[box] = alpha end
    Place(box, v.frame, x, y, width, height)
end

-- A drag, scale slider or position reset can reuse the layout's fixed anchor.
function A.PositionActor(v, scale, x, y)
    local cx, cy, height = v.anchorX, v.anchorY, v.actorHeight * scale
    if v.portrait then
        Place(v.face, v.frame, cx - height / 2, cy - height / 2, height, height)
        return
    end
    local width = height * .65
    if x >= 0 then cx = math.min(2040 - width / 2, math.max(width / 2, x)) end
    if y >= 0 then cy = math.min(1120 - height / 2, math.max(height / 2, y)) end
    v.cx, v.cy = cx, cy
    Place(v.model, v.frame, cx - width / 2, cy - height / 2, width, height)
end

function A.Actor(v, d, cx, cy, height, portrait)
    if not d.actor then return end
    v.anchorX, v.anchorY, v.actorHeight = cx, cy, height
    if portrait then
        v.face = v.face or S.CreateTexture(v.frame, nil, "ARTWORK")
        SetPortraitTexture(v.face, "player")
        v.portrait = true
        return A.PositionActor(v, d.scale, d.x, d.y)
    end
    if not v.model then
        v.model = S.CreateFrame("PlayerModel", nil, v.frame)
        v.model:EnableMouse(false)
    end
    v.hasModel = true
    local model = v.model
    A.PositionActor(v, d.scale, d.x, d.y)
    if not v.loaded then
        model:SetUnit("player")
        model:SetPortraitZoom(0)
        model:SetRotation(0)
        v.loaded = true
    end
end

-- Read each occupied slot once on show. No links, quality, tooltips or
-- inventory events are needed by the icon-only layouts.
local function Equipment(v)
    local count = NS.AFKSlotCount()
    local used = 0
    for i = 1, count do
        if i ~= NS.AFK_AMMO_ROW or P.AFKUsesAmmo() then
            local texture = GetInventoryItemTexture("player", NS.AFKSlots[i])
            if S.Public(texture) and texture then
                used = used + 1
                local icon = v.icons[used]
                if not icon then
                    icon = S.PrepareIconTexture(S.CreateTexture(v.frame, nil, "ARTWORK"), true)
                    v.icons[used] = icon
                end
                icon:SetTexture(texture)
            end
        end
    end
    v.count = used
    return used
end

function A.Gear(v, d, cx, y, size, gap)
    if not d.gear then return end
    local count = Equipment(v)
    local start = cx - (count * (size + gap) - gap) / 2
    for i = 1, count do Place(v.icons[i], v.frame, start + (i - 1) * (size + gap), y, size, size) end
end

function A.Rails(v, d, left, right, cy, size, gap)
    if not d.gear then return end
    local count = Equipment(v)
    local half = math.floor(count / 2)
    for i = 1, count do
        local row, n = i <= half and i or i - half, i <= half and half or count - half
        local y = cy - n * (size + gap) / 2 + gap / 2 + (row - 1) * (size + gap)
        Place(v.icons[i], v.frame, i <= half and left or right, y, size, size)
    end
end

function A.Status(v, d, x, y, width)
    A.Text(v, S.BlizzardText("AFK", "AFK"), x, y, 108, 38, d.accent)
    if d.timer then v.timer = A.Text(v, "00:00", x + 120, y, width - 120, 38) end
end

function A.Clock(v, d, x, y, width, size, align)
    if not d.clock then return end
    local now = time()
    v.minute = math.floor(now / 60)
    v.clock = A.Text(v, date("%H:%M", now), x, y, width, size, A.White, align)
end

function A.Stat(v, title, value, x, y, width, size)
    if not value then return end
    local split = math.floor(width * (title == "Professions" and .32 or .46))
    A.Text(v, S.Text(title), x, y, split, size, A.Muted)
    A.Text(v, value, x + split, y, width - split, size, A.White, "RIGHT")
    if title == "Zone" then v.zoneIndex = v.lines end
end

local function Stop(v)
    if v.handle then v.handle:Cancel() end
    v.handle, v.timer, v.clock, v.minute = nil, nil, nil, nil
end

function A.RefreshClock(v)
    local now = time()
    local minute = math.floor(now / 60)
    if minute ~= v.minute then
        v.clock:SetText(date("%H:%M", now))
        v.minute = minute
    end
    return 60 - now % 60
end

-- Reuse one timer for the elapsed label. Clock-only views wake on minute
-- boundaries, including after a long frame or a system time adjustment.
local function Tick(v)
    if not v.handle then return end
    if NS.InCombat() or not v.frame:IsVisible() then Stop(v) return end
    if v.timer then
        local seconds = math.floor(GetTime() - v.since)
        v.timer:SetFormattedText("%02d:%02d", math.floor(seconds / 60), seconds % 60)
    end
    if v.clock then
        local delay = A.RefreshClock(v)
        if not v.timer then v.handle = C_Timer.NewTimer(delay, v.tick) end
    end
end

local function ReleaseModel(v)
    if v.loaded then
        v.model:Hide()
        v.model:ClearModel()
        v.loaded = nil
    end
end

function A.Hide(v)
    Stop(v)
    ReleaseModel(v)
    v.since = nil
    v.frame:Hide()
end

function A.Create(parent)
    local frame = S.CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(parent)
    frame:Hide()
    local v = { frame = frame, labels = {}, fonts = {}, colors = {}, icons = {}, boxes = {} }
    v.tick = function() Tick(v) end
    return v
end

local function Trim(list, used)
    for i = used + 1, #list do list[i]:Hide() end
end

local painters = { "Classic", "Sheet", "Panorama", "Watch", "Armory", "Journal", "Corner" }
function A.Paint(v, config, name, preview)
    if NS.InCombat() then A.Hide(v) return end
    Stop(v)
    v.lines, v.blocks, v.count = 0, 0, 0
    A.RefreshText(v, config)
    v.zoneIndex, v.journalWidth = nil, nil
    v.portrait, v.hasModel = false, false
    v.frame:Show()
    local data = Snapshot(config, name)
    if preview then
        v.tint = v.tint or {}
        for region in pairs(v.tint) do v.tint[region] = nil end
        v.previewAccent = data.accent
    end
    A[painters[config.layout or 1]](v, data)
    v.previewAccent = nil
    Trim(v.labels, v.lines)
    Trim(v.boxes, v.blocks)
    Trim(v.icons, v.count)
    if v.face and not v.portrait then v.face:Hide() end
    if not v.hasModel then ReleaseModel(v) end
    if not preview and v.timer then
        v.since = GetTime()
        v.handle = C_Timer.NewTicker(1, v.tick)
    elseif not preview and v.clock then
        v.handle = C_Timer.NewTimer(A.RefreshClock(v), v.tick)
    end
end
