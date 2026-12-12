local root = assert(arg[1], "repository root required")
local actions, page, combat = {}, nil, false
local plannerTab
local menu = { shown = true, hides = 0 }
function menu:Hide() self.shown = false; self.hides = self.hides + 1 end
local previews = 0
local notices = { active = true }
function notices:Preview() previews = previews + 1 end
local P = {
    S = { instances = { questProgress = notices }, catalog = {} },
    M = { frame = menu }, W = { PageBuilder = function() return {} end },
    Suite = { Client = { isForever = false } },
    catalog = { characterPanel = { description = "Character Panel" }, planningTools = { rules = {} } },
    HUDMenu = {},
    Tr = function(text) return text end,
    Combat = function() return combat end,
    SectionRules = function() return {} end,
    RuleSection = function() end,
    Help = function(a) return a end,
    RegisterPage = function(spec) page = spec end,
}
-- A HUD tab's actions (the top bar's Actions menu, Pages/HUD/HUD.lua Page.Actions).
local function Build(id)
    actions = {}
    for _, action in ipairs(P.HUDMenu.Actions(id)) do actions[action.key] = action[2] end
end
P.S.PlanningTools = { Active = function() return true end, Window = {
    Open = function(tab) plannerTab = tab return true end,
} }
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/PlanningTools.lua"))("MSUF_Suite_Options", P)
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/HUD/HUD.lua"))("MSUF_Suite_Options", P)
assert(page and page.key == "suite_hud", "the HUD page did not register")
Build("objectives")
actions["planner.raid"]()
assert(plannerTab == "raid" and menu.shown, "HUD planner link must retain its exact archive tab")
assert(#P.HUDMenu.Actions("runSummary") == 0, "the retired run summary still has HUD actions")
-- The quest preview closes the menu so the real on-screen notice is not hidden behind it.
Build("questProgress")
actions.preview()
assert(previews == 1 and not menu.shown and menu.hides == 1,
    "the quest preview must dismiss the options window that otherwise obscures the notice")
menu.shown, combat = true, true
actions.preview()
assert(menu.shown and previews == 1 and menu.hides == 1, "a combat-blocked preview must not dismiss the menu")
combat, notices.active = false, false
actions.preview()
assert(menu.shown and previews == 1, "inactive module must leave the menu open")
notices.active = true
P.M.frame = nil
actions.preview()
assert(previews == 2 and menu.hides == 1, "a host without an exported menu frame still dispatches the preview")
P.M.frame = {}
actions.preview()
assert(previews == 3 and menu.hides == 1, "a host without the optional Hide method still dispatches the preview")
print("HUD preview menu dismissal and unavailable/combat guards passed")
