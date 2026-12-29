local root = assert(arg[1], "repository root required")
-- The options page's sample fight on the meter windows on the screen (Preview.lua
-- S.DamageMeterPreview, S.DamageMeterTickMenuPreview): All windows puts every configured
-- window on it, Window N only that window; the menu sample's tick moves them on the same
-- clock; combat, the page hiding, a lower window count and switching the module off end it.
-- Interrupts and Dispels count small whole numbers of the same fight.
MSUF_DM_FEATURE_TESTS = true
dofile(root .. "/tools/tests/suite_damage_meter_contract.lua")
local f = assert(MSUF_DM_FIXTURE)
local D, S, M, api = f.D, f.S, f.M, f.api
local function Settings(values) assert(S.SetMany("damageMeter", values)) end
f.SetCombat(false)
f.SetZone("none")
f.SetGroup(false)
api.secret, api.empty, api.duration = false, false, 42
Settings({ enabled = true, windowCount = 2, visibility = 1, w1Type = 1, w2Type = 1, w1Session = 1, w2Session = 1,
    w2LoadVisibility = 6, showPlayer = false, combatTime = true, headerTimer = true, numberFormat = 3, percent = false })
local one, two = D.windows[1], D.windows[2]
assert(one.shown and not (two and two.shown), "Window 2 set to Never is shown")
local menu = assert(S.DamageMeterDrawMenuPreview(CreateFrame("Frame", nil, UIParent), 1))
local paints, paint = 0, D.Paint
D.Paint = function(...)
    paints = paints + 1
    return paint(...)
end
local function Value(win) return win.rows[1].valueText.text end
local function Tick(seconds, elapsed)
    local before, fetches = paints, api.fetch
    S.DamageMeterTickMenuPreview(menu, seconds, elapsed)
    assert(api.fetch == fetches, "a sample tick fetched live data")
    return paints - before
end

-- All windows: every configured window, Never included, fetches the sample fight; a due tick
-- moves the rows of both on the menu sample's clock, a tick within the Update interval does not.
local fetches = api.fetch
assert(S.DamageMeterPreview(true) and M.preview == true, "All windows was refused")
two = D.windows[2]
assert(api.fetch == fetches, "the sample windows fetched live data")
for _, win in ipairs({ one, two }) do
    assert(win.shown and win.previewed and D.IsSample(win.session) and D.IsSample(D.FetchSession(win)),
        "All windows left a window on live data")
    assert(win.timer.text == "(1:35)", "the sample clock does not start where the menu sample starts")
end
local still = Value(one)
assert(Tick(105, 10) == 2, "a due tick did not repaint both sample windows")
assert(Value(one) ~= still and Value(two) == Value(one) and Value(menu) == Value(one),
    "the windows on the screen do not show the menu sample's fight")
assert(one.timer.text == "(1:45)" and two.timer.text == "(1:45)", "the header clocks did not tick with the sample")
local moved = Value(one)
assert(Tick(105.5, 10.5) == 0 and Value(one) == moved, "the sample repainted within the Update interval")
assert(Tick(116, 21) == 2 and Value(one) ~= moved and one.timer.text == "(1:56)", "a later tick did not move the sample")

-- Window 2: only Window 2 shows the sample (shown although set to Never); Window 1 is live.
fetches = api.fetch
assert(S.DamageMeterPreview(2) and M.preview == 2, "Window 2 was refused")
assert(api.fetch == fetches + 1 and not one.previewed and not D.IsSample(one.session) and one.timer.text == "(0:42)",
    "Window 1 did not return to live data")
assert(two.shown and two.previewed and D.IsSample(two.session), "Window 2 is not on the sample")
assert(Tick(130, 35) == 1 and two.timer.text == "(2:10)" and one.timer.text == "(0:42)",
    "a tick repainted the live window or did not move Window 2")
Settings({ w2HideHeaderTimer = true })
assert(two.timer.text == "" and one.timer.text == "(0:42)", "window 2 opt-out leaked into the live clock")
assert(Tick(132, 37) == 1 and two.timer.text == "", "the sample tick restored a hidden clock")
Settings({ w2HideHeaderTimer = false })
Settings({ windowCount = 1 })
assert(not M.preview and not two.shown and not two.previewed, "the preview outlived its window")
Settings({ windowCount = 2 })
assert(not two.shown, "Window 2 came back on the sample")

-- Combat start ends the sample for every window and refuses a new one.
assert(S.DamageMeterPreview(true))
f.SetCombat(true)
f.Event("PLAYER_REGEN_DISABLED")
assert(not M.preview and not one.previewed and not two.previewed and not two.shown and not D.IsSample(one.session),
    "combat did not end the sample")
assert(S.DamageMeterPreview(2) == false and not M.preview, "the sample started in combat")
assert(Tick(140, 45) == 0 and one.timer.text ~= "(2:20)", "a tick moved a window in combat")
f.SetCombat(false)
f.Event("PLAYER_REGEN_ENABLED")

-- The page hiding (the motion driver's rest) ends it the same way; later ticks touch nothing.
assert(S.DamageMeterPreview(true) and two.shown)
fetches = api.fetch
assert(S.DamageMeterPreview(false) and not M.preview and api.fetch > fetches, "hiding the page did not repaint live")
assert(not one.previewed and not two.previewed and not two.shown and not D.IsSample(one.session),
    "hiding the page left a window on the sample")
local clock = one.timer.text
assert(Tick(160, 65) == 0 and one.timer.text == clock, "a tick reached the windows after the page hid")

-- Interrupts beside damage: the same players and clock count what Edit Mode's sample counts
-- (D.SampleCount), the leader one more every few seconds; damage keeps its amounts. The menu
-- sample and its breakdown count the same way.
Settings({ w2Type = D.TYPE.Interrupts + 1 })
assert(S.DamageMeterPreview(true) and Tick(95, 0) == 2, "the sample did not restart at 1:35")
local function Amounts(win)
    local list = {}
    for i, source in ipairs(win.session.combatSources) do list[i] = source.totalAmount end
    return table.concat(list, " ")
end
local function Menu(index, details)
    return S.DamageMeterDrawMenuPreview(CreateFrame("Frame", nil, UIParent), index, details)
end
assert(rawequal(two.session, D.previewCounts) and D.IsSample(D.FetchSession(two)), "the Interrupts window fetched amounts")
assert(Amounts(two) == "13 11 9 7 5" and Value(two) == "13", "Interrupts did not start at small counts: " .. Amounts(two))
assert(Amounts(one):find("^125000 107000 "), "the damage window's amounts changed: " .. Amounts(one))
-- The breakdown sample: the top player's spells, the largest 40 % of the player's total.
local function TopSpell(win) return win.bdRows[1].bar.value end
assert(TopSpell(Menu(2, true)) == 5 and TopSpell(Menu(1, true)) == 50000,
    "the breakdown sample does not count Interrupts or show the top player's damage spells")
assert(Tick(125, 30) == 2 and Amounts(two) == "17 15 11 10 6" and Value(two) == "17" and Value(Menu(2)) == "17",
    "the counts did not grow with the clock: " .. Amounts(two))
assert(Amounts(one):find("^540350 500000 "), "the damage window's amounts changed: " .. Amounts(one))
assert(S.DamageMeterPreview(false) and not two.previewed and not two.shown, "the Interrupts window stayed on the sample")
-- Show only my spells: the windows on the screen show the menu sample's spells, not the last fight's.
Settings({ w1OwnSpells = true, w2OwnSpells = true })
local function Spell(win) return win.bdRows[1].nameText.text .. " " .. win.bdRows[1].valueText.text end
local live, reads = Spell(one), api.source
assert(S.DamageMeterPreview(true) and Tick(140, 45) == 2)
assert(Spell(one) == Spell(Menu(1)) and Spell(two) == Spell(Menu(2)) and Spell(one) ~= live,
    "My spells on the screen is not the menu sample: " .. Spell(one) .. ", " .. Spell(two))
assert(api.source == reads, "the sample read live spells")
assert(S.DamageMeterPreview(false) and Spell(one) == live and api.source > reads, "My spells did not return to live data")
Settings({ w1OwnSpells = false, w2OwnSpells = false, w2Type = 1 })

-- Sample players carry the player's realm on the screen too: Show server names shows it, off
-- D.Short drops it. Edit Mode's sample players carry it the same way (threat: the threat contract).
assert(S.DamageMeterPreview(true))
Settings({ showRealm = true })
assert(one.rows[1].nameText.text:find("^Player %d%-Realm$"), "the screen sample hid the realm: " .. one.rows[1].nameText.text)
Settings({ showRealm = false })
assert(one.rows[1].nameText.text:find("^Player %d$"), "the screen sample showed the realm while off")
assert(S.DamageMeterPreview(false))
local editMode = D.Sample(D.TYPE.DamageDone).combatSources[1]
assert(editMode.name == "WARRIOR-Realm" and D.Short(editMode.name) == "WARRIOR", "an Edit Mode sample player has no realm")

-- The local identity belongs to the player, even when the order changes or the sample repeats classes.
Settings({ markSelf = true, showPlayer = true, totalRow = false, w1Height = 220, w2Type = D.TYPE.Dispels + 1 })
local stage = CreateFrame("Frame", nil, UIParent)
local function CheckMarker(win, rank)
    local sources = (win.sampleFight or win.session).combatSources
    for i, source in ipairs(sources) do
        assert((source.isLocalPlayer == true) == (i == rank) and (i ~= rank or source.rank == 3), "wrong local sample player at rank " .. i)
        local marker = win.rows[i].marker
        assert((marker and marker:IsShown() or false) == (i == rank), "wrong sample highlight at rank " .. i)
    end
end
assert(S.DamageMeterPreview(true))
Tick(95, 0)
CheckMarker(one, 3)
CheckMarker(two, 3)
CheckMarker(S.DamageMeterDrawMenuPreview(stage, 1, false, "looks"), 3)
CheckMarker(S.DamageMeterDrawMenuPreview(stage, 1, false, "raid"), 3)
local sample = S.DamageMeterDrawMenuPreview(stage, 1)
CheckMarker(sample, 3)
assert(S.DamageMeterTickMenuPreview(sample, 155, 60))
CheckMarker(sample, 4)
CheckMarker(one, 4)
Settings({ w1Height = 70, barHeight = 18, barSpacing = 1, headerHeight = 22, w1Type = D.TYPE.Interrupts + 1 })
Tick(95, 0)
local pinned = one.rows[2]
assert(one.capacity == 2 and pinned.index == 3 and pinned.sepShown and pinned.marker:IsShown(), "missing sample pin")
Settings({ showPlayer = false })
assert(pinned.index == 2 and not pinned.sepShown and not pinned.marker:IsShown(), "stale sample pin")
Settings({ showPlayer = true, markSelf = false })
assert(pinned.index == 3 and pinned.sepShown and not pinned.marker:IsShown(), "pin depends on highlight")
assert(S.DamageMeterPreview(false))

-- A scale-only variant keeps offsets in base units. The Screen marker follows
-- the live bottom-right corner, but its size still follows the displayed zoom.
do
    local page = { S = S, Suite = f.NS, PreviewCanvas = { Anchor = function() end } }
    for _, suffix in ipairs({ "Editor", "" }) do
        assert(loadfile(root .. "/MSUF_Suite_Options/Pages/DamageMeter/DamageMeterPreview" .. suffix .. ".lua"))("options", page)
    end
    local function Upvalue(fn, name)
        for i = 1, 60 do
            local key, value = debug.getupvalue(fn, i)
            if key == name then return value end
        end
        error(name)
    end
    local paint = Upvalue(Upvalue(page.BuildMeterMenuPreview, "Paint"), "PaintScreen")
    local screen = CreateFrame("Frame", nil, UIParent)
    local marker = CreateFrame("Frame", nil, screen)
    marker.position, marker.fill, marker.offsetPrefix = CreateFrame("Frame", nil, screen), marker:CreateTexture(), "screenWindow"
    screen.window, screen.timer = marker, CreateFrame("Frame", nil, screen)
    local preview = { screen = screen, availableWidth = 400, selected = function() return 1 end }
    Settings({ w1AnchorWindow = 1, w1Scale = 100, w1X = -300, w1Y = 140, w1Width = 400, w1Height = 170, timer = false })
    local c = M.config
    local function Check(scale, explicit, inherited)
        c.w1Scale, c.w1X, c.w1Y = scale, explicit and -220 or -300, explicit and 100 or 140
        M:ApplyVariantOffsets(function(_, x) if x == "w1X" then return explicit, inherited end end)
        S.Apply("damageMeter", true)
        paint(preview, S.DamageMeterDrawMenuPreview(stage, 1))
        local mapScale = screen:GetWidth() / UIParent:GetWidth()
        local point, live = marker.position.points[1], one.frame.points[1]
        local x, y = (point[4] - screen:GetWidth()) / mapScale, point[5] / mapScale
        assert(marker.clampedX == 0 and marker.clampedY == 0)
        assert(math.abs(x - live[4] * one.cfgScale) < 1 and math.abs(y - live[5] * one.cfgScale) < 1,
            ("Screen marker at %.2f,%.2f diverged from window at %.2f,%.2f"):format(x, y, live[4] * one.cfgScale, live[5] * one.cfgScale))
        assert(math.abs(marker.position:GetWidth() - math.max(84, 400 * mapScale * scale / 100)) < .001)
        assert(math.abs(marker.positionScale / mapScale - (inherited and 1 or scale / 100)) < .001)
        assert(c.w1X == (explicit and -220 or -300) and c.w1Y == (explicit and 100 or 140))
    end
    Check(100)
    Check(150, false, true)

    -- Dropdown trials reuse one draft. Changing its position replaces the inherited pair.
    local draft = {}
    for key, value in pairs(c) do draft[key] = value end
    local function DraftX()
        paint(preview, S.DamageMeterDrawMenuPreview(stage, 1, false, nil, draft))
        return (marker.position.points[1][4] / screen:GetWidth() - 1) * UIParent:GetWidth()
    end
    draft.w1Scale = 125
    assert(math.abs(DraftX() + 300) < .001)
    draft.w1X = -160
    assert(math.abs(DraftX() + 200) < .001 and c.w1X == -300)
    draft.w1X = 80
    assert(math.abs(DraftX()) < .001 and math.abs(marker.clampedX + 80) < .001)
    assert(c.w1Scale == 150 and c.w1X == -300 and c.w1Y == 140)

    Check(50, false, true)
    Check(150, true)
    Check(100)
end

-- Switching the module off ends it.
assert(S.DamageMeterPreview(2))
Settings({ enabled = false })
assert(not M.preview and not two.previewed, "the module switched off on the sample")
D.Paint = paint
print("Damage meter screen sample: All windows, one window, shared clock, combat, page hide, window count, counts and module off passed")
