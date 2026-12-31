local _, P = ...
local S = P.Suite
local C = P.Chat
local M = C.M

-- The menu paints the same panel. A native scrollbar thumb drives the
-- accent by anchoring alone, without reading chat lines or scroll offsets.
function C.SeparatePanel(visual, frame, c, height)
    if not height or height == 0 then
        if visual.caption then
            visual.caption:Hide()
            visual.rail:Hide()
            visual.thumb:Hide()
        end
        return
    end
    if not visual.caption then
        local caption = S.CreateFontString(frame, nil, "OVERLAY", "GameFontHighlightSmall")
        caption:SetJustifyH("LEFT")
        caption:SetWordWrap(false)
        visual.caption = caption
        visual.rail = C.Fill(frame, "BORDER")
        visual.thumb = C.Fill(frame, "OVERLAY")
    end
    local caption = visual.caption
    local font = S.ResolveFont(c.tabFont) or S.GlobalFontPath()
    if visual.captionFont ~= font then
        caption:SetFont(font, 10, "")
        caption:SetText(S.Text("Chat"))
        visual.captionFont = font
    end
    caption:SetShadowColor(0, 0, 0, 1)
    caption:SetShadowOffset(1, -1)
    caption:SetTextColor(S.RGB(c.tabInactiveColor))
    caption:ClearAllPoints()
    caption:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 12)
    caption:SetWidth(58)
    caption:SetShown(height > 30 or not c.headerClock)
    local rail, thumb = visual.rail, visual.thumb
    local x = c.padding - 9
    rail:ClearAllPoints()
    rail:SetPoint("TOPLEFT", frame, "TOPRIGHT", x, -3)
    rail:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", x, 2)
    rail:SetWidth(3)
    C.Tint(rail, c.borderColor, 42)
    thumb:ClearAllPoints()
    thumb:SetWidth(4)
    C.Tint(thumb, c.tabActiveColor, 93)
    local bar = frame.ScrollBar
    local track = not visual.previewToolbar and type(bar) == "table" and not P.NS.Safety.IsForbidden(bar) and bar.Track
    local slider = type(track) == "table" and not P.NS.Safety.IsForbidden(track) and track.Thumb
    local sample = visual.previewToolbar
    local show = c.padding >= 10 and (sample or type(slider) == "table" and not P.NS.Safety.IsForbidden(slider))
    if show and sample then
        thumb:SetPoint("BOTTOM", rail, "BOTTOM", 0, 8)
        thumb:SetHeight(22)
    elseif show then
        thumb:SetPoint("TOPLEFT", slider, "TOPLEFT", x, 0)
        thumb:SetPoint("BOTTOMLEFT", slider, "BOTTOMLEFT", x, 0)
    end
    rail:SetShown(show == true)
    thumb:SetShown(show == true)
end

function C.HasTabStyle(config)
    return config.hideTabArt or config.tabPanel and (config.panelAlpha > 0 or config.minimalChrome)
end

-- Compact native tabs retain their titles and click/drag targets. Only our
-- marker moves above the selected tab; no line spans the whole chat window.
function C.PlaceTabMarker(line, tab, config)
    line:ClearAllPoints()
    if config.separateHeader and config.headerToolbar and not config.minimalChrome then
        -- Blizzard places the 8px title region 5px below the tab center.
        -- Follow the title itself, leaving room for glyphs taller than its box.
        local gap = math.max(3, math.ceil((config.tabFontSize or 0) * .5) - 2)
        line:SetPoint("TOPLEFT", tab.Text, "BOTTOMLEFT", 0, -gap)
        line:SetPoint("TOPRIGHT", tab.Text, "BOTTOMRIGHT", 0, -gap)
        line:SetHeight(1)
        return
    end
    local edge = config.minimalChrome and "TOP" or "BOTTOM"
    line:SetPoint(edge .. "LEFT", tab, edge .. "LEFT", 5, 1)
    line:SetPoint(edge .. "RIGHT", tab, edge .. "RIGHT", -5, 1)
    line:SetHeight(config.minimalChrome and 1 or 2)
end

-- Glass uses a short solid left margin followed by a fade to the right.
-- Normal gradient controls keep their symmetric transparent edges.
function C.PlaceGradient(visual, panel, minimal)
    local left, right = visual.gradientLeft, visual.gradientRight
    left:ClearAllPoints()
    right:ClearAllPoints()
    left:SetPoint("TOPLEFT", panel, "TOPLEFT")
    if minimal then
        left:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT")
        left:SetWidth(50)
        right:SetPoint("TOPLEFT", left, "TOPRIGHT")
    else
        left:SetPoint("BOTTOMRIGHT", panel, "BOTTOM")
        right:SetPoint("TOPLEFT", panel, "TOP")
    end
    right:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT")
end

-- Own the entire decorated strip as one fade target. The legacy strip,
-- individual tab boxes and the selected tab underline keep their roles.
function C.StyleStrip(holder, parent, frame, visual, c, top, geometry)
    local band = holder.styleStrip
    local ns = P.NS
    if not ns.HeadingStyled(c) then
        if band then band:Hide() end
        holder.activeStrip = nil
        return false
    end
    if not band then
        band = S.CreateFrame("Frame", nil, parent)
        band:SetFrameLevel(parent:GetFrameLevel())
        band.fill = S.CreateTexture(band, nil, "BACKGROUND")
        band.fill:SetAllPoints()
        holder.styleStrip = band
    end
    local header = C.SeparateHeight(c)
    local height = header > 0 and header or math.max(top, c.tabHeight or 24)
    local x, y = c.tabX or 0, c.tabY or 0
    if header > 0 then x, y = 0, 0 end
    band:ClearAllPoints()
    band:SetPoint("TOPLEFT", frame, "TOPLEFT", -c.padding + x, height + y)
    band:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", c.padding + x, y)
    local r, g, b = ns.RGB(c.headerColor)
    local alpha = c.headerOpacity / 100
    band.fill:SetColorTexture(r, g, b, alpha)
    ns.PaintHeadingEdges(band, band.fill, c, alpha)
    C.ShapeStrip(band, parent, band.fill, visual.panel, geometry)
    ns.ClipSurface(band.fill, band.stripMask)
    holder.activeStrip = band
    band:Show()
    return true
end

function C.PaintDockGradient(strip, config)
    local r, g, b = S.RGB(config.panelColor)
    local minimal = config.minimalChrome
    local alpha = (minimal and config.panelAlpha or math.min(100, config.panelAlpha + 12)) / 100
    local first, last = CreateColor(r, g, b, alpha), CreateColor(r, g, b, minimal and 0 or alpha)
    strip:SetColorTexture(1, 1, 1, 1)
    strip:SetGradient("HORIZONTAL", first, last)
end

local function ChromeAlpha(visual, focused, tools)
    if not C.HoverChrome(visual) and not (tools and M.config.toolbarHoverOnly) then return 1 end
    if not visual then return 0 end
    return C.ChatInUse(visual, focused) and 1 or 0
end

-- Background art appears only when the chat is in use. Incoming text keeps
-- Blizzard's native individual-message fading, without an empty dark box.
-- These are Suite-owned textures, so hover/focus can update them in combat.
function C.UpdateMinimalChrome(visual, focused)
    local alpha = ChromeAlpha(visual, focused)
    local c = M.config
    local hasBackground = alpha > 0 and (c.panelAlpha or 0) > 0
    if c.compactChat and M.positionFrame then C.UpdateCompactHeight(visual, alpha == 1) end
    if visual.panel then
        visual.panel:SetAlpha(alpha)
        visual.panel:SetShown(hasBackground and not c.panelGradient)
    end
    if visual.gradientLeft then
        local showGradient = hasBackground and c.panelGradient == true
        visual.gradientLeft:SetAlpha(alpha)
        visual.gradientRight:SetAlpha(alpha)
        visual.gradientLeft:SetShown(showGradient)
        visual.gradientRight:SetShown(showGradient)
    end
    if not (M.dockStrip or M.toolbar) then return end
    local selected = M.visuals[C.DockSelection() or ChatFrame1]
    local dockAlpha = selected == visual and alpha or ChromeAlpha(selected)
    local currentStrip = M.activeStrip or M.dockStrip
    if currentStrip then
        -- The selected window owns the strip until the idle fade is released.
        if not (selected and selected.faded and selected.fadeParts[7] == currentStrip) then
            currentStrip:SetAlpha(dockAlpha)
        end
    end
    if M.toolbar then
        -- Another window's hover or input leaves the tools at the idle alpha of the faded window that owns them.
        if selected and selected ~= visual and selected.faded and selected.fadeParts[4] == M.toolbar then return end
        local toolsAlpha = dockAlpha
        if M.config.toolbarHoverOnly and not C.HoverChrome(selected) then
            local focus
            if selected == visual then focus = focused end
            toolsAlpha = ChromeAlpha(selected, focus, true)
        end
        M.toolbar:SetAlpha(toolsAlpha)
        if M.toolbarDrag then M.toolbarDrag:SetAlpha(toolsAlpha) end
        if M.toolbarResize then M.toolbarResize:SetAlpha(toolsAlpha) end
    end
end
