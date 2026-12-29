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
-- In a raid most players share one count of Interrupts: they keep their rows while it stays the same.
Settings({ w1Type = D.TYPE.Interrupts + 1, w1RaidRows = 12 })
local crowd, names = S.DamageMeterDrawMenuPreview(stage, 1, false, "raid"), {}
for elapsed = 0, 12, 1.5 do
    S.DamageMeterTickMenuPreview(crowd, 95 + elapsed, elapsed)
    for rank = 7, 12 do
        local player = crowd.sampleFight.combatSources[rank]
        assert(player.totalAmount == 1, "rank " .. rank .. " no longer counts one")
        names[rank] = names[rank] or crowd.rows[rank].nameText.text
        assert(crowd.rows[rank].nameText.text == names[rank] and player.rank == rank,
            ("players with the same count changed rows %.1f s into the sample: %s on row %d"):format(elapsed, player.name, rank))
    end
end
S.DamageMeterTickMenuPreview(crowd, 95, 0)
Settings({ w1Type = 1, w1RaidRows = 0 })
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
    local page = { S = S, Suite = f.NS, PreviewCanvas = { Anchor = function() end }, catalog = S.catalog,
        Tr = function(text) return text end, Combat = function() return false end, SetMany = S.SetMany,
        Get = function(id, key) return S.Config(id)[key] end, DamageMeterWindow = { OwnTab = function() return true end } }
    page.HM = { SkipHistoryCheckpoint = function() end }
    IsShiftKeyDown = function() return false end
    for _, suffix in ipairs({ "Editor", "Meta", "Geometry", "" }) do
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
    -- The grips belong to the Window view: they work before the Screen view was ever painted.
    local function Resize(scale, explicit)
        -- The page's resize grips keep the window's top left in either unit, as its own grip does.
        local function Corner()
            local anchor, zoom = one.frame.points[1], one.cfgScale
            return (anchor[4] - one.frame.width) * zoom, (anchor[5] + one.frame.height) * zoom
        end
        preview.win = S.DamageMeterDrawMenuPreview(stage, 1)
        local left, top = Corner()
        local spec = page.DamageMeterPreviewGeometry.Spec(preview, { metaId = "body", IsVisible = function() return true end })
        assert(spec.write(500, 210) and c.w1Width == 500 and c.w1Height == 210)
        local newLeft, newTop = Corner()
        assert(math.abs(newLeft - left) <= 1 and math.abs(newTop - top) <= 1,
            ("the grips at %d%% moved the top left by %.1f, %.1f"):format(scale, newLeft - left, newTop - top))
        Settings({ w1X = explicit and -220 or -300, w1Y = explicit and 100 or 140, w1Width = 400, w1Height = 170 })
    end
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
        Resize(scale, explicit)
    end
    Check(100)
    c.w1Scale = 150
    M:ApplyVariantOffsets(function(_, x) if x == "w1X" then return false, true end end)
    S.Apply("damageMeter", true)
    S.DamageMeterDrawMenuPreview(stage, 1).previewOffsetScale = nil
    Resize(150)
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

    -- Loaded only for the menu: no frame has yet inherited the variant's base unit.
    Settings({ enabled = false })
    local variants, recording, explicit, reads = f.NS.ProfileVariants, false, false, 0
    f.NS.ProfileVariants = {
        IsRecording = function() return recording end,
        InitialMeterScale = function(keys, target)
            if keys ~= D.KEYS[1] then return end
            reads = reads + 1
            assert(target == 1.5, "the resolver needs the profile zoom, even for a draft")
            return 1, explicit
        end,
    }
    local function Screen(x, y, unit, trial)
        preview.win = S.DamageMeterDrawMenuPreview(stage, 1, false, nil, trial)
        paint(preview, preview.win)
        local map, point = screen:GetWidth() / UIParent:GetWidth(), marker.position.points[1]
        assert(math.abs((point[4] - screen:GetWidth()) / map - x) < .001 and math.abs(point[5] / map - y) < .001,
            "Screen marker diverged from the expected placement")
        assert(math.abs(marker.positionScale / map - unit) < .001, "wrong saved offset unit")
        return map
    end
    Screen(-300, 140, 1)
    assert(reads == 0, "a placed window without zoom queried the journal")
    D.windows[1], c.w1Scale = nil, 150
    local function WindowTrials()
        local trial = f.NS.CopyValue(c)
        for _, color in ipairs({ "112233", "445566" }) do
            trial.bgColor = color
            S.DamageMeterDrawMenuPreview(stage, 1, false, nil, trial, "bgColor")
        end
        S.DamageMeterDrawMenuPreview(stage, 1)
    end
    S.DamageMeterDrawMenuPreview(stage, 1, false, "looks")
    S.DamageMeterDrawMenuPreview(stage, 1, false, "raid", f.NS.CopyValue(c))
    assert(reads == 0, "Looks or installer sample resolved Screen offsets")
    WindowTrials()
    assert(reads == 0, "window color trials resolved Screen offsets")
    local layout = D.StyleWindowLayout
    D.StyleWindowLayout = function() error("opening Screen rebuilt an unchanged layout") end
    Screen(-300, 139.5, 1)
    Screen(-300, 139.5, 1)
    D.StyleWindowLayout = layout
    assert(reads == 1 and not D.windows[1] and not M.active and c.w1X == -300 and c.w1Y == 140)

    draft = f.NS.CopyValue(c)
    draft.w1Scale = 125
    Screen(-300, 140, 1, draft)
    draft.w1X = -160
    Screen(-200, 175, 1.25, draft)
    local before = reads
    explicit = true
    WindowTrials()
    assert(reads == before, "returning to Window queried the journal")
    Screen(-450, 210, 1.5)
    Screen(-450, 210, 1.5)
    assert(reads == before + 1, "an empty projection must also be cached")
    explicit, recording = false, true
    before = reads
    Screen(-450, 210, 1.5, c)
    assert(reads == before, "recording queried the journal")
    recording = false
    local map = Screen(-300, 139.5, 1)

    -- Supply the kit's delta to the editor's press and commit callbacks.
    local editor = page.MeterPreviewEditor
    preview.viewport = screen
    page.DamageMeterPreviewMeta = { HANDLES = {} }
    page.Get = function(id, key) return S.Config(id)[key] end
    page.catalog, page.SetMany, page.Combat = S.catalog, S.SetMany, f.NS.InCombat
    page.ProfileGuard = function() return function() return true end end
    local function Drag(dx, dy)
        Upvalue(editor.Build, "Dragged")(preview, marker, "press", false, true)
        local token = marker.dragToken
        local unit = screen:GetEffectiveScale() / token.scale
        assert(Upvalue(editor.Handle, "Write")(preview, marker, token.x + dx * unit, token.y + dy * unit, true))
        marker.dragToken = nil
    end
    Drag(30 * map, 0)
    assert(c.w1X == -270 and c.w1Y == 140 and not D.windows[1] and not M.active)
    Screen(-270, 139.5, 1)
    Settings({ enabled = true })
    local placed = assert(D.windows[1])
    local point = placed.frame.points[1]
    assert(placed.cfgScale == 1.5 and math.abs(point[4] * placed.cfgScale + 270) < 1 and math.abs(point[5] * placed.cfgScale - 139.5) < 1)

    -- Equal settings, different profile: the old frame's inherited unit no longer applies.
    Settings({ enabled = false })
    before = reads
    Screen(-270, 139.5, 1)
    assert(reads == before)
    local other = f.NS.CopyValue(c)
    f.NS.DB.suite.modules.damageMeter, explicit = other, true
    Screen(-405, 210, 1.5)
    assert(M.config == other and placed.placedConfig == c and placed.zoomOffsetScale == 1)
    f.NS.DB.suite.modules.damageMeter, f.NS.ProfileVariants, D.windows[1] = c, variants, one
    c.w1Scale, c.w1X = 100, -300
    Settings({ enabled = true })

    -- A 200% base at 50% zoom can hit the catalog limits before the map clips the marker.
    local width, height, available = UIParent:GetWidth(), UIParent:GetHeight(), preview.availableWidth
    UIParent:SetSize(3200, 1800)
    preview.availableWidth = 320
    local function ZoomFrom(base)
        M:ApplyVariantOffsets()
        Settings({ w1Scale = base, w1X = -1200, w1Y = 200, w1Width = 260 })
        c.w1Scale = 50
        M:ApplyVariantOffsets(function(_, x) if x == "w1X" then return false, true end end)
        S.Apply("damageMeter", true)
    end
    ZoomFrom(200)
    for _, origin in ipairs({ -1200, -1000 }) do
        if origin ~= c.w1X then Settings({ w1X = origin }) end
        Screen(-2000, 400, 2)
        Drag(20, 0)
        assert(c.w1X == -900 and c.w1Y == 200, "drag jumped back at the horizontal catalog limit")
        Screen(-1800, 400, 2)
    end
    -- Real group capture, follow and commit. Either the free timer or the window can lead.
    do
        local cursor, shift = GetCursorPosition, IsShiftKeyDown
        local px, py, writes = 0, 100, 0
        GetCursorPosition = function() return px, py end
        IsShiftKeyDown = function() return false end
        page.Tr = function(s) return s end
        page.WithHistory = function(_, _, fn) return fn() end
        page.SetMany = function(id, values)
            writes = writes + 1
            return S.SetMany(id, values)
        end
        assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewGroup.lua"))("options", page)
        assert(loadfile(root .. "/MSUF_Suite/Core/PreviewKit.lua"))("MSUF_Suite", f.NS)
        local kit, timer = f.NS.PreviewKit, screen.timer
        local group, dragged = Upvalue(editor.Build, "MeterGroup"), Upvalue(editor.Build, "Dragged")
        preview.kit = kit.Handles(kit.NewHost(nil, { frame = screen }), {
            group = group(preview), keys = false, pixels = true, threshold = 2,
            drag = function(...) dragged(preview, ...) end,
        })
        preview.handles = preview.kit.list
        preview.snapper = { Begin = function() end, End = function() end }
        timer.position, timer.fill, timer.offsetPrefix = CreateFrame("Frame", nil, screen), timer:CreateTexture(), "screenTimer"
        page.DamageMeterPreviewMeta.HANDLES.screenWindow = { window = true }
        for _, h in ipairs({ marker, timer }) do
            h.metaId = h.offsetPrefix
            function h:EnableKeyboard() end
            function h:GetNumPoints() return #self.points end
            function h:GetPoint(i) return unpack(self.points[i]) end
            editor.Handle(preview, h, h.position, h.offsetPrefix, h.metaId, h == timer and "floatingTimer" or "window")
            h:SetPoint("CENTER", h.position, "CENTER", 0, 0)
        end
        for _, lead in ipairs({ marker, timer }) do
            Settings({ w1X = -1200, w1Y = 900, timer = true, timerAnchor = 1, timerX = 0, timerY = 0 })
            Screen(-2000, 1500, 2)
            preview.kit:Ungroup(true)
            preview.kit:Select(lead == timer and marker or timer)
            assert(preview.kit:Toggle(lead))
            writes = 0
            lead:GetScript("OnMouseDown")(lead, "LeftButton")
            assert(preview.kit.drag.group and #preview.kit.drag.group == 2)
            px = px + 20
            lead:GetScript("OnUpdate")(lead)
            assert(marker.points[1][4] == 20 and timer.points[1][4] == 20)
            lead:GetScript("OnMouseUp")(lead, "LeftButton")
            assert(c.w1X == -900 and c.w1Y == 900 and c.timerX == 200 and c.timerY == 0, "group lost the clipped window origin")
            assert(writes == 1, "screen group needs a single settings write")
            Screen(-1800, 1500, 2)
            assert(math.abs(timer.position.points[1][4] - 180) < .001)
            Settings({ w1X = -1200, timerX = 0 })
            Screen(-2000, 1500, 2)
            assert(preview.kit:Nudge(2, 0))
            assert(c.w1X == (lead == timer and -1199 or -1198), "keyboard nudge consumed the drag correction")
        end
        -- The timer leads. Alt bypasses edge snapping, but the kit still rounds the lead delta.
        assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewSnap.lua"))("options", page)
        local alt = IsAltKeyDown
        IsAltKeyDown = function() return true end
        page.PreviewSnap.Enabled = function() return true end
        function timer:GetRect() return 180, 97, 24, 22 end
        function marker:GetRect() return 60, 180, 84, 22 end
        preview.snapper = page.PreviewSnap.New({ layer = screen, targets = function() return { marker } end })
        preview.kit.opts.snap = function(_, dx, dy, scale) return preview.snapper:Apply(dx, dy, scale) end
        preview.availableWidth = 384
        Settings({ w1X = -1200, w1Y = 900, timerX = 0, timerY = 0 })
        Screen(-2000, 1500, 2)
        writes = 0
        timer:GetScript("OnMouseDown")(timer, "LeftButton")
        assert(preview.kit.drag.group and #preview.kit.drag.group == 2)
        py = py - 2
        timer:GetScript("OnUpdate")(timer)
        assert(math.abs(marker.points[1][5] + 2.04) < .001 and math.abs(timer.points[1][5] + 2.04) < .001)
        timer:GetScript("OnMouseUp")(timer, "LeftButton")
        assert(c.w1Y == 742 and c.timerY == -17, "rounding the follower hid a two-pixel drag at the catalog limit")
        assert(writes == 1 and c.w1X == -1200 and c.timerX == 0)
        Screen(-2000, 1484, 2)
        assert(math.abs(timer.position.points[1][5] - 105.96) < .001)
        -- Exact pixel travel must survive the round trip through a large, clipped origin.
        preview.availableWidth = 320
        ZoomFrom(150)
        local function TimerDrag(scale, pixels, drawn, timerX, savedX, shownX)
            screen.fixtureScale, marker.fixtureScale, timer.fixtureScale = scale, scale, scale
            Settings({ w1X = -1500, timerX = 0, timerY = 0 })
            Screen(-2000, 300, 1.5)
            writes = 0
            timer:GetScript("OnMouseDown")(timer, "LeftButton")
            assert(preview.kit.drag.group and #preview.kit.drag.group == 2)
            px = px + pixels
            timer:GetScript("OnUpdate")(timer)
            assert(math.abs(marker.points[1][4] * scale - drawn) < 1e-9 and math.abs(timer.points[1][4] * scale - drawn) < 1e-9)
            timer:GetScript("OnMouseUp")(timer, "LeftButton")
            assert(c.w1X == savedX and c.timerX == timerX, "fractional group displacement lost at the drag threshold")
            assert(writes == 1 and c.w1Y == 200 and c.timerY == 0)
            Screen(shownX, 300, 1.5)
        end
        TimerDrag(1, 2, 2, 20, -1320, -1980)
        TimerDrag(1, -2, -2, -20, -1347, -2000)
        TimerDrag(1, 3, 3, 30, -1313, -1969.5)
        UIParent:SetSize(3840, 1800)
        TimerDrag(8 / 15, 2, 2, 45, -1303, -1954.5)
        TimerDrag(8 / 15, -2, -2, -45, -1363, -2000)
        -- The same 45 timer units really fall short at this slightly smaller scale.
        TimerDrag(.5333, 2, 1.999875, 45, -1500, -2000)
        screen.fixtureScale, marker.fixtureScale, timer.fixtureScale = nil, nil, nil
        UIParent:SetSize(3200, 1800)
        ZoomFrom(200)
        IsAltKeyDown = alt
        preview.kit:Ungroup(true)
        GetCursorPosition, IsShiftKeyDown, page.SetMany = cursor, shift, S.SetMany
        Settings({ timer = false })
    end

    -- Plain rounding must not turn a small component of a diagonal drag into an edge correction.
    Settings({ w1Scale = 75, w1X = -1000, w1Y = 300 })
    Screen(-2000.25, 600, 2)
    Drag(1, 20)
    assert(c.w1X == -995 and c.w1Y == 400, "ordinary zoom rounding swallowed movement")
    Screen(-1989.75, 800.25, 2)

    Settings({ w1Scale = 50, w1X = -1200, w1Y = 900 })
    Screen(-2000, 1500, 2)
    Drag(0, -20)
    assert(c.w1X == -1200 and c.w1Y == 650, "vertical drag changed the resting axis or lost the catalog correction")
    Screen(-2000, 1300, 2)

    -- At map width 240 the 84-unit minimum marker width adds another 44 units of clipping.
    UIParent:SetSize(2400, 1800)
    preview.availableWidth = 240
    Settings({ w1Y = 900 })
    Screen(-1560, 1500, 2)
    Drag(20, 1)
    assert(c.w1X == -680 and c.w1Y == 900, "map and catalog corrections must compose and ignore sub-threshold drift")
    Screen(-1360, 1500, 2)
    UIParent:SetSize(width, height)
    preview.availableWidth = available
    c.w1Scale = 200
    M:ApplyVariantOffsets()
    Settings({ w1Scale = 100, w1X = -300, w1Y = 140, w1Width = 400 })
end

-- Switching the module off ends it.
assert(S.DamageMeterPreview(2))
Settings({ enabled = false })
assert(not M.preview and not two.previewed, "the module switched off on the sample")
D.Paint = paint
print("Damage meter screen sample: All windows, one window, shared clock, combat, page hide, window count, counts and module off passed")
