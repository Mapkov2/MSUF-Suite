local _, P = ...
local NS, S = P.NS, P.Suite

-- STYLE > Shapes on the experience bar (target "hud"): the bar takes the
-- shape (the fill moves; track, rested part and marker span it), and a shaped
-- outline stands in for the square one: framed, the panel's ring around the
-- clipped panel; otherwise the edges outline the bar, and its rim does. Layout
-- runs this (settings, scale and Edit Mode); XP updates never reach it.
function P.ShapeExperienceBar(self, framed)
    local bar = self.bar
    local material = S.QoLShapeBar("hud", bar, self.fill, self.background, self.rested, self.restedMarker)
    local visual = self.visual or self.host
    local geometry = S.QoLShapePanel("hud", visual, self.panel)
    local outline = S.QoLRing(visual, framed and geometry or nil, self.edges, self.config.borderSize)
        or not framed and material and NS.ShapeArt.BarRim(bar) or nil
    local r, g, b = S.RGB(self.borderColor)
    S.QoLSwapLines(self.edges, outline, r, g, b, (self.config.borderSize or 1) > 0 and .86 or 0)
end
