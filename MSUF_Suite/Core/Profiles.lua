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
    if loaded then return skin end
    if Suite.Client.AddOnEnabled("MSUF_Suite_Skin") and Suite.Skin.EnsureEngine() then
        return (LoadedSkin())
    end
end

-- A skin profile can outlive its MSUF twin: a rename or delete while the skin
-- addon was disabled never reaches the skin store.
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

-- Palette changes preserve the authored Micro Bar grid in both clients.
-- A look's artwork and colors still apply; its spacing is a layout choice.
local function StyleFactorySkin(skin, profile, look, options)
    local menu = profile.icons and profile.icons.microMenu
    local preserve = menu and options and options.preserveSkinLayout
    local spacing, padding, buttonSize, iconSize
    if preserve then
        spacing, padding, buttonSize, iconSize = menu.spacing, menu.padding, menu.buttonSize, menu.iconSize
    end
    local ok = skin.Theme.StyleProfile(profile, look)
    if preserve then
        menu.spacing, menu.padding, menu.buttonSize, menu.iconSize = spacing, padding, buttonSize, iconSize
    end
    return ok
end

-- MSUF owns the selected profile in the unified UI. A Suite profile with the
-- same name is created from current settings on the first switch; older Suite
-- profiles are retained, never renamed or discarded.
function P.SyncActive(name)
    if Suite.suppressProfileSync or not Suite.RootDB or not DB.IsProfileName(name) then return false end
    local installation = Suite.RootDB.installation
    if installation and installation.status == "complete" and installation.profile == "suite"
        and not installation.frameProfileName then
        local previousName = DB.GetActiveProfileName()
        if DB.IsProfileName(previousName) then installation.frameProfileName = previousName end
    end
    if DB.GetActiveProfileName() ~= name then
        if not DB.HasProfile(name) then
            local base, why = Suite.ProfileVariants.BaseProfile(DB.GetActiveProfileName())
            if not base then return false, why end
            if not DB.CreateFromProfile(name, base) then return false end
        end
        local ok, reason = DB.Activate(name)
        if not ok then return false, reason end
    end
    local skin = SkinEngine()
    if skin then
        if not skin.Database.GetProfile(name) then
            local ok = skin.Database.CreateProfile(name, true)
            if not ok then return false end
        end
        local repaired = false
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
Suite.OnMSUFProfileChanged = P.SyncActive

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
    if not profile or not Suite.InstallerLayout.IsLegacyPanel(profile.suite.modules, skinProfile) then return false end
    if not Suite.ProfileVariants.BeforeMutation(name) then return false end
    profile, skinProfile = DB.GetProfile(name), skin.Database.GetProfile(name)
    local ok = false
    if profile and Suite.InstallerLayout.IsLegacyPanel(profile.suite.modules, skinProfile) then
        ok = Suite.Suite.SetMany("dataTexts", { bar1Point = 9, bar1X = 0 }) == true
    end
    Suite.ProfileVariants.AfterMutation(name)
    if ok then installation.modernPanelAnchorRevision = 1 end
    return ok
end

-- Update only the original tooltip settings of the installed Modern Dark
-- profile. Personal anchors and every other profile keep their positions.
local function OriginalModernDarkTooltip(profile)
    local modules = profile and profile.suite and profile.suite.modules
    local config, meter = modules and modules.tooltipDetails, modules and modules.damageMeter
    if not config or config.growth ~= 1 or not meter or meter.w1Y ~= 32 or meter.w1Height ~= 250 or not meter.headerOutside then return false end
    if (config.uiElementAnchor or 1) > 1 or (config.unitFrameAnchor or 1) > 1
        or (config.worldUnitAnchor or 1) > 1 or (config.worldObjectAnchor or 1) > 1 then return false end
    return config.enabled == false and config.anchor == 1 and config.fixedX == -24 and config.fixedY == 24
        or config.enabled == true and config.anchor == 3 and config.fixedX == -12 and config.fixedY == 340
end
function P.EnsureModernDarkTooltips()
    local installation = Suite.RootDB and Suite.RootDB.installation
    local name = DB.GetActiveProfileName()
    if Suite.InCombat() or not installation or installation.status ~= "complete" or installation.profile ~= "modernDark"
        or installation.frameProfileName ~= name or installation.modernDarkTooltipRevision == 2 then return false end
    local base = Suite.ProfileVariants.BaseProfile(name)
    if not base then return false end
    if not OriginalModernDarkTooltip(base) then
        installation.modernDarkTooltipRevision = 2
        return false
    end
    if not Suite.ProfileVariants.BeforeMutation(name) then return false end
    local original = OriginalModernDarkTooltip(DB.GetProfile(name))
    local ok = original and Suite.Suite.SetMany("tooltipDetails", {
        enabled = true, anchor = 1, growth = 1, fixedX = -12, fixedY = 340,
        worldUnitAnchor = 4, worldUnitX = -12, worldUnitY = 340, worldObjectAnchor = 4, worldObjectX = -12, worldObjectY = 340,
    }) == true or false
    Suite.ProfileVariants.AfterMutation(name)
    if ok or not original then installation.modernDarkTooltipRevision = 2 end
    return ok
end
local function OriginalModernDarkPetBar(profile)
    local modules = profile and profile.suite and profile.suite.modules
    local bar = modules and modules.actionbars
    return bar and bar.enabled ~= false and bar.bar4Y == 130 and bar.bar12Point == 8
        and bar.bar12X == 240 and bar.bar12Y == 170 and bar.bar12Size == 30 and bar.bar12Rows == 1
        and bar.bar12Visibility == Suite.ActionBarEnum.VISIBILITY.NEVER
end

function P.EnsureModernDarkPetBar()
    local receipt, name = Suite.RootDB and Suite.RootDB.installation, DB.GetActiveProfileName()
    if Suite.InCombat() or not receipt or receipt.status ~= "complete" or receipt.profile ~= "modernDark"
        or receipt.frameProfileName ~= name or receipt.modernDarkPetBarRevision == 1 then return false end
    local base = Suite.ProfileVariants.BaseProfile(name)
    if not base then return false end
    if not OriginalModernDarkPetBar(base) then
        receipt.modernDarkPetBarRevision = 1
        return false
    end
    if not Suite.ProfileVariants.BeforeMutation(name) then return false end
    local original = OriginalModernDarkPetBar(DB.GetProfile(name))
    local ok = original and Suite.Suite.SetMany("actionbars", {
        bar12X = 0, bar12Y = 92, bar12Visibility = Suite.ActionBarEnum.VISIBILITY.ALWAYS,
    }) == true or false
    Suite.ProfileVariants.AfterMutation(name)
    if ok or not original then receipt.modernDarkPetBarRevision = 1 end
    return ok
end

local function OriginalPreMidnightHUDVisibility(profile, scope)
    local modules = profile and profile.suite and profile.suite.modules
    local hud = modules and modules.hudVisibility
    return hud and hud.enabled == true and hud[scope] == true and hud.mode == 3
        and hud.opacity == 25 and hud.delay == 2 and hud.worldOnly == true and hud.onTaxi == false
        and hud.hover == true and hud.actionBars == true and hud.procAlerts == false
        and (scope ~= "cooldownManager" or hud.dataTexts == true)
end

local function RepairPreMidnightHUDVisibility(scope, revision)
    local receipt, name = Suite.RootDB and Suite.RootDB.installation, DB.GetActiveProfileName()
    if Suite.InCombat() or not receipt or receipt.status ~= "complete"
        or receipt.profile ~= "preMidnight" or receipt.frameProfileName ~= name
        or receipt[revision] == 1 then return false end
    local variants = Suite.ProfileVariants
    local base = variants.BaseProfile(name)
    if not base then return false end
    if not OriginalPreMidnightHUDVisibility(base, scope) then
        receipt[revision] = 1
        return false
    end
    if not variants.BeforeMutation(name) then return false end
    local original = OriginalPreMidnightHUDVisibility(DB.GetProfile(name), scope)
    local ok = original and Suite.Suite.Set("hudVisibility", scope, false) == true or false
    variants.AfterMutation(name)
    if ok or not original then receipt[revision] = 1 end
    return ok
end

function P.EnsurePreMidnightCooldownVisibility()
    if not Suite.Client.isForever then return false end
    return RepairPreMidnightHUDVisibility("cooldownManager", "preMidnightCooldownVisibilityRevision")
end

function P.EnsurePreMidnightDataTextVisibility()
    return RepairPreMidnightHUDVisibility("dataTexts", "preMidnightDataTextVisibilityRevision")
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
    if Suite.Client.isForever or type(installation) ~= "table" or installation.status ~= "complete"
        or installation.profile ~= "forever" or installation.foreverAnchorRevision == 1 then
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

-- MSUF's native Profiles page owns names and copy operations. Keep the Suite
-- and optional skin profile stores aligned with those same actions. Each
-- handler gets the source and target names MSUF passed (checked below) and
-- the skin engine when it is loaded.
local Lifecycle = {}

function Lifecycle.create(source, _, skin)
    if DB.HasProfile(source) or skin and skin.Database.GetProfile(source) then return false, "profile-exists" end
    if not DB.HasProfile(source) then DB.Create(source, false) end
    if skin and not skin.Database.GetProfile(source) then skin.Database.CreateProfile(source, false) end
    return true
end

function Lifecycle.reset(source, _, skin)
    if DB.HasProfile(source) then
        local profile = Suite.ProfileClients.Carry(DB.CreateFactoryProfile(), source)
        Suite.Suite.Normalize(profile)
        DB.StoreProfile(source, profile)
        if DB.GetActiveProfileName() == source then DB.Activate(source) end
    end
    if skin and skin.Defaults then
        local factory = skin.Database.CreateFactoryProfile and skin.Database.CreateFactoryProfile()
            or Suite.CopyValue(skin.Defaults)
        skin.Database.SetProfile(source, factory)
        if skin.Database.GetActiveProfileName() == source then skin.Database.SetActiveProfile(source) end
    end
    return true
end

function Lifecycle.copy(source, target, skin)
    if DB.HasProfile(target) or skin and skin.Database.GetProfile(target) then return false, "profile-exists" end
    if not DB.HasProfile(target) then
        -- An MSUF profile from before the Suite was installed has no Suite
        -- twin yet; its copy starts from the factory like a new profile.
        local ok, why
        if DB.HasProfile(source) then
            local original
            original, why = Suite.ProfileVariants.BaseProfile(source)
            if not original then return false, why end
            ok, why = DB.CreateFromProfile(target, original)
        else
            ok, why = DB.Create(target, false)
        end
        if not ok then return false, why end
    end
    if skin and not skin.Database.GetProfile(target) then
        local original = skin.Database.GetProfile(source)
        if original then skin.Database.SetProfile(target, Suite.CopyValue(original))
        else skin.Database.CreateProfile(target, false) end
    end
    return true
end

function Lifecycle.rename(source, target, skin)
    local original = Suite.RootDB.profiles[source]
    -- MSUF asks before it renames its own profile, so a Suite or skin profile
    -- that already has the new name is refused before anything moves, also
    -- when that store has no profile under the old name: no store keeps the
    -- old settings behind, and the renamed profile never activates another
    -- profile's. Older MSUF builds rename first and ignore the answer; they
    -- keep the previous best-effort move.
    if Suite.HostBridge.FrameProfile(source) and (DB.HasProfile(target) or skin and skin.Database.GetProfile(target)) then
        return false, "profile-exists"
    end
    if original and not DB.HasProfile(target) then
        DB.StoreProfile(target, original)
        Suite.RootDB.profiles[source] = nil
        DB.RenameRuntimeData(source, target)
        if DB.GetActiveProfileName() == source then
            -- The active profile keeps its settings under the new name,
            -- also when the activation below is refused.
            Suite.RootDB.activeProfile = target
            DB.Activate(target)
        end
    end
    if skin then
        local old = skin.Database.GetProfile(source)
        if old and not skin.Database.GetProfile(target) then
            skin.Database.SetProfile(target, Suite.CopyValue(old))
            if skin.Database.GetActiveProfileName() == source then skin.Database.SetActiveProfile(target) end
            skin.Database.DeleteProfile(source)
        end
    end
    return true
end

function Lifecycle.delete(source, _, skin)
    if DB.HasProfile(source) and DB.GetActiveProfileName() ~= source then DB.Delete(source) end
    if skin and skin.Database.GetProfile(source)
        and skin.Database.GetActiveProfileName() ~= source then skin.Database.DeleteProfile(source) end
    return true
end

-- The kinds that name a second profile.
local WITH_TARGET = { copy = true, rename = true }

-- A refusal names its reason; MSUF reports it.
function P.OnLifecycle(kind, source, target)
    -- Without its store (or inside its own import) the Suite has nothing to
    -- keep aligned: MSUF's change goes ahead, as without the Suite.
    if Suite.suppressProfileSync or not Suite.RootDB then return true end
    if Suite.IsCombatLocked() then return false, "combat" end
    local skin = SkinEngine()
    local handler = Lifecycle[kind]
    -- A rename names one new profile: an old name the Suite cannot store (an
    -- over-long name from older MSUF builds) has nothing here to move.
    if not handler or kind ~= "rename" and kind ~= "copy" and not DB.IsProfileName(source)
        or WITH_TARGET[kind] and not DB.IsProfileName(target) then
        return false, "invalid-profile-name"
    end
    local ok, reason = handler(source, target, skin)
    if ok and Suite.EquipmentProfiles then Suite.EquipmentProfiles.ProfileChanged(kind, source, target) end
    return ok, reason
end
Suite.OnMSUFProfileLifecycle = P.OnLifecycle

-- Classic MSUF has a transactional import into a new profile. Main MSUF has
-- its external (Wago pack) import instead: it validates the string and stores
-- it under a new profile name without touching the active profile, so the
-- switch happens only after the import succeeded.
local function CanImportFrames()
    return type(Suite.HostBridge.Profiles.Profiles_ImportIntoNewProfile) == "function"
        or type(Suite.HostBridge.Profiles.Profiles_ImportExternal) == "function"
end

local function ImportFramesIntoNewProfile(name, frames)
    return Suite.HostBridge.ImportFrameProfile(name, frames)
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
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or nil
    if not DB.IsProfileName(name) then return nil, "Enter a new profile name" end
    if DB.HasProfile(name) or Suite.HostBridge.FrameProfile(name) then
        return nil, "Profile name already exists"
    end
    return name
end

local function SwitchFrames(name)
    -- The host notifies the Suite during the switch but does not report what
    -- that callback did. The caller performs the Suite step explicitly.
    local previousSync = Suite.suppressProfileSync
    Suite.suppressProfileSync = true
    local ran, ok, reason = Dispatch(Finish, Suite.HostBridge.Profiles.SwitchProfile, name)
    Suite.suppressProfileSync = previousSync
    return ran and ok, reason
end

local function Restore(frames, modules, switchFrames)
    local changed = Suite.HostBridge.ActiveFrameProfileName() ~= frames
    local framesRestored, modulesRestored = true, true
    if changed then
        local ran, ok = Dispatch(Finish, switchFrames or Suite.HostBridge.Profiles.SwitchProfile, frames)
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
    local skin = SkinEngine()
    return skin, skin and skin.Database.GetActiveProfileName()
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

function P.Activate(name)
    local ready, reason = Ready()
    if not ready then return false, reason end
    if not DB.IsProfileName(name) or not DB.GetProfile(name) or not Suite.HostBridge.FrameProfile(name) then
        return false, "Choose a profile that exists in both parts of the suite"
    end
    local _, frames, modules = P.Active()
    local captured, skin, skinName = Dispatch(Finish, SkinSelection)
    if not captured then return false, "Profile switch failed" end
    local ran, ok, why = Dispatch(Finish, ActivateUnified, name)
    if ran and ok and Suite.HostBridge.ActiveFrameProfileName() == name and DB.GetActiveProfileName() == name then
        return true, name
    end
    local restored = Restore(frames, modules, SwitchFrames)
    local skinRestored = RestoreSkinSelection(skin, skinName)
    if not restored or not skinRestored then return false, "Profile switch failed; restore the previous profiles manually" end
    return false, why or "Profile switch failed"
end

-- options.characterBound: the caller's explicit choice to keep
-- character-bound settings (ProfileIO.lua); without it each module's own
-- export choice decides.
function P.Export(options)
    local ready, reason = Ready()
    if not ready then return nil, reason end
    local frames = Suite.HostBridge.Profiles.Profiles_ExportSelectionToString("all")
    if type(frames) ~= "string" then return nil, "Frame profile export failed" end
    local modules, why = IO.ExportProfile(nil, options)
    if not modules then return nil, why end
    local skin = SkinEngine()
    local skinText, skinReason
    if skin then
        skinText, skinReason = skin.ProfileIO.ExportProfile()
        if not skinText then return nil, skinReason end
    end
    local result = (skinText and "MSUFS3:" or P.prefix) .. frames .. "\n" .. modules
        .. (skinText and "\n" .. skinText or "")
    if #result > IO.maxExportBytes then return nil, "Suite profile is too large" end
    return result
end

-- Activates a stored Suite profile and publishes its skin profile. Activation
-- starts the profile's modules.
local function ActivateProfiles(name, skin, skinProfile)
    local ok, reason = DB.Activate(name, true)
    if ok and skinProfile then ok, reason = skin.Database.SetProfile(name, skinProfile) end
    if ok and skinProfile then ok, reason = skin.Database.SetActiveProfile(name) end
    return ok, reason
end

-- The steps after MSUF created the frame profile.
local function PublishCreated(name, profile, skin, skinProfile, screenHeight)
    if screenHeight and type(Suite.HostBridge.Profiles.SetCurrentProfileScreenReferenceHeight) == "function"
        and not Suite.HostBridge.Profiles.SetCurrentProfileScreenReferenceHeight(screenHeight) then
        return false, "Frame positions could not be adapted"
    end
    local ok, reason = DB.CreateFromProfile(name, profile)
    if not ok then return false, reason end
    return ActivateProfiles(name, skin, skinProfile)
end

-- finish (optional): the last step of the transaction, run once the new
-- profiles are active (the installer's UI scale, which belongs to the new
-- MSUF profile); a refusal (false, reason) or an error rolls everything back
-- like a refused import.
local function CommitFrameJob(_, job)
    local done, ok, reason = job:Step()
    if not done then return false, "Profile import failed" end
    return ok, reason
end

local function Create(name, frames, profile, skinProfile, screenHeight, finish, hostJob)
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
    -- Module settings have already been validated. MSUF validates its own
    -- payload before creating a frame profile and reports a refusal as
    -- false, reason. Neither import overwrites data. An error in any step is
    -- reported and rolled back like a refusal; profile sync always resumes.
    local previousSync = Suite.suppressProfileSync
    Suite.suppressProfileSync = true
    local finished, ok, reason = Dispatch(Finish, hostJob and CommitFrameJob or ImportFramesIntoNewProfile, name, hostJob or frames)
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
        IO.ReportNameplateImport()
        return true, name
    end
    if skin and previousSkin and skin.Database.GetProfile(previousSkin) then
        Dispatch(Finish, skin.Database.SetActiveProfile, previousSkin)
    end
    local profilesRestored = Restore(previousFrames, previousModules)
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

-- The active Suite profile as a new profile starts from it: its stored
-- settings without the variant overlay MSUF may have laid over them.
local function PrepareActive()
    local source, why = Suite.ProfileVariants.BaseProfile(DB.GetActiveProfileName())
    if not source then return nil, why end
    local profile, reason = IO.PrepareTable(source, false)
    if not profile then return nil, reason end
    profile.nameplateCVars = IO.NameplateSnapshot(source.nameplateCVars)
    profile.nameplateShared = IO.CaptureNameplateShared()
    local state = source.suite.moduleState
    for id, keys in pairs(DB.PROFILE_LAYOUT_STATE) do
        local original = state and state[id]
        if original then
            profile.suite.moduleState = profile.suite.moduleState or {}
            local layout = {}
            profile.suite.moduleState[id] = layout
            for i = 1, #keys do layout[keys[i]] = Suite.CopyValue(original[keys[i]]) end
        end
    end
    return profile
end

function P.SaveAs(name)
    local clean, reason = NewName(name)
    if not clean then return false, reason end
    local profile, why = PrepareActive()
    if not profile then return false, why end
    local frames = Suite.HostBridge.Profiles.Profiles_ExportSelectionToString("all")
    if type(frames) ~= "string" then return false, "Frame profile export failed" end
    local skin = SkinEngine()
    local skinProfile = skin and Suite.CopyValue(skin.Database.GetProfile(skin.Database.GetActiveProfileName()))
    if skin and not skinProfile then return false, "Skin profile unavailable" end
    return Create(clean, frames, profile, skinProfile)
end

-- Installer-owned factory data is already bundled and validated by the same
-- catalog as normal profiles. Keep its module values, including explicit
-- enabled choices, while MSUF's frame import remains transactional.
function P.InstallFactory(name, frames, modules, skinText, lookName, finish, options)
    local clean, reason = NewName(name)
    if not clean then return false, reason end
    if type(frames) ~= "string" or not frames:match("^MSUF[234]:") then
        return false, "Factory frame profile unavailable"
    end
    frames = Suite.HostBridge.StyleFrameFactory(frames, options and options.frameColors)
    if not frames then return false, "Factory frame profile unavailable" end
    local profile, why = IO.PrepareTable(modules, false)
    if not profile then return false, why end
    Suite.ProfileClients.Carry(DB.PrepareFactory(profile))
    local skin = SkinEngine()
    local skinProfile
    if skin then
        if type(skinText) == "string" then
            skinProfile, why = skin.ProfileIO.PrepareProfile(skinText)
        else
            skinProfile, why = SkinSnapshot(skin)
        end
        if not skinProfile then return false, why or "Skin profile unavailable" end
        if lookName and not StyleFactorySkin(skin, skinProfile, lookName, options) then
            return false, "Skin look unavailable"
        end
        if type(skinText) == "string" and not (options and options.preserveSkinLayout) then
            AdaptFactorySkin(skinProfile, lookName and profile.suite.modules or nil)
        end
    end
    local screenHeight = not lookName and Suite.ForeverFactoryScreenHeight or nil
    if options and options.screenHeight ~= nil then screenHeight = options.screenHeight end
    return Create(clean, frames, profile, skinProfile, screenHeight, finish)
end

-- Reusing frames normally updates only Suite and Skin. Explicit frame colors
-- are installed in a copy of the current layout through the same transaction
-- as a factory profile. finish: as for Create.
function P.InstallSuiteFactory(name, modules, skinText, lookName, finish, options)
    if not DB.IsProfileName(name) then return false, "MSUF profile unavailable" end
    if options and options.frameColors then
        local ready, why = Ready()
        if not ready then return false, why end
        local frames = Suite.HostBridge.Profiles.Profiles_ExportSelectionToString("all")
        local bundledSkin = Suite.Client.AddOnEnabled("MSUF_Suite_Skin") and skinText or nil
        return P.InstallFactory(options.colorProfileName, frames, modules, bundledSkin, lookName, finish, options)
    end
    local profile, reason = IO.PrepareTable(modules, false)
    if not profile then return false, reason end
    Suite.ProfileClients.Carry(DB.PrepareFactory(profile), name)
    local skinEnabled = Suite.Client.AddOnEnabled("MSUF_Suite_Skin")
    local skin, skinProfile
    if skinEnabled then
        skin = SkinEngine()
        if not skin then return false, "Skin engine unavailable" end
        skinProfile, reason = skin.ProfileIO.PrepareProfile(skinText)
        if not skinProfile then return false, reason or "Modern Skin profile unavailable" end
        if lookName and not StyleFactorySkin(skin, skinProfile, lookName, options) then
            return false, "Skin look unavailable"
        end
        if not (options and options.preserveSkinLayout) then AdaptFactorySkin(skinProfile, profile.suite.modules) end
    end
    local previousModules = Suite.RootDB.profiles[name]
    local previousActive = DB.GetActiveProfileName()
    local previousSkin = skin and skin.Database.GetProfile(name)
    previousSkin = previousSkin and Suite.CopyValue(previousSkin)
    local previousSkinActive = skin and skin.Database.GetActiveProfileName()
    local allowed,mutationReason=Suite.ProfileVariants.BeforeMutation(name)
    if not allowed then return false,mutationReason end
    DB.StoreProfile(name, profile)
    -- An error in any step is reported and rolled back like a refusal.
    local finished, ok, why = Dispatch(Finish, ActivateProfiles, name, skin, skinProfile)
    if finished and ok and finish then
        finished, ok, why = Dispatch(Finish, finish)
        ok = finished and ok == true
    end
    if finished and ok then return true, name end
    DB.StoreProfile(name, previousModules)
    if previousActive and DB.HasProfile(previousActive) then DB.Activate(previousActive) end
    if skin then
        if previousSkin then skin.Database.SetProfile(name, previousSkin)
        elseif skin.Database.GetProfile(name) then skin.Database.DeleteProfile(name) end
        if previousSkinActive and skin.Database.GetProfile(previousSkinActive) then
            skin.Database.SetActiveProfile(previousSkinActive)
        end
    end
    return false, why or "Modern profile could not be activated"
end

function P.ExportModule(id, options)
    if Suite.IsCombatLocked() then return nil, "Finish combat before exporting" end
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
