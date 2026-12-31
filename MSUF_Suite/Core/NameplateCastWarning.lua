local _, NS = ...
-- The cast-target warning outline of enemy nameplate castbars: while a cast
-- targets you, the castbar's edge turns warning red (the Suite style of
-- castTargetHighlightStyle; Blizzard's style keeps the native indicator art).
-- One definition for the runtime (MSUF_Suite_Nameplates/CastOutline.lua and
-- CastSettings.lua read the same values) and the options preview, so both
-- draw the same edge.
--   Warning.Enabled(config)       Suite outline enabled, native target signal enabled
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

-- The first choice inherits Core. Only an explicit Off also removes the
-- one-pixel warning that normally survives a zero global outline.
function Warning.BorderWidth(choice)
    if choice and choice > 1 then return choice - 2 end
end

function Warning.SharedColor()
    local style = Style.SharedCastbar()
    if style then return style.outlineR, style.outlineG, style.outlineB end
    return 0, 0, 0
end

-- HostBridge supplies a fresh style per plate type. Resolve it once for
-- both the live skin and the preview, before any cast events arrive.
function Warning.ApplyBorder(style, config)
    local width = Warning.BorderWidth(config.castOutlineSize)
    local color = config.castOutlineColor
    if width then
        style.outlineSize = width
        style.outlineOff = width == 0 or nil
    end
    if color and color ~= "" then
        style.outlineR, style.outlineG, style.outlineB = NS.RGB(color)
        style.outlineA = 1
    end
end

local function TargetEnabled(config)
    return config ~= nil and config.look ~= 2 and (config.enemyCastDisplay ~= 2 or config.enemyCastTargetHighlight == true)
end

function Warning.Enabled(config)
    local highlight = TargetEnabled(config)
    return highlight and config.castTargetHighlightStyle == 1, highlight
end

function Warning.Width(style, scale)
    if style and style.outlineOff then return 0 end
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

local MEDIA = "Interface\\AddOns\\MSUF_Suite\\Media\\Nameplates\\"
local ICONS = { [2] = "Focus.tga", [3] = "Chevron.tga", [4] = "ChevronDouble.tga" }
-- Only the native castbar knows which casts qualify. Respect its two display switches.
function Warning.MarkerStyles(config)
    if config.look == 2 then return end
    local custom = config.enemyCastDisplay == 2
    local important, onYou = config.enemyCastImportantMarker, config.enemyCastOnYouMarker
    if not ICONS[important] or custom and not config.enemyCastImportant then important = nil end
    if not ICONS[onYou] or not TargetEnabled(config) then onYou = nil end
    return important, onYou
end

-- Shared geometry for the inspector and live warning textures. Never touch the native indicators.
function Warning.PlaceMarker(icon, cast, shape, color, size, position, firstPosition, firstSize)
    if not icon then icon = cast:CreateTexture(nil, "OVERLAY", nil, 6) end
    icon:SetTexture(MEDIA .. ICONS[shape])
    icon:SetVertexColor(NS.RGB(color))
    local offset = firstPosition == position and firstSize + 2 or nil
    Style.Decor.PlaceMarker(icon, cast, position == 2 and "CAST_RIGHT" or position, size, offset, shape == 2)
    return icon
end
