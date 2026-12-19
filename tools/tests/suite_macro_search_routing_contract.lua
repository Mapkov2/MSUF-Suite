-- The Macros page is gone (2026-12-19): saved search targets of it open Consumable
-- macros on Quality of Life; the planner's legacy targets still move to their page.
local root = assert(arg[1]):gsub("\\", "/")
local P = {
    M = {}, OwnedTools = {},
    catalog = {
        macroBuilder = { page = "suite_qualityOfLife", rules = { enabled = {} } },
        planningTools = { page = "suite_hud", rules = { enabled = {} } },
    },
    Meta = function(page, id, key)
        return { controlId = page .. ":" .. id .. ":" .. key }
    end,
    PlannerSectionID = function(tab) return "suite_hud_planningTools_" .. tab end,
    PlanningRuleTarget = function() return "suite_hud_planningTools_module" end,
    QoLLayerSection = function() return false end,
    Suite = { HostBridge = { RegisterSearchTargetResolver = function() end } },
}
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/ToolRouting.lua"))("MSUF_Suite_Options", P)
local SECTION = "suite_qualityOfLife_macroBuilder_macro_builder"
for _, target in ipairs({
    { prepareKind = "suiteMacroTab", prepareValue = "consumable", controlId = "tab" },
    { sectionId = "suite_macros_macroBuilder_module", settingKey = "msufsuite.macroBuilder.enabled" },
}) do
    local page, copy = P.ResolveToolSearchTarget("suite_macros", target)
    assert(page == "suite_qualityOfLife" and copy ~= target and copy.sectionId == SECTION, "old Macros target was not moved")
    assert(copy.controlId == nil and copy.prepareKind == nil and copy.prepareValue == nil, "old Macros target kept its tab")
end
local page, copy = P.ResolveToolSearchTarget("suite_macros", nil)
assert(page == "suite_qualityOfLife" and copy.sectionId == SECTION, "the old Macros page itself was not moved")
local saved = { prepareKind = "suiteMacroTab", prepareValue = "consumable", controlId = "tab" }
P.ResolveToolSearchTarget("suite_macros", saved)
assert(saved.prepareKind == "suiteMacroTab" and saved.controlId == "tab", "a saved record was changed")
assert(P.ResolveToolSearchTarget("suite_qualityOfLife", { settingKey = "msufsuite.macroBuilder.enabled" }) == nil,
    "a Quality of Life macro target was still moved")
page, copy = P.ResolveToolSearchTarget("suite_qualityOfLife", { settingKey = "msufsuite.planningTools.enabled" })
assert(page == "suite_hud" and copy.sectionId == "suite_hud_planningTools_module")
assert(P.ResolveToolSearchTarget("suite_bags", { controlId = "unrelated" }) == nil)
print("macro search routing: old Macros targets open Consumable macros, planner targets still move")
