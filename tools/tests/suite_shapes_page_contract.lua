-- STYLE > Shapes (Pages/Shapes/Shapes.lua) on the real Menu2 of a host:
--   1. the page opens and builds its three family tiles, Corner size and Slant lean, and one "Where it shows" row per
--      target; MSUF's frames row only on a host that hands out frame shapes (8.0), none without (7.0);
--   2. a family tile writes the family in one undo step "Shapes, Whole UI: <family>", is marked, renames the preview
--      and undoes; Slant lean is grey unless the family is Slanted;
--   3. a target's orange "Own: X" chip is made once it keeps its own shape and a click resets it in one undo step;
--      the preview draws an own target in the family its row names (an old own setting too), MSUF's unit frame bars
--      in their part's shape (8.0), and puts an orange dot on each target with its own shape;
--   4. Skinning's Shape row link names the family the windows draw; 5. MSUF's row opens its Frame shape page (8.0);
--   6. MSUF's Frame shape page gets one follow line source (8.0; none on 7.0): its text says whether MSUF's frames
--      follow the page, and a click opens STYLE > Shapes;
--   7. a window target kept rounded by Skinning's Round all windows: its Own chip opens Skinning, with no undo step.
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
Check(page.built and #page.rows == 3, "the look column did not build its three rows")
local tiles, groups, list = page.rows[1].items, page.rows[2].items, page.rows[3].items
Check(#tiles == 3 and #groups == 2, "family tiles or the Corner size / Slant lean groups are missing")
local frames = Suite.HostBridge.FrameShapes()
local targets, coreRow = Shape.Targets(), nil
Check(#list == #targets, "Where it shows does not list every target")
for _, row in ipairs(list) do
    if row.target.id == "frames" then coreRow = row end
end
Check((coreRow ~= nil) == (frames ~= nil), "MSUF's frames row does not follow the host's frame shapes")
Check(tiles[1].selected and P.Get(ID, "family") == 1, "Square is not marked on a fresh profile")
Check(groups[2]:GetAlpha() < 1, "Slant lean is not grey while the shape is Square")
Check(ui.preview.text:GetText() == Tr("Your UI with %s"):format(Tr("Square")), "the preview is not named after Square")
for _, row in ipairs(list) do
    Check(row.own == nil or row.target:IsOwn(), "the " .. row.target.id .. " row made its Own chip before it had a shape of its own")
end
local scene = ui.preview.scene
local function PieceOf(target)
    for _, piece in ipairs(scene.pieces) do
        if piece.target == target then return piece end
    end
end

-- 2. A family tile: one undo step over the Suite and MSUF's frames.
local steps = #M.historyUndo
Click(tiles[2])
Settle()
Check(P.Get(ID, "family") == 2 and #M.historyUndo == steps + 1, "Rounded did not write one undo step")
Check(M.historyUndo[#M.historyUndo].label == Tr("%s: %s"):format(Tr("Shapes, Whole UI"), Tr("Rounded")),
    "the step is not named Shapes, Whole UI: Rounded: " .. tostring(M.historyUndo[#M.historyUndo].label))
Check(tiles[2].selected and not tiles[1].selected, "Rounded is not marked")
Check(ui.preview.text:GetText() == Tr("Your UI with %s"):format(Tr("Rounded")), "the preview kept its old name")
if frames then
    for _, part in ipairs(frames.Parts()) do
        Check(frames.Get(part) == "rounded", "MSUF's " .. part .. " did not follow the new shape")
    end
end
Click(tiles[3])
Settle()
Check(groups[2]:GetAlpha() == 1, "Slant lean stays grey while the shape is Slanted")
Check(M.Undo() and M.Undo() and P.Get(ID, "family") == 1, "the tiles did not undo")
Settle()
Check(tiles[1].selected, "Undo did not mark Square again")
if frames then
    for _, part in ipairs(frames.Parts()) do Check(frames.Get(part) == "square", "Undo left MSUF's " .. part .. " shaped") end
end

-- 3. An own shape and its reset.
local windows
for _, row in ipairs(list) do
    if row.target.id == "windows" then windows = row end
end
Check(P.Set(ID, "windowsShape", 3), "could not give the windows their own shape")
Settle()
Check(windows.own:IsShown() and windows.own.text:GetText() == Tr("Own: %s"):format(Tr("Rounded")),
    "the windows row shows no orange Own chip")
steps = #M.historyUndo
Click(windows.own)
Settle()
Check(P.Get(ID, "windowsShape") == 1 and #M.historyUndo == steps + 1, "the Own chip did not reset in one undo step")
Check(not windows.own:IsShown() and windows.state:IsShown(), "the windows row still shows its own shape")
Check(M.Undo() and P.Get(ID, "windowsShape") == 3, "the reset did not undo")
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
if coreRow then
    local part, bar = frames.Parts()[1], PieceOf("frames")
    Check(FollowLine() == "Follows Shapes: Square", "MSUF's follow line: " .. tostring(FollowLine()))
    frames.Set(part, "slanted", 2, 1)
    Settle()
    Check(coreRow.own:IsShown(), "MSUF's row does not show a part with its own shape")
    Check(FollowLine() == "Own shape (Shapes: Square)", "MSUF's own-shape line: " .. tostring(FollowLine()))
    Check(bar.part == part and bar.material ~= nil and bar.material == Suite.ShapeArt.BarMaterial("slanted", nil, 1),
        "the preview's unit frame bar does not draw MSUF's slanted " .. part)
    Check(PieceOf("nameplates").material == nil and scene.dots.frames:IsShown() and not scene.dots.nameplates:IsShown(),
        "the preview's nameplates followed MSUF's part, or MSUF's frames have no dot")
    Click(coreRow.own)
    Settle()
    Check(frames.Get(part) == "square" and not coreRow.own:IsShown(), "MSUF's row did not reset its parts")
    Check(FollowLine() == "Follows Shapes: Square", "MSUF's line did not follow again after the reset")
    Check(bar.material == nil and not scene.dots.frames:IsShown(), "the preview's unit frame bar kept MSUF's old part shape")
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
-- 7. Round all windows is the Skin's switch for every window: the bags' Own chip opens Skinning and writes nothing.
local roundedBySkin = Shape.RoundedBySkin
Shape.RoundedBySkin = function(id) return id == "bags" end
Check(M.SelectPage("suite_shapes"), "the Shapes page did not open again")
local bags
for _, row in ipairs(P.ShapesPage.ui.looks.rows[3].items) do
    if row.target.id == "bags" then bags = row end
end
P.Refresh()
Settle()
Check(bags.own and bags.own:IsShown() and bags.own.text:GetText() == Tr("Own: %s"):format(Tr("Rounded")),
    "the bags row shows no Own chip for Round all windows")
steps = #M.historyUndo
Click(bags.own)
Check(M.activeKey == "suite_skin" and #M.historyUndo == steps, "the bags' Own chip did not open Skinning without a step")
Shape.RoundedBySkin = roundedBySkin
print(("suite shapes page contract passed (%d checks, %s)"):format(checks, frames and "with MSUF frames" or "without MSUF frames"))
