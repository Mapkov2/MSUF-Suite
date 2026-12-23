-- The Experience bar's text editor on its HUD tab (Pages/HUD/HUDIndicatorPreview.lua with
-- XPBarPreviewEditor's text handles, pattern v2): a click selects a text's part in the tab's inspector (owner
-- rule 2), exact numbers live in the selection row under the preview (owner rule 3), the geometry row of the
-- part resets its position.
return function(mw, P, uiFor, settle, fireScript)
    local S, NS, M, env = P.S, P.Suite, P.M, mw.env
    local cursorX, cursorY = 400, 300
    local createFrame, frames = env.CreateFrame, 0
    env.CreateFrame = function(...) frames = frames + 1; return createFrame(...) end
    env.GetCursorPosition = function() return cursorX, cursorY end
    local keyboardFocus
    env.GetCurrentKeyBoardFocus = function() return keyboardFocus end
    env.IsShiftKeyDown, env.IsControlKeyDown = function() return false end, function() return false end
    env.BreakUpLargeNumbers = tostring
    env.Enum.SecondsFormatterInterval = { Seconds = 1 }
    env.Enum.SecondsFormatterAbbreviation = { OneLetter = 1 }
    env.C_StringUtil = { CreateSecondsFormatter = function()
        return { SetDesiredUnitCount = function() end, SetMinInterval = function() end,
            SetDefaultAbbreviation = function() end, Format = function(_, seconds) return seconds .. "s" end }
    end }
    -- As in the client, an event reaches a frame's HookScript handlers too (the stub's FireEvent calls only the
    -- base OnEvent; menu_core_world's client bindings keep hooks apart): the text editor's combat release is one.
    local FireScript = assert(loadfile(assert(arg[3]) .. "/tools/tests/menu_core_world.lua"))().FireScript
    function mw.world.widgets:FireEvent(event, ...)
        local ran = 0
        for _, frame in ipairs(self.frames) do
            local events, hooks = rawget(frame, "events"), rawget(frame, "_clientHooks")
            if events and (events[event] or events["*"]) and (frame.scripts.OnEvent or hooks and hooks.OnEvent) then
                ran = ran + 1
                FireScript(frame, "OnEvent", event, ...)
            end
        end
        return ran
    end
    local function Load(path, addon, private)
        local ok, why = mw.world:LoadFile(path, addon, private)
        assert(ok, tostring(why))
    end
    local suiteRoot = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
    local runtime = {}
    for _, name in ipairs({ "Surfaces", "Runtime" }) do
        Load(dofile(suiteRoot .. "/tools/tests/runtime_files.lua")(suiteRoot, name) .. ".lua", "MSUF_Suite_Modules", runtime)
    end
    S.instances.xpBar = nil
    local private = {}
    for _, name in ipairs({ "Bootstrap", "NativeExperienceBar", "ExperienceTrack", "ExperienceBarText", "ExperienceOptimizer",
        "ExperienceBarShape", "ExperienceBar" }) do
        Load(dofile(suiteRoot .. "/tools/tests/addon_file.lua")(suiteRoot, "MSUF_Suite_QualityOfLife", name) .. ".lua", "MSUF_Suite_QualityOfLife", private)
    end
    private.NativeExperienceBar.Sync = function() error("menu editor changed native XP visibility") end
    S.Config("xpBar").enabled = false
    -- Replacing the XP runtime needs a fresh HUD. Invalidating the visible page tags it for a
    -- rebuild on every undo, which would retire the preview handles held by this gesture test.
    assert(NS.Menu.Open("suite_qualityOfLife"))
    settle()
    M.InvalidatePage("suite_hud")
    assert(NS.Menu.Open("suite_hud"))
    assert(NS.Menu.FocusQualityOfLifeModule("xpBar"))
    settle()
    local ui = uiFor()
    local mod = assert(P.EditorRegistry.Modules().xpBar, "the Experience bar tab has no editor module")
    -- The gesture suite needs all optional text handles, including those
    -- normally available only in the tooltip.
    local xp = S.Config("xpBar")
    xp.showSession, xp.showRate, xp.showETA, xp.showLevelTime = true, true, true, true
    -- The world does not run visibility scripts down the tree: the stage's OnShow (its combat events, a
    -- paint) runs here as the client runs it once the tab shows.
    ui.stage:Show()
    FireScript(ui.stage, "OnShow")
    ui.Paint()
    local function Config() return S.Config("xpBar") end
    local optimizerRule = NS.SuiteCatalog.xpBar.rules.foreverOptimizer
    assert(optimizerRule.default == false and optimizerRule.hidden == not NS.Client.isForever)
    if NS.Client.isForever then
        -- The search row's exact target: the tab's section of the setting's part (EditorNav.SearchTarget).
        local optimizerSection = mod.nav.SearchTarget(optimizerRule)
        local optimizerTarget = { pageKey = "suite_hud", sectionId = optimizerSection,
            settingKey = "msufsuite.xpBar.foreverOptimizer", suiteModuleId = "xpBar" }
        mod.nav.SelectPart("whole")
        local called, opened, focused, matched = M.SearchBridge.OpenSearchTarget(
            "suite_hud", optimizerRule.label, nil, optimizerSection, nil, optimizerTarget)
        settle()
        local part = mod.registry.PartOf("foreverOptimizer")
        local switch
        for _, row in ipairs(mod.nav.ui.elementPanel.rows) do
            if row.def.key == part.key then switch = row.switch end
        end
        assert(part.key == "questXP" and switch and switch:IsVisible() and switch.on == Config().foreverOptimizer,
            "search did not show the Forever XP Optimizer switch")
        assert(called and opened and focused and matched and select(2, mod.nav.Current()) == part.key,
            "Forever optimizer toggle did not resolve on the XP bar")
        Config().foreverOptimizer = true
        ui.Paint()
        assert(ui.layer.suiteXPPreview.questXPStrip:IsShown(), "Forever toggle did not update the editor preview")
        Config().foreverOptimizer = false
        ui.Paint()
        assert(not ui.layer.suiteXPPreview.questXPStrip:IsShown(), "disabling the Forever toggle left a preview strip")
    end
    local function Script(handle, name, ...)
        if name == "OnEditFocusGained" then
            keyboardFocus = handle
            if not handle.xpTestClearFocus then
                local clear = handle.ClearFocus
                -- As in the client, clearing a focused box runs its OnEditFocusLost.
                function handle:ClearFocus()
                    local had = keyboardFocus == self
                    if had then keyboardFocus = nil end
                    if had then fireScript(self, "OnEditFocusLost") end
                    return clear(self)
                end
                function handle:HasFocus() return keyboardFocus == self end
                handle.xpTestClearFocus = true
            end
            -- GetScript only sees the base handler. The client also runs the field's post-hooks.
            fireScript(handle, name, ...)
            return
        end
        assert(handle:HasScript(name), name .. " missing")
        if name == "OnEditFocusLost" then
            if keyboardFocus == handle then keyboardFocus = nil end
            fireScript(handle, name, ...)
        else
            handle:GetScript(name)(handle, ...)
        end
    end
    local function Press(handle)
        cursorX, cursorY = 400, 300
        Script(handle, "OnMouseDown", "LeftButton")
        assert(ui.xpEditor.kit.drag, "drag did not start")
    end
    local function Travel(handle, dx, dy)
        local scale = ui.layer.suiteXPPreview.host:GetEffectiveScale()
        cursorX, cursorY = 400 + dx * scale, 300 + dy * scale
        Script(handle, "OnUpdate", .016)
    end
    local openTarget, navigations = M.SearchBridge.OpenSearchTarget, {}
    M.SearchBridge.OpenSearchTarget = function(page, label, anchor, section, route, exact)
        local called, opened, focused, matched = openTarget(page, label, anchor, section, route, exact)
        navigations[#navigations + 1] = { key = exact.settingKey, called = called, opened = opened, focused = focused }
        return called, opened, focused, matched
    end
    -- The selection row's number field of a key (X is the first field of every text).
    local function ValueBox(key)
        return assert(ui.geo.values:BoxFor(key), "no preview value field for " .. key)
    end
    for _, spec in ipairs(NS.ExperienceBarLayout.Texts) do
        local handle, prefix = assert(ui.targets[spec.id]), spec.prefix
        mod.nav.SelectPart("whole")
        M.ClearHistory()
        local x, y, count = Config()[prefix .. "X"], Config()[prefix .. "Y"], #navigations
        Press(handle); Script(handle, "OnMouseUp", "LeftButton"); Script(handle, "OnClick", "LeftButton"); settle()
        assert(#navigations == count and select(2, mod.nav.Current()) == spec.id and ui.geo.selected == spec.id,
            spec.id .. " left click did not select its part")
        assert(Config()[prefix .. "X"] == x and Config()[prefix .. "Y"] == y and #M.historyUndo == 0,
            spec.id .. " selection changed offsets/history")
    end
    for _, spec in ipairs(NS.ExperienceBarLayout.Texts) do
        local handle, prefix = assert(ui.targets[spec.id]), spec.prefix
        local before = Config()[prefix .. "X"]
        -- The text's part is in the inspector while it is dragged (its geometry row follows the writes).
        assert(mod.nav.SelectPart(spec.id)); settle()
        M.ClearHistory()
        Press(handle); Travel(handle, 17, -9)
        assert(Config()[prefix .. "X"] == before, "follow wrote the profile before release")
        local count = #navigations
        Script(handle, "OnMouseUp", "LeftButton"); Script(handle, "OnClick", "LeftButton"); settle()
        assert(#navigations == count, spec.id .. " drag release navigated away")
        assert(Config()[prefix .. "X"] == before + 17 and Config()[prefix .. "Y"] == -9, spec.id .. " drag offsets")
        assert(#M.historyUndo == 1, spec.id .. " drag was not one undo step")
        assert(M.Undo()); settle()
        assert(Config()[prefix .. "X"] == before and Config()[prefix .. "Y"] == 0, spec.id .. " undo")
        assert(M.Redo()); settle()
        assert(Config()[prefix .. "X"] == before + 17, spec.id .. " redo")
        -- Geometry stays on the preview. Each changed axis has its own one-step reset.
        for _, axis in ipairs({ "X", "Y" }) do
            local key = prefix .. axis
            assert(mod.nav.Reveal(key, { quiet = true })); settle()
            local field = assert(ui.geo.values.fields[key])
            assert(field.box:IsVisible() and field.resetButton:IsShown(), spec.id .. " has no reset for " .. key)
            M.ClearHistory()
            Script(field.resetButton, "OnClick", "LeftButton"); settle()
            assert(Config()[key] == 0 and #M.historyUndo == 1, spec.id .. " failed to reset " .. key .. " in one step")
        end
    end
    local level = ui.targets.level
    ui.xpEditor.kit:Select(level)
    local axis = ValueBox("levelTextX")
    M.ClearHistory()
    Script(axis, "OnEditFocusGained"); axis:SetText("31")
    Press(level)
    Travel(level, 17, 0)
    Script(level, "OnMouseUp", "LeftButton")
    settle()
    Script(axis, "OnEditFocusLost")
    assert(Config().levelTextX == 48, "delayed same-role focus loss overwrote completed drag")
    assert(#M.historyUndo == 2, "pending exact input and drag were not separate undo steps")
    assert(M.Undo()); settle()
    assert(Config().levelTextX == 31, "drag undo lost settled numeric input")
    assert(M.Undo()); settle()
    assert(Config().levelTextX == 0, "settled numeric input undo failed")
    -- The text offsets have no slider of their own (owner rule 3): the selection row is their only number field;
    -- with the part's settings shown, X has no exact control (its search hit selects the text).
    assert(mod.nav.Reveal("levelTextX", { quiet = true })); settle()
    local xSection, _, xExact = mod.nav.SearchTarget({ key = "levelTextX" })
    local _, propertySlider = M.RuntimeControlCatalog.ResolveExactTarget("suite_hud",
        P.Meta("suite_hud", "xpBar", "levelTextX", "setting", xSection))
    assert(xExact == false and not propertySlider and ui.geo.selected == "level",
        "the HUD tab still builds an X slider for a text")
    local percent = ui.targets.percent
    assert(P.SetMany("xpBar", { width = 800, scale = 200, percentTextX = 500, percentTextY = 90 })); settle()
    assert(ui.layer.suiteXPPreview.host:GetScale() < 2, "text layout did not fit viewport")
    local _, _, _, centerX = ui.layer.suiteXPPreview.host:GetPoint(1)
    -- Independent native-coordinate oracle: the bar spans0..800 and the
    -- right-anchored percentage ends at800-6+500=1294. Its group center647
    -- must align to the stage; the host's own center is400, at every fit scale.
    assert(math.abs(centerX + 247) < .001, "fitted group was not centered in receiver coordinates")
    assert(1294 * ui.layer.suiteXPPreview.host:GetScale() <= ui.width - 16 + .001, "fit omitted outline padding")
    local before = Config().percentTextX
    M.ClearHistory()
    Press(percent); Travel(percent, -23, 11); Script(percent, "OnMouseUp", "LeftButton"); settle()
    assert(Config().percentTextX == before - 23 and Config().percentTextY == 101, "fitted/scaled drag used stage coordinates")
    assert(#M.historyUndo == 1, "scaled drag was not atomic")
    before = Config().percentTextX
    Press(percent); Travel(percent, 25, 0)
    assert(P.Set("xpBar", "height", Config().height + 1)); settle()
    assert(not ui.xpEditor.kit.drag and Config().percentTextX == before, "geometry change did not cancel drag")
    ui.xpEditor.kit:Select(ui.targets.level)
    local edit = ValueBox("levelTextX")
    Script(edit, "OnEditFocusGained"); edit:SetText("999")
    ui.xpEditor.kit:Select(percent); Script(edit, "OnEditFocusLost")
    assert(Config().levelTextX == 999 and Config().percentTextX == before, "text switch did not settle its own numeric input")
    assert(P.Set("xpBar", "levelTextX", 0)); settle()
    Press(percent); Travel(percent, 25, 0)
    local oldProfile = NS.DB
    NS.DB = NS.CopyValue(oldProfile)
    Travel(percent, 30, 0)
    assert(not ui.xpEditor.kit.drag and NS.DB.suite.modules.xpBar.percentTextX == before, "profile change committed drag")
    NS.DB = oldProfile; P.Refresh(); settle()
    Press(percent); Travel(percent, 25, 0)
    mw.world:EnterCombat(); settle()
    assert(not ui.xpEditor.kit.drag and Config().percentTextX == before, "combat committed held drag")
    mw.world:LeaveCombat()
    assert(M.Open("suite_hud") ~= false); settle()
    assert(NS.Menu.FocusQualityOfLifeModule("xpBar")); settle()
    ui.stage:Show(); FireScript(ui.stage, "OnShow"); ui.Paint()
    assert(P.SetMany("xpBar", { displayStyle = 2, percentTextFormat = 4, percentTextSize = 16, levelTextVisibility = 2 })); settle()
    local view = ui.layer.suiteXPPreview
    assert(view.levelText:IsShown() and view.percentText:GetText() == "62.00%", "visibility/decimal format did not reach preview")
    local _, size = view.percentText:GetFont()
    assert(size == 16, "per-text size did not override Minimal inheritance")
    ui.xpEditor.kit:Select(percent)
    local moved = Config().percentTextX
    assert(ui.xpEditor.kit:Nudge(1, -1)); settle()
    assert(Config().percentTextX == moved + 1, "selected text nudge failed")
    local count = frames
    for _ = 1, 10 do ui.Paint() end
    assert(frames == count, "warm repaint created frames")
    assert(not Config().enabled, "editor enabled inactive module")
    print("XP editor acceptance: HUD tab clicks/drags/history/reset, fit, stale input/profile/geometry/combat, format, nudge, warm lifetime passed")
end
