local _, P = ...
-- The Loot notice tab's homes (format: Menu/EditorHomes.lua): list rows, sections and the style tiles, keyed on the
-- registry's part and setting keys (HUDRegistryData2.lua, lootToastFilter). The item and goal lists keep their own
-- editors inside their section.
local RGB = P.Suite.RGB
-- EditorContent loads on demand after login, when the Class Style palette already holds the player's class.
-- The notice's styles (Catalog/QualityOfLife.lua AddQoLVisualStyle): the shared QoL palettes, then the loot themes.
local function Styles()
    local list, labels = {}, P.catalog.lootToastFilter.rules.look.choices
    -- Choice 6 is free (the loot themes start at 7), so the loop does not stop at the gap.
    for look = 1, 6 + #P.Suite.PresetLootStyles do
        local style = P.Suite.QoLVisualStyles[look]
        if style and labels[look] then
            list[#list + 1] = { label = labels[look], set = { look = look },
                colors = { { RGB(style.accent) }, { RGB(style.background) } } }
        end
    end
    return list
end

P.LootToastFilterHomesData = {
    homes = {
        { key = "whole", label = "Whole notice", sub = "Style, items, loot goals", switch = "lootNotice", parts = { "lootNotice" },
            sections = { "+Style", "+Background", "+Which items", "Only these items", "Loot goals" }, styles = { ["Style"] = "tiles" } },
        { key = "text", label = "Text", sub = "Font, outline, shadow", parts = {},
            sections = { "+Font", "+Colors", "Text shadow" } },
        { key = "time", label = "How long it shows", sub = "Time, fade in and out", parts = { "animation" },
            sections = { "+How long it shows" } },
    },
    rules = {
        lootNotice = {
            ["Style"] = "look",
            ["Background"] = "backgroundOpacity backgroundTexture surfaceGradient surfaceTint surfaceDirection backgroundColor",
            ["text/Font"] = "suiteFont font fontOutline fontRendering",
            ["text/Colors"] = "textColor countColor",
            ["text/Text shadow"] = "fontShadow fontShadowOpacity fontShadowDistance",
            ["Which items"] = "minQuality kindFilter",
            ["Only these items"] = "itemIDs",
            ["Loot goals"] = "itemGoals goalSound",
        },
        animation = { ["How long it shows"] = "displaySeconds fadeIn fadeOut" },
    },
    tiles = { ["whole/Style"] = Styles() },
}
