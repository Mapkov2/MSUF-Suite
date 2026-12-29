local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local S, K, Tr = P.S, P.PreviewCanvas, P.Tr
local EXPORTS = {
    glimmer = "DrawGlimmerPreview", xpBar = "DrawExperienceBarPreview", skyriding = "DrawSkyridingPreview",
    lootRolls = "DrawLootRollPreview", actionTracker = "DrawActionTrackerPreview",
    battleRes = "DrawBattleResPreview", enemyCastStack = "DrawEnemyCastStackPreview",
    lootWindow = "DrawLootWindowPreview", cursorEffects = "DrawCursorPreview",
    procAlerts = "DrawProcAlertsPreview", combatPetStatus = "DrawPetStatusPreview",
    combatMovementCue = "DrawMovementCuePreview",
}
-- Previews with a layer editor (Pages/QoLLayerEditor.lua), by their P field.
local EDITORS = { battleRes = "BattleResEditor", lootWindow = "LootWindowEditor" }
local LOOT_TEST_START = "Test loot rolls"
local LOOT_TEST_STOP = "End loot roll test"
local RETAIL = { cursorEffects = true, skyriding = true, battleRes = true, enemyCastStack = true, combatMovementCue = true }
-- The combat cues' small samples.
local SMALL = { procAlerts = true, combatPetStatus = true, combatMovementCue = true }
local function GlossGate(rule)
    if rule.key == "glossEnabled" or rule.key == "glossStrength" then
        return P.Suite.GlossMaterial.Available(), "This look requires MSUF 7.0."
    end
    return true
end
for _, id in ipairs({ "actionTracker", "battleRes", "enemyCastStack", "skyriding" }) do P.Gates[id] = GlossGate end

-- Hit areas belong to the menu, above the runtime's unchanged sample artwork.
-- The broad surface is behind the smaller text/rested targets.
local TARGETS = {
    xpBar = { key = "displayStyle" },
    glimmer = { key = "size" },
    skyriding = { view = "suiteFlightPreview", key = "width",
        { "speed", "speedHeight" }, { "title", "fontSize" }, { "state", "displayStyle" } },
    actionTracker = { key = "rowHeight" },
    battleRes = { key = "scale" },
    enemyCastStack = { key = "rowHeight" },
    lootWindow = { key = "width" },
    procAlerts = { key = "style" },
    combatPetStatus = { key = "look" },
    combatMovementCue = { key = "look" },
}

local function OpenTarget(ui, key)
    if P.Combat() or not ui.stage:IsVisible() then return false end
    if ui.prepareOpenTarget then ui.prepareOpenTarget(key) end
    local group = P.QoLView.FindFeature(ui.id)
    local page = P.QoLView.GetFeaturePage(group)
    local exact = P.Meta(page, ui.id, key, "setting", P.QoLView.FeatureSectionId(group))
    local called, opened, focused = P.M.SearchBridge.OpenSearchTarget(page, "", nil, nil, {}, exact)
    return called == true and opened == true and focused == true
end

local function Target(ui, host, region, key, priority)
    if not region then return end
    local handle = ui.targets[key]
    if not handle then
        handle = CreateFrame("Button", nil, host)
        handle:SetFrameLevel(host:GetFrameLevel() + 20 + priority)
        handle:EnableMouse(true)
        handle.setting = key
        handle:SetScript("OnClick", function()
            P.PreviewInteraction.Pick(handle, ui.targets, function(target) OpenTarget(ui, target.setting) end)
        end)
        handle:SetScript("OnEnter", function() P.PreviewInteraction.Outline(handle, true) end)
        handle:SetScript("OnLeave", function() P.PreviewInteraction.Outline(handle, false) end)
        handle:SetScript("OnHide", function() P.PreviewInteraction.Outline(handle, false) end)
        P.HM.SkipHistoryCheckpoint(handle)
        local rule = P.catalog[ui.id].rules[key]
        handle._label = rule.label
        P.M.AddTooltip(handle, Tr(rule.label), nil, { hook = true })
        ui.targets[key] = handle
    end
    if handle.region ~= region then
        handle:ClearAllPoints()
        handle:SetAllPoints(region)
        handle.region = region
    end
    handle:SetShown(region:IsShown())
end

-- Glimmer: the effect drags up and down (its offsetY field is under the stage); a click still opens the size.
local GLIMMER = "glimmer"
local function BindGlimmer(ui, host)
    if ui.targets.effect then return end
    local handle = CreateFrame("Button", nil, host)
    handle:SetFrameLevel(host:GetFrameLevel() + 21)
    handle:SetAllPoints(host.effect)
    P.HM.SkipHistoryCheckpoint(handle)
    local rule, Fields = P.catalog[GLIMMER].rules.offsetY, P.QoLPreviewFields
    ui.moves:Add("effect", handle, function() return 0, P.Get(GLIMMER, "offsetY") end,
        function(_, y) return Fields.Write(GLIMMER, { offsetY = y }) end, { select = false,
            follow = function(_, _, dy) S.MoveGlimmerPreview(ui.stage, (Fields.Clamp(P.Get(GLIMMER, "offsetY") + dy, rule))) end })
    ui.targets.effect = handle
end

local function BuildGlimmerEditor(ui, parent, y)
    ui.moves = P.QoLPreviewFields.Drag(ui.stage, ui.Paint, { click = function(_, _, moved)
        if not moved then OpenTarget(ui, "size") end
    end })
    ui.inFields = { offsetY = true }
    y = P.QoLPreviewFields.ForFeature(ui, ui.ctx, GLIMMER, parent, y, ui.width, { { key = "effect", keys = { "offsetY" } } },
        function() end)
    P.QoLPreviewFields.Show(ui, "effect")
    return y
end

local function BindTargets(ui, host, config)
    -- Pointer motion and both clicks belong to the sample itself.
    if ui.id == "cursorEffects" then
        if ui.pad ~= host then
            ui.pad = host
            P.HM.SkipHistoryCheckpoint(host)
            host:HookScript("OnClick", function(_, button)
                if ui.SelectGroup and not P.Combat() then
                    ui.SelectGroup(button == "RightButton" and "cast" or "gcd", true)
                end
            end)
        end
        return
    end
    if ui.editor then return ui.editor.Bind(ui, host, ui.stage[ui.editor.view], config) end
    if ui.id == "lootRolls" then return P.LootRollPreviewEditor.Bind(ui, ui.stage.suiteLootRollPreview) end
    local spec = TARGETS[ui.id]
    Target(ui, host, host, spec.key, 0)
    if ui.id == GLIMMER then BindGlimmer(ui, host) end
    if ui.id == "xpBar" then P.XPBarPreviewEditor.Bind(ui, ui.stage.suiteXPPreview) end
    local view = spec.view and ui.stage[spec.view]
    if not view then return end
    for index, row in ipairs(spec) do Target(ui, host, view[row[1]], row[2], index) end
end

local function SampleSlider(ui, parent, key, label, maximum, step, y)
    local title = P.Text(parent, label, 16, y, ui.width)
    y = y - math.max(16, math.ceil(title:GetStringHeight() or 16)) - 6
    local slider = PixelLayoutRegion(CreateFrame("Slider", nil, parent))
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
    slider:SetSize(ui.width - 60, 20)
    slider:SetOrientation("HORIZONTAL")
    slider:EnableMouse(true)
    slider:SetMinMaxValues(0, maximum)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    local thumb = slider:GetThumbTexture()
    thumb:SetSize(8, 18)
    thumb:SetColorTexture(unpack(P.T.colors.accent))
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(unpack(P.T.colors.border))
    track:SetPoint("LEFT", slider, "LEFT")
    track:SetPoint("RIGHT", slider, "RIGHT")
    track:SetHeight(4)
    local value = P.Text(parent, "", 16 + ui.width - 52, y, 52)
    value:SetJustifyH("RIGHT")
    slider:SetScript("OnValueChanged", function(_, number)
        number = math.floor(math.max(0, math.min(maximum, number)) / step + .5) * step
        ui.sample[key] = number
        value:SetText(step < 1 and ("%.1f"):format(number) or tostring(number))
        ui.Paint()
    end)
    P.HM.SkipHistoryCheckpoint(slider)
    ui.sliders[key] = slider
    slider:SetValue(ui.sample[key])
    return y - 30
end

local function SetLootTest(ui, enabled)
    if ui.lootTest == enabled then return end
    ui.lootTest = enabled
    P.SetButtonText(ui.testButton, Tr(enabled and LOOT_TEST_STOP or LOOT_TEST_START))
    if not enabled and ui.lootTestFrame then ui.lootTestFrame:Hide() end
end

local function AddLootTestButton(ui, parent, y)
    local button = P.T.Button(parent, LOOT_TEST_START, ui.width, 26)
    ui.testButton = button
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
    P.HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function()
        if P.Combat() or not ui.stage:IsVisible() or not S.DrawLootRollListTest then return end
        if not ui.lootTest and ui.lootEditor then P.LootRollPreviewMove.Suspend(ui.lootEditor) end
        SetLootTest(ui, not ui.lootTest)
        ui.Paint()
    end)
    return y - button:GetHeight() - 8
end

local function Paint(ui)
    -- A grip drag resizes its handle directly; its release repaints once.
    if not ui.stage:IsVisible() or ui.resizing then return end
    if ui.moves and ui.moves.drag then return ui.moves:Cancel() end
    if not K.Runtime("MSUF_Suite_QualityOfLife", EXPORTS[ui.id]) then
        if ui.lootTest then SetLootTest(ui, false) end
        if ui.testButton then ui.testButton:SetEnabled(false) end
        P.SetTranslatedText(ui.status, Tr("Preview is available outside combat."))
        return
    end
    P.SetTranslatedText(ui.status, "")
    local config = P.PreviewConfig(ui.id, ui.stage, Paint, ui)
    if ui.editor and ui.editor.PreviewConfig then config = ui.editor.PreviewConfig(ui, config) end
    if ui.testButton then
        ui.testButton:SetEnabled(not P.Combat() and S.DrawLootRollListTest ~= nil)
        if ui.lootTest then
            local view = ui.stage.suiteLootRollPreview
            if view then view.host:Hide() end
            ui.lootTestFrame = S.DrawLootRollListTest(ui.stage, config, ui.viewport)
            return
        end
    end
    local native = UIParent:GetEffectiveScale() / ui.stage:GetEffectiveScale()
    ui.viewport.scale = native * (config.scale or 100) / 100
    if ui.id == "cursorEffects" then
        local draft = P.PreviewChoice(ui.id)
        ui.sample.trialTrail = draft and draft.key == "trailStyle"
    end
    if ui.restore then ui.restore() end
    local host, _, _, dx, dy = S[EXPORTS[ui.id]](ui.stage, config, ui.sample, ui.viewport)
    host:ClearAllPoints()
    host:SetPoint("CENTER", ui.stage, "CENTER", dx or 0, dy or 0)
    host:Show()
    BindTargets(ui, host, config)
end

local function CursorTools(ui, parent)
    local page = P.QoLView.GetFeaturePage(P.QoLView.FindFeature(ui.id))
    local function Place(label, key, index)
        return P.Button(ui.ctx, parent, label, 16, 0, 144, function()
            P.CursorSettings.Place(index)
            ui.SelectGroup("gcd")
        end, nil, P.Meta(page, ui.id, key, "action"), { wrap = true })
    end
    ui.inside = Place("GCD inside", "action.cursorInside", 1)
    ui.outside = Place("GCD outside", "action.cursorOutside", 2)
    ui.free = Place("Free positioning", "action.cursorFree", 3)
    ui.streak = P.Button(ui.ctx, parent, "Use light streak", 16, 0, 144, function()
        P.SetMany(ui.id, { showTrail = true, trailStyle = 2 })
        ui.SelectGroup("trail")
    end, nil, P.Meta(page, ui.id, "action.cursorTrail", "action"), { wrap = true })
    ui.help = P.Text(parent, "Move here to try the trail, left-click for GCD or right-click for a cast.", 16, 0, ui.width)
    P.M.TrackRefresh(ui.ctx, function()
        local c = S.Config(ui.id)
        ui.inside:SetActive(c.showGCD and not c.gcdDetached and not c.gcdOutside)
        ui.outside:SetActive(c.showGCD and not c.gcdDetached and c.gcdOutside)
        ui.free:SetActive(c.showGCD and c.gcdDetached)
        ui.streak:SetActive(c.showTrail and c.trailStyle == 2)
    end)
end

local function CursorButtons(left, right, y, width)
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", 16, y)
    left:SetWidth(width)
    right:ClearAllPoints()
    right:SetPoint("LEFT", left, "RIGHT", 8, 0)
    right:SetWidth(width)
    local height = math.max(left:GetHeight(), right:GetHeight())
    left:SetHeight(height)
    right:SetHeight(height)
    return y - height - 8
end

local function CursorLayout(ui, y, room)
    local half = math.floor((room - 8) * .5)
    ui.help:ClearAllPoints()
    ui.help:SetPoint("TOPLEFT", 16, y)
    ui.help:SetWidth(room)
    y = y - math.max(16, math.ceil(ui.help:GetStringHeight() or 16)) - 10
    y = CursorButtons(ui.inside, ui.outside, y, half)
    return CursorButtons(ui.free, ui.streak, y, half)
end

local function ReflowIndicatorPreview(ui, columnWidth, stageHeight)
    local room = columnWidth - 32
    local height = stageHeight or (ui.editor and 190 or 230)
    ui.width, ui.height, ui.viewport.width, ui.viewport.height = room, height, room, height
    ui.stage:SetSize(room, height)
    ui.status:SetWidth(room)
    if ui.testButton then ui.testButton:SetWidth(room) end
    local _, parent, _, _, top = ui.stage:GetPoint(1)
    local y = top - height - 8
    if ui.inside then y = CursorLayout(ui, y, room) end
    local owner = ui.lootEditor or ui
    local bar = ui.offsetBar or owner.bar
    if bar then
        P.PreviewInteraction.LayoutSelectionBar(bar, room)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
        y = y - bar:GetHeight() - 8
    end
    if owner.sizePanel then y = P.QoLPreviewFields.Layout(owner, y, room) end
    ui.Paint()
    return y - 14
end

-- These sliders change the sample. Appearance controls edit the active profile and repaint the preview.
-- stageHeight: a taller stage for a preview that has a column of its own (QoLPreviewColumns.lua).
function P.HasQoLIndicatorPreview(id)
    return id == "floatingCombatText" or EXPORTS[id] and not (RETAIL[id] and P.Suite.Client.isForever)
end

local function PreviewControls(ui, parent, y)
    local id, editor, room = ui.id, ui.editor, ui.width
    if id == "cursorEffects" then
        CursorTools(ui, parent)
        y = CursorLayout(ui, y, room)
    elseif editor then
        y = editor.BuildRail(ui, parent, y, room)
    elseif id == "xpBar" then
        y = SampleSlider(ui, parent, "xp", "Preview XP (%)", 100, 1, y)
        y = SampleSlider(ui, parent, "rested", "Preview rested XP (%)", 100, 1, y)
    elseif id == "skyriding" then
        y = SampleSlider(ui, parent, "vigor", "Preview Vigor", 6, .1, y)
        y = SampleSlider(ui, parent, "speed", "Preview speed (%)", 1500, 10, y)
    elseif id == GLIMMER then
        y = BuildGlimmerEditor(ui, parent, y)
    end
    return y
end

function P.BuildQoLIndicatorPreview(ctx, parent, id, width, y, stageHeight)
    if id == "floatingCombatText" then
        if K.Runtime("MSUF_Suite_QualityOfLife", "BuildFloatingCombatTextPreview") then
            return S.BuildFloatingCombatTextPreview(P, ctx, parent, width, y, true)
        end
        return y
    end
    if not P.HasQoLIndicatorPreview(id) then return y end
    local editor = EDITORS[id] and P[EDITORS[id]] or nil
    local room = width - 32

    local height = stageHeight or SMALL[id] and 80 or id == "xpBar" and 160 or (editor or id == "glimmer") and 190 or 230
    local stage = CreateFrame("Frame", nil, parent, editor and "BackdropTemplate" or nil)
    stage:SetSize(room, height)
    stage:SetClipsChildren(true)
    local ui = { id = id, ctx = ctx, stage = stage, width = room, height = height, sliders = {}, targets = {}, editor = editor,
        viewport = { width = room, height = height },
        sample = { xp = 62, rested = 25, vigor = 4.5, speed = 760 } }
    ui.status = P.Text(stage, "", 0, -8, room)
    ui.Paint = function() Paint(ui) end
    ui.OpenTarget = function(key) return OpenTarget(ui, key) end
    if id == "lootRolls" then y = AddLootTestButton(ui, parent, y) end
    if id == "xpBar" or (editor and editor.multiSelect) then y = y - P.PreviewGroup.ROW end
    stage:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
    y = y - height - 8
    y = PreviewControls(ui, parent, y)
    stage:SetScript("OnShow", function()
        stage:RegisterEvent("PLAYER_REGEN_ENABLED")
        if editor or ui.testButton then stage:RegisterEvent("PLAYER_REGEN_DISABLED") end
        ui.Paint()
    end)
    stage:SetScript("OnHide", function()
        stage:UnregisterAllEvents()
        if ui.lootTest then SetLootTest(ui, false) end
        if editor then editor.Release(ui) end
        if id == "glimmer" and S.HideGlimmerPreview then S.HideGlimmerPreview(stage) end
    end)
    stage:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            if ui.moves then ui.moves:Release() end
            if ui.testButton then
                if ui.lootTest then SetLootTest(ui, false) end
                ui.testButton:SetEnabled(false)
                ui.Paint()
            end
        else ui.Paint() end
    end)
    P.M.TrackRefresh(ctx, ui.Paint)
    ctx.qolIndicatorPreviews = ctx.qolIndicatorPreviews or {}
    ctx.qolIndicatorPreviews[id] = ui
    if stage:IsVisible() then
        stage:RegisterEvent("PLAYER_REGEN_ENABLED")
        if editor or ui.testButton then stage:RegisterEvent("PLAYER_REGEN_DISABLED") end
        ui.Paint()
    end
    if id == "xpBar" then y = P.XPBarPreviewEditor.Build(ui, parent, y, room) end
    if id == "lootRolls" then y = P.LootRollPreviewEditor.Build(ui, parent, y, room) end
    if id == "lootRolls" or id == "lootWindow" or id == "cursorEffects" then
        ui.ReflowPreview = function(columnWidth, height) return ReflowIndicatorPreview(ui, columnWidth, height) end
    end
    return y - 14, ui
end
