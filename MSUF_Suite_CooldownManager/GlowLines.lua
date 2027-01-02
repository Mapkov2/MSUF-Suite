local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- CDM bindings for the shared native Pixel and Autocast bands.
local K, Engine = C.Const, NS.GlowEngine
local GlowLines = { Level = Engine.Level, Paint = Engine.PaintLines }
C.GlowLines = GlowLines
local EMPTY = C.EMPTY
local GOLD = K.GLOW_GOLD

function GlowLines.New(parent, own, level)
    return Engine.NewLines(parent, level, own and S or nil)
end

-- A cooldown icon's glow (Effects.lua's PaintPlain): its bar's lines (a
-- stand-in icon: the defaults) in the glow's color, the alert's gold
-- without one. The plain look's memo is dropped, so a plain style paints
-- again after this one.
function GlowLines.PaintIcon(glow, icon, spec, r, g, b, w, h)
    local set = glow.lines
    if not set then
        set = GlowLines.New(glow, true, glow:GetFrameLevel())
        glow.lines = set
    end
    glow.pStyle = nil
    if glow.flipOn then
        glow.flipOn = false
        glow.flip:Hide()
    end
    if glow.edgesOn then
        glow.edgesOn = false
        for i = 1, 4 do glow.edges[i]:Hide() end
    end
    local entry = icon.entry
    local view = entry and C.views[entry.slot] or EMPTY
    GlowLines.Paint(set, spec, view, r or GOLD[1], g or GOLD[2], b or GOLD[3], w, h, K.Px())
    if not glow.linesOn then
        glow.linesOn = true
        set.frame:Show()
    end
end

-- Whether a running icon glow's lines differ from its bar's now (Effects.lua's Restyle).
function GlowLines.Changed(glow, view)
    local set = glow.lines
    local count, thick, speed = Engine.LineSettings(view)
    return set.count ~= count or set.thick ~= thick or set.speed ~= speed
end

-- A plain style or a shape's rings take the icon's glow: its lines stop and hide.
function GlowLines.Off(glow)
    local set = glow.lines
    glow.linesOn = false
    set:Stop()
    set.frame:Hide()
end

-- An aura button's glow (AuraGlows.lua's PaintGlow, while the button takes
-- writes): its bar's line settings (cached by AuraGlows.Reshape)
-- at the button's size (lk).
function GlowLines.PaintAura(g, spec, r, gg, b, lk)
    g.flip:Hide()
    g.ring:Hide()
    local set = g.lines
    GlowLines.Paint(set, spec, g, r or GOLD[1], gg or GOLD[2], b or GOLD[3], lk.w, lk.h, lk.px)
    set.frame:Show()
end
