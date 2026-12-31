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
        auras = true, x = 0, y = 221 },
    { label = "Enemy", side = "enemy", scope = "enemy", role = 2, auras = true, health = 81, x = -COLUMN, y = 90 },
    { label = "Enemy, another mob", side = "enemy", scope = "enemy", role = 1, auras = true, health = 36, x = COLUMN, y = 90 },
    { label = "Enemy player", side = "enemy", scope = "enemy", player = true, auras = true, health = 70, x = -COLUMN, y = -60 },
    { label = "Neutral", side = "enemy", scope = "neutral", role = 8, health = 100, x = COLUMN, y = -60 },
    { label = "Friendly", side = "friendly", scope = "friendly", health = 83, x = -COLUMN, y = -210 },
    { label = "Friendly NPC", side = "friendly", scope = "friendlyNpc", health = 100, x = COLUMN, y = -210 },
}
Multi.SAMPLES = SAMPLES

local PEERS = {
    { "Thrynn", -80, -66, 0.96, 0.55, 0.73 },
    { "Sylvia", 0, -94, 0.67, 0.83, 0.45 },
    { "Kazzara", 80, -66, 1, 0.49, 0.04 },
}

function Multi.FriendlyNames(editor, s)
    local m = s.metrics
    local visible = not m.friendlyNPC and not m.skinDisabled and s.name:IsShown()
    local shown = visible and m.namesOnly and not editor.compact
    if shown and not s.peers then
        s.peers = {}
        for i, peer in ipairs(PEERS) do
            local label = s.cell:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            P.SetTranslatedText(label, peer[1])
            label:SetPoint("CENTER", s.cell, "CENTER", peer[2], peer[3])
            s.peers[i] = label
        end
    end
    local classes = visible and m.view.friendlyNameClassColor == 2 and not m.view.friendlyNameColorEnabled
    local r, g, b, a
    -- The same label can also be painted while hidden or showing a friendly NPC.
    if not m.skinDisabled and (m.friendlyNPC or classes or m.nameHasColor) then
        s.nameTinted = true
        if classes then
            s.nameText:SetTextColor(0.25, 0.78, 0.92, 1)
        elseif shown then
            r, g, b, a = s.nameText:GetTextColor()
        end
    elseif visible then
        r, g, b, a = 1, 1, 1, 1
        if s.nameTinted then
            s.nameText:SetTextColor(r, g, b, a)
            s.nameTinted = nil
        end
    end
    if not s.peers then return end
    local font, size, flags
    if shown then font, size, flags = s.nameText:GetFont() end
    for i, label in ipairs(s.peers) do
        label:SetShown(shown)
        if shown and font and size then label:SetFont(font, math.max(8, size * .72), flags) end
        if classes then label:SetTextColor(unpack(PEERS[i], 4))
        elseif shown then label:SetTextColor(r, g, b, a) end
    end
end

local function BindStatic(_, handle)
    handle:EnableMouse(false)
    handle:EnableMouseWheel(false)
end

-- Group samples keep the aura anchors. BuildAurasAndPower skips icons on the permanently hidden rows.
local function LayerOn(editor, key)
    if key == "guides" or key == "enemyPower" or key == "castTarget" or key == "buffs" or key == "controlAura" then
        return false
    end
    if key == "auras" and not editor.auraSample then return false end
    return P.NameplatesEditorLayers.On(editor, key)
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
        textSample = false, auraSample = info.auras and "Auras" or false,
        targetSample = info.target == true, focusSample = false, aggroSample = false, highlightSample = false,
        raidMarked = false, raidIndex = 8, softTargetSample = false, uninterruptible = false,
        stateOverride = false, mouseoverSample = false, hoverHealth = false, opacitySample = false, editFullPlate = false,
        previewRole = info.role, previewRoleSource = P.Get("nameplates", "enemyPreviewRole"),
    }, { __index = ui })
end

-- One plate of an editor from Multi.Editor, centered at x, y of its stage.
function Multi.Plate(editor, info, x, y)
    local sample = P.NameplatesPreview.Sample(editor, info.side, 0)
    sample.baseHealth, sample.state.health, sample.state.cast = info.health, info.health, info.cast == true
    if sample.castProgress then sample.castProgress:SetValue(57) end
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

local function Open(ui, info)
    if P.Combat() then return end
    P.NameplatesWorkspace.PickTab(info.scope)
    if info.scope == "enemy" and ui.enemyPlayer ~= (info.player == true) then
        ui.enemyPlayer = info.player == true
        ui:Paint()
    end
end

local function Build(ui)
    local frame = CreateFrame("Frame", nil, ui.stage)
    P.Suite.PixelLayoutRegion(frame)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", ui.stage, "CENTER", 0, 0)
    local group = { frame = frame, samples = {} }
    local hint = P.T.Font(ui.canvas, "GameFontHighlight", "", P.T.colors.text, P.T.EditorRole("editorLabel", "card"))
    hint:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", 12, -12)
    hint:SetJustifyH("LEFT")
    P.SetTranslatedText(hint, P.Tr("Click a nameplate to change only that kind"))
    group.hint = hint
    ui.groupPreview = group
    return group
end

function Multi.Set(ui, enabled)
    enabled = enabled == true
    if ui.groupPreviewEnabled == enabled then return end
    ui:CancelDrag(true)
    ui:Select(nil)
    if enabled then
        ui.singlePreviewView = { zoom = ui.zoom, x = ui.panX, y = ui.panY, fit = ui.fitMode }
        ui.zoom, ui.panX, ui.panY, ui.fitMode = 1, 0, 0, nil
    elseif ui.singlePreviewView then
        local view = ui.singlePreviewView
        ui.zoom, ui.panX, ui.panY, ui.fitMode = view.zoom, view.x, view.y, view.fit
        ui.singlePreviewView = nil
    end
    ui.groupAnimating = false
    ui.groupPreviewEnabled = enabled
    if ui.looksPage then ui.looksPage.active = enabled end
    if not enabled then ui:EnsureSample(ui.sampleKind) end
    ui:Layout()
    ui:Paint()
    if not enabled then P.NameplatesWorkspace.LeftAll() end
end

local function PaintPlate(ui, record)
    if record.editor.targetSample then record.sample.overviewAnimating = ui.groupAnimating end
    record.button:SetAlpha(ui.scope == record.editor.scope and 1 or 0.8)
    Multi.Render(record.editor, record.sample)
    if record.editor.targetSample then
        local s = record.sample
        s.cell:SetScale(1.45)
        s.cell:SetPoint("CENTER", ui.groupPreview.frame, "CENTER", 0, SAMPLES[1].y / 1.45)
        if s.bar:IsShown() and s.healthText:IsShown() and s.name:IsShown() then
            s.value:SetText(s.state.health .. "%")
            s.value:SetJustifyH("LEFT")
            s.healthText:ClearAllPoints()
            s.healthText:SetPoint("BOTTOMLEFT", s.bar, "TOPLEFT", 0, 2)
            s.name:ClearAllPoints()
            s.name:SetPoint("BOTTOMRIGHT", s.bar, "TOPRIGHT", 0, 2)
            s.nameText:SetJustifyH("RIGHT")
            s.auras:ClearAllPoints()
            s.auras:SetPoint("BOTTOMLEFT", s.healthText, "TOPLEFT", 0, 3)
        end
    elseif record.editor.sampleKind == "friendly" then
        local sample = record.sample
        local scale = sample.metrics.namesOnly and 1.65 or 1
        sample.name:SetScale(scale)
        for _, icon in ipairs(sample.identitySamples or {}) do icon:SetScale(scale) end
    end
end

local function AddPlate(ui, group)
    local frame, index = group.frame, #group.samples + 1
    local info = SAMPLES[index]
    local editor = Multi.Editor(ui, frame, info)
    local sample = Multi.Plate(editor, info, info.x, info.y)
    local label = P.T.Button(frame, info.label, 150, 22)
    label:SetPoint("BOTTOM", sample.cell, "TOP", 0, info.target and -4 or 0)
    label:SetScript("OnClick", function() Open(ui, info) end)
    -- The whole plate opens its tab too.
    local hit = CreateFrame("Button", nil, frame)
    hit:SetAllPoints(sample.cell)
    hit:SetFrameLevel(sample.cell:GetFrameLevel() + 20)
    hit:SetScript("OnClick", function() Open(ui, info) end)
    group.samples[index] = { editor = editor, sample = sample, button = label, hit = hit }
    P.NameplatesPreviewState.PaintWith(P.PreviewConfig("nameplates"), PaintPlate, ui, group.samples[index])
    if index == 1 and ui.groupAnimating then P.NameplatesPreviewMotion.Refresh(ui) end
end

-- Construct one sample at a time after the page opens. Each sample has its own bars, masks, fonts and auras.
-- Refreshes repaint existing samples only. Returning to the tab resumes at the first missing sample.
local function QueuePlate(ui, group)
    if group.pending or #group.samples >= #SAMPLES or P.Combat() or not ui.canvas:IsVisible() then return end
    group.pending = true
    C_Timer.After(0, function()
        group.pending = nil
        if not ui.groupPreviewEnabled or P.Combat() or not ui.canvas:IsVisible() then return end
        AddPlate(ui, group)
        QueuePlate(ui, group)
    end)
end

-- A viewport resize can reach the canvas after the editor has already painted.
function Multi.Fit(ui)
    local group = ui.groupPreview
    local width, height = ui.canvas:GetWidth() - 24, ui.canvas:GetHeight() - 32
    if not group or width < 1 or height < 1 then return end
    group.frame:SetScale(math.max(.05, math.min(1.35, width / WIDTH, height / HEIGHT)))
    local below = width - (ui.zoomRoom or 0) < 360
    group.hint:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", 12, below and -38 or -12)
    group.hint:SetWidth(math.max(1, below and width or width - (ui.zoomRoom or 0)))
end

-- All plate types while the All nameplates tab shows; a tab, a plate click or a jump to a setting returns to the
-- editor (Multi.Set false).
function Multi.Paint(ui)
    local active = ui.groupPreviewEnabled
    if not active then
        if ui.groupPreview then
            ui.groupPreview.frame:Hide()
            ui.groupPreview.hint:Hide()
        end
        return false
    end
    local group = ui.groupPreview or Build(ui)
    for _, cell in pairs(ui.sampleCells) do cell:Hide() end
    Multi.Fit(ui)
    group.frame:Show()
    group.hint:Show()
    QueuePlate(ui, group)
    for _, record in ipairs(group.samples) do PaintPlate(ui, record) end
    P.SetButtonText(ui.animateButton, P.Tr(ui.groupAnimating and "Pause" or "Animate"))
    -- The look column beside it: marks, and its pictures after a write.
    if ui.looksPage then ui.looksPage:Refresh() end
    return true
end
