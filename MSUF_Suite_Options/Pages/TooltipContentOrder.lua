local _, P = ...
-- The order of the lines MSUF adds to unit, enemy unit and item tooltips: the arrows beside the
-- lines in the editor's lines list (TooltipsLines.lua) and Move earlier / Move later on a line
-- selected in the preview (the bar under the preview). Both move a line's group one place.
local Content = P.Suite.TooltipContent
local MODULE = "tooltipDetails"
local Order = {}
P.TooltipLineOrder = Order

-- The saved order of a kind: an enemy unit without its own order uses the unit order, as the
-- preview (TooltipPreviewBody.lua OrderPreviewDetails) and the game do.
local function Saved(kind)
    local field = Content.Fields[kind]
    if not field then return nil end
    local saved = P.Get(MODULE, field)
    if kind == "creature" and (not saved or saved == "") then saved = P.Get(MODULE, Content.Fields.unit) end
    return saved
end
Order.Saved = Saved

-- Units store Threat for Enemies. Only groups offered on this tab take a step, even when unticked.
local tabs = {}
local function Tab(kind)
    if tabs[kind] then return tabs[kind] end
    local keys, tab = {}, { fields = {}, groups = {} }
    for _, key in ipairs(P.TooltipsRegistry.RowKeys("lines", "lines", kind)) do keys[key] = true end
    for _, group in ipairs(Content.Groups(kind)) do
        for _, field in ipairs(group[3]) do
            if keys[MODULE .. ":" .. field] then
                tab.fields[field] = group[1]
                tab.groups[group[1]] = true
            end
        end
    end
    tabs[kind] = tab
    return tab
end

local function OfferedGroup(kind, field)
    if not field or not Content.Fields[kind] then return nil end
    local tab = Tab(kind)
    return tab.fields[field], tab.groups
end

function Order.IsOrdered(kind, field)
    return OfferedGroup(kind, field) ~= nil
end

local function Locate(kind, key)
    local group, offered = OfferedGroup(kind, key)
    if not group then return end
    local order = Content.Order(kind, Saved(kind))
    for index, name in ipairs(order) do
        if name == group then return order, offered, index end
    end
end

function Order.Place(kind, key)
    local order, offered, slot = Locate(kind, key)
    if not slot then return nil end
    local row, count = 0, 0
    for index, name in ipairs(order) do
        if offered[name] then count = count + 1 end
        if index == slot then row = count end
    end
    return row, count
end

-- Swap adjacent offered groups in the full order, leaving other slots intact.
function Order.Move(kind, key, direction)
    if not P.TooltipDetailsEnabled() or P.Combat() then return false end
    local order, offered, slot = Locate(kind, key)
    if not slot then return false end
    local other = slot + direction
    while order[other] and not offered[order[other]] do other = other + direction end
    if not order[other] then return false end
    order[slot], order[other] = order[other], order[slot]
    -- The hidden order field has no control label for the host's history formatter.
    return P.SetMany(MODULE, { [Content.Fields[kind]] = table.concat(order, ",") }, P.Tr("Order")) ~= false
end

------------------------------------------------------------------ the preview's line buttons
local BUTTON_WIDTH, GAP = 96, 4

-- The line the preview has selected that has a place in the shown kind's order: kind, key.
local function SelectedLine(preview)
    local handle = preview.kit:Selected()
    local key = handle and handle.spec and handle.spec[1] == "detailRow" and handle.spec[3]
    if not key then return nil end
    local Preview = P.TooltipPreview
    local kind = Preview.KindOf(Preview.SAMPLES[preview.selected])
    if Order.Place(kind, key) then return kind, key end
end

local function Reselect(preview, key)
    for index, handle in pairs(preview.detailHandles) do
        if preview.rowSettings[index] == key and handle:IsShown() then return preview.kit:Select(handle) end
    end
end

local function Move(preview, direction)
    local kind, key = SelectedLine(preview)
    if not kind or not Order.Move(kind, key, direction) then return end
    P.TooltipPreview.Paint(preview)
    Reselect(preview, key)
end

-- Move earlier / Move later on the bar under the preview; shown while a line with a place in
-- the order is selected (Order.Refresh on every selection change and paint).
function Order.Attach(preview)
    local bar = preview.bar
    local later = P.T.Button(bar, "Move later", BUTTON_WIDTH, 18)
    later:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    local earlier = P.T.Button(bar, "Move earlier", BUTTON_WIDTH, 18)
    earlier:SetPoint("RIGHT", later, "LEFT", -GAP, 0)
    for _, button in ipairs({ earlier, later }) do
        P.HM.SkipHistoryCheckpoint(button)
        button:Hide()
    end
    earlier:SetScript("OnClick", function() Move(preview, -1) end)
    later:SetScript("OnClick", function() Move(preview, 1) end)
    preview.orderButtons = { earlier = earlier, later = later }
    bar:HookScript("OnSizeChanged", function() Order.Refresh(preview) end)
end

function Order.Refresh(preview)
    local buttons = preview.orderButtons
    if not buttons then return end
    local kind, key = SelectedLine(preview)
    local row, count
    if kind then row, count = Order.Place(kind, key) end
    local shown = row ~= nil and not P.Combat() and P.TooltipDetailsEnabled()
    buttons.earlier:SetShown(shown)
    buttons.later:SetShown(shown)
    local bar = preview.bar
    local reserve = shown and 2 * BUTTON_WIDTH + GAP + 6 or 0
    bar.label:SetWidth(math.max(20, (bar:GetWidth() or 0) - reserve - 28))
    if not shown then return end
    buttons.earlier:SetEnabled(row > 1)
    buttons.earlier:SetAlpha(row > 1 and 1 or .45)
    buttons.later:SetEnabled(row < count)
    buttons.later:SetAlpha(row < count and 1 or .45)
end
