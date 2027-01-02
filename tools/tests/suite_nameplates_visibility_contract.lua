-- Nameplates: Blizzard visibility options (CVars.lua Flags / Visibility),
-- CVar writes held back for combat, the target / focus border and non-target
-- dimming (Selection.lua), the catalog's greying dependencies, the area
-- header and Quick Setup (Options NameplatesWorkspace.lua) and a section
-- reset under a preset look (Options Menu/Controls.lua P.ResetRules).
local root = assert(arg[1])

------------------------------------------------------------------ catalog
local NS = { Client = { isForever = false, isMainline = true }, Text = function(value) return value end }
NS.Public = function(value) return value ~= "secret" end
NS.Finite = function(value) return type(value) == "number" and value == value end
NS.RGB = function(hex)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
NS.Safety = { IsForbidden = function(frame) return frame.forbidden == true end }
local combat = false
NS.InCombat = function() return combat end
NS.IsCombatLocked = NS.InCombat
local live = {}
C_CVar = { GetCVar = function(key) return live[key] end }
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/GlowEngine.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateText.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateExtensions.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/Nameplates.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateDependencies.lua"))("MSUF_Suite", NS)
local spec = NS.SuiteCatalog.nameplates
local rules = spec.rules

-- Every dependency names a rule; chains end within P.RuleEnabled's four steps.
local gated = 0
for key, rule in pairs(rules) do
    local current, steps = rule, 0
    while current.enableKey do
        assert(rules[current.enableKey], key .. " depends on a missing rule " .. current.enableKey)
        current, steps = rules[current.enableKey], steps + 1
        assert(steps <= 4, key .. " has an enable chain longer than four")
    end
    if rule.requiresChoice then
        local choice = rules[rule.requiresChoice.key]
        assert(choice and choice.choices, key .. " requires a choice that does not exist")
        for value in pairs(rule.requiresChoice.values) do
            assert(choice.choices[value], key .. " requires a value its choice does not offer")
        end
    end
    if rule.enableKey or rule.requiresChoice then gated = gated + 1 end
end
assert(gated >= 60, "inert nameplate controls lost their dependencies (" .. gated .. ")")
for _, key in ipairs({ "plateShowAll", "plateStackEnemy", "plateSimpleFriendlyNpc", "plateOffscreen" }) do
    assert(rules[key].section == "visibility" and rules[key].default == 1, key .. " must keep Blizzard's value by default")
    assert(not spec.look.visualKeys[key], key .. " is a Blizzard option, not part of a look")
end
assert(not rules.personalResource and not spec.cvars.nameplateShowSelf)
for _, key in ipairs({ "selectionBorder", "selectionDim", "selectionDimPercent", "selectionTargetColor" }) do
    assert(rules[key].section == "signals" and spec.look.visualKeys[key], key .. " must belong to the looks")
end
for _, cvar in ipairs({ "nameplateShowAll", "nameplateShowEnemyMinions", "nameplateShowEnemyMinus",
    "nameplateShowFriendlyPlayerMinions", "nameplateShowOffscreen", "nameplateStackingTypes" }) do
    assert(spec.cvars[cvar], cvar .. " is written without being declared (Runtime.lua OwnsCVar)")
end
assert(rules.enemyOtherTankEnabled.enableKey == "enemyTankMode" and rules.enemyOtherTankColor.enableKey == "enemyOtherTankEnabled",
    "the other-tank color must follow tank mode")

local function Config(overrides)
    local config = {}
    for key, rule in pairs(rules) do config[key] = rule.default end
    for key, value in pairs(overrides or {}) do config[key] = value end
    return config
end

------------------------------------------------------------------ CVars
local writes, restored, records = {}, {}, {}
-- Blizzard's value under the last write, or the live one after an edit elsewhere (Runtime.lua CVarBaseline).
local function Baseline(_, key, current)
    local record = records[key]
    return record and record.applied == current and record.before or current
end
local S = { CVarBaseline = Baseline, ForgetCVar = function() end }
function S.RestoreCVar(_, key) restored[key], records[key] = true, nil end
function S.CommitCVar(id, key, value)
    assert(id == "nameplates" and spec.cvars[key] and not combat, "unowned or protected CVar write")
    writes[key], live[key] = value, value
    return true
end
NS.Suite = S
NS.ActionBarTitles = {}
for bar = 1, 12 do NS.ActionBarTitles[bar] = "Action bar " .. bar end
assert(loadfile(root .. "/MSUF_Suite/Core/Bindings.lua"))("MSUF_Suite", NS)
local plateSupport = dofile(root .. "/tools/tests/suite_test_support.lua")
plateSupport.NameplateKinds(root, NS)
local function Views(config) return plateSupport.NameplateViews(NS, config) end
local private = { NS = NS, Suite = S, Roles = {} }
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Modes.lua"))("MSUF_Suite_Nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/CVars.lua"))("MSUF_Suite_Nameplates", private)
local CVars = private.CVars
local module = { context = { CVar = function(_, key, value, adopt)
    local record = records[key]
    records[key] = { before = record and not adopt and record.before or live[key], applied = value }
    writes[key], live[key] = value, value
end } }
local function Apply(overrides)
    for key in pairs(writes) do writes[key] = nil end
    for key in pairs(restored) do restored[key] = nil end
    module.config = plateSupport.NameplateConfig(NS, Config(overrides))
    CVars.Apply(module)
end
-- Blizzard drops the data byte of an empty mask (CvarUtil SetCVarBitfieldMask).
local function Flags(value) return (value:byte(2) or 64) - 64 end
local KEEP_TEXT = { enemyTextMode = 1, enemyRarityIcon = 1, friendlyNamesOnly = 1, friendlyNPCs = 1 }
local function Reset()
    for key in pairs(live) do live[key] = nil end
    live.nameplateStackingTypes = string.char(1, 64 + 2)    -- friendly plates stack
    live.nameplateSimplifiedTypes = string.char(1, 64 + 15) -- every type simplified
    live.nameplateInfoDisplay, live.nameplateCastBarDisplay = string.char(1, 64 + 3), string.char(1, 64)
    live.nameplateThreatDisplay = string.char(1, 64 + 3)
    for _, group in ipairs(NS.NameplateStyle.AuraGroups) do live[group.cvar] = string.char(1, 64 + 7) end
    for key in pairs(records) do records[key] = nil end
end

Reset()
Apply(KEEP_TEXT)
assert(restored.nameplateStackingTypes and restored.nameplateSimplifiedTypes and restored.nameplateShowAll
    and not writes.nameplateStackingTypes and not writes.nameplateShowOffscreen,
    "Keep Blizzard setting changed a visibility CVar")

local merged = { plateStackEnemy = 2 }
for key, value in pairs(KEEP_TEXT) do merged[key] = value end
Apply(merged)
assert(Flags(writes.nameplateStackingTypes) == 3, "stack enemy plates lost the kept friendly flag")
merged.plateStackEnemy, merged.plateStackFriendly = 1, 3
Apply(merged)
assert(Flags(writes.nameplateStackingTypes) == 0, "overlap friendly plates kept their flag")
merged.plateStackFriendly = 1
Apply(merged)
assert(restored.nameplateStackingTypes and not writes.nameplateStackingTypes,
    "all stacking choices on Keep must give Blizzard's value back")

-- Forced enemy names need full minion and minor plates; friendly types keep
-- theirs. A simplified plate hides every name but the target's, so Name only
-- beats an explicit simplification of its own category (others keep theirs).
Reset()
Apply({ enemyTextMode = 4, friendlyNamesOnly = 1, friendlyNPCs = 1 })
assert(Flags(writes.nameplateSimplifiedTypes) == 12, "forced names kept simplified enemy minion or minor plates")
Apply({ enemyTextMode = 4, friendlyNamesOnly = 1, friendlyNPCs = 1, plateSimpleMinion = 2, plateSimpleFriendlyNpc = 3 })
assert(Flags(writes.nameplateSimplifiedTypes) == 4,
    "an explicit simplification hid the forced names, or another category lost its own choice")

-- Full native plates keep the name visible when it is the only remaining
-- element. A neutral or friendly NPC may use either native friendly template.
local function CheckNameDisplay(overrides, expected)
    Reset()
    local options = Config(KEEP_TEXT)
    for key, value in pairs(overrides) do options[key] = value end
    live.nameplateSimplifiedTypes = string.char(2, 64 + 31, 65)
    Apply(options)
    if expected == nil then
        assert(restored.nameplateForceShowUnitName and restored.nameplateSimplifiedTypes
            and not writes.nameplateForceShowUnitName and not writes.nameplateSimplifiedTypes,
            "an inactive Name only setting retained a native display override")
    else
        assert(writes.nameplateForceShowUnitName == "1", "Name only left the native name conditional")
        assert(writes.nameplateSimplifiedTypes == string.char(2, 64 + 16 + expected, 65),
            "Name only changed the wrong simplification flags or lost unknown bits")
        Apply(KEEP_TEXT)
        assert(restored.nameplateForceShowUnitName and restored.nameplateSimplifiedTypes,
            "leaving Name only kept the visibility override")
    end
end
CheckNameDisplay({ friendlyNamesOnly = 2 }, 11)
CheckNameDisplay({ friendlyNamesOnly = 3 }, 11)
CheckNameDisplay({ enemyPlateNameOnly = true }, 12)
CheckNameDisplay({ friendlyNPCs = 5 }, 0)
CheckNameDisplay({ neutralPlateNameOnly = true, neutralNameOnlyMode = 2 }, 0)
CheckNameDisplay({ neutralPlateNameOnly = true, neutralNameOnlyMode = 3 }, 0)
-- The reported bug: Friendly NPCs on Name only with Friendly NPC plates on Simplified showed a name
-- only on the target. Name only keeps every template its NPCs can use at full size.
CheckNameDisplay({ friendlyNPCs = 5, plateSimpleFriendlyNpc = 2, plateSimpleMinus = 2, plateSimpleMinion = 2 }, 0)
CheckNameDisplay({ neutralPlateNameOnly = true, plateSimpleFriendlyPlayer = 2, plateSimpleMinus = 2 }, 0)
CheckNameDisplay({ friendlyNamesOnly = 2, friendlySkinEnabled = false })
CheckNameDisplay({ friendlyNPCs = 5, friendlyNpcSkinEnabled = false })
CheckNameDisplay({ neutralPlateNameOnly = true, neutralSkinEnabled = false })
CheckNameDisplay({ enemyPlateNameOnly = true, enemySkinEnabled = false })
CheckNameDisplay({ enemyTextMode = 4, enemySkinEnabled = false, neutralSkinEnabled = false })
CheckNameDisplay({ friendlyNamesOnly = 4, friendlyNPCs = 4 })
assert(writes.nameplateShowEnemies == "1", "turning enemies back on lost the shared native lane")
live.nameplateShowEnemies = "0"
Apply({ friendlyNamesOnly = 4, friendlyNPCs = 4 })
assert(not writes.nameplateShowEnemies and live.nameplateShowEnemies == "0", "refresh undid the player's visibility toggle")

-- On reload the stored CVar may already contain the former profile's full
-- plate mask. Keep takes untouched categories from native recovery.
Reset()
live.nameplateSimplifiedTypes = string.char(2)
S.CVarBaseline = function(_, key, current)
    if key == "nameplateSimplifiedTypes" then return string.char(2, 79) end
    return current
end
Apply({ enemyTextMode = 1, friendlyNamesOnly = 2, friendlyNPCs = 1 })
assert(Flags(writes.nameplateSimplifiedTypes) == 11, "reload discarded native simplification for unrelated types")
S.CVarBaseline = Baseline

Reset()
Apply({ plateShowAll = 2, plateOffscreen = 3, plateEnemyMinus = 2, enemyTextMode = 1, enemyRarityIcon = 1 })
assert(writes.nameplateShowAll == "1" and writes.nameplateShowOffscreen == "0" and writes.nameplateShowEnemyMinus == "1",
    "visibility toggles did not write Blizzard's on/off values")

-- Combat: nothing is written until it ends (Skin.lua OnCombatEnded).
Reset()
combat = true
Apply({ plateShowAll = 2 })
assert(next(writes) == nil and next(restored) == nil and module.cvarsPending, "a CVar was written in combat")
combat = false
CVars.Apply(module)
assert(writes.nameplateShowAll == "1" and not module.cvarsPending, "the held-back CVars were not applied after combat")

if arg[2] == "cvars" then
    print("Suite nameplates: visibility CVars, Name only modes, bitfield recovery and combat deferral passed")
    return
end

------------------------------------------------------------------ Selection
local hooks = {}
NAMEPLATE_BORDER_TARGET_COLOR = { r = 1, g = 1, b = 1 }
NAMEPLATE_BORDER_FOCUS_TARGET_COLOR = { r = 1, g = 0.5, b = 0 }
local function Texture()
    local t = { alpha = 1, writes = 0 }
    function t:CanBeAccessedInContext() return true end
    function t:SetAlpha(alpha) self.alpha, self.writes = alpha, self.writes + 1 end
    function t:GetAlpha() return self.alpha end
    function t:SetShown(shown) self.shown = shown end
    function t:Show() self.shown = true end
    function t:Hide() self.shown = false end
    function t:SetWidth(width) self.width = width end
    function t:SetHeight(height) self.height = height end
    function t:SetTexture(texture) self.texture = texture end
    function t:SetAtlas(atlas) self.atlas = atlas end
    function t:ClearAllPoints() self.points = {} end
    function t:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function t:SetDrawLayer(layer, sublayer) self.layer, self.sublayer = layer, sublayer end
    function t:SetSize(width, height) self.width, self.height = width, height end
    function t:SetTexCoord() end
    function t:SetVertexColor(r, g, b) self.color, self.writes = { r, g, b }, self.writes + 1 end
    t.SetColorTexture = t.SetVertexColor
    function t:SetVertexOffset(index, x, y)
        self.vertices = self.vertices or {}
        self.vertices[index] = { x, y }
    end
    return t
end
NamePlateHealthBarMixin = {}
function NamePlateHealthBarMixin.UpdateSelectionBorder(self)
    local color = self.isTarget == true and NAMEPLATE_BORDER_TARGET_COLOR or NAMEPLATE_BORDER_FOCUS_TARGET_COLOR
    self.selectedBorder:SetVertexColor(color.r, color.g, color.b)
end
local originalUpdateSelectionBorder = NamePlateHealthBarMixin.UpdateSelectionBorder
hooksecurefunc = function(owner, method, callback)
    assert(method == "UpdateSelectionBorder", "the selection module hooked " .. method)
    hooks[#hooks + 1] = owner
    local original = owner[method]
    owner[method] = function(...) original(...) callback(...) end
end
local function Health()
    local bar = { selectedBorder = Texture(), deselectedOverlay = Texture(), isTarget = false, isFocus = false,
        UpdateSelectionBorder = NamePlateHealthBarMixin.UpdateSelectionBorder, created = {} }
    function bar:CreateTexture()
        local texture = Texture()
        self.created[#self.created + 1] = texture
        return texture
    end
    return bar
end
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Selection.lua"))("MSUF_Suite_Nameplates", private)
private.Textures = { HasHealthBackground = function() return false end }
local Selection = private.Selection
local health = Health()

Selection.Configure(Views(Config()))
assert(not Selection.inUse and #hooks == 0, "Blizzard's look installed a selection hook or a plate pass")

Selection.Configure(Views(Config({ selectionBorder = 2, selectionTargetColor = "00ff00", selectionFocusColor = "0000ff" })))
assert(Selection.inUse, "custom border colors must enable the plate pass")
Selection.Apply(health, true, nil, "enemy")
assert(#hooks == 2 and health.selectedBorder.color[2] == 1, "custom target color or hooks missing")
local before = health.selectedBorder.writes
Selection.Apply(health, true, nil, "enemy")
assert(health.selectedBorder.writes == before, "an unchanged plate pass rewrote the border")
health.isFocus = true
health:UpdateSelectionBorder()
assert(health.selectedBorder.color[3] == 1 and health.selectedBorder.color[1] == 0,
    "the focus color was lost after Blizzard's own update")
health.isTarget, health.isFocus = "secret", true
health:UpdateSelectionBorder()
assert(health.selectedBorder.color[3] == 1, "a secret target with a known focus must keep the focus color")
local fresh = Health()
fresh.UpdateSelectionBorder = NamePlateHealthBarMixin.UpdateSelectionBorder
Selection.Apply(fresh, true, nil, "enemy")
assert(#hooks == 2, "a health bar made after the mixin hook was hooked twice")

Selection.Configure(Views(Config({ selectionBorder = 3, selectionDim = 2, selectionDimPercent = 30 })))
Selection.Apply(health, true, nil, "enemy")
assert(health.selectedBorder.alpha == 0 and math.abs(health.deselectedOverlay.alpha - 0.3) < 1e-9,
    "hidden border or dim strength not applied")
Selection.Configure(Views(Config({ selectionDim = 3 })))
Selection.Apply(health, true, nil, "enemy")
assert(health.deselectedOverlay.alpha == 0 and health.selectedBorder.alpha == 1, "dim off or border restore failed")
Selection.Apply(health, false, nil, "enemy")
assert(health.deselectedOverlay.alpha == 1, "an unskinned side kept the custom dimming")
-- Blizzard's look: styled plates get one restore pass, then the module idles.
Selection.Configure(Views(Config({ selectionDim = 2, look = 2 })))
assert(Selection.inUse, "styled plates under Blizzard's look lost their restore pass")
Selection.Apply(fresh, true, nil, "enemy")
assert(not Selection.inUse, "Blizzard's look must switch the selection styling off")
Selection.Configure(Views(Config({ selectionDim = 2 })))
Selection.Apply(health, true, nil, "enemy")
Selection.Configure(Views(Config()))
assert(Selection.inUse, "a styled plate must still get its restore pass")
Selection.Apply(health, true, nil, "enemy")
assert(health.deselectedOverlay.alpha == 1 and not Selection.inUse, "Keep did not restore Blizzard's dimming")

-- A non-target overlay spans the whole health bar. It must not fill a layer faded to zero.
do
    local bar = Health()
    bar.deselectedOverlay.alpha = .65
    local config = Config({ selectionDim = 2, selectionDimPercent = 40, enemyFadeHealth = 50, enemyFadeHealthBackground = 25 })
    Selection.Configure(Views(config))
    Selection.Apply(bar, true, nil, "enemy")
    assert(bar.deselectedOverlay.alpha == .1, "the native dim texture covered a faded health background")
    config.enemyFadeHealth = 0
    Selection.Configure(Views(config))
    Selection.Apply(bar, true, nil, "enemy")
    assert(bar.deselectedOverlay.alpha == 0, "the native dim texture filled transparent health")
    Selection.Restore(bar)
    assert(bar.deselectedOverlay.alpha == .65, "a pooled plate lost its original dim strength")
end

------------------------------------------------------------------ Borderless health bars
do
    local config = Config({ look = 2, hideHealthBarBorders = true })
    local retail = Health()
    retail.bgTexture = Texture()
    retail.bgTexture.alpha, retail.selectedBorder.alpha, retail.deselectedOverlay.alpha = 0.68, 0.72, 0.55
    Selection.Configure(Views(config))
    assert(Selection.inUse, "borderless mode must work on the Blizzard look")
    Selection.Apply(retail, false, nil, "friendly")
    assert(retail.bgTexture.alpha == 0 and retail.selectedBorder.alpha == 0,
        "Retail native borders remained on an unskinned plate")
    assert(retail.deselectedOverlay.alpha == 0.55 and retail.deselectedOverlay.writes == 0,
        "borderless mode took over the independent native dimming")
    local writes = retail.bgTexture.writes + retail.selectedBorder.writes
    Selection.Apply(retail, false, nil, "friendly")
    assert(retail.bgTexture.writes + retail.selectedBorder.writes == writes, "warm plate pass rewrote hidden borders")
    config.hideHealthBarBorders = false
    Selection.Configure(Views(config))
    Selection.Apply(retail, false, nil, "friendly")
    assert(retail.bgTexture.alpha == 0.68 and retail.selectedBorder.alpha == 0.72,
        "turning borders back on did not restore their original opacity")

    config = Config({ enemyBorderStyle = 2, enemyOuterFrame = true, enemyShadowEnabled = true,
        enemyGlowEnabled = true, enemyThresholdEnabled = true, enemyTargetStyle = 14 })
    local style = NS.NameplateStyle
    local framed = style.Decor.Plan(config, "enemy")
    assert(framed.border and framed.outer and framed.shadow and framed.glow ~= 1)
    config.hideHealthBarBorders = true
    local plain = style.Decor.Plan(config, "enemy")
    assert(not plain.border and not plain.outer and not plain.shadow and plain.glow == 1 and plain.threshold,
        "borderless mode left Suite frames visible or removed the health threshold")
    local target = style.TargetConfig(config)
    assert(target.hideBorder and target.bossTargetStyle == "BORDER_ARROW", "the target arrow must retain its shape")
end

-- Target changes can happen without any mouse movement or other selection feature.
do
    local bar = Health()
    -- A plate which existed before the first selection hook.
    bar.UpdateSelectionBorder = originalUpdateSelectionBorder
    local unit = { HealthBarsContainer = { healthBar = bar } }
    private.Mouseover = { IsHovered = function() return true end }
    local outline = NS.NameplateStyle.CreateBorder(bar)
    Selection.Configure(Views(Config({ highlightMouseover = true, mouseoverBorderHideTarget = true })))
    Selection.Apply(bar, true, unit, "enemy", outline, 0, "000000")
    assert(outline.borderShown)
    bar.isTarget = true
    bar:UpdateSelectionBorder()
    assert(not outline.borderShown, "a stationary pointer kept the mouseover border when the plate became the target")
    bar.isTarget = false
    bar:UpdateSelectionBorder()
    assert(outline.borderShown, "clearing the target did not reveal the mouseover border")
    for _, options in ipairs({ { enemyOutlineMode = 4 }, { hideHealthBarBorders = true } }) do
        options.highlightMouseover, options.mouseoverBorderSize, options.highlightTarget = true, 5, true
        Selection.Configure(Views(Config(options)))
        Selection.Apply(bar, true, unit, "enemy", outline, 0, "000000")
        assert(outline.borderShown and outline.borderSize == 5, "a disabled base outline blocked the independent hover border")
        Selection.HighlightMouseover(unit, false)
        assert(not outline.borderShown, "leaving the plate restored its disabled base outline")
        bar.isTarget = true
        bar:UpdateSelectionBorder()
        assert(not outline.borderShown and bar.selectedBorder.alpha == 0, "a mouseover-only outline enabled target borders")
        bar.isTarget = false
    end
end
-- The target switch suppresses the native border even with the mouse over the target. Focus remains independent.
do
    local bar = Health()
    local unit = { HealthBarsContainer = { healthBar = bar } }
    private.Mouseover = { IsHovered = function() return true end }
    local outline = NS.NameplateStyle.CreateBorder(bar)
    local c = Config({ enemyOutlineMode = 3, highlightTarget = false, hideTargetBorder = true,
        highlightMouseover = true, highlightMouseoverColor = "00ff00", mouseoverBorderSize = 5 })
    bar.isTarget = true
    Selection.Configure(Views(c))
    Selection.Apply(bar, true, unit, "enemy", outline, 0, "000000")
    assert(bar.selectedBorder.alpha == 0 and outline.borderColor == "00ff00", "native target border returned while hovering")
    assert(outline.borderSize == 5, "mouseover ignored its own border thickness")
    c.mouseoverBorderHideTarget = true
    Selection.Configure(Views(c))
    Selection.Apply(bar, true, unit, "enemy", outline, 0, "000000")
    assert(not outline.borderShown, "mouseover border still shown on an excluded target")
    c.mouseoverBorderHideTarget, c.mouseoverBorderSize, c.highlightBorderSize = false, 0, 3
    Selection.Configure(Views(c))
    Selection.Apply(bar, true, unit, "enemy", outline, 0, "000000")
    assert(outline.borderSize == 3, "zero should inherit the shared width")
    Selection.HighlightMouseover(unit, false)
    assert(bar.selectedBorder.alpha == 0 and not outline.borderShown, "target border returned after leaving the plate")
    c.highlightMouseover = false
    Selection.Configure(Views(c))
    Selection.Apply(bar, true, unit, "enemy", outline, 0, "000000")
    bar.isTarget, bar.isFocus = false, true
    bar:UpdateSelectionBorder()
    assert(bar.selectedBorder.alpha == 1, "disabling target selection also hid focus")
    bar.isTarget, bar.isFocus = true, false
    bar:UpdateSelectionBorder()
    assert(bar.selectedBorder.alpha == 0, "reselecting the plate restored its target border")
    Selection.Restore(bar)
    assert(bar.selectedBorder.alpha == 1, "recycled plate kept a hidden target border")
end

------------------------------------------------------------------ Frame outline and highlight priority on recycled nameplates
do
    local bar = Health()
    bar.bgTexture = Texture()
    bar.bgTexture.alpha = 0.68
    local status = 2
    UnitAffectingCombat = function() return false end
    UnitThreatSituation = function(player, unit)
        assert(player == "player" and unit == "nameplate1")
        return status
    end
    local unit = { unit = "nameplate1", HealthBarsContainer = { healthBar = bar } }
    private.Mouseover = { IsHovered = function() return true end }
    local c = Config({ enemyOutlineMode = 3, highlightTarget = true, highlightFocus = true, highlightAggro = true,
        highlightMouseover = true, highlightMouseoverColor = "00ff00" })
    local outline = NS.NameplateStyle.CreateBorder(bar)
    Selection.Configure(Views(c))
    Selection.Apply(bar, true, unit, "enemy", outline, 0, "000000")
    local edge = assert(bar.created[1])
    assert(#bar.created == 4 and edge.shown and edge.color[2] == 0x52 / 255 and bar.bgTexture.alpha == 0,
        "Aggro must win over mouseover when both highlights are active")
    bar.isFocus = true
    bar:UpdateSelectionBorder()
    assert(edge.color[3] == 1 and bar.selectedBorder.alpha == 0)
    bar.isTarget = true
    bar:UpdateSelectionBorder()
    assert(edge.color[2] == 1 and #bar.created == 4, "target must win over focus using the same four edges")
    c.enemyOutlineMode, c.enemyGlowEnabled, c.enemyGlowMode, c.highlightMouseover = 4, true, 1, false
    Selection.Configure(Views(c))
    Selection.Apply(bar, true, unit, "enemy", outline, 0, "000000")
    bar:UpdateSelectionBorder()
    assert(not edge.shown and bar.selectedBorder.alpha == 0 and not Selection.aggroEnabled,
        "Frame Outline Off left the target or highlight border active")
    local glow = NS.NameplateStyle.Decor.Plan(c, "enemy")
    assert(glow.glow == 2 and glow.borderSize == 0 and bar.bgTexture.alpha == 0, "target lost its glow or kept the normal rim")
    bar.isTarget, bar.isFocus = false, false
    bar:UpdateSelectionBorder()
    Selection.HighlightMouseover(unit, false)
    Selection.HighlightMouseover(unit, true)
    assert(not edge.shown and bar.selectedBorder.alpha == 0 and bar.bgTexture.alpha == 0,
        "mouseover brought back the disabled rim on a glowing plate")
    bar.isTarget, bar.isFocus = true, true
    c.enemyOutlineMode, c.highlightMouseover = 3, true
    Selection.Configure(Views(c))
    Selection.Apply(bar, true, unit, "enemy", outline, 0, "000000")
    assert(edge.shown and bar.selectedBorder.alpha == 0, "re-enabling the outline did not restore the selected highlight")
    local writes = edge.writes
    bar:UpdateSelectionBorder()
    assert(edge.writes == writes, "stable priority state repainted a texture")
    bar.isTarget, bar.isFocus, status = false, false, "secret"
    bar:UpdateSelectionBorder()
    Selection.ThreatChanged(bar, unit.unit)
    assert(edge.color[1] == 0 and edge.color[2] == 1 and bar.selectedBorder.alpha == 1,
        "a protected aggro state displaced mouseover or left the native selection hidden")
    Selection.HighlightMouseover(unit, false)
    assert(not edge.shown)
    bar.bgTexture.alpha = 1
    Selection.RepaintBackground(bar)
    assert(bar.bgTexture.alpha == 0, "restoring the native background exposed the normal border")
    Selection.Restore(bar)
    assert(not edge.shown and bar.bgTexture.alpha == 0.68)
    Selection.Apply(bar, true, unit, "friendly", outline, 1, "000000")
    assert(edge.shown and #bar.created == 4 and bar.bgTexture.alpha == 0.68, "a pooled frame kept its hostile state")
    Selection.HighlightMouseover(unit, false)
    assert(edge.shown and edge.color[2] == 0 and outline.borderSize == 1, "losing a highlight must reveal the regular outline")
    Selection.RestoreAll()
    c.highlightPriority, c.highlightOrder = true, "4312"
    local style = NS.NameplateStyle
    local plan = style.CompileHighlights(c)
    assert(style.HighlightColor(plan, true, true, true, true) == "00ff00", "custom priority did not promote mouseover")
    assert(table.concat(style.HighlightOrder("4499"), ",") == "mouseover,target,focus,aggro")
    c.highlightTarget, c.highlightFocus, c.highlightAggro = false, false, false
    Selection.Configure(Views(c))
    local color, hidesNative = style.HighlightColor(style.CompileHighlights(c), true, false, false, true)
    assert(color == "00ff00" and not hidesNative and not Selection.aggroEnabled,
        "mouseover alone suppressed native selection or added threat processing")
end

do
    local bar = Health()
    bar.bgTexture = Texture()
    bar.isTarget = true
    local config = Config({ look = 2, barsOverride = true, enemyOutlineMode = 4 })
    Selection.Configure(Views(config))
    Selection.Apply(bar, false, nil, "enemy")
    assert(bar.selectedBorder.alpha == 0 and bar.bgTexture.alpha == 0, "Off left a border in the Blizzard look")
    Selection.Restore(bar)
    assert(Selection.inUse, "releasing the last plate stopped applying Off to later plates")
    Selection.Apply(bar, false, nil, "enemy")
    config.enemyOutlineMode = 2
    Selection.Configure(Views(config))
    Selection.Apply(bar, false, nil, "enemy")
    assert(bar.selectedBorder.alpha == 1 and bar.bgTexture.alpha == 1, "Blizzard did not restore the native borders")
end

do
    local bar = Health()
    bar.bgTexture = Texture()
    bar.bgTexture.alpha = 0.65
    local locked = false
    local completeRestore, previousCreateFrame, previousCombat = nil, CreateFrame, NS.IsCombatLocked
    NS.IsCombatLocked = function() return locked end
    CreateFrame = function()
        return { RegisterEvent = function() end, UnregisterEvent = function() end,
            SetScript = function(frame, _, fn) completeRestore = function() fn(frame) end end }
    end
    function bar.bgTexture:CanBeAccessedInContext() return not locked end
    Selection.Configure(Views(Config({ enemyOutlineMode = 4 })))
    Selection.Apply(bar, true, nil, "enemy")
    assert(bar.bgTexture.alpha == 0)
    locked = true
    Selection.Restore(bar)
    assert(bar.bgTexture.alpha == 0)
    locked = false
    assert(completeRestore)()
    assert(bar.bgTexture.alpha == 0.65, "a denied restore lost the original backdrop opacity")
    CreateFrame = previousCreateFrame
    NS.IsCombatLocked = previousCombat
end

------------------------------------------------------------------ Forever chrome and level preview
do
    NS.Client.isForever = true
    local foreverCatalog = setmetatable({}, { __index = NS })
    assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", foreverCatalog)
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/Nameplates.lua"))("MSUF_Suite", foreverCatalog)
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateDependencies.lua"))("MSUF_Suite", foreverCatalog)
    local forever = foreverCatalog.SuiteCatalog.nameplates.rules
    assert(rules.hideHealthBarBorders.default == false and forever.hideHealthBarBorders.default == false
        and spec.look.presets[1].hideHealthBarBorders == false and spec.look.presets[4].hideHealthBarBorders == false,
        "the common border preference must be opt-in and reset with either skin preset")
    assert(forever.enemyNativeBorderEnabled.default and forever.friendlyNativeBorderEnabled.default,
        "Forever's native bar border must keep its old default")
    assert(not rules.enemyNativeBorderEnabled and not rules.friendlyNativeBorderEnabled,
        "Forever's native bar border controls leaked into Retail")
    assert(forever.enemyLevelSize.requiresChoice.values[1] and not forever.enemyLevelSize.requiresChoice.values[2],
        "Blizzard badge must not expose an inert size control")

    NamePlateConstants = { TARGET_BORDER_COLOR = { r = 1, g = 0.8, b = 0 },
        FOCUS_TARGET_BORDER_COLOR = { r = 0.4, g = 0.7, b = 1 } }
    local enemy, friendly = Health(), Health()
    enemy.bgTexture, friendly.bgTexture = Texture(), Texture()
    enemy.bgTexture.alpha = 0.67
    local badge = { selectedBorder = Texture(), isTarget = true }
    function badge:UpdateSelectionBorder()
        local color = self.isTarget and NamePlateConstants.TARGET_BORDER_COLOR or NamePlateConstants.FOCUS_TARGET_BORDER_COLOR
        self.selectedBorder:SetVertexColor(color.r, color.g, color.b)
    end
    local uf = { PlayerLevelDiffFrame = badge }
    local config = Config({ enemyNativeBorderEnabled = false, selectionBorder = 3 })
    Selection.Configure(Views(config))
    Selection.Apply(enemy, true, uf, "enemy")
    Selection.Apply(friendly, true, {}, "friendly")
    assert(enemy.bgTexture.alpha == 0 and friendly.bgTexture.alpha == 1, "native border was not scoped per side")
    Selection.Apply(enemy, true, uf, "friendly")
    assert(enemy.bgTexture.alpha == 0.67, "a plate that became friendly kept its enemy native border preference")
    Selection.Apply(enemy, true, uf, "enemy")
    assert(enemy.bgTexture.alpha == 0, "a plate that became hostile kept its friendly native border preference")
    assert(enemy.selectedBorder.alpha == 0 and badge.selectedBorder.alpha == 0,
        "Hide left a native target border on Forever's level badge")
    badge:UpdateSelectionBorder()
    assert(badge.selectedBorder.alpha == 0, "native target update restored the hidden badge border")
    config.selectionBorder, config.selectionFocusColor = 2, "00ff00"
    Selection.Configure(Views(config))
    Selection.Apply(enemy, true, uf, "enemy")
    badge.isTarget, badge.isFocus = false, true
    badge:UpdateSelectionBorder()
    assert(badge.selectedBorder.alpha == 1 and badge.selectedBorder.color[2] == 1,
        "custom focus color did not survive a native badge refresh")
    config.selectionBorder, config.enemyNativeBorderEnabled = 1, true
    Selection.Configure(Views(config))
    Selection.Apply(enemy, true, uf, "enemy")
    assert(enemy.bgTexture.alpha == 0.67 and badge.selectedBorder.color[2] == 0.7,
        "Keep did not restore the previous native backdrop opacity and badge color")
    config.selectionBorder, config.enemyNativeBorderEnabled = 3, false
    Selection.Configure(Views(config))
    Selection.Apply(enemy, true, uf, "enemy")
    Selection.Apply(enemy, false)
    assert(enemy.bgTexture.alpha == 0.67 and badge.selectedBorder.alpha == 1,
        "disabling a side did not restore the backdrop and badge border")
    Selection.Apply(enemy, true, uf, "enemy")
    Selection.RestoreAll()
    assert(enemy.bgTexture.alpha == 0.67 and badge.selectedBorder.alpha == 1,
        "disabling the module did not restore the backdrop and badge border")

    config.hideHealthBarBorders, config.look = true, 2
    Selection.Configure(Views(config))
    Selection.Apply(enemy, false, uf, "enemy")
    Selection.Apply(friendly, false, {}, "friendly")
    assert(enemy.bgTexture.alpha == 0 and friendly.bgTexture.alpha == 0 and badge.selectedBorder.alpha == 0,
        "Forever left a border on a disabled side or level badge")
    Selection.RestoreAll()
    assert(enemy.bgTexture.alpha == 0.67 and friendly.bgTexture.alpha == 1 and badge.selectedBorder.alpha == 1,
        "module disable did not restore all native Forever borders")
    config.hideHealthBarBorders, config.look = false, 3

    local preview = { Suite = NS, Get = function(_, key) return config[key] end, RGB = NS.RGB,
        NameplatesPreviewState = { View = function() return config end, Value = function(_, key) return config[key] end,
            Setting = function(_, key) return config[key] end, Kind = function(_, prefix) return prefix end,
            Scope = function(_, prefix) return prefix end, SampleScope = function(_, prefix) return prefix end, Shown = function() return false end } }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewDecor.lua"))("Options", preview)
    local draw = preview.NameplatesPreviewDecor
    local editor = { LayerOn = function() return true end }
    local sample = { prefix = "enemy", bar = {}, state = { target = true },
        nativeBorder = Texture(), selectedBar = Texture(), levelBack = Texture(),
        levelSelected = Texture(), levelSkull = Texture(), levelText = Texture(), level = Texture() }
    local label, level = sample.levelText, sample.level
    function label:SetText(value) self.text = value end
    function label:SetTextHeight(value) self.size = value end
    function label:SetJustifyH(value) self.justify = value end
    function label:SetTextColor() end
    function level:SetSize(width, height) self.width, self.height = width, height end
    local function Setup(_, fallback) return fallback end
    local function Place(_, region, point) region.point = point end
    UnitEffectiveLevel = function() return 13 end
    local metrics = { scope = "enemy", view = config, barSettings = config, forever = true, style = 0, horizontal = 1, vertical = 1, classificationScale = 1 }
    config.look, config.enemyLevelEnabled, config.levelAppearance = 3, true, 1
    config.enemyLevelSize = 20
    metrics.levelMode = draw.LevelMode(editor, "enemy", true, false)
    draw.PaintLevel(editor, sample, metrics, Setup, Place)
    assert(level.shown and level.point == "RIGHT" and label.text == 13 and label.size == 20
        and not sample.levelBack.shown, "Forever Classic must preview the configured plain level at the left")
    config.levelAppearance = 2
    metrics.levelMode = draw.LevelMode(editor, "enemy", true, false)
    draw.PaintLevel(editor, sample, metrics, Setup, Place)
    assert(level.shown and level.point == "LEFT" and label.size == 10 and sample.levelBack.shown
        and not sample.levelSelected.shown, "Forever badge ignored its native placement or hidden selection")
    config.enemyLevelEnabled = false
    metrics.levelMode = draw.LevelMode(editor, "enemy", false, false)
    draw.PaintLevel(editor, sample, metrics, Setup, Place)
    assert(not level.shown and not draw.LevelMode(editor, "friendly", false, true),
        "a disabled level or a names-only sample still showed the level")
    draw.PaintHealthChrome(editor, sample, metrics)
    assert(not sample.nativeBorder.shown and not sample.selectedBar.shown,
        "the preview kept a native border that the live settings hide")
    config.look = 2
    draw.PaintHealthChrome(editor, sample, metrics)
    assert(sample.nativeBorder.shown and sample.selectedBar.shown, "Blizzard look did not restore its native preview chrome")
    assert(sample.selectedBar.atlas == "UI-HUD-CoolDownManager-Selected-yellow"
        and sample.selectedBar.points[1][2] == sample.nativeBorder
        and sample.selectedBar.points[1][4] == -3 and sample.selectedBar.points[1][5] == 2,
        "Forever target art does not follow the native backdrop")
    config.hideHealthBarBorders = true
    draw.PaintHealthChrome(editor, sample, metrics)
    assert(not sample.nativeBorder.shown and not sample.selectedBar.shown,
        "the common border switch did not clear the Forever preview")
    metrics.forever, config.hideHealthBarBorders = false, false
    draw.PaintHealthChrome(editor, sample, metrics)
    assert(sample.nativeBorder.shown and sample.selectedBar.atlas == "UI-HUD-Nameplates-Selected"
        and sample.selectedBar.points[1][4] == -1 and sample.selectedBar.points[1][5] == 1,
        "Retail preview did not use its native borders")
    metrics.classic, metrics.reserve, metrics.horizontal, metrics.vertical = true, 20, 1.25, 1.5
    draw.PaintHealthChrome(editor, sample, metrics)
    assert(sample.nativeBorder.width == 160 and sample.nativeBorder.height == 24
        and sample.nativeBorder.layer == "ARTWORK" and sample.nativeBorder.sublayer == 1
        and sample.nativeBorder.points[1][4] == 8.625 * 1.25 and sample.nativeBorder.points[1][5] == -0.75
        and not sample.selectedBar.shown,
        "Classic preview did not keep the fixed-size Blizzard border and disabled target ring")
    local textureWrites, textureReads = 0, 0
    local art = sample.nativeBorder
    function art:SetTexture(path)
        textureWrites = textureWrites + 1
        self.path = path
    end
    function art:ClearTextureSlice() end
    function NS.ResolveTexture(key)
        textureReads = textureReads + 1
        return key
    end
    draw.PaintHealthChrome(editor, sample, metrics, "shared-texture")
    draw.PaintHealthChrome(editor, sample, metrics, "shared-texture")
    assert(art.path == "shared-texture" and art.layer == "BACKGROUND" and textureReads == 1 and textureWrites == 1,
        "the Classic preview reloaded its SharedMedia background on an unchanged paint")
    draw.PaintHealthChrome(editor, sample, metrics, "")
    assert(art.layer == "ARTWORK" and art.path == "Interface\\Tooltips\\Nameplate-Border")
    metrics.classic = false
    draw.PaintHealthChrome(editor, sample, metrics, "shared-texture")
    assert(art.vertices[1][1] == 2 and art.vertices[1][2] == -3
        and art.vertices[4][1] == -6 and art.vertices[4][2] == 6,
        "the Modern preview did not fit the background to the bar")
    assert(sample.selectedBar.points[1][2] == art and art.points[2][4] == 6,
        "fitting the art moved the selected border's anchor")
    draw.PaintHealthChrome(editor, sample, metrics, "")
    assert(art.vertices[4][1] == 0 and art.vertices[4][2] == 0,
        "the native preview background retained the custom vertex offsets")
    assert(draw.LevelMode(editor, "enemy", true, false) == "badge", "Forever Blizzard look lost its native level badge")
    NS.Client.isForever = false
    Enum = { GameRule = { PlayerNameplateDifficultyIcon = 1 } }
    C_GameRules = { IsGameRuleActive = function(rule) return rule == Enum.GameRule.PlayerNameplateDifficultyIcon end }
    editor.enemyPlayer = true
    assert(draw.LevelMode(editor, "enemy", false, false) == "badge",
        "Retail's player difficulty badge is missing from the preview while its game rule is active")
    editor.enemyPlayer = false
    assert(not draw.LevelMode(editor, "enemy", false, false), "Retail displayed the player difficulty badge for an NPC")
end

------------------------------------------------------------------ options
local P, menu = plateSupport.MenuOptions(root)
local registry, page = P.NameplatesRegistry, P.catalog.nameplates
local options = P.S.Config("nameplates")
local gate = P.Gates.nameplates
options.enabled, options.enemy, options.enemyLook = true, true, 4
assert(gate(page.rules.enemyNameSize, "enemyNameSize") and gate(page.rules.plateShowAll, "plateShowAll"))
options.enemyLook = 2
local ok, reason = gate(page.rules.enemyNameSize, "enemyNameSize")
assert(ok == false and reason:find("Blizzard"), "Blizzard's look left skin controls enabled")
assert(gate(page.rules.friendlyNamesOnly, "friendlyNamesOnly") and gate(page.rules.plateStackEnemy, "plateStackEnemy"),
    "the native controls were disabled with the skin")
options.enemy, options.enemyLook = false, 4
ok, reason = gate(page.rules.enemyRoleColors, "enemyRoleColors")
assert(ok == false and reason:find("Skin enemy nameplates", 1, true))
assert(gate(page.rules.enemyTargetStyle, "enemyTargetStyle"), "an enemy skin gate disabled independent arrows")
options.enemy = true

-- Switch types in the real host, retaining the editor and its unique controls.
assert(menu.M.SelectPage("suite_nameplates"))
menu:RunTimers(300)
local workspace = P.NameplatesWorkspace
local ui = assert(workspace.ui)
for _, scope in ipairs({ "neutral", "friendlyNpc", "friendly", "enemy" }) do
    assert(workspace.Select(ui, scope))
    assert(workspace.Kind() == scope and workspace.ui == ui and ui.preview and ui.preview.scope == scope,
        "type selection missed its attached preview: " .. scope)
    for row, kind in pairs(ui.nameOptionRows) do assert(row:IsShown() == (scope == kind)) end
end

-- Resetting one visual setting uses its own type's active look without changing the others.
local jundies = page.look.presets[1]
assert(jundies.enemyHealthWidthDelta ~= page.rules.enemyHealthWidthDelta.default)
options.enemyLook, options.enemyHealthWidthDelta, options.friendlyHealthWidthDelta = 1, 21, 43
assert(P.ResetRules("nameplates", { page.rules.enemyHealthWidthDelta, page.rules.plateShowAll }))
assert(options.enemyHealthWidthDelta == jundies.enemyHealthWidthDelta and options.plateShowAll == 1
    and options.friendlyHealthWidthDelta == 43, "the section reset crossed scopes or ignored its preset")

-- Every available client setting has one registry home. Search uses the same home, including
-- preview-edited dimensions and checklist children whose switch lives on their parent.
assert(#registry.Duplicates() == 0)
for _, rule in ipairs(page.getControls()) do
    local key = rule.key
    if key ~= "enabled" and not rule.hidden and page.controlAvailable(rule) and not registry.Dropped(key) then
        local part, group = registry.PartOf(key)
        local home = registry.HomeOf(key)
        assert(home and part and group and P.NameplateSearchTarget(rule) == registry.SectionId(part, group),
            key .. " search and editor destinations diverged")
    end
end
for _, key in ipairs({ "enemyCastOffsetX", "friendlyCastTargetOffsetY", "enemyAuraTimeX", "enemyPowerOffsetX" }) do
    local setting = assert(registry.Setting(key))
    assert(registry.PreviewEdited(setting) or setting.previewOnly or setting.editor,
        key .. " cannot be edited in the preview")
end

local settings, stored = {}, {}
P.Get = function(_, key) return settings[key] or 1 end
P.Set = function(_, key, value) stored[key], settings[key] = value, value end
P.SetMany = function(id, values) for key, value in pairs(values) do P.Set(id, key, value) end end
menu.env.C_CVar.GetCVar = function(key) return live[key] end
local function Control(key) return assert(P.RuleRow("suite_nameplates", "nameplates", page.rules[key])) end
assert(not spec.controlAvailable(rules.plateEnemies) and not spec.controlAvailable(rules.plateFriendlyPlayers),
    "legacy Show switches are still discoverable")
live.nameplateCastBarDisplay = string.char(1, 64 + 5)
local icon = Control("enemyCastSpellIcon")
assert(not icon.get(), "inherited spell icon did not show the native state")
icon.set(true)
assert(stored.enemyCastDisplay == 2 and stored.enemyCastSpellIcon and stored.enemyCastSpellName and stored.enemyCastSpellTarget
    and stored.enemyCastImportant == false, "direct cast detail toggle did not preserve sibling flags")
for _, rule in ipairs(page.controls) do
    local legacy = rule.choices and rule.choices[1]
    if page.controlAvailable(rule) and not registry.Dropped(rule.key) and (legacy == "Keep Blizzard setting" or legacy == "Keep Blizzard settings") then
        local row = Control(rule.key)
        if row.values then
            for _, choice in ipairs(row.values()) do assert(choice.value ~= 1, rule.key .. " exposes inherited mode") end
        else
            assert(row.kind == "toggle", rule.key .. " is not an explicit toggle")
        end
    end
end

print("Suite nameplates: visibility CVars, combat hold, selection border, greying, area header, Quick Setup, preset reset"
    .. " and setting placement passed")
