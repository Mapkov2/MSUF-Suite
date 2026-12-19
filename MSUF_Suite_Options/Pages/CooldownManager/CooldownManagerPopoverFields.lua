local _, P = ...
-- Cooldown manager page, per-spell popover: its fields (labels and help are
-- plain literals, so the locale extraction sees every one of them) and the
-- menus and sections built from them on the first open. The popover in
-- CooldownManagerPopover.lua paints the rows.
local Page, CDM = P.CDMPage, P.Suite.CDM
if not Page then return end
local SWATCHES = { "ffd200", "ffffff", "ff4d4d", "4dff73", "4db8ff", "c78cff", "4dffff", "ff9933" }
local SWATCH_NAMES = { "Gold", "White", "Red", "Green", "Blue", "Purple", "Cyan", "Orange" }
-- The stack color of an entry that has none.
local STACK_COLOR = CDM.SPELL_DEFAULTS.stackColor
local SHOW_HIDE = { { 0, "Bar setting" }, { 2, "Show" }, { 3, "Hide" } }
local FROM_BOOL = { [true] = 2, [false] = 3 }
-- bar: the bar setting a missing value follows. fromBar: that setting's
-- value as a choice of the row. fallback: the hint when no bar setting
-- stands behind the row. switch: On or nothing (no bar setting to follow).
-- blizzardOnly: Blizzard's entries only (custom auras name their unit).
local function BuildFields()
    return {
        { key = "readyMode", label = "Ready when", kind = "choice", cd = true, spellOnly = true,
          values = { { 0, "Automatic" }, { CDM.READY_MODE.RESOURCES, "Resources" }, { CDM.READY_MODE.COOLDOWN, "Cooldown" } },
          help = "Automatic checks every spell with a resource cost. The cooldown must also be over." },
        { key = "powerAlpha", label = "Opacity with too few resources (%)", kind = "number", cd = true,
          spellOnly = true, resources = true, bar = "cdAlpha", step = 1, max = 100, help = "Shift steps by 5, Ctrl by 10." },
        { key = "powerDesat", label = "Desaturate with too few resources", kind = "bool", cd = true,
          spellOnly = true, resources = true, bar = "desat" },
        { key = "procGlow", label = "Spell alert glow", kind = "bool", cd = true, spellOnly = true, bar = "procGlow" },
        { key = "readyGlow", label = "Glow when ready", kind = "bool", cd = true, bar = "readyGlow",
          help = "\"Ready glows only in combat\" in Basics limits it to combat." },
        { key = "actionUsableGlow", label = "Action-bar glow when usable", kind = "bool", cd = true, spellOnly = true, switch = true,
          help = "Glows on this spell's MSUF action-bar buttons." },
        { key = "showGCD", label = "Show global cooldown", kind = "bool", cd = true, spellOnly = true,
          help = "Reset follows the global cooldown setting in Basics." },
        { key = "readyResources", label = "Ready glow requires enough resources", kind = "bool", cd = true, bar = "readyResources" },
        { key = "fullChargeGlow", label = "Glow when all charges are ready", kind = "bool", cd = true, spellOnly = true, bar = "fullChargeGlow" },
        { key = "chargeSwipe", label = "Show recharge swipe", kind = "bool", cd = true, spellOnly = true, bar = "chargeSwipe" },
        { key = "chargeEdge", label = "Show recharge edge", kind = "bool", cd = true, spellOnly = true, bar = "chargeEdge" },
        { key = "auraGlow", label = "Glow while active", kind = "bool", aura = true, bar = "auraGlow" },
        { key = "glowStyle", label = "Glow style", kind = "choice", cd = true, aura = true,
          values = { { 0, "Bar setting" }, { 1, "Blizzard alert" }, { 2, "Marching ants" }, { 3, "Pulse" }, { 4, "Border" },
              { 5, "Pixel" }, { 6, "Autocast" } },
          help = "Applies to all glows of this spell: alert, ready, buff and stacks." },
        { key = "glowColor", label = "Glow color", kind = "color", cd = true, aura = true,
          help = "Click the chosen color again to follow the bar." },
        { key = "desat", label = "Desaturate on cooldown", kind = "choice", cd = true,
          values = { { 0, "Bar setting" }, { 2, "Never" }, { 3, "Always" } } },
        { key = "hideReady", label = "Hide when ready", kind = "bool", cd = true, bar = "hideReady" },
        { key = "readyAlpha", label = "Opacity when ready (%)", kind = "number", cd = true, bar = "readyAlpha", step = 1, max = 100,
          help = "Shift steps by 5, Ctrl by 10." },
        { key = "cdAlpha", label = "Opacity on cooldown (%)", kind = "number", cd = true, bar = "cdAlpha", step = 1, max = 100,
          help = "Shift steps by 5, Ctrl by 10." },
        { key = "showAura", label = "Show active buff duration", kind = "bool", cd = true, spellOnly = true, bar = "showAura",
          help = "While the buff lasts, the icon shows its duration and stacks." },
        { key = "totemPulse", label = "Estimated next totem pulse", kind = "bool", switch = true,
          help = "Healing Stream and Mana Tide, when the game exposes the timing." },
        { key = "totemCoverage", label = "Show totem coverage", kind = "bool", switch = true,
          help = "Who has your Windfury, Strength of Earth or Grounding buff." },
        { key = "showMissing", label = "Show dimmed when missing", kind = "bool", aura = true, bar = "showMissing" },
        { key = "auraUnit", label = "Track on", kind = "choice", stack = true,
          values = { { 0, "Automatic" }, { 2, "Me" }, { 3, "Target" }, { 4, "Both" }, { 5, "Group" } },
          help = "Automatic includes Blizzard's group buffs; debuffs stay on your target." },
        { key = "stackGlow", label = "Glow at stacks", kind = "number", stack = true, off = true, step = 1, max = 99,
          op = "stackGlowOp", offRule = "The stack glow is off.", help = "0 = off" },
        { key = "hideAvailableCharges", label = "Hide while a charge is available", kind = "bool", cd = true, spellOnly = true,
          help = "Fades the spell while a charge is usable; its space stays reserved." },
        -- inline: no row of its own; its choice sits in front of its threshold
        -- (stackGlow, stackIcon: op) and shows the mark (third value). rule:
        -- the threshold's effect in words; offRule: the threshold off.
        { key = "stackGlowOp", label = "Stack comparison", kind = "choice", stack = true, inline = true,
          values = { { 0, "At least", ">=", "Glows from %d stacks." }, { 2, "Exactly", "=", "Glows at exactly %d stacks." },
              { 3, "More than", ">", "Glows above %d stacks." }, { 4, "Fewer than", "<", "Glows below %d stacks." },
              { 5, "At most", "<=", "Glows at %d stacks or fewer." } } },
        { key = "actionGlowSpell", label = "Glow on action-bar spell", kind = "spell", stack = true,
          help = "A spell name or ID on MSUF action bars; a page change in combat pauses the glow." },
        { key = "actionGlowUnit", label = "Action-bar aura source", kind = "choice", stack = true,
          values = { { 0, "Buff on me" }, { 2, "My debuff on target" } },
          help = "The required buff below is always checked on you." },
        { key = "actionGlowMode", label = "Action-bar glow condition", kind = "choice", stack = true,
          values = { { 0, "Aura present" }, { 2, "Stack comparison" } },
          help = "Stack comparison uses the Glow at stacks threshold." },
        { key = "actionGlowRequireSpell", label = "Also require this buff", kind = "spell", stack = true,
          help = "Empty uses only the aura or stack condition." },
    }
end

local function RemainingFields()
    return {
        -- Sorted into the action-bar rows by its section.
        { key = "actionAuraDisplay", label = "Action-bar aura display", kind = "choice", stack = true,
          values = { { 0, "Glow only" }, { 2, "Aura icon" }, { 3, "Full aura" }, { 4, "Duration swipe" }, { 5, "Duration text" },
              { 6, "Stack count" } },
          help = "What the buttons show of the aura while it lasts, also in combat." },
        { key = "actionAuraGlow", label = "Action-bar aura glow", kind = "choice", stack = true,
          values = { { 0, "Show" }, { 2, "Hide" } },
          help = "With Glow only and a hidden glow, the buttons show nothing." },
        { key = "stackColorAt", label = "Color stacks from", kind = "number", stack = true, off = true, step = 1, max = 99,
          color = "stackColor", help = "From this many stacks the number shows in the color on the right." },
        { key = "pandemic", label = "Pandemic window", kind = "bool", stack = true, bar = "pandemic",
          help = "Highlight this buff or debuff while refreshing it keeps the remaining time." },
        { key = "swipe", label = "Swipe", kind = "choice", cd = true, aura = true,
          values = { { 0, "Normal" }, { 2, "Reversed" }, { 3, "Hidden" } },
          help = "The dark sweep over the icon while it counts down." },
        { key = "timeText", label = "Countdown", auraLabel = "Seconds", kind = "choice", cd = true, aura = true,
          bar = "cdText", fromBar = FROM_BOOL, values = SHOW_HIDE,
          help = "Shows or hides this spell's countdown numbers; Bar setting follows the Text section." },
        { key = "stackText", label = "Charges", auraLabel = "Stacks", kind = "choice", cd = true, aura = true,
          bar = "stackText", fromBar = FROM_BOOL, values = SHOW_HIDE,
          help = "Charges, stacks or item count of this spell." },
        { key = "textTop", label = "Text on top", kind = "choice", cd = true, aura = true, bar = "textTop",
          fromBar = { 2, 3 }, values = { { 0, "Bar setting" }, { 2, "Stacks" }, { 3, "Countdown" } },
          help = "Which number is drawn on top when both show." },
        { key = "threshold", label = "Warning countdown below (seconds)", kind = "number", cd = true, aura = true,
          step = CDM.COUNTDOWN_STEP, max = CDM.COUNTDOWN_MAX, global = "thresholdSeconds", fallback = "All bars",
          color = "thresholdColor", colorGlobal = "thresholdColor", colorLabel = "Warning countdown color",
          help = "All bars uses the Text section's setting." },
        { key = "tenthsSeconds", label = "Show tenths below (seconds)", kind = "number", cd = true, aura = true,
          step = CDM.COUNTDOWN_STEP, max = CDM.COUNTDOWN_MAX, global = "tenthsSeconds", fallback = "All bars",
          help = "0 = off; All bars uses the Text section's setting." },
        { key = "timerDuration", label = "Custom duration (seconds)", kind = "number", aura = true, timer = true, off = true,
          step = 1, max = 600,
          help = "0 = the game's duration; a custom one starts on the trigger spell's cast." },
        { key = "timerSpell", label = "Timer trigger spell", kind = "spell", aura = true, timer = true,
          help = "Empty matches the spell automatically; only your readable casts start timers." },
        { key = "sound", label = "Sound when ready", auraLabel = "Sound when gained", kind = "sound", cd = true, aura = true,
          help = "Plays when the spell becomes ready (a buff: when you gain it)." },
        { key = "lossSound", label = "Sound when lost", kind = "sound", aura = true, help = "Plays when the buff ends." },
        { key = "tts", label = "Say the name when ready", kind = "bool", cd = true, switch = true,
          help = "Your computer says the spell's name when it becomes ready." },
        -- A buff shows the game's icon while active; its own icon only while missing.
        { key = "icon", label = "Icon file ID (Enter)", auraLabel = "Icon when missing (Enter)", kind = "icon", cd = true,
          aura = true, help = "A texture file ID; empty follows the game." },
    }
end

local function AppendConditions(fields)
    -- Rows exist for the fields the catalog stores. Labels and help are plain
    -- literals in the rows, so the locale extraction sees every one of them.
    local REQUIRE_HELP = "Every required spell must be learned; empty removes this condition."
    local EXCLUDE_HELP = "Hidden while any excluded spell is learned; empty removes this condition."
    local CONDITIONS = {
        { key = "requireSpell1", label = "Required talent or spell 1", help = REQUIRE_HELP },
        { key = "excludeSpell1", label = "Excluded talent or spell 1", help = EXCLUDE_HELP },
        { key = "requireSpell2", label = "Required talent or spell 2", help = REQUIRE_HELP },
        { key = "excludeSpell2", label = "Excluded talent or spell 2", help = EXCLUDE_HELP },
        { key = "requireSpell3", label = "Required talent or spell 3", help = REQUIRE_HELP },
        { key = "excludeSpell3", label = "Excluded talent or spell 3", help = EXCLUDE_HELP },
    }
    for _, row in ipairs(CONDITIONS) do
        row.kind, row.cd, row.aura = "spell", true, true
        fields[#fields + 1] = row
    end
end
local ALL_FIELDS
local FIELDS = {}
Page.FIELDS = FIELDS
-- More rows, made on the first open or search (Page.CompleteFields): loading
-- the options pays nothing for them. itemOnly: items and equipment slots.
-- bars: buff bars and cooldowns shown as timer bars.
local function MoreFields()
    return {
        { key = "replaceAura", label = "Replacement buff", kind = "spell", cd = true, spellOnly = true,
          help = "Needs Show active buff duration; Reset follows Blizzard's linked aura." },
        { key = "usableOnly", label = "Show only when usable", kind = "bool", cd = true, spellOnly = true, switch = true,
          help = "Hidden without enough resources or in the wrong state." },
        { key = "procOnly", label = "Show only during a spell alert", kind = "bool", cd = true, spellOnly = true, switch = true },
        { key = "missingGlow", label = "Glow while missing", kind = "bool", aura = true, switch = true,
          help = "Keeps the icon in place, dimmed, glowing in this spell's glow style." },
        { key = "activeBorder", label = "Border color while active", kind = "color", stack = true,
          help = "Click the chosen color again to follow the bar." },
        { key = "itemAura", label = "Show active buff duration", kind = "bool", cd = true, itemOnly = true, switch = true,
          help = "While the item's buff lasts, the icon shows its duration and stacks." },
        { key = "barColor", label = "Bar color", kind = "color", cd = true, aura = true, bars = true,
          help = "Click the chosen color again to follow the bar." },
        { key = "barText", label = "Bar name (Enter)", kind = "text", cd = true, aura = true, bars = true,
          help = "Empty shows the spell's name." },
        { key = "usedSound", label = "Sound when used", kind = "sound", cd = true,
          help = "A charge spell plays it when its last charge is used." },
        { key = "chargeSound", label = "Sound when a charge returns", kind = "sound", cd = true, spellOnly = true },
        { key = "stackIcon", label = "Change icon at stacks", kind = "number", stack = true, off = true, step = 1, max = 99,
          op = "stackIconOp", offRule = "The icon change is off.", help = "0 = off. Shows the icon file ID below instead." },
        { key = "stackIconFile", label = "Icon file ID at stacks (Enter)", kind = "icon", stack = true,
          help = "A texture file ID; it replaces the buff's icon while the stack rule holds." },
        { key = "stackIconOp", label = "Stack comparison", kind = "choice", stack = true, inline = true,
          values = { { 0, "At least", ">=", "Changes from %d stacks." }, { 2, "Exactly", "=", "Changes at exactly %d stacks." },
              { 3, "More than", ">", "Changes above %d stacks." }, { 4, "Fewer than", "<", "Changes below %d stacks." },
              { 5, "At most", "<=", "Changes at %d stacks or fewer." } } },
    }
end
function Page.CompleteFields()
    if ALL_FIELDS then return end
    ALL_FIELDS = BuildFields()
    for _, field in ipairs(RemainingFields()) do ALL_FIELDS[#ALL_FIELDS + 1] = field end
    AppendConditions(ALL_FIELDS)
    for _, field in ipairs(ALL_FIELDS) do
        if CDM.SPELL_FIELDS[field.key] then FIELDS[#FIELDS + 1] = field end
    end
    for _, field in ipairs(MoreFields()) do
        if CDM.SPELL_FIELDS[field.key] then ALL_FIELDS[#ALL_FIELDS + 1], FIELDS[#FIELDS + 1] = field, field end
    end
end
-- Spell overrides take priority over the bar, including an explicit "Off".
-- Keep Reset and the switches themselves usable when a dependent row is dim.
local timeField, stacksField = { key = "timeText" }, { key = "stackText" }
local function Shown(fields, field, barValue)
    local value = fields and fields[field.key]
    if value == 2 or value == 3 then return value == 2 end
    return barValue(field)
end
local function Effective(fields, key, barSetting)
    if fields and fields[key] ~= nil then return fields[key] end
    return barSetting(key)
end
function Page.GateSpellRow(row, fields, barValue, barSetting, item)
    local key, enabled = row.field.key
    if key == "textTop" then
        enabled = Shown(fields, timeField, barValue) and Shown(fields, stacksField, barValue)
    elseif key == "threshold" or key == "tenthsSeconds" then
        enabled = Shown(fields, timeField, barValue)
    elseif key == "readyAlpha" then
        enabled = not Effective(fields, "hideReady", barSetting)
    elseif key == "readyResources" then
        enabled = Effective(fields, "readyGlow", barSetting)
            or not item and Effective(fields, "fullChargeGlow", barSetting)
    else
        return true
    end
    if row.choice then
        row.choice:SetEnabled(enabled)
    elseif row.on then
        row.on:SetEnabled(enabled)
        row.off:SetEnabled(enabled)
    else
        row.minus:SetEnabled(enabled)
        row.value:SetEnabled(enabled)
        row.plus:SetEnabled(enabled)
        if row.swatch then row.swatch:SetEnabled(enabled) end
        if row.edit then row.edit:SetEnabled(enabled) end
    end
    return enabled
end
local function SwatchItem(value, text, hex)
    local r, g, b = P.RGB(hex)
    return { value = value, text = text, swatchColor = { r, g, b, 1 } }
end

function Page.PopoverWarningColors(inherited)
    local menu = { SwatchItem("", "All bars", inherited) }
    for i = 2, #Page.COLOR_MENU do menu[i] = Page.COLOR_MENU[i] end
    return menu
end

function Page.OpenPopoverWarningColor(swatch, field, key, current)
    local open = P.W.OpenContextColors
    if not open then return false end
    local profile, config, epoch = P.Suite.DB, P.S.Config(Page.ID), P.ColorHistoryEpoch()
    local spec, scope = Page.Spec(), Page.spellSpecScope
    local original = current:lower()
    local draft, title = original, P.Tr(field.colorLabel)
    -- Keep previews in the picker and write once on accept, using the same
    -- undo and scope as the popover. Cancel preserves inherited values.
    local target = { label = title, get = function() return P.RGB(draft) end }
    target.set = function(r, g, b)
        local floor = math.floor
        draft = ("%02x%02x%02x"):format(floor(r * 255 + .5), floor(g * 255 + .5), floor(b * 255 + .5))
    end
    return open(swatch, { title = title, maxTargets = 1 }, { target }, function(cancelled)
        if cancelled or draft == original or P.Suite.DB ~= profile or P.S.Config(Page.ID) ~= config
            or P.ColorHistoryEpoch() ~= epoch or Page.Spec() ~= spec or Page.spellSpecScope ~= scope then return end
        local ok, reason = Page.SetSpellField(key, field.color, draft)
        if not ok then Page.Fail(reason) end
    end)
end
-- Choice menus, row resets, the inline comparison and the sections are
-- prepared on the first open, so loading the options pays only for the
-- field literals.
local function PrepareMenu(field)
    field.menu = {}
    for i, pair in ipairs(field.values) do
        local item = { value = pair[1], text = pair[2] }
        if pair[3] then item.mark, item.rule = pair[3], pair[4] end
        field.menu[i] = item
    end
    -- zero: what a specialization stores for the first choice (the menu's 0,
    -- "inherit" in the shared choices): 0 where the catalog accepts it (Glow
    -- style: the bar's style), else 1 (the bar's text setting, Normal,
    -- Automatic, At least, Aura present, Buff on me).
    field.zero = CDM.SPELL_FIELDS[field.key](0) and 0 or 1
end
-- Resource and cooldown readiness share the existing ready actions.
local RESOURCE_LABELS = {
    readyGlow = "Glow with enough resources",
    hideReady = "Hide with enough resources",
    readyAlpha = "Opacity with enough resources (%)",
    sound = "Sound with enough resources",
    tts = "Say the name with enough resources",
}
function Page.ResourceMode(key, fields)
    local mode = fields and fields.readyMode
    if mode and mode ~= CDM.READY_MODE.AUTO then return mode == CDM.READY_MODE.RESOURCES end
    local auto = P.S.CooldownManagerResourceReady
    return auto and auto(key) or false
end

function Page.SpellRowLabel(field, resources, aura)
    return aura and field.auraLabel or resources and RESOURCE_LABELS[field.key] or field.label
end

-- Rows follow their section; a field no section names keeps its row last.
local function Sort(sections)
    local byKey = {}
    for _, field in ipairs(FIELDS) do byKey[field.key] = field end
    for i = #FIELDS, 1, -1 do FIELDS[i] = nil end
    for _, section in ipairs(sections) do
        for key in section.keys:gmatch("%S+") do
            local field = byKey[key]
            if field then field.section, FIELDS[#FIELDS + 1], byKey[key] = section, field, nil end
        end
    end
    for _, field in ipairs(ALL_FIELDS) do
        if byKey[field.key] then field.section, FIELDS[#FIELDS + 1] = sections[#sections], field end
    end
end
function Page.PreparePopoverFields()
    Page.CompleteFields()
    -- Stack colors: "" is the default color (the field is cleared).
    local COLOR_MENU = { SwatchItem("", "Default", STACK_COLOR) }
    for i, hex in ipairs(SWATCHES) do COLOR_MENU[i + 1] = SwatchItem(hex, SWATCH_NAMES[i], hex) end
    Page.COLOR_MENU = COLOR_MENU
    for _, field in ipairs(FIELDS) do
        if field.values then PrepareMenu(field) end
        -- A companion (stack color, comparison) resets with its row.
        if field.color or field.op then field.clears = { field.key, field.color or field.op } end
        if field.inline then
            for _, host in ipairs(FIELDS) do
                if host.op == field.key then host.opField = field end
            end
        end
    end
    local sections = {
        { label = "Readiness", keys = "readyMode powerAlpha powerDesat" },
        { label = "Glow", keys = "procGlow readyGlow readyResources fullChargeGlow auraGlow missingGlow glowStyle glowColor" },
        { label = "Appearance",
          keys = "showGCD chargeSwipe chargeEdge swipe desat hideReady hideAvailableCharges usableOnly procOnly readyAlpha cdAlpha "
              .. "showMissing barColor barText icon" },
        { label = "Buff and stacks",
          keys = "showAura replaceAura itemAura auraUnit stackGlow stackGlowOp stackIcon stackIconOp stackIconFile stackColorAt pandemic "
              .. "activeBorder totemCoverage totemPulse" },
        { label = "Action bars",
          keys = "actionUsableGlow actionGlowSpell actionGlowUnit actionGlowMode actionGlowRequireSpell actionAuraDisplay "
              .. "actionAuraGlow" },
        { label = "Text", keys = "timeText stackText textTop threshold tenthsSeconds" },
        { label = "Custom timer", keys = "timerDuration timerSpell" },
        { label = "Sounds", keys = "sound lossSound usedSound chargeSound tts" },
        { label = "Conditions", keys = "requireSpell1 excludeSpell1 requireSpell2 excludeSpell2 requireSpell3 excludeSpell3" },
    }
    Sort(sections)
    Page.POPOVER_SECTIONS, Page.POPOVER_SWATCHES = sections, SWATCHES
end
