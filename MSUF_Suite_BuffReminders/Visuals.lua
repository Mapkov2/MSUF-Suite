local _, P = ...
local NS, S = P.NS, P.Suite
local R = P.BuffReminders
local SQUARE = "RECTANGLE"
-- The secure runtime buttons and the menu's ordinary buttons share regions,
-- crop, typography and layout. Action attributes remain in the controller.
local function PlaceIconArt(button, width)
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", width, -width)
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -width, width)
end

function R.CreateIcon(button, width)
    button.icon = S.PrepareIconTexture(S.CreateTexture(button, nil, "ARTWORK"), true)
    button.reminderEdgeWidth = width or 1
    PlaceIconArt(button, button.reminderEdgeWidth)
    button.border = S.CreateTexture(button, nil, "BACKGROUND")
    button.border:SetAllPoints(button)
    button.border:SetColorTexture(1, .72, .34, 1)
    button.count = S.CreateFontString(button, nil, "OVERLAY", "GameFontHighlightSmall")
    button.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
end

-- Look resolution belongs to settings/compile, never aura or bag evaluation.
-- Icon shape's default Square takes STYLE > Shapes' shape.
function R.IconLook(config, trial)
    local choice = config.iconShape or 1
    local shape = choice == 1 and NS.ShapeArt.Follow("buffReminders", trial) or NS.IconShapeIds[choice] or SQUARE
    if not config.iconSkin or config.iconSkin == "CUSTOM" then return shape end
    return shape, NS.HostBridge.IconSkinLook(config.iconSkin, shape)
end

local function SquareColor(frame, r, g, b)
    for i = 1, 4 do frame.edges[i]:SetColorTexture(r, g, b, 1) end
end

local function SizeSquareBorder(frame, width)
    frame.edges[1]:SetHeight(width)
    frame.edges[2]:SetHeight(width)
    frame.edges[3]:SetWidth(width)
    frame.edges[4]:SetWidth(width)
end

local function SquareBorder(button)
    if button.reminderSquareBorder then return button.reminderSquareBorder end
    local frame = CreateFrame("Frame", nil, button)
    frame:SetAllPoints(button)
    frame:SetFrameLevel(button:GetFrameLevel() + 1)
    frame.edges, frame.SetColorTexture = {}, SquareColor
    for i, edge in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local texture = S.CreateTexture(frame, nil, "OVERLAY", nil, 7)
        frame.edges[i] = texture
        local first = edge == "BOTTOM" and "BOTTOMLEFT" or edge == "RIGHT" and "TOPRIGHT" or "TOPLEFT"
        local last = edge == "TOP" and "TOPRIGHT" or edge == "LEFT" and "BOTTOMLEFT" or "BOTTOMRIGHT"
        texture:SetPoint(first, frame, first)
        texture:SetPoint(last, frame, last)
    end
    SizeSquareBorder(frame, button.reminderEdgeWidth)
    frame:Hide()
    button.reminderSquareBorder = frame
    return frame
end

local function SetBorderWidth(buttons, width)
    for _, button in ipairs(buttons) do
        button.reminderEdgeWidth = width
        if not button.reminderStyleLook and (not button.reminderStyleShape or button.reminderStyleShape == SQUARE) then
            button.icon:ClearAllPoints()
            PlaceIconArt(button, width)
        end
        if button.reminderSquareBorder then SizeSquareBorder(button.reminderSquareBorder, width) end
    end
end

-- One layout unit is the authored border. At small scales native rounding can
-- hide every side, including the missing-buff alert. Keep one pixel in that case.
function R.RefreshBorderScale(self, fit)
    local read = NS.HostBridge and NS.HostBridge.ScreenPixelUnit
    local pixel = read and read() or S.PixelUnit()
    if not pixel or fit and fit <= 0 then return end
    pixel = pixel / (fit or 1)
    local width = pixel > 2 and pixel or 1
    if (self.view.borderInset or 1) == width then return end
    self.view.borderInset = width
    SetBorderWidth(self.view.buttons, width)
    if self.raid.buttons then SetBorderWidth(self.raid.buttons, width) end
end

-- Core's global scale changes UIParent directly. One unscaled frame measuring
-- a UIParent-scaled square sees that native resize, even without a display event.
local scaleListeners, scaleProbe = {}, nil
local function NotifyScale()
    for _, refresh in pairs(scaleListeners) do refresh() end
end

function S.BuffRemindersWatchScale(owner, callback)
    if scaleListeners[owner] == callback then return end
    scaleListeners[owner] = callback
    if not scaleProbe and callback and UIParent and UIParent.SetScale then
        local marker = CreateFrame("Frame", nil, UIParent)
        marker:SetSize(100, 100)
        marker:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT")
        scaleProbe = CreateFrame("Frame", nil, UIParent)
        scaleProbe:SetIgnoreParentScale(true)
        scaleProbe:SetAllPoints(marker)
        scaleProbe:SetScript("OnEvent", NotifyScale)
    end
    if not scaleProbe then return end
    if next(scaleListeners) then
        scaleProbe:SetScript("OnSizeChanged", NotifyScale)
        scaleProbe:RegisterEvent("UI_SCALE_CHANGED")
        scaleProbe:RegisterEvent("DISPLAY_SIZE_CHANGED")
    else
        scaleProbe:SetScript("OnSizeChanged", nil)
        scaleProbe:UnregisterAllEvents()
    end
end

local function ApplyDisplayScale(self)
    if self.listen.suspended or NS.IsCombatLocked() then
        S.Queue("buffReminders")
        return
    end
    R.RefreshBorderScale(self)
end

function R.WatchBorderScale(self, enabled)
    if not enabled then
        S.BuffRemindersWatchScale(self, nil)
        return
    end
    local changed = self.view.borderScaleChanged
    if not changed then
        changed = function() ApplyDisplayScale(self) end
        self.view.borderScaleChanged = changed
    end
    S.BuffRemindersWatchScale(self, changed)
end

local function ShapeBorder(button, shape)
    local art = NS.HostBridge.IconShapeArt(shape)
    button.reminderBorderArt = art
    if art then
        button.border:SetDrawLayer("OVERLAY", 7)
        button.border:SetTexture(art)
    else
        button.border:SetDrawLayer("BACKGROUND", 0)
        -- The painters tint the ring art; the plain border draws its own color.
        button.border:SetVertexColor(1, 1, 1, 1)
        button.border:SetColorTexture(1, .72, .34, 1)
    end
    button.alertColor = nil
end

-- Secure runtime and ordinary preview buttons use exactly this cold painter.
function R.StyleIcon(button, config, look, shape)
    local size = config.size
    if button.reminderStyleSize == size and button.reminderStyleLook == look
        and button.reminderStyleShape == shape then return end
    local previous = button.reminderStyleSize ~= nil
    local shaped = shape ~= SQUARE or button.reminderStyleShape and button.reminderStyleShape ~= SQUARE
    local skinChanged = look ~= nil or button.reminderSkinned
    if skinChanged or shaped and button.reminderEdgeWidth ~= 1 then
        button.icon:ClearAllPoints()
        PlaceIconArt(button, look and 0 or shape == SQUARE and button.reminderEdgeWidth or 1)
    end
    local actual = shape
    if shaped or skinChanged then
        actual = NS.HostBridge.ApplyIconShape(button, shape, button.icon, nil, button.icon)
    end
    if shaped or previous and button.reminderBorderArt then ShapeBorder(button, actual) end
    local oldBorder = button.reminderAlertBorder or button.border
    if button.alertPulse then button.alertPulse:Stop() end
    button.alertPulsing, button.reminderBorderShown = nil, nil
    if button.reminderSquareBorder then button.reminderSquareBorder:Hide() end
    button.reminderAlertBorder = look and actual == SQUARE and SquareBorder(button) or nil
    if (button.reminderAlertBorder or button.border) ~= oldBorder then
        if button.alertPulse then oldBorder:SetAlpha(1) end
        button.alertPulse = nil
    end
    if skinChanged then
        button.reminderSkinned = NS.HostBridge.PaintIconSkin(button, look, size, size, button.icon)
        button.alertColor = nil
    end
    if skinChanged or shaped then button.border:SetShown(not button.reminderSkinned and not button.reminderAlertBorder) end
    button.reminderStyleSize, button.reminderStyleLook, button.reminderStyleShape = size, look, shape
end

function R.PaintEntry(button, entry)
    local action = (entry.kind == "spell" or entry.notice == "food") and "spell" or "item"
    button.icon:SetTexture(R.Texture(action, entry.id))
    button.icon:SetDesaturated(entry.restock)
    button.count:SetText("")
end

local OUTLINES = { "", "OUTLINE", "THICKOUTLINE" }
function R.StyleCount(button, config, overview)
    local point = NS.AnchorPoints[config.countPosition or 9] or "BOTTOMRIGHT"
    button.count:ClearAllPoints()
    button.count:SetPoint(point, button, point, config.countX or -2, config.countY or 2)
    S.SetStyledFont(button.count, S.ResolveFont(config.countFont), config.countSize or 12,
        OUTLINES[config.countFontOutline] or "OUTLINE", config.countFontRendering, config.countFontShadow,
        config.countFontShadowOpacity, config.countFontShadowDistance)
    if not overview then button.count:SetTextColor(S.RGB(config.countColor or "ffffff")) end
end

-- Leave an untouched note on its native object so it follows skin changes.
-- A custom effect can still use the object's face and automatic size.
function S.BuffRemindersStyleNote(label, object, config, prefix, critical, detail)
    local key = prefix .. "Font"
    local size, face = config[prefix .. "Size"] or 0, config[key]
    local outline, rendering = config[key .. "Outline"] or 1, config[key .. "Rendering"] or 1
    local shadow, opacity, distance = config[key .. "Shadow"] ~= false,
        config[key .. "ShadowOpacity"] or 100, config[key .. "ShadowDistance"] or 1
    local custom = face and face ~= "" or outline ~= 1 or rendering ~= 1 or not shadow or opacity ~= 100 or distance ~= 1
    if detail then
        -- The link has a fixed-height hit area. Keep its original 12-point
        -- outlined face until a custom ready-check style has been chosen.
        S.SetStyledFont(label, S.ResolveFont(face), 12, custom and OUTLINES[outline] or "OUTLINE",
            rendering, shadow, opacity, distance)
    elseif size > 0 or custom then
        local path, nativeSize = object:GetFont()
        S.SetStyledFont(label, S.ResolveFont(face) or path, size > 0 and size or nativeSize,
            OUTLINES[outline], rendering, shadow, opacity, distance)
        label.customNote = true
    elseif label.customNote then
        label.customNote = nil
        label:SetFontObject(object)
    end
    local color = critical and (config.readyCheckCriticalColor or "ff4d40") or config[prefix .. "Color"]
    if color and color ~= "" then
        label:SetTextColor(S.RGB(color))
    elseif prefix == "readyCheck" then
        label:SetTextColor(1, .82, 0)
    elseif label.noteColor then
        label:SetTextColor(object:GetTextColor())
    end
    if prefix == "notice" then label.noteColor = color and color ~= "" end
end

-- The "Screen anchor" choice (catalog: point). Center and Top keep the
-- numbers older profiles stored; the other seven anchors follow in the
-- Suite's order, as the catalog lists them. The host is placed by this point
-- of itself on the same point of the screen, so every anchor keeps that point
-- of the row's box where it is while the icons fill the box from its top
-- left.
local SCREEN_POINTS = { "CENTER", "TOP", "TOPLEFT", "TOPRIGHT", "LEFT", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }

function R.ScreenPoint(config)
    return SCREEN_POINTS[config.point] or "CENTER"
end

-- The note texts hang on the row's host: the notice lines below it, the ready
-- check note above it. A bottom anchor leaves no room below the row, so every
-- note hangs above it; this is the one rule for both.
local BOTTOM_POINTS = { BOTTOM = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }

-- Whether a note that belongs below the row (below) hangs there.
function R.NoteBelow(config, below)
    return below and not BOTTOM_POINTS[R.ScreenPoint(config)]
end

-- anchor is what the note hangs on: the host, or a note already on that side.
function R.PlaceNote(label, anchor, config, below, gap)
    label:ClearAllPoints()
    if R.NoteBelow(config, below) then
        label:SetPoint("TOP", anchor, "BOTTOM", 0, -gap)
    else
        label:SetPoint("BOTTOM", anchor, "TOP", 0, gap)
    end
end

function R.IconGeometry(config, count)
    local size, spacing, columns = config.size, config.spacing, config.columns
    local displayColumns = math.min(columns, math.max(1, count))
    local rows = math.max(1, math.ceil(count / columns))
    return displayColumns * size + (displayColumns - 1) * spacing,
        rows * size + (rows - 1) * spacing
end

function R.PositionIcon(button, host, shown, config, topOffset)
    local size, spacing, columns = config.size, config.spacing, config.columns
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", host, "TOPLEFT", (shown % columns) * (size + spacing),
        -math.floor(shown / columns) * (size + spacing) - (topOffset or 0))
end

function R.PreviewCount(entry)
    return entry.group and not entry.ally and "2" or entry.kind ~= "spell" and not entry.notice and "5" or ""
end
