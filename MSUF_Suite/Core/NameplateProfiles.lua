local _, NS = ...
local Profiles = {}
NS.NameplateProfiles = Profiles
local ID = "nameplates"

Profiles.Groups = {
    { key = "layout", label = "Layout and visibility" },
    { key = "auras", label = "Auras and aura positions" },
    { key = "text", label = "Names and typography" },
    { key = "casts", label = "Castbars and interrupt readiness" },
    { key = "colors", label = "Colors and highlights" },
    { key = "blizzard", label = "General Blizzard nameplate settings" },
}

function Profiles.Selection(options, requested)
    local source = options and options.nameplateSections
    if type(source) ~= "table" then return requested end
    local selected = {}
    for _, group in ipairs(Profiles.Groups) do
        if source[group.key] == true and (not requested or requested[group.key]) then selected[group.key] = true end
    end
    return selected
end

-- The name a setting had before every plate type got its own copy: the groups sort a setting by it, so a plate
-- type's copy lands where the shared setting did.
local legacyNames
local function LegacyName(key)
    if not legacyNames then
        legacyNames = {}
        NS.NameplateKinds.Each(function(legacy, _, stored) legacyNames[stored] = legacy end)
    end
    return legacyNames[key] or key
end

function Profiles.SettingGroup(key, rule)
    key = LegacyName(key)
    local section = rule.section or ""
    if section == "auraColors" or section == "barGradients" or section:match("StyleOutline$")
        or section:match("StyleTextures$") then return "colors" end
    if section:lower():find("aura", 1, true) or key:find("Auras", 1, true)
        or key:find("Buffs", 1, true) or key:find("ControlAura", 1, true) then return "auras" end
    if section == "roleColors" or section == "enemyColors" or section == "aggroHealth" or section == "threatDetail" then return "colors" end
    if section == "enemy" and (key == "enemyRoleColors" or key == "enemyColorsInDungeons" or key == "enemyColorsOutside"
        or key == "enemyQuestColors" or key == "enemyTankMode") then return "colors" end
    if section == "plateExtras" and (key == "enemyUnitFrameColors" or key == "questReactionColors") then return "colors" end
    if key:match("RaidRelativeAnchor$") then return "layout" end
    if key:find("Cast", 1, true) or section:lower():find("cast", 1, true) == 1 then return "casts" end
    if key:match("Offset[XY]$") then return "layout" end
    if section == "nameText" or section == "plateExtraText" or key:find("Font", 1, true)
        or key:find("Name", 1, true) or key:find("Text", 1, true) and not key:find("Texture", 1, true) then return "text" end
    if rule.color or section == "signals" or key == "castHealthColors" then return "colors" end
    if key == "castSeamLine" or key == "castIconCombinedHeight" or key == "castTargetHighlightStyle" then return "casts" end
    return "layout"
end

-- Older migrations set both sides on and unused bar overrides off even for an empty module.
-- A partial transfer owns those switches only when supplied or enabled by a migrated custom look.
function Profiles.MigratedKeys(keys, source, migrated)
    for key, value in pairs(migrated) do
        local legacy = LegacyName(key)
        local defaultSwitch = key == "enemy" or key == "friendly"
            or value == false and (legacy == "barsOverride" or legacy == "barsOverrideSaved")
        if not defaultSwitch or source[key] ~= nil or source[legacy] ~= nil then keys[key] = true end
    end
end

local function CarriedSetting(source, key, revision, selected)
    if not source or source[key] ~= nil then return true end
    local impliedBy = selected and NS.NameplateExtensions.MouseoverSwitchSources[key]
    if impliedBy then return source[impliedBy] ~= nil end
    -- Before revision 40 the enemy switch also supplied both friendly arrows, even for full imports.
    if key == "friendlyTargetMarker" or key == "friendlyNpcTargetMarker" then
        return (revision or 0) < 40 and source.enemyTargetMarker ~= nil
    end
    return not selected
end

function Profiles.FilterSettings(settings, selected, source, revision)
    local result, rules = {}, NS.SuiteCatalog[ID].rules
    for key, value in pairs(settings) do
        local rule = rules[key]
        if rule and key ~= "protectImport" and key ~= "nativeProfileMode" and CarriedSetting(source, key, revision, selected)
            and (not selected or selected[Profiles.SettingGroup(key, rule)]) then
            result[key] = value
        end
    end
    return result
end

function Profiles.FilterShared(shared, selected)
    if not shared or not selected then return shared end
    local result = { version = shared.version }
    if selected.text then result.nameplates = shared.nameplates end
    if selected.casts then result.general = shared.general end
    for _, path in ipairs(shared.clear or {}) do
        local section = path:match("^(%a+)%.")
        if section == "nameplates" and selected.text or section == "general" and selected.casts then
            result.clear = result.clear or {}
            result.clear[#result.clear + 1] = path
        end
    end
    if not result.nameplates and not result.general and not result.clear then return nil end
    return result
end

-- Only for the built-in look gallery. Import, installation and reset still prepare the entire profile.
-- Both layouts predate the split into plate types. Replay the saved revision on a private module before
-- reading current keys. Leave class-dependent styles and unsupported data to the full layout reader.
function Profiles.PresetLook(layout, keys)
    local text = NS.Presets.Layout(layout, "Module")
    local state = {}
    local plates = NS.ProfileIO.RawModule(text, ID, state)
    if not plates or not state.revision then return end
    -- RawModule has checked the original settings, keeping the retired keys that migrations still read.
    state.modules = { nameplates = plates }
    NS.Suite.Migrate(state)
    plates = state.modules.nameplates
    if state.revision ~= NS.Suite.MigrationRevision or plates.classStyle then return end
    NS.NameplateStyle.RepairGeometry(state.modules)
    NS.Presets.ApplyLayout(state.modules, { layout = layout })
    local values, rules = {}, NS.SuiteCatalog[ID].rules
    for _, key in ipairs(keys) do
        local rule, value = rules[key], plates[key]
        if value ~= nil then value = NS.Suite.CheckProfileValue(rule, value) end
        if value == nil then value = rule.default end
        values[key] = value
    end
    return values
end

local BUILTINS = {
    { key = "compact", label = "Compact", settings = { enemyHealthWidthDelta = 120, enemyHealthHeightDelta = 12,
        enemyCastHeight = 10, targetScaleEnabled = true, targetScalePercent = 115 } },
    { key = "tank", label = "Tank", settings = { enemyTankMode = true, enemyFocusMarker = true,
        enemyThreatTransitionEnabled = true, focusReminderEnabled = true, enemyNameDuringCast = 2,
        interruptFeedbackEnabled = true, enemyExtraTextThreat = true,
        enemyHealthWidthDelta = 150, enemyHealthHeightDelta = 16, targetScaleEnabled = true, targetScalePercent = 120 } },
    { key = "dots", label = "DoT", settings = { enemyHealthWidthDelta = 150, enemyHealthHeightDelta = 14,
        auraScaleMode = 2, auraScalePercent = 120, executePulseEnabled = true,
        enemyNameDuringCast = 2, interruptFeedbackEnabled = true, enemyExtraTextForces = true } },
    { key = "pvp", label = "PvP", settings = { enemyFocusMarker = true, focusScaleEnabled = true, focusScalePercent = 115,
        interruptFeedbackEnabled = true, enemyExtraTextTarget = true, enemyHealthWidthDelta = 155,
        enemyHealthHeightDelta = 16, targetScaleEnabled = true, targetScalePercent = 125 } },
}

-- The stored keys a template value goes to: a template names its settings the way they were named before the
-- plate types split, so the value reaches every plate type the setting applies to.
local function StoredKeys(legacy)
    local Kinds = NS.NameplateKinds
    local bits = Kinds.BitsOf[legacy]
    if not bits then return { legacy } end
    local keys = {}
    for _, kind in ipairs(Kinds.List) do
        if bits % (Kinds.Bit[kind] * 2) >= Kinds.Bit[kind] then keys[#keys + 1] = Kinds.Key(kind, legacy) end
    end
    return keys
end

local function Store()
    local root = NS.RootDB
    if not root then return nil end
    if type(root.nameplateTemplates) ~= "table" then root.nameplateTemplates = {} end
    return root.nameplateTemplates
end

function Profiles.List()
    local result = {}
    for _, entry in ipairs(BUILTINS) do result[#result + 1] = { key = entry.key, label = entry.label, builtin = true } end
    local saved = {}
    for name, text in pairs(Store() or {}) do
        if NS.Database.IsProfileName(name) and type(text) == "string" then saved[#saved + 1] = name end
    end
    table.sort(saved)
    for _, name in ipairs(saved) do result[#result + 1] = { key = "saved:" .. name, label = name } end
    return result
end

-- A template turns interrupt readiness on for nameplates; its look stays the
-- one MSUF's castbar menu sets for every castbar.
local function DefaultInterrupts()
    return { kickReadyShowNameplates = true }
end

local function Builtin(entry)
    local catalog = NS.SuiteCatalog[ID]
    local settings = NS.CopyValue(NS.Defaults.suite.modules[ID])
    for key, value in pairs(catalog.look.presets[4]) do settings[key] = value end
    settings.enabled, settings.enemy, settings.friendly = true, true, true
    for _, kind in ipairs(NS.NameplateKinds.List) do settings[NS.NameplateKinds.Key(kind, "look")] = 3 end
    settings.auraScaleMode, settings.auraScalePercent = 2, 100
    settings.personalAuras, settings.friendlyNpcDebuffs = 2, 2
    for _, group in ipairs(NS.NameplateStyle.AuraGroups) do
        settings[group.key .. "AuraMode"] = 2
        settings[group.key .. "Buffs"], settings[group.key .. "Debuffs"], settings[group.key .. "Control"] = true, true, true
    end
    for legacy, value in pairs(entry.settings) do
        for _, key in ipairs(StoredKeys(legacy)) do
            if catalog.rules[key] then settings[key] = value end
        end
    end
    -- The host merges template values. Clear a previously pinned face as well.
    return NS.ProfileIO.EncodeNameplateProfile(settings, NS.ProfileIO.DefaultNameplateCVars(),
        { version = 1, nameplates = { fontOverride = false }, clear = { "nameplates.fontKey" },
            general = DefaultInterrupts() })
end

function Profiles.Read(key)
    for _, entry in ipairs(BUILTINS) do if entry.key == key then return Builtin(entry) end end
    local name = type(key) == "string" and key:match("^saved:(.+)$")
    local saved = Store()
    if name and saved and type(saved[name]) == "string" then return saved[name] end
    return nil, "Choose a nameplate template"
end

function Profiles.Save(name, text, overwrite)
    if NS.InCombat() then return false, "Finish combat before editing the suite" end
    name = type(name) == "string" and name:match("^%s*(.-)%s*$")
    if not NS.Database.IsProfileName(name) then return false, "Enter a new profile name" end
    local saved = Store()
    if not saved then return false, "Missing suite profile" end
    if saved[name] and overwrite ~= true then return false, "Profile name already exists" end
    local reason
    if not text then text, reason = NS.ProfileIO.ExportModule(ID) end
    if not text then return false, reason end
    local id = NS.ProfileIO.PrepareModuleProfile(text)
    if id ~= ID then return false, "Invalid nameplate template" end
    saved[name] = text
    return true, "saved:" .. name
end

function Profiles.Delete(key)
    if NS.InCombat() then return false, "Finish combat before editing the suite" end
    local name = type(key) == "string" and key:match("^saved:(.+)$")
    local saved = Store()
    if not name or not saved or not saved[name] then return false, "Choose a saved nameplate template" end
    saved[name] = nil
    return true
end

local function Equal(left, right)
    if type(left) ~= type(right) then return false end
    if type(left) ~= "table" then return left == right end
    for key, value in pairs(left) do if not Equal(value, right[key]) then return false end end
    for key in pairs(right) do if left[key] == nil then return false end end
    return true
end

local function Changes(values, current)
    local changes = {}
    for key, value in pairs(values or {}) do
        if not Equal(current[key], value) then changes[#changes + 1] = { key = key, value = value, before = current[key] } end
    end
    table.sort(changes, function(a, b) return a.key < b.key end)
    return changes
end

local function SharedValues(shared)
    local values = {}
    if not shared then return values end
    for _, section in ipairs({ "general", "nameplates" }) do
        for key, value in pairs(shared[section] or {}) do values[section .. "." .. key] = value end
    end
    for _, key in ipairs(shared.clear or {}) do values[key] = "Inherited" end
    return values
end

local function Palette(current, settings)
    local managed = {}
    NS.SuiteCatalog[ID].look.extra(managed, NS.SuiteLooks.indexes.classColor, current, settings)
    return managed
end

function Profiles.ResolveClassStyle(settings, current, suite, batch)
    local style = settings.classStyle
    local prior = suite and suite.moduleLooks and suite.moduleLooks[ID]
    if style == nil and suite and prior ~= suite.globalLook and not NS.Suite.HasAppearance(ID, settings) then
        -- Only activation adopts a pending global look. SetMany already does this for direct imports.
        if not batch and settings.enabled and NS.SuiteLooks.indexes[suite.globalLook] then
            for key, value in pairs(NS.SuiteLooks.Values(ID, suite.globalLook, current)) do settings[key] = value end
        end
        return
    end
    if style == false or style == nil and not current.classStyle or batch and style then return end
    local managed = Palette(current, settings)
    if style == nil then
        -- A dormant Blizzard swatch can equal the requested RGB and still be lost on a look change.
        for key, color in pairs(managed) do
            if settings[key] ~= nil and settings[key] ~= color then
                settings.classStyle = false
                return
            end
        end
    end
    -- SetMany applies the palette itself but treats an omitted switch as a manual color edit.
    if batch then settings.classStyle = true return end
    for key, color in pairs(managed) do
        if settings[key] ~= nil or current[key] ~= color then settings[key] = color end
    end
end

-- Review rows can be deselected independently after the import preview was built.
function Profiles.ValidateReview(settings, current)
    if not settings.classStyle then return true end
    for key, color in pairs(Palette(settings)) do
        if settings[key] ~= color then
            local kinds = NS.NameplateKinds
            local look = kinds.Key(kinds.KindOf(key), "look")
            if not current.classStyle or settings[look] ~= current[look] or settings[key] ~= current[key] then
                return false, "Class Style controls nameplate colors. Review the look and frame colors together."
            end
        end
    end
    return true
end

function Profiles.Inspect(text, options)
    local id, settings, reason, _, native, shared, selected = NS.ProfileIO.PrepareModuleProfile(text, true, nil, Profiles.Selection(options))
    if id ~= ID then return nil, reason or "Invalid nameplate template" end
    options = selected and { nameplateSections = selected } or options
    -- Only the preview depends on the destination. Saved templates must keep omitted fields absent.
    local encoded, why = NS.ProfileIO.EncodeNameplateProfile(settings, native, shared, options)
    if not encoded then return nil, why end
    local current = NS.Suite.Config(ID)
    Profiles.ResolveClassStyle(settings, current, NS.DB and NS.DB.suite)
    local changes = Changes(settings, current)
    local nativeChanges = Changes(native, NS.ProfileIO.CaptureNameplateCVars() or {})
    local sharedChanges = Changes(SharedValues(shared), SharedValues(NS.ProfileIO.CaptureNameplateShared()))
    return { text = encoded, settings = settings, changes = changes, native = native, shared = shared, legacy = not native,
        nativeChanges = nativeChanges, sharedChanges = sharedChanges }
end

local previous
local function CaptureSetup()
    local db = NS.DB
    return { profile = NS.Database.GetActiveProfileName(), owner = db, settings = NS.SuiteProfiles.CaptureModuleSettings(ID),
        native = NS.ProfileIO.NameplateSnapshot(db.nameplateCVars), shared = NS.ProfileIO.CaptureNameplateUndo(),
        storedNative = NS.CopyValue(db.nameplateCVars), storedShared = NS.CopyValue(db.nameplateShared),
        pending = NS.CopyValue(db.nameplateSharedPending), look = db.suite.moduleLooks and db.suite.moduleLooks[ID] }
end

function Profiles.CanRestore()
    return previous ~= nil and previous.owner == NS.DB and previous.profile == NS.Database.GetActiveProfileName()
end

function Profiles.Apply(text, options)
    local prepared, reason = Profiles.Inspect(text, options)
    if not prepared then return false, reason end
    local before = CaptureSetup()
    local ok, failure = NS.SuiteProfiles.ImportModule(prepared.text)
    if ok then previous = before end
    return ok, failure, NS.ProfileIO.lastNameplateReport
end

function Profiles.RestorePrevious()
    if not Profiles.CanRestore() then return false, "No previous nameplate setup is available" end
    local before = CaptureSetup()
    local ok, reason = NS.SuiteProfiles.RestoreNameplateSetup(previous)
    if ok then previous = before end
    return ok, reason, NS.ProfileIO.lastNameplateReport
end
