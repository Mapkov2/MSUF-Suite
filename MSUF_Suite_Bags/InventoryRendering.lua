local _, P = ...
local S, M = P.Suite, P.BagsModule
local Grid, Model, FreeSlots = P.GridView, P.InventoryModel, P.FreeSlots
local VIEW, POOR = P.NS.BagsView, Enum.ItemQuality.Poor
local QUEST_CLASS, QUEST_BIND = Enum.ItemClass.Questitem, Enum.ItemBind.Quest
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local CELL, TOP, FOOTER, COMBAT_TOP = 40, 122, 50, 66
local InventoryView
local Presentation = P.BagPresentation
local MeasureViewport = Presentation.Measure
local Rendering = {}
P.InventoryRendering = Rendering

local function PlaceSlot(button, x, y, row)
    local slot = InventoryView.slotState[button]
    if not slot then
        slot = {}
        InventoryView.slotState[button] = slot
    end
    if InventoryView.positionsDirty or slot.x ~= x or slot.y ~= y then
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", InventoryView.frame, "TOPLEFT", x, y)
        slot.x, slot.y = x, y
    end
    slot.row, InventoryView.visibleButtons[button] = row, true
    if not button:IsShown() then button:Show() end
end

-- The physical stack's count and lock tint for Blizzard's own grid. Its
-- UpdateItems would set both, but taints the slots' clicks from addon code.
function Rendering.RestoreSlot(button)
    local info = C_Container.GetContainerItemInfo(button:GetBagID(), button:GetID())
    if not S.Public(info) then return end
    local count = info and S.Finite(info.stackCount) and info.stackCount or 0
    button.Count:SetText(count > 1 and tostring(GetFormattedItemQuantity(count, button.maxDisplayCount)) or "")
    button.Count:SetShown(count > 1)
    SetItemButtonDesaturated(button, info ~= nil and S.Public(info.isLocked) and info.isLocked == true)
end

-- Count belongs to the native slot. Only take over the color or shadow
-- when requested, and hand the original tuples back on changing layout.
local function StyleCount(text, saved, path, size)
    if P.NS.IsCombatLocked() then S.Queue("bags") return end
    S.SetFont(text, path, size, M.stackFlags or "OUTLINE")
    local c, context = M.config, M.context
    if c.itemCountColor and c.itemCountColor ~= "ffffff" then
        context:Tuple(text, "GetTextColor", "SetTextColor", M.countR, M.countG, M.countB, 1)
        saved.colored = true
    elseif saved.colored then
        context:RestoreTuple(text, "SetTextColor")
        saved.colored = nil
    end
    if c.fontShadow and c.fontRendering ~= P.NS.FontRendering.SLUG then
        local d = c.fontShadowDistance or 1
        context:Tuple(text, "GetShadowColor", "SetShadowColor", 0, 0, 0, (c.fontShadowOpacity or 100) / 100)
        context:Tuple(text, "GetShadowOffset", "SetShadowOffset", d, -d)
        saved.shaded = true
    elseif saved.shaded then
        context:RestoreTuple(text, "SetShadowColor")
        context:RestoreTuple(text, "SetShadowOffset")
        saved.shaded = nil
    end
    saved.path, saved.size = path, size
    saved.context = (saved.colored or saved.shaded) and context or nil
end

-- Blizzard's SetItemButtonCount hides counts of one and shows "*" above its
-- maximum; a merged total must be shown even where the shown stack holds one.
-- path: the bag font, read once per render (Grid.FontPath).
local function SetCount(button, count, path)
    local text = button.Count
    if not text then return end
    local saved = InventoryView.nativeCountFonts[text]
    if not saved then
        saved = { text:GetFont() }
        InventoryView.nativeCountFonts[text] = saved
    end
    local size = InventoryView.countSize
    if saved.path ~= path or saved.size ~= size then
        StyleCount(text, saved, path, size)
    end
    if count > 1 then
        text:SetText(tostring(GetFormattedItemQuantity(count, button.maxDisplayCount)))
        text:Show()
    else
        text:Hide()
    end
end

local function InactiveQuest(item)
    return item.quest == false and (item.classID == QUEST_CLASS or item.bindType == QUEST_BIND)
end
Rendering.InactiveQuest = InactiveQuest

local itemAction
local function PaintSlot(item, x, y, row, count, font)
    local button = item.button
    PlaceSlot(button, x, y, row)
    SetCount(button, count, font)
    local config = M.config
    local gray = item.locked or config.desaturateJunk and item.quality == POOR
        or config.desaturateInactiveQuestItems and InactiveQuest(item)
    SetItemButtonDesaturated(button, gray or false)
    P.InventoryDetails.Paint(button, item, font)
    if itemAction then itemAction(item) end
end

local function PaintCell(cell, top, sidebar, columns, font)
    local row, group = cell.row, cell.group
    local y = -TOP - (cell.line - top) * CELL
    if row then
        PaintSlot(row.item, sidebar + cell.column * CELL, y, row, row.count, font)
    else
        InventoryView.labelCount = InventoryView.labelCount + 1
        local toggle = M.config.inventoryView == VIEW.CATEGORIES and P.InventoryControls.ToggleGroup or nil
        local label = Grid.PaintHeader(InventoryView.labels, InventoryView.labelCount, InventoryView.chrome, InventoryView.frame,
            sidebar + cell.column * CELL, y - 10, (cell.width or columns) * CELL - 5, group, toggle, P.NS.Client.isForever)
        local plate = P.BagAppearance.Section(label, InventoryView.frame)
        P.BagAppearance.PaintSection(plate, InventoryView.frame, sidebar + cell.column * CELL, y,
            (cell.width or columns) * CELL - 4, math.min(cell.height, InventoryView.visibleRows - cell.line + top) * CELL - 5, nil, label)
    end
end

------------------------------------------------------------------ geometry
-- Space from the window's bottom edge to the top of the screen, in the
-- window's own units. The window grows upward from Blizzard's anchor
-- (CONTAINER_OFFSET_Y above the screen bottom) or from its custom position.
local function Available()
    local frame = InventoryView.frame
    local bottom, top = frame:GetBottom(), UIParent:GetTop()
    local scale, parentScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if S.Finite(bottom) and S.Finite(top) and S.Finite(scale) and S.Finite(parentScale) and scale > 0 then
        return top * parentScale / scale - bottom, UIParent:GetWidth() * parentScale / scale, top * parentScale / scale
    end
    local height = UIParent:GetHeight() / frame:GetScale()
    return height - CONTAINER_OFFSET_Y / frame:GetScale(), UIParent:GetWidth() / frame:GetScale(), height
end

-- A window held by its top edge (BagWindow.lua PinBagResizeCorner) grows down
-- to the bottom of the screen. The side panel always has the whole height.
local function Room(c, available)
    local corner = M.resizeCorner
    local top = corner and corner.top and not Presentation.IsPanel(c) and InventoryView.frame:GetTop()
    return S.Finite(top) and top or available
end

-- Whether the settings put the window at another place since its size was last
-- measured: it still has its old size there, so none of its corners counts.
local function PlaceChanged(g, c)
    if g.measureProfile == P.NS.DB and g.measureMoved == c.windowMoved and g.measureX == c.windowX
        and g.measureY == c.windowY and g.measureScale == c.windowScale
        and g.measurePresentation == c.windowPresentation then return false end
    g.measureProfile, g.measureMoved = P.NS.DB, c.windowMoved
    g.measureX, g.measureY, g.measureScale = c.windowX, c.windowY, c.windowScale
    return true
end

-- Height of Blizzard's money row above the window bottom, tracked currency
-- rows included.
local function MoneyTop()
    return Presentation.MoneyTop(InventoryView.frame)
end

-- Blizzard scaled its bags for its own window size: lay them out again for
-- the Suite size (Bags.lua reapplies the Suite scale and position after it).
local function SetWindowSize(width, height)
    local frame = InventoryView.frame
    if frame:GetWidth() == width and frame:GetHeight() == height then return end
    frame:SetSize(width, height)
    M:RefreshWindowLayout()
end

local function ClearVisible()
    for button in pairs(InventoryView.visibleButtons) do InventoryView.visibleButtons[button] = nil end
    Grid.HideHeaders(InventoryView.labels)
    InventoryView.labelCount = 0
end

local function HideUnplaced()
    for i = 1, #InventoryView.index.items do
        local button = InventoryView.index.items[i].button
        if not InventoryView.visibleButtons[button] and button:IsShown() then button:Hide() end
    end
    InventoryView.positionsDirty = false
end

-- Whether a recorded inventory (OfflineInventory.lua) is shown. Partial
-- loads of this file (contracts) run without that file.
local function Recorded()
    local offline = P.BagOffline
    return offline ~= nil and offline.Active()
end

local function PaintFree()
    local counts = InventoryView.freeSlots
    if M.config.showFreeSlots and counts.regular and not Recorded() then
        FreeSlots.Paint(InventoryView.free, counts)
    else
        InventoryView.free:Hide()
    end
end

------------------------------------------------------------------ list
-- The list presentation (ListView.lua): the listView setting, and always for
-- a recorded inventory (OfflineInventory.lua). A live row places Blizzard's
-- own item button at its left edge exactly as a grid cell does (PaintSlot);
-- an offline row shows Suite text and icon only.
local List = P.BagList

function Rendering.Listed(c)
    return Recorded() or List ~= nil and (c or M.config).listView == true
end

local function ListSorted(key)
    if not P.BagLayout.CanRender() or not List.SetSort("bags", key) then return end
    InventoryView.scroll = 0
    InventoryView.MoveScroll(0)
end

local function ListBack()
    P.BagOffline.Leave()
end

local function ViewList()
    local list = InventoryView.list
    if not list then
        list = List.New()
        list.onSort, list.onBack = ListSorted, ListBack
        InventoryView.list = list
    end
    List.Attach(list, InventoryView.chrome)
    return list
end

-- Lines of the list: the band, then its entries.
local function ListLines(c)
    local _, count = List.Layout(ViewList(), InventoryView.model, List.SortSpec("bags"), c)
    return count + 1
end

-- The tools that act on the live bags rest while a recorded inventory shows.
local function LiveTools(enabled)
    if InventoryView.liveTools == enabled then return end
    InventoryView.liveTools = enabled
    for _, key in ipairs({ "equipped", "cleanup" }) do
        local button = InventoryView[key]
        if button then button:SetEnabled(enabled) end
    end
end

local function PaintListHeader(entry, c, x, y, width)
    InventoryView.labelCount = InventoryView.labelCount + 1
    local toggle = c.inventoryView == VIEW.CATEGORIES and P.InventoryControls.ToggleGroup or nil
    Grid.PaintHeader(InventoryView.labels, InventoryView.labelCount, InventoryView.chrome, InventoryView.frame,
        x, y - 10, width, entry.group, toggle, P.NS.Client.isForever)
end

local function PaintList(c, columns, visibleRows, sidebar, font)
    local view, list, spec = InventoryView, ViewList(), List.SortSpec("bags")
    local entries, count = List.Layout(list, view.model, spec, c)
    local rows = max(1, visibleRows - 1)
    view.visibleRows = rows
    view.scroll, view.maxScroll = List.Clamp(count, view.scroll, rows)
    local width = columns * CELL - 4
    local offline = Recorded()
    LiveTools(not offline)
    List.FontChanged(list, font)
    List.Band(list, sidebar, -TOP, width, c, spec, offline and P.BagOffline.Status() or nil)
    local note = offline and P.BagOffline.Note() or nil
    local slot = 0
    for i = view.scroll + 1, min(count, view.scroll + rows) do
        local entry, y = entries[i], -TOP - (i - view.scroll) * CELL
        if entry.row then
            slot = slot + 1
            if not offline then PaintSlot(entry.row.item, sidebar, y, entry.row, entry.row.count, font) end
            List.PaintRow(list, slot, sidebar, y, width, entry.row, note)
        else
            PaintListHeader(entry, c, sidebar, y, width)
        end
    end
    List.HideRows(list, slot + 1)
    Grid.PositionText(view.position, view.scroll, rows, count)
end

local function PaintGrid(layout, g, columns, visibleRows, sidebar, font)
    if not layout or columns ~= g.columns then layout = Model.Layout(InventoryView.model, columns, g.compact) end
    InventoryView.visibleRows, InventoryView.maxScroll = visibleRows, max(0, InventoryView.model.lineCount - visibleRows)
    InventoryView.scroll = min(InventoryView.scroll, InventoryView.maxScroll)
    if InventoryView.list then List.Hide(InventoryView.list) end
    LiveTools(true)
    local scroll = InventoryView.scroll
    local last = scroll + visibleRows
    for i = 1, #layout do
        local cell = layout[i]
        local line = cell.line
        if line >= scroll and line < last then
            PaintCell(cell, scroll, sidebar, columns, font)
        end
    end
    Grid.PositionText(InventoryView.position, InventoryView.scroll, visibleRows, InventoryView.model.lineCount)
end

local function MeasureWithNextHint(g, c, width, available, money, lines, drawer)
    Presentation.Measure(g, c, width, available, money, lines, drawer)
    local limitedRows = not g.fullHeight and (not c.autoSizeWindow or g.capacity < c.inventoryRows)
    P.BagMotion.UpdateNextHint(InventoryView.next, c, limitedRows, g.columns < c.inventoryColumns)
end

function Rendering.AllowNextHint(allowed)
    MeasureViewport = allowed and MeasureWithNextHint or Presentation.Measure
end

local function Measure(c, listed)
    local g = InventoryView.geometry
    local available, width, screenHeight = Available()
    if Presentation.IsPanel(c) then
        available = screenHeight - 12
        local companion = Presentation.CompanionWidth(c)
        if companion > 0 then width = width - companion - 8 end
    elseif c.windowMoved and not M.resizeCorner then
        -- Measuring against the fitted bottom would lose another row on each open.
        available = screenHeight - math.max(0, c.windowY)
    end
    local money, drawer = MoneyTop(), P.EquippedBags.frame:IsShown()
    local resizing = P.BagResize.active
    if not resizing and InventoryView.measureConfig == c and g.measureWidth == width and g.measureHeight == available
        and g.measureMoney == money and g.measureDrawer == drawer
        and g.measureColumns == c.inventoryColumns and g.measureRows == c.inventoryRows and g.measureMode == c.inventoryView
        and g.measurePresentation == c.windowPresentation and g.measureFullHeight == c.panelFullHeight
        and g.measureCollapsed == c.collapseCategorySidebar and g.measureCompact == c.compactGroups then
        g.rows, g.height = g.baseRows, g.baseHeight
    else
        local room = available
        if c.keepResizeCorner then
            -- As while the bag opens: take the new size at once, from the saved place.
            if PlaceChanged(g, c) then InventoryView.layout = "native" end
            room = Room(c, available)
        end
        MeasureViewport(g, c, width, room, money, nil, drawer)
        InventoryView.measureConfig = not resizing and c or nil
        g.measureWidth, g.measureHeight, g.measureMoney, g.measureDrawer = width, available, money, drawer
        g.measureColumns, g.measureRows, g.measureMode = c.inventoryColumns, c.inventoryRows, c.inventoryView
        g.measurePresentation, g.measureFullHeight = c.windowPresentation, c.panelFullHeight
        g.measureCollapsed, g.measureCompact = c.collapseCategorySidebar, c.compactGroups
        g.baseRows, g.baseHeight = g.rows, g.height
    end
    local layout = not listed and Model.Layout(InventoryView.model, g.columns, g.compact) or nil
    Presentation.FitRows(g, c, listed and ListLines(c) or InventoryView.model.lineCount)
    if resizing then g.width, g.height = P.BagResize.width, P.BagResize.height end
    P.BagWindowMotion.Target(g.width, g.height)
    return layout
end

local function PaintInventoryHints(c, view)
    local annotated = c.showRecentGains and view.model.recentAnnotated
    if annotated then
        for _, row in ipairs(annotated) do
            local button = row.item.button
            local slot = button and view.slotState[button]
            if slot and slot.row == row and view.visibleButtons[button] and button.Count then
                button.Count:SetText(row.recentCountText)
                button.Count:Show()
            end
        end
    end
    local Details = P.InventoryDetails
    if view.reagentHints then Details.HideReagentOrigins() end
    view.reagentHints = c.markReagentBagOrigin and view.context.hasReagent
    if view.reagentHints then
        for button in pairs(view.visibleButtons) do
            local row = view.slotState[button].row
            if row then Details.PaintReagentOrigin(button, row) end
        end
    end
end

function Rendering.Suite(visualPass)
    InventoryView = P.InventoryView
    -- Scroll, resize and motion can run between a native button rebind and ReadContainer.
    -- Only the queued layout has the new owner-to-slot mapping.
    if not InventoryView.index.ordered then return end
    P.InventoryIndex.SyncLocks(InventoryView.index)
    local c = P.BagResize.active and P.BagResize.config or M.config
    if M.combatScale then
        M.combatScale = nil
        M:RefreshWindowLayout()
    end
    local listed = Rendering.Listed(c)
    local g, layout = InventoryView.geometry, nil
    if not visualPass then layout = Measure(c, listed) end
    TOP = g.top
    local columns, visibleRows = P.BagWindowMotion.Viewport(g)
    local sidebar = g.sidebar
    itemAction = (M.config.bagTools or M.itemToolsActive) and P.ItemActions.Begin(InventoryView)
    ClearVisible()
    local font = Grid.FontPath()
    InventoryView.countSize = M.config.itemCountSize + (M.readableValues and 2 or 0)
    if listed then
        PaintList(c, columns, visibleRows, sidebar, font)
    else
        PaintGrid(layout, g, columns, visibleRows, sidebar, font)
    end
    if c.showRecentGains or c.markReagentBagOrigin or InventoryView.reagentHints then PaintInventoryHints(c, InventoryView) end
    HideUnplaced()
    local leftCombat = InventoryView.layout == "combat"
    InventoryView.layout = "suite"
    if leftCombat then
        local caption = P.BagCaption.states[InventoryView.frame]
        if caption then P.BagCaption.Sync(caption) end
    end
    InventoryView.ShowChrome(true)
    InventoryView.sidebar:SetShown(g.sidebarShown)
    InventoryView.previous:SetEnabled(InventoryView.scroll > 0)
    InventoryView.next:SetEnabled(InventoryView.scroll < InventoryView.maxScroll)
    PaintFree()
    for view, button in pairs(InventoryView.tabs) do
        if button:IsShown() == g.hideTabs then button:SetShown(not g.hideTabs) end
        P.BagAppearance.Button(button, view == c.inventoryView)
    end
    P.InventoryControls.Layout(g, columns, listed)
    P.BagHover.Refresh()
end

-- Protected fallback: every slot in physical order without pages, groups, merged or hidden
-- stacks, and without the Suite controls; the currency and Gold history
-- line keeps a row below the slots. Laid out at PLAYER_REGEN_DISABLED, the
-- last moment before combat lockdown, so nothing is out of reach while the
-- layout cannot change.
function Rendering.Combat()
    itemAction = nil
    if M.itemToolsActive then P.ItemActions.Clear(true) end
    P.BagHover.Clear()
    InventoryView = P.InventoryView
    if InventoryView.reagentHints then P.InventoryDetails.HideReagentOrigins() end
    local items = InventoryView.index.items
    local total = #items
    local line = P.BagFinance.HasLine() and P.BagFinance.LINE or 0
    InventoryView.combatLine = line > 0
    local companion = Presentation.CompanionWidth(M.config)
    local g = Presentation.Combat(InventoryView.combatGeometry, M.config, total,
        UIParent:GetWidth(), UIParent:GetHeight(), MoneyTop(), line, InventoryView.frame:GetScale(),
        companion, companion > 0 and ContainerFrame6:GetHeight() or 0)
    local columns = g.columns
    InventoryView.layout, M.combatScale = "combat", g.scale
    M:RefreshWindowLayout()
    ClearVisible()
    local font = Grid.FontPath()
    InventoryView.countSize = M.config.itemCountSize + (M.readableValues and 2 or 0)
    for i = 1, total do
        local item = items[i]
        PaintSlot(item, 12 + (i - 1) % columns * CELL, -COMBAT_TOP - floor((i - 1) / columns) * CELL, nil,
            item.count or 0, font)
    end
    HideUnplaced()
    InventoryView.layout = "combat"
    InventoryView.ShowChrome(false)
    P.BagFinance.Refresh()
    SetWindowSize(g.width, g.height)
end
