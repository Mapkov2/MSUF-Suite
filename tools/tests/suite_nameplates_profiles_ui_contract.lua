local root = assert(arg[1]):gsub("\\", "/")
local function Equal(left, right)
    if type(left) ~= type(right) then return false end
    if type(left) ~= "table" then return left == right end
    for key, value in pairs(left) do if not Equal(value, right[key]) then return false end end
    for key in pairs(right) do if left[key] == nil then return false end end
    return true
end
local function InstallMethods(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness", "SetTextHeight", "SetPointsOffset",
        "SetColorWheelTexture", "SetColorValueTexture", "SetColorRGB", "ClearTextureSlice", "SetVertexOffset" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
    for _, part in ipairs({ "ColorWheelThumbTexture", "ColorValueThumbTexture" }) do
        methods["Set" .. part] = function(self, path)
            self[part] = self:CreateTexture(nil, "OVERLAY")
            self[part]:SetTexture(path)
        end
        methods["Get" .. part] = function(self) return self[part] end
    end
    methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
end

local function Load(rootPath, world, addon, namespace)
    local file = assert(io.open(rootPath .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a")
    file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then
            local path = rootPath .. "/" .. addon .. "/" .. line:gsub("\\", "/")
            if path == arg[4] then path = arg[5] end
            local ok, message = world:LoadFile(path, addon, namespace)
            assert(ok, tostring(message))
        end
    end
end

local function Open(host, flavor)
    local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallMethods })
    local env = mw.env
    env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        IsAddOnLoaded = function(name) local loaded = name:find("^MSUF") or name:find("^MidnightSimpleUnitFrames") return loaded, loaded end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    local cvars = {}
    env.C_CVar.GetCVar = function(key) return cvars[key] or "1" end
    env.C_CVar.GetCVarDefault = function() return "1" end
    env.C_CVar.SetCVar = function(key, value) cvars[key] = tostring(value) end
    env.C_GameRules = { IsGameRuleActive = function() return false end }
    Load(root, mw.world, "MSUF_Suite", {})
    local Suite, P = env.MSUFSuite, {}
    assert(Suite.Database.Initialize(nil))
    -- Full host HUD redraw needs the live totem/class-power scene. Its
    -- profile notification is outside these menu and nameplate owner checks.
    Suite.ProfileVariants.AfterMutation = function() end
    -- CBOR/compression is a native client service. Stable in-process tokens
    -- keep the real Suite profile normalization/import paths in this UI test.
    local encoded = {}
    env.MSUF_EncodeCompactTable = function(value)
        local text = "MSUF3:UITOKEN" .. (#encoded + 1)
        encoded[#encoded + 1] = Suite.CopyValue(value)
        return text
    end
    env.MSUF_TryDecodeCompactString = function(text)
        return Suite.CopyValue(encoded[tonumber(text:match("^MSUF3:UITOKEN(%d+)$"))])
    end
    Suite.Suite.Config("nameplates").enabled = true
    dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, function(addon, ns) Load(root, mw.world, addon, ns) end)
    Load(root, mw.world, "MSUF_Suite_Options", P)
    return mw, P, Suite, MenuWorld
end

-- The layout shortcut and the per-type Look dropdown select one and the same preset.
local function CheckCandies(P, Suite, preview)
    local id, config = "nameplates", Suite.Suite.Config("nameplates")
    local menu, confirm, combat = P.AnchoredContextMenu, P.Confirm, P.Combat
    local items, accept
    P.AnchoredContextMenu = function(anchor, populate)
        items = {}
        populate(anchor, { CreateTitle = function() end,
            CreateButton = function(_, label, action) items[label] = action end })
    end
    P.Confirm = function(_, prompt, apply)
        assert(prompt:find("Candies", 1, true))
        accept = apply
    end
    local rules = P.catalog[id].rules
    for _, kind in ipairs({ "enemy", "neutral" }) do
        local key = kind .. "Look"
        assert(P.OpenNameplateSetting(key))
        assert(rules[key].choices[1] == "Candies" and rules[key].choices[4] == "Mapko")
        assert(P.SetMany(id, { [key] = 3, [kind .. "UnitFrameColors"] = true, [kind .. "RoleColors"] = false,
            [kind .. "CasterColor"] = "123456", [kind .. "ColorsInDungeons"] = false }))
        local before = Suite.CopyValue(config)
        P.NameplatesLayoutTemplates.Open(preview, preview.body)
        assert(items.Candies and items.Classic and items.Minimal)
        items.Candies()
        assert(accept and Equal(before, config))
        P.Combat = function() return true end
        accept()
        P.Combat = combat
        assert(Equal(before, config), "combat did not block a pending preset")
        items.Candies()
        accept()
        assert(config[key] == 1 and config[kind .. "UnitFrameColors"] == false)
        assert(config[kind .. "RoleColors"] and config[kind .. "ColorsInDungeons"] and config[kind .. "ColorsOutside"])
        for setting, old in pairs(before) do
            if P.catalog[id].look.keyFor(setting) ~= key then
                assert(Equal(old, config[setting]), "Candies changed an unrelated setting: " .. setting)
            end
        end
        preview:Paint()
        local view = P.NameplatesPreviewState.View(kind)
        local bars = P.NameplatesPreviewState.Bars(preview, kind)
        assert(bars.nativeCastFillColor == "ffff00" and bars.nativeCastLockedColor == "cc4d4d",
            "Candies cast colors did not reach the " .. kind .. " preview")
        assert(view.enemyNameSize == 13 and view.enemyHealthTextSize == 10 and view.enemyCastSize == 12,
            "Candies label sizes are wrong for " .. kind)
        assert(view.enemyTargetMarker and view.enemyTargetLayout == 2 and view.enemyTargetMarkerSize == 16)
        if kind == "enemy" then
            local sample = preview.samplesByPrefix.enemy
            assert(sample.bar:GetWidth() == 189 and sample.bar:GetHeight() == 21,
                "Candies health bar differs from the scaled Plater profile on Modern / Medium")
            assert(sample.cast:GetWidth() == 189 and sample.cast:GetHeight() == 10,
                "Candies castbar must follow the health bar width")
        end
        for role, hex in pairs({ Melee = "be301d", Caster = "00d1ff", Miniboss = "9370db", Boss = "ff00ff",
            Focus = "0dd19e", Tapped = "777777", Neutral = "ffcb35", Quest = "ff7e00",
            ThreatWarning = "ffe93a", ThreatLost = "dd6f00" }) do
            assert(view["enemy" .. role .. "Enabled"] and Suite.HostBridge.NameplateRoleHex(view, role) == hex, role)
        end
        local applied = Suite.CopyValue(config)
        local look = assert(P.RuleRow("suite_nameplates", id, rules[key]))
        look.set(4)
        assert(config[key] == 4 and config[kind .. "UnitFrameColors"], "Mapko lost its shared NPC palette")
        look.set(1)
        assert(Equal(applied, config), "Candies menu and dropdown diverged")
    end
    P.AnchoredContextMenu, P.Confirm = menu, confirm
end


-- The control of an MSUF nameplate text setting in the inspector, opened the way search opens it.
local function HostControl(mw, P, key)
    assert(P.OpenNameplateSetting(key), "the editor cannot open " .. key)
    mw:RunTimers(1000)
    local function Find(frame)
        for _, child in ipairs({ frame:GetChildren() }) do
            local row = child._msufSuiteEditorRow
            local found = row and row.keys[1] == key and row.widgets[1] or Find(child)
            if found then return found end
        end
    end
    return assert(Find(P.NameplatesWorkspace.ui.preview.body), "the inspector has no control for " .. key)
end

-- An inspector row of MSUF's nameplate text works while the nameplates still follow the shared text: the first edit
-- turns their override on and keeps the rest of the text as the plates showed it.
local function CheckFirstTextEdit(mw, MenuWorld, P, Suite)
    local db, HostRow = mw.M.EnsureDB(), P.NameplatesHostOptions.HostRow
    local bold = db.general.boldText
    db.general.boldText = true
    local function Start(stored)
        db.nameplates = stored
        P.Refresh()
        mw:RunTimers(1000)
    end
    local function Text()
        local font = mw.core.UF.Config.ResolveNameplateFont({})
        return { alpha = font.fontTextAlpha, shadow = font.fontShadow, format = font.nameDisplayFormat,
            path = font.font, flags = font.fontFlags }
    end
    local function Click(widget) widget:GetScript("OnClick")(widget, "LeftButton") end
    local function Slide(widget) MenuWorld.FireScript(widget, "OnValueChanged", .8) end
    for _, case in ipairs({ { "nameFormat", Click, "format", "CUT", true }, { "textBackdrop", Click, "shadow", false, false },
        { "fontTextAlpha", Slide, "alpha", .8, .8 } }) do
        local key, edit, field, wanted, shown = unpack(case)
        -- What an override that is off still stores is not what the plates show.
        Start({ fontOverride = false, boldText = false, fontTextAlpha = .7 })
        local widget, expected = HostControl(mw, P, "nameplates." .. key), Text()
        assert(expected[field] ~= wanted, "the fixture already shows the edited " .. key)
        expected[field] = wanted
        edit(widget)
        mw:RunTimers(1000)
        assert(Equal(Text(), expected), "the first edit of an inherited nameplate text did not show, or changed more: " .. key)
        assert(HostRow("nameplates." .. key, {}).get() == shown, "the inspector does not show the edited " .. key)
    end
    Start()
    local alpha, baseline = HostRow("nameplates.fontTextAlpha", {}), HostRow("nameplates.fontBaselineOffset", {})
    assert(alpha.get() == 1 and baseline.get() == 0)
    alpha.set(.9)
    baseline.set(2)
    assert(db.nameplates.fontTextAlpha == .9 and db.nameplates.fontBaselineOffset == 2,
        "a second row wrote the shared text over the first edit")
    HostRow("nameplates.fontOverride", {}).set(false)
    assert(db.nameplates.fontOverride == false and Text().alpha == 1, "the override did not turn off")
    Start()
    local dispatch, feedback = Suite.Dispatch, mw.M.ShowStatusFeedback
    Suite.Dispatch = function(reporter, callback, ...)
        if callback ~= Suite.ProfileIO.ApplyNameplateShared then return dispatch(reporter, callback, ...) end
        callback(...)
        return false
    end
    mw.M.ShowStatusFeedback = function() end
    HostRow("nameplates.fontTextAlpha", {}).set(.8)
    Suite.Dispatch, mw.M.ShowStatusFeedback = dispatch, feedback
    assert(db.nameplates == nil, "a failed first edit left the nameplate override on")
    db.general.boldText = bold
    Start()
end

-- A drag of one of the inspector's text sliders writes once, at its end: each write applies the whole module.
local function CheckTextSliderDrag(mw, MenuWorld, P, Suite)
    local db, apply, writes = mw.M.EnsureDB(), Suite.Suite.Apply, 0
    Suite.Suite.Apply = function(id, ...)
        if id == "nameplates" then writes = writes + 1 end
        return apply(id, ...)
    end
    db.nameplates = { fontOverride = true, nameFormat = "CUT" }
    P.Refresh()
    for key, last in pairs({ fontTextAlpha = .8, fontShadowOpacity = .5, shortenNameMaxChars = 20 }) do
        local slider = HostControl(mw, P, "nameplates." .. key)
        local start = P.NameplatesHostOptions.HostRow("nameplates." .. key, {}).get()
        local function Drag(value)
            writes = 0
            MenuWorld.FireScript(slider, "OnMouseDown", "LeftButton")
            for tick = 1, 10 do MenuWorld.FireScript(slider, "OnValueChanged", start + (value - start) * tick / 10) end
            assert(writes == 0, "a drag of " .. key .. " applied the module " .. writes .. " times before its end")
        end
        local function Release()
            MenuWorld.FireScript(slider, "OnMouseUp", "LeftButton")
            mw:RunTimers(1000)
        end
        Drag(last)
        Release()
        assert(writes == 1 and db.nameplates[key] == last, "the end of a drag did not write " .. key .. " once")
        start = last
        Drag(last)
        Release()
        assert(writes == 0, "a drag back to the start wrote " .. key)
        local moved = last + (last < 1 and .1 or 5)
        for _, late in ipairs({ false, true }) do
            Drag(moved)
            Suite.Registry.profiles = Suite.Registry.profiles + 1
            if late then MenuWorld.FireScript(slider, "OnMouseUp", "LeftButton") end
            MenuWorld.FireScript(slider, "OnValueChanged", moved)
            if late then mw:RunTimers(1000) else Release() end
            assert(writes == 0 and db.nameplates[key] == last, "a drag wrote " .. key .. " into the profile chosen meanwhile")
        end
        Drag(last + (last < 1 and .1 or 5))
        MenuWorld.FireScript(slider, "OnHide")
        mw:RunTimers(1000)
        assert(writes == 1 and db.nameplates[key] ~= last, "a slider hidden in a drag lost " .. key)
        Release()
    end
    Suite.Suite.Apply, db.nameplates = apply, nil
    P.Refresh()
    mw:RunTimers(1000)
end

-- Cancel in the picker of the custom player name color takes back everything its first pick stored.
local function CheckNameColorCancel(mw, P)
    local db, general = mw.M.EnsureDB(), mw.M.EnsureDB().general
    local saved = { general.nameColorMode, general.nameColorR, general.nameColorG, general.nameColorB, general.boldText }
    general.nameColorMode, general.nameColorR, general.nameColorG, general.nameColorB = "CUSTOM", 1, .5, 0
    local function Text() return mw.core.UF.Config.ResolveNameplateFont({}) end
    local function Pick(stored)
        db.nameplates = P.Suite.CopyValue(stored)
        local target = assert(P.NameplateFonts.NameColorTarget(), "the custom name color is not offered")
        local state = target.captureState()
        assert(target.set(0, 1, 0) and target.set(0, 0, 1), "the picker did not reach MSUF")
        assert(db.nameplates.fontOverride == true and db.nameplates.nameColorB == 1)
        return target, state
    end
    for _, stored in ipairs({ false, { fontOverride = false, noOutline = false, fontTextAlpha = .8 },
        { fontOverride = true, nameColorMode = "CUSTOM", nameColorR = .1, noOutline = false } }) do
        stored = stored or nil
        db.nameplates = P.Suite.CopyValue(stored)
        local before = P.Suite.CopyValue(Text().text.nameCustomColor)
        local target, state = Pick(stored)
        assert(target.restoreState(state) and Equal(db.nameplates, stored), "Cancel kept a part of the nameplate text")
        assert(before and Equal(Text().text.nameCustomColor, before), "Cancel lost the custom name color")
        if not (stored and stored.fontOverride) then
            general.boldText = true
            assert(Text().fontFlags == "THICKOUTLINE", "after Cancel the nameplates no longer follow the shared font")
            general.boldText = saved[5]
        end
    end
    -- With an override of its own the picker owns the color alone: another row's edit made meanwhile stays.
    local target, state = Pick({ fontOverride = true, nameColorMode = "CUSTOM" })
    db.nameplates.fontTextAlpha = .9
    assert(target.restoreState(state) and db.nameplates.fontTextAlpha == .9, "Cancel took back another text setting")
    Pick()
    assert(Text().text.nameCustomColor, "an accepted color did not stay")
    db.nameplates = nil
    general.nameColorMode, general.nameColorR, general.nameColorG, general.nameColorB = unpack(saved, 1, 4)
    P.Refresh()
    mw:RunTimers(1000)
end

-- The DoT samples show only on a tab whose plates have DoT colors, and change the DoTs of its plate alone.
local function CheckDotSamples(mw, P, Suite, preview)
    local config, D, cells = Suite.Suite.Config("nameplates"), P.NameplatesAuraDraft, preview.samplesByPrefix
    local saved = { config.enemyAuraColorsEnabled, config.neutralAuraColorsEnabled, D.sample }
    local bar, buttons = nil, {}
    for _, child in ipairs({ preview.canvas:GetChildren() }) do
        for _, button in ipairs({ child:GetChildren() }) do
            local sample = tostring(button._msuf2RuntimeControlId):match("%.aura%.sample%.(%a+)$")
            if sample then bar, buttons[sample] = child, button end
        end
    end
    local function Open(kind)
        assert(P.NameplatesWorkspace.Open(kind))
        mw:RunTimers(1000)
    end
    assert(P.SetMany("nameplates", { enemyAuraColorsEnabled = true, neutralAuraColorsEnabled = true }))
    for _, kind in ipairs({ "enemy", "neutral" }) do
        Open(kind)
        assert(bar:IsShown(), kind .. " lost its DoT samples")
        for _, sample in ipairs({ "none", "partial", "all" }) do
            buttons[sample]:GetScript("OnClick")(buttons[sample], "LeftButton")
            mw:RunTimers(1000)
            assert(D.sample == sample and preview.sampleKind == "enemy" and preview.scope == kind
                and cells.enemy.cell:IsShown(), "a DoT sample changed the plate of the " .. kind .. " tab")
        end
    end
    for _, kind in ipairs({ "friendly", "friendlyNpc" }) do
        Open("enemy")
        Open(kind)
        assert(not bar:IsShown() and cells.friendly.cell:IsShown(), kind .. " shows the DoT samples of enemy plates")
        P.Refresh()
        mw:RunTimers(1000)
        assert(not bar:IsShown(), "a refresh brought the DoT samples to " .. kind)
    end
    Open("neutral")
    assert(P.Set("nameplates", "neutralAuraColorsEnabled", false))
    mw:RunTimers(1000)
    assert(not bar:IsShown(), "the DoT samples stayed with the DoT colors off")
    D.sample = saved[3]
    assert(P.SetMany("nameplates", { enemyAuraColorsEnabled = saved[1], neutralAuraColorsEnabled = saved[2] }))
    Open("enemy")
end

-- Reset position puts a part where the look of its plate has it, and leaves the look and every other setting alone.
local function CheckResetPosition(mw, P, Suite, preview)
    local id, look = "nameplates", P.catalog.nameplates.look
    local rules = P.catalog[id].rules
    local function Config() return Suite.CopyValue(Suite.Suite.Config(id)) end -- Undo replaces the stored table.
    local function Is(values) return Equal(Suite.Suite.Config(id), values) end
    local start = Config()
    -- Stored without the look logic: a moved part would otherwise select Custom.
    local function Store(values)
        assert(P.WithHistory("Test", "test", function() return Suite.Suite.ResetKeys(id, values) end))
    end
    assert(P.NameplatesWorkspace.Open("enemy"))
    for _, choice in ipairs({ 1, 4, 3 }) do
        assert(P.Set(id, "enemyLook", choice))
        Store({ enemyNameSize = 17 })
        local before = Config()
        for _, part in ipairs({ "CastTime", "CastText", "Auras", "ControlAura", "RaidIcon" }) do
            local handle = assert(preview.kit.entries["enemy." .. part], part .. " has no handle").region
            local x, y, preset = handle.keyX, handle.keyY, look.presets[choice] or {}
            local home = Suite.CopyValue(before)
            home[x], home[y] = preset[x] or rules[x].default, preset[y] or rules[y].default
            local where = part .. " with look " .. choice
            assert(Equal(home, before), where .. " does not start in its place")
            preview:Select(handle) -- The preview shows no auras here: their handles stay unselected.
            local selected = preview.body._selectedHandle
            assert(preview:ResetHandle(handle) == true and Is(home), "Reset position moved the untouched " .. where)
            Store({ [x] = home[x] + 7, [y] = home[y] + 9 })
            local moved, steps = Config(), #P.M.historyUndo
            local combat = P.Combat
            P.Combat = function() return true end
            assert(preview:ResetHandle(handle) == false and Is(moved), "Reset position wrote in combat")
            P.Combat = combat
            local half = Suite.CopyValue(moved)
            half[y] = home[y]
            assert(preview:ResetHandle({ keyY = y }) and Is(half), "a part with one axis did not reset it alone: " .. where)
            assert(#P.M.historyUndo == steps + 1 and P.M.Undo() and Is(moved), "Undo lost the moved " .. where)
            mw.world.widgets:ClearTimers() -- Undo also redraws the host's HUD, which has no scene here.
            assert(preview:ResetHandle(handle) and Is(home) and preview.body._selectedHandle == selected,
                "Reset position did not bring back the moved " .. where)
            mw:RunTimers(1000)
        end
    end
    Store(start)
    P.Refresh()
    mw:RunTimers(1000)
end

local function Verify(host, flavor)
    local mw, P, Suite, MenuWorld = Open(host, flavor)
    local env, M = mw.env, mw.M
    local rows, controls, buttons, dropdowns, preview = {}, {}, {}, {}
    local input, feedback
    local captures, applies = 0, 0
    local capture, apply = Suite.ProfileIO.CaptureNameplateShared, Suite.ProfileIO.ApplyNameplateShared
    Suite.ProfileIO.CaptureNameplateShared = function(...)
        captures = captures + 1
        return capture(...)
    end
    Suite.ProfileIO.ApplyNameplateShared = function(...)
        applies = applies + 1
        return apply(...)
    end
    local grid, button, bindDropdown, textInput, create = P.W.SettingsRows, P.Button, M.BindDropdown, M.BindTextInputAt, P.NameplatesEditor.Create
    M.BindDropdown = function(ctx, widget, ...)
        local setter = widget.SetOnValueChanged
        widget.SetOnValueChanged = function(self, callback) dropdowns[self] = callback return setter(self, callback) end
        return bindDropdown(ctx, widget, ...)
    end
    P.W.SettingsRows = function(ctx, parent, spec)
        local result = grid(ctx, parent, spec)
        for _, row in ipairs(spec.rows) do
            local section = row.sectionId
            if section and row.id then
                rows[section], controls[section] = rows[section] or {}, controls[section] or {}
                rows[section][row.id], controls[section][row.id] = row, result.controls[row.id]
            end
        end
        return result
    end
    P.Button = function(ctx, parent, label, x, y, width, click, enabled, meta, options)
        local result = button(ctx, parent, label, x, y, width, click, enabled, meta, options)
        if meta and meta.sectionId then
            buttons[meta.sectionId] = buttons[meta.sectionId] or {}
            buttons[meta.sectionId][label] = result
        end
        return result
    end
    M.BindTextInputAt = function(ctx, parent, label, ...)
        local widget = textInput(ctx, parent, label, ...)
        if label == "Nameplate import / export" then input = widget end
        return widget
    end
    P.NameplatesEditor.Create = function(...) preview = create(...) return preview end
    M.ShowStatusFeedback = function(text, kind) feedback = { text, kind } end
    assert(M.SelectPage("suite_nameplates"))
    local function Expand(section)
        local body = assert(M.cache[M.activeKey].sections[section], "missing section " .. section)
        P.W.FocusCollapsibleSection(body, { scroll = false, flash = false })
        mw:RunTimers(1000)
        assert(body:IsVisible(), "hidden section " .. section)
    end
    local function Click(section, label, expectedFailure)
        local widget = assert(buttons[section][label], "missing button " .. label)
        assert(widget:IsVisible() and widget:IsEnabled(), "inactive button " .. label)
        feedback = nil
        widget:GetScript("OnClick")(widget, "LeftButton")
        mw:RunTimers(1000)
        if expectedFailure then assert(feedback and feedback[2] == "danger", "expected failure for " .. label)
        else assert(not feedback or feedback[2] ~= "danger", feedback and feedback[1]) end
    end
    -- The fixture returns 1 (Thin) for unset CVars. Use the Suite default Modern for the size check.
    local previousStyle = env.C_CVar.GetCVar("nameplateStyle")
    env.C_CVar.SetCVar("nameplateStyle", "0")
    CheckCandies(P, Suite, preview)
    env.C_CVar.SetCVar("nameplateStyle", previousStyle)
    for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        local key = kind .. "Look"
        assert(P.OpenNameplateSetting(key), "the editor cannot open " .. key)
        mw:RunTimers(1000)
        local scope, part = P.NameplatesNav.Current()
        assert(scope == kind and part == "plate" and P.catalog.nameplates.rules[key],
            "the look control did not open in Whole nameplate for " .. kind)
    end
    assert(not P.catalog.nameplates.rules.look and not P.catalog.nameplates.rules.nameplatePreset,
        "an obsolete global Look or template setting is still registered")
    for _, sectionButtons in pairs(buttons) do
        for _, label in ipairs({ "Quick Setup", "Preview template", "Show original" }) do
            assert(not sectionButtons[label], "the editor still renders " .. label)
        end
    end
    local fonts = "opt_fonts_host_nameplates"
    assert(not P.NameplatesWorkspace.Open("profiles"), "Templates is still a top-level Nameplates tab")
    assert(not P.NameplatesWorkspace.Open("shared"), "Shared is still a top-level Nameplates tab")
    local pageSections = M.cache.suite_nameplates.sections or {}
    assert(not pageSections.suite_nameplates_profiles and not input, "the dedicated profile UI survived")
    -- MSUF's castbar menu owns the interrupt-ready look and switch for castbars
    -- and nameplates alike: this page has no section, row or color for them.
    assert(pageSections.suite_nameplates_host_general == nil,
        "nameplates kept an interrupt readiness section of their own")
    local config = Suite.Suite.Config("nameplates")
    if P.NameplateFonts.HasLinks() then
        CheckFirstTextEdit(mw, MenuWorld, P, Suite)
        CheckTextSliderDrag(mw, MenuWorld, P, Suite)
        CheckNameColorCancel(mw, P)
        CheckDotSamples(mw, P, Suite, preview)
        CheckResetPosition(mw, P, Suite, preview)
        assert(Suite.HostBridge.OpenNameplateFonts(M, "fonts_global_font"), "native Fonts scope is unreachable")
        assert(M.activeKey == "opt_fonts")
        print("PASS Nameplates menu, typography linked to the host's Fonts " .. flavor .. " " .. host:match("([^/]+)$"))
        return
    end
    assert(M.SelectPage("opt_fonts"))
    Expand(fonts)
    local fontRows, fontControls = rows[fonts], controls[fonts]
    assert(fontRows.fontShadowOpacity.step == .01 and fontRows.fontShadowOpacity.roundStep == false
        and fontRows.fontTextAlpha.step == .01 and fontRows.fontTextAlpha.roundStep == false,
        "opacity sliders lost one-percent-point editing")
    assert(not fontRows.fontSize and not fontRows.nameFontSize, "Fonts still offers nameplate size controls")
    assert(fontRows.fontBaselineOffset.step == 1, "baseline offset lost single-unit editing")
    Click(fonts, "Use inherited settings")
    assert(fontRows.fontOverride.get() == false, "font reset retained its scope override")
    assert(not Suite.NameplatePortableText.Stored(), "font reset retained portable typography")
    fontControls.fontOverride:GetScript("OnClick")(fontControls.fontOverride)
    mw:RunTimers(1000)
    assert(fontRows.fontOverride.get() == true and fontControls.fontBaselineOffset:IsEnabled(), "font override did not enable typography")
    MenuWorld.FireScript(fontControls.fontBaselineOffset, "OnValueChanged", 0)
    dropdowns[fontControls.nameFormat]("ABBREV_CUT")
    local captured = assert(Suite.ProfileIO.CaptureNameplateShared())
    assert(captured.nameplates.fontBaselineOffset == 0
        and captured.nameplates.nameFormat == "ABBREV_CUT", "shared typography edits did not reach the owning model")
    local applied, checkpointed = applies, checkpoints
    local fontSlider = fontControls.fontBaselineOffset
    MenuWorld.FireScript(fontSlider, "OnMouseDown", "LeftButton")
    for value = 1, 3 do MenuWorld.FireScript(fontSlider, "OnValueChanged", value) end
    assert(applies == applied and checkpoints == checkpointed, "slider ticks applied settings or created checkpoints")
    assert(capture().nameplates.fontBaselineOffset == 0, "slider drag changed live typography before release")
    MenuWorld.FireScript(fontSlider, "OnMouseUp", "LeftButton")
    MenuWorld.FireScript(fontSlider, "OnValueChanged", 4)
    mw:RunTimers(1000)
    assert(applies == applied + 1 and capture().nameplates.fontBaselineOffset == 4, "slider release failed to commit the final native tick once")
    assert(checkpoints == checkpointed, "slider release duplicated the host's history checkpoint")
    applied = applies
    MenuWorld.FireScript(fontSlider, "OnMouseDown", "LeftButton")
    MenuWorld.FireScript(fontSlider, "OnValueChanged", 2)
    MenuWorld.FireScript(fontSlider, "OnValueChanged", 4)
    MenuWorld.FireScript(fontSlider, "OnMouseUp", "LeftButton")
    mw:RunTimers(1000)
    assert(applies == applied, "unchanged slider drag committed a redundant write")
    MenuWorld.FireScript(fontSlider.editBox, "OnEditFocusGained")
    fontSlider.editBox:SetText("1")
    MenuWorld.FireScript(fontSlider.editBox, "OnEnterPressed")
    -- The fixture's SetValue stores the native value without dispatching its
    -- engine event, so deliver that event after the real keyboard handler.
    assert(fontSlider:GetValue() == 1, "keyboard slider entry did not update the native value")
    MenuWorld.FireScript(fontSlider, "OnValueChanged", fontSlider:GetValue())
    mw:RunTimers(1000)
    assert(capture().nameplates.fontBaselineOffset == 1, "keyboard slider entry failed to commit")
    applied = applies
    env.IsShiftKeyDown = function() return true end
    MenuWorld.FireScript(fontSlider, "OnMouseWheel", 1)
    MenuWorld.FireScript(fontSlider, "OnValueChanged", fontSlider:GetValue())
    env.IsShiftKeyDown = function() return false end
    mw:RunTimers(1000)
    assert(applies == applied + 1 and capture().nameplates.fontBaselineOffset > 1, "mouse-wheel slider edit failed to commit once")
    local general = M.EnsureDB().general
    general.fontColorR, general.fontColorG, general.fontColorB = .2, .4, .6
    local ok = Suite.ProfileIO.ApplyNameplateShared({ version = 1, nameplates = {
        fontOverride = true, fontColorR = .3, fontColorG = .5, fontColorB = .7, fontTextAlpha = .8 } })
    assert(ok)
    preview:Paint()
    local shared = assert(Suite.NameplateText.Shared(config))
    for _, id in ipairs({ "enemy.CastText", "enemy.CastTime", "enemy.HealthText" }) do
        local handle = assert(preview.kit.entries[id]).region
        local label = assert(({ handle:GetRegions() })[1])
        local r, g, b, a = label:GetTextColor()
        assert(r == shared.textColor.r and g == shared.textColor.g and b == shared.textColor.b and a == shared.textColor.a,
            "preview glyph color differs from shared runtime typography for " .. id)
    end
    Click(fonts, "Use inherited settings")
    assert(fontRows.fontOverride.get() == false, "font reset retained its scope override")

    P.Refresh()
    mw:RunTimers(1000)
    local capturedBeforeReads = captures
    for _ = 1, 50 do
        for _, row in pairs(fontRows) do row.get() end
    end
    assert(captures == capturedBeforeReads, "host rows repeated full captures within one refresh")
    captured = capture()
    local inheritedShadow, inheritedDots = captured.nameplates.textBackdrop, captured.nameplates.shortenNameShowDots
    if inheritedShadow == nil then inheritedShadow = true end
    if inheritedDots == nil then inheritedDots = true end
    assert(fontRows.textBackdrop.get() == inheritedShadow and fontRows.shortenNameShowDots.get() == inheritedDots,
        "inherited typography controls differ from the effective host settings")
    for id in pairs(fontRows) do
        assert(not id:find("^kickReady") and id ~= "castbarOutlineThickness", "typography section kept an interrupt row: " .. id)
    end
    local _, exactBefore = capture()
    local storedBefore, pendingBefore = Suite.CopyValue(Suite.DB.nameplateShared), Suite.CopyValue(Suite.DB.nameplateSharedPending)
    local settingsBefore = Suite.CopyValue(config)
    local nativeBefore = Suite.ProfileIO.CaptureNameplateCVars()
    local dispatch, fail = Suite.Dispatch, true
    Suite.Dispatch = function(reporter, callback, ...)
        if callback == Suite.ProfileIO.ApplyNameplateShared and fail then
            fail = false
            callback(...)
            -- Model securecallfunction's failed return after the real host,
            -- stored state and Suite repaint writes have already occurred.
            return false, nil, "injected failure after host write"
        end
        return dispatch(reporter, callback, ...)
    end
    feedback = nil
    fontControls.fontOverride:GetScript("OnClick")(fontControls.fontOverride)
    Suite.Dispatch = dispatch
    mw:RunTimers(1000)
    local _, exactAfter = capture()
    assert(not fail and feedback and feedback[2] == "danger", "failed host edit was reported as successful")
    assert(Equal(exactBefore, exactAfter) and Equal(storedBefore, Suite.DB.nameplateShared)
        and Equal(pendingBefore, Suite.DB.nameplateSharedPending), "failed host edit left partial shared settings")
    assert(Equal(settingsBefore, config) and Equal(nativeBefore, Suite.ProfileIO.CaptureNameplateCVars()),
        "shared-only edit changed module settings or Blizzard CVars")
    assert(fontRows.fontOverride.get() == false, "failed typography edit kept its override")
    print("PASS Nameplates menu and typography " .. flavor .. " " .. host:match("([^/]+)$"))
end

-- arg[3]: a host path (the runner), a host folder name, or nothing for both hosts.
local hosts = { dofile(root .. "/tools/tests/suite_test_support.lua").HostRoot(root), root .. "/../MidnightSimpleUnitFrames-8.0" }
local wanted = arg[3] or os.getenv("MSUF_SUITE_TEST_HOST")
if wanted then wanted = wanted:gsub("\\", "/") end
if wanted and wanted:find("/", 1, true) then hosts = { wanted } end
for _, host in ipairs(hosts) do
    for _, flavor in ipairs({ "Mainline", "Forever" }) do
        if not arg[2] or flavor == arg[2] then
            if not wanted or host == wanted or host:match("([^/]+)$") == wanted then Verify(host, flavor) end
        end
    end
end
