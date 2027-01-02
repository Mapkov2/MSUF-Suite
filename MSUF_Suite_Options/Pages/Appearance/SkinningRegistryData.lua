local _, P = ...
-- Skinning registry data (format: SkinningRegistry.lua). Three scopes, the page's top tabs:
-- Style (S: one example window, its parts, Fonts, Item icon border), Blizzard windows (W) and
-- Addon skins (A). The global part "skin" is each tab's first row (Whole style, All windows, All
-- addons); a setting listed with S, W or A shows on that tab only. A switch-only window, category
-- or addon is one toggle row of a checklist part, never a part of its own; only what has options
-- is a part (World Map and Quest Log, Spells to Learn, Blizzard damage meter, Battle.net toast,
-- Micro Bar). Only the Micro Bar and the whole skin have a switch on Style. Each function runs
-- once, on the first registry lookup, and returns rows in list order: a part row, then that
-- part's group rows (a repeated group id continues that group only right after itself). Whether a window, an
-- addon or the Micro Bar is skinned sits in the group "skin" (titled "Skin"), never under "When shown".
local Data = {}
P.SkinningRegistryData = Data

-- The checklists: the toggle rows of a part whose members have no options of their own.
local CATEGORIES = { "character", "inventory", "npc", "quest", "social", "group", "profession", "economy", "journal",
    "map", "calendar", "utility", "item-service", "expansion", "housing", "hud", "tutorial" }
local WINDOWS = { "colorPicker", "settings", "addonList", "gameMenu", "playerSpells", "encounterJournal", "chatFrames",
    "editMode", "communities" }
local ADDONS = { "aceGUI", "bugSack", "campingKit", "dialogueUI", "doesItDie", "dungeonJournal", "foreverFishing",
    "foreverLevelingBiS", "journeyGuides", "keepOrToss", "layerSwap", "lootTriage", "oneForAll", "openMap", "polestar",
    "questie", "rareScanner", "shortestPath", "spoken", "totalRP3", "trueshotLodge", "lfgForever", "mastercraft",
    "kerzoQuestLog", "kerzoExpansion", "atlasLoot", "highFidelityMap", "pawn", "altoholic", "allTheThings",
    "auctionator", "details", "leatrix", "enhanceQoL", "restedXP", "addonProfiler" }
P.SkinningRegistryData.CATEGORIES, P.SkinningRegistryData.WINDOWS, P.SkinningRegistryData.ADDONS = CATEGORIES, WINDOWS, ADDONS

-- One group row of toggles: { group, { key, scope, section, flags }, ... } for ids "<prefix><id>".
local function Toggles(prefix, ids, scope, section, requires)
    local rows = { "skin" }
    for _, id in ipairs(ids) do rows[#rows + 1] = { prefix .. id, scope, section, requires = requires } end
    return rows
end

------------------------------------------------------------------ Style
Data[#Data + 1] = function(B, ALL)
    local S, W, A = B.style, B.windows, B.addons
    return {
        { "skin", "Whole style", "global", ALL },
        { "look",
            { "skin:theme.look", S, "basic", basics = true, hint = "lookAll" },
            { "skin:theme.preset", S, "basic", basics = true },
            { "skin:theme.reduceMotion", S, "shape", basics = true, shared = "window menus lists buttons" },
        },
        { "colors",
            { "skin:color.blue", S, "basic", color = true },
            { "skin:color.accent", S, "basic", color = true },
            { "skin:color.accentBright", S, "basic", color = true },
            { "skin:color.accentAlt", S, "basic", color = true },
            { "skin:color.success", S, "basic", color = true },
            { "skin:color.warning", S, "basic", color = true },
            { "skin:color.danger", S, "basic", color = true },
        },
        { "skin",
            { "skin:enabled", ALL, "frame_basic", presence = true, noControl = true },
            { "skin:suiteEnabled", S, "frame_basic", basics = true },
            { "skin:enabled.windows", W, "frame_basic", basics = true, shared = "categories windows microBar damageMeter" },
            { "skin:skins.blizzardWindows", W, "windows", basics = true, requires = "skin:enabled.windows=true" },
            { "skin:addonSkins.registered", A, "addon_skins", basics = true },
            { "skin:addonSkins.enabled", A, "addon_skins", basics = true },
            { "skin:addonSkins.discovered", A, false, editor = "overlay:addonWindows" },
            { "skin:addonSkins.looks", A, false, noControl = true, keep = true },
        },
        { "windowControls",
            { "skin:windowControls.enabled", W, "window_controls", basics = true, when = "windowControlsAvailable",
                hint = "windowControlsAvailable" },
            { "skin:windowControls.scales", W, false, noControl = true, keep = true },
            { "skin:windowControls.positions", W, false, noControl = true, keep = true },
        },
        -- Corners, then outlines: the general row first, each exception under it (its hint says what it overrides).
        { "window", "Window frame", "frame", S, handles = "shell" },
        { "look",
            { "skin:geometry.family", S, "shape", basics = true },
            { "skin:geometry.radius", S, "shape", basics = true, shared = "buttons titleButtons" },
            { "skin:geometry.roundWindows", S, "shape", basics = true, hint = "roundWindows" },
            { "skin:geometry.windowRadius", S, "shape", requires = "skin:geometry.roundWindows=true" },
            { "skin:geometry.border", S, "shape", basics = true },
            { "skin:theme.windowOutline", S, "shape", basics = true, number = true, hint = "windowOutline" },
            { "skin:theme.windowOutlineMatchTooltip", S, "shape", hint = "matchTooltip" },
            { "skin:theme.windowAnimations", S, "shape", basics = true, requires = "skin:theme.reduceMotion=false" },
            { "skin:theme.windowFocusDimming", S, "shape", basics = true },
        },
        { "colors",
            { "skin:color.windowOutline", S, "shape", when = "outlineColor", hint = "outlineColor", color = true },
        },
    }
end
Data[#Data + 1] = function(B)
    local S = B.style
    local artworkWords = "esc game menu window art image background wallpaper bild hintergrund spielmenü"
    return {
        { "material", "Glass and surfaces", "frame", S, parent = "window", handles = "panel" },
        { "look",
            { "skin:theme.solidSurfaces", S, "material", basics = true,
                searchWords = "opaque solid transparent glass lui elvui non-transparent" },
            { "skin:theme.solidTexture", S, "material", basics = true, requires = "skin:theme.solidSurfaces=true",
                searchWords = "solid background texture pattern sharedmedia lsm wallpaper" },
            { "skin:theme.artWindow", S, "material", searchWords = artworkWords },
            { "skin:theme.artTexture", S, "material", searchWords = artworkWords },
            { "skin:theme.artOpacity", S, "material", searchWords = artworkWords },
            { "skin:theme.artShade", S, "material", searchWords = artworkWords },
            { "skin:theme.artKeep", S, "material", searchWords = artworkWords },
            { "skin:theme.artAspect", S, "material", requires = "skin:theme.artKeep=true", searchWords = artworkWords },
            { "skin:theme.artZoom", S, "material", searchWords = artworkWords },
            { "skin:theme.artX", S, "material", searchWords = artworkWords },
            { "skin:theme.artY", S, "material", searchWords = artworkWords },
            { "skin:theme.artFade", S, "material", requires = "skin:theme.reduceMotion=false", searchWords = artworkWords },
            { "skin:theme.shellOpacity", S, "material", basics = true, requires = "skin:theme.solidSurfaces=false",
                searchWords = "transparent alpha glass opacity" },
            { "skin:theme.panelOpacity", S, "material", basics = true, requires = "skin:theme.solidSurfaces=false",
                searchWords = "transparent alpha glass opacity" },
            { "skin:theme.controlOpacity", S, "material", requires = "skin:theme.solidSurfaces=false",
                searchWords = "button opacity transparent" },
            { "skin:theme.borderOpacity", S, "material", searchWords = "edge opacity transparent" },
            { "skin:theme.materialDepth", S, "material", basics = true },
            { "skin:theme.gradient", S, "material", basics = true },
            { "skin:theme.gradientDirection", S, "material", basics = true, requires = "skin:theme.gradient=true" },
            { "skin:theme.gradientStrength", S, "material", basics = true, requires = "skin:theme.gradient=true" },
        },
        -- Glass is these colors at the opacities above.
        { "colors",
            { "skin:color.background", S, "basic", color = true },
            { "skin:color.ink", S, "basic", color = true },
            { "skin:color.surface", S, "basic", color = true },
            { "skin:color.raised", S, "basic", color = true },
            { "skin:color.rim", S, "basic", color = true },
            { "skin:color.border", S, "basic", color = true },
            { "skin:color.borderSoft", S, "basic", color = true },
            { "skin:color.card", S, "basic", color = true },
        },
    }
end
Data[#Data + 1] = function(B)
    local S = B.style
    return {
        { "buttons", "Buttons", "controls", S, handles = "hoverSample" },
        { "look",
            { "skin:geometry.controlShape", S, "shape", basics = true },
            { "skin:theme.hoverStyle", S, "shape", basics = true },
            { "skin:theme.hoverIntensity", S, "shape", basics = true, when = "hoverOn", hint = "hoverOn" },
            { "skin:theme.flatBlizzardButtons", S, "shape", basics = true,
                searchWords = "pvp activity quick match rated training grounds blizzard buttons" },
        },
        { "colors",
            { "skin:color.buttonFill", S, "basic", color = true },
            { "skin:color.buttonFillAlt", S, "basic", color = true },
            { "skin:color.buttonBorder", S, "basic", color = true },
            { "skin:color.hover", S, "basic", color = true },
            { "skin:color.pressed", S, "basic", color = true },
            { "skin:color.active", S, "basic", color = true },
        },
        -- Colors only: the skin has no other option for them (the sample row in the preview selects it).
        { "controls", "Checkboxes, arrows and fields", "controls", S, parent = "buttons", handles = "controlsSample" },
        { "colors",
            { "skin:color.input", S, "basic", color = true },
            { "skin:color.checkmark", S, "basic", color = true },
            { "skin:color.blizzardArrow", S, "basic", color = true },
            { "skin:color.blizzardExpand", S, "basic", color = true },
            { "skin:color.blizzardExpandPressed", S, "basic", color = true },
            { "skin:color.blizzardExpandHover", S, "basic", color = true },
        },
        { "titleButtons", "Window buttons", "controls", S, handles = "actionMaximize actionMinimize actionClose close" },
        { "size",
            { "skin:icons.windowActions.glyphSize", S, "icons", geometry = "size", when = "actionGlyph", hint = "actionGlyph" },
            { "skin:icons.windowActions.closeGlyphSize", S, "icons", geometry = "size", when = "closeGlyph", hint = "closeGlyph" },
            -- Their condition text stays once, under Line weight and Idle glyph opacity (Look).
            { "skin:icons.windowActions.glyphOffsetX", S, "icons", geometry = "x", when = "anyGlyph" },
            { "skin:icons.windowActions.glyphOffsetY", S, "icons", geometry = "y", when = "anyGlyph" },
        },
        { "look",
            { "skin:icons.windowActions.style", S, "icons", basics = true },
            { "skin:icons.windowActions.closeStyle", S, "icons", basics = true },
            { "skin:icons.windowActions.glyphMode", S, "icons", basics = true },
            { "skin:icons.windowActions.weight", S, "icons", basics = true, when = "anyGlyph", hint = "anyGlyph" },
            { "skin:icons.windowActions.opacity", S, "icons", basics = true, when = "anyGlyph", hint = "anyGlyph" },
            { "skin:icons.windowActions.surfaceShape", S, "icons", when = "actionSurface", hint = "actionSurface" },
            { "skin:icons.windowActions.surfaceRadius", S, "icons", when = "actionRadius", hint = "actionRadius" },
            { "skin:icons.windowActions.surfaceInset", S, "icons", when = "actionSurface", hint = "actionSurface" },
        },
        { "colors",
            { "skin:color.blizzardClose", S, "basic", color = true },
            { "skin:color.blizzardClosePressed", S, "basic", color = true },
            { "skin:color.blizzardCloseHover", S, "basic", color = true },
            { "skin:color.blizzardCloseDisabled", S, "basic", color = true },
        },
        { "grip", "Resize grip", "controls", S, handles = "grip", available = "gripRenderer" },
        { "look",
            { "skin:windowControls.gripStyle", S, "icons", basics = true },
        },
        { "menus", "Menus and dropdowns", "controls", S, handles = "search menu" },
        { "look",
            { "skin:theme.dropdownStyle", S, "shape", basics = true, searchWords = "glass glas dropdown context menu kontextmenü popup" },
            { "skin:theme.dropdownRadius", S, "shape", basics = true, searchWords = "dropdown round square eckig abgerundet" },
            { "skin:theme.dropdownBorder", S, "shape", basics = true, searchWords = "dropdown border rahmen" },
            { "skin:theme.dropdownOpacity", S, "shape", basics = true, searchWords = "dropdown transparency deckkraft" },
            { "skin:theme.dropdownGlassStrength", S, "shape", requires = "skin:theme.dropdownStyle=glass" },
            { "skin:theme.dropdownDirection", S, "shape", requires = "skin:theme.dropdownStyle=glass" },
            { "skin:theme.dropdownTexture", S, "shape", basics = true, searchWords = "dropdown popup sharedmedia lsm hintergrundtextur" },
            { "skin:theme.dropdownTextureOpacity", S, "shape", searchWords = "dropdown pattern textur" },
            { "skin:theme.dropdownColorSource", S, "shape", basics = true, searchWords = "dropdown popup tint farbe" },
            { "skin:theme.menuAnimations", S, "shape", basics = true, requires = "skin:theme.reduceMotion=false" },
            { "skin:theme.dropdownDimming", S, "shape", basics = true },
        },
        { "colors",
            { "skin:color.popup", S, "basic", requires = "skin:theme.dropdownColorSource=popup", color = true },
            { "skin:color.dropdown", S, "basic", requires = "skin:theme.dropdownColorSource=dropdown", color = true },
        },
    }
end
Data[#Data + 1] = function(B)
    local S = B.style
    return {
        { "lists", "Lists and scrolling", "controls", S, handles = "nav" },
        { "look",
            { "skin:theme.smoothScrolling", S, "shape", basics = true },
            { "skin:theme.scrollEdgeBounce", S, "shape", basics = true, requires = "skin:theme.smoothScrolling=adaptive" },
        },
        { "text", "Text and values", "text", S, handles = "card" },
        { "colors",
            { "skin:color.text", S, "basic", color = true },
            { "skin:color.title", S, "basic", color = true },
            { "skin:color.muted", S, "basic", color = true },
            { "skin:color.dim", S, "basic", color = true },
            { "skin:color.disabled", S, "basic", color = true },
            { "skin:color.blizzardYellow", S, "basic", color = true },
        },
        { "text",
            { "skin:theme.readableValues", S, "shape", basics = true },
        },
        -- Override Blizzard fonts is a row of its own: Fonts has no switch (Style parts are always on).
        { "fonts", "Fonts", "text", S, handles = "fontSample" },
        { "text",
            { "skin:font.enabled", S, "fonts", basics = true },
            { "skin:font.face", S, "fonts", basics = true },
            { "skin:font.path", S, "fonts", requires = "skin:font.face=custom" },
            { "skin:font.applyChat", S, "fonts", basics = true },
            { "skin:font.includeSpecial", S, "fonts", basics = true },
        },
        -- The style dropdown has an Off choice: no part switch.
        { "itemIcons", "Item icon border", "text", S, handles = "item" },
        { "look",
            { "skin:theme.iconBorderStyle", S, "icons", basics = true },
            { "skin:theme.iconBorderThickness", S, "icons", basics = true, number = true, when = "iconBorderOn",
                hint = "iconBorderOn" },
            { "skin:theme.iconBorderPadding", S, "icons", basics = true, when = "iconBorderOn", hint = "iconBorderOn" },
            { "skin:theme.iconBorderOpacity", S, "icons", basics = true, when = "iconBorderOn", hint = "iconBorderOn" },
        },
        { "colors",
            { "skin:color.iconBorder", S, "basic", requires = "skin:theme.iconBorderStyle=theme", color = true },
        },
    }
end

------------------------------------------------------------------ Blizzard windows
Data[#Data + 1] = function(B)
    local W = B.windows
    local spells = P.Suite.Client.isForever and W or 0
    return {
        { "categories", "Window categories", "windows", W, subject = "Blizzard window", checklist = true },
        Toggles("skin:coverage.", CATEGORIES, W, "coverage", "skin:skins.blizzardWindows=true"),
        { "windows", "Windows", "windows", W, subject = "Blizzard window", checklist = true },
        Toggles("skin:skins.", WINDOWS, W, "windows", "skin:enabled.windows=true"),
        { "lossOfControl", "Loss of control alerts", "interface", W, stage = "lossOfControl", handles = "lossOfControl" },
        { "skin",
            { "skin:hud.lossOfControl", W, "windows", basics = true, requires = "skin:coverage.hud=true",
                searchWords = "loss of control loc cc crowd control stun fear silence interrupt move edit mode drag" },
        },
        { "look",
            { "skin:controlAlert.look", W, "windows", basics = true, requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.opacity", W, "windows", basics = true, requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.iconSize", W, "windows", basics = true, requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.fontSize", W, "windows", basics = true, requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.countdownSize", W, "windows", basics = true, requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.border", W, "windows", requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.shape", W, "windows", requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.iconBorder", W, "windows", requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.glow", W, "windows", requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.label", W, "windows", basics = true, requires = "skin:hud.lossOfControl=true" },
            { "skin:controlAlert.countdown", W, "windows", basics = true, requires = "skin:hud.lossOfControl=true" },
        },
        { "worldMap", "World Map and Quest Log", "windows", W, presence = "skin:skins.worldMap", subject = "Quest Log",
            stage = "questList", handles = "questList" },
        { "look",
            { "skin:questLog.layout", W, "quests", basics = true },
        },
        { "skin",
            { "skin:skins.worldMap", W, "windows", presence = true, noControl = true, requires = "skin:enabled.windows=true" },
        },
        { "spellLearning", "Spells to Learn", "windows", spells, presence = "skin:foreverSpellLearning", client = "forever",
            subject = "Spells to Learn", stage = "spells", handles = "spells" },
        { "shown",
            { "skin:foreverTrainerReminder", W, false, basics = true, client = "forever" },
        },
        { "skin",
            { "skin:foreverSpellLearning", W, "windows", presence = true, noControl = true, client = "forever",
                requires = "skin:skins.playerSpells=true" },
        },
        { "damageMeter", "Blizzard damage meter", "interface", W, presence = "skin:skins.damageMeter", available = "blizzardMeter",
            handles = "meterWindow meterRows meterDetails", stage = "meter" },
        { "look",
            { "skin:hud.damageMeterWindows", W, "hud", basics = true, requires = "skin:skins.damageMeter=true" },
            { "skin:hud.damageMeterRows", W, "hud", basics = true, requires = "skin:skins.damageMeter=true" },
            { "skin:hud.damageMeterDetails", W, "hud", basics = true, requires = "skin:skins.damageMeter=true" },
        },
        { "skin",
            { "skin:skins.damageMeter", W, "hud", presence = true, noControl = true, requires = "skin:enabled.windows=true" },
        },
    }
end
local TOAST_SECTION = "suite_qualityOfLife:suite_qualityOfLife_bnetToast_bnet_toast"
-- D2: no Move button; "move" searches land on the position rows, which say where it is set.
local MOVE_WORDS = "move edit mode drag"
Data[#Data + 1] = function(B)
    local W, S = B.windows, B.style
    return {
        { "bnetToast", "Battle.net toast", "interface", W, presence = "bnetToast:enabled", available = "toastOnSkinPage",
            handles = "toast toastText", stage = "toast" },
        { "size",
            { "bnetToast:scale", W, TOAST_SECTION, geometry = "size" },
            { "bnetToast:raise", W, TOAST_SECTION },
            { "bnetToast:point", W, TOAST_SECTION, editor = "toastAnchor", control = "toastAnchor" },
            { "bnetToast:x", W, TOAST_SECTION, geometry = "x", editMode = true, searchWords = MOVE_WORDS },
            { "bnetToast:y", W, TOAST_SECTION, geometry = "y", editMode = true, searchWords = MOVE_WORDS },
            { "bnetToast:moved", W, TOAST_SECTION, editor = "toastAnchor", control = "toastAnchor" },
        },
        { "look",
            { "bnetToast:look", W, TOAST_SECTION, basics = true, hint = "lookAll" },
            { "bnetToast:opacity", W, TOAST_SECTION, basics = true },
            { "bnetToast:accent", W, TOAST_SECTION, basics = true },
        },
        { "text",
            { "bnetToast:suiteFont", W, TOAST_SECTION, basics = true },
            { "bnetToast:font", W, TOAST_SECTION, basics = true },
            { "bnetToast:fontSize", W, TOAST_SECTION, geometry = "size" },
            { "bnetToast:fontOutline", W, TOAST_SECTION },
            { "bnetToast:fontRendering", W, TOAST_SECTION },
            { "bnetToast:fontShadow", W, TOAST_SECTION },
            { "bnetToast:fontShadowOpacity", W, TOAST_SECTION },
            { "bnetToast:fontShadowDistance", W, TOAST_SECTION },
        },
        { "shown",
            { "bnetToast:enabled", W, TOAST_SECTION, presence = true, noControl = true },
        },
        { "microBar", "Micro Bar", "interface", S, presence = "skin:skins.microMenu", handles = "microBar", stage = "micro" },
        { "size",
            { "skin:icons.microMenu.scale", S, "micro", geometry = "size" },
            { "skin:icons.microMenu.layoutWidth", S, "micro", geometry = "width" },
            { "skin:icons.microMenu.layoutPoint", S, "micro" },
            { "skin:icons.microMenu.layoutRelativePoint", S, "micro" },
            { "skin:icons.microMenu.layoutX", S, false, geometry = "x", editMode = true, searchWords = MOVE_WORDS },
            { "skin:icons.microMenu.layoutY", S, false, geometry = "y", editMode = true, searchWords = MOVE_WORDS },
            { "skin:icons.microMenu.locked", S, false, noControl = true, keep = true },
            { "skin:icons.microMenu.positionPreset", S, false, noControl = true, keep = true },
            { "skin:icons.microMenu.orientation", S, "micro", basics = true },
            { "skin:icons.microMenu.buttonsPerLine", S, "micro", basics = true },
            { "skin:icons.microMenu.growth", S, "micro" },
            { "skin:icons.microMenu.spacing", S, "micro" },
            { "skin:icons.microMenu.padding", S, "micro" },
            { "skin:icons.microMenu.layoutMode", S, "micro", basics = true, hint = "layoutEngine" },
        },
        { "look",
            { "skin:icons.microMenu.preset", S, false, basics = true, editor = "microPresets" },
            { "skin:icons.microMenu.barFrame", S, "micro", basics = true },
            { "skin:icons.microMenu.barMaterial", S, "micro", basics = true },
            { "skin:icons.microMenu.barBackground", S, "micro" },
            { "skin:icons.microMenu.barBorder", S, "micro" },
            { "skin:icons.microMenu.shape", S, "micro" },
            { "skin:icons.microMenu.radius", S, "micro" },
        },
        { "colors",
            { "skin:color.microBarFill", S, "basic", color = true },
            { "skin:color.microBarFillAlt", S, "basic", color = true },
            { "skin:color.microBarBorder", S, "basic", color = true },
        },
    }
end
Data[#Data + 1] = function(B)
    local S = B.style
    local gate = "skin:icons.microMenu.layoutMode=owned"
    local shown = { "shown",
        { "skin:icons.microMenu.visibility", S, "micro", basics = true, requires = gate },
    }
    for _, key in ipairs({ "loadHideInHousing", "loadHideInCombat", "loadHideInGroup", "loadHideInInstance",
        "loadHideInVehicle", "loadHideMounted", "loadHideNoTarget", "loadHideOutOfCombat", "loadHideOutOfCombatNoTarget",
        "loadHideResting", "loadHideSolo", "loadHideStealthed", "loadShowWhenInjured" }) do
        shown[#shown + 1] = { "skin:icons.microMenu." .. key, S, "micro", requires = gate }
    end
    return {
        shown,
        { "skin",
            { "skin:skins.microMenu", S, "micro", presence = true, noControl = true, requires = "skin:enabled.windows=true" },
        },
        { "microButtons", "Micro Bar buttons", "interface", S, parent = "microBar", handles = "microButton", stage = "micro" },
        { "size",
            { "skin:icons.microMenu.buttonSize", S, "micro", geometry = "size" },
        },
        { "look",
            { "skin:icons.microMenu.buttonBackground", S, "micro", basics = true },
            { "skin:icons.microMenu.buttonBorder", S, "micro", basics = true },
            { "skin:icons.microMenu.hoverStyle", S, "micro", basics = true },
        },
        { "colors",
            { "skin:color.microButtonFill", S, "basic", color = true },
            { "skin:color.microButtonFillAlt", S, "basic", color = true },
            { "skin:color.microButtonBorder", S, "basic", color = true },
        },
        { "microIcons", "Micro Bar icons", "interface", S, parent = "microBar", handles = "microIcon", stage = "micro" },
        { "size",
            { "skin:icons.microMenu.iconSize", S, "micro", geometry = "size", shared = "microButtons" },
        },
        { "look",
            { "skin:icons.microMenu.iconStyle", S, "micro", basics = true },
            { "skin:icons.microMenu.tint", S, "micro", basics = true },
            { "skin:icons.microMenu.normalOpacity", S, "micro", basics = true },
            { "skin:icons.microMenu.hoverOpacity", S, "micro" },
            { "skin:icons.microMenu.pressedOpacity", S, "micro" },
            { "skin:icons.microMenu.disabledOpacity", S, "micro" },
        },
        { "colors",
            { "skin:color.microIcon", S, "basic", requires = "skin:icons.microMenu.tint=theme", color = true },
            { "skin:color.microIconHover", S, "basic", requires = "skin:icons.microMenu.tint=theme", color = true },
            { "skin:color.microIconPressed", S, "basic", requires = "skin:icons.microMenu.tint=theme", color = true },
            { "skin:color.microIconDisabled", S, "basic", requires = "skin:icons.microMenu.tint=theme", color = true },
        },
    }
end

------------------------------------------------------------------ Addon skins
-- Skins with a switch only: a font or opacity look has nothing to act on (Auctionator fills Blizzard's auction window).
local SWITCH_ONLY = { "aceGUI", "spoken", "restedXP", "auctionator" }
function Data.AddonPart(id)
    for _, other in ipairs(SWITCH_ONLY) do if other == id then return end end
    return "addon" .. id:gsub("^%l", string.upper)
end

Data[#Data + 1] = function(B)
    local A = B.addons
    local rows = { { "addons", "Supported addons", "addons", A, subject = "Addon window", checklist = true },
        Toggles("skin:addonSkins.", SWITCH_ONLY, A, "addon_skins", "skin:addonSkins.enabled=true") }
    for _, entry in ipairs(P.Suite.AddonSkinDefinitions) do
        local part = Data.AddonPart(entry.id)
        if part then
            local enabled, look = "skin:addonSkins." .. entry.id, "skin:addonSkins.looks." .. entry.id .. "."
            rows[#rows + 1] = { part, entry.label, "addons", A, presence = enabled, subject = entry.label,
                stage = "addonLook", addon = entry.id, handles = "addonLook" }
            rows[#rows + 1] = { "skin", { enabled, A, "addon_skins", presence = true, noControl = true,
                requires = "skin:addonSkins.enabled=true" } }
            rows[#rows + 1] = { "look", { look .. "nativeFont", A, "addon_skins", basics = true },
                { look .. "softerWindow", A, "addon_skins", basics = true } }
        end
    end
    return rows
end
