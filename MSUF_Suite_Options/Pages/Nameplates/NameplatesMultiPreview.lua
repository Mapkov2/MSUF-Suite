local _, P = ...
-- Every plate type at once, the preview of the All nameplates tab (NameplatesWorkspace, NameplatesLooks): the
-- target with its cast and debuffs, two enemies, an enemy player, a neutral, a friendly player and a friendly NPC,
-- each with its label. A click on a plate or its label opens that plate type's tab. The look cards draw their small
-- plates with the same display-only editors (Multi.Editor, Multi.Plate).
local Multi = {}
P.NameplatesMultiPreview = Multi
local WIDTH, HEIGHT, COLUMN = 660, 720, 165
local SAMPLES = {
    { label = "Enemy, your target", side = "enemy", scope = "enemy", role = 4, health = 53, cast = true, target = true,
        auras = true, x = 0, y = 258 },
    { label = "Enemy", side = "enemy", scope = "enemy", role = 2, health = 81, x = -COLUMN, y = 90 },
    { label = "Enemy, another mob", side = "enemy", scope = "enemy", role = 1, health = 36, x = COLUMN, y = 90 },
    { label = "Enemy player", side = "enemy", scope = "enemy", player = true, health = 70, x = -COLUMN, y = -60 },
    { label = "Neutral", side = "enemy", scope = "neutral", role = 8, health = 100, x = COLUMN, y = -60 },
    { label = "Friendly", side = "friendly", scope = "friendly", health = 83, x = -COLUMN, y = -210 },
    { label = "Friendly NPC", side = "friendly", scope = "friendlyNpc", health = 100, x = COLUMN, y = -210 },
}
Multi.SAMPLES = SAMPLES

local function BindStatic(_, handle)
    handle:EnableMouse(false)
    handle:EnableMouseWheel(false)
end

local function LayerOn(editor, key)
    return key ~= "guides" and P.NameplatesEditorLayers.On(editor, key)
end

-- A display-only editor over the page's editor ui: its own stage, cells, renderers and bar cache, and the sample
-- facts of info (one of SAMPLES or a card's). The ordinary sample owns all painters and geometry; these never take
-- the editor's selected-part states, hover or sample switches.
function Multi.Editor(ui, stage, info)
    return setmetatable({ stage = stage, sampleCells = {}, renderers = {}, sceneBars = {}, layers = ui.layers,
        isGroupSample = true, sampleKind = info.side, scope = info.scope, Bind = BindStatic, LayerOn = LayerOn,
        enemyPlayer = info.player == true, friendlyElite = info.scope == "friendlyNpc", friendlyOutsider = false,
        statusSample = false, allStatusSamples = false, statusOffsetSample = false,
        castSample = false, interruptedSample = false, castingSample = info.cast == true, questSample = false,
        textSample = false, auraSample = info.auras == true,
        targetSample = info.target == true, focusSample = false, aggroSample = false, highlightSample = false,
        raidMarked = false, raidIndex = 8, softTargetSample = false, uninterruptible = false,
        stateOverride = false, mouseoverSample = false, hoverHealth = false, opacitySample = false,
        previewRole = info.role, previewRoleSource = P.Get("nameplates", "enemyPreviewRole"),
    }, { __index = ui })
end

-- One plate of an editor from Multi.Editor, centered at x, y of its stage.
function Multi.Plate(editor, info, x, y)
    local sample = P.NameplatesPreview.Sample(editor, info.side, 0)
    sample.baseHealth, sample.state.health, sample.state.cast = info.health, info.health, info.cast == true
    sample.castProgress:SetValue(57)
    sample.cell:ClearAllPoints()
    sample.cell:SetPoint("CENTER", editor.stage, "CENTER", x or 0, y or 0)
    return sample
end

-- Paints the plates of one editor (between the page's State.BeginPaint and EndPaint, or in State.PaintWith).
function Multi.Render(editor, sample)
    for scope in pairs(editor.sceneBars) do editor.sceneBars[scope] = nil end
    editor.previewRoleSource = P.Get("nameplates", "enemyPreviewRole")
    P.NameplatesPreview.Render(editor, sample)
end

local function Open(scope)
    if not P.Combat() then P.NameplatesWorkspace.Open(scope) end
end

local function Build(ui)
    local frame = CreateFrame("Frame", nil, ui.stage)
    P.Suite.PixelLayoutRegion(frame)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", ui.stage, "CENTER", 0, 0)
    local group = { frame = frame, samples = {} }
    for index, info in ipairs(SAMPLES) do
        local editor = Multi.Editor(ui, frame, info)
        local sample = Multi.Plate(editor, info, info.x, info.y)
        local label = P.T.Button(frame, info.label, 150, 22)
        label:SetPoint("BOTTOM", sample.cell, "TOP", 0, -23)
        label:SetScript("OnClick", function() Open(info.scope) end)
        -- The whole plate opens its tab too.
        local hit = CreateFrame("Button", nil, frame)
        hit:SetAllPoints(sample.cell)
        hit:SetFrameLevel(sample.cell:GetFrameLevel() + 20)
        hit:SetScript("OnClick", function() Open(info.scope) end)
        group.samples[index] = { editor = editor, sample = sample, button = label, hit = hit }
    end
    local hint = P.T.Font(frame, "GameFontHighlight", "", P.T.colors.text)
    hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -4)
    P.SetTranslatedText(hint, P.Tr("Click a nameplate to change only that kind"))
    group.hint = hint
    ui.groupPreview = group
    return group
end

function Multi.Set(ui, enabled)
    enabled = enabled == true
    if ui.groupPreviewEnabled == enabled then return end
    ui:CancelDrag()
    ui:Select(nil)
    if enabled then
        ui.singlePreviewView = { zoom = ui.zoom, x = ui.panX, y = ui.panY, fit = ui.fitMode }
        ui.zoom, ui.panX, ui.panY, ui.fitMode = 1, 0, 0, nil
    elseif ui.singlePreviewView then
        local view = ui.singlePreviewView
        ui.zoom, ui.panX, ui.panY, ui.fitMode = view.zoom, view.x, view.y, view.fit
        ui.singlePreviewView = nil
    end
    ui.groupPreviewEnabled = enabled
    ui:Layout()
    ui:Paint()
    if not enabled then P.NameplatesWorkspace.LeftAll() end
end

-- All plate types while the All nameplates tab shows; a tab, a plate click or a jump to a setting returns to the
-- editor (Multi.Set false).
function Multi.Paint(ui)
    local active = ui.groupPreviewEnabled
    if not active then
        if ui.groupPreview then ui.groupPreview.frame:Hide() end
        return false
    end
    local group = ui.groupPreview or Build(ui)
    for _, cell in pairs(ui.sampleCells) do cell:Hide() end
    group.frame:SetScale(math.max(.05, math.min(1,
        (ui.canvas:GetWidth() - 24) / WIDTH, (ui.canvas:GetHeight() - 32) / HEIGHT)))
    group.frame:Show()
    for _, record in ipairs(group.samples) do
        record.button:SetAlpha(ui.scope == record.editor.scope and 1 or 0.8)
        Multi.Render(record.editor, record.sample)
    end
    -- The look column beside it: marks, and its pictures after a write.
    if ui.looksPage then ui.looksPage:Refresh() end
    return true
end
