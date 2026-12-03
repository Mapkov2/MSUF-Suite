local _, NS = ...
-- The cast-target warning outline of enemy nameplate castbars: while a cast
-- targets you, the castbar's edge turns warning red (the Suite style of
-- castTargetHighlightStyle; Blizzard's style keeps the native indicator art).
-- One definition for the runtime (MSUF_Suite_Nameplates/CastOutline.lua and
-- CastSettings.lua read the same values) and the options preview, so both
-- draw the same edge.
--   Warning.Enabled(config)       the Suite warning outline is on
--   Warning.COLOR                 { outlineR, outlineG, outlineB, outlineA }
--   Warning.Width(style, scale)   the edge width: the castbar outline's, else
--                                 one pixel at that effective scale
--   Warning.Paint(visual, cast, style, targeted, scale)  paints a border made by
--                                 NameplateStyle.CreateBorder; untargeted keeps
--                                 the castbar's own outline (or none)
local Style = NS.NameplateStyle
local Warning = {}
NS.NameplateCastWarning = Warning
Warning.COLOR = { outlineR = 1, outlineG = .22, outlineB = .13, outlineA = 1 }

function Warning.Enabled(config)
    return config ~= nil and config.look ~= 2 and config.castTargetHighlightStyle == 1
        and (config.enemyCastDisplay ~= 2 or config.enemyCastTargetHighlight == true) or false
end

function Warning.Width(style, scale)
    local width = style and style.outlineSize or 0
    if width > 0 then return width end
    if scale and scale > 0 then
        return PixelUtil.GetNearestPixelSize(1, scale, 1)
    end
    return 1
end

function Warning.Paint(visual, cast, style, targeted, scale)
    if targeted then
        Style.PaintCastOutline(visual, cast, Warning.Width(style, scale), Warning.COLOR)
    else
        Style.PaintCastOutline(visual, cast, style and style.outlineSize or 0, style or Warning.COLOR)
    end
end
