local root = assert(arg[1])
arg[2] = nil -- The preview fixture owns its optional host argument.
local file = assert(io.open(root .. "/tools/tests/suite_nameplates_preview_layout_contract.lua", "rb"))
local source = file:read("*a")
file:close()
local marker = "local body, section = ui.body, ui.body.parent"
local at = assert(source:find(marker, 1, true))
local probe = [=[
do
    P.ElementList.BuildRest(ui.elementPanel)
    ui:LayoutElements()
    local level
    for _, row in ipairs(ui.elementPanel.rows) do
        if row.def.key == "level" then level = row.switch end
    end
    assert(level, "the level part has no live switch")
    local help = assert(level.tooltipText, "the level switch has no tooltip")
    local hint = type(help) == "function" and help(level) or help
    assert(hint:find("on your nameplates", 1, true) and hint:find("settings are kept", 1, true),
        "the level switch does not explain that it changes live nameplates and keeps its settings")
    local rules = P.catalog.nameplates.rules
    local previousRule, previousValue = rules.enemyLevelEnabled, values.enemyLevelEnabled
    rules.enemyLevelEnabled = { key = "enemyLevelEnabled", default = true, label = "Show level" }
    values.enemyLevelEnabled = true
    ui:Paint()
    assert(level:IsShown(), "the level switch is hidden")
    local base = writes
    level.scripts.OnClick(level, "LeftButton")
    assert(values.enemyLevelEnabled == false and writes == base + 1,
        "the visible level switch did not disable the enemy plate level")
    level.scripts.OnClick(level, "LeftButton")
    assert(values.enemyLevelEnabled == true and writes == base + 2,
        "the visible level switch did not restore the enemy plate level")
    rules.enemyLevelEnabled, values.enemyLevelEnabled = previousRule, previousValue
    ui:Paint()
    print("level switch:", hint, "live disable and restore passed")
    -- The complete preview matrix is independently registered by run_suite_tests.py.
    return
end
]=]
assert(loadstring(source:sub(1, at - 1) .. probe .. source:sub(at), "@nameplate-level-help-probe"))()
