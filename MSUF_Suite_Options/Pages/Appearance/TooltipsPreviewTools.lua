local _, P = ...
-- The Tooltips preview's tools: the shared preview toolbar (Menu/PreviewToolbar.lua) over the
-- sample. The tab decides the sample (TooltipsPreviewHooks.lua OnScope); the Sample menu holds what
-- the tab leaves open: the kind's variant (a consumable, a mount spell, a player on a mount),
-- combat restrictions, and where the tooltip is placed. Then the layer shortcut and, on All
-- tooltips, Move in Edit Mode for the fixed corner. Built once; the toolbar repaints after a paint,
-- a selection change and a tab change.
local M, Tr = P.M, P.Tr
local Tools = {}
P.TooltipPreviewTools = Tools
local ALL_SCOPE, DETAILS, FIXED_CORNER = "all", "tooltipDetails", 3

local function VariantChoices(preview, menu)
    local Preview = P.TooltipPreview
    local kind = Preview.KindOf(Preview.SAMPLES[preview.selected])
    local list = P.Suite.Client.modernEquipment and Preview.VARIANTS[kind]
    if not list then return false end
    for _, index in ipairs(list) do
        menu:CreateRadio(Tr(Preview.SAMPLES[index].label), function(value) return preview.selected == value end,
            function(value) Preview.SelectSample(preview, value, kind == "unit") end, index)
    end
    return true
end

local function SourceChoices(preview, menu)
    local Position = P.TooltipPositionPreview
    local sources = Position.SourcesOf(P.TooltipKinds.Current())
    if #sources < 2 then return end
    menu:CreateDivider()
    menu:CreateTitle(Tr("Position"))
    for _, source in ipairs(sources) do
        menu:CreateRadio(Tr(Position.SourceLabel(source)), function(value) return preview.positionSource == value end,
            function(value) Position.SelectSource(preview, value) end, source)
    end
end

local function FillMenu(preview, menu)
    local Preview = P.TooltipPreview
    if VariantChoices(preview, menu) then menu:CreateDivider() end
    menu:CreateCheckbox(Tr("Combat restrictions"), function() return preview.restricted == true end,
        function() Preview.SetScenario(preview, preview.restricted and "normal" or "restricted") end)
    SourceChoices(preview, menu)
end

-- MSUF Edit Mode moves the fixed screen corner tooltip, while that is the general anchor.
local function FixedCorner()
    return not P.Combat() and P.Available(DETAILS) == true and P.Get(DETAILS, "enabled") == true
        and P.Get(DETAILS, "anchor") == FIXED_CORNER
end

local function LayerState(preview)
    if not preview.kit:Selected() then return false, "Select an element in the preview first." end
    return true
end

local function MoveState()
    if FixedCorner() then return true end
    return false, "Needs \"Fixed screen corner\" as the general tooltip anchor."
end

local function MoveTooltip()
    if FixedCorner() then P.MoveOnScreen(DETAILS, "tooltip") end
end

local function MoveMeta()
    local section = P.EditorRegistry.Get("tooltipAppearance").SectionId("position", "default")
    return P.Meta("suite_tooltips", DETAILS, "editor.move", "action", section)
end

-- The native tooltip mover is also available when the optional sample engine is unloaded.
function Tools.MoveSpec()
    return { page = "suite_tooltips", module = DETAILS, buttons = {
        { id = "move", label = "Move in Edit Mode", click = MoveTooltip, enabled = FixedCorner,
            shown = function() return P.TooltipKinds.Current() == ALL_SCOPE end, meta = MoveMeta() } } }
end

function Tools.Build(preview)
    local Preview = P.TooltipPreview
    preview.viewZoom = P.PreviewToolbar.NewZoom(function()
        P.TooltipPreviewLayout.Place(preview)
        preview.toolbar:Refresh()
    end)
    local actions = {
        -- Tooltip parts have no layer setting (Blizzard orders them), so MSUF's layer overview has nothing to
        -- list: only an older host gets this stack picker.
        { id = "layer", icon = "layer", tip = "Parts stacked with the selected element; click one to select it.",
            shown = function() return P.HM.LayerShortcut == nil end,
            layer = function() return not P.Combat() and P.TooltipsPage.LayerOptions(preview) or nil end,
            state = function() return LayerState(preview) end },
        { id = "move", label = "Move in Edit Mode", shown = function() return P.TooltipKinds.Current() == ALL_SCOPE end,
            run = MoveTooltip,
            state = MoveState },
    }
    for _, action in ipairs(preview.viewZoom.actions) do actions[#actions + 1] = action end
    local bar = P.PreviewToolbar.New(preview.root, {
        sample = { tip = "Choose what the sample shows: its variant, combat restrictions and where it is placed.",
            menu = function(menu) FillMenu(preview, menu) end,
            active = function() return preview.restricted == true or Preview.IsVariant(preview.selected) end },
        actions = actions,
        onHeight = function()
            if not preview.placing then P.TooltipPreviewLayout.Place(preview) end
        end,
    })
    preview.toolbar = bar
    -- Move in Edit Mode keeps its search identity (the old button was a row of the Default position part).
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(bar.actions.move, MoveMeta(), "Move in Edit Mode", "button")
    end
end
