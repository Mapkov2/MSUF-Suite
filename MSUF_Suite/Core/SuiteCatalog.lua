local _, NS = ...
-- Settings schema shared by the controller, profile IO and the menu. Feature
-- files under Core/Catalog declare their modules with these builders; Finalize
-- derives the defaults once every catalog file has loaded.
local catalog, order = {}, {}
NS.SuiteCatalog, NS.SuiteOrder = catalog, order
local Build = {}
NS.CatalogBuild = Build
-- Append only. Indices match GlowEngine.Styles and the saved CDM style numbers.
Build.GlowStyles = { "Blizzard alert", "Marching ants", "Pulse", "Border", "Pixel", "Autocast" }

-- The builder of one catalog file: every module it declares runs in that
-- load-on-demand addon (spec.addon). Related Quality of Life helpers share
-- one runtime addon; their settings and event subscriptions remain
-- independent after it loads.
function Build.Forever()
    if NS.Client.isForever then return true end
    return false, "Available only in WoW Forever"
end

function Build.ForAddon(addon)
    return setmetatable({
        Module = function(id, spec)
            spec.addon = addon
            return Build.Module(id, spec)
        end,
    }, { __index = Build })
end

-- Class colors are character identity, so resolve them only on cold settings
-- paths. Renderers read these stable preset tables just like authored looks.
local classPresets, classReady = {}, false
local classPalette = { accent = "e6ecf2", border = "737679", label = "e6ecf2" }
local Looks = { classRevision = 0 }
NS.SuiteLooks = Looks
local function Hex(r, g, b)
    return string.format("%02x%02x%02x", math.floor(r * 255 + .5),
        math.floor(g * 255 + .5), math.floor(b * 255 + .5))
end
function Looks.RefreshClassColor()
    if classReady then return end
    -- Blizzard UnitUtil.lua uses UnitClass("player") with C_ClassColor.
    local _, class = UnitClass("player")
    if type(class) ~= "string" then return end
    local color = C_ClassColor.GetClassColor(class)
    if type(color) ~= "table" then return end
    local r, g, b = color.r, color.g, color.b
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number"
        or r ~= r or g ~= g or b ~= b then return end
    r, g, b = math.max(0, math.min(1, r)), math.max(0, math.min(1, g)), math.max(0, math.min(1, b))
    classReady = true
    classPalette.accent = Hex(r, g, b)
    classPalette.border = Hex(r * .5, g * .5, b * .5)
    classPalette.label = Hex(.6 + r * .4, .6 + g * .4, .6 + b * .4)
    for i = 1, #classPresets do
        local entry = classPresets[i]
        for key, role in pairs(entry.fields) do entry.preset[key] = classPalette[role] end
    end
    Looks.classRevision = Looks.classRevision + 1
end
function Build.ClassPreset(base, fields)
    local preset = {}
    for key, value in pairs(base) do preset[key] = value end
    for key, role in pairs(fields) do preset[key] = classPalette[role] end
    classPresets[#classPresets + 1] = { preset = preset, fields = fields }
    return preset
end

-- The nine anchor points of every "Screen anchor" and position choice, with
-- their choice labels. Saved profiles store the choice index, so this order
-- never changes.
NS.AnchorPoints = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
NS.AnchorLabels = { "Top left", "Top", "Top right", "Left", "Center", "Right", "Bottom left", "Bottom", "Bottom right" }
-- MSUF's aura icon shapes on the Suite's icons (drawn by MSUF 7.0 through
-- HostBridge.ApplyIconShape; older hosts draw every icon square): MSUF's id
-- per choice and the choice label. Saved settings store the index, so this
-- order never changes.
-- STAR is left out, as on the action bars: MSUF's star ring is a filled
-- silhouette that only works behind the icon, and the Border and Pulse glows
-- and the press flash draw above it, so they could not follow the shape.
NS.IconShapeIds = { "RECTANGLE", "CIRCLE", "ROUNDED", "DIAMOND", "HEXAGON", "BLIZZARD" }
NS.IconShapeLabels = { "Square", "Circle", "Rounded", "Diamond", "Hexagon", "Blizzard portrait" }

local internedChoices, protoMeta = {}, {}
local function InternChoices(labels)
    if not internedChoices then return labels end
    local key = table.concat(labels, "\0")
    local existing = internedChoices[key]
    if existing then return existing end
    internedChoices[key] = labels
    return labels
end
function Build.ProtoMeta(proto)
    if not protoMeta then return { __index = proto } end
    local mt = protoMeta[proto]
    if not mt then mt = { __index = proto } protoMeta[proto] = mt end
    return mt
end

local getmetatable, rawget = getmetatable, rawget
local function CtxIndex(rule, field)
    local mt = getmetatable(rule)
    if mt._arr then
        if field == "key" then return rawget(rule, 1) end
        if field == "default" and rawget(rule, 3) ~= nil then return rawget(rule, 3) end
    end
    local ctx = rawget(rule, mt._arr and 2 or mt._ctxField)
    if field == "section" then return ctx[mt._secKey] end
    if field == "sectionTitle" then return ctx[mt._titleKey] end
    if mt._extraField and field == mt._extraField then return ctx[mt._extraCtxKey] end
    if field == "label" and mt._label then
        if mt._labelFmt then return mt._labelFmt:format(ctx.name) end
        if mt._labelArg then return mt._label:format(ctx.name, mt._labelArg) end
        return mt._label(ctx)
    end
    if field == "hidden" and mt._hiddenFn then return mt._hiddenFn(ctx, mt.__proto) end
    if field == "enableKey" and mt._en then
        if mt._enPre then return ctx[mt._enPre] .. mt._en end
        if mt._enTbl then return ctx[mt._enTbl][mt._en] end
        if mt._enFn then return mt._en(ctx) end
        return ctx[mt._en]
    end
    if field == "disabledBy" and mt._dis then
        if mt._disTbl then return ctx[mt._disTbl][mt._dis] end
        if mt._disFn then return mt._dis(ctx) end
        return ctx[mt._dis]
    end
    if field == "requiresChoice" and mt._req then
        if mt._reqFn then return mt._reqFn(ctx) end
        if mt._reqKey then return ctx[mt._reqKey] end
        local req = ctx.reqs[mt._reqCacheKey]
        if not req then req = { key = ctx[mt._reqPrefix] .. mt._reqSuf, values = mt._reqValues } ctx.reqs[mt._reqCacheKey] = req end
        return req
    end
    return mt.__proto[field]
end
local CTX_COPY_FIELDS = { "section", "sectionTitle", "label", "hidden", "enableKey", "disabledBy", "requiresChoice" }
local function CtxCopy(rule, copy)
    local mt = getmetatable(rule)
    for k, v in pairs(NS.CopyRule(mt.__proto)) do copy[k] = v end
    if mt._arr then copy.key = rawget(rule, 1) end
    if mt._arr and rawget(rule, 3) ~= nil then copy.default = rawget(rule, 3) end
    for i = 1, #CTX_COPY_FIELDS do copy[CTX_COPY_FIELDS[i]] = CtxIndex(rule, CTX_COPY_FIELDS[i]) end
    if mt._extraField then copy[mt._extraField] = CtxIndex(rule, mt._extraField) end
end
function Build.ContextMeta(proto, ctxField, opts)
    return { __proto = proto, __index = CtxIndex, __copy = CtxCopy, _arr = opts.array == true, _ctxField = ctxField,
        _secKey = opts.section, _titleKey = opts.sectionTitle, _extraField = opts.extraField, _extraCtxKey = opts.extraCtxKey or opts.extraField,
        _label = opts.label or opts.labelFmt or opts.labelPairFmt, _labelFmt = opts.labelFmt, _labelArg = opts.labelArg, _hiddenFn = opts.hidden,
        _en = opts.enableFn or opts.enableSuffix or opts.enableKey, _enFn = opts.enableFn ~= nil, _enPre = opts.enablePrefix, _enTbl = opts.enableTable,
        _dis = opts.disabledFn or opts.disabledKey, _disFn = opts.disabledFn ~= nil, _disTbl = opts.disabledTable,
        _req = (opts.reqFn or opts.requiresChoice or opts.reqSuffix) ~= nil, _reqFn = opts.reqFn, _reqKey = opts.requiresChoice,
        _reqPrefix = opts.reqPrefix, _reqSuf = opts.reqSuffix, _reqCacheKey = opts.reqCacheKey, _reqValues = opts.reqValues }
end
function Build.ContextRule(mt, key, ctx, default)
    if default ~= nil and default ~= mt.__proto.default then return setmetatable({ key, ctx, default }, mt) end
    return setmetatable({ key, ctx }, mt)
end

local ProtoMeta = Build.ProtoMeta

function Build.Derive(proto, key, default, overrides)
    local rule = { key = key }
    if default ~= nil and default ~= proto.default then rule.default = default end
    if overrides then
        for field, value in pairs(overrides) do
            if value ~= proto[field] then rule[field] = value end
        end
    end
    return setmetatable(rule, ProtoMeta(proto))
end

local BOOL_FALSE_MT = { __index = { default = false } }
local BOOL_TRUE_MT = { __index = { default = true } }
local NUMBER_STEP1_MT = { __index = { step = 1 } }
local CHOICE_MTS = {}
local function ChoiceMT(count)
    local mt = CHOICE_MTS[count]
    if not mt then mt = { __index = { min = 1, max = count, step = 1 } } CHOICE_MTS[count] = mt end
    return mt
end
local COLOR_MT = { __index = { maxLength = 6, color = true } }
local FONT_MT = { __index = { default = "", maxLength = 260, font = true } }
local TEXTURE_MT = { __index = { default = "", maxLength = 260, texture = true } }

-- Unwraps compact metatable-backed rules (packed, ContextMeta, NameplateKinds
-- clones) to the prototype carrying validation fields without invoking __index.
function NS.RuleSchema(rule)
    local mt = getmetatable(rule)
    if not mt then return rule end
    if mt._packed then return rawget(rule, 3) end
    if mt.__clone then
        local base = rawget(rule, 2) or rawget(rule, "_b")
        mt = getmetatable(base)
        if mt and mt._packed then return rawget(base, 3) end
        return mt and mt.__proto or base
    end
    return mt.__proto or rule
end

function NS.CopyRule(rule)
    local copy = {}
    local mt = getmetatable(rule)
    local base = mt and mt.__index
    if type(base) == "table" then
        for key, value in pairs(NS.CopyRule(base)) do copy[key] = value end
    elseif mt and mt.__copy then
        mt.__copy(rule, copy)
    end
    for key, value in pairs(rule) do
        if type(key) ~= "number" and (type(key) ~= "string" or key:byte(1) ~= 95) then copy[key] = value end
    end
    return copy
end

function Build.Number(key, label, value, min, max, step)
    if step == nil or step == 1 then return setmetatable({ key=key, label=label, default=value, min=min, max=max }, NUMBER_STEP1_MT) end
    return { key=key, label=label, default=value, min=min, max=max, step=step }
end
function Build.Bool(key, label, value)
    return setmetatable({ key=key, label=label }, value == true and BOOL_TRUE_MT or BOOL_FALSE_MT)
end
function Build.Choice(key, label, value, labels)
    local choices = InternChoices(labels)
    return setmetatable({ key=key, label=label, default=value, choices=choices }, ChoiceMT(#choices))
end
-- A short note a rule's control shows as its tooltip (English source text,
-- translated where it shows: MSUF_Suite_Options/Menu/Controls.lua).
function Build.Tooltip(rule, text) rule.tooltip = text return rule end
function Build.String(key, label, value, maxLength) return { key=key, label=label, default=value, maxLength=maxLength } end
-- Stable registry keys survive profile transfer and a temporarily unloaded
-- target. Each independently movable surface owns its own attachment.
function Build.FrameAnchor(key) local rule = Build.String(key or "frameAnchor", "Attach to", "", 160) rule.hidden = true return rule end
function Build.Color(key, label, value, resolve)
    local rule = setmetatable({ key=key, label=label, default=value }, COLOR_MT)
    if resolve then rule.inheritColor, rule.resolveColor = true, resolve end
    return rule
end
-- An empty override follows the module's current look, including after a preset change.
function Build.QoLTextColor(id, key, label, tone)
    return Build.Color(key, label, "", function() return NS.RGB(NS.QoLCardPalette.Style(NS.Suite.Config(id))[tone or "text"]) end)
end
-- Empty font keys inherit the MSUF font. Chat offers an explicit Blizzard
-- choice; empty texture keys keep the module default.
function Build.Font(key, label) return setmetatable({ key=key, label=label }, FONT_MT) end
function Build.Texture(key, label) return setmetatable({ key=key, label=label }, TEXTURE_MT) end

-- spec fields: title, description, conflicts, core (enabled by the core preset),
-- defaultEnabled, optIn (never enabled by presets), automation (the module acts for
-- the player as a whole, see Build.Automation), page (menu page key), available() -> ok, reason,
-- follows (the id of a module whose settings this one reads: it applies right after that one).
-- cvars: { [name] = true } CVars the runtime may set through its context; the
-- controller hands them back even while the module addon is disabled.
-- look (optional), shared by the controller and the menu:
--   key         choice rule that selects a preset
--   presets     [choice] = visual settings written together with that choice
--   visualKeys  settings whose edit switches the choice to `custom`
--   custom      the Custom choice, if the module has one
--   global      part of the suite-wide Skinning look: true when the choice
--               equals the look index (1 Midnight Blue, 2 Midnight Dark,
--               3 MSUF Forever), or { choice per look index }
--   byName      module choices for named looks that share a base palette
--   extra(values, lookIndex, config) adds settings derived from a global look
function Build.Module(id, spec)
    assert(not catalog[id], "duplicate suite module " .. tostring(id))
    assert(type(spec.addon) == "string", "missing Suite addon for " .. tostring(id))
    spec.id = id
    spec.controls = {}
    spec.rules = {}
    spec.conflicts = spec.conflicts or {}
    catalog[id], order[#order + 1] = spec, id
    Build.Add(id, Build.Bool("enabled", "Enable module", spec.defaultEnabled ~= false))
    return spec
end

-- Adds a rule to a module. section/sectionTitle drive menu grouping; opts may
-- carry enableKey, requires, category, help and any presentation hints.
function Build.Add(id, rule, section, sectionTitle, opts)
    local spec = assert(catalog[id], "unknown suite module " .. tostring(id))
    assert(not spec.rules[rule.key], id .. "." .. rule.key .. " declared twice")
    if rule.section ~= section then rule.section = section end
    if rule.sectionTitle ~= sectionTitle then rule.sectionTitle = sectionTitle end
    if opts then
        for field, value in pairs(opts) do
            if rule[field] ~= value then rule[field] = value end
        end
    end
    spec.controls[#spec.controls + 1] = rule
    spec.rules[rule.key] = rule
    return rule
end

function Build.Section(id, section, sectionTitle, rules, opts)
    for i = 1, #rules do Build.Add(id, rules[i], section, sectionTitle, opts) end
end

-- A direction mask keeps the four edges in a single undoable setting.
-- Left = 1, right = 2, up = 4, down = 8. Old vertical fills tint the lower edge.
function Build.SurfaceGradient(id, section, title, opts)
    Build.Section(id, section, title, {
        Build.Number("surfaceGradient", "Gradient strength (%)", 0, 0, 100),
        Build.Color("surfaceTint", "Gradient color", "549ae4"),
        Build.Number("surfaceDirection", "Gradient direction", 8, 1, 15),
    }, opts)
end

function Build.HeadingStyle(id, section, title, prefix, existing)
    local function Add(rule) Build.Add(id, rule, section, title) end
    if not existing then
        Add(Build.Number(prefix .. "Opacity", "Header opacity (%)", 0, 0, 100))
        Add(Build.Color(prefix .. "Color", "Header color", "070a0f"))
    end
    if existing ~= "tracker" then
        Add(Build.Number(prefix .. "Gradient", "Gradient strength (%)", 0, 0, 100))
        Add(Build.Color(prefix .. "AccentColor", "Accent color", "549ae4"))
    end
    if existing == "tracker" then
        Add(Build.Color(prefix .. "Tint", "Gradient color", "", function()
            return NS.RGB(NS.Suite.Config(id).headerAccentColor)
        end))
    else
        Add(Build.Color(prefix .. "Tint", "Gradient color", "549ae4"))
    end
    Add(Build.Number(prefix .. "Direction", "Gradient direction", 8, 1, 15))
    Add(Build.Choice(prefix .. "Line", "Accent line", 1, { "Default", "Off", "Top", "Bottom" }))
    Add(Build.Number(prefix .. "BorderSize", "Border thickness", 0, 0, 4))
    Add(Build.Color(prefix .. "BorderColor", "Border color", "549ae4"))
end

-- The values of every "Font rendering" choice (Smooth, Sharp / pixel, Slug),
-- shared by the catalog, the runtime text styling (S.FontFlags,
-- S.SetStyledFont) and the menu previews. Slug draws its own crisp edge and
-- never a shadow.
local RENDERING = { SMOOTH = 1, SHARP = 2, SLUG = 3 }
NS.FontRendering = RENDERING

-- Only Smooth and Sharp rendering draw a text shadow; its opacity and
-- distance also follow the shadow switch.
function Build.LinkFontShadow(rules, prefix)
    prefix = prefix or "font"
    local rendering = { key = prefix .. "Rendering", values = { [RENDERING.SMOOTH] = true, [RENDERING.SHARP] = true } }
    rules[prefix .. "Shadow"].requiresChoice = rendering
    for _, suffix in ipairs({ "ShadowOpacity", "ShadowDistance" }) do
        local rule = rules[prefix .. suffix]
        rule.enableKey, rule.requiresChoice = prefix .. "Shadow", rendering
    end
end

-- The "Text" section of the action bars and the cooldown manager: font,
-- outline, rendering and shadow, followed by the module's own `extra` rules.
function Build.TextSection(id, extra)
    local rules = {
        Build.Font("font", "Font"),
        Build.Choice("fontOutline", "Text outline", 1, { "Outline", "Thick outline", "None" }),
        Build.Choice("fontRendering", "Font rendering", RENDERING.SLUG, { "Smooth", "Sharp / pixel", "Slug" }),
        Build.Bool("fontShadow", "Text shadow"),
        Build.Number("fontShadowOpacity", "Shadow opacity (%)", 100, 20, 100, 5),
        Build.Choice("fontShadowDistance", "Shadow distance", 1, { "1", "2" }),
    }
    for i = 1, #extra do rules[#rules + 1] = extra[i] end
    Build.Section(id, "text", "Text", rules)
    Build.LinkFontShadow(catalog[id].rules)
end

-- The text style of an on-screen list or window: outline, rendering and
-- shadow, in the section a module already has for its text. Every surface
-- starts with the text it always drew: outlined and smooth, with a shadow of
-- shadowOpacity percent, or none when that is nil.
function Build.AddTextStyle(addRule, prefix, shadowOpacity, defaultOutline)
    local rules = {}
    local function Add(rule)
        rules[rule.key] = rule
        addRule(rule)
    end
    if defaultOutline ~= false then
        Add(Build.Choice(prefix .. "Outline", "Text outline", defaultOutline or 2, { "None", "Outline", "Thick outline" }))
    end
    Add(Build.Choice(prefix .. "Rendering", "Font rendering", RENDERING.SMOOTH, { "Smooth", "Sharp / pixel", "Slug" }))
    Add(Build.Bool(prefix .. "Shadow", "Text shadow", shadowOpacity ~= nil))
    Add(Build.Number(prefix .. "ShadowOpacity", "Shadow opacity (%)", shadowOpacity or 100, 20, 100, 5))
    Add(Build.Choice(prefix .. "ShadowDistance", "Shadow distance", 1, { "1", "2" }))
    Build.LinkFontShadow(rules, prefix)
end

function Build.TextStyle(id, section, sectionTitle, shadowOpacity)
    Build.AddTextStyle(function(rule) Build.Add(id, rule, section, sectionTitle) end, "font", shadowOpacity)
end

local TEXT_OUTLINES = { "", "OUTLINE", "THICKOUTLINE" }
function NS.PrefixedTextArgs(config, prefix, outline)
    return outline or TEXT_OUTLINES[config[prefix .. "Outline"]] or "", config[prefix .. "Rendering"] or RENDERING.SMOOTH,
        config[prefix .. "Shadow"], config[prefix .. "ShadowOpacity"] or 100, config[prefix .. "ShadowDistance"] or 1
end

-- Automation: settings that make the Suite act on the player's behalf without
-- a confirmation each time. It spends or sells, opens or uses items, accepts,
-- chooses or submits for the player, messages other players, sends inspect
-- requests, starts the combat log, or cancels auras and cinematics.
-- Shared imports switch these off (NS.SanitizeAutomation) and profile
-- variants never hold them (ProfileVariants.lua). A module whose spec says
-- automation = true is automation as a whole: its enable switch is flagged,
-- and variants leave all of its rules alone. Build.Automation flags one
-- switch of a module that also does other things.
function Build.Automation(rule)
    assert(type(rule.default) == "boolean", "automation switch " .. tostring(rule.key) .. " is not a switch")
    rule.automation = true
    return rule
end
-- [module id] = { automation rule keys }, filled by FinalizeCatalog.
local automationRules = {}

-- Profile data: one stored value for a whole collection (a module's encoded
-- lists or its layouts for every specialization) or the stored settings' own
-- bookkeeping (first-run captures, defaults versions). A profile variant would
-- keep all of it as it was when the variant was recorded, so variants never
-- hold these (ProfileVariants.lua). Copies, exports, undo and sync carry them
-- like every other setting.
function Build.ProfileData(rule)
    rule.profileData = true
    return rule
end

local function CollectAutomation(id)
    local spec = catalog[id]
    if spec.automation then spec.rules.enabled.automation = true end
    for _, rule in ipairs(spec.controls) do
        if rule.automation then
            local keys = automationRules[id] or {}
            automationRules[id] = keys
            keys[#keys + 1] = rule.key
        end
    end
end

-- A shared module can have settings the other game does not know. These
-- validation rules are for profile storage only, never live module settings.
local function ClientFields()
    local function Range(lo, hi) return { default = lo, min = lo, max = hi, step = 1 } end
    local flag, color = { default = false }, { default = "", color = true, maxLength = 6 }
    local fields = {
        groupRaidShortcuts = { vantus = flag },
        objectives = {
            bossPace = Range(1, 5), bossTargets = flag, chestSpacing = Range(17, 25),
            forcesBarHeight = Range(2, 16), forcesBarWidth = Range(30, 100), forcesTextSize = Range(9, 20),
            lateColor = color, recipesColor = color, showEndeavors = flag, showForcesBar = flag,
            showForcesText = flag, showMythicPlus = flag, showObservedPull = flag, showRecipes = flag,
            showTravelersLog = flag, timerBarHeight = Range(3, 22), timerBarText = flag, timerThresholds = flag,
        },
        floatingCombatText = { hideBlizzardWorldText = flag },
        announcements = {
            showBiome = flag, biomeOffsetX = Range(-250, 250), biomeOffsetY = Range(-60, 60), biomeSize = Range(8, 20),
            biomeCavernousColor = color, biomeCityColor = color, biomeDesertColor = color, biomeForestColor = color,
            biomeHauntedColor = color, biomeMarshColor = color, biomeMountainousColor = color,
            biomeSnowyColor = color, biomeWastelandColor = color,
        },
        trainerLearnAll = { reserveSilver = Range(0, 100000) },
        nameplates = { nameplateFirstNameOnly = flag },
        dailyComfort = { restedLogout = flag },
        dataTexts = { ammoWarning = Range(0, 5000), suppliesItems = { default = "", maxLength = 400 }, suppliesLearn = flag },
        damageMeter = {},
    }
    for _, prefix in ipairs({ "enemy", "friendly", "friendlyNpc", "neutral" }) do
        fields.nameplates[prefix .. "LevelAppearance"] = Range(1, 2)
        fields.nameplates[prefix .. "NativeBorderEnabled"] = flag
    end
    -- Threat follows the shared meters. The role and event picks also have
    -- "Keep" as their first choice. No other unknown choice may travel.
    for i = 1, NS.DamageMeterMaxWindows or 0 do
        for _, suffix in ipairs({ "Type", "MythicType", "RoleTank", "RoleHealer", "RoleDamager", "CombatType", "WipeType" }) do
            local key = "w" .. i .. suffix
            local threat = #catalog.damageMeter.rules[key].choices + (NS.Client.isForever and 0 or 1)
            fields.damageMeter[key] = Range(threat, threat)
        end
    end
    return fields
end

function NS.FinalizeCatalog()
    internedChoices, protoMeta = nil, nil
    NS.ClientProfileFields = ClientFields()
    for i = 1, #order do
        local id = order[i]
        if NS.ClientProfileFields[id] then
            local rule = Build.ProfileData(Build.String("clientFields", "Settings of the other WoW version", "", 4096))
            rule.hidden, rule.otherClient = true, true
            Build.Add(id, rule)
            local retail = id == "objectives" or id == "groupRaidShortcuts"
            catalog[id].clientFieldsOwner = retail and "retail" or "forever"
        end
        local look = catalog[id].look
        if look and look.extra and not look.global then
            -- Modules without a preset selector still retain whether their
            -- colors follow Class Style through profile export/import.
            Build.Add(id, Build.Bool("classStyle", "Class Style", false), nil, nil, { hidden = true })
            -- Without any look setting the module also remembers whose palette its colors came from (a look index,
            -- 0: not known). The player may have picked another one on its page than the suite-wide look.
            if not (look.key or look.keyFor) then Build.Add(id, Build.Number("palette", "Look", 0, 0, 6), nil, nil, { hidden = true }) end
        end
    end
    -- Materialize per-module default tables lazily on first access rather than
    -- duplicating every catalog rule's default (~8,200 entries) at login.
    NS.Defaults.suite = {
        schema = 1,
        modules = setmetatable({}, {
            __index = function(self, id)
                local spec = catalog[id]
                if not spec then return nil end
                local defaults = {}
                for key, rule in pairs(spec.rules) do defaults[key] = rule.default end
                rawset(self, id, defaults)
                return defaults
            end,
        }),
    }
    for i = 1, #order do CollectAutomation(order[i]) end
    if NS.CompactCatalog then NS.CompactCatalog() end
end

-- Sharing a setup never authorizes spending or automation: every automation
-- switch of a shared profile arrives switched off.
function NS.SanitizeAutomation(profile)
    local modules = type(profile) == "table" and type(profile.suite) == "table" and profile.suite.modules
    if type(modules) ~= "table" then return end
    for id, keys in pairs(automationRules) do
        local config = modules[id]
        if type(config) == "table" then
            for _, key in ipairs(keys) do config[key] = false end
        end
    end
end

-- Resolve the shared look to a module's ordinary catalog settings. This is
-- pure, so factory profiles can be styled before activation.
-- ModernUI2010 uses the flat Clean Modern base unless the module has its own preset.
local lookIndexes = { midnight = 1, midnightDark = 2, foreverGlass = 3, cleanModern = 5, classColor = 6, modernUI2010 = 5 }
local function LookValues(id, lookName, config)
    local lookIndex = lookIndexes[lookName]
    if not lookIndex then return end
    local look = catalog[id].look
    if look and look.skinSource then return { [look.key] = look.skinSource } end
    if not look or not (look.global or look.extra) then return nil end
    local values = {}
    if look.global then
        local choice = look.byName and look.byName[lookName] or (look.global == true and lookIndex or look.global[lookIndex])
        values[look.key] = choice
        local preset = look.presets and look.presets[choice]
        if preset then
            for key, value in pairs(preset) do values[key] = value end
        end
    end
    if look.extra then look.extra(values, lookIndex, config) end
    if not look.global then values.classStyle = lookIndex == lookIndexes.classColor end
    return values
end

Looks.indexes = lookIndexes
Looks.Values = LookValues
-- A look's own extras (look.extras) go with it: where the next preset has none, an unchanged one returns to its default.
function Looks.DropExtras(id, config, values)
    local look, rules = catalog[id].look, catalog[id].rules
    local presets = look and look.extras and look.presets
    local last = presets and presets[config[look.key]]
    if not last or not presets[values[look.key]] or values[look.key] == config[look.key] then return values end
    local result = {}
    for key, value in pairs(values) do result[key] = value end
    for key in pairs(look.extras) do
        if values[key] == nil and last[key] ~= nil and config[key] == last[key] then result[key] = rules[key].default end
    end
    return result
end
function NS.SuiteLooks.ApplyToConfig(id, config, lookName)
    if lookName == "classColor" then Looks.RefreshClassColor() end
    local values = LookValues(id, lookName, config)
    if not values then return false end
    values = Looks.DropExtras(id, config, values)
    local rules = catalog[id].rules
    local changed = false
    for key, value in pairs(values) do
        local rule = rules[key]
        if rule and type(value) == type(rule.default) and config[key] ~= value then
            config[key] = value
            changed = true
        end
    end
    -- Nothing draws with it, so it is no change of the module.
    if rules.palette then config.palette = lookIndexes[lookName] end
    return changed
end

-- The look index behind a module's palette colors: its own pick, else the suite-wide look it last answered.
function Looks.PaletteOf(config, record)
    local own = config.palette
    if own and own > 0 then return own end
    return record and lookIndexes[record]
end

-- The colors that palette gives. A plate type wearing none of them is authored or took a plate look: its preset counts.
function Looks.PaletteColors(id, lookIndex, config)
    local values, look, worn = {}, catalog[id].look, {}
    look.extra(values, lookIndex, config)
    if not look.keyFor then return values end
    for key, value in pairs(values) do
        if config[key] == value then worn[look.keyFor(key)] = true end
    end
    for key in pairs(values) do
        if not worn[look.keyFor(key)] then values[key] = nil end
    end
    return values
end

-- Refresh only modules that still select Class Style. Custom module palettes
-- and DataText per-bar overrides survive login and profile activation.
function Looks.ClassPreset(look, config)
    if not look.global then return end
    local choice = look.global == true and 6 or look.global[6]
    if choice and config[look.key] == choice and look.presets then return look.presets[choice] end
end
function Looks.RefreshConfig(id, config)
    local look = catalog[id].look
    if not look then return end
    if look.global then
        local preset = Looks.ClassPreset(look, config)
        if preset then
            for key, value in pairs(preset) do
                if catalog[id].rules[key] then config[key] = value end
            end
        end
    elseif look.extra and config.classStyle then
        Looks.ApplyToConfig(id, config, "classColor")
    end
end

-- The look each module's appearance last answered, in a profile's suite
-- table (db.moduleLooks = { [module id] = look name }): the global look it
-- adopted, or the one active when the player set its appearance. Enabling a
-- module adopts the global look only while its record differs (Suite.lua),
-- so a module the player styled keeps its look through off and on, and one
-- that was off when the global look changed adopts the new one.
local LOOK_ORDER = { "midnight", "midnightDark", "foreverGlass", "cleanModern", "classColor", "modernUI2010" }
function Looks.Supports(id)
    local look = catalog[id] and catalog[id].look
    return look ~= nil and (look.global or look.extra or look.skinSource) ~= nil
end

-- A keep decision covers the module's actual style, including per-bar
-- colours. Some palettes write different subsets. Ignore unrelated settings
-- (visibility, position, etc.) and never copy an incoming value to a config.
local function Appearance(id, config)
    local fields, rules = {}, catalog[id].rules
    for _, name in ipairs(LOOK_ORDER) do
        for key, value in pairs(LookValues(id, name, config)) do
            local rule = rules[key]
            if rule and type(value) == type(rule.default) then fields[key] = config[key] end
        end
    end
    return fields
end

-- Only an unchanged exception follows the profile through another pick or
-- Undo. A new personal edit needs its own decision, even for the same module.
function Looks.KeptStyles(db, decisions)
    if type(decisions) ~= "table" then return end
    local kept
    for id, choice in pairs(decisions) do
        local config = db.modules[id]
        if config and Looks.Supports(id) and (choice == true or type(choice) == "table") then
            local fields = Appearance(id, config)
            local same = true
            if choice ~= true then
                for key, value in pairs(fields) do
                    if choice[key] ~= value then same = false break end
                end
            end
            if same then
                kept = kept or {}
                kept[id] = fields
            end
        end
    end
    return kept
end

function Looks.Records(db)
    local records = db.moduleLooks
    if type(records) ~= "table" then
        records = {}
        db.moduleLooks = records
    end
    return records
end

-- Empty records would appear as a selectable change in the profile workbench.
function Looks.SetRecord(db, id, lookName)
    if not Looks.Supports(id) then return false end
    local records = db.moduleLooks
    local prior = type(records) == "table" and records[id] or nil
    if prior == lookName then return false end
    if lookName ~= nil then
        Looks.Records(db)[id] = lookName
    else
        records[id] = nil
        if not next(records) then db.moduleLooks = nil end
    end
    return true, prior
end

-- Only known modules the global look styles, with a known look name.
function Looks.CleanRecords(records)
    if type(records) ~= "table" then return nil end
    local clean
    for id, lookName in pairs(records) do
        if type(id) == "string" and Looks.Supports(id) and type(lookName) == "string" and lookIndexes[lookName] then
            clean = clean or {}
            clean[id] = lookName
        end
    end
    return clean
end

-- A setting a saved module lacks holds its default once normalized.
local function Effective(rule, config, key)
    local value = config[key]
    if value == nil then return rule.default end
    return value
end

local function Follows(id, config, lookName)
    if lookName == "classColor" then Looks.RefreshClassColor() end
    local values = LookValues(id, lookName, config)
    if not values then return false end
    local rules = catalog[id].rules
    for key, value in pairs(values) do
        local rule = rules[key]
        if rule and type(value) == type(rule.default) and Effective(rule, config, key) ~= value then return false end
    end
    return true
end

-- A profile from before config.palette still shows a look picked on the module's page, until its colors are edited.
function Looks.RecordPalettes(modules)
    for i = 1, #order do
        local id = order[i]
        local config = modules[id]
        if catalog[id].rules.palette and type(config) == "table" and config.palette == nil then
            for _, lookName in ipairs(LOOK_ORDER) do
                if Follows(id, config, lookName) then config.palette = lookIndexes[lookName] break end
            end
        end
    end
end

-- The record of a module in a profile saved before db.moduleLooks, judged
-- from its settings alone; nothing is restyled. A running module adopted
-- the global look when it was enabled, or the player styled it since: it
-- keeps its look. A module that is off keeps the look its colors follow
-- (it adopts the global look when enabled, as before), has none while its
-- appearance is the catalog's, and otherwise was styled by the player.
function Looks.RecordFor(id, config, globalLook)
    if not Looks.Supports(id) then return nil end
    if not lookIndexes[globalLook] then globalLook = nil end
    if config.enabled == true then return globalLook end
    if globalLook and Follows(id, config, globalLook) then return globalLook end
    for _, lookName in ipairs(LOOK_ORDER) do
        if lookName ~= globalLook and Follows(id, config, lookName) then return lookName end
    end
    local rules = catalog[id].rules
    for _, lookName in ipairs(LOOK_ORDER) do
        for key in pairs(LookValues(id, lookName, config) or {}) do
            local rule = rules[key]
            if rule and Effective(rule, config, key) ~= rule.default then return globalLook end
        end
    end
    return nil
end

-- Factory/setup profiles are staged without touching live frames. Layout,
-- module enable switches and native resource/status colors stay intact.
function Looks.StyleProfile(profile, lookName, explicitPalette)
    local db = type(profile) == "table" and profile.suite
    if not db or type(db.modules) ~= "table" or not lookIndexes[lookName] then return false end
    db.globalLook = lookName
    local records = Looks.Records(db)
    for i = 1, #order do
        local id = order[i]
        local config = db.modules[id]
        if type(config) == "table" then
            -- Authored plates and Antique Map keep their original art until a player chooses a palette.
            if explicitPalette or id ~= "nameplates" and (id ~= "minimap" or config.stylePreset ~= 10) then
                Looks.ApplyToConfig(id, config, lookName)
            end
            if Looks.Supports(id) then records[id] = lookName end
        end
    end
    return true
end
