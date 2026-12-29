local root = assert(arg[1])
MSUF_NS = {}
local _, catalog = dofile(root .. "/tools/tests/suite_test_support.lua").CatalogDefaults(root, "actionbars", "ActionBars")
local suite = { PlaceActionBarIcon = catalog.PlaceActionBarIcon }
assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))("Suite", suite)
local function noop() end
local methods = { SetPoint = function(self, ...) self.points[#self.points + 1] = {...} end,
    ClearAllPoints = function(self) self.points = {} end,
    SetShown = function(self, shown) self.shown = shown end,
    SetBackdrop = function(self, spec)
        if self.backdrop == spec then return end
        self.backdrop, self.edgeFile, self.edgeSize = spec, spec.edgeFile, spec.edgeSize
    end,
    SetBackdropBorderColor = function(self, ...) self.color = {...} end,
    GetFrameLevel = function() return 17 end, SetFrameLevel = function(self, level) self.level = level end,
    Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
    GetHeight = function() return 32 end, GetCountdownFontString = noop }
local widget = { __index = function(_, k) return methods[k] or (k:match("^Set") or k == "EnableMouse") and noop end }
function CreateFrame(_, _, parent) return setmetatable({ points = {}, parent = parent }, widget) end
local fetches = 0
local media = { Fetch = function(_, kind, key, silent)
    assert(kind == "border" and silent)
    fetches = fetches + 1
    if key == "test edge" then return "test-edge.blp" end
end }
suite.SharedMedia = function() return media end
suite.ActionBarEnum = { BUTTON_SHAPE_IDS = { "RECTANGLE" }, PROC_GLOW = {}, BORDER_ART = { BLIZZARD = 2 } }
suite.HostBridge = { IconSkinLook = noop }
suite.AnchorPoints, suite.ResolveFont = {}, noop
local preview = {}
-- Catalog/ActionBars.lua's button shape with STYLE > Shapes square (today's look).
function suite.ActionBarButtonShape(choice) return suite.ActionBarEnum.BUTTON_SHAPE_IDS[choice] or "RECTANGLE" end
local p = { Suite = suite, ActionBarPreview = preview, RGB = function() return .2, .4, .6 end,
    StylePreviewFont = noop }
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/ActionBars/ActionBarsPreview.lua"))("Options", p)
local function up(fn, name)
    for i = 1, 100 do
        local key, value = debug.getupvalue(fn, i)
        if key == name then return value end
        if not key then break end
    end
    error("missing " .. name)
end
local paint = up(preview.Build, "Paint")
local form, paintTile = up(paint, "TileForm"), up(paint, "StyleTile")
local tile = CreateFrame()
for _, name in ipairs({"icon","fill","art","cooldown","chargeCooldown","key","count","name","textHit"}) do
    tile[name] = CreateFrame()
end
tile.edges = {}
for i = 1, 4 do tile.edges[i] = CreateFrame() end
local c = { mediaBorder = "test edge", mediaBorderSize = 3, mediaBorderPadding = -2,
    borderSize = 4, iconZoom = 0, slotAlpha = 100, swipeAlpha = 100, buttonShape = 1 }
for _, kind in ipairs({"Keybind","Count","Macro","Cooldown"}) do
    c[kind .. "Size"], c[kind .. "X"], c[kind .. "Y"] = 12, 0, 0
end
local function draw() paintTile(tile, c, "", 1, 32, 32, "dummy", form(c)) end
draw()
local function check(frame, button)
    assert(frame and frame.shown and frame.parent == button and frame.level == 25, "missing media border")
    assert(frame.backdrop.edgeFile == "test-edge.blp" and frame.backdrop.edgeSize == 3)
    assert(frame.points[1][4] == 2 and frame.points[2][4] == -2 and frame.color[2] == .4)
end
check(tile.mediaBorder and tile.mediaBorder.mediaBorderFrame, tile)
assert(tile.icon.points[1][2] == tile and tile.icon.points[1][4] == 0 and tile.key.points[1][4] == -1, "media border changed the icon or label inset")
local ab = { style = { mediaBorder = "test-edge.blp", br = .2, bg = .4, bb = .6 }, M = { config = c } }
assert(loadfile(root .. "/MSUF_Suite_ActionBars/MediaBorder.lua"))("Runtime", { NS = suite, ActionBars = ab })
local record = { button = CreateFrame() }
ab.StyleMediaBorder(record)
check(record.mediaBorderFrame, record.button)
-- Blizzard retains the descriptor and skips an already installed backdrop.
c.mediaBorderSize = 5
draw()
ab.StyleMediaBorder(record)
assert(tile.mediaBorder.mediaBorderFrame.edgeSize == 5 and record.mediaBorderFrame.edgeSize == 5,
    "a thickness edit left stale media art on the same buttons")
record.masqued = true
ab.StyleMediaBorder(record)
assert(not record.mediaBorderFrame.shown)
for _, key in ipairs({"missing", ""}) do
    c.mediaBorder = key
    draw()
    assert(not tile.mediaBorder.mediaBorderFrame.shown and tile.icon.points[1][4] == 0
        and tile.edges[1].shown and tile.fill.points[1][2] == 4, "flat fallback edge must overlay the full art")
end
assert(fetches == 3, "blank key queried SharedMedia")
local localFile = [[Interface\AddOns\My Art\Gold Edge.tga]]
c.mediaBorder = localFile
draw()
assert(tile.mediaBorder.mediaBorderFrame.edgeFile == localFile and fetches == 3, "local edge must bypass LSM")
assert(suite.ResolveActionBarMediaBorder(localFile) == localFile)
assert(suite.ResolveTexture(localFile) == localFile)
local options = { M = {}, Suite = suite, Tr = function(key) return key end }
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/MediaValues.lua"))("Options", options)
local items = options.TextureValues(localFile)
assert(items[1].texturePath == "texture" and items[2].texturePreview == localFile and items[2].text == "Gold Edge.tga")
media.List = function() return {} end
local edges = options.MediaList({ border = true })(localFile)
assert(edges[1].texturePath == "edge" and edges[2].text == "Gold Edge.tga" and edges[2].texturePreview == localFile)
assert(options.MediaList({ border = true })("missing edge")[2].text == "missing edge")
local tooltip = { SuiteCore = function() return suite end, ItemTooltipCard = { Setting = function() return localFile end } }
suite.HostBridge.BuiltinBarTextures = function() return {} end
assert(loadfile(root .. "/MSUF_Suite_Tooltips/Surface.lua"))("Tooltips", tooltip)
tooltip.Surface.RefreshMedia()
assert(tooltip.Surface.MediaPath("background") == localFile and tooltip.Surface.MediaPath("header") == localFile)
print("PASS action bar media border: runtime, preview, Masque, padding, old profiles and fallback")
