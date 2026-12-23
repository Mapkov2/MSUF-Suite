local root = assert(arg[1], "repository root required")
-- Check memoization and small rates with legacy options, then exercise the
-- 12.2 formatter and its fallback for combat values without a Quantity tag.

------------------------------------------------------------------ secrets
-- Strict secrets: comparison, arithmetic, concatenation, indexing and
-- tostring raise. The stand-in C sinks below read the hidden value.
local SecretMT = {}
local function Raise(what) return function() error("secret value used: " .. what, 2) end end
for _, key in ipairs({ "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__concat", "__lt", "__le",
    "__eq", "__call", "__len" }) do
    SecretMT[key] = Raise(key)
end
SecretMT.__index, SecretMT.__newindex, SecretMT.__tostring = Raise("index"), Raise("assignment"), Raise("tostring")
local hidden = setmetatable({}, { __mode = "k" })
local function Secret(value)
    local secret = setmetatable({}, SecretMT)
    hidden[secret] = value
    return secret
end
local function IsSecret(value) return getmetatable(value) == SecretMT end
local function Reveal(value) if IsSecret(value) then return hidden[value] end return value end
issecretvalue = IsSecret

------------------------------------------------------------------ native formatter
-- AbbreviateNumbers after its documented breakpoint rule
-- (LocalizationSharedDocumentation.lua): pairs at a named order with
-- fractionDivisor 10 and one order higher with fractionDivisor 1, so 1234 is
-- "1.2k" and 12345 "12k". Without options it uses the client's own
-- abbreviations; this client is German. A secret number gives a secret string.
local GERMAN = { { 1e10, " Mrd.", 1e9, 1 }, { 1e9, " Mrd.", 1e8, 10 }, { 1e7, " Mio.", 1e6, 1 },
    { 1e6, " Mio.", 1e5, 10 }, { 1e4, " Tsd.", 1e3, 1 }, { 1e3, " Tsd.", 1e2, 10 } }
local natives, lastOptions = 0, nil
local function Format(value, points, comma)
    local number, suffix = tostring(value), ""
    for _, point in ipairs(points) do
        if value >= point[1] then
            number, suffix = tostring(math.floor(value / point[3]) / point[4]), point[2]
            break
        end
    end
    if comma then number = number:gsub("%.", ",") end
    return number .. suffix
end
AbbreviateNumbers = function(value, options)
    natives = natives + 1
    lastOptions = options
    assert(type(Reveal(value)) == "number", "AbbreviateNumbers takes a number")
    local text
    if options then
        local points = {}
        for _, point in ipairs(assert(options.breakpointData, "options without cached breakpoints")) do
            assert(point.abbreviationIsGlobal == false, "the English config must use raw suffixes")
            points[#points + 1] = { point.breakpoint, point.abbreviation, point.significandDivisor, point.fractionDivisor }
        end
        text = Format(Reveal(value), points, options.locale ~= "enUS")
    else
        text = Format(Reveal(value), GERMAN, true)
    end
    return IsSecret(value) and Secret(text) or text
end
CreateAbbreviateConfig = function() error("restricted native config must not be used") end
C_StringUtil = { GetDefaultAbbreviationBreakpoints = function()
    local points = {}
    for i, point in ipairs(GERMAN) do
        points[i] = {breakpoint=point[1], abbreviation=point[2], significandDivisor=point[3],
            fractionDivisor=point[4], abbreviationIsGlobal=false}
    end
    return points
end }

------------------------------------------------------------------ client
Ambiguate = function(name) return name end
Enum = { DamageMeterType = { DamageDone = 0, Dps = 1, HealingDone = 2, Hps = 3, Absorbs = 4, Interrupts = 5,
    Dispels = 6, DamageTaken = 7, AvoidableDamageTaken = 8, Deaths = 9, EnemyDamageTaken = 10 } }
C_DamageMeter = {}
local NS = { Client = {}, IsSecret = IsSecret, DamageMeterVisibility = {}, DamageMeterSession = {}, DamageMeterIconStyle = {},
    DamageMeterRowBorder = {}, DamageMeterTextStyle = {},
    DamageMeterValueFormat = { RATE = 1, PRIMARY = 2, PARENTHESES = 3, BAR = 4, CUSTOM = 5, COLUMNS = 6 } }
local S = { Public = function(value) return not IsSecret(value) end,
    Finite = function(value) return not IsSecret(value) and type(value) == "number" and value == value end }
local function NewMeter()
    local live = {NS=NS, Suite=S}
    for _, file in ipairs({ "Data.lua", "Rows.lua" }) do
        assert(loadfile(root .. "/MSUF_Suite_DamageMeter/" .. file))("MSUF_Suite_DamageMeter", live)
    end
    return live.DamageMeter
end
local D = NewMeter()
local FORMAT, TYPE = NS.DamageMeterValueFormat, Enum.DamageMeterType

-- A FontString: SetText and SetFormattedText are C sinks that accept secrets.
local function Row()
    local text = {}
    function text:SetText(value) self.shown = Reveal(value) end
    function text:SetFormattedText(pattern, ...)
        local args = { ... }
        for i = 1, select("#", ...) do args[i] = Reveal(args[i]) end
        self.shown = string.format(pattern, unpack(args, 1, select("#", ...)))
    end
    return { valueText = text }
end

local function Configure(english, style)
    D.M.config = { englishNumbers = english }
    D.M.style = style
    D.BuildValuePlan(style)
    D.ConfigureAbbreviation()
end

-- The same fight read after combat (plain) and during it (secret).
local TOTAL, RATE, SHARE = 12345678, 123456, 24691356
local function Paint(meterType, secret)
    local row = Row()
    local total, rate = TOTAL, RATE
    if secret then total, rate = Secret(TOTAL), Secret(RATE) end
    D.SetValueText(row, meterType, total, rate, SHARE, false)
    return row.valueText.shown
end

local styles = {
    { numberFormat = FORMAT.PRIMARY },
    { numberFormat = FORMAT.RATE },
    { numberFormat = FORMAT.PARENTHESES },
    { numberFormat = FORMAT.BAR },
    { numberFormat = FORMAT.CUSTOM, valueOrder = 1, valueSeparator = 2 },
    { numberFormat = FORMAT.CUSTOM, valueOrder = 3, valueSeparator = 4 },
}
local expected = {
    [false] = { total = "12 Mio.", rate = "123 Tsd." },
    [true] = { total = "12M", rate = "123K" },
}
for _, english in ipairs({ false, true }) do
    for index, style in ipairs(styles) do
        Configure(english, style)
        for _, meterType in ipairs({ TYPE.DamageDone, TYPE.Dps, TYPE.Interrupts }) do
            local plain, secret = Paint(meterType, false), Paint(meterType, true)
            assert(plain == secret, ("format %d, meter %d, English %s: %q after combat, %q in combat"):format(
                index, meterType, tostring(english), tostring(plain), tostring(secret)))
        end
    end
    Configure(english, { numberFormat = FORMAT.PRIMARY })
    local words = expected[english]
    assert(Paint(TYPE.DamageDone, false) == words.total and Paint(TYPE.Dps, false) == words.rate,
        "English " .. tostring(english) .. " did not decide the plain format: " .. Paint(TYPE.DamageDone, false))
    -- A share needs plain values (a secret is never used in arithmetic); the
    -- amounts beside it keep the combat format.
    Configure(english, { numberFormat = FORMAT.PARENTHESES, percent = true })
    assert(Paint(TYPE.DamageDone, false) == Paint(TYPE.DamageDone, true) .. " 50%",
        "the plain share changed the amounts' format: " .. Paint(TYPE.DamageDone, false))
end

-- Exercise every configured order and separator, with either optional value
-- omitted, including a secret rate beside a readable percentage.
local orders = { "trp", "tpr", "rtp", "rpt", "ptr", "prt" }
local separators = { " %s", " (%s)", " [%s]", " | %s", " / %s", " - %s" }
for order, fields in ipairs(orders) do
    for separator, suffix in ipairs(separators) do
        Configure(true, { numberFormat = FORMAT.CUSTOM, valueOrder = order, valueSeparator = separator })
        for _, hasRate in ipairs({ true, false }) do
            for _, hasPercent in ipairs({ true, false }) do
                local amounts = { t = "12M", r = hasRate and "123K", p = hasPercent and "50%" }
                local text = ""
                for key in fields:gmatch(".") do
                    local amount = amounts[key]
                    if amount then text = text == "" and amount or text .. suffix:format(amount) end
                end
                local sample = Row()
                local meter = hasRate and TYPE.DamageDone or TYPE.Interrupts
                D.SetValueText(sample, meter, TOTAL, Secret(RATE), hasPercent and SHARE or Secret(SHARE), true)
                assert(sample.valueText.shown == text, ("custom variant %d/%d: expected %q, got %q"):format(
                    order, separator, text, sample.valueText.shown))
            end
        end
    end
end

-- Native calls: one per shown amount when a plain value changed, none for an
-- unchanged repaint; secret values have no memo.
Configure(false, { numberFormat = FORMAT.PARENTHESES })
local row = Row()
natives = 0
D.SetValueText(row, TYPE.DamageDone, TOTAL, RATE, SHARE, false)
assert(natives == 2, "a changed plain row made " .. natives .. " native calls, not 2")
D.SetValueText(row, TYPE.DamageDone, TOTAL, RATE, SHARE, false)
assert(natives == 2, "an unchanged plain row reached the native formatter")
D.SetValueText(row, TYPE.DamageDone, TOTAL + 1, RATE, SHARE, false)
assert(natives == 4, "a changed plain total did not repaint both amounts")
D.SetValueText(row, TYPE.DamageDone, Secret(TOTAL), Secret(RATE), SHARE, false)
D.SetValueText(row, TYPE.DamageDone, Secret(TOTAL), Secret(RATE), SHARE, false)
assert(natives == 8 and row.valueText.shown == "12 Mio. (123 Tsd.)", "secret amounts must reach the native formatter")
Configure(false, { numberFormat = FORMAT.CUSTOM, valueOrder = 1, valueSeparator = 2 })
row, natives = Row(), 0
D.SetValueText(row, TYPE.DamageDone, TOTAL, RATE, SHARE, false)
D.SetValueText(row, TYPE.DamageDone, TOTAL, RATE, SHARE, false)
assert(natives == 2, "the custom layout made " .. natives .. " native calls for one changed plain row, not 2")
-- Explicit decimal precision stays inside the native formatter for combat secrets.
Configure(true, {numberFormat = FORMAT.PARENTHESES})
D.Abbreviate(1)
local autoOptions, configs = lastOptions, {}
for _, pair in ipairs({ {0, "107M (385K)"}, {1, "107.8M (385.3K)"}, {2, "107.89M (385.3K)"} }) do
    D.M.config = { englishNumbers = true, englishDecimals = pair[1] }
    D.M.style = { numberFormat = FORMAT.PARENTHESES }
    D.ConfigureAbbreviation()
    for _, meterType in ipairs({TYPE.DamageDone, TYPE.HealingDone}) do
        local plain, secret = Row(), Row()
        D.SetValueText(plain, meterType, 107890000, 385300, 1, false)
        D.SetValueText(secret, meterType, Secret(107890000), Secret(385300), 1, false)
        assert(plain.valueText.shown == pair[2] and secret.valueText.shown == pair[2],
            "explicit decimals differ in or out of combat: " .. plain.valueText.shown)
    end
    local options = lastOptions
    configs[pair[1]] = options
    D.ConfigureAbbreviation()
    D.Abbreviate(1)
    assert(lastOptions == options, "precision options are not cached")
end
assert(configs[0] ~= configs[1] and configs[1] ~= configs[2], "precision cache keys collide")
Configure(true, { numberFormat = FORMAT.PARENTHESES })
assert(Paint(TYPE.DamageDone, false) == "12M (123K)" and lastOptions == autoOptions,
    "returning to Auto changed legacy formatting or rebuilt its config")
Configure(false, { numberFormat = FORMAT.PARENTHESES })
assert(Paint(TYPE.DamageDone, true) == "12 Mio. (123 Tsd.)", "precision changed localized formatting")
-- Fractional rates below K formerly escaped as 651.66666666667.
for _, english in ipairs({false, true}) do
    for _, precision in ipairs({-1, 0, 1, 2}) do
        D.M.config = {englishNumbers=english, englishDecimals=precision}
        D.M.style = {numberFormat=FORMAT.PARENTHESES}
        D.ConfigureAbbreviation()
        for _, amount in ipairs({3910/6, 0.25, 999.999, 0}) do
            local expectedSmall = tostring(math.floor(amount))
            assert(Reveal(D.Abbreviate(amount)) == expectedSmall)
            assert(Reveal(D.Abbreviate(Secret(amount))) == expectedSmall)
        end
    end
end
D.M.config = {englishNumbers=true, englishDecimals=2, englishKDecimals=1}
D.ConfigureAbbreviation()
for _, restricted in ipairs({false,true}) do
    local total, rate = 47512345, 424298
    if restricted then total, rate = Secret(total), Secret(rate) end
    local sample = Row()
    D.SetValueText(sample, TYPE.HealingDone, total, rate, 1, false)
    assert(sample.valueText.shown == "47.51M (424.2K)", sample.valueText.shown)
end
local distinctK = lastOptions
D.M.config.englishKDecimals = -1
D.ConfigureAbbreviation()
assert(D.Abbreviate(424298) == "424.29K" and lastOptions ~= distinctK, "shared K precision was overwritten")
-- The native default-breakpoint getter is an optional localized enhancement.
-- An absent getter retains native locale output; English remains complete.
local nativeStrings = C_StringUtil
for missing = 1, 2 do
    if missing == 1 then C_StringUtil = nil else C_StringUtil = {} end
    local fresh = {NS=NS, Suite=S}
    assert(loadfile(root .. "/MSUF_Suite_DamageMeter/Data.lua"))("MSUF_Suite_DamageMeter", fresh)
    local renderer = fresh.DamageMeter
    renderer.M.config = {englishNumbers=false}
    renderer.ConfigureAbbreviation()
    assert(Reveal(renderer.Abbreviate(Secret(12345678))) == "12 Mio.")
    renderer.M.config = {englishNumbers=true, englishDecimals=2, englishKDecimals=1}
    renderer.ConfigureAbbreviation()
    assert(Reveal(renderer.Abbreviate(Secret(3910/6))) == "651")
end
C_StringUtil = nativeStrings
-- 12.2 PTR 71509. A formatter is not a NumberAbbrevOptions field.
-- SetBreakpoints rejects zero even when used only to truncate small rates.
NS.Client.requiresQuantityTag = true
Enum.SecretTag = { Quantity = 0 }
local quantities = setmetatable({}, { __mode = "k" })
local function Quantity(value)
    local secret = Secret(value)
    quantities[secret] = true
    return secret
end
local tagChecks = 0
hassecrettag = function(value, tag)
    tagChecks = tagChecks + 1
    assert(IsSecret(value) and tag == Enum.SecretTag.Quantity)
    return quantities[value] == true
end
local builds, formats, defaults = 0, 0, 0
local localePoints = C_StringUtil.GetDefaultAbbreviationBreakpoints()
-- Some defaults may already contain the units tier. Do not copy it twice
-- or leak a legacy zero threshold into the native formatter.
for _, limit in ipairs({ 1, 0, math.huge, 0/0 }) do
    localePoints[#localePoints + 1] = { breakpoint=limit, abbreviation="", significandDivisor=1, fractionDivisor=1 }
end
C_StringUtil.GetDefaultAbbreviationBreakpoints = function() return localePoints end
C_StringUtil.CreateAbbreviatedNumberFormatter = function()
    builds = builds + 1
    local formatter = {}
    function formatter:SetBreakpoints(points)
        self.points = {}
        local previous = math.huge
        for i, point in ipairs(points) do
            local limit = point.breakpoint
            assert(limit > 0 and limit < math.huge, "Invalid Breakpoint - must be greater than zero and finite")
            assert(limit < previous and point.significandDivisor > 0 and point.fractionDivisor > 0)
            previous = limit
            self.points[i] = {limit, point.abbreviation, point.significandDivisor, point.fractionDivisor}
        end
    end
    function formatter:FormatNumber(value)
        formats = formats + 1
        assert(not IsSecret(value) or quantities[value], "untagged secret sent to FormatNumber")
        local text = Format(Reveal(value), self.points, self.points[1][2] ~= "B")
        return IsSecret(value) and Secret(text) or text
    end
    return formatter
end
local function NativeDefault(value, options)
    assert(not options or (options.locale == "enUS" and not options.breakpointData and not options.formatter and not options.config),
        "unexpected PTR abbreviation options")
    defaults = defaults + 1
    local text = (options and "enUS" or "default") .. tostring(Reveal(value))
    return IsSecret(value) and Secret(text) or text
end
AbbreviateNumbers, AbbreviateLargeNumbers = NativeDefault, NativeDefault
local meter = NewMeter()
meter.M.config = { englishNumbers=false, estimateDeaths=true, hideFeign=true }
meter.M.style = { numberFormat=FORMAT.PARENTHESES }
meter.ConfigureAbbreviation()
assert(#localePoints == #GERMAN + 4, "mutated Blizzard's default breakpoints")
assert(meter.Abbreviate(1234) == "1,2 Tsd." and Reveal(meter.Abbreviate(Quantity(1234))) == "1,2 Tsd.")
assert(Reveal(meter.AbbreviateInteger(Secret(123))) == "default123")
assert(Reveal(meter.Abbreviate(Secret(123))) == "default123")
meter.ConfigureAbbreviation()
assert(builds == 1, "localized rates rebuilt the formatter")
meter.M.config.englishNumbers, meter.M.config.englishDecimals, meter.M.config.englishKDecimals = true, 2, 1
meter.ConfigureAbbreviation()
for _, wrap in ipairs({ function(v) return v end, Quantity }) do
    local sample = Row()
    meter.SetValueText(sample, TYPE.HealingDone, wrap(47512345), wrap(424298), 1, false)
    assert(sample.valueText.shown == "47.51M (424.2K)", sample.valueText.shown)
end
assert(IsSecret(meter.Abbreviate(Quantity(123))))
assert(Reveal(meter.Abbreviate(Secret(123))) == "enUS123")
assert(Reveal(meter.AbbreviateInteger(Secret(123))) == "enUS123")
meter.ConfigureAbbreviation()
assert(builds == 2 and formats == 7 and defaults == 4, "unexpected formatter usage")
for _, english in ipairs({ false, true }) do
    meter.M.config.englishNumbers = english
    meter.ConfigureAbbreviation()
    for _, amount in ipairs({ 0, 0.25, 1, 3910/6, 999.999 }) do
        assert(meter.Abbreviate(amount) == tostring(math.floor(amount)))
    end
    assert(Reveal(meter.Abbreviate(Quantity(3910/6))) == "651")
end
assert(builds == 2, "switching back rebuilt the formatter")
meter.M.config.englishKDecimals = -1
meter.ConfigureAbbreviation()
assert(builds == 3 and meter.Abbreviate(424298) == "424.29K")
-- A missing tag check or incomplete formatter must leave the meter usable.
local tag, factory = hassecrettag, C_StringUtil.CreateAbbreviatedNumberFormatter
hassecrettag = nil
local fallback = NewMeter()
fallback.M.config = { englishNumbers=true }
fallback.ConfigureAbbreviation()
assert(Reveal(fallback.Abbreviate(Quantity(52))) == "enUS52")
hassecrettag = tag
local getDefaults = C_StringUtil.GetDefaultAbbreviationBreakpoints
C_StringUtil.GetDefaultAbbreviationBreakpoints = function() return {} end
fallback = NewMeter()
fallback.M.config = { englishNumbers=false }
fallback.ConfigureAbbreviation()
assert(fallback.Abbreviate(1234) == "default1234", "empty defaults lost localized abbreviations")
C_StringUtil.GetDefaultAbbreviationBreakpoints = getDefaults
C_StringUtil.CreateAbbreviatedNumberFormatter = function()
    return { SetBreakpoints = function() error("incomplete formatter") end }
end
fallback = NewMeter()
fallback.M.config = { englishNumbers=false }
fallback.ConfigureAbbreviation()
assert(fallback.Abbreviate(23) == "default23")
fallback.M.config.englishNumbers = true
fallback.ConfigureAbbreviation()
assert(Reveal(fallback.AbbreviateInteger(Secret(52))) == "enUS52")
C_StringUtil.CreateAbbreviatedNumberFormatter = factory

-- Count only work done by the two production chunks. The Lua substitutes for
-- the native calls have arbitrary costs, so count those calls separately.
local function CheckRowBudget()
    local checks, instructions = 0, 0
    local function Trace()
        local path = debug.getinfo(2, "S").source
        if path:match("/MSUF_Suite_DamageMeter/Rows.lua$") or path:match("/MSUF_Suite_DamageMeter/Data.lua$") then
            instructions = instructions + 1
        end
    end
    NS.IsSecret = function(value)
        checks = checks + 1
        return IsSecret(value)
    end
    local dm = NewMeter()
    NS.IsSecret = IsSecret
    local captured = dm.Abbreviate
    local total, rate = Secret(12345), Secret(1250)
    do
        dm.M.config = { englishNumbers = true }
        dm.M.style = { numberFormat = FORMAT.PARENTHESES, percent = true }
        dm.ConfigureAbbreviation()
        local plain = Row()
        for _, invalid in ipairs({ math.huge, -math.huge, 0 / 0, "invalid" }) do
            dm.SetValueText(plain, TYPE.DamageDone, invalid, invalid, SHARE, false)
            assert(plain.mA == 0 and plain.mB == 0, "invalid amount or rate reached the row")
        end
        dm.SetValueText(plain, TYPE.DamageDone, TOTAL, RATE, SHARE, false)
        local before = formats + defaults
        checks, instructions = 0, 0
        debug.sethook(Trace, "", 1)
        dm.SetValueText(plain, TYPE.DamageDone, TOTAL, RATE, SHARE, false)
        debug.sethook()
        assert(formats + defaults == before and checks == 3, "public paint repeated work or missed a guard")
        assert(instructions > 0 and instructions <= 89, "unchanged public row cost " .. instructions)
    end
    for _, english in ipairs({ false, true, false }) do
        dm.M.config = { englishNumbers=english }
        dm.ConfigureAbbreviation()
        local currentBuilds = builds
        local prefix = english and "enUS" or "default"
        assert(Reveal(captured(rate)) == prefix .. "1250", "stale formatter captured before a settings change")
        for _, fmt in ipairs({ FORMAT.PARENTHESES, FORMAT.BAR, FORMAT.CUSTOM, FORMAT.COLUMNS }) do
            dm.M.style = { numberFormat=fmt }
            dm.BuildValuePlan(dm.M.style)
            local sample = Row()
            sample.columns = fmt == FORMAT.COLUMNS
            sample.rateText, sample.percentText = Row().valueText, Row().valueText
            local before, tags = formats + defaults, tagChecks
            checks, instructions = 0, 0
            debug.sethook(Trace, "", 1)
            dm.SetValueText(sample, TYPE.DamageDone, total, rate, SHARE, false)
            debug.sethook()
            assert(checks == 2, "repeated a secret test for total or rate: " .. checks)
            assert(tagChecks - tags == (english and 2 or 1), "unexpected Quantity checks")
            assert(formats + defaults == before + 2 and builds == currentBuilds, "row rebuilt or repeated formatting")
            if fmt == FORMAT.PARENTHESES then
                assert(sample.valueText.shown == prefix .. "12345 (" .. prefix .. "1250)")
                -- 105 / 136 instructions before style selection and flag reuse.
                assert(instructions > 0 and instructions <= (english and 90 or 80), "row cost " .. instructions)
            end
        end
    end
    dm.M.config.englishNumbers = true
    dm.ConfigureAbbreviation()
    dm.M.style = { numberFormat=FORMAT.PARENTHESES }
    local sample = Row()
    dm.SetValueText(sample, TYPE.Dps, total, Quantity(1250), SHARE, false)
    assert(sample.valueText.shown == "1.2K (enUS12345)")
    dm.SetValueText(sample, TYPE.Hps, Quantity(12345), rate, SHARE, false)
    assert(sample.valueText.shown == "enUS1250 (12K)")
    dm.SetValueText(sample, TYPE.DamageDone, 12345, 1250, SHARE, false)
    assert(sample.valueText.shown == "12K (1.2K)")
    local before = formats + defaults
    instructions = 0
    debug.sethook(Trace, "", 1)
    dm.SetValueText(sample, TYPE.DamageDone, 12345, 1250, SHARE, false)
    debug.sethook()
    assert(instructions > 0 and instructions <= 65 and formats + defaults == before, "unchanged row cost " .. instructions)

    -- The target tooltip prints the amount and share even in DPS mode.
    dm.UnitIcon, dm.SetBar = function() end, function() end
    sample.styleGen = dm.M.styleGen
    checks = 0
    dm.PaintGroup(sample, { amount=1250 }, 2500, 2500, 10, TYPE.Dps, true)
    assert(sample.valueText.shown == "1.2K 50%" and checks == 2, "hover rechecked an amount or lost its share")
end
CheckRowBudget()

-- 71601 separates permission to format a number from permission to paint its bar.
do
    local oldClient, oldInterpolation, oldTag = NS.Client, Enum.StatusBarInterpolation, Enum.SecretTag
    local caps, maximum, amount, label, hiddenValue = { Scalar = 2, Format = 8 }, Secret(2000), Secret(1300), Quantity(1234), Secret(99)
    NS.Client = { requiresQuantityTag = true, SecretCaps = caps, HasSecretCaps = function(value, cap)
        assert(IsSecret(value))
        if cap == caps.Scalar then return rawequal(value, maximum) or rawequal(value, amount) end
        assert(cap == caps.Format)
        return rawequal(value, label)
    end }
    Enum.StatusBarInterpolation, Enum.SecretTag = { ExponentialEaseOut = 1 }, nil
    local dm = NewMeter()
    dm.M.config = { englishNumbers = false }
    dm.ConfigureAbbreviation()
    assert(Reveal(dm.Abbreviate(label)) == "1,2 Tsd.", "Format value lost its localized abbreviation")
    local before = formats + defaults
    assert(rawequal(dm.Abbreviate(amount), amount) and rawequal(dm.AbbreviateInteger(hiddenValue), hiddenValue))
    assert(before == formats + defaults, "opaque or Scalar-only value reached a number formatter")
    for _, smooth in ipairs({ false, true }) do
        local bar = {}
        function bar:SetMinMaxValues(_, high) self.high = high end
        function bar:SetValue(value) self.value = value end
        local sample = { bar = bar }
        dm.UseBarFill(smooth)
        dm.SetBar(sample, maximum, amount, false, 2)
        assert(rawequal(bar.high, maximum) and rawequal(bar.value, amount), "qualified Scalar bar lost")
        dm.SetBar(sample, maximum, label, true, 2)
        assert(bar.high == 1 and not IsSecret(bar.value), "Format-only amount bypassed rank fallback")
        dm.SetBar(sample, hiddenValue, amount, true, 1)
        assert(bar.high == 1 and bar.value == 1, "opaque maximum reached bar")
        dm.SetBar(sample, 1500, 900, false, 1)
        assert(bar.high == 1500 and bar.value == 900, "public bar failed to recover")
    end
    NS.Client, Enum.StatusBarInterpolation, Enum.SecretTag = oldClient, oldInterpolation, oldTag
end

meter.M.inCombat, meter.M.available = true, true
local win = { sessionType=meter.CURRENT, meterType=TYPE.Deaths }
local time, feign = 19, true
local row = { deathTimeSeconds=Secret(1), deathRecapID=37 }
local hunter = {sourceGUID="h", classFilename="HUNTER", deathRecapID=0}
local session = {combatSources={row,hunter}}
C_DamageMeter = {GetSessionDurationSeconds=function() return time end, GetCombatSessionFromType=function() return session end}
assert(meter.DeathSecond(win, row) == -21)
time = 23
assert(meter.DeathSecond(win, row) == -21, "estimated time must not advance every frame")
meter.ClearDeaths()
assert(meter.DeathSecond(win, row) == -25)
win.sessionID = 5
assert(meter.DeathSecond(win, row) == -1, "historical time cannot be estimated")
win.sessionID = nil
S.PublicText=function(value) if not IsSecret(value) and type(value)=="string" then return value end end
UnitTokenFromGUID = function() return "party1" end
UnitGUID = function() return "h" end
UnitIsFeignDeath = function() return feign end
assert(#meter.FetchSession(win).combatSources == 1 and #session.combatSources == 2)
feign = Secret(true)
assert(meter.FetchSession(win) == session, "unknown feign status must retain the native row")
feign, hunter.deathRecapID = true, 42
assert(meter.FetchSession(win) == session, "never discard real death recaps")
print("Damage meter legacy and 12.2 formats, secret tag fallback and memo passed")
