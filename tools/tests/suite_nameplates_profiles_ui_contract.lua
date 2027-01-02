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
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        InstallMethods(world)
    end })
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
            local found = row and row.keys[1] == key and child:IsVisible() and row.widgets[1] or Find(child)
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
    local function Slide(widget)
        assert(not widget._msufSuiteEditorRow.spec.overlay, "the inspector opened another menu in place of the opacity slider")
        MenuWorld.FireScript(widget, "OnValueChanged", .8)
    end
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
        local actual = Text()
        for name, value in pairs(expected) do
            assert(actual[name] == value, ("%s changed inherited %s to %s, expected %s (stored %s, override %s)")
                :format(key, name, tostring(actual[name]), tostring(value),
                    tostring(db.nameplates[key]), tostring(db.nameplates.fontOverride)))
        end
        assert(Equal(actual, expected), "the first edit added an unexpected text value: " .. key)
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

local function CheckSlugOutline(mw, P)
    assert(P.Set("nameplates", "enemyLook", 3) and P.NameplatesWorkspace.Open("enemy"))
    mw:RunTimers(1000)
    local db = mw.M.EnsureDB()
    local slug, bold, none = db.general.fontSlug, db.general.boldText, db.general.noOutline
    db.general.fontSlug, db.general.boldText, db.general.noOutline, db.nameplates = true, true, false, nil
    local row = P.NameplateFonts.HostRows()[2]
    local widget = HostControl(mw, P, "nameplates.noOutline")
    local function Flags() return mw.core.UF.Config.ResolveNameplateFont({}).fontFlags end
    local function Choose(value)
        widget:SetValue(value)
        widget._msuf2OnValueChanged(value)
        mw:RunTimers(1000)
    end
    assert(widget:TextFor(1) and widget:TextFor(2) and widget:TextFor(3) and row.get() == 1,
        "an inherited Slug outline must offer Thick while showing the effective outline")
    assert(row.previewValues(2).previewHostText.fontFlags == "OUTLINE,SLUG" and not db.nameplates,
        "preview changed storage or showed an impossible Slug outline")
    local open, pending, origin = mw.M.Widgets.OpenDropdown
    mw.M.Widgets.OpenDropdown = function(anchor, options, _, fn)
        assert(#options == 2 and options[1].value == "SMOOTH" and options[2].value == "SHARP")
        pending, origin = fn, anchor
    end
    local depth = #mw.M.historyUndo
    Choose(2)
    assert(origin == widget and row.get() == 1 and widget:GetValue() == 1 and not db.nameplates
        and Flags() == "OUTLINE,SLUG" and #mw.M.historyUndo == depth, "opening a choice wrote nameplate settings")
    pending("SMOOTH")
    mw:RunTimers(1000)
    assert(row.get() == 2 and Flags() == "THICKOUTLINE" and #mw.M.historyUndo == depth + 1, "thick outline choice split history")
    assert(mw.M.Undo(), "choosing a compatible renderer must undo")
    mw:RunTimers(1000)
    db = mw.M.EnsureDB()
    assert(not db.nameplates and Flags() == "OUTLINE,SLUG")
    local switch = HostControl(mw, P, "nameplates.textBackdrop")
    assert(switch:IsEnabled() and switch._msuf2SwitchKnob and not switch:GetChecked(), "missing actionable shadow switch")
    switch:GetScript("OnClick")(switch, "LeftButton")
    mw:RunTimers(1000)
    assert(origin == switch and not db.nameplates, "shadow was written before choosing a compatible renderer")
    mw.M.Widgets.OpenDropdown = open
    pending("SHARP")
    mw:RunTimers(1000)
    assert(db.nameplates.textBackdrop and db.nameplates.fontMonochrome and not db.nameplates.fontSlug and switch:GetChecked())
    assert(db.nameplates.fontKey == nil and db.nameplates.fontTextAlpha == nil,
        "enabling a nameplate shadow pinned unrelated global font settings")
    local original = db.general.fontKey
    for _, face in ipairs(mw.M.GlobalPage.FontValues(false)) do
        if face.value ~= mw.M.GlobalPage.SharedFontValue() then
            db.general.fontKey = face.value
            assert(mw.core.UF.Config.ResolveNameplateFont({}).font == mw.core.MSUF_GetFontPathForKey(face.value),
                "the local nameplate editor stopped following the global face")
            db.general.fontKey = original
            break
        end
    end
    assert(mw.M.Undo())
    mw:RunTimers(1000)
    db = mw.M.EnsureDB()
    widget = HostControl(mw, P, "nameplates.noOutline")
    Choose(3)
    assert(row.get() == 3 and widget:GetValue() == 3 and Flags() == "SLUG", "None changed its stored choice in Slug mode")
    mw.M.GlobalPage.FontScopeSetFor("nameplates", "fontSlug", false)
    assert(widget:TextFor(2) and row.previewValues(2).previewHostText.fontFlags == "THICKOUTLINE",
        "the same widget did not regain Thick outline")
    Choose(2)
    assert(row.get() == 2 and Flags() == "THICKOUTLINE", "Thick outline without Slug")
    local slugSwitch = assert(P.NameplatesHostOptions.HostRow("nameplates.fontSlug", {}))
    slugSwitch.set(true)
    mw:RunTimers(1000)
    assert(widget:TextFor(2) and row.get() == 1 and db.nameplates.boldText and Flags() == "OUTLINE,SLUG"
        and mw.M.GlobalPage.FontOutlineGetFor("nameplates") == "THICKOUTLINE", "Slug must mask the saved Thick outline")
    assert(mw.M.Undo(), "Slug change did not have a single Undo")
    mw:RunTimers(1000)
    db = mw.M.EnsureDB()
    assert(row.get() == 2 and Flags() == "THICKOUTLINE", "Slug Undo did not restore Thick")
    db.general.fontSlug, db.general.boldText, db.general.noOutline, db.nameplates = false, true, false, nil
    slugSwitch.set(true)
    assert(db.nameplates.boldText == nil and Flags() == "OUTLINE,SLUG"
        and mw.M.GlobalPage.FontOutlineGetFor("nameplates") == "THICKOUTLINE", "first Slug edit pinned or lost the inherited Thick outline")
    db.general.noOutline, db.nameplates = true, nil
    slugSwitch.set(true)
    assert(db.nameplates.noOutline == nil and Flags() == "SLUG"
        and mw.M.GlobalPage.FontOutlineGetFor("nameplates") == "NONE", "first Slug edit pinned or lost None")
    for _, inheritNone in ipairs({ true, false }) do
        db.general.noOutline = inheritNone
        db.nameplates = { fontOverride = true, fontTextAlpha = 0.8 }
        if not inheritNone then db.nameplates.noOutline = false end
        mw.M.SyncExternalHistoryState()
        slugSwitch.set(true)
        local expected = inheritNone and "NONE" or "OUTLINE"
        assert(Flags() == (inheritNone and "SLUG" or "OUTLINE,SLUG")
            and row.get() == (inheritNone and 3 or 1), "sparse Slug changed effective outline")
        assert(mw.M.GlobalPage.FontOutlineGetFor("nameplates") == expected, "sparse outline differs in Core")
        assert(db.nameplates.boldText == nil and db.nameplates.fontTextAlpha == 0.8, "Slug claimed a missing outline")
        assert(mw.M.Undo(), "sparse Slug could not undo")
        mw:RunTimers(1000)
        db = mw.M.EnsureDB()
        assert(db.nameplates.boldText == nil and not db.nameplates.fontSlug and db.nameplates.fontTextAlpha == 0.8)
        if inheritNone then assert(db.nameplates.noOutline == nil) else assert(db.nameplates.noOutline == false) end
    end
    db.general.fontSlug, db.general.boldText, db.general.noOutline, db.nameplates = slug, bold, none, nil
    P.Refresh()
    mw:RunTimers(1000)
end

local function CheckNameColorOwners(mw, P, Suite)
    local db, fonts = mw.M.EnsureDB(), P.NameplateFonts
    local function Text() return mw.core.UF.Config.ResolveNameplateFont({}).text end
    db.nameplates = nil
    assert(P.WithHistory("Test", "test", function() return mw.M.GlobalPage.FontOverrideSetFor("nameplates", true) end))
    local prior = Suite.CopyValue(db.nameplates)
    local player, npc = unpack(fonts.NameColorRows())
    assert(player.set("CLASS") and Text().nameClassColor and mw.M.Undo(), "player edit cannot be undone")
    mw.world.widgets:ClearTimers()
    db = mw.M.EnsureDB()
    assert(Equal(db.nameplates, prior), "menu Undo did not recover color ownership")
    assert(player.set("CUSTOM") and fonts.NameColorTarget().set(0, 1, 0))
    local text = Text()
    assert(player.get() == "CUSTOM" and text.nameColor and text.nameColor.r == 0 and text.nameColor.g == 1
        and text.nameColor.b == 0, "a Suite player edit after Own text style did not reach the nameplate")
    assert(db.nameplates.fontStyle.npcNameRed == false and db.nameplates.fontStyle.nameNpcClassColor == false,
        "the player edit claimed the NPC settings")
    assert(P.WithHistory("Test", "test", function()
        mw.M.GlobalPage.FontOverrideSetFor("nameplates", false)
        return true
    end))
    assert(player.get() ~= "CUSTOM" and not Text().nameColor,
        "Core disabled the style but its edited color still reached the plate")
    assert(mw.M.Undo(), "disabling the edited plate style cannot be undone")
    mw.world.widgets:ClearTimers()
    db = mw.M.EnsureDB()
    assert(player.get() == "CUSTOM" and Text().nameColor and Text().nameColor.g == 1, "Undo lost the custom plate color")
    assert(player.set("DEFAULT") and npc.set("CLASS") and npc.get() == "CLASS" and Text().nameNpcClassColor,
        "a Suite NPC edit after Own text style did not reach the nameplate")
    db.nameplates = Suite.CopyValue(prior)
    local snapshot = Suite.ProfileIO.CaptureNameplateUndo()
    assert(npc.set("NPC") and Text().nameNpcColor and db.nameplates.fontStyle.nameClassColor == false)
    assert(Suite.HostBridge.ApplyNameplateSettings(snapshot) and Equal(db.nameplates, prior),
        "Suite undo did not recover the color mask")
    db.nameplates = nil
    assert(fonts.HostRows()[1].set("FRIZQT"))
    local shared = db.general.nameNpcClassColor
    db.general.nameNpcClassColor = true
    assert(npc.get() == "CLASS" and Text().nameNpcClassColor, "the first font edit froze the inherited NPC color")
    assert(mw.M.GlobalPage.FontTextColorModeGetFor("nameplates", "npc") == "CLASS",
        "the Core nameplate selector read the saved NPC color instead of the inherited color")
    db.general.nameNpcClassColor, db.nameplates = shared, nil
    P.Refresh()
    mw:RunTimers(1000)
end

-- Cancel in the picker of the custom player name color takes back everything its first pick stored.
local function CheckNameColorCycles(mw, P, Suite)
    local db, page, fonts = mw.M.EnsureDB(), mw.M.GlobalPage, P.NameplateFonts
    local general = db.general
    local prior, shared, red = db.nameplates, general.nameNpcClassColor, general.npcNameRed
    local npc = fonts.NameColorRows()[2]
    local function CheckClass(enabled, message)
        local text = mw.core.UF.Config.ResolveNameplateFont({}).text
        local mode = enabled and "CLASS" or "DEFAULT"
        assert(npc.get() == mode and page.FontTextColorModeGetFor("nameplates", "npc") == mode
            and text.nameNpcClassColor == enabled and Suite.ProfileIO.CaptureNameplateShared().nameplates.nameNpcClassColor == enabled, message)
    end
    local toggle = P.NameplatesHostOptions.HostRow("nameplates.fontOverride", {})
    for path = 1, 4 do
        local function Cycle()
            if path <= 2 then page.FontOverrideSetFor("nameplates", false) else toggle.set(false) end
            if path % 2 == 1 then assert(page.FontOverrideSetFor("nameplates", true)) else toggle.set(true) end
        end
        db.nameplates, general.nameNpcClassColor, general.npcNameRed = nil, true, false
        assert(fonts.HostRows()[1].set("FRIZQT"))
        general.nameNpcClassColor = false
        CheckClass(false, "editing the face claimed NPC Class")
        Cycle()
        CheckClass(false, "switching the style off and on claimed an inherited NPC color")
        general.nameNpcClassColor = true
        CheckClass(true, "the cycled style stopped following the shared NPC color")
        general.nameNpcClassColor = false
        db.nameplates = { fontOverride = true, nameNpcClassColor = true, fontStyle = { nameNpcClassColor = false } }
        Cycle()
        CheckClass(false, "a dormant masked NPC color became explicit")
        assert(npc.set("CLASS"))
        Cycle()
        CheckClass(true, "switching the style off and on lost the edited NPC color")
        general.nameNpcClassColor = true
        assert(npc.set("DEFAULT"))
        CheckClass(false, "explicit NPC Default did not override shared Class")
        Cycle()
        CheckClass(false, "switching the style off and on lost explicit NPC Default")
        assert(fonts.NameColorRows()[1].set("CUSTOM"))
        assert(fonts.NameColorTarget().set(0, 1, 0))
        P.NameplatesHostOptions.HostRow("nameplates.fontTextAlpha", {}).set(.8)
        Cycle()
        local spec = mw.core.UF.Config.ResolveNameplateFont({})
        local color = spec.text.nameColor
        assert(color and color.r == 0 and color.g == 1 and color.b == 0,
            "custom green changed when reactivating nameplate text through path " .. path)
        assert(spec.fontTextAlpha == .8, "reactivation replaced the saved alpha")
    end
    local before = general.nameColorMode
    general.nameColorMode = "CUSTOM"
    db.nameplates = { fontOverride = true, nameClassColor = true, fontStyle = { nameColorMode = false, nameClassColor = true } }
    assert(page.FontTextColorModeGetFor("nameplates", "player") == "CLASS" and fonts.NameColorRows()[1].get() == "CLASS"
        and mw.core.UF.Config.ResolveNameplateFont({}).text.nameClassColor, "shared Custom hid own plate Class")
    general.nameColorMode = before
    db.nameplates, general.nameNpcClassColor, general.npcNameRed = prior, shared, red
end

local function CheckCustomNameOwners(mw, P, Suite)
    local db, page, fonts = mw.M.EnsureDB(), mw.M.GlobalPage, P.NameplateFonts
    local player, npc = unpack(fonts.NameColorRows())
    local function Text() return mw.core.UF.Config.ResolveNameplateFont({}).text end
    local prior, shared = db.nameplates, db.general.nameNpcClassColor
    db.nameplates, db.general.nameNpcClassColor = nil, true
    assert(page.FontOverrideSetFor("nameplates", true) and player.set("CUSTOM"))
    assert(npc.get() == "CLASS" and page.FontTextColorModeGetFor("nameplates", "npc") == "CLASS"
        and Text().nameColor and not Text().nameNpcClassColor, "Custom hid the underlying inherited NPC choice")
    assert(player.set("DEFAULT") and Text().nameNpcClassColor, "leaving Custom did not resume inherited NPC Class")
    assert(player.set("CUSTOM"))
    local target = assert(fonts.NameColorTarget())
    local token = target.captureState()
    assert(target.set(0, 1, 0) and Text().nameColor.g == 1)
    page.FontOverrideSetFor("nameplates", false)
    assert(target.restoreState(token) and not Text().nameColor and player.get() == "DEFAULT",
        "Cancel after disabling the style reactivated the custom player color")
    for _, mask in ipairs({ {}, { npcNameRed = false } }) do
        assert(page.FontOverrideSetFor("nameplates", true) and player.set("CUSTOM"))
        assert(Suite.HostBridge.ApplyNameplateSettings({ nameplates = { fontOverride = false, fontStyle = mask } }))
        assert(not Text().nameColor and player.get() == "DEFAULT"
            and Suite.ProfileIO.CaptureNameplateShared().nameplates.nameColorMode == "DEFAULT",
            "a sparse mask bypassed switch-off in the live resolver")
    end
    db.nameplates, db.general.nameNpcClassColor = prior, shared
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
        { fontOverride = false, fontKey = "DORMANT", nameColorR = .1, nameColorB = .8, fontColorG = .5, fontTextAlpha = .8 },
        { fontOverride = true, nameColorMode = "CUSTOM", nameColorR = .1, noOutline = false },
        { fontOverride = true, nameColorMode = "DEFAULT", nameColorR = .1,
            fontStyle = { nameColorMode = false, nameClassColor = false, npcNameRed = false, fontSize = true } } }) do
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
    for _, active in ipairs({ true, false }) do
        local masked = { fontOverride = true, fontTextAlpha = .8, fontStyle = { nameColorMode = false, nameClassColor = false } }
        db.nameplates = active and masked or nil
        local picker = assert(P.NameplateFonts.NameColorTarget())
        local token = picker.captureState()
        db.nameplates = not active and masked or nil
        local prior = P.Suite.CopyValue(db.nameplates)
        assert(picker.set(0, 1, 0) and picker.restoreState(token) and Equal(db.nameplates, prior),
            "Cancel undid a scope change made before the first pick")
    end
    db.nameplates = nil
    local _, _, enable = P.NameplateFonts.DefaultColorTarget()
    assert(enable() and Text().text.nameCustomColor, "health shortcut replaced the inherited player color")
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

local function CheckFontList(host, flavor)
    local mw, P, Suite, MenuWorld = Open(host, flavor)
    local M = mw.M
    assert(M.RegisterFontOverviewProvider, "Global Font provider missing on Core 8")
    mw:Select("opt_fonts")
    local ui = assert(M.cache.opt_fonts.fontList, "missing Global Font list")
    local list = M.GlobalFontsParts.List
    local function Show(row)
        list.Select(ui, assert(row), true)
        mw:RunTimers()
        assert(ui.selected == row and ui.details:IsShown(), row.id)
    end
    do
        local bar = assert(ui.byId["actionbars.font"])
        if not bar.unavailable then
            ui.module._msuf2OnValueChanged(bar.group)
            mw:RunTimers()
            local function CheckParts(open)
                for _, key in ipairs({ "keybindFont", "macroFont", "countFont", "cooldownFont" }) do
                    local child = assert(ui.byId["actionbars." .. key], key)
                    assert(child.parent == bar and (child.top ~= nil) == open, "More did not cover " .. key)
                end
            end
            assert(bar.top and ui.pool[1].item == bar and ui.pool[1].more:IsShown(), "missing primary bar text")
            CheckParts(false)
            MenuWorld.FireScript(ui.pool[1].more, "OnClick", "LeftButton")
            CheckParts(true)
            MenuWorld.FireScript(ui.headers[1].toggle, "OnClick", "LeftButton")
            assert(not bar.top, "Action Bars did not close completely")
            CheckParts(false)
            MenuWorld.FireScript(ui.headers[1].toggle, "OnClick", "LeftButton")
            CheckParts(false)
            list.Clear(ui)
        end
    end
    -- Exercise every available text against the rules its own editor uses.
    local function CheckTypography(row)
        local keys = {}
        for _, rule in ipairs(row.style) do
            assert(row.spec.rules[rule.key] == rule, row.id .. " stale style rule " .. rule.key)
            keys[rule.key:lower()] = true
        end
        local function Has(suffix)
            for key in pairs(keys) do if key:sub(-#suffix) == suffix then return true end end
        end
        for _, suffix in ipairs({ "outline", "rendering", "shadowopacity", "shadowdistance" }) do
            assert(Has(suffix), row.id .. " lacks " .. suffix)
        end
        assert(Has("shadow") or row.mod == "damageMeter", row.id .. " lacks shadow switch")
        -- Blizzard supplies the per-line status colors of its Battle.net toast.
        assert(#row.swatches > 0 or row.mod == "bnetToast", row.id .. " lacks editable color")
        for _, rule in ipairs(row.swatches) do
            assert(row.spec.rules[rule.key] == rule and rule.color, row.id .. " wrong color " .. rule.key)
        end
        row:sample()
        assert(type(row.flags) == "string" and not (row.shadow and row.flags:find("SLUG", 1, true)), row.id .. " shadow on Slug")
    end
    local seen, count, available = {}, 0, 0
    for _, row in ipairs(ui.items) do
        assert(not seen[row.id], row.id)
        seen[row.id] = true
    end
    for _, id in ipairs(P.order) do
        for key, rule in pairs(P.catalog[id].rules) do
            if rule.font then
                local row = assert(ui.byId[id .. "." .. key], id .. "." .. key)
                assert(row.rule == rule and row.face and row.label ~= "", key)
                if row.unavailable then
                    assert(not row.top and (rule.hidden or not P.Available(id)), "unsupported text shown")
                else
                    Show(row)
                    assert(row:values()[1] and row:values()[1].value == "", key)
                    CheckTypography(row)
                    available = available + 1
                end
                count = count + 1
            end
        end
    end
    assert(count >= 78 and #ui.pool < 30, "catalog coverage or visible row budget")
    for _, kind in ipairs(Suite.NameplateKinds.List) do
        for _, part in ipairs({ "Name", "HealthText", "Cast", "Aura" }) do
            local row = assert(ui.byId["nameplates." .. kind .. part .. "Font"])
            assert(row.plate == kind and row.part == part, row.id .. " owns the wrong type")
            local size = kind .. (part == "Aura" and "AuraTime" or part) .. "Size"
            assert(row.sizeKey == size, row.id .. " controls " .. tostring(row.sizeKey))
            for _, rules in ipairs({ row.style, row.swatches }) do
                for _, other in ipairs(rules) do
                    local reminder = kind == "enemy" and part == "Name" and other.key == "focusReminderColor"
                    assert(reminder or Suite.NameplateKinds.KindOf(other.key) == kind, row.id .. " writes " .. other.key)
                end
            end
        end
    end
    local plates = assert(ui.byId.nameplates)
    Show(plates)
    assert(not ui.cards.buttons[3]:IsShown() and not ui.side:IsShown(), "protected name exposed character controls")
    do
        local db = M.EnsureDB()
        local g, old = db.general, db.nameplates
        local hp, power = g.colorHealthTextByHealth, g.colorPowerTextByType
        g.colorHealthTextByHealth, g.colorPowerTextByType = "HEALTH", true
        db.nameplates = { fontOverride = true }
        local targets = plates.invoke(list.CoreColors, plates)
        assert(targets[1]._msuf2ContextColorId == "font.default.nameplates"
            and not targets[1].label:find("Shared", 1, true), "local plate default mislabeled as shared")
        for _, target in ipairs(targets) do
            local key = target._msuf2ContextColorId or ""
            assert(not key:match("^power%.") and not key:match("^health%."), "plate offered unrelated color " .. key)
        end
        assert(#ui.global.invoke(list.CoreColors, ui.global) >= 5, "shared color targets missing")
        local playerMode = g.nameColorMode
        g.nameColorMode = "CUSTOM"
        db.nameplates = { fontOverride = false, fontStyle = { nameColorMode = true } }
        list.Refresh(ui)
        assert(plates.custom and plates.tint ~= "CUSTOM", "active sparse name color was not listed")
        db.nameplates.fontStyle.nameColorMode = false
        list.Refresh(ui)
        assert(not plates.custom and plates.tint == "CUSTOM", "inactive sparse name color was listed")
        g.nameColorMode = playerMode
        g.colorHealthTextByHealth, g.colorPowerTextByType, db.nameplates = hp, power, old
    end
    local names, values = ui.byId["damageMeter.namesFont"], ui.byId["damageMeter.valuesFont"]
    assert(names.names and not values.names, "name shortening on numeric values")
    Show(names)
    local config = Suite.Suite.Config("damageMeter")
    local saved = config.nameMaxChars
    local f = names:fields()[1]
    if f.get() then f.set(false) end
    assert(config.nameMaxChars == 0, "full name did not clear limit")
    list.Refresh(ui)
    MenuWorld.FireScript(ui.namesButton, "OnClick", "LeftButton")
    assert(not names.top and not values.top, "zero limit appeared under active shortening")
    f.set(true)
    list.Refresh(ui)
    assert(names.top and names.shortened and names.limit == config.nameMaxChars, "meter shortening not indexed")
    assert(not values.top and ui.namesCount == #ui.visible, "unrelated text in the active filter")
    list.Clear(ui)
    local cd = assert(ui.byId["cooldownManager.font"])
    assert(#cd.swatches == 5 and cd.swatches[1].key == "cdColor" and cd.swatches[5].key == "urgentColor", "CDM text colors")
    local nav = ui.byId["navigation.font"]
    local tints = {}
    for _, rule in ipairs(nav.swatches) do tints[rule.key] = true end
    assert(tints.textColor and tints.detailColor and tints.distanceColor and not tints.waypointColor, "navigation text and waypoint color mixed")
    for _, rule in ipairs(ui.byId["lootRolls.font"].style) do
        assert(rule.key ~= "timerSize" and rule.key ~= "buttonsSize", "geometry listed as font size")
    end
    assert(config.nameMaxChars == (saved > 0 and saved or 12), "name length not restored")
    local custom = config.namesFontCustom
    local before = config.namesFont
    P.Set("damageMeter", "namesFontCustom", false)
    list.Refresh(ui)
    assert(names.enabled and names.linked and names.value == config.font, "inherited font cannot be edited directly")
    local previous = { namesFont = before, namesFontCustom = custom, nameMaxChars = saved, namesOutline = config.namesOutline,
        namesRendering = config.namesRendering, namesShadowOpacity = config.namesShadowOpacity, namesShadowDistance = config.namesShadowDistance }
    local chosen = names:values()[2].value
    names:set(chosen)
    list.Refresh(ui)
    assert(config.namesFontCustom and names.custom and not names.linked and config.namesFont == chosen, "first edit failed to unlink")
    assert(config.namesRendering == config.rendering and config.namesOutline == config.outline, "first edit changed unrelated style")
    assert(names:fields().owner.set(false) ~= false)
    list.Refresh(ui)
    assert(names.linked and config.namesFont == chosen, "linking destroyed the saved choice")
    names:fields().owner.set(true)
    list.Refresh(ui)
    assert(not names.linked and names.value == chosen, "custom mode lost the saved choice")
    P.SetMany("damageMeter", previous)

    do
        local left, heat = config.leftClassColor, config.valueHeat
        assert(P.SetMany("damageMeter", { leftClassColor = true, valueHeat = true }))
        list.Refresh(ui)
        assert(names.custom and names.ownColors and not names.ownStyle, "class-colored names counted as a style")
        assert(values.custom and values.ownColors, "value heat not listed as a color override")
        assert(P.SetMany("damageMeter", { leftClassColor = left, valueHeat = heat }))
    end

    local function ActiveSlot(pool, id)
        for _, widget in pairs(ui.slots[pool]) do
            if widget:IsShown() and widget.field and widget.field.id == id then return widget end
        end
        error("Global Font control missing " .. id)
    end
    local function FontButton(row)
        Show(row)
        for _, view in ipairs(ui.pool) do if view.item == row then return view.drop end end
        error("Global Font row missing " .. row.id)
    end
    local function SetSlider(field, value)
        field:SetValue(value)
        MenuWorld.FireScript(field, "OnValueChanged", value)
    end
    do
        local id = "damageMeter"
        local keys = { "enabled", "rendering", "outline", "rightSize", "valuesFontCustom", "valuesRendering", "valuesOutline",
            "valuesShadowDistance", "valuesShadowOpacity", "rightColor", "rightClassColor", "valueHeat" }
        local restore = {}
        for _, key in ipairs(keys) do restore[key] = config[key] end
        assert(P.SetMany(id, { enabled = true, rendering = 3, outline = 2, valuesFontCustom = false, valuesOutline = 6,
            valuesRendering = 1, valuesShadowOpacity = 75, valuesShadowDistance = 3, rightClassColor = true, valueHeat = false }))
        Show(values)
        local function Slot(kind, key) return ActiveSlot(kind, values.id .. "." .. key) end
        local function Local(key) return P.RuleRow("suite_damageMeter", id, values.spec.rules[key]) end
        assert(values.linked and values.enabled and ui.styleOwner.buttons[1]._msuf2Active, "inherited style needs a visible source")
        assert(Local("valuesOutline").get() == 2 and Local("valuesRendering").get() == 3, "local editor used the dormant style")
        local size = config.rightSize == 14 and 15 or 14
        SetSlider(Slot("slider", "rightSize"), size)
        mw:RunTimers()
        assert(config.rightSize == size and not config.valuesFontCustom, "size detached the font")
        for _, name in ipairs({ "damageMeter.font", "damageMeter.detailsFont" }) do
            for _, item in ipairs(assert(ui.byId[name]):fields()) do
                assert(not (item.id and item.id:match("ClassColor$")), "duplicate color mode in " .. name)
            end
        end
        local color = Slot("segment", "colorMode")
        MenuWorld.FireScript(color.buttons[3], "OnClick", "LeftButton")
        mw:RunTimers()
        assert(not config.rightClassColor and config.valueHeat and not config.valuesFontCustom, "value modes conflict")
        local picker = assert(values:colors()[1])
        local savedColor = picker.captureState()
        assert(picker.set(1, 0, 0) and config.rightColor == "ff0000" and not config.valueHeat, "fixed color stayed dormant")
        picker.restoreState(savedColor)
        mw:RunTimers()
        assert(config.valueHeat and not config.rightClassColor and not config.valuesFontCustom, "picker cancel lost the gradient")
        local toggle = Slot("toggle", "shadow")
        assert(toggle:IsEnabled() and not toggle:GetChecked() and toggle._msuf2SwitchKnob, "Slug has no actionable switch")
        local choose, popup = nil, M.Widgets.OpenDropdown
        M.Widgets.OpenDropdown = function(anchor, options, _, fn)
            assert(anchor == toggle and #options == 2 and options[1].value == "SMOOTH" and options[2].value == "SHARP")
            choose = fn
        end
        local steps = #M.historyUndo
        MenuWorld.FireScript(toggle, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(choose and not config.valuesFontCustom and #M.historyUndo == steps, "opening a choice must not write")
        local stale = choose
        Show(names)
        stale("SMOOTH")
        assert(not config.valuesFontCustom, "old rendering popup was retargeted")
        Show(values)
        toggle = Slot("toggle", "shadow")
        MenuWorld.FireScript(toggle, "OnClick", "LeftButton")
        mw:RunTimers()
        Suite.Registry.profiles = Suite.Registry.profiles + 1
        choose("SHARP")
        assert(not config.valuesFontCustom and #M.historyUndo == steps, "old rendering popup wrote across Suite profiles")
        list.Refresh(ui)
        toggle = Slot("toggle", "shadow")
        MenuWorld.FireScript(toggle, "OnClick", "LeftButton")
        mw:RunTimers()
        M.Widgets.OpenDropdown = popup
        choose("SHARP")
        mw:RunTimers()
        assert(config.valuesFontCustom and config.valuesOutline == 5 and config.valuesRendering == 2 and config.rendering == 3
            and config.outline == 2 and #M.historyUndo == steps + 1, "rendering + shadow were not one role edit")
        assert(Slot("slider", "valuesShadowOpacity"):IsShown() and Local("valuesRendering").get() == 2, "desynchronized local shadow")
        assert(M.Undo(), "combined shadow edit has no Undo")
        mw:RunTimers()
        assert(not P.Get(id, "valuesFontCustom") and P.Get(id, "valuesOutline") == 6 and P.Get(id, "valuesShadowOpacity") == 75,
            "Undo did not restore the dormant style")
        Local("valuesRendering").set(1)
        mw:RunTimers()
        assert(not values.linked and Slot("dropdown", "valuesRendering"):GetValue() == 1, "local direct edit not reflected globally")
        assert(P.SetMany(id, restore))
        mw:RunTimers()
        config = Suite.Suite.Config(id)
    end
    local plateConfig = Suite.Suite.Config("nameplates")
    do
        local row = assert(ui.byId["nameplates.neutralNameFont"])
        local health = assert(ui.byId["nameplates.neutralHealthTextFont"])
        assert(P.SetMany("nameplates", { neutralLook = 3, enemy = true }))
        Show(row)
        assert(row.parentId == "nameplates" and row.enabled and row.linked and row.names, "neutral name did not start linked")
        local render = ActiveSlot("dropdown", row.id .. ".neutralTextRendering")
        local hits = 0
        for _, field in ipairs(row:fields()) do
            if field.id:find("Rendering", 1, true) then hits = hits + 1 end
        end
        assert(hits == 1 and render:IsEnabled(), "neutral rendering hidden among duplicate or disabled fields")
        local nextRender = render:GetValue() == 1 and 2 or 1
        render._msuf2OnValueChanged(nextRender)
        mw:RunTimers()
        assert(row.custom and not row.linked and health.linked and P.Get("nameplates", "neutralTextRendering") == nextRender,
            "editing a name must leave health text linked")
        MenuWorld.FireScript(ui.styleOwner.buttons[1], "OnClick", "LeftButton")
        mw:RunTimers()
        assert(row.linked and health.linked, "failed to relink the neutral name")
        local other = P.Get("nameplates", "enemyNameMaxChars")
        ActiveSlot("dropdown", row.id .. ".format")._msuf2OnValueChanged(2)
        mw:RunTimers()
        local chars = ActiveSlot("slider", row.id .. ".neutralNameMaxChars")
        SetSlider(chars, 9)
        mw:RunTimers()
        assert(row.shortened and row.limit == 9 and row.ownNames and row.linked and health.linked,
            "per-type name limit must be independent of typography")
        assert(P.Get("nameplates", "enemyNameMaxChars") == other, "neutral shortening changed enemy length")
        ActiveSlot("dropdown", row.id .. ".format")._msuf2OnValueChanged(1)
        mw:RunTimers()
        assert(not row.shortened and row.ownNames, "full name did not release its width limit")
        ActiveSlot("dropdown", row.id .. ".format")._msuf2OnValueChanged(0)
        mw:RunTimers()
        assert(row.sharedNames and not row.ownNames and not P.Get("nameplates", "neutralNameShorteningOverride"),
            "name limit did not reconnect to Nameplates")
        assert(P.SetMany("nameplates", { neutralNameSizeOverride = 19, neutralNameColorEnabled = true, neutralLook = 2 }))
        list.Refresh(ui)
        for _, role in ipairs({ row, health, assert(ui.byId["nameplates.neutralCastFont"]) }) do
            Show(role)
            assert(not role.enabled and not role.shared and not role.custom and role.reason and ui.info:IsShown()
                and not ui.styleOwner:IsShown(), "Blizzard-managed text hid its owner or counted an inactive edit: " .. role.id)
        end
        assert(P.Set("nameplates", "neutralLook", 3))
        list.Refresh(ui)
        assert(row.enabled and row.size == 19 and row.custom, "returning from Blizzard lost independent name settings")
        assert(P.SetMany("nameplates", { neutralNameSizeOverride = 0, neutralNameColorEnabled = false }))
        local db = M.EnsureDB()
        local saved = db.nameplates
        db.nameplates = { fontOverride = true, fontTextAlpha = .8, nameColorMode = "CUSTOM",
            nameColorR = .95, nameColorG = .25, nameColorB = .15 }
        list.Refresh(ui)
        for _, role in ipairs({ row, health, ui.byId["nameplates.neutralCastFont"] }) do
            role:sample()
            assert(role.alpha == .8, "shared opacity missing from " .. role.id)
        end
        assert(row.r == .95 and row.g == .25 and row.b == .15, "preview ignored the shared name color")
        db.nameplates = saved
    end
    local npc = ui.byId["nameplates.friendlyNpcNameFont"]
    Show(npc)
    local friendly = plateConfig.friendlyNameSizeOverride
    local size = ActiveSlot("slider", npc.id .. ".friendlyNpcNameSize")
    SetSlider(size, 20)
    mw:RunTimers()
    assert(plateConfig.friendlyNpcNameSizeOverride == 20 and plateConfig.friendlyNameSizeOverride == friendly,
        "NPC size changed a friendly player")
    assert(npc.custom and npc.size == 20, "shared typography hid a local size")
    SetSlider(size, 0)
    mw:RunTimers()
    assert(not npc.custom and npc.size ~= 20, "removing size did not release it")
    assert(P.SetMany("nameplates", { enemyLook = 1, friendlyLook = 2, neutralLook = 2, friendlyNpcLook = 2 }))
    list.Refresh(ui)
    assert(plates.nameLock and ui.byId["nameplates.enemyNameFont"].names, "wrong width gate for mixed looks")
    do
        local enemy = ui.byId["nameplates.enemyNameFont"]
        local was, active, mode = plateConfig.enemy, P.Get("nameplates", enemy.formatKey), plateConfig.enemyNameFormat
        assert(P.SetMany("nameplates", { enemy = true, [enemy.formatKey] = true, enemyNameFormat = 2 }))
        list.Refresh(ui)
        assert(enemy.shortened and enemy.limit > 0, "active name width missing")
        assert(P.Set("nameplates", "enemy", false))
        list.Refresh(ui)
        assert(enemy.names and not enemy.shortened, "disabled plate listed as actively shortened")
        assert(P.SetMany("nameplates", { enemy = was, [enemy.formatKey] = active, enemyNameFormat = mode }))
    end
    assert(P.SetMany("nameplates", { friendlyNpcLook = 3, friendlyNpcNameColorEnabled = true, friendlyNpcNameColor = "ff0000" }))
    list.Refresh(ui)
    assert(not plates.nameLock and npc.custom and npc.hasColors, "shared typography hid a local name color")
    Show(npc)
    assert(npc.r == 1 and npc.g == 0 and npc.b == 0, "name preview did not use active color")

    local cast = ui.byId["nameplates.enemyCastFont"]
    assert(P.SetMany("nameplates", { enemyLook = 3, enemyCastEnabled = 2,
        enemyCastTimeEnabled = true, enemyCastSizeOverride = 0, enemyCastTimeSize = 17 }))
    list.Refresh(ui)
    assert(cast.shared and cast.custom, "local plate time size missing from Overrides")
    assert(P.Set("nameplates", "enemyCastTimeEnabled", false))
    list.Refresh(ui)
    assert(not cast.custom, "disabled cast time counted as active")
    assert(P.SetMany("nameplates", { enemyCastTimeEnabled = true, enemyCastTimeSize = 0 }))
    list.Refresh(ui)
    assert(not cast.custom, "inherited plate time size listed as own")
    local bars = Suite.Suite.Config("dataTexts")
    local shared = ui.byId["dataTexts.font"]
    local font = shared:values()[2].value
    do
        local useClass = bars.valueClassColor
        assert(P.Set("dataTexts", "valueClassColor", true))
        list.Refresh(ui)
        assert(shared.ownColors, "bar class colors not categorized as colors")
        for _, tint in ipairs(shared:colors()) do
            assert(tint.label ~= P.Tr(shared.spec.rules.valueColor.label), "class-colored bar offered a dormant value tint")
        end
        assert(P.Set("dataTexts", "valueClassColor", useClass))
    end
    for bar = 1, 3 do
        local prefix = "bar" .. bar
        local barRow = ui.byId["dataTexts." .. prefix .. "Font"]
        if not bars[prefix .. "Enabled"] then
            Show(barRow)
            assert(not ui.styleOwner.buttons[2]:IsEnabled(), "disabled bar gate")
        end
        assert(P.SetMany("dataTexts", { font = font, fontSize = 17, [prefix .. "Enabled"] = true, [prefix .. "StyleOverride"] = false,
            [prefix .. "Font"] = "", [prefix .. "FontSize"] = 9 }))
        Show(barRow)
        local toggle = ui.styleOwner.buttons[2]
        MenuWorld.FireScript(toggle, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(bars[prefix .. "Enabled"] == true and bars[prefix .. "StyleOverride"]
            and bars[prefix .. "FontSize"] == 9 and bars[prefix .. "Font"] == "", "explicit Custom did not restore the saved bar")
        MenuWorld.FireScript(ui.styleOwner.buttons[1], "OnClick", "LeftButton")
        mw:RunTimers()
        local height = ActiveSlot("slider", barRow.id .. "." .. prefix .. "FontSize")
        assert(height:GetValue() == 17 and not bars[prefix .. "StyleOverride"], "bar did not show inherited size")
        SetSlider(height, 18)
        mw:RunTimers()
        assert(bars[prefix .. "StyleOverride"] and bars[prefix .. "Font"] == font and bars[prefix .. "FontSize"] == 18,
            "direct edit did not snapshot the visible bar")
        if bar == 1 then
            assert(P.SetMany("dataTexts", { bar1FontRendering = 3, bar1TextOutline = 4 }))
            mw:RunTimers()
            local outline = ActiveSlot("dropdown", barRow.id .. ".bar1TextOutline")
            assert(outline:GetValue() == 1 and bars.bar1TextOutline == 4, "Slug did not mask the saved monochrome outline")
            outline._msuf2OnValueChanged(4)
            mw:RunTimers()
            assert(outline._msuf2DropdownListSelect and bars.bar1FontRendering == 3, "monochrome changed Slug silently")
            outline._msuf2DropdownListSelect("SHARP")
            M.Widgets.CloseDropdown()
            mw:RunTimers()
            assert(bars.bar1FontRendering == 2 and bars.bar1TextOutline == 4 and outline:GetValue() == 4,
                "monochrome selection did not restore the compatible outline")
        end
    end

    local chat = ui.byId["chat.font"]
    local testFont = chat:values()[2].value
    local button = FontButton(chat)
    MenuWorld.FireScript(button, "OnClick", "LeftButton")
    assert(P.W.IsDropdownOpen(button))
    local original = P.Get("chat", "font")
    Suite.Registry.profiles = Suite.Registry.profiles + 1
    button._msuf2OnValueChanged(testFont)
    P.W.CloseDropdown()
    assert(P.Get("chat", "font") == original, "font dropdown wrote across profiles")

    Show(names)
    assert(P.Set("damageMeter", "nameMaxChars", 16))
    mw:RunTimers()
    local slider = ActiveSlot("slider", "damageMeter.namesFont.nameMaxChars")
    slider._msuf2SliderActive = true
    SetSlider(slider, 27)
    assert(config.nameMaxChars == 16, "slider wrote before release")
    Suite.Registry.profiles = Suite.Registry.profiles + 1
    MenuWorld.FireScript(slider, "OnMouseUp", "LeftButton")
    assert(config.nameMaxChars == 16, "slider wrote across profiles")
    slider._msuf2SliderActive = nil
    list.Refresh(ui)
    local box = slider.editBox
    MenuWorld.FireScript(box, "OnEditFocusGained")
    box:SetText("19")
    MenuWorld.FireScript(box, "OnEnterPressed")
    assert(slider:GetValue() == 19, "valid typed length rejected")
    MenuWorld.FireScript(box, "OnEditFocusLost")
    SetSlider(slider, 16)
    for _, action in ipairs({ "OnEnterPressed", "OnEditFocusLost" }) do
        list.Refresh(ui)
        local box = slider.editBox
        MenuWorld.FireScript(box, "OnEditFocusGained")
        box:SetText("27")
        Suite.Registry.profiles = Suite.Registry.profiles + 1
        MenuWorld.FireScript(box, action)
        if action == "OnEnterPressed" then MenuWorld.FireScript(box, "OnEditFocusLost") end
        assert(slider:GetValue() == 16 and config.nameMaxChars == 16, "typed length survived a profile switch " .. action)
    end
    assert(P.Set("damageMeter", "nameMaxChars", 0))
    Suite.Registry.profiles = Suite.Registry.profiles + 1
    list.Refresh(ui)
    names:fields()[1].set(true)
    assert(config.nameMaxChars == 12, "remembered another profile's length")
    assert(P.SetMany("actionbars", { font = font, countFont = "", countFontOverride = true,
        countFontOutline = 2, fontRendering = 1, countColor = "ff0000" }))
    mw:RunTimers()
    local countRow = ui.byId["actionbars.countFont"]
    Show(countRow)
    assert(countRow.face == font and countRow.flags:find("THICKOUTLINE", 1, true) and countRow.r == 1
        and countRow.g == 0 and countRow.b == 0, "inherited face lost own color or outline")
    for _, name in ipairs({ "pulseNameFont", "pulseCountFont" }) do
        local pulse = ui.byId["cooldownManager." .. name]
        if pulse and not pulse.unavailable then
            assert(pulse.value == "" and pulse.source == P.Tr("Blizzard default") and pulse.face == "",
                "the pulse inherited the bar font: " .. name)
        end
    end
    do
        local rep = ui.byId["reputationBar.font"]
        if rep and not rep.unavailable then
            local saved = P.Get("reputationBar", "outline")
            for mode, expected in ipairs({ "OUTLINE", "", "OUTLINE", "THICKOUTLINE" }) do
                P.Set("reputationBar", "outline", mode)
                rep:sample()
                assert(rep.flags == P.S.FontFlags(expected, P.Get("reputationBar", "fontRendering")),
                    "reputation preview outline mismatch for mode " .. mode)
            end
            P.Set("reputationBar", "outline", saved)
        end
    end
    local xp = ui.byId["xpBar.xpTextFont"]
    if not xp.unavailable then
        assert(P.SetMany("xpBar", { look = 4, separateTextColor = false }))
        local targets = xp:colors()
        local tint = "msufsuite.xpBar.xpTextColor"
        assert(#targets == 2 and targets[1].settingKey == tint and targets[2].settingKey == "msufsuite.xpBar.customBorder",
            "role or shared XP color missing")
        assert(P.Set("xpBar", "separateTextColor", true))
        targets = xp:colors()
        assert(#targets == 2 and targets[1].settingKey == tint and targets[2].settingKey == "msufsuite.xpBar.customText",
            "role or separate XP color missing")
        assert(P.SetMany("xpBar", { look = 1, separateTextColor = false }))
        list.Refresh(ui)
        local personal = xp:colors()
        assert(xp.hasColors and #personal == 1 and personal[1].settingKey == tint, "shared XP tint leaked to a different look")
        local savedTint = P.Get("xpBar", "xpTextColor")
        personal[1].set(1, 0, 0)
        xp:sample()
        assert(P.Get("xpBar", "xpTextColor") == "ff0000" and xp.r == 1 and xp.g == 0 and xp.b == 0, "XP tint owner mismatch")
        P.Set("xpBar", "xpTextColor", savedTint)
        for _, field in ipairs(xp:fields()) do
            if field.id == xp.id .. ".separateTextColor" then assert(not field.enabled(), "inactive XP toggle enabled") end
        end
    end

    local action = Suite.Suite.Config("actionbars")
    action.font, action.countFont, action.countFontOverride = "Expressway", "FRIZQT", false
    list.Refresh(ui)
    ui.search:SetText("Friz Quadrata")
    MenuWorld.FireScript(ui.search, "OnTextChanged", true)
    assert(countRow.top and countRow.face == "Expressway", "search missed inactive saved font")
    list.Clear(ui)

    local chatConfig = Suite.Suite.Config("chat")
    for _, alias in ipairs({ "FRIZQT", "Friz Quadrata TT", testFont, "Fonts\\Missing-Font-A1.ttf" }) do
        chatConfig.font = alias
        list.Refresh(ui)
        local missing = alias:find("Missing", 1, true) ~= nil
        local choice
        for _, option in ipairs(chat:values()) do if option.value == alias then choice = option end end
        assert(choice and (choice.text:find("Unavailable", 1, true) ~= nil) == missing, "alias dropdown " .. alias)
        assert(chatConfig.font == alias and (chat.fontText:find("Unavailable", 1, true) ~= nil) == missing, "alias read " .. alias)
    end
    chatConfig.font = original

    local spec = ui.byId["characterPanel.headerSpecializationFont"]
    assert((spec.top == nil) == (flavor == "Forever" or not P.Available("characterPanel")), "profile-only specialization shown")
    assert(P.SetMany("dataTexts", Suite.DataTextBarCreationValues(bars, 4)))
    assert(P.SetMany("dataTexts", { bar4Enabled = true, bar4StyleOverride = true, bar4Font = font, bar4Name = "Raid clock" }))
    mw:RunTimers()
    list.Refresh(ui)
    local added = ui.byId["dataTexts.bar4Font"]
    assert(added and added.enabled and added.face == font and added.top and added.label:find("Raid clock", 1, true),
        "added Data Bar missing")
    Show(added)
    assert(P.SetMany("dataTexts", Suite.DataTextBarRemovalValues(bars, 2)))
    list.Refresh(ui)
    assert(not ui.byId["dataTexts.bar2Font"] and ui.selected == ui.byId[added.id], "Data Bar deletion broke selection")
    assert(P.SetMany("dataTexts", Suite.DataTextBarRemovalValues(bars, 4)))
    list.Refresh(ui)
    assert(not ui.byId[added.id] and not ui.selected and not ui.details:IsShown(), "deleted bar left a live editor")
    chat = ui.byId["chat.font"]

    Load(root, mw.world, "MSUF_Suite_Modules", {})
    Load(root, mw.world, "MSUF_Suite_Tooltips", {})
    local tips = ui.byId["tooltips.health"]
    local card = Suite.Tooltips.ItemTooltipCard
    assert(card.Set("unitHealth", "show") and card.Set("unitHealthTextFormat", "percent"))
    list.Refresh(ui)
    Show(tips)
    assert(tips.enabled and not Suite.Skin.LoadedEngine() and #tips:colors() == 1, "wrong tooltip owner")
    local saved = card.CaptureColor("unitHealthTextColor")
    assert(card.SetUnitBarColor("unitHealthTextColor", .2, .4, .9, .25))
    list.Refresh(ui)
    assert(tips.custom and tips.value == "" and tips.caption, "custom tooltip color missing from Overrides")
    for _, view in ipairs(ui.pool) do
        if view.item == tips then
            local _, _, _, alpha = view.example:GetTextColor()
            assert(alpha == .25, "tooltip example lost text alpha")
        end
    end
    card.RestoreColor(saved)
    local tipSize = ActiveSlot("slider", tips.id .. ".unitHealthTextSize")
    SetSlider(tipSize, 17)
    mw:RunTimers()
    assert(tips.custom and tips.size == 17 and card.Setting("unitHealthTextSize") == 17,
        "local tooltip size missing from Overrides")
    assert(card.Set("unitHealth", "native"))
    list.Refresh(ui)
    assert(not tips.enabled and not tips.hasColors and not tips.custom and tips.size == nil and not tipSize:IsShown(), "native health used custom typography")
    assert(card.Set("unitHealth", "show"))
    list.Refresh(ui)
    assert(tips.custom and tips.size == 17, "saved tooltip size was lost")
    assert(card.Set("unitHealthTextFormat", "off"))
    list.Refresh(ui)
    assert(not tips.custom and tips.size == nil and not tipSize:IsShown(), "inactive tooltip size marked as live")
    assert(card.Set("unitHealthTextFormat", "percent"))
    list.Refresh(ui)
    SetSlider(ActiveSlot("slider", tips.id .. ".unitHealthTextSize"), 0)
    list.Refresh(ui)
    assert(not tips.custom, "tooltip still marked after restoring size and color")
    local tipButton = FontButton(tips)
    MenuWorld.FireScript(tipButton, "OnClick", "LeftButton")
    tipButton._msuf2OnValueChanged(testFont)
    P.W.CloseDropdown()
    mw:RunTimers()
    assert(Suite.Tooltips.ItemTooltipCard.Setting("unitHealthTextFont") == testFont and not Suite.Skin.LoadedEngine(),
        "tooltip font selected through the skin engine")

    do
        local power = assert(ui.byId["tooltips.power"])
        assert(card.Set("unitPower", true) and card.Set("unitValueText", true))
        assert(card.Set("unitPowerTextRendering", 1) and card.Set("unitPowerTextShadow", 2))
        list.Refresh(ui)
        Show(power)
        assert(#power:colors() == 1 and #power:fields() == 6 and power.size ~= nil, "missing tooltip power controls")
        SetSlider(ActiveSlot("slider", power.id .. ".unitPowerTextSize"), 16)
        mw:RunTimers()
        assert(power.size == 16 and card.Setting("unitHealthTextSize") == 0, "power text resized health")
        local fields = power:fields()
        assert(fields[5].kind == "slider" and fields[5].id == power.id .. ".unitPowerTextShadowOpacity")
        assert(fields[4].enabled() and fields[5].enabled() and fields[6].enabled())
        assert(card.Set("unitPowerTextRendering", 3))
        assert(#power:fields() == 4 and fields[4].enabled() and fields[4].chooseRendering and not fields[5].enabled() and not fields[6].enabled(),
            "Slug must offer a rendering choice without enabling shadow metrics")
        assert(card.Set("unitPowerTextRendering", 1) and card.Set("unitPowerTextShadow", 1))
        assert(#power:fields() == 4 and fields[4].enabled() and not fields[5].enabled() and not fields[6].enabled())
        assert(card.Set("unitValueText", false))
        list.Refresh(ui)
        assert(not power.size and #power:fields() == 0, "inactive power text still live")
    end

    -- The synthetic host opens a history session before loading Suite. Capture the now registered roots.
    M.SyncExternalHistoryState()
    button = FontButton(chat)
    local refresh, runs = list.Refresh, 0
    list.Refresh = function(...) runs = runs + 1 return refresh(...) end
    MenuWorld.FireScript(button, "OnClick", "LeftButton")
    button._msuf2OnValueChanged(testFont)
    P.W.CloseDropdown()
    mw:RunTimers()
    list.Refresh = refresh
    assert(P.Get("chat", "font") == testFont and runs == 1, "list refreshed " .. runs .. " times")
    assert(M.Undo() and P.Get("chat", "font") == original, "chat font did not undo")
    print("PASS Global Font " .. flavor .. " " .. available .. "/" .. count .. " Suite texts available, "
        .. #ui.pool .. " visible buttons")
end

local function Verify(host, flavor)
    CheckFontList(host, flavor)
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
        -- This probe needs the menu scheduler live. The later isolated Undo cases discard pending HUD timers.
        CheckSlugOutline(mw, P)
        CheckResetPosition(mw, P, Suite, preview)
        CheckNameColorOwners(mw, P, Suite)
        CheckNameColorCycles(mw, P, Suite)
        CheckCustomNameOwners(mw, P, Suite)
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
