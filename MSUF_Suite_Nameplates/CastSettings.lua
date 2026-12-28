local _, private = ...
local Style = private.NS.NameplateStyle
local Settings = {}
private.CastSettings = Settings

-- The castbar style of one plate type: config is its settings view.
function Settings.Read(config)
    local current = Style.SharedCastbar(config.look)
    local target = config.look ~= 2 and config.castTargetHighlightStyle == 1
        and (config.enemyCastDisplay ~= 2 or config.enemyCastTargetHighlight)
    local important, onYou
    if (config.enemyCastImportantMarker or 1) > 1 or (config.enemyCastOnYouMarker or 1) > 1 then
        important, onYou = private.NS.NameplateCastWarning.MarkerStyles(config)
    end
    if not current and not target and not important and not onYou then return end
    local style = {}
    for key, value in pairs(current or {}) do style[key] = value end
    style.targetHighlight = target == true or nil
    if important then
        style.importantMarker, style.importantColor = important, config.enemyCastImportantMarkerColor
        style.importantSize, style.importantPosition = config.enemyCastImportantMarkerSize, config.enemyCastImportantMarkerPosition
    end
    if onYou then
        style.onYouMarker, style.onYouColor = onYou, config.enemyCastOnYouMarkerColor
        style.onYouSize, style.onYouPosition = config.enemyCastOnYouMarkerSize, config.enemyCastOnYouMarkerPosition
    end
    if style.slanted then
        local _, direction = Style.SlantedSettings(config)
        style.slantedDirection = direction
    elseif current then
        local material = Style.RoundedCastMaterial() or Style.FollowedMaterial(config)
        if material then style.slanted, style.slantedDirection = true, material end
    end
    return style
end
