local _, P = ...
local V, Art = P.HUDPreview, P.Suite.QuestProgressArt
local I, HM, M, Tr = P.PreviewInteraction, P.HM, P.M, P.Tr
local ID, PAGE, SECTION = "questProgress", "suite_hud", "suite_hud_questProgress_type"
local Q = {}
V.QuestProgress = Q

local PARTS = {
    { name = "card", label = "Card", control = "cardStyle", colors = { "backgroundColor", "borderColor" } },
    { name = "stripe", label = "Progress", control = "showAccent" },
    { name = "bar", label = "Progress", control = "barHeight", colors = { "barTrackColor" } },
    { name = "label", label = "Objective", control = "textSize", colors = { "textColor" } },
    { name = "quest", label = "Quest titles", control = "questTitleSize", colors = { "questTitleColor" } },
    { name = "count", label = "Numbers", control = "countSize" },
}

local EXTRA = {
    { "Collect supplies", "Example Quest", 2, 5 },
    { "Defeat enemies", "Example Quest", 3, 8 },
    { "Collect supplies", "A Supply Run", 5, 10 },
}
local STEPS = { 1, 3, 5, 6 }

local function OpenColors(hit)
    local part = hit.part
    local rules = P.catalog[ID].rules
    local colors = {}
    for _, key in ipairs(part.colors or {}) do colors[#colors + 1] = rules[key] end
    if part.name == "stripe" or part.name == "bar" or part.name == "count" then
        colors[#colors + 1] = rules[hit.row.complete and "completeColor" or "progressColor"]
    end
    P.OpenRuleColors(hit, part.label, ID, colors)
end

local function Click(ui, hit, button)
    local part = hit.part
    local function Focus()
        V.Focus(ui, { sectionId = SECTION, control = part.control })
    end
    I.Select(ui.selection, hit, part.label, Focus, 1)
    if button == "RightButton" then OpenColors(hit) else Focus() end
end

local function BuildRow(ui)
    local row = CreateFrame("Frame", nil, ui.canvas)
    row:SetFrameLevel(ui.canvas:GetFrameLevel() + 1)
    Art.Build(row, function(parent, ...) return parent:CreateTexture(...) end,
        function(parent, ...) return parent:CreateFontString(...) end, CreateFrame)
    row.targets = {}
    for i, part in ipairs(PARTS) do
        local hit = CreateFrame("Button", nil, row)
        hit:SetFrameLevel(row:GetFrameLevel() + i)
        hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        HM.SkipHistoryCheckpoint(hit)
        HM.AllowCombatClick(hit)
        hit.part, hit.row = part, row
        hit:SetScript("OnClick", function(button, mouseButton) Click(ui, button, mouseButton) end)
        hit:SetScript("OnEnter", function(button) I.Outline(button, true, 1) end)
        hit:SetScript("OnLeave", function(button)
            I.Outline(button, ui.selection._suitePreviewTarget == button, 1)
        end)
        hit:Hide()
        row.targets[i] = hit
    end
    return row
end

local function FitHit(row, hit)
    local name = hit.part.name
    hit:ClearAllPoints()
    if name == "card" then
        hit:SetAllPoints(row)
        hit:Show()
        return
    end
    local part = row[name]
    hit:SetShown(part:IsShown())
    if not part:IsShown() then return end
    if name == "bar" or name == "stripe" then
        hit:SetPoint("TOPLEFT", part, "TOPLEFT", -3, 3)
        hit:SetPoint("BOTTOMRIGHT", part, "BOTTOMRIGHT", 3, -3)
    elseif name == "count" then
        hit:SetPoint("TOPRIGHT", part, "TOPRIGHT", 3, 2)
        hit:SetSize(math.max(22, part:GetStringWidth() + 6), part:GetStringHeight() + 4)
    else
        hit:SetPoint("TOPLEFT", part, "TOPLEFT", -3, 2)
        local width = math.min(part:GetWidth(), part:GetStringWidth())
        hit:SetSize(math.max(22, width + 6), part:GetStringHeight() + 4)
    end
end

function Q.Stop(state)
    if state.timer then
        state.timer:Cancel()
        state.timer = nil
    end
    if state.enter then
        state.enter:Stop()
        state.leave:Stop()
    end
    state.count, state.previous = nil, nil
    for _, row in ipairs(state.rows) do row.pulse:Stop() end
end

function Q.SetShown(ui, shown)
    P.W.SetControlShown(ui.questStylePicker, shown)
    if not ui.questProgress then return end
    for _, row in ipairs(ui.questProgress.rows) do
        if not shown then row:Hide() end
    end
end

local function Sample(index, state, mode)
    if index == 1 then
        local count = state.count or (mode == "complete" and 6 or 3)
        return { label = Tr("Supplies gathered"), questTitle = Tr("A Supply Run"),
            current = count, required = 6, complete = count == 6 }
    end
    local other = EXTRA[index - 1]
    return { label = Tr(other[1]), questTitle = Tr(other[2]), current = other[3], required = other[4] }
end

function V.Render.questProgress(ui, mode)
    local state = ui.questProgress or { rows = {} }
    ui.questProgress = state
    local c, height = ui.config, 0
    local count = mode == "stack" and c.maxNotices or 1
    for index = 1, count do
        local row = state.rows[index] or BuildRow(ui)
        local item = Sample(index, state, mode)
        state.rows[index], row.complete = row, item.complete
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", 0, -height)
        Art.Paint(row, c, item, c.animate and index == 1 and state.previous ~= nil, state.previous)
        row:Show()
        for _, hit in ipairs(row.targets) do FitHit(row, hit) end
        height = height + row:GetHeight() + c.spacing
    end
    for index = count + 1, #state.rows do
        local row = state.rows[index]
        for _, hit in ipairs(row.targets) do hit:Hide() end
        row:Hide()
    end
    state.previous = nil
    I.Refresh(ui.selection)
    return c.width, height - c.spacing
end

function Q.Play(ui, withSound)
    local state = ui.questProgress
    if not state then return end
    V.Stop(ui)
    ui.playing = true
    local function Finish()
        if ui.id ~= ID or not ui.playing then return end
        ui.playing, ui.finished = false, true
        ui.canvas:SetAlpha(0)
    end
    local function After(delay, callback)
        local timer
        timer = C_Timer.NewTimer(delay, function()
            if state.timer ~= timer then return end
            state.timer = nil
            if ui.playing and ui.id == ID and ui.host:IsVisible() then callback() end
        end)
        state.timer = timer
    end
    local function Step(index)
        state.previous, state.count = state.count or 0, STEPS[index]
        ui:Paint()
        if withSound then Art.PlaySound(ui.config, index == #STEPS) end
        if index == #STEPS or (index == #STEPS - 1 and not ui.config.showCompleted) then
            After(ui.config.duration, function()
                if ui.config.animate and state.leave then state.leave:Play() else Finish() end
            end)
        else
            After(.42, function() Step(index + 1) end)
        end
    end
    Step(1)
    if ui.config.animate then
        if not state.enter then state.enter, state.leave = Art.CreateFades(ui.canvas, Finish) end
        state.enter:Play()
    end
end

function Q.BuildPicker(ui, parent, x, width)
    local row = P.RuleRow(PAGE, ID, P.catalog[ID].rules.cardStyle, nil, SECTION)
    ui.questStylePicker = M.BindDropdownAt(ui.ctx, parent, row.label, x, -42, row.values, width,
        row.get, row.set, P.Meta(PAGE, ID, "view.cardStyle", "ephemeral"))
    P.W.SetControlShown(ui.questStylePicker, false)
end
