-- Validate the actual profile checker, including copy callbacks that read nested fields.
local root = assert(arg[1])
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local hidden
function issecretvalue(value) return hidden ~= nil and rawequal(value, hidden) end
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
C_AddOns = { DoesAddOnExist = function() return false end, IsAddOnLoaded = function() return false end }
MSUF_NS, SlashCmdList = {}, {}
Minimap = { SetMaskTexture = function() end }
InCombatLockdown = function() return false end
local Suite = Support.Load(root, "MSUF_Suite", {}, "Core/Suite.lua")
local check = Suite.Suite.CheckProfileValue
local number = { default = 1, min = 1, max = 10, step = 1 }
local wrapped = setmetatable({ max = 5 }, { __proto = number, __index = number })
local clone = setmetatable({ _b = wrapped, max = 4 }, { __clone = true, __index = wrapped })
assert(check(number, -5) == 1 and check(number, 11) == 10 and check(number, 3.8) == 3)
assert(check(number, 0/0) == nil and check(number, math.huge) == nil and check(number, -math.huge) == nil)
assert(check(wrapped, 7) == 5 and check(clone, 8) == 4)
clone.max = 6
assert(check(clone, 8) == 6 and check(wrapped, 7) == 5)
local layout = Suite.SuiteCatalog.tooltipAppearance.rules.tooltipLayout
local values = { item = true, preset = "hidden", iconSize = 14, unitHealthColor = { .25, .5, .75, 1 } }
for _, pair in ipairs({ { number, 4 }, { { default = false }, true },
        { { default = "", maxLength = 100 }, "hidden" }, { layout, values } }) do
    hidden = pair[2]
    assert(check(pair[1], hidden) == nil, "secret setting accepted")
end
for key, value in pairs(values) do
    hidden = value
    local saved = check(layout, values)
    assert(saved[key] == nil, "secret nested field copied: " .. key)
    assert(saved[key == "item" and "preset" or "item"] ~= nil, "unrelated public setting lost")
end
hidden = .75
assert(check(layout, values).unitHealthColor == nil)
hidden = nil
local saved = check(layout, values)
assert(saved.item and saved.preset == "hidden" and saved.iconSize == 14)
saved.unitHealthColor[1] = 0
assert(values.unitHealthColor[1] == .25)
print("Profile values: finite numbers, live limits, secret payloads and nested copies OK")
