local root = assert(arg[1])
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local config = F.S.Config("actionbars")
local chosen = 1
local ctx = { key = "suite_actionbars", refreshers = {}, widgets = {} }
local preview = F.optionsNS.ActionBarPreview
local scale, factor, reads = 1.37, 1, 0
function UIParent:GetEffectiveScale() return scale end
PixelUtil.GetPixelToUIUnitFactor = function() reads = reads + 1; return factor end
config.bar1Size, config.bar1HeightPercent, config.bar1Spacing = 17, 85, 2
config.bar1Buttons, config.bar1Rows, config.bar1Vertical, config.bar1Start = 8, 1, false, 1
config.bar1ShowEmpty, config.buttonShape = true, F.Suite.ActionBarEnum.BUTTON_SHAPE.SQUARE
preview.Build(ctx, UIParent, 0, 600, 240, function() return chosen end)
local ui = assert(ctx._msufSuiteActionBarPreview)
-- The client coalesces a visible preview's event into the next frame.
local repaint
C_Timer = { After = function(_, fn) repaint = fn end }
local function equal(value, expected, message)
    assert(math.abs(value - expected) < 1e-6, message .. ": " .. value .. " vs " .. expected)
end
local function pixels(value, expected, message) equal(value * scale, expected, message) end
local function point(i)
    local anchor = ui.tiles[i].points[1]
    assert(anchor[1] == "TOPLEFT" and anchor[2] == ui.canvas)
    return anchor[4], anchor[5]
end

-- The 1:1 reference is the runtime's whole-pixel rectangle, not rounded UI units.
pixels(ui.tiles[1].width, 23, "button width")
pixels(ui.tiles[1].height, 20, "85 percent height")
pixels(ui.canvas.width, 205, "eight 23-pixel buttons and seven 3-pixel gaps")
assert(config.bar1Size == 17 and config.bar1HeightPercent == 85 and config.bar1Spacing == 2)
do
    local tile = ui.tiles[1]
    local border, zoom, art = config.borderSize, config.iconZoom, config.borderArt
    config.borderSize, config.iconZoom, config.borderArt = 2, 8, 1
    ui.Paint()
    assert(tile.icon.points[1][4] == 0 and tile.icon.points[2][4] == 0, "flat preview inset the art")
    local crop = tile.icon.texCoords
    equal((crop[4] - crop[3]) / (crop[2] - crop[1]), 20 / 23, "preview uses the full artwork aspect")
    local skin = F.Suite.HostBridge.IconSkinLook
    F.Suite.HostBridge.IconSkinLook = function() error("border zero should not request a skin") end
    config.borderSize = 0
    ui.flyoutSample = true
    ui.Paint()
    local entry = ui.flyout.entries[1]
    assert(entry.edges._shown == false and entry.icon.points[1][4] == 0, "borderless flyout preview")
    F.Suite.HostBridge.IconSkinLook = skin
    config.borderSize = 2
    ui.Paint()
    assert(entry.edges._size == 2 and entry.icon.points[1][4] == 0, "flat flyout overlay")
    ui.flyoutSample = false
    config.borderSize, config.iconZoom, config.borderArt = border, zoom, art
end
-- Key and macro text is as wide as its button, so its side is the justification (runtime: Style.lua AnchorText).
do
    local tile = ui.tiles[1]
    local function Sides(choice, key, name, count, message)
        config.bar1KeybindPoint, config.bar1MacroPoint, config.bar1CountPoint = choice, choice, choice
        ui.Paint()
        assert(tile.key.justifyH == key and tile.name.justifyH == name and tile.count.justifyH == count, message)
    end
    Sides(1, "RIGHT", "CENTER", "RIGHT", "default text places ignore the side the bar uses")
    Sides(2, "LEFT", "LEFT", "LEFT", "Top left text is not on the left")
    Sides(3, "CENTER", "CENTER", "CENTER", "Top text is not centered")
    Sides(4, "RIGHT", "RIGHT", "RIGHT", "Top right text is not on the right")
    config.bar1KeybindPoint, config.bar1MacroPoint, config.bar1CountPoint = 1, 1, 1
end
config.bar1Spacing = 0
ui.Paint()
pixels(ui.canvas.width, 184, "zero-gap row")
local oldReads = reads
local tile = ui.tiles[1]
local place, resize = tile.SetPoint, tile.SetSize
function tile:SetPoint() error("unchanged paint moved an action button") end
function tile:SetSize() error("unchanged paint resized an action button") end
for _ = 1, 20 do ui.Paint() end
tile.SetPoint, tile.SetSize = place, resize
assert(reads == oldReads, "unchanged paints re-read screen geometry")
ui.width = 85
ui.Paint()
assert(ui.canvas.scale < 1)
for i = 1, 7 do
    local right = ui.tiles[i].points[2]
    assert(right and right[1] == "BOTTOMRIGHT" and right[2] == ui.canvas)
    equal(right[4], point(i + 1), "fitted neighbors have a common edge")
end
scale = 1.25
assert(ui.host._events.UI_SCALE_CHANGED and ui.host._events.DISPLAY_SIZE_CHANGED, "visible preview must observe scale changes")
ui.host.scripts.OnEvent(ui.host, "UI_SCALE_CHANGED")
assert(repaint)()
pixels(ui.canvas.width, 168, "open preview after scale change")
ui.host.scripts.OnHide(ui.host)
assert(not next(ui.host._events), "hidden preview retained event subscriptions")
scale = 1.64
ui.host.scripts.OnShow(ui.host)
pixels(ui.canvas.width, 224, "reopened preview after a display change")

scale, repaint = 1, nil
ui.host.scripts.OnEvent(ui.host, "DISPLAY_SIZE_CHANGED")
assert(repaint)()
pixels(ui.canvas.width, 136, "open preview after a display change")
config.bar1Rows = 2
ui.Paint()
local fifthX, fifthY = point(5)
assert(ui.canvas.width == 68 and fifthX == 0 and fifthY == -14, "row count changed with the same buttons")
factor, repaint = nil, nil
ui.host.scripts.OnEvent(ui.host, "DISPLAY_SIZE_CHANGED")
assert(repaint)()
equal(ui.tiles[1].height, 17 * .85, "unreadable pixel size uses the runtime's logical height")
factor = 1
ui.Paint()
equal(ui.tiles[1].height, 14, "unreadable screen geometry was cached")
-- A fractional UI pixel separates rows even when the independently snapped gap cancels the height.
config.bar1Size, config.bar1HeightPercent, config.bar1Spacing = 20, 50, -10
factor = 768 / 1080
ui.Paint()
local _, rowY = point(5)
equal(rowY, -factor, "overlapping rows must advance one physical pixel")
equal(ui.canvas.height, 15 * factor, "two-row preview height")
equal(ui.tiles[5].points[2][5], -ui.canvas.height, "last tile ends at the canvas edge")
equal(point(2), 14 * factor, "negative column spacing preserved")
factor = nil
ui.host.scripts.OnEvent(ui.host, "DISPLAY_SIZE_CHANGED")
assert(repaint)()
equal(select(2, point(5)), -1, "unreadable pixel fallback keeps rows distinct")
config.bar1Spacing = -4
factor = 1
ui.Paint()
equal(select(2, point(5)), -6, "valid overlap restored")
chosen, ui.width = 11, 600
config.bar11Buttons, config.bar11Size, config.bar11Rows = 8, 24, 2
config.bar11Spacing, config.bar11Start, config.bar11Vertical = 0, 1, false
config.bar11ShowEmpty = false
F.actionPreview.forms = { 135001, 135002, 135003 }
ui.Paint()
local x, y = point(3)
assert(ui.canvas.width == 48 and ui.canvas.height == 48 and x == 0 and y == -24, "three forms wrap to row two")
assert(ui.tiles[3].shown and not ui.tiles[4].shown and config.bar11Buttons == 8)
config.bar11Start, config.bar11Vertical = 4, true
ui.Paint()
x, y = point(3)
assert(x == 0 and y == -24, "bottom-right vertical stance layout")
config.bar11Start, config.bar11Vertical, config.bar11ShowEmpty = 1, false, true
ui.Paint()
x, y = point(3)
assert(ui.canvas.width == 96 and x == 48 and y == 0 and ui.tiles[8].shown, "configured empty stance slots")
F.actionPreview.forms, config.bar11ShowEmpty = {}, false
ui.Paint()
assert(ui.canvas.width == 24 and ui.canvas.height == 24 and not ui.tiles[1].shown, "no forms")
print("Action bar preview geometry, stance wrapping and scale invalidation passed")
