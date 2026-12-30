local root = assert(arg[1])
local override = os.getenv("SUITE_NAMEPLATES_SKIN_OVERRIDE")
GetTime = function() return 0 end
local secret = setmetatable({}, { __tostring = function() error("secret text") end })
local counts, events, plates, units, members = {}, {}, {}, {}, {}
local module
local instance, grouped, tank, pvp, reference = "party", true, true, nil, 90
local partyName, raidName, guidReads = false, nil, 0
local combat = false
local function Count(key) counts[key] = (counts[key] or 0) + 1 end
local function Public(value) return not rawequal(value, secret) end
local function Finite(value) return Public(value) and type(value) == "number" end
local function Nothing() end
local function Region()
    local r = { shown = true, alpha = .7, path = "native", size = 10, flags = "" }
    function r:Show()
        local wasShown = self.shown
        self.shown = true
        local hooks = self.scriptHooks and self.scriptHooks.OnShow
        if not wasShown and hooks then
            for i = 1, #hooks do hooks[i](self) end
        end
    end
    function r:HookScript(script, callback)
        self.scriptHooks = self.scriptHooks or {}
        local hooks = self.scriptHooks[script] or {}
        self.scriptHooks[script] = hooks
        hooks[#hooks + 1] = callback
    end
    function r:Hide() self.shown = false end
    function r:SetShown(value) self.shown = value end
    function r:IsShown() return self.shown end
    function r:GetAlpha() return self.alpha end
    function r:SetAlpha(value) self.alpha = value end
    function r:GetFont() Count("GetFont"); return self.path, self.size, self.flags end
    function r:SetFont(path, size, flags) self.path, self.size, self.flags = path, size, flags end
    function r:SetTextHeight(height) self.textHeight = height end
    function r:GetShadowColor() return 0, 0, 0, .6 end
    function r:GetShadowOffset() return 1, -1 end
    function r:SetShadowColor(_, _, _, alpha) self.shadow = alpha end
    function r:SetShadowOffset(x, y) self.shadowX, self.shadowY = x, y end
    function r:SetColorTexture(color) self.color = color end
    function r:SetAllPoints(target) self.target = target end
    function r:GetTextColor()
        self.fontReads = (self.fontReads or 0) + 1
        return self.textR or 1, self.textG or 1, self.textB or 1, self.textA or 1
    end
    function r:SetTextColor(red, green, blue, alpha)
        self.textR, self.textG, self.textB, self.textA = red, green, blue, alpha
    end
    function r:SetVertexColor(red, green, blue, alpha)
        self.vertexR, self.vertexG, self.vertexB, self.vertexA = red, green, blue, alpha
    end
    function r:GetVertexColor() return self.vertexR or 1, self.vertexG or 1, self.vertexB or 1, self.vertexA or 1 end
    function r:IsProtected() return false end
    function r:IsForbidden() return self.forbidden == true end
    r.ClearAllPoints = Nothing
    function r:CreateTexture() return Region() end
    function r:GetStatusBarTexture() return self.texture end
    return r
end

local function Member(unit) return members[unit] end
UnitExists = function(unit) return Member(unit) ~= nil end
UnitGroupRolesAssigned = function(unit) return Member(unit) and Member(unit).role end
UnitGUID = function() guidReads = guidReads + 1; return secret end
UnitIsUnit = function() return false end
UnitInParty = function(unit)
    Count(unit == "player" and "PlayerParty" or "PlateParty")
    return unit == "player" and grouped or units[unit] and units[unit].friendly and partyName
end
UnitInRaid = function(unit) Count("PlateRaid"); return units[unit] and units[unit].friendly and raidName end
IsInRaid = function() return false end
IsInInstance = function() return instance ~= "none", instance end
GetInstanceInfo = function() return nil, instance, nil, nil, nil, nil, nil, nil, nil, false end
C_PvP = { GetZonePVPInfo = function() return pvp end }
PlayerUtil = { IsPlayerEffectivelyTank = function() return tank end }
UnitLevel = function(unit) return unit == "player" and reference or units[unit].level end
UnitEffectiveLevel = UnitLevel
UnitClassification = function(unit) return units[unit].classification end
UnitIsBossMob = function() return false end
UnitIsLieutenant = function(unit) return units[unit].lieutenant end
UnitIsTrivial = function() return false end
UnitHasPowerType = function() return false end
UnitIsDead = function() return false end
UnitIsDeadOrGhost = UnitIsDead
UnitIsConnected = function() return true end
UnitPlayerControlled = function() return false end
UnitIsPlayer = function(unit) return units[unit].plate.UnitFrame.isPlayer end
UnitIsTapDenied = function(unit) return units[unit].tapped end
UnitReaction = function(unit) return units[unit] and units[unit].reaction or 2 end
UnitAffectingCombat = function(unit) return units[unit] and units[unit].fighting == true end
UnitCanAttack = function() return true end
UnitThreatSituation = function(unit, other) return units[other or unit].threat end
UnitThreatLeadSituation = function(_, unit) return units[unit].lead end
UnitDetailedThreatSituation = function(unit, mob)
    if unit == "player" then return false, units[mob].onList end
    local member = Member(unit)
    return member and member.occupant == units[mob].held
end
C_Secrets = { ShouldUnitIdentityBeSecret = function() return false end }
C_QuestLog = { UnitIsRelatedToActiveQuest = function(unit) return units[unit].quest end }
C_TooltipInfo = { GetUnit = function() return nil end }
Enum = { PowerType = { Mana = 0 } }
NamePlateSetupOptions = {}
NamePlateUnitFrameMixin = { ApplyFrameOptions = Nothing }
hooksecurefunc = Nothing
EditModeManagerFrame = { IsEditModeActive = function() return false end }
C_NamePlate = { GetNamePlates = function() return plates end,
    GetNamePlateForUnit = function(unit) return units[unit] and units[unit].plate end }

local Style = {
    Font = function(key) return key end, FontFlags = function() return "" end,
    TargetConfig = function() return {} end,
    PaintBorder = Nothing,
    PaintTarget = function(visual, _, visible) visual.targetShown = visible end,
    PaintMarker = function(texture, _, _, _, variant) texture.variant = variant end,
    PlaceMarker = Nothing,
    CreateBorder = function()
        return { edges = { Region(), Region(), Region(), Region() } }
    end,
}
local SharedStyle = { AnchorPoints = {}, AnchorLabels = {} }
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("MSUF_Suite", SharedStyle)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("MSUF_Suite", SharedStyle)
setmetatable(Style, { __index = SharedStyle.NameplateStyle })
local function RGB(hex)
    if hex == "e5db00" then return .9, .86, 0 end
    if hex == "lost" then return .85, .05, .1 end
    return hex, 0, 0
end
local NS = { NameplateStyle = Style, Client = {}, Finite = Finite, Public = Public, RGB = RGB, IsSecret = function(value) return not Public(value) end,
    InCombat = function() return combat end,
    IsCombatLocked = function() return true end, Safety = {
    IsForbidden = function(frame) return frame.forbidden end,
} }
local S = { NameplateUnits = { "nameplate1", "nameplate2", "nameplate3" }, Public = Public, Finite = Finite, RGB = RGB,
    SetFont = function(region, ...) region:SetFont(...) end,
    Install = function(_, owner) module = owner end }
dofile(root .. "/tools/tests/suite_test_support.lua").NameplateKinds(root, NS)
local private = { NS = NS, Suite = S, Geometry = { LevelBadgeShown = function() return false end } }
local function Component(name, methods)
    local component = {}
    for method in methods:gmatch("%S+") do
        component[method] = function() Count(name .. "." .. method) end
    end
    private[name] = component
    return component
end
local layout = Component("Layout", "Bind Configure Apply Restore RestoreAll Observe InvalidateName")
function layout.NameLimits() Count("Layout.NameLimits") end
Component("PersonalDisplay", "Configure Refresh Disable")
Component("EasyFeatures", "Configure Restore Disable Paint")
Component("Power", "Enable ConfigureEnemy Refresh Reapply Disable SetExtraTextEvents")
Component("Threat", "Enable Apply Restore Disable Refresh SetOpacity HealthChanged")
Component("Level", "Bind PaintNative Paint Hide RestoreNative")
Component("CastTime", "Bind Paint Restore Refresh")
Component("CVars", "Apply InstanceChanged")
Component("Auras", "Bind Configure Apply Restore")
Component("KickReady", "Bind Paint Restore Configure Disable OnCast")
Component("Mouseover", "Bind Configure Restore Disable TargetChanged SyncUnit")
Component("Selection", "Bind Apply Restore Configure RestoreAll ThreatChanged").highlights = {}
Component("Decor", "Configure Paint Restore Disable TargetChanged")
Component("AuraColors", "Bind Configure Apply Restore SetEditMode")
Component("AuraDisplay", "Bind Configure Apply Restore Release Resume SetEditMode TargetChanged")
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateAuraDisplay.lua"))("MSUF_Suite", NS)
private.AuraColors.Apply = function(frame)
    assert(not frame.forbidden and not frame.HealthBarsContainer.healthBar.forbidden,
        "specialization applied aura colors to a forbidden plate")
    Count("AuraColors.Apply")
end
NS.AnchorPoints, NS.AnchorLabels = {}, {}
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateExtensions.lua"))("Suite", NS)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Modes.lua"))("nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Roles.lua"))("nameplates", private)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateText.lua"))("Suite", NS)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Text.lua"))("nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/FriendlyNames.lua"))("nameplates", private)
NS.HostBridge = NS.HostBridge or {}
NS.GroupActionsRestricted = function() return false end
NS.HostBridge.HasFriendlyNPCColor = function() return false end
NS.HostBridge.NPCColoring = Nothing
NS.HostBridge.NameFormatter = function() return nil end
NS.NameplatePortableText = { Stored = function() end, Resolve = function() end }
assert(loadfile(root .. "/MSUF_Suite_Nameplates/NameText.lua"))("nameplates", private)
-- Keep presentation mocked while exercising the relocated real cast router
-- and the entirely disabled extension lifecycle alongside this context test.
C_Spell = { EnableSpellRangeCheck = function() end }
local castPresentation = private.CastTime
assert(loadfile(root .. "/MSUF_Suite_Nameplates/CastTime.lua"))("nameplates", private)
private.CastTime.Paint, private.CastTime.Restore = castPresentation.Paint, castPresentation.Restore
private.CastTime.Refresh = castPresentation.Refresh
for _, file in ipairs({ "ExtensionLayout", "ExtensionText", "ExtensionEffects", "Extensions", "Status" }) do
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/" .. file .. ".lua"))("nameplates", private)
end
NS.ResolveTexture = function() end
assert(loadfile(root .. "/MSUF_Suite_Nameplates/CastSettings.lua"))("Nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/PlateTextureRegions.lua"))("nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Textures.lua"))("nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/HealthAppearance.lua"))("nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/SkinListeners.lua"))("nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/PlateVisualState.lua"))("nameplates", private)
assert(loadfile(override or root .. "/MSUF_Suite_Nameplates/Skin.lua"))("nameplates", private)
private.SlantedHealth = { BindVisual = function() return true end }
local applyText = private.Text.Apply
private.Text.Apply = function(...) Count("Text.Apply"); return applyText(...) end
module.config = {
    look = 1, enemy = true, friendly = true, friendlyNamesOnly = 3,
    enemyRoleColors = true, enemyTankMode = true, enemyQuestColors = true,
    enemyEliteMarker = true, enemyQuestMarker = true, enemyOtherTankColor = "other",
    enemyBossColor = "boss", enemyMinibossColor = "lieutenant", enemyMeleeColor = "melee",
    enemyQuestColor = "quest", enemyTankModeColor = "tank", enemyThreatLostColor = "lost",
    enemyThreatWarningColor = "warning", enemyTappedColor = "tapped",
    enemyBackdropColor = "back", friendlyBackdropColor = "back",
}
-- Existing profiles supplied the same hostile palette to enemy and neutral NPCs.
module.config = dofile(root .. "/tools/tests/suite_test_support.lua").NameplateConfig(NS, module.config)
module.context = {
    Event = function(_, event, callback) events[event] = callback end,
    RemoveEvent = function(_, event) events[event] = nil end,
    Coalesce = function() return { Cancel = Nothing, Request = Nothing } end,
    Cancel = Nothing,
}
local function NewUnitFrame(friendlyPlayer, withCast)
    local frame, health = Region(), Region()
    frame.name, frame.isFriend, frame.isPlayer = Region(), friendlyPlayer, friendlyPlayer
    frame.optionTable = { usePlayerForAggroHighlightThreat = true }
    frame.HealthBarsContainer = Region()
    frame.HealthBarsContainer.healthBar = health
    health.texture, health.Text = Region(), Region()
    if withCast then
        local cast = Region()
        cast.Text, cast.CastTargetNameText = Region(), Region()
        frame.CastBarsContainer = Region()
        frame.CastBarsContainer.castBar = cast
    end
    return frame
end
for i = 1, 5 do
    local unit = "nameplate" .. i
    local frame = NewUnitFrame(i == 3, i <= 2)
    local plate = { UnitFrame = frame, unitToken = unit }
    plates[i] = plate
    units[unit] = { plate = plate, level = i < 3 and 82 - i or i == 3 and 90 or 90 - i,
        classification = "elite", lieutenant = i == 2 or i == 5, friendly = i == 3,
        threat = 3, lead = 3, held = "first", quest = false }
end
members.party1 = { role = "TANK", occupant = "first" }

local function Snapshot()
    local result = {}
    for _, plate in ipairs(plates) do
        local frame = plate.UnitFrame
        local health, name = frame.HealthBarsContainer.healthBar, frame.name
        local facts, visual = module.facts[health], module.visuals[health]
        for _, value in ipairs({ module.roles[health] or "none", facts.kind or "none", tostring(facts.quest),
            tostring(visual.fill.shown), visual.fill.color or "none", tostring(visual.quest.shown),
            tostring(visual.elite.shown), visual.elite.variant or "none", tostring(name.alpha),
            name.path, tostring(name.size), name.flags, tostring(name.shadow) }) do
            result[#result + 1] = value
        end
    end
    return table.concat(result, ",")
end

local function Event(event, unit)
    counts = {}
    debug.sethook(function()
        local info = debug.getinfo(2, "nS")
        if info.source:match("Skin.lua$") or info.source:match("HealthAppearance.lua$") then
            if info.name == "PaintAdded" then Count("Paint")
            elseif info.name == "Paint" or info.name == "PaintFonts" then Count(info.name) end
        end
    end, "c")
    events[event](module, event, unit)
    debug.sethook()
end
local function Replay(event)
    Event(event)
    assert(not counts.Paint and not counts.PaintFonts and not counts["Text.Apply"] and not counts["Layout.Apply"],
        event .. " repeated presentation: Paint=" .. (counts.Paint or 0) .. ", Text.Apply=" .. (counts["Text.Apply"] or 0))
    assert(not counts["Level.Paint"] and not counts["CastTime.Paint"] and not counts["Auras.Apply"],
        event .. " repeated level, cast or aura presentation")
    local spec = event == "PLAYER_SPECIALIZATION_CHANGED"
    assert((counts["AuraColors.Configure"] or 0) == (spec and 1 or 0)
        and (counts["AuraColors.Apply"] or 0) == (spec and #plates or 0), "specialization DoT refresh changed")
    -- Kick-ready follows the specialization's interrupt spells: every shown
    -- cast once for a specialization change, never for roster or roles.
    assert((counts["KickReady.Paint"] or 0) == (spec and 2 or 0), event .. " changed the kick-ready repaint")
    local actual = Snapshot()
    Event("PLAYER_ENTERING_WORLD")
    assert(counts.Paint and counts["Layout.Apply"]
        and (module.config.look == 2 or counts.PaintFonts and counts["Text.Apply"]),
        "world entry lost its full presentation pass")
    assert(actual == Snapshot(), event .. " differed from full classification and painting")
end

for _, forever in ipairs({ false, true }) do
    NS.Client.isForever = forever
    module.active = true
    module:Enable()
    local previousInstance = instance
    module:Refresh()
    assert(counts["Layout.NameLimits"], "refresh did not compile name widths")
    -- Health events are optional. Both consumers share the listener and ignore restricted tokens.
    local frame = plates[1].UnitFrame
    local function RefreshAggro(token)
        private.SkinListeners.RefreshAggro(module, token, frame, frame.HealthBarsContainer.healthBar)
    end
    counts = {}
    RefreshAggro("nameplate1")
    assert(counts["Selection.ThreatChanged"] == 1 and not counts["Threat.HealthChanged"])
    private.Threat.healthEvents = true
    RefreshAggro(secret)
    RefreshAggro("nameplate1")
    assert(counts["Selection.ThreatChanged"] == 2 and counts["Threat.HealthChanged"] == 1)
    private.Threat.healthEvents = false
    for _, context in ipairs({ "party", "raid", "none", "arena", "pvp", "scenario", secret }) do
        instance = context
        Event("PLAYER_ENTERING_WORLD")
        assert(not counts["Layout.NameLimits"], "a zone change recompiled name widths")
    end
    instance = previousInstance
    Event("PLAYER_ENTERING_WORLD")
    -- The tank token stays party1 while its occupant changes. No GUID is readable.
    members.party1.occupant = "second"
    Replay("GROUP_ROSTER_UPDATE")
    assert(module.roles[plates[1].UnitFrame.HealthBarsContainer.healthBar] == "ThreatLost", "tank slot churn was skipped")
    units.nameplate1.level, units.nameplate2.level = 87, 86
    Event("UNIT_LEVEL", "nameplate1")
    Event("NAME_PLATE_UNIT_ADDED", "nameplate2")
    assert(counts.Paint == 1 and counts.PaintFonts == 1 and counts["Layout.Apply"] == 1,
        "lieutenant discovery repainted presentation on existing plates")
    assert(module.facts[plates[1].UnitFrame.HealthBarsContainer.healthBar].kind == "Boss", "plate add lost lieutenant discovery")
    units.nameplate1.level, units.nameplate2.level = 81, 80
    Event("PLAYER_ENTERING_WORLD")
    tank = false
    Replay("PLAYER_ROLES_ASSIGNED")
    tank, partyName = true, true
    units.nameplate1.lead, units.nameplate1.onList = 0, 0
    Replay("PLAYER_SPECIALIZATION_CHANGED")
    assert(module.roles[plates[1].UnitFrame.HealthBarsContainer.healthBar] == "TankMode", "tank spec did not update threat")
    module.visuals[plates[1].UnitFrame.HealthBarsContainer.healthBar] = nil
    Event("PLAYER_SPECIALIZATION_CHANGED")
    assert(counts.Paint == 1 and counts["AuraColors.Apply"] == #plates,
        "cold specialization fallback skipped presentation or applied aura colors twice")
    module.visuals[plates[3].UnitFrame.HealthBarsContainer.healthBar] = nil
    Event("PLAYER_SPECIALIZATION_CHANGED")
    assert(counts.Paint == 1 and counts.PlateParty == 1 and counts.PlateRaid == 1,
        "cold friendly fallback added membership queries beyond the single classification pass")
    for _, region in ipairs({ plates[1].UnitFrame, plates[1].UnitFrame.HealthBarsContainer.healthBar }) do
        region.forbidden = true
        Event("PLAYER_SPECIALIZATION_CHANGED")
        assert(counts["AuraColors.Apply"] == #plates - 1 and not counts.Paint,
            "specialization bypassed forbidden plate guards")
        region.forbidden = nil
    end
    units.nameplate1.lead, units.nameplate1.onList = 3, nil
    members.party1.role, partyName, raidName = "HEALER", false, secret
    Replay("GROUP_ROSTER_UPDATE")
    grouped, raidName = false, nil
    Replay("GROUP_ROSTER_UPDATE")
    assert(module.facts[plates[1].UnitFrame.HealthBarsContainer.healthBar].kind == "Boss"
        and module.facts[plates[4].UnitFrame.HealthBarsContainer.healthBar].kind == "Boss", "lieutenant reclassification was lost")
    local prevRef = reference
    reference = 84
    Replay("PLAYER_ROLES_ASSIGNED")
    reference = prevRef
    instance, units.nameplate1.quest = "none", true
    Event("ZONE_CHANGED_NEW_AREA")
    -- Friendly NPC Name only switches between plates and world names here.
    assert(counts["CVars.InstanceChanged"] == 1, "leaving the instance kept its friendly NPC display")
    Replay("PLAYER_ROLES_ASSIGNED")
    assert(not counts["CVars.InstanceChanged"], "an unchanged instance state applied the CVars again")
    assert(module.visuals[plates[1].UnitFrame.HealthBarsContainer.healthBar].quest.shown,
        "an outdoor quest did not mark its plate before the roster changed")
    units.nameplate1.quest = false
    Replay("GROUP_ROSTER_UPDATE")
    assert(not module.visuals[plates[1].UnitFrame.HealthBarsContainer.healthBar].quest.shown, "roster kept stale quest marks")
    module.config.friendly = false
    module:Refresh()
    partyName = true
    Replay("GROUP_ROSTER_UPDATE")
    partyName = false
    Replay("GROUP_ROSTER_UPDATE")
    module.config.friendly = true
    module.config.look, module.config.enemyLook, module.config.neutralLook, module.config.friendlyLook, module.config.friendlyNpcLook = 2, 2, 2, 2, 2
    module:Refresh()
    Replay("PLAYER_ROLES_ASSIGNED")
    module.config.look, module.config.enemyLook, module.config.neutralLook, module.config.friendlyLook, module.config.friendlyNpcLook = 1, 1, 1, 1, 1
    module:Refresh()
    -- PLAYER_LEVEL_UP comes before the new level is applied (Blizzard's MicroMenuContainer.lua), PLAYER_LEVEL_CHANGED after it.
    do
        local mob, oldReference, oldInstance = units.nameplate1, reference, instance
        local level, maximum = mob.level, GetInstanceInfo
        mob.level, reference, instance = 21, 20, "party"
        Event("PLAYER_ENTERING_WORLD")
        local onePass, paints = counts.Paint, 0
        for _, event in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED" }) do
            if event == "PLAYER_LEVEL_CHANGED" then reference = 21 end
            if events[event] then
                Event(event)
                paints = paints + (counts.Paint or 0)
            end
        end
        assert(private.Roles.reference == 21 and module.facts[plates[1].UnitFrame.HealthBarsContainer.healthBar].kind == "Melee",
            "a level-up kept the old player level: " .. tostring(private.Roles.reference))
        assert(paints == onePass, "a level-up is not one full paint: " .. paints .. " instead of " .. onePass)
        -- A group finder dungeon keeps its own maximum level.
        GetInstanceInfo = function() return nil, instance, nil, nil, nil, nil, nil, nil, nil, true end
        GetMaximumExpansionLevel, GetMaxLevelForExpansionLevel = function() return 1 end, function() return 90 end
        Event("PLAYER_LEVEL_CHANGED")
        assert(private.Roles.reference == 90, "a level-up lost the group finder's maximum level")
        GetInstanceInfo, GetMaximumExpansionLevel, GetMaxLevelForExpansionLevel = maximum, nil, nil
        mob.level, reference, instance = level, oldReference, oldInstance
        Event("PLAYER_ENTERING_WORLD")
    end
    -- Forever can report an unknown effective level for an ordinary high-level elite. A real skull hides both levels.
    do
        local mob, effective = units.nameplate1, UnitEffectiveLevel
        local level, health = mob.level, plates[1].UnitFrame.HealthBarsContainer.healthBar
        UnitEffectiveLevel = function(unit) return units[unit] == mob and -1 or effective(unit) end
        for _, case in ipairs({ { 99, forever and "elite" or "boss", forever and "lieutenant" or "boss" }, { -1, "boss", "boss" } }) do
            mob.level = case[1]
            Event("UNIT_LEVEL", "nameplate1")
            local visual = module.visuals[health]
            assert(visual.elite.shown and visual.elite.variant == case[2] and visual.fill.color == case[3],
                ("level %d behind an unknown effective level: marker %s, color %s"):format(case[1],
                    tostring(visual.elite.variant), tostring(visual.fill.color)))
        end
        UnitEffectiveLevel, mob.level = effective, level
        Event("UNIT_LEVEL", "nameplate1")
    end
    -- The elite one level above a lieutenant is a boss, also when that lieutenant died in the last subzone.
    do
        local mob, lieutenant, oldInstance, oldTank = units.nameplate1, units.nameplate2, instance, tank
        local facts, level, oldLevel = module.facts[plates[1].UnitFrame.HealthBarsContainer.healthBar], mob.level, lieutenant.level
        instance = "party"
        for _, case in ipairs({ { "ZONE_CHANGED", "Boss" }, { "UNIT_AURA", "Boss" }, { "PLAYER_LEVEL_CHANGED", "Boss" },
            { "ZONE_CHANGED_NEW_AREA", "Melee" }, { "PLAYER_ENTERING_WORLD", "Melee" } }) do
            mob.level, lieutenant.level, lieutenant.lieutenant = 40, 60, true
            Event("PLAYER_ENTERING_WORLD")
            lieutenant.level, lieutenant.lieutenant = 40, false
            Event("UNIT_LEVEL", "nameplate2")
            if case[1] == "UNIT_AURA" then tank = not tank end
            Event(case[1])
            mob.level = 61
            Event("UNIT_LEVEL", "nameplate1")
            assert(facts.kind == case[2], ("after %s the elite above a dead lieutenant is %s"):format(case[1], tostring(facts.kind)))
        end
        mob.level, lieutenant.level, lieutenant.lieutenant, instance, tank = level, oldLevel, true, oldInstance, oldTank
        Event("PLAYER_ENTERING_WORLD")
    end
    for _, event in ipairs({ "PLAYER_LEVEL_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do
        Event(event)
        assert(counts.Paint and counts["Level.Paint"] and counts["Layout.Apply"], event .. " skipped native level/geometry work")
    end
    pvp = "combat"
    Event("ZONE_CHANGED")
    assert(counts.Paint and not private.Roles.allowed, "changed subzone lost its full pass or role gate")
    Event("ZONE_CHANGED")
    assert(not counts.Paint and not counts["Text.Apply"], "unchanged subzone repainted")
    pvp, instance, grouped, tank = nil, "party", true, true
    members.party1.role, members.party1.occupant = "TANK", "first"
    local mob, frame = units.nameplate1, plates[1].UnitFrame
    local held = mob.held
    mob.held = nil
    module.config.neutralPlateNameOnly, module.config.neutralPlateNameTypeColor = true, true
    module.config[NS.NameplateKinds.Key("neutral", "enemyNeutralColor")], mob.reaction = "e5db00", 4
    module:Refresh()
    assert(module.roles[frame.HealthBarsContainer.healthBar] == "ThreatLost"
        and frame.name.textR == .85 and frame.name.textG == .05, "neutral NPC lost its actual threat bar color")
    mob.lead, mob.threat = nil, nil
    Event("UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
    assert(private.FriendlyNames.NameOnlyScope(frame) == "neutral" and frame.name.textR == .9)
    local reads = frame.name.fontReads
    Event("UNIT_FACTION", "nameplate1")
    assert(frame.name.fontReads == reads + 1, "an unchanged plate paint checked the same font color more than once")
    -- This pooled frame previously drew ordinary health bars. Selecting the
    -- NPC must refresh its current name even while the old visual is cached.
    assert(module.visuals[frame.HealthBarsContainer.healthBar])
    frame.name:SetTextColor(1, 0, 0, 1)
    units.target = mob
    Event("PLAYER_TARGET_CHANGED")
    units.target = nil
    assert(frame.name.textR == .9 and frame.name.textG == .86,
        "selecting a name-only NPC with a cached bar visual left a red name")
    frame.name:SetTextColor(1, 1, 1, 1)
    Event("PLAYER_TARGET_CHANGED")
    assert(frame.name.textR == .9 and frame.name.textG == .86,
        "clearing the target left the previous neutral name white")
    -- Selection can observe combat before UNIT_FLAGS. The pointer never left this neutral NPC.
    local exists, mode = UnitExists, module.config.neutralNameOnlyMode
    UnitExists = function(unit) return unit == "nameplate1" or exists(unit) end
    module.config.neutralNameOnlyMode = 3
    module:Refresh()
    private.Mouseover.listening, units.target = true, mob
    for _, fighting in ipairs({ true, false }) do
        mob.fighting = fighting
        Event("PLAYER_TARGET_CHANGED")
        assert(private.FriendlyNames.IsNameOnly(frame) == not fighting, "wrong neutral display after early selection")
        assert(counts["Mouseover.SyncUnit"] == 1, "selection changed the bar without refreshing the stationary pointer")
        Event("UNIT_FLAGS", "nameplate1")
        assert(not counts["Mouseover.SyncUnit"], "late flags refreshed the same hover twice")
    end
    private.Mouseover.listening, units.target, mob.fighting = false, nil, nil
    UnitExists, module.config.neutralNameOnlyMode = exists, mode
    local oldNPCs, oldTint = module.config.friendlyNPCs, module.config.friendlyNpcPlateNameTypeColor
    module.config.friendlyNPCs, module.config.friendlyNpcPlateNameTypeColor = 5, true
    local oldPalette = NS.HostBridge.NPCNameColor
    NS.HostBridge.NPCNameColor = function() return 0, 1, 0 end
    frame.isFriend, mob.friendly, mob.reaction = true, true, 5
    module:Refresh()
    assert(private.FriendlyNames.NameOnlyScope(frame) == "friendlyNpc" and frame.name.textG == 1)
    -- The plate keeps isFriend=true when the now-readable reaction is 4.
    -- Selection can arrive before any faction or flags notification.
    mob.reaction, units.target = 4, mob
    frame.name:SetTextColor(1, 1, 1, 1)
    Event("PLAYER_TARGET_CHANGED")
    assert(private.FriendlyNames.NameOnlyScope(frame) == "neutral" and frame.name.textG == .86,
        "selection replayed a stale friendly tint on a neutral NPC")
    local health = frame.HealthBarsContainer.healthBar
    -- The Suite listener can miss acquisition when the native driver still
    -- hasn't attached its UnitFrame to the base in NAME_PLATE_UNIT_ADDED.
    Event("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    mob.plate.UnitFrame = nil
    Event("NAME_PLATE_UNIT_ADDED", "nameplate1")
    mob.plate.UnitFrame = frame
    assert(not module.activeUnits.nameplate1 and not module.units[health])
    local getPlates = C_NamePlate.GetNamePlates
    C_NamePlate.GetNamePlates = function() error("selecting an unobserved plate scanned other units") end
    for _, unsettled in ipairs({ secret, "target", "nameplate4" }) do
        frame.unit = unsettled
        Event("PLAYER_TARGET_CHANGED")
        assert(not module.activeUnits.nameplate1 and not module.activeUnits.target and not module.units[health],
            "target recovery adopted a restricted, aliased or stale native unit")
    end
    frame.unit = "nameplate1"
    Event("PLAYER_TARGET_CHANGED")
    C_NamePlate.GetNamePlates = getPlates
    assert(module.activeUnits.nameplate1 == frame and module.units[health] == "nameplate1"
        and private.FriendlyNames.NameOnlyScope(frame) == "neutral" and frame.name.textG == .86,
        "selecting a settled frame after a missed native acquisition left it unmanaged")
    module.config.neutralPlateNameOnly = false
    module:Refresh()
    assert(private.PlatePrefix(frame) == "enemy" and module.roles[health] == "Neutral"
        and not private.FriendlyNames.IsNameOnly(frame) and frame.HealthBarsContainer.alpha == .7,
        "selecting Neutral Health bars used the Friendly NPC settings for the same target")
    module.config.neutralPlateNameOnly = true
    module:Refresh()
    units.target, frame.isFriend, mob.friendly = nil, false, false
    NS.HostBridge.NPCNameColor = oldPalette
    module.config.friendlyNPCs, module.config.friendlyNpcPlateNameTypeColor = oldNPCs, oldTint
    combat, mob.fighting = true, true
    Event("UNIT_FLAGS", "nameplate1")
    assert(private.FriendlyNames.NameOnlyScope(frame) == "neutral" and frame.name.textR == .9,
        "combat entry changed the neutral name or its color")
    mob.reaction = 2
    Event("UNIT_FLAGS", "nameplate1")
    assert(not private.FriendlyNames.IsNameOnly(frame) and frame.HealthBarsContainer.alpha == .7 and frame.name.textR == 1,
        "a real faction change did not release the neutral name-only display")
    combat, mob.fighting, mob.reaction = false, nil, nil
    mob.lead, mob.threat, mob.held = 3, 3, held
    module.config.neutralPlateNameOnly, module.config.neutralPlateNameTypeColor = nil, nil
    module:Disable()
end
-- The threat name color and threat frame follow a role that only a context pass changed.
do
    local mocked, writes, threat = private.EasyFeatures, 0, {}
    Component("TargetResource", "Configure Attach Restore")
    Style.PaintBorder = function(border, health, size, hex)
        writes = writes + 1
        if hex then threat[health] = border end
        border.size = size
    end
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/EasyFeatures.lua"))("nameplates", private)
    local frameKey, nameKey = NS.NameplateKinds.Key("enemy", "threatFrameColor"), NS.NameplateKinds.Key("enemy", "threatNameColor")
    module.config[frameKey], module.config[nameKey] = true, true
    local oldInstance, frame = instance, plates[1].UnitFrame
    local health = frame.HealthBarsContainer.healthBar
    for _, forever in ipairs({ false, true }) do
        NS.Client.isForever = forever
        tank, instance, grouped = false, "none", true
        module.active = true
        module:Enable()
        Event("PLAYER_ENTERING_WORLD")
        assert(module.roles[health] == "ThreatLost" and threat[health].size > 0 and frame.name.textR == .85,
            "the threat fixture shows no threat colors")
        for _, group in ipairs({ false, true }) do
            grouped = group
            Event("GROUP_ROSTER_UPDATE")
            assert(not counts.Paint and not counts["Text.Apply"], "a roster change repeated presentation")
            local size, tint = threat[health].size, frame.name.textR
            writes = 0
            Event("GROUP_ROSTER_UPDATE")
            assert(writes == 0, "an unchanged role wrote the threat frame again")
            Event("PLAYER_ENTERING_WORLD")
            assert(module.roles[health] == (group and "ThreatLost" or "Boss"), "the roster fixture kept its role")
            assert(size == threat[health].size and tint == frame.name.textR,
                "leaving or joining a group kept the old threat name color and frame")
        end
        module:Disable()
    end
    module.config[frameKey], module.config[nameKey] = nil, nil
    private.EasyFeatures, Style.PaintBorder = mocked, Nothing
    instance, grouped, tank = oldInstance, true, true
end

-- Blizzard hands the plate frame of a target that left the screen to another
-- unit. The target and focus pattern must not go along, also when the plate
-- showed its name only or its plate type carries no skin.
do
    local features, getPlates, resolve = private.EasyFeatures, C_NamePlate.GetNamePlates, NS.ResolveTexture
    Component("TargetResource", "Configure Attach Restore Selection Disable")
    private.Mouseover.IsHovered = function() return false end
    NS.ResolveTexture = function(key) return key ~= "" and key or nil end
    private.SlantedHealth.AcquireOverlay = function(_, health, _, create)
        health.pattern = create(health)
        health.pattern.SetTexture = Nothing
        return health.pattern
    end
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/EasyFeatures.lua"))("nameplates", private)
    C_NamePlate.GetNamePlates = function() return {} end
    module.config.enemyTargetPatternTexture, module.config.enemyFocusPatternTexture = "stripes", "stripes"
    module.active = true
    module:Enable()
    local function Added(unit, frame, friendly, nameOnly, selection)
        frame.isFriend, frame.isPlayer, frame.showOnlyName, frame.unit = friendly, friendly, nameOnly, unit
        units[unit] = { plate = { UnitFrame = frame, unitToken = unit }, level = 90, classification = "normal", friendly = friendly }
        if selection then units[selection] = units[unit] end
        Event("NAME_PLATE_UNIT_ADDED", unit)
    end
    local function Removed(unit) Event("NAME_PLATE_UNIT_REMOVED", unit) units[unit].plate = nil end
    local function PatternShown(frame)
        local pattern = frame.HealthBarsContainer.healthBar.pattern
        return pattern ~= nil and pattern.shown
    end
    for selection, event in pairs({ target = "PLAYER_TARGET_CHANGED", focus = "PLAYER_FOCUS_CHANGED" }) do
        for case, nameOnly in pairs({ ["names-only"] = true, unstyled = false }) do
            module.config.friendly = nameOnly
            module:Refresh()
            local shared, other = NewUnitFrame(true, false), NewUnitFrame(false, false)
            Added("nameplate21", shared, true, nameOnly, selection)
            Event(event)
            Removed("nameplate21")
            Added("nameplate22", shared, false)
            assert(not PatternShown(shared), "the " .. selection .. " pattern of a " .. case .. " plate moved to the next unit")
            Added("nameplate23", other, false, nil, selection)
            assert(PatternShown(other) and not PatternShown(shared), "a new " .. selection .. " after a " .. case .. " plate got no pattern")
            Removed("nameplate22")
            Removed("nameplate23")
        end
        units[selection] = nil
    end
    module:Disable()
    module.config.friendly, module.config.enemyTargetPatternTexture, module.config.enemyFocusPatternTexture = true, nil, nil
    module.extras, private.EasyFeatures = nil, features
    C_NamePlate.GetNamePlates, NS.ResolveTexture = getPlates, resolve
end
-- MSUF's own NPC colors stand in for the type roles. A changed color or rule repaints the plates on screen once: the
-- fill and the name, also while every plate type has its own bar look.
do
    local bridge, database, namespace, hook, coalesce = NS.HostBridge, MSUF_DB, MSUF_NS, hooksecurefunc, module.context.Coalesce
    local uf, mob, oldInstance, config = plates[1].UnitFrame, units.nameplate1, instance, module.config
    local jobs, applies, paints, hostText = {}, 0, 0, nil
    local function Pick(kind) local c = MSUF_DB.npcColors[kind] or { .8, .2, .2 } return c[1], c[2], c[3] end
    local function Host(change)
        paints = 0
        change(MSUF_DB.general, MSUF_DB.npcColors)
        MSUF_NS.PublicGlobals.MSUF_RefreshAllFrameColors()
        local due = jobs
        jobs = {}
        for run in pairs(due) do run(module) end
        assert(applies == 0, "an NPC color change refreshed the whole nameplate module")
        return paints
    end
    local function Shows(fill, name, message)
        local visual = module.visuals[uf.HealthBarsContainer.healthBar]
        assert(visual.fill.shown and visual.fill.color == fill and math.abs(uf.name.textG - name) < .01,
            ("%s: fill %s, name %.2f"):format(message, tostring(visual.fill.color), uf.name.textG))
    end
    for _, plate in ipairs(plates) do
        plate.UnitFrame.name.GetText, plate.UnitFrame.name.SetText = function() return "Mob" end, Nothing
    end
    S.Apply = function() applies = applies + 1 end
    module.context.Coalesce = function(_, _, run)
        return { Cancel = Nothing, Request = function() jobs[run] = true end }
    end
    local apply = private.Layout.Apply
    private.Layout.Apply = function(...) paints = paints + 1 return apply(...) end
    for _, forever in ipairs({ false, true }) do
        NS.Client.isForever = forever
        MSUF_DB = { bars = {}, general = { npcColorMode = "type" }, npcColors = { npcMelee = { 1, .4, 1 }, npcRegular = { 0, .6, 0 } } }
        MSUF_NS = { PublicGlobals = { MSUF_RefreshAllFrameColors = Nothing }, Public = { Colors = { GetNPCColor = Pick } } }
        hooksecurefunc = function(owner, key, callback)
            if owner ~= MSUF_NS.PublicGlobals then return end
            local original = owner[key]
            owner[key] = function(...) original(...) callback(...) end
        end
        for _, file in ipairs({ "HostBridge", "HostBridgeRuntime", "HostBridgeBars", "NameplateHostSettings" }) do
            assert(loadfile(root .. "/MSUF_Suite/Core/" .. file .. ".lua"))("MSUF_Suite", NS)
        end
        NS.HostBridge.ObserveSharedCastbarStyle, NS.HostBridge.NameFormatter = nil, function() return hostText end
        NS.Client.SupportsEvent = function() return false end
        instance, grouped, tank, mob.classification = "none", false, false, "normal"
        mob.lead, mob.threat = nil, nil
        module.config = {}
        for key, value in pairs(config) do module.config[key] = value end
        for _, scope in ipairs(NS.NameplateKinds.List) do
            module.config[NS.NameplateKinds.Key(scope, "barsOverride")] = true
        end
        for _, scope in ipairs({ "enemy", "neutral" }) do
            module.config[NS.NameplateKinds.Key(scope, "enemyUnitFrameColors")] = true
        end
        module.active = true
        module:Enable()
        Shows("009900", .6, "the shared regular color")
        assert(Host(Nothing) == 0, "an unchanged NPC palette repainted the plates")
        assert(Host(function(_, colors) colors.npcRegular = { 0, .2, 0 } end) == #plates, "a changed NPC color did not repaint each plate once")
        Shows("003300", .2, "a changed NPC color")
        assert(Host(Nothing) == 0, "the same NPC palette repainted the plates again")
        assert(Host(function(general) general.npcColorMode = "reaction" end) == #plates)
        Shows("cc3333", 1, "reaction colors")
        assert(Host(function(general) general.npcNameRed = true end) == #plates)
        Shows("cc3333", .2, "red NPC names")
        module.config[NS.NameplateKinds.Key("enemy", "enemyUnitFrameColors")] = false
        module.config[NS.NameplateKinds.Key("neutral", "enemyUnitFrameColors")] = false
        module:Refresh()
        assert(Host(function(_, colors) colors.enemy = { 0, 0, 0 } end) == 0, "plates with their own type colors followed MSUF")
        -- Enemies shown by name only in their type color wear the same palette without role colors, in every look.
        local function Setup(look, nameOnly, typeColor, shared)
            for _, scope in ipairs(NS.NameplateKinds.List) do module.config[scope .. "Look"] = look end
            for _, scope in ipairs({ "enemy", "neutral" }) do
                module.config[NS.NameplateKinds.Key(scope, "enemyRoleColors")] = false
                module.config[NS.NameplateKinds.Key(scope, "enemyUnitFrameColors")] = shared
            end
            module.config.enemyPlateNameOnly, module.config.enemyPlateNameTypeColor = nameOnly, typeColor
            module:Refresh()
        end
        local green = 0
        local function Change(_, colors)
            green = green + .1
            colors.npcMelee, colors.npcRegular = { 0, green, 0 }, { 0, green, 0 }
        end
        -- RGB of this fixture answers a hex color in the red channel; a live color keeps its own green.
        local function Follows(message, hex)
            local painted = Host(Change)
            local got, want = hex and uf.name.textR or uf.name.textG, hex and ("00%02x00"):format(math.floor(green * 255 + .5)) or green
            assert(painted == #plates and got == want, ("%s: %d paints, NPC color %s instead of %s"):format(message, painted, tostring(got), want))
            assert(Host(Nothing) == 0, message .. " repainted for an unchanged palette")
        end
        MSUF_DB.general.npcColorMode, MSUF_DB.general.npcNameRed = "type", nil
        for _, look in ipairs({ 1, 2 }) do
            Setup(look, true, true, true)
            assert(private.FriendlyNames.IsNameOnly(uf))
            Follows("a name-only enemy in look " .. look, true)
        end
        for title, case in pairs({ ["the type color"] = { false, true }, sharing = { true, false } }) do
            Setup(1, true, case[1], case[2])
            assert(Host(Change) == 0, "name-only enemies without " .. title .. " repainted for MSUF's palette")
        end
        -- MSUF's own nameplate text colors the names of ordinary plates, also without any NPC color of the Suite.
        hostText = { version = 1, Format = function(_, value) return value end, Nameplates = function(out)
            out.font, out.fontFlags, out.fontSize, out.nameFontSize, out.fontShadow = "host", "", 12, 12, false
            out.fontShadowAlpha, out.fontShadowX, out.fontShadowY, out.nameFormat, out.nameShortenMax = 1, 1, -1, "FULL", 12
            out.textColor, out.text = { r = 1, g = 1, b = 1, a = 1 }, {}
            return out
        end, NameColor = function()
            local r, g, b = Pick("npcRegular")
            return r, g, b, 1
        end }
        for _, look in ipairs({ 4, 2 }) do
            Setup(look, false, false, false)
            assert(not private.FriendlyNames.IsNameOnly(uf))
            Follows("MSUF's name text in look " .. look)
        end
        hostText = nil
        module:Disable()
    end
    NS.HostBridge, MSUF_DB, MSUF_NS, hooksecurefunc, module.context.Coalesce = bridge, database, namespace, hook, coalesce
    private.Layout.Apply, S.Apply, module.config = apply, nil, config
    instance, grouped, tank, mob.classification, mob.lead, mob.threat = oldInstance, true, true, "elite", 3, 3
end
-- The native driver can handle the raw event after the Suite, including at
-- the upper end of Forever's public token pool. No targeting or retry fires.
do
    local friend, token = units.nameplate3, "nameplate150"
    local uf = friend.plate.UnitFrame
    units[token], friend.nextFrame = friend, uf
    NamePlateDriverFrame = {
        OnNamePlateAdded = function(_, unit)
            local data = units[unit]
            local frame = data.nextFrame
            data.plate.UnitFrame, data.plate.unitToken, frame.unit = frame, unit, unit
        end,
        OnNamePlateRemoved = function(_, unit)
            local plate = units[unit].plate
            plate.UnitFrame.unit = nil
            plate.UnitFrame, plate.unitToken = nil, nil
        end,
    }
    local postEvent, dispatches = nil, 0
    function NamePlateDriverFrame:HookScript(script, fn)
        assert(script == "OnEvent" and not postEvent)
        postEvent = fn
    end
    S.NameplateUnit = { nameplate3 = true, [token] = true }
    S.Dispatch = function(fn, ...)
        dispatches = dispatches + 1
        return fn(...)
    end
    -- Blizzard has a UnitName by the end of SetUnit, but its last text
    -- update can still have left an empty or hidden label.
    local resolved = "Stehender Spieler"
    friend.resolvedName = resolved
    local function GetText(label) return label.value end
    local function ShowName() return true end
    uf.name.GetText, uf.ShouldShowName = GetText, ShowName
    UnitName = function(unit) return units[unit] and units[unit].resolvedName end
    securecallfunction = function(fn, ...) return fn(...) end
    CompactUnitFrame_UpdateName = function(frame)
        frame.name.value = UnitName(frame.unit)
        frame.name:Show()
    end
    module.config.friendlyNamesOnly = 2
    events = {}
    module.active = true
    module:Enable()
    local function NativeEvent(event, method, unit)
        if events[event] then events[event](module, event, unit) end
        NamePlateDriverFrame[method](NamePlateDriverFrame, unit)
        if postEvent then postEvent(NamePlateDriverFrame, event, unit) end
    end
    NativeEvent("NAME_PLATE_UNIT_REMOVED", "OnNamePlateRemoved", "nameplate3")
    for i = 1, 2 do
        uf.name.value = nil
        uf.name:Hide()
        NativeEvent("NAME_PLATE_UNIT_ADDED", "OnNamePlateAdded", token)
        assert(module.activeUnits[token] == uf and private.UnitKinds[uf] == "friendlyPlayer"
            and uf.name:IsShown() and uf.name.value == resolved,
            "late-bound friendly player stayed unnamed while stationary")
        local before = dispatches
        postEvent(NamePlateDriverFrame, "FORBIDDEN_NAME_PLATE_UNIT_REMOVED", token)
        postEvent(NamePlateDriverFrame, "NAME_PLATE_UNIT_REMOVED", "target")
        postEvent(NamePlateDriverFrame, "NAME_PLATE_UNIT_ADDED", secret)
        assert(module.activeUnits[token] == uf and before == dispatches,
            "a forbidden event, secret or alias touched the public binding")
        NativeEvent("NAME_PLATE_UNIT_REMOVED", "OnNamePlateRemoved", token)
        assert(not module.activeUnits[token], "released friendly player kept its binding")
    end
    assert(dispatches == 5, "the driver did not isolate exactly one callback per public plate event")
    local crowd, frames = {}, {}
    for i = 21, 150 do
        local unit = "nameplate" .. i
        local frame = NewUnitFrame(true, false)
        frame.name.GetText, frame.ShouldShowName = GetText, ShowName
        crowd[#crowd + 1], frames[#frames + 1] = unit, frame
        units[unit] = { plate = {}, level = 90, friendly = true, classification = "normal" }
        S.NameplateUnit[unit] = true
    end
    local getPlates = C_NamePlate.GetNamePlates
    C_NamePlate.GetNamePlates = function() error("one crowded plate enumerated its neighbors") end
    for pass = 1, 2 do
        for index, unit in ipairs(crowd) do
            local frame = frames[(index - 1 + (pass - 1) * 37) % #frames + 1]
            units[unit].nextFrame, units[unit].resolvedName = frame, unit .. "-" .. pass
            frame.name.value = nil
            frame.name:Hide()
            NativeEvent("NAME_PLATE_UNIT_ADDED", "OnNamePlateAdded", unit)
        end
        for _, unit in ipairs(crowd) do
            local frame = units[unit].nextFrame
            assert(module.activeUnits[unit] == frame and frame.name:IsShown()
                and frame.name.value == units[unit].resolvedName, "missing or stale crowded friendly name: " .. unit)
        end
        for index = #crowd, 1, -1 do
            local unit = crowd[index]
            NativeEvent("NAME_PLATE_UNIT_REMOVED", "OnNamePlateRemoved", unit)
            assert(not module.activeUnits[unit], "crowded release retained the prior occupant")
        end
    end
    C_NamePlate.GetNamePlates = getPlates
    assert(dispatches == 5 + 4 * #crowd, "crowded native events dispatched more than once")
    module:Disable()
end
assert(guidReads == 0, "context refresh read group GUIDs")
-- Native threat level 2 may receive its own color; the default keeps the
-- combined warning and restricted threat still falls through to NPC type.
module.config.enemyOtherTankEnabled = false
NS.NameplateKinds.Resolve(module.config)
private.Roles.Configure(module.config)
local facts = { eligible = true, rest = "Melee" }
local frame = plates[1].UnitFrame
units.nameplate1.lead = 2
assert(private.Roles.Get(facts, "nameplate1", frame) == "ThreatWarning")
module.config.enemyThreatTransitionEnabled = true
NS.NameplateKinds.Resolve(module.config)
assert(private.Roles.Get(facts, "nameplate1", frame) == "ThreatTransition")
units.nameplate1.lead = 1
assert(private.Roles.Get(facts, "nameplate1", frame) == "ThreatWarning")
units.nameplate1.lead = 3
assert(private.Roles.Get(facts, "nameplate1", frame) == "ThreatLost")
units.nameplate1.lead = secret
assert(private.Roles.Get(facts, "nameplate1", frame) == "Melee")
print("Suite nameplates: combat roster/role/spec replay matches full paints with zero presentation calls on Retail/Forever")
