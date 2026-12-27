local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local defaultCVars = { GetCVar = function() return nil end }
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_CVar = defaultCVars
local Suite, combat, encodings, frameImports = {}, false, {}, 0
-- The client's securecallfunction reports an error to the error handler and
-- returns nothing; this harness models exactly that.
local reported = {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2)
end
-- Main MSUF (Retail-only) publishes no client model.
MSUF_NS = {}
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
SlashCmdList = {}
InCombatLockdown = function() return combat end
Minimap = { SetMaskTexture = function() end }
-- Neither MapkoSkin nor the Suite skin is installed.
C_AddOns = { DoesAddOnExist = function() return false end, IsAddOnLoaded = function() return false end,
    LoadAddOn = function() return false, "MISSING" end }
MapkoSkin = setmetatable({}, { __index = function() error("profiles read the skin owner") end })
Enum = { CompressionMethod = { Deflate = 1 } }
-- Deferred storage scheduling is exercised separately from this synchronous profile fixture.
C_Timer = { After = function() end }
C_EncodingUtil = {}
for _, name in ipairs({ "SerializeCBOR", "DeserializeCBOR", "EncodeBase64", "DecodeBase64", "CompressString", "DecompressString" }) do
    C_EncodingUtil[name] = function() error("native codec must be exercised by the MSUF codec owner") end
end
MSUF_EncodeCompactTable = function(value, prefix)
    assert(prefix == "MSUF3")
    encodings[#encodings + 1] = Suite.CopyValue(value)
    return "MSUF3:" .. #encodings
end
MSUF_TryDecodeCompactString = function(text) return Suite.CopyValue(encodings[tonumber(text:match("^MSUF3:(%d+)$"))]) end
MSUF_GlobalDB, MSUF_ActiveProfile = { profiles = { Default = {} } }, "Default"
MSUF_Profiles_ExportSelectionToString = function(kind) assert(kind == "all");return "MSUF3:frames" end
MSUF_Profiles_ImportIntoNewProfile = function(name, text)
    frameImports = frameImports + 1
    if text ~= "MSUF3:frames" then return false, "bad frames" end
    assert(MSUF_GlobalDB.profiles[name] == nil)
    MSUF_GlobalDB.profiles[name] = {}
    MSUF_ActiveProfile = name
    return true
end
MSUF_SwitchProfile = function(name)
    if not MSUF_GlobalDB.profiles[name] then return false end
    MSUF_ActiveProfile = name
    return true
end
MSUF_DeleteProfile = function(name) assert(name ~= MSUF_ActiveProfile);MSUF_GlobalDB.profiles[name] = nil;return true end
Support.Load(root, "MSUF_Suite", Suite, "Core/ProfileVariants.lua")
assert(Suite.Database.Initialize(nil))
Suite.Suite.Normalize(Suite.DB)
local P, DB, IO = Suite.SuiteProfiles, Suite.Database, Suite.ProfileIO
local profiles, S = Suite.NameplateProfiles, Suite.Suite
local live = { nameplateDebuffPadding = "4", nameplateAuraScale = "1", nameplateEnemyNpcAuraDisplay = string.char(1) .. "A" }
C_CVar = {
    GetCVar = function(key) return live[key] end,
    GetCVarDefault = function(key) return key == "nameplateEnemyNpcAuraDisplay" and string.char(1) .. "G" or "1" end,
    SetCVar = function(key, value) assert(live[key] ~= nil) live[key] = value end,
}
S.Apply = function() return true end
local host = { general = { kickReadyStyle = "border", kickReadyShowNameplates = true },
    nameplates = { fontOverride = true, fontKey = "EXPRESSWAY", fontSize = 12, nameFontSize = 14, nameFormat = "FULL" } }
local available, fail, fontScope = true, false, true
Suite.HostBridge.HasNameplateSettings = function() return available end
Suite.HostBridge.HasNameplateFontSettings = function() return fontScope end
Suite.HostBridge.CaptureNameplateSettings = function()
    if not available then return nil, "unavailable" end
    local copy = Suite.CopyValue(host) copy.version = 1
    local exact = Suite.CopyValue(copy)
    exact.clear = {}
    for _, section in ipairs({ "general", "nameplates" }) do
        for _, key in ipairs(Suite.NameplateHostSettings.Keys(section)) do
            if exact[section][key] == nil then exact.clear[#exact.clear + 1] = section .. "." .. key end
        end
    end
    return copy, nil, exact
end
Suite.HostBridge.ApplyNameplateSettings = function(payload)
    if not available then return false, "unavailable" end
    if not payload then return true end
    if fail and payload.nameplates and payload.nameplates.fontSize == 44 then return false, "injected" end
    for _, section in ipairs({ "general", "nameplates" }) do
        for key, value in pairs(payload[section] or {}) do host[section][key] = Suite.CopyValue(value) end
    end
    for _, path in ipairs(payload.clear or {}) do
        local section, key = path:match("^(%a+)%.(%w+)$") host[section][key] = nil
    end
    return true
end
local function Decode(text)
    return assert(MSUF_TryDecodeCompactString(text:match("MSUFM2:(.+)")))
end
local function Encode(payload)
    return "MSUFM2:" .. MSUF_EncodeCompactTable(payload, "MSUF3")
end
local config = S.Config("nameplates")
config.enemyAurasOffsetX, config.enemyAurasOffsetY, config.auraEnemyDotsVisible = 37, -11, true
-- Profiles from another revision can retain keys outside this catalog.
config.retainedProfileMetadata = "keep"
config.auraEnemyDotsSize, config.enemyHealthWidthDelta, config.enemyRoleColors = 29, 177, true
local original = assert(IO.ExportModule("nameplates"))
local packet = Decode(original)
assert(packet.nameplateShared.nameplates.fontSize == 12 and packet.nameplateShared.general.kickReadyStyle == "border",
    "full export dropped shared typography or interrupt settings")
local casting = Decode(assert(IO.ExportModule("nameplates", { nameplateSections = { casts = true } })))
assert(casting.settings.enemyInterruptFeedbackEnabled ~= nil and casting.settings.neutralInterruptFeedbackEnabled ~= nil and casting.settings.enemyNameDuringCast ~= nil
    and casting.settings.enemyHealthWidthDelta == nil, "cast feedback escaped its transfer group")
do
    local source, target, groups = {}, {}, {}
    local function Field(group, key, value, before)
        source[key], target[key], groups[key] = value, before, group
    end
    for i, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        Field("layout", kind .. "RaidRelativeAnchor", i + 1, 1)
        Field("layout", kind .. "RaidIconOffsetX", 17, -8)
        Field("casts", kind .. "CastIconRelativeAnchor", 2, 1)
        Field("casts", kind .. "NameDuringCast", 3, 1)
        Field("casts", kind .. "CastSeamLine", i % 2 == 0, i % 2 == 1)
        Field("casts", kind .. "CastIconCombinedHeight", i % 2 == 1, i % 2 == 0)
        Field("casts", kind .. "CastTargetHighlightStyle", i % 2 + 1, 2 - i % 2)
        if i <= 2 then
            Field("layout", kind .. "HealthWidthDelta", 27, -9)
            Field("layout", kind .. "RangeAuto", i == 2, i == 1)
            for _, suffix in ipairs({ "BaseFillEnabled", "RoleColors", "UnitFrameColors", "ColorsInDungeons", "ColorsOutside",
                "QuestColors", "QuestReactionColors", "AggroFillEnabled", "AggroPulse", "TankMode", "ThreatTransitionEnabled" }) do
                Field("colors", kind .. suffix, i == 1, i == 2)
            end
            for _, suffix in ipairs({ "BaseFillColor", "AggroFillColor", "QuestColor", "QuestNeutralColor", "QuestHostileColor",
                "TankModeColor", "ThreatTransitionColor" }) do
                Field("colors", kind .. suffix, i == 1 and "1a2b3c" or "1b2c3d", "aabbcc")
            end
            Field("colors", kind .. "CastHealthColors", i == 1, i == 2)
            Field("colors", kind .. "CastHealthInterruptible", "445566", "102030")
            Field("colors", kind .. "CastHealthLocked", "665544", "302010")
            Field("colors", kind .. "CasterEnabled", i == 2, i == 1)
            Field("colors", kind .. "CasterColor", i == 1 and "aa3311" or "bb4422", "1188ee")
            Field("colors", kind .. "MeleeColor", "ffaabb", "112233")
            Field("casts", kind .. "CastHeight", 14, 8)
            Field("casts", kind .. "InterruptFeedbackEnabled", true, false)
        end
    end
    local function Check(values, group, baseline)
        for key, value in pairs(source) do
            local expected
            if group == "all" or groups[key] == group then expected = value
            elseif baseline then expected = baseline[key] end
            assert(values[key] == expected, group .. " transfer of " .. key .. " got " .. tostring(values[key]))
        end
    end
    assert(S.SetMany("nameplates", source))
    local full = assert(P.ExportModule("nameplates"))
    Check(Decode(full).settings, "all")
    local exports = {}
    for _, group in ipairs({ "casts", "colors", "layout" }) do
        exports[group] = assert(P.ExportModule("nameplates", { nameplateSections = { [group] = true } }))
        Check(Decode(exports[group]).settings, group)
    end
    for group, text in pairs(exports) do
        assert(S.SetMany("nameplates", target))
        assert(P.ImportModule(text))
        Check(config, group, target)
        assert(S.SetMany("nameplates", target))
        local job = assert(P.BeginImport(text))
        assert(not job:Step())
        local done, ok = job:Step()
        assert(done and ok)
        Check(config, group, target)
        assert(S.SetMany("nameplates", target))
        local options = { nameplateSections = { [group] = true } }
        local inspected = assert(profiles.Inspect(full, options))
        Check(inspected.settings, group)
        Check(Decode(inspected.text).settings, group)
        Check(config, "none", target)
        assert(profiles.Apply(full, options))
        Check(config, group, target)
        assert(profiles.RestorePrevious())
        Check(config, "none", target)
    end
    assert(P.ImportModule(full))
    Check(config, "all")

    -- Older layout exports included cast and health color controls omitted from their own sections.
    local layout = Decode(exports.layout)
    for key, value in pairs(source) do layout.settings[key] = value end
    assert(S.SetMany("nameplates", target))
    assert(P.ImportModule(Encode(layout)))
    Check(config, "layout", target)
    for _, group in ipairs({ "casts", "colors" }) do
        local sparse = Decode(exports[group])
        sparse.settings = group == "casts" and { enemyCastHeight = 17 } or { enemyCastHealthLocked = "135790" }
        assert(S.SetMany("nameplates", target))
        assert(P.ImportModule(Encode(sparse)))
        for key, before in pairs(target) do
            local expected = sparse.settings[key]
            if expected == nil then expected = before end
            assert(config[key] == expected, "sparse " .. group .. " changed " .. key)
        end
    end

    -- Earlier color and layout strings omitted the caster palette and raid anchors.
    local old = Decode(exports.colors)
    old.nameplateSections.layout = true
    old.settings = { enemyMeleeColor = "123456", enemyRaidIconOffsetX = 29, enemyCasterEnabled = false }
    local function Sparse()
        local text = Encode(old)
        local preview = assert(profiles.Inspect(text))
        local encoded = Decode(preview.text).settings
        assert(encoded.enemyCasterEnabled == false and encoded.enemyMeleeColor == "123456" and encoded.enemyRaidIconOffsetX == 29)
        assert(encoded.enemyCasterColor == nil and encoded.enemyRaidRelativeAnchor == nil and encoded.friendlyNpcRaidRelativeAnchor == nil)
        assert(S.SetMany("nameplates", source))
        assert(profiles.Apply(text))
        assert(config.enemyCasterColor == source.enemyCasterColor and config.enemyRaidRelativeAnchor == source.enemyRaidRelativeAnchor)
        assert(config.friendlyNpcRaidRelativeAnchor == source.friendlyNpcRaidRelativeAnchor and config.enemyCasterEnabled == false)
        return encoded
    end
    assert(Sparse().neutralCasterEnabled == nil, "a missing per-type switch inherited another type's value")
    old.revision = Support.MigrationStep(root, "Steps.NameplatePerType") - 1
    old.settings.questReactionColors = false
    local migrated = Sparse()
    assert(migrated.neutralCasterEnabled == false, "lost a shared pre-split false")
    assert(migrated.enemyQuestReactionColors == false and migrated.neutralQuestReactionColors == false)
    old.settings.neutralCasterEnabled = true
    assert(Sparse().neutralCasterEnabled == true, "lost an explicit per-type override")
    local legacy = Decode(exports.casts)
    for key, value in pairs(source) do legacy.settings[key] = value end
    assert(S.SetMany("nameplates", target))
    assert(P.ImportModule(Encode(legacy)))
    Check(config, "casts", target)
    local overlap = assert(profiles.Inspect(Encode(old), { nameplateSections = { colors = true, casts = true } }))
    assert(overlap.settings.enemyCasterEnabled == false and overlap.settings.enemyRaidIconOffsetX == nil)
    assert(not Decode(overlap.text).nameplateSections.casts, "selection extended a partial string")
    local sparseFull = Decode(full)
    sparseFull.settings.enemyCastHeight = nil
    local restricted = assert(profiles.Inspect(Encode(sparseFull), { nameplateSections = { casts = true } }))
    assert(Decode(restricted.text).settings.enemyCastHeight == nil, "selective Apply synthesized a missing cast height")
    local job = assert(P.BeginImport(exports.colors))
    assert(not job:Step())
    local affecting = UnitAffectingCombat
    UnitAffectingCombat = function() return true end
    local done, ok = job:Step()
    assert(done and not ok and not P.BeginImport(exports.colors) and not P.ExportModule("nameplates"))
    UnitAffectingCombat = affecting
    Check(config, "casts", target)
    assert(P.ImportModule(original))
end
do
    -- A pre-split partial string must not manufacture bar overrides or re-enable either side.
    local legacy = { enemyCasterEnabled = false, friendlyRaidRelativeAnchor = 4 }
    local old = { addon = "MSUF_Suite", module = "nameplates", format = 2, settings = legacy }
    local function VerifyFull(expected)
        local profile = { suite = { schema = 1, modules = { nameplates = Suite.CopyValue(legacy) } } }
        S.Normalize(profile)
        local migrated = profile.suite.modules.nameplates
        assert(P.ImportModule(Encode(old)))
        for key, value in pairs(expected) do
            assert(migrated[key] == value and config[key] == value, "full legacy transfer disagreed on " .. key)
        end
    end
    VerifyFull({ enemy = true, friendly = true, enemyBarsOverride = false, neutralBarsOverrideSaved = false,
        neutralCasterEnabled = false, friendlyNpcRaidRelativeAnchor = 4 })
    local untouched = { enemy = false, friendly = false, neutralBarsOverride = true, friendlyNpcBarsOverrideSaved = true }
    assert(S.SetMany("nameplates", untouched))
    old.nameplateSections = { colors = true, layout = true }
    local prepared = assert(profiles.Inspect(Encode(old))).settings
    assert(prepared.neutralCasterEnabled == false and prepared.friendlyNpcRaidRelativeAnchor == 4)
    for key in pairs(untouched) do assert(prepared[key] == nil, "sparse migration invented " .. key) end
    assert(P.ImportModule(Encode(old)))
    for key, value in pairs(untouched) do assert(config[key] == value, "sparse legacy import changed " .. key) end

    legacy.enemy, legacy.friendly = false, false
    legacy.barsOverride, legacy.barsOverrideSaved = false, true
    legacy.neutralStyleOutlineOverride, legacy.neutralStyleBorderColor = true, "123abc"
    legacy.friendlyNpcBarsOverrideSaved = false
    local expected = { enemy = true, friendly = true, neutralSkinEnabled = false, friendlyNpcSkinEnabled = false,
        enemyBarsOverride = false, neutralBarsOverride = true, neutralBorderColor = "123abc",
        neutralBarsOverrideSaved = true, friendlyNpcBarsOverrideSaved = false }
    prepared = assert(profiles.Inspect(Encode(old))).settings
    for key, value in pairs(expected) do assert(prepared[key] == value, "missing legacy override " .. key) end
    old.nameplateSections = nil
    VerifyFull(expected)
    assert(P.ImportModule(original))
end
do
    local old = { addon = "MSUF_Suite", module = "nameplates", format = 2,
        nameplateSections = { layout = true, casts = true } }
    local X = Suite.NameplateExtensions
    for _, enabled in ipairs({ true, false }) do
        old.settings = { plateContextEnabled = enabled }
        for _, key in pairs(X.ContextKeys) do config[key] = not enabled end
        local inspect = assert(profiles.Inspect(Encode(old)))
        assert(inspect.settings.neutralNpcWorldVisible == nil)
        assert(profiles.Apply(inspect.text))
        for _, key in pairs(X.ContextKeys) do
            assert(inspect.settings[key] == enabled and config[key] == enabled, "lost legacy " .. key)
        end
        assert(profiles.RestorePrevious())
        for _, key in pairs(X.ContextKeys) do assert(config[key] == not enabled) end
    end
    old.revision = 26
    old.settings = { plateContextEnabled = true, friendlyContextEnabled = false, enemyNpcScale = 130,
        enemyNpcOpacity = 72, enemyNpcCastVisibility = 2, enemyNpcWorldVisible = false,
        enemyNpcDungeonVisible = false, enemyNpcRaidVisible = false, enemyNpcPvPVisible = false }
    local prepared = assert(profiles.Inspect(Encode(old))).settings
    assert(prepared.friendlyContextEnabled == false and prepared.friendlyNpcContextEnabled == true)
    assert(P.ImportModule(Encode(old)))
    for _, field in ipairs(X.ContextFields) do
        local key, expected = "neutralNpc" .. field, old.settings["enemyNpc" .. field]
        assert(expected ~= nil and prepared[key] == expected and config[key] == expected, "lost inherited " .. key)
    end
    assert(not X.Visibility(X.Plan(config), "neutralNpc", X.Context("none"), false))
    old.nameplateSections.casts = nil
    assert(assert(profiles.Inspect(Encode(old))).settings.neutralNpcCastVisibility == nil)
    old.settings = { neutralNpcContextOverride = true, neutralNpcWorldVisible = false, enemyNpcWorldVisible = true }
    prepared = assert(profiles.Inspect(Encode(old))).settings
    assert(prepared.neutralContextEnabled == true and prepared.neutralNpcWorldVisible == false)
    assert(prepared.enemyContextEnabled == nil and prepared.friendlyNpcContextEnabled == nil)
    old.settings = { plateContextEnabled = true, neutralContextEnabled = false, neutralNpcWorldVisible = false,
        enemyNpcWorldVisible = true }
    prepared = assert(profiles.Inspect(Encode(old))).settings
    assert(prepared.neutralContextEnabled == false and prepared.neutralNpcWorldVisible == false)
    old.settings = {}
    assert(not next(assert(profiles.Inspect(Encode(old))).settings))
    -- A full profile inherits the enemy context. A current selection carries only the supplied fields.
    for _, visible in ipairs({ false, true }) do
        local values = { enemyContextEnabled = true, enemyNpcWorldVisible = not visible, neutralNpcWorldVisible = visible }
        local payload = { addon = "MSUF_Suite", module = "nameplates", format = 2, revision = S.MigrationRevision, settings = values }
        local _, full = IO.PrepareModuleProfile(Encode(payload), true)
        assert(full.neutralContextEnabled and full.neutralNpcWorldVisible == not visible)
        payload.nameplateSections = { layout = true }
        local text = Encode(payload)
        assert(S.SetMany("nameplates", { neutralContextEnabled = not visible, neutralNpcWorldVisible = not visible }))
        local preview = assert(profiles.Inspect(text))
        assert(preview.settings.neutralContextEnabled == nil and preview.settings.neutralNpcWorldVisible == visible,
            "a partial import replaced explicit neutral visibility with the enemy value")
        local encoded = Decode(preview.text).settings
        assert(encoded.neutralContextEnabled == nil and encoded.neutralNpcWorldVisible == visible)
        assert(profiles.Apply(text) and config.neutralContextEnabled == not visible and config.neutralNpcWorldVisible == visible)
        assert(profiles.RestorePrevious() and config.neutralNpcWorldVisible == not visible)
    end
    assert(P.ImportModule(original))
end
do
    for _, kind in ipairs(Suite.NameplateKinds.List) do
        local look, border, back = kind .. "Look", kind .. "BorderColor", kind .. "BackdropColor"
        assert(S.SetMany("nameplates", { [look] = 3, classStyle = true }))
        local edge, fill = config[border], config[back]
        assert(S.SetMany("nameplates", { [look] = 2, [border] = "123456", [back] = "654321", classStyle = true }))
        assert(config[border] == "123456" and config[back] == "654321")
        assert(S.Set("nameplates", look, 3))
        assert(config.classStyle and config[border] == edge and config[back] == fill, "single look missed palette for " .. kind)
        local full = Decode(assert(P.ExportModule("nameplates"))).settings
        assert(full[border] == config[border] and full[back] == config[back])
        assert(S.Set("nameplates", border, "abcdef") and not config.classStyle)
        assert(S.Set("nameplates", look, 2) and S.Set("nameplates", look, 3))
        assert(config[border] == "abcdef" and not config.classStyle)
    end
    assert(P.ImportModule(original))
end
do
    local opts = { nameplateSections = { layout = true, colors = true } }
    local values, native = { classStyle = true }, { classStyle = false }
    for _, kind in ipairs(Suite.NameplateKinds.List) do
        values[kind .. "BorderColor"], values[kind .. "BackdropColor"] = "abcdef", "987654"
        native[kind .. "Look"] = 2
    end
    local text = Encode({ addon = "MSUF_Suite", module = "nameplates", format = 2,
        revision = S.MigrationRevision, settings = values, nameplateSections = opts.nameplateSections })
    local function CheckDormant(settings, look)
        for _, kind in ipairs(Suite.NameplateKinds.List) do
            assert(settings[kind .. "Look"] == look)
            assert(settings[kind .. "BorderColor"] == "abcdef", "partial border replaced for " .. kind)
            assert(settings[kind .. "BackdropColor"] == "987654", "partial backdrop replaced for " .. kind)
        end
    end
    assert(S.SetMany("nameplates", native))
    local preview = assert(profiles.Inspect(text))
    CheckDormant(preview.settings, nil)
    CheckDormant(Decode(assert(IO.EncodeNameplateProfile(values, nil, nil, opts))).settings, nil)
    assert(profiles.Save("Dormant", preview.text, true))
    local saved = assert(profiles.Read("saved:Dormant"))
    CheckDormant(Decode(saved).settings, nil)
    local staged = Suite.CopyValue(Suite.DB.suite)
    local id, incoming = IO.PrepareModuleProfile(text, true)
    IO.MergeModuleSettings(staged, id, incoming)
    CheckDormant(staged.modules.nameplates, 2)
    assert(profiles.Apply(saved) and config.classStyle)
    CheckDormant(config, 2)
    CheckDormant(Decode(assert(P.ExportModule("nameplates"))).settings, 2)
    assert(profiles.RestorePrevious() and not config.classStyle)
    assert(S.Set("nameplates", "enemyLook", 3))
    local mixed = assert(profiles.Inspect(saved))
    local palette = Suite.DataTextLooks[Suite.SuiteLooks.indexes.classColor]
    assert(mixed.settings.enemyBorderColor == palette.border and mixed.settings.enemyBackdropColor == palette.background)
    assert(mixed.settings.neutralBorderColor == "abcdef" and mixed.settings.neutralBackdropColor == "987654")
    CheckDormant(Decode(mixed.text).settings, nil)
    assert(P.ImportModule(saved) and config.enemyBorderColor == palette.border and config.neutralBorderColor == "abcdef")
    assert(profiles.Delete("saved:Dormant") and P.ImportModule(original))
end
do
    local db = Suite.DB.suite
    local global, records = db.globalLook, db.moduleLooks
    for _, values in ipairs({ { enabled = true }, { enabled = true, classStyle = false } }) do
        local draft = { modules = { nameplates = Suite.CopyValue(config) } }
        IO.MergeModuleSettings(draft, "nameplates", values)
        assert(draft.moduleLooks == nil, "a missing look became an empty review change")
        draft.moduleLooks = { chat = "midnightDark", nameplates = "midnight" }
        IO.MergeModuleSettings(draft, "nameplates", values)
        assert(draft.moduleLooks.chat == "midnightDark" and draft.moduleLooks.nameplates == nil)
    end
    local function Pending(look, active)
        db.globalLook, db.moduleLooks = "midnight", {}
        assert(S.SetMany("nameplates", { enabled = false, enemyLook = 3, enemyBorderColor = "123456", classStyle = active }))
        db.globalLook = look
    end
    local function Activate(style, look, expected, active)
        Pending(look, active)
        local before = config.enemyBorderColor
        local text = assert(IO.EncodeNameplateProfile({ enabled = true, classStyle = style }, nil, nil, { nameplateSections = { layout = true } }))
        local preview = assert(profiles.Inspect(text))
        assert(Decode(preview.text).settings.classStyle == style)
        assert(db.moduleLooks.nameplates == "midnight" and not config.enabled, "preview settled the active look")
        local copy = Suite.CopyValue(db)
        local id, values = IO.PrepareModuleProfile(text, true)
        IO.MergeModuleSettings(copy, id, values)
        assert(profiles.Apply(text))
        assert(config.enabled and config.classStyle == expected, "activation overrode imported style for " .. tostring(look))
        if look then
            assert(db.moduleLooks.nameplates == look and copy.moduleLooks.nameplates == look, "unsettled look after activation")
        else
            assert(db.moduleLooks == nil and copy.moduleLooks == nil, "clearing the last look left empty records")
        end
        assert(copy.modules.nameplates.classStyle == expected)
        if look == nil and style == nil then assert(preview.settings.classStyle == nil)
        else assert(preview.settings.classStyle == expected) end
        assert(config.enemyBorderColor == (preview.settings.enemyBorderColor or before))
        assert(config.enemyBorderColor == copy.modules.nameplates.enemyBorderColor)
        if style == false then assert(config.enemyBorderColor == "123456") end
        assert(S.Set("nameplates", "enabled", false) and S.Set("nameplates", "enabled", true))
        assert(config.classStyle == expected and config.enemyBorderColor == copy.modules.nameplates.enemyBorderColor)
        assert(profiles.RestorePrevious() and not config.enabled and config.classStyle == active)
        assert(config.enemyBorderColor == before and db.moduleLooks.nameplates == "midnight")
        local job = assert(P.BeginImport(text))
        assert(not job:Step())
        local done, ok = job:Step()
        assert(done and ok and config.classStyle == expected and config.enemyBorderColor == copy.modules.nameplates.enemyBorderColor)
    end
    Activate(false, "classColor", false, false)
    Activate(true, "midnightDark", true, false)
    Activate(nil, "classColor", true, false)
    Activate(nil, "midnightDark", false, true)
    Activate(false, nil, false, false)
    Activate(nil, nil, false, false)
    Activate(nil, nil, true, true)
    Pending("midnightDark", true)
    local empty = assert(IO.EncodeNameplateProfile({}, nil, nil, { nameplateSections = { layout = true } }))
    assert(P.ImportModule(empty) and db.moduleLooks.nameplates == "midnight" and config.classStyle)
    assert(S.Set("nameplates", "enabled", true) and not config.classStyle)
    assert(P.ImportModule(original))
    db.globalLook, db.moduleLooks = global, records
end
do
    assert(S.SetMany("nameplates", { classStyle = true, enemyLook = 3, neutralLook = 2 }))
    local border = config.enemyBorderColor
    local full = assert(P.ExportModule("nameplates"))
    for _, group in ipairs({ "casts", "text", "auras", "colors" }) do
        local text = assert(P.ExportModule("nameplates", { nameplateSections = { [group] = true } }))
        local inspect = assert(profiles.Inspect(text))
        assert(#inspect.changes == 0 and inspect.settings.classStyle == nil)
        assert(profiles.Apply(text))
        assert(config.classStyle, group .. " disabled Class Style without changing a color")
        assert(profiles.RestorePrevious() and config.classStyle)
    end
    local function Check(settings, expected, group)
        local text = Encode({ addon = "MSUF_Suite", module = "nameplates", format = 2,
            revision = S.MigrationRevision, settings = settings, nameplateSections = group })
        local preview = assert(profiles.Inspect(text))
        local changed
        for _, change in ipairs(preview.changes) do
            if change.key == "classStyle" then changed = change.value end
        end
        assert(expected and changed == nil or not expected and changed == false, "incorrect Class Style preview")
        local staged = { schema = 1, revision = S.MigrationRevision, modules = { nameplates = Suite.CopyValue(config) } }
        local id, values = IO.PrepareModuleProfile(text, true)
        IO.MergeModuleSettings(staged, id, values)
        S.Normalize({ suite = staged })
        local job = assert(P.BeginImport(text))
        assert(not job:Step())
        local done, ok = job:Step()
        assert(done and ok and config.classStyle == expected and staged.modules.nameplates.classStyle == expected)
        for key, value in pairs(settings) do
            assert(config[key] == value and staged.modules.nameplates[key] == value, "lost imported " .. key)
        end
        assert(P.ImportModule(full) and config.classStyle and config.enemyBorderColor == border)
    end
    Check({ enemyCastHeight = 14, enemyNativeCastFillColor = "123456" }, true, { casts = true })
    Check({ enemyCasterColor = "123456", neutralBorderColor = "123456" }, true, { colors = true })
    Check({ enemyBorderColor = "123456" }, false, { colors = true })
    Check({ enemyBackdropColor = "234567" }, false, { colors = true })
    Check({ enemyLook = 2, enemyBorderColor = "123456" }, true, { layout = true, colors = true })
    Check({ neutralLook = 3, neutralBorderColor = "123456" }, false, { layout = true, colors = true })
    Check({ classStyle = false }, false, { layout = true })
    local sections = { layout = true, colors = true }
    local dormant = { neutralLook = 2, neutralBorderColor = "123456", neutralBackdropColor = "654321", classStyle = true }
    assert(S.SetMany("nameplates", dormant))
    local function Template(values)
        return assert(IO.EncodeNameplateProfile(values, nil, nil, { nameplateSections = sections }))
    end
    for _, key in ipairs({ "neutralBorderColor", "neutralBackdropColor" }) do
        local text = Template({ neutralLook = 3, [key] = dormant[key] })
        local preview = assert(profiles.Inspect(text))
        assert(preview.settings.classStyle == false, "the new palette would overwrite " .. key)
        assert(profiles.Apply(preview.text) and not config.classStyle and config[key] == dormant[key])
        assert(profiles.RestorePrevious() and config.classStyle and config.neutralLook == 2)
        local job = assert(P.BeginImport(text))
        assert(not job:Step())
        local done, ok = job:Step()
        assert(done and ok and not config.classStyle and config[key] == dormant[key])
        assert(S.SetMany("nameplates", dormant))
    end
    for _, values in ipairs({ { neutralLook = 3 }, { neutralLook = 3, neutralBorderColor = border },
        { neutralLook = 3, classStyle = true } }) do
        local preview = assert(profiles.Inspect(Template(values)))
        assert(#preview.changes == 3 and preview.settings.neutralBorderColor == border
            and preview.settings.neutralBackdropColor == config.enemyBackdropColor, "preview missed a derived frame color")
        assert(P.ImportModule(preview.text) and config.classStyle and config.neutralLook == 3)
        assert(config.neutralBorderColor == border and config.neutralBackdropColor == config.enemyBackdropColor)
        assert(S.SetMany("nameplates", dormant))
    end
    assert(P.ImportModule(full))
    for _, style in ipairs({ "omitted", false, true }) do
        local values = { enemyBorderColor = "123456", enemyCastHeight = 14 }
        if style ~= "omitted" then values.classStyle = style end
        local text = Encode({ addon = "MSUF_Suite", module = "nameplates", format = 2, revision = S.MigrationRevision,
            settings = values, nameplateSections = { layout = true, colors = true, casts = true } })
        local preview = assert(profiles.Inspect(text))
        local ok, key = profiles.Save("Partial palette", preview.text, true)
        assert(ok and profiles.Apply(assert(profiles.Read(key)), { nameplateSections = { layout = true, casts = true } }))
        assert(config.classStyle == (style ~= false) and config.enemyCastHeight == 14, "template persisted a preview-only switch")
        assert(profiles.RestorePrevious() and config.classStyle and profiles.Delete(key))
    end
    assert(S.SetMany("nameplates", { classStyle = false, enemyBorderColor = "123456" }))
    assert(P.ImportModule(full) and config.classStyle and config.enemyBorderColor == border)
    assert(S.Set("nameplates", "enemyNativeCastFillColor", "123456") and not config.classStyle)
    assert(P.ImportModule(original))
end
local selection = { nameplateSections = { auras = true } }
local partial = Decode(assert(IO.ExportModule("nameplates", selection)))
assert(partial.settings.enemyAurasOffsetX == 37 and partial.settings.enemyAurasOffsetY == -11)
assert(partial.settings.enemyHealthWidthDelta == nil and partial.nameplateCVars == nil and partial.nameplateShared == nil,
    "aura-only export included other scopes")
config.enemyAurasOffsetX, config.enemyHealthWidthDelta = 0, 200
assert(profiles.Apply(Encode(partial)))
assert(S.Config("nameplates").enemyAurasOffsetX == 37 and S.Config("nameplates").enemyHealthWidthDelta == 200,
    "aura-only import reset unselected layout settings")
local clear = profiles.FilterShared({ version = 1, clear = { "general.kickReadyStyle", "nameplates.fontKey" } }, { text = true })
assert(#clear.clear == 1 and clear.clear[1] == "nameplates.fontKey", "partial reset lost scope or reset an unrelated owner")
assert(IO.ApplyNameplateShared({ version = 1, nameplates = { fontSize = 18, nameFontSize = 19 } }))
assert(IO.ApplyNameplateShared({ version = 1, general = { kickReadyStyle = "fill" } }))
assert(Suite.DB.nameplateShared.nameplates.fontSize == 18, "cast-only import erased portable typography")
local changed = Decode(original)
changed.settings.enemyAurasOffsetX, changed.nameplateShared.nameplates.fontSize = 111, 44
changed.nameplateCVars.nameplateDebuffPadding = "22"
local beforeX, beforePadding, beforeFont = S.Config("nameplates").enemyAurasOffsetX, live.nameplateDebuffPadding, host.nameplates.fontSize
fail = true
assert(not P.ImportModule(Encode(changed)), "rejected shared settings were reported as successful")
assert(S.Config("nameplates").enemyAurasOffsetX == beforeX and live.nameplateDebuffPadding == beforePadding
    and host.nameplates.fontSize == beforeFont and config.retainedProfileMetadata == "keep",
    "shared failure left partial module or native state")
local failedPoint = assert(P.CaptureWorkbenchSkin())
failedPoint.nameplateSharedExact = nil
failedPoint.nameplateShared.nameplates.fontSize = 44
failedPoint.nameplateCVars.nameplateDebuffPadding = "29"
failedPoint.suite.modules.nameplates.enemyAurasOffsetX = 222
assert(not P.RestoreWorkbenchSkin(failedPoint, nil, "profile-workbench"), "workbench accepted rejected shared settings")
assert(S.Config("nameplates").enemyAurasOffsetX == beforeX and live.nameplateDebuffPadding == beforePadding
    and host.nameplates.fontSize == beforeFont, "workbench shared failure left partial state")
fail = false
available, fontScope = false, false
assert(P.ImportModule(original), "older host cannot import a nameplate setup")
assert(Suite.DB.nameplateSharedPending and Suite.DB.nameplateShared.nameplates.fontSize == 12
    and IO.lastNameplateReport.skippedShared.general, "older host lost portable values or skipped-status feedback")
local portable = Suite.NameplatePortableText.Resolve()
assert(portable.fontSize == 12 and portable.nameDisplayMax == 12)
local oldFormatter = Suite.HostBridge.NameFormatter
Suite.HostBridge.NameFormatter = function() return { Shared = function() error("legacy shared font override") end } end
assert(Suite.NameplateText.Shared(S.Config("nameplates")).fontSize == 12,
    "a legacy shared formatter masked the portable nameplate font")
Suite.HostBridge.NameFormatter = oldFormatter
local formatted = Suite.NameplatePortableText.Format({}, "Ravenous Twilight Shadowcaster", "ABBREV", 12, true, "RIGHT")
assert(formatted == "R. T. Shadowcaster", "portable name formatting failed")
local umlaut = string.char(195, 132)
local same = Suite.NameplatePortableText.Format({}, umlaut .. "rgerliches Land", "CUT", 4, false, "RIGHT")
assert(same == umlaut .. "rge", "portable truncation split a UTF-8 character")
available, fontScope = true, true
CreateFrame = function() return { RegisterEvent = function() end, UnregisterEvent = function() end, SetScript = function() end } end
assert(IO.StartNameplateProfile())
assert(not Suite.DB.nameplateSharedPending and host.nameplates.fontSize == 12, "pending host settings were not applied on upgrade")
assert(DB.Create("Other", true))
local other = DB.GetProfile("Other")
other.nameplateCVars = { nameplateDebuffPadding = "16" }
other.suite.modules.nameplates.nativeProfileMode = 2
assert(DB.Activate("Other") and live.nameplateDebuffPadding == "16", "retired Blizzard mode still skipped native settings")
other.nameplateCVars.nameplateDebuffPadding = "16"
assert(IO.ActivateNameplateCVars(other, true) and live.nameplateDebuffPadding == "16", "explicit import ignored native data")
local unavailable = Decode(assert(IO.ExportModule("nameplates")))
unavailable.nameplateCVars.nameplateMaxDistance = "48"
assert(P.ImportModule(Encode(unavailable)))
assert(Suite.DB.nameplateCVars.nameplateMaxDistance == "48"
    and Decode(assert(IO.ExportModule("nameplates"))).nameplateCVars.nameplateMaxDistance == "48",
    "unavailable native settings did not survive import and re-export")
assert(profiles.Save("Personal"))
local saved = assert(profiles.Read("saved:Personal"))
assert(profiles.Save("Duplicate", saved))
assert(profiles.Read("saved:Duplicate") == saved)
assert(profiles.Delete("saved:Personal") and not profiles.Read("saved:Personal"))
assert(not profiles.Delete("compact"), "built-in template was deleted")
local distinct = {}
for _, key in ipairs({ "compact", "tank", "dots", "pvp" }) do
    local builtin = Decode(assert(profiles.Read(key)))
    local shared = builtin.nameplateShared
    assert(shared.nameplates.fontOverride == false and not shared.nameplates.fontKey, "template overrides Shared fonts")
    assert(shared.clear and shared.clear[1] == "nameplates.fontKey", "template kept the previous nameplate font")
    assert(shared.general.kickReadyShowNameplates == true)
    assert(builtin.nameplateShared.general.kickReadyStyle == nil, "built-in replaced the shared castbar look")
    assert(builtin.nameplateCVars.nameplateDebuffPadding == "1", "built-in inherited a native setting")
    distinct[key] = builtin.settings
end
assert(distinct.compact.enemyHealthWidthDelta == 120 and distinct.tank.enemyTankMode and distinct.dots.auraScalePercent == 120
    and distinct.pvp.enemyFocusScaleEnabled, "built-in templates are incomplete")
fontScope = false
fontScope = false
local beforeTypography = Suite.CopyValue(Suite.DB.nameplateShared)
Suite.DB.nameplateShared = { version = 1, nameplates = { fontOverride = false, fontSize = 35 } }
assert(Suite.NameplatePortableText.Stored() == nil, "inherited typography still used an imported override")
Suite.DB.nameplateShared = { version = 1, nameplates = {
    fontOverride = true, fontSlug = true, boldText = true, fontMonochrome = true, textBackdrop = true } }
local slug = Suite.NameplatePortableText.Resolve()
assert(slug.fontFlags == "OUTLINE,SLUG" and not slug.fontShadow, "portable SLUG differs from the host resolver")
Suite.DB.nameplateShared = beforeTypography
-- Earlier options exposed the class resource for Enemy only. Bring an edited row
-- across once, respecting neutral settings and profiles without edit history.
do
    local revision = Support.MigrationStep(root, "NS.MigrateNeutralClassResource")
    local function Migrate(edited)
        local plates = { enemyTargetClassResource = true, enemyTargetClassResourceWidth = 131,
            enemyTargetClassResourceHeight = 8, enemyTargetClassResourceY = -9,
            neutralTargetClassResource = false, neutralTargetClassResourceWidth = 100,
            neutralTargetClassResourceHeight = 5, neutralTargetClassResourceY = -6 }
        local db = { schema = 1, revision = revision - 1, modules = { nameplates = plates },
            moduleState = { nameplates = { edited = edited } } }
        local copy = assert(Suite.ProfileIO.PrepareTable({ suite = db }, false)).suite.modules.nameplates
        Suite.Suite.Migrate(db)
        for _, suffix in ipairs({ "", "Width", "Height", "Y" }) do
            local key = "neutralTargetClassResource" .. suffix
            assert(copy[key] == plates[key], "preparing an older profile disagreed with login on " .. key)
        end
        return plates, db
    end
    local row, db = Migrate({ enemyTargetClassResource = true })
    assert(row.neutralTargetClassResource and row.neutralTargetClassResourceWidth == 131
        and row.neutralTargetClassResourceHeight == 8 and row.neutralTargetClassResourceY == -9,
        "an enabled Enemy row was lost on an untouched Neutral target")
    row.neutralTargetClassResource = false
    Suite.Suite.Migrate(db)
    assert(not row.neutralTargetClassResource, "a later Neutral opt-out was undone")
    assert(not Migrate({ enemyTargetClassResource = true, neutralTargetClassResource = true }).neutralTargetClassResource,
        "an explicit Neutral opt-out was overwritten")
    assert(not Migrate(nil).neutralTargetClassResource, "a profile without edit history was rewritten")
    assert(Migrate({ enemyTargetClassResource = true, neutralTargetClassResourceHeight = true }).neutralTargetClassResourceHeight == 5,
        "an edited Neutral height was overwritten")
end
-- A profile from before the split keeps its shared pattern in each rendered category.
do
    local legacy = { suite = { schema = 1, revision = Support.MigrationStep(root, "Steps.NameplateHighlightPatterns") - 1, modules = { nameplates = {
        targetPatternTexture = "legacy", targetPatternAlpha = 0, friendlyTargetPatternTexture = "",
    } } } }
    local imported = assert(Suite.ProfileIO.PrepareTable(legacy))
    local plates = imported.suite.modules.nameplates
    for _, scope in ipairs(Suite.NameplateExtensions.OpacityScopes) do
        assert(plates[scope .. "TargetPatternTexture"] == (scope == "friendly" and "" or "legacy"))
        assert(plates[scope .. "TargetPatternAlpha"] == 0)
    end
    assert(Suite.NameplateProfiles.FilterSettings(plates, { layout = true }).neutralTargetPatternTexture == "legacy")
end
-- Template history is local to the profile and preserves sparse inheritance.
do
    local fontCapability = Suite.HostBridge.HasNameplateFontSettings
    Suite.HostBridge.HasNameplateFontSettings = function() return true end
    available = true
    host.nameplates = { fontSize = 17, fontKey = "FRIZQT", fontOverride = true }
    host.general = { kickReadyStyle = "border" }
    Suite.DB.nameplateShared = nil
    Suite.DB.nameplateSharedPending = nil
    Suite.DB.suite.moduleLooks = Suite.DB.suite.moduleLooks or {}
    Suite.DB.suite.moduleLooks.nameplates = "midnightDark"
    config = S.Config("nameplates")
    config.protectImport, config.nativeProfileMode = true, 2
    local ownerName = DB.GetActiveProfileName()
    assert(profiles.Apply(assert(profiles.Read("compact"))))
    assert(S.Config("nameplates").protectImport and S.Config("nameplates").nativeProfileMode == 2,
        "template changed profile import preferences")
    assert(profiles.CanRestore() and not host.nameplates.fontKey and host.nameplates.fontOverride == false)
    assert(DB.Create("UndoOther", true) and DB.Activate("UndoOther"))
    assert(not profiles.CanRestore() and not profiles.RestorePrevious(), "template undo crossed profile ownership")
    assert(DB.Activate(ownerName) and profiles.RestorePrevious())
    assert(host.nameplates.fontSize == 17 and host.nameplates.fontKey == "FRIZQT" and host.nameplates.fontOverride == true
        and host.general.kickReadyAutoSize == nil, "template undo lost the old font or pinned inherited cast settings")
    assert(Suite.DB.nameplateShared == nil and Suite.DB.nameplateSharedPending == nil
        and Suite.DB.suite.moduleLooks.nameplates == "midnightDark", "template undo retained added metadata")
    assert(profiles.RestorePrevious() and not host.nameplates.fontKey and host.nameplates.fontOverride == false,
        "template redo no longer follows Shared")
    assert(profiles.RestorePrevious())
    Suite.HostBridge.HasNameplateFontSettings = fontCapability
end
-- Unsupported host sections retain exact stored history and merge into new profiles.
do
    available = false
    Suite.DB.nameplateShared = { version = 1, nameplates = { fontSize = 21 }, general = { kickReadyStyle = "border" } }
    Suite.DB.nameplateSharedPending = { nameplates = true }
    local point = assert(P.CaptureWorkbenchSkin())
    assert(IO.ApplyNameplateShared({ version = 1, nameplates = { fontSize = 44, fontKey = "EXPRESSWAY" } }))
    assert(P.RestoreWorkbenchSkin(point, nil, "profile-workbench"))
    assert(Suite.DB.nameplateShared.nameplates.fontSize == 21 and Suite.DB.nameplateShared.nameplates.fontKey == nil
        and Suite.DB.nameplateSharedPending.nameplates and not Suite.DB.nameplateSharedPending.general,
        "old-host Workbench restore retained later stored settings")
    assert(profiles.Apply(assert(profiles.Read("compact"))))
    assert(profiles.RestorePrevious())
    assert(Suite.DB.nameplateShared.nameplates.fontSize == 21 and Suite.DB.nameplateShared.nameplates.fontKey == nil
        and Suite.DB.nameplateSharedPending.nameplates and not Suite.DB.nameplateSharedPending.general,
        "old-host template undo retained later stored settings")
    casting.nameplateShared = { version = 1, general = { kickReadyStyle = "fill" }, clear = { "general.kickReadyOffsetX" } }
    assert(P.ImportModuleIntoNew("CastsOnlyNew", Encode(casting)))
    assert(Suite.DB.nameplateShared.nameplates.fontSize == 21 and Suite.DB.nameplateShared.general.kickReadyStyle == "fill"
        and Suite.DB.nameplateShared.clear[1] == "general.kickReadyOffsetX", "new-profile cast import erased inherited typography")
    local job = assert(P.BeginImport(Encode(casting), "CastsOnlyStaged"))
    local done, ok
    repeat done, ok = job:Step() until done
    assert(ok and Suite.DB.nameplateShared.nameplates.fontSize == 21, "staged cast import erased inherited typography")
    available = true
end
assert(not Suite.SuiteCatalog.nameplates.rules.enemyFillTexture, "retired texture finish is still in the catalog")
local textureRule = Suite.SuiteCatalog.nameplates.rules.enemyNativeHealthFillTexture
assert(profiles.SettingGroup("enemyNativeHealthFillTexture", textureRule) == "layout", "health textures exported as typography")
assert(not profiles.Save("Duplicate", saved), "save silently overwrote a named template")
assert(profiles.Save("Duplicate", saved, true), "explicit template update failed")
do
    local notify = Suite.ProfileVariants.AfterMutation
    local previousWidth = S.Config("nameplates").enemyHealthWidthDelta
    Suite.ProfileVariants.AfterMutation = function() error("injected post-commit redraw failure") end
    assert(profiles.Apply(assert(profiles.Read("compact"))) and profiles.CanRestore(),
        "post-commit redraw failure discarded committed template undo")
    assert(profiles.RestorePrevious() and S.Config("nameplates").enemyHealthWidthDelta == previousWidth,
        "post-commit redraw failure discarded completed template restore")
    Suite.ProfileVariants.AfterMutation = notify
end
do
    local oldProfile = DB.GetActiveProfileName()
    local oldMode = S.Config("nameplates").nativeProfileMode
    S.Config("nameplates").nativeProfileMode = 2
    local before = live.nameplateDebuffPadding
    local rejected = Decode(original)
    rejected.nameplateCVars.nameplateDebuffPadding = "37"
    rejected.nameplateShared.nameplates.fontSize = 44
    fail = true
    assert(not P.ImportModuleIntoNew("RejectedModeTwo", Encode(rejected)))
    assert(DB.GetActiveProfileName() == oldProfile and live.nameplateDebuffPadding == before
        and not DB.GetProfile("RejectedModeTwo"), "new-profile failure lost the live mode-two Blizzard baseline")
    local job = assert(P.BeginImport(Encode(rejected), "RejectedModeTwoStaged"))
    local done, ok
    repeat done, ok = job:Step() until done
    assert(not ok and DB.GetActiveProfileName() == oldProfile and live.nameplateDebuffPadding == before
        and not DB.GetProfile("RejectedModeTwoStaged"), "staged failure lost the live mode-two Blizzard baseline")
    fail = false
    S.Config("nameplates").nativeProfileMode = oldMode
end
do
    local look, global = Suite.DB.suite.moduleLooks.nameplates, Suite.DB.suite.globalLook
    Suite.DB.suite.globalLook, Suite.DB.suite.moduleLooks.nameplates = "midnight", "midnightDark"
    assert(profiles.Apply(assert(profiles.Read("compact"))))
    Suite.DB.suite.moduleLooks.nameplates = "cleanModern"
    local apply, broken = S.Apply, false
    S.Apply = function()
        if Suite.DB.suite.moduleLooks.nameplates == "midnightDark" then broken = true end
        if broken then error("injected repeating nameplate repaint failure") end
        return true
    end
    assert(not profiles.RestorePrevious(), "repeating renderer failure was accepted")
    S.Apply = apply
    assert(broken and Suite.DB.suite.moduleLooks.nameplates == "cleanModern", "failed undo leaked its look record")
    assert(profiles.RestorePrevious())
    Suite.DB.suite.globalLook, Suite.DB.suite.moduleLooks.nameplates = global, look
end
do
    local text = assert(IO.EncodeNameplateProfile({ neutralLook = 3, neutralBorderColor = "123456" }, nil, nil,
        { nameplateSections = { layout = true, colors = true } }))
    local function ImportNew(name, template, queued)
        if queued then
            local job = assert(P.BeginImport(template, name))
            local done, ok
            repeat done, ok = job:Step() until done
            assert(ok)
        else
            assert(P.ImportModuleIntoNew(name, template))
        end
        assert(P.Active() == name)
        return S.Config("nameplates")
    end
    for _, name in ipairs({ "PaletteDirect", "PaletteJob" }) do
        assert(S.SetMany("nameplates", { neutralLook = 2, neutralBorderColor = "123456", classStyle = true }))
        local old = S.Config("nameplates")
        local new = ImportNew(name, text, name == "PaletteJob")
        assert(new.neutralLook == 3 and not new.classStyle and new.neutralBorderColor == "123456")
        assert(old.neutralLook == 2 and old.classStyle and old.neutralBorderColor == "123456")
    end
    local activation = assert(IO.EncodeNameplateProfile({ enabled = true }, nil, nil, { nameplateSections = { layout = true } }))
    for _, name in ipairs({ "EnableDirect", "EnableJob" }) do
        local old = Suite.DB.suite
        old.globalLook = "midnight"
        assert(S.SetMany("nameplates", { enabled = false, enemyLook = 3, enemyBorderColor = "ff0000", classStyle = false }))
        old.globalLook = nil
        local new = ImportNew(name, activation, name == "EnableJob")
        local db = Suite.DB.suite
        assert(old ~= db and not old.modules.nameplates.enabled and old.moduleLooks.nameplates == "midnight")
        assert(new.enabled and not new.classStyle and new.enemyBorderColor == "ff0000")
        assert(not (db.moduleLooks and db.moduleLooks.nameplates), "new profile retained the previous look")
        assert(S.Set("nameplates", "enabled", false))
        db.globalLook = "midnight"
        assert(S.Set("nameplates", "enabled", true) and new.enemyBorderColor == Suite.DataTextLooks[Suite.SuiteLooks.indexes.midnight].border)
    end
end
local npcColor = Suite.HostBridge.NPCNameColor
Suite.HostBridge.NPCNameColor = function(kind) assert(kind == "enemy") return .7, .2, .1 end
local red, green, blue = Suite.NameplatePortableText.SampleColor({ sampleNPC = true,
    MSUFSpec = { portable = { npcNameRed = true }, textColor = { r = 1, g = 1, b = 1, a = .8 } } })
assert(red == .7 and green == .2 and blue == .1, "NPC color preview ignored the host reaction palette")
Suite.HostBridge.NPCNameColor = npcColor
local encoder = MSUF_EncodeCompactTable
MSUF_EncodeCompactTable = function() return string.rep("X", IO.maxExportBytes) end
assert(not IO.ExportProfile(), "full Suite export exceeds the actual import text limit")
MSUF_EncodeCompactTable = encoder
combat = true
assert(not profiles.Save("Combat") and not profiles.Apply(original), "template edit bypassed combat refusal")
combat = false
print("Nameplate profiles: scoped round trips, shared rollback, old hosts, UTF-8, native modes and deterministic templates passed")
