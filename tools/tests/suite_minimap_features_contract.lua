local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local function check(value, message) if not value then error(message, 2) end end

-- Map visibility: pet battle and vehicle conditions join the state driver
-- ahead of the mode, a mouseover map asks them before it shows, instances
-- re-apply on zone changes, Edit Mode always shows the map.
do
    local W = H.New(root, "Mainline")
    local inside, kind, petBattle = false, "none", false
    W.G.IsInInstance = function() return inside, kind end
    W.G.SecureCmdOptionParse = function(value)
        if petBattle and value:find("[petbattle]", 1, true) then return "hide" end
        return "show"
    end
    H.Enable(W, { captured = true })
    W.Step()
    local S, MM = W.S, W.MM
    local host = MM.host
    check(host.stateDriver == nil and host.shown, "Always without conditions needs no driver")
    assert(S.Set("minimap", "hidePetBattle", true))
    check(host.stateDriver == "[petbattle] hide; show", "pet battle condition: " .. tostring(host.stateDriver))
    assert(S.Set("minimap", "hideVehicle", true))
    check(host.stateDriver == "[petbattle] hide; [@player,unithasvehicleui] hide; [vehicleui] hide; show",
        "vehicle condition")
    assert(S.Set("minimap", "visibility", 2))
    check(host.stateDriver == "[petbattle] hide; [@player,unithasvehicleui] hide; [vehicleui] hide; [combat] show; hide",
        "conditions before combat")
    S.SetEditMode(true)
    check(host.stateDriver == nil and host.shown, "Edit Mode must show the map without conditions")
    S.SetEditMode(false)
    assert(S.Set("minimap", "hideVehicle", false))
    -- A hidden mouseover map wakes only while no condition hides it.
    assert(S.Set("minimap", "visibility", 4))
    check(host.stateDriver == nil and not host.shown, "mouseover starts hidden")
    W.Fire(MM.catcher, "OnEnter")
    check(host.shown, "mouseover did not show the map")
    petBattle = true
    W.Event("PET_BATTLE_OPENING_START")
    check(not host.shown, "a pet battle did not hide the hovered map")
    petBattle = false
    W.Event("PET_BATTLE_CLOSE")
    check(host.shown, "the map did not return after the pet battle")
    assert(S.Set("minimap", "hidePetBattle", false))
    assert(S.Set("minimap", "visibility", 1))
    -- Instances: the zone change decides.
    assert(S.Set("minimap", "hideInstances", W.Suite.MinimapInstanceHide.RAIDS))
    inside, kind = true, "raid"
    W.Event("PLAYER_ENTERING_WORLD")
    check(not host.shown, "the map stayed in a raid")
    inside, kind = true, "party"
    W.Event("ZONE_CHANGED_NEW_AREA")
    check(host.shown, "a dungeon hid the map with the raid setting")
    assert(S.Set("minimap", "hideInstances", W.Suite.MinimapInstanceHide.BOTH))
    check(not host.shown, "the dungeon setting did not hide the map")
    inside, kind = false, "none"
    W.Event("ZONE_CHANGED_NEW_AREA")
    check(host.shown, "leaving the instance did not show the map")
    -- Zone changes during combat wait for its end.
    inside, kind = true, "party"
    W.SetCombat(true)
    W.Event("ZONE_CHANGED_NEW_AREA")
    check(host.shown, "the protected map changed in combat")
    W.SetCombat(false)
    W.Step()
    check(not host.shown, "the queued instance rule was not applied after combat")
    inside, kind = false, "none"
    assert(S.Set("minimap", "hideInstances", 1))
    check(host.shown, "Never did not restore the map")
    -- The key binding hides the map for the session, never in combat.
    W.SetCombat(true)
    check(not W.M:ToggleShown() and host.shown, "the shortcut acted in combat")
    W.SetCombat(false)
    check(W.M:ToggleShown() and not host.shown, "the shortcut did not hide the map")
    assert(S.Set("minimap", "visibility", 1))
    check(not host.shown, "a refresh forgot the session hide")
    check(W.M:ToggleShown() and host.shown, "the shortcut did not show the map again")
    print("Minimap visibility conditions (pet battle, vehicle, instances, Edit Mode, mouseover, key binding) passed")
end

-- The right click keeps Blizzard's ping until it gets an action.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, client)
    local calendar, pings = 0, {}
    W.G.ToggleCalendar = function() calendar = calendar + 1 end
    local function NativePing(_, button) pings[button] = (pings[button] or 0) + 1 end
    W.map:SetScript("OnMouseUp", NativePing)
    H.Enable(W, { captured = true, shape = W.Suite.MinimapShape.WIDE })
    W.Step()
    local S, map = W.S, W.map
    check(map:GetScript("OnMouseUp") == NativePing, "a Suite handler takes the protected Minimap:PingLocation path")
    local clicks = assert(W.MapActionFrame(), "missing map action frame")
    check(clicks:GetParent() == map and select(2, clicks:GetPoint()) == W.MM.clip and clicks:GetFrameLevel() == map:GetFrameLevel()
        and not clicks.motion and not clicks.wheel, "map actions must track the visible map below its buttons without taking hover or zoom")
    W.MapMouseUp("RightButton")
    check(pings.RightButton == 1 and calendar == 0, "the default right click must stay Blizzard's ping")
    assert(S.Set("minimap", "rightClick", 3))
    check(map:GetScript("OnMouseUp") == NativePing, "changing the right action replaced Blizzard's handler")
    W.MapMouseUp("RightButton")
    check(pings.RightButton == 1 and calendar == 1, "the right click did not open the calendar instead of pinging")
    W.SetCombat(true)
    W.MapMouseUp("RightButton")
    W.MapMouseUp("LeftButton")
    W.SetCombat(false)
    check(calendar == 1 and pings.RightButton == 1, "the right click acted in combat")
    W.MapMouseUp("LeftButton")
    W.MapMouseUp("Button4")
    W.MapMouseUp("Button5")
    check(pings.LeftButton == 2 and pings.Button4 == 1 and pings.Button5 == 1, "native mouse clicks lost their ping")
    assert(S.Set("minimap", "rightClick", 1))
    assert(S.Set("minimap", "middleClick", 1))
    W.MapMouseUp("RightButton")
    W.MapMouseUp("MiddleButton")
    check(pings.RightButton == 2 and not pings.MiddleButton and calendar == 1, "resetting the actions routed a click incorrectly")
    assert(S.Set("minimap", "middleClick", 3))
    map:SetParent(W.G.UIParent)
    check(not clicks:IsShown(), "losing ownership left the minimap action frame active")
    W.Step()
    check(clicks:IsShown(), "reclaiming the minimap did not restore its custom clicks")
    assert(S.Set("minimap", "enabled", false))
    check(not clicks:IsShown() and map:GetScript("OnMouseUp") == NativePing, "disabling the minimap left an action frame active")
    W.MapMouseUp("MiddleButton")
    check(pings.MiddleButton == 1, "disabling did not return the middle button to Blizzard")
    print(client .. " minimap custom clicks and native ping passed")
end

-- Movement can arrive many times inside one latency interval. Nothing is
-- due yet, so avoid all frame reads. A hidden sample must not use the interval.
do
    local W = H.New(root, "Mainline")
    H.Enable(W, { captured = true, infoLatency = true, infoLatencyReveal = 2, infoLatencyInterval = 5 })
    W.Step()
    W.SetCombat(true)
    local entry = assert(W.M.infoEntries.Latency)
    local reads, shown = 0, entry.button.IsShown
    entry.button.IsShown = function(self) reads = reads + 1 return shown(self) end
    entry.telemetryAt = W.now
    for i = 1, 24 do
        W.now = i * .2
        W.Event(i % 2 == 0 and "PLAYER_STARTED_MOVING" or "PLAYER_STOPPED_MOVING")
    end
    check(reads == 0, "movement read latency visibility before the next sample was due")
    W.now = 5
    entry.button:Hide()
    W.Event("PLAYER_STARTED_MOVING")
    check(reads > 0 and entry.telemetryAt == 0, "a hidden latency sample consumed the interval")
    entry.button:Show()
    W.Event("PLAYER_STOPPED_MOVING")
    check(entry.telemetryAt == 5, "a due latency sample was lost")
    W.now = 5.2
    W.Event("ZONE_CHANGED_NEW_AREA")
    check(entry.telemetryAt == 5.2, "zone change did not force a fresh sample")
end

-- Information texts on mouseover: hidden until the pointer is over the map,
-- sampled again when they appear; the hover catcher runs for them.
do
    local W = H.New(root, "Mainline")
    -- Nothing else on mouseover: the text alone asks for the hover catcher.
    H.Enable(W, { captured = true, infoClock = true, infoClockReveal = 1, infoLocation = false, zoomButtons = 2,
        showLanding = 1 })
    W.Step()
    local MM = W.MM
    local clock = W.M.infoEntries.Clock
    check(clock.active and not clock.button.shown, "a mouseover clock showed without the pointer")
    check(MM.catcher.shown, "a mouseover text needs the hover catcher")
    W.Fire(MM.catcher, "OnEnter")
    check(clock.button.shown and clock.label.text ~= nil, "hovering did not show and fill the clock")
    W.Fire(MM.catcher, "OnLeave"); W.Advance(0.2)
    check(not clock.button.shown, "the clock stayed after the pointer left")
    assert(W.S.Set("minimap", "infoClockReveal", 2))
    check(clock.button.shown, "Always did not show the clock")
    check(not MM.catcher.shown, "the catcher stayed without a mouseover text")
    print("Minimap information texts on mouseover passed")
end

-- North marker: rides the map edge opposite the player's turn while the map
-- rotates; it stops following the heading while hidden.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, client)
    local facing = 0
    W.G.GetPlayerFacing = function() return facing end
    H.Enable(W, { captured = true, rotate = 2, showNorth = true, size = 190, shape = 1 })
    W.Step()
    local MM = W.MM
    local north
    for _, child in ipairs(MM.host.children) do
        if child.label and child.label.text == "N" then north = child end
    end
    check(north and north.shown, "the north marker is missing while the map rotates")
    local function Point()
        local _, _, _, x, y = north:GetPoint(1)
        return x, y
    end
    local x, y = Point()
    check(H.Near(x, 0) and H.Near(y, 88), "facing north puts N at the top edge")
    facing = math.pi / 2 -- west
    W.Advance(0.06)
    x, y = Point()
    check(H.Near(x, 88) and H.Near(y, 0, 1e-4), "facing west puts N on the right edge")
    -- The mouseover size moves the edge while the player stands still.
    assert(W.S.SetMany("minimap", { hoverResize = true, hoverWidth = 400, hoverHeight = 400 }))
    W.Fire(W.map, "OnEnter")
    W.Step()
    x, y = Point()
    check(H.Near(x, 193) and H.Near(y, 0, 1e-4), "N stayed inside the map that the pointer enlarged")
    W.Fire(W.map, "OnLeave")
    W.Advance(0.2)
    x, y = Point()
    check(H.Near(x, 88) and H.Near(y, 0, 1e-4), "N stayed outside the map that shrank back")
    -- A vertical ray on a tall hover map is bounded only by its height.
    assert(W.S.Set("minimap", "hoverWidth", 120))
    facing = 0
    W.Fire(W.map, "OnEnter")
    W.Step()
    x, y = Point()
    check(H.Near(x, 0) and H.Near(y, 193), client .. ": north missed the tall map's top edge")
    facing = 0.001
    W.Advance(0.06)
    x, y = Point()
    check(x > 0 and x < 1 and H.Near(y, 193), client .. ": near north left the top edge")
    facing = 0
    W.Advance(0.06)
    x, y = Point()
    check(H.Near(x, 0) and H.Near(y, 193), client .. ": returning to north moved N inward")
    assert(W.S.Set("minimap", "rotate", 3))
    check(not north.shown, "north stays up: the marker must hide")
    print("Minimap north marker passed")
end

-- Quick actions bar beside a mouseover map: hovering an icon keeps the map
-- shown and the hover catcher covers the bar at every offset and map size.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, client)
    H.Enable(W, { captured = true, visibility = 4, size = 200 })
    W.Step()
    local S, MM = W.S, W.MM
    local host, catcher = MM.host, MM.catcher
    local function Reach()
        W.Step()
        local _, _, _, left, top = catcher:GetPoint(1)
        local _, _, _, right, bottom = catcher:GetPoint(2)
        return -left, right, top, -bottom
    end
    local plain = { Reach() }
    assert(S.Set("minimap", "quickStrip", true))
    local strip
    for _, child in ipairs(host.children) do if child.bg and child.height == 28 then strip = child end end
    local cell = assert(strip and strip.children[1], "the quick actions bar is missing")
    local half = strip.width / 2
    check(select(4, Reach()) >= 64, client .. ": the hover area does not reach the quick actions bar")
    W.Fire(catcher, "OnEnter")
    check(host.shown, client .. ": hovering did not show the map")
    W.Fire(catcher, "OnLeave")
    W.Fire(cell, "OnEnter")
    W.Advance(0.2)
    check(host.shown, client .. ": the map hid while the pointer was on the quick actions bar")
    W.Fire(cell, "OnLeave")
    W.Advance(0.2)
    check(not host.shown, client .. ": the map stayed after the pointer left the quick actions bar")
    assert(S.SetMany("minimap", { quickX = -400, quickY = 250 }))
    local left, right, top, bottom = Reach()
    check(left == 300 + half and top == 50 and right == plain[2] and bottom == plain[4],
        client .. ": a bar above and left of the map is not covered")
    assert(S.SetMany("minimap", { quickX = 400, hoverResize = true, hoverWidth = 400, hoverHeight = 300 }))
    check(select(2, Reach()) == 300 + half, client .. ": a bar right of the map is not covered")
    W.Fire(catcher, "OnEnter")
    left, right, top = Reach()
    check(MM.width == 400 and right == 200 + half and top == plain[3],
        client .. ": the hover area kept the bar's place beside the smaller map")
    W.Fire(catcher, "OnLeave")
    W.Advance(0.2)
    assert(S.SetMany("minimap", { quickStrip = false, hoverResize = false }))
    left, right, top, bottom = Reach()
    check(left == plain[1] and right == plain[2] and top == plain[3] and bottom == plain[4],
        client .. ": the removed bar still widens the hover area")
    print(client .. " minimap quick actions bar on a mouseover map passed")
end

-- A second click on the micro menu's opener closes it: the press reaches the
-- click-away check before the release reaches the opener.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, client)
    W.New("Button", "CharacterMicroButton", W.UIParent).layoutIndex = 1
    H.Enable(W, { captured = true, quickStrip = true, middleClick = 5, rightClick = 5 })
    W.Step()
    local S, MM, map = W.S, W.MM, W.map
    local bar
    for _, child in ipairs(MM.host.children) do if child.bg and child.height == 28 then bar = child end end
    local cell, other = bar.children[1], bar.children[2]
    -- The icon keeps its action wherever it was dragged.
    S.ModuleState("minimap").quickOrder = "2,3,1"
    MM.QuickStrip(S.Config("minimap"))
    local function Click(frame, button)
        W.MouseDown(frame, button)
        W.Advance(0.4) -- a slow click
        if frame == map then W.MapMouseUp(button) else W.Click(frame, button) end
    end
    for name, opener in pairs({ middle = { map, "MiddleButton" }, right = { map, "RightButton" }, icon = { cell, "LeftButton" } }) do
        local where = client .. ", " .. name .. " click: "
        Click(opener[1], opener[2])
        local flyout = MM.microMenu
        check(flyout and flyout.shown, where .. "the micro menu did not open")
        Click(opener[1], opener[2])
        check(not flyout.shown, where .. "the second click opened the micro menu again")
        Click(opener[1], opener[2])
        flyout.mouseOver = true
        W.MouseDown(flyout, "LeftButton")
        check(flyout.shown, where .. "a press on the micro menu closed it")
        flyout.mouseOver = false
        W.MouseDown(map, "LeftButton")
        check(not flyout.shown, where .. "a left click on the map kept the micro menu open")
        Click(opener[1], opener[2])
        W.MouseDown(other, "LeftButton")
        check(not flyout.shown, where .. "another quick action kept the micro menu open")
        Click(opener[1], opener[2])
        W.MouseDown(W.UIParent, opener[2])
        check(not flyout.shown, where .. "a click elsewhere kept the micro menu open")
    end
    assert(S.Set("minimap", "rightClick", 1))
    Click(map, "MiddleButton")
    W.MouseDown(map, "RightButton")
    check(not MM.microMenu.shown, client .. ": a right click without an action kept the micro menu open")
    print(client .. " minimap micro menu second click passed")
end

-- Under the Gamepad UI World map and Equipment open a one-row flyout: it closes the same way.
do
    local W = H.New(root, "Forever", { beforeModules = function(W)
        W.G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    end })
    W.New("Button", "CharacterMicroButton", W.UIParent).layoutIndex = 1
    W.New("Button", "QuestLogMicroButton", W.UIParent).layoutIndex = 2
    H.Enable(W, { captured = true, quickStrip = true, middleClick = 4, rightClick = 1 })
    W.Step()
    local MM, map = W.MM, W.map
    local bar
    for _, child in ipairs(MM.host.children) do if child.bg and child.height == 28 then bar = child end end
    local function Click(frame, button)
        W.MouseDown(frame, button)
        if frame == map then W.MapMouseUp(button) else W.Click(frame, button) end
    end
    for index, name in ipairs({ "Micro menu", "World map", "Equipment" }) do
        local cell = bar.children[index]
        Click(cell, "LeftButton")
        local flyout = MM.microMenu
        check(flyout and flyout.shown, name .. ": the flyout did not open")
        Click(cell, "LeftButton")
        check(not flyout.shown, name .. ": the second click opened the flyout again")
        for _, button in ipairs({ "LeftButton", "RightButton" }) do
            Click(cell, "LeftButton")
            W.MouseDown(map, button)
            check(not flyout.shown, name .. ": a " .. button .. " press on the map kept the flyout open")
        end
        Click(cell, "LeftButton")
        W.MouseDown(bar.children[index % 3 + 1], "LeftButton")
        check(not flyout.shown, name .. ": a press on the next icon kept the flyout open")
    end
    Click(map, "MiddleButton")
    Click(map, "MiddleButton")
    check(not MM.microMenu.shown, "the second middle click opened the world map flyout again")
    print("Forever minimap window flyout second click passed")
end

-- Drawer: opens on mouseover and closes after the pointer left; the timed
-- close; the key binding; hidden buttons wait in the park.
do
    local W = H.New(root, "Mainline")
    local map = W.map
    local function Icon(name)
        local button = W.Button(name, map, 31, 31)
        button.points = {}
        button:SetPoint("CENTER", map, "CENTER", 80, 10)
        return button
    end
    local alpha, beta, gamma = Icon("LibDBIcon10_Alpha"), Icon("LibDBIcon10_Beta"), Icon("LibDBIcon10_Gamma")
    H.Enable(W, { captured = true, drawerOpenOnHover = true })
    W.Step()
    local S, MM = W.S, W.MM
    local panel, toggle = MM.panel, nil
    for _, frame in ipairs(MM.host.children) do
        if frame.kind == "Button" and frame.minimapOffsetKey == "drawer" then toggle = frame end
    end
    check(toggle and toggle.shown and not panel.shown, "drawer toggle")
    W.Fire(toggle, "OnEnter")
    check(panel.shown, "hovering the drawer button did not open it")
    W.Fire(toggle, "OnLeave")
    panel.mouseOver = true
    W.Advance(0.5)
    check(panel.shown, "the drawer closed under the pointer")
    panel.mouseOver = false
    W.Advance(0.5)
    check(not panel.shown, "the drawer stayed after the pointer left")
    -- The key opens it away from the pointer: the chosen seconds count, not the pointer's short grace.
    check(W.M:ToggleDrawer() and panel.shown, "the drawer shortcut did not open the drawer with mouseover opening on")
    W.Advance(60)
    check(panel.shown, "the drawer opened by its shortcut closed like one opened on mouseover")
    check(W.M:ToggleDrawer() and not panel.shown, "the drawer shortcut did not close the drawer with mouseover opening on")
    W.Fire(toggle, "OnEnter")
    W.Fire(toggle, "OnLeave")
    W.Advance(0.5)
    check(not panel.shown, "a drawer opened on mouseover stayed after one opened by its shortcut")
    -- A timed close without mouseover opening.
    assert(S.Set("minimap", "drawerOpenOnHover", false))
    assert(S.Set("minimap", "drawerAutoClose", 3))
    W.Click(toggle)
    check(panel.shown, "a click did not open the drawer")
    W.Advance(2)
    check(panel.shown, "the drawer closed early")
    W.Advance(1.5)
    check(not panel.shown, "the drawer did not close after its seconds")
    W.modifiers.shift = true
    W.Click(toggle)
    W.Advance(10)
    check(panel.shown and toggle.pin.shown, "a pinned drawer timed out")
    W.Click(toggle)
    W.modifiers.shift = nil
    check(panel.shown and not toggle.pin.shown, "unpinning closed the drawer")
    W.Advance(4)
    check(not panel.shown, "unpinning did not restore the timer")
    assert(S.Set("minimap", "drawerAutoClose", 0))
    -- The key binding opens and closes it.
    check(W.M:ToggleDrawer() and panel.shown, "the drawer shortcut did not open the drawer")
    W.Advance(60)
    check(panel.shown, "0 seconds must keep the drawer open")
    check(W.M:ToggleDrawer() and not panel.shown, "the drawer shortcut did not close the drawer")
    -- An open drawer hides and returns with the UI or the map: it still
    -- closes on a click elsewhere and after its seconds.
    local function UICycle() W.UIParent:Hide(); W.UIParent:Show() end
    local function MapCycle() assert(W.M:ToggleShown() and W.M:ToggleShown()) end
    for name, cycle in pairs({ UI = UICycle, map = MapCycle }) do
        check(W.M:ToggleDrawer() and panel.shown, "the drawer did not open before the " .. name .. " hid")
        cycle()
        W.Step()
        check(panel:IsVisible(), "the drawer did not return with the " .. name)
        W.Event("GLOBAL_MOUSE_DOWN", "LeftButton")
        check(not panel.shown, "a click elsewhere kept the drawer open after the " .. name .. " was hidden once")
    end
    assert(S.Set("minimap", "drawerAutoClose", 3))
    W.Click(toggle)
    W.UIParent:Hide()
    W.Advance(5)
    W.UIParent:Show()
    check(panel:IsVisible(), "the drawer's seconds ran while the UI was hidden")
    W.Advance(3.5)
    check(not panel.shown, "the drawer did not close after its seconds once the UI returned")
    assert(S.Set("minimap", "drawerAutoClose", 0))
    -- Hidden buttons wait in the hidden park and come back.
    assert(S.Set("minimap", "drawerHide", "LibDBIcon10_Beta"))
    check(beta:GetParent() == MM.park and alpha:GetParent() == panel and gamma:GetParent() == panel,
        "a hidden button stayed in the drawer")
    assert(S.Set("minimap", "drawerHide", ""))
    check(beta:GetParent() == panel, "a button shown again did not return to the drawer")
    print("Minimap drawer mouseover opening, timed close, key binding and hidden buttons passed")
end

-- Group finder Automatic style follows the minimap look; the data bar preset
-- attaches below the map.
do
    local W = H.New(root, "Mainline")
    local Style, styles = W.Suite.MinimapStyle, W.Suite.MinimapGroupFinderStyle
    check(Style.GroupFinderStyle({ dungeonStyle = styles.DEFAULT }) == styles.DEFAULT, "explicit style changed")
    check(Style.GroupFinderStyle({ dungeonStyle = styles.AUTO, stylePreset = 9 }) == styles.MODERN_DARK,
        "Midnight Dark did not pick the dark button")
    check(Style.GroupFinderStyle({ dungeonStyle = styles.AUTO, stylePreset = 7 }) == styles.DEFAULT,
        "MSUF Forever did not keep the plain button")
    local values = W.Suite.DataTextPresetValues("minimap", 1, W.S.Config("dataTexts"))
    check(values.bar1MinimapDock == true and values.bar1Width == W.S.Config("minimap").size,
        "the Minimap companion preset is not attached below the map at its width")
    print("Minimap group finder Automatic style and companion data bar passed")
end

-- One place for addon launchers: with the drawer on, Blizzard's addon
-- compartment sits in the drawer; without addon buttons it stands alone on
-- the drawer's row; without the drawer it returns to its own slot, and
-- disabling the module gives it back to Blizzard.
do
    local W = H.New(root, "Mainline")
    local map, G = W.map, W.G
    local compartment = G.AddonCompartmentFrame
    local menuOpen = false
    function compartment:IsMenuOpen() return menuOpen end
    local button = W.Button("LibDBIcon10_Alpha", map, 31, 31)
    button.points = {}
    button:SetPoint("CENTER", map, "CENTER", 80, 10)
    H.Enable(W, { captured = true, showCompartment = true })
    W.Blizzard(function() compartment:Show() end)
    W.Step()
    local S, MM = W.S, W.MM
    local panel = MM.panel
    check(W.Suite.MinimapCompartmentInDrawer(S.Config("minimap")), "the compartment does not belong to the drawer")
    S.Apply("minimap")
    W.Step()
    check(compartment:GetParent() == panel and button:GetParent() == panel, "the compartment is not in the drawer")
    check(select(4, compartment:GetPoint(1)) * compartment.scale < select(4, button:GetPoint(1)) * button.scale,
        "the compartment does not come first in the drawer")
    -- Its menu opens outside the panel: a click there keeps the drawer.
    local toggle
    for _, frame in ipairs(MM.host.children) do
        if frame.kind == "Button" and frame.minimapOffsetKey == "drawer" then toggle = frame end
    end
    W.Click(toggle)
    menuOpen = true
    W.Event("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(panel.shown, "clicking the compartment's menu closed the drawer")
    menuOpen = false
    W.Event("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(not panel.shown, "a click away kept the drawer open")
    -- The list names it like the setting does.
    assert(S.Set("minimap", "drawerList", true))
    local named = false
    for _, label in ipairs(panel.listLabels or {}) do
        if label.shown and label.text == "Addon compartment" then named = true end
    end
    check(named, "the drawer list does not name the compartment")
    assert(S.Set("minimap", "drawerList", false))
    -- Without the drawer the compartment returns to its own row slot.
    assert(S.Set("minimap", "collectButtons", false))
    check(compartment:GetParent() ~= panel and compartment:GetParent():GetParent() == MM.host, "the compartment lost its slot")
    assert(S.Set("minimap", "collectButtons", true))
    check(compartment:GetParent() == panel, "the compartment did not return to the drawer")
    assert(S.Set("minimap", "enabled", false))
    check(compartment:GetParent() == W.cluster, "disabling the module kept Blizzard's compartment")
    print("Minimap addon compartment inside the addon button drawer passed")
end

-- The calendar day text replaces Blizzard's calendar button, and the invite
-- mark moves onto the text while the clock is off.
do
    local W = H.New(root, "Mainline")
    local invites = 0
    W.G.C_Calendar = { GetNumPendingInvites = function() return invites end }
    H.Enable(W, { captured = true, infoClock = false, infoLocation = false })
    W.Step()
    local S, MM, G = W.S, W.MM, W.G
    local calendar = G.GameTimeFrame
    check(calendar:GetParent() ~= MM.park, "the calendar button starts on the row")
    assert(S.Set("minimap", "infoCalendarDay", true))
    check(calendar:GetParent() == MM.park, "the calendar day text did not replace Blizzard's calendar button")
    local day = W.M.infoEntries.CalendarDay
    invites = 1
    W.Event("CALENDAR_UPDATE_PENDING_INVITES")
    check(day.invite and day.invite.shown, "the calendar day text does not carry the invite mark")
    assert(S.Set("minimap", "infoClock", true))
    check(not day.invite.shown and W.M.infoEntries.Clock.invite.shown, "the clock did not take the invite mark back")
    assert(S.Set("minimap", "infoCalendarDay", false))
    check(calendar:GetParent() ~= MM.park and not W.M.infoEntries.Clock.invite.shown,
        "Blizzard's calendar button did not come back with its own invite display")
    print("Minimap calendar day text replacing the calendar button passed")
end
