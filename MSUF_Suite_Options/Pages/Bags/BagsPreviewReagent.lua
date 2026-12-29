local _, P = ...
-- The reagent bag's own window in the Bags sample (owner rule: every active
-- element is visible in the preview). While the reagent bag is no part of the
-- bag window (MSUF_Suite_Bags/ReagentInventory.lua Enabled is false: the
-- Blizzard grid, or a Suite view without the merge and the one-bag views),
-- Blizzard's reagent bag frame shows in the Suite's single-bag look
-- (BagWindow.lua StyleWindow, not combined; BagCaption.lua: the close cell)
-- left of the bag window, bottoms aligned, 8 apart (BagWindow.lua: the panel's
-- companion anchor). Its slots fill from the bottom right with the reagent
-- samples (MSUF_Suite_Bags/Preview.lua reagentItems); it shares the bag
-- window's scale, so the pair fits the pane's height budget
-- (BagsPreview.lua Geometry). A click on the window selects the Reagent bag
-- window part, whose screen position stays an Edit Mode move with exact
-- numbers in the selection bar (BagsPreviewFields); a click on a slot selects
-- the slot's part (BagsPreview.lua SlotPart). Built on its first showing;
-- painted with the sample (nothing runs per frame).
local K, Tr = P.PreviewCanvas, P.Tr
local Reagent = {}
P.BagsPreviewReagent = Reagent
local GAP, COLUMNS, SLOTS, PITCH = 8, 4, 16, 42
local TOP, BOTTOM = 50, 10
local WIDTH = COLUMNS * PITCH - 5 + 15
local HEIGHT = SLOTS / COLUMNS * PITCH - 5 + TOP + BOTTOM
local EMPTY = {}
local CLOSE = { "close" }

-- The room the reagent window takes left of the bag window (gap included) and
-- its height; 0, 0 while the runtime merges the reagent bag (S.BagsReagentMerged).
function Reagent.Size(c, bank)
    if bank or P.S.BagsReagentMerged(c) then return 0, 0 end
    return WIDTH + GAP, HEIGHT
end

local function Build(ui, preview)
    local kit = preview.kit
    local frame = kit.Guide(K.Button(preview.stage, 0, 0, WIDTH, HEIGHT, function() ui:Focus("reagentWindow") end))
    local sample = { frame = frame, chrome = kit.Chrome(frame, WIDTH, true), caption = kit.Caption(frame, CLOSE) }
    sample.title = K.Text(frame, "", 12, -10, WIDTH - 44)
    P.SetTranslatedText(sample.title, Tr("Reagent bag"))
    sample.slots = kit.BottomRightSlots(frame, SLOTS, COLUMNS, BOTTOM)
    return sample
end

-- After BagsPreview.lua Geometry placed the bag window (preview.reagentScale: shown at that scale).
function Reagent.Paint(ui, preview, c)
    local sample, scale = preview.reagent, preview.reagentScale
    if not scale then
        if sample then sample.frame:Hide() end
        return
    end
    sample = sample or Build(ui, preview)
    preview.reagent = sample
    local frame = sample.frame
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMRIGHT", preview.window, "BOTTOMLEFT", -GAP, 0)
    frame:Show()
    P.S.BagsPaintPreviewWindow(sample.chrome, c)
    local items = preview.snapshot.reagentItems or EMPTY
    for index, slot in ipairs(sample.slots) do
        if items[index] then preview.kit.PaintItem(slot, items[index], c, false, false) else preview.kit.PaintEmpty(slot, c) end
    end
end
