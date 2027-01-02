local _, P = ...
-- The Skinning page's editor registry (pattern v2, suite2/REGISTRY_FORMAT.md):
-- every setting of the page in exactly one part and group. The rows live in
-- SkinningRegistryData.lua (data only; the framework, Menu/EditorRegistry.lua,
-- builds the indexes on the first lookup).
--
-- Scopes (the top tabs): style | windows | addons. A part and a setting list
-- the tabs they belong to; the global part "skin" is each tab's first row
-- (Whole style, All windows, All addons: adapter.PartLabel).
-- Keys: "skin:<path>" is a Skin page row (MapkoSkin.DB through the page's Kit
-- rows; search identity msufsuite.skin.<path>); "bnetToast:<rule>" is a rule of
-- the Quality of Life catalog module bnetToast, which this page hosts while the
-- Skin addon is on (QualityOfLifeOwners.lua).
-- Flags beyond REGISTRY_FORMAT: number (an inspector number field, never a
-- slider: line thickness, or a size the preview has no frame for), editMode
-- (placed by MSUF Edit Mode: a read-only "Placed" line and the Move chip),
-- keep (data the part reset leaves alone), when (a condition code the adapter
-- evaluates; its text is the hint of the same code). Part rows: client (the
-- client it exists on), available (a code: the part shows only while the
-- adapter's Available(code) holds: gripRenderer, blizzardMeter, toastOnSkinPage),
-- stage (what the preview draws while the part is selected: micro, toast, meter;
-- default the sample window), subject (the sample window's title) and checklist (a
-- part of toggle rows, one per window, category or addon: using a row retitles the sample).

-- Scopes: the page's top tabs (SkinningRegistryData.lua).
local SCOPES = { "style", "windows", "addons" }
local SCOPE_LABELS = { style = "Style", windows = "Blizzard windows", addons = "Addons" }
local function ScopeLabel(scope) return P.Tr(SCOPE_LABELS[scope] or scope) end

-- Old section ids (suite_skin_<id>, tabs, the QoL toast section, MSUF Colors, the groups that were "shown" before
-- the skin switches got their "skin" group) -> "part group".
local function LegacyTable()
    local legacy = {
        ["frame_basic"] = "skin skin",
        ["basic"] = "skin look",
        ["colors"] = "skin colors",
        ["editor"] = "skin look",
        ["micro"] = "microBar look",
        ["micro_load_conditions"] = "microBar shown",
        ["micro_details"] = "microBar look",
        ["hud"] = "damageMeter look",
        ["material"] = "material look",
        ["shape"] = "window look",
        ["fonts"] = "fonts text",
        ["icons"] = "titleButtons look",
        ["window_controls"] = "skin windowControls",
        ["windows"] = "windows skin",
        ["quests"] = "worldMap look",
        ["coverage"] = "categories skin",
        ["addon_skins"] = "skin skin",
        ["style"] = "skin look",
        ["addons"] = "addons skin",
        ["notifications"] = "bnetToast look",
        ["suite_qualityOfLife_bnetToast_bnet_toast"] = "bnetToast look",
        ["suite_qualityOfLife:suite_qualityOfLife_bnetToast_bnet_toast"] = "bnetToast look",
        ["opt_colors:colors_suite_skin"] = "skin colors",
        ["window_shown"] = "window look",
        ["menus_shown"] = "menus look",
    }
    for _, part in ipairs({ "skin", "categories", "windows", "addons", "worldMap", "damageMeter" }) do
        legacy[part .. "_shown"] = part .. " skin"
    end
    for _, entry in ipairs(P.Suite.AddonSkinDefinitions) do
        local part = P.SkinningRegistryData.AddonPart(entry.id)
        if part then legacy[part .. "_shown"] = part .. " skin" end
    end
    return legacy
end
-- The tab an old section id opened on (EditorNav SectionKind): ids of the old accordion page that now sit on the
-- Blizzard windows or the Addon skins tab; every other id opens on Style.
local LEGACY_SCOPES = { micro = "style", micro_load_conditions = "style", micro_details = "style", hud = "windows",
    window_controls = "windows", windows = "windows", quests = "windows", coverage = "windows", notifications = "windows",
    suite_qualityOfLife_bnetToast_bnet_toast = "windows", ["suite_qualityOfLife:suite_qualityOfLife_bnetToast_bnet_toast"] = "windows",
    addon_skins = "addons", addons = "addons" }
local function SectionScope(sectionId)
    local id = sectionId:gsub("^suite_skin_", "")
    return LEGACY_SCOPES[id]
end

-- Parts that became rows of a checklist or of a tab's global part (old part key -> part): older links, favourites and
-- the retired section ids <part>_<group> still land.
local function Camel(id) return (id:gsub("^%l", string.upper):gsub("%-(%l)", string.upper)) end
local function RetiredParts()
    local Data, retired = P.SkinningRegistryData, { windowControls = "skin", registeredAddons = "skin", supportedAddons = "addons",
        blizzardWindows = "skin" }
    for _, id in ipairs(Data.CATEGORIES) do retired["cat" .. Camel(id)] = "categories" end
    for _, id in ipairs(Data.WINDOWS) do retired[id] = "windows" end
    for _, id in ipairs(Data.ADDONS) do
        if not Data.AddonPart(id) then retired[id == "aceGUI" and id or "addon" .. Camel(id)] = "addons" end
    end
    return retired
end

-- Settings left out: { code, user-facing reason, keys }.
local function DroppedTable() return {} end
-- Condition texts (setting field hint; when-codes reuse them).
local function HintTable() return {
    lookAll = { kind = "warning", text = "When you change styles, you choose which individual looks to replace." },
    roundWindows = { kind = "override", text = "Windows and menus use Window corner radius instead of Corner radius." },
    windowOutline = { kind = "warning", text = "Extra outline around Blizzard windows, in Outline color; 0 = off." },
    matchTooltip = { kind = "override", text = "Blizzard windows use the tooltip border instead of Window outline." },
    layoutEngine = { kind = "override", text = "Blizzard layout keeps Blizzard's visibility and position." },
    outlineColor = { kind = "requires", text = "Works only with a window outline that does not follow the tooltip border." },
    hoverOn = { kind = "requires", text = "Works only while Hover highlight is on." },
    actionGlyph = { kind = "requires", text = "Choose a custom window action style to change its glyphs." },
    closeGlyph = { kind = "requires", text = "Choose a custom close X style to change its glyph." },
    anyGlyph = { kind = "requires", text = "Choose a custom window action or close X style to change the glyphs." },
    actionSurface = { kind = "requires", text = "Requires the Soft or Outline window action style." },
    actionRadius = { kind = "requires", text = "Requires rounded action buttons." },
    iconBorderOn = { kind = "requires", text = "Works only while Item icon border is on." },
    windowControlsAvailable = { kind = "requires", text = "Works only while Skin Blizzard windows and All Blizzard windows are on." },
} end
-- Page buttons: { part, old action id (P.Meta "skin"), label, tab, old section id (else the part's link section) }.
local function ActionTable() return {
    { "skin", "maintenance.saveSetup", "Save setup as…", "style" },
    { "skin", "maintenance.restoreChatColors", "Restore chat colors", "style" },
    { "skin", "maintenance.refresh", "Refresh Blizzard skins", "style" },
    { "skin", "look.default", "Reset style", "style" },
    { "skin", "colors", "All colors", "style" },
    { "microBar", "micro.preset.modern", "Midnight Blue", "style", "suite_skin_micro" },
    { "microBar", "micro.preset.midnightDark", "Midnight Dark", "style", "suite_skin_micro" },
    { "microBar", "micro.preset.forever", "MSUF Forever", "style", "suite_skin_micro" },
    { "microBar", "micro.preset.blizzard", "Blizzard original", "style", "suite_skin_micro" },
    { "microBar", "micro.dataTexts", "Open the micro menu button preset", "style", "suite_skin_micro" },
    { "microBar", "micro.reset", "Reset Micro Bar", "style", "suite_skin_micro" },
    { "titleButtons", "icons.windowActions.reset", "Reset window buttons", "style" },
    { "skin", "characterPanel.open", "Character Panel", "windows" },
    { "skin", "windowControls.layout", "Reset Blizzard window positions and sizes", "windows" },
    { "skin", "addonSkins.status", "Addon skin status", "addons", "suite_skin_addon_skins" },
    { "skin", "addonSkins.scan", "Find open addon windows", "addons", "suite_skin_addon_skins" },
    { "window", "replay.window", "Replay opening", "style" },
    { "menus", "replay.menu", "Replay opening", "style" },
} end
-- Labels of the skin keys (no catalog rule holds them; cold search and rows use them).
local function Labels1() return {
    ["skin:theme.look"] = "Style",
    ["skin:theme.preset"] = "Color palette",
    ["skin:theme.reduceMotion"] = "Reduced motion",
    ["skin:color.blue"] = "Interaction blue",
    ["skin:color.accent"] = "Accent",
    ["skin:color.accentBright"] = "Bright accent",
    ["skin:color.accentAlt"] = "Secondary accent",
    ["skin:color.success"] = "Success",
    ["skin:color.warning"] = "Warning",
    ["skin:color.danger"] = "Danger",
    ["skin:enabled"] = "Enable Skinning",
    ["skin:enabled.windows"] = "Skin Blizzard windows",
    ["skin:suiteEnabled"] = "Skin Suite windows and buttons",
    ["skin:geometry.family"] = "Window corners",
    ["skin:geometry.radius"] = "Corner radius",
    ["skin:geometry.border"] = "Outline thickness",
    ["skin:geometry.roundWindows"] = "Round all windows and menus",
    ["skin:geometry.windowRadius"] = "Window corner radius",
    ["skin:theme.windowOutline"] = "Window outline",
    ["skin:theme.windowOutlineMatchTooltip"] = "Match tooltip border",
    ["skin:theme.windowAnimations"] = "Window animations",
    ["skin:color.windowOutline"] = "Outline color",
    ["skin:color.background"] = "Deep background",
    ["skin:color.ink"] = "Navigation ink",
    ["skin:color.surface"] = "Surface",
    ["skin:color.raised"] = "Raised surface",
    ["skin:color.rim"] = "Structural rim",
    ["skin:color.border"] = "Border",
    ["skin:color.borderSoft"] = "Soft border",
    ["skin:color.card"] = "Card",
    ["skin:theme.windowFocusDimming"] = "Dim inactive windows",
    ["skin:theme.solidSurfaces"] = "Solid backgrounds",
    ["skin:theme.solidTexture"] = "Background texture",
    ["skin:theme.dropdownStyle"] = "Dropdown style",
    ["skin:theme.dropdownRadius"] = "Corner radius",
    ["skin:theme.dropdownBorder"] = "Border thickness",
    ["skin:theme.dropdownOpacity"] = "Dropdown opacity",
    ["skin:theme.dropdownGlassStrength"] = "Glass strength",
    ["skin:theme.dropdownDirection"] = "Gradient direction",
    ["skin:theme.dropdownTexture"] = "Background texture",
    ["skin:theme.dropdownTextureOpacity"] = "Texture opacity",
    ["skin:theme.dropdownColorSource"] = "Color source",
    ["skin:color.dropdown"] = "Dropdown color",
    ["skin:theme.artWindow"] = "Window artwork",
    ["skin:theme.artTexture"] = "Window image",
    ["skin:theme.artOpacity"] = "Image opacity",
    ["skin:theme.artShade"] = "Darken image",
    ["skin:theme.artKeep"] = "Keep aspect ratio",
    ["skin:theme.artAspect"] = "Image width / height",
    ["skin:theme.artZoom"] = "Image zoom",
    ["skin:theme.artX"] = "Image focus X",
    ["skin:theme.artY"] = "Image focus Y",
    ["skin:theme.artFade"] = "Fade in on open",
    ["skin:theme.shellOpacity"] = "Window opacity",
    ["skin:theme.panelOpacity"] = "Content opacity",
    ["skin:theme.controlOpacity"] = "Controls opacity",
    ["skin:theme.borderOpacity"] = "Border opacity",
    ["skin:theme.materialDepth"] = "Surface depth",
    ["skin:theme.gradient"] = "Shaded surfaces",
    ["skin:theme.gradientDirection"] = "Light direction",
    ["skin:theme.gradientStrength"] = "Shading strength",
    ["skin:geometry.controlShape"] = "Button corners",
    ["skin:theme.hoverStyle"] = "Hover highlight",
    ["skin:theme.hoverIntensity"] = "Hover strength",
    ["skin:theme.flatBlizzardButtons"] = "Flat Blizzard activity buttons",
    ["skin:color.buttonFill"] = "Button fill",
    ["skin:color.buttonFillAlt"] = "Button gradient color",
    ["skin:color.buttonBorder"] = "Button border",
    ["skin:color.hover"] = "Hover and Blizzard list hover",
    ["skin:color.pressed"] = "Pressed",
    ["skin:color.active"] = "Active and Blizzard selection",
    ["skin:color.input"] = "Input",
    ["skin:color.checkmark"] = "Checkmarks and menu ticks",
    ["skin:color.blizzardArrow"] = "Blizzard dropdown arrows",
    ["skin:color.blizzardExpand"] = "Blizzard expand and collapse icons",
    ["skin:color.blizzardExpandPressed"] = "Blizzard expand icons pressed",
    ["skin:color.blizzardExpandHover"] = "Blizzard expand icons hover",
} end
local function Labels2() return {
    ["skin:icons.windowActions.glyphSize"] = "Maximize/minimize size",
    ["skin:icons.windowActions.closeGlyphSize"] = "Close X size",
    ["skin:icons.windowActions.glyphOffsetX"] = "Glyph X",
    ["skin:icons.windowActions.glyphOffsetY"] = "Glyph Y",
    ["skin:icons.windowActions.style"] = "Window action style",
    ["skin:icons.windowActions.closeStyle"] = "Close X style",
    ["skin:icons.windowActions.glyphMode"] = "Maximize/minimize symbols",
    ["skin:icons.windowActions.weight"] = "Line weight",
    ["skin:icons.windowActions.opacity"] = "Idle glyph opacity",
    ["skin:icons.windowActions.surfaceShape"] = "Action button shape",
    ["skin:icons.windowActions.surfaceRadius"] = "Action corner radius",
    ["skin:icons.windowActions.surfaceInset"] = "Visual inset",
    ["skin:color.blizzardClose"] = "Close X",
    ["skin:color.blizzardClosePressed"] = "Close X pressed",
    ["skin:color.blizzardCloseHover"] = "Close X hover",
    ["skin:color.blizzardCloseDisabled"] = "Close X disabled",
    ["skin:windowControls.gripStyle"] = "Resize grip style",
    ["skin:theme.menuAnimations"] = "Menu animations",
    ["skin:color.popup"] = "Popup",
    ["skin:theme.dropdownDimming"] = "Dim background for dropdowns",
    ["skin:theme.smoothScrolling"] = "Scroll behavior",
    ["skin:theme.scrollEdgeBounce"] = "Bounce at list edges",
    ["skin:font.face"] = "Font",
    ["skin:font.path"] = "Custom font path",
    ["skin:font.enabled"] = "Override Blizzard fonts",
    ["skin:font.applyChat"] = "Chat and Communities",
    ["skin:font.includeSpecial"] = "Quest, mail and combat text",
    ["skin:color.text"] = "Primary text",
    ["skin:color.title"] = "Title text",
    ["skin:color.muted"] = "Muted text",
    ["skin:color.dim"] = "Dim text",
    ["skin:color.disabled"] = "Disabled text",
    ["skin:color.blizzardYellow"] = "Blizzard yellow and chat system text",
    ["skin:theme.readableValues"] = "Readable values and status symbols",
    ["skin:theme.iconBorderStyle"] = "Item icon border",
    ["skin:theme.iconBorderThickness"] = "Item border thickness",
    ["skin:theme.iconBorderPadding"] = "Space around item icon",
    ["skin:theme.iconBorderOpacity"] = "Item border opacity",
    ["skin:color.iconBorder"] = "Icon border",
    ["skin:icons.microMenu.scale"] = "Scale",
    ["skin:icons.microMenu.layoutWidth"] = "Width",
    ["skin:icons.microMenu.layoutPoint"] = "Anchor on the bar",
    ["skin:icons.microMenu.layoutRelativePoint"] = "Anchor on screen",
    ["skin:icons.microMenu.layoutX"] = "Horizontal position",
    ["skin:icons.microMenu.layoutY"] = "Vertical position",
    ["skin:icons.microMenu.locked"] = "Lock position",
    ["skin:icons.microMenu.positionPreset"] = "Position preset",
    ["skin:icons.microMenu.orientation"] = "Bar direction",
    ["skin:icons.microMenu.buttonsPerLine"] = "Buttons per line",
    ["skin:icons.microMenu.growth"] = "Growth direction",
    ["skin:icons.microMenu.spacing"] = "Button spacing",
    ["skin:icons.microMenu.padding"] = "Space around buttons",
    ["skin:icons.microMenu.layoutMode"] = "Layout engine",
    ["skin:icons.microMenu.preset"] = "Micro Bar style",
    ["skin:icons.microMenu.barFrame"] = "Micro Bar frame",
    ["skin:icons.microMenu.barMaterial"] = "Bar material",
    ["skin:icons.microMenu.barBackground"] = "Bar background",
    ["skin:icons.microMenu.barBorder"] = "Bar border",
    ["skin:icons.microMenu.shape"] = "Bar and button shape",
    ["skin:icons.microMenu.radius"] = "Corner radius",
    ["skin:color.microBarFill"] = "Micro Bar background",
    ["skin:color.microBarFillAlt"] = "Micro Bar gradient color",
    ["skin:color.microBarBorder"] = "Micro Bar border",
    ["skin:skins.microMenu"] = "Style the Micro Bar",
    ["skin:icons.microMenu.visibility"] = "Show Micro Bar",
    ["skin:icons.microMenu.loadHideInHousing"] = "Housing",
    ["skin:icons.microMenu.loadHideInCombat"] = "In combat",
    ["skin:icons.microMenu.loadHideInGroup"] = "In group",
    ["skin:icons.microMenu.loadHideInInstance"] = "In instance",
    ["skin:icons.microMenu.loadHideInVehicle"] = "In vehicle",
} end
local function Labels3() return {
    ["skin:icons.microMenu.loadHideMounted"] = "Mounted",
    ["skin:icons.microMenu.loadHideNoTarget"] = "No target",
    ["skin:icons.microMenu.loadHideOutOfCombat"] = "Out of combat",
    ["skin:icons.microMenu.loadHideOutOfCombatNoTarget"] = "Out of combat and no target",
    ["skin:icons.microMenu.loadHideResting"] = "Resting",
    ["skin:icons.microMenu.loadHideSolo"] = "Solo",
    ["skin:icons.microMenu.loadHideStealthed"] = "Stealthed",
    ["skin:icons.microMenu.loadShowWhenInjured"] = "Show only below 100% health",
    ["skin:icons.microMenu.buttonSize"] = "Button size",
    ["skin:icons.microMenu.buttonBackground"] = "Button backgrounds",
    ["skin:icons.microMenu.buttonBorder"] = "Button borders",
    ["skin:icons.microMenu.hoverStyle"] = "Mouseover effect",
    ["skin:color.microButtonFill"] = "Micro button background",
    ["skin:color.microButtonFillAlt"] = "Micro button gradient color",
    ["skin:color.microButtonBorder"] = "Micro button border",
    ["skin:icons.microMenu.iconSize"] = "Glyph size",
    ["skin:icons.microMenu.iconStyle"] = "Icon artwork",
    ["skin:icons.microMenu.tint"] = "Icon colors",
    ["skin:icons.microMenu.normalOpacity"] = "Normal icon opacity",
    ["skin:icons.microMenu.hoverOpacity"] = "Mouseover icon opacity",
    ["skin:icons.microMenu.pressedOpacity"] = "Pressed icon opacity",
    ["skin:icons.microMenu.disabledOpacity"] = "Disabled icon opacity",
    ["skin:color.microIcon"] = "Micro icon normal",
    ["skin:color.microIconHover"] = "Micro icon hover",
    ["skin:color.microIconPressed"] = "Micro icon pressed",
    ["skin:color.microIconDisabled"] = "Micro icon disabled",
    ["skin:skins.blizzardWindows"] = "All Blizzard windows",
    ["skin:coverage.character"] = "Character and equipment",
    ["skin:coverage.inventory"] = "Bags and bank",
    ["skin:coverage.npc"] = "Merchants and NPCs",
    ["skin:coverage.quest"] = "Quests and gossip",
    ["skin:coverage.social"] = "Social, mail and guild",
    ["skin:coverage.group"] = "Group Finder and PvE",
    ["skin:coverage.profession"] = "Professions and crafting",
    ["skin:coverage.economy"] = "Auction and economy",
    ["skin:coverage.journal"] = "Collections and journals",
    ["skin:coverage.map"] = "Map interfaces",
    ["skin:coverage.calendar"] = "Calendar",
    ["skin:coverage.utility"] = "Utility windows and dialogs",
    ["skin:coverage.item-service"] = "Item services and upgrades",
    ["skin:coverage.expansion"] = "Expansion interfaces",
    ["skin:coverage.housing"] = "Housing interfaces",
    ["skin:coverage.hud"] = "Blizzard HUD and alerts",
    ["skin:coverage.tutorial"] = "Tutorials and help overlays",
    ["skin:skins.colorPicker"] = "Color picker",
    ["skin:skins.settings"] = "Settings",
    ["skin:skins.addonList"] = "AddOn list",
    ["skin:skins.gameMenu"] = "Game menu",
    ["skin:questLog.layout"] = "Quest list layout",
    ["skin:skins.worldMap"] = "World Map and Quest Log",
    ["skin:skins.playerSpells"] = "Spellbook and talents",
    ["skin:foreverSpellLearning"] = "Spells to Learn",
    ["skin:foreverTrainerReminder"] = "Trainer reminders on level-up",
    ["skin:skins.encounterJournal"] = "Adventure Guide",
    ["skin:skins.chatFrames"] = "Chat windows, tabs and system text",
    ["skin:skins.editMode"] = "HUD Edit Mode",
    ["skin:skins.communities"] = "Guild and Communities",
} end
local function Labels4() return {
    ["skin:hud.lossOfControl"] = "Loss of control alerts",
    ["skin:controlAlert.look"] = "Look",
    ["skin:controlAlert.opacity"] = "Background opacity (%)",
    ["skin:controlAlert.iconSize"] = "Icon size",
    ["skin:controlAlert.fontSize"] = "Font size",
    ["skin:controlAlert.countdownSize"] = "Countdown size",
    ["skin:controlAlert.border"] = "Border thickness",
    ["skin:controlAlert.shape"] = "Corners",
    ["skin:controlAlert.iconBorder"] = "Show icon border",
    ["skin:controlAlert.glow"] = "Glow",
    ["skin:controlAlert.label"] = "Label color",
    ["skin:controlAlert.countdown"] = "Countdown color",
    ["skin:windowControls.scales"] = "Blizzard window sizes",
    ["skin:windowControls.positions"] = "Blizzard window positions",
    ["skin:windowControls.enabled"] = "Move, resize and minimize Blizzard windows",
    ["skin:hud.damageMeterWindows"] = "Damage Meter windows",
    ["skin:hud.damageMeterRows"] = "Damage Meter rows",
    ["skin:hud.damageMeterDetails"] = "Damage Meter details",
    ["skin:skins.damageMeter"] = "Style Blizzard damage meter",
    ["skin:addonSkins.registered"] = "Skin registered addons",
    ["skin:addonSkins.enabled"] = "Skin other addons",
    ["skin:addonSkins.discovered"] = "Find open addon windows",
    ["skin:addonSkins.looks"] = "Addon look choices",
    ["skin:addonSkins.aceGUI"] = "Skin addon windows made with Ace",
    ["skin:addonSkins.bugSack"] = "BugSack",
    ["skin:addonSkins.campingKit"] = "Camping Kit",
    ["skin:addonSkins.dialogueUI"] = "Dialogue UI",
    ["skin:addonSkins.doesItDie"] = "DoesItDie",
    ["skin:addonSkins.dungeonJournal"] = "Dungeon Journal",
    ["skin:addonSkins.foreverFishing"] = "Forever Fishing",
    ["skin:addonSkins.foreverLevelingBiS"] = "Forever Leveling BiS",
    ["skin:addonSkins.journeyGuides"] = "Journey Guides",
    ["skin:addonSkins.keepOrToss"] = "Keep or Toss",
    ["skin:addonSkins.layerSwap"] = "LayerSwap",
    ["skin:addonSkins.lootTriage"] = "LootTriage",
    ["skin:addonSkins.oneForAll"] = "OneForAll",
    ["skin:addonSkins.openMap"] = "OpenMap",
    ["skin:addonSkins.polestar"] = "Polestar",
    ["skin:addonSkins.questie"] = "Questie",
    ["skin:addonSkins.rareScanner"] = "RareScanner",
    ["skin:addonSkins.shortestPath"] = "Shortest Path Forever",
    ["skin:addonSkins.spoken"] = "Skin Spoken",
    ["skin:addonSkins.totalRP3"] = "Total RP 3",
    ["skin:addonSkins.trueshotLodge"] = "TrueshotLodge",
    ["skin:addonSkins.lfgForever"] = "LFG Forever",
    ["skin:addonSkins.mastercraft"] = "Mastercraft",
    ["skin:addonSkins.kerzoQuestLog"] = "Kerzo Classic Quest Log",
    ["skin:addonSkins.kerzoExpansion"] = "Kerzo Quest Expansion",
    ["skin:addonSkins.atlasLoot"] = "AtlasLoot Continued",
    ["skin:addonSkins.highFidelityMap"] = "High Fidelity World Map",
    ["skin:addonSkins.pawn"] = "Pawn",
    ["skin:addonSkins.altoholic"] = "Altoholic",
    ["skin:addonSkins.allTheThings"] = "ALL THE THINGS",
    ["skin:addonSkins.auctionator"] = "Auctionator",
    ["skin:addonSkins.details"] = "Details!",
    ["skin:addonSkins.leatrix"] = "Leatrix Plus",
    ["skin:addonSkins.enhanceQoL"] = "Enhance QoL",
    ["skin:addonSkins.restedXP"] = "Skin RestedXP",
    ["skin:addonSkins.addonProfiler"] = "AddonProfiler",
} end
local function LabelTable()
    local labels = {}
    for _, chunk in ipairs({ Labels1, Labels2, Labels3, Labels4 }) do
        for key, label in pairs(chunk()) do labels[key] = label end
    end
    for _, entry in ipairs(P.Suite.AddonSkinDefinitions) do
        if P.SkinningRegistryData.AddonPart(entry.id) then
            local prefix = "skin:addonSkins.looks." .. entry.id .. "."
            labels[prefix .. "nativeFont"], labels[prefix .. "softerWindow"] = "Keep the addon's font", "Less opaque window"
        end
    end
    return labels
end

-- Search identity of a registry key (favourites and exact links keep working).
local function Identity(key)
    local store, path = key:match("^(%a+):(.+)$")
    if store == "skin" then return "msufsuite.skin." .. path end
    if store == "bnetToast" then return "msufsuite.bnetToast." .. path end
end

P.SkinningEditor.Register({
    page = "suite_skin",
    prefix = "suite_skin_",
    global = "skin",
    scopes = SCOPES,
    scopeTabs = false,
    homes = function() return P.SkinningHomesData end,
    scopeLabels = ScopeLabel,
    sectionScope = SectionScope,
    retired = RetiredParts(),
    listGroups = {
        { id = "global" },
        { id = "frame", title = "Frame" },
        { id = "controls", title = "Controls" },
        { id = "text", title = "Text and icons" },
        { id = "windows", title = "Windows" },
        { id = "interface", title = "Interface" },
        { id = "addons", title = "Addons" },
    },
    groupTitles = { "windowControls", "Move, resize and minimize", "skin", "Skin" },
    data = P.SkinningRegistryData,
    legacy = LegacyTable,
    dropped = DroppedTable,
    hints = HintTable,
    actions = ActionTable,
    labels = LabelTable,
    identity = Identity,
    -- The per-addon skin parts repeat the same look settings: one menu search result each (EditorSearchHost).
    searchFoldPart = function(partKey) return partKey:match("^addon%u") and partKey ~= "addons" and "addonSkin" or nil end,
})
