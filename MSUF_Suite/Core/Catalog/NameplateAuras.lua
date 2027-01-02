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
B.AddTextStyle(function(rule) rules[#rules + 1] = rule end, "auraText", nil, false)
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
    nativeAnchor = Proto(B.Choice("", "", 1, PointLabels("Blizzard")), "Anchor"),
    nativeGrowth = Proto(B.Choice("", "", 1, Model.Growth), "Growth"),
    nativePerRow = Proto(B.Tooltip(B.Number("", "", 0, 0, 12), "0 = automatic."), "Icons per row"),
    nativePair = Proto(B.Tooltip(B.Number("", "", 0, 0, 2), "0 = automatic."), "Icons per row"),
    nativeGap = Proto(B.Number("", "", 0, 0, 20), "Icon spacing"),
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

local CLICKTHROUGH_FMT = NS.Text("%s: %s")
local CLICKTHROUGH_LABEL = NS.Text("Let clicks pass through nameplate auras")
local LIST_FMT = NS.Text("%s aura IDs (%s)")
local PROTO_METAS = {}

local function BindProto(proto, labelFmt, enableRole, reqRole, clientLabel)
    local translated = labelFmt and NS.Text(labelFmt) or nil
    local mt = B.ContextMeta(proto, "_c", {
        array = true, section = "prefix", sectionTitle = "name",
        labelFmt = translated,
        labelPairFmt = not translated and (clientLabel and LIST_FMT or CLICKTHROUGH_FMT) or nil,
        labelArg = not translated and (clientLabel or CLICKTHROUGH_LABEL) or nil,
        enableKey = enableRole, requiresChoice = reqRole,
    })
    PROTO_METAS[proto] = mt
    return mt
end

local function Make(proto, key, ctx, default)
    return B.ContextRule(PROTO_METAS[proto], key, ctx, default)
end

BindProto(P.clickthrough, nil, "visible")
BindProto(P.nativeScale, "%s icon size (%%)")
BindProto(P.nativeLayer, "%s layer")
BindProto(P.nativeAlpha, "%s opacity (%%)")
BindProto(P.nativeAnchor, "%s anchor")
BindProto(P.nativeGrowth, "%s growth direction")
BindProto(P.nativePerRow, "%s icons per row")
BindProto(P.nativePair, "%s icons per row")
BindProto(P.nativeGap, "%s icon spacing")
BindProto(P.visible, "%s enabled")
BindProto(P.name, "%s container name", "visible")
BindProto(P.auraType, "%s aura type", "visible")
BindProto(P.display, "%s display", "visible")
BindProto(P.source, "%s tracked DoT selection", "visible")
BindProto(P.hideDup, "%s hide duplicate auras", "visible")
BindProto(P.missing, "%s missing auras faded", "visible", "fixed")
BindProto(P.missingAlpha, "%s placeholder opacity (%%)", "missing", "fixed")
BindProto(P.anchor, "%s anchor", "visible")
BindProto(P.growth, "%s growth direction", "visible")
BindProto(P.maxIcons, "%s maximum icons", "visible")
BindProto(P.size, "%s icon size", "visible")
BindProto(P.heightPct, "%s icon height (%%)", "visible")
BindProto(P.perRow, "%s icons per row", "visible")
BindProto(P.gap, "%s icon spacing", "visible")
BindProto(P.layer, "%s layer", "visible")
BindProto(P.offsetX, "%s X", "visible")
BindProto(P.offsetY, "%s Y", "visible")
BindProto(P.sort, "%s sorting", "visible", "flow")
BindProto(P.order, "%s sort order", "visible", "flow")
BindProto(P.onlyMine, "%s only my auras", "visible")
BindProto(P.hidePerm, "%s hide permanent auras", "visible")
BindProto(P.maxDur, "%s maximum duration (seconds)", "visible")
BindProto(P.iconSkin, "%s use MSUF icon skin", "visible")
BindProto(P.pandemic, "%s pandemic state", "visible")
BindProto(P.zoom, "%s icon zoom (%%)", "visible")
BindProto(P.alpha, "%s opacity (%%)", "visible")
BindProto(P.tooltip, "%s tooltip", "visible")
BindProto(P.padding, "%s lane spacing", "visible")
BindProto(P.dispel, "%s dispel-type border", "visible")
BindProto(P.stackText, "%s stack count", "visible")
BindProto(P.stackPoint, "%s stack anchor", "st")
BindProto(P.stackSize, "%s stack size", "st")
BindProto(P.timeText, "%s cooldown text", "visible")
BindProto(P.timeDec, "%s cooldown decimals below seconds", "tt")
BindProto(P.timePoint, "%s cooldown anchor", "tt")
BindProto(P.timeSize, "%s cooldown text size", "tt")
BindProto(P.stackX, "%s stack text X", "st")
BindProto(P.stackY, "%s stack text Y", "st")
BindProto(P.timeX, "%s cooldown text X", "tt")
BindProto(P.timeY, "%s cooldown text Y", "tt")
BindProto(P.swipe, "%s cooldown swipe", "visible")
BindProto(P.swipeDir, "%s swipe direction", "sw")
BindProto(P.durBar, "%s duration bar", "visible")
BindProto(P.durBarDisp, "%s duration bar display", "db")
BindProto(P.durBarH, "%s duration bar height", "db")
BindProto(P.durBarPos, "%s duration bar position", "db")
BindProto(P.durBarDir, "%s duration bar direction", "db")
BindProto(P.durBarCol, "%s duration bar color", "db")

local LIST_PROTOS = {}
for _, client in ipairs(Model.Clients) do
    local listProto = Derive(P.list, "")
    listProto.client = client.client
    BindProto(listProto, nil, "visible", nil, NS.Text(client.label))
    LIST_PROTOS[client.id] = listProto
end

local function SetupRules(scope, container, prefix, ctx)
    local dots = container.kind == "dots"
    local setup = { Make(P.visible, prefix .. "Visible", ctx) }
    if not dots then setup[#setup + 1] = Make(P.name, prefix .. "Name", ctx) end
    setup[#setup + 1] = Make(P.auraType, prefix .. "Type", ctx, scope.helpful and 1 or 2)
    setup[#setup + 1] = Make(P.display, prefix .. "Display", ctx, dots and 1 or 2)
    if dots and not scope.helpful then
        setup[#setup + 1] = Make(P.source, prefix .. "Source", ctx)
    end
    setup[#setup + 1] = Make(P.hideDup, prefix .. "HideDuplicates", ctx)
    setup[#setup + 1] = Make(P.missing, prefix .. "Missing", ctx, dots)
    setup[#setup + 1] = Make(P.missingAlpha, prefix .. "MissingAlpha", ctx)
    return setup
end

local function LayoutRules(container, prefix, ctx)
    return {
        Make(P.anchor, prefix .. "Anchor", ctx, container.anchor or 2),
        Make(P.growth, prefix .. "Growth", ctx, container.growth or 1),
        Make(P.maxIcons, prefix .. "Max", ctx),
        Make(P.size, prefix .. "Size", ctx),
        Make(P.heightPct, prefix .. "HeightPercent", ctx),
        Make(P.perRow, prefix .. "PerRow", ctx),
        Make(P.gap, prefix .. "Gap", ctx),
        Make(P.layer, prefix .. "Layer", ctx),
        Make(P.offsetX, prefix .. "OffsetX", ctx),
        Make(P.offsetY, prefix .. "OffsetY", ctx, container.y),
    }
end

local function BehaviorRules(container, prefix, ctx)
    return {
        Make(P.sort, prefix .. "Sort", ctx),
        Make(P.order, prefix .. "Order", ctx),
        Make(P.onlyMine, prefix .. "OnlyMine", ctx, container.kind == "dots"),
        Make(P.hidePerm, prefix .. "HidePermanent", ctx),
        Make(P.maxDur, prefix .. "MaxDuration", ctx),
    }
end

local function StyleRules(prefix, ctx)
    return {
        Make(P.iconSkin, prefix .. "IconSkin", ctx),
        Make(P.pandemic, prefix .. "Pandemic", ctx),
        Make(P.zoom, prefix .. "Zoom", ctx),
        Make(P.alpha, prefix .. "Alpha", ctx),
        Make(P.tooltip, prefix .. "Tooltip", ctx),
        Make(P.clickthrough, prefix .. "Clickthrough", ctx),
        Make(P.padding, prefix .. "Padding", ctx),
        Make(P.dispel, prefix .. "Dispel", ctx),
        Make(P.stackText, ctx.st, ctx),
        Make(P.stackPoint, prefix .. "StackPoint", ctx),
        Make(P.stackSize, prefix .. "StackSize", ctx),
        Make(P.timeText, ctx.tt, ctx),
        Make(P.timeDec, prefix .. "TimeDecimals", ctx),
        Make(P.timePoint, prefix .. "TimePoint", ctx),
        Make(P.timeSize, prefix .. "TimeSize", ctx),
        Make(P.stackX, prefix .. "StackX", ctx),
        Make(P.stackY, prefix .. "StackY", ctx),
        Make(P.timeX, prefix .. "TimeX", ctx),
        Make(P.timeY, prefix .. "TimeY", ctx),
        Make(P.swipe, ctx.sw, ctx),
        Make(P.swipeDir, prefix .. "SwipeDirection", ctx),
        Make(P.durBar, ctx.db, ctx),
        Make(P.durBarDisp, prefix .. "DurationBarDisplay", ctx),
        Make(P.durBarH, prefix .. "DurationBarHeight", ctx),
        Make(P.durBarPos, prefix .. "DurationBarPosition", ctx),
        Make(P.durBarDir, prefix .. "DurationBarDirection", ctx),
        Make(P.durBarCol, prefix .. "DurationBarColor", ctx),
    }
end

-- One list per client (NameplateAuraDisplay.lua): only this client's list
-- has a control, both travel with the profile.
local function ListRules(scope, container, ctx)
    local lists = {}
    for _, client in ipairs(Model.Clients) do
        lists[#lists + 1] = Make(LIST_PROTOS[client.id], Model.ListKey(scope, container, client.id), ctx)
    end
    return lists
end

-- The rows of every plate type are declared here under their stored keys (NameplateKinds.lua), so the catalog
-- clone step skips them. A plate type only gets the Blizzard rows it has a visibility switch for.
local SCOPE_NAME_FMT = NS.Text("%s: %s")
for _, scope in ipairs(Model.Scopes) do
    local scopeName = NS.Text(scope.label)
    for _, row in ipairs(Model.NativeRows) do
        if #Model.VisibilityKeys(scope, row) > 0 then
            local prefix = Model.Prefix(scope, row)
            local name = SCOPE_NAME_FMT:format(scopeName, NS.Text(row.label))
            local ctx = { prefix = prefix, name = name }
            local clickthrough = Make(P.clickthrough, prefix .. "Clickthrough", ctx)
            B.Section(id, prefix, name, {
                Make(P.nativeAnchor, prefix .. "Anchor", ctx),
                Make(P.nativeGrowth, prefix .. "Growth", ctx, row.key == "buff" and 2 or 1),
                Make(row.key == "debuff" and P.nativePerRow or P.nativePair, prefix .. "PerRow", ctx),
                Make(P.nativeGap, prefix .. "Gap", ctx),
                Make(P.nativeScale, prefix .. "Scale", ctx),
                Make(P.nativeLayer, prefix .. "Layer", ctx),
                Make(P.nativeAlpha, prefix .. "Alpha", ctx),
                clickthrough,
            })
            spec.look.visualKeys[clickthrough.key] = true
            for _, preset in pairs(spec.look.presets) do preset[clickthrough.key] = clickthrough.default end
        end
    end
    for _, container in ipairs(Model.Containers) do
        local prefix = Model.Prefix(scope, container)
        local name = SCOPE_NAME_FMT:format(scopeName, NS.Text(container.label))
        local dispKey = prefix .. "Display"
        local ctx = {
            prefix = prefix, name = name,
            visible = prefix .. "Visible", missing = prefix .. "Missing",
            st = prefix .. "StackText", tt = prefix .. "TimeText",
            sw = prefix .. "Swipe", db = prefix .. "DurationBar",
            fixed = { key = dispKey, values = FIXED_VALUES },
            flow = { key = dispKey, values = FLOW_VALUES },
        }
        for _, list in ipairs({ SetupRules(scope, container, prefix, ctx), LayoutRules(container, prefix, ctx),
            BehaviorRules(container, prefix, ctx), StyleRules(prefix, ctx), ListRules(scope, container, ctx) }) do
            B.Section(id, prefix, name, list)
        end
        if container.kind == "dots" and not scope.helpful then
            local sunder = B.Tooltip(B.Bool(Model.Own(scope, "auraSunder"), "Show Sunder Armor stacks on WoW Forever", false),
                "Counts Sunder Armor from any player in a fixed slot.")
            sunder.client = "forever"
            sunder.enableKey = ctx.visible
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
    end
end
spec.rules.auraPandemicColor.enableKey = "auraPandemicHighlight"
spec.rules.auraSwipeAlpha.enableKey = "auraSwipe"
for _, prefix in ipairs({ "auraTime", "auraStack" }) do
    for _, suffix in ipairs({ "Size", "Color", "Point", "X", "Y" }) do
        spec.rules[prefix .. suffix].enableKey = prefix .. "Text"
    end
end
