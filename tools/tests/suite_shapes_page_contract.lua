-- STYLE > Shapes (Pages/Shapes/Shapes.lua) on the real Menu2 of a host:
--   1. the page opens and builds its three family tiles, the family's settings and one "Where it shows" row per
--      target; MSUF's frames row only on a host that hands out frame shapes (8.0), none without (7.0);
--   2. a family tile writes the family in one undo step "Shapes, Whole UI: <family>", is marked, renames the preview
--      and undoes; the family's settings show its group (Square's note, Roundness, Slant strength and Direction), the
--      Rounded or Slanted one also while a part draws it; a slider snaps to five steps, writes once per step, its drag
--      is one undo step over every addon (MSUF's strength too, 8.0), combat refuses it, and it shows the saved value
--      after an undo and a profile switch; a Direction tile writes the lean in one step;
--   3. a row's dropdown writes the target's own Shape setting in one undo step and shows the choice, orange with a
--      dot while it is its own; the module's Shape row shows the same; the preview draws an own target in the family
--      its row names (an old own setting too), MSUF's unit frame bars in their part's shape (8.0), and puts an orange
--      dot on each target with its own shape; MSUF's row picks a family for every part (8.0);
--   4. Skinning's Shape row link names the family the windows draw; 5. MSUF's row opens its Frame shape page (8.0);
--   6. MSUF's Frame shape page gets one follow line source (8.0; none on 7.0): its text says whether MSUF's frames
--      follow the page, and a click opens STYLE > Shapes;
--   7. a window target kept rounded by Skinning's Round all windows shows Rounded, and Like everything says why;
--   8. two-way sync: an old shape setting shows at once in the dropdown and the Shape row (Nameplates' Rounded health
--      bars, the Minimap's map shape), and a pick puts the module's old shape settings back at their defaults in the
--      same undo step (Slanted turns an old Rounded off, Square every old switch), a cut direction stays; a pick
--      another module's setting keeps from showing (a sized battle res card) says why in the field's tooltip;
--   9. › lands on the target's Shape setting through the search's exact landing (Quality of Life: its section);
--      without the Skin's engine Skinning's rows only open its page; the inspector's Shape row there shows and picks
--      as the dropdown does (an old setting shows, a pick turns it off in the same undo step).
-- usage: lua suite_shapes_page_contract.lua <suite root> <Mainline|Forever> <host root>
local root, mode = assert(arg[1]):gsub("\\", "/"), arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
arg[4] = mode
local env, M, P = F.env, F.M, F.P
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
    return ok
end
assert(P.LoadEditors(), "the editor content did not load")
assert(M.SyncExternalHistoryState(), "no undo baseline")
local Suite, Tr = env.MSUFSuite, P.Tr
local Shape, ID = Suite.Shape, "shapes"
local fire = F.MenuWorld.FireScript
-- The controls the page registers for the search (Menu2's search widgets).
local registered, registerSearch = {}, M.RegisterSearchWidget
M.RegisterSearchWidget = function(widget, payload)
    registered[widget] = payload
    return registerSearch(widget, payload)
end
-- The follow line source goes to MSUF once (counted from here: the fixture's load may have offered it already).
local hostShapes, offers = Suite.HostBridge.FrameShapes(), 0
if hostShapes and hostShapes.SetFollowSource then
    local set = hostShapes.SetFollowSource
    hostShapes.SetFollowSource = function(source) offers = offers + 1 return set(source) end
end
-- The login pass (S.ApplyAll) takes the shapes the profile holds, so the first change routes to MSUF's frames.
Shape.Pass()
Shape.Pass()
Check(offers <= 1, "the follow line source was offered more than once")
local FollowLink = hostShapes and hostShapes.SetFollowSource and F.mw.core.FrameShapes.FollowLink
Check(hostShapes and hostShapes.SetFollowSource or offers == 0, "a host without frame shapes was offered a line")
local function FollowLine()
    local link = FollowLink()
    return link and link.routeLabel()
end
Suite.Suite.Apply(ID, true)
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
-- A pick in a row's dropdown, as a click on its list row does it (Menu2 Dropdowns: SetValue, then the handler); a
-- list value is the choice's index (P.ShapeValues).
local function Choose(row, name)
    for _, value in ipairs(row.values) do
        if value.choice and value.choice.name == name then
            row.field:SetValue(value.value)
            row.field._msuf2OnValueChanged(value.value)
            M.Refresh()
            return
        end
    end
    error(row.target.id .. " offers no " .. name)
end
-- Whether the row's field shows the choice `name`.
local function Shows(row, name)
    local choice = row.choices[row.field:GetValue()]
    return choice ~= nil and choice.name == name
end
-- The lines a hover on the row's field puts in the tooltip.
local function TipText(row)
    local lines, add = {}, env.GameTooltip.AddLine
    env.GameTooltip.AddLine = function(_, line) lines[#lines + 1] = line end
    F.MenuWorld.FireScript(row.field, "OnEnter")
    F.MenuWorld.FireScript(row.field, "OnLeave")
    env.GameTooltip.AddLine = add
    return table.concat(lines, "\n")
end
local function OwnText(label) return Tr("Own: %s"):format(Tr(label)) end
-- Whether the module's Shape row (Menu/ShapeRow.lua) marks the choice `name` for the target `id`.
local function RowShows(id, name)
    for _, item in ipairs(P.ShapeChoices(Shape.Target(id))) do
        if item.get() then return item.name == name end
    end
    return false
end
-- The page's refreshers, as the menu runs them after a write; no timers (an undo queues MSUF applies the
-- simulated host cannot run).
local function Settle() M.Refresh() end

-- 1. The page and its rows.
Check(M.SelectPage("suite_shapes"), "the Shapes page did not open")
local ui = Check(P.ShapesPage.ui, "the Shapes page built no editor")
ui.body:SetSize(1500, 700)
ui.body:GetScript("OnSizeChanged")(ui.body)
local page = ui.looks
-- The simulated host lays out no anchors and runs no OnShow on Show.
page.frame.clip:SetWidth(700)
if not page.built then F.MenuWorld.FireScript(page.frame, "OnShow") end
page:Layout()
Settle()
M.RegisterSearchWidget = registerSearch
Check(page.built and #page.rows == 3, "the look column did not build its three rows")
local tiles, settings, list = page.rows[1].items, page.rows[2].items[1], page.rows[3].items
local groups = settings and settings.groups
Check(#tiles == 3 and groups and groups.square and groups.rounded.box and groups.slanted.box,
    "family tiles or the family's settings are missing")
-- The families whose groups show, in their order.
local function Groups()
    local shown = {}
    for _, family in ipairs({ "square", "rounded", "slanted" }) do
        if groups[family]:IsShown() then shown[#shown + 1] = family end
    end
    return table.concat(shown, " ")
end
local frames = Suite.HostBridge.FrameShapes()
local targets, coreRow = Shape.Targets(), nil
Check(#list == #targets, "Where it shows does not list every target")
for _, row in ipairs(list) do
    if row.target.id == "frames" then coreRow = row end
end
Check((coreRow ~= nil) == (frames ~= nil), "MSUF's frames row does not follow the host's frame shapes")
Check(tiles[1].selected and P.Get(ID, "family") == 1, "Square is not marked on a fresh profile")
Check(Groups() == "square", "Square does not show its group alone: " .. Groups())
Check(ui.preview.text:GetText() == Tr("Your UI with %s"):format(Tr("Square")), "the preview is not named after Square")
local rows = {}
for _, row in ipairs(list) do
    rows[row.target.id] = row
    Check(row.field and row.link and row.field:GetValue() == 1 and not row.dot:IsShown(),
        "the " .. row.target.id .. " row does not show Like everything in its dropdown on a fresh profile")
end
local scene = ui.preview.scene
local function PieceOf(target)
    for _, piece in ipairs(scene.pieces) do
        if piece.target == target then return piece end
    end
end

-- Keep one square geometry while the accent changes in place, as the skin palette does.
do
    local Scene, accent = P.ShapesScene, P.T.colors.accent
    local layout = { width = Scene.FULL.width, height = Scene.FULL.height }
    for _, spec in ipairs(Scene.FULL) do
        if spec[1] == "button" and (spec.text == Tr("Bags") or spec.text == Tr("Action bars")) then
            layout[#layout + 1] = spec
        end
    end
    local oldR, oldG, oldB = accent[1], accent[2], accent[3]
    accent[1], accent[2], accent[3] = .90, .925, .95
    local sample = Scene.New(ui.preview, layout)
    sample.frame:Hide()
    local selected, normal = sample.pieces[1], sample.pieces[2]
    local function Label(piece, text)
        for _, region in ipairs({ piece:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:GetText() == Tr(text) then return region end
        end
        error("missing sample label " .. text)
    end
    local bags, actions = Label(selected, "Bags"), Label(normal, "Action bars")
    local nr, ng, nb, na = actions:GetTextColor()
    local function Paint(r, g, b, dark)
        accent[1], accent[2], accent[3] = r, g, b
        Scene.Paint(sample, nil, nil, 1)
        local fr, fg, fb, fa = selected.fill:GetVertexColor()
        Check(fr == r and fg == g and fb == b and fa == .96, "the preview kept the previous accent fill")
        local x, y, z, a = bags:GetTextColor()
        Check(a == 1 and (dark and math.max(x, y, z) < .25 or not dark and math.min(x, y, z) > .75),
            "the filled sample label does not contrast with the accent")
        local ar, ag, ab, aa = actions:GetTextColor()
        Check(ar == nr and ag == ng and ab == nb and aa == na, "the ordinary sample lost its card label color")
    end
    Paint(.90, .925, .95, true)
    Paint(.05, .09, .16, false)
    Paint(.847, .714, .416, true)
    accent[1], accent[2], accent[3] = oldR, oldG, oldB
end

-- A hidden group leads to its visible family tile without writing a setting.
-- When that family is in use, the same saved result finds the actual field.
local function CheckSearch()
    local family, steps = P.Get(ID, "family"), #M.historyUndo
    local found = 0
    for _, row in ipairs(P.SearchRows()) do
        if row.pageKey == "suite_shapes" and row.settingKey then
            local key = row.settingKey:match("^msufsuite%.shapes%.(.+)$")
            local wanted = key == "roundness" and 2 or (key == "slant" or key == "lean") and 3
            local _, focus = P.ResolveShapeTarget(row.pageKey, row)
            local widget
            if wanted and not groups[wanted == 2 and "rounded" or "slanted"]:IsShown() then
                Check(focus and focus.settingKey == "msufsuite.shapes.family", "hidden field has no tile: " .. key)
                if focus then _, widget = M.RuntimeControlCatalog.ResolveExactTarget(row.pageKey, focus) end
                Check(widget == tiles[wanted], "wrong family tile for " .. key)
            else
                Check(not focus, "visible field redirected: " .. key)
                _, widget = M.RuntimeControlCatalog.FindBySettingKey(row.settingKey, row.pageKey, row)
            end
            Check(widget and widget:IsVisible(), "invisible Shapes destination: " .. key)
            found = found + 1
        end
    end
    local auraIcons = frames and frames.Label and frames.Label("auras") ~= nil
    Check(found == (auraIcons and 7 or 6) and family == P.Get(ID, "family") and #M.historyUndo == steps,
        "Shapes search changed settings or lost a row")
end
CheckSearch()

-- 2. A family tile: one undo step over the Suite and MSUF's frames.
local steps = #M.historyUndo
Click(tiles[2])
Settle()
Check(P.Get(ID, "family") == 2 and #M.historyUndo == steps + 1, "Rounded did not write one undo step")
Check(M.historyUndo[#M.historyUndo].label == Tr("%s: %s"):format(Tr("Shapes, Whole UI"), Tr("Rounded")),
    "the step is not named Shapes, Whole UI: Rounded: " .. tostring(M.historyUndo[#M.historyUndo].label))
Check(tiles[2].selected and not tiles[1].selected, "Rounded is not marked")
do
    local rail = env.CreateFrame("Frame", nil, env.UIParent)
    rail:SetSize(240, 800)
    M.BuildNavRail(rail)
    M.RefreshNavAvailability()
    Check(not P.Get(ID, "enabled") and M.navButtons.suite_shapes._msuf2NavOff == false,
        "the rail marked Shapes Off even though its settings need no runtime")
end
Check(ui.preview.text:GetText() == Tr("Your UI with %s"):format(Tr("Rounded")), "the preview kept its old name")
Check(Groups() == "rounded", "Rounded does not show the Roundness group alone: " .. Groups())
CheckSearch()
if frames then
    for _, part in ipairs(frames.Parts()) do
        Check(frames.Get(part) == "rounded", "MSUF's " .. part .. " did not follow the new shape")
    end
end
Click(tiles[3])
Settle()
Check(Groups() == "slanted", "Slanted does not show the Slant strength group alone: " .. Groups())
CheckSearch()
Check(M.Undo() and M.Undo() and P.Get(ID, "family") == 1, "the tiles did not undo")
Shape.Pass()
Shape.Applying(ID, true)
Settle()
Check(tiles[1].selected, "Undo did not mark Square again")
if frames then
    for _, part in ipairs(frames.Parts()) do Check(frames.Get(part) == "square", "Undo left MSUF's " .. part .. " shaped") end
end

-- 2b. The family's settings (settingsRow, Menu/LookSlider.lua). MSUF's strength: the fourth value of a version 2
-- host's frames.Get.
local v2 = frames ~= nil and (frames.version or 1) >= 2
local function CoreStrength() return select(4, frames.Get(frames.Parts()[1])) end
local round = groups.rounded.box
local slider, names = round.slider, P.catalog[ID].rules.roundness.choices
local low, high = slider:GetMinMaxValues()
Check(low == 1 and high == 5 and slider.valueStep == 1 and slider.obeyStepOnDrag and #slider.ticks == 5,
    "the Roundness slider does not snap to five steps")
local control = registered[slider]
Check(not registerSearch or control and control.kind == "slider" and control.settingKey == "msufsuite.shapes.roundness",
    "the Roundness slider is not the search's control of its setting")
Click(tiles[2])
Settle()
-- A drag over every step: one write per step it reaches, one undo step over every addon.
-- Use the real Skin painters with a square base look. The same mini and full scenes must change in place.
local previousSkin, enabled = env.MapkoSkin, Suite.Skin.enabled
local engine = { addonName = "MSUF_Suite_Skin", path = "", Client = { isForever = arg[2] == "Forever" },
    Registry = { NotifyListeners = function() end } }
env.Enum.UITextureSliceMode = env.Enum.UITextureSliceMode or { Stretched = 1 }
function F.mw.world.widgets.Methods:SetTextureSliceMargins(...) self.textureSliceMargins = { ... } end
function F.mw.world.widgets.Methods:SetTextureSliceMode(mode) self.textureSliceMode = mode end
for _, file in ipairs({ "Core/Defaults", "Core/DefaultsLooks", "Rendering/Geometry" }) do
    assert(F.mw.world:LoadFile(root .. "/MSUF_Suite_Skin/" .. file .. ".lua", engine.addonName, engine))
end
engine.DB = engine.CopyValue(engine.Defaults)
engine.DB.theme.look = "modernUI2010"
engine.DB.geometry.family, engine.DB.geometry.controlShape = "square", "square"
env.MapkoSkin, Suite.Skin.enabled = engine, true
local mini = tiles[2].picture.scene
local seenButtons, expectedRadii = {}, { 6, 8, 16, 20, 24 }
steps = #M.historyUndo
local writes, set = 0, P.Set
P.Set = function(...) writes = writes + 1 return set(...) end
fire(slider, "OnMouseDown", "LeftButton")
for index, value in ipairs({ 1.4, 2.3, 2.6, 4.4, 4.6, 5 }) do
    fire(slider, "OnValueChanged", value, true)
    local step = math.min(index, 5)
    Check(P.Get(ID, "roundness") == step and slider:GetValue() == step and round.text:GetText() == Tr(names[step]),
        "the Roundness slider did not snap " .. value .. " to " .. names[step])
    Settle()
    local window, button = PieceOf("bags").fill.geometry, PieceOf("controls").fill.geometry
    Check(window and window.shape == "round" and window.radius == expectedRadii[step] and mini.pieces[1].fill.geometry == window,
        "Rounded retained a square or stale window in the tile or preview at step " .. step)
    local menu = PieceOf("windows").fill.geometry
    Check(menu and menu.shape == "round" and menu.radius == window.radius, "the menu preview missed Roundness step " .. step)
    Check(button and button == mini.pieces[4].fill.geometry and (not seenButtons[button] or seenButtons[button] == step),
        "the tile and preview did not follow control strength " .. step)
    seenButtons[button] = step
end
local after, commit = M.MenuTimer.After
M.MenuTimer.After = function(delay, fn) assert(delay == 0 and not commit) commit = fn end
fire(slider, "OnMouseUp", "LeftButton")
M.MenuTimer.After, P.Set = after, set
Check(commit, "the drag's release commits no undo step")()
Check(writes == 5 and #M.historyUndo == steps + 1, ("the drag is not one undo step of five writes (%d writes, %d steps)")
    :format(writes, #M.historyUndo - steps))
Check(not v2 or CoreStrength() == 5, "MSUF's corner strength did not follow the drag")
engine.DB.geometry.roundWindows, engine.DB.geometry.windowRadius, engine.DB.geometry.controlShape = true, 12, "continuous"
P.Refresh()
Settle()
Check(PieceOf("bags").fill.geometry.radius == 12 and PieceOf("windows").fill.geometry.radius == 12
    and PieceOf("controls").fill.geometry.shape == "continuous" and mini.pieces[1].fill.geometry.radius == 24,
    "the full scene ignored Skin overrides or the family tile adopted them")
do
    local _, _, lean = Shape.Global()
    local function Trial(row, index)
        P.ShapesScene.Paint(scene, nil, nil, lean, index and row.choices[index])
    end
    for _, id in ipairs({ "windows", "controls", "bags" }) do
        local piece = PieceOf(id)
        local saved = piece.fill.geometry
        Trial(rows[id], 2)
        Check(not piece.fill.geometry, id .. " Square trial kept the saved Skin geometry")
        Trial(rows[id], 4)
        Check(piece.fill.geometry and piece.fill.geometry ~= saved, id .. " Slanted trial missed")
        Trial(rows[id])
        Check(piece.fill.geometry == saved, id .. " trial survived close")
    end
    local map = PieceOf("minimap")
    Trial(rows.minimap, 5)
    Check(scene.dots.minimap:IsShown() and map.circle, "Circle trial missed the map")
    Trial(rows.minimap, 6)
    Check(not map.circle and map:GetHeight() < map:GetWidth(), "Wide trial missed the map")
    Trial(rows.minimap)
    Check(not map.circle and map:GetHeight() == map:GetWidth() and not scene.dots.minimap:IsShown(), "map trial survived close")
end
env.MapkoSkin, Suite.Skin.enabled = previousSkin, enabled
Check(M.Undo() and P.Get(ID, "roundness") == 3 and (not v2 or CoreStrength() == 3),
    "the drag's undo did not restore the Roundness and MSUF's corner strength")
Shape.Pass()
Shape.Applying(ID, true)
Settle()
Check(slider:GetValue() == 3 and round.text:GetText() == Tr(names[3]), "the slider does not show the value after the undo")
-- Combat refuses a drag; the slider shows the saved value again.
local inCombat, lockdown = Suite.InCombat, env.InCombatLockdown
Suite.InCombat, env.InCombatLockdown = function() return true end, function() return true end
steps = #M.historyUndo
slider:SetValue(1)
fire(slider, "OnValueChanged", 1, true)
Suite.InCombat, env.InCombatLockdown = inCombat, lockdown
Settle()
Check(P.Get(ID, "roundness") == 3 and #M.historyUndo == steps and slider:GetValue() == 3,
    "a drag in combat wrote, or the slider kept the refused value")
-- A part that draws the other family shows its group beside the page's, its pictures under its slider (D-S3).
local oneHeight = settings:GetHeight()
Choose(rows.windows, "Slanted")
Settle()
local leans = groups.slanted.pictures
Check(Groups() == "rounded slanted" and settings:GetHeight() > oneHeight and select(5, leans[1]:GetPoint(1)) < -64,
    "a part drawing Slanted does not show Slant strength under its slider beside Roundness: " .. Groups())
Choose(rows.windows, "Like everything")
Settle()
Check(Groups() == "rounded" and settings:GetHeight() == oneHeight, "Slant strength stays after the part follows again")
-- Slanted: the Direction tiles write the lean in one named step, the slider the slant (MSUF's too).
Click(tiles[3])
Settle()
steps = #M.historyUndo
Click(leans[2])
Settle()
Check(P.Get(ID, "lean") == 2 and #M.historyUndo == steps + 1
    and M.historyUndo[#M.historyUndo].label == Tr("%s: %s"):format(Tr("Direction"), Tr("Leans left")),
    "Leans left is not one undo step Direction: Leans left")
Check(leans[2].selected and not leans[1].selected, "Leans left is not marked")
local slant = groups.slanted.box
fire(slant.slider, "OnValueChanged", 5, true)
Check(P.Get(ID, "slant") == 5 and slant.text:GetText() == Tr("Steep") and (not v2 or CoreStrength() == 5),
    "the Slant strength slider did not write Steep (MSUF's slant too)")
Check(M.Undo() and P.Get(ID, "slant") == 3 and M.Undo() and P.Get(ID, "lean") == 1, "the slant or the lean did not undo")
Shape.Pass()
Shape.Applying(ID, true)
-- A profile switch: the slider shows the profile's value, the groups its family.
P.SetMany(ID, { family = 2, roundness = 5 })
Settle()
local profile, Database = Suite.Database.GetActiveProfileName(), Suite.Database
Check(Database.Create("Shapes page", false) and Database.Activate("Shapes page"), "no fresh profile")
Shape.Pass()
Shape.Applying(ID, true)
Settle()
Check(slider:GetValue() == 3 and round.text:GetText() == Tr(names[3]) and Groups() == "square",
    "a fresh profile does not show its Roundness and Square")
Check(Database.Activate(profile), "could not go back to the first profile")
Shape.Pass()
Shape.Applying(ID, true)
Settle()
Check(slider:GetValue() == 5 and round.text:GetText() == Tr(names[5]) and Groups() == "rounded",
    "the first profile's Roundness and Rounded do not show again")
P.SetMany(ID, { family = 1, roundness = 3 })
Settle()

-- 3. A row's dropdown: the target's own Shape setting, one undo step; the module's Shape row shows the same.
local windows = rows.windows
steps = #M.historyUndo
Choose(windows, "Rounded")
Check(P.Get(ID, "windowsShape") == 3 and #M.historyUndo == steps + 1, "the windows' dropdown did not write Rounded in one step")
Check(Shows(windows, "Rounded") and windows.dot:IsShown() and RowShows("windows", "Rounded"),
    "the windows' dropdown, dot or Shape row does not show Rounded")
local r = P.HM.GetControlLabel(windows.field):GetTextColor()
Check(r == P.ShapeOwnColor()[1], "the windows' own Rounded is not orange")
Choose(windows, "Like everything")
Check(P.Get(ID, "windowsShape") == 1 and windows.field:GetValue() == 1 and not windows.dot:IsShown(),
    "Like everything did not follow the page again")
Check(M.Undo() and P.Get(ID, "windowsShape") == 3, "Like everything did not undo")
Check(M.Undo() and P.Get(ID, "windowsShape") == 1, "the own shape did not undo")
-- (The fixture has no skin, so the chat panel's geometry stays nil; the family Paint hands it is checked.)
Settle()
Check(scene.drawn.chat == "square" and not scene.dots.chat:IsShown(), "the preview's chat is not square without a dot")
Check(P.Set("chat", "panelRound", true), "could not round the chat background")
Settle()
Check(scene.dots.chat:IsShown() and scene.drawn.chat == "rounded", "the preview does not draw the chat's old own Rounded")
Check(P.Set("chat", "panelRound", false), "could not square the chat background again")
Settle()
Check(scene.drawn.chat == "square" and not scene.dots.chat:IsShown(), "the preview's chat kept its own shape or dot")
-- An own Square draws the preview's buttons plain, as the game does (ShapeArt.ControlFor); a Square they follow
-- keeps the Skin's own control shape.
local skinControl, ownedControl = {}, Suite.Skin.GetOwnedControlGeometry
Suite.Skin.GetOwnedControlGeometry = function() return skinControl end
local accept = PieceOf("controls")
Choose(rows.controls, "Square")
Settle()
Check(accept.fill.geometry == false and accept.edge.geometry == false, "the preview's own Square button kept a Skin corner")
Choose(rows.controls, "Like everything")
Settle()
Check(accept.fill.geometry == skinControl, "the preview's followed Square button lost the Skin's control shape")
Suite.Skin.GetOwnedControlGeometry = ownedControl
if coreRow then
    local part, bar = frames.Parts()[1], PieceOf("frames")
    Check(FollowLine() == "Follows Shapes: Square", "MSUF's follow line: " .. tostring(FollowLine()))
    frames.Set(part, "slanted", 2, 1)
    Settle()
    Check(coreRow.dot:IsShown() and coreRow.field:GetValue() == OwnText("Mixed"),
        "MSUF's row does not show a part with its own shape")
    Check(FollowLine() == "Own shape (Shapes: Square)", "MSUF's own-shape line: " .. tostring(FollowLine()))
    Check(bar.part == part and bar.material ~= nil
        and bar.material == Suite.ShapeArt.BarMaterial("slanted", Shape.Strength("slanted"), 1),
        "the preview's unit frame bar does not draw MSUF's slanted " .. part)
    Check(PieceOf("nameplates").material == nil and scene.dots.frames:IsShown() and not scene.dots.nameplates:IsShown(),
        "the preview's nameplates followed MSUF's part, or MSUF's frames have no dot")
    Choose(coreRow, "Like everything")
    Check(frames.Get(part) == "square" and not coreRow.dot:IsShown(), "MSUF's row did not reset its parts")
    Check(FollowLine() == "Follows Shapes: Square", "MSUF's line did not follow again after the reset")
    Check(bar.material == nil and not scene.dots.frames:IsShown(), "the preview's unit frame bar kept MSUF's old part shape")
    steps = #M.historyUndo
    Choose(coreRow, "Slanted")
    for _, each in ipairs(frames.Parts()) do
        Check(frames.Get(each) == "slanted", "MSUF's row did not slant " .. each)
    end
    Check(#M.historyUndo == steps + 1 and M.historyUndo[#M.historyUndo].label
        == Tr("%s: %s"):format(Tr(coreRow.target.label), Tr("Slanted")), "MSUF's Slanted is not one named undo step")
    Check(Shows(coreRow, "Slanted") and coreRow.dot:IsShown(), "MSUF's row does not show its own Slanted")
    Check(M.Undo() and frames.Get(part) == "square", "MSUF's Slanted did not undo")
    Settle()
    Check(coreRow.field:GetValue() == 1, "MSUF's row kept Slanted after the undo")
end

-- 4. Skinning's link chip.
local chip = P.ShapesLink.make(nil, ui.body, P.ShapesLink)
Check(chip.text:GetText():find(Tr("Shape: %s (from Shapes)"):format(Tr("Square")), 1, true), "the link names no shape")
P.Set(ID, "family", 3)
P.ShapesLinkMark(chip, false)
Check(chip.text:GetText():find(Tr("Shape: %s (from Shapes)"):format(Tr("Slanted")), 1, true), "the link kept its old shape")
-- 5. MSUF's row opens All frames > Frame shape through the host's Open.
if coreRow then
    Check(coreRow.target:Open() == true and M.activeKey ~= "suite_shapes", "MSUF's row did not open its Frame shape page")
end
-- 6. The follow line's click opens STYLE > Shapes.
if FollowLink then
    Check(FollowLine() == "Follows Shapes: Slanted", "MSUF's follow line kept the old family")
    FollowLink().click()
    Check(M.activeKey == "suite_shapes", "the follow line did not open STYLE > Shapes")
end
-- 7. Round all windows is the Skin's switch for every window: the bags show Rounded, and Like everything says why.
local roundedBySkin = Shape.RoundedBySkin
Shape.RoundedBySkin = function(id) return id == "bags" end
Check(M.SelectPage("suite_shapes"), "the Shapes page did not open again")
P.Refresh()
Settle()
local bags = rows.bags
Check(Shows(bags, "Rounded") and bags.dot:IsShown(), "the bags row does not show Round all windows as Rounded")
Check(bags.values[1].tooltip() == Tr("Skinning's Round all windows keeps it rounded."),
    "Like everything does not say that Round all windows keeps the bags rounded")
Shape.RoundedBySkin = roundedBySkin
P.Refresh()
Settle()

-- 8. Two-way sync with the modules' old shape settings.
local plates = rows.nameplates
local rounded, slanted, direction = {}, {}, nil
for _, rule in ipairs(P.catalog.nameplates.controls) do
    if rule.key:find("RoundedHealth$") then rounded[#rounded + 1] = rule.key end
    if rule.key:find("SlantedHealth$") then slanted[#slanted + 1] = rule.key end
    if rule.key:find("SlantedDirection$") then direction = direction or rule.key end
end
Check(#rounded > 0 and #slanted > 0 and direction, "the nameplates have no old shape settings")
P.Set("nameplates", rounded[1], true)
P.Set("nameplates", direction, 3)
Settle()
Check(Shows(plates, "Rounded") and plates.dot:IsShown() and RowShows("nameplates", "Rounded"),
    "an old Rounded health bar does not show as Rounded in the dropdown and the Shape row")
steps = #M.historyUndo
Choose(plates, "Slanted")
Check(P.Get("nameplates", "uiShape") == 4 and P.Get("nameplates", rounded[1]) == false and #M.historyUndo == steps + 1,
    "Slanted did not turn the old Rounded switch off in one undo step")
Check(P.Get("nameplates", direction) == 3, "a pick reset the nameplates' cut direction")
Check(Shows(plates, "Slanted") and RowShows("nameplates", "Slanted"), "the nameplates do not show Slanted")
P.Set("nameplates", slanted[1], true)
Choose(plates, "Square")
Check(P.Get("nameplates", "uiShape") == 2 and P.Get("nameplates", slanted[1]) == false,
    "Square left an old shape switch on")
Check(Shows(plates, "Square") and RowShows("nameplates", "Square"), "the nameplates do not show Square")
Check(M.Undo() and P.Get("nameplates", slanted[1]) == true and P.Get("nameplates", "uiShape") == 4, "Square did not undo")
Check(M.Undo() and M.Undo() and P.Get("nameplates", rounded[1]) == true and P.Get("nameplates", "uiShape") == 1,
    "Slanted did not undo to the old Rounded switch")
Check(M.Undo() and M.Undo() and P.Get("nameplates", rounded[1]) == false, "the old Rounded switch did not undo")
Settle()
Check(plates.field:GetValue() == 1 and not plates.dot:IsShown(), "the nameplates kept an own shape after the undo")
-- The Minimap: its own Circle and Wide, and its old Map shape setting.
local map, MapShape = rows.minimap, Suite.MinimapShape
local offered = false
for _, value in ipairs(map.values) do offered = offered or value.choice ~= nil and value.choice.name == "Circle" end
if offered then
    Choose(map, "Circle")
    Check(P.Get("minimap", "shape") == MapShape.CIRCLE and P.Get("minimap", "uiShape") == 1,
        "the map's own Circle is not its Map shape")
    Check(Shows(map, "Circle") and map.dot:IsShown() and RowShows("minimap", "Circle"), "the map does not show Circle")
end
P.Set("minimap", "shape", MapShape.WIDE)
Settle()
Check(offered and Shows(map, "Wide") or map.field:GetValue() == OwnText("Wide rectangle (3:2)"),
    "the old Map shape setting does not show in the map's dropdown")
Check(not offered or RowShows("minimap", "Wide"), "the Minimap's Shape row does not show Wide")
Choose(map, "Rounded")
Check(P.Get("minimap", "shape") == MapShape.SQUARE and P.Get("minimap", "uiShape") == 3,
    "Rounded did not set the map Square again")
Check(Shows(map, "Rounded") and RowShows("minimap", "Rounded"), "the map does not show Rounded")
-- A pick another module's setting keeps from showing says why: a battle res card the user sized stays square.
local combat, KEPT = rows.combat, Tr("A battle res card you sized keeps its square art.")
Check(not TipText(combat):find(KEPT, 1, true), "Combat helpers give a reason while no battle res card is sized")
P.Set("battleRes", "borderThickness", 3)
Choose(combat, "Rounded")
Check(combat.field:GetValue() == OwnText("Mixed") and TipText(combat):find(KEPT, 1, true),
    "a Rounded the sized battle res card keeps square does not say why")
Check(M.Undo() and M.Undo() and P.Get("castEnhancements", "uiShape") == 1
    and P.Get("battleRes", "borderThickness") ~= 3, "the Combat helpers pick or the card size did not undo")
Settle()
Check(not TipText(combat):find(KEPT, 1, true), "Combat helpers kept the reason after the undo")

-- 9. The › lands on the target's Shape setting through the search's exact landing.
local landed, reveal = {}, P.PreviewInteraction.RevealDetail
P.PreviewInteraction.RevealDetail = function(page, id, key, section)
    landed[#landed + 1] = { page = page, id = id, key = key, section = section }
    return reveal(page, id, key, section)
end
-- Without the Skin's engine (this fixture has none) Skinning has no Looks: its rows' › opens the page and no more.
Check(not Suite.Skin.LoadedEngine(), "the fixture has a skin engine")
for _, id in ipairs({ "windows", "controls" }) do
    local count = #landed
    Check(M.SelectPage("suite_shapes"), "the Shapes page did not open before the " .. id .. " ›")
    Click(rows[id].link)
    Check(M.activeKey == "suite_skin" and #landed == count, "the " .. id .. " › without the Skin's engine did more than "
        .. "open Skinning")
end
Check(M.SelectPage("suite_shapes"), "the Shapes page did not open after Skinning")
-- The inspector's Shape row the › lands on is the same control (ShapeRow.lua): built here, it is caught.
local shapeData, shapeField
local ruleRow, settingsRows = P.RuleRow, P.W.SettingsRows
P.RuleRow = function(pageKey, id, rule, ...)
    local data = ruleRow(pageKey, id, rule, ...)
    if id == "nameplates" and rule.key == "uiShape" then shapeData = data end
    return data
end
P.W.SettingsRows = function(ctx, parent, spec)
    local grid = settingsRows(ctx, parent, spec)
    if shapeData and spec.rows[1] == shapeData then shapeField = grid.controls.uiShape end
    return grid
end
Click(plates.link)
P.RuleRow, P.W.SettingsRows = ruleRow, settingsRows
local hit = landed[#landed]
Check(M.activeKey == "suite_nameplates" and hit and hit.page == "suite_nameplates" and hit.id == "nameplates"
    and hit.key == "uiShape", "the nameplates' › did not land on their Shape setting")
local plateEditor = P.EditorRegistry.Module("nameplates")
Check(select(2, plateEditor.nav.Current()) == plateEditor.registry.PartOf("uiShape").key,
    "the nameplates' › did not open the part that holds their Shape setting")
Check(shapeField, "the nameplates' inspector built no Shape row")
local plateChoices = P.ShapeChoices(Shape.Target("nameplates"))
P.Set("nameplates", rounded[1], true)
Settle()
Check(plateChoices[shapeField:GetValue()].name == "Rounded"
    and P.HM.GetControlLabel(shapeField):GetTextColor() == P.ShapeOwnColor()[1],
    "the inspector's Shape row does not show an old Rounded health bar as the orange Rounded")
steps = #M.historyUndo
shapeField:SetValue(4)
shapeField._msuf2OnValueChanged(4)
Settle()
Check(P.Get("nameplates", "uiShape") == 4 and P.Get("nameplates", rounded[1]) == false and #M.historyUndo == steps + 1,
    "Slanted in the inspector did not turn the old Rounded switch off in one undo step")
Check(plateChoices[shapeField:GetValue()].name == "Slanted", "the inspector does not show its Slanted")
Check(M.Undo() and P.Get("nameplates", rounded[1]) == true and M.Undo() and P.Get("nameplates", rounded[1]) == false,
    "the inspector's pick or the old Rounded switch did not undo")
Check(M.SelectPage("suite_shapes"), "the Shapes page did not open after the nameplates")
Click(rows.loot.link)
hit = landed[#landed]
Check(hit and hit.id == "lootWindow" and hit.key == "uiShape" and hit.section == "suite_qualityOfLife_lootWindow_loot_window",
    "the loot's › did not land on the Shape setting in its section")
P.PreviewInteraction.RevealDetail = reveal

-- 10. Auras row (8.0 host with Label("auras")): listed right after frames, Pick/Choose = one step (also unchanged),
-- › hidden while CanOpen() is false.
if frames and frames.Label("auras") then
    Check(M.SelectPage("suite_shapes"), "the Shapes page did not open before section 10")
    Check(rows.auras ~= nil and list[3].target.id == "frames" and list[4].target.id == "auras",
        "the auras row is not listed directly after frames")
    local aurasRow = rows.auras
    local aurasTarget = aurasRow.target
    steps = #M.historyUndo
    Choose(aurasRow, "Rounded")
    Shape.Pass()
    Shape.Applying(ID, true)
    Settle()
    Check(P.Get(ID, "aurasShape") == 3 and #M.historyUndo == steps + 1, "auras pick did not write one undo step")
    -- MSUF moved the icons away; choosing Rounded again re-sets them in one step.
    local oldChoose, chose = aurasTarget.Choose, 0
    aurasTarget.Choose = function(self, value) chose = chose + 1 return oldChoose(self, value) end
    frames.Set("auras", "square")
    steps = #M.historyUndo
    Choose(aurasRow, "Rounded")
    aurasTarget.Choose = oldChoose
    Check(chose == 1 and #M.historyUndo == steps + 1 and frames.Get("auras") == "rounded",
        "auras unchanged re-pick did not re-set the icons through Choose in one step")
    Choose(aurasRow, "Like everything")
    Check(aurasRow.link:IsShown() == aurasTarget:CanOpen(), "auras link visibility mismatches CanOpen on live host")
    local oldCanOpen = aurasTarget.CanOpen
    aurasTarget.CanOpen = function() return false end
    aurasRow.data = nil
    M.Refresh()
    Check(not aurasRow.link:IsShown(), "auras link stayed visible while CanOpen() is false")
    aurasTarget.CanOpen = oldCanOpen
    aurasRow.data = nil
    M.Refresh()
    Check(aurasRow.link:IsShown(), "auras link did not return when CanOpen() became true")
else
    Check(rows.auras == nil, "auras row listed on a host without Label(auras)")
end

print(("suite shapes page contract passed (%d checks, %s)"):format(checks, frames and "with MSUF frames" or "without MSUF frames"))
