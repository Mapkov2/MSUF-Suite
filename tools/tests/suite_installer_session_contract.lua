-- The installer across a session, through the real Suite core
-- (suite_installer_harness.lua): what an earlier session left behind in a
-- profile store or in the installer's own window.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
-- Loading the ready-to-use profile strings should allocate only registration
-- entries. Compile first so the measurement excludes the file parser.
do
    local support = dofile(root .. "/tools/tests/suite_test_support.lua")
    local addon, chunks, presets = "MSUF_Suite_Presets", {}, { Client = { isForever = true } }
    local function CheckProfileLines(path)
        for line in io.lines(path) do
            if #line > 160 then
                assert(line:match("^Suite%.%w+ = %[%[MS%w+:[%w+/=:]+%]%]$"), "unexpected long line in " .. path)
            end
        end
    end
    CheckProfileLines(root .. "/MSUF_Suite/Core/DarkRaidDungeonLists.lua")
    for _, file in ipairs(support.TocFiles(root, addon)) do
        if file:match("Factory%.lua$") then
            local path = root .. "/" .. addon .. "/" .. file
            CheckProfileLines(path)
            chunks[#chunks + 1] = assert(loadfile(path))
        end
    end
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _, chunk in ipairs(chunks) do chunk(addon, presets) end
    local delta = collectgarbage("count") - before
    collectgarbage("restart")
    assert(presets.ModernDarkFramesCompact and presets.WayfarerModuleCompact and presets.BlizzardSkinCompact)
    assert(delta < 16, ("installer profile registration allocated %.1f KiB"):format(delta))
end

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
    local f = H.Open(Suite)
    for _ = 1, 4 do f.next.scripts.OnClick() end
    f.scaleToggle.scripts.OnClick()
    f.presets[3].scripts.OnClick()
    assert(f.scaleSlider:GetValue() == 0.7 and f.scaleLabel:GetText() == "70%", "the Medium preset was not chosen")
    f.close.scripts.OnClick()
    H.Open(Suite)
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

-- The installed preset already carries what the one-time HUD repair corrects in older installations: a player who
-- turns the fading on before the first reload keeps it.
for _, forever in ipairs({ false, true }) do
    local Suite = H.Setup({ root = root, forever = forever })
    H.Install(Suite)
    local receipt, hud = Suite.RootDB.installation, Suite.Suite.Config("hudVisibility")
    assert(receipt.status == "complete" and receipt.profile == "preMidnight", "another preset was installed")
    assert(Suite.Suite.SetMany("hudVisibility", { enabled = true, dataTexts = true, cooldownManager = true }))
    Suite.SuiteProfiles.EnsurePreMidnightCooldownVisibility()
    Suite.SuiteProfiles.EnsurePreMidnightDataTextVisibility()
    assert(hud.dataTexts and hud.cooldownManager, "the first login after setup switched HUD fading off again")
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
    local function CheckClose(name, caption)
        assert(window.close:IsShown() and window.close.caption:GetText() == Suite.Text(caption),
            name .. " has no visible skip named for what it does")
    end
    CheckClose("the first page", "Skip Suite Setup")
    -- The only profile, already in use, is no choice.
    for _, tile in ipairs(window.ways) do assert(not tile:IsShown() or tile.way ~= "existing", "one profile is offered to itself") end
    MSUF_GlobalDB.profiles.Second = { general = {} }
    assert(db.Create("Second", false))
    Suite.Installer.Refresh()
    for _, way in ipairs({ "import", "existing" }) do
        H.Way(window, way)
        CheckClose("the first page's " .. way .. " view", "Skip Suite Setup")
        window.back.scripts.OnClick()
    end
    H.Way(window, "full")
    for step = 1, 6 do
        assert(window.step:GetText() == step .. " / 6")
        -- The button keeps its name while it keeps its effect: the setup does not ask this character again.
        CheckClose("step " .. step, "Skip Suite Setup")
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
    -- If fitting fails, never install an authored frame chain behind the fitted preview.
    local encode, decode = MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString
    local view = { width = 2560, height = 1440 }
    MSUF_EncodeCompactTable = function() return nil end
    for _, layout in ipairs({ "preMidnight", "nexus" }) do
        assert(not Suite.HostBridge.LayoutFrameCompact(layout, view), layout .. " fell back to the original frames")
    end
    MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString = encode, nil
    for _, entry in ipairs(Suite.API.GetSetupFramePresetKeys()) do
        assert(entry.available == false and not Suite.API.GetSetupFramePreset(entry.key).compact, entry.key)
    end
    MSUF_TryDecodeCompactString = decode
    assert(imports == 0 and MSUF_ActiveProfile == "Default")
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
            H.Way(f, "full")
            H.Click(f.showLayouts)
            H.Click(f[layout])
            H.RunTimers()
            for step = 1, 5 do f.next.scripts.OnClick() end
            assert(MSUF_ActiveProfile == previous and imports == before, "preview changed profile")
            if pass == 1 and layout == "preMidnight" then
                MSUF_EncodeCompactTable = function() return nil end
                local ok, reason = Suite.Installer.Apply()
                MSUF_EncodeCompactTable = encode
                assert(not ok and reason == "Factory frame profile unavailable", tostring(reason))
                assert(imports == before and MSUF_DB == frames and not MSUF_GlobalDB.profiles[name])
            end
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

-- The status text shares the bar with the buttons: it stays clear of them and of the presets, and it names
-- exactly the preset that is chosen.
for _, forever in ipairs({ false, true }) do
    local Suite = H.Setup({ root = root, forever = forever })
    local f = H.Open(Suite)
    local function Box(widget)
        local p = widget.point
        assert(p[1] == "TOPLEFT" and p[3] == "TOPLEFT" and (p[2] == f or p[2] == f.pages[2]))
        return p[4], -p[5], p[4] + widget:GetWidth(), -p[5] + widget:GetHeight()
    end
    local function Apart(first, second)
        local left, top, right, bottom = Box(first)
        local otherLeft, otherTop, otherRight, otherBottom = Box(second)
        return right + 4 <= otherLeft or otherRight + 4 <= left or bottom <= otherTop or otherBottom <= top
    end
    local function CheckStatus(layout)
        local name = Suite.Text(Suite.InstallerProfiles.LayoutName(layout))
        assert(f.status:GetText() == Suite.Text('Install creates the profile "%s" and switches to it. "%s" stays as it is.')
            :format(name, "Default"), "the status announces something else than " .. name .. ": " .. f.status:GetText())
        assert(f.cooldowns:IsVisible() and f.cooldownHint:IsVisible() and f[layout]:IsVisible())
        local palette = layout == "modernDark" and f.layoutPreview.known[layout] == true
        assert(f.colors[1]:IsVisible() == palette and f.paletteName:IsVisible() == palette and f.choiceHint:IsVisible() ~= palette,
            "palettes are offered for a preset with its own style")
        for _, card in ipairs(f.layoutCards) do assert(Apart(card, f.status), "preset covers status area") end
        for _, button in ipairs({ f.close, f.fullScreen, f.showLayouts, f.directInstall, f.back, f.next }) do
            assert(button:IsShown() and Apart(button, f.status), "a button covers the status area")
        end
        local _, _, _, bottom = Box(f.status)
        assert(f.status:GetHeight() >= 34 and bottom <= f:GetHeight(), "the status has no room for two lines")
    end
    CheckStatus("preMidnight")
    assert(f.next.caption:GetText() == Suite.Text("Continue to bar colors"))
    assert(f.wayfarer:IsVisible() and not f.deck:IsVisible() and f.cooldowns:IsVisible())
    local function CheckLayout(keys)
        local previous
        for _, key in ipairs(keys) do
            local tile = f[key]
            assert(tile:IsVisible() and Apart(tile, f.layoutPreview) and Apart(tile, f.showLayouts), key .. " touches the preview or button")
            local _, top, _, bottom = Box(tile)
            assert(not previous or previous < top, "presets overlap or are out of order: " .. key)
            previous = bottom
        end
        assert(Apart(f.keepFrames, f.layoutPreview) and Apart(f.cooldowns, f.layoutPreview))
        assert(Apart(f.keepFrames, f.cooldowns) and Apart(f.keepHint, f.cooldownHint))
        assert(Apart(f.keepHint, f.status) and Apart(f.cooldownHint, f.status))
        assert(Apart(f.presetTitle, f.directInstall) and Apart(f.presetText, f.directInstall))
    end
    CheckLayout({ "preMidnight", "blizzard", "cinematic", "wayfarer" })
    local original = Suite.Installer.state.raidEssentials
    H.Click(f.cooldowns)
    assert(f.cooldowns.on ~= original and f.preMidnight.chosen and f.wayfarer:IsVisible())
    H.Click(f.wayfarer)
    assert(not f.directInstall:IsEnabled(), "installation offered before the first preview arrived")
    H.RunTimers()
    assert(f.directInstall:IsEnabled() and f.directInstall:IsVisible(), "preview did not release installation")
    assert(f.cooldowns.on ~= original and f.wayfarer.chosen, "new preview reset the cooldown choice")
    H.Click(f.cooldowns)
    H.Click(f.preMidnight)
    H.RunTimers()
    assert(f.cooldowns:IsVisible() and f.preMidnight:IsVisible())
    assert(f.directInstall:IsVisible() and not f.install:IsVisible())
    H.Click(f.directInstall)
    assert(f.install:IsVisible() and not f.directInstall:IsVisible() and f.cancelInstall:IsVisible())
    assert(Apart(f.install, f.directInstall) and Apart(f.install, f.presetTitle) and not f.presetText:IsVisible())
    H.Click(f.cancelInstall)
    assert(f.presetText:IsVisible() and not f.install:IsVisible())
    H.Click(f.directInstall)
    H.Click(f.back)
    assert(f.preMidnight:IsVisible() and not f.install:IsVisible() and f.pages[2]:IsVisible())
    H.Click(f.keepFrames)
    assert(f.cooldowns:IsVisible() and not f.install:IsVisible() and not f.directInstall:IsVisible(),
        "keeping frames should still offer the cooldown choice")
    assert(f.status:GetText() == Suite.Text('Install changes the modules and skin of "%s", not its frames.'):format("Default"))
    H.Click(f.keepFrames)
    H.Click(f.showLayouts)
    CheckLayout({ "preMidnight", "blizzard", "modernDark", "wayfarer", "nexus", "centered", "deck", "glow", "cinematic", "yulu" })
    for _, layout in ipairs({ "modernDark", "preMidnight" }) do
        H.Click(f[layout])
        CheckStatus(layout)
        H.RunTimers()
        CheckStatus(layout)
        assert(f.colors[1]:IsVisible() == (layout == "modernDark"))
        if layout == "modernDark" then
            assert(Apart(f.colors[#f.colors], f.paletteName) and Apart(f.colors[1], f.preMidnight))
            H.Click(f.colors[2])
            assert(f.colorChoice == f.colors[2].look and f.cooldowns:IsVisible(), "palette hid the cooldown choice")
        end
        assert(f[layout]:IsVisible() and f[layout].chosen, "changing colors lost the list or selection")
    end
    f.back.scripts.OnClick()
    assert(f.ways[1]:IsShown() and f.status:GetText() == "", "the first page kept the text of the presets")
    H.Way(f, "full")
    CheckStatus("preMidnight")
    local original = MSUF_DB
    H.Click(f.cooldowns)
    H.Click(f.directInstall)
    assert(MSUF_DB == original and MSUF_ActiveProfile == "Default", "opening confirmation applied the preset")
    H.Click(f.install)
    H.RunTimers()
    assert(f.pages[8]:IsVisible() and Suite.RootDB.installation.profile == "preMidnight"
        and MSUF_GlobalDB.profiles.Default == original, "confirmed installation lost the previous profile")
    assert(Suite.RootDB.installation.raidEssentials == false and Suite.Suite.Config("cooldownManager").raidEssentials == false,
        "confirmed installation lost the Blizzard choice")
    f:Hide()
end

-- Automatic setup respects an existing MSUF layout. Manual setup starts with the preset's frames.
do
    local Suite = H.Setup({ root = root, forever = false })
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    local function Keep(opened)
        assert(opened, "setup did not open")
        local f = MSUFSuiteInstallFrame
        H.Way(f, "full")
        local kept = f.keepFrames:IsShown() and f.keepFrames.on
        f:Hide()
        return kept
    end
    assert(Keep(Suite.API.OpenInstaller()) == false, "Dashboard skipped preset frames")
    assert(Keep(Suite.API.OpenInstaller("current")) == true, "Core's explicit profile choice was lost")
    assert(Keep(Suite.API.OpenInstaller("wayfarer")) == true, "the Core preview must retain the frames it just imported")
    local returns = 0
    local preview = { unit = "dark", group = "class", onBack = function() returns = returns + 1 end,
        factory = function() return { player = { width = 270 }, general = {} } end }
    local installation = Suite.RootDB.installation
    assert(Suite.API.PreviewSetup("wayfarer", preview))
    local dialog = MSUFSuiteInstallFrame
    local function Source(index)
        local button = dialog.frameSources[index]
        return button:IsShown() and button.bar:IsShown()
    end
    assert(dialog.step:GetText() == "1 / 6" and Source(1) and not Source(2) and dialog.wayfarer.chosen
        and not dialog.keepFrames:IsShown(), "preview missed the chosen layout")
    -- The preset's own picture stands in only until the staged layout is read.
    local live = dialog.layoutPreview
    assert(live.still:IsShown() and not live.layoutScene, "a preset seen for the first time was read by the click itself")
    H.RunTimers()
    assert(live.canvas:IsVisible() and live.layoutScene and not live.still:IsShown(), "a reference image hid the staged layout")
    dialog.frameSources[3].scripts.OnClick()
    assert(Source(3) and live.canvas:IsVisible() and not live.still:IsShown(), "selecting a frame source must reveal it")
    dialog.frameSources[1].scripts.OnClick()
    assert(Source(1) and live.canvas:IsVisible() and not live.still:IsShown())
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
    H.RunTimers()
    assert(Source(2) and dialog.frameSources[2].caption:GetText() == Suite.Text("Current"))
    assert(live.source.options.keepFrames == true)
    dialog.back.scripts.OnClick()
    assert(returns == 2 and not dialog:IsShown(), "preview back did not return to Core")
    local factory = Suite.HostBridge.FactoryFramePreview
    Suite.HostBridge.FactoryFramePreview = function()
        return { player = { width = 270, height = 37 }, general = {},
            gf_party = { enabled = true, width = 156, height = 38, offsetX = 82, offsetY = -54, spacing = 4 } }
    end
    assert(Suite.API.PreviewSetup("preMidnight", preview))
    H.RunTimers()
    local function Region(module, label)
        for _, region in ipairs(live.regions) do
            if region:IsShown() and region.module == module and (not label or region.label == label) then return region end
        end
    end
    -- The gallery's small picture grows; it leads to no step, so the presets stay in view.
    assert(Region("minimap"), "fixture did not draw the minimap").scripts.OnClick()
    assert(dialog.step:GetText() == "1 / 6" and live.zoom:IsShown(), "clicking the small preview did not enlarge it")
    local party = assert(Region("frames", "Party"))
    assert(party:GetWidth() > 130 and party:GetHeight() > 30, "party did not become a useful target")
    local name = rawget(party, "zoomName")
    assert(name and name:IsShown() and name:GetText() == Suite.Text("Party"), "Party is blank at full size")
    live.zoom.close.scripts.OnClick()
    assert(not name:IsShown(), "zoom caption covered the thumbnail")
    -- From the color step on, a click opens the step of that part and Back goes through the steps in order.
    dialog.next.scripts.OnClick()
    assert(dialog.step:GetText() == "2 / 6")
    Region("minimap").scripts.OnClick()
    assert(dialog:IsShown() and dialog.moduleFocus == "minimap" and dialog.step:GetText() == "4 / 6"
        and dialog.moduleScroll:IsVisible(), "clicking the staged map did not open its module")
    dialog.back.scripts.OnClick()
    assert(dialog.step:GetText() == "3 / 6" and dialog.skins[1]:IsVisible(), "Back skips the window style the click jumped over")
    dialog.next.scripts.OnClick()
    dialog.fullScreen.scripts.OnClick()
    assert(live.zoom:IsShown(), "dashboard cannot enlarge the layout")
    party = assert(Region("frames", "Party"))
    assert(rawget(party, "zoomName"):IsShown())
    party.scripts.OnClick()
    assert(dialog:IsShown() and dialog.step:GetText() == "2 / 6" and not live.zoom:IsShown(),
        "clicking Party in the enlarged preview did not open health bar colors")
    dialog.close.scripts.OnClick()
    assert(returns == 3 and not dialog:IsShown())
    Suite.HostBridge.FactoryFramePreview = factory
    assert(Suite.RootDB.installation == installation and Suite.Database.GetActiveProfileName() == "Default")
    SlashCmdList.MSUFSUITEINSTALL("")
    assert(not Suite.InstallerFrameColors.Choices(), "preview colors leaked into another setup")
    assert(Keep(true) == false, "/msufsuite skipped preset frames")
    MSUF_NS.FirstLoad6 = { GetState = function() return { installKind = "fresh", status = "pending" } end }
    assert(Keep(Suite.API.OpenInstaller()) == false, "MSUF's pending first run started with the frames kept")
    assert(Keep(Suite.Installer.MaybeShow("manual")) == false, "the automatic true first run started with the frames kept")
    MSUF_NS.FirstLoad6 = nil
    assert(Keep(Suite.Installer.MaybeShow("manual")) == true, "the automatic open dropped the MSUF frames in use")
end

-- presetKey from MSUF's first-run card selects that preset (the key GetSetupFramePresets supplies, or an older
-- host's name); nil or an unknown key keeps the default. The counter counts the steps of this way in.
do
    local Suite = H.Setup({ root = root, forever = false })
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    local presets = Suite.API.GetSetupFramePresets()
    assert(presets[5] and presets[5].key == "nexus" and presets[5].name == "Nexus", "missing Nexus preset")
    assert(presets[3].key == "modernDark" and presets[4].key == "wayfarer", "setup presets carry no key")
    for _, case in ipairs({ { presets[3].key, "modernDark" }, { "Wayfarer", "wayfarer" }, { nil, "preMidnight" },
        { "Pre-Midnight", "preMidnight" }, { "Modern Raid UI", "preMidnight" },
        { "sha", "preMidnight" }, { "Sha Season 1", "preMidnight" },
        { presets[10].key, "yulu" }, { "Yulu Style", "yulu" },
        { presets[9].key, "cinematic" }, { "Cinematic", "cinematic" },
        { presets[8].key, "glow" }, { "Portrait Focused Glow", "glow" },
        { presets[6].key, "centered" }, { presets[7].key, "deck" }, { "retired", "preMidnight" }, { presets[5].key, "nexus" }, { "Nexus", "nexus" } }) do
        assert(Suite.API.OpenInstaller(case[1]))
        local f = MSUFSuiteInstallFrame
        assert(f.step:GetText() == Suite.Text("Setup"), "the first page counts itself as a step")
        for _, tab in ipairs(f.steps) do assert(not tab:IsShown(), "the first page shows the steps before a way is chosen") end
        H.Way(f, "full")
        assert(f.step:GetText() == "1 / 6" and #f.steps == 6 and f.steps[6]:IsShown())
        for _, card in ipairs(f.layoutCards) do
            assert(card.chosen == (card.layout == case[2]), tostring(case[1]) .. " did not select " .. case[2])
        end
        assert(f.preMidnight.title:GetText() == Suite.Text("Modern Raid UI") and f.preMidnight.mark:IsShown()
            and f.preMidnight.mark:GetText() == Suite.Text("Recommended"), "the recommendation is lost once a preset is selected")
        f:Hide()
    end
    MSUF_DB.player = { enabled = true, width = 220, height = 40, offsetX = -200, offsetY = -120 }
    assert(Suite.API.OpenAfterUnitFrameSetup(function() end, presets[4].key))
    local f = MSUFSuiteInstallFrame
    H.RunTimers()
    assert(f.brand:GetText() == "MSUF Suite", "the way in from MSUF's card has its own header")
    assert(f.wayfarer.chosen and f.step:GetText() == "1 / 5" and f.pages[2]:IsShown() and not f.keepFrames:IsShown()
        and not f.frameSources[1]:IsShown(), "the preset picked in MSUF's card was not selected after its unit frame setup")
    for index, step in ipairs({ "Preset", "Skin", "Modules", "UI scale", "Review" }) do
        assert(f.steps[index]:IsShown() and f.steps[index].caption:GetText() == Suite.Text(step),
            "the step tabs name a step this way in skips")
    end
    assert(not f.steps[6]:IsShown())
    local function FrameRegion(panel)
        for _, region in ipairs(panel.regions) do
            if region:IsShown() and region.module == "frames" then return region end
        end
    end
    local function CheckSkipped(step)
        local titleBefore = f.title:GetText()
        assert(FrameRegion(f.layoutPreview), "continuation preview lost its frame region").scripts.OnClick()
        assert(f.step:GetText() == step and f.title:GetText() == titleBefore and Suite.InstallerFrameColors.Choices() == nil,
            "clicking a frame in a continuation preview opened the skipped color step")
        f.fullScreen.scripts.OnClick()
        assert(f.layoutPreview.zoom:IsShown())
        assert(FrameRegion(f.layoutPreview), "enlarged continuation preview lost its frame region").scripts.OnClick()
        assert(f.step:GetText() == step and f.title:GetText() == titleBefore and Suite.InstallerFrameColors.Choices() == nil,
            "clicking a frame in the enlarged continuation preview opened the skipped color step")
        f.layoutPreview.zoom.close.scripts.OnClick()
    end
    CheckSkipped("1 / 5")
    f.next.scripts.OnClick()
    assert(f.pages[7]:IsShown(), "the step after the preset is not the window style")
    f.next.scripts.OnClick()
    assert(f.pages[4]:IsShown(), "the step after the window style is not the module list")
    CheckSkipped("3 / 5")
    f:Hide()
end

-- Core can have selected B before the Suite module store switches away from A.
for _, forever in ipairs({ false, true }) do
    local Suite = H.Setup({ root = root, forever = forever })
    local db, picker = Suite.Database, Suite.InstallerProfiles
    local a = Suite.DB.suite.modules.cooldownManager
    a.raidEssentials, a.listsData = true, "previous lists"
    local named = Suite.CopyValue(Suite.DB)
    local b = named.suite.modules.cooldownManager
    b.raidEssentials, b.listsData, b.spellsData, b.c3_on = false, "manual lists", "manual spells", true
    db.StoreProfile("Frames B", named)
    MSUF_GlobalDB.profiles["Frames B"] = { general = {} }
    MSUF_ActiveProfile, MSUF_DB = "Frames B", MSUF_GlobalDB.profiles["Frames B"]
    local f = H.Open(Suite, nil, true)
    assert(db.GetActiveProfileName() == "Default" and Suite.Installer.state.keepFrames)
    assert(not Suite.Installer.state.raidEssentials and not f.cooldowns.on, "toggle used previous Suite profile")
    local target = { c3_on = false }
    picker.PrepareCooldowns(target, "preMidnight", true, Suite.Installer.state.raidEssentials)
    assert(target.c3_on and target.listsData == b.listsData and target.spellsData == b.spellsData)
    assert(not target.raidEssentials and a.raidEssentials and a.listsData == "previous lists")
    MSUF_ActiveProfile, MSUF_DB = "Default", MSUF_GlobalDB.profiles.Default
    Suite.Installer.Refresh()
    assert(f.cooldowns.on and Suite.Installer.state.raidEssentials, "switch to A kept B's opt-out")
    for _ = 1, 4 do f.next.scripts.OnClick() end
    MSUF_ActiveProfile, MSUF_DB = "Frames B", MSUF_GlobalDB.profiles["Frames B"]
    f.next.scripts.OnClick()
    assert(Suite.Installer.state.planned == "Frames B" and not Suite.Installer.state.raidEssentials,
        "review combined B's lists with A's switch")
    b.listsData, b.spellsData = "", ""
    local ok, why = Suite.Installer.Apply()
    assert(ok and not Suite.Suite.Config("cooldownManager").raidEssentials, tostring(why))
    assert(a.raidEssentials and MSUF_ActiveProfile == "Frames B", "installation changed A or switched frames")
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
    local f = H.Open(Suite)
    for _ = 1, 5 do f.next.scripts.OnClick() end
    assert(f.targets[1].name:GetText() == "Modern Raid UI" and f.targets[1].state:GetText() == Suite.Text("New, in use")
        and f.targets[2]:IsVisible() and f.targets[2].name:GetText() == "Default"
        and f.targets[2].state:GetText() == Suite.Text("Unchanged"), "Review names the wrong profiles")
    assert(f.dockText:GetText() == Suite.Text('Install creates the profile "%s" and switches to it. "%s" stays as it is.')
        :format("Modern Raid UI", "Default"), "Review does not say which profile Install creates: " .. f.dockText:GetText())
    for _ = 1, 5 do f.back.scripts.OnClick() end
    f.keepFrames.scripts.OnClick()
    for _ = 1, 5 do f.next.scripts.OnClick() end
    local replace = 'Install changes the modules and skin of "%s", not its frames. It keeps a restore point "Before Suite setup".'
    assert(f.dockText:GetText() == Suite.Text(replace):format("Default"), "Review hides the replace: " .. f.dockText:GetText())
    assert(f.targets[1].name:GetText() == "Default" and f.targets[1].state:GetText() == Suite.Text("Suite part replaced")
        and not f.targets[2]:IsShown(), "Review promises to keep the profile it replaces")
    f.next.scripts.OnClick()
    assert(checkpoints[1] == "Before Suite setup", "Review promised a restore point the install did not keep")
    assert(f.title:GetText() == Suite.Text("Suite Setup complete") and f.step:GetText() == Suite.Text("Done"))
    assert(f.done[1].title:GetText() == Suite.Text("Active profile: %s"):format("Default")
        and f.done[1].detail:GetText() == Suite.Text('To undo, restore "Before Suite setup" on the Profiles page.'),
        "the last page does not say how to undo the replace")
    MSUF_HostAPI.GetProfileWorkbench = nil
    H.Open(Suite)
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
