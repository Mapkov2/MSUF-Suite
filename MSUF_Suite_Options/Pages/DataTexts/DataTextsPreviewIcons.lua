local _, P = ...
-- The icon strips of the DataTexts preview (true preview: the game draws them left of the text of a
-- Broker, Currency, Professions, Specialization, Hearthstone, Crests or Supplies place, tinted with
-- the place's icon color; MSUF_Suite_DataTexts/Sources.lua Sources.Paint). The preview has no live
-- broker or currency data, so each source shows sample icons in the runtime's size, gaps and
-- order. Painted with the place; nothing per frame.
local Icons = {}
P.DataTextsPreviewIcons = Icons
-- MSUF_Suite_DataTexts/Sources.lua: ICON_SIZE, ICON_GAP, ICON_TEXT_GAP.
local SIZE, GAP, TEXT_GAP = 14, 2, 4
local ICON = "Interface\\Icons\\"
local SAMPLES = {
    broker = { ICON .. "INV_Misc_QuestionMark" },
    currency = { ICON .. "INV_Misc_Coin_01" },
    professions = { ICON .. "INV_Hammer_20", ICON .. "INV_Misc_Book_09" },
    specialization = { ICON .. "Spell_Holy_WordFortitude" },
    hearth = { ICON .. "INV_Misc_Rune_01" },
    crests = { ICON .. "Spell_Holy_Renew", ICON .. "Spell_Nature_Lightning" },
    supplies = { ICON .. "INV_Potion_54", ICON .. "INV_Misc_Food_15" },
}
if P.Suite.DataTextSourceAvailable("specLoot") then SAMPLES.specLoot = SAMPLES.specialization end

-- The width the icons add to a place of that source (0 without icons).
function Icons.Width(source)
    local count = SAMPLES[source] and #SAMPLES[source] or 0
    return count > 0 and count * SIZE + (count - 1) * GAP + TEXT_GAP or 0
end

-- Draws the source's icons left of the label (the label was anchored by the place's paint).
function Icons.Paint(button, source, color, padding)
    local list = SAMPLES[source] or {}
    local icons = rawget(button, "sampleIcons")
    if #list == 0 and not icons then return end
    icons = icons or {}
    button.sampleIcons = icons
    local r, g, b = P.RGB(color or "ffffff")
    local previous
    for index, file in ipairs(list) do
        local icon = icons[index] or button:CreateTexture(nil, "ARTWORK")
        icons[index] = icon
        icon:SetSize(SIZE, SIZE)
        icon:SetTexture(file)
        icon:SetVertexColor(r, g, b, 1)
        icon:ClearAllPoints()
        if previous then
            icon:SetPoint("LEFT", previous, "RIGHT", GAP, 0)
        else
            icon:SetPoint("LEFT", button, "LEFT", padding, 0)
        end
        icon:Show()
        previous = icon
    end
    for index = #list + 1, #icons do icons[index]:Hide() end
    if not previous then return end
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", previous, "RIGHT", TEXT_GAP, 0)
    button.label:SetPoint("RIGHT", button, "RIGHT", -padding, 0)
end
