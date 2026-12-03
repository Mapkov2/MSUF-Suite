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
for _, file in ipairs({ "Menu/Workspace", "Menu/PreviewInteraction", "Menu/PreviewCanvas", "Pages/Bags/BagsPreview",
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
config.inventoryView, config.listView, config.inventoryRows = 1, true, 16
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
ui.selected = "bank"
Refresh()
assert(not reagent.frame:IsShown(), "the bank sample shows the reagent window")
assert(W.calls.info == 0 and W.calls.quest == 0, "the samples scanned the inventory")
print("Bags preview samples (keystone, list view, reagent window) drawn and selectable: " .. flavor)
