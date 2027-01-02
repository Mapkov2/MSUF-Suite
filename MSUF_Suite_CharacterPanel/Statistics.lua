local _, NS = ...
local Number, String, Public = NS.Number, NS.String, NS.Public
local Forever = NS.Host.Client.isForever

local Statistics = {}
NS.Statistics = Statistics

-- At most two native reads per step, including within a single large category.
-- Measure finished groups alongside the reads, before they reach the scroll list.
local STEPS, MEASURES = 16, 32
local QUIET, MAX_WAIT = .35, 5
local WEAK = { __mode = "k" }
local viewers = setmetatable({}, WEAK)
local cached, watcher, scan, stale, reloadNames
local nameCache, nameLocale
local timer, due, deadline, suspended

local function Begin(previousScan)
    local categories = GetStatisticsCategoryList()
    local keys = {}
    if Public(categories) and type(categories) == "table" then
        for index, category in pairs(categories) do
            if Number(index) and Number(category) then keys[#keys + 1] = index end
        end
        table.sort(keys)
    end
    local locale = type(GetLocale) == "function" and String(GetLocale()) or false
    if locale ~= nameLocale then reloadNames = true end
    if reloadNames or not nameCache then
        nameCache, nameLocale = {}, locale
    end
    local progress = {}
    if previousScan then
        for observer, state in pairs(previousScan.progress) do
            if state.published then
                progress[observer] = { published = state.published, publishedCount = state.publishedCount }
            end
        end
    end
    local job = { categories = categories, keys = keys, nextCategory = 1, index = 1, count = 0,
        groups = {}, progress = progress, reloadNames = reloadNames,
        previousGroups = cached or (previousScan and previousScan.groups) }
    stale, reloadNames = nil, nil
    return job
end

local function ReadRow(job)
    local quantity, skip, id = GetStatistic(job.category, job.index)
    job.index = job.index + 1
    id = Number(id)
    if not id or not Public(skip) or skip then return end
    local rows = job.rows
    local index = #rows + 1
    local prior = job.previous and job.previous.rows[index]
    local same = prior and prior.statistic == id
    local name = not job.reloadNames and (same and prior.label or nameCache[id])
    if not name then
        name = String(select(2, GetAchievementInfo(id)))
        if name then nameCache[id] = name end
    end
    if not name then return end
    local text = String(quantity)
    local value = Number(quantity) or (text and Number(tonumber(text)))
    if not value then
        -- Retail's own list prints texts such as sums of money and names. WoW Forever's shows numbers only.
        value = text and text ~= "--" and not Forever and text or "—"
    elseif value <= 0 then
        value = "—"
    end
    if same and prior.label == name and prior.value == value then
        rows[index] = prior
    else
        rows[index] = { label = name, value = value, statistic = id }
        job.changed = true
        if not same or prior.label ~= name or type(prior.value) == "string" or type(value) == "string" then job.reflow = true end
    end
end

-- Never mutate the report being displayed. Unchanged groups keep their
-- measured geometry, and a criteria update with identical data needs no paint.
local function FinishCategory(job)
    local rows, previous = job.rows, job.previous
    job.rows, job.previous = nil, nil
    if not rows or #rows == 0 then return end
    local groups = job.groups
    if previous and not job.changed and #rows == #previous.rows then
        groups[#groups + 1] = previous
    else
        -- Numeric values have the same fixed column. New labels, extra rows
        -- and changed texts, the empty mark included, need a fresh measure.
        local reuse = previous and not job.reflow and #rows == #previous.rows
        groups[#groups + 1] = { title = job.title, rows = rows, category = job.category,
            statisticLayouts = reuse and previous.statisticLayouts or setmetatable({}, WEAK) }
        job.different = true
    end
end

local function RowColumns()
    local columns = 1
    for observer in pairs(viewers) do
        if observer.tab == "statistics" and observer.view and observer.view.report then
            local count = observer.view.report.columns or 1
            if count > columns then columns = count end
        end
    end
    return columns
end

local function Demand(job)
    if job.needAll then return true, 0 end
    local needHeight = job.targetHeight or 0
    for observer in pairs(viewers) do
        if observer.tab ~= "statistics" then
            job.needAll = true
            return true, 0
        end
        local view = observer.view
        local search = view and view.tabSearch
        if search and search.query and search.query ~= "" then
            job.needAll = true
            return true, 0
        end
        local list = view and view.report
        if list then
            local offset = list.offset
            if not offset and list.scroll then
                offset = Number(list.scroll:GetVerticalScroll())
            end
            local extent = (offset or 0) + (list.height or 0)
            if extent > needHeight then needHeight = extent end
        end
    end
    return false, needHeight
end

local function Satisfied(job, needHeight)
    local count = #job.groups
    if count < (job.minGroups or 0) then return false end
    for observer in pairs(viewers) do
        if observer.tab == "statistics" then
            local view = observer.view
            local list = view and view.report
            local columns = list and list.columns or 1
            if count < columns or count % columns ~= 0 then return false end
            if NS.GroupLayout.StatisticsHeight(view, job.groups, count) < needHeight then return false end
        end
    end
    return true
end

local function Advance(job, columns)
    for step = 1, STEPS do
        if job.index <= job.count then
            ReadRow(job)
        else
            local before = #job.groups
            FinishCategory(job)
            local key = job.keys[job.nextCategory]
            if not key then
                job.done = true
                return
            end
            if #job.groups > before and not job.needAll and #job.groups % columns == 0 then
                job.waitingMeasure = true
                return
            end
            job.nextCategory = job.nextCategory + 1
            local category = job.categories[key]
            local title = String(GetCategoryInfo(category))
            local priorList = job.previousGroups or cached
            local previous = priorList and priorList[#job.groups + 1]
            job.previous = previous and previous.category == category and previous.title == title and previous
            job.category, job.title, job.rows = category, title, {}
            job.changed, job.reflow = nil, nil
            job.index, job.count = 1, title and Number(GetCategoryNumAchievements(category)) or 0
        end
    end
end

-- Publish complete visible categories and pause until scroll or full search
-- demands the rest. Never publish a partial group or filter incomplete data.
local function Pause(job)
    job.paused = true
    watcher:SetScript("OnUpdate", nil)
    local count = #job.groups
    for observer, state in pairs(viewers) do
        local progress = job.progress[observer]
        if progress and observer.tab == "statistics" then
            -- Prepared measured these groups. Advance only appends, so the count
            -- freezes the visible prefix without copying it on every scroll.
            progress.published = job.groups
            if job.different or state == "waiting" or progress.publishedCount ~= count then
                progress.publishedCount = count
                viewers[observer] = "ready"
                observer:StatisticsReady()
            end
        end
    end
end

local function Prepared(job)
    local ready = true
    for observer in pairs(viewers) do
        if observer.tab == "statistics" then
            local progress = job.progress[observer] or {}
            job.progress[observer] = progress
            if job.done or job.waitingMeasure or not progress.index or progress.index <= #job.groups then
                if not NS.GroupLayout.PrepareStatistics(observer.view, job.groups, progress, MEASURES) then ready = false end
            end
        end
    end
    return ready
end

local function Visible()
    for observer in pairs(viewers) do
        if not observer:StatisticsVisible() then viewers[observer] = nil end
    end
    return next(viewers) ~= nil
end

local function Stop()
    if timer then
        timer:Cancel()
        timer = nil
    end
    if scan then
        stale = true
        scan = nil
    end
    suspended, deadline = nil, nil
    if cached then stale = true end
    watcher:SetScript("OnUpdate", nil)
    watcher:UnregisterAllEvents()
end

function Statistics.Detach(observer)
    if not viewers[observer] then return end
    viewers[observer] = nil
    -- A valid cache keeps only its one-shot invalidation while hidden.
    if not next(viewers) and (scan or stale or timer or not cached) then Stop() end
end

function Statistics.Drop(observer)
    if observer then
        Statistics.Detach(observer)
        if next(viewers) then return end
    end
    if watcher then Stop() end
    for viewer in pairs(viewers) do viewers[viewer] = nil end
    cached, stale, reloadNames, nameCache, nameLocale = nil, nil, nil, nil, nil
end

local function Suspend()
    Stop()
    -- No criteria, timer or OnUpdate callbacks in combat. The last complete
    -- report can still be displayed. Only a visible reader needs a wake-up.
    stale = true
    -- A custom home tab reads its report before the window is shown.
    -- Check visibility on wake, not during that first read.
    if next(viewers) then
        suspended = true
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
end

local function Watch()
    watcher:RegisterEvent("CRITERIA_UPDATE")
    watcher:RegisterEvent("RECEIVED_ACHIEVEMENT_LIST")
    watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
end

local Update
local function Start(event)
    if NS.Host.InCombat(event) then return Suspend() end
    Watch()
    scan = Begin(scan)
    watcher:SetScript("OnUpdate", Update)
end

local function Refresh()
    timer = nil
    if not Visible() then return Stop() end
    local delay = due - GetTime()
    if delay > 0 then
        timer = C_Timer.NewTimer(delay, Refresh)
    else
        deadline = nil
        Start()
    end
end

-- Slide the deadline for a burst without allocating a timer on every event.
-- A continuous stream still gets one refresh after MAX_WAIT.
local function Schedule()
    local now = GetTime()
    deadline = deadline or now + MAX_WAIT
    due = math.min(deadline, now + QUIET)
    if not timer then timer = C_Timer.NewTimer(QUIET, Refresh) end
end

local function Complete(job)
    scan = nil
    watcher:SetScript("OnUpdate", nil)
    local changed = not cached or job.different or #cached ~= #job.groups
    if #job.groups > 0 then
        cached = job.groups
    elseif cached then
        changed = false
    end
    if stale then Schedule() end
    if not cached and not next(viewers) then Stop() end
    for observer, state in pairs(viewers) do
        if changed or state == "waiting" or job.progress[observer] and job.progress[observer].published then
            viewers[observer] = cached and "ready" or "empty"
            observer:StatisticsReady()
        end
    end
end

function Update()
    if not Visible() then return Stop() end
    if NS.Host.InCombat() then return Suspend() end
    local job = scan
    local needAll, needHeight = Demand(job)
    if not job.done and (needAll or not job.waitingMeasure) then
        Advance(job, RowColumns())
    end
    local ready = Prepared(job)
    if job.done then
        if ready then Complete(job) end
        return
    end
    if ready and not needAll and job.waitingMeasure then
        if Satisfied(job, needHeight) then
            Pause(job)
            if stale and scan == job and job.paused then Schedule() end
        else
            job.waitingMeasure = nil
        end
    end
end

local function OnEvent(_, event)
    if event == "PLAYER_REGEN_DISABLED" then return Suspend() end
    if event == "PLAYER_REGEN_ENABLED" then
        if not suspended then return end
        suspended = nil
        watcher:UnregisterEvent(event)
        if Visible() then Start(event) end
        return
    end
    stale = true
    if event == "RECEIVED_ACHIEVEMENT_LIST" then reloadNames = true end
    if scan and not scan.paused then return end
    if not next(viewers) or not timer and not Visible() then return Stop() end
    Schedule()
end

local function NeedLayout(observer)
    if not observer or observer.tab ~= "statistics" then return false end
    local groups = scan and scan.paused and scan.groups or cached
    if not groups then return false end
    if NS.GroupLayout.StatisticsReady(observer.view, groups) then return false end
    viewers[observer] = "waiting"
    if scan and scan.paused then
        if NS.Host.InCombat() then
            Suspend()
        else
            scan.paused = nil
            watcher:SetScript("OnUpdate", Update)
        end
        return true
    end
    if not scan and not timer and not suspended then
        if NS.Host.InCombat() then
            Suspend()
        else
            scan = { groups = cached, done = true, progress = {} }
            watcher:SetScript("OnUpdate", Update)
        end
    end
    return true
end

function Statistics.RequestMore(view, targetHeight)
    if not scan or not scan.paused or NS.Host.InCombat() then return end
    local matched
    for observer in pairs(viewers) do
        if observer.view == view and observer.tab == "statistics" then
            matched = observer
            break
        end
    end
    if not matched then return end
    local list = view.report
    local columns = list and list.columns or 1
    scan.minGroups = math.max(scan.minGroups or 0, #scan.groups + columns)
    if targetHeight and targetHeight > (scan.targetHeight or 0) then
        scan.targetHeight = targetHeight
    end
    scan.paused, scan.waitingMeasure = nil, nil
    watcher:SetScript("OnUpdate", Update)
end

function Statistics.RequestAll()
    if not scan or scan.done then return false end
    if NS.Host.InCombat() then return not cached end
    scan.needAll = true
    if scan.paused then
        scan.paused, scan.waitingMeasure = nil, nil
        watcher:SetScript("OnUpdate", Update)
    end
    return true
end

-- Keep the visible list scrollable while its new text metrics are measured.
function Statistics.Reflow(view)
    for observer in pairs(viewers) do
        if observer.view == view then
            return (not cached and scan ~= nil and not scan.paused) or NeedLayout(observer)
        end
    end
end

-- A read-only tail shared by partial reports. It has no rows to measure.
local moreStatistics

function Statistics.Read(groups, observer)
    if observer then
        local previous = viewers[observer]
        viewers[observer] = "ready"
        if previous == "empty" and not cached then return nil end
    end
    local wantAll = not observer or observer.tab ~= "statistics"
    local search = observer and observer.view and observer.view.tabSearch
    local emptySearch = not search or not search.query or search.query == ""
    if not emptySearch then wantAll = true end
    if wantAll and scan then Statistics.RequestAll() end
    if not scan and not timer and not suspended and (stale or not cached) then
        if not watcher then
            watcher = CreateFrame("Frame")
            watcher:SetScript("OnEvent", OnEvent)
        end
        Start()
        if scan and wantAll then scan.needAll = true end
        -- A direct read without a window can resolve a small report inline.
        if not observer and scan then
            Advance(scan, 1)
            if scan.done then Complete(scan) end
        end
    end
    if NeedLayout(observer) then return nil, true end
    local progress = observer and scan and scan.progress[observer]
    local partial = not wantAll and progress and progress.published
    local report = (scan and scan.paused and partial) or cached or partial
    if not report then return nil, scan ~= nil or timer ~= nil or stale end
    local count = report == partial and progress.publishedCount or #report
    for i = 1, count do groups[i] = report[i] end
    if report == partial then
        moreStatistics = moreStatistics or { title = RETRIEVING_DATA, rows = {}, statisticsMore = true }
        count = count + 1
        groups[count] = moreStatistics
    end
    for i = #groups, count + 1, -1 do groups[i] = nil end
    return groups
end
