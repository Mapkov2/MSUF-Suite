-- The Frame group's Anchor, Visibility and Opacity parts (owner 2026-12-11, as 8.0's unit list), run by
-- suite_editor_shell_contract.lua with the page open:
--   order: on every scope those parts close their group, in the order Anchor, Visibility, Opacity;
--   old routes: a search hit stored before the move (the old part's section id and the setting key) lands
--   on the new part through MSUF's search, and an old catalog section id the registry places opens it;
--   a moved setting that needs a setting of another part: the part says so and links there.
local c = ...
local P, M, mw, mod, ui, Registry, Nav, Check, SetScope = c.P, c.M, c.mw, c.mod, c.ui, c.Registry, c.Nav, c.Check, c.SetScope
-- Page: { a moved setting, its old part and group, a scope that has it, its new part, an old section id, its part }.
local MOVED = {
    actionbars = { "bar1Alpha", "actionBar", "shown", "bar1", "opacity", "suite_actionbars_global_visibility", "visibility" },
    bags = { "keepResizeCorner", "window", "size", "all", "anchor" },
    chat = { "idleAlpha", "chat", "shown", "all", "opacity", "suite_chat_idleVisibility", "opacity" },
    damageMeter = { "w1AnchorSide", "window", "size", "w1", "anchor", "suite_damageMeter_globalVisibility", "windowShown" },
    dataTexts = { "bar1Point", "bar", "size", "bar1", "anchor", "suite_dataTexts_bar1_visibility", "visibility" },
    minimap = { "hideInstances", "minimap", "shown", "all", "visibility", "suite_minimap_visibility", "visibility" },
    tooltipAppearance = { "tooltipVisibility:revealModifier", "tooltip", "shown", "all", "visibility",
        "suite_qualityOfLife_tooltipVisibility_tooltip_visibility", "visibility" },
    xpBar = { "hideAtMax", "whole", "shown", "all", "visibility" },
    objectives = { "hideInRaid", "tracker", "shown", "all", "visibility" },
    announcements = { "anchor", "banner", "size", "all", "anchor" },
    skyriding = { "airborneOnly", "skyriding", "shown", "all", "visibility" },
    flightTimer = { "hideDisplay", "flightTimer", "shown", "all", "visibility" },
}
local RANK = { Anchor = 1, Visibility = 2, Opacity = 3 }

local moved = MOVED[mod.id]
if not moved then return end
for _, scope in ipairs(Registry.Scopes()) do
    local last, group = 0, nil
    for _, part in ipairs(Registry.PartsFor(scope)) do
        local rank = RANK[part.label]
        if rank then
            Check(rank > last and (group == nil or group == part.listGroup), scope .. ": " .. part.label .. " is out of order")
            last, group = rank, part.listGroup
        else
            Check(group == nil or part.listGroup ~= group, scope .. ": " .. part.key .. " follows the Frame group's " .. part.label)
        end
    end
end

local key, oldPart, oldGroup, scope, newPart, legacyId, legacyPart = unpack(moved)
SetScope(scope)
local entry = mod.search.EntryFor(key)
local target = { sectionId = mod.prefix .. oldPart .. "_" .. oldGroup, settingKey = "msufsuite." .. mod.id .. "." .. key,
    label = entry and entry.label }
local selected = entry and M.SearchBridge.OpenSearchTarget(mod.page, entry.label, nil, nil, nil, target)
mw:RunTimers(200)
local _, partKey = Nav.Current()
Check(selected and partKey == newPart, ("the old search route of %s opened %s, not %s"):format(key, tostring(partKey), newPart))
if legacyId then
    local part = Registry.LegacySection(legacyId)
    Check(part and part.key == legacyPart, ("the old section %s opens %s, not %s"):format(legacyId, tostring(part and part.key), legacyPart))
end
-- "Hide at maximum level" needs Track on Experience, a setting of the whole bar.
if mod.id == "xpBar" then
    for _, track in ipairs({ 2, 1 }) do
        P.Set("xpBar", "track", track)
        Nav.SelectPart("visibility")
        mw:RunTimers(200)
        local reason = ui.inspector.reason
        Check((reason:IsShown() and reason.target == "track") == (track ~= 1), "Visibility with Track " .. track .. ": the Track link")
    end
end
