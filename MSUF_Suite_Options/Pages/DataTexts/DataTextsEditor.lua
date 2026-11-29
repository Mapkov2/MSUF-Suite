local _, P = ...
local Page, W, M, Tr, HM = P.DataTextPage, P.W, P.M, P.Tr, P.HM
local PAGE, ID = "suite_dataTexts", "dataTexts"
local VISIBILITY_HELP = P.Help("Hide this bar when any selected condition is true.",
    "Health refers to your character. At full health the bar is hidden and cannot receive clicks. Edit Mode shows it for placement.")
local Editor = {}
P.DataTextEditor = Editor

local function Rules(bar, predicate)
    local result, prefix = {}, "bar" .. bar
    for _, rule in ipairs(P.Suite.DataTextBarControls(P.S.Config(ID), bar)) do
        if rule.key:match("^bar%d+") == prefix and predicate(rule, rule.key:sub(#prefix + 1)) then
            result[#result + 1] = rule
        end
    end
    return result
end

local function SelectSource(ctx, body, bar, slot, section, y, width, reveal)
    local key = "bar" .. bar .. "Slot" .. slot
    local meta = P.Meta(PAGE, ID, key, "setting", section)
    local button
    button = P.Button(ctx, body, "Choose data", 16, y, width, function()
        P.DataTextsSourcePicker.Open(button, bar, slot, function() P.Refresh() end)
    end, nil, meta)
    Page.Prepare({ { widget = button, meta = meta, label = Tr("Place %d"):format(slot) } }, section, reveal)
    M.TrackRefresh(ctx, function()
        P.SetButtonText(button, Tr("Change data"))
    end)
    return y - 42
end

local function MicroMenuControls(ctx, builder, body, prefix, section, y, width, reveal, fallbackY)
    local panel, bottom, previous
    local function Update()
        local menu = P.Suite.DataTextSourceIndex.microMenu
        local shown = P.Get(ID, prefix) == menu
        if previous == shown then return end
        previous = shown
        if shown and not panel then
            panel = CreateFrame("Frame", nil, body)
            panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
            local rules = P.catalog[ID].rules
            local soundRule = rules[prefix .. "MenuSound"]
            local menuRules = { soundRule, rules[prefix .. "MenuLabel"] }
            local nextY, entries = P.RuleGrid(ctx, panel, PAGE, ID, menuRules, -4, width, nil, section, 1)
            -- This lazy grid can be built halfway through the host's refresh.
            entries[1].widget:SetChecked(P.Get(ID, soundRule.key) == true)
            Page.Prepare(entries, section, reveal)
            Page.Button(ctx, panel, "Style the Blizzard Micro Bar", 16, nextY, width, Page.OpenMicroMenuSkin,
                prefix .. ".microSkin", section, reveal, function()
                    return P.Suite.Client.AddOnEnabled("MSUF_Suite_Skin")
                end)
            panel:SetSize(width + 32, 38 - nextY)
            bottom = y + nextY - 38
        end
        if panel then panel:SetShown(shown) end
        return shown and bottom or fallbackY
    end
    local function Refresh()
        if not body:IsVisible() then return end
        local height = Update()
        if height then P.FinishBody(builder, body, height) end
    end
    M.TrackRefresh(ctx, Refresh)
    body:HookScript("OnShow", Refresh)
    return Update() or fallbackY
end

-- A lazy host builds the place's controls when it first opens (P.LazySection).
local function Slot(ctx, builder, bar, slot, reveal)
    local prefix = "bar" .. bar .. "Slot" .. slot
    local section = PAGE .. "_bar" .. bar .. "_slot" .. slot
    local function Content(body)
        local width = (HM.GetSectionWidth(body) or builder.width) - 32
        local y = SelectSource(ctx, body, bar, slot, section, -18, width - 142, reveal)
        Page.Button(ctx, body, "Remove data", width - 120, -18, 136, function()
            P.SetMany(ID, P.Suite.DataTextRemoveSlotValues(P.S.Config(ID), bar, slot))
        end, prefix .. ".remove", section, reveal, function() return P.Get(ID, prefix) ~= 1 end)
        local bottom, details = P.DataTextsSourcePicker.BuildDetails(ctx, body, bar, slot, section, y, width)
        Page.Prepare(details, section, reveal)
        return MicroMenuControls(ctx, builder, body, prefix, section, y, width, reveal, bottom)
    end
    return P.LazySection(builder, section, Tr("Selected data"), true, {
        content = Content,
        shell = function(body)
            local entry = HM.GetSectionEntry(body)
            if entry then HM.SetSectionEnsureVisible(entry, reveal) end
        end,
        finish = function(body, y) P.FinishBody(builder, body, y) end,
    })
end

local function MoveSlot(bar, from, to, select, mode)
    local values = P.Suite.DataTextMoveSlotValues(P.S.Config(ID), bar, from, to)
    if values and P.SetMany(ID, values) then select(mode, to) end
end

local function SlotDetails(ctx, builder, bar, slot, reveal, select)
    local prefix = "bar" .. bar .. "Slot" .. slot
    local section = PAGE .. "_bar" .. bar .. "_slot" .. slot .. "_details"
    local rules = Rules(bar, function(rule)
        return rule.key:match("^bar%d+Slot%d+") == prefix and rule.key ~= prefix
            and rule.key ~= prefix .. "MenuLabel" and rule.key ~= prefix .. "MenuSound"
    end)
    Page.Rules(ctx, builder, section, Tr("Data settings"), rules, reveal, {
        open = true, extra = function(body, y, width)
            local function Move(offset) MoveSlot(bar, slot, slot + offset, select, "details") end
            Page.Button(ctx, body, "Move earlier", 16, y, (width - 6) / 2, function() Move(-1) end,
                prefix .. ".previous", section, reveal, function() return slot > 1 end)
            Page.Button(ctx, body, "Move later", 22 + (width - 6) / 2, y, (width - 6) / 2, function() Move(1) end,
                prefix .. ".next", section, reveal, function() return slot < P.Suite.DataTextSlotLimit end)
            return y - 40
        end,
    })
end

local LAYOUT = { Width = true, Height = true, Vertical = true, FullScreen = true, Dock = true, Layout = true,
    MinimapDock = true, MinimapDockGap = true }
local ESSENTIAL_STYLE = { Look = true, FontSize = true, ShowLabels = true, BackgroundEnabled = true }

local function Appearance(ctx, builder, bar, reveal)
    local section, prefix = PAGE .. "_bar" .. bar .. "_appearance", "bar" .. bar
    local body = builder:CollapsibleSection(section, Tr("Appearance"), 120, true)
    local width = (HM.GetSectionWidth(body) or builder.width) - 32
    local primary = Rules(bar, function(_, suffix) return LAYOUT[suffix] end)
    local y, entries = P.RuleGrid(ctx, body, PAGE, ID, primary, -18, width, nil, section)
    Page.Prepare(entries, section, reveal)
    local ownRule = P.catalog[ID].rules[prefix .. "StyleOverride"]
    local own = P.RuleRow(PAGE, ID, ownRule, nil, section)
    own.set = function(value)
        local values = { [ownRule.key] = value == true }
        if value and not P.Get(ID, ownRule.key) then
            for _, key in ipairs(P.Suite.DataTextStyleKeys) do values[P.Suite.DataTextBarStyleKey(bar, key)] = P.Get(ID, key) end
        end
        P.SetMany(ID, values)
    end
    local hint = P.Text(body, "Use the shared style or customize this bar. Switching on copies the current shared settings.",
        16, y - 8, width)
    y = y - 16 - math.max(16, hint:GetStringHeight())
    local row = W.SettingsRows(ctx, body, { x = 16, y = y, width = width, rows = { own }, columns = 1 })
    local ownEntries = { { rule = ownRule, widget = row.controls[ownRule.key] } }
    P.GateControls(ctx, ID, ownEntries)
    Page.Prepare(ownEntries, section, reveal)
    local style = Rules(bar, function(_, suffix) return ESSENTIAL_STYLE[suffix] end)
    y, entries = P.RuleGrid(ctx, body, PAGE, ID, style, row.bottomY - 8, width, nil, section)
    Page.Prepare(entries, section, reveal)
    local extra = Rules(bar, function(rule, suffix)
        return not rule.hidden and not LAYOUT[suffix] and not ESSENTIAL_STYLE[suffix] and suffix ~= "Name"
            and suffix ~= "Visibility" and not suffix:match("^Slot") and not suffix:match("^LoadCond")
    end)
    P.AttachRuleColors(body, Tr("Bar styling"), ID, extra)
    y, entries = P.RuleGrid(ctx, body, PAGE, ID, extra, y - 8, width, nil, section)
    Page.Prepare(entries, section, reveal)
    P.FinishBody(builder, body, y)
    local entry = HM.GetSectionEntry(body)
    if entry then HM.SetSectionEnsureVisible(entry, reveal) end
end

local function BarActions(ctx, body, bar, section, reveal, y, width)
    local prefix, half = "bar" .. bar, (width - 8) / 2
    Page.Button(ctx, body, "Apply preset to this bar", 16, y, half,
        function() ctx.dataTextWorkspace.presets(bar) end, prefix .. ".manage", section, reveal)
    Page.Button(ctx, body, "Duplicate bar", 24 + half, y, half, function()
        local target = P.Suite.DataTextNextBarID(P.S.Config(ID))
        if target then Page.ChangeBars(P.Suite.DataTextDuplicateBarValues(P.S.Config(ID), bar, target), target) end
    end, prefix .. ".duplicate", section, reveal, function()
        return P.Suite.DataTextNextBarID(P.S.Config(ID)) ~= nil
    end)
    local remove
    remove = P.Button(ctx, body, "Remove bar", 16, y - 38, half, function()
        Page.OpenBarRemoval(remove, bar)
    end, function() return true end)
    Page.Button(ctx, body, "All bars", 24 + half, y - 38, half,
        function() ctx.dataTextWorkspace.choose("shared") end, prefix .. ".shared", section, reveal)
    return y - 78
end

-- Resets the bar's settings to their defaults but keeps it shown or hidden:
-- Show bar is the bar's own switch, and its default is off for every bar
-- but the first.
function Editor.ResetBar(bar)
    local shown = "bar" .. bar .. "Enabled"
    return P.ResetRules(ID, P.Suite.DataTextBarControls(P.S.Config(ID), bar), function(key)
        return key ~= shown and key or nil
    end)
end

local function BarSectionActions(ctx, body, bar, section, select)
    local prefix = "bar" .. bar
    local more
    more = P.AttachSectionReset(ctx, body, Tr("Bar %d"):format(bar),
        function() return Editor.ResetBar(bar) end, nil, function(popup)
            P.Button(ctx, popup, "Remove bar", 14, -76, 250, function()
                popup:Hide()
                Page.OpenBarRemoval(more, bar)
            end, function() return true end)
            popup:SetHeight(114)
        end)
    -- Search focuses the page-owned menu button and reveals its floating action.
    Page.Prepare({ { widget = more, label = "Remove bar",
        meta = P.Meta(PAGE, ID, prefix .. ".remove", "action", section) } }, section, function()
            select()
            more._msufSuiteOpenSectionPopup()
        end)
end

local function Header(ctx, builder, bar, select)
    local section, prefix = PAGE .. "_bar" .. bar, "bar" .. bar
    local body = builder:CollapsibleSection(section, Page.BarName(bar), 120, true)
    local width = (HM.GetSectionWidth(body) or builder.width) - 32
    local toggle = P.BindSectionSwitch(ctx, body, {
        label = Tr("Show bar"), displayLabel = Tr("Show bar"),
        get = function() return P.Get(ID, prefix .. "Enabled") end,
        set = function(value) P.Set(ID, prefix .. "Enabled", value == true) end,
        meta = P.Meta(PAGE, ID, prefix .. "Enabled", "setting", section),
    })
    Page.Prepare({ { widget = toggle, rule = P.catalog[ID].rules[prefix .. "Enabled"] } }, section, select)
    M.TrackRefresh(ctx, function() W.SetControlEnabled(toggle, not P.Combat()) end)
    local y, entries = P.RuleGrid(ctx, body, PAGE, ID, Rules(bar, function(_, suffix) return suffix == "Name" end),
        -18, width, nil, section)
    Page.Prepare(entries, section, select)
    local function Add(anchor)
        for slot = 1, P.Suite.DataTextSlotLimit do
            if P.Get(ID, prefix .. "Slot" .. slot) == 1 then
                P.DataTextsSourcePicker.Open(anchor, bar, slot, function() select("content", slot) end)
                return
            end
        end
    end
    local preview = P.DataTextsPreview.Build(ctx, body, bar, { x = 16, y = y, width = width, height = 222,
        stretch = true, selectedSlot = function() return Page.selections[bar].slot end,
        onSelect = function(slot) select("content", slot) end,
        onMove = function(from, to) MoveSlot(bar, from, to, select, "content") end, onAdd = Add })
    Page.Prepare({ { widget = preview.add, label = "Add data",
        meta = P.Meta(PAGE, ID, prefix .. ".addPlace", "action", section) } }, section, select)
    y = preview.bottomY - 8
    Page.Button(ctx, body, "Move in Edit Mode", 16, y, width, function() P.MoveOnScreen(ID, prefix, true) end,
        prefix .. ".move", section, select, function()
            return P.EditModeReady() and P.S.Status(ID) == "Active" and P.Get(ID, prefix .. "Enabled")
        end)
    BarSectionActions(ctx, body, bar, section, select)
    P.FinishBody(builder, body, BarActions(ctx, body, bar, section, select, y - 40, width))
    M.TrackRefresh(ctx, function()
        local entry = HM.GetSectionEntry(body)
        if entry and entry.label then P.SetTranslatedText(entry.label, Page.BarName(bar)) end
    end)
    local entry = HM.GetSectionEntry(body)
    if entry then HM.SetSectionEnsureVisible(entry, select) end
    return preview
end

local function SlotChoices(bar, selected)
    local values = {}
    for slot = 1, P.Suite.DataTextSlotLimit do
        local source = P.Get(ID, "bar" .. bar .. "Slot" .. slot)
        if source ~= 1 or slot == selected then
            values[#values + 1] = { value = slot,
                text = Tr("Place %d"):format(slot) .. " - " .. Tr(P.Suite.DataTextSources[source] or "None") }
        end
    end
    return values
end

function Editor.Build(ctx, builder, bar, view, select)
    local state = Page.selections[bar] or { mode = "content", slot = 1 }
    Page.selections[bar] = state
    local preview = Header(ctx, builder, bar, select)
    local body = builder:Section(Tr("Settings"), 160)
    if body.title then body.title:Hide() end
    for _, entry in ipairs(builder.layoutEntries) do
        if entry.frame == body then entry.gap = 8 end
    end
    local width = HM.GetSectionWidth(body) or builder.width
    local slotPicker, deck
    local sections = {}
    deck = Page.Deck(ctx, body, width, -78, function(height) P.FinishBody(builder, body, -78 - height, 0) end, true)
    local function Choose(mode, slot)
        state.mode, state.slot = mode or state.mode, slot or state.slot
        if slotPicker then slotPicker:SetValue(state.slot) end
        local selectedSlot = state.slot
        local inspector = deck:Select("slot" .. selectedSlot, function(item, child, childBuilder)
            local function Reveal() select("details", selectedSlot) end
            item.content = Slot(child, childBuilder, bar, selectedSlot, function() select("content", selectedSlot) end)
            item.details = Page.LazySection(child, childBuilder, PAGE .. "_bar" .. bar .. "_slot" .. selectedSlot .. "_details",
                Tr("Data settings"), Reveal, function(proxy) SlotDetails(child, proxy, bar, selectedSlot, Reveal, select) end)
        end)
        local target = mode == "content" and inspector.content or mode == "details" and inspector.details.body
            or sections[mode] and sections[mode].body
        if target then Page.OpenSection(target) end
        preview:SetSelectedSlot(state.slot)
    end
    slotPicker = M.BindDropdownAt(ctx, body, "Selected data", 16, -12,
        function() return SlotChoices(bar, state.slot) end, width - 32,
        function() return state.slot end, function(slot) Choose("content", slot) end,
        P.Meta(PAGE, ID, "bar" .. bar .. ".view.slot", "ephemeral", PAGE .. "_bar" .. bar))
    Choose()
    sections.appearance = Page.LazySection(ctx, builder, PAGE .. "_bar" .. bar .. "_appearance", Tr("Appearance"),
        function() select("appearance") end, function(proxy) Appearance(ctx, proxy, bar, function() select("appearance") end) end)
    sections.visibility = Page.LazySection(ctx, builder, PAGE .. "_bar" .. bar .. "_visibility", Tr("Visibility"),
        function() select("visibility") end, function(proxy)
            Page.Rules(ctx, proxy, PAGE .. "_bar" .. bar .. "_visibility", Tr("Visibility"),
                Rules(bar, function(_, suffix) return suffix == "Visibility" or suffix:match("^LoadCond") end),
                function() select("visibility") end, { help = VISIBILITY_HELP })
        end)
    view.select, view.preview, view.deck, view.slotPicker = Choose, preview, deck, slotPicker
    view.sections = sections
end
