local _, P = ...
-- The damage meter's All windows tab (owner approval 2026-12-16, MSUF-DamageMeter-Looks.png): the look page
-- (Menu/LookPage.lua) with the meter's looks, "How many windows" and "For all windows", and beside it every configured
-- window drawn by the runtime's own menu sample (S.DamageMeterDrawMenuPreview), a click opens that window's tab.
-- "For all windows" shows the settings every window shares on the All windows tab (the look page steps aside); the
-- tab itself brings the looks back. A look writes only the catalog's visual keys and the look choice, in one undo step.
-- Cold path: built when the page is, painted while it shows.
local Looks = {}
P.DamageMeterLooks = Looks
local ID = "damageMeter"
local Suite, T, Tr = P.Suite, P.T, P.Tr
local LOOK = Suite.DamageMeterLook
local WHITE = "Interface\\Buttons\\WHITE8X8"
local MAX_SHOWN_TILES = 3
-- The sample's players: Warrior, Mage, Paladin and Hunter colors, their share of the top bar and the total shown.
local CLASS = { { 0.78, 0.61, 0.43 }, { 0.25, 0.78, 0.92 }, { 0.96, 0.55, 0.73 }, { 0.67, 0.83, 0.45 } }
local PLAYERS = { "Mapko", "Jainara", "Sylvia", "Thrynn" }
local ICONS = { 132355, 135932, 135920, 132164 }
local FILL, AMOUNTS = { 1, 0.92, 0.83, 0.72 }, { "1.42M", "1.31M", "1.18M", "1.02M" }
local MINI_W, MINI_H, MINI_HEAD, MINI_ROW = 236, 118, 22, 23

local state = { forAll = false }

------------------------------------------------------------------ the looks
local keys
local function Keys()
    if keys then return keys end
    keys = { "look" }
    for key in pairs(P.catalog[ID].look.visualKeys) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

-- MSUF Blizzard's meter colors: the setup preset's meter settings with the installer's setup defaults
-- (Presets.SetupDefaults, as Installer.lua FactoryProfile applies them), a missing or mistyped one at its catalog
-- default. Only the meter's table is read: preparing the whole profile (ProfileIO.PrepareProfile) would normalize
-- every module and triple the page's first open. Decoded once, on the first show of the look page; nil while the
-- presets cannot load. suite_damage_meter_looks_contract.lua pins these values to the installer's full path.
local blizzard
local function BlizzardValues()
    if blizzard ~= nil then return blizzard or nil end
    local Presets, IO = Suite.Presets, Suite.ProfileIO
    local text = Presets and Presets.Layout("blizzard", "Module")
    local _, decode = IO.StorageCodec()
    if type(text) ~= "string" or not decode then return nil end
    blizzard = false
    local envelope = decode(text:sub(#IO.prefix + 1))
    local suite = type(envelope) == "table" and type(envelope.profile) == "table" and envelope.profile.suite
    local raw = type(suite) == "table" and type(suite.modules) == "table" and suite.modules[ID]
    if type(raw) ~= "table" then return nil end
    local modules = { [ID] = Suite.CopyValue(raw) }
    Presets.SetupDefaults(modules, "blizzard")
    local meter, rules, values = modules[ID], P.catalog[ID].rules, { look = LOOK.CUSTOM }
    for key in pairs(P.catalog[ID].look.visualKeys) do
        local value, rule = meter[key], rules[key]
        if rule and type(value) ~= type(rule.default) then value = rule.default end
        values[key] = value
    end
    blizzard = values
    return values
end

local function Values(key)
    if key == "blizzard" then return BlizzardValues() end
    local preset = P.catalog[ID].look.presets[key]
    if not preset then return nil end
    local values = { look = key }
    for setting, value in pairs(preset) do values[setting] = value end
    return values
end

-- Card order of the picture; MSUF Forever, the module's look the picture leaves out, last.
local CARDS = {
    { key = LOOK.MIDNIGHT_DARK, name = "Midnight Dark" },
    { key = LOOK.MIDNIGHT_BLUE, name = "Midnight Blue" },
    { key = LOOK.CLEAN_MODERN, name = "Clean Modern" },
    { key = LOOK.CLASS_STYLE, name = "Class Style", note = "Your class color" },
    { key = "blizzard", name = "Blizzard", note = "The game's own" },
    { key = LOOK.FOREVER, name = "MSUF Forever" },
}

------------------------------------------------------------------ the card pictures
local function Setting(values, key)
    if values and values[key] ~= nil then return values[key] end
    return P.Get(ID, key)
end

local function Color(texture, hex, alpha)
    local r, g, b = Suite.RGB(hex)
    texture:SetColorTexture(r, g, b, alpha or 1)
end

local function Text(parent, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetJustifyH(justify)
    text:SetWordWrap(false)
    return text
end

local function BuildMini(frame)
    local mini = CreateFrame("Frame", nil, frame)
    mini:SetSize(MINI_W, MINI_H)
    mini:SetPoint("CENTER")
    mini.bg = mini:CreateTexture(nil, "BACKGROUND")
    mini.bg:SetAllPoints()
    mini.edges = {}
    for index, points in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
        { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = mini:CreateTexture(nil, "BORDER")
        edge:SetPoint(points[1])
        edge:SetPoint(points[2])
        if index <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
        mini.edges[index] = edge
    end
    mini.header = mini:CreateTexture(nil, "ARTWORK")
    mini.header:SetPoint("TOPLEFT")
    mini.header:SetPoint("TOPRIGHT")
    mini.header:SetHeight(MINI_HEAD)
    mini.title = Text(mini, "LEFT")
    mini.title:SetPoint("LEFT", mini.header, "LEFT", 6, 0)
    mini.title:SetText(Tr("Damage Done"))
    mini.clock = Text(mini, "RIGHT")
    mini.clock:SetPoint("RIGHT", mini.header, "RIGHT", -6, 0)
    mini.clock:SetText("2:34")
    mini.rows = {}
    for index = 1, #CLASS do
        local row = { track = mini:CreateTexture(nil, "ARTWORK", nil, 1), bar = mini:CreateTexture(nil, "ARTWORK", nil, 2) }
        local top = -(MINI_HEAD + 2 + (index - 1) * MINI_ROW)
        row.track:SetPoint("TOPLEFT", mini, "TOPLEFT", 2, top)
        row.track:SetPoint("TOPRIGHT", mini, "TOPRIGHT", -2, top)
        row.track:SetHeight(MINI_ROW - 2)
        row.bar:SetPoint("TOPLEFT", row.track, "TOPLEFT")
        row.bar:SetSize((MINI_W - 4) * FILL[index], MINI_ROW - 2)
        row.icon = mini:CreateTexture(nil, "ARTWORK", nil, 3)
        row.icon:SetTexture(ICONS[index])
        row.icon:SetPoint("LEFT", row.track, "LEFT")
        row.icon:SetSize(MINI_ROW - 2, MINI_ROW - 2)
        row.name = Text(mini, "LEFT")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.name:SetText(("%d. %s"):format(index, PLAYERS[index]))
        row.value = Text(mini, "RIGHT")
        row.value:SetPoint("RIGHT", row.track, "RIGHT", -4, 0)
        row.value:SetText(AMOUNTS[index])
        mini.rows[index] = row
    end
    frame.mini = mini
    return mini
end

-- A small meter window in the look's colors (values) or the saved ones (nil), with the saved texture, font and
-- class colors, as the runtime draws them (Rows.lua D.RowColors, Styling.lua).
local function PaintMini(_, frame, values)
    T.ApplyMenuFont(frame:GetParent().name, nil, "card")
    local mini = frame.mini or BuildMini(frame)
    mini:SetScale(math.min(1, math.max(1, frame:GetWidth()) / MINI_W))
    Color(mini.bg, Setting(values, "bgColor"), (Setting(values, "bgAlpha") or 100) / 100)
    local border = (Setting(values, "borderSize") or 0) > 0
    for _, edge in ipairs(mini.edges) do
        edge:SetShown(border)
        Color(edge, Setting(values, "borderColor"))
    end
    Color(mini.header, Setting(values, "headerColor"), (Setting(values, "headerAlpha") or 100) / 100)
    local font = Suite.ResolveFont(P.Get(ID, "font")) or Suite.GlobalFontPath()
    local texture = Suite.ResolveTexture(P.Get(ID, "barTexture"), WHITE)
    local classColors, barAlpha = P.Get(ID, "classColors"), (P.Get(ID, "barAlpha") or 100) / 100
    local leftClass, rightClass = P.Get(ID, "leftClassColor"), P.Get(ID, "rightClassColor")
    local tr, tg, tb = Suite.RGB(Setting(values, "trackColor"))
    local br, bg, bb = Suite.RGB(Setting(values, "barColor"))
    local lr, lg, lb = Suite.RGB(Setting(values, "leftColor"))
    local rr, rg, rb = Suite.RGB(Setting(values, "rightColor"))
    local title = { Suite.RGB(Setting(values, "titleColor")) }
    for _, text in ipairs({ mini.title, mini.clock }) do
        if font then text:SetFont(font, 11, "OUTLINE") end
        text:SetTextColor(title[1], title[2], title[3])
    end
    for index, row in ipairs(mini.rows) do
        row.track:SetColorTexture(tr, tg, tb, (Setting(values, "trackAlpha") or 0) / 100)
        row.bar:SetTexture(texture)
        local class = CLASS[index]
        if classColors then row.bar:SetVertexColor(class[1], class[2], class[3], barAlpha)
        else row.bar:SetVertexColor(br, bg, bb, barAlpha) end
        if font then
            row.name:SetFont(font, 12, "OUTLINE")
            row.value:SetFont(font, 12, "OUTLINE")
        end
        -- Names and values take the class color on their own, as the meter's rows do (Rows.lua D.RowColors).
        if leftClass then row.name:SetTextColor(class[1], class[2], class[3]) else row.name:SetTextColor(lr, lg, lb) end
        if rightClass then row.value:SetTextColor(class[1], class[2], class[3]) else row.value:SetTextColor(rr, rg, rb) end
    end
end

------------------------------------------------------------------ how many windows
-- Small window glyphs side by side (the picture's icons), "4 - 5" for More.
local function PaintCount(item, frame)
    if frame.glyphs then
        local tile = frame:GetParent()
        tile.mark:SetShown(tile.selected)
        return
    end
    frame.glyphs = {}
    local accent = T.colors.accent or T.colors.text
    local tile = frame:GetParent()
    tile.mark = tile:CreateTexture(nil, "BACKGROUND", nil, 1)
    tile.mark:SetAllPoints()
    tile.mark:SetColorTexture(accent[1], accent[2], accent[3], .22)
    tile.mark:SetShown(tile.selected)
    if item.more then
        local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        text:SetPoint("CENTER")
        text:SetText(("%d \226\128\147 %d"):format(MAX_SHOWN_TILES + 1, Suite.DamageMeterMaxWindows))
        text:SetTextColor(accent[1], accent[2], accent[3], 1)
        return
    end
    local width, gap = math.min(56, (math.max(40, frame:GetWidth()) - 8) / item.count), 4
    local left = -((item.count * width + (item.count - 1) * gap) / 2)
    for index = 1, item.count do
        local glyph = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        glyph:SetSize(width, 38)
        glyph:SetPoint("LEFT", frame, "CENTER", left + (index - 1) * (width + gap), 0)
        T.ApplyBackdrop(glyph, T.colors.panel, accent)
        for line = 1, 4 do
            local bar = glyph:CreateTexture(nil, "ARTWORK")
            bar:SetColorTexture(accent[1], accent[2], accent[3], 0.8)
            bar:SetPoint("TOPLEFT", glyph, "TOPLEFT", 4, -4 - (line - 1) * 8)
            bar:SetSize((width - 8) * (1.05 - line * 0.2), 4)
        end
        frame.glyphs[index] = glyph
    end
end

-- More: the counts above the tiles, up to the module's limit (a lower count keeps every window's settings), at
-- its tile.
local function MoreTile()
    for _, built in ipairs(state.page.rows) do
        for _, frame in ipairs(built.items) do
            if frame.item.more then return frame end
        end
    end
end

local function OpenMore()
    if P.Combat() then return end
    P.AnchoredContextMenu(MoreTile(), function(_, menu)
        for count = MAX_SHOWN_TILES + 1, Suite.DamageMeterMaxWindows do
            menu:CreateButton(Tr("%d windows"):format(count), function() P.Set(ID, "windowCount", count) end)
        end
    end)
end

local function CountItems()
    local items = {}
    for count = 1, MAX_SHOWN_TILES do
        items[count] = { key = "count" .. count, name = count == 1 and "1 window" or Tr("%d windows"):format(count),
            count = count, values = { windowCount = count } }
    end
    -- Marked while more than three windows are set; its click opens the counts above three.
    items[#items + 1] = { key = "more", name = "More", more = true, values = { windowCount = MAX_SHOWN_TILES + 1 },
        click = OpenMore }
    return items
end

------------------------------------------------------------------ every window beside the looks
local function Module() return P.EditorRegistry.Module(ID) end

local function OpenWindow(index)
    if P.Combat() then return end
    P.HM.Navigate(Module().adapter.SetScope, "w" .. index)
end

-- The highest frame level under a frame (the drawn window keeps mouse-enabled frames of its own).
local function TopLevel(frame, top)
    top = math.max(top, frame:GetFrameLevel() or 0)
    for _, child in ipairs({ frame:GetChildren() }) do top = TopLevel(child, top) end
    return top
end

local function Slot(board, index)
    local slot = board.slots[index]
    if slot then return slot end
    slot = CreateFrame("Frame", nil, board)
    -- The click target lies over the drawn window (PaintBoard lifts it above the window's own frames).
    slot.hit = CreateFrame("Button", nil, slot)
    slot.hit:SetAllPoints(slot)
    slot.hit:SetScript("OnClick", function() OpenWindow(index) end)
    P.HM.SkipHistoryCheckpoint(slot.hit)
    slot.label = T.Panel(slot, nil, T.colors.panel2, T.colors.borderSoft)
    slot.label:SetPoint("BOTTOMLEFT", slot, "TOPLEFT", 0, 6)
    slot.label.text = T.Font(slot.label, "GameFontHighlightSmall", "", T.colors.text)
    P.SetTranslatedText(slot.label.text, Tr("Window %d"):format(index))
    slot.label.text:SetPoint("CENTER")
    slot.label:SetSize(slot.label.text:GetStringWidth() + 16, 20)
    slot.stage = CreateFrame("Frame", nil, slot)
    slot.stage:SetPoint("TOPLEFT")
    board.slots[index] = slot
    return slot
end

-- The board stands where the shell's preview frame would (Shell.PreviewHeight's scroll offset), as tall as it draws.
local function PlaceBoard(board, shell)
    local column, offset = shell.previewColumn, shell.previewOffset or 0
    board:ClearAllPoints()
    board:SetPoint("TOPLEFT", column, "TOPLEFT", 0, offset)
    board:SetPoint("TOPRIGHT", column, "TOPRIGHT", 0, offset)
    board:SetHeight(math.max(1, board.contentHeight or 0, column:GetHeight() or 0))
end

-- The size a drawn window takes with its outside header and floating clock (the runtime sets previewWidth/Height
-- and places the window inside them, Preview.lua and TimerStyle.lua).
local function Bounds(win)
    return win.previewWidth or win.frame:GetWidth(), win.previewHeight or win.frame:GetHeight()
end

local function SampleHeader(win)
    for _, button in pairs(win.buttons) do button:Hide() end
    win.title:ClearAllPoints()
    win.title:SetPoint("LEFT", win.header, "LEFT", 6, 0)
    win.timer:ClearAllPoints()
    win.timer:SetPoint("RIGHT", win.header, "RIGHT", -6, 0)
    win.timer:SetText("2:34")
    win.timer:Show()
end

-- Keep a single row while the unscaled labels fit. Otherwise use the column's vertical scroll.
local function PaintBoard(board, shell)
    if not board:IsVisible() or P.Combat() then return end
    if not P.PreviewCanvas.Runtime("MSUF_Suite_DamageMeter", "DamageMeterDrawMenuPreview") then return end
    -- The same settings at the same width and scale draw the same windows (a show and the layout after it ask both).
    local width, scale = board:GetWidth() or 0, board:GetEffectiveScale()
    if width <= 0 then return end
    if board.paintedRevision == P.dataRevision and board.paintedWidth == width and board.paintedScale == scale then
        -- Shown again: the column scrolls the board's height again, not the hidden preview's.
        P.EditorShell.PreviewHeight(shell, board.contentHeight)
        return PlaceBoard(board, shell)
    end
    board.paintedRevision, board.paintedWidth, board.paintedScale = P.dataRevision, width, scale
    local count = P.Get(ID, "windowCount")
    local wins, total, widestLabel, labelScale = {}, 0, 0, 0
    for index = 1, count do
        local slot = Slot(board, index)
        slot:Show()
        local win = P.S.DamageMeterDrawMenuPreview(slot.stage, index, false, "looks")
        SampleHeader(win)
        local zoom, w, h = win.previewZoom or 1, Bounds(win)
        wins[index] = { slot = slot, win = win, w = w * zoom, h = h * zoom }
        total, widestLabel = total + wins[index].w, math.max(widestLabel, slot.label:GetWidth())
        labelScale = math.max(labelScale, slot.label:GetWidth() / wins[index].w)
        slot.hit:SetFrameLevel(TopLevel(slot.stage, 0) + 1)
    end
    for index = count + 1, #board.slots do board.slots[index]:Hide() end
    local hint = board.hint
    local stackedTools = width < hint.fullWidth + 158
    hint:ClearAllPoints()
    hint:SetPoint("TOPLEFT", board, "TOPLEFT", 10, stackedTools and -44 or -10)
    hint:SetWidth(math.min(math.max(1, width - 20), hint.fullWidth))
    hint.text:SetWidth(math.max(1, hint:GetWidth() - 24))
    hint:SetHeight(math.max(30, hint.text:GetStringHeight() + 12))
    local gap = math.max(0, math.min(16, (width - widestLabel) / 2))
    local native = UIParent:GetEffectiveScale() / scale
    local rowFit = math.min(native, (width - gap * (count + 1)) / math.max(1, total))
    -- Forever stacks shrunken rows so each window keeps readable text.
    local stackFit = rowFit < labelScale or P.Suite.Client.isForever and rowFit < native
    -- Keep zoom relative to Fit even when a step moves a row into a stack.
    local zoom = board.zoom:Scale(1)
    local factor = rowFit * zoom
    local stacked = stackFit or factor < labelScale or total * factor + gap * (count + 1) > width + .01
    local top = hint:GetHeight() + (stackedTools and 86 or 52)
    local x, y, bottom = (width - total * factor - gap * (count - 1)) / 2, -top, 0
    if not stacked then
        local tallest = 0
        for _, entry in ipairs(wins) do tallest = math.max(tallest, entry.h * factor) end
        y = math.min(y, -((shell.previewColumn:GetHeight() or 0) - tallest) / 2)
    end
    local applied = 0
    for _, entry in ipairs(wins) do
        if stacked then
            local fitted = stackFit and math.min(native, (width - 2 * gap) / entry.w) or rowFit
            factor = math.min(fitted * zoom, width / entry.w)
            applied = math.max(applied, factor / fitted)
            x = (width - entry.w * factor) / 2
        end
        entry.slot.stage:SetScale(factor * (entry.win.previewZoom or 1))
        entry.slot.stage:SetSize(Bounds(entry.win))
        entry.slot:ClearAllPoints()
        entry.slot:SetPoint("TOPLEFT", board, "TOPLEFT", x, y)
        entry.slot:SetSize(entry.w * factor, entry.h * factor)
        bottom = math.max(bottom, -y + entry.h * factor)
        if stacked then y = -(bottom + 42) else x = x + entry.w * factor + gap end
    end
    -- Once every window is capped, step back from the largest zoom actually shown.
    if stacked then board.zoom.current = applied end
    -- A board taller than the column scrolls like the preview it stands in for.
    board.contentHeight = math.ceil(bottom + 52)
    P.EditorShell.PreviewHeight(shell, board.contentHeight)
    PlaceBoard(board, shell)
end

local function Tools(board, shell)
    local function Button(key, label, width, run)
        local button = T.Button(board, label, width, 24)
        T.CenterButtonLabel(button)
        P.HM.SkipHistoryCheckpoint(button)
        button:SetScript("OnClick", function()
            if board:IsVisible() and not P.Combat() then run(button) end
        end)
        board[key] = button
        return button
    end
    board.zoom = P.PreviewToolbar.NewZoom(function()
        board.paintedWidth = nil
        PaintBoard(board, shell)
    end)
    local help = Button("help", "?", 26, function(button)
        P.ContextMenu(button, function(_, menu) menu:CreateTitle(Tr("Click a window to change only that one")) end)
    end)
    help:SetPoint("TOPRIGHT", board, "TOPRIGHT", -10, -10)
    local previous = help
    for _, index in ipairs({ 1, 4, 2 }) do
        local action = board.zoom.actions[index]
        local button = Button(index == 1 and "fit" or action.id, action.label, index == 1 and 38 or 26, action.run)
        button:SetPoint("RIGHT", previous, "LEFT", -5, 0)
        previous = button
    end
    local snap = Button("snap", "Snap on", 84, function(button)
        P.PreviewSnap.SetEnabled(not P.PreviewSnap.Enabled())
        P.SetButtonText(button, Tr(P.PreviewSnap.Enabled() and "Snap on" or "Snap off"))
    end)
    snap:SetPoint("BOTTOMRIGHT", board, "BOTTOMRIGHT", -10, 10)
    snap:SetScript("OnShow", function() P.SetButtonText(snap, Tr(P.PreviewSnap.Enabled() and "Snap on" or "Snap off")) end)
    local elapsed = 0
    board.motion = P.PreviewMotion.New(board, { fps = 10, paused = function() return not board.playing end })
    board.motion:Track("windows", function(dt)
        elapsed = (elapsed + dt) % 3505
        local _, due
        for _, slot in ipairs(board.slots) do
            if slot:IsShown() then
                _, due = P.S.DamageMeterTickMenuPreview(slot.stage.damageMeterMenuPreview, 95 + elapsed, elapsed, due)
            end
        end
        return true
    end)
    local animate = Button("animate", "Animate", 74, function(button)
        board.playing = not board.playing
        button:SetActive(board.playing)
        board.motion:Refresh()
    end)
    animate:SetPoint("RIGHT", snap, "LEFT", -6, 0)
end

local function Board(shell)
    local board = CreateFrame("Frame", nil, shell.previewColumn)
    PlaceBoard(board, shell)
    board:Hide()
    -- The column's wheel moves the shell's offset (EditorShell ScrollPreview); the board follows it.
    shell.previewColumn:HookScript("OnMouseWheel", function() if board:IsShown() then PlaceBoard(board, shell) end end)
    board.slots = {}
    P.LookPage.Stone(board)
    Tools(board, shell)
    board.hint = T.Panel(board, nil, T.colors.panel2, T.colors.borderSoft)
    board.hint:SetPoint("TOPLEFT", board, "TOPLEFT", 0, 0)
    board.hint.text = T.Font(board.hint, "GameFontNormal", "Click a window to change only that one", T.colors.text, T.EditorRole("editorLabel"))
    board.hint.text:SetPoint("LEFT", board.hint, "LEFT", 12, 0)
    board.hint.text:SetWordWrap(true)
    board.hint.fullWidth = board.hint.text:GetStringWidth() + 24
    board.hint:SetSize(board.hint.fullWidth, 30)
    board:SetScript("OnShow", function() PaintBoard(board, shell) end)
    board:SetScript("OnSizeChanged", function() PaintBoard(board, shell) end)
    return board
end

------------------------------------------------------------------ the tab
-- The look page shows on All windows unless "For all windows" or a jump to a setting asked for the settings there.
-- paintFollows: a scope change, which paints the shell right after (LookPage.SetActive).
local function Show(active, paintFollows)
    local page, shell = state.page, state.shell
    if not page then return end
    active = active == true and P.EditorRegistry.Scope(Module()) == P.DamageMeterWindow.ALL
    page:SetActive(active, paintFollows)
    state.board:SetShown(active and shell.previewColumn ~= nil)
    if shell.preview and shell.preview.frame then shell.preview.frame:SetShown(not active) end
    if not active and shell.preview and shell.preview.meter then shell.preview.meter.paint() end
end

function Looks.Active() return state.page ~= nil and state.page.active == true end
-- The look page and the windows beside it (tests).
function Looks.Page() return state.page, state.board end

-- A window tab hides the looks; All windows shows them again unless the settings were asked for there.
function Looks.OnScope(scope)
    if scope ~= P.DamageMeterWindow.ALL then
        -- The next All windows click goes straight to Looks without a visit to the shared settings.
        if P.EditorNav.tracksSteps then state.forAll = false end
        return Show(false, true)
    end
    Show(not state.forAll, true)
end

-- A jump to a setting (search, a link, a part picked) lands in the settings, not on the looks.
function Looks.Leave()
    if not Looks.Active() then return end
    state.forAll = true
    Show(false)
end

local function ForAllWindows()
    state.forAll = true
    Show(false)
    Module().nav.SelectPart("meter", { show = false })
end

local function Spec()
    return { id = ID, page = "suite_damageMeter", scope = "All windows", columns = 2, stone = true, primaryCards = 6,
        title = "Pick a look for the damage meter", caption = "Colors of window and title. The bars keep the class colors.",
        looks = CARDS, keys = Keys, values = Values, paint = PaintMini,
        rows = { { kind = "tiles", title = "How many windows", caption = "damage and healing next to each other, for example",
            columns = 4, height = 84, items = CountItems(), paint = PaintCount }, P.ShapeRow(ID) },
        wide = { title = "For all windows", caption = "font, updates, resets, chat reports", click = ForAllWindows } }
end

local function Refresh()
    local page = state.page
    for _, built in ipairs(page.rows or {}) do
        for _, frame in ipairs(built.items) do
            if frame.item.more then frame.item.values.windowCount = math.max(MAX_SHOWN_TILES + 1, P.Get(ID, "windowCount")) end
        end
    end
    page:Refresh()
    if page.active and page.built then
        for _, tile in ipairs(page.rows[1].items) do
            if tile.mark then tile.mark:SetShown(tile.selected) end
        end
    end
    if state.board:IsVisible() and state.revision ~= P.dataRevision then
        state.revision = P.dataRevision
        PaintBoard(state.board, state.shell)
    end
end

-- Builds the tab's look page into the editor (P.EditorShell.Attach's shell); the first tab click shows the looks.
-- Maximize builds a second copy of the page and Restore shows the first again: the copy on screen is the one the
-- looks drive (as EditorShell AttachShown rebinds the editor), shown as its tab is now.
function Looks.Attach(ctx, shell)
    local page, board = P.LookPage.AttachShell(shell, Spec()), Board(shell)
    state.shell, state.page, state.board = shell, page, board
    shell.body:HookScript("OnShow", function()
        state.shell, state.page, state.board = shell, page, board
        Show(not state.forAll)
    end)
    local tab = shell.selector and shell.selector.buttons and shell.selector.buttons[1]
    local function OpenLooks()
        state.forAll = false
        Show(true)
    end
    page.OpenLooks = OpenLooks
    if tab then tab:HookScript("OnClick", function() P.HM.Navigate(OpenLooks) end) end
    P.EditorNav.SetScopeValidator(ctx, function(scope)
        local index = tonumber(scope and scope:match("^w(%d+)$"))
        return not index or index <= P.Get(ID, "windowCount")
    end)
    P.M.TrackRefresh(ctx, Refresh)
    Looks.OnScope(P.EditorRegistry.Scope(Module()))
end
