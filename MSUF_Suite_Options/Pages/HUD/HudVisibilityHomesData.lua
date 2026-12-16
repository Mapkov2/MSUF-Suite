local _, P = ...
-- The Fade out tab's homes (HUD visibility; format: Menu/EditorHomes.lua): list rows, sections and the tiles of
-- "Full opacity when", keyed on the registry's part and setting keys (HUDRegistryData2.lua). The displays that fade
-- are the checklist of the whole part (its items stay in its home).
P.HudVisibilityHomesData = {
    homes = {
        { key = "whole", label = "Fade out", sub = "When the HUD fades, how much", switch = "dimming",
            parts = { "dimming", "includeActionBars", "includeCooldownManager", "includeDamageMeter", "includeDataTexts",
                "includeProcAlerts" },
            sections = { "+Full opacity when", "+How much", "+What fades", "Where" }, styles = { ["Full opacity when"] = "tiles" } },
        { key = "mounted", label = "While mounted", sub = "Fade more, bar animation", parts = { "travel" },
            sections = { "+While mounted", "+While faded" } },
        { key = "alerts", label = "Combat alerts", sub = "Low health, important debuffs", parts = { "alerts" },
            sections = { "+Low health", "+Debuffs", "Icon size and place" } },
    },
    rules = {
        dimming = {
            ["Full opacity when"] = "mode",
            ["How much"] = "opacity delay hover",
            ["Where"] = "worldOnly onTaxi",
        },
        includeActionBars = { ["What fades"] = "actionBars" },
        includeCooldownManager = { ["What fades"] = "cooldownManager" },
        includeDamageMeter = { ["What fades"] = "damageMeter" },
        includeDataTexts = { ["What fades"] = "dataTexts" },
        includeProcAlerts = { ["What fades"] = "procAlerts" },
        travel = { ["While mounted"] = "dimMounted mountedOpacity", ["While faded"] = "idleMotion" },
        alerts = {
            ["Low health"] = "healthAlert healthThreshold",
            ["Debuffs"] = "priorityDebuffs compactRaid",
            ["Icon size and place"] = "alertSize alertX alertY",
        },
    },
    -- Catalog choices (QualityOfLifeHUD.lua mode): With a target, In combat, In combat or with a target, Always.
    tiles = {
        ["whole/Full opacity when"] = {
            { label = "With a target", set = { mode = 1 } }, { label = "In combat", set = { mode = 2 } },
            { label = "In combat or with a target", set = { mode = 3 } }, { label = "Always", set = { mode = 4 } },
        },
    },
}
