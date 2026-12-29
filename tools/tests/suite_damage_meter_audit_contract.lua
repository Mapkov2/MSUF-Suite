local root = assert(arg[1], "repository root required")
local forever = arg[2] == "Forever"
-- Damage meter audit fixes: Hide in Delves matches Delves only; the Mythic+
-- reset is hidden where there are no keystones (WoW Forever); the header timer
-- size and offsets grey with its switch; a threat window offers no fights (its
-- header has no Session button, its fight and spell settings are greyed); the
-- page answers to the names players know from other meters; a chat report
-- escapes "|" and a failed send cannot wedge the next report.
-- Retail runs the base meter fixture, WoW Forever (argument "Forever") the
-- threat fixture, which loads the meter with the Forever client model.
MSUF_DM_FEATURE_TESTS = true
local originalLoad, private = loadfile
loadfile = function(path)
    local chunk = assert(originalLoad(path))
    return function(addon, namespace)
        if path:find("MSUF_Suite_DamageMeter/Data.lua", 1, true) then private = namespace end
        return chunk(addon, namespace)
    end
end
dofile(root .. "/tools/tests/" .. (forever and "suite_damage_meter_threat_contract.lua"
    or "suite_damage_meter_contract.lua"))
loadfile = originalLoad
local D, S, M, NS = private.DamageMeter, private.Suite, private.DamageMeter.M, MSUFSuite
local rules = S.catalog.damageMeter.rules
local ID = "damageMeter"
local function Settings(values) assert(S.SetMany(ID, values)) end

------------------------------------------------------------------ the options page, loaded without Menu2
-- A stand-in for everything the page asks of the options host: any name is a
-- function that returns itself, so Build runs through and registers its gate.
local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
local registered
-- The settings the gate reads: the page's own copy, so the runtime stays as it is.
local values = { windowCount = 2, w1Type = 1, w2Type = 3 }
local P = setmetatable({
    Suite = NS, S = { Config = function() return values end }, catalog = S.catalog, SearchPreparers = {}, Gates = {},
    Get = function(_, key)
        if values[key] == nil then return rules[key].default end
        return values[key]
    end,
    RegisterPage = function(page) registered = page end,
}, { __index = function() return Any end })
assert(originalLoad(root .. "/MSUF_Suite_Options/Pages/DamageMeter/DamageMeter.lua"))("MSUF_Suite_Options", P)
assert(registered and registered.key == "suite_damageMeter", "the page did not register")
registered.build(Any)
local gate = assert(P.Gates[ID], "the page registered no gate")

------------------------------------------------------------------ search aliases
do
    local aliases = {}
    for _, alias in ipairs(registered.aliases) do aliases[alias] = true end
    for _, word in ipairs({ "meter", "dps", "details", "skada", "recount" }) do
        assert(aliases[word], "the page lacks the search alias '" .. word .. "'")
    end
end

------------------------------------------------------------------ header timer greying
do
    for _, key in ipairs({ "headerTimerSize", "headerTimerOffsetX", "headerTimerOffsetY" }) do
        assert(rules[key].enableKey == "headerTimer" and not rules[key].hidden,
            key .. " must grey with the header timer switch")
    end
    -- Show combat time has no row: the timers' switches (editor gate) turn it on, so they never wait for it.
    assert(rules.headerTimer.enableKey == nil and rules.timer.enableKey == nil, "a timer switch waits for Show combat time")
end

------------------------------------------------------------------ the Mythic+ reset
do
    assert(rules.mythicReset.hidden == (forever or nil), "the Mythic+ reset must be hidden on Forever only")
    for i = 1, NS.DamageMeterMaxWindows do
        assert(rules["w" .. i .. "MythicSwap"].hidden == (forever or nil)
            and rules["w" .. i .. "MythicType"].hidden == (forever or nil), "the window Mythic+ choices follow the client")
    end
    if forever then
        assert(S.Config(ID).mythicReset == true and not D.WantsMythicEvents(),
            "Forever listens for keystones, so the reset would have an effect")
    end
end

------------------------------------------------------------------ window fight settings
do
    for _, key in ipairs({ "w1Session", "w1SyncSession", "w2Session", "w2SyncSession", "w1Width" }) do
        assert(gate({ key = key }, key) == true, key .. " must stay editable on a meter window")
    end
    local ok, reason, target = gate({ key = "w3Session" }, "w3Session")
    assert(ok == false and reason:find("3", 1, true) and target == "windowCount", "a hidden window must name the required count")
    if forever then
        values.w2Type = D.THREAT + 1
        local reasons = { w2Session = "Threat windows do not use fights.", w2SyncSession = "Threat windows do not use fights.",
            w2AutoCurrent = "Threat windows do not use fights.", w2OwnSpells = "Threat windows do not list spells." }
        for key, want in pairs(reasons) do
            ok, reason, target = gate({ key = key }, key)
            assert(ok == false and reason == want and target == "w2Type", key .. " must grey on a threat window")
        end
        -- A pick can show another meter in the same window: then its fights and spells count there.
        for _, pick in ipairs({ "CombatType", "WipeType", "RoleTank", "RoleHealer", "RoleDamager" }) do
            for _, meter in ipairs({ D.THREAT, D.TYPE.DamageDone }) do
                values["w2" .. pick] = meter + 2
                for key in pairs(reasons) do
                    assert(gate({ key = key }, key) == (meter ~= D.THREAT), ("%s with %s set to meter %d"):format(key, pick, meter))
                end
            end
            values["w2" .. pick] = nil
        end
        for _, key in ipairs({ "w2Width", "w2Height", "w2X", "w1Session", "w1SyncSession", "w1OwnSpells", "w1AutoCurrent" }) do
            assert(gate({ key = key }, key) == true, key .. " greyed without a threat window reason")
        end
        values.w2Type = 3
    else
        assert(NS.DamageMeterThreatType == nil, "Retail has no threat meter")
    end
end

------------------------------------------------------------------ Hide in Delves (Retail fixture)
if not forever then
    local f = assert(MSUF_DM_FIXTURE)
    local delve, reads = false, 0
    C_DelvesUI = { HasActiveDelve = function() reads = reads + 1; return delve end }
    f.SetCombat(false)
    f.SetZone("none")
    f.SetRoster({ { name = "Tank-Realm", class = "WARRIOR", guid = "Player-Tank", total = 1500000, pps = 15000, death = 17 } })
    f.api.secret, f.api.empty, f.api.targetMode = false, false, false
    -- Window 1 hides in dungeons only, window 2 in Delves only.
    Settings({ enabled = true, windowCount = 2, visibility = 1, w1Type = 1, w2Type = 3,
        w1HideDungeon = true, w1HideDelve = false, w2HideDungeon = false, w2HideDelve = true })
    local first, second = D.windows[1], D.windows[2]
    local function Zone(kind, active)
        f.SetZone(kind)
        delve = active
        D.EvaluateVisibility()
    end
    Zone("none", false)
    assert(first.shown and second.shown and reads == 0, "outside instances nothing hides, and no Delve is asked for")
    Zone("party", false)
    assert(not first.shown and second.shown and reads == 0, "a dungeon is not a scenario: no Delve lookup")
    Zone("scenario", true)
    assert(first.shown and not second.shown, "a Delve must hide with Hide in Delves only")
    assert(reads == 1, "one Delve lookup per visibility pass")
    Zone("scenario", false)
    assert(not first.shown and second.shown, "another scenario must keep following Hide in dungeons")
    -- A protected answer is no Delve and must not be compared.
    Zone("scenario", f.Secret("delve"))
    assert(not first.shown and second.shown, "a protected Delve answer must read as no Delve")
    Settings({ w1HideDungeon = false, w2HideDelve = false })
    Zone("none", false)
end

------------------------------------------------------------------ per-window load conditions and event ownership
do
    local f = MSUF_DM_FIXTURE
    local function Event(name)
        assert(M.events[name], "expected event: " .. name)
        local frame = M.context.frame
        frame:GetScript("OnEvent")(frame, name)
    end
    local originalInGroup, originalUnitExists = IsInGroup, UnitExists
    local inGroup, hasTarget = false, false
    IsInGroup = function() return inGroup end
    UnitExists = function(unit)
        if unit == "target" then return hasTarget end
        return originalUnitExists and originalUnitExists(unit)
    end
    if f then f.SetCombat(false) end
    M.inCombat = false
    Settings({ enabled = true, windowCount = 2, visibility = 1, w1Type = 1, w2Type = 3,
        w1LoadVisibility = 3, w2LoadVisibility = 4, w1GroupCondition = 2, w1RequireTarget = true })
    local first, second = D.windows[1], D.windows[2]
    assert(not first.shown and second.shown and M.events.PLAYER_TARGET_CHANGED and M.events.GROUP_ROSTER_UPDATE,
        "hidden windows must still listen for conditions that can reveal them")
    if f then f.SetCombat(true) end
    Event("PLAYER_REGEN_DISABLED")
    assert(not first.shown and not second.shown and not M.events.DAMAGE_METER_CURRENT_SESSION_UPDATED,
        "the out-of-combat window or the targetless window remained active during combat")
    hasTarget = true
    Event("PLAYER_TARGET_CHANGED")
    assert(first.shown and not second.shown and M.events.DAMAGE_METER_CURRENT_SESSION_UPDATED,
        "acquiring a target did not reveal the combat window or restore its data events")
    inGroup = true
    Event("GROUP_ROSTER_UPDATE")
    assert(not first.shown, "joining a group did not hide the solo window")
    inGroup = false
    Event("GROUP_ROSTER_UPDATE")
    assert(first.shown, "leaving the group did not restore the solo window")
    hasTarget = false
    Event("PLAYER_TARGET_CHANGED")
    assert(not first.shown and not M.events.DAMAGE_METER_CURRENT_SESSION_UPDATED, "losing the target kept the window active")
    if f then f.SetCombat(false) end
    Event("PLAYER_REGEN_ENABLED")
    assert(not first.shown and second.shown, "the out-of-combat window did not return")
    Settings({ visibility = 5, w1LoadVisibility = 1, w1GroupCondition = 1, w1RequireTarget = false, w2LoadVisibility = 5,
        w2ClickThrough = 3 })
    assert(not first.shown and second.shown and second.faded and not second.passive,
        "window mouseover did not override the shared Never choice or blocked interaction")
    assert(not M.events.PLAYER_TARGET_CHANGED, "the target event remained without a target condition")
    values.visibility, values.w2LoadVisibility = 5, 5
    assert(not gate(rules.w2ClickThrough, "w2ClickThrough"), "click-through was editable on a mouseover window")
    values.visibility, values.w2LoadVisibility = 4, 2
    assert(gate(rules.w2ClickThrough, "w2ClickThrough"), "shared mouseover incorrectly disabled click-through")
    M.preview = true
    D.EvaluateVisibility()
    assert(first.shown and second.shown, "load conditions blocked the preview")
    M.preview = false
    D.EvaluateVisibility()
    assert(not first.shown and second.shown, "closing the preview failed to restore load conditions")
    IsInGroup, UnitExists = originalInGroup, originalUnitExists
    Settings({ visibility = 1, w1LoadVisibility = 1, w2LoadVisibility = 1, w2ClickThrough = 1 })
end

------------------------------------------------------------------ chat report (Retail fixture)
-- Chat refuses a lone "|": a Bar value format or a "|" separator prints one.
-- A send that raises must not leave the report in flight.
if not forever then
    local f = assert(MSUF_DM_FIXTURE)
    local sent, failing = {}, false
    C_ChatInfo = { InChatMessagingLockdown = function() return false end,
        SendChatMessage = function(text)
            if failing then error("chat rejected the line") end
            sent[#sent + 1] = text
        end }
    DEFAULT_CHAT_FRAME = { AddMessage = function() end }
    f.SetCombat(false)
    f.SetZone("none")
    f.SetRoster({
        { name = "Tank-Realm", class = "WARRIOR", guid = "Player-Tank", total = 1500000, pps = 15000, death = 17 },
        { name = "Me", class = "MAGE", guid = "Player-1", total = 900000, pps = 9000, death = 34, isLocal = true },
        { name = "Healer-Realm", class = "PRIEST", guid = "Player-Heal", total = 300000, pps = 3000, death = 51 },
    })
    Settings({ w1Type = 1, w1Session = 1, reportLines = 2, numberFormat = 5, valueOrder = 3, valueSeparator = 4 })
    D.MarkAll()
    D.PaintDirty()
    local win = D.windows[1]

    -- Say outside an instance sends every line at once.
    assert(D.SendReport(win, "SAY") and #sent == 4, "the report did not go out")
    local bars
    for _, text in ipairs(sent) do
        local rest = text:gsub("||", "")
        assert(not rest:find("|", 1, true), "chat would refuse the line '" .. text .. "'")
        bars = bars or text:find("||", 1, true)
    end
    assert(bars, "the custom layout prints bars: they must go out doubled")
    assert(not M.report, "the report stayed in flight")

    -- The first line raises.
    sent, failing = {}, true
    assert(not pcall(D.SendReport, win, "SAY"), "the stand-in send did not raise")
    assert(M.report == nil, "a raising send left the report in flight")
    failing, sent = false, {}
    assert(D.SendReport(win, "SAY") and #sent == 4, "the next report could not start")

    -- A later line raises, one line per tick in a group.
    f.SetGroup(true)
    sent = {}
    assert(D.SendReport(win, "PARTY") and #sent == 1 and M.report, "a group report sends line by line")
    failing = true
    assert(not pcall(D.ReportTick), "the stand-in send did not raise")
    assert(M.report == nil, "a raising later line left the report in flight")
    failing, sent = false, {}
    assert(D.SendReport(win, "PARTY") and #sent == 1, "the next group report could not start")
    D.CancelReport()
    f.SetGroup(false)
end

------------------------------------------------------------------ target filter (Retail fixture)
-- An attacker row that is no player (pet, guardian, totem, NPC) is left out;
-- a name that fits several players, or a protected name, fails the filter.
if not forever then
    local f = assert(MSUF_DM_FIXTURE)
    local win = D.windows[1]
    local attacker
    local source = C_DamageMeter.GetCombatSessionSourceFromType
    C_DamageMeter.GetCombatSessionSourceFromType = function(kind, meter, guid, creature)
        local detail = source(kind, meter, guid, creature)
        if meter == D.TYPE.EnemyDamageTaken and attacker ~= nil then
            detail.combatSpells[1].combatSpellDetails.unitName = attacker
        end
        return detail
    end
    local roster = {
        { name = "Tank-Realm", class = "WARRIOR", guid = "Player-Tank", total = 1500000, pps = 15000, death = 17 },
        { name = "Me", class = "MAGE", guid = "Player-1", total = 900000, pps = 9000, death = 34, isLocal = true },
    }
    f.SetRoster(roster)
    f.api.secret, f.api.empty, f.api.targetMode = false, false, true
    Settings({ w1Type = 1, w1Session = 1 })
    assert(D.SelectTarget(win, { name = "Boss", guid = "Creature-0-99", creature = 99 }))
    -- What the filtered window ranks after the first boss ability (Tank, 1000) came from `name`.
    local function Ranking(name)
        attacker = name
        D.InvalidateTargets()
        D.Paint(win)
        return win.session
    end
    local function Names(session)
        local list = {}
        for _, row in ipairs(session.combatSources) do list[#list + 1] = row.name .. "=" .. row.totalAmount end
        return table.concat(list, ",")
    end
    assert(Names(Ranking(nil)) == "Tank-Realm=1600,Me=700", "the unchanged boss ranking")
    for _, pet in ipairs({ "Imp", "Tank-OtherRealm", "" }) do
        local session = assert(Ranking(pet), "the attacker '" .. pet .. "' failed the whole target filter")
        assert(Names(session) == "Me=700,Tank-Realm=600", "the attacker '" .. pet .. "' was credited to a player")
    end
    -- Two sources share the short name "Tank", which the boss's other abilities use: it cannot pick one.
    f.SetRoster({
        { name = "Tank-RealmA", class = "WARRIOR", guid = "Player-A", total = 1500000, pps = 15000, death = 17 },
        { name = "Tank-RealmB", class = "WARRIOR", guid = "Player-B", total = 900000, pps = 9000, death = 34 },
    })
    assert(Ranking("Tank") == nil and win.status.text == "Target data unavailable",
        "an ambiguous attacker must fail the filter, not be guessed")
    -- A protected attacker name is never compared.
    f.SetRoster(roster)
    assert(Ranking(f.Secret("attacker")) == nil and win.status.text == "Target data unavailable",
        "a protected attacker name must fail the filter")
    C_DamageMeter.GetCombatSessionSourceFromType = source
    attacker, f.api.targetMode = nil, false
    D.ClearTarget(win)
    D.InvalidateTargets()
    D.Paint(win)
end

------------------------------------------------------------------ a threat window has no Session button (Forever fixture)
if forever then
    local win = assert(D.windows[1], "the threat fixture left no window")
    local c = S.Config(ID)
    c.headerVisible, c.headerSelectors, c.targetSelector = true, true, true
    local step = math.min(c.headerIconSize, c.headerHeight) + 2
    local function X(button) return button.points[#button.points][4] end
    local function Slot(index) return -3 - (index - 1) * step end
    D.SetWindowType(win, 0)
    D.StyleHeader(win)
    local buttons = win.buttons
    assert(buttons.session.shown and buttons.type.shown and buttons.target.shown, "a damage window shows all five buttons")
    assert(X(buttons.settings) == Slot(1) and X(buttons.reset) == Slot(2) and X(buttons.session) == Slot(3)
        and X(buttons.type) == Slot(4) and X(buttons.target) == Slot(5), "the damage window's button slots changed")
    local timerAt = X(win.timer)
    D.SetWindowType(win, D.THREAT)
    assert(win.meterType == D.THREAT and win.styleGen == M.styleGen, "the window did not switch to threat in place")
    assert(not buttons.session.shown and not buttons.session.configuredShown, "a threat window must not offer fights")
    assert(not buttons.sessionToggle.configuredShown, "Threat must not have a fight toggle")
    D.OpenTypeMenu(win, win.header)
    assert(not D.typePanel.sessionButtons[1].shown and not D.typePanel.sessionButtons[2].shown)
    D.HideTypeMenu()
    assert(buttons.settings.shown and buttons.reset.shown and buttons.type.shown and not buttons.target.shown,
        "a threat window keeps settings, reset and the meter picker")
    assert(X(buttons.settings) == Slot(1) and X(buttons.reset) == Slot(2) and X(buttons.type) == Slot(3),
        "the meter picker must close the Session button's slot")
    assert(X(win.timer) == -3 - 3 * step - 2 and X(win.timer) > timerAt, "the header timer must follow the shorter button row")
    -- Without header selectors the row is settings and reset in both cases.
    c.headerSelectors = false
    D.StyleHeader(win)
    assert(buttons.settings.shown and buttons.reset.shown and not buttons.session.shown and not buttons.type.shown,
        "turning the selectors off leaves settings and reset")
    c.headerSelectors = true
    D.SetWindowType(win, 0)
    assert(buttons.session.shown and X(buttons.session) == Slot(3) and X(buttons.type) == Slot(4),
        "leaving threat must bring the Session button back")
end

------------------------------------------------------------------ hover-only and Dark Mode header controls
do
    local win = assert(D.windows[1], "the fixture left no window")
    assert(S.GetActionTrackerMeterAnchor() == win.header, "the live Damage Done window did not publish its header")
    local settings, reset, typeButton = win.buttons.settings, win.buttons.reset, win.buttons.type
    local glyph = settings.icon
    local region = getmetatable(glyph)
    function region:SetDesaturated(dark) self.desaturated = dark end
    function region:SetVertexColor(r, g, b) self.tint = {r, g, b} end
    local function Right(region) return region.points[#region.points][4] end
    local function CheckControls(alpha, titleRight)
        assert(settings.alpha == alpha and reset.alpha == alpha, "header controls did not follow hover visibility")
        assert(win.title.shown and Right(win.title) == titleRight, "the title did not get the available header width")
    end

    assert(rules.headerButtonStyle.default == 1 and rules.headerButtonStyle.choices[2] == "Midnight Dark",
        "existing profiles must retain the default button style and be able to choose Midnight Dark")
    D.SetWindowType(win, 0)
    win.hover = false
    Settings({headerVisible = true, headerSelectors = false, headerOutside = true, headerMouseover = true,
        headerTimer = false, combatTime = true, headerButtonStyle = 2, titleOffsetX = 0, showTitle = true})
    local c = S.Config(ID)
    local visibleRight = -5 - 2 * (math.min(c.headerIconSize, c.headerHeight) + 2) - 12
    local toggle = assert(win.buttons.sessionToggle, "the header must have one C/O toggle")
    assert(not win.buttons.current and not win.buttons.overall, "the old pair of header buttons is still present")
    D.SetWindowSession(win, D.SESSION.CURRENT)
    assert(toggle.label.text == "C" and toggle.alpha == 0 and toggle.shown,
        "the compact header must keep the toggle ready for hover")
    CheckControls(0, -5)
    assert(glyph.desaturated and glyph.tint[1] == glyph.tint[2] and glyph.tint[2] == glyph.tint[3] and glyph.tint[3] < 1,
        "Midnight Dark must desaturate and tint the existing atlas glyphs")
    assert(typeButton.bars[1].color[1] == glyph.tint[1] and win.buttons.target.label.textColor[1] == glyph.tint[1],
        "drawn and text-only controls must use the same Midnight Dark color")
    local titleRed, titleGreen, titleBlue = S.RGB(c.titleColor)
    assert(win.title.textColor[1] == titleRed and win.title.textColor[2] == titleGreen and win.title.textColor[3] == titleBlue,
        "the button style changed the title's custom color")

    D.HoverEnter(win.header)
    CheckControls(1, visibleRight)
    assert(toggle.alpha == 1)
    toggle.scripts.OnClick(toggle)
    assert(win.cfgSession == D.SESSION.OVERALL and toggle.label.text == "O")
    toggle.scripts.OnClick(toggle)
    assert(win.cfgSession == D.SESSION.CURRENT and toggle.label.text == "C")
    D.SetWindowSession(win, D.SESSION.CURRENT, 7, 65)
    assert(win.sessionID == 7 and win.buttons.session.label.text == "#" and toggle.label.text == "C",
        "the pinned fight must remain identifiable")
    toggle.scripts.OnClick(toggle)
    assert(not win.sessionID and win.cfgSession == D.SESSION.OVERALL and toggle.label.text == "O",
        "the toggle did not leave the pinned fight")
    toggle.scripts.OnClick(toggle)
    D.HeaderClick(win.header, "RightButton")
    local currentTile, overallTile = unpack(D.typePanel.sessionButtons)
    assert(currentTile.shown and currentTile.arrow.text == "C" and overallTile.shown and overallTile.arrow.text == "O",
        "right-click meter picker must include both session shortcuts")
    overallTile.scripts.OnClick(overallTile)
    assert(win.cfgSession == D.SESSION.OVERALL and toggle.label.text == "O" and not D.typePanel:IsShown(),
        "the menu choice did not update the header toggle")
    toggle.scripts.OnClick(toggle)
    win.header.IsMouseOver = function() return true end
    D.HoverLeave(settings)
    CheckControls(1, visibleRight)
    win.header.IsMouseOver = nil
    D.HoverLeave(win.header)
    CheckControls(0, -5)

    win.menuPreview = true
    D.StyleHeader(win)
    CheckControls(1, visibleRight)
    win.menuPreview = nil
    Settings({headerButtonStyle = 1})
    CheckControls(0, -5)
    assert(glyph.desaturated == false and glyph.tint[1] == 1 and glyph.tint[2] == 1 and glyph.tint[3] == 1,
        "selecting the default style must restore the original atlas colors")
    Settings({headerSelectors = true})
    assert(win.buttons.session.shown and win.buttons.session.label.text == "v" and toggle.label.text == "C",
        "the fight dropdown must remain available without duplicating the C/O glyph")
    Settings({headerSessionShortcuts = false})
    assert(not toggle.shown and win.buttons.session.label.text == "C")
    D.HeaderClick(win.header, "RightButton")
    assert(currentTile.shown and overallTile.shown, "disabling the header shortcuts hid the picker entries")
    D.HideTypeMenu()
end

------------------------------------------------------------------ Remove window (the options page's button)
do
    Settings({ windowCount = 4, visibility = 1, w2Type = 3, w2X = -500, w2Y = 500,
        w3Type = 5, w3Width = 333, w3Height = 160, w3Scale = 125, w3AnchorWindow = 3, w3AnchorGap = 10,
        w4AnchorWindow = 4, timerWindow = 4 })
    local c = S.Config(ID)
    local first, removed, child, docked = unpack(D.windows, 1, 4)
    assert(not D.CloseWindow(first), "window 1 must stay")
    assert(D.CloseWindow(removed), "window 2 was not removed")
    assert(c.windowCount == 3 and c.w2Type == 5 and c.w2Width == 333, "window 3 did not move up into slot 2")
    assert(D.windows[1] == first and D.windows[2] == child and D.windows[3] == docked and not removed.shown,
        "removing one window replaced or hid another window")
    assert(c.w2AnchorWindow == 1 and c.w2X == -400 and c.w2Y == 230,
        "a window attached to the removed window did not keep its screen position")
    assert(c.w3AnchorWindow == 3 and D.AnchorParent(3) == child, "another window lost its surviving anchor")
    assert(c.timerWindow == 3, "the docked timer lost its surviving window")
    assert(c.w4AnchorWindow == rules.w4AnchorWindow.default, "the freed slot kept old settings")
    assert(not D.CloseWindow(removed), "the removed frame closed another window")

    local write = S.SetMany
    S.SetMany = function() return false end
    local closed = D.CloseWindow(child)
    S.SetMany = write
    assert(not closed and c.windowCount == 3 and D.windows[2] == child and child.index == 2 and child.shown
        and D.windows[3] == docked and docked.index == 3, "a refused delete changed the live windows")

    local pending = assert(S.DamageMeterPrepareCloseWindow(3))
    assert(D.CloseWindow(docked) and c.timerWindow == 2, "the timer did not fall back to the preceding window")
    Settings({ windowCount = 3, w3Type = 3 })
    assert(D.windows[3] == docked and not pending() and c.windowCount == 3 and c.w3Type == 3,
        "a pending confirmation deleted a replacement in the same slot")
    for index = 3, 2, -1 do
        local remove = assert(S.DamageMeterPrepareCloseWindow(index))
        assert(remove() and not remove(), "one confirmation removed more than one window")
    end
    assert(c.windowCount == 1 and D.windows[1] == first and first.shown and not S.DamageMeterPrepareCloseWindow(1)
        and not S.DamageMeterPrepareCloseWindow(2), "the last window was not protected")
end

print("Damage meter audit: Delves, reports, Mythic+ reset, header timer and buttons, threat fights, search aliases and Remove window passed")
