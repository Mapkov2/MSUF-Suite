local _, Suite = ...
local Settings = {}
Suite.NameplateHostSettings = Settings
local IsSecret = Suite.IsSecret

-- Portable settings are restricted to the two owners that draw nameplate text
-- and interrupt readiness. A missing section leaves that owner unchanged.
local NAME_COLOR_KEYS = { nameColorMode = true, nameClassColor = true, npcNameRed = true, nameNpcClassColor = true }
local SCHEMA = {
    general = {
        kickReadyShowNameplates = { "boolean" },
        kickReadyStyle = { "enum", { border = true, box = true, fill = true } },
        kickReadyAutoSize = { "boolean" },
        kickReadySize = { "number", 8, 80 },
        kickReadyAnchor = { "enum", { LEFT = true, RIGHT = true, TOP = true, BOTTOM = true,
            TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true, CENTER = true } },
        kickReadyOffsetX = { "number", -2000, 2000 },
        kickReadyOffsetY = { "number", -2000, 2000 },
        kickReadyTimeMarker = { "boolean" },
        kickReadyTimeSegment = { "boolean" },
        kickReadyColor = { "color" },
        kickNotReadyColor = { "color" },
        castbarOutlineThickness = { "number", 0, 12 },
        castbarTexture = { "string", 256 },
        castbarInterruptibleColor = { "string", 128 },
        castbarNonInterruptibleColor = { "string", 128 },
        castbarInterruptUnavailableColor = { "string", 128 },
        castbarInterruptibleR = { "number", 0, 1 },
        castbarInterruptibleG = { "number", 0, 1 },
        castbarInterruptibleB = { "number", 0, 1 },
        castbarNonInterruptibleR = { "number", 0, 1 },
        castbarNonInterruptibleG = { "number", 0, 1 },
        castbarNonInterruptibleB = { "number", 0, 1 },
        castbarInterruptUnavailableR = { "number", 0, 1 },
        castbarInterruptUnavailableG = { "number", 0, 1 },
        castbarInterruptUnavailableB = { "number", 0, 1 },
    },
    nameplates = {
        fontOverride = { "boolean" },
        fontStyle = { "owners" },
        fontKey = { "string", 256 },
        fontSize = { "number", 1, 200 },
        nameFontSize = { "number", 1, 200 },
        noOutline = { "boolean" },
        boldText = { "boolean" },
        fontMonochrome = { "boolean" },
        fontSlug = { "boolean" },
        textBackdrop = { "boolean" },
        fontShadowOpacity = { "number", 0.2, 1 },
        fontShadowDistance = { "number", 1, 2 },
        fontShadowStrength = { "enum", { SOFT = true, NORMAL = true, DEEP = true } },
        fontTextAlpha = { "number", 0.7, 1 },
        fontBaselineOffset = { "number", -4, 4 },
        nameFormat = { "enum", { FULL = true, CUT = true, ABBREV = true, ABBREV_CUT = true } },
        shortenNames = { "boolean" },
        shortenNameClipSide = { "enum", { LEFT = true, RIGHT = true } },
        shortenNameMaxChars = { "number", 4, 40 },
        shortenNameShowDots = { "boolean" },
        nameColorMode = { "enum", { DEFAULT = true, CLASS = true, CUSTOM = true } },
        nameClassColor = { "boolean" },
        npcNameRed = { "boolean" },
        nameNpcClassColor = { "boolean" },
        nameColorR = { "number", 0, 1 },
        nameColorG = { "number", 0, 1 },
        nameColorB = { "number", 0, 1 },
        fontColorR = { "number", 0, 1 },
        fontColorG = { "number", 0, 1 },
        fontColorB = { "number", 0, 1 },
    },
}

local COLOR_KEYS = { [1] = true, [2] = true, [3] = true, [4] = true,
    ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true, r = true, g = true, b = true, a = true }
local COLOR_CHANNELS = { "r", "g", "b", "a" }

local function PlainTable(value)
    return not IsSecret(value) and type(value) == "table" and getmetatable(value) == nil
end

local function NumberInRange(value, minimum, maximum)
    return not IsSecret(value) and type(value) == "number" and value >= minimum and value <= maximum
end

local function NormalizeColor(value)
    if not PlainTable(value) then return nil end
    for key in pairs(value) do
        if IsSecret(key) or not COLOR_KEYS[key] then return nil end
    end
    local out = {}
    for index = 1, 4 do
        local channel = value[index]
        if IsSecret(channel) then return nil end
        if channel == nil then channel = value[tostring(index)] end
        if IsSecret(channel) then return nil end
        if channel == nil then channel = value[COLOR_CHANNELS[index]] end
        if IsSecret(channel) then return nil end
        if channel == nil and index == 4 then channel = 1 end
        if not NumberInRange(channel, 0, 1) then return nil end
        out[index] = channel
    end
    return out
end

local function NormalizeField(value, spec)
    if IsSecret(value) then return nil end
    local kind = spec[1]
    if kind == "boolean" then
        if type(value) == "boolean" then return value end
    elseif kind == "number" then
        if NumberInRange(value, spec[2], spec[3]) then return value end
    elseif kind == "string" then
        if type(value) == "string" and #value > 0 and #value <= spec[2] and not value:find("%c") then return value end
    elseif kind == "enum" then
        if type(value) == "string" and spec[2][value] then return value end
    elseif kind == "owners" and PlainTable(value) then
        local owners = {}
        for key, own in pairs(value) do
            if IsSecret(key) or not NAME_COLOR_KEYS[key] or IsSecret(own) or type(own) ~= "boolean" then return nil end
            owners[key] = own
        end
        return owners
    elseif kind == "color" then
        return NormalizeColor(value)
    end
end

local function NormalizeSection(section, schema)
    if not PlainTable(section) then return nil end
    local out = {}
    for key, value in pairs(section) do
        if IsSecret(key) or type(key) ~= "string" or not schema[key] then return nil end
        local normalized = NormalizeField(value, schema[key])
        if normalized == nil then return nil end
        out[key] = normalized
    end
    return out
end

local function NormalizeClear(clear, out)
    if not PlainTable(clear) then return nil end
    local result, seen, count = {}, {}, 0
    for index, path in pairs(clear) do
        if not NumberInRange(index, 1, 80) or index % 1 ~= 0 then return nil end
        if IsSecret(path) or type(path) ~= "string" then return nil end
        local section, key = path:match("^(%a+)%.(%w+)$")
        if not section or not SCHEMA[section] or not SCHEMA[section][key] or seen[path] then return nil end
        if out[section] and out[section][key] ~= nil then return nil end
        seen[path], count = true, count + 1
        result[index] = path
    end
    if count ~= #result then return nil end
    table.sort(result)
    return result
end

function Settings.Normalize(payload)
    if IsSecret(payload) then return nil, "invalid" end
    if payload == nil then return nil end
    if not PlainTable(payload) then return nil, "invalid" end
    local version = payload.version
    if IsSecret(version) or version ~= nil and version ~= 1 then return nil, "invalid" end
    local out = { version = 1 }
    for key, value in pairs(payload) do
        if IsSecret(key) or type(key) ~= "string" then return nil, "invalid" end
        if SCHEMA[key] then
            out[key] = NormalizeSection(value, SCHEMA[key])
            if not out[key] then return nil, "invalid" end
        elseif key ~= "version" and key ~= "clear" then
            return nil, "invalid"
        end
    end
    local clear = payload.clear
    if IsSecret(clear) then return nil, "invalid" end
    if clear ~= nil then
        out.clear = NormalizeClear(clear, out)
        if not out.clear then return nil, "invalid" end
    end
    return out
end

-- Captures can come from a newer host or pre-validation saved data. Filter
-- each field independently; pasted imports continue through strict Normalize.
function Settings.Capture(payload)
    if not PlainTable(payload) then return nil end
    local out = { version = 1 }
    for section, schema in pairs(SCHEMA) do
        if PlainTable(payload[section]) then
            local values = {}
            for key, rule in pairs(schema) do
                local value = NormalizeField(payload[section][key], rule)
                if value ~= nil then values[key] = value end
            end
            out[section] = values
        end
    end
    if PlainTable(payload.clear) then
        local clear, seen = {}, {}
        for _, path in pairs(payload.clear) do
            if not IsSecret(path) and type(path) == "string" then
                local section, key = path:match("^(%a+)%.(%w+)$")
                if section and SCHEMA[section] and SCHEMA[section][key] and not seen[path]
                    and not (out[section] and out[section][key] ~= nil) then
                    seen[path], clear[#clear + 1] = true, path
                end
            end
        end
        table.sort(clear)
        out.clear = clear
    end
    return out
end

local HostBridge = Suite.HostBridge

-- The settings provider is optional on older hosts and may be published late.
local function NameplateSettingsProvider()
    local get = HostBridge.NameplateSettingsGetter()
    if type(get) ~= "function" then return nil end
    local provider = get()
    return type(provider) == "table" and provider.version == 1 and provider or nil
end

function HostBridge.HasNameplateSettings()
    return NameplateSettingsProvider() ~= nil
end

function HostBridge.HasNameplateFontSettings()
    local provider = NameplateSettingsProvider()
    return provider ~= nil and type(provider.HasFontScope) == "function" and provider.HasFontScope() == true
end

function HostBridge.CaptureNameplateSettings(profileName)
    local provider = NameplateSettingsProvider()
    if not provider then return nil, "unavailable" end
    local payload, reason, snapshot = provider.Capture(profileName)
    return Settings.Capture(payload), reason, Settings.Capture(snapshot)
end

function HostBridge.ResolveNameplateTypography(overrides, profileName)
    local provider = NameplateSettingsProvider()
    if not provider or type(provider.ResolveTypography) ~= "function" then return nil end
    local resolved, reason = provider.ResolveTypography(overrides, profileName)
    local captured = Settings.Capture({ nameplates = resolved })
    return captured and captured.nameplates, reason
end

function HostBridge.NormalizeNameplateSettings(payload)
    return Suite.NameplateHostSettings.Normalize(payload)
end

function HostBridge.ApplyNameplateSettings(payload, transition)
    local normalized, reason = HostBridge.NormalizeNameplateSettings(payload)
    if reason then return false, reason end
    if normalized == nil then return true end
    if Suite.InCombat(transition) or Suite.IsCombatLocked() then return false, "combat" end
    local provider = NameplateSettingsProvider()
    if not provider then return false, "unavailable" end
    local fonts = HostBridge.HasNameplateFontSettings()
    local fallback = not fonts and normalized.nameplates ~= nil
    if not fonts then
        normalized.nameplates = nil
        local clear = {}
        for _, path in ipairs(normalized.clear or {}) do
            if path:sub(1, 11) == "nameplates." then fallback = true else clear[#clear + 1] = path end
        end
        normalized.clear = #clear > 0 and clear or nil
    end
    local ok, result = provider.Apply(normalized)
    if not ok then return false, result end
    local report = type(result) == "table" and result or {}
    report.fontFallback = fallback
    return true, report
end

-- A direct edit owns only its changed fields. Keep independent name colors,
-- and clear dormant settings in the same transaction so they cannot reappear.
-- Preview needs resolved values. Explicitly enabling the saved style restores it.
function Settings.FontEdit(current, stored, changes, trial)
    local first = not (stored and stored.fontOverride == true)
    local values, clear = { fontOverride = true }
    local restore = first and changes.fontOverride == true
    if trial then
        for key, value in pairs(first and current or stored) do values[key] = value end
        values.fontOverride = true
    end
    if first or trial then
        local owners, prior = {}, stored and stored.fontStyle or {}
        for key in pairs(NAME_COLOR_KEYS) do
            if changes[key] ~= nil then owners[key] = true
            elseif not first then owners[key] = prior[key]
            elseif restore then owners[key] = prior[key] == true or (prior[key] == nil and stored ~= nil and stored[key] ~= nil)
            else
                owners[key] = prior[key] == true
                if trial and stored then values[key] = stored[key] end
            end
        end
        values.fontStyle = owners
        if first and stored and not restore and not trial then
            for key in pairs(stored) do
                local rgb = owners.nameColorMode and (key == "nameColorR" or key == "nameColorG" or key == "nameColorB")
                if values[key] == nil and changes[key] == nil and not owners[key] and not rgb then
                    clear = clear or {}
                    clear[#clear + 1] = "nameplates." .. key
                end
            end
        end
    end
    for key, value in pairs(changes) do values[key] = value end
    return values, clear
end

-- Cold editors enumerate this schema instead of maintaining another field list.
function Settings.Keys(section)
    local keys = {}
    if IsSecret(section) or type(section) ~= "string" then return keys end
    for key in pairs(SCHEMA[section] or {}) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

local NPC_KINDS = { friendly = true, neutral = true, enemy = true, dead = true }

function HostBridge.NPCNameColor(unitOrKind)
    if not Suite.Public(unitOrKind) or type(unitOrKind) ~= "string" then return end
    local colors = HostBridge.NPCColors()
    if not colors or type(colors.GetNPCColor) ~= "function" then return end
    local kind = NPC_KINDS[unitOrKind] and unitOrKind
    if not kind then
        -- UnitDocumentation, live and forever: public unit tokens, nullable reaction.
        local dead = UnitIsDeadOrGhost(unitOrKind)
        if not Suite.Public(dead) then return end
        if dead then
            kind = "dead"
        else
            local reaction = UnitReaction(unitOrKind, "player")
            if not Suite.Finite(reaction) then return end
            kind = reaction >= 5 and "friendly" or reaction == 4 and "neutral" or "enemy"
        end
    end
    return colors.GetNPCColor(kind)
end

-- The host getter also supplies defaults. An explicitly saved green must
-- still win when Blizzard gives this particular friendly NPC a different bar.
function HostBridge.HasFriendlyNPCColor()
    local db = HostBridge.CurrentFrameProfile()
    return db and db.npcColors and db.npcColors.friendly ~= nil
end

-- MSUF unit frame NPC coloring (Colors > NPC colors) for nameplates that share
-- it (enemyUnitFrameColors). UnitNPCKind mirrors the unit frames' bar and name
-- rule (MSUF_UF_Elements_BarsCommon UnitNPCKind): a mob someone else tagged
-- reads "tapped", a non-neutral NPC its type in type mode, any other NPC its
-- reaction. Nil for players, and for a name the unit frames leave uncolored.
local NPC_TYPE = { normal = "npcRegular", trivial = "npcRegular", minus = "npcRegular", worldboss = "npcBoss" }
local npcReference, npcInstance, npcLieutenant

local function ReadPublic(api, ...)
    local value = api(...)
    if Suite.Public(value) then return value end
end

-- The level an elite is measured against: the expansion's maximum in a
-- dungeon, else the player's. A lieutenant level is kept per context.
local function NPCReferenceLevel()
    local inInstance, instanceType = IsInInstance()
    if not Suite.Public(inInstance) or not inInstance or not Suite.Public(instanceType) then instanceType = nil end
    local level
    if instanceType == "party" and GetMaximumExpansionLevel then
        level = ReadPublic(GetMaxLevelForExpansionLevel, GetMaximumExpansionLevel())
    end
    if not Suite.Finite(level) then level = ReadPublic(UnitEffectiveLevel, "player") end
    if not Suite.Finite(level) then level = nil end
    if level ~= npcReference or instanceType ~= npcInstance then
        npcReference, npcInstance, npcLieutenant = level, instanceType, nil
    end
    return level
end

local function NPCEliteKind(unit)
    if ReadPublic(UnitIsBossMob, unit) == true then return "npcBoss" end
    local level = ReadPublic(UnitEffectiveLevel, unit)
    if not Suite.Finite(level) then level = nil end
    -- Forever can report an unknown effective level for an ordinary high-level elite.
    if level == -1 and Suite.Client.isForever then
        local actual = ReadPublic(UnitLevel, unit)
        if Suite.Finite(actual) and actual > 0 then level = actual end
    end
    if level == -1 then return "npcBoss" end
    local reference = NPCReferenceLevel()
    if UnitIsLieutenant and ReadPublic(UnitIsLieutenant, unit) == true
        or level and reference and level == reference + 1 then
        npcLieutenant = level
        return "npcMiniboss"
    end
    if level and (reference and level == reference + 2 or npcLieutenant and level == npcLieutenant + 1) then
        return "npcBoss"
    end
    local mana = Enum.PowerType.Mana
    local caster = UnitHasPowerType and ReadPublic(UnitHasPowerType, unit, mana)
    if caster == nil then caster = ReadPublic(UnitPowerType, unit) == mana end
    return caster and "npcCaster" or "npcMelee"
end

function HostBridge.NPCColoring()
    local db = HostBridge.CurrentFrameProfile()
    return db and db.general
end

function HostBridge.UnitNPCKind(unit, forText)
    local general = HostBridge.NPCColoring()
    if not general or not Suite.Public(unit) or ReadPublic(UnitIsPlayer, unit) ~= false then return nil end
    local typeMode = general.npcColorMode == "type" and general[forText and "npcTypeColorText" or "npcTypeColorBar"] ~= false
    if forText and not typeMode and general.npcNameRed ~= true then return nil end
    local host = HostBridge.Namespace()
    local client = host and host.Client
    if general.tapDeniedGray ~= false and not (client and client.SupportsTapDenied == false)
        and ReadPublic(UnitIsTapDenied, unit) == true and ReadPublic(UnitPlayerControlled, unit) ~= true then
        return "tapped"
    end
    local reaction = ReadPublic(UnitReaction, unit, "player")
    local selection = UnitSelectionType and ReadPublic(UnitSelectionType, unit)
    local neutral = selection == 2 or selection == nil and reaction == 4
    if typeMode and not neutral then
        local classification = ReadPublic(UnitClassification, unit)
        local kind = classification == "elite" and NPCEliteKind(unit) or NPC_TYPE[classification]
        if kind then return kind end
    end
    if ReadPublic(UnitIsDeadOrGhost, unit) == true then return "dead" end
    if Suite.Finite(reaction) and reaction >= 5 then return "friendly" end
    return reaction == 4 and "neutral" or "enemy"
end

-- The unit frames' color of a kind, as their bars read it.
function HostBridge.NPCKindColor(kind)
    local host = HostBridge.Namespace()
    local fast = host and host.PublicGlobals and host.PublicGlobals.MSUF_UFCore_GetNPCReactionColorFast
    if fast then return fast(kind) end
    local colors = HostBridge.NPCColors()
    if colors and colors.GetNPCColor then return colors.GetNPCColor(kind) end
end

-- Reuse only the conversion. Always read and validate the current host color.
local floor, format = math.floor, string.format
local lastR, lastG, lastB, lastHex
function HostBridge.NPCKindHex(kind)
    local r, g, b = HostBridge.NPCKindColor(kind)
    local finite = Suite.Finite
    if not (finite(r) and finite(g) and finite(b)) then return nil end
    if r == lastR and g == lastG and b == lastB then return lastHex end
    local hex = format("%02x%02x%02x", floor(r * 255 + .5), floor(g * 255 + .5), floor(b * 255 + .5))
    lastR = r
    lastG = g
    lastB = b
    lastHex = hex
    return hex
end

-- What the shared NPC colors come from, as one value to compare: the rules of UnitNPCKind and the color of each kind.
local NPC_COLOR_KINDS = { "npcBoss", "npcMiniboss", "npcCaster", "npcMelee", "npcRegular", "neutral", "enemy",
    "friendly", "dead", "tapped" }
function HostBridge.NPCColorKey()
    local general = HostBridge.NPCColoring()
    if not general then return nil end
    local parts = { tostring(general.npcColorMode == "type"), tostring(general.npcTypeColorBar ~= false),
        tostring(general.npcTypeColorText ~= false), tostring(general.npcNameRed == true), tostring(general.tapDeniedGray ~= false) }
    for _, kind in ipairs(NPC_COLOR_KINDS) do parts[#parts + 1] = HostBridge.NPCKindHex(kind) or "" end
    return table.concat(parts, ",")
end

-- A nameplate role's fill color for a sample (the preview): the unit frames'
-- color of that kind of NPC when the plates share it, else the role's own.
local ROLE_KIND = { Melee = "npcMelee", Caster = "npcCaster", Miniboss = "npcMiniboss", Boss = "npcBoss",
    Trivial = "npcRegular", Neutral = "neutral", Tapped = "tapped" }
-- scope: the plate type whose stored settings config holds (the settings table or a view); without it config is
-- one plate type's view, which holds the type's own values under the names they had before the types split.
function HostBridge.NameplateRoleHex(config, role, scope)
    local shared, own, split = "enemyUnitFrameColors", "enemy" .. role .. "Color", role == "Quest" and "questReactionColors"
    local Key = scope and Suite.NameplateKinds.Key
    -- Separate quest colors belong to the reaction, which is the plate type (Roles.Base questNeutral).
    if split and config[Key and Key(scope, split) or split] then
        own = scope == "neutral" and "questNeutralColor" or "questHostileColor"
    end
    if Key then shared, own = Key(scope, shared), Key(scope, own) end
    local kind, general = config[shared] and ROLE_KIND[role], HostBridge.NPCColoring()
    if kind and general then
        local typed = general.npcColorMode == "type" and general.npcTypeColorBar ~= false
        local host = HostBridge.Namespace()
        local tapping = general.tapDeniedGray ~= false and not (host and host.Client and host.Client.SupportsTapDenied == false)
        if kind:find("^npc") and not typed or kind == "tapped" and not tapping then kind = "enemy" end
        local hex = HostBridge.NPCKindHex(kind)
        if hex then return hex end
    end
    return config[own]
end

function HostBridge.HasNameplateFontsMenu(M)
    local formatter = HostBridge.NameFormatter()
    local bridge = M.SearchBridge
    return formatter and formatter.Nameplates and M.pages and M.pages.opt_fonts
        and bridge and bridge.OpenSearchTarget
end

-- Menu2 applies the scope as view state and resolves the real section on both
-- cold and cached pages. The Suite never writes the host profile.
function HostBridge.IsNameplateFontScope()
    local profile = HostBridge.CurrentFrameProfile()
    return profile and profile.general and profile.general._fontScopeKey == "nameplates"
end

function HostBridge.NameplateFontsTarget(section)
    return "opt_fonts", { sectionId = section }, { general = { _fontScopeKey = "nameplates" } }
end

function HostBridge.OpenNameplateFonts(M, section, settingKey)
    local page, target, route = HostBridge.NameplateFontsTarget(section)
    target.settingKey = settingKey
    local called, opened = M.SearchBridge.OpenSearchTarget(page, nil, nil, nil, route, target)
    return called and opened
end

