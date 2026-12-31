local _, NS = ...
-- Every Core/Catalog file has loaded before this one (see the TOC order).
NS.FinalizeCatalog()
local S = { states = {}, instances = {}, catalog = NS.SuiteCatalog, order = NS.SuiteOrder, started = false }
NS.Suite = S
-- HostBridgeMenu attaches the optional menu history adapter at load time.
function NS.ExternalWrite(callback, ...) return callback(...) end

S.ApplyHUDLayer = NS.ApplyHUDLayer
S.ApplyOwnedLayer = NS.ApplyOwnedLayer
S.LayerOrigin = NS.LayerOrigin
S.OwnedElementLevel = NS.OwnedElementLevel
S.ApplyOwnedChildLayer = NS.ApplyOwnedChildLayer
local pending, pendingFrame, pendingListening = {}, nil, false
local RUNTIME_ADDON = "MSUF_Suite_Modules"
-- Code that must not stop its caller runs isolated (NS.Dispatch): an error
-- reaches the client error handler and the caller goes on.
local Dispatch, Finish = NS.Dispatch, NS.Finish
for i = 1, #S.order do S.states[S.order[i]] = { active = false } end

------------------------------------------------------------------ setting rules
local function ValidText(rule, value)
    return #value <= rule.maxLength
        and not ((rule.spells or rule.items or rule.ids) and value:find("[^%d%s,]"))
        and not (rule.color and not (rule.inheritColor and value == "") and (#value ~= 6 or value:find("[^%x]")))
end
local Finite, IsSecret = NS.Finite, NS.IsSecret
local max, min, floor = math.max, math.min, math.floor
local RuleSchema, rawget = NS.RuleSchema, rawget
local function CheckedValue(rule, value, schema)
    if not rule then return nil, "Invalid setting" end
    schema = schema or RuleSchema(rule)
    local kind = type(value)
    if kind ~= type(schema.default) then return nil, "Invalid setting" end
    -- Guard all payloads before text checks, arithmetic or custom copies.
    if IsSecret(value) then return nil, kind == "number" and "Invalid number" or "Invalid setting" end
    if kind == "number" then
        if value - value ~= 0 then return nil, "Invalid number" end
        local upper = rule ~= schema and rawget(rule, "max") or schema.max
        value = max(schema.min, min(upper, value))
        return (schema.choices or schema.step == 1) and floor(value) or value
    end
    if kind == "string" and not ValidText(schema, value) then return nil, "Invalid setting text" end
    if schema.copy then return schema.copy(value) end
    return value
end
S.CheckProfileValue = CheckedValue
local function RepairedValue(rule, value)
    local schema, kind = RuleSchema(rule), type(value)
    if kind ~= type(schema.default) then value, kind = rule.default, type(schema.default) end
    if schema.copy then return schema.copy(value) end
    if kind == "number" then
        if not Finite(value) then value = rule.default end
        value = max(schema.min, min(rawget(rule, "max") or schema.max, value))
        return (schema.choices or schema.step == 1) and floor(value) or value
    end
    if kind == "string" then
        if #value > schema.maxLength then
            local edge = schema.maxLength + 1
            while edge > 1 and value:byte(edge) >= 128 and value:byte(edge) < 192 do edge = edge - 1 end
            value = value:sub(1, edge - 1)
        end
        if not ValidText(schema, value) then value = rule.default end
    end
    return value
end
------------------------------------------------------------------ saved data upgrades
-- Append migrations in order. Never reorder or remove a step. ProfileIO preserves suite.revision across copies,
-- exports and imports so each step runs once. Older profiles use a flag per completed step.
-- Idempotent repairs fill missing settings at every normalization.
local Steps = NS.SuiteMigrationSteps
local EnsureModule = Steps.EnsureModule
-- legacy: flag key of profiles saved before suite.revision; done: flag value
-- that marked the step as applied. forever: step applies only on WoW Forever.
local MIGRATIONS = {
    { run = Steps.ObjectivesTransparent, legacy = "objectivesTransparentRevision" },
    { run = Steps.HudTypography, legacy = "hudTypographyRevision" },
    { run = Steps.ExperienceBarTop, legacy = "xpTopRevision" },
    { run = Steps.ActionBarsCustomLook, legacy = "actionBarLookRevision" },
    { run = Steps.BagsCustomLook, legacy = "bagsLookRevision" },
    { run = Steps.LookRenumbering, legacy = "lookPresetRevision" },
    { run = Steps.ForeverHud, legacy = "foreverHudRevision", forever = true },
    { run = Steps.ForeverActionBars, legacy = "actionBarsDefaultRevision", done = 2, forever = true },
    { run = Steps.ForeverLayout, legacy = "layoutRevision", done = 2, forever = true },
    { run = Steps.ForeverPalette, legacy = "paletteRevision", forever = true },
    { run = Steps.JundiesNameplateSize },
    { run = Steps.JundiesNameplateMarkers },
    { run = Steps.NameplateCastVisibility },
    { run = Steps.JundiesNameplatePalette },
    { run = Steps.NameplateNativeCastOpacity },
    { run = Steps.FriendlyPlayerDisplay },
    { run = NS.CenterDefaultDataTexts },
    { run = NS.MigrateMinimapSpecialization },
    { run = NS.MigrateLootContainersWarbound },
    { run = NS.MigrateBagsInventoryView },
    { run = NS.MoveRunRecordsToCharacter },
    { run = Steps.RecordModuleLooks },
    { run = Steps.CooldownSpecLayouts },
    { run = Steps.ChatComfort },
    { run = NS.MigrateCharacterPanelMode },
    { run = Steps.NameplateAuraContainers },
    { run = Steps.NameplateTypeSettings },
    { run = Steps.NameplateSkinSwitches },
    { run = Steps.NameplateEnableVisibility },
    { run = Steps.NameplateTextIndicators },
    { run = Steps.NameplateBarsOverride },
    { run = Steps.NameplateOutlineOff },
    { run = Steps.BagsDefaultBorder },
    { run = Steps.FloatingXP },
    { run = Steps.NameplateHighlightPatterns },
    { run = Steps.NameplatePerType },
    { run = Steps.MinimapLocationChoice },
    { run = Steps.NameplateAggroLook },
    { run = Steps.NameplateAuraMaster },
    { run = Steps.NameplateFriendlyArrows },
    { run = Steps.ActionBarTriggerPages },
    { run = Steps.NameplatePaletteRecord },
    { run = Steps.NexusHeader },
    { run = NS.MigrateGlowBagBar },
    { run = NS.MigrateNeutralClassResource },
    { run = NS.MigrateCooldownZoom },
    { run = NS.MigrateFloatingOwnHits },
    { run = NS.MigrateShapeStrengths },
    { run = NS.MigrateBlizzardBars },
    { run = NS.MigrateDataTextPlacePadding },
    { run = NS.MigrateTooltipVisibility },
}
S.MigrationRevision = #MIGRATIONS
local REPAIRS = {
    Steps.AnnouncementsAnchor, Steps.AnnouncementsFactory, Steps.DataTextsBagButtons, Steps.BagsBarVisibility, Steps.SkyridingColors,
    Steps.ObjectivesCollapseState, Steps.BlizzardRaidTracker, NS.NameplateStyle.RepairGeometry, NS.SuiteLooks.RecordPalettes,
}
-- The migration revision a copy of this suite table must keep (nil for a
-- table from before suite.revision) and the legacy flags it still carries:
-- all of them before suite.revision, those of the steps after its revision
-- when a legacy migration stopped at a step.
function S.MigrationState(db)
    if type(db) ~= "table" then return nil end
    local flags
    for _, step in ipairs(MIGRATIONS) do
        local value = step.legacy and db[step.legacy]
        if type(value) == "number" then
            flags = flags or {}
            flags[step.legacy] = value
        end
    end
    local revision = db.revision
    if type(revision) == "number" and revision == revision and revision >= 0 then
        return math.floor(revision), flags
    end
    return nil, flags
end
-- True when the step's legacy flag marks it as applied.
local function LegacyDone(db, step)
    return step.legacy ~= nil and (tonumber(db[step.legacy]) or 0) >= (step.done or 1)
end
local function StepPending(db, revision, index, step)
    if step.forever and not NS.Client.isForever then return false end
    if revision and index <= revision then return false end
    return not LegacyDone(db, step)
end
-- A step that raises (reported), or returns false because it cannot finish
-- yet, holds the revision before it: that step and the ones after it run
-- again at the next normalization. The revision covers the legacy flags up
-- to it; the flags after it stay, so a step they mark is not run again.
local function RunMigrations(db)
    local revision = S.MigrationState(db)
    local reached = #MIGRATIONS
    for index, step in ipairs(MIGRATIONS) do
        if StepPending(db, revision, index, step) then
            local finished, done = Dispatch(Finish, step.run, db.modules, db)
            if not finished or done == false then
                reached = index - 1
                break
            end
        end
    end
    db.revision = math.max(revision or 0, reached)
    for index, step in ipairs(MIGRATIONS) do
        if step.legacy and index <= db.revision then db[step.legacy] = nil end
    end
end
-- Imports run these migrations before dropping retired settings.
S.Migrate = RunMigrations

------------------------------------------------------------------ normalization
-- Idempotent: every module table exists and every rule holds a valid value.
-- A raising prepareConfig or look refresh is reported; the rules still
-- repair every value, so the module starts from a valid config.
local function ApplyCatalogRules(modules, deferredLook)
    Dispatch(NS.SuiteLooks.RefreshClassColor)
    for i = 1, #S.order do
        local id = S.order[i]
        local config, spec = EnsureModule(modules, id), S.catalog[id]
        if spec.prepareConfig then Dispatch(spec.prepareConfig, config) end
        for key, rule in pairs(spec.rules) do
            config[key] = RepairedValue(rule, config[key])
        end
        if id ~= deferredLook then Dispatch(NS.SuiteLooks.RefreshConfig, id, config) end
    end
end
-- Returns the suite table of a profile, or nil when a newer build owns it.
local function SuiteTable(profile)
    local db = profile.suite
    if type(db) ~= "table" then
        db = {}
        profile.suite = db
    end
    -- Preserve future-version data intact. Apply fails closed on its schema.
    if type(db.schema) == "number" and db.schema > 1 then return nil end
    db.schema = 1
    if type(db.modules) ~= "table" then db.modules = {} end
    if db.moduleState ~= nil and type(db.moduleState) ~= "table" then db.moduleState = nil end
    db.moduleLooks = NS.SuiteLooks.CleanRecords(db.moduleLooks)
    return db
end
function S.Normalize(profile, deferredLook)
    local db = SuiteTable(profile)
    if not db then return end
    RunMigrations(db)
    for i = 1, #REPAIRS do Dispatch(REPAIRS[i], db.modules, db) end
    ApplyCatalogRules(db.modules, deferredLook)
end
------------------------------------------------------------------ looks
-- The Skinning look is a deliberate suite-wide gesture. Keep the choice in
-- this profile so an optional module adopts it when it is enabled later.
-- Catalog entries describe their part in spec.look (see SuiteCatalog.lua).
local Looks = NS.SuiteLooks
local ApplyLookToConfig = Looks.ApplyToConfig

-- Adopt the current global look only when a module still follows an older look.
local function AdoptLook(db, id, config)
    local changed, prior = Looks.SetRecord(db, id, db.globalLook)
    if not changed or (not prior and S.catalog[id].look.skinSource) then return false end
    return ApplyLookToConfig(id, config, db.globalLook)
end
-- A look selector also reactivates Class Style colors when leaving Blizzard plates.
local function AppearanceKey(spec, key)
    local rule, look = spec.rules[key], spec.look
    if key == "enabled" or not rule then return false end
    local lookKey = look and (look.key or look.keyFor and look.keyFor(key))
    return (rule.color or look and (key == lookKey or look.visualKeys and look.visualKeys[key])) and true or false, key == lookKey
end
local function KeepLook(db, id)
    Looks.SetRecord(db, id, db.globalLook)
end
function S.HasAppearance(id, values)
    for key in pairs(values) do if AppearanceKey(S.catalog[id], key) then return true end end
    return false
end
function S.SettleLook(db, id, values, config)
    if S.HasAppearance(id, values) then KeepLook(db, id) return true end
    if config and values.enabled == true then AdoptLook(db, id, config) end
    return false
end
S.StyleProfile = Looks.StyleProfile

------------------------------------------------------------------ profile access
-- Imported automation switches stay off.
S.SanitizeImport = NS.SanitizeAutomation

local function ActiveSuite()
    local db = NS.DB and NS.DB.suite
    return db and db.schema == 1 and db or nil
end

-- Always give profiles and callers their own copy of catalog defaults.
local defaultsCopies = {}
function S.Config(id)
    local raw = NS.DB
    local db = raw and raw.suite
    local modules = db and db.schema == 1 and db.modules
    if modules then
        local config = modules[id]
        if config ~= nil then return config end
        local defaults = NS.Defaults.suite.modules[id]
        if not defaults then return nil end
        config = NS.CopyValue(defaults)
        modules[id] = config
        return config
    end
    local defaults = NS.Defaults.suite.modules[id]
    if not defaults then return nil end
    local copy = defaultsCopies[id]
    if not copy then
        copy = NS.CopyValue(defaults)
        defaultsCopies[id] = copy
    end
    return copy
end
-- Per-profile runtime state (not exported, validated or shown in the menu).
function S.ModuleState(id, create)
    local db = ActiveSuite()
    if not db or not S.catalog[id] then return nil end
    local state = type(db.moduleState) == "table" and db.moduleState[id]
    if type(state) == "table" then return state end
    if create == false then return nil end
    if type(db.moduleState) ~= "table" then db.moduleState = {} end
    db.moduleState[id] = {}
    return db.moduleState[id]
end
function S.Availability(id)
    local spec = S.catalog[id]
    if not spec then return false, "Unknown module" end
    if NS.Client.flavor == "Unknown" then return false, "This client has not been identified" end
    local enabled, addonReason = NS.Client.AddOnEnabled(spec.addon)
    if not enabled then return false, addonReason end
    -- Each catalog entry may declare its own client requirement.
    if spec.available then
        local ok, why = spec.available()
        if not ok then return false, why or "Unavailable on this client" end
    end
    for i = 1, #spec.conflicts do
        local conflict = spec.conflicts[i]
        if NS.Client.IsAddOnLoaded(conflict) then return false, NS.FormatStatus("Managed by %s", conflict) end
    end
    return true
end

------------------------------------------------------------------ lifecycle
-- Module code runs isolated (Dispatch): an error reaches the client error
-- handler and stops only the module that raised it.
-- Statuses are English source text; the menu translates them once, when it
-- shows them (NS.StatusText through MSUF_Suite_Options/Menu/Bridge.lua).
local FAILED = "Stopped after an error"

-- Repaints the menu; a menu error does not fail the change already applied. NS.Options exists once its addon
-- loaded; it has RefreshAll only while its window is open, and a closed menu repaints on open.
local function Changed()
    local options = NS.Options
    if options and options.RefreshAll then Dispatch(options.RefreshAll) elseif options then options.stale = true end
end
S.MenuChanged = Changed

-- Hands a module's saved CVars back. The load-on-demand runtime defines
-- S.RestoreSaved; before it loads, no module has saved a CVar this session.
local function RestoreCVars(id)
    if S.RestoreSaved then S.RestoreSaved(id) end
end

-- Every step runs isolated, so a raising Disable or release never skips the
-- steps after it, and the module's CVars are always handed back.
local function Stop(id)
    local state, instance = S.states[id], S.instances[id]
    state.active = false
    Dispatch(S.UnregisterEditElements, id)
    if instance then
        instance.active = false
        -- Modules that only use their context need no custom teardown.
        local disable = instance.Disable
        if disable then Dispatch(disable, instance) end
        local context = instance.context
        if context then Dispatch(context.Release, context) end
    end
    RestoreCVars(id)
end

-- A failed module releases what it took and stays off until settings or profile change.
local function Fail(id)
    local state, instance = S.states[id], S.instances[id]
    state.error = state.error or FAILED
    if state.active or (instance and instance.active) then Dispatch(Stop, id) end
end
local function UnlistenPending()
    if not pendingListening then return end
    pendingFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    pendingListening = false
end
local function FlushPending()
    if not next(pending) then return UnlistenPending() end
    for i = 1, #S.order do
        local id = S.order[i]
        if pending[id] then
            pending[id] = nil
            S.Apply(id)
        end
    end
    if not next(pending) then UnlistenPending() end
    Changed()
end
local function Flush()
    if NS.IsCombatLocked() then return end
    if not (NS.InCombat() and NS.CombatGate) then return FlushPending() end
    UnlistenPending()
    NS.CombatGate.RunOrDefer("suite:pending-queue", FlushPending)
end
function S.Queue(id)
    if not S.catalog[id] then return end
    pending[id] = true
    if not pendingFrame then
        pendingFrame = CreateFrame("Frame")
        pendingFrame:SetScript("OnEvent", Flush)
    end
    if not pendingListening then
        pendingFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        pendingListening = true
    end
end

-- Loads the shared runtime and the module's addon. Returns false after
-- recording why the module could not register.
local function LoadInstance(id, state)
    local spec = S.catalog[id]
    local loaded, why
    if not NS.Client.IsAddOnLoaded(RUNTIME_ADDON) then loaded, why = C_AddOns.LoadAddOn(RUNTIME_ADDON) end
    -- A runtime that could not load leaves S.NewContext unset.
    if type(S.NewContext) == "function" then loaded, why = C_AddOns.LoadAddOn(spec.addon) end
    -- Some Forever builds return an empty/diagnostic result even after the
    -- addon ran. Successful registration is the authoritative outcome.
    if S.instances[id] then return true end
    if NS.Client.IsAddOnLoaded(spec.addon) then
        state.error = NS.FormatStatus("%s is missing from %s", NS.Text(spec.title), spec.addon)
    else
        local reason = NS.Client.LoadReasonText(why or loaded, NS.Text("not installed"))
        state.error = NS.FormatStatus("Cannot load %s: %s", spec.addon, reason)
    end
    return false
end

-- Blizzard surfaces a running module replaces or hides. The skin leaves them
-- to the module and styles Blizzard's original again once the module is off.
local SURFACE_MODULES = {
    damageMeter = "damageMeter", bagWindows = "bags",
    cooldownViewers = "cooldownManager", staticPopups = "popupAttention",
    characterDossier = "characterPanel", battleNetToast = "bnetToast",
}
local SURFACE_OWNERS = {}
for surface, id in pairs(SURFACE_MODULES) do SURFACE_OWNERS[id] = surface end
-- True while the owning module is set to run (or while Character Panel is off,
-- keeping Blizzard's native window unskinned). Answers before S.Start too.
function S.OwnsBlizzardSurface(surface)
    if surface == "characterWindow" then return ActiveSuite() ~= nil and S.Config("characterPanel").enabled ~= true end
    if surface == "bagBar" then
        return S.OwnsBlizzardSurface("bagWindows") and S.states.bags.active == true
            and S.Config("bags").bagBarVisibility == NS.BagsBarVisibility.NEVER
    end
    local id = SURFACE_MODULES[surface]
    if not id or not ActiveSuite() or S.states[id].error then return false end
    local config = S.Config(id)
    if config.enabled ~= true then return false end
    if surface == "characterDossier" and config.mode ~= NS.CharacterPanelMode.SUITE then return false end
    if surface == "staticPopups" and config.skin ~= true and config.dialogFont ~= true then return false end
    -- Choice 1 keeps Blizzard's look of the toast, which the skin may style.
    if surface == "battleNetToast" and config.look == 1 then return false end
    return S.Availability(id) == true
end

local function ApplyModule(id)
    local state, config = S.states[id], S.Config(id)
    local supported, reason = S.Availability(id)
    state.unavailable = not supported and reason or nil
    if not ActiveSuite() or not config.enabled or not supported or state.error then
        if state.active or (S.instances[id] and S.instances[id].active) then
            Stop(id)
        else
            RestoreCVars(id)
        end
        return
    end
    if not S.instances[id] and not LoadInstance(id, state) then return end
    local instance = S.instances[id]
    instance.config = config
    instance.active = true
    instance.context = instance.context or S.NewContext(id)
    -- A completed callback is required before publishing an active state.
    local starting = not state.active
    if starting then instance:Enable() else instance:Refresh() end
    local layers = S.catalog[id].hudLayers
    if layers then NS.ApplyModuleLayers(id, instance, config, layers) end
    state.active = true
    -- Followers or a nested apply may already have refreshed this transition.
    state.editMode = S.editMode == true
    -- Outside Edit Mode only a start registers movers; Edit Mode entry registers the rest (S.SetEditMode).
    if instance.RegisterMovers then S.RefreshEditMover(id, not starting) end
end

local function ApplyOne(id)
    if not S.started or not S.catalog[id] then return end
    if NS.IsCombatLocked() then
        S.Queue(id)
        return
    end
    pending[id] = nil
    if pendingListening and not next(pending) then UnlistenPending() end
    -- Release skins before starting modules and reapply them after stop.
    local surface = SURFACE_OWNERS[id]
    local dependent = id == "bags" and "bagBar" or id == "characterPanel" and "characterWindow" or nil
    if surface then Dispatch(NS.Skin.SurfacesChanged, "before", surface, dependent) end
    if not Dispatch(Finish, ApplyModule, id) then Fail(id) end
    if surface then Dispatch(NS.Skin.SurfacesChanged, "after", surface, dependent) end
end
function S.Apply(id, catalogPass, alsoReset)
    local after = Dispatch(NS.Shape.Applying, id, catalogPass)
    ApplyOne(id)
    if id == "dataTexts" then NS.MinimizedWindows.Refresh() end
    if catalogPass then return end
    local refresh = after or id == "chat" and not pending.chat and S.instances.chat and S.instances.chat.RefreshMessengerStatus
    if refresh and not pending.chatMessenger and alsoReset ~= "chatMessenger" then Dispatch(refresh) end
    -- Modules that read these settings (spec.follows) apply after the owner; queued ones wait for combat end.
    local followers = S.Followers(id)
    for i = 1, #followers do
        if not pending[followers[i]] then ApplyOne(followers[i]) end
    end
end

-- The ids of the modules that follow `id` (catalog spec.follows), in module order.
local followersOf
local NONE = {}
function S.Followers(id)
    if not followersOf then
        followersOf = {}
        for i = 1, #S.order do
            local other = S.order[i]
            local lead = S.catalog[other].follows
            if lead then
                followersOf[lead] = followersOf[lead] or {}
                table.insert(followersOf[lead], other)
            end
        end
    end
    return followersOf[id] or NONE
end

function S.ApplyAll()
    -- Followers come after their leader in the catalog and have their own turn; shapes read the profile applied.
    Dispatch(NS.Shape.Pass)
    for i = 1, #S.order do S.Apply(S.order[i], true) end
end

-- A Forever combat reload can start the controller before lockdown, and the client can cut a long login start. Retry
-- enabled modules that were unavailable or failed in that first pass: all of them, or only the module `only`.
function S.RetryStartup(only)
    for i = 1, #S.order do
        local id = S.order[i]
        local state = S.states[id]
        if (only == nil or id == only) and not state.active and S.Config(id).enabled then
            state.error = nil
            S.Apply(id)
        end
    end
end

-- Refuse at combat start. Explicit choices cover disabled modules, reset keeps settled styles.
function S.ApplyGlobalLook(lookName, preserveModules)
    local db = ActiveSuite()
    if NS.InCombat() or not Looks.indexes[lookName] or not db then return false end
    local choices = type(preserveModules) == "table" and preserveModules or NONE
    local prior = preserveModules == true and db.moduleLooks and db.globalLook
    if preserveModules ~= true then db.keptLooks = Looks.KeptStyles(db, preserveModules) end
    db.globalLook = lookName
    for i = 1, #S.order do
        local id = S.order[i]
        local config, keep = S.Config(id), choices[id]
        local source = S.catalog[id].look and S.catalog[id].look.skinSource
        if config.enabled or keep ~= nil or prior and db.moduleLooks[id] == prior
            or source and preserveModules ~= true then
            if Looks.Supports(id) then Looks.Records(db)[id] = lookName end
            if preserveModules ~= true and not keep and ApplyLookToConfig(id, config, lookName) and config.enabled then
                S.states[id].error = nil
                S.Apply(id)
            end
        end
    end
    NS.Registry.NotifyListeners("look", lookName)
    Changed()
    return true
end
------------------------------------------------------------------ settings
local function SetOne(db, id, key, value, config, state, unchanged)
    config[key] = value
    if S.catalog[id].rules.classStyle and S.catalog[id].rules[key].color then config.classStyle = false end
    local appearance, selectsLook = AppearanceKey(S.catalog[id], key)
    if key == "enabled" and value == true and not unchanged then
        AdoptLook(db, id, config)
    elseif appearance then
        KeepLook(db, id)
        if selectsLook and config.classStyle then Looks.RefreshConfig(id, config) end
    end
    state.error = nil
    S.Apply(id)
    return true
end
function S.Set(id, key, value)
    if NS.InCombat() then return false, "Not available in combat." end
    local db = ActiveSuite()
    if not db then return false, "Unsupported suite profile" end
    local reason
    value, reason = CheckedValue(S.catalog[id] and S.catalog[id].rules[key], value)
    if value == nil then return false, reason end
    local config, state = S.Config(id), S.states[id]
    local unchanged = config[key] == value
    local needsStart = key == "enabled" and value == true and not state.active
    if unchanged and not needsStart and not state.error and not state.unavailable then return true end
    local ok, why = NS.ExternalWrite(SetOne, db, id, key, value, config, state, unchanged)
    Changed()
    return ok, why
end

-- Validate the whole batch before capturing history or writing any settings.
local function CheckValues(spec, values)
    local clean = {}
    for key, value in pairs(values) do
        local checked, reason = CheckedValue(spec.rules[key], value)
        if checked == nil then return nil, reason end
        clean[key] = checked
    end
    return clean
end
local function StoreValues(spec, id, clean, replace, bundle)
    local config, meter = S.Config(id), id == "damageMeter" and S.instances[id]
    if meter then meter:BeforeSettingsWrite(config, clean, replace, bundle) end
    if replace then for key in pairs(config) do config[key] = nil end end
    for key, value in pairs(clean) do config[key] = value end
    if not replace and spec.rules.classStyle and clean.classStyle == nil then
        for key in pairs(clean) do
            if spec.rules[key].color then
                config.classStyle = false
                break
            end
        end
    end
    return config
end

-- Preserve config identity, the look record and CVar ownership on rollback.
local function SaveBundle(db, id)
    local records = type(db.moduleLooks) == "table" and db.moduleLooks
    return { config = NS.CopyValue(S.Config(id)), looks = records and true, look = records and records[id],
        cvars = S.CVarRecords and S.CVarRecords(id) }
end

local function RestoreBundle(db, id, bundle)
    StoreValues(S.catalog[id], id, bundle.config, true, bundle)
    if bundle.looks then
        Looks.Records(db)[id] = bundle.look
    elseif type(db.moduleLooks) == "table" then
        db.moduleLooks[id] = nil
        if not next(db.moduleLooks) then db.moduleLooks = nil end
    end
end

local function ApplyBatch(db, spec, id, clean, confirm)
    local bundle = confirm and SaveBundle(db, id)
    local config = StoreValues(spec, id, clean, false, bundle)
    -- An explicit imported palette takes precedence over the global look.
    S.SettleLook(db, id, clean, config)
    Looks.RefreshClassColor()
    Looks.RefreshConfig(id, config)
    S.states[id].error = nil
    S.Apply(id)
    if bundle then
        local finished, ok, reason = Dispatch(Finish, confirm)
        if not (finished and ok) then
            RestoreBundle(db, id, bundle)
            S.Apply(id)
            -- The records from before the batch keep Blizzard's values under the overrides.
            if bundle.cvars then S.SetCVarRecords(id, bundle.cvars) end
            return false, reason
        end
    end
    return true
end

local function SetMany(id, values, confirm)
    local db = ActiveSuite()
    if not db or type(values) ~= "table" then return false, "Invalid settings" end
    local spec = S.catalog[id]
    if not spec then return false, "Unknown module" end
    local clean, reason = CheckValues(spec, values)
    if not clean then return false, reason end
    -- Reapply even identical settings. Appearance, enabling and confirmation can also change the profile.
    local config, look = S.Config(id), spec.look
    local sync = confirm or clean.enabled or config.classStyle or look and Looks.ClassPreset(look, config)
    if not sync then
        local settled = db.moduleLooks and db.moduleLooks[id] == db.globalLook
        for key, value in pairs(clean) do
            if config[key] ~= value or not settled and AppearanceKey(spec, key) then sync = true break end
        end
    end
    local ok, why
    if sync then ok, why = NS.ExternalWrite(ApplyBatch, db, spec, id, clean, confirm)
    else ok, why = ApplyBatch(db, spec, id, clean, confirm) end
    Changed()
    return ok, why
end

function S.SetMany(id, values, confirm)
    if NS.InCombat() then return false, "Not available in combat." end
    return SetMany(id, values, confirm)
end

-- A held drag can finish at combat start, until lockdown. Public setters refuse earlier.
function S.CommitEditPosition(id, values)
    if NS.IsCombatLocked() then return false, "Not available in combat." end
    return SetMany(id, values)
end

-- Section resets restore only their owned keys without adopting the active look.
local function ResetBatch(spec, id, clean)
    StoreValues(spec, id, clean)
    local state = S.ModuleState(id, false)
    if state and type(state.edited) == "table" then for key in pairs(clean) do state.edited[key] = nil end end
    S.states[id].error = nil
    S.Apply(id)
    return true
end
function S.ResetKeys(id, values)
    if NS.InCombat() then return false, "Not available in combat." end
    local db = ActiveSuite()
    local spec = S.catalog[id]
    if not db or not spec or type(values) ~= "table" then return false, "Invalid settings" end
    local clean, reason = CheckValues(spec, values)
    if not clean then return false, reason end
    local ok, why = NS.ExternalWrite(ResetBatch, spec, id, clean)
    Changed()
    return ok, why
end

-- Page reset: defaults for this client, keeping enabled and parked other-client keys.
function S.Reset(id, alsoReset)
    local db = ActiveSuite()
    if NS.InCombat() or not S.catalog[id] or not db then return false end
    local old = S.Config(id)
    local defaults = NS.Presets.PageDefaults()
    db.modules[id] = NS.CopyValue(defaults[id] or NS.Defaults.suite.modules[id])
    local state = S.ModuleState(id)
    if state then state.edited, state.beforeClassic = nil, nil end
    local config = S.Config(id)
    for key, rule in pairs(S.catalog[id].rules) do if rule.otherClient or key == "enabled" and type(old[key]) == "boolean" then config[key] = old[key] end end
    if id == "cooldownManager" then config.defaultsVersion = NS.CDM.DEFAULTS_VERSION end
    KeepLook(db, id)
    S.states[id].error = nil
    S.Apply(id, nil, alsoReset)
    Changed()
    return true
end

-- "core" enables available core modules; "off" disables every module. Setup
-- never enables spending or automation: opt-in modules keep their own choice.
function S.Preset(kind)
    local db = ActiveSuite()
    if NS.InCombat() or not db then return false end
    if kind ~= "core" and kind ~= "off" then return false end
    for i = 1, #S.order do
        local id = S.order[i]
        if S.catalog[id].core or kind == "off" then
            local config = S.Config(id)
            config.enabled = kind == "core" and S.Availability(id) == true
            if config.enabled then AdoptLook(db, id, config) end
            S.states[id].error = nil
        end
    end
    S.ApplyAll()
    Changed()
    return true
end

-- A profile switch retries stopped modules and checks for a reload even when the menu is closed.
local function ApplyProfile(_, domain, name)
    if domain ~= "profile" then return end
    local variants = NS.ProfileVariants
    if NS.DB and not (variants and variants.HasOverlay and variants.HasOverlay()) then Dispatch(S.Normalize, NS.DB) end
    Dispatch(NS.HostBridge.MigrateLegacyCastbarArtwork, NS.RootDB)
    for i = 1, #S.order do S.states[S.order[i]].error = nil end
    S.ApplyAll()
    local options = NS.Options
    if options then Dispatch(options.Applied, name) end
end

function S.Start()
    if S.started then return end
    S.started = true
    -- Normalization never keeps the listener or the modules from starting.
    local variants = NS.ProfileVariants
    if NS.DB and not (variants and variants.HasOverlay and variants.HasOverlay()) then Dispatch(S.Normalize, NS.DB) end
    Dispatch(NS.HostBridge.MigrateLegacyCastbarArtwork, NS.RootDB)
    -- Saved CVars wait in the runtime until their owner hands them back.
    if NS.RootDB and type(NS.RootDB.suiteRecovery) == "table" and next(NS.RootDB.suiteRecovery) then
        C_AddOns.LoadAddOn(RUNTIME_ADDON)
    end
    S.trackerAtLogin, S.combatLogAtLogin = S.Config("objectives").enabled == true, S.Config("combatLog").enabled == true
    NS.Registry.AddListener(S, ApplyProfile)
    S.ApplyAll()
end

function S.Status(id)
    local state = S.states[id]
    if state.error then return state.error end
    if pending[id] then return "Waiting for combat to end" end
    -- Modules set a specific message when Blizzard frames return only on reload.
    if state.reloadRequired then
        return type(state.reloadRequired) == "string" and state.reloadRequired
            or "Reload the UI to finish this change"
    end
    if state.unavailable then return state.unavailable end
    if not state.active and S.Config(id).enabled and not NS.Client.IsAddOnLoaded(S.catalog[id].addon) then
        return "Reload the UI to start this module"
    end
    return state.active and "Active" or "Off"
end

function S.Open(id)
    local spec = type(id) == "string" and S.catalog[id]
    local page = spec and (spec.page or ("suite_" .. id)) or "home"
    if NS.Menu.Open(page, spec and id) then return true end
    NS.Print(NS.Text(NS.InCombat() and "Not available in combat."
        or "Open the MSUF menu to find the Suite pages. MSUF must be installed and enabled."))
    return false
end

SLASH_MSUFSUITE1 = "/msuite"
SlashCmdList.MSUFSUITE = function(message) NS.Menu.Command(message) end
