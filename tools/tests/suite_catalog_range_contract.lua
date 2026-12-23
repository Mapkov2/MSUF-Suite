-- Profile values saved with the previous limits must still round-trip on both clients.
local root, flavor = assert(arg[1]), assert(arg[2])
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
if flavor == "Forever" then GameEvent = { RegisterCamelotEvents = function() end } end
MSUF_NS, SlashCmdList = {}, {}
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
local ns = {}
Support.Load(root, "MSUF_Suite", ns, "Core/Suite.lua")
assert(ns.Client.isForever == (flavor == "Forever"))
local S = ns.Suite

local function Check(id, key, default, low, high, oldLow, oldHigh, hidden)
    local rule = assert(S.catalog[id].rules[key], key)
    assert((rule.hidden == true) == (hidden == true) and rule.default == default and rule.step == 1, key)
    assert(rule.min == low and rule.max == high, key)
    for _, value in ipairs({ low, oldLow, default, oldHigh, high }) do
        assert(S.CheckProfileValue(rule, value) == value, key)
    end
    assert(S.CheckProfileValue(rule, low - 1) == low and S.CheckProfileValue(rule, high + 1) == high, key)
end

for _, prefix in ipairs({ "window", "reagentWindow", "bankWindow" }) do
    Check("bags", prefix .. "X", 0, -16384, 16384, -4096, 4096, prefix == "bankWindow" and ns.Client.isForever)
    Check("bags", prefix .. "Y", 0, -16384, 16384, -4096, 4096, prefix == "bankWindow" and ns.Client.isForever)
end
Check("objectives", "x", -35, -8000, 8000, -4000, 4000)
local defaults = { def = 44, ess = 2, ext = 22, uti = 2 }
for _, slot in ipairs({ "bar", "buf", "c1", "c2", "c3", "c4", "c5", "c6", "def", "ess", "ext", "uti" }) do
    Check("cooldownManager", slot .. "_gap", defaults[slot] or 4, 0, 100, 0, 60)
end
print("PASS catalog position and attachment ranges", flavor)
