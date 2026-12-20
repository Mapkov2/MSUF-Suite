-- The Minimap page's settings on the editor shell (pattern v2, Menu/EditorShell.lua): no
-- accordion, no tabs; every setting opens in its part's All settings through the editor
-- navigation (search, links, the preview). Kept from the accordion contract: the artwork
-- editors and their profile transfer, the shared performance colors, the drawer style and
-- visibility, gating, old section links, warm search, the preview's routes, a part's reset,
-- combat, the corner picker order, the group finder style, the text style copy, the look
-- tiles, the zoom arrangement and the queue eye locks.
local root = assert(arg[1])
SUITE_OPTIONS_FIXTURE = true
SUITE_OPTIONS_FIXTURE_DATA_FIELDS = true
local F = assert(loadfile(root .. "/tools/tests/suite_options_menu_contract.lua"))()
SUITE_OPTIONS_FIXTURE = nil
local P, M, S = F.optionsNS, F.M, F.S
local function Check(value, message) assert(value, message) end
local Mod = P.EditorRegistry.Module("minimap")
-- The part rows and one panel per part are the shell of a page without homes: Minimap opens its homes and its Looks
-- tab (suite_minimap_homes_contract.lua, suite_minimap_looks_contract.lua), so this checks the settings with the
-- homes off, on the Minimap tab.
Mod.spec.homes = nil
P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_MinimapTab").tab = "minimap"
local Registry, Nav = Mod.registry, Mod.nav
-- The newest control of a setting: rows are built once per key and moved with the editor.
local contexts = {}
local function Widget(_, key, module)
    local settingKey = "msufsuite." .. (module or "minimap") .. "." .. key
    for index = #contexts, 1, -1 do
        for _, widget in ipairs(contexts[index].widgets) do
            if widget.meta and widget.meta.settingKey == settingKey then return widget end
        end
    end
end
local function Reveal(key) Check(Nav.Reveal(key, { quiet = true }), "could not reveal " .. key) end
local function Part()
    local _, shown = Nav.Current()
    local item = Nav.ui.checklistItem
    if item then assert(item.checklistParent.key == shown) end
    return item and item.key or shown
end
local function Same(config, before)
    for key, value in pairs(config) do Check(before[key] == value, "navigation changed " .. key) end
    for key, value in pairs(before) do Check(config[key] == value, "navigation removed " .. key) end
end
local function CheckArtworkTransfer(artwork, config, customPath)
    local io = P.Suite.ProfileIO
    local encode, decode = MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString
    local envelope
    MSUF_EncodeCompactTable = function(value, prefix)
        envelope = value
        return prefix .. ":minimap-fixture"
    end
    MSUF_TryDecodeCompactString = function(text)
        Check(text == "MSUF3:minimap-fixture", "unexpected profile payload")
        return envelope
    end
    local art = P.Suite.MinimapStyleTexture
    for _, choice in ipairs({ art.WAYFARER, art.ANTIQUE_MAP_FRAME }) do
        artwork.set(choice)
        local module, imported = io.PrepareModuleProfile(assert(io.ExportModule("minimap")), true)
        Check(module == "minimap" and imported.styleTexture == choice and imported.styleTexturePath == customPath,
            "bundled artwork choice did not survive profile transfer independently of the custom path")
        Check(config.styleTexture == imported.styleTexture, "profile transfer changed the chosen artwork")
    end
    MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString = encode, decode
end
local function CheckArtwork(ctx, config)
    for _, key in ipairs({ "styleTexture", "styleTexturePath" }) do Reveal(key) end
    Check(Part() == "artwork", "the artwork settings are not in the Decorative artwork part")
    local artwork, path = assert(Widget(ctx, "styleTexture")), assert(Widget(ctx, "styleTexturePath"))
    -- The artwork's scale is edited in the preview (its grips), never with a slider.
    Check(Registry.PreviewEdited(Registry.Setting("styleScale")) and Widget(ctx, "styleScale") == nil,
        "the artwork scale has a control outside the preview")
    local art = P.Suite.MinimapStyleTexture
    local wayfarerPath = "Interface\\AddOns\\MSUF_Suite\\Media\\WayfarerMinimapFrame.tga"
    local antiquePath = "Interface\\AddOns\\MSUF_Suite_Modules\\Media\\Minimap\\AntiqueMapFrame.tga"
    local values = artwork.row.values
    Check(values[9] and values[9].text == P.Tr("Wayfarer") and values[9].icon == wayfarerPath,
        "Wayfarer needs a direct artwork choice with a thumbnail")
    Check(values[10] and values[10].text == P.Tr("Antique map frame") and values[10].icon == antiquePath,
        "Antique map frame needs a direct artwork choice with a thumbnail")
    for _, choice in ipairs({ art.ARCANE_RING, art.EMBER_RING, art.ASTRAL_RING, art.STEEL_FRAME, art.PARCHMENT_SCROLL }) do
        local icon = values[choice].icon
        Check(type(icon) == "string" and icon == P.Suite.MinimapStyle.paths[choice], "Suite ornament has no texture thumbnail")
    end
    config.enabled = true
    Check(S.SetMany("minimap", { styleTexture = art.CUSTOM, styleTexturePath = wayfarerPath,
        shape = P.Suite.MinimapShape.SQUARE, styleAlpha = 100, styleScale = 100,
        stylePlacement = P.Suite.MinimapStylePlacement.ABOVE }), "could not load the existing Wayfarer artwork")
    M.RequestRefresh()
    local overlay = ctx.minimapPreview.art.style.artOver
    Check(path.enabled and overlay:IsShown() and overlay.texture == wayfarerPath, "existing Wayfarer artwork changed")
    local width, height = overlay:GetWidth(), overlay:GetHeight()
    artwork.set(values[9].value)
    M.RequestRefresh()
    Check(config.styleTexture == 9 and overlay.texture == wayfarerPath and overlay:IsShown()
        and overlay:GetWidth() == width and overlay:GetHeight() == height, "Wayfarer choice changed the artwork geometry")
    Check(not path.enabled, "bundled artwork has the wrong editing controls")
    artwork.set(values[10].value)
    Check(config.styleTexture == 10 and overlay.texture == antiquePath, "antique frame was not painted")
    artwork.set(art.CUSTOM)
    M.RequestRefresh()
    Check(path.enabled and path.get() == wayfarerPath, "selecting a bundled frame lost the custom path")
    local customPath = "Interface\\AddOns\\AnotherAddon\\Art.tga"
    path.set(customPath)
    Check(config.styleTexturePath == customPath and overlay.texture == customPath, "custom path is no longer editable")
    CheckArtworkTransfer(artwork, config, customPath)
end
-- FPS owns the good, warning and bad colors; Latency uses them (its hint says so); the clock has none.
local function CheckPerformanceColors(ctx, config)
    for _, key in ipairs({ "infoGoodColor", "infoWarningColor", "infoBadColor" }) do
        local part, group = Registry.PartOf(key)
        Check(part and part.key == "fps" and group.id == "performance", key .. " is not in FPS > Performance colors")
        local record = Registry.Setting("infoLatencyColor")
        Check(record and record.hint == "H7", "Latency does not point to the shared performance colors")
        Reveal(key)
        local color = Widget(ctx, key)
        if color and color.set then
            local before = config[key]
            color.set(0.2, 0.4, 0.6)
            Check(config[key] == "336699", "the performance color wrote a disconnected value")
            config[key] = before
        end
    end
    local clock = Registry.Part("clock")
    for _, group in ipairs(Registry.GroupsFor(clock)) do
        for _, key in ipairs(Registry.SettingsFor(clock, group)) do
            Check(not key:find("^info%a+Color$") or key:find("^infoClock"), "clock acquired a performance color: " .. key)
        end
    end
end
local function CheckDrawer(ctx, config, before)
    Reveal("drawerStyle")
    Check(Part() == "drawer", "the drawer style is not in the Addon button drawer part")
    local drawerStyle = assert(Widget(ctx, "drawerStyle"), "drawer style is missing from Minimap's add-on settings")
    local styles = P.Suite.MinimapDrawerStyle
    local values = drawerStyle.row.values
    Check(drawerStyle.rowKind == "dropdown" and #values == 4 and values[styles.DARK].text == P.Tr("Midnight Dark"),
        "drawer style does not offer all palettes")
    drawerStyle.set(styles.DARK)
    Check(config.drawerStyle == styles.DARK, "drawer style editor did not store the selection")
    drawerStyle.set(before.drawerStyle)
    Reveal("drawerMouseover")
    local visibility = assert(Widget(ctx, "drawerMouseover"), "drawer visibility is missing")
    local modes = visibility.row.values
    Check(visibility.rowKind == "dropdown" and visibility.label == P.Tr("Drawer button visibility")
        and #modes == 2 and modes[1].text == P.Tr("Always") and modes[2].text == P.Tr("Mouseover"),
        "drawer visibility should offer Always and Mouseover")
    visibility.set(modes[2].value)
    Check(config.drawerMouseover == true and visibility.get() == modes[2].value, "Mouseover lost the saved boolean")
    visibility.set(modes[1].value)
    Check(config.drawerMouseover == false and visibility.get() == modes[1].value, "Always lost the saved boolean")
    visibility.set(before.drawerMouseover and modes[2].value or modes[1].value)
end
local function CheckRoutes(ctx, config)
    local resolver = P.HM.GetMissingSectionResolver(ctx.entry)
    Check(resolver and resolver("suite_minimap_info_clock") and Part() == "clock", "cold section link did not resolve")
    Check(resolver("suite_minimap_style_glow") and Part() == "glow", "old glow link landed wrong")
    Check(resolver("suite_minimap_dungeon") and Part() == "queueStatus", "old group finder link landed wrong")
    Check(resolver("suite_minimap_preview_offset_infoFPSX") and Part() == "fps", "old preview offset link landed wrong")
    Reveal("infoWeather")
    local weather
    for _, row in ipairs(Nav.ui.elementPanel.rows) do if row.def.key == "weather" then weather = row end end
    Check(weather and weather.switch and not P.RuleEnabled("minimap", P.catalog.minimap.rules.infoWeather)
        and Nav.ui.elementPanel.model.Locked(Nav.ui, weather.def), "an editor ignored the module being off")
    Reveal("infoClock24Hour")
    local clock = assert(Widget(ctx, "infoClock24Hour"), "clock setting missing")
    Nav.SelectPart("map")
    P.HM.GetSearchTargetPrepare(clock)()
    Check(Part() == "clock", "warm search did not reveal the clock")
    local preview = ctx.minimapPreview
    for _, handle in ipairs(preview.handles) do
        if handle.previewKey == "infoFPS" then
            config.infoFPS = true
            preview.Paint()
            preview.SelectElement(handle)
        end
    end
    Check(Part() == "fps", "the preview did not reveal the FPS part")
    -- A part's reset resets its own settings only, and never a position or size (the preview's
    -- selection bar resets those, owner 2026-12-01).
    local rules = P.catalog.minimap.rules
    config.infoWeatherSize, config.infoClockSize, config.infoWeatherX, config.infoClockX = 21, 19, 45, 63
    assert(P.SetMany("minimap", { infoWeatherShadowDistance = rules.infoWeatherShadowDistance.default + 1,
        infoClockShadowDistance = rules.infoClockShadowDistance.default + 1 }))
    local keys = Mod.inspector.ChangedKeys(Registry.Part("weather"))
    Check(Mod.rows.Reset(keys) ~= false, "the weather reset failed")
    Check(config.infoWeatherShadowDistance == rules.infoWeatherShadowDistance.default, "the weather part was not reset")
    Check(config.infoWeatherSize == 21 and config.infoWeatherX == 45, "the part's reset reset its position or size")
    Check(config.infoClockSize == 19 and config.infoClockX == 63
        and config.infoClockShadowDistance == rules.infoClockShadowDistance.default + 1, "the weather reset changed the clock")
    local combat = P.Combat
    P.Combat = function() return true end
    Check(not Nav.Reveal("infoDurabilitySize"), "combat revealed a setting")
    P.Combat = combat
end
local function CheckButtons(ctx, config)
    assert(P.Set("minimap", "dungeonButton", true))
    Reveal("dungeonAnchor")
    local corner = assert(Widget(ctx, "dungeonAnchor"), "group finder anchor is missing")
    if corner.row and corner.row.values then
        local order = {}
        for i, item in ipairs(corner.row.values) do order[i] = item.text .. "=" .. item.value end
        Check(table.concat(order, ",") == table.concat({ P.Tr("Top left") .. "=4", P.Tr("Top right") .. "=3",
            P.Tr("Bottom left") .. "=2", P.Tr("Bottom right") .. "=1" }, ","), "corner order: " .. table.concat(order, ","))
    end
    Reveal("dungeonStyle")
    local finder = assert(Widget(ctx, "dungeonStyle"))
    Check(finder.row.values[1].value == P.Suite.MinimapGroupFinderStyle.AUTO
        and finder.row.values[1].text == P.Tr("Automatic"), "the group finder style does not offer Automatic first")
    -- One text's style can be copied onto all texts in one write.
    Reveal("infoClockFont")
    local copy = assert(F.registeredControls["menu2.suite_minimap.minimap.text.styleToAll.Clock"],
        "the clock editor has no action to share its style")
    local saved = {}
    for _, key in ipairs({ "infoClockSize", "infoFPSSize", "infoDifficultySize", "infoClockOutline", "infoWeatherOutline" }) do
        saved[key] = config[key]
    end
    config.infoClockSize, config.infoClockOutline = 30, 3
    copy.scripts.OnClick(copy, "LeftButton")
    Check(config.infoFPSSize == 30 and config.infoWeatherOutline == 3 and config.infoClockSize == 30,
        "the clock style did not reach the other texts")
    Check(config.infoDifficultySize == P.catalog.minimap.rules.infoDifficultySize.max,
        "a copied size beyond a text's range was not clamped")
    for key, value in pairs(saved) do config[key] = value end
    local spec = Registry.Part("specialization")
    local listed = false
    for _, part in ipairs(Registry.PartsFor()) do listed = listed or part == spec end
    Check(listed == not P.Suite.Client.isForever, "the specialization part follows the client")
    Reveal("stylePreset")
    Check(F.registeredControls["menu2.suite_minimap.minimap.style.preset.12"], "Class Style tile is missing")
end
local function CheckZoom(ctx, config)
    Reveal("zoomButtons")
    Reveal("zoomLayout")
    local visibility, arrangement = assert(Widget(ctx, "zoomButtons")), assert(Widget(ctx, "zoomLayout"))
    local modes, placements = P.Suite.MinimapZoomButtons, P.Suite.MinimapZoomLayout
    visibility.set(modes.ALWAYS)
    M.RequestRefresh()
    Check(arrangement.enabled and #arrangement.row.values == 5, "zoom arrangement is missing its four alignments and free placement")
    arrangement.set(placements.LEFT)
    Check(config.zoomLayout == placements.LEFT, "arrangement did not write the live minimap setting")
    visibility.set(modes.HIDE)
    M.RequestRefresh()
    Check(not arrangement.enabled and config.zoomLayout == placements.LEFT, "hiding zoom buttons lost their arrangement")
end

for _, width in ipairs({ 720, 1100 }) do
    local ctx = { key = "suite_minimap", width = width, refreshers = {}, widgets = {}, sections = {},
        pageItems = {}, entry = { sections = {} } }
    F.SetCurrent(ctx)
    contexts[#contexts + 1] = ctx
    -- Build the editor at each width before testing its controls with the module disabled.
    S.Config("minimap").enabled = true
    M.pages.suite_minimap.build(ctx)
    Check(ctx.minimapSections == nil and ctx.suiteWorkspace == nil, "the accordion page is still built")
    Check(ctx.minimapPreview and Nav.ui and Nav.ui.elementPanel and Nav.ui.inspector, "the page is not on the editor shell")
    local config, before = S.Config("minimap"), {}
    config.enabled = false
    for key, value in pairs(config) do before[key] = value end
    CheckDrawer(ctx, config, before)
    Same(config, before)
    CheckPerformanceColors(ctx, config)
    Same(config, before)
    CheckRoutes(ctx, config)
    CheckButtons(ctx, config)
    for _, fn in ipairs(ctx.refreshers) do fn() end
    if width == 1100 then
        CheckArtwork(ctx, config)
        CheckZoom(ctx, config)
    end
end
-- Blizzard's queue eye: hiding it, or the group finder button that holds it,
-- locks the eye's own placement (MinimapElements.QueuePlacement).
do
    local rules, config = P.catalog.minimap.rules, S.Config("minimap")
    local saved = { config.enabled, config.queueStatusHidden, config.dungeonButton, config.queueStatusEnabled }
    local function Editable(key) return P.RuleEnabled("minimap", rules[key]) end
    config.enabled, config.queueStatusHidden, config.dungeonButton, config.queueStatusEnabled = true, false, false, true
    Check(Editable("queueStatusEnabled") and Editable("queueStatusSize") and Editable("queueStatusHidden"),
        "the queue eye's own placement is locked")
    config.dungeonButton = true
    local editable, why = P.RuleEnabled("minimap", rules.queueStatusEnabled, nil, true)
    Check(not editable and why and why:find(P.Tr(rules.dungeonButton.label), 1, true) and not Editable("queueStatusSize"),
        "the group finder button left the eye's own placement editable")
    config.dungeonButton, config.queueStatusHidden = false, true
    Check(not Editable("queueStatusEnabled") and not Editable("queueStatusSize") and Editable("queueStatusHidden"),
        "a hidden eye left its placement editable")
    config.enabled, config.queueStatusHidden, config.dungeonButton, config.queueStatusEnabled = unpack(saved, 1, 4)
end
print("Minimap editor settings: parts, artwork, shared colors, drawer, routes, reset, text style, tiles, zoom and queue eye passed")
