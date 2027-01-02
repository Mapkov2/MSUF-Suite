local root = assert(arg[1])
local support = dofile(root .. "/tools/tests/suite_test_support.lua")
local toc = support.TocFiles(root, "MSUF_Suite_Nameplates")
assert(table.concat(toc, ",") == "Bootstrap.lua,Modes.lua,Geometry.lua,PlateAnchors.lua,Layout.lua,Roles.lua,Text.lua,NameText.lua,Power.lua,Threat.lua,"
    .. "Level.lua,CastTime.lua,KickReady.lua,CVars.lua,Auras.lua,AuraColors.lua,Selection.lua,"
    .. "Mouseover.lua,FriendlyNames.lua,Decor.lua,AuraFilter.lua,AuraDisplay.lua,ExtensionLayout.lua,PersonalDisplay.lua,ExtensionText.lua,ExtensionEffects.lua,UnitMarkers.lua,Extensions.lua,Status.lua,"
    .. "CastSettings.lua,CastAppearance.lua,CastOutline.lua,CastTextStyle.lua,CastGlowStyle.lua,Absorbs.lua,TargetResource.lua,EasyFeatures.lua,SlantedHealth.lua,PlateTextureRegions.lua,Textures.lua,HealthAppearance.lua,SkinListeners.lua,PlateVisualState.lua,Skin.lua",
    "nameplate runtime must stay in its own optional addon")
local installed, events = nil, {}
local scans = 0
local combat = false
local hasMana = false
local classification, isBoss = "normal", false
local instanceType, unitLevel = "none", 90
local focusUnit, targetUnit, questUnit, tappedUnit = nil, nil, false, false
local threatStatus = nil
local threatCalls = {}
local isTank, grouped, onThreatList = false, false, false
PlayerUtil = { IsPlayerEffectivelyTank = function() return isTank end }
UnitInParty = function() return grouped end
GetTime = function() return 0 end
-- The threat list: the player's detailed threat status on the unit
-- (onThreatList "secret": threat values restricted). Blizzard's own rule
-- (CompactUnitFrame.lua:565-572) compares that status: from addon code a
-- secret one throws.
-- Another group tank (Roles.lua ReadOtherTanks / HeldByOtherTank): its unit
-- and whether it tanks nameplate1 ("secret": restricted).
local otherTank, otherTankTanking = nil, false
UnitExists = function(unit) return unit == otherTank end
UnitGroupRolesAssigned = function(unit) return unit == otherTank and "TANK" or "NONE" end
UnitDetailedThreatSituation = function(unit, mob)
    if otherTank and unit == otherTank then
        assert(mob == "nameplate1", "another tank's threat read for the wrong unit")
        return otherTankTanking
    end
    assert(unit == "player" and mob == "nameplate1", "threat list read for the wrong units")
    if onThreatList == "secret" then return "secret", "secret" end
    if onThreatList then return false, 0 end
end
CompactUnitFrame_IsOnThreatListWithPlayer = function(unit)
    local _, status = UnitDetailedThreatSituation("player", unit)
    if status == "secret" then error("CompactUnitFrame.lua:566: attempt to compare a secret value (tainted)") end
    return status ~= nil
end
UnitIsUnit = function(unit, other)
    assert(unit == "nameplate1")
    return (other == "focus" and focusUnit == unit) or (other == "target" and targetUnit == unit)
end
UnitIsTapDenied = function() return tappedUnit end
C_QuestLog = { UnitIsRelatedToActiveQuest = function() return questUnit end }
IsInInstance = function() return instanceType ~= "none", instanceType end
UnitLevel = function(unit) return unit == "player" and 90 or unitLevel end
UnitHasPowerType = function(unit, powerType)
    assert(unit == "nameplate1" and powerType == 0)
    return hasMana
end
UnitPowerType = function(unit)
    assert(unit == "nameplate1")
    if hasMana == "secret" then return "secret", "secret" end
    return hasMana and 0 or 3, hasMana and "MANA" or "ENERGY"
end
UnitClassification = function() return classification end
UnitIsBossMob = function() return isBoss end
UnitThreatSituation = function(...)
    threatCalls[#threatCalls + 1] = { "situation", ... }
    return threatStatus
end
UnitThreatLeadSituation = function(...)
    threatCalls[#threatCalls + 1] = { "lead", ... }
    return threatStatus
end
-- The remaining unit and context APIs of both clients. Defaults model a
-- hostile, attackable NPC in the open world; blocks below override them.
local function PlayerControlled() return false end
UnitPlayerControlled = PlayerControlled
UnitIsDead = function() return false end
UnitIsConnected = function() return true end
local afk, now = false, 30
UnitIsAFK = function() return afk end
UnitReaction = function() return 2 end
UnitCanAttack = function() return true end
UnitIsTrivial = function() return false end
UnitIsLieutenant = function() return false end
UnitEffectiveLevel = function(unit) return UnitLevel(unit) end
UnitName = function() return "Player" end
UnitInRaid = function() return nil end
-- Forever's level badge rule (Camelot NameplateLevelFrameMixin:ShouldDisplay).
local badgeUnit = { object = false, friend = false, player = false, namesOnly = false }
-- A friendly player under the names-only CVar has no badge; Blizzard also
-- shows only that plate's name (UpdateShowOnlyName).
local function NamesOnlyUnit(on)
    badgeUnit.friend, badgeUnit.player, badgeUnit.namesOnly = on, on, on
end
UnitIsGameObject = function() return badgeUnit.object end
UnitIsFriend = function() return badgeUnit.friend end
UnitIsPlayer = function() return badgeUnit.player end
IsInRaid = function() return false end
C_PvP = { GetZonePVPInfo = function() return nil end }
GetInstanceInfo = function() return nil, instanceType, 0, nil, nil, nil, nil, nil, nil, false end
GetMaximumExpansionLevel = function() return 11 end
GetMaxLevelForExpansionLevel = function() return 90 end
C_Secrets = { ShouldUnitIdentityBeSecret = function() return false end,
    ShouldAurasBeSecret = function() return false end }
-- C_TooltipInfo.GetUnit may return nothing; quest blocks supply lines.
C_TooltipInfo = { GetUnit = function() return nil end }
C_Spell = {}
Enum = {
    PvPUnitClassification = { FlagCarrierHorde = 1, FlagCarrierAlliance = 2 },
    PowerType = { Mana = 0 },
    TooltipDataLineType = { QuestTitle = 1, QuestPlayer = 2, QuestObjective = 3 },
    SecondsFormatterInterval = { Seconds = 1 },
    SecondsFormatterAbbreviation = { OneLetter = 2 },
    DurationTextBindingProperty = { RemainingDuration = 0, ElapsedDuration = 2, TotalDuration = 4 },
}
PixelUtil = { SetPoint = function(region, ...) region:SetPoint(...) end }
NamePlateConstants = { DEBUFF_PADDING_CVAR = "nameplateDebuffPadding", NAMEPLATE_WIDTH = 230,
    CLASSIC_NAMEPLATE_WIDTH = 152 }
local debuffPadding = 0
GetCVarNumberOrDefault = function(key)
    assert(key == "nameplateDebuffPadding"); return debuffPadding
end
-- The context timers' waits (C_Timer.After cannot be cancelled).
local queuedTimers = {}
C_Timer = { After = function(_, callback) queuedTimers[#queuedTimers + 1] = callback end }

local nativeAnchor = {}
local function Region()
    local r = { shown = true }
    r.points = { { "CENTER", nativeAnchor, "CENTER", 0, 0 } }
    function r:SetTexture(value) self.texture, self.atlas = value, nil end
    function r:GetTexture() return self.texture end
    function r:SetAtlas(value) self.atlas, self.texture = value, "atlas-file" end
    function r:GetAtlas() return self.atlas end
    function r:ClearTextureSlice() end
    function r:SetTexCoord(...)
        local coords = { ... }
        if #coords == 4 then
            local l, r, t, b = unpack(coords)
            coords = { l, t, l, b, r, t, r, b }
        end
        self.coords = coords
    end
    function r:GetTexCoord() return unpack(self.coords or { 0, 0, 0, 1, 1, 0, 1, 1 }) end
    function r:AddMaskTexture(mask) self.mask = mask end
    function r:RemoveMaskTexture(mask) if self.mask == mask then self.mask = nil end end
    function r:SetColorTexture(...) self.color = { ... } end
    function r:SetBlendMode(mode) self.blendMode = mode end
    function r:SetGradient(axis, first, last)
        self.gradient = { axis, first, last }
        self.gradientWrites = (self.gradientWrites or 0) + 1
    end
    function r:SetVertexColor(...)
        self.vertexColor = { ... }
        self.vertexColorWrites = (self.vertexColorWrites or 0) + 1
    end
    function r:GetVertexColor() return unpack(self.vertexColor or { 1, 1, 1, 1 }) end
    function r:SetAllPoints(target) self.allPoints = target end
    function r:SetPoint(point, ...)
        for i, old in ipairs(self.points) do
            if old[1] == point then self.points[i] = { point, ... }; return end
        end
        self.points[#self.points + 1] = { point, ... }
    end
    function r:ClearAllPoints() self.points = {} end
    function r:GetNumPoints() return #self.points end
    function r:GetPoint() error("Can't measure restricted regions") end
    function r:SetPointsOffset(x, y)
        self.offsetX, self.offsetY = x, y
        self.offsetWrites = (self.offsetWrites or 0) + 1
    end
    function r:SetHeight(value) self.height = value end
    function r:SetWidth(value) self.width = value end
    function r:SetParent(parent) self.parent = parent end
    function r:SetSize(width, height) self.width, self.height = width, height end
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
    function r:SetScript(name, callback) self.scripts = self.scripts or {}; self.scripts[name] = callback end
    function r:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
    function r:UnregisterEvent(event) if self.events then self.events[event] = nil end end
    function r:RegisterUnitEvent(event, ...)
        self.unitEvents = self.unitEvents or {}
        self.unitEvents[event] = { ... }
    end
    function r:UnregisterAllEvents() self.events, self.unitEvents = {}, nil end
    function r:IsForbidden() return self.forbidden == true end
    function r:IsProtected() return self.protected == true, false end
    function r:Hide() self.shown = false end
    function r:SetShown(value) self.shown = value end
    function r:IsShown() return self.shown end
    function r:SetAlpha(value) self.alpha = value end
    function r:GetAlpha() return self.alpha or 1 end
    function r:SetFrameLevel(value) self.level = value end
    function r:GetFrameLevel() return self.level or 1 end
    function r:EnableMouse(value) self.mouse = value end
    function r:CreateLine() return Region() end
    function r:SetStartPoint(...) self.startPoint = { ... } end
    function r:SetEndPoint(...) self.endPoint = { ... } end
    function r:SetThickness(value) self.thickness = value end
    function r:SetRotation(value) self.rotation = value end
    function r:CreateTexture(_, layer, _, sublevel)
        self.created = (self.created or 0) + 1
        local texture = Region()
        texture.layer, texture.sublevel = layer, sublevel or 0
        self.textures = self.textures or {}
        self.textures[#self.textures + 1] = texture
        return texture
    end
    function r:CreateMaskTexture()
        self.masksCreated = (self.masksCreated or 0) + 1
        return Region()
    end
    function r:CreateFontString() local font = Region(); font.parent = self; return font end
    function r:SetFont(path, size, flags) self.font, self.fontSize, self.flags = path, size, flags or ""; return true end
    function r:GetFont()
        self.fontReads = (self.fontReads or 0) + 1
        return self.font, self.fontSize, self.flags or ""
    end
    function r:GetShadowColor() return 0, 0, 0, 0.6 end
    function r:GetShadowOffset() return 1, -1 end
    function r:SetShadowColor(...) self.shadow = { ... }; self.shadowColorWrites = (self.shadowColorWrites or 0) + 1 end
    function r:SetShadowOffset(...) self.shadowOffset = { ... }; self.shadowOffsetWrites = (self.shadowOffsetWrites or 0) + 1 end
    function r:SetText(value) self.text = value end
    function r:SetFormattedText(format, ...) self.text = format:format(...) end
    function r:SetTextHeight(value) self.textHeight = value end
    function r:SetWordWrap(value) self.wordWrap = value end
    function r:SetTextColor(...) self.textColor = { ... } end
    function r:GetTextColor() return unpack(self.textColor or { 1, 1, 1, 1 }) end
    function r:SetJustifyH(value) self.justify = value end
    return r
end

CreateFrame = function(_, _, parent) local frame = Region(); frame.parent = parent; return frame end
MSUF_NS = {}
dofile(root .. "/tools/tests/suite_test_support.lua").LoadBossTargetIndicator(root, MSUF_NS)

local bar, cast, name, aura = Region(), Region(), Region(), Region()
local raidFrame, raidIcon = Region(), Region()
raidIcon:SetAlpha(0.8)
raidFrame.RaidTargetIcon = raidIcon
NamePlateSetupOptions = { unitNameAnchorStyle = 1, useClassicCastBar = false,
    spellNameInsideCastBar = false, castBarToHealthBarSpacing = 2, healthBarHeight = 13 }
-- Inspect the mock's anchor plus displacement directly. The production code
-- must never invoke GetPoint, which raises the reported FrameMeasurement error.
local function Placed(region, index, axis)
    return region.points[index][axis] + (axis == 4 and (region.offsetX or 0) or (region.offsetY or 0))
end
local auraButton = Region()
function auraButton:IsMouseClickEnabled() return self.mouseClickEnabled ~= false end
function auraButton:SetMouseClickEnabled(value)
    self.mouseClickEnabled = value
    self.mouseWrites = (self.mouseWrites or 0) + 1
end
aura.auraItemFramePool = {
    GetNextActive = function(_, current) if current == nil then return auraButton end end,
    GetNumActive = function() return 1 end,
    EnumerateActive = function() error("EnumerateActive allocates an iterator per refresh") end,
}
aura.CrowdControlListFrame = {}
function aura:RefreshList() end
function aura:RefreshAuras() end
function aura:RefreshLossOfControl() end
name:SetFont("native-font", 10)
function bar:SetStatusBarColor(r, g, b)
    self.barColor = { r, g, b }
    if self.colorHook then self.colorHook(self) end
end
bar.barTexture = Region()
bar.barTexture:SetTexture("native-health")
bar.barColor = { 0.5, 0.5, 0.5 }
bar.Text = Region()
function bar:GetStatusBarTexture()
    self.textureReads = (self.textureReads or 0) + 1
    return self.barTexture
end
cast.statusTexture = Region()
cast.Text = Region()
cast.Text:SetFont("native-cast-font", 10, "")
function cast:SetCastTimeTextShown() error("do not activate Blizzard's secret-unsafe cast time path") end
function cast:UpdateCastTimeText() error("do not run Blizzard's secret-unsafe cast time formatter") end
function cast:GetMinMaxValues() error("do not read secret cast progress") end
local castDuration, channelDuration, empoweredDuration
UnitCastingDuration = function(unit) assert(unit == "nameplate1"); return castDuration end
UnitChannelDuration = function(unit) assert(unit == "nameplate1"); return channelDuration end
-- An empowered cast's own duration, with the hold at its top stage.
UnitEmpoweredChannelDuration = function(unit) assert(unit == "nameplate1"); return empoweredDuration end
C_StringUtil = { CreateNumericRuleFormatter = function()
    return { AddBreakpoint = function(self, rule)
        assert(rule.threshold == 0 and rule.format == "%.1fs")
        self.rule = rule
    end, SetBreakpoints = function(self, points) self.points = points end }
end, CreateSecondsFormatter = function()
    return { SetMillisecondsThreshold = function(self, threshold) self.threshold = threshold end,
        SetMaxInterval = function(self, interval) self.interval = interval end,
        SetDefaultAbbreviation = function(self, abbreviation) self.abbreviation = abbreviation end }
end }
local rejectCastTextFormat
C_DurationUtil = { CreateDurationTextBinding = function()
    local binding = {}
    function binding:SetFontString(label) self.label = label end
    function binding:SetFormatter(formatter)
        assert(formatter.threshold == 60, "numeric rules must use the duration-property binding")
        self.formatter, self.format, self.components = formatter, nil, nil
    end
    function binding:SetTextFormat(format, components)
        if rejectCastTextFormat then error("client refused cast text format") end
        self.formatter, self.format, self.components = nil, format, components
    end
    function binding:SetUpdateInterval(interval) self.interval = interval end
    function binding:SetZeroDurationText(text) self.zero = text end
    function binding:SetExpiredText(text) self.expired = text end
    function binding:SetDuration(duration)
        assert(duration ~= nil, "no active cast duration")
        assert(duration ~= "secret", "addon code passed a secret duration to the binding")
        self.duration = duration
    end
    function binding:FormatRemaining(value)
        local format = "%.1fs"
        local component = self.components and self.components[1]
        local formatter = component and component.formatter or self.formatter
        for _, breakpoint in ipairs(formatter.points or {}) do
            if value < breakpoint.threshold then break end
            format = breakpoint.format
        end
        return format:format(value)
    end
    function binding:Disable() self.enabled = false end
    function binding:Enable()
        assert(self.duration, "duration binding enabled without a cast")
        self.enabled = true
        self.label:SetText("2.3s")
    end
    return binding
end }
cast.statusTexture:SetTexture("native-cast")
cast.Background = Region()
cast.Background:SetAlpha(.8)
-- Native cast rendering is exclusively Blizzard's, even with old skin keys.
function cast:GetStatusBarTexture() error("do not inspect native cast fill") end
function cast:SetStatusBarTexture() error("do not replace native cast fill") end
function cast:GetStatusBarColor() error("do not inspect native cast color") end
function cast:SetStatusBarColor() error("do not replace native cast color") end
function cast:CreateTexture() error("do not create cast overlays") end
function cast:UpdateBarFillTexture() error("do not invoke native cast logic") end
local healthContainer = Region()
healthContainer.healthBar = bar
local uf = {
    unit = "nameplate1", isFriend = false, isPlayer = false, name = name, AurasFrame = aura,
    RaidTargetFrame = raidFrame, LevelFrame = Region(),
    HealthBarsContainer = healthContainer, CastBarsContainer = { castBar = cast },
}
uf.CreateTexture, uf.CreateFontString = bar.CreateTexture, bar.CreateFontString
uf.IsForbidden, uf.IsProtected, uf.GetFrameLevel = bar.IsForbidden, bar.IsProtected, bar.GetFrameLevel
uf.GetAlpha, uf.SetAlpha = bar.GetAlpha, bar.SetAlpha
-- This fixture exercises the deferred path for inaccessible native frames.
function uf:CanBeAccessedInContext() return not combat end
function uf:UpdateAnchors()
    error("nameplate skin must not reenter native layout")
end
local plate = { UnitFrame = uf, unitToken = "nameplate1" }
function plate:ApplyFrameOptions()
    error("nameplate skin must not replay CompactUnitFrame setup or unit data")
end
CompactUnitFrame_UpdateHealthColor = function()
    error("nameplate skin must not manually recalculate Blizzard health color")
end

C_NamePlate = {
    GetNamePlates = function() scans = scans + 1; return { plate } end,
    GetNamePlateForUnit = function(unit)
        return (unit == "nameplate1" or (unit == "target" and targetUnit == "nameplate1") or (unit == "focus" and focusUnit == "nameplate1")) and plate or nil
    end,
}
local liveCVars = {
    nameplateSimplifiedTypes = string.char(1, 79), -- four simplified types
    nameplateInfoDisplay = string.char(1, 68), -- rarity icon only
    nameplateCastBarDisplay = string.char(1, 96), -- future sixth flag must survive
}
C_CVar = { GetCVar = function(key) return liveCVars[key] end,
    GetCVarBool = function(key)
        assert(key == "nameplateShowOnlyNameForFriendlyPlayerUnits")
        return badgeUnit.namesOnly
    end }
NamePlateUnitFrameMixin = { ApplyFrameOptions = function() error("do not invoke native setup") end,
    UpdateAggroHighlight = function() end }
NamePlateHealthBarMixin = { UpdateSelectionBorder = function() end }
bar.UpdateSelectionBorder = NamePlateHealthBarMixin.UpdateSelectionBorder
-- Client contract: the template copies the mixin's methods into each unit
-- frame it creates, and the driver pools those frames for the session. uf
-- was created before the Suite loaded, so it holds the unhooked methods.
uf.ApplyFrameOptions = NamePlateUnitFrameMixin.ApplyFrameOptions
uf.UpdateAggroHighlight = NamePlateUnitFrameMixin.UpdateAggroHighlight
local layoutHook, fontHook, powerHook, threatColorHook
local instanceHooks = {}
local function SecureWrap(owner, method, callback)
    local original = owner[method]
    owner[method] = function(...)
        original(...)
        callback(...)
    end
end
local layoutCallbacks = {}
-- The aura frame's RefreshList/RefreshLossOfControl post-hooks.
local auraHooks = {}
MSUF_UpdateCastbarVisuals, CompactUnitFrame_UpdateCenterStatusIcon = function() end, function(frame) frame:SetAlpha(1) end
hooksecurefunc = function(frame, method, callback)
    if type(frame) == "string" then
        assert(frame == "MSUF_UpdateCastbarVisuals" or frame == "CompactUnitFrame_UpdateCenterStatusIcon", "unexpected global nameplate hook")
        SecureWrap(_G, frame, method)
        return
    end
    if method == "UpdateSelectionBorder" and (frame == NamePlateHealthBarMixin or frame == bar) then
        SecureWrap(frame, method, callback)
        return
    end
    if frame == NamePlateUnitFrameMixin and method == "ApplyFrameOptions" then
        fontHook = callback
        SecureWrap(frame, method, callback)
        return
    end
    if frame == NamePlateUnitFrameMixin and method == "UpdateAggroHighlight" then
        threatColorHook = callback
        SecureWrap(frame, method, callback)
        return
    end
    if method == "UpdateShowOnlyName" then
        SecureWrap(frame, method, callback)
        return
    end
    if method == "ApplyFrameOptions" or method == "UpdateAggroHighlight" then
        assert(frame.UnitFrame == nil and frame.HealthBarsContainer, "a plate method hook missed the unit frame")
        instanceHooks[method] = (instanceHooks[method] or 0) + 1
        SecureWrap(frame, method, callback)
        return
    end
    if frame == NamePlateDriverFrame and method == "SetupClassNameplateBars" then powerHook = callback; return end
    if frame == PersonalResourceDisplayFrame then
        assert(method == "UpdatePowerBarAnchor" or method == "UpdateAdditionalBarAnchors")
        SecureWrap(frame, method, callback)
        return
    end
    if frame == cast then error("do not hook native cast logic") end
    -- An NPC Blizzard shows like a player keeps its name-only plate and takes its NPC color
    -- (FriendlyNames color-only state): the name label's own color setters are followed.
    if frame == name and (method == "SetVertexColor" or method == "SetTextColor" or method == "SetFontObject") then
        SecureWrap(frame, method, callback)
        return
    end
    if frame == uf and method == "UpdateAnchors" then
        layoutCallbacks[#layoutCallbacks + 1] = callback
        layoutHook = function(frame) for _, fn in ipairs(layoutCallbacks) do fn(frame) end end
        return
    end
    assert(frame == aura and (method == "RefreshList" or method == "RefreshLossOfControl"),
        "nameplate skin must not hook native layout")
    auraHooks[method] = callback
end

local NS = {
    Safety = { HookScript = dofile(root .. "/tools/tests/suite_test_support.lua").HookScript,
            IsForbidden = function() return false end },
    IsCombatLocked = function() return combat end,
    -- MSUF without the interrupt-ready engine (the scenario at the end has one).
    HostBridge = { KickReady = function() return nil end },
    -- Retail: no gamepad navigation ever blocks an aura container build.
    Client = { IsAddOnLoaded = function() return true end, AuraBuildBlocked = function() return false end,
        SupportsEvent = function() return true end },
    MSUFMedia = { barTexture = "fallback-msuf-texture" },
}
local cvars, restored, baselines = {}, {}, {}
local function WriteCVar(_, key, value)
    if cvars[key] ~= liveCVars[key] or baselines[key] == nil then baselines[key] = liveCVars[key] end
    cvars[key], liveCVars[key] = value, value
end
local S = {
    instances = {},
    Public = function(value) return value ~= "secret" end,
    Finite = function(value) return type(value) == "number" and value == value end,
    RGB = function(hex)
        return tonumber(hex:sub(1, 2), 16) / 255,
            tonumber(hex:sub(3, 4), 16) / 255,
            tonumber(hex:sub(5, 6), 16) / 255
    end,
    SetFont = function(region, path, size, flags) region:SetFont(path or "fallback-font", size, flags) end,
    SetStyledFont = function(region, path, size, flags, rendering, shadow, opacity, distance)
        region:SetFont(path, size, flags)
        region.effects = { rendering, shadow, opacity, distance }
    end,
    ResolveFont = function(key) return key ~= "" and key or nil end,
    CVarBaseline = function(_, key, current)
        return cvars[key] == current and baselines[key] or current
    end,
    RestoreCVar = function(_, key)
        restored[key] = true
        if key == "nameplateInfoDisplay" then liveCVars[key] = string.char(1, 68) end
    end,
    ForgetCVar = function() end,
    CommitCVar = function(_, key, value)
        if combat or liveCVars[key] == nil or liveCVars[key] == "secret" then return false end
        cvars[key], liveCVars[key] = value, value
        return true
    end,
    Install = function(_, module) installed = module end,
    -- The menu repaint after a Shared texture change (Textures.lua) has no menu here.
    MenuChanged = function() end,
}
S.NameplateUnits, S.NameplateUnit = {}, {}
for index = 1, 40 do
    local token = "nameplate" .. index
    S.NameplateUnits[index], S.NameplateUnit[token] = token, true
end
local registryCallbacks = {}
local editModeOpen = false
EditModeManagerFrame = { IsEditModeActive = function() return editModeOpen end }
local eventUnits = {}
local context = {
    RemoveEvent = function(_, event) events[event], eventUnits[event] = nil, nil end,
    -- EventRegistry callbacks (Runtime.lua Context:Callback): once per event.
    Callback = function(_, event, callback) registryCallbacks[event] = callback end,
    RemoveCallback = function(_, event) registryCallbacks[event] = nil end,
    Event = function(_, event, callback, allowCombat, units)
        events[event], eventUnits[event] = callback, units
        -- Every plate listener also runs in combat (the context's allowCombat).
        assert(support.InCombatOption(allowCombat), event .. " would wait for the end of combat")
    end,
    CVar = WriteCVar,
}
NS.Suite = S
NS.PublicFunction = function(value) return S.Public(value) and type(value) == "function" end
NS.IsSecret = function(value) return value == "secret" end
NS.InCombat = function() return combat end
NS.RGB, NS.Public, NS.Finite, NS.ResolveFont = S.RGB, S.Public, S.Finite, S.ResolveFont
NS.ResolveTexture = function(key) return key ~= "" and key or nil end
NS.Text = function(value) return value end
NS.ActionBarTitles = {}
for index = 1, 12 do NS.ActionBarTitles[index] = "Action bar " .. index end
assert(loadfile(root .. "/MSUF_Suite/Core/Bindings.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateAuraColors.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeBars.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeNameplateExtras.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateHostSettings.lua"))("Suite", NS)
NS.HostBridge.KickReady = function() return nil end
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/ShapeArt.lua"))("MSUF_Suite", NS)
support.SquareShape(root, NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateShape.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateGradient.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/GlossMaterial.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplatePowerStyle.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateAuraDisplay.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateExtensions.lua"))("MSUF_Suite", NS)
NS.HostBridge = NS.HostBridge or {}
NS.HostBridge.NameFormatter = function() return nil end
NS.NameplatePortableText = { Stored = function() end, Resolve = function() end }
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateText.lua"))("Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateKindData.lua"))("Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateKinds.lua"))("Suite", NS)
local private = { NS = NS, Suite = S }
-- No runtime file needs a protected call: every API both clients have is
-- called directly, and restricted answers are checked as values.
for _, file in ipairs(toc) do
    local handle = assert(io.open(root .. "/MSUF_Suite_Nameplates/" .. file, "rb"))
    local code = handle:read("*a"):gsub("%-%-[^\n]*", "")
    handle:close()
    assert(not code:find("pcall", 1, true), file .. " uses pcall or xpcall")
end
-- Production load order; Bootstrap.lua only links the core namespace.
for _, file in ipairs(toc) do
    if file ~= "Bootstrap.lua" then
        assert(loadfile(root .. "/MSUF_Suite_Nameplates/" .. file))("MSUF_Suite_Nameplates", private)
    end
end
local module = assert(installed)
S.instances.nameplates = module
S.Config = function(id) assert(id == "nameplates"); return module.config end
S.SetMany = function(id, values, confirm)
    assert(id == "nameplates")
    if combat then return false end
    for key, value in pairs(values) do module.config[key] = value end
    private.CVars.Apply(module)
    -- The controller confirms a switch's native write after the module
    -- applied the batch (MSUF_Suite/Core/Suite.lua, SetMany).
    return not confirm or confirm()
end
-- Work held back for the end of combat (Skin.lua OnCombatEnded): the plates
-- a write named (pendingPlates) or a write no plate owns (needsRefresh).
-- Model the settings refresh that compiles each plate type's click policy without
-- repainting the pooled buttons the native event below is about to exercise.
local function ConfigureLayout(config)
    NS.NameplateKinds.Resolve(config)
    private.Layout.Configure(config)
end
local function ConfigureStatus()
    NS.NameplateKinds.Resolve(module.config)
    private.Status.Configure(module)
end
local function SetAuraClickthrough(enabled)
    module.config[NS.NameplateKinds.Key("enemy", "auraClickthrough")] = enabled
    private.Auras.Configure(module.config)
end
local function Deferred() return module.needsRefresh or next(module.pendingPlates) ~= nil end
local function ClearDeferred()
    module.needsRefresh = false
    for key in pairs(module.pendingPlates) do module.pendingPlates[key] = nil end
end
-- Only this plate's own write is held back, never every plate.
local function DeferredPlate(frame)
    return module.pendingPlates[frame] == true and not module.needsRefresh
end
-- The shipped context timers (MSUF_Suite_Modules/Timers.lua) on the stub context.
NS.Dispatch = function(callback, ...) return callback(...) end
module.context = support.ModuleTimers(root, S, NS)("nameplates", module, context)
module.config = {
    look = 1, enemy = true, friendly = true,
    nativeStyle = 2, nativeSize = 3, levelAppearance = 1, enemyTextMode = 4,
    enemyRarityIcon = 1, enemyRaidIcon = true,
    enemyRoleColors = true, enemyMeleeColor = "be301d", enemyCasterColor = "00bfff",
    enemyMinibossColor = "9370db", enemyBossColor = "ff00ff",
    enemyQuestColors = true, enemyQuestColor = "ff7e00", enemyTappedColor = "6e6e6e",
    enemyFocusColor = "ff00ff", enemyTargetColor = "ffffff", enemyTargetMarker = true,
    enemyTargetMarkerSize = 16, enemyColorsInDungeons = true, enemyColorsOutside = true,
    enemyTargetOffsetX = 0, enemyTargetOffsetY = 0,
    enemyEliteMarker = true, enemyEliteMarkerSize = 14, enemyEliteOffsetX = -13,
    enemyEliteOffsetY = 0, enemyQuestMarker = true, enemyQuestMarkerSize = 15,
    enemyQuestOffsetX = 0, enemyQuestOffsetY = 17,
    enemyTankMode = false, enemyThreatLostColor = "ff4d32",
    enemyThreatWarningColor = "ffbd38", enemyTrivialColor = "777777",
    enemyNeutralColor = "e5bd45",
    enemyBackdropColor = "080b10", friendlyBackdropColor = "080b10",
    enemyBorderColor = "111418", friendlyBorderColor = "111418",
    enemyBorderSize = 1, friendlyBorderSize = 1,
    enemyNameSize = 12, friendlyNameSize = 14,
    enemyCastSize = 11, enemyHealthTextSize = 11, enemyCastFont = "",
    enemyCastEnabled = 2, enemyCastDisplay = 2,
    enemyCastSpellName = true, enemyCastSpellIcon = false,
    enemyCastSpellTarget = false, enemyCastImportant = true, enemyCastTargetHighlight = true,
    -- Legacy settings must not reactivate cast rendering or media hooks.
    enemyCastSkin = true, enemyCastFollowMSUF = true, enemyCastBorderSize = 1,
    enemyCastBorderColor = "000000", enemyCastBackdropColor = "171a1e",
    enemyCastBackdropAlpha = 85, enemyCastFillColor = "f2c34e", enemyCastFillAlpha = 35,
    enemyCastTexture = "legacy-custom-cast",
    enemyNameFont = "", friendlyNameFont = "",
    friendlyCastTextEnabled = false,
    friendlyNamesOnly = 2, classColors = 1, friendlyNameClassColor = 2, friendlyRealm = 1,
    personalAuras = 1,
    auraClickthrough = false,
}
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteMigrations.lua"))("Suite", NS)
do
    local profiles = { nameplates = module.config }
    NS.SuiteMigrationSteps.NameplatePerType(profiles)
    NS.SuiteMigrationSteps.NameplateAggroLook(profiles)
    NS.SuiteMigrationSteps.NameplateFriendlyArrows(profiles)
end
module.active = true
MSUF_GetCastbarTexture = function() error("do not link nameplate cast textures") end
MSUF_GetCastbarBackgroundTexture = function() error("do not link nameplate cast backgrounds") end
MSUF_GetCastbarBackgroundColor = function() return 0.1, 0.2, 0.3, 0.8 end
module:Enable()
assert(scans == 1)
assert(instanceHooks.ApplyFrameOptions == 1 and not instanceHooks.UpdateAggroHighlight,
    "a unit frame created before the Suite missed the font-reset hook")
assert(not layoutHook, "factory layout installed an unnecessary native layout hook")
assert(bar.barTexture.texture == "native-health")
assert(cast.statusTexture.texture == "native-cast" and not cast.created and cast.Background:GetAlpha() == .8,
    "nameplate skin changed the native cast fill/background")
assert(module.visuals[bar].borderColor == "111418"
    and module.visuals[bar].fill.color[1] == 0xbe / 255
    and module.visuals[bar].fill.allPoints == bar.barTexture and bar.barColor[1] == 0.5,
    "melee overlay must follow Blizzard's fill without recoloring its StatusBar")
assert(module.visuals[bar].fill.layer == "ARTWORK" and module.visuals[bar].fill.sublevel == 3,
    "role tint must remain above a native StatusBar texture reapplied after setup")
do
    local nameWrites, castWrites = name.shadowColorWrites, cast.Text.shadowColorWrites
    events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
    assert(name.shadowColorWrites == nameWrites and cast.Text.shadowColorWrites == castWrites,
        "unchanged unit metadata repainted native font shadows")
end
module.config.enemyColorsOutside = false
NS.NameplateKinds.Resolve(module.config)
events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
assert(not module.visuals[bar].fill:IsShown(), "outdoor color scope did not disable its overlay")
module.config.enemyColorsOutside = true
NS.NameplateKinds.Resolve(module.config)
events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
assert(module.visuals[bar].fill:IsShown(), "outdoor color scope did not restore its overlay")
-- Jundies/Platynator detects mana capability, not just the currently displayed
-- power. Exercise the real two-result API as well as the capability fallback.
do
    local nativePowerType, nativeHasPower = UnitPowerType, UnitHasPowerType
    local power, token, powerReads = nil, nil, 0
    UnitPowerType = function() powerReads = powerReads + 1; return power, token end
    local function Check(mana, currentPower, currentToken, expected)
        hasMana, power, token = mana, currentPower, currentToken
        local before = powerReads
        events.UNIT_DISPLAYPOWER(module, "UNIT_DISPLAYPOWER", "nameplate1")
        assert(module.roles[bar] == expected, "mana-capable caster or public power result lost its role")
        if type(mana) == "boolean" then assert(powerReads == before, "public mana capability performed a redundant power query") end
        local fill = module.visuals[bar].fill
        if expected then
            local r, g, b = S.RGB(module.config["enemy" .. expected .. "Color"])
            assert(fill:IsShown() and fill.color[1] == r and fill.color[2] == g and fill.color[3] == b,
                "role classification did not recolor the full health fill")
        else assert(not fill:IsShown(), "unknown role retained a previous NPC tint") end
    end
    Check(true, 3, "ENERGY", "Caster")
    Check(false, 0, "MANA", "Melee")
    classification, instanceType = "elite", "party"
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    Check(true, 3, "ENERGY", "Caster")
    Check(false, 0, "MANA", "Melee")
    Check("secret", "secret", "MANA", "Caster")
    Check("secret", 0, "secret", "Caster")
    Check("secret", 3, "secret", "Melee")
    Check("secret", "secret", "secret", "Melee")
    Check(nil, nil, "MANA", "Caster")
    Check(nil, nil, nil, "Melee")
    UnitPowerType, UnitHasPowerType, hasMana = nativePowerType, nativeHasPower, false
    classification, instanceType = "normal", "none"
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    assert(scans == 1, "role refresh scanned all plates")
end
local function StationaryPointer()
    local lookup, timers, time = C_NamePlate.GetNamePlateForUnit, C_Timer, GetTime
    support.Clock(0)
    C_NamePlate.GetNamePlateForUnit = function(unit)
        if unit == "mouseover" then return plate end
        return lookup(unit)
    end
    return function()
        C_NamePlate.GetNamePlateForUnit, C_Timer, GetTime = lookup, timers, time
    end
end
do
    -- Settings reach live plates through Refresh; UNIT_FLAGS only re-reads
    -- the flag-dependent color role and leaves the skin layers alone. These
    -- settings passes stay out of the event scan count checked below.
    local visual, settingsScans = module.visuals[bar], scans
    module.config.enemyBackdropEnabled, module.config.enemyBorderEnabled = false, false
    events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
    assert(visual.back:IsShown() and visual.borderSize == 1,
        "a unit flag event repainted the whole skin")
    module:Refresh()
    assert(not visual.back:IsShown() and visual.borderSize == 0
        and not visual.edges[1]:IsShown(), "skin backdrop/border switches did not hide the live layers")
    module.config.enemyBackdropEnabled, module.config.enemyBorderEnabled = true, true
    module:Refresh()
    assert(visual.back:IsShown() and visual.borderSize == 1 and visual.edges[1]:IsShown(),
        "skin backdrop/border switches did not restore the live layers")
    module.config.hideHealthBarBorders = true
    module:Refresh()
    assert(visual.back:IsShown() and visual.borderSize == 0 and not visual.edges[1]:IsShown(),
        "borderless mode did not remove the live Suite border while keeping the bar backdrop")
    module.config.hideHealthBarBorders = false
    module:Refresh()
    assert(visual.borderSize == 1 and visual.edges[1]:IsShown(), "borderless mode changed the stored Suite border")
    -- Removing the last shape also retires the texture pass. The plain border must return in this same refresh.
    local previousSurface, previousProfile = MSUF_NS.RoundedSurface, MSUF_DB
    MSUF_NS.RoundedSurface = { ResolveMedia = function() return "plate_mask", "plate_edge" end }
    MSUF_DB = { bars = { roundedFramesEnabled = true } }
    module.config.enemyRoundedHealth = true
    module:Refresh()
    assert(bar.barTexture.mask and visual.fill.mask and visual.back.mask and visual.slantRim:IsShown()
        and not visual.edges[1]:IsShown(), "the active plate did not adopt the rounded mask and outline")
    module.config.enemyRoundedHealth = false
    module:Refresh()
    assert(not bar.barTexture.mask and not visual.fill.mask and not visual.back.mask and not visual.slantRim:IsShown()
        and visual.edges[1]:IsShown(), "turning off the last shape did not restore the plain border immediately")
    -- Slanted is local even when unit frames are rounded. Change direction on the same live plate.
    local previousWidth = bar.GetWidth
    function bar:GetWidth() return 180 end
    MSUF_DB.bars.slantedBarsEnabled, MSUF_DB.bars.slantedBarDirection = false, "RIGHT_UP"
    module.config.enemySlantedHealth, module.config.enemySlantedDirection = true, 1
    module:Refresh()
    local mask = bar.barTexture.mask
    assert(mask and mask.texture:find("mask_right_up", 1, true) and visual.fill.mask == mask and visual.slantRim:IsShown(),
        "the Core slant switch blocked live application on an existing plate")
    module.config.enemySlantedDirection = 4
    module:Refresh()
    assert(bar.barTexture.mask == mask and mask.texture:find("mask_left_down", 1, true)
        and visual.slantRim.texture:find("edge_left_down", 1, true), "the live plate kept the previous cut direction")
    -- The first hover may need to attach a mask in combat, even with no extra texture or glow.
    local oldHighlight, create = module.config.enemyMouseoverHighlight, NS.NameplateStyle.CreateHighlight
    module.config.enemyMouseoverHighlight = true
    module:Refresh()
    local highlight
    NS.NameplateStyle.CreateHighlight = function(owner)
        highlight = create(owner)
        highlight.CanBeAccessedInContext = function() return not combat end
        return highlight
    end
    local restorePointer = StationaryPointer()
    combat = true
    events.UPDATE_MOUSEOVER_UNIT(module, "UPDATE_MOUSEOVER_UNIT")
    assert(highlight and not highlight.mask and not highlight:IsShown(), "a blocked highlight was shown without its mask")
    combat = false
    private.Textures.Apply(uf, true) -- the texture listener can run before the skin's combat exit
    assert(highlight.mask and not highlight:IsShown(), "expected a restored mask still awaiting its first paint")
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    assert(highlight.mask and highlight:IsShown() and not private.Mouseover.retry,
        "the masked highlight did not recover after combat under a stationary pointer")
    module.config.enemyMouseoverHighlight, NS.NameplateStyle.CreateHighlight = oldHighlight, create
    restorePointer()
    module.config.enemySlantedHealth, module.config.enemySlantedDirection = false, 1
    module:Refresh()
    assert(not bar.barTexture.mask and not visual.fill.mask and not visual.slantRim:IsShown() and visual.edges[1]:IsShown(),
        "turning Slanted off did not restore the plain border immediately")
    bar.GetWidth = previousWidth
    MSUF_NS.RoundedSurface, MSUF_DB = previousSurface, previousProfile
    scans = settingsScans
end
do
    local previousPvp = C_PvP
    C_PvP = { GetZonePVPInfo = function() return "combat" end }
    classification, instanceType, hasMana = "normal", "party", true
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    assert(module.roles[bar] == "Caster" and module.visuals[bar].fill:IsShown(),
        "an outdoor PvP zone flag suppressed caster color inside a party instance")
    classification = nil
    events.UNIT_CLASSIFICATION_CHANGED(module, "UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(module.roles[bar] == "Caster", "public mana hint lost caster color when classification was unavailable")
    instanceType, hasMana, classification = "none", false, "normal"
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    assert(module.roles[bar] == nil, "outdoor PvP zone inherited dungeon role colors")
    C_PvP = previousPvp
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
end
do
    local nativeTimer, nativeClassification, nativeQuestLog = C_Timer, UnitClassification, C_QuestLog
    local timerCount, classificationReads, questReads, queued = 0, 0, 0, {}
    C_QuestLog = { UnitIsRelatedToActiveQuest = function(unit)
        questReads = questReads + 1
        return nativeQuestLog.UnitIsRelatedToActiveQuest(unit)
    end }
    C_Timer = { After = function(delay, callback)
        assert(delay == 1)
        timerCount = timerCount + 1
        queued[#queued + 1] = { callback = callback }
    end }
    UnitClassification = function(unit)
        classificationReads = classificationReads + 1
        return nativeClassification(unit)
    end
    local active = module.activeUnits.nameplate1
    module.activeUnits.nameplate1 = nil
    events.QUEST_LOG_UPDATE(module, "QUEST_LOG_UPDATE")
    assert(timerCount == 0, "quest update scheduled work without visible plates")
    module.activeUnits.nameplate1 = active
    events.QUEST_LOG_UPDATE(module, "QUEST_LOG_UPDATE")
    events.QUEST_LOG_UPDATE(module, "QUEST_LOG_UPDATE")
    assert(timerCount == 1 and classificationReads == 0,
        "quest updates performed repeated immediate plate classifications")
    -- The deferred pass re-reads only quest facts: classification, markers
    -- and the type role stay cached, and an unchanged plate keeps its skin.
    local textureReads = bar.textureReads
    queued[1].callback()
    assert(questReads == 1, "coalesced quest update missed the active plate")
    assert(classificationReads == 0, "quest log refresh re-read unit classification")
    assert(bar.textureReads == textureReads, "unchanged quest state repainted the health skin")
    questUnit = true
    events.QUEST_LOG_UPDATE(module, "QUEST_LOG_UPDATE")
    queued[#queued].callback()
    assert(module.roles[bar] == "Quest" and bar.textureReads > textureReads and classificationReads == 0,
        "new quest objective did not reach the color role without reclassification")
    questUnit = false
    events.QUEST_LOG_UPDATE(module, "QUEST_LOG_UPDATE")
    queued[#queued].callback()
    assert(module.roles[bar] ~= "Quest", "completed quest kept its quest color")
    timerCount, queued = 1, { queued[1] }
    instanceType = "party"
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    classificationReads = 0
    events.QUEST_LOG_UPDATE(module, "QUEST_LOG_UPDATE")
    assert(timerCount == 1 and classificationReads == 0,
        "quest update scheduled work inside a dungeon")
    instanceType = "none"
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    events.QUEST_LOG_UPDATE(module, "QUEST_LOG_UPDATE")
    assert(timerCount == 2 and module.questJob:Pending())
    instanceType = "party"
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    local before = questReads
    queued[2].callback()
    assert(not module.questJob:Pending() and questReads == before,
        "context change left stale quest work scheduled")
    instanceType = "none"
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    C_Timer, UnitClassification, C_QuestLog = nativeTimer, nativeClassification, nativeQuestLog
end
assert(name.fontSize == 12 and name.points[1][1] == "CENTER"
    and cast.points[1][1] == "CENTER" and aura.points[1][1] == "CENTER",
    "native anchors changed")
assert(cvars.nameplateShowOnlyNameForFriendlyPlayerUnits == "1"
    and cvars.nameplateUseClassColorForFriendlyPlayerUnitNames == "1")
assert(cvars.nameplateStyle == "0" and cvars.nameplateSize == "2"
    and cvars.nameplateForceShowUnitName == "1"
    and cvars.nameplateSimplifiedTypes == string.char(1, 72)
    and cvars.nameplateInfoDisplay == string.char(1, 71),
    "Jundies defaults did not request Blizzard's full enemy text and medium inside-bar layout")
assert(cvars.nameplateCastBarDisplay == string.char(1, 121),
    "Blizzard castbar display bits were not enabled")
assert(cvars.nameplateShowCastBars == "1",
    "Blizzard's native nameplate castbar was never enabled")
assert(restored.ShowClassColorInNameplate and restored.nameplateShowClassColor
    and restored.nameplateShowAllPersonalAuras)

events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
assert(scans == 1, "combat exit scanned plates without deferred work")
combat = true
module:Refresh()
assert(not Deferred() and scans == 2, "safe font/texture styling should work in combat")
combat = false
events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
assert(not Deferred() and scans == 2, "combat exit should not redo cosmetic work")

events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(scans == 2 and name.points[1][1] == "CENTER", "event performed a scan or changed native anchors")
-- Budget: Lua VM instructions of one NAME_PLATE_UNIT_ADDED of a styled plate
-- (deterministic on Lua 5.1, this harness included). 2026-10-01: 1800
-- before existing unit frames were covered by the plate hooks, 1817 after,
-- 1831 with the cast time and level labels; 1792 with the setting keys read
-- from per-prefix key tables (private.Key) instead of concatenated per paint.
-- The budget is that baseline +2 %. 2026-10-11: 1828, then 1824 with the
-- plate's unit read once per paint and the plate passed to CastTime.Paint.
-- The threat budget (2026-10-02: 114, +2 %) counts one
-- UNIT_THREAT_SITUATION_UPDATE of that plate the same way; 100 of them must
-- not allocate with the GC stopped.
-- 2026-11-10: the disabled optional-extension routing adds three VM
-- instructions to the 114 baseline, with no extra native calls or allocations.
do
    -- 2026-11-16: 118. The unit route tests the plate map once more for a
    -- mapped plate; a token without a plate (79 % of the raid trace) ends
    -- there (budget in the unit event route block at the end of this file).
    -- +8 (2026-11-30): the type roles' unit frame NPC color lookup (Roles.Base, HealthAppearance).
    local PLATE_ADDED_BUDGET, THREAT_BUDGET = 1836, 118
    -- Setting keys come from the per-prefix tables: built once, then plain reads.
    assert(private.Key.enemy.BackdropColor == "enemyBackdropColor"
        and rawget(private.Key.friendly, "BackdropColor") == nil
        and private.Key.friendly.BackdropColor == "friendlyBackdropColor"
        and rawget(private.Key.friendly, "BackdropColor") == "friendlyBackdropColor"
        and private.RoleKey.Tank.enabled == "enemyTankEnabled" and private.RoleKey.Tank.color == "enemyTankColor"
        and private.RoleKey.Tank == private.RoleKey.Tank, "the setting key tables are wrong")
    local count = 0
    local function Instructions(fn)
        count = 0
        debug.sethook(function() count = count + 1 end, "", 1)
        fn()
        debug.sethook()
        return count
    end
    local function Kilobytes(fn)
        collectgarbage("collect")
        collectgarbage("stop")
        fn()
        local before = collectgarbage("count")
        for _ = 1, 100 do fn() end
        local grown = collectgarbage("count") - before
        collectgarbage("restart")
        return grown
    end
    local added = Instructions(function() events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1") end)
    local function Threat() events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1") end
    local threat, threatKB = Instructions(Threat), Kilobytes(Threat)
    print(("nameplate added: %d instructions, threat update: %d instructions, %.2f KB per 100"):format(
        added, threat, threatKB))
    assert(added <= PLATE_ADDED_BUDGET, "a plate add cost " .. added .. " instructions (budget " .. PLATE_ADDED_BUDGET .. ")")
    assert(threat <= THREAT_BUDGET, "a threat update cost " .. threat .. " instructions (budget " .. THREAT_BUDGET .. ")")
    assert(threatKB < 1, "100 threat updates allocated " .. threatKB .. " KB")
end
local function HoverTextureVisible()
    for _, texture in ipairs(bar.textures) do
        if texture.texture == "hover-test" and texture:IsShown() then return true end
    end
    return false
end
-- A friendly player in Blizzard's names-only mode (uf.showOnlyName) shows its name only (FriendlyNames.PaintPlain):
-- no level, bar, status or highlight work, and its unit events end at once. Names only hides the realm unless
-- the realm is set to Show. 2026-12-18: re-add 988 instructions, UNIT_FACTION 137 (the full paint: about 2160 and 1110).
do
    local saved = { UnitReaction, UnitCanAttack, UnitIsFriend, uf.showOnlyName, uf.isFriend, uf.isPlayer,
        module.config.friendly, module.config.friendlyNamesOnly, module.config.friendlyRealm }
    local savedPlayer, savedScans = badgeUnit.player, scans
    UnitReaction, UnitCanAttack, UnitIsFriend = function() return 5 end, function() return false end, function() return true end
    badgeUnit.player, uf.showOnlyName, uf.isFriend, uf.isPlayer = true, true, true, true
    module.config.friendly, module.config.friendlyNamesOnly, module.config.friendlyRealm = true, 2, 1
    NS.NameplateKinds.Resolve(module.config)
    module:Refresh()
    assert(cvars.nameplateShowFriendlyRealmName == "0", "names only kept the realm name on Keep")
    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    for plate in pairs(module.pendingPlates) do module.pendingPlates[plate] = nil end
    local function Readd()
        events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
        events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    end
    Readd()
    local plain, visual, label = private.FriendlyNames.plain, module.visuals[bar], module.levelLabels[uf]
    assert(plain[uf] and private.UnitKinds[uf] == "friendlyPlayer" and module.roles[bar] == nil
        and not (label and label:IsShown()) and not (visual and visual.fill and visual.fill:IsShown()),
        "a names-only friendly player was painted beyond its name")
    -- The name size reaches a names-only plate and follows a change of the setting.
    assert(name.fontSize == 14, "a names-only friendly player ignored the name size")
    module.config.friendlyNameSize = 20
    module:Refresh()
    assert(plain[uf] and name.fontSize == 20, "a names-only friendly player kept its old name size")
    module.config.friendlyNameSize = 14
    module:Refresh()
    local count = 0
    local function Instructions(fn)
        count = 0
        debug.sethook(function() count = count + 1 end, "", 1)
        fn()
        debug.sethook()
        return count
    end
    local added = Instructions(Readd)
    local faction = Instructions(function() events.UNIT_FACTION(module, "UNIT_FACTION", "nameplate1") end)
    print(("names-only friendly player: add %d, UNIT_FACTION %d instructions"):format(added, faction))
    assert(added <= 1050 and faction <= 150, "a names-only friendly player cost " .. added .. " / " .. faction .. " instructions")
    module.config.friendlyRealm = 2
    module:Refresh()
    assert(cvars.nameplateShowFriendlyRealmName == "1", "names only overruled the realm's Show choice")
    -- Layout settings move only the name of a names-only plate (Layout.Lay): Blizzard hides its auras and castbar.
    -- The bar's return lays out the whole plate, also when no native UpdateAnchors comes first.
    local debuffs = Region()
    aura.DebuffListFrame = debuffs
    local restorePointer = StationaryPointer()
    local oldLook, oldTexture, oldEnabled = module.config.friendlyLook, module.config.friendlyMouseoverTexture, module.config.friendlyMouseoverTextureEnabled
    module.config.friendlyLook, module.config.friendlyMouseoverTexture, module.config.friendlyMouseoverTextureEnabled = 3, "hover-test", true
    module.config.friendlyNameOffsetY, module.config.friendlyAurasOffsetX, module.config.friendlyCastOffsetY = 3, 6, -4
    module:Refresh()
    Readd()
    local nameY = name.offsetY
    assert(plain[uf] and nameY and nameY ~= 0 and #debuffs.points == 1 and cast.offsetY ~= -4,
        "a names-only plate laid out the auras or castbar Blizzard hides, or lost its name offset")
    assert(not HoverTextureVisible(), "a name-only friendly player kept the mouseover texture")
    uf.showOnlyName = false
    fontHook(uf)
    assert(HoverTextureVisible(), "a friendly player regained its bar without its mouseover texture")
    restorePointer()
    module.config.friendlyLook, module.config.friendlyMouseoverTexture, module.config.friendlyMouseoverTextureEnabled = oldLook, oldTexture, oldEnabled
    assert(not plain[uf] and name.offsetY == nameY and debuffs.points[2] and debuffs.points[2][2] == uf.HealthBarsContainer
        and cast.offsetY == -4, "a friendly player shown with its bar again kept the names-only layout")
    module.config.friendlyNameOffsetY, module.config.friendlyAurasOffsetX, module.config.friendlyCastOffsetY = nil, nil, nil
    aura.DebuffListFrame = nil
    module:Refresh()
    assert(not plain[uf], "a friendly player shown with its bar again kept the names-only paint")
    UnitReaction, UnitCanAttack, UnitIsFriend, uf.showOnlyName, uf.isFriend, uf.isPlayer,
        module.config.friendly, module.config.friendlyNamesOnly, module.config.friendlyRealm = unpack(saved, 1, 9)
    badgeUnit.player = savedPlayer
    NS.NameplateKinds.Resolve(module.config)
    module:Refresh()
    Readd()
    scans = savedScans
end
-- The plate's secure UnitFrame can deny access in combat while the native
-- health bar and the addon's own anchor are both usable. Use the same target
-- as the skin, even if the target arrow itself is disabled.
do
    local old, before, reaction, bridge = module.config, scans, UnitReaction, NS.HostBridge.ClassPowerPlate
    local c, anchor, binds = {}, nil, 0
    for key, value in pairs(old) do c[key] = value end
    module.config = c
    c.enemyLook, c.neutralLook, c.enemy = 3, 3, true
    c.enemyTargetMarker, c.neutralTargetMarker = false, false
    c.enemyTargetClassResource, c.neutralTargetClassResource = true, true
    c.enemyTargetClassResourceWidth, c.neutralTargetClassResourceWidth = 121, 94
    c.enemyTargetClassResourceHeight, c.neutralTargetClassResourceHeight = 6, 8
    c.enemyTargetClassResourceY, c.neutralTargetClassResourceY = -6, -10
    NS.HostBridge.ClassPowerPlate = function()
        return function(frame) anchor, binds = frame, binds + 1 end
    end
    UnitReaction = function() return 4 end
    module:Refresh()
    assert(anchor and anchor.alpha == 0 and private.PlateScope(uf) == "neutral")
    targetUnit, combat = "nameplate1", true
    events.PLAYER_TARGET_CHANGED(module, "PLAYER_TARGET_CHANGED")
    assert(anchor.alpha == 1 and anchor.parent == bar and anchor.width == 94 and anchor.height == 8
        and anchor.points[1][5] == -10, "missing combo row on a targeted neutral in combat")
    local count = binds
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(binds == count and anchor.alpha == 1, "repeated add detached the visible row")
    UnitReaction = reaction
    events.UNIT_FACTION(module, "UNIT_FACTION", "nameplate1")
    assert(anchor.alpha == 1 and anchor.width == 121, "hostile target did not use Enemy geometry")
    targetUnit = nil
    events.PLAYER_TARGET_CHANGED(module, "PLAYER_TARGET_CHANGED")
    assert(anchor.alpha == 0, "points remained visible after losing the target")
    combat, module.config = false, old
    module:Refresh()
    NS.HostBridge.ClassPowerPlate, scans = bridge, before
end
hasMana = true
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].fill.color[2] == 0xbf / 255, "caster health fill missing")
classification = "rareelite"
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].fill.color[1] == 0x93 / 255, "rare health fill missing")
local elite = module.visuals[bar].elite
assert(elite:IsShown() and elite.atlas == "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star"
    and elite.text == nil and elite.points[1][3] == "LEFT"
    and elite.points[1][4] == -13 and elite.width == 14,
    "elite marker must use a texture outside the name, never a font glyph inside the bar")
module.config.enemyEliteMarker = false
module:Refresh()
assert(not elite:IsShown(), "disabled elite marker retained a fragment over the name")
module.config.enemyEliteMarker = true
module.config.enemyEliteMarkerSize = 20
module.config.enemyEliteOffsetX = -20
module:Refresh()
assert(elite:IsShown() and elite.width == 20 and elite.points[1][4] == -20,
    "elite marker size/offset did not refresh after changing the setting")
isBoss = true
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].fill.color[1] == 1, "boss health fill missing")
isBoss, classification, instanceType, unitLevel = false, "elite", "party", 91
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].fill.color[1] == 0x93 / 255, "lieutenant health fill missing")
unitLevel = 92
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].fill.color[1] == 1, "level-based boss health fill missing")
-- Lieutenants of one instance can differ in level: every lieutenant level
-- seen in the context counts, and plates classified before a lieutenant
-- was seen are classified again.
do
    local Roles = private.Roles
    local levels, lieutenant = { nameplate1 = 81 }, {}
    local unitLevelBefore, lieutenantBefore = UnitLevel, UnitIsLieutenant
    UnitLevel = function(unit) return unit == "player" and 90 or levels[unit] end
    UnitIsLieutenant = function(unit) return lieutenant[unit] == true end
    local reads = 0
    local classifyBefore = UnitClassification
    UnitClassification = function(unit) reads = reads + 1; return classifyBefore(unit) end
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(module.visuals[bar].fill.color[1] ~= 1, "an elite without a lieutenant below it took the boss color")
    levels.lieutenantA, lieutenant.lieutenantA = 80, true
    levels.lieutenantB, lieutenant.lieutenantB = 85, true
    assert(Roles.Classify("lieutenantA", "elite") == "Miniboss" and Roles.learnedLieutenant,
        "a lieutenant level was not learned")
    assert(Roles.Classify("lieutenantB", "elite") == "Miniboss", "a second lieutenant was not a miniboss")
    reads = 0
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(reads == 2 and not Roles.learnedLieutenant,
        "plates classified before a lieutenant level arrived were not classified again")
    assert(module.visuals[bar].fill.color[1] == 1, "an elite above an earlier lieutenant lost the boss color")
    levels.nameplate1 = 86
    assert(Roles.Classify("nameplate1", "elite") == "Boss", "an elite above the second lieutenant was no boss")
    -- The context these steps were built in (the last refresh saw no instance).
    local kind = instanceType
    instanceType = "none"
    Roles.RefreshContext()
    instanceType = kind
    assert(Roles.Classify("nameplate1", "elite") ~= "Boss" and not next(Roles.lieutenants),
        "a context change kept the lieutenant levels")
    UnitLevel, UnitIsLieutenant, UnitClassification = unitLevelBefore, lieutenantBefore, classifyBefore
end
unitLevel, instanceType = 90, "none"
questUnit = true
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].fill.color[1] == 1 and module.visuals[bar].fill.color[2] == 0x7e / 255,
    "quest objective health color missing")
assert(module.visuals[bar].quest:IsShown() and module.visuals[bar].quest.atlas == "QuestNormal"
    and module.visuals[bar].quest.text == nil, "quest marker must use a texture, not a font glyph")
questUnit, tappedUnit = false, true
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].fill.color[1] == 0x6e / 255, "tapped health color missing")
tappedUnit, focusUnit = false, "nameplate1"
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].fill.color[1] == 1 and module.visuals[bar].fill.color[2] == 0,
    "focus health color missing")
focusUnit, targetUnit = nil, "nameplate1"
events.PLAYER_FOCUS_CHANGED(module, "PLAYER_FOCUS_CHANGED")
local targetFontReads = name.fontReads
events.PLAYER_TARGET_CHANGED(module, "PLAYER_TARGET_CHANGED")
assert(name.fontReads == targetFontReads, "target change repainted nameplate typography")
local marker = module.visuals[bar].targetHost._msufBossTargetIndicator
assert(marker:IsShown() and marker.mirror:IsShown() and marker.width == 16
    and #marker.lines == 4 and marker._style == "DOUBLE_ARROW",
    "target arrows missing")
local initialTarget = NS.NameplateStyle.TargetConfig(module.config)
assert(marker.offsetX == initialTarget.bossTargetX and marker.offsetY == initialTarget.bossTargetY
    and marker.mirror.offsetX == -initialTarget.bossTargetX,
    "fresh target arrows ignored saved offsets while applying level clearance")
module.config.enemyTargetOffsetX = 9
module.config.enemyTargetOffsetY = -4
module:Refresh()
assert(marker.points[1][4] == -10
    and marker.points[1][5] == -4 and marker.offsetX == -10 and marker.offsetY == -4,
    "dragged target marker offsets did not reach the live skin")
local freshTargetVisual = {}
local freshTargetConfig = NS.NameplateStyle.TargetConfig(module.config)
local freshTarget = NS.NameplateStyle.PaintTarget(freshTargetVisual, bar, true, freshTargetConfig, uf, 0, 0)
assert(freshTarget.offsetX == freshTargetConfig.bossTargetX
    and freshTarget.offsetY == freshTargetConfig.bossTargetY
    and freshTarget.mirror.offsetX == -freshTargetConfig.bossTargetX,
    "fresh target renderer lost saved arrow position after reload")
local function RepaintTarget()
    local settings = NS.NameplateStyle.TargetConfig(module.config)
    NS.NameplateStyle.PaintTarget(freshTargetVisual, bar, true, settings, uf, 0, 0)
end
module.config.enemyTargetPrimaryOffsetX, module.config.enemyTargetPrimaryOffsetY = 8, 5
RepaintTarget()
assert(freshTarget.offsetX == -2 and freshTarget.offsetY == 1
    and freshTarget.mirror.offsetX == 10 and freshTarget.mirror.offsetY == -4, "primary drag also moved the mirror")
module.config.enemyTargetMirrorOffsetX, module.config.enemyTargetMirrorOffsetY = 6, -7
RepaintTarget()
assert(freshTarget.offsetX == -2 and freshTarget.offsetY == 1
    and freshTarget.mirror.offsetX == 16 and freshTarget.mirror.offsetY == -11, "mirror drag also moved the primary")
module.config.enemyTargetPrimaryOffsetX, module.config.enemyTargetPrimaryOffsetY = nil, nil
module.config.enemyTargetMirrorOffsetX, module.config.enemyTargetMirrorOffsetY = nil, nil
targetUnit = nil
targetFontReads = name.fontReads
events.PLAYER_TARGET_CHANGED(module, "PLAYER_TARGET_CHANGED")
assert(not module.visuals[bar].targetHost:IsShown() and name.fontReads == targetFontReads,
    "target change repainted unrelated visuals or left arrows visible")
module.config.enemyTankMode = true
isTank, grouped, onThreatList = true, true, true
NS.NameplateKinds.Resolve(module.config)
private.Roles.RefreshContext()
threatStatus = 3
local threatFontReads = name.fontReads
events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(module.visuals[bar].fill.color[1] == 1 and module.visuals[bar].fill.color[2] == 0x4d / 255,
    "tank lost-threat color missing")
assert(name.fontReads == threatFontReads, "threat color update repainted nameplate typography")
threatStatus = 2
events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(module.visuals[bar].fill.color[2] == 0xbd / 255, "tank warning color missing")
local unchangedTextureReads = bar.textureReads
events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(bar.textureReads == unchangedTextureReads,
    "unchanged threat role repainted the health skin")
-- Another group tank holds the mob: its own color instead of lost threat. A
-- restricted (secret) answer or the switch off keeps lost threat.
module.config.enemyOtherTankColor = "3fc77a"
otherTank, otherTankTanking, threatStatus = "party2", true, 3
NS.NameplateKinds.Resolve(module.config)
private.Roles.RefreshContext()
events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(module.visuals[bar].fill.color[2] == 0xc7 / 255, "a mob held by another tank lost its color")
otherTankTanking = "secret"
events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(module.visuals[bar].fill.color[1] == 1 and module.visuals[bar].fill.color[2] == 0x4d / 255,
    "a restricted tank answer must keep the lost-threat color")
otherTankTanking, module.config.enemyOtherTankEnabled = true, false
NS.NameplateKinds.Resolve(module.config)
private.Roles.RefreshContext()
events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(module.visuals[bar].fill:IsShown() and module.visuals[bar].fill.color[2] == 0x4d / 255,
    "the switched-off other-tank color must give way to the lost-threat color")
module.config.enemyOtherTankEnabled, otherTank = nil, nil
module.config.enemyTankMode, threatStatus = false, nil
instanceType = "none"
isBoss, classification, hasMana, questUnit, tappedUnit = false, "secret", "secret", "secret", "secret"
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].borderColor == "111418" and not module.visuals[bar].fill:IsShown(),
    "secret role must leave Blizzard's health fill and the plain border")
-- Keep the unit API and the simulated occupants in sync as this pooled
-- frame switches between hostile NPCs, friendly NPCs and actual players.
UnitReaction = function()
    if uf.isFriend == "secret" then return "secret" end
    return uf.isFriend and 5 or 2
end
UnitIsPlayer = function() return uf.isPlayer or badgeUnit.player end
uf.isFriend = true
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(name.fontSize == 14 and bar.barTexture.texture == "native-health"
    and cast.statusTexture.texture == "native-cast", "friend style not applied or native texture changed")
uf.isFriend = "secret"
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(not module.visuals[bar].back:IsShown(), "unknown faction retained a stale visual")
events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
assert(not module.visuals[bar].fill:IsShown() and module.activeUnits.nameplate1 == nil,
    "removed plate retained a role overlay")
uf.isFriend = false
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.activeUnits.nameplate1 == uf)
SetAuraClickthrough(true)
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(auraButton.mouseClickEnabled == false, "aura clickthrough did not reach pooled button")
local auraWrites = auraButton.mouseWrites
local pool=aura.auraItemFramePool
local enumerator, nextActive=pool.EnumerateActive, pool.GetNextActive
pool.GetNextActive=function(_,previous) if not previous then return auraButton end end
pool.EnumerateActive=function() error("GetNextActive allocated an iterator") end
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(auraButton.mouseWrites == auraWrites, "unchanged aura clickthrough repeated a protected setter")
pool.EnumerateActive, pool.GetNextActive = enumerator, nextActive
SetAuraClickthrough(false)
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(auraButton.mouseClickEnabled == true, "aura clickthrough did not restore native clicks")
do
    -- The combat-end refresh below is not part of the scan count checked later.
    local auraScans = scans
    auraButton.protected = true
    SetAuraClickthrough(true)
    combat = true
    local writes = auraButton.mouseWrites
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(auraButton.mouseWrites == writes and auraButton.mouseClickEnabled == true,
        "protected aura button changed its clicks in combat")
    assert(DeferredPlate(uf), "a protected aura button held back more than its own plate")
    combat = false
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    assert(auraButton.mouseClickEnabled == false, "protected aura button stayed clickable after combat")
    combat = true
    SetAuraClickthrough(false)
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(auraButton.mouseClickEnabled == false, "protected aura button restored its clicks in combat")
    local restore = assert(module.auraRestoreFrame, "no deferred aura restore after combat")
    assert(restore.events.PLAYER_REGEN_ENABLED, "deferred aura restore waits for no event")
    combat = false
    restore.scripts.OnEvent(restore, "PLAYER_REGEN_ENABLED")
    assert(auraButton.mouseClickEnabled == true and not restore.events.PLAYER_REGEN_ENABLED,
        "deferred aura restore did not hand the clicks back")
    -- An unprotected button follows the setting in combat.
    auraButton.protected = false
    SetAuraClickthrough(true)
    combat = true
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(auraButton.mouseClickEnabled == false, "unprotected aura button waited for combat end")
    SetAuraClickthrough(false)
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    combat = false
    assert(auraButton.mouseClickEnabled == true, "unprotected aura button kept click-through")
    ClearDeferred()
    scans = auraScans
end
-- Pool walks follow new buttons only (Auras.lua peaks): the 2026-10-07 raid
-- trace ran 1,716 walks in 60 s for 1,368 buttons. Blizzard's pool makes a
-- button only when all of its buttons are active and never touches their
-- mouse state, so a refresh with no more active buttons than the last
-- complete walk reads one GetNumActive and nothing else.
do
    local pool, saved = aura.auraItemFramePool, aura.auraItemFramePool
    local function Button()
        local button = Region()
        button.IsMouseClickEnabled = auraButton.IsMouseClickEnabled
        button.SetMouseClickEnabled = auraButton.SetMouseClickEnabled
        return button
    end
    local list, created, nexts, counts, reads = {}, {}, 0, 0, 0
    for i = 1, 4 do created[i] = Button() end
    for i = 1, 4 do
        local reader = created[i].IsMouseClickEnabled
        created[i].IsMouseClickEnabled = function(self) reads = reads + 1; return reader(self) end
    end
    pool = {
        GetNumActive = function() counts = counts + 1; return #list end,
        GetNextActive = function(_, current)
            nexts = nexts + 1
            if current == nil then return list[1] end
            for i = 1, #list do if list[i] == current then return list[i + 1] end end
        end,
    }
    aura.auraItemFramePool = pool
    SetAuraClickthrough(true)
    local refresh = assert(auraHooks.RefreshList, "no aura-list post-hook")
    local function Show(n)
        for i = #list, 1, -1 do list[i] = nil end
        for i = 1, n do list[i] = created[i] end
        nexts, counts, reads = 0, 0, 0
        refresh(aura, {})
        assert(nexts == 0 and counts == 0 and reads == 0, "work ran before the native pool finished")
        refresh(aura, aura.CrowdControlListFrame)
    end
    Show(2)
    assert(created[1].mouseClickEnabled == false and created[2].mouseClickEnabled == false and reads == 2,
        "the first walk missed an aura button")
    -- Blizzard re-acquires the same buttons (RefreshAuras: ReleaseAll, then Acquire).
    Show(2)
    assert(counts == 1 and nexts == 0 and reads == 0, "an unchanged pool was walked again: "
        .. nexts .. " GetNextActive, " .. reads .. " mouse reads")
    Show(1)
    assert(counts == 1 and nexts == 0 and reads == 0, "a smaller pool was walked again")
    Show(3)
    assert(nexts == 4 and created[3].mouseClickEnabled == false, "a new pooled button kept its clicks")
    -- The buttons this module made click-through (module.auraButtons) are
    -- not read again: only the new one is.
    assert(reads == 1, "a grown pool read its click-through buttons again: " .. reads .. " mouse reads")
    Show(3)
    assert(nexts == 0 and reads == 0, "the grown pool was walked again")
    -- A protected button in combat leaves the pool unfinished: the next refresh walks.
    created[4].protected = true
    combat = true
    Show(4)
    assert(created[4].mouseClickEnabled ~= false, "a protected button changed in combat")
    assert(DeferredPlate(uf), "a protected pooled button held back more than its own plate")
    Show(4)
    assert(nexts == 5 and reads == 1, "an unfinished pool was not walked again, or read its done buttons")
    combat = false
    Show(4)
    assert(created[4].mouseClickEnabled == false, "the protected button stayed clickable after combat")
    Show(4)
    assert(nexts == 0, "the finished pool was walked again")
    -- Restore hands the clicks back and forgets the peak: switching on again walks.
    SetAuraClickthrough(false)
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(created[1].mouseClickEnabled == true and created[4].mouseClickEnabled == true, "restore missed a pooled button")
    SetAuraClickthrough(true)
    Show(4)
    assert(nexts == 5 and created[1].mouseClickEnabled == false and created[4].mouseClickEnabled == false,
        "switching click-through on again skipped the restored buttons")
    created[4].protected = nil
    SetAuraClickthrough(false)
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    -- A refresh while click-through is off is not followed and may grow the
    -- pool unseen: it drops the pool's peak. Here no button needed a write
    -- (another addon made them click-through), so switching off had nothing
    -- to hand back; the button the pool made meanwhile then comes back
    -- among no more buttons than the old peak (Blizzard's pool stack).
    assert(next(module.auraButtons) == nil, "restore kept a pooled button")
    local extra = Button()
    created[1].mouseClickEnabled, created[2].mouseClickEnabled = false, false
    SetAuraClickthrough(true)
    Show(2)
    assert(next(module.auraButtons) == nil and reads == 2, "click-through buttons of another addon were changed")
    SetAuraClickthrough(false)
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    created[3] = extra
    Show(3)
    assert(nexts == 0 and extra.mouseClickEnabled ~= false, "click-through off walked or changed a pool")
    created[1], created[2] = extra, created[1]
    SetAuraClickthrough(true)
    Show(2)
    assert(extra.mouseClickEnabled == false, "a button made while click-through was off kept its clicks")
    SetAuraClickthrough(false)
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(extra.mouseClickEnabled == true, "restore missed the late pooled button")
    -- A walk a protected button left unfinished keeps no peak, not even the
    -- one before it: that button can come back among no more buttons than
    -- that peak, and the end of combat must still reach it.
    local poolScans, done, held = scans, Button(), Button()
    held.protected = true
    created[1], created[2], created[3] = done, extra, held
    SetAuraClickthrough(true)
    Show(2)
    combat = true
    Show(3)
    assert(held.mouseClickEnabled ~= false and DeferredPlate(uf), "a protected button changed or held back no plate")
    created[1], created[2] = held, done
    Show(2)
    combat = false
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    assert(held.mouseClickEnabled == false and not Deferred(),
        "the end of combat missed a protected button that came back below the old peak")
    SetAuraClickthrough(false)
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(held.mouseClickEnabled == true and done.mouseClickEnabled == true, "restore missed a pooled button")
    scans = poolScans
    ClearDeferred()
    aura.auraItemFramePool = saved
end
module.config.enemyRaidIcon = false
ConfigureStatus()
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(raidIcon:GetAlpha() == 0, "native raid icon was not hidden on an existing enemy plate")
module.active = false
module:Disable()
assert(raidIcon:GetAlpha() == 0.8, "disabling the module did not restore Blizzard's raid icon")
module.config.enemyRaidIcon = true
assert(scans == 5 and bar.barTexture.texture == "native-health"
    and not module.visuals[bar].back:IsShown(), "native frame was not restored")
assert(not module.visuals[bar].fill:IsShown() and name.font == "native-font" and name.fontSize == 10,
    "Jundies overlay or font remained after disabling")
assert(cast.statusTexture.texture == "native-cast" and cast.Background:GetAlpha() == .8,
    "disabling nameplates changed native cast rendering")
assert(events.NAME_PLATE_UNIT_ADDED and events.NAME_PLATE_UNIT_REMOVED and events.PLAYER_REGEN_ENABLED)
module.active = true
module.config.enemyRarityIcon = 3
module.config.enemyRaidIcon = false
module:Refresh()
assert(cvars.nameplateInfoDisplay == string.char(1, 67)
    and raidIcon:GetAlpha() == 0, "enemy icon switches did not hide native icons")
module.config.enemyRarityIcon = 2
module:Refresh()
assert(cvars.nameplateInfoDisplay == string.char(1, 71), "rarity icon switch lost health text flags")
module.config.enemyRarityIcon = 1
module.config.enemyRaidIcon = true
module:Refresh()
assert(cvars.nameplateInfoDisplay == string.char(1, 71) and raidIcon:GetAlpha() == 0.8,
    "native icon switches did not restore their prior state")
do
    uf.isFriend = true
    module.config.friendlyNpcRaidIcon, module.config.friendlyNpcRaidIconSize = false, 31
    ConfigureStatus()
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(raidIcon:GetAlpha() == 0 and raidFrame.width == 31 and raidFrame.height == 31,
        "friendly raid marker ignored its toggle or size")
    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    assert(raidIcon:GetAlpha() == .8 and raidFrame.width == 22 and raidFrame.height == 22,
        "recycled plate kept the friendly raid marker appearance")
    raidFrame.protected = true
    combat = true
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(raidFrame.width == 22 and raidIcon:GetAlpha() == .8, "protected marker changed in combat")
    combat = false
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    assert(raidFrame.width == 31 and raidIcon:GetAlpha() == 0, "marker update was lost at combat end")
    raidFrame.protected = false
    uf.isFriend = false
    module.config.friendlyNpcRaidIcon, module.config.friendlyNpcRaidIconSize = true, 22
    ConfigureStatus()
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    local isForbidden = NS.Safety.IsForbidden
    NS.Safety.IsForbidden = function(region)
        assert(region ~= raidFrame, "an untouched native raid icon was probed")
        return isForbidden(region)
    end
    private.Status.Raid(uf, "enemy")
    NS.Safety.IsForbidden = isForbidden
end
do
    local oldCreate, oldGetTime = CreateFrame, GetTime
    local listener, label, statusFrames = nil, nil, {}
    CreateFrame = function(kind, name, parent)
        local frame = oldCreate(kind, name, parent)
        if not parent then
            statusFrames[#statusFrames + 1] = frame
            listener = frame
        elseif parent == uf then
            local make = frame.CreateFontString
            frame.CreateFontString = function(self, ...) label = make(self, ...) return label end
        end
        return frame
    end
    GetTime = function() return now end
    context.Ticker = function() error("an AFK badge armed a ticker") end
    module.config.enemyStatusAFKTimer, module.config.enemyStatusAFKTimerSize = true, 11
    module.config.enemyStatusAFKTimerLayer, module.config.enemyStatusAFKTimerColor = 5, "ffffff"
    badgeUnit.player, afk = true, true
    ConfigureStatus()
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(label.parent:IsShown() and label.text == "0:00", "AFK timer did not start on the player plate")
    now = 96
    assert(label.text == "0:00", "AFK timer advanced between events")
    assert(listener.events.UPDATE_MOUSEOVER_UNIT and listener.events.PLAYER_TARGET_CHANGED,
        "inspection events were not registered")
    local nativeLookup = C_NamePlate.GetNamePlateForUnit
    C_NamePlate.GetNamePlateForUnit = function(unit)
        if unit == "mouseover" or unit == "target" then return plate end
        return nativeLookup(unit)
    end
    listener.scripts.OnEvent(listener, "UPDATE_MOUSEOVER_UNIT")
    assert(label.text == "1:06", "hover did not refresh the AFK sample")
    afk = "secret"
    listener.scripts.OnEvent(listener, "PLAYER_FLAGS_CHANGED", "nameplate1")
    assert(not label.parent:IsShown(), "restricted AFK state kept its timer visible")
    now, afk = 100, true
    listener.scripts.OnEvent(listener, "PLAYER_TARGET_CHANGED")
    assert(label.parent:IsShown() and label.text == "1:10", "selection lost the sample's original start")
    afk = false
    listener.scripts.OnEvent(listener, "UNIT_FLAGS", "nameplate1")
    assert(not label.parent:IsShown(), "leaving AFK did not hide its sample")
    C_NamePlate.GetNamePlateForUnit = nativeLookup
    afk = true
    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(label.text == "0:00", "recycled plate inherited the previous AFK start")
    local c, wasFriendly = module.config, module.config.friendly
    c.friendly, c.friendlyStatusCombat = true, true
    c.friendlyStatusCombatSize, c.friendlyStatusCombatLayer = 11, 5
    ConfigureStatus()
    uf.isFriend = true
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    local isPlayer = UnitIsPlayer
    UnitIsPlayer = function() error("an enemy AFK event inspected a friendly plate with AFK off") end
    listener.scripts.OnEvent(listener, "PLAYER_FLAGS_CHANGED", "nameplate1")
    UnitIsPlayer = isPlayer
    c.friendly, c.friendlyStatusCombat = wasFriendly, false
    uf.isFriend = false
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    c.enemyStatusAFKTimer, c.enemyStatusCombat = false, true
    c.enemyStatusCombatSize, c.enemyStatusCombatLayer = 11, 5
    ConfigureStatus()
    private.Status.Apply(uf, "enemy", "nameplate1")
    assert(not label.parent:IsShown(), "turning AFK off left a badge")
    local hide = label.parent.Hide
    label.parent.Hide = function() error("an already disabled badge was hidden again") end
    private.Status.Apply(uf, "enemy", "nameplate1")
    listener.scripts.OnEvent(listener, "UNIT_FLAGS", "nameplate1")
    label.parent.Hide = hide

    c.enemyStatusCombat, badgeUnit.player, afk = false, false, false
    ConfigureStatus()
    assert(not label.parent:IsShown() and not next(listener.events), "disabled status kept event subscriptions")
    assert(not private.Status.Paint and not private.Status.Restore, "disabled status kept its paint or restore path")
    -- The Dead badge follows UNIT_HEALTH: only the nameplate tokens, four to a frame, never every unit,
    -- reusing the shared plate-unit event frame pool instead of allocating a second pool.
    local extraMade = 0
    CreateFrame = function(...)
        extraMade = extraMade + 1
        local frame = oldCreate(...)
        statusFrames[#statusFrames + 1] = frame
        return frame
    end
    c.enemyStatusDead, c.enemyStatusDeadSize, c.enemyStatusDeadLayer = true, 11, 5
    ConfigureStatus()
    assert(extraMade == 0, "the Dead badge allocated a duplicate frame pool (" .. extraMade .. " frames)")
    assert(not listener.events.UNIT_HEALTH, "the Dead badge listened to UNIT_HEALTH of every unit")
    local tokens = {}
    for _, frame in ipairs(statusFrames) do
        assert(not (frame.events and frame.events.UNIT_HEALTH), "a frame listened to UNIT_HEALTH of every unit")
        for _, token in ipairs(frame.unitEvents and frame.unitEvents.UNIT_HEALTH or {}) do tokens[token] = true end
        assert(#(frame.unitEvents and frame.unitEvents.UNIT_HEALTH or {}) <= 4, "a frame took more than four unit tokens")
    end
    for _, token in ipairs(S.NameplateUnits) do assert(tokens[token], token .. " lost its UNIT_HEALTH event") end
    c.enemyStatusDead = false
    ConfigureStatus()
    for _, frame in ipairs(statusFrames) do assert(not frame.unitEvents, "a disabled Dead badge kept UNIT_HEALTH registered") end
    CreateFrame, GetTime, context.Ticker = oldCreate, oldGetTime, nil
end
module.config.enemyTextMode, module.config.enemyRarityIcon = 1, 3
module:Refresh()
assert(cvars.nameplateInfoDisplay == string.char(1),
    "hiding the rarity icon while keeping Blizzard health text did not restore the original text flags")
module.config.enemyTextMode, module.config.enemyRarityIcon = 4, 1
module:Refresh()
assert(cvars.nameplateInfoDisplay == string.char(1, 71),
    "reverting the rarity switch did not restore the native icon with Jundies health text")
module.config.enemyNameOffsetX, module.config.enemyNameOffsetY = 22, -6
module.config.enemyCastOffsetX, module.config.enemyCastOffsetY = 0, -10
module:Refresh()
assert(layoutHook and Placed(name, 1, 4) == 22 and Placed(name, 1, 5) == -6
    and Placed(cast, 1, 5) == -10, "preview layout offsets did not reach Blizzard's regions")
layoutHook(uf)
assert(Placed(name, 1, 4) == 22, "layout post-hook accumulated an offset")
-- Emulate Blizzard rebuilding its anchors; the addon only receives the hook.
name:ClearAllPoints()
name:SetPoint("CENTER", nativeAnchor, "CENTER", 4, 2)
layoutHook(uf)
assert(Placed(name, 1, 4) == 26 and Placed(name, 1, 5) == -4, "native reanchor lost the custom offset")
combat = true
module.config.enemyNameOffsetX = 40
module:Refresh()
assert(Placed(name, 1, 4) == 26, "layout moved a native region in combat")
combat = false
events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
assert(Placed(name, 1, 4) == 44, "deferred layout change did not apply after combat")
-- A combat-time native layout can reset displacement before the deferred pass.
combat = true
name.offsetX, name.offsetY = 0, 0
layoutHook(uf)
assert(name.offsetX == 0, "layout post-hook wrote during combat")
combat = false
events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
assert(Placed(name, 1, 4) == 44, "native combat reset bypassed the offset cache on resume")
local layoutWrites = name.offsetWrites
events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
assert(name.offsetWrites == layoutWrites, "unit data events rewrote unchanged geometry")
module.config.enemyNameOffsetX, module.config.enemyNameOffsetY = 0, 0
module.config.enemyCastOffsetY = 0
module:Refresh()
assert(Placed(name, 1, 4) == 4 and Placed(name, 1, 5) == 2 and Placed(cast, 1, 5) == 0,
    "reset did not restore the latest Blizzard anchors")
module.active = false
module:Disable()
-- New plates, cast skins and fonts must work on first appearance IN combat.
module.active, combat = true, true
classification, hasMana, isBoss, questUnit, tappedUnit, threatStatus = "normal", false, false, false, false, nil
isTank, grouped, onThreatList = false, false, false
module.config.enemyTankMode = false
module.visuals[bar] = nil
module:Refresh()
assert(module.visuals[bar].fill:IsShown(),
    "first combat appearance deferred the health skin until combat ended")
assert(name.fontSize == 12 and cvars.nameplateShowCastBars == "1")
combat = false
do
    local visual = module.visuals[bar]
    local writes = 0
    local saved = {}
    for _, texture in ipairs({ visual.back, visual.fill, visual.elite, visual.quest }) do
        local methods = { Show = texture.Show, Hide = texture.Hide, SetShown = texture.SetShown }
        saved[texture] = methods
        for method, original in pairs(methods) do
            texture[method] = function(self, ...)
                writes = writes + 1
                original(self, ...)
            end
        end
    end
    module:Refresh()
    assert(writes == 0, "the same style rewrote visibility on Suite-owned textures")
    for texture, methods in pairs(saved) do
        for method, original in pairs(methods) do texture[method] = original end
    end
end

-- Focus disabled falls back to base type; tapped is independent of quest colors.
focusUnit = "nameplate1"
module.config.enemyFocusEnabled = false
module:Refresh()
assert(module.roles[bar] == "Melee", "disabled focus rule swallowed the base role")
focusUnit, tappedUnit = nil, true
module.config.enemyQuestColors = false
NS.NameplateKinds.Resolve(module.config)
events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
assert(module.roles[bar] == "Tapped", "tapped color incorrectly required quest colors")
tappedUnit = false

-- EQoL uses lead threat for tanks: zero is safe, not lost. Warnings also work for damage/healers.
isTank, grouped, onThreatList = true, true, true
uf.optionTable = { usePlayerForAggroHighlightThreat = true }
module.config.enemyTankMode, module.config.enemyTankModeColor = true, "26d9ff"
NS.NameplateKinds.Resolve(module.config)
events.GROUP_ROSTER_UPDATE(module, "GROUP_ROSTER_UPDATE")
threatStatus = 0
events.UNIT_THREAT_LIST_UPDATE(module, "UNIT_THREAT_LIST_UPDATE", "nameplate1")
assert(module.roles[bar] == "TankMode", "safe tank aggro did not use the separate tank color")
assert(threatCalls[#threatCalls][1] == "lead" and threatCalls[#threatCalls][2] == "player"
    and threatCalls[#threatCalls][3] == "nameplate1", "tank threat did not follow Blizzard's nameplate API")
onThreatList = false
events.UNIT_THREAT_LIST_UPDATE(module, "UNIT_THREAT_LIST_UPDATE", "nameplate1")
assert(module.roles[bar] == "Melee", "unengaged mob was colored as safe tank aggro")
-- Restricted threat values: the list is unknown, so no tank color and no error.
onThreatList = "secret"
events.UNIT_THREAT_LIST_UPDATE(module, "UNIT_THREAT_LIST_UPDATE", "nameplate1")
assert(module.roles[bar] == "Melee", "a secret threat status counted as safe tank aggro")
onThreatList = false
isTank, threatStatus = false, 3
events.PLAYER_ROLES_ASSIGNED(module, "PLAYER_ROLES_ASSIGNED")
assert(module.roles[bar] == "ThreatLost", "damage/healer taking aggro was not highlighted")
assert(threatCalls[#threatCalls][1] == "situation" and threatCalls[#threatCalls][2] == "player"
    and threatCalls[#threatCalls][3] == "nameplate1", "damage threat did not follow Blizzard's nameplate API")
module.config.enemyThreatLostEnabled = false
NS.NameplateKinds.Resolve(module.config)
events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(module.roles[bar] == nil, "disabled threat override concealed Blizzard's active threat color")
threatStatus = "secret"
events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(module.roles[bar] == "Melee" and module.visuals[bar].fill:IsShown()
    and module.visuals[bar].fill.color[1] == 0xbe / 255,
    "secret threat suppressed the ordinary NPC color")
uf.optionTable = nil
events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(threatCalls[#threatCalls][1] == "situation" and threatCalls[#threatCalls][2] == "nameplate1"
    and threatCalls[#threatCalls][3] == nil,
    "default threat mode used the player-pair API without Blizzard's nameplate option")
threatStatus, grouped, instanceType = nil, false, "arena"
events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
assert(module.roles[bar] == nil, "PvP inherited NPC role colors")
instanceType = "none"
events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
UnitPlayerControlled = function() return true end
events.UNIT_FACTION(module, "UNIT_FACTION", "nameplate1")
assert(module.roles[bar] == nil, "player-controlled pet received an NPC type color")
UnitPlayerControlled = function() return "secret" end
events.UNIT_FACTION(module, "UNIT_FACTION", "nameplate1")
assert(module.roles[bar] == "Melee", "secret player-control hint suppressed an NPC role")
UnitPlayerControlled = PlayerControlled

-- Role tint is an owned overlay; no user texture may replace Blizzard's fill.
module.config.enemyRoleColors = false
module:Refresh()
assert(bar.barTexture.texture == "native-health" and not module.visuals[bar].fill:IsShown())
focusUnit = "nameplate1"
events.PLAYER_FOCUS_CHANGED(module, "PLAYER_FOCUS_CHANGED")
assert(bar.barTexture.texture == "native-health", "focus changed Blizzard's native texture")
module.config.enemyRoleColors = true
module.config.enemyFocusEnabled = true
module:Refresh()
assert(module.roles[bar] == "Focus" and module.visuals[bar].fill:IsShown(),
    "focus role overlay was not restored")
module.config.enemyRoleColors = false
module.config.enemyFocusEnabled = false

bar.barTexture:SetAtlas("new-native-atlas")
layoutHook(uf)
assert(bar.barTexture.atlas == "new-native-atlas", "layout altered Blizzard's native texture")
focusUnit = nil
events.PLAYER_FOCUS_CHANGED(module, "PLAYER_FOCUS_CHANGED")
assert(bar.barTexture.atlas == "new-native-atlas", "former focus altered Blizzard's native texture")
module:Refresh()
assert(bar.barTexture.atlas == "new-native-atlas", "texture reset lost the latest native atlas")

module.config.enemyNativeHealthFillTexture = "normal-health"
module.config.enemyNativeFocusHealthFillTexture = "focus-health"
module:Refresh()
assert(bar.barTexture.texture == "normal-health")
focusUnit = "nameplate1"
events.PLAYER_FOCUS_CHANGED(module, "PLAYER_FOCUS_CHANGED")
assert(bar.barTexture.texture == "focus-health")
focusUnit = nil
events.PLAYER_FOCUS_CHANGED(module, "PLAYER_FOCUS_CHANGED")
assert(bar.barTexture.texture == "normal-health")
module.config.enemyNativeHealthFillTexture, module.config.enemyNativeFocusHealthFillTexture = nil, nil
module:Refresh()

-- Friendly target marker is attached to UnitFrame, also usable with a hidden health bar.
uf.isFriend, targetUnit = true, "nameplate1"
module.config.friendlyNpcTargetHideFriendly = false
NS.NameplateKinds.Resolve(module.config)
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(module.visuals[bar].targetHost:IsShown(), "friendly target marker option does nothing")
module.config.friendlyNpcTargetHideFriendly = true
module:Refresh()
assert(not module.visuals[bar].targetHost:IsShown())
uf.isFriend, targetUnit = false, nil

-- Font override off keeps Blizzard's locale face while SLUG/size/shadow still apply.
module.config.enemyCustomFont, module.config.enemyTextOutline, module.config.enemyTextShadow = false, 4, true
name:SetFont("locale-font", 10, "")
module:Refresh()
assert(name.font == "locale-font" and name.flags == "OUTLINE,SLUG" and name.shadow[4] == 1)
name:SetFont("updated-native-font", 14, "")
fontHook(uf)
assert(name.font == "updated-native-font" and name.fontSize == 12 and name.flags == "OUTLINE,SLUG")
name:SetShadowColor(0, 0, 0, 0.6)
fontHook(uf)
assert(name.shadow[4] == 1, "native frame-options reset left the cached shadow stale")
module.config.enemyTextEnabled = false
module:Refresh()
assert(name.font == "updated-native-font" and name.fontSize == 14 and name.flags == ""
    and name.shadow[4] == 0.6, "disabling typography did not restore Blizzard's latest font/shadow")

-- A return to the native pool releases all fields. The next unit can have
-- a different font, baseline, shadow, offset and tint on the very same region.
do
    local text, r = private.Text, Region()
    local style = { enabled = true, font = "custom-name", flags = "OUTLINE", shadow = true,
        shadowX = 2, shadowY = -3, color = { r = .1, g = .3, b = .5, a = .7 } }
    for i = 1, 3 do
        local native = "pool-" .. i
        r:SetFont(native, 10 + i, "MONOCHROME")
        r:SetTextColor(.25, .75, .5, 1)
        assert(text.Apply(r, style, 16, true, 12 + i))
        assert(r.font == style.font and r.fontSize == 16 and r.shadowOffset[2] == -3 and r.textColor[1] == .1)
        assert(text.Restore(r) and text.Restore(r))
        assert(r.font == native and r.fontSize == 10 + i and r.flags == "MONOCHROME" and r.textHeight == 12 + i
            and r.shadow[4] == .6 and r.shadowOffset[1] == 1 and r.shadowOffset[2] == -1
            and r.textColor[1] == .25 and r.textColor[2] == .75, "a recycled label retained another unit's styling")
    end
end

-- A health-only override must work even when the name retains its native
-- font. Use the real Suite renderer while keeping the fixture's font writer.
do
    local bridge = { Suite = {}, FontRendering = NS.FontRendering }
    local load = assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))
    setfenv(load, setmetatable({ _G = {} }, { __index = _G }))("Suite", bridge)
    S.FontFlags = bridge.Suite.FontFlags
    local cfg, region = module.config, bar.Text
    bar.Text = Region()
    bar.Text:SetFont("native-health", 11, "")
    cfg.enemyHealthTextStyleOverride, cfg.enemyHealthTextFont = true, "health-only"
    cfg.enemyHealthTextOutline, cfg.enemyHealthTextRendering = 3, 2
    cfg.enemyHealthTextShadow, cfg.enemyHealthTextShadowOpacity, cfg.enemyHealthTextShadowDistance = true, 45, 2
    module:Refresh()
    assert(bar.Text.font == "health-only" and bar.Text.flags == "THICKOUTLINE,MONOCHROME"
        and bar.Text.shadow[4] == .45 and bar.Text.shadowOffset[1] == 2 and name.font == "updated-native-font",
        "the health style did not paint independently of the name")
    cfg.enemyHealthTextStyleOverride = false
    module:Refresh()
    assert(bar.Text.font == "native-health" and bar.Text.shadow[4] == .6, "health relink retained stale effects")
    bar.Text = region
    cfg.enemyHealthTextStyleOverride, cfg.enemyHealthTextFont, cfg.enemyHealthTextOutline, cfg.enemyHealthTextRendering = nil, nil, nil, nil
    cfg.enemyHealthTextShadow, cfg.enemyHealthTextShadowOpacity, cfg.enemyHealthTextShadowDistance = nil, nil, nil
end

-- Layout, name limits and painting must share one fresh snapshot, including
-- a resolved nil when the plate follows its own local text settings.
do
    local text, kinds = NS.NameplateText, NS.NameplateKinds
    local shared, style = text.Shared, text.FontStyle
    local resolutions, names, casts = {}, {}, {}
    text.Shared = function(view)
        resolutions[view] = (resolutions[view] or 0) + 1
        return shared(view)
    end
    text.FontStyle = function(view, prefix, source)
        local counts = prefix:sub(-4) == "Cast" and casts or names
        counts[view] = (counts[view] or 0) + 1
        return style(view, prefix, source)
    end
    local view, saved = kinds.Views.enemy, {}
    for key, value in pairs(view) do saved[key] = value end
    view.look, view.enemy, view.nameFormattingEnabled = 1, true, true
    view.enemyNameStyleOverride, view.enemyHealthTextStyleOverride, view.enemyNameShorteningOverride = false, false, false
    view.enemyNameFormat, view.enemyNameMaxChars = 2, 11
    module:RefreshTextColors(false, true)
    local limit = assert(private.NameText.limits.enemy, "a local name limit must exercise the size calculation")
    assert(private.Text.sharedBy.enemy == nil and private.Text.healthStyles.enemy == private.Text.styles.enemy,
        "an unchanged local health label compiled a second style")
    -- This fixture has no host. A different local size and limit must be
    -- recompiled without claiming the host's native name-color hook.
    view.look, view.enemyTextEnabled, view.enemyNameSize, view.enemyNameMaxChars = 3, true, 17, 18
    module:RefreshTextColors(false, true)
    text.Shared, text.FontStyle = shared, style
    for _, scope in ipairs(kinds.List) do
        local settings = kinds.Views[scope]
        assert(resolutions[settings] == 2 and names[settings] == 2 and casts[settings] == 2,
            scope .. " resolved a font more than once per refresh or reused stale typography")
    end
    local current = private.Text.styles.enemy
    assert(private.Text.sharedBy.enemy == nil and current.enabled and current.size > 0
        and private.Text.healthStyles.enemy == current and private.NameText.limits.enemy ~= limit
        and private.NameText.limits.enemy.pixels == 18 * current.size * .6,
        "the name limit or inherited health label did not use the refreshed local style")
    for key in pairs(view) do view[key] = saved[key] end
end

-- Marker anchors and size are functional, not just catalog entries.
module.config.enemyEliteMarkerAnchor, module.config.enemyEliteMarkerSize = 4, 48
classification, unitLevel = "worldboss", -1
module:Refresh()
assert(module.visuals[bar].elite.points[1][3] == "TOPRIGHT" and module.visuals[bar].elite.width == 48
    and module.visuals[bar].elite.atlas == "worldquest-icon-boss")

-- Quest cache distinguishes completed, party and unknown objectives without polling.
local tooltipReads = 0
local lines = { { type = 1 }, { type = 3, leftText = "5/5" } }
C_TooltipInfo = { GetUnit = function() tooltipReads = tooltipReads + 1; return { lines = lines } end }
questUnit = true
private.Roles.ClearQuest()
assert(private.Roles.Quest("nameplate1") == false and private.Roles.Quest("nameplate1") == false and tooltipReads == 1)
lines = { { type = 1 }, { type = 2, leftText = "Party Member" }, { type = 3, leftText = "0/5" } }
private.Roles.ClearQuest()
assert(private.Roles.Quest("nameplate1") == false, "party quest was treated as our objective")
lines = { { type = 1 }, { type = 3, leftText = "4/5" } }
private.Roles.ClearQuest()
assert(private.Roles.Quest("nameplate1") == true)
lines = { { type = 1 }, { type = 3, leftText = "secret" } }
private.Roles.ClearQuest()
assert(private.Roles.Quest("nameplate1") == nil and private.Roles.quests.nameplate1 == nil,
    "inaccessible quest text was cached as a completed objective")
local beforeScans = scans
events.UNIT_THREAT_LIST_UPDATE(module, "UNIT_THREAT_LIST_UPDATE", "party1")
assert(scans == beforeScans and not events.UNIT_HEALTH, "unit metadata event triggered a global scan or health polling")
module:Disable()
assert(not module.visuals[bar].elite:IsShown())
-- Cast start/reuse is entirely native, including a plate created without a fill.
module.active = true
uf.isPlayer, uf.isFriend = false, false
cast.statusTexture = nil
module:Refresh()
assert(cast.statusTexture == nil and not cast.created)
combat = true
cast.statusTexture = Region()
cast.statusTexture:SetTexture("first-native-cast")
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(cast.statusTexture.texture == "first-native-cast")
cast.statusTexture = Region()
cast.statusTexture:SetTexture("next-native-cast")
events.UNIT_DISPLAYPOWER(module, "UNIT_DISPLAYPOWER", "nameplate1")
events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
assert(cast.statusTexture.texture == "next-native-cast" and not cast.created,
    "pooled cast was modified by the nameplate skin")
combat = false

-- Group name filtering is roster/event driven and restores the original alpha.
uf.isFriend, uf.isPlayer, grouped = true, true, false
name:SetAlpha(.7)
module.config.friendlyNamesOnly = 3
module:Refresh()
assert(name:GetAlpha() == 0 and cvars.nameplateShowOnlyNameForFriendlyPlayerUnits == "1")
local groupScans = scans
grouped = true
events.GROUP_ROSTER_UPDATE(module, "GROUP_ROSTER_UPDATE")
assert(name:GetAlpha() == .7 and scans == groupScans)
grouped = false
UnitInRaid = function() return 2 end
events.GROUP_ROSTER_UPDATE(module, "GROUP_ROSTER_UPDATE")
assert(name:GetAlpha() == .7, "raid member name hidden")
UnitInRaid = function() return "secret" end
events.GROUP_ROSTER_UPDATE(module, "GROUP_ROSTER_UPDATE")
assert(name:GetAlpha() == .7, "secret membership was used for filtering")
UnitInRaid = function() return nil end
    events.GROUP_ROSTER_UPDATE(module, "GROUP_ROSTER_UPDATE")
    assert(name:GetAlpha() == 0)
    module.config.friendlyNamesOnly = 4
    module:Refresh()
    assert(name:GetAlpha() == .7 and cvars.nameplateShowOnlyNameForFriendlyPlayerUnits == "0",
        "switching from group names to health bars did not restore the name and native bar")
    module.config.friendlyNamesOnly = 3
    module:Refresh()
    assert(name:GetAlpha() == 0 and cvars.nameplateShowOnlyNameForFriendlyPlayerUnits == "1")
    module:Disable()
assert(name:GetAlpha() == .7, "group filter not restored on disable")

-- The native classification texture is independently movable and reversible.
module.active, uf.isPlayer, uf.isFriend = true, false, false
module.config.enemyHealthOffsetX, module.config.enemyHealthOffsetY = 13, -4
module:Refresh()
assert(healthContainer.offsetX == 13 and healthContainer.offsetY == -4,
    "health drag did not move Blizzard's health container")
layoutHook(uf)
assert(healthContainer.offsetX == 13 and healthContainer.offsetY == -4,
    "Blizzard anchor rebuild lost the health position")
module.config.enemyHealthOffsetX, module.config.enemyHealthOffsetY = 0, 0
module:Refresh()
assert(healthContainer.offsetX == 0 and healthContainer.offsetY == 0,
    "reset did not restore Blizzard's health container")
local function HealthLeft()
    for _, point in ipairs(healthContainer.points) do
        if point[1] == "BOTTOMLEFT" then return point end
    end
end
module.config.enemyHealthWidthDelta, module.config.enemyHealthHeightDelta = 73, 7
module:Refresh()
assert(HealthLeft()[4] == -73 and healthContainer.height == 20,
    "enemy health width and height did not reach Blizzard's anchored bar")
layoutHook(uf)
assert(HealthLeft()[4] == -73 and healthContainer.height == 20,
    "Blizzard anchor rebuild lost enemy health dimensions")
module.config.enemyLook = 2
module:Refresh()
assert(HealthLeft()[4] == 0 and healthContainer.height == 13,
    "Blizzard look retained the custom enemy health dimensions")
module.config.enemyLook = 1
module:Refresh()
assert(HealthLeft()[4] == -73 and healthContainer.height == 20,
    "Jundies did not restore its enemy health dimensions")
uf.isFriend = true
module:Refresh()
assert(HealthLeft()[4] == 0 and healthContainer.height == 13,
    "enemy health dimensions leaked onto a friendly nameplate")
module.config.friendlyNpcHealthWidthDelta, module.config.friendlyNpcHealthHeightDelta = 28, 4
module:Refresh()
assert(HealthLeft()[4] == -28 and healthContainer.height == 17,
    "friendly health dimensions did not reach Blizzard's anchored bar")
layoutHook(uf)
assert(HealthLeft()[4] == -28 and healthContainer.height == 17,
    "Blizzard anchor rebuild lost friendly health dimensions")
module.config.friendlyNpcHealthWidthDelta, module.config.friendlyNpcHealthHeightDelta = 0, 0
module:Refresh()
assert(HealthLeft()[4] == 0 and healthContainer.height == 13,
    "friendly health dimensions did not restore the native anchors and height")
uf.isFriend = false
module:Refresh()
module.config.enemyHealthWidthDelta, module.config.enemyHealthHeightDelta = 0, 0
module:Refresh()
assert(HealthLeft()[4] == 0 and healthContainer.height == 13,
    "enemy health dimensions did not restore the native anchors and height")
local nativeElite = Region()
uf.ClassificationFrame = { classificationIndicator = nativeElite }
module.config.enemyClassificationOffsetX, module.config.enemyClassificationOffsetY = 17, -5
module:Refresh()
assert(Placed(nativeElite, 1, 4) == 17 and Placed(nativeElite, 1, 5) == -5)
layoutHook(uf)
assert(Placed(nativeElite, 1, 4) == 17)
module.config.enemyClassificationOffsetX, module.config.enemyClassificationOffsetY = 0, 0
module:Refresh()
assert(Placed(nativeElite, 1, 4) == 0 and Placed(nativeElite, 1, 5) == 0)

-- Modern Blizzard anchors the bar and spell name to the icon, while
-- Classic anchors the icon to the bar. Both must move as one cast group,
-- and an icon-only offset must not drag the progress bar along with it.
cast.Icon, cast.BorderShield, cast.CastTargetNameText, cast.Border = Region(), Region(), Region(), Region()
local function NativeCastAnchors(classic)
    NamePlateSetupOptions.useClassicCastBar = classic
    cast:ClearAllPoints(); cast.Icon:ClearAllPoints(); cast.Text:ClearAllPoints()
    cast.BorderShield:ClearAllPoints(); cast.CastTargetNameText:ClearAllPoints(); cast.Border:ClearAllPoints()
    cast.Border:SetPoint("CENTER", nativeAnchor, "CENTER", 0, 0)
    if classic then
        cast:SetPoint("TOPLEFT", nativeAnchor, "TOPLEFT", 0, 0)
        cast.Icon:SetPoint("LEFT", cast.Border, "LEFT", 0, 0)
        cast.Text:SetPoint("LEFT", cast, "LEFT", 2, 0)
        cast.BorderShield:SetPoint("RIGHT", cast, "RIGHT", 0, 0)
        cast.CastTargetNameText:SetPoint("TOPRIGHT", cast, "BOTTOMRIGHT", 0, 0)
    else
        cast:SetPoint("BOTTOM", cast.Icon, "TOP", 0, 0)
        cast:SetPoint("LEFT", nativeAnchor, "BOTTOMLEFT", 0, 0)
        cast:SetPoint("RIGHT", nativeAnchor, "BOTTOMRIGHT", 0, 0)
        cast.Icon:SetPoint("BOTTOMLEFT", nativeAnchor, "BOTTOMLEFT", 0, 0)
        cast.Text:SetPoint("LEFT", cast.Icon, "RIGHT", 2, 0)
        cast.BorderShield:SetPoint("RIGHT", cast.Icon, "RIGHT", 0, 0)
        cast.CastTargetNameText:SetPoint("LEFT", cast.Text, "RIGHT", 2, 0)
        cast.CastTargetNameText:SetPoint("RIGHT", cast, "RIGHT", -4, 0)
    end
end
NativeCastAnchors(false)
module.config.enemyCastOffsetX, module.config.enemyCastOffsetY = 20, -10
module.config.enemyCastIconOffsetX, module.config.enemyCastIconOffsetY = 9, -4
module.config.enemyCastTextOffsetX, module.config.enemyCastTextOffsetY = 5, 2
module:Refresh()
assert(Placed(cast, 1, 4) == -9 and Placed(cast, 1, 5) == 4
    and Placed(cast, 2, 4) == 20 and Placed(cast, 2, 5) == -10)
assert(Placed(cast.Icon, 1, 4) == 29 and Placed(cast.Icon, 1, 5) == -14)
assert(Placed(cast.Text, 1, 4) == -2 and Placed(cast.Text, 1, 5) == 6)
assert(Placed(cast.CastTargetNameText, 1, 4) == -3 and Placed(cast.CastTargetNameText, 1, 5) == -2)
layoutHook(uf)
assert(Placed(cast.Icon, 1, 4) == 29, "cast group drifted on repeated layout")
NativeCastAnchors(true)
layoutHook(uf)
assert(Placed(cast, 1, 4) == 20 and Placed(cast, 1, 5) == -10
    and Placed(cast.Icon, 1, 4) == 9 and Placed(cast.Icon, 1, 5) == -4,
    "Classic cast anchor direction compounded the drag offset")
module.config.enemyCastOffsetX, module.config.enemyCastOffsetY = 0, 0
module.config.enemyCastIconOffsetX, module.config.enemyCastIconOffsetY = 0, 0
module.config.enemyCastTextOffsetX, module.config.enemyCastTextOffsetY = 0, 0
module:Refresh()
assert(Placed(cast, 1, 4) == 0 and Placed(cast.Icon, 1, 4) == 0 and Placed(cast.Text, 1, 4) == 2)

-- Modern with spell name inside uses the opposite Icon -> bar dependency.
NamePlateSetupOptions.useClassicCastBar, NamePlateSetupOptions.spellNameInsideCastBar = false, true
cast:ClearAllPoints(); cast.Icon:ClearAllPoints(); cast.Text:ClearAllPoints()
cast.CastTargetNameText:ClearAllPoints()
cast:SetPoint("TOPLEFT", nativeAnchor, "TOPLEFT", 0, 0)
cast:SetPoint("BOTTOMRIGHT", nativeAnchor, "BOTTOMRIGHT", 0, 0)
cast.Icon:SetPoint("LEFT", cast, "LEFT", 0, 0)
cast.Text:SetPoint("LEFT", cast.Icon, "RIGHT", 2, 0)
cast.CastTargetNameText:SetPoint("LEFT", cast.Text, "RIGHT", 2, 0)
cast.CastTargetNameText:SetPoint("RIGHT", cast, "RIGHT", -4, 0)
layoutHook(uf)
module.config.enemyCastOffsetX, module.config.enemyCastOffsetY = 20, -10
module.config.enemyCastIconOffsetX, module.config.enemyCastIconOffsetY = 9, -4
module.config.enemyCastTextOffsetX, module.config.enemyCastTextOffsetY = 5, 2
module:Refresh()
assert(#cast.points == 2 and cast.offsetX == 20 and cast.offsetY == -10)
assert(cast.Icon.offsetX == 9 and cast.Icon.offsetY == -4)
assert(cast.Text.offsetX == -4 and cast.Text.offsetY == 6)
assert(Placed(cast.CastTargetNameText, 1, 4) == -3 and Placed(cast.CastTargetNameText, 2, 4) == -4,
    "moving the spell name dragged/stretched the spell target text")
module:Disable()
assert(cast.offsetX == 0 and cast.Icon.offsetX == 0 and cast.Text.offsetX == 0
    and cast.CastTargetNameText.points[1][4] == 2, "disable did not restore cast links/displacement")
module.active = true
module.config.enemyCastOffsetX, module.config.enemyCastOffsetY = 0, 0
module.config.enemyCastIconOffsetX, module.config.enemyCastIconOffsetY = 0, 0
module.config.enemyCastTextOffsetX, module.config.enemyCastTextOffsetY = 0, 0

-- The name, raid icon and classification must have independent offsets,
-- including a recycled enemy plate becoming a friendly names-only plate.
uf.RaidTargetFrame = Region()
uf.showOnlyName, uf.isFriend = true, true
module.config.friendlyNpcNameOffsetX, module.config.friendlyNpcNameOffsetY = 16, 3
module.config.friendlyNpcRaidIconOffsetX, module.config.friendlyNpcRaidIconOffsetY = 4, -6
module.config.friendlyNpcClassificationOffsetX, module.config.friendlyNpcClassificationOffsetY = 7, 2
module:Refresh()
assert(name.offsetX == 16 and name.offsetY == 3)
-- Under Keep Blizzard an NPC on Blizzard's name-only plate takes its NPC (reaction) color: the
-- paint reaches FriendlyNames through SyncNPCHealth, with no Name only display enabled.
assert(name.textColor and name.textColor[1] == 0 and name.textColor[2] == 1 and name.textColor[3] == 0
    and name.vertexColor and name.vertexColor[1] == 0 and name.vertexColor[2] == 1 and name.vertexColor[3] == 0,
    "a friendly NPC on Blizzard's name-only plate kept its native name color")
assert(uf.RaidTargetFrame.offsetX == -12 and uf.RaidTargetFrame.offsetY == -9)
assert(nativeElite.offsetX == 3 and nativeElite.offsetY == 8)
uf.isFriend = false
events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(name.offsetX == 0 and uf.RaidTargetFrame.offsetX == 0 and nativeElite.offsetX == 0,
    "recycled plate retained the friendly drag layout")
uf.showOnlyName = false

-- Moving health text must not pull the name's right edge; moving an above-bar
-- name must not pull the debuff list's bottom anchor along with it.
NamePlateSetupOptions.unitNameAnchorStyle = 2
debuffPadding = 6
bar.LeftText = Region()
aura.DebuffListFrame = Region()
name:ClearAllPoints()
name:SetPoint("BOTTOMLEFT", nativeAnchor, "TOPLEFT", 0, 2)
name:SetPoint("RIGHT", bar.Text, "LEFT", -2, 0)
aura.DebuffListFrame:ClearAllPoints()
aura.DebuffListFrame:SetPoint("LEFT", nativeAnchor, "LEFT", 0, 0)
aura.DebuffListFrame:SetPoint("BOTTOM", name, "TOP", 0, 6)
layoutHook(uf)
module.config.enemyNameOffsetX, module.config.enemyNameOffsetY = 15, -3
module.config.enemyHealthTextOffsetX, module.config.enemyHealthTextOffsetY = -12, 5
module.config.enemyAurasOffsetX, module.config.enemyAurasOffsetY = 2, 8
module:Refresh()
assert(Placed(name, 2, 4) == 25 and Placed(name, 2, 5) == -8)
assert(bar.LeftText.offsetX == -12 and bar.LeftText.offsetY == 5)
assert(Placed(aura.DebuffListFrame, 1, 4) == 2 and Placed(aura.DebuffListFrame, 2, 4) == -13
    and Placed(aura.DebuffListFrame, 2, 5) == 17)
assert(aura.DebuffListFrame.offsetX == nil and aura.DebuffListFrame.offsetY == nil,
    "debuff positioning must preserve both native anchor bases")
do
    local c, lane, icon = module.config, aura.DebuffListFrame, auraButton
    local access, oldHeight, oldParent = canaccesstable, NamePlateConstants.AURA_ITEM_HEIGHT, icon.GetParent
    local oldBuff, oldDebuff = c.auraEnemyBuffClickthrough, c.auraEnemyDebuffClickthrough
    canaccesstable = function(f) return not f.denied end
    NamePlateConstants.AURA_ITEM_HEIGHT = 25
    lane.stride, icon.layoutIndex = 8, 2
    function icon:GetParent() return lane end
    icon:ClearAllPoints()
    icon:SetPoint("BOTTOMLEFT", lane, "BOTTOMLEFT", 25, 0)
    c.auraEnemyDebuffAnchor, c.auraEnemyDebuffGrowth = 4, 2
    c.auraEnemyDebuffPerRow, c.auraEnemyDebuffGap = 2, 3
    c.auraEnemyBuffClickthrough, c.auraEnemyDebuffClickthrough = 3, 2
    module:Refresh()
    local first, bottom = lane.points[1], lane.points[2]
    assert(first[2] == bar and first[3] == "TOPRIGHT" and first[4] == 2 and bottom[2] == bar and bottom[5] == 8,
        "debuff anchor should use the health bar independently of the name")
    assert(icon.points[1][4] == -53 and #icon.points == 1 and lane.stride == 8 and lane.layoutFramesGoingRight == nil,
        "second icon did not grow left or wrote the Blizzard grid")
    local refresh = assert(auraHooks.RefreshList)
    local pool, reads = aura.auraItemFramePool, 0
    local nextActive = pool.GetNextActive
    function pool:GetNextActive(button)
        reads = reads + 1
        return nextActive(self, button)
    end
    icon.layoutIndex = 3
    refresh(aura, lane)
    assert(icon.points[1][4] == -53, "grid ran before the final list")
    refresh(aura, aura.CrowdControlListFrame)
    assert(icon.points[1][4] == -25 and icon.points[1][5] == 28, "third icon did not wrap upward")
    assert(reads == 2 and not icon:IsMouseClickEnabled(), "mixed mouse settings and grid must share one pass")
    local oldContext = aura.CanBeAccessedInContext
    aura.CanBeAccessedInContext = function() return false end
    private.Auras.Apply(uf)
    assert(reads == 2 and DeferredPlate(uf), "a previously observed frame exposed its pool after access was denied")
    aura.CanBeAccessedInContext = oldContext
    ClearDeferred()
    pool.GetNextActive = nextActive
    local before = icon.points[1]
    combat, icon.protected, icon.layoutIndex = true, true, 1
    refresh(aura, aura.CrowdControlListFrame)
    assert(before == icon.points[1] and DeferredPlate(uf), "protected combat icon moved")
    icon.protected, icon.layoutIndex = false, "secret"
    refresh(aura, aura.CrowdControlListFrame)
    assert(before == icon.points[1], "used a secret slot")
    icon.layoutIndex, icon.denied = 1, true
    refresh(aura, aura.CrowdControlListFrame)
    assert(before == icon.points[1], "touched an inaccessible icon")
    combat, icon.denied = false, nil
    events.PLAYER_REGEN_ENABLED(module)
    assert(icon.points[1][4] == -25 and icon.points[1][5] == 0, "missing post-combat retry")
    private.Auras.SyncGrid(uf, "neutral")
    assert(icon.points[1][4] == 0, "faction change retained the enemy grid")
    private.Auras.SyncGrid(uf, "enemy")
    assert(icon.points[1][4] == -25, "enemy grid did not rebind")
    icon.layoutIndex, lane.stride = 7, 6
    c.auraEnemyBuffGap, icon.denied = 4, true
    c.auraEnemyDebuffAnchor, c.auraEnemyDebuffGrowth, c.auraEnemyDebuffPerRow, c.auraEnemyDebuffGap = nil, nil, nil, nil
    module:Refresh()
    assert(icon.points[1][4] == -25, "denied reset changed a protected slot")
    icon.denied = nil
    events.PLAYER_REGEN_ENABLED(module)
    assert(icon.points[1][4] == 0 and icon.points[1][5] == 25 and lane.points[2][2] == name, "native grid did not restore")
    c.auraEnemyBuffGap, c.auraEnemyBuffClickthrough, c.auraEnemyDebuffClickthrough = nil, oldBuff, oldDebuff
    module:Refresh()
    before = icon.points[1]
    refresh(aura, aura.CrowdControlListFrame)
    assert(icon.points[1] == before, "default layout wrote an icon")
    canaccesstable, NamePlateConstants.AURA_ITEM_HEIGHT, icon.GetParent = access, oldHeight, oldParent
    icon.layoutIndex, lane.stride = nil, nil
end
do
    -- The CVar registry can call the function it copied before the plate's first hook.
    local before = #queuedTimers
    events.CVAR_UPDATE(module, "CVAR_UPDATE", "nameplateDebuffPadding")
    events.CVAR_UPDATE(module, "CVAR_UPDATE", "nameplateDebuffPadding")
    assert(#queuedTimers == before + 1, "padding updates did not coalesce")
    name:SetPoint("RIGHT", bar.Text, "LEFT", -2, 0)
    queuedTimers[#queuedTimers]()
    assert(Placed(name, 2, 4) == 25, "first-unit CVar callback lost the name link")
end
module:Disable()
assert(name.points[2][4] == -2 and name.points[2][5] == 0 and name.offsetX == 0
    and aura.DebuffListFrame.points[2][4] == 0 and aura.DebuffListFrame.points[2][5] == 6)
module.active = true
module.config.enemyNameOffsetX, module.config.enemyNameOffsetY = 0, 0
module.config.enemyHealthTextOffsetX, module.config.enemyHealthTextOffsetY = 0, 0
module.config.enemyAurasOffsetX, module.config.enemyAurasOffsetY = 0, 0

-- With health text inside the bar, the name spans the container independently.
NamePlateSetupOptions.healthTextInsideBarWhenNameAboveHealthBar = true
NamePlateSetupOptions.nameJustificationWhenAboveHealthBar = "LEFT"
uf.PlayerLevelDiffFrame = Region()
name:ClearAllPoints()
name:SetPoint("BOTTOMLEFT", nativeAnchor, "TOPLEFT", 0, 2)
name:SetPoint("RIGHT", nativeAnchor, "RIGHT", 0, 0)
module.config.enemyHealthTextOffsetX = 10
module:Refresh()
assert(#name.points == 2 and name.points[2][2] == nativeAnchor)
NamePlateSetupOptions.healthTextInsideBarWhenNameAboveHealthBar = false
uf.PlayerLevelDiffFrame:Hide()
name:ClearAllPoints()
name:SetPoint("BOTTOMLEFT", nativeAnchor, "TOPLEFT", 0, 2)
name:SetPoint("RIGHT", bar.Text, "LEFT", -2, 0)
layoutHook(uf)
assert(#name.points == 2 and name.points[2][1] == "RIGHT" and name.points[2][4] == -12)
module:Disable()
assert(name.points[2][1] == "RIGHT" and name.points[2][4] == -2)
NamePlateSetupOptions.nameJustificationWhenAboveHealthBar = nil
module.config.enemyHealthTextOffsetX = 0
module.active = true

-- Shape/layout/anchor/direction use the actual MSUF boss renderer.
targetUnit = "nameplate1"
do
    local style, visual = NS.NameplateStyle, {}
    local function draw(choice, layout, direction, tint)
        local cfg = style.TargetConfig({ enemyTargetStyle = choice, enemyTargetLayout = layout,
            enemyTargetDirection = direction, enemyTargetColor = tint or "ff8000" })
        return assert(style.PaintTarget(visual, bar, true, cfg, uf))
    end
    local path = "Interface\\AddOns\\MSUF_Suite\\Media\\Nameplates\\"
    for _, file in ipairs({ "Chevron.tga", "ChevronDouble.tga", "ChevronTriple.tga" }) do
        local handle = assert(io.open(root .. "/MSUF_Suite/Media/Nameplates/" .. file, "rb"))
        local bytes = handle:read("*a")
        handle:close()
        assert(#bytes == 18 + 64 * 64 * 4 and bytes:byte(3) == 2 and bytes:byte(17) == 32
            and bytes:sub(13, 16) == string.char(64, 0, 64, 0), "invalid square RGBA target texture: " .. file)
    end
    assert(#style.TargetLabels == 25, "missing original MSUF marker choices")
    for choice = 16, 25 do
        local cfg = style.TargetConfig({ enemyTargetStyle = choice, enemyTargetMarkerSize = 22,
            enemyTargetLockRatio = false, enemyTargetHeight = 11, enemyTargetGap = 6, enemyTargetOutline = true,
            enemyTargetOutlineColor = "203040", enemyTargetOpacity = 70 })
        local m = assert(style.PaintTarget(visual, bar, true, cfg, uf))
        assert(m.width == 22 and m.height == 11 and m.mirror.height == 11 and cfg.primaryX == -28)
        assert(m._suiteAtlas.alpha == .7 and m._suiteOutline[1]:IsShown() and m.mirror._suiteOutline[1]:IsShown())
        local name = m._suiteAtlas.texture:match("([^\\]+%.tga)$")
        local file = assert(io.open(root .. "/MSUF_Suite/Media/Nameplates/" .. name, "rb"))
        assert(file:seek("end") == 18 + 64 * 64 * 4)
        file:close()
        assert(style.PaintTarget(visual, bar, true, cfg, uf) == m)
    end
    for _, choice in ipairs({ 12, 13 }) do
        local custom = style.TargetConfig({ enemyTargetStyle = choice, enemyTargetOutline = true })
        local m = style.PaintTarget(visual, bar, true, custom, uf)
        assert(m._suiteAtlas:IsShown() and not m.lines[1]:IsShown())
        draw(choice, 2, 1, "ffffff")
        assert(m.lines[1]:IsShown() and m.mirror.lines[1]:IsShown(), "resetting the outline hid the original line marker")
        style.PaintTarget(visual, bar, true, custom, uf)
        for _, outlined in ipairs({ true, false }) do
            local border = style.TargetConfig({ enemyTargetStyle = 9, enemyTargetOutline = outlined })
            style.PaintTarget(visual, bar, true, border, uf)
        end
        draw(choice, 2, 1, "ffffff")
        assert(m.lines[1]:IsShown() and m.mirror.lines[1]:IsShown(), "border-only kept the previous marker's hidden lines")
    end
    local top = style.TargetConfig({ enemyTargetLayout = 1, enemyTargetAnchor = 2, enemyTargetGap = 9 })
    assert(top.primaryY == 6, "spacing ignored single top anchor")
    local arrow = draw(10, 2)
    assert(arrow.height == 16 and not arrow._suiteOutline[1]:IsShown() and arrow._suiteAtlas.alpha == 1)
    local left, right = arrow._suiteAtlas, arrow.mirror._suiteAtlas
    assert(left and right and left.texture == path .. "Chevron.tga" and right.texture == left.texture,
        "single target arrow did not use the Suite chevron")
    assert(left.rotation == 0 and right.rotation == math.pi and left.vertexColor[2] == 128 / 255)
    assert(not arrow.lines[1]:IsShown() and not arrow.mirror.lines[1]:IsShown())
    for _, choice in ipairs({ 1, 10, 11, 14 }) do
        draw(choice, 2, 1, "ff8000")
        draw(choice, 2, 1, "2080ff")
        for _, texture in ipairs({ left, right }) do
            local r, g, b = texture:GetVertexColor()
            assert(texture:IsShown() and r == 32 / 255 and g == 128 / 255 and b == 1,
                "changing only the arrow color did not retint both sides")
        end
    end
    draw(1, 3)
    assert(left.texture == path .. "ChevronDouble.tga" and left.rotation == math.pi and right.rotation == 0)
    draw(11, 1, 3)
    assert(left.texture == path .. "ChevronTriple.tga" and left.rotation == math.pi / 2 and not arrow.mirror:IsShown())
    draw(14, 1, 4)
    assert(left.texture == path .. "Chevron.tga" and left.rotation == -math.pi / 2 and visual.targetBorder.borderShown)
    draw(2, 2)
    assert(left.atlas == "common-icon-forwardarrow" and not visual.targetBorder.borderShown)
    left:SetTexCoord(.2, .5, .2, .5)
    draw(10, 2)
    assert(arrow._suiteAtlas == left and left.coords[1] == 0 and left.coords[7] == 1 and not left.atlas)
    draw(12, 2)
    assert(not left:IsShown() and not right:IsShown() and arrow.lines[1]:IsShown() and arrow.mirror.lines[1]:IsShown())
end
module.config.enemyTargetStyle, module.config.enemyTargetLayout = 11, 3
module:Refresh()
marker = module.visuals[bar].targetHost._msufBossTargetIndicator
assert(marker._style == "TRIPLE_ARROW" and #marker.lines == 6 and marker._layout == "BOTH_OUT")
module.config.enemyTargetStyle, module.config.enemyTargetLayout = 12, 1
module.config.enemyTargetAnchor, module.config.enemyTargetDirection = 2, 3
module:Refresh()
assert(marker._style == "DIAMOND" and marker._anchor == "TOP" and marker._direction == "UP"
    and not marker.mirror:IsShown() and not marker.lines[5]:IsShown())
module.config.enemyTargetStyle = 2
module:Refresh()
assert(marker._suiteAtlas:IsShown() and not marker.lines[1]:IsShown())
module.config.enemyTargetStyle = 12
module:Refresh()
assert(not marker._suiteAtlas:IsShown() and marker.lines[1]:IsShown() and not marker.lines[5]:IsShown())
module.config.enemyTargetStyle = 9
module:Refresh()
assert(not marker:IsShown() and module.visuals[bar].targetBorder.edges[1]:IsShown())
do
    local style, visual = NS.NameplateStyle, {}
    local lines = style.TargetConfig({ enemyTargetStyle = 1 })
    local shifted = style.TargetConfig({ enemyTargetStyle = 1, enemyTargetOffsetX = 4 })
    local ring = style.TargetConfig({ enemyTargetStyle = 9 })
    local paint, paints = style.PaintBorder, 0
    style.PaintBorder = function(border, ...)
        if border == visual.targetBorder then paints = paints + 1 end
        return paint(border, ...)
    end
    local arrow = assert(style.PaintTarget(visual, bar, true, lines, uf))
    local border, host = visual.targetBorder, visual.targetHost
    assert(border and #border.edges == 4, "a later combat style switch needs all four edges preallocated")
    for _, edge in ipairs(border.edges) do assert(not edge:IsShown()) end
    style.PaintTarget(visual, bar, false, lines)
    assert(not host:IsShown())
    style.PaintTarget(visual, bar, true, shifted, uf)
    assert(host:IsShown() and arrow:IsShown() and arrow.mirror:IsShown())
    local inactivePaints = paints
    local oldCombat, protected, create = combat, uf.protected, host.CreateTexture
    combat, uf.protected = true, true
    host.CreateTexture = function() error("a combat style switch allocated border artwork") end
    style.PaintTarget(visual, bar, true, ring, uf)
    assert(not arrow:IsShown() and visual.targetBorder == border)
    for _, edge in ipairs(border.edges) do assert(edge:IsShown()) end
    style.PaintTarget(visual, bar, true, lines, uf)
    assert(arrow:IsShown() and arrow.mirror:IsShown())
    for _, edge in ipairs(border.edges) do assert(not edge:IsShown()) end
    style.PaintTarget(visual, bar, true, ring, uf)
    for _, edge in ipairs(border.edges) do assert(edge:IsShown()) end
    local transitions = paints - inactivePaints
    style.PaintTarget(visual, bar, true, style.TargetConfig({ enemyTargetStyle = 9, enemyTargetColor = "ff0000" }), uf)
    for _, edge in ipairs(border.edges) do
        assert(edge:IsShown() and edge.color[1] == 1 and edge.color[2] == 0 and edge.color[3] == 0)
    end
    host.CreateTexture, combat, uf.protected, style.PaintBorder = create, oldCombat, protected, paint
    print(("Target border: %d hidden-to-hidden paints, %d visible transitions, 4 reusable and recolored edges")
        :format(inactivePaints, transitions))
    assert(inactivePaints == 0 and transitions == 3 and paints == 4,
        "a hidden target border was repainted or missed a visible change")
end
module:Disable()

do
    module.active, uf.isFriend, uf.isPlayer = true, false, false
    module.config.enemyLook = 3
    module.config.enemyRoleColors, module.config.enemyQuestColors = true, false
    classification, unitLevel, targetUnit, focusUnit = "normal", 90, nil, nil
    local nativeTexture = bar.barTexture.texture
    module:Refresh()
    assert(bar.barTexture.texture == nativeTexture and module.visuals[bar].fill:IsShown(),
        "role skin replaced Blizzard's health texture")
    uf.isFriend = true
end

-- Friendly NPC markers and cast text have their own live settings and restore.
do
    local c = module.config
    c.friendlyNpcEliteMarker, c.friendlyNpcQuestMarker, questUnit = true, true, true
    c.friendlyNpcEliteOffsetX, c.friendlyNpcEliteOffsetY, c.friendlyNpcEliteMarkerSize = 23, 8, 19
    c.friendlyNpcQuestOffsetX, c.friendlyNpcQuestOffsetY = -30, 12
    c.friendlyNpcCastTextEnabled, c.friendlyNpcCastCustomFont, c.friendlyNpcCastTextShadow = true, true, true
    c.friendlyNpcCastFont, c.friendlyNpcCastSize, c.friendlyNpcCastOutline = "friendly-font", 18, 5
    classification, instanceType, focusUnit = "rareelite", "none", nil
    C_TooltipInfo = { GetUnit = function() return nil end }
    C_Secrets = { ShouldUnitIdentityBeSecret = function() return false end,
        ShouldAurasBeSecret = function() return false end }
    cast.Text:SetFont("friendly-native", 10, "")
    cast.CastTargetNameText:SetFont("friendly-target-native", 9, "")
    private.Roles.ClearQuest()
    module:Refresh()
    local visual = module.visuals[bar]
    assert(visual.elite:IsShown() and visual.elite.points[1][4] == 23 and visual.elite.width == 19
        and visual.quest:IsShown() and visual.quest.points[1][4] == -30, "friendly marker positions were not applied")
    assert(cast.Text.font == "friendly-font" and cast.Text.fontSize == 18 and cast.Text.flags == "THICKOUTLINE,SLUG"
        and cast.Text.shadow[4] == 1 and cast.CastTargetNameText.font == "friendly-font")
    c.friendlyNpcCastTextColorEnabled, c.friendlyNpcCastTextColor = true, "ff0000"
    c.friendlyNpcCastTargetColorEnabled, c.friendlyNpcCastTargetColor = true, "00ff00"
    c.friendlyNpcCastTimeColorEnabled, c.friendlyNpcCastTimeColor = true, "0000ff"
    c.friendlyNpcCastTextShadowOpacity, c.friendlyNpcCastTextShadowDistance = 35, 2
    module:Refresh()
    local timer = private.Text.styles.friendlyNpcCast.time.color
    assert(timer and cast.Text.textColor and cast.CastTargetNameText.textColor and cast.Text.textColor[1] == 1 and cast.Text.textColor[2] == 0
        and cast.CastTargetNameText.textColor[1] == 0 and cast.CastTargetNameText.textColor[2] == 1
        and timer.r == 0 and timer.g == 0 and timer.b == 1, "spell, target and timer tints leaked between cast labels")
    assert(cast.Text.shadow[4] == .35 and cast.Text.shadowOffset[2] == -2, "a shadow-only edit did not invalidate the cast")
    c.friendlyNpcCastTextColorEnabled, c.friendlyNpcCastTargetColorEnabled, c.friendlyNpcCastTimeColorEnabled = nil, nil, nil
    c.friendlyNpcCastTextShadowOpacity, c.friendlyNpcCastTextShadowDistance = nil, nil
    c.friendlyNpcCastTextEnabled = false
    c.friendlyNpcEliteMarker, c.friendlyNpcQuestMarker = false, false
    module:Refresh()
    assert(cast.Text.font == "friendly-native" and cast.CastTargetNameText.font == "friendly-target-native"
        and not visual.elite:IsShown() and not visual.quest:IsShown(), "friendly customizations were not reversible")
    c.friendlyNpcSkinEnabled, c.playerGuildNames, c.playerTitles = false, 2, 3
    NS.IsSecret = function(value) return not NS.Public(value) end
    module:Refresh()
    assert(cvars.nameplateShowFriendlyNpcs == "0" and cvars.UnitNamePlayerGuild == "1" and cvars.UnitNamePlayerPVPTitle == "0")
    c.friendlyNpcSkinEnabled, c.playerGuildNames, c.playerTitles = true, 1, 1
    module:Refresh()
    assert(cvars.nameplateShowFriendlyNpcs == "0" and restored.UnitNamePlayerGuild and restored.UnitNamePlayerPVPTitle,
        "skin refresh forced previously disabled friendly NPC plates On")
    c.enemyTargetStyle, c.enemyTargetMarker = 15, true
    uf.isFriend, targetUnit = false, "nameplate1"
    module:Refresh()
    assert(NS.NameplateStyle.TargetConfig(c).atlas[1] == "pvptalents-selectedarrow"
        and visual.targetHost._msufBossTargetIndicator._suiteAtlas.atlas == "pvptalents-selectedarrow")
end
-- New Blizzard-owned controls preserve unrelated bits and add no unit scans.
do
    local c = module.config
    c.classColors = 2
    module:Refresh()
    assert(cvars.nameplateShowClassColor == "1"
        and cvars.nameplateShowFriendlyClassColor == "1",
        "player class colors missed Forever's friendly health bar CVar")
    c.classColors = 3
    module:Refresh()
    assert(cvars.nameplateShowClassColor == "0"
        and cvars.nameplateShowFriendlyClassColor == "0",
        "turning off class colors did not reach both Forever plate types")
    restored.nameplateShowClassColor, restored.nameplateShowFriendlyClassColor = nil, nil
    c.classColors = 1
    module:Refresh()
    assert(restored.nameplateShowClassColor and restored.nameplateShowFriendlyClassColor,
        "class color CVars were not released back to Blizzard")
    liveCVars.nameplateEnemyNpcAuraDisplay = string.char(1, 64)
    liveCVars.nameplateEnemyPlayerAuraDisplay = string.char(1, 64)
    liveCVars.nameplateFriendlyPlayerAuraDisplay = string.char(1, 64)
    liveCVars.nameplateThreatDisplay = string.char(1, 68) -- native health color bit
    c.enemyNpcAuraMode, c.enemyNpcBuffs, c.enemyNpcDebuffs, c.enemyNpcControl = 2, false, true, true
    c.enemyPlayerAuraMode, c.enemyPlayerBuffs, c.enemyPlayerDebuffs, c.enemyPlayerControl = 2, true, false, true
    c.friendlyPlayerAuraMode = 2
    c.friendlyPlayerBuffs, c.friendlyPlayerDebuffs, c.friendlyPlayerControl = false, true, false
    c.friendlyNpcDebuffs, c.auraScaleMode, c.auraScalePercent = 3, 2, 120
    c.threatSignalMode, c.threatFlash, c.threatHighlight = 2, true, false
    c.softTargetEnemy, c.softTargetFriend, c.softTargetInteract = 2, 3, 2
    c.softTargetIconGate = 2
    module:Refresh()
    assert(cvars.nameplateEnemyNpcAuraDisplay == string.char(1, 70)
        and cvars.nameplateEnemyPlayerAuraDisplay == string.char(1, 69)
        and cvars.nameplateFriendlyPlayerAuraDisplay == string.char(1, 66),
        "Blizzard aura category bits were not applied")
    assert(cvars.nameplateThreatDisplay == string.char(1, 70),
        "aggro signals overwrote Blizzard's health-color bit")
    assert(cvars.nameplateShowDebuffsOnFriendly == "0" and cvars.nameplateAuraScale == "1.2"
        and cvars.SoftTargetIconEnemy == "1" and cvars.SoftTargetIconFriend == "0"
        and cvars.SoftTargetIconInteract == "1" and cvars.SoftTargetNameplateSize == "1",
        "native aura/soft-target CVars were not applied")
    c.enemyNpcAuraMode, c.enemyPlayerAuraMode, c.friendlyPlayerAuraMode = 1, 1, 1
    c.friendlyNpcDebuffs, c.auraScaleMode, c.threatSignalMode = 1, 1, 1
    c.softTargetEnemy, c.softTargetFriend, c.softTargetInteract = 1, 1, 1
    c.softTargetIconGate = 1
    module:Refresh()
    for _, key in ipairs({ "nameplateEnemyNpcAuraDisplay", "nameplateEnemyPlayerAuraDisplay",
        "nameplateFriendlyPlayerAuraDisplay", "nameplateShowDebuffsOnFriendly", "nameplateAuraScale",
        "nameplateThreatDisplay", "SoftTargetIconEnemy", "SoftTargetIconFriend", "SoftTargetIconInteract",
        "SoftTargetNameplateSize" }) do
        assert(restored[key], "Blizzard CVar was not released: " .. key)
    end
end

do
    local c = module.config
    local look, glow, mode = c.enemyLook, c.threatHighlight, c.threatSignalMode
    local priority, order, highlightTarget = c.enemyHighlightPriority, c.enemyHighlightOrder, c.enemyHighlightTarget
    local neutralSize, selected, target = c.neutralHealthWidthDelta, bar.isTarget, targetUnit
    local threat = threatStatus
    c.enemyLook, c.threatHighlight, c.threatSignalMode = 3, false, 2
    c.enemyHighlightAggro, c.enemyHighlightAggroColor, c.enemyHighlightBorderSize = true, "ff5252", 3
    c.enemyHighlightPriority, c.enemyHighlightOrder, c.enemyHighlightTarget = true, "3214", true
    c.neutralHealthWidthDelta = 11
    bar.isTarget, targetUnit = true, "nameplate1"
    threatStatus = 0
    module:Refresh()
    local visual = module.visuals[bar]
    assert(visual.borderColor == (c.enemySelectionTargetColor or "ffffff"), "the target border should show without aggro")
    threatStatus = 2
    events.UNIT_THREAT_LIST_UPDATE(module, "UNIT_THREAT_LIST_UPDATE", "nameplate1")
    assert(visual.borderColor == "ff5252" and visual.borderSize == 3,
        "aggro must win over target with neutral sizing enabled and the native glow disabled")
    c.neutralHealthWidthDelta = 0
    module:Refresh()
    threatStatus = 1
    events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "player")
    assert(visual.borderColor ~= "ff5252" or visual.borderSize ~= 3, "losing aggro left the highlight visible")
    threatStatus = 3
    events.UNIT_THREAT_LIST_UPDATE(module, "UNIT_THREAT_LIST_UPDATE", "nameplate1")
    assert(visual.borderColor == "ff5252", "disabling neutral sizing dropped the aggro handler")
    do
        local bridge, override = NS.HostBridge, c.enemyHighlightAggroOverride
        local shared, applies = false, 0
        NS.HostBridge.SharedAggroBorderEnabled = function() return shared end
        local controller = NS.Suite
        NS.Suite = { instances = { nameplates = module }, Apply = function(id)
            assert(id == "nameplates")
            applies = applies + 1
            module:Refresh()
        end }
        assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", NS)
        c.enemyHighlightAggroOverride = false
        NS.API.ApplyNameplateHighlightsFromMSUF()
        assert(applies == 1 and visual.borderColor ~= "ff5252", "Shared Off must clear Nameplates Aggro")
        c.enemyHighlightAggro = false
        shared = true
        NS.API.ApplyNameplateHighlightsFromMSUF()
        NS.API.ApplyNameplateHighlightsFromMSUF()
        assert(applies == 2 and visual.borderColor == "ff5252", "Shared On must enable and paint Nameplates Aggro once")
        c.enemyHighlightAggroOverride = true
        module:Refresh()
        NS.API.ApplyNameplateHighlightsFromMSUF()
        assert(applies == 2 and visual.borderColor ~= "ff5252", "Nameplates Off must override Shared On")
        shared, c.enemyHighlightAggro = false, true
        module:Refresh()
        NS.API.ApplyNameplateHighlightsFromMSUF()
        assert(applies == 2 and visual.borderColor == "ff5252", "Nameplates On must override Shared Off")
        bridge.SharedAggroBorderEnabled, c.enemyHighlightAggroOverride, NS.Suite = nil, override, controller
    end
    local compare, inCombat = UnitIsUnit, UnitAffectingCombat
    local attacking = true
    UnitAffectingCombat = function(unit) return unit == "nameplate1" end
    UnitIsUnit = function(unit, other)
        if unit == "nameplate1target" and other == "player" then return attacking end
        return compare(unit, other)
    end
    threatStatus = nil
    attacking = false
    events.UNIT_TARGET(module, "UNIT_TARGET", "nameplate1")
    assert(visual.borderColor ~= "ff5252", "the mob changed target but the aggro border stayed")
    attacking = true
    events.UNIT_TARGET(module, "UNIT_TARGET", "nameplate1")
    assert(visual.borderColor == "ff5252" and visual.borderSize == 3, "solo aggro with no threat rank was dropped")
    attacking = "secret"
    events.UNIT_TARGET(module, "UNIT_TARGET", "nameplate1")
    assert(visual.borderColor ~= "ff5252" or visual.borderSize ~= 3, "restricted target became false aggro")
    UnitIsUnit, UnitAffectingCombat = compare, inCombat
    c.enemyHighlightAggro, c.enemyHighlightAggroColor, c.enemyHighlightBorderSize = nil, nil, nil
    c.enemyHighlightPriority, c.enemyHighlightOrder, c.enemyHighlightTarget = priority, order, highlightTarget
    c.neutralHealthWidthDelta, bar.isTarget, targetUnit = neutralSize, selected, target
    c.enemyLook, c.threatHighlight, c.threatSignalMode, threatStatus = look, glow, mode, threat
    module:Refresh()
end

-- Custom warning colors tint Blizzard's existing textures and restore their
-- previous colors. The progressive pieces must be repainted after Blizzard.
do
    local c = module.config
    private.Threat.Enable(module)
    uf.isFriend = false
    uf.aggroFlash, uf.aggroHighlight = Region(), Region()
    uf.aggroHighlightBase, uf.aggroHighlightAdditive = Region(), Region()
    uf.aggroFlash:SetVertexColor(1, 1, 0, 1)
    uf.aggroHighlight:SetVertexColor(1, .45, 0, 1)
    c.enemyThreatFlashColorEnabled, c.enemyThreatFlashColor = true, "00ff00"
    c.enemyThreatHighlightColorEnabled, c.enemyThreatHighlightColor = true, "0000ff"
    module:Refresh()
    assert(instanceHooks.UpdateAggroHighlight == 1 and instanceHooks.ApplyFrameOptions == 1,
        "the threat hook missed an existing unit frame or a frame was hooked twice")
    assert(threatColorHook and uf.aggroFlash.vertexColor[2] == 1
        and uf.aggroHighlightBase.vertexColor[3] == 1
        and uf.aggroHighlightAdditive.vertexColor[3] == 1,
        "native threat textures did not receive the configured colors")
    local flashWrites = uf.aggroFlash.vertexColorWrites
    local highlightWrites = uf.aggroHighlightBase.vertexColorWrites
    module:Refresh()
    assert(uf.aggroFlash.vertexColorWrites == flashWrites
        and uf.aggroHighlightBase.vertexColorWrites == highlightWrites,
        "unchanged nameplates repainted native threat textures")
    uf.aggroHighlightBase:SetVertexColor(1, .45, 0)
    uf:UpdateAggroHighlight()
    assert(uf.aggroHighlightBase.vertexColor[3] == 1,
        "Blizzard's threat update on an existing unit frame replaced the custom progressive color")
    module:Refresh()
    assert(instanceHooks.UpdateAggroHighlight == 1, "a refresh hooked an existing unit frame again")
    c.enemyThreatFlashColorEnabled, c.enemyThreatHighlightColorEnabled = false, false
    module:Refresh()
    assert(uf.aggroFlash.vertexColor[1] == 1 and uf.aggroFlash.vertexColor[2] == 1
        and uf.aggroFlash.vertexColor[3] == 0 and uf.aggroHighlightBase.vertexColor[2] == .45,
        "native threat texture colors did not restore")
end

-- Two plate hooks on one method both reach a frame that existed before them: the first hook leaves the frame its
-- own wrapper, so the second can no longer recognize the mixin's method on it.
do
    NamePlateUnitFrameMixin.UpdateShowOnlyName = function() end
    uf.UpdateShowOnlyName = NamePlateUnitFrameMixin.UpdateShowOnlyName
    local ran = {}
    private.HookPlates("UpdateShowOnlyName", function() ran[#ran + 1] = "first" end)
    private.HookPlates("UpdateShowOnlyName", function() ran[#ran + 1] = "second" end)
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    uf:UpdateShowOnlyName()
    assert(#ran == 2 and ran[1] == "first" and ran[2] == "second",
        "a second plate hook on one method missed a frame that existed before it")
    NamePlateUnitFrameMixin.UpdateShowOnlyName, uf.UpdateShowOnlyName = nil, nil
end

-- Move each native aura category and the soft-target frame independently.
do
    uf.isFriend = false
    aura.BuffListFrame, aura.CrowdControlListFrame, aura.LossOfControlFrame = Region(), Region(), Region()
    aura.BuffListFrame:ClearAllPoints()
    aura.BuffListFrame:SetPoint("RIGHT", uf.ClassificationFrame, "LEFT", -5, 0)
    aura.CrowdControlListFrame:ClearAllPoints()
    aura.CrowdControlListFrame:SetPoint("LEFT", uf.HealthBarsContainer, "RIGHT", 5, 0)
    aura.LossOfControlFrame:ClearAllPoints()
    aura.LossOfControlFrame:SetPoint("LEFT", uf.HealthBarsContainer, "RIGHT", 5, 0)
    uf.SoftTargetFrame = Region()
    module.config.enemyAurasOffsetX = -320
    module.config.enemyBuffsOffsetX, module.config.enemyControlAuraOffsetY = 340, -360
    module.config.enemySoftTargetOffsetX = -11
    module:Refresh()
    assert(aura.DebuffListFrame.points[1][4] == -320
        and aura.BuffListFrame.points[1][4] == 335
        and aura.CrowdControlListFrame.points[1][4] == 5
        and aura.CrowdControlListFrame.points[1][5] == -360
        and aura.LossOfControlFrame.points[1][4] == 5
        and aura.LossOfControlFrame.points[1][5] == -360
        and uf.SoftTargetFrame.offsetX == -11,
        "native aura positions lost their Blizzard anchor spacing")
    layoutHook(uf)
    assert(aura.BuffListFrame.points[1][4] == 335
        and aura.CrowdControlListFrame.points[1][5] == -360,
        "Blizzard anchor rebuild lost the saved aura positions")
    ClearDeferred()
    combat = true
    layoutHook(uf)
    assert(DeferredPlate(uf) and aura.BuffListFrame.points[1][4] == 335,
        "aura anchor rebuild attempted a protected edit in combat")
    combat = false
    events.PLAYER_REGEN_ENABLED(module)
    assert(aura.BuffListFrame.points[1][4] == 335,
        "deferred aura positions did not recover after combat")
    module.config.enemyAurasOffsetX = 0
    module.config.enemyBuffsOffsetX, module.config.enemyControlAuraOffsetY = 0, 0
    module.config.enemySoftTargetOffsetX = 0
    ConfigureLayout(module.config)
    aura.DebuffListFrame:SetPoint("BOTTOM", name, "TOP", 0, 6)
    aura.CrowdControlListFrame:SetPoint("LEFT", uf.HealthBarsContainer, "RIGHT", 5, 0)
    aura.LossOfControlFrame:SetPoint("LEFT", uf.HealthBarsContainer, "RIGHT", 5, 0)
    layoutHook(uf)
    module:Refresh()
    assert(aura.DebuffListFrame.points[1][4] == 0 and aura.BuffListFrame.points[1][4] == -5
        and aura.CrowdControlListFrame.points[1][4] == 5
        and aura.CrowdControlListFrame.points[1][5] == 0
        and aura.LossOfControlFrame.points[1][4] == 5
        and aura.LossOfControlFrame.points[1][5] == 0 and uf.SoftTargetFrame.offsetX == 0,
        "native aura spacing did not restore")
    local c = module.config
    c.auraEnemyBuffAnchor, c.auraEnemyControlAnchor = 2, 4
    c.auraEnemyControlGrowth = 2
    ConfigureLayout(c)
    private.Layout.Reapply(uf, "enemy", "enemy")
    assert(aura.BuffListFrame.points[1][3] == "TOPLEFT" and aura.CrowdControlListFrame.points[1][3] == "TOPRIGHT")
    assert(aura.LossOfControlFrame.points[1][4] == -30 and aura.LossOfControlFrame.points[1][5] == 15)
    private.Layout.Restore(uf, true)
    assert(aura.CrowdControlListFrame.points[1][2] == uf.HealthBarsContainer and aura.LossOfControlFrame.points[1][4] == 5,
        "Retail XML control anchors survived a recycled plate")
    c.auraEnemyBuffAnchor, c.auraEnemyControlAnchor, c.auraEnemyControlGrowth = nil, nil, nil
    module:Refresh()
end

do
    module.config.enemyLevelEnabled = true
    module.config.enemyLevelOffsetX = -8
    module:Refresh()
    local label = assert(module.levelLabels[uf], "modern nameplate level label was not created")
    assert(label.text == 90 and label:IsShown() and label.offsetX == -8,
        "modern level or its preview offset did not reach the nameplate")
    module.config.enemyLevelSize = 18
    module.config.enemyLevelAnchor = 3
    module:Refresh()
    assert(label.points[1][2] == bar and label.points[1][3] == "TOP", "level did not use its selected anchor")
    module.config.enemyLevelAnchor = 1
    assert(label.textHeight == 18 and label.width == 36,
        "selected Jundies level font size did not reach Retail runtime")
    module.config.enemyLevelSize = 0
    module:Refresh()
    unitLevel = 72
    events.UNIT_LEVEL(module, "UNIT_LEVEL", "nameplate1")
    assert(label.text == 72, "UNIT_LEVEL did not refresh the displayed level")
    unitLevel = -1
    events.UNIT_LEVEL(module, "UNIT_LEVEL", "nameplate1")
    assert(label.text == "??", "unknown unit level was shown as a negative number")
    -- Level 0 (quest objects, script helpers) has no level to show: no "??".
    unitLevel = 0
    events.UNIT_LEVEL(module, "UNIT_LEVEL", "nameplate1")
    assert(not label:IsShown(), "a unit without a level showed a level text")
    unitLevel = "secret"
    events.UNIT_LEVEL(module, "UNIT_LEVEL", "nameplate1")
    assert(label.text == "secret" and label:IsShown(),
        "secret level was compared or hidden instead of passed to SetText")
    -- "Elite frame around the level": the gold dragon ring for elites, silver for rares, the winged one for world
    -- bosses, none for an ordinary or restricted classification. The ringed number is centered gold, dark on the gold
    -- disc of a "??" boss. Classification changes repaint it.
    local nativeTexture, savedClassification = C_Texture, classification
    C_Texture = { GetAtlasInfo = function(atlas)
        return atlas:find("Winged") and { width = 99, height = 81 } or { width = 80, height = 79 }
    end }
    local function Near(a, b) return math.abs(a - b) < 1e-6 end
    unitLevel, classification = 60, "elite"
    module.config.enemyLevelElite = true
    module:Refresh()
    local ring = assert(label._suiteLevelRing, "the elite ring was not created")
    local size = label.width
    assert(ring.disc:IsShown() and ring.dragon:IsShown() and ring.dragon.atlas == "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold"
        and ring.disc.width == size and ring.disc.points[1][2] == label and ring.dragon.points[1][2] == ring.disc
        and Near(ring.dragon.width, 80 * size / 58) and Near(ring.dragon.points[1][4], 15 * size / 58)
        and Near(ring.dragon.points[1][5], 11 * size / 58) and ring.disc.layer == "ARTWORK" and ring.dragon.sublevel == 7
        and label.justify == "CENTER" and label.textColor[1] == 1 and label.textColor[2] == 0.82 and label.textColor[3] == 0,
        "an elite's level is not a centered gold number in the gold dragon ring")
    classification = "rare"
    events.UNIT_CLASSIFICATION_CHANGED(module, "UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(ring.dragon.atlas == "ui-hud-unitframe-target-portraiton-boss-rare-silver" and ring.disc:IsShown(),
        "a rare did not get the silver ring on its classification change")
    unitLevel, classification = -1, "worldboss"
    events.UNIT_LEVEL(module, "UNIT_LEVEL", "nameplate1")
    assert(ring.dragon.atlas == "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold-Winged" and label.text == "??"
        and Near(ring.dragon.points[1][4], 34 * size / 58) and ring.disc.vertexColor[1] == 0.85
        and label.textColor[1] == 0.2, "a ?? world boss has no winged ring with a dark number on gold")
    unitLevel = 60
    for _, value in ipairs({ "normal", "secret" }) do
        classification = value
        events.UNIT_CLASSIFICATION_CHANGED(module, "UNIT_CLASSIFICATION_CHANGED", "nameplate1")
        assert(not ring.disc:IsShown() and not ring.dragon:IsShown() and label:IsShown() and label.justify == "RIGHT"
            and label.textColor[1] == 1 and label.textColor[3] == 1, "a " .. value .. " classification kept the ring")
    end
    classification = "elite"
    module.config.enemyLevelElite = false
    module:Refresh()
    assert(not ring.disc:IsShown() and label.textColor[3] == 1, "the ring stayed after its setting went off")
    module.config.enemyLevelElite = true
    module:Refresh()
    assert(ring.disc:IsShown() and ring.dragon:IsShown(), "the ring did not come back with its setting")
    module.config.enemyLevelEnabled = false
    module:Refresh()
    assert(not label:IsShown() and not ring.disc:IsShown() and not ring.dragon:IsShown(), "a hidden level kept its ring")
    module.config.enemyLevelEnabled, module.config.enemyLevelElite = true, true
    local origHook = hooksecurefunc
    hooksecurefunc = function(frame, method, callback)
        if frame == "CompactUnitFrame_UpdateName" then return end
        return origHook(frame, method, callback)
    end
    for _, field in ipairs({ "HealthBarsContainer", "CastBarsContainer", "AurasFrame", "RaidTargetFrame",
        "ClassificationFrame", "PlayerLevelDiffFrame", "WidgetContainer" }) do
        local box = uf[field]
        if box and not box.GetAlpha then
            box.alpha = 1
            function box:GetAlpha() return self.alpha end
            function box:SetAlpha(a) self.alpha = a end
            function box:IsProtected() return false end
        end
    end
    local savedJustify, savedSpacing = uf.name.GetJustifyH, NamePlateSetupOptions.healthBarToNameAboveSpacing
    NamePlateSetupOptions.healthBarToNameAboveSpacing = 2
    if not savedJustify then uf.name.GetJustifyH = function(self) return self.justify or "CENTER" end end
    module.config.enemyPlateNameOnly = true
    module:Refresh()
    hooksecurefunc = origHook
    assert(not module.pendingPlates[uf] and name.points[2] and name.points[2][2] == uf.HealthBarsContainer,
        "the initial name-only layout did not anchor both edges of the name above the bar")
    assert(not label:IsShown() and not ring.disc:IsShown(), "a custom Name only plate showed a level initially")
    unitLevel = 62
    events.UNIT_LEVEL(module, "UNIT_LEVEL", "nameplate1")
    assert(not label:IsShown() and not ring.disc:IsShown(), "UNIT_LEVEL showed the level on a custom Name only plate")
    classification = "rare"
    events.UNIT_CLASSIFICATION_CHANGED(module, "UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(not label:IsShown() and not ring.disc:IsShown(),
        "UNIT_CLASSIFICATION_CHANGED showed the level on a custom Name only plate")
    -- A hidden bar must not suppress a type change that only affects the name.
    do
        local c, visual = module.config, assert(module.visuals[bar])
        local fill, elite, quest = c.enemyRoleColors, c.enemyEliteMarker, c.enemyQuestMarker
        local tint, shared, mana = c.enemyPlateNameTypeColor, c.enemyUnitFrameColors, hasMana
        c.enemyRoleColors, c.enemyEliteMarker, c.enemyQuestMarker = false, false, false
        c.enemyPlateNameTypeColor, c.enemyUnitFrameColors = true, false
        local look, layout, layouts = c.enemyLook, private.Layout.Apply, 0
        private.Layout.Apply = function(frame, ...)
            if frame == uf then layouts = layouts + 1 end
            return layout(frame, ...)
        end
        local getText, getVertex = name.GetTextColor, name.GetVertexColor
        local function CheckName(kind)
            local facts = module.facts[bar]
            assert(module.visuals[bar] == visual and not visual.back:IsShown() and private.FriendlyNames.IsNameOnly(uf))
            assert(facts.kind == kind and not module.roles[bar] and not facts.marker and not facts.quest)
            local r, g, b = S.RGB(c["enemy" .. kind .. "Color"])
            local tr, tg, tb = getText(name)
            local vr, vg, vb = getVertex(name)
            assert(tr == r and tg == g and tb == b and vr == r and vg == g and vb == b,
                "a previously skinned name-only plate missed its " .. kind .. " tint")
        end
        local function CheckCaster(style, locked, fontReader, vertexReader, nativeChannel, returnToMelee)
            c.enemyLook, classification, hasMana = style, "normal", false
            module:Refresh()
            CheckName("Melee")
            assert(layouts > 0, "name-only setup did not reach the layout counter")
            local font, vertex, protected = name.textColor, name.vertexColor, name.protected
            name.GetTextColor, name.GetVertexColor = fontReader or getText, vertexReader or getVertex
            layouts, hasMana, combat, name.protected = 0, true, locked, locked
            assert(not module.pendingPlates[uf], "the plate was pending before the type change")
            events.UNIT_DISPLAYPOWER(module, "UNIT_DISPLAYPOWER", "nameplate1")
            assert(layouts == 0, "a caster tint repainted the plate in look " .. style)
            if locked then
                assert(module.facts[bar].kind == "Caster" and DeferredPlate(uf) and name.textColor == font and name.vertexColor == vertex,
                    "the protected tint was written or lost its pending update")
                if nativeChannel then
                    local r, g, b = S.RGB(c.enemyCasterColor)
                    local changed
                    if nativeChannel == "vertex" then
                        name:SetVertexColor(r, g, b)
                        assert(name.textColor == font, "the native vertex hook wrote the protected font")
                        changed = name.vertexColor
                    else
                        name:SetTextColor(r, g, b)
                        assert(name.vertexColor == vertex, "the native font hook wrote the protected vertex")
                        changed = name.textColor
                    end
                    assert(DeferredPlate(uf) and changed[1] == r and changed[2] == g and changed[3] == b,
                        "the native tint did not reach its channel or lost the pending update")
                end
                if returnToMelee then
                    font, vertex, hasMana = name.textColor, name.vertexColor, false
                    events.UNIT_DISPLAYPOWER(module, "UNIT_DISPLAYPOWER", "nameplate1")
                    assert(module.facts[bar].kind == "Melee" and DeferredPlate(uf) and layouts == 0
                        and name.textColor == font and name.vertexColor == vertex, "the protected return to melee changed the label")
                end
                combat = false
                events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
                if returnToMelee and not nativeChannel then
                    assert(name.textColor == font and name.vertexColor == vertex, "an untouched melee tint was written at combat end")
                end
            end
            CheckName(returnToMelee and "Melee" or "Caster")
            assert(not module.pendingPlates[uf], "a writable tint stayed pending")
            font, vertex, layouts = name.textColor, name.vertexColor, 0
            events.UNIT_DISPLAYPOWER(module, "UNIT_DISPLAYPOWER", "nameplate1")
            private.FriendlyNames.PaintNameOnly(uf)
            assert(layouts == 0 and name.textColor == font and name.vertexColor == vertex, "an unchanged name tint was rewritten")
            name.GetTextColor, name.GetVertexColor, name.protected = getText, getVertex, protected
        end
        for _, style in ipairs({ 3, 2 }) do
            CheckCaster(style, false)
            combat, classification = true, "rare"
            events.UNIT_CLASSIFICATION_CHANGED(module, "UNIT_CLASSIFICATION_CHANGED", "nameplate1")
            CheckName("Miniboss")
            assert(layouts == 0, "a miniboss tint repainted the plate in look " .. style)
            combat = false
        end
        local function CheckWithheldColors()
            local Strict = support.StrictSecrets(root)
            local oldType, oldSecret, oldNumber, oldString = type, issecretvalue, tonumber, tostring
            Strict.Install()
            local finite, secret, previous = S.Finite, Strict.New(), classification
            S.Finite = support.LoadPlatform(root).Finite
            local function Withheld() return secret, secret, secret, secret end
            local source = debug.getinfo(private.FriendlyNames.RefreshRole, "S").source
            local stop = Strict.Watch(assert(source:match("^@(.+)$")), { strict = true })
            for _, style in ipairs({ 3, 2 }) do
                CheckCaster(style, false, Withheld, Withheld)
                CheckCaster(style, true, Withheld, Withheld)
                local caster = c.enemyCasterColor
                c.enemyCasterColor = "ffffff"
                CheckCaster(style, true, Withheld, Withheld, "vertex")
                CheckCaster(style, true, Withheld, nil, "vertex")
                CheckCaster(style, true, nil, Withheld, "font")
                CheckCaster(style, true, Withheld, Withheld, nil, true)
                CheckCaster(style, true, Withheld, Withheld, "vertex", true)
                CheckCaster(style, true, nil, Withheld, "vertex", true)
                CheckCaster(style, true, Withheld, Withheld, "font", true)
                CheckCaster(style, true, Withheld, nil, "font", true)
                c.enemyCasterColor = caster
            end
            local violations = stop()
            S.Finite, classification = finite, previous
            type, issecretvalue, tonumber, tostring = oldType, oldSecret, oldNumber, oldString
            assert(#violations == 0, table.concat(violations, "\n"))
        end
        CheckWithheldColors()
        c.enemyLook, private.Layout.Apply, hasMana = look, layout, mana
        c.enemyRoleColors, c.enemyEliteMarker, c.enemyQuestMarker = fill, elite, quest
        c.enemyPlateNameTypeColor, c.enemyUnitFrameColors = tint, shared
    end
    module.config.enemyPlateNameOnly = false
    uf.name.GetJustifyH, NamePlateSetupOptions.healthBarToNameAboveSpacing = savedJustify, savedSpacing
    module:Refresh()
    assert(label:IsShown() and label.text == 62 and ring.disc:IsShown(),
        "turning Name only off did not restore the updated level and ring")
    unitLevel = 60
    module.config.enemyLevelEnabled, module.config.enemyLevelElite = true, false
    C_Texture, classification = nativeTexture, savedClassification
    module:Refresh()
    unitLevel = 90
    targetUnit = "nameplate1"
    module.config.enemyTargetLayout, module.config.enemyTargetAnchor = 2, 4
    NamePlateSetupOptions.playerLevelDiffWidth = 18
    uf.PlayerLevelDiffFrame:Show()
    module:Refresh()
    assert(not label:IsShown() and uf.PlayerLevelDiffFrame.offsetX == -8,
        "Retail player level indicator was duplicated or ignored the level offset")
    local target = module.visuals[bar].targetHost._msufBossTargetIndicator
    local targetX = NS.NameplateStyle.TargetConfig(module.config).bossTargetX
    assert(target.offsetX == targetX - 22 and target.mirror.offsetX == -targetX,
        "Retail's left level indicator overlapped the paired target arrow")
    module.config.enemyTargetLayout, module.config.enemyTargetAnchor = 1, 4
    module:Refresh()
    targetX = NS.NameplateStyle.TargetConfig(module.config).bossTargetX
    assert(target.offsetX == targetX - 22 and not target.mirror:IsShown(),
        "single left target arrow overlapped Retail's player level indicator")
    module.config.enemyTargetLayout, module.config.enemyTargetAnchor = 2, 4
    uf.PlayerLevelDiffFrame:Hide()
    module:Refresh()
    targetX = NS.NameplateStyle.TargetConfig(module.config).bossTargetX
    assert(label:IsShown() and uf.PlayerLevelDiffFrame.offsetX == 0 and target.offsetX == targetX,
        "Retail NPC level did not return after the player indicator disappeared")
    -- A level change that brings or removes Blizzard's indicator moves the
    -- target arrows at once, without waiting for the next repaint.
    uf.PlayerLevelDiffFrame:Show()
    events.UNIT_LEVEL(module, "UNIT_LEVEL", "nameplate1")
    assert(target.offsetX == targetX - 22, "UNIT_LEVEL left the target arrow over the player level indicator")
    uf.PlayerLevelDiffFrame:Hide()
    events.UNIT_LEVEL(module, "UNIT_LEVEL", "nameplate1")
    assert(target.offsetX == targetX, "UNIT_LEVEL kept the target arrow gap of a hidden level indicator")
    NamePlateSetupOptions.levelIconWidth = 15
    NamePlateSetupOptions.useClassicHealthBar = true
    module:Refresh()
    assert(not label:IsShown() and uf.LevelFrame.offsetX == -8,
        "Retail Classic style duplicated the native level or lost its drag offset")
    assert(target.mirror.offsetX == -targetX + 19,
        "Retail Classic level plaque overlapped the mirrored target arrow")
    module.config.enemyTargetLayout, module.config.enemyTargetAnchor = 1, 6
    module:Refresh()
    targetX = NS.NameplateStyle.TargetConfig(module.config).bossTargetX
    assert(target.offsetX == targetX + 19 and not target.mirror:IsShown(),
        "single right target arrow overlapped Classic's level plaque")
    module.config.enemyTargetLayout, module.config.enemyTargetAnchor = 2, 4
    NamePlateSetupOptions.useClassicHealthBar = false
    module:Refresh()
    assert(label:IsShown() and uf.LevelFrame.offsetX == 0,
        "switching back to Retail Modern left the native Classic level displaced")
    targetX = NS.NameplateStyle.TargetConfig(module.config).bossTargetX
    assert(target.mirror.offsetX == -targetX,
        "switching back to Retail Modern left the mirrored arrow displaced")
    targetUnit = nil
    module.config.enemyLevelEnabled = false
    module.config.enemyLevelOffsetX = 0
    module:Refresh()
    assert(not label:IsShown() and label.offsetX == 0,
        "disabling level left a visible or displaced custom label")
    uf.isFriend = true
    module.config.friendlyNpcLevelEnabled = true
    module:Refresh()
    assert(label:IsShown() and label.text == 90,
        "friendly nameplates did not display their enabled level")
    module.config.friendlyNpcLevelEnabled = false
    uf.isFriend = false
    module:Refresh()
end

-- Forever's CC lists must keep the native badge reservation when moved,
-- including after Blizzard rebuilds anchors for a different unit or scale.
do
    private.Layout.Restore(uf)
    local savedConfig, savedForever = module.config, NS.Client.isForever
    local savedWidth = NamePlateSetupOptions.playerLevelDiffWidth
    local badge = uf.PlayerLevelDiffFrame
    local savedShown = badge:IsShown()
    local display = true
    local config = {}
    for key, value in pairs(savedConfig) do config[key] = value end
    for _, prefix in ipairs({ "enemy", "friendly" }) do
        for _, element in ipairs(NS.NameplateStyle.Elements) do
            config[prefix .. element.key .. "OffsetX"] = 0
            config[prefix .. element.key .. "OffsetY"] = 0
        end
    end
    config.enemyControlAuraOffsetX, config.enemyControlAuraOffsetY = 13, -7
    module.config, NS.Client.isForever = config, true
    NamesOnlyUnit(false)
    badge.ShouldDisplay = function() error("Blizzard's ShouldDisplay ran in addon code") end
    badge:Show()
    config.barGeometry = 1
    NamePlateSetupOptions.playerLevelDiffWidth = 28
    ConfigureLayout(config)
    local function NativeAnchors()
        badge:SetShown(display)
        local owner = display and badge or uf.HealthBarsContainer
        aura.CrowdControlListFrame:SetPoint("LEFT", owner, "RIGHT", 5, 0)
        aura.LossOfControlFrame:SetPoint("LEFT", owner, "RIGHT", 5, 0)
    end
    local function Check(x, y, message)
        for _, region in ipairs({ aura.CrowdControlListFrame, aura.LossOfControlFrame }) do
            assert(region.points[1][2] == (display and badge or uf.HealthBarsContainer)
                and region.points[1][4] == x and region.points[1][5] == y, message)
        end
    end
    NativeAnchors()
    private.Layout.Reapply(uf, "enemy", config)
    Check(18, -7, "Forever moved CC auras into the native level badge")
    private.Layout.Restore(uf)
    Check(5, 0, "Forever CC reset discarded the native level reservation")
    private.Layout.Reapply(uf, "enemy", config)
    NamePlateSetupOptions.playerLevelDiffWidth = 40
    NativeAnchors()
    layoutHook(uf)
    Check(18, -7, "Forever CC layout ignored the updated badge width")
    display = false
    NamesOnlyUnit(true)
    NativeAnchors()
    layoutHook(uf)
    Check(18, -7, "Forever CC layout reserved a badge for a names-only unit")
    display = true
    NamesOnlyUnit(false)
    NamePlateSetupOptions.playerLevelDiffWidth = 32
    NativeAnchors()
    combat = true
    ClearDeferred()
    layoutHook(uf)
    Check(5, 0, "Forever CC hook changed protected anchors in combat")
    assert(DeferredPlate(uf), "Forever CC combat refresh was not deferred for its plate")
    combat = false
    private.Layout.Reapply(uf, "enemy", config)
    Check(18, -7, "Forever CC layout did not recover after combat")
    -- Removing the offset during a native rebuild must keep its new base.
    config.enemyControlAuraOffsetX, config.enemyControlAuraOffsetY = 0, 0
    ConfigureLayout(config)
    display = false
    NamesOnlyUnit(true)
    NativeAnchors()
    layoutHook(uf)
    Check(5, 0, "Forever CC reset restored a stale badge reservation")
    private.Layout.Restore(uf)
    module.config, NS.Client.isForever = savedConfig, savedForever
    NamePlateSetupOptions.playerLevelDiffWidth = savedWidth
    NamesOnlyUnit(false)
    badge.ShouldDisplay = nil
    badge:SetShown(savedShown)
    module:Refresh()
end

-- Forever reserves a right badge slot, but Jundies uses the same plain number
-- as Retail. The native Camelot badge remains an explicit appearance choice.
do
    NS.Client.isForever = true
    NamePlateSetupOptions.playerLevelDiffWidth = 28
    uf.PlayerLevelDiffFrame:Show()
    module.config.enemyLevelEnabled = true
    module.config.enemyLevelOffsetX = 6
    module.config.enemyLevelAppearance = 1
    NS.NameplateKinds.Resolve(module.config)
    targetUnit = "nameplate1"
    local badge = uf.PlayerLevelDiffFrame
    local targetX = NS.NameplateStyle.TargetConfig(module.config).bossTargetX
    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    module.levelLabels[uf] = nil
    combat = true
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    local label = assert(module.levelLabels[uf], "a new Forever plate deferred its level number in combat")
    local target = module.visuals[bar].targetHost._msufBossTargetIndicator
    assert(label:IsShown() and label.text == unitLevel and badge:GetAlpha() == 0
        and target.offsetX == targetX - 28 and target.mirror.offsetX == -targetX,
        "a new Forever plate in combat showed the native badge or misplaced the arrows")

    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    assert(not label:IsShown() and badge:GetAlpha() == 1, "releasing a combat plate did not restore its native badge")
    uf.protected = true
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(not label:IsShown() and badge:GetAlpha() == 1 and DeferredPlate(uf)
        and target.offsetX == targetX and target.mirror.offsetX == -targetX + 33,
        "protected Forever plate did not keep its native badge clear of the target arrows")
    combat = false
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    assert(label:IsShown() and badge:GetAlpha() == 0 and target.mirror.offsetX == -targetX,
        "the protected plate did not switch back to the plain number after combat")
    uf.protected = nil

    module:Refresh()
    assert(label:IsShown() and label.offsetX == 6 and uf.PlayerLevelDiffFrame:GetAlpha() == 0
        and target.offsetX == targetX - 28 and target.mirror.offsetX == -targetX,
        "Forever Jundies did not use Retail's plain level number")
    module.config.enemyLevelSize = 20
    module:Refresh()
    assert(label.textHeight == 20 and label.width == 40 and target.offsetX == targetX - 44,
        "selected Jundies level size did not reach Forever runtime and arrow gap")
    module.config.enemyLevelSize = 0
    module:Refresh()
    local originalEffectiveLevel = UnitEffectiveLevel
    UnitEffectiveLevel = function() return 13 end
    module:Refresh()
    assert(label.text == 13, "Forever Jundies ignored Blizzard's effective unit level")
    UnitEffectiveLevel = originalEffectiveLevel
    module.config.enemyLevelEnabled = false
    module:Refresh()
    assert(uf.PlayerLevelDiffFrame:GetAlpha() == 0 and not label:IsShown(),
        "Forever level switch did not hide the native badge")
    module.config.enemyLevelEnabled = true
    module.config.enemyLevelAppearance = 2
    module:Refresh()
    assert(uf.PlayerLevelDiffFrame:GetAlpha() == 1 and not label:IsShown()
        and uf.PlayerLevelDiffFrame.offsetX == 6 and target.offsetX == targetX
        and target.mirror.offsetX == -targetX + 33,
        "Forever Blizzard badge option did not restore Camelot's level layout")
    NamePlateSetupOptions.useClassicHealthBar = true
    module:Refresh()
    assert(uf.PlayerLevelDiffFrame:GetAlpha() == 1 and uf.LevelFrame:GetAlpha() == 0
        and uf.PlayerLevelDiffFrame.offsetX == 6,
        "Forever Classic style duplicated Camelot's badge with the legacy level frame")
    NamePlateSetupOptions.useClassicHealthBar = false
    module:Refresh()
    module.config.enemyLook = 2
    module:Refresh()
    assert(uf.PlayerLevelDiffFrame:GetAlpha() == 1 and uf.LevelFrame:GetAlpha() == 1,
        "Blizzard look did not restore both native level frames")
    module.config.enemyLook = 1
    module:Refresh()
    uf.PlayerLevelDiffFrame:Hide()
    module:Refresh()
    assert(not label:IsShown() and uf.PlayerLevelDiffFrame.offsetX == 6
        and target.mirror.offsetX == -targetX + 33,
        "Forever drew a second level while Camelot's native badge was temporarily hidden")
    uf.showOnlyName = true
    NamesOnlyUnit(true)
    module:Refresh()
    assert(not label:IsShown() and target.mirror.offsetX == -targetX,
        "Forever names-only plate gained a custom level or reserved an empty badge")
    uf.showOnlyName = false
    NamesOnlyUnit(false)
    NamePlateSetupOptions.unitNameAnchorStyle = 2
    NamePlateSetupOptions.nameJustificationWhenAboveHealthBar = "CENTER"
    module.config.enemyHealthTextOffsetX = 10
    name:ClearAllPoints()
    name:SetPoint("BOTTOMLEFT", nativeAnchor, "TOPLEFT", 0, 2)
    name:SetPoint("RIGHT", nativeAnchor, "RIGHT", 0, 0)
    NamePlateSetupOptions.healthTextInsideBarWhenNameAboveHealthBar = true
    module:Refresh()
    assert(name.points[2][2] == nativeAnchor, "Forever health offsets displaced the name above the bar")
    NamePlateSetupOptions.healthTextInsideBarWhenNameAboveHealthBar = nil
    NamePlateSetupOptions.unitNameAnchorStyle = 1
    NamePlateSetupOptions.nameJustificationWhenAboveHealthBar = nil
    module.config.enemyHealthTextOffsetX = 0
    targetUnit = nil
    module.config.enemyLevelEnabled = false
    module.config.enemyLevelOffsetX = 0
    module.config.enemyLevelAppearance = 1
    NS.Client.isForever = false
    module:Refresh()
end

do
    module.active = true
    uf.isFriend, uf.isPlayer = false, false
    module.config.enemyLook, module.config.enemy, module.config.enemyRoleColors = 1, true, true
    classification, isBoss, tappedUnit, questUnit, focusUnit = "elite", false, false, false, nil
    module:Refresh()
    local reads = 0
    local nativeClassification, nativeBoss, nativeLevel = UnitClassification, UnitIsBossMob, UnitLevel
    UnitClassification = function(unit) reads = reads + 1; return nativeClassification(unit) end
    UnitIsBossMob = function(unit) reads = reads + 1; return nativeBoss(unit) end
    UnitLevel = function(unit)
        if unit ~= "player" then reads = reads + 1 end
        return nativeLevel(unit)
    end
    local fontReads = name.fontReads
    for _ = 1, 3 do
        events.UNIT_THREAT_LIST_UPDATE(module, "UNIT_THREAT_LIST_UPDATE", "nameplate1")
        events.UNIT_THREAT_SITUATION_UPDATE(module, "UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
    end
    assert(reads == 0, "threat events re-read classification, boss or level facts")
    events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
    assert(reads == 0 and name.fontReads == fontReads, "a unit flag event re-classified or repainted the plate")
    tappedUnit = true
    events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
    assert(module.roles[bar] == "Tapped" and reads == 0, "a flag change did not reach the cached role")
    tappedUnit = false
    events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
    assert(module.roles[bar] ~= "Tapped", "an untapped unit kept its tapped color")
    events.UNIT_CLASSIFICATION_CHANGED(module, "UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(reads > 0, "a classification change kept stale unit facts")
    reads = 0
    events.ZONE_CHANGED(module, "ZONE_CHANGED")
    assert(reads == 0 and name.fontReads == fontReads, "an unchanged subzone context re-classified the plates")
    instanceType = "party"
    events.ZONE_CHANGED(module, "ZONE_CHANGED")
    assert(reads > 0, "a subzone step into an instance kept the outdoor plate facts")
    instanceType = "none"
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    UnitClassification, UnitIsBossMob, UnitLevel = nativeClassification, nativeBoss, nativeLevel
    classification = "normal"
    module:Refresh()
end

-- Personal mana and alternate power remain Blizzard StatusBars. Skin only
-- their static border and offset, then reapply after native anchoring.
do
    module.config.enemyLook, module.config.enemy, module.config.enemyCastTimeEnabled = 1, true, true
    uf.isFriend = false
    module.active = true
    module:Refresh()
    local state = assert(module.castTimes[cast], "duration text binding was not created")
    local label = state.label
    label:SetFont("native-cast-time", 10, "")
    local idleFontReads = label.fontReads
    local originalTimeSize = module.config.enemyCastTimeSize
    module.config.enemyCastTimeSize = 22
    module:Refresh()
    assert(label.fontReads == idleFontReads, "a settings refresh formatted hidden cast time")
    assert(cast.CastTimeText == nil and label.parent == cast and not label:IsShown(),
        "Suite tainted Blizzard's native CastTimeText field")

    local disable, hide = state.binding.Disable, label.Hide
    local disables, hides = 0, 0
    function state.binding:Disable() disables = disables + 1; disable(self) end
    function label:Hide() hides = hides + 1; hide(self) end
    castDuration, channelDuration, empoweredDuration = nil, nil, nil
    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    events.UNIT_SPELLCAST_STOP(module, "UNIT_SPELLCAST_STOP", "nameplate1")
    assert(disables == 0 and hides == 0 and not state.binding.enabled and not label:IsShown(),
        "idle cast timer rewrote disabled binding or hidden label")
    assert(label.fontReads == idleFontReads, "recycling an idle plate formatted hidden cast time")

    -- The duration object is opaque: only the engine binding reads it. A
    -- secret result ("secret") never reaches the binding from addon code.
    local opaqueCast = setmetatable({}, { __sub = function() error("secret cast arithmetic") end })
    cast:Hide()
    castDuration = opaqueCast
    events.UNIT_SPELLCAST_START(module, "UNIT_SPELLCAST_START", "nameplate1")
    assert(label.fontReads == idleFontReads, "cast timer formatted before Blizzard showed its castbar")
    cast:Show()
    assert(label.fontReads ~= idleFontReads and label.fontSize == 22,
        "the first visible cast did not apply the timer's new font size")
    local shownFontReads = label.fontReads
    private.CastTime.Paint(cast, "enemy", "nameplate1", uf)
    assert(label.fontReads == shownFontReads, "the same cast reformatted its unchanged timer")
    assert(state.binding.duration == castDuration and state.binding.enabled and label:IsShown()
        and label.text == "2.3s" and cast.CastTimeText == nil,
        "cast duration did not reach the engine text binding")
    local remainingComponents = state.binding.components
    assert(state.binding.format == "{}" and #remainingComponents == 1
        and remainingComponents[1].property == Enum.DurationTextBindingProperty.RemainingDuration,
        "remaining time did not use the bound duration property")
    for _, sample in ipairs({ { 60, ">30" }, { 30.001, ">30" }, { 30, "30.0s" },
        { 29.9, "29.9s" }, { 2.3, "2.3s" } }) do
        assert(state.binding:FormatRemaining(sample[1]) == sample[2],
            ("wrong remaining cast time for %.3f seconds"):format(sample[1]))
    end
    module.config.enemyCastTimeSize = originalTimeSize
    module.config.enemyCastTimeFormat = 2
    module:Refresh()
    local components = state.binding.components
    assert(state.binding.format == "{}/{}" and #components == 2
        and components[1].property == Enum.DurationTextBindingProperty.ElapsedDuration
        and components[2].property == Enum.DurationTextBindingProperty.TotalDuration
        and components[1].formatter == components[2].formatter
        and components[1].formatter.rule.format == "%.1fs",
        "elapsed/total cast time did not use the engine format binding")
    module:Refresh()
    assert(state.binding.components == components, "unchanged cast time format allocated new components")
    module.config.enemyCastTimeFormat = 1
    module:Refresh()
    assert(state.binding.format == "{}" and state.binding.components == remainingComponents
        and state.binding:FormatRemaining(31) == ">30",
        "remaining time did not restore its shared capped formatter")

    -- Blizzard reports a rejected optional text format at the dispatch boundary.
    -- Painting the native bar and its layout must continue with the classic timer.
    local dispatch, layout = NS.Dispatch, private.Layout.Apply
    local errors, layoutCalls = 0, 0
    NS.Dispatch = function(callback, ...)
        local ok, value = pcall(callback, ...)
        if ok then return value end
        assert(tostring(value):find("client refused cast text format", 1, true), value)
        errors = errors + 1
    end
    private.Layout.Apply = function(...)
        layoutCalls = layoutCalls + 1
        return layout(...)
    end
    rejectCastTextFormat, module.config.enemyCastTimeFormat = true, 2
    module:Refresh()
    assert(errors > 0 and layoutCalls > 0 and cast:IsShown()
        and state.binding.format == nil and state.binding.formatter.threshold == 60,
        "rejecting text format prevented the native castbar layout or the seconds fallback")
    local errorsBefore = errors
    module:Refresh()
    assert(errors == errorsBefore, "ordinary refresh retried a rejected cast format")
    NS.Dispatch, private.Layout.Apply, rejectCastTextFormat = dispatch, layout, nil
    module.config.enemyCastTimeFormat = 1
    module:Refresh()
    assert(state.binding.components == remainingComponents)

    castDuration = "secret"
    events.UNIT_SPELLCAST_NOT_INTERRUPTIBLE(module, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "nameplate1")
    assert(state.binding.duration == opaqueCast and state.binding.enabled and label:IsShown(),
        "interruptibility change hid a valid cast time while duration was unavailable")
    castDuration = opaqueCast
    events.UNIT_SPELLCAST_STOP(module, "UNIT_SPELLCAST_STOP", "nameplate1")
    assert(disables == 1 and hides == 1 and not state.binding.enabled and not label:IsShown(),
        "cast stop did not clear the active time exactly once")
    castDuration = "secret"
    events.UNIT_SPELLCAST_START(module, "UNIT_SPELLCAST_START", "nameplate1")
    assert(disables == 1 and hides == 1 and not state.binding.enabled and not label:IsShown() and cast.CastTimeText == nil,
        "secret duration changed the idle timer or reached Blizzard's unsafe timer")
    castDuration = opaqueCast
    events.UNIT_SPELLCAST_NOT_INTERRUPTIBLE(module, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "nameplate1")
    assert(state.binding.duration == castDuration and state.binding.enabled and label:IsShown(),
        "a non-interruptible cast did not recover its duration after cast start")
    events.UNIT_SPELLCAST_STOP(module, "UNIT_SPELLCAST_STOP", "nameplate1")
    castDuration = nil
    channelDuration = setmetatable({}, { __sub = function() error("secret channel arithmetic") end })
    events.UNIT_SPELLCAST_CHANNEL_START(module, "UNIT_SPELLCAST_CHANNEL_START", "nameplate1")
    assert(state.binding.duration == channelDuration and label:IsShown(), "channel duration was not bound")
    events.UNIT_SPELLCAST_NOT_INTERRUPTIBLE(module, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "nameplate1")
    assert(state.binding.duration == channelDuration and state.binding.enabled and label:IsShown(),
        "a non-interruptible channel lost its duration text")
    events.UNIT_SPELLCAST_CHANNEL_STOP(module, "UNIT_SPELLCAST_CHANNEL_STOP", "nameplate1")
    empoweredDuration = setmetatable({}, { __sub = function() error("secret empower arithmetic") end })
    for _, event in ipairs({ "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE" }) do
        state.binding.duration = nil
        events[event](module, event, "nameplate1")
        assert(state.binding.duration == empoweredDuration and state.binding.enabled and label:IsShown(),
            event .. " did not bind the empowered channel's own duration")
    end
    empoweredDuration = nil
    events.UNIT_SPELLCAST_EMPOWER_UPDATE(module, "UNIT_SPELLCAST_EMPOWER_UPDATE", "nameplate1")
    assert(not state.binding.enabled and not label:IsShown(), "an empower without its duration kept a time")
    events.UNIT_SPELLCAST_EMPOWER_STOP(module, "UNIT_SPELLCAST_EMPOWER_STOP", "nameplate1")
    -- A plate shown while its unit already holds an empower is a running
    -- channel (UnitChannelDuration answers); its time still comes from the
    -- empowered duration with the hold (CastingBarFrame.lua adds
    -- GetUnitEmpowerHoldAtMaxTime to the channel's end). An ordinary channel
    -- has no empowered duration and keeps the channel's.
    local empowerChannel = channelDuration
    empoweredDuration = setmetatable({}, { __sub = function() error("secret empower arithmetic") end })
    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(state.binding.duration == empoweredDuration and state.binding.enabled and label:IsShown(),
        "a plate shown mid-empower timed the cast without the hold at its top stage")
    empoweredDuration = nil
    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(state.binding.duration == empowerChannel and state.binding.enabled and label:IsShown(),
        "a plate shown mid-channel lost the channel's time")
    events.UNIT_SPELLCAST_CHANNEL_STOP(module, "UNIT_SPELLCAST_CHANNEL_STOP", "nameplate1")
    events.UNIT_SPELLCAST_CHANNEL_START(module, "UNIT_SPELLCAST_CHANNEL_START", "nameplate1")
    module.config.enemyCastTimeEnabled = false
    module:Refresh()
    assert(cast.CastTimeText == nil and not label:IsShown() and not state.binding.enabled,
        "cast time toggle did not disable the binding")
    module.config.enemyCastTimeEnabled = true
    module:Refresh()
    assert(module.castTimes[cast] == state, "pooled cast created another duration binding")
    module.config.enemyLook = 2
    module:Refresh()
    assert(cast.CastTimeText == nil and not label:IsShown(), "Blizzard look retained Suite's time region")
    module.config.enemyLook = 1
    module:Refresh()
    assert(module.castTimes[cast] == state, "returning from Blizzard look created another binding")

    -- Cleanup disables an active binding even if the pooled label is
    -- temporarily forbidden. Reuse must finish hiding it before an idle pass.
    events.UNIT_SPELLCAST_CHANNEL_START(module, "UNIT_SPELLCAST_CHANNEL_START", "nameplate1")
    assert(state.binding.enabled and label:IsShown(), "forbidden-label fixture needs an active cast")
    local isForbidden = NS.Safety.IsForbidden
    NS.Safety.IsForbidden = function(region) return region == label or isForbidden(region) end
    local beforeHides = hides
    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    assert(not state.binding.enabled and hides == beforeHides, "release wrote a forbidden cast label")
    NS.Safety.IsForbidden = isForbidden
    channelDuration = nil
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(not state.binding.enabled and not label:IsShown() and hides == beforeHides + 1,
        "reusing a plate left the formerly forbidden cast label shown")
end
module:Disable()
assert(cast.CastTimeText == nil and not module.castTimes[cast].binding.enabled,
    "disabled Suite left its cast duration binding active")
local disabledFontReads = name.fontReads
fontHook(uf)
assert(name.fontReads == disabledFontReads, "disabled nameplate hook still inspected plate fonts")
print("Suite nameplates: native lifecycle, cast customization, masks, friendly features, layout and restoration passed")

-- The binding toggles effective native visibility, including native Off with
-- an already enabled Suite skin, with no work in combat/module-off.
do
    local writes = 0
    local setMany = S.SetMany
    S.SetMany = function(id, values, confirm)
        writes = writes + 1
        return setMany(id, values, confirm)
    end
    module.active = true
    local previousNpcMode = module.config.friendlyNPCs
    module.config.enabled, module.config.friendlyNpcSkinEnabled, module.config.friendlyNPCs = true, true, 2
    liveCVars.nameplateShowFriendlyNpcs = "0"
    assert(NS.ToggleFriendlyNPCNameplates() and module.config.friendlyNpcSkinEnabled == true
        and liveCVars.nameplateShowFriendlyNpcs == "1", "NPC binding did not enable native Off on the first press")
    assert(NS.ToggleFriendlyNPCNameplates() and module.config.friendlyNpcSkinEnabled == false
        and liveCVars.nameplateShowFriendlyNpcs == "0", "NPC binding did not disable native plates")
    local said
    NS.Print = function(text) said = text end
    combat = true
    assert(not NS.ToggleFriendlyNPCNameplates() and said == "Not available in combat.", "the binding refused combat silently")
    combat, module.config.enabled = false, false
    assert(not NS.ToggleFriendlyNPCNameplates())
    module.config.enabled, module.config.friendlyNpcSkinEnabled = true, true
    assert(writes == 2)
    module.config.friendlyNPCs, S.SetMany, NS.Print = previousNpcMode, setMany, nil
end

-- Interrupt readiness through the real plate lifecycle (KickReady.lua; the
-- engine side is suite_nameplates_kick_ready_contract.lua). MSUF owns the
-- switch and the look; only while that switch is on may the skin decorate
-- Blizzard's castbar: a plate add paints a running cast, cast events follow
-- it, removal restores it, a reused plate starts from its new unit, MSUF's
-- settings repaint the shown plates, and disabling the module unregisters.
do
    local look = { show = false, style = "fill", marker = false, segment = false,
        readyR = 0, readyG = 1, readyB = 0, readyA = 1, outline = 1, boxSize = 0,
        boxAnchor = "RIGHT", boxOffsetX = 4, boxOffsetY = 0, texture = "msuf-castbar-texture" }
    local castColor, nonColor, unavailableColor = { name = "cast" }, { name = "non" }, { name = "unavailable" }
    local engine = { version = 1, ready = false }
    function engine.Register(_, onChange) engine.onChange = onChange end
    function engine.Unregister() engine.onChange, engine.active = nil, false end
    function engine.SetActive(_, active) engine.active = active end
    function engine.Look() return look end
    function engine.RGBA() if engine.ready then return 0, 1, 0, 1 end return 1, 0, 0, 1 end
    function engine.FillColors() return castColor, nonColor, unavailableColor end
    function engine.SelectColor(ready, notReady) if engine.ready then return ready end return notReady end
    function engine.SlotCount() return 1 end
    function engine.Cooldown() return nil end
    NS.HostBridge.KickReady = function() return engine end
    UnitCastingInfo = function() return "Bolt", "", 1, 0, 1, false, 7, false, 1 end
    UnitChannelInfo = function() return nil end
    local bans = { CreateTexture = cast.CreateTexture, GetStatusBarTexture = cast.GetStatusBarTexture,
        HookScript = cast.HookScript }
    cast.HookScript = function() end
    local create = Region().CreateTexture
    cast.CreateTexture = function(self, ...)
        local texture = create(self, ...)
        function texture:SetVertexColorFromBoolean(value, ifTrue, ifFalse)
            if value then self.vertex = ifTrue else self.vertex = ifFalse end
        end
        return texture
    end
    function cast:GetStatusBarTexture() return self.statusTexture end
    function cast:GetEffectiveScale() return 1 end
    PixelUtil.GetNearestPixelSize = PixelUtil.GetNearestPixelSize or function(size) return size end
    local function Overlay() return module.kicks[cast] and module.kicks[cast].fill end
    castDuration, channelDuration, empoweredDuration = { GetStartTime = function() return 0 end,
        GetEndTime = function() return 1 end }, nil, nil
    uf.isFriend, uf.isPlayer = false, false
    local c = module.config
    local previous = {}
    local questAndCast = { "enemyCastTimeEnabled", "neutralCastTimeEnabled", "friendlyCastTimeEnabled",
        "friendlyNpcCastTimeEnabled", "enemyQuestMarker", "neutralQuestMarker", "friendlyQuestMarker",
        "friendlyNpcQuestMarker", "enemyQuestColors", "neutralQuestColors" }
    for _, key in ipairs(questAndCast) do previous[key], c[key] = c[key], false end
    module.active = true
    module:Refresh()
    assert(not events.QUEST_LOG_UPDATE, "disabled quests kept an event subscription")
    assert(not events.UNIT_SPELLCAST_START, "disabled cast features kept an event subscription")
    c.enemyQuestMarker, c.enemyCastTimeEnabled = true, true
    module:Refresh()
    assert(events.QUEST_LOG_UPDATE and events.UNIT_SPELLCAST_START, "enabled quest or cast option missed its event")
    c.enemyQuestMarker, c.enemyCastTimeEnabled = false, false
    module:Refresh()
    assert(not events.QUEST_LOG_UPDATE and not events.UNIT_SPELLCAST_START, "turning the options off kept subscriptions")
    local oldNameDuringCast = c.enemyNameDuringCast
    c.enemyNameDuringCast = 2
    module:Refresh()
    assert(events.UNIT_SPELLCAST_START and not events.UNIT_SPELLCAST_DELAYED
        and not events.UNIT_SPELLCAST_INTERRUPTIBLE, "cast dimming subscribed to timing or readiness")
    c.enemyCastTimeEnabled = true
    module:Refresh()
    assert(events.UNIT_SPELLCAST_DELAYED and events.UNIT_SPELLCAST_INTERRUPTIBLE, "cast timing missed its updates")
    for event in pairs(events) do
        if event:find("^UNIT_SPELLCAST_") then
            assert(eventUnits[event] == S.NameplateUnits, event .. " listened to every unit, not only the nameplates")
        end
    end
    c.enemyCastTimeEnabled = false
    module:Refresh()
    assert(events.UNIT_SPELLCAST_START and not events.UNIT_SPELLCAST_DELAYED, "cast timing kept updates or removed another consumer")
    c.enemyNameDuringCast = oldNameDuringCast
    module:Refresh()
    assert(not events.UNIT_SPELLCAST_START, "cast dimming kept the cast event subscription")
    assert(engine.onChange, "the running module did not register with MSUF's engine")
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(module.kicks[cast] == nil, "MSUF's nameplate switch is off, yet the castbar was decorated")

    -- MSUF's switch turns on: its settings call repaints the shown plates.
    look.show = true
    engine.onChange("settings")
    assert(events.UNIT_SPELLCAST_START, "MSUF's readiness switch did not subscribe to cast events")
    local overlay = Overlay()
    assert(overlay and overlay.shown and overlay.allPoints == cast.statusTexture and engine.active,
        "MSUF's switch did not show readiness on a plate mid-cast")
    assert(overlay.texture == "msuf-castbar-texture" and overlay.vertex == unavailableColor,
        "the fill is not MSUF's castbar texture in MSUF's unavailable color")
    engine.ready = true
    engine.onChange("readiness")
    assert(overlay.vertex == castColor, "the engine's change did not reach the plate")
    castDuration = nil
    events.UNIT_SPELLCAST_STOP(module, "UNIT_SPELLCAST_STOP", "nameplate1")
    assert(not overlay.shown and engine.active == false, "a finished cast kept its readiness")
    castDuration = { GetStartTime = function() return 2 end, GetEndTime = function() return 3 end }
    events.UNIT_SPELLCAST_START(module, "UNIT_SPELLCAST_START", "nameplate1")
    assert(overlay.shown and engine.active, "a new cast did not show readiness")

    -- MSUF's style changes to its castbar border: the fill gives way.
    look.style = "border"
    engine.onChange("settings")
    local edges = module.kicks[cast].border.edges
    assert(not overlay.shown and edges[1].shown and edges[1].vertexColor[2] == 1, "MSUF's border style did not follow")

    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    assert(not edges[1].shown and engine.active == false and module.kicks[cast].unit == nil,
        "a removed plate kept its readiness")
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(edges[1].shown and engine.active, "a reused plate did not start over")

    -- MSUF's switch turns off: everything is restored at once.
    look.show = false
    engine.onChange("settings")
    assert(not edges[1].shown and engine.active == false, "turning MSUF's switch off left readiness on a plate")
    assert(not events.UNIT_SPELLCAST_START, "turning off the last cast consumer kept event subscriptions")
    look.show = true
    engine.onChange("settings")
    module.active = false
    module:Disable()
    assert(engine.onChange == nil and not edges[1].shown, "disabling the module left readiness registered")
    for _, key in ipairs(questAndCast) do c[key] = previous[key] end
    cast.CreateTexture, cast.GetStatusBarTexture, cast.HookScript = bans.CreateTexture, bans.GetStatusBarTexture, bans.HookScript
end
print("Suite nameplates: interrupt readiness through the plate lifecycle passed")

-- Catalog/talent changes must update already-visible DoTs without a
-- nameplate scan or an unrelated role/quest refresh. Disabled stays idle.
do
    local colors = private.AuraColors
    local configure, apply = colors.Configure, colors.Apply
    local calls, applied, forced = 0, 0, false
    colors.Configure = function(_, force) calls, forced = calls + 1, force end
    colors.Apply = function(frame, unit, enemy)
        assert(frame == uf and unit == "nameplate1" and enemy)
        applied = applied + 1
    end
    local catalogEvents = { "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED",
        "COOLDOWN_VIEWER_DATA_LOADED", "COOLDOWN_VIEWER_TABLE_HOTFIXED", "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }
    module.active, module.config.enemyAuraColorsEnabled = true, false
    module:Enable()
    for _, event in ipairs(catalogEvents) do assert(events[event] == nil, "disabled DoT colors listened to " .. event) end
    module.config.enemyAuraColorsEnabled = true
    module:Refresh()
    for _, event in ipairs(catalogEvents) do
        assert(events[event], "DoT colors missed " .. event)
        local beforeCalls, beforeApplied = calls, applied
        local beforeScans, beforeThreat = scans, #threatCalls
        events[event](module, event)
        assert(calls == beforeCalls + 1 and forced == true and applied == beforeApplied + 1,
            "catalog change did not force-refresh visible DoTs")
        assert(scans == beforeScans and #threatCalls == beforeThreat, "catalog change scanned/reclassified plates")
    end
    -- DoT colors build in combat and while auras are secret (AuraColors.lua
    -- markers): nothing waits for a restriction to end.
    assert(events.ADDON_RESTRICTION_STATE_CHANGED == nil, "DoT colors still wait for aura restrictions")
    -- Blizzard's Edit Mode edges reach the DoT colors (12.1.0 hides them).
    assert(registryCallbacks["EditMode.Enter"] and registryCallbacks["EditMode.Exit"],
        "DoT colors missed Blizzard's Edit Mode edges")
    local editModes, setEditMode = {}, colors.SetEditMode
    colors.SetEditMode = function(active) editModes[#editModes + 1] = active end
    registryCallbacks["EditMode.Enter"](module)
    registryCallbacks["EditMode.Exit"](module)
    assert(editModes[1] == true and editModes[2] == false, "Blizzard's Edit Mode edges missed the DoT colors")
    module.config.enemyAuraColorsEnabled = false
    module:Refresh()
    assert(not registryCallbacks["EditMode.Enter"] and not registryCallbacks["EditMode.Exit"],
        "disabled DoT colors kept Blizzard's Edit Mode callbacks")
    -- Turned on while Edit Mode is open (its edge came while the colors were off).
    editModeOpen, module.config.enemyAuraColorsEnabled = true, true
    module:Refresh()
    assert(editModes[3] == true, "DoT colors turned on in an open Edit Mode missed it")
    editModeOpen, module.config.enemyAuraColorsEnabled = false, false
    module:Refresh()
    colors.SetEditMode = setEditMode
    for _, event in ipairs(catalogEvents) do assert(events[event] == nil, "disabled DoT colors kept " .. event) end
    ClearDeferred()
    local beforeCalls, beforeScans, beforeApplied = calls, scans, applied
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    assert(calls == beforeCalls and scans == beforeScans and applied == beforeApplied,
        "disabled DoT colors added combat-exit work")
    module:Disable()
    colors.Configure, colors.Apply = configure, apply
end
print("Suite nameplates: optional catalog listeners, readiness and disabled combat-exit budget passed")

-- The end of combat applies only the plates a held-back write named
-- (Skin.lua pendingPlates); quests to read again still take every shown
-- plate, and a held-back personal power write (needsRefresh, Power.lua) only
-- the power bars. The 2026-10-11 raid trace: one module-wide flag repainted
-- every shown plate, 0.27-1.05 ms per combat end. Each writer names its own
-- plate.
do
    module.active = true
    module:Enable()
    ClearDeferred()
    local castTime, label, badge = module.castTimes[cast], module.levelLabels[uf], uf.PlayerLevelDiffFrame
    local levelOn, classicBar = module.config.enemyLevelEnabled, NamePlateSetupOptions.useClassicHealthBar
    combat = true
    module.castTimes[cast] = nil
    private.CastTime.Paint(cast, "enemy", "nameplate1", uf)
    assert(DeferredPlate(uf) and module.castTimes[cast] == nil, "a cast time label in combat held back no plate")
    ClearDeferred()
    module.levelLabels[uf], uf.PlayerLevelDiffFrame = nil, nil
    module.config.enemyLevelEnabled, NamePlateSetupOptions.useClassicHealthBar = true, false
    NS.NameplateKinds.Resolve(module.config)
    private.Level.Paint(uf, "enemy", "nameplate1")
    assert(DeferredPlate(uf) and module.levelLabels[uf] == nil, "a level label in combat held back no plate")
    ClearDeferred()
    -- Forever hides Blizzard's level frames under the Suite's number.
    local alphas = module.nativeLevelAlphas
    local frameAlpha = alphas[uf.LevelFrame]
    NS.Client.isForever, uf.PlayerLevelDiffFrame = true, Region()
    uf.PlayerLevelDiffFrame.protected = true
    private.Level.PaintNative(uf, "enemy")
    assert(DeferredPlate(uf) and uf.PlayerLevelDiffFrame:GetAlpha() == 1,
        "a native level alpha in combat changed or held back no plate")
    alphas[uf.PlayerLevelDiffFrame], alphas[uf.LevelFrame] = nil, frameAlpha
    NS.Client.isForever, uf.PlayerLevelDiffFrame = false, nil

    -- Two shown plates: plate (nameplate1) and one whose unit frame has
    -- nothing to paint. A plate pass (ApplyPlate) reads its unitToken.
    local applied = {}
    local function Probe(name, target)
        return setmetatable({}, { __index = function(_, key)
            if key == "unitToken" then applied[name] = (applied[name] or 0) + 1 end
            return target[key]
        end })
    end
    local first, second = Probe("first", plate), Probe("second", { UnitFrame = {} })
    local getPlates = C_NamePlate.GetNamePlates
    C_NamePlate.GetNamePlates = function() scans = scans + 1; return { first, second } end
    local function CombatEnd()
        for key in pairs(applied) do applied[key] = nil end
        local before = scans
        events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
        return scans - before
    end
    -- The cast time and level labels held back above: only their plate.
    private.CastTime.Paint(cast, "enemy", "nameplate1", uf)
    private.Level.Paint(uf, "enemy", "nameplate1")
    combat = false
    assert(CombatEnd() == 1 and applied.first == 1 and applied.second == nil,
        "the end of combat applied a plate no write held back")
    assert(module.castTimes[cast] and module.levelLabels[uf] and not Deferred(),
        "the held-back plate did not get its labels after combat")
    assert(CombatEnd() == 0 and next(applied) == nil, "the end of combat applied plates with nothing held back")
    -- A held-back plate no longer shown has nothing to apply.
    module.pendingPlates[{}] = true
    assert(CombatEnd() == 1 and next(applied) == nil and not Deferred(), "a plate no longer shown was applied")

    -- Quests to read again with a plate held back: every plate as well.
    combat = true
    module.pendingPlates[uf] = true
    combat = false
    private.Roles.pendingQuests.nameplate1 = true
    assert(CombatEnd() == 1 and applied.first == 1 and applied.second == 1 and not Deferred(),
        "quests to read again with a held-back plate did not apply every plate")
    -- Quests alone repaint the active units without a plate scan.
    private.Roles.pendingQuests.nameplate1 = true
    assert(CombatEnd() == 0 and next(applied) == nil, "quests alone scanned or applied plates")

    -- A write the pass itself cannot make (an inaccessible debuff list)
    -- waits for the next end of combat.
    module.config.enemyAurasOffsetX = 7
    module:Refresh()
    combat = true
    layoutHook(uf)
    combat = false
    local isForbidden = NS.Safety.IsForbidden
    NS.Safety.IsForbidden = function(region) return region == aura.DebuffListFrame end
    assert(CombatEnd() == 1 and applied.first == 1 and applied.second == nil and DeferredPlate(uf),
        "a write held back during the pass was lost or applied every plate")
    NS.Safety.IsForbidden = isForbidden
    assert(CombatEnd() == 1 and applied.first == 1 and applied.second == nil and not Deferred(),
        "the plate held back during the pass was not applied at the next end of combat")

    module.config.enemyAurasOffsetX = 0
    module:Refresh()
    C_NamePlate.GetNamePlates = getPlates
    module.castTimes[cast] = module.castTimes[cast] or castTime
    module.levelLabels[uf], uf.PlayerLevelDiffFrame = module.levelLabels[uf] or label, badge
    module.config.enemyLevelEnabled, NamePlateSetupOptions.useClassicHealthBar = levelOn, classicBar
    module.active = false
    module:Disable()
    ClearDeferred()
end
print("Suite nameplates: per-plate combat-end pass, module-wide fallback and held-back writers passed")

-- Native target scaling uses the same leased CVar and combat replay as size.
do
    local c = module.config
    local enabled, percent, look = c.targetScaleEnabled, c.targetScalePercent, c.enemyLook
    local restore = S.RestoreCVar
    S.RestoreCVar = function(id, key)
        restore(id, key)
        if key == "nameplateSelectedScale" then liveCVars[key] = "1.1" end
    end
    liveCVars.nameplateSelectedScale = "1.1"
    c.targetScaleEnabled, c.targetScalePercent, c.enemyLook = true, 130, 2
    private.CVars.Apply(module)
    assert(cvars.nameplateSelectedScale == "1.3", "native selected size was not applied")
    c.targetScaleEnabled = false
    private.CVars.Apply(module)
    assert(liveCVars.nameplateSelectedScale == "1.1" and restored.nameplateSelectedScale,
        "turning selected size off did not return native ownership")
    combat = true
    c.targetScaleEnabled, c.targetScalePercent = true, 140
    private.CVars.Apply(module)
    assert(module.cvarsPending and liveCVars.nameplateSelectedScale == "1.1",
        "selected size wrote its CVar during combat")
    combat = false
    private.CVars.Apply(module)
    assert(not module.cvarsPending and liveCVars.nameplateSelectedScale == "1.4",
        "held selected size did not apply after combat")
    c.targetScaleEnabled = false
    private.CVars.Apply(module)
    c.targetScaleEnabled, c.targetScalePercent, c.enemyLook = enabled, percent, look
    S.RestoreCVar = restore
end
print("Suite nameplates: native target scale apply, restore and combat replay passed")

do
    local config, label = module.config, uf.name
    local oldGetPoint, oldGetJustifyH, oldRestricted, oldAccess = label.GetPoint, label.GetJustifyH,
        label.IsAnchoringRestricted, label.CanBeAccessedInContext
    local oldLook, oldOnlyName = config.look, uf.showOnlyName
    config.look, uf.showOnlyName = 4, false
    label:ClearAllPoints()
    label:SetPoint("LEFT", bar, "LEFT", 4, 0)
    label:SetJustifyH("LEFT")
    label.CanBeAccessedInContext = function() return true end
    label.IsAnchoringRestricted = function() return false end
    label.GetJustifyH = function(self) return self.justify end
    label.GetPoint = function(self, index) return unpack(self.points[index]) end
    config.enemyNameRelativeAnchor = 10
    ConfigureLayout(config)
    private.Layout.Apply(uf, "enemy", config, true)
    assert(label.points[1][1] == "BOTTOMRIGHT" and label.points[1][2] == bar and label.justify == "RIGHT")
    config.enemyNameRelativeAnchor = 1
    ConfigureLayout(config)
    private.Layout.Apply(uf, "enemy", config, true)
    assert(label.points[1][1] == "LEFT" and label.points[1][4] == 4 and label.justify == "LEFT", "original name anchor was lost")
    label.GetPoint, label.GetJustifyH, label.IsAnchoringRestricted, label.CanBeAccessedInContext =
        oldGetPoint, oldGetJustifyH, oldRestricted, oldAccess
    config.look, uf.showOnlyName = oldLook, oldOnlyName
end

-- The optional enemy row follows real nameplate events and owns every write.
do
    local settings, bottom = module.config, uf.CastBarsContainer
    local nativeCreate = CreateFrame
    local current, maximum, token = 35, 0, "MANA"
    local reads, created, owned = 0, 0, nil
    local function Allowed()
        return false
    end
    uf.IsAnchoringRestricted, bar.IsAnchoringRestricted, bottom.IsAnchoringRestricted = Allowed, Allowed, Allowed
    bottom.IsProtected = bar.IsProtected
    Enum.StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 }
    PowerBarColor = { MANA = { r = 0.1, g = 0.4, b = 1 }, RAGE = { r = 1, g = 0, b = 0 },
        ENERGY = { r = 1, g = 0.9, b = 0 } }
    Enum.PowerType.Energy = 3
    local displayedType = Enum.PowerType.Mana
    UnitPowerType = function() return displayedType, token end
    local nativeHasPower, hasPower = UnitHasPowerType, true
    local presenceReads, queriedTypes = 0, {}
    UnitHasPowerType = function(unit, powerType)
        assert(unit == "nameplate1", "resource presence read an unrelated unit")
        presenceReads = presenceReads + 1
        queriedTypes[powerType] = (queriedTypes[powerType] or 0) + 1
        return hasPower
    end
    local requested
    UnitPowerMax = function(_, powerType) requested = powerType; return maximum end
    local valueType
    UnitPower = function(unit, powerType)
        valueType = powerType
        assert(unit == "nameplate1", "enemy power read an unrelated unit")
        reads = reads + 1
        return current
    end
    CreateFrame = function(kind, globalName, parent)
        local frame = nativeCreate(kind, globalName, parent)
        if kind == "StatusBar" and owned and parent == owned then
            function frame:SetStatusBarTexture() end
            function frame:SetStatusBarColor(...) self.tint = { ... } end
            function frame:SetMinMaxValues(_, max) self.maximum = max end
            function frame:SetValue(value) self.value = value end
            local fill = Region()
            function fill:SetBlendMode(mode) self.blendMode = mode end
            function frame:GetStatusBarTexture() return fill end
            function frame:CreateAnimationGroup()
                local group, alpha = {}, {}
                function group:CreateAnimation() return alpha end
                function group:SetScript(_, handler) self.finish = handler end
                function group:Play() self.playing = true end
                function group:IsPlaying() return self.playing end
                function group:Stop() self.playing = false end
                function alpha:SetFromAlpha() end
                function alpha:SetToAlpha() end
                function alpha:SetStartDelay() end
                function alpha:SetDuration() end
                return group
            end
        end
        if kind ~= "StatusBar" or parent ~= bar then return frame end
        created, owned = created + 1, frame
        frame.rangeWrites, frame.valueWrites, frame.pointWrites = 0, 0, 0
        frame.IsAnchoringRestricted = function() return true end
        function frame:IsVisible() error("enemy power must use its owned visibility events") end
        function frame:Show()
            local wasShown = self.shown
            self.shown = true
            if not wasShown and bar.shown and self.scripts.OnShow then self.scripts.OnShow(self) end
        end
        function frame:RegisterUnitEvent(event, unit) self.registeredEvent, self.registeredUnit = event, unit end
        function frame:UnregisterEvent(event)
            assert(event == "UNIT_POWER_UPDATE")
            self.registeredEvent, self.registeredUnit = nil, nil
        end
        local fill = Region()
        function frame:SetStatusBarTexture(texture) fill:SetTexture(texture) end
        function frame:GetStatusBarTexture() return fill end
        function frame:GetValue() return self.value end
        function frame:SetStatusBarColor(r, g, b) self.tint = { r, g, b } end
        function frame:SetMinMaxValues(_, max)
            self.maximum = max
            self.rangeWrites = self.rangeWrites + 1
        end
        function frame:SetValue(value, interpolation)
            self.value, self.interpolation = value, interpolation
            self.valueWrites = self.valueWrites + 1
        end
        local point = frame.SetPoint
        function frame:SetPoint(...)
            self.pointWrites = self.pointWrites + 1
            assert(not bottom.protected and not bar.protected and not uf.protected,
                "enemy power anchored to a protected frame")
            point(self, ...)
        end
        return frame
    end

    local function NativeEvent(event)
        events[event](module, event, "nameplate1")
    end
    local function Update(eventToken, unit)
        owned.scripts.OnEvent(owned, "UNIT_POWER_UPDATE", unit or "nameplate1", eventToken)
    end
    module.active, uf.isFriend, bar.shown = true, false, true
    settings.enemyLook, settings.enemy, settings.enemyPowerEnabled = 1, true, false
    local observe, sharedChanged = NS.HostBridge.ObserveSharedNameplateBars
    NS.HostBridge.ObserveSharedNameplateBars = function(callback) sharedChanged = callback end
    module:Enable()
    NS.HostBridge.ObserveSharedNameplateBars = observe
    assert(not events.UNIT_MAXPOWER and created == 0, "disabled enemy power retained work")
    settings.enemyPowerEnabled, settings.enemyPowerSmooth = true, true
    settings.enemyPowerHeight, settings.enemyPowerWidth = 7, 16
    settings.enemyPowerOffsetX, settings.enemyPowerOffsetY = 9, -4
    module:Refresh()
    assert(events.UNIT_MAXPOWER and created == 0, "a public zero maximum allocated a row")

    maximum, hasPower = "secret", false
    local beforePresence = presenceReads
    local manaQueries = queriedTypes[Enum.PowerType.Mana] or 0
    NativeEvent("UNIT_MAXPOWER")
    assert(created == 0 and reads == 0 and presenceReads == beforePresence + 1
        and queriedTypes[Enum.PowerType.Mana] == manaQueries + 1,
        "a mob without mana and with a restricted maximum allocated a resource row")

    maximum, hasPower, combat, bottom.protected = 100, true, true, true
    NativeEvent("UNIT_MAXPOWER")
    assert(created == 0 and module.pendingPlates[uf],
        "enemy power attached to a protected cast container in combat or lost its retry")
    bottom.protected, bar.shown = false, false
    local function SameFamily() return true end
    uf.IsAnchoringRestricted, bar.IsAnchoringRestricted, bottom.IsAnchoringRestricted = SameFamily, SameFamily, SameFamily
    local hiddenReads = reads
    NativeEvent("UNIT_MAXPOWER")
    assert(created == 1 and not owned.registeredUnit and reads == hiddenReads,
        "an anchor-restricted native family refused its own power row or started hidden updates")
    bar.shown = true
    owned.scripts.OnShow(owned)
    assert(created == 1 and owned.mouse == false and owned.alpha == 1
        and owned.registeredUnit == "nameplate1" and owned.registeredEvent == "UNIT_POWER_UPDATE"
        and owned.maximum == 100 and owned.value == 35 and owned.interpolation == 0, "combat bind did not seed the owned row")
    assert(owned.height == 7 and owned:GetStatusBarTexture():GetTexture() == "Interface\\Buttons\\WHITE8X8" and owned.tint[1] == 0.1
        and owned.points[1][2] == bottom and owned.points[1][5] == -5
        and owned.points[2][2] == bar and owned.points[2][4] == 1 and owned.points[3][4] == 17,
        "enemy power appearance and independent row geometry were not applied")

    local before = reads
    Update("RAGE")
    Update("MANA", "nameplate2")
    assert(reads == before, "unrelated unit or power type reached the power reader")
    beforePresence = presenceReads
    current = 0
    Update("MANA")
    assert(owned.alpha == 1 and owned.value == 0 and owned.maximum == 100, "empty mana hid an existing resource")
    current = 42
    Update("MANA")
    assert(owned.value == 42 and owned.interpolation == 1, "native interpolation was not applied")
    local writes = owned.valueWrites
    local function RepeatedPower() Update("MANA") end
    local instructions = 0
    debug.sethook(function() instructions = instructions + 1 end, "", 1)
    RepeatedPower()
    debug.sethook()
    collectgarbage("collect")
    collectgarbage("stop")
    RepeatedPower()
    local memory = collectgarbage("count")
    for _ = 1, 100 do RepeatedPower() end
    local growth = collectgarbage("count") - memory
    collectgarbage("restart")
    assert(presenceReads == beforePresence, "steady power updates rechecked resource presence")
    assert(owned.valueWrites == writes and owned.rangeWrites == 1 and instructions <= 105 and growth < 1,
        "steady power events repeated widget writes or exceeded their hot-path budget")
    print(("Enemy power steady event: %d instructions, %.2f KB per 100"):format(instructions, growth))

    local points = owned.pointWrites
    module:Refresh()
    assert(owned.pointWrites == points and owned.valueWrites == writes, "unchanged refresh rewrote the power row")

    CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    cast.HookScript = function() end
    for _, region in ipairs({ name, bar.Text, bar.LeftText, bar.RightText }) do
        region.CanBeAccessedInContext = function() return true end
    end
    settings.enemyHealthGradientEnabled, settings.enemyPowerGradientEnabled = true, true
    settings.enemyHealthGradientDirRight, settings.enemyHealthGradientDirDown = false, true
    settings.enemyPowerGradientStrength, settings.enemyPowerGradientColor = 60, "ff0000"
    uf.protected = true
    module:Refresh()
    assert(module.pendingPlates[uf] and not module.visuals[bar].gradient, "protected health gradient did not defer")
    uf.protected, combat = false, false
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    local healthGradient = assert(module.visuals[bar].gradient[4], "deferred health gradient did not paint")
    local powerGradient = assert(owned.powerGradient[2], "power gradient did not paint")
    assert(healthGradient.shown and healthGradient.allPoints == bar:GetStatusBarTexture()
        and healthGradient.gradient[1] == "VERTICAL" and healthGradient.gradient[2].a == .45
        and healthGradient.gradient[3].a == 0, "health gradient must follow the fill and shade its lower edge")
    assert(powerGradient.shown and powerGradient.allPoints == owned:GetStatusBarTexture()
        and powerGradient.gradient[2].a == 0 and powerGradient.gradient[3].r == 1
        and powerGradient.gradient[3].a == .60, "power gradient must follow the fill with its own color and strength")
    settings.enemyFadeHealth, settings.enemyFadePower = 50, 80
    module:Refresh()
    assert(healthGradient:GetAlpha() == .5 and powerGradient:GetAlpha() == .8, "gradients must follow fill opacity")
    Update("MANA")
    assert(healthGradient.gradientWrites == 1 and powerGradient.gradientWrites == 1,
        "resource ticks and unchanged refreshes must not reconfigure the gradients")
    local nativeFill = bar.barTexture
    bar.barTexture = Region()
    module:Refresh()
    assert(healthGradient.allPoints == bar.barTexture and healthGradient.gradientWrites == 1,
        "the gradient did not follow a replaced native fill")
    bar.barTexture = nativeFill
    settings.enemyHealthGlossEnabled, settings.enemyHealthGlossStrength = true, 75
    settings.enemyPowerGlossEnabled, settings.enemyPowerGlossStrength = true, 80
    module:Refresh()
    local healthGloss = assert(bar.textures[#bar.textures])
    local powerGloss = assert(owned.textures[#owned.textures])
    assert(healthGloss.shown and healthGloss.allPoints == nativeFill and healthGloss:GetAlpha() == .5)
    assert(powerGloss.shown and powerGloss.allPoints == owned:GetStatusBarTexture() and powerGloss:GetAlpha() == .8)
    assert(healthGloss.gradient[3].a == .75 * .65 and powerGloss.gradient[3].a == .8 * .65,
        "the fallback gloss did not use independent strengths")
    assert(healthGradient.gradientWrites == 1 and powerGradient.gradientWrites == 1,
        "editing gloss rewrote the independent gradients")
    settings.enemyLook = 2
    module:Refresh()
    assert(not healthGradient.shown and not healthGloss.shown and not owned.shown and owned.alpha == 1,
        "Blizzard look retained the finish")
    settings.enemyLook = 1
    settings.enemyHealthGradientEnabled, settings.enemyPowerGradientEnabled = false, false
    settings.enemyHealthGlossEnabled, settings.enemyPowerGlossEnabled = false, false
    settings.enemyFadeHealth, settings.enemyFadePower = nil, nil
    module:Refresh()
    assert(not healthGradient.shown and not powerGradient.shown
        and healthGradient:GetAlpha() == 1 and powerGradient:GetAlpha() == 1, "reset left gradient art or opacity behind")
    assert(not healthGloss.shown and not powerGloss.shown, "reset left gloss art behind")
    local readShared, sharedFill = NS.HostBridge.SharedNameplateBars, "shared-power-fill"
    NS.HostBridge.SharedNameplateBars = function()
        return { powerFillTexture = sharedFill, powerBackgroundTexture = "shared-power-background" }
    end
    settings.enemyPowerFillTexture, settings.enemyPowerBackgroundTexture = "local-power-fill", "local-power-background"
    for _, override in ipairs({ false, true, false }) do
        settings.enemyBarsOverride = override
        module:Refresh()
        local prefix = override and "local" or "shared"
        assert(owned:GetStatusBarTexture():GetTexture() == prefix .. "-power-fill"
            and owned.enemyPowerBackground:GetTexture() == prefix .. "-power-background",
            "the live Resource Bar did not switch between its Shared and Nameplates textures")
    end
    local apply, applies = S.Apply, 0
    S.Apply = function(id)
        assert(id == "nameplates")
        applies = applies + 1
        module:Refresh()
    end
    local beforeSharedChange = #queuedTimers
    sharedFill = "updated-shared-power-fill"
    sharedChanged()
    sharedChanged()
    assert(#queuedTimers == beforeSharedChange + 1, "Shared updates did not coalesce")
    queuedTimers[#queuedTimers]()
    assert(applies == 1 and owned:GetStatusBarTexture():GetTexture() == sharedFill, "Shared did not repaint a visible plate")
    sharedChanged()
    queuedTimers[#queuedTimers]()
    assert(applies == 1, "an unchanged Shared appearance repainted all plates")
    S.Apply = apply
    NS.HostBridge.SharedNameplateBars = readShared
    settings.enemyPowerFillTexture, settings.enemyPowerBackgroundTexture, settings.enemyBarsOverride = nil, nil, nil
    module:Refresh()
    combat = true

    settings.enemyPowerSmooth = false
    module:Refresh()
    assert(owned.interpolation == 0 and owned.pointWrites == points, "turning smoothing off did not snap the bar")
    owned.scripts.OnHide(owned)
    before = reads
    Update("MANA")
    assert(not owned.registeredUnit and reads == before, "a hidden plate still read power")
    current = 51
    owned.scripts.OnShow(owned)
    assert(owned.registeredUnit == "nameplate1" and owned.value == 51 and owned.interpolation == 0,
        "a shown plate did not reseed after suspension")

    current, token, displayedType, bottom.protected = 73, "ENERGY", Enum.PowerType.Energy, true
    local energyQueries = queriedTypes[Enum.PowerType.Energy] or 0
    NativeEvent("UNIT_DISPLAYPOWER")
    assert(owned.value == 73 and owned.tint[2] == 0.9 and owned.pointWrites == points
        and queriedTypes[Enum.PowerType.Energy] == energyQueries + 1,
        "the plate did not switch to energy without touching protected anchors")
    bottom.protected = false
    local oldGlobalFont = NS.GlobalFontPath
    NS.GlobalFontPath = function() return "font" end
    settings.enemyPowerTextVisible, settings.enemyPowerTextMode = true, 2
    settings.enemyPowerTextRendering, settings.enemyPowerTextShadow = 2, true
    settings.enemyPowerTextShadowOpacity, settings.enemyPowerTextShadowDistance = 40, 2
    module:Refresh()
    local powerText = assert(owned.enemyPowerText)
    assert(powerText.text == "73 / 100" and powerText.shown and owned.pointWrites == points)
    assert(powerText.effects[1] == 2 and powerText.effects[2] and powerText.effects[3] == 40 and powerText.effects[4] == 2,
        "power text did not receive rendering and shadow settings")
    current = 61
    Update("ENERGY")
    assert(powerText.text == "61 / 100", "the resource event did not update the owned text")
    hasPower, maximum = false, "secret"
    NativeEvent("UNIT_DISPLAYPOWER")
    local beforeHiddenUpdate = reads
    Update("ENERGY")
    assert(owned.alpha == 0 and not owned.registeredUnit and reads == beforeHiddenUpdate
        and not private.Power.EnemyBar(uf) and not private.Power.TextRegion(uf),
        "a missing resource left its row, text or power updates active")
    local GEOMETRY = { Height = 7, Width = 16, OffsetX = 9, OffsetY = -4 }
    do
        local priorTimers, priorTime = C_Timer, GetTime
        local pointerClock = support.Clock(0)
        local accessChecks, denied = 0, false
        powerText.CanBeAccessedInContext = function()
            accessChecks = accessChecks + 1
            return not denied
        end
        settings.enemyPowerTextMouseover = true
        settings.enemyPowerTextFadeIn, settings.enemyPowerTextFadeOut = 0, 0
        module:Refresh()
        local lookup = C_NamePlate.GetNamePlateForUnit
        local function Pointer(inside)
            C_NamePlate.GetNamePlateForUnit = inside and function(unit)
                if unit == "mouseover" then return plate end
                return lookup(unit)
            end or lookup
            NativeEvent("UPDATE_MOUSEOVER_UNIT")
        end
        for _, event in ipairs({ "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
            hasPower, maximum, accessChecks = true, 100, 0
            NativeEvent(event)
            assert(private.Power.TextRegion(uf) == powerText and powerText:GetAlpha() == 0,
                event .. " revealed resource text outside mouseover")
            assert(accessChecks == 1, event .. " must check the new label exactly once")
            Pointer(true)
            assert(powerText:GetAlpha() == 1, "new resource text did not follow mouse entry")
            C_NamePlate.GetNamePlateForUnit = lookup
            pointerClock.Advance(.05)
            assert(powerText:GetAlpha() == 0, "new resource text did not follow mouse exit")
            hasPower, maximum = false, 0
            NativeEvent(event)
            assert(not private.Power.TextRegion(uf) and powerText:GetAlpha() == 1, "lost resource kept its hover rule")
        end
        local setAlpha, getAlpha = powerText.SetAlpha, powerText.GetAlpha
        function powerText:SetAlpha(value)
            assert(not denied, "wrote inaccessible power text alpha")
            setAlpha(self, value)
        end
        function powerText:GetAlpha()
            assert(not denied, "read inaccessible power text alpha")
            return getAlpha(self)
        end
        local function Resource(value)
            hasPower, maximum = value > 0, value
            NativeEvent("UNIT_MAXPOWER")
        end
        for _, regen in ipairs({ false, true }) do
            for _, rebind in ipairs({ true, false }) do
                combat = true
                ClearDeferred()
                if rebind then
                    Resource(100)
                    assert(powerText:GetAlpha() == 0)
                    denied = true
                    Resource(0)
                    Pointer(true)
                end
                denied, accessChecks = true, 0
                Resource(100)
                assert(accessChecks == 1 and private.Power.TextRegion(uf) == powerText)
                denied = false
                if regen then
                    assert(DeferredPlate(uf), "denied power text was lost before combat ended")
                    combat = false
                    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
                    assert(powerText:GetAlpha() == (rebind and 1 or 0), "combat exit missed the current power text rule")
                elseif not rebind then
                    Pointer(true)
                end
                Pointer(false)
                assert(powerText:GetAlpha() == 0, "power text lost its rule when access returned")
                Pointer(true)
                assert(powerText:GetAlpha() == 1, "power text failed to reveal after denial")
                Pointer(false)
                assert(powerText:GetAlpha() == 0 and maximum == 100, "power text escaped after denial")
                Resource(0)
                assert(powerText:GetAlpha() == 1, "power text lost its original alpha after denial")
            end
        end
        local function NeutralRebind()
            local oldReaction, oldFighting, reaction = UnitReaction, UnitAffectingCombat, 2
            UnitReaction, UnitAffectingCombat = function() return reaction end, function() return false end
            settings.neutralPowerEnabled, settings.neutralPowerTextVisible, settings.neutralPowerTextMouseover = true, true, false
            for key, value in pairs(GEOMETRY) do settings["neutralPower" .. key] = value end
            module:Refresh()
            for _, regen in ipairs({ false, true }) do
                combat = true
                Resource(100)
                assert(private.PlateScope(uf) == "enemy" and powerText:GetAlpha() == 0)
                denied = true
                Resource(0)
                reaction = 4
                NativeEvent("UNIT_FLAGS")
                assert(private.PlateScope(uf) == "neutral" and not private.Power.TextRegion(uf))
                ClearDeferred()
                denied, accessChecks = regen, 0
                Resource(100)
                assert(private.Power.TextRegion(uf) == powerText and powerText.shown and owned.alpha == 1)
                if regen then
                    assert(DeferredPlate(uf), "denied neutral power text restore was not queued")
                    combat, denied = false, false
                    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
                end
                assert(powerText:GetAlpha() == 1, "neutral power text kept the enemy's mouseover alpha")
                accessChecks = 0
                Resource(0)
                Resource(100)
                assert(accessChecks == 0 and private.Power.TextRegion(uf) == powerText and powerText:GetAlpha() == 1,
                    "neutral power text without a rule retained a hover binding")
                Resource(0)
                reaction = 2
                NativeEvent("UNIT_FLAGS")
            end
            UnitReaction, UnitAffectingCombat = oldReaction, oldFighting
            for key in pairs(GEOMETRY) do settings["neutralPower" .. key] = nil end
            settings.neutralPowerEnabled, settings.neutralPowerTextVisible, settings.neutralPowerTextMouseover = nil, nil, nil
        end
        NeutralRebind()
        C_Timer, GetTime = priorTimers, priorTime
        combat = true
        powerText.SetAlpha, powerText.GetAlpha = setAlpha, getAlpha
        powerText.CanBeAccessedInContext = bar.Text.CanBeAccessedInContext
        settings.enemyPowerTextMouseover, settings.enemyPowerTextFadeIn, settings.enemyPowerTextFadeOut = nil, nil, nil
        module:Refresh()
    end
    hasPower, maximum, current = true, 100, 0
    NativeEvent("UNIT_MAXPOWER")
    assert(owned.alpha == 1 and owned.registeredUnit == "nameplate1" and powerText.text == "0 / 100" and created == 1,
        "an empty resource did not restore the existing row and text")

    settings.enemyPowerTextVisible = false
    module:Refresh()
    assert(not powerText.shown, "turning the text off did not clear the owned row")
    -- One unit frame serves every plate type: a new type brings its own text without a settings change.
    local oldReaction, oldFighting, reaction = UnitReaction, UnitAffectingCombat, 2
    UnitReaction, UnitAffectingCombat = function() return reaction end, function() return false end
    settings.enemyPowerTextVisible, settings.neutralPowerEnabled, settings.neutralPowerTextMode = true, true, 1
    for _, recycled in ipairs({ false, true }) do
        for _, neutralText in ipairs({ false, "0" }) do
            settings.neutralPowerTextVisible = neutralText ~= false
            module:Refresh()
            for _, kind in ipairs({ { 4, neutralText }, { 2, "0 / 100" }, { 4, neutralText }, { 2, "0 / 100" } }) do
                if recycled then NativeEvent("NAME_PLATE_UNIT_REMOVED") end
                reaction = kind[1]
                NativeEvent(recycled and "NAME_PLATE_UNIT_ADDED" or "UNIT_FLAGS")
                local label = private.Power.TextRegion(uf)
                assert(owned.alpha == 1 and powerText.shown == (kind[2] ~= false) and (label and label.text or false) == kind[2],
                    "a plate kept the power text of the type its frame showed before")
            end
        end
    end
    -- A label write that combat held back is made up for, although unit, bar plan and settings are the same by then.
    for key, value in pairs(GEOMETRY) do settings["neutralPower" .. key] = value end
    module:Refresh()
    owned.protected, reaction = true, 4
    NativeEvent("UNIT_FLAGS")
    assert(powerText.text == "0 / 100" and module.pendingPlates[uf], "the protected power text was written in combat or lost its retry")
    owned.protected, combat = false, false
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    assert(powerText.shown and powerText.text == "0", "the text held back in combat kept the previous plate type")
    combat = true
    UnitReaction, UnitAffectingCombat = oldReaction, oldFighting
    for key in pairs(GEOMETRY) do settings["neutralPower" .. key] = nil end
    settings.enemyPowerTextVisible, settings.neutralPowerEnabled = false, nil
    settings.neutralPowerTextMode, settings.neutralPowerTextVisible = nil, nil
    module:Refresh()
    NS.GlobalFontPath = oldGlobalFont

    settings.enemyPowerSource, settings.enemyPowerEmbed, settings.enemyPowerBorder = 5, true, true
    settings.enemyPowerBorderSize, settings.enemyPowerChunked = 2, true
    energyQueries = queriedTypes[Enum.PowerType.Energy]
    module:Refresh()
    assert(requested == 3 and valueType == 3 and queriedTypes[Enum.PowerType.Energy] == energyQueries + 1
        and owned.enemyPowerToken == "ENERGY" and owned.points[1][2] == bar)
    assert(owned.enemyPowerBorder.borderSize == 2 and owned.enemyPowerLoss.bar.maximum == 100)
    local loss = owned.enemyPowerLoss
    current = 74
    Update("ENERGY")
    assert(not loss.bar.shown, "a resource gain left a loss trail")
    current = 52
    Update("ENERGY")
    assert(owned.value == 52 and owned.interpolation == 0 and loss.bar.value == 74 and loss.bar.shown)
    settings.enemyPowerDetached, settings.enemyPowerDetachedWidth, settings.enemyPowerDetachedHeight = true, 110, 9
    module:Refresh()
    assert(owned.points[1][1] == "CENTER" and owned.width == 110 and owned.height == 9)
    settings.enemyPowerSource, settings.enemyPowerEmbed, settings.enemyPowerDetached = 1, false, false
    settings.enemyPowerBorder, settings.enemyPowerChunked = false, false
    module:Refresh()
    assert(not loss.bar.shown and owned.enemyPowerBorder.borderSize == 0)
    points = owned.pointWrites
    current = 61
    Update("ENERGY")
    assert(owned.value == 61 and created == 1, "an energy update failed or allocated a new bar")

    local Strict = support.StrictSecrets(root)
    Strict.Install()
    Strict.GUARD_NAMES.falsy.Public = true
    NS.Public = function(value) return value ~= "secret" and not Strict.IsSecret(value) end
    local secretMax, secretValue, secretToken = Strict.New(), Strict.New(), Strict.New("string")
    local stop = Strict.Watch({
        root .. "/MSUF_Suite_Nameplates/Power.lua",
        root .. "/MSUF_Suite/Core/NameplatePowerStyle.lua",
    }, { strict = true })
    settings.enemyPowerChunked = true
    module:Refresh()
    local secretProtection = Strict.New("boolean")
    bottom.IsAnchoringRestricted = function() return secretProtection end
    NativeEvent("UNIT_MAXPOWER")
    assert(owned.alpha == 0 and not owned.registeredUnit, "secret anchor restriction allowed an attached row")
    bottom.IsAnchoringRestricted = Allowed
    current, maximum, token, hasPower = secretValue, secretMax, secretToken, Strict.New("boolean")
    NativeEvent("UNIT_MAXPOWER")
    Update(secretToken)
    Update("MANA", secretToken)
    assert(rawequal(loss.bar.value, secretValue), "the loss mask did not receive the previous restricted value")
    settings.enemyPowerChunked = false
    assert(rawequal(owned.maximum, secretMax) and rawequal(owned.value, secretValue)
        and owned.enemyPowerValue == nil and owned.enemyPowerMaximum == nil and owned.tint[1] ~= 0.1,
        "restricted resource data was not forwarded straight to the native sinks")
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))

    current, maximum, token, hasPower = 9, 20, "RAGE", true
    NativeEvent("NAME_PLATE_UNIT_REMOVED")
    assert(owned.alpha == 0 and not owned.registeredUnit, "recycled plate leaked the previous unit's power")
    NativeEvent("NAME_PLATE_UNIT_ADDED")
    assert(created == 1 and owned.maximum == 20 and owned.value == 9 and owned.tint[1] == 1,
        "a recycled plate did not seed the next unit immediately")
    do
        local enemySkin, neutralSkin, neutralPower = settings.enemySkinEnabled, settings.neutralSkinEnabled, settings.neutralPowerEnabled
        local reaction = 2
        UnitReaction, UnitAffectingCombat = function() return reaction end, function() return false end
        combat = false
        settings.enemySkinEnabled, settings.neutralSkinEnabled, settings.neutralPowerEnabled = false, true, true
        module:Refresh()
        assert(private.IsSkinSuppressed(uf) and uf:GetAlpha() == 0 and not owned.registeredUnit and events.UNIT_MAXPOWER)
        local inactiveReads = reads
        for _, locked in ipairs({ false, true }) do
            combat = locked
            NativeEvent("UNIT_MAXPOWER")
            Update("RAGE")
            assert((not owned.shown or owned.alpha == 0) and not owned.registeredUnit and reads == inactiveReads,
                "a maximum change restarted the suppressed enemy power row")
        end
        combat, reaction, current = false, 4, 12
        NativeEvent("UNIT_FLAGS")
        assert(owned.shown and owned.alpha == 1 and owned.registeredUnit == "nameplate1" and owned.value == current,
            "neutral plate did not seed power")
        reaction = 2
        NativeEvent("UNIT_FLAGS")
        assert(not owned.registeredUnit and not owned.shown and owned.alpha == 1,
            "return to a disabled enemy kept power active")
        -- Combat release falls back to alpha 0, then FlushPending hides on PLAYER_REGEN_ENABLED.
        reaction = 4
        NativeEvent("UNIT_FLAGS")
        assert(owned.shown and owned.alpha == 1)
        combat, reaction = true, 2
        NativeEvent("UNIT_FLAGS")
        assert(owned.shown and owned.alpha == 0 and not owned.registeredUnit,
            "combat release did not retire enemy power safely via alpha 0")
        combat = false
        events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
        assert(not owned.shown and owned.alpha == 1,
            "combat exit did not truly hide a combat-released enemy power bar")
        -- Combat reuse of an OOC-hidden unprotected power bar succeeds even if bottom (cast container) is protected.
        combat, bottom.protected, reaction = true, true, 4
        NativeEvent("UNIT_FLAGS")
        assert(owned.shown and owned.alpha == 1 and owned.registeredUnit == "nameplate1",
            "unprotected hidden enemy power bar failed to re-show in combat when cast container was protected")
        bottom.protected, combat = false, false
        settings.enemySkinEnabled, settings.neutralSkinEnabled, settings.neutralPowerEnabled = enemySkin, neutralSkin, neutralPower
        UnitReaction, UnitAffectingCombat = oldReaction, oldFighting
        current = 14
        module:Refresh()
        assert(owned.registeredUnit == "nameplate1" and owned.value == current, "restoring the enemy skin missed power")
        combat = true
    end
    settings.enemyLook = 2
    module:Refresh()
    assert(not events.UNIT_MAXPOWER and owned.alpha == 0 and not owned.registeredUnit,
        "switching to the Blizzard look left the enemy row active")
    combat = false
    module:Disable()
    UnitHasPowerType = nativeHasPower
end
print("Suite enemy nameplate power: combat, ownership, style, secrets, visibility, lifecycle and budget passed")

do
    NS.IsSecret = function(value) return not NS.Public(value) end
    UnitCastingDuration, UnitChannelDuration = function() end, function() end
    cast.HookScript = function() end
    module.config.enemy, module.config.enemyLook, module.active = true, 3, true
    uf.isFriend = false
    for _, region in ipairs({ name, bar.Text, bar.LeftText, bar.RightText }) do
        region.CanBeAccessedInContext = function() return true end
    end
    local textAlpha = name:GetAlpha()
    module.config.enemyFadeHealth, module.config.enemyFadeKeepText = 50, false
    module:Refresh()
    assert(name:GetAlpha() == textAlpha * .5, "name did not follow health foreground opacity")
    module.config.enemyFadeKeepText = true
    module:Refresh()
    assert(name:GetAlpha() == textAlpha, "keep text did not restore the native name opacity")
    module.config.enemyFadeHealth, module.config.enemyFadeKeepText = nil, nil
    module:Refresh()
    assert(name:GetAlpha() == textAlpha, "reset left the native name dimmed")
end

do
    local oldReaction, oldCombat = UnitReaction, UnitAffectingCombat
    local reaction, fighting = 2, false
    UnitReaction = function() return reaction end
    UnitAffectingCombat = function() return fighting end
    local config = module.config
    local baseX = HealthLeft()[4]
    local oldWidth, oldClick = config.enemyHealthWidthDelta, config.enemyAuraClickthrough
    local oldNeutralWidth, oldNeutralClick = config.neutralHealthWidthDelta, config.neutralAuraClickthrough
    config.enemyHealthWidthDelta, config.enemyAuraClickthrough = 16, true
    config.neutralHealthWidthDelta, config.neutralAuraClickthrough = 16, true
    module:Refresh()
    local styledX = HealthLeft()[4]
    assert(styledX ~= baseX and auraButton.mouseClickEnabled == false, "fixture did not skin the enemy plate")
    config.enemySkinEnabled = false
    module:Refresh()
    assert(HealthLeft()[4] == baseX and auraButton.mouseClickEnabled == true and uf:GetAlpha() == 0,
        "disabling enemy skin kept Suite geometry or aura input")
    reaction = 4
    events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
    assert(HealthLeft()[4] == styledX and auraButton.mouseClickEnabled == false and uf:GetAlpha() == 1,
        "a neutral unit did not regain its independent skin")
    fighting = true
    events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
    assert(HealthLeft()[4] == baseX and auraButton.mouseClickEnabled == true,
        "a neutral unit becoming hostile kept the disabled enemy skin")
    config.enemySkinEnabled = true
    module:Refresh()
    assert(HealthLeft()[4] == styledX and auraButton.mouseClickEnabled == false, "re-enabling the enemy skin did not repaint")
    config.enemyHealthWidthDelta, config.enemyAuraClickthrough = oldWidth, oldClick
    config.neutralHealthWidthDelta, config.neutralAuraClickthrough = oldNeutralWidth, oldNeutralClick
    UnitReaction, UnitAffectingCombat = oldReaction, oldCombat
    module:Refresh()
end

-- No UPDATE_MOUSEOVER_UNIT arrives when the same plate gains its bar under a stationary pointer.
do
    local config, oldFocus, restorePointer = module.config, focusUnit, StationaryPointer()
    local oldReaction, oldCombat, oldExists = UnitReaction, UnitAffectingCombat, UnitExists
    local oldJustify = uf.name.GetJustifyH
    uf.name.GetJustifyH = function(self) return self.justify or "CENTER" end
    local saved, fighting = {}, false
    for key, value in pairs({ neutralSkinEnabled = true, enemySkinEnabled = true, neutralPlateNameOnly = true,
        neutralNameOnlyMode = 3, neutralLook = 3, neutralMouseoverTexture = "hover-test", neutralMouseoverTextureEnabled = true }) do
        saved[key], config[key] = { config[key] }, value
    end
    UnitReaction, UnitAffectingCombat = function() return 4 end, function() return fighting end
    UnitExists = function(unit) return unit == "nameplate1" or oldExists(unit) end
    focusUnit = nil
    module:Refresh()
    assert(private.FriendlyNames.IsNameOnly(uf) and not HoverTextureVisible(), "expected a name-only neutral under the pointer")
    fighting, focusUnit = true, "nameplate1"
    events.PLAYER_FOCUS_CHANGED(module, "PLAYER_FOCUS_CHANGED")
    assert(HoverTextureVisible(), "focus revealed the bar without its mouseover texture")
    events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
    assert(not private.FriendlyNames.IsNameOnly(uf) and HoverTextureVisible(), "late flags lost the neutral bar or texture")
    fighting, focusUnit = false, nil
    events.PLAYER_FOCUS_CHANGED(module, "PLAYER_FOCUS_CHANGED")
    assert(not HoverTextureVisible(), "losing focus kept the texture on a name-only plate")
    config.neutralPlateNameOnly, config.neutralSkinEnabled = false, false
    module:Refresh()
    assert(private.IsSkinSuppressed(uf) and not HoverTextureVisible(), "expected the neutral plate to be suppressed")
    fighting = true
    events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
    assert(not private.IsSkinSuppressed(uf), "engaged neutral did not recover its bar")
    assert(HoverTextureVisible(), "a previously suppressed plate lost its mouseover texture")
    for key, original in pairs(saved) do config[key] = original[1] end
    UnitReaction, UnitAffectingCombat, UnitExists = oldReaction, oldCombat, oldExists
    focusUnit = oldFocus
    restorePointer()
    module:Refresh()
    uf.name.GetJustifyH = oldJustify
end

-- A plate whose type is switched off can lose its fight during lockdown (it was shown as an enemy until then). The
-- hide waits for the end of combat, also when that same end reads withheld quest answers again.
do
    local config, oldReaction, oldFighting, oldTable = module.config, UnitReaction, UnitAffectingCombat, canaccesstable
    local fighting, points = true, { { point = "CENTER", relativeTo = uf, relativePoint = "CENTER", offsetX = 0, offsetY = 0 } }
    UnitReaction, UnitAffectingCombat = function() return 4 end, function() return fighting end
    canaccesstable = function() return true end
    plate.CanChangeHitTestPoints = function() return not combat end
    plate.GetHitTestPoints = function() return points end
    plate.ClearAllHitTestPoints = function() points = {} end
    plate.SetHitTestPoints = function(_, native) points = native end
    config.neutralSkinEnabled = false
    for _, quests in ipairs({ false, true }) do
        local where = quests and " with quests to read again" or ""
        fighting = true
        module:Refresh()
        assert(uf:GetAlpha() == 1 and #points == 1, "a fighting neutral lost the enemy display" .. where)
        combat, fighting = true, false
        events.UNIT_FLAGS(module, "UNIT_FLAGS", "nameplate1")
        assert(uf:GetAlpha() == 1 and #points == 1 and module.pendingPlates[uf], "the refused hide named no plate" .. where)
        combat = false
        if quests then private.Roles.pendingQuests.nameplate1 = true end
        events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
        assert(uf:GetAlpha() == 0 and #points == 0 and not next(module.pendingPlates),
            "a switched-off plate type stayed visible after combat" .. where)
        -- Turning the type on again in lockdown holds the release back in the same way.
        combat, config.neutralSkinEnabled = true, true
        module:Refresh()
        combat = false
        if quests then private.Roles.pendingQuests.nameplate1 = true end
        events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
        assert(uf:GetAlpha() == 1 and #points == 1, "a plate type turned on again stayed hidden after combat" .. where)
        config.neutralSkinEnabled = false
    end
    config.neutralSkinEnabled = true
    plate.CanChangeHitTestPoints, plate.GetHitTestPoints, plate.ClearAllHitTestPoints, plate.SetHitTestPoints = nil, nil, nil, nil
    UnitReaction, UnitAffectingCombat, canaccesstable = oldReaction, oldFighting, oldTable
    module:Refresh()
end

-- A plate type with its own size scales text and aura rows from Blizzard's size. With the base size on Keep they
-- follow the size Blizzard ends up with: handed back by the same refresh or after combat, or moved in its options.
do
    local config, writeCVar, restoreCVar, compile, records = module.config, context.CVar, S.RestoreCVar, private.Geometry.AuraStyles, {}
    local old, ratio, compiled = {}, nil, 0
    local function Set(key, value)
        old[key], config[key] = { config[key] }, value
    end
    private.Geometry.AuraStyles = function(view, side)
        local rows = compile(view, side)
        if view == NS.NameplateKinds.Views.enemy then ratio, compiled = rows and rows.debuff.scale or 1, compiled + 1 end
        return rows
    end
    -- SetCVar fires CVAR_UPDATE at once, and Blizzard's driver sets every plate up again.
    local function Native(key, value)
        if liveCVars[key] == value then return end
        liveCVars[key] = value
        if key == "nameplateSize" then
            fontHook(uf)
            events.CVAR_UPDATE(module, "CVAR_UPDATE", key, value)
        end
    end
    context.CVar = function(_, key, value)
        records[key] = records[key] or { before = liveCVars[key] }
        records[key].applied = value
        Native(key, value)
    end
    S.RestoreCVar = function(id, key)
        local record = records[key]
        records[key] = nil
        if not record then return restoreCVar(id, key) end
        if liveCVars[key] == record.applied then Native(key, record.before) end
    end
    local function RunTimers()
        for index = 1, #queuedTimers do queuedTimers[index]() queuedTimers[index] = nil end
    end
    local function Check(size, scale, where)
        assert(name.fontSize == size, where .. " drew the name at " .. tostring(name.fontSize) .. " instead of " .. size)
        assert(math.abs(ratio - scale) < .001, where .. " left the aura rows at " .. ratio)
    end
    liveCVars.nameplateSize, liveCVars.nameplateStyle = "2", "0"
    Set("nativeStyle", 1) Set("nativeSize", 1) Set("enemyPlateSize", 6) Set("enemyTextEnabled", true) Set("enemyNameSize", 12)
    module:Refresh()
    RunTimers()
    Check(19, 1.6, "Huge plates on Blizzard's Medium")
    config.nativeSize = 5
    module:Refresh()
    Check(14, 1.6 / 1.4, "Huge plates on Extra large")
    config.nativeSize = 1
    module:Refresh()
    assert(liveCVars.nameplateSize == "2")
    Check(19, 1.6, "a refresh that handed Blizzard's size back")
    local before = compiled
    RunTimers()
    assert(compiled == before, "a refresh that compiled for the current size compiled again")
    -- The player's own Blizzard options.
    Native("nameplateSize", "4")
    RunTimers()
    Check(14, 1.6 / 1.4, "Blizzard's size option")
    Native("nameplateSize", "2")
    RunTimers()
    Check(19, 1.6, "Blizzard's size option set back")
    -- A choice made in combat hands the size back at its end.
    config.nativeSize = 5
    module:Refresh()
    combat, config.nativeSize = true, 1
    module:Refresh()
    combat = false
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    RunTimers()
    assert(liveCVars.nameplateSize == "2")
    Check(19, 1.6, "Blizzard's size handed back after combat")
    -- Without a size of its own no plate type depends on Blizzard's.
    config.enemyPlateSize = 1
    module:Refresh()
    RunTimers()
    before = compiled
    Native("nameplateSize", "4")
    RunTimers()
    assert(compiled == before, "plates without a size of their own were compiled for Blizzard's")
    context.CVar, S.RestoreCVar, private.Geometry.AuraStyles = writeCVar, restoreCVar, compile
    liveCVars.nameplateSize, liveCVars.nameplateStyle = nil, nil
    for key, value in pairs(old) do config[key] = value[1] end
    module:Refresh()
end

-- The independent health rule also works on native plates, for tanks, solo and while
-- threat is restricted. Simulate the native color sink without interpreting its secret.
do
    local config, old = module.config, {}
    local oldThreat, oldReaction, oldCreate = UnitDetailedThreatSituation, UnitReaction, bar.CreateTexture
    local own, reaction, reads, flash, tint = false, 2, 0
    local function Change(key, v)
        old[key] = { config[key] }
        config[key] = v
    end
    UnitReaction = function() return reaction end
    UnitDetailedThreatSituation = function(who, unit)
        assert(who == "player" and unit == "nameplate1")
        reads = reads + 1
        return own, "secret"
    end
    function bar:CreateTexture(...)
        local region = oldCreate(self, ...)
        function region:SetVertexColorFromBoolean(value, yes, no)
            self.condition, self.yes, self.no = value, yes, no
            if self ~= flash then tint = self end
        end
        function region:CreateAnimationGroup()
            flash = self
            local group = {}
            function group:Play() self.playing = true end
            function group:Stop() self.playing = false end
            function group:IsPlaying() return self.playing end
            function group:SetLooping(loop) self.loop = loop end
            function group:CreateAnimation()
                return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end }
            end
            self.animation = group
            return group
        end
        return region
    end
    local function Fire(event) events[event](module, event, "nameplate1") end
    Change("enemyLook", 2)
    Change("enemyRoleColors", false)
    Change("enemyBaseFillEnabled", true)
    Change("enemyBaseFillColor", "ffff00")
    Change("enemyAggroFillEnabled", true)
    Change("enemyAggroFillColor", "ff0000")
    Change("enemyAggroPulse", true)
    Change("enemyHighlightAggro", false)
    Change("enemyHighlightAggroOverride", true)
    private.Threat.Enable(module)
    combat, uf.protected = true, true
    module:Refresh()
    assert(module.pendingPlates[uf] and not tint, "protected health overlay did not defer")
    combat, uf.protected = false, false
    events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    assert(tint and tint:IsShown() and tint.allPoints == bar.barTexture, "Blizzard health fill missing")
    assert(tint.condition == false and tint.no.r == 1 and tint.no.g == 1 and tint.no.b == 0, "normal color is not yellow")
    assert(not flash or not flash.animation.playing, "pulsing without aggro")
    -- A blocked mask is retried by the shape owner. Replaying only that mask
    -- would leave our layer hidden and the plate without its threat event state.
    local acquire = private.SlantedHealth.AcquireOverlay
    local frameAccess, barAccess = uf.CanBeAccessedInContext, bar.CanBeAccessedInContext
    local function AccessibleForMask() return true end
    uf.CanBeAccessedInContext, bar.CanBeAccessedInContext = AccessibleForMask, AccessibleForMask
    for _, blocked in ipairs({ "aggroFill", "aggroPulse" }) do
        local delayed
        private.SlantedHealth.AcquireOverlay = function(frame, health, key, create)
            if key == blocked then delayed = true return nil end
            return acquire(frame, health, key, create)
        end
        combat = true
        private.Threat.Apply(uf, NS.NameplateKinds.Views.enemy, "nameplate1", bar)
        assert(delayed and module.pendingPlates[uf] and not tint:IsShown(), "missing pending plate on delayed " .. blocked)
        combat, private.SlantedHealth.AcquireOverlay = false, acquire
        events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
        assert(tint:IsShown() and not module.pendingPlates[uf], "delayed overlay did not recover")
    end
    uf.CanBeAccessedInContext, bar.CanBeAccessedInContext = frameAccess, barAccess
    own = true
    Fire("UNIT_THREAT_SITUATION_UPDATE")
    assert(tint.condition and tint.yes.r == 1 and tint.yes.g == 0 and tint.yes.b == 0, "own aggro is not red")
    assert(flash and flash:IsShown() and flash.allPoints == bar.barTexture and flash.animation.playing, "own aggro did not pulse")
    own = "secret"
    Fire("UNIT_THREAT_LIST_UPDATE")
    assert(tint.condition == "secret" and flash.condition == "secret", "secret boolean did not reach both native sinks")
    own = false
    Fire("UNIT_THREAT_LIST_UPDATE")
    assert(not flash.animation.playing and tint.condition == false, "lost aggro kept the flash or color")
    config.enemyBaseFillEnabled, config.enemyAggroFillEnabled = false, false
    own = true
    module:Refresh()
    assert(not tint:IsShown() and flash.animation.playing, "flash required a color override")
    config.enemyBaseFillEnabled, config.enemyAggroPulse = true, false
    local before = reads
    module:Refresh()
    assert(reads == before and not flash.animation.playing and tint:IsShown(), "base color alone polled threat")
    config.enemyAggroFillEnabled, config.enemyAggroPulse = true, true
    module:Refresh()
    reaction = 4
    Fire("UNIT_FLAGS")
    assert(not tint:IsShown(), "an enemy rule leaked to neutral")
    local oldHook, oldGetText = hooksecurefunc, name.GetText
    hooksecurefunc = function(frame, ...)
        if frame ~= "CompactUnitFrame_UpdateName" then return oldHook(frame, ...) end
    end
    function name:GetText() return self.text end
    Change("neutralLook", 3)
    Change("neutralRoleColors", true)
    Change("neutralUnitFrameColors", true)
    Change("neutralAggroFillEnabled", true)
    Change("neutralAggroFillColor", "0088ff")
    module:Refresh()
    assert(tint.no.a == 0, "aggro only replaced the ordinary unit frame palette")
    own = true
    Fire("UNIT_THREAT_LIST_UPDATE")
    assert(tint.condition and tint.yes.b == 1 and tint.yes.r == 0 and not flash.animation.playing, "neutral independent tint")
    reaction = 5
    Fire("UNIT_FLAGS")
    assert(not tint:IsShown(), "a friendly reuse kept the tint")
    reaction = 2
    Fire("UNIT_FLAGS")
    assert(tint:IsShown() and flash.animation.playing, "hostile reuse did not reapply the rule")
    for key, entry in pairs(old) do config[key] = entry[1] end
    UnitReaction, UnitDetailedThreatSituation, bar.CreateTexture = oldReaction, oldThreat, oldCreate
    module:Refresh()
    hooksecurefunc, name.GetText = oldHook, oldGetText
    assert(not tint:IsShown() and not flash.animation.playing and not flash:IsShown(), "disabling left a stale overlay")
end

-- Unit event route (Skin.lua OnUnitChanged). The seven unit events arrive for
-- every token; in the 2026-11 raid trace 2,065 of 2,625 were boss/raid/target
-- tokens without a plate. Such a token costs neither the extension data route
-- nor a frame safety read, a mapped plate keeps both, in the old order.
do
    local Ext, Text, Effects = private.Extensions, private.ExtensionText, private.ExtensionEffects
    local ROUTE = { "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_FACTION", "UNIT_FLAGS",
        "UNIT_CLASSIFICATION_CHANGED", "UNIT_LEVEL", "UNIT_DISPLAYPOWER" }
    assert(events.UNIT_FACTION == module.unitEvents, "the unit route is not the registered unit handler")
    local mapped, inUse, onUnit = module.activeUnits.nameplate1, Ext.inUse, Ext.OnUnit
    local isForbidden, apply, execute, identity = NS.Safety.IsForbidden, Text.Apply, Effects.Execute, Effects.Identity
    local nativeClassification = UnitClassification
    module.activeUnits.nameplate1 = uf
    local calls, safety, extensionWork, reads, forbidden = {}, 0, 0, 0, nil
    Ext.inUse = true
    Ext.OnUnit = function(owner, event, unit)
        calls[#calls + 1] = { owner, event, unit, safety }
        return onUnit(owner, event, unit)
    end
    NS.Safety.IsForbidden = function(region)
        safety = safety + 1
        return region == forbidden or isForbidden(region)
    end
    Text.Apply = function(...) extensionWork = extensionWork + 1; return apply(...) end
    Effects.Execute = function(...) extensionWork = extensionWork + 1; return execute(...) end
    Effects.Identity = function(...) extensionWork = extensionWork + 1; return identity(...) end
    UnitClassification = function(unit) reads = reads + 1; return nativeClassification(unit) end
    local function Fire(event, unit) module.unitEvents(module, event, unit) end

    -- Budget: one event for a token without a plate, counted like the
    -- threat budget above; then 4 unrelated tokens x 7 events reach nothing.
    do
        local UNMAPPED_BUDGET, count = 38, 0
        debug.sethook(function() count = count + 1 end, "", 1)
        Fire("UNIT_THREAT_LIST_UPDATE", "boss1")
        debug.sethook()
        print(("unit event without a plate: %d instructions"):format(count))
        assert(count <= UNMAPPED_BUDGET, "a unit event without a plate cost " .. count .. " instructions (budget " .. UNMAPPED_BUDGET .. ")")
    end
    for _, unit in ipairs({ "boss1", "raid6", "target", "party1" }) do
        for _, event in ipairs(ROUTE) do Fire(event, unit) end
    end
    assert(#calls == 0 and safety == 0 and reads == 0,
        ("unmapped unit tokens cost %d extension calls, %d safety reads, %d fact reads"):format(#calls, safety, reads))
    -- Equivalence: the skipped extension call had no work for those tokens.
    for _, unit in ipairs({ "boss1", "raid6", "target", "party1", "secret", 7 }) do
        for _, event in ipairs(ROUTE) do onUnit(module, event, unit) end
    end
    assert(extensionWork == 0 and safety == 0, "extension data had work for a token without a plate")
    -- Secret, non-string and missing tokens stay inert.
    for _, event in ipairs(ROUTE) do
        Fire(event, "secret")
        Fire(event, 7)
        Fire(event, nil)
    end
    assert(#calls == 0 and safety == 0 and reads == 0, "a secret or invalid unit token reached plate work")

    -- A mapped plate: one extension call per event, before the frame safety read.
    for index, event in ipairs(ROUTE) do
        local before = safety
        Fire(event, "nameplate1")
        local call = calls[index]
        assert(#calls == index and call[1] == module and call[2] == event and call[3] == "nameplate1",
            event .. " did not reach extension data once for a mapped plate")
        assert(call[4] == before and safety > before, event .. " read frame safety before extension data, or not at all")
    end
    reads = 0
    Fire("UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(reads > 0, "a mapped plate lost its fact refresh")

    -- Permission loss: the mapped but forbidden frame still reaches extension
    -- data (which checks it itself) and no plate work.
    calls, reads, forbidden = {}, 0, uf
    for _, event in ipairs(ROUTE) do Fire(event, "nameplate1") end
    assert(#calls == #ROUTE and reads == 0 and extensionWork == 0, "a forbidden plate changed its unit event route")
    forbidden = nil

    -- Mapping lost and regained, extensions idle.
    calls = {}
    module.activeUnits.nameplate1 = nil
    Fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    assert(#calls == 0, "a removed plate kept its unit event route")
    module.activeUnits.nameplate1 = uf
    Fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    assert(#calls == 1, "a re-added plate did not regain its unit event route")
    Ext.inUse, calls, reads = false, {}, 0
    Fire("UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(#calls == 0 and reads > 0, "idle extensions changed the skin's own unit event work")

    Ext.inUse, Ext.OnUnit, NS.Safety.IsForbidden = inUse, onUnit, isForbidden
    Text.Apply, Effects.Execute, Effects.Identity = apply, execute, identity
    UnitClassification = nativeClassification
    module.activeUnits.nameplate1 = mapped
end
-- A removal restores the plate once (Skin RestorePlate): a moved raid marker goes back without a layout pass first.
do
    local reapply, passes, marker = private.Layout.Reapply, 0, uf.RaidTargetFrame
    local savedAnchor, savedOffset = module.config.enemyRaidRelativeAnchor, module.config.enemyHealthOffsetY
    module.config.enemyRaidRelativeAnchor, module.config.enemyHealthOffsetY = 2, 4
    module:Refresh()
    assert(marker.points[1][2] == name, "the relative raid marker fixture did not apply")
    private.Layout.Reapply = function(...) passes = passes + 1 return reapply(...) end
    events.NAME_PLATE_UNIT_REMOVED(module, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
    private.Layout.Reapply = reapply
    assert(passes == 0 and marker.points[1][2] ~= name, "a removed plate ran a layout pass before its restore")
    module.config.enemyRaidRelativeAnchor, module.config.enemyHealthOffsetY = savedAnchor, savedOffset
    module:Refresh()
    events.NAME_PLATE_UNIT_ADDED(module, "NAME_PLATE_UNIT_ADDED", "nameplate1")
end
-- An event keeps one callback (Runtime.lua Context:Event): the group arrow and the battleground icons get the
-- skin's roster and classification events passed on. An own registration would take them from the skin for good.
do
    local markers, skinUnits, skinRoster = private.UnitMarkers, events.UNIT_CLASSIFICATION_CHANGED, events.GROUP_ROSTER_UPDATE
    local config, state, pvp, member = module.config, nil, nil, false
    local saved = { UnitPvpClassification, UnitClass, RAID_CLASS_COLORS, UnitInParty, UnitReaction, UnitCanAttack,
        UnitIsFriend, markers.Paint, uf.ClassificationFrame, config.friendly }
    local paint, wasPlayer, wasGrouped = markers.Paint, uf.isPlayer, grouped
    UnitPvpClassification = function() return pvp end
    UnitClass, RAID_CLASS_COLORS = function() return "Mage", "MAGE" end, { MAGE = { r = 0.2, g = 0.8, b = 1 } }
    markers.Paint = function(target, plan) state = target return paint(target, plan) end
    for _, option in ipairs({ { true, false }, { false, true }, { true, true } }) do
        for _, on in ipairs({ true, true, false }) do
            config.nameplateGroupPointer, config.enemyNameplateObjectives = on and option[1], on and option[2]
            module:Refresh()
            assert(events.UNIT_CLASSIFICATION_CHANGED == skinUnits and events.GROUP_ROSTER_UPDATE == skinRoster,
                "a marker option took the skin's roster or classification event away")
            local units = eventUnits.UNIT_CLASSIFICATION_CHANGED
            local targets = units[#units] == "target"
            assert(targets == (on and option[2]), "classification target filter did not follow battleground objectives")
        end
    end
    local function Fire(event, unit) events[event](module, event, unit) end
    local function Shown(region) return region and region:IsShown() and state.unitMarker.frame:IsShown() or false end
    config.nameplateGroupPointer, config.enemyNameplateObjectives = true, true
    uf.isPlayer, uf.ClassificationFrame, instanceType = true, nil, "pvp"
    module:Refresh()
    Fire("PLAYER_ENTERING_WORLD")
    Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    pvp = 1
    local oldTarget, plateAccess, unitAccess = targetUnit, plate.CanBeAccessedInContext, uf.CanBeAccessedInContext
    targetUnit = "nameplate1"
    plate.CanBeAccessedInContext = function() return true end
    uf.CanBeAccessedInContext = function() return false end
    Fire("UNIT_CLASSIFICATION_CHANGED", "target")
    assert(not Shown(state.unitMarker and state.unitMarker.objective), "a restricted target was used for its flag")
    uf.CanBeAccessedInContext = function() return true end
    Fire("UNIT_CLASSIFICATION_CHANGED", "target")
    assert(Shown(state.unitMarker and state.unitMarker.objective), "the target alias lost the battleground objective")
    targetUnit, plate.CanBeAccessedInContext, uf.CanBeAccessedInContext = oldTarget, plateAccess, unitAccess
    pvp = nil
    Fire("UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(not Shown(state.unitMarker.objective), "the plate token did not clear the target's flag")
    pvp = 1
    Fire("UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(state.unitMarker and state.unitMarker.objectiveAtlas == "nameplates-icon-flag-horde" and Shown(state.unitMarker.objective),
        "a flag picked up in sight got no icon")
    pvp = nil
    Fire("UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(not Shown(state.unitMarker.objective), "a dropped flag kept its icon")

    UnitInParty = function(unit) if unit == "player" then return true end return member end
    UnitReaction, UnitCanAttack, UnitIsFriend = function() return 5 end, function() return false end, function() return true end
    uf.isFriend, config.friendly, instanceType = true, true, "none"
    module:Refresh()
    Fire("PLAYER_ENTERING_WORLD")
    Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    for _, joined in ipairs({ true, false, true }) do
        member = joined
        Fire("GROUP_ROSTER_UPDATE")
        assert(state.kind == "friendlyPlayer" and Shown(state.unitMarker and state.unitMarker.group) == joined,
            "the group arrow did not follow a player who joined or left")
    end
    UnitPvpClassification, UnitClass, RAID_CLASS_COLORS, UnitInParty, UnitReaction, UnitCanAttack, UnitIsFriend,
        markers.Paint, uf.ClassificationFrame, config.friendly = unpack(saved, 1, 10)
    uf.isPlayer, uf.isFriend, grouped = wasPlayer, false, wasGrouped
    config.nameplateGroupPointer, config.enemyNameplateObjectives = nil, nil
    module:Refresh()
end

-- Zero-render Decor thresholdHost + Execute alpha 0 disable & public alpha<=0 gate hide.
do
    local style = NS.NameplateStyle
    local prevCreate = CreateFrame
    CreateFrame = function(kind, name, parent, template)
        local f = prevCreate(kind, name, parent, template)
        if kind == "StatusBar" then
            local fill = f:CreateTexture(nil, "ARTWORK")
            f.SetMinMaxValues = f.SetMinMaxValues or function() end
            f.SetStatusBarTexture = f.SetStatusBarTexture or function() end
            f.GetStatusBarTexture = f.GetStatusBarTexture or function() return fill end
            f.SetValue = f.SetValue or function(self, v) self.value = v end
        end
        if not f.CreateAnimationGroup then
            function f:CreateAnimationGroup()
                local g = { playing = false }
                function g:SetLooping() end
                function g:CreateAnimation()
                    return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end,
                        SetOrder = function() end, SetSmoothing = function() end }
                end
                function g:Play() self.playing = true end
                function g:Stop() self.playing = false end
                return g
            end
        end
        return f
    end
    local hBar = CreateFrame("StatusBar", nil, uf)
    local dState = { parent = uf, health = hBar }
    local onPlan = style.Decor.Plan(support.NameplateConfig(NS, { enemyThresholdEnabled = true, enemyThresholdPercent = 35 }), "enemy")
    local offPlan = style.Decor.Plan(support.NameplateConfig(NS, { enemyThresholdEnabled = false }), "enemy")
    style.Decor.Paint(dState, onPlan, false, false, false)
    assert(dState.thresholdHost and dState.thresholdHost.shown and dState.threshold.shown,
        "enabled threshold must show both host and line")
    style.Decor.Paint(dState, offPlan, false, false, false)
    assert(not dState.thresholdHost.shown and not dState.threshold.shown,
        "disabling threshold must hide thresholdHost along with the line")
    style.Decor.Paint(dState, onPlan, false, false, false)
    style.Decor.Hide(dState)
    assert(not dState.thresholdHost.shown and not dState.threshold.shown,
        "Decor.Hide must hide thresholdHost")

    local X = NS.NameplateExtensions
    local zeroPlan = X.Plan(support.NameplateConfig(NS, { enemyExecutePulseEnabled = true, enemyExecutePulseAlpha = 0 }))
    assert(not zeroPlan.enemy.execute and not zeroPlan.execute,
        "executePulseAlpha == 0 must disable execute completely")
    local activePlan = X.Plan(support.NameplateConfig(NS, { enemyExecutePulseEnabled = true, enemyExecutePulseAlpha = 60 }))
    assert(activePlan.enemy.execute and activePlan.execute)
    local prevHealthPct = UnitHealthPercent
    local returnedAlpha = 0
    UnitHealthPercent = function() return returnedAlpha end
    local execState = { uf = uf, health = hBar, unit = "nameplate1", scope = "enemy", visible = true,
        plan = { enemy = { executeCurve = {}, executeColor = "ff3030" } } }
    private.ExtensionEffects.Execute(execState)
    assert(execState.executeVisual and not execState.executeVisual.gate.shown and execState.executeVisual.playing == false,
        "public execute alpha <= 0 must hide execute gate and stop animation")
    returnedAlpha = 0.6
    private.ExtensionEffects.Execute(execState)
    assert(execState.executeVisual.gate.shown and execState.executeVisual.gate.alpha == 0.6 and execState.executeVisual.playing == true,
        "public execute alpha > 0 must show execute gate and start animation")
    returnedAlpha = "secret"
    private.ExtensionEffects.Execute(execState)
    assert(execState.executeVisual.gate.shown and execState.executeVisual.gate.alpha == "secret" and execState.executeVisual.playing == true,
        "secret execute alpha must keep gate shown with native SetAlpha")
    UnitHealthPercent = prevHealthPct
    CreateFrame = prevCreate

    -- Wave 4 B5: Selection.Apply truly hides deselectedOverlay when dim == OFF (even when border == KEEP)
    -- and truly hides bgTexture when outline hides native background, restoring both cleanly on Restore.
    local sel = private.Selection
    local hSel = CreateFrame("Frame", nil, uf)
    hSel.deselectedOverlay = hSel:CreateTexture(nil, "OVERLAY")
    hSel.deselectedOverlay.shown = true
    hSel.deselectedOverlay:SetAlpha(0.4)
    hSel.deselectedOverlay.CanBeAccessedInContext = function() return true end
    hSel.bgTexture = hSel:CreateTexture(nil, "BACKGROUND")
    hSel.bgTexture.shown = true
    hSel.bgTexture:SetAlpha(0.8)
    hSel.bgTexture.CanBeAccessedInContext = function() return true end
    hSel.selectedBorder = hSel:CreateTexture(nil, "OVERLAY")
    hSel.selectedBorder.shown = false
    hSel.selectedBorder.CanBeAccessedInContext = function() return true end
    hSel.isTarget, hSel.isFocus = false, false

    local prevTex = private.Textures
    private.Textures = { HasHealthBackground = function() return false end }
    local selCfg = support.NameplateConfig(NS, {
        enemy = true,
        selectionBorder = private.Mode.KEEP,
        selectionDim = private.Mode.HIDE,
        enemyOutlineStyle = "none",
        hideHealthBarBorders = true,
    })
    local selMap = {}
    for _, sc in ipairs(NS.NameplateKinds.List) do selMap[sc] = selCfg end
    local prevSkinned = NS.NameplateKinds.Skinned.enemy
    NS.NameplateKinds.Skinned.enemy = true
    sel.Configure(selMap, false)
    sel.Apply(hSel, true, uf, "enemy", nil, 0, nil)
    assert(not hSel.deselectedOverlay.shown and hSel.deselectedOverlay:GetAlpha() == 0,
        "dim == OFF must truly Hide() deselectedOverlay")
    assert(not hSel.bgTexture.shown and hSel.bgTexture:GetAlpha() == 0 and sel.hiddenBackground[hSel.bgTexture],
        "hidden native bgTexture must truly Hide() while keeping hiddenBackground tracking")
    -- Blizzard UpdateSelectionBorder re-shows deselectedOverlay on target loss; post-hook must re-hide it.
    hSel.deselectedOverlay:Show()
    NamePlateHealthBarMixin.UpdateSelectionBorder(hSel)
    assert(not hSel.deselectedOverlay.shown, "OnUpdateSelection must re-hide deselectedOverlay when dim == OFF")
    -- Asset restoration re-shows bgTexture; RepaintBackground must re-hide it.
    hSel.bgTexture:Show()
    hSel.bgTexture:SetAlpha(1)
    sel.RepaintBackground(hSel)
    assert(not hSel.bgTexture.shown and hSel.bgTexture:GetAlpha() == 0,
        "RepaintBackground must re-hide bgTexture")
    -- Restore brings back both shown state and saved alphas.
    sel.Restore(hSel)
    assert(hSel.deselectedOverlay.shown and hSel.deselectedOverlay:GetAlpha() == 0.4,
        "Selection.Restore did not restore deselectedOverlay shown/alpha")
    assert(hSel.bgTexture.shown and hSel.bgTexture:GetAlpha() == 0.8 and not sel.hiddenBackground[hSel.bgTexture],
        "Selection.Restore did not restore bgTexture shown/alpha")
    -- Native alpha 0 with shown == true must stay shown after dim == OFF -> Restore;
    -- secret IsShown() must default to restoring Show().
    local hZero = CreateFrame("Frame", nil, uf)
    hZero.selectedBorder = hZero:CreateTexture(nil, "OVERLAY")
    hZero.selectedBorder.shown = false
    hZero.selectedBorder.CanBeAccessedInContext = function() return true end
    hZero.deselectedOverlay = hZero:CreateTexture(nil, "OVERLAY")
    hZero.deselectedOverlay.shown = true
    hZero.deselectedOverlay:SetAlpha(0)
    hZero.deselectedOverlay.CanBeAccessedInContext = function() return true end
    hZero.bgTexture = hZero:CreateTexture(nil, "BACKGROUND")
    hZero.bgTexture.shown = true
    hZero.bgTexture:SetAlpha(0.8)
    hZero.bgTexture.CanBeAccessedInContext = function() return true end
    hZero.isTarget, hZero.isFocus = false, false
    sel.Apply(hZero, true, uf, "enemy", nil, 0, nil)
    assert(not hZero.deselectedOverlay.shown, "dim == OFF must hide deselectedOverlay even when native alpha is 0")
    sel.Restore(hZero)
    assert(hZero.deselectedOverlay.shown and hZero.deselectedOverlay:GetAlpha() == 0,
        "Restore must re-show natively shown deselectedOverlay even when its native alpha was 0")
    local origIsShown = hZero.deselectedOverlay.IsShown
    local origBgShown = hZero.bgTexture.IsShown
    hZero.deselectedOverlay.IsShown = function() return "secret" end
    hZero.bgTexture.IsShown = function() return "secret" end
    sel.Apply(hZero, true, uf, "enemy", nil, 0, nil)
    assert(not hZero.deselectedOverlay.shown and not hZero.bgTexture.shown,
        "dim == OFF and hidden bg must hide regions on secret IsShown")
    hZero.deselectedOverlay.IsShown = origIsShown
    hZero.bgTexture.IsShown = origBgShown
    sel.Restore(hZero)
    assert(hZero.deselectedOverlay.shown and hZero.bgTexture.shown,
        "Restore must show deselectedOverlay and bgTexture when prior IsShown was secret")
    NS.NameplateKinds.Skinned.enemy = prevSkinned
    private.Textures = prevTex
end
