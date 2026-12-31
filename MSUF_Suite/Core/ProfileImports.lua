local _, Suite = ...
local Profiles, IO, DB = Suite.SuiteProfiles, Suite.ProfileIO, Suite.Database
local Host = Suite.HostBridge
local Operations = Profiles.ImportOperations
local SkinEngine, SkinSnapshot = Profiles.WorkbenchSkinEngine, Profiles.WorkbenchSkinSnapshot
local SKINLESS = 'This text has a skin. Turn on the addon "MSUF Suite - Skinning" to use it.'

local function BundleModules(text, includeBindings, replacing)
    if type(text) ~= "string" or #text > Profiles.maxBytes then return nil, "Invalid suite profile" end
    text = IO.Trim(text):gsub("\r\n", "\n")
    local version, frames, modules, skinText = text:match("^MSUFS(3):([^\n]+)\n([^\n]+)\n([^\n]+)$")
    if not version then version, frames, modules = text:match("^MSUFS([12]):([^\n]+)\n([^\n]+)$") end
    if not frames or not frames:match("^MSUF[234]:") then return nil, "Invalid suite profile" end
    local decode = version == "1" and IO.PrepareLegacyProfile or IO.PrepareProfile
    local profile, why, marked, carried = decode(modules)
    if not profile then return nil, why end
    -- Retail and WoW Forever keep their own cooldown manager (also what MSUF
    -- profile variants set of it) and action bars (ProfileClients.lua);
    -- offer: this client's action bars from the string.
    local offer, routeWhy, routed = Suite.ProfileClients.RouteProfile(profile,
        carried or Suite.ProfileClients.Carried(nil), frames, includeBindings, replacing)
    if offer == nil then return nil, routeWhy end
    return { version = version, profile = profile, coreText = routed or frames, characterBound = marked,
        skinText = version == "3" and skinText or modules, actionBarOffer = offer or nil }
end

-- A string's action bars for this client are offered once its import
-- succeeded; only the player's answer applies them (ProfileClients.Offer).
-- The offer never fails the import.
local function OfferAfter(offer, ok, ...)
    if ok and offer then Suite.Dispatch(Suite.ProfileClients.Offer, offer) end
    return ok, ...
end

-- An enabled skin engine that is not loaded yet reads the skin of a text with the import: loading it would already save
-- something, so reading a text before that has nothing to check.
local function ReadsSkinLater(skin) return not skin and Suite.Client.AddOnEnabled("MSUF_Suite_Skin") end

local function BundleSkin(bundle, skin, skinError)
    if skinError then return false, skinError end
    local profile, reason
    if bundle.version == "3" or (bundle.version == "1" and skin) then
        if not skin then return false, SKINLESS end
        profile, reason = skin.ProfileIO.PrepareProfile(bundle.skinText)
    else
        profile, reason = SkinSnapshot(skin)
    end
    if skin and not profile then return false, reason end
    return true, profile
end

local function PrepareBundle(text, includeBindings, replacing)
    local bundle, reason = BundleModules(text, includeBindings, replacing)
    if not bundle then return false, reason end
    local skin, skinError = SkinEngine()
    local ok, skinProfile = BundleSkin(bundle, skin, skinError)
    if not ok then return false, skinProfile end
    bundle.modules = bundle.profile.suite.modules
    bundle.provider = { present = skin ~= nil, profile = skinProfile }
    return bundle
end
function Profiles.WorkbenchPrepareBundle(text, includeBindings)
    return PrepareBundle(text, includeBindings, true)
end

function Profiles.Import(name, text, includeBindings)
    local clean, reason = Operations.NewName(name)
    if not clean then return false, reason end
    local bundle, why = PrepareBundle(text, includeBindings)
    if not bundle then return false, why end
    return OfferAfter(bundle.actionBarOffer,
        Operations.Create(clean, bundle.coreText, bundle.profile, bundle.provider.profile))
end

local function IsSkin(text)
    return type(text) == "string" and text:match("^%s*MSKIN1:") ~= nil
end

local function ApplySkin(skin, profile)
    local database = skin.Database
    local previousName = database.GetActiveProfileName()
    local name = Host.ActiveFrameProfileName() or previousName
    local checkpoint, why, undoPoint = Suite.ProfileWorkbenchBridge.Checkpoint("Before importing skin settings")
    if not checkpoint then return false, why end
    local before = Suite.CopyValue(database.GetProfile(name))
    local ran, ok, reason = Suite.Dispatch(Suite.Finish, database.SetProfile, name, profile)
    if ran and ok then ran, ok, reason = Suite.Dispatch(Suite.Finish, database.SetActiveProfile, name) end
    if ran and ok then return true, reason end

    local restored = true
    if before then
        local wrote, accepted = Suite.Dispatch(Suite.Finish, database.SetProfile, name, before)
        restored = wrote and accepted
    end
    local switched, accepted = Suite.Dispatch(Suite.Finish, database.SetActiveProfile, previousName)
    restored = restored and switched and accepted
    if not before and database.GetProfile(name) then
        local removed, accepted = Suite.Dispatch(Suite.Finish, database.DeleteProfile, name)
        restored = restored and removed and accepted
    end
    if not restored then return false, "Profile import failed; restore the previous profiles manually" end
    undoPoint()
    return false, reason or "Profile import failed"
end

-- The running module keeps its config on import. Supply the active talent group's initial data in the same write.
local function ImportTalentGroup(settings)
    local playerSpec = Suite.Suite.CooldownManagerSpec
    if not (Suite.Client.isForever and settings.listsData and playerSpec) then return end
    local spec = playerSpec()
    if Suite.CDM.SpecGroup(spec) ~= 2 then return end
    local lists, spells = Suite.CDM.Codec.SeedTalentGroup(settings.listsData, settings.spellsData, spec)
    if lists and spells then settings.listsData, settings.spellsData = lists, spells end
end

local function CommitModule(change)
    IO.lastNameplateReport = nil
    if change.id == "cooldownManager" then ImportTalentGroup(change.settings) end
    if change.id == "nameplates" then Suite.NameplateProfiles.ResolveClassStyle(change.settings, change.before, Suite.DB.suite, true) end
    local ok, reason = Suite.Suite.SetMany(change.id, change.settings)
    if ok and change.companion then
        ok, reason = Suite.Suite.SetMany(change.companion.id, change.companion.settings)
    end
    if ok then ok, reason = IO.ApplyNameplateCVars(change.native) end
    if ok then ok, reason = IO.ApplyNameplateShared(change.shared) end
    if ok and change.native then IO.RememberNameplateCVars(nil, change.native) end
    local restore = change.restore
    if ok and restore then
        Suite.DB.nameplateCVars = Suite.CopyValue(restore.storedNative)
        Suite.DB.nameplateShared = Suite.CopyValue(restore.storedShared)
        Suite.DB.nameplateSharedPending = Suite.CopyValue(restore.pending)
        Suite.SuiteLooks.SetRecord(Suite.DB.suite, "nameplates", restore.look)
        Suite.Suite.Apply("nameplates")
    end
    return ok, reason
end

local function RestoreModule(change)
    local ran, restored = Suite.Dispatch(Suite.Finish, Suite.Suite.SetMany, change.id, change.before)
    local ok = ran and restored
    if change.beforeCompanion then
        ran, restored = Suite.Dispatch(Suite.Finish, Suite.Suite.SetMany, change.companion.id, change.beforeCompanion)
        ok = ok and ran and restored
    end
    if change.native or change.restore then
        ran, restored = Suite.Dispatch(Suite.Finish, IO.ApplyNameplateCVars, change.beforeNative)
        ok = ok and ran and restored
        Suite.DB.nameplateCVars = change.storedNative
    end
    Suite.DB.suite.moduleLooks = change.beforeLooks
    if change.shared or change.restore then
        ran, restored = Suite.Dispatch(Suite.Finish, Host.ApplyNameplateSettings, change.beforeShared)
        ok = ok and ran and restored
        Suite.DB.nameplateShared = change.storedShared
        Suite.DB.nameplateSharedPending = change.pendingShared
        local painted = Suite.Dispatch(Suite.Finish, Suite.Suite.Apply, "nameplates")
        ok = ok and painted
    end
    return ok == true
end

-- SetMany validates the whole batch. Stored runtime metadata and keys kept by a newer
-- profile are outside the import and must not prevent restoring its catalog settings.
function Profiles.CaptureModuleSettings(id)
    local config, settings = Suite.Suite.Config(id), {}
    for key in pairs(Suite.Suite.catalog[id].rules) do
        settings[key] = Suite.CopyValue(config[key])
    end
    return settings
end

local function CaptureAndCommitModule(change)
    local _, sharedSnapshot = IO.CaptureNameplateShared()
    change.before = Profiles.CaptureModuleSettings(change.id)
    local companion = change.companion
    change.beforeCompanion = companion and Profiles.CaptureModuleSettings(companion.id)
    change.beforeLooks = Suite.CopyValue(Suite.DB.suite.moduleLooks)
    change.beforeNative = change.native and IO.CaptureNameplateCVars()
    change.storedNative = Suite.CopyValue(Suite.DB.nameplateCVars)
    change.beforeShared, change.storedShared = sharedSnapshot, Suite.CopyValue(Suite.DB.nameplateShared)
    change.pendingShared = Suite.DB.nameplateSharedPending
    change.captured = true
    return CommitModule(change)
end

local function ApplyModule(id, settings, companion, nameplateCVars, nameplateShared, restore)
    local checkpoint, checkpointWhy, undoPoint = Suite.ProfileWorkbenchBridge.Checkpoint("Before importing Suite settings")
    if not checkpoint then return false, checkpointWhy end
    local name = DB.GetActiveProfileName()
    local allowed, mutationReason = Suite.ProfileVariants.BeforeMutation(name)
    if not allowed then
        undoPoint()
        return false, mutationReason
    end
    local change = { id = id, settings = settings, companion = companion,
        native = nameplateCVars, shared = nameplateShared, restore = restore }
    local ran, ok, reason = Suite.Dispatch(Suite.Finish, CaptureAndCommitModule, change)
    if change.captured and (not ran or not ok) then
        local report = IO.lastNameplateReport
        local rollbackRan, restored = Suite.Dispatch(Suite.Finish, RestoreModule, change)
        IO.lastNameplateReport = report
        if rollbackRan and restored then undoPoint()
        else reason = "Profile import failed; restore the previous profiles manually" end
    end
    Suite.Dispatch(Suite.ProfileVariants.AfterMutation, name)
    if ran and ok then IO.ReportNameplateImport() end
    return ran == true and ok == true, reason or (not ran and "Profile import failed" or nil)
end

function Profiles.RestoreNameplateSetup(snapshot)
    if Suite.InCombat() then return false, "Finish combat before restoring settings" end
    if snapshot.owner ~= Suite.DB or snapshot.profile ~= DB.GetActiveProfileName() then
        return false, "No previous nameplate setup is available"
    end
    return ApplyModule("nameplates", snapshot.settings, nil, snapshot.native, snapshot.shared, snapshot)
end

local function ReadSkin(skin, text, skinError)
    if not skin then return nil, skinError or SKINLESS end
    return skin.ProfileIO.PrepareProfile(text)
end

function Profiles.ImportModule(text, includeBindings)
    if Suite.InCombat() then return false, "Finish combat before importing" end
    if IsSkin(text) then
        local skin, skinError = SkinEngine()
        local profile, reason = ReadSkin(skin, text, skinError)
        if not profile then return false, reason end
        return ApplySkin(skin, profile)
    end
    local id, settings, reason, companion, nameplateCVars, nameplateShared, _, offer = IO.PrepareModuleProfile(text, true, includeBindings)
    if not id then return false, reason end
    return OfferAfter(offer, ApplyModule(id, settings, companion, nameplateCVars, nameplateShared))
end

local function CopySkin(skin, skinError)
    if skinError then return false, skinError end
    if not skin then return true end
    local profile = Suite.CopyValue(skin.Database.GetProfile(skin.Database.GetActiveProfileName()))
    if not profile then return false, "Skin profile unavailable" end
    return true, profile
end

local function MergeModule(profile, id, settings, companion, nameplateCVars, nameplateShared)
    if nameplateCVars then profile.nameplateCVars = nameplateCVars end
    if nameplateShared then profile.nameplateShared = IO.MergeNameplateShared(profile.nameplateShared, nameplateShared) end
    IO.MergeModuleSettings(profile.suite, id, settings, companion)
end

local function ExportFrames()
    local frames = Host.Profiles.Profiles_ExportSelectionToString("all", nil, true)
    if type(frames) ~= "string" then return nil, "Frame profile export failed" end
    return frames
end

function Profiles.ImportModuleIntoNew(name, text, includeBindings)
    local clean, reason = Operations.NewName(name)
    if not clean then return false, reason end
    local id, settings, why, companion, nameplateCVars, nameplateShared, skinProfile, offer
    if IsSkin(text) then
        local skin, skinError = SkinEngine()
        skinProfile, why = ReadSkin(skin, text, skinError)
        if not skinProfile then return false, why end
    else
        local _
        id, settings, why, companion, nameplateCVars, nameplateShared, _, offer = IO.PrepareModuleProfile(text, true, includeBindings)
        if not id then return false, why end
    end
    local frames
    frames, why = ExportFrames()
    if not frames then return false, why end
    local profile
    profile, why = Operations.PrepareActive()
    if not profile then return false, why end
    if id then
        MergeModule(profile, id, settings, companion, nameplateCVars, nameplateShared)
        local copied
        copied, skinProfile = CopySkin(SkinEngine())
        if not copied then return false, skinProfile end
    end
    return OfferAfter(offer, Operations.Create(clean, frames, profile, skinProfile, true))
end

-- An older host has no import that stops before its apply: the settings as they are in the text, when they have the
-- shape the picture reads.
local function ReadFrames(text)
    local envelope = Host.FrameEnvelope(text)
    local frames = type(envelope) == "table" and envelope.payload
    if type(frames) ~= "table" then return nil end
    for _, key in ipairs({ "general", "bars", "player", "target", "focus", "targettarget", "pet", "boss" }) do
        if frames[key] ~= nil and type(frames[key]) ~= "table" then return nil end
    end
    return frames, envelope.profile, envelope.kind
end

-- MSUF's older frame texts are a plain Lua table, which MSUF's own import reads.
local function Kind(text)
    return text:match("^%s*MSUFS[123]:") and "bundle"
        or (text:match("^%s*MSUF[234]:") or text:match("^%s*{") or text:match("^%s*%-%-") or text:match("^%s*return%f[%W]"))
        and "frames"
        or IsSkin(text) and "skin" or "module"
end

-- What a pasted text holds, read one part per step and without changing anything: the setup shows it before it becomes
-- a profile. Step() -> done, found, reason. found.kind: "bundle" (frames and modules), "frames", "module" (one module's
-- settings) or "skin"; name: the profile's name where the text carries one; part: true when the frames are only some of
-- MSUF's settings.
local Reading = {}
Reading.__index = Reading

local function ReadModules(reading)
    local found, text = reading.found, reading.text
    if found.kind == "bundle" then
        local bundle, reason = BundleModules(text)
        if not bundle then return false, reason end
        local skin = Operations.PeekSkin()
        if bundle.version ~= "2" and not ReadsSkinLater(skin) then
            local ok, why = BundleSkin(bundle, skin)
            if not ok then return false, why end
        end
        found.skin = bundle.version ~= "2" and (skin ~= nil or ReadsSkinLater(skin))
        found.profile, reading.frames = bundle.profile, bundle.coreText
    elseif found.kind == "skin" then
        local skin = Operations.PeekSkin()
        if ReadsSkinLater(skin) then return true end
        local profile, reason = ReadSkin(skin, text)
        if not profile then return false, reason end
    else
        local id, settings, reason, companion, nameplateCVars, nameplateShared = IO.PrepareModuleProfile(text, true)
        if not id then return false, reason end
        found.id, found.profile = id, Suite.CopyValue(DB.GetProfile(DB.GetActiveProfileName()))
        MergeModule(found.profile, id, settings, companion, nameplateCVars, nameplateShared)
    end
    return true
end

-- MSUF's own import prepares the frames and never applies them here: a broken text is refused as the import would, and
-- the picture shows what the new profile would hold.
local function ReadFramePart(reading)
    local found, host, reason = reading.found, reading.host, nil
    local begin = Host.Profiles.BeginImport
    if not host and begin then
        host, reason = begin(reading.frames, reading.name)
        if not host then return false, reason end
        reading.host = host
    end
    local name, kind
    if host and host.Preview then
        local done, _, why = host:Step()
        if done then return false, why end
        if host.completed < host.total - 1 then return true end
        found.frames, name, kind = host:Preview()
    else
        found.frames, name, kind = ReadFrames(reading.frames)
        reading.completed = reading.total - 1
    end
    if not found.frames then return false, "Invalid suite profile" end
    found.name, found.part = type(name) == "string" and name or nil, kind ~= nil and kind ~= "all"
    return true
end

function Reading:Step()
    if self.done then return true, self.found, self.reason end
    local part = self.completed == 0 and self.found.kind ~= "frames" and ReadModules or ReadFramePart
    local ran, ok, reason = Suite.Dispatch(Suite.Finish, part, self)
    if ran and ok then
        self.completed = self.completed + 1
        if self.completed < self.total then return false end
    else
        self.found, self.reason = nil, reason or "Invalid suite profile"
    end
    -- MSUF's own import stops before its apply for good.
    self.done, self.host, self.text, self.frames = true, nil, nil, nil
    return true, self.found, self.reason
end

-- name: a free profile name, only for the check MSUF's import makes.
function Profiles.BeginReading(text, name)
    if type(text) ~= "string" or #text > Profiles.maxBytes then return nil, "Invalid suite profile" end
    text = IO.Trim(text)
    local kind = Kind(text)
    return setmetatable({ text = text, frames = text, name = name, completed = 0,
        total = kind == "bundle" and 5 or kind == "frames" and 4 or 1,
        found = { kind = kind, suite = Suite.DB, core = Host.CurrentFrameProfile() } }, Reading)
end

-- Whether the profile a text was read beside is still the active one: its other settings would go into the new profile.
function Profiles.IsCurrentReading(found)
    return found.suite == Suite.DB and found.core == Host.CurrentFrameProfile()
end

-- Jobs prepare private payloads. The final frame, Suite and Skin publication
-- is still one synchronous transaction, including the original rollback.
local Job = {}
Job.__index = Job
local applying

local function ReadSkinState(skin)
    if not skin then return end
    local db = skin.Database
    local name = db.GetActiveProfileName()
    return name, db.GetProfile(name), db.GetHistoryEpoch()
end

local function FrameImporter()
    return Host.Profiles.Profiles_ImportIntoNewProfile or Host.Profiles.Profiles_ImportExternal
end

local function CheckJob(job)
    if Suite.InCombat() then return false, "Finish combat before importing" end
    if Suite.suppressProfileSync then return false, "Profile import failed" end
    if Suite.RootDB ~= job.root or Suite.DB ~= job.activeSuite
        or DB.GetActiveProfileName() ~= job.suiteName or Host.ActiveFrameProfileName() ~= job.frameName
        or Host.CurrentFrameProfile() ~= job.activeFrames or Operations.PeekSkin() ~= job.skin then
        return false, "Profile import failed"
    end
    local name, profile, epoch = ReadSkinState(job.skin)
    if name ~= job.skinName or profile ~= job.activeSkin or epoch ~= job.skinEpoch
        or job.skinTarget and job.skin.Database.GetProfile(job.skinTarget) ~= job.skinTargetProfile then
        return false, "Profile import failed"
    end
    if job.name then
        if job.hasFrames and Host.Profiles.BeginImport ~= job.beginFrames or FrameImporter() ~= job.importFrames then
            return false, "MSUF profile system unavailable"
        end
        local clean, reason = Operations.NewName(job.name)
        if not clean then return false, reason end
    end
    return true
end

local function Decode(job)
    if job.kind == "bundle" then
        local bundle, reason = BundleModules(job.text, job.includeBindings)
        if not bundle then return false, reason end
        job.bundle, job.profile, job.frames = bundle, bundle.profile, bundle.coreText
        job.actionBarOffer = bundle.actionBarOffer
    elseif job.kind == "skin" then
        -- Loading an absent Skin engine can initialize its store. Keep that
        -- legacy fallback in the final phase, after the staleness checks.
        if not job.skin then return true end
        local profile, reason = ReadSkin(job.skin, job.text)
        if not profile then return false, reason end
        job.skinProfile = profile
    else
        local id, settings, reason, companion, nameplateCVars, nameplateShared, _, offer = IO.PrepareModuleProfile(job.text, true, job.includeBindings)
        if not id then return false, reason end
        job.id, job.settings, job.companion, job.nameplateCVars = id, settings, companion, nameplateCVars
        job.nameplateShared, job.actionBarOffer = nameplateShared, offer
    end
    return true
end

local function Validate(job)
    if job.skin and job.bundle.version ~= "2" then
        local ok, profile = BundleSkin(job.bundle, job.skin)
        if not ok then return false, profile end
        job.skinProfile = profile
    end
    return true
end

local function Stage(job)
    local hostJob = job.hostJob
    if not hostJob then
        if not job.beginFrames then return true end
        local reason
        hostJob, reason = job.beginFrames(job.frames, job.name)
        if not hostJob then return false, reason end
        job.hostJob = hostJob
    end
    if hostJob.completed < hostJob.total - 1 then
        local done, _, reason, stage = hostJob:Step()
        if done then return false, reason, stage end
        if hostJob.completed < hostJob.total - 1 then return true, nil, nil, true end
    end
    return true
end

local function Apply(job)
    local allowed, why = Suite.ProfileVariants.CanMutate()
    if not allowed then return false, why end
    local skin, skinProfile = job.skin, job.skinProfile
    if job.kind == "skin" and not skinProfile then
        skin, why = SkinEngine()
        skinProfile, why = ReadSkin(skin, job.text, why)
        if not skinProfile then return false, why end
    end
    if not job.name then
        if job.kind == "skin" then return ApplySkin(skin, skinProfile) end
        return OfferAfter(job.actionBarOffer,
            ApplyModule(job.id, job.settings, job.companion, job.nameplateCVars, job.nameplateShared))
    end
    local profile, frames, copy = job.profile, job.frames, not job.frames
    if job.bundle then
        if not skinProfile then
            local ok
            ok, skinProfile = BundleSkin(job.bundle, SkinEngine())
            if not ok then return false, skinProfile end
        end
    else
        -- One module, a skin or MSUF's frames alone inherit the rest of the current setup. Read all inherited
        -- stores together: ordinary edits can keep the same table identity.
        if not frames then frames, why = ExportFrames() end
        if not frames then return false, why end
        profile, why = Operations.PrepareActive()
        if not profile then return false, why end
        if job.id then
            MergeModule(profile, job.id, job.settings, job.companion, job.nameplateCVars, job.nameplateShared)
        elseif job.kind == "frames" then
            -- The modules stay as they are, so their notes do too, like in a copy of the profile (Profiles.lua Lifecycle.copy).
            profile.suite.moduleState = Suite.CopyValue(Suite.DB.suite.moduleState)
        end
        if not skinProfile then
            local ok
            ok, skinProfile = CopySkin(SkinEngine())
            if not ok then return false, skinProfile end
        end
    end
    return OfferAfter(job.actionBarOffer,
        Operations.Create(job.name, frames, profile, skinProfile, copy, nil, nil, job.hostJob))
end

local PHASES = {
    decode = Decode,
    validate = Validate,
    stage = Stage,
    apply = Apply,
}
local BUNDLE_PHASES = { "decode", "validate", "stage", "apply" }
local FRAME_PHASES = { "stage", "apply" }
local MODULE_PHASES = { "decode", "apply" }

local function RunPhase(job)
    local allowed, reason = CheckJob(job)
    if not allowed then return false, reason end
    return PHASES[job.phase](job)
end

function Job:Step()
    if self.done then return true, self.ok, self.reason, self.stage end
    if self.running or applying then return false end
    self.running = true
    if self.phase == "apply" then applying = self end
    local ran, ok, reason, stage, pending = Suite.Dispatch(Suite.Finish, RunPhase, self)
    if applying == self then applying = nil end
    self.running = nil
    if ran and ok and pending then return false end
    if ran and ok then
        self.completed = self.completed + 1
        if self.completed < self.total then
            self.phase = self.phases[self.completed + 1]
            return false
        end
    end
    self.done, self.ok, self.reason, self.stage = true, ran == true and ok == true, reason, stage
    if not self.ok and not self.reason then self.reason = "Profile import failed" end
    self.text, self.frames, self.bundle, self.profile, self.hostJob = nil, nil, nil, nil, nil
    self.settings, self.chat, self.skinProfile = nil, nil, nil
    self.root, self.activeSuite, self.activeFrames, self.activeSkin, self.skin = nil, nil, nil, nil, nil
    self.beginFrames, self.importFrames, self.skinTargetProfile, self.nameplateCVars = nil, nil, nil, nil
    self.nameplateShared, self.actionBarOffer = nil, nil
    return true, self.ok, self.reason, self.stage
end

function Profiles.BeginImport(text, name, includeBindings)
    if Suite.InCombat() then return nil, "Finish combat before importing" end
    if not Suite.RootDB then return nil, "MSUF profile system unavailable" end
    if type(text) ~= "string" or #text > Profiles.maxBytes then return nil, "Invalid suite profile" end
    local kind = Kind(text)
    local hasFrames = kind == "bundle" or kind == "frames"
    if name ~= nil then
        local reason
        name, reason = Operations.NewName(name)
        if not name then return nil, reason end
    elseif hasFrames then
        return nil, "Enter a new profile name"
    end
    local skin = Operations.PeekSkin()
    local skinName, activeSkin, skinEpoch = ReadSkinState(skin)
    local frameName = Host.ActiveFrameProfileName()
    local skinTarget = kind == "skin" and not name and skin and frameName ~= skinName and frameName
    local phases = kind == "bundle" and BUNDLE_PHASES or kind == "frames" and FRAME_PHASES or MODULE_PHASES
    return setmetatable({
        text = text, name = name, kind = kind, includeBindings = includeBindings, phases = phases, completed = 0, total = #phases, phase = phases[1],
        root = Suite.RootDB, activeSuite = Suite.DB, suiteName = DB.GetActiveProfileName(),
        frameName = frameName, activeFrames = Host.CurrentFrameProfile(),
        frames = kind == "frames" and IO.Trim(text) or nil, hasFrames = hasFrames,
        beginFrames = hasFrames and Host.Profiles.BeginImport or nil, importFrames = name and FrameImporter(),
        skin = skin, skinName = skinName, activeSkin = activeSkin, skinEpoch = skinEpoch,
        skinTarget = skinTarget, skinTargetProfile = skinTarget and skin.Database.GetProfile(skinTarget),
    }, Job)
end
