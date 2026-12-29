local _, NS = ...
local S, Window = MSUFSuite.Suite, NS.Window
local CreateFontString, CreateTexture = S.CreateFontString, S.CreateTexture
local CONTROL, HOVER, LINE, PANEL_STYLE, RAISED, TEXT

local function Tint(view, target, fallback, isText)
    local tints = isText and view.textTints or view.textureTints
    tints[target] = fallback
    local color = view.palette[fallback] or fallback
    if isText then target:SetTextColor(unpack(color))
    elseif target == view.artMask or target == view.reportMask or target == view.gearMask then
        target:SetColorTexture(color[1], color[2], color[3], 1)
    else target:SetColorTexture(unpack(color)) end
end

local function Fill(view, parent, layer, color, inset, sublevel)
    local texture = CreateTexture(parent, nil, layer, nil, sublevel)
    texture:SetPoint("TOPLEFT", inset or 0, -(inset or 0))
    texture:SetPoint("BOTTOMRIGHT", -(inset or 0), inset or 0)
    Tint(view, texture, color)
    return texture
end

local function ApplySurface(view, frame, record)
    local skin, applied, reason = view.skin
    if skin then applied, reason = skin:SkinFrame(frame, record.style) end
    local themed = applied == true and reason == "applied"
    local plain = not themed and not (view.glassLook and record.style.keepGlassFill == false)
    if record.border then record.border:SetShown(plain) end
    if record.fill then record.fill:SetShown(plain) end
    if record.hover then record.hover:SetShown(not themed) end
    if frame.underline then frame.underline:SetShown(frame.selected == true and not themed) end
    if themed and frame.selected then skin:SetActive(frame, true) end
    record.themed = themed
end

local function TrackSurface(view, frame, border, fill, style, hover)
    local record = { border = border, fill = fill, style = style, hover = hover }
    view.surfaces[frame] = record
    if view.skin then ApplySurface(view, frame, record) end
end

local function Surface(view, parent, color, kind, style)
    local frame = Window.CreateChild(view, kind or "Frame", parent)
    local border = Fill(view, frame, "BACKGROUND", LINE)
    local fill = Fill(view, frame, "BORDER", color, 1)
    local hover = kind == "Button" and Fill(view, frame, "HIGHLIGHT", HOVER, 1) or nil
    TrackSurface(view, frame, border, fill, style or PANEL_STYLE, hover)
    return frame, fill
end

local function Rule(view, parent, point, color)
    local texture = CreateTexture(parent, nil, "ARTWORK")
    texture:SetPoint(point .. "LEFT")
    texture:SetPoint(point .. "RIGHT")
    texture:SetHeight(1)
    Tint(view, texture, color)
    return texture
end

local function Font(view, parent, size, color, justify, value)
    local text = CreateFontString(parent, nil, "OVERLAY", "GameFontHighlightSmall")
    S.SetFont(text, view.fontPath, size + (value and view.readableValues and 2 or 0), "")
    Tint(view, text, color, true)
    text:SetJustifyH(justify or "LEFT")
    text:SetWordWrap(false)
    local fonts = value and view.valueFonts or view.fonts
    fonts[text] = size
    return text
end

-- The runtime and its data providers supply readable values to this painter.
local function Text(text, value)
    if text.panelText ~= value then
        text.panelText = value
        text:SetText(value)
    end
end

local function Visible(frame, shown)
    if frame.panelShown ~= shown then
        frame.panelShown = shown
        frame:SetShown(shown)
    end
end

local function Place(frame, x, y, width, height)
    if frame.panelX ~= x or frame.panelY ~= y then
        frame.panelX, frame.panelY = x, y
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", x, -y)
    end
    if frame.panelWidth ~= width or frame.panelHeight ~= height then
        frame.panelWidth, frame.panelHeight = width, height
        frame:SetSize(width, height)
    end
end

local function ClickLabel(view, parent, text, action)
    local button = Surface(view, parent, RAISED, "Button", CONTROL)
    local label = Font(view, button, 12, TEXT, "CENTER")
    label:SetPoint("LEFT", 4, 0)
    label:SetPoint("RIGHT", -4, 0)
    label:SetText(text)
    button:SetScript("OnClick", action)
    return button, label
end

local function ShowWindowTooltip(button)
    if NS.Host.Safety.IsForbidden(GameTooltip) then return end
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(button.tooltip)
    GameTooltip:Show()
end

local function HideWindowTooltip(button)
    NS.Host.Safety.HideOwnedTooltip(button)
end

local function WindowTooltip(button, label)
    button.tooltip = label
    button:HookScript("OnEnter", ShowWindowTooltip)
    button:HookScript("OnLeave", HideWindowTooltip)
    button:HookScript("OnHide", HideWindowTooltip)
end

function NS.BindViewWidgets(valueControl, valueHover, valueLine, valuePanelStyle, valueRaised, valueText)
    CONTROL, HOVER, LINE, PANEL_STYLE = valueControl, valueHover, valueLine, valuePanelStyle
    RAISED, TEXT = valueRaised, valueText
    return ApplySurface, ClickLabel, Fill, Font,
        Place, Rule, Surface, Text,
        Tint, TrackSurface, Visible, WindowTooltip
end
