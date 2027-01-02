local _, P = ...
local Text, Bridge = P.Suite.NameplateText, P.Suite.HostBridge
local Kinds, Keys = P.Suite.NameplateKinds, P.NameplateBarTextures
local Fonts = { links = {} }
P.NameplateFonts = Fonts
local PAGE, ID = "opt_fonts", "nameplates"
local TEXT_COLORS, LEGACY_COLORS = "fonts_name_power_colors", "opt_fonts_nameplate_colors"
local FONTS_NOTE = "opt_fonts_nameplates_note"
local SCOPES = Kinds.List
local SCOPE_LABELS = { enemy = "Enemy", neutral = "Neutral", friendly = "Friendly", friendlyNpc = "Friendly NPC" }
-- The name color switches and colors that are not one row per plate type, with the plate type each belongs to.
local NAME_RULES = {
    { "friendlyNameClassColor", "friendly" },
    { "enemyPlateNameClassColor", "enemy" },
    { "enemyPlateNameTypeColor", "enemy" },
    { "neutralPlateNameTypeColor", "neutral" },
    { "friendlyNpcPlateNameTypeColor", "friendlyNpc" },
}
Keys.EachStored("threatNameColor", function(scope, key) NAME_RULES[#NAME_RULES + 1] = { key, scope } end)
local OTHER_TEXT_COLORS = {}
for _, legacy in ipairs({ "enemyPowerTextColor", "focusReminderColor", "enemyLevelColor", "auraTimeColor", "auraStackColor" }) do
    local part = legacy:sub(1, 4) == "aura" and "Aura" or "Name"
    Keys.EachStored(legacy, function(scope, key) OTHER_TEXT_COLORS[#OTHER_TEXT_COLORS + 1] = { key, scope, part } end)
end
for _, scope in ipairs(SCOPES) do
    for _, field in ipairs({ "HealthText", "LevelText", "CastText", "CastTarget", "CastTime", "InterruptText", "RangeText" }) do
        local key = scope .. field .. "Color"
        if P.catalog[ID].rules[key] then
            local cast = field:sub(1, 4) == "Cast" or field == "InterruptText"
            OTHER_TEXT_COLORS[#OTHER_TEXT_COLORS + 1] = { key, scope, cast and "Cast" or field == "HealthText" and "HealthText" or "Name" }
            if P.catalog[ID].rules[key .. "Enabled"] then
                OTHER_TEXT_COLORS[#OTHER_TEXT_COLORS + 1] = { key .. "Enabled", scope }
            end
        end
    end
end
local model, style = P.Suite.NameplateExtensions, P.Suite.NameplateStyle
local catalogRules = P.catalog[ID].rules
local statusKeys, statusScope = {}, {}
-- Global Font can open before the inspector registry loads. Profiles keep
-- unsupported combinations as well, so limit these to the same units as the inspector.
local function ShowsExtra(scope, element)
    if element == "ExtraTextGuild" then return scope == Kinds.Side[scope] end
    if element == "ExtraTextTitle" then return scope ~= Kinds.FRIENDLY end
    if element == "ExtraTextThreat" or element == "ExtraTextTankThreat" then return Kinds.Side[scope] == Kinds.ENEMY end
    return element ~= "ExtraTextForces" or scope == Kinds.ENEMY
end
for _, scope in ipairs(SCOPES) do
    local keys = {}
    statusKeys[scope] = keys
    for source = model.FirstTextSource, model.LastTextSource do
        if ShowsExtra(scope, model.TextIndicators[source].element) then
            keys[#keys + 1] = model.TextKey(scope, source) .. "Color"
        end
    end
    local side = Kinds.Side[scope]
    for _, item in ipairs(style.Status) do
        -- KeyFor falls back to the side's legacy key on unsupported types.
        -- An NPC must never offer a player's race, class or AFK color.
        local key = item.sample and (not item.player or scope == side) and style.StatusSupported(item, side)
            and Kinds.Key(scope, side .. item.key .. "Color")
        if key and catalogRules[key] then keys[#keys + 1] = key end
    end
    for _, key in ipairs(keys) do statusScope[key] = scope end
end
local colorKeys = {}
for _, scope in ipairs(SCOPES) do
    colorKeys[scope .. "NameColor"] = true
    colorKeys[scope .. "NameColorEnabled"] = true
end
for _, entry in ipairs(NAME_RULES) do colorKeys[entry[1]] = true end
for _, entry in ipairs(OTHER_TEXT_COLORS) do colorKeys[entry[1]] = true end

-- Global Font uses the same stored keys as the inspector. Only the matching
-- color override may auto-enable. A visibility switch is a separate setting.
local function VisitColor(key, visit)
    local rule = catalogRules[key]
    if not rule or not rule.color or rule.hidden then return end
    local switch = key .. "Enabled"
    visit(key, catalogRules[switch] and switch or nil, rule.enableKey)
end
function Fonts.EachTextColor(scope, part, visit)
    if part == "Health" then part = "HealthText" end
    if part == "Name" then
        VisitColor(scope .. "NameColor", visit)
        for _, entry in ipairs(NAME_RULES) do
            if entry[2] == scope then VisitColor(entry[1], visit) end
        end
        for _, key in ipairs(statusKeys[scope]) do VisitColor(key, visit) end
    end
    for _, entry in ipairs(OTHER_TEXT_COLORS) do
        if (entry[2] or Kinds.ENEMY) == scope and entry[3] == part then VisitColor(entry[1], visit) end
    end
end

local function NativeScope()
    local provider = Bridge.NameFormatter()
    return provider and provider.Nameplates ~= nil
end

-- A plate type's settings under the names the text code reads (the names from before the split), read live from
-- the stored keys.
local typeSettings = {}
local function TypeSettings(scope)
    local settings = typeSettings[scope]
    if not settings then
        settings = setmetatable({}, { __index = function(_, legacy) return P.S.Config(ID)[Keys.KeyFor(scope, legacy)] end })
        typeSettings[scope] = settings
    end
    return settings
end
local function CurrentScope() return P.NameplatesWorkspace.Kind() end

-- Stored key -> plate type and legacy name, for the text sizes (with the key of their override) and for the other
-- typography MSUF's Fonts page owns on a host with a nameplate font scope.
local sizes, typography = {}, {}
for legacy, override in pairs(Text.SizeOverrides) do
    if Kinds.BitsOf[legacy] then
        Keys.EachStored(legacy, function(scope, key)
            sizes[key] = { scope = scope, legacy = legacy, override = Keys.KeyFor(scope, override) }
        end)
    end
end
local function AddTypography(legacy)
    Keys.EachStored(legacy, function(scope, key)
        if scope and catalogRules[key] and not colorKeys[key] and not sizes[key] then
            typography[key] = { scope = scope, legacy = legacy }
        end
    end)
end
AddTypography("nameFormattingEnabled")
AddTypography("nameTextUseCustomSettings")
for _, prefix in ipairs({ "enemy", "friendly", "enemyCast", "friendlyCast" }) do
    for _, suffix in ipairs(Text.Suffixes) do AddTypography(prefix .. suffix) end
    for _, suffix in ipairs(Text.StyleSuffixes) do
        if suffix ~= "TextEnabled" or not prefix:find("Cast$") then AddTypography(prefix .. suffix) end
    end
end
for _, legacy in ipairs({ "enemyCastFont", "friendlyCastFont", "enemyCastOutline", "friendlyCastOutline" }) do
    AddTypography(legacy)
end
local nameFormats = {}
for _, legacy in ipairs({ "enemyNameFormat", "friendlyNameFormat" }) do
    Keys.EachStored(legacy, function(_, key) nameFormats[key] = true end)
end
function Fonts.IsTypography(key) return typography[key] ~= nil end
-- The plate type label of a typography setting, nil for any other key.
function Fonts.TypographyScopeLabel(key)
    local entry = typography[key]
    return entry and SCOPE_LABELS[entry.scope]
end
function Fonts.HostTypography() return NativeScope() end

-- Whether MSUF's shared font stands in for the Suite's own text settings of a plate type (default: the page's).
function Fonts.Settings(scope) return TypeSettings(scope or CurrentScope()) end
-- The plate type whose own text a stored key sets, read with the first edit. On a host with an MSUF font for nameplates
-- Candies alone draws that text, so editing it keeps the look: Custom would draw MSUF's font and sizes instead.
local ownText
local function OwnTextScope(stored)
    if not ownText then
        ownText = {}
        for _, legacy in ipairs({ "enemyNameSize", "enemyHealthTextSize", "enemyCastSize", "enemyCastTimeSize",
            "enemyLevelSize", "friendlyNameSize", "friendlyHealthTextSize", "friendlyCastSize", "friendlyCastTimeSize",
            "friendlyLevelSize", "enemyCastTextEnabled", "friendlyCastTextEnabled" }) do
            Keys.EachStored(legacy, function(scope, key) ownText[key] = scope end)
        end
        for key, entry in pairs(typography) do ownText[key] = entry.scope end
        for _, entry in ipairs(OTHER_TEXT_COLORS) do ownText[entry[1]] = entry[2] end
    end
    return ownText[stored]
end
local function KeepsLook(key)
    if Fonts.Link(key) then return true end
    local scope = OwnTextScope(key)
    local settings = scope and TypeSettings(scope)
    return settings and Text.HasSharedFont(settings) and not Text.UsesSharedFont(settings)
end

local function InstallLookRule()
    local ChoiceEdits, WithCustomLooks = P.ChoiceEdits, P.WithCustomLooks
    function P.ChoiceEdits(id, key, value)
        if id == ID and KeepsLook(key) then return nil end
        return ChoiceEdits(id, key, value)
    end
    function P.WithCustomLooks(id, values)
        local text
        for key, value in pairs(id == ID and values or {}) do
            if KeepsLook(key) then
                text = text or {}
                text[key] = value
            end
        end
        if not text then return WithCustomLooks(id, values) end
        local others = {}
        for key, value in pairs(values) do if text[key] == nil then others[key] = value end end
        others = WithCustomLooks(id, others)
        for key, value in pairs(text) do others[key] = value end
        return others
    end
end

-- A font picked in the inspector (rule.autoOverride) turns on the switches it
-- needs to show at once: the type's text customization and its font override.
local fontSwitches = {}
for legacy, switches in pairs({
    enemyNameFont = { "enemyTextEnabled", "enemyCustomFont" },
    friendlyNameFont = { "friendlyTextEnabled", "friendlyCustomFont" },
    enemyCastFont = { "enemyCastTextEnabled", "enemyCastCustomFont" },
    friendlyCastFont = { "friendlyCastTextEnabled", "friendlyCastCustomFont" },
}) do
    Keys.EachStored(legacy, function(scope, key)
        fontSwitches[key] = { Keys.KeyFor(scope, switches[1]), Keys.KeyFor(scope, switches[2]) }
    end)
end
function Fonts.TurnsOnItself(key) return fontSwitches[key] ~= nil end
-- Global Font is available before the optional editor. Once the editor
-- loads, its workspace checks the look for every skinned section instead.
local function TextGate(rule, key)
    local entry = typography[key]
    if entry and not Fonts.links[key] and NativeScope() then
        if Fonts.UsesSharedFont(entry.scope) then return false, "Configure this in Fonts > Nameplates." end
        if entry.legacy == "nameTextUseCustomSettings" then return false, "Candies always uses its own text settings." end
    end
    if not rawget(P, "NameplatesWorkspace") and (entry or sizes[key] or rule.section == "plateTextDisplay"
        or rule.section == "plateLabels" or rule.section == "auraDisplay") then
        local scope = Kinds.KindOf(key)
        local look = scope and Kinds.Key(scope, "look")
        if look and P.Get(ID, look) == Kinds.LOOK_BLIZZARD then
            return false, P.Tr("Choose a nameplate look other than Blizzard under Look."), look, "choice"
        end
    end
end
P.Gates[ID] = TextGate
function Fonts.InstallEditorControls()
    InstallLookRule()
    local oldGate, RuleRow = P.Gates.nameplates, P.RuleRow
    P.Gates.nameplates = function(rule, key)
        local ok, reason = TextGate(rule, key)
        if ok == false then return false, reason end
        if oldGate then return oldGate(rule, key) end
    end
    function P.RuleRow(page, id, rule, ...)
        local row = RuleRow(page, id, rule, ...)
        if id == "nameplates" and row then
            local stored, key = row.get, rule.key
            local size = sizes[key]
            local entry = size or typography[key]
            local settings = entry and TypeSettings(entry.scope)
            local link = Fonts.Link(key)
            if link and (key == link.outline or key == link.rendering) then
                if key == link.outline then row.label = P.Tr("Text outline") end
                -- The catalog caches the full choice list for Candies. The
                -- linked inspector has two independent three-way choices.
                -- A role edited under Candies may still have a combined
                -- outline or "From outline". Keep its selected item visible.
                if not link:Own() or (P.Get(ID, key) or 1) <= 3 then
                    row.values = { row.values[1], row.values[2], row.values[3] }
                end
            end
            if size and Text.UsesSharedFont(settings) then row.label = P.Tr("Font size") end
            row.get = function()
                if entry and not Fonts.links[key] and (NativeScope() or size and Text.UsesSharedFont(settings)) then
                    local value, resolved = Text.InheritedValue(settings, entry.legacy)
                    if resolved then return value end
                end
                return stored()
            end
            if nameFormats[key] then
                local get = row.get
                row.values = { row.values[1], row.values[2] }
                row.get = function() return Text.Limited(get()) and 2 or 1 end
            end
            if size then
                local set = row.set
                row.set = function(value)
                    if Text.UsesSharedFont(settings) then return P.Set(id, size.override, tonumber(value) or 0) end
                    return set(value)
                end
            end
            local switches = rule.autoOverride and fontSwitches[key]
            if switches and not link then
                P.MapDropdown(row, id, key, function(value)
                    local values = { [key] = value or "" }
                    for _, switch in ipairs(switches) do values[switch] = true end
                    return values
                end)
            end
        end
        return row
    end
end

-- On a host with a nameplate font scope (NativeScope) MSUF's Fonts page owns
-- the nameplate font. The inspector edits it through MSUF's portable
-- nameplate settings (MSUF_NameplateSettings: Capture/Apply, host API
-- GetNameplateSettings), never MSUF_DB: the first edit turns that scope's
-- font override on, starting from the font the plates show now.
local function HostSettings()
    local get = Bridge.NameplateSettingsGetter()
    local settings = get and get()
    if type(settings) == "table" and settings.Capture and settings.Apply then return settings end
end

local function HostText()
    local settings = HostSettings()
    local payload, _, snapshot, npcMode
    if settings then payload, _, snapshot, npcMode = settings.Capture() end
    return payload and payload.nameplates or {}, snapshot and snapshot.nameplates, npcMode
end

local function HostValues(changes, trial, before)
    local current, stored = HostText()
    if before then before(current, stored) end
    if trial and current.fontSlug and changes.boldText then changes.boldText = false end
    return P.Suite.NameplateHostSettings.FontEdit(current, stored, changes, trial)
end

local colorRevision = 0
local function PaintColor()
    local module = P.S.instances[ID]
    if module and module.active then
        colorRevision = colorRevision + 1
        P.Suite.Dispatch(module.RefreshTextColors, module, true)
    end
    P.Refresh()
end

local function OpenPalette(anchor, options, targets)
    local before = colorRevision
    return P.W.OpenContextColors(anchor, options, targets, function()
        if colorRevision ~= before then P.S.Apply(ID) end
    end)
end

local function ApplyColor(values, clear)
    local ok = P.S.ApplyNameplateColor({ version = 1, nameplates = values, clear = clear })
    if ok then PaintColor() end
    return ok
end

local function WriteHostText(values, clear, color)
    local settings = HostSettings()
    if not values or not settings or P.Combat() then return false end
    local ok
    P.WithHistory(P.Tr("Nameplate font"), "suite:nameplates.hostFont", function()
        if color then ok = ApplyColor(values, clear)
        else ok = settings.Apply({ version = 1, nameplates = values, clear = clear }) end
        return ok
    end)
    if not color then P.Refresh() end
    return ok
end

-- Host rows have no Suite catalog rule. The preview owns only a resolved
-- text style; writing portable settings and history stays on the click path.
local function HostDropdown(row, changes)
    row.previewModule, row.previewKey = ID, function() return row.id end
    row.previewValues = function(value)
        local fields = changes(value)
        if fields then return { previewHostText = P.Suite.NameplatePortableText.Resolve(HostValues(fields, true)) } end
    end
    row.set = function(value, anchor)
        local fields = changes(value)
        if fields and fields.boldText and HostText().fontSlug then
            return P.NameplatesHostOptions.ChooseRendering(anchor, fields)
        end
        if fields then return WriteHostText(HostValues(fields)) end
    end
    return row
end

local OUTLINE_CHOICES = { "Outline", "Thick outline", "None" }

-- The inspector's rows for that font: the face and its outline.
function Fonts.HostRows()
    if not NativeScope() or not HostSettings() then return nil end
    local outlines = {}
    for index, label in ipairs(OUTLINE_CHOICES) do outlines[index] = { value = index, text = P.Tr(label) } end
    local function Faces()
        local faces = {}
        for _, entry in ipairs(P.FontValues(HostText().fontKey)) do
            if entry.value ~= "" then faces[#faces + 1] = entry end
        end
        return faces
    end
    return {
        HostDropdown({ id = "hostNameplateFont", kind = "dropdown", label = P.Tr("Font"), values = Faces,
            get = function() return HostText().fontKey end }, function(value)
                if type(value) == "string" and value ~= "" then return { fontKey = value } end
            end),
        HostDropdown({ id = "hostNameplateOutline", kind = "dropdown", label = P.Tr("Outline"), chooseRendering = true, values = outlines,
            get = function()
                local text = HostText()
                return text.noOutline and 3 or not text.fontSlug and text.boldText and 2 or 1
            end }, function(value)
                value = tonumber(value)
                return { noOutline = value == 3, boldText = value == 2 }
            end),
        HostDropdown({ id = "hostNameplateRendering", kind = "dropdown", label = P.Tr("Font rendering"),
            values = { { value = 1, text = P.Tr("Smooth") }, { value = 2, text = P.Tr("Sharp / pixel") }, { value = 3, text = P.Tr("Slug") } },
            get = function()
                local text = HostText()
                return text.fontSlug and 3 or text.fontMonochrome and 2 or 1
            end }, function(value)
                return { fontSlug = value == 3, fontMonochrome = value == 2 }
            end),
    }
end

-- The player and NPC name colors of MSUF's Fonts page (Global FontTextColorModeGetFor/SetFor, Nameplates scope):
-- the same two modes per kind and the same keys and values, written through the portable settings like the face.
local NAME_MODES = {
    player = { { "DEFAULT", "Default (Font Color)" }, { "CLASS", "Class Color" }, { "CUSTOM", "Custom Color" } },
    npc = { { "DEFAULT", "Default (Font Color)" }, { "NPC", "NPC / Reaction Color" }, { "CLASS", "Class Color (Reaction fallback)" } },
}

local function NameMode(kind)
    local text, stored, npcMode = HostText()
    if kind == "player" then
        if text.nameColorMode == "CUSTOM" then return "CUSTOM" end
        return text.nameClassColor and "CLASS" or "DEFAULT"
    end
    if npcMode then return npcMode end
    -- Older hosts suppress both NPC flags under Custom without returning the underlying choice.
    if text.nameColorMode == "CUSTOM" and stored and stored.fontOverride == true then text = stored end
    if text.nameNpcClassColor then return "CLASS" end
    return text.npcNameRed and "NPC" or "DEFAULT"
end

local function NameModeChanges(kind, value)
    if kind == "player" then
        if value ~= "CLASS" and value ~= "CUSTOM" then value = "DEFAULT" end
        return { nameColorMode = value, nameClassColor = value == "CLASS" }
    end
    if value ~= "CLASS" and value ~= "NPC" then value = "DEFAULT" end
    return { nameNpcClassColor = value == "CLASS", npcNameRed = value == "NPC" }
end

local function NameModeRow(id, label, kind)
    local choices = {}
    for index, choice in ipairs(NAME_MODES[kind]) do choices[index] = { value = choice[1], text = P.Tr(choice[2]) } end
    return HostDropdown({ id = id, kind = "dropdown", label = P.Tr(label), values = choices,
        get = function() return NameMode(kind) end }, function(value) return NameModeChanges(kind, value) end)
end

-- The two name color rows (registry editors hostPlayerNameColor and hostNpcNameColor); nil without a host nameplate
-- font scope, where the registry rows fall back to the host toggles.
function Fonts.NameColorRows()
    if not NativeScope() or not HostSettings() then return nil end
    return { NameModeRow("hostPlayerNameColor", "Player Name Color", "player"),
        NameModeRow("hostNpcNameColor", "NPC / Boss Name Color", "npc") }
end

-- The first pick can clear a dormant style. Cancel restores its exact fields too.
local function CaptureColor(fields, current, stored)
    local values, clear = {}, {}
    stored = stored or {}
    local function Save(field)
        if stored[field] == nil then clear[#clear + 1] = "nameplates." .. field else values[field] = stored[field] end
    end
    if stored.fontOverride ~= true then
        for field in pairs(current) do if not fields[field] then Save(field) end end
        for field in pairs(stored) do if current[field] == nil and not fields[field] then Save(field) end end
        values.fontStyle = stored.fontStyle
    elseif fields.nameColorMode and stored.fontStyle and stored.fontStyle.nameColorMode == false then
        -- Only a previously inherited marker can change on a color pick.
        values.fontStyle = { nameColorMode = false }
    end
    for field in pairs(fields) do Save(field) end
    return { values = values, clear = clear }
end
-- Another editor can change the scope between opening a picker and its first write.
-- Use that write's existing snapshot, and never widen the rollback on later drag ticks.
local function ColorRollback(fields)
    local pending
    local function Capture()
        pending = {}
        return pending
    end
    local function Before(current, stored)
        if not pending then return end
        local state = CaptureColor(fields, current, stored)
        pending.values, pending.clear = state.values, state.clear
        pending = nil
    end
    return Capture, Before
end
local NAME_COLOR_FIELDS = { nameColorMode = true, nameColorR = true, nameColorG = true, nameColorB = true }

-- The custom player name color for the part's ::: palette. Like MSUF's color picker it is offered only while the
-- player name color is Custom, and picking it sets that mode.
function Fonts.NameColorTarget()
    if not (NativeScope() and HostSettings()) then return end
    if NameMode("player") ~= "CUSTOM" then return nil, P.Tr("Choose Custom Color for player names first.") end
    local capture, before = ColorRollback(NAME_COLOR_FIELDS)
    return {
        label = P.Tr("Custom name color"), settingKey = "nameplates.nameColorR", openPicker = OpenPalette,
        get = function()
            local text = HostText()
            return text.nameColorR or 1, text.nameColorG or 1, text.nameColorB or 1
        end,
        set = function(r, g, b)
            local values, clear = HostValues({ nameColorMode = "CUSTOM", nameColorR = r, nameColorG = g, nameColorB = b }, false, before)
            return WriteHostText(values, clear, true)
        end,
        captureState = capture,
        restoreState = function(saved)
            if P.Combat() then return false end
            return not saved.values or ApplyColor(saved.values, saved.clear)
        end,
    }
end
local SHORTEN = "fonts_name_shortening"

function Fonts.OwnsColor(rule)
    local ui = P.NameplatesHostOptions
    return ui and ui.registered and (colorKeys[rule.key] or statusScope[rule.key]) ~= nil
end

local function ColorMeta()
    return P.Meta(PAGE, ID, "action.textColors", "action", LEGACY_COLORS)
end

local function NameColors(ctx, body, y, width, sectionId)
    local rules, labels, catalog = {}, {}, P.catalog[ID].rules
    for _, scope in ipairs(SCOPES) do
        local color = catalog[scope .. "NameColor"]
        local toggle = catalog[color.enableKey]
        rules[#rules + 1] = toggle
        labels[toggle.key] = scope == "friendlyNpc" and "Friendly NPC name color" or color.label
    end
    local grid = P.RuleRows(PAGE, ID, rules, nil, sectionId)
    for _, row in ipairs(grid.rows) do
        row.label = P.Tr(labels[row.id])
        row.startsGroup = row.kind == "toggle"
    end
    return P.RuleGrid(ctx, body, PAGE, ID, rules, y, width, nil, sectionId, 2, grid, true)
end

local function ColorRules(ctx, body, y, width, sectionId)
    local rules, scopes, catalog = {}, {}, P.catalog[ID].rules
    for _, entries in ipairs({ NAME_RULES, OTHER_TEXT_COLORS }) do
        for _, entry in ipairs(entries) do
            local rule = catalog[entry[1]]
            if not rule.color then rules[#rules + 1], scopes[rule.key] = rule, entry[2] end
        end
    end
    local grid = P.RuleRows(PAGE, ID, rules, nil, sectionId)
    for _, row in ipairs(grid.rows) do
        local scope = scopes[row.id]
        if scope then row.label = P.Tr(SCOPE_LABELS[scope]) .. " - " .. row.label end
    end
    return P.RuleGrid(ctx, body, PAGE, ID, rules, y, width, nil, sectionId, width >= 720 and 2 or 1, grid)
end

local HOST_COLOR_FIELDS = { fontColorR = true, fontColorG = true, fontColorB = true }

local function DefaultColorTarget()
    if not Bridge.HasNameplateFontSettings() then return end
    local capture, before = ColorRollback(HOST_COLOR_FIELDS)
    local profile, suiteProfile = Bridge.CurrentFrameProfile(), P.Suite.DB
    local provider = Bridge.NameFormatter()
    local _, _, state = Bridge.CaptureNameplateSettings()
    local enabled = state and state.nameplates and state.nameplates.fontOverride == true
    if not (profile and provider and provider.Nameplates) then return end
    local function Apply(values, clear)
        if P.Combat() or profile ~= Bridge.CurrentFrameProfile() or suiteProfile ~= P.Suite.DB
            or not Fonts.UsesSharedFont() then return false end
        return ApplyColor(values, clear)
    end
    return {
        label = P.Tr("Default font color"), settingKey = "nameplates.fontColorR", openPicker = OpenPalette,
        get = function()
            local color = provider.Nameplates({}).textColor
            return color.r, color.g, color.b
        end,
        set = function(r, g, b)
            return Apply(HostValues({ fontColorR = r, fontColorG = g, fontColorB = b }, false, before))
        end,
        captureState = capture,
        restoreState = function(saved) return not saved.values or Apply(saved.values, saved.clear) end,
    }, enabled, function()
        return P.WithHistory("Use custom settings for this scope", "suite:nameplates.fontOverride", function() return Apply(HostValues({})) end)
    end
end

-- The inspector's ::: palette holds it (NameplatesInspector.lua A.Colors).
Fonts.DefaultColorTarget = DefaultColorTarget

local function OpenHPColors(anchor, body)
    if not Fonts.UsesSharedFont() then
        if P.M.ShowStatusFeedback then P.M.ShowStatusFeedback(P.Tr("Unavailable with the current settings."), "danger", 3) end
        return true
    end
    local target, enabled, enable = DefaultColorTarget()
    if not target then return false end
    local function Pick()
        return P.OpenRuleColors(body, "Health text", ID, {}, nil, function() return { target } end)
    end
    if enabled then return Pick() end
    P.AnchoredContextMenu(anchor, function(_, menu)
        menu:CreateTitle(P.Tr("Health text"))
        menu:CreateButton(P.Tr("Use custom settings for this scope"), function()
            if enable() then Pick() end
        end)
    end)
    return true
end

local function OpenQuickColors(anchor, body, tab)
    if P.Combat() then return end
    local rules = P.catalog[ID].rules
    if tab == "hp" then
        if OpenHPColors(anchor, body) then return end
    elseif tab == "power" then
        if P.OpenRuleColors(body, "Power Text", ID, { rules[Keys.KeyFor(CurrentScope(), "enemyPowerTextColor")] }) then return end
    else
        if P.OpenRuleColors(body, "Name colors", ID, { rules[CurrentScope() .. "NameColor"] }, nil, nil, true) then return end
    end
    Fonts.OpenColors()
end

function Fonts.AttachColorLink(body, sectionId, key, getTab, y)
    if not P.NameplatesHostOptions.registered then return end
    local widgets = P.W
    local button = widgets.AttachContextColorShortcut and widgets.AttachContextColorShortcut(body, {
        offsetX = -16, offsetY = y or -15, tooltipTitle = "Text Colors",
    })
    if not button then
        button = (widgets.TopButton or P.T.Button)(body, "...", 34, 20)
        button:SetPoint("TOPRIGHT", body, "TOPRIGHT", -16, y or -15)
        if P.M.AddTooltip then P.M.AddTooltip(button, "Text Colors", nil, { hook = true }) end
    end
    P.HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function(self) OpenQuickColors(self, body, getTab and getTab() or "name") end)
    if P.M.RegisterControlMetadata then
        local meta = P.Meta("suite_nameplates", ID, key .. ".colors", "action", sectionId)
        P.M.RegisterControlMetadata(button, meta, "Text Colors", "button")
    end
    return button
end

local function TextColors()
    local colors, seen, catalog = {}, {}, P.catalog[ID].rules
    local function Add(key, scope)
        local rule = catalog[key]
        if not rule.color or rule.hidden or seen[key] then return end
        seen[key] = true
        local copy = P.Suite.CopyRule(rule)
        if scope then copy.label = P.Tr(SCOPE_LABELS[scope]) .. " - " .. P.Tr(rule.label) end
        colors[#colors + 1] = copy
    end
    for _, scope in ipairs(SCOPES) do Add(scope .. "NameColor", scope) end
    for _, entry in ipairs(NAME_RULES) do Add(entry[1], entry[2]) end
    for _, entry in ipairs(OTHER_TEXT_COLORS) do Add(entry[1], entry[2]) end
    for _, scope in ipairs(SCOPES) do
        for _, key in ipairs(statusKeys[scope]) do Add(key, scope) end
    end
    return colors
end

local function BuildColors(ctx, body, y, width, sectionId)
    y = P.SectionHeading(body, "Name colors", y, width)
    local help = P.Description(body, "Custom name colors override the other name colors for that reaction.", 16, y, width)
    y = NameColors(ctx, body, y - 12 - math.ceil(help:GetStringHeight() or 14), width, sectionId)
    y = ColorRules(ctx, body, y - 8, width, sectionId)
    local dots = P.AttachSectionColors(ctx, body, "Text Colors", ID, TextColors())
    if dots then P.M.RegisterControlMetadata(dots, ColorMeta(), "Text Colors", "button") end
    return y
end

local function ColorSettings()
    local rules, catalog = {}, P.catalog[ID].rules
    for key in pairs(colorKeys) do rules[#rules + 1] = catalog[key] end
    for key in pairs(statusScope) do rules[#rules + 1] = catalog[key] end
    return rules
end

-- The Fonts page of a host with the Nameplates scope keeps that scope's own typography rows (shared
-- with the Nameplates page). The Suite adds one note and a button; the text colors live on its page.
function Fonts.BuildNote(ctx, builder)
    P.NameplateBarTextures.NoteSection(ctx, builder, PAGE, FONTS_NOTE,
        P.Tr("Nameplate text colors are set on the Nameplates page, next to the preview."),
        "plate")
end

-- Hosts without the Nameplates scope: all reaction and text colors in one section.
function Fonts.BuildColors(ctx, builder)
    local title = P.Tr("Nameplates") .. " - " .. P.Tr("Text Colors")
    P.RuleSection(ctx, builder, PAGE, ID, LEGACY_COLORS, title, {}, {
        open = true, grid = function(section, y, width) return BuildColors(ctx, section, y, width, LEGACY_COLORS) end,
        resetRules = ColorSettings(),
    })
end

function Fonts.HasLinks()
    return Bridge.HasNameplateFontsMenu(P.M)
end

function Fonts.TargetForSetting(settingKey)
    local key = settingKey and settingKey:match("^msufsuite%.nameplates%.(.+)$")
    if not key then return end
    local provider = P.NameplatesHostOptions
    local native = Fonts.HasLinks()
    if provider and provider.registered and (colorKeys[key] or statusScope[key]) then
        if native then
            -- The colors left the Fonts page: an old target lands on the note and its button.
            local page, target, route = Bridge.NameplateFontsTarget(FONTS_NOTE)
            target.controlId = P.Meta(PAGE, ID, "action.editInNameplates", "action", FONTS_NOTE).controlId
            return page, target, route
        end
        local target = { sectionId = LEGACY_COLORS }
        if catalogRules[key].color then
            target.controlId = ColorMeta().controlId
        else
            target.settingKey = settingKey
        end
        return PAGE, target
    end
    local entry = typography[key]
    if not entry then return end
    if not native then
        if provider and provider.registered then return "opt_fonts", { sectionId = "opt_fonts_nameplate_text" } end
        return
    end
    if entry.legacy == "nameFormattingEnabled" or entry.legacy == "nameTextUseCustomSettings" then
        return Bridge.NameplateFontsTarget(SHORTEN)
    end
    local suffix = entry.legacy:match("^enemy(.+)$") or entry.legacy:match("^friendly(.+)$")
    for _, name in ipairs(Text.Suffixes) do
        if suffix == name then return Bridge.NameplateFontsTarget(SHORTEN) end
    end
    local section = key:match("Font$") and "fonts_global_font" or "fonts_text_style"
    return Bridge.NameplateFontsTarget(section)
end

function Fonts.FriendlyNPCColorTarget()
    local colors = Bridge.NPCColors()
    if not colors or not colors.GetNPCColor or not colors.SetNPCColor then return end
    local profile = Bridge.CurrentFrameProfile()
    return {
        label = P.Tr("Friendly NPC Color"), openPicker = OpenPalette,
        settingKey = "colors.npc.color.friendly",
        get = function() return colors.GetNPCColor("friendly") end,
        set = function(r, g, b)
            if P.Combat() or profile ~= Bridge.CurrentFrameProfile() then return false end
            P.WithHistory(P.Tr("Friendly NPC Color"), "colors.npc.color.friendly", function()
                colors.SetNPCColor("friendly", r, g, b)
            end)
            PaintColor()
            return true
        end,
        -- An unset color reads as MSUF's default: Cancel puts the stored entry back, or none.
        captureState = function()
            local stored = profile.npcColors
            return { color = { colors.GetNPCColor("friendly") }, entry = stored and stored.friendly, hadColors = stored ~= nil }
        end,
        restoreState = function(saved)
            if P.Combat() or profile ~= Bridge.CurrentFrameProfile() then return false end
            colors.SetNPCColor("friendly", unpack(saved.color))
            profile.npcColors.friendly = saved.entry
            if not saved.hadColors then profile.npcColors = nil end
            PaintColor()
            return true
        end,
    }
end

function Fonts.OpenColors(settingKey)
    if P.Combat() then return false end
    local page, target, route
    if settingKey then page, target, route = Fonts.TargetForSetting(settingKey) end
    if Fonts.HasLinks() then
        if not target then page, target, route = Bridge.NameplateFontsTarget(TEXT_COLORS) end
    elseif not target then
        page, target = PAGE, { sectionId = LEGACY_COLORS }
    end
    if P.M.SearchBridge and P.M.SearchBridge.OpenSearchTarget then
        local called, opened = P.M.SearchBridge.OpenSearchTarget(page, nil, nil, nil, route, target)
        if called and opened then return true end
    end
    if not P.M.SelectPage(page) then return false end
    local entry = P.M.cache and P.M.cache[page]
    local section = entry and entry.sections and entry.sections[target.sectionId]
    if not section or not P.W.FocusCollapsibleSection then return false end
    return P.W.FocusCollapsibleSection(section, { persist = true })
end

function Fonts.AddLinks(ctx, body, y, width, sectionId)
    if not Fonts.HasLinks() then
        local fallback = P.NameplatesHostOptions
        if not fallback or not fallback.registered then return y end
        P.Button(ctx, body, "Nameplate typography", 16, y, math.min(200, width), function()
            P.M.SelectPage("opt_fonts")
            local page = P.M.cache and P.M.cache.opt_fonts
            local target = page and page.sections and page.sections.opt_fonts_host_nameplates
            if target and P.W.FocusCollapsibleSection then P.W.FocusCollapsibleSection(target, { persist = true }) end
        end, nil, P.Meta("suite_nameplates", "nameplates", "action.fontTypography." .. sectionId, "action", sectionId))
        return y - 34
    end
    local buttonWidth = math.min(164, (width - 8) / 2)
    local function Button(label, x, section, key)
        local button = P.Button(ctx, body, label, x, y, buttonWidth, function() Bridge.OpenNameplateFonts(P.M, section) end,
            nil, P.Meta("suite_nameplates", "nameplates", key .. "." .. sectionId, "action", sectionId))
        if section == SHORTEN and P.T.nameShorteningIcon then button:SetText(P.T.nameShorteningIcon .. P.Tr(label), true) end
    end
    Button("Nameplate font", 16, "fonts_global_font", "action.fontTypography")
    Button("Name format", 24 + buttonWidth, SHORTEN, "action.fontNameFormat")
    return y - 34
end
