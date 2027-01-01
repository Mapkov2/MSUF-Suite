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
local samples = { "fps", "clock", "gold", "durability" }
local miniStyle, miniConfig = { bagsPercent = true }, { clock24Hour = true }
local CARD_INSET = 7

-- A card can paint before its two side anchors have resolved. Use the grid's
-- explicit card width until the strip gets its own bounds.
local function LayoutCard(parent, width)
    local labels = parent.strip.labels
    width = width or parent:GetWidth()
    if not width or width <= 0 then width = parent:GetParent():GetParent():GetWidth() - 12 - 2 * CARD_INSET end
    local available = math.max(1, width - 8)
    parent.strip.width = width
    local columns = #samples
    for _, label in ipairs(labels) do
        label:SetText(label.fullSample)
        local measure = label.GetUnboundedStringWidth or label.GetStringWidth
        label.sampleWidth = measure(label)
        if label.sampleWidth + 10 > available / columns then columns = 2 end
    end
    local double = columns == 2
    local height = double and 56 or 38
    if parent:GetHeight() ~= height then parent:SetHeight(height) end
    local cell = available / columns
    for i, label in ipairs(labels) do
        local y = double and (i <= columns and 12 or -12) or 0
        label:ClearAllPoints()
        label:SetPoint("CENTER", parent, "CENTER", ((i - 1) % columns + .5) * cell - available / 2, y)
        label:SetSize(math.max(1, cell - 6), 22)
        if label.sampleWidth + 8 > cell then label:SetText(label.shortSample) end
    end
end

-- Give long sources their measured space before sharing any spare width.
local function LayoutStrip(button, strip, style, count)
    local inset = style.bagBadge and style.bagBadgeSize + 6 or 0
    local need = 0
    for i, label in ipairs(strip.labels) do
        label:SetShown(i <= count)
        if i <= count then
            label.sampleWidth = math.ceil(label:GetUnboundedStringWidth()) + 16
            need = need + label.sampleWidth
        end
    end
    local limit = button.limit - inset
    if need > limit then
        for i = count, 1, -1 do
            local label = strip.labels[i]
            if label.shortSample then
                label:SetText(label.shortSample)
                local width = math.ceil(label:GetUnboundedStringWidth()) + 12
                need = need + width - label.sampleWidth
                label.sampleWidth = width
                if need <= limit then break end
            end
        end
    end
    -- If even bare values won't fit, reserve the last cell for a count
    -- rather than rendering an entire row of ellipses.
    if need > limit then
        local total = count
        while count > 0 do
            local label = strip.labels[count]
            need = need - label.sampleWidth
            label:SetText(Tr("%d more"):format(total - count + 1))
            label.sampleWidth = math.ceil(label:GetUnboundedStringWidth()) + 12
            if count == 1 or need + label.sampleWidth <= limit then
                need = need + label.sampleWidth
                break
            end
            label:Hide()
            count = count - 1
        end
    end
    local width = math.min(button.limit, math.max(button.preferred, need + inset))
    button:SetWidth(width)
    local free = math.max(1, width - inset)
    local extra = math.max(0, free - need) / math.max(1, count)
    local ratio = math.min(1, free / math.max(1, need))
    for i = 1, count do
        local label = strip.labels[i]
        local cell = label.sampleWidth * ratio + extra
        label:ClearAllPoints()
        label:SetPoint("LEFT", button, "LEFT", inset + 3, 0)
        label:SetWidth(math.max(1, cell - 6))
        inset = inset + cell
    end
end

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
    if style.bagBadge then style.bagBadgeSize = math.min(style.bagBadgeSize, parent:GetHeight()) end
    P.DataTextsPreview.PaintBackdrop(strip, style, style.borderEnabled and style.borderSize or 0, parent:GetHeight())
    local font = sources and parent.menuFont or Suite.ResolveFont(style.font) or Suite.GlobalFontPath()
    strip.accent:SetHeight(sources and 3 or 2)
    local count, prefix = 0, bar and "bar" .. bar .. "Slot"
    for i = 1, sources and #sources or Suite.DataTextSlotLimit do
        local block = prefix and prefix .. i or ""
        local source = sources and sources[i] or not config[block .. "Hidden"] and Suite.DataTextSourceKeys[config[block]]
        if source then
            count = count + 1
            local text = strip.labels[count] or parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            strip.labels[count] = text
            text:Show()
            text:SetWordWrap(false)
            text:SetJustifyH("CENTER")
            local value = Data.Text(source, style, config, block, sources and source == "durability" and Tr("Armor"))
            if sources then
                -- Compare palettes in the readable menu typeface, independent of gameplay font effects.
                P.StylePreviewFont(text, font, 14, "OUTLINE", Suite.FontRendering.SMOOTH)
                text:SetTextColor(1, 1, 1, 1)
                text.fullSample = value
                local _, short = Data.Sample(source, style, miniConfig, "")
                _, text.shortSample = Suite.FormatDataText(nil, short, nil, style, source, short)
            else
                P.StylePreviewFont(text, font, parent.dense and 14 or 17, P.DataTextsPreview.Outlines[style.textOutline] or "OUTLINE",
                    style.fontRendering, style.fontShadow, style.fontShadowOpacity, style.fontShadowDistance)
                text:SetTextColor(1, 1, 1, 1)
                text:SetText(value ~= "" and value or Tr(Suite.DataTextSources[Suite.DataTextSourceIndex[source]]))
                local name, short = Data.Sample(source, style, config, block)
                text.shortSample = nil
                if name and name ~= "" and short ~= "" then
                    local _, display = Suite.FormatDataText(nil, short, nil, style, source, short)
                    text.shortSample = display
                end
            end
        end
    end
    if sources then return LayoutCard(parent) end
    LayoutStrip(parent, strip, style, count)
end

local function PaintCard(_, picture, values)
    T.ApplyMenuFont(picture:GetParent().name, nil, "card")
    local strip = rawget(picture, "bar")
    if not strip then
        local wash = picture:CreateTexture(nil, "BACKGROUND", nil, -7)
        wash:SetAllPoints(picture)
        wash:SetColorTexture(.31, .37, .44, .68)
        strip = CreateFrame("Frame", nil, picture)
        strip:SetPoint("LEFT", picture, "LEFT", CARD_INSET, 0)
        strip:SetPoint("RIGHT", picture, "RIGHT", -CARD_INSET, 0)
        strip:SetHeight(56)
        picture.bar = strip
        strip:SetScript("OnSizeChanged", function(self, width)
            if self.strip and width ~= self.strip.width and #self.strip.labels == #samples then LayoutCard(self, width) end
        end)
    end
    strip.menuFont = picture:GetParent().name:GetFont()
    local config = Config()
    config.look = values and values.look
    if values then config.customColors = values.customColors end
    Strip(strip, config, nil, samples)
end

local INK, LIGHT, GOLD = { .04, .07, .10 }, { .96, .98, 1 }, { 1, .80, .42 }
local CIRCLE = "Interface\\AddOns\\MSUF_Suite_Modules\\Media\\Minimap\\Circle.tga"
local MINI_WIDTH, MINI_HEIGHT = 188, 88

-- Fixed-size details attach to the nearest screen edge. Bands span the
-- remaining width as the grid switches between one, two and three columns.
local function Block(frame, color, x, y, w, h, texture, anchor)
    local block = frame:CreateTexture(nil, "ARTWORK", nil, frame.nextLayer)
    frame.nextLayer = frame.nextLayer + 1
    if texture then
        block:SetTexture(texture)
        block:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    else
        block:SetColorTexture(color[1], color[2], color[3], 1)
    end
    anchor = anchor or "TOPLEFT"
    block:SetPoint(anchor, frame, anchor, x, -y)
    block:SetHeight(h)
    if w then block:SetWidth(w) else block:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -x, -y) end
end

local function MiniValue(screen, source, anchor, x, y, width, color)
    local _, value = Data.Sample(source, miniStyle, miniConfig, "")
    if source == "fps" then value = Tr("%d FPS"):format(value) end
    local label = screen:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("CENTER", screen, anchor, x, -y)
    label:SetSize(width, source == "empty" and 34 or 24)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetTextColor(color[1], color[2], color[3], 1)
    P.StylePreviewFont(label, screen.menuFont, source == "empty" and 26 or 16, "OUTLINE", Suite.FontRendering.SMOOTH)
    label:SetText(source == "empty" and "+" or value)
end

local function PresetArt(screen, key)
    local accent = T.colors.accent
    Block(screen, { .48, .57, .67 }, 0, 0, nil, MINI_HEIGHT)
    Block(screen, { .33, .42, .52 }, 1, 1, nil, MINI_HEIGHT - 2)
    Block(screen, { .8, .87, .96, .32 }, 1, 1, nil, MINI_HEIGHT - 2,
        "Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\PreviewBackgrounds\\city_scene.blp")
    if key == "infoTop" or key == "infoBottom" then
        local top = key == "infoTop"
        local y = top and 16 or 72
        Block(screen, INK, 1, top and 1 or 53, nil, 34)
        Block(screen, accent, 1, top and 31 or 53, nil, 4)
        MiniValue(screen, "fps", "TOPLEFT", 36, y, 68, accent)
        MiniValue(screen, "clock", "TOP", 4, y, 54, LIGHT)
        MiniValue(screen, "latency", "TOPRIGHT", -32, y, 60, LIGHT)
    elseif key == "minimap" then
        Block(screen, GOLD, -21, 3, 52, 52, CIRCLE, "TOPRIGHT")
        Block(screen, { .1, .23, .24 }, -24, 6, 46, 46, CIRCLE, "TOPRIGHT")
        Block(screen, LIGHT, -32, 14, 30, 30, "Interface\\Minimap\\MinimapArrow", "TOPRIGHT")
        Block(screen, INK, -5, 57, 84, 28, nil, "TOPRIGHT")
        Block(screen, accent, -5, 82, 84, 3, nil, "TOPRIGHT")
        MiniValue(screen, "clock", "TOPRIGHT", -47, 70, 76, LIGHT)
    elseif key == "microMenu" then
        Block(screen, accent, -8, 39, 130, 41, nil, "TOPRIGHT")
        Block(screen, INK, -10, 41, 126, 37, nil, "TOPRIGHT")
        for y = 52, 64, 6 do Block(screen, accent, -104, y, 20, 3, nil, "TOPRIGHT") end
        MiniValue(screen, "microMenu", "TOPRIGHT", -57, 60, 88, LIGHT)
    elseif key == "antique" then
        Block(screen, INK, 8, 45, nil, 35)
        Block(screen, GOLD, 8, 45, nil, 3)
        Block(screen, LIGHT, 2, 39, 46, 46, "Interface\\AddOns\\MSUF_Suite_DataTexts\\Media\\BagMedallion.tga")
        MiniValue(screen, "bags", "TOPLEFT", 69, 64, 42, GOLD)
        Block(screen, GOLD, 11, 54, 20, 20, "Interface\\AddOns\\MSUF_Suite\\Media\\DataTextIcons\\Durability.tga", "TOP")
        MiniValue(screen, "clock", "TOPRIGHT", -37, 64, 54, GOLD)
    elseif key == "modern" then
        Block(screen, INK, 1, 1, nil, 26)
        Block(screen, { .23, .30, .38 }, 8, 12, 48, 5)
        Block(screen, accent, 8, 12, 30, 5)
        MiniValue(screen, "clock", "TOP", -4, 14, 54, LIGHT)
        MiniValue(screen, "fps", "TOPRIGHT", -36, 14, 68, accent)
    else
        Block(screen, accent, 14, 40, nil, 40)
        Block(screen, INK, 16, 42, nil, 36)
        MiniValue(screen, "empty", "TOP", 0, 60, 52, LIGHT)
    end
end

local function PaintPreset(item, frame)
    local screen = rawget(frame, "screen")
    if not screen then
        screen = CreateFrame("Frame", nil, frame)
        screen:SetPoint("CENTER")
        screen.menuFont = frame:GetParent().name:GetFont()
        screen.nextLayer = -4
        frame.screen = screen
        PresetArt(screen, item.key)
    end
    local width = math.max(1, frame:GetParent():GetWidth() - 12)
    screen:SetSize(math.max(MINI_WIDTH, width), MINI_HEIGHT)
    screen:SetScale(math.min(1, width / MINI_WIDTH))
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
    return { id = ID, page = "suite_dataTexts", scope = "All data bars", columns = 2, stone = true, pictureHeight = 82,
        title = "Pick a look for all data bars", caption = "Changes background, border and text colors.",
        inheritedLook = function()
            local look = P.Get(ID, "look")
            if not P.Get(ID, "customColors") and Suite.DataTextLooks[look] then return look end
        end,
        looks = cards, keys = function() return keys end, values = values, paint = PaintCard,
        rows = { { kind = "tiles", title = "Add a ready-made bar", caption = "one click adds it to your screen",
            columns = 3, minWidth = MINI_WIDTH + 12, height = 124, items = Presets(), paint = PaintPreset }, P.ShapeRow(ID) },
        wide = { title = "For all data bars", caption = "font, size, gold of all characters", click = OpenShared } }
end

-- Keep the camera and its editable sample. Other enabled bars use small clickable
-- strips in the same viewport. Recycle the visible rows even on very large profiles.
local function OpenBar(button)
    if not P.Combat() then P.HM.Navigate(P.DataTextsShell.ui.mod.adapter.SetScope, "bar" .. button.bar) end
end

-- The host can use a very bright picture. Keep bar names on their own
-- opaque surface, independent of both that picture and the bar's palette.
local function NewCaption(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(26)
    button:SetScript("OnClick", OpenBar)
    P.HM.SkipHistoryCheckpoint(button)
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(button)
    bg:SetColorTexture(.025, .04, .065, .96)
    local mark = button:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT")
    mark:SetPoint("BOTTOMLEFT")
    mark:SetWidth(3)
    mark:SetColorTexture(unpack(T.colors.accent, 1, 3))
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", button, "LEFT", 12, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -10, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetTextColor(1, 1, 1, 1)
    P.StylePreviewFont(label, Suite.GlobalFontPath(), 16, "", Suite.FontRendering.SMOOTH)
    button.label = label
    return button
end

local function Caption(button, bar, limit)
    button.bar = bar
    button.label:SetText(Page.BarName(bar))
    button:SetWidth(math.max(1, math.min(limit, math.ceil(button.label:GetUnboundedStringWidth()) + 26)))
end

local function NewStrip(view)
    local button = CreateFrame("Button", nil, view.viewport)
    button:SetScript("OnClick", OpenBar)
    button:SetScript("OnEnter", function(self) P.PreviewInteraction.Outline(self, true, 2) end)
    button:SetScript("OnLeave", function(self) P.PreviewInteraction.Outline(self, false) end)
    P.HM.SkipHistoryCheckpoint(button)
    button.title = NewCaption(button)
    view.view.input:Button(button)
    view.view.input:Button(button.title)
    return button
end

local function OverviewMap(view, size)
    local map = view.overviewMap
    if not map then
        map = CreateFrame("Frame", nil, view.viewport)
        map.art = P.CreateMinimapPreviewArt(map)
        map.art:RefreshTerrain()
        view.overviewMap = map
    end
    map:SetSize(size, size)
    local config = P.S.Config("minimap")
    map.art:Paint(config, size / math.max(100, config.size or P.catalog.minimap.rules.size.default))
end

-- Keep the bars together at Fit. Reserve the bottom controls and reflow
-- around the editable bar as its camera zoom changes.
local PrepareStrips
local function LayoutOverview(view)
    local height = view.viewHeight - view.toolExtra
    local main = view.sampleHeight * view.fit
    if view.stripHeight ~= height or view.stripWidth ~= view.viewWidth or view.stripMain ~= main or view.stripBar ~= view.bar then
        PrepareStrips(view)
    end
    local room = math.max(0, height - 42 - main - 32)
    local step = view.dense and 38 or 80
    local count = math.min(view.overviewCount, math.floor(room / step))
    local mapHeight = view.mapIndex and view.mapIndex <= count and view.mapSize + 4 or 0
    if mapHeight > room - count * step then mapHeight = 0 end
    if view.overviewMap then view.overviewMap:SetShown(mapHeight > 0) end
    local spare = room - step * count - mapHeight
    local gap = math.min(88, spare / (count + 1))
    local top = 6 + (spare - gap * count) / 2
    local first = view.config["bar" .. view.bar .. "Dock"] == Suite.DataTextDock.TOP
    local center = top + 32 + main / 2
    if first then top = top + 32 + main + gap end
    for i, button in ipairs(view.strips) do
        button:SetShown(i <= count)
        if i <= count then
            local map = i == view.mapIndex and mapHeight > 0 and view.overviewMap
            local y = top + (view.dense and 0 or 32)
            local x = view.dense and 54 or 0
            if map then
                map:ClearAllPoints()
                map:SetPoint("TOP", view.viewport, "TOP", x, -y)
                y = y + mapHeight
            end
            button:ClearAllPoints()
            button:SetPoint("TOP", view.viewport, "TOP", x, -y)
            button.title:ClearAllPoints()
            if view.dense then
                button.title:SetPoint("RIGHT", button, "LEFT", -8, 0)
            else
                button.title:SetPoint("BOTTOM", map or button, "TOP", 0, 6)
            end
            top = top + step + gap + (map and mapHeight or 0)
        end
    end
    if not first then center = top + 32 + main / 2 end
    if main + 74 > height then center = (height + 12) / 2 end
    view.mainName:ClearAllPoints()
    view.mainName:SetPoint("TOP", view.viewport, "TOP", 0, -math.max(6, center - main / 2 - 32))
    return (view.viewHeight + 12) / 2 - center
end

function Looks.Header(shell)
    local head = shell.head
    local buttons = shell.topActions
    buttons.more:ClearAllPoints()
    buttons.more:SetPoint("TOPRIGHT", head, "TOPRIGHT", -12, -14)
    buttons.resetBar:ClearAllPoints()
    buttons.resetBar:SetPoint("RIGHT", buttons.copyBar, "LEFT", -6, 0)
    shell.copyAnchor = buttons.more
end

function Looks.DetailButtons(ui)
    local actions = ui.topActions
    if not actions then return end
    local bar = Registry.Bar()
    local tabs = ui.selector and ui.selector.buttons
    local last = tabs and tabs[#tabs] or ui.selector
    if last then
        local add = actions.addBar
        add:ClearAllPoints()
        add:SetPoint("LEFT", last, "RIGHT", 6, 0)
        add:SetWidth(32)
        T.CenterButtonLabel(add)
    end
    actions.copyBar:ClearAllPoints()
    actions.copyBar:SetPoint("RIGHT", actions.more, "LEFT", -6, 0)
    -- The module switch stands at the edge on All bars, More left of it; a bar's tab has More at the edge.
    local switch = ui.enableSwitch
    if switch then P.W.SetControlShown(switch, bar == nil) end
    actions.more:ClearAllPoints()
    if switch and bar == nil then actions.more:SetPoint("RIGHT", switch.text, "LEFT", -6, 0)
    else actions.more:SetPoint("TOPRIGHT", ui.head, "TOPRIGHT", -12, -14) end
    local wide = (ui.head:GetWidth() or 0) >= 800
    actions.resetBar:SetShown(wide and bar ~= nil)
    actions.copyBar:SetShown(wide and bar ~= nil)
    if ui.layoutButton then
        ui.layoutButton:ClearAllPoints()
        local first = actions.resetBar:IsShown() and actions.resetBar or actions.more
        ui.layoutButton:SetPoint("RIGHT", first, "LEFT", -6, 0)
    end
    if bar then
        local label = Tr("Reset %s"):format(Page.BarName(bar))
        P.SetButtonText(actions.resetBar, label)
        actions.resetBar:SetWidth(math.min(260, P.EditorTopBar.TextWidth(label) + 24))
    end
end

local function LayoutSamples(view)
    local row = view.sampleRow
    -- Match the viewport insets, both button margins and the gap before Snap.
    local room = view.width - 24 - (view.snap and view.snap.snapWidth or 84) - 18
    local line = 66 + 84 + 112 + 12
    local stacked, caption, raised = room < line, room >= line + 70, room < 66
    if row.stacked == stacked and row.hasCaption == caption and row.raised == raised then return end
    row.stacked, row.hasCaption, row.raised = stacked, caption, raised
    row.caption:SetShown(caption)
    view.samples[1]:ClearAllPoints()
    view.samples[1]:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", caption and 70 or 0, raised and 28 or 0)
    for i = 2, #view.samples do
        view.samples[i]:ClearAllPoints()
        if stacked then
            view.samples[i]:SetPoint("BOTTOMLEFT", view.samples[i - 1], "TOPLEFT", 0, 4)
        else
            view.samples[i]:SetPoint("LEFT", view.samples[i - 1], "RIGHT", 6, 0)
        end
    end
end

local function OverviewTools(ui, active)
    local view = ui.preview
    if not view.animate then
        local snap = P.PreviewSnap.Button(view.viewport, 84)
        snap:SetPoint("BOTTOMRIGHT", view.viewport, "BOTTOMRIGHT", -6, 6)
        view.snap = snap
        view.toolExtra = 0
        local animate = P.PreviewSnap.AnimateButton(view.viewport, snap, 78, 24, function(extra)
            if view.toolExtra == extra then return end
            view.toolExtra = extra
            -- Activation runs the first Fit below. Only an open overview needs an immediate refit.
            if not view.layoutOverview then return end
            if view.entries then P.DataTextsPreview.UpdateZoom(view) end
            view.view.Pan(view.panX, view.panY)
        end, active, function()
            if view.sampleRow and view.sampleRow:IsShown() then LayoutSamples(view) end
        end)
        animate:SetScript("OnClick", function()
            if P.Combat() then return end
            view.pauseSamples = not view.pauseSamples
            P.PreviewInteraction.Outline(animate, not view.pauseSamples, 1)
            view:Refresh()
        end)
        view.animate = animate
        local shade = view.viewport:CreateTexture(nil, "BACKGROUND", nil, 1)
        shade:SetAllPoints(view.viewport)
        shade:SetColorTexture(.025, .055, .095, .65)
        view.overviewShade = shade
        view.mainName = NewCaption(view.viewport)
        view.view.input:Button(view.mainName)
        if not active then animate:Hide() end
    elseif active and not view.animate:IsShown() then
        view.animate:Show()
        -- Snap stays visible on individual bars, so it gets no OnShow on return.
        if not view.snap.snapFitsOnShow or view.snap:IsVisible() then view.snap.layoutSnap() end
    elseif not active then
        view.animate:Hide()
    end
    view.snap:SetShown(active or Registry.Bar() ~= nil)
    view.overviewShade:SetShown(active)
end

PrepareStrips = function(view)
    local height = (view.viewHeight or 0) - view.toolExtra
    view.stripHeight, view.stripWidth = height, view.viewWidth
    view.stripMain, view.stripBar = view.sampleHeight * view.fit, view.bar
    view.mapIndex = nil
    Caption(view.mainName, view.bar, view.viewWidth)
    local room = math.max(0, height - 74 - view.sampleHeight * view.fit)
    local limit = math.floor(room / 38)
    local count, ids = 0, Registry.Bars()
    for _, bar in ipairs(ids) do
        if count >= limit then break end
        if bar ~= view.bar and P.Get(ID, "bar" .. bar .. "Enabled") then
            count = count + 1
            local button = view.strips[count] or NewStrip(view)
            view.strips[count], button.bar = button, bar
            if not view.mapIndex and P.Get(ID, "bar" .. bar .. "MinimapDock") then view.mapIndex = count end
        end
    end
    view.overviewCount = count
    local dense = count * 80 + (view.mapIndex and 84 or 0) > room
    view.dense = dense
    local width = math.max(1, view.viewWidth - (dense and 116 or 20))
    local size = math.min(240, width, math.floor(height * .35), room - (dense and 38 or 80) * count - 4)
    if size < 80 then view.mapIndex = nil end
    view.mapSize = size
    if view.mapIndex then OverviewMap(view, size) end
    local config = Config()
    for i = 1, count do
        local button = view.strips[i]
        button.dense = dense
        button:SetHeight(dense and 32 or 44)
        local prefix = "bar" .. button.bar
        button.limit = width
        button.preferred = P.Get(ID, prefix .. "FullScreen") and width or math.max(200, P.Get(ID, prefix .. "Width") * 1.6)
        if i == view.mapIndex then button.preferred = size end
        Caption(button.title, button.bar, dense and 100 or width)
        Strip(button, config, button.bar)
    end
end

local function Overview(ui, active)
    local view = ui.preview
    if not view then return end
    -- A hidden first paint creates the strip pool before the main bar has dimensions.
    -- Only a completed layout can be reused when the page becomes visible.
    if active and view.layoutOverview and view.overviewWidth == view.width and view.overviewHeight == view.height
        and view.overviewRevision == P.dataRevision and view.overviewActive then return end
    local changed = view.overviewActive ~= active
    view.overviewActive = active
    OverviewTools(ui, active)
    if changed then
        if active then P.PreviewInteraction.Select(view.selection, nil) end
        view:Refresh()
        view.toolbar:Refresh()
        view.toolbar:Layout(view.width - 2 * P.PreviewToolbar.INSET)
        view.selection:SetShown(not active)
    end
    view.mainName:SetShown(active and view.sample:IsShown())
    if active then
        P.PreviewInteraction.Outline(view.animate, not view.pauseSamples, 1)
        if view.bar then Caption(view.mainName, view.bar, view.viewWidth or 240) end
    end
    view.overviewWidth, view.overviewHeight, view.overviewRevision = view.width, view.height, P.dataRevision
    view.strips = view.strips or {}
    view.overviewCount, view.mapIndex = 0, nil
    if active and view.sample:IsShown() and view.bar and view.viewWidth then
        PrepareStrips(view)
        view.layoutOverview = LayoutOverview
        view.view.Pan(view.panX, view.panY)
    else
        view.layoutOverview = nil
        if view.overviewMap then view.overviewMap:Hide() end
        for _, button in ipairs(view.strips) do button:Hide() end
    end
end

local modes = { "Normal", "In combat", "Mouse over it" }
local function Sample(view, choice)
    local mode, bar = Suite.DataTextVisibility, Registry.Bar()
    if not bar then return end
    local prefix = "bar" .. bar
    local visibility = P.Get(ID, prefix .. "Visibility")
    local combat = choice == 2
    local function Hides(condition)
        local key = prefix .. "LoadCond" .. condition
        return P.Get(ID, key) and not P.DataTextsShell.Decided(key)
    end
    local hidden = visibility == mode.MOUSEOVER and choice ~= 3
        or combat and (visibility == mode.OUT_OF_COMBAT or Hides("HideInCombat"))
        or not combat and (visibility == mode.IN_COMBAT or Hides("HideOutOfCombat"))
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
        row.caption = T.Font(row, "GameFontHighlightSmall", "Show me", T.colors.muted)
        row.caption:SetPoint("LEFT")
        local x = 0
        for index, name in ipairs(modes) do
            local width = index == 1 and 66 or index == 2 and 84 or 112
            local button = T.Button(row, name, width, 24)
            T.CenterButtonLabel(button)
            button:SetPoint("LEFT", row, "LEFT", x, 0)
            x = x + width + 6
            P.HM.SkipHistoryCheckpoint(button)
            button:SetScript("OnClick", function() if not P.Combat() then Sample(view, index) end end)
            view.samples[index] = button
        end
    end
    LayoutSamples(view)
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

-- Maximize builds a second copy of the page and Restore shows the first again: the bar tabs, "+" and the preview
-- drive the copy on screen, which opens on the tab and the view the other copy was left on.
local function Follow(ui)
    local shell, mod = P.DataTextsShell, ui.mod
    if shell.ui == ui then return end
    local shared = Page.WorkspaceState().shared
    shell.ui, ui.scope = ui, mod.scope
    local part = ui.inspectedKey and mod.registry.Part(ui.inspectedKey)
    if part and not mod.registry.HasScope(part.applies, mod.scope) then ui.inspectedKey = nil end
    mod.adapter.OnScope(mod.scope, shared)
    ui:Paint()
end

function Looks.Attach(ctx, ui)
    local model = ui.elementPanel.model
    local label = model.PresenceLabel
    function model.PresenceLabel(shell, def)
        if def.home.key ~= "places" then return label(shell, def) end
        local bar, count = Registry.Bar(), 0
        if not bar then return "" end
        for slot = 1, P.Suite.DataTextSlotLimit do
            if Registry.PlaceListed(bar, slot) then count = count + 1 end
        end
        return tostring(count)
    end
    local state = Page.WorkspaceState()
    local keys, values = Palettes()
    local shape = table.concat(keys, ",")
    if state.shape ~= shape then
        P.LookPage.Forget(ID)
        state.shape = shape
    end
    local page = P.LookPage.AttachShell(ui, Spec(keys, values))
    ui.dataTextLooks = page
    page.OpenLooks = function() Looks.Show(ui, true) end
    page.frame:HookScript("OnShow", function() RefreshTiles(page) end)
    if ui.preview then
        -- The host paints the main bar on show, even when its size has not changed.
        ui.preview.host:HookScript("OnShow", function()
            if page.active then Overview(ui, true) end
        end)
        ui.preview.host:HookScript("OnSizeChanged", function()
            if page.active and page.frame:IsVisible() then Overview(ui, true) end
        end)
    end
    local tab = ui.selector and ui.selector.buttons and ui.selector.buttons[1]
    if tab then
        tab:HookScript("OnClick", function(_, mouse)
            if mouse ~= "RightButton" and not P.Combat() and not Registry.Bar() then P.HM.Navigate(page.OpenLooks) end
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
    ui.body:HookScript("OnShow", function() Follow(ui) end)
end
