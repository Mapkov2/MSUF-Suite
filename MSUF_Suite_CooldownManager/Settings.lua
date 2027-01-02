local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Settings in and out. Refresh runs on every setting change
-- (slider ticks included): the reader turns the flat settings into per-bar
-- views in place, bumps the generation of each group that changed and marks
-- only the work that setting needs (the dirty mask, Flush.lua). Settings go
-- the other way once: Blizzard's bar positions on the first run, the
-- defaults reset of an older profile, and the Essential bar's x/y when it
-- starts or stops riding Blizzard's bar.
local M = C.M
local CDM = NS.CDM
local SLOTS, KEYS = CDM.SLOTS, CDM.KEYS
local ID = "cooldownManager"
local pairs, type, next = pairs, type, next
local wipe = C.wipe
local K = C.Const
local KIND, AURA_KINDS = K.KIND, K.AURA_KINDS
local Flush = C.Flush
local dirty, sync, style, behavior, visible = Flush.dirty, Flush.sync, Flush.style, Flush.behavior, Flush.visible
local Settings = {}
C.Settings = Settings

------------------------------------------------------------------ settings work
-- What a change of one bar setting dirties, by suffix:
--  layout   bar geometry: layoutGen and one layout pass
--  flow     aura container flow (aura bars only; cooldown icons are placed by the layout)
--  style    icon look: styleGen, restyle of icons and aura buttons
--  restyle  look without a generation (tooltips, frame layer, aura glow look)
--  behavior behaviorGen and a refresh of the bar's cooldown entries
--  index    event routing membership (Index.Rebuild, event registration)
--  overlay  aura overlays on cooldown icons   aura  aura containers of aura bars
--  visible  visibility driver and opacity     resolve  what the bar holds
--  bar      buff bar look                     keybind  keybind texts and events
--  relook   a look the aura buttons' style pass reads from the view itself
--           (view.relook counts it, so their look signature changes)
local WORK = {}
local function Work(list, flags)
    for i = 1, #list do
        local work = WORK[list[i]] or {}
        for key, value in pairs(flags) do work[key] = value end
        WORK[list[i]] = work
    end
end
Work({ "x", "y", "anchor", "anchorFrame", "side", "gap" }, { layout = true })
Work({ "align", "spacing", "perRow", "maxIcons", "vertical", "grow" }, { layout = true, flow = true })
Work({ "followCursor" }, { layout = true, style = true, relook = true, overlay = true, visible = true })
Work({ "mouseX", "mouseY", "emptyX", "emptyY" }, { layout = true })
Work({ "digitsOnly" }, { relook = true, style = true, overlay = true, behavior = true, bar = true, index = true, keybind = true })
Work({ "blackCooldown", "itemCountRest", "itemQuality" }, { style = true, behavior = true, index = true })
Work({ "barSmooth", "fillAxis" }, { layout = true, flow = true, relook = true, bar = true, style = true, behavior = true, overlay = true })
Work({ "hideOutOfStock", "hideNoCharges" }, { behavior = true, overlay = true })
Work({ "cooldownFixed" }, { layout = true })
-- These settings can expose a previously covered cooldown without changing the plan.
Work({ "cooldownFixed", "maxIcons", "hideReady" }, { overlay = true })
Work({ "centerFirst" }, { layout = true, flow = true })
Work({ "overflow", "maxIcons" }, { resolve = true })
Work({ "shareContents" }, { resolve = true })
Work({ "cooldownDuration" }, { layout = true, style = true, behavior = true, index = true, overlay = true, keybind = true })
Work({ "laterPerRow", "laterSize" }, { layout = true, style = true })
Work({ "size", "height", "barWidth", "barHeight" }, { layout = true, flow = true, style = true })
Work({ "on" }, { layout = true, resolve = true, visible = true })
Work({ "kind" }, { layout = true, flow = true, resolve = true, style = true, behavior = true, bar = true })
Work({ "zoom", "border", "borderColor", "borderClass", "swipeAlpha", "edge", "cdText", "cdSize", "stackSize", "stackPos", "stackX", "stackY",
    "cdX", "cdY", "cdLayer", "stackLayer", "keybindSize", "keybindPos", "keybindBadge", "keybindBackground", "keybindBorder", "keybindPadding", "textTop",
    "swipeColor", "swipeClass" }, { style = true })
Work({ "swipeColor", "swipeClass", "auraSwipeColor", "barSpark", "glowLines", "glowThickness", "glowSpeed", "stackX", "stackY",
    "cdX", "cdY", "cdLayer", "stackLayer" }, { relook = true })
-- Counts: the icon's text switch (style), the count read back when shown
-- again (behavior) and use-count routing (index).
Work({ "stackText" }, { style = true, behavior = true, index = true })
Work({ "keybind" }, { style = true, keybind = true })
Work({ "desat", "blackNoCharges", "cdAlpha", "readyAlpha", "hideReady", "rangeColor", "usableColor" }, { behavior = true })
Work({ "bling", "readyPulse" }, { behavior = true, aura = true })
Work({ "readyTrigger", "flashStyle" }, { behavior = true })
Work({ "flashTime", "flashColor" }, {})
Work({ "kickMark" }, { index = true })
-- The glow look also styles aura glows: aura buttons of aura bars and the
-- overlays of cooldown bars restyle through their diffed sync.
Work({ "glowStyle", "glowColor", "glowTint" }, { behavior = true, restyle = true })
-- Pixel and Autocast's lines: running cooldown glows repaint (behavior),
-- aura buttons restyle in place (their look).
Work({ "glowLines", "glowThickness", "glowSpeed" }, { behavior = true, restyle = true })
-- The active buff swipe is the aura overlays' look.
Work({ "auraSwipeColor" }, { restyle = true })
Work({ "range", "usable", "procGlow", "readyGlow", "readyResources", "fullChargeGlow", "charges", "assist" }, { behavior = true, index = true })
Work({ "chargeSwipe", "chargeEdge" }, { style = true, behavior = true })
Work({ "showAura" }, { behavior = true, index = true, overlay = true })
Work({ "showMissing", "keepSlots", "auraGlow", "pandemic" }, { behavior = true, aura = true })
-- Cooldown bars mark the pandemic window on their icons' aura overlays. Its
-- look restyles the aura buttons in place, like the glow look.
Work({ "pandemic" }, { overlay = true })
Work({ "pandemicStyle", "pandemicColor", "pandemicSize" }, { restyle = true })
Work({ "vis", "hideMounted", "hideVehicle", "alpha", "oocAlpha", "hideResting", "hideSolo", "hideWorld", "hideFlying",
    "hideDead", "hideRaid", "hideParty", "hideNoTarget", "hideNoEnemy", "hiddenAlpha", "hoverShow", "fadeTime" }, { visible = true })
Work({ "tooltips" }, { restyle = true })
Work({ "iconSkin" }, { style = true })
Work({ "showIconBorder", "borderTexture" }, { style = true, overlay = true })
-- Masque skins the icons: restyle and sync them (Masque.lua adds or removes the buttons).
Work({ "masque" }, { style = true, overlay = true })
-- A shape restyles icons and builds the aura containers again (a mask is part
-- of a button's regions; Blizzard seals them after initializeFrame).
Work({ "iconShape" }, { style = true, aura = true, overlay = true })
Work({ "strata" }, { restyle = true, visible = true })
Work({ "layer" }, { layout = true, style = true, relook = true, restyle = true })
Work({ "barTexture", "barColor", "barClass", "barBgAlpha", "barIcon", "barIconSide", "barName", "barTime", "barFill",
    "barStacks", "barStackMax", "barStackEach", "barStackMarks", "barStackColorAt", "barStackColor",
    "barStackColorAt2", "barStackColor2", "barStackColorAt3", "barStackColor3", "barChargeSegments",
    "barChargeDim", "barSpark" }, { bar = true, style = true, behavior = true })
Work({ "barIcon", "border", "showIconBorder" }, { timerLayout = true })
Work({ "barStacks" }, { index = true, resolve = true })
Work({ "name" }, { named = true })
-- A fresh view (first read, activation) does everything once.
local FRESH = { layout = true, style = true, behavior = true, index = true, visible = true, resolve = true, named = true }
C.Diagnostics.SettingWork = WORK
-- A bar setting nobody listed above does all of it, so a new setting is
-- never silently ignored (the action bars do the same).
local EVERYTHING = {}
for _, work in pairs(WORK) do
    for flag in pairs(work) do EVERYTHING[flag] = true end
end
local COLOR = { borderColor = { "borderR", "borderG", "borderB" }, glowColor = { "glowR", "glowG", "glowB" },
    flashColor = { "flashR", "flashG", "flashB" }, usableColor = { "usableR", "usableG", "usableB" },
    rangeColor = { "rangeR", "rangeG", "rangeB" }, barColor = { "barR", "barG", "barB" },
    pandemicColor = { "pandemicR", "pandemicG", "pandemicB" }, swipeColor = { "swipeR", "swipeG", "swipeB" },
    auraSwipeColor = { "auraSwipeR", "auraSwipeG", "auraSwipeB" } }
local OUTLINE = { "OUTLINE", "THICKOUTLINE", "" }
-- Globals whose change re-registers events (the assisted icon's sources and
-- the keybind watch); its size and place only repaint it (Refresh does).
local EVENT_GLOBALS = { "assistIcon", "assistIconKeybind", "assistIconGCD", "assistIconVis", "keybindStable" }
local PLACE_GLOBALS = { "assistIconX", "assistIconY", "assistIconAlpha", "assistIconBorderColor", "assistIconKeyPos", "assistIconAnchor" }
local CHANNEL = { "Master", "SFX", "Dialog" }

-- Per slot: suffixes, their keys and work records as arrays (built-in bars
-- have a fixed kind and title, so those two rules are skipped).
local SUFFIX, KEY, WORKS = {}, {}, {}
for i = 1, #SLOTS do
    local def = SLOTS[i]
    local s, keys, w = {}, {}, {}
    for suffix, key in pairs(KEYS[def.key]) do
        if not (def.builtin and (suffix == "kind" or suffix == "name")) then
            s[#s + 1], keys[#keys + 1], w[#w + 1] = suffix, key, WORK[suffix] or EVERYTHING
        end
    end
    SUFFIX[i], KEY[i], WORKS[i] = s, keys, w
end

------------------------------------------------------------------ reading settings
local hit = {}
local seenHex = {}
local lastLists, lastSpells, lastVariant, Upcoming

-- The countdown's warning stage, and its tenths and urgent stage
-- (K.Countdown; a change of these drops the last duration text options,
-- K.ForgetDurationText). True when one of them changed.
local function ReadCountdown(config, state)
    local changed = false
    if seenHex.th ~= config.thresholdColor then
        seenHex.th, changed = config.thresholdColor, true
        state.thR, state.thG, state.thB = S.RGB(config.thresholdColor)
    end
    if state.threshold ~= config.thresholdSeconds then state.threshold, changed = config.thresholdSeconds, true end
    local tenths, urgent = config.tenthsSeconds or 0, config.urgentSeconds or 0
    if state.tenths ~= tenths or state.urgent ~= urgent or seenHex.urgent ~= config.urgentColor then
        seenHex.urgent, state.tenths, state.urgent, changed = config.urgentColor, tenths, urgent, true
        state.urR, state.urG, state.urB = S.RGB(config.urgentColor)
        state.cdExtra = tenths > 0 or urgent > 0
        K.ForgetDurationText()
    end
    return changed
end

local TEXT_OUTLINE = { "", "OUTLINE", "THICKOUTLINE" }
-- Compile each override once. Inherited bar labels can still have their
-- own color. Nil on the renderer takes the original shared style directly.
local function ReadTextStyle(config, state, spec)
    local key = spec.key
    local style = state[key]
    local custom = not spec.switch or config[spec.switch]
    local hex = spec.color and config[spec.color]
    if not custom and (not hex or hex == "" or spec.prefix == "assistIconKey" and hex == "ffffff") then
        if style then state[key] = nil return true end
        return false
    end
    local source = custom and key or "font"
    local face, flags = config[source], (custom and TEXT_OUTLINE or OUTLINE)[config[source .. "Outline"]]
    local rendering, shadow = config[source .. "Rendering"], config[source .. "Shadow"]
    local opacity, distance = config[source .. "ShadowOpacity"], config[source .. "ShadowDistance"]
    if style and style.face == face and style.fontFlags == flags and style.fontRendering == rendering
        and style.fontShadow == shadow and style.fontShadowOpacity == opacity and style.fontShadowDistance == distance
        and style.hex == hex and style.base == state.font and style.revision == state.fontRevision then return false end
    style = style or {}
    state[key] = style
    style.face, style.base, style.revision = face, state.font, state.fontRevision
    style.fontFlags, style.fontRendering, style.fontShadow = flags, rendering, shadow
    style.fontShadowOpacity, style.fontShadowDistance = opacity, distance
    style.font = custom and S.ResolveFont(face) or nil
    if spec.switch then style.font = style.font or state.font end
    if spec.object then
        style.native = not style.font and flags == "" and rendering == 1 and shadow and opacity == 100 and distance == 1
    end
    style.hex, style.r, style.g, style.b = hex, nil, nil, nil
    if hex and hex ~= "" then style.r, style.g, style.b = S.RGB(hex) end
    return true
end

local function ReadTextColors(config, state, text)
    local auxiliary = false
    for _, spec in ipairs(CDM.TEXT_STYLES) do
        if not spec.hidden and ReadTextStyle(config, state, spec) then
            -- The assisted key and pulse labels never repaint the bars.
            if spec.gate then auxiliary = true else text = true end
        end
    end
    if seenHex.cd ~= config.cdColor then
        seenHex.cd, text = config.cdColor, true
        state.cdR, state.cdG, state.cdB = S.RGB(config.cdColor)
    end
    if seenHex.stack ~= config.stackColor then
        seenHex.stack, text = config.stackColor, true
        state.stackR, state.stackG, state.stackB = S.RGB(config.stackColor)
    end
    if seenHex.key ~= config.keybindColor then
        seenHex.key, text = config.keybindColor, true
        state.keyR, state.keyG, state.keyB = S.RGB(config.keybindColor)
    end
    return text, auxiliary
end

-- A border texture setting's key: "" takes the one from All bars.
local function BorderTexture(value)
    return value ~= nil and value ~= "" and value or C.state.globalBorderTexture or "SOLID"
end
local function ReadSizes(config, state)
    local scale = (config.globalScale or 100) / 100
    state.pulseSize = config.pulseSize * scale
    state.globalZoom = config.globalZoom
    state.assistIconZoom = CDM.IconZoom(config.assistIconZoom, config.globalZoom)
    state.assistIconSize = config.assistIconSize * scale
    state.assistIconKeySize = config.assistIconKeySize * scale
    state.assistIconBorder = config.assistIconBorder * scale
    state.globalBorderTexture = config.globalBorderTexture
    state.assistIconArt = NS.ShapeArt.BorderLook(BorderTexture(config.assistIconBorderTexture), state.assistIconBorder, K.SQUARE)
end

function Settings.ReadGlobals(config, all)
    local state = C.state
    local text = all
    local raid = config.raidEssentials ~= false
    if all or state.raidEssentials ~= raid then state.raidEssentials, dirty.resolve = raid, true end
    local font, flags = S.ResolveFont(config.font) or S.GlobalFontPath(), OUTLINE[config.fontOutline] or "OUTLINE"
    if state.fontRevision ~= S.FontRevision then
        state.fontRevision = S.FontRevision
        text = true
    end
    if state.font ~= font or state.fontFlags ~= flags or state.fontRendering ~= config.fontRendering
        or state.fontShadow ~= config.fontShadow or state.fontShadowOpacity ~= config.fontShadowOpacity
        or state.fontShadowDistance ~= config.fontShadowDistance then
        state.font, state.fontFlags, state.fontRendering = font, flags, config.fontRendering
        state.fontShadow, state.fontShadowOpacity, state.fontShadowDistance =
            config.fontShadow, config.fontShadowOpacity, config.fontShadowDistance
        text = true
    end
    local auxiliary
    text, auxiliary = ReadTextColors(config, state, text)
    if ReadCountdown(config, state) then text = true end
    local gcd = config.showGCD == true
    if all or state.showGCD ~= gcd then
        state.showGCD, dirty.cooldowns, dirty.index = gcd, true, true
        C.Index.RefreshGlobalGCD(gcd)
    end
    local glow = config.readyGlowCombat == true
    if all or state.readyGlowCombat ~= glow then state.readyGlowCombat, dirty.effects = glow, true end
    local allGlows = config.allGlowsCombat == true
    state.pressFeedback = config.pressFeedback == true
    state.pulseCombat, state.pulseY, state.pulseHold = config.pulseCombat ~= false, config.pulseY, config.pulseHold
    state.pulseX, state.pulseMotion = config.pulseX, config.pulseMotion
    state.pulseName, state.pulseCount = config.pulseName, config.pulseCount
    ReadSizes(config, state)
    for i = 1, #EVENT_GLOBALS do
        local key = EVENT_GLOBALS[i]
        if state[key] ~= config[key] then
            state[key], dirty.events = config[key], true
            if key == "keybindStable" then dirty.keybinds = true end
        end
    end
    for i = 1, #PLACE_GLOBALS do
        local key = PLACE_GLOBALS[i]
        state[key] = config[key]
    end
    local stocked = config.potionStockIcon == true
    if all or state.potionStockIcon ~= stocked then state.potionStockIcon, dirty.cooldowns = stocked, true end
    -- Read by the layout on each icon edge: no sync.
    state.animateNewIcons = config.animateNewIcons == true
    if all or state.allGlowsCombat ~= allGlows then
        state.allGlowsCombat, dirty.effects = allGlows, true
        for i = 1, #SLOTS do sync[SLOTS[i].key] = true end
    end
    local mute, channel = config.muteSounds == true, CHANNEL[config.soundChannel] or "Master"
    if all or state.muteSounds ~= mute or state.soundChannel ~= channel then
        state.muteSounds, state.soundChannel, dirty.alerts = mute, channel, true
    end
    -- Text styled outside the bars (the assisted icon) follows this count.
    if text or auxiliary then state.textGen = (state.textGen or 0) + 1 end
    return text
end

-- MSUF's icon shape and skin of a bar (view.shape, view.skin): the skin's
-- look follows the bar's choice, its shape and MSUF's default skin
-- (HostBridge.IconSkinLook keeps one table per look), so a new look restyles
-- the bar like any style setting. nil: no skin.
local function ReadSkin(view, preview)
    view.numbers = view.digitsOnly == true and view.kind ~= KIND.AURA_BAR and not (view.kind == KIND.COOLDOWN and view.cooldownDuration)
    local shape, material = K.ShapeOf(view)
    -- A new icon shape or timer bar shape with no new bar setting (STYLE > Shapes) does Icon shape's work.
    if not preview and view.shape ~= nil and (view.shape ~= shape or view.barMaterial ~= material) then
        for key in pairs(WORK.iconShape) do hit[key] = true end
    end
    view.shape, view.barMaterial = shape, material
    -- The material's key in the bars' region-set signature (AuraContainers.lua), read on every aura sync.
    view.barMaterialKey = type(material) == "table" and material.mask or material or ""
    -- Masque draws the icons it skins, a border texture the others, else MSUF's skin (never the built-in Buff bars'
    -- icons); Border 0 turns borders off.
    local skin, art = nil, view.borderArt
    view.borderArt = nil
    if K.BorderWidth(view) > 0 and not (view.masque and C.Masque.Active(view)) then
        local row = view.kind == KIND.AURA_BAR or view.kind == KIND.COOLDOWN and view.cooldownDuration
        view.borderArt = NS.ShapeArt.BorderLook(view.borderTexture, view.border, not row and view.shape or nil)
        if not view.borderArt and view.key ~= "bar" then skin = NS.HostBridge.IconSkinLook(view.iconSkin, view.shape) end
    end
    local old = view.skin
    view.skin = skin
    return view.borderArt ~= art or skin ~= old and (skin and skin.signature) ~= (old and old.signature)
end

-- The focused list entry affects one preview slot. Leave the live view,
-- its decoration, the settings work flags and the layout generations alone.
function Settings.PreviewFonts(config)
    local base = { font = S.ResolveFont(config.font) or S.GlobalFontPath(), fontFlags = OUTLINE[config.fontOutline] or "OUTLINE",
        fontRendering = config.fontRendering, fontShadow = config.fontShadow,
        fontShadowOpacity = config.fontShadowOpacity, fontShadowDistance = config.fontShadowDistance }
    local texts = {}
    for _, spec in ipairs(CDM.TEXT_STYLES) do
        if spec.switch then
            ReadTextStyle(config, base, spec)
            texts[spec.key] = base[spec.key] or base
        end
    end
    return texts
end

local draftKey, draftValue, draftGen, draftFonts
function Settings.PreviewChoice(source, slot, key, value)
    local field = key == "uiShape" and key
    if key:find("^font") or key:find("Font", 1, true) then
        if draftKey ~= key or draftValue ~= value or draftGen ~= C.state.textGen then
            local config = setmetatable({ [key] = value }, { __index = S.Config(ID) })
            draftFonts = Settings.PreviewFonts(config)
            draftKey, draftValue, draftGen = key, value, C.state.textGen
        end
        field, value = "textStyles", draftFonts
    end
    if not field then
        for suffix, stored in pairs(KEYS[slot]) do
            if stored == key and (suffix ~= "kind" or not source.builtin) then field = suffix break end
        end
    end
    -- The texture of All bars shows on a bar without its own.
    if key == "globalBorderTexture" and S.Config(ID)[KEYS[slot].borderTexture] == "" then field = "borderTexture" end
    if not field then return source end
    if field == "borderTexture" then value = BorderTexture(value) end
    local view = {}
    for name, current in pairs(source) do view[name] = current end
    view[field], view.decor = value, nil
    view.styleGen = source.styleGen + 1
    ReadSkin(view, true)
    K.Decor(view)
    view.iconCrop = K.IconCrop(view)
    if view.decor then view.decor.gen = view.styleGen end
    return view
end

-- "Bar width 0" matches what the bar is attached to (Layout.lua): view.barW is
-- the width in use, view.matchW the one last read there; any other width
-- leaves both unset, so the readers see the setting.
local function DefaultWidth(slot)
    local rule = NS.SuiteCatalog[ID].rules[KEYS[slot].barWidth]
    return (rule and rule.default or 200) * C.views[slot].scale
end
local function ReadTimerLayout(view, aura)
    if hit.timerLayout and (view.kind == KIND.AURA_BAR or not aura and view.cooldownDuration) then hit.layout, hit.flow = true, true end
    if view.barWidth == 0 then
        view.barW = view.matchW or DefaultWidth(view.key)
    elseif view.barW then
        view.barW, view.matchW = nil, nil
    end
end
-- Layout read the width of what a bar is attached to (nil: nothing readable,
-- the usual width stands): the bar restyles and lays out again, as for a
-- width setting.
function Settings.MatchWidth(slot, width)
    local view = C.views[slot]
    if not view or view.matchW == width then return end
    view.matchW = width
    view.barW = width or DefaultWidth(slot)
    view.layoutGen, view.styleGen = view.layoutGen + 1, view.styleGen + 1
    if view.decor then view.decor.gen = view.styleGen end
    style[slot] = true
    if AURA_KINDS[view.kind] then sync[slot] = true end
    Flush.Schedule()
end

-- Scale dimensions once on the way into the shared live/preview views.
-- Anchors stay in screen coordinates. A matched width is already measured
-- in screen units. Zero (auto) and negative spacing retain their meaning.
local SCALED = { size = true, laterSize = true, spacing = true, gap = true, barWidth = true, barHeight = true,
    cdSize = true, cdX = true, cdY = true, stackSize = true, stackX = true, stackY = true, keybindSize = true, keybindPadding = true, border = true }
local function ReadSlot(config, view, i, scale)
    local suffixes, keys, works = SUFFIX[i], KEY[i], WORKS[i]
    view.scale = scale
    for j = 1, #keys do
        local suffix, value = suffixes[j], config[keys[j]]
        if suffix == "zoom" then
            value = CDM.IconZoom(value, config.globalZoom)
        elseif suffix == "borderTexture" then
            value = BorderTexture(value)
        elseif scale ~= 1 and SCALED[suffix] and (suffix ~= "border" or view.key ~= "bar") then -- the Buff bars' line never scaled
            value = value * scale
            if suffix == "border" and value > 0 then value = math.max(1, math.floor(value + .5)) end
        end
        if view[suffix] ~= value then
            view[suffix] = value
            for key in pairs(works[j]) do hit[key] = true end
            local color = COLOR[suffix]
            if color then view[color[1]], view[color[2]], view[color[3]] = S.RGB(value) end
        end
    end
end

local function ReadyEffects(view, pulsing)
    if view.on and view.readyPulse then
        C.state.hasPulse = true
    elseif pulsing then
        C.Pulse.Cancel(view.key)
    end
    local aura = view.kind ~= KIND.COOLDOWN and view.on
    local flash = view.bling and not view.numbers
    if view.auraFlash and not (aura and flash) then C.Pulse.StopBar(view.key) end
    view.readyVisual = view.readyPulse or flash
    view.auraFlash = aura and flash
    view.auraReady = aura and view.readyVisual
end

-- Views are rebuilt in place. Each changed setting adds its work (WORK) to
-- the slot's hit set; the set then bumps generations and marks work once.
-- A position drag or an opacity slider never syncs structure, a behavior
-- tick rebuilds the routing index only when membership can change.
function Settings.ReadViews(config, all, text)
    local decor = false
    C.state.hasPulse = false
    local scale = (config.globalScale or 100) / 100
    for i = 1, #SLOTS do
        local def = SLOTS[i]
        local slot = def.key
        local view = C.views[slot]
        local fresh = all or view == nil
        if not view then
            view = { key = slot, index = i, builtin = def.builtin == true, kind = def.kind, title = S.Text(def.title),
                styleGen = 0, layoutGen = 0, behaviorGen = 0 }
            C.views[slot] = view
        end
        local pulsing = view.readyPulse and view.on
        ReadSlot(config, view, i, scale)
        if fresh then
            for key in pairs(FRESH) do
                hit[key] = true
            end
        end
        if ReadSkin(view) then hit.style, hit.overlay, hit.relook, hit.timerLayout = true, true, true, true end
        if text then hit.style, hit.relook = true, true end
        if not def.builtin then
            local kind = view.kind
            if kind ~= KIND.COOLDOWN and kind ~= KIND.AURA_ICON and kind ~= KIND.AURA_BAR then
                view.kind = KIND.COOLDOWN
            end
            if hit.named then
                local name = view.name
                view.title = type(name) == "string" and name ~= "" and name or S.Text(def.title)
            end
        end
        -- What MSUF draws on its icons, once the kind is settled (K.Decor).
        K.Decor(view)
        ReadyEffects(view, pulsing)
        decor = decor or view.decor ~= false
        if next(hit) ~= nil then
            local aura = AURA_KINDS[view.kind] == true
            ReadTimerLayout(view, aura)
            if hit.layout then
                view.layoutGen = view.layoutGen + 1
                dirty.layout = true
            end
            if hit.style then
                -- Resolve the shared inset once for live icons, preview copies and aura buttons.
                view.iconCrop = K.IconCrop(view)
                view.styleGen = view.styleGen + 1
            end
            -- The settings' look generation of MSUF's decoration (Icons.lua's
            -- StyleDecorated defers only icons decorated since).
            if hit.style and view.decor then view.decor.gen = view.styleGen end
            if hit.style or hit.restyle then style[slot] = true end
            if hit.relook then view.relook = (view.relook or 0) + 1 end
            if hit.behavior then
                view.behaviorGen = view.behaviorGen + 1
                behavior[slot] = true
            end
            if hit.index then C.Index.SettingsChanged(slot, view) end
            if hit.visible or hit.restyle or hit.index then view.previewGen = (view.previewGen or 0) + 1 end
            if hit.visible then visible[slot] = true end
            -- Structure: aura containers follow flow, aura and buff bar
            -- settings; cooldown bars only their aura overlays.
            if fresh or (aura and (hit.flow or hit.aura or hit.bar)) or (not aura and hit.overlay) then sync[slot] = true end
            if hit.resolve then dirty.resolve = true end
            if hit.keybind then dirty.keybinds, dirty.events = true, true end
            wipe(hit)
        end
    end
    C.Icons.Decorations(decor)
    C.AuraButtons.StandIns(decor)
end

-- Whether any entry of any specialization uses one of these choices: the
-- routing index serves ROUTED in a pass of its own (Index.lua
-- RouteChoices), the aura buttons ask for LOOKS only then (Auras.lua Needs).
local ROUTED = { "usableOnly", "procOnly", "itemAura", "procSound", "overrideSound" }
local LOOKS = { "activeBorder", "barColor", "barText" }
local function Uses(map, names)
    for _, fields in pairs(map) do
        for i = 1, #names do
            if (fields[names[i]] or "") ~= "" then return true end
        end
    end
    return false
end
local function Chosen(spells, names)
    if Uses(spells.e, names) then return true end
    for _, map in pairs(spells.s) do
        if Uses(map, names) then return true end
    end
    return false
end

-- The data strings are decoded only when they changed. Per-spell choices
-- reach cooldown entries through the behavior refresh and aura buttons and
-- overlays through a structural sync. The bars a profile variant fills
-- (variantLists) replace the profile's own lists of those bars only. Data
-- still waiting to be written (a talent group's first copy) reads as stored.
function Settings.DecodeData(config)
    local lists, spells, variant = Upcoming(config, "listsData"), Upcoming(config, "spellsData"), config.variantLists
    if lists ~= lastLists or variant ~= lastVariant then
        lastLists, lastVariant, C.listsText = lists, variant, lists
        C.lists = CDM.VariantLists(CDM.Codec.DecodeLists(lists), variant)
        dirty.resolve = true
    end
    if spells ~= lastSpells then
        lastSpells = spells
        C.spells = CDM.Codec.DecodeSpells(spells)
        C.routedChoices, C.lookChoices = Chosen(C.spells, ROUTED), Chosen(C.spells, LOOKS)
        C.sharedPlaces = Chosen(C.spells, { "share" }) or C.sharedPlaces and "last" or nil -- Resolve.Share
        dirty.resolve, dirty.alerts, dirty.index = true, true, true
        for i = 1, #SLOTS do
            local slot = SLOTS[i].key
            behavior[slot], sync[slot] = true, true
        end
    end
end

------------------------------------------------------------------ first-run capture
local captureWait, pendingCapture = false, nil
local captureConfig, seededKey, seededLists, seededSpells, seedPending
-- An in-place import or undo supersedes both halves of a pending talent-group copy.
local function CheckSeed(config)
    if seedPending and (config.listsData ~= seedPending.lists or config.spellsData ~= seedPending.spells) then
        pendingCapture.listsData, pendingCapture.spellsData, seedPending = nil, nil, nil
    end
end
local function PersistCapture()
    if seedPending then CheckSeed(captureConfig) end
    local values = pendingCapture
    if not values or not M.active or M.config ~= captureConfig or S.Config(ID) ~= captureConfig then
        pendingCapture, seedPending = nil, nil
        return
    end
    if NS.IsCombatLocked() then return end
    pendingCapture, seedPending = nil, nil
    if not next(values) then return end
    S.SetMany(ID, values)
end
-- Plain finite numbers; settings rounded and clamped to their rule (K.Clamp).
local Finite = S.Finite
local Clamp = K.Clamp
-- A stand-in view for Layout.Point while converting saved positions.
local pointProbe = {}

-- Saved settings from before CDM.DEFAULTS_VERSION: every bar setting goes
-- back to its current default once; bar contents and spell choices stay.
local function Outdated(config)
    return type(config) == "table" and (tonumber(config.defaultsVersion) or 0) < CDM.DEFAULTS_VERSION
end
local function ResetDefaults(values, config)
    local rules = NS.SuiteCatalog[ID].rules
    if (tonumber(config.defaultsVersion) or 0) < 1 then
        local keep = CDM.DEFAULTS_KEEP
        for key, rule in pairs(rules) do
            if not keep[key] and values[key] == nil and config[key] ~= rule.default then values[key] = rule.default end
        end
    else
        local version = tonumber(config.defaultsVersion) or 0
        local uiW, uiH = UIParent:GetWidth(), UIParent:GetHeight()
        local center = version < 3 and Finite(uiW) and Finite(uiH)
        for i = 1, #SLOTS do
            local def = SLOTS[i]
            local keys = KEYS[def.key]
            local anchor = values[keys.anchor] or config[keys.anchor]
            if anchor ~= K.ANCHOR.FREE then
                if version < 2 and values[keys.x] == nil then values[keys.x], values[keys.y] = 0, 0 end
            elseif center and values[keys.x] == nil then
                if def.custom and config[keys.on] ~= true then
                    -- Unused custom bars start in the middle of the screen.
                    values[keys.x], values[keys.y] = 0, 0
                else
                    -- Free x/y used to count from the same point of UIParent.
                    pointProbe.kind = config[keys.kind] or def.kind or KIND.COOLDOWN
                    pointProbe.vertical = keys.vertical and config[keys.vertical] == true or false
                    pointProbe.grow = keys.grow and config[keys.grow] or nil
                    local dx, dy = K.EdgeOffset(C.Layout.Point(pointProbe), uiW, uiH)
                    values[keys.x], values[keys.y] = Clamp(keys.x, (config[keys.x] or 0) + dx), Clamp(keys.y, (config[keys.y] or 0) + dy)
                end
            end
        end
    end
    values.defaultsVersion = CDM.DEFAULTS_VERSION
    return values
end
-- The Essential bar's view takes x/y at once, so this flush already places
-- it there; the settings follow a frame later.
local function Reposition(x, y)
    local view = C.views.ess
    if not view or x == nil then return end
    view.x, view.y = x, y
    view.layoutGen = view.layoutGen + 1
    dirty.layout = true
end
-- Screen position (x/y from the screen center) of the riding Essential
-- bar's growth edge: from its frame, else (bar off, a stand-in shown) from
-- Blizzard's bar plus the current offset; nil when neither is readable.
local function RideToFree()
    local keys = KEYS.ess
    local free = C.Convert("ess", nil, nil, true)
    if free and free[keys.x] ~= nil then return free[keys.x], free[keys.y] end
    local view = C.views.ess
    if not view then return nil end
    local vx, vy = C.Layout.ViewerPoint(view)
    local uiW, uiH = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Finite(vx) and Finite(vy) and Finite(uiW) and Finite(uiH)) then return nil end
    return Clamp(keys.x, vx + (view.x or 0) - uiW / 2), Clamp(keys.y, vy + (view.y or 0) - uiH / 2)
end
-- Convert Essential between screen and viewer coordinates on a ride change. Attached bars keep their offsets.
-- Defer unreadable positions and cancel pending conversions on a switch back.
function Settings.SyncViewerOffset()
    local config = M.config
    if type(config) ~= "table" or NS.IsCombatLocked() then return end
    local on = C.Layout.RidesViewer("ess") == true
    local saved = config.essOnViewer == true
    local waiting = pendingCapture and pendingCapture.essOnViewer
    local keys = KEYS.ess
    if waiting == nil then
        if saved == on then return end
    elseif waiting == on then
        return
    elseif saved == on then
        pendingCapture[keys.x], pendingCapture[keys.y], pendingCapture.essOnViewer = nil, nil, nil
        if next(pendingCapture) == nil then pendingCapture = nil end
        Reposition(config[keys.x], config[keys.y])
        return
    end
    if seedPending then CheckSeed(captureConfig) end
    local values = pendingCapture or {}
    -- Free again: the place the bar has now, unless a pending capture
    -- already holds a screen position.
    if on then
        values[keys.x], values[keys.y] = 0, 0
    elseif values[keys.x] == nil and C.Layout.Free("ess") then
        local x, y = RideToFree()
        if x == nil then return end
        values[keys.x], values[keys.y] = x, y
    end
    values.essOnViewer = on
    pendingCapture = values
    Reposition(values[keys.x], values[keys.y])
    C_Timer.After(0, PersistCapture)
end

------------------------------------------------------------------ layout per specialization
-- Flat settings hold the active layout, positionsData the other specializations.
-- Missing layouts inherit the current one. ReadViews sees swaps before they persist.
local PLACES, heldKeys = CDM.PLACE_KEYS, {}
local seenPlaces, placesSpec, placesWait
-- A setting as it will be once the pending capture is written (declared
-- with the decode memo above: DecodeData reads it too).
Upcoming = function(config, key)
    local value = pendingCapture and pendingCapture[key]
    if value == nil then value = config[key] end
    return value
end
-- The settings as they will be, for ReadViews (proxied: the module config).
local proxied
local upcoming = setmetatable({}, { __index = function(_, key) return Upcoming(proxied, key) end })
-- A bar's layout as it is now; r: its x/y count from Blizzard's bar.
local function LayoutOf(config, slot, keys)
    local layout = {}
    for suffix, key in pairs(keys) do layout[suffix] = Upcoming(config, key) end
    if slot == "ess" and Upcoming(config, "essOnViewer") == true then layout.r = true end
    return layout
end
-- The settings Refresh reads: while values still wait to be written (a
-- capture, a layout swap held by combat) the views keep showing them.
function Settings.Source(config)
    if not pendingCapture then return config end
    proxied = config
    return upcoming
end
-- When a variant lets go without a spec change only the waiting bars need a decision.
local function Swap(config, data, from, to, values, held)
    local own, incoming, keep = data.specs[from] or {}, data.specs[to] or C.EMPTY, nil
    local base = next(held) and NS.ProfileVariants.BaseConfig(ID, config) or config
    data.specs[from] = own
    for slot in pairs(from == to and own or PLACES) do
        local keys = PLACES[slot]
        local layout, wait, saved = LayoutOf(base, slot, keys), own[slot], incoming[slot]
        if not wait or not CDM.PlaceUntouched(wait, layout, keys) then
            own[slot] = layout
            if from == to then saved = nil end
        elseif not wait.base then
            -- Older builds stored no copy for the specialization that left the bar.
            for _, places in pairs(data.specs) do places[slot] = places[slot] or layout end
        end
        if saved and CDM.PlaceHeld(held, slot) then
            keep = keep or {}
            keep[slot], saved.base = saved, layout
        elseif saved then
            for suffix, key in pairs(keys) do
                if saved[suffix] ~= nil then values[key] = saved[suffix] end
            end
            if slot == "ess" then values.essOnViewer = saved.r == true end
        end
    end
    return keep
end
-- An initially empty active group stays empty through edits to Primary. Imports supply their own copy.
local function SeedGroup(config)
    local spec = C.state.specID
    if CDM.SpecGroup(spec) ~= 2 then
        seededKey = nil
        return
    end
    local a, b = Upcoming(config, "listsData"), Upcoming(config, "spellsData")
    if seededKey == spec and (not seededLists or seededLists == a and seededSpells == b) then return end
    local listsText, spellsText, empty = CDM.Codec.SeedTalentGroup(a, b, spec)
    seededKey, seededLists, seededSpells = spec, not empty and a, b
    if not (listsText and spellsText) then return end
    pendingCapture = pendingCapture or {}
    seedPending = { lists = config.listsData, spells = config.spellsData }
    seededLists, seededSpells = listsText, spellsText
    pendingCapture.listsData, pendingCapture.spellsData = listsText, spellsText
    Settings.DecodeData(config)
    C_Timer.After(0, PersistCapture)
end
-- Settings changes and catalog passes also catch bars released by a variant.
function Settings.SpecPositions()
    local config = M.config
    if type(config) ~= "table" or captureWait then return end
    local text = Upcoming(config, "positionsData")
    if text ~= seenPlaces then
        local stored = CDM.Codec.DecodePositions(text)
        seenPlaces, placesSpec, placesWait = text, stored.spec, stored.specs[stored.spec]
    end
    SeedGroup(config)
    local spec = C.state.specID
    if config.specPositions ~= true then
        spec = nil
    elseif spec == nil then
        return
    end
    if placesSpec == spec and not placesWait then return end
    local held = placesSpec and NS.ProfileVariants.VariantKeys(ID, heldKeys)
    if placesSpec == spec and not CDM.PlaceReleased(placesWait, held) then return end
    -- Recording and a variant's temporary "off" must leave the stored layouts intact.
    if NS.ProfileVariants.IsRecording() or spec == nil and held.specPositions then return end
    local swap = spec ~= nil and placesSpec ~= nil
    -- A conversion of the Essential x/y still to be written (SyncViewerOffset):
    -- the swap follows on the Refresh that write brings.
    if swap and pendingCapture and pendingCapture.essOnViewer ~= nil then return end
    local data, values, keep = CDM.Codec.DecodePositions(text), {}, nil
    if swap then keep = Swap(config, data, placesSpec, spec, values, held) end
    if spec ~= nil then data.specs[spec] = keep end
    data.spec = spec
    local encoded = CDM.Codec.EncodePositions(data)
    if not encoded then return end
    local moved = next(values) ~= nil
    values.positionsData, seenPlaces, placesSpec, placesWait = encoded, encoded, spec, keep
    pendingCapture = pendingCapture or {}
    for key, value in pairs(values) do pendingCapture[key] = value end
    if moved then
        -- The bars and the assisted icon take the layout at once (their
        -- settings may wait for the end of combat). MSUF Edit Mode's captured
        -- states held the other layout: their undo would write it here.
        Settings.ReadViews(Settings.Source(config), false, false)
        C.state.assistIconX, C.state.assistIconY = Upcoming(config, "assistIconX"), Upcoming(config, "assistIconY")
        C.state.assistIconAnchor = Upcoming(config, "assistIconAnchor")
        C.Effects.RecommendationWatchAnchor()
        C.Effects.Recommendation()
        S.InvalidateEditStates(ID)
    end
    C_Timer.After(0, PersistCapture)
end
-- Blizzard's bar positions become ours once, before the takeover hides
-- them. Settings are written a frame later: SetMany re-applies the module.
local function Capture()
    captureWait = false
    local config = M.config
    local values
    -- Positions are read only on the first run and the full reset.
    if type(config) ~= "table" or config.captured ~= true or (tonumber(config.defaultsVersion) or 0) < 1 then
        values = C.Native.Capture()
    end
    if Outdated(config) then values = ResetDefaults(values or {}, config) end
    if values then
        pendingCapture = values
        C_Timer.After(0, PersistCapture)
    end
    C.Native.Apply()
end

-- Activation: Blizzard's layout is read before the takeover touches its
-- bars; on a fresh login the capture waits for Blizzard's data.
function Settings.BeginCapture(config)
    if captureConfig == config then return CheckSeed(config) end
    captureConfig = config
    seededKey, seededLists, seededSpells, seedPending = nil, nil, nil, nil
    captureWait, pendingCapture = false, nil
    if config.captured ~= true or Outdated(config) then
        if C.Catalog.Ready() then
            Capture()
        else
            captureWait = true
        end
    end
end
function Settings.CaptureWaiting() return captureWait end
-- A waiting capture runs once Blizzard's data is in, never under lockdown.
function Settings.CaptureWhenReady(locked)
    if captureWait and C.Catalog.Ready() and not locked then Capture() end
end
-- Combat end: a waiting capture, and settings combat kept from being written.
function Settings.CaptureAfterCombat()
    if captureWait and C.Catalog.Ready() then Capture() end
    if pendingCapture then PersistCapture() end
end
function Settings.ForgetCapture()
    captureConfig = nil
    seededKey, seededLists, seededSpells, seedPending = nil, nil, nil, nil
    captureWait, pendingCapture = false, nil
end
