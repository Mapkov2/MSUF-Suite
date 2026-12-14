local _, P = ...
local S, M, Tr = P.S, P.M, P.Tr
local ADDON = "MSUF_Suite_BuffReminders"
local loadFailure
-- The LoD addon registers its renderer without enabling the module. Its
-- ordinary menu buttons never cast spells or borrow the secure live host.
local function EnsureRuntime()
    if S.BuffRemindersDrawPreview then return true end
    if loadFailure or P.Combat() then return false end
    local loaded, reason = C_AddOns.LoadAddOn(ADDON)
    if not S.BuffRemindersDrawPreview then
        loadFailure = P.Suite.Client.LoadReasonText(reason or loaded, Tr("not installed"))
    end
    return S.BuffRemindersDrawPreview ~= nil
end

local EVENTS = { "BAG_UPDATE_DELAYED", "SPELLS_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_EQUIPMENT_CHANGED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ITEM_DATA_LOAD_RESULT",
    "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP" }

local function PreviewLayout(ui, content, viewport, footer)
    local extra = 0
    return function()
        local nextExtra = math.max(0, (ui.tabs and ui.tabs:GetHeight() or 26) - 26)
        if nextExtra ~= extra then
            extra = nextExtra
            content:ClearAllPoints()
            content:SetPoint("TOPLEFT", ui.header, "TOPLEFT", 0, -extra)
        end
        P.MenuWorkspace.FitHeader(ui, extra + 148 + viewport:GetHeight() + math.ceil(footer:GetStringHeight() or 14))
    end
end

local function BindPreviewEvents(viewport, stage, Activate, Changed)
    viewport:SetScript("OnShow", Activate)
    viewport:SetScript("OnHide", function()
        viewport:UnregisterAllEvents()
        if S.BuffRemindersWatchScale then S.BuffRemindersWatchScale(viewport, nil) end
        if S.BuffRemindersReleasePreview then S.BuffRemindersReleasePreview(stage) end
    end)
    viewport:SetScript("OnEvent", Changed)
end

local function AppearanceClick(ui)
    return function(button)
        if P.Combat() then return end
        local section = "suite_buffReminders_appearance"
        local key = button and P.PreviewInteraction.UnderGlyph(button.count) and "countSize" or "size"
        if not P.PreviewInteraction.RevealDetail("suite_buffReminders", "buffReminders", key, section) then
            ui:Focus(section)
        end
    end
end

function P.MenuSamples.Reminders(ui)
    if not ui then return end
    local width = ui.width - 54
    local content = CreateFrame("Frame", nil, ui.header)
    content:SetPoint("TOPLEFT", ui.header, "TOPLEFT", 0, 0)
    content:SetSize(ui.width, 1)
    local title = P.Text(content, "Preview", 16, -100, width)
    local viewport = CreateFrame("ScrollFrame", nil, content, "ScrollFrameTemplate")
    viewport.ScrollBar:SetHideIfUnscrollable(true)
    viewport:SetPoint("TOPLEFT", 16, -124)
    viewport:SetSize(width, 76)
    local stage = CreateFrame("Frame", nil, viewport)
    stage:SetSize(width, 76)
    viewport:SetScrollChild(stage)
    local status = P.Text(viewport, "", 0, 0, width)
    local footer = P.Text(content, "Sample values; click an element to open its settings.", 16, -160, width)
    local dirty, settings, previousScale = true, {}, nil
    local Layout = PreviewLayout(ui, content, viewport, footer)
    local OpenAppearance = AppearanceClick(ui)
    local function ScaleChanged()
        dirty = true
        M.RequestRefresh(ui.ctx, "suite-buff-preview")
    end
    local function Refresh()
        if not viewport:IsVisible() then return end
        local config = S.Config("buffReminders")
        local changed = P.PreviewCanvas.Changed(settings, config, P.catalog.buffReminders.rules)
        local nativeScale = UIParent:GetEffectiveScale() / viewport:GetEffectiveScale()
        if not dirty and not changed and previousScale == nativeScale then return end
        previousScale = nativeScale
        local height = 76
        if EnsureRuntime() then
            local w, h, count = S.BuffRemindersDrawPreview(stage, config, dirty,
                OpenAppearance, ui.previewClass, width / nativeScale)
            if S.BuffRemindersWatchScale then S.BuffRemindersWatchScale(viewport, ScaleChanged) end
            dirty = false
            -- Match the live UIParent size despite the menu's own scale. Only
            -- a row wider than the panel is fitted; its scale stays explicit.
            local fit = math.min(1, width / (w * nativeScale))
            stage:SetScale(nativeScale * fit)
            height = math.min(180, math.max(38, h * nativeScale * fit))
            P.SetTranslatedText(title, fit < .995 and Tr("Preview %d%%"):format(math.floor(fit * 100 + .5)) or Tr("Preview"))
            P.SetTranslatedText(status, count == 0 and Tr("No reminders are configured for this character.") or "")
            P.SetTranslatedText(footer, ui.previewClass and Tr("Class sample. Your saved reminders stay unchanged.")
                or Tr("Sample values; click an element to open its settings."))
        else
            P.SetTranslatedText(status, loadFailure and Tr("Cannot load %s: %s"):format(Tr("Buff Reminders"), loadFailure)
                or Tr("Preview is available outside combat."))
        end
        if viewport.previewHeight ~= height then
            viewport.previewHeight = height
            viewport:SetHeight(height)
            footer:ClearAllPoints()
            footer:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -132 - height)
        end
        Layout()
    end
    ui.reminderClassPicker = P.PreviewClasses.Bind(ui, content, 16, -42, math.min(220, width),
        "suite_buffReminders", "buffReminders", "suite_buffReminders_appearance", function() dirty = true
        Refresh() end)
    local function Activate()
        dirty = true
        for _, event in ipairs(EVENTS) do viewport:RegisterEvent(event) end
        Refresh()
    end
    BindPreviewEvents(viewport, stage, Activate, ScaleChanged)
    ui.reminderPreview = { stage = stage, viewport = viewport, title = title, status = status }
    ui.layoutTabContent = Layout
    ui.refreshPreview = Refresh
    M.TrackRefresh(ui.ctx, Refresh)
    if viewport:IsVisible() then Activate() end
end
