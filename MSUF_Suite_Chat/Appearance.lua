local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.Chat
local NATIVE_FADE = { { "GetTimeVisible", "SetTimeVisible" }, { "GetFadeDuration", "SetFadeDuration" } }

------------------------------------------------------------------ shapes
-- The chat draws its Shapes family (STYLE > Shapes, the Chat page's Shape row): the window box takes the Skin's
-- window shape, tabs, the input line and buttons its control shape; nil is square, today's paint. Apply paths read
-- them (C.PanelShape, C.ControlShape in Shared.lua); every painter keeps the geometry it drew and makes no client
-- call for the same one again.

-- A shaped control's 1 px outline over `fill` in place of its straight `edges` (it keeps the ring), shown while
-- it has a geometry and `shown`.
function C.ShapeOutline(edges, fill, geometry, shown, r, g, b, alpha, paintOnly)
    local ring = edges.ring
    if geometry and not ring then
        ring = C.Fill(fill:GetParent(), "BORDER")
        ring:SetAllPoints(fill)
        edges.ring = ring
    end
    if not ring then return end
    C.ShapeFill(ring, geometry, true)
    shown = geometry ~= nil and shown == true
    if shown then C.Color(ring, r, g, b, alpha) end
    if not paintOnly then ring:SetShown(shown) end
end

-- The window's box inside its four edges (the panel, its fade and the header rule) in the window shape: one mask
-- over the box and a shaped outline as its border. The Skin round panel (its own shape), a border texture or an
-- inner border keep it square. Returns the geometry drawn; nil: the caller draws the straight edges.
function C.ShapeWindow(self, visual, frame, top)
    local c = self.config
    local geometry = not C.RoundPanel(c) and not c.insetBorder and (c.borderTexture or "") == ""
        and C.PanelShape(nil, c) or nil
    local box = visual.shapeBox
    if geometry and not box then
        box = S.CreateFrame("Frame", nil, frame)
        visual.shapeBox = box
    end
    if not box then return nil end
    if box.padding ~= c.padding or box.top ~= top then
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", frame, "TOPLEFT", -c.padding, top)
        box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", c.padding, -c.padding)
        box.padding, box.top = c.padding, top
    end
    box:Show()
    local mask = NS.Skin.MaskOwnedWindow(box, visual.shapeMask, geometry, visual.panel, visual.headerRule,
        visual.gradientLeft, visual.gradientRight)
    visual.shapeMask = mask
    geometry = mask and mask.active and geometry or nil
    local width = geometry and c.borderAlpha > 0 and c.borderSize or 0
    if visual.outlineShape ~= geometry or visual.outlineWidth ~= width or visual.outlineColor ~= c.borderColor
        or visual.outlineAlpha ~= c.borderAlpha then
        visual.outlineShape, visual.outlineWidth, visual.outlineColor, visual.outlineAlpha =
            geometry, width, c.borderColor, c.borderAlpha
        local r, g, b = S.RGB(c.borderColor)
        visual.outline = NS.Skin.PaintRoundedWindowOutline(box, visual.outline, width, r, g, b, c.borderAlpha / 100,
            nil, nil, true, true, geometry)
    end
    visual.shapeGeometry = geometry
    return geometry
end

-- The dock strip over the tab row is the top of the box: its own mask, from the strip down to the panel's bottom,
-- gives it the same shape (holder keeps the mask; owner: the strip's frame).
function C.ShapeStrip(holder, owner, strip, panel, geometry)
    local box = holder.stripBox
    if geometry and not box then
        box = S.CreateFrame("Frame", nil, owner)
        box:SetPoint("TOPLEFT", strip, "TOPLEFT")
        box:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT")
        holder.stripBox = box
    end
    if box then holder.stripMask = NS.Skin.MaskOwnedWindow(box, holder.stripMask, geometry, strip) end
end

-- The chosen border texture on four painted edges, in their colour. It sits on the vertices, where it would multiply
-- the next plain colour, so the first paint without a texture takes it off.
function C.TextureEdges(edges, key, hex, alpha)
    if key and key ~= "" then
        local path = S.ResolveTexture(key) or key
        local r, g, b = S.RGB(hex)
        for i = 1, 4 do
            edges[i]:SetTexture(path)
            edges[i]:SetVertexColor(r, g, b, alpha / 100)
        end
        edges.textured = true
    elseif edges.textured then
        for i = 1, 4 do edges[i]:SetVertexColor(1, 1, 1, 1) end
        edges.textured = nil
    end
end

-- A tab's own background and edges (Individual tab backgrounds), in the control shape while one is set.
function C.PaintTabFill(visual, c, selected)
    local panels = c.tabIndividualPanels and c.tabPanel and c.panelAlpha > 0
    local textured = c.borderTexture and c.borderTexture ~= ""
    local geometry = panels and not textured and C.ControlShape(c.tabHeight or 24, c) or nil
    C.ShapeFill(visual.tabFill, geometry)
    local fill = selected and (c.tabActiveBackground or c.panelColor) or (c.tabInactiveBackground or c.panelColor)
    C.Tint(visual.tabFill, fill, selected and (c.tabActiveAlpha or c.panelAlpha) or (c.tabInactiveAlpha or c.panelAlpha))
    visual.tabFill:SetShown(panels == true)
    local border = selected and (c.tabActiveBorder or c.borderColor) or (c.tabInactiveBorder or c.borderColor)
    local size = panels and (c.tabBorderSize or 0) or 0
    for i, edge in ipairs(visual.tabEdges) do
        C.ApplyEdge(edge, visual.tabFill, i, geometry and 0 or size, 0, 0, border, c.borderAlpha)
    end
    if textured or visual.tabEdges.textured then C.TextureEdges(visual.tabEdges, c.borderTexture, border, c.borderAlpha) end
    local r, g, b = S.RGB(border)
    C.ShapeOutline(visual.tabEdges, visual.tabFill, geometry, size > 0 and c.borderAlpha > 0, r, g, b, c.borderAlpha / 100)
end

-- IM chat leaves the native box shown at reduced alpha after typing. Only
-- toggle our textures here, never the editor, its anchors or its mouse input.
function C.ShowInputArt(visual, c, active)
    local shown = active and c.inputPanel and c.inputAlpha > 0
    if visual.inputVisible == shown then return end
    -- Reset both shapes during layout, then touch only the active outline on focus changes.
    local repaint = visual.inputVisible == nil
    visual.inputVisible = shown
    local border = c.borderSize > 0 and c.borderAlpha > 0
    local straight, rounded = border and not visual.inputShaped, border and visual.inputShaped
    local edges = visual.inputEdges
    visual.input:SetShown(shown)
    if repaint or straight then
        for i = 1, 4 do edges[i]:SetShown(shown and straight) end
    end
    if edges.ring and (repaint or rounded) then edges.ring:SetShown(shown and rounded) end
end

-- The input line's background and edges, in its own shape (inputShape) or the chat's control shape.
function C.PaintInput(visual, input, c, active)
    local shown = c.inputPanel and c.inputAlpha > 0
    local bordered = shown and c.borderSize > 0
    local geometry = shown and C.ControlShape(c.inputHeight > 0 and c.inputHeight or input:GetHeight(), c, c.inputShape)
        or nil
    local alpha = math.min(60, c.borderAlpha)
    C.ShapeFill(visual.input, geometry)
    C.Tint(visual.input, c.inputColor, c.inputAlpha)
    -- Prepare the art even when idle. Only ShowInputArt changes visibility.
    visual.inputShaped, visual.inputVisible = geometry ~= nil, nil
    for i = 1, 4 do
        local edge = visual.inputEdges[i]
        C.ApplyEdge(edge, visual.input, i, math.max(1, c.borderSize), 0, 0, c.borderColor, alpha, true)
    end
    local r, g, b = S.RGB(c.borderColor)
    C.ShapeOutline(visual.inputEdges, visual.input, geometry, bordered, r, g, b, alpha / 100, true)
    C.ShowInputArt(visual, c, active ~= false)
end

-- Own only textures; native text, clipping and message heights stay native.
function C.PaintGradient(visual, panel, config)
    if config.panelGradient and config.panelAlpha > 0 then
        if not visual.gradientLeft then
            visual.gradientLeft = C.Fill(visual.frame, "BACKGROUND")
            visual.gradientRight = C.Fill(visual.frame, "BACKGROUND")
        end
        C.PlaceGradient(visual, panel, config.minimalChrome)
        local r, g, b = S.RGB(config.panelColor)
        local edge, center = CreateColor(r, g, b, 0), CreateColor(r, g, b, config.panelAlpha / 100)
        visual.gradientLeft:SetGradient("HORIZONTAL", config.minimalChrome and center or edge, center)
        visual.gradientRight:SetGradient("HORIZONTAL", center, edge)
        visual.gradientLeft:Show()
        visual.gradientRight:Show()
        panel:Hide()
    else
        C.HideGradient(visual)
    end
end

function C.HideGradient(visual)
    if visual.gradientLeft then
        visual.gradientLeft:Hide()
        visual.gradientRight:Hide()
    end
end

-- ScrollingMessageFrameSecureMixin exposes these setters as elevation
-- barriers (upstream/live and upstream/forever ScrollingMessageFrame.lua).
-- Never set native Lua fields or replace their methods. Keep restoration
-- separate from geometry ownership: focus can change during combat.
--
-- Comfort.lua and the style controller share one record per frame. Keeping
-- messages visible wins while both hold. The last owner to let go restores
-- the native value. An external change becomes the new native value.
local fading = S.chatFading or setmetatable({}, { __mode = "k" })
S.chatFading = fading

-- Sets key's hold on the frame's fading (nil lets go) and writes the value
-- the holders leave.
local function HoldFading(frame, key, value)
    local record = fading[frame]
    if not record then
        if value == nil then return end
        record = {}
        fading[frame] = record
    end
    record[key] = value
    local current = frame:GetFading()
    if not S.Public(current) then return end
    if current ~= record.applied then record.native = current end
    local wanted = record.native
    if record.keep then
        wanted = false
    elseif record.fade ~= nil then
        wanted = record.fade
    else
        fading[frame] = nil
    end
    if wanted ~= current then frame:SetFading(wanted) end
    record.applied = wanted
end
S.HoldChatFading = HoldFading

local function OwnFade(visual, index, value)
    local pair = NATIVE_FADE[index]
    local current = visual.frame[pair[1]](visual.frame)
    if not S.Public(current) then return end
    if visual.nativeFadeBefore[index] == nil or current ~= visual.nativeFadeApplied[index] then
        visual.nativeFadeBefore[index] = current
    end
    visual.frame[pair[2]](visual.frame, value)
    visual.nativeFadeApplied[index] = value
end

function C.ReleaseMessageFade(visual)
    if visual.wholeWindowFade then
        visual.wholeWindowFade = nil
        HoldFading(visual.frame, "fade", nil)
    end
    if not visual.nativeFadeBefore then return end
    HoldFading(visual.frame, "fade", nil)
    for index, pair in ipairs(NATIVE_FADE) do
        local before = visual.nativeFadeBefore[index]
        if before ~= nil then
            local current = visual.frame[pair[1]](visual.frame)
            if S.Public(current) and current == visual.nativeFadeApplied[index] then
                visual.frame[pair[2]](visual.frame, before)
            end
        end
    end
    visual.nativeFadeBefore, visual.nativeFadeApplied = nil, nil
end

function C.MessageSpacing(config, fallback)
    local spacing = config.messageSpacing
    if spacing and spacing > 0 then return spacing end
    return fallback
end

function C.ApplyMessageFade(visual, config)
    -- Blizzard_CombatLog owns its own continuously rebuilt message display.
    local lines = config.messageFading or config.compactChat
    local whole = not lines and visual.frame ~= ChatFrame2
        and (config.idleSeconds or 0) > 0 and (config.idleFadeIn or 0) > 0
    if visual.wholeWindowFade and not whole then C.ReleaseMessageFade(visual) end
    if whole then
        -- Keep scrollback intact under the window animation. Explicit per-line fading wins.
        if visual.nativeFadeBefore then C.ReleaseMessageFade(visual) end
        visual.wholeWindowFade = true
        HoldFading(visual.frame, "fade", false)
        return
    end
    if not lines or visual.frame == ChatFrame2 then
        C.ReleaseMessageFade(visual)
        return
    end
    visual.nativeFadeBefore = visual.nativeFadeBefore or {}
    visual.nativeFadeApplied = visual.nativeFadeApplied or {}
    C.MessageFadeFocus(visual)
    -- Compact mode keeps the full history. Positions owns the visible height.
    OwnFade(visual, 1, config.messageFading and config.messageTimeVisible or 10)
    OwnFade(visual, 2, config.messageFading and config.messageFadeDuration or 1)
end

function C.MessageFadeFocus(visual, focused)
    if not visual.nativeFadeBefore then return end
    HoldFading(visual.frame, "fade", not C.ChatInUse(visual, focused))
end
