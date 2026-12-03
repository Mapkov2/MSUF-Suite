local _, NS = ...
-- The palette of the Quality of Life cards: the shared looks
-- (NS.QoLVisualStyles, Catalog/QualityOfLife.lua) by a module's look choice,
-- and the card colours drawn from them. One owner for the Quality of Life
-- addon (MSUF_Suite_QualityOfLife/Bootstrap.lua publishes these as
-- S.QoLStyle, S.QoLPalette, S.QoLColor and S.PaintQoLCard) and the minimap
-- options preview, whose expansion shortcuts card
-- (MSUF_Suite_Options/Pages/Minimap/MinimapPreviewExtras.lua) draws in the
-- module's look without the Quality of Life addon.
local Palette = {}
NS.QoLCardPalette = Palette

-- The palette alpha of each module card's fill and frame lines, as each
-- module has always drawn them. Stripes and accent lines are opaque.
local CARD_ALPHA = {
    durabilityAlert = { fill = .92, lines = .9 },
    groupBloodlust = { fill = .92, lines = .95 },
    innervateCue = { fill = .94 },
    combatMovementCue = { fill = .92 },
    combatPetStatus = { fill = .91 },
    loadoutReminder = { fill = .94 },
    mapLandingShortcuts = { fill = .95 },
}

-- Pure palette lookup for Suite-owned QoL surfaces. Semantic warning/status
-- colors remain with their modules.
function Palette.Style(config)
    local looks = NS.QoLVisualStyles
    return looks[config and config.look] or looks[1]
end

-- A shared palette by its index, for modules whose look choices are not
-- numbered like the palettes (a Custom entry before Class Style).
function Palette.ByIndex(index)
    local looks = NS.QoLVisualStyles
    return looks[index] or looks[1]
end

function Palette.Color(region, hex, alpha)
    local r, g, b = NS.RGB(hex)
    region:SetColorTexture(r, g, b, alpha or 1)
end

-- Paints the fill and, where the module's alphas name them, the four frame
-- lines in the module's palette; returns the palette for the rest.
function Palette.Paint(id, config, fill, lines)
    local style, alpha = Palette.Style(config), CARD_ALPHA[id]
    Palette.Color(fill, style.background, alpha.fill)
    if alpha.lines then
        for i = 1, #lines do Palette.Color(lines[i], style.border, alpha.lines) end
    end
    return style
end

-- The expansion shortcuts button (MSUF_Suite_QualityOfLife/MapLandingShortcuts.lua)
-- and its minimap preview card: the fill, the accent stripe and the accent
-- "..." glyph in the module's look.
function Palette.PaintShortcuts(config, fill, stripe, glyph)
    local style = Palette.Paint("mapLandingShortcuts", config, fill)
    Palette.Color(stripe, style.accent)
    glyph:SetTextColor(NS.RGB(style.accent))
end
