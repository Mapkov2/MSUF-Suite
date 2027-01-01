-- The settings column of an editor page after it was hidden: another page and back, the menu closed and opened, and
-- Maximize or Restore, which show another copy of the page. It answers for the part and the scope on screen at once:
-- the header's Reset asks and follows the next change, and every row edits the picked bar or window. Behind the Looks
-- tab the column misses writes: its rows show them when it comes back. Another tab's row brings its own hint line.
-- The header's "Turn on ..." link names the switch it turns on, not the home on screen.
-- Real host 8.0 menu, real core and options, both clients; the order in which a parent and its children hear OnShow
-- does not matter.
-- usage: lua suite_editor_column_return_contract.lua <root>
local root = assert(arg[1], "suite root required"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"

-- As in the client, Show and Hide run OnShow and OnHide on every frame whose visibility they change.
local function InstallVisibility(F, order)
    local methods = F.world.widgets.Methods
    local function Below(frame, script)
        if order.parentFirst then F.MenuWorld.FireScript(frame, script) end
        for _, child in ipairs({ frame:GetChildren() }) do if child:IsShown() then Below(child, script) end end
        if not order.parentFirst then F.MenuWorld.FireScript(frame, script) end
    end
    local function Switch(self, shown)
        local was = self:IsVisible()
        self.shown = shown
        if was ~= self:IsVisible() and self.scripts then Below(self, shown and "OnShow" or "OnHide") end
    end
    methods.Show = function(self) Switch(self, true) end
    methods.Hide = function(self) Switch(self, false) end
    methods.SetShown = function(self, shown) Switch(self, shown and true or false) end
    -- The fixture's window fires its own scripts; it takes the client's rule too.
    for _, name in ipairs({ "Show", "Hide", "SetShown" }) do F.M.frame[name] = nil end
end

local function Open(flavor)
    local saved = arg
    arg = { root, flavor, host, "fixture" }
    local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
    arg = saved
    local methods, X = F.world.widgets.Methods, { P = F.P, M = F.M, order = {} }
    for _, name in ipairs({ "SetDrawBling", "SetMotionScriptsWhileDisabled", "SetReverse", "SetHideCountdownNumbers" }) do
        methods[name] = methods[name] or function() end
    end
    methods.GetCountdownFontString = function(self)
        self.countdownText = self.countdownText or self:CreateFontString()
        return self.countdownText
    end
    F.env.GameTooltip.IsOwned = function() return false end
    InstallVisibility(F, X.order)
    local P, M = F.P, F.M
    local confirm, asked = P.Confirm, false
    P.Confirm = function(...)
        asked = true
        return confirm(...)
    end
    function X.Run() F.mw:RunTimers(1000) end
    -- The client sizes the page's body by its anchors, which the fixture does not resolve.
    function X.Page(page, id)
        assert(M.SelectPage(page))
        X.Run()
        local mod = P.EditorRegistry.Module(id)
        if mod.nav.ui.body:GetWidth() < 1000 then
            mod.nav.ui.body:SetSize(1500, 760)
            mod.nav.ui:Layout()
        end
        return mod, mod.nav.ui
    end
    function X.Click(button)
        assert(button and button:IsVisible() and button:IsEnabled(), flavor .. ": a button of the page cannot be clicked")
        F.MenuWorld.FireScript(button, "OnClick", "LeftButton")
        X.Run()
    end
    function X.Asks(ui)
        asked = false
        if ui.inspector.statusReset:IsVisible() then X.Click(ui.inspector.statusReset) end
        P.HideQuestion("editor-reset-part")
        return asked
    end
    -- The title bar's button, which maximizes the window or restores a maximized one.
    function X.Window(state)
        F.MenuWorld.FireScript(M.frame.maximizeButton, "OnClick", "LeftButton")
        local driver = M.frame._msuf2WindowLayoutDriver
        local tick = driver and driver:GetScript("OnUpdate")
        if tick then tick(driver, 1) end
        X.Run()
        assert(M.frame._msuf2WindowState == state, flavor .. ": fixture: the window did not become " .. state)
    end
    function X.Expect(ok, message)
        if not ok then error(("%s, %s first: %s"):format(flavor, X.order.parentFirst and "parent" or "child", message), 2) end
    end
    return X
end

-- A changed setting's Reset on a page whose own code repaints nothing when it shows again.
local function ResetAfterReturn(X, page, id, key)
    local P, M = X.P, X.M
    P.S.Config(id).enabled = true
    local mod, ui = X.Page(page, id)
    local function Change()
        assert(P.Set(id, key, not P.Get(id, key)))
        X.Run()
    end
    local function Follows(after)
        X.Expect(ui.inspector:IsVisible() and X.Asks(ui), id .. ": the header's Reset does nothing after " .. after)
        Change()
        X.Expect(not ui.inspector.statusReset:IsShown(), id .. ": Reset stayed on an unchanged part after " .. after)
        Change()
        X.Expect(X.Asks(ui), id .. ": Reset did not come back with the next change after " .. after)
    end
    assert(mod.nav.Reveal(key, { quiet = true }))
    X.Run()
    if P.Get(id, key) == P.catalog[id].rules[key].default then Change() end
    Follows("a selection")
    assert(M.SelectPage("home"))
    X.Run()
    X.Expect(not ui.inspector:IsVisible(), "fixture: the Dashboard shows the column")
    X.Page(page, id)
    Follows("another page")
    M.HideSlashMenuAndMinibar(M.frame)
    X.Run()
    X.Expect(not ui.inspector:IsVisible(), "fixture: the closed menu shows the column")
    M.Open(page)
    X.Run()
    Follows("the menu opened again")
end

-- Maximize builds a second copy of the page and Restore shows the first again: its rows edit the tab picked meanwhile.
-- `part`: picked on the first tab, unknown to the second one.
local function RowsAfterRestore(X, page, id, first, second, part)
    local P = X.P
    P.S.Config(id).enabled = true
    if id == "damageMeter" then assert(P.SetMany(id, { windowCount = 3 })) end
    local mod, normal = X.Page(page, id)
    local function Rows(ui, scope, when)
        local panel, wrong = mod.allSettings.Current(ui), nil
        local count = 0
        for _, group in ipairs(panel.order) do
            for _, row in ipairs(group.shown or {}) do
                for _, key in ipairs(row.keys) do
                    local _, bits = mod.registry.Setting(key)
                    count = count + 1
                    if not mod.registry.HasScope(bits, scope) then wrong = wrong or key end
                end
            end
        end
        X.Expect(ui.inspector:IsVisible() and count > 0 and not wrong,
            ("%s: %s the tab is %s and a row edits %s"):format(id, when, scope, tostring(wrong)))
        X.Expect(ui.inspector.part and ui.inspector.kind == scope and mod.registry.HasScope(ui.inspector.part.applies, scope),
            ("%s: %s the column holds no part of %s"):format(id, when, scope))
    end
    mod.adapter.SetScope(first)
    X.Run()
    if part then
        assert(mod.nav.SelectPart(part) and normal.inspectedKey == part, "fixture: no part " .. part)
        X.Run()
    end
    Rows(normal, first, "before Maximize")
    X.Window("maximized")
    local _, large = X.Page(page, id)
    X.Expect(large ~= normal, "fixture: the maximized window has no page copy of its own")
    mod.adapter.SetScope(second)
    X.Run()
    Rows(large, second, "maximized")
    X.Window("normal")
    X.Expect(mod.nav.ui == normal and normal.body:IsVisible(), "fixture: Restore built the page again")
    Rows(normal, second, "after Restore")
end

-- Suite hides the fixed preview. A cached page must still follow a tab picked at the other window size.
local function ColorsAfterRestore(X)
    local M = X.M
    assert(M.SelectPage("opt_colors"))
    X.Run()
    local normal = M.cache.opt_colors
    local function Select(key)
        M.ColorsSetPainterCategory(key)
        X.Run()
    end
    local function CheckColors(group)
        local entry = M.cache.opt_colors
        local groups, suite = 0, 0
        for id, section in pairs(entry.sections) do
            local row = section._msuf2CollapsibleEntry
            if row and row.header:IsVisible() then
                if id:find("^colors_group_frames") then groups = groups + 1 end
                if id:find("^colors_suite_") then suite = suite + 1 end
            end
        end
        X.Expect(M.colorsPainterCategory == (group and "group" or "suite"), "Colors lost the selected tab")
        X.Expect(groups == (group and 5 or 0) and (suite > 0) ~= group, "Colors kept the other tab's sections")
        for _, record in ipairs(entry.pageHeaders) do
            if record.isFixedPreview then
                X.Expect(record.section:IsVisible() == group, "Colors kept the other tab's preview visibility")
                return
            end
        end
        error("Colors has no fixed preview")
    end
    Select("suite")
    CheckColors(false)
    X.Window("maximized")
    Select("group")
    CheckColors(true)
    X.Window("normal")
    X.Expect(M.cache.opt_colors == normal, "fixture: Colors was not restored from the cache")
    CheckColors(true)
    X.Window("maximized")
    Select("suite")
    X.Window("normal")
    CheckColors(false)
end

-- A chip of the Looks tab writes a setting whose row the hidden column keeps.
local function RowAfterLooks(X, page, id, key)
    local P = X.P
    P.S.Config(id).enabled = true
    local mod, ui = X.Page(page, id)
    local tabs, looks = ui.selector, ui.lookPage
    assert(mod.nav.Reveal(key, { quiet = true }))
    X.Run()
    local row = assert(mod.allSettings.Current(ui).rowByKey[key], "fixture: no row of " .. key)
    local function Tab(value)
        for _, button in ipairs(tabs.buttons) do if button._msuf2Value == value then return X.Click(button) end end
    end
    local function Shows(on, when)
        X.Expect(row.frame:IsVisible() and P.Get(id, key) == on and row.widgets[1]:GetChecked() == on,
            ("%s: the row of %s does not show %s %s"):format(id, key, tostring(on), when))
    end
    local settings, on = tabs:GetValue(), P.Get(id, key)
    Shows(on, "at first")
    Tab(tabs.buttons[1]._msuf2Value)
    X.Expect(looks.active and not ui.inspector:IsVisible(), "fixture: the first tab shows no looks")
    local chip
    for _, built in ipairs(looks.rows) do
        for _, item in ipairs(built.items) do if item.item and item.item.key == key then chip = item end end
    end
    X.Click(chip)
    Tab(settings)
    Shows(not on, "after its chip on the Looks tab")
end

-- The first layout can run before the main bar paints. No write or resize should be needed to see the other bar.
local function AllDataBars(X)
    local P, M = X.P, X.M
    local cfg = P.S.Config("dataTexts")
    cfg.enabled, cfg.barIds, cfg.bar1Enabled, cfg.bar2Enabled = true, "1,2", true, true
    cfg.bar2Slot1 = P.Suite.DataTextSourceIndex.clock
    for _, visit in ipairs({ "on first show", "after return" }) do
        local _, ui = X.Page("suite_dataTexts", "dataTexts")
        local view = ui.preview
        X.Expect(ui.dataTextLooks.active and view.sample:IsVisible() and view.mainName:IsVisible()
            and view.strips[1] and view.strips[1]:IsVisible() and view.strips[1].bar ~= view.bar,
            "All data bars lost a bar " .. visit)
        assert(M.SelectPage("home"))
        X.Run()
    end
end

-- "Stacking and distance" and "Visibility rules" stand on every plate type's tab; the line under each names its plates.
local function HintsPerTab(X)
    local mod, ui = X.Page("suite_nameplates", "nameplates")
    local function Hints(scope, key)
        mod.adapter.SetScope(scope)
        assert(mod.nav.Reveal(key, { kind = scope, quiet = true }))
        mod.overlay.Close()
        X.Run()
        local row = mod.allSettings.Current(ui).rowByKey[key]
        local text = mod.registry.Hint(row.spec.record.hint)
        local shown = row.hint and row.hint:GetText() or nil
        X.Expect(shown == (text and X.P.Tr(text)), ("nameplates: the row of %s on the %s tab says %s"):format(key, scope, tostring(shown)))
        return row
    end
    local enemy = Hints("enemy", "plateStackEnemy")
    X.Expect(Hints("friendly", "plateStackFriendly") ~= enemy and Hints("neutral", "plateStackEnemy") == enemy,
        "nameplates: the tabs do not share the rows of one hint")
    Hints("enemy", "plateEnemyMinions")
    Hints("neutral", "plateOffscreen")
end

-- "Rows and size" has no switch: its part is the bar, whose own switch the link turns on. Keybind has its own.
local function LinkNamesSwitch(X)
    local P = X.P
    local mod, ui = X.Page("suite_actionbars", "actionbars")
    local key, link = "bar3Visibility", ui.inspector.reason
    local function Turn(on) assert(mod.rows.SetPresence(mod.registry.Part("actionBar"), "bar3", on) ~= false) X.Run() end
    local function Says(partKey, name)
        assert(mod.nav.SelectPart(partKey, { kind = "bar3" }))
        X.Run()
        X.Expect(link:IsVisible() and link.text:GetText() == P.StatusLine("turnOn", P.Tr(name)),
            ("actionbars: the link of %s says %s"):format(partKey, tostring(link.text:GetText())))
    end
    mod.adapter.SetScope("bar3")
    Turn(false)
    local off = P.Get("actionbars", key)
    Says("actionBar", "Whole action bar")
    Says("keybind", "Whole action bar")
    X.Click(link)
    X.Expect(P.Get("actionbars", key) ~= off, "actionbars: the link did not turn the bar on")
    assert(mod.rows.SetPresence(mod.registry.Part("keybind"), "bar3", false) ~= false)
    X.Run()
    Says("keybind", "Keybind")
    assert(mod.rows.SetPresence(mod.registry.Part("leftEndcap"), "bar3", false) ~= false)
    X.Run()
    Says("leftEndcap", mod.registry.Label("leftEndcap", "bar3"))
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local X = Open(flavor)
    for _, parentFirst in ipairs({ false, true }) do
        X.order.parentFirst = parentFirst
        ColorsAfterRestore(X)
        ResetAfterReturn(X, "suite_bags", "bags", "autoSizeWindow")
        RowsAfterRestore(X, "suite_damageMeter", "damageMeter", "w1", "w2")
        RowsAfterRestore(X, "suite_actionbars", "actionbars", "bar1", "bar3", "pageArrows")
        RowAfterLooks(X, "suite_chat", "chat", "shortenChannels")
        AllDataBars(X)
    end
    HintsPerTab(X)
    LinkNamesSwitch(X)
end
print("OK: the settings column answers for the part, the scope and the values on screen whenever it shows again")
