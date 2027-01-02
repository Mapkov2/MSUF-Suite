local _, P = ...
local K, S, Tr = P.PreviewCanvas, P.S, P.Tr
local Interaction = P.PreviewInteraction
local VIEW, BANK_VIEW = P.Suite.BagsView, P.Suite.BagsBankView
local GOLD_PERIOD = P.Suite.BagsGoldPeriod
local EMPTY = {}
local BANK_WIDTH, BANK_HEIGHT = 738, 460
local BACKPACK_COLUMNS, BACKPACK_SLOTS = 10, 66
local BACKPACK_SLOT_SIZE, BACKPACK_SPACING = 37, 5
local BACKPACK_TOP, BACKPACK_BOTTOM = 72, 21
local BACKPACK_PITCH, BACKPACK_ROWS = BACKPACK_SLOT_SIZE + BACKPACK_SPACING, math.ceil(BACKPACK_SLOTS / BACKPACK_COLUMNS)
local BACKPACK_WIDTH = BACKPACK_COLUMNS * BACKPACK_PITCH - BACKPACK_SPACING + 15
local BACKPACK_HEIGHT = BACKPACK_ROWS * BACKPACK_PITCH - BACKPACK_SPACING + BACKPACK_TOP + BACKPACK_BOTTOM

local function RefreshGuide(preview)
    if preview.hovered and not preview.hovered:IsVisible() then preview.hovered = nil end
    if preview.clicked and not preview.clicked:IsVisible() then preview.clicked = nil end
    local target = preview.hovered or preview.clicked
    local guide = preview.guide
    if target ~= preview.guideTarget then
        preview.guideTarget = target
        guide:ClearAllPoints()
        if target then guide:SetAllPoints(target) end
        guide:SetShown(target ~= nil)
    end
    if target then Interaction.Outline(guide, true, target == preview.clicked and 2 or 1) end
end

local function SetGuide(preview, field, value)
    preview[field] = value
    RefreshGuide(preview)
end

local function GuideTarget(preview, button, picked)
    button:SetScript("OnEnter", function() SetGuide(preview, "hovered", button) end)
    button:SetScript("OnLeave", function() if preview.hovered == button then SetGuide(preview, "hovered", nil) end end)
    local open = button:GetScript("OnClick")
    button:SetScript("OnClick", function(...)
        if open then open(...) end
        SetGuide(preview, "clicked", button)
        if picked and not P.Combat() then picked() end
    end)
    if preview.zoom then preview.zoom.input:Button(button) end
    return button
end

-- The runtime supplies representative items and its real category/packing
-- model. The menu never scans bags, banks or character inventories.
local function Texture(parent, layer, sublevel)
    return parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
end
local BORDER_SIDES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
    { "TOPRIGHT", "BOTTOMRIGHT" } }

-- The Suite window look on a sample (BagWindow.lua NewWindowStyle): the bag
-- window's, or a single bag's (standalone: 40 px header, no footer or gold).
local function Chrome(window, width, standalone)
    local t = { shell = window, combined = not standalone }
    t[1], t[2], t[3], t[4] = Texture(window, "BACKGROUND", -8), Texture(window, "BACKGROUND", -7),
        Texture(window, "BORDER", -7), Texture(window, "ARTWORK", -7)
    t[1]:SetPoint("TOPLEFT", -3, 3)
    t[1]:SetPoint("BOTTOMRIGHT", 3, -3)
    t[2]:SetAllPoints(window)
    t[3]:SetPoint("TOPLEFT")
    t[3]:SetPoint("TOPRIGHT")
    t[3]:SetHeight(standalone and 40 or 62)
    t[4]:SetPoint("TOPLEFT", t[3], "BOTTOMLEFT")
    t[4]:SetPoint("TOPRIGHT", t[3], "BOTTOMRIGHT")
    t[4]:SetHeight(1)
    for index, sides in ipairs(BORDER_SIDES) do
        local edge = Texture(window, "ARTWORK", -6)
        edge:SetPoint(sides[1])
        edge:SetPoint(sides[2])
        if index < 3 then edge:SetHeight(1) else edge:SetWidth(1) end
        t[5 + index] = edge
    end
    if standalone then return t end
    t[5] = Texture(window, "BORDER", -6)
    t[5]:SetPoint("BOTTOMLEFT")
    t[5]:SetPoint("BOTTOMRIGHT")
    t[5]:SetHeight(32)
    t.goldLabel = K.Text(window, "12,345 |cffffd700g|r", width - 144, -328, 132)
    t.goldLabel:SetJustifyH("RIGHT")
    return t
end

-- The bag window's Windows caption (MSUF_Suite_Bags/BagCaption.lua), drawn
-- only: minimize, maximize and close cells in the top right corner. Maximize
-- stands for the side panel's full screen height. A single bag has the close cell.
local CAPTION_TEXT, CAPTION_MUTED = { .94, .95, .98, 1 }, { .45, .48, .53, 1 }
local CAPTION_KINDS = { "close", "maximize", "minimize" }
local function Caption(content, kinds)
    local cells = {}
    for index, kind in ipairs(kinds or CAPTION_KINDS) do
        local cell = CreateFrame("Frame", nil, content)
        cell:SetSize(30, 24)
        cell:SetPoint("TOPRIGHT", content, "TOPRIGHT", 1 - index * 30, -1)
        S.WindowCaption.Dress(cell, kind, function()
            local color = cell.previewMuted and CAPTION_MUTED or CAPTION_TEXT
            return color[1], color[2], color[3], color[4]
        end)
        cell:EnableMouse(false)
        cells[index] = cell
    end
    return cells
end

local function PaintCaption(preview, c, bank)
    local panel = not bank and S.BagsPreviewIsPanel(c)
    local maximize = preview.caption[2]
    maximize.previewMuted = not (panel or not bank and c.inventoryView == VIEW.BLIZZARD_GRID)
    S.WindowCaption.SetKind(maximize, panel and c.panelFullHeight and "restore" or "maximize")
    for _, cell in ipairs(preview.caption) do cell:SetShown(not bank) end
end

-- slot -> { upgrade, setName, transmogBadge, bindBadge, petFood } regions.
local DETAILS = setmetatable({}, { __mode = "k" })

-- What a click on a slot selects: the part of the detail drawn under the
-- cursor (the item level text selects Item level, the arrow Upgrade arrow),
-- else Item slots. Text counts only where its glyphs are drawn.
local SLOT_PARTS = { { "setName", "setName" }, { "upgrade", "upgradeTrack" }, { "transmogBadge", "transmog" },
    { "bindBadge", "bindBadge" }, { "petFood", "petFood" }, { "keyLevel", "keystone" }, { "keyMap", "keystone" },
    { "count", "itemCount" }, { "level", "itemLevel" }, { "arrow", "upgradeMarker" } }
local function PickSlot(preview, ui, slot)
    local details = DETAILS[slot]
    local function Collect(add)
        for _, entry in ipairs(SLOT_PARTS) do
            add(slot[entry[1]] or details and details[entry[1]], entry)
        end
    end
    local function Open(entry)
        preview.lastSlot, preview.lastField = slot, entry and entry[1]
        ui:Focus(entry and entry[2] or "items")
    end
    if not Interaction.PickDetails(Collect, function(entry) return Interaction.PartLabel("bags", entry[2]) end,
        Open, function(region, entering) SetGuide(preview, "hovered", entering and region or nil) end) then Open() end
end

local function Slot(preview, ui, parent)
    local slot = K.Button(parent or preview.content, 0, 0, 36, 36)
    GuideTarget(preview, slot, function() PickSlot(preview, ui, slot) end)
    P.M.AddTooltip(slot, Tr("Transmog status"), Tr("! = missing appearance. + = missing source."), { hook = true, enabled = function()
        local badge = DETAILS[slot] and DETAILS[slot].transmogBadge
        return badge and badge:IsShown()
    end })
    slot.border = Texture(slot)
    slot.border:SetAllPoints(slot)
    slot.icon = Texture(slot, "ARTWORK")
    slot.icon:SetPoint("TOPLEFT", 1, -1)
    slot.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    slot.icon:SetTexCoord(.08, .92, .08, .92)
    slot.level = K.Text(slot, "", 2, -2, 32)
    slot.level:SetJustifyH("RIGHT")
    slot.count = K.Text(slot, "", 2, -22, 32)
    slot.count:SetJustifyH("RIGHT")
    slot.arrow = Texture(slot, "OVERLAY")
    slot.arrow:SetAtlas("bags-greenarrow", true)
    slot.arrow:SetPoint("TOPLEFT")
    return slot
end

local function BankLook(look, c)
    look.backgroundColor, look.backgroundOpacity = P.Suite.BagsBankColor(c), 100
    look.accentColor, look.font, look.uiShape = c.accentColor, c.font, c.uiShape
    return look
end

-- Details the runtime draws on Suite slots (InventoryDetails.lua:263-294,
-- TransmogStatus.lua:104-126) and on bag buttons (Bags.lua:248-298), shown
-- on fixed sample items while their setting is on, at the runtime anchors.
local SAMPLE_DETAILS = {
    [1] = { upgrade = "6/8", setName = true }, [2] = { upgrade = "2/8", transmog = "!" },
    [3] = { upgrade = "6/8", transmog = "+" }, [10] = { bind = "BoE" }, [11] = { petFood = true },
}
local function DetailText(slot, field, text, point, x, y, font, size, c, color)
    local regions = DETAILS[slot]
    local label = regions and regions[field]
    if not text then return label and label:Hide() end
    if not label then
        label = slot:CreateFontString(nil, "OVERLAY")
        label:SetPoint(point, slot, point, x, y)
        label:SetWidth(36)
        label:SetWordWrap(false)
        regions = regions or {}
        regions[field], DETAILS[slot] = label, regions
    end
    S.BagsStyleText(label, c, font, size, color)
    label:SetText(text)
    label:Show()
    return label
end

local function PaintDetails(slot, item, c, bank, suite)
    local detail = SAMPLE_DETAILS[item.itemID] or EMPTY
    local font = S.ResolveFont(c.font) or S.GlobalFontPath()
    local forever = P.Suite.Client.isForever
    DetailText(slot, "upgrade", suite and not forever and c.showUpgradeTrack and detail.upgrade or nil,
        "TOPLEFT", 0, -13, font, c.upgradeTextSize, c, c.upgradeTextColor)
    DetailText(slot, "setName", suite and c.showEquipmentSetNames and detail.setName and (RAID or Tr("Raid")) or nil,
        "BOTTOM", 0, 1, font, c.equipmentSetNameSize, c, c.equipmentSetNameColor)
    local keystone = suite and not forever and not bank and c.showKeystoneDetails and item.keyLevel
    DetailText(slot, "keyLevel", keystone and tostring(keystone) or nil, "CENTER", 0, 2, font, c.keystoneLevelSize, c, c.keystoneLevelColor)
    DetailText(slot, "keyMap", keystone and item.keyMap or nil, "BOTTOM", 0, 1, font, c.keystoneDungeonSize, c, c.keystoneDungeonColor)
    local mark = suite and c.showTransmogStatus and c.showTransmogBadges and detail.transmog or nil
    local transmog = DetailText(slot, "transmogBadge", mark, "RIGHT", -2, 0, font, 12, c)
    if mark == "!" then transmog:SetTextColor(1, .78, .28) elseif mark == "+" then transmog:SetTextColor(.59, .82, 1) end
    local bind = DetailText(slot, "bindBadge", not forever and not bank and c.showBindBadge and detail.bind or nil,
        "BOTTOMLEFT", 2, 2, font, 10, c)
    if bind then bind:SetTextColor(.55, .85, .98) end
    local food = forever and suite and not P.catalog.bags.rules.showPetFood.hidden and c.showPetFood == true and detail.petFood == true
    local regions = DETAILS[slot]
    local icon = regions and regions.petFood
    if food and not icon then
        icon = Texture(slot, "OVERLAY", 6)
        icon:SetSize(13, 13)
        icon:SetPoint("TOPRIGHT", -1, -1)
        icon:SetAtlas("UI-PetHappiness")
        regions = regions or {}
        regions.petFood, DETAILS[slot] = icon, regions
    end
    if icon then icon:SetShown(food) end
end

-- suite: a Suite slot. Blizzard's own buttons get no upgrade arrow and keep the client's count font (ItemButtonTemplate.xml).
local function PaintItem(slot, item, c, bank, suite)
    slot.icon:SetTexture(item.icon)
    local itemLevel = item.itemLevel
    slot.level:SetText(itemLevel and itemLevel > 0 and tostring(itemLevel) or "")
    slot.count:SetText(item.count > 1 and tostring(item.count) or "")
    slot.level:SetShown(bank and c.showBankItemLevel or not bank and c.showItemLevel)
    slot.arrow:SetShown(suite and c.showUpgradeMarker and item.upgrade == true)
    S.BagsStylePreviewLabel(slot.level, c)
    local r, g, b = C_Item.GetItemQualityColor(item.quality)
    slot.border:SetColorTexture(r, g, b, 1)
    if bank then
        for i = 1, slot.slotEdges and #slot.slotEdges or 0 do slot.slotEdges[i]:Hide() end
        slot.icon:ClearAllPoints()
        slot.icon:SetPoint("TOPLEFT", 1, -1)
        slot.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    else
        S.BagsPaintPreviewSlot(slot, c, item)
    end
    if c.qualityColor then slot.level:SetTextColor(r, g, b) end
    if suite then S.BagsStyleText(slot.count, c, nil, c.itemCountSize, c.itemCountColor)
    else slot.count:SetFontObject(NumberFontNormal) end
    PaintDetails(slot, item, c, bank, suite)
end

local function PaintEmpty(slot, c)
    S.BagsPaintPreviewSlot(slot, c, EMPTY)
    PaintDetails(slot, EMPTY, c, false, false)
    slot.level:Hide()
    slot.count:Hide()
    slot.arrow:Hide()
end

-- A group's title as the runtime writes it (GridView.lua GroupLabel; the side panel adds the count).
local function GroupText(group, c)
    local text = group.translate and Tr(group.label) or group.label
    if group.expansionName then text = string.format(Tr("%s - %s"), text, group.expansionName) end
    if S.BagsPreviewIsPanel(c) then text = string.format(Tr("%s (%d)"), text, #group.rows) end
    return text
end

local function PinnedTooltip(owner)
    local hint = Tr("Drop an item here to add it without moving it.") .. "\n" .. Tr("Right-click to remove pinned items.")
    P.M.AddTooltip(owner, Tr("Pinned items"), hint, { hook = true, enabled = function() return S.Config("bags").showPinnedHint == true end })
end

local function Header(ui, preview, header, part, cell, x, y, width, c)
    if not header then
        -- The group's plate is its click target (Groups and headers, or Pinned items), under the slots.
        local plate = K.Button(preview.content, 0, 0, 1, 1, function()
            ui:Focus(ui.selected == "bank" and "bank" or part or "groups")
        end)
        plate:SetFrameLevel(preview.content:GetFrameLevel())
        GuideTarget(preview, plate)
        if part == "pinned" then PinnedTooltip(plate) end
        plate.fill, plate.edge = Texture(plate), Texture(plate, "BORDER")
        plate.fill:SetAllPoints(plate)
        plate.edge:SetPoint("TOPLEFT")
        plate.edge:SetPoint("TOPRIGHT")
        plate.edge:SetHeight(1)
        header = { plate = plate, label = K.Text(preview.content, "", 0, 0, width) }
    end
    header.label:ClearAllPoints()
    header.label:SetPoint("TOPLEFT", preview.content, "TOPLEFT", x, y - 10)
    header.label:SetWidth(width)
    header.label:SetText(GroupText(cell.group, c))
    S.SetFont(header.label, S.ResolveFont(c.font) or S.GlobalFontPath(), 12, "OUTLINE")
    S.BagsPaintPreviewSection(header.plate, preview.content, x, y, width,
        math.min(cell.height, preview.rows - cell.line) * 40 - 5, c, header.label)
    header.label:Show()
    return header
end

local function Geometry(preview, c, bank, native)
    local g = preview.geometry
    g.nativeBackpack = not bank and c.inventoryView == VIEW.BLIZZARD_GRID
    if bank then
        g.panel, g.sidebar, g.top = false, c.bankView == BANK_VIEW.CATEGORIES and 170 or 12, 40
        g.height = BANK_HEIGHT
        g.rows = math.floor((g.height - 84) / 40)
    elseif g.nativeBackpack then
        g.panel, g.sidebarShown, g.rail = false, false, 0
        g.width, g.height, g.rows = BACKPACK_WIDTH, BACKPACK_HEIGHT, BACKPACK_ROWS
    else
        local width, height = UIParent:GetWidth(), UIParent:GetHeight()
        local scale = S.BagsPreviewScale(c, width, height, 24, false)
        S.BagsPreviewGeometry(g, c, width / scale, height / scale - 12, 24)
    end
    local layout = EMPTY
    preview.listed = false
    if not g.nativeBackpack then
        -- Bank tabs too: their slots show the bank's sample items (no keystone or reagent bag).
        layout = S.BagsPreviewLayout(preview.snapshot, c, bank, not bank and g or nil)
        if native then layout = EMPTY end
    end
    if layout ~= EMPTY then
        local lines = P.BagsPreviewList.Lines(preview, c, bank)
        if not bank then S.BagsFitPreviewRows(g, c, lines) end
    end
    local columns = preview.snapshot.config.inventoryColumns
    local width = native and BANK_WIDTH or bank and preview.snapshot.width or g.width
    preview.rows = g.rows
    preview.content:SetSize(width, g.height)
    local outerWidth, outerHeight = width + (native and 36 or 0), g.height + (native and 28 or 0)
    local maxHeight = preview.maxHeight or (g.panel and 350 or 304)
    -- A separate reagent bag window stands left of the bag window (BagsPreviewReagent.lua).
    local reagentWidth, reagentHeight = P.BagsPreviewReagent.Size(c, bank)
    local scale = math.min(1, math.max(1, preview.width - 24) / (outerWidth + reagentWidth), maxHeight / math.max(outerHeight, reagentHeight))
    if preview.zoom then scale = preview.zoom:Scale(scale) end
    preview.content:SetScale(scale)
    preview.content:ClearAllPoints()
    -- The window, click target and resize grips move together, with room for a separate reagent bag.
    preview.content:SetPoint("TOPLEFT", preview.window, "TOPLEFT")
    preview.window:SetSize(math.ceil(outerWidth * scale), math.ceil(outerHeight * scale))
    preview.window:ClearAllPoints()
    K.Anchor(preview.zoom, preview.window, "TOPLEFT", preview.stage, "TOPLEFT",
        12 + reagentWidth * scale, -8 - math.max(0, reagentHeight - outerHeight) * scale)
    preview.reagentScale = reagentWidth > 0 and scale or nil
    preview.footer:ClearAllPoints()
    preview.footer:SetPoint("TOPLEFT", preview.window, "BOTTOMLEFT", -4, -10)
    return layout, width, columns
end

local function PlaceTool(button, label, texture, atlas, panel, x, y, width)
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", button:GetParent(), "TOPRIGHT", x, y)
    button:SetSize(width, panel and 24 or 22)
    P.SetTranslatedText(button.previewLabel, Tr(label))
    button.previewLabel:SetShown(not panel)
    button.previewLabel:SetWidth(width - 8)
    S.BagsPaintPreviewTool(button, label, texture, atlas, panel)
end

local function PlaceSessionGold(preview, c)
    local g = preview.geometry
    local show = (g.panel or g.nativeBackpack) and c.showSessionGold
    preview.session:SetShown(show)
    preview.sessionJump:SetShown(show)
    if not show then return end
    local label, period = preview.session, c.goldPeriod
    local session, today = Tr("Session %s"):format("+124 |cffffd700g|r"), Tr("Today %s"):format("+370 |cffffd700g|r")
    label:ClearAllPoints()
    label:SetPoint("BOTTOMLEFT", preview.content, "BOTTOMLEFT", 8, g.panel and 50 or 2)
    label:SetSize(g.panel and 96 or 260, g.panel and (period == GOLD_PERIOD.BOTH and 44 or 32) or 18)
    label:SetWordWrap(g.panel)
    label:SetText(period == GOLD_PERIOD.TODAY and today
        or period == GOLD_PERIOD.BOTH and session .. (g.panel and "\n" or "    ") .. today or session)
    S.SetFont(label, S.ResolveFont(c.font) or S.GlobalFontPath(), 11, "OUTLINE")
end

local function PlaceFinance(preview, c, bank, g)
    local button = preview.finance
    local text = not (bank or g.nativeBackpack) and S.BagsPreviewFinanceText(c) or ""
    button:SetShown(text ~= "")
    if text == "" then return end
    button:ClearAllPoints()
    button:SetPoint("BOTTOMLEFT", preview.content, "BOTTOMLEFT", g.panel and (g.rail > 0 and g.rail + 16 or 112) or 12, 44)
    button:SetPoint("BOTTOMRIGHT", preview.content, "BOTTOMRIGHT", -12, 44)
    S.SetFont(button.label, S.ResolveFont(c.font) or S.GlobalFontPath(), 10, "OUTLINE")
    button.label:SetText(text)
end

local function PlaceNativeBackpackControls(preview, width)
    local title, search = preview.title, preview.search
    title:SetWidth(width - 104)
    title:SetJustifyH("CENTER")
    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", preview.content, "TOPLEFT", 62, -37)
    search:SetSize(330, 18)
    preview.searchLabel:SetWidth(314)
    P.SetTranslatedText(preview.searchLabel, Tr("Search"))
    PlaceTool(preview.cleanup, "Clean up bags", nil, "bags-button-autosort-up", true, -9, -34, 24)
end

-- The sidebar rows the runtime lists (InventoryControls.lua:312-331): All
-- items, Pinned items while on, then every group of the sample model with
-- its count (GridView.lua:52-60), 25 px apart, as many as fit.
local function CategoryNames(preview, c, height)
    local names, rows = { Tr("All items") }, math.max(1, math.floor(height / 25))
    local model = preview.snapshot.model
    if c.showPinned and not model.groupsByKey.pinned then names[2] = Tr("Pinned items") end
    for _, group in ipairs(model.groups or EMPTY) do
        if #names >= rows then break end
        if group.key ~= "all" then
            local label = group.translate and Tr(group.label) or group.label
            if group.expansionName then label = string.format(Tr("%s - %s"), label, group.expansionName) end
            names[#names + 1] = string.format(Tr("%s (%d)"), label, #group.rows)
        end
    end
    local label = preview.categoryLabel
    label:SetText(table.concat(names, "\n\n"))
    -- The narrow rail wraps names and counts. Keep only complete entries above the gold summary.
    while preview.geometry.panel and #names > 1 and label:GetStringHeight() + 6 > height do
        names[#names] = nil
        label:SetText(table.concat(names, "\n\n"))
    end
end

local function PlaceControls(preview, c, bank, width, native)
    local g = preview.geometry
    local suite = not bank and c.inventoryView ~= VIEW.BLIZZARD_GRID
    local categories = bank and c.bankView == BANK_VIEW.CATEGORIES or not bank and g.sidebarShown
    preview.title:SetShown(not g.panel)
    preview.title:ClearAllPoints()
    preview.title:SetPoint("TOPLEFT", preview.content, "TOPLEFT", 12, native and -5 or -10)
    preview.title:SetWidth(native and width - 24 or 400)
    preview.title:SetJustifyH(native and "CENTER" or "LEFT")
    preview.categories:SetShown(categories)
    if categories then
        preview.categories:ClearAllPoints()
        preview.categories:SetPoint("TOPLEFT", preview.content, "TOPLEFT", g.panel and 8 or 12, g.panel and -224 or -g.top)
        preview.categories:SetSize(g.panel and 88 or 148, g.panel and g.height - 318 or (bank and 260 or g.height - g.top - g.bottom))
        preview.categoryLabel:SetWidth(g.panel and 80 or 140)
        CategoryNames(preview, c, preview.categories:GetHeight())
    end
    preview.search:ClearAllPoints()
    preview.search:SetShown(bank or not c.hideSearchBar)
    local searchLeft = bank and 240 or (g.panel and g.rail + 20 or 12)
    preview.search:SetPoint("TOPLEFT", preview.content, "TOPLEFT", searchLeft, bank and -7 or (g.panel and -58 or -91))
    preview.search:SetSize(width - searchLeft - 12, 23)
    preview.searchLabel:SetWidth(width - searchLeft - 28)
    P.SetTranslatedText(preview.searchLabel, Tr(native and "Search" or "Search items"))
    for i, button in ipairs(preview.viewButtons) do
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", preview.content, "TOPLEFT", g.panel and 8 or 12 + (i - 1) * 92,
            g.panel and -100 - (i - 1) * 34 or -62)
        button:SetSize(g.panel and 96 or 88, g.panel and 28 or 22)
        button:SetShown(suite and not g.hideTabs)
    end
    preview.equipped:SetShown(suite)
    -- The side panel's tools end 8 left of the caption (BagCaption.lua PANEL_TOOLS).
    PlaceTool(preview.equipped, "Equipped bags", "Interface\\Icons\\INV_Misc_Bag_08", nil,
        g.panel, g.panel and -99 or -12, g.panel and -16 or -62, g.panel and 24 or 116)
    PlaceTool(preview.cleanup, bank and "Manage bank tabs" or "Clean up bags", nil, "bags-button-autosort-up",
        g.panel, g.panel and -131 or (bank and -12 or -156), g.panel and -16 or -328, g.panel and 24 or (bank and 160 or 108))
    PlaceSessionGold(preview, c)
    PlaceFinance(preview, c, bank, g)
    if native then
        preview.search:ClearAllPoints()
        preview.search:SetPoint("TOPRIGHT", preview.content, "TOPRIGHT", -56, -33)
        preview.search:SetWidth(110)
        preview.searchLabel:SetWidth(94)
        PlaceTool(preview.cleanup, "Clean up bags", nil, "bags-button-autosort-up", true, -20, -33, 24)
    elseif g.nativeBackpack then
        PlaceNativeBackpackControls(preview, width)
    elseif not g.panel then
        preview.cleanup:ClearAllPoints()
        preview.cleanup:SetPoint("BOTTOMRIGHT", preview.content, "BOTTOMRIGHT", bank and -12 or -156, 10)
    end
    preview.free:ClearAllPoints()
    preview.free:SetPoint("BOTTOMLEFT", preview.content, "BOTTOMLEFT", g.panel and 8 or 12, g.panel and 12 or 20)
    preview.free:SetSize(g.panel and math.min(220, width - 160) or 220, 0)
    preview.free:SetWordWrap(false)
    preview.chrome.goldLabel:ClearAllPoints()
    preview.chrome.goldLabel:SetPoint("BOTTOMRIGHT", preview.content, "BOTTOMRIGHT",
        g.nativeBackpack and -26 or -12, g.nativeBackpack and 5 or 20)
    preview.chrome.goldLabel:SetShown(not bank)
    preview.goldJump:SetShown(not bank)
end

local function SampleBankButton(preview, frame, text, x, y, width, open)
    local button = GuideTarget(preview, K.Button(frame, x, y, width, 24, open))
    local fill = Texture(button)
    fill:SetAllPoints(button)
    fill:SetColorTexture(.18, .21, .24, .75)
    K.Text(button, text, 4, -4, width - 8):SetJustifyH("CENTER")
end

-- Mainline BankFrame.xml and BankPanelMixin:GenerateItemSlotsForSelectedTab.
-- Use sample items and the native seven rows, paired columns and side tabs.
local function CreateNativeBank(ui, preview)
    local frame = CreateFrame("Frame", nil, preview.content)
    frame:SetAllPoints(preview.content)
    local native = { frame = frame, slots = {}, icons = {} }
    local function Open() ui:Focus("bank") end
    K.Text(frame, "1", 219, -40, 300):SetJustifyH("CENTER")
    for column = 0, 13 do
        for row = 0, 6 do
            local x, y = 26 + column * 45 + math.floor(column / 2) * 11, -63 - row * 47
            local empty = Texture(frame)
            empty:SetAtlas("bags-item-slot64")
            empty:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
            empty:SetSize(37, 37)
            local index = row * 14 + column + 1
            if preview.snapshot.items[index] then
                local slot = Slot(preview, ui, frame)
                slot:ClearAllPoints()
                slot:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
                slot:SetSize(37, 37)
                native.slots[index] = slot
            end
        end
    end
    for index = 1, 6 do
        local tab = GuideTarget(preview, K.Button(frame, BANK_WIDTH + 2, -25 - (index - 1) * 49, 32, 32, Open))
        local icon = Texture(tab, "ARTWORK")
        icon:SetAllPoints(tab)
        local item = preview.snapshot.items[index]
        icon:SetTexture(item and item.icon or 133633)
        native.icons[index] = icon
        if index == 1 then
            local selected = Texture(tab, "OVERLAY")
            selected:SetAllPoints(tab)
            selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
            selected:SetBlendMode("ADD")
        end
    end
    SampleBankButton(preview, frame, BANK or Tr("Bank"), 22, 2 - BANK_HEIGHT, 100, Open)
    SampleBankButton(preview, frame, ACCOUNT_BANK_PANEL_TITLE or "Warband Bank", 126, 2 - BANK_HEIGHT, 100, Open)
    SampleBankButton(preview, frame, Tr("Bank tabs"), BANK_WIDTH - 164, 2 - BANK_HEIGHT, 142, Open)
    SampleBankButton(preview, frame, CHARACTER_BANK_DEPOSIT_BUTTON_LABEL or "Deposit All Reagents", 241, -396, 256, Open)
    K.Text(frame, "12,345 |cffffd700g|r", 534, -436, 180):SetJustifyH("RIGHT")
    return native
end

local function PaintNativeBank(ui, preview, c, native)
    if not native then return preview.nativeBank and preview.nativeBank.frame:Hide() end
    preview.nativeBank = preview.nativeBank or CreateNativeBank(ui, preview)
    preview.nativeBank.frame:Show()
    for index, slot in pairs(preview.nativeBank.slots) do PaintItem(slot, preview.snapshot.items[index], c, true, false) end
end

-- Blizzard's bag frames pack their 37px slots from the bottom right, with
-- 5px gaps: count slots in rows of columns, the first row bottom above the edge.
local function BottomRightSlots(preview, ui, frame, count, columns, bottom)
    local slots = {}
    for index = 1, count do
        local slot = Slot(preview, ui, frame)
        local column, row = (index - 1) % columns, math.floor((index - 1) / columns)
        slot:ClearAllPoints()
        slot:SetSize(BACKPACK_SLOT_SIZE, BACKPACK_SLOT_SIZE)
        slot:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -7 - column * BACKPACK_PITCH, bottom + row * BACKPACK_PITCH)
        slots[index] = slot
    end
    return slots
end

-- Blizzard's combined bag: ten columns. Populate the preview with example items only.
local function CreateNativeBackpack(ui, preview)
    local frame = CreateFrame("Frame", nil, preview.content)
    frame:SetAllPoints(preview.content)
    local slots = BottomRightSlots(preview, ui, frame, BACKPACK_SLOTS, BACKPACK_COLUMNS, BACKPACK_BOTTOM)
    local scaleGrip = GuideTarget(preview, K.Button(frame, 0, 0, 20, 20, function() ui:Focus("window") end))
    scaleGrip:ClearAllPoints()
    scaleGrip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    scaleGrip.icon = Texture(scaleGrip, "ARTWORK")
    scaleGrip.icon:SetAllPoints(scaleGrip)
    scaleGrip.icon:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    local grip = P.S.WindowGrip
    grip.Bind(scaleGrip, { scaleGrip.icon })
    return { frame = frame, slots = slots, scaleGrip = scaleGrip }
end

local function PaintNativeBackpack(ui, preview, c)
    local grid = preview.nativeBackpack
    if not preview.geometry.nativeBackpack then return grid and grid.frame:Hide() end
    grid = grid or CreateNativeBackpack(ui, preview)
    preview.nativeBackpack = grid
    grid.frame:Show()
    local items = preview.snapshot.items
    for index, slot in ipairs(grid.slots) do
        if index <= 3 or index >= 31 then PaintItem(slot, items[(index - 1) % 12 + 1], c, false, false) else PaintEmpty(slot, c) end
    end
end

local function HideHeader(header)
    if not header then return end
    header.label:Hide()
    header.plate:Hide()
end

local function PaintCells(ui, preview, c, bank, layout, columns)
    for _, slot in pairs(preview.slots) do slot:Hide() end
    HideHeader(preview.pinned)
    for _, header in ipairs(preview.groups) do HideHeader(header) end
    -- With the list view on, the sample draws its lines instead (BagsPreviewList.lua).
    P.BagsPreviewList.Paint(ui, preview, c, bank)
    if preview.listed then return end
    local g, headers = preview.geometry, 0
    for _, cell in ipairs(layout) do
        if cell.line < preview.rows then
            local x, y = g.sidebar + cell.column * 40, -g.top - cell.line * 40
            if cell.row then
                local item = cell.row.item
                local slot = preview.slots[item.itemID] or Slot(preview, ui)
                preview.slots[item.itemID] = slot
                slot:ClearAllPoints()
                slot:SetPoint("TOPLEFT", preview.content, "TOPLEFT", x, y)
                PaintItem(slot, item, c, bank, true)
                slot:Show()
            elseif cell.group.key == "pinned" and not bank then
                preview.pinned = Header(ui, preview, preview.pinned, "pinned", cell, x, y, (cell.width or columns) * 40 - 5, c)
            else
                headers = headers + 1
                preview.groups[headers] = Header(ui, preview, preview.groups[headers], nil, cell, x, y, (cell.width or columns) * 40 - 5, c)
            end
        end
    end
end

local function PaintLayout(ui, preview, c, bank, native)
    preview.snapshot = preview.snapshot or S.BagsNewPreview()
    if ui.showcase then
        preview.rows = 10
        P.BagsLooks.Showcase(ui, preview, c, PlaceControls, PaintCells, Header)
    else
        local layout, width, columns = Geometry(preview, c, bank, native)
        PlaceControls(preview, c, bank, width, native)
        PaintCells(ui, preview, c, bank, layout, columns)
    end
    PaintNativeBank(ui, preview, c, native)
    PaintNativeBackpack(ui, preview, c)
    P.BagsPreviewReagent.Paint(ui, preview, c)
end

local function Paint(ui, preview)
    if not K.Runtime("MSUF_Suite_Bags", "BagsNewPreview") then
        P.SetTranslatedText(preview.footer, Tr("Preview is available outside combat."))
        return
    end
    local c = P.PreviewConfig("bags", preview.stage, Paint, ui, preview)
    local readable = S.ReadableValues()
    local changed = K.Changed(preview.settings, c, P.catalog.bags.rules) or preview.currencyDirty or preview.shapes ~= P.Suite.Shape.Revision()
        or preview.fontRevision ~= S.FontRevision or preview.readable ~= readable
    preview.currencyDirty, preview.fontRevision, preview.readable = nil, S.FontRevision, readable
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local border = S.BagsDefaultBorder and S.BagsDefaultBorder(c)
    if not changed and preview.showcase == ui.showcase and preview.tab == ui.selected and preview.defaultBorder == border
        and preview.paintedWidth == preview.width
        and preview.paintedHeight == preview.maxHeight and preview.viewportWidth == width and preview.viewportHeight == height then return end
    preview.defaultBorder, preview.paintedWidth, preview.paintedHeight = border, preview.width, preview.maxHeight
    preview.tab, preview.viewportWidth, preview.viewportHeight, preview.shapes = ui.selected, width, height, P.Suite.Shape.Revision()
    if ui.showcase or preview.showcase then c = P.BagsLooks.SampleConfig(ui, preview, c) end
    local bank = ui.selected == "bank"
    local native = bank and c.bankView == BANK_VIEW.TABS
    preview.chrome.combined = not bank
    S.BagsPaintPreviewWindow(preview.chrome, bank and BankLook(preview.bankLook, c) or c)
    PaintCaption(preview, c, bank)
    preview.chrome[3]:SetHeight(bank and (native and 22 or 40) or (preview.chrome.panel and 50 or 62))
    local title = bank and P.catalog.bags.rules.bankView.choices[c.bankView] or ui.showcase and "Backpack" or "Bags"
    if native then title = BANK or Tr("Bank")
    elseif not bank and c.inventoryView == VIEW.BLIZZARD_GRID then title = COMBINED_BAG_TITLE or Tr(title)
    else title = Tr(title) end
    P.SetTranslatedText(preview.title, title)
    PaintLayout(ui, preview, c, bank, native)
    local showFree = not native and not preview.geometry.nativeBackpack and c.showFreeSlots
    preview.free:SetShown(showFree)
    preview.freeJump:SetShown(showFree)
    local free = (bank or ui.showcase) and Tr("%d free") or Tr("%d free + %d reagent")
    preview.free:SetText(string.format(free, ui.showcase == "full" and 0 or 22, 4))
    preview.footer:SetText("")
    if ui.Painted then ui:Painted() end
end

-- The window sample follows UI scale and screen size changes (its clamps) and currency updates.
local function WatchViewport(ui)
    local events = CreateFrame("Frame", nil, ui.header)
    local function Activate()
        events:RegisterEvent("UI_SCALE_CHANGED")
        events:RegisterEvent("DISPLAY_SIZE_CHANGED")
        if P.Suite.Client.SupportsEvent("CURRENCY_DISPLAY_UPDATE") then
            events:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
        end
        ui.refreshPreview()
    end
    events:SetScript("OnShow", Activate)
    events:SetScript("OnHide", events.UnregisterAllEvents)
    events:SetScript("OnEvent", function(_, event)
        if event == "CURRENCY_DISPLAY_UPDATE" and ui.bagsPreview then ui.bagsPreview.currencyDirty = true end
        ui.refreshPreview()
    end)
    if events:IsVisible() then Activate() end
end

-- The sample window at the pane's top left, under the sample switch.
local function CreatePreview(ui)
    local stage = CreateFrame("Frame", nil, ui.header)
    stage:SetPoint("TOPLEFT", ui.header, "TOPLEFT", 0, -(ui.top or 0))
    stage:SetSize(ui.width, 1)
    local width = math.max(260, ui.width - 24)
    local window = K.Button(stage, 12, -8, width, 304, function() ui:Focus("window") end)
    local content = CreateFrame("Frame", nil, window)
    content:SetPoint("TOPLEFT")
    local footer = K.Text(stage, "", 16, -330, width)
    return { stage = stage, window = window, content = content, footer = footer, width = width,
        settings = {}, slots = {}, groups = {}, bankLook = {}, geometry = {}, details = DETAILS }
end

local function Bank(ui) return ui.selected == "bank" end

local function BuildControls(ui, preview)
    local content = preview.content
    preview.search = GuideTarget(preview, K.Button(content, 12, -91, 596, 23, function() ui:Focus(Bank(ui) and "bank" or "search") end))
    local fill = Texture(preview.search)
    fill:SetAllPoints(preview.search)
    fill:SetColorTexture(0, 0, 0, .25)
    preview.searchLabel = K.Text(preview.search, "Search items", 8, -4, 570)
    preview.viewButtons = {}
    for i, title in ipairs({ "All items", "By bag", "Categories" }) do
        local button = GuideTarget(preview, K.Button(content, 12 + (i - 1) * 92, -62, 88, 22, function() ui:Focus(Bank(ui) and "bank" or "window") end))
        K.Text(button, title, 4, -4, 84)
        preview.viewButtons[i] = button
    end
    local equipped = K.Button(content, 492, -62, 116, 22, function() ui:Focus("buttons") end)
    equipped.previewLabel = K.Text(equipped, "Equipped bags", 4, -4, 112)
    preview.equipped = GuideTarget(preview, equipped)
    preview.categories = GuideTarget(preview, K.Button(content, 12, -122, 148, 180, function() ui:Focus(Bank(ui) and "bank" or "sidebar") end))
    preview.categoryLabel = K.Text(preview.categories, "", 4, -6, 140)
end

-- The window's border edges are the Border part's click targets (4 px bands
-- over the drawn 1 px edges; the selection then outlines the whole window).
local function BuildBorder(ui, preview)
    local content, bands = preview.content, {}
    for index, sides in ipairs(BORDER_SIDES) do
        local band = K.Button(content, 0, 0, 4, 4, function() ui:Focus(ui.selected == "bank" and "bank" or "border") end)
        band:ClearAllPoints()
        band:SetPoint(sides[1])
        band:SetPoint(sides[2])
        if index < 3 then band:SetHeight(4) else band:SetWidth(4) end
        band:SetFrameLevel(content:GetFrameLevel() + 5)
        bands[index] = GuideTarget(preview, band)
    end
    preview.borderBands = bands
end

local function BuildFooter(ui, preview)
    local content = preview.content
    preview.session = K.Text(content, string.format(Tr("Session %s"), "+124 |cffffd700g|r"), 8, 0, 96)
    preview.session:Hide()
    preview.sessionJump = GuideTarget(preview, K.Jump(ui, preview.session, content, "sessionGold"))
    preview.sessionJump:Hide()
    preview.free = K.Text(content, "", 12, -328, 220)
    preview.freeJump = GuideTarget(preview, K.Jump(ui, preview.free, content, "freeSlots"))
    local cleanup = K.Button(content, 396, -328, 160, 22, function() ui:Focus(Bank(ui) and "bank" or "buttons") end)
    preview.cleanup = GuideTarget(preview, cleanup)
    preview.cleanupLabel = K.Text(cleanup, "Clean up bags", 4, -4, 156)
    cleanup.previewLabel = preview.cleanupLabel
    preview.goldJump = GuideTarget(preview, K.Jump(ui, preview.chrome.goldLabel, content, "finance"))
    local finance = GuideTarget(preview, K.Button(content, 12, 0, 1, 16, function() ui:Focus("finance") end))
    finance.label = finance:CreateFontString(nil, "OVERLAY")
    finance.label:SetAllPoints(finance)
    finance.label:SetJustifyH("LEFT")
    finance.label:SetWordWrap(false)
    preview.finance = finance
end

-- Builds the sample into the view (BagsPreviewPane.lua: the pane, the sample
-- switch and the selection). Clicks select the part of what was clicked.
function P.BuildBagsMenuPreview(ui)
    if not ui then return end
    local preview = CreatePreview(ui)
    preview.zoom = ui.zoom
    if ui.zoom then ui:BindCanvas(preview.stage) end
    local window, content = preview.window, preview.content
    local guide = CreateFrame("Frame", nil, content)
    guide:SetFrameLevel(content:GetFrameLevel() + 7)
    guide:EnableMouse(false)
    guide:Hide()
    preview.guide = guide
    GuideTarget(preview, window)
    window:SetScript("OnHide", function()
        preview.hovered, preview.clicked = nil, nil
        RefreshGuide(preview)
    end)
    preview.chrome = Chrome(content, 620)
    preview.caption = Caption(content)
    preview.title = K.Text(content, "Bags", 12, -10, 400)
    BuildControls(ui, preview)
    BuildFooter(ui, preview)
    BuildBorder(ui, preview)
    preview.RefreshGuide = RefreshGuide
    -- What the list and reagent window samples share with this one (BagsPreviewList, BagsPreviewReagent).
    preview.kit = { Chrome = Chrome, Caption = Caption, PaintItem = PaintItem, PaintEmpty = PaintEmpty,
        GroupText = GroupText, PinnedTooltip = PinnedTooltip,
        Guide = function(button) return GuideTarget(preview, button) end,
        Slot = function(parent) return Slot(preview, ui, parent) end,
        BottomRightSlots = function(frame, count, columns, bottom) return BottomRightSlots(preview, ui, frame, count, columns, bottom) end }
    ui.bagsPreview = preview
    K.Watch(ui, function()
        Paint(ui, preview)
        RefreshGuide(preview)
    end)
    WatchViewport(ui)
    return preview
end
