local _, Suite = ...
local P, IO = Suite.SuiteProfiles, Suite.ProfileIO
local Bridge = {}
Suite.ProfileWorkbenchBridge = Bridge
-- Part switches remember inherited values in this profile's history, outside its saved settings.
Bridge.partSwitches = setmetatable({}, { __mode = "k" })
-- Returns ok, id or reason, undo. undo() is for a change that is taken back: this point goes and the older ones it
-- displaced return. An MSUF without it keeps the point.
local function KeepPoint() end
function Bridge.Checkpoint(label)
    local workbench = Suite.HostBridge.ProfileWorkbench()
    if not workbench then return true, nil, KeepPoint end
    local ok, id, undo = workbench.Checkpoint(label, true, true)
    return ok, id, undo or KeepPoint
end

function Bridge.Register(provider)
    local workbench = Suite.HostBridge.ProfileWorkbench()
    if not workbench then return false end
    return workbench.RegisterProvider("suiteSkin", provider)
end

function Bridge.HistoryOwned()
    local workbench = Suite.HostBridge.ProfileWorkbench()
    return workbench and workbench.HistoryOwnsRoots and workbench.HistoryOwnsRoots("suiteSkin") == true
end

-- One canonical payload; old Options points keep their explicit profile names.
local function Canonical(snapshot)
    if type(snapshot) ~= "table" then return nil end
    if snapshot.root == nil then return Suite.CopyValue(snapshot) end
    local root = snapshot.root
    local name = type(root) == "table" and root.activeProfile
    local profiles = type(root) == "table" and root.profiles
    local profile = type(profiles) == "table" and profiles[name]
    if type(profile) ~= "table" then return nil end
    local skinRoot = snapshot.skinRoot
    local skinName = type(skinRoot) == "table" and skinRoot.activeProfile
    local skins = type(skinRoot) == "table" and skinRoot.profiles
    local skin = type(skins) == "table" and skins[skinName]
    return { suite = profile.suite, activeProfile = name, skinEnabled = root.skinEnabled,
        legacyOptions = true, hasSkinEnabled = root.skinEnabled ~= nil, hasLayout = type(profile.layoutState) == "table",
        layout = profile.layoutState, present = skin ~= nil, profile = skin, skinProfileName = skinName,
        skinEpoch = snapshot.skinEpoch, skinSession = snapshot.skinSession,
        nameplateCVars = Suite.CopyValue(profile.nameplateCVars), nameplateShared = Suite.CopyValue(profile.nameplateShared) }
end

-- Deep equality of saved settings (plain trees): one walk, nothing allocated;
-- only a pair of tables recurses.
local function SameValue(left, right)
    if left == right then return true end
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    for key, value in pairs(left) do
        local other = right[key]
        if value ~= other and (type(value) ~= "table" or type(other) ~= "table" or not SameValue(value, other)) then
            return false
        end
    end
    for key in pairs(right) do if left[key] == nil then return false end end
    return true
end

-- The catalog is complete at load. Keep a detached copy of each validated
-- module so an in-place edit invalidates just that module. Schema and legacy
-- settings are always checked. A restore runs the whole PrepareTable again.
local checked = { modules = {}, same = SameValue }
local function OwnsSnapshot(snapshot)
    if type(snapshot) == "table" and snapshot.root ~= nil then snapshot = Canonical(snapshot) end
    if type(snapshot) ~= "table" then return nil end
    local suite = snapshot.suite
    if suite == nil then return false end
    local why = IO.TableRefusal({ suite = suite }, nil, checked)
    if why then return nil, why end
    return true
end
local function MergeRoots(snapshot, roots)
    snapshot = Canonical(snapshot)
    if not snapshot or not snapshot.suite then return false end
    local modules = snapshot.suite.modules
    for id, config in pairs(roots.suiteModules or {}) do
        local target = modules[id]
        if target then
            local rules = Suite.SuiteCatalog[id].rules
            for key, rule in pairs(rules) do
                if not rule.automation and id ~= "nameplates" and not Suite.SuiteCatalog[id].automation then
                    target[key] = Suite.CopyValue(config[key])
                end
            end
        end
    end
    if not OwnsSnapshot(snapshot) then return false end
    return snapshot
end

-- The skin store's history epoch (MSUF_Suite_Skin DatabaseProfiles.lua): it
-- moves when a skin profile is switched, deleted or imported, and counts from
-- 0 again in every load. The second result stamps this load.
local session
local function SkinEpoch(skin)
    session = session or GetTime()
    return skin.Database.GetHistoryEpoch(), session
end

-- The skin store's profile `name`, read in place, and whether it is the active one.
local function StoredSkinProfile(db, name)
    local root = db.GetRoot and db.GetRoot()
    if not root or not root.profiles then return nil end
    return root.profiles[name], root.activeProfile == name
end

-- Ordinary restore points include deliberate automation choices too. The
-- variant provider keeps its narrower rules and does not restore these twice.
-- Without its store (the Suite profiles failed to load, Startup.lua) the Suite
-- holds nothing here: MSUF's own restore points, resets and imports go ahead.
local function CaptureWorkbenchSkin(view, profileLayout, historyOnly)
    if not Suite.RootDB then return { present = false } end
    Suite.ProfileVariants.Register()
    local settings, reason = Suite.ProfileVariants.BaseSettings(Suite.Database.GetActiveProfileName(), view)
    if not settings then return false, reason end
    local shared, exact = IO.CaptureNameplateShared()
    local result = { suite = settings, activeProfile = Suite.Database.GetActiveProfileName(),
        skinEnabled = Suite.RootDB.skinEnabled, layout = {}, nameplateCVars = IO.NameplateSnapshot(Suite.DB.nameplateCVars),
        nameplateShared = shared }
    result.partSwitches = Suite.CopyValue(Bridge.partSwitches[Suite.DB])
    result.hasNameplateSharedSnapshot = true
    result.nameplateSharedExact = exact
    result.nameplateSharedStored = Suite.CopyValue(Suite.DB.nameplateShared)
    result.nameplateSharedPending = Suite.DB.nameplateSharedPending
    local states = Suite.DB.suite.moduleState
    for id, keys in pairs(Suite.Database.PROFILE_LAYOUT_STATE) do
        local source = states and states[id]
        if source then
            local target = {}
            result.layout[id] = target
            for _, key in ipairs(keys) do target[key] = Suite.CopyValue(source[key]) end
        end
    end
    -- Checkpoints and reviewed imports need to restore even an unset order.
    -- Older points omit the field and leave the player's shortcuts alone.
    if profileLayout then
        local map = states and states.minimap
        local layout = result.layout.minimap or {}
        layout.quickOrder = type(map) == "table" and Suite.Database.QuickOrder(map.quickOrder) or false
        result.layout.minimap = layout
    end
    -- The player's edited marks (Options Menu/Bridge.lua MarkEdited) ride with the settings: Undo takes a mark back.
    result.edited = {}
    for id, state in pairs(states or {}) do
        if type(state) == "table" and type(state.edited) == "table" then result.edited[id] = Suite.CopyValue(state.edited) end
    end
    local np = states and states.nameplates
    if type(np) == "table" and type(np.beforeClassic) == "table" then
        result.beforeClassic = Suite.CopyValue(np.beforeClassic)
    end
    local skin, skinError = P.WorkbenchSkinEngine()
    -- Unrelated edits remain undoable while an enabled skin cannot start.
    -- A full checkpoint, or restoring a step that actually owns skin data,
    -- still needs the engine and its rollback snapshot.
    if skinError and not historyOnly then return false, skinError end
    if not skin then result.present = false return result end
    local db = skin.Database
    local name = db.GetHistoryProfile and db.GetHistoryProfile() or db.GetActiveProfileName()
    local profile, active = StoredSkinProfile(db, name)
    if view and active and profile and db.TrackHistoryProfile then db.TrackHistoryProfile(profile) end
    if profile then profile = Suite.CopyValue(profile) else profile, reason = P.WorkbenchSkinSnapshot(skin) end
    if not profile then return false, reason end
    result.present, result.profile, result.skinProfileName = true, profile, name
    result.skinEpoch, result.skinSession = SkinEpoch(skin)
    return result
end

-- Public callers, stored checkpoints and older hosts always get their own copy.
function P.CaptureWorkbenchSkin() return CaptureWorkbenchSkin(false, false, true) end

-- Core calls this only for the cursor retained after a rejected selection.
-- Never roll the store epoch back: old pickers and detached points stay stale.
local function RenewHistory(snapshot)
    if not snapshot.present or snapshot.skinSession ~= session then return end
    local skin = P.ImportOperations.PeekSkin()
    local db = skin and skin.Database
    if not db or not db.CanRenewHistoryProfile or snapshot.skinProfileName ~= snapshot.activeProfile
        or snapshot.activeProfile ~= Suite.Database.GetActiveProfileName() then return end
    local profile, active = StoredSkinProfile(db, snapshot.skinProfileName)
    if active and db.CanRenewHistoryProfile(profile, snapshot.skinEpoch) and SameValue(profile, snapshot.profile) then
        snapshot.skinEpoch = db.GetHistoryEpoch()
        db.TrackHistoryProfile(profile)
    end
end

-- MSUF passes a reason from its history and its guided tour. As in the
-- Suite's own history provider (MSUF_Suite_Options/Menu/Bridge.lua), a skin
-- store changed since keeps its profiles; the epoch tells that only within
-- the load that took the snapshot (the tour's snapshot outlives it). A
-- restore point restores its skin profile: MSUF offers it only in its own
-- profile. Without the skin engine its part waits in the point.
local function RestoreSkin(snapshot, historyReason)
    local skin, skinError = P.WorkbenchSkinEngine()
    if skinError then return false, skinError end
    if not skin then return true end
    local epoch, current = SkinEpoch(skin)
    if historyReason ~= nil and snapshot.skinSession == current and snapshot.skinEpoch ~= epoch then return true end
    local name = snapshot.skinProfileName or Suite.HostBridge.ActiveFrameProfileName() or skin.Database.GetActiveProfileName()
    -- Activating the active profile with its own data again changes nothing but re-skins every window.
    local stored, active = StoredSkinProfile(skin.Database, name)
    if stored and active and SameValue(stored, snapshot.profile) then return true end
    local ok, reason = skin.Database.SetProfile(name, Suite.CopyValue(snapshot.profile))
    if not ok then return false, reason end
    if not skin.Database.SetActiveProfile(name) then return false, "Skin profile unavailable" end
    if historyReason and skin.Database.TrackHistoryProfile then skin.Database.TrackHistoryProfile(skin.DB) end
    return true
end

local function RestoreSuite(snapshot, name, profile, profileLayout)
    local db = Suite.Database
    local previous = db.GetActiveProfileName()
    local lifted = Suite.ProfileVariants.LiftOverlay(previous)
    Suite.RootDB.activeProfile = name
    db.StoreProfile(name, profile)
    Suite.DB = profile
    Bridge.partSwitches[profile] = snapshot.partSwitches
    db.CompactInactive(previous)
    Suite.DB.suite = Suite.DB.suite or {}
    for _, key in ipairs(Suite.Database.PROFILE_SETTINGS) do
        Suite.DB.suite[key] = Suite.CopyValue(snapshot.suite[key])
    end
    if not snapshot.legacyOptions or snapshot.hasLayout then
        Suite.DB.suite.moduleState = Suite.DB.suite.moduleState or {}
        for id, keys in pairs(Suite.Database.PROFILE_LAYOUT_STATE) do
            local target = Suite.DB.suite.moduleState[id] or {}
            Suite.DB.suite.moduleState[id] = target
            local source = snapshot.layout and snapshot.layout[id] or {}
            for _, key in ipairs(keys) do target[key] = Suite.CopyValue(source[key]) end
            if profileLayout and id == "minimap" and not Suite.IsSecret(source.quickOrder) and source.quickOrder ~= nil then
                target.quickOrder = db.QuickOrder(source.quickOrder)
            end
        end
    end
    -- A point taken before the marks rode along leaves them as they are.
    if type(snapshot.edited) == "table" then
        local states = Suite.DB.suite.moduleState or {}
        Suite.DB.suite.moduleState = states
        for _, state in pairs(states) do if type(state) == "table" then state.edited = nil end end
        for id, marks in pairs(snapshot.edited) do
            states[id] = type(states[id]) == "table" and states[id] or {}
            states[id].edited = Suite.CopyValue(marks)
        end
        if type(snapshot.beforeClassic) == "table" then
            states.nameplates = type(states.nameplates) == "table" and states.nameplates or {}
            states.nameplates.beforeClassic = Suite.CopyValue(snapshot.beforeClassic)
        elseif type(states.nameplates) == "table" then
            states.nameplates.beforeClassic = nil
        end
    end
    if not snapshot.legacyOptions or snapshot.hasSkinEnabled then Suite.RootDB.skinEnabled = snapshot.skinEnabled end
    Suite.Suite.Normalize(Suite.DB)
    if lifted then Suite.ProfileVariants.LayOverlay() end
    -- The running skin follows the stored switch, as in the Suite's history
    -- restore; the profile listeners then apply both in one pass.
    local savedSkin = Suite.RootDB.skinEnabled
    local skinEnabled = savedSkin ~= false
    if Suite.Skin.enabled ~= skinEnabled then
        Suite.Skin.SetEnabled(skinEnabled, true)
        -- SetEnabled persists its boolean. An older profile can store the enabled default implicitly.
        Suite.RootDB.skinEnabled = savedSkin
    end
    Suite.OnProfileChanged(name)
end

-- Visibility switches change Blizzard's preference directly. Ordinary menu
-- history restores those two choices while preserving later native edits to
-- every other nameplate setting.
local FRIENDLY_VISIBILITY = { "nameplateShowFriendlyPlayers", "nameplateShowFriendlyNpcs" }
local function RestoreFriendlyVisibility(snapshot)
    local saved = snapshot.nameplateCVars
    if not saved then return true end
    local values = {}
    for _, key in ipairs(FRIENDLY_VISIBILITY) do values[key] = saved[key] end
    if not next(values) then return true end
    return IO.ApplyNameplateCVars(values)
end

local function ApplyWorkbenchSnapshot(snapshot, historyReason, source)
    local name, profile
    if snapshot.suite then
        local db = Suite.Database
        name = snapshot.activeProfile or db.GetActiveProfileName()
        profile = db.GetProfile(name)
        if not profile and db.HasProfile(name) then return false, "Missing suite profile" end
        profile = profile or { suite = {} }
    end
    if snapshot.present then
        local ok, reason = RestoreSkin(snapshot, historyReason)
        if not ok then return false, reason end
    end
    if snapshot.suite then
        local profileLayout = historyReason == nil or source == "profile-workbench"
        RestoreSuite(snapshot, name, profile, profileLayout)
        if profileLayout then
            local ok, reason = IO.ApplyNameplateCVars(snapshot.nameplateCVars)
            if not ok then return false, reason end
            ok, reason = IO.ApplyNameplateShared(snapshot.nameplateSharedExact or snapshot.nameplateShared)
            if not ok then return false, reason end
            if snapshot.hasNameplateSharedSnapshot or snapshot.nameplateSharedExact then
                Suite.DB.nameplateShared = Suite.CopyValue(snapshot.nameplateSharedStored)
                Suite.DB.nameplateSharedPending = snapshot.nameplateSharedPending
            end
            IO.RememberNameplateCVars(nil, snapshot.nameplateCVars)
        else
            local ok, reason = RestoreFriendlyVisibility(snapshot)
            if not ok then return false, reason end
        end
    end
    return true
end

-- An import's action bars (ProfileClients.Offer) travel in its prepared
-- snapshot as one encoded value: the workbench reviews every value of a
-- snapshot as its own change, and the offer is one choice (unticked, the
-- import offers nothing). Restore points never hold one.
local OFFER = "importedActionBars"
local function PackOffer(snapshot, setup)
    local encode = IO.StorageCodec()
    snapshot[OFFER] = setup and encode and encode({ v = 1, setup = setup }) or nil
end

local function UnpackOffer(snapshot)
    local text = snapshot[OFFER]
    local _, decode = IO.StorageCodec()
    if type(text) ~= "string" or text:sub(1, 6) ~= "MSUF3:" or not decode then return nil end
    local value = decode(text)
    return type(value) == "table" and value.v == 1 and value.setup or nil
end

-- The workbench commits an import after its restore here and restores the
-- point before it (another call here) when that commit fails: the import's
-- action bars are offered one frame later, unless a restore came first.
local offerWaiting
local function OfferAfterCommit(setup)
    local token = {}
    offerWaiting = token
    C_Timer.After(0, function()
        if offerWaiting ~= token then return end
        offerWaiting = nil
        Suite.Dispatch(Suite.ProfileClients.Offer, setup)
    end)
end

function P.RestoreWorkbenchSkin(snapshot, historyReason, source)
    -- MSUF 7's workbench passes its copy's second result here; only text is a history reason.
    if historyReason == true then historyReason = nil end
    offerWaiting = nil
    -- Without its store the Suite captured nothing, the skin included: a
    -- point's parts wait in it, and a skin write here could not be undone.
    if not Suite.RootDB then
        return historyReason == nil or type(snapshot) == "table" and snapshot.suite == nil and snapshot.root == nil
    end
    if Suite.InCombat() then return false, "Finish combat before restoring settings" end
    snapshot = Canonical(snapshot)
    if not snapshot then return false, "Invalid skin restore point" end
    local db = Suite.Database
    if snapshot.activeProfile ~= nil and not db.IsProfileName(snapshot.activeProfile) then return false, "Missing suite profile" end
    if historyReason == nil and snapshot.suite and not snapshot.legacyOptions then
        if snapshot.skinProfileName ~= nil and not db.IsProfileName(snapshot.skinProfileName) then return false, "Invalid skin restore point" end
        -- Core owns the point after a rename or a new-profile import. Retarget
        -- only the detached snapshot and only when the stores agree. Rollback
        -- can restore the active profiles but cannot repair an inactive one.
        local current = db.GetActiveProfileName()
        if snapshot.activeProfile and snapshot.activeProfile ~= current then
            if current ~= Suite.HostBridge.ActiveFrameProfileName() or not db.HasProfile(current) then
                return false, "Choose a profile that exists in both parts of the suite"
            end
            snapshot.activeProfile, snapshot.skinProfileName = current, current
        end
        if snapshot.present then
            local skin, skinError = P.WorkbenchSkinEngine()
            if skinError then return false, skinError end
            if skin and snapshot.skinProfileName and snapshot.skinProfileName ~= skin.Database.GetActiveProfileName() then
                return false, "Skin profile unavailable"
            end
        end
    end
    if snapshot.suite then
        local clean, why = IO.PrepareTable(snapshot, false)
        if not clean then return false, why end
        local parked, clients = snapshot.suite.clientVariants, Suite.ProfileClients
        if Suite.IsSecret(parked) or parked ~= nil and not Suite.ProfileStorage.ReadClientVariants(parked, clients.Other(clients.Current())) then
            return false, "Invalid settings of the other WoW version"
        end
        clean.suite.clientVariants = parked
        clean.suite.resetPreset = Suite.Presets.ResetSelection(snapshot.suite.resetPreset)
        if snapshot.suite.keptLooks then
            clean.suite.keptLooks = Suite.SuiteLooks.KeptStyles(clean.suite, snapshot.suite.keptLooks)
        end
        snapshot.suite, snapshot.nameplateCVars = clean.suite, clean.nameplateCVars
        snapshot.nameplateShared = clean.nameplateShared
    end
    if snapshot.nameplateSharedExact then
        local clean, why = Suite.NameplateHostSettings.Normalize(snapshot.nameplateSharedExact)
        if not clean then return false, why end
        snapshot.nameplateSharedExact = clean
    end
    local previous, previousWhy = CaptureWorkbenchSkin(false, true, not snapshot.present)
    if not previous then return false, previousWhy end
    IO.lastNameplateReport = nil
    local ran, ok, reason = Suite.Dispatch(Suite.Finish, ApplyWorkbenchSnapshot, snapshot, historyReason, source)
    if ran and ok then
        if historyReason == nil then
            IO.ReportNameplateImport()
            -- Only a prepared import carries an offer (PrepareWorkbenchImport): this
            -- client's action bars, applied once the player agrees. A history step never offers.
            local setup = UnpackOffer(snapshot)
            if setup then OfferAfterCommit(setup) end
        end
        return true
    end
    local report = IO.lastNameplateReport
    local restored, restoreOK = Suite.Dispatch(Suite.Finish, ApplyWorkbenchSnapshot, previous, nil, "profile-workbench")
    IO.lastNameplateReport = report
    if not restored or not restoreOK then return false, "Profile import failed; restore the previous profiles manually" end
    return false, reason or "Profile import failed"
end

local function PrepareWorkbenchImport(text, includeBindings)
    local snapshot, snapshotWhy = CaptureWorkbenchSkin(false, true, text:match("^%s*MSUFM") ~= nil)
    if not snapshot then return false, snapshotWhy end
    if not snapshot.suite then return false, "Missing suite profile" end
    snapshot.nameplateSharedExact, snapshot.nameplateSharedStored, snapshot.nameplateSharedPending = nil, nil, nil
    snapshot.hasNameplateSharedSnapshot, snapshot.partSwitches = nil, nil
    if text:match("^%s*MSUFS") then
        local bundle, reason = P.WorkbenchPrepareBundle(text, includeBindings)
        if not bundle then return false, reason end
        IO.KeepPersonal(bundle.profile, snapshot.suite.modules, bundle.characterBound)
        snapshot.suite, snapshot.nameplateCVars = bundle.profile.suite, bundle.profile.nameplateCVars
        local layout = snapshot.suite.moduleState and snapshot.suite.moduleState.minimap
        if layout then
            layout.quickOrder = layout.quickOrder or false
            snapshot.layout.minimap = layout
            snapshot.suite.moduleState = nil
        end
        snapshot.nameplateShared = bundle.profile.nameplateShared
        snapshot.present, snapshot.profile = bundle.provider.present, bundle.provider.profile
        PackOffer(snapshot, bundle.actionBarOffer)
        return { coreText = bundle.coreText, provider = snapshot }
    end
    if text:match("^%s*MSKIN1:") then
        local skin = P.WorkbenchSkinEngine()
        if not skin then return false, "Skin engine unavailable" end
        local profile, reason = skin.ProfileIO.PrepareProfile(text)
        if not profile then return false, reason end
        snapshot.present, snapshot.profile, snapshot.nameplateCVars = true, profile, nil
        snapshot.nameplateShared = nil
        return { provider = snapshot }
    end
    local id, settings, reason, companion, nameplateCVars, nameplateShared, _, offer = IO.PrepareModuleProfile(text, true, includeBindings)
    if not id then return false, reason end
    PackOffer(snapshot, offer)
    -- Use the same selected settings as the direct module import.
    IO.MergeModuleSettings(snapshot.suite, id, settings, companion)
    snapshot.nameplateCVars, snapshot.nameplateShared = nameplateCVars, nameplateShared
    return { provider = snapshot }
end

-- Registered at load: MSUF never unregisters a provider, and a restore point
-- holding Suite settings needs it to restore. Accepts exactly what
-- PrepareWorkbenchImport reads (a full Suite profile only inside a bundle).
Bridge.Register({
    OwnsRoots = { suiteModules = true },
    -- MSUF keeps these settings itself: it takes a reviewed change of them into its own profile too.
    NameplateSettings = "nameplateShared",
    OwnsSnapshot = OwnsSnapshot,
    MergeRoots = MergeRoots,
    HistoryAliases = { "MSUF_Suite" },
    AcceptsImport = function(text)
        return type(text) == "string" and (text:match("^%s*MSUFS") or text:match("^%s*" .. IO.modulePrefix)
            or text:match("^%s*MSKIN1:")) ~= nil
    end,
    PrepareImport = PrepareWorkbenchImport,
    ValidateReview = function(snapshot, before)
        return Suite.NameplateProfiles.ValidateReview(snapshot.suite.modules.nameplates, before.suite.modules.nameplates)
    end,
    CaptureCheckpoint = function() return CaptureWorkbenchSkin(false, true) end,
    Capture = function() return CaptureWorkbenchSkin(false, true, true) end,
    CaptureHistoryView = function() return CaptureWorkbenchSkin(true, true, true) end,
    RenewHistory = RenewHistory,
    Restore = P.RestoreWorkbenchSkin,
    MigrateVariants = function(snapshot, variants)
        if Suite.RootDB and snapshot.suite and snapshot.suite.revision ~= Suite.DB.suite.revision then
            local clients, staged, suite = Suite.ProfileClients, { profileVariants = variants }, snapshot.suite
            clients.MigrateXPVariants(staged, suite.revision, Suite.DB.suite.revision)
            local rules = Suite.OldTooltipRules(suite.revision, suite.modules and suite.modules.tooltipVisibility)
            if rules then clients.MigrateTooltipVariants(staged, rules) end
        end
        return true
    end,
    Inspect = function() return Suite.Suite.CDMInspectionRows() end,
})
