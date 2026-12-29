local root = assert(arg[1], "repository root required")
MSUF_DM_FEATURE_TESTS = true
dofile(root .. "/tools/tests/suite_damage_meter_contract.lua")
local f = assert(MSUF_DM_FIXTURE)
local D, S, M, api = f.D, f.S, f.M, f.api
local roster = {
    { name = "Tank-Realm", class = "WARRIOR", spec = 132355, guid = "Player-Tank", total = 1500000, pps = 15000 },
    { name = "Me", class = "MAGE", spec = 135932, guid = "Player-1", total = 900000, pps = 9000, isLocal = true },
    { name = "Healer-Realm", class = "PRIEST", spec = 135940, guid = "Player-Heal", total = 300000, pps = 3000 },
}
local function Settings(values) assert(S.SetMany("damageMeter", values)) end
f.SetCombat(false)
f.SetZone("none")
f.SetGroup(false)
f.SetRoster(roster)
api.secret, api.targetMode, api.empty = false, true, false
Settings({ enabled = true, windowCount = 2, visibility = 1, w1Type = 1, w2Type = 1,
    w1Session = 1, w2Session = 1, showPlayer = false, headerHeight = 22,
    headerSelectors = true, hoverTooltip = true, tooltipRows = 3, inlineRecap = false })
local win, other = D.windows[1], D.windows[2]

-- The client refuses even SetText("") on a font string without a font. Columns can start
-- hidden: no share, and no rate in a count meter, whose total row clears both.
do
    local setText, fontless = f.Region.SetText, {}
    f.Region.SetText = function(self, ...)
        if self.kind == "FontString" and not self.font then
            local caller = debug.getinfo(2, "Sl")
            fontless[#fontless + 1] = caller.short_src:match("[^/\\]+$") .. ":" .. caller.currentline
        end
        return setText(self, ...)
    end
    Settings({ numberFormat = f.NS.DamageMeterValueFormat.COLUMNS, percent = false, totalRow = true,
        w2Type = D.TYPE.Interrupts + 1 })
    f.Region.SetText = setText
    local damage, counts = win.rows[1], other.rows[1]
    assert(damage.columns and damage.rateText:IsShown() and not damage.percentText:IsShown()
        and counts.columns and not counts.rateText:IsShown() and not counts.percentText:IsShown(),
        "the test needs columns that start hidden")
    assert(#fontless == 0, "a hidden value column got text before a font: " .. table.concat(fontless, ", "))
    Settings({ numberFormat = 3, totalRow = false, w2Type = 1 })
end

do
    local raid, savedIsInRaid = false, IsInRaid
    IsInRaid = function() return raid end
    local normalRows = win.capacity
    Settings({ numberFormat = f.NS.DamageMeterValueFormat.COLUMNS, percent = true,
        w1RaidRows = 12, w2AnchorWindow = 2, w2AnchorGap = 16 })
    local link = other.frame.points[1]
    assert(link[2] == win.frame and link[3] == "BOTTOMRIGHT" and link[5] == -16,
        "second meter did not anchor below the first")
    local first = win.rows[1]
    assert(first.columns and first.rateText:IsShown() and first.percentText:IsShown(),
        "column mode did not lay out the visible row")
    assert(not D.AnchorParent(1), "window one accepted a forward or self anchor")
    raid = true
    f.Event("GROUP_ROSTER_UPDATE")
    assert(win.capacity == 12, "entering a raid did not use its row count")
    raid = false
    f.Event("GROUP_ROSTER_UPDATE")
    assert(win.capacity == normalRows, "leaving a raid did not restore the normal height")
    IsInRaid = savedIsInRaid
    Settings({ numberFormat = 3, percent = false, w1RaidRows = 0, w2AnchorWindow = 1 })
    assert(not first.rateText:IsShown() and not first.percentText:IsShown(),
        "switching back left column widgets on the meter")
end

local boss = { name = "Boss", guid = "Creature-0-99", creature = 99 }
local add = { name = "Add", guid = "Creature-0-100", creature = 100 }

-- Actual header action -> native choice -> ranked target-only rows.
assert(win.buttons.target.shown, "Damage Done lacks its direct target selector")
D.HeaderButtonClick(win.buttons.target)
assert(f.GetMenu().scrollExtent, "a long list of enemies runs off the screen")
f.Pick(f.GetMenu(), "Boss")
assert(win.damageTarget and win.damageTarget.creature == 99, "target menu did not select the enemy")
assert(win.session.totalAmount == 2300 and win.session.combatSources[1].totalAmount == 1600
    and win.session.combatSources[2].totalAmount == 700, "target ranking shows overall or incomplete amounts")
assert(win.title.text == "Damage Done: Boss", "selected target is absent from the title")
D.OpenBreakdown(win, 1)
assert(#win.bd.source.combatSpells == 2 and win.bd.source.totalAmount == 1600,
    "target click opened all-target spells")
D.CloseBreakdown(win, true)
local sourceCalls = api.source
local targets, count, sum = D.TargetGroups(win, win.session.combatSources[1])
assert(count == 1 and sum == 1600 and targets[1].name == "Boss" and api.source == sourceCalls,
    "target hover fetched or displayed other targets")

-- Window snapshot deduplication may never mix two filters or filtered/unfiltered views.
D.MarkAll()
D.PaintDirty()
assert(win.session.totalAmount == 2300 and other.session.totalAmount == 2700000,
    "filtered session leaked into another window")
assert(D.SelectTarget(other, add))
D.MarkAll()
D.PaintDirty()
assert(win.session.totalAmount == 2300 and other.session.totalAmount == 700,
    "different selected targets shared one cached session")
local old = win.filteredCache
assert(M.watchTypes[D.TYPE.EnemyDamageTaken][0], "selected target does not hear inverse updates")
f.Event("DAMAGE_METER_COMBAT_SESSION_UPDATED", D.TYPE.EnemyDamageTaken, 0)
f.RunPaint()
assert(win.filteredCache ~= old and other.filteredCache ~= old, "inverse update kept the target cache")

-- Missing optional session duration must not erase the native target DPS.
do
    local get = C_DamageMeter.GetCombatSessionFromType
    C_DamageMeter.GetCombatSessionFromType = function(kind, meter)
        local session = get(kind, meter)
        session.durationSeconds = nil
        return session
    end
    D.InvalidateTargets()
    D.Paint(win)
    assert(win.session.combatSources[1].amountPerSecond == 16, "nil duration invented zero target DPS")
    C_DamageMeter.GetCombatSessionFromType = get
end

-- An attacker row that fits no player (a pet, guardian, totem or NPC) is left out of the ranking, never
-- credited to a player: the first boss ability (Tank, 1000) is the unknown attacker's, so Tank keeps 600 of 1600.
-- The audit contract covers names that fit several players and protected names.
for _, attacker in ipairs({ "UnknownPet", "Tank-OtherRealm" }) do
    local original = C_DamageMeter.GetCombatSessionSourceFromType
    C_DamageMeter.GetCombatSessionSourceFromType = function(kind, meter, guid, creature)
        local detail = original(kind, meter, guid, creature)
        if meter == D.TYPE.EnemyDamageTaken then detail.combatSpells[1].combatSpellDetails.unitName = attacker end
        return detail
    end
    D.InvalidateTargets()
    D.Paint(win)
    local list = assert(win.session, "an attacker that is no player erased the ranking: " .. attacker).combatSources
    assert(#list == 2 and list[1].name == "Me" and list[1].totalAmount == 700
        and list[2].name == "Tank-Realm" and list[2].totalAmount == 600, attacker .. " was credited to a player")
    C_DamageMeter.GetCombatSessionSourceFromType = original
    D.InvalidateTargets()
    D.Paint(win)
end

-- Hidden windows hear no data events; the reveal must discard cached target totals.
do
    local original = C_DamageMeter.GetCombatSessionSourceFromType
    S.ToggleDamageMeterViews()
    assert(not win.shown and not f.Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED"))
    C_DamageMeter.GetCombatSessionSourceFromType = function(kind, meter, guid, creature)
        local detail = original(kind, meter, guid, creature)
        if meter == D.TYPE.EnemyDamageTaken then detail.combatSpells[1].totalAmount = 2000 end
        return detail
    end
    S.ToggleDamageMeterViews()
    f.RunPaint()
    assert(win.session.combatSources[1].totalAmount == 2600, "reveal retained stale target totals")
    C_DamageMeter.GetCombatSessionSourceFromType = original
end
f.Event("DAMAGE_METER_RESET")
assert(not win.damageTarget and win.title.text == "Damage Done", "reset left the selected target title")
assert(D.SelectTarget(win, boss))
f.Event("DAMAGE_METER_CURRENT_SESSION_UPDATED")
f.RunPaint()
assert(not win.damageTarget and win.title.text == "Damage Done", "new current fight retained a previous target selection")

-- Opt-in sync includes only opted-in windows; historic IDs remain runtime-only.
Settings({ windowCount = 3, w3Type = 3, w1SyncSession = true, w2SyncSession = true, w3SyncSession = false })
local third = D.windows[3]
D.SetWindowSession(win, D.SESSION.CURRENT, 7, 75)
assert(win.sessionID == 7 and other.sessionID == 7 and third.sessionID == nil, "fight sync ignored membership")
Settings({ autoCurrent = false, w1AutoCurrent = 2, w2AutoCurrent = 3 })
D.ClearPins()
assert(win.sessionID == nil and other.sessionID == 7, "per-window auto-current override ignored shared/off choice")
Settings({ w1MythicSwap = true, w2MythicSwap = false, w1MythicType = 4 })
D.MythicStart()
assert(win.meterType == D.TYPE.HealingDone and not win.sessionID and not win.overall,
    "M+ start did not apply selected type/current")
D.MythicEnd()
assert(win.overall and other.sessionID == 7, "M+ completion changed a window without opt-in")
D.SetWindowSession(win, D.SESSION.CURRENT, 7, 75)
D.MythicEnd()
assert(win.sessionID == 7, "M+ completion replaced a manually pinned historical fight")
do
    local threat, session = D.THREAT, other.sessionID
    D.THREAT = #f.NS.DamageMeterTypeLabels
    D.SelectSession({ index = 1, meterType = D.THREAT }, D.SESSION.OVERALL, nil, nil)
    assert(other.sessionID == session, "threat window originated fight synchronization")
    D.THREAT = threat
end
D.SetWindowSession(win, D.SESSION.CURRENT, nil, nil)

-- Safe class resolution requires a current unique class AND a unique native source.
do
    local oldGUID, oldClass = UnitGUID, UnitClassBase
    local units = { player = roster[2], party1 = roster[1], party2 = roster[3] }
    UnitGUID = function(unit) return units[unit] and units[unit].guid end
    UnitClassBase = function(unit) return units[unit] and units[unit].class end
    f.SetZone("party")
    f.SetGroup(true)
    Settings({ w1Type = 1, w1MythicSwap = false, w1MythicType = 1 })
    D.SnapshotIdentities()
    local secretRow = { sourceGUID = f.Secret("guid"), sourceCreatureID = nil,
        classFilename = "WARRIOR", specIconID = f.Secret("spec"), isLocalPlayer = false }
    assert(D.Identity(secretRow, win) == "Player-Tank", "unique verified party identity did not resolve")
    S.ToggleDamageMeterViews()
    S.ToggleDamageMeterViews()
    assert(D.Identity(secretRow, win) == "Player-Tank", "visibility restored before the roster was ready")
    f.Event("ZONE_CHANGED_NEW_AREA")
    assert(D.Identity(secretRow, win) == "Player-Tank", "world change dropped the roster")
    assert(D.Identity({ sourceGUID = f.Secret("guid"), classFilename = "WARRIOR", specIconID = 132354 }, win) == nil,
        "a readable icon of another specialization resolved to the party member")
    assert(D.Identity({ sourceGUID = f.Secret("guid"), sourceCreatureID = f.Secret("creature"),
        classFilename = "WARRIOR", specIconID = f.Secret("spec") }, win) == nil,
        "an unreadable creature borrowed the party member's GUID")
    assert(D.Identity(secretRow, { meterType = D.TYPE.HealingDone }) == nil,
        "damage identity snapshot resolved an untracked healing source")
    assert(D.Identity(secretRow, { meterType = D.TYPE.DamageDone, sessionID = 7 }) == nil,
        "live identity snapshot resolved a historical source")
    f.SetCombat(true)
    api.secret = true
    f.Event("PLAYER_REGEN_DISABLED")
    D.OpenBreakdown(win, 1)
    assert(not win.bd.blocked and win.bd.guid == "Player-Tank", "actual combat click did not use plain party identity")
    f.Event("GROUP_ROSTER_UPDATE")
    assert(D.Identity(secretRow, win) == nil, "combat roster change retained a stale identity")
    f.SetCombat(false)
    api.secret = false
    f.Event("PLAYER_REGEN_ENABLED")
    D.CloseBreakdown(win, true)
    units.party3 = { guid = "Player-New", class = "WARRIOR" }
    D.SnapshotIdentities()
    assert(D.Identity(secretRow, win) == nil, "duplicate current class guessed a player")
    units.party3 = nil
    for _, spec in ipairs({ 132355, 0, f.Secret("old spec") }) do
        roster[4] = { name = "OldTank", class = "WARRIOR", spec = spec,
            guid = "Player-Old", total = 500, pps = 5 }
        D.SnapshotIdentities()
        assert(D.Identity(secretRow, win) == nil, "departed source row resolved to a replacement player")
    end
    roster[4] = nil
    for _, spec in ipairs({ 0, f.Secret("tank spec"), 132355 }) do
        roster[1].spec = spec
        D.SnapshotIdentities()
        assert(D.Identity(secretRow, win) == "Player-Tank", "a party member without a readable icon did not resolve")
    end
    -- A combat-only window must be ready before the first restricted row arrives.
    for _, mode in ipairs({
        { 1, 1, true }, { 2, 1, false }, { 2, 1, false, wipe = 4 },
        { 1, 3, false, base = 3, combat = 2 }, { 2, 1, false, base = 3, combat = 2 }, { 1, 3, false },
    }) do
        Settings({ windowCount = 1, visibility = mode[1], w1LoadVisibility = mode[2], w1ClickThrough = 1,
            w1Type = mode.base or 1, w1CombatType = mode.combat or 1, w1WipeType = mode.wipe or 1 })
        for pull = 1, 2 do
            assert(win.shown == mode[3] and f.Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED") == mode[3])
            api.secret = true
            f.Event("PLAYER_REGEN_DISABLED")
            f.SetCombat(true)
            local row, before = f.Row(win, 1), api.source
            assert(win.shown and win.meterType == D.TYPE.DamageDone and f.NS.IsSecret(win.session.combatSources[1].sourceGUID))
            row:GetScript("OnEnter")(row)
            assert(api.source == before + 1 and api.lastGUID == "Player-Tank" and M.tip.rows[1]:IsShown(),
                "party hover lost the pre-combat identity")
            row:GetScript("OnLeave")(row)
            row:GetScript("OnClick")(row, "LeftButton")
            assert(win.bd.guid == "Player-Tank" and not win.bd.blocked and win.bdRows[1]:IsShown(),
                "party click lost the pre-combat identity")
            D.CloseBreakdown(win, true)
            if mode.wipe and pull == 1 then
                f.Event("ENCOUNTER_END", 1, "Boss", 16, 5, 0)
                assert(win.overlay == "wipe" and win.meterType == D.TYPE.HealingDone)
            end
            f.SetCombat(false)
            api.secret = false
            f.Event("PLAYER_REGEN_ENABLED")
            f.RunAfters(.5)
        end
    end
    -- A quick repull can precede both restriction release and the late refresh.
    for _, mode in ipairs({ { 2, 3 }, { 3, 6 }, { 3, 6, pick = true }, { 2, 6, pick = true } }) do
        Settings({ windowCount = mode.pick and 1 or 2, visibility = 1, w1Session = D.SESSION.CURRENT,
            w1LoadVisibility = mode[1], w2LoadVisibility = mode[2],
            w1Type = 1, w2Type = 1, w1CombatType = 1, w2CombatType = 1, w1WipeType = 1, w2WipeType = 1 })
        api.secret = true
        for pull = 1, 3 do
            f.Event("PLAYER_REGEN_DISABLED")
            f.SetCombat(true)
            assert(D.Identity(secretRow, win) == (pull < 3 and "Player-Tank" or nil),
                "quick repull lost a verified identity or reused it after a roster change")
            if mode.pick and pull == 1 then
                D.ToggleWindowSession(win)
                assert(win.overall and M.pendingWrites and M.pendingWrites.w1Session == D.SESSION.OVERALL
                    and M.config.w1Session == D.SESSION.CURRENT, "combat session pick was not queued")
            elseif pull == 2 then
                roster[1].guid = "Player-Replacement"
                f.Event("GROUP_ROSTER_UPDATE")
                assert(D.Identity(secretRow, win) == nil, "combat roster change retained the previous tank")
            end
            f.SetCombat(false)
            f.Event("PLAYER_REGEN_ENABLED")
            if mode.pick and pull == 1 then
                assert(D.lateJob.pending and not M.pendingWrites and M.config.w1Session == D.SESSION.OVERALL
                    and win.overall, "combat session pick was not saved before the repull")
            end
        end
        api.secret = false
        f.RunAfters(.5)
        assert(D.Identity(secretRow, win) == "Player-Replacement", "late refresh missed the new tank")
        roster[1].guid = "Player-Tank"
        f.Event("GROUP_ROSTER_UPDATE")
    end
    Settings({ windowCount = 1, w1LoadVisibility = 3, w1Session = D.SESSION.CURRENT })
    -- A second window can open while the first is waiting for a quick repull.
    local exists, target = UnitExists, false
    UnitExists = function(unit)
        if unit == "target" then return target end
        if unit == "party3" then return units.party3 ~= nil end
        return exists and exists(unit) or false
    end
    local fetch, reads, partial = C_DamageMeter.GetCombatSessionFromType, 0
    C_DamageMeter.GetCombatSessionFromType = function(session, kind)
        local result = fetch(session, kind)
        if session == D.OVERALL and kind == D.TYPE.DamageDone and not M.inCombat then
            reads = reads + 1
            local rows = result.combatSources
            if partial == "former" then
                rows[4].classFilename, rows[4].sourceGUID = nil, f.Secret("former")
            elseif partial == "missing" then table.remove(rows, 1)
            elseif partial == "rejected" then rows[1].sourceGUID = f.Secret("tank")
            elseif partial == "partialLocked" then table.remove(rows, 3)
            elseif partial == "initial" then
                rows[3].sourceGUID = f.Secret("healer")
                table.remove(rows, 1)
            elseif partial == "mixed" then rows[3].sourceGUID = f.Secret("healer")
            elseif partial == "foreign" then rows[1].sourceGUID, rows[3].sourceGUID = "Player-Other", f.Secret("healer")
            elseif partial == "unclear" then rows[1].classFilename = f.Secret("class")
            elseif partial == "conflict" then rows[1].sourceGUID, rows[3].classFilename = "Player-Other", f.Secret("class")
            elseif partial == "unclearOther" then rows[3].classFilename = f.Secret("class")
            elseif partial == "double" then rows[4] = { classFilename = "WARRIOR", sourceGUID = f.Secret("other") }
            elseif partial == "empty" then result.combatSources = {} end
        end
        return result
    end
    local function Reveal(mode, window)
        if mode == 2 then
            target = true
            f.Event("PLAYER_TARGET_CHANGED")
        else
            window.frame:GetScript("OnEnter")(window.frame)
        end
        assert(window.shown and not window.faded and M.dataVisible and reads <= 1)
    end
    local function CheckSpells(index, expected, window)
        window = window or win
        local row, before = f.Row(window, index), api.source
        assert(row.index == index and f.NS.IsSecret(window.session.combatSources[index].sourceGUID))
        row:GetScript("OnEnter")(row)
        local hover = api.source - before
        if expected then assert(api.lastGUID == expected and M.tip.rows[1]:IsShown()) end
        row:GetScript("OnLeave")(row)
        row:GetScript("OnClick")(row, "LeftButton")
        assert(hover == (expected and 1 or 0) and api.source == before + 2 * hover
            and window.bd.guid == expected and not not window.bd.blocked == not expected, "wrong party spells on a restricted row")
        D.CloseBreakdown(window, true)
    end
    -- A settings refresh can precede restriction release and the late party snapshot.
    for _, case in ipairs({
        {}, { invalidate = "GROUP_ROSTER_UPDATE" }, { invalidate = "ZONE_CHANGED_NEW_AREA" }, { mixed = true },
        { tooltip = true }, { tooltip = true, mixed = true }, { session = true }, { hover = true }, { hover = true, missing = true },
    }) do
        partial = (case.mixed or case.missing) and "missing" or nil
        Settings({ windowCount = 1, w1LoadVisibility = 2, w1Session = case.session and D.SESSION.OVERALL or D.SESSION.CURRENT })
        f.Event("ZONE_CHANGED_NEW_AREA")
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, not (case.mixed or case.missing) and "Player-Tank" or nil)
        CheckSpells(3, "Player-Heal")
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        assert(M.dataVisible and not M.prepareParty and D.lateJob.pending)
        api.secret, partial, reads = not case.mixed, case.mixed and "mixed" or nil, 0
        if case.session then
            assert(win.overall)
            D.ToggleWindowSession(win)
            assert(not win.overall and M.config.w1Session == D.SESSION.CURRENT and M.dataVisible)
        elseif case.tooltip then
            Settings({ tooltipRows = 4 })
            assert(M.dataVisible and not win.overall and not M.prepareParty)
        elseif case.hover then
            Settings({ w1LoadVisibility = 5 })
            assert(win.shown and win.faded and not M.dataVisible and not M.prepareParty)
        else
            Settings({ w1LoadVisibility = 3 })
            assert(not M.anyShown and M.prepareParty)
        end
        local changeReads = reads
        if case.invalidate then f.Event(case.invalidate) end
        assert(D.lateJob.pending)
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        if case.hover then
            win.frame.mouseOver = true
            Reveal(5, win)
        end
        CheckSpells(1, not (case.invalidate or case.missing) and "Player-Tank" or nil)
        CheckSpells(3, not case.invalidate and "Player-Heal" or nil)
        assert(changeReads == (case.mixed and 1 or 0), "unexpected Overall reads before repull " .. changeReads)
        if case.hover then
            win.frame.mouseOver = false
            win.frame:GetScript("OnLeave")(win.frame)
        end
        api.secret = false
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        f.RunAfters(.5)
        if case.tooltip then Settings({ tooltipRows = 3 }) end
    end
    -- The fixture does not propagate UIParent visibility to the meter's child probe.
    local function ParentVisible(visible)
        if visible then UIParent:Show() else UIParent:Hide() end
        local probe = M.visibilityProbe
        probe:GetScript(visible and "OnShow" or "OnHide")(probe)
        assert(M.uiHidden == not visible)
    end
    -- A restricted late reply must be checked again when the data becomes readable.
    for _, path in ipairs({
        "release", "visible", "double", "doubleVisible", "resume", "recover", "hiddenPull", "hiddenAlways", "faded", "partial", "reset",
    }) do
        local hiddenPull = path == "hiddenPull" or path == "hiddenAlways"
        local visible = path == "visible" or path == "doubleVisible"
        local double = path == "double" or path == "doubleVisible"
        partial = path == "partial" and "partialLocked" or nil
        Settings({ windowCount = 1, w1Session = D.SESSION.CURRENT, w1LoadVisibility = (visible or path == "hiddenAlways") and 2 or 3 })
        f.Event("ZONE_CHANGED_NEW_AREA")
        if path == "resume" then
            reads = 0
            ParentVisible(false)
            ParentVisible(true)
            assert(reads == 0 and not D.lateJob.pending, "showing an idle UI scheduled a party refresh")
        end
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, "Player-Tank")
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        assert(D.lateJob.pending)
        reads = 0
        if path == "release" or visible or double then
            f.RunAfters(.5)
            assert(reads == 1 and not D.lateJob.pending and D.HasIdentities())
            api.secret, partial, reads = false, double and "double" or "foreign", 0
            local base, classes = UnitClassBase, 0
            UnitClassBase = function(unit) classes = classes + 1 return base(unit) end
            f.Event("ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Inactive)
            UnitClassBase = base
            assert(classes == 0, "release reread a complete party on " .. path)
        elseif path == "resume" or path == "recover" or hiddenPull then
            ParentVisible(false)
            assert(not D.lateJob.pending)
            api.secret, partial = false, "foreign"
            f.Event("ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Inactive)
            assert(reads == (path == "hiddenAlways" and 0 or 1) and not D.lateJob.pending)
            if not hiddenPull then
                ParentVisible(true)
                assert(reads == 1 and D.lateJob.pending, "show repeated the release check for a rejected class")
                if path == "recover" then partial = "mixed" end
                f.RunAfters(.5)
            end
        elseif path == "faded" then
            Settings({ w1LoadVisibility = 5 })
            assert(win.faded and not M.dataVisible and not M.prepareParty)
            api.secret, partial = false, "foreign"
            f.RunAfters(.5)
        elseif path == "partial" then
            partial = "missing"
            f.RunAfters(.5)
        else
            api.empty = true
            f.Event("DAMAGE_METER_RESET")
            f.RunAfters(.5)
            api.empty = false
        end
        local checked = reads
        assert(not D.lateJob.pending)
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        if hiddenPull then
            ParentVisible(true)
            f.RunAfters(.5)
        elseif path == "faded" then
            win.frame.mouseOver = true
            Reveal(5, win)
        end
        CheckSpells(1, (path == "reset" or path == "recover") and "Player-Tank" or nil)
        local cleared = path == "faded" or path == "hiddenAlways"
        CheckSpells(3, not cleared and path ~= "partial" and "Player-Heal" or nil)
        local expected = cleared and 0 or (path == "resume" or path == "recover") and 2 or 1
        assert(checked == expected, "unexpected source checks on " .. path .. ": " .. checked)
        if path == "faded" then
            win.frame.mouseOver = false
            win.frame:GetScript("OnLeave")(win.frame)
        end
        api.secret = false
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        f.RunAfters(.5)
    end
    for _, case in ipairs({
        { after = true }, { after = true, always = true, style = true }, { after = true, mixed = true },
        { after = true, invalidate = "GROUP_ROSTER_UPDATE" }, { after = true, invalidate = "ZONE_CHANGED_NEW_AREA" },
        { control = true }, {}, { always = true }, { mixed = true }, { release = true },
        { control = true, always = true, release = true },
        { control = true, always = true, release = true, reply = "foreign" },
        { control = true, always = true, release = true, reply = "double" },
        { control = true, release = true, reply = "foreign" },
        { control = true, release = true, reply = "double" },
        { control = true, always = true, release = true, late = "foreign" },
        { control = true, release = true, late = "double" },
        { invalidate = "GROUP_ROSTER_UPDATE" }, { invalidate = "ZONE_CHANGED_NEW_AREA" },
    }) do
        partial = case.mixed and "missing" or nil
        Settings({ windowCount = 1, w1Session = D.SESSION.CURRENT, w1LoadVisibility = case.always and 2 or 3 })
        f.Event("ZONE_CHANGED_NEW_AREA")
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, not case.mixed and "Player-Tank" or nil)
        CheckSpells(3, "Player-Heal")
        if not (case.control or case.after) then ParentVisible(false) end
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        if case.after then
            assert(D.lateJob.pending)
            ParentVisible(false)
        end
        assert(D.lateJob.pending == (case.control == true) and M.prepareParty == not case.always)
        assert(M.dataVisible == (case.control and case.always or false))
        api.secret, partial, reads = not case.mixed, case.mixed and "mixed" or nil, 0
        local base, classReads = UnitClassBase, 0
        UnitClassBase = function(unit) classReads = classReads + 1 return base(unit) end
        if not case.control then ParentVisible(true) end
        assert(M.dataVisible == (case.always == true) and D.lateJob.pending)
        if case.style then Settings({ tooltipRows = 4 }) end
        local resumed = reads
        if case.release then
            api.secret, partial = false, case.reply
            f.Event("ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Inactive)
            assert(D.lateJob.pending and reads == resumed + 1, "release must recheck Overall once before a quick repull")
            if case.late then
                -- Overall can change without another session event after a fully readable release.
                assert(D.Identity(secretRow, win) == "Player-Tank")
                partial = case.late
                f.RunAfters(.5)
                assert(not D.lateJob.pending and reads == resumed + 2, "late check skipped a changed source")
            end
        end
        UnitClassBase = base
        if case.invalidate then
            f.Event(case.invalidate)
            assert(not D.HasIdentities() and reads == resumed + 1, "party change did not replace the old snapshot once")
        end
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        if case.release and not case.late then
            local before = api.fetch
            f.RunAfters(.5)
            assert(api.fetch == before and not D.lateJob.pending, "late job fetched data during the next pull")
        end
        CheckSpells(1, not (case.invalidate or case.reply or case.late) and "Player-Tank" or nil)
        CheckSpells(3, not case.invalidate and "Player-Heal" or nil)
        assert(resumed == (case.mixed and 1 or 0), "unexpected Overall reads while resuming the UI " .. resumed)
        api.secret = false
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        reads = 0
        f.RunAfters(.5)
        assert(reads == 1 and D.HasIdentities(), "the late refresh must still rebuild the party once")
        assert(classReads == 0, "resuming the UI reread the watched party")
        if case.style then Settings({ tooltipRows = 3 }) end
    end
    -- A late reply can still be restricted. Public contradictions and lost eligibility must win.
    for _, case in ipairs({
        {}, { reply = "foreign", blockTank = true }, { reply = "double", blockTank = true },
        { reply = "missing", blockTank = true }, { reply = "unclear" },
        { off = { combatDetails = false } }, { off = { w1CombatType = 4 } },
    }) do
        Settings({ w1LoadVisibility = 3, w1CombatType = 1, combatDetails = true })
        f.Event("ZONE_CHANGED_NEW_AREA")
        api.secret = true
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, "Player-Tank")
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        api.secret, partial, reads = not case.reply, case.reply, 0
        local base, classReads = UnitClassBase, 0
        UnitClassBase = function(unit) classReads = classReads + 1 return base(unit) end
        f.RunAfters(.5)
        UnitClassBase = base
        assert(reads == 1 and classReads == 0 and not D.lateJob.pending)
        api.secret, partial = true, nil
        if case.off then
            Settings(case.off)
            assert(not D.HasIdentities() and reads == 1)
            Settings({ combatDetails = true, w1CombatType = 1 })
            assert(not D.HasIdentities() and reads == 2)
        end
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, not (case.blockTank or case.off) and "Player-Tank" or nil)
        CheckSpells(3, not case.off and "Player-Heal" or nil)
        api.secret = false
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        f.RunAfters(.5)
    end
    -- A target can make the combat window eligible without revealing any data yet.
    for _, case in ipairs({
        { second = 6, reads = 1 }, { second = 5, complete = true, reads = 0 },
        { second = 5, keep = true, reads = 0 }, { second = 5, reads = 1 }, { second = 5, mixed = true, reads = 1 },
    }) do
        target, partial = true, not case.complete and "missing" or nil
        Settings({ windowCount = 2, w1LoadVisibility = 3, w1RequireTarget = true,
            w2Type = 1, w2Session = 1, w2LoadVisibility = case.second, w2RequireTarget = false })
        f.Event("ZONE_CHANGED_NEW_AREA")
        assert(M.prepareParty and not M.dataVisible)
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, case.complete and "Player-Tank" or nil)
        CheckSpells(3, "Player-Heal")
        if case.complete then
            local own = win.session.combatSources[2]
            assert(own.isLocalPlayer == true and f.NS.IsSecret(own.sourceGUID))
            own.classFilename = nil
            CheckSpells(1, "Player-Tank")
            CheckSpells(3, "Player-Heal")
            own.isLocalPlayer = nil
            CheckSpells(1, nil)
            CheckSpells(3, nil)
            for _, flag in ipairs({ false, f.Secret("local") }) do
                own.isLocalPlayer = flag
                CheckSpells(1, nil)
                CheckSpells(3, nil)
            end
            own.classFilename, own.isLocalPlayer = roster[2].class, true
        end
        if not case.keep then
            target = false
            f.Event("PLAYER_TARGET_CHANGED")
            assert(not win.shown and not M.prepareParty and D.HasIdentities() == (case.second == 5))
        end
        f.SetCombat(false)
        api.secret, reads, partial = false, 0, case.mixed and "mixed" or nil
        f.Event("PLAYER_REGEN_ENABLED")
        assert(D.lateJob.pending and not M.dataVisible and reads == 0, "combat end reread a partial party")
        if not case.keep then
            target = true
            f.Event("PLAYER_TARGET_CHANGED")
        end
        assert(M.prepareParty and not win.shown and not M.dataVisible)
        assert(reads == case.reads, "unexpected party reads before the next pull " .. reads)
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, not case.keep and "Player-Tank" or nil)
        CheckSpells(3, "Player-Heal")
        api.secret = false
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        f.RunAfters(.5)
    end
    target = false
    Settings({ w1RequireTarget = false })
    local extra = { name = "Second", class = "WARRIOR", guid = "Player-Second", spec = 132355, total = 80, pps = 8 }
    for _, mode in ipairs({ 2, 5 }) do
        for _, change in ipairs({ "unreadable", "notReady", "hiddenClass", "unknown", "missing", "rejected",
            "partialLocked", "locked", "public", "roster", "allRejected" }) do
            target, api.secret, partial = false, change == "allRejected", change
            Settings({ windowCount = 2, w2Session = 1, w2LoadVisibility = mode, w2RequireTarget = mode == 2 })
            f.Event("ZONE_CHANGED_NEW_AREA")
            local window = D.windows[2]
            assert(not win.shown and (not window.shown or window.faded))
            local duplicate = change == "unreadable" or change == "notReady" or change == "hiddenClass" or change == "unknown"
            if duplicate then
                units.party3 = { class = "WARRIOR" }
                if change == "unreadable" then units.party3.guid = f.Secret("incoming") end
                if change == "unknown" then units.party3 = {} end
                if change == "hiddenClass" then units.party3 = { guid = extra.guid, class = f.Secret("class") } end
                f.Event("GROUP_ROSTER_UPDATE")
                roster[4] = extra
            end
            partial, api.secret = nil, true
            f.Event("PLAYER_REGEN_DISABLED")
            f.SetCombat(true)
            if duplicate then
                CheckSpells(4, nil)
                units.party3 = extra
            end
            if change == "roster" then f.Event("GROUP_ROSTER_UPDATE") end
            f.SetCombat(false)
            f.Event("PLAYER_REGEN_ENABLED")
            api.secret = change == "locked" or change == "roster" or change == "partialLocked"
            reads = 0
            Reveal(mode, window)
            if change == "public" or change == "locked" then assert(reads == 0, "opening reread a complete party") end
            if change == "missing" or change == "rejected" then assert(reads == 1, "opening missed a partial party") end
            api.secret = true
            f.Event("PLAYER_REGEN_DISABLED")
            f.SetCombat(true)
            CheckSpells(duplicate and 4 or 1, (not duplicate and change ~= "roster") and "Player-Tank" or nil)
            if mode == 5 then window.frame:GetScript("OnLeave")(window.frame) end
            api.secret, units.party3, roster[4] = false, nil, nil
            f.SetCombat(false)
            f.Event("PLAYER_REGEN_ENABLED")
            f.RunAfters(.5)
        end
    end
    -- A third, faded window keeps anyShown true while the first data window opens.
    for _, mode in ipairs({ 2, 5 }) do
        for _, case in ipairs({
            { start = "initial", reply = "mixed", tank = true },
            { start = "missing", reply = "mixed", tank = true, heal = true },
            { start = "missing", reply = "rejected", heal = true },
            { start = "missing", reply = "unclear", heal = true },
            { start = "partialLocked", reply = "foreign" },
            { start = "partialLocked", reply = "conflict" },
            { start = "missing", reply = "unclearOther", heal = true },
            { start = "partialLocked", reply = "double", heal = true },
            { start = "partialLocked", reply = "double", locked = true },
            { start = "partialLocked", reply = "empty", tank = true },
            { start = "partialLocked", reply = "mixed", swap = true },
            { start = "nilGUID", reply = "mixed", tank = true, heal = true },
            { start = "nilGUID", reply = "mixed", tank = true, secondHealer = true },
            { start = "secretGUID", reply = "mixed", tank = true, heal = true },
            { start = "nilGUID", third = true, tank = true, heal = true },
            { start = "secretGUID", third = true, tank = true, heal = true },
            { start = "missing", third = true, tank = true, heal = true },
            { start = "complete", third = true, tank = true, heal = true },
            { start = "duplicate", third = true, heal = true },
        }) do
            target, api.secret, partial = false, false, case.start
            if case.start == "nilGUID" then units.party1 = { class = "WARRIOR" }
            elseif case.start == "secretGUID" then units.party1 = { class = "WARRIOR", guid = f.Secret("tank") }
            elseif case.start == "duplicate" then units.party3 = { class = "WARRIOR" } end
            Settings({ windowCount = 3, w2LoadVisibility = mode, w2RequireTarget = mode == 2,
                w3LoadVisibility = case.third and 5 or 6, w3Type = 1 })
            f.Event("ZONE_CHANGED_NEW_AREA")
            api.secret, partial = true, nil
            f.Event("PLAYER_REGEN_DISABLED")
            f.SetCombat(true)
            if case.swap then
                units.party1 = { class = "WARRIOR", guid = "Player-Replacement" }
                f.Event("GROUP_ROSTER_UPDATE")
            end
            f.SetCombat(false)
            f.Event("PLAYER_REGEN_ENABLED")
            assert(not M.dataVisible and D.lateJob.pending)
            if not case.swap then units.party1 = roster[1] end
            if case.start == "duplicate" then units.party3 = extra end
            if case.secondHealer then units.party3 = { class = "PRIEST", guid = "Player-Other" } end
            api.secret, partial, reads = case.locked or false, case.reply, 0
            Reveal(mode, D.windows[2])
            assert(reads == (case.start == "complete" and 0 or 1), "unexpected opening reads for " .. case.start)
            api.secret, partial = true, nil
            f.Event("PLAYER_REGEN_DISABLED")
            f.SetCombat(true)
            CheckSpells(1, case.tank and "Player-Tank" or nil)
            CheckSpells(3, case.heal and "Player-Heal" or nil)
            if mode == 5 then other.frame:GetScript("OnLeave")(other.frame) end
            units.party1, units.party3, api.secret = roster[1], nil, false
            f.SetCombat(false)
            f.Event("PLAYER_REGEN_ENABLED")
            f.RunAfters(.5)
        end
    end
    -- Overall can acquire a former member after the initial party snapshot.
    for _, mode in ipairs({ 6, 2, 5 }) do
        for _, change in ipairs({ "late", "former", "creature" }) do
            target, partial = false, change
            roster[4] = change == "former" and extra or nil
            Settings({ windowCount = 2, w1Session = D.SESSION.OVERALL, w2LoadVisibility = mode, w2RequireTarget = mode == 2 })
            f.Event("ZONE_CHANGED_NEW_AREA")
            partial, roster[4] = nil, extra
            for pull = 1, 2 do
                api.secret = true
                f.Event("PLAYER_REGEN_DISABLED")
                f.SetCombat(true)
                local rows = win.session.combatSources
                assert(win.overall and rows[4].classFilename == "WARRIOR" and rows[1].classFilename == "WARRIOR")
                if mode == 6 and change == "late" and pull == 1 then
                    -- The current warrior can lose its class while the former warrior still has one.
                    local tank, guid = rows[1], rows[1].sourceGUID
                    tank.classFilename = nil
                    CheckSpells(4, nil)
                    tank.classFilename = ""
                    CheckSpells(4, nil)
                    tank.classFilename = f.Secret("class")
                    CheckSpells(4, nil)
                    CheckSpells(2, "Player-1")
                    tank.sourceGUID = "Player-Tank"
                    assert(D.Identity(tank, win) == "Player-Tank")
                    CheckSpells(4, nil)
                    CheckSpells(3, "Player-Heal")
                    tank.classFilename, tank.sourceGUID = "WARRIOR", guid
                end
                if change == "creature" then
                    rows[4].sourceCreatureID = 99
                    if mode == 6 then rows[4].classFilename = nil end
                    local guid, creature = D.Identity(rows[4], win)
                    assert(not guid and creature == 99)
                else CheckSpells(4, nil) end
                CheckSpells(1, change == "creature" and "Player-Tank" or nil)
                CheckSpells(3, "Player-Heal")
                if mode == 5 and pull == 2 then other.frame:GetScript("OnLeave")(other.frame) end
                api.secret = false
                f.SetCombat(false)
                f.Event("PLAYER_REGEN_ENABLED")
                assert(D.lateJob.pending)
                if pull == 1 and mode ~= 6 then
                    reads = 0
                    Reveal(mode, other)
                end
            end
            roster[4] = nil
            f.RunAfters(.5)
        end
    end
    -- Styling a later mouseover window can report visible data without reading the party.
    for _, case in ipairs({ "after", "before", "warm", "firstTarget" }) do
        local first, reversed = case == "firstTarget", case == "before"
        local warm = first or case == "warm"
        target, partial = false, not first and "missing" or nil
        Settings({ windowCount = 4, w1Session = 1, w1LoadVisibility = first and 6 or 3,
            w2LoadVisibility = reversed and 5 or 2, w2RequireTarget = true,
            w3LoadVisibility = (warm or reversed) and 2 or 5, w3RequireTarget = not warm,
            w4LoadVisibility = 5, w4Type = 1, w4RequireTarget = false })
        if warm then Settings({ w3LoadVisibility = 5, w3RequireTarget = true }) end
        f.Event("PLAYER_ENTERING_WORLD", false, false)
        if not first then
            api.secret = true
            f.Event("PLAYER_REGEN_DISABLED")
            f.SetCombat(true)
            CheckSpells(3, "Player-Heal")
            f.SetCombat(false)
            f.Event("PLAYER_REGEN_ENABLED")
            assert(D.lateJob.pending)
        end
        assert(not M.dataVisible and D.windows[4].faded)
        api.secret, reads, partial = false, 0, not first and "mixed" or nil
        local window = D.windows[reversed and 3 or 2]
        Reveal(2, window)
        assert(reads == 1, "target opening missed the party " .. case)
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, "Player-Tank", window)
        CheckSpells(3, "Player-Heal", window)
        CheckSpells(2, "Player-1", window)
        api.secret = false
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        f.RunAfters(.5)
    end
    -- A direct opening and one handled inside ApplyHover must both seed the party once.
    for _, case in ipairs({
        { mixed = true }, {}, { complete = true }, { off = true }, { swap = true },
        { swap = true, mixed = true }, { swap = true, mixed = true, complete = true },
        { direct = true, mixed = true }, { direct = true, mixed = true, complete = true },
        { direct = true, complete = true, off = true }, { edit = true },
    }) do
        target, partial = false, not case.complete and "missing" or nil
        Settings({ windowCount = 3, w1LoadVisibility = 3, w2LoadVisibility = (case.swap or case.direct) and 6 or 5,
            w2RequireTarget = false, w3LoadVisibility = 5, w3RequireTarget = false, combatDetails = true })
        f.Event("ZONE_CHANGED_NEW_AREA")
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(3, "Player-Heal")
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        assert(not M.dataVisible and D.lateJob.pending)
        api.secret, reads, partial = false, 0, case.mixed and "mixed" or case.edit and "rejected" or nil
        if case.swap then Settings({ w1LoadVisibility = 2, w2LoadVisibility = 5 })
        elseif case.direct then Settings({ w1LoadVisibility = 2, combatDetails = not case.off })
        elseif case.edit then S.SetEditMode(true)
        else Settings({ w2LoadVisibility = 2, combatDetails = not case.off }) end
        assert(M.dataVisible and reads == ((case.off or case.complete) and 0 or 1), "unexpected first visibility reads " .. reads)
        if case.off then assert(not D.HasIdentities()) end
        if case.swap then assert(win.shown and other.faded) end
        if case.edit then S.SetEditMode(false) end
        api.secret, partial = true, nil
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, not case.off and not case.edit and "Player-Tank" or nil)
        CheckSpells(3, not case.off and "Player-Heal" or nil)
        api.secret = false
        f.SetCombat(false)
        f.Event("PLAYER_REGEN_ENABLED")
        f.RunAfters(.5)
    end
    Settings({ w1LoadVisibility = 3, w2LoadVisibility = 5, w3LoadVisibility = 6, combatDetails = false })
    reads, partial = 0, "empty"
    Settings({ w2LoadVisibility = 2, combatDetails = true })
    assert(reads == 1 and not D.HasIdentities(), "opening and preparing a window repeated an empty read")
    -- A roster event must read only for the windows eligible after the change.
    do
        local group, base, classes = f.NS.DamageMeterGroupCondition, UnitClassBase, 0
        UnitClassBase = function(unit) classes = classes + 1 return base(unit) end
        local function CheckRoster(grouped, expected)
            f.SetGroup(grouped)
            reads, classes = 0, 0
            f.Event("GROUP_ROSTER_UPDATE")
            assert(reads == expected and classes == 5 * expected,
                "roster change read Overall " .. reads .. " times and queried " .. classes .. " classes")
        end
        for _, inherited in ipairs({ false, true }) do
            f.SetGroup(false)
            Settings({ windowCount = 2, visibility = inherited and D.VISIBILITY.GROUP or D.VISIBILITY.ALWAYS,
                w1GroupCondition = group.ANY, w2LoadVisibility = inherited and 1 or 2,
                w2GroupCondition = inherited and group.ANY or group.GROUP, w2Session = D.SESSION.CURRENT })
            assert(not M.anyShown and M.prepareParty and not M.dataVisible)
            CheckRoster(true, 1)
            assert(other.shown and M.dataVisible and M.prepareParty and not D.HasIdentities())
            CheckRoster(true, 1)
            Settings({ w1GroupCondition = group.SOLO })
            CheckRoster(false, 1)
            assert(not M.anyShown and M.prepareParty)
            CheckRoster(true, 1)
            assert(M.dataVisible and not M.prepareParty)
            Settings({ w1GroupCondition = group.GROUP })
            CheckRoster(false, 0)
            assert(not M.anyShown and not M.prepareParty)
        end
        partial = nil
        CheckRoster(true, 1)
        assert(D.HasIdentities() and M.dataVisible)
        api.secret = true
        f.Event("PLAYER_REGEN_DISABLED")
        f.SetCombat(true)
        CheckSpells(1, "Player-Tank")
        CheckRoster(true, 0)
        CheckSpells(1, nil)
        f.SetCombat(false)
        api.secret = false
        f.Event("PLAYER_REGEN_ENABLED")
        f.RunAfters(.5)
        Settings({ visibility = D.VISIBILITY.ALWAYS, w1GroupCondition = group.ANY, w2LoadVisibility = 6 })
        assert(not M.load.group and M.prepareParty)
        CheckRoster(true, 1)
        assert(D.HasIdentities())
        -- A combat-only window must follow the zone while it stays hidden.
        reads, classes = 0, 0
        f.SetZone("none")
        f.Event("ZONE_CHANGED_NEW_AREA")
        assert(M.load.zone == "HideWorld" and not M.prepareParty and not D.HasIdentities())
        assert(reads == 0 and classes == 0, "leaving the dungeon read the party")
        f.SetZone("party")
        f.Event("ZONE_CHANGED_NEW_AREA")
        assert(M.load.zone == "HideDungeon" and M.prepareParty and D.HasIdentities())
        assert(reads == 1 and classes == 5, "returning to the dungeon must prepare the party once")
        -- My spells needs no party snapshot. A second ranking or switching back must prepare exactly once.
        for _, second in ipairs({ true, false }) do
            reads = 0
            Settings({ windowCount = 1, w1OwnSpells = true })
            assert(not win.shown and not M.prepareParty and not D.HasIdentities() and reads == 0)
            assert(not f.Registered("GROUP_ROSTER_UPDATE") and not f.Registered("ADDON_RESTRICTION_STATE_CHANGED"),
                "my spells alone kept party watches between pulls")
            if second then
                Settings({ w1GroupCondition = group.GROUP })
                CheckRoster(true, 0)
                Settings({ w1GroupCondition = group.ANY, windowCount = 2, w2LoadVisibility = 3 })
            else
                Settings({ w1OwnSpells = false, w2LoadVisibility = 6 })
            end
            assert(M.prepareParty and reads == 1 and f.Registered("ADDON_RESTRICTION_STATE_CHANGED"))
            api.secret = true
            f.Event("PLAYER_REGEN_DISABLED")
            f.SetCombat(true)
            if second then assert(win.bd.own and win.bd.guid == "Player-1" and not win.bd.blocked) end
            CheckSpells(1, "Player-Tank", second and other or win)
            f.SetCombat(false)
            api.secret = false
            f.Event("PLAYER_REGEN_ENABLED")
            f.RunAfters(.5)
        end
        UnitClassBase = base
    end
    Settings({ windowCount = 4, w2LoadVisibility = 5 })
    C_DamageMeter.GetCombatSessionFromType = fetch
    local pull, calls = D.PullMeter, 0
    D.PullMeter = function(window) calls = calls + 1 return pull(window) end
    Settings({ w1GroupCondition = f.NS.DamageMeterGroupCondition.SOLO, w2LoadVisibility = 3, combatDetails = false })
    assert(not win.shown and not D.windows[2].shown)
    calls = 0
    f.Event("GROUP_ROSTER_UPDATE")
    assert(calls == 0, "disabled details scanned the next pull")
    Settings({ combatDetails = true })
    assert(calls > 0, "waiting window skipped the next pull")
    S.ToggleDamageMeterViews()
    calls = 0
    f.Event("GROUP_ROSTER_UPDATE")
    local windows, visits = D.windows, 0
    D.windows = setmetatable({}, { __index = function(_, i)
        visits = visits + 1
        return windows[i]
    end })
    D.UpdateEvents()
    D.windows = windows
    assert(calls == 0 and visits == 0, "hidden meters scanned the next pull")
    S.ToggleDamageMeterViews()
    D.PullMeter = pull
    Settings({ w1GroupCondition = f.NS.DamageMeterGroupCondition.ANY })
    UnitExists = exists
    Settings({ windowCount = 1, w2LoadVisibility = 6, w2RequireTarget = false })
    -- Neither rejected sources nor an empty Overall provide an identity to keep.
    for _, locked in ipairs({ true, false }) do
        api.secret, api.empty = locked, not locked
        f.Event("ZONE_CHANGED_NEW_AREA")
        assert(D.Identity(secretRow, win) == nil, "world change retained an old identity")
        f.Event("PLAYER_REGEN_DISABLED")
        api.secret, api.empty = false, false
        f.Event("PLAYER_REGEN_ENABLED")
        assert(D.Identity(secretRow, win) == "Player-Tank", "combat end missed the first readable party")
        f.RunAfters(.5)
    end
    units.party3 = { guid = "Player-New", class = "WARRIOR" }
    f.Event("GROUP_ROSTER_UPDATE")
    assert(D.Identity(secretRow, win) == nil, "hidden window retained an ambiguous party identity")
    units.party3 = nil
    f.Event("GROUP_ROSTER_UPDATE")
    assert(D.Identity(secretRow, win) == "Player-Tank", "waiting window did not refresh its roster")
    api.secret = true
    f.Event("GROUP_ROSTER_UPDATE")
    assert(D.Identity(secretRow, win) == nil, "unreadable Overall sources retained a party identity")
    api.secret = false
    f.Event("ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Inactive)
    assert(D.Identity(secretRow, win) == "Player-Tank" and not D.paintJob.pending,
        "restriction release did not restore the hidden snapshot without painting")
    for _, disabled in ipairs({
        { combatDetails = false }, { w1HideDungeon = true }, { w1Type = 3 }, { w1CombatType = 4 }, { w1LoadVisibility = 6 },
    }) do
        local before = api.fetch
        Settings(disabled)
        assert(not win.shown and api.fetch == before and not f.Registered("ADDON_RESTRICTION_STATE_CHANGED"),
            "ineligible window still requested party data")
        Settings({ combatDetails = true, w1HideDungeon = false, w1Type = 1, w1CombatType = 1, w1LoadVisibility = 3 })
        assert(D.Identity(secretRow, win) == "Player-Tank", "re-enabled window missed the public party snapshot")
    end
    -- A retail party join in combat must reach the same inspect queue after a hidden combat end.
    if not f.NS.Client.isForever then
        local token, member, can = UnitTokenFromGUID, UnitInAnyGroup, CanInspect
        local notify, clear, hook = NotifyInspect, ClearInspectPlayer, hooksecurefunc
        local icon, start, requests = M.config.iconStyle, GetTime(), {}
        UnitTokenFromGUID = function(guid) if units.party1 and units.party1.guid == guid then return "party1" end end
        UnitInAnyGroup = function(unit) return units[unit] ~= nil end
        CanInspect = function(unit) return unit == "party1" end
        NotifyInspect = function(unit) requests[#requests + 1] = UnitGUID(unit) end
        ClearInspectPlayer = function() end
        hooksecurefunc = function(name, callback)
            local original = _G[name]
            _G[name] = function(...) original(...) callback(...) end
        end
        units.party2 = nil
        for index, hidden in ipairs({ false, true }) do
            f.SetTime(start + 10 * index)
            units.party1 = nil
            f.SetGroup(false)
            Settings({ w1LoadVisibility = 2, combatDetails = false, iconStyle = D.ICON.SPEC, inspectRemoteSpecs = true })
            assert(win.shown and M.autoInspectSpecs and f.Registered("GROUP_ROSTER_UPDATE"))
            f.SetCombat(true)
            f.Event("PLAYER_REGEN_DISABLED")
            if hidden then ParentVisible(false) end
            units.party1 = roster[1]
            f.SetGroup(true)
            f.Event("GROUP_ROSTER_UPDATE")
            f.SetCombat(false)
            f.Event("PLAYER_REGEN_ENABLED")
            if hidden then
                assert(M.autoInspectSpecs and not D.lateJob.pending)
                local before = api.fetch
                f.RunAfters(.5)
                assert(api.fetch == before, "hidden late refresh fetched meter data")
                f.RunAfters(.1)
                assert(#requests == index - 1, "hidden UI inspected the new member")
                ParentVisible(true)
            end
            assert(D.lateJob.pending and M.autoInspectSpecs)
            f.RunAfters(.5)
            f.RunAfters(.1)
            assert(#requests == index and requests[index] == "Player-Tank", "combat join missed its automatic inspection")
            Settings({ inspectRemoteSpecs = false })
        end
        units.party2 = roster[3]
        f.SetTime(start)
        UnitTokenFromGUID, UnitInAnyGroup, CanInspect = token, member, can
        NotifyInspect, ClearInspectPlayer, hooksecurefunc = notify, clear, hook
        Settings({ iconStyle = icon, combatDetails = true, w1LoadVisibility = 3 })
    end
    Settings({ windowCount = 3, visibility = 1, w1LoadVisibility = 1 })
    f.SetZone("raid")
    D.SnapshotIdentities()
    assert(D.Identity(secretRow, win) == nil, "party identity inference escaped into raids")
    f.SetZone("none")
    f.SetGroup(false)
    UnitGUID, UnitClassBase = oldGUID, oldClass
end

-- Recap API returns newest first: retain killing blow when limiting rows.
do
    local events = {}
    for i = 1, 10 do
        events[i] = { event = "SPELL_DAMAGE", spellId = 133, spellName = "Hit" .. i,
            amount = 200, currentHP = (i - 1) * 100, timestamp = 101 - i }
    end
    events[1].overkill = 50
    C_DeathRecap = { HasRecapEvents = function(id) return id == 77 end,
        GetRecapEvents = function() return events end, GetRecapMaxHealth = function() return 1000 end }
    roster[1].recap = 77
    Settings({ w1Type = 10, w1Session = 1, inlineRecap = true, tooltipRows = 3 })
    D.OpenBreakdown(win, 1)
    assert(win.bd.recap and win.bdRows[1].nameText.text == "-0.0s Hit1", "inline recap omitted the killing event")
    assert(win.bdRows[1].valueText.text == "200 (50 overkill)", "inline recap lost overkill")
    assert(win.panel.messageText == "" and win.panel.message.text == "", "inline recap left a stale blocked-row message memo")
    D.CloseBreakdown(win, true)
    D.ShowTip(win, win.rows[1])
    assert(M.tip.rows[1].nameText.text == "-0.0s Hit1" and M.tip.rows[3].nameText.text == "-2.0s Hit3",
        "recap tooltip retained the oldest rather than newest N events")
    events[1].timestamp = f.Secret("death time")
    D.ShowTip(win, win.rows[1])
    assert(M.tip.rows[2].nameText.text == "Hit2", "secret killing timestamp invented an older death moment")
    events[1].amount, events[1].currentHP, events[1].spellName, events[1].spellId =
        f.Secret("amount"), f.Secret("health"), f.Secret("spell name"), f.Secret("spell id")
    D.ShowTip(win, win.rows[1])
    assert(M.tip.rows[1].nameText.text == events[1].spellName, "secret recap name was discarded")
    assert(not M.tip.rows[1].icon:IsShown(), "secret recap ID was sent to texture lookup")
    D.HideTip()
    f.SetCombat(true)
    api.secret = true
    f.Event("PLAYER_REGEN_DISABLED")
    D.OpenBreakdown(win, 1)
    assert(win.bd.recap and win.bd.recap.restricted, "combat recap did not retain its restriction state")
    events[1].timestamp, events[1].amount, events[1].currentHP, events[1].spellName, events[1].spellId =
        100, 200, 0, "Hit1", 133
    f.SetCombat(false)
    api.secret = false
    f.Event("PLAYER_REGEN_ENABLED")
    assert(win.bd.recap and not win.bd.recap.restricted and win.bdRows[1].nameText.text == "-0.0s Hit1",
        "open recap kept the secret snapshot after combat")
    D.CloseBreakdown(win, true)
end

-- Hover positioning, independent texture, favorites and display gates share real UI routes.
Settings({ w1Type = 1, inlineRecap = false, breakdownOwnTexture = true, breakdownTexture = "Blizzard" })
local textureResolver = S.ResolveTexture
S.ResolveTexture = function(value, fallback)
    if value == "FeatureBreakdown" then return "test-breakdown" end
    return textureResolver(value, fallback)
end
S.Set("damageMeter", "breakdownTexture", "FeatureBreakdown")
for choice, point in ipairs({ "BOTTOMLEFT", "CENTER", "TOPRIGHT", "TOPLEFT" }) do
    S.Set("damageMeter", "tooltipAnchor", choice)
    D.ShowTip(win, win.rows[1])
    assert(M.tip.points[1][1] == point, "hover anchor choice was ignored")
    assert(M.tip.rows[1].bar:GetStatusBarTexture().texture == "test-breakdown"
        and M.style.texture ~= "test-breakdown", "breakdown ignored its own texture")
end
S.ResolveTexture = textureResolver
D.HideTypeMenu()
D.OpenTypeMenu(win, win.buttons.type)
assert(D.typePanel.favoriteButtons[0].shown and D.typePanel.favoriteButtons[2].shown,
    "default favorite meters were not shown")
local favorite = D.typePanel.favoriteButtons[0]
favorite.scripts.OnClick(favorite, "RightButton")
assert(not D.typePanel.favoriteButtons[0].shown and D.typePanel.buttons[0].shown,
    "removing a favorite removed the actual meter choice")
D.HideTypeMenu()
-- The true preview never resurrects a button the runtime settings disabled, and draws
-- mouseover-only buttons only while the pointer is over the sample.
do
    local options = { S = S, Tr = function(value) return value end, T = {} }
    assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewInteraction.lua"))("Options", options)
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/DamageMeter/DamageMeterPreviewLayers.lua"))("Options", options)
    local targets = { buttons = {}, rows = {} }
    for key in pairs(win.buttons) do targets.buttons[key] = CreateFrame("Frame") end
    for i in ipairs(win.rows) do targets.rows[i] = {} end
    local preview = { targets = targets }
    S.Set("damageMeter", "targetSelector", false)
    options.MeterPreviewLayers.Paint(preview, win)
    assert(not win.buttons.target.shown and not targets.buttons.target.shown, "preview resurrected a disabled target selector")
    Settings({ targetSelector = true, w1Type = 3 })
    options.MeterPreviewLayers.Paint(preview, win)
    assert(not win.buttons.target.shown, "healing preview showed the damage target selector")
    Settings({ w1Type = 1, headerSelectors = false })
    options.MeterPreviewLayers.Paint(preview, win)
    assert(not win.buttons.target.shown and not win.buttons.type.shown and not win.buttons.session.shown,
        "preview resurrected compact-header selectors")
    Settings({ headerSelectors = true, headerMouseover = true })
    preview.win = win
    options.MeterPreviewLayers.Paint(preview, win)
    assert(not win.buttons.settings.shown and not targets.buttons.settings.shown,
        "mouseover-only header buttons are drawn while the pointer is away")
    options.MeterPreviewLayers.Hover(preview, true)
    assert(win.buttons.settings.shown and targets.buttons.settings.shown, "hovering the sample did not show the header buttons")
    options.MeterPreviewLayers.Hover(preview, false)
    assert(not win.buttons.settings.shown, "leaving the sample left the mouseover-only buttons drawn")
    Settings({ headerMouseover = false })
end
Settings({ enabled = false })
assert(not f.Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED"), "disabled feature retained native data events")
print("Damage meter features: target ranking/spells, isolation, cache edges, combat identity, recap, sync, M+ and hover/favorites passed")
