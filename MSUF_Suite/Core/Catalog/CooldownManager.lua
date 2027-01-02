local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_CooldownManager")
local Number, Bool, Choice, String, Color, Texture = B.Number, B.Bool, B.Choice, B.String, B.Color, B.Texture

-- Settings for the cooldown manager. Bars are fixed slots: six built-in bars
-- (Blizzard's Cooldown Manager categories plus two preset rows) and six custom bars.
-- Per-bar rules are generated below; spell lists and per-spell choices are
-- two compact data strings (see CDM.Codec) so profiles, sharing and undo
-- carry them without extra database types.
local CDM = {}
NS.CDM = CDM
CDM.COUNTDOWN_STEP, CDM.COUNTDOWN_MAX = .1, 10
CDM.INHERIT_ZOOM, CDM.DEFAULT_ZOOM = -1, 8

function CDM.IconZoom(value, global)
    if value == nil or value == CDM.INHERIT_ZOOM then return global or CDM.DEFAULT_ZOOM end
    return value
end

-- Flat squares at zoom 6 use a 7% trim per side.
-- The standard zoom 8 keeps 8% with or without a stroke. Interpolate down
-- to the explicit full-art setting, preserving the borderless rim guard.
function CDM.IconCrop(zoom, border, timer)
    if not zoom or zoom == CDM.INHERIT_ZOOM then zoom = CDM.DEFAULT_ZOOM end
    local normal = .08
    if zoom == CDM.DEFAULT_ZOOM then return normal end
    if not timer and zoom >= 20 then return zoom / 200 end
    if zoom < CDM.DEFAULT_ZOOM then
        if border and not timer then
            if zoom <= 6 then return .07 * (zoom / 6) end
            return .07 + (normal - .07) * (zoom - 6) / (CDM.DEFAULT_ZOOM - 6)
        end
        return .0625 + (normal - .0625) * zoom / CDM.DEFAULT_ZOOM
    end
    local limit = timer and 30 or 20
    return normal + (limit / 200 - normal) * (zoom - CDM.DEFAULT_ZOOM) / (limit - CDM.DEFAULT_ZOOM)
end

-- Older layouts stored a shared zoom on Essential, Utility and Buffs
-- separately. Keep that value as the starting point for the global slider.
-- A different value on an individual bar remains an override.
local function SharedZoom(config, edited)
    local zoom = config.ess_zoom
    if zoom == config.uti_zoom and zoom == config.buf_zoom then return zoom end
    -- One edited bar can sit alongside four untouched copies of a preset.
    if not edited then return end
    local count, common = 0
    for _, key in ipairs({ "ess_zoom", "uti_zoom", "buf_zoom", "def_zoom", "ext_zoom" }) do
        if not edited[key] then
            if count > 0 and common ~= config[key] then return end
            count, common = count + 1, config[key]
        end
    end
    if count == 4 then return common end
end
local function AdoptZoom(config, edited)
    local old = config.globalZoom == nil
    local common = SharedZoom(config, edited)
    if type(common) ~= "number" or common < 0 or common > 30 then common = nil end
    if old then config.globalZoom = common or CDM.DEFAULT_ZOOM end
    for _, keys in pairs(CDM.KEYS) do
        local value = config[keys.zoom]
        if value ~= nil and not (edited and edited[keys.zoom]) and (value == common or old and value == CDM.DEFAULT_ZOOM) then
            config[keys.zoom] = CDM.INHERIT_ZOOM
        end
    end
    if old and config.assistIconZoom == CDM.DEFAULT_ZOOM and not (edited and edited.assistIconZoom) then
        config.assistIconZoom = CDM.INHERIT_ZOOM
    end
end
local function PrepareZoom(config)
    if config.globalZoom == nil then AdoptZoom(config) end
end

-- A profile saved by the first slider build already has globalZoom.
-- Repair its duplicated values once, never on a subsequent profile load.
function NS.MigrateCooldownZoom(modules, db)
    local config = modules.cooldownManager
    if type(config) ~= "table" then return end
    local state = type(db.moduleState) == "table" and db.moduleState.cooldownManager
    local edited = type(state) == "table" and type(state.edited) == "table" and state.edited
    AdoptZoom(config, edited)
end

-- Blizzard's Cooldown Manager API exists on Retail and Forever. The data
-- strings need MSUF's codec, which older MSUF builds do not export.
local function Available()
    if type(_G.MSUF_EncodeCompactTable) ~= "function" or type(_G.MSUF_TryDecodeCompactString) ~= "function" then
        return false, "Update MSUF to use Cooldown Manager"
    end
    return true
end
CDM.Available = Available

local CENTERED = "CooldownManagerCentered"
B.Module("cooldownManager", {
    title = "Cooldown Manager",
    description = "Blizzard's cooldowns, buffs and buff bars on fast MSUF bars, with custom bars, glows and sounds.",
    core = true, page = "suite_cooldownManager", available = Available, prepareConfig = PrepareZoom,
    conflicts = { CENTERED, "EllesmereUICooldownManager", "Ayije_CDM", "SkironCooldownManager",
        "QUI_CDM", "BetterCooldownManager", "MidnightCooldownManager", "ArcUI" },
    cvars = { cooldownViewerEnabled = true },
    -- Centered enables the viewer at login, even when our previous session already left it on.
    cvarTakenOver = function(key, entry)
        return key == "cooldownViewerEnabled" and entry.before == "0" and entry.applied == "1"
            and NS.Client.IsAddOnLoaded(CENTERED) and NS.PublicText(C_AddOns.GetAddOnMetadata(CENTERED, "Version")) == "6.1.1"
    end,
    -- A global look recolors texts, borders, glows and bars from its palette.
    look = {
        extra = function(values, lookIndex)
            local palette = NS.DataTextLooks[lookIndex]
            values.cdColor, values.stackColor, values.keybindColor = palette.value, palette.value, palette.value
            for _, slot in ipairs(CDM.SLOTS) do
                local keys = CDM.KEYS[slot.key]
                if keys.borderColor then values[keys.borderColor] = palette.border end
                if keys.glowColor then values[keys.glowColor] = palette.accent end
                if keys.barColor then values[keys.barColor] = palette.accent end
            end
        end,
    },
})
local id = "cooldownManager"

local native = NS.CatalogBuild.ForAddon("MSUF_Suite_Modules").Module("nativeCooldownVisibility", {
    title = "Hide Blizzard's Cooldown Manager when off",
    description = "Keeps Blizzard's Cooldown Manager bars out of the layout while Cooldown Manager is off.",
    page = "suite_cooldownManager", optIn = true, defaultEnabled = false, follows = id,
    cvars = { cooldownViewerEnabled = true },
    conflicts = NS.SuiteCatalog[id].conflicts,
})
native.rules.enabled.label = native.title

------------------------------------------------------------------ slots
-- Bar kinds, the values of the "Bar type" choice: cooldown icons, aura
-- (buff) icons and aura bars. Categories are Enum.CooldownViewerCategory
-- values the built-in bars follow (runtime Catalog.lua BAR_OF mirrors them).
-- Essential also takes the equipment slot pool (7, trinkets), after its own
-- entries in Blizzard's order.
CDM.KIND = { COOLDOWN = 1, AURA_ICON = 2, AURA_BAR = 3 }
local KIND = CDM.KIND
-- The "Show" choice of a bar.
CDM.VIS = { ALWAYS = 1, COMBAT = 2, COMBAT_OR_TARGET = 3, HIDDEN = 4, OUT_OF_COMBAT = 5 }
-- Hide conditions with a macro conditional, in driver order (runtime
-- Visibility.lua; CDMInspection.lua asks the same conditions). A raid can
-- also count as group:party, hence the second condition of "hideParty".
CDM.HIDE_MACROS = { { suffix = "hideResting", macro = "[resting]" }, { suffix = "hideSolo", macro = "[nogroup]" },
    { suffix = "hideFlying", macro = "[flying]" }, { suffix = "hideDead", macro = "[@player,dead]" },
    { suffix = "hideRaid", macro = "[group:raid]" }, { suffix = "hideParty", macro = "[group:party,nogroup:raid]" },
    { suffix = "hideNoTarget", macro = "[@target,noexists]" }, { suffix = "hideNoEnemy", macro = "[@target,noharm]" } }
-- "Hide outside instances": the IsInInstance types that count as inside.
CDM.INSTANCES = { party = true, raid = true, scenario = true, pvp = true, arena = true }
-- The bar's "Text on top" choice.
CDM.TEXT_TOP = { STACKS = 1, COUNTDOWN = 2 }
-- The family of a Blizzard catalog entry: cooldown spells (Essential,
-- Utility, equipment and potion pools) or auras (tracked buffs and bars).
CDM.FAMILY = { COOLDOWN = 1, AURA = 2 }
-- The bar's layout choices; each value is the saved index of the choice's
-- label list. "New rows" grow down or up (a vertical bar: right or left),
-- "Alignment" places each row, "Attach side" the bar next to its target.
CDM.GROW = { DOWN = 1, UP = 2 }
CDM.ALIGN = { CENTER = 1, START = 2, END = 3 }
CDM.SIDE = { BELOW = 1, ABOVE = 2, LEFT = 3, RIGHT = 4 }
-- "Attach to": free, then another bar (its slot index plus FREE), then
-- MSUF's player and target frames, then any other frame by name (append-only:
-- saved indices keep their meaning). "Send excess cooldowns to": off, then a
-- bar the same way (slot index plus OFF).
CDM.ANCHOR = { FREE = 1 }
CDM.OVERFLOW = { OFF = 1 }
-- Aura bars: "Bar direction" (the timer drains or fills) and "Icon side".
CDM.BAR_FILL = { DRAIN = 1, FILL = 2 }
CDM.BAR_ICON_SIDE = { LEFT = 1, RIGHT = 2 }
-- "Blizzard's cooldown bars": turned off, or running invisibly.
CDM.BLIZZARD = { OFF = 1, INVISIBLE = 2 }
-- preset: "defensives" fills the bar with the class's defensive cooldowns
-- (runtime Presets.lua) until the user edits its list; "racials" appends the
-- character's racial to the bar's Blizzard entries (potions and healthstones).
CDM.SLOTS = {
    { key = "ess", title = "Essential cooldowns", kind = KIND.COOLDOWN, builtin = true, categories = { 0, 7 } },
    { key = "uti", title = "Utility cooldowns", kind = KIND.COOLDOWN, builtin = true, categories = { 1 } },
    { key = "def", title = "Defensives", kind = KIND.COOLDOWN, builtin = true, categories = {}, preset = "defensives" },
    { key = "ext", title = "Potions and racials", kind = KIND.COOLDOWN, builtin = true, categories = { 5 },
        preset = "racials" },
    { key = "buf", title = "Buffs", kind = KIND.AURA_ICON, builtin = true, categories = { 2, 4, 6, 8 } },
    { key = "bar", title = "Buff bars", kind = KIND.AURA_BAR, builtin = true, categories = { 3 } },
}
for i = 1, 6 do
    CDM.SLOTS[#CDM.SLOTS + 1] = { key = "c" .. i, title = NS.Text("Custom bar %d"):format(i), custom = true, categories = {} }
end
CDM.SLOT_INDEX = {}
for i, slot in ipairs(CDM.SLOTS) do CDM.SLOT_INDEX[slot.key] = i end
-- The "Attach to" value of another bar.
local function AttachTo(key) return CDM.SLOT_INDEX[key] + CDM.ANCHOR.FREE end
CDM.POINTS = NS.AnchorPoints
local POINT_LABELS = NS.AnchorLabels
-- Attach targets: 1 free, 2..#SLOTS+1 another bar, then MSUF's unit frames.
local ANCHOR_LABELS = { "Free" }
local OVERFLOW_LABELS = { "Off" }
for i, slot in ipairs(CDM.SLOTS) do ANCHOR_LABELS[i + 1] = slot.title end
for i, slot in ipairs(CDM.SLOTS) do OVERFLOW_LABELS[i + 1] = slot.title end
local PLAYER_ANCHOR, TARGET_ANCHOR, OTHER_ANCHOR = #ANCHOR_LABELS + 1, #ANCHOR_LABELS + 2, #ANCHOR_LABELS + 3
ANCHOR_LABELS[PLAYER_ANCHOR], ANCHOR_LABELS[TARGET_ANCHOR] = "Player frame", "Target frame"
ANCHOR_LABELS[OTHER_ANCHOR] = "Other frame"
CDM.ANCHOR_LABELS = ANCHOR_LABELS
CDM.FRAME_ANCHORS = { [PLAYER_ANCHOR] = "player", [TARGET_ANCHOR] = "target" }
-- "Other frame": the global frame named by the bar's "Frame name" (runtime
-- FrameAnchors.lua follows its rectangle like MSUF's own frames).
CDM.OTHER_ANCHOR = OTHER_ANCHOR

------------------------------------------------------------------ module rules
local SPEC_LAYOUT_TIP = "Each specialization keeps its own bar positions, attachments, rows and sizes."
local AUTO_TIP, OFF_TIP = "0 = automatic", "0 = off"
local TEXT_LAYER_TIP = "Keep the text with the bar or choose a layer from 1 to 30."
local COUNTDOWN_LAYER_TIP =
    "Keep the timer and swipe with the bar or choose a layer from 1 to 30."
local function ZoomOverride(key, label)
    return B.Tooltip(Number(key, label, CDM.INHERIT_ZOOM, CDM.INHERIT_ZOOM, 30),
        "Move the slider all the way left to use the zoom from All bars.")
end
-- A key of MSUF's border styles (HostBridge.BorderStyles); "" takes the texture from All bars.
local function BorderTexture(key, label, default)
    local rule = String(key, label, default, 260)
    rule.border, rule.defaultLabel = "style", default == "" and "Same as All bars" or nil
    return rule
end
B.Section(id, "general", "General", {
    Number("globalScale", "Global Scaling", 100, 50, 150),
    Number("globalZoom", "Icon Zoom", CDM.DEFAULT_ZOOM, 0, 30),
    BorderTexture("globalBorderTexture", "Border texture", "SOLID"),
    Choice("blizzard", "Blizzard's Cooldown Manager", CDM.BLIZZARD.OFF, { "Turn off (fastest)", "Keep running invisibly" }),
    B.Tooltip(Bool("raidEssentials", "Use MSUF cooldown profiles by specialization", true),
        "Uses MSUF's spell lists per specialization; keeps your changes and does not switch Suite profiles."),
    Bool("showGCD", "Show the global cooldown on icons", false),
    Bool("animateNewIcons", "Animate icons", false),
    Bool("readyGlowCombat", "Ready glows only in combat", true),
    Bool("pulseCombat", "Pulse only in combat", true),
    Number("pulseSize", "Ready pulse size", 96, 32, 256),
    Number("pulseX", "Ready pulse horizontal position", 0, -2000, 2000),
    Number("pulseY", "Ready pulse vertical position", 120, -1000, 1000),
    Number("pulseHold", "Ready pulse hold time (seconds)", 0.5, 0.1, 3, 0.1),
    Choice("pulseMotion", "Pulse animation", 1, { "Pop and fade", "Fade only", "Shrink" }),
    Bool("pulseName", "Show spell name", false),
    Bool("pulseCount", "Show charges on pulse", false),
    Bool("allGlowsCombat", "All glows only in combat", false),
    B.Tooltip(Bool("pressFeedback", "Show action bar presses on cooldown icons", false), "Needs the MSUF Suite action bars."),
    Bool("potionStockIcon", "Show a stocked potion on potion category icons", false),
    B.Tooltip(Bool("assistIcon", "Standalone assisted combat icon", false),
        "Needs Assisted Combat Highlight on in the game's Combat options."),
    Bool("assistIconKeybind", "Assisted icon keybind badge", true),
    Bool("assistIconGCD", "Assisted icon global cooldown swipe", true),
    Bool("keybindStable", "Keep key labels stable across action pages and forms", true),
    Number("assistIconSize", "Assisted icon size", 48, 20, 96),
    Number("assistIconX", "Assisted icon X", 0, -4000, 4000),
    Number("assistIconY", "Assisted icon Y", -180, -3000, 3000),
    Choice("assistIconVis", "Assisted icon visibility", CDM.VIS.ALWAYS, { "Always", "In combat", "In combat or with a target" }),
    Number("assistIconAlpha", "Assisted icon opacity (%)", 100, 0, 100),
    Number("assistIconBorder", "Assisted icon border size", 0, 0, 6),
    BorderTexture("assistIconBorderTexture", "Assisted icon border texture", ""),
    Color("assistIconBorderColor", "Assisted icon border color", "000000"),
    ZoomOverride("assistIconZoom", "Assisted icon zoom (%)"),
    B.Tooltip(Number("assistIconKeySize", "Assisted icon keybind text size", 0, 0, 40), AUTO_TIP),
    Choice("assistIconKeyPos", "Assisted icon keybind position", 9, POINT_LABELS),
    Choice("assistIconAnchor", "Assisted icon attachment", 1, { "Free", "Essential cooldowns", "Player frame" }),
    Bool("muteSounds", "Mute Cooldown Manager sounds", false),
    Choice("soundChannel", "Sound channel", 1, { "Master", "Sound effects", "Dialog" }),
    B.Tooltip(Bool("specPositions", "Save bar layout per specialization", true), SPEC_LAYOUT_TIP),
})
B.TextSection(id, {
    Color("cdColor", "Countdown color", "ffffff"),
    Color("stackColor", "Charges and stacks color", "ffffff"),
    Color("keybindColor", "Keybind color", "ffffff"),
    B.Tooltip(Number("thresholdSeconds", "Warning countdown below (seconds)", 0, 0, CDM.COUNTDOWN_MAX, CDM.COUNTDOWN_STEP), OFF_TIP),
    Color("thresholdColor", "Warning countdown color", "ff5a3c"),
    B.Tooltip(Number("tenthsSeconds", "Show tenths below (seconds)", 0, 0, CDM.COUNTDOWN_MAX, CDM.COUNTDOWN_STEP), OFF_TIP),
    B.Tooltip(Number("urgentSeconds", "Urgent warning below (seconds)", 0, 0, 10), OFF_TIP),
    Color("urgentColor", "Urgent warning color", "ff2020"),
})
-- Bar text inherits the shared font until its own switch is on. The pulse
-- and the two Forever totem hints keep their original, independent faces.
CDM.TEXT_STYLES = {
    { prefix = "cd", title = "Countdown", label = "Countdown font", override = "Customize the countdown font" },
    { prefix = "stack", title = "Charges and stacks", label = "Charges and stacks font", override = "Customize the stack font" },
    { prefix = "keybind", title = "Keybind", label = "Keybind font", override = "Customize the keybind font" },
    { prefix = "barName", title = "Bar name", label = "Bar name font", override = "Customize the bar name font" },
    { prefix = "assistIconKey", title = "Assisted icon keybind", label = "Assisted icon keybind font",
        override = "Customize the assisted icon keybind font", gate = "assistIconKeybind" },
    { prefix = "pulseName", title = "Spell name on pulse", label = "Pulse spell name font", gate = "pulseName", object = "GameFontNormal" },
    { prefix = "pulseCount", title = "Charges on pulse", label = "Pulse charges font", gate = "pulseCount", object = "GameFontNormal" },
    { prefix = "totemCoverage", title = "Totem coverage", label = "Totem coverage font", totem = true, object = "GameFontHighlightSmall" },
    { prefix = "totemPulse", title = "Totem pulse", label = "Totem pulse font", totem = true },
}
do
    local function BarNameColor()
        return NS.RGB(NS.Suite.Config(id).cdColor)
    end
    local colors = {
        barName = Color("barNameColor", "Bar name color", "", BarNameColor),
        assistIconKey = Color("assistIconKeyColor", "Assisted icon keybind color", "ffffff"),
        pulseName = Color("pulseNameColor", "Pulse spell name color", "ffffff"),
        pulseCount = Color("pulseCountColor", "Pulse charges color", "ffffff"),
        totemCoverage = Color("totemCoverageColor", "Totem coverage color", "ffffff"),
        totemPulse = Color("totemPulseColor", "Totem pulse color", "99f2ff"),
    }
    local shaman = false
    if NS.Client.isForever and UnitClass then
        local _, class = UnitClass("player")
        shaman = NS.Public(class) and class == "SHAMAN"
    end
    for _, spec in ipairs(CDM.TEXT_STYLES) do
        local key = spec.prefix .. "Font"
        spec.key, spec.hidden = key, spec.totem and not shaman or nil
        local function Add(rule)
            rule.hidden = spec.hidden
            B.Add(id, rule, "text", "Text")
        end
        local gate = spec.gate
        if spec.override then
            spec.switch = key .. "Override"
            local toggle = Bool(spec.switch, spec.override, false)
            toggle.enableKey = gate
            Add(toggle)
            gate = spec.switch
        end
        local font = B.Font(key, spec.label)
        if spec.override then font.defaultLabel = "Same as All bars"
        elseif spec.object then font.defaultLabel = "Blizzard font" end
        font.enableKey = gate
        Add(font)
        B.AddTextStyle(function(rule)
            if not rule.enableKey then rule.enableKey = gate end
            Add(rule)
        end, key, spec.object and 100 or nil, spec.object and 1 or 2)
        local color = colors[spec.prefix]
        if color then
            color.enableKey = spec.gate
            Add(color)
            spec.color = color.key
        end
        spec.fields = (spec.switch and (spec.switch .. " ") or "") .. key .. " " .. key .. "Outline " .. key .. "Rendering "
            .. key .. "Shadow " .. key .. "ShadowOpacity " .. key .. "ShadowDistance" .. (spec.color and " " .. spec.color or "")
    end
end
B.Section(id, "data", "Data", {
    String("listsData", "Bar contents", "", 60000),
    String("barStyles", "Saved bar styles", "", 60000),
    String("spellsData", "Per-spell choices", "", 60000),
    Bool("captured", "Blizzard layout captured", false),
    Number("defaultsVersion", "Defaults version", 0, 0, 1000),
    Bool("essOnViewer", "Essential bar x/y are an offset from Blizzard's bar", false),
    String("positionsData", "Bar layouts by specialization", "", 60000),
    -- Bars a profile variant fills for one specialization (CDM.VariantLists).
    String("variantLists", "Bar contents", "", 60000),
    -- The other WoW version's cooldown manager, parked for profile strings
    -- (ProfileClients.lua): Retail and WoW Forever keep their own.
    String("clientParked", "Cooldown manager of the other WoW version", "", 200000),
})
-- Saved settings older than this are migrated once, because stored values
-- never follow a changed default on their own. 1: every bar setting takes
-- its current default (bar contents and per-spell choices stay). 2: x/y of
-- attached bars became offsets from their anchor, so they start at zero.
-- 3: free bars count from the screen center instead of the same UIParent
-- point (converted in place; unused custom bars start in the middle).
-- A new version that changes what x/y mean converts or drops the layouts
-- positionsData keeps for the other specializations as well.
CDM.DEFAULTS_VERSION = 3
CDM.DEFAULTS_KEEP = { enabled = true, raidEssentials = true, listsData = true, barStyles = true, spellsData = true, captured = true, defaultsVersion = true,
    clientParked = true, essOnViewer = true, specPositions = true }

------------------------------------------------------------------ per-slot rules
-- Defaults per slot: one centered stack (Essential, Utility under it, Buffs
-- and Buff bars below that; MSUF's class resource sits on top when MSUF
-- follows these bars) plus two rows on MSUF's player frame: Defensives flush
-- right above it, Potions and racials flush left below it. Icons are 10:9.
-- The Essential position is taken once from Blizzard's bar on first use, or
-- set just below the screen center for the player's screen (runtime).
-- Gaps clear MSUF's default player debuff row (above the frame) and player
-- castbar (below it); Essential starts under that castbar.
-- x/y of a free bar are its position; of an attached bar, an offset from
-- the attach point.
local FREE, BELOW, ABOVE = CDM.ANCHOR.FREE, CDM.SIDE.BELOW, CDM.SIDE.ABOVE
local DOWN, UP = CDM.GROW.DOWN, CDM.GROW.UP
local D = {
    ess = { on = true, anchor = FREE, side = BELOW, gap = 2, x = 0, y = -222, size = 40, height = 90, perRow = 9,
        grow = DOWN, usable = true, range = true, swipeAlpha = 70 },
    uti = { on = true, anchor = AttachTo("ess"), side = BELOW, gap = 2, x = 0, y = 0, size = 32, height = 90, perRow = 12,
        grow = DOWN, usable = true, range = true, swipeAlpha = 70 },
    def = { on = true, anchor = PLAYER_ANCHOR, side = ABOVE, gap = 44, align = CDM.ALIGN.END, x = 0, y = 0, size = 32,
        height = 90, perRow = 10, grow = UP, usable = true, range = false, swipeAlpha = 70 },
    ext = { on = true, anchor = PLAYER_ANCHOR, side = BELOW, gap = 22, align = CDM.ALIGN.START, x = 0, y = 0, size = 28,
        height = 90, perRow = 10, grow = DOWN, usable = false, range = false, swipeAlpha = 70 },
    buf = { on = true, anchor = AttachTo("uti"), side = BELOW, gap = 4, x = 0, y = 0, size = 30, height = 90, perRow = 10,
        grow = DOWN, swipeAlpha = 60 },
    bar = { on = true, anchor = AttachTo("buf"), side = BELOW, gap = 4, x = 0, y = 0, size = 20, perRow = 1, grow = DOWN,
        swipeAlpha = 60 },
}
local CUSTOM = { on = false, anchor = FREE, side = BELOW, gap = 4, x = 0, y = 0, size = 36, perRow = 10, grow = DOWN,
    usable = true, range = true, swipeAlpha = 70 }

-- Groups by kind; custom slots carry every group because their kind changes.
local GROUPS = { common = true, icon = { [KIND.COOLDOWN] = true, [KIND.AURA_ICON] = true },
    cooldown = { [KIND.COOLDOWN] = true }, aura = { [KIND.AURA_ICON] = true, [KIND.AURA_BAR] = true },
    bar = { [KIND.AURA_BAR] = true } }
local function Has(slot, group)
    if slot.custom or group == "common" then return true end
    return GROUPS[group][slot.kind] == true
end

CDM.KEYS = {}
CDM.SUFFIXES = {}
-- The glow styles (K.GLOW): of the glows and of the pandemic window.
-- Append-only: Pixel and Autocast (lines or sparks travelling around the
-- border, CDM.LINE_STYLES) came last.
local GLOW_STYLES = B.GlowStyles
CDM.LINE_STYLES = { [5] = true, [6] = true }
-- The active buff swipe's color as it always was (the runtime keeps its
-- exact gold for this value).
CDM.AURA_SWIPE = "ffd100"
local INSTANCE_TIP = "Dungeons, raids, delves and scenarios, battlegrounds and arenas count as instances."
local HIDDEN_ALPHA_TIP = "0 = hidden; above 0 the bar fades to this opacity."
local HOVER_TIP = "Pointing at a hidden or faded bar shows it; clicks still pass through."
local FADE_TIP = "Fade duration when hiding or showing; 0 = switch at once."
local FRAME_NAME_TIP = "A frame's global name, for example ChatFrame1; the bar follows its place and size."
local BAR_WIDTH_TIP = "0 = width of the bar or frame this bar is attached to."
-- The bar's and the assisted icon's positions are set in Edit Mode; the page
-- hides these rows and keeps them for search, reset and copy.
local ICON_POSITION_HELP = "Set in Edit Mode: drag the icon or type X and Y in its popup."
local PROTOS = {}
local function Reg(suffix, rule)
    rule.suffix = suffix
    PROTOS[suffix] = rule
end
local function InitCommonProtos()
    local posHelp = "Set in Edit Mode: drag the bar or type X and Y in its popup."
    Reg("on", Bool("", "Show this bar", false))
    Reg("name", String("", "Bar name", "", 24))
    Reg("kind", Choice("", "Bar type", KIND.COOLDOWN, { "Cooldowns", "Buff icons", "Buff bars" }))
    Reg("x", Number("", "Horizontal position", 0, -4000, 4000))
    Reg("y", Number("", "Vertical position", 0, -3000, 3000))
    PROTOS.x.help, PROTOS.y.help = posHelp, posHelp
    PROTOS.name.editWhileOff = true
    Reg("anchor", Choice("", "Attach to", FREE, ANCHOR_LABELS))
    Reg("followCursor", Bool("", "Follow the cursor", false))
    Reg("mouseX", Number("", "Cursor offset X", 0, -500, 500))
    Reg("mouseY", Number("", "Cursor offset Y", -54, -500, 500))
    Reg("emptyX", Number("", "Extra X when no slots remain", 0, -500, 500))
    Reg("emptyY", Number("", "Extra Y when no slots remain", 0, -500, 500))
    Reg("anchorFrame", B.Tooltip(String("", "Frame name", "", 64), FRAME_NAME_TIP))
    Reg("side", Choice("", "Attach side", BELOW, { "Below", "Above", "Left", "Right" }))
    Reg("gap", Number("", "Attach gap", 4, 0, 100))
    Reg("alpha", Number("", "Opacity in combat (%)", 100, 0, 100, 5))
    Reg("oocAlpha", Number("", "Opacity out of combat (%)", 100, 0, 100, 5))
    Reg("vis", B.Tooltip(Choice("", "Show", CDM.VIS.ALWAYS,
        { "Always", "In combat", "In combat or with a target", "Hidden", "Out of combat" }),
        "This page and MSUF Edit Mode always show every bar."))
    Reg("hideMounted", Bool("", "Hide while mounted", false))
    Reg("hideVehicle", Bool("", "Hide in vehicles", true))
    Reg("hideResting", Bool("", "Hide while resting", false))
    Reg("hideSolo", Bool("", "Hide when not in a group", false))
    Reg("hideWorld", B.Tooltip(Bool("", "Hide outside instances", false), INSTANCE_TIP))
    Reg("hideFlying", Bool("", "Hide while flying", false))
    Reg("hideDead", Bool("", "Hide while dead", false))
    Reg("hideRaid", Bool("", "Hide in a raid group", false))
    Reg("hideParty", Bool("", "Hide in a party", false))
    Reg("hideNoTarget", Bool("", "Hide without a target", false))
    Reg("hideNoEnemy", Bool("", "Hide without an enemy target", false))
    Reg("hiddenAlpha", B.Tooltip(Number("", "Fade to opacity (%)", 0, 0, 100, 5), HIDDEN_ALPHA_TIP))
    Reg("hoverShow", B.Tooltip(Bool("", "Show on mouseover", false), HOVER_TIP))
    Reg("fadeTime", B.Tooltip(Number("", "Bar fade duration (seconds)", 0, 0, 2, 0.1), FADE_TIP))
    Reg("tooltips", Bool("", "Show tooltips", false))
    Reg("strata", Choice("", "Frame layer", 3, { "Background", "Low", "Medium", "High" }))
    Reg("layer", B.Tooltip(Number("", "MSUF layer", -1, -1, 30), "Auto or 1-30."))
    Reg("iconSkin", String("", "Icon skin", "DEFAULT", 64))
    Reg("digitsOnly", B.Tooltip(Bool("", "Numbers only", false),
        "Hide the artwork and keep the countdown and stacks."))
    Reg("showIconBorder", Bool("", "Show icon border", false))
    Reg("iconShape", Choice("", "Icon shape", 1, NS.IconShapeLabels))
    Reg("shareContents", B.Tooltip(Bool("", "Share this group's contents across specializations", false),
        "Starts a separate list; turning it off brings back each spec's own list."))
end
local function InitIconProtos()
    Reg("size", Number("", "Icon size", 36, 12, 96))
    Reg("height", Number("", "Icon height (%)", 100, 40, 100, 5))
    Reg("spacing", Number("", "Icon spacing", 2, -2, 30))
    Reg("perRow", Number("", "Icons per row", 10, 1, 40))
    Reg("maxIcons", B.Tooltip(Number("", "Maximum icons", 0, 0, 40), "0 = all; limits the whole bar, not each row."))
    Reg("vertical", Bool("", "Vertical", false))
    Reg("align", Choice("", "Alignment", CDM.ALIGN.CENTER, { "Center", "Start", "End" }))
    Reg("centerFirst", B.Tooltip(Bool("", "Keep first icon centered", false),
        "Needs Center alignment; icons alternate around the first one."))
    Reg("grow", Choice("", "New rows", DOWN, { "Down", "Up" }))
    Reg("zoom", ZoomOverride("", "Icon zoom (%)"))
    Reg("border", Number("", "Border", 1, 0, 4))
    Reg("borderTexture", BorderTexture("", "Border texture", ""))
    Reg("borderColor", Color("", "Border color", "000000"))
    Reg("borderClass", Bool("", "Class-colored border", false))
    Reg("cdText", Bool("", "Show countdown", true))
    Reg("stackText", Bool("", "Show charges and stacks", true))
    Reg("textTop", Choice("", "Text on top", CDM.TEXT_TOP.STACKS, { "Stacks", "Countdown" }))
    Reg("cdSize", B.Tooltip(Number("", "Countdown size", 0, 0, 40), AUTO_TIP))
    Reg("cdX", Number("", "Countdown X", 0, -40, 40))
    Reg("cdY", Number("", "Countdown Y", 0, -40, 40))
    Reg("cdLayer", B.Tooltip(Number("", "Countdown layer", -1, -1, 30), COUNTDOWN_LAYER_TIP))
    Reg("stackSize", B.Tooltip(Number("", "Charges and stacks size", 0, 0, 40), AUTO_TIP))
    Reg("stackPos", Choice("", "Charges and stacks position", 9, POINT_LABELS))
    Reg("stackX", Number("", "Charges and stacks X", 0, -40, 40))
    Reg("stackY", Number("", "Charges and stacks Y", 0, -40, 40))
    Reg("stackLayer", B.Tooltip(Number("", "Charges and stacks layer", -1, -1, 30), TEXT_LAYER_TIP))
    Reg("swipeAlpha", Number("", "Swipe opacity (%)", 70, 0, 100, 5))
    Reg("swipeColor", Color("", "Swipe color", "000000"))
    Reg("swipeClass", Bool("", "Class-colored swipe", false))
    Reg("edge", Bool("", "Show the swipe edge", false))
end
local function InitCooldownProtos()
    local firstRowTip = "0 = same as the first row"
    local pulseTip = "Works even while this bar is hidden; size, place and time are under All bars > Animation."
    local masqueTip = "Skins this bar's cooldown icons with Masque; buff icons and timer bars keep their look."
    Reg("cooldownDuration", Bool("", "Display cooldowns as timer bars", false))
    Reg("desat", Bool("", "Desaturate on cooldown", true))
    Reg("cdAlpha", Number("", "Opacity on cooldown (%)", 100, 0, 100, 5))
    Reg("readyAlpha", Number("", "Opacity when ready (%)", 100, 0, 100, 5))
    Reg("blackCooldown", B.Tooltip(Bool("", "Black icon on cooldown", false),
        "The timer stays visible and the global cooldown alone never turns the icon black."))
    Reg("blackNoCharges", B.Tooltip(Bool("", "Black only at 0 charges", false),
        "At 1/2 charges the icon won't turn black. If WoW hides the count, the main cooldown decides."))
    Reg("itemQuality", Bool("", "Show crafting quality", false))
    Reg("itemCountRest", Bool("", "Hide item counts in combat", false))
    Reg("hideOutOfStock", Bool("", "Hide when out of stock", false))
    Reg("hideNoCharges", Bool("", "Hide when no charges are ready", false))
    Reg("hideReady", Bool("", "Hide icons that are ready", false))
    Reg("cooldownFixed", Bool("", "Keep hidden cooldown icons in fixed places", false))
    Reg("overflow", Choice("", "Send excess cooldowns to", CDM.OVERFLOW.OFF, OVERFLOW_LABELS))
    Reg("laterPerRow", B.Tooltip(Number("", "Icons in later rows", 0, 0, 40), firstRowTip))
    Reg("laterSize", B.Tooltip(Number("", "Later row icon size", 0, 0, 96), firstRowTip))
    Reg("procGlow", Bool("", "Spell alert glow", true))
    Reg("readyGlow", Bool("", "Glow when ready", false))
    Reg("readyResources", Bool("", "Ready glow requires enough resources", false))
    Reg("fullChargeGlow", Bool("", "Glow when all charges are ready", false))
    Reg("glowStyle", Choice("", "Glow style", 1, GLOW_STYLES))
    Reg("glowTint", Bool("", "Tint glows", false))
    Reg("glowColor", Color("", "Glow color", "ffd200"))
    Reg("usable", Bool("", "Color unusable spells", true))
    Reg("range", Bool("", "Color out-of-range spells", true))
    Reg("usableColor", Color("", "Usable color", "ffffff"))
    Reg("rangeColor", Color("", "Out-of-range color", "cc2e2e"))
    Reg("showAura", Bool("", "Show active buff duration", true))
    Reg("auraSwipeColor", Color("", "Active buff swipe color", CDM.AURA_SWIPE))
    Reg("charges", Bool("", "Show charges", true))
    Reg("chargeSwipe", Bool("", "Show recharge swipe", false))
    Reg("chargeEdge", Bool("", "Show recharge edge", true))
    Reg("keybind", Bool("", "Show keybinds", false))
    Reg("keybindSize", B.Tooltip(Number("", "Keybind size", 0, 0, 30), AUTO_TIP))
    Reg("keybindPos", Choice("", "Keybind position", 3, POINT_LABELS))
    Reg("keybindBadge", Bool("", "Keybind badge", false))
    Reg("keybindBackground", Color("", "Keybind badge background", "101010"))
    Reg("keybindBorder", Color("", "Keybind badge border", "808080"))
    Reg("keybindPadding", Number("", "Space around keybind", 2, 0, 8))
    Reg("assist", Bool("", "Highlight the assisted combat suggestion", false))
    Reg("kickMark", B.Tooltip(Bool("", "Glow the interrupt while the target's cast can be interrupted", false),
        "Needs per-interrupt readiness from MSUF."))
    Reg("bling", Bool("", "Flash when ready", false))
    Reg("readyPulse", B.Tooltip(Bool("", "Pulse ready cooldowns in the screen center", false), pulseTip))
    Reg("readyTrigger", Choice("", "Charge trigger", 1, { "Each charge", "First available", "Fully charged" }))
    Reg("flashStyle", Choice("", "Flash style", 1, { "Blizzard", "Soft flash", "Border", "Starburst", "Light sweep" }))
    Reg("flashTime", Number("", "Flash duration", 0.35, 0.15, 0.8, 0.05))
    Reg("flashColor", Color("", "Flash color", "f6e1ff"))
    Reg("masque", B.Tooltip(Bool("", "Skin icons with Masque", false), masqueTip))
end
-- Every bar marks the pandemic window: aura bars on their auras, cooldown
-- bars on the aura their icons show, as Blizzard's Cooldown Manager does.
local function InitAuraBarProtos()
    local pandemicTip = "The time in which refreshing a buff or debuff keeps its remaining duration."
    Reg("showMissing", Bool("", "Show missing buffs dimmed", false))
    Reg("keepSlots", Bool("", "Keep buffs in fixed places", false))
    Reg("auraGlow", Bool("", "Glow while active", false))
    Reg("pandemic", B.Tooltip(Bool("", "Highlight the pandemic window", true), pandemicTip))
    Reg("pandemicStyle", Choice("", "Pandemic window style", 4, GLOW_STYLES))
    Reg("pandemicColor", Color("", "Pandemic window color", "ff4d26"))
    Reg("pandemicSize", Number("", "Pandemic window thickness", 2, 1, 8))
    Reg("glowLines", Number("", "Glow lines", 8, 1, 16))
    Reg("glowThickness", Number("", "Glow thickness", 2, 1, 6))
    Reg("glowSpeed", Number("", "Glow speed (%)", 100, 25, 400, 5))
    Reg("barWidth", B.Tooltip(Number("", "Bar width", 200, 0, 480), BAR_WIDTH_TIP))
    Reg("barHeight", Number("", "Bar height", 18, 8, 48))
    Reg("barTexture", Texture("", "Bar texture"))
    Reg("barColor", Color("", "Bar color", NS.Client.isForever and "d8b66a" or "e8b855"))
    Reg("barClass", Bool("", "Class-colored bars", true))
    Reg("barBgAlpha", Number("", "Bar background opacity (%)", 55, 0, 100, 5))
    Reg("barIcon", Bool("", "Show icon", true))
    Reg("barIconSide", Choice("", "Icon side", CDM.BAR_ICON_SIDE.LEFT, { "Left / top", "Right / bottom" }))
    Reg("barName", Bool("", "Show name", true))
    Reg("barTime", Bool("", "Show time", true))
    Reg("barFill", Choice("", "Timer progress", CDM.BAR_FILL.DRAIN, { "Drain", "Fill" }))
    Reg("barSmooth", Bool("", "Smooth filling", false))
    Reg("fillAxis", Choice("", "Fill direction", 1, { "Left to right", "Right to left", "Bottom to top", "Top to bottom" }))
    Reg("barSpark", Bool("", "Show a spark", false))
    Reg("barStacks", Bool("", "Fill buff bars by stacks", false))
    Reg("barChargeSegments", Bool("", "Separate cooldown charges into segments", false))
    Reg("barChargeDim", Bool("", "Darken the recharging segment", true))
    Reg("barStackMax", Number("", "Maximum stacks", 10, 1, 99))
    Reg("barStackEach", Bool("", "Mark every stack", true))
    Reg("barStackMarks", String("", "Stack markers (numbers separated by commas)", "", 240))
    Reg("barStackColorAt", B.Tooltip(Number("", "Change bar color from stacks", 0, 0, 99), OFF_TIP))
    Reg("barStackColor", Color("", "Stack threshold bar color", "ff6633"))
    Reg("barStackColorAt2", B.Tooltip(Number("", "Second color from stacks", 0, 0, 99), OFF_TIP))
    Reg("barStackColor2", Color("", "Second stack color", "ffcc33"))
    Reg("barStackColorAt3", B.Tooltip(Number("", "Third color from stacks", 0, 0, 99), OFF_TIP))
    Reg("barStackColor3", Color("", "Third stack color", "33dd88"))
end
InitCommonProtos()
InitIconProtos()
InitCooldownProtos()
InitAuraBarProtos()

local ORDERS = {
    common = {
        "on", "name", "kind", "x", "y", "anchor", "anchorFrame", "followCursor", "mouseX", "mouseY", "emptyX", "emptyY", "side", "gap",
        "alpha", "oocAlpha", "vis", "hideMounted", "hideVehicle", "hideResting", "hideSolo", "hideWorld", "hideFlying", "hideDead",
        "hideRaid", "hideParty", "hideNoTarget", "hideNoEnemy",
        "hiddenAlpha", "hoverShow", "fadeTime", "tooltips", "strata", "layer", "iconSkin", "showIconBorder", "iconShape", "digitsOnly",
    },
    icon = {
        "size", "height", "spacing", "perRow", "maxIcons", "vertical", "align", "centerFirst", "grow", "zoom",
        "border", "borderTexture", "borderColor", "borderClass", "cdText", "stackText", "textTop", "cdSize", "cdX", "cdY", "cdLayer",
        "stackSize", "stackPos", "stackX", "stackY", "stackLayer",
        "swipeAlpha", "swipeColor", "swipeClass", "edge",
    },
    cooldown = {
        "blackCooldown", "blackNoCharges", "itemQuality", "itemCountRest", "cooldownDuration", "desat", "cdAlpha", "readyAlpha", "hideReady",
        "hideOutOfStock", "hideNoCharges", "cooldownFixed", "overflow",
        "laterPerRow", "laterSize", "procGlow", "readyGlow", "readyResources", "fullChargeGlow", "glowStyle",
        "glowTint", "glowColor", "usable", "usableColor", "range", "rangeColor", "showAura", "auraSwipeColor", "charges",
        "chargeSwipe", "chargeEdge", "keybind", "keybindSize", "keybindPos", "keybindBadge", "keybindBackground",
        "keybindBorder", "keybindPadding", "assist", "kickMark", "readyTrigger", "masque",
    },
    ready = { "bling", "readyPulse", "flashStyle", "flashTime", "flashColor" },
    auraOnly = { "showMissing", "keepSlots", "auraGlow" },
    auraShared = { "pandemic", "pandemicStyle", "pandemicColor", "pandemicSize", "glowLines", "glowThickness", "glowSpeed" },
    barText = { "grow", "zoom", "border", "borderTexture", "borderColor", "borderClass",
        "cdText", "cdLayer", "stackText", "stackLayer", "textTop" },
    bar = {
        "barWidth", "barHeight", "barTexture", "barColor", "barClass", "barBgAlpha", "barIcon", "barIconSide",
        "barName", "barTime", "barFill", "barSmooth", "fillAxis", "barSpark", "barStacks", "barChargeSegments", "barChargeDim",
        "barStackMax", "barStackEach", "barStackMarks", "barStackColorAt", "barStackColor",
        "barStackColorAt2", "barStackColor2", "barStackColorAt3", "barStackColor3",
    },
}

local function SlotDefault(suffix, d, slot)
    if suffix == "on" then return d.on
    elseif suffix == "kind" then return slot.kind or KIND.COOLDOWN
    elseif suffix == "x" or suffix == "y" or suffix == "anchor" or suffix == "side" or suffix == "gap"
        or suffix == "size" or suffix == "perRow" or suffix == "grow" or suffix == "swipeAlpha" then
        return d[suffix]
    elseif suffix == "height" then return d.height or 100
    elseif suffix == "align" then return d.align or CDM.ALIGN.CENTER
    elseif suffix == "usable" then return d.usable ~= false
    elseif suffix == "range" then return d.range ~= false
    elseif suffix == "keybind" then return d.keybind == true
    elseif suffix == "barWidth" then return slot.key == "bar" and 220 or 200
    elseif suffix == "barHeight" then return slot.key == "bar" and 20 or 18
    end
end

local REQ_VALUES = {
    center = { [CDM.ALIGN.CENTER] = true },
    border = { [3] = true, [4] = true },
    flash = { [2] = true, [3] = true, [4] = true, [5] = true },
    other = { [OTHER_ANCHOR] = true },
    attached = {},
}
for i = 2, #ANCHOR_LABELS do REQ_VALUES.attached[i] = true end

local function BuildSlotMetas()
    local builtinHidden = { name = true, kind = true }
    local enableSuffix = {
        blackNoCharges = "blackCooldown",
        mouseX = "followCursor", mouseY = "followCursor",
        cdSize = "cdText", cdX = "cdText", cdY = "cdText", cdLayer = "cdText", barTime = "cdText", stackSize = "stackText",
        stackPos = "stackText", stackX = "stackText", stackY = "stackText", stackLayer = "stackText", textTop = "stackText",
        keybindSize = "keybind", keybindPos = "keybind", keybindBadge = "keybind",
        keybindBackground = "keybindBadge", keybindBorder = "keybindBadge", keybindPadding = "keybindBadge",
        rangeColor = "range", auraSwipeColor = "showAura", flashColor = "bling",
        pandemicStyle = "pandemic", pandemicColor = "pandemic", pandemicSize = "pandemic",
        barIconSide = "barIcon", barChargeDim = "barChargeSegments",
        barStackMax = "barStacks", barStackEach = "barStacks", barStackMarks = "barStacks",
        barStackColorAt = "barStacks", barStackColor = "barStacks",
        barStackColorAt2 = "barStacks", barStackColor2 = "barStacks", barStackColorAt3 = "barStacks", barStackColor3 = "barStacks",
        glowColor = "glowTint", border = "showIconBorder", borderTexture = "showIconBorder", borderColor = "showIconBorder",
        borderClass = "showIconBorder", masque = "showIconBorder",
    }
    local disabledSuffix = {
        readyAlpha = "hideReady",
        borderColor = "borderClass", barColor = "barClass", swipeColor = "swipeClass", barStackMarks = "barStackEach",
    }
    local reqRole = {
        centerFirst = "reqCenter", pandemicSize = "reqPandemic", flashColor = "reqFlash",
        glowLines = "reqLines", glowThickness = "reqLines", glowSpeed = "reqLines",
        side = "reqAttached", gap = "reqAttached", anchorFrame = "reqOther",
    }
    PROTOS.iconSkin.hidden = true
    PROTOS.x.category, PROTOS.y.category = "advanced", "advanced"
    local builtinFn = function(ctx) return ctx.builtin or nil end
    local metas = {}
    for suffix, proto in pairs(PROTOS) do
        local enableSuf, disabledSuf = enableSuffix[suffix], disabledSuffix[suffix]
        metas[suffix] = B.ContextMeta(proto, "_s", {
            array = true, section = "key", sectionTitle = "title", extraField = "slot", extraCtxKey = "key",
            hidden = builtinHidden[suffix] and builtinFn or nil,
            enableTable = enableSuf and "keys" or nil, enableKey = enableSuf,
            disabledTable = disabledSuf and "keys" or nil, disabledKey = disabledSuf,
            requiresChoice = reqRole[suffix],
        })
    end
    return metas
end
local SLOT_METAS = BuildSlotMetas()

local function AppendGroup(list, p, orderList, d, slot, ctx, keys)
    for i = 1, #orderList do
        local suffix = orderList[i]
        local key = p .. suffix
        keys[suffix] = key
        CDM.SUFFIXES[suffix] = true
        list[#list + 1] = B.ContextRule(SLOT_METAS[suffix], key, ctx, SlotDefault(suffix, d, slot))
    end
end

local function BuildSlot(slot)
    local d, p, list, keys = D[slot.key] or CUSTOM, slot.key .. "_", {}, {}
    local ctx = { key = slot.key, title = slot.title, builtin = slot.builtin == true, keys = keys }
    AppendGroup(list, p, ORDERS.common, d, slot, ctx, keys)
    if slot.custom then
        local key = p .. "shareContents"
        keys.shareContents = key
        CDM.SUFFIXES.shareContents = true
        list[#list + 1] = B.ContextRule(SLOT_METAS.shareContents, key, ctx)
    end
    if Has(slot, "icon") then AppendGroup(list, p, ORDERS.icon, d, slot, ctx, keys) end
    if Has(slot, "cooldown") then AppendGroup(list, p, ORDERS.cooldown, d, slot, ctx, keys) end
    AppendGroup(list, p, ORDERS.ready, d, slot, ctx, keys)
    if Has(slot, "aura") then AppendGroup(list, p, ORDERS.auraOnly, d, slot, ctx, keys) end
    AppendGroup(list, p, ORDERS.auraShared, d, slot, ctx, keys)
    if Has(slot, "bar") or Has(slot, "cooldown") then
        if not Has(slot, "icon") then AppendGroup(list, p, ORDERS.barText, d, slot, ctx, keys) end
        AppendGroup(list, p, ORDERS.bar, d, slot, ctx, keys)
    end
    if keys.centerFirst then ctx.reqCenter = { key = keys.align, values = REQ_VALUES.center } end
    ctx.reqPandemic = { key = keys.pandemicStyle, values = REQ_VALUES.border }
    ctx.reqFlash = { key = keys.flashStyle, values = REQ_VALUES.flash }
    ctx.reqLines = { key = keys.glowStyle or keys.pandemicStyle, orKey = keys.glowStyle and keys.pandemicStyle, values = CDM.LINE_STYLES }
    if keys.side then
        ctx.reqAttached = { key = keys.anchor, values = REQ_VALUES.attached }
        ctx.reqOther = { key = keys.anchor, values = REQ_VALUES.other }
    end
    CDM.KEYS[slot.key] = keys
    B.Section(id, slot.key, slot.title, list, { slot = slot.key })
end

for _, slot in ipairs(CDM.SLOTS) do BuildSlot(slot) end

------------------------------------------------------------------ presentation metadata
local rules = NS.SuiteCatalog[id].rules
for _, key in ipairs({ "barStyles", "listsData", "spellsData", "captured", "defaultsVersion", "essOnViewer", "positionsData", "variantLists",
    "clientParked" }) do
    rules[key].hidden = true
end
rules.assistIconX.help, rules.assistIconY.help = ICON_POSITION_HELP, ICON_POSITION_HELP
rules.pulseX.help, rules.pulseY.help = ICON_POSITION_HELP, ICON_POSITION_HELP
-- Bar contents, per-spell choices and the layouts by specialization are one
-- value each for every bar and specialization; captured and defaultsVersion
-- are the stored settings' bookkeeping. None of them belongs to a profile
-- variant (B.ProfileData): a variant fills single bars through variantLists.
-- essOnViewer stays with the Essential bar's x/y, which a variant may hold.
for _, key in ipairs({ "barStyles", "listsData", "spellsData", "positionsData", "captured", "defaultsVersion", "clientParked" }) do
    B.ProfileData(rules[key])
end
-- The other WoW version's settings stay through a reset of this module.
rules.clientParked.otherClient = true

-- Assisted-icon dependents keep the switch visible when the feature is off.
for _, key in ipairs({ "assistIconVis", "assistIconAlpha", "assistIconBorder", "assistIconBorderTexture", "assistIconBorderColor", "assistIconZoom",
    "assistIconKeySize", "assistIconKeyPos", "assistIconAnchor", "assistIconSize", "assistIconX", "assistIconY",
    "assistIconKeybind", "assistIconGCD" }) do rules[key].enableKey = "assistIcon" end
rules.assistIconKeySize.enableKey = "assistIconKeybind"
rules.assistIconKeyPos.enableKey = "assistIconKeybind"

-- Rows and size can reset the anchor together with its offsets.
function CDM.PlaceDefault(config, key, reset)
    local slot = rules[key].slot
    local anchorKey = CDM.KEYS[slot].anchor
    local anchor = reset and reset[anchorKey] or config[anchorKey]
    if anchor ~= FREE or (slot == "ess" and config.essOnViewer) then return 0 end
    return rules[key].default
end
