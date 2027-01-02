local _, P = ...
-- Where every Tooltips page setting lives (homes format: Menu/EditorHomes.lua). Data only. Keys are the
-- registry's (TooltipsRegistryData.lua): bare = module tooltipAppearance, "<module>:<rule>", card fields
-- "skin:theme.tooltipLayout.<field>" and host settings "general.<field>"; "*" names a key family (one key per
-- kind). The tabs are the registry's scopes: a home lists on a tab while one of its parts applies there, so the
-- Units tab shows all nine homes (the frame, Title, Background and Border, is the shared look on every tab).
-- Preview-edited settings (offsets, sizes, the scale) and
-- noControl rows need no rule. "<home key>/<Section>" places keys in another home.
local CARD = "skin:theme.tooltipLayout."

-- "a b c" -> "skin:theme.tooltipLayout.a skin:theme.tooltipLayout.b ..."
local function Card(fields) return (fields:gsub("(%S+)", CARD .. "%1")) end

local function Source(id, extra)
    return ("tooltipDetails:%sAnchor tooltipDetails:%sDirection tooltipDetails:%sCursorPoint%s"):format(id, id, id, extra or "")
end

local LINES = "tooltipDetails:titles tooltipDetails:hideRealm tooltipDetails:hideFaction tooltipDetails:hideGuild "
    .. "tooltipDetails:hidePvP tooltipDetails:unitIdentityIcons tooltipDetails:unitCombatStatus tooltipDetails:target "
    .. "tooltipDetails:unitFaction tooltipDetails:guildRank tooltipDetails:itemLevel tooltipDetails:spec "
    .. "tooltipDetails:unitLocation tooltipDetails:unitMount tooltipDetails:unitMountOwned tooltipDetails:unitClassification "
    .. "tooltipDetails:unitThreatStatus tooltipDetails:unitThreatPercent tooltipDetails:mythicForces tooltipDetails:maxStack "
    .. "tooltipDetails:ownedMount tooltipDetails:iconID tooltipDetails:unitTargeters tooltipIDs:enabled itemCounts:enabled "
    .. "tooltipMPlusScore:enabled auctionPriceTooltip:enabled gatheringTooltips:enabled tooltipDetails:*ContentOrder"
local LINE_OPTIONS = "tooltipDetails:inspectHovered tooltipDetails:selfTarget tooltipClassColors:enabled "
    .. "tooltipIDs:showQuestCurrency tooltipIDs:showSpellIcon tooltipIDs:showTempEnchant tooltipIDs:showAccountCurrency "
    .. "tooltipSpellCopy:enabled tooltipSpellCopy:copyKey itemCounts:byLocation gatheringTooltips:skillColors gatheringTooltips:lockboxSkill "
    .. "gatheringTooltips:worldTooltips "
    .. "gatheringTooltips:minimapTooltips"

P.TooltipsHomesData = {
    homes = {
        { key = "style", label = "Style", sub = "Its own look for this kind", parts = { "tooltip" },
            sections = { "+Style" } },
        { key = "place", label = "Place", sub = "Mouse, corner, own place", parts = { "position" },
            sections = { "+Where they appear", "+Units in the world", "+Objects in the world", "+Unit frames",
                "+Buttons and windows" } },
        { key = "shown", label = "When shown", sub = "Combat, hold a key", parts = { "visibility" },
            sections = { "+When shown" } },
        { key = "title", label = "Title", sub = "Color, title, realm, font", parts = { "header", "title", "icon", "meta" },
            sections = { "+Color", "+Icon", "+Item level and type", "Header" } },
        { key = "lines", label = "Lines", sub = "Item level, spec, target, guild", parts = { "lines" },
            sections = { "+Lines", "+Line options" } },
        { key = "health", label = "Health bar", sub = "Color, texture, value", switch = "health",
            parts = { "health", "healthText" }, sections = { "+Bar", "+Color", "Value", "Shadow" } },
        { key = "power", label = "Resource bar", sub = "Color, texture, values", switch = "power", parts = { "power", "powerText" },
            sections = { "+Bar", "+Color", "Value", "Shadow" } },
        { key = "background", label = "Background", sub = "Color, texture, gradient", parts = { "background" },
            -- No section switch: the generic one reads module rules (P.Get), the gradient is a card field (its own row).
            sections = { "+Color", "+Texture", "Gradient" } },
        { key = "border", label = "Border", sub = "Color, class color, size", parts = { "border" },
            sections = { "+Frame", "+Color" } },
    },
    rules = {
        tooltip = {
            ["Style"] = Card("*Style lootSurface palette") .. " itemTooltipStyle uiShape enabled",
            ["place/Where they appear"] = "tooltipDetails:enabled",
            ["lines/Line options"] = "tooltipIDs:idModifier",
        },
        header = { ["Color"] = Card("headerColor accentColor"), ["Header"] = Card("headerTexture cardSurface rule") },
        title = { ["Color"] = Card("tint titleColor") },
        icon = { ["Icon"] = Card("icon") .. " tooltipVisibility:itemHeaderIcon" },
        meta = { ["Item level and type"] = Card("level kind") },
        lines = { ["Lines"] = LINES, ["Line options"] = LINE_OPTIONS },
        health = { ["Bar"] = Card("unitHealth unitHealthTexture unitHealthBackground unitBarsFit") .. " tooltipDetails:hideHealth",
            ["Color"] = Card("unitHealthColor unitHealthBackgroundColor") },
        healthText = { ["Value"] = Card("unitHealthTextFormat unitHealthTextFont unitHealthTextOutline unitHealthTextRendering unitHealthTextColor"),
            ["Shadow"] = Card("unitHealthTextShadow unitHealthTextShadowOpacity unitHealthTextShadowDistance") },
        power = { ["Bar"] = Card("unitPower unitPowerTexture unitPowerBackground unitValueText"),
            ["Color"] = Card("unitPowerColor unitPowerBackgroundColor") },
        powerText = { ["Value"] = Card("unitPowerTextFont unitPowerTextOutline unitPowerTextRendering unitPowerTextColor"),
            ["Shadow"] = Card("unitPowerTextShadow unitPowerTextShadowOpacity unitPowerTextShadowDistance") },
        border = { ["Frame"] = Card("borderMode borderWidth"), ["Color"] = Card("borderColor") .. " tooltipDetails:borderColor" },
        background = { ["Color"] = Card("fillColor"), ["Texture"] = Card("backgroundTexture"),
            ["Gradient"] = Card("paletteGradient endColor paletteDirection") },
        position = {
            ["Where they appear"] = "tooltipDetails:anchor tooltipDetails:growth tooltipDetails:cursorPoint tooltipDetails:plainAnchor",
            ["Units in the world"] = Source("worldUnit"),
            ["Objects in the world"] = Source("worldObject"),
            ["Unit frames"] = Source("unitFrame", " tooltipDetails:unitFrameSide general.unitTooltipAnchor general.unitTooltipProvider"),
            ["Buttons and windows"] = Source("uiElement", " tooltipDetails:uiElementSide"),
            -- MSUF's own unit frame tooltip: when it shows is a When shown question.
            ["shown/When shown"] = "general.unitTooltipMode general.unitTooltipModifier",
        },
        visibility = { ["When shown"] = "tooltipVisibility:enabled tooltipVisibility:show* tooltipVisibility:revealModifier" },
    },
}
