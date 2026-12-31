local _, Suite = ...
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region, policy, ...)
    if type(policy) == "string" then return region[policy](region, ...) end
    return region
end

-- Only the installer's chrome lives here: colors, borders, type sizes and the
-- few controls its pages share. What a page shows belongs to that page.
local A = {}
Suite.InstallerAppearance = A
local Bridge = Suite.HostBridge
local panels, panelOrder, labels = {}, {}, {}
local window, events, repaintPending
local unpack = unpack
local INSTALLER_FRAME_LEVEL = 500
local LOGO = "Interface\\AddOns\\MSUF_Suite\\Media\\MSUFLogo.tga"
local CORE_MEDIA = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\"
local SLIDER_THUMB, SWITCH_TRACK, SWITCH_KNOB = CORE_MEDIA .. "msuf_slider_thumb.tga", CORE_MEDIA .. "msuf_switch_track.tga",
    CORE_MEDIA .. "msuf_switch_knob.tga"
local NEUTRAL, TEXT = { 0.08, 0.08, 0.08, 0.98 }, { 1, 1, 1, 1 }
-- The rail on the left holds the choices, the stage on the right the live preview, the dock its description.
A.WIDTH, A.HEIGHT, A.HEAD, A.RAIL = 1240, 700, 64, 440
A.STAGE_WIDTH, A.STAGE_HEIGHT, A.DOCK, A.FOOT = 800, 450, 514, 640
A.PAD, A.CONTENT = 24, 392
A.STRATA = "DIALOG"
local TEMPLATE_ROLES = { GameFontNormalLarge = "hero", GameFontNormal = "card",
    GameFontNormalSmall = "caption", GameFontHighlightSmall = "supporting" }
local FALLBACK_FIELDS = { bg = "bgColor", popup = "bgColor", panel2 = "headerColor",
    pillBase = "headerColor", pillHover = "trackColor", pillActive = "headerColor",
    border = "borderColor", borderSoft = "borderColor", pillEdgeActive = "barColor",
    accent = "barColor", title = "titleColor", text = "leftColor", muted = "rightColor" }
local fallback, installerColors = {}, {}
-- The MSUF menu's Modern MSUF skin (Core: ApplyModernMSUF): flat charcoal, black one pixel edges, white text, one blue.
local installerHex = {
    popup = "0f0f0f", head = "0b0b0b", panel2 = "1a1a1a", pillBase = "202020", pillHover = "262626",
    pillActive = "282828", border = "000000", borderSoft = "000000", pillEdgeHover = "1785d1", pillEdgeActive = "2999e6",
    accent = "1785d1", dim = "115c94", inset = "0a0a0a", idle = "363636",
    title = "ffffff", text = "ebebeb", soft = "c4c4c4", muted = "9e9e9e", onAccent = "ffffff", changed = "fbbc45",
    -- The one action of a page and every switch that is on share the menu's switch colors (Menu2 Widgets_Controls).
    danger = "ff7b6e", night = "0a0a0a", switchOn = "14476b", switchOnHover = "1a5a87", switchOnEdge = "3ba6e0", switchOnKnob = "61c2e6",
    switchOff = "04060c", switchOffEdge = "29334a", switchOffKnob = "adc2f0",
}

for token, hex in pairs(installerHex) do
    local r, g, b = Suite.RGB(hex)
    installerColors[token] = { r, g, b, 1 }
end
-- Older hosts can lack both shared UI and Menu2. Reuse the core catalog's
-- authored palette rather than maintain another blue/dark/gold palette.
local presets = Suite.DamageMeterLookPresets
local preset = presets and presets[Suite.Client.isForever and 3 or 2]
if preset then
    for token, field in pairs(FALLBACK_FIELDS) do
        local r, g, b = Suite.RGB(preset[field])
        fallback[token] = { r, g, b, 1 }
    end
end

local function UsesInstallerPalette(region)
    while window and region and region ~= UIParent do
        if region == window then return true end
        region = region:GetParent()
    end
    return false
end

local function Color(token, alternate, installer)
    local color = installer and (installerColors[token] or installerColors[alternate])
        or not installer and Bridge.MenuColor(token, alternate)
    return color or fallback[token] or fallback[alternate]
        or ((token == "text" or token == "title" or token == "muted") and TEXT or NEUTRAL)
end

-- An installer color by its token, for the pages' own textures and texts.
function A.RGB(token) return unpack(installerColors[token]) end

local function Pixel(region)
    local util = PixelUtil
    local size = util and util.GetNearestPixelSize and util.GetNearestPixelSize(1, region:GetEffectiveScale(), 1)
    return Suite.Finite(size) and size > 0 and size or 1
end

-- Two stacked fills. A one-unit backdrop edge falls between two screen pixels
-- in a scaled window and loses single sides; here every side is whole pixels.
local function Edges(record, width)
    local frame = record.frame
    if not record.line then
        record.line = PixelLayoutRegion(frame:CreateTexture(nil, "BACKGROUND", nil, -8))
        record.fill = PixelLayoutRegion(frame:CreateTexture(nil, "BACKGROUND", nil, -7))
        record.line:SetAllPoints(frame)
    end
    local inset = Pixel(frame) * width
    if record.inset ~= inset then
        record.inset = inset
        record.fill:ClearAllPoints()
        record.fill:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
        record.fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
    end
    return record.line, record.fill
end

local function PanelColors(record, selected)
    if record.shell then return "popup", "border" end
    if record.kind == "primary" and not record.off then return record.hovered and "switchOnHover" or "switchOn", "switchOnEdge" end
    if record.kind == "inset" then return "panel2", "border" end
    if selected then return "pillActive", "pillEdgeActive" end
    if record.button then
        return record.hovered and "pillHover" or "pillBase", record.installer and record.hovered and "pillEdgeHover" or "borderSoft"
    end
    return "panel2", "borderSoft"
end

local function PaintPanel(record)
    local selected = record.selected or record.primary
    local installer = record.installer
    if record.kind == "flat" then
        local caption = labels[record.frame.caption]
        if caption then caption.label:SetTextColor(unpack(Color(record.hovered and "text" or caption.token, "text", installer))) end
        return
    end
    if record.marker then
        record.marker:SetColorTexture(unpack(Color("accent", nil, installer)))
        record.marker:SetShown(selected == true)
    end
    if record.nativeButton then
        record.frame:SetActive(selected)
        return
    end
    if not (installer or record.button) and Bridge.MenuMaterial(record.frame, record.shell and "popup" or "card") then return end
    local fill, edge = PanelColors(record, selected)
    local line, body = Edges(record, record.tile and selected and 2 or 1)
    line:SetColorTexture(unpack(selected and record.accent or Color(edge, "border", installer)))
    body:SetColorTexture(unpack(Color(fill, "card", installer)))
end

function A.Style(panel, selected, primary, accent)
    local record = panels[panel]
    record.selected, record.primary, record.accent = selected == true, primary == true, accent
    PaintPanel(record)
end

local function Hoverable(record)
    local panel = record.frame
    local enter, leave = panel:GetScript("OnEnter"), panel:GetScript("OnLeave")
    panel:SetScript("OnEnter", function(self)
        record.hovered = true
        if enter then enter(self) end
        PaintPanel(record)
    end)
    local function Leave(self)
        if not record.hovered then return end
        record.hovered = false
        if leave then leave(self) end
        PaintPanel(record)
    end
    panel:SetScript("OnLeave", Leave)
    panel:HookScript("OnHide", Leave)
end

-- kind: nil (a panel or a button), "primary" (the one action of a page), "flat" (text only), "inset" (an input).
local function Register(panel, button, native, installer, kind)
    local record = { frame = panel, button = button, nativeButton = native, installer = installer, kind = kind }
    panels[panel], panelOrder[#panelOrder + 1] = record, record
    return record
end

function A.Panel(parent, x, y, width, height, button)
    local installer = UsesInstallerPalette(parent)
    local panel = button and not installer and Bridge.MenuButton(parent, width, height) or nil
    local nativeButton = panel ~= nil
    panel = panel or PixelLayoutRegion(CreateFrame(button and "Button" or "Frame", nil, parent))
    panel:SetSize(width, height)
    panel:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
    local record = Register(panel, button, nativeButton, installer)
    if button then
        -- Ordinary skin buttons share their idle and active material. Keep
        -- the staged choice visible independently of that skin.
        local marker = PixelLayoutRegion(panel:CreateTexture(nil, "ARTWORK"))
        marker:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
        marker:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 4)
        marker:SetWidth(2)
        record.marker, panel.suiteSelectionMarker = marker, marker
        Hoverable(record)
        if nativeButton then Bridge.MenuButtonLabel(panel):Hide() end
    end
    PaintPanel(record)
    return panel
end

local function PaintLabel(record)
    local label, role = record.label, record.role
    local title = role == "hero" or role == "heading" or role == "section" or role == "card"
    local token = record.token or title and "title" or (role == "supporting" or role == "caption") and "muted" or "text"
    local color = record.color or Color(token, "text", record.installer)
    if not Bridge.MenuFont(label, color, role) then
        label:SetTextColor(unpack(color))
        label:SetShadowColor(0, 0, 0, 0)
        label:SetShadowOffset(0, 0)
    end
    if record.size then
        local path, size, flags = label:GetFont()
        if path and size ~= record.size then label:SetFont(path, record.size, flags) end
    end
end

local function AddLabel(parent, template, x, y, width, height, role)
    local label = PixelLayoutRegion(parent:CreateFontString(nil, "OVERLAY", template))
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetSize(width, height)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    local record = { label = label, parent = parent, role = role or TEMPLATE_ROLES[template] or "body",
        installer = UsesInstallerPalette(parent) }
    labels[#labels + 1], labels[label] = record, record
    return label, record
end

function A.Label(...)
    local label, record = AddLabel(...)
    PaintLabel(record)
    return label
end

-- A text of the installer: y counts down from the top of parent, size is its height.
function A.Text(parent, size, x, y, width, height, token)
    local heading = size >= 15
    local label, record = AddLabel(parent, heading and "GameFontNormalLarge" or "GameFontHighlight", x, -y, width, height,
        heading and "section" or "body")
    record.size, record.token = size, token or "text"
    PaintLabel(record)
    return label
end

function A.Tone(label, token)
    local record = labels[label]
    if record.token == token then return end
    record.token = token
    PaintLabel(record)
end

-- A text of a picture keeps its own color instead of one of the installer's.
function A.Tint(label, color)
    labels[label].color = color
    PaintLabel(labels[label])
end

function A.Button(parent, x, y, width, caption, callback, primary)
    local button = A.Panel(parent, x, y, width, 30, true)
    A.Style(button, false, primary)
    if panels[button].nativeButton then
        button.caption = Bridge.MenuButtonLabel(button)
        labels[#labels + 1] = { label = button.caption, parent = button, role = "control" }
        button.caption:SetSize(width, 30)
        button.caption:Show()
    else
        button.caption = A.Label(button, "GameFontNormal", 0, 0, width, 30, "control")
    end
    button.caption:ClearAllPoints()
    button.caption:SetPoint("CENTER")
    button.caption:SetJustifyH("CENTER")
    button.caption:SetJustifyV("MIDDLE")
    button.caption:SetText(caption)
    button:SetScript("OnClick", callback)
    return button
end

-- One page of the installer over the whole window; its controls keep the window's coordinates.
function A.Page(frame)
    local page = CreateFrame("Frame", nil, frame)
    page:SetSize(A.WIDTH, A.HEIGHT)
    page:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    page:Hide()
    return page
end

-- The second half of a double-click answers a page the player has not seen. The precise clock also counts the time a
-- slow page took: GetTime stands still within one screen frame.
local DOUBLE_CLICK, turnedAt = .3, 0
function A.PageTurned() turnedAt = GetTimePreciseSec() end
function A.Answers() return GetTimePreciseSec() - turnedAt >= DOUBLE_CLICK end

-- The installer's own controls, placed from the top left of their parent.
function A.Tile(parent, x, y, width, height, callback, kind)
    local tile = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    tile:SetSize(width, height)
    tile:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    local record = Register(tile, true, false, true, kind)
    record.tile = kind == nil
    Hoverable(record)
    -- A choice answers with a soft sound; the plain buttons stay quiet (A.Action).
    tile:SetScript("OnClick", function(self)
        if not A.Answers() then return end
        if record.tile then Bridge.PlaySetupSound("choose") end
        callback(self)
    end)
    PaintPanel(record)
    return tile
end

function A.Box(parent, x, y, width, height, kind)
    local box = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    box:SetSize(width, height)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    PaintPanel(Register(box, false, false, true, kind))
    return box
end

function A.Fill(parent, x, y, width, height, token, layer)
    local fill = PixelLayoutRegion(parent:CreateTexture(nil, layer or "BACKGROUND"))
    fill:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    fill:SetSize(width, height)
    fill:SetColorTexture(A.RGB(token))
    return fill
end

-- kind: "primary", "flat" (quiet text), "link" (text in the accent color) or nil (a button).
function A.Action(parent, x, y, width, height, caption, callback, kind)
    local quiet = kind == "flat" or kind == "link"
    local button = A.Tile(parent, x, y, width, height, callback, quiet and "flat" or kind)
    panels[button].tile = nil
    button.caption = A.Text(button, kind == "primary" and 15 or 14, quiet and 0 or 6, 0, quiet and width or width - 12, height,
        kind == "primary" and "onAccent" or kind == "link" and "accent" or quiet and "soft" or "text")
    button.caption:SetJustifyV("MIDDLE")
    button.caption:SetJustifyH(quiet and "LEFT" or "CENTER")
    button.caption:SetWordWrap(false)
    button.caption:SetText(caption)
    return button
end

-- An action nothing can be done with yet keeps its place and shows it; the main one turns into a quiet button.
function A.Enable(button, enabled)
    local record = panels[button]
    button:SetEnabled(enabled == true)
    if not record or record.kind ~= "primary" then return button:SetAlpha(enabled and 1 or .4) end
    record.off = not enabled
    A.Tone(button.caption, enabled and "onAccent" or "muted")
    PaintPanel(record)
end

-- One of a row of equal choices; the chosen one carries the accent below its name.
function A.Segments(parent, x, y, width, names, callback)
    local list, each = {}, width / #names
    for index, name in ipairs(names) do
        local button = A.Action(parent, x, y, each, 32, name, function() callback(index) end)
        -- Each starts where the one before ends, however the client rounds its width to pixels.
        if index > 1 then button:SetPoint("TOPLEFT", list[index - 1], "TOPRIGHT", 0, 0) end
        button.bar = PixelLayoutRegion(button:CreateTexture(nil, "ARTWORK"))
        button.bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
        button.bar:SetSize(each, 2)
        button.bar:SetColorTexture(A.RGB("accent"))
        list[index] = button
    end
    return list
end

function A.Choose(list, chosen)
    for index, button in ipairs(list) do
        A.Style(button, index == chosen)
        button.bar:SetShown(index == chosen)
    end
end

-- The MSUF menu's switch: a rounded track with a round knob. The whole row can be clicked; margin: its free sides.
function A.Switch(parent, x, y, width, caption, callback, margin)
    local row = A.Tile(parent, x, y, width, 28, callback, "flat")
    row.margin = margin or 0
    row.caption = A.Text(row, 14, row.margin, 0, width - 46 - 2 * row.margin, 28, "soft")
    row.caption:SetJustifyV("MIDDLE")
    row.caption:SetWordWrap(false)
    row.caption:SetText(caption)
    local function Part(layer, sublevel, texture, inset)
        local part = PixelLayoutRegion(row:CreateTexture(nil, layer, nil, sublevel))
        part:SetTexture(texture)
        part:SetSize(36 - 2 * inset, 20 - 2 * inset)
        part:SetPoint("RIGHT", row, "RIGHT", -inset - row.margin, 0)
        return part
    end
    row.edge, row.track = Part("BACKGROUND", 0, SWITCH_TRACK, 0), Part("BACKGROUND", 1, SWITCH_TRACK, 1)
    row.knob = Part("ARTWORK", 0, SWITCH_KNOB, 2)
    row.knob:SetSize(16, 16)
    return row
end

function A.SetOn(row, on)
    row.on = on == true
    local state = on and "switchOn" or "switchOff"
    row.track:SetVertexColor(A.RGB(state))
    row.edge:SetVertexColor(A.RGB(state .. "Edge"))
    row.knob:SetVertexColor(A.RGB(state .. "Knob"))
    row.knob:ClearAllPoints()
    row.knob:SetPoint("RIGHT", row, "RIGHT", (on and -2 or -18) - row.margin, 0)
end

-- The round mark of a value that differs from the preset, as in the MSUF menu.
function A.Dot(parent)
    local dot = PixelLayoutRegion(parent:CreateTexture(nil, "ARTWORK"))
    dot:SetTexture(SWITCH_KNOB)
    dot:SetSize(8, 8)
    dot:SetVertexColor(A.RGB("changed"))
    return dot
end

-- A line of text with a hint while it is empty; changed(text, byPlayer) follows every edit.
function A.Input(parent, x, y, width, height, hint, changed)
    local box = A.Box(parent, x, y, width, height, "inset")
    local input = CreateFrame("EditBox", nil, box)
    input:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -2)
    input:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -10, 2)
    input:SetAutoFocus(false)
    input:SetFontObject("GameFontHighlight")
    input.box, input.hint = box, A.Text(box, 14, 10, 0, width - 20, height, "muted")
    input.hint:SetJustifyV("MIDDLE")
    input.hint:SetWordWrap(false)
    input.hint:SetText(hint)
    input:SetScript("OnTextChanged", function(self, byPlayer)
        local text = self:GetText()
        if Suite.IsSecret(text) then return end
        self.hint:SetShown(text == "")
        changed(text, byPlayer)
    end)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    input:SetScript("OnEnterPressed", input.ClearFocus)
    return input
end

-- Native wheel input and a draggable bar; the rows go on its scroll child.
function A.List(parent, x, y, width, height)
    local scroll = PixelLayoutRegion(CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate"))
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    scroll:SetSize(width, height)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, height)
    scroll:SetScrollChild(content)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    return scroll
end

function A.StyleSlider(slider, minimum, maximum, onChange)
    local accent = Color("accent", nil, true)
    local track = PixelLayoutRegion(slider:CreateTexture(nil, "BACKGROUND"))
    track:SetPoint("LEFT", slider, "LEFT", 8, 0)
    track:SetPoint("RIGHT", slider, "RIGHT", -8, 0)
    track:SetHeight(4)
    track:SetColorTexture(A.RGB("idle"))

    local fill = PixelLayoutRegion(slider:CreateTexture(nil, "ARTWORK"))
    fill:SetPoint("LEFT", track, "LEFT")
    fill:SetHeight(4)
    fill:SetColorTexture(unpack(accent))

    local thumb = PixelLayoutRegion(slider:CreateTexture(nil, "OVERLAY"))
    thumb:SetSize(18, 18)
    thumb:SetTexture(SLIDER_THUMB)
    thumb:SetVertexColor(unpack(accent))
    PixelLayoutRegion(slider, "SetThumbTexture", thumb)

    local function Paint(value)
        local fraction = math.max(0, math.min(1, (value - minimum) / (maximum - minimum)))
        fill:SetWidth(math.max(1, (slider:GetWidth() - 16) * fraction))
        fill:SetShown(fraction > 0)
    end
    Paint(slider:GetValue())
    slider:SetScript("OnValueChanged", function(_, value)
        Paint(value)
        onChange(value)
    end)
end

function A.ScaleSlider(parent, x, y, width, minimum, maximum, value, onChange)
    local slider = PixelLayoutRegion(CreateFrame("Slider", "MSUFSuiteInstallScaleSlider", parent))
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    slider:SetSize(width, 24)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minimum, maximum)
    slider:SetValueStep(0.01)
    slider:SetObeyStepOnDrag(true)
    slider:EnableMouse(true)
    slider:SetValue(value)
    A.StyleSlider(slider, minimum, maximum, onChange)
    return slider
end

-- Logo and step counter over the rail, one tab per step over the stage.
function A.BuildHeader(frame, stepCount, onStep)
    A.Fill(frame, 1, 1, A.WIDTH - 2, A.HEAD - 1, "head")
    A.Fill(frame, 1, A.HEAD, A.WIDTH - 2, 1, "borderSoft")
    frame.logo = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
    frame.logo:SetTexture(LOGO)
    frame.logo:SetSize(36, 36)
    frame.logo:SetPoint("TOPLEFT", frame, "TOPLEFT", A.PAD, -14)
    frame.brand = A.Text(frame, 17, 72, 13, 344, 20)
    frame.brand:SetText("MSUF Suite")
    frame.step = A.Text(frame, 13, 72, 34, 344, 16, "muted")
    frame.steps, frame.progress = {}, {}
    for index = 1, stepCount do
        local tab = A.Tile(frame, A.RAIL, 1, 100, A.HEAD - 1, function() onStep(index) end, "flat")
        tab.shade = A.Fill(tab, 0, 0, 100, A.HEAD - 1, "pillBase")
        tab.shade:SetAllPoints(tab)
        tab.caption = A.Text(tab, 15, 16, 11, 68, 18, "soft")
        tab.detail = A.Text(tab, 12, 16, 30, 68, 16, "muted")
        tab.caption:SetWordWrap(false)
        tab.detail:SetWordWrap(false)
        tab.bar = PixelLayoutRegion(tab:CreateTexture(nil, "ARTWORK"))
        tab.bar:SetHeight(4)
        tab.bar:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 0, 0)
        tab.bar:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 0)
        frame.steps[index], frame.progress[index] = tab, tab.bar
    end
end

-- current: the shown step (0 on the first and last page, where no tab is shown), total: how many this setup has.
function A.Progress(frame, current, total)
    local width = A.STAGE_WIDTH / math.max(1, total)
    for index, tab in ipairs(frame.steps) do
        local shown, now = current > 0 and index <= total, index == current
        tab:SetShown(shown)
        if shown then
            tab:ClearAllPoints()
            local left = math.floor((index - 1) * width)
            tab:SetPoint("TOPLEFT", frame, "TOPLEFT", A.RAIL + left - 1, -1)
            tab:SetWidth(math.floor(index * width) - left)
            tab.caption:SetWidth(width - 24)
            -- The first choice needs only the step names. Keep the tabs usable for direct navigation.
            tab.caption:SetHeight(current == 1 and 38 or 18)
            tab.caption:SetJustifyV("MIDDLE")
            tab.detail:SetShown(current ~= 1)
            tab.detail:SetWidth(width - 24)
            tab.shade:SetShown(now)
            A.Tone(tab.caption, now and "text" or "soft")
            tab.bar:SetColorTexture(A.RGB(now and "accent" or index < current and "dim" or "idle"))
        end
    end
end

function A.Refresh()
    if not window or not window:IsShown() or Suite.InCombat() then return end
    for _, record in ipairs(panelOrder) do PaintPanel(record) end
    for _, record in ipairs(labels) do PaintLabel(record) end
end

local function CancelRepaint()
    if repaintPending then
        repaintPending:Cancel()
        repaintPending = nil
    end
end

local function FinishRepaint()
    repaintPending = nil
    if window and window:IsShown() and not Suite.InCombat() then Suite.Dispatch(A.Refresh) end
end

local function AppearanceChanged()
    if repaintPending or not window or not window:IsShown() or Suite.InCombat() then return end
    -- Core and optional skin event listeners may connect in either order.
    -- Repaint once after their palette writes; this is an event-owned job.
    repaintPending = C_Timer.NewTimer(0, FinishRepaint)
end

-- The window starts on a whole screen pixel. Between two of them the screen drops single sides of the one pixel edges
-- inside, as a centered window with an odd number of pixels does.
local function OnPixels(frame)
    local scale, left, top = frame:GetEffectiveScale(), frame:GetLeft(), frame:GetTop()
    local nearest = PixelUtil and PixelUtil.GetNearestPixelSize
    if not nearest or not (Suite.Finite(left) and Suite.Finite(top)) then return end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", nearest(left, scale), nearest(top, scale))
end

-- A window the player drags anywhere on screen (installer, update notice).
function A.Movable(window)
    window.dragged = false
    window:HookScript("OnShow", OnPixels)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self) self:StartMoving() end)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self.dragged = true
        OnPixels(self)
    end)
end

-- Another window in the installer's chrome (UpdateNotice.lua), painted once.
function A.Shell(frame)
    local record = { frame = frame, shell = true }
    panels[frame], panelOrder[#panelOrder + 1] = record, record
    PaintPanel(record)
end

-- The whole window fits every screen, and a very fine UI scale does not shrink it out of reading size.
function A.Fit(frame)
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local room = math.min((width - 32) / A.WIDTH, (height - 32) / A.HEIGHT)
    local scale = math.max(.1, math.min(room, math.max(1, height * .62 / A.HEIGHT)))
    if math.abs(frame:GetScale() - scale) > .001 then frame:SetScale(scale) end
    if not frame.dragged then
        frame:ClearAllPoints()
        frame:SetPoint("CENTER")
    end
    OnPixels(frame)
    -- A color picker that combat closed left the window on the picker's layer.
    if frame:GetFrameStrata() ~= A.STRATA then frame:SetFrameStrata(A.STRATA) end
end

function A.Window(frame)
    window = frame
    local record = { frame = frame, shell = true, installer = UsesInstallerPalette(frame) }
    panels[frame], panelOrder[#panelOrder + 1] = record, record
    PaintPanel(record)
    events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, event, addon)
        if not (window and window:IsShown()) or Suite.InCombat() then return end
        if event ~= "ADDON_LOADED" then
            A.Fit(window)
            return Suite.Installer.ScreenChanged(window)
        end
        if addon == "MidnightSimpleUnitFrames_Options" or addon == "MSUF_Suite_Skin" or addon == "MapkoSkin" then
            Bridge.WatchMenuAppearance(A, AppearanceChanged)
            AppearanceChanged()
        end
    end)
    frame:HookScript("OnShow", function(self)
        if Suite.InCombat() or not self:IsShown() then return end
        events:RegisterEvent("ADDON_LOADED")
        events:RegisterEvent("UI_SCALE_CHANGED")
        events:RegisterEvent("DISPLAY_SIZE_CHANGED")
        Bridge.WatchMenuAppearance(A, AppearanceChanged)
        A.Refresh()
        Suite.Skin.RegisterMenu(self, "installerMotion")
    end)
    frame:HookScript("OnHide", function()
        CancelRepaint()
        events:UnregisterAllEvents()
        Bridge.UnwatchMenuAppearance(A)
    end)
    Suite.Skin.RegisterMenu(frame, "installerMotion")
end

function A.CreateWindow()
    local window = PixelLayoutRegion(CreateFrame("Frame", "MSUFSuiteInstallFrame", UIParent))
    window:SetSize(A.WIDTH, A.HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata(A.STRATA)
    -- MSUF's menu shares DIALOG strata (window level 10, its popups 400), and
    -- the host may open the installer while the menu is up. Set once, before
    -- the children exist: a fixed level never ratchets.
    window:SetFrameLevel(INSTALLER_FRAME_LEVEL)
    A.Window(window)
    A.Movable(window)
    window:Hide()
    return window
end
