local _, P = ...
-- The registry owns scopes and bar ids. Geometry stays with the preview, switches with the list.
local places = { "places", "bagBadge" }
local homes = {
    { key = "places", label = "Places", sub = "What the bar shows, and where", parts = places,
      sections = { "+Data", "Size and place", "Colors", "Bag medallion", "Layout" } },
    { key = "bar", label = "Whole bar", sub = "Length, height, place", parts = { "bar", "anchor" }, switch = "bar",
      sections = { "+Size and place", "+Style" } },
    { key = "visibility", label = "When shown", sub = "Combat, city, group, mouseover", parts = { "visibility" }, value = "bar*Visibility",
      sections = { "+Visibility", "Hide when" } },
    { key = "background", sharedScope = "allBars", label = "Background", sub = "Texture, opacity, fade", parts = { "background" }, switch = "background",
      sections = { "+Texture and color", "Fade" } },
    { key = "border", sharedScope = "allBars", label = "Border", sub = "Color, thickness", parts = { "border" }, switch = "border",
      sections = { "+Color and thickness" } },
    { key = "accent", sharedScope = "allBars", label = "Accent line", sub = "Top or bottom", parts = { "accent" }, switch = "accent",
      sections = { "+Color and position" } },
    { key = "separators", sharedScope = "allBars", label = "Dividers", sub = "Between the places", parts = { "separators" }, switch = "separators",
      sections = { "+Color and thickness" } },
    { key = "text", sharedScope = "allBars", label = "Text", sub = "Font, size, alignment", parts = { "text" }, sections = { "+Font", "Shadow", "Colors" } },
    { key = "labels", sharedScope = "allBars", label = "Labels", sub = "FPS, Gold, Armor in front", parts = { "labels" }, switch = "labels",
      sections = { "+Names and units" } },
    { key = "icons", sharedScope = "allBars", label = "Icons", sub = "In front of the value", parts = { "icons" }, switch = "icons",
      sections = { "+Source icons" } },
    { key = "dataOptions", label = "Data options", sub = "Clock, warnings, gold", parts = { "dataOptions" },
      sections = { "Clock", "Warnings", "Coordinates", "Item level", "Audio volume", "Hearthstone", "Crests", "Gold", "Supplies" } },
    { key = "minimized", label = "Minimized windows", parts = { "minimized" }, switch = "minimized", sections = { "+Position" } },
}

local rules = {
    bar = { ["Size and place"] = "bar*Name bar*Vertical bar*FullScreen", Style = "bar*StyleOverride look customColors uiShape" },
    anchor = { ["Size and place"] = "bar*Point bar*Dock bar*MinimapDock" },
    places = { Layout = "bar*Layout padding gap" },
    bagBadge = { ["Bag medallion"] = "bagBadge" },
    visibility = {
        Visibility = "bar*Visibility bar*LoadCondShowWhenInjured",
        ["Hide when"] = "bar*LoadCondHideInHousing bar*LoadCondHideInCombat bar*LoadCondHideInGroup bar*LoadCondHideInInstance"
            .. " bar*LoadCondHideInVehicle bar*LoadCondHideMounted bar*LoadCondHideNoTarget bar*LoadCondHideOutOfCombat"
            .. " bar*LoadCondHideOutOfCombatNoTarget bar*LoadCondHideResting bar*LoadCondHideSolo bar*LoadCondHideStealthed",
    },
    background = { ["Texture and color"] = "backgroundTexture backgroundClassColor backgroundColor backgroundOpacity",
        Fade = "backgroundGradient surfaceGradient surfaceDirection backgroundFadeColor" },
    border = { ["Color and thickness"] = "borderClassColor borderColor borderSize" },
    accent = { ["Color and position"] = "accentClassColor accentColor accentPosition" },
    separators = { ["Color and thickness"] = "separatorClassColor separatorColor separatorSize separatorLength" },
    text = { Font = "font textOutline fontRendering textAlign", Shadow = "fontShadow fontShadowDistance fontShadowOpacity",
        Colors = "valueColor valueClassColor warningColor colorMemoryUnit memoryUnitColor" },
    labels = { ["Names and units"] = "labelColon clockLabel labelColor fpsAccent performanceLabels bagsPercent" },
    dataOptions = { Clock = "clockSource clock24Hour clockSeconds", Warnings = "durabilityWarning bagSpaceWarning fpsWarning latencyWarning",
        Coordinates = "coordinateDecimals", ["Item level"] = "itemLevelEquipped itemLevelDecimals", ["Audio volume"] = "audioChannel",
        Hearthstone = "hearthItems randomHearth", Crests = "crestMode crestCurrencyIDs crestCurrencies crestSeparator",
        Gold = "trackAltGold showTokenPrice", Supplies = "suppliesLearn ammoWarning suppliesItems" },
    minimized = { Position = "minimizedWindowsPoint" },
}

-- Match the style twins produced by Registry.Expand. A shared-style bar has none of these records.
local styles = {}
for _, key in ipairs(P.Suite.DataTextStyleKeys) do styles[key] = P.Suite.DataTextBarStyleKey("*", key) end
for _, sections in pairs(rules) do
    for name, keys in pairs(sections) do
        for key in keys:gmatch("%S+") do
            if styles[key] then sections[name] = sections[name] .. " " .. styles[key] end
        end
    end
end
for slot = 1, P.Suite.DataTextSlotLimit do
    local part, key = "place" .. slot, "bar*Slot" .. slot
    places[#places + 1] = part
    local function Keys(suffixes) return (suffixes:gsub("%w+", key .. "%0")) end
    rules[part] = {
        Data = key .. " " .. Keys("LabelMode Broker Currency Stat MenuLabel MenuSound"),
        ["Size and place"] = Keys("MaxWidth Placement Padding"),
        Colors = Keys("TextColorMode LabelColor ValueColor Alpha Background IconColor"),
    }
end
P.DataTextsHomesData = { homes = homes, rules = rules }
