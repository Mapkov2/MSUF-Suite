local _, P = ...
-- The Tooltips preview's tools: the shared preview toolbar (Menu/PreviewToolbar.lua) over the
-- sample. The tab decides the sample (TooltipsPreviewHooks.lua OnScope); the Sample menu holds what
-- the tab leaves open: the kind's variant (a consumable, a mount spell, a player on a mount),
-- combat restrictions, and where the tooltip is placed. Then the layer shortcut (the fixed corner tooltip
-- moves in MSUF Edit Mode). Built once; the toolbar repaints after a paint, a selection change and a tab change.
local Tr = P.Tr
local Tools = {}
P.TooltipPreviewTools = Tools

local function VariantChoices(preview, menu)
    local Preview = P.TooltipPreview
    local kind = Preview.KindOf(Preview.SAMPLES[preview.selected])
    local list = Preview.VARIANTS[kind]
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

local function LayerState(preview)
    if not preview.kit:Selected() then return false, "Select an element in the preview first." end
    return true
end

local function UnitTools(preview)
    local stage, T = preview.stage, P.T
    preview.hint = T.Font(stage, "GameFontNormalLarge", "Click a part to change it", T.colors.title, T.EditorRole("editorSection"))
    preview.hint:SetPoint("TOPLEFT", stage, "TOPLEFT", 16, -16)
    preview.groupHint = P.PreviewGroup.Hint(stage)
    preview.groupHint:ClearAllPoints()
    preview.groupHint:SetPoint("TOPLEFT", preview.hint, "BOTTOMLEFT", 0, -2)
    preview.groupHint:SetPoint("TOPRIGHT", stage, "TOPRIGHT", -16, -38)
    preview.groupHint:SetJustifyH("LEFT")
    preview.showMe = T.Font(stage, "GameFontHighlightSmall", "Show me", T.colors.text)
    preview.showMe:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", 12, 16)
    local previous = preview.showMe
    preview.chips = {}
    for i, choice in ipairs(P.TooltipPreview.UnitChoices) do
        local button = T.Button(stage, choice[1], choice[3], 26)
        P.HM.SkipHistoryCheckpoint(button)
        button:SetPoint("LEFT", previous, "RIGHT", 6, 0)
        button:SetScript("OnClick", function()
            if P.Combat() or not button:IsVisible() then return end
            P.TooltipPreview.SelectSample(preview, choice[2], true)
        end)
        previous, preview.chips[i] = button, button
    end
    local snap = T.Button(stage, "Snap on", 84, 24)
    P.HM.SkipHistoryCheckpoint(snap)
    snap:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -12, 10)
    local function Caption() P.SetButtonText(snap, Tr(P.PreviewSnap.Enabled() and "Snap on" or "Snap off")) end
    snap:SetScript("OnShow", Caption)
    snap:SetScript("OnClick", function()
        if P.Combat() or not snap:IsVisible() then return end
        P.PreviewSnap.SetEnabled(not P.PreviewSnap.Enabled())
        Caption()
    end)
    preview.snap = snap
end

function Tools.Build(preview)
    if not preview.chips then UnitTools(preview) end
    local Preview = P.TooltipPreview
    preview.viewZoom = P.PreviewToolbar.NewZoom(function()
        P.TooltipPreviewLayout.Place(preview)
        preview.toolbar:Refresh()
    end)
    preview.stage:SetClipsChildren(true)
    P.PreviewCanvas.BindView(preview.viewZoom, preview.stage):Handles(preview.kit)
    local actions = {
        -- Tooltip parts have no layer setting (Blizzard orders them), so MSUF's layer overview has nothing to
        -- list: only an older host gets this stack picker.
        { id = "layer", icon = "layer", tip = "Parts stacked with the selected element; click one to select it.",
            shown = function() return P.HM.LayerShortcut == nil end,
            layer = function() return not P.Combat() and P.TooltipsPage.LayerOptions(preview) or nil end,
            state = function() return LayerState(preview) end },
    }
    for _, action in ipairs(preview.viewZoom.actions) do actions[#actions + 1] = action end
    local bar = P.PreviewToolbar.New(preview.root, {
        page = "suite_tooltips",
        sample = { tip = "Choose what the sample shows: its variant, combat restrictions and where it is placed.",
            menu = function(menu) FillMenu(preview, menu) end,
            active = function() return preview.restricted == true or Preview.IsVariant(preview.selected) end },
        actions = actions,
        onHeight = function()
            if not preview.placing then P.TooltipPreviewLayout.Place(preview) end
        end,
    })
    preview.toolbar = bar
end
