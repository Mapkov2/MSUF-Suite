local _, P = ...
local V, Art = P.HUDPreview, P.Suite.QuestProgressArt
local I, HM, Tr = P.PreviewInteraction, P.HM, P.Tr
local ID = "questProgress"
local Q = {}
V.QuestProgress = Q

-- The notice's hit targets, by their HUDPreviewMeta handle (QuestProgress): a click selects the part in the
-- inspector; the first notice's targets carry the grips (HUDPreviewGeometry), a click moves them to another.
local PARTS = { { name = "card" }, { name = "border", edge = 1 }, { name = "border", edge = 2 },
    { name = "border", edge = 3 }, { name = "border", edge = 4 }, { name = "stripe" },
    { name = "bar" }, { name = "label" }, { name = "quest" }, { name = "count" } }

local EXTRA = {
    { "Collect supplies", "Example Quest", 2, 5 },
    { "Defeat enemies", "Example Quest", 3, 8 },
    { "Collect supplies", "A Supply Run", 5, 10 },
}
local STEPS = { 1, 3, 5, 6 }

local function Click(ui, hit)
    local name = hit.part.name
    V.Tools.Adopt(ui, name, hit)
    ui.geo:Select(name)
end

local function Selected(ui, hit)
    local geo = ui.geo
    return geo ~= nil and geo.selected ~= nil and geo.buttons[geo.selected] == hit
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
        hit:RegisterForClicks("LeftButtonUp")
        HM.SkipHistoryCheckpoint(hit)
        HM.AllowCombatClick(hit)
        hit.part, hit.row = part, row
        hit:SetScript("OnClick", function(button)
            I.Pick(button, row.targets, function(picked) Click(ui, picked) end, function(target)
                local meta = ui.geo.opts.meta[target.part.name]
                return meta and I.PartLabel(ID, meta.part)
            end, function(target) return target.part.name end, ui.geo.buttons[ui.geo.selected])
        end)
        hit:SetScript("OnEnter", function(button) I.Outline(button, true, 1) end)
        hit:SetScript("OnLeave", function(button) I.Outline(button, Selected(ui, button), 1) end)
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
    local part = hit.part.edge and row.border[hit.part.edge] or row[name]
    hit:SetShown(part:IsShown())
    if not part:IsShown() then return end
    if hit.part.edge or name == "bar" or name == "stripe" then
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
    if not ui.questProgress then return end
    for _, row in ipairs(ui.questProgress.rows) do
        if not shown then row:Hide() end
    end
end

local function Sample(index, state, mode)
    if index == 1 then
        local count = state.count or (mode == "complete" and 6 or 3)
        return { label = Tr("Ironforge Relics"), questTitle = Tr("The Lost Expedition"),
            current = count, required = 6, complete = count == 6 }
    end
    local other = EXTRA[index - 1]
    return { label = Tr(other[1]), questTitle = Tr(other[2]), current = other[3], required = other[4] }
end

-- The first notice's targets are the meta handles, unless a target of another notice is selected.
local function Adopt(ui, row)
    local geo = ui.geo
    if not geo then return end
    for _, hit in ipairs(row.targets) do
        local name, current = hit.part.name, geo.buttons[hit.part.name]
        if not (current and current ~= hit and current:IsShown() and geo.selected == name) then V.Tools.Adopt(ui, name, hit) end
    end
end

function V.Render.questProgress(ui, mode)
    local state = ui.questProgress or { rows = {} }
    ui.questProgress = state
    local c, height = ui.config, 0
    -- A completed objective shows no notice while that notice is off.
    if mode == "complete" and not c.showCompleted then mode = "progress" end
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
        if index == 1 then Adopt(ui, row) end
        height = height + row:GetHeight() + c.spacing
    end
    for index = count + 1, #state.rows do
        local row = state.rows[index]
        for _, hit in ipairs(row.targets) do hit:Hide() end
        row:Hide()
    end
    state.previous = nil
    -- A still (Preview.Still) has no selection bar.
    if ui.selection then I.Refresh(ui.selection) end
    return c.width, height - c.spacing
end

-- One run as the game plays it (silent: the animation driver replays it, HUDPreviewTools.lua).
function Q.Play(ui)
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
        timer = P.MenuTimer.NewTimer(delay, function()
            if state.timer ~= timer then return end
            state.timer = nil
            if ui.playing and ui.id == ID and ui.host:IsVisible() then callback() end
        end)
        state.timer = timer
    end
    local function Step(index)
        state.previous, state.count = state.count or 0, STEPS[index]
        ui:Paint()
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
