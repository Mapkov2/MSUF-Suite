local _, P = ...
-- Only an existing style owner can be detached. A feature switch (for
-- example Show assisted keybinds) is always checked by the catalog first.
local L, Link, finders = { BaseEnabled = P.RuleEnabled }, {}, {}
P.LinkedText, Link.__index = L, Link

function L.Register(id, find) finders[id] = find end
function L.Find(id, key)
    local find = finders[id]
    if find and key then return find(key) end
end

local function Role(id, gate, fields)
    return setmetatable({ id = id, gate = gate, fields = fields }, Link)
end

-- Map each addressed field to its live source. Keep faces, sizes and colors
-- that the renderer already owns independently out of this map.
local function Index(id)
    local roles = {}
    L.Register(id, function(key) return roles[key] end)
    return function(role)
        roles[role.gate] = role
        for key in pairs(role.fields) do roles[key] = role end
    end
end

local effects = { "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }
local function BarFonts(id, names)
    local add = Index(id)
    for name in names:gmatch("%S+") do
        local face = name .. "Font"
        local fields = { [face] = "font" }
        for _, suffix in ipairs(effects) do fields[face .. suffix] = "font" .. suffix end
        add(Role(id, face .. "Override", fields))
    end
end
BarFonts("actionbars", "keybind macro count cooldown")
BarFonts("cooldownManager", "cd stack keybind barName assistIconKey")

do
    local add = Index("chat")
    for _, source in ipairs(P.Suite.ChatBubbleSources) do
        local name = source.key
        local fields = {
            ["bubbleFont" .. name] = "bubbleFont", ["bubbleSize" .. name] = "bubbleFontSize",
            ["bubbleText" .. name] = "bubbleTextColor",
        }
        for _, suffix in ipairs(effects) do fields["bubble" .. name .. suffix] = "bubble" .. suffix end
        add(Role("chat", "bubbleOwn" .. name, fields))
        -- Preserve the box without making unrelated layout controls detach text.
        fields["bubbleFill" .. name], fields["bubbleEdge" .. name] = "bubbleBackground", "bubbleBorder"
        fields["bubbleOpacity" .. name], fields["bubblePad" .. name] = "bubbleAlpha", "bubblePadding"
        fields["bubbleWidth" .. name] = "bubbleMaxWidth"
    end
end

-- Only the text inspector is available before a data bar owns its look.
-- The renderer uses a single switch for the whole bar, so also snapshot
-- its surface, palette and spacing when first detaching that text.
local barText, bars = {}, {}
local barFields = { StyleOverride = true, LabelColor = true, CustomColors = true }
for key in ("font fontSize textOutline fontRendering fontShadow fontShadowOpacity fontShadowDistance "
        .. "textAlign valueClassColor valueColor warningColor colorMemoryUnit memoryUnitColor"):gmatch("%S+") do
    barText[key] = true
    barFields[key:sub(1, 1):upper() .. key:sub(2)] = true
end
function L.BarText(key) return barText[key] end

L.Register("dataTexts", function(key)
    local bar, suffix = key:match("^bar(%d+)(%a+)$")
    if not barFields[suffix] then return end
    if not bars[bar] then
        local gate = "bar" .. bar .. "StyleOverride"
        if not P.catalog.dataTexts.rules[gate] then return end
        local fields = {}
        for _, shared in ipairs(P.Suite.DataTextStyleKeys) do fields[P.Suite.DataTextBarStyleKey(bar, shared)] = shared end
        bars[bar] = Role("dataTexts", gate, fields)
    end
    return bars[bar]
end)

function Link:Own() return P.Get(self.id, self.gate) == true end

local cdmOutline = { 2, 3, 1 } -- All bars: outline/thick/none. Role: none/outline/thick.
local function Shared(id, source)
    local value = P.Get(id, source)
    if id == "cooldownManager" and source == "fontOutline" then return cdmOutline[value] end
    return value
end

function Link:Get(key)
    local source = self.fields[key]
    if source and not self:Own() then return Shared(self.id, source) end
    return P.Get(self.id, key)
end

function L.Get(id, key)
    local link = L.Find(id, key)
    if link then return link:Get(key) end
    return P.Get(id, key)
end

function Link:Can(key, explain, editWhileOff)
    local id, source = self.id, self.fields[key]
    local spec = P.catalog[id]
    if not spec or not spec.rules[key] or not source and key ~= self.gate then return false end
    if spec.controlAvailable and not spec.controlAvailable(spec.rules[self.gate]) then return false end
    if source and not self:Own() then
        local ok, why, need, off, expected = L.BaseEnabled(id, spec.rules[self.gate], nil, explain, editWhileOff)
        if not ok then return ok, why, need, off, expected end
        key = source
    end
    -- Chat's native shadow has three states. Its page gate is loaded lazily.
    if id == "chat" and not P.Gates.chat then
        local prefix = key:match("^(%a+)Shadow")
        if prefix and P.Get(id, prefix .. "Rendering") == P.Suite.FontRendering.SLUG then
            return false, nil, prefix .. "Rendering", "choice"
        end
    end
    return L.BaseEnabled(id, spec.rules[key], nil, explain, editWhileOff)
end

function L.Enabled(id, rule, resolve, explain, editWhileOff)
    if finders[id] then
        local key = resolve and resolve(rule.key) or rule.key
        local link = L.Find(id, key)
        if link then return link:Can(key, explain, editWhileOff or rule.editWhileOff) end
    end
    return L.BaseEnabled(id, rule, resolve, explain, editWhileOff)
end
P.RuleEnabled = L.Enabled

-- An explicit return to Own restores an earlier style (including profiles
-- imported without edit marks). A direct field edit always starts from the
-- style currently on screen, never a dormant set of unrelated preferences.
local function Saved(link)
    local id = link.id
    if P.Edited(id, link.gate) then return true end
    local config, rules = P.S.Config(id), P.catalog[id].rules
    for key in pairs(link.fields) do
        if config[key] ~= nil and config[key] ~= rules[key].default then return true end
    end
    return false
end

-- Used unchanged for dropdown hover and commit. One compound write also
-- makes Undo return to the exact previous owner.
function Link:Edits(key, value, revive, editWhileOff)
    if value == nil or not self:Can(key, false, editWhileOff) then return end
    if self:Own() or key == self.gate and not value then return { [key] = value }, key end
    local values = { [self.gate] = true }
    if not ((revive or key == self.gate) and Saved(self)) then
        for child, source in pairs(self.fields) do values[child] = Shared(self.id, source) end
    end
    if self.id == "dataTexts" then
        local sibling = P.DataTextColorKeys(key)
        if sibling then values[sibling("customColors")] = true end
    end
    values[key] = value
    return values
end

function Link:Set(key, value, revive, editWhileOff)
    local values, single = self:Edits(key, value, revive, editWhileOff)
    if not values then return false end
    if single then return P.Set(self.id, single, values[single]) end
    return P.SetMany(self.id, values)
end

-- The first color pick may detach a whole style. Cancel must recover even
-- the dormant values and their edit marks, not the colors computed on read.
function Link:Capture(values)
    if self:Own() then return end
    local config, rules = P.S.Config(self.id), P.catalog[self.id].rules
    values[self.gate] = false
    for key in pairs(self.fields) do
        local value = config[key]
        if value == nil then value = rules[key].default end
        values[key] = value
    end
end

-- Shared by the local inspectors and Global Font. Keep the existing widget
-- metadata, formatting, media choices and the color picker's own transaction.
function L.Bind(row, id, rule, resolve, editWhileOff)
    if not finders[id] or rule.color or not L.Find(id, resolve and resolve(rule.key) or rule.key) then return row end
    local function Key() return resolve and resolve(rule.key) or rule.key end
    editWhileOff = editWhileOff or rule.editWhileOff
    local boolean = rule.choices and type(rule.default) == "boolean"
    local function Value(value)
        if rule.font then return value or "" end
        if boolean then return tonumber(value) == 2 end
        if type(rule.default) == "boolean" then return value == true end
        return tonumber(value) or rule.default
    end
    row.get = function()
        local value = L.Get(id, Key())
        if boolean then return value and 2 or 1 end
        return value
    end
    row.set = function(value)
        local key = Key()
        local link = L.Find(id, key)
        if link then return link:Set(key, Value(value), nil, editWhileOff) end
    end
    if row.kind == "dropdown" then
        row.previewValues = function(value)
            local key = Key()
            local link = L.Find(id, key)
            if link then return link:Edits(key, Value(value), nil, editWhileOff) end
        end
    end
    return row
end

-- Plate roles inherit a resolved Core font instead of another Suite catalog
-- field. Both editors use the same per-role adapter and first-edit snapshot.
local Fonts = P.NameplateFonts
if not Fonts then return end
local ID, Text, Kinds = "nameplates", P.Suite.NameplateText, P.Suite.NameplateKinds
local catalogRules = P.catalog[ID].rules
local roleGates = { Name = "NameStyleOverride", Cast = "CastStyleOverride",
    Health = "HealthTextStyleOverride", HealthText = "HealthTextStyleOverride", Names = "NameShorteningOverride" }
function Fonts.UsesSharedFont(scope, part)
    scope = scope or P.NameplatesWorkspace.Kind()
    if part == "Aura" then return false end
    local settings = Fonts.Settings(scope)
    if part == "Names" and settings.look == Kinds.LOOK_BLIZZARD then return false end
    if not Text.UsesSharedFont(settings) then return false end
    local gate = roleGates[part]
    return not gate or not P.Get(ID, scope .. gate)
end
function Fonts.UsesSharedNames(scope) return Fonts.UsesSharedFont(scope, "Names") end

-- A plate inherits its face and effects from the resolved Nameplates style.
-- Sizes and colors already have independent controls. Keep them out of the
-- first-edit snapshot, as well as the other three typography owners.
local links, PlateLink = Fonts.links, {}
PlateLink.__index = PlateLink
local function AddLink(scope, part)
    local role = setmetatable({ id = ID, scope = scope, part = part, fields = {},
        gate = scope .. roleGates[part] }, PlateLink)
    links[role.gate] = role
    local function Field(suffix, field)
        local key = scope .. suffix
        links[key], role.fields[key], role[field] = role, field, key
    end
    if part == "Names" then
        Field("NameFormattingEnabled", "enabled")
        Field("NameFormat", "mode")
        Field("NameMaxChars", "length")
    else
        local prefix = part == "Name" and "Text" or part == "Cast" and "CastText" or "HealthText"
        Field(part .. "Font", "face")
        Field(part == "Cast" and "CastOutline" or prefix .. "Outline", "outline")
        Field(prefix .. "Rendering", "rendering")
        Field(prefix .. "Shadow", "shadow")
        Field(prefix .. "ShadowOpacity", "opacity")
        Field(prefix .. "ShadowDistance", "distance")
    end
end
for _, scope in ipairs(Kinds.List) do
    for _, part in ipairs({ "Name", "HealthText", "Cast", "Names" }) do AddLink(scope, part) end
end
function Fonts.Link(key)
    local link = links[key]
    -- Candies already owns the name, cast and shortening. Only health
    -- follows another role there (the local name, as in older profiles).
    if link and (link.part == "HealthText" or Text.UsesSharedFont(Fonts.Settings(link.scope))) then return link end
end
function PlateLink:Own() return P.Get(ID, self.gate) == true end

local function Parent(link)
    local config = Fonts.Settings(link.scope)
    local shared = Text.Shared(config)
    if shared then return shared end
    return Text.FontStyle(config, Kinds.Side[link.scope])
end
local function Inherited(link, field, source)
    if link.mode then
        if field == "length" then
            local max = source.nameDisplayMax
            return max and max > 0 and max or source.nameShortenMax or 12
        end
        local mode = source.nameDisplayFormat or source.nameFormat
        local limited = mode == "CUT" or mode == "ABBREV_CUT" or not mode and source.nameShorten == true
        if field == "enabled" then return limited end
        return limited and 2 or 1
    end
    if field == "face" then return source.font or "" end
    if field == "shadow" then return source.fontShadow == true or source.shadow == true end
    if field == "opacity" then return math.floor((source.fontShadowAlpha or source.shadowAlpha or 1) * 100 + .5) end
    if field == "distance" then return source.fontShadowX or source.shadowX or 1 end
    local flags = source.fontFlags or source.flags or ""
    if field == "rendering" then
        return flags:find("SLUG", 1, true) and 3 or flags:find("MONOCHROME", 1, true) and 2 or 1
    end
    -- Legacy plate outlines use Outline/Thick/None, the new health
    -- control uses the standard Suite order None/Outline/Thick.
    local health = link.part == "HealthText"
    if flags:find("THICKOUTLINE", 1, true) then return health and 3 or 2 end
    if flags:find("OUTLINE", 1, true) then return health and 2 or 1 end
    return health and 1 or 3
end
function PlateLink:Get(key)
    local field = self.fields[key]
    if not field or self:Own() then
        local value = P.Get(ID, key)
        -- Both menus expose the two live choices for saved aliases 3/4.
        if key == self.mode then return Text.Limited(value) and 2 or 1 end
        return value
    end
    return Inherited(self, field, Parent(self))
end
function PlateLink:Can(key, explain, off)
    if key ~= self.gate and not self.fields[key] or Fonts.Link(key) ~= self then return false end
    local check = P.LinkedText.BaseEnabled
    local ok, why, need, isOff, expected = check(ID, catalogRules[self.gate], nil, explain, off)
    if not ok then return ok, why, need, isOff, expected end
    if self.part == "Cast" then
        local active, reason, gate, toggle = check(ID, catalogRules[self.scope .. "CastTextEnabled"], nil, explain, off)
        if not active then return false, reason, gate, toggle end
    end
    if key == self.length and not Text.Limited(self:Get(self.mode)) then
        return false, explain and P.Tr("Shorten protected names"), self.mode, "choice"
    end
    if key == self.shadow or key == self.opacity or key == self.distance then
        if self:Get(self.rendering) == P.Suite.FontRendering.SLUG then
            return false, explain and P.Tr("Font rendering"), self.rendering, "choice"
        end
        if key ~= self.shadow and not self:Get(self.shadow) then
            return false, explain and P.Tr("Text shadow"), self.shadow, false
        end
    end
    return true
end
function PlateLink:Edits(key, value, revive, off)
    if value == nil or not self:Can(key, false, off) then return end
    if key == self.gate and not value then return { [key] = false } end
    local edits = {}
    if not self:Own() then
        if not ((revive or key == self.gate) and P.Edited(ID, self.gate)) then
            local source = Parent(self)
            for child, field in pairs(self.fields) do edits[child] = Inherited(self, field, source) end
        end
        edits[self.gate] = true
    end
    edits[key] = value
    if key == self.mode then edits[self.enabled] = Text.Limited(value) end
    if key == self.enabled then edits[self.mode] = value and 2 or 1 end
    return edits
end
function PlateLink:Set(key, value, revive, off)
    local values = self:Edits(key, value, revive, off)
    return values and P.SetMany(ID, values, P.Tr(catalogRules[key].label)) or false
end

L.Register(ID, Fonts.Link)
