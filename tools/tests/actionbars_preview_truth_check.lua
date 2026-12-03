-- Action bar preview truth (editor pattern v2), one flavor per run; driven by
-- suite_actionbar_preview_truth_contract.py for Mainline and Forever.
-- usage: lua actionbars_preview_truth_check.lua <suite root> <Mainline|Forever>
-- The preview draws exactly what the bar draws: no caption, nothing of a bar
-- that is off, text click areas only where text draws, the samples the
-- options turn on (range on the keybind, the rotation recommendation), a
-- launcher's arrow outside the Flyouts sample, and a selection API by
-- preview handle (ActionBarsPreviewMeta.lua) for the editor shell.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
SUITE_OPTIONS_FIXTURE = true
arg[2] = flavor
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local Suite, S, NS = F.Suite, F.S, F.optionsNS
local ENUM = Suite.ActionBarEnum
local forever = Suite.Client.isForever == true
assert(forever == (flavor == "Forever"), "fixture flavor")
local config = S.Config("actionbars")
local saved = {}
for key, value in pairs(config) do saved[key] = value end
local bar = 1
local ctx = { key = "suite_actionbars", refreshers = {}, widgets = {} }
local preview = NS.ActionBarPreview
preview.Build(ctx, UIParent, 0, 600, 240, function() return bar end)
local ui = assert(ctx._msufSuiteActionBarPreview)
local function Paint(values)
    for key, value in pairs(values or {}) do config[key] = value end
    ui.Paint()
end

-- No caption, no name tag: the selection bar names no part.
assert(ui.status == nil, "the preview still carries a caption")
config.bar1Buttons, config.bar1ShowEmpty, config.bar1Keybind, config.bar1Macro = 6, true, true, true
Paint()
assert(ui.canvas:IsShown() and ui.tiles[1]:IsShown(), "a shown bar is not drawn")

-- A bar that is off draws nothing, also through the shared visibility rules.
Paint({ bar1Visibility = ENUM.VISIBILITY.NEVER })
assert(not ui.canvas:IsShown(), "a bar set to Never is drawn as a ghost")
Paint({ bar1Visibility = ENUM.VISIBILITY.ALWAYS, bar1UseGlobalVisibility = true, globalVisibility = ENUM.VISIBILITY.NEVER })
assert(not ui.canvas:IsShown(), "a bar hidden by the shared rules is drawn")
Paint({ bar1UseGlobalVisibility = false, globalVisibility = saved.globalVisibility })
assert(ui.canvas:IsShown(), "turning the bar on again did not draw it")
local available = S.ActionBarAvailable
S.ActionBarAvailable = function(index) return index ~= 1 end
Paint()
assert(not ui.canvas:IsShown(), "a bar this client lacks is drawn")
S.ActionBarAvailable = available
Paint()

-- Text click areas follow the drawn texts.
local tile = ui.tiles[1]
assert(tile.textHit:IsShown() and tile.nameHit:IsShown() and tile.countHit:IsShown(), "text click areas missing")
Paint({ bar1Keybind = false, bar1Macro = false })
assert(not tile.textHit:IsShown() and not tile.nameHit:IsShown(), "a hidden text kept its click area")
Paint({ bar1Keybind = true, bar1Macro = true })

-- Range warning on the keybind: the key wears the range color, the icon keeps its usability color.
for _, each in ipairs(ui.tiles) do
    function each.icon:SetVertexColor(...) self.vertex = { ... } end
end
Paint({ rangeColoring = true, rangeIndicator = 2, rangeColor = "12ab34", keybindColor = "ffffff" })
local range = ui.tiles[2]
local r, g, b = Suite.RGB("12ab34")
assert(range.key.textColor and math.abs(range.key.textColor[1] - r) < 1e-6 and math.abs(range.key.textColor[3] - b) < 1e-6,
    "the out-of-range sample's key ignores 'Range warning on: Keybind'")
local ur = Suite.RGB(config.usableColor)
assert(math.abs(range.icon.vertex[1] - ur) < 1e-6, "'Range warning on: Keybind' still tinted the icon")
Paint({ rangeIndicator = 1 })
assert(math.abs(range.icon.vertex[1] - r) < 1e-6 and math.abs(range.key.textColor[2] - 1) < 1e-6,
    "'Range warning on: Icon' moved the warning to the key")
Paint({ rangeIndicator = saved.rangeIndicator, rangeColor = saved.rangeColor, keybindColor = saved.keybindColor })

-- The rotation recommendation sample (Retail): ring on the fourth button, sized as the runtime.
Paint({ assistStyle = ENUM.ASSIST_STYLE.RING, assistExpansion = 3, assistX = 2, assistY = -1 })
if forever then
    assert(not (ui.assist and ui.assist:IsShown()), "WoW Forever drew a rotation recommendation")
else
    local holder = assert(ui.assist, "no rotation recommendation sample")
    local size = ui.tiles[4].width
    assert(holder:IsShown() and holder.ring:IsShown() and not holder.fill:IsShown(), "the Ring style is not a ring")
    assert(math.abs(holder.width - (size + 6)) < 1e-6 and holder.points[1][2] == ui.tiles[4]
        and holder.points[1][4] == 2 and holder.points[1][5] == -1, "the ring is not the button plus twice the expansion")
    Paint({ assistStyle = ENUM.ASSIST_STYLE.FILL })
    assert(not holder.ring:IsShown() and holder.fill:IsShown(), "the Fill style is not a fill")
    Paint({ assistStyle = ENUM.ASSIST_STYLE.BLIZZARD })
    assert(not holder:IsShown(), "Blizzard's own recommendation still drew the Suite ring")
end
Paint({ assistStyle = saved.assistStyle, assistExpansion = saved.assistExpansion, assistX = saved.assistX,
    assistY = saved.assistY })

-- A flyout launcher keeps its arrow outside the open Flyouts sample.
local readFlyout = S.ActionBarPreviewFlyout
S.ActionBarPreviewFlyout = function() return "UP", 2 end
Paint({ flyoutArrow = true })
assert(ui.launcherArrow and ui.launcherArrow:IsShown(), "a launcher lost its flyout arrow outside the sample")
Paint({ flyoutArrow = false })
assert(not ui.launcherArrow:IsShown(), "the flyout arrow shows while it is off")
S.ActionBarPreviewFlyout = readFlyout
Paint({ flyoutArrow = saved.flyoutArrow })

-- Selection by handle: clicks report the handle to the shell; Region finds it.
local chosen = {}
ui.onSelect = function(handle) chosen[#chosen + 1] = handle end
tile.scripts.OnClick(tile)
tile.textHit.scripts.OnClick(tile.textHit)
ui.backdrop.scripts.OnClick(ui.backdrop)
assert(chosen[1] == "button" and chosen[2] == "key" and chosen[3] == "canvas", "preview clicks report the wrong handles")
assert(ui.selection._suitePreviewTarget == ui.canvas, "empty space did not select the whole bar")
assert(preview.Region(ui, "canvas") == ui.canvas and preview.Region(ui, "button") == ui.tiles[1]
    and preview.Region(ui, "key") == ui.tiles[1].textHit, "handle regions")
Paint({ bar1Background = false })
assert(preview.Region(ui, "background") == nil, "an off background is selectable")
preview.Select(ui, "background", nil, true)
assert(chosen[4] == "background", "selecting an off part from the list did not reach the shell")
ui.onSelect = nil

for key, value in pairs(saved) do config[key] = value end
print("Action bar preview truth (" .. flavor .. "): no caption, off bars empty, text click areas, range key, "
    .. "rotation sample, launcher arrow and handle selection passed")
