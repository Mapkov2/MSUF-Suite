local _, private = ...
local NS, S = private.NS, private.Suite
local IsSecret = NS.IsSecret or function(value) return not S.Public(value) end
local Mode, Key, RoleKey = private.Mode, private.Key, private.RoleKey
local LOOK_BLIZZARD = Mode.LOOK_BLIZZARD
local Style, Kinds = NS.NameplateStyle, NS.NameplateKinds
local Gradient = Style.Gradient
local Views, Side = Kinds.Views, Kinds.Side
-- By plate type: the border size and the health gradient plan of its plates.
local outlineSizes, gradients = {}, {}
local Layout, Roles, Text, Power, Threat = private.Layout, private.Roles, private.Text, private.Power, private.Threat
local Level, CastTime, CVars, Auras, Status = private.Level, private.CastTime, private.CVars, private.Auras, private.Status
local KickReady, Selection, AuraColors = private.KickReady, private.Selection, private.AuraColors
local Decor, Mouseover, Names = private.Decor, private.Mouseover, private.FriendlyNames
local FilterFriendlyName, RestoreFriendlyName = Names.Filter, Names.Restore
local PaintPlain, RestorePlain, plain = Names.PaintPlain, Names.RestorePlain, Names.plain
local NameText, AuraDisplay, Extensions = private.NameText, private.AuraDisplay, private.Extensions
local Textures, Listeners = private.Textures, private.SkinListeners
local CoverPlate, coveredHooks, plateHooks = Listeners.CoverPlate, Listeners.coveredHooks, Listeners.plateHooks
local IN_COMBAT = { inCombat = true }
local NO_SETTINGS = {}
local M = {
    visuals = setmetatable({}, { __mode = "k" }),
    roles = setmetatable({}, { __mode = "k" }),
    facts = setmetatable({}, { __mode = "k" }),
    units = setmetatable({}, { __mode = "k" }),
    activeUnits = {},
    auraHooks = setmetatable({}, { __mode = "k" }),
    auraButtons = setmetatable({}, { __mode = "k" }),
    friendlyNames = setmetatable({}, { __mode = "k" }),
    castTimes = setmetatable({}, { __mode = "k" }),
    kicks = setmetatable({}, { __mode = "k" }),
    levelLabels = setmetatable({}, { __mode = "k" }),
    nativeLevelAlphas = setmetatable({}, { __mode = "k" }),
    -- By plate type (Refresh): the bar settings, the castbar style and the target marker settings of its plates.
    barSettings = {},
    castbarStyle = {},
    targetConfig = {},
    -- Unit frames whose plate a write held back (Layout, Level, CastTime,
    -- Auras): the end of combat applies those plates again.
    pendingPlates = setmetatable({}, { __mode = "k" }),
}

local Safe, RestorePlateFonts, Visual, ShowVisual, HideVisual, Facts, SetRole = private.BindPlateVisualState(M)

local Prefix, PlateScope = private.PlatePrefix, private.PlateScope
local UnitKinds, UnitKind = private.UnitKinds, NS.NameplateExtensions.UnitKind
local scopes, suppressed = private.SkinScopes, private.SkinScopes.suppressed
local scopedSkins, ApplyAuras = false, Auras.Apply
local PaintHealth, PaintTarget, PaintFonts = private.HealthAppearance.Bind(M, ShowVisual, outlineSizes, Safe)

-- The plate's type and whether the skin styles it (its look is not Blizzard's and its side is switched on).
local function PlateStyling(uf)
    local scope = PlateScope(uf)
    if not scope then return end
    local config, prefix = Views[scope], Side[scope]
    return scope, config.look ~= LOOK_BLIZZARD and config[prefix]
end

local function Paint(uf)
    if not M.active or not Safe(uf) then return end
    if UnitKinds[uf] == "friendlyPlayer" and PaintPlain(uf, true) then return end
    plain[uf] = nil
    local healthBars, castBars = uf.HealthBarsContainer, uf.CastBarsContainer
    local health = healthBars and healthBars.healthBar
    if not Safe(health) then return end
    local cast = castBars and castBars.castBar
    local scope = PlateScope(uf)
    local config, prefix = scope and Views[scope] or M.config, scope and Side[scope]
    local unit, kind = M.units[health], UnitKinds[uf]
    local onlyName, paintPlayerName
    if Names.nameOnlyEnabled then
        local facts = M.facts[health]
        local barHex = config.look ~= LOOK_BLIZZARD and prefix and config[prefix]
            and private.HealthAppearance.RoleFillColor(health, config, prefix) or nil
        onlyName, paintPlayerName = Names.ApplyNameOnly(uf, unit, facts and facts.kind, barHex, kind)
        if onlyName and not IsSecret(uf.isTarget) and uf.isTarget == true then M.nameOnlyTargetUF = uf end
    end
    if Names.npcHealthBars[uf] or (kind == "neutralNpc" or kind == "friendlyNpc")
        and not IsSecret(uf.showOnlyName) and uf.showOnlyName == true then
        Names.SyncNPCHealth(uf, kind, onlyName)
    end
    CastTime.Paint(cast, prefix, unit, uf, config, scope)
    if KickReady.inUse ~= false then KickReady.Paint(cast, prefix, unit, config, scope) end
    if Threat.inUse ~= false then Threat.Apply(uf, config, unit, health, onlyName) end
    if prefix == "friendly" and Mode.GROUP_NAMES[M.config.friendlyNamesOnly] or M.friendlyNames[uf.name] ~= nil then
        FilterFriendlyName(uf, prefix)
    end
    if Status.Paint then Status.Paint(uf, prefix, unit) end
    if onlyName then Level.Hide(uf) else Level.Paint(uf, prefix, unit, config) end
    Layout.Apply(uf, prefix, scope)
    if Auras.gridsInUse then Auras.SyncGrid(uf, scope) end
    if Power.enemyEnabled then Power.ApplyEnemy(uf, health, prefix, unit, nil, scope) end
    local styled = prefix and config.look ~= LOOK_BLIZZARD and config[prefix] == true
    local outline, borderSize, borderColor
    if not styled or onlyName then
        if M.targetUF == uf then M.targetUF = nil end
        HideVisual(M.visuals[health])
        if styled or Text.sharedBy[scope] and config[prefix] then
            PaintFonts(uf, health, cast, scope)
        else
            RestorePlateFonts(uf, health, cast)
        end
    else
        local visual = Visual(health, uf)
        outline = visual
        borderSize, borderColor = PaintHealth(uf, health, visual, scope)
        local gradient = gradients[scope]
        if gradient or visual.gradient then Gradient.PaintHealth(health, visual, gradient, uf, M.pendingPlates) end
        PaintTarget(uf, health, visual, scope)
        PaintFonts(uf, health, cast, scope)
    end
    if Mouseover.textInUse then Mouseover.Apply(uf, health, prefix, styled) end
    if Selection.inUse then
        Selection.Apply(health, styled == true and not onlyName, uf, scope, outline, borderSize, borderColor)
    end
    if Decor.inUse and not onlyName then Decor.Paint(uf, health, cast, scope, unit) elseif onlyName then Decor.Restore(health) end
    -- DoT colors are applied after the role tint.
    if AuraColors.inUse ~= false then AuraColors.Apply(uf, unit, prefix == "enemy" and not onlyName, scope) end
    if NameText.inUse then NameText.Apply(uf, prefix, unit, kind, scope) end
    if M.extras then private.EasyFeatures.Paint(uf, health, cast, prefix, unit, styled and not onlyName, M.roles[health]) end
    if AuraDisplay.inUse ~= false then
        if onlyName then AuraDisplay.Restore(uf) else AuraDisplay.Apply(uf, unit, prefix == "enemy", scope) end
    end
    if Extensions.inUse then Extensions.Apply(uf, health, cast, prefix, unit, styled) end
    if paintPlayerName then Names.PaintNameOnly(uf) end
end

local PaintPlate = Paint
local function PaintTexturedPlate(uf)
    if not (UnitKinds[uf] == "friendlyPlayer" and PaintPlain(uf)) then Textures.Paint(uf, PaintPlate) end
end
local function PaintFocusAdded(uf)
    if not (UnitKinds[uf] == "friendlyPlayer" and PaintPlain(uf)) then Textures.PaintAdded(uf, PaintPlate) end
end
local PaintAdded = PaintPlate
local function RestorePlate(uf, keepUnit, recycled)
    if Auras.gridsInUse then Auras.ReleaseGrid(uf, recycled) end
    if plain[uf] then return RestorePlain(uf, keepUnit, recycled) end
    if Names.npcHealthBars[uf] then Names.SyncNPCHealth(uf) end
    if not keepUnit then UnitKinds[uf] = nil end
    Names.RestoreNameOnly(uf)
    if M.extras then private.EasyFeatures.Restore(uf, not keepUnit) end
    if Textures.inUse then Textures.Restore(uf, recycled) end
    if Power.enemyEnabled then Power.RestoreEnemy(uf) end
    if keepUnit then NameText.Suspend(uf) else NameText.Release(uf) end
    if AuraDisplay.inUse ~= false then AuraDisplay.Restore(uf) end
    if Extensions.inUse then Extensions.Restore(uf, true) end
    if AuraColors.inUse ~= false then AuraColors.Restore(uf) end
    if Threat.inUse ~= false then Threat.Restore(uf) end
    Mouseover.Restore(uf)
    if uf.name and M.friendlyNames[uf.name] ~= nil then RestoreFriendlyName(uf.name, uf) end
    Level.PaintNative(uf, nil)
    Level.Hide(uf)
    if Status.Restore then Status.Restore(uf) end
    Layout.Restore(uf, recycled)
    local cast = uf.CastBarsContainer and uf.CastBarsContainer.castBar
    if cast and M.castTimes[cast] then CastTime.Restore(cast) end
    if cast and M.kicks[cast] then KickReady.Restore(cast) end
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    if not Safe(health) then return Text.CancelHealth(health) end
    Decor.Restore(health)
    M.roles[health] = nil
    if not keepUnit then M.units[health] = nil end
    if M.facts[health] then Facts(health) end
    HideVisual(M.visuals[health])
    Selection.Restore(health)
    RestorePlateFonts(uf, health, cast)
    plain[uf] = not M.pendingPlates[uf] or nil -- a held-back write is retried by the next restore
end

local SuppressSkin = scopes.Bind(M, RestorePlate)

local function ApplyPlate(plate)
    if not Safe(plate) or not Safe(plate.UnitFrame) then return end
    local uf, unit = plate.UnitFrame, plate.unitToken
    if coveredHooks[uf] ~= #plateHooks then CoverPlate(uf) end
    if not M.active then
        RestorePlate(uf)
        return
    end
    if not IsSecret(unit) and type(unit) == "string" then
        M.activeUnits[unit] = uf
        SetRole(uf, unit)
    else
        UnitKinds[uf] = nil
        local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
        if Safe(health) then M.roles[health], M.units[health] = nil, nil end
    end
    Paint(uf)
    if uf.optionTable and Names.repairKinds[UnitKinds[uf]] then Names.RepairMissing(uf, unit) end
    if not plain[uf] then ApplyAuras(uf) end
end

local function EachPlate(callback)
    local plates = C_NamePlate.GetNamePlates()
    if not S.Public(plates) or not plates then return end
    for i = 1, #plates do callback(plates[i]) end
end

-- A roster burst can reach every plate. Update the changed role, reminder and name filter together.
local function RefreshActive(self, contextOnly, auraColors)
    for unit, uf in pairs(self.activeUnits) do
        if Safe(uf) then
            SetRole(uf, unit)
            local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
            if contextOnly and Safe(health) and not (scopedSkins and not scopes.Allowed(uf, unit) or suppressed[uf]) then
                local scope, styled = PlateStyling(uf)
                local prefix = scope and Side[scope]
                local visual = health and self.visuals[health]
                if plain[uf] then
                    Names.Filter(uf, prefix) -- a names-only player: only the group filter can change
                elseif Names.nameOnlyEnabled and Names.IsNameOnly(uf) or styled and not visual then
                    Paint(uf)
                else
                    FilterFriendlyName(uf, prefix)
                    if styled then PaintHealth(uf, health, visual, scope) end
                    if Extensions.inUse then Extensions.RefreshRole(uf) end
                    if styled and self.extras then private.EasyFeatures.Role(uf, self.roles[health]) end
                    if auraColors then AuraColors.Apply(uf, unit, prefix == "enemy") end
                end
            elseif not contextOnly or Safe(health) then
                Paint(uf)
            end
        end
    end
    if Roles.learnedLieutenant then
        Roles.learnedLieutenant = false
        RefreshActive(self, contextOnly)
    end
end

-- A lieutenant level seen for the first time in this context can make the
-- plates classified before it bosses: those are classified once more.
local function AfterClassify(self)
    if not Roles.learnedLieutenant then return end
    Roles.learnedLieutenant = false
    RefreshActive(self, true)
end

local ClearQuest, BeginName = Roles.ClearQuest, NameText.Begin
local function OnAdded(self, _, unit)
    if IsSecret(unit) or type(unit) ~= "string" then return end
    ClearQuest(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    local uf = Safe(plate) and plate.UnitFrame
    if not Safe(uf) then return end
    if coveredHooks[uf] ~= #plateHooks then CoverPlate(uf) end
    self.activeUnits[unit] = uf
    BeginName(uf)
    SetRole(uf, unit)
    if self.extras then private.EasyFeatures.Added() end
    PaintAdded(uf)
    if uf.optionTable and Names.repairKinds[UnitKinds[uf]] then Names.RepairMissing(uf, unit) end
    if not plain[uf] then
        if Mouseover.listening then Mouseover.SyncUnit(uf) end
        ApplyAuras(uf)
    end
    if Roles.learnedLieutenant then AfterClassify(self) end
end

local function OnRemoved(self, _, unit)
    if IsSecret(unit) or type(unit) ~= "string" then return end
    local uf = self.activeUnits[unit]
    self.activeUnits[unit] = nil
    Roles.ClearQuest(unit)
    if self.targetUF == uf then self.targetUF = nil end
    if self.nameOnlyTargetUF == uf then self.nameOnlyTargetUF = nil end
    if self.focusUF == uf then self.focusUF = nil end
    if uf then
        suppressed[uf] = nil
        scopes.RestoreVisibility(uf)
        -- ClearUnit runs before the driver releases the pooled frame. If
        -- the frame still has a unit, perform the full visible rollback.
        local nativeUnit = Safe(uf) and uf.unit
        RestorePlate(uf, nil, not IsSecret(nativeUnit) and nativeUnit == nil)
    end
end

local function RefreshRole(uf, nameOnly)
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    local scope, styled = PlateStyling(uf)
    if plain[uf] or not Safe(health) or scopedSkins and suppressed[uf] then return Paint(uf) end
    if not styled and not nameOnly then return Paint(uf) end
    if Names.nameOnlyEnabled then
        local facts = M.facts[health]
        local fill = styled and private.HealthAppearance.RoleFillColor(health, Views[scope], Side[scope]) or nil
        if Names.RefreshRole(uf, facts and facts.kind, fill) then return end
    end
    local visual = M.visuals[health]
    if not visual then return Paint(uf) end
    PaintHealth(uf, health, visual, scope)
    if M.extras then private.EasyFeatures.Role(uf, M.roles[health]) end
end

-- Selection or combat can reveal a bar before UNIT_FLAGS, with the pointer still in place.
local function PaintAndSyncMouseover(uf)
    Paint(uf)
    if Mouseover.listening then Mouseover.SyncUnit(uf) end
end
local function RefreshTarget(uf, selectionChanged, selectedUnit)
    if not Safe(uf) then return end
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    local unit = health and M.units[health]
    if unit then
        local kind = UnitKind(uf, unit, selectedUnit)
        if kind ~= UnitKinds[uf] or Names.nameOnlyEnabled and Names.NeutralDisplayChanged(uf, unit, kind) then
            SetRole(uf, unit, kind)
            PaintAndSyncMouseover(uf)
            if selectionChanged and Names.IsNameOnly(uf) then Names.PaintNameOnly(uf, true) end
            return Names.IsNameOnly(uf)
        end
    end
    if plain[uf] or scopedSkins and suppressed[uf] then return end
    if Names.nameOnlyEnabled and Names.IsNameOnly(uf) then
        Names.PaintNameOnly(uf, selectionChanged)
        return true
    end
    local scope, styled = PlateStyling(uf)
    local visual = health and M.visuals[health]
    if not Safe(health) or not styled then return end
    if not visual then
        Paint(uf)
        return
    end
    PaintTarget(uf, health, visual, scope)
    if Decor.inUse then
        Decor.Paint(uf, health, uf.CastBarsContainer and uf.CastBarsContainer.castBar, scope, M.units[health])
    end
end

local function CancelQuestRefresh(module) module.questJob:Cancel() end

-- Recheck only quest-dependent plates. Keep classification and markers cached.
local function RefreshQuests(module)
    for unit, uf in pairs(module.activeUnits) do
        local health = Safe(uf) and uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
        local facts = health and module.facts[health]
        if facts and facts.wantsQuest then
            local before, role = facts.quest, module.roles[health]
            facts.quest = Roles.Quest(unit)
            if facts.colored then
                Roles.Base(facts, unit, uf, UnitKinds[uf])
                module.roles[health] = Roles.Get(facts, unit, uf)
            end
            if before ~= facts.quest or role ~= module.roles[health] then RefreshRole(uf) end
        end
    end
end

local QUEST_DELAY = 1
local function QuestPass(module) if not Roles.inInstance then RefreshQuests(module) end end

local function OnQuestLogChanged(module)
    if Extensions.usesQuestText then Extensions.OnQuestMetadata() end
    if module.usesQuests or Extensions.usesQuestText then Roles.ClearQuest() end
    if not module.usesQuests then return end
    if not Roles.inInstance and next(module.activeUnits) then module.questJob:Request() end
end

local function OnTargetChanged(self)
    if self.extras then private.EasyFeatures.Selection("target") end
    Extensions.OnSelection("target")
    local previous = self.nameOnlyTargetUF or self.targetUF
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    local current = Safe(plate) and plate.UnitFrame
    if Safe(current) then
        local health = current.HealthBarsContainer and current.HealthBarsContainer.healthBar
        local unit = current.unit
        if not IsSecret(unit) and type(unit) == "string" and Safe(health)
            and (self.activeUnits[unit] ~= current or self.units[health] ~= unit)
            and unit:match("^nameplate%d+$") and not IsSecret(plate.unitToken) and plate.unitToken == unit then
            -- The native driver acquires its pooled UnitFrame in the same
            -- event as OnAdded. The selected frame can now be fully bound.
            local prior = self.units[health]
            if prior and prior ~= unit and self.activeUnits[prior] == current then OnRemoved(self, nil, prior) end
            local displaced = self.activeUnits[unit]
            if displaced and displaced ~= current then
                if previous == displaced then previous = nil end
                local oldHealth = Safe(displaced) and displaced.HealthBarsContainer and displaced.HealthBarsContainer.healthBar
                if oldHealth and self.units[oldHealth] == unit then OnRemoved(self, nil, unit) end
            end
            OnAdded(self, nil, unit)
        end
    end
    if AuraDisplay.inUse ~= false then AuraDisplay.TargetChanged(current) end
    if Decor.inUse then Decor.TargetChanged(current) end
    if Mouseover.listening then Mouseover.TargetChanged(current) end
    if previous and previous ~= current then RefreshTarget(previous, true) end
    self.nameOnlyTargetUF = current and RefreshTarget(current, true, "target") and current or nil
end
-- Faction repaints the plate, flags refresh the base role and threat checks only threat rules.
local FACT_EVENTS = { UNIT_LEVEL = true, UNIT_CLASSIFICATION_CHANGED = true, UNIT_DISPLAYPOWER = true }

local function OnUnitChanged(module, event, unit)
    if IsSecret(unit) or type(unit) ~= "string" then return end
    local uf = module.activeUnits[unit]
    if not uf then return end
    if Extensions.inUse then Extensions.OnUnit(module, event, unit) end
    if not Safe(uf) then return end
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    if not Safe(health) then return end
    if plain[uf] then -- a names-only player (Names.PaintPlain): like Blizzard, only a faction change (a duel) repaints it
        if event == "UNIT_FACTION" then
            local kind = UnitKind(uf, unit)
            if kind ~= UnitKinds[uf] then
                SetRole(uf, unit, kind)
                PaintAndSyncMouseover(uf)
            end
        end
        return uf, health
    end
    local facts = module.facts[health]
    if facts and (event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_THREAT_LIST_UPDATE" and not Names.neutralSplit) then
        if facts.colored then
            local role = Roles.Get(facts, unit, uf)
            if module.roles[health] ~= role then
                module.roles[health] = role
                RefreshRole(uf)
            elseif not module.visuals[health] and not Names.IsNameOnly(uf) then
                RefreshRole(uf)
            end
        end
        return uf, health
    end
    local kind = event == "UNIT_FLAGS" and UnitKind(uf, unit) or nil
    if event == "UNIT_FACTION" or not facts or event == "UNIT_FLAGS" and kind ~= UnitKinds[uf]
        or Names.neutralSplit and (event == "UNIT_FLAGS" or event == "UNIT_THREAT_LIST_UPDATE")
        and Names.NeutralDisplayChanged(uf, unit, kind or UnitKinds[uf]) then
        SetRole(uf, unit, kind)
        PaintAndSyncMouseover(uf)
        return uf, health
    end
    local role, markersChanged, typeChanged = module.roles[health]
    if FACT_EVENTS[event] then
        local marker, quest, typeRole = facts.marker, facts.quest, facts.kind
        if event == "UNIT_DISPLAYPOWER" and Power.enemyEnabled then Power.EnemyResourceChanged(uf, unit) end
        SetRole(uf, unit)
        AfterClassify(module)
        if Extensions.inUse then Extensions.RefreshRole(uf) end
        if event ~= "UNIT_DISPLAYPOWER" then -- level or classification: the number and its elite ring
            if Names.IsNameOnly(uf) then Level.Hide(uf) else Level.Paint(uf, Prefix(uf), unit) end
            if event == "UNIT_CLASSIFICATION_CHANGED" and Extensions.inUse then Extensions.RefreshMarkers(module, event, unit) end
            if M.targetUF == uf then RefreshTarget(uf) end -- the target arrows keep clear of a level badge that came or went
        end
        markersChanged = marker ~= facts.marker or quest ~= facts.quest
        typeChanged = typeRole ~= facts.kind
    elseif facts.colored then
        if event == "UNIT_FLAGS" then Roles.Base(facts, unit, uf, kind) end
        module.roles[health] = Roles.Get(facts, unit, uf)
    end
    if role ~= module.roles[health] or markersChanged then RefreshRole(uf)
    elseif typeChanged and Names.typeColorInUse and Names.NameOnlyScope(uf) == "enemy" then
        RefreshRole(uf, true)
    elseif not module.visuals[health] and (typeChanged or select(2, PlateStyling(uf))) then
        RefreshRole(uf)
    end
    return uf, health
end

local function OnScopedUnitChanged(module, event, unit)
    if IsSecret(unit) or type(unit) ~= "string" then return end
    local uf = module.activeUnits[unit]
    if not Safe(uf) then return end
    if event == "UNIT_FACTION" or event == "UNIT_FLAGS" then
        local kind = UnitKind(uf, unit)
        if kind ~= UnitKinds[uf] then
            SetRole(uf, unit, kind)
            PaintAndSyncMouseover(uf)
            return uf
        end
    end
    local kind = UnitKinds[uf]
    if suppressed[uf] then
        if kind and kind ~= "neutralNpc" and not module.pendingPlates[uf] then return end
        if not scopes.Allowed(uf, unit) then return SuppressSkin(uf) end
        SetRole(uf, unit)
        PaintAndSyncMouseover(uf)
        return uf
    end
    if (not kind or kind == "neutralNpc") and not scopes.Allowed(uf, unit) then return SuppressSkin(uf) end
    return OnUnitChanged(module, event, unit)
end

local function RepaintAuraColors(module, onlyDisplay)
    for unit, uf in pairs(module.activeUnits) do
        if (not onlyDisplay or onlyDisplay[uf]) and not (suppressed[uf] or plain[uf])
            and not (Names.nameOnlyEnabled and Names.IsNameOnly(uf)) then
            local scope = PlateScope(uf)
            local enemy = scope and Side[scope] == "enemy"
            if not onlyDisplay then AuraColors.Apply(uf, unit, enemy, scope) end
            AuraDisplay.Apply(uf, unit, enemy, scope)
        end
    end
end

local function RefreshRosterInInstance(module)
    local checkTanks = Roles.otherTanks ~= nil
    local checkNames = Mode.GROUP_NAMES[module.config.friendlyNamesOnly] or next(module.friendlyNames) ~= nil
    if not checkTanks and not checkNames then return end
    for unit, uf in pairs(module.activeUnits) do
        if Safe(uf) and not suppressed[uf] then
            if checkNames then FilterFriendlyName(uf, Prefix(uf)) end
            if checkTanks and not plain[uf] then
                local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
                local facts = Safe(health) and module.facts[health]
                if facts and facts.colored then
                    local role = Roles.Get(facts, unit, uf)
                    if module.roles[health] ~= role then module.roles[health] = role RefreshRole(uf) end
                end
            end
        end
    end
end

local FULL_CONTEXT = { PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true, PLAYER_LEVEL_CHANGED = true, ZONE_CHANGED = true }
local function OnContextChanged(module, event)
    if event == "PLAYER_SPECIALIZATION_CHANGED" then
        AuraColors.Configure(module.config, true)
        AuraDisplay.Configure(module.config, true)
    end
    local changed = Roles.RefreshContext(event)
    Extensions.OnContext(changed, event)
    if event == "ZONE_CHANGED" and not changed then return end
    if not changed and Roles.inInstance and (event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED") then
        return RefreshRosterInInstance(module)
    end
    CancelQuestRefresh(module)
    NameText.OnRestrictionChanged()
    Roles.ClearQuest()
    RefreshActive(module, not FULL_CONTEXT[event], event == "PLAYER_SPECIALIZATION_CHANGED")
    if event == "PLAYER_SPECIALIZATION_CHANGED" then CastTime.Repaint() end
end

local function OnPlayerAuras(module, event)
    local tank = PlayerUtil.IsPlayerEffectivelyTank()
    if not IsSecret(tank) and (tank == true) ~= Roles.tank then OnContextChanged(module, event) end
end

local function OnFocusChanged(module)
    if module.extras then private.EasyFeatures.Selection("focus") end
    Extensions.OnSelection("focus")
    local plate = C_NamePlate.GetNamePlateForUnit("focus")
    local current = Safe(plate) and plate.UnitFrame or nil
    if not Safe(current) then current = nil end
    Textures.RefreshFocus(module, current, SetRole, Mouseover.listening and PaintAndSyncMouseover or Paint)
    module.focusUF = current
end

-- Observe Blizzard's font reset. Never call frame setup ourselves.
local function OnFrameOptions(uf)
    if not M.active then return end
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    if not health or not M.units[health] then return end
    local cast = uf.CastBarsContainer and uf.CastBarsContainer.castBar
    Text.Invalidate(uf.name)
    if NameText.inUse then NameText.Invalidate(uf) end
    Text.Invalidate(health.Text)
    Text.Invalidate(health.LeftText)
    Text.Invalidate(health.RightText)
    if cast then
        Text.Invalidate(cast.Text, true)
        Text.Invalidate(cast.CastTargetNameText, true)
    end
    if plain[uf] or Names.neutralSplit and UnitKinds[uf] == "neutralNpc" then return PaintAndSyncMouseover(uf) end
    Paint(uf)
end

local function OnNativeShowOnlyName(uf)
    if not M.active or suppressed[uf] or not Safe(uf) then return end
    if Mouseover.textInUse then Mouseover.SyncPointer(uf) end
    local kind, unit = UnitKinds[uf], uf.unit
    if kind == "friendlyPlayer" then -- names-only came or went: the plain paint or the full one (Names.PaintPlain)
        local only = uf.showOnlyName
        if S.Public(only) and (only == true) ~= (plain[uf] == true) and S.Public(unit) and unit
            and M.activeUnits[unit] == uf then PaintAndSyncMouseover(uf) end
        return
    end
    if not (kind == "neutralNpc" or kind == "friendlyNpc" or Names.npcHealthBars[uf]) then return end
    if S.Public(unit) and unit and M.activeUnits[unit] == uf then Names.SyncNPCHealth(uf, kind, Names.IsNameOnly(uf)) end
end

-- The shown plates whose unit frame a held-back write named (all: every shown plate), in Blizzard's plate order.
-- A held-back hide runs again only without its mark (Modes.lua Suppress). The set empties before the pass, so a
-- write the pass itself has to hold back waits for the next end of combat.
local due = {}
local function ApplyPending(pending, all)
    local plates, count = C_NamePlate.GetNamePlates(), 0
    if S.Public(plates) and plates then
        for i = 1, #plates do
            local plate = plates[i]
            local uf = Safe(plate) and S.Public(plate.UnitFrame) and plate.UnitFrame
            if uf and (all or pending[uf]) then
                if pending[uf] then suppressed[uf] = nil end
                count = count + 1
                due[count] = plate
            end
        end
    end
    for uf in pairs(pending) do pending[uf] = nil end
    for i = 1, count do
        local plate = due[i]
        if not scopedSkins then scopes.RestoreVisibility(plate.UnitFrame) end
        ApplyPlate(plate)
        due[i] = nil
    end
end

local function FinishCombatEnded()
    if not M.active or NS.InCombat() then return end
    Extensions.OnCombatEnded()
    Power.FlushPending()
    Status.Flush()
    AuraDisplay.Resume()
    NS.SyncFriendlyNameplates(M)
    if M.cvarsPending then CVars.Apply(M) end
    NameText.FlushRestores()
    local retryQuests, pending = Roles.RetryQuests(), M.pendingPlates
    if next(pending) then
        ApplyPending(pending, retryQuests)
    elseif retryQuests then
        CancelQuestRefresh(M)
        RefreshActive(M)
    end
    if Mouseover.retry then Mouseover.RetryEffects() end
end
local function OnCombatEnded()
    if NS.IsCombatLocked() then return end
    if NS.InCombat() and NS.CombatGate then return NS.CombatGate.RunOrDefer("nameplates:combat-end", FinishCombatEnded, true) end
    if NS.CombatGate then NS.CombatGate.Cancel("nameplates:combat-end") end
    FinishCombatEnded()
end
local CONTEXT_EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_CHANGED",
    "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_SPECIALIZATION_CHANGED", "ZONE_CHANGED" }
local function Listen(self, event, callback) self.context:Event(event, callback, IN_COMBAT) end
function M:OnAggroTargetChanged(unit) if self.active and Selection.aggroEnabled then Listeners.RefreshAggro(self, unit) end end
M.AggroHighlightSettingChanged = Selection.SharedAggroChanged

local function AuraListeners()
    for _, scope in ipairs(Kinds.List) do
        local view = Views[scope]
        if Kinds.Skinned[scope] and (view.auraColorsEnabled or NS.NameplateAuraDisplay.Active(M.config, scope)) then return true end
    end
    return false
end

function M:Enable()
    self.questJob = self.context:Coalesce(QUEST_DELAY, QuestPass)
    Textures.ObserveHostStyles(self)
    if not self.fontHook then
        self.fontHook = true
        private.HookPlates("ApplyFrameOptions", OnFrameOptions)
        if NamePlateUnitFrameMixin.UpdateShowOnlyName then private.HookPlates("UpdateShowOnlyName", OnNativeShowOnlyName) end
    end
    -- Both clients dispatch the raw plate events to the driver, which
    -- acquires, binds and later clears/releases its pooled UnitFrame. An
    -- independent listener can run before AcquireUnitFrame or SetUnit.
    local driver = NamePlateDriverFrame
    if driver and driver.HookScript then
        if not self.driverHooked then
            driver:HookScript("OnEvent", function(_, event, unit)
                if not self.active then return end
                if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
                    -- Forbidden events use the same driver methods. Keep the
                    -- original event's identity and accept only public tokens.
                    if not S.Public(unit) or not S.NameplateUnit[unit] then return end
                    local callback = event == "NAME_PLATE_UNIT_ADDED" and OnAdded or OnRemoved
                    S.Dispatch(callback, self, event, unit)
                end
            end)
            self.driverHooked = true
        end
    else
        Listen(self, "NAME_PLATE_UNIT_ADDED", OnAdded)
        Listen(self, "NAME_PLATE_UNIT_REMOVED", OnRemoved)
    end
    Listen(self, "PLAYER_TARGET_CHANGED", OnTargetChanged)
    Listen(self, "PLAYER_FOCUS_CHANGED", OnFocusChanged)
    self.unitEvents, self.castListening, self.questListening, self.nameRestrictListening = nil, nil, nil, nil
    for _, event in ipairs(CONTEXT_EVENTS) do Listen(self, event, OnContextChanged) end
    self.context:Event("UNIT_AURA", OnPlayerAuras, IN_COMBAT, "player")
    Listen(self, "PLAYER_REGEN_ENABLED", OnCombatEnded)
    Listen(self, "CVAR_UPDATE", Layout.OnCVarUpdate)
    Power.Enable(self)
    Threat.Enable(self)
    self:Refresh()
end

-- PlateScope selects the bar settings, castbar style, border, gradient and target marker.
local function ConfigureTypes(module)
    local shared = Textures.SharedBars()
    for _, scope in ipairs(Kinds.List) do
        local view, side = Views[scope], Side[scope]
        local bars = Style.BarSettings(view, shared)
        module.barSettings[scope] = bars
        module.castbarStyle[scope] = Textures.SharedCastbar(view, module.castbarStyle[scope])
        module.targetConfig[scope] = Style.TargetConfig(view, bars, side)
        outlineSizes[scope] = Style.OutlineSize(bars[side .. "OutlineMode"], bars[side .. "BorderEnabled"],
            bars[side .. "BorderSize"], bars.hideHealthBarBorders)
        gradients[scope] = Gradient and Gradient.Plan(bars, "health", gradients[scope])
    end
end

function M:RefreshTextColors(paint, relayout)
    Text.Configure(self.config, self.castbarStyle)
    -- One fresh typography snapshot for layout, name limits and painting.
    if relayout then Layout.Configure(self.config, Text.sharedBy) end
    NameText.Configure(Text)
    Names.ConfigureNameOnly()
    if paint then RefreshActive(self) end
end
function M:Refresh()
    CancelQuestRefresh(self)
    local c = self.config
    Kinds.Resolve(c)
    ConfigureTypes(self)
    scopedSkins, ApplyAuras = scopes.Configure()
    local repaintTextures = Textures.Configure(self.barSettings, self.castbarStyle)
    Textures.PrepareFocus()
    Paint = Textures.inUse and PaintTexturedPlate or PaintPlate
    PaintAdded = Textures.focusFill and PaintFocusAdded or Paint
    if scopedSkins then
        PaintAdded = scopes.Wrap(PaintAdded)
        Paint = scopes.Wrap(Paint)
    end
    Decor.Configure(self)
    Roles.Configure(self.config)
    CVars.Apply(self) -- Text sizes and aura rows below are compiled from Blizzard's size and plate style.
    self:RefreshTextColors(false, true)
    Power.ConfigureEnemy()
    Auras.Configure(c)
    Threat.Refresh()
    KickReady.Configure()
    Selection.Configure(self.barSettings, Threat.healthEvents)
    private.EasyFeatures.Configure(self)
    self.extras = private.EasyFeatures.enabled
    local syncHover = Mouseover.Configure(self.extras and private.EasyFeatures.hoverPatterns)
    AuraColors.Configure(self.config)
    AuraDisplay.Configure(self.config)
    Status.Configure(self)
    Extensions.Configure(self)
    private.PersonalDisplay.Configure(self)
    CastTime.SyncEvents(self)
    Roles.SyncQuestEvents(self, OnQuestLogChanged, Extensions.usesQuestText)
    Listeners.ConfigureUnitEvents(self, scopedSkins and OnScopedUnitChanged or OnUnitChanged, IN_COMBAT)
    Listeners.Sync(self, AuraListeners())
    if repaintTextures then Textures.RestoreAll() end -- Release masks before painting the plain border.
    EachPlate(ApplyPlate)
    if syncHover then syncHover() end
    Status.EndRefresh()
    AfterClassify(self)
end

function M:ResetCVarBaseline()
    self.rarityBefore, self.infoTextApplied = nil, nil
    self.friendlyNpcNamesOnly, self.npcLock, self.enemyOn, self.neutralOn = nil, nil, nil, nil
end
function M:Disable()
    if NS.CombatGate then NS.CombatGate.Cancel("nameplates:combat-end") end
    CancelQuestRefresh(self)
    self.active = false
    self.friendlyVisibility, self.friendlyVisibilityPending, self.friendlyVisibilityWriting, self.friendlyNpcNamesOnly = nil, nil, nil, nil
    private.EasyFeatures.Configure(self)
    for scope in pairs(self.castbarStyle) do self.castbarStyle[scope] = nil end
    scopes.Disable()
    scopedSkins = nil
    if Textures.Configure(NO_SETTINGS, NO_SETTINGS) then Textures.RestoreAll() end
    Textures.PrepareFocus()
    Paint, PaintAdded = PaintPlate, PaintPlate
    Extensions.Disable()
    private.PersonalDisplay.Disable()
    AuraDisplay.Release()
    self.auraSpellsListening, self.rangeSpellsListening, self.nameRestrictListening = nil, nil, nil
    Decor.Disable()
    Power.Disable()
    Threat.Disable()
    self:ResetCVarBaseline()
    Layout.RestoreAll()
    self.targetUF, self.nameOnlyTargetUF, self.focusUF = nil, nil, nil
    Roles.ClearQuest()
    for unit, uf in pairs(self.activeUnits) do
        suppressed[uf] = nil
        scopes.RestoreVisibility(uf)
        RestorePlate(uf)
        self.activeUnits[unit] = nil
    end
    for _, visual in pairs(self.visuals) do HideVisual(visual) end
    Status.Disable()
    Level.RestoreNative()
    Auras.Restore()
    KickReady.Disable()
    Mouseover.Disable()
    Selection.RestoreAll()
end
Layout.Bind(M, plain)
Textures.Bind(M.visuals)
Text.Bind(M)
NameText.Bind(M)
Level.Bind(M)
CastTime.Bind(M)
KickReady.Bind(M, CastTime.Repaint)
Selection.Bind(M)
Mouseover.Bind(M)
Names.Bind(M, RestorePlate)
Auras.Bind(M)
AuraColors.Bind(M, RepaintAuraColors)
AuraDisplay.Bind(M, RepaintAuraColors, Listen)
Listeners.Bind(M, Listen, RepaintAuraColors)
Extensions.Bind(M)
S.Install("nameplates", M)
