local _, P = ...
-- The Nameplates registry: every nameplate setting in exactly one part and
-- group (plan D2), the first module of the shared editor registry
-- (Menu/EditorRegistry.lua: row format, flags and lookups). The data stays in
-- NameplatesRegistryData*.lua (parts in list order); this file registers it
-- with its group titles, old section ids, dropped settings and hint texts.
-- The registry contract (tools/tests/suite_nameplates_registry_contract.lua)
-- checks it against the catalog and the page.
-- Scopes are the plate kinds: enemy (E), neutral (N), friendly (F) and
-- friendlyNpc (FN); the data functions take (E, N, F, FN, ALL). Every plate
-- type has its own settings (NameplateKinds.lua names them): a template key
-- "*BorderSize" with the four scope tokens (K4) lists the four stored keys
-- enemyBorderSize ... friendlyNpcBorderSize, each only on its own tab. A
-- setting every type shares (Blizzard CVars, MSUF's host settings, the personal
-- plate) keeps one key and carries a scope tag (hint T*).
-- Family tokens enemyNpc, enemyPlayer, neutralNpc, friendlyPlayer, Enemy and
-- Friendly name their plate kind in old section ids (memberScope).
local KINDS = { "enemy", "neutral", "friendly", "friendlyNpc" }
local MEMBER_KIND = { enemyNpc = "enemy", enemyPlayer = "enemy", neutralNpc = "neutral", friendlyPlayer = "friendly",
    Enemy = "enemy", Neutral = "neutral", Friendly = "friendly", FriendlyNpc = "friendlyNpc" }
local RETIRED = { roleFill = "health" }

local function GroupTitles() return {
    "size", "Size and position", "look", "Look", "colors", "Colors", "text", "Text", "shown", "When shown",
    "npcColors", "NPC and type colors", "threatColors", "Threat colors", "castColors", "Colors while casting",
    "dotColors", "DoT colors", "gradient", "Gradient and gloss", "shape", "Shape", "absorbs", "Absorbs and heals",
    "format", "Name format", "casting", "While casting",
    "interrupt", "Interrupt", "targetFrame", "MSUF target frame", "content", "Content and filters",
    "durationBar", "Duration bar", "mouse", "Mouse", "allRows", "All custom rows", "executePulse", "Execute pulse",
    "reminder", "Focus reminder", "pvp", "PvP and group markers", "priority", "Priority",
} end

-- BEGIN REGISTRY TABLES
-- Old section ids (suite_nameplates_<id>; host pages "<page>:<id>") -> "part group".
local function LegacyTable() return {
    auraSpellEmphasis = "CustomOne allRows",
    auraWorkspace = "auras size",
    castbar = "cast size",
    classResources = "classResource shown",
    enemyBasics = "plate shown",
    enemyMarkers = "StatusRace shown",
    enemyOpacity = "opacity shown",
    enemyPower = "enemyPower size",
    enemyRange = "plate shown",
    enemyStyle = "plate look",
    enemyText = "name text",
    enemyVisibility = "plate shown",
    friendlyBasics = "plate shown",
    friendlyCast = "cast size",
    friendlyMarkers = "StatusLeader shown",
    friendlyNpcBasics = "plate shown",
    friendlyNpcMarkers = "StatusDead shown",
    friendlyNpcOpacity = "opacity shown",
    friendlyNpcRange = "plate shown",
    friendlyNpcStyle = "plate look",
    friendlyOpacity = "opacity shown",
    friendlyRange = "plate shown",
    friendlyStyle = "plate look",
    friendlyText = "name text",
    more = "plate look",
    neutralBasics = "plate shown",
    neutralMarkers = "StatusDead shown",
    neutralOpacity = "opacity shown",
    neutralRange = "plate shown",
    neutralStyle = "plate look",
    ["opt_bars:bars_rounded"] = "health shape",
    ["opt_bars:bars_slanted"] = "health shape",
    ["opt_bars:suite_nameplate_absorbs"] = "health absorbs",
    ["opt_bars:suite_nameplate_bars_note"] = "health look",
    ["opt_bars:suite_nameplate_health_textures"] = "health look",
    ["opt_bars:suite_nameplate_highlights"] = "highlightBorders size",
    ["opt_bars:suite_nameplate_outline"] = "border look",
    ["opt_castbar:castbar_interrupt_ready"] = "cast interrupt",
    ["opt_castbar:suite_nameplate_cast_textures"] = "cast look",
    ["opt_fonts:fonts_global_font"] = "plate text",
    ["opt_fonts:fonts_name_power_colors"] = "name colors",
    ["opt_fonts:fonts_name_shortening"] = "name format",
    ["opt_fonts:fonts_text_style"] = "plate text",
    ["opt_fonts:scope.override.enabled"] = "plate text",
    plateHealthDisplay = "health absorbs",
    platePersonalDisplay = "plate shown",
    platePvpMarkers = "identity pvp",
    preview_current = "health size",
    preview_enemy = "health size",
    preview_friendly = "health size",
    preview_friendlyNpc = "health size",
    preview_neutral = "health size",
} end
-- Dropped settings: { code, user-facing reason, keys... } (the plan's DROPPED.md has the proof).
local function DroppedTable() return {
    { "B9", "Class resource",
        "targetUnitFrameResource targetUnitFrameResourceWidth targetUnitFrameResourceHeight targetUnitFrameResourceY targetUnitFrameResourceStyle",
    },
    { "A1", "WoW Forever never shows Blizzard's elite/rare icon on nameplates, so this switch does nothing there.", client = "forever",
        "enemyRarityIcon",
    },
    { "A2", "Mythic+ forces are only counted for hostile NPCs, so this text never appears on neutral or friendly plates.",
        "neutralExtraTextForces neutralExtraTextForcesAnchor neutralExtraTextForcesX neutralExtraTextForcesY neutralExtraTextForcesSize",
        "neutralExtraTextForcesColor neutralExtraTextForcesUnknown friendlyExtraTextForces friendlyExtraTextForcesAnchor",
        "friendlyExtraTextForcesX friendlyExtraTextForcesY friendlyExtraTextForcesSize friendlyExtraTextForcesColor",
        "friendlyExtraTextForcesUnknown friendlyNpcExtraTextForces friendlyNpcExtraTextForcesAnchor friendlyNpcExtraTextForcesX",
        "friendlyNpcExtraTextForcesY friendlyNpcExtraTextForcesSize friendlyNpcExtraTextForcesColor friendlyNpcExtraTextForcesUnknown",
    },
    { "A3", "Players have no NPC title, so this text never appears on friendly player plates.",
        "friendlyExtraTextTitle friendlyExtraTextTitleAnchor friendlyExtraTextTitleX friendlyExtraTextTitleY friendlyExtraTextTitleSize",
        "friendlyExtraTextTitleColor friendlyExtraTextTitleUnknown",
    },
    { "A4", "NPCs have no guild, so this text never appears on neutral or friendly NPC plates.",
        "neutralExtraTextGuild neutralExtraTextGuildAnchor neutralExtraTextGuildX neutralExtraTextGuildY neutralExtraTextGuildSize",
        "neutralExtraTextGuildColor neutralExtraTextGuildUnknown friendlyNpcExtraTextGuild friendlyNpcExtraTextGuildAnchor",
        "friendlyNpcExtraTextGuildX friendlyNpcExtraTextGuildY friendlyNpcExtraTextGuildSize friendlyNpcExtraTextGuildColor",
        "friendlyNpcExtraTextGuildUnknown",
    },
    { "A5", "You never build threat on friendly units, so threat values never appear on friendly plates.",
        "friendlyExtraTextThreat friendlyExtraTextThreatAnchor friendlyExtraTextThreatX friendlyExtraTextThreatY",
        "friendlyExtraTextThreatSize friendlyExtraTextThreatColor friendlyExtraTextThreatUnknown friendlyExtraTextThreatLayer",
        "friendlyExtraTextTankThreat friendlyExtraTextTankThreatAnchor friendlyExtraTextTankThreatX friendlyExtraTextTankThreatY",
        "friendlyExtraTextTankThreatSize friendlyExtraTextTankThreatColor friendlyExtraTextTankThreatUnknown friendlyNpcExtraTextThreat",
        "friendlyNpcExtraTextThreatAnchor friendlyNpcExtraTextThreatX friendlyNpcExtraTextThreatY friendlyNpcExtraTextThreatSize",
        "friendlyNpcExtraTextThreatColor friendlyNpcExtraTextThreatUnknown friendlyNpcExtraTextThreatLayer friendlyNpcExtraTextTankThreat",
        "friendlyNpcExtraTextTankThreatAnchor friendlyNpcExtraTextTankThreatX friendlyNpcExtraTextTankThreatY",
        "friendlyNpcExtraTextTankThreatSize friendlyNpcExtraTextTankThreatColor friendlyNpcExtraTextTankThreatUnknown",
    },
    { "A6", "Blizzard locks friendly nameplates in raids, so this hide rule cannot act there.",
        "friendlyNpcRaidVisible friendlyPlayerRaidVisible",
    },
    { "A7", "This only changes the preview sample; pick the sample in the preview instead.",
        "enemyPreviewRole",
    },
    { "A8", "Blizzard shows its elite/rare icon only on enemy and neutral plates, so it never appears on friendly NPC plates.",
        "friendlyNpcClassificationOffsetX friendlyNpcClassificationOffsetY",
    },
    { "L1", "Profile option, not a nameplate setting; it has no control on this page.",
        "protectImport nativeProfileMode classStyle",
    },
    { "L2", "Old switch that profiles already moved into the plate type's Show switch.",
        "plateEnemies plateFriendlyPlayers neutralNpcVisible",
    },
    { "L3", "Old switch that profiles already moved into each plate type's visibility rules.",
        "plateContextEnabled neutralNpcContextOverride",
    },
    { "L4", "Only filled by imports from other addons; nothing reads it.",
        "enemyNameMaxWidth friendlyNameMaxWidth nameplateNpcLastWord nameplateFirstNameOnly",
    },
    { "L5", "Old pattern setting; each plate type has its own pattern now.",
        "targetPatternTexture targetPatternAlpha focusPatternTexture focusPatternAlpha hoverPatternTexture hoverPatternAlpha",
    },
    { "L6", "Base text size from profile imports; each part's text size setting sets the size.",
        "nameplates.fontSize nameplates.nameFontSize",
    },
} end
-- Conditions a setting works under (its hint field holds the code). B*, C* and A* warn or name a requirement. T*
-- is the scope tag of a setting every plate type shares (it has one key and the same row on every tab it shows
-- on): Blizzard CVars and what is built on them, MSUF's host settings, the personal plate and the look preset.
-- The tag texts name the plates the setting reaches; a setting that only one tab shows needs none.
local function HintTable() return {
    B10 = { kind = "requires", text = "Only applies while 'Highlight casts targeting you' is on." },
    BL = { kind = "override", text = "MSUF controls gradient, gloss and outline." },
    lockout = { kind = "warning", text = "The event reports who interrupted but gives no enemy school-lockout duration." },
    C2 = { kind = "warning", text = "Only your current target fades; other plates are not range-checked." },
    C3 = { kind = "requires", text = "Needs 'name + percent' and a style with the name above the bar." },
    C4 = { kind = "warning", text = "Off hides these nameplates; it does not switch back to Blizzard's look." },
    C5 = { kind = "warning", text = "All nameplates (Blizzard); changes names above characters without a plate." },
    C6 = { kind = "requires", text = "Choose a health value to show friendly text." },
    C7 = { kind = "requires", text = "Turn on 'Spell icon' to see these; it shows the icon on every plate type." },
    C8 = { kind = "warning", text = "Matters only for players from another realm." },
    C9 = { kind = "warning", text = "Some styles may look unfinished on all plates." },
    C10 = { kind = "override", text = "All nameplates (Blizzard); gamepad mode can override this switch." },
    C10E = { kind = "override", text = "Enemy and neutral plates (Blizzard); gamepad mode can override it." },
    C10F = { kind = "override", text = "Friendly plates and NPCs (Blizzard); gamepad mode can override it." },
    C11 = { kind = "override", text = "All nameplates (Blizzard); the game mode can turn castbars off." },
    C13 = { kind = "warning", text = "Enemy players appear in dungeons and raids only when someone is mind-controlled." },
    C14 = { kind = "warning", text = "Blizzard controls friendly plates in dungeons, so this may do nothing there." },
    C15 = { kind = "warning", text = "This text likely never shows a value on this plate type." },
    TB = { kind = "tag", text = "All nameplates (Blizzard)" },
    TBE = { kind = "tag", text = "Enemy and neutral plates (Blizzard)" },
    TBF = { kind = "tag", text = "Friendly plates and NPCs (Blizzard)" },
    TBP = { kind = "tag", text = "Enemy and friendly player plates (Blizzard)" },
    TBN = { kind = "tag", text = "Enemy and neutral NPC plates (Blizzard)" },
    TM = { kind = "tag", text = "All nameplates (MSUF)" },
    TME = { kind = "tag", text = "Enemy and neutral plates (MSUF)" },
    TP = { kind = "tag", text = "Personal plate" },
} end
-- END REGISTRY TABLES

local Registry = P.EditorRegistry.Register("nameplates", {
    page = "suite_nameplates", prefix = "suite_nameplates_", global = "plate",
    scopes = KINDS,
    scopeLabels = { enemy = "Enemy", neutral = "Neutral", friendly = "Friendly", friendlyNpc = "Friendly NPC" },
    memberScope = MEMBER_KIND, retired = RETIRED,
    data = P.NameplatesRegistryData,
    unpack = function(bits, all)
        return bits.enemy, bits.neutral, bits.friendly, bits.friendlyNpc, all, P.EditorRegistry.Module("nameplates").spec.homes ~= nil
    end,
    groupTitles = GroupTitles, legacy = LegacyTable, dropped = DroppedTable, hints = HintTable,
    appliesAll = "Applies to: all plate types", appliesOne = "Applies to: %s plates",
    differText = "NPC and player plates differ", inspectorState = "MSUF_Suite_NameplatesInspector",
    searchResolver = "MSUF_Suite.NameplatesSearch",
    searchPerStoredKey = true,
    searchTexts = { otherKinds = "Other plate types" },
    -- The parts list and settings column by home (Menu/EditorHomes.lua, NameplatesHomesData.lua).
    homes = function() return P.NameplatesHomesData end,
})
P.NameplatesRegistry = Registry
Registry.KINDS = KINDS

local adapter = P.EditorRegistry.Module("nameplates").adapter
local Auras = P.Suite.NameplateAuraDisplay
local function NameKey(part, scope)
    local def = P.NameplatesElements.BY_KEY[part.key]
    local row = def and def.auraContainer
    local kind = row and row.kind == "custom" and Auras.Scope(scope)
    if kind then return Auras.Prefix(kind, row) .. "Name" end
end

function Registry.CustomName(part, scope)
    local key = NameKey(part, scope)
    if key then return Auras.CustomName(P.S.Config("nameplates"), key) end
end

-- Only scoped displays may use free text. Shared menu rows retain the catalog title.
adapter.CustomName = Registry.CustomName
Registry.NameKey = NameKey

-- The row's refreshers run only while shown, and again when a cached picker returns.
function adapter.BindPickerLabels(env, tiles, minimum, resize)
    local labels
    for _, tile in ipairs(tiles) do
        local key = NameKey(tile.part, env.scope)
        if key then
            labels = labels or {}
            labels[#labels + 1] = { key = key, tile = tile, text = P.HM.GetControlLabel(tile), fallback = P.Tr(tile.part.label) }
        end
    end
    if not labels then return end
    local sample = labels[1].text
    local face, size, flags
    local function Refresh()
        if P.Combat() then return end
        local file, points, style
        if sample then file, points, style = sample:GetFont() end
        local fontChanged = size and (file ~= face or points ~= size or style ~= flags)
        face, size, flags = file, points, style
        local config, changed = P.S.Config("nameplates"), false
        for _, entry in ipairs(labels) do
            local name = Auras.CustomName(config, entry.key)
            if name ~= entry.name then
                entry.name, changed, entry.tile.pickerHeight = name, true, nil
                P.SetTranslatedText(entry.text or entry.tile, name or entry.fallback)
            end
        end
        if not changed and not fontChanged then return end
        -- A new width rebuilds this row. All its labels share the control font.
        local height = minimum
        for _, tile in ipairs(tiles) do
            if fontChanged or not tile.pickerHeight then
                local text = P.HM.GetControlLabel(tile)
                tile.pickerHeight = text and math.ceil(text:GetStringHeight()) + 8 or minimum
            end
            height = math.max(height, tile.pickerHeight)
        end
        resize(height)
    end
    P.M.TrackRefresh(env.ctx, Refresh)
    Refresh()
end

-- The stored key of a setting on a plate type, or nil where the type has no such setting. name is the setting's
-- older name (the one it had before the split) or the stored key of any plate type (enemyBorderSize); a shared setting keeps
-- its name. Cold paths only (pages and preview): the login preload (BuildIndexes) or the first call builds the
-- stored-key index.
local Kinds = P.Suite.NameplateKinds
local legacyOf
local function BuildLegacyIndex()
    legacyOf = {}
    Kinds.Each(function(legacy, _, stored) legacyOf[stored] = legacy end)
end

-- The look gallery also needs to distinguish real per-type keys from global CVars with the same prefix.
function Registry.IsPlateKey(key)
    if not legacyOf then BuildLegacyIndex() end
    return legacyOf[key] ~= nil
end

local function LegacyName(name)
    if Kinds.BitsOf[name] then return name end
    if not legacyOf then BuildLegacyIndex() end
    return legacyOf[name]
end

local storedCache = { enemy = {}, neutral = {}, friendly = {}, friendlyNpc = {} }
local MISS = {}

function Registry.Stored(scope, name)
    local bucket = storedCache[scope]
    if bucket and name ~= nil then
        local cached = bucket[name]
        if cached ~= nil then return cached ~= MISS and cached or nil end
    end
    local legacy = LegacyName(name)
    local result = name
    if legacy then
        local bit = Kinds.Bit[scope]
        if Kinds.BitsOf[legacy] % (bit * 2) < bit then
            result = nil
        else
            result = Kinds.Key(scope, legacy)
        end
    end
    if bucket and name ~= nil then bucket[name] = result == nil and MISS or result end
    return result
end

-- The login preload (Menu/EditorContent.lua) builds the page's one-time indexes on the loading screen, so the
-- first Nameplates click finds them: the registry's own, the stored-key index and the plate types' view plans.
function Registry.BuildIndexes()
    Registry.Parts()
    if not legacyOf then BuildLegacyIndex() end
    Kinds.BuildPlans()
end

Registry.ScopeOf = Kinds.KindOf
