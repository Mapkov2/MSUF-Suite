-- Health and resource formatting shares one renderer with the preview.
local root = assert(arg[1])
local mode, power, text, combat = "native", false, false, false
local config = { unitHealthHeight = 14, unitPowerHeight = 10, unitHealthWidth = 100, unitPowerWidth = 100,
    unitHealthX = 0, unitPowerX = 0, unitHealthY = 0, unitPowerY = 0,
    unitHealthTexture = "Suite fill", unitHealthBackground = "Suite background",
    unitPowerTexture = "Missing pack", unitHealthTextFormat = "", unitHealthTextSize = 0,
    unitHealthTextFont = "", unitHealthTextX = 0, unitHealthTextY = 0 }
local media = { ["Suite fill"] = "Fill.tga", ["Suite background"] = "Track.tga" }
local resolves, mediaRefreshes = 0, 0
local secrets, frames, reached = {}, {}, {}
local function Secret()
    local value = setmetatable({}, { __lt = function() error("secret comparison") end,
        __tostring = function() error("secret formatting in Lua") end })
    secrets[value] = true
    return value
end
local health, healthMax, resource, resourceMax = Secret(), Secret(), Secret(), Secret()
local secretPercent = Secret()
local unitCalls, percentCalls, fonts = 0, 0, 0
local function UnitValue(value)
    return function(unit)
        assert(unit == "target" or unit == "player" or unit == "focus")
        unitCalls = unitCalls + 1
        return value
    end
end
UnitHealth, UnitHealthMax = UnitValue(health), UnitValue(healthMax)
UnitPower, UnitPowerMax = UnitValue(resource), UnitValue(resourceMax)
CurveConstants = { ScaleTo100 = {} }
UnitHealthPercent = function(unit, predicted, curve)
    assert(unit == "target" or unit == "player")
    assert(predicted == true and curve == CurveConstants.ScaleTo100)
    percentCalls = percentCalls + 1
    if combat then return secretPercent end
    return 76.01
end
canaccesstable = function() return true end

Enum = { TooltipDataType = { Unit = 2 }, TooltipDataLineType = { UnitName = 1 } }
local function Frame(parent)
    local frame = { parent = parent, shown = true, height = 8, width = 244, scripts = {}, events = {}, alpha = 1 }
    function frame:SetStatusBarTexture(texture) self.texture = texture end
    function frame:GetStatusBarTexture()
        return { SetDrawLayer = function(_, layer) self.drawLayer = layer end,
            SetColorTexture = function(_, ...) self.solidFill = {...} end }
    end
    function frame:SetStatusBarColor(...) self.color = { ... } end
    function frame:SetAllPoints() end
    function frame:SetColorTexture(...) self.solid = { ... } end
    function frame:SetTexture(path) self.path = path end
    function frame:SetVertexColor(...) self.tint = { ... } end
    function frame:SetWordWrap() end
    function frame:SetPoint(...)
        self.pointWrites = (self.pointWrites or 0) + 1
        self.points = self.points or {}
        self.points[#self.points + 1] = { ... }
    end
    function frame:ClearAllPoints() self.points = nil end
    function frame:GetWidth() return self.width end
    function frame:SetHeight(height) self.height = height end
    function frame:GetHeight() return self.height end
    function frame:SetShown(shown)
        self.shown, self.visibilityWrites = shown, (self.visibilityWrites or 0) + 1
    end
    function frame:Show() self:SetShown(true); if self.scripts.OnShow then self.scripts.OnShow(self) end end
    function frame:Hide() self:SetShown(false); if self.scripts.OnHide then self.scripts.OnHide(self) end end
    function frame:IsShown() return self.shown end
    function frame:GetAlpha() return self.alpha end
    function frame:SetAlpha(value) self.alpha, self.alphaWrites = value, (self.alphaWrites or 0) + 1 end
    function frame:SetMinMaxValues(lo, hi) self.min, self.max = lo, hi end
    function frame:SetValue(value)
        self.value, self.valueWrites = value, (self.valueWrites or 0) + 1
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
    end
    function frame:GetValue() return self.value end
    function frame:GetMinMaxValues() return self.min, self.max end
    function frame:SetFormattedText(format, value, maximum) self.format, self.raw, self.max = format, value, maximum end
    function frame:SetText(value) self.plain = value end
    function frame:SetFont(path, size, flags) self.font = { path, size, flags }; return true end
    function frame:GetFont() return unpack(self.font or { "native.ttf", 10, "" }) end
    function frame:SetTextColor(...) self.textColor = { ... } end
    function frame:CreateTexture() return Frame(self) end
    function frame:CreateFontString() self.text = Frame(self); return self.text end
    function frame:SetScript(name, script) self.scripts[name] = script end
    function frame:HookScript(name, script) self:SetScript(name, script) end
    function frame:RegisterEvent(event)
        assert(not self.events[event], "duplicate general tooltip event registration")
        self.events[event] = true
    end
    function frame:RegisterUnitEvent(event, unit) self.events[event] = unit end
    function frame:UnregisterEvent(event)
        assert(self.events[event], "tooltip tried to remove an unregistered event")
        self.events[event] = nil
        self.removed = (self.removed or 0) + 1
    end
    function frame:UnregisterAllEvents() error("tooltip swept all client events") end
    frames[#frames + 1] = frame
    return frame
end
CreateFrame = function() return Frame() end
GameTooltip = Frame()
GameTooltip.StatusBar = Frame(GameTooltip)
GameTooltip.StatusBar:SetMinMaxValues(0, 1)
GameTooltip.StatusBar:SetValue(.75)
function GameTooltip:GetPrimaryTooltipData() return self.data end
function GameTooltip:GetUnit() error("native GetUnit wrapper read potentially restricted fields") end
function UnitTokenFromGUID(guid)
    assert(guid == "Creature-public" and not secrets[guid], "resolved a restricted GUID")
    return "target"
end
local observer, deferred, blockFade
local releases = 0
local HostBridge = {
    UnitFrameNativeTooltip = function() end,
    SetUnitFrameTooltipPanelObserver = function(fn) observer = fn end,
    ReleaseLegacyTooltipHealth = function() releases = releases + 1 end,
}
local function Call(target, name)
    if target and target[name] then return target[name](target) end
end
local client = {}
local NS = {
    DB = { enabled = true }, IsCombatLocked = function() return combat end,
    SuiteCore = function()
        return { Client = client, HostBridge = HostBridge, ResolveTexture = function(name, fallback)
            resolves = resolves + 1
            return media[name] or fallback
        end, ResolveFont = function(name)
            fonts = fonts + 1
            if name == "Suite test font" then return "suite.ttf" end
        end }
    end,
    CombatGate = { RunOrDefer = function(_, run)
        if combat then deferred = run else run() end
    end },
    Registry = { NotifyListeners = function(domain)
        assert(domain == "tooltipMedia")
        mediaRefreshes = mediaRefreshes + 1
    end },
    ItemTooltipCard = {
        Setting = function(key)
            if key == "unitHealth" then return mode end
            if key == "unitPower" then return power end
            if key == "unitValueText" then return text end
            return config[key]
        end,
        UnitBarColor = function(key) return key == "unitHealthColor" and .4 or .2, .6, .8, 1 end,
        ReachChanged = function(frame) reached[#reached + 1] = frame end,
    },
    Safety = {
        HookScript = dofile(root .. "/tools/tests/suite_test_support.lua").HookScript,
        Public = function(value) return not secrets[value] end,
        IsForbidden = function() return false end,
        HasMethod = function(frame, key) return frame and type(frame[key]) == "function" end,
        CanCreateRegions = function() return true end,
        CreateChildFrame = function(_, parent) return Frame(parent) end,
        Field = function(target, field) return target[field] end, Call = Call,
        Read = function(target, name)
            local value = Call(target, name)
            if not secrets[value] then return value end
        end,
    },
    Cosmetics = {
        Fade = function(frame)
            if blockFade and combat then return false end
            frame:SetAlpha(0)
            return true
        end,
        Restore = function(frame) frame:SetAlpha(1) end,
    },
}
assert(loadfile(root .. "/MSUF_Suite_Tooltips/UnitTooltipVitals.lua"))("Skin", NS)
local vitals = NS.TooltipVitals
local show, hide = GameTooltip.Show, GameTooltip.Hide
-- ItemTooltipCard owns the shared lifecycle. Retain any separately installed
-- scripts here as well, so the disabled-state budget detects them.
function GameTooltip:Show()
    show(self)
    if vitals.Enabled and vitals.NativeShown then vitals.NativeShown(GameTooltip) end
end
function GameTooltip:Hide()
    hide(self)
    if vitals.Enabled and vitals.NativeHidden then vitals.NativeHidden(GameTooltip) end
end
local unitData = { type = 2, lines = { { type = 1, unitToken = "target" } } }
GameTooltip.data = unitData
assert(not vitals.Refresh() and #frames == 2 and unitCalls == 0, "factory settings allocated hover resources")

mode, combat = "hide", true
assert(vitals.Refresh() and deferred and not HostBridge.TooltipOwnsHealth and releases == 0 and #frames == 2,
    "a deferred bind claimed the native health bar before it could be skinned")
vitals.NativeResized(GameTooltip, 244, -20, 0)
combat = false
deferred()
assert(GameTooltip.StatusBar.alpha == 0 and unitCalls == 0 and HostBridge.TooltipOwnsHealth and releases == 1)
local unitBar, powerBar, event = frames[3], frames[6], frames[9]
assert(not unitBar.shown and not powerBar.shown and not next(event.events), "hiding started a unit watch")
assert(not GameTooltip.StatusBar.scripts.OnValueChanged, "hiding Blizzard health installed a value mirror")
vitals.NativeCleared(GameTooltip)
assert(GameTooltip.StatusBar.alpha == 1)

mode, power, text = "show", true, true
assert(vitals.Refresh() and observer and HostBridge.TooltipOwnsHealth)
assert(unitBar.shown and powerBar.shown and unitBar.height == 14 and powerBar.height == 10)
assert(vitals.Depth(GameTooltip) == 27 and reached[#reached] == GameTooltip,
    "a corner-held card was not told how far the live bars hang below the tooltip")
assert(unitBar.points[1][4] == -18 and powerBar.points[1][4] == -18,
    "the first bars missed card edges published while creation was deferred")
vitals.NativeResized(GameTooltip, 244, 0, 0)
assert(unitBar.value == health and unitBar.max == healthMax and unitBar.text.raw == health)
assert(powerBar.value == resource and powerBar.max == resourceMax and powerBar.text.format == "%d / %d")
assert(event.events.UNIT_HEALTH == "target" and event.events.UNIT_POWER_UPDATE == "target" and not event.scripts.OnUpdate)
combat = true
local reads, lookups = unitCalls, resolves
event.scripts.OnEvent(event, "UNIT_HEALTH")
assert(unitCalls == reads + 2 and powerBar.value == resource and unitBar.value == health)
assert(resolves == lookups, "a health event resolved SharedMedia textures")
assert(percentCalls == 0, "current/max performed a percentage calculation")
local preview = vitals.CreatePreview(Frame())
assert(vitals.PaintPreview(preview, true, false, false, true, true) == 27)
assert(preview.health.height == unitBar.height and preview.power.height == powerBar.height)
assert(preview.health.color[1] == unitBar.color[1] and preview.health.text.format == unitBar.text.format)
assert(preview.health.drawLayer == "ARTWORK" and unitBar.drawLayer == "ARTWORK")
assert(preview.health.texture == "Fill.tga" and unitBar.texture == "Fill.tga")
assert(preview.healthShape.bg.path == "Track.tga" and frames[4].path == "Track.tga")
assert(preview.power.solidFill[1] == 1 and powerBar.solidFill[1] == 1)
assert(preview.healthShape.bg.tint[3] == frames[4].tint[3])
do
    vitals.NativeResized(GameTooltip, 94, 0, 66)
    assert(unitBar.points[1][4] == 2 and unitBar.points[2][4] == 64
        and powerBar.points[1][4] == 2 and powerBar.points[2][4] == 64,
        "full-width bars do not reach the painted card edges")
    vitals.NativeResized(GameTooltip, 94, -56, 10)
    assert(unitBar.points[1][4] == -54 and unitBar.points[2][4] == 8
        and powerBar.points[1][4] == -54 and powerBar.points[2][4] == 8,
        "the bars missed a shift in visible edges at the same width")
    local hpPoints, powerPoints = unitBar.pointWrites, powerBar.pointWrites
    local hpWrites, powerWrites, reads = unitBar.valueWrites, powerBar.valueWrites, unitCalls
    for _ = 1, 100 do vitals.NativeResized(GameTooltip, 94, -56, 10) end
    assert(unitBar.pointWrites == hpPoints and powerBar.pointWrites == powerPoints
        and unitBar.valueWrites == hpWrites and powerBar.valueWrites == powerWrites and unitCalls == reads,
        "unchanged card bounds did bar work")
    vitals.NativeResized(GameTooltip, 244, 0, 0)
    assert(unitBar.points[1][4] == 2 and unitBar.points[2][4] == -2
        and powerBar.points[1][4] == 2 and powerBar.points[2][4] == -2,
        "the bars retained a previous card extension")
end
local draft = { unitHealth = { x = 11, y = -2, width = 50, height = 20 } }
vitals.PaintPreview(preview, true, false, false, true, true, draft)
assert(preview.health.points[1][4] == 73 and preview.health.points[1][5] == -3 and preview.health.height == 20)
assert(unitBar.points[1][4] == 2 and unitBar.height == 14, "moving the preview changed live geometry")
config.unitHealthX, config.unitHealthY, config.unitHealthWidth, config.unitHealthHeight = 11, -2, 50, 20
vitals.Refresh()
assert(unitBar.points[1][4] == 73 and unitBar.points[1][5] == -3 and unitBar.height == 20)
GameTooltip.width = 204
vitals.NativeResized(GameTooltip, 204)
assert(unitBar.points[1][4] == 63, "relative width did not update with the tooltip width")
vitals.NativeResized(GameTooltip, 94, -56, 10)
assert(unitBar.points[1][4] == -4 and unitBar.points[2][4] == -20 and unitBar.points[1][5] == -3,
    "half-width HP did not keep its offset and width relative to the painted card")
vitals.NativeResized(GameTooltip, 0)
assert(unitBar.points[1][4] == -4 and unitBar.points[2][4] == -20, "a transient zero width moved the bars")
vitals.NativeResized(GameTooltip, 204, 0, 0)
combat = false
config.unitBarsFit = true
vitals.Refresh()
assert(unitBar.points[1][4] == 0 and unitBar.points[2][4] == 0 and unitBar.points[1][5] == -3
    and powerBar.points[1][4] == 0 and powerBar.points[2][4] == 0,
    "fitted bars did not span the tooltip edge to edge")
local fittedWrites = unitBar.pointWrites
vitals.NativeResized(GameTooltip, 260)
assert(unitBar.pointWrites == fittedWrites, "a fitted bar did Lua work when only the tooltip width changed")
vitals.NativeResized(GameTooltip, 94, -56, 10)
assert(unitBar.points[1][4] == -56 and unitBar.points[2][4] == 10, "fitted bars ignored the widened card edges")
vitals.NativeResized(GameTooltip, 204, 0, 0)
config.unitBarsFit = nil
vitals.Refresh()
assert(unitBar.points[1][4] == 63, "turning off the fit did not restore the bar geometry")
vitals.MediaRegistered("Unrelated")
assert(mediaRefreshes == 0)
media["Missing pack"] = "Late.tga"
vitals.MediaRegistered("Missing pack")
assert(mediaRefreshes == 1 and powerBar.texture == "Late.tga")
vitals.PaintPreview(preview, true, false, false, true, true)
assert(preview.power.texture == "Late.tga")

config.unitHealthTextFormat, config.unitHealthTextFont, config.unitHealthTextSize = "percent", "Suite test font", 18
config.unitHealthTextX, config.unitHealthTextY = 11, -4
combat = false
vitals.Refresh()
local label = unitBar.text
assert(label.format == "%.0f%%" and label.raw == 76.01)
assert(label.font[1] == "suite.ttf" and label.font[2] == 18 and label.textColor[2] == .6)
assert(label.points[1][4] == 13 and label.points[1][5] == -4)
vitals.PaintPreview(preview, true, false, false, true, true, { unitHealthText = { x = 30, y = 5 } })
assert(preview.healthText.font[1] == label.font[1] and preview.healthText.font[2] == label.font[2])
assert(preview.healthText.format == label.format and preview.healthText.points[1][4] == 32)
assert(label.points[1][4] == 13, "preview changed the live text offset")
local fontReads, percentReads, rawReads = fonts, percentCalls, unitCalls
combat = true
assert(event.events.PLAYER_REGEN_DISABLED and event.events.PLAYER_REGEN_ENABLED)
event.scripts.OnEvent(event, "PLAYER_REGEN_DISABLED")
assert(label.raw == secretPercent and label.format == "%.0f%%" and fonts == fontReads and percentCalls == percentReads + 1)
assert(unitBar.value == secretPercent and unitBar.max == 100 and unitCalls == rawReads,
    "percentage mode did not reuse the same value for fill and label")
assert(label.font[2] == 18 and label.points[1][4] == 13, "the HP style changed during combat")
combat = false
event.scripts.OnEvent(event, "PLAYER_REGEN_ENABLED")
assert(label:IsShown() and label.raw == 76.01 and unitBar.value == 76.01 and fonts == fontReads
    and label.font[2] == 18 and label.points[1][4] == 13,
    "leaving combat changed the styling of an open tooltip")

GameTooltip:Hide()
combat = true
vitals.Native(GameTooltip, unitData)
assert(not unitBar.shown and not next(event.events), "the hidden tooltip started watching a unit")
assert(vitals.Depth(GameTooltip) == 0, "hidden bars kept lifting a corner-held card")
GameTooltip:Show()
assert(label:IsShown() and label.raw == secretPercent and unitBar.value == secretPercent
    and label.font[2] == 18 and label.points[1][4] == 13 and event.events.UNIT_HEALTH == "target",
    "opening the native tooltip during combat changed the style or format")
vitals.PaintPreview(preview, true, false, false, true, true, nil, true)
assert(preview.health:IsShown() and preview.healthText:IsShown() and preview.healthText.raw == 76.01
    and not preview.power:IsShown(), "restricted preview did not show the public native health percentage")
assert(preview.health.texture == "Fill.tga" and preview.healthShape.bg.path == "Track.tga"
    and preview.health.height == 20, "the restricted preview lost the selected material or geometry")
config.unitHealthTextFormat = "value"
vitals.Refresh()
assert(label.raw == health and label.max == healthMax and label.format == "%d / %d")
mode, power = "hide", false
vitals.Refresh()
assert(GameTooltip.StatusBar.alpha == 0 and not next(event.events) and not unitBar.shown and not powerBar.shown,
    "the old custom bars remained visible after switching to hide")
mode, power, blockFade = "show", true, true
GameTooltip:Hide()
vitals.Refresh()
GameTooltip:Show()
assert(GameTooltip.StatusBar.alpha == 1 and not unitBar.shown and event.events.PLAYER_REGEN_ENABLED,
    "the native health bar should remain when its fade is blocked in combat")
combat = false
event.scripts.OnEvent(event, "PLAYER_REGEN_ENABLED")
assert(GameTooltip.StatusBar.alpha == 0 and unitBar.shown and label.raw == health and label.max == healthMax,
    "the open tooltip did not recover its style after combat without a health update")
blockFade = false
local calls = percentCalls
config.unitHealthTextFormat = "off"
vitals.Refresh()
assert(not label:IsShown() and percentCalls == calls and powerBar.text:IsShown(), "hiding HP text affected the power text")

GameTooltip:Hide()
assert(GameTooltip.StatusBar.alpha == 1 and not next(event.events) and not unitBar.shown and not powerBar.shown)
GameTooltip.data = { type = 2, guid = Secret(), lines = { { type = 1, unitToken = Secret() } } }
local native = GameTooltip.StatusBar
local before, mediaBefore = unitCalls, resolves
local maskedHealth = Secret()
native:SetValue(maskedHealth)
combat = true
vitals.Native(GameTooltip, GameTooltip.data)
GameTooltip:Show()
assert(unitCalls == before and native.alpha == 0 and unitBar.shown and unitBar.value == maskedHealth
    and unitBar.min == 0 and unitBar.max == 1 and unitBar.texture == "Fill.tga" and frames[4].path == "Track.tga"
    and unitBar.height == 20 and not label:IsShown() and not powerBar.shown and not next(event.events),
    "restricted identity lost the SharedMedia bar or tried to resolve an unknown unit")
assert(vitals.Depth(GameTooltip) == 23 and reached[#reached] == GameTooltip,
    "a mirrored health bar did not publish its depth to a corner-held tooltip")
local newerHealth = Secret()
native:SetValue(newerHealth)
assert(unitBar.value == newerHealth and resolves == mediaBefore and unitCalls == before,
    "native health updates performed extra queries or missed the custom bar")
config.unitHealthTextFormat = "percent"
vitals.Refresh()
assert(not label:IsShown(), "the mirror showed a percentage from a secret fraction")
native:SetValue(.61)
assert(label:IsShown() and label.format == "%.0f%%" and math.abs(label.raw - 61) < .01
    and unitBar.value == .61 and unitCalls == before and not powerBar.shown,
    "the native public fraction did not reach the percentage text")
native:SetValue(newerHealth)
assert(not label:IsShown() and unitBar.value == newerHealth, "the mirror retained stale text when the fraction became secret")
local alphaWrites = native.alphaWrites
media["Suite fill"] = "Enemy texture.tga"
vitals.Refresh()
assert(native.alphaWrites == alphaWrites and unitBar.texture == "Enemy texture.tga" and unitBar.value == newerHealth,
    "refreshing SharedMedia interrupted the visible enemy bar")
local valueWrites = unitBar.valueWrites
assert(vitals.NativeCleared(GameTooltip))
vitals.Native(GameTooltip, GameTooltip.data)
assert(native.alphaWrites == alphaWrites and unitBar.shown and unitBar.valueWrites == valueWrites,
    "a tooltip rebuild reset a stable mirror or rewrote its current value")
assert(vitals.NativeCleared(GameTooltip))
native:SetValue(.31)
assert(unitBar.valueWrites == valueWrites, "unconfirmed tooltip data changed the old bar")
vitals.Native(GameTooltip, GameTooltip.data)
assert(unitBar.value == .31 and unitBar.valueWrites == valueWrites + 1 and native.alphaWrites == alphaWrites,
    "the mirror did not catch up once a new unit tooltip was confirmed")
assert(vitals.NativeCleared(GameTooltip))
vitals.FinishNativeClear(GameTooltip)
assert(not unitBar.shown and native.alpha == 1 and vitals.Depth(GameTooltip) == 0,
    "a tooltip cleared without a replacement retained the mirror or its depth")
GameTooltip:Hide()
local writes = unitBar.valueWrites
native:SetValue(.5)
assert(unitBar.valueWrites == writes and native.alpha == 1 and not unitBar.shown,
    "a hidden tooltip kept mirroring the native bar")
GameTooltip.data = Secret()
native:Hide()
vitals.Native(GameTooltip, GameTooltip.data)
GameTooltip:Show()
assert(not unitBar.shown and vitals.Depth(GameTooltip) == 0, "the mirror was shown before the native health source")
native:Show()
assert(unitBar.shown and unitBar.value == .5 and native.alpha == 0 and vitals.Depth(GameTooltip) == 23,
    "the native bar showing after opaque unit data did not start the mirror or publish its depth")
native:Hide()
assert(not unitBar.shown and native.alpha == 1 and vitals.Depth(GameTooltip) == 0,
    "the mirror outlived its native source or retained its depth")
GameTooltip:Hide()
combat = false
native:Show()
GameTooltip.data = { type = 2, guid = "Creature-public", lines = { { type = 1, unitToken = Secret() } } }
vitals.Native(GameTooltip, GameTooltip.data)
GameTooltip:Show()
assert(unitBar.shown and label:IsShown() and powerBar.shown and event.events.UNIT_HEALTH == "target",
    "a readable native GUID failed to recover full unit vitals")
GameTooltip:Hide()
config.unitHealthTextFormat = "value"
vitals.Refresh()
GameTooltip.data = { type = 2, lines = { { type = 1, unitToken = "focus" } } }
vitals.Native(GameTooltip, GameTooltip.data)
GameTooltip:Show()
assert(unitBar.shown and unitBar.value == health and powerBar.shown and powerBar.value == resource
    and event.events.UNIT_HEALTH == "focus", "a public focus no longer used the configured unit bars")
GameTooltip:Hide()

local panel = Frame()
observer(panel, "player")
local panelHealth, panelEvents = frames[#frames - 6], frames[#frames]
assert(panelHealth.shown and panelHealth.value == health and panelEvents.events.UNIT_HEALTH == "player")
config.unitBarsFit = true
vitals.Refresh()
local panelPower = frames[#frames - 3]
assert(panelHealth.points[1][2] == panel and panelHealth.points[1][4] == 0 and panelHealth.points[2][4] == 0
    and panelPower.points[1][2] == panel and panelPower.points[1][4] == 0 and panelPower.points[2][4] == 0,
    "the MSUF panel bars did not fit the panel edges")
local writes = panelHealth.pointWrites + panelPower.pointWrites
panel.width = 318
panel.scripts.OnSizeChanged(panel, panel.width)
assert(panelHealth.pointWrites + panelPower.pointWrites == writes, "changing panel width repainted fitted bars")
config.unitBarsFit = nil
vitals.Refresh()
local removed = panelEvents.removed or 0
observer(panel, "focus")
assert(panelEvents.events.UNIT_HEALTH == "focus" and panelEvents.events.UNIT_MAXPOWER == "focus"
    and (panelEvents.removed or 0) == removed, "retargeting removed live event families")
power = false
vitals.Refresh()
assert(panelEvents.events.UNIT_HEALTH == "focus" and panelEvents.events.PLAYER_REGEN_ENABLED
    and not panelEvents.events.UNIT_POWER_UPDATE and panelEvents.removed == removed + 3)
mode, power = "native", false
assert(not vitals.Refresh() and not observer and not next(panelEvents.events) and not panelHealth.shown)
assert(vitals.PaintPreview(preview, true, true, false, true, true) == 0 and not preview.health.shown)
assert(vitals.PaintPreview(preview, true, false, false, true, true) > 0 and preview.health.height == 8)

local healthWrites, powerWrites = unitBar.visibilityWrites, powerBar.visibilityWrites
local hiddenReads, lastPercentCalls, hiddenAlphaWrites = unitCalls, percentCalls, native.alphaWrites
for _ = 1, 10 do
    GameTooltip:Show()
    native:SetValue(.41)
    GameTooltip:Hide()
    event.scripts.OnEvent(event, "UNIT_HEALTH")
    event.scripts.OnEvent(event, "UNIT_POWER_UPDATE")
end
assert(unitBar.visibilityWrites == healthWrites and powerBar.visibilityWrites == powerWrites,
    "disabled vitals issued visibility writes on the shared tooltip lifecycle")
assert(unitCalls == hiddenReads and percentCalls == lastPercentCalls and native.alphaWrites == hiddenAlphaWrites
    and not next(event.events) and not GameTooltip.scripts.OnSizeChanged,
    "disabled vitals retained unit queries, event work, or a dedicated tooltip layout hook")

local function CheckSingleBar(healthMode, powerOn, disabledBar)
    mode, power = healthMode, powerOn
    GameTooltip.data = unitData
    assert(vitals.Refresh())
    GameTooltip:Show()
    local visibility, values = disabledBar.visibilityWrites, disabledBar.valueWrites
    local reads = unitCalls
    for _ = 1, 10 do
        vitals.NativeCleared(GameTooltip)
        vitals.Native(GameTooltip, unitData)
    end
    assert(disabledBar.visibilityWrites == visibility and disabledBar.valueWrites == values,
        "the disabled bar did work while its sibling was active")
    assert(unitCalls == reads + 20, "the disabled bar queried unit values while its sibling was active")
    GameTooltip:Hide()
end
GameTooltip.width = 284
CheckSingleBar("show", false, powerBar)
assert(unitBar.points[1][4] == 83, "enabling health used the old tooltip width")
CheckSingleBar("native", true, unitBar)
vitals.NativeResized(GameTooltip, 94, -56, 10)
vitals.Native(GameTooltip, unitData)
GameTooltip:Show()
assert(powerBar.shown and powerBar.points[1][4] == 2 and powerBar.points[2][4] == -2,
    "power separated from the unmodified Blizzard health bar")
config.unitBarsFit = true
vitals.Refresh()
assert(powerBar.points[1][4] == -56 and powerBar.points[2][4] == 10,
    "fitted Suite power ignored the tooltip width with Blizzard health")
config.unitBarsFit = nil
mode = "show"
vitals.Refresh()
assert(powerBar.shown and powerBar.points[1][4] == -54 and powerBar.points[2][4] == 8,
    "switching to Suite health did not move power to the card edges")
GameTooltip:Hide()
-- A restricted native StatusBar getter produces values without Quantity tags.
mode, power = "show", false
client.requiresQuantityTag = true
vitals.Refresh()
vitals.Native(GameTooltip, { type = 2, guid = Secret() })
native:SetValue(.45)
GameTooltip:Show()
assert(unitBar.shown and native.alpha == 0 and vitals.Depth(GameTooltip) == 23,
    "a public value should still use the Suite appearance and publish mirror depth")
local writes = unitBar.valueWrites
native:SetValue(Secret())
assert(unitBar.valueWrites == writes and not unitBar.shown and native.alpha == 1 and vitals.Depth(GameTooltip) == 0,
    "a secret transition must hand the native health bar back to Blizzard and clear mirror depth")
GameTooltip:Hide()
vitals.Native(GameTooltip, { type = 2, guid = Secret() })
GameTooltip:Show()
assert(not unitBar.shown and native.alpha == 1,
    "a tooltip with no readable unit or bar value must keep the native bar")
GameTooltip:Hide()
-- SetUnit's replayable request carries the unit token independently of the payload.
-- During the post-call neither the GUID nor the first line exposes that token.
do
    mode, power = "show", true
    vitals.Refresh()
    local data = { type = 2, guid = Secret(), lines = { { type = 1, unitToken = Secret() } } }
    local primary = { getterName = "GetUnit", getterArgs = { "target" }, tooltipData = data }
    function GameTooltip:GetPrimaryTooltipInfo() return primary end
    native:SetValue(Secret())
    local reads = unitCalls
    vitals.Native(GameTooltip, data)
    GameTooltip:Show()
    assert(unitCalls > reads and unitBar.shown and native.alpha == 0,
        "SetUnit's public token must draw the real health bar with protected tooltip data")
    GameTooltip:Hide()
    local other = { type = 2, guid = Secret() }
    vitals.Native(GameTooltip, other)
    GameTooltip:Show()
    assert(not unitBar.shown and native.alpha == 1, "an older primary request cannot identify new unit data")
    GameTooltip.GetPrimaryTooltipInfo = nil
    GameTooltip:Hide()
end
client.requiresQuantityTag = nil

do
    local owned = Frame()
    owned.StatusBar = Frame(owned)
    owned.GetPrimaryTooltipData = GameTooltip.GetPrimaryTooltipData
    HostBridge.UnitFrameNativeTooltip = function() return owned end
    GameTooltip.data = unitData
    vitals.Refresh()
    vitals.Native(GameTooltip, unitData)
    GameTooltip:Show()
    local ownedData = { type = 2, lines = { { type = 1, unitToken = "focus" } } }
    owned.data = ownedData
    vitals.Native(owned, ownedData)
    local privateHealth, privatePower, privateEvents = frames[#frames - 6], frames[#frames - 3], frames[#frames]
    assert(privateHealth.parent == owned and privatePower.parent == owned, "the Core native tooltip never got Suite bars")
    assert(privateHealth.shown and privateHealth.value == health and owned.StatusBar.alpha == 0
        and privatePower.shown and privatePower.value == resource and privateEvents.events.UNIT_HEALTH == "focus",
        "the Core native tooltip missed its own health, power, or unit watch")
    config.unitBarsFit = true
    vitals.Refresh()
    local backing = Frame(owned)
    backing.width = 160
    vitals.NativeResized(owned, 94, -56, 10, backing)
    assert(privateHealth.points[1][2] == backing and privateHealth.points[2][2] == backing
        and privatePower.points[1][2] == backing and privatePower.points[2][2] == backing
        and privateHealth.points[1][4] == 0 and privateHealth.points[2][4] == 0
        and privatePower.points[1][4] == 0 and privatePower.points[2][4] == 0,
        "both fitted bars must follow the actual visible Core card")
    local writes = privateHealth.pointWrites + privatePower.pointWrites
    backing.width = 185
    vitals.NativeResized(owned, 119)
    assert(privateHealth.pointWrites + privatePower.pointWrites == writes and unitBar.points[1][2] == GameTooltip,
        "a width-only relayout reanchored fitted bars or touched the shared tooltip")
    vitals.NativeResized(owned, 160, 0, 0, nil)
    assert(privateHealth.points[1][2] == owned and privatePower.points[1][2] == owned,
        "removing the Core card backing did not restore the native tooltip anchors")
    config.unitBarsFit = nil
    vitals.NativeHidden(owned)
    assert(not privateHealth.shown and owned.StatusBar.alpha == 1 and not next(privateEvents.events)
        and unitBar.shown and GameTooltip.StatusBar.alpha == 0 and event.events.UNIT_HEALTH == "target",
        "clearing the Core native tooltip affected the shared tooltip")
    GameTooltip:Hide()
end

-- The options can load the renderer before the controller enables it.
local cold = setmetatable({}, { __index = NS })
assert(loadfile(root .. "/MSUF_Suite_Tooltips/UnitTooltipVitals.lua"))("Tooltips", cold)
local coldVitals = cold.TooltipVitals
mode, power, text = "show", true, true
local coldPreview = coldVitals.CreatePreview(Frame())
local reads = unitCalls
assert(coldVitals.PaintPreview(coldPreview, true, false, false, true, true) > 0
    and coldPreview.health:IsShown() and coldPreview.power:IsShown(), "opening the cold preview lost its stored bars")
assert(coldVitals.Enabled == nil and unitCalls == reads, "opening the preview started the live tooltip runtime")
print("unit tooltip vitals contract: native lifecycle, disabled bars, protected values, preview, and MSUF provider")
