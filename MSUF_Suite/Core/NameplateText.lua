local _, NS = ...
-- The functions that take a config read the settings by the names of a side (enemy*, friendly*): pass the settings
-- view of a plate type (NameplateKinds.Views), which holds that type's own value under those names.
local Text = {}
NS.NameplateText = Text
local MODE_FULL, MODE_CUT = "FULL", "CUT"
local MODES = { MODE_FULL, MODE_CUT, "ABBREV", "ABBREV_CUT" }
Text.Suffixes = { "NameFormat", "NameMaxChars", "NameClipSide", "NameNoEllipsis", "NameColorEnabled", "NameColor" }

Text.StyleSuffixes = { "TextEnabled", "CustomFont", "NameFont", "NameSize", "TextOutline", "TextShadow" }

-- 1 retains the native name layout. Other choices pin the label to the health bar.
function Text.NameAnchor(config, prefix)
    return NS.AnchorPoints[(config[prefix .. "NameRelativeAnchor"] or 1) - 1]
end

function Text.Limited(value) return value == 2 or value == 4 end

local function FontProvider(config)
    local formatter = NS.HostBridge.NameFormatter()
    return formatter and (formatter.Nameplates or config.nameTextUseCustomSettings ~= true and formatter.Shared)
end

-- Whether there is an MSUF font for nameplates; the Candies look (1) keeps the Suite's own text all the same.
function Text.HasSharedFont(config)
    return FontProvider(config) ~= nil or NS.NameplatePortableText.Stored() ~= nil
end

function Text.UsesSharedFont(config)
    return config.look ~= 1 and Text.HasSharedFont(config)
end

function Text.Shared(config)
    if config.look == 1 then return end
    if config.previewHostText then return config.previewHostText end
    if NS.NameplatePortableText.Stored() then return NS.NameplatePortableText.Resolve() end
    local resolve = FontProvider(config)
    if resolve then return resolve({}) end
    return NS.NameplatePortableText.Resolve()
end

-- The size settings with a "follow the shared font size" override, by setting name: the names the runtime reads
-- from a plate type's view (the side's name) and the stored names of the plate type that shares the side.
local SIZE_OVERRIDES = {}
local SIZE_KEYS = {
    { "enemyNameSize", "enemyNameSizeOverride" }, { "friendlyNameSize", "friendlyNameSizeOverride" },
    { "enemyHealthTextSize", "enemyHealthTextSizeOverride" },
    { "enemyCastSize", "enemyCastSizeOverride" }, { "friendlyCastSize", "friendlyCastSizeOverride" },
}
local SIDE_TWIN = { enemy = "neutral", friendly = "friendlyNpc" }
for _, entry in ipairs(SIZE_KEYS) do
    local key, override = entry[1], entry[2]
    SIZE_OVERRIDES[key] = override
    local side, rest = key:match("^(%l+)(%u.*)$")
    local twin = SIDE_TWIN[side]
    SIZE_OVERRIDES[twin .. rest] = twin .. override:match("^%l+(%u.*)$")
end
Text.SizeOverrides = SIZE_OVERRIDES

function Text.ResolveSize(config, key, shared)
    if not shared then return config[key] or 0 end
    local override = config[SIZE_OVERRIDES[key]]
    if override and override > 0 then return override end
    return key:match("NameSize$") and shared.nameFontSize or shared.fontSize
end

local function Copy(source)
    local copy = {}
    for key, value in pairs(source) do copy[key] = value end
    return copy
end

-- Friendly players have a class color setting of their own. On and Off win over MSUF's player name color; Keep
-- Blizzard setting leaves it. The colors are the host's compiled ones (text) or a profile's stored ones (portable).
local CLASS_ON, CLASS_OFF = 2, 3
local function OwnClassColor(shared, choice)
    local field = shared.portable and "portable" or "text"
    if choice ~= CLASS_ON and choice ~= CLASS_OFF or not shared[field] then return shared end
    local own, colors = Copy(shared), Copy(shared[field])
    own[field], colors.nameClassColor = colors, choice == CLASS_ON
    if choice == CLASS_ON then
        colors.nameColor, colors.nameColorMode = nil, "CLASS"
    elseif colors.nameColorMode == "CLASS" then
        colors.nameColorMode = nil
    end
    return own
end

function Text.Compile(config, prefix, scope)
    local mode = MODES[config[prefix .. "NameFormat"] or 2] or MODE_FULL
    local provider = NS.HostBridge.NameFormatter()
    local portable = NS.NameplatePortableText.Stored()
    if portable then provider = NS.NameplatePortableText end
    local nativeScope = config.look ~= 1 and provider and (provider.Nameplates ~= nil or portable ~= nil)
    local formatting = nativeScope or config.nameFormattingEnabled == true
    local colorScope = scope == "neutral" and scope or prefix
    local color = config[colorScope .. "NameColorEnabled"] == true
    local r, g, b
    if color then r, g, b = NS.RGB(config[colorScope .. "NameColor"] or "ffffff") end
    local shared = Text.Shared(config)
    if shared and scope == "friendly" then shared = OwnClassColor(shared, config.friendlyNameClassColor) end
    local maxChars = config[prefix .. "NameMaxChars"] or 12
    if shared then
        mode = shared.nameDisplayFormat or shared.nameFormat or (shared.nameShorten and MODE_CUT or MODE_FULL)
        maxChars = shared.nameShortenMax or maxChars
        if shared.nameDisplayMax and shared.nameDisplayMax > 0 then maxChars = shared.nameDisplayMax end
    end
    -- Length-limited modes use the native nameplate width.
    return { enabled = formatting and (mode == MODE_CUT or mode == "ABBREV_CUT"),
        displayName = nativeScope and shared and shared.characterNameParts and provider.DisplayName,
        hideRealm = not NS.Client.isForever and (scope == "friendly" and config.friendlyRealm == 3
            or scope == "enemy" and config.enemyHideRealm == true),
        max = maxChars,
        customColor = color, r = r, g = g, b = b, shared = shared, colorPainter = shared and (shared.portable and NS.NameplatePortableText or provider),
        -- NPC names as the MSUF unit frames color them (enemyUnitFrameColors). MSUF's
        -- own nameplate text (shared) already does, and keeps its Fonts > Nameplates choices.
        npcNames = prefix == "enemy" and config.look ~= 2 and config.enemyRoleColors == true
            and config.enemyUnitFrameColors == true and shared == nil }
end

-- The unit frames' NPC name color for a plate (or the preview's NPC sample),
-- or nil where they leave the name alone (players, names without NPC colors).
function Text.NPCNameColor(state, unit)
    local kind
    if unit then
        kind = NS.HostBridge.UnitNPCKind(unit, true)
    elseif state.sampleNPC then
        local general = NS.HostBridge.NPCColoring()
        local typed = general and general.npcColorMode == "type" and general.npcTypeColorText ~= false
        kind = typed and "npcCaster" or general and general.npcNameRed == true and "enemy" or nil
    end
    if kind then return NS.HostBridge.NPCKindColor(kind) end
end

function Text.CustomNameColor(look)
    if not look then return end
    local shared = look.shared
    local color = look.customColor and look or shared and shared.text and shared.text.nameColor
    local portable = shared and shared.portable
    if not color and portable and portable.nameColorMode == "CUSTOM" then
        color = { r = portable.nameColorR or 1, g = portable.nameColorG or 1, b = portable.nameColorB or 1 }
    end
    if color and NS.Finite(color.r) and NS.Finite(color.g) and NS.Finite(color.b) then return color end
end

function Text.Format(state, value, look)
    if look.displayName and state.unit and not NS.IsSecret(value) then
        return look.displayName(value, state.unit)
    end
    return value
end

-- The unit frames' NPC name color (look.npcNames); false where they leave it.
local function PaintNPCName(label, state, look, unit)
    local r, g, b = Text.NPCNameColor(state, unit)
    if not (NS.Finite(r) and NS.Finite(g) and NS.Finite(b)) then return false end
    local shared = look.shared
    label:SetTextColor(r, g, b, shared and shared.textColor.a or 1)
    return true
end

-- Validate a fresh native color as a group. A public channel can still be
-- missing, non-numeric or non-finite. Keep the scalar path on older clients.
local HasSecret = NS.HasSecretValues
local function FiniteColor(r, g, b, a)
    if not HasSecret then return NS.Finite(r) and NS.Finite(g) and NS.Finite(b) and NS.Finite(a) end
    return not HasSecret(r, g, b, a)
        and type(r) == "number" and type(g) == "number" and type(b) == "number" and type(a) == "number"
        and r - r == 0 and g - g == 0 and b - b == 0 and a - a == 0
end
Text.FiniteColor = FiniteColor

function Text.PaintColor(label, state, look, unit)
    if look.customColor then
        label:SetTextColor(look.r, look.g, look.b, look.shared and look.shared.textColor.a or 1)
    elseif look.npcNames and PaintNPCName(label, state, look, unit) then
        return true
    elseif look.shared and look.colorPainter.NameColor then
        state.nameText, state.MSUFSpec, state.MSUFUnitKey = label, look.shared, unit
        state._msufPortraitSampleClass = unit == nil and "WARRIOR" or nil
        local r, g, b, a
        if unit == nil then
            r, g, b, a = look.colorPainter.SampleColor(state, state.sampleNPC and "enemy" or nil)
        else
            r, g, b, a = look.colorPainter.NameColor(state, unit)
        end
        if not FiniteColor(r, g, b, a) then
            return false
        end
        label:SetTextColor(r, g, b, a)
    end
    return look.customColor or look.shared ~= nil
end

function Text.Paint(label, state, value, look, unit)
    label:SetText(Text.Format(state, value, look))
    Text.PaintColor(label, state, look, unit)
end

function Text.Sample(prefix)
    if prefix == "enemy" then return "Ravenous Twilight Shadowcaster" end
    local value = NS.Client.isForever and "Alexandriana Brightwhisper" or "Alexandriana"
    local formatter = NS.HostBridge.NameFormatter()
    if formatter and formatter.Nameplates and formatter.DisplayName then return formatter.DisplayName(value, "player") end
    return value
end

-- Runtime and both menus compile the same typography. No live frame/profile
-- reads occur while the name posthook paints an already compiled style.
function Text.FontStyle(config, prefix, shared)
    local cast = prefix:sub(-4) == "Cast"
    local Style = NS.NameplateStyle
    local formatter = NS.HostBridge.NameFormatter()
    local sizeKey = prefix .. (cast and "Size" or "NameSize")
    local style = { enabled = config[prefix .. "TextEnabled"] ~= false,
        font = config[prefix .. "CustomFont"] ~= false and Style.Font(config[prefix .. (cast and "Font" or "NameFont")]) or nil,
        flags = Style.FontFlags(config[prefix .. (cast and "Outline" or "TextOutline")]),
        shadow = config[prefix .. "TextShadow"] == true,
        size = Text.ResolveSize(config, sizeKey, shared),
        healthSize = config[prefix .. "HealthTextSize"] or 0,
        fontScale = formatter and formatter.ApplyScale }
    if shared then
        style.enabled, style.font, style.flags = true, shared.font, shared.fontFlags
        style.healthSize = prefix == "enemy" and Text.ResolveSize(config, "enemyHealthTextSize", shared)
            or (style.healthSize > 0 and style.healthSize or shared.fontSize)
        style.shadow, style.shadowAlpha = shared.fontShadow, shared.fontShadowAlpha
        style.color = shared.textColor
        style.shadowX, style.shadowY = shared.fontShadowX, shared.fontShadowY
        style.shadowKey = tostring(shared.fontShadow) .. ":" .. shared.fontShadowAlpha
            .. ":" .. shared.fontShadowX .. ":" .. shared.fontShadowY
    end
    local side = cast and prefix:sub(1, -5) or prefix
    if Style.HasPlateSize(config) and config[side] ~= false then
        local classic = Style.ClassicNativePlate(config.nativeStyle)
        local nativeName = classic and 10 or NS.Client.isForever and 14 or 12
        if not style.enabled then
            style.enabled, style.font, style.flags, style.keepShadow = true, nil, nil, true
            style.shadowKey, style.size, style.healthSize = "keep", 0, 0
        end
        style.size = Style.ScaleFontSize(style.size, config, classic, cast and 10 or nativeName)
        style.healthSize = Style.ScaleFontSize(style.healthSize, config, classic, nativeName)
    end
    return style
end

function Text.PaintFont(label, config, prefix, nativeSize, nativeFont, painter, health)
    local style = Text.FontStyle(config, prefix, Text.Shared(config))
    local face = style.enabled and style.font or nativeFont
    local requested = health and style.healthSize or style.size
    local size = style.enabled and requested > 0 and requested or nativeSize
    local flags = style.enabled and style.flags or "OUTLINE"
    local shadow = style.enabled and style.shadow
    painter(label, face or nativeFont, size, flags, nil, shadow, (style.shadowAlpha or 1) * 100, style.shadowX or 1)
    return size
end

-- The setting a key stands for, without its plate type (or side) and its cast prefix.
local TYPE_PATTERNS = { "^friendlyNpc(.+)$", "^neutral(.+)$", "^enemy(.+)$", "^friendly(.+)$" }
local function Suffix(key)
    for _, pattern in ipairs(TYPE_PATTERNS) do
        local rest = key:match(pattern)
        if rest then return rest:match("^Cast(.+)$") or rest end
    end
end

-- A disabled local control still shows its effective inherited value.
function Text.InheritedValue(config, key)
    local shared = Text.Shared(config)
    if not shared then return nil, false end
    if SIZE_OVERRIDES[key] then return Text.ResolveSize(config, key, shared), true end
    local suffix = Suffix(key)
    if suffix == "NameFormat" then
        for index, value in ipairs(MODES) do if value == shared.nameDisplayFormat then return index, true end end
    elseif suffix == "NameMaxChars" then
        return shared.nameDisplayMax > 0 and shared.nameDisplayMax or shared.nameShortenMax, true
    elseif suffix == "NameClipSide" then return shared.nameDisplaySide == "LEFT" and 2 or 1, true
    elseif suffix == "NameNoEllipsis" then return not shared.nameDisplayDots, true
    elseif suffix == "NameFont" or suffix == "Font" then return "", true
    elseif suffix == "TextOutline" or suffix == "Outline" then return 7, true
    elseif suffix == "TextShadow" then return shared.fontShadow, true
    elseif suffix == "TextEnabled" or suffix == "CustomFont" then return true, true end
    return nil, false
end
