local _, P = ...
-- The Chat page's preview column on the editor shell (pattern v2): the chat
-- preview (ChatPreview.lua) in the middle column with its two other views
-- (speech bubbles and the whisper messenger, ChatPreviewExtras.lua), the part
-- selection between the preview and the inspector, the resize grips
-- (Menu/PreviewResize.lua), the exact size fields (ChatPreviewProperties.lua),
-- the live samples (ChatPreviewMotion.lua) and "Preview input animation".
-- What each handle moves and resizes is data (ChatPreviewMeta.lua). A click
-- on a handle selects its part; a click on empty canvas selects the view's
-- own part (Whole chat, Speech bubbles, Whisper messenger); a part without an
-- element clears the preview's selection. Grips write once on release (one
-- undo step); like MSUF Edit Mode, sizing or moving the main window turns its
-- size or anchor lock on in that same write. Escape, combat or a hide cancel
-- them. Nothing runs per frame while idle (grips have an OnUpdate only during
-- a drag; the live samples only while one is on).
local Tr = P.Tr
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local ID = "chat"
local Preview = {}
P.ChatEditorPreview = Preview
local A = P.ChatEditor.adapter
local current, shell

-- The chat preview of the open page (nil before the page was built).
function Preview.Current() return current end

local function Meta() return P.ChatPreviewMeta end
local function Mod() return P.ChatEditor.mod end
local function Extras() return P.ChatPreviewExtras end
local function HandleId(handle)
    local spec = handle and handle.spec
    return spec and (spec.id or spec.prefix or spec.control) or nil
end
Preview.HandleId = HandleId

------------------------------------------------------------------ keys
-- "<module>:<rule>" (the messenger's) -> module, rule; a chat key -> "chat", key.
function Preview.Key(key)
    local module, rule = P.ChatEditor.Split(key)
    if module then return module, rule end
    return ID, key
end
local Key = Preview.Key
local function GetKey(key) local module, rule = Key(key) return P.Get(module, rule) end
local function RuleOf(key)
    local module, rule = Key(key)
    local spec = P.catalog[module]
    return spec and spec.rules[rule]
end

-- Setting key -> { id = handle id, axis } (move x/y, resize width/height/font,
-- the bubbles' shared width).
local byKey
local function KeyHandle(key)
    if not byKey then
        byKey = {}
        for id, handle in pairs(Meta().handles) do
            for _, field in ipairs({ "move", "resize" }) do
                for axis, setting in pairs(handle[field] or {}) do
                    if axis == "x" or axis == "y" or axis == "width" or axis == "height" or axis == "font" then
                        byKey[setting] = { id = id, axis = axis }
                    elseif (axis == "shared" or axis == "sharedFont") and not byKey[setting] then
                        byKey[setting] = { id = id, axis = axis == "shared" and "width" or "font", shared = true }
                    end
                end
            end
        end
    end
    return byKey[key]
end

local function Shown(handle) return handle ~= nil and handle:IsShown() and handle.hitVisible ~= false end

-- The part's own element (a handle whose part it is), the shown one first.
local function PartHandle(part)
    local chat, first = current, nil
    for _, id in ipairs(part and part.handles or {}) do
        local meta = Meta().handles[id]
        if meta and meta.part == part.key then
            if chat and Shown(chat.targets[id]) then return id end
            first = first or id
        end
    end
    return first
end

local function RefreshShell()
    if shell and shell.elementPanel then shell:RefreshSelection() end
end

-- Shows the view an element or part lives in (no-op when it is off).
local function ShowView(chat, view)
    if view and chat.view ~= view and Extras().Available(view) then Extras().Show(chat, view) end
    return chat.view == (view or "chat")
end

------------------------------------------------------------------ selection
-- The part the preview has selected (the inspector shows it).
function A.CurrentPart()
    local handle = current and current.viewport._selectedHandle
    local meta = Meta().handles[HandleId(handle) or ""]
    if meta then return meta.part, handle end
end

-- A list click: the part's element in the preview, else no selection there (the selection bar names the part).
function A.Select(_, part)
    local chat = current
    if not chat then return false end
    ShowView(chat, Extras().ViewOf(part.key))
    local id = part.key ~= (Mod().spec.global or "chat") and PartHandle(part) or nil
    local handle = id and chat.targets[id]
    if not Shown(handle) then
        P.ChatPreview.Select(chat, nil, true)
        Preview.Selected(chat)
        P.NamePreviewPart(chat.viewport, Mod(), part.key)
        return false
    end
    P.ChatPreview.Select(chat, id, true)
    Preview.Selected(chat)
    shell.inspectedKey = nil
    RefreshShell()
    return true
end

-- The view onto a list pick or a search hit (EditorNav opts.view): the part's shown elements, in the view
-- they live in (P.PreviewToolbar.FocusPart); part nil or Whole chat: Fit.
function A.Focus(_, part)
    local chat = current
    if not (chat and chat.viewport:IsVisible()) or chat.inCombat or P.Combat() then return end
    local key = part and part.key ~= (Mod().spec.global or "chat") and part.key or nil
    local handles = {}
    if key then
        ShowView(chat, Extras().ViewOf(key))
        -- These span the window. Centring just the strip or message text crops the other edges.
        if key == "tabs" or key == "messages" or (key == "sidebar" and not P.Get(ID, "sidebarPanel")) then
            return P.PreviewToolbar.FitPart(chat.zoom)
        end
        for _, handle in ipairs(chat.handles) do
            local meta = Meta().handles[HandleId(handle) or ""]
            if meta and meta.part == key and Shown(handle) then handles[#handles + 1] = handle end
        end
        if #handles == 0 then
            P.PreviewToolbar.FitPart(chat.zoom)
            return
        end
    end
    P.PreviewToolbar.FocusPart(chat.zoom, key, handles)
end

local function Focus(chat, entry)
    local axis = entry.axis
    local edit
    if axis == "x" or axis == "y" then
        local bar = chat.selection
        local field = bar and bar[axis == "x" and "axisX" or "axisY"]
        edit = field and field.edit
    else
        edit = P.ChatPreviewProperties.FieldFor(chat, entry.key)
    end
    if edit and edit:IsVisible() and edit.SetFocus then edit:SetFocus() end
end

-- The element of a geometry key: a single tab sizes the tab font, the shared
-- bubble width is the first bubble that uses the shared look.
local function KeyTarget(chat, entry, key)
    if entry.axis == "font" and entry.id == "tab" then
        for _, handle in ipairs(chat.handles) do
            if handle.spec.prefix == "tab" and handle.region ~= chat.parts.tabGroup and Shown(handle) then return handle end
        end
    end
    if entry.shared then
        local fallback
        for _, handle in ipairs(chat.handles) do
            local meta = Meta().handles[HandleId(handle) or ""]
            local resize = meta and meta.resize
            if resize and (resize.shared == key or resize.sharedFont == key) and Shown(handle) then
                if not P.Get(ID, resize.own) then return handle end
                fallback = fallback or handle
            end
        end
        return fallback
    end
    return chat.targets[entry.id]
end

-- A geometry key (search hit, "Select in preview"): its element, with the
-- exact X/Y or size field focused.
function A.SelectInPreview(partKey, key)
    local chat = current
    if not chat or P.Combat() then return false end
    local entry = KeyHandle(key)
    local id = entry and entry.id or PartHandle(Mod().registry.Part(partKey))
    local meta = id and Meta().handles[id]
    ShowView(chat, meta and meta.view or Extras().ViewOf(partKey))
    local target
    if entry then target = KeyTarget(chat, { id = id, axis = entry.axis, shared = entry.shared }, key)
    else target = id and chat.targets[id] end
    -- The first sample line may have faded. Select resolves messageText to a visible line.
    if id ~= "messageText" and not Shown(target) then return false end
    P.ChatPreview.Select(chat, id == "messageText" and id or target, true)
    Preview.Selected(chat)
    if shell then shell.inspectedKey = nil end
    RefreshShell()
    if entry then Focus(chat, { axis = entry.axis, key = key }) end
    return chat.viewport._selectedHandle ~= nil
end

function A.Hover(_, partKey, entering)
    local chat = current
    local part = chat and Mod().registry.Part(partKey)
    local handle = part and chat.targets[PartHandle(part) or ""]
    if Shown(handle) and handle:IsVisible() and handle ~= chat.viewport._selectedHandle and not chat.kit:Grouped(handle) then
        P.PreviewInteraction.Outline(handle, entering == true)
    end
end

function A.GroupHandle(_, partKey)
    local chat = current
    local part = chat and Mod().registry.Part(partKey)
    if chat and chat.kit and part then return chat.kit, chat.targets[PartHandle(part) or ""] end
end

------------------------------------------------------------------ grips
local function Clamp(key, value)
    local rule = RuleOf(key)
    if value == nil or not rule then return value, false end
    local step = rule.step or 1
    local snapped, limit = math.floor(value / step + 0.5) * step, false
    if rule.min and snapped < rule.min then snapped, limit = rule.min, true end
    if rule.max and snapped > rule.max then snapped, limit = rule.max, true end
    return snapped, limit
end
Preview.Clamp = Clamp

local function GateOpen(resize)
    if resize.gate and not P.Get(ID, resize.gate) then return false end
    return resize.gate ~= "sidebarPanel" or P.Get(ID, "panelAlpha") > 0
end

-- Stored size, or the drawn size while the setting is 0 (automatic / native)
-- or while the window's size lock is off (Blizzard sizes it then).
local function Stored(key, drawn, unlocked)
    local value = tonumber(GetKey(key)) or 0
    if value <= 0 or unlocked then return math.floor((drawn or 0) + 0.5) end
    return value
end

-- One write (one undo step): the values of one module, plus the lock.
function Preview.WriteSizes(resize, sizes)
    local values, module = {}, ID
    for key, value in pairs(sizes) do
        local owner, rule = Key(key)
        module, values[rule] = owner, value
    end
    if not next(values) then return false end
    if resize.lock and module == ID then values[resize.lock] = true end
    return P.SetMany(module, values)
end

-- The setting a resize axis edits now (a bubble: its own width and text size or the shared ones).
function Preview.ResizeKey(resize, axis)
    if resize.own and not P.Get(ID, resize.own) then
        if axis == "width" and resize.shared then return resize.shared end
        if axis == "font" and resize.sharedFont then return resize.sharedFont end
    end
    return resize[axis]
end

-- The preview always stacks message lines from the bottom (the live frame's top insert
-- mode is not modelled), so a font grip keeps the meta's base corner (growInsertTop unused).
-- The text an element's font size belongs to: a bubble's text, a tab's label, else the line itself.
function Preview.FontRegion(handle)
    return P.ChatPreviewExtras.fontRegions[handle] or handle.spec.prefix == "tab" and handle.region.Text or handle.region
end

local function FontSpec(handle, key, resize)
    local region = Preview.FontRegion(handle)
    return { mode = "uniform", live = "scale", grow = { P.PreviewResize.Fraction(resize.grow) },
        read = function()
            local _, size = region.GetFont and region:GetFont()
            return Stored(key, size)
        end,
        clamp = function(a) local value, limit = Clamp(key, a) return value, nil, limit end,
        text = function(a) return Tr("Font %d"):format(a or 0) end,
        write = function(a) return Preview.WriteSizes(resize, { [key] = a }) end }
end

local function SizeSpec(handle, resize)
    local width, height = Preview.ResizeKey(resize, "width"), Preview.ResizeKey(resize, "height")
    local unlocked = resize.lock and not P.Get(ID, resize.lock)
    local grow
    if resize.grow == "side" then grow = { P.Get(ID, "sidebarSide") == 1 and 1 or 0, .5 }
    elseif resize.growInputTop and P.Get(ID, "inputTop") then grow = { P.PreviewResize.Fraction(resize.growInputTop) }
    else grow = { P.PreviewResize.Fraction(resize.grow) } end
    return { mode = "wh", axes = width and height and "xy" or width and "x" or "y", grow = grow,
        read = function()
            return width and Stored(width, handle:GetWidth(), unlocked) or nil,
                height and Stored(height, handle:GetHeight(), unlocked) or nil
        end,
        clamp = function(a, b)
            local w, wl = Clamp(width, a)
            local h, hl = Clamp(height, b)
            return w, h, wl or hl
        end,
        text = function(a, b)
            if width and height then return Tr("W %d \194\183 H %d", true):format(a or 0, b or 0) end
            return width and Tr("W %d"):format(a or 0) or Tr("H %d"):format(b or 0)
        end,
        write = function(a, b)
            local sizes = {}
            if width and a then sizes[width] = a end
            if height and b then sizes[height] = b end
            return Preview.WriteSizes(resize, sizes)
        end }
end

-- What the selected handle resizes (nil: no grips). A single tab or a message
-- line sizes its font; the tab strip its height; window, input, sidebar,
-- bubbles and the messenger their box.
local function GripSpec(handle)
    local meta = handle and Meta().handles[HandleId(handle) or ""]
    local resize = meta and meta.resize
    if not resize or not GateOpen(resize) or P.Combat() then return nil end
    local chat = current
    if resize.font and (handle.spec.prefix == "messageText" or chat and handle.region ~= chat.parts.tabGroup) then
        local spec = FontSpec(handle, Preview.ResizeKey(resize, "font"), resize)
        -- A bubble: corner grips size its text, side grips its width.
        if resize.width then spec.edges = SizeSpec(handle, resize) end
        return spec
    end
    if not (resize.width or resize.height) then return nil end
    return SizeSpec(handle, resize)
end

local function AttachGrips(chat)
    if chat.grips then chat.grips:Attach(chat.viewport._selectedHandle) end
end

local function BuildGrips(chat)
    chat.grips = P.PreviewResize.New({ layer = chat.canvas, spec = GripSpec,
        combat = function() return chat.inCombat or P.Combat() end,
        finish = function() AttachGrips(chat) end })
    chat.viewport:HookScript("OnHide", function() chat.grips:Hide() end)
end

-- After a selection the shell made (quiet): the grips and the size fields follow.
function Preview.Selected(chat)
    AttachGrips(chat)
    P.ChatPreviewProperties.Refresh(chat)
end

-- The "Show me" chips (BuildShowMe below) mark the state the preview holds.
local function PaintShowMe(chat)
    local row = chat.showMeRow
    if not row then return end
    local state = chat.view == "messenger" and "whisper" or chat.showMe or "normal"
    if chat.animate then chat.animate:SetActive(state == "message") end
    for id, button in pairs(row.buttons) do
        button:SetActive(id == state)
        button:SetEnabled(not P.Combat() and (id ~= "whisper" or Extras().Available("messenger")))
    end
end

-- After every paint and selection change.
local function AfterPaint(chat)
    -- Whisper windows falls back to chat until its switch is turned on.
    local restored = chat.view == "chat" and Mod().adapter.HomesTab(shell) == "whispers"
        and Extras().Show(chat, "messenger")
    if not restored then Extras().Refresh(chat) end
    PaintShowMe(chat)
    AttachGrips(chat)
    P.ChatPreviewProperties.Refresh(chat)
    P.ChatPreviewMotion.Refresh(chat)
end

------------------------------------------------------------------ build
local COLUMN_PAD = 8

-- The column's content: the toolbar row(s), the canvas, the selection bar and the size fields. A window too
-- short for it scrolls the column (EditorShell.PreviewHeight) instead of clipping it.
local function ReportHeight(chat)
    local toolbar = chat.previewToolbar and chat.previewToolbar.rowHeight or 0
    local top = COLUMN_PAD + (toolbar > 0 and toolbar + P.PreviewToolbar.BELOW or 0) + P.PreviewGroup.ROW
    local bar = chat.selection
    local selection = bar and bar:IsShown() and bar:GetHeight() or 0
    local fields = chat.fieldsHeight or 0
    local below = COLUMN_PAD + selection + (fields > 0 and COLUMN_PAD / 2 + fields or 0)
    local chips = chat.showMeRow
    if chips and chips:IsShown() then
        chips:ClearAllPoints()
        chips:SetPoint("TOPLEFT", chat.viewport, "BOTTOMLEFT", COLUMN_PAD, -COLUMN_PAD)
        below = below + COLUMN_PAD + chips:GetHeight()
    end
    P.ChatPreview.Layout(chat)
    P.EditorShell.PreviewHeight(shell, math.ceil(top + chat.viewport:GetHeight() + below + COLUMN_PAD))
end

function Preview.PlayInput()
    local chat = current
    if chat and not P.Combat() then P.S.ChatPreviewInputAnimation(chat.parts.input, P.S.Config(ID), chat.parts) end
end

------------------------------------------------------------------ show me
-- The "Show me" chips below the preview (Chat tab): they hold the chat window in one state of its
-- live samples (ChatPreviewMotion.Show) or show the whisper window (the messenger view, while it is on).
local SHOW_ME = { "normal", "Normal", "message", "New message", "typing", "While typing", "faded", "Faded",
    "whisper", "Whisper" }
local SHOW_ME_GAP = 4

-- The chips at their measured widths, in lines that wrap to the column width.
local SHOW_ME_H = 22
local function LayoutShowMe(chat)
    local row = chat.showMeRow
    local room = math.max(1, (chat.viewport:GetWidth() or 0) - 16)
    local x, y = row.labelWidth + 2 * SHOW_ME_GAP, 0
    for _, button in ipairs(row.order) do
        local width = button:GetWidth()
        if x > 0 and x + width > room then x, y = 0, y + SHOW_ME_H + SHOW_ME_GAP end
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", row, "TOPLEFT", x, -y)
        x = x + width + SHOW_ME_GAP
    end
    row:SetSize(room, y + SHOW_ME_H)
    ReportHeight(chat)
end

function Preview.ShowMe(chat, id)
    if not chat or P.Combat() then return false end
    if id == "whisper" then
        if not Extras().Show(chat, "messenger") then return false end
        P.ChatPreviewMotion.Show(chat, "normal")
    else
        Extras().Show(chat, "chat")
        P.ChatPreviewMotion.Show(chat, id)
        if id == "typing" then Preview.PlayInput() end
    end
    PaintShowMe(chat)
    return true
end

-- Shown on the Chat tab only; another tab returns the chat to its live samples.
function Preview.SetShowMeShown(chat, shown, looks)
    local row = chat and chat.showMeRow
    if not row then return end
    chat.animate:SetShown(looks == true)
    chat.snap:SetShown(shown or looks == true)
    chat.hint:SetShown(shown or looks == true)
    for _, tag in ipairs(chat.tags) do tag:SetShown(looks == true) end
    if chat.showMe then P.ChatPreviewMotion.Show(chat, "normal") end
    row:SetShown(shown == true)
    if shown then LayoutShowMe(chat) else ReportHeight(chat) end
    PaintShowMe(chat)
end

local function BuildTools(chat)
    local T, viewport = P.T, chat.viewport
    P.LookPage.Stone(chat.canvas)
    local overlay = CreateFrame("Frame", nil, chat.canvas)
    overlay:SetAllPoints(chat.canvas)
    overlay:SetFrameLevel(chat.stage:GetFrameLevel() + 24)
    chat.hint = T.Font(overlay, "GameFontNormal", "Click a part to change it", T.colors.text,
            P.T.EditorRole("editorSection", "body"))
    chat.hint:SetPoint("TOPLEFT", viewport, "TOPLEFT", 12, -6)
    chat.tags = {}
    local function Tag(region, label, point, relative, x, y)
        local tag = CreateFrame("Frame", nil, overlay, "BackdropTemplate")
        local text = T.Font(tag, "GameFontHighlightSmall", label, T.colors.text)
        text:SetPoint("CENTER")
        tag:SetSize(math.ceil(text:GetStringWidth()) + 14, 20)
        T.ApplyBackdrop(tag, T.colors.panel, T.colors.borderSoft)
        tag:SetPoint(point, region, relative, x, y)
        chat.tags[#chat.tags + 1] = tag
    end
    local parts = chat.parts
    Tag(parts.tabGroup, "Tabs", "BOTTOMLEFT", "TOPLEFT", 0, 6)
    Tag(parts.sample, "Messages", "RIGHT", "RIGHT", -4, 0)
    Tag(parts.sidebar, "Buttons", "TOP", "BOTTOM", 0, -6)
    Tag(parts.input, "Input line", "TOPRIGHT", "BOTTOMRIGHT", 0, -6)
    local snap = T.Button(overlay, "Snap on", 84, 24)
    local function Caption() P.SetButtonText(snap, Tr(P.PreviewSnap.Enabled() and "Snap on" or "Snap off")) end
    snap:SetPoint("BOTTOMRIGHT", viewport, "BOTTOMRIGHT", -8, 6)
    snap:SetScript("OnClick", function()
        if P.Combat() then return end
        P.PreviewSnap.SetEnabled(not P.PreviewSnap.Enabled())
        Caption()
    end)
    snap:HookScript("OnShow", Caption)
    Caption()
    local animate = T.Button(overlay, "Animate", 84, 24)
    animate:SetPoint("RIGHT", snap, "LEFT", -6, 0)
    animate:SetScript("OnClick", function()
        if not P.Combat() then Preview.ShowMe(chat, chat.showMe == "message" and "normal" or "message") end
    end)
    P.HM.SkipHistoryCheckpoint(snap)
    P.HM.SkipHistoryCheckpoint(animate)
    chat.snap, chat.animate = snap, animate
end

local function BuildShowMe(chat)
    local row = CreateFrame("Frame", nil, chat.viewport)
    row:SetFrameLevel(chat.viewport:GetFrameLevel() + 20)
    local label = P.T.Font(row, "GameFontHighlightSmall", "", P.T.colors.muted)
    P.SetTranslatedText(label, Tr("Show me"))
    label:SetPoint("LEFT", row, "TOPLEFT", 0, -SHOW_ME_H / 2)
    row.buttons, row.order, row.labelWidth = {}, {}, math.ceil(label:GetStringWidth() or 0)
    for index = 1, #SHOW_ME, 2 do
        local id = SHOW_ME[index]
        local button = P.T.Button(row, SHOW_ME[index + 1], 1, SHOW_ME_H, { history = false, noSearch = true,
            tab = true, fontRole = "control" })
        P.HM.SkipHistoryCheckpoint(button)
        P.PreviewCanvas.FitToolbarButton(button)
        button:SetScript("OnClick", function() Preview.ShowMe(chat, id) end)
        row.buttons[id], row.order[#row.order + 1] = button, button
    end
    chat.showMeRow = row
    LayoutShowMe(chat)
    chat.viewport:HookScript("OnSizeChanged", function() if row:IsShown() then LayoutShowMe(chat) end end)
    row:Hide()
end

local function BindCanvasPan(ui, chat)
    chat.canvas:EnableMouse(true)
    local panDrag
    local function StopPan()
        chat.canvas:SetScript("OnUpdate", nil)
        panDrag = nil
    end
    local function UpdatePan()
        if not panDrag or P.Combat() or not IsMouseButtonDown(panDrag.button) then return StopPan() end
        local cx, cy = GetCursorPosition()
        local scale = chat.canvas:GetEffectiveScale()
        if not (cx and cy and scale and scale > 0) then return end
        local dx, dy = (cx - panDrag.cx) / scale, (cy - panDrag.cy) / scale
        if not panDrag.moved and math.max(math.abs(dx), math.abs(dy)) < 4 then return end
        panDrag.moved = true
        chat.zoom.Pan(panDrag.ox + dx, panDrag.oy + dy)
    end
    chat.canvas:SetScript("OnMouseDown", function(_, button)
        if (button ~= "LeftButton" and button ~= "RightButton") or P.Combat() then return end
        local cx, cy = GetCursorPosition()
        if not (cx and cy) then return end
        panDrag = { button = button, cx = cx, cy = cy, ox = chat.zoom.x or 0, oy = chat.zoom.y or 0, moved = false }
        chat.canvas:SetScript("OnUpdate", UpdatePan)
    end)
    chat.canvas:SetScript("OnMouseUp", function(_, button)
        local wasDrag = panDrag and panDrag.moved
        StopPan()
        if wasDrag or button ~= "LeftButton" or P.Combat() then return end
        local part = P.ChatPreviewExtras.ViewPart(chat)
        P.ChatPreview.Select(chat, nil, true)
        ui.inspectedKey = part ~= (Mod().spec.global or "chat") and part or nil
        P.NamePreviewPart(chat.viewport, Mod(), part)
        AttachGrips(chat)
        P.ChatPreviewProperties.Refresh(chat)
        RefreshShell()
    end)
    chat.canvas:HookScript("OnHide", StopPan)
end

-- The shell's preview column (EditorShell.Attach spec.preview).
function Preview.Build(ui, parent)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    frame:SetSize(400, 400)
    local chat = P.ChatPreview.Build(ui.ctx, frame)
    current, shell = chat, ui
    -- Maximize builds its own copy of the page: the copy that shows is the one the adapter drives.
    chat.viewport:HookScript("OnShow", function() current, shell = chat, ui end)
    BuildGrips(chat)
    P.ChatPreviewExtras.Build(chat)
    local clip = ui.previewColumn or parent
    if clip then
        local function SizeSample()
            local toolbar = chat.previewToolbar.rowHeight or 0
            chat.fitHeight = math.max(120, clip:GetHeight() - toolbar - 120)
            if chat.runtimeRefresh then chat.runtimeRefresh() end
        end
        clip:HookScript("OnSizeChanged", SizeSample)
        SizeSample()
    end
    P.ChatPreviewProperties.Build(chat)
    chat.onSelect = function(handle)
        ui.inspectedKey = nil
        if not handle then P.NamePreviewPart(chat.viewport, Mod(), nil) end
        AttachGrips(chat)
        P.ChatPreviewProperties.Refresh(chat)
        local meta = handle and Meta().handles[HandleId(handle) or ""]
        -- On the Looks tab a click on an element opens its home's tab (painted there; the handle stays selected).
        if meta and Mod().adapter.HomesTab(ui) == "looks" then
            return P.EditorHomesList.ShowTab(Mod(), ui, Mod().registry.Part(meta.part))
        end
        if handle == nil or meta then RefreshShell() end
    end
    chat.onRefresh = function() AfterPaint(chat) end
    chat.onFields = function() ReportHeight(chat) end
    chat.onOpen = function(handle)
        if chat.inCombat or P.Combat() then return false end
        local meta = Meta().handles[HandleId(handle) or ""]
        return meta ~= nil and Mod().nav.SelectPart(meta.part, { tab = "all" }) ~= false
    end
    -- The toolbar's view buttons select the view's own part.
    chat.onView = function(partKey) if not P.Combat() then Mod().nav.SelectPart(partKey) end end
    BindCanvasPan(ui, chat)
    BuildTools(chat)
    BuildShowMe(chat)
    AfterPaint(chat)
    return { frame = frame, chat = chat }
end
