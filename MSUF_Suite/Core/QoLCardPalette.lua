local _, NS = ...
-- The palette of the Quality of Life cards: the shared looks
-- (NS.QoLVisualStyles, Catalog/QualityOfLife.lua) by a module's look choice,
-- and the card colours drawn from them. One owner for the Quality of Life
-- addon (MSUF_Suite_QualityOfLife/Bootstrap.lua publishes these as
-- S.QoLStyle, S.QoLPalette, S.QoLColor and S.PaintQoLCard).
local Palette = {}
NS.QoLCardPalette = Palette

-- The palette alpha of each module card's fill and frame lines, as each
-- module has always drawn them. Stripes and accent lines are opaque.
local CARD_ALPHA = {
    groupBloodlust = { fill = .92, lines = .95 },
    innervateCue = { fill = .94 },
    combatMovementCue = { fill = .92 },
    combatPetStatus = { fill = .91 },
    loadoutReminder = { fill = .94 },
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

-- Reused by the live window, feed, manual rolls and their preview rows.
-- Only epic, legendary and artifact items receive a quality-tinted accent.
function Palette.LootAccent(row, host, enabled, quality, r, g, b)
    local S = NS.Suite
    if not enabled or not S.Finite(quality) or quality < 4 or quality > 6 then
        if row.glowRed then
            row.lootAccent:Hide()
            row.glowRed = nil
        end
        return
    end
    if row.glowRed == r and row.glowGreen == g and row.glowBlue == b then return end
    row.glowRed, row.glowGreen, row.glowBlue = r, g, b
    if not row.lootAccent then
        local light = S.CreateTexture(host, nil, "BORDER")
        light:SetPoint("TOPLEFT", host, "TOPLEFT", 1, -1)
        light:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -1, 1)
        light:SetTexture("Interface\\AddOns\\MSUF_Suite\\Media\\WayfarerGleam.tga")
        light:SetTexCoord(.5, 1, 0, 1)
        row.lootAccent = light
    end
    row.lootAccent:SetVertexColor(r, g, b, .48)
    row.lootAccent:Show()
end

function Palette.Color(region, hex, alpha)
    local r, g, b = NS.RGB(hex)
    region:SetColorTexture(r, g, b, alpha or 1)
end

-- Return the same border opacity for the shaped outline as for the four lines.
function Palette.Paint(id, config, fill, lines)
    local style = Palette.Style(config)
    local background, border
    if id == "durabilityAlert" then
        background = config.textOnly and 0 or config.backgroundOpacity / 100
        border = config.textOnly and 0 or config.borderOpacity / 100
    else
        local alpha = CARD_ALPHA[id]
        background, border = alpha.fill, alpha.lines
    end
    Palette.Color(fill, style.background, background)
    if border then
        for i = 1, #lines do Palette.Color(lines[i], style.border, border) end
    end
    return style, border
end
