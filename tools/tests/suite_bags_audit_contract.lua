-- Bags audit: the other bag replacements count as conflicts, the bank follows
-- the appearance settings (its panel color) and has a size and an Edit Mode
-- position, and the Categories-only settings are greyed in the other views
-- (the menu only, never the stored value). The bank runs against the client
-- model of suite_bags_harness.lua with the FULL Bags TOC loaded; the greying
-- and the conflicts run on the options page the player clicks.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")

local function equal(actual, expected, why)
    assert(actual == expected, (why or "value") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local function Near(value, expected) return math.abs(value - expected) < 0.001 end
-- The 8-bit channels a color texture shows.
local function Bytes(r, g, b) return math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5) end

---------------------------------------------------------------- the catalog
local _, catalog = Support.CatalogDefaults(root, "bags")
local rules = catalog.SuiteCatalog.bags.rules
local BACKGROUND = catalog.BagsBankBackground
do
    -- Keep both the legacy Combuctor name and the current Bagnonium package.
    local listed = {}
    for _, name in ipairs(catalog.SuiteCatalog.bags.conflicts) do listed[name] = true end
    for _, name in ipairs({ "EllesmereUIBags", "ElvUI", "Bagnon", "BetterBags", "AdiBags", "ArkInventory",
        "Inventorian", "Baganator", "Combuctor", "LiteBag", "Bagnonium" }) do
        assert(listed[name], name .. " is not a Bags conflict")
    end
    -- Defaults keep today's bank: the dark panel, Blizzard's size and place.
    equal(rules.bankBackground.default, BACKGROUND.DARK, "bankBackground default")
    equal(rules.bankWindowScale.default, 1, "bankWindowScale default")
    equal(rules.bankWindowMoved.default, false, "bankWindowMoved default")
    equal(rules.bankWindowX.default, 0, "bankWindowX default")
    equal(rules.bankWindowY.default, 0, "bankWindowY default")
    local r, g, b = Bytes(0.06, 0.07, 0.08)
    local hex = catalog.BagsBankColor({ bankBackground = BACKGROUND.DARK, backgroundColor = "336699" })
    equal(tonumber(hex:sub(1, 2), 16), r, "dark panel red")
    equal(tonumber(hex:sub(3, 4), 16), g, "dark panel green")
    equal(tonumber(hex:sub(5, 6), 16), b, "dark panel blue")
    equal(catalog.BagsBankColor({ bankBackground = BACKGROUND.MATCH_BAGS, backgroundColor = "336699" }), "336699",
        "Match the bag window follows the bag background color")
    -- Both clients get organized bank colors; custom native placement is Retail-only.
    local _, forever = Support.CatalogDefaults(root, "bags", nil, { isForever = true })
    assert(not forever.SuiteCatalog.bags.rules.bankBackground.hidden, "organized bank color is missing on Forever")
    for _, key in ipairs({ "bankWindowScale", "bankWindowMoved", "bankWindowX", "bankWindowY" }) do
        assert(not rules[key].hidden, key .. " is hidden on Retail")
        assert(forever.SuiteCatalog.bags.rules[key].hidden, key .. " shows on WoW Forever")
    end
end

---------------------------------------------------------------- the bank panel
-- The color texture the bank panel paints, as 8-bit channels and alpha.
local function PanelColor(W)
    local color = assert(W.P.BankInventory.background.color, "the bank panel has no color")
    local r, g, b = Bytes(color[1], color[2], color[3])
    return r, g, b, color[4]
end
local function OpenBank(config)
    local W = H.New(root, { config = config })
    W.sizes[0], W.sizes[6] = 4, 6
    W.bankTabs[Enum.BankType.Character] = { { ID = 6, name = "Bank tab" } }
    W.Define(10, { name = "Bread", class = 0, maxStack = 20, quality = 1 })
    W.Put(6, 1, 10, 4)
    W.Apply()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    return W
end
do
    local W = OpenBank({ bankView = 2 })
    assert(W.P.BankInventory.active, "the organised bank did not open")
    local r, g, b, a = Bytes(0.06, 0.07, 0.08)
    local red, green, blue, alpha = PanelColor(W)
    assert(red == r and green == g and blue == b and alpha == 1, "the default bank panel is not today's dark panel")
    -- Match the bag window: the bag background color, the panel stays opaque
    -- (Blizzard's slots are shown underneath), whatever the bags' opacity.
    W.S.SetMany("bags", { bankBackground = BACKGROUND.MATCH_BAGS, backgroundColor = "336699", backgroundOpacity = 40 })
    W.Settle()
    red, green, blue, alpha = PanelColor(W)
    assert(red == 0x33 and green == 0x66 and blue == 0x99 and alpha == 1,
        "the bank panel does not follow the bag background color")
    -- A look preset changes the bag color: the bank follows it.
    W.S.Set("bags", "backgroundColor", "aa5500")
    W.Settle()
    red, green, blue = PanelColor(W)
    assert(red == 0xaa and green == 0x55 and blue == 0, "the bank panel does not follow a color change")
    W.S.Set("bags", "bankBackground", BACKGROUND.DARK)
    W.Settle()
    red, green, blue, alpha = PanelColor(W)
    assert(red == r and green == g and blue == b and alpha == 1, "the dark panel did not come back")
    -- A panel made after the setting changed paints that setting.
    local fresh = OpenBank({ bankView = 2, bankBackground = BACKGROUND.MATCH_BAGS, backgroundColor = "112233" })
    red, green, blue = PanelColor(fresh)
    assert(red == 0x11 and green == 0x22 and blue == 0x33, "a new bank panel ignores the setting")
    local view = fresh.P.BankInventory
    fresh.RunScript(view.native, "OnClick")
    fresh.Settle()
    assert(not view.frame:IsShown(), "Manage bank tabs leaves the Suite inventory over the native slots")
    local native = assert(view.nativeBackground, "Bank tabs has no background")
    red, green, blue = Bytes(unpack(native.color))
    assert(native:IsShown() and native:GetParent() == fresh.BankFrame and native.color[4] == 1
        and red == 0x11 and green == 0x22 and blue == 0x33, "Bank tabs ignores the configured background")
    fresh.S.Set("bags", "backgroundColor", "cc8844")
    fresh.Settle()
    red, green, blue = Bytes(unpack(native.color))
    assert(red == 0xcc and green == 0x88 and blue == 0x44, "Bank tabs ignores a color edit while open")
    fresh.Native(function() fresh.BankFrame:GetTabButton(2):Click() end)
    assert(fresh.BankFrame:GetActiveBankType() == Enum.BankType.Account and #fresh.taint == 0, "native tab click was lost")
    local panel = fresh.BankFrame.BankPanel
    local tab = CreateFrame("Button", nil, panel)
    tab:SetSize(32, 32)
    tab:SetPoint("TOPLEFT", panel, "TOPRIGHT", 2, -74)
    tab:SetScript("OnClick", function() panel.selectedTabID = 13 end)
    local left = fresh.Rect(tab)
    local overlayLeft, _, overlayWidth = fresh.Rect(view.frame)
    assert(left > overlayLeft + overlayWidth, "Suite's bank panel extends over the individual bank tabs")
    fresh.Native(function() tab:Click() end)
    assert(panel.selectedTabID == 13, "the native individual bank tab cannot be selected")
    fresh.RunScript(view.modeButton, "OnClick")
    fresh.Settle()
    assert(view.frame:IsShown() and not native:IsShown(), "switching back to combined leaves the native view active")
    fresh.S.Set("bags", "bankView", 1)
    fresh.Settle()
    view.Disable()
    assert(not native:IsShown() and not view.modeButton:IsShown(), "disabling Bags leaves native bank decorations")
end

---------------------------------------------------------------- the bank window
local function Anchor(W)
    local point, relative, relativePoint, x, y = W.BankFrame:GetPoint(1)
    return point, relative, relativePoint, x, y
end
do
    local W = OpenBank({})
    local bank = W.BankFrame
    equal(bank.scale, 1, "the default bank scale")
    local point, relative, _, x, y = Anchor(W)
    assert(point == "TOPLEFT" and relative == W.UIParent and x == 20 and y == -100,
        "the default bank is not where Blizzard puts it")
    W.M:RegisterMovers()
    local mover = assert(W.movers.bank, "the bank has no Edit Mode element")
    assert(mover.xKey == "bankWindowX" and mover.yKey == "bankWindowY" and mover.point == "TOPLEFT"
        and mover.moveValues.bankWindowMoved == true and mover.resetKeys[1] == "bankWindowMoved",
        "the bank element does not write the bank position settings")
    assert(mover.getFrame() == bank and mover.isEnabled(), "the open bank is not an enabled Edit Mode element")
    -- A drag of the unmoved bank starts where Blizzard put it, in the bank's scale.
    local origin = { bankWindowX = 0, bankWindowY = 0 }
    mover.capture(origin)
    assert(Near(origin.bankWindowX, 20) and Near(origin.bankWindowY, -100), "the drag starts away from the bank")

    -- The size: set before the panel pass reads it, so the corner stays put.
    local passes = W.panelPasses
    W.S.Set("bags", "bankWindowScale", 1.25)
    equal(bank.scale, 1.25, "bankWindowScale did not scale the bank")
    assert(W.panelPasses == passes + 1, "an open bank was not anchored again in its new scale")
    point, relative, _, x, y = Anchor(W)
    assert(point == "TOPLEFT" and Near(x, 20 / 1.25) and Near(y, -100 / 1.25), "the scaled bank left its corner")
    origin = {}
    mover.capture(origin)
    assert(Near(origin.bankWindowX, 16) and Near(origin.bankWindowY, -80), "the drag start ignores the bank's scale")
    -- The Edit Mode popup resizes it too.
    local size = assert(mover.extraControls[1], "the bank element has no size control")
    equal(size.get(), 125, "the size control reads the bank scale")
    assert(size.set(110) and Near(bank.scale, 1.1), "the size control did not scale the bank")
    W.S.Set("bags", "bankWindowScale", 1)

    -- The custom position: kept through every later panel pass and every show.
    W.S.SetMany("bags", { bankWindowMoved = true, bankWindowX = 300, bankWindowY = -50 })
    point, relative, _, x, y = Anchor(W)
    assert(point == "TOPLEFT" and relative == W.UIParent and x == 300 and y == -50, "the bank did not move")
    W.Native(function() UpdateUIPanelPositions() end)
    _, _, _, x, y = Anchor(W)
    assert(x == 300 and y == -50, "another panel's pass moved the bank back")
    W.CloseBank()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    _, _, _, x, y = Anchor(W)
    assert(x == 300 and y == -50, "the bank opened away from its position")
    -- A pass for another panel leaves a closed bank alone.
    W.CloseBank()
    bank:ClearAllPoints()
    W.Native(function() UpdateUIPanelPositions() end)
    equal(bank:GetNumPoints(), 0, "a pass for another panel anchored the closed bank")
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    -- Edit Mode lists the bank while it is open.
    local refreshes = 0
    W.S.RefreshOwnedMovers = function(id) if id == "bags" then refreshes = refreshes + 1 end end
    assert(not W.S.editMode, "the bank test already entered Edit Mode")
    W.CloseBank()
    assert(refreshes == 0, "closing the bank refreshed movers outside Edit Mode")
    W.S.editMode = true
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    refreshes = 0
    W.CloseBank()
    assert(refreshes > 0 and not mover.isEnabled(), "Edit Mode still lists the closed bank")
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    assert(mover.isEnabled(), "Edit Mode does not list the open bank")
    W.S.editMode = false

    -- Reset position: the panel manager's place again.
    W.S.Set("bags", "bankWindowMoved", false)
    _, _, _, x, y = Anchor(W)
    assert(x == 20 and y == -100, "Reset position did not hand the bank back to Blizzard")
    -- Closed after a reset, or never opened: the place it opens at, not its last points.
    W.S.SetMany("bags", { bankWindowScale = 1.25, bankWindowMoved = true, bankWindowX = 300, bankWindowY = -50 })
    W.CloseBank()
    W.S.Set("bags", "bankWindowMoved", false)
    origin = {}
    mover.capture(origin)
    assert(Near(origin.bankWindowX, 16) and Near(origin.bankWindowY, -80), "the closed bank starts from its old points")
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    -- Turning the module off hands the size back too.
    W.S.SetMany("bags", { bankWindowScale = 1.4, bankWindowMoved = true, bankWindowX = 5, bankWindowY = -5 })
    equal(bank.scale, 1.4, "the bank scale before the module stops")
    W.OpenBags()
    W.Settle()
    W.config.enabled = false
    W.Apply()
    equal(bank.scale, 1, "disabling Bags kept the bank scale")
    _, _, _, x, y = Anchor(W)
    assert(Near(x, 20) and Near(y, -100), "disabling Bags kept the bank position")
end

---------------------------------------------------------------- closed bag windows
-- A closed bag has stale points or none: its drag and its X/Y fields start where it opens.
for _, client in ipairs({ "Mainline", "Forever" }) do
    for _, panel in ipairs({ true, false }) do
        local W = H.New(root, { client = client, catalogPresentation = panel })
        W.sizes[0], W.sizes[5] = 4, 6
        W.Apply()
        W.M:RegisterMovers()
        assert(W.P.BagPresentation.IsPanel(W.config) == panel, "the fixture's window style")
        EditModeUtil.GetRightActionBarWidth = function() return 50 end
        local x, y = panel and -12 or -60, panel and 12 or 85
        local function Starts(element, prefix, expectedX, expectedY, when)
            local origin = { [prefix .. "X"] = 0, [prefix .. "Y"] = 0 }
            W.movers[element].capture(origin)
            assert(Near(origin[prefix .. "X"], expectedX) and Near(origin[prefix .. "Y"], expectedY),
                ("%s %s: %s %s starts at %s, %s"):format(client, tostring(panel), when, element, origin[prefix .. "X"], origin[prefix .. "Y"]))
        end
        Starts("combined", "window", x, y, "never opened")
        Starts("reagent", "reagentWindow", -60, 85, "never opened")
        W.S.SetMany("bags", { windowMoved = true, windowX = -300, windowY = 200 })
        W.OpenBags()
        W.Settle()
        W.CloseBags()
        W.Settle()
        W.S.Set("bags", "windowMoved", false)
        Starts("combined", "window", x, y, "closed")
    end
end

---------------------------------------------------------------- WoW Forever
do
    local W = H.New(root, { client = "Forever" })
    W.Apply()
    W.M:RegisterMovers()
    assert(W.NS.Client.isForever and W.P.BankWindow == nil and not (W.movers and W.movers.bank),
        "the Retail bank window must not load on WoW Forever")
end

---------------------------------------------------------------- the preview
-- The bank tab previews the bank panel: its color, always opaque.
do
    local config = { font = "", itemCountSize = 12, inventoryColumns = 12, inventoryView = 1, bankView = 1, showItemLevel = true,
        windowScale = 1, showBankItemLevel = true, bankBackground = BACKGROUND.DARK, backgroundColor = "336699",
        backgroundOpacity = 50, accentColor = "ff8800" }
    local painted
    local S = { Config = function() return config end,
        -- The Suite core's caption painter (MSUF_Suite/Core/WindowCaption.lua).
        WindowCaption = { Dress = function(cell, kind) cell.caption = { kind = kind } end,
            SetKind = function(cell, kind) cell.caption.kind = kind end },
        SetFont = function() end, ResolveFont = function() end, GlobalFontPath = function() return "Global.ttf" end,
        FontRevision = 0, ReadableValues = function() return false end,
        BagsPreviewFinanceText = function(c) return c.showGoldHistory and "Gold history" or "" end,
        BagsNewPreview = function() return { width = 700, items = {
            {itemID=1,icon=135274,itemLevel=450,count=1,quality=4}},
            model = {lineCount=2}, config = { inventoryColumns = 12 } } end,
        BagsPaintPreviewSlot = function() end,
        BagsPreviewLayout = function() return {} end,
        BagsReagentMerged = function() return true end,
        BagsPreviewIsPanel = function() return false end,
        BagsFitPreviewRows = function() end,
        BagsPreviewScale = function() return 1 end,
        BagsPreviewGeometry = function(g)
            g.width, g.height, g.rows, g.top, g.sidebar, g.panel, g.bottom = 620, 360, 5, 122, 12, false, 74
        end,
        BagsPaintPreviewTool = function() end,
        BagsPaintPreviewWindow = function(_, look) painted = { look.backgroundColor, look.backgroundOpacity,
            look.accentColor } end,
        BagsStylePreviewLabel = function() end, BagsStyleText = function() end }
    local methods = {}
    local function Noop() end
    local function Region() return setmetatable({slotEdges=false}, { __index = function(_, key) return methods[key] or Noop end }) end
    function methods:CreateTexture() return Region() end
    function methods:CreateFontString() return Region() end
    function methods:GetStringHeight() return 14 end
    function methods:GetHeight() return 304 end
    function methods:GetFrameLevel() return 1 end
    local paint
    local shape = { Revision = function() return 0 end }
    local P = { S = S, Suite = setmetatable({ ResolveFont = function() end, Shape = shape }, { __index = catalog }), Tr = function(text) return text end,
        SetTranslatedText = Noop,
        M = { AddTooltip = function(owner, title, description) owner.tooltip = { title, description } end },
        StylePreviewFont = Noop, MenuWorkspace = { FitHeader = Noop },
        Text = Region, T = { colors = { text = { 1, 1, 1 } } }, HM = { SkipHistoryCheckpoint = Noop },
        catalog = { bags = { rules = rules } } }
    C_Item = { GetItemQualityColor = function() return 1, 1, 1 end }
    assert(loadfile(root .. "/MSUF_Suite_Options/Menu/DropdownPreview.lua"))("MSUF_Suite_Options", P)
    assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewCanvas.lua"))("MSUF_Suite_Options", P)
    P.PreviewCanvas.Watch = function(_, fn) paint = fn end
    for _, file in ipairs({ "BagsPreview", "BagsPreviewList", "BagsPreviewReagent" }) do
        assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Bags/" .. file .. ".lua"))("MSUF_Suite_Options", P)
    end
    local create = CreateFrame
    CreateFrame = function() return Region() end
    local ui = { header = Region(), width = 600, selected = "bank", Focus = Noop }
    P.BuildBagsMenuPreview(ui)
    paint()
    assert(painted[1] == "0f1214" and painted[2] == 100 and painted[3] == "ff8800",
        "the bank preview does not show the dark panel")
    config.bankBackground = BACKGROUND.MATCH_BAGS
    paint()
    assert(painted[1] == "336699" and painted[2] == 100, "the bank preview does not follow the bag background color")
    ui.selected = "appearance"
    paint()
    assert(painted[1] == "336699" and painted[2] == 50, "the bag preview must keep the bag opacity")
    CreateFrame = create
end

---------------------------------------------------------------- the options page
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local P, S, Suite = F.optionsNS, F.S, F.Suite
local pageRules = P.catalog.bags.rules
-- The fixture has no combinedBags setting, which keeps Bags unavailable.
C_CVar = { GetCVar = function() return "1" end }
P.ForgetAvailability()

do
    local original = Suite.Client.IsAddOnLoaded
    assert(S.Availability("bags"), "harness: Bags is unavailable without a conflict")
    for _, name in ipairs({ "Baganator", "Combuctor", "LiteBag", "Bagnonium" }) do
        Suite.Client.IsAddOnLoaded = function(addon)
            return addon == name or (name == "Bagnonium" and addon == "BagBrother") or original(addon)
        end
        local ok, why = S.Availability("bags")
        equal(ok, false, name .. " does not switch Bags off")
        equal(why, "Managed by " .. name, name .. " status")
    end
    Suite.Client.IsAddOnLoaded = function(addon) return addon == "BagBrother" or original(addon) end
    assert(S.Availability("bags"), "BagBrother alone must leave Bags available")
    Suite.Client.IsAddOnLoaded = original
end

-- Both clients can recolor the Suite bank. Retail also owns its stored window geometry.
do
    local ctx = { key = "suite_bags", width = 720, refreshers = {}, widgets = {}, sections = {},
        pageItems = {}, entry = { sections = {} } }
    F.SetCurrent(ctx)
    F.M.pages.suite_bags.build(ctx)
    -- The page is the editor shell (pattern v2): the Bank part holds the bank window's
    -- background; its size and position are edited in the preview (never sliders).
    local registry = assert(P.EditorRegistry.Get("bags"), "the Bags page has no editor registry")
    local bankPart = registry.PartOf("bankBackground")
    equal(bankPart and bankPart.key, "bank", "the Bank part is available for its background")
    for _, key in ipairs({ "bankWindowX", "bankWindowY" }) do
        local record = registry.Setting(key)
        equal(record ~= nil and registry.PreviewEdited(record) and registry.PartOf(key) == bankPart, true,
            key .. " is edited on the Bank part in the preview")
    end
    -- The bank's size has a frame in the preview (owner rule 3): its grip on the bank sample and
    -- the selection bar edit it, never an inspector control; it stays on the Bank part.
    local scale = registry.Setting("bankWindowScale")
    equal(scale ~= nil and registry.PreviewEdited(scale) and registry.PartOf("bankWindowScale") == bankPart, true,
        "bankWindowScale is edited on the Bank part in the preview")
    local visible = P.SectionRules("bags", "bankWindow", function(rule) return not rule.hidden end)
    local keys = {}
    for _, rule in ipairs(visible) do keys[rule.key] = true end
    equal(keys.bankBackground, true, "bank background is adjustable")
    equal(#visible, Suite.Client.isForever and 1 or 5, "visible bank settings for this client")
    for _, key in ipairs({ "bankWindowScale", "bankWindowMoved", "bankWindowX", "bankWindowY" }) do
        equal(keys[key] == true, not Suite.Client.isForever, key .. " belongs to Retail's bank window")
    end
end

------------------------------------------------ greyed outside the Categories view
do
    local VIEW, BANK_VIEW = Suite.BagsView, Suite.BagsBankView
    local config = S.Config("bags")
    config.enabled = true
    config.windowPresentation = Suite.BagsPresentation.WINDOW
    local function Usable(key) return P.RuleEnabled("bags", pageRules[key]) end
    do
        local collect, rows, byKey = nil, {}, {}
        local register = F.M.RegisterOutlineOverviewProvider
        F.M.RegisterOutlineOverviewProvider = function(id, fn) if id == "suite" then collect = fn end end
        assert(loadfile(root .. "/MSUF_Suite_Options/Menu/OutlineOverview.lua"))("MSUF_Suite_Options", P)
        F.M.RegisterOutlineOverviewProvider = register
        collect(rows)
        for _, row in ipairs(rows) do if row.batchGroup == "suite.bags" then byKey[row.widthKey] = row end end
        local backpack = assert(byKey.backpackBorderWidth)
        assert(Usable("backpackBorderWidth") and byKey.slotBorderWidth.batch() and byKey.emptySlotBorderWidth.batch())
        assert(not backpack.widthEnabled() and not backpack.batch(), "default backpack included in outline changes")
        config.backpackBorderStyle = Suite.BagsBorderStyle.CUSTOM
        assert(backpack.widthEnabled() and backpack.batch(), "custom backpack excluded from outline changes")
        config.backpackBorderStyle = Suite.BagsBorderStyle.DEFAULT
        assert(not backpack.widthEnabled() and not backpack.batch())
    end
    local function Reason(key)
        local ok, why = P.RuleEnabled("bags", pageRules[key], nil, true)
        equal(ok, false, key .. " is not greyed")
        return why
    end
    -- Every Categories-only setting: the built-in categories (the optional ones
    -- too, whatever a later package adds to that section) and the grouping.
    local shared, bagsOnly = { "groupEquipmentSets", "hideEmptyCategories" },
        { "groupEquipmentSlots", "groupExpansions", "groupReagentTypes" }
    for _, rule in ipairs(P.SectionRules("bags", "categories")) do shared[#shared + 1] = rule.key end
    for _, key in ipairs({ "category_professionGear", "category_collectibles", "category_containers" }) do
        local listed = false
        for _, name in ipairs(shared) do listed = listed or name == key end
        assert(listed, key .. " is not in the categories section")
    end
    local always = { "sortMode", "compactGroups", "hideEmptySlots", "mergeStacks", "showFreeSlots",
        "showUpgradeMarker", "inventoryColumns", "showEquipmentSetNames", "bankBackground", "bankWindowScale" }

    local function Check(view, bankView, expectShared, expectBagsOnly, label)
        config.inventoryView, config.bankView = view, bankView
        local stored = {}
        for _, key in ipairs(shared) do stored[key] = P.Get("bags", key) end
        for _, key in ipairs(shared) do
            equal(Usable(key), expectShared, label .. ": " .. key)
            equal(P.Get("bags", key), stored[key], key .. " lost its value")
        end
        for _, key in ipairs(bagsOnly) do equal(Usable(key), expectBagsOnly, label .. ": " .. key) end
        for _, key in ipairs(always) do assert(Usable(key), label .. ": " .. key .. " is greyed") end
        for _, key in ipairs({ "bankGroupExpansions", "bankGroupEquipmentSlots", "bankGroupReagentTypes" }) do
            equal(Usable(key), bankView == BANK_VIEW.CATEGORIES, label .. ": " .. key)
        end
    end
    config.windowPresentation = Suite.BagsPresentation.PANEL
    config.inventoryView = VIEW.CATEGORIES
    equal(Usable("compactGroups"), false, "active side panel must use vertical groups")
    config.inventoryView, config.bankView = VIEW.BLIZZARD_GRID, BANK_VIEW.CATEGORIES
    equal(Usable("compactGroups"), true, "native bags leave the bank grouping setting available")
    config.windowPresentation = Suite.BagsPresentation.WINDOW
    -- The bags' Categories view turns everything on.
    Check(VIEW.CATEGORIES, BANK_VIEW.TABS, true, true, "Categories")
    Check(VIEW.CATEGORIES, BANK_VIEW.CATEGORIES, true, true, "Categories and bank categories")
    -- Any other view greys them (the bank's tabs and combined views do not read them).
    for _, view in ipairs({ VIEW.ALL, VIEW.BY_BAG, VIEW.BLIZZARD_GRID }) do
        for _, bankView in ipairs({ BANK_VIEW.TABS, BANK_VIEW.CHARACTER, BANK_VIEW.WARBANK }) do
            Check(view, bankView, false, false, "view " .. view .. ", bank view " .. bankView)
        end
    end
    -- The bank's category view reads the category switches, the set grouping
    -- and the empty-category hiding too; it has its own twins of the other
    -- grouping options.
    for _, view in ipairs({ VIEW.ALL, VIEW.BY_BAG, VIEW.BLIZZARD_GRID }) do
        Check(view, BANK_VIEW.CATEGORIES, true, false, "bank categories with view " .. view)
    end
    -- The reasons name the setting to change.
    config.inventoryView, config.bankView = VIEW.ALL, BANK_VIEW.TABS
    equal(Reason("category_junk"),
        'Choose Categories for "Default inventory view" or Bank categories for "Default bank view".',
        "category reason")
    equal(Reason("groupExpansions"), 'Choose Categories for "Default inventory view".', "grouping reason")
    -- Forever's bank categories use the same settings.
    local isForever = Suite.Client.isForever
    Suite.Client.isForever = true
    config.bankView = BANK_VIEW.CATEGORIES
    equal(Usable("category_junk"), true, "Forever: category_junk follows the bank view")
    Suite.Client.isForever = isForever
    config.inventoryView, config.bankView = rules.inventoryView.default, rules.bankView.default
end
print("bags audit: conflicts, bank panel color, bank size and position, Categories-only greying passed")
