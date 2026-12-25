local _, P = ...
local LEGACY_PAGE, LEGACY_PLANNER = "suite_qualityOfLife", "suite_planningTools"
local actions, settings
local function EditorsReady()
    return not P.LoadEditors or P.LoadEditors()
end
local function RememberLegacyAction(id, oldKey, key, section)
    local page = P.catalog[id].page
    local old = P.Meta(LEGACY_PAGE, id, oldKey, "action").controlId
    if old then actions[old] = { page = page, id = id, key = key, section = section } end
end
local function EnsureLegacyTargets()
    if actions then return true end
    if not EditorsReady() then return false end
    actions, settings = {}, {}
    for id in pairs(P.OwnedTools) do
        settings[id] = true
        RememberLegacyAction(id, "action.open", "action.open", P.catalog[id].page .. "_" .. id .. "_module")
    end
    settings.planningTools = true
    RememberLegacyAction("planningTools", "action.openPlanner", "action.open.characters", P.PlannerSectionID("characters"))
    return true
end

local function RelocatedTarget(target, page, control, section)
    local copy = {}
    for key, value in pairs(target) do copy[key] = value end
    copy.pageKey, copy.controlId, copy.sectionId = page, control, section
    copy.prepareKind, copy.prepareValue = nil, nil
    return copy
end

local function RelocatePlannerTarget(target)
    if not EditorsReady() then return end
    local id = "planningTools"
    local page = P.catalog[id].page
    local tab = (target.sectionId or ""):match("^suite_planningTools_(%w+)$")
    local key = (target.settingKey or ""):match("^msufsuite%.planningTools%.(.+)$")
    local section = key and P.PlanningRuleTarget(key) or P.PlannerSectionID(tab or "module")
    local control
    if key then
        control = P.Meta(page, id, key, "setting", section).controlId
    elseif target.controlId then
        local action = tab and "action.open." .. tab or "action.openPlanner"
        control = P.Meta(page, id, action, "action", section).controlId
    end
    return page, RelocatedTarget(target, page, control, section)
end

-- Saved search targets are immutable records. Only the opening target is relocated.
function P.ResolveToolSearchTarget(page, target)
    -- The Macros page is gone (2026-12-19); its saved targets open Consumable macros.
    if page == "suite_macros" then
        return LEGACY_PAGE, RelocatedTarget(target or {}, LEGACY_PAGE, nil, "suite_qualityOfLife_macroBuilder_macro_builder")
    end
    if not target then return end
    if page == LEGACY_PLANNER then return RelocatePlannerTarget(target) end
    if target.prepareKind == "suiteCDMBar" then
        if not EditorsReady() then return end
        return P.ResolveCDMInspectionTarget(page, target)
    end
    if page == LEGACY_PAGE or page == "gameplay" then
        local id, key = (target.settingKey or ""):match("^msufsuite%.([^.]+)%.(.+)$")
        local rule = target.controlId and id and P.catalog[id] and P.catalog[id].rules[key]
        if rule and rule.section and EditorsReady() and P.QoLLayerSection(id, rule.section) then
            -- The setting route runs the widget's preparation and reveals its layer.
            return page, RelocatedTarget(target, page, nil, target.sectionId)
        end
    end
    if page ~= LEGACY_PAGE or not EnsureLegacyTargets() then return end
    local action = actions[target.controlId]
    if action then
        local meta = P.Meta(action.page, action.id, action.key, "action", action.section)
        return action.page, RelocatedTarget(target, action.page, meta.controlId, action.section)
    end
    local id, key = (target.settingKey or ""):match("^msufsuite%.([^.]+)%.(.+)$")
    local spec = id and settings[id] and P.catalog[id]
    if spec and spec.rules[key] then
        local section = id == "planningTools" and P.PlanningRuleTarget(key) or spec.page .. "_" .. id .. "_module"
        local meta = P.Meta(spec.page, id, key, "setting", section)
        return spec.page, RelocatedTarget(target, spec.page, meta.controlId, section)
    end
    for owner in pairs(settings) do
        if target.sectionId and target.sectionId:find("^suite_qualityOfLife_" .. owner .. "_") then
            local ownerPage = P.catalog[owner].page
            local section = ownerPage .. "_" .. owner .. "_module"
            return ownerPage, RelocatedTarget(target, ownerPage, nil, section)
        end
    end
end
P.Suite.HostBridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite.Tools", P.ResolveToolSearchTarget)
