local _, P = ...
local Suite, M, T, Tr = P.Suite, P.M, P.T, P.Tr
local Page, Registry = P.DataTextPage, P.DataTextsRegistry
local ID = "dataTexts"
local Looks = {}
P.DataTextsLooks = Looks

-- Use the catalog's global palette write, including just Look and CustomColors on independent bars.
local function Palettes()
    local base, keys = { look = 2 }, {}
    P.catalog[ID].look.extra(base, 2, P.S.Config(ID))
    for key in pairs(base) do keys[#keys + 1] = key end
    table.sort(keys)
    local function Values(index)
        if not Suite.DataTextLooks[index] then return end
        local values = {}
        for key, value in pairs(base) do values[key] = value == 2 and index or value end
        return values
    end
    return keys, Values
end

local function Config()
    local current = P.S.Config(ID)
    return setmetatable({}, { __index = function(_, key)
        local value = current[key]
        if value ~= nil then return value end
        local rule = P.catalog[ID].rules[key]
        return rule and rule.default
    end })
end
local Data = P.DataTextsPreviewData
-- Compact copies share the bar painter without building editing handles or motion drivers.
local function Strip(parent, config, bar, sources)
    local strip = rawget(parent, "strip")
    if not strip then
        strip = { pixel = 1, labels = {} }
        parent.strip = strip
        P.DataTextsPreview.Backdrop(strip, parent)
    end
    local style = Suite.DataTextEffectiveStyle(config, bar)
    P.DataTextsPreview.ValueColor(style)
    style.bagBadge = bar and style.bagBadge and not config["bar" .. bar .. "Vertical"] or false
    P.DataTextsPreview.PaintBackdrop(strip, style, style.borderEnabled and style.borderSize or 0)
    local font = Suite.ResolveFont(style.font) or Suite.GlobalFontPath()
    local count, prefix = 0, bar and "bar" .. bar .. "Slot"
    for i = 1, sources and #sources or Suite.DataTextSlotLimit do
        local block = prefix and prefix .. i or ""
        local source = sources and sources[i] or Suite.DataTextSourceKeys[config[block]]
        if source then
            count = count + 1
            local text = strip.labels[count] or parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            strip.labels[count] = text
            text:Show()
            text:SetWordWrap(false)
            text:SetJustifyH("CENTER")
            P.StylePreviewFont(text, font, math.min(13, style.fontSize), P.DataTextsPreview.Outlines[style.textOutline] or "OUTLINE",
                style.fontRendering, style.fontShadow, style.fontShadowOpacity, style.fontShadowDistance)
            local value = Data.Text(source, style, config, block)
            text:SetText(value ~= "" and value or Tr(Suite.DataTextSources[Suite.DataTextSourceIndex[source]]))
        end
    end
    local width = math.max(1, (parent:GetWidth() or 0) - 8) / math.max(1, count)
    for i, text in ipairs(strip.labels) do
        text:SetShown(i <= count)
        text:ClearAllPoints()
        text:SetPoint("LEFT", parent, "LEFT", 4 + (i - 1) * width, 0)
        text:SetWidth(width)
    end
end

local samples = { "fps", "clock", "gold", "durability" }
local function PaintCard(_, picture, values)
    local strip = rawget(picture, "bar")
    if not strip then
        local chrome = M.PreviewHelpers
        if chrome and chrome.ApplyPreviewChrome then chrome.ApplyPreviewChrome(picture, "canvas", T) end
        strip = CreateFrame("Frame", nil, picture)
        strip:SetPoint("LEFT", picture, "LEFT", 10, 0)
        strip:SetPoint("RIGHT", picture, "RIGHT", -10, 0)
        strip:SetHeight(26)
        picture.bar = strip
        strip:SetScript("OnSizeChanged", function() Strip(strip, strip.config, nil, samples) end)
    end
    strip.config = Config()
    strip.config.look = values and values.look
    if values then strip.config.customColors = values.customColors end
    Strip(strip, strip.config, nil, samples)
end

local function Block(frame, color, x, y, w, h)
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(color[1], color[2], color[3], 1)
    line:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    line:SetSize(w, h)
    return line
end

local function PaintPreset(item, frame)
    if rawget(frame, "screen") then return end
    local screen = T.Panel(frame, nil, T.colors.panel, T.colors.borderSoft)
    screen:SetPoint("CENTER")
    screen:SetSize(102, 42)
    frame.screen = screen
    local key, accent = item.key, T.colors.accent
    if key == "infoTop" or key == "infoBottom" then
        Block(screen, accent, 3, key == "infoTop" and 3 or 34, 96, 5)
    elseif key == "minimap" then
        Block(screen, T.colors.borderSoft, 75, 4, 22, 22)
        Block(screen, accent, 75, 28, 22, 4)
    elseif key == "microMenu" then
        Block(screen, accent, 83, 31, 14, 7)
    elseif key == "antique" then
        Block(screen, accent, 26, 34, 50, 5)
        local badge = Block(screen, { .9, .7, .3 }, 20, 29, 13, 13)
        badge:SetTexture("Interface\\AddOns\\MSUF_Suite_DataTexts\\Media\\BagMedallion.tga")
    elseif key == "modern" then
        Block(screen, T.colors.text, 2, 2, 98, 3)
        Block(screen, accent, 43, 2, 16, 4)
    else
        local box = T.Panel(screen, nil, T.colors.panel, accent)
        box:SetPoint("BOTTOM", screen, "BOTTOM", 0, 3)
        box:SetSize(72, 10)
        T.Font(box, "GameFontHighlightSmall", "+", accent):SetPoint("CENTER")
    end
end

local presetNames = {
    infoTop = "Top bar", infoBottom = "Bottom bar", minimap = "Under the minimap", microMenu = "Game menu button",
    antique = "Bags, armor, clock", modern = "Slim modern bar", empty = "Empty bar",
}

local function Presets()
    local list = {}
    for _, preset in ipairs(Suite.DataTextPresets) do
        local key = preset.id
        list[#list + 1] = { key = key, name = presetNames[key] or preset.title,
            click = function() P.DataTextPresetPage.Apply(key, nil, Page.WorkspaceState().look) end }
    end
    if list[1].key == "empty" then table.insert(list, table.remove(list, 1)) end
    return list
end

local function RefreshTiles(page)
    if not page.built then return end
    local enabled = #Registry.Bars() < Registry.MAX_BARS and not P.Combat()
    for _, button in ipairs(page.rows[1].items) do
        button:SetEnabled(enabled)
    end
end

local function OpenShared()
    local ui = P.DataTextsShell.ui
    ui.mod.nav.SelectPart("bar")
end

local function Spec(keys, values)
    local cards = {}
    for _, index in ipairs({ 2, 1, 5, 6, 3 }) do
        cards[#cards + 1] = { key = index, name = P.catalog[ID].rules.look.choices[index], note = index == 6 and "Your class color" or nil }
    end
    return { id = ID, page = "suite_dataTexts", scope = "All data bars", columns = 2, pictureHeight = 82,
        title = "Pick a look for all data bars", caption = "Changes background, border and text colors.",
        looks = cards, keys = function() return keys end, values = values, paint = PaintCard,
        rows = { { kind = "tiles", title = "Add a ready-made bar", caption = "one click adds it to your screen",
            columns = 4, minWidth = 128, height = 94, items = Presets(), paint = PaintPreset } },
        wide = { title = "For all data bars", caption = "font, size, gold of all characters", click = OpenShared } }
end

-- Keep the camera and its editable sample. Other enabled bars use small clickable
-- strips in the same viewport. Recycle the visible rows even on very large profiles.
local function OpenBar(button)
    if not P.Combat() then P.DataTextsShell.ui.mod.adapter.SetScope("bar" .. button.bar) end
end

local function NewStrip(view)
    local button = CreateFrame("Button", nil, view.viewport)
    button:SetHeight(26)
    button:SetScript("OnClick", OpenBar)
    P.HM.SkipHistoryCheckpoint(button)
    button.title = T.Font(button, "GameFontHighlightSmall", "", T.colors.text)
    button.title:SetPoint("RIGHT", button, "LEFT", -8, 0)
    button.title:SetWordWrap(false)
    return button
end

local function PlaceStrip(view, button, prefix, top, width)
    if not view.mapUsed and P.Get(ID, prefix .. "MinimapDock") then
        local size = math.min(200, width, math.floor((view.viewHeight or 420) * .35))
        if size >= 80 then
            local map = view.overviewMap
            if not map then
                map = CreateFrame("Frame", nil, view.viewport)
                map.art = P.CreateMinimapPreviewArt(map)
                map.art:RefreshTerrain()
                view.overviewMap = map
            end
            map:ClearAllPoints()
            map:SetPoint("TOPRIGHT", view.viewport, "TOPRIGHT", -12, -top)
            map:SetSize(size, size)
            local config = P.S.Config("minimap")
            map.art:Paint(config, size / math.max(100, config.size or P.catalog.minimap.rules.size.default))
            map:Show()
            view.mapUsed = true
            top, width = top + size + 2, size
        end
    end
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", view.viewport, "TOPRIGHT", -12, -top)
    button:SetWidth(width)
    return top + 38
end

local function OverviewTools(ui, active)
    local view = ui.preview
    if not view.animate then
        local animate = T.Button(view.viewport, "Animate", 94, 24)
        animate:SetPoint("BOTTOMRIGHT", view.viewport, "BOTTOMRIGHT", -6, 6)
        P.HM.SkipHistoryCheckpoint(animate)
        animate:SetScript("OnClick", function()
            if P.Combat() then return end
            view.pauseSamples = not view.pauseSamples
            P.PreviewInteraction.Outline(animate, not view.pauseSamples, 1)
            view:Refresh()
        end)
        view.animate = animate
        local label = T.Font(view.viewport, "GameFontHighlightSmall", "", T.colors.text)
        label:SetPoint("BOTTOMLEFT", view.sample, "TOPLEFT", 0, 8)
        view.mainName = label
    end
    view.animate:SetShown(active)
    view.mainName:SetShown(active and view.sample:IsShown())
    if active then
        P.PreviewInteraction.Outline(view.animate, not view.pauseSamples, 1)
        if view.bar then view.mainName:SetText(Page.BarName(view.bar)) end
    end
end

local function Overview(ui, active)
    local view = ui.preview
    if not view then return end
    if active and view.strips and view.overviewWidth == view.width and view.overviewHeight == view.height
        and view.overviewRevision == P.dataRevision and view.overviewActive then return end
    local changed = view.overviewActive ~= active
    view.overviewActive = active
    if changed then view:Refresh() end
    OverviewTools(ui, active)
    view.mapUsed = false
    view.overviewWidth, view.overviewHeight, view.overviewRevision = view.width, view.height, P.dataRevision
    local strips = view.strips or {}
    view.strips = strips
    local shown = 0
    if active and P.Get(ID, "enabled") then
        local main = P.DataTextsShell.PreviewBar()
        local top = view.stageOffset and view.stageOffset > 0 and 104 or 16
        local limit = math.max(top, (view.viewHeight or 420) - 150)
        local width = math.max(120, (view.width or 420) - 138)
        for _, bar in ipairs(Registry.Bars()) do
            if shown > 0 and top > limit then break end
            local prefix = "bar" .. bar
            if bar ~= main and P.Get(ID, prefix .. "Enabled") then
                shown = shown + 1
                local button = strips[shown] or NewStrip(view)
                strips[shown], button.bar = button, bar
                top = PlaceStrip(view, button, prefix, top, math.min(width, math.max(180, P.Get(ID, prefix .. "Width"))))
                button.title:SetWidth(90)
                button.title:SetJustifyH("RIGHT")
                button.title:SetText(Page.BarName(bar))
                button:Show()
                Strip(button, Config(), bar)
            end
        end
    end
    if view.overviewMap and not view.mapUsed then view.overviewMap:Hide() end
    for i = shown + 1, #strips do strips[i]:Hide() end
end

local modes = { "Normal", "In combat", "Mouse over it" }
local function Sample(view, choice)
    local mode, bar = Suite.DataTextVisibility, Registry.Bar()
    if not bar then return end
    local prefix = "bar" .. bar
    local visibility = P.Get(ID, prefix .. "Visibility")
    local combat = choice == 2
    local hidden = visibility == mode.MOUSEOVER and choice ~= 3
        or combat and (visibility == mode.OUT_OF_COMBAT or P.Get(ID, prefix .. "LoadCondHideInCombat"))
        or not combat and (visibility == mode.IN_COMBAT or P.Get(ID, prefix .. "LoadCondHideOutOfCombat")
            and not P.Get(ID, prefix .. "LoadCondShowWhenInjured"))
    view.sampleMode = choice
    view.sample:SetAlpha(hidden and .2 or 1)
    for i, button in ipairs(view.samples) do P.PreviewInteraction.Outline(button, i == choice, 1) end
end

function Looks.Samples(ui)
    local view = ui.preview
    if not view then return end
    if not Registry.Bar() then
        if view.sampleRow then view.sampleRow:Hide() end
        view.sample:SetAlpha(1)
        return
    end
    if not view.sampleRow then
        local row = CreateFrame("Frame", nil, view.viewport)
        row:SetPoint("BOTTOMLEFT", view.viewport, "BOTTOMLEFT", 6, 6)
        row:SetSize(314, 24)
        view.sampleRow, view.samples = row, {}
        row.caption = T.Font(row, "GameFontHighlightSmall", Tr("Show me"), T.colors.muted)
        row.caption:SetPoint("LEFT")
        local x = 0
        for index, name in ipairs(modes) do
            local width = index == 1 and 66 or index == 2 and 84 or 112
            local button = T.Button(row, name, width, 24)
            button:SetPoint("LEFT", row, "LEFT", x, 0)
            x = x + width + 6
            P.HM.SkipHistoryCheckpoint(button)
            button:SetScript("OnClick", function() if not P.Combat() then Sample(view, index) end end)
            view.samples[index] = button
        end
    end
    local caption = view.width >= 380
    -- A preview too narrow for one line (stacking is off on Suite pages) gets the buttons above each other.
    local stacked = view.width < 66 + 84 + 112 + 12 + 12
    view.sampleRow.caption:SetShown(caption)
    view.samples[1]:ClearAllPoints()
    view.samples[1]:SetPoint("BOTTOMLEFT", view.sampleRow, "BOTTOMLEFT", caption and 70 or 0, 0)
    for i = 2, #view.samples do
        view.samples[i]:ClearAllPoints()
        if stacked then
            view.samples[i]:SetPoint("BOTTOMLEFT", view.samples[i - 1], "TOPLEFT", 0, 4)
        else
            view.samples[i]:SetPoint("LEFT", view.samples[i - 1], "RIGHT", 6, 0)
        end
    end
    view.sampleRow:Show()
    Sample(view, view.sampleMode or 1)
end

function Looks.Show(ui, active, paintFollows)
    local page = ui and ui.dataTextLooks
    if not page then return end
    Page.WorkspaceState().shared = not active and not Registry.Bar()
    if page.active == active then
        Looks.Samples(ui)
        return
    end
    -- The settings rows stay cached behind the looks; their writes reach them on the next paint.
    if active then ui.dataTextRowsStale = true end
    page:SetActive(active, paintFollows)
    local info = ui.preview and ui.preview.scopeInfo
    if info then P.SetTranslatedText(info.title, active and Tr("Click a bar to change only that one") or info.heading) end
    Overview(ui, active)
    Looks.Samples(ui)
    if active then RefreshTiles(page) end
end

function Looks.Attach(ctx, ui)
    local state = Page.WorkspaceState()
    local keys, values = Palettes()
    local shape = table.concat(keys, ",")
    if state.shape ~= shape then
        P.LookPage.Forget(ID)
        state.shape = shape
    end
    local page = P.LookPage.AttachShell(ui, Spec(keys, values))
    ui.dataTextLooks = page
    page.frame:HookScript("OnShow", function() RefreshTiles(page) end)
    if ui.preview then
        ui.preview.host:HookScript("OnSizeChanged", function()
            if page.active and page.frame:IsVisible() then Overview(ui, true) end
        end)
    end
    local tab = ui.selector and ui.selector.buttons and ui.selector.buttons[1]
    if tab then
        tab:HookScript("OnClick", function(_, mouse)
            if mouse ~= "RightButton" and not P.Combat() and not Registry.Bar() then Looks.Show(ui, true) end
        end)
    end
    M.TrackRefresh(ctx, function()
        if page.active then
            Overview(ui, true)
            page:Refresh()
            RefreshTiles(page)
        else
            Looks.Samples(ui)
        end
    end)
    Looks.Show(ui, not Registry.Bar() and not state.shared)
end
