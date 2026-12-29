-- Addon buttons that stay on the minimap (the drawer off, or a kept button). LibDBIcon places an icon from the map's
-- size and GetMinimapShape only when it lays it out, so the Suite has to ask again after every change of the map.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local SQUARE = 1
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

-- positions: icon name -> angle on the map. The icons exist before the Suite starts, around Blizzard's map.
local function New(client, values, positions)
    local W = H.New(root, client)
    W.editModeReady = true
    local lib = Library(W, positions)
    for name in pairs(positions) do
        local icon = W.Button("LibDBIcon10_" .. name, W.map, 31, 31)
        icon.strata, icon.fixedStrata, icon.level, icon.fixedLevel, icon.points = "MEDIUM", true, 8, true, {}
        lib:Refresh(name)
    end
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

if #failures > 0 then error("addon buttons on the minimap:\n" .. table.concat(failures, "\n"), 0) end
print("Addon buttons on the minimap follow its size on Retail and Forever")
