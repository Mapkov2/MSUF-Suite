local _, NS = ...

local Adapters = {
    definitions = {},
    order = {},
    status = {},
    waiting = {},
}
NS.Adapters = Adapters
local PLAYER_SPELLS_ADDON = "Blizzard_PlayerSpells"
local PROFESSIONS_ADDON = "Blizzard_Professions"
local PROFESSIONS_BOOK_ADDON = "Blizzard_ProfessionsBook"
local TrackMenuMotion, ReleaseMenuMotion = function() end, function() end
function Adapters.SetMenuMotionProvider(track, release) TrackMenuMotion, ReleaseMenuMotion = track, release end
local TrackCatalogFocus, StopCatalogFocus = function() end, function() end
function Adapters.SetWindowFocusDiscovery(discover, stop) TrackCatalogFocus, StopCatalogFocus = discover, stop end

local externalAdapters = {}

local function IsValidDefinition(definition)
    return type(definition) == "table" and type(definition.id) == "string"
        and type(definition.resolve) == "function"
end

function Adapters.Register(definition, external)
    if not IsValidDefinition(definition) or Adapters.definitions[definition.id] then
        return false
    end
    Adapters.definitions[definition.id] = definition
    if external then externalAdapters[definition.id] = true end
    Adapters.order[#Adapters.order + 1] = definition.id
    return true
end

function Adapters.Replace(definition)
    if not IsValidDefinition(definition) then
        return false
    end
    if not Adapters.definitions[definition.id] then
        return Adapters.Register(definition)
    end
    Adapters.definitions[definition.id] = definition
    return true
end

local function LoadNativeWindow(addon, attempts)
    if attempts and attempts[addon] then return true end
    if NS.IsCombatLocked() then return false end
    if not NS.Client.IsAddOnLoaded(addon) and NS.Client.HasAddOn(addon) ~= false then
        if attempts then attempts[addon] = true end
        NS.Safety.Dispatch(C_AddOns.LoadAddOn, addon)
    end
    return true
end

local function ScheduleLoadOnDemand(definition)
    local id = definition.id
    local addon = definition.loadAddon
    if not addon or NS.Client.HasAddOn(addon) == false then
        return false
    end
    if Adapters.waiting[id] then
        return true
    end
    -- EventUtil invokes its callback synchronously when the addon is already
    -- loaded. If a Blizzard build has loaded the addon but omitted/renamed the
    -- expected root, rescheduling from that callback would recurse forever.
    if NS.Client.IsAddOnLoaded(addon) then
        return false
    end

    Adapters.waiting[id] = true
    EventUtil.ContinueOnAddOnLoaded(addon, function()
        Adapters.waiting[id] = nil
        Adapters.Apply(id)
    end)
    return true
end

-- Definitions can come from other addons (API v1 RegisterAdapter), so their
-- callbacks run through Safety.Dispatch: a failing adapter is reported and the
-- other adapters still apply. The leading true tells a finished call from an
-- error, which returns nothing.
local function Finish(callback, ...)
    return true, callback(...)
end

local function RunCallback(callback, frame, id)
    local finished, first, second = NS.Safety.Dispatch(Finish, callback, frame, id)
    if not finished then return false, "error" end
    return first, second
end

local function DisableDefinition(definition, frame)
    local id = definition.id
    ReleaseMenuMotion(id)
    NS.WindowControls.DisableOwner(id)
    if type(definition.disable) == "function" then
        local disabled, reason = RunCallback(definition.disable, frame, id)
        if disabled == false then
            return false, reason or "disable-failed"
        end
        return true
    end
    NS.Cosmetics.RestoreOwner(id)
    if frame then
        NS.Surface.SetVisible(frame, false)
    end
    return true
end

local function DefinitionEnabled(definition)
    if NS.DB.blizzardWindowsEnabled == false and not externalAdapters[definition.id]
        and not (definition.id == "microMenu" and NS.DB.icons.microMenu.keepWithBlizzardWindows == true) then return false end
    local configured = NS.DB.skins[definition.id]
    if configured == nil then
        return definition.defaultEnabled ~= false
    end
    return configured == true
end

-- A Suite module that replaces this adapter's surface keeps it while it runs
-- (Core/SuiteOwnership.lua).
local function SuiteOwned(definition)
    return definition.suiteSurface ~= nil and NS.SuiteOwnership.Owns(definition.suiteSurface)
end

-- Returns false with a status when the definition could not be applied.
local function RunDefinition(definition, frame)
    local id = definition.id
    if type(definition.apply) == "function" then
        local applied, reason = RunCallback(definition.apply, frame, id)
        if applied == false then
            return false, reason or "failed"
        end
        return true, reason == "partial" and "partial" or "applied"
    end

    local surface, reason = NS.Surface.Attach(frame, { role = "shell", inset = definition.inset or 0 })
    if not surface then
        return false, reason or "failed"
    end
    if type(definition.fade) == "function" then
        RunCallback(definition.fade, frame, id)
    end
    NS.Surface.SetVisible(frame, true)
    return true, "applied"
end

local focusRoots = {
    colorPicker = "ColorPickerFrame", settings = "SettingsPanel", addonList = "AddonList",
    gameMenu = "GameMenuFrame", worldMap = "WorldMapFrame", playerSpells = "PlayerSpellsFrame",
    encounterJournal = "EncounterJournal", communities = "CommunitiesFrame",
}

local combatWindowPreparationReady = false
local combatWindowLoadAttempts = {}

local function DeferCombatWindowPreparation()
    NS.CombatGate.RunOrDefer("adapters:prepare-combat-windows", Adapters.PrepareCombatWindows)
end

local function LoadNativeWindowOnce(addon)
    -- A native ADDON_LOADED callback can put us in combat before the next
    -- window. Retry through the same job without spending that load attempt.
    if not LoadNativeWindow(addon, combatWindowLoadAttempts) then DeferCombatWindowPreparation() end
end

local function CanPrepareProfessions()
    local status = Adapters.status.blizzardWindows
    return status and (status.state == "applied" or status.state == "partial") and NS.DB.enabled
        and DefinitionEnabled(Adapters.definitions.blizzardWindows) and NS.GenericWindows.IsCategoryEnabled("profession")
end

local function PrepareProfessions()
    LoadNativeWindowOnce(PROFESSIONS_ADDON)
    -- Forever embeds the book in ProfessionsFrame. Its Blizzard_ProfessionsBook
    -- dependency provides templates only; Retail has a separate window.
    if not NS.Client.isForever then LoadNativeWindowOnce(PROFESSIONS_BOOK_ADDON) end
end

-- Prepare exact enabled combat windows after login, while still hidden.
-- Their native ADDON_LOADED callbacks own the actual apply.
function Adapters.PrepareCombatWindows()
    combatWindowPreparationReady = true
    local definition = Adapters.definitions.playerSpells
    local spells = Adapters.waiting.playerSpells and NS.DB.enabled and DefinitionEnabled(definition)
        and definition.loadAddon == PLAYER_SPELLS_ADDON
    local professions = CanPrepareProfessions()
    if not spells and not professions then return end
    if NS.IsCombatLocked() then
        DeferCombatWindowPreparation()
        return
    end
    if spells then LoadNativeWindowOnce(PLAYER_SPELLS_ADDON) end
    if professions then PrepareProfessions() end
end

-- The categories (NS.DB.skinCategories) the window parts were last applied
-- with, in or out of combat. A part only skips a category that is off: when a
-- new profile or an Undo turned one off, the parts let go of their windows
-- before the next apply, as they do for the category's own switch.
local appliedCategories
local function CategoryTurnedOff()
    local current = NS.DB.skinCategories
    if not appliedCategories or appliedCategories == current then return false end
    for category, enabled in pairs(appliedCategories) do
        if enabled and current[category] == false then return true end
    end
    return false
end

local RefreshDefinition

local function ApplyDefinition(definition)
    local id = definition.id
    local enabled = NS.DB.enabled and DefinitionEnabled(definition)
    if id == "blizzardWindows" then
        if not enabled then StopCatalogFocus()
        elseif CategoryTurnedOff() then return RefreshDefinition(definition)
        else TrackCatalogFocus(true, focusRoots) end
    end
    if not enabled or SuiteOwned(definition) then
        local previous = Adapters.status[id]
        local frame = previous and previous.frame
        local disabled, reason = DisableDefinition(definition, frame)
        Adapters.status[id] = {
            state = disabled and "disabled" or (reason or "disable-failed"),
            frame = frame,
        }
        return false
    end

    local frame = RunCallback(definition.resolve)
    if not frame then
        local waiting = ScheduleLoadOnDemand(definition)
        Adapters.status[id] = { state = waiting and "waiting" or "missing" }
        if waiting and id == "playerSpells" and combatWindowPreparationReady
            and definition.loadAddon == PLAYER_SPELLS_ADDON then
            LoadNativeWindowOnce(PLAYER_SPELLS_ADDON)
            return Adapters.status[id].state == "applied"
        end
        return false
    end
    NS.WindowControls.TrackFocus(frame, id)
    if not NS.Safety.CanDecorate(frame, definition.allowImplicitProtected) then
        Adapters.status[id] = { state = "protected", frame = frame }
        return false
    end

    local applied, state = RunDefinition(definition, frame)
    Adapters.status[id] = { state = state, frame = frame }
    if not applied then
        return false
    end
    if definition.trackIconTree == true then
        NS.Checkmarks.TrackControlTree(frame, id, definition.iconTreeOptions)
    end
    if definition.menuMotion ~= false then
        TrackMenuMotion(frame, id, false, id ~= "colorPicker")
    end
    NS.WindowControls.Attach(frame, id)
    if id == "blizzardWindows" and combatWindowPreparationReady and CanPrepareProfessions() then PrepareProfessions() end
    return true
end

RefreshDefinition = function(definition)
    local id = definition.id
    local previous = Adapters.status[id]
    local frame = previous and previous.frame
    local disabled, reason = DisableDefinition(definition, frame)
    if not disabled then
        Adapters.status[id] = { state = reason or "disable-failed", frame = frame }
        return false
    end
    return ApplyDefinition(definition)
end

-- The whole apply of one adapter, including the icon tree and window
-- controls after its own callbacks, is one boundary: an error is reported,
-- the adapter reads "error" and the next adapter still applies.
local function RunIsolated(operation, definition)
    local finished, result = NS.Safety.Dispatch(Finish, operation, definition)
    if finished then return result end
    local previous = Adapters.status[definition.id]
    Adapters.status[definition.id] = { state = "error", frame = previous and previous.frame }
    return false
end


local function TrackCombatFocus(definition)
    if definition and definition.id == "blizzardWindows" then
        local enabled = NS.DB.enabled and DefinitionEnabled(definition)
        TrackCatalogFocus(enabled, focusRoots)
        if enabled and NS.Client.isForever then NS.Safety.Dispatch(NS.ForeverLegacyTree.Apply) end
        return
    end
    local root = definition and focusRoots[definition.id]
    if root and NS.DB.enabled and DefinitionEnabled(definition) then
        local frame = NS.Safety.Field(_G, root)
        if definition.id ~= "playerSpells" and NS.Safety.Read(frame, "IsShown") == true then
            NS.WindowControls.Attach(frame, definition.id)
        else
            NS.WindowControls.TrackFocus(frame, definition.id)
        end
        if not frame then ScheduleLoadOnDemand(definition) end
        if definition.id == "colorPicker" then NS.WindowControls.TrackFocus(NS.Safety.Field(_G, "OpacityFrame"), definition.id) end
    end
end

local RunPart

local function ApplyRetailGroupFinder(owner)
    if not NS.Client.isForever and NS.GenericWindows.IsCategoryEnabled("group") then
        return RunPart("CommonArt", "Apply", owner)
    end
    return true
end

local function AttachCombatWindow(definition)
    if definition and definition.id == "playerSpells" and NS.DB.enabled and DefinitionEnabled(definition) then
        local frame = NS.Safety.Field(_G, "PlayerSpellsFrame")
        if frame then NS.PlayerSpellsSkin.AttachWindowControls(frame, definition.id) end
    elseif definition and definition.id == "worldMap" and NS.DB.enabled and DefinitionEnabled(definition) then
        NS.WorldMapSkin.AttachCombatQuestLog(NS.Safety.Field(_G, "WorldMapFrame"), definition.id)
    elseif definition and definition.id == "blizzardWindows" and NS.DB.enabled and DefinitionEnabled(definition) then
        appliedCategories = NS.DB.skinCategories
        ApplyRetailGroupFinder(definition.id)
        RunPart("GenericWindows", "PrepareInteractionWindows", definition.id)
        if NS.GenericWindows.IsCategoryEnabled("social") then RunPart("SocialUISkin", "Apply", definition.id) end
    end
end

function Adapters.Apply(id)
    local definition = Adapters.definitions[id]
    if not definition then
        return false
    end
    if NS.IsCombatLocked() then
        TrackCombatFocus(definition)
        AttachCombatWindow(definition)
        NS.CombatGate.RunOrDefer("adapter:" .. id, function() RunIsolated(ApplyDefinition, definition) end)
        return false
    end
    return RunIsolated(ApplyDefinition, definition)
end

-- Load only these enabled windows in Forever's unlocked combat-reload
-- startup. Their native UI stays closed while the login pass prepares it.
function Adapters.PrepareReloadWindows()
    if not NS.Client.isForever or not NS.DB.enabled or NS.IsCombatLocked() then return end
    if DefinitionEnabled(Adapters.definitions.playerSpells) then
        LoadNativeWindow(PLAYER_SPELLS_ADDON)
    end
    if not DefinitionEnabled(Adapters.definitions.blizzardWindows) then return end
    if NS.GenericWindows.IsCategoryEnabled("profession") then
        LoadNativeWindow(PROFESSIONS_ADDON)
    end
    -- Blizzard owns the secure Group Finder load. ForeverGroupFinder
    -- applies its skin when the native ADDON_LOADED event arrives.
end

function Adapters.ApplyAll()
    if NS.IsCombatLocked() then
        for id in pairs(focusRoots) do TrackCombatFocus(Adapters.definitions[id]) end
        TrackCombatFocus(Adapters.definitions.blizzardWindows)
        AttachCombatWindow(Adapters.definitions.blizzardWindows)
        AttachCombatWindow(Adapters.definitions.playerSpells)
        AttachCombatWindow(Adapters.definitions.worldMap)
        NS.CombatGate.RunOrDefer("adapters:all", Adapters.ApplyAll)
        return false
    end
    for index = 1, #Adapters.order do
        RunIsolated(ApplyDefinition, Adapters.definitions[Adapters.order[index]])
    end
    return true
end

function Adapters.Refresh(id)
    local definition = Adapters.definitions[id]
    if not definition then return false end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("adapter-refresh:" .. id, function() Adapters.Refresh(id) end)
        return false
    end
    return RunIsolated(RefreshDefinition, definition)
end

function Adapters.SetEnabled(id, enabled)
    local definition = Adapters.definitions[id]
    if NS.IsCombatLocked() or not definition then
        return false
    end
    NS.DB.skins[id] = enabled == true
    RunIsolated(ApplyDefinition, definition)
    NS.Registry.NotifyListeners("adapter", id)
    return true
end

-- Each stage is its own boundary: a stage that raises is reported and the
-- later stages still apply (or release) the skin and notify the listeners.
local function ApplySwitch(key)
    local dispatch = NS.Safety.Dispatch
    dispatch(NS.BlizzardYellow.Apply)
    dispatch(NS.Checkmarks.Apply)
    dispatch(NS.Typography.ApplyConfigured)
    dispatch(Adapters.ApplyAll)
    dispatch(NS.Registry.RefreshAll)
    NS.Registry.NotifyListeners("adapter", key)
    return true
end

function Adapters.SetMasterEnabled(enabled)
    if NS.IsCombatLocked() then return false end
    NS.DB.enabled = enabled == true
    return ApplySwitch("master")
end

function Adapters.SetBlizzardWindowsEnabled(enabled)
    if NS.IsCombatLocked() then return false end
    NS.DB.blizzardWindowsEnabled = enabled == true
    return ApplySwitch("blizzardWindowsEnabled")
end

function Adapters.GetDefinitions()
    return Adapters.order, Adapters.definitions
end

function Adapters.GetStatus(id)
    local status = Adapters.status[id]
    return status and status.state or "pending"
end

-- Sub-skins of the Blizzard window adapter, applied in this order after the
-- generic catalog. A failure whose reason is `tolerated` (combat deferral, a
-- pending load-on-demand addon) still counts as applied; any other failure,
-- including a part that raised, reports the adapter as "partial". `category`
-- gates a part on its catalog category; skipped parts count as applied.
local COMBAT_OR_WAITING = { combat = true, waiting = true }
local COMBAT_ONLY = { combat = true }
local windowParts = {
    { module = "DeepWindows", tolerated = COMBAT_OR_WAITING },
    { module = "SemanticHUD", tolerated = COMBAT_OR_WAITING },
    { module = "SharedChrome", tolerated = COMBAT_OR_WAITING },
    { module = "UIPanelButtons", tolerated = COMBAT_ONLY },
    { module = "CommonMenus", tolerated = COMBAT_ONLY },
    { module = "Commerce", tolerated = COMBAT_OR_WAITING },
    { module = "CharacterPanel", tolerated = COMBAT_OR_WAITING, category = "character" },
    { module = "InspectPanel", tolerated = COMBAT_OR_WAITING, category = "character" },
    { module = "SocialUISkin", tolerated = COMBAT_OR_WAITING, category = "social" },
    { module = "MajorWindows", tolerated = COMBAT_OR_WAITING },
    { module = "LegacyWindows", tolerated = COMBAT_OR_WAITING },
    { module = "ForeverGroupFinder", tolerated = COMBAT_ONLY },
    { module = "ForeverLegacyTree", tolerated = COMBAT_OR_WAITING },
}

-- The same parts in their release order; the generic catalog goes last.
local windowPartsDisableOrder = {
    "UIPanelButtons", "SharedChrome", "Commerce", "CommonArt", "ForeverGroupFinder",
    "CommonMenus", "SocialUISkin", "CharacterPanel", "InspectPanel", "LegacyWindows",
    "MajorWindows", "SemanticHUD", "DeepWindows", "ForeverLegacyTree",
}

local function PartEnabled(part)
    return not part.category or NS.GenericWindows.IsCategoryEnabled(part.category)
end

-- Calls NS[moduleName][method](owner). Every part module loads before this
-- file (TOC order).
local function CallPart(moduleName, method, owner)
    return NS[moduleName][method](owner)
end

-- Each part, including the lookup of its module, is its own boundary: a
-- part that raises is reported (nil, "error") and the other parts still
-- apply or release.
RunPart = function(moduleName, method, owner)
    local finished, first, second = NS.Safety.Dispatch(Finish, CallPart, moduleName, method, owner)
    if not finished then return nil, "error" end
    return first, second
end

-- Like RunPart, for a release: true when the part finished it. A part that
-- refuses in combat still holds its skin, so it is not counted as released
-- (false, "combat") and its release runs again once combat ends.
local function ReleasePart(moduleName, owner)
    local finished, released, reason = NS.Safety.Dispatch(Finish, CallPart, moduleName, "Disable", owner)
    if finished and released == false and reason == "combat" and NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("window-part-release:" .. moduleName .. ":" .. tostring(owner), function()
            ReleasePart(moduleName, owner)
        end)
        return false, "combat"
    end
    return finished == true
end

-- True when a part failed for a reason its entry does not tolerate.
local function ApplyWindowParts(owner)
    local partial = false
    for index = 1, #windowParts do
        local part = windowParts[index]
        if PartEnabled(part) then
            local applied, reason = RunPart(part.module, "Apply", owner)
            if not applied and not part.tolerated[reason] then
                partial = true
            end
        end
    end
    return partial
end

-- failed: a part raised while it released its skin; combat: a part refused
-- in combat and releases once combat ends.
local function DisableWindowParts(owner)
    local failed, combat = false, false
    for index = 1, #windowPartsDisableOrder do
        local released, reason = ReleasePart(windowPartsDisableOrder[index], owner)
        if not released and reason == "combat" then
            combat = true
        elseif not released then
            failed = true
        end
    end
    return failed, combat
end

Adapters.Register({
    id = "blizzardWindows",
    menuMotion = false,
    labelKey = "SKIN_BLIZZARD_WINDOWS",
    resolve = function() return NS.BlizzardCatalog end,
    apply = function(_, owner)
        appliedCategories = NS.DB.skinCategories
        -- Arm the precise Retail pass before walking the full catalog.
        local finderApplied, finderReason = ApplyRetailGroupFinder(owner)
        local genericApplied, genericReason = RunPart("GenericWindows", "ApplyAll", owner)
        if NS.GenericWindows.IsCategoryEnabled("tutorial") then
            NS.Safety.Dispatch(NS.TutorialPointers.Enable)
        else
            NS.Safety.Dispatch(NS.TutorialPointers.Disable)
        end
        if NS.GenericWindows.IsCategoryEnabled("character") then
            RunPart("MacroWindow", "Start", owner)
        end
        if not genericApplied then
            return false, genericReason
        end
        if ApplyWindowParts(owner) or (not finderApplied and not COMBAT_OR_WAITING[finderReason]) then
            return true, "partial"
        end
        return true, genericReason
    end,
    disable = function(_, owner)
        appliedCategories = nil
        local failed, combat = DisableWindowParts(owner)
        NS.Safety.Dispatch(NS.TutorialPointers.Disable)
        local finished, disabled, reason = NS.Safety.Dispatch(Finish, CallPart, "GenericWindows", "Disable", owner)
        if failed or not finished then
            return false, "error"
        end
        if combat then return false, "combat" end
        return disabled, reason
    end,
})

local colorPickerMode = { role = "popup", fadeOnly = true, primarySection = "Footer", primaryButton = "OkayButton" }
Adapters.Register({
    id = "colorPicker",
    labelKey = "SKIN_COLOR_PICKER",
    resolve = function() return _G.ColorPickerFrame end,
    apply = function(frame, owner)
        -- OpacityFrame ships in the same addon (ColorPickerFrame.xml).
        local applied, reason = NS.GenericWindows.ApplyFrame(frame, owner, colorPickerMode)
        NS.GenericWindows.ApplyFrame(_G.OpacityFrame, owner, "dialog")
        return applied, reason
    end,
    disable = function(_, owner)
        return NS.GenericWindows.Disable(owner)
    end,
})

Adapters.Register({
    id = "settings",
    labelKey = "SKIN_SETTINGS",
    resolve = function() return _G.SettingsPanel end,
    apply = function(frame, owner)
        local applied, reason = NS.GenericWindows.ApplyFrame(frame, owner, "window")
        if applied then
            NS.Checkmarks.TrackSettingsCategories(frame.CategoryList, owner, frame)
        end
        return applied, reason
    end,
    disable = function(_, owner)
        return NS.GenericWindows.Disable(owner)
    end,
})

Adapters.Register({
    id = "addonList",
    labelKey = "SKIN_ADDON_LIST",
    resolve = function() return _G.AddonList end,
    -- AddonDialog is glue-only: AddonList's OnLoad clears it in game.
    apply = function(frame, owner)
        local applied, reason = NS.GenericWindows.ApplyFrame(frame, owner, "window")
        if applied then NS.AddonListMotion.Attach(frame, owner) end
        return applied, reason
    end,
    disable = function(_, owner)
        NS.AddonListMotion.DisableOwner(owner)
        return NS.GenericWindows.Disable(owner)
    end,
})

Adapters.Register({
    id = "gameMenu",
    labelKey = "SKIN_GAME_MENU",
    resolve = function() return _G.GameMenuFrame end,
    apply = function(frame, owner)
        return NS.GameMenuSkin.Apply(frame, owner)
    end,
    disable = function(frame, owner)
        return NS.GameMenuSkin.Disable(frame, owner)
    end,
})

Adapters.Register({
    id = "worldMap",
    labelKey = "SKIN_WORLD_MAP",
    -- WorldMapSkin registers the quest log separately from the map canvas.
    menuMotion = false,
    allowImplicitProtected = true,
    trackIconTree = true,
    resolve = function() return _G.WorldMapFrame end,
    apply = function(frame, owner)
        return NS.WorldMapSkin.Apply(frame, owner)
    end,
    disable = function(frame, owner)
        return NS.WorldMapSkin.Disable(frame, owner)
    end,
})

Adapters.Register({
    id = "playerSpells",
    labelKey = "SKIN_PLAYER_SPELLS",
    loadAddon = PLAYER_SPELLS_ADDON,
    allowImplicitProtected = true,
    trackIconTree = true,
    resolve = function() return _G.PlayerSpellsFrame end,
    apply = function(frame, owner)
        return NS.PlayerSpellsSkin.Apply(frame, owner)
    end,
    disable = function(frame, owner)
        return NS.PlayerSpellsSkin.Disable(frame, owner)
    end,
})

Adapters.Register({
    id = "encounterJournal",
    labelKey = "SKIN_ENCOUNTER_JOURNAL",
    loadAddon = "Blizzard_EncounterJournal",
    allowImplicitProtected = true,
    trackIconTree = true,
    resolve = function() return _G.EncounterJournal end,
    apply = function(frame, owner)
        return NS.EncounterJournalSkin.Apply(frame, owner)
    end,
    disable = function(frame, owner)
        return NS.EncounterJournalSkin.Disable(frame, owner)
    end,
})

Adapters.Register({
    id = "chatFrames",
    menuMotion = false,
    labelKey = "SKIN_CHAT_FRAMES",
    allowImplicitProtected = true,
    resolve = function() return _G.ChatFrame1 end,
    apply = function(frame, owner)
        return NS.ChatFramesSkin.Apply(frame, owner)
    end,
    disable = function(frame, owner)
        return NS.ChatFramesSkin.Disable(frame, owner)
    end,
})

Adapters.Register({
    id = "damageMeter",
    menuMotion = false,
    labelKey = "SKIN_DAMAGE_METER",
    -- The Suite damage meter turns Blizzard's meter off while it runs.
    suiteSurface = "damageMeter",
    allowImplicitProtected = true,
    trackIconTree = true,
    iconTreeOptions = {
        buttonScope = function(owner)
            return NS.DamageMeterSkin.iconTreeOptions.buttonScope(owner)
        end,
    },
    resolve = function() return _G.DamageMeter end,
    apply = function(frame, owner)
        return NS.DamageMeterSkin.Apply(frame, owner)
    end,
    disable = function(frame, owner)
        return NS.DamageMeterSkin.Disable(frame, owner)
    end,
})

Adapters.Register({
    id = "editMode",
    labelKey = "SKIN_EDIT_MODE",
    allowImplicitProtected = true,
    trackIconTree = true,
    resolve = function() return _G.EditModeManagerFrame end,
    apply = function(frame, owner)
        return NS.EditModeSkin.Apply(frame, owner)
    end,
    disable = function(frame, owner)
        return NS.EditModeSkin.Disable(frame, owner)
    end,
})

Adapters.Register({
    id = "communities",
    labelKey = "SKIN_COMMUNITIES",
    loadAddon = "Blizzard_Communities",
    allowImplicitProtected = true,
    trackIconTree = true,
    resolve = function() return _G.CommunitiesFrame end,
    apply = function(frame, owner)
        return NS.CommunitiesSkin.Apply(frame, owner)
    end,
    disable = function(frame, owner)
        return NS.CommunitiesSkin.Disable(frame, owner)
    end,
})

Adapters.Register({
    id = "microMenu",
    menuMotion = false,
    labelKey = "SKIN_MICRO_MENU",
    loadAddon = "Blizzard_MicroMenu",
    allowImplicitProtected = true,
    resolve = function() return _G.MicroMenu end,
    apply = function(frame, owner)
        return NS.MicroMenuSkin.Apply(frame, owner)
    end,
    disable = function(frame, owner)
        return NS.MicroMenuSkin.Disable(frame, owner)
    end,
})
