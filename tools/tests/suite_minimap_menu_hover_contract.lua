-- Blizzard closes a menu as soon as the button it belongs to is no longer visible (Blizzard_Menu/Menu.lua,
-- GenerateMenuInternal). The menus of the minimap's buttons open beside the hover area, so whatever shows only
-- on mouseover has to stay while such a menu is open and to go once it has closed with the pointer elsewhere.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local CLOSED = "MenuProxy.OnClose"
local ALWAYS, MOUSEOVER = 1, 4
local failures = {}

-- The menu manager as the minimap meets it: opening a menu closes the one before, every closing menu reports to
-- the registry after it has left the manager, and an open one looks at its owner every frame (W.Wait).
local function InstallMenus(W)
    local G, manager, open = W.G, {}, nil
    function W.CloseMenu()
        local menu = open
        if not menu then return end
        open = nil
        if menu.closed then menu.closed() end
        G.EventRegistry:TriggerEvent(CLOSED, menu, "Unspecified")
    end
    function W.OpenMenu(owner, closed)
        W.CloseMenu()
        open = { closed = closed, owner = owner, GetOwnerRegion = function() return owner end }
        return open
    end
    function W.MenuOwner() return open and open.owner end
    function manager:GetOpenMenu() return open end
    G.Menu = { GetManager = function() return manager end }
    local entry = { SetEnabled = function() end, CreateTitle = function() end }
    function entry:CreateButton() return entry end
    function entry:CreateRadio() return entry end
    G.MenuUtil = { CreateContextMenu = function(owner, generator, ...)
        generator(owner, entry, ...)
        return W.OpenMenu(owner)
    end }
    -- MiniMapTrackingButtonMixin replaces DropdownButtonMixin:OnMenuClosed: this dropdown never triggers its
    -- own "OnMenuClose" event, on any client.
    local button = W.cluster.Tracking.Button
    function button:RegisterCallback() end
    function button:UnregisterCallback() end
    function button:OpenMenu() self.menu = W.OpenMenu(self, function() self.menu = nil end) end
    function button:CloseMenu() W.CloseMenu() end
    function button:IsMenuOpen() return self.menu ~= nil end
    -- Who listens to closing menus right now.
    local registry, listeners = G.EventRegistry, {}
    local Register, Unregister = registry.RegisterCallback, registry.UnregisterCallback
    function registry:RegisterCallback(event, callback, owner)
        if event == CLOSED then listeners[owner] = true end
        return Register(self, event, callback, owner)
    end
    function registry:UnregisterCallback(event, owner)
        if event == CLOSED then listeners[owner] = nil end
        return Unregister(self, event, owner)
    end
    function W.Listening() return next(listeners) ~= nil end
end

local function New(client, values)
    local W = H.New(root, client, { clientSecurity = true })
    W.editModeReady = true
    InstallMenus(W)
    values.captured = true
    H.Enable(W, values)
    W.Step()
    W.Advance(1)
    function W.Wait(seconds)
        for _ = 1, math.floor(seconds / .05 + .5) do
            W.Advance(.05)
            local owner = W.MenuOwner()
            if owner and not owner:IsVisible() then W.CloseMenu() end
        end
    end
    -- The pointer rests on the map or one of its buttons (frame), or outside the hover area (nil).
    local over
    local function Move(frame)
        local before = over
        over = frame
        if before then before.mouseOver = false end
        if frame then frame.mouseOver = true end
        W.MM.catcher.mouseOver = frame ~= nil
        if before then W.Fire(before, "OnLeave") end
        if frame then W.Fire(frame, "OnEnter") end
    end
    function W.Point(frame)
        -- The way out of a button crosses the area around it.
        if not frame and over ~= W.MM.catcher then Move(W.MM.catcher) end
        Move(frame)
        W.Wait(1)
    end
    -- Over the map first, then onto the button.
    function W.Hover(frame)
        W.Point(W.MM.catcher)
        W.Point(frame)
        assert(frame:IsVisible(), "the button to click is not on screen")
    end
    return W
end

local function Scenario(client, name, run)
    local function check(value, message)
        if not value then failures[#failures + 1] = client .. ", " .. name .. ": " .. message end
    end
    run(check)
end

local function DrawerToggle(W)
    for _, frame in ipairs(W.MM.host.children) do
        if frame.kind == "Button" and frame.minimapOffsetKey == "drawer" then return frame end
    end
end

-- The pointer goes onto the open menu of owner, rests there and picks an entry; shown() is what mouseover reveals.
local function UseMenu(W, check, owner, shown)
    check(W.MenuOwner() == owner, "the menu did not open")
    W.Point(nil)
    check(W.MenuOwner() == owner, "the menu closed under the pointer")
    check(shown(), "the menu's button hid while its menu was open")
    W.CloseMenu()
    W.Wait(1)
    check(not shown(), "nothing hid after the menu closed with the pointer elsewhere")
    check(not W.Listening(), "a closed menu left a listener behind")
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    for _, single in ipairs({ false, true }) do
        local suffix = single and " that shows only on mouseover" or ""
        Scenario(client, "tracking button" .. suffix .. " on a mouseover map", function(check)
            local W = New(client, { visibility = MOUSEOVER, trackingMouseover = single })
            local button = W.cluster.Tracking.Button
            W.Hover(button)
            button:OpenMenu()
            UseMenu(W, check, button, function() return W.MM.host:IsShown() end)
        end)
    end
    Scenario(client, "middle click on a mouseover map", function(check)
        local W = New(client, { visibility = MOUSEOVER })
        W.Point(W.MM.catcher)
        W.MapMouseUp("MiddleButton")
        UseMenu(W, check, W.cluster.Tracking.Button, function() return W.MM.host:IsShown() end)
    end)
    Scenario(client, "mouseover tracking button on a permanent map", function(check)
        local W = New(client, { visibility = ALWAYS, trackingMouseover = true })
        local button = W.cluster.Tracking.Button
        W.Hover(button)
        button:OpenMenu()
        UseMenu(W, check, button, function() return button:IsVisible() end)
    end)
    -- The drawer button's right-click menu: the map hides around it, or the button itself.
    for _, visibility in ipairs({ MOUSEOVER, ALWAYS }) do
        Scenario(client, "drawer button menu, visibility " .. visibility, function(check)
            local W = New(client, { visibility = visibility, drawerMouseover = visibility == ALWAYS })
            for _, name in ipairs({ "LibDBIcon10_Alpha", "LibDBIcon10_Beta" }) do W.Button(name, W.map, 31, 31) end
            assert(W.S.MinimapRescanButtons())
            local toggle = assert(DrawerToggle(W), "no drawer button")
            W.Hover(toggle)
            W.Click(toggle, "RightButton")
            UseMenu(W, check, toggle, function() return toggle:IsVisible() end)
        end)
    end
    Scenario(client, "addon compartment in the drawer of a mouseover map", function(check)
        local W = New(client, { visibility = MOUSEOVER, showCompartment = true })
        local compartment = W.G.AddonCompartmentFrame
        W.Button("LibDBIcon10_Alpha", W.map, 31, 31)
        W.Blizzard(function() compartment:Show() end)
        assert(W.S.MinimapRescanButtons())
        W.Hover(DrawerToggle(W))
        W.Click(DrawerToggle(W))
        W.Hover(compartment)
        W.OpenMenu(compartment)
        UseMenu(W, check, compartment, function() return compartment:IsVisible() end)
    end)
    Scenario(client, "menu of an addon button on the map", function(check)
        local W = New(client, { visibility = MOUSEOVER, collectButtons = false })
        local button = W.Button("LibDBIcon10_Alpha", W.map, 31, 31)
        W.Hover(button)
        W.OpenMenu(button)
        UseMenu(W, check, button, function() return button:IsVisible() end)
    end)

    Scenario(client, "submenu", function(check)
        local W = New(client, { visibility = MOUSEOVER })
        local button = W.cluster.Tracking.Button
        W.Hover(button)
        button:OpenMenu()
        W.Point(nil)
        -- A submenu closes while its root menu stays open.
        W.G.EventRegistry:TriggerEvent(CLOSED, {}, "Unspecified")
        W.Wait(1)
        UseMenu(W, check, button, function() return W.MM.host:IsShown() end)
    end)
    Scenario(client, "pointer back on the map", function(check)
        local W = New(client, { visibility = MOUSEOVER })
        local button, host = W.cluster.Tracking.Button, W.MM.host
        W.Hover(button)
        button:OpenMenu()
        W.Point(nil)
        W.Point(W.MM.catcher)
        W.CloseMenu()
        W.Wait(1)
        check(host:IsShown(), "the map hid under the pointer when its menu closed")
        W.Point(nil)
        check(not host:IsShown(), "the map stayed after the pointer left")
    end)
    Scenario(client, "menus of other windows", function(check)
        local W = New(client, { visibility = MOUSEOVER })
        local button, host = W.cluster.Tracking.Button, W.MM.host
        local other = W.New("Button", nil, W.UIParent)
        W.OpenMenu(other)
        W.Point(W.MM.catcher)
        W.Point(nil)
        check(W.MenuOwner() == other and not host:IsShown(), "a menu of another window kept the map open")
        check(not W.Listening(), "the map listens for a menu that is not its own")
        W.Hover(button)
        button:OpenMenu()
        W.Point(nil)
        W.OpenMenu(other)
        W.Wait(1)
        check(not host:IsShown() and not W.Listening(), "the next window's menu kept the map open")
    end)
    -- The protected map waits for the end of combat.
    Scenario(client, "combat", function(check)
        local W = New(client, { visibility = MOUSEOVER })
        local button, host = W.cluster.Tracking.Button, W.MM.host
        W.Hover(button)
        button:OpenMenu()
        W.Point(nil)
        W.SetCombat(true)
        W.CloseMenu()
        W.Wait(1)
        check(host:IsShown(), "the protected map hid in combat")
        W.SetCombat(false)
        W.Wait(1)
        check(not host:IsShown(), "the map stayed after combat although its menu had closed")
    end)
    Scenario(client, "module off", function(check)
        local W = New(client, { visibility = MOUSEOVER })
        local button = W.cluster.Tracking.Button
        W.Hover(button)
        button:OpenMenu()
        W.Point(nil)
        assert(W.S.Set("minimap", "enabled", false))
        check(not W.Listening(), "the stopped minimap still listens for closing menus")
        W.CloseMenu()
        W.Wait(1)
    end)
end

Scenario("Mainline", "specialization menu of a mouseover map", function(check)
    local W = New("Mainline", { visibility = MOUSEOVER })
    local G = W.G
    G.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function(index) return 70 + index, "Spec " .. index, nil, 100 + index end }
    G.GetNumSpecializations = function() return 3 end
    G.GetLootSpecialization = function() return 0 end
    assert(W.S.Set("minimap", "specButton", true))
    local button = W.MM.specialization.button
    W.Hover(button)
    W.Click(button)
    UseMenu(W, check, button, function() return button:IsVisible() end)
end)

if #failures > 0 then error("minimap menus on mouseover:\n" .. table.concat(failures, "\n"), 0) end
print("Minimap menus keep their mouseover map, buttons and drawer until they close, on Retail and Forever")
