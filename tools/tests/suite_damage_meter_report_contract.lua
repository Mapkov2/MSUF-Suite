local root = assert(arg[1], "repository root required")
MSUF_DM_FEATURE_TESTS = true
-- The runtime's private namespace, for the preview file at the end.
local originalLoad, private = loadfile
loadfile = function(path)
    local chunk = assert(originalLoad(path))
    return function(addon, namespace)
        if path:find("MSUF_Suite_DamageMeter/Data.lua", 1, true) then private = namespace end
        return chunk(addon, namespace)
    end
end
dofile(root .. "/tools/tests/suite_damage_meter_contract.lua")
loadfile = originalLoad
local f = assert(MSUF_DM_FIXTURE)
local D, S, NS, M, api, Region = f.D, f.S, f.NS, f.M, f.api, f.Region
-- Damage meter chat report and window comfort: report lines, channels,
-- refusals and staggering; click-through at the combat edges; window scale;
-- smooth fill; Hide in Delves; meter per role next to Mythic+.
local TYPE = D.TYPE
local function Settings(values) assert(S.SetMany("damageMeter", values)) end
local function Find(node, text)
    for _, item in ipairs(node.items) do
        if item.text == text then return item end
        if item.items then
            local found = Find(item, text)
            if found then return found end
        end
    end
end

------------------------------------------------------------------ client stubs
local sent, printed, locked = {}, {}, false
C_ChatInfo = { InChatMessagingLockdown = function() return locked end,
    SendChatMessage = function(text, chat, language, target)
        sent[#sent + 1] = { text = text, chat = chat, language = language, target = target }
    end }
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) printed[#printed + 1] = text end }
LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE = 1, 2
local group, target = { home = false, instance = false, raid = false, guild = false, officer = false }, nil
IsInGroup = function(category)
    if category == LE_PARTY_CATEGORY_HOME then return group.home end
    if category == LE_PARTY_CATEGORY_INSTANCE then return group.instance end
    return group.home or group.instance
end
IsInRaid = function(category) return group.raid and (category == nil or category == LE_PARTY_CATEGORY_HOME) end
IsInGuild = function() return group.guild end
C_GuildInfo = { IsGuildOfficer = function() return group.officer end }
UnitIsPlayer = function(unit) return unit == "target" and target ~= nil and target.player == true end
UnitIsUnit = function(first, second) return first == "target" and second == "player" and target ~= nil and target.self == true end
UnitIsConnected = function() return true end
GetUnitName = function(unit) return unit == "target" and target and target.name or nil end
-- C_Timer.After calls are kept so a test can fire the report's tick itself.
local queued, after = {}, C_Timer.After
C_Timer.After = function(delay, callback)
    queued[#queued + 1] = { delay = delay, callback = callback }
    return after(delay, callback)
end
-- Fires the pending report tick once its wait is over; false when none waits.
local function Tick()
    local handle = M.context.timers[D.ReportTick]
    if not (handle and handle.due) then return false end
    f.SetTime(handle.due + .001)
    for i = #queued, 1, -1 do
        if queued[i].callback == handle.tick then
            table.remove(queued, i)
            handle.tick()
            return true
        end
    end
    return false
end
-- The fixture's status bar records one value; these keep the interpolation
-- argument and every value written.
function Region:SetValue(value, ...)
    self.value, self.valueWrites = value, (self.valueWrites or 0) + 1
    self.valueArgs, self.valueFill = select("#", ...), (...)
    self.valueLog = self.valueLog or {}
    self.valueLog[#self.valueLog + 1] = { value = value, fill = (...) }
end
function Region:SetMinMaxValues(low, high, ...)
    self.min, self.max, self.rangeWrites = low, high, (self.rangeWrites or 0) + 1
    self.rangeArgs, self.rangeFill = select("#", ...), (...)
end
local function Reset() sent, printed = {}, {} end
local function Names()
    local list = {}
    for _, channel in ipairs(D.ReportChannels()) do list[#list + 1] = channel.chat end
    return table.concat(list, ",")
end
local function Last() return printed[#printed] or "" end

local roster = {
    { name = "Tank-Realm", class = "WARRIOR", guid = "Player-Tank", total = 1500000, pps = 15000, death = 17 },
    { name = "Me", class = "MAGE", guid = "Player-1", total = 900000, pps = 9000, death = 34, isLocal = true, spec = 135932 },
    { name = "Healer-Realm", class = "PRIEST", guid = "Player-Heal", total = 300000, pps = 3000, death = 51 },
}
f.SetCombat(false)
f.SetZone("none")
f.SetRoster(roster)
api.secret, api.empty, api.targetMode = false, false, false
Settings({ enabled = true, windowCount = 2, visibility = 1, w1Type = 1, w2Type = 3, w1Session = 1, w2Session = 1,
    showPlayer = false, numberFormat = 3, percent = false, reportLines = 2, w1Locked = false })
local win, other = D.windows[1], D.windows[2]
local c = M.config

------------------------------------------------------------------ keys and defaults
do
    local rules = S.catalog.damageMeter.rules
    assert(c.reportLines == 2 and c.smoothFill == 1, "report lines default 5, smooth fill default Off")
    assert(NS.DamageMeterReportLines[c.reportLines] == 5 and rules.reportLines.choices[3] == "10 lines")
    for i = 1, D.MAX do
        local keys = D.KEYS[i]
        assert(c["w" .. i .. "ClickThrough"] == 1 and c["w" .. i .. "Scale"] == 100 and c["w" .. i .. "HideDelve"] == false
            and c["w" .. i .. "RoleTank"] == 1 and c["w" .. i .. "RoleHealer"] == 1 and c["w" .. i .. "RoleDamager"] == 1,
            "new window settings must default to today's behaviour")
        for _, suffix in ipairs({ "Scale", "ClickThrough", "HideDelve", "RoleTank", "RoleHealer", "RoleDamager" }) do
            assert(keys[suffix] == "w" .. i .. suffix and rules[keys[suffix]].window == i, "per-window key lost its window: " .. suffix)
        end
    end
    local suffixes = {}
    for _, suffix in ipairs(D.WindowSuffixes()) do suffixes[suffix] = true end
    for _, suffix in ipairs({ "Scale", "ClickThrough", "HideDelve", "RoleTank", "RoleHealer", "RoleDamager" }) do
        assert(suffixes[suffix], "closing a window would not move " .. suffix)
    end
    -- Closing window 2 moves the later windows' new settings down and frees the last slot.
    C_SpecializationInfo = { GetSpecialization = function() return nil end }
    Settings({ windowCount = 3, w3Scale = 130, w3ClickThrough = 3, w3HideDelve = true, w3RoleTank = 5 })
    assert(D.CloseWindow(D.windows[2]))
    assert(c.w2Scale == 130 and c.w2ClickThrough == 3 and c.w2HideDelve == true and c.w2RoleTank == 5
        and c.w3Scale == 100 and c.w3ClickThrough == 1 and c.w3HideDelve == false and c.w3RoleTank == 1,
        "closing a window did not shift the new per-window settings")
    Settings({ windowCount = 2, w2Scale = 100, w2ClickThrough = 1, w2HideDelve = false, w2RoleTank = 1, w2Type = 3 })
    other = D.windows[2]
end

------------------------------------------------------------------ report: channels and menu
assert(Names() == "SAY", "only Say is usable outside every group, guild and target")
group.home = true
assert(Names() == "SAY,PARTY")
group.raid = true
assert(Names() == "SAY,PARTY,RAID")
group.instance = true
assert(Names() == "SAY,PARTY,RAID,INSTANCE_CHAT")
group.guild = true
assert(Names() == "SAY,PARTY,RAID,INSTANCE_CHAT,GUILD")
group.officer = true
assert(Names() == "SAY,PARTY,RAID,INSTANCE_CHAT,GUILD,OFFICER")
target = { name = "Target-Realm", player = true, self = true }
assert(Names() == "SAY,PARTY,RAID,INSTANCE_CHAT,GUILD,OFFICER", "your own target is not a whisper target")
target.self = false
assert(Names() == "SAY,PARTY,RAID,INSTANCE_CHAT,GUILD,OFFICER,WHISPER")
group.raid, group.instance, group.officer, group.guild, target = false, false, false, false, nil
assert(Names() == "SAY,PARTY")

D.HeaderButtonClick(win.buttons.settings)
local report = assert(Find(f.GetMenu(), "Report"), "window menu has no Report entry")
assert(#report.items == 2 and report.items[1].text == "Say" and report.items[2].text == "Party",
    "the Report menu must list the usable channels only")

------------------------------------------------------------------ report: lines and format
Reset()
f.SetZone("party")
assert(D.SendReport(win, "PARTY"))
assert(#sent == 1 and sent[1].text == "Damage Done [1:40]" and sent[1].chat == "PARTY", "the header goes out at once")
assert(D.ReportTick and M.report and M.context.timers[D.ReportTick].due, "the other lines wait for the context timer")
assert(Tick() and #sent == 2 and sent[2].text == "1. Tank 1.5M (15K) 56%", "ranked line 1: " .. tostring(sent[2] and sent[2].text))
assert(Tick() and #sent == 3 and sent[3].text == "2. Me 900K (9K) 33%")
assert(Tick() and #sent == 4 and sent[4].text == "3. Healer 300K (3K) 11%")
assert(not M.report and not Tick(), "the last line ends the report")
assert(sent[4].target == nil and sent[4].language == nil)
-- A window on the options page's sample fight has nothing to report.
assert(S.DamageMeterPreview(1) and not D.SendReport(win, "PARTY") and #sent == 4 and not M.report,
    "a report sent the options page's sample fight")
assert(S.DamageMeterPreview(false))

-- A report starts outside combat, but its staggered tail can become due
-- after combat begins. Test both the event edge before lockdown and the
-- lockdown guard before the event; neither may send a remaining row.
for _, edge in ipairs({ "event", "lockdown" }) do
    Reset()
    f.SetCombat(false)
    assert(D.SendReport(win, "PARTY") and #sent == 1, edge .. ": report header did not start")
    if edge == "event" then f.Event("PLAYER_REGEN_DISABLED") else f.SetCombat(true) end
    assert(Tick() and #sent == 1 and not M.report and not Tick(),
        edge .. ": a queued report sent rows in combat or kept its tail")
    f.SetCombat(false)
    f.Event("PLAYER_REGEN_ENABLED")
end

-- The lines follow the window's own number format, fight and meter.
Reset()
Settings({ numberFormat = 1 })
assert(D.SendReport(win, "PARTY") and Tick() and sent[2].text == "1. Tank 15K 56%", "per-second format")
while Tick() do end
Reset()
Settings({ numberFormat = 5, valueOrder = 3, valueSeparator = 4 })
assert(D.SendReport(win, "PARTY") and Tick() and sent[2].text == "1. Tank 15K || 1.5M || 56%", "custom layout: chat takes a bar doubled")
while Tick() do end
Reset()
Settings({ numberFormat = 3, w1Session = 2, w1OwnSpells = true })
assert(D.SendReport(win, "PARTY") and sent[1].text == "Damage Done (Overall) [1:40]", "group ranking claimed My spells")
while Tick() do end
Reset()
Settings({ w1OwnSpells = false, w1RaidRows = 7 })
group.raid = true
f.Event("GROUP_ROSTER_UPDATE")
assert(D.SendReport(win, "PARTY") and sent[1].text == "Damage Done (Overall) [1:40]", "overall header")
group.raid = false
f.Event("GROUP_ROSTER_UPDATE")
while Tick() do end
Reset()
D.SetWindowSession(win, D.SESSION.CURRENT, 7, 65)
assert(D.SendReport(win, "PARTY") and sent[1].text == "Damage Done - Fight 7 [1:40]", "pinned fight header")
while Tick() do end
D.SetWindowSession(win, D.SESSION.CURRENT, nil, nil)
Settings({ w1Session = 1, w1Type = TYPE.Deaths + 1 })
Reset()
assert(D.SendReport(win, "PARTY") and Tick() and sent[2].text == "1. Tank 0:17", "deaths report the time of death")
while Tick() do end
Settings({ w1Type = TYPE.DamageDone + 1 })

-- 3 / 5 / 10 lines of a long ranking.
do
    local many = {}
    for i = 1, 12 do many[i] = { name = "P" .. i, class = "MAGE", guid = "Player-" .. i, total = 1000 * (13 - i), pps = 10, death = i } end
    f.SetRoster(many)
    D.MarkAll()
    D.PaintDirty()
    for choice, lines in ipairs({ 3, 5, 10 }) do
        Settings({ reportLines = choice })
        Reset()
        assert(D.SendReport(win, "PARTY"))
        while Tick() do end
        assert(#sent == lines + 1, "reportLines " .. choice .. " sent " .. #sent .. " messages")
    end
    f.SetRoster(roster)
    Settings({ reportLines = 2 })
    D.MarkAll()
    D.PaintDirty()
end

------------------------------------------------------------------ report: refusals
Reset()
f.SetCombat(true)
f.Event("PLAYER_REGEN_DISABLED")
assert(not D.SendReport(win, "PARTY") and #sent == 0 and Last():find("Available after combat", 1, true),
    "a report in combat must say Available after combat and send nothing")
D.HeaderButtonClick(win.buttons.settings)
assert(Find(f.GetMenu(), "Report"), "the Report entry stays in combat so that it can explain")
f.SetCombat(false)
f.Event("PLAYER_REGEN_ENABLED")
printed = {}
-- Out of combat but still protected (declassification lags the combat edge).
api.secret = true
assert(not D.SendReport(win, "PARTY") and #sent == 0 and Last():find("Available after combat", 1, true),
    "protected values must never be sent")
api.secret = false
-- A protected total alone (the percent's denominator) is enough to refuse.
do
    local get = C_DamageMeter.GetCombatSessionFromType
    C_DamageMeter.GetCombatSessionFromType = function(kind, meter)
        local session = get(kind, meter)
        session.totalAmount = f.Secret("total")
        return session
    end
    printed = {}
    assert(not D.SendReport(win, "PARTY") and #sent == 0 and Last():find("Available after combat", 1, true),
        "a protected session total was sent")
    C_DamageMeter.GetCombatSessionFromType = get
end
-- Chat lock, a channel that went away since the menu opened, and no data.
printed, locked = {}, true
assert(not D.SendReport(win, "PARTY") and #sent == 0 and Last():find("blocked", 1, true), "chat messaging lockdown")
locked = false
group.home = false
printed = {}
assert(not D.SendReport(win, "PARTY") and #sent == 0 and Last():find("not available", 1, true), "a channel that is gone")
group.home = true
api.empty = true
printed = {}
assert(not D.SendReport(win, "PARTY") and #sent == 0 and Last():find("nothing to report", 1, true), "an empty ranking")
api.empty = false
-- Threat (WoW Forever) has no ranking to report.
do
    local threat = D.THREAT
    D.THREAT = #NS.DamageMeterTypeLabels
    win.meterType = D.THREAT
    D.HeaderButtonClick(win.buttons.settings)
    assert(Find(f.GetMenu(), "Report").enabled == false, "a threat window cannot report")
    win.meterType, D.THREAT = TYPE.DamageDone, threat
end

------------------------------------------------------------------ report: channels, whisper, say, staggering
Reset()
target = { name = "Target-Realm", player = true }
D.HeaderButtonClick(win.buttons.settings)
f.Pick(f.GetMenu(), "Whisper target")
assert(sent[1].chat == "WHISPER" and sent[1].target == "Target-Realm", "whisper goes to the target's name")
while Tick() do end
target = nil
-- Say outside an instance needs the click's hardware event: no waiting.
Reset()
f.SetZone("none")
assert(D.SendReport(win, "SAY") and #sent == 4 and not M.report and not Tick(), "say outside instances sends every line at once")
Reset()
f.SetZone("party")
assert(D.SendReport(win, "SAY") and #sent == 1 and Tick() and #sent == 2, "say inside an instance is staggered like the rest")
while Tick() do end
-- A second report waits for the first.
Reset()
assert(D.SendReport(win, "PARTY") and not D.SendReport(win, "PARTY") and #sent == 1, "two reports must not interleave")
while Tick() do end
-- Chat locking mid-report stops it; disabling the module stops its timer.
Reset()
assert(D.SendReport(win, "PARTY"))
locked = true
printed = {}
assert(Tick() and #sent == 1 and not M.report and Last():find("blocked", 1, true), "a lock mid-report ends it")
locked = false
Reset()
assert(D.SendReport(win, "PARTY"))
local handle = M.context.timers[D.ReportTick]
local tick = handle.tick
Settings({ enabled = false })
tick()
assert(#sent == 1 and not M.report, "a disabled module sent a late line")
Settings({ enabled = true })
win, other = D.windows[1], D.windows[2]
f.SetZone("none")

------------------------------------------------------------------ click-through at the regen edges
do
    function Region:EnableMouse(enabled) self.mouse = enabled end
    local function All(w, expected)
        local frames = { w.frame, w.header, w.body, w.grip }
        for _, button in pairs(w.buttons) do frames[#frames + 1] = button end
        for _, row in pairs(w.rows) do frames[#frames + 1] = row end
        if w.panel then
            frames[#frames + 1] = w.panel
            frames[#frames + 1] = w.panel.targetsTab
            frames[#frames + 1] = w.panel.spellsTab
            for _, row in pairs(w.bdRows) do frames[#frames + 1] = row end
        end
        for _, frame in ipairs(frames) do
            if (frame.mouse ~= false) ~= expected then return false end
        end
        return true
    end
    function Region:SetScale(scale) self.scale = scale end
    function Region:GetScale() return self.scale or 1 end
    function Region:GetEffectiveScale() return self.scale or 1 end
    -- The provider sees the new journal before Refresh creates the fourth and fifth windows.
    local id, previous = "damageMeter", NS.ProfileVariants
    local owner, party, otherOverlay, zoom
    local function yes() return true end
    local function noop() end
    local zoomJournal = { { path = { "suiteModules", id, "w4Scale" }, base = 125 } }
    local journal = { { path = { "suiteModules", id, "w5Scale" }, base = 100 },
        { path = { "suiteModules", id, "w5X" }, base = -20 } }
    local V = { BaseSnapshot = noop, Restore = noop, ResolveCurrent = noop, IsMaterialized = noop,
        IsRecording = function() return false end, HasExternalOverlay = function() return zoom or party or otherOverlay end,
        BaseJournal = function() return zoom and zoomJournal or party and journal end,
        Source = function(path)
            if zoom and path[2] == id and path[3] == "w4Scale" then return "Raid" end
            if party and path[2] == id and (path[3] == "w1X" or path[3] == "w5X" or path[3] == "w5Scale") then return "Group" end
        end }
    local function services()
        return { RegisterExternal = function(_, callbacks) owner = callbacks end }, V,
            { RegisterModule = noop, RebaseExternal = noop }, { Apply = noop }
    end
    local adapter = { DB = NS.DB, Database = { GetActiveProfileName = yes }, Dispatch = NS.Dispatch, SuiteOrder = {},
        HostBridge = { ActiveFrameProfileName = yes, CurrentFrameProfile = yes, ProfileVariantServices = services },
        SuiteCatalog = S.catalog, Suite = { started = true, instances = S.instances, CheckProfileValue = S.CheckProfileValue,
            ApplyAll = function() S.Apply(id, true) end } }
    assert(loadfile(root .. "/MSUF_Suite/Core/ProfileVariants.lua"))("MSUF_Suite", adapter)
    assert(adapter.ProfileVariants.Register() and not D.windows[4] and not D.windows[5])
    Settings({ w4Scale = 125, w4X = -24, w4Y = 16, w4AnchorWindow = 1 })
    NS.ProfileVariants, zoom, c.w4Scale = adapter.ProfileVariants, true, 200
    owner.Apply("SUITE_PROFILE_VARIANT_ACTIVATE")
    local fiveRows = M.style.headerSpace + 2 + 5 * M.style.barHeight + 4 * M.style.spacing
    group.raid = false
    Settings({ windowCount = 4, w1ClickThrough = 2, w2ClickThrough = 1, w4ClickThrough = 2, w4Type = 1,
        w4Height = fiveRows, w4RaidRows = 14, visibility = D.VISIBILITY.COMBAT })
    local extra = D.windows[4]
    local corner = extra.frame.points[1]
    local screenX, screenY = D.WindowScreenPosition(extra)
    assert(extra.frame.scale == 2 and screenX == -15 and screenY == 10 and corner[4] == -15 and corner[5] == 10,
        "first zoom inherited the wrong unit: " .. screenX .. "," .. screenY)
    assert(c.w4X == -24 and c.w4Y == 16, "temporary zoom rewrote base offsets: " .. c.w4X .. "," .. c.w4Y)
    -- A drag supplies frame units. Only the stored position belongs to the base zoom.
    do
        local frame = extra.frame
        local function Position(x, y, savedX, savedY, label)
            local point = frame.points[1]
            assert(point[4] == x and point[5] == y and c.w4X == savedX and c.w4Y == savedY,
                label .. " frame " .. point[4] .. "," .. point[5] .. " profile " .. c.w4X .. "," .. c.w4Y)
        end
        frame.right, frame.bottom = 1920 / 2 - 20, 15
        D.SaveGeometry(extra, false)
        Position(-20, 15, -32, 24, "zoom drag")
        Settings({ w4X = -24, w4Y = 16 })
        local _, elements = debug.getupvalue(MSUF_EditModeAPI.RegisterElement, 1)
        local mover = assert(elements.window4)
        frame.right, frame.bottom = 1920 / 2 - 15, 10
        local state = mover.captureState()
        local move = { state = state, deltaX = -10, deltaY = 10, phase = "preview" }
        assert(mover.movePosition(move))
        Position(-20, 15, -24, 16, "zoom preview")
        move.phase = "commit"
        assert(mover.movePosition(move))
        Position(-20, 15, -32, 24, "zoom commit")
        assert(mover.restoreState(state))
        Position(-15, 10, -24, 16, "zoom undo")
        -- Preserving a rounded axis requires its original value, not an inverse projection.
        Settings({ w4X = -23, w4Y = 17 })
        frame.right, frame.bottom = 1920 / 2 - 20, 11
        D.SaveGeometry(extra, false)
        Position(-20, 11, -32, 17, "drag X only")
        local horizontal = { state = mover.captureState(), deltaX = 10, deltaY = 0, phase = "commit" }
        assert(mover.movePosition(horizontal))
        Position(-15, 11, -24, 17, "edit X only")
        -- At 50%, inherited Y=17 projects to 43 and snaps to 44. A horizontal drag
        -- must preserve the rendered 44 and the original 17 on both input paths.
        c.w4Scale = 50
        owner.Apply("GROUP_ROSTER_UPDATE")
        for saved = 16, 17 do
            local visible = saved == 16 and 40 or 44
            Settings({ w4Y = saved })
            Position(-60, visible, -24, saved, "pixel-snapped origin")
            frame.right, frame.bottom = 1920 / .5 - 80, visible
            D.SaveGeometry(extra, false)
            Position(-80, visible, -32, saved, "pixel-snapped drag")
            Settings({ w4X = -24 })
            frame.right = 1920 / .5 - 60
            local snapped = { state = mover.captureState(), deltaX = -10, deltaY = 0, phase = "preview" }
            assert(mover.movePosition(snapped))
            Position(-80, visible, -24, saved, "pixel-snapped preview")
            snapped.phase = "commit"
            assert(mover.movePosition(snapped))
            Position(-80, visible, -32, saved, "pixel-snapped commit")
            assert(mover.restoreState(snapped.state))
            Position(-60, visible, -24, saved, "pixel-snapped undo")
        end
        Settings({ w4X = -24, w4Y = 16 })
    end
    zoom, c.w4Scale, c.windowCount = false, 125, 2
    -- The base must already be correct before a hidden window is synchronized again.
    owner.Apply("GROUP_ROSTER_UPDATE")
    assert(c.w4Scale == 125 and c.w4X == -24 and c.w4Y == 16,
        "hidden base after zoom: " .. c.w4X .. "," .. c.w4Y)
    assert(S.SetMany(id, { windowCount = 4, w4X = -40 }))
    assert(c.w4X == -40 and c.w4Y == 16 and extra.frame.points[1][5] == 16, "X-only edit inherited zoomed Y")
    assert(S.Set(id, "w4X", -24))
    S.Apply(id, true)
    NS.ProfileVariants = previous
    corner = extra.frame.points[1]
    assert(c.w4X == -24 and c.w4Y == 16 and corner[4] == -24 and corner[5] == 16, "first zoom changed the base")
    assert(extra.capacity == 5 and not extra.shown and #extra.rows == 5,
        "a combat-only window should prepare five visible slots without showing")
    group.raid = true
    f.Event("GROUP_ROSTER_UPDATE")
    assert(extra.capacity == 14 and not extra.shown and #extra.rows == 12,
        "the out-of-combat raid transition did not prepare the new bounded capacity")
    local prepared = extra.rows[6]
    Settings({ visibility = D.VISIBILITY.ALWAYS })
    assert(All(win, true) and All(other, true) and All(extra, true), "click-through In combat must leave windows usable outside combat")
    assert(extra.paintedRows == 3 and #extra.rows == 12, "the tall window should draw three and prepare only twelve rows")
    D.OpenBreakdown(win, 1)
    assert(win.panel and win.bd.open)
    f.SetCombat(true)
    f.Event("PLAYER_REGEN_DISABLED")
    assert(All(win, false) and All(other, true) and All(extra, false), "the combat start did not make the windows click-through")
    -- Rows made during the combat are click-through too.
    D.CloseBreakdown(win, true)
    local many = {}
    for i = 1, 14 do
        many[i] = { name = "P" .. i, class = "MAGE", guid = "Player-" .. i, total = 1000 * (15 - i), pps = 10, death = i }
    end
    f.SetRoster(many)
    D.MarkAll()
    D.PaintDirty()
    assert(extra.paintedRows == 14 and #extra.rows == 14 and extra.rows[6] == prepared
        and All(extra, false) and All(win, false), "combat overflow failed to reuse prepared rows or took the mouse")
    f.SetCombat(false)
    f.Event("PLAYER_REGEN_ENABLED")
    assert(All(win, true) and All(extra, true), "the combat end did not give the mouse back")
    group.raid = false
    f.Event("GROUP_ROSTER_UPDATE")
    f.SetRoster(roster)
    -- Always: click-through now, except while Edit Mode or the preview places windows, or for Mouseover windows.
    Settings({ w1ClickThrough = 3 })
    assert(All(win, false) and All(other, true), "Always must not wait for combat")
    assert(S.DamageMeterPreview(true) and All(win, true), "the preview needs the mouse to place windows")
    assert(S.DamageMeterPreview(false) and All(win, false))
    Settings({ visibility = 4 })
    assert(All(win, true), "a Mouseover window needs the mouse to appear")
    Settings({ visibility = 1 })
    assert(All(win, false))
    Settings({ w1ClickThrough = 1, windowCount = 2 })
    assert(All(win, true), "Never gives the mouse back")
    Settings({ w1Scale = 100, w1X = -20, w1Y = 20, w1AnchorWindow = 1, w5Scale = 100, w5X = -20, w5Y = 20,
        w5AnchorWindow = 1, w5Type = 1, w5OwnSpells = true, w5ClickThrough = 3 })
    NS.ProfileVariants = adapter.ProfileVariants
    for pass = 1, 2 do
        party, otherOverlay, c.windowCount, c.w1Scale, c.w5Scale = true, pass == 2, 5, 150, 150
        owner.Apply("GROUP_ROSTER_UPDATE")
        local fresh = D.windows[5]
        assert(fresh.bd.own and fresh.panel and All(fresh, false), "a new details panel took the mouse of a click-through window")
        assert(win.frame.scale == 1.5 and c.w1X == -20 and c.w1Y == 20 and fresh.frame.scale == 1.5 and c.w5X == -20)
        party, c.windowCount, c.w1Scale, c.w5Scale = false, pass == 1 and 2 or 5, 100, 100
        c.w1X, c.w1Y, c.w5X, c.w5Y = -20, 20, -20, 20
        owner.Apply("GROUP_ROSTER_UPDATE")
        if pass == 1 then assert(S.Set(id, "windowCount", 5)) end
        for _, i in ipairs({ 1, 5 }) do
            local frame, k = D.windows[i].frame, "w" .. i
            local point = frame.points[1]
            assert(frame.scale == 1 and c[k.."X"] == -20 and c[k.."Y"] == 20 and point[4] == -20 and point[5] == 20,
                "leaving a variant rescaled w" .. i .. ": " .. c[k.."X"] .. "," .. c[k.."Y"])
        end
    end
    NS.ProfileVariants = previous
    local fresh = D.windows[5]
    Settings({ w5OwnSpells = false, w5ClickThrough = 1, windowCount = 2 })
    assert(All(fresh, true), "the details panel did not get the mouse back")
    -- A newly selected profile has not yet bound this dormant fifth window.
    local modules = NS.DB.suite.modules
    local nextProfile = NS.CopyValue(c)
    modules[id] = nextProfile
    S.Apply(id, true)
    assert(nextProfile.windowCount == 2 and fresh.placedConfig ~= nextProfile)
    local rejected
    assert(not S.SetMany(id, { windowCount = 5, w5Scale = 150, w5X = -20, w5Y = 20 }, function()
        rejected = fresh.placedConfig == nextProfile and fresh.cfgScale == 1.5
        return false
    end))
    assert(rejected and nextProfile.windowCount == 2 and nextProfile.w5Scale == 100)
    assert(S.Set(id, "windowCount", 5))
    local point = fresh.frame.points[1]
    assert(nextProfile.w5X == -20 and nextProfile.w5Y == 20 and point[4] == -20 and point[5] == 20,
        "rejected first binding changed offsets: " .. nextProfile.w5X .. "," .. nextProfile.w5Y)
    modules[id] = c
    S.Apply(id, true)
end

------------------------------------------------------------------ window scale keeps the saved position
do
    local frame = win.frame
    Settings({ w1Scale = 100, w1X = -100, w1Y = 50 })
    Settings({ w1Scale = 150 })
    assert(frame.scale == 1.5, "the window frame did not take its scale")
    assert(c.w1X == -67 and c.w1Y == 33, "a new scale must keep the corner in place: " .. c.w1X .. "," .. c.w1Y)
    local point = frame.points[1]
    assert(point[1] == "BOTTOMRIGHT" and point[4] * 1.5 == -100 and point[5] * 1.5 == 50,
        "the scaled window did not re-anchor to its original screen pixels")
    Settings({ w1Scale = 100 })
    assert(frame.scale == 1 and c.w1X == -100 and c.w1Y == 50, "scale back to 100% must restore the position")
    -- A change that brings its own offsets (profile, reset, import) keeps them.
    Settings({ w1Scale = 150, w1X = -300 })
    assert(c.w1X == -300 and c.w1Y == 50, "an explicit position was rescaled")
    win.placedConfig = {}
    Settings({ w1Scale = 100 })
    assert(c.w1X == -300, "another profile's offsets were rescaled")
    -- Reset Window submits both offsets even when the preview already placed them at their defaults.
    local rules = S.catalog.damageMeter.rules
    local reset = { w1Scale = rules.w1Scale.default, w1X = rules.w1X.default, w1Y = rules.w1Y.default }
    Settings({ w1Scale = 150, w1X = reset.w1X + 1, w1Y = reset.w1Y })
    assert(S.ResetKeys("damageMeter", reset))
    assert(c.w1X == reset.w1X and c.w1Y == reset.w1Y, "reset with different X lost its position")
    assert(S.Set("damageMeter", "w1Scale", 150) and c.w1X == -13, "scale alone moved the corner")
    Settings({ w1X = reset.w1X, w1Y = reset.w1Y })
    f.SetCombat(true)
    assert(not S.ResetKeys("damageMeter", reset) and c.w1Scale == 150, "reset accepted in combat")
    f.SetCombat(false)
    assert(S.ResetKeys("damageMeter", reset))
    point = frame.points[1]
    assert(c.w1Scale == 100 and frame.scale == 1 and c.w1X == reset.w1X and c.w1Y == reset.w1Y
        and point[4] == reset.w1X and point[5] == reset.w1Y, "reset rescaled explicit defaults: " .. c.w1X .. "," .. c.w1Y)
    -- Reapplying unchanged settings still restores the anchor, without changing the saved corner.
    frame:ClearAllPoints()
    assert(S.ResetKeys("damageMeter", reset))
    point = assert(frame.points[1], "repeated reset skipped placement")
    assert(point[4] == reset.w1X and point[5] == reset.w1Y and c.w1X == reset.w1X and c.w1Y == reset.w1Y)
    Settings({ w1Scale = 150, w1Y = reset.w1Y })
    assert(c.w1X == reset.w1X and c.w1Y == reset.w1Y, "batch rescaled an unchanged explicit Y")
    assert(not S.SetMany("damageMeter", reset, function() return false end))
    assert(c.w1Scale == 150 and c.w1X == reset.w1X and c.w1Y == reset.w1Y, "rollback rescaled restored offsets")
    -- No placement happens between writes while the meter is disabled.
    local id = "damageMeter"
    local function DisableAt(scale)
        Settings({ w1Scale = scale, w1X = reset.w1X, w1Y = reset.w1Y })
        assert(S.Set(id, "enabled", false) and not M.active)
    end
    local function Reuse(scale, x, y)
        assert(S.Set(id, "enabled", true) and M.active and D.windows[1] == win)
        assert(frame.scale == scale / 100 and c.w1X == x and c.w1Y == y, "reused position: " .. c.w1X .. "," .. c.w1Y)
    end
    -- Cancelling a variant recording restores into the same active module table.
    do
        local previous = NS.ProfileVariants
        assert(loadfile(root .. "/MSUF_Suite/Core/ProfileVariants.lua"))("MSUF_Suite", NS)
        local variants, restore, capture = NS.ProfileVariants
        for i = 1, 60 do
            local name, callback = debug.getupvalue(variants.Register, i)
            if name == "Restore" then restore = callback end
            if name == "Snapshot" then capture = callback end
        end
        NS.ProfileVariants = previous
        local function CancelEdit(edit, during, resolve)
            local base, valid = capture({ [id] = c })
            assert(valid)
            variants.IsRecording = function() return true end
            NS.ProfileVariants = variants
            if during then during() end
            if edit then assert(S.ResetKeys(id, edit)) end
            assert(capture({ [id] = c }), "could not snapshot the edited variant")
            assert(restore({}, base) and win.placedConfig == c, "another profile invalidated the active position")
            assert(restore(NS.DB.suite.modules, base))
            NS.ProfileVariants = previous
            if resolve then resolve() else S.Apply(id, true) end
        end
        local function RejectEdit(edit)
            local called = false
            assert(not S.SetMany(id, edit, function() called = true return false end) and called)
        end
        CancelEdit(reset)
        assert(c == S.Config(id) and frame.scale == 1.5 and c.w1X == reset.w1X and c.w1Y == reset.w1Y,
            "variant cancellation rescaled the restored position: " .. c.w1X .. "," .. c.w1Y)
        -- Consume the deferred position inside the recording, then compare with the same edit without recording.
        local function RecordedEnable(start, explicit, edit, patch)
            local x, y = explicit and reset.w1X or -13, explicit and reset.w1Y or 13
            local function Prepare()
                DisableAt(start)
                if start == 150 then assert(S.ResetKeys(id, reset)) end
                assert(S.Set(id, "w1Scale", 150))
                if explicit then Settings({ w1X = reset.w1X, w1Y = reset.w1Y }) end
            end
            Prepare()
            Reuse(150, x, y)
            local anchor = frame.points[1]
            Prepare()
            CancelEdit(edit, function()
                if patch then
                    -- Core applies an existing variant directly after the base snapshot, before Suite settings run.
                    local zoom, valid = variants.VariantFieldValue(id, "w1Scale", patch)
                    assert(valid and zoom == patch)
                    c.w1Scale = zoom
                    S.Apply(id, true)
                    assert(not M.active and not c.enabled)
                    Reuse(zoom, explicit and -30 or reset.w1X, explicit and 30 or reset.w1Y)
                else
                    Reuse(150, x, y)
                end
            end)
            assert(not c.enabled and not M.active and c.w1Scale == 150 and c.w1X == reset.w1X and c.w1Y == reset.w1Y)
            Reuse(150, x, y)
            assert(frame.points[1][4] == anchor[4] and frame.points[1][5] == anchor[5], "variant cancellation moved the frame")
        end
        RecordedEnable(100, true, reset)
        RecordedEnable(100, false, reset)
        RecordedEnable(100, false)
        RecordedEnable(150, false)
        RecordedEnable(100, false, reset, 100)
        RecordedEnable(100, true, nil, 100)
        RecordedEnable(100, false, nil, 100)
        CancelEdit(nil, function() assert(S.Set(id, "w1Scale", 100)) end)
        assert(frame.scale == 1.5 and c.w1X == -13 and c.w1Y == 13, "scale edited during recording changed the base")
        -- Core resolves the next patch between restoring the base and applying the meter.
        local function GroupPosition()
            c.w1Scale, c.w1X, c.w1Y = 150, -40, 40
            S.Apply(id, true)
            local p = frame.points[1]
            assert(c.w1X == -40 and c.w1Y == 40 and frame.scale == 1.5 and p[4] == -40 and p[5] == 40,
                "restored base rescaled the next variant: " .. c.w1X .. "," .. c.w1Y)
        end
        Settings(reset)
        GroupPosition()
        Settings(reset)
        CancelEdit(nil, nil, GroupPosition)
        Settings(reset)
        CancelEdit(nil, function() Settings({ w1Scale = 150, w1X = -40, w1Y = 40 }) end, GroupPosition)
        DisableAt(100)
        for pass = 1, 2 do
            CancelEdit(nil, function()
                c.enabled, c.w1Scale, c.w1X, c.w1Y = true, 150, -80, 40
                S.Apply(id, true)
                local p = frame.points[1]
                assert(c.w1X == -80 and c.w1Y == 40 and p[4] == -80 and p[5] == 40,
                    "opening the same variant moved the meter on pass " .. pass)
            end)
            assert(not c.enabled and not M.active and c.w1Scale == 100 and c.w1X == -20 and c.w1Y == 20)
        end
        Reuse(100, -20, 20)
        -- Discarding an edit restores the scale the offsets belong to, even before the next placement.
        DisableAt(100)
        assert(S.Set(id, "w1Scale", 150))
        Reuse(150, -13, 13)
        DisableAt(150)
        assert(S.Set(id, "w1Scale", 100))
        Reuse(100, -30, 30)
        for _, discard in ipairs({ CancelEdit, RejectEdit }) do
            DisableAt(100)
            assert(S.Set(id, "w1Scale", 150) and c.w1X == reset.w1X and c.w1Y == reset.w1Y)
            if discard == CancelEdit then discard() else discard({ w1Width = c.w1Width == 300 and 301 or 300 }) end
            assert(not c.enabled and not M.active and c.w1Scale == 150)
            Reuse(150, -13, 13)

            DisableAt(100)
            assert(S.Set(id, "w1Scale", 150))
            discard(reset)
            assert(not c.enabled and not M.active and c.w1Scale == 150 and c.w1X == reset.w1X and c.w1Y == reset.w1Y)
            Reuse(150, -13, 13)

            DisableAt(100)
            assert(S.Set(id, "w1Scale", 150))
            Settings({ w1X = reset.w1X, w1Y = reset.w1Y })
            discard(reset)
            Reuse(150, reset.w1X, reset.w1Y)

            DisableAt(150)
            discard(reset)
            assert(not c.enabled and not M.active and c.w1Scale == 150 and S.Set(id, "w1Scale", 100))
            Reuse(100, -30, 30)
            assert(frame.points[1][4] == -30 and frame.points[1][5] == 30, "discarded position reached the frame")
        end
    end
    DisableAt(100)
    assert(S.ResetKeys(id, reset) and S.Set(id, "w1Scale", 150))
    Reuse(150, -13, 13)
    DisableAt(150)
    assert(S.ResetKeys(id, reset))
    Reuse(100, reset.w1X, reset.w1Y)
    DisableAt(100)
    assert(S.Set(id, "w1Scale", 150))
    Settings({ w1X = reset.w1X, w1Y = reset.w1Y })
    Reuse(150, reset.w1X, reset.w1Y)
    local options = { M = {}, catalog = S.catalog, Combat = NS.InCombat, SetMany = S.SetMany,
        Get = function(module, key) return S.Config(module)[key] end }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/DamageMeter/DamageMeterWindows.lua"))("MSUF_Suite_Options", options)
    local saved = { w2Scale = c.w2Scale, w2Width = c.w2Width, w2Height = c.w2Height, w2RaidRows = c.w2RaidRows, w2X = c.w2X, w2Y = c.w2Y }
    Settings({ w2Scale = 150, w2Width = c.w1Width, w2Height = c.w1Height, w2RaidRows = c.w1RaidRows })
    DisableAt(100)
    assert(S.ResetKeys(id, reset) and options.MeterWindows.Copy(2, 1, { size = true }))
    Reuse(150, -13, 13)
    Settings(saved)
    -- Rescaled offsets stay inside their setting.
    Settings({ w1Scale = 100, w1X = -4000 })
    Settings({ w1Scale = 50 })
    assert(c.w1X == -4000, "a rescaled offset left its range")
    -- Saving a drag: the frame's edges are in its own scale.
    Settings({ w1Scale = 150, w1X = -67, w1Y = 33 })
    frame.right, frame.bottom = 1920 / 1.5 - 200, 40
    D.SaveGeometry(win, false)
    assert(c.w1X == -200 and c.w1Y == 40, "a dragged scaled window saved " .. c.w1X .. "," .. c.w1Y)
    Settings({ w1Scale = 100, w1X = -20, w1Y = 20 })
    frame.right, frame.bottom = 1920 - 30, 25
    D.SaveGeometry(win, false)
    assert(c.w1X == -30 and c.w1Y == 25, "an unscaled window saved a different position than before")
end

------------------------------------------------------------------ smooth fill
do
    local function Paint()
        D.MarkAll()
        D.PaintDirty()
        return f.Row(win, 1).bar
    end
    -- The fixture's Enum lacks it; every declared client has it (client_api_snapshot.json).
    Enum.StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 }
    Settings({ smoothFill = 1 })
    local bar = Paint()
    assert(bar.valueArgs == 0 and bar.rangeArgs == 0, "Off must keep the plain bar writes")
    Settings({ smoothFill = 2 })
    bar = Paint()
    assert(bar.valueArgs == 1 and bar.valueFill == 1 and bar.rangeArgs == 1 and bar.rangeFill == 1,
        "On must ease the bar's range and value")
    -- Protected values go to the same C writes.
    api.secret = true
    local writes = bar.valueWrites
    bar = Paint()
    assert(bar.valueWrites > writes and bar.valueFill == 1, "protected values must reach the smooth write")
    api.secret = false
    Settings({ smoothFill = 1 })
    bar = Paint()
    assert(bar.valueArgs == 0 and bar.rangeArgs == 0, "turning smooth fill off restores the plain writes")
end

------------------------------------------------------------------ Hide in Delves
do
    -- A Delve: scenarios report their own instance type, the client's Delve
    -- test tells them apart (the audit contract covers the other scenarios).
    C_DelvesUI = { HasActiveDelve = function() return true end }
    f.SetZone("scenario")
    Settings({ windowCount = 2, w1HideDungeon = true, w1HideDelve = false, w2HideDungeon = false, w2HideDelve = true })
    D.EvaluateVisibility()
    assert(win.shown and not other.shown, "Hide in Delves must hide only the window that has it")
    f.SetZone("party")
    D.EvaluateVisibility()
    assert(not win.shown and other.shown, "Hide in dungeons no longer owns scenarios, and still owns dungeons")
    f.SetZone("none")
    Settings({ w1HideDungeon = false, w2HideDelve = false })
    D.EvaluateVisibility()
    D.HeaderButtonClick(win.buttons.settings)
    local item = assert(Find(f.GetMenu(), "Hide in Delves"), "the window menu lacks Hide in Delves")
    item.callback(item.data)
    assert(c.w1HideDelve == true, "the menu entry did not set Hide in Delves")
    Settings({ w1HideDelve = false })
    -- Profiles from before the option keep their behaviour: derived once.
    local stored = { suite = { schema = 1, modules = { damageMeter = {
        w1HideDungeon = true, w2HideDungeon = false, w3HideDungeon = true, w3HideDelve = false } } } }
    S.Normalize(stored)
    local saved = stored.suite.modules.damageMeter
    assert(saved.w1HideDelve == true, "a profile that hid in dungeons must keep hiding in Delves")
    assert(saved.w2HideDelve == false, "a profile that showed in dungeons must keep showing in Delves")
    assert(saved.w3HideDelve == false, "a stored choice must not be derived again")
    saved.w1HideDungeon, saved.w1HideDelve = true, false
    S.Normalize(stored)
    assert(saved.w1HideDelve == false, "unticking Hide in Delves must stick")
    local fresh = { suite = { schema = 1, modules = {} } }
    S.Normalize(fresh)
    assert(fresh.suite.modules.damageMeter.w1HideDelve == false and fresh.suite.modules.damageMeter.w1HideDungeon == false)
end

------------------------------------------------------------------ meter per role next to Mythic+
do
    local role, specIndex, keyActive = "DAMAGER", 1, false
    C_SpecializationInfo = { GetSpecialization = function() return specIndex end,
        GetSpecializationInfo = function(index) return 250 + index, "Spec", "", 0, role end }
    C_ChallengeMode = { IsChallengeModeActive = function() return keyActive end }
    local function Spec(newRole)
        role = newRole
        f.Event("PLAYER_SPECIALIZATION_CHANGED", "player")
    end
    local DAMAGE_TAKEN, HEALING, DPS = TYPE.DamageTaken + 2, TYPE.HealingDone + 2, TYPE.Dps + 2
    local previousIconStyle = c.iconStyle
    Settings({ windowCount = 2, w1Type = 1, w2Type = 3, w1RoleTank = 1, w1RoleHealer = 1, w1RoleDamager = 1,
        w2RoleTank = 1, w2RoleHealer = 1, w2RoleDamager = 1, w1MythicType = 1, w2MythicType = 1,
        iconStyle = D.ICON.CLASS })
    assert(not f.Registered("PLAYER_SPECIALIZATION_CHANGED"), "role events must stay off while every role keeps its meter")
    Settings({ w1RoleTank = DAMAGE_TAKEN, w1RoleHealer = HEALING, w2RoleHealer = DPS })
    assert(f.Registered("PLAYER_SPECIALIZATION_CHANGED"), "role events are needed once a role has a meter")
    Spec("TANK")
    assert(win.meterType == TYPE.DamageTaken and c.w1Type == TYPE.DamageTaken + 1 and other.meterType == TYPE.HealingDone,
        "tank did not get its meter")
    Spec("HEALER")
    assert(win.meterType == TYPE.HealingDone and other.meterType == TYPE.Dps, "healer did not switch both windows")
    Spec("DAMAGER")
    assert(win.meterType == TYPE.HealingDone and other.meterType == TYPE.Dps, "Keep must leave the meters alone")
    -- Another specialization of the same role keeps a meter the player picked.
    Spec("HEALER")
    D.SetWindowType(win, TYPE.Absorbs)
    Spec("HEALER")
    assert(win.meterType == TYPE.Absorbs, "a change inside one role overrode a manual pick")
    -- Login re-applies; later world entries do not.
    f.Event("PLAYER_ENTERING_WORLD", false, false)
    assert(win.meterType == TYPE.Absorbs, "a zone change overrode a manual pick")
    f.Event("PLAYER_ENTERING_WORLD", true, false)
    assert(win.meterType == TYPE.HealingDone, "the first world entry did not apply the role meter")

    -- Mythic+: a window with a Mythic+ meter belongs to it while a key runs.
    Settings({ w1MythicType = TYPE.Interrupts + 2, w1RoleTank = DAMAGE_TAKEN, w1RoleHealer = HEALING,
        w2RoleTank = TYPE.Absorbs + 2 })
    Spec("TANK")
    assert(win.meterType == TYPE.DamageTaken and other.meterType == TYPE.Absorbs, "outside a key the role meter applies")
    keyActive = true
    f.Event("CHALLENGE_MODE_START")
    assert(win.meterType == TYPE.Interrupts and other.meterType == TYPE.Absorbs, "the key's start must win over the role meter")
    Spec("HEALER")
    assert(win.meterType == TYPE.Interrupts, "a role meter overrode the Mythic+ meter during the key")
    assert(other.meterType == TYPE.Dps, "a window without a Mythic+ meter still follows its role")
    f.Event("PLAYER_ENTERING_WORLD", true, false)
    assert(win.meterType == TYPE.Interrupts, "a login in the key overrode the Mythic+ meter")
    keyActive = false
    Spec("TANK")
    assert(win.meterType == TYPE.DamageTaken and other.meterType == TYPE.Absorbs, "after the key the role meter applies again")
    -- A Mythic+ choice of Keep leaves the window to its role, key or not.
    Settings({ w1MythicType = 1 })
    keyActive = true
    Spec("HEALER")
    assert(win.meterType == TYPE.HealingDone, "Keep at Mythic+ start must not block the role meter")
    keyActive = false
    Settings({ w1RoleTank = 1, w1RoleHealer = 1, w2RoleTank = 1, w2RoleHealer = 1 })
    assert(not f.Registered("PLAYER_SPECIALIZATION_CHANGED"), "role events stay registered after the last role meter is gone")
    Settings({ iconStyle = previousIconStyle })
end

------------------------------------------------------------------ preview (last: it switches the module off)
do
    assert(originalLoad(root .. "/MSUF_Suite_DamageMeter/Preview.lua"))("MSUF_Suite_DamageMeter", private)
    M:Disable()
    M.active = false
    local config = S.Config("damageMeter")
    config.w1Width, config.w1Height, config.w1Type, config.w1Session = 300, 170, 1, 1
    config.w1Scale, config.smoothFill = 150, 1
    local stage = CreateFrame("Frame", nil, UIParent)
    local preview = assert(S.DamageMeterDrawMenuPreview(stage, 1))
    assert(preview.previewZoom == 1.5, "the preview did not hand the page the window's scale")
    local bar = preview.rows[1].bar
    assert(bar.valueArgs == 0, "Off: the preview bars write plainly")
    config.smoothFill = 2
    S.DamageMeterDrawMenuPreview(stage, 1)
    local log = bar.valueLog
    assert(#log >= 2 and log[#log].value == 125000 and log[#log].fill == 1 and log[#log - 1].value == 0
        and log[#log - 1].fill == nil, "turning smooth fill on must show the bars easing in from empty")
    config.w1Scale = 100
    assert(S.DamageMeterDrawMenuPreview(stage, 1).previewZoom == 1)
    local writes = #log
    config.w1Width = 310
    S.DamageMeterDrawMenuPreview(stage, 1)
    for i = writes + 1, #log do assert(log[i].value ~= 0, "a later redraw emptied the bars again") end
end

print("Damage meter report: lines and format, channels, refusals, staggering, click-through, scale, smooth fill, Delves and role meters passed")
