local _, P = ...
-- Each registry part stays selectable, including checklist groups and the preview grips.
local data = { homes = {
    { key = "skin", label = "Whole style", sub = "Style, palette, motion",
        parts = { "skin" }, switch = "skin", sections = {
            "+Style",
            "+Blizzard windows",
            "+Addon windows",
        } },
    -- Every Style color in one list by kind (owner 2026-12-19); the other homes keep their switches and sliders.
    { key = "colors", label = "Colors", sub = "Every style color by kind",
        parts = { "controls" }, sections = {
            "+Accent",
            "+Status",
            "+Text",
            "+Window and borders",
            "+Glass and surfaces",
            "+Buttons and tabs",
            "+Fields and arrows",
            "+Window buttons",
            "+Menus",
            "+Item icons",
            "+Micro menu",
            "+Micro menu buttons",
            "+Micro menu icons",
        } },
    { key = "window", label = "Window", sub = "Corners, outline, focus",
        parts = { "window" }, sections = {
            "+Corners",
            "Outline",
            "Opening and focus",
        } },
    { key = "material", label = "Glass and surfaces", sub = "Opacity, shading",
        parts = { "material" }, sections = {
            "+Opacity",
            "Shading",
            "Window artwork",
        } },
    { key = "titleButtons", label = "Title", sub = "Window buttons, symbols",
        parts = { "titleButtons" }, sections = {
            "+Window buttons",
            "Button surface",
        } },
    { key = "buttons", label = "Buttons and tabs", sub = "Shape, hover, selection",
        parts = { "buttons" }, sections = {
            "+Shape and hover",
        } },
    { key = "grip", label = "Resize grip", sub = "Grip style",
        parts = { "grip" }, sections = {
            "+Style",
        } },
    { key = "menus", label = "Menus and dropdowns", sub = "Style, texture, color",
        parts = { "menus" }, sections = {
            "+Menus",
            "+Shading",
            "Opening and focus",
        } },
    { key = "lists", label = "Rows and lists", sub = "Scrolling, bounce",
        parts = { "lists" }, sections = {
            "+Scrolling",
        } },
    { key = "text", label = "Text and values", sub = "Readable values",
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
            "Visibility",
        } },
    { key = "microButtons", label = "Micro menu buttons", sub = "Background, hover",
        parts = { "microButtons" }, sections = {
            "+Buttons",
        } },
    { key = "microIcons", label = "Micro menu icons", sub = "Artwork, tint, opacity",
        parts = { "microIcons" }, sections = {
            "+Icons",
            "Opacity",
        } },
    { key = "categories", label = "Window categories", sub = "Character, bags, merchants",
        parts = { "categories" }, sections = {
            "+Categories",
        } },
    { key = "windows", label = "Windows", sub = "Spellbook, chat, settings",
        parts = { "windows" }, sections = {
            "+Windows",
        } },
    { key = "lossOfControl", label = "Loss of control alerts", sub = "Blizzard HUD and alerts",
        parts = { "lossOfControl" }, sections = { "+Blizzard HUD and alerts", "+Size", "+Background", "+Colors" } },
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
        ["colors/Accent"] = "skin:color.blue skin:color.accent skin:color.accentBright skin:color.accentAlt",
        ["colors/Status"] = "skin:color.success skin:color.warning skin:color.danger",
        ["Blizzard windows"] = "skin:enabled.windows skin:skins.blizzardWindows skin:windowControls.enabled",
        ["Addon windows"] = "skin:addonSkins.registered skin:addonSkins.enabled skin:addonSkins.discovered",
    },
    window = {
        ["Corners"] = "skin:geometry.family skin:geometry.radius skin:geometry.roundWindows skin:geometry.windowRadius",
        ["Outline"] = "skin:geometry.border skin:theme.windowOutline skin:theme.windowOutlineMatchTooltip",
        ["colors/Window and borders"] = "skin:color.windowOutline",
        ["Opening and focus"] = "skin:theme.windowAnimations skin:theme.windowFocusDimming",
    },
    material = {
        ["Window artwork"] = "skin:theme.artWindow skin:theme.artTexture skin:theme.artOpacity skin:theme.artShade skin:theme.artKeep"
            .. " skin:theme.artAspect skin:theme.artZoom skin:theme.artX skin:theme.artY skin:theme.artFade",
        ["Opacity"] = "skin:theme.solidSurfaces skin:theme.solidTexture skin:theme.shellOpacity skin:theme.panelOpacity skin:theme.controlOpacity"
            .. " skin:theme.borderOpacity",
        ["Shading"] = "skin:theme.materialDepth skin:theme.gradient skin:theme.gradientDirection skin:theme.gradientStrength",
        ["colors/Glass and surfaces"] = "skin:color.background skin:color.ink skin:color.surface skin:color.raised"
            .. " skin:color.card",
        ["colors/Window and borders"] = "skin:color.rim skin:color.border skin:color.borderSoft",
    },
    titleButtons = {
        ["Window buttons"] = "skin:icons.windowActions.style skin:icons.windowActions.closeStyle skin:icons.windowActions.glyphMode"
            .. " skin:icons.windowActions.weight skin:icons.windowActions.opacity",
        ["Button surface"] = "skin:icons.windowActions.surfaceShape skin:icons.windowActions.surfaceRadius"
            .. " skin:icons.windowActions.surfaceInset",
        ["colors/Window buttons"] = "skin:color.blizzardClose skin:color.blizzardClosePressed skin:color.blizzardCloseHover"
            .. " skin:color.blizzardCloseDisabled",
    },
    buttons = {
        ["Shape and hover"] = "skin:geometry.controlShape skin:theme.hoverStyle skin:theme.hoverIntensity"
            .. " skin:theme.flatBlizzardButtons",
        ["colors/Buttons and tabs"] = "skin:color.buttonFill skin:color.buttonFillAlt skin:color.buttonBorder"
            .. " skin:color.hover skin:color.pressed skin:color.active",
    },
    controls = {
        ["colors/Fields and arrows"] = "skin:color.input skin:color.checkmark skin:color.blizzardArrow"
            .. " skin:color.blizzardExpand skin:color.blizzardExpandPressed skin:color.blizzardExpandHover",
    },
    grip = {
        ["Style"] = "skin:windowControls.gripStyle",
    },
    menus = {
        ["Menus"] = "skin:theme.dropdownStyle skin:theme.dropdownRadius skin:theme.dropdownBorder skin:theme.dropdownColorSource skin:theme.dropdownOpacity",
        ["Shading"] = "skin:theme.dropdownGlassStrength skin:theme.dropdownDirection skin:theme.dropdownTexture skin:theme.dropdownTextureOpacity",
        ["Opening and focus"] = "skin:theme.menuAnimations skin:theme.dropdownDimming",
        ["colors/Menus"] = "skin:color.popup skin:color.dropdown",
    },
    lists = {
        ["Scrolling"] = "skin:theme.smoothScrolling skin:theme.scrollEdgeBounce",
    },
    text = {
        ["Text and values"] = "skin:theme.readableValues",
        ["colors/Text"] = "skin:color.text skin:color.title skin:color.muted skin:color.dim skin:color.disabled"
            .. " skin:color.blizzardYellow",
    },
    fonts = {
        ["Font"] = "skin:font.enabled skin:font.face skin:font.path",
        ["Apply to"] = "skin:font.applyChat skin:font.includeSpecial",
    },
    itemIcons = {
        ["Border"] = "skin:theme.iconBorderStyle skin:theme.iconBorderThickness skin:theme.iconBorderPadding"
            .. " skin:theme.iconBorderOpacity",
        ["colors/Item icons"] = "skin:color.iconBorder",
    },
    microBar = {
        ["Style"] = "skin:icons.microMenu.preset skin:icons.microMenu.barFrame skin:icons.microMenu.barMaterial"
            .. " skin:icons.microMenu.barBackground skin:icons.microMenu.barBorder skin:icons.microMenu.shape"
            .. " skin:icons.microMenu.radius",
        ["Layout"] = "skin:icons.microMenu.layoutMode skin:icons.microMenu.orientation skin:icons.microMenu.buttonsPerLine"
            .. " skin:icons.microMenu.growth skin:icons.microMenu.spacing skin:icons.microMenu.padding",
        ["Anchors"] = "skin:icons.microMenu.layoutPoint skin:icons.microMenu.layoutRelativePoint",
        ["colors/Micro menu"] = "skin:color.microBarFill skin:color.microBarFillAlt skin:color.microBarBorder",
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
        ["colors/Micro menu buttons"] = "skin:color.microButtonFill skin:color.microButtonFillAlt skin:color.microButtonBorder",
    },
    microIcons = {
        ["Icons"] = "skin:icons.microMenu.iconStyle skin:icons.microMenu.tint",
        ["Opacity"] = "skin:icons.microMenu.normalOpacity skin:icons.microMenu.hoverOpacity skin:icons.microMenu.pressedOpacity"
            .. " skin:icons.microMenu.disabledOpacity",
        ["colors/Micro menu icons"] = "skin:color.microIcon skin:color.microIconHover skin:color.microIconPressed skin:color.microIconDisabled",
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
    lossOfControl = {
        ["Blizzard HUD and alerts"] = "skin:hud.lossOfControl skin:controlAlert.look skin:controlAlert.iconBorder skin:controlAlert.glow",
        ["Size"] = "skin:controlAlert.iconSize skin:controlAlert.fontSize skin:controlAlert.countdownSize",
        ["Background"] = "skin:controlAlert.opacity skin:controlAlert.border skin:controlAlert.shape",
        ["Colors"] = "skin:controlAlert.label skin:controlAlert.countdown",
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
        ["Supported addons"] = "skin:addonSkins.aceGUI skin:addonSkins.spoken skin:addonSkins.restedXP skin:addonSkins.auctionator",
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
