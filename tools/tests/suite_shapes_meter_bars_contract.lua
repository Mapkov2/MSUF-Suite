-- STYLE > Shapes on the damage meter (target "damageMeter") and the data bars
-- ("dataTexts"): square draws today's art with no shape call; a family change
-- repaints the meter's window, border, header strip, rows, icons, timer and
-- the bar gloss once, a redraw or a new generation with the same shape makes none, the
-- module's own Shape wins over the global one, and square takes every shape
-- off again. The Skin's painters and ShapeArt are counting stand-ins here;
-- their own contracts cover the client calls behind them.
local root = assert(arg[1])
local load, private = loadfile
loadfile = function(path)
    local chunk = assert(load(path))
    return function(addon, namespace)
        if path:find("MSUF_Suite_DamageMeter/Data.lua", 1, true) then private = namespace end
        return chunk(addon, namespace)
    end
end
assert(load(root .. "/tools/tests/suite_damage_meter_contract.lua"))()
loadfile = load
local S, M = private.Suite, private.DamageMeter.M
M:Disable()
M.active = false
assert(load(root .. "/MSUF_Suite_DamageMeter/Preview.lua"))("MSUF_Suite_DamageMeter", private)

local NS = MSUFSuite
local Skin, Art, Bridge, Shape = NS.Skin, NS.ShapeArt, NS.HostBridge, NS.Shape
local calls = 0
local geometries, materials, rims = {}, {}, {}
local function Geometry(key)
    geometries[key] = geometries[key] or { key = key }
    return geometries[key]
end
Skin.ApplySuiteShapes = function() end
Skin.GetWindowShape = function(family, size, lean, most)
    if family == "rounded" or family == "slanted" then
        return Geometry("window " .. family .. size .. lean .. (most and ("@" .. most) or ""))
    end
end
Skin.GetOwnedControlGeometry = function(height, family, lean)
    return Geometry("control " .. height .. family .. lean)
end
Skin.MaskOwnedWindow = function(_, state, geometry, ...)
    calls = calls + 1
    state = state or {}
    state.active, state.geometry, state.regions = geometry ~= nil, geometry, { ... }
    return state
end
Skin.ShapeOwnedTexture = function(texture, geometry)
    calls = calls + 1
    texture.shapeGeometry = geometry
end
Skin.PaintRoundedWindowOutline = function(frame, art, ...)
    calls = calls + 1
    art = art or frame:CreateTexture()
    art.outlineShape = select(10, ...)
    art:Show()
    return art
end
Art.BarMaterial = function(family, size, lean, followFill)
    if family == "rounded" then assert(followFill, "meter did not request moving corners") end
    if family == "rounded" or family == "slanted" then return Geometry("bar " .. family .. size) end
end
Art.IconShape = function(family) return family ~= "square" and "ICON " .. family or nil end
-- The real ShapeBar returns after one compare for the same material.
Art.ShapeBar = function(bar, material, ...)
    if materials[bar] == material then return end
    calls = calls + 1
    materials[bar], bar.shapeParts = material, { ... }
end
Art.BarRim = function(bar)
    if not materials[bar] then return nil end
    rims[bar] = rims[bar] or bar:CreateTexture()
    return rims[bar]
end
Bridge.ApplyIconShape = function(owner, shape)
    calls = calls + 1
    owner.drawnIconShape = shape
end

local c, shapes = S.Config("damageMeter"), S.Config("shapes")
c.headerVisible, c.headerOutside, c.iconSkin, c.iconStyle = true, false, "CUSTOM", 2
c.w1Width, c.w1Height, c.w1Type, c.w1Session = 300, 170, 1, 1
c.combatTime, c.timer, c.timerAnchor, c.timerBorderSize = true, true, 1, 1
c.borderStyle, c.borderSize, c.rowBorderMode, c.rowBorderStyle, c.rowBorderSize = 1, 1, 2, 1, 1
local stage = CreateFrame("Frame", nil, UIParent)
local function Draw() return S.DamageMeterDrawMenuPreview(stage, 1) end
local function Family(family, own)
    shapes.family, c.uiShape = family, own or 1
    Shape.Pass()
end
local function Quiet(message)
    local before = calls
    Draw()
    assert(calls == before, message .. " made " .. (calls - before) .. " shape calls")
end

Family(1)
local win = Draw()
local row = win.rows[1]
local iconHost = row.iconHost or row
assert(calls == 0 and not win.shape and not win.outlined and not materials[row.bar] and not iconHost.drawnIconShape,
    "square drew a shape")
assert(win.sampleTimer and not win.sampleTimer.shape and not win.sampleTimer.ring, "a square timer allocated its ring")
Quiet("a square redraw")

Family(2)
Draw()
local window, bar = Geometry("window rounded31"), Geometry("bar rounded3")
assert(win.shape == window and win.bodyMask.active and win.bodyMask.regions[1] == win.bg
    and win.bodyMask.regions[2] == win.headerBg, "the rounded window body or inside header lost its mask")
assert(win.outline.outlineShape == window and win.outline:IsShown() and not win.edges[1]:IsShown(),
    "the window border did not become an outline of its shape")
assert(materials[row.bar] == bar and row.bar.shapeParts[1] == row.bar:GetStatusBarTexture()
    and row.bar.shapeParts[2] == row.track, "a row bar or its track did not take the bar shape")
assert(row.rimBorder and rims[row.bar]:IsShown() and not (row.fillBorder and row.fillBorder:IsShown()),
    "a shaped row did not draw its border with the rim")
assert(iconHost.drawnIconShape == "ICON rounded", "a row icon did not take the icon shape")
local timer = win.sampleTimer
assert(timer.shape == Geometry("control " .. (c.timerSize + 8) .. "rounded1") and timer.background.shapeGeometry
    == timer.shape and timer.ring:IsShown() and not timer.edges[1]:IsShown(), "the timer did not become a pill")
assert(win.outline.allPoints == win.borderBox, "rounded border covers the content instead of the outer box")
Quiet("an unchanged rounded redraw")
Shape.Pass()
Quiet("a new generation with the same shape")

c.headerOutside = true
Draw()
assert(win.headerShape == Geometry("control " .. c.headerHeight .. "rounded1") and win.headerMask.active
    and win.bodyMask.regions[2] == nil, "a header above the window did not take the control shape")
Quiet("an unchanged outside header")
c.headerOutside = false

Family(1, 4)
Draw()
assert(win.shape == Geometry("window slanted31") and iconHost.drawnIconShape == "ICON slanted",
    "the meter's own Shape lost to the global square")

Family(1)
Draw()
assert(not win.shape and not win.bodyMask.active and not win.outlined and not win.outline:IsShown()
    and win.edges[1]:IsShown(), "square left the window shaped")
assert(materials[row.bar] == nil and not row.rimBorder and row.fillBorder:IsShown()
    and iconHost.drawnIconShape == NS.IconShapeIds[1], "square left a row shaped")
assert(not timer.shape and timer.background.shapeGeometry == nil and not timer.ring:IsShown()
    and timer.edges[1]:IsShown(), "square left the timer shaped")
Quiet("an unchanged square redraw")

local trial = {}
for key, value in pairs(c) do trial[key] = value end
for choice, family in ipairs({ "square", "square", "rounded", "slanted" }) do
    trial.uiShape = choice
    S.DamageMeterDrawMenuPreview(stage, 1, false, nil, trial, "uiShape")
    assert(win.menuStyle.shapeFamily == family and Shape.Family("damageMeter") == "square")
    if choice > 2 then
        assert(win.shape == Geometry("window " .. family .. "31") and materials[row.bar] == Geometry("bar " .. family .. "3"))
        assert(timer.shape == Geometry("control " .. (c.timerSize + 8) .. family .. "1"))
    end
end
Draw()
assert(not timer.shape and not win.shape and not materials[row.bar], "cancel kept a sample shape")

-- The bar gloss (GlossMaterial.Bar) lies over the fill: a shaped row clips it with the fill's mask.
NS.HostBridge.GlossTexture = function() return "Interface\\Gloss" end
assert(load(root .. "/MSUF_Suite/Core/GlossMaterial.lua"))("MSUF_Suite", NS)
local Region, fillMasks = getmetatable(stage).__index, {}
Region.AddMaskTexture = function(self, mask) self.masks = self.masks or {}; self.masks[mask] = true end
Region.RemoveMaskTexture = function(self, mask) self.masks[mask] = nil end
Art.BarFillMask = function(shaped)
    if not materials[shaped] then return nil end
    fillMasks[shaped] = fillMasks[shaped] or {}
    return fillMasks[shaped]
end
c.glossEnabled, c.glossStrength = true, 60
Family(2)
Draw()
local upper, lower = NS.GlossMaterial.BarRegions(row.bar)
assert(upper and upper.masks and upper.masks[fillMasks[row.bar]] and lower.masks[fillMasks[row.bar]],
    "the gloss stayed square over a shaped bar")
Quiet("an unchanged glossy redraw")
Family(1)
Draw()
assert(not next(upper.masks) and not next(lower.masks), "a square bar left its gloss clipped")
c.glossEnabled = false
c.hoverTooltip = true
Family(2)
S.DamageMeterDrawMenuPreview(stage, 1, false, "hover")
local tip = assert(win.sampleTip)
assert(tip.bodyMask and tip.bodyMask.geometry == window and tip.bodyMask.regions[1] == tip.bg,
    "rounded hover background missing")
Family(1)
S.DamageMeterDrawMenuPreview(stage, 1, false, "hover")
assert(not tip.bodyMask.active, "square hover retained rounding")

-- Data bars: the strip's corners fit its thickness; a repeat paints nothing.
Family(2)
local strip, owner = {}, CreateFrame("Frame", nil, UIParent)
local fill, block = owner:CreateTexture(), CreateFrame("Frame", nil, owner)
local style = { borderEnabled = true, borderColor = "ffffff", borderSize = 1 }
assert(NS.ShapeDataTextStrip(strip, owner, 20, style, fill) and strip.barShape == Geometry("window rounded31@10")
    and strip.shapeMask.regions[1] == fill and strip.shapeOutline.outlineShape == strip.barShape,
    "a 20 px data bar did not take the corners that fit it with an outline")
NS.ShapeDataTextBlock(block, strip.barShape, block:CreateTexture())
local before = calls
NS.ShapeDataTextStrip(strip, owner, 20, style, fill)
NS.ShapeDataTextBlock(block, strip.barShape, block.shapeMask.regions[1])
assert(calls == before, "an unchanged data bar repainted its shape")
Family(1)
assert(not NS.ShapeDataTextStrip(strip, owner, 20, style, fill) and not strip.shapeMask.active
    and not strip.shapeOutline:IsShown(), "a square data bar kept its shape")
print("suite_shapes_meter_bars_contract: ok")
