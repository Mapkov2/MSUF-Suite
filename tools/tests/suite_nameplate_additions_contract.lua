local root = assert(arg[1])
local secret = setmetatable({}, { __tostring = function() error("read secret text") end })
local function Public(value) return value ~= secret end
local function Finite(value) return Public(value) and type(value) == "number" and value == value end
local function Module(path, ...)
    return assert(loadfile(root .. "/" .. path))("suite", ...)
end

local NS = { Client = { isForever = false }, Public = Public, Finite = Finite,
    IsSecret = function(value) return not Public(value) end, Safety = { IsForbidden = function() return false end } }
local private = { NS = NS, Suite = NS, Geometry = {}, ExtensionLayout = {}, Mode = { LOOK_BLIZZARD = 2 } }
local writes, combat, instance = 0, false, "none"
NS.IsCombatLocked = function() return combat end
NS.InCombat = NS.IsCombatLocked
NS.Client.AuraBuildBlocked = function() return false end
NS.Client.RealAurasOnly = function() end
NS.ResolveTexture = function(key) return key end
NS.NameplatePortableText = { Format = function(_, text) return text:sub(1, 4) end }
private.ExtensionLayout.Mutable = function() return not combat end

local function Region()
    local data = { alpha = .65, height = 13, level = 3, shown = false, texture = "native" }
    local function Count() writes = writes + 1 end
    function data:IsProtected() return combat end
    function data:IsShown() return self.shown end
    function data:GetFrameLevel() return self.level end
    function data:SetFrameLevel(level) Count() self.level = level end
    function data:SetPoint() Count() end
    function data:ClearAllPoints() Count() end
    function data:SetSize() Count() end
    function data:SetAllPoints() Count() end
    function data:SetAlpha(value) Count() self.alpha = value end
    function data:GetAlpha() return self.alpha end
    function data:SetAlphaFromBoolean(value) Count() self.alphaArgument = value end
    function data:SetParent(value) Count() self.parent = value end
    function data:SetText(text) Count() self.text = text end
    function data:SetFormattedText(format, ...) Count() self.text = { format, ... } end
    function data:SetWordWrap(on) Count() self.wordWrap = on end
    function data:SetTextColor() Count() end
    function data:SetTextHeight() Count() end
    function data:SetTexture(value) Count() self.texture = value end
    function data:GetTexture() return self.texture end
    function data:GetAtlas() return self.atlas end
    function data:SetAtlas(value) Count() self.atlas = value end
    function data:GetHeight() return self.height end
    function data:SetHeight(value) Count() self.height = value end
    function data:SetDrawEdge() Count() end
    function data:SetBlendMode() Count() end
    function data:SetEnabled(value) Count() self.enabled = value end
    function data:SetCooldown(start, duration) Count() self.timer = { start, duration } end
    function data:Show() Count() self.shown = true end
    function data:Hide() Count() self.shown = false end
    function data:CreateTexture() return Region() end
    function data:CreateFontString() return Region() end
    function data:RegisterEvent(event) Count() self.events = self.events or {} self.events[event] = true end
    function data:UnregisterEvent(event) Count() if self.events then self.events[event] = nil end end
    function data:SetScript(_, callback) Count() self.trigger = callback end
    return data
end

CreateFrame = function(_, _, parent) local frame = Region() frame.parent = parent return frame end
UnitIsUnit = function(_, unit) if unit == "arena2" then return secret end return false end
IsInInstance = function() return instance ~= "none", instance end
UnitPvpClassification = function() return 4 end
Enum = { PvPUnitClassification = { FlagCarrierHorde = 4 } }
GetArenaOpponentSpec = function(slot) return slot == 2 and secret or nil end
local specName
UnitFrameUtil = { GetArenaOpponentSpecDisplayInfo = function(slot) return { specName = slot == 2 and specName or "" } end }
C_Spell = { GetSpellName = function() return "Ember Ward" end, GetSpellTexture = function() return 887 end }

Module("MSUF_Suite/Core/SuiteCatalog.lua", NS)
Module("MSUF_Suite/Core/NameplateExtensions.lua", NS)
Module("MSUF_Suite/Core/Catalog/NameplateKindData.lua", NS)
Module("MSUF_Suite/Core/NameplateKinds.lua", NS)
private.PlateScope = function(frame) return frame.scope or "enemy" end
private.CanAccess = function(frame) return NS.Public(frame) and frame and not NS.Safety.IsForbidden(frame) end
private.CanAccessContext = function(frame)
    if not NS.Public(frame) or not frame or NS.Safety.IsForbidden(frame) then return false end
    local check = frame.CanBeAccessedInContext
    return NS.Public(check) and (not check or check(frame) == true)
end
Module("MSUF_Suite_Nameplates/UnitMarkers.lua", private)
local marks = private.UnitMarkers
local function MarkerPlan(settings)
    local kinds, config, plan = NS.NameplateKinds, {}, {}
    for key, value in pairs(settings) do
        config[kinds.BitsOf[key] and kinds.Key("enemy", key) or key] = value
    end
    kinds.Resolve(config)
    marks.Extend(plan, config)
    return plan.markers
end
for _, forever in ipairs({ false, true }) do
    NS.Client.isForever = forever
    assert(MarkerPlan({}) == nil, "default options retained a marker plan")
    local state = { uf = Region(), plate = Region(), unit = "nameplate1", kind = "enemyNpc", prefix = "enemy" }
    local retired = { nameplateNpcHideList = "19722", nameplateNpcDimList = "19722", nameplateNpcIconList = "Ember Ward",
        nameplateTotemIcons = true, nameplateTotemList = "2484:15", nameplateTotemIconOnly = true }
    retired.enemyNameplateNpcIconList, retired.neutralNameplateNpcDimList = "Ember Ward", "19722"
    retired.friendlyNpcNameplateTotemIcons = true
    assert(not MarkerPlan(retired), "saved NPC lists still activate identity matching")
    assert(not NS.NameplateKinds.BitsOf.nameplateNpcHideList and not NS.NameplateKinds.BitsOf.nameplateTotemIcons)
    local arena = MarkerPlan({ nameplateArenaNumbers = true, nameplateArenaSpecs = true, nameplateObjectives = true })
    state.kind, instance = "enemyPlayer", "arena"
    marks.Context(arena)
    marks.Paint(state, arena)
    assert(state.unitMarker.labels[2].text == "2" and state.unitMarker.labels[2].alphaArgument == secret,
        "arena labels did not paint a restricted comparison through an alpha sink")
    specName = secret
    marks.Context(arena)
    marks.Paint(state, arena)
    local label = state.unitMarker.labels[2]
    assert(type(label.text) == "table" and label.text[1] == "%d %s" and label.text[2] == 2 and label.text[3] == secret
        and label.alphaArgument == secret and label.wordWrap == false,
        "a restricted specialization name did not reach its arena label")
    arena.arenaNumber = false
    marks.Context(arena)
    marks.Paint(state, arena)
    assert(label.text == secret, "a specialization label without the number did not paint the restricted name")
    arena.arenaNumber, specName = true, "Restoration"
    marks.Context(arena)
    marks.Paint(state, arena)
    assert(label.text == "2 Rest" and arena.labels[1] == "1", "a readable specialization did not follow its arena number")
    specName = nil
    instance = "pvp"
    marks.Context(arena)
    state.uf.ClassificationFrame = Region()
    marks.Paint(state, arena)
    assert(state.unitMarker.objective.shown and not state.unitMarker.labels[2].shown, "arena label leaked into the battleground")
    state.uf.ClassificationFrame:Show()
    local before = writes
    combat = true
    marks.Paint(state, arena)
    combat = false
    assert(before == writes, "the marker wrote while its parent was protected")
    marks.Paint(state, arena)
    assert(not state.unitMarker.frame.shown, "native objective icon was duplicated")
    instance = "none"
end

Module("MSUF_Suite/Core/NameplateAuraDisplay.lua", NS)
local emphasis = NS.NameplateAuraEmphasis
local model = NS.NameplateAuraDisplay
local client = model.Client
local scope = model.Scopes[1]
local rule = emphasis.Compile({ [model.Own(scope, "auraLargeSpells" .. client)] = "19",
    [model.Own(scope, "auraGlowSpells" .. client)] = "19",
    [model.Own(scope, "auraPandemicSpells" .. client)] = "20" }, model, scope)
local aura = { width = 12, height = 12, groupCount = 5, anyCount = 0, filter = "HARMFUL",
    groupCandidate = { includeSpellIDs = { [19] = true, [20] = true, [21] = true } } }
local groups = emphasis.Groups(aura, rule)
local count, large, pandemic, normal = 0
for _, group in ipairs(groups) do
    count = count + group.count
    if group.candidate.includeSpellIDs[19] and group.appearance then large = group end
    if group.candidate.includeSpellIDs[20] and group.appearance then pandemic = group end
    if not group.appearance then normal = group end
end
assert(large.appearance.spellGlow and large.appearance.width > 12, "size and glow did not compose for one spell")
assert(pandemic.appearance.spellPandemic and pandemic.appearance.width == 12, "pandemic leaked to another spell")
assert(normal.candidate.excludeSpellIDs[19] and normal.candidate.excludeSpellIDs[20] and normal.count == 5 and count == 7,
    "emphasis duplicated spells or reserved ordinary icon capacity")
aura.groupCount = 1
local capped = emphasis.Groups(aura, { [19] = 2, [20] = 2, [21] = 2 })
local emphasized, ordinary = capped[1], capped[2]
assert(emphasized.count == 1 and emphasized.candidate.includeSpellIDs[19]
    and not emphasized.candidate.includeSpellIDs[20] and ordinary.candidate.excludeSpellIDs[19]
    and ordinary.candidate.includeSpellIDs[20] and not ordinary.candidate.excludeSpellIDs[20],
    "a spell past the emphasis budget was excluded from the ordinary group")

Module("MSUF_Suite_Nameplates/ExtensionLayout.lua", private)
local health = Region()
health.myHealPrediction, health.otherHealPrediction, health.totalAbsorb = Region(), Region(), Region()
local records = {}
private.ExtensionLayout.IncomingHeals(records, health, 0)
assert(health.myHealPrediction.alpha == 0 and health.otherHealPrediction.alpha == 0 and health.totalAbsorb.alpha == .65)
private.ExtensionLayout.IncomingHeals(records, health, 1)
assert(health.myHealPrediction.alpha == .65 and health.otherHealPrediction.alpha == .65 and not next(records),
    "the original prediction alpha was not restored")

local function Bar()
    local bar, texture = Region(), Region()
    function bar:GetStatusBarTexture() return texture end
    function bar:SetStatusBarTexture(file) texture:SetTexture(file) end
    return bar
end
local prd = Region()
prd.PowerBar, prd.HealthBarsContainer = Bar(), Region()
prd.HealthBarsContainer.healthBar = Bar()
PersonalResourceDisplayFrame = prd
Module("MSUF_Suite_Nameplates/PersonalDisplay.lua", private)
local module = { active = true, config = { look = 3 } }
local personal = private.PersonalDisplay
local before = writes
personal.Configure(module)
assert(before == writes, "inactive personal display wrote native state")
module.config.nameplatePersonalStyle = 3
personal.Configure(module)
assert(prd.HealthBarsContainer.height == 10 and prd.PowerBar.height == 5, "compact personal bars were not applied")
personal.Disable()
assert(prd.HealthBarsContainer.height == 13 and prd.PowerBar.height == 13
    and prd.PowerBar:GetStatusBarTexture().texture == "native", "personal bars did not restore their native appearance")

-- The personal display is independent of every plate look. Combat changes wait for regen.
local function CheckPersonal()
    module.config = { friendlyLook = 2, enemyLook = 2, nameplatePersonalStyle = 3 }
    NS.NameplateKinds.Resolve(module.config)
    assert(not NS.NameplateKinds.Skinned.friendly)
    personal.Configure(module)
    assert(prd.HealthBarsContainer.height == 10 and prd.PowerBar.height == 5, "Blizzard friendly look blocked the personal display")
    combat = true
    module.config.nameplatePersonalEnabled = false
    personal.Configure(module)
    assert(prd.PowerBar.height == 5, "protected personal display changed in combat")
    combat = false
    personal.Refresh()
    assert(prd.PowerBar.height == 13, "disabling personal styling did not restore native bars")
    module.config.nameplatePersonalStyle, module.config.nameplatePersonalTexture = 2, "personalTest"
    module.config.nameplatePersonalEnabled = true
    personal.Configure(module)
    assert(prd.PowerBar:GetStatusBarTexture().texture == "personalTest", "personal texture not applied")
    personal.Disable()
end
for _, forever in ipairs({ false, true }) do NS.Client.isForever = forever CheckPersonal() end

-- Buffs and debuffs are two rows, as the Personal tab shows them. Blizzard's flow layout lets a group go on in the
-- line of the group before it unless it forces a new one or the line is full (AnchorUtil.ApplyFlowLayout).
do
    local create, util, container = CreateFrame, AnchorUtil, nil
    AnchorUtil = { FlowDirection = { Right = 1, Up = 1 } }
    CreateFrame = function(kind, ...)
        if kind ~= "AuraContainer" then return create(kind, ...) end
        container = Region()
        container.groups, container.IsForbidden = {}, function() return false end
        function container:SetFlowLayoutAnchorPoint() end
        function container:SetFlowLayoutGrowthDirection() end
        function container:SetFlowLayoutMaximumLineSize(size) self.line = size end
        function container:AddAuraGroup(key, _, options) self.groups[#self.groups + 1] = { key = key, max = options.maxFrameCount } end
        function container:SetAuraGroupLayout(key, layout)
            for _, group in ipairs(self.groups) do if group.key == key then group.layout = layout end end
        end
        for _, name in ipairs({ "SetUnit", "SetMouseClickEnabled", "SetMouseMotionEnabled" }) do container[name] = function() end end
        return container
    end
    module.config = { look = 3, nameplatePersonalAuras = 4, nameplatePersonalAuraCount = 6, nameplatePersonalAuraSize = 20 }
    personal.Configure(module)
    local function Rows(shown)
        local rows, x, y, placed = {}, 0, 0, false
        for _, group in ipairs(container.groups) do
            local layout, count = group.layout, math.min(group.max, shown[group.key])
            if placed and count > 0 then
                x = x + (layout.groupSpacing or 0)
                if layout.forceNewLine or x > container.line then x, y = 0, y + layout.elementHeight + layout.groupLineSpacing end
            end
            for _ = 1, count do
                if x > 0 and x + layout.elementWidth > container.line then x, y = 0, y + layout.elementHeight + layout.lineSpacing end
                rows[#rows + 1], placed = group.key .. y, true
                x = x + layout.elementWidth + layout.elementSpacing
            end
        end
        return table.concat(rows, " ")
    end
    assert(Rows({ buffs = 2, debuffs = 2 }) == "buffs0 buffs0 debuffs23 debuffs23", "personal debuffs went on in the buff row")
    assert(Rows({ buffs = 6, debuffs = 1 }):find("buffs0 debuffs23$"), "a full buff row lost the debuff row above it")
    assert(Rows({ buffs = 0, debuffs = 2 }) == "debuffs0 debuffs0", "personal debuffs left an empty row")
    personal.Disable()
    CreateFrame, AnchorUtil = create, util
end

local options = { Suite = NS, Gates = {}, Get = function() return 2 end, Tr = function(value) return value end }
options.NameplatesPreviewState = { Setting = function() return 2 end }
options.NameplatesWorkspace = { Kind = function() return "enemy" end }
options.NameplatesRegistry = { ScopeOf = function() end }
Module("MSUF_Suite_Options/Pages/Nameplates/NameplateBarTextures.lua", options)
Module("MSUF_Suite_Options/Pages/Nameplates/NameplatesExtensions.lua", options)
local sections, byKey = {}, {}
options.NameplatesExtensions.Append(sections)
for _, section in ipairs(sections) do byKey[section.key] = section end
-- Name shortening now belongs to the Name text part's Format group.
Module("MSUF_Suite_Options/Pages/Nameplates/NameplatesRegistryData.lua", options)
local nameFormat
for _, build in ipairs(options.NameplatesRegistryData) do
    for _, group in ipairs(build(1, 2, 4, 8, 15)) do
        if group[1] == "format" then
            for index = 2, #group do
                local row = group[index]
                if row[1] == "*NameFormat" then nameFormat = row end
            end
        end
    end
end
assert(nameFormat and nameFormat[2][1] == "enemy" and nameFormat[3] == "opt_fonts:fonts_name_shortening",
    "enemy name formatting lost its editor or font search route")
assert(not byKey.plateNpcMarkers, "retired NPC list still has a section")
local scopes = {
    plateHealthDisplay = "friendlyNpc", platePvpMarkers = "enemy",
    auraSpellEmphasis = "enemy",
}
for key, scope in pairs(scopes) do
    local section = assert(byKey[key], key .. " did not reach the nameplate workspace")
    assert(section.catalog == key and type(section.scopes[scope]) == "number",
        key .. " had no scope after workspace arrangement")
    assert(not options.Gates.nameplates({ section = key }, ""), key .. " offered edits with the Blizzard look")
end

assert(options.Gates.nameplates({ section = "platePersonalDisplay" }, "nameplatePersonalStyle"),
    "personal styling still depends on another plate's look")

print("Nameplate additions: runtime ownership, public and secret units, aura emphasis, healing, personal styling and options passed")
