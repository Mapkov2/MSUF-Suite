local root = assert(arg[1])
local original, ui, P = loadfile
loadfile = function(path)
    local target = path
    local baseline, file = os.getenv("MINIMAP_LAYER_BASELINE"), os.getenv("MINIMAP_LAYER_FILE")
    if baseline and path == root .. "/" .. file then target = baseline .. "/" .. file end
    local chunk = assert(original(target))
    if path:match("/Pages/Minimap/MinimapPreview%.lua$") then
        return function(addon, namespace)
            P = namespace
            local register = P.M.RegisterControlMetadata
            P.M.RegisterControlMetadata = function(widget, ...)
                if type(rawget(widget, "previewUI")) == "table" and widget.previewUI.state then ui = widget.previewUI end
                return register(widget, ...)
            end
            chunk(addon, namespace)
            local helperRoot = os.getenv("MINIMAP_HELPER_ROOT")
            if helperRoot then
                local shared = { Fallbacks = { Identity = function(value) return value end } }
                assert(original(helperRoot .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_PreviewHelpers.lua"))(
                    "MSUF", { MSUF2 = shared, UF = { Clamp01 = function(value, fallback) return value or fallback end } })
                local H = shared.PreviewHelpers
                local layerHelpers = { CreateLayerButton = H.CreateLayerButton, LayerChipButtonOpts = H.LayerChipButtonOpts,
                    PreviewChromePalette = H.PreviewChromePalette, ApplyPreviewChrome = H.ApplyPreviewChrome,
                    FlowLayerChips = H.FlowLayerChips, RefreshSelectedLayerButtons = H.RefreshSelectedLayerButtons }
                local build = P.BuildMinimapPreview
                P.BuildMinimapPreview = function(...)
                    local previous = P.M.PreviewHelpers
                    P.M.PreviewHelpers = layerHelpers
                    local built = build(...)
                    P.M.PreviewHelpers = previous
                    return built
                end
            end
        end
    end
    return chunk
end
SUITE_OPTIONS_FIXTURE = true
SUITE_OPTIONS_FIXTURE_DATA_FIELDS = true
local fixture = assert(original(root .. "/tools/tests/suite_options_menu_contract.lua"))()
SUITE_OPTIONS_FIXTURE = nil
local ctx = { key = "suite_minimap", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
fixture.SetCurrent(ctx)
local create, watcher = CreateFrame
CreateFrame = function(...)
    local frame = create(...)
    if ui and frame:GetParent() == ui.body then watcher = frame end
    return frame
end
fixture.M.pages.suite_minimap.build(ctx)
CreateFrame, loadfile = create, original
assert(ui, "minimap preview did not build")
-- True preview: no layer chips, no Hidden or Guides chip, no preview-only layer state.
assert(ui.layerButtons == nil and ui.chips == nil and ui.state.layers == nil, "the preview kept its layer chips")
local config = P.S.Config("minimap")
local function TextButton(key)
    for _, item in ipairs(ui.textItems) do
        if (item.spec[1] == "Difficulty" and "difficultyText" or item.spec[3]) == key then return item.button end
    end
end
local fps = TextButton("fps")
-- Drawn in full: the preview never dims a sample (the fixture reports no alpha until one is set).
local function Full(frame)
    local alpha = frame:GetAlpha()
    return type(alpha) ~= "number" or alpha == 1
end
-- The setting alone decides: an FPS text that is off is not drawn, one that is on is drawn in full.
config.infoFPS = false
ui.Paint()
assert(not fps:IsShown() and ui.layerShown.fps == false, "an off FPS display is drawn")
config.infoFPS = true
ui.Paint()
assert(fps:IsShown() and Full(fps) and ui.layerShown.fps == true, "an FPS display that is on is not drawn in full")
-- The glow shows only while it is on with a strength: no fabricated sample look.
config.styleGlow, config.styleGlowAlpha = false, 0
ui.Paint()
assert(not ui.art.style.glow:IsShown() and not ui.layerShown.glow, "an off glow is drawn")
config.styleGlow = true
ui.Paint()
assert(not ui.art.style.glow:IsShown(), "a transparent glow is drawn with a sample strength")
config.styleGlowAlpha = 50
ui.Paint()
assert(ui.art.style.glow:IsShown() and ui.layerShown.glow and config.styleGlow, "a glow that is on is not drawn")
-- Every text that is on is drawn; one switched off leaves only itself out.
for _, item in ipairs(ui.textItems) do config["info" .. item.spec[1]] = true end
ui.Paint()
for _, item in ipairs(ui.textItems) do
    local key = item.spec[1] == "Difficulty" and "difficultyText" or item.spec[3]
    assert(item.button:IsShown() and Full(item.button), "enabled text missing from preview: " .. key)
    config["info" .. item.spec[1]] = false
    ui.Paint()
    assert(not item.button:IsShown(), "a text that is off is drawn: " .. key)
    for _, other in ipairs(ui.textItems) do
        if other ~= item then assert(other.button:IsShown(), "switching one text off hid a sibling") end
    end
    config["info" .. item.spec[1]] = true
    ui.Paint()
    assert(item.button:IsShown(), "a text that is on again is not drawn: " .. key)
    assert(item.button._previewLayerKey == key, "selection highlights the wrong layer")
end
-- The player arrow is part of the map, as in the game.
assert(ui.art.arrow:IsShown() and ui.art.clip:IsShown(), "player arrow or map is missing")
for _, key in ipairs({ "tracking", "calendar", "mail", "crafting", "compartment", "difficulty", "zoomGroup", "compass" }) do
    assert(P.MinimapAdapter.PartOfHandle(key), "native minimap component has no part: " .. key)
end
-- A Blizzard button follows its own switch: on draws it, off takes it out.
config.infoDifficulty, config.infoCalendarDay, config.collectButtons = false, false, false
for _, item in ipairs(ui.iconItems) do
    local key, setting = item.spec[1], item.spec[4]
    if setting and type(config[setting]) == "boolean" and item.spec[3] == "elements" and key ~= "queueStatus" then
        config[setting] = true
        ui.Paint()
        assert(item.button:IsShown() == (ui.ActiveLayer(key) or ui.layerWanted[key]), "icon drawn against its state: " .. key)
        config[setting] = false
        ui.Paint()
        assert(not item.button:IsShown(), "an icon that is off is drawn: " .. key)
        config[setting] = true
    end
end
-- An element's settings open in the editor: selecting it in the preview selects its part.
local Nav = P.EditorRegistry.Module("minimap").nav
for handleKey, part in pairs({ infoClock = "clock", infoFPS = "fps", infoLatency = "latency", infoCoordinates = "coordinates",
    infoDurability = "durability", infoLocation = "location", infoWeather = "weather", infoDifficulty = "difficulty",
    zoomGroup = "zoom", compass = "map" }) do
    assert(P.MinimapAdapter.PartOfHandle(handleKey) == part, "an element belongs to the wrong part: " .. handleKey)
    ui.SelectElement(nil, handleKey)
    local _, current = Nav.Current()
    local item = Nav.ui.checklistItem
    assert((item and item.key or current) == part, "an element opened the wrong settings: " .. handleKey .. " -> " .. tostring(current))
end
for _, handle in ipairs(ui.handles) do
    if handle._key:match("^ornament_") then assert(handle._previewLayerKey == "ornament", "artwork selection lost its layer") end
end
-- The columns keep the canvas inside the body at every width; the centre guides show only while dragging.
for _, width in ipairs({ 420, 720, 1200 }) do
    ui.body:SetWidth(width)
    local onSize = ui.body:GetScript("OnSizeChanged")
    if onSize then onSize(ui.body) end
    assert(ui.width <= width and not ui.guides[1]:IsShown(), "the canvas escapes a narrow body or idle guides show")
end
print("suite_minimap_preview_layers_contract: passed")

-- The common painter must match 70425 even before the optional runtime loads.
-- Widget absence differs from a hidden native widget and from an unbuilt root.
do
    local oldCluster, oldCalendar, oldCompartment = MinimapCluster, GameTimeFrame, AddonCompartmentFrame
    local oldBackdrop = MinimapBackdrop
    local available, shown = P.S.MinimapElementAvailable, P.S.MinimapElementPreviewShown
    P.S.MinimapElementAvailable, P.S.MinimapElementPreviewShown = nil, nil
    local function Frame(width, height)
        return {
            GetWidth=function() return width end, GetHeight=function() return height end,
            GetCenter=function() return 0,0 end, IsShown=function() return true end,
            GetEffectiveScale=function() return 1 end, IsEnabled=function() return true end,
            GetNormalTexture=function(self) return self.normal end,
        }
    end
    local function Texture(atlas, width, height)
        return {
            atlas=atlas, IsShown=function() return true end,
            GetAtlas=function(self) return self.atlas end, GetTexture=function() return nil end,
            GetTexCoord=function() return .1,.2,.12,.4,.7,.25,.72,.45 end, GetVertexColor=function() return 1,1,1,1 end,
            GetAlpha=function() return 1 end, GetSize=function() return width,height end,
            GetCenter=function() return 0,0 end, GetEffectiveScale=function() return 1 end,
            GetDesaturation=function() return 0 end,
        }
    end
    local tracking, calendar, mail, compartment = Frame(23,23), Frame(23,23), Frame(32,24), Frame(23,22)
    tracking.Button = Frame(23,23)
    tracking.Button.StateTexture = Texture("ui-hud-minimap-tracking-button",23,23)
    tracking.Button.AddTexture = Texture("ui-hud-minimap-tracking-button",23,23)
    tracking.Button.StateTexture.GetCenter = function() return 62, 44 end
    tracking.Button.StateTexture.GetEffectiveScale = function() return 2 end
    tracking.GetCenter = function() return 120, 90 end
    tracking.GetEffectiveScale = function() return 1 end
    calendar.StateTexture = Texture("ui-hud-minimap-calendar-button",23,23)
    mail.MailIcon = Texture("ui-hud-minimap-mail-icon",32,24)
    compartment.StateTexture = Texture("ui-hud-minimap-addon-indicator",23,22)
    compartment.Text = {
        IsShown=function() return true end,
        GetCenter=function() return 1, 0 end,
        GetEffectiveScale=function() return 1 end,
        GetFont=function() return "font", 12, "OUTLINE" end,
        GetText=function() return "7" end,
        GetTextColor=function() return 1, 1, 1, 1 end,
    }
    local oldMap, oldLanding = Minimap, ExpansionLandingPageMinimapButton
    local landing = Frame(35, 29)
    landing.normal = Texture("current-expansion-landing", 35, 29)
    ExpansionLandingPageMinimapButton = landing
    local zoomIn, zoomOut = Frame(17,17), Frame(17,9)
    zoomIn.normal = Texture("zoom-in",17,17)
    zoomOut.disabled = Texture("zoom-out",17,9)
    zoomOut.disabled.GetDesaturation = function() return 1 end
    zoomOut.IsEnabled = function() return false end
    zoomOut.GetDisabledTexture = function(self) return self.disabled end
    Minimap = { ZoomIn = zoomIn, ZoomOut = zoomOut }
    MinimapCluster = { Tracking=tracking, IndicatorFrame={ MailFrame=mail } }
    GameTimeFrame, AddonCompartmentFrame = calendar, compartment
    local external = Frame(32,32)
    external.visible = false
    external.IsShown = function(self) return self.visible end
    external.Icon,external.Border = Texture(nil,34,34),Texture(nil,42,42)
    external.Icon.GetTexture = function() return "Interface\\Icons\\Spell_nature_timestop" end
    external.Border.GetTexture = function() return "Interface\\Common\\RingBorder" end
    MinimapBackdrop = { ExternalEventURLButton = external }
    config.showTracking, config.showCalendar, config.showMail, config.showCompartment = true,true,true,true
    -- The row compartment and calendar: the addon drawer would hold the one,
    -- the calendar day text (all texts are on above) would replace the other.
    config.collectButtons, config.infoCalendarDay = false, false
    config.trackingIcon, config.calendarIcon = 1, 1 -- Exercise the native texture and hover layers.
    config.showCrafting, config.showDifficulty, config.infoDifficulty = true,true,false
    config.zoomButtons = P.Suite.MinimapZoomButtons.ALWAYS
    ui.Paint()
    local icons = {}
    for _,item in ipairs(ui.iconItems) do icons[item.spec[1]] = item end
    assert(not icons.crafting.button:IsShown(), "70425 absent Crafting widget still occupies a preview slot")
    assert(not icons.difficulty.button:IsShown(), "70425 absent difficulty widget still appears")
    for key, atlas in pairs({tracking="ui-hud-minimap-tracking-button",calendar="ui-hud-minimap-calendar-button",
        mail="ui-hud-minimap-mail-icon",compartment="ui-hud-minimap-addon-indicator"}) do
        assert(icons[key].button.previewIcon.atlas == atlas, "preview must mirror native " .. key .. " texture")
    end
    local icon = icons.tracking.button.previewIcon
    assert(#icon.texCoords == 8 and icon.texCoords[1] == .1 and icon.texCoords[8] == .45,
        "native atlas lost the eight texture coordinates")
    local scale = config.elementSize / 23 * ui.art.scale
    assert(math.abs(icon.points[1][4] - 4 * scale) < .001 and math.abs(icon.points[1][5] + 2 * scale) < .001,
        "scaled native child is misplaced")
    assert(icons.compartment.button.previewNative.text.text == "7", "native button text is missing")
    assert(ui.zoomItems[1].previewIcon.atlas == "zoom-in" and ui.zoomItems[2].previewIcon.atlas == "zoom-out"
        and ui.zoomItems[2]:GetHeight() == 9 * ui.art.scale, "zoom controls lost their native art or dimensions")
    local minus = ui.zoomItems[2].previewZoomOutGlyph
    assert(minus and minus.line.color[1] == .73 and minus.line:GetWidth() == 9 * ui.art.scale,
        "preview must show the shared minus at the lowest zoom")
    zoomOut.GetDisabledTexture = function() end
    ui.Paint()
    assert(not ui.zoomItems[2].previewIcon:IsShown() and minus.line:IsShown() and minus.line.color[4] == 1,
        "an unavailable native texture erased the preview's minus")
    if not P.Suite.Client.isForever then
        assert(icons.folio.button.previewIcon.atlas == "current-expansion-landing"
            and math.abs(icons.folio.button:GetWidth() - 35 * config.elementSize / 21 * .8 * ui.art.scale) < .001,
            "folio did not mirror the current expansion button")
    end
    assert(icons.tracking.button.previewNative.add:IsShown(), "native additive hover layer is missing")
    assert(not icons.tracking.backdrop:IsShown() and icons.tracking.edge == nil,
        "runtime art has a permanent preview frame or a selection underline")
    local compartmentY = icons.compartment.button.points[1][5]
    -- The absent Crafting widget cannot be forced into the preview: it takes no slot and covers none.
    assert(not icons.crafting.button:IsShown() and icons.compartment.button.points[1][5] == compartmentY,
        "an absent button was drawn or shifted a live slot")
    P.S.MinimapElementPreviewShown = function(key)
        if key == "Tracking" then return false, true end
    end
    ui.Paint()
    -- Every active element is drawn in full: the mouseover button keeps its own slot.
    assert(icons.tracking.button:IsShown() and Full(icons.tracking.button) and ui.layerWanted.tracking == false
        and icons.compartment.button.points[1][5] == compartmentY,
        "a live mouseover-only button is not drawn in full, or displaced the buttons after it")
    P.S.MinimapElementPreviewShown = nil
    assert(not icons.externalEvent.button:IsShown(), "native hidden event button appeared in preview")
    external.visible = true
    ui.Paint()
    local eventButton = icons.externalEvent.button
    assert(eventButton:IsShown() and eventButton.previewNative.border:IsShown(), "native event visibility/border not mirrored")
    assert(eventButton.previewIcon.appliedMask == eventButton.previewIconMask, "native event circular mask missing")
    for _, mapSize in ipairs({100,300,600}) do
        config.size = mapSize
        ui.Paint()
        local maskSize = config.elementSize * ui.art.scale
        assert(math.abs(eventButton.previewIconMask:GetWidth() - maskSize) < 0.001, "event mask follows hitbox instead of native artwork")
        assert(math.abs(eventButton.previewIcon:GetWidth() - maskSize * 34 / 32) < 0.001, "native event icon/frame ratio lost")
    end
    external.GetWidth = function() return {} end
    ui.Paint()
    local inset = math.min(2, eventButton:GetWidth() / 4, eventButton:GetHeight() / 4)
    assert(eventButton.previewIconMask:GetWidth() == eventButton:GetWidth() - 2 * inset,
        "compact fallback event mask has the wrong size")
    external.GetWidth = function() return 32 end
    assert(P.MinimapPreviewData.OffsetKeys("externalEvent") == "buttonExternalEventX", "event button needs independent offsets")
    local drawerSource = P.S.MinimapDrawerPreviewSource
    config.collectButtons = true
    local single = Frame(20, 20)
    local singleArt = Texture("single-addon-art", 20, 20)
    singleArt.GetObjectType = function() return "Texture" end
    singleArt.GetDrawLayer = function() return "ARTWORK", 1 end
    singleArt.GetBlendMode = function() return "BLEND" end
    single.GetRegions = function() return singleArt end
    P.S.MinimapDrawerPreviewSource = function() return true, single end
    ui.Paint()
    local drawer = icons.drawer.button
    assert(drawer.previewDrawerArt[1].atlas == "single-addon-art" and not drawer.previewIcon:IsShown(),
        "single addon button was replaced by a generic drawer toggle")
    single = nil
    local styles = P.Suite.MinimapDrawerStyle
    local media = "Interface\\AddOns\\MSUF_Suite\\Media\\"
    local previousStyle = config.drawerStyle
    for style, asset in pairs({
        [styles.FOREVER] = "SuiteIconForever.tga", [styles.MODERN] = "SuiteIconModern.tga", [styles.DARK] = "SuiteIconDark.tga",
    }) do
        config.drawerStyle = style
        ui.Paint()
        assert(drawer.previewIcon:IsShown() and drawer.previewIcon.texture == media .. asset
            and not drawer.previewDrawerArt[1]:IsShown(), "preview did not show the selected Suite badge")
    end
    config.drawerStyle = previousStyle
    P.S.MinimapDrawerPreviewSource = function() return true, nil, false end
    ui.Paint()
    assert(drawer:IsShown() and Full(drawer), "mouseover drawer toggle is not drawn in full")
    -- A second collector can load after the preview has already drawn the Suite toggle.
    local loaded = P.Suite.Client.IsAddOnLoaded
    P.Suite.Client.IsAddOnLoaded = function(name)
        if name == "MinimapButtonButton" then return true end
        return loaded(name)
    end
    ui.Paint()
    assert(not drawer:IsShown() and config.collectButtons, "MBB left a preview toggle or disabled the saved drawer")
    P.Suite.Client.IsAddOnLoaded = loaded
    ui.Paint()
    assert(drawer:IsShown() and Full(drawer), "the drawer preview did not return without MBB")
    P.S.MinimapDrawerPreviewSource = function() return false end
    ui.Paint()
    assert(not drawer:IsShown(), "empty runtime drawer left a visible toggle")
    P.S.MinimapDrawerPreviewSource = drawerSource

    local timer, flush, calls = C_Timer, nil, 0
    C_Timer = { After = function(_, callback) calls, flush = calls + 1, callback end }
    local onEvent = assert(watcher:GetScript("OnEvent"), "native preview watcher missing")
    assert(watcher._events.MINIMAP_UPDATE_TRACKING, "native preview did not subscribe while visible")
    tracking.Button.StateTexture.atlas = "native-tracking-refreshed"
    onEvent(watcher, "MINIMAP_UPDATE_TRACKING")
    onEvent(watcher, "UPDATE_PENDING_MAIL")
    assert(calls == 1, "runtime changes in one frame did not coalesce")
    flush()
    assert(icons.tracking.button.previewIcon.atlas == "native-tracking-refreshed", "native event failed to refresh the button")
    watcher:GetScript("OnHide")(watcher)
    assert(next(watcher._events) == nil, "hidden preview still listens for native changes")
    C_Timer = timer
    tracking.Button.normal = Texture("legacy-tracking",13,14)
    tracking.Button.StateTexture,tracking.Button.AddTexture = nil,nil
    ui.Paint()
    assert(icons.tracking.button.previewIcon.atlas == "legacy-tracking", "legacy normal texture path broken")
    assert(not icons.tracking.button.previewNative.add:IsShown(), "legacy path retained modern hover overlay")
    -- A restricted geometry result must only choose the fallback, never arithmetic.
    local secret = {}
    tracking.GetWidth = function() return secret end
    ui.Paint()
    assert(icons.tracking.button.previewIcon:IsShown(), "unresolved native geometry lost its sample")
    -- Blizzard's queue eye is drawn only at its own offsets: standing in for the
    -- group finder button or hidden, it has no place of its own.
    local queue = Frame(45, 45)
    queue.Eye = { texture = Texture("groupfinder-eye-single", 45, 45) }
    QueueStatusButton = queue
    config.queueStatusEnabled, config.dungeonButton, config.queueStatusHidden = true, false, false
    ui.Paint()
    assert(icons.queueStatus.button:IsShown(), "the anchored queue eye left the preview")
    config.dungeonButton = true
    ui.Paint()
    assert(not icons.queueStatus.button:IsShown() and icons.dungeon.button:IsShown(),
        "the preview drew the eye beside the group finder button it stands in for")
    config.dungeonButton, config.queueStatusHidden = false, true
    ui.Paint()
    assert(not icons.queueStatus.button:IsShown(), "the preview drew a hidden queue eye")
    config.queueStatusEnabled, config.queueStatusHidden, QueueStatusButton = false, false, nil
    MinimapCluster,GameTimeFrame,AddonCompartmentFrame = nil,nil,nil
    ui.Paint()
    assert(icons.crafting.button:IsShown(), "unbuilt native root must retain the editable cold sample")
    MinimapCluster,GameTimeFrame,AddonCompartmentFrame = oldCluster,oldCalendar,oldCompartment
    MinimapBackdrop, Minimap, ExpansionLandingPageMinimapButton = oldBackdrop, oldMap, oldLanding
    P.S.MinimapElementAvailable,P.S.MinimapElementPreviewShown = available,shown
end
print("suite_minimap_preview_layers_contract: native 70425 sources and absence passed")

-- Use the real runtime and options setters together, with the deferred menu refresh parked.
local H = assert(original(root .. "/tools/tests/suite_minimap_harness.lua"))()
local function CheckZoomArrangement(runtime)
    local layout, c = P.Suite.MinimapZoomLayout, runtime.config
    local scale = ui.art.scale
    local initialFit = scale
    local function Position(button)
        local point = button.points[1]
        return point[4], point[5]
    end
    local function Near(a, b) return math.abs(a - b) < .0001 end
    local function MatchPositions()
        local ix, iy = Position(runtime.map.ZoomIn)
        local ox, oy = Position(runtime.map.ZoomOut)
        local px, py = Position(ui.zoomItems[1])
        local mx, my = Position(ui.zoomItems[2])
        -- Moving the rightmost button past the canvas edge must refit the pair on release.
        scale = math.min(initialFit, (ui.canvas:GetWidth() - 8) / (c.size + 2 * math.max(ix, ox)))
        assert(Near(ui.art.scale, scale), "Fit did not follow the rightmost zoom button")
        assert(Near(px, ix * scale) and Near(py, iy * scale) and Near(mx, ox * scale) and Near(my, oy * scale),
            "zoom arrangement reached only one view")
        return ix, iy, ox, oy
    end
    assert(P.SetMany("minimap", { zoomInX = 21, zoomInY = 154, zoomOutX = 1, zoomOutY = 158 }))
    local ix, iy, ox, oy = MatchPositions()
    assert(c.zoomLayout == layout.FREE and ix == 19 and iy == 181 and ox == -1 and oy == 160,
        "the default moved existing independently positioned buttons")
    for _, orientation in ipairs({ layout.ABOVE, layout.BELOW, layout.LEFT, layout.RIGHT }) do
        assert(P.Set("minimap", "zoomLayout", orientation))
        local px, py, mx, my = MatchPositions()
        local dx, dy = px - mx, py + 8.5 - my - 4.5
        assert(Near(px + mx, ix + ox) and Near(py + my, iy + oy), "aligning displaced the center of the pair")
        assert((orientation == layout.ABOVE and Near(dx, 0) and dy > 0)
            or (orientation == layout.BELOW and Near(dx, 0) and dy < 0)
            or (orientation == layout.LEFT and Near(dy, 0) and dx < 0)
            or (orientation == layout.RIGHT and Near(dy, 0) and dx > 0), "zoom orientation did not align button centers")
    end
    ix, iy, ox, oy = MatchPositions()
    assert(ui.zoomGroup:IsShown(), "visible zoom controls have no joint drag handle")
    local oldCursor = GetCursorPosition
    local cursorX, cursorY = 100, 100
    GetCursorPosition = function() return cursorX, cursorY end
    local group = ui.zoomGroup
    group:GetScript("OnMouseDown")(group, "LeftButton")
    cursorX, cursorY = cursorX + 12 * scale, cursorY - 5 * scale
    group:GetScript("OnUpdate")(group)
    local px, py = Position(ui.zoomItems[1])
    local mx, my = Position(ui.zoomItems[2])
    assert(Near(px, (ix + 12) * scale) and Near(py, (iy - 5) * scale)
        and Near(mx, (ox + 12) * scale) and Near(my, (oy - 5) * scale) and c.zoomGroupX == 0,
        "dragging the group did not move both preview buttons together before committing")
    group:GetScript("OnMouseUp")(group, "LeftButton")
    GetCursorPosition = oldCursor
    local gx, gy, hx, hy = MatchPositions()
    assert(c.zoomLayout == layout.RIGHT and Near(gx, ix + 12) and Near(gy, iy - 5)
        and Near(hx, ox + 12) and Near(hy, oy - 5), "the drag did not move the pair as one group")
    ui.kit:Select(ui.zoomItems[1])
    assert(ui.kit:Nudge(7, 4))
    local nx, ny, tx, ty = MatchPositions()
    assert(c.zoomLayout == layout.FREE and Near(nx, gx + 7) and Near(ny, gy + 4)
        and Near(tx, hx) and Near(ty, hy), "moving only plus displaced minus or lost the group offset")
    ui.kit:Select(ui.zoomItems[2])
    assert(ui.kit:Nudge(-4, 3))
    px, py, mx, my = MatchPositions()
    assert(Near(px, nx) and Near(py, ny) and Near(mx, tx - 4) and Near(my, ty + 3), "moving only minus displaced plus")
end

local function CheckInviteGeometry(day, config)
    local mark, scale, source = day.invite, ui.art.scale, P.S.MinimapInfoPreviewSource
    local anchor, methods, writes = {}, {}, {}
    for index, point in pairs(P.Suite.AnchorPoints) do anchor[point] = index end
    local trial = setmetatable({ infoCalendarDaySize = 12, infoCalendarDayWidth = 8,
        infoCalendarDayAnchor = assert(anchor.LEFT) }, { __index = config })
    local function Paint() P.MinimapPreviewData.PaintText(ui, trial, day) end
    ui.art.scale = 1
    Paint()
    for _, method in ipairs({ "SetSize", "ClearAllPoints", "SetPoint", "SetShown" }) do
        methods[method] = mark[method]
        mark[method] = function(self, ...)
            writes[method] = (writes[method] or 0) + 1
            return methods[method](self, ...)
        end
    end
    local function Check(reason, side, point, relative, x, sizes, moves, toggles)
        writes = {}
        Paint()
        assert((writes.SetSize or 0) == sizes and (writes.ClearAllPoints or 0) == moves
            and (writes.SetPoint or 0) == moves and (writes.SetShown or 0) == toggles, "invite writes on " .. reason)
        local p = mark.points[1]
        assert(mark:IsShown() == (P.S.MinimapInfoPreviewSource ~= nil) and mark.width == side and mark.height == side
            and #mark.points == 1 and p[1] == point and p[2] == day.button and p[3] == relative
            and p[4] == x and p[5] == 0, "invite geometry on " .. reason)
    end
    Check("warm paint", 12, "LEFT", "LEFT", 10, 0, 0, 0)
    trial.infoCalendarDayWidth = 10
    Check("width", 12, "LEFT", "LEFT", 12, 0, 1, 0)
    trial.infoCalendarDayAnchor = assert(anchor.RIGHT)
    Check("alignment", 12, "RIGHT", "RIGHT", -12, 0, 1, 0)
    ui.art.scale = .5
    Check("zoom", 6, "RIGHT", "RIGHT", -6, 1, 1, 0)
    trial.infoCalendarDaySize = 16
    Check("font size", 8, "RIGHT", "RIGHT", -6, 1, 0, 0)
    P.S.MinimapInfoPreviewSource = nil
    Check("hide", 8, "RIGHT", "RIGHT", -6, 0, 0, 1)
    P.S.MinimapInfoPreviewSource = source
    Check("return", 8, "RIGHT", "RIGHT", -6, 0, 0, 1)
    P.S.MinimapInfoPreviewSource = nil
    Paint()
    trial.infoCalendarDayAnchor = assert(anchor.CENTER)
    Check("hidden change", 8, "RIGHT", "RIGHT", -6, 0, 0, 0)
    P.S.MinimapInfoPreviewSource = source
    Check("return centered", 8, "LEFT", "CENTER", 3.5, 0, 1, 1)
    for method, original in pairs(methods) do mark[method] = original end
    ui.art.scale = scale
    P.MinimapPreviewData.PaintText(ui, config, day)
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    local minute, pending = 33, 0
    local runtime = H.New(root, client, { beforeModules = function(W)
        W.G.GetGameTime = function() return 9, minute end
        W.G.C_Calendar.GetNumPendingInvites = function() return pending end
        W.G.date = function(fmt)
            if fmt == "%d" then return "22" end
            return { day = 22, month = 11, year = 2026, hour = 9 }
        end
        W.G.FormatShortDate = function() return "22.11.2026" end
    end })
    runtime.editModeReady = true
    H.Enable(runtime, { captured = true, infoClock = true, infoClock24Hour = true,
        infoClockDate = true, infoClockSize = 25, infoClockWidth = 120 })
    runtime.Step()
    local suite = P.S
    local oldConfig, oldSet, oldSetMany = suite.Config, suite.Set, suite.SetMany
    local oldRequest, oldMap, oldTimer = fixture.M.RequestRefresh, Minimap, C_Timer
    local flush
    C_Timer = { After = function(_, callback) flush = callback end }
    Minimap = runtime.map
    for _, button in ipairs({ Minimap.ZoomIn, Minimap.ZoomOut }) do
        button.GetNormalTexture = function() end
        button.GetDisabledTexture = function() end
    end
    suite.Config = function(id) return id == "minimap" and runtime.config or oldConfig(id) end
    suite.Set, suite.SetMany = runtime.S.Set, runtime.S.SetMany
    suite.MinimapInfoPreviewSource = runtime.S.MinimapInfoPreviewSource
    suite.SetMinimapPreviewListener = runtime.S.SetMinimapPreviewListener
    suite.MinimapZoomPreviewShown = runtime.S.MinimapZoomPreviewShown
    fixture.M.RequestRefresh = function() end
    watcher:GetScript("OnShow")(watcher)
    local clock, day
    for _, item in ipairs(ui.textItems) do
        if item.spec[1] == "Clock" then clock = item end
        if item.spec[1] == "CalendarDay" then day = item end
    end
    local label = runtime.M.infoEntries.Clock.label
    local second = runtime.M.infoEntries.Clock.clockSecond
    assert(clock.label.text == "09:33  22.11.2026" and clock.label.text == label.text,
        client .. " preview lost the date shown by the live clock")
    assert(clock.label.width == 120 * ui.art.scale, "clock width diverged from its live truncation constraint")
    do
        local draft, paint, time, oldDate, short = {}, P.PreviewConfig, GetGameTime, date, FormatShortDate
        for key, value in pairs(runtime.config) do draft[key] = value end
        GetGameTime = runtime.G.GetGameTime
        date = function() return { day = 22, month = 11, year = 2026, hour = 11, min = 33 } end
        FormatShortDate = runtime.G.FormatShortDate
        P.PreviewConfig = function(id) return id == "minimap" and draft or paint(id) end
        draft.infoClockSource, draft.infoClockDatePosition = 3, 2
        ui.Paint()
        assert(clock.label.text == "22.11.2026" and clock.clockSecond.text == "09:33 / 11:33", "cached live text masked clock preview")
        draft.infoClockDatePosition, draft.infoClockSource = 3, 2
        ui.Paint()
        assert(clock.label.text == "11:33" and clock.clockSecond.text == "22.11.2026", "clock kept the previous choice")
        P.PreviewConfig, GetGameTime, date, FormatShortDate = paint, time, oldDate, short
        ui.Paint()
        assert(clock.label.text == label.text and not clock.clockSecond:IsShown(), "clock did not restore live text")
    end
    assert(P.SetMany("minimap", { infoClockDatePosition = 2, infoClockWidth = 96, size = 260 }))
    assert(clock.label.text == label.text and clock.label.text == "22.11.2026"
        and ui.art.scale == math.max(0.2, math.min(1.5, ui.state.zoom))
        and clock.clockSecond.text == second.text and clock.clockSecond.text == "09:33" and clock.clockSecond:IsShown()
        and clock.label.width == 96 * ui.art.scale and clock.button.height == (25 * 2 + 8) * ui.art.scale,
        "settings did not repaint both views immediately with the same two-line clock geometry")
    assert(P.SetMany("minimap", { infoClockDatePosition = 3, infoClockWidth = 120 }))
    assert(clock.label.text == label.text and clock.label.text == "09:33"
        and clock.clockSecond.text == second.text and clock.clockSecond.text == "22.11.2026" and clock.clockSecond:IsShown()
        and clock.clockSecond.width == 120 * ui.art.scale,
        "reported below-clock date did not appear in both views")
    minute = 34
    runtime.Advance(61)
    assert(clock.label.text == label.text and clock.label.text:find("09:34", 1, true), "preview clock did not follow a live tick")
    -- The mouseover zoom is an active element: drawn in full and draggable while the live holder is hidden.
    assert(ui.zoomItems[1]:IsShown() and Full(ui.zoomItems[1]) and ui.layerWanted.zoom == false,
        "mouseover-only zoom is not drawn in full while the live zoom holder is hidden")
    runtime.Fire(runtime.MM.catcher, "OnEnter")
    flush()
    assert(ui.zoomItems[1]:IsShown() and ui.layerWanted.zoom == true, "preview did not follow the live zoom reveal")
    runtime.Fire(runtime.MM.catcher, "OnLeave")
    runtime.Advance(.2)
    flush()
    assert(ui.zoomItems[1]:IsShown() and Full(ui.zoomItems[1]) and ui.layerWanted.zoom == false,
        "preview did not follow the live zoom hide")
    assert(P.Set("minimap", "zoomButtons", P.Suite.MinimapZoomButtons.ALWAYS))
    assert(ui.zoomItems[1]:IsShown() and runtime.MM.zoomHolder:IsVisible(), "Always did not reveal both views immediately")
    CheckZoomArrangement(runtime)
    watcher:GetScript("OnHide")(watcher)
    flush()
    assert(P.RefreshMinimapPreview == nil, "hidden preview retained the synchronous settings callback")
    minute = 35
    runtime.Advance(61)
    assert(clock.label.text ~= label.text, "hidden preview received a live update")
    watcher:GetScript("OnShow")(watcher)
    assert(clock.label.text == label.text and clock.clockSecond.text == second.text, "reopened preview did not read the current clock")
    assert(P.Set("minimap", "infoClockDatePosition", 1))
    assert(clock.label.text == label.text and clock.label.text == "09:35  22.11.2026"
        and not clock.clockSecond:IsShown() and not second:IsShown(), "beside mode retained a second date row")
    assert(P.SetMany("minimap", { showCalendar = true, infoCalendarDay = true, infoCalendarDayReveal = 2,
        infoClock = false, infoClockReveal = 2 }))
    local function HasInvite(item)
        return item.invite and item.invite:IsShown() and item.invite.texture == "Interface\\Calendar\\EventNotification"
    end
    assert(day.button:IsShown() and day.label.text == "22" and not day.clockSecond and not HasInvite(day))
    pending = 1
    runtime.Event("CALENDAR_UPDATE_PENDING_INVITES")
    assert(runtime.M.infoEntries.CalendarDay.invite:IsShown(), client .. " live day did not receive the invite")
    assert(HasInvite(day), client .. " preview lost the day number invite")
    CheckInviteGeometry(day, runtime.config)
    assert(P.Set("minimap", "infoClock", true))
    assert(HasInvite(clock) and not HasInvite(day), client .. " preview did not move the invite to the clock")
    assert(P.Set("minimap", "infoClock", false))
    assert(HasInvite(day) and not clock.button:IsShown(), client .. " preview did not return the invite to the day")
    pending = 0
    runtime.Event("CALENDAR_UPDATE_PENDING_INVITES")
    assert(not HasInvite(day), client .. " preview kept the cleared day invite")
    assert(P.Set("minimap", "infoClock", true) and not HasInvite(clock), client .. " preview restored a stale clock invite")
    watcher:GetScript("OnHide")(watcher)
    flush()
    suite.Config, suite.Set, suite.SetMany = oldConfig, oldSet, oldSetMany
    suite.MinimapInfoPreviewSource, suite.SetMinimapPreviewListener, suite.MinimapZoomPreviewShown = nil, nil, nil
    fixture.M.RequestRefresh, Minimap, C_Timer = oldRequest, oldMap, oldTimer
end
print("suite_minimap_preview_layers_contract: live clock, zoom and immediate settings parity passed")

do
    local oldDate, oldShortDate = date, FormatShortDate
    date = function() return { day = 22, month = 11, year = 2026 } end
    FormatShortDate = function() return "22.11.2026" end
    config.infoClock, config.infoClockDate, config.infoClockDatePosition = true, true, 3
    ui.Paint()
    for _, item in ipairs(ui.textItems) do
        if item.spec[1] == "Clock" then
            assert(item.clockSecond:IsShown() and item.clockSecond.text == "22.11.2026", "cold preview lost the configured date")
        end
    end
    date, FormatShortDate = oldDate, oldShortDate
    config.infoClockDate = false
end

do
    local oldMap, oldTimer = C_Map, C_Timer
    local tile, flush = 123, nil
    C_Map = {
        GetBestMapForUnit = function() return 1 end,
        GetMapArtLayers = function() return { { layerWidth = 512, layerHeight = 512, tileWidth = 256, tileHeight = 256 } } end,
        GetMapArtLayerTextures = function() return { tile } end,
        GetPlayerMapPosition = function() return { GetXY = function() return .2, .2 end } end,
    }
    C_Timer = { After = function(_, callback) flush = callback end }
    watcher:GetScript("OnShow")(watcher)
    assert(ui.art.tiles[5].texture == 123 and ui.art.fallback:IsShown(), "partial terrain exposed the preview's backplate")
    tile = 456
    watcher:GetScript("OnEvent")(watcher, "ZONE_CHANGED_NEW_AREA")
    flush()
    assert(ui.art.tiles[5].texture == 456, "terrain remained on the old zone after a transition")
    -- Only the first 156 px of the final tile row hold map art. At 70 map
    -- pixels from the south edge a fixed crop left 83 of 262 screen pixels bare.
    local art, shapes = ui.art, P.Suite.MinimapShape
    local x, y = 410, 598
    C_Map.GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end
    C_Map.GetMapArtLayerTextures = function() return { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } end
    C_Map.GetPlayerMapPosition = function() return { GetXY = function() return x / 1002, y / 668 end } end
    local function CheckCrop(shape, size, scale, hover)
        config.shape, config.size = shape, size
        art:RefreshTerrain()
        art:Paint(config, scale, nil, hover)
        local tile = art.tiles[5]
        local point, parent, anchor, left, top = unpack(tile.points[1])
        local col, row = math.floor(x / 256), math.floor(y / 256)
        assert(tile:IsShown() and tile.texture == row * 4 + col + 1 and tile.width == tile.height)
        assert(point == "TOPLEFT" and parent == art.clip and anchor == "CENTER")
        local zoom = tile.width / 256
        assert(math.abs(left + (x % 256) * zoom) < .001 and math.abs(top - (y % 256) * zoom) < .001,
            "map slid out from under the player arrow")
        local gap = math.max(art.width / 2 - math.min(x, 1002 - x) * zoom, art.height / 2 - math.min(y, 668 - y) * zoom)
        assert(gap < .001, ("map leaves %.1f of %d pixels uncovered"):format(gap, art.height))
        return art.width / zoom
    end
    CheckCrop(shapes.SQUARE, 168, 262 / 168)
    CheckCrop(shapes.SQUARE, 198, 310 / 198)
    x, y = 70, 70
    CheckCrop(shapes.CIRCLE, 198, 1.5)
    x, y = 932, 334
    CheckCrop(shapes.WIDE, 198, 1.5)
    x, y = 501, 334
    assert(CheckCrop(shapes.SQUARE, 192, 1.5) == 384, "changed the normal in-zone map zoom")
    config.hoverResize, config.hoverWidth, config.hoverHeight = true, 120, 480
    CheckCrop(shapes.SQUARE, 192, 1.5, true)
    x, y = 501, 668
    art:RefreshTerrain()
    art:Paint(config, 1)
    assert(art.fallback:IsShown(), "missing sample at the exact map boundary")
    for _, piece in ipairs(art.tiles) do assert(not piece:IsShown(), "stale tile at the exact map boundary") end
    watcher:GetScript("OnHide")(watcher)
    C_Map, C_Timer = oldMap, oldTimer
end
