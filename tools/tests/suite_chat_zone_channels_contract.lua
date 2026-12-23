-- A channel the player lists by name is found in every zone. On both clients an event names a zone channel with its
-- zone ("Trade - City": ChatFrameOverrides.lua takes only the number off, "General - Ironforge" in ChatFrameUtil.lua),
-- while the client's channel list and the Suite's own texts name it without. A community is "Name - Stream".
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Comfort = assert(loadfile(root .. "/tools/tests/comfort_fixture.lua"))()
wipe = function(t) for key in pairs(t) do t[key] = nil end return t end
local now, line = 100, 0
GetTime = function() return now end
GetServerTime = GetTime
UnitGUID = function() return "Player-1-SELF" end

-- CHAT_MSG_CHANNEL as ChatInfoDocumentation.lua orders it: the channel's zone ID, its index, its name without the number.
local function Payload(text, zoneID, index, name)
    line = line + 1
    return text, "Bob-Realm", "", index .. ". " .. name, "Bob", "", zoneID, index, name, 0, line, "Player-1-BOB", 0, false
end

for _, forever in ipairs({ false, true }) do
    local client = forever and "Forever: " or "Mainline: "
    local E = Comfort.New(root, forever)
    local S = E.S

    -------------------------------------------------------------- the spam filter's channel list
    local filter
    ChatFrameUtil = {
        AddMessageEventFilter = function(event, callback) if event == "CHAT_MSG_CHANNEL" then filter = callback end end,
        RemoveMessageEventFilter = function() filter = nil end,
    }
    local config, catalogNS = Support.CatalogDefaults(root, "chat", nil, { isForever = forever })
    local chat = {}
    assert(loadfile(root .. "/MSUF_Suite_Chat/SpamFilter.lua"))("MSUF_Suite_Chat", { NS = E.NS, Suite = S, Chat = chat })
    config.spamFilter, config.spamPhrases = true, "boost"
    local function Hidden(...) return filter({}, "CHAT_MSG_CHANNEL", Payload(...)) == true end
    local function Expect(list, seconds, cases)
        config.spamChannels, config.spamRepeatSeconds = list, seconds
        chat.SpamFilterRefresh({ config = config })
        for _ = 1, 2 do
            for _, case in ipairs(cases) do
                assert(Hidden("cheap boost", case[1], case[2], case[3]) == case[4],
                    client .. case[3] .. (case[4] and " is not filtered" or " is filtered") .. " by the list '" .. list .. "'")
            end
        end
    end
    local general, trade = { 1, 1, "General - Elwynn Forest" }, { 2, 2, "Trade - City" }
    -- The field's own example, on through a change of zone.
    Expect(catalogNS.SuiteCatalog.chat.rules.spamChannels.placeholder, 0, { { 1, 1, general[3], true },
        { 1, 1, "General - Stormwind City", true }, { 2, 2, trade[3], true }, { 22, 3, "LocalDefense - Elwynn Forest", false },
        { 26, 4, "LookingForGroup", false }, { 0, 5, "tradeguild", false } })
    Expect("trade - city, Raiders - Loot, mychannel", 0, { { 2, 2, trade[3], true }, { 2, 2, "Trade - Dalaran", false },
        { 0, 5, "Raiders - Loot", true }, { 0, 6, "Raiders - Talk", false }, { 0, 7, "MyChannel", true }, { 0, 8, "Trade", false } })
    -- A listed zone channel hides repeats too.
    config.spamPhrases = ""
    config.spamChannels, config.spamRepeatSeconds = "Trade", 30
    chat.SpamFilterRefresh({ config = config })
    assert(not Hidden("wts sword", unpack(trade)) and Hidden("wts sword", unpack(trade)), client .. "a repeat in Trade was shown")
    assert(not Hidden("wts sword", unpack(general)) and not Hidden("wts sword", unpack(general)),
        client .. "a repeat in a channel off the list was hidden")

    -------------------------------------------------------------- the channels of a watched phrase
    local window, alerts = {}, 0
    S.ToolListWindow = { Open = function(_, spec) window.spec = spec return window end, Refresh = function() end,
        Edit = function(_, spec) window.edit = spec end }
    S.Print = function() alerts = alerts + 1 end
    S.Notifications = { Push = function() end }
    function S.SetMany(id, values)
        for key, value in pairs(values) do E.modules[id].config[key] = value end
        E.modules[id]:Refresh()
        return true
    end
    -- The names the client keeps in a window's channel list (ChatConfigFrame.lua compares both as they are).
    GetChannelList = function() return 1, "General", false, 2, "Trade", false, 4, "LookingForGroup", false end
    E:Load("MSUF_Suite_QualityOfLife/KeywordAlerts.lua")
    local keywords = E:Start("keywordAlerts", { words = "Tank\nHealer\nPotion", phraseOptions = "", cooldown = 0 })
    local function Row(key)
        for _, row in ipairs(window.spec.rows()) do if row.key == key then return row end end
        error(client .. "no row " .. key)
    end
    local function Choose(phrase, ...)
        keywords:Open()
        window.spec.actions[4].run(keywords, Row(phrase))
        for _, name in ipairs({ ... }) do
            window.spec.actions[2].run()
            assert(window.edit.onSave(keywords, name) == true and Row("channel:" .. name).checked)
        end
    end
    local function Apply() window.spec.actions[1].run(keywords, nil, window) end
    Choose("tank")
    window.spec.onSelect(keywords, Row("channel:Trade"))
    Apply()
    Choose("healer", "General", "Raiders - Loot")
    Apply()
    Choose("potion", "trade - city")
    Apply()
    local function Alerted(text, ...)
        local before = alerts
        E:Emit(keywords, "CHAT_MSG_CHANNEL", Payload(text, ...))
        return alerts > before
    end
    for _ = 1, 2 do
        for _, case in ipairs({ { "tank", 2, 2, trade[3], true }, { "tank", 2, 2, "Trade - Dalaran", true }, { "tank", 0, 8, "Trade", true },
            { "tank", 1, 1, general[3], false }, { "tank", 26, 4, "LookingForGroup", false }, { "healer", 1, 1, general[3], true },
            { "healer", 1, 1, "General - Stormwind City", true }, { "healer", 2, 2, trade[3], false },
            { "healer", 0, 5, "Raiders - Loot", true }, { "healer", 0, 6, "Raiders - Talk", false },
            { "potion", 2, 2, trade[3], true }, { "potion", 2, 2, "Trade - Dalaran", false } }) do
            assert(Alerted(case[1], case[2], case[3], case[4]) == case[5],
                client .. case[1] .. (case[5] and " gave no alert in " or " alerted in ") .. case[4])
        end
    end
    -- Another choice counts at once, also for a channel that has been heard before.
    keywords.config.phraseOptions = "tank\tchannel:General\t"
    keywords:Refresh()
    assert(not Alerted("tank", unpack(trade)) and Alerted("tank", unpack(general)), client .. "a new choice of channels kept the former one")
end
print("PASS chat zone channels: the spam filter's list and the watched phrases name them without the zone, both clients")
