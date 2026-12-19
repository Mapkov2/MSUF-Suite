local _, P = ...
-- A setting that costs performance: its catalog rule's costly field is the question asked before its switch turns
-- on (Controls.lua P.RuleRow: editor, search switch, base pages; imports and presets never ask), and its editor row's
-- "cost" hint (EditorRegistry HINT_KINDS) shows a "Costs performance" tag above the hint's text.
local T, Tr = P.T, P.Tr
local Costly = {}
P.Costly = Costly

-- The switch's setter: on waits for the player's Turn on, the repaint puts the switch back meanwhile; off never asks.
function Costly.Setter(id, rule, Key)
    return function(value)
        if value == true and P.Get(id, Key()) ~= true then
            P.Confirm("costly:" .. id .. "." .. Key(), Tr(rule.costly), function() P.Set(id, Key(), true) end,
                Tr("Turn on"), Tr("Cancel"))
            return P.Refresh()
        end
        P.Set(id, Key(), value == true)
    end
end

-- The tag at y of an editor row, where its hint's text starts: dark text on the warning color. Returns the y below it.
local INK = { 0.07, 0.05, 0.01, 1 }
function Costly.Tag(row, y)
    local text = T.Font(row.frame, "GameFontHighlightSmall", "", INK)
    P.SetTranslatedText(text, Tr("Costs performance"))
    text:SetPoint("TOPLEFT", row.frame, "TOPLEFT", T.indent + 6, y - 2)
    local fill, c = row.frame:CreateTexture(nil, "ARTWORK"), T.colors.warning or T.colors.accent
    fill:SetColorTexture(c[1], c[2], c[3], 1)
    fill:SetPoint("TOPLEFT", text, "TOPLEFT", -6, 2)
    fill:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", 6, -2)
    row.costTag = text
    return y - math.ceil(text:GetStringHeight() or 12) - 6
end
