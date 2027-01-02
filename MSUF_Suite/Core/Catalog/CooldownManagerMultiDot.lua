local _, NS = ...
-- The live display and the editor measure the same cells. Neither needs
-- a live unit or aura data to place a sample.
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_CooldownManager")
local Number, Bool, Choice, String, Color = B.Number, B.Bool, B.Choice, B.String, B.Color
local MAX_ENEMIES = 20
B.Section("cooldownManager", "multiDot", "Multi-DoT", {
    Bool("multiDotEnabled", "Enable Multi-DoT tracking", false),
    B.Tooltip(String("multiDotSpells", "DoT spell IDs for this specialization", "", 2048),
        "Add up to six DoTs or enter debuff IDs in display order. Clear the list to disable tracking for this specialization."),
    B.Tooltip(Number("multiDotThreshold", "Show from this many enemies", 2, 2, 5),
        "Counts visible hostile nameplates in combat, including enemies without your DoTs."),
    Number("multiDotLimit", "Maximum tracked enemies", 5, 3, MAX_ENEMIES),
    B.Tooltip(Bool("multiDotLow", "Multi-DoT low resource mode", false),
        "Limits tracking to three enemies and omits the extra nameplate timer."),
    Bool("multiDotWorld", "Track DoTs in the open world", true),
    B.Tooltip(Bool("multiDotPractice", "Include practice targets", true),
        "In the open world, targeting an idle enemy during combat can include nearby attackable NPCs. Turn off to count fighting enemies only."),
    Bool("multiDotDungeon", "Track DoTs in dungeons", true),
    Bool("multiDotRaid", "Track DoTs in raid instances", false),
    Choice("multiDotStyle", "Multi-DoT display", 1, { "Icons", "Bars", "List" }),
    B.Tooltip(Bool("multiDotRefreshOnly", "Show only expiring DoTs", false),
        "Only debuffs with a Pandemic window are supported. They appear only while that window is active. Empty slots stay blank. The counter and missing DoTs are hidden."),
    B.Tooltip(Choice("multiDotLabels", "Enemy labels", 1, { "1, 2, 3", "A, B, C", "Off" }),
        "Labels follow detection order in the full view. When showing only expiring DoTs, they match the fixed slots."),
    Choice("multiDotPlates", "Multi-DoT nameplates", 1, { "Label and earliest DoT", "Label only", "Off" }),
    B.Tooltip(Bool("multiDotLabelGlow", "Glow on nameplate label", false),
        "Pulses the number or letter in the Pandemic color when your next DoT to expire enters its refresh window. Disabled in low resource mode."),
    B.Tooltip(Number("multiDotWarning", "DoT time warning below (seconds)", 3, 0, 5), "0 = off"),
    Bool("multiDotPandemic", "Highlight the DoT refresh window", true),
    Number("multiDotSize", "Multi-DoT icon size", 32, 20, 52),
    Number("multiDotBarWidth", "Bar width", 96, 64, 200),
    Number("multiDotGap", "Space between enemies", 5, 0, 24),
    Number("multiDotLabelSize", "Enemy label size", 14, 9, 24),
    B.Tooltip(Number("multiDotTimeSize", "Timer text size", 0, 0, 26), "0 = automatic"),
    Number("multiDotBackground", "Background opacity (%)", 91, 0, 100),
    Number("multiDotMissing", "Missing DoT icon opacity (%)", 28, 0, 100),
    Bool("multiDotCounter", "Show enemy count", true),
    Choice("multiDotSide", "Nameplate side", 1, { "Left", "Right" }),
    Color("multiDotBarColor", "Bar color", "912638"),
    Color("multiDotWarnColor", "Warning countdown color", "ff7d3d"),
    Color("multiDotRingColor", "Pandemic color", "ffba38"),
    Number("multiDotX", "Multi-DoT X", 0, -4000, 4000),
    Number("multiDotY", "Multi-DoT Y", -110, -3000, 3000),
})

local D = { MAX_ENEMIES = MAX_ENEMIES }
NS.CDM.MultiDot = D
local floor, max, min = math.floor, math.max, math.min
local EMPTY = {}
-- One style per tracked spell, shared by every enemy. The combined
-- nameplate timer deliberately keeps the tracker's own defaults.
function D.Spell(p, fields)
    local ov = fields or EMPTY
    local pandemic = ov.pandemic
    if pandemic == nil then pandemic = p.pandemic end
    return {
        ov = ov, countdown = ov.timeText ~= NS.CDM.CHOICE.NO, stacks = ov.stackText == NS.CDM.CHOICE.YES,
        showMissing = not p.refreshOnly and (ov.showMissing ~= false or ov.missingGlow == true),
        barColor = ov.barColor and ov.barColor ~= "" and ov.barColor or p.barColor,
        warn = ov.threshold or p.warn, tenths = ov.tenthsSeconds or 5,
        warnColor = ov.thresholdColor and ov.thresholdColor ~= "" and ov.thresholdColor or p.warnColor,
        ringColor = ov.glowColor and ov.glowColor ~= "" and ov.glowColor or p.ringColor,
        pandemic = pandemic, gStyle = 4, lk = p,
    }
end
function D.Layout(p, config, count)
    local extra = max(0, (count == true and 2 or count or 1) - 1)
    local list = config.multiDotStyle == 3
    local bars = list or config.multiDotStyle == 2
    local size, labels = config.multiDotSize, config.multiDotLabels
    local labelSize = config.multiDotLabelSize or 14
    local h = bars and max(16, floor(size * .6)) or size
    local w = bars and (config.multiDotBarWidth or 96) or size
    local top = (not list and labels ~= 3) and labelSize + 6 or 2
    local left = (list and labels ~= 3) and 2 * labelSize + 6 or 2
    p.list, p.bars, p.labels, p.labelSize = list, bars, labels, labelSize
    p.w, p.h, p.left, p.top = w, h, left, top
    p.dx, p.dy = bars and not list and 0 or w + 2, bars and not list and h + 2 or 0
    p.width = left + w + 2 + extra * p.dx
    p.height = top + h + 2 + extra * p.dy
    p.refreshOnly = config.multiDotRefreshOnly == true
    p.header = (p.refreshOnly or config.multiDotCounter == false) and 0 or 17
    p.gap = config.multiDotGap or 5
    p.background = (config.multiDotBackground or 91) / 100
    p.missing = (config.multiDotMissing or 28) / 100
    p.barColor, p.warnColor = config.multiDotBarColor or "912638", config.multiDotWarnColor or "ff7d3d"
    p.ringColor = config.multiDotRingColor or "ffba38"
    local font = config.multiDotTimeSize or 0
    p.timeSize = font > 0 and font or (bars and 12 or floor(h * .48))
    p.warn, p.pandemic = config.multiDotWarning, config.multiDotPandemic
    p.right = config.multiDotSide == 2
    p.limit = config.multiDotLow and 3 or min(MAX_ENEMIES, max(3, floor(config.multiDotLimit or 5)))
    p.wrap = list and 10 or 5
    p.timer = not config.multiDotLow and config.multiDotPlates == 1
    p.mark = config.multiDotPlates ~= 3 and labels ~= 3
    p.labelGlow = p.mark and not config.multiDotLow and config.multiDotLabelGlow == true
    p.plateAura = p.timer or p.labelGlow
    return p
end
function D.Place(p, i)
    local offset = i - 1
    local col, row = offset % p.wrap, floor(offset / p.wrap)
    if p.list then col, row = row, col end
    return col * (p.width + p.gap), p.header + row * (p.height + p.gap)
end
function D.Bounds(p, n)
    -- A partial last row still occupies the width of the previous full row.
    local cols, rows = min(p.wrap, n), floor((n - 1) / p.wrap) + 1
    if p.list then cols, rows = rows, cols end
    return cols * (p.width + p.gap) - p.gap, p.header + rows * (p.height + p.gap) - p.gap
end
function D.Caption(p, id)
    if p.labels == 3 then return "" end
    if p.labels == 1 then return tostring(id) end
    local str = ""
    repeat
        id = id - 1
        str, id = string.char(65 + id % 26) .. str, floor(id / 26)
    until id == 0
    return str
end
function D.Title(p, title, holder)
    title:ClearAllPoints()
    if p.list then title:SetPoint("LEFT", holder, "LEFT", 5, 0)
    else title:SetPoint("TOP", holder, "TOP", 0, -2) end
end
function D.Count(n, shown)
    return n > shown and (shown .. " / " .. n .. "  +" .. (n - shown)) or tostring(n)
end
-- Menu and edit mode only. Keep one example enemy quiet and distribute
-- every selected spell across the other rows, even with just two enemies.
function D.RefreshSample(i, j, groups, state)
    local row = state or (i - 1) % (groups + 1)
    if row == (j - 1) % groups + 1 then return j % 2 == 1 and 2.4 or 1.8 end
end
