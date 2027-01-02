local _, P = ...
local S, M = P.Suite, P.BagsModule
-- Widgets and text shared by the bag view (InventoryView.lua) and the bank
-- view (BankInventory.lua): fonts that follow the MSUF font, buttons, group
-- titles, row counters and the fallback when a selected group disappears.
local GridView = { texts = setmetatable({}, { __mode = "k" }) }
P.GridView = GridView

-- The chosen bag font, else the global MSUF font. A path (never nil), so a
-- changed global font is noticed by the cached comparison below.
function GridView.FontPath()
    local config = M.active and M.config or S.Config("bags")
    return S.ResolveFont(config.font) or S.GlobalFontPath()
end

local function ApplyFont(text, path)
    if text.suiteFontPath == path then return end
    S.BagsStyleText(text, M.active and M.config or S.Config("bags"), path, GridView.texts[text])
    text.suiteFontPath = path
end

function GridView.Font(parent, size)
    local text = S.CreateFontString(parent, nil, "OVERLAY")
    text:SetJustifyH("LEFT")
    GridView.texts[text] = size or 12
    ApplyFont(text, GridView.FontPath())
    return text
end

-- A font file that loaded late keeps its path: each text drops the path it
-- drew with, so the views write the font again at their next pass.
function GridView.ForgetFonts()
    local finance = P.BagFinance
    for text in pairs(GridView.texts) do
        text.suiteFontPath = nil
        if text.plate then text.plate.font = nil end
    end
    for _, saved in pairs(P.InventoryView.nativeCountFonts) do saved.path = nil end
    for _, record in pairs(P.InventoryDetails.overlays) do
        record.name.font, record.upgrade.font, record.keyLevel.font, record.keyMap.font = nil, nil, nil, nil
    end
    for _, button in ipairs(P.BankInventory.buttons) do button.font = nil end
    for _, label in ipairs(finance.labels) do label.font = nil end
    finance.font = nil
end

-- Runs on every module refresh, which a global MSUF font change triggers.
function GridView.RefreshFonts()
    P.BagAppearance.Refresh()
    local path = GridView.FontPath()
    for text in pairs(GridView.texts) do ApplyFont(text, path) end
end

-- Parented after creation (P.ChildFrame, Bootstrap.lua): these buttons sit
-- in Blizzard's bag and bank windows.
function GridView.Button(parent, label, width, callback, height)
    local button = P.ChildFrame("Button", parent, "UIPanelButtonTemplate")
    button:SetSize(width, height or 22)
    button:SetText(S.Text(label))
    button:SetScript("OnClick", callback)
    P.BagAppearance.MakeButton(button)
    return button
end

-- Built-in group names are Suite English text; set, category and bank tab
-- names are the player's own words, bag, slot and material names come
-- localized from the client. The expansion suffix is composed after the
-- translation, so each part reaches the reader in their language.
function GridView.GroupLabel(group)
    local label = group.translate and S.Text(group.label) or group.label
    if group.expansionName then return string.format(S.Text("%s - %s"), label, group.expansionName) end
    return label
end

function GridView.CountLabel(label, count)
    return string.format(S.Text("%s (%d)"), label, count)
end

-- A collapsible group's header is also a button: a click flips the group
-- (toggle(key)); a collapsed one shows a plus sign and its item count.
local COLLAPSE_ICON, HEADER_HEIGHT = 16, 18

local function HitClicked(hit)
    if hit.toggle then hit.toggle(hit.key) end
end

local function HitEnter(hit)
    GameTooltip:SetOwner(hit, "ANCHOR_RIGHT")
    GameTooltip:SetText(hit.toggle and S.Text(hit.collapsed and "Click to show these items" or "Click to hide these items")
        or GridView.GroupLabel(hit.group))
    if hit.group and not P.NS.InCombat() then
        local total, complete = 0, true
        for i = 1, #hit.group.rows do
            local row = hit.group.rows[i]
            if row.item.itemID and (hit.group.includeAliases or not row.alias) then
                local price = row.item.sellPrice
                if S.Finite(price) then total = total + price * row.count else complete = false end
            end
        end
        if total > 0 then
            local key = complete and "Category vendor value: %s" or "Known category vendor value: %s"
            GameTooltip:AddLine(S.Text(key):format(S.MoneyText(total)), 0.8, 0.8, 0.8)
        end
    end
    GameTooltip:Show()
end

local function HeaderHit(label, parent)
    local hit = label.hit
    if hit then return hit end
    hit = P.ChildFrame("Button", parent)
    hit:SetHeight(HEADER_HEIGHT)
    hit:SetScript("OnClick", HitClicked)
    hit:SetScript("OnEnter", HitEnter)
    hit:SetScript("OnLeave", P.NS.Safety.HideOwnedTooltip)
    hit:SetScript("OnHide", P.NS.Safety.HideOwnedTooltip)
    hit.plus = S.CreateTexture(hit, nil, "ARTWORK")
    hit.plus:SetSize(COLLAPSE_ICON, COLLAPSE_ICON)
    hit.plus:SetPoint("LEFT", 0, 0)
    hit.plus:SetTexture("Interface\\Buttons\\UI-PlusButton-Up")
    label.hit = hit
    return hit
end

local function PlaceHit(label, parent, anchor, x, y, width, group, toggle, price)
    local hit = HeaderHit(label, parent)
    if hit.placeX ~= x or hit.placeY ~= y or hit.placeWidth ~= width or hit.placeAnchor ~= anchor then
        hit:ClearAllPoints()
        hit:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, y)
        hit:SetWidth(width)
        hit.placeX, hit.placeY, hit.placeWidth, hit.placeAnchor = x, y, width, anchor
    end
    local collapsed = toggle ~= nil and group.collapsed == true
    if hit.collapsed ~= collapsed then
        hit.collapsed = collapsed
        hit.plus:SetShown(collapsed)
    end
    hit.key, hit.toggle, hit.group = group.key, toggle, price and group or nil
    if not hit:IsShown() then hit:Show() end
end

-- Header label of a group cell, from a pool owned by the view. toggle makes
-- the header a button that collapses its group.
function GridView.PaintHeader(pool, index, parent, anchor, x, y, width, group, toggle, price)
    local label = pool[index]
    if not label then
        label = GridView.Font(parent)
        pool[index] = label
    end
    if not group.collapsible then toggle = nil end
    local text = GridView.GroupLabel(group)
    local shift = toggle and group.collapsed and COLLAPSE_ICON or 0
    if shift > 0 or P.BagPresentation.IsPanel(M.config) then
        text = GridView.CountLabel(text, group.collapsed and group.hidden or #group.rows)
    end
    local textX, textWidth = x + shift, width - shift
    if label.placeAnchor ~= anchor or label.placeX ~= textX or label.placeY ~= y or label.placeWidth ~= textWidth then
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", anchor, "TOPLEFT", textX, y)
        label:SetWidth(textWidth)
        label.placeAnchor, label.placeX, label.placeY, label.placeWidth = anchor, textX, y, textWidth
    end
    if label.headerText ~= text then
        label:SetText(text)
        label.headerText = text
    end
    label:Show()
    if toggle or price then
        PlaceHit(label, parent, anchor, x, y, width, group, toggle, price)
    elseif label.hit then
        label.hit.toggle = nil
        label.hit:Hide()
    end
    return label
end

-- Hides every header of a pool, with its button.
function GridView.HideHeaders(pool)
    for i = 1, #pool do
        pool[i]:Hide()
        if pool[i].hit then pool[i].hit:Hide() end
        if pool[i].plate then pool[i].plate:Hide() end
    end
end

function GridView.PositionText(text, scroll, visibleRows, lineCount)
    if lineCount > 0 then
        text:SetText(string.format(S.Text("Rows %d-%d of %d"), scroll + 1,
            math.min(lineCount, scroll + visibleRows), lineCount))
    else
        text:SetText(S.Text("No matching items"))
    end
end

-- A movable Suite window that Escape closes. Blizzard's CloseSpecialWindows
-- walks UISpecialFrames through securecall (UIParentPanelManager.lua).
function GridView.Window(name, width, height, title)
    return P.BagWidgets.Window(name, width, height, title)
end

-- Builds the model; a selected custom or emptied group that vanished returns
-- the view to all items. Returns the selection that was built.
function GridView.Build(Model, model, items, config, state, context, selected)
    context.selected = selected
    Model.Build(model, items, config, state, context)
    if selected and selected ~= "all" and not model.groupsByKey[selected] then
        context.selected = "all"
        Model.Build(model, items, config, state, context)
        return "all"
    end
    return selected
end
