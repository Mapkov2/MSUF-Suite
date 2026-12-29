-- Chat beyond Square (STYLE > Shapes target "chat"): a family masks the
-- window box and shapes the tabs and the input line once, a repeat paints no
-- shape again. A chat with the Skin round panel (panelRound, a legacy key)
-- keeps today's look while it is Like everything, even under a rounded global
-- family: the panel draws the window, the controls and the sidebar stay
-- square. An own Shape shapes them all. The Skin's painters count here; their
-- own contracts cover the client calls behind them.
local root = assert(arg[1])
local Methods = {}
local function Object(kind, parent)
    return setmetatable({ kind = kind, parent = parent, shown = true }, { __index = Methods })
end
function Methods.SetTexture() end
function Methods.SetColorTexture(self, ...) self.color = { ... } end
function Methods.SetVertexColor(self, ...) self.vertex = { ... } end
function Methods.SetShown(self, shown) self.shown = shown == true end
function Methods.Show(self) self.shown = true end
function Methods.Hide(self) self.shown = false end
function Methods.IsShown(self) return self.shown end
function Methods.GetParent(self) return self.parent end
function Methods.GetHeight() return 22 end
function Methods.SetAllPoints() end
function Methods.ClearAllPoints() end
function Methods.SetPoint() end

local calls, state = 0, { family = "rounded", explicit = false, own = nil }
local geometries = {}
local function Geometry(key)
    geometries[key] = geometries[key] or { key = key }
    return geometries[key]
end
local S = {
    CreateTexture = function(owner) return Object("Texture", owner) end,
    CreateFrame = function(_, _, parent) return Object("Frame", parent) end,
    RGB = function() return 1, 1, 1 end,
    Finite = function(value) return type(value) == "number" and value == value end,
}
local NS = {
    Shape = {
        Family = function(_, trial)
            if trial then return ({ state.family, "square", "rounded", "slanted" })[trial] end
            return state.own or state.family
        end,
        Strength = function(family) return family == "slanted" and 4 or 2 end,
        Size = function() return 2 end, Lean = function() return 1 end,
        IsExplicit = function() return state.own ~= nil end,
    },
    Skin = {
        GetWindowShape = function(family, size, _, most)
            if family ~= "square" then return Geometry("window " .. family .. (most or size)) end
        end,
        GetOwnedControlGeometry = function(height, family) return Geometry("control " .. height .. family) end,
        ShapeOwnedTexture = function(texture, geometry)
            calls = calls + 1
            texture.shapeGeometry = geometry
        end,
        -- The Skin's mask makes no client call for the geometry it already has (or none again).
        MaskOwnedWindow = function(_, mask, geometry)
            if (mask and mask.geometry) ~= geometry then calls = calls + 1 end
            mask = mask or {}
            mask.active, mask.geometry = geometry ~= nil, geometry
            return mask
        end,
        PaintRoundedWindowOutline = function(frame, art)
            calls = calls + 1
            return art or Object("Frame", frame)
        end,
    },
}
local P = { NS = NS, Suite = S }
for _, file in ipairs({ "Shared", "Appearance" }) do
    assert(loadfile(root .. "/MSUF_Suite_Chat/" .. file .. ".lua"))("MSUF_Suite_Chat", P)
end
local C = P.Chat
C.ApplyEdge = function() end

local c = { tabIndividualPanels = true, tabPanel = true, panelAlpha = 80, tabHeight = 24, tabBorderSize = 1,
    borderAlpha = 100, borderSize = 1, borderColor = "ffffff", panelColor = "000000", inputPanel = true,
    inputAlpha = 80, inputHeight = 22, inputColor = "000000", padding = 4, panelRound = false }
local owner, frame = { config = c }, Object("Frame")
local function Textures(count, parent)
    local list = {}
    for i = 1, count do list[i] = Object("Texture", parent) end
    return list
end
local visual = { tabFill = Object("Texture", frame), tabEdges = Textures(4, frame), input = Object("Texture", frame),
    inputEdges = Textures(4, frame), panel = Object("Texture", frame), headerRule = Object("Texture", frame) }
local function Paint()
    local window = C.ShapeWindow(owner, visual, frame, 0)
    C.PaintTabFill(visual, c, true)
    C.PaintInput(visual, frame, c)
    return window
end

local window = Paint()
assert(window == Geometry("window rounded2") and visual.shapeMask.active and visual.shapeMask.geometry == window,
    "a rounded chat did not mask its window box")
assert(visual.tabFill.shapeGeometry == Geometry("control 24rounded") and visual.tabEdges.ring
    and visual.input.shapeGeometry == Geometry("control 22rounded"),
    "the tabs or the input line lost the control shape")
local before = calls
Paint()
assert(calls == before, "an unchanged rounded chat painted a shape again")

c.uiShape = 4
assert(Paint() == Geometry("window slanted4") and state.family == "rounded", "chat used the saved family strength")
c.uiShape = 2
assert(Paint() == nil and not visual.shapeMask.active, "a second hover kept the first mask")
c.uiShape = nil
assert(Paint() == window, "chat shape was not restored")
-- The Skin's round panel is a plain fill without a border; where it cannot be drawn the option takes no shape away.
c.panelRound = true
for _, blocked in ipairs({ { borderSize = 1 }, { panelGradient = true }, { panelTexture = "Smooth" } }) do
    c.borderSize, c.panelGradient, c.panelTexture = blocked.borderSize or 0, blocked.panelGradient, blocked.panelTexture
    assert(Paint() == window and visual.shapeMask.active and visual.tabFill.shapeGeometry == Geometry("control 24rounded")
        and visual.input.shapeGeometry == Geometry("control 22rounded") and C.PanelShape(8, c) == Geometry("window rounded8"),
        "a round panel that cannot be drawn made a rounded chat square")
end
c.borderSize, c.panelGradient, c.panelTexture = 0, nil, nil
assert(Paint() == nil and not visual.shapeMask.active, "the Skin round panel lost the window to the Shapes mask")
assert(visual.tabFill.shapeGeometry == nil and visual.input.shapeGeometry == nil and C.PanelShape(8, c) == nil,
    "a round panel chat that is Like everything lost today's square controls or sidebar")

state.own = "rounded"
assert(Paint() == nil, "an own Shape took the window from the Skin round panel")
assert(visual.tabFill.shapeGeometry == Geometry("control 24rounded") and visual.input.shapeGeometry
    == Geometry("control 22rounded") and C.PanelShape(8, c) == Geometry("window rounded8"),
    "an own Rounded did not shape the round panel chat's controls and sidebar")

state.family, state.own, c.panelRound, c.borderSize = "square", nil, false, 1
Paint()
assert(visual.tabFill.shapeGeometry == nil and visual.input.shapeGeometry == nil and visual.tabEdges[1].shown ~= false,
    "square kept a chat control shaped")
before = calls
Paint()
assert(calls == before, "an unchanged square chat painted a shape")

-- Input shape overrides the input line independently of the chat window (1 Follow chat, 2 Square, 3 Rounded, 4 Slanted).
state.family, state.own, c.panelRound = "rounded", nil, false
c.inputShape = 2
window = Paint()
assert(window == Geometry("window rounded2") and visual.tabFill.shapeGeometry == Geometry("control 24rounded")
    and visual.input.shapeGeometry == nil and visual.inputEdges[1].shown and not visual.inputEdges.ring.shown,
    "Square inputShape did not keep the input square while the chat window stayed rounded")
before = calls
Paint()
assert(calls == before, "an unchanged square inputShape painted a shape again")

c.inputShape = 4
window = Paint()
assert(window == Geometry("window rounded2") and visual.input.shapeGeometry == Geometry("control 22slanted")
    and visual.inputEdges.ring.shown and not visual.inputEdges[1].shown,
    "Slanted inputShape did not slant the input independently of a rounded chat window")
before = calls
Paint()
assert(calls == before, "an unchanged slanted inputShape painted a shape again")

state.family, c.inputShape = "square", 3
window = Paint()
assert(window == nil and visual.tabFill.shapeGeometry == nil
    and visual.input.shapeGeometry == Geometry("control 22rounded") and visual.inputEdges.ring.shown,
    "Rounded inputShape did not round the input independently of a square chat window")

c.inputShape = 1
Paint()
assert(visual.input.shapeGeometry == nil and visual.inputEdges[1].shown and not visual.inputEdges.ring.shown,
    "Follow chat did not return the input line to the chat window's shape")
print("suite_chat_shapes_contract: ok")
