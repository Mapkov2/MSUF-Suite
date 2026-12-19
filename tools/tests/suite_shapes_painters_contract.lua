-- Shapes painters: the Skin's Geometry resolves the Suite's slanted windows
-- and controls for both leans from finite assets and keeps its token cache;
-- square is today's table; a Skin control shape changed from the look's wins,
-- the look's own follows the Suite's. ShapeArt shapes
-- a bar once with the real Safety: the same material again makes no client
-- call, the fill mask refits only on a width change, square removes the masks,
-- and a bar combat refused takes its latest shape through the real combat
-- gate after combat. Nameplates keep their exact media.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

-- Every method of a fake object is a client call.
local calls = 0
local Methods = {}
local function Object(kind)
    local object = { kind = kind, masks = {}, points = {}, scripts = {}, shown = true, widths = 0 }
    return setmetatable(object, { __index = function(_, key)
        local method = Methods[key]
        return method and function(self, ...)
            calls = calls + 1
            return method(self, ...)
        end
    end })
end
function Methods.SetTexture(self, path) self.texture = path end
function Methods.ClearAllPoints(self) self.points, self.anchor = {}, nil end
function Methods.SetAllPoints(self, target) self.anchor = target end
function Methods.SetPoint(self, point, target) self.points[point] = target end
function Methods.SetWidth(self, width) self.width, self.widths = width, self.widths + 1 end
function Methods.GetWidth(self) return self.width or 0 end
function Methods.AddMaskTexture(self, mask) self.masks[mask] = true end
function Methods.RemoveMaskTexture(self, mask) self.masks[mask] = nil end
function Methods.Hide(self) self.shown = false end
function Methods.SetTextureSliceMargins() end
function Methods.SetTextureSliceMode() end
function Methods.SetScript(self, name, script) self.scripts[name] = script end
function Methods.IsProtected(self) return self.protected == true, false end
function Methods.RegisterEvent() end
function Methods.UnregisterEvent() end
function Methods.CreateMaskTexture() return Object("mask") end
function Methods.CreateTexture() return Object("texture") end
local children, lastFrame = {}, nil
CreateFrame = function(_, _, parent)
    calls = calls + 1
    local frame = Object("frame")
    if parent then children[parent] = frame end
    lastFrame = frame
    return frame
end
local combat = false
InCombatLockdown = function() return combat end
securecallfunction = function(callback, ...) return callback(...) end
Enum = { UITextureSliceMode = { Stretched = 1 } }

-- Geometry: Suite window and control families.
local skin = { path = "", Client = { isForever = false } }
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Defaults.lua"))("MSUF_Suite_Skin", skin)
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/DefaultsLooks.lua"))("MSUF_Suite_Skin", skin)
assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/Geometry.lua"))("MSUF_Suite_Skin", skin)
local Geometry = skin.Geometry
local shell, button = { role = "shell" }, { role = "button", useControlShape = true, pillHeight = 24 }
local square, squareButton = Geometry.Resolve(shell), Geometry.Resolve(button)
local function Exists(path)
    local file = io.open(root .. "/MSUF_Suite_Skin/" .. path:gsub("\\", "/"), "rb")
    if file then file:close() end
    return file ~= nil
end
for lean = 1, 2 do
    local revision = Geometry.SuiteRevision()
    Check(Geometry.SetSuiteShapes("slanted", "slanted", 2, lean) and Geometry.SuiteRevision() == revision + 1
        and not Geometry.SetSuiteShapes("slanted", "slanted", 2, lean) and Geometry.SuiteRevision() == revision + 1,
        "an unchanged Suite shape bumped the generation again")
    local window, control = Geometry.Resolve(shell), Geometry.Resolve(button)
    Check(window.shape == "slant" .. lean and window.radius == 16 and window.margins[1] == 19.5
        and window.outside and Exists(window.fill) and Exists(window.edge) and Exists(window.outside),
        "a slanted window missed its cut asset")
    Check(control.shape == "slantcap" .. lean and control.extent == 24 and control.margins[2] == 0
        and Exists(control.fill) and Exists(control.hoverEdge), "a slanted control missed its cap asset")
    Check(Geometry.Resolve(shell) == window and Geometry.ShapedWindows(), "a cut window resolved a new table")
    local texture = Object("texture")
    Geometry.ConfigureShape(texture, window.fill, window)
    calls = 0
    Geometry.ConfigureShape(texture, window.fill, window)
    Check(calls == 0, "a cut window lost its token cache")
end
-- Shapes art follows Skin Suite windows, not the Blizzard windows switch.
local suiteCore = {}
assert(loadfile(root .. "/MSUF_Suite/Integrations/MapkoSkin.lua"))("MSUF_Suite", suiteCore)
MapkoSkin = { addonName = "MSUF_Suite_Skin", Geometry = Geometry, DB = { enabled = false, geometry = skin.Defaults.geometry } }
suiteCore.Skin.enabled = true
local cut = suiteCore.Skin.GetWindowShape("slanted", 2, 2)
Check(cut and cut.shape == "slant2" and not suiteCore.Skin.GetOwnedWindowGeometry(), "Shapes art followed the Blizzard switch")
suiteCore.Skin.enabled = false
Check(not suiteCore.Skin.GetWindowShape("slanted", 2, 2), "Shapes art ignored Skin Suite windows off")
MapkoSkin = nil
skin.DB = { geometry = setmetatable({ controlShape = "continuous" }, { __index = skin.Defaults.geometry }) }
Check(Geometry.Resolve(button).shape == "continuous" and Geometry.Resolve(shell).shape == "slant2",
    "the Suite control family replaced a changed Skin control shape")
-- A look's own control shape (Midnight Blue: pill) follows the Suite's; another one is the Skin user's.
skin.DB = { theme = { look = "midnight" },
    geometry = setmetatable({ controlShape = "pill" }, { __index = skin.Defaults.geometry }) }
Check(Geometry.LookControlShape() == "pill" and Geometry.Resolve(button).shape == "slantcap2",
    "a look's own control shape kept the Skin's over the Suite's")
skin.DB.geometry.controlShape = "round"
Check(Geometry.Resolve(button).shape == "round", "the Suite control family replaced a control shape changed from the look's")
-- The owned controls' cache (MapkoSkin.lua OwnedShape) follows the look reference too.
MapkoSkin = { addonName = "MSUF_Suite_Skin", Geometry = Geometry, DB = skin.DB }
skin.DB.geometry.controlShape, suiteCore.Skin.enabled = "pill", true
Check(suiteCore.Skin.GetOwnedControlGeometry(24).shape == "slantcap2", "an owned control under a pill look missed the slant")
skin.DB.theme.look = "custom"
Check(suiteCore.Skin.GetOwnedControlGeometry(24).shape == "pill", "the owned control cache kept the old look reference")
MapkoSkin, suiteCore.Skin.enabled = nil, false
skin.DB = nil
Geometry.SetSuiteShapes(nil, nil, 2, 1)
Check(Geometry.Resolve(shell) == square and Geometry.Resolve(button) == squareButton
    and not Geometry.ShapedWindows(), "square Suite shapes changed today's geometry")

-- ShapeArt: materials and the bar cold path.
local hostMedia, sliced = true, {}
local skinsShapes = { "RECTANGLE", "CIRCLE", "ROUNDED" }
local NS = {
    Finite = function(value) return type(value) == "number" and value == value and value > -math.huge
        and value < math.huge end,
    AppearancePrimitives = { IsCombatLocked = function() return combat end },
    HostBridge = {
        HasBarShapeMedia = function() return hostMedia end,
        ApplyBarShapeSlice = function(region, path) sliced[region] = path end,
        IconSkins = function() return { SHAPES = skinsShapes } end,
    },
    NameplateStyle = {},
}
assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Appearance/CombatGate.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/ShapeArt.lua"))("MSUF_Suite", NS)
local Art = NS.ShapeArt
local rounded = Art.BarMaterial("rounded", 2, 1)
Check(Art.BarMaterial("slanted", 1, 1) == "RIGHT_DOWN" and Art.BarMaterial("slanted", 1, 2) == "RIGHT_UP"
    and rounded.mask:find("rounded_clean_mask_s3.png", 1, true) and Art.BarMaterial("rounded", 2, 2) == rounded
    and Art.BarMaterial("square", 2, 1) == nil, "a family mapped to the wrong core bar material")
hostMedia = false
Check(Art.BarMaterial("slanted", 1, 1) == "DEFAULT" and Art.BarMaterial("slanted", 1, 2) == nil
    and Art.BarMaterial("rounded", 1, 1) == nil, "a host without bar masks drew a shape it cannot")
hostMedia = true
Check(Art.IconShape("rounded", 1) == "ROUNDED" and Art.IconShape("slanted", 1) == nil
    and Art.IconShape("square", 1) == nil, "an icon shape the host lacks was not square")
skinsShapes[#skinsShapes + 1], skinsShapes[#skinsShapes + 2] = "SLANTED", "SLANTED_MIRROR"
Check(Art.IconShape("slanted", 1) == "SLANTED" and Art.IconShape("slanted", 2) == "SLANTED_MIRROR",
    "slanted icons missed the host's slanted shapes")

local bar, fill, back = Object("bar"), Object("texture"), Object("texture")
bar.width = 120
calls = 0
Art.ShapeBar(bar, "RIGHT_DOWN", fill, back)
local rim = Art.BarRim(bar)
local fillMask = next(fill.masks)
Check(calls > 0 and fillMask and back.masks[next(back.masks)] and next(back.masks) ~= fillMask
    and fillMask.width == 120 and fillMask.points.TOPRIGHT == fill and rim and not rim.shown,
    "the first shape missed a mask, the leading edge or the rim")
calls = 0
Art.ShapeBar(bar, "RIGHT_DOWN", fill, back)
Check(calls == 0, "the same material again made a client call")
local observer = assert(children[bar], "the bar has no size observer")
local widths = fillMask.widths
observer.scripts.OnSizeChanged(observer)
Check(fillMask.widths == widths, "a size change without a new width refit the fill mask")
bar.width = 200
observer.scripts.OnSizeChanged(observer)
Check(fillMask.widths == widths + 1 and fillMask.width == 200, "a new width did not refit the fill mask")
Art.ShapeBar(bar, rounded, fill, back)
Check(fill.masks[fillMask] and fillMask.anchor == bar and sliced[fillMask] == rounded.mask,
    "a rounded bar did not anchor its fill mask to the bar")
Art.ShapeBar(bar, nil, fill, back)
Check(next(fill.masks) == nil and next(back.masks) == nil and not rim.shown, "square left a mask on the bar")
-- Only a one-sided slant tracks the bar's width: rounded and both-sided masks span the bar.
local spanned, spannedFill = Object("bar"), Object("texture")
spanned.width = 90
Art.ShapeBar(spanned, rounded, spannedFill)
Art.ShapeBar(spanned, "BOTH_DOWN", spannedFill)
Check(children[spanned] == nil, "a rounded or both-sided bar got a size observer it never refits with")
Art.ShapeBar(spanned, "RIGHT_UP", spannedFill)
Check(children[spanned] and next(spannedFill.masks).width == 90, "a one-sided slant after a spanning shape did not "
    .. "track the bar's width")
local guarded, guardedFill = Object("bar"), Object("texture")
guarded.protected, guarded.width, combat = true, 80, true
Art.ShapeBar(guarded, "RIGHT_DOWN", guardedFill)
local gate, gateFrame, guardedKey = NS.AppearancePrimitives.CombatGate, lastFrame, tostring(guarded)
local entry = gate.pending[guardedKey]
collectgarbage("stop")
local memory = collectgarbage("count")
for _ = 1, 50 do
    Art.ShapeBar(guarded, "RIGHT_DOWN", guardedFill)
    Art.ShapeBar(guarded, nil, guardedFill)
    Art.ShapeBar(guarded, "RIGHT_UP", guardedFill)
end
local grown = collectgarbage("count") - memory
collectgarbage("restart")
Check(grown == 0 and gate.pending[guardedKey] == entry and not Art.BarRim(guarded) and gate.GetPendingCount() == 1,
    "repeat calls in combat allocated, queued the bar again or shaped it")
combat = false
gateFrame.scripts.OnEvent(gateFrame, "PLAYER_REGEN_ENABLED")
local guardedMask = next(guardedFill.masks)
Check(Art.BarRim(guarded) and guardedMask and guardedMask.texture:find("slanted_bar_mask_right_up.png", 1, true)
    and NS.AppearancePrimitives.CombatGate.GetPendingCount() == 0, "the bar missed its latest shape after combat")
-- A shaped bar waiting in combat (its first one-sided slant needs regions combat refuses): a newer request wins.
local held, heldFill = Object("bar"), Object("texture")
held.protected, held.width = true, 60
Art.ShapeBar(held, rounded, heldFill)
combat = true
Art.ShapeBar(held, "RIGHT_DOWN", heldFill)
Art.ShapeBar(held, nil, heldFill)
combat = false
gateFrame.scripts.OnEvent(gateFrame, "PLAYER_REGEN_ENABLED")
Check(next(heldFill.masks) == nil and children[held] == nil, "an older request from combat came back after it")
-- Suite shapes in combat (a login or reload in combat): the data lands at once for the modules applying next, the
-- repaint signal waits for the combat gate.
local notified = 0
suiteCore.AppearancePrimitives = NS.AppearancePrimitives
MapkoSkin = { addonName = "MSUF_Suite_Skin", Geometry = Geometry, DB = { geometry = skin.Defaults.geometry },
    Registry = { NotifyListeners = function(_, key) if key == "suiteShapes" then notified = notified + 1 end end } }
combat = true
local suiteRevision = Geometry.SuiteRevision()
suiteCore.Skin.ApplySuiteShapes("rounded", "slanted", 3, 2)
Check(Geometry.SuiteRevision() == suiteRevision + 1 and Geometry.ShapedWindows() and notified == 0,
    "in combat the Suite shapes waited for the gate or repainted at once")
combat = false
gateFrame.scripts.OnEvent(gateFrame, "PLAYER_REGEN_ENABLED")
Check(notified == 1, "the Suite shapes' repaint signal did not come after combat")
Geometry.SetSuiteShapes(nil, nil, 2, 1)
MapkoSkin = nil

-- Nameplates keep their media and preview sample.
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateShape.lua"))("MSUF_Suite", NS)
local Style = NS.NameplateStyle
local masks = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Masks\\slanted_bar_"
local suite = "Interface\\AddOns\\MSUF_Suite\\Media\\Nameplates\\SlantedHealth"
for direction, suffix in pairs({ RIGHT_DOWN = "", RIGHT_UP = "_right_up", LEFT_DOWN = "_left_down",
    LEFT_UP = "_left_up", BOTH_DOWN = "_both_down", BOTH_UP = "_both_up", DEFAULT = false }) do
    local mask, edge = Object("mask"), Object("texture")
    Style.SetShapeMaskMedia(mask, direction)
    Style.SetShapeRimMedia(edge, direction)
    Check(mask.texture == (suffix and masks .. "mask" .. suffix .. ".png" or suite .. "Mask.tga")
        and edge.texture == (suffix and masks .. "edge" .. suffix .. ".png" or suite .. "Edge.tga"),
        "a nameplate slant changed its media")
end
local owner, visual, progress, health = Object("bar"), {}, Object("texture"), Object("texture")
owner.width = 90
Style.SetShapeSample(owner, visual, true, progress, nil, "LEFT_UP", health)
Check(progress.masks[visual.fillMask] and health.masks[visual.mask] and visual.paintSlantedRim == Style.PaintSlantedRim
    and visual.fillMask.points.TOPLEFT == progress and visual.fillMask.width == 90, "the nameplate sample lost its slant")
Style.SetShapeSample(owner, visual, false, progress, nil, "LEFT_UP", health)
Check(next(progress.masks) == nil and next(health.masks) == nil and visual.paintSlantedRim == nil
    and not visual.slantRim.shown, "the nameplate sample kept its slant")

print(("suite_shapes_painters_contract: %d checks passed"):format(checks))
