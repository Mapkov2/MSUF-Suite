local _, P = ...
-- The Planner tab's homes (Adventure planner; format: Menu/EditorHomes.lua), keyed on the registry's part and setting
-- keys (HUDRegistryData2.lua). The planner's tabs are the checklist of the whole part (its items stay in its home);
-- the planner's own lists and tasks stay in the planner window (Open Adventure planner, the tab's actions).
P.PlanningToolsHomesData = {
    homes = {
        { key = "whole", label = "Adventure planner", sub = "Its tabs and reminders", switch = "planner",
            parts = { "planner", "weekly", "preparation", "loadouts", "notes" }, sections = { "+Planner tabs" } },
        { key = "raid", label = "Raid archive", sub = "Saved raid attempts", switch = "raidArchive", parts = { "raidArchive" },
            sections = { "Raid archive" } }, -- a fold: the archive's one setting is rarely changed
    },
    rules = {
        weekly = { ["Planner tabs"] = "weekly" },
        preparation = { ["Planner tabs"] = "preparation" },
        loadouts = { ["Planner tabs"] = "loadouts" },
        notes = { ["Planner tabs"] = "entryNotes" },
        raidArchive = { ["Raid archive"] = "keepAttempts" },
    },
}
-- WoW Forever has no loadouts tab (the part is Retail's only).
if P.Suite.Client.isForever then
    table.remove(P.PlanningToolsHomesData.homes[1].parts, 4)
    P.PlanningToolsHomesData.rules.loadouts = nil
end
