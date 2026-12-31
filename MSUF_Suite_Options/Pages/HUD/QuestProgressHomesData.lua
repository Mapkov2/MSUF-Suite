local _, P = ...
-- The Quest progress tab's homes (format: Menu/EditorHomes.lua). Keys only: parts of HUDRegistryData2.lua and their
-- setting keys; the preview edits sizes and the notice's place (no rule).
P.QuestProgressHomesData = {
    homes = {
        { key = "notice", label = "Whole notice", sub = "Place, style, background, font", switch = "notice", parts = { "notice", "accent" },
            sections = { "+Style", "+Size and place", "Colors", "Background", "Font" }, styles = { Style = "tiles" } },
        { key = "shown", label = "When shown", sub = "Instead of the game's text, how long", parts = { "completedNotice", "readyNotice" },
            sections = { "+When notices appear" } },
        { key = "sounds", label = "Sounds", sub = "Progress, done, ready to turn in", switch = "noticeSounds", parts = { "noticeSounds" },
            sections = { "+Sounds" } },
        { key = "border", label = "Border", sub = "Size, color", switch = "border", parts = { "border" }, sections = { "+Border" } },
        { key = "objective", label = "Objective text", parts = { "objective" }, sections = { "+Objective text" } },
        { key = "questTitle", label = "Quest title", switch = "questTitle", parts = { "questTitle" }, sections = { "+Quest title" } },
        { key = "counter", label = "Numbers", sub = "2/5 next to the objective", switch = "counter", parts = { "counter" }, sections = {} },
        { key = "bar", label = "Progress bar", switch = "bar", parts = { "bar" }, sections = { "+Progress bar" } },
    },
    rules = {
        notice = {
            ["Style"] = "cardStyle animate",
            ["Size and place"] = "scale maxNotices spacing",
            ["Colors"] = "progressColor completeColor",
            ["Background"] = "backgroundOpacity backgroundTexture surfaceGradient surfaceTint surfaceDirection backgroundColor",
            ["Font"] = "font fontOutline fontRendering fontShadow fontShadowOpacity fontShadowDistance",
            ["shown/When notices appear"] = "replaceBlizzard duration clickable",
        },
        completedNotice = { ["When notices appear"] = "showCompleted", ["sounds/Sounds"] = "objectiveTone" },
        readyNotice = { ["When notices appear"] = "showReady", ["sounds/Sounds"] = "readyTone" },
        noticeSounds = { ["Sounds"] = "sound progressTone" },
        -- The accent line (a checklist item of the notice) is a switch of the card style.
        accent = { ["Style"] = "showAccent" },
        border = { ["Border"] = "borderSize borderOpacity borderColor" },
        objective = { ["Objective text"] = "textColor" },
        questTitle = { ["Quest title"] = "questTitleColor" },
        bar = { ["Progress bar"] = "barTrackColor trackOpacity trackTexture" },
    },
    -- cardStyle 1-3 (Catalog/HUD.lua: Card, Compact, Text only).
    tiles = {
        ["notice/Style"] = {
            { label = "Card", colors = { { .06, .07, .08 }, { .98, .82, .3 } }, set = { cardStyle = 1 } },
            { label = "Compact", colors = { { .06, .07, .08 } }, set = { cardStyle = 2 } },
            { label = "Text only", colors = { { .95, .96, .98 } }, set = { cardStyle = 3 } },
        },
    },
}
