-- A Suite setting's undo step reads as core names its steps: "<page>, <setting>: <new value>", the value as its row shows
-- it (On/Off, the choice text, the number) and a color without one. On a host without the builder (7.0) the step keeps the
-- setting's name.
-- usage: lua suite_history_step_label_contract.lua <root> <Mainline|Forever> <host>
local root, mode = assert(arg[1]):gsub("\\", "/"), arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
arg[4] = mode
local M, P = F.M, F.P
local ID = "chat"
local catalog = P.catalog[ID]
-- A look's own key and its visual keys write the look with them (P.SetMany, its own step label): the cases are other settings.
local function Pick(test)
    local found
    for _, rule in pairs(catalog.rules) do
        local key = type(rule) == "table" and rule.key
        local look = catalog.look
        local owned = look and (P.LookKeyOf(look, key) == key or look.visualKeys and look.visualKeys[key])
        if key and not owned and P.RuleEnabled(ID, rule) and test(rule) and (not found or key < found.key) then
            found = rule
        end
    end
    return found
end
local switch = assert(Pick(function(rule) return type(rule.default) == "boolean" and not rule.choices end), "no chat switch")
local choice = assert(Pick(function(rule) return rule.choices and type(rule.default) == "number" and #rule.choices > 1 end),
    "no chat choice")
local number = assert(Pick(function(rule) return type(rule.default) == "number" and not rule.choices and rule.min and rule.max end),
    "no chat number")
local color = assert(Pick(function(rule) return rule.color end), "no chat color")
assert(M.SyncExternalHistoryState(), "no undo baseline")
P.S.Config(ID).enabled = true
local builder = M.HistoryStepLabel ~= nil
local page = P.Tr(catalog.title)
local function Step(rule, value, shown)
    local previous = P.RuleValueText(ID, rule, P.Get(ID, rule.key))
    local before = #M.historyUndo
    assert(P.Set(ID, rule.key, value), "the write of " .. rule.key .. " was refused")
    assert(#M.historyUndo == before + 1, rule.key .. " made no undo step")
    local label = M.historyUndo[#M.historyUndo].label
    assert(type(label) == "string", rule.key .. ": the step holds no text label")
    local want = not builder and rule.label or page .. ", " .. P.Tr(rule.label) .. (shown and ": " .. shown or "")
    if builder and shown and previous and M.GetHistoryState().undoChange then
        local state = M.GetHistoryState()
        local pair = previous .. " -> " .. shown
        assert(state.undoChange:find(pair, 1, true), state.undoChange .. " missing " .. pair)
    end
    assert(label == want, ("%s: the step reads \"%s\", not \"%s\""):format(rule.key, label, want))
end
local on = P.Get(ID, switch.key) ~= true
Step(switch, on, P.Tr(on and "On" or "Off"))
local current = P.Get(ID, choice.key)
local other = current == 1 and 2 or 1
Step(choice, other, P.Tr(choice.choices[other]))
local value = P.Get(ID, number.key) == number.max and number.min or number.max
Step(number, value, tostring(value))
Step(color, P.Get(ID, color.key) == "102030" and "304050" or "102030", nil)
print(("suite history step labels: ok (%s, %s)"):format(arg[2] or "Mainline", builder and "step labels" or "setting names"))
