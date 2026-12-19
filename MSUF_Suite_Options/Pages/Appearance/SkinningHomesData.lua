local _, P = ...
-- Each registry part stays selectable, including checklist groups and the preview grips.
local data = { homes = {
    { key = "skin", label = "Whole style", sub = "Style, palette, motion",
        parts = { "skin" }, switch = "skin", sections = {
            "+Style",
            "Accent colors",
            "Status colors",
            "+Blizzard windows",
            "+Addon windows",
        } },
    { key = "window", label = "Window", sub = "Corners, outline, focus",
        parts = { "window" }, sections = {
            "+Corners",
            "Outline",
            "Opening and focus",
        } },
    { key = "material", label = "Glass and surfaces", sub = "Colors, opacity, shading",
        parts = { "material" }, sections = {
            "+Opacity",
            "Shading",
            "Background colors",
            "Border colors",
        } },
    { key = "titleButtons", label = "Title", sub = "Window buttons, symbols",
        parts = { "titleButtons" }, sections = {
            "+Window buttons",
            "Button surface",
            "Close button colors",
        } },
    { key = "buttons", label = "Buttons and tabs", sub = "Shape, hover, selection",
        parts = { "buttons" }, sections = {
            "+Shape and hover",
            "Button colors",
            "Hover and selection",
        } },
    { key = "controls", label = "Fields and arrows", sub = "Inputs, checkmarks, arrows",
        parts = { "controls" }, sections = {
            "+Fields",
            "Arrows",
        } },
    { key = "grip", label = "Resize grip", sub = "Grip style",
        parts = { "grip" }, sections = {
            "+Style",
        } },
    { key = "menus", label = "Menus and dropdowns", sub = "Opening, dimming, color",
        parts = { "menus" }, sections = {
            "+Menus",
        } },
    { key = "lists", label = "Rows and lists", sub = "Scrolling, bounce",
        parts = { "lists" }, sections = {
            "+Scrolling",
        } },
    { key = "text", label = "Text colors", sub = "Text, titles, values",
        parts = { "text" }, sections = {
            "+Text and values",
        } },
    { key = "fonts", label = "Fonts", sub = "Typeface, chat, quests",
        parts = { "fonts" }, sections = {
            "+Font",
            "Apply to",
        } },
    { key = "itemIcons", label = "Item icons", sub = "Border, quality color",
        parts = { "itemIcons" }, sections = {
            "+Border",
        } },
    { key = "microBar", label = "Micro menu", sub = "Style, layout, visibility",
        parts = { "microBar" }, switch = "microBar", sections = {
            "+Style",
            "Layout",
            "Anchors",
            "Bar colors",
            "Visibility",
        } },
    { key = "microButtons", label = "Micro menu buttons", sub = "Background, hover",
        parts = { "microButtons" }, sections = {
            "+Buttons",
            "Colors",
        } },
    { key = "microIcons", label = "Micro menu icons", sub = "Artwork, tint, opacity",
        parts = { "microIcons" }, sections = {
            "+Icons",
            "Opacity",
            "Colors",
        } },
    { key = "categories", label = "Window categories", sub = "Character, bags, merchants",
        parts = { "categories" }, sections = {
            "+Categories",
        } },
    { key = "windows", label = "Windows", sub = "Spellbook, chat, settings",
        parts = { "windows" }, sections = {
            "+Windows",
        } },
    { key = "worldMap", label = "World Map and Quest Log", sub = "Quest list layout",
        parts = { "worldMap" }, switch = "worldMap", sections = {
            "+Quest list",
        } },
    { key = "damageMeter", label = "Damage meter", sub = "Windows, rows, details",
        parts = { "damageMeter" }, switch = "damageMeter", sections = {
            "+Damage meter",
        } },
    { key = "bnetToast", label = "Battle.net toast", sub = "Style, position, font",
        parts = { "bnetToast" }, switch = "bnetToast", sections = {
            "+Style",
            "Position",
            "Font",
            "Shadow",
        } },
    { key = "addons", label = "Supported addons", sub = "Ace, Spoken, RestedXP",
        parts = { "addons" }, sections = {
            "+Supported addons",
        } },
}, rules = {
    skin = {
        ["Style"] = "skin:theme.look skin:theme.preset skin:suiteEnabled skin:theme.reduceMotion",
        ["Accent colors"] = "skin:color.blue skin:color.accent skin:color.accentBright skin:color.accentAlt",
        ["Status colors"] = "skin:color.success skin:color.warning skin:color.danger",
        ["Blizzard windows"] = "skin:enabled.windows skin:skins.blizzardWindows skin:windowControls.enabled",
        ["Addon windows"] = "skin:addonSkins.registered skin:addonSkins.enabled skin:addonSkins.discovered",
    },
    window = {
        ["Corners"] = "skin:geometry.family skin:geometry.radius skin:geometry.roundWindows skin:geometry.windowRadius",
        ["Outline"] = "skin:geometry.border skin:theme.windowOutline skin:theme.windowOutlineMatchTooltip"
            .. " skin:color.windowOutline",
        ["Opening and focus"] = "skin:theme.windowAnimations skin:theme.windowFocusDimming",
    },
    material = {
        ["Opacity"] = "skin:theme.solidSurfaces skin:theme.shellOpacity skin:theme.panelOpacity skin:theme.controlOpacity"
            .. " skin:theme.borderOpacity",
        ["Shading"] = "skin:theme.materialDepth skin:theme.gradient skin:theme.gradientDirection skin:theme.gradientStrength",
        ["Background colors"] = "skin:color.background skin:color.ink skin:color.surface skin:color.raised skin:color.card",
        ["Border colors"] = "skin:color.rim skin:color.border skin:color.borderSoft",
    },
    titleButtons = {
        ["Window buttons"] = "skin:icons.windowActions.style skin:icons.windowActions.closeStyle skin:icons.windowActions.glyphMode"
            .. " skin:icons.windowActions.weight skin:icons.windowActions.opacity",
        ["Button surface"] = "skin:icons.windowActions.surfaceShape skin:icons.windowActions.surfaceRadius"
            .. " skin:icons.windowActions.surfaceInset",
        ["Close button colors"] = "skin:color.blizzardClose skin:color.blizzardClosePressed skin:color.blizzardCloseHover"
            .. " skin:color.blizzardCloseDisabled",
    },
    buttons = {
        ["Shape and hover"] = "skin:geometry.controlShape skin:theme.hoverStyle skin:theme.hoverIntensity",
        ["Button colors"] = "skin:color.buttonFill skin:color.buttonFillAlt skin:color.buttonBorder",
        ["Hover and selection"] = "skin:color.hover skin:color.pressed skin:color.active",
    },
    controls = {
        ["Fields"] = "skin:color.input skin:color.checkmark",
        ["Arrows"] = "skin:color.blizzardArrow skin:color.blizzardExpand skin:color.blizzardExpandPressed"
            .. " skin:color.blizzardExpandHover",
    },
    grip = {
        ["Style"] = "skin:windowControls.gripStyle",
    },
    menus = {
        ["Menus"] = "skin:theme.menuAnimations skin:theme.dropdownDimming skin:color.popup",
    },
    lists = {
        ["Scrolling"] = "skin:theme.smoothScrolling skin:theme.scrollEdgeBounce",
    },
    text = {
        ["Text and values"] = "skin:theme.readableValues skin:color.text skin:color.title skin:color.muted skin:color.dim"
            .. " skin:color.disabled skin:color.blizzardYellow",
    },
    fonts = {
        ["Font"] = "skin:font.enabled skin:font.face skin:font.path",
        ["Apply to"] = "skin:font.applyChat skin:font.includeSpecial",
    },
    itemIcons = {
        ["Border"] = "skin:theme.iconBorderStyle skin:theme.iconBorderThickness skin:theme.iconBorderPadding"
            .. " skin:theme.iconBorderOpacity skin:color.iconBorder",
    },
    microBar = {
        ["Style"] = "skin:icons.microMenu.preset skin:icons.microMenu.barFrame skin:icons.microMenu.barMaterial"
            .. " skin:icons.microMenu.barBackground skin:icons.microMenu.barBorder skin:icons.microMenu.shape"
            .. " skin:icons.microMenu.radius",
        ["Layout"] = "skin:icons.microMenu.layoutMode skin:icons.microMenu.orientation skin:icons.microMenu.buttonsPerLine"
            .. " skin:icons.microMenu.growth skin:icons.microMenu.spacing skin:icons.microMenu.padding",
        ["Anchors"] = "skin:icons.microMenu.layoutPoint skin:icons.microMenu.layoutRelativePoint",
        ["Bar colors"] = "skin:color.microBarFill skin:color.microBarFillAlt skin:color.microBarBorder",
        ["Visibility"] = "skin:icons.microMenu.visibility skin:icons.microMenu.loadHideInHousing"
            .. " skin:icons.microMenu.loadHideInCombat skin:icons.microMenu.loadHideInGroup"
            .. " skin:icons.microMenu.loadHideInInstance skin:icons.microMenu.loadHideInVehicle"
            .. " skin:icons.microMenu.loadHideMounted skin:icons.microMenu.loadHideNoTarget"
            .. " skin:icons.microMenu.loadHideOutOfCombat skin:icons.microMenu.loadHideOutOfCombatNoTarget"
            .. " skin:icons.microMenu.loadHideResting skin:icons.microMenu.loadHideSolo"
            .. " skin:icons.microMenu.loadHideStealthed skin:icons.microMenu.loadShowWhenInjured",
    },
    microButtons = {
        ["Buttons"] = "skin:icons.microMenu.buttonBackground skin:icons.microMenu.buttonBorder skin:icons.microMenu.hoverStyle",
        ["Colors"] = "skin:color.microButtonFill skin:color.microButtonFillAlt skin:color.microButtonBorder",
    },
    microIcons = {
        ["Icons"] = "skin:icons.microMenu.iconStyle skin:icons.microMenu.tint",
        ["Opacity"] = "skin:icons.microMenu.normalOpacity skin:icons.microMenu.hoverOpacity skin:icons.microMenu.pressedOpacity"
            .. " skin:icons.microMenu.disabledOpacity",
        ["Colors"] = "skin:color.microIcon skin:color.microIconHover skin:color.microIconPressed skin:color.microIconDisabled",
    },
    categories = {
        ["Categories"] = "skin:coverage.character skin:coverage.inventory skin:coverage.npc skin:coverage.quest"
            .. " skin:coverage.social skin:coverage.group skin:coverage.profession skin:coverage.economy"
            .. " skin:coverage.journal skin:coverage.map skin:coverage.calendar skin:coverage.utility"
            .. " skin:coverage.item-service skin:coverage.expansion skin:coverage.housing skin:coverage.hud"
            .. " skin:coverage.tutorial",
    },
    windows = {
        ["Windows"] = "skin:skins.colorPicker skin:skins.settings skin:skins.addonList skin:skins.gameMenu"
            .. " skin:skins.playerSpells skin:skins.encounterJournal skin:skins.chatFrames skin:skins.editMode"
            .. " skin:skins.communities",
    },
    worldMap = {
        ["Quest list"] = "skin:questLog.layout",
    },
    damageMeter = {
        ["Damage meter"] = "skin:hud.damageMeterWindows skin:hud.damageMeterRows skin:hud.damageMeterDetails",
    },
    bnetToast = {
        ["Style"] = "bnetToast:look bnetToast:opacity bnetToast:accent",
        ["Position"] = "bnetToast:point bnetToast:moved bnetToast:raise",
        ["Font"] = "bnetToast:suiteFont bnetToast:font bnetToast:fontOutline bnetToast:fontRendering",
        ["Shadow"] = "bnetToast:fontShadow bnetToast:fontShadowOpacity bnetToast:fontShadowDistance",
    },
    addons = {
        ["Supported addons"] = "skin:addonSkins.aceGUI skin:addonSkins.spoken skin:addonSkins.restedXP",
    },
} }

if P.Suite.Client.isForever then
    data.homes[#data.homes + 1] = { key = "spellLearning", label = "Spells to Learn", sub = "Trainer reminders",
        parts = { "spellLearning" }, switch = "spellLearning", sections = { "+Reminders" } }
    data.rules.spellLearning = { Reminders = "skin:foreverTrainerReminder" }
end

for _, entry in ipairs(P.Suite.AddonSkinDefinitions) do
    local part = P.SkinningRegistryData.AddonPart(entry.id)
    if part then
        local prefix = "skin:addonSkins.looks." .. entry.id .. "."
        data.homes[#data.homes + 1] = { key = part, label = entry.label, sub = "Font, window opacity",
            parts = { part }, switch = part, sections = { "+Window" } }
        data.rules[part] = { Window = prefix .. "nativeFont " .. prefix .. "softerWindow" }
    end
end

-- The palette is this page's content: its colors stay rows, not behind a section's ::: (EditorHomes).
data.palette = true
-- The front page is separate from the registry scopes. Defer their sections until a detail tab opens.
data.tabs = { "details", "Skinning" }
for _, home in ipairs(data.homes) do home.tab = "details" end
P.SkinningHomesData = data
