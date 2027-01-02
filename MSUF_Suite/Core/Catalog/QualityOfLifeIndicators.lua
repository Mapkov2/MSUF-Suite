local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local Number, Bool, Choice, String = B.Number, B.Bool, B.Choice, B.String

-- This catalog can also load by itself for the experience bar.
if NS.SuiteCatalog.cursorEffects then
    local rules = NS.SuiteCatalog.cursorEffects.rules
    local styles = { "Filled circle", "Arc" }
    local function HighlightColor()
        return NS.RGB(NS.Suite.Config("cursorEffects").color)
    end
    B.Add("cursorEffects", Number("ringOpacity", "Ring opacity (%)", 100, 5, 100, 5), "cursor_effects", "Pointer highlight")
    rules.ringThickness.requiresChoice = { key = "ringShape", values = { true, true, true } }
    rules.ringOpacity.requiresChoice = rules.ringThickness.requiresChoice
    B.Section("cursorEffects", "cursor_effects", "Pointer highlight", {
        Bool("contrastRing", "Add light and dark ring edges", false),
        Number("idleDelay", "Hide ring and dot when still (seconds, 0 = off)", 0, 0, 10, .25),
        Choice("clickPulse", "Click pulse", 1, { "Off", "Left button", "Right button", "Both buttons" }),
        Bool("pulseWorld", "Only pulse over the game world", true),
        B.Color("pulseLeft", "Left click color", "58d6ff"),
        B.Color("pulseRight", "Right click color", "ffbc53"),
    })
    rules.contrastRing.requiresChoice = rules.ringThickness.requiresChoice
    rules.pulseLeft.requiresChoice = { key = "clickPulse", values = { [2] = true, [4] = true } }
    rules.pulseRight.requiresChoice = { key = "clickPulse", values = { [3] = true, [4] = true } }
    rules.pulseWorld.requiresChoice = { key = "clickPulse", values = { [2] = true, [3] = true, [4] = true } }
    B.Section("cursorEffects", "cursor_effects", "Pointer highlight", {
        Choice("dotStyle", "Center dot style", 1, { "Filled circle", "Ring" }),
        Number("dotThickness", "Dot thickness", 2, 1, 10),
        Number("dotOpacity", "Dot opacity (%)", 100, 5, 100, 5),
        B.Color("dotColor", "Center dot color", "", HighlightColor),
    }, { enableKey = "showDot" })
    rules.dotThickness.requiresChoice = { key = "dotStyle", values = { [2] = true } }
    B.Section("cursorEffects", "cursor_progress", "Progress inside the ring", {
        Choice("castStyle", "Cast style", 1, styles),
        Number("castSize", "Cast size", 0, 0, 120),
        Number("castThickness", "Cast thickness", 2, 1, 10),
        Number("castOpacity", "Cast opacity (%)", 75, 5, 100, 5),
        Number("castEdgeScale", "Cast edge size (%)", 100, 25, 300, 5),
        B.Color("castColor", "Cast color", "59ccff"),
    }, { enableKey = "showCast" })
    rules.castThickness.requiresChoice = { key = "castStyle", values = { [2] = true } }
    rules.castEdgeScale.enableKey = "castSpark"
    B.Section("cursorEffects", "cursor_progress", "Progress inside the ring", {
        Bool("gcdOutside", "GCD outside"),
        Choice("gcdStyle", "GCD style", 1, styles),
        Number("gcdThickness", "GCD thickness", 2, 1, 10),
        Number("gcdCursorSize", "GCD size", 0, 0, 120),
        Number("gcdCursorOpacity", "GCD opacity (%)", 100, 5, 100, 5),
        B.Color("gcdColor", "GCD color", "f5c45e"),
    }, { enableKey = "showGCD" })
    -- A single position selector writes the two flags. Preserve the existing
    -- detached flag so old profiles retain their freely positioned circle.
    rules.gcdOutside.hidden = true
    rules.gcdStyle.disabledBy = "gcdOutside"
    rules.gcdThickness.requiresChoice = { key = "gcdStyle", orKey = "gcdOutside", values = { [2] = true, [true] = true } }
    rules.gcdCursorSize.disabledBy, rules.gcdCursorOpacity.disabledBy = "gcdDetached", "gcdDetached"
    B.Section("cursorEffects", "cursor_trail", "Mouse trail", {
        Choice("trailStyle", "Trail style", 1, { "Dots", "Light streak" }),
        Number("trailOpacity", "Trail opacity (%)", 100, 5, 100, 5),
        Number("trailWidth", "Trail width", 16, 4, 48),
        Number("trailDuration", "Fade time (ms)", 150, 50, 250, 10),
        B.Color("trailColor", "Trail color", "9bdcff"),
        Number("trailDotSize", "Trail dot size", 0, 0, 32),
        Number("trailDotSpacing", "Dot spacing (%)", 100, 25, 300, 5),
        B.Color("trailDotColor", "Trail dot color", "", HighlightColor),
    }, { enableKey = "showTrail" })
    local ribbon = { key = "trailStyle", values = { [2] = true } }
    for _, key in ipairs({ "trailWidth", "trailDuration", "trailColor" }) do
        rules[key].requiresChoice = ribbon
    end
    local dots = { key = "trailStyle", values = { true } }
    for _, key in ipairs({ "trailDotSize", "trailDotSpacing", "trailDotColor" }) do
        rules[key].requiresChoice = dots
    end
end

-- On-screen Quality of Life indicators, each with its own Edit Mode element:
-- the experience bar, the Innervate cue, the durability warning, battle
-- resurrection charges and the Skyriding HUD. This file loads right after
-- QualityOfLife.lua, so the module order stays the same.

-- The XP display shares the Quality of Life addon but has its own independent
-- profile switch, runtime and Edit Mode element.
B.Module("xpBar", {
    title = "Experience Bar",
    description = "Movable experience bar with rested XP, session gain, XP per hour and time to level.",
    optIn = true, page = "suite_qualityOfLife",
    editElement = "experience",
})
-- The XP bar paints its own palette, including custom text and border colors.
NS.SuiteCatalog.xpBar.look = { key = "look", global = true }
B.Section("xpBar", "xp_bar", "Experience Bar", {
    Choice("look", "Style", NS.Client.isForever and 3 or 2,
        { "Midnight Blue", "Midnight Dark", "MSUF Forever", "Custom", "Clean Modern", "Class Style" }),
    Choice("displayStyle", "Bar layout", 4, { "Framed", "Minimal", "Segmented", "Single row" }),
    -- Experience is the bar as it always was. The others replace its hide at
    -- the level cap (hideAtMax) and, with "Hide all Blizzard progress bars",
    -- Blizzard's own reputation and honor bars.
    Choice("track", "Track", 1, { "Experience", "Reputation", "Honor", "Automatic" }),
    Number("width", "Bar width", 400, 220, 800, 5),
    Number("height", "Bar height", 18, 8, 40),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    B.Tooltip(Number("layer", "MSUF layer", -1, -1, 30), "Auto or 1-30."),
    Bool("hideBlizzard", "Hide Blizzard experience bar", true),
    Bool("hideBlizzardTracking", "Hide all Blizzard progress bars", true),
    Number("borderSize", "Outline thickness", 1, 0, 4),
    Bool("separateTextColor", "Use a separate XP text color", false),
    B.Color("customText", "XP text color", "ffffff"),
    Bool("showSegments", "Show XP bar divisions", false),
    Bool("showRested", "Show rested XP", true),
    Bool("showSession", "Show session XP", false),
    Bool("showRate", "Show XP per hour", false),
    Bool("showETA", "Show time to level", false),
    Bool("showLevelTime", "Show time played this level", false),
    Bool("hideAtMax", "Hide at maximum level", true),
    Bool("showOnGain", "Show only on XP gain", false),
    Number("displaySeconds", "Display time (seconds)", 4, 2, 20),
    Number("fadeIn", "Fade in (seconds)", .25, 0, 2, .05),
    Number("fadeOut", "Fade out (seconds)", .6, 0, 2, .05),
    Choice("point", "Anchor on screen", 2, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", -24, -3000, 3000),
    -- The Custom style (choice 4) paints these.
    B.Color("customFill", "Custom style: bar color", "6fc3a0"),
    B.Color("customRested", "Custom style: rested color", "6c8fd6"),
    B.Color("customPanel", "Custom style: background color", "111820"),
    B.Color("customBorder", "Custom style: border and text color", "aab8c4"),
})

NS.SuiteCatalog.xpBar.rules.customText.requiresChoice = { key = "look", values = { [4] = true } }
NS.SuiteCatalog.xpBar.rules.customText.enableKey = "separateTextColor"
NS.SuiteCatalog.xpBar.rules.hideBlizzardTracking.enableKey = "hideBlizzard"

-- Blizzard draws reputation, honor and house favor in the place and look of its experience bar, so hiding that
-- one alone still left a Blizzard bar. An untouched second switch moves to on once; a chosen one stays.
function NS.MigrateBlizzardBars(modules, db)
    local xp = modules.xpBar
    if type(xp) ~= "table" then return end
    local state = type(db.moduleState) == "table" and db.moduleState.xpBar
    local edited = type(state) == "table" and type(state.edited) == "table" and state.edited
    local choseXP = edited and edited.hideBlizzard == true
    local choseTracking = edited and edited.hideBlizzardTracking == true
    -- Tracking used to hide the whole strip on its own. A lone XP opt-out takes precedence.
    if xp.hideBlizzardTracking == true and (choseTracking or not choseXP) then xp.hideBlizzard = true end
    if not choseTracking then xp.hideBlizzardTracking = true end
end

B.Add("xpBar", Bool("foreverOptimizer", "Forever XP Optimizer", false), "xp_bar", "Experience Bar",
    { hidden = not NS.Client.isForever })

-- The native player aura buttons keep Blizzard ownership and interactions.
B.Module("playerAuras", {
    title = "Player aura layout", description = "Style native player buffs and debuffs beside the minimap.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    prepareConfig = function(config)
        -- Existing profiles used the buff dimensions for both rows.
        config.debuffIconWidth = config.debuffIconWidth or config.iconWidth
        config.debuffIconHeight = config.debuffIconHeight or config.iconHeight
    end,
})
B.Section("playerAuras", "player_auras", "Player aura layout", {
    Number("iconWidth", "Buff icon width", 52, 16, 100),
    Number("iconHeight", "Buff icon height", 26, 12, 100),
    Number("debuffIconWidth", "Debuff icon width", 52, 16, 100),
    Number("debuffIconHeight", "Debuff icon height", 26, 12, 100),
    -- The icon artwork cut from each side (7: the crop this layout always had).
    Number("iconZoom", "Icon zoom (%)", 7, 0, 30),
    Number("perRow", "Icons per row", 12, 1, 32),
    Bool("growRight", "Fill aura rows from left to right", false),
    Number("spacing", "Icon spacing", 4, 0, 30),
    Number("rowSpacing", "Row spacing", 8, 0, 40),
    Bool("anchorToScreen", "Anchor player auras to the top right of the screen", false),
    -- By default both rows still follow the top left of the minimap.
    Number("x", "Horizontal position", -12, -4000, 4000),
    Number("y", "Vertical position", 0, -3000, 3000),
    -- The debuff row's offsets from the buff row (offset: downwards); MSUF
    -- Edit Mode's debuff mover drags both, also above the buffs.
    Number("debuffOffset", "Debuff row offset", 80, -3000, 3000),
    Number("debuffX", "Debuff horizontal offset", 0, -4000, 4000),
    Bool("showDuration", "Show aura duration", true),
    Choice("timerAnchor", "Timer anchor", 1, { "Bottom left", "Center" }),
    Number("borderSize", "Outline thickness", 2, 0, 4),
    String("borderTexture", "Border texture", "SOLID", 260),
    B.Color("borderColor", "Outline color", "000000"),
    B.Font("font", "Font"),
    Number("fontSize", "Text size", 16, 8, 30),
    Number("debuffTimerTextSize", "Debuff timer size (0 = shared)", 0, 0, 40),
    B.Color("timerColor", "Timer color", "ffffff"),
    B.Color("countColor", "Stack color", "ffffff"),
    -- MSUF's icon skins of the Icon Skins page rows "Buffs" and "Debuffs".
    Bool("customEnchantBorder", "Style temporary weapon enchants separately", false),
    B.Color("enchantColor", "Weapon enchant border color", "b67aff"),
    Number("enchantOpacity", "Weapon enchant border opacity (%)", 100, 0, 100, 5),
    String("buffSkin", "Icon skin", "DEFAULT", 64),
    String("debuffSkin", "Icon skin", "DEFAULT", 64),
})
B.TextStyle("playerAuras", "player_auras", "Player aura layout", 100)
NS.SuiteCatalog.playerAuras.rules.timerColor.enableKey = "showDuration"
NS.SuiteCatalog.playerAuras.rules.timerAnchor.enableKey = "showDuration"
NS.SuiteCatalog.playerAuras.rules.borderTexture.border = "style" -- MSUF's border styles, not a SharedMedia name
NS.SuiteCatalog.playerAuras.rules.enchantColor.enableKey = "customEnchantBorder"
NS.SuiteCatalog.playerAuras.rules.enchantOpacity.enableKey = "customEnchantBorder"
NS.SuiteCatalog.playerAuras.rules.buffSkin.hidden = true
NS.SuiteCatalog.playerAuras.rules.debuffSkin.hidden = true

-- MSUF's icon skins on Blizzard's player buffs and debuffs at Blizzard's own
-- size and layout. The choices stay Player aura layout's (that module paints
-- them while on), so this one applies right after it (follows).
B.Module("playerAuraSkins", {
    title = "Player aura skins",
    description = "MSUF's icon skins on Blizzard's player buffs and debuffs, at Blizzard's size and layout.",
    optIn = true, page = "suite_qualityOfLife", follows = "playerAuras",
})

-- Incoming whispers are only a cue: chat text can be secret in combat, so
-- this feature never tries to infer whether a message requests Innervate.
B.Module("innervateCue", {
    title = "Innervate whisper cue",
    description = "Alert a Druid to combat whispers while Innervate may be ready.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Innervate whisper cue is available only in Retail" end
        local _, class = UnitClass("player")
        if not NS.Public(class) or class ~= "DRUID" then return false, "Available only to Druids" end
        return true
    end,
    editElement = "alert",
})
B.Section("innervateCue", "innervate_cue", "Innervate whisper cue", {
    B.Font("font", "Font"),
    B.Color("textColor", "Header text color", "", function()
        return NS.RGB(NS.QoLCardPalette.Style(NS.Suite.Config("innervateCue")).text)
    end),
    B.Color("subtitleColor", "Subtitle", "", function()
        return NS.RGB(NS.QoLCardPalette.Style(NS.Suite.Config("innervateCue")).muted)
    end),
    Bool("openWorld", "Alert in the open world", true),
    Bool("party", "Alert in dungeons, delves and PvP", true),
    Bool("raid", "Alert in raids", true),
    Bool("sound", "Play a warning sound", true),
    Bool("highlightTarget", "Outline preferred target's MSUF group frame", true),
    String("targetName", "Preferred target (Name or Name-Realm)", "", 100),
    Number("duration", "Alert duration (seconds)", 4, 2, 10),
    Number("width", "Alert width", 280, 180, 500),
    Number("height", "Alert height", 54, 44, 90),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    Choice("point", "Anchor on screen", 5, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", 180, -3000, 3000),
})
B.TextStyle("innervateCue", "innervate_cue", "Innervate whisper cue")
NS.SuiteCatalog.innervateCue.rules.targetName.enableKey = "highlightTarget"
-- Another player's name stays out of shared profiles, like mail recipients.
NS.SuiteCatalog.innervateCue.rules.targetName.personal = true

-- The warning reads equipped durability only when its events fire. Its own
-- position is stored in the active Suite profile and exposed to MSUF Edit Mode.
B.Module("durabilityAlert", {
    title = "Low durability warning",
    description = "Show a movable warning when your gear needs repair.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    editElement = "warning",
})
B.Section("durabilityAlert", "durability_warning", "Low durability warning", {
    Number("threshold", "Warn below (%)", 40, 1, 99),
    Bool("sound", "Play a warning sound"),
    Bool("textOnly", "Text only"),
    Bool("valueOnly", "Value only"),
    B.Font("font", "Font"),
    B.Color("textColor", "Header text color", "ffb394"),
    B.Color("valueColor", "Value text color", "ff5c54"),
    Number("backgroundOpacity", "Background opacity (%)", 92, 0, 100),
    Number("borderOpacity", "Border opacity (%)", 90, 0, 100),
    Number("width", "Warning width", 250, 180, 500),
    Number("height", "Warning height", 62, 56, 90),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    Choice("point", "Anchor on screen", 5, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", 180, -3000, 3000),
})

B.TextStyle("durabilityAlert", "durability_warning", "Low durability warning")
NS.SuiteCatalog.durabilityAlert.rules.textColor.disabledBy = "valueOnly"
NS.SuiteCatalog.durabilityAlert.rules.backgroundOpacity.disabledBy = "textOnly"
NS.SuiteCatalog.durabilityAlert.rules.borderOpacity.disabledBy = "textOnly"

-- Blizzard owns the shared charge countdown for keystones and encounters
-- with a shared resurrection limit.
local battleRes = B.Module("battleRes", {
    title = "Battle resurrection",
    description = "Show available shared battle resurrections and the next recharge in Mythic+ and raid encounters.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Shared battle resurrection charges are available only in Retail" end
        return true
    end,
    editElement = "charges",
})
B.Section("battleRes", "battle_res", "Battle resurrection", {
    Bool("textOnly", "Text only"),
    Choice("textFormat", "Format", 1, { "Default", "With label" }),
    Choice("visibility", "Visibility", 1, { "Automatic", "Always" }),
    B.Font("font", "Font"),
    Number("fontSize", "Font size", 11, 8, 24),
    B.Color("textColor", "Timer color", "ffffff"),
    Bool("glossEnabled", "Glossy icons"),
    Number("glossStrength", "Gloss strength (%)", 50, 0, 100, 5),
    Number("width", "Display width", 146, 60, 350),
    Number("height", "Display height", 44, 14, 80),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    Choice("anchorTarget", "Attach to", 1, { "Screen", "Chat" }),
    Choice("point", "Anchor on screen", 5, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", 120, -3000, 3000),
})

NS.SuiteCatalog.battleRes.rules.glossStrength.enableKey = "glossEnabled"
B.TextStyle("battleRes", "battle_res", "Battle resurrection")
for _, key in ipairs({ "textFormat", "font", "fontSize", "textColor", "fontOutline", "fontRendering", "fontShadow" }) do
    battleRes.rules[key].enableKey = "textOnly"
end
-- MSUF Edit Mode's popup sets X and Y; the rules stay for the movers, profile import and undo.
-- The screen anchor keeps its row: the popup does not offer it. Battle resurrection's X and Y are fields
-- under its preview already (BattleResEditor.lua), not rows.
for _, id in ipairs({ "innervateCue", "durabilityAlert" }) do
    NS.SuiteCatalog[id].rules.x.hidden, NS.SuiteCatalog[id].rules.y.hidden = true, true
end

local battleResAnchors = { "Default position" }
for _, label in ipairs(NS.AnchorLabels) do battleResAnchors[#battleResAnchors + 1] = label end

-- The editor and the display share the layer keys. Empty media selections
-- inherit the original appearance, and zero dimensions follow the card.
battleRes.layers = {
    { "background", "Background", {
        Number("backgroundOpacity", "Background opacity (%)", 92, 0, 100),
        B.Texture("backgroundTexture", "Background texture"),
        B.Tooltip(Number("backgroundWidth", "Width", 0, 0, 350), "0 = automatic."),
        B.Tooltip(Number("backgroundHeight", "Height", 0, 0, 180), "0 = automatic."),
    } },
    { "border", "Border", {
        Number("borderOpacity", "Border opacity (%)", 95, 0, 100),
        B.Texture("borderTexture", "Border texture"),
        B.Tooltip(Number("borderWidth", "Width", 0, 0, 350), "0 = automatic."),
        B.Tooltip(Number("borderHeight", "Height", 0, 0, 180), "0 = automatic."),
        Number("borderThickness", "Border thickness", 1, 1, 12),
    } },
    { "icon", "Icon", {
        Number("iconSize", "Icon size", 38, 8, 100),
        B.Tooltip(B.String("iconTexture", "Icon texture path or file ID", "", 260), "Leave blank to use the spell icon."),
    } },
    { "title", "Title", { Number("titleSize", "Font size", 11, 6, 48), B.Font("titleFont", "Font") } },
    { "count", "Charges", {
        Choice("countPoint", "Position in card", 1, battleResAnchors),
        B.Tooltip(Number("countSize", "Font size", 0, 0, 48), "0 = automatic."),
        B.Font("countFont", "Font"),
    } },
    { "maximum", "Maximum charges", {
        Choice("maximumPoint", "Position in card", 1, battleResAnchors),
        Number("maximumSize", "Font size", 12, 6, 48),
        B.Font("maximumFont", "Font"),
    } },
    { "timer", "Recharge timer", {
        Choice("timerPoint", "Position in card", 1, battleResAnchors),
        Number("timerSize", "Timer size (%)", 100, 40, 250),
        Bool("timerSwipe", "Cooldown swipe", true),
        B.Texture("timerTexture", "Cooldown swipe texture"),
    } },
}

-- The layers of a preview element editor (MSUF_Suite_Options/Pages/
-- QoLLayerEditor.lua), each in a section of its own: a <key>Shown switch
-- (layer.shown = false starts it off), the <key>X/<key>Y offsets within
-- range unless layer.fixed, then the layer's own rules.
function NS.AddQoLLayers(id, prefix, layers, rangeX, rangeY)
    for _, layer in ipairs(layers) do
        local key, label, extras = unpack(layer)
        local rules = { Bool(key .. "Shown", "Show element", layer.shown ~= false) }
        if not layer.fixed then
            rules[2] = Number(key .. "X", "Horizontal position", 0, -rangeX, rangeX)
            rules[3] = Number(key .. "Y", "Vertical position", 0, -rangeY, rangeY)
            -- Every layer's offsets share their labels: search tells them apart by the layer.
            rules[2].searchSection, rules[3].searchSection = label, label
        end
        for _, rule in ipairs(extras) do rules[#rules + 1] = rule end
        layer.rules, layer.section = rules, prefix .. key
        B.Section(id, layer.section, label, rules)
    end
end
for _, layer in ipairs(battleRes.layers) do
    local key, label, rules = unpack(layer)
    if key == "title" or key == "count" or key == "maximum" then
        local function Add(rule)
            rule.searchSection = label
            rules[#rules + 1] = rule
        end
        Add(B.Color(key .. "Color", label, "", function()
            local style = NS.QoLCardPalette.Style(NS.Suite.Config("battleRes"))
            return NS.RGB(key == "count" and style.text or style.muted)
        end))
        B.AddTextStyle(Add, key)
    end
end
NS.AddQoLLayers("battleRes", "battle_res_", battleRes.layers, 160, 120)
-- Without the swipe the recharge shows only Blizzard's countdown numbers.
NS.SuiteCatalog.battleRes.rules.timerTexture.enableKey = "timerSwipe"
-- Text only draws the charges and the time alone.
for _, key in ipairs({ "timerSwipe", "timerTexture", "glossEnabled", "glossStrength" }) do
    NS.SuiteCatalog.battleRes.rules[key].disabledBy = "textOnly"
end
for _, layer in ipairs(battleRes.layers) do
    if layer[1] ~= "count" and layer[1] ~= "timer" then
        for _, rule in ipairs(layer.rules) do rule.disabledBy = "textOnly" end
    end
end

-- The flight HUD is Retail-only and remains dormant until explicitly enabled.
B.Module("skyriding", {
    title = "Skyriding HUD",
    description = "Movable MSUF flight display for speed, Vigor, Second Wind and Whirling Surge.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Skyriding is available only in Retail" end
        return true
    end,
    editElement = "flight",
})
NS.SkyridingLookPresets = {
    [1] = { panelColor = "0a1220", borderColor = "41627a", trackColor = "102033",
        accentColor = "57c7df", windColor = "558bdd", textColor = "f4f7fb",
        mutedColor = "aab5c2", thrillColor = "d8b66a" },
    [2] = { panelColor = "151719", borderColor = "575b58", trackColor = "202326",
        accentColor = "b9ab86", windColor = "8b9cb2", textColor = "e9e9e4",
        mutedColor = "b9bdb9", thrillColor = "e2c57c" },
    [3] = { panelColor = "14181b", borderColor = "9f8960", trackColor = "20272a",
        accentColor = "d8b66a", windColor = "668db8", textColor = "f4f3eb",
        mutedColor = "d4dce2", thrillColor = "f0d284" },
    [5] = { panelColor = "101010", borderColor = "333333", trackColor = "191919",
        accentColor = "e6ecf2", windColor = "b7c2cd", textColor = "f5f5f5",
        mutedColor = "bfc4c9", thrillColor = "e6ecf2" },
}
NS.SkyridingLookPresets[6] = B.ClassPreset(NS.SkyridingLookPresets[5], { borderColor = "border", accentColor = "accent" })
NS.SkyridingLookVisualKeys = {
    panelColor = true, borderColor = true, trackColor = true, accentColor = true,
    windColor = true, textColor = true, mutedColor = true, thrillColor = true,
    panelOpacity = true, trackOpacity = true, borderSize = true,
}
NS.SuiteCatalog.skyriding.look = {
    key = "look", presets = NS.SkyridingLookPresets, visualKeys = NS.SkyridingLookVisualKeys,
    custom = 4, global = true,
}
local initialSky = NS.SkyridingLookPresets[1]
B.Section("skyriding", "flight_hud", "Skyriding HUD", {
    Choice("look", "Style", 1, { "Midnight Blue", "Midnight Dark", "MSUF Forever", "Custom", "Clean Modern", "Class Style" }),
    Choice("displayStyle", "HUD layout", 1, { "Framed", "Minimal" }),
    Number("width", "HUD width", 350, 220, 600, 5),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    Bool("airborneOnly", "Show only while airborne"),
    Bool("showSpeed", "Show speed and Thrill threshold", true),
    Bool("showVigor", "Show Vigor charges", true),
    Choice("vigorDisplay", "Vigor appearance", 1, { "Bars", "Blizzard gems" }),
    Number("gemScale", "Vigor gem scale (%)", 100, 50, 160, 5),
    Bool("chargeSound", "Sound when a Vigor charge refills"),
    Bool("showSecondWind", "Show Second Wind charges", true),
    Bool("showWhirlingSurge", "Show Whirling Surge cooldown", true),
    Number("speedMax", "Speed bar maximum (%)", 1200, 500, 2000, 50),
    Number("thrillSpeed", "Thrill speed (%)", 830, 300, 1500, 10),
    Choice("point", "Anchor on screen", 5, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", -145, -3000, 3000),
})
B.Section("skyriding", "flight_typography", "Text and bars", {
    B.Font("font", "Font"),
    Number("fontSize", "Font size", 11, 9, 18),
    Choice("fontOutline", "Text outline", 1, { "None", "Outline", "Thick outline" }),
    Choice("fontRendering", "Font rendering", 3, { "Smooth", "Sharp / pixel", "Slug" }),
    Bool("fontShadow", "Text shadow"),
    Number("fontShadowOpacity", "Shadow opacity (%)", 100, 20, 100, 5),
    Choice("fontShadowDistance", "Shadow distance", 1, { "1", "2" }),
    B.Texture("barTexture", "Bar texture"),
    Bool("glossEnabled", "Glossy bars"),
    Number("glossStrength", "Gloss strength (%)", 50, 0, 100, 5),
    Number("barHeight", "Bar height", 10, 6, 18),
    Number("vigorHeight", "Vigor bar height (0 inherits)", 0, 0, 32),
    Number("windHeight", "Second Wind bar height (0 inherits)", 0, 0, 32),
    Number("speedHeight", "Speed bar height (0 inherits)", 0, 0, 32),
    Bool("surgeAutoSize", "Whirling Surge icon follows Vigor height", true),
    Number("surgeSize", "Whirling Surge icon size", 28, 12, 64),
    Number("speedTextX", "Speed value X offset", 0, -300, 300),
    Number("speedTextY", "Speed value Y offset", 0, -100, 100),
    Number("rowGap", "Space between rows", 0, 0, 12),
})
NS.SuiteCatalog.skyriding.rules.glossStrength.enableKey = "glossEnabled"
NS.SuiteCatalog.skyriding.rules.font.defaultLabel = "MSUF global font (default)"
B.LinkFontShadow(NS.SuiteCatalog.skyriding.rules)
B.Section("skyriding", "flight_colors", "Colors and panel", {
    B.Color("panelColor", "Panel color", initialSky.panelColor),
    Number("panelOpacity", "Panel opacity (%)", 94, 0, 100),
    B.Texture("panelTexture", "Panel texture"),
    B.Color("borderColor", "Border color", initialSky.borderColor),
    Number("borderSize", "Border thickness", 1, 0, 3),
    B.Color("trackColor", "Empty bar color", initialSky.trackColor),
    Number("trackOpacity", "Empty bar opacity (%)", 100, 0, 100),
    B.Texture("trackTexture", "Track texture"),
    B.Color("accentColor", "Vigor and speed color", initialSky.accentColor),
    B.Color("windColor", "Second Wind color", initialSky.windColor),
    B.Color("thrillColor", "Thrill speed color", initialSky.thrillColor),
    B.Color("textColor", "Value text color", initialSky.textColor),
    B.Color("mutedColor", "Label text color", initialSky.mutedColor),
})
NS.SuiteCatalog.skyriding.rules.speedMax.enableKey = "showSpeed"
B.SurfaceGradient("skyriding", "flight_colors", "Colors and panel", { requiresChoice = { key = "displayStyle", values = { [1] = true } } })
NS.SuiteCatalog.skyriding.rules.panelTexture.requiresChoice = { key = "displayStyle", values = { [1] = true } }
NS.SuiteCatalog.skyriding.rules.thrillSpeed.enableKey = "showSpeed"

for _, entry in ipairs({
    { "combatPetStatus", "pet_status", "Pet status warning" },
    { "combatMovementCue", "movement_cue", "Movement ability cue" },
    { "burningRushCue", "burning_rush_cue", "Burning Rush cue" },
    { "loadoutReminder", "loadout_reminder", "When to remind" },
    { "lootToastFilter", "filtered_loot", "Filtered Loot Notice" },
    { "innervateCue", "innervate_cue", "Innervate whisper cue" },
    { "durabilityAlert", "durability_warning", "Low durability warning" },
    { "battleRes", "battle_res", "Battle resurrection" },
}) do
    NS.AddQoLVisualStyle(entry[1], entry[2], entry[3])
end
