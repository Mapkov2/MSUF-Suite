local root = assert(arg[1], "repository root required")
-- Damage meter extras: the reset on entering another instance, the group total
-- row, Show only my spells, the spell markers of the breakdown and the combat
-- and wipe meter overlays. Runs on the base meter fixture.
MSUF_DM_FEATURE_TESTS = true
dofile(root .. "/tools/tests/suite_damage_meter_contract.lua")
local f = assert(MSUF_DM_FIXTURE)
local D, S, api = f.D, f.S, f.api
local TYPE = D.TYPE
local function Settings(values) assert(S.SetMany("damageMeter", values)) end
local function Paint()
    D.MarkAll()
    D.PaintDirty()
end
-- What a FontString shows; a secret write is not a string.
f.Region.GetText = function(self) return self.text end
-- No specialization: the login's role pick (Navigation.lua) keeps every meter.
C_SpecializationInfo = { GetSpecialization = function() return nil end }
f.SetCombat(false)
f.SetZone("none")
api.secret, api.targetMode, api.empty = false, false, false
Settings({ enabled = true, windowCount = 1, visibility = 1, w1Type = TYPE.DamageDone + 1, w1Session = 1,
    showPlayer = false, headerHeight = 22, hoverTooltip = true, inlineRecap = false, numberFormat = 3, percent = false })
local win = D.windows[1]

------------------------------------------------------------------ instance reset
do
    Settings({ instanceReset = true })
    assert(f.Registered("PLAYER_ENTERING_WORLD"), "the instance reset does not hear world entries")
    local resets = api.resets
    local function Enter(kind, id, difficulty, login, reload)
        f.SetZone(kind)
        f.SetInstance(id, difficulty)
        f.Event("PLAYER_ENTERING_WORLD", login == true, reload == true)
        return api.resets - resets
    end
    -- A deferred start inside an instance hears only the entries after it.
    Settings({ enabled = false })
    f.SetZone("raid")
    f.SetInstance(50, 16)
    Settings({ enabled = true })
    Enter("none", 0, 0)
    assert(Enter("raid", 50, 16) == 0, "running back into the instance the meter started in reset the data")
    assert(Enter("raid", 100, 16, true) == 0, "the login inside an instance reset the data")
    assert(Enter("none", 0, 0) == 0, "leaving to the open world reset the data")
    assert(Enter("raid", 100, 16) == 0, "a corpse run back into the same raid reset the data")
    assert(Enter("party", 200, 8) == 1, "entering another instance kept the data")
    assert(Enter("party", 200, 23) == 1, "a keystone's difficulty change inside the dungeon reset the data")
    assert(Enter("raid", 300, 14, false, true) == 1, "a reload inside another instance reset the data")
    assert(Enter("raid", 300, 14) == 1, "the instance a reload noted counted as another one")
    Settings({ instanceReset = false })
    assert(Enter("party", 400, 1) == 1, "the reset ran with its setting off")
    assert(Enter("party", 500, 1) == 1, "the reset ran with its setting off")
    Settings({ instanceReset = true })
    assert(Enter("party", 500, 1) == 1, "an entry heard while the setting was off was not remembered")
    Settings({ instanceReset = false, visibility = 5, timer = false })
    assert(not f.Registered("PLAYER_ENTERING_WORLD"), "a meter that never shows hears world entries")
    f.SetZone("raid")
    f.SetInstance(600, 16)
    Settings({ instanceReset = true })
    Enter("none", 0, 0)
    assert(Enter("raid", 600, 16) == 1, "the instance the setting was turned on in counted as another one")
    Settings({ visibility = 1, timer = true })
    f.SetZone("none")
end

------------------------------------------------------------------ group total
do
    Settings({ totalRow = true })
    Paint()
    local total, first = win.rows[1], win.rows[2]
    assert(win.totalSlot == 1 and total.shown and total.index == nil and total.nameText.text == "Total",
        "the group total is not the first row")
    assert(total.valueText.text == "2.7M" and total.bar.value == total.bar.max,
        "the group total does not show the session total on a full bar")
    assert(first.index == 1 and first.nameText.text == "Tank" and win.paintedRows == 4,
        "the ranking does not follow below the total")
    assert(D.MaxOffset(win, 30) == 30 - (win.capacity - 1), "the total row does not take a row slot")
    D.RowClick(total, "LeftButton")
    assert(not win.bd.open, "clicking the total opened a breakdown")
    api.secret = true
    Paint()
    assert(getmetatable(total.valueText.text) == getmetatable(f.Secret("total")), "a secret session total did not reach the text sink")
    api.secret = false
    Settings({ w1Type = TYPE.Dps + 1 })
    Paint()
    assert(win.totalSlot == 0 and win.rows[1].index == 1 and win.rows[1].nameText.text == "Tank",
        "a rate meter showed a group total")
    Settings({ w1Type = TYPE.DamageDone + 1, totalRow = false })
    Paint()
    assert(win.rows[1].index == 1 and win.rows[1].nameText.text == "Tank" and win.paintedRows == 3,
        "turning the total off left its row")
end

------------------------------------------------------------------ my spells
do
    Settings({ totalRow = true, w1OwnSpells = true })
    Paint()
    local bd = win.bd
    assert(bd.open and bd.own and api.lastGUID == "Player-1", "the window does not show my spells")
    assert(win.bdRows[1].shown and win.bdRows[1].nameText.text == "Spell133" and not win.rows[1].shown,
        "my spells did not replace the ranking")
    assert(not win.panel.back.shown and win.title.text == "Damage Done: My spells", "my spells has a back arrow or no title")
    D.BreakdownBack(win.panel, "LeftButton")
    assert(bd.open and bd.own, "a click closed my spells")
    D.SelectSession(win, D.SESSION.OVERALL)
    Paint()
    assert(bd.open and bd.own and win.sessionType == D.OVERALL, "a fight change closed my spells")
    D.SelectSession(win, D.SESSION.CURRENT)
    D.SetWindowType(win, TYPE.HealingDone)
    Paint()
    assert(bd.open and bd.own and win.title.text:find("My spells", 1, true), "a meter change closed my spells")
    f.Event("DAMAGE_METER_RESET")
    assert(bd.open and bd.own, "a reset closed my spells")
    f.SetCombat(true)
    f.Event("PLAYER_REGEN_DISABLED")
    Paint()
    assert(bd.open and bd.own and not bd.blocked, "combat start closed my spells")
    f.SetCombat(false)
    f.Event("PLAYER_REGEN_ENABLED")
    Paint()
    assert(bd.open and bd.own, "combat end closed my spells")
    Settings({ w1Type = TYPE.DamageDone + 1, w1OwnSpells = false, totalRow = false })
    Paint()
    assert(not bd.open and win.rows[1].shown and win.rows[1].index == 1, "turning my spells off left the panel")
end

------------------------------------------------------------------ spell markers
do
    local fetch = C_DamageMeter.GetCombatSessionSourceFromType
    local flags
    C_DamageMeter.GetCombatSessionSourceFromType = function(kind, meter, guid, creature)
        local detail = fetch(kind, meter, guid, creature)
        local spell = detail.combatSpells[1]
        spell.isDeadly, spell.isAvoidable, spell.overkillAmount = flags()
        return detail
    end
    local function Count(text, word)
        local _, n = text:gsub(word, "")
        return n
    end
    flags = function() return true, true, 52000 end
    D.OpenBreakdown(win, 1)
    local row = win.bdRows[1]
    for _ = 1, 2 do
        D.Paint(win)
        local name, value = row.nameText.text, row.valueText.text
        assert(type(name) == "string" and Count(name, "Killing blow") == 1 and Count(name, "Avoidable") == 1
            and name:find("^Spell133 |cff"), "a killing blow or avoidable spell lacks its marker: " .. tostring(name))
        assert(type(value) == "string" and Count(value, "overkill") == 1 and value:find("(52K overkill)", 1, true),
            "the overkill is missing or repeated: " .. tostring(value))
    end
    flags = function() return false, false, 0 end
    D.Paint(win)
    assert(row.nameText.text == "Spell133" and not row.valueText.text:find("overkill"), "a marker outlived its spell")
    flags = function() return f.Secret("deadly"), f.Secret("avoidable"), f.Secret("overkill") end
    D.Paint(win)
    assert(row.nameText.text == "Spell133", "a secret flag added a marker")
    flags = function() return true, true, 0 end
    D.Paint(win)
    assert(Count(row.nameText.text, "Killing blow") == 1, "readable flags after combat did not add their marker")
    D.CloseBreakdown(win, true)
    Settings({ w1Type = TYPE.AvoidableDamageTaken + 1 })
    Paint()
    D.OpenBreakdown(win, 1)
    assert(Count(row.nameText.text, "Killing blow") == 1 and Count(row.nameText.text, "Avoidable") == 0,
        "the avoidable damage meter marked its rows avoidable")
    D.CloseBreakdown(win, true)
    C_DamageMeter.GetCombatSessionSourceFromType = fetch
    Settings({ w1Type = TYPE.DamageDone + 1 })
end

------------------------------------------------------------------ combat and wipe overlays
do
    local HEAL, TAKEN, INTERRUPTS = TYPE.HealingDone, TYPE.DamageTaken, TYPE.Interrupts
    local c = S.Config("damageMeter")
    Settings({ w1CombatType = HEAL + 2, w1WipeType = TAKEN + 2 })
    assert(f.Registered("ENCOUNTER_END"), "a wipe pick does not hear encounter ends")
    local function Start()
        f.SetCombat(true)
        f.Event("PLAYER_REGEN_DISABLED")
    end
    local function Stop()
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
    end
    local function Wipe(success) f.Event("ENCOUNTER_END", 1, "Boss", 16, 20, success) end
    Start()
    assert(win.meterType == HEAL and c.w1Type == TYPE.DamageDone + 1, "combat did not show the combat meter unsaved")
    Stop()
    assert(win.meterType == TYPE.DamageDone, "combat end did not return to the saved meter")
    -- The wipe pick wins whichever of the two events comes first.
    Start()
    Wipe(0)
    Stop()
    assert(win.meterType == TAKEN, "a wipe before combat end lost to the return")
    Start()
    assert(win.meterType == HEAL, "the next pull kept the wipe meter")
    Stop()
    Wipe(0)
    assert(win.meterType == TAKEN, "a wipe after combat end was not shown")
    Settings({ barHeight = 19 })
    assert(win.meterType == TAKEN and c.w1Type == TYPE.DamageDone + 1, "a settings refresh dropped the overlay")
    Wipe(1)
    assert(win.meterType == TAKEN, "a kill changed the meter")
    Settings({ w1CombatType = 1 })
    Start()
    assert(win.meterType == TYPE.DamageDone, "a pull without combat pick kept the wipe meter")
    -- A role or Mythic+ pick changes only the saved meter under the overlay.
    Stop()
    Settings({ w1CombatType = HEAL + 2 })
    Start()
    local writes = {}
    D.SetWindowType(win, INTERRUPTS, writes)
    assert(win.meterType == HEAL and writes.w1Type == INTERRUPTS + 1 and win.cfgType == INTERRUPTS,
        "a role pick replaced the overlay")
    win.cfgType = TYPE.DamageDone
    -- A pick by hand wins: it is saved, and combat end keeps it.
    D.SetWindowType(win, INTERRUPTS)
    assert(win.meterType == INTERRUPTS and not win.overlay, "a hand pick did not end the overlay")
    Stop()
    assert(win.meterType == INTERRUPTS and c.w1Type == INTERRUPTS + 1, "combat end undid or did not save the hand pick")
    Start()
    D.SetWindowType(win, HEAL)
    Stop()
    assert(win.meterType == HEAL and c.w1Type == HEAL + 1, "a hand pick of the overlay's meter was not saved")
    -- A pull ends the wipe meter of a window hidden by hand. It reopens in combat under its own title.
    Settings({ w1Type = TYPE.DamageDone + 1, w1CombatType = 1 })
    local title = win.title.text
    Wipe(0)
    assert(win.meterType == TAKEN and win.title.text ~= title)
    S.ToggleDamageMeterViews()
    Settings({ barHeight = 20 })
    assert(not win.shown and win.styleGen ~= S.instances.damageMeter.styleGen, "the hidden window was styled")
    Start()
    S.ToggleDamageMeterViews()
    assert(win.shown and win.meterType == TYPE.DamageDone and win.title.text == title, "a reopened window kept the wipe title")
    Stop()
    Settings({ w1Type = TYPE.DamageDone + 1, w1CombatType = 1, w1WipeType = 1 })
end
------------------------------------------------------------------ secret tests per row
-- A combat paint of 8 rows: name, total, rate, class and spec are tested once
-- per row; the shared bar maximum and the source count once per paint.
do
    local IsSecret = assert(f.NS.IsSecret)
    local list = {}
    for i = 1, 8 do
        list[i] = { name = "P" .. i, class = "MAGE", guid = "Player-" .. i, total = 900000 - i * 50000, pps = 9000, death = i }
    end
    local roster, height = api.roster, S.Config("damageMeter").w1Height
    f.SetRoster(list)
    Settings({ w1Height = 210 })
    f.SetCombat(true)
    f.Event("PLAYER_REGEN_DISABLED")
    api.secret = true
    Paint()
    local tests = 0
    debug.sethook(function()
        if debug.getinfo(2, "f").func ~= IsSecret then return end
        local caller = debug.getinfo(3, "S")
        if caller and caller.source:find("MSUF_Suite_DamageMeter", 1, true) then tests = tests + 1 end
    end, "c")
    win.dirty = true
    D.PaintDirty()
    debug.sethook()
    assert(win.paintedRows == 8 and tests <= 8 * 5 + 2, "a combat paint made " .. tests .. " secret tests for 8 rows")
    api.secret = false
    f.SetCombat(false)
    f.Event("PLAYER_REGEN_ENABLED")
    f.SetRoster(roster)
    Settings({ w1Height = height })
end

------------------------------------------------------------------ own row pin (showPlayer)
do
    local function Roster(localRank)
        local list = {}
        for i = 1, 20 do
            list[i] = { name = "P" .. i, class = "MAGE", guid = "Player-" .. i, total = 2000000 - i * 50000, pps = 20000,
                death = i, isLocal = i == localRank }
        end
        f.SetRoster(list)
    end
    local reads, counting = 0, false
    local fetch = C_DamageMeter.GetCombatSessionFromType
    C_DamageMeter.GetCombatSessionFromType = function(...)
        local session = fetch(...)
        for i, source in ipairs(session.combatSources) do
            session.combatSources[i] = setmetatable({}, { __index = function(_, key)
                if counting and key == "isLocalPlayer" then reads = reads + 1 end
                return source[key]
            end })
        end
        return session
    end
    local localIndex = D.LocalIndex
    D.LocalIndex = function(...)
        counting = true
        local index = localIndex(...)
        counting = false
        return index
    end
    local function Indexes()
        local list = {}
        for slot = 1, win.paintedRows do list[slot] = win.rows[slot].index end
        return table.concat(list, ",")
    end
    local roster, height = api.roster, S.Config("damageMeter").w1Height
    Roster(14)
    Settings({ showPlayer = true, w1Height = 210 })
    Paint()
    local capacity = win.capacity
    assert(capacity == 8 and Indexes() == "1,2,3,4,5,6,7,14" and win.rows[8].sepShown, "the own row is not pinned at the bottom")
    reads = 0
    Paint()
    assert(Indexes() == "1,2,3,4,5,6,7,14" and reads == 1, "an unchanged rank scanned the list: " .. reads .. " flag reads")
    Roster(18)
    reads = 0
    Paint()
    assert(Indexes() == "1,2,3,4,5,6,7,18", "a new rank was not pinned")
    Roster(3)
    Paint()
    D.Scroll(win, -1)
    D.Scroll(win, -1)
    D.Scroll(win, -1)
    D.Scroll(win, -1)
    D.Scroll(win, -1)
    D.Scroll(win, -1)
    D.Scroll(win, -1)
    assert(win.offset == 13 and Indexes() == "3,14,15,16,17,18,19,20" and win.rows[1].sepShown,
        "the own row is not pinned at the top: " .. win.offset .. " " .. Indexes())
    win.offset = 0
    Roster(nil)
    Paint()
    assert(Indexes() == "1,2,3,4,5,6,7,8" and not win.rows[8].sepShown, "an absent player left a pin")
    C_DamageMeter.GetCombatSessionFromType, D.LocalIndex = fetch, localIndex
    f.SetRoster(roster)
    Settings({ showPlayer = false, w1Height = height })
end

------------------------------------------------------------------ the wheel passes no rank or spell in a low window
do
    local list, height = {}, S.Config("damageMeter").w1Height
    for i = 1, 9 do list[i] = { name = "P" .. i, class = "MAGE", guid = "Player-" .. i, total = 1000 - i, pps = 1, death = i, isLocal = i == 5 } end
    local roster = api.roster
    f.SetRoster(list)
    -- Every index some row of the list showed on the way down (delta -1) or up (1).
    local function Wheel(rows, scroll, delta, Index)
        local seen, count = {}, 0
        for _ = 1, 10 do
            for _, row in pairs(rows) do
                local index = row.shown and Index(row)
                if index and not seen[index] then seen[index], count = true, count + 1 end
            end
            scroll(win, delta)
        end
        return count
    end
    local function Rank(row) return row.index end
    for _, case in ipairs({ { 1, false }, { 2, true }, { 3, true } }) do
        Settings({ showPlayer = case[2], w1Height = height })
        win.capacity, win.offset = case[1], 0
        Paint()
        assert(Wheel(win.rows, D.Scroll, -1, Rank) == 9 and Wheel(win.rows, D.Scroll, 1, Rank) == 9,
            "the wheel passed a rank in a window of " .. case[1] .. " rows")
    end
    -- Details keep one row for their title.
    win.capacity = 2
    D.OpenBreakdown(win, 1)
    local spells = {}
    for i = 1, 5 do spells[i] = { spellID = 700 + i, totalAmount = 10 - i, amountPerSecond = 1, creatureName = "" } end
    win.bd.source = { combatSpells = spells, maxAmount = 9, totalAmount = 35 }
    D.RenderBreakdown(win)
    local function Spell(row) return row.spellID end
    assert(Wheel(win.bdRows, D.ScrollBreakdown, -1, Spell) == 5 and Wheel(win.bdRows, D.ScrollBreakdown, 1, Spell) == 5,
        "the wheel passed a spell in a window of two rows")
    D.CloseBreakdown(win, true)
    f.SetRoster(roster)
    Settings({ showPlayer = false, w1Height = height })
    Paint()
end

------------------------------------------------------------------ options page sample timer
do
    local c = S.Config("damageMeter")
    local saved = { combatTime = c.combatTime, timer = c.timer, timerAnchor = c.timerAnchor, timerDecimals = c.timerDecimals,
        timerFormat = c.timerFormat }
    Settings({ combatTime = true, timer = true, timerAnchor = 1, timerDecimals = false, timerFormat = D.TIMER_FORMAT.PLAIN })
    local preview = S.DamageMeterDrawMenuPreview(CreateFrame("Frame"), 1, false, "looks")
    local text = assert(preview.sampleTimer and preview.previewTimerShown and preview.sampleTimer.text, "no sample timer")
    local clocks, clock = 0, D.CombatClock
    D.CombatClock = function(...) clocks = clocks + 1 return clock(...) end
    local writes = text.writes or 0
    for i = 0, 9 do S.DamageMeterTickMenuPreview(preview, 105 + i / 10) end
    assert(text.text == "1:45", "the sample timer shows " .. tostring(text.text))
    local plainWrites, plainClocks = (text.writes or 0) - writes, clocks
    S.DamageMeterTickMenuPreview(preview, 106.2)
    assert(text.text == "1:46", "the sample timer missed a new second")
    Settings({ timerDecimals = true, timerFormat = D.TIMER_FORMAT.PARENTHESES })
    preview = S.DamageMeterDrawMenuPreview(preview.frame:GetParent(), 1, false, "looks")
    writes, clocks = text.writes or 0, 0
    -- Shown changes: the tenths digit of each tick (float steps can repeat one).
    local changes, last = 0, nil
    for i = 0, 9 do
        local seconds = 105 + i / 10
        local tenths = math.floor((seconds % 1) * 10)
        if tenths ~= last then changes, last = changes + 1, tenths end
        S.DamageMeterTickMenuPreview(preview, seconds)
    end
    assert(text.text == "(1:45.9)", "the sample timer's tenths show " .. tostring(text.text))
    assert(plainWrites == 1 and plainClocks == 0 and (text.writes or 0) - writes == changes and clocks == 0,
        "the sample timer wrote or built an unchanged second: " .. plainWrites .. " writes, " .. plainClocks .. " strings")
    D.CombatClock = clock
    Settings(saved)
end

------------------------------------------------------------------ work budget
-- Counts through the D table, the fixture's API counters and the FontString
-- write counter. The pre-feature code cannot run here, so "off costs nothing"
-- is proven as: no feature entry point runs and the paint does the window's
-- one session fetch and nothing else from the API.
do
    local calls = {}
    local function Count(name)
        local real = D[name]
        calls[name] = 0
        D[name] = function(...)
            calls[name] = calls[name] + 1
            return real(...)
        end
        return real
    end
    local real = {}
    for _, name in ipairs({ "PaintTotal", "TotalSlot", "ShowOwnSpells", "WantsOwnSpells", "CombatMeters", "EncounterEnded",
        "UpdateEvents", "SyncWatch", "AbbreviateInteger", "AbbreviateRate", "Abbreviate" }) do
        real[name] = Count(name)
    end
    local function Reset() for name in pairs(calls) do calls[name] = 0 end end
    local function Writes(rows)
        local n = 0
        for _, row in pairs(rows) do
            n = n + (row.nameText.writes or 0) + (row.valueText.writes or 0) + (row.rankText and row.rankText.writes or 0)
        end
        return n
    end
    local function Pull(on)
        f.SetCombat(on)
        f.Event(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    end
    local names, guids = 0, 0
    local unitName, unitGUID = UnitName, UnitGUID
    UnitName = function(...) names = names + 1 return unitName(...) end
    UnitGUID = function(...) guids = guids + 1 return unitGUID(...) end
    -- All five settings off: a pull, a combat paint and its end enter no feature code.
    Settings({ windowCount = 3, w2Type = TYPE.DamageDone + 1, w3Type = TYPE.DamageDone + 1, instanceReset = false,
        totalRow = false, w1OwnSpells = false, w1CombatType = 1, w1WipeType = 1 })
    Reset()
    Pull(true)
    local pullEvents, pullWatch = calls.UpdateEvents, calls.SyncWatch
    api.secret = true
    local fetch, source, durations = api.fetch, api.source, api.durationReads or 0
    D.Paint(win)
    assert(api.fetch == fetch + 1 and api.source == source and (api.durationReads or 0) == durations,
        "an off feature added an API read to a combat paint")
    api.secret = false
    Pull(false)
    f.Event("ENCOUNTER_END", 1, "Boss", 16, 20, 0)
    assert(calls.PaintTotal + calls.TotalSlot + calls.ShowOwnSpells + calls.WantsOwnSpells + calls.CombatMeters
        + calls.EncounterEnded == 0 and names + guids == 0, "an off feature ran on the pull, the paint or the wipe")
    -- Combat picks on three windows: one watch sync for the batch, and the pull's own visibility pass syncs events.
    Settings({ w1CombatType = TYPE.HealingDone + 2, w2CombatType = TYPE.HealingDone + 2, w3CombatType = TYPE.Interrupts + 2 })
    Reset()
    Pull(true)
    assert(D.windows[3].meterType == TYPE.Interrupts and calls.CombatMeters == 1
        and calls.UpdateEvents == pullEvents and calls.SyncWatch == pullWatch + 1,
        "the overlay batch synced watch and events per window: " .. calls.UpdateEvents .. "/" .. calls.SyncWatch)
    Reset()
    Pull(false)
    assert(D.windows[3].meterType == TYPE.DamageDone and calls.UpdateEvents <= pullEvents + 1 and calls.SyncWatch <= pullWatch + 1,
        "the overlay return synced watch and events per window")
    Settings({ windowCount = 1, w1CombatType = 1, w2CombatType = 1, w3CombatType = 1 })
    -- The group total off: a paint makes no total call and leaves win.totalSlot alone.
    win.totalSlot = 7
    Reset()
    Paint()
    assert(calls.PaintTotal + calls.TotalSlot == 0 and win.totalSlot == 7 and D.MaxOffset(win, 30) == 30 - win.capacity,
        "the total row's off-path made a call, a write, or took a slot")
    win.totalSlot = 0
    -- My spells on: name, GUID and class are read once, when the view opens.
    names, guids = 0, 0
    Settings({ w1OwnSpells = true })
    Paint()
    Paint()
    D.Paint(win)
    assert(win.bd.own and names == 1 and guids == 1, "my spells read the player per paint: " .. names .. "/" .. guids)
    Settings({ w1OwnSpells = false })
    UnitName, UnitGUID = unitName, unitGUID
    -- Markers: an unchanged repaint writes nothing; combat runs no marker work.
    local fetchSource = C_DamageMeter.GetCombatSessionSourceFromType
    local flags, reads, swap = nil, 0, false
    local WATCHED = { isDeadly = true, isAvoidable = true, overkillAmount = true }
    C_DamageMeter.GetCombatSessionSourceFromType = function(...)
        local detail = fetchSource(...)
        local spells = detail.combatSpells
        if swap then spells[1], spells[2] = spells[2], spells[1] end
        spells[1].isDeadly, spells[1].isAvoidable, spells[1].overkillAmount = flags()
        for i, spell in ipairs(spells) do
            spells[i] = setmetatable({}, { __index = function(_, key)
                if WATCHED[key] then reads = reads + 1 end
                return spell[key]
            end })
        end
        return detail
    end
    local spellNames, getName = 0, C_Spell.GetSpellName
    C_Spell.GetSpellName = function(...) spellNames = spellNames + 1 return getName(...) end
    flags = function() return true, false, 52000 end
    D.OpenBreakdown(win, 1)
    local row = win.bdRows[1]
    D.Paint(win)
    local marked, value = row.nameText.text, row.valueText.text
    assert(marked:find("Killing blow", 1, true) and value:find("(52K overkill)", 1, true), "the marker setup failed")
    local writes = Writes(win.bdRows)
    Reset()
    spellNames = 0
    D.Paint(win)
    assert(Writes(win.bdRows) == writes and spellNames == 0 and calls.Abbreviate + calls.AbbreviateInteger
        + calls.AbbreviateRate == 0 and row.nameText.text == marked and row.valueText.text == value,
        "an unchanged marked repaint wrote, formatted or read a spell name")
    -- The marked row gets another spell: the marker does not stick.
    swap, flags = true, function() return false, false, 0 end
    D.Paint(win)
    assert(row.nameText.text == "Spell2136 (Pet)" and not row.valueText.text:find("overkill"), "a marker stuck on a recycled row")
    swap, flags = false, function() return true, false, 52000 end
    D.Paint(win)
    assert(row.nameText.text == marked and row.valueText.text == value, "the marker did not come back on its spell")
    -- The pull: the first combat paint takes the markers off, and no paint reads a flag.
    Pull(true)
    if not win.bd.open then D.OpenBreakdown(win, 1) end
    reads = 0
    D.Paint(win)
    D.Paint(win)
    assert(win.bd.open and reads == 0 and row.nameText.text == "Spell133" and not row.valueText.text:find("overkill"),
        "combat ran marker work per row or kept a marker: " .. reads)
    Pull(false)
    reads = 0
    D.Paint(win)
    assert(reads > 0 and row.nameText.text == marked and row.valueText.text == value, "readable flags after combat did not mark")
    D.CloseBreakdown(win, true)
    C_DamageMeter.GetCombatSessionSourceFromType, C_Spell.GetSpellName = fetchSource, getName
    for name, fn in pairs(real) do D[name] = fn end
end

------------------------------------------------------------------ a window that has not shown yet
do
    -- The client refuses text on a FontString that never got a font.
    local setText = f.Region.SetText
    f.Region.SetText = function(self, text)
        assert(self.kind ~= "FontString" or self.font, "FontString:SetText(): Font not set")
        return setText(self, text)
    end
    Settings({ windowCount = 4, w4LoadVisibility = 6, w4Type = TYPE.DamageDone + 1, w4Session = 1,
        w4CombatType = TYPE.Interrupts + 2, w1SyncSession = true, w4SyncSession = true })
    local hidden = D.windows[4]
    assert(not hidden.shown and not hidden.styleGen, "the fourth window was styled before its first show")
    D.SelectSession(win, D.SESSION.CURRENT, 7, 65)
    assert(hidden.sessionID == 7, "a synchronized pick did not reach the hidden window")
    f.Event("DAMAGE_METER_RESET")
    assert(not win.sessionID and not hidden.sessionID, "the reset stopped at the hidden window")
    f.SetCombat(true)
    f.Event("PLAYER_REGEN_DISABLED")
    assert(hidden.meterType == TYPE.Interrupts and D.clockJob.pending, "the pull stopped at the hidden window")
    f.SetCombat(false)
    f.Event("PLAYER_REGEN_ENABLED")
    Settings({ w4LoadVisibility = 2 })
    assert(hidden.shown and hidden.title.text == "Damage Done", "the first show has no title")
    Settings({ windowCount = 1, w4CombatType = 1, w1SyncSession = false, w4SyncSession = false })
    f.Region.SetText = setText
    -- The group that shows a window for the first time is the raid that brings its own row count.
    local isInRaid = IsInRaid
    Settings({ windowCount = 5, w5Type = TYPE.DamageDone + 1, w5GroupCondition = 3, w5RaidRows = 10 })
    local late = D.windows[5]
    assert(not late.shown and not late.styleGen, "the fifth window was styled before its first show")
    IsInRaid = function() return true end
    f.SetGroup(true)
    f.Event("GROUP_ROSTER_UPDATE")
    assert(late.shown and late.capacity == 10 and late.title.text == "Damage Done", "a raid window came up without its title")
    f.RunPaint()
    assert(late.paintedRows == 3, "a raid window came up empty")
    IsInRaid = isInRaid
    f.SetGroup(false)
    f.Event("GROUP_ROSTER_UPDATE")
    Settings({ windowCount = 1, w5RaidRows = 0, w5GroupCondition = 1 })
end

------------------------------------------------------------------ a reset while no window shows
do
    f.SetTime(50)
    D.SelectSession(win, D.SESSION.CURRENT, 7, 65)
    assert(win.timer.text == "(1:05)", "the picked fight shows no duration")
    assert(S.ToggleDamageMeterViews() and not win.shown)
    if f.Registered("DAMAGE_METER_RESET") then f.Event("DAMAGE_METER_RESET") end
    local fetches = api.fetchID
    assert(S.ToggleDamageMeterViews() and win.shown)
    f.RunPaint()
    assert(not win.sessionID and win.timer.text ~= "(1:05)" and api.fetchID == fetches, "the deleted fight came back with the window")
end

------------------------------------------------------------------ the header clock follows a pick in combat
do
    local now, duration, timer = 200, api.duration, S.Config("damageMeter").timer
    Settings({ timer = false }) -- The floating timer has a clock of its own.
    api.duration = 0
    f.SetTime(now)
    local function Second()
        now, api.duration = now + 1, api.duration + 1
        f.SetTime(now)
        f.RunAfters()
    end
    f.SetCombat(true)
    f.Event("PLAYER_REGEN_DISABLED")
    Second()
    assert(win.timer.text == "(0:01)", "the header clock does not run")
    D.ToggleWindowSession(win)
    Second()
    D.ToggleWindowSession(win)
    assert(not win.overall and win.timer.text == "(0:02)")
    Second()
    Second()
    assert(win.timer.text == "(0:04)", "the clock stood still after a look at Overall: " .. win.timer.text)
    -- A fight kept through the pull returns to Current with a reset.
    D.SelectSession(win, D.SESSION.CURRENT, 7, 65)
    Second()
    f.Event("DAMAGE_METER_RESET")
    Second()
    Second()
    assert(win.timer.text == "(0:07)", "the clock stood still after a reset in combat: " .. win.timer.text)
    D.SelectSession(win, D.SESSION.OVERALL)
    assert(not D.clockJob.pending, "Overall keeps a clock")
    f.SetCombat(false)
    f.Event("PLAYER_REGEN_ENABLED")
    api.duration = duration
    Settings({ w1Session = 1, timer = timer })
end

------------------------------------------------------------------ instance reset over a reload outside
do
    Settings({ instanceReset = true })
    local function Enter(kind, id, reload)
        f.SetZone(kind)
        f.SetInstance(id, 16)
        local resets = api.resets
        f.Event("PLAYER_ENTERING_WORLD", false, reload == true)
        return api.resets - resets
    end
    Enter("raid", 100)
    assert(Enter("none", 0) == 0)
    f.M.instanceID = nil -- a reload starts a new Lua state
    assert(Enter("none", 0, true) == 0 and Enter("raid", 100) == 0, "walking back into the same raid after a reload outside reset the data")
    f.M.instanceID = nil
    assert(Enter("none", 0, true) == 0 and Enter("party", 200) == 1, "another instance after a reload outside kept the data")
    -- The next login starts over (Startup.lua counts it).
    f.M.instanceID = nil
    f.NS.RootDB.xpSessionGeneration = (f.NS.RootDB.xpSessionGeneration or 0) + 1
    assert(Enter("none", 0) == 0 and Enter("party", 200) == 1, "the first instance of another login kept the data")
    Settings({ instanceReset = false })
    f.SetZone("none")
end
Settings({ enabled = false })
print("Damage meter extras: instance reset, group total, my spells, spell markers, combat/wipe overlays and work budget passed")
