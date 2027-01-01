local _, P = ...
local Page, S, M, Tr = P.CDMPage, P.S, P.M, P.Tr
local CDM, ID = P.Suite.CDM, Page.ID
local floor, max, min = math.floor, math.max, math.min
local RESET_MIN, RESET_MAX = 130, 280

-- Keep the existing bar chips: besides changing the selection these are
-- drop targets for both the live bars and the spell list.
local function Choices()
    local items = { { value = "all", text = Tr("All bars") } }
    for _, info in ipairs(CDM.SLOTS) do
        if Page.Listed(info.key) then items[#items + 1] = { value = info.key, text = Page.BarName(info.key), translate = false } end
    end
    items[#items + 1] = { value = "multiDot", text = Tr("Multi-DoT") }
    return items
end
local function Choose(button)
    local ui = Page.ui
    if not P.Combat() then
        P.W.OpenDropdown(button, Choices(), ui.scope, function(slot)
            if slot == "all" then P.HM.Navigate(ui.ShowLooks)
            elseif slot == "multiDot" then P.HM.Navigate(Page.OpenMultiDot)
            else P.HM.Navigate(Page.Select, slot) end
        end)
    end
end

function Page.BuildTabs(head, ui, width)
    ui.strip = CreateFrame("Frame", nil, head)
    ui.strip:SetPoint("TOPLEFT", head, "TOPLEFT", 12, -14)
    ui.strip:SetSize(width - 24, 28)
    ui.chips = {}
    ui.allTab = Page.Button(ui.strip, "All bars", 76, 26, function() P.HM.Navigate(ui.ShowLooks) end)
    P.HM.MarkSegmentChoice(ui.allTab)
    ui.multiDotTab = Page.Button(ui.strip, "Multi-DoT", 90, 26, function()
        if not P.Combat() then P.HM.Navigate(Page.OpenMultiDot) end
    end)
    P.HM.MarkSegmentChoice(ui.multiDotTab)
    ui.dotEnable = Page.Button(head, "Enable", 102, 26, function()
        Page.SetMultiDot(not P.Get(ID, "multiDotEnabled"))
    end)
    ui.dotEnable:SetPoint("TOPRIGHT", head, "TOPRIGHT", -12, -14)
    ui.dotEnable:Hide()
    for _, info in ipairs(CDM.SLOTS) do
        local chip = Page.NewTab(ui, info.key)
        ui.chips[info.key], chip.tab = chip, true
    end
    ui.addChip = Page.NewTab(ui, nil)
    ui.addChip.add = true
    ui.choose = Page.Button(ui.strip, "", 146, 26, Choose)
    Page.Chevron(ui.choose)
    ui.choose:SetPoint("TOPLEFT")
    ui.copy = Page.Button(head, "Copy...", 88, 26, function(button) Page.OpenSettingsCopy(button, Page.selected) end)
    ui.more = Page.Button(head, "More", 72, 26, function(button)
        P.ContextMenu(button, function(_, menu)
            if ui.foldBarActions then
                local slot = Page.selected
                menu:CreateButton(Tr("Copy..."), function() Page.OpenSettingsCopy(button, slot) end)
                menu:CreateButton(Tr("Reset %s"):format(Page.ShortName(slot)), function()
                    if not P.Combat() then Page.AskResetBar(slot) end
                end)
            end
            menu:CreateButton(Tr("Specialization"), ui.openSpecialization)
        end)
    end)
    ui.more:SetPoint("TOPRIGHT", head, "TOPRIGHT", -12, -14)
    -- The module switch (Menu/ModuleSwitch.lua) stands at the edge on All bars, More left of it (PaintTabs).
    if P.ModuleSwitch.Has(Page.PAGE) then
        ui.enableSwitch = P.ModuleSwitch.Bind(ui.ctx, head, Page.PAGE,
            P.Meta(Page.PAGE, ID, "enabled", "setting", Page.PREVIEW_SECTION))
        ui.enableSwitch:SetPoint("TOPRIGHT", head, "TOPRIGHT", -12, -13)
    end
    ui.deleteBar = Page.Button(head, "Delete", 72, 26, function() Page.AskDeleteBar(Page.selected) end)
    ui.deleteBar:SetPoint("RIGHT", ui.more, "LEFT", -6, 0)
    P.T.SkinDangerButton(ui.deleteBar)
    ui.renameBar = Page.Button(head, "Rename", 80, 26, Page.FocusName)
    for _, button in ipairs({ ui.renameBar, ui.deleteBar }) do
        P.PreviewCanvas.FitToolbarButton(button)
        button:Hide()
    end
    ui.resetBar = Page.Button(head, "", 130, 26, function()
        if not P.Combat() then Page.AskResetBar(Page.selected) end
    end)
    ui.resetBar:SetPoint("RIGHT", ui.copy, "LEFT", -6, 0)
    P.T.SkinDangerButton(ui.resetBar)
    P.PreviewCanvas.FitToolbarButton(ui.resetBar)
    M.RegisterControlMetadata(ui.choose, P.Meta(Page.PAGE, ID, "editor.selected", "ephemeral", Page.PREVIEW_SECTION), "Bar to edit", "dropdown")
    M.RegisterControlMetadata(ui.dotEnable, P.Meta(Page.PAGE, ID, "multiDotEnabled", "setting", Page.PREVIEW_SECTION), "Multi-DoT", "button")
    M.RegisterControlMetadata(ui.copy, P.Meta(Page.PAGE, ID, "editor.actions", "action", Page.PREVIEW_SECTION), "Bar actions", "button")
    M.RegisterControlMetadata(ui.renameBar, P.Meta(Page.PAGE, ID, "editor.rename", "action", Page.PREVIEW_SECTION), "Rename this bar", "button")
    M.RegisterControlMetadata(ui.deleteBar, P.Meta(Page.PAGE, ID, "editor.delete", "action", Page.PREVIEW_SECTION), "Delete this bar", "button")
    M.RegisterControlMetadata(ui.resetBar, P.Meta(Page.PAGE, ID, "editor.reset", "action", Page.PREVIEW_SECTION), "Reset this bar", "button")
    head:HookScript("OnSizeChanged", function() if ui.looks and head:IsVisible() then Page.PaintTabs(ui) end end)
    -- A menu zoom changes the captions' widths: the tabs measure again.
    P.MenuWorkspace.TrackZoomLayout(head, function() if ui.looks and head:IsVisible() then Page.PaintTabs(ui, true) end end)
end

-- Keep bar management visible even when the tabs collapse into the picker.
local function BarActions(ui, custom, headW, remeasure)
    if remeasure then
        ui.renameBar:SetWidth(max(80, P.EditorTopBar.TextWidth(Tr("Rename")) + 16))
        ui.deleteBar:SetWidth(max(72, P.EditorTopBar.TextWidth(Tr("Delete")) + 16))
    end
    local room = 24 + ui.more:GetWidth() + 6
    if ui.layoutButton then room = room + ui.layoutButton:GetWidth() + 6 end
    if custom then room = room + ui.renameBar:GetWidth() + ui.deleteBar:GetWidth() + 12 end
    local copy = ui.copy:GetWidth() + 6
    local fold = custom and headW < room + copy + RESET_MIN + 6 + 120
    if ui.customActions ~= custom or ui.foldBarActions ~= fold then
        ui.customActions, ui.foldBarActions = custom, fold
        ui.renameBar:SetShown(custom)
        ui.deleteBar:SetShown(custom)
        ui.copy:ClearAllPoints()
        ui.copy:SetPoint("RIGHT", custom and ui.deleteBar or ui.more, "LEFT", -6, 0)
        ui.renameBar:ClearAllPoints()
        ui.renameBar:SetPoint("RIGHT", fold and ui.deleteBar or ui.resetBar, "LEFT", -6, 0)
    end
    if fold or ui.scope == "all" or ui.scope == "multiDot" then return room end
    local caption = Tr("Reset %s"):format(Page.ShortName(Page.selected))
    Page.ButtonText(ui.resetBar, caption)
    room = room + copy + 6
    local resetWidth = min(RESET_MAX, max(RESET_MIN, P.EditorTopBar.TextWidth(caption) + 24))
    ui.resetBar:SetWidth(min(resetWidth, max(RESET_MIN, headW - room - 120)))
    return room + ui.resetBar:GetWidth()
end

local function TrackerAction(ui, dots, room)
    local enabled = P.Get(ID, "multiDotEnabled")
    ui.more:SetShown(not dots)
    ui.dotEnable:SetShown(dots)
    if dots then
        local caption = Tr(enabled and "Disable" or "Enable")
        ui.dotEnable:SetEnabled(enabled or S.Availability(ID) and true or false)
        Page.ButtonText(ui.dotEnable, caption)
        ui.dotEnable:SetWidth(max(96, P.EditorTopBar.TextWidth(caption) + 22))
        room = room - ui.more:GetWidth() + ui.dotEnable:GetWidth()
    end
    return enabled, room
end

function Page.PaintTabs(ui, remeasure)
    local all = ui.scope == "all"
    local dots = ui.scope == "multiDot"
    local custom = not all and not dots and Page.SlotInfo(Page.selected).custom == true
    local headW = ui.head:GetWidth() or 0
    local title = dots and Tr("Multi-DoT") or all and Tr("All bars") or Page.ShortName(Page.selected)
    if ui.listTitle ~= title then
        local panel = ui.elementPanel
        ui.listTitle = title
        Page.SetRaw(panel.title, title)
        if panel.find then Page.SetRaw(panel.find.hint, Tr("Find in %s"):format(title)) end
    end
    local switch = ui.enableSwitch
    if switch then
        P.W.SetControlShown(switch, all)
        ui.more:ClearAllPoints()
        if all then ui.more:SetPoint("RIGHT", switch.text, "LEFT", -6, 0)
        else ui.more:SetPoint("TOPRIGHT", ui.head, "TOPRIGHT", -12, -14) end
    end
    ui.tabsHeadWidth = headW
    local enabled, room = TrackerAction(ui, dots, BarActions(ui, custom, headW, remeasure))
    if all then room = 208 + (switch and P.ModuleSwitch.Width(Page.PAGE) + 6 or 0) end
    local width = max(120, headW - room)
    local x = Page.PlaceTab(ui, ui.allTab, Tr("All bars"), 0, 0, 9999, remeasure)
    ui.allTab:SetActive(all)
    for _, info in ipairs(CDM.SLOTS) do
        local key, chip = info.key, ui.chips[info.key]
        if Page.Listed(key) then
            x = Page.PlaceTab(ui, chip, Page.ShortName(key), x, 0, 9999, remeasure)
            chip:SetActive(ui.scope == key)
            chip:SetAlpha(Page.IsOn(key) and 1 or .6)
        end
    end
    local free = Page.FreeCustom() ~= nil
    local tab = ui.multiDotTab
    local label = Tr("Multi-DoT")
    if remeasure or not tab._cdmWidth then Page.PlaceTab(ui, tab, label, x, 0, 9999, true) end
    local compact = x + tab._cdmWidth + 4 + (free and 38 or 0) > width
    ui.allTab:SetShown(not compact)
    for slot, chip in pairs(ui.chips) do chip:SetShown(not compact and Page.Listed(slot)) end
    ui.choose:SetShown(compact)
    local inline = not compact or width >= tab._cdmWidth + 64
    if compact then
        Page.ButtonText(ui.choose, dots and inline and Tr("Bars") or title)
        local left = width - (inline and tab._cdmWidth + 10 or 0)
        free = free and left >= 92
        ui.choose:SetWidth(min(left - (free and 38 or 0), 200))
        x = ui.choose:GetWidth() + 6
    end
    tab:SetShown(inline)
    if inline then x = Page.PlaceTab(ui, tab, label, x, 0, 9999) end
    tab:SetActive(dots)
    tab:SetAlpha((dots or enabled) and 1 or .75)
    ui.addChip:SetShown(free)
    if free then
        Page.ButtonText(ui.addChip, "+")
        ui.addChip:SetWidth(32)
        ui.addChip:ClearAllPoints()
        ui.addChip:SetPoint("TOPLEFT", ui.strip, "TOPLEFT", x, 0)
    end
    -- The sticky header repositions Menu layout again after a resize.
    ui.copyAnchor = dots and ui.dotEnable or all and ui.more or custom and ui.renameBar or ui.resetBar
    ui.copy:SetShown(not dots and not all and not ui.foldBarActions)
    ui.resetBar:SetShown(not dots and not all and not ui.foldBarActions)
    if ui.layoutButton then
        ui.layoutButton:ClearAllPoints()
        ui.layoutButton:SetPoint("RIGHT", ui.copyAnchor, "LEFT", -6, 0)
    end
end

local function Release(button)
    if button.rendered and S.CooldownManagerReleasePreview then S.CooldownManagerReleasePreview(button) end
    button.rendered = nil
    button:Hide()
end
function Page.ReleaseOverview(ui)
    for _, button in pairs(ui.overview) do Release(button) end
    if ui.overviewGroup then ui.overviewGroup:Hide() end
end
local order = { "buf", "bar", "ess", "uti", "def", "ext", "c1", "c2", "c3", "c4", "c5", "c6" }
local function CaptionWidth(label)
    local measure = label.GetUnboundedStringWidth or label.GetStringWidth
    return math.ceil(measure(label)) + 2
end
local function OverviewBar(ui, slot)
    local button = CreateFrame("Button", nil, ui.overviewGroup)
    button.label = Page.Label(button, "GameFontHighlightSmall")
    button.label:SetPoint("TOP", button, "TOP", 0, 0)
    button.label:SetJustifyH("CENTER")
    button:SetScript("OnClick", function() if not P.Combat() then P.HM.Navigate(Page.Select, slot) end end)
    P.HM.SkipHistoryCheckpoint(button)
    ui.zoom.input:Button(button)
    ui.overview[slot] = button
    return button
end
local function NameBesideBar(button, width)
    return width >= 490 and CaptionWidth(button.label) <= 84
end
local function DrawOverviewBar(ui, button, slot, w, h, beside, draft)
    local render = S.CooldownManagerRenderPreview
    local bar = render and render(button, slot, w - (beside and 188 or 12), max(8, h - (beside and 8 or 22)), Page.TargetContext(),
        draft and draft.key, draft and draft.config[draft.key])
    button.label:ClearAllPoints()
    if beside and bar then
        button.label:SetWidth(84)
        button.label:SetPoint("RIGHT", bar, "LEFT", -8, 0)
    else
        button.label:SetWidth(w - 8)
        button.label:SetPoint("TOP", button, "TOP", 0, 0)
    end
    if bar then
        bar:ClearAllPoints()
        bar:SetPoint("CENTER", button, "CENTER", 0, beside and 0 or -8 / max(.1, bar:GetScale()))
        button.rendered, button.holder = true, bar
        Page.HoldOverview(ui, button, slot)
    end
end

-- Only the four full-width bars can put a name beside the sample.
local function ReflowNames(ui)
    if ui.overviewW < 490 then return end
    for i = 1, 4 do
        local slot = order[i]
        local button = ui.overview[slot]
        if button and button.rendered and button:IsShown() then
            local w = button:GetWidth()
            local beside = NameBesideBar(button, w)
            if beside ~= (button.label:GetPoint(1) == "RIGHT") then
                DrawOverviewBar(ui, button, slot, w, button:GetHeight(), beside, P.PreviewChoice(ID))
            end
        end
    end
end

-- No size: a hovered list choice redraws only the bars, in the size drawn last.
local function Overview(ui, width, height)
    if width then ui.overviewScale = Page.Scale(ui.canvas) end
    width, height = width or ui.overviewW, height or ui.overviewH
    ui.overviewW, ui.overviewH = width, height
    if not ui.overviewGroup then
        ui.overviewGroup = CreateFrame("Frame", nil, ui.canvas)
    end
    ui.overviewGroup:Show()
    ui.overviewGroup:SetSize(width, height)
    local draft = P.PreviewChoice(ID, ui.previewBody, Overview, ui)
    width = width - Page.OverviewAssist(ui, draft and draft.config)
    local scale = ui.zoom:Scale(1)
    ui.overviewGroup:SetScale(scale)
    P.PreviewCanvas.Anchor(ui.zoom, ui.overviewGroup, "CENTER", ui.canvas, "CENTER", 0, 0, scale)
    ui.zoomBar:Refresh()
    local count, large = 0, 0
    for i, slot in ipairs(order) do
        if Page.IsOn(slot) then
            count = count + 1
            if i <= 4 then large = large + 1 end
        end
    end
    local cols = width > 350 and 2 or 1
    local lines = large + math.ceil((count - large) / cols)
    local h = min(94, floor(height / max(1, lines)))
    local top = floor((height - lines * h) / 2)
    local index = 0
    for i, slot in ipairs(order) do
        local button = ui.overview[slot]
        if Page.IsOn(slot) then
            button = button or OverviewBar(ui, slot)
            local w = i <= 4 and width or floor(width / cols)
            local row = i <= 4 and index or large + floor((index - large) / cols)
            local x = i <= 4 and 0 or (index - large) % cols * w
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", ui.overviewGroup, "TOPLEFT", x, -top - row * h)
            button:SetSize(w, h)
            Page.SetRaw(button.label, Page.ShortName(slot))
            button:Show()
            DrawOverviewBar(ui, button, slot, w, h, i <= 4 and NameBesideBar(button, w), draft)
            index = index + 1
        elseif button then Release(button) end
    end
    if ui.samplePlay then Page.PlayOverviewPulse(ui) end
end

-- The fields follow the selected part: the Stacks and Cooldown number parts edit their text's X and Y (label: the
-- field bar's name), every other part the bar's.
local BAR_FIELDS = { "size", "x", "y" }
local TEXT_FIELDS = { stacks = { "stackX", "stackY", label = "Stacks" }, number = { "cdX", "cdY", label = "Countdown" } }
local function FieldSuffixes(ui) return TEXT_FIELDS[ui.inspectedKey] or BAR_FIELDS end
-- Size and the text offsets are always editable; the bar's X and Y only while it moves freely.
local function FieldOn(slot, suffix) return suffix ~= "x" and suffix ~= "y" or Page.Movable(slot) end
local function Geometry(ui, width)
    local bar, slot = ui.geometry, Page.selected
    local kind, suffixes, keys = Page.Kind(slot), FieldSuffixes(ui), CDM.KEYS[slot]
    -- Timer rows have no icon size (Page.Relevant).
    local timer = keys.cooldownDuration and P.Get(ID, keys.cooldownDuration)
    if ui.fieldSlot == slot and ui.fieldWidth == width and ui.fieldKind == kind and ui.fieldSuffixes == suffixes
        and ui.fieldTimer == timer then return ui.fieldHeight end
    local ids = {}
    for _, suffix in ipairs(suffixes) do
        local key = keys[suffix]
        if key and Page.Relevant(slot, suffix) then
            ids[#ids + 1] = key
            if not bar.fields[key] then
                bar:Field(key, P.PreviewFields.Rule(ID, key, {
                    label = Tr(suffix == "size" and "Size" or suffix:sub(-1):upper()),
                    enabled = function()
                        return Page.selected == slot and FieldOn(slot, suffix) and P.RuleEnabled(ID, P.catalog[ID].rules[key])
                    end,
                }))
            end
        end
    end
    ui.fieldSlot, ui.fieldWidth, ui.fieldKind, ui.fieldSuffixes, ui.fieldTimer = slot, width, kind, suffixes, timer
    local wide = width >= 650
    ui.resetFields:SetShown(wide)
    ui.fieldLabel:SetShown(wide)
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", ui.previewBody, "BOTTOMLEFT", wide and 106 or 4, 6)
    ui.fieldHeight = bar:ShowFields(ids, wide and width - 192 or width)
    return ui.fieldHeight
end
local function ResetFields()
    if P.Combat() then return end
    local keys = {}
    for _, suffix in ipairs(FieldSuffixes(Page.ui)) do
        if Page.Relevant(Page.selected, suffix) and FieldOn(Page.selected, suffix) then
            local key = Page.Key(suffix)
            if P.RuleEnabled(ID, P.catalog[ID].rules[key]) then keys[#keys + 1] = key end
        end
    end
    if #keys > 0 then P.ResetRules(ID, nil, nil, keys) end
end

local ReflowColumn
function Page.ColumnTools(ui, body)
    ui.overview = {}
    ui.zoom = P.PreviewToolbar.NewZoom(function()
        if ui.live and body:IsVisible() and not P.Combat() then ui.PaintPreview() end
    end)
    local help = "Click an icon for spell options, or drag it to reorder or move it to another bar."
    ui.zoom.actions[#ui.zoom.actions + 1] = { id = "help", label = "?", title = "Bar preview", tip = help,
        run = function(button)
            if ui.scope == "multiDot" then
                Page.ShowTip(button, Tr("Multi-DoT"), Tr("Click a DoT for spell options. Right-click to change the preview. Drag to move."))
            else Page.ShowTip(button, Tr("Bar preview"), Tr(help)) end
        end }
    ui.geometry = P.PreviewFields.New(ui.ctx, body, { columns = function(width)
        return width >= 450 and 3 or P.PreviewFields.Columns(width)
    end })
    ui.fieldLabel = Page.Label(ui.geometry, "GameFontHighlight")
    ui.fieldLabel:SetPoint("RIGHT", ui.geometry, "LEFT", -6, 0)
    ui.fieldLabel:SetWidth(94)
    ui.resetFields = Page.Button(ui.geometry, "Reset", 80, 26, ResetFields)
    ui.resetFields:SetPoint("LEFT", ui.geometry, "RIGHT", 6, 0)
    ui.hint = P.T.Font(body, "GameFontHighlight", "", P.T.colors.text, P.T.EditorRole("editorSection"))
    ui.hint:SetJustifyH("LEFT")
    ui.hint:SetWordWrap(false)
    ui.hint:SetPoint("TOPLEFT", body, "TOPLEFT", 8, -12)
    local function ZoomLayout()
        if not ui.showAs or not body:IsVisible() or P.Combat() then return end
        if ui.live and not ui.sizingPreview then ReflowColumn(ui) else ui.showAs.room = nil end
    end
    ui.zoomBar = P.PreviewToolbar.New(body, { actions = ui.zoom.actions, hint = ui.hint, onZoomLayout = ZoomLayout })
    ui.zoomBar:SetPoint("TOPLEFT", body, "TOPLEFT", 6, -6)
    local details = CreateFrame("Frame", nil, body)
    ui.hintHit = details
    details:SetAllPoints(ui.hint)
    details:EnableMouse(true)
    details:SetScript("OnEnter", function(self)
        if not P.Combat() then Page.ShowTip(self, ui.listTitle, ui.summary) end
    end)
    details:SetScript("OnLeave", Page.HideTip)
    ui.simulate:ClearAllPoints()
    Page.ButtonText(ui.simulate, Tr("Animate"))
    ui.targets = CreateFrame("Frame", nil, body, "BackdropTemplate")
    ui.targets:SetPoint("TOPRIGHT", body, "TOPRIGHT", -6, -38)
    ui.targets:SetSize(ui.width, 162)
    ui.targets:SetFrameLevel(body:GetFrameLevel() + 80)
    ui.targets:EnableMouse(true)
    P.T.ApplyBackdrop(ui.targets, P.T.colors.panel, P.T.colors.border)
    ui.targets:Hide()
    ui.openSpecialization = function()
        if P.Combat() then return end
        if not ui.classPicker then
            ui.width = max(240, min(520, (body:GetWidth() or 0) - 12))
            ui.targets:SetWidth(ui.width)
            Page.BuildTargetPicker(ui, ui.targets)
        end
        ui.targets:SetHeight(Page.PaintTargetPicker(ui))
        ui.targets:SetShown(not ui.targets:IsShown())
    end
end

-- "Show it as": the drawn cooldown bar held in one sample state by the
-- runtime's own paths (S.CooldownManagerPreviewState). Menu state only:
-- nothing is saved and the live bars keep their real state. Animate sits
-- on the canvas beside them; turning it on lets the samples play.
local SHOW_AS = {
    { "ready", "Ready" }, { "cooldown", "On cooldown" }, { "alert", "Spell alert" }, { "range", "Out of range" },
    { "combat", "Combat test" },
}
local AURA_STATES = { { "rest", "Default" }, { "active", "Active" } }
local TIME_STATES = { { 25, "25%" }, { 50, "50%" }, { 75, "75%" }, { 100, "100%" } }
local function SetChip(bar, index, state, label)
    local chip = bar.chips[index]
    if chip.state == state and chip.title == label then return end
    chip.state, chip.title = state, label
    Page.ButtonText(chip, label)
    bar.room, bar.state = nil, nil
end
local function Samples(ui)
    local slot = Page.selected
    local kind, bar = Page.Kind(slot), ui.showAs
    local keys = CDM.KEYS[slot]
    local stacks = kind == CDM.KIND.AURA_BAR and P.Get(ID, keys.barStacks)
    local states = kind == CDM.KIND.COOLDOWN and SHOW_AS or kind == CDM.KIND.AURA_ICON and AURA_STATES or TIME_STATES
    if stacks then states = Page.StackSamples(slot) end
    local mode = stacks and "stacks" or kind
    local reset = ui.stateSlot ~= slot or ui.stateKind ~= mode
    ui.stateSlot, ui.stateKind = slot, mode
    local canShift = Page.Relevant(slot, "emptyX") and (P.Get(ID, keys.emptyX) ~= 0 or P.Get(ID, keys.emptyY) ~= 0)
    ui.canShift = canShift
    if reset or not canShift then ui.emptyExample = nil end
    if reset then ui.extraState = nil end
    local count, found = 0, false
    for _, pair in ipairs(states) do
        if pair[1] ~= "range" or not (Page.Relevant(slot, "digitsOnly") and P.Get(ID, keys.digitsOnly)) then
            count = count + 1
            if ui.sampleState == pair[1] then found = true end
            SetChip(bar, count, pair[1], type(pair[1]) == "number" and pair[2] or Tr(pair[2]))
        end
    end
    -- The situation the last setting asked for gets one more chip (CooldownManagerSamples.lua).
    if not reset and not found and Page.SampleTitle(ui.sampleState) then ui.extraState, found = ui.sampleState, true end
    if ui.extraState then
        count = count + 1
        SetChip(bar, count, ui.extraState, Page.SampleTitle(ui.extraState))
    end
    if reset or not found then
        local first = stacks and math.ceil(#states / 2) or 1
        -- Icons that hide while ready are edited on cooldown.
        if kind == CDM.KIND.COOLDOWN and P.Get(ID, keys.hideReady) then first = 2 end
        ui.sampleState, ui.sampleSetting = states[first][1], nil
    end
    if canShift then
        count = count + 1
        SetChip(bar, count, "empty", Tr("Empty anchor"))
    end
    if bar.count ~= count or bar.mode ~= mode then
        bar.count, bar.mode, bar.room, bar.state = count, mode, nil, nil
        Page.SetRaw(bar.caption, Tr(stacks and "Stacks" or "Show it as"))
        for i, chip in ipairs(bar.chips) do chip:SetShown(i <= count) end
    end
end
local function LayShowAs(ui, room)
    local bar = ui.showAs
    local x, y = math.ceil(bar.caption:GetStringWidth() or 0) + 8, 0
    for i = 1, bar.count or 0 do
        local chip = bar.chips[i]
        local width = P.MenuWorkspace.TabWidth(chip, 48)
        if x > 0 and x + width > room then x, y = 0, y + 26 end
        chip:SetWidth(width)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -y)
        x = x + width + 4
    end
    -- Animate owns the bottom right corner. Lift the chips if their last row needs that space.
    local lift = x + ui.snap:GetWidth() + 6 + ui.simulate:GetWidth() > room and ui.simulate:GetHeight() + 4 or 0
    bar.room = room
    bar:SetSize(room, y + 22)
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", ui.canvas, "BOTTOMLEFT", 8, 8 + lift)
    bar.inset = 8 + lift + bar:GetHeight()
end
local function ShowAs(ui, state)
    if P.Combat() then return end
    if state == "empty" then
        ui.emptyExample = not ui.emptyExample
        return ui.PaintPreview()
    end
    ui.sampleState, ui.sampleStamp, ui.sampleSetting = state, (ui.sampleStamp or 0) + 1, nil
    if Page.simulating then Page.SetSimulate(false) else ui.PaintPreview() end
end
function Page.BuildShowAs(ui)
    local canvas = ui.canvas
    local bar = CreateFrame("Frame", nil, ui.previewBody)
    bar:SetFrameLevel(canvas:GetFrameLevel() + 40)
    bar:SetSize(1, 22)
    bar.caption = Page.Label(bar, "GameFontDisableSmall", "Show it as", "muted")
    bar.caption:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -5)
    bar.chips = {}
    local function ChooseSample(self) ShowAs(ui, self.state) end
    local function Hint(self)
        if self.state == "combat" then
            Page.ShowTip(self, self.title, Tr("Shows a cooldown in combat, including hidden items, gaps and your current form and talents."))
        elseif self.state == "empty" then
            Page.ShowTip(self, self.title, Tr("Moves the sample by the extra offset for an empty parent bar."))
        end
    end
    for i = 1, 7 do
        local chip = Page.Button(bar, "", 64, 22, ChooseSample)
        P.HM.MarkSegmentChoice(chip)
        chip:HookScript("OnEnter", Hint)
        chip:HookScript("OnLeave", Page.HideTip)
        bar.chips[i] = chip
    end
    ui.showAs, ui.sampleState = bar, "ready"
    ui.simulate:SetFrameLevel(canvas:GetFrameLevel() + 40)
    ui.snap = P.PreviewSnap.Button(ui.previewBody)
    ui.snap:SetFrameLevel(canvas:GetFrameLevel() + 40)
    ui.snap:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -8, 8)
    ui.simulate:SetPoint("RIGHT", ui.snap, "LEFT", -6, 0)
end

-- After each render: the lit chip of the held state (none while Animate plays).
function Page.PaintShowAs(ui, frame)
    local bar = ui.showAs
    local state = not Page.simulating and ui.sampleState or nil
    local shown = frame ~= nil and ui.scope ~= "all"
    bar:SetShown(shown)
    if not shown then return end
    if frame.allHidden and state == "combat" then
        Page.SetRaw(ui.message, Tr("Select Ready to edit the icons hidden in this example."))
        ui.message:Show()
    end
    if bar.state == state and bar.empty == ui.emptyExample then return end
    bar.state, bar.empty = state, ui.emptyExample
    for i = 1, bar.count do
        local chip = bar.chips[i]
        chip:SetActive(chip.state == state or chip.state == "empty" and ui.emptyExample == true)
    end
end

local function PreviewSize(ui)
    local w, h = ui.previewBody:GetWidth() or 0, ui.previewBody:GetHeight() or 0
    local frame = ui.preview and ui.preview.frame
    if w <= 0 and frame then w = frame:GetWidth() or 0 end
    if h <= 0 and frame then h = frame:GetHeight() or 0 end
    return w, h
end

-- Resolving anchors (even GetWidth) may synchronously fire OnSizeChanged.
-- Let the outer measurement consume the result, including the final canvas size.
function Page.PreviewSizeChanged(ui)
    if ui.sizingPreview then return false end
    ui.sizingPreview = true
    local pw, ph = PreviewSize(ui)
    local cw, ch = ui.canvas:GetWidth() or 0, ui.canvas:GetHeight() or 0
    ui.sizingPreview = nil
    return pw ~= ui.previewW or ph ~= ui.previewH or cw ~= ui.canvasW or ch ~= ui.canvasH
end

Page.PreviewSize = PreviewSize

local function LayoutHeader(ui, w, all)
    local instruction = Tr(all and "Click a bar to change only that one" or "Click a part to change it")
    local caption = ui.summary or instruction
    Page.SetRaw(ui.hint, caption)
    local needed = CaptionWidth(ui.hint)
    ui.hint:SetWidth(min(w, needed))
    if needed > w and ui.hint.IsTruncated and ui.hint:IsTruncated() then
        ui.summary = caption
        local first = caption:match("^(.-)  ·  ")
        Page.SetRaw(ui.hint, first and first .. "  ···" or Tr("Details") .. "  ···")
    elseif caption == instruction then
        ui.summary = nil
    end
    ui.hintHit:SetShown(ui.summary ~= nil)
    -- The first layout needs the actions' visibility before it reserves toolbar rows.
    if ui.showingAll == nil then ui.zoomBar:Refresh() end
    return 14 + ui.zoomBar:Layout(w)
end

-- A font refresh shares the menu zoom callback. Size and content changes
-- still use the full painter. Remeasure the rows of an already mounted view.
function ReflowColumn(ui)
    if ui.scope == "multiDot" then return ui.PaintPreview() end
    local all, bar = ui.scope == "all", ui.showAs
    local mounted
    if all then
        mounted = ui.overviewGroup and ui.overviewGroup:IsShown()
    else
        mounted = ui.fieldSlot == Page.selected and bar:IsShown() and bar.room
    end
    if ui.showingAll ~= all or not mounted or Page.PreviewSizeChanged(ui) then
        bar.room = nil
        return ui.PaintPreview()
    end
    local top = LayoutHeader(ui, all and ui.overviewW or ui.fieldWidth, all)
    local moved = top ~= ui.canvasTop
    if moved then
        ui.sizingPreview = true
        ui.canvasTop = top
        ui.canvas:SetPoint("TOPLEFT", ui.previewBody, "TOPLEFT", 6, -top)
        ui.canvasH = ui.canvas:GetHeight() or 0
        ui.sizingPreview = nil
    end
    if all then
        if moved or ui.overviewScale ~= Page.Scale(ui.canvas) then
            Overview(ui, ui.overviewW, max(80, ui.previewH - ui.canvasBottom - top))
        else
            ReflowNames(ui)
        end
        return
    end
    LayShowAs(ui, bar.room)
    local inset = max(8 + ui.simulate:GetHeight(), bar.inset)
    local scale = Page.Scale(UIParent) / Page.Scale(ui.canvas)
    -- Render already records the space for the plus tile in game units.
    local room = (Page.PREVIEW_PLUS + Page.PREVIEW_PLUS_GAP) / scale
    if not moved and inset == ui.bottomInset and ui.handle.room == room then return end
    ui.bottomInset = inset
    Page.PaintBar(ui)
end

function Page.PaintColumn(ui)
    local dots = ui.scope == "multiDot"
    local all = ui.scope == "all" or dots
    if not dots then Page.MatchSample(ui) end
    ui.sizingPreview = true
    ui.previewW, ui.previewH = PreviewSize(ui)
    local w = max(180, floor(ui.previewW or 0) - 12)
    if ui.targets:IsShown() then Page.PaintTargetPicker(ui) end
    ui.summary = all and ui.sampleNote or not all and Page.SampleHint(ui) or nil
    if dots then ui.summary = Tr("Click a DoT for spell options. Right-click to change the preview. Drag to move.") end
    ui.geometry:SetShown(not all)
    local label = FieldSuffixes(ui).label
    if not all then Page.SetRaw(ui.fieldLabel, label and Tr(label) or Page.ShortName(Page.selected)) end
    local footer = all and 0 or Geometry(ui, w)
    local bottom = 40 + footer
    local top = LayoutHeader(ui, w, all)
    ui.canvasTop, ui.canvasBottom = top, bottom
    ui.canvas:SetPoint("TOPLEFT", ui.previewBody, "TOPLEFT", 6, -top)
    ui.canvas:SetPoint("BOTTOMRIGHT", ui.previewBody, "BOTTOMRIGHT", -6, bottom)
    ui.canvasW, ui.canvasH = ui.canvas:GetWidth() or 0, ui.canvas:GetHeight() or 0
    ui.sizingPreview = nil
    ui.status:SetWidth(w)
    ui.status:Hide()
    if ui.showingAll ~= all then
        ui.showingAll = all
        if all then
            Page.PaintPreviewIcons(ui, nil, false)
            ui.handle:Hide()
            ui.message:Hide()
            ui.showAs:Hide()
            if S.CooldownManagerReleasePreview then S.CooldownManagerReleasePreview(ui.stage) end
        else
            Page.ReleaseOverview(ui)
        end
    end
    if dots then
        Page.PaintDotPreview(ui, w, max(80, (ui.previewH or 0) - bottom - top))
        return true
    end
    if ui.dotPreview and ui.dotPreview:IsShown() then
        ui.dotPreview:Hide()
        ui.simulate:Show()
        ui.snap:Show()
    end
    if all then
        Overview(ui, w, max(80, (ui.previewH or 0) - bottom - top))
        ui.simulate:SetEnabled(not Page.ForeignSpec() and S.CooldownManagerSimulate ~= nil and Page.Running())
        ui.simulate:SetActive(Page.simulating == true)
        return true
    end
    -- Measure wrapped rows before the runtime fits the spells.
    ui.bottomInset = 8 + ui.simulate:GetHeight()
    do
        Samples(ui)
        local room = max(1, floor((ui.canvasW > 0 and ui.canvasW or w) - 16))
        if ui.showAs.room ~= room then LayShowAs(ui, room) end
        ui.bottomInset = max(ui.bottomInset, ui.showAs.inset)
    end
    if ui.grid then ui.grid:Refresh() end
end
