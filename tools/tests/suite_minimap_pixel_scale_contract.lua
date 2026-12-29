-- A new UI scale or resolution moves the pixel grid: the minimap's border, rings and snapped sizes follow it without
-- a changed setting, after combat when it happens in a fight, and only when the physical pixel really changed.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")

for _, client in ipairs({ "Mainline", "Forever" }) do
    local screen = 1440
    local W = H.New(root, client)
    W.G.GetPhysicalScreenSize = function() return screen * 16 / 9, screen end
    W.UIParent.scale = .64
    H.Enable(W, { captured = true, size = 190, borderSize = 1, outerBorderSize = 2, shadowSize = 0 })
    W.Advance(1)
    local MM = W.MM
    local function check(value, message) if not value then error(client .. ": " .. message, 0) end end
    local function Physical(value) return value * MM.host:GetEffectiveScale() * screen / 768 end
    local function OnGrid()
        local size = Physical(MM.host.width)
        return H.Near(Physical(MM.edges[1].height), 1) and H.Near(Physical(MM.outerEdges[1].height), 2)
            and H.Near(size, math.floor(size + .5)) and MM.host.width == W.map.width
    end
    local function Announce()
        W.Event("UI_SCALE_CHANGED")
        W.Event("DISPLAY_SIZE_CHANGED")
        W.Advance(1)
    end
    check(OnGrid(), "the border is off the pixel grid at the start")
    W.UIParent.scale = 1
    Announce()
    check(OnGrid(), "a new UI scale left the border on the old pixel")
    screen = 1080
    Announce()
    check(OnGrid(), "a new resolution left the border on the old pixel")
    local masks = W.calls.mask
    Announce()
    check(W.calls.mask == masks, "an unchanged pixel laid the map out again")
    W.SetCombat(true)
    W.UIParent.scale = .8
    Announce()
    check(not OnGrid(), "the protected map changed in combat")
    W.SetCombat(false)
    W.Advance(1)
    check(OnGrid(), "a UI scale changed in combat was lost")
    assert(W.S.Set("minimap", "enabled", false))
    W.UIParent.scale = 1
    Announce()
end
print("The minimap's border and sizes follow the physical pixel on Retail and Forever")
