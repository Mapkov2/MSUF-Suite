-- Bags beyond Square (STYLE > Shapes target "bags", lead decision D-W1): a
-- family masks the window and gives its contour, shapes the tabs and buttons
-- once and the item slots with their cooldown swipe; a refresh with the same
-- shape resolves no control shape again. Like everything keeps the Skin's
-- Round all windows (contour nil: the skinned windows'), an own Square wins
-- over it. The Skin's painters and the host's icon shapes count here; their
-- own contracts cover the client calls behind them.
local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local W = H.New(root, { client = arg[2] == "Forever" and "Forever" or "Mainline" })
W.sizes[0] = 4
for i = 1, 4 do W.Put(0, i, 100 + i, 1) end
W.Apply()
W.OpenBags()
W.Settle()
local NS, skin = W.NS, W.NS.Skin
local calls, controls = 0, 0
local geometries = {}
local function Geometry(key)
    geometries[key] = geometries[key] or { key = key }
    return geometries[key]
end
local state = { family = "square", explicit = false, roundAll = false, revision = 0 }
NS.Shape.Family = function() return state.family end
NS.Shape.Revision = function() return state.revision end
NS.Shape.IsExplicit = function() return state.explicit end
NS.Shape.RoundsAllWindows = function() return state.roundAll end
skin.GetWindowShape = function(family)
    if family == "rounded" or family == "slanted" then return Geometry("window " .. family) end
end
skin.GetRoundedWindowGeometry = function() return state.roundAll and Geometry("round all") or nil end
skin.GetOwnedControlGeometry = function(height, family)
    controls = controls + 1
    return Geometry("control " .. height .. family)
end
skin.MaskOwnedWindow = function(_, mask, geometry)
    calls = calls + 1
    mask = mask or {}
    mask.active, mask.geometry = geometry ~= nil, geometry
    return mask
end
skin.ShapeOwnedTexture = function(texture, geometry)
    calls = calls + 1
    texture.shapeGeometry = geometry
end
skin.PaintRoundedWindowShadow = function() calls = calls + 1 end
skin.PaintRoundedWindowOutline = function(frame, art)
    calls = calls + 1
    art = art or W.NewWidget("Frame", nil, frame)
    art:Show()
    return art
end
skin.PaintPanelFill = function(_, shape) calls = calls + 1; return shape and true or nil end
local contours = {}
skin.SetOwnedWindowContour = function(frame, inset, shape) contours[frame] = { inset = inset, shape = shape } end
NS.HostBridge.HasBarShapeMedia = function() return false end
NS.HostBridge.IconSkins = function() return { SHAPES = { "RECTANGLE", "ROUNDED", "SLANTED", "SLANTED_MIRROR" } } end
NS.HostBridge.ApplyIconShape = function(owner, shape, _, cooldowns)
    calls = calls + 1
    owner.drawnShape, owner.drawnCooldowns = shape, cooldowns
end
local slot = assert(next(W.M.overlays), "the bags styled no item slot")
slot.Cooldown = W.NewWidget("Cooldown", nil, slot)
local function Shapes(family, explicit, roundAll)
    state.family, state.explicit, state.roundAll, state.revision = family, explicit, roundAll, state.revision + 1
    W.Apply()
    W.Settle()
end
local function Quiet(message)
    local before, resolved = calls, controls
    W.Apply()
    W.Settle()
    assert(calls == before and controls == resolved, message .. " painted or resolved a shape again")
end
local style = W.M.windows[W.CF]
-- A shaped shadow gives its slice back when the window turns square (the harness widgets have no slices).
getmetatable(style.shell).__index.ClearTextureSlice = function() end

Quiet("a square refresh")
assert(not style.roundedMask and slot.drawnShape == nil, "square shaped the bags")

Shapes("rounded", false, false)
local window = Geometry("window rounded")
assert(style.roundedMask.active and style.roundedMask.geometry == window and style.rounded,
    "a rounded family did not mask the bag window")
assert(contours[W.CF] and contours[W.CF].shape == window, "the window contour did not take its shape")
local shaped = 0
for button in pairs(W.P.BagAppearance.buttons) do
    if button.surface.shapeGeometry and button.surface.shapeGeometry.key:find("rounded", 1, true) then
        shaped = shaped + 1
    end
end
assert(shaped > 0, "no bag button took the control shape")
assert(slot.drawnShape == "ROUNDED" and slot.drawnCooldowns and slot.drawnCooldowns[1] == slot.Cooldown,
    "an item slot did not shape its icon and cooldown swipe")
Quiet("an unchanged rounded refresh")

Shapes("square", false, true)
assert(style.roundedMask.active and style.roundedMask.geometry == Geometry("round all")
    and contours[W.CF].shape == nil, "Like everything lost the Skin's Round all windows")
assert(slot.drawnShape == NS.IconShapeIds[1], "Round all windows shaped the item slots")
Quiet("an unchanged Round all windows refresh")

state.explicit = true
Shapes("square", true, true)
assert(not style.roundedMask.active and not style.rounded, "an own Square lost to Round all windows")
print("suite_bags_shapes_contract: ok")
