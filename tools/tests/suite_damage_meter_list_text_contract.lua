local root = assert(arg[1])
-- The list owns the visibility switches. A hidden label must do no work,
-- even when a protected value cannot use the ordinary unchanged-value memo.
MSUF_DM_FEATURE_TESTS = true
dofile(root .. "/tools/tests/suite_damage_meter_contract.lua")
local f = assert(MSUF_DM_FIXTURE)
local D, M, S, api = f.D, f.M, f.S, f.api
f.SetCombat(false)
f.SetZone("none")
f.Event("PLAYER_REGEN_ENABLED")
api.empty, api.secret = false, false
assert(S.SetMany("damageMeter", { enabled = true, windowCount = 1, w1Type = 1, w1Session = 1,
    visibility = D.VISIBILITY.ALWAYS, rank = true, showRealm = false, showNames = true, showValues = true }))
local win = D.windows[1]
local row = win.rows[1]
local names, values, short, numbers
local abbreviate, ambiguate = AbbreviateNumbers, Ambiguate
AbbreviateNumbers = function(...) numbers = numbers + 1; return abbreviate(...) end
Ambiguate = function(...) short = short + 1; return ambiguate(...) end
local function Observe(text, isName)
    local function Watch(method)
        local write = text[method]
        text[method] = function(...)
            if isName then names = names + 1 else values = values + 1 end
            return write(...)
        end
    end
    Watch("SetText")
    Watch("SetFormattedText")
end
local function Reset() names, values, short, numbers = 0, 0, 0, 0 end
Reset()
Observe(row.nameText, true)
Observe(row.valueText, false)
local source = { classFilename = "MAGE", specIconID = 0, name = f.Secret("name"),
    totalAmount = f.Secret("total"), amountPerSecond = f.Secret("rate"), deathTimeSeconds = 43 }
local session = { maxAmount = f.Secret("max"), totalAmount = f.Secret("sum") }
local function Check(format, showNames, showValues)
    assert(S.SetMany("damageMeter", { numberFormat = format, showNames = showNames, showValues = showValues }))
    if row.rateText and not row.observedColumns then
        Observe(row.rateText, false)
        Observe(row.percentText, false)
        row.observedColumns = true
    end
    local before = row.bar.valueWrites or 0
    Reset()
    D.PaintSource(row, source, 2, session, win)
    assert((row.bar.valueWrites or 0) > before and row.rank == 2, "text switches suppressed bar or rank")
    assert(short == (showNames and 1 or 0) and names == short, "hidden name work or missing visible name")
    assert(numbers == (showValues and 2 or 0), "unexpected number formatting count: " .. numbers)
    assert((values > 0) == showValues, "hidden value write or missing visible value")
end
for _, format in ipairs({ D.VALUE_FORMAT.PARENTHESES, D.VALUE_FORMAT.CUSTOM, D.VALUE_FORMAT.COLUMNS }) do
    Check(format, true, false)
    Check(format, false, true)
    Check(format, false, false)
    Check(format, true, true)
end
assert(S.SetMany("damageMeter", { showValues = false, showNames = false, numberFormat = D.VALUE_FORMAT.PARENTHESES }))
win.meterType = D.TYPE.Deaths
Reset()
D.PaintSource(row, source, 3, session, win)
assert(row.full and row.rank == 3 and values == 0 and names == 0, "hidden death time or missing death bar")
-- The settings refresh itself must repaint the current public data.
win.meterType = D.TYPE.DamageDone
api.roster[1].name = "Updated-Realm"
api.roster[1].total = 54321
Reset()
assert(S.SetMany("damageMeter", { showValues = true, showNames = true }))
assert(names > 0 and values > 0 and row.rawName == "Updated-Realm" and row.mA == 54321,
    "restoring text waited for a later event or reused stale content")
print("Damage meter list text: independent switches, secret values, ranks, death time and immediate restore passed")
