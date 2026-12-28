local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_AdventurePlanner")
B.Module("planningTools", {
    title = "Adventure Planner",
    description = "Your character week, preparation, dungeon goals, saved runs and personal notes in one place.",
    optIn = true, defaultEnabled = false, page = "suite_hud",
})
B.Section("planningTools", "planning_tools", "Adventure Planner", {
    B.Bool("weekly", "Remember each character's weekly progress", true),
    B.Bool("preparation", "Offer a preparation check on ready checks", true),
    B.Bool("loadouts", "Check saved loadouts for this instance", true),
    B.Bool("raidHistory", "Show the saved raid archive", true),
    B.Bool("entryNotes", "Remind me about notes for this instance", true),
    B.Number("keepAttempts", "Maximum saved raid attempts shown", 100, 20, 200, 10),
})

NS.SuiteCatalog.planningTools.controlAvailable = function(rule)
    return not NS.Client.isForever or rule.key ~= "loadouts"
end
