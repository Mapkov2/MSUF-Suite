local _, P = ...
-- The HUD page: registration (aliases, reset targets) and each tab's actions, the old feature cards'
-- buttons (the top bar's Actions menu, HUDPage.lua). The editor itself is HUDPage.lua on the shared shell.
-- Each action is { label, run, enabled?, key = id }; the quest preview keeps its combat guard and closes
-- the menu so the real on-screen notice is not hidden behind it.
local S = P.S
local PAGE = "suite_hud"
local Page = P.HUDMenu

local function Active(id)
    local module = S.instances and S.instances[id]
    return module and module.active and module or nil
end

local function HideMenu()
    if P.M.frame and P.M.frame.Hide then P.M.frame:Hide() end
end

local function QuestPreview()
    local module = Active("questProgress")
    if module and not P.Combat() then
        HideMenu()
        module:Preview()
    end
end

-- Every planner area this client supports, after the window itself (base: one button per planner section).
local function PlannerActions()
    local list = { { "Open Adventure planner", function() P.OpenPlanner("characters") end, nil, key = "openPlanner" } }
    local forever = P.Suite.Client.isForever
    for _, section in ipairs(P.PlannerSections) do
        if section.key ~= "characters" and not section.hidden and not (section.retail and forever) then
            list[#list + 1] = P.PlannerAction(section.key)
        end
    end
    return list
end

-- The displays move in MSUF Edit Mode (the menu's own Edit Mode button, top right): no tab lists a mover.
local ACTIONS = {
    afkScreen = function()
        return { { "Test AFK", P.AFKEditor.Test, function() return not P.Combat() end, key = "testAFK" } }
    end,
    objectives = function() return { P.PlannerAction("raid") } end,
    questProgress = function()
        return { { "Preview quest progress", QuestPreview,
            function() return Active("questProgress") ~= nil and not P.Combat() end, key = "preview" } }
    end,
    planningTools = PlannerActions,
    xpBar = function()
        return { { "Reset session", function() S.ResetXPSession() end,
            function() return S.Status("xpBar") == "Active" and not P.Combat() end, key = "resetSession" } }
    end,
    characterPanel = function()
        return { { "Reset field order", function() P.CharacterPanelEditor.ResetOrder() end, nil, key = "resetOrder" } }
    end,
}
-- The selected tab's actions (listed when the menu opens; their enabled tests run then).
function Page.Actions(id)
    return ACTIONS[id] and ACTIONS[id]() or {}
end

P.RegisterPage({ key = PAGE, label = "HUD", title = "HUD", build = function(ctx) Page.Build(ctx) end,
    icon = { 7, 1 }, nav = "interface", navOrder = 7, resetTargets = Page.ResetTargets,
    resolveResetKey = Page.ResetKey, aliases = P.HUDPageAliases })
