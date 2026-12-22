local suiteRoot = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local root = arg[3] or (suiteRoot:match("^(.*)/[^/]+$") .. "/MidnightSimpleUnitFrames")
local flavor = arg[2] or "Mainline"
local Open = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().Open
local mw = Open(root, flavor, { page = "gameplay", clientScriptBindings = true, tocMetadata = true })
local env, M, core = mw.env, mw.M, mw.core
env.C_GameRules = { IsGameRuleActive = function() return false end }
local constants = env.Constants
env.Constants = setmetatable({ ChatFrameConstants = { MaxChatWindows = 10 } }, { __index = constants })
env.GetChatWindowInfo = function(index) return index == 1 and "General" or "" end
local methods = getmetatable(env.UIParent).__index
for _, key in ipairs({ "SetDrawBling", "SetSwipeColor", "SetSwipeTexture", "SetReverse", "SetEdgeScale", "SetMotionScriptsWhileDisabled", "SetCooldownFromDurationObject",
    -- The Nameplates editor preview (the texture search hit opens it).
    "ClearTextureSlice", "SetVertexOffset", "SetGradient", "SetPointsOffset", "SetTextHeight", "RemoveMaskTexture",
    "SetStartPoint", "SetEndPoint", "SetThickness" }) do
    methods[key] = methods[key] or function() end
end
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
methods.GetCountdownFontString = methods.GetCountdownFontString or function(self)
    if not self.countdownFont then self.countdownFont = self:CreateFontString(nil, "OVERLAY") end
    return self.countdownFont
end
methods.GetThumbTexture = function(self)
    if not self.testThumb then self.testThumb = self:CreateTexture(nil, "ARTWORK") end
    return self.testThumb
end
local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
local disabled = {}
local Support = assert(loadfile(suiteRoot .. "/tools/tests/suite_test_support.lua"))()
env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 0 end
env.C_SpecializationInfo.GetSpecialization = env.C_SpecializationInfo.GetSpecialization or function() return nil end
env.C_EventUtils = env.C_EventUtils or {}
local isEventValid = env.C_EventUtils.IsEventValid
env.C_EventUtils.IsEventValid = function(event)
    if event == "UNIT_COMBAT" then return true end
    return not isEventValid or isEventValid(event)
end
local getCVar = env.C_CVar.GetCVar
env.C_CVar.GetCVar = function(key) if key == "combinedBags" then return "1" end return getCVar(key) end
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
    DoesAddOnExist = function() return true end,
    GetAddOnEnableState = function(name) return disabled[name] and 0 or 2 end,
    LoadAddOn = function(name)
        if Support.LoadLocaleAddon(suiteRoot, name, env) then loaded[name] = true; return true end
        return false, "MISSING"
    end,
    GetNumAddOns = function() return 0 end,
}
local function Load(addon, ns)
    for _, file in ipairs(Support.TocFiles(suiteRoot, addon, "Mainline")) do
        if file:match("%.lua$") then
            local ok, why = mw.world:LoadFile(suiteRoot .. "/" .. addon .. "/" .. file, addon, ns)
            assert(ok, file .. ": " .. tostring(why))
        end
    end
    loaded[addon] = true
end
assert(not (M.cache.gameplay and M.cache.gameplay.qualityOfLifeView),
    "standalone MSUF already exposed Suite controls")
assert(mw:Select("opt_castbar"))
mw:RunTimers()
for _, widget in ipairs(M.cache.opt_castbar.searchWidgets or {}) do
    local record = widget._msuf2RuntimeControlRecord
    assert(not (record and (record.settingKey or ""):find("msufsuite.", 1, true)),
        "standalone MSUF already exposed Suite castbar artwork")
end
if flavor ~= "Forever" then
    assert(mw:Select("opt_misc"))
    for _, widget in ipairs(M.cache.opt_misc.searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        assert(not (record and (record.settingKey or ""):find("msufsuite.", 1, true)),
            "standalone MSUF already exposed Suite tooltips")
    end
end
-- The Suite extends MSUF's Gameplay page; it stays the visible page while the Suite attaches.
assert(mw:Select("gameplay"))
mw:RunTimers()
for _, widget in ipairs(M.cache.gameplay.searchWidgets or {}) do
    local record = widget._msuf2RuntimeControlRecord
    assert(not (record and (record.settingKey or ""):find("msufsuite.", 1, true)),
        "standalone MSUF already exposed Suite Gameplay helpers")
end
local NS = {}
Load("MSUF_Suite", NS)
assert(NS.Database.Initialize(nil))
local S, W = NS.Suite, core.ProfileWorkbench
local defaults = core.ProfileFields.CopySnapshot(M.EnsureDB())
core.MSUF_CreateFactoryDefaultProfile = function() return core.ProfileFields.CopySnapshot(defaults) end
env.MSUF_ForceReanchorAllUnitFrames_Once = function() end
-- The menu world does not initialize live unit-frame text runtimes.
env.MSUF_UFCore_NotifyConfigChanged = function() end
local originalContext = M.Search.Text.ControlContext
local finishCalls = 0
local originalRegister = NS.HostBridge.RegisterPageExtension
NS.HostBridge.RegisterPageExtension = function(menu, pageKey, name, provider)
    local finish = provider.finish
    provider.finish = function(key)
        finishCalls = finishCalls + 1
        return finish(key)
    end
    return originalRegister(menu, pageKey, name, provider)
end
local P = {}
dofile(suiteRoot .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
NS.HostBridge.RegisterPageExtension = originalRegister

local checks = 0
local function Check(value, why)
    checks = checks + 1
    assert(value, why)
end
-- Checks the editor framework (Menu/EditorNav.lua, Menu/EditorSearchHost.lua, Menu/Search.lua; another
-- owner) does not pass yet: collected so the rest still runs, asserted at the end (red until fixed).
local gaps = {}
local function Gap(value, why)
    checks = checks + 1
    if not value then gaps[#gaps + 1] = why end
end
local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
end
local function Select(page)
    Check(mw:Select(page) ~= false, "failed to open " .. page)
    Settle()
end
local function Widget(key)
    local entry = M.cache[M.activeKey]
    for _, widget in ipairs(entry.searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        if record then
            if record.settingKey == key or (widget._msuf2ControlSchema or {}).setting == key then return widget end
            for _, setting in ipairs(record.searchSettingKeys or {}) do if setting == key then return widget end end
        end
    end
end
Check(P.GameplayPage.registered, "Suite Gameplay extension not registered")
Check(M.ALIASES.brez == "gameplay" and M.ALIASES.innervate == "gameplay" and M.ALIASES.qol == "suite_qualityOfLife",
    "the Gameplay words do not open the Gameplay page")
local function CheckProcAlertMover()
    local previousAPI, alerts, mover = env.MSUF_EditModeAPI, nil, nil
    local runtime = setmetatable({ Text = NS.Text, Install = function(_, module) alerts = module end }, { __index = S })
    local namespace = { NS = NS, Suite = runtime }
    env.MSUF_EditModeAPI = { RegisterElement = function(owner, record)
        Check(owner == "MSUFSuite.procAlerts" and record.id == "alerts", "wrong Proc Alerts mover")
        mover = record
        return true
    end }
    Check(mw.world:LoadFile(suiteRoot .. "/MSUF_Suite_Modules/EditMode.lua", "MSUF_Suite_Modules", namespace))
    Check(mw.world:LoadFile(suiteRoot .. "/MSUF_Suite_QualityOfLife/ProcAlerts.lua", "MSUF_Suite_QualityOfLife", namespace))
    alerts:RegisterMovers()
    env.MSUF_EditModeAPI = previousAPI
    Check(mover, "Proc Alerts mover not available")

    M.InvalidatePage("gameplay")
    for _, scenario in ipairs({ "cold", "cached" }) do
        Select("home")
        Check(mover.openSettings(), "Proc Alerts Edit Mode link failed on a " .. scenario .. " page")
        Settle()
        Check(M.activeKey == "gameplay", "Proc Alerts Edit Mode link opened the wrong page")
        local row = M.cache.gameplay.qualityOfLifeFeatureRows.suite_qualityOfLife_procAlerts_proc_alerts
        Check(row and row.details and row.details:IsVisible(), "Proc Alerts Edit Mode link did not reveal the settings")
        row.reveal(false)
    end
end
if arg[4] == "proc-alerts" then
    CheckProcAlertMover()
    print("Proc Alerts Edit Mode link: " .. flavor .. " " .. checks .. " checks")
    return
end
-- Attaching rebuilds the visible page it extends. The tooltip helpers moved from MSUF's Misc page
-- to the Suite's Tooltips page (owner, 2026-11-21): Misc gets none of them.
Check(M.activeKey == "gameplay" and Widget("msufsuite.actionTracker.enabled")
    and Widget("msufsuite.actionTracker.enabled"):IsVisible(),
    "attaching Suite did not update the already visible Gameplay page")
if flavor ~= "Forever" then
    Select("opt_misc")
    for _, widget in ipairs(M.cache.opt_misc.searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        Check(not (record and (record.settingKey or ""):find("msufsuite.tooltip", 1, true)),
            "the Suite still appends tooltip helpers to MSUF's Misc page")
    end
end
CheckProcAlertMover()
if originalContext then
    local context = M.Search.Text.ControlContext
    Check(context("msufsuite.enemyCastStack.enabled") == "", "Suite setting leaked raw search words")
    Check(context("suite_qualityOfLife_enemyCastStack_dungeon_casts") == "", "Suite section leaked raw search words")
    for _, key in ipairs({ "gameplay.enableCombatTimer", "gameplay_crosshair", "msufsuiteX.foo", 42, false }) do
        Check(context(key) == originalContext(key), "Suite adapter changed another search context")
    end
    Check(context(nil) == originalContext(nil), "Suite adapter changed nil search context")
else
    Check(M.Search.Text.ControlContext == nil, "host without context helper acquired a shim")
end
if M.HasPageExtension then
    Check(M.HasPageExtension("gameplay", "MSUF_Suite.Gameplay"), "host lost extension")
end
local gameplayNav
for _, item in ipairs(M.navItems) do if item.key == "gameplay" then gameplayNav = item end end
Check(gameplayNav and gameplayNav.group == "general", "Suite helpers must use General > Gameplay")
Check(#P.QoLView.GetCategories() == 6, "Gameplay helpers remained in QoL")
P.SortQualityOfLifeCategories()
local features = {}
for _, feature in ipairs(P.QoLView.GameplayCategory.features) do features[feature.id] = feature end
local moved = 0
for id in pairs(features) do
    moved = moved + 1
    Check(P.GameplayPage.Relocated(id), "module not relocated: " .. id)
end
-- 15 combat helpers plus the target DoT estimate and castbar enhancements (Combat information).
Check(moved == 17, "wrong Gameplay inventory")
local rows = {}
for _, row in ipairs(P.SearchRows()) do
    local id = row.suiteModuleId
    if features[id] then
        Check(row.pageKey == "gameplay", "search points to old page: " .. id)
        Check(P.Available(id), "search exposed an unavailable Suite action: " .. id)
        rows[row.settingKey or row.controlId or row.sectionId] = row
    end
end
local key = "msufsuite.actionTracker.enabled"
Check(rows[key], "combat feature missing from cold search")
Check(rows["msufsuite.procAlerts.enabled"], "Proc Alerts missing from Gameplay search")
local floatingTextKey = "msufsuite.floatingCombatText.enabled"
local floatingTextAvailable, floatingTextReason = S.Availability("floatingCombatText")
Check(floatingTextAvailable, tostring(floatingTextReason))
Check((rows[floatingTextKey] ~= nil) == floatingTextAvailable, "wrong floating combat text search visibility")
Check((rows["msufsuite.floatingCombatText.font"] ~= nil) == floatingTextAvailable,
    "floating combat text font picker is missing from Gameplay search")
for _, setting in ipairs({ "hitSide", "avoidSide", "scrollStyle", "showXP", "showLevelUp", "xpSide" }) do
    Check(rows["msufsuite.floatingCombatText." .. setting], "scrolling combat text setting missing from Gameplay search")
end
local worldTextKey = "msufsuite.floatingCombatText.hideBlizzardWorldText"
local worldTextRow = rows[worldTextKey]
Check((worldTextRow ~= nil) == (flavor == "Forever"), "World text search did not follow client availability")
local xpPlacement = rows["msufsuite.floatingCombatText.xpSide"]
Check(xpPlacement.label:find("XP", 1, true), "XP placement has no direct search label")
local original = { pageKey = "suite_qualityOfLife", settingKey = key,
    sectionId = "suite_qualityOfLife_actionTracker_action_tracker" }
local page, target = P.GameplayPage.Resolve(original.pageKey, original)
Check(page == "gameplay" and target.settingKey == key, "saved search did not move")
Check(original.pageKey == "suite_qualityOfLife", "saved search was mutated")
Select("gameplay")
Check(Widget("gameplay.enableCombatTimer"), "extension replaced core Gameplay controls")
Check(Widget(key), "Suite feature toggle missing")
Check(Widget(floatingTextKey), "floating combat text row missing")
local contextFunction = M.Search.Text.ControlContext
local version = M.pages.gameplay.version
P.GameplayPage.Register()
Check(M.pages.gameplay.version == version, "repeat registration duplicated Gameplay")
Check(M.Search.Text.ControlContext == contextFunction, "repeat registration wrapped search twice")
Select("suite_qualityOfLife")
local view = M.cache.suite_qualityOfLife.qualityOfLifeView
Check(view and #view.selector.buttons == 6 and type(view.selector.GetLayoutMetrics) == "function",
    "QoL must use the same directly clickable groups as Unitframes")
if M.cache.suite_qualityOfLife.resizeCallbacks then
    local savedWidth = view.selector:GetWidth()
    local savedTop = view.top
    view.selector:SetWidth(360)
    for _, callback in ipairs(M.cache.suite_qualityOfLife.resizeCallbacks or {}) do callback() end
    view:SetFilter(view.filter)
    Check(view.top > savedTop, "retained selector did not wrap")
    Check(view.body:GetHeight() == view.top + view.panels[view.selected].height, "retained body height lost wrapped header")
    view:SelectCategory("lootMerchants")
    Check(view.body:GetHeight() == view.top + view.panels[view.selected].height, "category switch lost wrapped height")
    view.selector:SetWidth(savedWidth)
    for _, callback in ipairs(M.cache.suite_qualityOfLife.resizeCallbacks or {}) do callback() end
    view:SetFilter(view.filter)
    Check(view.top == savedTop, "selector unwrap did not restore top")
    Check(view.body:GetHeight() == view.top + view.panels[view.selected].height, "unwrapped body height wrong")
end
local history = M.CanUndo and M.CanUndo()
view.selector.buttons[2]:GetScript("OnClick")(view.selector.buttons[2])
Check(view.selected == "lootMerchants", "native group click did not select its contents")
Check(not history or M.CanUndo(), "navigation disturbed history")

M.InvalidatePage("gameplay")
Select("home")
Check(S.Open("actionTracker"), "cold runtime shortcut failed")
Settle()
Check(M.activeKey == "gameplay" and Widget(key), "runtime shortcut opened wrong page")
Select("home")
local api = M.Search._CoreAPI
api.GetSearchRecords()
if api.WhenIndexReady then
    local indexed = false
    Check(api.WhenIndexReady(function() indexed = true end), "XP search index could not start")
    Settle()
    Check(indexed, "XP search index did not finish")
end
local xpTarget
local xpResults = api.SearchPages("XP")
for i = 1, math.min(6, #xpResults) do
    local target = xpResults[i].exactTarget
    if target and target.settingKey == xpPlacement.settingKey then
        xpTarget = target
        break
    end
end
Check(xpTarget, "XP placement missing from the first six results for XP")
local ok, focused, exact = api.OpenSearchTarget(xpTarget.pageKey, "XP", nil, nil, nil, xpTarget)
Settle()
Check(ok and focused and exact and Widget(xpPlacement.settingKey), "XP placement failed exact navigation")
if worldTextRow then
    ok, focused, exact = api.OpenSearchTarget(worldTextRow.pageKey, worldTextRow.label, nil, nil, nil, worldTextRow)
    Settle()
    Check(ok and focused and exact and Widget(worldTextKey), "World text search did not open its switch")
end
Select("home")
ok, focused, exact = api.OpenSearchTarget(original.pageKey, "Action tracker", nil, nil, nil, original)
Settle()
Check(ok and focused and exact and M.activeKey == "gameplay", "legacy toggle failed exact navigation")
local oldCategory = { pageKey = "suite_qualityOfLife", sectionId = "suite_qualityOfLife_category_combatAlerts" }
Select("home")
ok, focused = api.OpenSearchTarget(oldCategory.pageKey, "Combat & Alerts", nil, nil, nil, oldCategory)
Settle()
Check(ok and focused and M.activeKey == "gameplay", "legacy category failed navigation")
local detail
for _, row in pairs(rows) do
    if row.suiteModuleId == "actionTracker" and row.settingKey ~= key and row.kind ~= "button" then
        detail = row
        break
    end
end
Check(detail, "detail search row missing")
Select("home")
ok, focused, exact = api.OpenSearchTarget(detail.pageKey, detail.label, nil, nil, nil, detail)
Settle()
Check(ok and focused and exact and Widget(detail.settingKey), "detail failed exact navigation")

-- Merged switch+value controls relocated from Quality of Life to Gameplay must resolve
-- their value setting keys to the merged switch widget on Gameplay as well as old QoL bookmarks.
do
    local byKey = {}
    for _, row in pairs(rows) do
        if row.settingKey then byKey[row.settingKey] = row end
    end
    local pairsToCheck = { { "msufsuite.procAlerts.pulseSpeed", "msufsuite.procAlerts.pulse" } }
    if flavor == "Mainline" then
        pairsToCheck[#pairsToCheck + 1] = { "msufsuite.cursorEffects.dotSize", "msufsuite.cursorEffects.showDot" }
    end
    for _, pair in ipairs(pairsToCheck) do
        local row = byKey[pair[1]]
        Check(row, "missing Gameplay search row for " .. pair[1])
        Check(row.pageKey == "gameplay", "expected Gameplay pageKey for " .. pair[1])
        Select("home")
        ok, focused, exact = api.OpenSearchTarget(row.pageKey, row.label, nil, nil, nil, row)
        Settle()
        Check(ok and focused and exact, "merged Gameplay value failed exact navigation: " .. pair[1])
        Check(Widget(pair[2]), "merged switch widget missing after navigating to " .. pair[1])
    end
    if flavor == "Mainline" then
        local oldBookmark = { pageKey = "suite_qualityOfLife", settingKey = "msufsuite.cursorEffects.dotSize" }
        Select("home")
        ok, focused, exact = api.OpenSearchTarget(oldBookmark.pageKey, "Dot size", nil, nil, nil, oldBookmark)
        Settle()
        Check(ok and focused and exact and M.activeKey == "gameplay", "old QoL merged value bookmark failed")
    end
end

-- QoL reset preserves the moved settings; Gameplay reset includes both stores.
S.Config("actionTracker").enabled = not P.catalog.actionTracker.rules.enabled.default
local saved = S.Config("actionTracker").enabled
S.Config("actionTracker").width = 370
Check(M.ResetPageToDefaults("suite_qualityOfLife"), "QoL reset failed")
Check(S.Config("actionTracker").enabled == saved, "QoL reset changed moved settings")
Check(S.Config("actionTracker").width == 370, "QoL reset changed moved layout")
local gameplay = M.AdvancedPage.Gameplay()
gameplay.enableCombatTimer = true
local warning = M.BuildPageResetWarning("gameplay")
Check(warning and warning:find("Suite", 1, true), "combined reset warning omitted Suite")
Check(M.ResetPageToDefaults("gameplay"), "combined Gameplay reset failed")
Check(S.Config("actionTracker").enabled == saved, "page reset changed module enablement")
Check(S.Config("actionTracker").width == P.catalog.actionTracker.rules.width.default, "Suite reset incomplete")
Check(M.Undo(), "combined reset cannot be undone")
Check(S.Config("actionTracker").enabled == saved, "Undo did not restore Suite settings")
Check(S.Config("actionTracker").width == 370, "Undo did not restore Suite layout")
Check(M.AdvancedPage.Gameplay().enableCombatTimer == true, "Undo did not restore host settings")
-- A page tail without a reset of its own (the nameplate rows on Fonts) leaves the host's reset alone.
Check(M.ResetPageToDefaults("opt_fonts") == true, "a page tail without a reset broke the Fonts reset")
-- A partial extension failure must keep host and Suite changes undoable.
local beforeFinish = finishCalls
local originalReset = P.S.Reset
P.S.Reset = function(id)
    local result = originalReset(id)
    if id == "actionTracker" then return false end
    return result
end
Check(not M.ResetPageToDefaults("gameplay"), "partial Suite failure was reported as success")
P.S.Reset = originalReset
Check(finishCalls == beforeFinish + 1, "partial reset skipped refresh/cleanup")
Check(M.Undo(), "partial Gameplay reset lost its undo entry")
Check(S.Config("actionTracker").width == 370 and M.AdvancedPage.Gameplay().enableCombatTimer == true,
    "partial reset Undo did not restore both owners")
local combat = env.UnitAffectingCombat
env.UnitAffectingCombat = function() return true end
Check(not M.ResetPageToDefaults("gameplay"), "reset allowed during combat")
env.UnitAffectingCombat = combat

-- Artwork is native to MSUF; Suite must not append another owner.
local function CheckCastbarArtwork()
    local profiles = env.MSUF_GlobalDB.profiles
    profiles.ArtworkTransferTest = { general = {
        castbarTexture = "Interface\\AddOns\\MSUF_Suite\\Media\\BlizzardFrames\\CastFill.tga" } }
    local legacy = { profiles = {
        ArtworkTransferTest = { suite = { modules = { castbarArt = { enabled = true, namePanel = false } } } },
        UnmatchedArtworkTest = { suite = { modules = { castbarArt = { enabled = true } } } },
    } }
    NS.HostBridge.MigrateLegacyCastbarArtwork(legacy)
    local general = profiles.ArtworkTransferTest.general
    Check(general.castbarArtworkEnabled and general.castbarArtworkNamePanel == false
        and general.castbarTexture == "MSUF Blizzard Cast", "old Suite design did not transfer to inactive MSUF profile")
    Check(not legacy.profiles.ArtworkTransferTest.suite.modules.castbarArt,
        "successfully transferred Suite artwork settings remain active")
    Check(legacy.profiles.UnmatchedArtworkTest.suite.modules.castbarArt,
        "unmatched Suite artwork settings were discarded")
    profiles.ArtworkTransferTest = nil
    local activeName = assert(NS.HostBridge.ActiveFrameProfileName())
    local active = NS.HostBridge.CurrentFrameProfile().general
    local enabled, panel, texture = active.castbarArtworkEnabled, active.castbarArtworkNamePanel, active.castbarTexture
    active.castbarArtworkEnabled, active.castbarArtworkNamePanel = nil, nil
    active.castbarTexture = "Interface\\AddOns\\MSUF_Suite\\Media\\BlizzardFrames\\CastFill.tga"
    local activeLegacy = { profiles = { [activeName] = { suite = { modules = {
        castbarArt = { enabled = true, namePanel = false } } } } } }
    NS.HostBridge.MigrateLegacyCastbarArtwork(activeLegacy)
    Check(active.castbarArtworkEnabled and active.castbarArtworkNamePanel == false
        and active.castbarTexture == "MSUF Blizzard Cast", "active artwork settings did not transfer")
    if core.Castbars.Config then
        local current = core.Castbars.Config.Read().general
        Check(current.castbarArtworkEnabled and current.castbarArtworkNamePanel == false,
            "active artwork migration left a stale runtime snapshot")
    end
    active.castbarArtworkEnabled, active.castbarArtworkNamePanel, active.castbarTexture = enabled, panel, texture
    if core.Castbars.Config then core.Castbars.Config.Compile("style") end
    Check(not P.CastbarArtworkPage and not S.catalog.castbarArt and not S.instances.castbarArt,
        "Suite still registers a castbar artwork owner")
    Check(not P.QoLView.FindFeature("castbarArt"), "Suite still advertises castbar artwork")
    for _, row in ipairs(P.SearchRows()) do
        Check(row.suiteModuleId ~= "castbarArt", "Suite still indexes castbar artwork")
    end
    Select("opt_castbar")
    Check(not Widget("msufsuite.castbarArt.enabled") and not Widget("msufsuite.castbarArt.namePanel"),
        "Suite still appends duplicate castbar artwork controls")
    if core.MSUF_CastbarStyle and core.MSUF_CastbarStyle.ApplyCastbarArtwork then
        M.Widgets.EnsureSectionContent(assert(M.cache.opt_castbar.sections.castbar_textures))
        Settle()
        local found = {}
        local function Walk(frame)
            local action = frame._msuf2CommandAction
            if action and action.settingKey then found[action.settingKey] = true end
            for _, child in ipairs(frame.children or {}) do if child.parent == frame then Walk(child) end end
        end
        Walk(M.cache.opt_castbar.wrapper)
        Check(found["general.castbarArtworkEnabled"] and found["general.castbarArtworkNamePanel"],
            "native MSUF castbar controls disappeared when Suite loaded")
        for _, target in ipairs({
            { pageKey = "suite_qualityOfLife", settingKey = "msufsuite.castbarArt.namePanel" },
            { pageKey = "suite_qualityOfLife", sectionId = "suite_qualityOfLife_castbarArt_castbar_art" },
            { pageKey = "opt_castbar", controlId = P.Meta("opt_castbar", "castbarArt", "enabled",
                "setting", "opt_castbar_castbarArt_module").controlId },
        }) do
            Select("home")
            local called, opened, focused = api.OpenSearchTarget(target.pageKey, "Castbar artwork", nil, nil, nil, target)
            Settle()
            Check(called and opened and focused and M.activeKey == "opt_castbar", "old artwork favourite did not open native settings")
        end
    end
end

local function CheckNameplateBarTextures()
    for _, key in ipairs({ "enemyNativeHealthFillTexture", "enemyNativeFocusHealthFillTexture", "enemyNativeCastBackgroundTexture" }) do
        -- Only a core without the preset hook keeps the Bars scope (its note and button); the Castbar page and a core
        -- with the hook hold no Suite section, and the old targets open the editor.
        local spec = P.NameplateBarTextures.Target(key)
        local former = spec or { page = key:find("Cast") and "opt_castbar" or "opt_bars",
            section = key:find("Cast") and "suite_nameplate_cast_textures" or "suite_nameplate_health_textures" }
        Select(former.page)
        local sections = M.cache[former.page].sections
        if not spec then
            for section in pairs(sections) do
                Check(not tostring(section):find("^suite_nameplate"), former.page .. " builds the Suite section " .. tostring(section))
            end
        else
            -- The Bars scope holds a note and a button; the picker lives on the Nameplates page.
            Check(not sections[spec.section] and sections.suite_nameplate_bars_note,
                "the Bars scope builds a texture picker or lost its note")
            M.Widgets.EnsureSectionContent(sections.suite_nameplate_bars_note)
            Settle()
            Check(not Widget("msufsuite.nameplates." .. key), "the Bars scope still shows the native texture picker")
        end
        -- The search hit lands on the picker's row in the Nameplates editor (its part's Look group);
        -- the Bars scope of a core without the hook keeps a note with the way there.
        local found, row
        local section = P.NameplateSearchTarget(P.catalog.nameplates.rules[key])
        local part = P.NameplatesRegistry.PartOf(key)
        for _, candidate in ipairs(P.SearchRows()) do
            if candidate.settingKey == "msufsuite.nameplates." .. key then
                row = candidate
                found = candidate.pageKey == "suite_nameplates" and candidate.sectionId == section
                    and section == "suite_nameplates_" .. part.key .. "_look"
            end
        end
        Check(found, "the texture search target does not open the Nameplates editor's picker")
        Select("home")
        local hit, opened, focused = api.OpenSearchTarget(row.pageKey, row.label, nil, nil, nil, row)
        Settle()
        local _, shownPart, tab = P.NameplatesNav.Current()
        Check(hit and opened and focused and M.activeKey == "suite_nameplates" and shownPart == part.key and tab == "all",
            "the texture search hit did not select its part in the Nameplates editor")
        Select("home")
        Check(NS.HostBridge.OpenExactMenuSetting(M, former.page, former.section, "msufsuite.nameplates." .. key),
            "the Nameplates link did not focus the texture picker")
        Settle()
        Check(M.activeKey == (spec and spec.page or "suite_nameplates"), "the Nameplates link opened the wrong menu")
        if spec then
            local meta = P.Meta("opt_bars", "nameplates", "action.editInNameplates", "action", "suite_nameplate_bars_note")
            local button = assert(M.RuntimeControlCatalog.Get(meta.controlId), "the Bars scope has no Edit in Nameplates button")
            Check(button.widget:IsVisible(), "the Nameplates link did not show the note and its button")
        end
    end
end
CheckNameplateBarTextures()
CheckCastbarArtwork()

-- An editor page (Menu/EditorShell.lua) shows a module's switch in the inspector header of the part
-- it belongs to (that copy stays out of the search; the hit is its row in All settings, if any).
local function EditorSwitchShown(id, page)
    for modId, mod in pairs(P.EditorRegistry.Modules()) do
        local ui = mod.page == page and mod.registry and mod.nav and mod.nav.ui
        local inspector = ui and ui.inspector
        if modId == id and ui and ui.enableSwitch and ui.enableSwitch:IsVisible() then return true end
        local settingKey = modId == id and "enabled" or id .. ":enabled"
        local part = inspector and mod.registry.PartOf(settingKey)
        if part and inspector:IsVisible() and inspector.part == (part.checklistParent or part) then
            if part.checklistParent then
                local all = mod.allSettings.Current(ui)
                local row = all and all.rowByKey[settingKey]
                if row and row.spec.checklist == part and row.frame:IsVisible() then return true end
            end
            local pinned = ui.elementPanel and ui.elementPanel.globalRow
            if pinned and ui.elementPanel.model.GLOBAL and ui.elementPanel.model.GLOBAL.key == part.key and pinned.switch and pinned.switch:IsVisible() then
                for _, key in ipairs(mod.rows.Presence(part, inspector.kind)) do
                    if key == settingKey then return true end
                end
            end
            for _, row in ipairs(ui.elementPanel and ui.elementPanel.rows or {}) do
                if row.def.key == part.key and row.switch and row.switch:IsVisible()
                    and ui.elementPanel.model.Presence(ui, row.def) == settingKey then return true end
            end
        end
    end
    return false
end

-- Existing destinations own all relocated settings, links and resets together.
local function CheckQoLOwners()
    Check(P.QoLOwners ~= nil, "the remaining QoL ownership map is missing")
    local expected = {
        inventoryProtection = "suite_bags", lootVendorRules = "suite_bags", guildChatPrivacy = "suite_chat",
        mapLandingShortcuts = "suite_minimap", autoUprank = "suite_actionbars",
        xpBar = "suite_hud", skyriding = "suite_hud", flightTimer = "suite_hud", lootToastFilter = "suite_hud",
        -- The tooltip helpers moved from MSUF's Misc page to the Suite's Tooltips page (owner, 2026-11-21).
        tooltipClassColors = "suite_tooltips", tooltipSpellCopy = "suite_tooltips", itemCounts = "suite_tooltips",
        tooltipIDs = "suite_tooltips", tooltipVisibility = "suite_tooltips", tooltipDetails = "suite_tooltips",
        tooltipMPlusScore = "suite_tooltips",
    }
    local legacyCategory = { pageKey = "suite_qualityOfLife", sectionId = "suite_qualityOfLife_category_tooltips" }
    local called, opened, focused = M.SearchBridge.OpenSearchTarget("suite_qualityOfLife", "", nil, nil, {}, legacyCategory)
    Check(called and opened and focused and M.activeKey == "suite_tooltips", "old tooltip category opened an empty QoL group")
    Check(legacyCategory.pageKey == "suite_qualityOfLife", "old category record mutated")
    local rows, available = {}, {}
    for _, row in ipairs(P.SearchRows()) do
        if expected[row.suiteModuleId] then
            Check(row.pageKey == expected[row.suiteModuleId], "cold search retained QoL: " .. row.suiteModuleId)
            if row.settingKey then rows[row.settingKey] = row end
        end
    end
    Select("suite_qualityOfLife")
    local ui = M.cache.suite_qualityOfLife.qualityOfLifeView
    for id in pairs(ui.categories) do ui:SelectCategory(id) end
    for _, row in pairs(ui.rows) do Check(not expected[row.group.id], "QoL still draws " .. row.group.id) end
    for _, id in ipairs({ "qol", "loot", "quests", "lootContainers", "socketGemSuggestions", "chatProfileLinks", "dailyComfort" }) do
        Check(not P.QoLOwners.PageFor(id), "convenience helper moved by name instead of function: " .. id)
    end
    for id, page in pairs(expected) do
        Check(P.QoLOwners.PageFor(id) == page, "incorrect owner: " .. id)
        local key, feature = "msufsuite." .. id .. ".enabled", P.QoLView.FindFeature(id)
        local section = P.QoLView.FeatureSectionId(feature)
        if P.Available(id) then
            available[#available + 1] = id
            Check(rows[key], "missing cold switch: " .. id)
            Select("home")
            Check(S.Open(id), "module shortcut failed: " .. id)
            Settle()
            -- EditorNav.SelectPart keeps a plate/tooltip kind the part (or its group) is not on.
            Gap(M.activeKey == page and (Widget(key) and Widget(key):IsVisible() or EditorSwitchShown(id, page)),
                "hidden or misplaced switch: " .. id)
            if page == "suite_hud" then
                -- The HUD page is one editor tab per display (Pages/HUD/HUDPage.lua).
                local hud = P.HUDMenu and P.HUDMenu.ui
                Check(hud and hud.selected == id, "HUD search did not select the display's tab: " .. id)
            end
            local control = P.Meta("suite_qualityOfLife", id, "enabled", "setting", section).controlId
            for _, target in ipairs({
                { pageKey = "suite_qualityOfLife", settingKey = key },
                { pageKey = "suite_qualityOfLife", sectionId = section },
                { pageKey = "suite_qualityOfLife", controlId = control },
                { pageKey = "suite_qualityOfLife", controlId =
                    P.Meta("suite_qualityOfLife", id, "action.reset.enabled", "action", section).controlId },
            }) do
                local value = S.Config(id).enabled
                Select("home")
                local called, opened, focused = M.SearchBridge.OpenSearchTarget("suite_qualityOfLife", "", nil, nil, {}, target)
                Settle()
                Check(called and opened and M.activeKey == page, "legacy link failed: " .. id)
                -- A presence switch with no row (noControl, a later group, a hosted switch) is not focused.
                Gap(focused, "legacy link not focused: " .. id .. " " .. tostring(target.settingKey or target.sectionId or target.controlId))
                Check(target.pageKey == "suite_qualityOfLife" and S.Config(id).enabled == value, "legacy link mutated state: " .. id)
            end
            for _, rule in ipairs(P.catalog[id].controls) do
                local detail = rows["msufsuite." .. id .. "." .. rule.key]
                if detail then
                    local called, opened, focused = M.SearchBridge.OpenSearchTarget(page, "", nil, nil, {}, detail)
                    Settle()
                    Check(called and opened, "exact detail failed: " .. id .. "." .. rule.key)
                    local mod = P.EditorRegistry.Modules()[id]
                    if page == "suite_hud" and not rule.color and P.EditorHomes.Of(mod).Index().tileKeys[rule.key] then
                        local panel = mod.allSettings.Current(mod.nav.ui)
                        local row = panel and panel.rowByKey[rule.key]
                        Check(focused and P.HUDMenu.ui.selected == id and row and row.spec.editor == "homeTiles"
                            and row.frame:IsVisible(), "search missed the visible tile setting: " .. id .. "." .. rule.key)
                    end
                    Gap(focused, "exact detail not focused: " .. id .. "." .. rule.key)
                end
            end
        else
            Check(not rows[key], "unavailable client feature was indexed: " .. id)
        end
    end
    -- Mutate one ordinary detail per available module, preserving all switches.
    local samples = {}
    for _, id in ipairs(available) do
        for _, rule in ipairs(P.catalog[id].controls) do
            if not rule.hidden and rule.key ~= "enabled" and not rule.color and type(rule.default) == "boolean" then
                samples[id] = { key = rule.key, default = rule.default, value = not rule.default }
                S.Config(id)[rule.key] = not rule.default
                break
            end
        end
    end
    Check(M.ResetPageToDefaults("suite_qualityOfLife"), "QoL reset failed")
    for id, sample in pairs(samples) do Check(S.Config(id)[sample.key] == sample.value, "QoL reset crossed owner: " .. id) end
    local checked = {}
    for id, page in pairs(expected) do
        -- The HUD page resets per tab (Pages/HUD/HUDPage.lua, the toolbar's Reset): the shown display only.
        local perTab = page == "suite_hud"
        local unit = perTab and page .. ":" .. id or page
        if samples[id] and not checked[unit] then
            checked[unit] = true
            Select(page)
            if perTab then Check(P.HUDMenu.Choose(P.HUDMenu.ui, id), "the HUD has no tab for " .. id) end
            Check(M.ResetPageToDefaults(page), "destination reset failed: " .. unit)
            for module, sample in pairs(samples) do
                local value = sample.value
                if module == id or not perTab and expected[module] == page then value = sample.default end
                Check(S.Config(module)[sample.key] == value, "wrong reset ownership: " .. unit .. " / " .. module)
            end
            Check(M.Undo(), "destination reset has no Undo: " .. unit)
            for module, sample in pairs(samples) do Check(S.Config(module)[sample.key] == sample.value, "Undo lost " .. module) end
        end
    end
    local version, miscVersion = M.pages.suite_tooltips.version, M.pages.opt_misc.version
    P.QoLOwners.Register()
    Check(M.pages.suite_tooltips.version == version and M.pages.opt_misc.version == miscVersion
        and P.QoLOwners.PageFor("tooltipIDs") == "suite_tooltips", "repeated tooltip registration changed the pages")
    env.UnitAffectingCombat = function() return true end
    Check(not M.ResetPageToDefaults("suite_tooltips"), "tooltip reset allowed combat")
    Check(not S.Open("xpBar"), "relocated shortcut allowed combat")
    env.UnitAffectingCombat = combat
end
CheckQoLOwners()
assert(#gaps == 0, "editor framework gaps: " .. table.concat(gaps, "; "))

print("suite_gameplay_extension_contract: " .. flavor .. " " .. checks .. " checks")
