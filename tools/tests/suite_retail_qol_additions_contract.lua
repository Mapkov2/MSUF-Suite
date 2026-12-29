-- Isolated Retail runtimes with no UI loop, live purchases or character data.
local root = assert(arg[1])
local secret = newproxy(true)
local function public(v) return v ~= secret end
local function number(v) return public(v) and type(v) == "number" end
local function text(v) return public(v) and type(v) == "string" and v ~= "" and v or nil end
local function field(t, k)
    if public(t) and type(t) == "table" and public(t[k]) then return t[k] end
end
local installed, db, chat, commands, combat = {}, {}, {}, {}, false
local NS = { DB = {}, Client = { isForever = false }, RootDB = {},
    CharacterData = function(k) db[k] = db[k] or {} return db[k] end,
    InCombat = function() return combat end, GroupActionsRestricted = function() return false end,
    Safety = { CanAccessFrame = function() return true end } }
local S = { Public = public, PublicField = field, PublicText = text, Finite = number,
    Text = function(s) return s end, Print = function(s) chat[#chat + 1] = s end,
    Install = function(id, m) installed[id] = m end,
    RegisterSlash = function(k, fn, cmd) commands[cmd] = fn end,
    UnregisterSlash = function(k, fn) for cmd, f in pairs(commands) do if f == fn then commands[cmd] = nil end end end }
local P = { NS = NS, Suite = S }
local function loadModule(path, folder)
    assert(loadfile(root .. "/MSUF_Suite_" .. (folder or "QualityOfLife") .. "/" .. path .. ".lua"))("Suite", P)
end
local function start(id, config)
    local m, event = installed[id], {}
    local ctx = {}
    function ctx:Event(name, fn) event[name] = fn end
    function ctx:RemoveEvent(name) event[name] = nil end
    function ctx:After(_, fn) self.defer = fn end
    function ctx:Cancel(fn) if self.defer == fn then self.defer = nil end end
    function ctx:Coalesce(_, fn) return { Request = function() fn(m) end } end
    m.context, m.config, m.active = ctx, config, true
    m:Enable()
    return m, event
end
local window, confirmation
S.ToolListWindow = { Open = function(_, spec) window = spec end, Close = function() window = nil end,
    Refresh = function() end }
S.Confirm = function(_, data) confirmation = data end
time = function() return 1700000000 end
date = os.date
wipe = function(t) for k in pairs(t) do t[k] = nil end end

local function TestHistory()
    C_LFGList = { GetSearchResultInfo = function(id)
        return { partyGUID = "G" .. id, name = "Test +12", activityIDs = { 1 } } end,
        GetActivityInfoTable = function() return { isMythicPlusActivity = true, fullName = "Dungeon" } end }
    loadModule("Group/GroupFinderStatistics")
    local h, config = P.GroupFinderStatistics, { history = true, statistics = false }
    h.HistoryEnabled(true)
    assert(not h.Changed(secret, "applied", "none", config))
    for i = 1, 501 do
        assert(h.Changed(i, "applied", "none", config))
        assert(not h.Changed(i, "applied", "none", config))
        assert(h.Changed(i, "invited", "applied", config))
        assert(h.Changed(i, "inviteaccepted", "invited", config))
    end
    assert(not h.Previous("G1") and h.Previous("G2") and not h.session.applied)
    h.HistoryEnabled(false)
    assert(not h.Previous("G501"))
    h.HistoryEnabled(true)
    assert(h.Previous("G501").outcome == "accepted")
    h.ShowHistory()
    local rows = window.rows()
    assert(#rows == 500 and rows[1].label:find("Dungeon +12", 1, true))
    window.actions[1].run()
    confirmation.callback()
    assert(not h.Previous("G501") and #window.rows() == 0)

    config.statistics = true
    assert(h.Changed(502, "applied", "none", config))
    assert(h.Changed(503, "applied", "none", config))
    local pending, replaced = h.Previous("G502"), h.Previous("G503")
    config.history = false
    h.HistoryEnabled(false)
    assert(h.Changed(503, "cancelled", "applied", config))
    assert(h.Changed(503, "applied", "none", config))
    config.history = true
    h.HistoryEnabled(true)
    assert(h.Changed(503, "declined", "applied", config))
    assert(replaced.outcome == "applied" and h.Previous("G503") == replaced)
    assert(h.Changed(502, "declined", "applied", config))
    assert(pending.outcome == "declined" and h.Previous("G502") == pending)
    assert(h.session.applied == 3 and h.session.declined == 2 and h.session.cancelled == 1)
end

local function TestHistoryRestart()
    local h, config = P.GroupFinderStatistics, { history = true, statistics = false }
    C_LFGList.GetSearchResultInfo = function() return { partyGUID = "Party", activityIDs = { 1 } } end
    local function restart(previous, id, status, expected)
        assert(h.Changed(41, "applied", "none", config))
        if previous ~= "applied" then assert(h.Changed(41, previous, "applied", config)) end
        local row, head = h.Previous("Party"), db.applicationHistory.head
        h.HistoryEnabled(false)
        C_LFGList.GetApplications = function() return { id } end
        C_LFGList.GetApplicationInfo = function() return id, status end
        h.HistoryEnabled(true)
        h.Start(config)
        assert(h.Previous("Party") == row, "previous group must stay marked")
        if status == "applied" then assert(h.Changed(id, "invited", status, config)) end
        if status == "applied" or status == "invited" then
            assert(h.Changed(id, "inviteaccepted", "invited", config))
        else
            assert(not h.applications[id].entry, "a closed application cannot resume a saved row")
        end
        assert(db.applicationHistory.head == head and row.outcome == expected, previous .. " -> " .. row.outcome)
    end
    restart("applied", 41, "applied", "accepted")
    restart("invited", 41, "invited", "accepted")
    restart("cancelled", 41, "applied", "cancelled")
    restart("timedout", 62, "applied", "expired")
    restart("applied", 41, "cancelled", "applied")
end

local function TestBonus()
    local difficulty, earned = 14, secret
    GetInstanceInfo = function() return "", "raid", difficulty, nil, nil, nil, nil, 2987 end
    C_InstanceEncounter = { IsEncounterInProgress = function() return false end }
    C_ChallengeMode = { IsChallengeModeActive = function() return false end }
    C_CurrencyInfo = { GetCurrencyInfo = function()
        return { discovered = true, maxQuantity = 4, totalEarned = earned, quantity = 0 } end }
    loadModule("BonusRollReminder")
    local m = start("bonusRollReminder", {})
    local check, n = m.context.defer, #chat
    check(m)
    earned = 4
    check(m)
    earned, difficulty = 1, 8
    check(m)
    assert(#chat == n)
    difficulty = 14
    check(m)
    check(m)
    assert(#chat == n + 1 and chat[#chat]:find("3"))
end

local function TestPrey()
    local target, watch, picked, opened, waypoint = 77, nil, nil, nil, false
    Enum = { QuestTagType = { Prey = 19 }, QuestWatchType = { Manual = 1 } }
    C_QuestLog = { GetActivePreyQuest = function() return 123 end,
        GetQuestTagInfo = function() return { worldQuestType = 19 } end,
        GetQuestWatchType = function() return watch end,
        AddWorldQuestWatch = function(id) watch = id return true end,
        RemoveWorldQuestWatch = function(id) assert(watch == id) watch = nil end }
    C_SuperTrack = { GetSuperTrackedQuestID = function() return target end,
        IsSuperTrackingAnything = function() return waypoint or (target or 0) > 0 end,
        SetSuperTrackedQuestID = function(id) target = id end }
    C_QuestOffer = { GetQuestRewardCurrencyInfo = function() return { currencyID = 3392, totalRewardAmount = 2 } end }
    C_CurrencyInfo = { GetCurrencyInfo = function() return { maxQuantity = 20, quantity = 19, useTotalEarnedForMaxQty = false } end }
    GetQuestItemInfoLootType = function(_, i) return i == 1 and 1 or 2 end
    ShowQuestComplete = function(id) opened = id end
    GetNumQuestChoices = function() return 2 end
    GetQuestID = function() return 123 end
    GetQuestMoneyToGet = function() return 0 end
    IsShiftKeyDown = function() return false end
    GetQuestReward = function(id) assert(not picked) picked = id end
    loadModule("PreyHelper")
    local m, e = start("preyHelper", { watch = true, arrow = true, reward = 2, fallback = 5 })
    assert(watch == 123 and target == 77 and not e.QUEST_COMPLETE)
    target, waypoint = nil, true
    m:Refresh()
    assert(target == nil)
    waypoint, m.config.autoReward = false, true
    m:Refresh()
    assert(target == 123)
    e.QUEST_AUTOCOMPLETE(m, "QUEST_AUTOCOMPLETE", 999)
    assert(not opened)
    e.QUEST_AUTOCOMPLETE(m, "QUEST_AUTOCOMPLETE", 123)
    e.QUEST_COMPLETE(m, "QUEST_COMPLETE")
    e.QUEST_COMPLETE(m, "QUEST_COMPLETE")
    assert(opened == 123 and picked == 2)
    picked = nil
    C_CurrencyInfo.GetCurrencyInfo = function() return { maxQuantity = secret } end
    e.QUEST_AUTOCOMPLETE(m, "QUEST_AUTOCOMPLETE", 123)
    e.QUEST_COMPLETE(m, "QUEST_COMPLETE")
    assert(not picked, "an unreadable cap cannot authorize the fallback")
    C_CurrencyInfo.GetCurrencyInfo = function() return { maxQuantity = 0 } end
    IsShiftKeyDown = function() return true end
    e.QUEST_AUTOCOMPLETE(m, "QUEST_AUTOCOMPLETE", 123)
    IsShiftKeyDown = function() return false end
    e.QUEST_COMPLETE(m, "QUEST_COMPLETE")
    assert(not picked)
    e.QUEST_AUTOCOMPLETE(m, "QUEST_AUTOCOMPLETE", 123)
    e.QUEST_COMPLETE(m, "QUEST_COMPLETE")
    assert(picked == 1)
    target = 55
    m:Disable()
    assert(not watch and target == 55)
end

local function TestVantus()
    IsInRaid = function() return true end
    GetNumGroupMembers = function() return 3 end
    UnitIsConnected = function() return true end
    UnitIsVisible = UnitIsConnected
    GetRaidRosterInfo = function(i) return "Test" .. i end
    C_Spell = { GetSpellInfo = function() return { name = "Vantus Rune: Boss" } end }
    C_UnitAuras = { GetAuraDataByIndex = function(unit, i)
        if i > 1 then return end
        if unit == "raid1" then return { name = "Vantus Rune: Other" } end
        if unit == "raid3" then return { name = secret } end
    end }
    loadModule("Group/GroupRaidShortcuts")
    local m = start("groupRaidShortcuts", { vantus = true })
    commands["/msufvantus"]()
    assert(chat[#chat] == "Test2" and chat[#chat - 1]:find("1 unknown"))
    m:Disable()
    assert(not commands["/msufvantus"])
end

local function TestCopy()
    local data, chosen, binding, button = { type = 1, id = 345, lines = { { leftText = "Flask" } } }
    Enum.TooltipDataType = { Item = 1, Unit = 2, Spell = 3 }
    S.TooltipLines = { Add = function() end, Open = function() return {}, data end }
    GetBindingAction = function() return "" end
    S.CreateFrame = function(_, name)
        button = { RegisterForClicks = function() end, GetName = function() return name end,
            SetScript = function(_, _, fn) button.click = fn end }
        return button
    end
    SetOverrideBindingClick = function(_, _, key) binding = key end
    ClearOverrideBindings = function() binding = nil end
    local function row() return { label = { SetText = function() end }, Show = function() end, SetShown = function() end } end
    S.QoLCopyDialog = function() return { rows = { row(), row() } } end
    S.QoLShowCopy = function(_, v) chosen = v end
    S.QoLClearCopy = function() end
    loadModule("TooltipSpellCopy", "Tooltips")
    local m = start("tooltipSpellCopy", { copyKey = 2 })
    assert(binding == "CTRL-SHIFT-C")
    button.click()
    assert(chosen == "345" and m.chooser.rows[2].message == "Flask")
    chosen, data.id, data.lines = nil, secret, secret
    button.click()
    assert(not chosen)
    m:Disable()
    assert(not binding and not commands["/msufcopy"])
end
TestHistory()
TestHistoryRestart()
TestBonus()
TestPrey()
TestVantus()
TestCopy()
print("Retail history, bonus rolls, hunts, Vantus and tooltip copy passed")
