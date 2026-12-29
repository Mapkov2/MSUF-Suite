-- Addon buttons that stay on the minimap (the drawer off, or a kept button). LibDBIcon places an icon from the map's
-- size and GetMinimapShape only when it lays it out, so the Suite has to ask again after every change of the map.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local SQUARE, WIDE = 1, 3
local failures = {}

-- LibDBIcon-1.0's updatePosition; it has no hook on the map's size.
local function Library(W, positions)
    local lib, shapes = {}, { SQUARE = true }
    local function Update(button, position)
        local angle, map = math.rad(position), W.map
        local x, y = math.cos(angle), math.sin(angle)
        local w, h = map:GetWidth() / 2 + 5, map:GetHeight() / 2 + 5
        if shapes[W.G.GetMinimapShape and W.G.GetMinimapShape() or "ROUND"] then
            x = math.max(-w, math.min(x * (math.sqrt(2 * w ^ 2) - 10), w))
            y = math.max(-h, math.min(y * (math.sqrt(2 * h ^ 2) - 10), h))
        else
            x, y = x * w, y * h
        end
        button:SetPoint("CENTER", map, "CENTER", x, y)
    end
    function lib:GetButtonList()
        local names = {}
        for name in pairs(positions) do names[#names + 1] = name end
        return names
    end
    function lib:Refresh(name) Update(W.G["LibDBIcon10_" .. name], positions[name]) end
    function lib.RegisterCallback() end
    function lib.UnregisterCallback() end
    W.G.LibStub = { GetLibrary = function(_, name) if name == "LibDBIcon-1.0" then return lib end end }
    return lib
end

-- An icon as LibDBIcon creates it.
local function Icon(W, lib, name)
    local icon = W.Button("LibDBIcon10_" .. name, W.map, 31, 31)
    icon.strata, icon.fixedStrata, icon.level, icon.fixedLevel, icon.points = "MEDIUM", true, 8, true, {}
    for _, script in ipairs({ "OnEnter", "OnLeave" }) do icon:SetScript(script, function() end) end
    lib:Refresh(name)
end
-- positions: icon name -> angle on the map. The icons exist before the Suite starts, around Blizzard's map.
local function New(client, values, positions)
    local W = H.New(root, client)
    W.editModeReady = true
    local lib = Library(W, positions)
    for name in pairs(positions) do Icon(W, lib, name) end
    values.captured = true
    H.Enable(W, values)
    W.Advance(1)
    return W, lib
end
local function Hover(W, over)
    W.MM.catcher.mouseOver = over
    W.Fire(W.MM.catcher, over and "OnEnter" or "OnLeave")
    W.Advance(1)
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    for name, place in pairs({ ["drawer off"] = { collectButtons = false }, ["kept button"] = { drawerKeep = "LibDBIcon10_Right" } }) do
        local function check(value, message)
            if not value then failures[#failures + 1] = client .. ", " .. name .. ": " .. message end
        end
        local values = { size = 300, shape = SQUARE, hoverResize = true, hoverWidth = 420, hoverHeight = 420 }
        for key, value in pairs(place) do values[key] = value end
        local W = New(client, values, { Right = 0 })
        local icon = W.G.LibDBIcon10_Right
        local function AtEdge(size)
            local _, relative, _, x, y = icon:GetPoint(1)
            return W.map:GetWidth() == size and relative == W.map and H.Near(x, size / 2 + 5) and y == 0
        end
        check(AtEdge(300), "the icon sits on Blizzard's map edge after the login")
        Hover(W, true)
        check(AtEdge(420), "the icon stayed behind when the map grew on mouseover")
        Hover(W, false)
        check(AtEdge(300), "the icon stayed outside when the map shrank again")
        assert(W.S.Set("minimap", "size", 320))
        check(AtEdge(320), "the icon ignored the new map size")
        assert(W.S.Set("minimap", "enabled", false))
        W.Advance(1)
        check(AtEdge(198), "the icon kept the Suite's map edge after the module stopped")
    end
end

-- A wide map, and any map while it shows a rectangular mouseover size, is a square canvas inside a clipping frame. The
-- buttons on it have to stand on the edge of what is visible, outside that frame, wherever their owner turns them.
for _, client in ipairs({ "Mainline", "Forever" }) do
    for name, place in pairs({ ["drawer off"] = { collectButtons = false },
        ["kept buttons"] = { drawerKeep = "LibDBIcon10_Default\nLibDBIcon10_Top\nLibDBIcon10_Left\nOwnButton\nLibDBIcon10_Late" } }) do
        local function check(value, message)
            if not value then failures[#failures + 1] = client .. ", wide map, " .. name .. ": " .. message end
        end
        local positions = { Default = 225, Top = 90, Left = 180 }
        local values = { size = 190, shape = WIDE, hoverResize = true, hoverWidth = 200, hoverHeight = 300, visibility = 4 }
        for key, value in pairs(place) do values[key] = value end
        local W, lib = New(client, values, positions)
        local G, MM, map = W.G, W.MM, W.map
        -- The centre of a button against the visible rectangle, in its halves: 1 is its edge.
        local function At(button)
            local parent = button
            while parent do
                parent = parent:GetParent()
                if parent and parent:DoesClipChildren() then return nil end
            end
            local point, relative, relativePoint, x, y = button:GetPoint(1)
            assert(button:GetNumPoints() == 1 and point == "CENTER" and relativePoint == "CENTER" and relative == MM.host)
            return x * button:GetScale() / MM.host.width * 2, y * button:GetScale() / MM.host.height * 2
        end
        local function OnEdge(button, side, message)
            local x, y = At(button)
            if not x then return check(false, message .. ": cut off by the map's clipping frame") end
            local far = math.max(math.abs(x), math.abs(y))
            check(far > .95 and far < 1.1 and side(x, y) and button.level > map.level, message .. ": not on the visible edge")
        end
        local function Bottom(x, y) return y < -.95 and x < -.95 end
        local function Top(x, y) return y > 1 and math.abs(x) < .01 end
        local function Left(x, y) return x < -1 and math.abs(y) < .01 end
        local function All(message)
            OnEdge(G.LibDBIcon10_Default, Bottom, message .. ", LibDBIcon's default place")
            OnEdge(G.LibDBIcon10_Top, Top, message .. ", top")
            OnEdge(G.LibDBIcon10_Left, Left, message .. ", left")
        end
        All("login")
        -- Its owner turns an icon around the map (a drag, or its options); the drag anchors to the map each time.
        positions.Top = 180
        lib:Refresh("Top")
        W.Step()
        OnEdge(G.LibDBIcon10_Top, Left, "icon turned to the left")
        positions.Top = 90
        lib:Refresh("Top")
        W.Step()
        -- An addon's own button, anchored by its corner in its own scale, and a late icon.
        local own = W.Button("OwnButton", map, 40, 40)
        own.points = {}
        own:SetScale(.5)
        own:SetPoint("TOPLEFT", map, "TOPLEFT", 170, 30)
        positions.Late = 270
        Icon(W, lib, "Late")
        W.Event("ADDON_LOADED", "Late")
        W.Advance(1)
        OnEdge(own, Top, "an addon's own button")
        OnEdge(G.LibDBIcon10_Late, function(x, y) return y < -1 and math.abs(x) < .01 end, "late icon")
        own:SetPoint("TOPLEFT", map, "TOPLEFT", -30, -170)
        W.Step()
        OnEdge(own, Left, "an addon's own button after its drag")
        -- The mouseover size is a standing rectangle; an icon that reaches past it keeps the map open under the pointer.
        Hover(W, true)
        check(MM.host.width == 200 and MM.host.height == 300, "the mouseover size does not show")
        All("mouseover size")
        local top = G.LibDBIcon10_Top
        MM.catcher.mouseOver, top.mouseOver = false, true
        W.Fire(top, "OnEnter")
        W.Fire(MM.catcher, "OnLeave")
        W.Advance(1)
        check(MM.host:IsShown(), "the map hid under the pointer on its own icon")
        top.mouseOver = false
        W.Fire(top, "OnLeave")
        W.Advance(1)
        check(not MM.host:IsShown() and MM.host.height < 190, "the map stayed after the pointer left its icon")
        -- A square map does not clip: every button is back on it, where its owner put it.
        assert(W.S.SetMany("minimap", { shape = SQUARE, hoverResize = false }))
        for _, icon in ipairs({ top, G.LibDBIcon10_Default, G.LibDBIcon10_Late }) do
            local _, relative = icon:GetPoint(1)
            check(icon:GetParent() == map and relative == map and icon.level == 8 and icon.strata == "MEDIUM",
                icon.name .. " did not return to the square map")
        end
        local _, relative, _, x, y = own:GetPoint(1)
        check(own:GetParent() == map and own:GetNumPoints() == 1 and relative == map and x == -30 and y == -170,
            "an addon's own button did not return to its owner's last place")
        assert(W.S.Set("minimap", "shape", WIDE))
        All("wide again")
        -- The drawer takes them from there; a stopped module leaves nothing behind on its own frames.
        assert(W.S.SetMany("minimap", { collectButtons = true, drawerKeep = "LibDBIcon10_Top" }))
        W.Step()
        check(G.LibDBIcon10_Default:GetParent() == MM.panel, "the drawer did not collect a button of a wide map")
        OnEdge(top, Top, "the button that is still kept")
        assert(W.S.Set("minimap", "enabled", false))
        W.Advance(1)
        for _, icon in ipairs({ top, G.LibDBIcon10_Default, own }) do
            check(icon:GetParent() == map, icon.name .. " stayed on the Suite's frames after the module stopped")
        end
        check(H.Near(select(5, top:GetPoint(1)), 198 / 2 + 5), "the icon is not back on Blizzard's map edge")
    end
end

if #failures > 0 then error("addon buttons on the minimap:\n" .. table.concat(failures, "\n"), 0) end
print("Addon buttons on the minimap follow its size and visible edge on Retail and Forever")
