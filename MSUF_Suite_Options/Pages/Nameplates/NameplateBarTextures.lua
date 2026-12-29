local _, P = ...
-- The bar look of every plate type in the Nameplates editor: the stored keys, the shared bar look, the editors of
-- gradient, aggro border and highlight priority, the actions that set a shape on every plate type, the bar resets
-- and the redirects for the rows the Suite had on MSUF's Bars and Castbar pages. Every setting is stored per
-- plate type (NameplateKinds.lua): a key named here is the stored key of one type, the page's current type or the
-- type a key belongs to decides which look a row shows. "Use custom settings for this scope" is the type's own
-- <type>BarsOverride: while it is off the type draws with MSUF's shared bar look (HostBridge.SharedNameplateBars).
-- page and section of a group below are the ones it had on MSUF's pages: old targets name them.
local Bridge = P.Suite.HostBridge
local Kinds = P.Suite.NameplateKinds
local ID = "nameplates"
local Textures = {}
P.NameplateBarTextures = Textures

local SCOPES = Kinds.List
local OUTLINE_OFF = 4

local function Applies(bits, scope) return bits % (Kinds.Bit[scope] * 2) >= Kinds.Bit[scope] end

-- Calls fn(plate type, stored key) for the setting with this legacy name, once per plate type it applies to. A
-- setting that is not split has one key and no plate type.
local function EachStored(legacy, fn)
    local bits = Kinds.BitsOf[legacy]
    if not bits then return fn(nil, legacy) end
    for _, scope in ipairs(SCOPES) do
        if Applies(bits, scope) then fn(scope, Kinds.Key(scope, legacy)) end
    end
end

local function Expand(legacyNames)
    local keys = {}
    for _, legacy in ipairs(legacyNames) do
        EachStored(legacy, function(_, key) keys[#keys + 1] = key end)
    end
    return keys
end

-- The key a plate type reads a setting from: its stored key, or the legacy name itself when the setting is not
-- split or does not apply to the type.
local function KeyFor(scope, legacy)
    local bits = Kinds.BitsOf[legacy]
    if bits and Applies(bits, scope) then return Kinds.Key(scope, legacy) end
    return legacy
end
Textures.EachStored, Textures.Expand, Textures.KeyFor = EachStored, Expand, KeyFor

-- The plate type the Nameplates page shows.
local function CurrentScope() return P.NameplatesWorkspace.Kind() end
Textures.Scope = CurrentScope

local health = { page = "opt_bars", section = "suite_nameplate_health_textures",
    title = "Textures & Gradient",
    legacy = { "healthChange", "nativeHealthFillTexture", "nativeHealthBackgroundTexture", "powerFillTexture",
        "powerBackgroundTexture", "nativeFocusHealthFillTexture", "barsOverride" } }
local cast = { page = "opt_castbar", section = "suite_nameplate_cast_textures", title = "Nameplate castbar textures",
    legacy = { "nativeCastFillTexture", "nativeCastBackgroundTexture", "nativeCastFillColor", "nativeCastLockedColor" } }
local barKinds = { "health", "power" }
local gradientDirections = {
    { "^", "DirUp", 41, -7 }, { "<", "DirLeft", 18, -30 },
    { ">", "DirRight", 64, -30 }, { "v", "DirDown", 41, -53 },
}
local barFinish = {}
for _, kind in ipairs(barKinds) do
    for _, suffix in ipairs({ "GradientEnabled", "GradientStrength", "GradientColor",
        "GlossEnabled", "GlossStrength" }) do
        barFinish[#barFinish + 1] = kind .. suffix
    end
    for _, direction in ipairs(gradientDirections) do barFinish[#barFinish + 1] = kind .. "Gradient" .. direction[2] end
end
for _, legacy in ipairs(barFinish) do health.legacy[#health.legacy + 1] = legacy end
local outline = { page = "opt_bars", section = "suite_nameplate_outline", title = "Frame Outline", legacy = {
    "enemyOutlineMode", "friendlyOutlineMode", "selectionBorder", "highlightTarget", "highlightFocus",
    "selectionTargetColor", "selectionFocusColor",
} }
local slanted = { page = "opt_bars", section = "suite_nameplate_slanted", title = "Slanted Bars",
    searchBySetting = true, legacy = { "enemySlantedHealth", "slantedDirection" } }
local rounded = { page = "opt_bars", section = "bars_rounded", title = "Rounded Texture",
    searchBySetting = true, legacy = { "roundedHealth" } }
local highlight = { page = "opt_bars", section = "suite_nameplate_highlights", title = "Highlight Borders", searchBySetting = true, legacy = {
    "highlightAggro", "highlightMouseover", "highlightBorderSize", "highlightAggroColor", "highlightMouseoverColor",
    "selectionDim", "selectionDimPercent", "mouseoverHighlight", "mouseoverHighlightColor",
    "highlightPriority", "highlightOrder", "highlightAggroOverride", "castTargetHighlightStyle",
} }
local absorb = { page = "opt_bars", section = "suite_nameplate_absorbs", title = "Absorb Display",
    searchBySetting = true, legacy = { "nameplateAbsorbMode", "nameplateHealAbsorbMode" } }
local OutlineSuffixes = { "BorderSize", "BorderColor", "BorderStyle", "OuterFrame", "OuterFrameSize", "OuterFrameColor",
    "ShadowEnabled", "GlowEnabled", "GlowMode", "GlowColor", "EffectSize" }
for _, side in ipairs({ "enemy", "friendly" }) do
    for _, suffix in ipairs(OutlineSuffixes) do
        outline.legacy[#outline.legacy + 1] = side .. suffix
    end
end
local OPEN_CAST = "Open castbar textures"
local NOTE_SECTION = "suite_nameplate_bars_note"
local sections = { health, cast, outline, rounded, slanted, highlight, absorb }
for _, spec in ipairs(sections) do spec.keys = Expand(spec.legacy) end
local REMOVED = { [health.section] = true, [outline.section] = true, [highlight.section] = true,
    [absorb.section] = true }
for _, scope in ipairs(Kinds.List) do REMOVED["suite_" .. scope .. "Style"] = true end
Textures.Specs = { health = health, cast = cast, outline = outline, rounded = rounded, slanted = slanted,
    highlight = highlight, absorb = absorb }
Textures.NOTE_SECTION, Textures.REMOVED = NOTE_SECTION, REMOVED

-- Settings the old Bars page showed that have no row of their own any more.
local legacyRules = {}
for _, key in ipairs(Expand({ "enemyBorderEnabled", "friendlyBorderEnabled", "enemyNativeBorderEnabled",
    "friendlyNativeBorderEnabled", "hideHealthBarBorders" })) do
    legacyRules[key] = true
end

-- The settings a plate type takes from MSUF's shared bar look while its own switch is off, by stored key
-- (legacy: the name in HostBridge.SharedNameplateBars). snapshot: the same per plate type, copied by the first
-- custom look; the entries without a plate type (global) follow the page's current type.
local SHARED_LEGACY = {
    "nativeHealthFillTexture", "nativeHealthBackgroundTexture", "powerFillTexture", "powerBackgroundTexture",
    "enemyOutlineMode", "friendlyOutlineMode", "hideHealthBarBorders", "enemyBorderSize", "friendlyBorderSize",
    "enemyBorderColor", "friendlyBorderColor", "highlightBorderSize", "highlightAggroColor",
}
for _, legacy in ipairs(barFinish) do SHARED_LEGACY[#SHARED_LEGACY + 1] = legacy end
local inherited, snapshot, globalShared = {}, {}, {}
for _, scope in ipairs(SCOPES) do snapshot[scope] = {} end
for _, legacy in ipairs(SHARED_LEGACY) do
    EachStored(legacy, function(scope, key)
        local entry = { key = key, scope = scope, legacy = legacy }
        inherited[key] = entry
        local list = scope and snapshot[scope] or globalShared
        list[#list + 1] = entry
    end)
end
-- Stored key -> plate type: the custom-look switch, the outline mode and the outline thickness.
local overrideScope, outlineScope, borderScope = {}, {}, {}
for _, scope in ipairs(SCOPES) do
    local side = Kinds.Side[scope]
    overrideScope[Kinds.Key(scope, "barsOverride")] = scope
    outlineScope[Kinds.Key(scope, side .. "OutlineMode")] = scope
    borderScope[Kinds.Key(scope, side .. "BorderSize")] = scope
end

local function Shared()
    local read = Bridge.SharedNameplateBars
    return read and read()
end

local function Custom(scope) return P.Get(ID, Kinds.Key(scope, "barsOverride")) end

local function AnyCustom()
    for _, scope in ipairs(SCOPES) do
        if Custom(scope) then return true end
    end
    return false
end

local function ScopeOf(entry) return entry.scope or CurrentScope() end

-- The aggro border color has its own override over MSUF's shared color.
local function OwnAggro(entry)
    return entry.legacy == "highlightAggroColor" and P.Get(ID, Kinds.Key(entry.scope, "highlightAggroOverride")) == true
end

local function Follows(entry, scope) return not Custom(scope) and not OwnAggro(entry) end

local function Value(key)
    local entry = inherited[key]
    if entry and Follows(entry, ScopeOf(entry)) then
        local settings = Shared()
        if settings and settings[entry.legacy] ~= nil then return settings[entry.legacy] end
    end
    return P.Get(ID, key)
end

Textures.OutlineValue, Textures.Value = Value, Value

-- The first custom look of a plate type starts from MSUF's shared values; barsOverrideSaved keeps that one copy.
-- The settings that are not split keep what a custom type already uses.
local function Snapshot(values, scope)
    local saved = Kinds.Key(scope, "barsOverrideSaved")
    if P.Get(ID, saved) then return end
    local settings = Shared()
    local lists = { snapshot[scope] }
    if not AnyCustom() then lists[2] = globalShared end
    for _, list in ipairs(lists) do
        for _, entry in ipairs(list) do
            if settings and settings[entry.legacy] ~= nil and not OwnAggro(entry) then
                values[entry.key] = settings[entry.legacy]
            end
        end
    end
    values[saved] = true
end

local function OverrideValues(scope, enabled, changes)
    local values = { [Kinds.Key(scope, "barsOverride")] = enabled }
    if enabled and not P.Get(ID, Kinds.Key(scope, "barsOverrideSaved")) then
        local lookKey = Kinds.Key(scope, "look")
        values[lookKey] = P.Get(ID, lookKey)
        Snapshot(values, scope)
    end
    for key, value in pairs(changes or {}) do values[key] = value end
    return values
end

function Textures.BarEdits(key, values)
    local entry = inherited[key]
    local scope = entry and ScopeOf(entry)
    if scope and not Custom(scope) and Shared() then return OverrideValues(scope, true, values) end
    return values
end

-- The old "hide bar borders" flag drew every plate type without an outline. Clearing it keeps that look in each
-- type's own outline mode.
local function OutlineValues(scope, key, value)
    local lookKey = Kinds.Key(scope, "look")
    local look = P.Get(ID, lookKey)
    if P.Get(ID, "hideHealthBarBorders") then
        local values = { hideHealthBarBorders = false }
        for _, kind in ipairs(SCOPES) do
            values[Kinds.Key(kind, "barsOverride")] = true
            local kindLook = Kinds.Key(kind, "look")
            values[kindLook] = P.Get(ID, kindLook)
            Snapshot(values, kind)
            values[Kinds.Key(kind, Kinds.Side[kind] .. "OutlineMode")] = OUTLINE_OFF
        end
        values[key] = value
        return values
    end
    local edits = { [lookKey] = look, [key] = value }
    if look == 2 or not Custom(scope) and Shared() then return OverrideValues(scope, true, edits) end
    return edits
end

-- Enemy and neutral plates can use either shape. Replace an active alternative in the same undo step.
local otherShape = {}
EachStored("enemySlantedHealth", function(scope, key)
    local roundedKey = Kinds.Key(scope, "roundedHealth")
    otherShape[key], otherShape[roundedKey] = roundedKey, key
end)

local function ShapeConflict(key, value)
    local other = otherShape[key]
    if value == true and other and P.Get(ID, other) then return other end
end

local function InstallGate()
    local previousGate = P.Gates[ID]
    P.Gates[ID] = function(rule, key)
        local entry, switch = inherited[key], overrideScope[key]
        if not entry and not switch then
            if previousGate then return previousGate(rule, key) end
            return true
        end
        local scope = switch or ScopeOf(entry)
        local shared = not Custom(scope) and Shared()
        if switch and not shared and not Custom(scope) then
            return false, "Unavailable on this client."
        end
        if entry and shared and shared[entry.legacy] ~= nil and not rule.autoOverride
            and not outlineScope[key] and Follows(entry, scope) then
            return false, P.Tr("Turn on \"%s\" to change this."):format(P.Tr("Use custom settings for this scope")),
                Kinds.Key(scope, "barsOverride"), false
        end
        if outlineScope[key] and P.Get(ID, Kinds.Key(outlineScope[key], "look")) == 2 then return true end
        if previousGate then return previousGate(rule, key) end
        return true
    end
end

function Textures.InstallEditorControls()
    InstallGate()
    local RuleRow = P.RuleRow
    function P.RuleRow(page, id, rule, ...)
        local row = RuleRow(page, id, rule, ...)
        if not row or id ~= ID then return row end
        local key = rule.key
        local mode, entry = outlineScope[key], inherited[key]
        if otherShape[key] then
            local set = row.set
            row.set = function(value)
                local other = ShapeConflict(key, value)
                if other then return P.SetMany(ID, { [key] = true, [other] = false }) end
                return set(value)
            end
        elseif mode then
            local function Values()
                local values = {}
                if Value(key) == 1 then
                    values[1] = { value = 1, text = P.Tr(rule.choices[1]), disabled = true }
                end
                local native = P.Get(ID, Kinds.Key(mode, "look")) == 2
                for choice = 2, #rule.choices do
                    if not native or choice ~= 3 then values[#values + 1] = { value = choice, text = P.Tr(rule.choices[choice]) } end
                end
                return values
            end
            row.values = Values
            P.MapDropdown(row, ID, key, function(value) return OutlineValues(mode, key, tonumber(value) or rule.default) end)
        elseif borderScope[key] then
            row.min = 1
            row.default = math.max(1, row.default)
        end
        if overrideScope[key] then
            local scope = overrideScope[key]
            row.set = function(value) return P.SetMany(ID, OverrideValues(scope, value)) end
        end
        -- Inspector bar settings (rule.autoOverride) turn "Use custom settings for this
        -- scope" on from the shared values, as that switch does; Bars keeps the switch.
        if rule.autoOverride and entry and not rule.color and not mode then
            local set = row.set
            local function Edits(value)
                local scope = ScopeOf(entry)
                if type(rule.default) == "number" then value = tonumber(value) or rule.default
                elseif type(rule.default) == "string" then value = value or "" end
                if entry.legacy == "selectionBorder" then
                    return Textures.BarEdits(key, { [key] = value, [scope .. "HideTargetBorder"] = false })
                end
                if Custom(scope) or not Shared() then return { [key] = value }, key end
                return OverrideValues(scope, true, { [key] = value })
            end
            if row.kind == "dropdown" then
                P.MapDropdown(row, ID, key, Edits)
            else
                row.set = function(value)
                    local edits, single = Edits(value)
                    if single then return set(value) end
                    return P.SetMany(ID, edits)
                end
            end
        end
        if entry and not rule.color then
            row.get = function()
                local value = Value(key)
                if borderScope[key] then return math.max(1, value) end
                return value
            end
            if rule.texture then row.values = function() return P.TextureValues(Value(key), rule.defaultLabel) end end
        end
        return row
    end
end


function Textures.Target(key)
    for _, spec in ipairs(sections) do
        if spec.registered then
            for _, candidate in ipairs(spec.keys) do
                if key == candidate then return spec end
            end
        end
    end
end

function Textures.LegacyRule(key)
    return legacyRules[key] == true
end

function Textures.BarDetailKeys()
    local keys = {}
    for _, spec in ipairs({ outline, rounded, slanted, highlight, absorb }) do
        for _, key in ipairs(spec.keys) do keys[#keys + 1] = key end
    end
    return keys
end

-- The plate type a nameplate section id names (suite_nameplates_<type>...); enemy for any other section.
local SECTION_PREFIX = "suite_nameplates_"
local function ScopeOfSection(section)
    local found
    for _, scope in ipairs(SCOPES) do
        if section:find("^" .. SECTION_PREFIX .. scope) and (not found or #scope > #found) then found = scope end
    end
    return found or "enemy"
end

-- The button of a section that opens the setting's part in the editor (these links opened MSUF's Bars and
-- Castbar pages before the rows moved here).
local function Link(ctx, body, y, width, section, spec, label, legacyTarget)
    local scope = ScopeOfSection(section)
    local target = KeyFor(scope, legacyTarget or spec.legacy[1])
    if not P.catalog[ID].rules[target] then target = spec.keys[1] end
    local buttonWidth = math.min(width, 240)
    local button = P.Button(ctx, body, label, 16, y, buttonWidth, function()
        if not P.Combat() then P.OpenNameplateSetting(target) end
    end, nil, P.Meta("suite_nameplates", ID, "link." .. target, "action", section))
    if spec == outline or (spec == highlight and label == highlight.title) then
        local gear = Bridge.AttachOutlineOverview(P.M, button, function()
            if spec == highlight then return "suite.nameplates." .. KeyFor(scope, "highlightBorderSize") end
            return "suite.nameplates." .. KeyFor(scope, Kinds.Side[scope] .. "BorderSize")
        end, true)
        if gear then button:SetWidth(buttonWidth - gear:GetWidth() - 4) end
    end
    return y - 38
end

function Textures.Link(ctx, body, y, width, section, isCast)
    local target = isCast and "nativeCastFillTexture" or "nativeHealthFillTexture"
    return Link(ctx, body, y, width, section, isCast and cast or health, isCast and OPEN_CAST or health.title, target)
end

function Textures.LinkOutline(ctx, body, y, width, section)
    local side = Kinds.Side[ScopeOfSection(section)]
    y = Link(ctx, body, y, width, section, outline, outline.title, side .. "OutlineMode")
    return Link(ctx, body, y, width, section, highlight, highlight.title)
end

function Textures.LinkCastTarget(ctx, body, y, width, section)
    return Link(ctx, body, y, width, section, highlight, "Cast target highlight style", "castTargetHighlightStyle")
end

function Textures.LinkShapes(ctx, body, y, width, section)
    y = Link(ctx, body, y, width, section, rounded, rounded.title)
    return Link(ctx, body, y, width, section, slanted, slanted.title)
end

function Textures.LinkAbsorbs(ctx, body, y, width, section)
    return Link(ctx, body, y, width, section, absorb, absorb.title)
end

-- prefix: the stored key of a gradient up to its direction ("neutralHealthGradient").
local function ToggleGradientDirection(prefix, key)
    local count = 0
    for _, direction in ipairs(gradientDirections) do
        if Value(prefix .. direction[2]) then count = count + 1 end
    end
    local active = Value(key) == true
    if active and count == 1 or count == 0 and key == prefix .. "DirRight" then return end
    P.Set(ID, key, not active)
end

local function GradientDirections(ctx, body, prefix, x, y, page, section)
    local theme = P.T
    local pad = theme.Panel(body, nil, theme.colors.panel2, theme.colors.borderSoft)
    pad:SetPoint("TOPLEFT", body, "TOPLEFT", x, y)
    pad:SetSize(104, 78)
    local center = pad:CreateTexture(nil, "ARTWORK")
    center:SetPoint("CENTER")
    center:SetSize(10, 10)
    local rim = theme.colors.coreRim or { .043, .096, .150 }
    center:SetColorTexture(rim[1], rim[2], rim[3], .95)
    local buttons = {}
    for i, direction in ipairs(gradientDirections) do
        local key = prefix .. direction[2]
        local rule = P.catalog[ID].rules[key]
        local button = theme.Button(pad, direction[1], 22, 18)
        button:SetPoint("TOPLEFT", direction[3], direction[4])
        if theme.CenterButtonLabel then theme.CenterButtonLabel(button) end
        button:SetScript("OnClick", function()
            if P.RuleEnabled(ID, rule) then ToggleGradientDirection(prefix, key) end
        end)
        if P.W.SetControlDisabledReason then
            P.W.SetControlDisabledReason(button, function() return select(2, P.RuleEnabled(ID, rule, nil, true)) end)
        end
        if P.M.RegisterControlMetadata then
            P.M.RegisterControlMetadata(button, P.Meta(page or health.page, ID, key, "setting", section or health.section),
                rule.label, "button")
        end
        if P.M.AddTooltip then P.M.AddTooltip(button, P.Tr(rule.label),
            P.Tr("Select one or more edges. At least one direction stays active."), { hook = true }) end
        buttons[i] = { button = button, rule = rule }
    end
    local function Refresh()
        local any = false
        for _, entry in ipairs(buttons) do
            if Value(entry.rule.key) then any = true end
        end
        pad:SetAlpha(P.RuleEnabled(ID, buttons[1].rule) and 1 or .45)
        for _, entry in ipairs(buttons) do
            entry.button:SetActive(Value(entry.rule.key) == true or not any and entry.rule.key == prefix .. "DirRight")
            P.W.SetControlEnabled(entry.button, P.RuleEnabled(ID, entry.rule))
        end
    end
    P.M.TrackRefresh(ctx, Refresh)
    Refresh()
end

-- label and the legacy color key, resolved for the current type.
local HIGHLIGHTS = {
    { key = "target", label = "Target", color = "selectionTargetColor" },
    { key = "focus", label = "Focus", color = "selectionFocusColor" },
    { key = "aggro", label = "Aggro", color = "highlightAggroColor" },
    { key = "mouseover", label = "Mouseover", color = "highlightMouseoverColor" },
}
-- The two lists a plate type can order by dragging: its highlight borders and the colors of its health bar. The saved
-- order holds the positions in items.
local PRIORITY = {
    highlight = { items = HIGHLIGHTS, switch = "highlightPriority", order = "highlightOrder",
        hint = "The highest active highlight wins.",
        read = function(saved) return P.Suite.NameplateStyle.HighlightOrder(saved) end },
    health = { items = P.Suite.NameplateExtensions.HealthColors, switch = "enemyHealthColorPriority",
        order = "enemyHealthColorOrder", hint = "The highest active color wins.",
        read = P.Suite.NameplateExtensions.HealthOrder },
}

local function AggroModeRow(built)
    local read = Bridge.SharedAggroBorderEnabled
    if not read or read() == nil then return end
    local values = {}
    for _, row in ipairs(built.rows) do
        local scope = Kinds.KindOf(row.id)
        if scope and row.id == Kinds.Key(scope, "highlightAggro") then
            local key, override = row.id, Kinds.Key(scope, "highlightAggroOverride")
            row.kind = "dropdown"
            row.values = function()
                local on, off = P.Tr("On"), P.Tr("Off")
                local shared = read() and on or off
                return {
                    { value = 1, text = ("%s (%s)"):format(P.Tr("Shared"), shared) },
                    { value = 2, text = on }, { value = 3, text = off },
                }
            end
            row.get = function()
                if not P.Get(ID, override) then return 1 end
                return P.Get(ID, key) and 2 or 3
            end
            P.MapDropdown(row, ID, key, function(value)
                if value == 1 then return { [override] = false }, override end
                if value == 2 or value == 3 then return { [override] = true, [key] = value == 2 } end
            end)
            values[key] = row.values
        end
    end
    return next(values) and values
end

local function HighlightGrid(ctx, body, keys, y, width, prepare, page, section)
    local rules = {}
    for _, key in ipairs(keys) do rules[#rules + 1] = P.catalog[ID].rules[key] end
    page, section = page or highlight.page, section or highlight.section
    local built = P.RuleRows(page, ID, rules, nil, section)
    local aggroValues = AggroModeRow(built)
    local bottom, entries = P.RuleGrid(ctx, body, page, ID, rules, y, width, nil, section, 1, built)
    for _, entry in ipairs(entries) do
        if entry.widget and prepare then P.HM.SetSearchTargetPrepare(entry.widget, prepare) end
        local choices = aggroValues and aggroValues[entry.rule.key]
        if choices and entry.widget and entry.widget.SetValues then
            local widget = entry.widget
            local previous = Bridge.SharedAggroBorderEnabled()
            P.M.TrackRefresh(ctx, function()
                local shared = Bridge.SharedAggroBorderEnabled()
                if shared ~= previous then
                    previous = shared
                    widget:SetValues(choices())
                end
            end)
        end
    end
    if aggroValues then
        P.Button(ctx, body, "Edit Shared Aggro border", 16, bottom, math.min(width, 240),
            function() Bridge.OpenSharedAggroBorder(P.M) end)
        bottom = bottom - 34
    end
    return bottom
end

-- plate: the plate type the order belongs to; by default the one the Nameplates page shows.
local function SaveOrder(list, plate, order)
    local digits = {}
    for i, key in ipairs(order) do digits[i] = list.digits[key] end
    P.Set(ID, KeyFor(plate, list.order), table.concat(digits))
end

-- Friendly plates keep the aggro slot in the saved order, but have no aggro color override. A pattern has no color.
local function PriorityColor(item, plate)
    if not item.color then return { 1, 1, 1 } end
    local rules, key = P.catalog[ID].rules, KeyFor(plate, item.color)
    return { P.RGB(rules[key] and P.Get(ID, key) or rules[Kinds.Key("enemy", item.color)].default) }
end

local function PriorityRows(list, ctx, panel, width, prepare, top, rowsOnly, page, section, plate)
    if not list.digits then
        list.digits = {}
        for i, item in ipairs(list.items) do list.digits[item.key] = i end
    end
    local function Plate() return plate or CurrentScope() end
    local function Rule() return P.catalog[ID].rules[KeyFor(Plate(), list.switch)] end
    local function Order() return list.read(P.Get(ID, KeyFor(Plate(), list.order))) end
    local y = rowsOnly and top or HighlightGrid(ctx, panel, { Rule().key }, top, width, prepare, page, section)
    local function Enabled() return P.Get(ID, Rule().key) and P.RuleEnabled(ID, Rule()) end
    local hint = P.Text(panel, list.hint, 16, y, width)
    y = y - (hint:GetStringHeight() or 14) - 8
    local definitions = {}
    for i, item in ipairs(list.items) do definitions[i] = { key = item.key, label = P.Tr(item.label) } end
    local holder, refresh = Bridge.HighlightPriorityRows(P.M, panel, definitions, {
        x = 16, y = y, width = math.min(width, 240), dragAllowed = Enabled,
        onReorder = function(rows)
            local order = {}
            for _, row in ipairs(rows) do order[row.slotIndex] = row.key end
            if Enabled() then SaveOrder(list, Plate(), order) end
        end,
    })
    if holder then
        local function Refresh()
            local colors = {}
            for _, item in ipairs(list.items) do colors[item.key] = PriorityColor(item, Plate()) end
            refresh(Order(), Enabled(), colors)
        end
        P.M.TrackRefresh(ctx, Refresh)
        Refresh()
        return y - holder:GetHeight() - 10
    end
    for i = 1, #definitions do
        local button = P.Button(ctx, panel, list.items[i].label, 16, y, math.min(width, 240), function()
            if i < 2 or not Enabled() then return end
            local order = Order()
            order[i], order[i - 1] = order[i - 1], order[i]
            SaveOrder(list, Plate(), order)
        end, function() return i > 1 and Enabled() end)
        P.M.TrackRefresh(ctx, function()
            local order = Order()
            local label = definitions[list.digits[order[i]]].label
            P.SetButtonText(button, i == 1 and label or P.Tr("Move %s up"):format(label))
        end)
        y = y - 34
    end
    return y
end

Textures.Editors = { gradient = GradientDirections, aggro = AggroModeRow,
    priority = function(...) return PriorityRows(PRIORITY.highlight, ...) end,
    healthPriority = function(...) return PriorityRows(PRIORITY.health, ...) end }

-- The shape of every plate type at once: the switch reads on while every plate type has the shape on and
-- writes every type's own setting (the Nameplates switch and the cut direction of MSUF's Bars page did this).
local function EveryType(keys, value)
    local values = {}
    for _, key in ipairs(keys) do
        values[key] = value
        local other = ShapeConflict(key, value)
        if other then values[other] = false end
    end
    return P.SetMany(ID, values)
end

local function AllOn(keys)
    for _, key in ipairs(keys) do
        if not P.Get(ID, key) then return false end
        -- Older profiles can have both flags set. Rounded wins until a slant is explicitly applied.
        if key:match("SlantedHealth$") and ShapeConflict(key, true) then return false end
    end
    return true
end
Textures.EveryType, Textures.AllOn = EveryType, AllOn

-- Custom editors of the groups the Nameplates page hosts as rows (plan D4); page and section default to the
-- ids the group had on MSUF's Bars page.
Textures.GradientDirections = GradientDirections
Textures.AggroModeRow = AggroModeRow
Textures.HighlightGrid = HighlightGrid

-- The Nameplates page holds every nameplate bar setting next to the preview (plan D8). A note on another
-- page (the Fonts note, the Bars host scope) says so with this button. part is the part the button selects.
function Textures.OpenNameplates(part)
    P.M.SelectPage("suite_nameplates")
    local nav = P.NameplatesNav
    if nav then nav.SelectPart(part or "health", { tab = "all" }) end
end

function Textures.NoteSection(ctx, builder, page, section, text, part)
    return P.LazySection(builder, section, P.Tr("Nameplates"), true, {
        content = function(body)
            local width = math.max(240, (P.HM.GetSectionWidth(body) or builder.width or 720) - 32)
            local note = P.Text(body, text, 16, -18, width)
            local y = -18 - math.max(14, math.ceil(note:GetStringHeight() or 14)) - 14
            P.Button(ctx, body, "Edit in Nameplates", 16, y, math.min(width, 240), function()
                Textures.OpenNameplates(part)
            end, nil, P.Meta(page, ID, "action.editInNameplates", "action", section))
            return y - 40
        end,
        finish = function(body, y) P.FinishBody(builder, body, y) end,
    })
end

---------------------------------------------------------------- resets
-- The two resets MSUF's Bars page (Nameplates scope) and Castbar page had for the Suite: every key of the set back
-- to its catalog default. The bar set also clears the retired border flags and the saved first custom looks.
function Textures.BarDefaults()
    local rules, defaults = P.catalog[ID].rules, {}
    local function Add(key)
        local rule = rules[key]
        if rule then defaults[key] = rule.default end
    end
    for _, key in ipairs(health.keys) do Add(key) end
    for _, scope in ipairs(SCOPES) do defaults[Kinds.Key(scope, "barsOverrideSaved")] = false end
    for key in pairs(legacyRules) do Add(key) end
    for _, key in ipairs(Textures.BarDetailKeys()) do Add(key) end
    return defaults
end

function Textures.CastDefaults()
    local rules, defaults = P.catalog[ID].rules, {}
    for _, key in ipairs(cast.keys) do
        if rules[key] then defaults[key] = rules[key].default end
    end
    return defaults
end

-- One question, one undo step; the editor and its preview refresh after.
local RESETS = {
    bars = { key = "nameplate-bars-reset", label = "Reset nameplate bars", defaults = Textures.BarDefaults,
        question = "Reset the bar look, outline, highlights, absorbs and shape of every plate type to their defaults?" },
    cast = { key = "nameplate-cast-textures-reset", label = "Reset nameplate castbar textures", defaults = Textures.CastDefaults,
        question = "Reset the castbar textures and colors of every plate type to their defaults?" },
}
function Textures.ConfirmReset(which)
    local reset = RESETS[which]
    if not reset or P.Combat() then return false end
    P.Confirm(reset.key, P.Tr(reset.question), function()
        P.WithHistory(P.Tr(reset.label), "nameplates:" .. reset.key, function() return P.S.ResetKeys(ID, reset.defaults()) end)
        P.Refresh()
    end)
    return true
end

---------------------------------------------------------------- old targets
-- Old targets (saved searches, favourites, links) of the Suite's rows on MSUF's Bars and Castbar pages open the
-- Nameplates editor: a setting through its key (a favourite through the control id it had), one of the removed
-- sections through the registry's old section id. MSUF's own sections of those pages are not touched. While the
-- Bars host scope is registered (hostScope), the Bars targets stay with its resolver.
local hostScope = false
local formerControls

local function FormerKey(controlId)
    if not controlId then return end
    if not formerControls then
        formerControls = {}
        local function Add(page, section, key)
            local id = P.Meta(page, ID, key, "setting", section).controlId
            if id then formerControls[id] = key end
        end
        for _, spec in pairs(Textures.Specs) do
            for _, key in ipairs(spec.keys) do Add(spec.page, spec.section, key) end
        end
        Add("opt_bars", "bars_slanted", slanted.keys[1])
        Add("opt_bars", "bars_rounded", rounded.keys[1])
    end
    return formerControls[controlId]
end

local function FormerSection(page, section)
    if not (REMOVED[section] or section == cast.section or section == NOTE_SECTION) then return end
    for _, id in ipairs({ page .. ":" .. section, section, (section:gsub("^suite_", "")) }) do
        if P.NameplatesRegistry.LegacySection(id) then return id end
    end
end

local function ResolveFormer(page, target)
    if type(target) ~= "table" or page ~= "opt_castbar" and (page ~= "opt_bars" or hostScope) then return end
    local key = (target.settingKey or ""):match("^msufsuite%.nameplates%.(.+)$") or FormerKey(target.controlId)
    if key and not P.NameplatesRegistry.Setting(key) then key = nil end
    local section = not key and FormerSection(page, target.sectionId)
    if not (key or section) then return end
    local copy = {}
    for field, value in pairs(target) do copy[field] = value end
    copy.pageKey = "suite_nameplates"
    if key then
        copy.settingKey = "msufsuite.nameplates." .. key
        copy.controlId, copy.controlPath, copy.identityKey, copy.actionKey = nil, nil, nil, nil
    else
        copy.sectionId = section
    end
    local host = P.NameplatesSearchHost
    local nextPage, nextTarget, route
    if host then nextPage, nextTarget, route = host.ResolveTarget("suite_nameplates", copy) end
    if nextPage then return nextPage, nextTarget, route end
    return "suite_nameplates", copy, {}
end
Textures.ResolveFormer = ResolveFormer

---------------------------------------------------------------- registration
-- MSUF's "Apply slanted bars to all frames" turns nameplate slanting on through one target: every plate type that
-- has the setting. A host without the target keeps the Bars scope for it (the 7.0 core has no preset hook yet).
function Textures.Register()
    if not P.Suite.Client.isMainline then return end
    hostScope = false
    if Bridge.HasSlantedPresetTarget(P.M) then
        local keys = Expand({ "enemySlantedHealth" })
        Bridge.RegisterSlantedPresetTarget(P.M, "suite_nameplates", {
            getEnabled = function() return AllOn(keys) end,
            setEnabled = function(value) return EveryType(keys, value) end,
        })
    else
        hostScope = P.NameplateBarsHostScope.Register() == true
    end
    Bridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite.FormerNameplateBars", ResolveFormer)
end
