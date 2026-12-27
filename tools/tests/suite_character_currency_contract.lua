local root = assert(arg[1], "Suite root required")
local accountEvent = "ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED"
local file = os.getenv("SUITE_CURRENCY_SOURCE") or root .. "/MSUF_Suite_CharacterPanel/Currency.lua"
local secret = newproxy()
local function Public(value) return not rawequal(value, secret) end

local function Header(name, depth)
    return { name = name, currencyListDepth = depth, isHeader = true, isHeaderExpanded = false }
end

local function Row(id, name, quantity, transferable, inactive)
    return { currencyID = id, name = name, quantity = quantity, isAccountTransferable = transferable,
        isTypeUnused = inactive, iconFileID = 13, discovered = true }
end

local function Client(forever)
    local ns, state, shown, noCombat, calls, failRead = {}, nil, nil, true, {}, false
    local defaultFilter = forever and 1 or 0
    local filter, ready, open, requests, rosterReads = defaultFilter, false, {}, 0, 0
    local now, paints = 0, 0
    local blockedWrites = 0
    local outer, inner = Header("Expansion", 0), Header("Season", 1)
    local current = Row(1, "Crests", 4, true)
    local alt = Row(2, "Badges", 0, true)
    alt.discovered = false
    local bound = Row(3, "Überreste", 1, false)
    local inactive = Row(4, "Coins", 0, false, true)
    local restricted = Row(5, "Secret amount", secret, secret)
    local function Rows()
        local rows = { outer }
        if open[outer] then
            rows[#rows + 1] = inner
            if open[inner] then
                rows[#rows + 1] = current
                if filter == 2 then rows[#rows + 1] = alt end
                rows[#rows + 1] = bound
                rows[#rows + 1] = inactive
                rows[#rows + 1] = restricted
            end
        end
        return rows
    end
    local function Echo()
        if state then
            assert(not ns.Currency.Invalidate(state, "CURRENCY_DISPLAY_UPDATE"), "a list write recursively invalidated its scan")
        end
    end
    local api = {
        IsAccountCharacterCurrencyDataReady = function() return ready end,
        RequestCurrencyDataForAccountCharacters = function() assert(noCombat); requests = requests + 1 end,
        GetCurrencyFilter = function() return filter end,
        SetCurrencyFilter = function()
            blockedWrites = blockedWrites + 1
            error("ADDON_ACTION_BLOCKED: SetCurrencyFilter")
        end,
        GetCurrencyListSize = function() return #Rows() end,
        GetCurrencyInfo = function(id) return id == 1 and current or nil end,
        GetCurrencyListInfo = function(index)
            if failRead and index == 3 then error("currency list changed during the walk") end
            local item = assert(Rows()[index])
            if item.isHeader then item.isHeaderExpanded = open[item] == true end
            return item
        end,
        ExpandCurrencyList = function(index, expanded)
            assert(noCombat)
            local item = assert(Rows()[index])
            assert(item.isHeader)
            calls[#calls + 1] = item.name .. (expanded and "+" or "-")
            open[item] = expanded or nil
            Echo()
        end,
        FetchCurrencyDataFromAccountCharacters = function(id)
            rosterReads = rosterReads + 1
            return {
                { characterGUID = "player", quantity = 4 },
                { characterGUID = "alt", fullCharacterName = "Other-Realm", quantity = id == 1 and 6 or 9 },
                { characterGUID = secret, quantity = 99 },
            }
        end,
    }
    local module
    local context = { timers = {} }
    function context:After(delay, callback)
        local timer = self.timers[callback]
        if not timer then timer = { callback = callback }; self.timers[callback] = timer end
        timer.pending, timer.deadline = true, now + delay
        return timer
    end
    function context:Cancel(callback)
        local timer = self.timers[callback]
        if timer then timer.pending = false end
    end
    module = {
        tab = "currency",
        config = { currencyView = 1, currencyIcons = false, currencyShowInactive = true },
        context = context,
        view = { ShowCurrency = function(_, data) state, shown, paints = data, data.groups, paints + 1 end,
            frame = { IsShown = function() return true end }, IsMinimized = function() return false end },
    }
    local function TimerHandles()
        local count = 0
        for _ in pairs(context.timers) do count = count + 1 end
        return count
    end
    local function PendingTimer()
        for _, timer in pairs(context.timers) do if timer.pending then return timer end end
    end
    local function FireAt(time)
        now = time
        local due = {}
        for _, timer in pairs(context.timers) do
            if timer.pending and timer.deadline <= now then
                timer.pending = false
                due[#due + 1] = timer
            end
        end
        for _, timer in ipairs(due) do timer.callback(module) end
    end
    local function Value(name)
        for _, group in ipairs(shown) do
            for _, row in ipairs(group.rows) do if row.label == name then return row.value end end
        end
    end
    ns.Host = { Client = { isForever = forever }, InCombat = function() return not noCombat end }
    ns.Suite = { Finish = function(fn, ...) return true, fn(...) end, Dispatch = function(fn, ...)
        local ok, first, second = pcall(fn, ...)
        if ok then return first, second end
    end }
    ns.Number = function(value) if Public(value) and type(value) == "number" then return value end end
    ns.String = function(value) if Public(value) and type(value) == "string" then return value end end
    ns.Public, ns.Text = Public, tostring
    local env = setmetatable({
        C_CurrencyInfo = api, Enum = { CurrencyFilterType = { DiscoveredOnly = 1, DiscoveredAndAllAccountTransferable = 2 } },
        canaccesstable = function() return true end, BreakUpLargeNumbers = tostring,
        CaseAccentInsensitiveParse = function(text) return (text:gsub("Ü", "u"):lower()) end,
        wipe = function(tbl) for key in pairs(tbl) do tbl[key] = nil end end,
        UnitGUID = function() return "player" end,
    }, { __index = _G })
    setfenv(assert(loadfile(file)), env)("MSUF_Suite_CharacterPanel", ns)
    setfenv(assert(loadfile(root .. "/MSUF_Suite_CharacterPanel/CurrencyControls.lua")), env)("MSUF_Suite_CharacterPanel", ns)
    local currency = ns.Currency
    currency.Paint(module, false)
    assert(requests == 1 and shown[1].title == "Loading currency data")
    assert(TimerHandles() == 1, "one account request should keep one stable timer handle")
    assert(Value("Crests") == "4" and not Value("Badges"))
    assert(filter == defaultFilter and next(open) == nil)
    local expectedWrites = "Expansion+|Season+|Season-|Expansion-"
    assert(table.concat(calls, "|") == expectedWrites)
    currency.Paint(module, false)
    assert(requests == 1 and #calls == 4, "pending data ignored cached rows")
    FireAt(8)
    assert(shown[1].title == "Warband currency data unavailable" and Value("Crests") == "4")
    module.config.currencyView = 2
    currency.Paint(module, false)
    assert(shown[1].title == "Warband currency data unavailable" and not Value("Crests"))
    module.config.currencyView = 1
    currency.Reload(state)
    assert(requests == 2 and shown[1].title == "Loading currency data" and TimerHandles() == 1)
    now = 12
    currency.Reload(state)
    assert(requests == 3 and TimerHandles() == 1, "a restarted request allocated another timer handle")
    module.tab = "reputation"
    local paintsBeforeTimeout = paints
    FireAt(16)
    assert(state.waiting and shown[1].title == "Loading currency data", "a restarted request expired at its old deadline")
    FireAt(20)
    assert(shown[1].title == "Loading currency data" and paints == paintsBeforeTimeout,
        "a currency timer repainted an inactive tab")
    module.tab = "currency"
    currency.Reload(state)
    assert(requests == 4 and PendingTimer(), "a new request did not schedule its full timeout")

    ready = true
    assert(currency.Invalidate(state, accountEvent))
    assert(not PendingTimer(), "the account response left its timeout active")
    currency.Paint(module, false)
    assert(blockedWrites == 0, "opening Currency tried to change Blizzard's protected filter")
    assert(Value("Crests") == "4" and not Value("Badges"), "the native character list did not load")
    module.config.currencyView = 2
    currency.Paint(module, false)
    assert(Value("Crests") == "10" and not Value("Badges"), "Warband totals vanished under the native character filter")
    assert(rosterReads == 1)
    rosterReads = 0
    filter = 2 -- The player changes the filter from Blizzard's own menu.
    assert(currency.Invalidate(state, "CURRENCY_DISPLAY_UPDATE"))
    module.config.currencyView = 1
    currency.Paint(module, false)
    assert(Value("Badges") == "0" and Value("Überreste") == "1" and Value("Secret amount") == "—")
    state.query = currency.Query("  UBER  ")
    currency.Paint(module, false)
    assert(Value("Überreste") == "1" and not Value("Crests"), "localized search needs to use the client's case and accent handling")
    state.query = ""
    module.config.currencyView = 2
    currency.Paint(module, false)
    assert(Value("Crests") == "10" and Value("Badges") == "9" and not Value("Überreste"))
    assert(rosterReads == 2)
    module.config.currencySort = 3
    module.config.currencyFavorites = "2"
    currency.Paint(module, false)
    assert(rosterReads == 2 and shown[1].title == "Favorites" and shown[1].rows[1].id == 2)
    state.query = "crest"
    currency.Paint(module, false)
    assert(Value("Crests") == "10" and not Value("Badges"))
    state.query = ""

    module.config.currencyView = 3
    module.config.currencyShowInactive = false
    currency.Paint(module, false)
    assert(Value("Crests") == "4" and not Value("Coins") and not Value("Badges"))
    module.config.currencyHideZero, module.config.currencyShowInactive = true, true
    currency.Paint(module, false)
    assert(not Value("Coins"))

    current.quantity = 8
    assert(currency.Invalidate(state, "CURRENCY_DISPLAY_UPDATE"))
    noCombat = false
    local before = #calls
    currency.Paint(module, true)
    assert(#calls == before and Value("Crests") == "4")
    noCombat = true
    currency.Paint(module, false)
    assert(Value("Crests") == "8" and #calls == before, "an anonymous currency update rescanned the native list")

    assert(currency.Invalidate(state, "CURRENCY_DISPLAY_UPDATE", 1))
    open[outer], failRead = true, true
    currency.Paint(module, false)
    local nativeFilter = 2
    assert(filter == nativeFilter and open[outer] and not open[inner], "failed scan left a native mutation behind")
    failRead = false
    currency.Paint(module, false)
    assert(Value("Crests") == "8" and filter == nativeFilter and open[outer] and not open[inner])

    filter = defaultFilter
    assert(currency.Invalidate(state, "CURRENCY_DISPLAY_UPDATE"))
    module.config.currencyView = 2
    currency.Paint(module, false)
    assert(Value("Crests") == "14" and not Value("Badges"), "Suite kept rows from the old native filter")
    currency.Reload(state)
    currency.Invalidate(state, "ADDON_RESTRICTION_STATE_CHANGED")
    currency.Paint(module, false)
    assert(Value("Crests") == "14" and blockedWrites == 0 and filter == defaultFilter,
        "refresh or restriction changes lost known balances or changed Blizzard's protected filter")

    -- Clicks on what the list painted: a header folds its category, a currency opens its menu or links itself in chat.
    local menu, linked, shift, button = nil, nil, false, {}
    ns.Suite.Config = function(id) assert(id == "bags") return nil end
    ns.Suite.Set = function(_, key, value) module.config[key] = value end
    ns.Suite.ContextMenu = function(owner, build, entry)
        assert(owner == button, "the currency menu opened on another frame")
        menu = {}
        build(owner, { CreateButton = function(_, label, choose, data)
            menu[#menu + 1] = { label = label, Choose = function() choose(data) end }
        end }, entry)
    end
    env.IsModifiedClick = function(action) return shift and action == "CHATLINK" end
    env.HandleModifiedItemClick = function(link) linked = link return true end
    api.GetCurrencyLink = function(id) return "currency:" .. id end
    local function Painted(title, label)
        currency.Paint(module, false)
        for _, group in ipairs(shown) do
            if group.title == title then
                if not label then return group end
                for _, row in ipairs(group.rows) do if row.label == label then return row end end
            end
        end
    end
    local function Click(title, label, mouse)
        local target = assert(Painted(title, label), (label or title) .. " is missing from the list")
        menu, linked = nil, nil
        currency.Click(state, target.action, button, mouse)
    end
    module.config.currencyView, module.config.currencyFavorites = 1, ""
    for sort, title in ipairs({ "Season", "Currencies", "Currencies" }) do
        module.config.currencySort = sort
        for _, mouse in ipairs({ "LeftButton", "RightButton" }) do
            Click(title, "Crests", mouse)
            assert(menu and menu[1].label == "Add to favorites", "a " .. mouse .. " click on a currency did not open its menu")
        end
        menu[1].Choose()
        Click("Favorites", "Crests", "RightButton")
        assert(menu and menu[1].label == "Remove from favorites", "a favorite currency cannot be taken off the list again")
        menu[1].Choose()
        shift = true
        Click(title, "Crests", "LeftButton")
        assert(linked == "currency:1" and not menu, "a shift-click did not link the currency in chat")
        shift = false
        Click(title, nil, "RightButton")
        assert(Painted(title, "Crests"), "a right click folded a currency category")
        Click(title, nil, "LeftButton")
        assert(Painted(title) and not Painted(title, "Crests"), "a click did not fold the currency category")
        Click(title, nil, "LeftButton")
        assert(Painted(title, "Crests"), "a second click did not open the currency category again")
    end
    state.query = currency.Query("crest")
    Click("Currencies", "Crests", "LeftButton")
    assert(menu, "a currency found by the search did not open its menu")
    state.query = ""
    local header, crests = Painted("Currencies"), Painted("Currencies", "Crests")
    menu, noCombat = nil, false
    currency.Click(state, crests.action, button, "LeftButton")
    currency.Click(state, header.action, button, "LeftButton")
    noCombat = true
    assert(not menu and Painted("Currencies", "Crests"), "a click in combat opened a menu or folded a category")

    -- Reports > All currencies on a custom tab reads the open native list beside a single currency row.
    ns.Client, ns.IsSecret = ns.Host.Client, function(value) return not Public(value) end
    setfenv(assert(loadfile(root .. "/MSUF_Suite/Core/CharacterTabs.lua")), env)("MSUF_Suite", ns)
    ns.Host.CharacterTabs, ns.Stats, ns.Reputation = ns.CharacterTabs, {}, { OptionsKey = function() end }
    setfenv(assert(loadfile(root .. "/MSUF_Suite_CharacterPanel/Pages.lua")), env)("MSUF_Suite_CharacterPanel", ns)
    local plan = ns.Pages.CustomPlan({ cards = { { title = "Wallet", rows = {
        { source = "currencyReport", label = "" }, { source = "currency:1", label = "Single" } } } } })
    local groups, viewer = {}, { config = {} }
    local function Report()
        ns.Pages.InvalidateCustom(plan, "CURRENCY_DISPLAY_UPDATE", nil, 1)
        local out = {}
        for _, row in ipairs(ns.Pages.Custom(groups, plan, viewer, false)[1].rows) do
            out[#out + 1] = row.label .. "=" .. tostring(row.value)
        end
        return table.concat(out, "|")
    end
    open[outer], open[inner], before = true, true, #calls
    local rest = "|Überreste=1|Coins=0|Secret amount=—|Single="
    local text = Report()
    assert(text == "All currencies=|Expansion=|Season=|Crests=8" .. rest .. "8", "All currencies on a custom tab: " .. text)
    current.quantity = 12
    text = Report()
    assert(text == "All currencies=|Expansion=|Season=|Crests=12" .. rest .. "12", "a gained currency: " .. text)
    assert(#calls == before, "the custom report opened or closed a category of Blizzard's list")
    api.GetCurrencyListSize = function() return 0 end
    text = Report()
    assert(text == "All currencies=|No data available=|Single=12", "an empty currency list: " .. text)

    ready, module.config.currencyView, module.tab = false, 2, "currency"
    currency.Reload(state)
    local late = assert(PendingTimer(), "a refreshed request has no timer")
    local paintsBeforeCancel = paints
    currency.Detach(module)
    assert(module.currencies == nil, "the currency tab retained a detached state")
    module.tab = "reputation"
    now = late.deadline
    late.callback(module) -- A callback already queued at close or tab change is stale.
    assert(not late.pending and paints == paintsBeforeCancel, "a cancelled currency request repainted its closed tab")

    module.tab = "currency"
    for _ = 1, 5 do
        currency.Paint(module, false)
        currency.Detach(module)
    end
    currency.Paint(module, false)
    local reopened = assert(PendingTimer())
    assert(TimerHandles() == 1, "reopening currency retained another timeout")
    ready = true
    assert(currency.Invalidate(module.currencies, accountEvent))
    currency.Paint(module, false)
    local responsePaints = paints
    FireAt(reopened.deadline)
    assert(not PendingTimer() and paints == responsePaints, "the response left a duplicate timeout paint")
end

Client(false)
Client(true)
print("character currency contract passed on Retail and Forever")
