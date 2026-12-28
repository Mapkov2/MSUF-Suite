local _, P = ...
-- The Looks tab of the Action Bars page (the All bars tab): the look cards of the module (Catalog/ActionBars.lua
-- look presets) on the shared look page (Menu/LookPage.lua), the chips "Bars on my screen" and "On every button",
-- the wide button "For all action bars" (the shared settings: the All bars scope with its homes), and beside them
-- every bar that is on, drawn where it stands on the screen; a click on a bar opens its tab.
-- The All bars tab shows the looks after a tab click and the shared settings after the wide button, a search hit or
-- a link (adapter Expand), for the session. Card and bar pictures use the bars' own icons, keys and look colors.
-- Cold path: built on the first show of the tab, repainted by the page's refresher while it shows.
local Suite, S, M, T, Tr, HM = P.Suite, P.S, P.M, P.T, P.Tr, P.HM
local ID, PAGE = "actionbars", "suite_actionbars"
local COUNT, LOOK = Suite.ActionBarCount, Suite.ActionBarEnum.LOOK
local Adapter, Preview = P.ActionBarsAdapter, P.ActionBarPreview
local WHITE = "Interface\\Buttons\\WHITE8X8"
local Looks = {}
P.ActionBarsLooks = Looks

-- The looks as drawn. MSUF Blizzard's visual keys are Clean Modern's (its own difference, the Blizzard frame art,
-- is no look key), so MSUF Forever takes the card that would show it.
local CARDS = {
    { key = LOOK.MIDNIGHT_DARK, name = "Midnight Dark" }, { key = LOOK.MIDNIGHT_BLUE, name = "Midnight Blue" },
    { key = LOOK.CLEAN_MODERN, name = "Clean Modern" }, { key = LOOK.CLASS_STYLE, name = "Class Style", note = "Your class color" },
    { key = LOOK.FOREVER, name = "MSUF Forever" },
}
local state = { view = "looks" }

local function Module() return P.EditorRegistry.Module(ID) end

------------------------------------------------------------------ look values
-- Every key a card writes: the look choice and the look's visual keys (the dropdown writes the same).
local keys
local function Keys()
    if not keys then
        keys = { "look" }
        for key in pairs(P.catalog[ID].look.visualKeys) do keys[#keys + 1] = key end
        table.sort(keys)
    end
    return keys
end

local function Values(key)
    local preset = P.catalog[ID].look.presets[key]
    if not preset then return nil end
    local values = { look = key }
    for setting, value in pairs(preset) do values[setting] = value end
    return values
end

-- The colors a picture draws: the card's values over the saved settings.
local function Resolve(values, c)
    c = c or S.Config(ID)
    local function V(key)
        local value = values and values[key]
        if value == nil then value = c[key] end
        return value
    end
    local border = Preview.ClassColor(V("borderClassColor"), V("borderColor"))
    return { border = border, borderSize = math.min(2, V("borderSize")), zoom = V("iconZoom") / 100, slot = V("slotColor"),
        slotAlpha = V("slotAlpha") / 100, key = V("keybindColor"), config = c,
        highlight = V("highlightStyle"), accent = Preview.ClassColor(V("interactionClassColor"), V("interactionColor")) }
end

------------------------------------------------------------------ small buttons
local function NewCell(parent)
    local cell = { edge = parent:CreateTexture(nil, "BORDER"), icon = parent:CreateTexture(nil, "ARTWORK"),
        key = parent:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall") }
    cell.edge:SetTexture(WHITE)
    cell.key:SetJustifyH("RIGHT")
    return cell
end

local function ShowCell(cell, shown)
    cell.edge:SetShown(shown)
    cell.icon:SetShown(shown)
    cell.key:SetShown(shown and cell.keyShown == true)
end

-- One button at x, y (from the parent's top left), size wide and height high: the border color, the icon inset by the
-- border (the empty slot color without an action), the keybind on buttons large enough to read it. Hidden when empty
-- and empty slots are off.
local samples = { 132355, 135358, 132347, 132369, 132345, 132223, 132326, 132343, 132337, 132346, 134951 }
local function PaintCell(cell, parent, x, y, size, height, bar, ordinal, look, keyShown, showEmpty)
    local texture, filled = Preview.Icon(bar, ordinal)
    if look.card and not filled then
        texture = samples[(bar - 1) * 6 + ordinal]
        filled = texture ~= nil
    end
    if not filled and not showEmpty then return ShowCell(cell, false) end
    local focus = look.card and bar == 1 and ordinal == 3
    local rim = focus and look.highlight == Suite.ActionBarEnum.HIGHLIGHT.BORDER
    local inset = rim and 3 or look.borderSize
    cell.edge:ClearAllPoints()
    cell.edge:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    cell.edge:SetSize(size, height)
    cell.edge:SetVertexColor(P.RGB(rim and look.accent or look.border))
    cell.icon:ClearAllPoints()
    cell.icon:SetPoint("TOPLEFT", parent, "TOPLEFT", x + inset, -y - inset)
    local w, h = math.max(1, size - 2 * inset), math.max(1, height - 2 * inset)
    cell.icon:SetSize(w, h)
    if filled then
        cell.icon:SetTexture(texture)
        local y = .5 - (.5 - look.zoom) * h / w
        cell.icon:SetTexCoord(look.zoom, 1 - look.zoom, y, 1 - y)
    else
        local r, g, b = P.RGB(look.slot)
        cell.icon:SetColorTexture(r, g, b, look.slotAlpha)
    end
    if focus then
        local glow = cell.highlight or parent:CreateTexture(nil, "OVERLAY")
        cell.highlight = glow
        glow:SetAllPoints(cell.icon)
        local r, g, b = P.RGB(look.accent)
        glow:SetColorTexture(r, g, b, 0.25)
        glow:SetBlendMode("ADD")
        glow:SetShown(look.highlight == Suite.ActionBarEnum.HIGHLIGHT.FILL)
    end
    cell.keyShown = keyShown and size >= 18
    if cell.keyShown then
        cell.key:SetText(Preview.Key(bar, ordinal, look.config))
        cell.key:ClearAllPoints()
        cell.key:SetPoint("TOPRIGHT", cell.icon, "TOPRIGHT", -1, -1)
        cell.key:SetTextColor(P.RGB(look.key))
    end
    ShowCell(cell, true)
end

-- A card's picture: six buttons of bar 1 over six of bar 2, in the card's colors.
local function PaintCard(_, frame, values)
    local look, width, height = Resolve(values), frame:GetWidth(), frame:GetHeight()
    if width < 40 or height < 20 then return end
    -- A 2 px edge (none stays none): the looks differ mostly in their border colors, a thinner edge hides them on a card.
    look.card = true
    look.borderSize = look.borderSize > 0 and 2 or 0
    local gap = 4
    local size = math.max(8, math.min(40, math.floor((width - 5 * gap - 16) / 6), math.floor((height - gap - 12) / 1.8)))
    local small = math.floor(size * 0.8)
    local left, top = (width - (6 * size + 5 * gap)) / 2, (height - (size + gap + small)) / 2
    frame.cells = frame.cells or {}
    for i = 1, 12 do
        local cell = frame.cells[i] or NewCell(frame)
        frame.cells[i] = cell
        local second = i > 6
        local ordinal = second and i - 6 or i
        local cellSize = second and small or size
        local x = second and (width - (6 * small + 5 * gap)) / 2 + (ordinal - 1) * (small + gap) or left + (ordinal - 1) * (size + gap)
        PaintCell(cell, frame, x, second and top + size + gap or top, cellSize, cellSize, second and 2 or 1, ordinal, look, true, true)
    end
end

------------------------------------------------------------------ every bar on the screen
local Motion = P.ActionBarsPreviewMotion
local function HiddenBar(bar)
    -- A dashed outline is still a hit area. Never hide the button or its name.
    local rest = CreateFrame("Frame", nil, bar)
    rest:SetAllPoints(bar)
    rest:EnableMouse(false)
    local eye = rest:CreateTexture(nil, "ARTWORK")
    eye:SetTexture("Interface\\AddOns\\MSUF_Suite\\Media\\GroupFinder\\Eye")
    eye:SetPoint("CENTER")
    eye:SetVertexColor(.65, .71, .76, .9)
    local slash = T.Font(rest, "GameFontNormal", "/", T.colors.title)
    slash:SetPoint("CENTER")
    rest.eye, rest.slash, rest.marks = eye, slash, {}
    for i = 1, 14 do
        local dash = rest:CreateTexture(nil, "BORDER")
        dash:SetColorTexture(.55, .65, .68, .64)
        rest.marks[i] = dash
    end
    return rest
end

local function PlaceOutline(rest, width, tall)
    local horizontal = width >= tall
    local long, short = math.max(width, tall), math.min(width, tall)
    local size = math.min(18, short - 2)
    rest.eye:SetSize(math.max(1, size), math.max(1, size))
    rest.eye:SetShown(size >= 8)
    rest.slash:SetShown(size >= 8)
    local span = math.max(1, long / 6 - 4)
    for i, t in ipairs(rest.marks) do
        t:ClearAllPoints()
        if i <= 12 then
            local offset = (i - 1) % 6 * long / 6 + 2
            t:SetSize(horizontal and span or 1, horizontal and 1 or span)
            if horizontal then t:SetPoint(i <= 6 and "TOPLEFT" or "BOTTOMLEFT", offset, 0)
            else t:SetPoint(i <= 6 and "TOPLEFT" or "TOPRIGHT", 0, -offset) end
        else
            t:SetSize(horizontal and 1 or short, horizontal and short or 1)
            t:SetPoint(i == 13 and "TOPLEFT" or "BOTTOMRIGHT")
        end
    end
end

-- Ordinary clicks still open a tab. Only an explicit Shift selection can edit screen positions.
local function Selected(bar)
    local kit = bar.overview.kit
    return kit:Selected() == bar or kit:Grouped(bar)
end

local function PlaceBar(bar, dx, dy)
    local o, box = bar.overview, bar.screenBox
    local s = o.zoom.current
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", o.screen, "TOPLEFT", box.left + dx * s, box.bottom + box.h - o.screen:GetHeight() + dy * s)
end

local function BindBar(o, bar, prefix)
    local xKey, yKey = prefix .. "X", prefix .. "Y"
    bar.xKey, bar.yKey = xKey, yKey
    o.kit:Add(prefix, bar, function() return P.Get(ID, xKey), P.Get(ID, yKey) end,
        function(x, y) return P.SetMany(ID, { [xKey] = x, [yKey] = y }) end, {
            select = false, can = Selected, follow = PlaceBar, clicks = { "LeftButtonUp" },
            scale = function() return o:GetEffectiveScale() * o.zoom.current end,
        })
end

local function OverviewBar(o, index)
    local bar = o.bars[index]
    if bar then return bar end
    bar = CreateFrame("Button", nil, o.screen)
    bar.cells, bar.index, bar.overview = {}, index, o
    bar.icons = CreateFrame("Frame", nil, bar)
    bar.icons:SetAllPoints(bar)
    bar.icons:EnableMouse(false)
    bar.canvas, bar.fade, bar.rest = bar.icons, {}, HiddenBar(bar)
    bar.tag = T.Font(bar, "GameFontHighlightSmall", "", T.colors.text)
    bar.name = P.ActionBarsScopeLabel("bar" .. index)
    bar.tag:SetWordWrap(false)
    HM.SkipHistoryCheckpoint(bar)
    BindBar(o, bar, "bar" .. index)
    local function Hover(self, on)
        P.PreviewInteraction.Outline(self, on or Selected(self))
        if self.motion then Motion.OverviewPointer(self, on) end
    end
    bar:HookScript("OnEnter", function(self) Hover(self, true) end)
    bar:HookScript("OnLeave", function(self) Hover(self, false) end)
    o.bars[index] = bar
    return bar
end

-- A bar's screen box (anchor point and offset on the screen, scaled by s) and its buttons as the bar lays them out
-- (square action buttons at their height percent, as the bar preview draws them).
local ENUM = Suite.ActionBarEnum
local function Measure(bar, c, scale, pixel)
    local s = scale or 1
    local p, index = "bar" .. bar.index, bar.index
    local n, vertical = c[p .. "Buttons"], c[p .. "Vertical"]
    if index == ENUM.BAR.STANCE and not c[p .. "ShowEmpty"] then
        -- Without empty buttons the bar is only as wide as the class's forms (Bars.lua AB.Count).
        local forms = GetNumShapeshiftForms()
        n = math.min(n, Suite.Public(forms) and type(forms) == "number" and forms or 0)
    end
    local columns, rows, r = Suite.ActionBarGrid(n, c[p .. "Rows"], vertical)
    local percent = index <= ENUM.BAR.LAST_ACTION and not c[p .. "RoundButtons"]
        and Suite.ActionBarButtonShape(c.buttonShape, c.uiShape) == "RECTANGLE" and c[p .. "HeightPercent"] or 100
    local size, gap = math.max(4, c[p .. "Size"] * s), c[p .. "Spacing"] * s
    local height = math.max(2, size * percent / 100)
    local box = bar.screenBox or {}
    local rowStep = height + gap
    if rows > 1 and percent < 100 and gap < 0 then
        -- Measure once on the root grid, then scale that same pitch with the overview.
        if not scale then
            local o = bar.overview
            -- nil means no visible bar needs pixels, false means the shared sample was unreadable.
            if o.rowPixel == nil then
                if pixel == nil then pixel = Preview.PixelUnit() or false end
                o.rowPixel = pixel
            end
            local _, _, h, step = Suite.ActionBarButtonMetrics(size, gap, percent, o.rowPixel)
            box.buttonHeight, box.rowStep = h, step
        end
        height, rowStep = math.max(2, box.buttonHeight * s), box.rowStep * s
    end
    local width, tall = math.max(1, columns * size + (columns - 1) * gap), height + (rows - 1) * rowStep
    bar.screenBox = box
    box.point = Suite.AnchorPoints[c[p .. "Point"]] or "BOTTOM"
    box.x, box.y = c[p .. "X"] * s, c[p .. "Y"] * s
    box.w, box.h, box.on = width, tall, true
    return p, n, vertical, columns, rows, r, size, gap, height, rowStep
end

Looks.Measure = Measure

local function PaintBar(bar, c, look, s)
    local p, n, vertical, columns, rows, r, size, gap, height, rowStep = Measure(bar, c, s)
    local index, width, tall = bar.index, bar.screenBox.w, bar.screenBox.h
    bar:SetSize(width, tall)
    PlaceOutline(bar.rest, width, tall)
    for i = 1, math.max(n, #bar.cells) do
        local cell = bar.cells[i] or NewCell(bar.icons)
        bar.cells[i] = cell
        if i <= n then
            local col, row = Suite.ActionBarCell(i - 1, columns, rows, r, vertical, c[p .. "Start"])
            PaintCell(cell, bar.icons, col * (size + gap), row * rowStep, size, height, index, i, look, c[p .. "Keybind"],
                c[p .. "ShowEmpty"])
        else
            ShowCell(cell, false)
        end
    end
end

-- A name tag beside its bar: left, right, above or below (a column tries above and below first).
local SIDES = { { "RIGHT", "LEFT", -6, 0 }, { "LEFT", "RIGHT", 6, 0 }, { "BOTTOM", "TOP", 0, 4 }, { "TOP", "BOTTOM", 0, -4 } }
local ROW_SIDES, COLUMN_SIDES = { 1, 2, 3, 4 }, { 3, 4, 1, 2 }
local function TagSpot(box, side, w, h)
    if side == 1 then return box.left - 6 - w, box.bottom + (box.h - h) / 2 end
    if side == 2 then return box.left + box.w + 6, box.bottom + (box.h - h) / 2 end
    if side == 3 then return box.left + (box.w - w) / 2, box.bottom + box.h + 4 end
    return box.left + (box.w - w) / 2, box.bottom - 4 - h
end

local function Free(rects, n, l, b, r, t)
    for i = 1, n do
        local q = rects[i]
        if l < q[3] and q[1] < r and b < q[4] and q[2] < t then return false end
    end
    return true
end

-- Each tag takes the first side that stays in view and covers no bar and no earlier tag, with the full description
-- before the bar's name alone; a bar with no free side keeps its name on its first side. The view is in screen units.
local function PlaceTags(o, viewL, viewB, viewR, viewT)
    local rects, n = o.rects, 0
    local function Add(l, b, r, t)
        n = n + 1
        local q = rects[n] or {}
        rects[n], q[1], q[2], q[3], q[4] = q, l, b, r, t
    end
    for index = 1, COUNT do
        local box = o.bars[index] and o.bars[index].screenBox
        if box and box.on then Add(box.left, box.bottom, box.left + box.w, box.bottom + box.h) end
    end
    for index = 1, COUNT do
        local bar = o.bars[index]
        local box = bar and bar.screenBox
        if box and box.on then
            local tag, sides, side = bar.tag, box.w >= box.h and ROW_SIDES or COLUMN_SIDES, nil
            for pass = 1, 2 do
                P.SetTranslatedText(tag, pass == 1 and bar.description or bar.name)
                local w, h = tag:GetStringWidth(), tag:GetStringHeight()
                for _, candidate in ipairs(sides) do
                    local l, b = TagSpot(box, candidate, w, h)
                    if l >= viewL and b >= viewB and l + w <= viewR and b + h <= viewT and Free(rects, n, l, b, l + w, b + h) then
                        side = candidate
                        Add(l, b, l + w, b + h)
                        break
                    end
                end
                if side then break end
            end
            local spot = SIDES[side or sides[1]]
            tag:ClearAllPoints()
            tag:SetPoint(spot[1], bar, spot[2], spot[3], spot[4])
        end
    end
end

local function OverviewReady(o, defer)
    if not o:IsVisible() then return false end
    if not P.Combat() then return true end
    if defer then o:RegisterEvent("PLAYER_REGEN_ENABLED") end
    return false
end

-- Fit frames the bars that show and their name tags, at most at their real size; with no bar it shows the whole
-- screen. The screen frame keeps the bars' screen places, its part around them in view.
local function PaintOverview(o, reason)
    if not OverviewReady(o, reason == "viewport" or reason == "show") then return end
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    local pixel
    if reason == "viewport" and o.screenWidth == screenWidth and o.screenHeight == screenHeight then
        if o.rowPixel == nil then return end
        pixel = Preview.PixelUnit() or false
        if pixel == o.rowPixel then return end
    end
    o.screenWidth, o.screenHeight, o.rowPixel = screenWidth, screenHeight, nil
    local c = P.PreviewConfig(ID, o, PaintOverview, o)
    local look = Resolve(nil, c)
    local width, height = o:GetWidth(), o:GetHeight()
    local tagW, tagH, any = 0, 0, false
    for index = 1, COUNT do
        local shown = c.enabled == true and Adapter.Available(index) and not Adapter.BarOff(index, c)
        local bar = (shown or o.bars[index]) and OverviewBar(o, index)
        if bar then bar:SetShown(shown) end
        if shown then
            Measure(bar, c, nil, pixel)
            Motion.OverviewRule(bar, c, "bar" .. index)
            bar.description = bar.name .. " · " .. bar.rule
            bar.demoLabel = bar.name .. " · " .. Tr("Mouseover")
            P.SetTranslatedText(bar.tag, bar.description)
            tagW, tagH, any = math.max(tagW, bar.tag:GetStringWidth() + 6), math.max(tagH, bar.tag:GetStringHeight() + 4), true
        elseif bar and bar.screenBox then bar.screenBox.on = false end
    end
    local left, right, bottom, top = 0, screenWidth, 0, screenHeight
    if any then
        Suite.FitActionBars(o.bars, screenWidth, screenHeight, 5)
        left, right, bottom, top = math.huge, -math.huge, math.huge, -math.huge
        for index = 1, COUNT do
            local box = o.bars[index] and o.bars[index].screenBox
            if box and box.on then
                left, right = math.min(left, box.left), math.max(right, box.left + box.w)
                bottom, top = math.min(bottom, box.bottom), math.max(top, box.bottom + box.h)
            end
        end
    end
    local roomX = math.max(width - 32 - 2 * tagW, (width - 32) / 2)
    local roomY = math.max(height - 72 - 2 * tagH, (height - 72) / 2)
    local s = math.min(roomX / math.max(1, right - left), roomY / math.max(1, top - bottom))
    if any then s = math.min(1, s) end
    if not (s > 0) then return end
    s = o.zoom:Scale(s)
    o.zoomBar:Refresh()
    local room = math.max(1, width - 24)
    o.zoomBar:Layout(room)
    o.hint:ClearAllPoints()
    o.hint:SetPoint("TOPLEFT", o, "TOPLEFT", 16, room < 490 and -44 or -16)
    o.screen:SetSize(screenWidth * s, screenHeight * s)
    -- A screen larger than the view never shows past its edge: bars at the screen's bottom sit at the view's bottom.
    local x, y = width / 2 - (left + right) / 2 * s, height / 2 - 12 - (bottom + top) / 2 * s
    if screenWidth * s > width - 32 then x = math.max(width - 16 - screenWidth * s, math.min(16, x)) end
    if screenHeight * s > height - 72 then y = math.max(height - 48 - screenHeight * s, math.min(24, y)) end
    o.screen:ClearAllPoints()
    P.PreviewCanvas.Anchor(o.zoom, o.screen, "BOTTOMLEFT", o, "BOTTOMLEFT", x, y)
    for index = 1, COUNT do
        local bar = o.bars[index]
        if bar and bar.screenBox and bar.screenBox.on then PaintBar(bar, c, look, s) end
    end
    Suite.FitActionBars(o.bars, screenWidth * s, screenHeight * s, 5 * s)
    for index = 1, COUNT do
        local bar = o.bars[index]
        local box = bar and bar.screenBox
        if box and box.on then PlaceBar(bar, 0, 0) end
    end
    o.kit:CheckGroup()
    PlaceTags(o, 12 - x, 24 - y, width - 12 - x, height - 48 - y)
    Motion.Overview(o, c)
end

local function MoveBars(move, dx, dy)
    local values = {}
    for _, item in ipairs(move) do
        values[item.region.xKey], values[item.region.yKey] = item.x + dx, item.y + dy
    end
    return P.SetMany(ID, values)
end

local function BindOverview(o)
    -- Core can set the new UI scale later in the same event. Compare after the kit coalesces the signals.
    local host = Suite.PreviewKit.NewHost(nil, { frame = o, paint = function(_, reason)
        PaintOverview(o, reason)
    end })
    o.kit = P.PreviewInteraction.Handles(host, {
        pixels = true, manualDrag = true, overlap = false, rekey = true, ownsCommitPaint = true,
        bindings = { ownerName = "MSUF_SuiteBarsOverview_NudgeOwner", activeName = "MSUF_SuiteBarsOverview_ActiveNudgeBox",
            buttonPrefix = "MSUF_SuiteBarsOverview_Nudge", onClick = function(_, dx, dy) return o.kit:Arrow(dx, dy) end },
        group = P.PreviewGroup.Options(ID, {
            member = function(bar) return bar:IsVisible() and bar end,
            limits = function(bar) return P.catalog[ID].rules[bar.xKey], P.catalog[ID].rules[bar.yKey] end,
            write = MoveBars,
            select = function(bar) o.kit:Select(bar) end,
        }),
        mark = P.PreviewInteraction.Outline,
        select = function(bar)
            if bar then o:RegisterEvent("PLAYER_REGEN_DISABLED") else o:UnregisterEvent("PLAYER_REGEN_DISABLED") end
        end,
        click = function(bar, button, moved)
            if button ~= "LeftButton" or P.Combat() or moved and Selected(bar) then return end
            if IsShiftKeyDown() then o.kit:Select(bar)
            else HM.Navigate(Module().adapter.SetScope, "bar" .. bar.index) end
        end,
    })
    o:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then return o.kit:Release() end
        if event == "PLAYER_REGEN_ENABLED" then o:UnregisterEvent(event) end
        if OverviewReady(o, true) then host:Request("viewport") end
    end)
    o:SetScript("OnShow", function()
        host:Activate()
        o:RegisterEvent("DISPLAY_SIZE_CHANGED")
        o:RegisterEvent("UI_SCALE_CHANGED")
        PaintOverview(o, "show")
    end)
    o:SetScript("OnHide", function()
        o.pointer = nil
        o:UnregisterAllEvents()
        host:Deactivate()
    end)
    o:SetScript("OnMouseUp", function(_, key) if key == "LeftButton" and not IsShiftKeyDown() then o.kit:Release() end end)
    P.PreviewCanvas.BindView(o.zoom, o):Handles(o.kit)
end

local function NewOverview(column)
    local o = CreateFrame("Frame", nil, column)
    o:SetAllPoints(column)
    o:SetFrameLevel(column:GetFrameLevel() + 30)
    o:EnableMouse(true)
    o:SetClipsChildren(true)
    P.LookPage.Stone(o)
    o.bars, o.rects = {}, {}
    o.status = T.Font(o, "GameFontHighlightSmall", "", T.colors.muted)
    o.status:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", 12, 8)
    o.hint = T.Font(o, "GameFontNormal", "", T.colors.title, T.EditorRole("editorSection"))
    P.SetTranslatedText(o.hint, Tr("Click a bar to edit it or change when it appears."))
    local hint = T.Font(o, "GameFontHighlightSmall", P.PreviewGroup.HINT, T.colors.muted)
    hint:SetPoint("TOPLEFT", o.hint, "BOTTOMLEFT", 0, -4)
    o.zoom = P.PreviewToolbar.NewZoom(function() PaintOverview(o) end)
    BindOverview(o)
    o.zoomBar = P.PreviewToolbar.New(o, { actions = o.zoom.actions })
    o.zoomBar:SetPoint("TOPRIGHT", o, "TOPRIGHT", -12, -12)
    o.screen = CreateFrame("Frame", nil, o)
    o:SetScript("OnSizeChanged", function(frame) PaintOverview(frame) end)
    o:Hide()
    return o
end

-- The single bar preview gives way to the overview while the looks show; its exact fields come back with the shown
-- tab's (Fields.Show sized them for it). painted: the caller paints the preview right after.
local function ShowOverview(on, painted)
    local ui = Adapter.preview
    if not (ui and ui.column) then return end
    if on and not ui.overview then ui.overview = NewOverview(ui.column) end
    local o = ui.overview
    if not o then return end
    -- The column can resize with the bar hidden. A scope change already refits the fields in OnScope.
    if not on and o:IsShown() and not painted and ui.selectedHandle and ui.column:IsVisible() and not P.Combat() then
        P.ActionBarsPreviewFields.Show(ui, ui.selectedHandle, Adapter.Bar())
    end
    if o:IsShown() == on then return end
    ui.single:SetShown(not on)
    o:SetShown(on)
    if not on and not painted then ui.Paint() end
end

------------------------------------------------------------------ the tab
-- paintFollows: a scope change, whose own paint comes after (the shell's SetScope, the preview's OnScope).
-- The copy it drives is the one whose preview shows (Maximize builds a second copy of the page).
function Looks.Follow(paintFollows)
    local preview = Adapter.preview
    local ui = preview and preview.shell or Module().nav and Module().nav.ui
    local page = ui and ui.actionBarLooks
    if not page then return end
    local on = Adapter.AllBars() and state.view == "looks"
    page:SetActive(on, paintFollows)
    ShowOverview(on, paintFollows)
    if on then page:Refresh() end
end

-- The preview leaves the overview before the new tab's paint and exact fields (OnScope) take their place.
local onScope = Adapter.OnScope
function Adapter.OnScope(scope)
    if not Adapter.AllBars() then
        -- Returning via All bars opens Looks in one step. History can still reopen the shared settings.
        if P.EditorNav.tracksSteps then state.view = "looks" end
        ShowOverview(false, true)
    end
    onScope(scope)
    Looks.Follow(true)
end
-- A search hit, a link or a pick in the list opens the shared settings on All bars.
function Adapter.Expand()
    if state.view == "looks" and Adapter.AllBars() then
        state.view = "settings"
        Looks.Follow()
    end
end
-- HOMES-SEAM's name for "switch to the settings view" (the shell contract opens the page there).
function Adapter.ShowSettings() Adapter.Expand() end

local function OpenShared()
    state.view = "settings"
    Looks.Follow()
end

-- One switch over every bar that has it ("Keybind": bar1Keybind .. bar12Keybind; bars this client lacks and bars
-- without it are left out): on, off or mixed; a click sets all of them in one undo step.
local function AllBarsKeys(suffix)
    local list = {}
    for index = 1, COUNT do
        local key = "bar" .. index .. suffix
        local rule = P.catalog[ID].rules[key]
        if rule and not rule.hidden and Adapter.Available(index) then list[#list + 1] = key end
    end
    return list
end
local function EveryButtonChip(name, suffix)
    return { name = name,
        get = function()
            local on, off = false, false
            for _, key in ipairs(AllBarsKeys(suffix)) do
                if P.Get(ID, key) then on = true else off = true end
            end
            return on and off and "mixed" or on
        end,
        set = function(on)
            local values = {}
            for _, key in ipairs(AllBarsKeys(suffix)) do values[key] = on == true end
            P.WithHistory(Tr("All bars, %s: %s"):format(Tr(name), Tr(on and "On" or "Off")), "suite:" .. ID .. ".everyButton",
                function() return P.SetMany(ID, values) == true end, "provider:MSUF_Suite")
        end }
end

local function BarChips()
    local items = {}
    for index = 1, COUNT do
        items[index] = { name = index <= 10 and tostring(index) or P.ActionBarsScopeLabel("bar" .. index),
            get = function() return not Adapter.BarOff(index) end,
            set = function(on) Adapter.SetBarOn(index, on == true) end,
            available = function() return Adapter.Available(index) end }
    end
    return items
end

-- "Stack counts" of the drawing has no setting behind it (a count always shows), so it is left out.
local function Spec()
    return { id = ID, page = PAGE, scope = "All bars", title = "Pick a look for all action bars",
        caption = "Changes border, highlights and text colors. Your spells and keys stay.", columns = 2, stone = true,
        looks = CARDS, keys = Keys, values = Values, paint = PaintCard, keepMatchingLook = true,
        rows = {
            { kind = "chips", title = "Enabled bars (including mouseover)", items = BarChips() },
            { kind = "chips", title = "On every button", items = { EveryButtonChip("Keybinds", "Keybind"),
                EveryButtonChip("Macro names", "Macro"), { key = "cooldownNumbers", name = "Cooldown numbers" } } },
            P.ShapeRow(ID),
        },
        wide = { title = "For all action bars", caption = "font, cooldowns, range colors, extra action button", click = OpenShared } }
end

-- Called by the page's build with the shell's ui. A click on the All bars tab shows the looks again, also while
-- the tab is already selected (the shell skips a scope it already has).
function Looks.Attach(ctx, ui)
    local model = ui.elementPanel.model
    local label = model.PresenceLabel
    function model.PresenceLabel(shell, def)
        if def.home.key == "rows" or def.home.key == "sideArt" then return "" end
        return label(shell, def)
    end
    ui.actionBarLooks = P.LookPage.AttachShell(ui, Spec())
    local tab = ui.selector and ui.selector.buttons and ui.selector.buttons[1]
    local function OpenLooks()
        state.view = "looks"
        Looks.Follow()
    end
    ui.actionBarLooks.OpenLooks = OpenLooks
    if tab then tab:HookScript("OnClick", function() P.HM.Navigate(OpenLooks) end) end
    M.TrackRefresh(ctx, function()
        if ui.actionBarLooks.active then ui.actionBarLooks:Refresh() end
        local o = Adapter.preview and Adapter.preview.overview
        if o then PaintOverview(o) end
    end)
    -- Restore shows this copy again after the other one changed the tab: once its preview is the adapter's again
    -- (the preview host's own OnShow hook, registered first), the looks follow the tab.
    Adapter.preview.column:HookScript("OnShow", function()
        local scope = P.EditorRegistry.Scope(Module())
        local needsFields = scope ~= "all" and not Adapter.preview.selectedHandle
        if not P.Combat() and (needsFields or (ui.scope or "all") ~= scope) then
            ui.scope = scope
            onScope(scope)
        end
        Looks.Follow()
    end)
    Looks.Follow()
end
