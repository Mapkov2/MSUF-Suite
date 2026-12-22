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

TestHistory()
TestBonus()
