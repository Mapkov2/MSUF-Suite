local _, NS = ...
local B, Model = NS.CatalogBuild.ForAddon("MSUF_Suite_Nameplates"), NS.NameplateAuraDisplay
local id, spec = "nameplates", NS.SuiteCatalog.nameplates
local POSITION_LIMIT = 2048
local rules = {
    B.Font("auraFont", "Aura font"),
    B.Choice("auraTextOutline", "Aura text outline", 2, { "None", "Outline", "Thick outline" }),
    B.Bool("auraTimeText", "Show aura countdown", true),
    B.Number("auraTimeSize", "Aura countdown size", 11, 6, 36),
    B.Color("auraTimeColor", "Aura countdown color", "ffffff"),
    B.Choice("auraTimePoint", "Aura countdown position", 5, NS.AnchorLabels),
    B.Number("auraTimeX", "Aura countdown X", 0, -50, 50),
    B.Number("auraTimeY", "Aura countdown Y", 0, -50, 50),
    B.Bool("auraStackText", "Show aura stacks", true),
    B.Number("auraStackSize", "Aura stack size", 11, 6, 36),
    B.Color("auraStackColor", "Aura stack color", "ffffff"),
    B.Choice("auraStackPoint", "Aura stack position", 9, NS.AnchorLabels),
    B.Number("auraStackX", "Aura stack X", -1, -50, 50),
    B.Number("auraStackY", "Aura stack Y", 1, -50, 50),
    B.Bool("auraSwipe", "Show aura cooldown swipe", true),
    B.Number("auraSwipeAlpha", "Aura cooldown swipe opacity (%)", 100, 0, 100, 5),
    B.Bool("auraDispelHighlight", "Highlight aura dispel types", true),
    B.Bool("auraEnrageHighlight", "Highlight enrage auras", true),
    B.Bool("auraPandemicHighlight", "Highlight aura pandemic window", false),
    B.Color("auraPandemicColor", "Aura pandemic color", "ff7026"),
    B.Number("auraHighlightSize", "Aura highlight thickness", 2, 1, 5),
}
-- Declared once under the names they had before the plate types split; Catalog/NameplateKinds.lua gives each
-- plate type its own copy with the same label, range and default.
B.Section(id, "auraDisplay", "Shared aura appearance", rules)
local emphasisLabels = { "Enlarge these spells", "Glow for these spells", "Pandemic glow for these spells" }
local emphasis = {}
local emphasisHelp = "Spell IDs separated by commas, from your tracked aura rows."
for index, entry in ipairs(NS.NameplateAuraEmphasis.flags) do
    for _, client in ipairs(Model.Clients) do
        local rule = B.Tooltip(B.String(entry.key .. client.id, emphasisLabels[index], "", Model.LIST_BYTES), emphasisHelp)
        rule.hidden = client.id ~= Model.Client
        emphasis[#emphasis + 1] = rule
    end
end
B.Section(id, "auraSpellEmphasis", "Tracked spell emphasis", emphasis)

-- A rule of one container. short: the label inside the container's own
-- workspace, where the Container bar already names it; the full label names
-- the container for search and resets.
local Derive = B.Derive
-- The first choice follows the shared position of the Aura stacks or Aura countdown part.
local function PointLabels(inherit)
    local labels = { inherit }
    for _, label in ipairs(NS.AnchorLabels) do labels[#labels + 1] = label end
    return labels
end
local STACK_POINTS, TIME_POINTS = PointLabels("Same as aura stacks"), PointLabels("Same as aura countdown")
local SWIPE_DIRECTIONS = { "Reversed", "Normal" }
local BAR_DISPLAYS = { "Icon and bar", "Bar only" }
local BAR_POSITIONS = { "Bottom", "Top" }
local BAR_DIRECTIONS = { "Remaining time", "Elapsed time" }
local FIXED_VALUES, FLOW_VALUES = { [1] = true }, { [2] = true }

local function Proto(rule, short, extra)
    rule.short = short
    if extra then
        for field, value in pairs(extra) do rule[field] = value end
    end
    return rule
end

local P = {
    clickthrough = Proto(B.Choice("", "", 1, Model.ClickthroughChoices), "Let clicks pass through nameplate auras"),
    nativeScale = Proto(B.Number("", "", 100, 50, 200, 5), "Icon size (%)"),
    nativeLayer = Proto(B.Number("", "", 0, 0, 30), "Layer"),
    nativeAlpha = Proto(B.Number("", "", 100, 10, 100, 5), "Opacity (%)"),
    visible = Proto(B.Bool("", "", false), "Enabled"),
    name = Proto(B.String("", "", "", 24), "Container name"),
    auraType = Proto(B.Choice("", "", 1, Model.Types), "Aura type"),
    display = Proto(B.Tooltip(B.Choice("", "", 2, Model.Displays),
        "Fixed keeps one slot per tracked aura; Flow packs only the active ones."), "Display"),
    source = Proto(B.Choice("", "", 1, Model.Sources), "Tracked DoT selection"),
    hideDup = Proto(B.Tooltip(B.Bool("", "", false), "Both icons may stay when aura data is protected."),
        "Hide duplicate auras"),
    missing = Proto(B.Bool("", "", false), "Show missing auras faded"),
    missingAlpha = Proto(B.Number("", "", 25, 5, 80, 5), "Placeholder opacity"),
    anchor = Proto(B.Choice("", "", 2, NS.AnchorLabels), "Anchor"),
    growth = Proto(B.Choice("", "", 1, Model.Growth), "Growth"),
    maxIcons = Proto(B.Number("", "", 8, 1, Model.MAX_ICONS), "Maximum icons"),
    size = Proto(B.Number("", "", 24, 10, 80), "Icon size"),
    heightPct = Proto(B.Number("", "", 100, 25, 200, 5), "Icon height (%)"),
    perRow = Proto(B.Number("", "", 8, 1, 40), "Icons per row"),
    gap = Proto(B.Number("", "", 2, 0, 20), "Icon spacing"),
    layer = Proto(B.Number("", "", 5, 0, 30), "Layer"),
    offsetX = B.Number("", "", 0, -POSITION_LIMIT, POSITION_LIMIT),
    offsetY = B.Number("", "", 0, -POSITION_LIMIT, POSITION_LIMIT),
    sort = Proto(B.Choice("", "", 1, Model.Sorts), "Sort by"),
    order = Proto(B.Choice("", "", 1, Model.Orders), "Order"),
    onlyMine = Proto(B.Bool("", "", false), "Only mine"),
    hidePerm = Proto(B.Bool("", "", false), "Hide permanent"),
    maxDur = Proto(B.Tooltip(B.Number("", "", 0, 0, 180, 5), "0 shows every duration."), "Maximum duration (seconds)"),
    iconSkin = Proto(B.Tooltip(B.Bool("", "", false),
        "Uses the default rectangular Icon Skin from MSUF when available."), "Use MSUF icon skin"),
    pandemic = Proto(B.Bool("", "", true), "Show pandemic state"),
    zoom = Proto(B.Number("", "", 100, 100, 200, 5), "Icon zoom (%)"),
    alpha = Proto(B.Number("", "", 100, 10, 100, 5), "Opacity (%)"),
    tooltip = Proto(B.Bool("", "", true), "Tooltip"),
    padding = Proto(B.Number("", "", 0, 0, 16), "Lane spacing"),
    dispel = Proto(B.Bool("", "", true), "Dispel type border"),
    stackText = Proto(B.Bool("", "", true), "Stack count"),
    stackPoint = Proto(B.Choice("", "", 1, STACK_POINTS), "Stack anchor"),
    stackSize = Proto(B.Tooltip(B.Number("", "", 0, 0, 36), "0 uses the global aura stack size."), "Stack size"),
    timeText = Proto(B.Bool("", "", true), "Cooldown text"),
    timeDec = Proto(B.Tooltip(B.Number("", "", 0, 0, 30), "0 keeps the standard countdown."), "Decimals below (seconds)"),
    timePoint = Proto(B.Choice("", "", 1, TIME_POINTS), "Cooldown anchor"),
    timeSize = Proto(B.Tooltip(B.Number("", "", 0, 0, 36), "0 uses the global aura countdown size."), "Cooldown text size"),
    stackX = Proto(B.Number("", "", 0, -50, 50), "Stack X"),
    stackY = Proto(B.Number("", "", 0, -50, 50), "Stack Y"),
    timeX = Proto(B.Number("", "", 0, -50, 50), "Cooldown X"),
    timeY = Proto(B.Number("", "", 0, -50, 50), "Cooldown Y"),
    swipe = Proto(B.Bool("", "", true), "Cooldown swipe"),
    swipeDir = Proto(B.Choice("", "", 1, SWIPE_DIRECTIONS), "Swipe direction"),
    durBar = Proto(B.Bool("", "", false), "Duration bar"),
    durBarDisp = Proto(B.Choice("", "", 1, BAR_DISPLAYS), "Bar display"),
    durBarH = Proto(B.Number("", "", 2, 1, 16), "Bar height"),
    durBarPos = Proto(B.Choice("", "", 1, BAR_POSITIONS), "Bar position"),
    durBarDir = Proto(B.Choice("", "", 1, BAR_DIRECTIONS), "Bar direction"),
    durBarCol = Proto(B.Color("", "", "b180e0"), "Duration bar color"),
    list = Proto(B.String("", "", "", Model.LIST_BYTES), nil, { hidden = true, ids = true }),
}

local function Make(proto, key, label, default, enableKey, requiresChoice)
    local rule = Derive(proto, key, default)
    rule.label = label
    if enableKey then rule.enableKey = enableKey end
    if requiresChoice then rule.requiresChoice = requiresChoice end
    return rule
end

local function ClickthroughRule(prefix, name)
    return Make(P.clickthrough, prefix .. "Clickthrough",
        NS.Text("%s: %s"):format(name, NS.Text("Let clicks pass through nameplate auras")))
end

local function SetupRules(scope, container, prefix, L)
    local dots = container.kind == "dots"
    local fixed = { key = prefix .. "Display", values = FIXED_VALUES }
    local setup = { Make(P.visible, prefix .. "Visible", L("%s enabled")) }
    if not dots then setup[#setup + 1] = Make(P.name, prefix .. "Name", L("%s container name")) end
    setup[#setup + 1] = Make(P.auraType, prefix .. "Type", L("%s aura type"), scope.helpful and 1 or 2)
    setup[#setup + 1] = Make(P.display, prefix .. "Display", L("%s display"), dots and 1 or 2)
    if dots and not scope.helpful then
        setup[#setup + 1] = Make(P.source, prefix .. "Source", L("%s tracked DoT selection"))
    end
    setup[#setup + 1] = Make(P.hideDup, prefix .. "HideDuplicates", L("%s hide duplicate auras"), nil, prefix .. "Visible")
    setup[#setup + 1] = Make(P.missing, prefix .. "Missing", L("%s missing auras faded"), dots, nil, fixed)
    setup[#setup + 1] = Make(P.missingAlpha, prefix .. "MissingAlpha", L("%s placeholder opacity (%%)"), nil,
        prefix .. "Missing", fixed)
    return setup
end

local function LayoutRules(container, prefix, L)
    return {
        Make(P.anchor, prefix .. "Anchor", L("%s anchor"), container.anchor or 2),
        Make(P.growth, prefix .. "Growth", L("%s growth direction"), container.growth or 1),
        Make(P.maxIcons, prefix .. "Max", L("%s maximum icons")),
        Make(P.size, prefix .. "Size", L("%s icon size")),
        Make(P.heightPct, prefix .. "HeightPercent", L("%s icon height (%%)")),
        Make(P.perRow, prefix .. "PerRow", L("%s icons per row")),
        Make(P.gap, prefix .. "Gap", L("%s icon spacing")),
        Make(P.layer, prefix .. "Layer", L("%s layer")),
        Make(P.offsetX, prefix .. "OffsetX", L("%s X")),
        Make(P.offsetY, prefix .. "OffsetY", L("%s Y"), container.y),
    }
end

local function BehaviorRules(container, prefix, L)
    local flow = { key = prefix .. "Display", values = FLOW_VALUES }
    return {
        Make(P.sort, prefix .. "Sort", L("%s sorting"), nil, nil, flow),
        Make(P.order, prefix .. "Order", L("%s sort order"), nil, nil, flow),
        Make(P.onlyMine, prefix .. "OnlyMine", L("%s only my auras"), container.kind == "dots"),
        Make(P.hidePerm, prefix .. "HidePermanent", L("%s hide permanent auras")),
        Make(P.maxDur, prefix .. "MaxDuration", L("%s maximum duration (seconds)")),
    }
end

local function StyleRules(prefix, L, name)
    local st, tt, sw, db = prefix .. "StackText", prefix .. "TimeText", prefix .. "Swipe", prefix .. "DurationBar"
    return {
        Make(P.iconSkin, prefix .. "IconSkin", L("%s use MSUF icon skin")),
        Make(P.pandemic, prefix .. "Pandemic", L("%s pandemic state")),
        Make(P.zoom, prefix .. "Zoom", L("%s icon zoom (%%)")),
        Make(P.alpha, prefix .. "Alpha", L("%s opacity (%%)")),
        Make(P.tooltip, prefix .. "Tooltip", L("%s tooltip")),
        ClickthroughRule(prefix, name),
        Make(P.padding, prefix .. "Padding", L("%s lane spacing")),
        Make(P.dispel, prefix .. "Dispel", L("%s dispel-type border")),
        Make(P.stackText, st, L("%s stack count")),
        Make(P.stackPoint, prefix .. "StackPoint", L("%s stack anchor"), nil, st),
        Make(P.stackSize, prefix .. "StackSize", L("%s stack size"), nil, st),
        Make(P.timeText, tt, L("%s cooldown text")),
        Make(P.timeDec, prefix .. "TimeDecimals", L("%s cooldown decimals below seconds"), nil, tt),
        Make(P.timePoint, prefix .. "TimePoint", L("%s cooldown anchor"), nil, tt),
        Make(P.timeSize, prefix .. "TimeSize", L("%s cooldown text size"), nil, tt),
        Make(P.stackX, prefix .. "StackX", L("%s stack text X"), nil, st),
        Make(P.stackY, prefix .. "StackY", L("%s stack text Y"), nil, st),
        Make(P.timeX, prefix .. "TimeX", L("%s cooldown text X"), nil, tt),
        Make(P.timeY, prefix .. "TimeY", L("%s cooldown text Y"), nil, tt),
        Make(P.swipe, sw, L("%s cooldown swipe")),
        Make(P.swipeDir, prefix .. "SwipeDirection", L("%s swipe direction"), nil, sw),
        Make(P.durBar, db, L("%s duration bar")),
        Make(P.durBarDisp, prefix .. "DurationBarDisplay", L("%s duration bar display"), nil, db),
        Make(P.durBarH, prefix .. "DurationBarHeight", L("%s duration bar height"), nil, db),
        Make(P.durBarPos, prefix .. "DurationBarPosition", L("%s duration bar position"), nil, db),
        Make(P.durBarDir, prefix .. "DurationBarDirection", L("%s duration bar direction"), nil, db),
        Make(P.durBarCol, prefix .. "DurationBarColor", L("%s duration bar color"), nil, db),
    }
end

-- One list per client (NameplateAuraDisplay.lua): only this client's list
-- has a control, both travel with the profile.
local function ListRules(scope, container, name)
    local lists = {}
    for _, client in ipairs(Model.Clients) do
        local label = NS.Text("%s aura IDs (%s)"):format(name, NS.Text(client.label))
        local rule = Make(P.list, Model.ListKey(scope, container, client.id), label)
        rule.client = client.client
        lists[#lists + 1] = rule
    end
    return lists
end

-- The rows of every plate type are declared here under their stored keys (NameplateKinds.lua), so the catalog
-- clone step skips them. A plate type only gets the Blizzard rows it has a visibility switch for.
-- containers: each container's section, with its own switch (the rest of its settings follow it).
local containers = {}
for _, scope in ipairs(Model.Scopes) do
    for _, row in ipairs(Model.NativeRows) do
        if #Model.VisibilityKeys(scope, row) > 0 then
            local prefix = Model.Prefix(scope, row)
            local name = NS.Text("%s: %s"):format(NS.Text(scope.label), NS.Text(row.label))
            local clickthrough = ClickthroughRule(prefix, name)
            B.Section(id, prefix, name, {
                Make(P.nativeScale, prefix .. "Scale", NS.Text("%s icon size (%%)"):format(name)),
                Make(P.nativeLayer, prefix .. "Layer", NS.Text("%s layer"):format(name)),
                Make(P.nativeAlpha, prefix .. "Alpha", NS.Text("%s opacity (%%)"):format(name)),
                clickthrough,
            })
            spec.look.visualKeys[clickthrough.key] = true
            for _, preset in pairs(spec.look.presets) do preset[clickthrough.key] = clickthrough.default end
        end
    end
    for _, container in ipairs(Model.Containers) do
        local prefix = Model.Prefix(scope, container)
        local name = NS.Text("%s: %s"):format(NS.Text(scope.label), NS.Text(container.label))
        local function L(format) return NS.Text(format):format(name) end
        containers[prefix] = prefix .. "Visible"
        for _, list in ipairs({ SetupRules(scope, container, prefix, L), LayoutRules(container, prefix, L),
            BehaviorRules(container, prefix, L), StyleRules(prefix, L, name), ListRules(scope, container, name) }) do
            B.Section(id, prefix, name, list)
        end
        if container.kind == "dots" and not scope.helpful then
            local sunder = B.Tooltip(B.Bool(Model.Own(scope, "auraSunder"), "Show Sunder Armor stacks on WoW Forever", false),
                "Counts Sunder Armor from any player in a fixed slot.")
            sunder.client = "forever"
            B.Add(id, sunder, prefix, name)
        end
    end
end

-- The appearance belongs to the look; a container's content and placement are the player's own and survive a look
-- change.
for _, rule in ipairs(spec.controls) do
    if rule.section == "auraDisplay" then
        spec.look.visualKeys[rule.key] = true
        for _, preset in pairs(spec.look.presets) do preset[rule.key] = rule.default end
    elseif containers[rule.section] and not rule.enableKey and rule.key ~= containers[rule.section] then
        rule.enableKey = containers[rule.section]
    end
end
spec.rules.auraPandemicColor.enableKey = "auraPandemicHighlight"
spec.rules.auraSwipeAlpha.enableKey = "auraSwipe"
