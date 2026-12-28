local _, P = ...
local S, Plan = P.Suite, P.PlanningTools
local History = {}
Plan.History = History

local function AttemptLimit()
    return math.min(Plan.LIMIT.attempts, math.max(20, Plan.owner.config.keepAttempts or 100))
end

function History.Attempt(encounterID, name, difficulty, success, elapsed, progress)
    if not Plan.Active() or not Plan.owner.config.raidHistory then return end
    if not S.Finite(encounterID) or not S.Finite(difficulty) or not S.Finite(success)
        or (success ~= 0 and success ~= 1) then return end
    local now, data = Plan.Now(), Plan.Character()
    if not now or not data then return end
    local list = Plan.Table(data, "attempts")
    data.attemptSerial = (S.Finite(data.attemptSerial) and data.attemptSerial or 0) + 1
    local entry = { id = data.attemptSerial, encounterID = encounterID, difficulty = difficulty, success = success,
        name = Plan.Text(name, 120) or S.Text("Raid encounter"), at = now }
    if S.Finite(elapsed) and elapsed >= 0 then entry.duration = elapsed end
    if type(progress) == "table" and S.Finite(progress.remaining) and progress.remaining >= 0 and progress.remaining <= 100 then
        entry.remaining = progress.remaining
    end
    table.insert(list, 1, entry)
    local limit = AttemptLimit()
    while #list > limit do table.remove(list) end
    Plan.Changed()
end

function History.Attempts(query, today)
    local rows, entries = {}, Plan.Bucket("attempts") or {}
    local day = date("%Y-%m-%d", Plan.Now() or 0)
    -- Limit the newest entries before filtering without deleting older character data.
    local limit = AttemptLimit()
    for i, entry in ipairs(entries) do
        if i > limit then break end
        if type(entry) == "table" and S.Finite(entry.at) and Plan.Text(entry.name, 120)
            and (not today or date("%Y-%m-%d", entry.at) == day) and Plan.Match(query, entry.name, Plan.Date(entry.at)) then
            rows[#rows + 1] = { key = tostring(entry.id), label = entry.name, attempt = entry,
                detail = S.Text("%s  |  %s  |  %s"):format(Plan.Date(entry.at),
                    S.Text(entry.success == 1 and "Kill" or "Wipe"), S.Finite(entry.duration) and S.ClockText(entry.duration) or "--") }
        end
    end
    return rows
end

-- The timed best is the game's season best for the dungeon (Retail only).
function History.Goals(query)
    local goals, rows = Plan.Bucket("goals") or {}, {}
    for key, goal in pairs(goals) do
        if type(goal) == "table" and Plan.Text(goal.name, 120) and S.Finite(goal.level) and Plan.Match(query, goal.name) then
            local level
            if not P.NS.Client.isForever then
                local timed = C_MythicPlus.GetSeasonBestForMap(tonumber(key))
                if S.Public(timed) and type(timed) == "table" and S.Finite(timed.level) then level = timed.level end
            end
            rows[#rows + 1] = { key = key, label = goal.name, goal = goal,
                detail = S.Text("Timed best: %s  |  Target: +%d"):format(level and "+" .. level or "--", goal.level),
                checked = level ~= nil and level >= goal.level }
        end
    end
    table.sort(rows, Plan.SortNames)
    return rows
end

function History.SaveGoal(mapID, name, level)
    if not Plan.CanEdit() or not S.Finite(mapID) or mapID <= 0 or not S.Finite(level)
        or level < 2 or level > 99 or level % 1 ~= 0 then return false end
    name = Plan.Name(name)
    local goals = Plan.Bucket("goals")
    if not name or not goals then return false end
    local key = tostring(mapID)
    if not goals[key] and Plan.Count(goals) >= Plan.LIMIT.goals then return false end
    goals[key] = { name = name, level = level }
    Plan.Changed()
    return true
end
