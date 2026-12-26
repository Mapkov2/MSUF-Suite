local root = assert(arg[1])
local F = assert(loadfile(root .. "/tools/tests/comfort_fixture.lua"))()
local E = F.New(root, false)
local S, NS = E.S, E.NS
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
local now, messages, sounds = 1000, {}, 0
GetTime = function() return now end
GetServerTime = GetTime
date = os.date
SOUNDKIT = { RAID_WARNING = 1 }
PlaySound = function() sounds = sounds + 1 end
S.Print = function(text) messages[#messages + 1] = text end
S.CharacterData = NS.CharacterData
NS.SuiteCatalog = { keywordAlerts = {}, currencyGoals = {} }
local window = { SetStatus = function(self, text) self.status = text end }
S.ToolListWindow = {
    Open = function(owner, spec) window.owner, window.spec = owner, spec; return window end,
    Refresh = function() end, Close = function() end,
    Edit = function(owner, spec) window.editOwner, window.edit = owner, spec end,
}
S.Confirm = function(_, data) assert(type(data) == "table"); window.confirm, window.question = data.callback, data end
S.Open = function(id) window.opened = id end
E:Load("MSUF_Suite_Modules/SuiteNotices.lua")
local history = E:Start("notificationHistory", { limit = 10, mergeSeconds = 60 })
assert(S.Notifications.Push("a", "Title", "Detail", "currencyGoals"))
assert(S.Notifications.Push("a", "Title", "Detail", "currencyGoals"))
local saved = S.CharacterData("notificationHistory")
assert(#saved.entries == 1 and saved.entries[1].count == 2, "repeat merged")
assert(not S.Notifications.Push(E.secret, "Title", "Detail"), "secret key rejected")
for i = 1, 20 do S.Notifications.Push("n" .. i, "Title", "Detail") end
assert(#saved.entries == 10, "bounded history")
history:Open(); window.spec.actions[2].run(); window.confirm()
assert(#saved.entries == 0, "clear uses actual confirmation callback")
history.active = false
assert(not S.Notifications.Push("a", "Title", "Detail"), "disabled history does no work")
history.active = true

E:Load("MSUF_Suite_QualityOfLife/KeywordAlerts.lua")
local keywords = E:Start("keywordAlerts", { words = "Ready.\nKey", party = true, raid = false,
    guild = false, say = false, channels = false, cooldown = 30, sound = true })
assert(not keywords.context.events.CHAT_MSG_GUILD, "unselected scope not registered")
E:Emit(keywords, "CHAT_MSG_PARTY", "readyX", "Tank")
assert(#messages == 0, "phrases match literal text, not Lua patterns")
E:Emit(keywords, "CHAT_MSG_PARTY", "READY.", "Tank")
E:Emit(keywords, "CHAT_MSG_PARTY", "ready.", "Tank")
assert(#messages == 1 and sounds == 1, "case-insensitive and rate limited")
E:Emit(keywords, "CHAT_MSG_PARTY", E.secret, "Tank")
E:Emit(keywords, "CHAT_MSG_PARTY", "key", E.secret)
assert(#messages == 1, "restricted message or author excluded")
now = now + 31
E:Emit(keywords, "CHAT_MSG_PARTY", "ready.", "Tank")
assert(#messages == 2, "rate window expires")
keywords.config.words = ""; keywords:Refresh()
assert(not next(keywords.context.events), "empty phrase list removes listeners")
keywords:EditPhrases()
keywords.config.words = "newer settings"
assert(window.edit.onSave(keywords, "old edit") == false, "stale keyword editor cannot overwrite newer settings")
keywords:EditPhrases()
assert(window.edit.onSave(keywords, string.rep("目", 80)), "80 UTF-8 characters fit the phrase limit")
keywords:EditPhrases()
assert(window.edit.onSave(keywords, string.rep("目", 81)) == false, "81 UTF-8 characters exceed the phrase limit")

local quantity = 5
C_CurrencyInfo = {
    GetCurrencyInfo = function(id) if id == 42 then return { name = "Tokens", quantity = quantity,
        maxQuantity = 100, maxWeeklyQuantity = 100, quantityEarnedThisWeek = quantity } end end,
    GetCurrencyListSize = function() return 2 end,
    GetCurrencyListLink = function(i) return i == 1 and "|Hcurrency:42|hTokens|h" or E.secret end,
}
S.CharacterData("currencyGoals").goals = { [42] = 10 }
E:Load("MSUF_Suite_QualityOfLife/CurrencyGoals.lua")
local currency = E:Start("currencyGoals", { notifyGoal = true, notifyCap = true, capPercent = 90 })
assert(#messages == 2, "initial state never spams old goals")
quantity = 11; E:Emit(currency, "CURRENCY_DISPLAY_UPDATE"); E:Flush()
assert(#messages == 3, "goal crossing notifies")
E:Emit(currency, "CURRENCY_DISPLAY_UPDATE"); E:Flush()
assert(#messages == 3, "unchanged currency does not repeat")
quantity = 95; E:Emit(currency, "CURRENCY_DISPLAY_UPDATE"); E:Flush()
assert(#messages == 4, "cap crossing notifies once")
quantity = E.secret; E:Emit(currency, "CURRENCY_DISPLAY_UPDATE"); E:Flush()
assert(#messages == 4, "secret quantity cannot enter calculations")
quantity = 5
currency:Open(); window.spec.actions[1].run()
assert(#window.spec.rows() == 1, "currency picker ignores restricted link")
window.spec.actions[1].run(currency, window.spec.rows()[1])
assert(window.edit.onSave(currency, "-1") == false, "target validation")
assert(window.edit.onSave(currency, "20"))
assert(S.CharacterData("currencyGoals").goals[42] == 20)
quantity = 21
local beforeGoal = #messages
E:Emit(currency, "CURRENCY_DISPLAY_UPDATE"); E:Flush()
assert(#messages == beforeGoal + 1, "first earning after changing target must notify")
currency:Open()
window.spec.actions[2].run(currency, window.spec.rows()[1])
S.CharacterData("currencyGoals").goals[42] = nil
assert(window.edit.onSave(currency, "30") == false, "stale goal editor cannot recreate a removed goal")
S.CharacterData("currencyGoals").goals[42] = 500
local earned = 50
C_CurrencyInfo.GetCurrencyInfo = function()
    return { name = "Tokens", quantity = 5, maxQuantity = 100, useTotalEarnedForMaxQty = true, totalEarned = earned }
end
currency:Refresh()
local beforeCap = #messages
earned = 95; E:Emit(currency, "CURRENCY_DISPLAY_UPDATE"); E:Flush()
assert(#messages == beforeCap + 1, "earned-total currency cap follows totalEarned instead of spendable balance")
earned = E.secret; E:Emit(currency, "CURRENCY_DISPLAY_UPDATE"); E:Flush()
assert(#messages == beforeCap + 1, "secret lifetime earnings are never compared or formatted")

local setPoint, tracked = nil, false
local position = { x = .25, y = .75 }
C_Map = { GetBestMapForUnit = function() return 84 end, GetPlayerMapPosition = function() return position end,
    GetMapInfo = function() return { name = "City" } end, GetUserWaypoint = function() return E.secret end,
    CanSetUserWaypointOnMap = function() return true end, SetUserWaypoint = function(point) setPoint = point; return true end }
UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { map = map, x = x, y = y } end }
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(value) tracked = value end }
local remembered
S.Navigation = { Changed = function() end, Remember = function(point, source) remembered = { point, source } end }
E:Load("MSUF_Suite_QualityOfLife/Navigation/WaypointLists.lua")
local waypoints = E:Start("waypointLists", { superTrack = true })
waypoints:Open(); window.spec.actions[1].run(waypoints, nil, window)
assert(window.edit.onSave(waypoints, "Bank"))
assert(window.edit.onSave(waypoints, "Weekly"))
local points = S.CharacterData("waypointLists").points
assert(#points == 1 and points[1].map == 84 and not setPoint, "saving never activates movement or a pin")
waypoints:Open(); local rows = window.spec.rows()
window.spec.actions[4].run(waypoints, rows[1], window)
assert(setPoint.map == 84 and setPoint.x == .25 and tracked, "explicit activation uses exact saved coordinates")
assert(remembered and remembered[1] == nil and remembered[2] == "manual",
    "a saved place started while Navigation is off leaves the old route or keeps a destination nobody clears")
S.Navigation.owner = {}
window.spec.actions[4].run(waypoints, rows[1], window)
assert(remembered[1].map == 84 and remembered[2] == "manual", "a running Navigation misses the saved place the player starts")
S.Navigation.owner = nil
window.spec.actions[2].run(waypoints, nil, window)
assert(#points == 1, "restricted map pin ignored")
window.spec.actions[5].run(waypoints, rows[1]); local previous = NS.DB; NS.DB = {}
local question = window.question
assert(question.text == "Remove saved waypoint \"%s\"?" and question.text_arg1 == rows[1].point.name and question.text_arg1 ~= nil
    and question.acceptText == "Remove" and question.cancelText == "Cancel", "the remove question does not name the waypoint")
window.confirm(); assert(#points == 1, "stale remove confirmation rejected")
NS.DB = previous

local volumes, restoreCount, kind = {}, 0, "world"
S.RestoreCVar = function(_, key) volumes[key] = nil; restoreCount = restoreCount + 1 end
S.InstanceKind = function() return kind end
E:Load("MSUF_Suite_QualityOfLife/SharedItems.lua")
E:Load("MSUF_Suite_QualityOfLife/SoundProfiles.lua")
local sound = E.modules.soundProfiles
sound.active, sound.context = true, E:Context()
sound.context.CVar = function(_, key, value) volumes[key] = value end
sound.config = { worldMusic = 10, worldAmbience = 20, worldEffects = 30,
    partyMusic = 40, partyAmbience = 50, partyEffects = 60, raidMusic = 70, raidAmbience = 80, raidEffects = 90 }
sound:Enable(); assert(volumes.Sound_MusicVolume == .1)
kind = "party"; E:Emit(sound, "ZONE_CHANGED_NEW_AREA"); assert(volumes.Sound_MusicVolume == .4)
E:Combat(true); kind = "raid"; E:Emit(sound, "ZONE_CHANGED_NEW_AREA")
assert(volumes.Sound_MusicVolume == .4, "combat defers context writes")
E:Combat(false); E:Emit(sound, "PLAYER_REGEN_ENABLED"); assert(volumes.Sound_MusicVolume == .7)
S.SuspendSoundProfile(); S.instances.fishingComfort = { audio = true }; S.RefreshSoundProfile()
assert(not volumes.Sound_MusicVolume, "fishing owns sound until it ends")
S.instances.fishingComfort.audio = nil; S.RefreshSoundProfile(); assert(volumes.Sound_MusicVolume == .7)
sound:Disable(); assert(not next(volumes), "disable releases owned sound settings")

do
    local files, reads = 0, 0
    function S.SetMany(id, values)
        local module = E.modules[id]
        for key, value in pairs(values) do module.config[key] = value end
        module:Refresh()
        return true
    end
    NS.SharedMedia = function() return { -- the core's; the controller has none, as in the client
        List = function() return { "Signal" } end,
        Fetch = function(_, kind, name, silent)
            assert(kind == "sound" and name == "Signal" and silent, "sound is resolved through SharedMedia")
            return "signal.ogg"
        end,
    } end
    PlaySoundFile = function(path) assert(path == "signal.ogg"); files = files + 1 end
    GetChannelList = function() return 1, "Trade", false, 4, "LookingForGroup", false end
    GetTime = function() reads = reads + 1; return now end
    GetServerTime = function() return now end
    S.QoLCopyDialog = function() return {} end
    S.QoLShowCopy = function(_, text) window.copied = text end
    S.QoLClearCopy = function() window.copied = nil end
    keywords.config.words = "Lead\nQuick"
    keywords.config.phraseOptions = ""
    keywords:Refresh()

    local function Row(key)
        for _, row in ipairs(window.spec.rows(keywords)) do
            if row.key == key then return row end
        end
        error("Missing row " .. key)
    end
    local function Channel(text, channel)
        E:Emit(keywords, "CHAT_MSG_CHANNEL", text, "Leader", nil, nil, nil, nil, nil, nil, channel)
    end
    local function OpenChannel(key)
        keywords:Open()
        window.spec.actions[4].run(keywords, Row(key))
    end
    local function ApplyChannels()
        window.spec.actions[1].run(keywords, nil, window)
    end

    OpenChannel("lead")
    assert(Row("").checked, "rules initially follow the default scope")
    window.spec.onSelect(keywords, Row("channel:Trade"))
    window.spec.onSelect(keywords, Row("guild"))
    window.spec.onSelect(keywords, Row("party"))
    window.spec.actions[2].run(keywords)
    assert(window.edit.onSave(keywords, "  LookingForGroup  "))
    assert(Row("channel:Trade").checked and Row("channel:LookingForGroup").checked and Row("guild").checked)
    ApplyChannels()
    assert(keywords.context.events.CHAT_MSG_CHANNEL and keywords.context.events.CHAT_MSG_GUILD,
        "explicit scopes work independently of the global defaults")
    assert(not keywords.context.events.CHAT_MSG_RAID, "unrelated event remains dormant")
    assert(Row("lead").detail:find("LookingForGroup", 1, true))

    OpenChannel("quick")
    window.spec.onSelect(keywords, Row("channel:Trade"))
    ApplyChannels()
    window.spec.actions[5].run(keywords, Row("lead"))
    window.spec.actions[2].run(keywords, Row("lsm:Signal"))
    assert(files == 1, "sound picker plays the selected sound")
    window.spec.actions[1].run(keywords, Row("lsm:Signal"), window)
    assert(Row("lead").detail:find("Signal", 1, true))

    local initial = #messages
    local beforeReads = reads
    Channel("lead", E.secret)
    Channel("lead", "General")
    assert(#messages == initial and reads == beforeReads,
        "restricted or irrelevant named channels return before reading the clock")
    Channel("quick", "LookingForGroup")
    assert(#messages == initial, "a rule watches only its own named channels")
    Channel("LEAD", "Trade")
    Channel("lead", "LookingForGroup")
    E:Emit(keywords, "CHAT_MSG_GUILD", "lead", "Leader")
    assert(#messages == initial + 1 and files == 2, "one rule shares its cooldown across all selected channels")
    now = now + 31
    Channel("Lead", "LOOKINGFORGROUP")
    now = now + 31
    E:Emit(keywords, "CHAT_MSG_GUILD", "lead", "Leader")
    assert(#messages == initial + 3 and files == 4, "configured sound plays on both named and group routes")

    local instanceRaid, groupReads = true, 0
    LE_PARTY_CATEGORY_INSTANCE = {}
    IsInRaid = function(category)
        assert(category == LE_PARTY_CATEGORY_INSTANCE)
        groupReads = groupReads + 1
        return instanceRaid
    end
    now = now + 31
    E:Emit(keywords, "CHAT_MSG_INSTANCE_CHAT", "other text", "Leader")
    assert(groupReads == 0, "nonmatching instance chat does not read group state")
    E:Emit(keywords, "CHAT_MSG_INSTANCE_CHAT", "lead", "Leader")
    assert(#messages == initial + 3, "a party rule does not match raid instances")
    instanceRaid = false
    E:Emit(keywords, "CHAT_MSG_INSTANCE_CHAT", "lead", "Leader")
    assert(#messages == initial + 4 and groupReads == 2, "a party rule sees party instances through the same route")

    local function MeasureUnrelated()
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 200 do Channel("lead", "General") end
        local delta = collectgarbage("count") - before
        collectgarbage("restart")
        return delta
    end
    assert(math.min(MeasureUnrelated(), MeasureUnrelated()) < 0.1, "irrelevant channel warm path has no retained allocation")

    for index = 1, 105 do
        now = now + 31
        Channel("Lead " .. index, "Trade")
    end
    keywords:Open()
    window.spec.selectTab(keywords, "matches")
    local rows = window.spec.rows()
    assert(#rows == 100 and rows[1].label == "Leader: Lead 105" and rows[100].label == "Leader: Lead 6", "recent hits are bounded and newest-first")
    window.spec.actions[3].run(keywords, rows[1])
    assert(window.copied == rows[1].text, "copy action takes the selected match")
    now = now + 31
    Channel("Lead newest", "Trade")
    assert(window.spec.rows()[1].label == "Leader: Lead 105", "an open list holds a snapshot rather than repainting per event")
    window.spec.actions[2].run()
    assert(window.spec.rows()[1].label == "Leader: Lead newest", "refresh takes a new hit snapshot")
    window.spec.actions[4].run()
    assert(#window.spec.rows() == 0, "clear empties the session list")

    keywords:Open()
    window.spec.actions[1].run(keywords, Row("lead"))
    assert(window.edit.title == "Add phrase" and window.edit.onSave(keywords, "Third"), "add works with an existing selection")
    assert(Row("lead") and Row("third"), "add preserves the selected phrase")
    window.spec.actions[2].run(keywords, Row("third"))
    assert(window.edit.onSave(keywords, "THIRD edit"), "a phrase can be renamed")
    window.spec.actions[3].run(keywords, Row("third edit"))
    window.confirm()
    assert(#window.spec.rows(keywords) == 2, "remove action deletes only the selected rule after confirmation")

    local config = keywords.config
    keywords.config = { words = "", phraseOptions = "", cooldown = config.cooldown }
    keywords:Refresh()
    assert(not next(keywords.context.events), "empty profile unregisters keyword events")
    keywords:Open()
    window.spec.selectTab(keywords, "matches")
    assert(#window.spec.rows() == 0, "profile switch clears collected messages")
end

do
    local config = { words = "Ready", party = true, guild = false, cooldown = 30, sound = true }
    keywords.config = config
    keywords:Refresh()
    local start, printed, played = now, #messages, sounds
    local function Send(seconds, event, word)
        now = start + seconds
        assert(keywords.context.events[event])
        E:Emit(keywords, event, word, "Mage")
    end
    Send(0, "CHAT_MSG_PARTY", "Ready")
    local notice = saved.entries[1]
    now = start + 2
    assert(S.Set("keywordAlerts", "guild", true))
    Send(3, "CHAT_MSG_PARTY", "Ready")
    Send(3, "CHAT_MSG_GUILD", "READY")
    assert(#messages == printed + 1 and sounds == played + 1 and keywords.hitCount == 1 and notice.count == 1,
        "enabling a second channel reset the original phrase deadline")

    assert(S.Set("keywordAlerts", "words", "Other\n ready "))
    Send(4, "CHAT_MSG_PARTY", "Other")
    Send(29, "CHAT_MSG_PARTY", "Ready")
    assert(#messages == printed + 2 and notice.count == 1, "cooldowns followed row numbers instead of folded phrases")
    Send(30, "CHAT_MSG_GUILD", "Ready")
    Send(30, "CHAT_MSG_PARTY", "Other")
    assert(#messages == printed + 3 and sounds == played + 3 and notice.count == 2, "original expiry moved")

    assert(S.Set("keywordAlerts", "words", "Other"))
    assert(S.Set("keywordAlerts", "words", "Ready"))
    Send(31, "CHAT_MSG_PARTY", "Ready")
    assert(#messages == printed + 4, "a removed rule left a stale deadline")
    keywords.config = { words = "Ready", party = true, guild = true, cooldown = 30, sound = true }
    keywords:Refresh()
    Send(32, "CHAT_MSG_PARTY", "Ready")
    assert(#messages == printed + 5 and keywords.hitCount == 1, "another profile inherited a deadline")
    keywords:Disable()
    keywords:Enable()
    Send(33, "CHAT_MSG_PARTY", "Ready")
    assert(#messages == printed + 6 and keywords.hitCount == 1, "a restarted module inherited a deadline")
end

print("PASS everyday tools: bounded notices, literal scoped keywords, currency crossings, manual waypoints, sound lifecycle")
