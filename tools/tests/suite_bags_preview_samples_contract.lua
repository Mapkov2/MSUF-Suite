-- Bags preview samples (owner rule: every active element is visible and
-- selectable in the interactive preview, for any sample). The runtime sample
-- model (MSUF_Suite_Bags/Preview.lua) holds a Retail keystone while its
-- details show; the list view draws the runtime's list lines (names, the
-- column fit, the sort arrow); the reagent bag's own window stands left of
-- the bag window while the runtime keeps the reagent bag separate. Each
-- element selects its part (a keystone text Keystone details, the band and a
-- row List view, a list title Groups and headers, the reagent window Reagent
-- bag window) and its handle path in P.BagsPreviewMeta resolves to it.
--   lua suite_bags_preview_samples_contract.lua <root> [Mainline|Forever]
local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local flavor = arg[2] or "Mainline"
local W = H.New(root, { client = flavor, screenHeight = 1200,
    config = { inventoryView = 1, inventoryRows = 10, compactGroups = false } })
local forever = W.NS.Client.isForever
local config = W.config
local focused
local P = { S = W.S, Suite = W.NS, Tr = function(text) return text end, catalog = { bags = W.NS.SuiteCatalog.bags },
    T = { colors = { text = { 1, 1, 1 } } }, HM = { SkipHistoryCheckpoint = function() end },
    Combat = function() return false end, StylePreviewFont = function() end,
    SetTranslatedText = function(label, text) label:SetText(text) end, W = {} }
P.Text = function(parent, text, x, y, width)
    local region = parent:CreateFontString(nil, "OVERLAY")
    region:SetText(text)
    region:SetHeight(12)
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    region:SetWidth(width)
    return region
end
P.M = { AddTooltip = function(owner, title, description) owner.tooltip = { title, description } end, TrackRefresh = function(ctx, fn) ctx.refreshers[#ctx.refreshers + 1] = fn end }
for _, file in ipairs({ "Menu/DropdownPreview", "Menu/Workspace", "Menu/PreviewInteraction", "Menu/PreviewCanvas", "Pages/Bags/BagsPreview",
    "Pages/Bags/BagsPreviewList", "Pages/Bags/BagsPreviewReagent", "Pages/Bags/BagsPreviewMeta" }) do
    assert(loadfile(root .. "/MSUF_Suite_Options/" .. file .. ".lua"))("Options", P)
end
local ui = { width = 720, selected = "bags", ctx = { wrapper = CreateFrame("Frame", nil, UIParent), refreshers = {} },
    header = CreateFrame("Frame", nil, UIParent), Focus = function(_, part) focused = part return true end }
ui.header:SetSize(720, 220)
ui.header:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
P.BuildBagsMenuPreview(ui)
local preview = ui.bagsPreview
local function Refresh() ui.refreshPreview() end
Refresh()
assert(next(preview.slots), "the sample was not painted")

-- A click on a frame; with a region, the cursor sits on that region's centre.
local function Click(frame, region)
    if region then
        local scale = region:GetEffectiveScale()
        W.mouseX = (region:GetLeft() + region:GetRight()) / 2 * scale
        W.mouseY = (region:GetTop() + region:GetBottom()) / 2 * scale
    end
    focused = nil
    frame:GetScript("OnClick")(frame)
    W.mouseX, W.mouseY = nil, nil
    return focused
end

-- The drawn frame a handle path of P.BagsPreviewMeta names (as BagsPreviewPane resolves it).
local function Handle(id)
    local path = assert(P.BagsPreviewMeta.handles[id], "no preview handle " .. id).frame
    local base, range = path:match("^(.-)%[(.-)%]$")
    local value = preview
    for name in (base or path):gmatch("[^%.]+") do value = type(value) == "table" and value[name] or nil end
    if range and value then value = value[1] end
    return value
end

------------------------------------------------------------------ keystone
if forever then
    assert(preview.snapshot.keystoneItem == nil, "WoW Forever has no keystone sample")
else
    config.showKeystoneDetails, config.keystoneLevelSize, config.keystoneDungeonSize = true, 18, 10
    Refresh()
    local key = assert(preview.snapshot.keystoneItem, "the Retail sample has no keystone")
    local slot = preview.slots[key.itemID]
    assert(slot and slot:IsShown() and slot.icon:GetTexture() == key.icon, "the keystone is not drawn")
    local texts = preview.details[slot]
    local tag = W.P.InventoryDetails.NameTag("Example Dungeon")
    assert(tag == "EXA" and texts.keyLevel:GetText() == "10" and texts.keyMap:GetText() == tag,
        "the keystone does not show its level and dungeon tag")
    assert(select(2, texts.keyLevel:GetFont()) == 18 and select(2, texts.keyMap:GetFont()) == 10,
        "the keystone texts ignore their sizes")
    assert(Click(slot, texts.keyMap) == "keystone" and preview.lastField == "keyMap", "the dungeon tag does not select Keystone details")
    assert(Click(slot, texts.keyLevel) == "keystone" and preview.lastField == "keyLevel", "the level does not select Keystone details")
    assert(Click(slot) == "items" and preview.lastField == nil, "the keystone's button does not select Item slots")
    config.showKeystoneDetails = false
    Refresh()
    assert(not slot:IsShown(), "the keystone stays while its details are off")
    for _, item in pairs(preview.snapshot.items) do assert(item ~= key, "the hidden keystone stays in the sample model") end
end

------------------------------------------------------------------ list view
-- Rows enough for every line (the list fits the window to its lines and its band, like the grid).
config.inventoryView, config.listView, config.inventoryRows, config.showPinned = 1, true, 16, false
Refresh()
local view = assert(preview.listView, "the list view is not drawn")
assert(view.band:IsShown() and Handle("listBand") == view.band, "the column titles are not drawn")
local name = view.headers[1]
assert(name:IsShown() and name.text:GetText() == "Name" and name.arrow:IsShown(), "the name column is not the sorted first column")
local texts, rows = {}, 0
for _, row in ipairs(view.rows) do
    if row:IsShown() then
        rows = rows + 1
        for _, cell in ipairs(row.cells) do if cell:IsShown() then texts[cell:GetText()] = true end end
    end
end
assert(rows >= 12 and texts["Example equipment"] and texts["Combat potion"] and texts["Example cloth"] and texts["Buff food"],
    "the list rows lack the sample names")
assert(texts.BoE and texts.Soulbound and texts["450"] and texts["200"], "the list rows lack the runtime's column texts")
assert(not next(preview.groups) or not preview.groups[1].plate:IsShown(), "the grid's group plates stay in the list")
local title = assert(view.titles[1], "the list has no group title")
assert(title:IsShown() and title.label:GetText() == "All items" and Handle("listTitles") == title, "the group title is not drawn")
assert(Click(view.band) == "list" and Click(view.rows[1]) == "list", "the list band or a row does not select List view")
assert(Click(title) == "groups", "a list title does not select Groups and headers")
local button = preview.slots[1]
assert(button:IsShown() and button:GetFrameLevel() > view.rows[1]:GetFrameLevel() and Click(button) == "items",
    "a row's item button does not select Item slots")
-- The item button sits at its row's left edge, the row one unit above it (ListView.lua PaintRow).
local onRow = false
local buttonLeft, buttonBottom, _, buttonHeight = W.Rect(button)
for _, row in ipairs(view.rows) do
    local left, bottom, _, height = W.Rect(row)
    onRow = onRow or row:IsShown() and math.abs(left - buttonLeft) < .01
        and math.abs(bottom + height - buttonBottom - buttonHeight - preview.content:GetScale()) < .01
end
assert(onRow, "the item button is not at its row's left edge")
config.listShowValue, config.listShowBinding = false, false
Refresh()
for _, row in ipairs(view.rows) do
    for _, cell in ipairs(row.cells) do assert(not (cell:IsShown() and cell:GetText() == "BoE"), "an off column stays") end
end
config.listShowValue, config.listShowBinding = true, true
if not forever then
    ui.selected, config.bankView, config.bankListView = "bank", 2, true
    Refresh()
    assert(view.band:IsShown() and Click(view.rows[1]) == "bank", "the bank list does not select the Bank part")
    config.bankListView = false
    Refresh()
    assert(not view.band:IsShown(), "the bank list stays after its switch")
    ui.selected = "bags"
end
config.listView = false
Refresh()
assert(not view.band:IsShown() and not view.rows[1]:IsShown() and not title:IsShown(), "the list stays in the grid")
assert(preview.slots[1]:IsShown(), "the grid lost its slots")

------------------------------------------------------------------ pinned items
config.inventoryView = forever and W.NS.BagsView.CATEGORIES or W.NS.BagsView.ALL
config.showPinned = true
Refresh()
local pinned = assert(preview.pinned and preview.pinned.plate, "the pinned items dummy section is not drawn")
assert(pinned:IsShown() and Handle("pinned") == pinned, "the pinned items handle does not resolve")
assert(preview.pinned.label:GetText():find("^Pinned items"), "the pinned header lacks its title")
assert(Click(pinned) == "pinned", "clicking the pinned section does not select Pinned items")
local pinnedSlot = assert(preview.slots[preview.snapshot.pinnedItems[1].itemID], "the pinned dummy slot is not drawn")
assert(pinnedSlot:IsShown() and Click(pinnedSlot) == "items", "clicking a pinned dummy slot does not select Item slots")
config.listView = true
Refresh()
assert(view.pinnedTitle and view.pinnedTitle:IsShown() and Handle("pinnedList") == view.pinnedTitle,
    "the pinned items title is missing from list view")
assert(Click(view.pinnedTitle) == "pinned", "clicking the pinned list title does not select Pinned items")
config.showPinned = false
Refresh()
assert(not view.pinnedTitle:IsShown(), "turning off Pinned items kept the pinned list title")
config.listView = false
Refresh()
assert(not pinned:IsShown() and not pinnedSlot:IsShown() and not preview.snapshot.model.groupsByKey.pinned,
    "turning off Pinned items kept the pinned dummy section")
config.showPinned = true
Refresh()
assert(pinned:IsShown() and pinnedSlot:IsShown(), "turning on Pinned items did not restore the pinned dummy section")

------------------------------------------------------------------ currencies and gold history
local nativeCurrencyInfo = C_CurrencyInfo.GetCurrencyInfo
local marlCount = 420
local CURRENCIES = {
    [3316] = { name = "Voidlight Marl", iconFileID = 5929755 },
    [3008] = { name = "Valorstones", quantity = 1250, iconFileID = 5899326 },
}
C_CurrencyInfo.GetCurrencyInfo = function(id)
    if id == 3316 then return { name = CURRENCIES[3316].name, quantity = marlCount, iconFileID = CURRENCIES[3316].iconFileID } end
    return CURRENCIES[id]
end
config.inventoryView, config.currencyIDs, config.showGoldHistory = 1, "3316, 3008", true
Refresh()
local finance = assert(preview.finance, "the finance footer strip is missing")
assert(finance:IsShown() and Handle("finance") == finance, "the finance handle does not resolve")
local text = finance.label:GetText()
assert(text:find("|T5929755:12|t Voidlight Marl: 420", 1, true) and text:find("|T5899326:12|t Valorstones: 1250", 1, true)
    and text:find("Gold history", 1, true), "runtime currency strip failed: " .. tostring(text))
assert(Click(finance) == "finance", "clicking the currency strip does not select Currencies and gold history")
marlCount = 500
W.Fire("CURRENCY_DISPLAY_UPDATE")
assert(finance.label:GetText():find("Voidlight Marl: 500", 1, true), "CURRENCY_DISPLAY_UPDATE did not refresh currency count")
config.showGoldHistory = false
Refresh()
assert(finance:IsShown() and not finance.label:GetText():find("Gold history", 1, true), "Gold history persisted while off")
config.currencyIDs = ""
Refresh()
assert(not finance:IsShown(), "empty currencies and Gold history off kept finance strip shown")
C_CurrencyInfo.GetCurrencyInfo = function(id) assert(id == 3316) return nil end
config.currencyIDs = "3316"
Refresh()
assert(finance:IsShown() and finance.label:GetText():find("3316: 0", 1, true), "preview fallback for missing currency metadata failed")
C_CurrencyInfo.GetCurrencyInfo = nativeCurrencyInfo
config.currencyIDs, config.showGoldHistory = "", true
Refresh()

------------------------------------------------------------------ reagent bag window
config.inventoryView, config.combineReagentBag = 1, false
Refresh()
local reagent = assert(preview.reagent, "the reagent bag window is not drawn")
assert(reagent.frame:IsShown() and Handle("reagentWindow") == reagent.frame, "the reagent bag window is hidden")
local rx, ry, rw = W.Rect(reagent.frame)
local wx, wy = W.Rect(preview.window)
assert(rx + rw < wx and math.abs(ry - wy) < .5, "the reagent window is not left of the bag window, bottoms aligned")
assert(reagent.frame:GetScale() == preview.content:GetScale(), "the reagent window does not share the bag window's scale")
assert(reagent.title:GetText() == "Reagent bag" and not reagent.chrome.combined, "the reagent window lacks its look")
assert(reagent.slots[1].icon:GetTexture() == preview.snapshot.reagentItems[1].icon, "the reagent window shows no reagents")
assert(Click(reagent.frame) == "reagentWindow", "the reagent window does not select its part")
assert(Click(reagent.slots[2]) == "items", "a reagent slot does not select Item slots")
local px = W.Rect(preview.content)
assert(px == wx, "the bag sample left its window")
config.combineReagentBag = true
Refresh()
assert(not reagent.frame:IsShown(), "a merged reagent bag keeps its own window")
config.combineReagentBag, config.inventoryView = false, W.NS.BagsView.REAGENT_SECTION
Refresh()
assert(not reagent.frame:IsShown(), "a one-bag view keeps the reagent window")
config.inventoryView = W.NS.BagsView.BLIZZARD_GRID
Refresh()
assert(reagent.frame:IsShown(), "Blizzard's grid lost its reagent bag window")

------------------------------------------------------------------ Blizzard's own buttons
-- Where Blizzard draws the grid, the runtime adds no upgrade arrow and leaves the client's count font alone.
NumberFontNormal = NumberFontNormal or {}
local widget = getmetatable(W.CF).__index
local setFont, setFontObject = widget.SetFont, widget.SetFontObject
function widget:SetFont(...) self.fontObject = nil return setFont(self, ...) end
function widget:SetFontObject(object) self.fontObject, self.font = object, nil end
local function Marks(slots, native, sample)
    local arrows, counts = 0, 0
    for _, button in pairs(slots) do
        if button:IsVisible() and button.arrow:IsShown() then arrows = arrows + 1 end
        if button:IsVisible() and button.count:IsShown() and button.count:GetText() ~= "" then
            counts = counts + 1
            assert((button.count.fontObject == NumberFontNormal) == native
                and (native or select(2, button.count:GetFont()) == config.itemCountSize), sample .. ": wrong stack count font")
            if not native then
                local label = button.count
                assert(label.textColor[1] == 1 and label.textColor[2] == 0 and label.textColor[3] == 0, "configured stack count color")
                assert(label.shadowColor[4] == .6 and label.shadowOffset[2] == -2, "stack count ignores the bag text style")
            end
        end
    end
    assert(counts > 0 and (arrows > 0) == not native, sample .. ": " .. arrows .. " upgrade arrows")
end
config.showUpgradeMarker, config.itemCountSize = true, 20
config.itemCountColor, config.fontRendering = "ff0000", 1
config.fontShadow, config.fontShadowOpacity, config.fontShadowDistance = true, 60, 2
Refresh()
Marks(preview.nativeBackpack.slots, true, "Blizzard's grid")
Marks(reagent.slots, true, "Blizzard's reagent bag")
config.inventoryView = W.NS.BagsView.ALL
Refresh()
Marks(preview.slots, false, "All items")
Marks(reagent.slots, true, "the separate reagent bag")
ui.selected = "bank"
if not forever then
    config.bankView = W.NS.BagsBankView.TABS
    Refresh()
    Marks(preview.nativeBank.slots, true, "Blizzard's bank tabs")
end
Refresh()
assert(not reagent.frame:IsShown() and not pinned:IsShown(), "the bank sample shows bag-only elements")
assert(W.calls.info == 0 and W.calls.quest == 0, "the samples scanned the inventory")
print("Bags preview samples (keystone, list view, pinned items, reagent window) drawn and selectable: " .. flavor)
