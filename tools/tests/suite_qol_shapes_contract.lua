local root = assert(arg[1], "repository root required")
-- STYLE > Shapes on Quality of Life surfaces: the shape helpers of
-- MSUF_Suite_QualityOfLife/Bootstrap.lua through the XP bar's shape step
-- (Experience/ExperienceBarShape.lua, run by its Layout). Square never reaches
-- a painter or the client; a family change shapes the bar, clips the panel and
-- swaps the square lines for a ring once; the same family again only repaints
-- the outline's colour (the lines clear again after the module's repaint);
-- Square again brings today's art back. Then the ring width, the card, icon
-- and replaced-fill paths of the same helpers. Real ShapeArt; the Skin's
-- clip and ring and the host's icon shapes are stubs that, like MapkoSkin.lua
-- and MSUF, act only on a new shape.
local calls = {}
local function Count(name) calls[name] = (calls[name] or 0) + 1 end
local function Calls()
    local list = {}
    for name in pairs(calls) do list[#list + 1] = name end
    table.sort(list)
    return table.concat(list, " ")
end

local function Widget()
    local w = { masks = {}, shown = true, alpha = 1 }
    function w:CreateTexture(_, layer, _, sublevel)
        Count("CreateTexture")
        local texture = Widget()
        texture.layer, texture.sublevel = layer, sublevel
        self.children = self.children or {}
        self.children[#self.children + 1] = texture
        return texture
    end
    function w:CreateMaskTexture() Count("CreateMaskTexture") return Widget() end
    function w:AddMaskTexture(mask) Count("AddMaskTexture") self.masks[mask] = true end
    function w:RemoveMaskTexture(mask) Count("RemoveMaskTexture") self.masks[mask] = nil end
    function w:SetTexture(path) Count("SetTexture") self.texture = path end
    function w:SetAlpha(value) Count("SetAlpha") self.alpha = value end
    function w:SetVertexColor(r, g, b, a) Count("SetVertexColor") self.color = { r, g, b, a } end
    function w:SetShown(value) Count("SetShown") self.shown = value end
    function w:Hide() Count("Hide") self.shown = false end
    function w:IsShown() return self.shown end
    function w:GetDrawLayer() return "BORDER", 2 end
    function w:GetWidth() return 200 end
    function w:SetPoint(_, relative) Count("SetPoint") self.anchor = relative end
    function w:SetScript(name, fn) Count("SetScript") self[name] = fn end
    for _, name in ipairs({ "SetAllPoints", "ClearAllPoints", "SetWidth" }) do
        w[name] = function() Count(name) end
    end
    return w
end
local frame
CreateFrame = function() Count("CreateFrame") frame = Widget() return frame end

local GEOMETRY = { rounded = { fill = "rounded" }, slanted = { fill = "slanted" } }
local family, clipRequests = "square", 0
local NS = { QoLCardPalette = {}, Finite = function(value) return type(value) == "number" end,
    RGB = function() return .2, .4, .6 end }
-- A family change is a new shape revision here.
NS.Shape = { Family = function() return family end, Size = function() return 2 end, Lean = function() return 1 end,
    Revision = function() return family end, IsExplicit = function() return false end }
local iconShapes = {}
NS.HostBridge = { HasBarShapeMedia = function() return true end, ApplyBarShapeSlice = function() Count("slice") end,
    FrameShapes = function() return { version = 2 } end,
    IconSkins = function() return { SHAPES = { "RECTANGLE", "ROUNDED" } } end,
    IconShapeArt = function(shape) return "ring:" .. shape end,
    ApplyIconShape = function(owner, shape) Count("ApplyIconShape") iconShapes[owner] = shape return shape end }
NS.AppearancePrimitives = { IsCombatLocked = function() return false end,
    Safety = { CanCreateRegions = function() return true end } }
NS.Skin = {
    GetWindowShape = function(name) return GEOMETRY[name] end,
    MaskOwnedWindow = function(_, state, geometry, ...)
        clipRequests = clipRequests + 1
        state = state or { regions = {}, mask = {} }
        if state.geometry == geometry then return state end
        state.geometry, state.active = geometry, geometry ~= nil
        for i = 1, select("#", ...) do
            local region = select(i, ...)
            if geometry then region:AddMaskTexture(state.mask) else region:RemoveMaskTexture(state.mask) end
        end
        return state
    end,
    ShapeOwnedTexture = function(texture, geometry, edge)
        Count("ShapeOwnedTexture")
        texture.shape, texture.edge = geometry, edge
    end,
}
local S = { RGB = function() return .2, .4, .6 end }
function S.CreateTexture(parent, name, layer, template, sublevel)
    return parent:CreateTexture(name, layer, template, sublevel)
end
NS.Suite = S
assert(loadfile(root .. "/MSUF_Suite/Core/ShapeArt.lua"))("MSUF_Suite", NS)
local previous, P = _G.MSUFSuite, {}
_G.MSUFSuite = NS
for _, file in ipairs({ "Bootstrap.lua", "Experience/ExperienceBarShape.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/" .. file))("MSUF_Suite_QualityOfLife", P)
end
_G.MSUFSuite = previous

local bar = Widget()
local xp = { bar = bar, fill = Widget(), background = Widget(), rested = Widget(), restedMarker = Widget(),
    host = Widget(), panel = Widget(), edges = { Widget(), Widget(), Widget(), Widget() },
    borderColor = "336699", config = { borderSize = 1 } }
local function Masked(region) return next(region.masks) ~= nil end
local function Layout(shape, framed)
    family, calls, clipRequests = shape, {}, 0
    P.ShapeExperienceBar(xp, framed)
end

-- Square, as every profile starts: nothing reaches a painter or the client.
Layout("square", true)
assert(next(calls) == nil and clipRequests == 0, "Square reached a painter: " .. Calls())

-- Rounded: the bar's textures take its masks, the panel its clip, a ring the lines' place.
Layout("rounded", true)
-- Rounded masks span the bar: no size observer.
assert(not calls.CreateFrame and calls.CreateMaskTexture == 2, "the bar did not take its masks once")
assert(Masked(xp.fill) and Masked(xp.background) and Masked(xp.rested) and Masked(xp.restedMarker),
    "a bar texture stayed square")
assert(Masked(xp.panel) and clipRequests == 1, "the panel was not clipped")
for _, edge in ipairs(xp.edges) do assert(edge.alpha == 0, "a square line still shows beside the ring") end
assert(calls.ShapeOwnedTexture == 1, "the ring was not shaped once")

-- The same family again after the module repainted its lines: they clear again, the outline takes its colour and
-- visibility, no shape call.
for _, edge in ipairs(xp.edges) do edge.alpha = 1 end
Layout("rounded", true)
for name in pairs(calls) do
    assert(name == "SetVertexColor" or name == "SetShown" or name == "SetAlpha",
        "an unchanged refresh made a shape call: " .. name)
end
for _, edge in ipairs(xp.edges) do assert(edge.alpha == 0, "a repainted line shows beside the ring") end

-- A thicker border takes the Skin's 2 px edge, a 1 px border its 1 px edge again.
local ring = xp.host.children[1]
assert(ring.edge == true, "a 1 px border took another edge")
xp.config.borderSize = 3
Layout("rounded", true)
assert(ring.edge == 2 and calls.ShapeOwnedTexture == 1, "a 3 px border kept the 1 px ring")
xp.config.borderSize = 1
Layout("rounded", true)
assert(ring.edge == true and calls.ShapeOwnedTexture == 1, "a 1 px border kept the 2 px ring")

-- Slanted: the masks take the new media, the ring its shape; the lines stay clear.
Layout("slanted", true)
-- The first one-sided slant adds the size observer its fill mask refits with.
assert(calls.SetTexture and not calls.CreateMaskTexture and calls.CreateFrame == 1, "the masks were rebuilt")
assert(calls.ShapeOwnedTexture == 1 and xp.edges[1].alpha == 0, "the ring or the lines changed wrongly")

-- Unframed, the bar's rim stands in for the lines and the ring hides.
Layout("slanted", false)
assert(calls.Hide == 1 and calls.SetShown == 1, "the ring did not give way to the bar's rim")

-- Square again: masks, clip and outline go, the lines come back.
Layout("square", true)
assert(not (Masked(xp.fill) or Masked(xp.background) or Masked(xp.rested) or Masked(xp.restedMarker)),
    "a bar texture kept its mask")
assert(not Masked(xp.panel), "the panel kept its clip")
for _, edge in ipairs(xp.edges) do assert(edge.alpha == 1, "a square line stayed clear") end
assert(calls.Hide and calls.Hide >= 1, "the rim stayed shown")
Layout("square", true)
assert(next(calls) == nil and clipRequests == 1, "a square refresh made a shape call: " .. Calls())

-- A fill the client replaced takes the masks again, the old one drops them, and a size change refits the new
-- one (a one-sided slant follows its fill); the same fill again costs nothing.
local strip, fillA, fillB, track = Widget(), Widget(), Widget(), Widget()
family = "slanted"
S.QoLShapeBar("combat", strip, fillA, track)
local observer = frame
S.QoLShapeBar("combat", strip, fillB, track)
assert(Masked(fillB) and Masked(track) and not Masked(fillA), "a replaced fill stayed square")
observer.OnSizeChanged(observer)
assert(NS.ShapeArt.BarFillMask(strip).anchor == fillB, "a size change refit the old fill")
calls = {}
S.QoLShapeBar("combat", strip, fillB, track)
assert(next(calls) == nil, "an unchanged fill was shaped again: " .. Calls())

-- A card: fill and stripe clipped, its frame lines swapped for a ring in its colour; false keeps it square.
local card = { host = Widget(), fill = Widget(), stripe = Widget(), lines = { Widget(), Widget(), Widget(), Widget() } }
calls = {}
S.QoLShapeCard(false, card.host, card.fill, card.stripe, card.lines, "336699", .9)
assert(next(calls) == nil, "a square card reached a painter: " .. Calls())
S.QoLShapeCard("combat", card.host, card.fill, card.stripe, card.lines, "336699", .9)
local cardRing = card.host.children[1]
assert(Masked(card.fill) and Masked(card.stripe) and cardRing.color[4] == .9 and cardRing.color[1] == .2,
    "the card was not clipped and ringed in its colour")
for _, line in ipairs(card.lines) do assert(line.alpha == 0, "a card line still shows beside the ring") end
S.QoLShapeCard(false, card.host, card.fill, card.stripe, card.lines, "336699", .9)
assert(not Masked(card.fill) and not cardRing.shown and card.lines[1].alpha == 1, "false did not bring the card back")

-- An icon: MSUF's shape once per change, its square frame swapped for the shape's ring; a shape the host
-- does not draw (Slanted here) and Square bring the square icon and frame back.
local owner, icon, frame = Widget(), Widget(), { Widget(), Widget(), Widget(), Widget() }
family, calls = "square", {}
assert(S.QoLShapeIcon("loot", owner, icon, nil, frame, 1, 0, 0) == nil and next(calls) == nil,
    "a square icon reached the host: " .. Calls())
family = "rounded"
local iconRing = S.QoLShapeIcon("loot", owner, icon, nil, frame, 1, 0, 0)
assert(iconShapes[owner] == "ROUNDED" and iconRing.texture == "ring:ROUNDED" and frame[1].alpha == 0,
    "the icon did not take its shape and ring")
calls = {}
S.QoLShapeIcon("loot", owner, icon, nil, frame, 1, 0, 0)
assert(not calls.ApplyIconShape and not calls.SetTexture, "an unchanged icon was shaped again")
family = "slanted"
assert(S.QoLShapeIcon("loot", owner, icon, nil, frame, 1, 0, 0) == nil and iconShapes[owner] == "RECTANGLE"
    and not iconRing.shown and frame[1].alpha == 1, "an undrawn shape kept the round icon")
print("qol shapes: square untouched, one shape per family change, cards, icons and replaced fills follow")
