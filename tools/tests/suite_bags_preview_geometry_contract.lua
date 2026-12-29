-- Bags preview geometry contract (Suite editor pattern v2): size and position
-- are edited in the preview only. Runs in the real menu world of
-- suite_bags_inspector_contract.lua (it loads this file with "geometry"):
--   lua suite_bags_preview_geometry_contract.lua <root> <flavor> <host>
-- (a) no row at all for any geometry key (16 on Retail, 11 on Forever: owner
--     rule 3 adds the text sizes and the window sizes, P4 the keystone's two
--     text sizes) in All settings (owner 2026-12-01: no geometry line); a
--     reveal of each selects its part's element in the preview, on that
--     key's field in the selection bar;
-- (b) "Select in preview" on a geometry key selects its part's handle, shows
--     the selection bar with that key focused; a typed X/Y also writes the
--     *Moved flag like an Edit Mode drag; Reset position writes it false; both fields show
--     where an unmoved window stands, and the first typed axis keeps the other one there;
-- (c) the grips write as the runtime: items per row / visible rows in 40 px
--     cells with autoSizeWindow and panelFullHeight off (WindowResize.lua),
--     Window size on Blizzard's grid, Bank window size on the bank sample;
-- (d) nothing runs per frame while idle (no OnUpdate on the pane or the grips);
-- (e) a text size's grip sits on a frame over the drawn text and writes the
--     size within its limits; a click on a slot's text selects its part; the
--     keystone's two texts each take the grip of their own size;
-- (f) a tool whose addon is off has no group and is not searched;
-- (g) a part row under the pointer outlines its element with the sample's own hover guide, leaving clears it.
local shared = ...
if type(shared) ~= "table" then
    -- Run directly: the inspector contract owns the world and calls back here.
    local root = assert(arg[1]):gsub("\\", "/")
    arg[4] = "geometry"
    return dofile(root .. "/tools/tests/suite_bags_inspector_contract.lua")
end
local P, Suite, mod, ui, Check = shared.P, shared.Suite, shared.mod, shared.ui, shared.Check
local Registry, Nav, AllSettings = mod.registry, mod.nav, mod.allSettings
local ID = "bags"
local view = assert(P.BagsAdapter.preview, "the Bags page has no preview pane")
local config = Suite.Suite.Config(ID)

------------------------------------------------------------------ (a) no sliders
local geometry = 0
for _, part in ipairs(Registry.Parts()) do
    for _, group in ipairs(Registry.GroupsFor(part)) do
        for _, key in ipairs(Registry.SettingsFor(part, group)) do
            local record = Registry.Setting(key)
            if Registry.PreviewEdited(record) then
                geometry = geometry + 1
                Check(Nav.Reveal(key, { quiet = true }), key .. " was not revealed")
                local row = AllSettings.Current(ui) and AllSettings.Current(ui).rowByKey[key]
                Check(not row or row.spec.note, key .. " has a row in the inspector (its hint may stay as a note)")
                Check(view.selectedPart == part.key and view.selectedKey == key,
                    key .. " did not select its element in the preview (" .. tostring(view.selectedPart) .. ")")
            end
        end
    end
end
Check(geometry == (shared.client == "retail" and 16 or 10), "geometry keys on this client: " .. geometry)

------------------------------------------------------------------ (b) selection bar
config.inventoryView = Suite.BagsView.CATEGORIES
config.windowMoved, config.windowX = false, 0
P.Refresh()
Check(P.BagsAdapter.SelectInPreview("window", "windowX") == true, "windowX did not select in the preview")
Check(view.selectedPart == "window" and view.preview.clicked == view.preview.window,
    "windowX did not select the bag window sample")
local set = view.fieldSets and view.fieldSets.window
local field = set and set.rows.windowX
if Check(field and field.box and view.focusedKey == "windowX", "the selection bar did not focus the X field") then
    shared.fire(field.box, "OnEditFocusGained")
    field.box:SetText("120")
    shared.fire(field.box, "OnEditFocusLost")
    Check(config.windowX == 120 and config.windowMoved == true, "a typed X did not place the window like a drag")
    local reset
    for _, frame in ipairs(set.frames) do
        if frame.GetText and frame:GetText() == "Reset position" then reset = frame end
    end
    if Check(reset, "the window has no Reset position") then
        reset:GetScript("OnClick")(reset)
        Check(config.windowMoved == false, "Reset position did not clear the moved flag")
    end
end
do
    local env, S = shared.env, Suite.Suite
    env.MSUF_EditModeAPI, S.Text = { RegisterElement = function() return true end }, P.Tr
    assert(shared.mw.world:LoadFile(arg[1] .. "/MSUF_Suite_Modules/EditMode.lua", "MSUF_Suite_Modules", { NS = Suite, Suite = S }))
    local function Type(input, text)
        shared.fire(input.box, "OnEditFocusGained")
        input.box:SetText(text)
        shared.fire(input.box, "OnEditFocusLost")
    end
    local prefixes = { window = "window", reagentWindow = "reagentWindow", bank = shared.client == "retail" and "bankWindow" or nil }
    for part, prefix in pairs(prefixes) do
        local x, y, moved = prefix .. "X", prefix .. "Y", prefix .. "Moved"
        P.SetMany(ID, { [x] = 0, [y] = 0, [moved] = false })
        config = S.Config(ID)
        S.RegisterOwnedMover(ID, part, { label = part, getFrame = function() end, xKey = x, yKey = y,
            capture = function(values)
                if not S.Config(ID)[moved] then values[x], values[y] = -500.44, 90.26 end
            end, moveValues = { [moved] = true }, resetKeys = { moved } })
        Check(P.BagsAdapter.SelectInPreview(part, x) == true, x .. " did not select in the preview")
        local rows = view.fieldSets[part].rows
        view.fieldBar:PaintFields()
        Check(rows[y].box:GetText() == "90", y .. " does not show where the unmoved window stands: " .. rows[y].box:GetText())
        Type(rows[y], rows[y].box:GetText())
        Check(config[moved] == false and config[y] == 0, "leaving " .. y .. " unedited moved the window")
        Type(rows[x], "-490")
        Check(config[x] == -490 and config[y] == 90 and config[moved] == true,
            "typing " .. x .. " sent the other axis to " .. tostring(config[y]))
        Check(shared.M.Undo(), "typing " .. x .. " was not one undo step")
        config = S.Config(ID)
        Check(config[x] == 0 and config[y] == 0 and config[moved] == false, "undo did not hand " .. part .. " back")
        -- A drag, then Reset position: the old coordinates stay saved and must not come back.
        config[x], config[y], config[moved] = 300, 200, false
        Type(rows[y], "75")
        Check(config[x] == -500 and config[y] == 75 and config[moved] == true,
            "typing " .. y .. " after a reset brought back X " .. tostring(config[x]))
        Type(rows[x], "-12")
        Check(config[x] == -12 and config[y] == 75, "a moved window lost its saved place")
        config[x], config[y], config[moved] = 0, 0, false
    end
    env.MSUF_EditModeAPI, S.Text, S.MoverPosition = nil, nil, nil
    config = S.Config(ID)
    P.BagsAdapter.SelectInPreview("window", "windowX")
end
for _, key in ipairs({ "inventoryColumns", "inventoryRows" }) do
    Check(set and set.rows[key], "the selection bar has no field for " .. key)
end
for _, key in ipairs({ "windowScale" }) do
    Check(set and set.rows[key], "the selection bar has no field for " .. key)
end
-- Text sizes and window sizes are edited in the preview (owner rule 3): no row, their field.
for _, key in ipairs({ "itemLevelSize", "itemCountSize", "equipmentSetNameSize", "windowScale",
    shared.client == "retail" and "upgradeTextSize" or nil }) do
    Nav.Reveal(key, { quiet = true })
    local row = AllSettings.Current(ui) and AllSettings.Current(ui).rowByKey[key]
    Check((not row or row.spec.note) and view.focusedKey == key, key .. " has a row or no focused field")
end
-- Edit Mode and the live grip save window sizes in whole percents; the fields show and take the same.
for part, key in pairs({ window = "windowScale", bank = shared.client == "retail" and "bankWindowScale" or nil }) do
    P.Set(ID, key, .93)
    P.BagsAdapter.SelectInPreview(part, key)
    local input = view.fieldSets[part].rows[key]
    view.fieldBar:PaintFields()
    Check(input.box:GetText() == "93", key .. " is saved as 93 % and shown as " .. tostring(input.box:GetText()))
    shared.fire(input.box, "OnEditFocusGained")
    input.box:SetText("97")
    shared.fire(input.box, "OnEditFocusLost")
    Check(math.abs(P.Get(ID, key) - .97) < .0001, key .. " typed as 97 % was saved as " .. tostring(P.Get(ID, key)))
    P.Set(ID, key, 1)
end
P.BagsAdapter.SelectInPreview("itemLevel", "itemLevelSize")
local textSet = view.fieldSets and view.fieldSets.itemLevel
Check(textSet and textSet.rows.itemLevelSize and view.focusedKey == "itemLevelSize",
    "the selection bar has no focused field for the item level size")
for _, width in ipairs({ 680, 210 }) do
    view.fieldBar:ShowFields(textSet.ids, width)
    local label = textSet.rows.itemLevelSize.label
    Check(label:GetWidth() >= label:GetUnboundedStringWidth(), "item level size label wraps at width " .. width)
end

------------------------------------------------------------------ (c) grips
local Fields = P.BagsPreviewFields
P.BagsAdapter.SelectInPreview("window", "inventoryColumns")
local spec = Fields.GripSpec(view, view.preview.window)
if Check(spec and spec.mode == "wh", "the Suite view window has no cell grips") then
    local cell = 40 * view.preview.content:GetScale()
    config.panelFullHeight, config.autoSizeWindow = false, true
    spec.clamp(14 * cell, 9 * cell)
    Check(spec.write() ~= false and config.inventoryColumns == 14 and config.inventoryRows == 9
        and config.autoSizeWindow == false and config.panelFullHeight == false, "the cell grip wrote other keys")
    local _, _, limit = spec.clamp(99 * cell, 1 * cell)
    Check(limit == true and spec.columns == P.catalog.bags.rules.inventoryColumns.max, "the cell grip ignores the limits")
end
config.inventoryView = Suite.BagsView.BLIZZARD_GRID
P.Refresh()
view.refreshPreview()
-- This world has no Bags runtime to paint the sample (BagsPreview.lua Paint
-- waits for it): set the flag its Geometry sets for Blizzard's grid.
view.preview.geometry.nativeBackpack = true
spec = Fields.GripSpec(view, view.preview.window)
if Check(spec and spec.mode == "uniform", "Blizzard's grid has no size grip") then
    local value = spec.clamp(1.234)
    Check(spec.write(value) ~= false and math.abs(config.windowScale - 1.23) < 0.001, "the size grip wrote " .. tostring(config.windowScale))
end
view.preview.geometry.nativeBackpack = nil
if shared.client == "retail" then
    P.BagsAdapter.SelectInPreview("bank", "bankWindowScale")
    Check(view.selected == "bank", "a bank key did not switch to the bank sample")
    spec = Fields.GripSpec(view, view.preview.window)
    Check(spec and spec.mode == "uniform" and spec.read() == P.Get(ID, "bankWindowScale"), "the bank sample has no size grip")
end

------------------------------------------------------------------ (d) idle
Check(view.frame:GetScript("OnUpdate") == nil, "the preview pane runs per frame")
for _, grip in ipairs(view.grips.grips or {}) do Check(grip:GetScript("OnUpdate") == nil, "a grip runs while idle") end

------------------------------------------------------------------ (e) text grips
-- This world paints no sample (no Bags runtime): a slot with a drawn item level stands in.
local env = shared.env
local slot = env.CreateFrame("Button", nil, view.preview.content)
slot:SetSize(36, 36)
slot:SetPoint("TOPLEFT", view.preview.content, "TOPLEFT", 40, -120)
slot.level = slot:CreateFontString(nil, "OVERLAY")
slot.level:SetPoint("TOPLEFT", slot, "TOPLEFT", 2, -2)
slot.level:SetWidth(32)
slot.level:SetJustifyH("RIGHT")
slot.level:SetText("463")
local handle = P.BagsPreviewMeta.handles.level
local proxy = Fields.TextProxy(view, slot.level, handle)
Check(proxy and proxy:IsShown() and not proxy:IsMouseEnabled() and proxy.key == "itemLevelSize",
    "the item level text has no grip frame over it")
config.showItemLevel = true
slot:Show()
view.preview.slots[999] = slot
view.preview.stage:SetSize(704, 620)
view.zoom:Scale(.9)
Check(Nav.SelectPart("itemLevel", { view = true }) and view.preview.clicked == proxy
    and not view.zoom.partScale and view.zoom.x == 0 and view.zoom.y == 0,
    "selecting a drawn item mark zoomed into one slot")
-- A text part's hover outlines the text itself; the grip frame over it stays the selection's.
P.BagsAdapter.Hover(ui, "itemLevel", true)
Check(view.preview.hovered == slot.level and view.textProxy == proxy, "hovering a text part did not outline the text")
P.BagsAdapter.Hover(ui, "itemLevel", false)
view.preview.slots[999] = nil
spec = Fields.GripSpec(view, proxy)
if Check(spec and spec.mode == "uniform", "the item level text has no size grip") then
    local rule = P.catalog.bags.rules.itemLevelSize
    local value, _, limit = spec.clamp(99)
    Check(value == rule.max and limit == true, "the text grip ignores the size limits")
    Check(spec.write(14) ~= false and config.itemLevelSize == 14, "the text grip wrote " .. tostring(config.itemLevelSize))
    Check(spec.text(14) == "Size 14", "the text grip tag reads " .. tostring(spec.text(14)))
end
-- Both text corners snap to 12, but a stationary Alt change must reveal the free size 13.
do
    local cursor, pressed, modifier, write = env.GetCursorPosition, env.IsMouseButtonDown, env.IsAltKeyDown, P.Set
    local layer = env.CreateFrame("Frame", nil, env.UIParent)
    layer:SetSize(600, 300)
    local sample = env.CreateFrame("Frame", nil, layer)
    function sample:GetEffectiveScale() return 1 end
    local testView = { frame = layer, preview = { window = sample, geometry = { nativeBackpack = true } }, selectedPart = "window" }
    local grips = Fields.Grips(testView)
    local x, y, down, alt, saved, reads
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function() return down end
    env.IsAltKeyDown = function()
        reads = reads + 1
        return alt
    end
    P.Set = function(id, key, value)
        assert(id == ID and key == sample.key and not down and not saved)
        saved = value
        return true
    end
    local function Attach(key, point, corner, width, height)
        sample.key, sample.grow = key, point
        sample:ClearAllPoints()
        sample:SetPoint(point, layer, point)
        sample:SetSize(width, height)
        assert(grips:Attach(sample))
        for _, grip in ipairs(grips.grips) do if grip.point == corner and grip:IsShown() then return grip end end
        error(key .. " missing " .. corner)
    end
    local function Text(key, point, corner, height, dx, dy)
        local old = config[key]
        config[key] = 12
        local grip = Attach(key, point, corner, 24, height)
        for _, route in ipairs({ "OnMouseUp", "OnUpdate" }) do
            for _, mode in ipairs({ "held", "snap", "late", "release", "lateOff", "releaseOff" }) do
                local initial = mode == "held" or mode == "lateOff" or mode == "releaseOff"
                x, y, down, alt, saved, reads = 100, 100, true, initial, nil, 0
                grip:GetScript("OnMouseDown")(grip, "LeftButton")
                local tick = assert(grip:GetScript("OnUpdate"))
                x, y = x + dx, y + dy
                tick(grip)
                assert(grips.active.a == (initial and 13 or 12))
                if mode == "late" or mode == "lateOff" then alt = not alt end
                tick(grip)
                assert(grips.active.a == (alt and 13 or 12), key .. " missed " .. mode)
                if mode == "release" or mode == "releaseOff" then alt = not alt end
                down = false
                grip:GetScript(route)(grip, "LeftButton")
                grip:GetScript("OnMouseUp")(grip, "LeftButton")
                assert(saved == (alt and 13 or nil) and not grip:GetScript("OnUpdate"), key .. " " .. mode .. " " .. route)
            end
        end
        config[key] = old
    end
    testView.textProxy = sample
    Text("itemLevelSize", "TOPRIGHT", "BOTTOMLEFT", 12, -1, -1)
    Text("itemCountSize", "BOTTOMRIGHT", "TOPLEFT", 16, -3, 0)
    testView.textProxy = nil
    local old = config.windowScale
    config.windowScale = 1
    local grip = Attach("windowScale", "TOPLEFT", "BOTTOMRIGHT", 100, 60)
    x, y, down, alt, saved, reads = 100, 100, true, false, nil, 0
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    x = 120
    grip:GetScript("OnUpdate")(grip)
    alt = true
    grip:GetScript("OnUpdate")(grip)
    down = false
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    assert(reads == 0 and math.abs(saved - 1.1) < .001, "window scale must ignore Alt")
    config.windowScale = old
    grips:Hide()
    layer:Hide()
    env.GetCursorPosition, env.IsMouseButtonDown, env.IsAltKeyDown, P.Set = cursor, pressed, modifier, write
end
-- A part with two texts (the keystone, Retail) takes the grip on the text of the size
-- selected, else on the text clicked last (BagsPreviewPane PartFrame).
if shared.client == "retail" then
    local key = env.CreateFrame("Button", nil, view.preview.content)
    key:SetSize(36, 36)
    key:SetPoint("TOPLEFT", view.preview.content, "TOPLEFT", 80, -120)
    for field, point in pairs({ keyLevel = "CENTER", keyMap = "BOTTOM" }) do
        key[field] = key:CreateFontString(nil, "OVERLAY")
        key[field]:SetPoint(point, key, point, 0, 0)
        key[field]:SetText(field == "keyLevel" and "10" or "EXA")
    end
    key:Show()
    view.preview.slots[999] = key
    config.showKeystoneDetails = true
    P.BagsAdapter.SelectInPreview("keystone", "keystoneDungeonSize")
    Check(view.textProxy and view.textProxy.key == "keystoneDungeonSize" and view.focusedKey == "keystoneDungeonSize"
        and view.fieldSets.keystone.rows.keystoneLevelSize, "the dungeon size has no grip on the dungeon tag")
    P.BagsAdapter.SelectInPreview("keystone", "keystoneLevelSize")
    Check(view.textProxy.key == "keystoneLevelSize", "the keystone level size has no grip on the level")
    view.preview.lastField = "keyMap"
    view:Select("keystone")
    Check(view.textProxy.key == "keystoneDungeonSize", "a click on the dungeon tag did not keep the grip there")
    view.preview.slots[999], view.preview.lastField = nil, nil
end
Check(Fields.GripSpec(view, nil) == nil, "a grip without a selection")

------------------------------------------------------------------ (f) tools off
-- Read when the registry builds: rebuilt here with the archive's addon off.
local available = P.Available
P.Available = function(id)
    if id == "inventoryArchive" then return false, "Unavailable on this client." end
    return available(id)
end
mod.index, mod.searchState.index = nil, nil
Check(Registry.PartOf("inventoryArchive:tooltips") == nil, "a tool whose addon is off still has a group")
Check(mod.search.EntryFor("inventoryArchive:tooltips") == nil and mod.search.PartFor("inventoryArchive") == nil,
    "a tool whose addon is off is still searched")
Check(Registry.PartOf("restockPlanner:merchantPreview") ~= nil, "a tool whose addon is on is hidden")
P.Available = available
mod.index, mod.searchState.index = nil, nil
Check(Registry.PartOf("inventoryArchive:tooltips") ~= nil, "the archive group stays hidden with its addon on")

------------------------------------------------------------------ (g) hover
-- A part row under the pointer gives its element the sample's own hover outline; leaving clears it.
config.inventoryView = Suite.BagsView.CATEGORIES
P.Refresh()
view.refreshPreview()
P.BagsAdapter.SelectInPreview("window", "windowX")
local sample = view.preview
P.BagsAdapter.Hover(ui, "search", true)
Check(sample.search:IsVisible() and sample.hovered == sample.search and sample.guideTarget == sample.search
    and sample.guide:IsShown(), "hovering the Search bar part did not outline its element")
P.BagsAdapter.Hover(ui, "search", false)
Check(sample.hovered == nil and sample.guideTarget == sample.window, "the hover outline stayed after leaving the part")
P.BagsAdapter.Hover(ui, "noSuchPart", true)
Check(sample.hovered == nil and sample.guideTarget == sample.window, "an unknown part marked an element")
