local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local function check(value, message) if not value then error(message, 2) end end
local WIDE = "Interface\\AddOns\\MSUF_Suite_Modules\\Media\\Minimap\\Wide.tga"
local SQUARE = "Interface\\ChatFrame\\ChatFrameBackground"
local ROUND = "Interface\\AddOns\\MSUF_Suite_Modules\\Media\\Minimap\\Circle.tga"

-- A saved map can be claimed at Forever world entry, before the first timer
-- runs under lockdown. First-use capture still belongs to native Edit Mode.
for _, captured in ipairs({ true, false }) do
    local W = H.New(root, "Forever")
    W.G.UnitAffectingCombat = function() return true end
    W.Suite.startingBeforeLockdown = true
    W.config.enabled, W.config.captured = true, captured
    W.S.Start()
    W.Suite.startingBeforeLockdown = nil
    check((W.map:GetParent() == W.MM.clip) == captured, "combat reload claimed the wrong native minimap")
    W.SetCombat(true)
    W.Step()
    check((W.map:GetParent() == W.MM.clip) == captured, "deferred claim changed ownership in lockdown")
end

-- Ownership: the map moves one frame late, capture waits for Edit Mode, Blizzard's
-- cluster is neutralised (never hidden) and the mover replaces MSUF's adapter.
do
    local W = H.New(root, "Mainline")
    local G, S, map, cluster = W.G, W.S, W.map, W.cluster
    local foreign = function() return "CORNER-TOPLEFT" end
    G.GetMinimapShape = foreign
    H.Enable(W)
    local MM, M, c = W.MM, W.M, W.config
    check(M.cvars == nil and W.S.catalog.minimap.cvars.rotateMinimap == true,
        "rotateMinimap must be declared once, on the catalog entry")
    -- The Minimap and ChatFrame1 frames exist on every supported client, so
    -- neither catalog entry declares an availability check.
    check(W.S.catalog.minimap.available == nil and W.S.catalog.chat.available == nil,
        "the minimap or chat catalog entry probes frames every client has")
    check(MM.host and MM.host:GetName() == "MSUFSuiteMinimap" and MM.host.roleset == "minimap", "host frame missing")
    check(map:GetParent() == W.container, "minimap reparented synchronously")
    W.Step()
    check(map:GetParent() == W.container and M.captureWaiting, "capture ran before Edit Mode applied its layout")
    W.editModeReady = true
    W.Event("EDIT_MODE_LAYOUTS_UPDATED")
    check(map:GetParent() == W.container, "layout event reparented synchronously")
    W.Step()
    check(map:GetParent() == MM.clip and M.mapOwned, "minimap was not claimed one frame later")
    check(c.captured and c.size == 198 and c.point == 3 and c.x == -11 and c.y == -31, "Blizzard geometry was not captured once")
    check(MM.host.width == 198 and MM.host.height == 198, "host size")
    local point, relative, relativePoint, x, y = MM.host:GetPoint(1)
    check(point == "TOPRIGHT" and relative == W.UIParent and relativePoint == "TOPRIGHT" and x == -11 and y == -31, "host position")
    check(map.width == 198 and map.height == 198 and map.scale == 1 and map.fixedStrata and map.fixedLevel, "map geometry/locks")
    check(map.strata == "LOW" and map.level == MM.mapLevel, "map strata/level")
    -- The options page asks whether the shape can be changed at all.
    check(S.CanShapeMinimap() == true, "a usable minimap reported that it cannot be shaped")
    local isForbidden = map.IsForbidden
    map.IsForbidden = function() return true end
    check(S.CanShapeMinimap() == false, "a forbidden minimap reported that it can be shaped")
    map.IsForbidden = isForbidden
    check(map.mask == SQUARE and map.arch == 0 and map.quest == 0 and map.task == 0, "square mask and blob scalars")
    check(W.calls.zoom == 2 and map.zoom == 0, "claim did not nudge the zoom once")
    check(cluster.shown and cluster.alpha == 0 and not cluster.mouse, "cluster must stay shown at alpha 0 without mouse")
    check(G.MinimapCompassTexture.alpha == 0 and G.MinimapBackdrop.shown and G.MinimapBackdrop.alpha == 1, "compass/backdrop handling")
    check(G.TimeManagerClockButton.alpha == 0 and not G.TimeManagerClockButton.mouse, "clock button not neutralised")
    check(cluster.ZoneTextButton.alpha == 0 and not cluster.ZoneTextButton.mouse, "zone text not neutralised")
    check(not cluster.IndicatorFrame.shown, "emptied indicator frame must not stretch the cluster")
    check(G.GetMinimapShape ~= foreign and G.GetMinimapShape() == "SQUARE", "GetMinimapShape not provided")
    local mover = W.movers["MSUFSuite.minimap/map"]
    check(mover and mover.getFrame() == MM.host and mover.isEnabled(), "mover not registered")
    check(not W.hostRecord.isEnabled(), "MSUF's duplicate minimap adapter was not claimed")
    -- Capture once: a later enable keeps the saved layout even if Blizzard's map moved.
    assert(S.Set("minimap", "enabled", false))
    check(map:GetParent() == W.container and G.GetMinimapShape == foreign and W.hostRecord.isEnabled(), "disable did not restore")
    map.center = { 300, 200 }
    assert(S.Set("minimap", "enabled", true))
    W.Step()
    check(c.point == 3 and c.x == -11 and map:GetParent() == MM.clip, "capture ran twice")
    -- Shapes: circle keeps Blizzard's round mask; wide clips a square canvas.
    local zooms = W.calls.zoom
    assert(S.Set("minimap", "shape", 2))
    check(map.mask == ROUND and map.arch == 1 and map.quest == 1 and G.GetMinimapShape() == "ROUND", "circle")
    check(not MM.clip.clips and W.calls.zoom == zooms + 2, "circle nudge/clip")
    assert(S.Set("minimap", "shape", 3))
    check(map.mask == WIDE and G.GetMinimapShape() == "SQUARE" and map.arch == 0, "wide mask")
    check(MM.host.width == 198 and MM.host.height == 132 and map.width == 198 and map.height == 198, "wide geometry")
    check(MM.clip.clips and map.hitInsets[3] == 33 and map.hitInsets[4] == 33, "wide clipping and hit insets")
    -- HybridMinimap adopts the current shape when Blizzard loads it.
    local hybrid = W.New("Frame", "HybridMinimap", map)
    hybrid.CircleMask = hybrid:CreateTexture(nil, "OVERLAY")
    hybrid.CircleMask.texture = 130871
    W.Event("ADDON_LOADED", "Blizzard_HybridMinimap")
    check(hybrid.CircleMask.texture == WIDE, "hybrid mask not adapted")
    assert(S.Set("minimap", "shape", 2))
    check(hybrid.CircleMask.texture == 130871, "hybrid circle mask")
    assert(S.Set("minimap", "shape", 1))
    check(hybrid.CircleMask.texture == SQUARE and not MM.clip.clips and map.hitInsets[3] == 0, "hybrid square")
    assert(S.Set("minimap", "enabled", false))
    check(hybrid.CircleMask.texture == 130871 and map.mask == ROUND and map.arch == 1, "hybrid/mask restore")
    print("Minimap ownership, one-frame-late claim, capture-once, shapes, masks, HybridMinimap and GetMinimapShape passed")
end

do
    local W = H.New(root, "Mainline")
    W.editModeReady = true
    local tracking = W.New("Frame", nil, W.cluster)
    W.cluster.Tracking = tracking
    local button = W.New("Button", nil, tracking)
    tracking.Button = button
    function button:RegisterCallback(event, callback) self[event] = callback end
    function button:UnregisterCallback(event) self[event] = nil end
    function button:IsMenuOpen() return self.menuOpen == true end
    H.Enable(W, { captured = true, showTracking = true, trackingMouseover = true, mapOpacity = 55 })
    W.Step()
    local slot = tracking:GetParent()
    check(W.MM.clip:GetAlpha() == .55 and W.map:GetAlpha() == 1, "opacity did not stay on the owned map clip")
    check(not slot:IsShown(), "tracking was shown while idle")
    W.Fire(W.MM.catcher, "OnEnter")
    check(slot:IsShown(), "hover did not reveal tracking")
    button.menuOpen = true
    W.Fire(W.MM.catcher, "OnLeave")
    W.Advance(.2)
    check(slot:IsShown(), "leaving the map hid the open tracking menu")
    button.menuOpen = false
    button.OnMenuClose()
    W.Advance(.2)
    check(not slot:IsShown(), "closing the tracking menu left the button exposed")
    assert(W.S.Set("minimap", "enabled", false))
    check(button.OnMenuClose == nil and tracking:GetParent() == W.cluster, "disable kept tracking ownership")
end

-- Mouseover size is opt-in, deferred from native hover scripts, and restores
-- its original geometry on leave, in Edit Mode, and when disabled.
do
    local W = H.New(root, "Mainline")
    W.editModeReady = true
    H.Enable(W, { captured = true })
    W.Step()
    local S, MM, map, catcher = W.S, W.MM, W.map, W.MM.catcher
    check(not S.Config("minimap").hoverResize and MM.host.width == 190, "mouseover resize must default off")
    W.Fire(catcher, "OnEnter"); W.Step()
    check(MM.host.width == 190 and MM.host.height == 190, "default hover changed geometry")
    W.Fire(catcher, "OnLeave"); W.Advance(0.2)

    assert(S.SetMany("minimap", { hoverResize = true, hoverWidth = 300, hoverHeight = 240 }))
    check(MM.host.width == 190 and MM.host.height == 190, "idle hover size changed the map")
    W.Fire(catcher, "OnEnter")
    check(MM.host.width == 190, "hover resized inside the native mouse event")
    W.Step()
    check(MM.host.width == 300 and MM.host.height == 240 and map.width == 300 and map.height == 300,
        "independent hover width and height")
    check(map.mask == SQUARE and MM.clip.clips and map.hitInsets[3] == 30,
        "rectangular mouseover map needs square canvas and clipped hit area")
    S.SetEditMode(true); W.Step()
    check(MM.host.width == 190 and MM.host.height == 190, "Edit Mode must use the normal mover size")
    S.SetEditMode(false); W.Step()
    check(MM.host.width == 300 and MM.host.height == 240, "leaving Edit Mode did not restore mouseover size")
    W.Fire(catcher, "OnLeave"); W.Advance(0.2); W.Step()
    check(MM.host.width == 190 and MM.host.height == 190 and not MM.clip.clips,
        "leaving hover did not restore normal size and clipping")

    assert(S.SetMany("minimap", { hoverWidth = 120, hoverHeight = 140 }))
    W.Fire(catcher, "OnEnter"); W.Step()
    check(MM.host.width == 120 and MM.host.height == 140 and map.width == 140 and map.height == 140,
        "smaller custom rectangle must use its taller side as the square canvas")
    check(map.hitInsets[1] == 10 and map.hitInsets[2] == 10, "horizontal hidden bands must not catch clicks")
    check(catcher.points[1][4] <= -70 and catcher.points[2][5] <= -50,
        "hover catcher must retain the original footprint when the map shrinks")
    assert(S.SetMany("minimap", { styleBackdrop = true, styleBackdropPadding = 4 }))
    check(MM.style.backdrop.width == 128 and MM.style.backdrop.height == 148,
        "decorative plate must follow both mouseover dimensions")
    assert(S.Set("minimap", "shape", 2)); W.Step()
    check(MM.host.width == 120 and MM.host.height == 120 and map.mask == ROUND and not MM.clip.clips,
        "circular mouseover map must remain circular")
    assert(S.Set("minimap", "shape", 3)); W.Step()
    check(MM.host.width == 120 and MM.host.height == 140 and map.mask == SQUARE and MM.clip.clips,
        "wide shape must allow a custom hover aspect ratio")
    W.Fire(catcher, "OnLeave"); W.Advance(0.2); W.Step()
    check(MM.host.width == 190 and MM.host.height == 127 and map.mask == WIDE,
        "wide shape must restore its normal ratio and mask")
    assert(S.SetMany("minimap", { hoverWidth = 190, hoverHeight = 127 }))
    W.Fire(catcher, "OnEnter"); W.Step()
    check(map.mask == SQUARE, "hovering a wide map of equal dimensions still changes its mask")
    W.Fire(catcher, "OnLeave"); W.Advance(0.2); W.Step()
    check(map.mask == WIDE, "wide mask must return after an equal-size hover")

    assert(S.SetMany("minimap", { shape = 1, hoverWidth = 120, hoverHeight = 140 }))
    W.SetCombat(true)
    W.Fire(catcher, "OnEnter"); W.Step()
    check(MM.host.width == 190, "mouseover geometry changed in combat")
    W.SetCombat(false); W.Step()
    check(MM.host.width == 120 and MM.host.height == 140, "deferred hover size did not apply after combat")
    assert(S.Set("minimap", "hoverResize", false)); W.Step()
    check(MM.host.width == 190 and MM.host.height == 190, "disabling resize did not restore normal geometry")
    print("Minimap opt-in mouseover width/height, shapes, Edit Mode, combat and restore passed")
end

-- The key only gates size. Other hover features still see the pointer.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, client)
    W.editModeReady = true
    H.Enable(W, { captured = true })
    W.Step()
    local S, MM = W.S, W.MM
    local normal = MM.host.width
    local events = W.M.context.frame.events
    assert(S.SetMany("minimap", { hoverResize = true, hoverModifier = 2 }))
    check(not events.MODIFIER_STATE_CHANGED, "watching modifiers outside the minimap")
    W.Fire(MM.catcher, "OnEnter"); W.Step()
    check(MM.hovered and MM.host.width == normal and events.MODIFIER_STATE_CHANGED,
        "unmodified hover must keep normal size and watch for the key")
    W.modifiers.alt = true
    W.Event("MODIFIER_STATE_CHANGED", "LALT", 1); W.Step()
    check(MM.host.width == normal, "wrong modifier resized the map")
    W.modifiers.shift = true
    W.Event("MODIFIER_STATE_CHANGED", "RSHIFT", 1)
    check(MM.host.width == normal, "modifier event resized synchronously")
    W.Step()
    check(MM.host.width == 300, "pressing Shift during hover did not resize")
    W.modifiers.shift = nil
    W.Event("MODIFIER_STATE_CHANGED", "RSHIFT", 0); W.Step()
    check(MM.host.width == normal, "releasing Shift did not restore normal size")
    assert(S.Set("minimap", "hoverModifier", 4)); W.Step()
    check(MM.host.width == 300, "switching to held Alt did not resize")
    W.Fire(MM.catcher, "OnLeave"); W.Advance(0.2); W.Step()
    check(MM.host.width == normal and not events.MODIFIER_STATE_CHANGED, "leaving with Alt down did not reset size and listener")
    assert(S.Set("minimap", "hoverModifier", 3))
    W.modifiers.alt, W.modifiers.ctrl = nil, true
    W.Fire(MM.catcher, "OnEnter"); W.Step()
    check(MM.host.width == 300, "Ctrl held before entering was ignored")
    S.SetEditMode(true); W.Step()
    check(MM.host.width == normal and not events.MODIFIER_STATE_CHANGED, "Edit Mode kept the modifier watch")
    S.SetEditMode(false); W.Step()
    check(MM.host.width == 300 and events.MODIFIER_STATE_CHANGED, "leaving Edit Mode ignored held Ctrl")
    W.SetCombat(true)
    W.modifiers.ctrl = nil
    W.Event("MODIFIER_STATE_CHANGED", "LCTRL", 0); W.Step()
    check(MM.host.width == 300, "releasing Ctrl resized the map in combat")
    W.SetCombat(false); W.Step()
    check(MM.host.width == normal, "leaving combat kept the released modifier size")
    assert(S.Set("minimap", "hoverResize", false)); W.Step()
    check(MM.host.width == normal and not events.MODIFIER_STATE_CHANGED, "disabling resize left a modifier watch")
end

-- Border, split apply (dirty categories) and visibility modes.
do
    local W = H.New(root, "Mainline")
    W.editModeReady = true
    H.Enable(W, { captured = true })
    W.Step()
    local S, MM, map = W.S, W.MM, W.map
    check(S.Config("minimap").size == 190 and S.Config("minimap").showLanding == 2
        and S.Config("minimap").landingIcon == 1 and S.Config("minimap").shadowSize == 0,
        "minimap defaults")
    check(S.catalog.minimap.rules.showDayNight.hidden == true and W.cluster.DielFrame == nil,
        "Retail must not offer Forever's day/night indicator")
    local edges, disc = MM.edges, MM.disc
    check(edges[1].shown and not disc.shown and not MM.shadows and edges[1].height == 1 and edges[3].width == 1,
        "default 1px square border creates no shadow textures")
    check(H.Near(edges[1].color[1], 0x33 / 255)
        and H.Near(edges[1].color[4], 0.95), "default Clean Modern border")
    assert(S.Set("minimap", "styleBackdrop", false)); W.Step()
    assert(S.SetMany("minimap", { borderSize = 3, borderColor = "ff0000" }))
    check(edges[1].height == 3 and edges[1].color[1] == 1 and edges[1].color[2] == 0, "border thickness/color")
    check(edges[1].points[1][4] == -3 and MM.host.clampInsets[1] == -3 and MM.host.clampInsets[3] == 3, "border sits outside, clamp includes it")
    assert(S.SetMany("minimap", { borderAlpha = 50, shadowSize = 9, shadowColor = "224466", shadowAlpha = 60 }))
    check(edges[1].color[4] == 0.5 and MM.shadows[1].edges[1].shown
        and MM.shadows[3].edges[4].shown and MM.host.clampInsets[1] == -12, "square border opacity and outer shadow")
    check(MM.shadows[1].edges[1].subLevel == -7 and MM.shadows[3].disc.subLevel == -5,
        "shadow draw levels must be passed after the nil texture template")
    check(H.Near(MM.shadows[1].edges[1].color[1], 0x22 / 255)
        and H.Near(MM.shadows[1].edges[1].color[4], 0.27), "shadow color and opacity")
    assert(S.Set("minimap", "showLanding", 3))
    check(W.G.ExpansionLandingPageMinimapButton:GetParent() == MM.park
        and not W.G.ExpansionLandingPageMinimapButton:IsVisible(), "Folio Never must work after applying a shadow")
    assert(S.Set("minimap", "showLanding", 2))
    assert(S.Set("minimap", "borderClassColor", true))
    check(H.Near(edges[2].color[1], 0.2) and H.Near(edges[2].color[3], 0.8), "class border")
    assert(S.Set("minimap", "shape", 2))
    local discSize = S.Config("minimap").size + 6
    check(disc.shown and not edges[1].shown and disc.width == discSize and disc.height == discSize, "round border disc")
    check(H.Near(disc.vertex[2], 0.4) and disc.texture:find("Circle.tga", 1, true), "disc art and tint")
    check(MM.shadows[1].disc.shown and not MM.shadows[1].edges[1].shown, "round shadow follows map shape")
    -- The shadow's switch (E19): off hides it and keeps its size, on brings it back as it was.
    assert(S.Set("minimap", "shadowShown", false))
    check(not MM.shadows[1].disc.shown and MM.host.clampInsets[1] == -3 and S.Config("minimap").shadowSize == 9,
        "Show outer shadow off did not hide the shadow, or lost its size")
    assert(S.Set("minimap", "shadowShown", true))
    check(MM.shadows[1].disc.shown, "Show outer shadow on did not bring the shadow back")
    assert(S.Set("minimap", "shadowSize", 0))
    check(not MM.shadows[1].disc.shown and MM.host.clampInsets[1] == -3, "shadow can be removed")
    assert(S.Set("minimap", "borderSize", 0))
    check(not disc.shown and not edges[1].shown, "zero border")
    -- The border and each shadow step are one ring: the same edge geometry
    -- from an inner to an outer distance around the host.
    assert(S.SetMany("minimap", { shape = 1, borderSize = 2, shadowSize = 6 }))
    local ring = MM.shadows[2].edges
    check(edges[3].points[1][4] == 0 and edges[1].points[1][4] == -2 and edges[1].points[1][5] == 0
        and H.Near(ring[1].points[1][4], -6) and H.Near(ring[1].points[1][5], 4) and H.Near(ring[1].height, 2)
        and H.Near(ring[3].points[1][4], -4) and H.Near(ring[3].width, 2), "border and shadow rings")
    assert(S.SetMany("minimap", { shape = 2, borderSize = 0, shadowSize = 0 }))
    -- Split apply: only the touched category re-runs; only geometry nudges the map.
    local masks, zooms, sizes = W.calls.mask, W.calls.zoom, W.calls["SetSize:Minimap"]
    assert(S.Set("minimap", "infoClockColor", "00ff00"))
    assert(S.Set("minimap", "borderColor", "0000ff"))
    check(W.calls.mask == masks and W.calls.zoom == zooms and W.calls["SetSize:Minimap"] == sizes, "texts/border re-rendered the map")
    assert(S.Set("minimap", "elementSpacing", 6))
    check(W.calls.mask == masks and W.calls.zoom == zooms, "element spacing re-rendered the map")
    check(select(5, W.G.GameTimeFrame:GetParent():GetPoint(1)) == -27, "row spacing not applied")
    assert(S.Set("minimap", "x", -40))
    check(W.calls.mask == masks and W.calls.zoom == zooms and select(4, MM.host:GetPoint(1)) == -40, "moving re-rendered the map")
    assert(S.Set("minimap", "size", 240))
    check(W.calls.mask == masks + 1 and W.calls.zoom == zooms + 2 and map.width == 240 and MM.host.width == 240, "resize must nudge once")
    -- Visibility: combat conditions use a state driver registered out of combat only.
    local host = MM.host
    assert(S.Set("minimap", "visibility", 2))
    check(host.stateDriver == "[combat] show; hide" and not host.shown, "in-combat driver")
    W.SetCombat(true)
    check(host.shown, "driver did not show the map in combat")
    check(not S.Set("minimap", "visibility", 1), "settings must refuse combat edits")
    W.SetCombat(false)
    check(not host.shown, "driver did not hide the map after combat")
    assert(S.Set("minimap", "visibility", 3))
    check(host.stateDriver == "[combat] hide; show" and host.shown, "out-of-combat driver")
    assert(S.Set("minimap", "visibility", 5))
    check(host.stateDriver == nil and not host.shown, "never")
    S.SetEditMode(true)
    check(host.shown and host.stateDriver == nil, "edit mode must show the map")
    S.SetEditMode(false)
    check(not host.shown, "edit mode end did not restore never")
    assert(S.Set("minimap", "visibility", 4))
    local catcher = MM.catcher
    check(catcher:GetParent() == W.UIParent and catcher.shown and not host.shown, "mouseover catcher")
    check(catcher.clicks == false and catcher.motion == true and catcher.propagate == true, "catcher must pass clicks and propagate motion")
    check(catcher.level > W.map.level, "hidden mouseover map needs a wake area")
    W.Fire(catcher, "OnEnter")
    check(host.shown and catcher.level < W.map.level, "visible map must sit above its hover catcher")
    W.Fire(catcher, "OnLeave")
    check(host.shown, "leave must wait for the grace period")
    W.Advance(0.2)
    check(not host.shown and catcher.level > W.map.level, "leave did not restore the wake area")
    W.SetCombat(true)
    W.Fire(catcher, "OnEnter")
    check(not host.shown, "protected map shown in combat")
    W.SetCombat(false)
    check(host.shown, "queued mouseover state was not applied after combat")
    assert(S.Set("minimap", "visibility", 1))
    check(host.shown and catcher:GetParent() == host and catcher.level < W.map.level, "always")
    print("Minimap border, split apply categories and visibility (state driver, never, edit mode, mouseover) passed")
end

-- Input: wheel zoom, reset timer, middle click, zoom buttons and hover reveal.
do
    local W = H.New(root, "Mainline")
    W.editModeReady = true
    local calendar, worldMap = 0, 0
    W.G.ToggleCalendar = function() calendar = calendar + 1 end
    -- No secure click reaches the map's mouse handler: the world map opens
    -- through Blizzard's panel manager, never through ToggleWorldMap.
    W.G.ToggleWorldMap = function() error("ToggleWorldMap ran from the addon's code") end
    local function MapCalls()
        worldMap = 0
        for _, call in ipairs(W.panelCalls) do
            if call.frame == W.G.WorldMapFrame then worldMap = worldMap + 1 end
        end
        return worldMap
    end
    local nativeClicks = {}
    local nativeMouseUp = function(_, button)
        nativeClicks[button] = (nativeClicks[button] or 0) + 1
    end
    local nativeWheel = function() error("native wheel should be replaced while enabled") end
    W.map:SetScript("OnMouseUp", nativeMouseUp)
    W.map:SetScript("OnMouseWheel", nativeWheel)
    H.Enable(W, { captured = true })
    W.Step()
    local S, MM, map = W.S, W.MM, W.map
    local holder, catcher = MM.zoomHolder, MM.catcher
    check(map:GetScript("OnMouseUp") == nativeMouseUp and map.mouse and map.wheel, "native map must own pings and wheel input")
    check(not MM.host.mouse and not MM.clip.mouse and not holder.mouse,
        "passive minimap layers must not intercept clicks")
    check(catcher.level < map.level and #map.hookedScripts.OnEnter == 1,
        "map must stay above its motion catcher and drive hover itself")
    local wheel = map:GetScript("OnMouseWheel")
    wheel(map, 1)
    check(map.zoom == 1 and W.Pending(5) == 0, "wheel zoom without reset")
    assert(S.Set("minimap", "zoomResetSeconds", 5))
    wheel(map, 1)
    check(map.zoom == 2 and W.Pending(5) == 1, "reset armed by wheel")
    wheel(map, -1)
    check(map.zoom == 1 and W.Pending(5) == 1, "re-arm must cancel the previous timer")
    for _ = 1, 8 do wheel(map, 1) end
    check(map.zoom == 5, "zoom capped at the last level")
    local before = W.Pending(5)
    wheel(map, 1)
    check(W.Pending(5) == before, "a no-op wheel re-armed the reset")
    W.Advance(5)
    check(map.zoom == 0 and map.ZoomOut.enabled == false, "zoom reset / button state")
    -- Blizzard's zoom buttons live in the suite holder; their clicks re-arm the reset.
    local zoomIn, zoomOut = map.ZoomIn, map.ZoomOut
    check(zoomIn:GetParent() == holder and zoomOut:GetParent() == holder and zoomIn.shown and zoomOut.shown, "zoom buttons adopted")
    local scaleIn, scaleOut = zoomIn:GetScale(), zoomOut:GetScale()
    assert(S.Set("minimap", "zoomInScale", 150))
    check(zoomIn:GetScale() == scaleIn * 1.5 and zoomOut:GetScale() == scaleOut, "independent zoom scale")
    assert(S.Set("minimap", "zoomInScale", 100))
    check(zoomIn:GetScale() == scaleIn, "zoom scale must not compound")
    local minus
    for _, child in ipairs({ holder:GetChildren() }) do
        if child.kind == "Frame" and select(2, child:GetPoint(1)) == zoomOut then minus = child end
    end
    check(minus and not minus.mouse and minus.level > zoomOut.level and minus.regions[2].color[1] == .73,
        "native minimum zoom must have a readable disabled minus without intercepting the button")
    check(minus.regions[2].width == 9 and minus.regions[2].height == 2, "runtime zoom-out glyph lost its visible stroke")
    assert(S.SetMany("minimap", { zoomInX = 30, zoomInY = 10 }))
    check(select(4, zoomIn:GetPoint(1)) == 28 and select(5, zoomIn:GetPoint(1)) == 37
        and select(4, zoomOut:GetPoint(1)) == -2, "zoom buttons need independent offsets")
    assert(S.SetMany("minimap", { zoomInX = 0, zoomInY = 0 }))
    check(not holder.shown and catcher.shown, "mouseover zoom buttons start hidden")
    zoomIn:SetScript("OnClick", function() map:SetZoom(map:GetZoom() + 1) end)
    zoomIn:Click()
    check(map.zoom == 1 and W.Pending(5) == 1, "zoom button click did not arm the reset")
    zoomOut:SetEnabled(true)
    W.Fire(catcher, "OnEnter")
    check(holder.shown, "hover did not reveal zoom buttons")
    check(minus:IsVisible() and minus.regions[2].color[1] == 1, "hovered, enabled zoom-out did not display the active minus")
    W.Blizzard(function() zoomIn:Hide() end)
    check(zoomIn.shown, "Blizzard's leave-hide must not win inside the holder")
    W.Fire(catcher, "OnLeave"); W.Advance(0.2)
    check(not holder.shown, "leave did not hide zoom buttons")
    check(not minus:IsVisible(), "minus remained visible after the mouseover holder hid")
    assert(S.Set("minimap", "zoomButtons", 2))
    check(holder.shown, "always-shown zoom buttons")
    assert(S.Set("minimap", "zoomButtons", 3))
    check(zoomIn:GetParent() == MM.park and not MM.park.shown, "hidden zoom buttons must be parked")
    check(not minus:IsShown(), "Hide left the zoom-out artwork attached to the map")
    W.Blizzard(function() zoomIn:Show() end)
    check(not zoomIn:IsVisible(), "parked zoom buttons rendered")
    -- Scroll zoom off hands the wheel to the camera.
    assert(S.Set("minimap", "scrollZoom", false))
    check(not map.wheel, "wheel not released")
    wheel(map, 1)
    check(map.zoom == 1, "disabled wheel zoomed")
    assert(S.Set("minimap", "scrollZoom", true))
    check(map.wheel, "wheel not restored")
    -- Middle click: tracking menu, calendar, world map; nothing in combat.
    local mouseUp = W.MapMouseUp
    local tracking = W.cluster.Tracking.Button
    mouseUp("MiddleButton")
    check(tracking.menuOpen, "tracking menu not opened")
    mouseUp("MiddleButton")
    check(not tracking.menuOpen, "tracking menu not toggled")
    mouseUp("LeftButton")
    mouseUp("RightButton")
    check(not tracking.menuOpen and nativeClicks.LeftButton == 1 and nativeClicks.RightButton == 1,
        "native map clicks were swallowed")
    check(nativeClicks.MiddleButton == nil, "middle action also pinged the map")
    assert(S.Set("minimap", "middleClick", 3)); mouseUp("MiddleButton")
    assert(S.Set("minimap", "middleClick", 4)); mouseUp("MiddleButton")
    check(calendar == 1 and MapCalls() == 1 and W.panelCalls[1].shown and W.G.WorldMapFrame.shown,
        "calendar/world map actions")
    mouseUp("MiddleButton")
    check(MapCalls() == 2 and not W.panelCalls[2].shown and not W.G.WorldMapFrame.shown,
        "a second middle click did not close the world map")
    W.gameRules[W.G.Enum.GameRule.WorldMapDisabled] = true
    mouseUp("MiddleButton")
    W.gameRules[W.G.Enum.GameRule.WorldMapDisabled] = nil
    check(MapCalls() == 2, "middle click opened a world map the game rules disable")
    W.SetCombat(true); mouseUp("MiddleButton"); W.SetCombat(false)
    check(MapCalls() == 2, "middle click acted in combat")
    assert(S.Set("minimap", "middleClick", 1)); mouseUp("MiddleButton")
    check(MapCalls() == 2, "middle click nothing")
    -- Rotation: 1 leaves Blizzard's CVar alone and returns a suite write.
    assert(S.Set("minimap", "rotate", 2))
    check(W.cvars.rotateMinimap == "1", "rotate with player")
    W.cvars.rotateMinimap = "0" -- Blizzard Edit Mode applies its layout's rotation
    W.Event("EDIT_MODE_LAYOUTS_UPDATED")
    check(W.cvars.rotateMinimap == "0", "rotation re-applied inside Blizzard's handler")
    W.Step()
    check(W.cvars.rotateMinimap == "1", "an Edit Mode layout overrode the suite rotation")
    assert(S.Set("minimap", "rotate", 1))
    check(W.cvars.rotateMinimap == "0", "rotation not returned to Blizzard's value")
    assert(S.Set("minimap", "rotate", 3))
    W.cvars.rotateMinimap = "1"
    assert(S.Set("minimap", "enabled", false))
    check(map:GetScript("OnMouseUp") == nativeMouseUp and map:GetScript("OnMouseWheel") == nativeWheel,
        "native map scripts not restored")
    check(W.cvars.rotateMinimap == "1", "a later user change must survive disable")
    check(zoomIn:GetParent() == map and not zoomIn.shown and not zoomOut.shown, "zoom buttons not restored")
    print("Minimap wheel zoom, zoom reset, zoom buttons, middle click, rotation and hover reveal passed")
end

-- Micro menu: a Suite-owned flyout of secure "click" buttons. A row's hardware
-- click makes SecureActionButton_OnClick click Blizzard's micro button from
-- secure code; addon code never calls Click() on it. Listed are the buttons
-- in Blizzard's micro menu (MicroMenuMixin:AddButton sets layoutIndex) that
-- are shown; Forever's menu leaves PlayerSpellsMicroButton out. The game menu
-- button acts only while the cursor is over it, so it is never offered.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, client, { clientCombatOrder = true })
    W.editModeReady = true
    local G = W.G
    local opened, secureOpens = {}, 0
    local function Micro(name, index, shown, enabled)
        local button = W.New("Button", name, W.UIParent)
        button.layoutIndex, button.shown, button.enabled = index, shown ~= false, enabled ~= false
        button:SetScript("OnClick", function()
            opened[#opened + 1] = name
            if W.secure then secureOpens = secureOpens + 1 end
        end)
        return button
    end
    Micro("CharacterMicroButton", 1)
    if client == "Forever" then
        Micro("PlayerSpellsMicroButton", nil)
        Micro("SpellbookMicroButton", 2)
        Micro("TalentMicroButton", 3)
    else
        Micro("PlayerSpellsMicroButton", 2)
    end
    Micro("GuildMicroButton", 4, true, false)
    Micro("HelpMicroButton", 5, false)
    local game = Micro("MainMenuMicroButton", 6)
    -- MainMenuMicroButtonMixin:OnClick (Blizzard_MicroMenu, both clients).
    game:SetScript("OnClick", function(self) if self:IsMouseOver() then opened[#opened + 1] = "game" end end)
    H.Enable(W, { captured = true, middleClick = 5 })
    W.Step()
    local MM, map = W.MM, W.map
    local function mouseUp(_, button) W.MapMouseUp(button) end
    mouseUp(map, "MiddleButton")
    local flyout = MM.microMenu
    check(flyout and flyout.shown, client .. ": middle click did not open the micro menu")
    local function Rows()
        local list = {}
        for _, child in ipairs({ flyout:GetChildren() }) do
            if child.shown and child:GetAttribute("type") == "click" then list[#list + 1] = child end
        end
        return list
    end
    local rows = Rows()
    local expected = client == "Forever"
        and { "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton", "GuildMicroButton" }
        or { "CharacterMicroButton", "PlayerSpellsMicroButton", "GuildMicroButton" }
    check(#rows == #expected, client .. ": micro menu lists " .. #rows .. " entries, expected " .. #expected)
    for i, name in ipairs(expected) do
        check(rows[i] and rows[i]:GetAttribute("clickbutton") == G[name] and rows[i].protected,
            client .. ": micro menu entry " .. i .. " is not a secure click on " .. name)
    end
    check(rows[#rows].enabled == false, client .. ": a disabled micro button got a clickable entry")
    W.HardwareClick(rows[1])
    check(opened[1] == "CharacterMicroButton" and secureOpens == 1 and not flyout.shown,
        client .. ": a micro menu choice did not open Blizzard's panel from secure code")
    mouseUp(map, "MiddleButton")
    W.HardwareClick(Rows()[#expected])
    check(#opened == 1 and flyout.shown, client .. ": a disabled micro button opened its panel")
    W.Event("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(not flyout.shown, client .. ": a click elsewhere left the micro menu open")
    -- Combat starts with PLAYER_REGEN_DISABLED before the lockdown: the
    -- protected flyout closes then; in combat it does not open.
    mouseUp(map, "MiddleButton")
    W.SetCombat(true)
    check(not flyout.shown, client .. ": combat start left the micro menu open")
    mouseUp(map, "MiddleButton")
    check(not flyout.shown, client .. ": the micro menu opened in combat")
    W.SetCombat(false)
    -- The UI hides and returns around an open flyout (a movie, Alt-Z).
    mouseUp(map, "MiddleButton")
    W.UIParent:Hide()
    W.UIParent:Show()
    check(flyout:IsVisible(), client .. ": the micro menu did not return with the UI")
    W.Event("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(not flyout.shown, client .. ": a click elsewhere left the micro menu open after the UI was hidden once")
    mouseUp(map, "MiddleButton")
    W.UIParent:Hide()
    W.UIParent:Show()
    W.SetCombat(true)
    check(not flyout.shown, client .. ": combat start left the micro menu open after the UI was hidden once")
    W.SetCombat(false)
    mouseUp(map, "MiddleButton")
    W.UIParent:Hide()
    W.SetCombat(true)
    W.Blizzard(function() W.UIParent:Show() end)
    check(not flyout.shown, client .. ": a fight that began while the UI was hidden brought the micro menu back")
    W.SetCombat(false)
    local events = W.M.context.frame.events
    check(not events.GLOBAL_MOUSE_DOWN and not events.PLAYER_REGEN_DISABLED, client .. ": the closed micro menu still listens")
    mouseUp(map, "MiddleButton")
    assert(W.S.Set("minimap", "enabled", false))
    check(not flyout.shown, client .. ": disable left the micro menu open")
end
print("Minimap micro menu: secure click flyout, listed buttons, disabled entries, click-away, combat edge and disable passed")

local function Anchor(frame)
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    return point, relative, relativePoint, x, y
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, client)
    W.editModeReady = true
    local mail = W.cluster.IndicatorFrame.MailFrame
    local icon = mail:CreateTexture(nil, "ARTWORK")
    icon:SetAtlas(client == "Forever" and "ui-hud-minimap-mail-icon" or "ui-hud-minimap-mail-up")
    function icon:GetAtlas() return self.atlas end
    mail.MailIcon = icon
    if client == "Mainline" then
        mail.NewMailAnim = mail:CreateAnimationGroup()
    end
    -- Blizzard's OnHide resets the artwork, including when an ancestor hides.
    mail:SetScript("OnHide", function()
        if mail.NewMailAnim then mail.NewMailAnim:Stop() end
        icon:Hide()
    end)
    W.Blizzard(function() mail:Show() end)
    H.Enable(W, { captured = true })
    W.Step()
    local fallback = mail.regions[2]
    check(mail:IsVisible() and not icon:IsShown(), "mail artwork reset was not reproduced")
    check(fallback and fallback:IsVisible() and fallback.atlas == icon.atlas and select(2, fallback:GetPoint()) == icon,
        "unread mail must recover its native artwork and anchor when the Suite host appears")

    assert(W.S.Set("minimap", "showMail", false))
    check(not fallback:IsVisible() and not fallback:IsShown(), "disabling mail must hide the fallback")
    assert(W.S.Set("minimap", "showMail", true))
    check(fallback:IsVisible() and #mail.regions == 2, "re-enabling mail must reuse its fallback")

    if mail.NewMailAnim then
        W.Blizzard(function() mail.NewMailAnim:Play(); mail:GetParent():Layout() end)
        W.Step()
        check(not fallback:IsShown(), "the native mail animation must have the artwork to itself")
        W.Blizzard(function() mail.NewMailAnim:Stop() end)
    end
    W.Blizzard(function() icon:Show(); mail:GetParent():Layout() end)
    W.Step()
    check(not fallback:IsShown() and icon:IsVisible(), "native artwork must take precedence when it returns")
    W.Blizzard(function() W.MM.host:Hide(); W.MM.host:Show() end)
    W.Step()
    check(fallback:IsVisible() and not icon:IsShown(), "mail must reappear after its host was hidden")
    W.Blizzard(function() mail:Hide(); mail:GetParent():Layout() end)
    W.Step()
    check(not fallback:IsShown() and not mail:IsVisible(), "clearing new mail must clear the indicator")
    W.Blizzard(function() mail:Show(); mail:GetParent():Layout() end)
    W.Step()
    check(fallback:IsVisible(), "unread mail with missing native artwork must recover again")
    assert(W.S.Set("minimap", "enabled", false))
    check(not fallback:IsShown(), "releasing the minimap must hide its fallback")
end

-- Retail element row: Blizzard's own buttons in suite slots, packed by visibility.
do
    local W = H.New(root, "Mainline")
    W.editModeReady = true
    -- The simulator includes animation groups in GetChildren. The 12.2
    -- client may restrict a returned frame or its HasScript result.
    local animation = W.New("AnimationGroup", nil, W.G.GameTimeFrame)
    local obscured = W.New("Frame", nil, W.G.GameTimeFrame)
    function obscured:HasScript(key)
        if key == "OnLeave" then return W.secret end
        return true
    end
    H.Enable(W, { captured = true })
    W.Step()
    local G, S, MM, cluster = W.G, W.S, W.MM, W.cluster
    MM.HookHover(W.secret)
    check(not animation.hookedScripts.OnEnter and not obscured.hookedScripts.OnEnter,
        "unusable hover scripts left a partial hook")
    local host = MM.host
    local tracking, calendar = cluster.Tracking, G.GameTimeFrame
    local mail, crafting = cluster.IndicatorFrame.MailFrame, cluster.IndicatorFrame.CraftingOrderFrame
    local compartment, difficulty, landing = G.AddonCompartmentFrame, cluster.InstanceDifficulty, G.ExpansionLandingPageMinimapButton
    check(S.MinimapElementAvailable("Tracking") and S.MinimapElementAvailable("Crafting") and S.MinimapElementAvailable("Landing"), "retail availability")
    check(S.MinimapElementAvailable("Compartment") and S.MinimapElementAvailable("Difficulty") and not S.MinimapElementAvailable("Bogus"), "availability")
    local defaultMode, guildMode = W.New("Frame", "DifficultyDefault", difficulty), W.New("Frame", "DifficultyGuild", difficulty)
    difficulty.ContentModes = { defaultMode, guildMode }
    defaultMode:Hide(); guildMode:Hide()
    check(S.MinimapElementPreviewShown("Difficulty") == false,
        "preview must hide an empty difficulty banner even while its outer frame is shown")
    defaultMode:Show()
    local previewFrame, previewMode = S.MinimapDifficultyPreviewSource()
    check(previewFrame == difficulty and previewMode == defaultMode and S.MinimapElementPreviewShown("Difficulty") == true,
        "preview must use the active Blizzard difficulty content")
    difficulty.ContentModes = {}
    local trackingSlot, calendarSlot = tracking:GetParent(), calendar:GetParent()
    check(trackingSlot:GetParent() == host and trackingSlot ~= calendarSlot, "tracking/calendar slots")
    check(MM.catcher.level < tracking.level and MM.catcher.level < calendar.level
        and #tracking.Button.hookedScripts.OnEnter == 1 and #calendar.hookedScripts.OnEnter == 1,
        "native tracking and calendar buttons must be above the hover catcher")
    W.Fire(MM.catcher, "OnEnter")
    W.Fire(W.map, "OnLeave")
    W.Fire(tracking.Button, "OnEnter")
    W.Advance(0.2)
    check(MM.hovered, "entering tracking button lost hover reveal")
    W.Fire(tracking.Button, "OnLeave")
    W.Advance(0.2)
    W.Fire(calendar, "OnEnter")
    check(MM.hovered, "calendar button did not drive hover reveal")
    W.Fire(calendar, "OnLeave")
    W.Advance(0.2)
    check(H.Near(tracking.scale, 21 / 17) and H.Near(calendar.scale, 21 / 19), "buttons scaled to the element size")
    local p, rel, rp, x, y = Anchor(trackingSlot)
    check(p == "TOPRIGHT" and rel == host and rp == "TOPLEFT" and x == -5 and y == 0, "row mode 1 starts outside the top-left corner")
    check(select(5, Anchor(calendarSlot)) == -23, "second row button")
    check(mail:GetParent() ~= cluster.IndicatorFrame and not mail.shown, "hidden mail keeps an empty slot")
    check(S.MinimapElementPreviewShown("Mail") == false, "hidden native mail must stay hidden in the preview")
    check(compartment:GetParent() == MM.park, "compartment is off by default")
    -- Blizzard shows mail and asks its parent to lay out (MailFrame:GetParent():Layout()).
    W.Blizzard(function() mail:Show(); mail:GetParent():Layout() end)
    check(select(5, Anchor(mail:GetParent())) ~= -46, "row re-packed synchronously inside Blizzard's call")
    W.Step()
    check(select(5, Anchor(mail:GetParent())) == -46, "mail not placed in the row")
    check(S.MinimapElementPreviewShown("Mail") == true, "visible native mail must appear in the preview")
    W.Blizzard(function() crafting:Show() end)
    W.Step()
    check(select(5, Anchor(crafting:GetParent())) == -69, "crafting not appended")
    W.Blizzard(function() mail:Hide() end)
    W.Step()
    check(select(5, Anchor(crafting:GetParent())) == -46, "row not re-packed after hide")
    assert(S.Set("minimap", "showCrafting", false))
    check(crafting:GetParent() == MM.park and not crafting:IsVisible(), "crafting toggle")
    assert(S.Set("minimap", "elementRow", 6))
    p, rel, rp, x, y = Anchor(trackingSlot)
    check(p == "TOPLEFT" and rp == "BOTTOMLEFT" and x == 0 and y == -5 and select(4, Anchor(calendarSlot)) == 23, "row mode 6")
    assert(S.SetMany("minimap", { buttonTrackingX = 31, buttonTrackingY = 12 }))
    p, rel, rp, x, y = Anchor(trackingSlot)
    check(x == 31 and y == 7 and select(4, Anchor(calendarSlot)) == 23,
        "tracking offset moves only its native slot")
    assert(S.SetMany("minimap", { buttonTrackingX = 0, buttonTrackingY = 0 }))
    local nativePixel = MM.Pixel
    MM.Pixel = function() return 0.8 end
    MM.LayoutElements()
    local _, _, _, snappedX, snappedY = Anchor(trackingSlot)
    check(H.Near(snappedX, MM.Snap(snappedX, 0.8))
        and H.Near(snappedY, MM.Snap(snappedY, 0.8))
        and H.Near(trackingSlot.width, MM.Snap(21, 0.8)),
        "row icon and offset did not align to physical pixels")
    MM.Pixel = nativePixel
    MM.LayoutElements()
    -- Corners: difficulty flag top-right, landing button bottom-left.
    local difficultySlot = difficulty:GetParent()
    p, rel, rp, x, y = Anchor(difficultySlot)
    check(difficultySlot:GetParent() == host and p == "TOPRIGHT" and rp == "TOPRIGHT" and x == -2 and y == -2, "difficulty corner")
    local landingSlot = landing:GetParent()
    check(not landingSlot.shown, "expansion button defaults to mouseover")
    assert(S.Set("minimap", "showLanding", 1))
    check(select(1, Anchor(landingSlot)) == "BOTTOMLEFT" and H.Near(landing.scale, 0.8) and landingSlot.shown, "landing corner")
    assert(S.SetMany("minimap", { landingX = 18, landingY = 12, difficultyButtonX = -16, difficultyButtonY = 10 }))
    check(select(4, Anchor(landingSlot)) == 20 and select(5, Anchor(landingSlot)) == 14,
        "Folio preview offsets did not reach the native slot")
    check(select(4, Anchor(difficultySlot)) == -18 and select(5, Anchor(difficultySlot)) == 8,
        "difficulty preview offsets did not reach the native slot")
    assert(S.SetMany("minimap", { landingX = 0, landingY = 0, difficultyButtonX = 0, difficultyButtonY = 0 }))
    assert(S.Set("minimap", "landingIcon", 2))
    check(MM.landingBadge and MM.landingBadge.shown and MM.landingBadge:GetParent() == landing
        and MM.landingBadge.mouse == false, "alternative expansion icon keeps native button interactive")
    local landingClicks = 0
    landing:SetScript("OnClick", function() landingClicks = landingClicks + 1 end)
    landing:Click()
    check(landingClicks == 1, "alternative icon must not replace the native click handler")
    landing.protected = true
    W.SetCombat(true)
    W.Event("ADDON_LOADED", "Blizzard_ExpansionLandingPage")
    W.Step()
    W.SetCombat(false)
    W.Step()
    check(MM.landingBadge.shown, "protected expansion icon must defer safely in combat")
    landing.protected = nil
    assert(S.Set("minimap", "landingIcon", 1))
    check(not MM.landingBadge.shown, "Blizzard expansion artwork restores")
    assert(S.Set("minimap", "infoDifficulty", true))
    check(difficulty:GetParent() == MM.park, "difficulty text must suppress Blizzard's flag")
    -- Blizzard re-anchors or reparents the landing button after loading screens.
    W.Blizzard(function() landing:SetPoint("TOPLEFT", -3, -150) end)
    W.Blizzard(function() landing:SetParent(G.MinimapBackdrop) end)
    check(landing:GetParent() == G.MinimapBackdrop, "re-assert ran inside Blizzard's call")
    W.Step()
    check(landing:GetParent() == landingSlot and landing:GetNumPoints() == 1 and Anchor(landing) == "BOTTOMLEFT", "landing not re-asserted")
    W.Blizzard(function() tracking:SetPoint("RIGHT", cluster.BorderTop, "LEFT", -2, 0) end)
    W.Event("PLAYER_ENTERING_WORLD")
    W.Step()
    check(tracking:GetNumPoints() == 1 and select(2, Anchor(tracking)) == trackingSlot, "tracking not re-asserted")
    -- A button that turns protected cannot move in combat; it is re-placed after combat.
    tracking.protected = true
    W.SetCombat(true)
    W.Blizzard(function() tracking:SetPoint("CENTER", W.UIParent, "CENTER", 0, 0) end)
    W.Step()
    check(select(2, Anchor(tracking)) == W.UIParent, "protected button moved in combat")
    W.SetCombat(false)
    W.Step()
    check(tracking:GetNumPoints() == 1 and select(2, Anchor(tracking)) == trackingSlot, "protected button not re-placed after combat")
    tracking.protected = nil
    assert(S.Set("minimap", "showLanding", 2))
    check(not landingSlot.shown and MM.catcher.shown, "landing mouseover waits for hover")
    W.Fire(MM.catcher, "OnEnter")
    check(landingSlot.shown and landing.shown, "hover did not reveal landing")
    W.Fire(MM.catcher, "OnLeave"); W.Advance(0.2)
    check(not landingSlot.shown, "landing stayed after leave")
    assert(S.Set("minimap", "showLanding", 3))
    check(landing:GetParent() == MM.park, "landing never")
    assert(S.Set("minimap", "landingIcon", 2))
    check(not MM.landingBadge.shown, "hidden expansion button has no badge")
    -- Without the addon button drawer the compartment keeps its row slot
    -- (with it, the drawer holds it: suite_minimap_features_contract.lua).
    assert(S.SetMany("minimap", { showCompartment = true, collectButtons = false }))
    W.Blizzard(function() compartment:Show() end)
    W.Step()
    check(compartment:GetParent():GetParent() == host and select(4, Anchor(compartment:GetParent())) == 46, "compartment row slot")
    check(MM.catcher.points[1][4] == 0 and MM.catcher.points[2][5] == -26, "catcher must cover the row below the map")
    print("Minimap element row (Retail names), packing, corners, re-assert hooks and toggles passed")
end

-- Addon button drawer: collection rules, owner visibility, single button, rescans, restore.
do
    local lib, created = { names = {}, refreshed = {} }, nil
    function lib:GetButtonList() return self.names end
    function lib:Refresh(name) self.refreshed[#self.refreshed + 1] = name end
    function lib.RegisterCallback(owner, event, callback) lib.owner, lib.event, created = owner, event, callback end
    function lib.UnregisterCallback(owner, event) if owner == lib.owner and event == lib.event then created = nil end end
    local W = H.New(root, "Mainline", { beforeModules = function(W)
        W.G.LibStub = { GetLibrary = function(_, name) if name == "LibDBIcon-1.0" then return lib end end }
    end })
    W.editModeReady = true
    local map = W.map
    local function Icon(name, protected)
        local button = W.Button(name, map, 31, 31)
        button.strata, button.fixedStrata, button.level, button.fixedLevel = "MEDIUM", true, 8, true
        button.points = {}
        button:SetPoint("CENTER", map, "CENTER", 80, 10)
        button.protected = protected
        return button
    end
    local alpha, beta, own = Icon("LibDBIcon10_Alpha"), Icon("LibDBIcon10_Beta"), Icon("MyAddonMinimapButton")
    local pin, arrow, quest, secure = Icon("HandyNotesPin12"), Icon("TomTomArrow"), Icon("QuestieNote"), Icon("SecureAddonButton", true)
    local unnamed, plain, note = Icon(nil), Icon("SomeAddonFrame"), Icon("MapNote7")
    plain.kind = "Frame"
    lib.names = { "Alpha", "Beta" }
    H.Enable(W, { captured = true })
    W.Step()
    local S, MM = W.S, W.MM
    local panel = MM.panel
    for _, excluded in ipairs({ pin, arrow, quest, secure, unnamed, plain, note }) do
        check(excluded == nil or excluded:GetParent() == map, "excluded button was collected: " .. tostring(excluded and excluded.name))
    end
    check(alpha:GetParent() == panel and beta:GetParent() == panel and own:GetParent() == panel, "addon buttons not collected")
    check(alpha.strata == "DIALOG" and alpha.fixedStrata and alpha.fixedLevel and H.Near(alpha.scale, 24 / 31), "drawer button layering")
    check(panel.width == 96 and panel.height == 40 and not panel.shown, "drawer grid size")
    local _, relative, relativePoint, x, y = Anchor(alpha)
    check(relative == panel and relativePoint == "TOPLEFT" and H.Near(x * alpha.scale, 20) and H.Near(y * alpha.scale, -20), "grid cell")
    check(H.Near(select(4, Anchor(own)) * own.scale, 76), "sorted by label")
    local toggle
    for _, frame in ipairs(MM.host.children) do
        if frame.kind == "Button" and frame.minimapOffsetKey == "drawer" then toggle = frame end
    end
    check(toggle and toggle.shown and select(1, Anchor(toggle)) == "BOTTOMRIGHT" and select(4, Anchor(toggle)) == -5
        and toggle.strata == "MEDIUM" and toggle.clicks[1] == "LeftButtonUp", "toggle placement and click layer")
    local drawerStyle = assert(W.Suite.MinimapDrawerStyle, "drawer style is missing")
    local badge = assert(toggle.icon, "drawer button is missing its Suite badge")
    local highlight = assert(toggle.highlight, "drawer button is missing its round highlight")
    local media = "Interface\\AddOns\\MSUF_Suite\\Media\\"
    check(W.config.drawerStyle == drawerStyle.AUTO and badge.texture == media .. "SuiteIconModern.tga",
        "Retail profiles should get the round blue Suite badge by default")
    check(highlight.texture == badge.texture and highlight.blend == "ADD",
        "hover should brighten the round badge")
    assert(S.SetMany("minimap", { drawerX = 20, drawerY = 11 }))
    check(select(4, Anchor(toggle)) == 15 and select(5, Anchor(toggle)) == 11,
        "drawer preview offsets need to reach the native toggle")
    assert(S.SetMany("minimap", { drawerX = 0, drawerY = 0 }))
    -- The toggle names the drawer and its action; the panel keeps an opaque
    -- one-pixel outline in the border color.
    local tip = W.G.GameTooltip
    W.Fire(toggle, "OnEnter")
    check(tip.shown and tip.owner == toggle and tip.lines[1] == "Addon buttons"
        and tip.lines[2] == "Click to show or hide the collected buttons."
        and tip.lines[3] == "Shift-click to pin or unpin the drawer."
        and tip.lines[4] == "Right-click to detach single buttons or collect them again.", "drawer toggle tooltip")
    W.Fire(toggle, "OnLeave")
    check(not tip.shown, "leaving the drawer toggle kept its tooltip")
    local outline = MM.panel.edges
    check(outline[1].height == 1 and outline[3].width == 1 and outline[1].color[4] == 1
        and outline[1].color[1] == outline[3].color[1], "drawer panel outline")
    toggle:Click()
    check(panel.shown and W.M.context.frame.events.GLOBAL_MOUSE_DOWN, "panel/click-away")
    local iconClicks = 0
    alpha:SetScript("OnClick", function() iconClicks = iconClicks + 1 end)
    alpha.mouseOver = true
    W.Event("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(panel.shown, "clicking a collected button must not close the drawer before OnClick")
    alpha:Click()
    check(iconClicks == 1 and panel.shown, "collected addon button lost its click")
    alpha.mouseOver = false
    W.Event("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(not panel.shown and not W.M.context.frame.events.GLOBAL_MOUSE_DOWN, "click-away did not close")
    beta:Hide()
    W.Step()
    check(panel.width == 68 and beta:GetParent() == panel, "owner hide not tracked")
    own:Hide()
    W.Step()
    check(not toggle.shown and alpha:GetParent() ~= panel and alpha:GetParent():GetParent() == MM.host, "single-button rule")
    check(H.Near(alpha.scale, 21 / 31), "single button uses the element size")
    beta:Show()
    W.Step()
    check(toggle.shown and alpha:GetParent() == panel, "toggle not restored")
    -- Late icons: ADDON_LOADED is debounced and always followed by a relayout.
    local gamma = Icon("LibDBIcon10_Gamma")
    W.Event("ADDON_LOADED", "Gamma"); W.Event("ADDON_LOADED", "Gamma")
    check(W.Pending(0.1) == 1 and gamma:GetParent() == map, "rescan not debounced")
    W.Advance(0.1)
    check(gamma:GetParent() == panel and panel.width == 96, "late icon not laid out")
    local delta = Icon("LibDBIcon10_Delta")
    check(created ~= nil, "LibDBIcon callback not registered")
    created("LibDBIcon_IconCreated", delta, "Delta")
    W.Advance(0.1)
    check(delta:GetParent() == panel, "icon-created callback")
    -- LibDBIcon repositions its icons around the map; the drawer keeps them.
    alpha:SetPoint("CENTER", map, "CENTER", 12, 12)
    W.Step()
    check(alpha:GetNumPoints() == 1 and select(2, Anchor(alpha)) == panel, "drawer button not re-asserted")
    assert(S.Set("minimap", "drawerMouseover", true))
    check(not toggle.shown, "mouseover toggle")
    W.Fire(MM.catcher, "OnEnter")
    check(toggle.shown, "hover did not reveal the toggle")
    W.Fire(MM.catcher, "OnLeave"); W.Advance(0.2)
    check(not toggle.shown, "leaving the minimap did not hide the drawer toggle")
    W.Fire(MM.catcher, "OnEnter")
    toggle:Click()
    W.Fire(MM.catcher, "OnLeave"); W.Advance(0.2)
    check(panel.shown and toggle.shown, "the toggle should stay visible while the drawer is open")
    toggle:Click()
    check(not panel.shown and not toggle.shown, "closing the drawer should restore mouseover visibility")
    assert(S.Set("minimap", "drawerMouseover", false))
    check(toggle.shown, "Always did not show the drawer toggle")
    W.SetCombat(true)
    check(not S.MinimapRescanButtons(), "rescan in combat")
    W.SetCombat(false)
    check(S.MinimapRescanButtons(), "rescan")
    local actions = {}
    W.G.MenuUtil = { CreateContextMenu = function(_, generator)
        generator(nil, { CreateTitle = function() end, CreateButton = function(_, label, callback) actions[label] = callback end })
    end }
    assert(S.MinimapButtonLayoutMenu())
    assert(actions["Detach: Alpha"]); actions["Detach: Alpha"](); W.Step()
    local holder = alpha:GetParent()
    check(holder ~= panel and holder:GetParent() == W.G.UIParent, "individual button not detached")
    check(S.ModuleState("minimap").detachedButtons.LibDBIcon10_Alpha ~= nil, "individual placement not persisted")
    -- UI modes hide the detached button with the map; its grip shows only
    -- in MSUF Edit Mode.
    check(holder.roleset == "minimap", "a detached button ignores the minimap's roleset")
    check(holder.grip and not holder.grip.shown, "a detached button shows its drag grip outside Edit Mode")
    S.SetEditMode(true)
    check(holder.grip.shown, "Edit Mode did not show the detached button's drag grip")
    S.SetEditMode(false)
    check(not holder.grip.shown, "the drag grip outlived Edit Mode")
    alpha:Hide(); W.Step(); check(not holder.shown, "detached holder ignored owner hide")
    alpha:Show(); W.Step(); check(holder.shown, "detached holder ignored owner show")
    actions = {}; S.MinimapButtonLayoutMenu(); assert(actions["Collect: Alpha"])
    actions["Collect: Alpha"](); W.Step()
    check(alpha:GetParent() == panel and not holder.shown, "detached button did not return to drawer")
    -- Undo and Edit Mode Cancel restore the saved positions and lay the
    -- drawer out again: a button collected that way leaves its holder too.
    actions = {}; S.MinimapButtonLayoutMenu(); actions["Detach: Alpha"](); W.Step()
    check(holder.shown, "the button did not detach again")
    S.ModuleState("minimap").detachedButtons = {}
    W.Suite.OnProfileChanged("Undo"); W.Step()
    check(alpha:GetParent() == panel and not holder.shown, "a restored collected button kept its empty holder")
    assert(S.ApplyGlobalLook("midnightDark"))
    check(badge.texture == media .. "SuiteIconDark.tga" and highlight.texture == badge.texture,
        "automatic drawer style and highlight did not follow Midnight Dark")
    assert(S.Set("minimap", "drawerStyle", drawerStyle.FOREVER))
    check(badge.texture == media .. "SuiteIconForever.tga", "Forever override did not repaint the drawer")
    assert(S.ApplyGlobalLook("midnight"))
    check(badge.texture == media .. "SuiteIconForever.tga", "a Suite look replaced the drawer override")
    assert(S.Set("minimap", "drawerStyle", drawerStyle.AUTO))
    check(badge.texture == media .. "SuiteIconModern.tga", "automatic drawer style did not return to Midnight Blue")
    actions = {}; S.MinimapButtonLayoutMenu(); actions["Detach: Alpha"](); W.Step()
    assert(S.Set("minimap", "collectButtons", false))
    for _, button in ipairs({ alpha, beta, own, gamma, delta }) do
        local point, rel, relPoint, bx, by = Anchor(button)
        check(button:GetParent() == map and button.strata == "MEDIUM" and button.level == 8 and button.fixedStrata and button.scale == 1, "button not restored")
        check(point == "CENTER" and rel == map and relPoint == "CENTER" and bx == 80 and by == 10, "button points not restored")
    end
    -- Later icons still need their mouseover hooks on the map.
    check(#lib.refreshed == 2 and created ~= nil and not toggle.shown, "icons not refreshed or late icons unnoticed")
    assert(S.Set("minimap", "enabled", false))
    check(created == nil, "icon callback leaked")
    print("Minimap drawer collection/exclusion, owner visibility, single button, debounced rescans and restore passed")
end

-- Detached buttons and the quick bar's order belong to the profile. A switch to a
-- profile with equal settings lays both out again, also right after a drag.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local modules = {}
    for i, name in ipairs(H.MODULES) do modules[i] = name end
    table.insert(modules, #modules, "Shortcuts")
    local W = H.New(root, client, { modules = modules, beforeModules = function(W)
        local widget = getmetatable(W.UIParent)
        function widget:GetNormalTexture()
            self.normalRegion = self.normalRegion or self:CreateTexture()
            return self.normalRegion
        end
        function W.G.wipe(target)
            for key in pairs(target) do target[key] = nil end
            return target
        end
        setfenv(assert(loadfile(root .. "/MSUF_Suite/Core/ProfileVariants.lua")), W.G)("MSUF_Suite", W.Suite)
    end })
    local S, database = W.S, W.Suite.Database
    local alpha = W.Button("LibDBIcon10_Alpha", W.map, 31, 31)
    W.Button("LibDBIcon10_Beta", W.map, 31, 31)
    H.Enable(W, { captured = true, quickStrip = true })
    W.Step()
    local panel, strip = W.MM.panel, nil
    for _, child in ipairs(W.MM.host.children) do
        if child.height == 28 and child.points[1] and child.points[1][1] == "TOP" then strip = child end
    end
    local first = strip.children[1]
    check(alpha:GetParent() == panel and first.points[1][4] == 3, "profile fixture did not start in order")
    assert(database.Create("Copy", true))
    local actions = {}
    W.G.MenuUtil = { CreateContextMenu = function(_, generator)
        generator(nil, { CreateTitle = function() end, CreateButton = function(_, label, callback) actions[label] = callback end })
    end }
    assert(S.MinimapButtonLayoutMenu()); actions["Detach: Alpha"](); W.Step()
    local holder, source = alpha:GetParent(), database.GetActiveProfileName()
    strip.rect, first.center = { 0, 0, 120, 28 }, { 32, 12 }
    W.Fire(first, "OnDragStart"); W.Fire(first, "OnDragStop")
    check(holder ~= panel and first.points[1][4] == 28, "profile fixture did not detach and reorder")
    assert(database.Activate("Copy")); W.Step()
    check(alpha:GetParent() == panel and not holder.shown, client .. ": the old profile's detached button stayed on screen")
    check(first.points[1][4] == 3, client .. ": the old profile's quick bar order stayed")
    assert(database.Activate(source)); W.Step()
    check(alpha:GetParent() == holder and holder.shown and first.points[1][4] == 28,
        client .. ": the profile's detached button and quick bar order did not return")
end

-- Detaching takes the first free place: collecting an earlier button or dragging one never stacks two icons.
do
    local W, icons = H.New(root, "Mainline"), {}
    W.editModeReady = true
    for id in ("ABCDE"):gmatch(".") do icons[id] = W.Button("LibDBIcon10_" .. id, W.map, 32, 32) end
    H.Enable(W, { captured = true })
    W.Step()
    local function Choose(label)
        local actions = {}
        W.G.MenuUtil = { CreateContextMenu = function(_, generator)
            generator(nil, { CreateTitle = function() end, CreateButton = function(_, title, run) actions[title] = run end })
        end }
        assert(W.S.MinimapButtonLayoutMenu())
        assert(actions[label], label)()
        W.Step()
    end
    local function At(id, x, y)
        local holder = icons[id]:GetParent()
        check(holder ~= W.MM.panel and select(4, Anchor(holder)) == x and select(5, Anchor(holder)) == y,
            ("detached button %s is at %s, %s"):format(id, tostring(select(4, Anchor(holder))), tostring(select(5, Anchor(holder)))))
    end
    Choose("Detach: A"); Choose("Detach: B")
    At("A", 0, 0); At("B", 35, 0)
    Choose("Collect: A"); Choose("Detach: C")
    At("B", 35, 0); At("C", 0, 0)
    -- A button dragged across two grid places blocks both.
    W.S.ModuleState("minimap").detachedButtons.LibDBIcon10_B = { x = 85, y = 10 }
    Choose("Detach: D"); Choose("Detach: E")
    At("B", 85, 10); At("D", 35, 0); At("E", 140, 0)
end


-- Detached addon buttons: a damaged saved entry costs its own place, never the map.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local reports, icons, positions = {}, {}, { LibDBIcon10_A = 42, LibDBIcon10_B = { x = "left" },
        LibDBIcon10_C = { x = 0, y = math.huge }, LibDBIcon10_D = { x = 10, y = 20 }, LibDBIcon10_E = { y = 60 } }
    local W = H.New(root, client, { dispatchErrors = reports })
    W.editModeReady = true
    for name in pairs(positions) do icons[name:sub(-1)] = W.Button(name, W.map, 32, 32) end
    W.Suite.DB.suite.moduleState = { minimap = { detachedButtons = positions } }
    H.Enable(W, { captured = true })
    W.Step()
    check(#reports == 0 and W.M.active, "a damaged button position stopped the minimap: " .. tostring(reports[1]))
    for id, place in pairs({ A = false, B = false, C = false, D = { 10, 20 }, E = { 0, 60 } }) do
        local holder = icons[id]:GetParent()
        if place then
            check(holder ~= W.MM.panel and select(4, Anchor(holder)) == place[1] and select(5, Anchor(holder)) == place[2],
                "a valid button position was lost: " .. id)
        else
            check(holder == W.MM.panel and positions["LibDBIcon10_" .. id] == nil, "a damaged position was kept: " .. id)
        end
    end
end

-- MBB collects and locks addon buttons itself. Its presence must not disable
-- the map, and loading it after the Suite must release our drawer ownership.
do
    local mbbLoaded = true
    local W = H.New(root, "Mainline", { beforeModules = function(W)
        W.G.C_AddOns.IsAddOnLoaded = function(name) return name == "MinimapButtonButton" and mbbLoaded end
    end })
    local icon = W.Button("LibDBIcon10_MBBStartup", W.map, 31, 31)
    H.Enable(W, { captured = true })
    W.Step()
    check(W.S.Availability("minimap") and W.M.active and W.M.mapOwned, "MBB blocked the Suite minimap")
    check(icon:GetParent() == W.map and W.MM.panel == nil and not W.S.MinimapRescanButtons(),
        "Suite drawer claimed MBB's buttons at startup")

    mbbLoaded = false
    local late = H.New(root, "Mainline", { beforeModules = function(W)
        W.G.C_AddOns.IsAddOnLoaded = function(name) return name == "MinimapButtonButton" and mbbLoaded end
    end })
    local button = late.Button("LibDBIcon10_MBBLate", late.map, 31, 31)
    H.Enable(late, { captured = true })
    late.Step()
    check(button:GetParent() ~= late.map, "Suite did not collect the button before MBB loaded")
    mbbLoaded = true
    late.Event("ADDON_LOADED", "MinimapButtonButton")
    late.Step()
    check(late.S.Availability("minimap") and late.M.active and late.M.mapOwned,
        "late MBB load disabled the Suite minimap")
    check(button:GetParent() == late.map and not late.S.MinimapRescanButtons(),
        "Suite did not yield addon buttons to late MBB")
    print("MinimapButtonButton startup and late-load button ownership passed")
end

-- Reclaim: another SetParent is undone one frame later, after combat when locked.
do
    local W = H.New(root, "Mainline")
    W.editModeReady = true
    H.Enable(W, { captured = true })
    W.Step()
    local MM, map = W.MM, W.map
    W.Blizzard(function() map:SetParent(W.UIParent) end)
    check(map:GetParent() == W.UIParent and not W.M.mapOwned, "reclaim ran inside Blizzard's SetParent")
    W.Step()
    check(map:GetParent() == MM.clip and W.M.mapOwned, "minimap not reclaimed")
    W.SetCombat(true)
    W.Blizzard(function() map:SetParent(W.container) end)
    W.Step()
    check(map:GetParent() == W.container, "protected minimap reclaimed in combat")
    check(W.S.Status("minimap") == "Waiting for combat to end", "reclaim not queued")
    W.SetCombat(false)
    W.Step()
    check(map:GetParent() == MM.clip and W.M.mapOwned, "reclaim after combat")
    print("Minimap SetParent reclaim: deferred one frame, queued in combat passed")
end

-- BetterBlizzFrames can move the mail icon to a holder of its own and rescale the map while the
-- suite minimap runs. Disabling the minimap gives back that state, not the one from before.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, client)
    W.editModeReady = true
    H.Enable(W, { captured = true, showMail = true })
    W.Step()
    local map, mail = W.map, W.cluster.IndicatorFrame.MailFrame
    local slot, holder = mail:GetParent(), W.G.CreateFrame("Frame", nil, map)
    W.Blizzard(function()
        mail:SetParent(holder)
        mail:SetScale(1.25)
        mail:ClearAllPoints()
        mail:SetPoint("TOPLEFT", map, "CENTER", 40, 50)
        map:SetScale(1.4)
    end)
    W.Step()
    W.MM.ApplyMap()
    check(mail:GetParent() == slot and map:GetScale() == 1, client .. ": the suite minimap gave up its mail icon or map scale")
    assert(W.S.Set("minimap", "enabled", false))
    local point, relative, _, x, y = mail:GetPoint(1)
    check(mail:GetParent() == holder and mail:GetScale() == 1.25 and mail:GetNumPoints() == 1
        and point == "TOPLEFT" and relative == map and x == 40 and y == 50,
        client .. ": the mail icon did not return to the holder another addon had given it")
    check(map:GetScale() == 1.4, client .. ": the map lost the scale another addon had set")
    -- A new parent without new anchors keeps the anchors from before, never the suite's own slot.
    assert(W.S.Set("minimap", "enabled", true))
    W.Step()
    W.Blizzard(function() mail:SetParent(W.cluster) end)
    W.Step()
    assert(W.S.Set("minimap", "enabled", false))
    check(mail:GetParent() == W.cluster and select(2, mail:GetPoint(1)) == map, client .. ": the mail icon came back tied to a suite slot")
    -- A hidden icon keeps the suite's last scale on the parking frame; a new parent does not make that the icon's own.
    mail:SetScale(1)
    assert(W.S.Set("minimap", "enabled", true))
    W.Step()
    check(mail:GetScale() ~= 1, client .. ": the test needs a mail icon the suite scales")
    assert(W.S.Set("minimap", "showMail", false))
    W.Step()
    W.Blizzard(function() mail:SetParent(holder) end)
    W.Step()
    assert(W.S.Set("minimap", "enabled", false))
    check(mail:GetParent() == holder and mail:GetScale() == 1, client .. ": the mail icon came back at the suite's scale")
end
print("Minimap gives back the mail icon and map scale another addon set meanwhile")

-- Full restore on disable (Retail), Edit Mode mover and host suppression.
do
    local W = H.New(root, "Mainline")
    W.editModeReady = true
    local G, map, cluster = W.G, W.map, W.cluster
    local tracking, mail = cluster.Tracking, cluster.IndicatorFrame.MailFrame
    local trackingPoint = { Anchor(tracking) }
    H.Enable(W, { captured = true, visibility = 2, scrollZoom = false, shape = 3 })
    W.Step()
    local S, MM = W.S, W.MM
    local mover = W.movers["MSUFSuite.minimap/map"]
    local state = mover.captureState()
    check(state.values.x == -20 and state.values.point == 3, "mover state")
    check(state.values.size == W.config.size and #mover.extraControls == 3
        and mover.extraControls[1].id == "x" and mover.extraControls[2].id == "y"
        and mover.extraControls[3].get() == W.config.size,
        "minimap popup did not expose position and size with Edit Mode history")
    check(mover.extraControls[3].set(230) and W.config.size == 230
        and mover.restoreState(state) and W.config.size == state.values.size,
        "minimap popup size did not apply and restore")
    check(mover.movePosition({ state = state, deltaX = 10, deltaY = -5, phase = "preview" }), "mover preview")
    check(select(4, Anchor(MM.host)) == -10 and select(5, Anchor(MM.host)) == -25, "preview did not move the host")
    check(mover.movePosition({ state = state, deltaX = 10, deltaY = -5, phase = "commit" }) and W.config.x == -10 and W.config.y == -25, "commit")
    check(mover.resetPosition() and W.config.x == -20 and W.config.point == 3, "reset")
    assert(S.Set("minimap", "enabled", false))
    check(map:GetParent() == W.container and Anchor(map) == "CENTER" and select(2, Anchor(map)) == W.container, "map parent/points")
    check(map.width == 198 and map.scale == 1 and not map.fixedStrata and not map.fixedLevel and map.hitInsets[3] == 0, "map geometry/locks")
    check(map.mask == ROUND and map.arch == 1 and map.task == 1 and map.wheel, "map mask/blobs/wheel")
    check(cluster.alpha == 1 and cluster.mouse and cluster.IndicatorFrame.shown, "cluster restore")
    check(G.MinimapCompassTexture.alpha == 1 and G.TimeManagerClockButton.alpha == 1 and G.TimeManagerClockButton.mouse, "decoration restore")
    check(cluster.ZoneTextButton.alpha == 1 and cluster.ZoneTextButton.mouse, "zone text restore")
    local point, relative, relativePoint, x, y = Anchor(tracking)
    check(tracking:GetParent() == cluster and tracking.scale == 1 and point == trackingPoint[1] and relative == trackingPoint[2]
        and relativePoint == trackingPoint[3] and x == trackingPoint[4] and y == trackingPoint[5], "tracking restore")
    check(mail:GetParent() == cluster.IndicatorFrame and G.AddonCompartmentFrame:GetParent() == cluster, "indicator/compartment restore")
    check(G.ExpansionLandingPageMinimapButton:GetParent() == G.MinimapBackdrop and G.GameTimeFrame:GetParent() == cluster, "landing/calendar restore")
    check(MM.host.stateDriver == nil and not MM.host.shown and G.GetMinimapShape == nil, "host/shape restore")
    check(not next(W.M.context.frame.events) and W.hostRecord.isEnabled() and not W.movers["MSUFSuite.minimap/map"], "events/claims released")
    check(W.S.states.minimap.reloadRequired == nil, "exact restore must not ask for a reload")
    -- A lost original parent can only be repaired by a reload.
    assert(S.Set("minimap", "enabled", true))
    W.Step()
    W.container.IsForbidden = function() return true end
    assert(S.Set("minimap", "enabled", false))
    check(W.S.Status("minimap") == "Reload the UI to restore Blizzard's minimap layout", "reload message")
    print("Minimap full restore on disable, Edit Mode mover, suppression and reload fallback passed")
end

-- Features share one hover notification, one event route and one deferred
-- flush. A callback that raises is reported and the other features still run.
do
    local reports = {}
    local W = H.New(root, "Mainline", { dispatchErrors = reports })
    W.editModeReady = true
    H.Enable(W, { captured = true })
    W.Step()
    local MM, catcher = W.MM, W.MM.catcher
    local landingSlot = W.G.ExpansionLandingPageMinimapButton:GetParent()
    check(W.config.showLanding == 2 and not landingSlot.shown, "mouseover Folio must start hidden")
    -- Input's hover listener runs before the Folio's; make it raise.
    local setLevel = catcher.SetFrameLevel
    catcher.SetFrameLevel = function() error("hover listener failed") end
    W.Fire(catcher, "OnEnter")
    catcher.SetFrameLevel = setLevel
    check(#reports == 1 and landingSlot.shown, "a raising hover listener stopped the later listeners")
    local reached = false
    MM.Listen("MSUF_TEST_EVENT", "first", function() error("route handler failed") end)
    MM.Listen("MSUF_TEST_EVENT", "second", function() reached = true end)
    W.Event("MSUF_TEST_EVENT")
    check(#reports == 2 and reached, "a raising event handler stopped the other features' handlers")
    local rows, drawer = MM.flushers.rows, MM.flushers.drawer
    local drawn = false
    MM.flushers.rows = function() error("flusher failed") end
    MM.flushers.drawer = function() drawn = true end
    MM.Queue("rows")
    MM.Queue("drawer")
    W.Step()
    MM.flushers.rows, MM.flushers.drawer = rows, drawer
    check(#reports == 3 and drawn, "a raising flusher stranded the queued work after it")
    -- A placement that raises (a foreign frame rejecting SetPoint) must not
    -- leave the placement flag set, or later moves of other owned buttons
    -- would never be re-asserted.
    local tracking, calendar = W.cluster.Tracking, W.G.GameTimeFrame
    local calendarSlot = calendar:GetParent()
    check(MM.owned[tracking] and MM.owned[calendar], "row buttons are not owned")
    local setPoint = tracking.SetPoint
    tracking.SetPoint = function() error("foreign anchor failed") end
    MM.Reassert(tracking)
    W.Step()
    tracking.SetPoint = setPoint
    check(#reports == 4, "the raising placement was not reported")
    W.Blizzard(function() calendar:SetPoint("CENTER", W.UIParent, "CENTER", 0, 0) end)
    W.Step()
    check(calendar:GetNumPoints() == 1 and calendar:GetPoint(1) == "CENTER" and select(2, calendar:GetPoint(1)) == calendarSlot,
        "a raising placement left later moves of owned buttons unasserted")
    -- The same holds for the map: a raising map placement must not hide a
    -- later reparent by Blizzard, or the map would stay lost.
    local map, setSize = W.map, W.map.SetSize
    map.SetSize = function() error("map placement failed") end
    MM.Queue("mask")
    W.Step()
    map.SetSize = setSize
    check(#reports == 5, "the raising map placement was not reported")
    W.Blizzard(function() map:SetParent(W.container) end)
    W.Step()
    check(map:GetParent() == MM.clip and W.M.mapOwned, "a raising map placement left the map unclaimed after a reparent")
    print("Minimap hover listeners, event routes and deferred flushers isolate a raising callback passed")
end

-- WoW Forever: Mainline names with the Camelot skin deltas.
do
    local W = H.New(root, "Forever")
    W.editModeReady = true
    local defaults = W.config
    check(defaults.enabled and defaults.captured and defaults.point == 3
        and defaults.x == -20 and defaults.y == -20 and defaults.size == 205
        and defaults.stylePreset == 11 and not defaults.infoClock,
        "forever map and footer defaults did not resolve")
    H.Enable(W)
    W.Step()
    local G, S, MM, map = W.G, W.S, W.MM, W.map
    local point, _, _, x, y = MM.host:GetPoint(1)
    check(point == "TOPRIGHT" and x == -20 and y == -20,
        "forever map did not use the authored anchor")
    local landing, coords = G.ExpansionLandingPageMinimapButton, W.container.PlayerCoords
    check(not S.MinimapElementAvailable("Landing") and landing:GetParent() == G.MinimapBackdrop, "forever landing left alone")
    check(not coords.shown and G.MinimapCompassTextureUnderlay.alpha == 0, "forever coordinates/underlay")
    W.Blizzard(function() map:SetMaskTexture("ui-hud-minimap-frame-generic-mask") end)
    W.Event("CVAR_UPDATE", "rotateMinimap", "1")
    check(map.mask ~= SQUARE, "mask re-applied inside the CVar callback")
    W.Step()
    check(map.mask == SQUARE, "forever skin mask not overridden")
    assert(S.Set("minimap", "enabled", false))
    check(map.mask == "ui-hud-minimap-frame-generic-mask" and coords.shown, "forever restore")
    print("Minimap WoW Forever deltas (landing, coordinates, skin mask) passed")
end

-- FV-11: WoW Forever's day/night ring (Camelot/Diel.lua) is a child of
-- MinimapCluster, which the suite fades to alpha 0. It must stay visible on the
-- rim of the suite map when enabled, follow its size and shape, survive Blizzard's own
-- SetPoint/SetScale writes (SetEditModeScale) and return to the cluster.
do
    local W = H.New(root, "Forever")
    W.editModeReady = true
    H.Enable(W, { captured = true, shape = 2 })
    W.Step()
    local S, MM, cluster = W.S, W.MM, W.cluster
    local ring = cluster.DielFrame
    check(ring and cluster:GetAlpha() == 0, "the Forever ring or the faded cluster is missing")
    check(W.config.showDayNight == false and not S.catalog.minimap.rules.showDayNight.hidden,
        "Forever must offer the day/night indicator as an opt-in")
    check(ring:GetParent() == MM.park and not ring:IsVisible(), "the day/night ring must be hidden by default")
    W.Blizzard(function() ring:SetScale(1); ring:SetPoint("CENTER", 63, 72); ring:Show() end)
    W.Step()
    check(ring:GetParent() == MM.park and not ring:IsVisible(), "Blizzard restored the disabled day/night ring")
    assert(S.Set("minimap", "showDayNight", true)); W.Step()
    check(ring:GetParent() == MM.host, "the day/night ring stayed under the faded cluster")
    check(ring:IsVisible() and ring:GetEffectiveAlpha() == 1, "the day/night ring is invisible")
    -- Centre of the ring relative to the host centre, in host units.
    local function Spot()
        local point, relative, relativePoint, x, y = ring:GetPoint(1)
        check(point == "CENTER" and relative == MM.host and relativePoint == "CENTER", "the ring is not centred on the host")
        return x * ring:GetScale(), y * ring:GetScale()
    end
    local function Rim()
        local x, y = Spot()
        return math.sqrt(x * x + y * y), x, y
    end
    local radius, x, y = Rim()
    check(H.Near(radius, MM.width / 2, 1), "the ring is not on the rim of the round map: " .. radius)
    check(x > 0 and y > x, "the ring is not up and to the right of the map centre, as Blizzard places it")
    check(H.Near(x / radius, 55 / math.sqrt(55 * 55 + 86 * 86), .02), "the ring left Blizzard's direction")
    -- Blizzard's own scale write follows its SetPoint: both must be put back.
    W.Blizzard(function() ring:SetScale(1); ring:SetPoint("CENTER", 63, 72) end)
    W.Step()
    check(ring:GetParent() == MM.host and H.Near(Rim(), MM.width / 2, 1), "Blizzard's SetPoint moved the ring off the rim")
    -- A larger map moves the ring out while retaining 70425's visible size.
    assert(S.Set("minimap", "size", 300))
    W.Step()
    check(H.Near(Rim(), 150, 1) and ring:GetScale() == 1, "the ring did not follow a larger map")
    -- A square map: the same direction meets the top edge.
    assert(S.Set("minimap", "shape", 1))
    W.Step()
    local _, _, top = Rim()
    check(H.Near(top, MM.height / 2, 1), "the ring is not on the top edge of the square map")
    assert(S.Set("minimap", "shape", 3))
    W.Step()
    _, _, top = Rim()
    check(H.Near(top, MM.height / 2, 1) and MM.height < MM.width, "the ring is not on the top edge of the wide map")
    -- Combat: the plain ring is not protected, but the layout waits like the others.
    W.SetCombat(true)
    W.Blizzard(function() ring:SetPoint("CENTER", 63, 72) end)
    W.config.showDayNight = false
    S.Apply("minimap")
    check(ring:GetParent() == MM.host, "the day/night setting changed placement in combat")
    W.Step()
    W.SetCombat(false)
    W.Step()
    check(ring:GetParent() == MM.park and not ring:IsVisible(), "the day/night ring was not hidden after combat")
    assert(S.Set("minimap", "showDayNight", true)); W.Step()
    check(ring:GetParent() == MM.host and H.Near(select(3, Rim()), MM.height / 2, 1), "the ring was not put back after enabling")
    assert(S.Set("minimap", "showDayNight", false)); W.Step()
    check(not ring:IsVisible(), "the day/night ring ignored its toggle")
    assert(S.Set("minimap", "enabled", false))
    local point, relative, _, rx, ry = ring:GetPoint(1)
    check(ring:GetParent() == cluster and ring:GetScale() == 1 and point == "CENTER" and relative == cluster
        and rx == 63 and ry == 72, "disabling the minimap did not return the ring to the cluster")
    check(ring:IsVisible(), "disabling the minimap did not restore Blizzard's day/night ring")
    assert(S.Set("minimap", "enabled", true)); W.Step()
    check(ring:GetParent() == MM.park and not ring:IsVisible(), "reenabling the minimap ignored the disabled ring")
    assert(S.Set("minimap", "showDayNight", true)); W.Step()
    check(ring:IsVisible(), "reenabling the day/night setting did not restore the ring")
    print("Minimap WoW Forever day/night ring passed")
end

-- Original ornamental art uses the same saved values as the options preview;
-- WoW Forever swaps the map mask when rotation changes. A change inside
-- combat must not place the protected map; the mask returns after combat.
do
    local W = H.New(root, "Forever")
    W.editModeReady = true
    H.Enable(W, { captured = true })
    W.Step()
    check(W.M.mapOwned, "Forever map was not claimed")
    local masks = W.calls.mask or 0
    W.SetCombat(true)
    W.Event("CVAR_UPDATE", "rotateMinimap")
    W.Step()
    check((W.calls.mask or 0) == masks, "the mask flush placed the protected map in combat")
    W.SetCombat(false); W.Step()
    check((W.calls.mask or 0) > masks, "the mask did not return after combat")
    print("Minimap mask flush waits for combat passed")
end

-- The Antique Map artwork is local Suite art, and the same preset paints on
-- Retail and Forever without a dependency on another UI addon.
do
    for _, client in ipairs({ "Mainline", "Forever" }) do
        local W = H.New(root, client)
        W.editModeReady = true
        H.Enable(W, { captured = true })
        W.Step()
        local S, MM, c = W.S, W.MM, W.config
        assert(S.SetMany("minimap", W.Suite.MinimapStylePresets[10]))
        check(c.stylePreset == 10 and c.shape == 1 and c.styleTexture == 7
            and MM.style.artOver.shown and not MM.style.artUnder.shown
            and MM.style.artOver.texture:find("AntiqueScrollFrame.tga", 1, true),
            client .. " Antique Map art was not painted above the map")
        check(not MM.style.backdrop.shown and not MM.style.glow.shown
            and c.styleScale == 130 and c.styleX == 0 and c.borderSize == 0,
            client .. " Antique Map scroll geometry differs from the preset")
        local _, _, _, offsetX = MM.style.artOver:GetPoint()
        check(math.abs(offsetX - c.size * 11 / 190) < 0.01,
            client .. " Antique Map scroll opening is not aligned with the map")
        assert(S.Set("minimap", "size", 380))
        _, _, _, offsetX = MM.style.artOver:GetPoint()
        check(math.abs(offsetX - 22) < 0.01,
            client .. " Antique Map scroll opening did not follow map resizing")
        assert(S.Set("minimap", "styleTexture", 1))
        check(c.styleTexture == 1 and not MM.style.artOver.shown,
            client .. " Antique Map art did not clear after choosing no artwork")
        assert(S.Set("minimap", "enabled", false))
        check(not MM.style.artOver.shown, client .. " Antique Map art remained after disable")
    end
    print("Antique Map Retail/Forever runtime preset passed")
end

-- Blizzard's map remains owned by the existing host and animation is native.
do
    local W = H.New(root, "Mainline")
    W.editModeReady = true
    H.Enable(W, { captured = true })
    W.Step()
    local S, MM, c = W.S, W.MM, W.config
    check(MM.style and not MM.style.artOver.shown and not MM.style.glow.shown,
        "clean default unexpectedly paints an ornament")
    assert(W.Suite.MinimapStylePresets[8].borderColor == "41627a"
        and W.Suite.MinimapStylePresets[9].borderColor == "575b58",
        "Minimap Blue and Dark looks are missing")
    assert(S.SetMany("minimap", W.Suite.MinimapStylePresets[5]))
    check(c.stylePreset == 5 and c.shape == 2 and MM.style.artOver.shown
        and MM.style.artOver.texture:find("AstralRing.tga", 1, true), "Astral preset did not paint original art")
    check(MM.style.glow.shown and MM.style.backdrop.shown and MM.style.artOver.blend == "BLEND",
        "preset glow, plate or blend missing")
    check(MM.style.artOver._msufStyleRotation:IsPlaying()
        and MM.style.artOver._msufStyleRotationAnimation.duration == 60, "native art rotation not running")
    assert(S.Set("minimap", "stylePlacement", 2))
    check(MM.style.artUnder.shown and not MM.style.artOver.shown
        and not MM.style.artOver._msufStyleRotation:IsPlaying(), "moving art behind map left overlay animation running")
    assert(S.SetMany("minimap", { styleTexture = 6, styleTexturePath = "123456", styleRotation = 0, styleGlow = false }))
    check(MM.style.artUnder.texture == 123456 and not MM.style.glow.shown
        and not MM.style.artUnder._msufStyleRotation:IsPlaying(), "custom file ID or rotation stop failed")
    assert(S.Set("minimap", "enabled", false))
    check(not MM.style.artUnder.shown and not MM.style.backdrop.shown, "ornament remained after disable")
    print("Minimap presets, layered art, native rotation and release passed")
end

-- Client arcs belong to the button's current position while Suite owns it.
do
    local sent, id, url = {}, "ExpansionLandingPageOverlay", "ExternalEventURLMinimapButton"
    local W = H.New(root, "Mainline", { beforeModules = function(world)
        local g = world.G
        g.C_Minimap = {
            ClearMinimapInsetInfo = function(k) sent[k] = nil end,
            SetMinimapInsetInfo = function(k, low, high, scalar)
                assert(low == 2.10 and high == 2.54 and scalar == .8)
                sent[k] = "fixed"
            end,
        }
        g.MinimapUtil.UpdateInsetForFrame = function(frame, k) sent[k] = frame:GetParent() end
        local link = world.Button(nil, world.backdrop, 42, 42, true)
        world.backdrop.ExternalEventURLButton = link
        function link:UpdateTransform() sent[url] = "fixed" end
        g.ExpansionLandingPage = {}
    end })
    H.Enable(W, { captured = true, size = 300, shape = 2, showLanding = 3, showExternalEvent = false })
    W.Step()
    local link, landing = W.backdrop.ExternalEventURLButton, W.G.ExpansionLandingPageMinimapButton
    W.G.ExpansionLandingPage.overlay = { GetMinimapInsetInfo = function() return 2.10, 2.54, .8 end }
    sent[id] = "fixed"
    W.G.EventRegistry:TriggerEvent("ExpansionLandingPage.OverlayChanged")
    link:UpdateTransform()
    W.Step()
    check(not sent[id] and not sent[url], "late native writes left arcs for parked buttons")
    assert(W.S.Set("minimap", "showLanding", 1))
    local ratio = W.map:GetEffectiveScale() / landing:GetEffectiveScale()
    local x, y = W.map:GetCenter()
    landing.rect = { (x - 150) * ratio - 25, y * ratio - 25, 50, 50 }
    W.MM.LayoutElements()
    check(sent[id] == landing:GetParent(), "rim marker missed the new landing arc")
    assert(W.S.Set("minimap", "enabled", false))
    check(sent[id] == "fixed" and sent[url] == W.backdrop, "native insets were not restored")
end

-- Retail and WoW Forever always have the client APIs the minimap calls. Only
-- the optional LibDBIcon library and C_Weather (not on 12.1.0) are checked first.
do
    for _, name in ipairs(H.MODULES) do
        local file = assert(io.open(root .. "/MSUF_Suite_Minimap/" .. name .. ".lua", "rb"))
        local source = file:read("*a")
        file:close()
        for guarded in source:gmatch("type%(([^)]*)%)%s*[~=]=%s*\"function\"") do
            local clientOpener = name == "DungeonShortcut" and guarded == "ToggleGroupFinderFrame"
                and source:find('if P.NS.Client.isForever and type(ToggleGroupFinderFrame)', 1, true)
            check(clientOpener or guarded == "stub.GetLibrary" or guarded:find("^lib%.") or guarded:find("^library%."),
                name .. ".lua guards " .. guarded .. " as if a client lacked it")
        end
        for namespace in source:gmatch("(C_%w+) and C_%w+%.") do
            check(namespace == "C_Weather", name .. ".lua guards " .. namespace .. " as if a client lacked it")
        end
    end
    -- Button and map placements share one exception-safe flag helper.
    local file = assert(io.open(root .. "/MSUF_Suite_Minimap/Host.lua", "rb"))
    local host = file:read("*a")
    file:close()
    local _, wrappers = host:gsub("Dispatch%(write", "")
    check(wrappers == 1, "Host.lua keeps " .. wrappers .. " copies of the placement flag wrapper")
    -- One ring placer serves the border and the three shadow steps.
    local _, rings = host:gsub('SetPoint%("BOTTOMLEFT", host, "TOPLEFT"', "")
    check(rings == 1, "Host.lua keeps " .. rings .. " copies of the ring geometry")
    -- GameTooltip and the minimap files' own functions always exist once the
    -- TOC has loaded: nothing probes them.
    local sources, functions = {}, {}
    for _, name in ipairs(H.MODULES) do
        local handle = assert(io.open(root .. "/MSUF_Suite_Minimap/" .. name .. ".lua", "rb"))
        sources[name] = handle:read("*a"):gsub("%-%-[^\n]*", "")
        handle:close()
        for defined in sources[name]:gmatch("function (MM%.%w+)%(") do functions[defined] = true end
        for defined in sources[name]:gmatch("\n(MM%.%u%w*) = %u%w*\n") do functions[defined] = true end
        for defined in sources[name]:gmatch("function (S%.%w+)%(") do functions[defined] = true end
    end
    for _, name in ipairs(H.MODULES) do
        local code = sources[name]
        local probe = code:match("(GameTooltip) and") or code:match("not (GameTooltip) then")
            or code:match("and (UIParent) then")
        for used in code:gmatch("if ([MS]M?%.%w+) then") do
            if functions[used] then probe = probe or used end
        end
        for used in code:gmatch("([MS]M?%.%w+) and [MS]M?%.%w+%(") do
            if functions[used] then probe = probe or used end
        end
        check(not probe, name .. ".lua probes " .. tostring(probe) .. " as if it could be missing")
    end
    print("Minimap calls the client APIs both clients have without existence checks passed")
end

-- A font file that loaded after its first use keeps its path: S.FontRevision moves (Core/FontBridge.lua)
-- and the next refresh draws the texts once more.
do
    local W = H.New(root, "Mainline")
    W.editModeReady = true
    H.Enable(W)
    W.Step()
    local S, writes = W.S, 0
    local SetStyledFont = S.SetStyledFont
    S.SetStyledFont = function(...) writes = writes + 1 return SetStyledFont(...) end
    S.Apply("minimap")
    check(writes == 0, "an unchanged refresh wrote " .. writes .. " minimap fonts")
    S.FontRevision = S.FontRevision + 1
    S.Apply("minimap")
    check(writes > 0, "the minimap texts were not drawn again once their font had loaded")
    writes = 0
    S.Apply("minimap")
    check(writes == 0, "a loaded font was drawn at every refresh")
end

-- The apply categories come from the catalog sections: every setting the
-- module reads re-runs at least one category, and a section's settings join
-- its category without a hand-kept list.
do
    local W = H.New(root, "Mainline")
    local categories, covered = W.MM.applyCategories, {}
    for _, category in ipairs(categories) do
        for _, key in ipairs(category.keys) do covered[key] = (covered[key] or 0) + 1 end
    end
    -- enabled starts and stops the module; captured is the one-time import mark.
    for _, rule in ipairs(W.S.catalog.minimap.controls) do
        if rule.key ~= "enabled" and rule.key ~= "captured" then
            assert(covered[rule.key], rule.key .. " is in no apply category")
        end
    end
    local function Has(name, key)
        for _, category in ipairs(categories) do
            if category.name == name then
                for _, listed in ipairs(category.keys) do if listed == key then return true end end
            end
        end
        return false
    end
    assert(Has("texts", "infoClockFont") and Has("texts", "tooltipScale") and Has("texts", "infoDifficultyColors")
        and Has("elements", "buttonTrackingX") and Has("elements", "landingIcon") and Has("border", "styleGlowScale")
        and Has("input", "zoomOutY") and Has("drawer", "drawerColumns") and Has("specialization", "specCorner")
        and Has("geometry", "hoverWidth") and not Has("position", "size"),
        "a catalog section's settings did not reach its apply category")
    print("Minimap apply categories derived from the catalog sections passed")
end

-- Switching the minimap backdrop from shaped art to a plain rectangle resets
-- the art tint once on the edge and skips SetVertexColor on repeated plain paints.
do
    local W = H.New(root, "Mainline")
    H.Enable(W, { captured = true, styleBackdrop = true, shape = W.Suite.MinimapShape.CIRCLE,
        styleBackdropAlpha = 50, styleBackdropColor = "808080" })
    W.Step()
    local backdrop = assert(W.MM.style and W.MM.style.backdrop, "missing minimap backdrop")
    local origVertex, vertexCalls, vr, vg, vb, va = backdrop.SetVertexColor, 0, 0.5, 0.5, 0.5, 0.5
    backdrop.SetVertexColor = function(self, r, g, b, a)
        vertexCalls, vr, vg, vb, va = vertexCalls + 1, r, g, b, a
        if origVertex then return origVertex(self, r, g, b, a) end
    end
    assert(W.S.Set("minimap", "shape", W.Suite.MinimapShape.SQUARE))
    W.Step()
    assert(vr == 1 and vg == 1 and vb == 1 and va == 1 and vertexCalls == 1,
        ("plain backdrop kept art tint (%s,%s,%s,%s, calls=%d)"):format(tostring(vr), tostring(vg), tostring(vb), tostring(va), vertexCalls))
    assert(W.S.Set("minimap", "styleBackdropAlpha", 80))
    W.Step()
    assert(vertexCalls == 1, "repeated plain backdrop paint reset vertex color again: " .. vertexCalls)
    print("Minimap backdrop art-to-plain vertex color reset passed")
end
