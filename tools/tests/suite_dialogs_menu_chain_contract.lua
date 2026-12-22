-- A row of a Suite menu may open the next Suite menu, also at the button the first one hangs on, as with Blizzard's
-- menus (Blizzard_Menu/Menu.lua OpenMenuInternal: the old menu closes first, its picked row answers nobody then).
-- Real host 8.0, core, options and shared runtime on both clients: Nameplates > Reset > Layout templates, a part of
-- the "Select" list of overlapping preview parts, and the bag sort lists of Forever's Gamepad UI. What a row does
-- otherwise stays: a checkbox keeps its menu, a plain or failing row and a second click on the button close it.
-- usage: lua suite_dialogs_menu_chain_contract.lua <root>
local root = assert(arg[1], "suite root required"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")

local function World(flavor)
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true })
    local env, world = mw.env, mw.world
    local methods = world.widgets.Methods
    methods.CreateMaskTexture = function(self) return self:CreateTexture() end
    methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
    for _, name in ipairs({ "AddMaskTexture", "RemoveMaskTexture", "SetGradient", "SetPropagateKeyboardInput", "ClearTextureSlice",
        "SetTextureSliceMargins", "SetTextureSliceMode", "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetTextHeight",
        "SetPointsOffset", "SetVertexOffset" }) do
        methods[name] = methods[name] or function() end
    end
    local function No() return false end
    env.InCombatLockdown, env.UnitAffectingCombat = No, No
    env.IsShiftKeyDown, env.IsControlKeyDown, env.IsModifierKeyDown = No, No, No
    env.GetCurrentKeyBoardFocus = function() end
    -- The client reports a callback's error and returns nothing.
    local errors = {}
    env.securecallfunction = function(callback, ...)
        local result = { pcall(callback, ...) }
        if result[1] then return unpack(result, 2, table.maxn(result)) end
        errors[#errors + 1] = tostring(result[2])
    end
    env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Specialization" end }
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        IsAddOnLoaded = function(name) return name:find("^M") ~= nil, name:find("^M") ~= nil end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    local function LoadFile(addon, line, namespace)
        local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
        assert(ok, tostring(message))
    end
    local function Load(addon, namespace)
        local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
        local source = file:read("*a")
        file:close()
        for line in source:gmatch("[^\r\n]+") do
            if line:sub(1, 1) ~= "#" then LoadFile(addon, line, namespace) end
        end
    end
    Load("MSUF_Suite", {})
    local Suite, P = env.MSUFSuite, {}
    assert(Suite.Database.Initialize(nil))
    Suite.Suite.Config("nameplates").enabled = true
    Support.InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    -- As in the client a named frame is a global.
    local runtime, create = {}, env.CreateFrame
    env.CreateFrame = function(kind, name, ...)
        local frame = create(kind, name, ...)
        if name then env[name] = frame end
        return frame
    end
    for _, file in ipairs({ "Surfaces.lua", "Runtime.lua", "Timers.lua", "ContextMenuKeys.lua", "Dialogs.lua" }) do
        LoadFile("MSUF_Suite_Modules", file, runtime)
    end
    return { flavor = flavor, mw = mw, env = env, Suite = Suite, P = P, LoadFile = LoadFile, errors = errors }
end

local function Rows(panel)
    local rows = {}
    for _, row in ipairs(panel:IsShown() and panel.rows or {}) do
        if row:IsShown() and row.entry and row.entry.element then rows[#rows + 1] = row end
    end
    return rows
end
local function Texts(panel)
    local texts = {}
    for index, row in ipairs(Rows(panel)) do texts[index] = tostring(row.entry.element.text) end
    return #texts > 0 and table.concat(texts, " | ") or "no menu"
end
local function Pick(panel, text)
    for _, row in ipairs(Rows(panel)) do
        if row.entry.element.text == text then
            assert(row:IsEnabled(), text .. " is greyed out")
            return row:GetScript("OnClick")(row, "LeftButton")
        end
    end
    error("no row " .. text .. " in: " .. Texts(panel))
end
local function Expect(W, panel, texts, message)
    assert(Texts(panel) == texts, W.flavor .. ": " .. message .. ": " .. Texts(panel))
end
local function Panel(W) return assert(W.env.MSUFSuiteStyledContextMenu, "the styled menu never opened") end

-- The Reset menu's last row opens the templates at the same button.
local function LayoutTemplates(W)
    local P, asked = W.P, 0
    -- Templates arrange the Suite's own plates; a new profile keeps Blizzard's.
    assert(P.SetMany("nameplates", { enemy = true, enemyLook = 4 }))
    assert(W.mw.M.SelectPage("suite_nameplates"))
    W.mw:RunTimers(1000)
    P.NameplatesWorkspace.Open("enemy")
    assert(#W.errors == 0, W.errors[1])
    local reset = P.NameplatesWorkspace.ui.reset
    local function Click() reset:GetScript("OnClick")(reset, "LeftButton") end
    Click()
    local menu = Texts(Panel(W))
    Click()
    Expect(W, Panel(W), "no menu", "a second click on the Reset button kept its menu")
    Click()
    Expect(W, Panel(W), menu, "a third click did not open the Reset menu again")
    Pick(Panel(W), "Layout templates")
    local templates = Texts(Panel(W))
    assert(templates:find("^Layout templates | ") and templates:find("Classic", 1, true) and templates:find("Minimal", 1, true),
        W.flavor .. ": Reset > Layout templates shows no templates: " .. templates)
    W.env.StaticPopup_ShowCustomGenericConfirmation = function() asked = asked + 1 end
    Pick(Panel(W), "Classic")
    assert(asked == 1, W.flavor .. ": picking a template asked nothing")
    Expect(W, Panel(W), "no menu", "the picked template left its menu open")
    Click()
    Expect(W, Panel(W), menu, "the Reset button lost its menu after a template was picked")
    Click()
    Expect(W, Panel(W), "no menu", "the Reset button no longer closes its menu after a template was picked")
end

-- Two preview parts under the cursor: the picked one opens its own menu, as the tooltips' health text and the
-- skinning preview's surfaces do.
local function OverlappingParts(W)
    local P, env = W.P, W.env
    local function Part(name)
        local part = env.CreateFrame("Button", nil, env.UIParent)
        part.name = name
        part.GetRect = function() return 100, 100, 50, 50 end
        part.IsMouseEnabled = function() return true end
        return part
    end
    local text, bar = Part("Text"), Part("Bar")
    local scale = text:GetEffectiveScale()
    env.GetCursorPosition = function() return 120 * scale, 120 * scale end
    assert(P.PreviewInteraction.TryOverlapPicker({ clicked = text, handles = { text, bar }, label = function(part) return part.name end,
        select = function(part)
            P.AnchoredContextMenu(part, function(_, menu) menu:CreateButton(part.name .. " font", function() end) end)
        end }), "fixture: the parts do not overlap")
    Pick(Panel(W), "Text")
    Expect(W, Panel(W), "Text font", "the part picked from the Select list did not open its menu")
    Pick(Panel(W), "Text font")
    Expect(W, Panel(W), "no menu", "a plain row kept its menu")
end

local function RowAnswers(W)
    local owner, on = W.env.CreateFrame("Button", nil, W.env.UIParent), false
    local function Open(build)
        W.P.AnchoredContextMenu(owner, function(_, menu) build(menu) end)
        return Panel(W)
    end
    local function Checks(menu)
        menu:CreateCheckbox(on and "On" or "Off", function() return on end, function() on = not on end)
    end
    local panel = Open(Checks)
    Pick(panel, "Off")
    Expect(W, panel, "On", "a checkbox did not refresh its menu")
    Open(Checks)
    Expect(W, panel, "no menu", "a click on the button after a checkbox kept the menu")
    -- An empty next menu leaves nothing behind.
    Pick(Open(function(menu) menu:CreateButton("Next", function() Open(function() end) end) end), "Next")
    Expect(W, panel, "no menu", "a row whose next menu is empty kept the old one")
    Pick(Open(function(menu) menu:CreateButton("Fails", function() error("expected") end) end), "Fails")
    Expect(W, panel, "no menu", "a failing row kept its menu")
    assert(#W.errors == 1 and W.errors[1]:find("expected", 1, true), W.flavor .. ": " .. tostring(W.errors[1]))
    Open(Checks)
    Expect(W, panel, "On", "the button lost its menu after a failing row")
    Open(Checks)
    Expect(W, panel, "no menu", "the button no longer closes its menu after a failing row")
end

-- Forever's Gamepad UI with MSUF's pad navigation: the bag filters' sort menu leads to two lists of its own.
local function PadBagSort(W)
    local env, S, NS = W.env, W.Suite.Suite, W.Suite
    env.InputUtil = { IsGamepadUIEnabled = function() return true end }
    env.MSUF_PadNavigation = { Attach = function() end, Activate = function() end, Release = function() end }
    assert(S.GamepadUI() and NS.Client.HasControllerNavigation(), "fixture: the pad list is not in use")
    env.NUM_TOTAL_BAG_FRAMES, env.NUM_BAG_FRAMES, env.BAG_NAME_BACKPACK = 5, 4, "Backpack"
    env.Enum = setmetatable({ BagIndex = { Backpack = 0 }, BagSlotFlags = { DisableAutoSort = 1 } }, { __index = env.Enum })
    env.C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end, GetBagName = function() end,
        GetContainerItemInfo = function() end, GetBackpackAutosortDisabled = function() return false end,
        GetBagSlotFlag = function() return false end }
    local bags = { NS = NS, Suite = S, SlotCache = { KEY = 1000 }, AutoSplit = {},
        BagsModule = { active = true, config = S.Config("bags"), frame = env.CreateFrame("Frame", nil, env.UIParent) },
        InventoryView = { SuiteLayout = function() return true end, TransactionOpen = function() return false end } }
    W.LoadFile("MSUF_Suite_Bags", "PhysicalSort.lua", bags)
    W.LoadFile("MSUF_Suite_Bags", "InventoryActions.lua", bags)
    local open, panel = S.ContextMenu, nil
    S.ContextMenu = function(...)
        panel = open(...) or panel
        return panel
    end
    local button = env.CreateFrame("Button", nil, env.UIParent)
    for _, name in ipairs({ "Exclude slots from custom sort", "Reserve bag slots for items" }) do
        bags.InventoryActions.SortMenu(button)
        Pick(panel, name)
        assert(Texts(panel):find("Backpack", 1, true), "Gamepad UI: " .. name .. " opened no list: " .. Texts(panel))
        panel:Hide()
    end
    S.ContextMenu = open
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local W = World(flavor)
    LayoutTemplates(W)
    OverlappingParts(W)
    RowAnswers(W)
    if flavor == "Forever" then PadBagSort(W) end
    assert(#W.errors == 1, flavor .. ": " .. tostring(W.errors[2]))
end
print("OK: a menu row opens the next Suite menu on Retail and Forever")
