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
local timer, due, deadline, suspended

local function Begin()
    local categories = GetStatisticsCategoryList()
    local keys = {}
    if Public(categories) and type(categories) == "table" then
        for index, category in pairs(categories) do
            if Number(index) and Number(category) then keys[#keys + 1] = index end
        end
        table.sort(keys)
    end
    local job = { categories = categories, keys = keys, nextCategory = 1, index = 1, count = 0,
        groups = {}, progress = {}, reloadNames = reloadNames }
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
    local name = same and not job.reloadNames and prior.label or String(select(2, GetAchievementInfo(id)))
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

local function Advance(job)
    for step = 1, STEPS do
        if job.index <= job.count then
            ReadRow(job)
        else
            FinishCategory(job)
            local key = job.keys[job.nextCategory]
            if not key then
                job.done = true
                return
            end
            job.nextCategory = job.nextCategory + 1
            local category = job.categories[key]
            local title = String(GetCategoryInfo(category))
            local previous = cached and cached[#job.groups + 1]
            job.previous = previous and previous.category == category and previous.title == title and previous
            job.category, job.title, job.rows = category, title, {}
            job.changed, job.reflow = nil, nil
            job.index, job.count = 1, title and Number(GetCategoryNumAchievements(category)) or 0
        end
    end
end

-- Show the first complete line of cards while the cold read continues.
-- Never publish a partial group, replace a warm report or filter incomplete data.
local function ShowFirstCards(observer, job, progress)
    local columns = observer.view.report.columns
    if progress.index <= columns then return end
    local search = observer.view.tabSearch
    if search and search.query and search.query ~= "" then return end
    local first = {}
    for i = 1, columns do first[i] = job.groups[i] end
    first[columns + 1] = { title = RETRIEVING_DATA, rows = {} }
    progress.first = first
    observer:StatisticsReady()
end

local function Prepared(job)
    local ready = true
    for observer in pairs(viewers) do
        if observer.tab == "statistics" then
            local progress = job.progress[observer] or {}
            job.progress[observer] = progress
            if job.done or not progress.index or progress.index <= #job.groups then
                if not NS.GroupLayout.PrepareStatistics(observer.view, job.groups, progress, MEASURES) then ready = false end
                if not cached and not progress.first and not job.done then ShowFirstCards(observer, job, progress) end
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
        stale, reloadNames = true, reloadNames or scan.reloadNames
        scan = nil
    end
    suspended, deadline = nil, nil
    if cached then stale, reloadNames = true, true end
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
    cached, stale, reloadNames = nil, nil, nil
end

local function Suspend()
    Stop()
    -- No criteria, timer or OnUpdate callbacks in combat. The last complete
    -- report can still be displayed. Only a visible reader needs a wake-up.
    stale, reloadNames = true, true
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
    scan = Begin()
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
        if changed or state == "waiting" then
            viewers[observer] = cached and "ready" or "empty"
            observer:StatisticsReady()
        end
    end
end

function Update()
    if not Visible() then return Stop() end
    if NS.Host.InCombat() then return Suspend() end
    local job = scan
    if not job.done then Advance(job) end
    if Prepared(job) and job.done then Complete(job) end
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
    if scan then return end
    if not next(viewers) or not timer and not Visible() then return Stop() end
    Schedule()
end

local function NeedLayout(observer)
    if not cached or not observer or observer.tab ~= "statistics" then return false end
    if NS.GroupLayout.StatisticsReady(observer.view, cached) then return false end
    viewers[observer] = "waiting"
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

-- Keep the visible list scrollable while its new text metrics are measured.
function Statistics.Reflow(view)
    for observer in pairs(viewers) do
        if observer.view == view then return (not cached and scan ~= nil) or NeedLayout(observer) end
    end
end

function Statistics.Read(groups, observer)
    if observer then
        local previous = viewers[observer]
        viewers[observer] = "ready"
        if previous == "empty" and not cached then return nil end
    end
    if not scan and not timer and not suspended and (stale or not cached) then
        if not watcher then
            watcher = CreateFrame("Frame")
            watcher:SetScript("OnEvent", OnEvent)
        end
        Start()
        -- A direct read without a window can resolve a small report inline.
        if not observer and scan then
            Advance(scan)
            if scan.done then Complete(scan) end
        end
    end
    if NeedLayout(observer) then return nil, true end
    local progress = observer and scan and scan.progress[observer]
    local search = observer and observer.view and observer.view.tabSearch
    local report = cached or progress and (not search or not search.query or search.query == "") and progress.first
    if not report then return nil, scan ~= nil or timer ~= nil or stale end
    for i = 1, #report do groups[i] = report[i] end
    for i = #groups, #report + 1, -1 do groups[i] = nil end
    return groups
end
