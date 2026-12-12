local _, P = ...
local NS, S, Plan = P.NS, P.Suite, P.PlanningTools
local W = Plan.Window

local function GoalLevel(id, name, existing)
    local entries = Plan.Bucket("goals")
    local baseline = entries and entries[tostring(id)]
    local level = baseline and baseline.level
    W.Edit("Dungeon target", "Target keystone level (2–99)", existing and tostring(existing) or "10", 2, function(text)
        return Plan.History.SaveGoal(id, name, tonumber(text))
    end, function()
        local current = (Plan.Bucket("goals") or {})[tostring(id)]
        return current == baseline and (not current or current.level == level)
    end)
end

function W.AddGoal(_, _, window)
    if NS.Client.isForever then return end
    local maps = C_ChallengeMode.GetMapTable()
    if not S.Public(maps) or type(maps) ~= "table" then return end
    local profile = NS.DB
    S.ContextMenu(window.actions[1], function(_, root)
        root:CreateTitle(S.Text("Choose dungeon"))
        for i = 1, math.min(#maps, 64) do
            local id = maps[i]
            if S.Finite(id) then
                local name = S.PublicText(C_ChallengeMode.GetMapUIInfo(id))
                if name then root:CreateButton(name, function()
                    if Plan.CanEdit() and NS.DB == profile then GoalLevel(id, name) end
                end) end
            end
        end
    end)
end

function W.GoalActions()
    return { W.Action("Add dungeon", W.AddGoal, false, "primary"), W.Action("Edit target", function(_, row)
        GoalLevel(tonumber(row.key), row.label, row.goal.level)
    end, true), W.Action("Delete target", function(_, row) W.Remove("goals", row) end, true, "danger") }
end
