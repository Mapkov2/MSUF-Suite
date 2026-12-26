-- The installer across a session, through the real Suite core
-- (suite_installer_harness.lua): what an earlier session left behind in a
-- profile store or in the installer's own window.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")

-- A skin profile can outlive its MSUF twin: a rename or delete while the skin
-- addon was disabled never reached the skin store. The factory install takes
-- the next free name instead of failing on every attempt.
do
    local stale = { enabled = true, stale = true }
    local skin = H.FakeSkin({ Default = { enabled = true }, ["Modern Raid UI"] = stale }, "Default")
    local Suite = H.Setup({ root = root, forever = true, addons = { MSUF_Suite_Skin = true } })
    assert(not MSUF_GlobalDB.profiles["Modern Raid UI"] and not Suite.Database.GetProfile("Modern Raid UI"))
    local frame = H.Install(Suite)
    assert(MSUF_ActiveProfile == "Modern Raid UI 2", "the install failed: " .. tostring(frame.status.text))
    assert(Suite.RootDB.installation.status == "complete", "the installation is still pending")
    assert(skin.Database.GetActiveProfileName() == "Modern Raid UI 2", "the new skin profile is not active")
    assert(skin.Database.GetProfile("Modern Raid UI") == stale, "the older skin profile was replaced")
    assert(#H.reported == 0, "a call raised: " .. tostring(H.reported[1]))
end

-- A compact Suite profile still owns its name even if its payload cannot
-- be decoded. Checking for an available name must not materialize it.
do
    MapkoSkin = nil
    local suite = H.Setup({ root = root, forever = true })
    local name, occupied = "Modern Raid UI", "MSUF3:invalid packed profile"
    local database = suite.Database
    suite.RootDB.profiles[name] = occupied
    local read = database.GetProfile
    database.GetProfile = function(target)
        assert(target ~= name, "setup decoded an inactive profile to allocate a name")
        return read(target)
    end
    local requested
    suite.SuiteProfiles.InstallFactory = function(target)
        requested = target
        return false, "test stops before profile install"
    end
    assert(suite.Installer.Open())
    local ok, reason = suite.Installer.Apply()
    assert(not ok and reason == "test stops before profile install" and requested == name .. " 2",
        "setup chose " .. tostring(requested) .. " for reserved name " .. name)
    assert(suite.RootDB.profiles[name] == occupied, "setup replaced an unreadable stored profile")
end

-- Setup reopened in the same session starts again at 100 percent: the slider
-- shows the scale the label shows and Install applies.
do
    local Suite = H.Setup({ root = root, forever = true })
    assert(Suite.Installer.Open())
    local f = _G.MSUFSuiteInstallFrame
    for _ = 1, 4 do f.next.scripts.OnClick() end
    f.scaleToggle.scripts.OnClick()
    f.presets[3].scripts.OnClick()
    assert(f.scaleSlider:GetValue() == 0.7 and f.scaleLabel:GetText() == "70%", "the Medium preset was not chosen")
    f.close.scripts.OnClick()
    assert(Suite.Installer.Open())
    for _ = 1, 4 do f.next.scripts.OnClick() end
    f.scaleToggle.scripts.OnClick()
    assert(f.scaleLabel:GetText() == "100%", "the reopened setup does not start at 100 percent")
    assert(f.scaleSlider:GetValue() == 1, "the slider still shows the previous session's "
        .. tostring(f.scaleSlider:GetValue()) .. " while the scale is 100 percent")
    f.next.scripts.OnClick()
    f.next.scripts.OnClick()
    local applied = H.appliedScales[#H.appliedScales]
    assert(applied and applied.global and applied.global.scale == 1, "Install applied another scale")
    assert(#H.reported == 0, "a call raised: " .. tostring(H.reported[1]))
end

-- /msufsuite in combat says why setup does not open.
do
    local Suite = H.Setup({ root = root, forever = true })
    H.combat = true
    SlashCmdList.MSUFSUITEINSTALL("")
    assert(not Suite.Installer.IsOpen(), "setup opened in combat")
    assert(H.chat[#H.chat] == "MSUF Suite: " .. Suite.Text("Not available in combat."),
        "/msufsuite in combat gave no feedback")
    H.combat = false
    SlashCmdList.MSUFSUITEINSTALL("")
    assert(Suite.Installer.IsOpen(), "setup did not open after combat")
end

for _, forever in ipairs({ false, true }) do
    local Suite = H.Setup({ root = root, forever = forever })
    local db = Suite.Database
    local nativeLoad, presetLoads = C_AddOns.LoadAddOn, 0
    C_AddOns.LoadAddOn = function(addon)
        if addon == "MSUF_Suite_Presets" then presetLoads = presetLoads + 1 end
        return nativeLoad(addon)
    end
    H.combat = true
    assert(not Suite.Presets.Load() and presetLoads == 0, "setup presets loaded during combat")
    H.combat = false
    assert(Suite.Presets.Load() and presetLoads == 1, "setup presets failed their first out-of-combat request")
    assert(Suite.Presets.Load() and presetLoads == 1, "setup presets were loaded twice")
    UnitGUID = function() return "Player-Setup" end
    assert(Suite.Installer.Open())
    local window = MSUFSuiteInstallFrame
    for step = 1, 6 do
        assert(window.close:IsShown() and window.close.caption:GetText()
            == Suite.Text(step == 1 and "Skip Suite Setup" or "Close without installing"),
            "step " .. step .. " has no visible skip named for what it does")
        if step < 6 then window.next.scripts.OnClick() end
    end
    window.close.scripts.OnClick()
    assert(not Suite.Installer.IsFirstRunPending())
    assert(db.Create("New", false) and db.Activate("New"))
    assert(Suite.Installer.IsFirstRunPending(), "new profile inherited another profile's skip")
    assert(db.SetCharacterInstallationStatus("complete"))
    assert(db.Activate("Default") and db.GetCharacterInstallationStatus() == "skipped")
    assert(db.Delete("New") and db.Create("New", true) and db.Activate("New"))
    assert(Suite.Installer.IsFirstRunPending(), "recreating a profile inherited its deleted receipt")

    -- A pre-upgrade character skip applied to every then-existing profile.
    local old = Suite.RootDB
    old.profileInstallations, old.characterInstallations = nil, { ["Player-Setup"] = "skipped" }
    assert(db.Initialize(old, nil))
    assert(db.GetCharacterInstallationStatus() == "skipped")
    assert(db.Activate("Default") and db.GetCharacterInstallationStatus() == "skipped")
    assert(db.Create("After upgrade", false) and db.Activate("After upgrade") and Suite.Installer.IsFirstRunPending())

    assert(loadfile(root .. "/MSUF_Suite/Core/Menu.lua"))("MSUF_Suite", Suite)
    local opened
    Suite.Menu.Open = function(page) opened = page or "home" return true end
    local done = H.Install(Suite)
    assert(done.next.caption:GetText() == Suite.Text("Reload UI")
        and done.close.caption:GetText() == Suite.Text("Reload and open Dashboard"))
    local reloads = 0
    ReloadUI = function() reloads = reloads + 1 end
    H.combat = true
    done.close.scripts.OnClick()
    assert(reloads == 0 and not Suite.RootDB.installerEditor, "setup reloaded during combat")
    H.combat = false
    done.close.scripts.OnClick()
    assert(reloads == 1 and Suite.RootDB.installerEditor and opened == nil, "setup opened the Dashboard before reload")
    done:Hide()
    local guid = UnitGUID
    UnitGUID = function() return "Other player" end
    Suite.Installer.MaybeShow("login")
    assert(opened == nil and Suite.RootDB.installerEditor, "a different character consumed the post-reload route")
    done:Hide()
    UnitGUID = guid
    assert(Suite.Installer.MaybeShow("login") and opened == "home" and not Suite.RootDB.installerEditor,
        "finished setup did not open the Dashboard once after reload")

    local oldSuite = Suite.DB.suite
    local config = oldSuite.modules
    local plates = config.nameplates
    oldSuite.revision, oldSuite.globalLook = 41, "midnight"
    oldSuite.moduleLooks = { chat = "midnight" }
    plates.enemyLook, plates.enemyBorderColor = 3, "ee1100"
    Suite.Suite.Normalize(Suite.DB)
    assert(oldSuite.moduleLooks.nameplates == "midnight" and plates.enemyBorderColor == "ee1100",
        "legacy plate appearance was not preserved under its current global look")
    assert(Suite.Suite.Set("nameplates", "enabled", false) and Suite.Suite.Set("nameplates", "enabled", true))
    assert(plates.enemyBorderColor == "ee1100", "toggling migrated Nameplates replaced its authored colors")
    for _, kind in ipairs(Suite.NameplateKinds.List) do
        plates[kind .. "Look"], plates[kind .. "BorderColor"] = 3, "ee1100"
    end
    plates.friendlyLook = Suite.NameplateKinds.LOOK_BLIZZARD
    local signal = plates.enemyTargetColor
    config.minimap.stylePreset = 10
    assert(Suite.Suite.StyleProfile(Suite.DB, "cleanModern"))
    assert(plates.enemyBorderColor == "ee1100" and config.minimap.stylePreset == 10, "implicit factory styling changed authored art")
    assert(Suite.Suite.StyleProfile(Suite.DB, "midnight", true))
    assert(plates.enemyBorderColor == Suite.DataTextLooks[1].border and plates.neutralBackdropColor == Suite.DataTextLooks[1].background)
    assert(plates.friendlyNpcBorderColor == Suite.DataTextLooks[1].border and plates.friendlyBorderColor == "ee1100")
    assert(plates.enemyTargetColor == signal and config.minimap.stylePreset ~= 10, "explicit palette changed signals or ignored Minimap")
end

-- Exercise the public launchers and the actual Install button, including
-- repeated installs on a configured character. Check the payload crossing
-- into MSUF, not just the highlighted card or the completion message.
for _, forever in ipairs({false, true}) do
    MapkoSkin = nil
    local Suite = H.Setup({ root = root, forever = forever })
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    local import = MSUF_Profiles_ImportIntoNewProfile
    local imports, compact = 0
    MSUF_Profiles_ImportIntoNewProfile = function(name, frames)
        imports, compact = imports + 1, frames
        return import(name, frames)
    end
    for pass = 1, 2 do
        for _, entry in ipairs(Suite.InstallerProfiles.Layouts) do
            local layout, name = entry[1], entry[2] .. (pass == 2 and " 2" or "")
            local previous = MSUF_ActiveProfile
            local frames, modules = MSUF_DB, Suite.Database.GetProfile(previous)
            local before = imports
            if pass == 1 then
                assert(Suite.API.OpenInstaller())
            else
                SlashCmdList.MSUFSUITEINSTALL("")
            end
            local f = MSUFSuiteInstallFrame
            f.next.scripts.OnClick()
            f[layout].scripts.OnClick()
            for step = 1, 4 do f.next.scripts.OnClick() end
            assert(MSUF_ActiveProfile == previous and imports == before, "preview changed profile")
            f.next.scripts.OnClick()
            assert(MSUF_ActiveProfile == name and Suite.Database.GetActiveProfileName() == name,
                layout .. " expected " .. name .. ", got " .. tostring(MSUF_ActiveProfile) .. " " .. tostring(f.status.text))
            assert(imports == before + 1 and compact == Suite.HostBridge.LayoutFrameCompact(layout), layout .. " wrong frame import")
            assert(Suite.RootDB.installation.profile == layout and Suite.RootDB.installation.keepFrames == false)
            assert(MSUF_GlobalDB.profiles[previous] == frames and Suite.Database.GetProfile(previous) == modules,
                "previous profile replaced")
            f:Hide()
        end
    end
    assert(#H.reported == 0, "a call raised: " .. tostring(H.reported[1]))
end

-- The status area must stay clear of cards and never announce a different preset.
do
    local Suite = H.Setup({ root = root, forever = true })
    assert(Suite.Installer.Open())
    local f = MSUFSuiteInstallFrame
    local function Top(widget)
        local p = widget.point
        assert(p[2] == f and p[1] == p[3])
        if p[1] == "TOPLEFT" then return -p[5] end
        assert(p[1] == "BOTTOMLEFT")
        return f:GetHeight() - p[5] - widget:GetHeight()
    end
    local function CheckNote()
        assert(f.status:GetText() == "", "Forever announced a frame substitution")
        assert(not f.cooldowns:IsShown() and f.colorFixedNote:IsShown())
        for _, card in ipairs(f.layoutCards) do
            assert(Top(card) + card:GetHeight() + 4 <= Top(f.status), "preset covers status area")
        end
        assert(Top(f.colorFixedNote) + f.colorFixedNote:GetHeight() + 4 <= Top(f.status))
        assert(f.status:GetHeight() >= 34 and Top(f.status) + f.status:GetHeight() + 4 <= Top(f.next))
    end
    f.next.scripts.OnClick()
    CheckNote()
    f.keepFrames.scripts.OnClick()
    assert(f.status:GetText() == "")
    f.keepFrames.scripts.OnClick()
    f.modernDark.scripts.OnClick()
    assert(f.status:GetText() == "")
    f.preMidnight.scripts.OnClick()
    CheckNote()
    f.back.scripts.OnClick()
    assert(f.status:GetHeight() == 17 and f.status:GetText() == "")
    f.next.scripts.OnClick()
    CheckNote()
    f:Hide()
end

-- A refusal is readable on every page: no control and no text of the page shares its line. Controls are frames above the
-- window's own texts, so one on the same line would cover it.
for _, forever in ipairs({ false, true }) do
    local Suite = H.Setup({ root = root, forever = forever })
    assert(Suite.Installer.Open())
    local f = MSUFSuiteInstallFrame
    local function Edges(widget)
        local p = widget.point
        assert(p[2] == f and p[1] == p[3])
        local top = p[1] == "TOPLEFT" and -p[5] or f:GetHeight() - p[5] - widget:GetHeight()
        return top, top + widget:GetHeight()
    end
    local function CheckClear(name)
        local top, bottom = Edges(f.status)
        local shown = { f.next, f.back, f.close, f.keepFrames, f.cooldowns, f.colorLabel, f.colorFixedNote, f.moduleScroll,
            f.moduleLegend, f.moduleFilterBox, f.moduleReset, f.scaleToggle, f.scaleControls, f.scaleHint, f.title,
            f.layoutPreview.frameColorHint }
        if f.body:GetText() ~= "" then shown[#shown + 1] = f.body end
        for _, list in ipairs({ f.layoutCards, f.colors, f.review, f.progress, f.done, f.layoutPreview.frameColors[1].buttons,
            f.layoutPreview.frameColors[2].buttons }) do
            for _, widget in ipairs(list) do shown[#shown + 1] = widget end
        end
        for index, widget in ipairs(shown) do
            if widget:IsShown() then
                local first, last = Edges(widget)
                assert(last <= top or first >= bottom, ("%s, %s: control %d (%d to %d) covers the status line (%d to %d)")
                    :format(forever and "Forever" or "Retail", name, index, first, last, top, bottom))
            end
        end
    end
    for _, name in ipairs({ "presets", "colors", "modules", "scaling", "review" }) do
        f.next.scripts.OnClick()
        CheckClear(name)
        if name == "scaling" then
            f.scaleToggle.scripts.OnClick()
            CheckClear("scaling on")
        end
    end
    H.combat = true
    f.next.scripts.OnClick()
    H.combat = false
    assert(f.status:GetText():find(Suite.Text("Finish combat first."), 1, true), "Install in combat gave no reason")
    CheckClear("refused install")
    f:Hide()
end

-- Automatic setup respects an existing MSUF layout. Manual setup starts with the preset's frames.
do
    local Suite = H.Setup({ root = root, forever = false })
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    local function Keep(opened)
        assert(opened, "setup did not open")
        local f = MSUFSuiteInstallFrame
        f.next.scripts.OnClick()
        local caption = f.keepFrames:IsShown() and f.keepFrames.caption:GetText()
        f:Hide()
        return caption
    end
    local on = Suite.Text("Keep current MSUF frames: %s"):format(Suite.Text("On"))
    local off = Suite.Text("Keep current MSUF frames: %s"):format(Suite.Text("Off"))
    assert(Keep(Suite.API.OpenInstaller()) == off, "Dashboard skipped preset frames")
    assert(Keep(Suite.API.OpenInstaller("current")) == on, "Core's explicit profile choice was lost")
    assert(Keep(Suite.API.OpenInstaller("wayfarer")) == on, "the Core preview must retain the frames it just imported")
    local returns = 0
    local preview = { unit = "dark", group = "class", onBack = function() returns = returns + 1 end,
        factory = function() return { player = { width = 270 }, general = {} } end }
    local installation = Suite.RootDB.installation
    assert(Suite.API.PreviewSetup("wayfarer", preview))
    local dialog = MSUFSuiteInstallFrame
    assert(dialog.step:GetText() == "1 / 5" and dialog.presetFrames:IsShown() and dialog.wayfarer.mark:GetText() == Suite.Text("Selected"), "preview missed the chosen layout")
    local live = dialog.layoutPreview
    assert(live.canvas:IsShown() and not live.screenshot:IsShown(), "a reference image hid the staged layout")
    live.screenshotToggle.scripts.OnClick()
    assert(live.screenshot:IsShown() and not live.canvas:IsShown())
    dialog.presetFrames.scripts.OnClick()
    assert(live.canvas:IsShown() and not live.screenshot:IsShown(), "selecting a frame source must reveal it")
    local colors = Suite.InstallerFrameColors.Choices()
    assert(colors and colors.unit == "dark" and colors.group == "class", "preview did not stage the colors")
    dialog.close.scripts.OnClick()
    assert(returns == 1 and not dialog:IsShown() and Suite.RootDB.installation == installation, "preview close skipped setup")
    assert(not Suite.InstallerFrameColors.Choices(), "canceled preview retained its colors")
    assert(not Suite.API.PreviewSetup("missing-preset", preview) and not dialog:IsShown())
    for _, key in ipairs({ "sha", "Sha Season 1" }) do
        assert(not Suite.API.PreviewSetup(key, preview) and not dialog:IsShown(), "private preset opened in preview")
    end
    assert(Suite.API.PreviewSetup("current", preview))
    assert(dialog.currentFrames:IsShown() and dialog.currentFrames.caption:GetText() == Suite.Text("Current MSUF frames"))
    assert(dialog.layoutPreview.profile and select(3, dialog.layoutPreview.profile()).keepFrames == true)
    dialog.back.scripts.OnClick()
    assert(returns == 2 and not dialog:IsShown(), "preview back did not return to Core")
    assert(Suite.API.PreviewSetup("preMidnight", preview))
    assert(live.modules:IsShown() and live.zoomIn.caption:GetText():find(Suite.Text("Zoom in"), 1, true))
    local map
    for _, region in ipairs(live.regions) do
        if region:IsShown() and region.module == "minimap" then map = region end
    end
    assert(map, "fixture did not draw the minimap")
    map.scripts.OnClick()
    assert(dialog:IsShown() and dialog.moduleFocus == "minimap" and not live.modules:IsShown(),
        "clicking the staged map did not open its module")
    dialog.back.scripts.OnClick()
    assert(dialog.step:GetText() == "1 / 5" and live.modules:IsShown(), "Back lost the preset page")
    dialog.close.scripts.OnClick()
    assert(returns == 3 and not dialog:IsShown())
    local factory = Suite.HostBridge.FactoryFramePreview
    Suite.HostBridge.FactoryFramePreview = function()
        return { player = { width = 270, height = 37 }, general = {},
            gf_party = { enabled = true, width = 156, height = 38, offsetX = 82, offsetY = -54, spacing = 4 } }
    end
    assert(Suite.API.PreviewSetup("preMidnight", preview))
    assert(rawget(live, "zoomIn"), "dashboard cannot enlarge the layout")
    live.zoomIn.scripts.OnClick()
    local party
    for _, region in ipairs(live.regions) do
        if region:IsShown() and region.label == "Party" then party = region break end
    end
    assert(party and party:GetWidth() > 130 and party:GetHeight() > 30, "party did not become a useful target")
    local name = rawget(party, "zoomName")
    assert(name and name:IsShown() and name:GetText() == Suite.Text("Party"), "Party is blank at full size")
    live.zoom.close.scripts.OnClick()
    assert(not name:IsShown(), "zoom caption covered the thumbnail")
    live.zoomIn.scripts.OnClick()
    assert(name == party.zoomName and name:IsShown())
    party.scripts.OnClick()
    assert(dialog:IsShown() and dialog.step:GetText() == "2 / 5" and not live.zoom:IsShown(),
        "clicking Party in the enlarged preview did not open health bar colors")
    dialog.close.scripts.OnClick()
    assert(returns == 4 and not dialog:IsShown())
    Suite.HostBridge.FactoryFramePreview = factory
    assert(Suite.RootDB.installation == installation and Suite.Database.GetActiveProfileName() == "Default")
    SlashCmdList.MSUFSUITEINSTALL("")
    assert(not Suite.InstallerFrameColors.Choices(), "preview colors leaked into another setup")
    assert(Keep(true) == off, "/msufsuite skipped preset frames")
    MSUF_NS.FirstLoad6 = { GetState = function() return { installKind = "fresh", status = "pending" } end }
    assert(Keep(Suite.API.OpenInstaller()) == off, "MSUF's pending first run started with the frames kept")
    assert(Keep(Suite.Installer.MaybeShow("manual")) == off, "the automatic true first run started with the frames kept")
    MSUF_NS.FirstLoad6 = nil
    assert(Keep(Suite.Installer.MaybeShow("manual")) == on, "the automatic open dropped the MSUF frames in use")
end

-- presetKey from MSUF's first-run card selects that preset (the key GetSetupFramePresets supplies, or an older
-- host's name); nil or an unknown key keeps the default. The counter counts the steps of this way in.
do
    local Suite = H.Setup({ root = root, forever = false })
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    local presets = Suite.API.GetSetupFramePresets()
    assert(presets[5] and presets[5].key == "nexus" and presets[5].name == "Nexus", "missing Nexus preset")
    assert(presets[3].key == "modernDark" and presets[4].key == "wayfarer", "setup presets carry no key")
    local selected = Suite.Text("Selected")
    for _, case in ipairs({ { presets[3].key, "modernDark" }, { "Wayfarer", "wayfarer" }, { nil, "preMidnight" },
        { "Pre-Midnight", "preMidnight" }, { "Modern Raid UI", "preMidnight" },
        { "sha", "preMidnight" }, { "Sha Season 1", "preMidnight" },
        { presets[10].key, "yulu" }, { "Yulu Style", "yulu" },
        { presets[9].key, "cinematic" }, { "Cinematic", "cinematic" },
        { presets[8].key, "glow" }, { "Portrait Focused Glow", "glow" },
        { presets[6].key, "centered" }, { presets[7].key, "deck" }, { "retired", "preMidnight" }, { presets[5].key, "nexus" }, { "Nexus", "nexus" } }) do
        assert(Suite.API.OpenInstaller(case[1]))
        local f = MSUFSuiteInstallFrame
        assert(f.step:GetText() == "" and f.intro[5]:IsShown(), "the welcome page counts itself as a step")
        f.next.scripts.OnClick()
        assert(f[case[2]].mark:GetText() == selected and f.step:GetText() == "1 / 5",
            tostring(case[1]) .. " did not select " .. case[2])
        assert(f.preMidnight.title:GetText() == Suite.Text("%s (recommended)"):format(Suite.Text("Modern Raid UI")),
            "the recommendation is lost once a preset is selected")
        f:Hide()
    end
    MSUF_DB.player = { enabled = true, width = 220, height = 40, offsetX = -200, offsetY = -120 }
    assert(Suite.API.OpenAfterUnitFrameSetup(function() end, presets[4].key))
    local f = MSUFSuiteInstallFrame
    assert(f.brand:GetText() == Suite.Text("Suite Setup"), "the way in from MSUF's card has its own header")
    assert(not f.intro[5]:IsShown() and f.intro[2].title:GetText() == "2. " .. Suite.Text("Modules"),
        "the welcome cards name a step this way in skips")
    f.next.scripts.OnClick()
    assert(f.wayfarer.mark:GetText() == selected and f.step:GetText() == "1 / 4" and not f.keepFrames:IsShown(),
        "the preset picked in MSUF's card was not selected after its unit frame setup")
    local function FrameRegion(panel)
        for _, region in ipairs(panel.regions) do
            if region:IsShown() and region.module == "frames" then return region end
        end
    end
    local titleBefore = f.title:GetText()
    local frameRegion = assert(FrameRegion(f.layoutPreview), "continuation preview lost its frame region")
    frameRegion.scripts.OnClick()
    assert(f.step:GetText() == "1 / 4" and f.title:GetText() == titleBefore
        and Suite.InstallerFrameColors.Choices() == nil,
        "clicking a frame in a continuation preview opened the skipped color step")
    f.layoutPreview.zoomIn.scripts.OnClick()
    assert(FrameRegion(f.layoutPreview), "enlarged continuation preview lost its frame region").scripts.OnClick()
    assert(f.step:GetText() == "1 / 4" and f.title:GetText() == titleBefore
        and Suite.InstallerFrameColors.Choices() == nil,
        "clicking a frame in the enlarged continuation preview opened the skipped color step")
    f:Hide()
end

-- Review says what Install does with the real profile names, and the last page names the active profile and the
-- way back: a new profile keeps the previous one; a replaced one keeps a restore point through the workbench.
do
    local Suite = H.Setup({ root = root, forever = false })
    local checkpoints = {}
    MSUF_HostAPI.GetProfileWorkbench = function()
        return { Checkpoint = function(label) checkpoints[#checkpoints + 1] = label return true end }
    end
    assert(Suite.Installer.Open())
    local f = MSUFSuiteInstallFrame
    for _ = 1, 5 do f.next.scripts.OnClick() end
    assert(f.body:GetText() == Suite.Text('Install creates the profile "%s" and switches to it. "%s" stays as it is.')
        :format("Modern Raid UI", "Default"), "Review does not say which profile Install creates: " .. f.body:GetText())
    for _ = 1, 4 do f.back.scripts.OnClick() end
    f.keepFrames.scripts.OnClick()
    for _ = 1, 4 do f.next.scripts.OnClick() end
    local replace = 'Install replaces the Suite settings of profile "%s" and keeps a restore point "Before Suite setup".'
    assert(f.body:GetText() == Suite.Text(replace):format("Default"), "Review hides the replace: " .. f.body:GetText())
    f.next.scripts.OnClick()
    assert(checkpoints[1] == "Before Suite setup", "Review promised a restore point the install did not keep")
    assert(f.title:GetText() == Suite.Text("Suite Setup complete") and f.brand:GetText() == Suite.Text("Suite Setup"))
    assert(f.done[1].title:GetText() == Suite.Text("Active profile: %s"):format("Default")
        and f.done[1].detail:GetText() == Suite.Text('To undo, restore "Before Suite setup" on the Profiles page.'),
        "the last page does not say how to undo the replace")
    MSUF_HostAPI.GetProfileWorkbench = nil
    assert(Suite.Installer.Open())
    for _ = 1, 6 do f.next.scripts.OnClick() end
    assert(f.done[1].title:GetText() == Suite.Text("Active profile: %s"):format("Modern Raid UI")
        and f.done[1].detail:GetText()
            == Suite.Text('Your previous profile "%s" is kept. Switch back on the Profiles page.'):format("Default"),
        "the last page does not name the new profile and the way back")
    assert(#H.reported == 0, "a call raised: " .. tostring(H.reported[1]))
end

-- A saved Suite profile can already be active while Core still has a
-- different frame profile. Reusing the saved profile switches those frames.
do
    local Suite = H.Setup({ root = root, forever = false })
    assert(Suite.Installer.Open())
    MSUF_GlobalDB.profiles.LunaPTR = { general = {} }
    MSUF_ActiveProfile, MSUF_DB = "LunaPTR", MSUF_GlobalDB.profiles.LunaPTR
    assert(Suite.Database.GetActiveProfileName() == "Default")
    assert(Suite.Installer.UseExistingProfile("Default"))
    assert(MSUF_ActiveProfile == "Default" and MSUFSuiteInstallFrame.done[1].detail:GetText()
        == Suite.Text('Your previous profile "%s" is kept. Switch back on the Profiles page.'):format("LunaPTR"),
        "reusing a saved profile lost the previous Core profile name")
end

-- A first build cut by an error or the client's script time limit is not kept:
-- the next open builds the whole window again and Escape closes it once.
do
    local Suite = H.Setup({ root = root, forever = false })
    local build = Suite.InstallerModules.Build
    Suite.InstallerModules.Build = function() error("cut in the first build") end
    local cut = coroutine.resume(coroutine.create(Suite.Installer.Open))
    Suite.InstallerModules.Build = build
    local partial = MSUFSuiteInstallFrame
    assert(not cut and partial and not partial:IsShown(), "the cut first build did not stop hidden")
    assert(Suite.Installer.Open() == true, "setup cannot open again after a cut first build")
    local f = MSUFSuiteInstallFrame
    assert(f ~= partial and f:IsShown() and rawget(f, "layoutPreview") and rawget(f, "scaleSlider"),
        "setup reopened the half-built window")
    assert(Suite.Installer.Open() == true)
    local escape = 0
    for _, name in ipairs(UISpecialFrames) do if name == "MSUFSuiteInstallFrame" then escape = escape + 1 end end
    assert(escape == 1, "the setup window is listed " .. escape .. " times for Escape")
end

print("installer session contract: ok")
