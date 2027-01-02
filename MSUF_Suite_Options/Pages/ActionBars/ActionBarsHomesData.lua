local _, P = ...
-- The Action Bars page's homes (format: Menu/EditorHomes.lua): the rows of the flat list on a bar tab and on
-- "For all action bars" (the All bars scope behind the Looks tab), and the sections of each home. Data only,
-- keyed on the registry's part and setting keys (ActionBarsRegistryData.lua; "*Suffix" is a bar's own setting).
-- Highlights and Range and mana open their shared settings from each bar tab.
-- "<home key>/<Section>" puts a part's settings into another home. Settings the preview edits (X, Y, sizes,
-- layer), noControl rows and a part's own on/off switch need no rule.
local function FontKeys(prefix)
    local key = prefix .. "Font"
    return prefix .. "Color " .. key .. "Override " .. key .. " " .. key .. "Outline " .. key .. "Rendering "
        .. key .. "Shadow " .. key .. "ShadowOpacity " .. key .. "ShadowDistance"
end
P.ActionBarsHomesData = {
    homes = {
        { key = "rows", label = "Rows and size", sub = "Buttons, spacing, place", parts = { "actionBar", "anchor" },
            sections = { "+Show this bar", "+Arrangement", "+How many", "~Order and place", "First button", "Fill direction", "Anchor" } },
        { key = "shown", label = "When shown", sub = "Combat, mouseover, opacity", parts = { "visibility", "opacity" },
            sections = { "+Show this bar", "+Show all bars", "+Conditions", "+Conditions for all bars", "+Opacity",
                "Reveal hidden bars" } },
        { key = "buttons", label = "Buttons", sub = "Shape, border, empty slots", parts = { "buttons" },
            sections = { "+Style", "+Shape", "+Border", "Colors", "+Empty slots", "Clicks and tooltips", "+Skins" } },
        { key = "highlights", sharedScope = "all", sharedLabel = "All bars", label = "Highlights", sub = "Mouseover, glow, next spell",
            parts = { "highlights", "procGlow", "assist" },
            sections = { "+Mouseover and press", "+Spell alert glow", "Casting", "Colors", "Next spell" } },
        { key = "cooldowns", label = "Cooldowns", sub = "Number, swipe, fading", switch = "cooldownText",
            parts = { "cooldowns", "cooldownText" },
            sections = { "+Cooldown numbers", "Number font", "+Swipe and fading" } },
        { key = "usable", sharedScope = "all", sharedLabel = "All bars", label = "Range and mana", sub = "Red when out of range", parts = { "usable" },
            sections = { "+Out of range", "+Button colors" } },
        { key = "keybind", label = "Keybind", switch = "keybind", parts = { "keybind" },
            sections = { "+Keybind text", "Font and color" } },
        { key = "macro", label = "Macro name", switch = "macro", parts = { "macro" },
            sections = { "+Macro name", "Font and color" } },
        { key = "count", label = "Stack count", parts = { "count" }, sections = { "+Stack count", "Font and color" } },
        { key = "cost", sharedScope = "all", sharedLabel = "All bars", label = "Spell costs", sub = "Red when you cannot pay",
            switch = "cost", parts = { "cost" }, sections = { "+Spell costs" } },
        { key = "background", label = "Background", switch = "background", parts = { "background" },
            sections = { "+Background" } },
        { key = "sideArt", label = "Bar decorations", sub = "Left and right end, page arrows",
            parts = { "leftEndcap", "rightEndcap", "pageArrows" }, sections = { "+Left end", "+Right end", "+Page arrows" } },
        { key = "paging", label = "Pages", sub = "Stance, stealth, modifier keys", parts = { "paging" },
            sections = { "+Page rules", "+Forms and stances", "Target", "Modifier keys" } },
        { key = "flyouts", label = "Flyouts", sub = "Arrow, size, direction", switch = "flyouts", parts = { "flyouts" },
            sections = { "+Flyouts" } },
        { key = "font", label = "Font", sub = "Text on every button", parts = {}, sections = { "+Font" } },
        { key = "special", label = "Extra Action button", sub = "Extra Action and zone ability", parts = { "special" },
            sections = { "+Look", "+Text" } },
        { key = "keyAudit", label = "Action and key review", switch = "keyAudit", parts = { "keyAudit" },
            sections = { "+Review" } },
        { key = "autoUprank", label = "Auto-uprank", switch = "autoUprank", parts = { "autoUprank" },
            sections = { "+New spell ranks" } },
    },
    rules = {
        actionBar = {
            ["Show this bar"] = "*Visibility.layout",
            ["Arrangement"] = "*Rows",
            ["How many"] = "*Buttons *Size *Spacing",
            ["Fill direction"] = "*Vertical",
            ["shown/Show this bar"] = "*UseGlobalVisibility *Visibility",
            ["buttons/Style"] = "look",
            ["font/Font"] = "font fontOutline fontRendering fontShadow fontShadowDistance fontShadowOpacity",
        },
        anchor = { ["First button"] = "*Start", ["Anchor"] = "*Point" },
        visibility = {
            ["Show this bar"] = "*SharedVisibility.link *GroupOnly *HideGamepad",
            ["Show all bars"] = "globalVisibility",
            ["Conditions"] = "*CondCombine *CondCombat *CondMounted *CondTarget *CondMouseover *CondFocus *CondFlying"
                .. " *CondGroup *CondCasting *CondSkyriding *CondInstance *CondHousing",
            ["Conditions for all bars"] = "globalCondCombine globalCondCombat globalCondMounted globalCondTarget"
                .. " globalCondMouseover globalCondFocus globalCondFlying globalCondGroup globalCondCasting globalCondSkyriding"
                .. " globalCondInstance globalCondHousing",
            ["Reveal hidden bars"] = "mouseoverShowAll showOnPanels showOnDrag",
        },
        opacity = { ["Opacity"] = "*Alpha *FadeAlpha *FadeDuration" },
        buttons = {
            ["Shape"] = "uiShape buttonShape *RoundButtons iconZoom",
            ["Border"] = "borderArt borderSize borderScale borderExpansion mediaBorder mediaBorderSize mediaBorderPadding",
            ["Colors"] = "borderColor borderClassColor slotColor slotAlpha",
            ["Empty slots"] = "*ShowEmpty",
            ["Clicks and tooltips"] = "*ClickThrough *Tooltip pickupModifier autoAddSpells",
            ["Skins"] = "iconSkin masque",
        },
        highlights = {
            ["Mouseover and press"] = "highlightStyle pushedStyle pressRipple",
            ["Casting"] = "castHighlight castAnimations",
            ["Colors"] = "interactionColor interactionClassColor",
        },
        procGlow = { ["Spell alert glow"] = "procGlow" },
        assist = { ["Next spell"] = "assistStyle assistColor assistAlpha" },
        cooldowns = { ["Swipe and fading"] = "swipeAlpha swipeColor desaturateCooldown cooldownAlpha cooldownReadyFlash" },
        cooldownText = {
            ["Cooldown numbers"] = "rechargeNumbers *CooldownAutoSize *CooldownPoint",
            ["Number font"] = FontKeys("cooldown"),
        },
        usable = {
            ["Out of range"] = "rangeColoring rangeIndicator rangeColor",
            ["Button colors"] = "usableColor noPowerColor unusableColor",
        },
        keybind = {
            ["Keybind text"] = "allBars.keybind shortKeybinds *KeybindPoint",
            ["Font and color"] = FontKeys("keybind"),
        },
        macro = {
            ["Macro name"] = "allBars.macro *MacroPoint",
            ["Font and color"] = FontKeys("macro"),
        },
        count = {
            ["Stack count"] = "hideEmptyCharges *CountPoint",
            ["Font and color"] = FontKeys("count"),
        },
        cost = { ["Spell costs"] = "spellCostSize spellCostColor" },
        background = { ["Background"] = "*BackgroundShape *BackgroundBorder *BackgroundColor *BackgroundAlpha" },
        leftEndcap = { ["Left end"] = "*LeftEndcap" },
        rightEndcap = { ["Right end"] = "*RightEndcap" },
        pageArrows = { ["Page arrows"] = "pageArrows pageArrowSide" },
        paging = {
            ["Page rules"] = "*Paging",
            ["Forms and stances"] = "disableFormPaging disableMoonkinPaging disableSkyridingPaging",
            ["Target"] = "pageFriendly pagingTarget pageHostile",
            ["Modifier keys"] = "pageShift pagingModifiers pageCtrl pageAlt",
        },
        flyouts = { ["Flyouts"] = "*FlyoutDirection flyoutArrowStyle flyoutStackCounts" },
        special = {
            ["Look"] = "styleSpecialButtons hideSpecialArtwork",
            ["Text"] = "specialKeybind specialKeybindSize specialCooldownSize",
        },
        keyAudit = { ["Review"] = "keyAudit:onlyIssues" },
        autoUprank = { ["New spell ranks"] = "autoUprank:reviewRanksOnly autoUprank:replaceLowerRanks "
            .. "autoUprank:report autoUprank:exceptSpellIDs" },
    },
}
-- The parts one client lacks (registry client): Auto-uprank is WoW Forever's (the last home), the rotation
-- recommendation Retail's (the last part of Highlights).
local data = P.ActionBarsHomesData
if P.Suite.Client.isForever then
    data.rules.flyouts.Flyouts = data.rules.flyouts.Flyouts .. " flyoutSpellCounts"
    table.remove(data.homes[4].parts)
    data.rules.assist = nil
else
    table.remove(data.homes)
    data.rules.autoUprank = nil
end
