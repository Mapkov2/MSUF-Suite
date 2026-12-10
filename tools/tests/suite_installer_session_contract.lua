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
    local skin = H.FakeSkin({ Default = { enabled = true }, ["Pre-Midnight"] = stale }, "Default")
    local Suite = H.Setup({ root = root, forever = true, addons = { MSUF_Suite_Skin = true } })
    assert(not MSUF_GlobalDB.profiles["Pre-Midnight"] and not Suite.Database.GetProfile("Pre-Midnight"))
    local frame = H.Install(Suite)
    assert(MSUF_ActiveProfile == "Pre-Midnight 2", "the install failed: " .. tostring(frame.status.text))
    assert(Suite.RootDB.installation.status == "complete", "the installation is still pending")
    assert(skin.Database.GetActiveProfileName() == "Pre-Midnight 2", "the new skin profile is not active")
    assert(skin.Database.GetProfile("Pre-Midnight") == stale, "the older skin profile was replaced")
    assert(#H.reported == 0, "a call raised: " .. tostring(H.reported[1]))
end

-- A compact Suite profile still owns its name even if its payload cannot
-- be decoded. Checking for an available name must not materialize it.
do
    MapkoSkin = nil
    local suite = H.Setup({ root = root, forever = true })
    local name, occupied = "Pre-Midnight", "MSUF3:invalid packed profile"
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
    assert(H.chat[#H.chat] == "MSUF Suite: " .. Suite.Text("Finish combat first."),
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
        assert(window.close:IsShown() and window.close.caption:GetText() == Suite.Text("Skip setup"),
            "step " .. step .. " has no visible skip")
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
    Suite.Menu.Open = function(page) opened = page return true end
    local done = H.Install(Suite)
    assert(done.next.caption:GetText() == Suite.Text("Reload UI")
        and done.close.caption:GetText() == Suite.Text("Reload and open editor"))
    local reloads = 0
    ReloadUI = function() reloads = reloads + 1 end
    H.addons.MSUF_Suite_Nameplates, H.addons.MSUF_Suite_Bags = true, true
    Suite.Suite.Config("nameplates").enabled = true
    H.combat = true
    done.close.scripts.OnClick()
    assert(reloads == 0 and not Suite.RootDB.installerEditor, "setup reloaded during combat")
    H.combat = false
    done.close.scripts.OnClick()
    assert(reloads == 1 and Suite.RootDB.installerEditor and opened == nil, "setup opened the editor before reload")
    done:Hide()
    local guid = UnitGUID
    UnitGUID = function() return "Other player" end
    Suite.Installer.MaybeShow("login")
    assert(opened == nil and Suite.RootDB.installerEditor, "a different character consumed the post-reload route")
    done:Hide()
    UnitGUID = guid
    assert(Suite.Installer.MaybeShow("login") and opened == "suite_nameplates" and not Suite.RootDB.installerEditor,
        "finished setup did not open the Nameplates editor once after reload")
    Suite.Suite.Config("nameplates").enabled = false
    Suite.Suite.Config("bags").enabled = true
    assert(Suite.Menu.OpenFirstEditor() and opened == "suite_bags", "setup opened a disabled editor")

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

print("installer session contract: ok")
