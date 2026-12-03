local _, P = ...
-- The HUD page: registration (aliases, reset targets) and each tab's actions, the old feature cards'
-- buttons (the top bar's Actions menu, HUDPage.lua). The editor itself is HUDPage.lua on the shared shell.
-- Each action is { label, run, enabled?, key = id }; the summary and quest previews keep their combat
-- guard and close the menu so the real on-screen card is not hidden behind it.
local S, Tr = P.S, P.Tr
local PAGE = "suite_hud"
local Page = P.HUDMenu

local function Active(id)
    local module = S.instances and S.instances[id]
    return module and module.active and module or nil
end

local function HideMenu()
    if P.M.frame and P.M.frame.Hide then P.M.frame:Hide() end
end

local function SummaryAction(method, ...)
    local module = Active("runSummary")
    if not (module and type(module[method]) == "function") then return end
    if method == "Preview" and P.Combat() then return end
    local result = module[method](module, ...)
    if method == "Preview" then HideMenu() end
    return result
end

-- Clearing the history asks first.
local function ConfirmClearHistory()
    P.Confirm("clear-runs", Tr("Erase this character's Mythic+ history? The removed runs cannot be restored."),
        function() SummaryAction("ClearHistory") end)
end

local function QuestPreview()
    local module = Active("questProgress")
    if module and not P.Combat() then
        HideMenu()
        module:Preview()
    end
end

local function EditMode(id, element)
    return { "Move in Edit Mode", function() P.MoveOnScreen(id, element) end,
        function() return P.EditModeReady() and S.Status(id) == "Active" end, key = "edit" }
end

local function SummaryReady() return Active("runSummary") ~= nil and not P.Combat() end

local function SummaryActions()
    local list = {
        EditMode("runSummary", "summary"),
        { "Preview raid result", function() SummaryAction("Preview", "raid") end, SummaryReady, key = "preview_raid" },
        { "Show last result", function() SummaryAction("ShowLast") end, SummaryReady, key = "last" },
    }
    if S.catalog.runSummary.rules.showMythicPlus then
        table.insert(list, 2, { "Preview Mythic+ result", function() SummaryAction("Preview", "mythic") end, SummaryReady,
            key = "preview_mythic" })
        list[#list + 1] = P.PlannerAction("runs")
        list[#list + 1] = { "Open run history", function() SummaryAction("ShowHistory") end, SummaryReady, key = "history" }
        list[#list + 1] = { "Clear run history", ConfirmClearHistory, SummaryReady, key = "clear_history" }
    end
    return list
end

-- A catalog module's own Edit Mode mover (the Additional displays: experience, flight, notices).
local function OwnEditMode(id)
    local entry = S.catalog[id]
    if not (entry and entry.editElement) then return nil end
    return EditMode(id, entry.editElement)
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

local ACTIONS = {
    objectives = function() return { EditMode("objectives", "tracker"), P.PlannerAction("raid") } end,
    runSummary = SummaryActions,
    announcements = function() return { EditMode("announcements", "banner") } end,
    questProgress = function()
        return { { "Preview quest progress", QuestPreview,
            function() return Active("questProgress") ~= nil and not P.Combat() end, key = "preview" }, EditMode("questProgress", "notices") }
    end,
    planningTools = PlannerActions,
    xpBar = function()
        return { OwnEditMode("xpBar"), { "Reset session", function() S.ResetXPSession() end,
            function() return S.Status("xpBar") == "Active" and not P.Combat() end, key = "resetSession" } }
    end,
    skyriding = function() return { OwnEditMode("skyriding") } end,
    flightTimer = function() return { OwnEditMode("flightTimer") } end,
    lootToastFilter = function() return { OwnEditMode("lootToastFilter") } end,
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
