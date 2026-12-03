local _, P = ...
-- The loot roll preview as an element editor (owner rules 2026-12-01): a true
-- preview of what the profile turns on, no preview-only layers. Every painted
-- part of a sample row is a target: a click selects its element (outline in
-- every row, X/Y in the selection bar, its size fields and resize grips,
-- LootRollPreviewProperties.lua); a drag or the arrow keys move it. The rows
-- select the whole window (width and row height grips). The countdown runs
-- live through one throttled driver (Menu/PreviewMotion.lua).
local Editor = {}
P.LootRollPreviewEditor = Editor
local S, HM, Move = P.S, P.HM, P.LootRollPreviewMove
local ID = "lootRolls"
-- { target key, label, frame level above the rows }
local LAYERS = {
    { "rows", "Loot roll window", 0 },
    { "icon", "Icon", 2 },
    { "name", "Name", 3 },
    { "details", "Details", 3 },
    { "result", "Result", 3 },
    { "timer", "Countdown", 3 },
    { "buttons", "Buttons", 4 },
    { "counts", "Roll counts", 6 },
}
local BY_KEY = {}
for _, layer in ipairs(LAYERS) do BY_KEY[layer[1]] = layer end
Editor.Layers = LAYERS

-- A plain button until the move controller enrolls it out of combat: mouse,
-- clicks, drag and keys are all set there. element: the offsets a drag
-- writes (nil: the rows, which select the window and never move).
local function NewTarget(editor, host, layer, element)
    local target = CreateFrame("Button", nil, host)
    target.editor, target.layer, target.element = editor, layer, element and Move.Elements[element]
    target._label = target.element and target.element.label or layer[2]
    target:SetFrameLevel(host:GetFrameLevel() + 30 + layer[3])
    target:Hide()
    HM.SkipHistoryCheckpoint(target)
    editor.targets[#editor.targets + 1] = target
    local group = editor.byElement[element or "rows"]
    group[#group + 1] = target
    return target
end

local function RowTargets(editor, host, index)
    local set = editor.rows[index]
    if set then return set end
    set = { buttons = {}, counts = {}, rows = NewTarget(editor, host, BY_KEY.rows) }
    for _, key in ipairs({ "icon", "name", "details", "result" }) do set[key] = NewTarget(editor, host, BY_KEY[key], key) end
    set.timer = NewTarget(editor, host, BY_KEY.timer, "timer")
    set.remaining = NewTarget(editor, host, BY_KEY.timer, "remaining")
    editor.rows[index] = set
    return set
end

-- A roll count moves with its buttons.
local function ActionTargets(editor, host, set, index)
    local button = set.buttons[index]
    if not button then
        button = NewTarget(editor, host, BY_KEY.buttons, "buttons")
        set.buttons[index] = button
        set.counts[index] = NewTarget(editor, host, BY_KEY.counts, "buttons")
    end
    return button, set.counts[index]
end

-- A target follows its painted region and exists only while that region does.
-- source: the painted region whose size the grips read (LootRollPreviewProperties).
local function Place(target, region, shown)
    target.source = region
    if region and target.region ~= region then
        target:ClearAllPoints()
        target:SetAllPoints(region)
        target.region = region
    end
    target:SetShown(region and shown == true or false)
end

local function PlaceText(target, region, shown)
    target.source = region
    shown = shown and region:IsShown() and (region:GetText() or "") ~= ""
    if shown then
        local width = math.min(region:GetStringWidth() or 0, region:GetWidth() or 0)
        target:ClearAllPoints()
        target:SetPoint("LEFT", region, "LEFT", -2, 0)
        target:SetSize(math.max(12, width + 4), math.max(10, (region:GetHeight() or 0) + 4))
        target.region = nil
    end
    target:SetShown(shown == true)
end

local function PlaceTimer(target, bar, shown)
    target.source = bar
    if target.region ~= bar then
        target:ClearAllPoints()
        target:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, -2)
        target:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, -2)
        target:SetHeight(7)
        target.region = bar
    end
    target:SetShown(shown and bar:IsShown())
end

local function BindRow(editor, host, index, row)
    local set, shown = RowTargets(editor, host, index), row and row.frame:IsShown()
    if not shown then
        for key, target in pairs(set) do if key ~= "buttons" and key ~= "counts" then target:Hide() end end
    else
        Place(set.rows, row.frame, true)
        Place(set.icon, row.item, row.item:IsShown())
        PlaceText(set.name, row.name, true)
        PlaceText(set.details, row.details, true)
        PlaceText(set.result, row.status, true)
        PlaceTimer(set.timer, row.timer, true)
        Place(set.remaining, row.remaining, row.remaining:IsShown())
    end
    for slot = 1, math.max(#set.buttons, shown and #row.actions or 0) do
        local action = shown and row.actions[slot]
        local button, count = ActionTargets(editor, host, set, slot)
        Place(button, action and action.button, action and action.button:IsShown())
        Place(count, action and action.backdrop, action and action.button:IsShown() and action.count:IsShown())
        count.source = action and action.button
    end
end

-- The game counts a roll down: the sample's countdown runs and starts again
-- (S.TickLootRollPreview), only while the preview shows and out of combat.
local function Animate(editor)
    local ui = editor.ui
    if not S.TickLootRollPreview then return end
    if not editor.motion then
        editor.motion = P.PreviewMotion.New(ui.stage, { fps = 10, paused = function() return ui.lootTest == true end })
    end
    editor.motion:Track("countdown", function() return S.TickLootRollPreview(ui.stage, GetTime()) end)
    editor.motion:Refresh()
end

function Editor.Build(ui, parent, y, width)
    local editor = { ui = ui, rows = {}, targets = {}, byElement = { rows = {} } }
    for id in pairs(Move.Elements) do editor.byElement[id] = {} end
    ui.lootEditor = editor
    y = Move.Build(editor, parent, y, width)
    y = P.LootRollPreviewProperties.Build(editor, parent, y, width)
    ui.Paint()
    return y
end

-- Runs after every paint of the sample rows: fit the targets to what is
-- drawn. Rows past the painted count drop theirs, and in combat no target
-- shows (nothing selects or moves until it ends).
function Editor.Bind(ui, view)
    local editor = ui.lootEditor
    if not editor or not view or not view.rows then return end
    local host, combat = view.host, P.Combat()
    for index = 1, math.max(#editor.rows, view.viewCount or 0) do
        local row = index <= (view.viewCount or 0) and view.rows[index] or nil
        BindRow(editor, host, index, not combat and row or nil)
    end
    Move.Bind(editor, view)
    Move.Light(editor)
    P.LootRollPreviewProperties.Attach(editor)
    Animate(editor)
end
