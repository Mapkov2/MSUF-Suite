local _, P = ...
local NS, S = P.NS, P.Suite
local Shared = NS.ExperienceBarLayout
local Text = {}
P.ExperienceBarText = Text
local floor, max, min = math.floor, math.max, math.min
local OUTLINES, PERCENT = { false, "", "OUTLINE", "THICKOUTLINE" }, { "%.0f%%", "%.1f%%", "%.2f%%" }
local LABELS = { level = S.Text("Lv %d"), session = S.Text("Session +%s"), rate = S.Text("XP/h %s"),
    eta = S.Text("To level %s"), xp = S.Text("%s / %s"), combined = S.Text("Lv %d  %s / %s"),
    progress = S.Text("%s  %s / %s"), levelTime = S.Text("This level %s") }
local FULL_LEVEL = S.Text("Level %d")
local WITH_REMAINING = S.Text("%s / %s (Remaining: %s)")
local WITH_RESTED = S.Text("%s (Rested: %s)")
local durations

function Text.Compact(value)
    value = max(0, value or 0)
    if value >= 1000000 then return ("%.1fm"):format(value / 1000000) end
    if value >= 10000 then return ("%.0fk"):format(value / 1000) end
    if value >= 1000 then return ("%.1fk"):format(value / 1000) end
    return tostring(floor(value))
end

function Text.Exact(value) return BreakUpLargeNumbers(max(0, floor(value or 0))) end

function Text.Duration(seconds)
    if not S.Finite(seconds) or seconds < 0 then return "--" end
    if not durations then
        durations = C_StringUtil.CreateSecondsFormatter()
        durations:SetDesiredUnitCount(2)
        durations:SetMinInterval(Enum.SecondsFormatterInterval.Seconds)
        durations:SetDefaultAbbreviation(Enum.SecondsFormatterAbbreviation.OneLetter)
    end
    return durations:Format(floor(seconds))
end

function Text.Create(view)
    local states = {}
    view.xpTexts = states
    for _, spec in ipairs(Shared.Texts) do
        local region = S.CreateFontString(view.bar, nil, "OVERLAY", "GameFontHighlightSmall")
        states[spec.id] = { region = region, spec = spec }
        view[spec.region] = region
    end
    view.details = S.CreateFontString(view.visual or view.host, nil, "OVERLAY", "GameFontHighlightSmall")
    view.details:SetPoint("TOP", view.bar, "BOTTOM", 0, -4)
    view.details:SetJustifyH("CENTER")
end

local function Placement(spec, config)
    local anchor = config[spec.prefix .. "Anchor"] or 1
    local point = anchor > 1 and NS.AnchorPoints[anchor - 1] or spec.point
    local relative, x, y = anchor > 1 and point or spec.relative, 0, 0
    if anchor == 1 then
        x, y = spec.x, spec.y
        if spec.id == "percent" and config.displayStyle == 2 then point, relative, x = "CENTER", "CENTER", 0 end
        if spec.id == "xp" and config.displayStyle == Shared.SINGLE_ROW then
            point, relative, x = "CENTER", "CENTER", 0
        elseif spec.id == "xp" and config.levelTextVisibility == 3 then
            x = 6
        end
    end
    return point, relative, x + (config[spec.prefix .. "X"] or 0), y + (config[spec.prefix .. "Y"] or 0)
end

local function Enabled(spec, config)
    if spec.toggle then return config[spec.toggle] == true end
    local choice = config[spec.prefix .. "Visibility"] or 1
    if choice ~= 1 then return choice == 2 end
    if spec.id == "percent" then return true end
    return config.displayStyle ~= 2 and not (spec.id == "xp" and config.levelTextFormat == 4)
end

local function Show(state, shown)
    if state.shown ~= shown then
        state.region:SetShown(shown)
        state.shown = shown
    end
end

function Text.Source(view, xp)
    if view.textXPSource == xp then return end
    view.textXPSource = xp
    for _, spec in ipairs(Shared.Texts) do
        local state = view.xpTexts[spec.id]
        state.dirty = true
        Show(state, state.enabled and (xp or not spec.toggle))
    end
    view.details:SetShown(not xp)
end

local function Configure(view, state, path, revision)
    local spec, config = state.spec, view.config
    local prefix = spec.prefix
    local font = S.ResolveFont(config[prefix .. "Font"]) or path
    local size = config[prefix .. "Size"] or 0
    if size == 0 then size = spec.id == "percent" and config.displayStyle == 2 and 20 or 11 end
    local outline = OUTLINES[config[prefix .. "Outline"] or 1]
    if not outline then outline = spec.toggle and "" or "OUTLINE" end
    local rendering, shadow, opacity, distance = config[prefix .. "Rendering"], config[prefix .. "Shadow"],
        config[prefix .. "ShadowOpacity"], config[prefix .. "ShadowDistance"]
    if state.font ~= font or state.size ~= size or state.outline ~= outline or state.fontRevision ~= revision
        or state.rendering ~= rendering or state.shadow ~= shadow or state.opacity ~= opacity or state.distance ~= distance then
        S.SetStyledFont(state.region, font, size, outline, rendering, shadow, opacity, distance)
        state.rendering, state.shadow, state.opacity, state.distance = rendering, shadow, opacity, distance
        state.font, state.size, state.outline, state.fontRevision = font, size, outline, revision
    end
    local color = config[prefix .. "Color"]
    if state.color ~= color then state.color, view.appliedLook = color, nil end
    local format = config[prefix .. "Format"] or 1
    local number = config[prefix .. "Numbers"] == 3 and Text.Exact or Text.Compact
    local precision = format == 1 and (config.displayStyle == 2 and 0 or 1) or format - 2
    local percent = PERCENT[precision + 1] or PERCENT[2]
    state.dirty = state.dirty or state.format ~= format or state.number ~= number or state.percent ~= percent
    state.format, state.number, state.percent = format, number, percent
    state.enabled = Enabled(spec, config)
    local point, relative, x, y = Placement(spec, config)
    state.point, state.relative, state.x, state.y = point, relative, x, y
    state.region:ClearAllPoints()
    state.region:SetPoint(point, view.bar, relative, x, y)
    state.region:SetJustifyH(point:find("LEFT", 1, true) and "LEFT" or point:find("RIGHT", 1, true) and "RIGHT" or "CENTER")
    Show(state, state.enabled and (view.textXPSource ~= false or not spec.toggle))
end

function Text.Layout(view)
    local single = view.config.displayStyle == Shared.SINGLE_ROW
    if single or view.singleRow then
        for _, state in pairs(view.xpTexts) do state.dirty = true end
    end
    view.singleRow = single
    local path, revision = S.GlobalFontPath(), S.FontRevision
    for _, spec in ipairs(Shared.Texts) do Configure(view, view.xpTexts[spec.id], path, revision) end
    if view.detailFont ~= path or view.detailFontRevision ~= revision then
        S.SetFont(view.details, path, 11, "")
        view.detailFont, view.detailFontRevision = path, revision
    end
    view.details:SetWidth(view.config.width)
    view.textLayoutRevision = (view.textLayoutRevision or 0) + 1
end

function Text.Color(view, r, g, b, mr, mg, mb)
    for _, spec in ipairs(Shared.Texts) do
        local region, color = view[spec.region], view.xpTexts[spec.id].color
        if color and color ~= "" then
            region:SetTextColor(S.RGB(color))
        elseif spec.toggle then
            region:SetTextColor(mr, mg, mb, 1)
        else
            region:SetTextColor(r, g, b, 1)
        end
    end
    view.details:SetTextColor(mr, mg, mb, 1)
end

local function Write(state, value)
    if state.value ~= value then
        state.region:SetText(value)
        state.value = value
    end
    state.dirty = false
end

function Text.PaintLevelTime(view, seconds)
    local state = view.xpTexts.levelTime
    Show(state, state.enabled)
    if not state.enabled or not state.dirty and state.currentInput == seconds then return end
    local value = Text.Duration(seconds)
    Write(state, state.format == 3 and value or LABELS.levelTime:format(value))
    state.currentInput = seconds
end

function Text.HideLevelTime(view)
    Show(view.xpTexts.levelTime, false)
end

local function NumberText(state, current, maximum)
    if state.format == 3 then return state.number(current) end
    if state.format == 4 then return state.number(max(0, maximum - current)) end
    if state.maximumValue ~= maximum or state.maximumFormatter ~= state.number then
        state.maximumText = state.number(maximum)
        state.maximumValue, state.maximumFormatter = maximum, state.number
    end
    return LABELS.xp:format(state.number(current), state.maximumText)
end

-- A short sample uses a one-minute floor to avoid dividing by zero or
-- projecting a single gain over the first few seconds of a session.
function Text.HourlyRate(gained, elapsed)
    return gained * 3600 / max(60, elapsed)
end

local function RowFits(view, left, middle, right)
    local a = left.enabled and left.region:GetStringWidth() or 0
    local b = middle.region:GetStringWidth()
    local c = right.enabled and right.region:GetStringWidth() or 0
    return S.Finite(a) and S.Finite(b) and S.Finite(c) and b + 2 * max(a, c) <= view.config.width - 16
end

-- Only the detailed automatic row needs fitting. Cache its final strings
-- until the XP, rested bonus or layout changes. Never reposition on a gain.
local function PaintSingleRow(view, level, current, maximum, fraction)
    local states = view.xpTexts
    local left, middle, right = states.level, states.xp, states.percent
    local rested = view.restedPercent or 0
    if not (left.dirty or middle.dirty or right.dirty) and view.rowLevel == level and view.rowCurrent == current
        and view.rowMaximum == maximum and view.rowRested == rested then return end
    view.rowLevel, view.rowCurrent, view.rowMaximum, view.rowRested = level, current, maximum, rested
    local name = left.format == 1 and FULL_LEVEL:format(level) or left.format == 3 and tostring(level) or LABELS.level:format(level)
    if left.format == 4 then name = LABELS.combined:format(level, left.number(current), left.number(maximum)) end
    local percent = right.percent:format(fraction * 100)
    local value = middle.enabled and NumberText(middle, current, maximum)
    if left.enabled then Write(left, name) end
    if right.enabled then
        local showBonus = right.format == 1 and rested > 0
        Write(right, showBonus and WITH_RESTED:format(percent, right.percent:format(rested)) or percent)
    end
    if middle.enabled then
        local detailed = middle.format == 1 and WITH_REMAINING:format(middle.number(current), middle.maximumText,
            middle.number(max(0, maximum - current)))
        Write(middle, detailed or value)
    end
    left.dirty, middle.dirty, right.dirty = false, false, false
    if not middle.enabled or middle.point ~= "CENTER" then return end
    if RowFits(view, left, middle, right) then return end
    if right.enabled and right.format == 1 and rested > 0 then
        Write(right, percent .. " (+" .. right.percent:format(rested) .. ")")
        if RowFits(view, left, middle, right) then return end
    end
    if middle.format == 1 then
        Write(middle, value)
        if RowFits(view, left, middle, right) then return end
    end
    if right.enabled and right.format == 1 then Write(right, percent) end
    if RowFits(view, left, middle, right) then return end
    -- Very large values or wide locale fonts can overflow even the short
    -- pair. Preserve explicit editor placement and forced visibility.
    local c = view.config
    if middle.format <= 2 and (c.xpTextAnchor or 1) == 1 and middle.x == 0 and middle.y == 0 then
        Write(middle, LABELS.xp:format(Text.Compact(current), Text.Compact(maximum)))
        if c.xpTextVisibility ~= 2 and not RowFits(view, left, middle, right) then Write(middle, "") end
    end
end

function Text.PaintXP(view, level, current, maximum, gained, rate, fraction)
    if view.textXPSource ~= true then Text.Source(view, true) end
    local states, state = view.xpTexts, view.xpTexts.level
    if view.singleRow then
        PaintSingleRow(view, level, current, maximum, fraction)
    else
        if state.enabled and (state.dirty or state.currentInput ~= level or state.format == 4
            and (state.xpInput ~= current or state.maximumInput ~= maximum)) then
            local value = state.format == 3 and tostring(level) or LABELS.level:format(level)
            if state.format == 4 then value = LABELS.combined:format(level, state.number(current), state.number(maximum)) end
            Write(state, value)
            state.currentInput, state.xpInput, state.maximumInput = level, current, maximum
        end
        state = states.xp
        if state.enabled and (state.dirty or state.currentInput ~= current or state.maximumInput ~= maximum) then
            Write(state, NumberText(state, current, maximum))
            state.currentInput, state.maximumInput = current, maximum
        end
        state = states.percent
        if state.enabled and (state.dirty or state.currentInput ~= current or state.maximumInput ~= maximum) then
            Write(state, state.percent:format(fraction * 100))
            state.currentInput, state.maximumInput = current, maximum
        end
    end
    state = states.session
    if state.enabled and (state.dirty or state.currentInput ~= gained) then
        local value = state.number(gained)
        Write(state, state.format == 3 and ("+" .. value) or LABELS.session:format(value))
        state.currentInput = gained
    end
    Text.PaintRates(view, current, maximum, rate)
end

function Text.PaintRates(view, current, maximum, rate)
    local states = view.xpTexts
    local state = states.rate
    if state.enabled and (state.dirty or state.currentInput ~= rate) then
        local value = rate and state.number(rate) or "--"
        Write(state, state.format == 3 and value or LABELS.rate:format(value))
        state.currentInput = rate
    end
    state = states.eta
    if state.enabled and (state.dirty or state.rateInput ~= rate or rate and rate > 0
        and (state.currentInput ~= current or state.maximumInput ~= maximum)) then
        local value = rate and rate > 0 and Text.Duration((maximum - current) * 3600 / rate) or "--"
        Write(state, state.format == 3 and value or LABELS.eta:format(value))
        state.rateInput, state.currentInput, state.maximumInput = rate, current, maximum
    end
end

function Text.PaintProgress(view, label, current, maximum, name, capped, fraction)
    Text.Source(view, false)
    local states = view.xpTexts
    local level = states.level
    Write(level, not capped and level.format == 4 and LABELS.progress:format(label, level.number(current), level.number(maximum)) or label)
    Write(states.xp, capped and "" or NumberText(states.xp, current, maximum))
    states.xp.currentInput, states.xp.maximumInput = current, maximum
    Write(states.percent, states.percent.percent:format(fraction * 100))
    view.details:SetText(name)
end

function Text.Message(view, level, percent, details)
    Text.Source(view, false)
    for _, spec in ipairs(Shared.Texts) do Write(view.xpTexts[spec.id], "") end
    Write(view.xpTexts.level, level)
    Write(view.xpTexts.percent, percent)
    view.details:SetText(details)
end

-- Cold layout query for the second progress bar. Reserve a line for each
-- enabled text, including custom anchors and text that becomes visible later.
function Text.VerticalOverflow(view)
    local height, padding = view.config.height, Shared.BottomPadding(view.config)
    local bottom, top = -padding, height
    for _, spec in ipairs(Shared.Texts) do
        local state = view.xpTexts[spec.id]
        if state.enabled then
            local line = state.size + 4
            local y = Shared.Points[state.relative][2] * height + state.y - Shared.Points[state.point][2] * line
            bottom, top = min(bottom, y), max(top, y + line)
        end
    end
    return -bottom - padding, top - height
end

-- Preview bounds include each custom text position.
function Text.PreviewBounds(view)
    local width, height = view.config.width, view.config.height
    local padding = Shared.BottomPadding(view.config)
    local left, right, bottom, top = 0, width, -padding, height
    for _, spec in ipairs(Shared.Texts) do
        local state = view.xpTexts[spec.id]
        if state.shown then
            local w, h = state.region:GetStringWidth(), state.region:GetStringHeight()
            local own, reference = Shared.Points[state.point], Shared.Points[state.relative]
            local x = reference[1] * width + state.x - own[1] * w
            local y = reference[2] * height + state.y - own[2] * h
            left, right, bottom, top = min(left, x), max(right, x + w), min(bottom, y), max(top, y + h)
        end
    end
    if view.config.showPetXP and view.petXP then
        local x = (width - view.config.petWidth) / 2
        left, right = min(left, x), max(right, width - x)
        bottom = min(bottom, -padding - view.petXP.offset - view.config.petHeight)
    end
    return right - left, top - bottom, width / 2 - (left + right) / 2, (height - padding) / 2 - (bottom + top) / 2
end
