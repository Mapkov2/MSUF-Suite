local _, Private = ...
local S = Private.Suite
-- Splits a quest objective line such as "Wolf: 1/3" into its label and
-- counter. Shared: the HUD's objective tracker and quest progress
-- (MSUF_Suite_HUD) and Quality of Life's merchant quest needs read it.
local Finite = S.Finite

local function ValidCount(current, required)
    return Finite(current) and current >= 0 and current % 1 == 0
        and Finite(required) and required > 0 and required % 1 == 0
end

-- The label and "current/required" text, or nil; counts are not checked.
local function Split(text, current, required)
    local count = tostring(current) .. "/" .. tostring(required)
    local pattern = count:gsub("(%p)", "%%%1")
    local label = text:match("^(.-):%s*" .. pattern .. "%s*$")
        or text:match("^(.-)：%s*" .. pattern .. "%s*$")
        or text:match("^(.-)%s*%(" .. pattern .. "%)%s*$")
        or text:match("^(.-)%s+" .. pattern .. "%s*$")
        or text:match("^" .. pattern .. "%s+(.+)$")
    label = label and label:match("^%s*(.-)%s*$")
    if label and label ~= "" then return label, count end
end

S.ValidQuestObjectiveCount, S.SplitQuestObjective = ValidCount, Split
function S.QuestObjectiveLabel(text, current, required)
    if ValidCount(current, required) then return Split(text, current, required) end
end
