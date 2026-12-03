local _, P = ...
-- The bar look of every plate type on MSUF's Bars page and in the Nameplates editor. Every setting is stored per
-- plate type (NameplateKinds.lua): a key named here is the stored key of one type, the page's current type or the
-- type a key belongs to decides which look a row shows. "Use custom settings for this scope" is the type's own
-- <type>BarsOverride: while it is off the type draws with MSUF's shared bar look (HostBridge.SharedNameplateBars).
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
    legacy = { "nativeHealthFillTexture", "nativeHealthBackgroundTexture", "powerFillTexture",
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

-- Settings the old Bars page showed that have no row of their own any more.
local legacyRules = {}
for _, key in ipairs(Expand({ "enemyBorderEnabled", "friendlyBorderEnabled", "enemyNativeBorderEnabled",
    "friendlyNativeBorderEnabled", "hideHealthBarBorders" })) do
    legacyRules[key] = true
end
local roundedRules = {}
for _, key in ipairs(rounded.keys) do roundedRules[key] = true end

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

Textures.OutlineValue = Value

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

local function SetOverride(scope, enabled, changes)
    local values = { [Kinds.Key(scope, "barsOverride")] = enabled }
    if enabled and not P.Get(ID, Kinds.Key(scope, "barsOverrideSaved")) then
        local lookKey = Kinds.Key(scope, "look")
        values[lookKey] = P.Get(ID, lookKey)
        Snapshot(values, scope)
    end
    for key, value in pairs(changes or {}) do values[key] = value end
    return P.SetMany(ID, values)
end

-- The old "hide bar borders" flag drew every plate type without an outline. Clearing it keeps that look in each
-- type's own outline mode.
local function SetOutlineMode(scope, key, value)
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
        return P.SetMany(ID, values)
    end
    if look == 2 or not Custom(scope) and Shared() then
        return SetOverride(scope, true, { [lookKey] = look, [key] = value })
    end
    return P.SetMany(ID, { [lookKey] = look, [key] = value })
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
            return false, P.Tr("Turn on \"%s\" to change this."):format(P.Tr("Use custom settings for this scope"))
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
        if mode then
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
            row.set = function(value) return SetOutlineMode(mode, key, tonumber(value) or rule.default) end
        elseif borderScope[key] then
            row.min = 1
            row.default = math.max(1, row.default)
        end
        if overrideScope[key] then
            local scope = overrideScope[key]
            row.set = function(value) return SetOverride(scope, value) end
        end
        -- Inspector bar settings (rule.autoOverride) turn "Use custom settings for this
        -- scope" on from the shared values, as that switch does; Bars keeps the switch.
        if rule.autoOverride and entry and not rule.color and not mode then
            local set = row.set
            row.set = function(value)
                local scope = ScopeOf(entry)
                if Custom(scope) or not Shared() then return set(value) end
                if type(rule.default) == "number" then value = tonumber(value) or rule.default
                elseif type(rule.default) == "string" then value = value or "" end
                return SetOverride(scope, true, { [key] = value })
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
    return legacyRules[key] == true or roundedRules[key] == true and not rounded.registered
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

local function Link(ctx, body, y, width, section, spec, label, legacyTarget)
    if not spec.registered then return y end
    local scope = ScopeOfSection(section)
    local target = KeyFor(scope, legacyTarget or spec.legacy[1])
    if not P.catalog[ID].rules[target] then target = spec.keys[1] end
    local buttonWidth = math.min(width, 240)
    local button = P.Button(ctx, body, label, 16, y, buttonWidth, function()
        local key = "msufsuite.nameplates." .. target
        if not Bridge.OpenExactMenuSetting(P.M, spec.page, spec.section, key) then
            P.M.SelectPage(spec.page)
            local page = P.M.cache and P.M.cache[spec.page]
            local sections = page and page.sections
            local target = sections and (sections[spec.section] or sections[NOTE_SECTION])
            local entry = target and P.HM.GetSectionEntry(target)
            local reveal = entry and P.HM.GetSectionEnsureVisible(entry)
            if reveal then reveal() end
            if target and P.W.FocusCollapsibleSection then
                P.W.FocusCollapsibleSection(target, { persist = true })
            elseif entry then
                entry.SetOpenImmediate(true)
            end
        end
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
    return Link(ctx, body, y, width, section, isCast and cast or health, isCast and OPEN_CAST or health.title)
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
local HIGHLIGHT_DIGITS = { target = 1, focus = 2, aggro = 3, mouseover = 4 }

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
            row.set = function(value)
                if value == 1 then
                    P.Set(ID, override, false)
                elseif value == 2 or value == 3 then
                    P.SetMany(ID, { [override] = true, [key] = value == 2 })
                end
            end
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
local function SaveHighlightOrder(plate, order)
    local digits = {}
    for i, key in ipairs(order) do digits[i] = HIGHLIGHT_DIGITS[key] end
    P.Set(ID, KeyFor(plate, "highlightOrder"), table.concat(digits))
end

local function HighlightPriority(ctx, panel, width, prepare, top, rowsOnly, page, section, plate)
    local function Plate() return plate or CurrentScope() end
    local function Rule() return P.catalog[ID].rules[KeyFor(Plate(), "highlightPriority")] end
    local Style = P.Suite.NameplateStyle
    local function Order() return Style.HighlightOrder(P.Get(ID, KeyFor(Plate(), "highlightOrder"))) end
    local y = rowsOnly and top or HighlightGrid(ctx, panel, { Rule().key }, top, width, prepare, page, section)
    local function Enabled() return P.Get(ID, Rule().key) and P.RuleEnabled(ID, Rule()) end
    local hint = P.Text(panel, "The highest active highlight wins.", 16, y, width)
    y = y - (hint:GetStringHeight() or 14) - 8
    local definitions = {}
    for i, mode in ipairs(HIGHLIGHTS) do definitions[i] = { key = mode.key, label = P.Tr(mode.label) } end
    local holder, refresh = Bridge.HighlightPriorityRows(P.M, panel, definitions, {
        x = 16, y = y, width = math.min(width, 240), dragAllowed = Enabled,
        onReorder = function(rows)
            local order = {}
            for _, row in ipairs(rows) do order[row.slotIndex] = row.key end
            if Enabled() then SaveHighlightOrder(Plate(), order) end
        end,
    })
    if holder then
        local function Refresh()
            local colors = {}
            for _, mode in ipairs(HIGHLIGHTS) do
                local key = KeyFor(Plate(), mode.color)
                -- Friendly plates keep the aggro slot in the saved order, but have no aggro color override.
                local value = P.catalog[ID].rules[key] and P.Get(ID, key)
                colors[mode.key] = { P.RGB(value or P.catalog[ID].rules[Kinds.Key("enemy", mode.color)].default) }
            end
            refresh(Order(), Enabled(), colors)
        end
        P.M.TrackRefresh(ctx, Refresh)
        Refresh()
        return y - holder:GetHeight() - 10
    end
    for i = 1, #definitions do
        local button = P.Button(ctx, panel, HIGHLIGHTS[i].label, 16, y, math.min(width, 240), function()
            if i < 2 or not Enabled() then return end
            local order = Order()
            order[i], order[i - 1] = order[i - 1], order[i]
            SaveHighlightOrder(Plate(), order)
        end, function() return i > 1 and Enabled() end)
        P.M.TrackRefresh(ctx, function()
            local order = Order()
            P.SetButtonText(button, i == 1 and definitions[HIGHLIGHT_DIGITS[order[i]]].label
                or P.Tr("Move %s up"):format(definitions[HIGHLIGHT_DIGITS[order[i]]].label))
        end)
        y = y - 34
    end
    return y
end

Textures.Editors = { gradient = GradientDirections, aggro = AggroModeRow, priority = HighlightPriority }

-- The enemy plate type's view of the settings: the shape samples of MSUF's Bars page follow it.
local function SampleView()
    Kinds.Resolve(P.S.Config(ID))
    return Kinds.Views.enemy
end

local function ShapePreview(card, width, height, settings)
    local Style = P.Suite.NameplateStyle
    local host = CreateFrame("Frame", nil, card)
    host:SetPoint("TOPLEFT", card, "TOPLEFT", 20, -36)
    host:SetSize(width, height)
    local function Bar(y, size, value, r, g, b)
        local bar = CreateFrame("StatusBar", nil, host)
        bar:SetPoint("TOPLEFT", host, "TOPLEFT", 0, y)
        bar:SetSize(width, size)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetStatusBarColor(r, g, b)
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(value)
        local background = bar:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints(bar)
        background:SetColorTexture(.11, .11, .11, 1)
        return bar, background, Style.CreateBorder(bar)
    end
    local health, healthBack, healthBorder = Bar(0, height - 10, 78, .72, .24, .18)
    local power, powerBack, powerBorder = Bar(10 - height, 10, 66, .25, .48, .81)
    function host:Refresh()
        local enabled, material, shapedPower = settings(SampleView())
        Style.SetShapeSample(health, healthBorder, enabled, health:GetStatusBarTexture(), nil, material, healthBack)
        Style.SetShapeSample(power, powerBorder, enabled and shapedPower, power:GetStatusBarTexture(), nil, material, powerBack)
        Style.PaintBorder(healthBorder, health, 1, "000000")
        Style.PaintBorder(powerBorder, power, 1, "000000")
    end
    return host
end

-- MSUF's Bars page has one row for the shape: it reads on while every plate type has the shape on and writes
-- every type's own setting.
local function EveryType(keys, value)
    local values = {}
    for _, key in ipairs(keys) do values[key] = value end
    return P.SetMany(ID, values)
end

local function AllOn(keys)
    for _, key in ipairs(keys) do
        if not P.Get(ID, key) then return false end
    end
    return true
end

local function ShapeProvider(legacy, section, settings)
    local keys = Expand({ legacy })
    return {
        enabledMeta = P.Meta("opt_bars", ID, keys[1], "setting", section),
        getEnabled = function() return AllOn(keys) end,
        setEnabled = function(value) return EveryType(keys, value) end,
        preview = function(card, width, height) return ShapePreview(card, width, height, settings) end,
    }
end

local function SlantedProvider()
    local Style = P.Suite.NameplateStyle
    local provider = ShapeProvider("enemySlantedHealth", "bars_slanted", Style.SlantedSettings)
    local directions = Expand({ "slantedDirection" })
    provider.getDirection = function() return Style.SlantedDirections[P.Get(ID, directions[1])] or "DEFAULT" end
    provider.setDirection = function(value)
        for index, direction in ipairs(Style.SlantedDirections) do
            if direction == value then return EveryType(directions, index) end
        end
        return false
    end
    return provider
end

-- Custom editors of the sections the scope no longer builds. The Nameplates page
-- hosts them as group rows (plan D4); page and section default to the old Bars ids.
Textures.GradientDirections = GradientDirections
Textures.AggroModeRow = AggroModeRow
Textures.HighlightGrid = HighlightGrid
Textures.HighlightPriority = HighlightPriority

-- The Nameplates page holds every nameplate bar setting next to the preview
-- (plan D8), so the Bars scope keeps one note and this button instead of a
-- second copy of the controls. part is the Nameplates part the button selects.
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

local function BaseProvider(spec)
    local rules, defaults = {}, {}
    for _, key in ipairs(spec.keys) do
        local rule = P.catalog[ID].rules[key]
        if rule then
            rules[#rules + 1] = rule
            defaults[key] = rule.default
        end
    end
    return {
        build = function(ctx, builder)
            P.M.TrackRefresh(ctx, P.ForgetAvailability)
            P.RuleSection(ctx, builder, spec.page, ID, spec.section, P.Tr(spec.title), rules, { open = false })
        end,
        canReset = function() return P.Available(ID) end,
        prepare = function() return not P.Combat() end,
        reset = function() return P.S.ResetKeys(ID, defaults) end,
        finish = P.Refresh,
        warning = function() return P.Tr("This also resets the nameplate textures on this page.") end,
    }, defaults
end

-- The scope builds the note only. Saved values, Reset, the Rounded and Slanted
-- switches in the shared host sections and the search targets stay as they were.
local function BarsProvider()
    local provider, defaults = BaseProvider(health)
    for _, scope in ipairs(SCOPES) do defaults[Kinds.Key(scope, "barsOverrideSaved")] = false end
    provider.build = function(ctx, builder)
        P.M.TrackRefresh(ctx, P.ForgetAvailability)
        Textures.NoteSection(ctx, builder, health.page, NOTE_SECTION,
            P.Tr("Nameplate bars are now set on the Nameplates page, next to the preview."), "health")
    end
    provider.warning = function() return P.Tr("Reset %s to defaults?"):format(P.Tr("Nameplates")) end
    local reset = provider.reset
    provider.reset = function()
        for key in pairs(legacyRules) do
            local rule = P.catalog[ID].rules[key]
            if rule then defaults[key] = rule.default end
        end
        for _, key in ipairs(Textures.BarDetailKeys()) do
            local rule = P.catalog[ID].rules[key]
            if rule then defaults[key] = rule.default end
        end
        return reset()
    end
    if Bridge.HasSharedSlantedBars(P.M) then provider.slanted = SlantedProvider() end
    if Bridge.HasSharedRoundedBars(P.M) then
        provider.rounded = ShapeProvider("roundedHealth", rounded.section, P.Suite.NameplateStyle.RoundedSettings)
    end
    return provider
end

-- The setting key of a search target: the shape's first stored key, or the name it had before the split.
local function IsTarget(spec, key)
    local prefix = "msufsuite.nameplates."
    return key == prefix .. spec.keys[1] or key == prefix .. spec.legacy[1]
end

-- Old targets (saved searches, favourites, links) of a section the scope no
-- longer builds land on the note and its button; the shared Rounded and
-- Slanted sections still open themselves.
local function ResolveBars(provider, page, target)
    local section = page == health.page and target and target.sectionId
    if not section then return end
    local key = target.settingKey
    if provider.slanted and section == slanted.section and IsTarget(slanted, key)
        or provider.rounded and section == rounded.section and IsTarget(rounded, key) then
        Bridge.SelectBarsExtension(P.M, "suite_nameplates")
    end
    if section == rounded.section or provider.slanted and section == slanted.section then
        return page, target, { accordion = { [page .. ":" .. section] = true } }
    end
    if REMOVED[section] or not provider.slanted and section == slanted.section then
        local note = P.Meta(page, ID, "action.editInNameplates", "action", NOTE_SECTION)
        note.pageKey = page
        return page, note, { accordion = { [page .. ":" .. NOTE_SECTION] = true } }
    end
end

local function RegisterBars()
    local provider = BarsProvider()
    health.registered = Bridge.RegisterBarsScope(P.M, "suite_nameplates", P.Tr("Nameplates"), provider)
    if health.registered then
        if provider.slanted then slanted.section = "bars_slanted" end
        rounded.registered, slanted.registered = provider.rounded ~= nil, provider.slanted ~= nil
    else
        provider.slanted, provider.rounded = nil, nil
        health.registered = Bridge.RegisterPageTail(P.M, health.page, "MSUF_Suite." .. health.section, provider)
    end
    outline.registered, highlight.registered, absorb.registered = health.registered, health.registered, health.registered
    Bridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite.NameplateHealthTextures", function(page, target)
        return ResolveBars(provider, page, target)
    end)
end

function Textures.Register()
    if not P.Suite.Client.isMainline then return end
    RegisterBars()
    cast.registered = Bridge.RegisterPageTail(P.M, cast.page, "MSUF_Suite." .. cast.section, (BaseProvider(cast)))
end
