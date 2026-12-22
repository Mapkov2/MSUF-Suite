local _, P = ...
-- The Looks tab of the Bags page (Menu/LookPage.lua): the look cards and the "How do you want your items
-- sorted?" tiles. A card writes the look choice and its preset's colors (the catalog look's visualKeys);
-- its picture is a small bag window painted by the Bags preview's own painters (BagsPreview.lua kit) and
-- the runtime's window and slot painters.
-- Cold path only: the pictures paint while the tab shows, after a write.
local K, Tr = P.PreviewCanvas, P.Tr
local ID = "bags"
local Looks = {}
P.BagsLooks = Looks

local KEYS = { "look", "backgroundColor", "backgroundOpacity", "accentColor" }
-- The pictures draw a sixth card "Blizzard": the Suite's MSUF Blizzard setup preset gives the bags Clean Modern
-- (look 5), no look of its own, so MSUF Forever (3) stands there. Names are the look choices' own.
local CARDS = { { key = 2 }, { key = 1 }, { key = 5 }, { key = 6, note = "Your class color" }, { key = 3 } }
-- The small window: header, two rows of six slots, footer (free slots and gold).
local MINI_W, MINI_H, PITCH, COLUMNS, SLOTS, ITEMS, TOP = 266, 150, 40, 6, 12, 10, 30
local STONE = "Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\PreviewBackgrounds\\dark_stone.blp"

function Looks.Keys() return KEYS end

-- What a card writes: the look choice and its preset's colors (nil: no such preset).
function Looks.Values(key)
    local preset = P.catalog[ID].look.presets[key]
    if not preset then return nil end
    local values = { look = key }
    for index = 2, #KEYS do values[KEYS[index]] = preset[KEYS[index]] end
    return values
end

function Looks.Cards()
    local choices, cards = P.catalog[ID].rules.look.choices, {}
    for index, card in ipairs(CARDS) do cards[index] = { key = card.key, name = choices[card.key], note = card.note } end
    return cards
end

------------------------------------------------------------------ card pictures
local function Kit()
    local view = P.BagsAdapter.preview
    local preview = view and view.preview
    if not (preview and preview.kit and K.Runtime("MSUF_Suite_Bags", "BagsNewPreview")) then return nil end
    Looks.snapshot = Looks.snapshot or P.S.BagsNewPreview()
    return preview.kit
end

local function MarkPositions(slot, sample)
    slot.level:ClearAllPoints()
    slot.level:SetJustifyH(sample and "CENTER" or "RIGHT")
    if sample then slot.level:SetPoint("BOTTOM", slot, "BOTTOM", 0, 1)
    else slot.level:SetPoint("TOPLEFT", slot, "TOPLEFT", 2, -2) end
    slot.arrow:ClearAllPoints()
    slot.arrow:SetPoint(sample and "TOPRIGHT" or "TOPLEFT")
end

local function BuildMini(frame, kit)
    -- The stone the preview's samples stand on, so the window's own tone reads against it.
    local stone = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    stone:SetAllPoints(frame)
    stone:SetTexture(STONE)
    stone:SetVertexColor(.65, .65, .65)
    local mini = CreateFrame("Frame", nil, frame)
    mini:SetSize(MINI_W, MINI_H)
    mini:SetPoint("CENTER")
    mini.chrome, mini.stone = kit.Chrome(mini, MINI_W), stone
    -- The look's accent as a line along the top: the runtime's own accent rule (24%) is too faint at card size.
    mini.accent = mini:CreateTexture(nil, "OVERLAY")
    mini.accent:SetPoint("TOPLEFT", mini, "TOPLEFT", 0, 0)
    mini.accent:SetPoint("TOPRIGHT", mini, "TOPRIGHT", 0, 0)
    mini.accent:SetHeight(3)
    mini.chrome.goldLabel:ClearAllPoints()
    mini.chrome.goldLabel:SetPoint("BOTTOMRIGHT", mini, "BOTTOMRIGHT", -10, 10)
    mini.title = K.Text(mini, "Backpack", 10, -6, 160)
    mini.caption = kit.Caption(mini, { "close" })
    mini.free = K.Text(mini, "", 10, -(MINI_H - 22), 120)
    mini.slots = {}
    for index = 1, SLOTS do
        local slot = kit.Slot(mini)
        local column, line = (index - 1) % COLUMNS, math.floor((index - 1) / COLUMNS)
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", mini, "TOPLEFT", 12 + column * PITCH, -(TOP + line * PITCH))
        MarkPositions(slot, true)
        slot:EnableMouse(false)
        mini.slots[index] = slot
    end
    frame.bagsMini = mini
    return mini
end

-- The saved settings with the card's values over them, drawn as a window (never the side panel).
local function CardConfig(values)
    local config = setmetatable({ windowPresentation = P.Suite.BagsPresentation.WINDOW }, { __index = P.S.Config(ID) })
    for key, value in pairs(values or {}) do config[key] = value end
    return config
end

function Looks.Paint(_, frame, values)
    local kit = Kit()
    if not kit then return end
    local mini = frame.bagsMini or BuildMini(frame, kit)
    local c = CardConfig(values)
    mini.chrome.combined = true
    P.S.BagsPaintPreviewWindow(mini.chrome, c)
    mini.chrome[3]:SetHeight(24)
    local r, g, b = P.S.RGB(c.accentColor)
    mini.accent:SetColorTexture(r, g, b, 1)
    local items = Looks.snapshot.items
    for index, slot in ipairs(mini.slots) do
        if index <= ITEMS and items[index] then kit.PaintItem(slot, items[index], c, false, false, true)
        else kit.PaintEmpty(slot, c) end
    end
    mini.free:SetText(Tr("%d free"):format(22))
    local width, height = frame:GetWidth() or 0, frame:GetHeight() or 0
    if width > 0 and height > 0 then mini:SetScale(math.min(width / MINI_W, math.max(1, height - 8) / MINI_H, 1.25)) end
end

------------------------------------------------------------------ sort tiles
-- Small glyphs of the four arrangements: { x, y, width, height } boxes on a 120 x 40 field.
local function Squares(boxes, x, y, columns, rows)
    for line = 0, rows - 1 do
        for column = 0, columns - 1 do boxes[#boxes + 1] = { x + column * 10, y + line * 10, 8, 8 } end
    end
end
local GLYPHS = {
    function(boxes) Squares(boxes, 10, 0, 10, 4) end,
    function(boxes)
        for _, x in ipairs({ 10, 66 }) do
            boxes[#boxes + 1] = { x, 0, 44, 4 }
            Squares(boxes, x, 8, 4, 1)
        end
        boxes[#boxes + 1] = { 10, 22, 44, 4 }
        Squares(boxes, 10, 30, 8, 1)
    end,
    function(boxes) for bag = 0, 3 do Squares(boxes, 12 + bag * 26, 0, 2, 4) end end,
    function(boxes)
        for line = 0, 3 do
            boxes[#boxes + 1] = { 22, line * 10, 8, 8 }
            boxes[#boxes + 1] = { 34, line * 10 + 2, 46, 4 }
            boxes[#boxes + 1] = { 86, line * 10 + 2, 12, 4 }
        end
    end,
}

local function PaintGlyph(item, frame)
    if frame.bagsGlyph then return end
    local boxes, color = {}, P.T.colors.accent
    GLYPHS[item.glyph](boxes)
    local field = CreateFrame("Frame", nil, frame)
    field:SetSize(120, 40)
    field:SetPoint("CENTER")
    for _, box in ipairs(boxes) do
        local texture = field:CreateTexture(nil, "ARTWORK")
        texture:SetColorTexture(color[1], color[2], color[3], .85)
        texture:SetPoint("TOPLEFT", field, "TOPLEFT", box[1], -box[2])
        texture:SetSize(box[3], box[4])
    end
    frame.bagsGlyph = field
end

-- Shortcuts only: the default inventory view plus the list switch. The Sorting home keeps the full view dropdown
-- (Blizzard grid, one bag, Forever's keyring) and its own list switch.
local VIEW = P.Suite.BagsView
local SORT_TILES = {
    { "One big bag", VIEW.ALL, false },
    { "In categories", VIEW.CATEGORIES, false },
    { "Bag by bag", VIEW.BY_BAG, false },
    { "As a list", VIEW.ALL, true },
}

function Looks.SortTiles()
    local items = {}
    for index, tile in ipairs(SORT_TILES) do
        items[index] = { key = "sort" .. index, name = tile[1], values = { inventoryView = tile[2], listView = tile[3] },
            glyph = index }
    end
    return { kind = "tiles", title = "How do you want your items sorted?", columns = 4, height = 84, items = items,
        paint = PaintGlyph }
end

-- The LookPage spec of the tab (LOOKS-SEAM.md).
function Looks.Spec()
    return { id = ID, page = "suite_bags", scope = "Bags", columns = 2, cardHeight = 148,
        title = "Pick a look for your bags", caption = "Colors of the bag and bank window. Your items stay where they are.",
        looks = Looks.Cards(), keys = Looks.Keys, values = Looks.Values, paint = Looks.Paint, rows = { Looks.SortTiles(), P.ShapeRow(ID) } }
end

function Looks.SampleConfig(ui, preview, c)
    if preview.showcase and not ui.showcase then
        for _, slot in pairs(preview.slots) do
            slot:SetAlpha(1)
            MarkPositions(slot, false)
        end
        preview.equipment:Hide()
        for _, header in ipairs(preview.groups) do header.plate:SetAlpha(1) end
        preview.session:SetJustifyH("LEFT")
        preview.cleanup:Show()
    end
    preview.showcase = ui.showcase
    if ui.showcase then
        c = setmetatable({ windowPresentation = P.Suite.BagsPresentation.WINDOW, inventoryView = P.Suite.BagsView.CATEGORIES,
            listView = false, hideSearchBar = false }, { __index = c })
    end
    return c
end

-- Looks and item marks share a fixed example. Reuse the live slot painters and selection targets,
-- independent of the player's window presentation, inventory filters and separate reagent bag.
local EMPTY = {}
local GROUPS = {
    { "Recent items", 9, 4 },
    { "Equipment", 1, 2, 3, 10, 9, 1, 3, 2, 10, 9 },
    { "Consumables", 4, 5, 11, 12 },
    { "Reagents", 6, 7, 8, 6, 7, 8 },
    { "Junk", 12, 5 },
}
local function EquipmentOutline(preview, mode)
    if not preview.equipment then
        local outline = CreateFrame("Frame", nil, preview.content)
        outline:SetPoint("TOPLEFT", preview.content, "TOPLEFT", 10, -137)
        outline:SetSize(400, 40)
        outline:EnableMouse(false)
        P.PreviewInteraction.Outline(outline, true, 1)
        preview.equipment = outline
    end
    preview.equipment:SetShown(mode ~= "looks")
end

function Looks.Showcase(ui, preview, c, place, cells, headerFor)
    local g, mode = preview.geometry, ui.showcase
    local width, height = 420, 392
    g.panel, g.sidebarShown, g.nativeBackpack, g.hideTabs = false, false, false, true
    g.width, g.height, g.sidebar, g.top = width, height, 12, 62
    preview.reagentScale, preview.listed = nil, false
    local scale = math.min(preview.width * (mode == "looks" and .70 or .80) / width, (preview.maxHeight or 304) / height)
    local zoom = preview.zoom
    if zoom then scale = zoom:Scale(scale) end
    preview.content:SetSize(width, height)
    preview.content:SetScale(scale)
    preview.window:SetSize(width * scale, height * scale)
    preview.window:ClearAllPoints()
    P.PreviewCanvas.Anchor(zoom, preview.window, "CENTER", preview.stage, "CENTER", 0, 0)
    place(preview, c, false, width, false)
    preview.chrome[3]:SetHeight(30)
    preview.caption[2]:Hide()
    preview.caption[3]:Hide()
    preview.equipped:Hide()
    preview.cleanup:Hide()
    preview.finance:Hide()
    preview.search:ClearAllPoints()
    preview.search:SetPoint("TOPLEFT", 12, -34)
    if mode == "search" then P.SetTranslatedText(preview.searchLabel, Tr("Combat potion")) end
    preview.session:SetShown(c.showSessionGold)
    preview.sessionJump:SetShown(c.showSessionGold)
    preview.session:ClearAllPoints()
    preview.session:SetPoint("BOTTOM", preview.content, "BOTTOM", 0, 10)
    preview.session:SetSize(150, 16)
    preview.session:SetJustifyH("CENTER")
    preview.session:SetText("|cff75dc98" .. Tr("+124 g since login") .. "|r")
    preview.free:SetWidth(110)
    preview.free:ClearAllPoints()
    preview.free:SetPoint("BOTTOMLEFT", 12, 10)
    preview.chrome.goldLabel:ClearAllPoints()
    preview.chrome.goldLabel:SetPoint("BOTTOMRIGHT", -12, 10)
    cells(ui, preview, c, false, EMPTY, 10)
    EquipmentOutline(preview, mode)
    local items, n = preview.snapshot.items, 0
    for i, group in ipairs(GROUPS) do
        local y = -62 - (i - 1) * 60
        local cell = { group = { label = group[1], translate = true }, height = 1.5, line = 0 }
        local header = headerFor(ui, preview, preview.groups[i], nil, cell, 12, y, 396, c)
        preview.groups[i] = header
        header.plate:SetAlpha(0)
        header.label:ClearAllPoints()
        header.label:SetPoint("TOPLEFT", 12, y)
        for j = 2, #group do
            n = n + 1
            local item = items[group[j]]
            if i == 4 and j == 7 and c.showKeystoneDetails and preview.snapshot.keystoneItem then
                item = preview.snapshot.keystoneItem
            end
            local slot = preview.slots[n] or preview.kit.Slot()
            preview.slots[n] = slot
            MarkPositions(slot, true)
            slot:ClearAllPoints()
            slot:SetPoint("TOPLEFT", 12 + (j - 2) * 40, y - 17)
            preview.kit.PaintItem(slot, item, c, false, false, true)
            local dim = mode == "search" and group[j] ~= 4 and group[j] ~= 5 or mode == "new" and i ~= 1
            slot:SetAlpha(dim and .25 or 1)
            slot:Show()
        end
    end
end
