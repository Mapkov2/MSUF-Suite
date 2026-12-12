local _, P = ...
-- Minimap page preview, the layers: which setting each element answers to
-- and what keeps one off (MinimapElements.Blocker). The preview draws what
-- the settings turn on and hides nothing on its own.
local Suite, S = P.Suite, P.S
local ID = "minimap"
local Data = P.MinimapPreviewData
local Layers = {}
P.MinimapPreviewLayers = Layers

local CONTROLS = {
    map = "visibility", border = "borderSize", shadow = "shadowSize", ornament = "styleTexture",
    glow = "styleGlow", backdrop = "styleBackdrop", text = "infoStatusColors", blizzard = "elementRow",
    zoom = "zoomButtons", compass = "rotate",
}

-- The setting a layer answers to now: its own switch, or the value that is 0.
function Layers.Control(layer, config)
    local key = CONTROLS[layer]
    if layer == "border" and (config.borderSize or 0) > 0 then return "borderAlpha" end
    if layer == "shadow" and config.shadowShown == false then return "shadowShown" end
    if layer == "shadow" and (config.shadowSize or 0) > 0 then return "shadowAlpha" end
    if layer == "ornament" and config.styleTexture ~= Suite.MinimapStyleTexture.NONE then return "styleAlpha" end
    if layer == "glow" and config.styleGlow and config.styleGlowAlpha == 0 then return "styleGlowAlpha" end
    if layer == "backdrop" and config.styleBackdrop and config.styleBackdropAlpha == 0 then return "styleBackdropAlpha" end
    if layer == "specialization" and config.specButton and not config.specShowSpec and not config.specShowLoot then return "specShowSpec" end
    if layer == "compass" and not config.showNorth and config.rotate ~= Suite.MinimapRotate.NORTH_UP then return "showNorth" end
    return key
end

-- The setting that keeps a layer off, or nil. `config` stands in for the profile
-- (the element list asks with the layer's own switch on).
function Layers.Blocked(layer, config)
    local c = config or S.Config(ID)
    local key = Layers.Control(layer, c)
    if not key then return end
    local value = c[key]
    if layer == "difficulty" and value and c.infoDifficulty then return "infoDifficulty" end
    if value == false and layer ~= "text" then return key end
    if layer == "map" and value == Suite.MinimapVisibility.NEVER
        or layer == "zoom" and value == Suite.MinimapZoomButtons.HIDE
        or layer == "compass" and value == Suite.MinimapRotate.NORTH_UP
        or layer == "folio" and not Suite.Client.isForever and value == Suite.MinimapLanding.NEVER
        or layer == "ornament" and key == "styleTexture" and value == Suite.MinimapStyleTexture.NONE then return key end
    if layer == "border" then
        if value == 0 and (c.outerBorderSize or 0) <= 0 then return key end
    elseif value == 0 then
        return key
    end
end

-- The texts and icons name their own switches (the layers' controls).
function Layers.Index()
    for _, spec in ipairs(Data.Texts()) do
        local layer = spec[1] == "Difficulty" and "difficultyText" or spec[3]
        CONTROLS[layer] = "info" .. spec[1]
    end
    for _, spec in ipairs(Data.Icons()) do
        CONTROLS[spec[1] == "drawer" and "addons" or spec[1]] = spec[4] or nil
    end
end

