local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_ActionBars")
local Number, Bool, Choice, Color = B.Number, B.Bool, B.Choice, B.Color

-- Twelve bars: ten action bars with suite-owned secure buttons, then the
-- stance and pet bars, which keep Blizzard's own buttons in suite headers.
NS.ActionBarTitles = {
    "Action bar 1", "Action bar 2", "Action bar 3", "Action bar 4", "Action bar 5",
    "Action bar 6", "Action bar 7", "Action bar 8", "Action bar 9", "Action bar 10",
    "Stance bar", "Pet bar",
}
local BAR_COUNT = #NS.ActionBarTitles
NS.ActionBarCount = BAR_COUNT
-- Native first slots shared by the runtime and preview. Bar 10 stores
-- independent actions, so page 10 stays available to form paging.
NS.ActionBarFirstSlots = { 1, 61, 49, 25, 37, 145, 157, 169, 13 }
NS.ActionBarCommands = { "ACTIONBUTTON", "MULTIACTIONBAR1BUTTON", "MULTIACTIONBAR2BUTTON", "MULTIACTIONBAR3BUTTON",
    "MULTIACTIONBAR4BUTTON", "MULTIACTIONBAR5BUTTON", "MULTIACTIONBAR6BUTTON", "MULTIACTIONBAR7BUTTON",
    "MSUFSUITE_BAR9_BUTTON", "MSUFSUITE_BAR10_BUTTON", "SHAPESHIFTBUTTON", "BONUSACTIONBUTTON" }

-- The named values of the bar choices (each is the saved index of the
-- choice's label list) and the bar numbers: bar 1 is Blizzard's main bar,
-- bars FIRST_NATIVE to LAST_NATIVE reuse Blizzard's own multibar buttons,
-- bars from FIRST_EXTRA on have no Blizzard counterpart bar, bars up to
-- LAST_ACTION have suite-owned buttons, then stance and pet.
local ENUM = {
    -- CUSTOM combines the per-bar conditions below (NS.ActionBarConditionBody).
    VISIBILITY = { ALWAYS = 1, COMBAT = 2, OUT_OF_COMBAT = 3, MOUSEOVER = 4, MOUSEOVER_OR_COMBAT = 5, NEVER = 6, CUSTOM = 7 },
    -- "Custom conditions": how the chosen conditions combine, and the
    -- choices of the combat, mount and target conditions.
    COMBINE = { ANY = 1, ALL = 2 },
    CONDITION = { IGNORE = 1, YES = 2, NO = 3 },
    TARGET_CONDITION = { IGNORE = 1, EXISTS = 2, NONE = 3, HOSTILE = 4, FRIENDLY = 5 },
    PROC_GLOW = { BLIZZARD = 1, PIXEL = 2, NONE = 3 },
    -- MSUF's icon shapes from ROUNDED on (MSUF 7.0; older hosts draw them
    -- square). STAR is left out: its ring is a silhouette that only works
    -- behind the icon, and the buttons draw their frame, hover, pressed and
    -- glow art above it.
    BUTTON_SHAPE = { SQUARE = 1, CIRCLE = 2, ROUNDED = 3, DIAMOND = 4, HEXAGON = 5, BLIZZARD = 6 },
    BUTTON_SHAPE_IDS = { "RECTANGLE", "CIRCLE", "ROUNDED", "DIAMOND", "HEXAGON", "BLIZZARD" },
    BORDER_ART = { PIXEL = 1, BLIZZARD = 2 },
    ASSIST_STYLE = { BLIZZARD = 1, RING = 2, FILL = 3, RING_AND_FILL = 4 },
    -- "Mouseover highlight" and "Pressed highlight".
    HIGHLIGHT = { BORDER = 1, FILL = 2, BLIZZARD = 3, NONE = 4 },
    ENDCAP = { NONE = 1, DIAMOND = 2, CHEVRONS = 3, BLIZZARD = 4, WAYFARER = 5 },
    PAGE_ARROW_SIDE = { LEFT = 1, RIGHT = 2 },
    -- "Show tooltips" per bar, and the side a spell flyout opens to.
    TOOLTIP = { ALWAYS = 1, OUT_OF_COMBAT = 2, NEVER = 3 },
    FLYOUT = { AUTOMATIC = 1, UP = 2, DOWN = 3, LEFT = 4, RIGHT = 5 },
    -- "First button corner": the corner button 1 sits in.
    START = { TOP_LEFT = 1, TOP_RIGHT = 2, BOTTOM_LEFT = 3, BOTTOM_RIGHT = 4 },
    LOOK = { MIDNIGHT_BLUE = 1, MIDNIGHT_DARK = 2, FOREVER = 3, CUSTOM = 4, CLEAN_MODERN = 5, CLASS_STYLE = 6 },
    BAR = { MAIN = 1, FIRST_NATIVE = 2, LAST_NATIVE = 8, FIRST_EXTRA = 9, INDEPENDENT = 10,
        LAST_ACTION = 10, STANCE = 11, PET = 12 },
}
NS.ActionBarEnum = ENUM

-- SharedMedia backdrops belong to bars. Flyouts use a single stroke or
-- the shape's own ring, and respect an explicitly disabled border.
function NS.ActionBarFlyoutBorder(config, style)
    if style.skin or config.borderSize == 0 then return 0, false end
    if style.mediaBorder then return 1, style.round end
    return style.border, style.round or config.borderArt == ENUM.BORDER_ART.BLIZZARD
end

-- A flat border overlays the full image. Masks and Blizzard frame art
-- instead surround an inset image. Keep the same aspect in the editor.
function NS.PlaceActionBarIcon(icon, button, width, height, zoom, border, framed)
    local inset = framed and border or 0
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
    local w, h = math.max(1, width - 2 * inset), math.max(1, height - 2 * inset)
    local x, y = zoom, zoom
    if w > h then
        y = .5 - (.5 - zoom) * h / w
    elseif h > w then
        x = .5 - (.5 - zoom) * w / h
    end
    icon:SetTexCoord(x, 1 - x, y, 1 - y)
end

-- The shapes the bars take from STYLE > Shapes, in the core so the options preview resolves them like the bars
-- (Decorations.lua AB.ButtonShape, Bars.lua AB.LayoutBar). The Button shape choice as MSUF's shape id: Square
-- takes the icon shape.
function NS.ActionBarButtonShape(choice, trial)
    return choice == ENUM.BUTTON_SHAPE.SQUARE and NS.ShapeArt.Follow("actionbars", trial) or ENUM.BUTTON_SHAPE_IDS[choice]
        or "RECTANGLE"
end
-- The panel geometry (Skin.GetWindowShape); nil: square.
function NS.ActionBarPanelShape(trial)
    local Shape, id = NS.Shape, "actionbars"
    local family = Shape.Family(id, trial)
    return NS.Skin.GetWindowShape(family, trial and Shape.Strength(family) or Shape.Size(id), Shape.Lean(id))
end
-- A bar background's shape for Skin.PaintBarFill (1 is square): a border keeps it square, a Square background
-- without one takes the panel.
function NS.ActionBarBackgroundShape(border, shape, trial)
    if border ~= 0 then return 1 end
    if (shape or 1) ~= 1 then return shape end
    return NS.ActionBarPanelShape(trial) or 1
end

-- Round independently as on the live bar. Overlapping rows must still advance one root pixel.
function NS.ActionBarButtonMetrics(size, gap, percent, pixel)
    local height = percent == 100 and size or size * percent / 100
    if pixel then
        size = math.floor(size / pixel + .5) * pixel
        gap = math.floor(gap / pixel + .5) * pixel
        height = percent == 100 and size or math.floor(height / pixel + .5) * pixel
    end
    local step = height + gap
    return size, gap, height, step > 0 and step or pixel or 1
end

-- Options can draw bars without the runtime. As in AB.Grid, return columns, rows and the clamped row limit.
function NS.ActionBarGrid(n, rows, vertical)
    n = math.max(1, math.floor(n))
    local r = math.min(math.max(math.floor(rows), 1), n)
    if vertical then return math.ceil(n / r), math.min(r, n), r end
    local per = math.ceil(n / r)
    return per, math.ceil(n / per), r
end
-- Fit only displaced bars. Keep valid positions fixed, including intentional
-- overlaps. Stack recovered rows or columns inward from the nearest edge.
function NS.FitActionBars(bars, sw, sh, gap)
    for i = 1, BAR_COUNT do
        local box = bars[i] and bars[i].screenBox
        if box and box.on then
            local point = box.point
            local rx = point:find("LEFT") and 0 or point:find("RIGHT") and 1 or .5
            local ry = point:find("BOTTOM") and 0 or point:find("TOP") and 1 or .5
            box.baseX, box.baseY = rx * (sw - box.w), ry * (sh - box.h)
            local x, y = box.baseX + box.x, box.baseY + box.y
            box.left = math.max(0, math.min(x, sw - box.w))
            box.bottom = math.max(0, math.min(y, sh - box.h))
            box.moved = box.left ~= x or box.bottom ~= y
        end
    end
    for i = 1, BAR_COUNT do
        local box = bars[i] and bars[i].screenBox
        if box and box.on and box.moved then
            local column = box.h > box.w
            local inward = column and box.left < sw / 2 or not column and box.bottom < sh / 2
            for pass = 1, BAR_COUNT do
                local blocked
                for j = 1, BAR_COUNT do
                    local other = bars[j] and bars[j].screenBox
                    if other and other.on and (j < i or not other.moved)
                        and box.left < other.left + other.w and other.left < box.left + box.w
                        and box.bottom < other.bottom + other.h and other.bottom < box.bottom + box.h then
                        if column then
                            local x = inward and other.left + other.w + gap or other.left - box.w - gap
                            if x >= 0 and x + box.w <= sw then box.left, blocked = x, true end
                        else
                            local y = inward and other.bottom + other.h + gap or other.bottom - box.h - gap
                            if y >= 0 and y + box.h <= sh then box.bottom, blocked = y, true end
                        end
                    end
                end
                if not blocked then break end
            end
        end
    end
end

-- Zero-based cells start at the top left. Right corners mirror columns, bottom corners mirror rows.
function NS.ActionBarCell(i, columns, rows, r, vertical, start)
    local col, row
    if vertical then
        row, col = i % r, math.floor(i / r)
    else
        col, row = i % columns, math.floor(i / columns)
    end
    local START = ENUM.START
    if start == START.TOP_RIGHT or start == START.BOTTOM_RIGHT then col = columns - 1 - col end
    if start == START.BOTTOM_LEFT or start == START.BOTTOM_RIGHT then row = rows - 1 - row end
    return col, row
end
local VISIBILITY, HIGHLIGHT, LOOK = ENUM.VISIBILITY, ENUM.HIGHLIGHT, ENUM.LOOK

function NS.PaintBlizzardActionBarEndcap(cap, side, size)
    for _, piece in ipairs(cap.pieces) do piece:Hide() end
    local piece = cap.pieces[1]
    piece:ClearAllPoints()
    piece:SetRotation(0)
    piece:SetVertexColor(1, 1, 1, 1)
    piece:SetTexCoord(0, 1, 0, 1)
    piece:SetAtlas(side == "Left" and "ui-hud-actionbar-gryphon-left" or "ui-hud-actionbar-gryphon-right")
    piece:SetSize(size * 104.5 / 98, size)
    piece:SetPoint("CENTER", cap, "CENTER")
    piece:Show()
end

function NS.PaintWayfarerActionBarEndcap(cap, side, size)
    for _, piece in ipairs(cap.pieces) do piece:Hide() end
    local piece = cap.pieces[1]
    piece:ClearAllPoints()
    piece:SetRotation(0)
    piece:SetVertexColor(1, 1, 1, 1)
    piece:SetTexture("Interface\\AddOns\\MSUF_Suite\\Media\\WayfarerEndcap.tga")
    local flip = side == "Right"
    piece:SetTexCoord(flip and 1 or 0, flip and 0 or 1, 0, 1)
    piece:SetSize(size, size)
    piece:SetPoint("CENTER", cap, "CENTER")
    piece:Show()
end

-- No client check: Blizzard_RestrictedAddOnEnvironment (secure handlers and
-- state drivers) loads on Retail and on Forever.
B.Module("actionbars", {
    title = "Action Bars",
    description = "Ten action bars plus stance and pet bars with free layout, paging and visibility rules.",
    core = true, defaultEnabled = true,
    cvars = { AutoPushSpellToActionBar = true },
    page = "suite_actionbars",
    conflicts = { "ElvUI", "Bartender4", "Dominos", "EllesmereUIActionBars", "ConsolePort_Bar",
        "GW2_UI", "SpartanUI" },
    summary = "look barVisibility barButtons barRows barCooldownSize barKeybind barBackground"
        .. " barBackgroundAlpha pickupModifier cooldownNumbers rangeColoring iconZoom borderSize",
})

local id = "actionbars"
local blue = {
    iconZoom = 6, borderSize = 1, borderColor = "41627a", borderClassColor = false,
    slotColor = "0a1522", slotAlpha = 50,
    highlightStyle = HIGHLIGHT.BORDER, pushedStyle = HIGHLIGHT.FILL, interactionColor = "57c7df",
    interactionClassColor = false,
    keybindColor = "f4f7fb", macroColor = "aab5c2",
    countColor = "f4f7fb", cooldownColor = "f4f7fb",
}
local dark = {
    iconZoom = 6, borderSize = 1, borderColor = "575b58", borderClassColor = false,
    slotColor = "111315", slotAlpha = 62,
    highlightStyle = HIGHLIGHT.FILL, pushedStyle = HIGHLIGHT.FILL, interactionColor = "b9ab86",
    interactionClassColor = false,
    keybindColor = "e9e9e4", macroColor = "b9bdb9",
    countColor = "e9e9e4", cooldownColor = "e9e9e4",
}
local forever = {
    iconZoom = 4, borderSize = 1, borderColor = "9f8960", borderClassColor = false,
    slotColor = "111517", slotAlpha = 68,
    highlightStyle = HIGHLIGHT.FILL, pushedStyle = HIGHLIGHT.FILL, interactionColor = "d8b66a",
    interactionClassColor = false,
    keybindColor = "f4f3eb", macroColor = "d4dce2",
    countColor = "f4f3eb", cooldownColor = "f4f3eb",
}
local cleanModern = {
    iconZoom = 6, borderSize = 1, borderColor = "333333", borderClassColor = false,
    slotColor = "101010", slotAlpha = 62,
    highlightStyle = HIGHLIGHT.FILL, pushedStyle = HIGHLIGHT.FILL, interactionColor = "e6ecf2",
    interactionClassColor = false,
    keybindColor = "f5f5f5", macroColor = "bfc4c9",
    countColor = "f5f5f5", cooldownColor = "f5f5f5",
}
NS.ActionBarLookPresets = { [LOOK.MIDNIGHT_BLUE] = blue, [LOOK.MIDNIGHT_DARK] = dark, [LOOK.FOREVER] = forever,
    [LOOK.CLEAN_MODERN] = cleanModern }
NS.ActionBarLookPresets[LOOK.CLASS_STYLE] = B.ClassPreset(cleanModern, { borderColor = "border", interactionColor = "accent" })
NS.ActionBarLookVisualKeys = {}
for key in pairs(dark) do NS.ActionBarLookVisualKeys[key] = true end
NS.SuiteCatalog[id].look = {
    key = "look", presets = NS.ActionBarLookPresets, visualKeys = NS.ActionBarLookVisualKeys,
    custom = LOOK.CUSTOM, global = true,
    -- A global look also tints every bar background in its palette.
    extra = function(values, lookIndex)
        local background = NS.DataTextLooks[lookIndex].background
        for bar = 1, NS.ActionBarCount do values["bar" .. bar .. "BackgroundColor"] = background end
    end,
}
local initial = NS.Client.isForever and forever or dark
B.Section(id, "look", "Choose a look", {
    Choice("look", "Style preset", NS.Client.isForever and LOOK.FOREVER or LOOK.MIDNIGHT_DARK,
        { "Midnight Blue", "Midnight Dark", "MSUF Forever", "Custom", "Clean Modern", "Class Style" }),
})
B.Section(id, "appearance", "Button appearance", {
    B.Tooltip(Choice("buttonShape", "Button shape", ENUM.BUTTON_SHAPE.SQUARE,
        { "Square", "Circle", "Rounded", "Diamond", "Hexagon", "Blizzard portrait" }),
        "Choose No skin for Action Bars in Icon Skins to use this border and adjust the crop with Icon zoom."),
    Choice("borderArt", "Button frame style", ENUM.BORDER_ART.PIXEL, { "Pixel border", "Blizzard frame" }),
    Number("borderScale", "Button frame scale (%)", 100, 70, 160, 5),
    Number("borderExpansion", "Button frame expansion", 0, -8, 20),
    B.String("mediaBorder", "Border texture", "", 260),
    Number("mediaBorderSize", "Border texture edge size", 16, 1, 32),
    Number("mediaBorderPadding", "Border texture space around", 0, -12, 20),
    Bool("styleSpecialButtons", "Style Extra Action and Zone Ability buttons", false),
    Bool("hideSpecialArtwork", "Hide Extra Action and Zone Ability artwork", false),
    Bool("specialKeybind", "Show Extra Action keybind", true),
    Number("specialKeybindSize", "Extra Action keybind size", 12, 6, 30),
    Number("specialCooldownSize", "Special button cooldown text size", 16, 6, 30),
    -- Blizzard's own highlight reaches only Blizzard's buttons, which bar 1
    -- does not reuse; the Suite's ring covers every bar.
    Choice("assistStyle", "Rotation recommendation", ENUM.ASSIST_STYLE.RING, { "Blizzard", "Ring", "Fill", "Ring and fill" }),
    Color("assistColor", "Recommendation color", "f5d35c"),
    Number("assistAlpha", "Recommendation opacity (%)", 100, 0, 100, 5),
    Number("assistExpansion", "Recommendation expansion", 2, -8, 20),
    Number("assistX", "Recommendation X", 0, -30, 30),
    Number("assistY", "Recommendation Y", 0, -30, 30),
    Number("iconZoom", "Icon zoom (%)", initial.iconZoom, 0, 15, 0.5),
    Number("borderSize", "Button border", initial.borderSize, 0, 4),
    Color("borderColor", "Border color", initial.borderColor),
    Bool("borderClassColor", "Class-colored border", initial.borderClassColor),
    Color("slotColor", "Empty slot color", initial.slotColor),
    Number("slotAlpha", "Empty slot opacity (%)", initial.slotAlpha, 0, 100, 5),
    Choice("highlightStyle", "Mouseover highlight", initial.highlightStyle, { "Border", "Soft fill", "Blizzard", "None" }),
    Choice("pushedStyle", "Pressed highlight", initial.pushedStyle, { "Border", "Soft fill", "Blizzard", "None" }),
    Color("interactionColor", "Highlight color", initial.interactionColor),
    Bool("interactionClassColor", "Class-colored highlights", initial.interactionClassColor),
    Bool("castHighlight", "Highlight the spell being cast", true),
    Bool("castAnimations", "Show spellcast animations", true),
    Bool("pressRipple", "Pulse the border on keypress or click", false),
    Bool("cooldownReadyFlash", "Flash when cooldown ends", true),
    Choice("procGlow", "Spell alert glow", ENUM.PROC_GLOW.BLIZZARD, { "Blizzard glow", "Pixel border", "None" }),
    -- MSUF's icon skin of every button, chosen on MSUF's Icon Skins page:
    -- DEFAULT follows its default skin, CUSTOM keeps the look above.
    B.String("iconSkin", "Icon skin", "DEFAULT", 64),
    -- Only Suite-created buttons can opt into Masque. Blizzard buttons stay untouched.
    B.Tooltip(Bool("masque", "Skin Suite-made buttons with Masque", false),
        "Bars 9 and 10, and bar 1 when the Suite builds it, join Masque with one group per bar."),
})
B.Section(id, "flyouts", "Flyouts", {
    Bool("flyoutArrow", "Show flyout arrow", true),
    Number("flyoutArrowSize", "Flyout arrow size", 14, 8, 24),
    Choice("flyoutArrowStyle", "Flyout arrow style", 1, { "Blizzard", "Clean Modern", "Midnight Dark", "MSUF Forever" }),
    Bool("flyoutStackCounts", "Show flyout stack counts", true),
    Bool("flyoutSpellCounts", "Show remaining casts for reagent spells", false),
    Number("flyoutButtonScale", "Flyout button size (%)", 100, 75, 150, 5),
})
B.Section(id, "cooldowns", "Cooldowns and states", {
    Bool("cooldownNumbers", "Show cooldown numbers", true),
    Bool("rechargeNumbers", "Show recharge numbers while charges remain", true),
    Number("swipeAlpha", "Cooldown swipe opacity (%)", 80, 0, 100, 5),
    Color("swipeColor", "Cooldown swipe color", "000000"),
    Bool("desaturateCooldown", "Desaturate buttons on cooldown", false),
    Number("cooldownAlpha", "Button opacity while on cooldown (%)", 100, 0, 100, 5),
    Bool("rangeColoring", "Color out-of-range buttons", true),
    Choice("rangeIndicator", "Range warning on", 1, { "Icon", "Keybind", "Icon and keybind" }),
    Color("rangeColor", "Out-of-range color", "cc1a1a"),
    -- The defaults are Blizzard's own button tints (S.USABLE_TINT, shared with
    -- the cooldown manager): 1/1/1, .5/.5/1 and .4/.4/.4.
    Color("usableColor", "Usable color", "ffffff"),
    Color("noPowerColor", "Not enough resources color", "8080ff"),
    Color("unusableColor", "Unusable color", "666666"),
    Bool("hideEmptyCharges", "Hide the charge count at zero", false),
    B.Tooltip(Bool("spellCosts", "Show spell costs", false),
        "Shows what a spell costs in the button's top left corner. The number turns red while you are short of the resource."),
    Number("spellCostSize", "Spell cost size", 11, 6, 30),
    Color("spellCostColor", "Spell cost color", "ffffff"),
})
local TEXTS = { "keybind", "macro", "count", "cooldown" }
local textRules = {
    Color("keybindColor", "Keybind color", initial.keybindColor),
    Color("macroColor", "Macro name color", initial.macroColor),
    Color("countColor", "Count color", initial.countColor),
    Color("cooldownColor", "Cooldown number color", initial.cooldownColor),
    Bool("keybindFontOverride", "Customize the keybind font", false),
    B.Font("keybindFont", "Keybind font"),
    Choice("keybindFontOutline", "Keybind outline", 1, { "Outline", "Thick outline", "None" }),
    Bool("macroFontOverride", "Customize the macro name font", false),
    B.Font("macroFont", "Macro name font"),
    Choice("macroFontOutline", "Macro name outline", 1, { "Outline", "Thick outline", "None" }),
    Bool("countFontOverride", "Customize the count font", false),
    B.Font("countFont", "Count font"),
    Choice("countFontOutline", "Count outline", 1, { "Outline", "Thick outline", "None" }),
    Bool("cooldownFontOverride", "Customize the cooldown font", false),
    B.Font("cooldownFont", "Cooldown font"),
    Choice("cooldownFontOutline", "Cooldown outline", 1, { "Outline", "Thick outline", "None" }),
}
local function AddStyle(rule) textRules[#textRules + 1] = rule end
for _, prefix in ipairs(TEXTS) do B.AddTextStyle(AddStyle, prefix .. "Font", nil, false) end
B.TextSection(id, textRules)

-- Older overrides owned the face and outline only. Start their new controls
-- at the bar's saved effects, including an explicit false shadow.
local EFFECTS = { "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }
NS.SuiteCatalog[id].prepareConfig = function(config)
    for _, prefix in ipairs(TEXTS) do
        local key = prefix .. "Font"
        if config[key .. "Override"] == true then
            for _, effect in ipairs(EFFECTS) do
                if config[key .. effect] == nil then
                    local shared = "font" .. effect
                    local value = config[shared]
                    if value == nil then value = NS.SuiteCatalog[id].rules[shared].default end
                    config[key .. effect] = value
                end
            end
        end
    end
end

-- Runtime, the editor and its flyout preview share the original outline IDs.
local OUTLINES = { "OUTLINE", "THICKOUTLINE", "" }
function NS.ActionBarTextStyle(out, config, kind, barFont)
    local key = config[kind .. "FontOverride"] and kind .. "Font" or "font"
    out.font = key ~= "font" and NS.ResolveFont(config[key]) or barFont
    out.flags = OUTLINES[config[key .. "Outline"]] or OUTLINES[config.fontOutline] or ""
    out.rendering, out.shadow = config[key .. "Rendering"], config[key .. "Shadow"]
    out.shadowOpacity, out.shadowDistance = config[key .. "ShadowOpacity"], config[key .. "ShadowDistance"]
end
B.Section(id, "behavior", "Behavior", {
    Bool("shortKeybinds", "Shorten keybind text", true),
    Choice("autoAddSpells", "Add newly learned spells to action bars", 1, { "Use Blizzard setting", "Enable", "Disable" }),
    Choice("pickupModifier", "Move actions while holding (all action bars)", 1,
        { "Use Blizzard setting", "Shift", "Ctrl", "Alt", "No modifier" }),
    B.Tooltip(Bool("mouseoverShowAll", "Mouseover bars reveal together", false),
        "Hovering one mouseover bar reveals all of them."),
    Bool("showOnPanels", "Show bars while spellbook or macros are open", false),
    Bool("showOnDrag", "Show hidden bars while dragging a spell", true),
    Bool("disableFormPaging", "Keep bar 1 on its page in forms and stances", false),
    Bool("disableMoonkinPaging", "Keep bar 1 on its page in Moonkin Form", false),
    Bool("disableSkyridingPaging", "Keep bar 1 on its page while skyriding", false),
    Bool("pageArrows", "Show page arrows beside bar 1", false),
    Choice("pageArrowSide", "Page arrow side", ENUM.PAGE_ARROW_SIDE.RIGHT, { "Left", "Right" }),
    Number("pageFriendly", "Page for friendly target", 0, 0, 6),
    Number("savedPageFriendly", "Page for friendly target", 0, 0, 6),
    Number("pageHostile", "Page for hostile target", 0, 0, 6),
    Number("savedPageHostile", "Page for hostile target", 0, 0, 6),
    Number("pageShift", "Page while holding Shift", 0, 0, 6),
    Number("savedPageShift", "Page while holding Shift", 0, 0, 6),
    Number("pageCtrl", "Page while holding Ctrl", 0, 0, 6),
    Number("savedPageCtrl", "Page while holding Ctrl", 0, 0, 6),
    Number("pageAlt", "Page while holding Alt", 0, 0, 6),
    Number("savedPageAlt", "Page while holding Alt", 0, 0, 6),
    B.Tooltip(Bool("profileKeybinds", "Include key bindings in profiles", true),
        "An import replaces this character's action bar keys; Restore previous setup undoes it."),
    Bool("imported", "Blizzard layout imported", false),
    -- The other WoW version's action bars from a profile string, parked
    -- for the next export (ProfileClients.lua).
    B.String("parkedSetup", "Action bars of the other WoW version", "", 100000),
})

-- Compact fallback when Blizzard has no layout to import. All bars start on
-- mouseover; importing Blizzard geometry must not replace this visibility.
local MOUSEOVER = VISIBILITY.MOUSEOVER
local defaults = {
    { MOUSEOVER, 12, 1, "BOTTOM", 0, 40 }, { MOUSEOVER, 12, 1, "BOTTOM", 0, 82 }, { MOUSEOVER, 12, 1, "BOTTOM", 0, 124 },
    { MOUSEOVER, 12, 12, "RIGHT", -8, 0 }, { MOUSEOVER, 12, 12, "RIGHT", -50, 0 },
    { MOUSEOVER, 12, 1, "BOTTOM", 0, 166 }, { MOUSEOVER, 12, 1, "BOTTOM", 0, 208 }, { MOUSEOVER, 12, 1, "BOTTOM", 0, 250 },
    { MOUSEOVER, 12, 1, "BOTTOM", 0, 292 }, { MOUSEOVER, 12, 1, "BOTTOM", 0, 334 },
    { MOUSEOVER, 10, 1, "BOTTOM", -240, 170 }, { MOUSEOVER, 10, 1, "BOTTOM", 240, 170 },
}
local anchorIndex = {}
for i, point in ipairs(NS.AnchorPoints) do anchorIndex[point] = i end
ENUM.POINT = { CENTER = anchorIndex.CENTER }
NS.ActionBarAnchorPoints = NS.AnchorPoints
local TEXT_ANCHORS = { "Default" }
for _, label in ipairs(NS.AnchorLabels) do TEXT_ANCHORS[#TEXT_ANCHORS + 1] = label end
-- Saved profiles store the index, so new modes only ever append. The hidden
-- resume list mirrors it, so switching a Custom bar off and on keeps Custom.
local VISIBILITY_LABELS = { "Always", "In combat", "Out of combat", "Mouseover", "Mouseover or combat", "Never",
    "Custom conditions" }
local CONDITION, TARGET_CONDITION = ENUM.CONDITION, ENUM.TARGET_CONDITION
local PAGING_TIP = "Macro conditions with page numbers, for example [mod:shift] 2; [@target,harm] 3."
local AUTO_SPACE_TIP = "Auto (-1) uses Background space around buttons."

do
    local BAR_PROTOS = {
        Visibility = Choice("", "Show this bar", MOUSEOVER, VISIBILITY_LABELS),
        CondCombine = Choice("", "Show when", ENUM.COMBINE.ANY, { "Any condition is met", "All conditions are met" }),
        CondCombat = Choice("", "Combat condition", CONDITION.YES, { "Ignore", "In combat", "Out of combat" }),
        CondMounted = Choice("", "Mount condition", CONDITION.IGNORE, { "Ignore", "Mounted", "Not mounted" }),
        CondTarget = Choice("", "Target condition", TARGET_CONDITION.IGNORE,
            { "Ignore", "Has a target", "No target", "Hostile target", "Friendly target" }),
        CondMouseover = Bool("", "Reveal on mouseover", true),
        HideGamepad = Bool("", "Hide while a gamepad is active (Forever)"),
        GroupOnly = Bool("", "Show only while grouped"),
        ResumeVisibility = Choice("", "Visibility when turned on", MOUSEOVER, VISIBILITY_LABELS),
        Paging = B.Tooltip(B.String("", "Custom paging (macro conditions)", "", 255), PAGING_TIP),
        Alpha = Number("", "Bar opacity (%)", 100, 0, 100, 5),
        FadeAlpha = Number("", "Opacity without mouseover (%)", 0, 0, 100, 5),
        FadeDuration = B.Tooltip(Number("", "Fade duration (seconds)", 0, 0, 2, 0.05), "0 = instant."),
        Layer = B.Tooltip(Number("", "MSUF layer", -1, -1, 30), "Auto or 1-30."),
        Buttons = Number("", "Buttons", 12, 1, 12),
        Rows = Number("", "Rows", 1, 1, 12),
        Size = Number("", "Button size", 40, 16, 80),
        RoundButtons = Bool("", "Use round buttons on this bar", false),
        HeightPercent = Number("", "Button height (%)", 100, 40, 100),
        Spacing = Number("", "Button spacing", 2, -10, 20),
        Vertical = Bool("", "Fill columns first", false),
        Start = Choice("", "First button corner", ENUM.START.TOP_LEFT, { "Top left", "Top right", "Bottom left", "Bottom right" }),
        ShowEmpty = Bool("", "Show empty buttons", true),
        FlyoutDirection = Choice("", "Spell flyout direction", ENUM.FLYOUT.AUTOMATIC,
            { "Automatic", "Up", "Down", "Left", "Right" }),
        ClickThrough = Bool("", "Click through", false),
        Tooltip = Choice("", "Show tooltips", ENUM.TOOLTIP.ALWAYS, { "Always", "Out of combat", "Never" }),
        Point = Choice("", "Anchor on screen", anchorIndex.BOTTOM, NS.AnchorLabels),
        X = Number("", "Horizontal position", 0, -4000, 4000),
        Y = Number("", "Vertical position", 0, -3000, 3000),
        Keybind = Bool("", "Show keybinds", true),
        KeybindSize = Number("", "Keybind size", 12, 6, 30),
        Macro = Bool("", "Show macro names", true),
        MacroSize = Number("", "Macro name size", 10, 6, 30),
        CountSize = Number("", "Count size", 14, 6, 30),
        CooldownSize = Number("", "Cooldown number size", 16, 6, 30),
        CooldownAutoSize = Bool("", "Fit cooldown text to button", true),
        KeybindPoint = Choice("", "Keybind anchor", 1, TEXT_ANCHORS),
        KeybindX = Number("", "Keybind X", 0, -80, 80),
        KeybindY = Number("", "Keybind Y", 0, -80, 80),
        MacroPoint = Choice("", "Macro name anchor", 1, TEXT_ANCHORS),
        MacroX = Number("", "Macro name X", 0, -80, 80),
        MacroY = Number("", "Macro name Y", 0, -80, 80),
        CountPoint = Choice("", "Count anchor", 1, TEXT_ANCHORS),
        CountX = Number("", "Count X", 0, -80, 80),
        CountY = Number("", "Count Y", 0, -80, 80),
        CooldownPoint = Choice("", "Cooldown number anchor", 1, TEXT_ANCHORS),
        CooldownX = Number("", "Cooldown number X", 0, -80, 80),
        CooldownY = Number("", "Cooldown number Y", 0, -80, 80),
        LeftEndcap = Choice("", "Left endcap style", ENUM.ENDCAP.NONE, { "None", "Diamond", "Chevrons", "Blizzard", "Wayfarer" }),
        LeftEndcapSize = Number("", "Left endcap size", 32, 8, 120),
        LeftEndcapX = Number("", "Left endcap X", 0, -200, 200),
        LeftEndcapY = Number("", "Left endcap Y", 0, -200, 200),
        RightEndcap = Choice("", "Right endcap style", ENUM.ENDCAP.NONE, { "None", "Diamond", "Chevrons", "Blizzard", "Wayfarer" }),
        RightEndcapSize = Number("", "Right endcap size", 32, 8, 120),
        RightEndcapX = Number("", "Right endcap X", 0, -200, 200),
        RightEndcapY = Number("", "Right endcap Y", 0, -200, 200),
        Background = Bool("", "Bar background", false),
        BackgroundShape = Choice("", "Background shape", 1, { "Square", "Rounded", "Round left end", "Round right end", "Medallion" }),
        BackgroundColor = Color("", "Background color", "000000"),
        BackgroundAlpha = Number("", "Background opacity (%)", 50, 0, 100, 5),
        BackgroundPadding = Number("", "Background space around buttons", 4, 0, 24),
        BackgroundPaddingX = B.Tooltip(Number("", "Background space left and right", -1, -1, 80), AUTO_SPACE_TIP),
        BackgroundPaddingY = B.Tooltip(Number("", "Background space above and below", -1, -1, 80), AUTO_SPACE_TIP),
        BackgroundX = Number("", "Background X", 0, -80, 80),
        BackgroundY = Number("", "Background Y", 0, -80, 80),
        BackgroundBorder = Number("", "Background border thickness", 0, 0, 4),
    }
    BAR_PROTOS.ResumeVisibility.hidden = true
    BAR_PROTOS.HideGamepad.hidden = not NS.Client.isForever or nil
    BAR_PROTOS.Paging.placeholder = "[mod:shift] 2; [combat] 3"
    BAR_PROTOS.Point.category, BAR_PROTOS.X.category, BAR_PROTOS.Y.category = "advanced", "advanced", "advanced"
    local SQUARE_REQ = { key = "buttonShape", values = { [ENUM.BUTTON_SHAPE.SQUARE] = true } }
    BAR_PROTOS.HeightPercent.requiresChoice = SQUARE_REQ
    local MOUSEOVER_VALUES = { [VISIBILITY.MOUSEOVER] = true, [VISIBILITY.MOUSEOVER_OR_COMBAT] = true, [VISIBILITY.CUSTOM] = true }
    local CUSTOM_VALUES = { [VISIBILITY.CUSTOM] = true }
    local ENDCAP_VALUES = { [ENUM.ENDCAP.DIAMOND] = true, [ENUM.ENDCAP.CHEVRONS] = true,
        [ENUM.ENDCAP.BLIZZARD] = true, [ENUM.ENDCAP.WAYFARER] = true }
    local SPECIAL_HIDDEN = {
        HeightPercent = true, FlyoutDirection = true, Macro = true, MacroSize = true,
        MacroPoint = true, MacroX = true, MacroY = true,
    }
    local ENABLE_ROLE = {
        KeybindSize = "keybind", KeybindPoint = "keybind", KeybindX = "keybind", KeybindY = "keybind",
        MacroSize = "macro", MacroPoint = "macro", MacroX = "macro", MacroY = "macro",
        CooldownSize = "countdown", CooldownAutoSize = "countdown", CooldownPoint = "countdown",
        CooldownX = "countdown", CooldownY = "countdown",
        BackgroundShape = "bg", BackgroundColor = "bg", BackgroundAlpha = "bg", BackgroundPadding = "bg",
        BackgroundPaddingX = "bg", BackgroundPaddingY = "bg", BackgroundX = "bg",
        BackgroundY = "bg", BackgroundBorder = "bg",
    }
    local REQ_ROLE = {
        FadeAlpha = "mouseover", FadeDuration = "mouseover",
        CondCombine = "custom", CondCombat = "custom", CondMounted = "custom",
        CondTarget = "custom", CondMouseover = "custom",
        LeftEndcapSize = "leftEndcap", LeftEndcapX = "leftEndcap", LeftEndcapY = "leftEndcap",
        RightEndcapSize = "rightEndcap", RightEndcapX = "rightEndcap", RightEndcapY = "rightEndcap",
    }
    local BAR_ORDER = {
        "Visibility", "CondCombine", "CondCombat", "CondMounted", "CondTarget", "CondMouseover", "HideGamepad",
        "GroupOnly", "ResumeVisibility", "Paging", "Alpha", "FadeAlpha", "FadeDuration", "Layer", "Buttons", "Rows",
        "Size", "RoundButtons", "HeightPercent", "Spacing", "Vertical", "Start", "ShowEmpty", "FlyoutDirection", "ClickThrough",
        "Tooltip", "Point", "X", "Y", "Keybind", "KeybindSize", "Macro", "MacroSize", "CountSize", "CooldownSize",
        "CooldownAutoSize", "KeybindPoint", "KeybindX", "KeybindY", "MacroPoint", "MacroX", "MacroY", "CountPoint",
        "CountX", "CountY", "CooldownPoint", "CooldownX", "CooldownY", "LeftEndcap", "LeftEndcapSize", "LeftEndcapX",
        "LeftEndcapY", "RightEndcap", "RightEndcapSize", "RightEndcapX", "RightEndcapY", "Background",
        "BackgroundShape", "BackgroundColor", "BackgroundAlpha", "BackgroundPadding", "BackgroundPaddingX", "BackgroundPaddingY",
        "BackgroundX", "BackgroundY", "BackgroundBorder",
    }
    local SPECIAL_HIDDEN_FN = function(ctx) return ctx.special or nil end
    local PAGING_HIDDEN_FN = function(ctx) return ctx.noPaging or nil end
    local BAR_METAS = {}
    for suffix, proto in pairs(BAR_PROTOS) do
        BAR_METAS[suffix] = B.ContextMeta(proto, "_b", {
            section = "section", sectionTitle = "title", extraField = "bar",
            hidden = SPECIAL_HIDDEN[suffix] and SPECIAL_HIDDEN_FN or (suffix == "Paging" and PAGING_HIDDEN_FN or nil),
            enableKey = ENABLE_ROLE[suffix], requiresChoice = REQ_ROLE[suffix],
        })
    end
    local function BarRule(p, suffix, d, maxButtons, special, ctx)
        local proto = BAR_PROTOS[suffix]
        local default
        if suffix == "Visibility" then default = d[1]
        elseif suffix == "ResumeVisibility" then default = d[1] == VISIBILITY.NEVER and VISIBILITY.ALWAYS or d[1]
        elseif suffix == "Buttons" then default = maxButtons
        elseif suffix == "Rows" then default = d[3] > 1 and d[3] or 1
        elseif suffix == "Size" then default = special and 30 or 40
        elseif suffix == "Vertical" then default = d[3] > 1
        elseif suffix == "ShowEmpty" or suffix == "Macro" then default = not special
        elseif suffix == "Point" then default = anchorIndex[d[4]]
        elseif suffix == "X" then default = d[5]
        elseif suffix == "Y" then default = d[6]
        elseif suffix == "KeybindSize" then default = special and 10 or 12
        elseif suffix == "CooldownSize" then default = special and 12 or 16
        end
        local rule = { key = p .. suffix, _b = ctx }
        if default ~= nil and default ~= proto.default then rule.default = default end
        if (suffix == "Buttons" or suffix == "Rows") and maxButtons ~= proto.max then rule.max = maxButtons end
        return setmetatable(rule, BAR_METAS[suffix])
    end
    for i = 1, BAR_COUNT do
        local p, title, d = "bar" .. i, NS.ActionBarTitles[i], defaults[i]
        local maxButtons, special, list = d[2], i > ENUM.BAR.LAST_ACTION, {}
        local ctx = {
            bar = i, section = p, title = title, special = special,
            noPaging = not NS.ActionBarFirstSlots[i],
            keybind = p .. "Keybind", macro = p .. "Macro", bg = p .. "Background", countdown = "cooldownNumbers",
            mouseover = { key = p .. "Visibility", values = MOUSEOVER_VALUES },
            custom = { key = p .. "Visibility", values = CUSTOM_VALUES },
            leftEndcap = { key = p .. "LeftEndcap", values = ENDCAP_VALUES },
            rightEndcap = { key = p .. "RightEndcap", values = ENDCAP_VALUES },
        }
        for j = 1, #BAR_ORDER do list[j] = BarRule(p, BAR_ORDER[j], d, maxButtons, special, ctx) end
        B.Section(id, p, title, list, { bar = i })
    end
end

local rules = NS.SuiteCatalog.actionbars.rules
rules.mediaBorder.border = true
rules.flyoutArrowSize.enableKey = "flyoutArrow"
rules.flyoutArrowStyle.enableKey = "flyoutArrow"
for _, key in ipairs({ "specialKeybind", "specialKeybindSize", "specialCooldownSize" }) do
    rules[key].enableKey = "styleSpecialButtons"
end
for _, prefix in ipairs(TEXTS) do
    local key = prefix .. "Font"
    rules[key].defaultLabel = "Bar font with its own outline"
    for _, suffix in ipairs({ "", "Outline", "Rendering", "Shadow" }) do
        rules[key .. suffix].enableKey = key .. "Override"
    end
end
rules.imported.hidden = true
rules.parkedSetup.hidden = true
B.ProfileData(rules.parkedSetup)
rules.parkedSetup.otherClient = true
-- ProfileClients asks before applying the bars included in every export.
-- Keep the retired choice hidden for older builds.
rules.profileKeybinds.personal = true
rules.profileKeybinds.hidden = true
rules.iconSkin.hidden = true
rules.disableSkyridingPaging.hidden = NS.Client.isForever or nil
rules.flyoutSpellCounts.hidden = not NS.Client.isForever or nil
-- The forms opt-out already covers Moonkin Form.
rules.disableMoonkinPaging.disabledBy = "disableFormPaging"
rules.borderColor.disabledBy = "borderClassColor"
rules.interactionColor.disabledBy = "interactionClassColor"
rules.rangeColor.enableKey = "rangeColoring"
rules.rangeIndicator.enableKey = "rangeColoring"
-- Recharge numbers are cooldown numbers (Style.lua needs both switches on).
rules.rechargeNumbers.enableKey = "cooldownNumbers"
rules.specialKeybindSize.enableKey = "specialKeybind"
-- Assisted combat exists on Retail only (Forever's Camelot UI has none:
-- InterfaceOverrides.HasAssistedCombat() is false there), so Forever hides
-- the recommendation options. The look options need a Suite style.
local ASSIST_LOOK = { assistColor = true, assistAlpha = true, assistExpansion = true, assistX = true, assistY = true }
rules.assistStyle.hidden = NS.Client.isForever or nil
do
    local ASSIST_REQ = { key = "assistStyle", values = { [ENUM.ASSIST_STYLE.RING] = true, [ENUM.ASSIST_STYLE.FILL] = true,
        [ENUM.ASSIST_STYLE.RING_AND_FILL] = true } }
    for key in pairs(ASSIST_LOOK) do
        rules[key].hidden = NS.Client.isForever or nil
        rules[key].requiresChoice = ASSIST_REQ
    end
    -- Legacy page choices that were parked behind a disabled switch still travel with the profile.
    for _, suffix in ipairs({ "Friendly", "Hostile", "Shift", "Ctrl", "Alt" }) do rules["savedPage" .. suffix].hidden = true end
    rules.pageArrowSide.enableKey = "pageArrows"
end

------------------------------------------------------------------ custom paging
-- A bar's paging text is a whitelisted subset of the macro option syntax:
-- clauses "[conditions] page" separated by ";". Every accepted clause is
-- rebuilt from known words, so a state driver only ever sees normalized
-- text. Anything else refuses the whole text (the bar keeps its own page),
-- imported profiles included. Native states are not in the whitelist: the
-- runtime keeps vehicle, override, possess, pet battle and form paging ahead
-- of every custom clause (MSUF_Suite_ActionBars/Paging.lua).
local HOME_PAGES, PAGE_OWNERS = {}, {}
for index, slot in ipairs(NS.ActionBarFirstSlots) do
    local page = math.floor((slot - 1) / 12) + 1
    HOME_PAGES[index] = page
    if page <= 6 then PAGE_OWNERS[page] = index end
end
NS.ActionBarHomePages = HOME_PAGES
local MAX_CLAUSES = 16
local function Trim(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
local function Word(set) return function(arg) return set[arg] == true end end
local function Within(low, high)
    return function(arg)
        local n = arg:find("^%d%d?$") and tonumber(arg)
        return n ~= nil and n >= low and n <= high
    end
end
local MODIFIER = Word({ shift = true, ctrl = true, alt = true, lshift = true, rshift = true, lctrl = true, rctrl = true,
    lalt = true, ralt = true })
-- word -> { arg = check of one value, needs = a value is required }
local PAGING_TESTS = {
    mod = { arg = MODIFIER }, modifier = { arg = MODIFIER }, group = { arg = Word({ party = true, raid = true }) },
    form = { arg = Within(0, 10) }, stance = { arg = Within(0, 10) }, bonusbar = { arg = Within(1, 5) },
    bar = { arg = Within(1, 6), needs = true }, actionbar = { arg = Within(1, 6), needs = true },
    spec = { arg = Within(1, 4), needs = true },
}
for _, word in ipairs({ "combat", "mounted", "flying", "swimming", "stealth", "indoors", "outdoors", "resting", "pet",
    "exists", "dead", "help", "harm", "channeling", "flyable" }) do PAGING_TESTS[word] = {} end
local PAGING_UNITS = { target = true, focus = true, mouseover = true, player = true, pet = true }

local function ParseTest(token)
    local word, args = token:match("^(%a+)%s*:%s*(.-)$")
    word = word or token:match("^%a+$")
    local test = word and PAGING_TESTS[word]
    local negated = ""
    if word and not test and word:sub(1, 2) == "no" then
        negated, word = "no", word:sub(3)
        test = PAGING_TESTS[word]
    end
    if not test then return nil, "Unknown condition: %s", token end
    if not args or args == "" then
        if test.needs then return nil, "The condition %s needs a value.", word end
        return negated .. word
    end
    if not test.arg then return nil, "The condition %s takes no value.", word end
    local list = {}
    for arg in (args .. "/"):gmatch("([^/]*)/") do
        arg = Trim(arg)
        if not test.arg(arg) then return nil, "Unsupported value for %s: %s", word, arg end
        list[#list + 1] = arg
    end
    return negated .. word .. ":" .. table.concat(list, "/")
end

local function ParseGroup(inner)
    local tokens = {}
    for raw in (inner .. ","):gmatch("([^,]*),") do
        local token = Trim(raw)
        if token == "" then return nil, "A condition list has an empty entry." end
        local unit = token:match("^@(%w+)$") or token:match("^target%s*=%s*(%w+)$")
        if unit then
            if #tokens > 0 or not PAGING_UNITS[unit] then return nil, "Unsupported unit: %s", unit end
            tokens[1] = "@" .. unit
        else
            local test, why, a, b = ParseTest(token)
            if not test then return nil, why, a, b end
            tokens[#tokens + 1] = test
        end
    end
    return "[" .. table.concat(tokens, ",") .. "]"
end

-- One clause: its normalized conditions ("" for none) and its page.
local function ParseClause(clause)
    local groups, rest = {}, clause
    while rest:sub(1, 1) == "[" do
        local close = rest:find("]", 2, true)
        if not close then return nil, "A condition is missing its closing bracket." end
        local group, why, a, b = ParseGroup(rest:sub(2, close - 1))
        if not group then return nil, why, a, b end
        groups[#groups + 1] = group
        rest = Trim(rest:sub(close + 1))
    end
    local page = rest:find("^%d%d?$") and tonumber(rest)
    if not page then return nil, "Each clause ends with a page number: %s", clause end
    return table.concat(groups), page
end

-- The normalized clauses of a paging text, the pages they name and whether
-- the last one has no condition; else nil, a message and its values.
local function ParsePaging(text)
    if #text > 255 or text:find("[^%w%s%[%]@,:/;=]") then
        return nil, "Use only macro conditions, page numbers and semicolons."
    end
    local clauses, pages, final = {}, {}, false
    for raw in (text:lower() .. ";"):gmatch("([^;]*);") do
        local clause = Trim(raw)
        if clause ~= "" then
            if final then return nil, "Nothing can follow a clause without conditions." end
            if #clauses >= MAX_CLAUSES then return nil, "Use at most %d clauses.", MAX_CLAUSES end
            local conditions, page, a, b = ParseClause(clause)
            if not conditions then return nil, page, a, b end
            final = conditions == ""
            clauses[#clauses + 1] = final and tostring(page) or conditions .. " " .. page
            pages[#pages + 1] = page
        end
    end
    if #clauses == 0 then return nil, "Add at least one clause." end
    return { driver = table.concat(clauses, "; "), pages = pages, final = final }
end
NS.ParseActionBarPaging = ParsePaging

-- Whether an enabled bar keeps manual page `page` (2 to 6) as its own.
function NS.ActionBarPageOwned(config, page)
    local owner = PAGE_OWNERS[page]
    if not owner or owner == 1 then return false end
    local mode = NS.ActionBarVisibilityMode(config, owner)
    return mode ~= nil and mode ~= VISIBILITY.NEVER
end

-- One owner per page: a bar's own page; for bar 1 also the form and bonus
-- pages 7 to 11 it shows anyway; for any bar a manual page 2 to 6 that no
-- enabled bar owns and no lower bar's custom paging claimed first.
local function PageAllowed(config, index, page, claims)
    if not HOME_PAGES[index] or page % 1 ~= 0 then return false end
    if page == HOME_PAGES[index] or (index == 1 and page >= 7 and page <= 11) then return true end
    if page < 2 or page > 6 then
        if index == 1 then return false, "Bar 1 pages to pages 1 to 11." end
        return false, "This bar pages to its own page or to a free page from 2 to 6."
    end
    if NS.ActionBarPageOwned(config, page) then
        return false, "Page %d belongs to action bar %d.", page, PAGE_OWNERS[page]
    end
    local claim = claims[page]
    if claim and claim ~= index then return false, "Page %d is already paged by action bar %d.", page, claim end
    return true
end
NS.ActionBarPagingPageAllowed = PageAllowed

local function Check(config, index, claims)
    local text = config["bar" .. index .. "Paging"]
    if type(text) ~= "string" or not text:find("%S") then return false end
    if not HOME_PAGES[index] then return nil, "Custom paging is not available for this bar." end
    local parsed, why, a, b = ParsePaging(text)
    if not parsed then return nil, why, a, b end
    for i = 1, #parsed.pages do
        local ok, reason, c, d = PageAllowed(config, index, parsed.pages[i], claims)
        if not ok then return nil, reason, c, d end
    end
    return parsed
end

-- Pages 2 to 6 that bars 2 to 9 page to besides their own, by page. A lower
-- bar's valid claim wins; switched-off bars claim nothing.
function NS.ActionBarPageClaims(config)
    local claims = {}
    for index = 2, #HOME_PAGES do
        local parsed = NS.ActionBarVisibilityMode(config, index) ~= VISIBILITY.NEVER and Check(config, index, claims)
        if parsed then
            for i = 1, #parsed.pages do
                local page = parsed.pages[i]
                if page ~= HOME_PAGES[index] then claims[page] = index end
            end
        end
    end
    return claims
end

-- The custom paging of bar `index`: false while it has none or is switched
-- off; the parsed text ({ driver, pages, final }) when every page is free
-- for it; else nil, a message (a format) and up to two values for it.
-- claims: NS.ActionBarPageClaims(config), computed when omitted.
function NS.ActionBarPaging(config, index, claims)
    if NS.ActionBarVisibilityMode(config, index) == VISIBILITY.NEVER then return false end
    return Check(config, index, claims or NS.ActionBarPageClaims(config))
end
