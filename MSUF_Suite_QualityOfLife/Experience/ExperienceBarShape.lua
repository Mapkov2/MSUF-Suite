local _, P = ...
local NS, S = P.NS, P.Suite

-- A media or opacity change invalidates the static look even if the preset
-- stayed the same. XP updates only move the fill.
function P.UpdateExperienceBackground(self, c)
    local background = S.ResolveTexture(c.backgroundTexture, "Interface\\Buttons\\WHITE8X8")
    if self.appliedBackground ~= background then
        self.background:SetTexture(background)
        self.appliedBackground, self.appliedLook = background, nil
    end
    local panelPath = NS.HUDBackgroundPath(c.panelTexture)
    if self.panelPath ~= panelPath or self.panelOpacity ~= c.panelOpacity or self.trackOpacity ~= c.trackOpacity then
        self.panelPath, self.panelOpacity, self.trackOpacity = panelPath, c.panelOpacity, c.trackOpacity
        self.appliedLook = nil
    end
end

-- STYLE > Shapes on the experience bar (target "hud"): the bar takes the
-- shape (the fill moves; track, rested part and marker span it), and a shaped
-- outline stands in for the square one: framed, the panel's ring around the
-- clipped panel; otherwise the edges outline the bar, and its rim does. Layout
-- runs this (settings, scale and Edit Mode); XP updates never reach it.
function P.ShapeExperienceBar(self, framed)
    local bar = self.bar
    local material = S.QoLShapeBar("hud", bar, self.fill, self.background, self.rested, self.restedMarker)
    local visual = self.visual or self.host
    local geometry, mask = S.QoLShapePanel("hud", visual, self.panel)
    NS.PaintSurfaceGradient(visual, self.panel, self.config, framed and self.config.panelOpacity / 100 or 0, mask)
    local outline = S.QoLRing(visual, framed and geometry or nil, self.edges, self.config.borderSize)
        or not framed and material and NS.ShapeArt.BarRim(bar) or nil
    local r, g, b = S.RGB(self.borderColor)
    S.QoLSwapLines(self.edges, outline, r, g, b, (self.config.borderSize or 1) > 0 and .86 or 0)
end
