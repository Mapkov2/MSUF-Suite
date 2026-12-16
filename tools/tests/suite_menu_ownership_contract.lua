local root, flavor = assert(arg[1]), arg[2] or "Mainline"
arg[3] = "ownership"
local E = assert(loadfile(root .. "/tools/tests/suite_options_menu_contract.lua"))()
local P, S, M, Suite = E.P, E.S, E.M, E.Suite
local count = 0
local function Check(value, message) assert(value, message) count = count + 1 end
local pages = { keyAudit = "suite_actionbars", currencyGoals = "suite_bags", keywordAlerts = "suite_chat",
    inventoryArchive = "suite_bags", restockPlanner = "suite_bags", craftShopping = "suite_bags",
    bankTransfer = "suite_bags", planningTools = "suite_hud" }
Check(not M.pages.suite_planningTools and M.ALIASES.suite_planningTools == "suite_hud", "planner page still stands alone")
for id, page in pairs(pages) do Check(P.catalog[id].page == page, "wrong owner: " .. id) end
local remaining = { inventoryProtection = "lootMerchants", mailTemplates = "interface",
    waypointLists = "travel", soundProfiles = "interface", notificationHistory = "interface" }
for _, category in ipairs(P.QualityOfLifeCategories) do
    Check(category.id ~= "planningCollections", "catchall category remains")
end
for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
    Check(not pages[feature.id], "moved tool still lives in QoL: " .. feature.id)
    if remaining[feature.id] then Check(feature.category == remaining[feature.id], "wrong QoL category") end
end
for id, page in pairs(pages) do
    local target = { pageKey = "suite_qualityOfLife", settingKey = "msufsuite." .. id .. ".enabled",
        sectionId = "suite_qualityOfLife_" .. id .. "_old", controlId = "old" }
    local nextPage, nextTarget = P.ResolveToolSearchTarget(target.pageKey, target)
    Check(nextPage == page and nextTarget.settingKey == target.settingKey, "legacy setting did not move: " .. id)
    Check(nextTarget ~= target and target.controlId == "old" and target.pageKey == "suite_qualityOfLife", "saved target was mutated")
    local key = id == "planningTools" and "action.openPlanner" or "action.open"
    local control = P.Meta("suite_qualityOfLife", id, key, "action").controlId
    local actionPage, actionTarget = P.ResolveToolSearchTarget("suite_qualityOfLife", { controlId = control })
    Check(actionPage == page and actionTarget.controlId ~= control, "legacy action did not move: " .. id)
end
local savedPlanner = { pageKey = "suite_planningTools", sectionId = "suite_planningTools_characters",
    controlId = P.Meta("suite_planningTools", "planningTools", "weekly").controlId,
    settingKey = "msufsuite.planningTools.weekly", prepareKind = "suiteWorkspace", prepareValue = "weekly" }
local movedPage, movedPlanner = P.ResolveToolSearchTarget(savedPlanner.pageKey, savedPlanner)
Check(movedPage == "suite_hud" and movedPlanner.sectionId == "suite_hud_planningTools_characters"
    and movedPlanner.controlId == P.Meta("suite_hud", "planningTools", "weekly").controlId
    and movedPlanner.prepareKind == nil and savedPlanner.prepareKind == "suiteWorkspace", "saved planner setting did not move")
movedPage, movedPlanner = P.ResolveToolSearchTarget("suite_planningTools", {
    sectionId = "suite_planningTools_raid",
    controlId = P.Meta("suite_planningTools", "planningTools", "action.open.raid", "action").controlId,
})
Check(movedPage == "suite_hud" and movedPlanner.sectionId == "suite_hud_planningTools_raid"
    and movedPlanner.controlId == P.Meta("suite_hud", "planningTools", "action.open.raid", "action").controlId,
    "saved planner launcher did not move")
Check(P.ResolveToolSearchTarget("suite_qualityOfLife", { settingKey = "msufsuite.unknown.enabled" }) == nil,
    "unknown settings must not be redirected")
M.RegisterSearchProvider = function() return true end
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/SearchProvider.lua"))("MSUF_Suite_Options", P)
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/Search.lua"))("MSUF_Suite_Options", P)
local cold = P.SearchRows()
local function FindControl(ctx, id, key)
    local setting = "msufsuite." .. id .. "." .. key
    for _, widget in ipairs(ctx.widgets) do
        local meta = rawget(widget, "registeredMeta") or rawget(widget, "meta")
        if meta and meta.settingKey == setting then return widget, meta end
    end
end
local contexts = {}
for _, page in ipairs({ "suite_bags", "suite_actionbars", "suite_chat", "suite_hud" }) do
    contexts[page] = E.build(page)
end
-- The HUD page is one editor per tab (Pages/HUD/HUDPage.lua): the planner is its own tab after Fade out (the tab
-- order of the HUD pictures: AFK screen, Loot notice, Fade out, Planner, Character),
-- its old section id and its settings belong to its registry and its navigation opens that tab (this fixture's
-- tabs have stand-in shells: the landing inside the inspector is suite_hud_basics_view's), and its Actions menu
-- lists every planner area.
local hudPage = assert(P.HUDMenu and P.HUDMenu.ui, "the HUD page did not build")
local hud = { select = function(id) P.HUDMenu.Choose(hudPage, id) end }
local tabIds, fadePosition = {}, nil
for pos, tab in ipairs(P.HUDMenu.Tabs()) do
    tabIds[pos] = tab.id
    if tab.id == "hudVisibility" then fadePosition = pos end
end
Check(fadePosition and tabIds[fadePosition + 1] == "planningTools", "planner is missing after Fade out")
local planner = P.EditorRegistry.Modules().planningTools
hud.select("afkScreen")
Check(planner.registry.LegacySection("suite_hud_planningTools_module") ~= nil, "the planner's old section has no home")
planner.nav.Ui(true)
Check(hudPage.selected == "planningTools", "section-only search cannot find the planner tab")
local actionKeys = {}
for _, action in ipairs(P.HUDMenu.Actions("planningTools")) do actionKeys[action.key] = true end
Check(actionKeys.openPlanner, "planner has no direct launch action")
for _, spec in ipairs(P.PlannerSections) do
    local available = not spec.hidden and not (spec.retail and flavor == "Forever")
    if spec.key ~= "characters" then
        Check((actionKeys["planner." .. spec.key] == true) == available, "planner client visibility changed: " .. spec.key)
    end
    if available then
        for _, key in ipairs(spec.keys) do
            hud.select("afkScreen")
            Check(planner.registry.PartOf(key) ~= nil, "planner setting has no part: " .. key)
            planner.nav.Ui(true)
            Check(hudPage.selected == "planningTools", "planner search target cannot reveal its HUD tab: " .. key)
        end
    end
end
-- Bags is an editor shell page (pattern v2): its tool switches are parts of its
-- registry, built lazily (suite_bags_inspector_contract checks the rows themselves).
local bagsRegistry = P.EditorRegistry and P.EditorRegistry.Get("bags")
for id, page in pairs(pages) do
    if page == "suite_bags" or page == "suite_actionbars" or page == "suite_chat" then
        local registry = page == "suite_bags" and bagsRegistry or P.EditorRegistry.Get(page == "suite_actionbars" and "actionbars" or "chat")
        local record = P.Available(id) and registry and registry.Setting(id .. ":enabled")
        Check(not P.Available(id) or record and registry.PartOf(id .. ":enabled"), "helper switch missing: " .. id)
    elseif page == "suite_hud" then
        -- A HUD tab's switch is its registry's presence row (the tab's shell builds it on demand).
        local registry = P.EditorRegistry.Get(id)
        Check(not P.Available(id) or registry and registry.Setting("enabled") and registry.PartOf("enabled"),
            "helper switch missing: " .. id)
    elseif P.Available(id) then
        local widget, meta = FindControl(contexts[page], id, "enabled")
        Check(widget and meta.sectionId == page .. "_" .. id .. "_module", "helper switch missing: " .. id)
        local row
        for _, entry in ipairs(cold) do if entry.settingKey == "msufsuite." .. id .. ".enabled" then row = entry break end end
        Check(row and row.pageKey == page and row.sectionId == meta.sectionId, "cold helper route mismatch: " .. id)
        if id ~= "planningTools" then
            Check(widget.registeredLabel == P.catalog[id].title, "warm helper enable lost semantic label: " .. id)
        end
    end
end
for _, row in ipairs(cold) do
    local id = row.suiteModuleId
    -- Bags and HUD rows are built lazily by the editor shell; their search identity is suite_editor_shell_contract (h).
    if pages[id] and pages[id] ~= "suite_bags" and pages[id] ~= "suite_hud" and pages[id] ~= "suite_actionbars" and pages[id] ~= "suite_chat" and row.settingKey and row.suiteRuleKey then
        local _, meta = FindControl(contexts[pages[id]], id, row.suiteRuleKey)
        Check(meta and row.controlId == meta.controlId, "cold search identity differs from actual control: " .. row.settingKey)
    end
end
if flavor == "Mainline" then
    local qol = E.build("suite_qualityOfLife")
    P.QoLView.FindFeature("mailTemplates").reveal(true)
    local row = assert(qol.qualityOfLifeFeatureRows.suite_qualityOfLife_mailTemplates_mailTemplates)
    E.inContext(qol, function() row.reveal(true) end)
    local found
    local control = P.Meta("suite_qualityOfLife", "mailTemplates", "action.open", "action").controlId
    for _, widget in ipairs(qol.widgets) do
        if widget.meta and widget.meta.controlId == control then found = widget break end
    end
    Check(found ~= nil or E.widgets[control] ~= nil, "mail template editor has no action without visible rules")
end
local auditSetting
for _, row in ipairs(cold) do
    if row.settingKey == "msufsuite.keyAudit.onlyIssues" then auditSetting = row break end
end
local auditRegistry = P.EditorRegistry.Get("actionbars")
Check(auditSetting and auditSetting.pageKey == "suite_actionbars"
    and auditRegistry.PartOf("keyAudit:onlyIssues").key == "keyAudit", "workspace rewrote the helper setting owner")
for id, label in pairs(P.OwnedTools) do
    if P.Available(id) then
        local wanted = P.Meta(pages[id], id, "action.open", "action").controlId
        local found
        for _, row in ipairs(cold) do if row.controlId == wanted then found = row break end end
        Check(found and found.pageKey == pages[id], "cold search lost helper action: " .. id)
    end
end
local archives = { sentinel = true }
Suite.RootDB.menuOwnershipFixture = archives
S.Set("keyAudit", "onlyIssues", true)
S.Set("currencyGoals", "capPercent", 75)
S.Set("keywordAlerts", "cooldown", 125)
S.Set("planningTools", "weekly", false)
S.Set("notificationHistory", "limit", 80)
Check(M.ResetPageToDefaults("suite_qualityOfLife"), "QoL reset failed")
Check(S.Config("keyAudit").onlyIssues and S.Config("currencyGoals").capPercent == 75
    and S.Config("keywordAlerts").cooldown == 125 and S.Config("planningTools").weekly == false,
    "QoL reset crossed menu ownership")
Check(S.Config("notificationHistory").limit == P.catalog.notificationHistory.rules.limit.default, "QoL missed its own tool")
Check(M.ResetPageToDefaults("suite_bags"), "Bags reset failed")
Check(S.Config("currencyGoals").capPercent == P.catalog.currencyGoals.rules.capPercent.default
    and S.Config("keyAudit").onlyIssues and S.Config("keywordAlerts").cooldown == 125, "Bags reset crossed ownership")
S.Set("afkScreen", "enabled", not P.catalog.afkScreen.rules.enabled.default)
hud.select("planningTools")
Check(M.ResetPageToDefaults("suite_hud"), "Planner HUD reset failed")
Check(S.Config("planningTools").weekly == P.catalog.planningTools.rules.weekly.default
    and S.Config("afkScreen").enabled ~= P.catalog.afkScreen.rules.enabled.default, "Planner reset crossed HUD ownership")
Check(Suite.RootDB.menuOwnershipFixture == archives and archives.sentinel, "menu reset removed stored data")
local opened
S.PlanningTools = { Active = function() return true end, Window = { Open = function(tab) opened = tab return true end } }
P.PlannerAction("preparation")[2]()
Check(opened == "preparation", "preparation link did not open exact tab")
P.PlannerAction("raid")[2]()
Check(opened == "raid", "raid link did not open exact tab")
local skin = C_AddOns.GetAddOnEnableState
C_AddOns.GetAddOnEnableState = function(name, ...) if name == "MSUF_Suite_Bags" then return 0 end return skin(name, ...) end
P.ForgetAvailability()
Check(bagsRegistry and bagsRegistry.Setting("inventoryArchive:enabled") ~= nil and P.Available("inventoryArchive"),
    "bag styling disabled the independent archive")
C_AddOns.GetAddOnEnableState = skin
P.ForgetAvailability()
local warm = P.SearchRows()
local function Routes(rows)
    local result = {}
    for _, row in ipairs(rows) do if row.settingKey and row.suiteModuleId and pages[row.suiteModuleId] then
        result[row.settingKey] = row.pageKey .. ":" .. row.sectionId
    end end
    return result
end
local a, b = Routes(cold), Routes(warm)
for key, route in pairs(a) do Check(b[key] == route, "visiting page changed search ownership: " .. key) end
print("Suite menu ownership: " .. count .. " checks passed (" .. flavor .. ")")
