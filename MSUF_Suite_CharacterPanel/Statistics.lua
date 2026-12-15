local _, NS = ...
local Number, String, Public = NS.Number, NS.String, NS.Public

local Statistics = {}
NS.Statistics = Statistics

-- A category and a statistic each cost at most two native API calls. Large
-- Retail categories must yield inside the category as well as between them.
local STEPS_PER_FRAME = 16
local cached, scan, watcher, stale
local finishedEmpty = setmetatable({}, { __mode = "k" })

local function StopWork()
    if watcher then
        watcher:SetScript("OnUpdate", nil)
        watcher:UnregisterAllEvents()
    end
    scan = nil
end

function Statistics.Drop(observer)
    if observer and scan then
        scan.waiting[observer] = nil
        if next(scan.waiting) then return end
    end
    StopWork()
    cached = nil
    for observer in pairs(finishedEmpty) do finishedEmpty[observer] = nil end
end

local function WatchCriteria()
    watcher:RegisterEvent("CRITERIA_UPDATE")
    watcher:RegisterEvent("RECEIVED_ACHIEVEMENT_LIST")
end

local function Begin(job)
    job.groups = {}
    job.buffer = job.Buffer(job.groups)
    local categories = GetStatisticsCategoryList()
    local keys = job.buffer.keys
    if Public(categories) and type(categories) == "table" then
        for index, category in pairs(categories) do
            if Number(index) and Number(category) then keys[#keys + 1] = index end
        end
        table.sort(keys)
    end
    job.categories, job.nextCategory, job.index, job.count = categories, 1, 1, 0
    stale = nil
end

local function ReadRow(job)
    local quantity, skip, statistic = GetStatistic(job.category, job.index)
    job.index = job.index + 1
    statistic = Number(statistic)
    if not statistic or not Public(skip) or skip then return end
    local name = String(select(2, GetAchievementInfo(statistic)))
    if not name then return end
    job.group = job.group or job.Group(job.buffer, job.title)
    local value = String(quantity)
    local amount = Number(quantity) or (value and Number(tonumber(value)))
    job.Row(job.group, name, amount and amount > 0 and amount)
end

local function Advance(job)
    if not job.buffer then Begin(job) end
    for step = 1, STEPS_PER_FRAME do
        if job.index <= job.count then
            ReadRow(job)
        else
            local key = job.buffer.keys[job.nextCategory]
            if not key then return true end
            job.nextCategory = job.nextCategory + 1
            job.category, job.group = job.categories[key], nil
            job.title = String(GetCategoryInfo(job.category))
            job.count = Number(GetCategoryNumAchievements(job.category)) or 0
            job.index = job.title and 1 or job.count + 1
        end
    end
end

local function Complete(job)
    StopWork()
    if job.buffer.count > 0 then cached = job.Finish(job.buffer, job.groups) end
    if cached then WatchCriteria() end
end

local function Update()
    local job = scan
    for observer in pairs(job.waiting) do
        if not observer:StatisticsVisible() then job.waiting[observer] = nil end
    end
    if not next(job.waiting) then
        StopWork()
        stale = true -- the cancelled scan did not refresh the cache
        return
    end
    if NS.Host.InCombat() then
        watcher:SetScript("OnUpdate", nil)
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if not Advance(job) then return end
    Complete(job)
    for observer in pairs(job.waiting) do
        -- An empty result is delivered to its waiting paint once. The next
        -- independent read retries data the client may not have loaded yet.
        if not cached then finishedEmpty[observer] = true end
        observer:StatisticsReady()
    end
end

local function OnEvent(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if scan then
            watcher:UnregisterEvent("PLAYER_REGEN_ENABLED")
            watcher:SetScript("OnUpdate", Update)
        end
    elseif scan then
        -- Never restart: criteria fire constantly in raids and Mythic+.
        -- The next read after this scan starts one follow-up scan.
        stale = true
    elseif cached then
        stale = true
        watcher:UnregisterAllEvents()
    else
        Statistics.Drop()
    end
end

-- Publish only complete groups; a stale cache stays readable while its
-- replacement scans. Multiple paints and preview windows join a single scan
-- without spending another frame's budget.
function Statistics.Read(groups, Buffer, Group, Row, Finish, observer)
    if observer and finishedEmpty[observer] then
        finishedEmpty[observer] = nil
        if not cached then return nil end
    end
    if not scan and (stale or not cached) then
        if not watcher then
            watcher = CreateFrame("Frame")
            watcher:SetScript("OnEvent", OnEvent)
        end
        scan = { Buffer = Buffer, Group = Group, Row = Row, Finish = Finish, waiting = {} }
        WatchCriteria()
        if not NS.Host.InCombat() and Advance(scan) then
            Complete(scan)
        else
            watcher:SetScript("OnUpdate", Update)
        end
    end
    if scan and observer then scan.waiting[observer] = true end
    if not cached then
        if scan then return nil, true end
        return nil
    end
    for i = 1, #cached do groups[i] = cached[i] end
    for i = #groups, #cached + 1, -1 do groups[i] = nil end
    return groups
end
