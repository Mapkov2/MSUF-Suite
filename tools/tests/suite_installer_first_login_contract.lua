-- Actual host first-load lifecycle plus the real Suite installer window.
local root = assert(arg[1], "Suite root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

do
    local host = os.getenv("MSUF_SUITE_TEST_HOST") or root .. "/../MidnightSimpleUnitFrames-7.0"
    for _, forever in ipairs({ false, true }) do
        MSUF2, MSUF_UI, MSUF, MSUFSuiteInstallFrame = nil, nil, nil, nil
        local namespace = { Client = { Flavor = "Mainline", IsForever = forever,
            SupportsOnboardingScenes = not forever } }
        local suite = H.Setup({ root = root, forever = forever, msuf = namespace })
        -- The host settles clean SavedVariables before the dependent Suite.
        MSUF_GlobalDB, MSUF_DB, MSUF_ActiveProfile = nil, nil, nil
        local hostRoot = host .. "/MidnightSimpleUnitFrames/"
        assert(loadfile(hostRoot .. "Kernel/MSUF_SuiteLink.lua"))("MidnightSimpleUnitFrames", namespace)
        assert(loadfile(hostRoot .. "State/MSUF_FirstLoad.lua"))("MidnightSimpleUnitFrames", namespace)
        local firstLoad = namespace.FirstLoad6
        Check(firstLoad:GetInstallKind() == "fresh", host .. ": fixture is not a fresh host")
        -- 8.0 presents the fresh frame picker on Forever without onboarding scenes.
        local pending = not forever or firstLoad.QuickSetup ~= nil
        Check(firstLoad:IsFirstRunPending() == pending, host .. ": wrong client onboarding policy")
        Check(suite.Host.build == "Classic", host .. ": modern host guard was bypassed")
        Check(suite.Installer.MaybeShow("login") == true,
            host .. ": unloaded Options prevented the automatic installer")
        Check(suite.Installer.IsOpen(), host .. ": real installer window did not open")
        Check(suite.RootDB.installation.status == "pending", "opening setup changed its receipt")
        Check(firstLoad:GetState().status == "pending", "Suite changed host onboarding state")
        Check(suite.Installer.MaybeShow("login") == false, "automatic setup opened twice")
        MSUFSuiteInstallFrame:Hide()

        MSUF2 = { frame = H.Widget("Frame") }
        MSUF2.frame:Hide()
        Check(suite.Installer.MaybeShow("login") == true,
            host .. ": loaded but hidden Options prevented automatic setup")
        MSUFSuiteInstallFrame:Hide()
        MSUF2.frame:Show()
        Check(suite.Installer.MaybeShow("login") == not pending,
            host .. ": visible host onboarding lost its existing priority")
        if not pending then MSUFSuiteInstallFrame:Hide() end
        if not forever then
            firstLoad:Start("guided_tour")
            Check(suite.Installer.MaybeShow("login") == false, "visible Quick Setup was interrupted")
            MSUF2.frame:Hide()
            Check(suite.Installer.MaybeShow("login") == true, "hidden Quick Setup blocked the installer")
            MSUFSuiteInstallFrame:Hide()
        end

        -- The host's explicit completion handoff still bypasses the login wait.
        MSUF2.frame:Show()
        Check(suite.Installer.MaybeShow() == true, "host handoff did not open the real installer")
        MSUFSuiteInstallFrame:Hide()
        MSUF2.frame:Hide()
        for _, status in ipairs({ "complete", "skipped" }) do
            suite.RootDB.installation = { revision = 3, status = status }
            suite.Database.SetCharacterInstallationStatus(status)
            Check(suite.Installer.MaybeShow("login") == false, status .. " installation reopened")
        end
        suite.RootDB.installation = nil
        suite.RootDB.characterInstallations = nil
        suite.RootDB.profileInstallations = nil
        Check(suite.Installer.MaybeShow("login") == true, "missing receipt did not recover setup")
        MSUFSuiteInstallFrame:Hide()
        suite.RootDB.installation = { revision = 3, status = "pending" }
        H.combat = true
        Check(suite.Installer.MaybeShow("login") == false, "setup opened during combat")
        H.combat = false
        Check(suite.Installer.MaybeShow("login") == true, "setup did not open after combat")
        MSUFSuiteInstallFrame:Hide()
        firstLoad:Reset()
        firstLoad:GetState().installReason = "no_saved_variables"
        MSUF_ActiveProfile = "Default"
        local coreOpens, fresh = 0, true
        namespace.HostAPI = { OpenUnitFrameSetup = function(freshOnly)
            coreOpens = coreOpens + 1
            return fresh or not freshOnly
        end }
        Check(suite.Installer.MaybeShow("login"), "fresh shared setup was refused")
        if forever then
            local window = MSUFSuiteInstallFrame
            Check(coreOpens == 0 and window:IsShown(), "fresh Forever deferred to an old Core frame picker")
            H.Way(window, "full")
            Check(window.keepFrames:IsVisible() and not window.keepFrames.on,
                "fresh Forever kept the standalone Core frames")
            window:Hide()
            firstLoad:GetState().installKind = "upgrade"
        else
            Check(coreOpens == 1 and not suite.Installer.IsOpen(), "Suite opened ahead of Core setup")
        end
        fresh = false
        Check(suite.Installer.MaybeShow("login"), "configured Core did not open Suite setup")
        local window = MSUFSuiteInstallFrame
        Check(window:IsShown() and not window.back:IsShown(), "configured Core entered the shared continuation")
        H.Way(window, "full")
        Check(window.keepFrames:IsVisible() and window.keepFrames.on,
            "Suite first login must offer the full installer and default to keeping existing frames")
        window:Hide()
        Check(suite.Installer.Open(function() namespace.HostAPI.OpenUnitFrameSetup(false) end), "continuation failed to open")
        Check(window:IsShown() and window.back:IsShown(), "shared setup lost the return to Core")
        window.back.scripts.OnClick()
        Check(coreOpens == (forever and 2 or 3) and not window:IsShown(), "Back did not return to the shared setup")

        -- Opening an already loaded Core menu can succeed with no return value.
        -- The real host boundary must still claim the first-login handoff.
        firstLoad:Reset("fresh")
        if forever then MSUF_ActiveProfile = "Personal frames" end
        namespace.Util = { InCombat = function() return false end }
        namespace.ExportPublic = function() end
        UnitAffectingCombat = function() return false end
        namespace.MSUF2 = { OpenUnitFrameSetup = function() coreOpens = coreOpens + 1 end }
        namespace.OpenOptionsFromLauncher = function(page, afterOpen)
            assert(page == "home")
            afterOpen()
        end
        assert(loadfile(hostRoot .. "Runtime/MSUF_HostAPI.lua"))("MidnightSimpleUnitFrames", namespace)
        -- Exercise the real frame launcher on the pre-QuickSetup interface.
        -- QuickLogin below exercises the complete 8.0 interface separately.
        namespace.HostAPI = { OpenUnitFrameSetup = assert(namespace.HostAPI.OpenUnitFrameSetup) }
        Check(suite.Installer.MaybeShow("login"), "loaded Core could not claim the setup")
        Check(coreOpens == (forever and 3 or 4) and not window:IsShown(), "loaded Core opened both setups")

        Check(#H.reported == 0, "real installer raised: " .. tostring(H.reported[1]))
    end
end
local function QuickLogin(forever, saved)
    MSUF2, MSUF_UI, MSUF, MSUFSuiteInstallFrame = nil, nil, nil, nil
    local ns = { Client = { Flavor = "Mainline", IsRetail = true, IsForever = forever, SupportsOnboardingScenes = not forever } }
    local suite = H.Setup({ root = root, forever = forever, msuf = ns })
    -- Startup.lua, which starts the modules before it offers setup, is not part of this fixture.
    suite.Suite.started = true
    MSUF_GlobalDB, MSUF_DB, MSUF_ActiveProfile = saved, nil, "Default"
    local hostRoot = root .. "/../MidnightSimpleUnitFrames-8.0/MidnightSimpleUnitFrames/"
    assert(loadfile(hostRoot .. "Kernel/MSUF_SuiteLink.lua"))("MidnightSimpleUnitFrames", ns)
    assert(loadfile(hostRoot .. "State/MSUF_FirstLoad.lua"))("MidnightSimpleUnitFrames", ns)
    ns.FirstLoad6:GetState()
    ns.Util = { InCombat = function() return H.combat end, IsSecret = function() return false end }
    ns.Translate = function(text) return text end
    ns.EventBus = { Register = function(_, event, _, callback) ns[event] = callback end }
    ns.Scheduler = { ScheduleAfter = function(_, _, callback) ns.delayed = callback end }
    ns.PublicGlobals = { MSUF_EnsureOptionsLoaded = function() return false end }
    ns.ExportPublic = function() end
    ns.Require = function(key)
        assert(key == "MSUF_GetDefaultProfileForNewCharacters", key)
        return function() end
    end
    assert(loadfile(hostRoot .. "Runtime/MSUF_HostAPI.lua"))("MidnightSimpleUnitFrames", ns)
    return suite, ns.FirstLoad6, ns
end

for _, forever in ipairs({ false, true }) do
    local existing = QuickLogin(forever, { profiles = { Default = { _msufProfileSchema = 600 } } })
    Check(not existing.Installer.MaybeShow("login"), "8.0 upgrade or alt prompted")
    local suite, first, ns = QuickLogin(forever)
    local cues = 0
    ns.HostAPI.PlaySetupSound = function(cue)
        Check(suite.Installer.IsOpen(), "setup cue before the window opened")
        if not cue then cues = cues + 1 end
    end
    Check(first.ArmFirstOpen(), "fresh account did not arm")
    if forever then ns.FIRST_FRAME_RENDERED() else ns.PLAYER_ENTERING_WORLD() end
    Check(not ns.delayed, "first open scheduled before both login events")
    if forever then ns.PLAYER_ENTERING_WORLD() else ns.FIRST_FRAME_RENDERED() end
    H.loaded.Bartender4 = true
    Check(suite.Installer.MaybeShow("login") and not suite.Installer.IsOpen(), "installer opened during startup")
    H.combat = true
    Check(suite.Installer.MaybeShow("login"), "duplicate login dropped a queued setup")
    Check(not ns.delayed() and not first:GetState().firstOpenAt, "combat consumed first open")
    H.combat = false
    Check(cues == 0, "queued or blocked setup played the greeting")
    ns.SuiteLink.CanPreviewSetup = function() return true end
    ns.OpenOptionsFromLauncher = function() error("a second preset picker opened before the Suite installer") end
    Check(ns.PLAYER_REGEN_ENABLED(), "fresh setup missing")
    Check(cues == 1, "the visible Suite setup did not call the host greeting")
    local w = MSUFSuiteInstallFrame
    Check(first:GetState().firstOpenAt and w.ways[1].way == "quick" and w.ways[2].way == "full"
        and w.ways[1]:IsVisible() and w.ways[2]:IsVisible(), "a fresh account is not asked for its way")
    H.Way(w, "quick")
    Check(w.quick and w.step:GetText() == "1 / 3", "missing three-step handoff")
    Check(not suite.Installer.MaybeShow("login"), "opened twice")
    local name = suite.Database.GetActiveProfileName()
    local scene = w.layoutPreview.layoutScene
    w.modernDark.scripts.OnEnter(w.modernDark)
    w.modernDark.scripts.OnLeave(w.modernDark)
    H.RunTimers()
    Check(suite.Database.GetActiveProfileName() == name and first:GetState().status == "pending", "hover changed profile")
    Check(w.layoutPreview.layoutScene == scene and w.preMidnight.chosen, "hover drew or chose a preset")
    w.modernDark.scripts.OnClick()
    H.RunTimers()
    Check(w.layoutPreview.layoutScene.layout == "modernDark" and not w.install:IsShown(), "the chosen preset is not shown")
    w.next.scripts.OnClick()
    Check(w.step:GetText() == "2 / 3" and w.quickButtons[1]:IsVisible(), "missing quick choices")
    w.next.scripts.OnClick()
    Check(w.step:GetText() == "3 / 3" and w.skins[1]:IsVisible()
        and w.next.caption:GetText() == suite.Text("Install and reload"), "missing window styles in the quick setup")
    w.back.scripts.OnClick()
    Check(w.quickBlocked.actionbars == "Bartender4" and w.quickHint:GetText():find("Bartender4"), "conflict hidden")
    local sample = { general = { castbarPlayerBackend = "MSUF", enablePlayerCastbar = true } }
    local copy = suite.InstallerFrameColors.Apply(sample, { playerCastbar = false })
    Check(copy.general.castbarPlayerBackend == "BLIZZARD" and copy.general.enablePlayerCastbar == false,
        "reload would undo the disabled player castbar")
    Check(sample.general.castbarPlayerBackend == "MSUF" and sample.general.enablePlayerCastbar, "preset changed")
    w.back.scripts.OnClick()
    Check(w.step:GetText() == "1 / 3", "back lost preset page")
    w.back.scripts.OnClick()
    H.Way(w, "full") -- fails when a fresh Suite install loses the full setup choice
    Check(not w.quick and w.step:GetText() == "1 / 6", "full setup did not expose all steps")
    for _ = 1, 3 do w.next.scripts.OnClick() end
    Check(w.step:GetText() == "4 / 6" and w.moduleRows[1]:IsVisible(), "full setup skipped the module list")
    local normalWidth = w.layoutPreview.layoutScene.width
    w.next.scripts.OnClick()
    w.scaleToggle.scripts.OnClick()
    w.presets[2].scripts.OnClick()
    local fullWidth = w.layoutPreview.layoutScene.width
    Check(fullWidth ~= normalWidth, "full setup ignored scale")
    for _ = 1, 5 do w.back.scripts.OnClick() end
    H.Way(w, "quick")
    Check(w.layoutPreview.layoutScene.width == normalWidth, "quick setup inherited full scale")
    w.back.scripts.OnClick()
    H.Way(w, "full")
    Check(w.layoutPreview.layoutScene.width == fullWidth, "returning to full setup lost its scale")
    w.back.scripts.OnClick()
    H.Way(w, "quick")
    Check(w.quick and w.step:GetText() == "1 / 3", "could not return to quick setup")
    local destination
    ns.OpenOptionsFromLauncher = function(page) destination = page end
    Check(w.close.caption:GetText() == suite.Text("Later"), "a first run is not told that it can wait")
    w.close.scripts.OnClick()
    Check(destination == "home", "Later did not go to Dashboard")
    Check(not suite.Installer.MaybeShow("login") and not first:ShouldShowDashboard(), "later reopened")
    Check(suite.Database.GetActiveProfileName() == name and not first:GetState().moveHint, "cancel wrote settings")
    Check(#H.reported == 0, "quick setup raised: " .. tostring(H.reported[1]))

    local _, lifecycle, host = QuickLogin(forever)
    local session
    lifecycle.ArmFirstOpen()
    Check(lifecycle.QuickSetup(function(request) session = request return true end), "missing quick session")
    host.PLAYER_ENTERING_WORLD()
    host.FIRST_FRAME_RENDERED()
    host.delayed()
    lifecycle:CompleteProfileImport("import")
    Check(not lifecycle:GetState().moveHint, "import alone queued a setup hint")
    session.onInstall()
    Check(lifecycle.TakeMoveHint(), "preset import swallowed hint")
    Check(not lifecycle.TakeMoveHint() and not lifecycle.ArmFirstOpen(), "repeated move hint")
    Check(cues == 1, "setup navigation repeated the greeting")
end
-- Use the 8.0 menu world for actual frame painters and the Suite world for
-- the slash route, layouts, preset payloads and navigation.
local function CheckExamples(suite, view, window, panel, card, key, client, core)
    local samples = assert(view.samples, "no interactive Suite samples")
    local ui = assert(samples.ui)
    local profile, overrides = panel.source.profile, panel.source.overrides
    local expected = 0
    for _, row in ipairs(window.moduleRows) do
        local id = row.id
        local c = profile.suite.modules[id]
        local on = overrides[id]
        if not c then on = false elseif on == nil then on = c.enabled == true end
        Check((samples.index[id] ~= nil) == on, key .. " wrong selection " .. id)
        if on then expected = expected + 1 end
    end
    Check(#samples.ids == expected and ui.hud.n > 0, key .. " missing selection or HUD")
    Check((samples.index.flightTimer ~= nil) == (client == "Forever"), "flight timer wrong client")
    Check((samples.index.skyriding ~= nil) == (client ~= "Forever"), "skyriding wrong client")
    Check(view.modules.samples == samples and not ui.detail:IsShown(), "unexpected open inspector")
    if client ~= "Forever" then
        local narrow = { width = 1365, height = 768 }
        local compact, _, fit = suite.InstallerPreviewModel.Build(profile, panel.source.frames, key, overrides, narrow)
        if key == "modernDark" then
            local old, scale = samples.layout, view.panel:GetScale()
            samples.layout = compact
            view.panel:SetScale(1)
            view.dock(false)
            local _, _, _, x, y = view.panel:GetPoint()
            local s = view.panel:GetScale()
            local left = (narrow.width - view.panel:GetWidth() * s) / 2 + x * s
            local bottom = (-y + view.panel:GetHeight()) * s
            local buffs = compact.playerbuff
            Check(left > buffs.x + 2 * buffs.iconWidth + buffs.gap, "toolbar obscures the two visible player buffs")
            Check(bottom < compact.resource.y and left + view.panel:GetWidth() * s < compact.quests.x,
                "compact toolbar obscures resources or tracker")
            samples.layout = old
            view.panel:SetScale(scale)
            view.dock(false)
        end
        if key == "preMidnight" then
            local old, scale = samples.layout, view.panel:GetScale()
            samples.layout = compact
            view.panel:SetScale(1)
            view.dock(true)
            local _, _, _, _, inset = view.panel:GetPoint()
            local bottom = narrow.height - inset
            for _, r in ipairs({compact.player, compact.target, compact.cooldowns, compact.playerCast}) do
                Check(bottom <= r.y or bottom - view.panel:GetHeight() >= r.y + r.height, "toolbar over " .. r.key)
            end
            view.dock(false)
            local _, _, _, _, upper = view.panel:GetPoint()
            Check(-upper >= compact.buffReminders.y + compact.buffReminders.height, "toolbar over buff reminders")
            samples.layout = old
            view.panel:SetScale(scale)
            view.dock(false)
            local flight = fit.skyriding
            local top = narrow.height / 2 - (flight.y + suite.IndicatorLayout.DisplayHeight(flight) / 2) * flight.scale / 100
            Check(top > compact.buffReminders.y + compact.buffReminders.height and top > compact.experience.y + compact.experience.height,
                "skyriding obscures reminders or XP")
            local art = ui.art
            suite.Presets.samples.HUD(art, compact, {nameplates = fit.nameplates})
            local x = art.shapes[1].point[4]
            Check(x + art.shapes[1]:GetWidth() < compact.boss.x - compact.boss.width / 2, "NPC behind boss auras")
            art:Reset()
        end
        for _, name in ipairs({ "groupBloodlust", "skyriding" }) do
            local c = fit[name]
            Check(c and c ~= profile.suite.modules[name], key .. " missing private " .. name)
            if c and c.point == 5 then
                local height = c.height or suite.IndicatorLayout.DisplayHeight(c)
                Check((math.abs(c.x) + c.width / 2) * c.scale <= narrow.width * 50
                    and (math.abs(c.y) + height / 2) * c.scale <= narrow.height * 50, key .. " clipped " .. name)
                local installed = suite.CopyValue(profile.suite.modules)
                suite.Presets.ApplyLayout(installed, {layout = key, width = narrow.width, height = narrow.height, overrides = overrides})
                Check(core.ProfileFields.Equal(c, installed[name]), key .. " different installed position " .. name)
            end
        end
    end
    if card == window.layoutCards[1] then
        local active = suite.CopyValue(profile.suite.modules)
        suite.Presets.ApplyLayout(active, { layout = key, width = view.modules.width, height = view.modules.height, overrides = overrides })
        for _, id in ipairs({"nameplates", "lootRolls", "questProgress", "announcements", "actionbars", "minimap"}) do
            if samples.enabled[id] then
                Check(core.ProfileFields.Equal(samples.enabled[id], active[id]), key .. " fitted sample " .. id)
            end
        end
        local narrow = { width = 1365, height = 768 }
        local fit, _, fittedModules = suite.InstallerPreviewModel.Build(profile, panel.source.frames, key, overrides, narrow)
        suite.Presets.samples.Attach(fit, profile, overrides, window.moduleRows, nil, fittedModules)
        if fit.samples.enabled.lootRolls then
            local rolls = fit.samples.enabled.lootRolls
            Check(rolls.width == 300 and rolls.scale == 70, key .. " unfitted loot rolls")
        end
        local oldQuick, oldBlocked = window.quick, window.quickBlocked
        window.quick, window.quickBlocked = true, { actionbars = "Bartender4", minimap = "SexyMap" }
        view:GetScript("OnKeyDown")(view, "RIGHT")
        Check(not view.modules.minimap and not view.modules.bar1 and not view.samples.index.actionbars
            and not view.samples.index.minimap, "next layout leaked Quick Setup conflicts")
        if view.samples.index.playerAuras then
            Check(view.modules.playerAuras and view.modules.playerDebuffs, "hiding minimap lost one or both aura rows")
        end
        window.quick, window.quickBlocked = oldQuick, oldBlocked
        view:GetScript("OnKeyDown")(view, "LEFT")
        samples, ui = view.samples, view.samples.ui
        ui.prev:GetScript("OnClick")(ui.prev)
        Check(ui.pos == #samples.ids, "previous from overview skipped the final module")
        samples:Close()
        local original = suite.CopyValue(profile)
        local all, none = {}, {}
        for _, row in ipairs(window.moduleRows) do all[row.id], none[row.id] = true, false end
        local stage = { width = view.modules.width, height = view.modules.height }
        local api = assert(suite.Presets.samples)
        api.Attach(stage, profile, all, window.moduleRows)
        local forced = stage.samples
        local missing = {suite = {modules = {}}}
        api.Attach(stage, missing, all, window.moduleRows, "bags")
        Check(#stage.samples.ids == 0 and not stage.samples.selected, "missing modules became selectable")
        Check(#forced.ids == #window.moduleRows, "an opt-in module cannot be previewed")
        for _, id in ipairs(forced.ids) do
            for step = 0, 1 do
                local art = ui.art
                art:Reset()
                api.Example(art, id, forced.enabled[id], step, forced.enabled)
                Check(art.n > 0, id .. " has no sample artwork")
            end
        end
        -- Character class, locale and optional APIs expose additional rows
        -- in the client. Exercise their painters even on a minimal fixture.
        for _, id in ipairs(suite.SuiteOrder) do
            local spec = suite.SuiteCatalog[id]
            local c = profile.suite.modules[id]
            if c and not spec.settingsOnly and not all[id] then
                ui.art:Reset()
                api.Example(ui.art, id, c, 0, forced.enabled)
                Check(ui.art.n > 0, "missing client-specific example " .. id)
            end
        end
        ui.art:Reset()
        api.Example(ui.art, "burningRushCue", {}, 0)
        Check(ui.art.lines[1]:GetText() == suite.Text("Burning Rush active"), "Burning Rush shows unrelated percentages")
        ui.art:Reset()
        api.Example(ui.art, "innervateCue", { highlightTarget = true }, 1)
        Check(ui.art.m >= 2 and ui.art.lines[2]:GetText() == suite.Text("%s whispered"):format("Arden"),
            "missing Innervate sender")
        ui.art:Reset()
        api.Example(ui.art, "tooltipIDs", {}, 0)
        for i = 1, ui.art.n do
            Check(ui.art.shapes[i]:GetHeight() > 4, "spell ID tooltip includes a progress bar")
        end
        ui.art:Reset()
        api.Example(ui.art, "flightTimer", { hideDisplay = true, width = 300, barHeight = 4 }, 0)
        Check(ui.art.n > 0 and ui.art.lines[1]:GetText() == suite.Text("Hidden"), "hidden flight drawn inline")
        ui.art:Reset()
        api.Example(ui.art, "lootToastFilter", { kindFilter = 2 }, 0)
        Check(ui.art.n > 0 and not ui.art.lines[1]:GetText():find("Thunderfury"), "unfiltered loot fallback")
        api.HUD(ui.art, stage, forced.enabled)
        Check(ui.art.n > 0, "missing active HUD")
        api.Attach(stage, profile, none, window.moduleRows)
        api.HUD(ui.art, stage, stage.samples.enabled)
        Check(#stage.samples.ids == 0 and ui.art.n == 0 and ui.art.m == 0, "an explicit false leaked")
        local blocked = suite.InstallerModules.PreviewChoices({ quick = true, quickBlocked = { bags = true } }, all)
        Check(all.bags == true and not blocked.bags, "hover wrote a quick conflict into the draft")
        api.Attach(stage, profile, blocked, window.moduleRows, "bags")
        Check(not stage.samples.index.bags and not stage.samples.selected, "blocked quick choice leaked")
        samples:Browse()
        Check(ui.picker:IsShown() and ui.page == 1, "missing chooser")
        ui.pageNext:GetScript("OnClick")(ui.pageNext)
        ui.rows[1]:GetScript("OnClick")(ui.rows[1])
        Check(ui.id == samples.ids[13] and ui.detail:IsShown() and not ui.picker:IsShown(), "wrong sample page")
        samples:Show(samples.index.bags)
        Check(ui.art.n > 0 and ui.step == 0, "no bag preview")
        local bag = samples.enabled.bags
        Check(bag.listView or ui.art.n == 2 + 6 * bag.inventoryColumns, "wrong inventory column count")
        local readRGB = suite.RGB
        local colors = {}
        suite.RGB = function(hex)
            if hex then colors[hex] = true end
            return readRGB(hex)
        end
        local plates = suite.CopyValue(samples.enabled.nameplates)
        plates.enemyBaseFillEnabled, plates.enemyRoleColors = false, false
        plates.enemyCasterEnabled, plates.enemyCasterColor = true, "bdabce"
        api.Example(ui.art, "nameplates", plates, 0)
        Check(not colors.bdabce, "role color still applied while disabled")
        plates.enemyRoleColors = true
        api.Example(ui.art, "nameplates", plates, 0)
        Check(colors.bdabce, "caster role ignored")
        suite.RGB = readRGB
        ui.pick:GetScript("OnClick")(ui.pick)
        Check(ui.art.n > 0 and ui.step == 1, "example not interactive")
        view.moduleButton:Click()
        Check(not ui.detail:IsShown() and not ui.current and not samples.visible, "disabled module still visible")
        Check(not ui.hud.clock.ticker and not ui.hud.clock.active, "HUD kept ticking when hidden")
        view.moduleButton:Click()
        Check(ui.hud.clock.ticker and ui.hud.clock.active and ui.hud.count > 0, "active casts did not restart")
        local cast = ui.hud.casts[1]
        ui.hud:Advance(.2)
        local width = cast.fill.width
        ui.hud:Advance(.7)
        Check(cast.fill.width ~= width, "cast progress is static")
        samples:Show(samples.index.nameplates)
        Check(ui.art.n > 0 and ui.id == "nameplates", "no plate sample")
        samples:Close()
        Check(not ui.id and ui.art.n == 0 and not ui.detail:IsShown(), "preview did not release surfaces")
        Check(suite.SuiteCatalog[client == "Forever" and "flightTimer" or "skyriding"] ~= nil, "client catalog")
        Check(core.ProfileFields.Equal(original, profile), "a preview mutated the factory profile")
    end
end

local function LinkFixtures(w, panel)
    -- The two widget fixtures model parent links differently. Supply the
    -- native visibility and scale fields read across that boundary.
    w.children, panel.canvas.children, UIParent.parent = {}, {}, false
    panel.canvas.scale, panel.scale, w.scale = 1, 1, w:GetScale()
    panel.canvas.strata, w.strata = "DIALOG", "DIALOG"
    w.IsVisible, panel.canvas.IsVisible = w.IsShown, panel.canvas.IsShown
end

local function CheckSizes(w, panel, view)
    local thumbnail = panel.canvas:GetWidth()
    Check(math.abs(thumbnail - 616) < .001 and math.abs(panel.canvas:GetHeight() - 346.5) < .001, "gallery preview size changed")
    -- At the presets full screen is the fitting room; from the next step on it only looks closer.
    w.next.scripts.OnClick()
    local stage = panel.canvas:GetWidth()
    Check(panel.canvas.point[2] == panel and stage > thumbnail, "the color step kept the small preview")
    w.fullScreen.scripts.OnClick()
    -- The harness does not dispatch inherited OnShow when the zoom parent appears.
    panel.canvas.scripts.OnShow(panel.canvas)
    Check(panel.canvas.point[2] == panel.zoom and view.inline, "zoom redocked to the stage")
    panel.zoom.close.scripts.OnClick()
    Check(panel.canvas.point[2] == panel and panel.canvas:GetWidth() == stage, "zoom did not restore the stage")
    w.back.scripts.OnClick()
    Check(math.abs(panel.canvas:GetWidth() - thumbnail) < .001, "Back did not restore the small preview")
end

local function CheckFittingRoom(client)
    local host = root .. "/../MidnightSimpleUnitFrames-8.0"
    local MenuWorld = dofile(host .. "/tools/tests/menu_core_world.lua")
    local codec = dofile(host .. "/tools/tests/encoding_util_emulator.lua")
    local mw = MenuWorld.Open(host, client, {
        page = "home", locale = "deDE", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = function(world)
            MenuWorld.InstallNativeUnitInputs(world)
            world.env.C_EncodingUtil = codec.New()
            world.env.Enum.CompressionMethod = codec.CompressionMethod
            world.env.Enum.CompressionLevel = codec.CompressionLevel
        end,
    })
    local core, menu, env = mw.core, mw.M, mw.env
    core.Lifecycle.Bound = true
    core.FinalizeLocale()
    core.EnsureFullLocaleLoaded()
    -- Exercise the API-gated encounter panel on one host. Never load a
    -- native encounter or leave its capability in another client fixture.
    local previousRoom, previousTitle = C_TrainingRoom, TRAINING_ROOM_ENCOUNTER_PANEL_TITLE
    if client == "Mainline" then
        C_TrainingRoom = { IsInTrainingRoom = function() return false end }
        TRAINING_ROOM_ENCOUNTER_PANEL_TITLE = "Training Room"
    end
    local suite = H.Setup({ root = root, forever = client == "Forever", msuf = core, uiWidth = 1920, uiHeight = 1080 })
    C_TrainingRoom, TRAINING_ROOM_ENCOUNTER_PANEL_TITLE = previousRoom, previousTitle
    Check((suite.SuiteCatalog.chamberControls ~= nil) == (client == "Mainline"), "training room fixture")
    -- The world's clock, a second later at every look, so no two clicks of the test are a double-click.
    local later = 0
    GetTime = function() later = later + 1 return env.GetTime() + later end
    GetTimePreciseSec = GetTime
    C_Timer.NewTicker = function(interval, callback)
        return { interval = interval, tick = callback, Cancel = function(ticker) ticker.stopped = true end }
    end
    MSUF_TryDecodeCompactString, MSUF_DB = core.PublicGlobals.MSUF_TryDecodeCompactString, env.MSUF_DB
    local original = menu.DeepCopy(env.MSUF_DB)
    SlashCmdList.MSUFSUITEINSTALL("install")
    local w = assert(MSUFSuiteInstallFrame)
    local panel = w.layoutPreview
    LinkFixtures(w, panel)
    H.Way(w, "full")
    Check(w.setupPreview == core.HostAPI.GetSetupPreview() and panel:IsShown(), "slash command missed the live preset list")
    Check(w:GetWidth() == 1240 and w:GetHeight() == 700, "wrong window size")
    Check(w.fullScreen.caption:GetText() == "Vollbild", "trial caption preceded locale loading")
    panel.canvas.scripts.OnShow(panel.canvas)
    local view = assert(menu.setupPreview)
    MenuWorld.FireVisibilityScripts(view)
    CheckSizes(w, panel, view)
    local function Try(card)
        card.scripts.OnClick(card)
        H.RunTimers()
        w.fullScreen.scripts.OnClick()
    end
    Check(#w.layoutCards == #suite.InstallerProfiles.Layouts and #w.layoutCards >= 10, "missing preset rows")
    local function CheckPortraits(layout)
        for unit, sample in pairs(view.root.units) do
            if sample:IsActive() then
                local holder = sample:Frame().MSUFPortraitHolder
                local visible = holder and holder:IsShown() or false
                Check(visible == sample.spec.portrait.enabled, layout .. " stale or missing portrait for " .. unit)
            end
        end
    end
    local function CheckPaint(layout)
        local scene = view.modules
        Check(view.count == (scene.raid and scene.raid.count or 5), layout .. " group changed between sizes")
        Check(view.boss == (scene.boss ~= nil), layout .. " boss stack changed between sizes")
        for _, item in ipairs(scene) do
            if item.module ~= "frames" then
                local slot = view.anchors[item.key]
                Check(slot and slot:IsShown(), layout .. " missing " .. item.key)
                local _, parent, _, x, y = slot:GetPoint()
                Check(parent == view and x == item.x and y == -item.y and slot:GetWidth() == item.width
                    and slot:GetHeight() == item.height, layout .. " moved " .. item.key)
                if item.kind == "meter" then
                    local bar = slot.parts[1]
                    Check(bar and bar:GetHeight() == item.config.barHeight, layout .. " meter row height")
                    local _, _, _, _, top = bar:GetPoint()
                    local expected = item.config.headerOutside and 0 or item.config.headerHeight
                    Check(top == -expected, layout .. " meter header")
                elseif item.kind == "icons" then
                    Check(slot.parts[item.count]:IsShown(), layout .. " incomplete " .. item.key)
                    local extra = slot.parts[item.count + 1]
                    Check(not extra or not extra:IsShown(), layout .. " old icons in " .. item.key)
                elseif item.kind == "map" and item.artwork then
                    Check(slot.trim and slot.trim:IsShown() and slot.trim:GetTexture() == item.artwork, layout .. " map frame")
                end
            end
        end
    end
    for _, card in ipairs(w.layoutCards) do
        local key = card.layout
        card.scripts.OnClick()
        H.RunTimers()
        Check(view.inline and view.db and view.modules.layout == key and view.slots[1]:IsShown(), key .. " inline")
        CheckPortraits(key)
        CheckPaint(key)
        local src, model = panel.source, suite.InstallerPreviewModel
        local authored = model.Build(src.profile, src.frames, key, src.overrides, model.Viewport(src.options))
        for _, item in ipairs(authored) do
            local actual = view.modules[item.key]
            Check(actual and actual.width == item.width and actual.height == item.height
                and actual.x == item.x and actual.y == item.y, key .. " drifted from preset: " .. item.key)
        end
        w.fullScreen.scripts.OnClick()
        Check(not view.inline and view.db and view.modules.layout == key and view:IsShown(), key .. " full screen")
        CheckPortraits(key)
        CheckPaint(key)
        Check(view:GetWidth() == view.modules.width and view:GetHeight() == view.modules.height, key .. " viewport")
        local normal = view.panel:GetScale()
        if key == "glow" then
            -- Half of a narrow column under the right edge is still an overlap.
            -- It should send the toolbar left when there is room on that side.
            local scene = view.samples
            local actual, width = scene.layout, view.panel:GetWidth() * normal
            scene.layout = { width = width + 400, height = actual.height,
                { key = "boss", x = width + 170, y = 0, width = 60, height = actual.height } }
            local _, shift = scene:Dock(false)
            scene.layout = actual
            Check(shift * normal <= -30, "toolbar ignores a partly covered boss")
        end
        -- A crowded edge shrinks the toolbar to 75% of its own size; a clear edge and the end of the samples bring it back.
        do
            local scene = view.samples
            local actual = scene.layout
            -- The client keeps a scale in single precision.
            local getScale = view.panel.GetScale
            view.panel.GetScale = function(panel)
                local part, exponent = math.frexp(getScale(panel))
                return math.ldexp(math.floor(part * 2 ^ 24 + .5), exponent - 24)
            end
            for _, size in ipairs({ 1, 10 / 7 }) do
                view.panel:SetScale(size)
                local own = view.panel:GetScale()
                -- The free strip at the bottom holds only a 75% toolbar, the one at the top a full one.
                local width, height = view.panel:GetWidth() * size, view.panel:GetHeight() * size
                local top, bottom = height + 30 * size, height * .9 + 14 * size
                scene.layout = { width = width + 20, height = height * 9,
                    { key = "boss", x = 0, y = top, width = width + 20, height = height * 9 - top - bottom } }
                for _ = 1, 2 do
                    view.dock(true)
                    Check(math.abs(view.panel:GetScale() / own - .75) < .001, "a crowded edge scales the toolbar to " .. view.panel:GetScale())
                    view.dock(false)
                    Check(view.panel:GetScale() == own, "a clear edge keeps the toolbar at " .. view.panel:GetScale() .. ", not " .. own)
                end
                view.dock(true)
                local ui = scene.ui
                scene:Detach()
                Check(ui.panel:GetScale() == own, "the closed samples left the toolbar at " .. ui.panel:GetScale() .. ", not " .. own)
                scene:Mount(view.moduleLayer, view.panel, false, false, view.showModules, view.anchors, view.dock)
            end
            scene.layout, view.panel.GetScale = actual, getScale
        end
        for _, scale in ipairs({ normal, 2 / 3 }) do
            view.panel:SetScale(scale)
            for _, bottom in ipairs({ true, false }) do
                view.dock(bottom)
                local _, _, _, shift, offset = view.panel:GetPoint()
                local top = math.abs(offset) * scale
                local far = top + view.panel:GetHeight() * scale
                local left = (view.modules.width - view.panel:GetWidth() * scale) / 2 + shift * scale
                local right = left + view.panel:GetWidth() * scale
                Check(left >= 0 and right <= view.modules.width and far <= view.modules.height, "toolbar outside " .. key)
                for _, r in ipairs(view.modules) do
                    local edge = bottom and view.modules.height - r.y or r.y + r.height
                    if (r.module == "actionbars" or r.key == "experience") and r.x + r.width > left and r.x < right then
                        Check(edge <= top or edge - r.height >= far, key .. " toolbar hides " .. r.key .. " at " .. scale)
                    end
                end
            end
        end
        view.panel:SetScale(normal)
        view.dock(false)
        CheckExamples(suite, view, w, panel, card, key, client, core)
        view.sizes[20]:Click()
        view.bossButton:Click()
        local boss = view.boss
        view:GetScript("OnKeyDown")(view, "RIGHT")
        Check(view.count == 20 and view.boss == boss, key .. " manual choices reset")
        Check(view.db and view.modules.layout ~= key, key .. " next")
        view:GetScript("OnKeyDown")(view, "ESCAPE")
        Check(view.inline and view.modules.layout == key, key .. " cancel")
    end
    local prepare, imports = w.setupPreview.Prepare, 0
    w.setupPreview.Prepare = function(...) imports = imports + 1 return prepare(...) end
    local getWidth = UIParent.GetWidth
    UIParent.GetWidth = function() return 1506 end
    core.EventBus:Publish("UI_SCALE_CHANGED")
    core.Scheduler.frame:GetScript("OnUpdate")()
    Check(view.modules.width == 1506 and imports == 0, "resize reimported the profile or kept stale dimensions")
    UIParent.GetWidth, w.setupPreview.Prepare = getWidth, prepare
    core.EventBus:Publish("UI_SCALE_CHANGED")
    core.Scheduler.frame:GetScript("OnUpdate")()
    local staged = view.db
    core.EventBus:Publish("PLAYER_ENTERING_WORLD")
    Check(view.inline and view.db == staged and view.root.units.player:IsActive(), "world entry rebuilt the staged profile")
    for _, event in ipairs({ "UI_SCALE_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        Try(w.layoutCards[1])
        core.EventBus:Publish(event)
        Check(view.inline and view:IsShown() and view:GetParent() == panel.canvas, event .. " lost the installer preview")
    end
    Try(w.layoutCards[1])
    view:GetScript("OnKeyDown")(view, "RIGHT")
    view.keep:Click()
    Check(view.inline and view.modules.layout == w.layoutCards[2].layout, "selection lost")
    local frames = panel.frames
    panel.frames = function() return nil end
    suite.Installer.Refresh()
    Check(panel.unavailable:IsShown() and not view:IsShown() and not panel.regions[1]:IsShown(), "stale hit targets")
    panel.frames = frames
    suite.Installer.Refresh()
    Check(not panel.unavailable:IsShown() and view.inline and view.db, "valid scene did not recover")
    Check(core.ProfileFields.Equal(original, env.MSUF_DB), "live profile changed")
    -- An outside profile switch must retire the canvas and its click targets
    -- together. No queued resize may resurrect the previous draft.
    local name = env.MSUF_ActiveProfile
    local function Switch(nextName)
        env.MSUF_ActiveProfile = nextName
        core.EventBus:Publish("CONFIG_APPLIED", "profile")
    end
    for _, fullscreen in ipairs({ false, true }) do
        if fullscreen then Try(w.layoutCards[1]) end
        Check(view:IsShown() and panel.regions[1]:IsShown(), "missing interactive scene")
        if not fullscreen then core.EventBus:Publish("UI_SCALE_CHANGED") end
        Switch("other profile")
        core.Scheduler.frame:GetScript("OnUpdate")()
        Check(not w:IsShown() and not view:IsShown() and not view.identity and not panel.layoutScene,
            "external profile change left active installer targets")
        Switch(name)
        Check(H.Open(suite) == w, "installer could not reopen after external profile change")
        panel.canvas.scripts.OnShow(panel.canvas)
        Check(view:IsShown() and panel.regions[1]:IsShown(), "reopened preview is not interactive")
    end
    -- A refused install may change identity and roll back synchronously.
    local profiles = suite.SuiteProfiles
    for method, action in pairs({ InstallFactory = suite.Installer.Apply, Activate = suite.Installer.UseExistingProfile }) do
        local saved, invoked = profiles[method], false
        profiles[method] = function()
            invoked = true
            Switch("installer target")
            Check(w:IsShown() and view:IsShown(), "installer interrupted its own transaction")
            Switch(name)
            return false, "refused"
        end
        local ok, why = action("other profile")
        profiles[method] = saved
        Check(invoked and not ok and why == "refused", method .. " did not test rollback: " .. tostring(why))
        Check(w:IsShown() and view:IsShown() and core.ProfileRuntime.IsCurrentIdentity(view.identity), "rollback lost draft")
    end
    -- A saved profile shown on the first page belongs to the setup as well: a refused switch leaves its picture.
    w:Hide()
    MSUF_GlobalDB.profiles[name], MSUF_GlobalDB.profiles["Z second"] = menu.DeepCopy(original), menu.DeepCopy(original)
    assert(suite.Database.Create("Z second", false))
    Check(H.Begin(suite, "existing") == w and w.existing.rows[1].profileName == name, "the saved profiles did not open")
    H.Click(w.existing.rows[1])
    panel.canvas.scripts.OnShow(panel.canvas)
    Check(view:IsShown() and view.installer == w, "a saved profile is not shown by the setup")
    local activateProfile = profiles.Activate
    profiles.Activate = function()
        Switch("installer target")
        core.EventBus:Publish("UI_SCALE_CHANGED")
        core.Scheduler.frame:GetScript("OnUpdate")()
        Switch(name)
        return false, "refused"
    end
    H.Click(w.next)
    profiles.Activate = activateProfile
    core.EventBus:Publish("UI_SCALE_CHANGED")
    core.Scheduler.frame:GetScript("OnUpdate")()
    Check(w:IsShown() and view:IsShown() and view.identity, "a refused switch left the first page without its picture")
    w:Hide()
    Check(H.Open(suite) == w, "the setup did not open again")
    panel.canvas.scripts.OnShow(panel.canvas)
    Check(#H.reported == 0, table.concat(H.reported, "\n"))
    local activate = profiles.Activate
    profiles.Activate = function()
        Switch("interrupted")
        error("aborted profile switch")
    end
    local _, applied = suite.Dispatch(suite.Finish, suite.Installer.UseExistingProfile, "other profile")
    profiles.Activate = activate
    Check(not applied and #H.reported == 1 and H.reported[1]:find("aborted profile switch", 1, true), "lost profile error")
    table.remove(H.reported)
    Switch(name)
    Check(not w:IsShown() and not view:IsShown(), "an interrupted transaction claimed the next profile change")
    local function Reopen()
        Check(H.Open(suite) == w, "synchronous reopen failed")
        panel.canvas.scripts.OnShow(panel.canvas)
    end
    Check(suite.Installer.Open(nil, false, "yulu", { onBack = Reopen }), "staged open failed")
    H.RunTimers()
    panel.canvas.scripts.OnShow(panel.canvas)
    w:Hide()
    Check(w:IsShown() and panel.source and panel.layoutScene and view:IsShown(), "old OnHide cleared the reopened scene")
    panel.refit()
    Check(view.modules == panel.layoutScene, "reopened scene cannot refit")
    core.Util.InCombat("PLAYER_REGEN_DISABLED")
    core.EventBus:Publish("PLAYER_REGEN_DISABLED")
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    core.EventBus:Publish("PLAYER_REGEN_ENABLED")
    Check(not w:IsShown() or view.inline and view:IsShown(), "combat left an empty installer canvas")
    w:Hide()
end

CheckFittingRoom("Mainline")
CheckFittingRoom("Forever")
print("Suite first login: " .. checks .. " checks passed across both hosts and clients")
