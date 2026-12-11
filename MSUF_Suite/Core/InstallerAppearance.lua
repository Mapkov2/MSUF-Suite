local _, Suite = ...
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region, policy, ...)
    if type(policy) == "string" then return region[policy](region, ...) end
    return region
end

-- Only the installer's chrome lives here. Profile samples and palette
-- swatches remain owned by InstallerProfiles and describe the staged install.
local A = {}
Suite.InstallerAppearance = A
local Bridge = Suite.HostBridge
local panels, panelOrder, labels = {}, {}, {}
local window, progressPage, events, repaintPending
local unpack = unpack
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CORE_MEDIA = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\"
local SLIDER_THUMB = CORE_MEDIA .. (Suite.Client.isForever and "Menu2\\Classic\\slider_thumb.tga" or "msuf_slider_thumb.tga")
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 } }
local NEUTRAL, TEXT = { 0.08, 0.08, 0.08, 0.98 }, { 1, 1, 1, 1 }
local TEMPLATE_ROLES = { GameFontNormalLarge = "hero", GameFontNormal = "card",
    GameFontNormalSmall = "caption", GameFontHighlightSmall = "supporting" }
local FALLBACK_FIELDS = { bg = "bgColor", popup = "bgColor", panel2 = "headerColor",
    pillBase = "headerColor", pillHover = "trackColor", pillActive = "headerColor",
    border = "borderColor", borderSoft = "borderColor", pillEdgeActive = "barColor",
    accent = "barColor", title = "titleColor", text = "leftColor", muted = "rightColor" }
local fallback, installerColors = {}, {}
local installerHex = Suite.Client.isForever and {
    popup = "0e1013", panel2 = "111317", pillBase = "212426", pillHover = "303332",
    pillActive = "675e40", border = "35322c", borderSoft = "16191e",
    pillEdgeActive = "ddb45e", accent = "ddb45e", title = "f5e7cc", text = "f8f6ed", muted = "dbe4ef",
} or { pillEdgeActive = "78b8f0", accent = "78b8f0", title = "edf3fc", muted = "bdc9d8" }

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

local function PaintPanel(record)
    local selected = record.selected or record.primary
    local installer = record.installer
    if record.marker then
        record.marker:SetColorTexture(unpack(Color("accent", nil, installer)))
        record.marker:SetShown(selected == true)
    end
    if record.nativeButton then
        record.frame:SetActive(selected)
        return
    end
    local fill = record.shell and Color("popup", "bg", installer)
        or Color(selected and "pillActive" or record.hovered and "pillHover"
            or record.button and "pillBase" or "panel2", "card", installer)
    local edge = selected and (record.accent or Color("pillEdgeActive", "accent", installer))
        or Color(record.shell and "border" or "borderSoft", "border", installer)
    if installer or record.button or not Bridge.MenuMaterial(record.frame, record.shell and "popup" or "card") then
        PixelLayoutRegion(record.frame, "SetBackdrop", BACKDROP)
        record.frame:SetBackdropColor(unpack(fill))
        record.frame:SetBackdropBorderColor(unpack(edge))
    end
end

function A.Style(panel, selected, primary, accent)
    local record = panels[panel]
    record.selected, record.primary, record.accent = selected == true, primary == true, accent
    PaintPanel(record)
end

function A.Panel(parent, x, y, width, height, button)
    local installer = UsesInstallerPalette(parent)
    local panel = button and not installer and Bridge.MenuButton(parent, width, height) or nil
    local nativeButton = panel ~= nil
    panel = panel or PixelLayoutRegion(CreateFrame(button and "Button" or "Frame", nil, parent, "BackdropTemplate"))
    panel:SetSize(width, height)
    panel:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
    local record = { frame = panel, button = button, nativeButton = nativeButton, installer = installer }
    panels[panel], panelOrder[#panelOrder + 1] = record, record
    if button then
        -- Ordinary skin buttons share their idle and active material. Keep
        -- the installer's staged choice visible independently of that skin.
        local marker = PixelLayoutRegion(panel:CreateTexture(nil, "ARTWORK"))
        marker:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
        marker:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 4)
        marker:SetWidth(2)
        record.marker, panel.suiteSelectionMarker = marker, marker
        local enter, leave = panel:GetScript("OnEnter"), panel:GetScript("OnLeave")
        -- Call the original UI painter from persistent hooks: later profile
        -- and module handlers replace scripts without losing hover cleanup.
        panel:SetScript("OnEnter", nil)
        panel:SetScript("OnLeave", nil)
        panel:HookScript("OnEnter", function(self)
            record.hovered = true
            if enter then enter(self) end
            PaintPanel(record)
        end)
        panel:HookScript("OnLeave", function(self)
            record.hovered = false
            if leave then leave(self) end
            PaintPanel(record)
        end)
        if nativeButton then Bridge.MenuButtonLabel(panel):Hide() end
    end
    PaintPanel(record)
    return panel
end

local function PaintLabel(record)
    local label = record.label
    -- Palette buttons retain their compact two-line captions.
    local role = type(record.parent.look) == "string" and "supporting" or record.role
    local title = role == "hero" or role == "heading" or role == "section" or role == "card"
    local color = Color(title and "title" or (role == "supporting" or role == "caption") and "muted" or "text", "text", record.installer)
    if not Bridge.MenuFont(label, color, role) then
        label:SetTextColor(unpack(color))
        label:SetShadowColor(0, 0, 0, 0)
        label:SetShadowOffset(0, 0)
    end
end

function A.Label(parent, template, x, y, width, height, role)
    local label = PixelLayoutRegion(parent:CreateFontString(nil, "OVERLAY", template))
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetSize(width, height)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    local record = { label = label, parent = parent, role = role or TEMPLATE_ROLES[template] or "body", installer = UsesInstallerPalette(parent) }
    labels[#labels + 1] = record
    PaintLabel(record)
    return label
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

function A.StyleSlider(slider, minimum, maximum, onChange)
    local accent = Color("accent", nil, true)
    local track = PixelLayoutRegion(slider:CreateTexture(nil, "BACKGROUND"))
    track:SetPoint("LEFT", slider, "LEFT", 8, 0)
    track:SetPoint("RIGHT", slider, "RIGHT", -8, 0)
    track:SetHeight(8)
    track:SetColorTexture(unpack(Color("border", "borderSoft", true)))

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

local progressTotal

function A.Progress(frame, page, total)
    progressPage = page
    local count = total or #frame.progress
    progressTotal = count
    local installer = UsesInstallerPalette(frame)
    local accent, idle = Color("accent", nil, installer), Color("borderSoft", "border", installer)
    local width = (508 - (count - 1) * 7) / math.max(1, count)
    for index, segment in ipairs(frame.progress) do
        local shown = index <= count
        segment:SetShown(shown)
        if shown then
            segment:SetSize(width, 3)
            segment:ClearAllPoints()
            segment:SetPoint("TOPLEFT", frame, "TOPLEFT", 36 + (index - 1) * (width + 7), -87)
            segment:SetColorTexture(unpack(index <= page and accent or idle))
        end
    end
end

function A.Refresh()
    if not window then return end
    for _, record in ipairs(panelOrder) do PaintPanel(record) end
    for _, record in ipairs(labels) do PaintLabel(record) end
    if progressPage then A.Progress(window, progressPage, progressTotal) end
end

local function FinishRepaint()
    repaintPending = nil
    if window and window:IsShown() then Suite.Dispatch(A.Refresh) end
end
local function AppearanceChanged()
    if repaintPending or not window or not window:IsShown() then return end
    -- Core and optional skin event listeners may connect in either order.
    -- Repaint once after their palette writes; this is an event-owned job.
    repaintPending = true
    C_Timer.After(0, FinishRepaint)
end

-- A window the player drags anywhere on screen (installer, update notice).
function A.Movable(window)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self) self:StartMoving() end)
    window:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
end

-- Another window in the installer's chrome (UpdateNotice.lua), painted once.
function A.Shell(frame)
    local record = { frame = frame, shell = true }
    panels[frame], panelOrder[#panelOrder + 1] = record, record
    PaintPanel(record)
end

function A.Window(frame)
    window = frame
    local record = { frame = frame, shell = true, installer = UsesInstallerPalette(frame) }
    panels[frame], panelOrder[#panelOrder + 1] = record, record
    PaintPanel(record)
    frame:HookScript("OnShow", A.Refresh)
    frame:HookScript("OnShow", function() Suite.Skin.RegisterMenu(frame, "installerMotion") end)
    Suite.Skin.RegisterMenu(frame, "installerMotion")
    Bridge.WatchMenuAppearance(A, AppearanceChanged)
    events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED")
    events:SetScript("OnEvent", function(_, _, addon)
        if addon == "MidnightSimpleUnitFrames_Options" or addon == "MSUF_Suite_Skin" or addon == "MapkoSkin" then
            Bridge.WatchMenuAppearance(A, AppearanceChanged)
            AppearanceChanged()
        end
    end)
end
