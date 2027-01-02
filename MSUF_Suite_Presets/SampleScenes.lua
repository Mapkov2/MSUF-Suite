local _, Suite = ...
-- This file lives with the load-on-demand preset data. Everything is drawn on
-- anonymous preview children. No unit queries, module activation or live actions.
local Samples = {}
Suite.InstallerSamples = Samples
local Art = {}
Art.__index = Art
local min, max = math.min, math.max
local Text = Suite.Text
local light, muted, accent, good, gold = "eef5ff", "9eaec3", "70bdfa", "78d5a5", "ffd17a"
local dark, track = "10151e", "273345"
local icons = { 135932, 136048, 135812, 135940, 136116, 135736, 135907, 136075, 135826, 135981 }
local goods = { 132870, "Interface\\Icons\\INV_Chest_Plate06", 134414, 134829, 133784, 132925, 134937, 134708, 133999, 134071, 133731, 132624 }
local marker = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local points = Suite.AnchorPoints

function Samples.Canvas(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(parent)
    return setmetatable({ frame = frame, shapes = {}, lines = {}, n = 0, m = 0 }, Art)
end

function Art:Reset()
    for i = 1, self.n do self.shapes[i]:Hide() end
    for i = 1, self.m do self.lines[i]:Hide() end
    self.n, self.m = 0, 0
end

function Art:Origin(x, y, scale)
    self.x, self.y, self.scale = x, y, scale or 1
end

local function Place(self, region, x, y, w, h)
    local s = self.scale
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", self.frame, "TOPLEFT", self.x + x * s, -self.y - y * s)
    region:SetSize(max(1, w * s), max(1, h * s))
    region:Show()
end

function Art:Rect(x, y, w, h, color, alpha, texture)
    self.n = self.n + 1
    local r = self.shapes[self.n]
    if not r then
        r = self.frame:CreateTexture(nil, "ARTWORK")
        self.shapes[self.n] = r
    end
    Place(self, r, x, y, w, h)
    r:SetTexCoord(0, 1, 0, 1)
    if texture then
        r:SetTexture(texture)
        r:SetVertexColor(Suite.RGB(color or "ffffff"))
        r:SetAlpha(alpha or 1)
    else
        local red, green, blue = Suite.RGB(color)
        r:SetVertexColor(1, 1, 1)
        r:SetAlpha(1)
        r:SetColorTexture(red, green, blue, alpha or 1)
    end
    return r
end

function Art:Line(x, y, w, h, text, color, size, align)
    self.m = self.m + 1
    local r = self.lines[self.m]
    if not r then
        r = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r:SetWordWrap(false)
        r:SetShadowColor(0, 0, 0, 1)
        r:SetShadowOffset(1, -1)
        self.lines[self.m] = r
    end
    Place(self, r, x, y, w, h)
    local path = r:GetFont()
    if path then r:SetFont(path, max(6, (size or 13) * self.scale), "OUTLINE") end
    r:SetJustifyH(align or "LEFT")
    r:SetJustifyV("MIDDLE")
    r:SetTextColor(Suite.RGB(color or light))
    r:SetText(text)
    return r
end

function Art:Icon(x, y, size, texture, border)
    self:Rect(x, y, size, size, border or track)
    self:Rect(x + 1, y + 1, size - 2, size - 2, nil, 1, texture):SetTexCoord(.07, .93, .07, .93)
end

function Art:Bar(x, y, w, h, ratio, color, bg)
    self:Rect(x, y, w, h, bg or track, .95)
    if ratio > 0 then return self:Rect(x, y, w * min(1, ratio), h, color) end
end

function Art:Strip(x, y, count, size, gap, textures, step, border)
    for i = 1, count do
        self:Icon(x + (size + gap) * (i - 1), y, size, textures[1 + (i - 1 + step) % #textures], border)
    end
end

-- Keep the bars and labels from the initial paint. While the fitting room
-- is open only their values change, never their anchors, fonts or artwork.
function Art:Cast(fill, time, width, duration, remaining)
    if not self.casts then return end
    self.count = self.count + 1
    local entry = self.casts[self.count] or {}
    self.casts[self.count] = entry
    entry.fill, entry.time, entry.width = fill, time, width * self.scale
    entry.duration, entry.remaining = duration, remaining
end

function Art:Advance(elapsed)
    for i = 1, self.count do
        local c = self.casts[i]
        local remaining = (c.remaining - elapsed) % c.duration
        c.fill:SetWidth(max(1, c.width * (1 - remaining / c.duration)))
        if c.time then c.time:SetFormattedText("%.1f", remaining) end
    end
    local second = math.floor(elapsed)
    if self.lockout and self.second ~= second then
        self.second = second
        local left = 268 - second % 268
        self.lockout:SetFormattedText("%d:%02d", math.floor(left / 60), left % 60)
    end
end

local function Plate(a, c, step, boss)
    local style = Suite.NameplateStyle
    local native = max(0, (c.nativeStyle or 2) - 2)
    local scale = style.PlateScaleData(c.enemyLook ~= 2 and c.enemyPlateSize or 1, native == 6)
    local w, h, ch = style.BarDimensions(2, c.nativeStyle, scale and scale[1] or 1, scale and scale[2] or 1, native)
    w, h = max(30, w + (c.enemyHealthWidthDelta or 0)), max(3, h + (c.enemyHealthHeightDelta or 0))
    local x, y = -w / 2 + (c.enemyHealthOffsetX or 0), -(c.enemyHealthOffsetY or 0)
    -- Only the fictional NPC is free to move. Keep its health and cast
    -- clear of the preset's boss stack and its inward-facing auras.
    if boss and boss.x + boss.width > a.x + x * a.scale and a.y + (h + ch) * a.scale >= boss.y then
        local wing = boss.x > a.x and boss.width / 2 or 0
        local right = boss.x - wing - 6
        a.x = max((ch + 2 - x) * a.scale, min(a.x, right - (x + w) * a.scale))
    end
    local fill = c.enemyRoleColors and c.enemyCasterEnabled and c.enemyCasterColor
        or c.enemyBaseFillEnabled and c.enemyBaseFillColor or "b84d43"
    if c.enemyNameVisible ~= false then
        a:Line(x + (c.enemyNameOffsetX or 0), y - 20 - (c.enemyNameOffsetY or 0), w, 20, "Velyra",
            c.enemyNameColorEnabled and c.enemyNameColor or light, c.enemyNameSize, "CENTER")
    end
    a:Rect(x - 1, y - 1, w + 2, h + 2, "050709")
    a:Bar(x, y, w, h, step == 1 and .39 or .76, fill, "1c222b")
    if c.enemyHealthTextVisible ~= false then
        a:Line(x + 3, y, w - 6, h, step == 1 and "39%" or "76%", light, c.enemyHealthTextSize, "RIGHT")
    end
    if c.enemyCastEnabled ~= 3 and c.enemyNpcCastVisibility ~= 3 then
        local cw = style.CastWidth(w, w, c.enemyCastWidthMode, c.enemyCastManualWidth, c.enemyCastWidthDelta)
        ch = c.enemyCastHeight and c.enemyCastHeight > 0 and c.enemyCastHeight or ch
        local cx, cy = (w - cw) / 2 + x + (c.enemyCastOffsetX or 0), y + h + 2 - (c.enemyCastOffsetY or 0)
        local fill = a:Bar(cx, cy, cw, ch, step == 1 and .87 or .47, c.enemyCastHealthInterruptible or accent)
        local time
        if c.enemyCastSpellIcon ~= false then a:Icon(cx - ch - 1, cy, ch, icons[3]) end
        if c.enemyCastTextEnabled ~= false and c.enemyCastSpellName ~= false then
            a:Line(cx + 4, cy, cw - 32, ch, "Inferno", light, c.enemyCastSize)
        end
        if c.enemyCastTimeEnabled ~= false then
            time = a:Line(cx, cy, cw - 4, ch, step == 1 and "0.3" or "1.2", light, c.enemyCastSize, "RIGHT")
        end
        a:Cast(fill, time, cw, 2.25, 1.2)
    end
end

-- Extra persistent samples use the same screen anchors as the module options.
-- A preview at a smaller resolution must still leave the sample within reach.
local function Anchor(a, scene, c, w, h, point, x, y, scale)
    local k = min((scale or c.scale or 100) / 100, scene.width / w, scene.height / h)
    local p = points[point or c.point] or "CENTER"
    local left, top = scene.width - w * k, scene.height - h * k
    local u = p:find("LEFT") and 0 or p:find("RIGHT") and 1 or .5
    local v = p:find("TOP") and 0 or p:find("BOTTOM") and 1 or .5
    a:Origin(max(0, min(left, u * left + (x or c.x or 0) * k)),
        max(0, min(top, v * top - (y or c.y or 0) * k)), k)
end

local function Bloodlust(a, c, step)
    local w, h = c.width or 172, c.height or 42
    local ready = step == 1 and not c.onlyWhenLocked
    a:Rect(0, 0, w, h, dark, .93)
    a:Icon(4, 4, h - 8, 136012)
    a:Line(h + 4, 1, w - h - 6, h / 2, Text(Suite.SuiteCatalog.groupBloodlust.title), light, 11)
    local time = a:Line(h + 4, h / 2, w - h - 6, h / 2, ready and Text("Ready") or "4:28", ready and good or gold)
    if a.casts then a.lockout = time end
end

local stats = {
    { "showCrit", "CRIT", "Crit", 27 }, { "showHaste", "HASTE", "Haste", 18 },
    { "showMastery", "MASTERY", "Mastery", 35 }, { "showVersatility", "VERS", "Versatility", 8 },
    { "showLeech", "LEECH", "Leech", 4, "leechColor" }, { "showAvoidance", "AVOID", "Avoidance", 3, "avoidanceColor" },
    { "showSpeed", "SPD", "Speed", 6, "speedColor" },
}
local function Stats(a, c, step)
    local height, count = c.valueFormat == 3 and 58 or 42, 0
    for _, field in ipairs(stats) do if c[field[1]] then count = count + 1 end end
    if count == 0 then return end
    local x, width = 0, c.width / count
    a:Rect(0, 0, c.width, height, c.backgroundColor, c.opacity / 100)
    for _, field in ipairs(stats) do
        if c[field[1]] then
            local value = field[4] + (step or 0)
            local pct, rating = value .. ".0%", tostring(value * 38)
            a:Line(x, 2, width, 16, Text(field[c.labelStyle == 2 and 3 or 2]), muted, max(8, c.fontSize - 2), "CENTER")
            a:Line(x, 18, width, 20, c.valueFormat == 2 and rating or pct, c[field[5]] or c.accentColor, c.fontSize, "CENTER")
            if c.valueFormat == 3 then a:Line(x, 36, width, 18, rating, c.accentColor, c.fontSize, "CENTER") end
            x = x + width
        end
    end
end

local function Casts(a, c, step)
    local h, w = c.rowHeight, c.width
    for i = 1, min(3, c.listSize) do
        local y = (i - 1) * (h + 2)
        a:Icon(0, y, h, icons[i])
        local fill = a:Bar(h, y, w - h, h, .8 - i * .16 + step * .2, i == 1 and c.priorityColor or c.castColor)
        a:Line(h + 6, y, w - h - 40, h, ({"Inferno", "Nova", "Arcana"})[i], light, c.fontSize)
        local time = a:Line(0, y, w - 8, h, ("%.1f"):format(i * .6 + .8 - step * .6), light, c.fontSize, "RIGHT")
        a:Cast(fill, time, w - h, 3.8, i * .6 + .8)
    end
end

local function Rep(a, step)
    a:Bar(0, 0, 320, 20, step == 1 and .75 or .64, "407e68")
    a:Line(7, 0, 236, 20, "Kirin Tor")
    a:Line(240, 0, 73, 20, step == 1 and "75%" or "64%", light, 12, "RIGHT")
end

local function Range(a, c, step)
    local value = (c.format or "{range} {unit}"):gsub("{range}", step == 1 and "8-15" or "20-25"):gsub("{unit}", "yd")
    a:Line(0, 0, c.width, c.fontSize + 8, value, c.color, c.fontSize, ({"LEFT","CENTER","RIGHT"})[c.align])
end

function Samples.HUD(a, scene, enabled)
    a:Reset()
    a.count, a.lockout, a.second = 0, nil, nil
    local c = enabled.nameplates
    if c and c.enemyNpcWorldVisible ~= false then
        a:Origin(scene.width * .5, scene.height * .32, (c.enemyNpcScale or 100) / 100)
        Plate(a, c, 0, scene.boss)
    end
    c = enabled.groupBloodlust
    if c then
        Anchor(a, scene, c, c.width, c.height)
        Bloodlust(a, c, 0)
    end
    c = enabled.combatStatsHUD
    if c then
        Anchor(a, scene, c, c.width, c.valueFormat == 3 and 58 or 42)
        Stats(a, c)
    end
    c = enabled.enemyCastStack
    if c then
        Anchor(a, scene, c, c.width, (c.rowHeight + 2) * min(c.listSize, 3))
        Casts(a, c, 0)
    end
    c = enabled.reputationBar
    if c and c.factionID > 0 then
        Anchor(a, scene, c, 320, 20, 8)
        Rep(a, 0)
    end
    c = enabled.targetDistance
    if c then
        local t = c.attachTarget and scene.target
        if t then
            a:Origin(t.x + t.width / 2 - c.width * c.scale / 200 + c.attachX, t.y + t.height - c.attachY, c.scale / 100)
        else Anchor(a, scene, c, c.width, c.fontSize + 8) end
        Range(a, c, 0)
    end
    c = enabled.playerAuras or enabled.playerAuraSkins
    if c and not scene.playerAuras then
        local size = c.iconWidth or 26
        local right = scene.minimap and scene.minimap.x or scene.width - 180
        a:Origin(max(0, right - 5 * (size + 3) - 16), 24)
        a:Strip(0, 0, 5, size, c.spacing or 3, icons, 1, c.borderColor)
    end
    c = enabled.actionTracker
    if c and not scene.actions then
        local size = c.rowHeight or 26
        Anchor(a, scene, c, size * 4 + 6, size)
        a:Strip(0, 0, 4, size, 2, icons, 0, c.borderColor)
    end
    c = enabled.groupRaidShortcuts
    if c and c.showPanel and not scene.raidControl then
        Anchor(a, scene, c, 100, 26, c.panelPoint, c.panelX, c.panelY, c.panelScale)
        for i = 1, 4 do a:Icon((i - 1) * 25, 0, 24, marker .. i) end
    end
end

-- Full-screen examples are interaction states, not snapshots of the player's
-- character. A second click alternates the illustrated event or result.
local draw = {}
local function Group(ids, painter)
    for id in ids:gmatch("%S+") do draw[id] = painter end
end

function Samples.Example(a, id, c, step, enabled)
    a:Origin(0, 0)
    draw[id](a, c, step, id, enabled)
end

function draw.nameplates(a, c, step)
    a:Origin(302, 70, min(1.7, (c.enemyNpcScale or 100) / 80))
    Plate(a, c, step)
end
function draw.groupBloodlust(a, c, step)
    a:Origin((604 - c.width) / 2, 60)
    Bloodlust(a, c, step)
end
function draw.targetDistance(a, c, step)
    a:Origin(152, 37)
    a:Bar(0, 0, 300, 32, step == 1 and .39 or .76, "a4464b")
    a:Line(10, 0, 210, 32, "Velyra", light, 14)
    a:Origin(302 - c.width / 2, 74)
    Range(a, c, step)
end
function draw.combatStatsHUD(a, c, step)
    local scale = min(1, 580 / c.width)
    a:Origin(302 - c.width * scale / 2, 60, scale)
    Stats(a, c, step)
    if a.n == 0 then Samples.Notice(a, "combatStatsHUD", "Hidden") end
end
function draw.enemyCastStack(a, c, step)
    a:Origin(302 - c.width / 2, 18)
    Casts(a, c, step)
end
function draw.reputationBar(a, c, step)
    a:Origin(142, 79)
    Rep(a, step)
end

-- A setting named like a color can be empty (it inherits) or a choice.
local function Hex(value, fallback)
    return type(value) == "string" and #value == 6 and value or fallback
end

local function Card(a, x, y, w, h, color, bg, alpha)
    a:Rect(x, y, w, h, bg or dark, alpha or .96)
    a:Rect(x, y, 3, h, color or accent)
end

function draw.chamberControls(a, c, step)
    Card(a, 145, 22, 314, 132, accent)
    a:Line(155, 28, 294, 26, Text(Suite.SuiteCatalog.chamberControls.title), gold, 15, "CENTER")
    a:Icon(163, 63, 42, icons[step + 1])
    a:Line(218, 61, 216, 22, "Velyra", light)
    a:Bar(218, 86, 220, 14, step == 1 and .4 or 1, accent)
    a:Line(162, 108, 274, 30, step == 1 and "01:12" or Text("Ready"), light, 14, "CENTER")
end

function draw.bags(a, c, step)
    local columns = min(20, max(8, c.inventoryColumns or 12))
    local size = min(34, math.floor(570 / columns) - 3)
    local w = columns * (size + 3) + 22
    a:Origin(302 - w / 2, 8)
    Card(a, 0, 0, w, 162, c.accentColor, c.backgroundColor, (c.backgroundOpacity or 96) / 100)
    a:Line(12, 4, w - 24, 26, "Arden   /   " .. (step == 1 and "36" or "38") .. " / 120", light)
    a:Line(12, 4, w - 24, 26, "12 480 g", gold, 13, "RIGHT")
    for row = 0, 2 do
        local y = 36 + (size + 5) * row
        if c.listView then
            a:Icon(12, y, size, goods[1 + row + step])
            a:Line(56, y, w - 72, size, ({"Arcanite", "Onyx", "Titanium"})[row + 1], accent)
        else
            a:Strip(12, y, columns, size, 3, goods, row * 4 + step, row == 0 and "9c62c6" or nil)
            if c.showItemLevel and row == 0 then
                a:Line(12 + (1 - step) * (size + 3), y, size, 14, "272", gold, 10, "CENTER")
            end
        end
    end
end

Group("characterPanel characterExtras characterUpgradeWindow", function(a, c, step, id)
    Card(a, 116, 3, 372, 172, Hex(c.headerClassColor, gold))
    a:Line(175, 9, 254, 24, "Arden   ·   " .. (step == 0 and 272 or 276), gold, 16, "CENTER")
    for i = 0, 3 do
        a:Icon(129, 10 + i * 40, 35, goods[i + 1], "9561cc")
        a:Icon(441, 10 + i * 40, 35, goods[i + 6], "599cd1")
    end
    a:Rect(249, 30, 106, 106, nil, 1, "Interface\\CharacterFrame\\TemporaryPortrait-Male-Human")
    if id == "characterUpgradeWindow" then
        a:Icon(494, 59, 52, goods[1], good)
        a:Line(492, 115, 64, 18, "+ 4", good, 14, "CENTER")
    end
    a:Line(169, 135, 266, 28, id == "characterExtras" and "92%    3 / 4    PvP 285" or "2 804    1 705    1 286",
        light, c.summaryFontSize or 13, "CENTER")
end)

Group("actionbars actionTracker playerAuras playerAuraSkins buffReminders cooldownManager procAlerts groupRaidShortcuts keyAudit", function(a, c, step, id)
    local count = ({actionbars = 12, actionTracker = 5, playerAuras = 7, playerAuraSkins = 6, buffReminders = 4,
        cooldownManager = 8, procAlerts = 2, groupRaidShortcuts = 8, keyAudit = 10})[id]
    local size = min(48, c.iconWidth or c.ess_size or c.rowHeight or 40)
    local gap = min(8, c.spacing or c.ess_spacing or 3)
    a:Origin((604 - (size + gap) * count) / 2, 64)
    for i = 1, count do
        local x = (size + gap) * (i - 1)
        local texture = id == "groupRaidShortcuts" and (marker .. i) or icons[1 + (i + step - 1) % #icons]
        local key = id == "actionbars" or id == "keyAudit"
        local empty = id == "keyAudit" and (i == 3 or i == 7)
        a:Icon(x, 0, size, texture, empty and "f07063" or id == "procAlerts" and gold or c.borderColor)
        if key then a:Line(x, 0, size - 2, 14, empty and "!" or tostring(i % 10), empty and gold or light, 12, "RIGHT")
        elseif id ~= "groupRaidShortcuts" then
            a:Line(x, size + 2, size, 16, tostring(i * 3 - step) .. "s", muted, 11, "CENTER")
        end
    end
end)

function draw.damageMeter(a, c, step)
    local names, colors = { "Arden", "Nami", "Sorrel", "Lio" }, { "60b4e6", "fb9595", "f7c056", "84d895" }
    for i, name in ipairs(names) do
        local y = 10 + (i - 1) * 40
        local amount = 98 - (i - 1) * (13 - step * 3)
        a:Bar(129, y, 346, 34, amount / 100, c.classColors == false and c.barColor or colors[i], c.bgColor)
        a:Line(136, y, 194, 34, i .. ".   " .. name)
        a:Line(314, y, 151, 34, amount .. " 234", light, 14, "RIGHT")
    end
end

function draw.dataTexts(a, c, step)
    Card(a, 54, 65, 496, 40, c.bar1BackgroundColor)
    a:Line(64, 67, 476, 36, "12 480 g      96%      38 / 120      " .. (step == 1 and "72 FPS     21 ms" or "60 FPS     28 ms"),
        light, c.bar1FontSize or 14, "CENTER")
end

function draw.xpBar(a, c, step)
    local h = max(18, min(44, c.height or 22))
    a:Bar(92, 75, 420, h, .82, c.customRested or "514164", c.customPanel)
    a:Rect(92, 75, step == 1 and 327 or 260, h, c.customFill or "8d6ac3")
    a:Line(92, 75, 420, h, step == 1 and "78%" or "62%", c.customText, c.xpTextSize, "CENTER")
end

function draw.skyriding(a, c, step)
    local w = min(480, c.width)
    local x = 302 - w / 2
    if c.showSpeed then
        a:Line(x, 24, w, 30, step == 1 and "1020%" or "760%", c.textColor, 18, "CENTER")
        a:Bar(x, 57, w, c.barHeight, (760 + step * 260) / c.speedMax, c.accentColor)
    end
    if c.showVigor then
        for i = 0, 5 do a:Rect(x + i * w / 6, 79, w / 6 - 4, 15, i < 4 - step and c.thrillColor or track) end
    end
    if c.showSecondWind then a:Strip(235, 113, 3, 26, 4, icons, step) end
    if c.showWhirlingSurge then a:Icon(338, 113, 26, icons[7], c.accentColor) end
end

function Samples.Notice(a, id, message)
    a:Origin(0, 0)
    a:Icon(88, 59, 56, id == "lootToastFilter" and 132344 or 132242)
    a:Line(166, 58, 416, 58, Text(message), "ebbe81", 17)
end

function draw.lootToastFilter(a)
    -- Only the loot module can decide whether an item matches a list or goal.
    Samples.Notice(a, "lootToastFilter", "Not available on this client.")
end

function draw.flightTimer(a, c, step)
    if c.hideDisplay then return Samples.Notice(a, "flightTimer", "Hidden") end
    local w = min(c.width, 530)
    a:Origin(302 - w / 2, 48)
    a:Line(0, 0, w, 28, "Ratchet   >   Orgrimmar", light, c.fontSize)
    a:Line(0, 0, w, 28, step == 1 and "0:42" or "1:42", gold, c.fontSize, "RIGHT")
    if c.showStops then a:Line(0, 26, w, 24, "Crossroads", muted) end
    a:Bar(0, 56, w, c.barHeight, step == 1 and .8 or .47, c.barColor)
end

function draw.floatingCombatText(a, c, step)
    local offset = step * 22
    a:Icon(273, 65, 58, icons[4])
    if c.showHits ~= false then a:Line(108, 48 - offset, 155, 50, "−12 480", c.hitColor, c.fontSize, "RIGHT") end
    if c.showHealing ~= false then a:Line(345, 82 - offset, 167, 50, "+3 920", c.gainColor, c.fontSize) end
end

Group("cursorEffects glimmer", function(a, c, step, id)
    local x, size = 252 + step * 100, c.size
    local texture = id == "glimmer" and goods[4] or "Interface\\CURSOR\\Point"
    a:Icon(x - 15, 73, 30, texture)
    for i = 1, 36 do
        local angle = math.pi * i / 18
        a:Rect(x + math.cos(angle) * size / 2, 88 + math.sin(angle) * size / 2, 3, 3, c.color, .93)
    end
end)

Group("objectives questProgress currencyGoals preyHelper planningTools", function(a, c, step, id)
    local currency = id == "currencyGoals"
    local title = currency and "Valor" or id == "planningTools" and "Mythic+" or id == "preyHelper" and "Velyra" or "Dalaran"
    local w, x = min(c.width or 364, 490), 302 - min(c.width or 364, 490) / 2
    local color = step == 1 and c.completeColor or c.progressColor
    Card(a, x, 34, w, 108, color or gold, c.backgroundColor, (c.backgroundOpacity or 95) / 100)
    a:Icon(x + 14, 54, 49, currency and goods[3] or icons[6])
    if c.showQuestTitle ~= false then a:Line(x + 77, 48, w - 86, 28, title, c.questTitleColor or gold, 15) end
    if c.showCount ~= false then
        a:Line(x + 77, 78, w - 86, 26, (step == 1 and "8" or "5") .. " / 8", light, c.countSize or 14)
    end
    if c.showBar ~= false then a:Bar(x + 14, 118, w - 28, c.barHeight or 6, step == 1 and 1 or .625, color or good, c.barTrackColor) end
end)

Group("minimap navigationHUD foreverWorldMap foreverPartyMap foreverFlightPoints waypointLists waypoints dungeonPortals mapLandingShortcuts worldQuestTab",
function(a, c, step, id)
    local compact = id == "minimap"
    local w = compact and 168 or 328
    a:Origin(302 - w / 2, 5)
    a:Rect(0, 0, w, 168, "334c43")
    a:Rect(1, 1, w - 2, 166, nil, .85, "Interface\\WorldMap\\Azeroth\\Azeroth5")
    local amount = id == "foreverPartyMap" and 5 or id == "foreverFlightPoints" and 7 or 3
    for i = 1, amount do
        local x, y = 12 + (i * 43 + step * 33) % (w - 40), 30 + (i * 27) % 99
        if id == "foreverPartyMap" then a:Rect(x, y, 9, 9, i == 1 and gold or "6dd7ff")
        elseif id == "foreverFlightPoints" then a:Icon(x, y, 17, 132182, i % 2 == 0 and good or muted)
        else a:Rect(x, y, 18, 18, nil, 1, marker .. (i + 2)) end
    end
    if id == "dungeonPortals" or id == "mapLandingShortcuts" or id == "worldQuestTab" then
        for i = 1, 3 do a:Icon(w + 9, 6 + 45 * (i - 1), 40, icons[i + step]) end
    end
    local info = id == "foreverWorldMap" and "45 - 50" or id == "navigationHUD" and "W     NW     N     NE     E"
        or id == "waypoints" and "/way 42  17" or id == "waypointLists" and "1  >  2  >  3" or "Azeroth"
    a:Rect(0, 138, w, 30, dark, .87)
    a:Line(3, 138, w - 6, 30, info, c.accentColor or gold, 13, "CENTER")
end)

Group("chat chatComfort chatMessenger chatProfileLinks keywordAlerts guildChatPrivacy groupDeathAlert mythicKeyShare bnetToast", function(a, c, step, id)
    local prefix = id == "chatMessenger" and "Nami    |    Lio" or id == "bnetToast" and "Battle.net" or "Arden    /    Nami    /    Lio"
    Card(a, 95, 14, 414, 148, c.accentColor)
    a:Line(113, 24, 382, 22, prefix, light, 14)
    a:Line(113, 54, 382, 22, "[Nami]    +12   /   4/5", "df9cfa")
    local msg = id == "groupDeathAlert" and "[Lio]    0%    −38 512" or id == "mythicKeyShare" and "/keys    +12   |   +9"
        or id == "chatProfileLinks" and (c.raiderIO and "Raider.IO   /   Arden" or "Warcraft Logs   /   Arden")
        or id == "keywordAlerts" and "[Arden]    |cffffc959Mythic+|r    +12" or "[Arden]    2 857   /   +12"
    a:Line(113, 80, 382, 24, msg, id == "groupDeathAlert" and "ff806e" or good)
    a:Rect(111, 115, 380, 30, track)
    a:Line(121, 115, 354, 30, step == 1 and "/w Nami   +" or "/p   +", light)
    if id == "guildChatPrivacy" and step == 0 then
        -- Text is an overlay layer, so clear the masked sample lines too.
        a.lines[2]:Hide()
        a.lines[3]:Hide()
        a:Rect(110, 50, 381, 56, "080a0f")
        a:Icon(286, 61, 32, 132314)
    end
end)

Group("groupFinderApplicantSort groupFinderDoubleClick groupFinderExitReminder groupFinderLocations groupFinderTools mythicAutoQueue", function(a, c, step, id)
    local scores = { 2840, 2573, 2350 }
    for i, name in ipairs({ "Nami", "Sorrel", "Arden" }) do
        local y = 10 + (i - 1) * 55
        Card(a, 88, y, 428, 47, i == 1 + step and good or track)
        a:Icon(97, y + 6, 35, icons[i + 2])
        local rank = id == "groupFinderApplicantSort" and step == 0 and 4 - i or i
        a:Line(145, y, 148, 47, name .. "    +" .. (16 - rank * 2), light)
        a:Line(279, y, 146, 47, id == "groupFinderLocations" and ({"Dalaran","Orgrimmar","Ratchet"})[i] or scores[rank], accent)
        a:Line(416, y, 80, 47, id == "groupFinderExitReminder" and ("0:0" .. (9 - i)) or i == 1 + step and "5 / 5" or "4 / 5",
            i == 1 + step and good or gold, 14, "RIGHT")
    end
end)

local details = {
    auctionPriceTooltip = { "12 g  40 s", "8 g  20 s", "−4 g  20 s" },
    gatheringTooltips = { "Silverleaf", "115 / 150", "125 / 150" },
    professionHints = { "Alchemy", "145 / 150", "Arathi   /   150" },
    itemCounts = { "Arcanite", "Arden     14", "Nami       6" },
    tooltipIDs = { "Nova", "ID   122", "ID   116" },
    tooltipSpellCopy = { "Nova", "/msufcopyspell", "122" },
    tooltipMPlusScore = { "Arden", "Mythic+     2 840", "Mythic+     2 875" },
    tooltipClassColors = { "Arden", "80    /    272", "Nami     80    /    275" },
    tooltipAppearance = { "Arden", "80    /    272", "Silvermoon" },
    tooltipDetails = { "Nami", "80    /    275", "ID   122" },
    tooltipVisibility = { "Arden", "80    /    272", "Silvermoon" },
}
for key in pairs(details) do
    draw[key] = function(a, c, step, id)
        local d = details[id]
        local x = 138 + step * 44
        a:Icon(x - 54, 109, 44, id == "itemCounts" and goods[1] or icons[1])
        if id == "tooltipVisibility" and step == 1 then return end
        Card(a, x, 20, 294, 134, Hex(c.borderColor, accent), c.backgroundColor)
        a:Line(x + 18, 30, 260, 28, d[1], id == "tooltipClassColors" and "3fc7eb" or gold, 17)
        a:Line(x + 18, 65, 260, 28, d[2], light, 14)
        a:Line(x + 18, 108, 260, 28, d[3], good, 14)
    end
end

-- Two concrete states for actions that would otherwise alter inventory,
-- queue a request or send a message. The sample never binds a game action.
local lists = {
    bankTransfer = { 1, "Arden    x 14", "14   >   12", "2   >   4" },
    cheapestItem = { 4, "1 s  22 c", "2 s  40 c", "5 s  34 c" },
    craftShopping = { 5, "2 / 8", "4 / 5", "0 / 3" },
    inventoryArchive = { 2, "Arden    12", "Nami    6", "Lio    8" },
    inventoryProtection = { 6, "Arden    272", "Arden    269", "Arden    270" },
    loot = { 4, "12:04     +4", "12:05     +2", "12:06     +1" },
    lootContainers = { 1, "x 3", "x 2", "x 1" },
    lootVendorRules = { 1, "ID  2589     8 s", "ID  2592     12 s", "ID  4306     16 s" },
    lootWindow = { 4, "x 3", "x 4", "x 12" },
    macroBuilder = { 2, "/use 5512", "/use 171267", "/use 212265" },
    mailReceipts = { 8, "12:05    Nami    240 g", "12:09    Arden    x 4", "12:17    Lio    28 g" },
    mailRecipients = { 1, "Nami", "Arden", "Lio" },
    mailTemplates = { 3, "Nami      12   x", "Arden     10   x", "Lio           8   x" },
    merchantLevel = { 6, "272      83 g", "265      61 g", "246      45 g" },
    merchantList = { 7, "39 g  20 s", "28 g  32 s", "16 g  05 s" },
    merchantQuestNeeds = { 3, "3 / 8", "2 / 3", "4 / 4" },
    notificationHistory = { 1, "12:12     +1    (3x)", "12:14     5 / 8", "12:16     8 / 8" },
    questRewardValue = { 6, "5 g  33 s", "24 g  80 s", "18 g  20 s" },
    restockPlanner = { 1, "8 / 20     +12", "7 / 10     +3", "2 / 5       +3" },
    socketGemSuggestions = { 3, "+ 24", "+ 18", "+ 12" },
    trainerLearnAll = { 2, "1 g  12 s", "2 g  30 s", "3 g  42 s" },
    manualRolls = { 8, "Nami     98", "Arden    74", "Lio          36" },
}
for key in pairs(lists) do
    draw[key] = function(a, c, step, id)
        local d = lists[id]
        local selected = id == "questRewardValue" and 2 or step + 1
        local h = min(50, c.rowHeight or 48)
        for i = 1, 3 do
            local y = 10 + (i - 1) * (h + 5)
            local color = i == selected and gold or track
            Card(a, 132, y, 340, h, color, i == selected and "253449" or dark)
            a:Icon(142, y + 4, h - 8, goods[d[1] + i], color)
            a:Line(204, y, 222, h, d[i + 1], i == selected and gold or light, 15)
            if i == selected then a:Icon(430, y + h / 2 - 12, 24, id == "inventoryProtection" and 132314 or 132272) end
        end
    end
end

function draw.soundProfiles(a, c, step)
    local prefix = step == 1 and "raid" or "world"
    for i, key in ipairs({ "Effects", "Music", "Ambience" }) do
        local value = c[prefix .. key] or 0
        local y = 19 + (i - 1) * 51
        a:Icon(88, y, 36, icons[i + 1])
        a:Bar(141, y + 14, 315, 9, value / 100, i == 1 and accent or good)
        a:Line(472, y, 68, 36, value .. "%")
    end
end

function draw.parallelWindows(a, c, step)
    for i = 1, 2 do
        local x = 30 + (i - 1) * 275
        Card(a, x, 12, 260, 154, i == step + 1 and accent or muted)
        a:Line(x + 16, 20, 220, 22, Text(Suite.SuiteCatalog[i == 1 and "bags" or "quests"].title))
        for row = 1, 2 do a:Strip(x + 14, 6 + 45 * row, 5, 40, 6, i == 1 and goods or icons, row + step) end
    end
end

function draw.afkScreen(a, c, step)
    a:Rect(8, 3, 588, 172, nil, .67, "Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\PreviewBackgrounds\\silvermoon.png")
    a:Rect(8, 3, 588, 172, "06070b", (c.armoryDim or 50) / 100)
    a:Line(30, 41, 500, 35, "Arden", c.armoryAccent, 28)
    a:Line(30, 85, 500, 26, "AFK    /    00:0" .. (3 + step), light, 17)
    a:Strip(30, 124, 6, 28, 4, goods, 1)
end

function draw.announcements(a, c, step)
    a:Rect(18, 29, 568, 116, "080a11", .91)
    a:Rect(100, 54, 404, 1, gold)
    a:Line(15, 55, 574, 60, step == 1 and "Dalaran" or "Silvermoon", c.titleColor or gold, 26, "CENTER")
    a:Rect(100, 117, 404, 1, gold)
end

function draw.castEnhancements(a, c, step)
    for i, name in ipairs({ "Nami", "Sorrel", "Arden" }) do
        local y = 12 + (i - 1) * 55
        a:Bar(137, y, 330, 24, .93 - i * .12, "315061")
        a:Line(147, y, 300, 24, name)
        if c.party ~= false or i == 1 then
            a:Bar(137, y + 26, 330, 18, .8 - .15 * i + .16 * step, i == 1 and gold or accent)
            a:Line(143, y + 26, 300, 18, i == 1 and "Inferno" or "Nova", light, 12)
        end
    end
end

function draw.targetDotEstimate(a, c, step)
    a:Bar(122, 64, 360, 42, .8 - step * .2, "933f44")
    a:Rect(122 + 360 * (.6 - step * .2), 64, 72, 42, gold, (c.opacity or 55) / 100)
    a:Line(132, 64, 298, 42, "Velyra")
    a:Icon(122, 111, 28, icons[5])
end

function draw.autoUprank(a, c, step)
    a:Icon(179, 47, 76, icons[1], muted)
    a:Line(179, 123, 76, 24, "I", light, 17, "CENTER")
    a:Line(270, 47, 64, 76, ">", gold, 22, "CENTER")
    a:Icon(349, 47, 76, icons[1], step == 1 and good or gold)
    a:Line(349, 123, 76, 24, "II", good, 17, "CENTER")
end

function draw.navigation(a, c, step)
    a:Rect(278, 18, 48, 48, nil, 1, "Interface\\Minimap\\MinimapArrow")
    Card(a, 182, 75, 240, 66, c.accentColor)
    a:Line(182, 82, 240, 24, "Dalaran", gold, 15, "CENTER")
    a:Line(182, 109, 240, 24, step == 1 and "32 yd" or "185 yd", light, 15, "CENTER")
end

draw.selfCombatText = draw.floatingCombatText
-- Class cues are notices. Their real cards have no resource or timer bar.
function draw.burningRushCue(a, c, step)
    local scale = step == 1 and 1.6 or 1
    a:Origin(302 - 108 * scale, 89 - 23 * scale, scale)
    Card(a, 0, 0, 216, 46, "ff5c4a", c.panelColor or "210f12", .94)
    a:Icon(7, 5, 36, 135808)
    a:Line(51, 0, 159, 46, Text("Burning Rush active"), c.textColor or "ffded1", 14)
end

function draw.innervateCue(a, c, step)
    local sender = step == 1 and "Arden" or "Nami"
    local y = c.highlightTarget and 32 or 62
    a:Rect(162, y, 280, 54, "52b8ff")
    a:Rect(164, y + 2, 276, 50, c.panelColor or "0a1a2b", .94)
    a:Icon(171, y + 10, 34, 136048)
    a:Line(214, y + 9, 220, 19, Text("Innervate whisper cue"), light, 15)
    a:Line(214, y + 28, 220, 15, Text("%s whispered"):format(sender), "add1eb", 11)
    if c.highlightTarget then
        a:Rect(211, 105, 182, 32, "52b8ff")
        a:Rect(213, 107, 178, 28, "213a4b")
        a:Line(222, 107, 155, 28, sender)
    end
end

local alerts = {
    combatLog = { 133736, "Raid   /   20    OFF", "Raid   /   20    REC" },
    autoResponses = { 135955, "Nami   /   4 / 5", "5 / 5" },
    battleRes = { 136080, "1 / 3    04:32", "2 / 3    09:59" },
    battlegroundTimers = { 132485, "1    0:42", "2    0:17" },
    bonusRollConfirm = { 133784, "Shift   +   /roll", "81 / 100" },
    bonusRollReminder = { 133784, "1 / 3", "2 / 3" },
    collectionNewMarkers = { 132261, "Arden    +1", "Arden" },
    combatMovementCue = { 132307, "0:02", "100%" },
    combatPetStatus = { 132161, "0%", "100%" },
    dailyComfort = { 133633, "DELETE", "1 / 1" },
    delveSolePower = { 136116, "1 / 1", "+1" },
    dialogKeys = { 133463, "[1]    [2]    [3]", "[2]" },
    durabilityAlert = { 132737, "9%", "100%" },
    fishingComfort = { 136245, "1    +    2", "x 4" },
    foreverTracking = { 133939, "0 / 1", "1 / 1" },
    hudVisibility = { 136116, "100%", "35%" },
    igniteTracker = { 135818, "384    3.4", "512    4.0" },
    keystoneReadyCheck = { 134414, "4 / 5", "5 / 5    0:10" },
    loadoutReminder = { 135932, "Frost     /     Arcane", "Frost     /     Frost" },
    lootRolls = { 132624, "3 / 5     0:23", "Nami    98 / 100" },
    mythicResetReminder = { 134414, "Mythic+    4 / 5", "Mythic+    0 / 5" },
    nativeCooldownVisibility = { 135932, "100%", "0%" },
    popupAttention = { 135955, "Nami    +    Arden", "Arden    100%" },
    powershiftPreview = { 132115, "24    x 5", "40    x 4" },
    professionAppearance = { 136240, "Alchemy    +1", "Alchemy" },
    qol = { 132737, "9%    −12 g", "100%    +5 g" },
    quests = { 133463, "Dalaran    7 / 8", "Dalaran    8 / 8" },
    quietPopups = { 134332, "1 / 1", "0 / 1" },
    releaseProtection = { 132331, "0%     /     Shift", "Shift    +    1" },
    totemSets = { 136098, "3 x 4", "2 x 4" },
    trustedPartyInvites = { 135955, "Nami     4 / 5", "Nami     5 / 5" },
    uiErrorFilter = { 132331, "x 4", "x 1" },
    vaultSpec = { 132596, "Frost    /    1", "Arcane    /    2" },
}
for key in pairs(alerts) do
    draw[key] = function(a, c, step, id)
        local d = alerts[id]
        local w = min(514, max(260, c.width or 328))
        local fade = step == 1 and (id == "hudVisibility" or id == "nativeCooldownVisibility" or id == "quietPopups")
        a:Origin(302 - w / 2, 45)
        Card(a, 0, 0, w, 90, c.accentColor or accent, c.panelColor, (c.panelOpacity or 92) / 100)
        a:Icon(14, 14, 62, d[1], c.borderColor)
        a:Line(92, 12, w - 105, 50, d[2 + step], c.textColor or light, c.fontSize or 16)
        a:Bar(92, 64, w - 110, 5, step == 1 and 1 or .57, step == 1 and good or c.accentColor or gold)
        if fade then a:Rect(0, 0, w, 90, dark, id == "hudVisibility" and .65 or 1) end
    end
end
