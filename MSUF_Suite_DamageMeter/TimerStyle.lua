local _, P = ...
local D, S = P.DamageMeter, P.Suite
local M = D.M
local CORNERS = { [2] = "TOPLEFT", [3] = "TOPRIGHT", [4] = "BOTTOMLEFT", [5] = "BOTTOMRIGHT" }
local ATTACH = { [2] = "BOTTOMLEFT", [3] = "BOTTOMRIGHT", [4] = "TOPLEFT", [5] = "TOPRIGHT" }
local ALIGN = { "LEFT", "CENTER", "RIGHT" }

function D.NewTimer(parent)
    local frame = S.CreateFrame("Frame", nil, parent)
    frame.background = S.CreateTexture(frame, nil, "BACKGROUND")
    frame.background:SetAllPoints(frame)
    frame.edges = {}
    for i = 1, 4 do frame.edges[i] = S.CreateTexture(frame, nil, "BORDER") end
    frame.text = S.CreateFontString(frame, nil, "OVERLAY")
    frame:Hide()
    return frame
end

-- STYLE > Shapes: the timer box takes the control shape of its height (a pill or slanted caps; nil while square),
-- its border the shape's edge. Reshapes only when the geometry changed; returns it.
local function ShapeTimer(frame, height, style)
    local skin = P.NS.Skin
    local shape = style.windowShape and skin.GetOwnedControlGeometry(height, style.shapeFamily, style.shapeLean) or nil
    if frame.shape ~= shape then
        skin.ShapeOwnedTexture(frame.background, shape)
        if shape then
            frame.ring = frame.ring or S.CreateTexture(frame, nil, "BORDER")
            frame.ring:SetAllPoints(frame)
            skin.ShapeOwnedTexture(frame.ring, shape, true)
        end
        frame.shape = shape
    end
    return shape
end

function D.PaintTimerStyle(frame, config, style)
    local c = config or M.config
    style = style or M.style
    local width = c.timerDecimals and 5.5 or 4
    if c.timerFormat and c.timerFormat ~= D.TIMER_FORMAT.PLAIN then width = width + 1 end
    frame:SetSize(c.timerSize * width, c.timerSize + 8)
    local r, g, b = S.RGB(c.timerBackground)
    local shaped = ShapeTimer(frame, c.timerSize + 8, style) ~= nil
    if shaped then
        frame.background:SetVertexColor(r, g, b, c.timerBackgroundAlpha / 100)
    else
        frame.background:SetColorTexture(r, g, b, c.timerBackgroundAlpha / 100)
    end
    r, g, b = S.RGB(c.timerBorderColor)
    S.PlaceEdges(frame.edges, frame, shaped and 0 or c.timerBorderSize, r, g, b, 1)
    if frame.ring then
        frame.ring:SetVertexColor(r, g, b, 1)
        frame.ring:SetShown(shaped and c.timerBorderSize > 0)
    end
    r, g, b = S.RGB(c.timerTextColor)
    frame.liveR, frame.liveG, frame.liveB = r, g, b
    frame.dim = c.timerDesaturate and r * .299 + g * .587 + b * .114 or nil
    D.FontStyle(frame.text, c.timerSize, "timer", style)
    frame.text:ClearAllPoints()
    frame.text:SetPoint("LEFT", frame, "LEFT", 4, style.baseline)
    frame.text:SetPoint("RIGHT", frame, "RIGHT", -4, style.baseline)
    frame.text:SetJustifyH(ALIGN[c.timerAlign] or "CENTER")
    frame.textR, frame.textG, frame.textB = nil, nil, nil
end

function D.AnchorTimer(frame, win)
    local c = win and win.menuConfig or M.config
    local anchor = c.timerAnchor
    frame:ClearAllPoints()
    if CORNERS[anchor] and win then
        local target = anchor <= 3 and c.headerVisible ~= false and win.header or win.frame
        frame:SetPoint(ATTACH[anchor], target, CORNERS[anchor], c.timerDockX, c.timerDockY)
    else
        local target = c.timerFrameAnchor
        local parent = (target or "") ~= "" and S.MoverParent(frame, target, "CENTER") or UIParent
        frame:SetPoint("CENTER", parent, "CENTER", c.timerX, c.timerY)
    end
end

function D.TimerAnchorShown()
    local c = M.config
    if M.uiHidden then return false end
    if c.timerAnchor == 1 then return true end
    local win = D.windows[c.timerWindow]
    return c.timerWindow <= c.windowCount and win and win.shown and not win.faded
end

-- The menu sample uses the real painter and docking anchors. Free screen
-- coordinates belong to Edit Mode; here a free timer is shown above the sample.
function D.LayoutMenuTimer(win, parent)
    local c = win.menuConfig or M.config
    local width, height = c[D.KEYS[win.index].Width], (D.WindowHeight(win))
    local outside = c.headerVisible ~= false and c.headerOutside and c.headerHeight or 0
    local border = (win.menuStyle or M.style).windowBorder
    local pad = border.size > 0 and math.max(0, border.size + border.gap) or 0
    local left, right, top, bottom = -pad, width + pad, -outside - pad, height + pad
    local enabled = c.combatTime and c.timer and (c.timerAnchor == 1
        or c.timerWindow == win.index and win.index <= c.windowCount)
    local frame = win.sampleTimer
    if enabled then
        frame = frame or D.NewTimer(parent)
        win.sampleTimer = frame
        D.PaintTimerStyle(frame, c, win.menuStyle)
        local tw, th = frame:GetWidth(), frame:GetHeight()
        local x, y = (width - tw) / 2, -outside - th - 8
        local anchor = c.timerAnchor
        if anchor ~= 1 then
            x = (anchor == 3 or anchor == 5) and width - tw + c.timerDockX or c.timerDockX
            y = anchor <= 3 and -outside - th - c.timerDockY or height - c.timerDockY
        end
        left, right = math.min(left, x), math.max(right, x + tw)
        top, bottom = math.min(top, y), math.max(bottom, y + th)
        frame.previewX, frame.previewY = x, y
        local seconds = win.sampleSeconds or 95
        D.SetCombatClock(frame.text, seconds, c.timerFormat, c.timerDecimals and math.floor(seconds % 1 * 10) or nil)
        frame.clockSecond = nil
        frame.text:SetTextColor(frame.liveR, frame.liveG, frame.liveB)
        frame:Show()
    elseif frame then frame:Hide() end
    win.previewTimerShown = enabled == true
    win.previewWidth, win.previewHeight = right - left, bottom - top
    win.frame:ClearAllPoints()
    win.frame:SetPoint("TOPLEFT", parent, "TOPLEFT", -left, top)
    if enabled then
        if c.timerAnchor == 1 then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", win.frame, "TOPLEFT", frame.previewX, -frame.previewY)
        else D.AnchorTimer(frame, win) end
    end
end
