local _, Suite = ...
local P = { prefix = "MSUFS2:", maxBytes = 3 * 1024 * 1024 }
Suite.SuiteProfiles = P
local DB, IO = Suite.Database, Suite.ProfileIO
local Dispatch, Finish = Suite.Dispatch, Suite.Finish

-- Returns the Suite-owned skin engine once its database is ready. The second
-- result tells whether the engine is loaded at all.
local function LoadedSkin(readyOnly)
    local skin = _G.MapkoSkin
    if type(skin) ~= "table" or rawget(skin, "addonName") ~= "MSUF_Suite_Skin"
        or not skin.Database or not skin.ProfileIO then
        return nil, false
    end
    if not readyOnly and type(skin.EnsureDatabaseReady) == "function" then skin.EnsureDatabaseReady() end
    if type(skin.Database.GetRoot) == "function" and not skin.Database.GetRoot() then return nil, true end
    return skin, true
end

local function SkinEngine()
    local skin, loaded = LoadedSkin()
    -- Only a deliberately absent provider permits a transfer without a skin.
    if not loaded then
        if not Suite.Client.AddOnEnabled("MSUF_Suite_Skin") then return nil end
        if Suite.Skin.EnsureEngine() then skin = LoadedSkin() end
    end
    if skin then return skin end
    return nil, "Skin engine unavailable"
end

-- A skin profile can outlive its twin while the skin addon is disabled.
function P.SkinProfileExists(name)
    local skin = SkinEngine()
    return skin ~= nil and skin.Database.GetProfile(name) ~= nil
end

local function SkinSnapshot(skin)
    if not skin then return nil end
    local encoded, reason = skin.ProfileIO.ExportProfile()
    if not encoded then return nil, reason end
    return skin.ProfileIO.PrepareProfile(encoded)
end

-- Left edge of the Damage Meter windows, as an offset from the right screen
-- edge they are anchored to; nil without measurable windows.
local function MeterLeftEdge(modules)
    local meter = modules and modules.damageMeter
    if not meter or type(meter.windowCount) ~= "number" then return nil end
    local leftEdge
    for i = 1, math.min(meter.windowCount, 5) do
        local x, width = meter["w" .. i .. "X"], meter["w" .. i .. "Width"]
        if type(x) == "number" and type(width) == "number" then
            leftEdge = math.min(leftEdge or 0, x - width)
        end
    end
    return leftEdge
end

local function PlaceFactoryMenu(profile, modules)
    local menu = profile.icons and profile.icons.microMenu
    if menu then
        local leftEdge = MeterLeftEdge(modules)
        if leftEdge and leftEdge < 0 then
            -- Both the meter and menu follow UIParent's right edge. Use the
            -- meter's configured left edge with a two-pixel visual gap so the
            -- menu stays beside it at every resolution and UI scale.
            menu.layoutPoint, menu.layoutRelativePoint = "BOTTOMRIGHT", "BOTTOMRIGHT"
            menu.layoutX, menu.layoutY = leftEdge - 2, 0
        else
            menu.layoutPoint, menu.layoutRelativePoint = "BOTTOMLEFT", "BOTTOMLEFT"
            menu.layoutX, menu.layoutY = 18, 18
        end
        menu.positionPreset = "custom"
    end
end

local function AdaptFactorySkin(profile, modules)
    if profile.windowControls then profile.windowControls.positions = {} end
    -- A Forever factory carries the selected menu position in its Skin export.
    -- Modern supplies module geometry so its menu can follow the Damage Meter.
    if modules then PlaceFactoryMenu(profile, modules) end
end

-- A palette keeps the authored Micro Bar grid in both clients; only the look's artwork and colors apply.
-- preset.skin: the player's own window style (InstallerSkin.lua) goes before the palette. Blizzard's windows leave
-- the preset's Micro Bar in place.
local function StyleFactorySkin(skin, profile, look, options, preset)
    local style, menu = preset and preset.skin, profile.icons and profile.icons.microMenu
    if style == "blizzard" then profile.blizzardWindowsEnabled = false else look = style or look end
    if style == "blizzard" and menu then menu.keepWithBlizzardWindows = true end
    if not look then return true end
    local kept = menu and options and options.preserveSkinLayout
        and { menu.spacing, menu.padding, menu.buttonSize, menu.iconSize }
    local ok = skin.Theme.StyleProfile(profile, look)
    if kept then menu.spacing, menu.padding, menu.buttonSize, menu.iconSize = unpack(kept, 1, 4) end
    return ok
end

-- A first switch to a pre-Suite profile creates its twin from the current settings.
function P.SyncActive(name, starting)
    if Suite.suppressProfileSync or not Suite.RootDB or not DB.IsProfileName(name) then return false end
    local installation = Suite.RootDB.installation
    if installation and installation.status == "complete" and installation.profile == "suite"
        and not installation.frameProfileName then
        local previousName = DB.GetActiveProfileName()
        if DB.IsProfileName(previousName) then installation.frameProfileName = previousName end
    end
    if DB.GetActiveProfileName() ~= name then
        if not DB.HasProfile(name) then
            local base, why = Suite.ProfileVariants.BaseProfile(DB.GetActiveProfileName(), starting ~= true)
            if not base then return false, why end
            if not DB.CreateFromProfile(name, base) then return false end
        end
        local ok, reason = DB.Activate(name, nil, starting == true)
        if not ok then return false, reason end
    end
    local skin = SkinEngine()
    if skin then
        if not skin.Database.GetProfile(name) then
            local ok = skin.Database.CreateProfile(name, true)
            if not ok then return false end
        end
        local compact = installation and (installation.profile == "centered" or installation.profile == "deck")
        local repaired = compact and P.RepairCompactMenu(installation, name, skin)
        if installation and installation.status == "complete" and installation.profile == "suite"
            and installation.frameProfileName == name and installation.modernMeterMenuRevision ~= 2 then
            local current = skin.Database.GetProfile(name)
            local menu = current and current.icons and current.icons.microMenu
            local modules = DB.GetProfile(name)
            modules = modules and modules.suite and modules.suite.modules
            local leftEdge = MeterLeftEdge(modules)
            local oldCorner = menu and menu.layoutPoint == "BOTTOMLEFT"
                and menu.layoutRelativePoint == "BOTTOMLEFT"
                and menu.layoutX == 18 and menu.layoutY == 18
            local oldMeterGap = menu and leftEdge and menu.layoutPoint == "BOTTOMRIGHT"
                and menu.layoutRelativePoint == "BOTTOMRIGHT"
                and menu.layoutX == leftEdge - 12 and menu.layoutY == 18
            if menu and menu.positionPreset == "custom" and (oldCorner or oldMeterGap) and modules then
                local updated = Suite.CopyValue(current)
                PlaceFactoryMenu(updated, modules)
                repaired = skin.Database.SetProfile(name, updated) == true
            end
            if not oldCorner and not oldMeterGap or repaired then
                installation.modernMeterMenuRevision = 2
            end
        end
        if skin.Database.GetActiveProfileName() == name and not repaired then return true end
        return skin.Database.SetActiveProfile(name)
    end
    return true
end

-- Recover the old centered information strip without moving edited profiles.
-- This runs once at login, after module startup, through their normal setter.
function P.EnsureModernPanelLayout()
    if Suite.InCombat() then return false end
    local installation = Suite.RootDB and Suite.RootDB.installation
    local name = DB.GetActiveProfileName()
    local _, frames = P.Active()
    if not installation or installation.status ~= "complete" or installation.profile ~= "suite"
        or type(installation.revision) ~= "number" or installation.revision > 3
        or installation.modernPanelAnchorRevision == 1 or installation.frameProfileName ~= name
        or frames ~= name then return false end
    local skin = SkinEngine()
    if not skin or skin.Database.GetActiveProfileName() ~= name then return false end
    local profile, skinProfile = DB.GetProfile(name), skin.Database.GetProfile(name)
    if not profile or not P.IsLegacyPanel(profile.suite.modules, skinProfile) then return false end
    if not Suite.ProfileVariants.BeforeMutation(name) then return false end
    profile, skinProfile = DB.GetProfile(name), skin.Database.GetProfile(name)
    local ok = false
    if profile and P.IsLegacyPanel(profile.suite.modules, skinProfile) then
        ok = Suite.Suite.SetMany("dataTexts", { bar1Point = 9, bar1X = 0 }) == true
    end
    Suite.ProfileVariants.AfterMutation(name)
    if ok then installation.modernPanelAnchorRevision = 1 end
    return ok
end


-- A deliberate account default counts as setup only after both profile
-- owners actually use it. An old automatic Suite default is not consent.
function P.NewCharacterDefault()
    local get = Suite.HostBridge.Profiles.GetDefaultProfileForNewCharacters
    if type(get) ~= "function" then return nil end
    local name = get()
    if not DB.IsProfileName(name) or not DB.GetProfile(name) or not Suite.HostBridge.FrameProfile(name)
        or Suite.HostBridge.ActiveFrameProfileName() ~= name or DB.GetActiveProfileName() ~= name then return nil end
    local installation = Suite.RootDB.installation
    if type(installation) == "table" and installation.newCharacterProfileOwned == true
        and installation.frameProfileName == name then return nil end
    return name
end

-- Retire only the new-character default an older Suite installed itself.
-- Setup now asks each character; an explicit host preference remains owned
-- by the player, and no login profile is switched here.
function P.EnsureNewCharacterProfile()
    local installation = Suite.RootDB and Suite.RootDB.installation
    if type(installation) ~= "table" or installation.newCharacterProfileOwned ~= true then return false end
    local get = Suite.HostBridge.Profiles.GetDefaultProfileForNewCharacters
    local set = Suite.HostBridge.Profiles.SetDefaultProfileForNewCharacters
    if type(get) ~= "function" or type(set) ~= "function" then return false end
    if get() == installation.frameProfileName and set(nil) ~= true then return false end
    installation.newCharacterProfileOwned = nil
    installation.newCharacterProfileRevision = 2
    return true
end

-- Retail Modern and Retail Forever both need the same resource stack above
-- their Essential row. Apply once; rerunning the installer explicitly restores
-- these defaults on the newly selected frame profile.
function P.EnsureRetailResourceStack(force)
    local installation = Suite.RootDB and Suite.RootDB.installation
    local module = Suite.DB and Suite.DB.suite and Suite.DB.suite.modules
    module = module and module.cooldownManager
    if type(installation) ~= "table" or installation.status ~= "complete"
        or (installation.profile ~= "suite" and installation.profile ~= "classic"
            and installation.profile ~= "forever")
        or Suite.Client.isForever == true
        or type(module) ~= "table"
        or module.enabled == false then return false end
    if not force and installation.resourceStackRevision == 1 then return false end
    -- A named receipt belongs only to its installed profile; another active profile must not consume it.
    local bound = installation.frameProfileName
    if not force and bound and bound ~= P.Active() then return false end
    local migrate = Suite.HostBridge.ResourceStackNeedsRepair(installation.profile, force)
    if migrate == nil then return false end
    installation.resourceStackRevision = 1
    if not migrate then return false end
    -- MSUF writes the stack (Suite.HostBridge: its host API, or the
    -- Suite's previous writes on older hosts); force also re-applies a
    -- complete one.
    return Suite.HostBridge.SetResourceStack("cooldown", force == true)
end

-- Older Retail Forever imports had Potions attached to Utility at Y=-380.
-- Repair that exact factory layout before CDM starts, preserving personal
-- changes and the authored Forever icon sizes/positions.
function P.EnsureRetailForeverCooldownLayout()
    local installation = Suite.RootDB and Suite.RootDB.installation
    if Suite.Client.isForever or type(installation) ~= "table" or installation.status ~= "complete" or installation.profile ~= "forever"
        or installation.foreverAnchorRevision == 1 or (installation.frameProfileName and installation.frameProfileName ~= P.Active()) then
        return false
    end
    local config = Suite.DB and Suite.DB.suite and Suite.DB.suite.modules
    config = config and config.cooldownManager
    if type(config) ~= "table" or config.enabled == false then return false end
    local anchor
    for index, unit in pairs(Suite.CDM.FRAME_ANCHORS) do
        if unit == "player" then
            anchor = index
            break
        end
    end
    if not anchor then return false end
    installation.foreverAnchorRevision = 1
    if config.ext_anchor ~= 3 or config.ext_y ~= -380 then return false end
    config.def_anchor, config.def_side = anchor, 2
    config.def_gap, config.def_align = 44, 3
    config.def_x, config.def_y = 0, 0
    config.ext_anchor, config.ext_side = anchor, 1
    config.ext_gap, config.ext_align = 22, 2
    config.ext_x, config.ext_y = 0, 0
    config.captured = true
    config.defaultsVersion = Suite.CDM.DEFAULTS_VERSION
    if Suite.Suite.started then Suite.Suite.Apply("cooldownManager") end
    return true
end

-- MSUF owns names. Keep the Suite and its optional skin aligned with those actions.
local Lifecycle = {}

local function SkinTwin(database, name, original, fromCopy)
    if original then return database.SetProfile(name, Suite.CopyValue(original)) end
    return database.CreateProfile(name, false, fromCopy)
end

-- Both stores follow or none: without a profile to start from they begin with the factory.
local function CreateTwin(name, modules, skin, original, fromCopy)
    if DB.HasProfile(name) or skin and skin.Database.GetProfile(name) then return false, "profile-exists" end
    local base, ok, why
    if modules then
        base, why = Suite.ProfileVariants.BaseProfile(modules, true)
        if not base then return false, why end
    end
    if base then ok, why = DB.CreateFromProfile(name, base) else ok, why = DB.Create(name, false, fromCopy) end
    if not ok or not skin then return ok, why end
    local ran, made, reason = Dispatch(Finish, SkinTwin, skin.Database, name, original, fromCopy)
    if ran and made ~= false then return true end
    DB.Delete(name)
    return false, reason or "Profile import failed"
end

function Lifecycle.create(source, _, skin) return CreateTwin(source, nil, skin) end

local function WriteSkin(callback, ...)
    local ran, ok, why = Dispatch(Finish, callback, ...)
    if ran and ok then return true end
    return false, why or "Skin profile unavailable"
end

function Lifecycle.reset(source, _, skin)
    if not skin or not skin.Defaults then return DB.ResetProfile(source) end
    local db = skin.Database
    local old, active = db.GetProfile(source), db.GetActiveProfileName() == source
    local factory = db.CreateFactoryProfile and db.CreateFactoryProfile() or Suite.CopyValue(skin.Defaults)
    local ok, why = WriteSkin(db.SetProfile, source, factory)
    if not ok then return false, why end
    if active then ok, why = WriteSkin(db.SetActiveProfile, source) end
    local applied = active and ok
    if ok then ok, why = DB.ResetProfile(source) end
    if ok then return true end
    local restored
    if old then restored = WriteSkin(db.SetProfile, source, old) else restored = WriteSkin(db.DeleteProfile, source) end
    if not restored or applied and not WriteSkin(db.SetActiveProfile, source) then
        return false, "Profile reset failed; restore the previous profiles manually"
    end
    return false, why
end

-- An MSUF profile from before the Suite was installed has no Suite twin yet. While it is in use it stands beside the
-- active Suite settings, which its copy keeps; any other one starts from the factory like a new profile.
function Lifecycle.copy(source, target, skin)
    local active, skins = Suite.HostBridge.ActiveFrameProfileName() == source, skin and skin.Database
    return CreateTwin(target, DB.HasProfile(source) and source or active and DB.GetActiveProfileName() or nil, skin,
        skins and (skins.GetProfile(source) or active and skins.GetProfile(skins.GetActiveProfileName())) or nil, true)
end

function Lifecycle.rename(source, target, skin)
    -- Current hosts ask before renaming their profile. Older builds already
    -- moved it and only allow a best-effort move of the remaining stores.
    local db = skin and skin.Database
    if Suite.HostBridge.FrameProfile(source) and (DB.HasProfile(target) or db and db.GetProfile(target)) then
        return false, "profile-exists"
    end
    local old = db and db.GetProfile(source)
    if old and not db.GetProfile(target) then
        local active = db.GetActiveProfileName() == source
        local ok, why = WriteSkin(db.SetProfile, target, Suite.CopyValue(old))
        if not ok then return false, why end
        if active then ok, why = WriteSkin(db.SetActiveProfile, target) end
        if ok then ok, why = WriteSkin(db.DeleteProfile, source) end
        if not ok then
            if active and db.GetActiveProfileName() ~= source and not WriteSkin(db.SetActiveProfile, source)
                or not WriteSkin(db.DeleteProfile, target) then
                return false, "Profile rename failed; restore the previous profiles manually"
            end
            return false, why
        end
    end
    return DB.RenameProfile(source, target)
end

function Lifecycle.delete(source, _, skin)
    if DB.GetActiveProfileName() == source or skin and skin.Database.GetActiveProfileName() == source then return false, "active-profile" end
    if skin and skin.Database.GetProfile(source) then
        local ok, why = skin.Database.DeleteProfile(source)
        if ok == false then return false, why end
    end
    if DB.HasProfile(source) then return DB.Delete(source) end
    return true
end

local WITH_TARGET = { copy = true, rename = true }
function P.OnLifecycle(kind, source, target, framesOnly)
    -- During its own import the Suite manages its stores itself.
    if Suite.suppressProfileSync or not Suite.RootDB then return true end
    if Suite.IsCombatLocked() then return false, "combat" end
    local skin, skinError = SkinEngine()
    -- Only a plain frame import may create its module copy without a skin.
    -- SyncActive attaches the skin when its engine becomes available again.
    if skinError and kind ~= "delete" and not (kind == "copy" and framesOnly == true) then return false, skinError end
    local handler = Lifecycle[kind]
    -- Older MSUF profiles can have names the Suite cannot store.
    if kind == "delete" and not DB.IsProfileName(source) then return true end
    if not handler or not WITH_TARGET[kind] and not DB.IsProfileName(source)
        or WITH_TARGET[kind] and not DB.IsProfileName(target) then
        return false, "invalid-profile-name"
    end
    local ok, reason = handler(source, target, skin)
    if ok then Suite.EquipmentProfiles.ProfileChanged(kind, source, target) end
    return ok, reason
end
Suite.OnMSUFProfileLifecycle = P.OnLifecycle

-- Older hosts store the external import first and switch only after it succeeds.
local function CanImportFrames()
    return type(Suite.HostBridge.Profiles.Profiles_ImportIntoNewProfile) == "function"
        or type(Suite.HostBridge.Profiles.Profiles_ImportExternal) == "function"
end

function P.Available()
    return Suite.RootDB ~= nil and Suite.HostBridge.HasFrameProfiles()
        and type(Suite.HostBridge.Profiles.Profiles_ExportSelectionToString) == "function"
        and CanImportFrames()
        and type(Suite.HostBridge.Profiles.SwitchProfile) == "function"
        and type(Suite.HostBridge.Profiles.DeleteProfile) == "function"
end

function P.Active()
    local frames = Suite.HostBridge.ActiveFrameProfileName() or "Default"
    local modules = DB.GetActiveProfileName()
    return frames == modules and frames or nil, frames, modules
end

function P.Names()
    local result = {}
    if P.Available() then
        for _, name in ipairs(Suite.HostBridge.FrameProfileNames()) do
            if DB.HasProfile(name) then result[#result + 1] = name end
        end
        table.sort(result)
    end
    return result
end

local function Ready()
    if Suite.InCombat() then return false, "Finish combat before changing profiles" end
    if not P.Available() then return false, "MSUF profile system unavailable" end
    return true
end

local function NewName(name)
    local ready, reason = Ready()
    if not ready then return nil, reason end
    name = type(name) == "string" and IO.Trim(name) or nil
    if not DB.IsProfileName(name) then
        return nil, name and #name > DB.MAX_PROFILE_NAME_BYTES and "This name is too long." or "Enter a new profile name"
    end
    if DB.HasProfile(name) or Suite.HostBridge.FrameProfile(name) then
        return nil, "Profile name already exists"
    end
    return name
end

local function SwitchFrames(name, restore)
    -- The caller owns the Suite step, including rollback on older hosts.
    local previousSync = Suite.suppressProfileSync
    Suite.suppressProfileSync = true
    local ran, ok, reason = Dispatch(Finish, restore or Suite.HostBridge.Profiles.SwitchProfile, name)
    Suite.suppressProfileSync = previousSync
    return ran and ok, reason
end

local function Restore(frames, modules, switchFrames, restore)
    local changed = Suite.HostBridge.ActiveFrameProfileName() ~= frames
    local framesRestored, modulesRestored = true, true
    if changed then
        local ran, ok = Dispatch(Finish, switchFrames or Suite.HostBridge.Profiles.SwitchProfile, frames, restore)
        framesRestored = ran and ok
    end
    if DB.GetActiveProfileName() ~= modules then
        local ran, ok = Dispatch(Finish, DB.Activate, modules)
        modulesRestored = ran and ok
    elseif switchFrames and framesRestored and changed and frames == modules then
        -- DB.Activate may already have restored the pointer while the host
        -- still held the target. Rebind the old overlay to the restored host.
        modulesRestored = Dispatch(Finish, Suite.ProfileVariants.OnActivated, modules)
        Dispatch(Suite.OnProfileChanged, modules)
    end
    return framesRestored and modulesRestored
        and Suite.HostBridge.ActiveFrameProfileName() == frames and DB.GetActiveProfileName() == modules
end

local function SkinSelection()
    local skin, reason = SkinEngine()
    return skin, skin and skin.Database.GetActiveProfileName(), reason
end

local function RestoreSkinSelection(skin, name)
    if not name or skin.Database.GetActiveProfileName() == name then return true end
    local ran, ok = Dispatch(Finish, skin.Database.SetActiveProfile, name)
    return ran and ok and skin.Database.GetActiveProfileName() == name
end

local function ActivateUnified(name)
    local ok, reason = SwitchFrames(name)
    if not ok or Suite.HostBridge.ActiveFrameProfileName() ~= name then return false, reason end
    return P.SyncActive(name)
end

local function Activate(name, switchFrames)
    local _, frames, modules = P.Active()
    local captured, skin, skinName, skinError = Dispatch(Finish, SkinSelection)
    if not captured then return false, "Profile switch failed" end
    if switchFrames and skinError then return false, skinError end
    local restore
    if switchFrames == SwitchFrames then frames, restore = Suite.HostBridge.CaptureFrameSelection(frames) end
    local activate = switchFrames == SwitchFrames and ActivateUnified or switchFrames or P.SyncActive
    local ran, ok, why = Dispatch(Finish, activate, name)
    -- Core may have undone several pending switches, beyond the intermediate frame name seen here.
    if ran and ok == false and switchFrames and switchFrames ~= SwitchFrames then return false, why end
    if ran and ok and Suite.HostBridge.ActiveFrameProfileName() == name and DB.GetActiveProfileName() == name then
        if switchFrames == SwitchFrames and (frames ~= name or modules ~= name or skinName and skinName ~= name) then
            Suite.HostBridge.RestartHistory()
        end
        return true, name
    end
    local restored = Restore(frames, modules, switchFrames, restore)
    local skinRestored = RestoreSkinSelection(skin, skinName)
    if not restored or not skinRestored then return false, "Profile switch failed; restore the previous profiles manually" end
    return false, why or "Profile switch failed"
end

function P.Activate(name)
    local ready, reason = Ready()
    if not ready then return false, reason end
    if not DB.IsProfileName(name) or not DB.GetProfile(name) or not Suite.HostBridge.FrameProfile(name) then
        return false, "Choose a profile that exists in both parts of the suite"
    end
    local _, _, _, runtime = Suite.HostBridge.ProfileVariantServices()
    return Activate(name, runtime and runtime.handlesSuiteSwitch and Suite.HostBridge.Profiles.SwitchProfile or SwitchFrames)
end

function Suite.OnMSUFProfileChanged(name, reason)
    if reason ~= "PROFILE_SWITCH" then return P.SyncActive(name, reason) end
    if Suite.suppressProfileSync or not Suite.RootDB or not DB.IsProfileName(name) then return false end
    -- The host already bound its frames and owns their rollback. A missing twin is allowed here.
    return Activate(name)
end

function P.Export(options)
    local ready, reason = Ready()
    if not ready then return nil, reason end
    local skin, skinReason = SkinEngine()
    if skinReason then return nil, skinReason end
    local frames = Suite.HostBridge.Profiles.Profiles_ExportSelectionToString("all")
    if type(frames) ~= "string" then return nil, "Frame profile export failed" end
    local modules, why = IO.ExportProfile(nil, options, frames)
    if not modules then return nil, why end
    local skinText
    if skin then
        skinText, skinReason = skin.ProfileIO.ExportProfile()
        if not skinText then return nil, skinReason end
    end
    local result = (skinText and "MSUFS3:" or P.prefix) .. frames .. "\n" .. modules
        .. (skinText and "\n" .. skinText or "")
    if #result > IO.maxExportBytes then return nil, "Suite profile is too large" end
    return result
end

local function ActivateProfiles(name, skin, skinProfile)
    local ok, reason = DB.Activate(name, true)
    if ok and skinProfile then ok, reason = skin.Database.SetProfile(name, skinProfile) end
    if ok and skinProfile then ok, reason = skin.Database.SetActiveProfile(name) end
    return ok, reason
end

local function PublishCreated(name, profile, skin, skinProfile, screenHeight)
    if screenHeight and type(Suite.HostBridge.Profiles.SetCurrentProfileScreenReferenceHeight) == "function"
        and not Suite.HostBridge.Profiles.SetCurrentProfileScreenReferenceHeight(screenHeight) then
        return false, "Frame positions could not be adapted"
    end
    local ok, reason = DB.CreateFromProfile(name, profile)
    if not ok then return false, reason end
    return ActivateProfiles(name, skin, skinProfile)
end

local function CommitFrameJob(_, job)
    local done, ok, reason = job:Step()
    if not done then return false, "Profile import failed" end
    return ok, reason
end

local function CreateProfiles(name, frames, profile, skinProfile, copy, screenHeight, finish, hostJob)
    IO.lastNameplateReport = nil
    local _, previousFrames, previousModules = P.Active()
    local previousProfile = DB.GetProfile(previousModules)
    local previousNative = previousProfile and Suite.CopyValue(previousProfile.nameplateCVars)
    local previousLiveNative = IO.CaptureNameplateCVars()
    local skin = skinProfile and SkinEngine()
    if skinProfile and (not skin or skin.Database.GetProfile(name)) then
        return false, "Skin profile name already exists or skin engine is unavailable"
    end
    local previousSkin = skin and skin.Database.GetActiveProfileName()
    local restore
    previousFrames, restore = Suite.HostBridge.CaptureFrameSelection(previousFrames, name)
    local previousSync = Suite.suppressProfileSync
    Suite.suppressProfileSync = true
    local finished, ok, reason = Dispatch(Finish, hostJob and CommitFrameJob or Suite.HostBridge.ImportFrameProfile, name, hostJob or frames, copy)
    Suite.suppressProfileSync = previousSync
    if finished and ok then
        finished, ok, reason = Dispatch(Finish, PublishCreated, name, profile, skin, skinProfile, screenHeight)
    end
    local active = finished and ok and Suite.HostBridge.ActiveFrameProfileName() == name and DB.GetActiveProfileName() == name
    if active and profile.nameplateShared then
        local done, applied, why = Dispatch(Finish, IO.ApplyNameplateShared, profile.nameplateShared)
        active = done and applied == true
        if not active then reason = why end
    end
    if active and finish then
        local done, finishedOk, why = Dispatch(Finish, finish)
        active = done and finishedOk == true
        if not active then reason = why end
    end
    if active then
        Dispatch(IO.ReportNameplateImport) -- the profile is in use: an error from here on no longer refuses it
        Dispatch(Suite.HostBridge.RestartHistory)
        return true, name
    end
    if skin and previousSkin and skin.Database.GetProfile(previousSkin) then
        Dispatch(Finish, skin.Database.SetActiveProfile, previousSkin)
    end
    local profilesRestored = Restore(previousFrames, previousModules, SwitchFrames, restore)
    local ran, nativeRestored = Dispatch(Finish, IO.ApplyNameplateCVars, previousLiveNative)
    if previousProfile then previousProfile.nameplateCVars = previousNative end
    if profilesRestored then
        if skin and skin.Database.GetProfile(name) then Dispatch(Finish, skin.Database.DeleteProfile, name) end
        if Suite.HostBridge.FrameProfile(name) then Dispatch(Finish, Suite.HostBridge.Profiles.DeleteProfile, name) end
        if DB.HasProfile(name) then Dispatch(Finish, DB.Delete, name) end
    end
    local skinRestored = not previousSkin or skin.Database.GetActiveProfileName() == previousSkin
    if not profilesRestored or not ran or not nativeRestored or not skinRestored then
        return false, "Profile import failed; restore the previous profiles manually"
    end
    if Suite.HostBridge.FrameProfile(name) or DB.HasProfile(name) or skin and skin.Database.GetProfile(name) then
        return false, "Profile import failed; the incomplete profile could not be removed"
    end
    return false, reason or "Profile import failed"
end

-- Keep host system changes provisional through the installer's final step and any rollback.
local function Create(...)
    local _, _, _, runtime = Suite.HostBridge.ProfileVariantServices()
    if not runtime or not runtime.BeginProfileImport then return CreateProfiles(...) end
    local outer = runtime.BeginProfileImport()
    local ran, ok, why = Dispatch(Finish, CreateProfiles, ...)
    runtime.EndProfileImport(outer)
    if not ran then return false, "Profile import failed" end
    return ok, why
end

-- Start with stored settings, without the active variant overlay.
local function PrepareActive()
    local source, why = Suite.ProfileVariants.BaseProfile(DB.GetActiveProfileName())
    if not source then return nil, why end
    local profile, reason = IO.PrepareTable(source, false)
    if not profile then return nil, reason end
    profile.suite.resetPreset = Suite.CopyValue(source.suite.resetPreset)
    profile.suite.clientVariants = source.suite.clientVariants
    profile.suite.keptLooks = Suite.SuiteLooks.KeptStyles(profile.suite, source.suite.keptLooks)
    profile.nameplateCVars = IO.NameplateSnapshot(source.nameplateCVars)
    profile.nameplateShared = IO.SharedForSetup()
    DB.CopySetupLayout(profile, source)
    return profile
end

function P.SaveAs(name)
    local clean, reason = NewName(name)
    if not clean then return false, reason end
    local skin, skinError = SkinEngine()
    if skinError then return false, skinError end
    local profile, why = PrepareActive()
    if not profile then return false, why end
    local frames = Suite.HostBridge.Profiles.Profiles_ExportSelectionToString("all", nil, true)
    if type(frames) ~= "string" then return false, "Frame profile export failed" end
    local skinProfile = skin and Suite.CopyValue(skin.Database.GetProfile(skin.Database.GetActiveProfileName()))
    if skin and not skinProfile then return false, "Skin profile unavailable" end
    return Create(clean, frames, profile, skinProfile, true)
end

-- Installer-owned factory data is already bundled and validated by the same catalog as normal profiles. Keep its
-- module values, including explicit enabled choices, while MSUF's frame import remains transactional.
local function FitFactoryMenu(skinText, skin, profile)
    if not skinText then return end
    local menu = skin.icons and skin.icons.microMenu
    if menu and (skinText == Suite.DeckSkinCompact or skinText == Suite.CenteredSkinCompact) then
        local map = profile.suite.modules.minimap
        if skinText == Suite.DeckSkinCompact and profile.suite.modules.damageMeter then
            Suite.Presets.FitDeckMenu(menu, profile.suite.modules.damageMeter)
        elseif map then
            menu.layoutX, menu.buttonsPerLine = map.x - map.size - 5, 14
            menu.layoutPoint, menu.layoutRelativePoint, menu.layoutY = "TOPRIGHT", "TOPRIGHT", Suite.InstallerLayout.CenteredMenuY(map)
        end
        return
    end
    if menu then Suite.Presets.FitPanelMenu(menu, skinText, profile.suite.modules) end
    if skinText ~= Suite.WayfarerSkinCompact then return end
    local chat = profile.suite.modules.chat
    if menu and chat and chat.enabled and chat.separateHeader and chat.lockWindowSize then
        menu.layoutWidth = chat.windowWidth + 2 * chat.padding
    end
end

-- The Skinning page restores its own part of the installed layout, with setup's palette and menu fitting.
function P.PageSkinDefaults(skin)
    local modules, layout, look = Suite.Presets.PageDefaults()
    local text = layout and Suite.Presets.Layout(layout, "Skin")
    if not text then return end
    local profile = skin.ProfileIO.PrepareProfile(text)
    if not profile then return end
    if not StyleFactorySkin(skin, profile, look, { preserveSkinLayout = true }, Suite.DB.suite.resetPreset) then return end
    FitFactoryMenu(text, profile, { suite = { modules = modules } })
    return profile
end

function P.InstallFactory(name, frames, modules, skinText, lookName, finish, options, copy)
    local clean, reason = NewName(name)
    if not clean then return false, reason end
    if type(frames) ~= "string" or not frames:match("^MSUF[234]:") then
        return false, "Factory frame profile unavailable"
    end
    frames = Suite.HostBridge.StyleFrameFactory(frames, options and options.frameColors)
    if not frames then return false, "Factory frame profile unavailable" end
    local profile, why = IO.PrepareTable(modules, false)
    if not profile then return false, why end
    profile.suite.resetPreset = Suite.CopyValue(modules.suite.resetPreset)
    Suite.ProfileClients.Carry(DB.PrepareFactory(profile), nil, copy)
    local skin, skinError = SkinEngine()
    if skinError then return false, skinError end
    local skinProfile
    if skin then
        if type(skinText) == "string" then
            skinProfile, why = skin.ProfileIO.PrepareProfile(skinText)
        else
            skinProfile, why = SkinSnapshot(skin)
        end
        if not skinProfile then return false, why or "Skin profile unavailable" end
        if not StyleFactorySkin(skin, skinProfile, lookName, options, modules.suite.resetPreset) then
            return false, "Skin look unavailable"
        end
        if type(skinText) == "string" and not (options and options.preserveSkinLayout) then
            AdaptFactorySkin(skinProfile, lookName and profile.suite.modules or nil)
        end
        FitFactoryMenu(skinText, skinProfile, profile)
    end
    local screenHeight = not lookName and Suite.ForeverFactoryScreenHeight or nil
    if options and options.screenHeight ~= nil then screenHeight = options.screenHeight end
    return Create(clean, frames, profile, skinProfile, copy, screenHeight, finish)
end

-- Reusing frames normally updates only Suite and Skin. Explicit frame colors are installed in a copy of the current
-- layout through the same transaction as a factory profile. finish: as for Create.
function P.InstallSuiteFactory(name, modules, skinText, lookName, finish, options)
    if not DB.IsProfileName(name) then return false, "MSUF profile unavailable" end
    if options and options.frameColors then
        local ready, why = Ready()
        if not ready then return false, why end
        local frames = Suite.HostBridge.Profiles.Profiles_ExportSelectionToString("all", nil, true)
        local bundledSkin = Suite.Client.AddOnEnabled("MSUF_Suite_Skin") and skinText or nil
        return P.InstallFactory(options.colorProfileName, frames, modules, bundledSkin, lookName, finish, options, true)
    end
    local profile, reason = IO.PrepareTable(modules, false)
    if not profile then return false, reason end
    profile.suite.resetPreset = Suite.CopyValue(modules.suite.resetPreset)
    Suite.ProfileClients.Carry(DB.PrepareFactory(profile), name, true)
    local skin, skinProfile
    if Suite.Client.AddOnEnabled("MSUF_Suite_Skin") then
        skin = SkinEngine()
        if not skin then return false, "Skin engine unavailable" end
        skinProfile, reason = skin.ProfileIO.PrepareProfile(skinText)
        if not skinProfile then return false, reason or "Modern Skin profile unavailable" end
        if not StyleFactorySkin(skin, skinProfile, lookName, options, modules.suite.resetPreset) then
            return false, "Skin look unavailable"
        end
        if not (options and options.preserveSkinLayout) then AdaptFactorySkin(skinProfile, profile.suite.modules) end
        FitFactoryMenu(skinText, skinProfile, profile)
    end
    local previousActive, previousSkinActive = DB.GetActiveProfileName(), skin and skin.Database.GetActiveProfileName()
    local function Reselect()
        local restored = not (previousActive and DB.HasProfile(previousActive)) or DB.Activate(previousActive)
        if not previousSkinActive or not skin.Database.GetProfile(previousSkinActive) then return restored end
        return skin.Database.SetActiveProfile(previousSkinActive) and restored
    end
    -- Modules that did not follow the last switch follow first: the restore point holds the profile in use.
    if DB.HasProfile(name) and previousActive ~= name then
        local ran, followed, why = Dispatch(Finish, P.SyncActive, name)
        if not ran or not followed then Reselect() return false, why or "Profile switch failed" end
    end
    local previousModules = Suite.RootDB.profiles[name]
    local previousSkin = skin and skin.Database.GetProfile(name)
    previousSkin = previousSkin and Suite.CopyValue(previousSkin)
    -- The store replaces the Suite profile of this name, which a second character sharing the MSUF profile may use.
    local checkpoint, checkpointWhy, undoPoint = Suite.ProfileWorkbenchBridge.Checkpoint("Before Suite setup")
    if not checkpoint then Reselect() return false, checkpointWhy end
    local allowed, mutationReason = Suite.ProfileVariants.BeforeMutation(name, true)
    if not allowed then Reselect() return false, mutationReason, undoPoint() end
    DB.CarryModuleState(profile, DB.ReadProfile(name))
    DB.StoreProfile(name, profile)
    -- An error in any step is reported and rolled back like a refusal.
    local finished, ok, why = Dispatch(Finish, ActivateProfiles, name, skin, skinProfile)
    if finished and ok and finish then
        finished, ok, why = Dispatch(Finish, finish)
        ok = finished and ok == true
    end
    if finished and ok then return true, name end
    DB.StoreProfile(name, previousModules)
    local restored = true
    if skin and previousSkin then restored = skin.Database.SetProfile(name, previousSkin)
    elseif skin and skin.Database.GetProfile(name) then restored = skin.Database.DeleteProfile(name) end
    if Reselect() and restored then undoPoint() end
    return false, why or "Modern profile could not be activated"
end

function P.ExportModule(id, options)
    if Suite.InCombat() then return nil, "Finish combat before exporting" end
    if id == "skin" then
        local skin = SkinEngine()
        if not skin then return nil, "Skin engine unavailable" end
        return skin.ProfileIO.ExportProfile()
    end
    return IO.ExportModule(id, options)
end

P.WorkbenchSkinEngine = SkinEngine
P.WorkbenchSkinSnapshot = SkinSnapshot
P.ImportOperations = {
    NewName = NewName, Create = Create, PrepareActive = PrepareActive, PeekSkin = function() return LoadedSkin(true) end,
}
