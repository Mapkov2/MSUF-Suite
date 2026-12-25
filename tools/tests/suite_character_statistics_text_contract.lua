-- Statistics whose value is a text, such as sums of money and the names of "most ..." statistics. Retail's own list prints
-- what GetStatistic returns (Blizzard_AchievementUI.lua), WoW Forever's own page only what tonumber reads
-- (Blizzard_Statistics/Camelot/StatisticsFrame.lua). Real reader, real measuring and real tab search on both clients.
local root = assert(arg[1], "Suite root required")
local DASH, RESTRICTED, LETTER, LINE = "—", newproxy(), 6, 11
local LONG = "The longest creature name of the whole game, which never fits on a single line of its card (1204)"
local function Noop() end

local function Coins(gold, silver)
    return ("%d|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t %d|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"):format(gold, silver)
end

local function Open(forever, stats)
    local W = { paints = 0, measured = 0, groups = {} }
    local env = setmetatable({ MSUF_NS = { Client = { Flavor = "Mainline", IsForever = forever } } }, { __index = _G })
    env._G, env.RETRIEVING_DATA = env, "Retrieving data"
    env.issecretvalue = function(value) return rawequal(value, RESTRICTED) end
    env.InCombatLockdown = function() return false end
    env.UnitAffectingCombat = env.InCombatLockdown
    env.GetStatisticsCategoryList = function() return { 1 } end
    env.GetCategoryInfo = function() return "Character" end
    env.GetCategoryNumAchievements = function() return #stats end
    env.GetStatistic = function(_, index) return stats[index][2], false, index end
    env.GetAchievementInfo = function(id) return id, stats[id][1] end
    local now, timer, watcher = 0, nil, { events = {} }
    env.GetTime = function() return now end
    env.C_Timer = { NewTimer = function(delay, run)
        timer = { due = now + delay, run = run, Cancel = function() timer = nil end }
        return timer
    end }
    function watcher:RegisterEvent(event) self.events[event] = true end
    function watcher:UnregisterEvent(event) self.events[event] = nil end
    function watcher:UnregisterAllEvents() self.events = {} end
    function watcher:SetScript(script, run) self[script] = run end
    env.CreateFrame = function() return watcher end

    -- An inline texture is as wide as two letters. Text wraps at the set width.
    local Widget = { GetFrameLevel = function() return 1 end }
    local function Width(text)
        W.measured = W.measured + 1
        return #text:gsub("|T.-|t", "##") * LETTER
    end
    function Widget:SetText(text) self.text = text end
    function Widget:GetText() return self.text end
    function Widget:SetWidth(width) self.width = width end
    function Widget:GetUnboundedStringWidth() return Width(self.text) end
    function Widget:GetStringHeight() return LINE * math.ceil(Width(self.text) / self.width) end
    -- WoW Forever's font strings cannot measure a text they do not show.
    if not forever then function Widget:GetUnboundedStringWidthForText(text) return Width(text) end end
    local meta = { __index = function(_, key)
        return Widget[key] or key ~= "GetUnboundedStringWidthForText" and key:find("^%u") and Noop or nil
    end }
    local function New() return setmetatable({}, meta) end

    local host, NS = {}, { Window = { CreateChild = New } }
    env.MSUFSuite = host
    local function Load(path, addon, space) setfenv(assert(loadfile(root .. "/" .. path)), env)(addon, space) end
    Load("MSUF_Suite/Core/Platform.lua", "MSUF_Suite", host)
    Load("MSUF_Suite/Core/CharacterTabs.lua", "MSUF_Suite", host)
    Load("MSUF_Suite/Core/InventoryRules.lua", "MSUF_Suite", host)
    host.Suite = { CreateFrame = New, CreateTexture = New, CreateFontString = New, SetFont = Noop, ModuleState = Noop }
    for _, file in ipairs({ "Bootstrap", "ReputationSearch", "Statistics", "GroupLayout" }) do
        Load("MSUF_Suite_CharacterPanel/" .. file .. ".lua", "MSUF_Suite_CharacterPanel", NS)
    end

    local view = { frame = New(), footer = New(), fontRevision = 1, fontPath = "font" }
    view.report = NS.GroupLayout.NewList(view, New(), 656, 480, 2, Noop, false, true)
    local observer = { view = view, tab = "statistics", StatisticsVisible = function() return true end }
    W.observer = observer -- the reader holds its viewers weakly
    function observer.StatisticsReady()
        W.paints = W.paints + 1
        assert(NS.Statistics.Read(W.groups, observer), "a finished report was not readable")
        NS.GroupLayout.Paint(view.report, W.groups, false)
    end
    local function Settle()
        for _ = 1, 100 do
            if not watcher.OnUpdate then return end
            watcher.OnUpdate(watcher, .02)
        end
        error("the statistics never settled")
    end
    function W.Change(index, value)
        stats[index][2] = value
        assert(watcher.events.CRITERIA_UPDATE, "the statistics stopped watching for changes")
        watcher.OnEvent(watcher, "CRITERIA_UPDATE")
        local refresh = assert(timer, "a changed statistic scheduled no refresh")
        now, timer = refresh.due, nil
        refresh.run()
        Settle()
    end
    function W.Row(index)
        return W.groups[1].rows[index].value, view.report.rowLayouts[1][index].height
    end
    local style = { Panel = New, Font = New, Texture = New, Button = New, Tint = Noop }
    function W.Find(query, groups)
        local found = {}
        local shown = NS.ReputationSearch.Show(view, { tab = "statistics", groups = groups or W.groups, query = query }, style)
        for _, group in ipairs(shown) do
            for _, row in ipairs(group.rows) do found[#found + 1] = row.label end
        end
        return table.concat(found, ", ")
    end
    NS.Statistics.Read(W.groups, observer)
    Settle()
    return W
end

local function Check(forever)
    local function Fail(text) return (forever and "Forever: " or "Retail: ") .. text end
    local stats = {
        { "Total deaths", "134" }, { "Creature killed the most", "Humanoid (1204)" }, { "Total gold acquired", Coins(1204, 37) },
        { "Duels won", "--" }, { "Quests abandoned", "0" }, { "Flight paths taken" }, { "Mounts owned", "" }, { "Highest damage", RESTRICTED },
    }
    local W = Open(forever, stats)
    local function Same(index, expected, height)
        local value, rowHeight = W.Row(index)
        assert(value == expected, Fail(("%s shows %s instead of %s"):format(stats[index][1], tostring(value), tostring(expected))))
        if height then assert(rowHeight == height, Fail(("%s is %d high instead of %d"):format(stats[index][1], rowHeight, height))) end
    end
    local function Text(value) return forever and DASH or value end
    assert(W.paints == 1 and #W.groups == 1 and #W.groups[1].rows == #stats, Fail("the report is incomplete"))
    Same(1, 134, 24)
    Same(2, Text("Humanoid (1204)"), 24)
    Same(3, Text(Coins(1204, 37)), 24)
    for index = 4, #stats do Same(index, DASH, 24) end

    -- The same answers again keep the published rows and paint nothing.
    local group = W.groups[1]
    W.Change(2, "Humanoid (1204)")
    assert(W.paints == 1 and W.groups[1] == group, Fail("unchanged statistics were painted again"))

    -- A number stays in its column, so nothing needs a new measurement.
    local measured = W.measured
    W.Change(1, "135")
    Same(1, 135, 24)
    assert(W.paints == 2 and W.measured == measured, Fail("a changed number measured the report again"))

    -- A text can need more or fewer lines than the value before it, and the row follows both ways.
    local function Swap(index)
        local before = stats[index][2]
        local shown = tonumber(before) or before == "--" and DASH or Text(before)
        W.Change(index, LONG)
        local value, height = W.Row(index)
        assert(value == Text(LONG) and (height > 24) == not forever, Fail("a longer text is cut off by the height of the value before"))
        W.Change(index, before)
        Same(index, shown, 24)
        W.Change(index, LONG)
        W.Change(index, "0")
        Same(index, DASH, 24)
        W.Change(index, before)
        Same(index, shown, 24)
    end
    Swap(2)
    Swap(4)
    if forever then assert(W.paints == 2, Fail("values its own page hides were painted")) end
    Swap(1)

    -- The tab search reads what is on the screen: texts, but not the file names of their inline textures.
    assert(W.Find("135") == "Total deaths")
    assert(W.Find("1204") == (forever and "" or "Creature killed the most, Total gold acquired"), Fail("the search misses a shown text"))
    assert(W.Find("humanoid") == (forever and "" or "Creature killed the most"))
    assert(W.Find("moneyframe") == "" and W.Find("icon:0") == "", Fail("the search found the name of a coin texture"))
    local currencies = { { title = "Currencies", rows = { { label = "|T1455894:13:13|t Honor", value = "900" } } } }
    assert(W.Find("honor", currencies) ~= "" and W.Find("900", currencies) ~= "")
    assert(W.Find("1455894", currencies) == "", Fail("the search found the file number of an icon"))
end

Check(false)
Check(true)
print("Character statistics: texts shown, measured and searched as on Blizzard's own pages of both clients")
