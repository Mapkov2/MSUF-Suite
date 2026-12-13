local _, P = ...
-- The list view in the Bags sample (owner rule: every active element is
-- visible in the preview). With "Show bag items as a sortable list" on (the
-- bank's own switch on the bank sample), the sample draws its lines as
-- MSUF_Suite_Bags/InventoryRendering.lua PaintList and BankInventory.lua
-- RenderList do: the band of column titles (the sorted one with its arrow and
-- a strong accent rule), then per line a group title or a row: the item
-- button at the row's left edge and the columns beside it. The runtime hands
-- the lines, the column fit and the cell texts (MSUF_Suite_Bags/Preview.lua
-- S.BagsPreviewList, S.BagsPreviewListText, ListView.lua's row constants);
-- nothing here sorts, measures columns or reads an item. A click selects a
-- part: the band or a row List view, a group title Groups and headers, the
-- item button its slot's part (BagsPreview.lua SlotPart); on the bank sample
-- everything selects Bank, as there. Built on first use; painted with the
-- sample (nothing runs per frame).
local K, Tr = P.PreviewCanvas, P.Tr
local List = {}
P.BagsPreviewList = List
local CELL, BAND_HEIGHT, ARROW_WIDTH = 40, 18, 12

local function Part(ui, part) return ui.selected == "bank" and "bank" or part end

local function Font(parent)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetWordWrap(false)
    return text
end

-- The lines the window fits its rows to (InventoryRendering.lua ListLines:
-- the list's lines and its band); the grid's otherwise. Keeps the list.
function List.Lines(preview, c, bank)
    local snapshot = preview.snapshot
    local on = bank and c.bankListView or not bank and c.listView
    if on ~= true then return snapshot.model.lineCount end
    preview.listed = P.S.BagsPreviewList(snapshot, snapshot.config.inventoryColumns * CELL - 4, bank)
    return preview.listed.count + 1
end

local function New(ui, preview)
    local content = preview.content
    local band = preview.kit.Guide(K.Button(content, 0, 0, 1, BAND_HEIGHT, function() ui:Focus(Part(ui, "list")) end))
    band:SetFrameLevel(content:GetFrameLevel() + 1)
    return { band = band, headers = {}, rows = {}, titles = {} }
end

local function Header(band, arrow)
    local header = CreateFrame("Frame", nil, band)
    header:SetHeight(BAND_HEIGHT)
    header:EnableMouse(false)
    header.text = Font(header)
    header.text:SetPoint("TOPLEFT")
    header.text:SetPoint("BOTTOMRIGHT", -ARROW_WIDTH, 0)
    header.arrow = header:CreateTexture(nil, "ARTWORK")
    header.arrow:SetSize(9, 8)
    header.arrow:SetPoint("RIGHT")
    header.arrow:SetTexture(arrow)
    header.rule = header:CreateTexture(nil, "BORDER")
    header.rule:SetPoint("BOTTOMLEFT")
    header.rule:SetPoint("BOTTOMRIGHT")
    header.rule:SetHeight(1)
    return header
end

-- ListView.lua Band and PaintHeader: titles at the fit's x, short labels below 64 px.
local function Band(view, list, x, y, width, c, font)
    local band = view.band
    band:ClearAllPoints()
    band:SetPoint("TOPLEFT", band:GetParent(), "TOPLEFT", x, y)
    band:SetWidth(width)
    band:Show()
    local r, g, b = P.S.RGB(c.accentColor)
    for index, entry in ipairs(list.fit) do
        local header = view.headers[index] or Header(band, list.arrow)
        view.headers[index] = header
        local column = entry.column
        local sorted = list.sort.key == column.key
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", band, "TOPLEFT", entry.x, 0)
        header:SetWidth(entry.width)
        header.text:SetJustifyH(list.left[column.key] and "LEFT" or "RIGHT")
        P.S.SetFont(header.text, font, 11, "OUTLINE")
        header.text:SetText(Tr(entry.width < 64 and column.short or column.label))
        header.arrow:SetShown(sorted)
        if list.sort.desc then header.arrow:SetTexCoord(0, .5625, 0, 1) else header.arrow:SetTexCoord(0, .5625, 1, 0) end
        header.rule:SetColorTexture(r, g, b, sorted and .8 or .2)
        header:Show()
    end
    for index = #list.fit + 1, #view.headers do view.headers[index]:Hide() end
end

local function NewRow(ui, preview, index, height)
    local row = preview.kit.Guide(K.Button(preview.content, 0, 0, 1, height, function() ui:Focus(Part(ui, "list")) end))
    -- Under the item buttons (they keep their own level, as on the grid's group plates).
    row:SetFrameLevel(preview.content:GetFrameLevel())
    row.shade = row:CreateTexture(nil, "BACKGROUND")
    row.shade:SetAllPoints(row)
    row.shade:SetColorTexture(1, 1, 1, index % 2 == 0 and .035 or .015)
    row.cells = {}
    return row
end

-- ListView.lua PaintRow and PaintCells, beside the item button (InventoryRendering.lua PaintSlot).
local function PaintRow(ui, preview, index, list, data, x, y, width, c, bank, font)
    local view = preview.listView
    local row = view.rows[index] or NewRow(ui, preview, index, list.rowHeight)
    view.rows[index] = row
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", preview.content, "TOPLEFT", x, y + 1)
    row:SetWidth(width)
    for column, entry in ipairs(list.fit) do
        local cell = row.cells[column] or Font(row)
        row.cells[column] = cell
        local key = entry.column.key
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", row, "LEFT", entry.x, 0)
        cell:SetWidth(entry.width)
        cell:SetJustifyH(list.left[key] and "LEFT" or "RIGHT")
        P.S.SetFont(cell, font, 12, "OUTLINE")
        cell:SetText(P.S.BagsPreviewListText(key, data))
        local r, g, b = .9, .9, .9
        if key == "name" then r, g, b = C_Item.GetItemQualityColor(data.item.quality) end
        cell:SetTextColor(r, g, b)
        cell:Show()
    end
    for column = #list.fit + 1, #row.cells do row.cells[column]:Hide() end
    row:Show()
    local item = data.item
    local slot = preview.slots[item.itemID] or preview.kit.Slot()
    preview.slots[item.itemID] = slot
    slot:ClearAllPoints()
    slot:SetPoint("TOPLEFT", preview.content, "TOPLEFT", x, y)
    preview.kit.PaintItem(slot, item, c, bank, false, true)
    slot:Show()
end

-- GridView.lua PaintHeader on a list line: the group's title, no plate.
local function PaintTitle(ui, preview, title, part, group, x, y, width, c, font)
    if not title then
        title = preview.kit.Guide(K.Button(preview.content, 0, 0, 1, BAND_HEIGHT, function()
            ui:Focus(Part(ui, part or "groups"))
        end))
        title:SetFrameLevel(preview.content:GetFrameLevel() + 1)
        if part == "pinned" and preview.kit.PinnedTooltip then preview.kit.PinnedTooltip(title) end
        title.label = Font(title)
        title.label:SetAllPoints(title)
        title.label:SetJustifyH("LEFT")
    end
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", preview.content, "TOPLEFT", x, y)
    title:SetWidth(width)
    P.S.SetFont(title.label, font, 12, "OUTLINE")
    title.label:SetText(preview.kit.GroupText(group, c))
    title:Show()
    return title
end

local function HideFrom(frames, first)
    for index = first, #frames do frames[index]:Hide() end
end

-- After BagsPreview.lua Geometry (List.Lines kept preview.listed) and the grid's hiding.
function List.Paint(ui, preview, c, bank)
    local list, view = preview.listed, preview.listView
    if not list then
        if view then
            view.band:Hide()
            if view.pinnedTitle then view.pinnedTitle:Hide() end
            HideFrom(view.rows, 1)
            HideFrom(view.titles, 1)
        end
        return
    end
    view = view or New(ui, preview)
    preview.listView = view
    if view.pinnedTitle then view.pinnedTitle:Hide() end
    local g = preview.geometry
    local x, top, width = g.sidebar, -g.top, preview.snapshot.config.inventoryColumns * CELL - 4
    local font = P.S.ResolveFont(c.font) or P.S.GlobalFontPath()
    Band(view, list, x, top - 11, width, c, font)
    local rows, titles = 0, 0
    for line = 1, math.min(list.count, math.max(1, preview.rows - 1)) do
        local entry, y = list.entries[line], top - line * CELL
        if entry.row then
            rows = rows + 1
            PaintRow(ui, preview, rows, list, entry.row, x, y, width, c, bank, font)
        elseif entry.group.key == "pinned" and not bank then
            view.pinnedTitle = PaintTitle(ui, preview, view.pinnedTitle, "pinned", entry.group, x, y - 10, width, c, font)
        else
            titles = titles + 1
            view.titles[titles] = PaintTitle(ui, preview, view.titles[titles], "groups", entry.group, x,
                y - (bank and 9 or 10), width, c, font)
        end
    end
    HideFrom(view.rows, rows + 1)
    HideFrom(view.titles, titles + 1)
end
