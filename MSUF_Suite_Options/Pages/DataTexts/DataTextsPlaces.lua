local _, P = ...
local Suite, M, T, Tr = P.Suite, P.M, P.T, P.Tr
local Registry, Picker, Preview = P.DataTextsRegistry, P.DataTextsSourcePicker, P.DataTextsPreview
local ID = "dataTexts"
local Places = {}
P.DataTextsPlaces = Places

local quick = {
    { "clock", "Clock", "21:47" }, { "fps", "FPS", "144" }, { "latency", "Latency", "23 ms" },
    { "gold", "Gold", "12,345" }, { "durability", "Durability", "96%" }, { "bags", "Bag space", "42/128" },
    { "coordinates", "Coordinates", "48.2, 61.7" }, { "specialization", "Specialization", "Arms" }, { "friends", "Friends", "7" },
    { "guild", "Guild", "23" }, { "mail", "Mail", "2 new" },
}
local short = { bags = "Bags", guild = "Guild", friends = "Friends" }

function Places.Selected(ui, bar)
    local slot = ui and ui.inspectedKey and tonumber(ui.inspectedKey:match("^place(%d+)$"))
    if slot then return slot end
    for i = 1, Suite.DataTextSlotLimit do
        if Registry.PlaceListed(bar, i) then return i end
    end
    return 1
end

local function Cell(parent, width, height, check)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    P.HM.SkipHistoryCheckpoint(button)
    local panel = T.Panel(button, nil, T.colors.panel2, T.colors.borderSoft)
    panel:SetAllPoints(button)
    panel:EnableMouse(false)
    button.panel = panel
    local function Line(template, y)
        local text = T.Font(panel, template, "", T.colors.text)
        text:SetPoint("LEFT", panel, "LEFT", 2, y)
        text:SetPoint("RIGHT", panel, "RIGHT", check and y > 0 and -28 or -2, y)
        text:SetJustifyH("CENTER")
        text:SetWordWrap(false)
        return text
    end
    button.value = Line(height > 48 and "GameFontNormal" or "GameFontHighlightSmall", 10)
    button.name = Line("GameFontHighlightSmall", -10)
    button:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    return button
end

local function Select(button, on)
    button.selected = on
    P.PreviewInteraction.Outline(button.panel, on, 2)
    if button.tick then T.PaintMenuCheck(button.box, button.checkFill, button.tick, on) end
    local color = on and T.colors.text or T.colors.muted
    button.value:SetTextColor(color[1], color[2], color[3])
    button.name:SetTextColor(color[1], color[2], color[3])
end

local function SelectSlot(button)
    if button.skipDragClick or P.Combat() then return end
    P.DataTextsShell.SelectPlace(button.slot)
end

-- The check on a place: off hides the place on the bar and keeps its data.
local function ShownCheck(button)
    local check = CreateFrame("Button", nil, button)
    check:SetSize(18, 18)
    check:SetPoint("TOPRIGHT", button, "TOPRIGHT", -1, -1)
    check.box, check.fill, check.tick = T.MenuCheck(check)
    check.box:SetPoint("CENTER", check, "CENTER")
    check.box:SetSize(15, 15)
    check.fill:SetSize(13, 13)
    check.tick:SetSize(10, 10)
    check:SetScript("OnClick", function()
        local key = button.dataKey .. "Hidden"
        if not P.Combat() then P.Set(ID, key, not P.Get(ID, key)) end
    end)
    M.AddTooltip(check, Tr("Show on the bar"))
    button.showCheck = check
end

-- Reuse the preview's guarded slot drag, including the drop marker and profile check.
local function SlotList(env, row, bar, slot)
    local host = CreateFrame("Frame", nil, row.frame)
    local columns = math.max(3, math.min(6, math.floor((env.controlWidth + 4) / 68)))
    local width = (env.controlWidth + 4) / columns - 4
    local list = { host = host, sample = host, slots = {}, entries = {}, pixel = 1, fit = 1, options = {
        onMove = function(from, to) P.DataTextsShellEditors.MoveSlot(bar, from, to) end } }
    row.places = list
    host:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16, 0)
    host:SetWidth(env.controlWidth)
    host:EnableMouse(true)
    host:SetScript("OnHide", function() Preview.CancelDrag(list) end)
    for i = 1, Suite.DataTextSlotLimit do
        local button = Cell(host, width, 44)
        button.slot, button.dataKey = i, "bar" .. bar .. "Slot" .. i
        button.value:SetText(tostring(i))
        button:SetScript("OnClick", SelectSlot)
        ShownCheck(button)
        Preview.BindSlotDrag(list, button)
        list.slots[i] = button
    end
    local add = T.Button(host, "+", width, 44)
    T.SkinSuccessButton(add) -- green, as the "+" that adds a bar
    add:SetScript("OnClick", function(self) P.DataTextsShell.AddData(self) end)
    P.HM.SkipHistoryCheckpoint(add)
    M.AddTooltip(add, Tr("Add data"), function() return add.hint end)
    list.add = add
    local function Place(button, index)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", host, "TOPLEFT", (index % columns) * (width + 4), -math.floor(index / columns) * 48)
    end
    local function Refresh()
        Preview.CancelDrag(list)
        list.config = P.S.Config(ID)
        list.rawConfig = list.config
        local count = 0
        for i, button in ipairs(list.slots) do
            local source = Registry.PlaceSource(bar, i)
            button.dataChoice = list.config[button.dataKey]
            button:SetShown(source ~= nil)
            if source then
                Place(button, count)
                count = count + 1
                list.entries[count] = { button = button }
                local name = Suite.DataTextSources[Suite.DataTextSourceIndex[source]]
                button.name:SetText(Tr(short[source] or name))
                Select(button, i == slot)
                local hidden = list.config[button.dataKey .. "Hidden"] == true
                T.PaintMenuCheck(button.showCheck.box, button.showCheck.fill, button.showCheck.tick, not hidden)
                button.value:SetAlpha(hidden and 0.45 or 1)
                button.name:SetAlpha(hidden and 0.45 or 1)
            end
        end
        for i = #list.entries, count + 1, -1 do list.entries[i] = nil end
        local free = Registry.FirstFreePlace(bar)
        add.hint = free and Registry.PlaceLabel(free, bar) or Tr("This bar is full.")
        add:SetEnabled(free ~= nil and not P.Combat())
        Place(add, count)
        host:SetHeight((math.floor(count / columns) + 1) * 48)
    end
    Refresh()
    M.TrackRefresh(env.ctx, Refresh)
    return list
end

local function SourceTiles(env, row, list, bar, slot, block)
    local columns = math.max(1, math.min(3, math.floor((env.controlWidth + 6) / 120)))
    local width = (env.controlWidth + 6) / columns - 6
    local title = P.Text(row.frame, "", 16, 0, env.controlWidth, T.colors.muted)
    P.SetTranslatedText(title, Tr("Drag to move it. Pick below what place %d shows."):format(slot))
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", list.host, "BOTTOMLEFT", 0, -4)
    local top = math.max(24, math.ceil(title:GetStringHeight()) + 8)
    local more = 0
    for _, entry in ipairs(Picker.Choices("", true)) do if entry.available then more = more + 1 end end
    list.tiles = {}
    local function Choose(button)
        if P.Combat() or not button:IsVisible() or Registry.Bar() ~= bar then return end
        if not button.entry then
            Picker.Open(button, bar, slot, function() P.DataTextsShell.SelectPlace(slot) end)
        elseif Picker.Choose(bar, slot, button.entry) then
            P.DataTextsShell.SelectPlace(slot)
        end
    end
    for i = 1, #quick + 1 do
        local info = quick[i]
        local tile = Cell(row.frame, width, 57, true)
        tile:SetPoint("TOPLEFT", list.host, "BOTTOMLEFT", ((i - 1) % columns) * (width + 6), -top - math.floor((i - 1) / columns) * 63)
        tile:SetScript("OnClick", Choose)
        tile.box, tile.checkFill, tile.tick = T.MenuCheck(tile.panel)
        tile.box:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -3, -3)
        if info then
            tile.entry = { key = info[1], index = Suite.DataTextSourceIndex[info[1]] }
            tile.name:SetText(Tr(info[2]))
            tile.value:SetText(Tr(info[3]))
        else
            tile.name:SetText(Tr("All ..."))
            tile.value:SetText(Tr("%d more"):format(more - #quick))
            row.widgets[#row.widgets + 1] = tile
            M.RegisterControlMetadata(tile, P.Meta("suite_dataTexts", ID, block, "setting", env.sectionId), "Change data", "button")
        end
        list.tiles[i] = tile
    end
    M.TrackRefresh(env.ctx, function()
        local value, found = P.Get(ID, block), false
        for _, tile in ipairs(list.tiles) do
            local entry = tile.entry
            local match = entry and entry.index == value or not entry and not found and value ~= 1
            Select(tile, match)
            found = found or match
            tile:SetEnabled(not P.Combat() and (not entry or Suite.DataTextSourceAvailable(entry.key)))
        end
    end)
    return top + math.ceil(#list.tiles / columns) * 63
end

-- Source settings have one shared search owner. A place can open that exact row
-- without turning a shared setting into an independent bar setting.
local options = {
    gold = "trackAltGold", sessionGold = "trackAltGold", todayGold = "trackAltGold",
    fps = "fpsWarning", latency = "latencyWarning", homeLatency = "latencyWarning", fpsLatency = "fpsWarning",
    coordinates = "coordinateDecimals", durability = "durabilityWarning", hearth = "hearthItems",
    audio = "audioChannel", supplies = "suppliesLearn", itemLevel = "itemLevelEquipped", crests = "crestMode",
}

local function SourceLink(env, row, list, bar, slot, offset)
    local button = T.Button(row.frame, "Data options", env.controlWidth, 24)
    button:SetPoint("TOPLEFT", list.host, "BOTTOMLEFT", 0, -offset)
    P.HM.SkipHistoryCheckpoint(button)
    local function Target()
        local key = Registry.PlaceSource(bar, slot)
        if key == "bags" then return Registry.StyleKey(bar, "bagBadge") end
        if key == "memory" then return Registry.StyleKey(bar, "colorMemoryUnit") end
        return options[key]
    end
    button:SetScript("OnClick", function()
        local key = Target()
        if key and Registry.Bar() == bar and not P.Combat() then env.ui.mod.nav.Reveal(key) end
    end)
    list.sourceLink = button
    return function()
        local key = Target()
        local available = key and env.ui.mod.registry.PartOf(key) and not env.ui.mod.registry.Dropped(key)
        button:SetShown(available == true)
        if available then
            local label = Registry.PlaceSource(bar, slot) == "bags" and "Bag medallion" or "Data options"
            P.SetButtonText(button, Tr(label))
            return 30
        end
        return 0
    end
end

local function SourceOptions(env, row, list, bar, slot, offset)
    local source = Registry.PlaceSource(bar, slot)
    local name = source and Suite.DataTextSources[Suite.DataTextSourceIndex[source]] or "Add data"
    local title = P.Text(row.frame, name, 16, 0, env.controlWidth - 112, T.colors.text, "heading")
    list.heading = title
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", list.host, "BOTTOMLEFT", 0, -offset - 8)
    local remove = T.Button(row.frame, "Remove data", 108, 24)
    remove:SetPoint("TOPRIGHT", list.host, "BOTTOMRIGHT", 0, -offset)
    remove:SetScript("OnClick", function()
        if Registry.Bar() == bar and Registry.PlaceListed(bar, slot) then
            env.ui.mod.rows.SetPresence(env.ui.mod.registry.Part("place" .. slot), "bar" .. bar, false)
        end
    end)
    list.remove = remove
    offset = offset + 32
    local link = SourceLink(env, row, list, bar, slot, offset)
    -- The rows below hold only a loaded broker's name and a currency's ID.
    local choose = Picker.BuildDetails(env.ctx, row.frame, bar, slot, env.sectionId, 0, env.controlWidth)
    choose:ClearAllPoints()
    choose:SetPoint("TOPLEFT", list.host, "BOTTOMLEFT", 0, -offset)
    row.widgets[#row.widgets + 1] = choose
    local clock = {}
    for _, key in ipairs({ "clock24Hour", "clockSeconds", "clockSource" }) do
        local data = P.RuleRow("suite_dataTexts", ID, P.catalog[ID].rules[key], nil, "suite_dataTexts_clock")
        data.settingKey, data.controlId, data.sectionId = nil, nil, nil
        clock[#clock + 1] = data
    end
    local holder = CreateFrame("Frame", nil, row.frame)
    holder:SetPoint("TOPLEFT", list.host, "BOTTOMLEFT", 0, -offset)
    holder:SetWidth(env.controlWidth)
    local grid = P.W.SettingsRows(env.ctx, holder, { x = 0, y = 0, width = env.controlWidth, columns = 1, rows = clock })
    list.clock = grid.list
    for _, widget in ipairs(grid.list) do P.HM.ExcludeFromSearch(widget, holder) end
    local extra = -grid.bottomY
    holder:SetHeight(extra)
    M.TrackRefresh(env.ctx, function()
        local current = Registry.PlaceSource(bar, slot)
        local label = current and Suite.DataTextSources[Suite.DataTextSourceIndex[current]] or "Add data"
        P.SetTranslatedText(title, Tr(label))
        remove:SetShown(current ~= nil)
        holder:SetShown(current == "clock")
        local height = list.host:GetHeight()
        row.height = height + offset + (current == "clock" and extra or 0) + link() + 6
            + (choose:IsShown() and choose:GetHeight() + 6 or 0)
        row.frame:SetHeight(row.height)
    end)
    return -list.host:GetHeight() - offset
end

function Places.Build(env, row, spec)
    local block = spec.keys[1]
    local _, bar, slot = Registry.TemplateOf(block)
    local list = SlotList(env, row, bar, slot)
    local offset = SourceTiles(env, row, list, bar, slot, block)
    return SourceOptions(env, row, list, bar, slot, offset)
end
