-- A Suite write marks its settings as edited by the player (moduleState.<module>.edited, read by the editors' "changed"
-- marks and by the profile repairs, which leave edited settings alone). The mark is part of the write's undo step: Undo
-- takes it back with the value, Redo brings both again.
-- usage: lua suite_history_edited_marker_contract.lua <root> <Mainline|Forever> <host>
local root, mode = assert(arg[1]):gsub("\\", "/"), arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
arg[4] = mode
local M, P = F.M, F.P
local ID = "chat"
local catalog = P.catalog[ID]
local switch
for _, rule in pairs(catalog.rules) do
    local key = type(rule) == "table" and rule.key
    local look = catalog.look
    local owned = look and (P.LookKeyOf(look, key) == key or look.visualKeys and look.visualKeys[key])
    if key and not owned and type(rule.default) == "boolean" and not rule.choices and P.RuleEnabled(ID, rule)
        and not P.Edited(ID, key) and (not switch or key < switch.key) then
        switch = rule
    end
end
assert(switch, "no unedited chat switch")
local number
for _, rule in pairs(catalog.rules) do
    if type(rule) == "table" and type(rule.default) == "number" and not rule.choices and rule.min and rule.max
        and rule.key ~= switch.key and P.RuleEnabled(ID, rule) and not P.Edited(ID, rule.key)
        and not (catalog.look and catalog.look.visualKeys and catalog.look.visualKeys[rule.key])
        and (not number or rule.key < number.key) then
        number = rule
    end
end
assert(number, "no unedited chat number")
assert(M.SyncExternalHistoryState(), "no undo baseline")
P.S.Config(ID).enabled = true
local function Check(ok, message) if not ok then error((arg[2] or "Mainline") .. ": " .. message, 2) end end
local function Marked(want, what)
    Check(P.Edited(ID, switch.key) == want and P.Edited(ID, number.key) == want,
        what .. ": the edited marks read " .. tostring(P.Edited(ID, switch.key)) .. "/" .. tostring(P.Edited(ID, number.key)))
end
-- One setting (P.Set) and two in one write (P.SetMany), each its own step.
local was = P.Get(ID, switch.key)
assert(P.Set(ID, switch.key, not was), "the switch write was refused")
local value = P.Get(ID, number.key) == number.max and number.min or number.max
assert(P.SetMany(ID, { [number.key] = value }), "the number write was refused")
Marked(true, "after the writes")
Check(M.Undo() and M.Undo(), "Undo refused")
Check(P.Get(ID, switch.key) == was, "Undo did not give the switch back")
Marked(false, "after Undo")
Check(M.Redo() and M.Redo(), "Redo refused")
Check(P.Get(ID, switch.key) == not was and P.Get(ID, number.key) == value, "Redo did not write the values again")
Marked(true, "after Redo")
-- A nested write can happen while applying an external batch. A failed
-- confirmation restores its bundle. No intermediate values may reach Undo.
do
    -- MSUF's core owns the history; its menu only republishes the functions.
    local S, H = P.S, F.env.MSUF_NS.History
    local sync = H.SyncExternalHistoryState
    local seconds, alpha = P.Get(ID, "idleSeconds"), P.Get(ID, "idleAlpha")
    local nextSeconds, nextAlpha = seconds == 0 and 5 or 0, alpha == 20 and 21 or 20
    local calls = 0
    H.SyncExternalHistoryState = function(...)
        calls = calls + 1
        return sync(...)
    end
    assert(not S.SetMany(ID, { unknownOption = true }))
    Check(calls == 0, "an invalid write synchronized the entire profile")
    assert(S.SetMany(ID, { idleSeconds = seconds }))
    Check(calls == 0, "an unchanged write synchronized the entire profile")
    assert(not S.SetMany(ID, { idleSeconds = nextSeconds }, function()
        assert(S.Set(ID, "idleAlpha", nextAlpha))
        return false
    end))
    H.SyncExternalHistoryState = sync
    Check(calls == 2, "nested settings advanced the undo cursor")
    Check(P.Get(ID, "idleSeconds") == seconds and P.Get(ID, "idleAlpha") == alpha, "batch rollback")
    assert(P.Set(ID, "fontSize", P.Get(ID, "fontSize") == 24 and 20 or 24))
    assert(M.Undo())
    Check(P.Get(ID, "idleSeconds") == seconds and P.Get(ID, "idleAlpha") == alpha, "Undo resurrected refused settings")
end
print(("suite history edited marks: ok (%s)"):format(arg[2] or "Mainline"))
