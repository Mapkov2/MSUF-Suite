-- The menu keeps one copy of a page per window size: Maximize builds a second Data Bars page and Restore shows the first
-- one again without building it. The bar tabs, "+" and the preview drive the copy on screen, and that copy opens on the
-- tab and the view the other one was left on. Showing the same copy again repaints nothing extra.
-- Real host 8.0 menu with its own window button, real core and options, both clients.
-- usage: lua suite_datatexts_window_copy_contract.lua <root>
local root = assert(arg[1], "suite root required"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local PAGE = "suite_dataTexts"

local function InstallWidgets(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness", "SetTextHeight", "SetPointsOffset", "ClearTextureSlice",
        "AddMaskTexture", "RemoveMaskTexture", "SetVertexOffset", "SetGradient", "SetTextureSliceMargins", "SetTextureSliceMode",
        "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetPropagateKeyboardInput", "SetMaxBytes" }) do
        methods[name] = methods[name] or function() end
    end
    methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
    methods.CreateMaskTexture = function(self) return self:CreateTexture() end
    methods.IsOwned = methods.IsOwned or function(self, owner) return owner ~= nil and self.owner == owner end
end
-- As in the client, Show and Hide run OnShow and OnHide on every frame whose visibility they change.
local function InstallVisibility(methods)
    methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    local function Below(frame, script)
        MenuWorld.FireScript(frame, script)
        for _, child in ipairs({ frame:GetChildren() }) do if child:IsShown() then Below(child, script) end end
    end
    methods.Show = function(self)
        local was = self:IsVisible()
        self.shown = true
        if not was and self.scripts and self:IsVisible() then Below(self, "OnShow") end
    end
    methods.Hide = function(self)
        local was = self:IsVisible()
        self.shown = false
        if was and self.scripts then Below(self, "OnHide") end
    end
    methods.SetShown = function(self, shown) if shown then self:Show() else self:Hide() end end
end

local function Open(flavor)
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallWidgets })
    local env, M, P, combat = mw.env, mw.M, {}, false
    env.InCombatLockdown, env.UnitAffectingCombat = function() return combat end, function() return combat end
    env.IsShiftKeyDown, env.IsControlKeyDown = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() end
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
    local function Load(addon, namespace)
        local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
        local source = file:read("*a")
        file:close()
        for line in source:gmatch("[^\r\n]+") do
            if line:sub(1, 1) ~= "#" then
                local ok, message = mw.world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, tostring(message))
            end
        end
    end
    Load("MSUF_Suite", {})
    assert(env.MSUFSuite.Database.Initialize(nil))
    Support.InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    InstallVisibility(mw.world.widgets.Methods)
    local X = { P = P, M = M }
    function X.Combat(on) combat = on end
    function X.Page(page)
        assert(M.SelectPage(page))
        mw:RunTimers(1000)
    end
    X.Page(PAGE)
    local mod = assert(P.EditorRegistry.Modules().dataTexts)
    X.mod = mod
    -- The client sizes the page's body by its anchors, which the fixture does not resolve.
    local function Size(width, height)
        mod.nav.ui.body:SetSize(width, height)
        mod.nav.ui:Layout()
        mw:RunTimers(1000)
    end
    Size(1340, 680)
    -- The title bar's button, which maximizes the window or restores a maximized one.
    function X.Window(state)
        MenuWorld.FireScript(M.frame.maximizeButton, "OnClick", "LeftButton")
        local driver = M.frame._msuf2WindowLayoutDriver
        local tick = driver and driver:GetScript("OnUpdate")
        if tick then tick(driver, 1) end
        mw:RunTimers(1000)
        assert(M.frame._msuf2WindowState == state and M.activeKey == PAGE, "fixture: the window did not become " .. state)
        if state == "maximized" then Size(1800, 900) end
        return mod.nav.ui
    end
    function X.Click(button)
        assert(button and button:IsVisible() and button:IsEnabled(), flavor .. ": a button of the page cannot be clicked")
        MenuWorld.FireScript(button, "OnClick", "LeftButton")
        mw:RunTimers(1000)
    end
    function X.Tab(scope)
        for _, button in ipairs(mod.nav.ui.selector.buttons) do
            if button._msuf2Value == scope then return X.Click(button) end
        end
        error("fixture: no tab " .. scope)
    end
    function X.Expect(message, ui, scope, view)
        local marked, shown
        for _, button in ipairs(ui.selector.buttons) do if button._msuf2Active then marked = button._msuf2Value end end
        if ui.dataTextLooks.frame:IsVisible() then shown = "looks" end
        if ui.elementPanel:IsVisible() and ui.inspector:IsVisible() then shown = (shown or "") .. "settings" end
        local seen = ("tab %s, %s, preview of bar %s"):format(tostring(marked), tostring(shown), tostring(ui.preview.bar))
        local bar = scope:match("%d+")
        assert(marked == scope and shown == view and (not bar or ui.preview.bar == tonumber(bar)),
            flavor .. ": " .. message .. ": " .. seen)
        if view == "settings" then
            local old = mod.rows.Changed
            mod.rows.Changed = function() return true end
            local changed = mod.inspector.ChangedKeys(ui.inspector.part, ui.inspector.kind, ui)
            mod.rows.Changed = old
            assert(ui.inspector.part and #changed > 0, message .. ": reset has no fields before the next paint")
        end
        assert(not bar or ui.inspector.kind == scope, flavor .. ": " .. message .. ": the settings are of " .. tostring(ui.inspector.kind))
    end
    return X
end

local function Run(flavor)
    local X = Open(flavor)
    local mod, P = X.mod, X.P
    local normal = mod.nav.ui
    X.Expect("the page opens on the looks", normal, "allBars", "looks")

    -- "+" and the tabs after Maximize and Restore.
    local large = X.Window("maximized")
    assert(large ~= normal, "fixture: the maximized window has no page copy of its own")
    assert(X.Window("normal") == normal and normal.body:IsVisible(), "fixture: Restore built the page again")
    X.Click(normal.topActions.addBar)
    assert(mod.overlay.IsOpen() and mod.overlay.frame:IsVisible(), flavor .. ": + opened its gallery in the hidden copy")
    X.Click(mod.overlay.frame.back)
    X.Expect("the gallery closed", normal, "allBars", "looks")
    X.Tab("bar1")
    X.Expect("Bar 1 picked after Restore", normal, "bar1", "settings")

    -- The other copy's tab: a place picked here is dropped where the new tab has none.
    assert(mod.nav.SelectPart("place1"))
    X.Window("maximized")
    X.Expect("Maximize", large, "bar1", "settings")
    X.Tab("bar2")
    X.Window("normal")
    X.Expect("Bar 2 picked in the maximized window", normal, "bar2", "settings")
    X.Tab("bar1")
    X.Expect("back to Bar 1", normal, "bar1", "settings")
    assert(mod.nav.SelectPart("place1") and normal.inspectedKey == "place1")
    X.Window("maximized")
    X.Tab("allBars")
    X.Window("normal")
    X.Expect("All bars picked in the maximized window", normal, "allBars", "looks")
    X.Window("maximized")
    X.Click(large.dataTextLooks.wide)
    X.Expect("the shared settings", large, "allBars", "settings")
    X.Window("normal")
    X.Expect("the shared settings opened in the maximized window", normal, "allBars", "settings")
    assert(not normal.inspectedKey, flavor .. ": All bars kept the place of a bar: " .. tostring(normal.inspectedKey))

    -- A window restored in combat shows the right copy; its controls work once combat ends.
    X.Window("maximized")
    X.Tab("bar1")
    X.Combat(true)
    X.Window("normal")
    X.Combat(false)
    X.Tab("bar2")
    X.Expect("Bar 2 picked after a Restore in combat", normal, "bar2", "settings")

    -- The same copy comes back from another page as it was left.
    local onScope, scopes = mod.adapter.OnScope, 0
    mod.adapter.OnScope = function(...)
        scopes = scopes + 1
        return onScope(...)
    end
    X.Page("suite_bags")
    X.Page(PAGE)
    mod.adapter.OnScope = onScope
    X.Expect("back from another page", normal, "bar2", "settings")
    assert(scopes == 0, flavor .. ": showing the same copy again repainted its tab")
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do Run(flavor) end
print("OK: the Data Bars page drives the copy on screen on Retail and Forever")
