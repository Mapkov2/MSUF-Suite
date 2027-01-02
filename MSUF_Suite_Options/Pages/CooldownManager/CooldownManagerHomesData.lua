local _, P = ...
-- The bar families use one template. Only the slots which own a suffix
-- participate. Relevance within a custom bar follows its current kind.
local CDM = P.Suite.CDM
local data = { homes = {}, rules = {}, byKey = {} }
P.CooldownManagerHomesData = data
local stores = { listsData = true, spellsData = true }
local function Home(key, label, sub, switch, groups, shared)
    local home = { key = key, label = label, sub = sub, parts = { key }, sections = {}, shared = shared }
    if switch then
        home.switch, home.toggle = key, switch
        table.insert(groups, 1, { "+Show", switch })
    end
    if key == "visibility" then home.value = "*_vis" end
    data.homes[#data.homes + 1] = home
    data.byKey[key] = home
    local rules = {}
    home.suffixes = {}
    data.rules[key] = rules
    for _, group in ipairs(groups) do
        local section = group.title and "+" .. group.title or group[1]
        home.sections[#home.sections + 1] = section
        local keys = {}
        local fields = group.fields or group[2]
        for name in fields:gmatch("%S+") do
            if not shared and not stores[name] then home.suffixes[#home.suffixes + 1] = name end
            keys[#keys + 1] = (shared or stores[name]) and name or "*_" .. name
        end
        rules[section:gsub("^%+", "")] = table.concat(keys, " ")
    end
end

Home("spells", "Spells", "Add, remove, order", nil, {
    { "+Spells", "listsData spellsData" },
    { "Bar contents", "shareContents" },
})
Home("rows", "Rows and size", "Icons per row, spacing, place", nil, {
    { "+Rows", "cooldownDuration perRow laterPerRow maxIcons spacing height laterSize" },
    { "Direction", "vertical grow align centerFirst overflow" },
    { "Attachment", "anchor anchorFrame side gap followCursor mouseX mouseY emptyX emptyY" },
    { "Bar settings", "name kind on" },
    { "Preview", "size x y" },
})
Home("visibility", "Visibility", "Target, mount, mouseover", nil, {
    { title = "Bar visibility", fields = "vis alpha oocAlpha" },
    { title = "Icon visibility", fields = "hideReady cooldownFixed hideOutOfStock hideNoCharges" },
    { "Hide when", "hideMounted hideVehicle hideResting hideSolo hideWorld hideFlying hideDead hideRaid hideParty hideNoTarget hideNoEnemy" },
    { "Fade", "hiddenAlpha fadeTime" },
    { "Mouse", "hoverShow tooltips" },
})
Home("icons", "Icons", "Shape, border, zoom", nil, {
    { "+Shape", "iconShape zoom showIconBorder digitsOnly" },
    { "Border", "border borderTexture borderColor borderClass masque" },
    { "Items", "itemQuality itemCountRest" },
    { "Layer", "strata layer" },
})
Home("cooldown", "Cooldown", "Swipe, gray, fading", nil, {
    { title = "Appearance", fields = "usableColor desat blackCooldown blackNoCharges" },
    { title = "Swipe", fields = "swipeAlpha swipeClass swipeColor edge" },
    { title = "Icon opacity", fields = "cdAlpha readyAlpha" },
    { "When ready", "bling readyPulse readyTrigger flashStyle flashTime flashColor" },
})
Home("glow", "Glow", "When ready, spell alert", nil, {
    { "+Glow", "procGlow readyGlow readyResources fullChargeGlow auraGlow" },
    { "Style", "glowStyle glowTint glowColor glowLines glowThickness glowSpeed" },
})
Home("range", "Range and mana", "Red when out of range", nil, {
    { "+Range and mana", "range rangeColor usable" },
})
Home("aura", "Buff on the icon", "Shows the running buff", "showAura", {
    { "+Buff on the icon", "auraSwipeColor" },
})
Home("charges", "Charges", "Number, swipe", "charges", {
    { "+Charges", "chargeSwipe chargeEdge barChargeSegments barChargeDim" },
})
Home("number", "Cooldown number", nil, "cdText", {
    { "+Countdown", "cdSize cdX cdY cdLayer textTop" },
})
Home("stacks", "Stacks", nil, "stackText", {
    { "+Stacks", "stackSize stackPos stackX stackY stackLayer" },
})
Home("keybind", "Keybind", nil, "keybind", {
    { "+Keybind", "keybindSize keybindPos keybindBadge" },
    { "Badge", "keybindBackground keybindBorder keybindPadding" },
})
Home("next", "Next spell", "Suggestion, interrupt", nil, {
    { "+Next spell", "assist kickMark" },
})
Home("buffs", "Buffs", "Missing buffs, fixed places", nil, {
    { "+Buffs", "showMissing keepSlots" },
})
Home("pandemic", "Refresh highlight", "Pandemic window", "pandemic", {
    { "+Pandemic window", "pandemicStyle pandemicColor pandemicSize" },
})
Home("timer", "Bar", "Texture, color, direction", nil, {
    { "+Bar", "barWidth barHeight barTexture barColor barClass barBgAlpha barFill fillAxis barSmooth barSpark" },
    { "Stacks on the bar", "barStacks barStackMax barStackEach barStackMarks barStackColorAt barStackColor "
        .. "barStackColorAt2 barStackColor2 barStackColorAt3 barStackColor3" },
})
Home("name", "Name", nil, "barName", {})
Home("time", "Time", nil, "barTime", {})
Home("icon", "Icon", nil, "barIcon", {
    { "+Icon", "barIconSide" },
})
-- The module's own switch is the page's big switch on All bars (Menu/ModuleSwitch.lua): General keeps the setting
-- without a row of its own (Record: noControl).
Home("general", "General", "Profiles, global cooldown", nil, {
    { "+General", "enabled raidEssentials specPositions showGCD pressFeedback potionStockIcon keybindStable" },
    { "Sounds", "soundChannel muteSounds" },
}, true)
local function DotHome(key, label, caption, toggle, groups)
    Home(key, label, caption, toggle, groups, true)
    data.byKey[key].dot = true
end
DotHome("multiDot", "Multi-DoT", "Your DoTs on several enemies", "multiDotEnabled", {
    { "+Tracked DoTs", "multiDotSpells multiDotThreshold multiDotLimit" },
    { "+Display", "multiDotStyle multiDotRefreshOnly multiDotSize multiDotLabels multiDotCounter" },
})
DotHome("dotAppearance", "Appearance", "Icons, bars and text", nil, {
    { "+Layout", "multiDotGap multiDotBarWidth multiDotLabelSize multiDotTimeSize" },
    { "+Colors", "multiDotBarColor multiDotBackground multiDotMissing" },
})
DotHome("dotAlerts", "Nameplates", "Timers and warnings", nil, {
    { "+Nameplates", "multiDotPlates multiDotLabelGlow multiDotSide" },
    { "+Timers", "multiDotWarning multiDotWarnColor multiDotPandemic multiDotRingColor" },
})
DotHome("dotLoad", "Load conditions", "World, dungeons and raids", nil, {
    { "+Load conditions", "multiDotWorld multiDotPractice multiDotDungeon multiDotRaid multiDotLow" },
})
DotHome("dotPosition", "Position", "Move the tracker", nil, {
    { "+Position", "multiDotX multiDotY" },
})
-- Its own home: hiding Blizzard's bars matters while the module is off (the off page keeps that switch, ModuleSwitch.lua).
Home("gameBars", "Blizzard's bars", "Their settings, hidden while off", nil, {
    { "+Game bars", "blizzard nativeCooldownVisibility:enabled" },
}, true)
Home("iconZoom", "Icon Zoom", "Global Scaling", nil, {
    { "+Icon Zoom", "globalScale globalZoom" },
    { "Border", "globalBorderTexture" },
    { "Shape", "uiShape" },
}, true)
local fonts = {
    { "+Font", "font fontOutline fontRendering" },
    { "Shadow", "fontShadow fontShadowOpacity fontShadowDistance" },
    { "Colors", "cdColor stackColor keybindColor" },
    { "Countdown warnings", "thresholdSeconds thresholdColor tenthsSeconds urgentSeconds urgentColor" },
}
for _, spec in ipairs(CDM.TEXT_STYLES) do
    if not spec.hidden then fonts[#fonts + 1] = { spec.title, spec.fields } end
end
Home("font", "Text and font", "Font, shadow, colors", nil, fonts, true)
Home("animation", "Animation", "Glows and pulses", nil, {
    { "+Glow", "animateNewIcons readyGlowCombat allGlowsCombat" },
    { "Ready pulse", "pulseCombat pulseSize pulseX pulseY pulseHold pulseMotion pulseName pulseCount" },
}, true)
Home("assisted", "Assisted icon", "Next spell, keybind", "assistIcon", {
    { "+Icon", "assistIconGCD assistIconSize assistIconAnchor assistIconVis assistIconAlpha assistIconBorder assistIconBorderTexture"
        .. " assistIconBorderColor assistIconZoom" },
    { "Keybind", "assistIconKeybind assistIconKeySize assistIconKeyPos" },
    { "Edit Mode", "assistIconX assistIconY" },
}, true)

-- Four catalog shapes: cooldown bars, buff icons, buff bars and custom.
-- Reuse each membership vector instead of expanding the same slots per row.
local function Family(bits, suffix, families)
    local keys = CDM.KEYS
    local builtin = suffix ~= "name" and suffix ~= "kind"
    local mask = builtin and ((keys.ess[suffix] and 1 or 0) + (keys.buf[suffix] and 2 or 0) + (keys.bar[suffix] and 4 or 0)) or 0
    if families[mask] then return families[mask] end
    local members = { byBit = {} }
    for _, slot in ipairs(CDM.SLOTS) do
        if (builtin or slot.custom) and keys[slot.key][suffix] then
            local bit = bits[slot.key]
            members[#members + 1], members[#members + 2] = slot.key, bit
            members.byBit[bit] = slot.key
        end
    end
    families[mask] = members
    return members
end

local geometry = { size = "size", x = "x", y = "y", stackX = "x", stackY = "y", cdX = "x", cdY = "y" }
local editors = {
    multiDotSpells = "multiDotSpells",
    bling = "ready", readyPulse = "ready", readyTrigger = "ready",
    flashStyle = "ready", flashTime = "ready",
    pulseX = "pulsePosition", pulseY = "pulsePosition",
    listsData = "spells", ["nativeCooldownVisibility:enabled"] = "native", assistIconX = "position", assistIconY = "position",
    on = "toggle", name = "special", kind = "special", anchor = "special", anchorFrame = "special", grow = "special",
    vertical = "special", fillAxis = "special", showIconBorder = "special", masque = "special", overflow = "special", barStackMarks = "special",
    blizzard = "special", thresholdSeconds = "special", tenthsSeconds = "special", iconShape = "special",
}
-- Keep old localized search terms while saved setting keys follow their new homes.
local oldLabels = {
    hiddenAlpha = "Opacity while hidden (%)", fadeTime = "Fade time (seconds)",
    alpha = "Layer and opacity", vis = "When shown",
}
local function Record(home, key, bits, bars, families)
    local suffix = key:match("^%*_(.+)")
    local name = suffix or key
    local scope = home.dot and bits.multiDot or suffix and Family(bits, suffix, families) or home.shared and bits.all or bars
    local item = { key, scope, home.key, editor = editors[name], geometry = geometry[name] }
    -- Each bar has its own local search entry. The sidebar indexes just one
    -- representative, so attach the former caption to the shared control.
    item.first = oldLabels[name]
    if name == "grow" then item.choices = { "New columns", "Right", "Left" } end
    if name == "hiddenAlpha" then
        item.choices = { "When a hide rule applies", "Hide completely", "Fade to opacity", "Target opacity (%)" }
    end
    if item.editor == "ready" then item.control = "readyEffects" end
    if item.editor == "pulsePosition" then item.control = "pulsePosition" end
    if name == home.toggle then item.presence = true end
    if key == "enabled" then item.noControl, item.control = true, "topBarSwitch"
    elseif name == "spellsData" then item.noControl = true end
    if name == "assistIconX" or name == "assistIconY" then item.control = "assistPosition" end
    return item
end

function data.Registry(bits, all)
    local rows, bars, families = {}, all - bits.all - bits.multiDot, {}
    for _, home in ipairs(data.homes) do
        local group = { "look" }
        local part = { home.key, home.label, "parts", home.dot and bits.multiDot or home.shared and bits.all or bars }
        rows[#rows + 1], rows[#rows + 2] = part, group
        for _, name in ipairs(home.sections) do
            local keys = data.rules[home.key][name:gsub("^%+", "")]
            for key in keys:gmatch("%S+") do
                group[#group + 1] = Record(home, key, bits, bars, families)
            end
        end
    end
    return rows
end
