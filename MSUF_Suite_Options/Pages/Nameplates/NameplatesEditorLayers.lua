local _, P = ...
local M = P.M
local Style, Auras = P.Suite.NameplateStyle, P.Suite.NameplateAuraDisplay
local ID, PAGE = "nameplates", "suite_nameplates"
local Markers = P.NameplatesEditorMarkers
local NativeBit = Style.NativeBit
local function State() return P.NameplatesPreviewState end
-- A setting of the plate type the editor edits, by legacy name: its value, and the key that holds it.
local function Value(ui, name) return State().Setting(State().Scope(ui), name) end
local function Key(ui, name) return State().SettingKey(State().Scope(ui), name) end

-- The nameplate preview's layers: which layer a sample shows, the live
-- settings behind it and the click and right-click actions on a layer
-- (NameplatesElementPanel.lua shows them as the element list).
-- NameplatesEditor.lua installs On, Available and Active as the editor's
-- LayerOn, LayerAvailable and LayerActive methods. Register and OpenSetting
-- link every preview control to search and to its setting.
local Layers = {}
P.NameplatesEditorLayers = Layers
local DECOR_LAYERS = {
    outerFrame = "OuterFrame", shadow = "ShadowEnabled", glow = "GlowEnabled",
    mouseoverTexture = "mouseoverTextureEnabled", mouseoverGlow = "mouseoverGlow",
    mouseoverMarker = "mouseoverMarkerEnabled", mouseoverExtras = "mouseoverHighlight",
    focusMarker = "enemyFocusMarker", threshold = "enemyThresholdEnabled",
    targetScale = "targetScaleEnabled",
}
function Layers.DecorSetting(ui, key)
    if key == "mouseoverPattern" then return State().Scope(ui) .. "HoverPatternEnabled" end
    local name = DECOR_LAYERS[key]
    if name and name:match("^[A-Z]") then name = ui.sampleKind .. name end
    return name and Key(ui, name)
end
local DecorSetting = Layers.DecorSetting

local HIGHLIGHT_SAMPLES = {
    targetBorder = "target", focusBorder = "focus", aggroBorder = "aggro", mouseoverBorder = "mouseover",
}
local HIGHLIGHT_SETTINGS = {
    target = "highlightTarget", focus = "highlightFocus", aggro = "highlightAggro", mouseover = "highlightMouseover",
}

local LAYERS, LAYER_COLORS
local function PrepareLayers()
    if LAYERS then return LAYERS end
    LAYER_COLORS = {
        health = { 0.25, 0.90, 0.42 },
        backdrop = { 0.80, 0.55, 0.25 }, border = { 0.85, 0.70, 0.25 }, roleFill = { 0.30, 0.78, 0.55 },
        highlightBorders = { 0.85, 0.70, 0.25 },
        targetBorder = { 1, 1, 1 }, focusBorder = { 1, 0.4, 1 },
        aggroBorder = { 1, 0.32, 0.32 }, mouseoverBorder = { 1, 1, 1 },
        name = { 0.30, 0.66, 1.00 }, level = { 0.30, 0.66, 1.00 }, healthText = { 0.25, 0.90, 0.42 },
        cast = { 0.20, 0.90, 0.85 }, castText = { 0.20, 0.90, 0.85 }, castTime = { 0.20, 0.90, 0.85 },
        auras = { 0.90, 0.20, 0.22 }, buffs = { 0.20, 0.90, 0.35 }, controlAura = { 0.90, 0.42, 1.00 },
        status = { 0.95, 0.72, 0.18 }, classification = { 0.95, 0.72, 0.18 }, raidIcon = { 0.95, 0.72, 0.18 }, power = { 0.95, 0.72, 0.18 },
        enemyPower = { 0.25, 0.64, 1.00 },
        castIcon = { 0.20, 0.90, 0.85 }, castShield = { 0.20, 0.90, 0.85 }, castTarget = { 0.20, 0.90, 0.85 },
        target = { 0.95, 0.72, 0.18 }, eliteMarker = { 0.95, 0.72, 0.18 }, questMarker = { 0.95, 0.72, 0.18 },
        threatFlash = { 0.90, 0.20, 0.22 }, threatHighlight = { 0.90, 0.20, 0.22 }, softTarget = { 0.25, 0.72, 1.00 },
    }
    for key in pairs(DECOR_LAYERS) do LAYER_COLORS[key] = LAYER_COLORS.border end
    LAYERS = {
        { "health", "Blizzard health", "enemy" },
        { "name", "Name", "elements" }, { "healthText", "Health text", "elements" },
        { "enemyPower", "Enemy power bar", "enemyPower" }, { "cast", "Castbar", "castbar" },
        { "auras", "Debuffs", "auras" }, { "buffs", "Buffs", "auras" }, { "controlAura", "Control effects", "auras" },
        { "status", "Status icons", "markers" },
        { "backdrop", "Skin backdrop", "enemy" }, { "border", "Skin border", "enemy" },
        { "highlightBorders", "Highlight borders", "signals" },
        { "aggroBorder", "Aggro border", "signals" }, { "targetBorder", "Target border", "signals" },
        { "focusBorder", "Focus border", "signals" }, { "mouseoverBorder", "Mouseover border", "signals" },
        { "roleFill", "Role fill", "roleColors" },
        { "outerFrame", "Outer frame", "enemy" }, { "shadow", "Shadow", "enemy" },
        { "glow", "Glow", "enemy" },
        { "threshold", "Threshold", "enemy" }, { "focusMarker", "Focus marker", "enemy" },
        { "targetScale", "Target size", "native" },
        { "level", "Level", "elements" },
        { "castText", "Spell name", "castbar" }, { "castTime", "Cast time", "castbar" },
        { "classification", "Elite / rare", "elements" }, { "raidIcon", "Raid mark", "elements" },
        { "castIcon", "Spell icon", "castbar" }, { "castShield", "Blizzard shield", "castbar" },
        { "castTarget", "Cast target", "castbar" }, { "target", "Target arrows", "enemy" },
        { "eliteMarker", "MSUF elite", "enemy" }, { "questMarker", "MSUF quest", "enemy" },
        { "threatFlash", "Aggro flash", "signals" },
        { "threatHighlight", "Aggro highlight", "signals" },
        { "softTarget", "Soft target", "signals" },
    }
    return LAYERS
end
-- The setting each layer opens, by legacy name (Key gives the plate type's own).
local LAYER_SETTING = {
    health = "enemyHealthWidthDelta", backdrop = "enemyBackdropEnabled", border = "enemyOutlineMode",
    highlightBorders = "highlightTarget",
    roleFill = "enemyRoleColors", target = "enemyTargetMarker",
    name = "enemyNameSize", level = "enemyLevelEnabled",
    healthText = "enemyTextMode",
    cast = "enemyCastEnabled", castText = "enemyCastSpellName", castTime = "enemyCastTimeEnabled",
    classification = "enemyRarityIcon", raidIcon = "enemyRaidIcon",
    castIcon = "enemyCastSpellIcon",
    castTarget = "enemyCastSpellTarget", enemyPower = "enemyPowerEnabled",
}
local FRIENDLY_CAST_SETTINGS = { cast = "friendlyCastHeight", castText = "friendlyCastTextEnabled",
    castTime = "friendlyCastTimeEnabled", castIcon = "friendlyCastIconSize" }
local function NativeToggle(ui, key, cvar)
    local mode = Value(ui, "look") ~= 2 and P.Get(ID, key) or 1
    if mode ~= 1 then return mode == 2 end
    return Style.NativeToggle(cvar, false)
end

local function ThreatOn(ui, key)
    if Value(ui, "look") ~= 2 and P.Get(ID, "threatSignalMode") == 2 then
        return P.Get(ID, key)
    end
    return NativeBit("nameplateThreatDisplay", key == "threatHighlight" and 1 or 2, false)
end

local function SoftOn(ui)
    local name = ui.sampleKind == "enemy" and (ui.softInteract and "Interact" or "Enemy") or "Friend"
    return NativeToggle(ui, "softTargetIconGate", "SoftTargetNameplateSize")
        and NativeToggle(ui, "softTarget" .. name, "SoftTargetIcon" .. name)
end

local function AuraGroup(ui, side)
    if (side or ui.sampleKind) == "enemy" then return ui.enemyPlayer and "enemyPlayer" or "enemyNpc" end
    if ui.friendlyElite then return "friendlyNpc" end
    return "friendlyPlayer"
end

local AURA_KIND = { auras = "Debuffs", buffs = "Buffs", controlAura = "Control" }
local CAST_KEYS = { cast = true, castText = true, castTime = true, castIcon = true, castShield = true, castTarget = true }
Layers.AuraElement = { Auras = "auras", Buffs = "buffs", ControlAura = "controlAura" }
local function AuraSetting(ui, key)
    return Auras.NativeSetting(AuraGroup(ui), AURA_KIND[key])
end

local function AuraOn(ui, key)
    return Auras.NativeShown(State().View(State().Scope(ui)), AuraGroup(ui), AURA_KIND[key])
end

local function Register(widget, key, label)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(widget, P.Meta(PAGE, ID, "preview." .. key, "action", "suite_nameplates_preview"), label, "button")
    end
end
local function OpenSetting(key)
    return P.OpenNameplateSetting(key)
end
Layers.AURA_KIND, Layers.AuraGroup, Layers.AuraSetting = AURA_KIND, AuraGroup, AuraSetting
Layers.Register, Layers.OpenSetting = Register, OpenSetting

local STATUS_LAYERS = {
    focusMarker = true, level = true, classification = true, raidIcon = true,
    target = true, eliteMarker = true, questMarker = true,
    softTarget = true, threatFlash = true, threatHighlight = true, threshold = true,
}
-- Element rows beyond the fixed layers (NameplatesElements.lua: status texts
-- and icons, custom aura groups) show inside a parent layer. nameOnly: still
-- shown on name-only plates (the NPC title).
local CHILD = {}
function Layers.AddChild(key, parent, label, nameOnly)
    CHILD[key] = { parent = parent, label = label, nameOnly = nameOnly }
end
function Layers.On(ui, key)
    local child = CHILD[key]
    return ui.layers[key] ~= false and (not STATUS_LAYERS[key] or ui.layers.status ~= false)
        and (not child or ui.layers[child.parent] ~= false)
end

function Layers.NPCWorldNames(ui)
    return ui.sampleKind == "friendly" and ui.friendlyElite and P.Get(ID, "friendlyNPCs") == 4
end

local function FriendlyNamesOnly(ui)
    if ui.sampleKind ~= "friendly" or ui.friendlyElite then return false end
    local mode = P.Get(ID, "friendlyNamesOnly")
    return mode == 2 or mode == 3 or mode == 1 and Style.NativeToggle("nameplateShowOnlyNameForFriendlyPlayerUnits", false)
end

-- Name-only plates (FriendlyNames.lua) hide these Blizzard parts; the preview
-- does the same until a full-plate element is edited.
local NAME_ONLY_HIDDEN = { raidIcon = true, classification = true, target = true, eliteMarker = true, questMarker = true }
local MOUSEOVER = { mouseoverBorder = true, mouseoverTexture = true, mouseoverGlow = true,
    mouseoverPattern = true, mouseoverExtras = true, mouseoverMarker = true }
local NAME_ONLY_SETTING = { enemy = "enemyPlateNameOnly", neutral = "neutralPlateNameOnly", friendlyNpc = "friendlyNPCs" }

local function NameOnlySetting(ui, key)
    local hidden = NAME_ONLY_HIDDEN[key] or MOUSEOVER[key] or CHILD[key] and not CHILD[key].nameOnly
    if not hidden or ui.editFullPlate or P.Get(ID, "enabled") == false then return nil end
    local scope = State().SampleScope(ui, ui.sampleKind)
    if P.Suite.NameplateExtensions.CustomNameOnly(P.S.Config(ID), scope, true) then return NAME_ONLY_SETTING[scope] end
end

function Layers.Available(ui, key)
    if Layers.NPCWorldNames(ui) then return false end
    if key == "status" then return true end
    if NameOnlySetting(ui, key) then return false end
    local skinned = Value(ui, "look") ~= 2
    local child = CHILD[key]
    if HIGHLIGHT_SAMPLES[key] or MOUSEOVER[key] or child then
        -- Status samples ignore the friendly names-only mode; aura groups do not.
        local namesOnly = (not child or child.parent == "auras") and FriendlyNamesOnly(ui)
        return skinned and not namesOnly and P.Get(ID, "enabled") ~= false and P.Get(ID, ui.sampleKind) ~= false
            and P.Suite.NameplateExtensions.SkinEnabled(P.S.Config(ID), State().Scope(ui))
            and (key ~= "aggroBorder" or ui.sampleKind == "enemy")
    end
    if key == "threshold" or key == "focusMarker" then return skinned and ui.sampleKind == "enemy" end

    if DECOR_LAYERS[key] then return skinned end
    if key == "target" then return skinned end
    if key == "backdrop" or key == "border" or key == "highlightBorders" then return skinned end
    if key == "roleFill" then return skinned and ui.sampleKind == "enemy" end
    if key == "enemyPower" then return skinned and ui.sampleKind == "enemy" and P.Get(ID, "enemy") == true end
    if key == "level" then return true end
    if key == "threatFlash" or key == "threatHighlight" then return ui.sampleKind == "enemy" end
    if (key == "buffs" or key == "controlAura") and ui.sampleKind == "friendly"
        and ui.friendlyElite then return false end
    if AURA_KIND[key] and FriendlyNamesOnly(ui) then return false end
    -- Blizzard's elite / rare icon: never on a friendly plate (NameplatesElements.LIST).
    if key == "classification" then
        return ui.sampleKind == "enemy" and (not skinned or P.Get(ID, "enemyRarityIcon") ~= 3)
    end
    if key == "raidIcon" then return not skinned or Value(ui, ui.sampleKind .. "RaidIcon") end
    if key == "cast" then return not skinned or P.Get(ID, "enemyCastEnabled") ~= 3 end
    if key == "castTime" then return skinned and Value(ui, ui.sampleKind .. "CastTimeEnabled") end
    if key == "eliteMarker" or key == "questMarker" then
        return skinned
    end
    if skinned and P.Get(ID, "enemyCastDisplay") == 2 then
        if key == "castText" then return P.Get(ID, "enemyCastSpellName") end
        if key == "castIcon" then return P.Get(ID, "enemyCastSpellIcon") end
        if key == "castTarget" then return P.Get(ID, "enemyCastSpellTarget") end
    end
    return true
end

-- A highlight ring (target, focus, mouseover, and the aggro one on enemy plates) is on for the plate type.
local function AnyHighlight(ui)
    return Value(ui, "highlightTarget") or Value(ui, "highlightFocus") or Value(ui, "highlightMouseover")
        or ui.sampleKind == "enemy" and Style.AggroHighlightEnabled(State().View(State().Scope(ui)))
end

local function OutlineSetting(ui) return Key(ui, ui.sampleKind .. "OutlineMode") end

local function OutlineSize(config, side)
    return Style.OutlineSize(config[side .. "OutlineMode"], config[side .. "BorderEnabled"],
        config[side .. "BorderSize"], config.hideHealthBarBorders)
end

-- Whether the part shows in the sample, or shows as soon as it is selected
-- (an exclusive state such as the target ring or the uninterruptible cast
-- resolves from the selected part: NameplatesPreviewState). Off parts and
-- parts the Sample menu switched off are not active.

-- The castbar's parts while the sample casts (the shield: as soon as it is
-- selected, the uninterruptible cast).
local function CastActive(ui)
    return ui:LayerOn("cast") and (ui.castSample ~= nil or ui.castingSample ~= false)
end

local function MarkerActive(ui, key, role)
    local kind = key == "eliteMarker" and "Elite" or "Quest"
    if not Value(ui, ui.sampleKind .. kind .. "Marker") then return false end
    if ui.sampleKind == "friendly" then return ui.friendlyElite == true end
    if ui.showAll or ui.statusSample == (key == "eliteMarker" and "elite" or "quest") or ui.allStatusSamples then return true end
    return key == "eliteMarker" and (role == 3 or role == 4) or key == "questMarker" and role == 5
end

local function SampleActive(ui, key)
    if key == "target" then return Markers.TargetActive(ui) and State().Shown(ui, "target") end
    if AURA_KIND[key] then return AuraOn(ui, key) end
    if key == "threatFlash" or key == "threatHighlight" then return ui.aggroSample ~= false and ThreatOn(ui, key) end
    if key == "softTarget" then return State().Shown(ui, "soft") and SoftOn(ui) end
    if key == "enemyPower" then return Value(ui, "enemyPowerEnabled") == true end
    if key == "level" then
        local classic = Style.ClassicNativePlate(P.Get(ID, "nativeStyle"))
        return P.NameplatesPreviewDecor.LevelMode(ui, ui.sampleKind, classic, FriendlyNamesOnly(ui)) ~= nil
    end
    if key == "raidIcon" then return State().Shown(ui, "raid") end
    if CAST_KEYS[key] then return CastActive(ui) end
    if key == "focusMarker" then return State().Shown(ui, "focus") end
    local role = not ui.enemyPlayer and (ui.questSample and 5 or ui.previewRole or P.Get(ID, "enemyPreviewRole"))
    if key == "classification" then
        return ui.showAll or ui.statusSample == "Classification" or ui.allStatusSamples
            or ui.raidMarked == false and ui.sampleKind == "enemy" and (role == 3 or role == 4)
    end
    if key == "eliteMarker" or key == "questMarker" then return MarkerActive(ui, key, role) end
    return true
end

function Layers.Active(ui, key)
    if not ui:LayerOn(key) or not ui:LayerAvailable(key) then return false end
    if CHILD[key] then return true end -- its own sample shows or hides it (Describe checks the handle).
    -- A highlight border: the same test as the sample's ring (NameplatesPreviewExtras.RingColor).
    if HIGHLIGHT_SAMPLES[key] then
        return P.NameplatesPreviewExtras.RingColor(ui, ui.sampleKind, HIGHLIGHT_SAMPLES[key]) ~= nil
    end
    local setting = DecorSetting(ui, key)
    if setting then return P.Get(ID, setting) == true end
    if key == "backdrop" then
        return Value(ui, ui.sampleKind .. "BackdropEnabled") and (Value(ui, ui.sampleKind .. "BackdropAlpha") or 0) > 0
    end
    if key == "border" then
        return OutlineSize(State().Bars(ui, State().Scope(ui)), ui.sampleKind) > 0
    end
    if key == "highlightBorders" then return AnyHighlight(ui) end
    if key == "roleFill" then return Value(ui, "enemyRoleColors") end
    return SampleActive(ui, key)
end

-- Resolve the right-click destination without opening it. The parts list uses this same result for its hint.
local function FocusDestination(ui, key)
    if Layers.NPCWorldNames(ui) then return "setting", "friendlyNPCs" end
    if key == "status" then return "status" end
    if key == "castShield" then return ui:CanPickElement() and "sample" or "cast", "general" end
    if key == "castTarget" and ui.sampleKind == "friendly" then return "cast", "spell" end
    if CHILD[key] then
        local switch = P.NameplatesElements.Presence(ui, P.NameplatesElements.BY_KEY[key])
        if switch and P.NameplatesRegistry.PartOf(switch) then return "setting", switch end
    end
    local setting = HIGHLIGHT_SETTINGS[HIGHLIGHT_SAMPLES[key]] or DecorSetting(ui, key) or LAYER_SETTING[key]
    if ui.sampleKind == "friendly" and FRIENDLY_CAST_SETTINGS[key] then
        setting = FRIENDLY_CAST_SETTINGS[key]
    elseif key == "border" then
        setting = OutlineSetting(ui)
    elseif key == "backdrop" then
        setting = ui.sampleKind .. "BackdropEnabled"
    elseif key == "raidIcon" then
        setting = ui.sampleKind .. "RaidIcon"
    elseif key == "health" then
        setting = ui.sampleKind .. "HealthWidthDelta"
    elseif ui.sampleKind == "friendly" and key == "target" then
        setting = "enemyTargetHideFriendly"
    elseif ui.sampleKind == "friendly" and (key == "name" or key == "healthText" or key == "level") then
        setting = key == "level" and "friendlyLevelEnabled"
            or key == "name" and "friendlyNameSize" or "friendlyNamesOnly"
    end
    if AURA_KIND[key] then
        setting = AuraSetting(ui, key)
        if not ui:LayerAvailable(key) and ui.sampleKind == "friendly" and not ui.friendlyElite then
            setting = "friendlyNamesOnly"
        end
    elseif key == "softTarget" then
        local name = ui.sampleKind == "enemy" and (ui.softInteract and "Interact" or "Enemy") or "Friend"
        setting = "softTarget" .. name
    elseif key == "threatFlash" or key == "threatHighlight" then setting = key
    elseif key == "eliteMarker" or key == "questMarker" then
        setting = ui.sampleKind .. (key == "eliteMarker" and "Elite" or "Quest") .. "Marker"
    end
    setting = setting and Key(ui, setting)
    if setting and P.NameplatesRegistry.PartOf(setting) then return "setting", setting end
    if key == "castTarget" then return "cast", "spell" end
end

function Layers.RightClickDiffers(ui, def)
    local route = FocusDestination(ui, def.key)
    return route ~= nil and route ~= "sample"
end

function Layers.Focus(ui, _, key)
    if P.Combat() then return end
    local route, target = FocusDestination(ui, key)
    if route == "setting" then return OpenSetting(target) end
    if route == "sample" then return ui:Edit("cast", "CastShield") end
    if route == "cast" then return P.OpenNameplateCastDetail(ui.sampleKind, target, ui.scope) end
    if route == "status" then return P.OpenNameplateStatusSection(ui.sampleKind, nil, ui.scope) end
end

local function DisabledFeature(ui, key, c)
    if AURA_KIND[key] and not AuraOn(ui, key) then return AuraSetting(ui, key) end
    if key == "enemyPower" or key == "powerText" then
        if not c.enemy then return "enemy" end
        if not Value(ui, "enemyPowerEnabled") then return Key(ui, "enemyPowerEnabled") end
    end
    if key == "target" and not Markers.TargetActive(ui) then
        if Value(ui, "enemyTargetMarker") then return Key(ui, "enemyTargetHideFriendly") end
        return Key(ui, "enemyTargetMarker")
    end
    if key == "softTarget" and not SoftOn(ui) then
        if not NativeToggle(ui, "softTargetIconGate", "SoftTargetNameplateSize") then return "softTargetIconGate" end
        local name = ui.sampleKind == "enemy" and (ui.softInteract and "Interact" or "Enemy") or "Friend"
        return "softTarget" .. name
    end
    if (key == "threatFlash" or key == "threatHighlight") and not ThreatOn(ui, key) then
        return c.threatSignalMode == 2 and key or "threatSignalMode"
    end
    -- The out-of-combat opacity needs MSUF's look and the side's skin (NameplatesExtensions Gates, plateOpacity).
    if key == "opacity" then
        if c.look == 2 then return Key(ui, "look") end
        if not c[ui.sampleKind] then return ui.sampleKind end
    end
end

local function DisabledHighlight(ui, key)
    local sample = HIGHLIGHT_SAMPLES[key]
    if sample == "aggro" then
        if not Style.AggroHighlightEnabled(State().View(State().Scope(ui))) then return Key(ui, "highlightAggro") end
    elseif sample then
        local setting = HIGHLIGHT_SETTINGS[sample]
        if not Value(ui, setting) then return Key(ui, setting) end
    elseif key == "highlightBorders" and not AnyHighlight(ui) then
        return Key(ui, "highlightTarget")
    end
end

local function BlockedLayer(ui, key)
    if Layers.NPCWorldNames(ui) then return "friendlyNPCs" end
    local c, side = State().View(State().Scope(ui)), ui.sampleKind
    if key == "name" and c.look ~= 2 and c[side] and Value(ui, side .. "NameVisible") == false then
        return Key(ui, side .. "NameVisible")
    end
    if key == "healthText" and P.Get(ID, "enemy")
        and (P.Get(ID, "enemyLook") ~= 2 or P.Get(ID, "neutralLook") ~= 2)
        and P.Get(ID, "enemyTextMode") == 5 then return "enemyTextMode" end
    if CAST_KEYS[key] and c.look ~= 2 and c.enemyCastEnabled == 3 then return "enemyCastEnabled" end
    local nameOnly = NameOnlySetting(ui, key)
    if nameOnly then return nameOnly end
    -- Friendly names-only plates carry no level (Level.lua ShowsNumber).
    if key == "level" and c.look ~= 2 and FriendlyNamesOnly(ui) then return "friendlyNamesOnly" end
    if not ui:LayerAvailable(key) then
        if c.look == 2 then return Key(ui, "look") end
        return true
    end
    local setting = DecorSetting(ui, key)
    if key == "level" and c.look ~= 2 then setting = Key(ui, side .. "LevelEnabled") end
    if key == "eliteMarker" then setting = Key(ui, side .. "EliteMarker") end
    if key == "questMarker" then setting = Key(ui, side .. "QuestMarker") end
    if setting and P.Get(ID, setting) == false then return setting end
    if key == "roleFill" and not Value(ui, "enemyRoleColors") then return Key(ui, "enemyRoleColors") end
    if key == "backdrop" then
        if not Value(ui, side .. "BackdropEnabled") then return Key(ui, side .. "BackdropEnabled") end
        if Value(ui, side .. "BackdropAlpha") == 0 then return Key(ui, side .. "BackdropAlpha") end
    end
    if key == "border" and OutlineSize(State().Bars(ui, State().Scope(ui)), side) <= 0 then return OutlineSetting(ui) end
    return DisabledHighlight(ui, key) or DisabledFeature(ui, key, c)
end

function Layers.SetShown(ui, key, show)
    ui.layers[key] = show
    if show and STATUS_LAYERS[key] then ui.layers.status = true end
    if show and CHILD[key] then Layers.SetShown(ui, CHILD[key].parent, true) end
end

local function ToggleLayer(ui, key)
    Layers.SetShown(ui, key, not ui:LayerOn(key))
    ui:Paint()
end

-- The panel's view of a layer: its label, color and settings section.
local DEFS
function Layers.Def(key)
    if not DEFS then
        DEFS = {}
        for _, def in ipairs(PrepareLayers()) do
            DEFS[def[1]] = { key = def[1], label = def[2], section = def[3], color = LAYER_COLORS[def[1]] }
        end
    end
    local child = not DEFS[key] and CHILD[key]
    if child then
        DEFS[key] = { key = key, label = child.label, section = child.parent == "status" and "markers" or "auras",
            color = LAYER_COLORS[child.parent] }
    end
    return DEFS[key]
end
Layers.Toggle, Layers.Blocked = ToggleLayer, BlockedLayer
Layers.STATUS_LAYERS = STATUS_LAYERS
