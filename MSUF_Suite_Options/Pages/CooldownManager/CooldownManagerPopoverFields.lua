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
local SHOW_HIDE = { { 0, "Default" }, { 2, "Show" }, { 3, "Hide" } }
local FROM_BOOL = { [true] = 2, [false] = 3 }
-- bar: the bar setting a missing value follows. fromBar: that setting's
-- value as a choice of the row. fallback: the hint when no bar setting
-- stands behind the row. switch: On or nothing (no bar setting to follow).
-- blizzardOnly: Blizzard's entries only (custom auras name their unit).
local function BuildFields()
    return {
        { key = "readyMode", label = "Ready when", kind = "choice", cd = true, spellOnly = true,
          values = { { 0, "Automatic" }, { CDM.READY_MODE.RESOURCES, "Resources" }, { CDM.READY_MODE.COOLDOWN, "Cooldown" } },
          help = "Automatic waits for both the cooldown and enough resources to cast." },
        { key = "powerAlpha", label = "Opacity with too few resources (%)", kind = "number", cd = true,
          spellOnly = true, resources = true, bar = "cdAlpha", step = 1, max = 100, help = "Shift steps by 5, Ctrl by 10." },
        { key = "powerDesat", label = "Desaturate with too few resources", kind = "bool", cd = true,
          spellOnly = true, resources = true, bar = "desat" },
        { key = "procGlow", label = "Spell alert glow", kind = "bool", cd = true, spellOnly = true, bar = "procGlow" },
        { key = "readyGlow", label = "Glow when ready", kind = "bool", cd = true, bar = "readyGlow",
          help = "\"Ready glows only in combat\" under All bars > Animation limits it to combat." },
        { key = "actionUsableGlow", label = "Action-bar glow when usable", kind = "bool", cd = true, spellOnly = true, switch = true,
          sample = true, help = "Glows on this spell's MSUF action-bar buttons." },
        { key = "showGCD", label = "Show global cooldown", kind = "bool", cd = true, spellOnly = true,
          help = "Reset follows the global cooldown setting under All bars > General." },
        { key = "readyResources", label = "Ready glow requires enough resources", kind = "bool", cd = true, bar = "readyResources" },
        { key = "fullChargeGlow", label = "Glow when all charges are ready", kind = "bool", cd = true, spellOnly = true, bar = "fullChargeGlow" },
        { key = "chargeSwipe", label = "Show recharge swipe", kind = "bool", cd = true, spellOnly = true, bar = "chargeSwipe" },
        { key = "chargeEdge", label = "Show recharge edge", kind = "bool", cd = true, spellOnly = true, bar = "chargeEdge" },
        { key = "auraGlow", label = "Glow while active", kind = "bool", aura = true, bar = "auraGlow" },
        { key = "glowStyle", label = "Glow style", kind = "choice", cd = true, aura = true,
          values = { { 0, "Default" }, { 1, "Blizzard alert" }, { 2, "Marching ants" }, { 3, "Pulse" }, { 4, "Border" },
              { 5, "Pixel" }, { 6, "Autocast" } },
          help = "Applies to all glows of this spell: alert, ready, buff and stacks." },
        { key = "glowColor", label = "Glow color", kind = "color", cd = true, aura = true,
          help = "Click the chosen color again to follow the bar." },
        { key = "desat", label = "Desaturate on cooldown", kind = "choice", cd = true,
          values = { { 0, "Default" }, { 2, "Never" }, { 3, "Always" } } },
        { key = "hideReady", label = "Hide when ready", kind = "bool", cd = true, bar = "hideReady" },
        { key = "readyAlpha", label = "Opacity when ready (%)", kind = "number", cd = true, bar = "readyAlpha", step = 1, max = 100,
          help = "Shift steps by 5, Ctrl by 10." },
        { key = "cdAlpha", label = "Opacity on cooldown (%)", kind = "number", cd = true, bar = "cdAlpha", step = 1, max = 100,
          help = "Shift steps by 5, Ctrl by 10." },
        { key = "showAura", label = "Show active buff duration", kind = "bool", cd = true, spellOnly = true, bar = "showAura",
          help = "Show the active buff or debuff on the cooldown icon." },
        { key = "auraCountdown", label = "Countdown during effect", kind = "choice", cd = true, overlay = true,
          values = { { 0, "Buff or debuff" }, { CDM.AURA_COUNTDOWN.COOLDOWN, "Cooldown" } },
          help = "Show the effect time first or always show the cooldown. The colored swipe tracks the effect." },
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
        { key = "hideAvailableCharges", label = "Hide while a charge is available", kind = "bool", cd = true, spellOnly = true, switch = true,
          help = "Fades the spell while a charge is usable; its space stays reserved." },
        -- inline: no row of its own; its choice sits in front of its threshold
        -- (stackGlow, stackIcon: op) and shows the mark (third value). rule:
        -- the threshold's effect in words; offRule: the threshold off.
        { key = "stackGlowOp", label = "Stack comparison", kind = "choice", stack = true, inline = true,
          values = { { 0, "At least", ">=", "Glows from %d stacks." }, { 2, "Exactly", "=", "Glows at exactly %d stacks." },
              { 3, "More than", ">", "Glows above %d stacks." }, { 4, "Fewer than", "<", "Glows below %d stacks." },
              { 5, "At most", "<=", "Glows at %d stacks or fewer." } } },
        { key = "actionGlowSpell", label = "Glow on action-bar spell", kind = "spell", stack = true, sample = true,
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
        { key = "timeText", label = "Show countdown", kind = "bool", cd = true, aura = true, bar = "cdText",
          help = "Show the remaining time on this icon." },
        { key = "stackText", label = "Charges", auraLabel = "Stacks", kind = "choice", cd = true, aura = true,
          bar = "stackText", fromBar = FROM_BOOL, values = SHOW_HIDE,
          help = "Charges, stacks or item count of this spell." },
        { key = "textTop", label = "Text on top", kind = "choice", cd = true, aura = true, bar = "textTop",
          fromBar = { 2, 3 }, values = { { 0, "Default" }, { 2, "Stacks" }, { 3, "Countdown" } },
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
          help = "Uses your WoW voice to say the spell name or your own text." },
        { key = "ttsText", label = "Spoken text (Enter)", kind = "text", cd = true,
          help = "Up to 40 characters. Leave blank for the spell name. Imported phrases start off." },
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
    for i = 1, 3 do
        local row = { key = "requireSpell" .. i, label = "Required talent or spell", help = REQUIRE_HELP }
        row.kind, row.cd, row.aura = "spell", true, true
        fields[#fields + 1] = row
        row = { key = "excludeSpell" .. i, label = "Excluded talent or spell", help = EXCLUDE_HELP }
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
        { key = "potionItem", label = "Potion or item", kind = "choice", cd = true, dynamic = true,
          values = { { 0, "Default" }, { CDM.POTION_BEST, "Best in bags" } },
          help = "The icon, count and tooltip switch to another rank when this one runs out." },
        { key = "barColor", label = "Bar color", kind = "color", cd = true, aura = true, bars = true,
          help = "Click the chosen color again to follow the bar." },
        { key = "barText", label = "Bar name (Enter)", kind = "text", cd = true, aura = true, bars = true,
          help = "Empty shows the spell's name." },
        { key = "usedSound", label = "Sound when used", kind = "sound", cd = true,
          help = "A charge spell plays it when its last charge is used." },
        { key = "chargeSound", label = "Sound when a charge returns", kind = "sound", cd = true, spellOnly = true },
        { key = "blackCooldown", label = "Black icon on cooldown", kind = "bool", cd = true, bar = "blackCooldown" },
        { key = "blackNoCharges", label = "Black only at 0 charges", kind = "bool", cd = true, spellOnly = true, bar = "blackNoCharges",
          help = "At 1/2 charges the icon won't turn black. If WoW hides the count, the main cooldown decides." },
        { key = "coolingGlow", label = "Glow on cooldown", kind = "bool", cd = true, switch = true },
        { key = "hideCooling", label = "Hide on cooldown", kind = "bool", cd = true, switch = true },
        { key = "reserve", label = "When hidden", kind = "choice", cd = true,
          values = { { 0, "Bar default" }, { 2, "Keep space" }, { 3, "Close gap" } } },
        { key = "formRule", label = "Form or stance", kind = "choice", cd = true, dynamic = true, values = { { 0, "Any" } } },
        { key = "formOutside", label = "Hide in this form", kind = "bool", cd = true, switch = true,
          help = "Off shows the spell only in the selected form." },
        { key = "activeSeconds", label = "Highlight after use (seconds)", kind = "number", cd = true, spellOnly = true,
          off = true, max = 600, step = 1, help = "Shows a timed highlight after a successful cast." },
        { key = "glowWithout", label = "Require this buff to be missing", kind = "bool", stack = true, switch = true,
          help = "If WoW hides the buff, the glow stays off." },
        { key = "glowHealth", label = "Glow below health (%)", kind = "number", stack = true, off = true, max = 99, step = 5 },
        { key = "glowAbove", label = "Above instead of below", kind = "bool", stack = true, switch = true },
        { key = "glowHero", label = "Hero talents", kind = "choice", stack = true, dynamic = true, values = { { 0, "Any" } } },
        { key = "castSound", label = "Sound when an enemy starts casting", kind = "sound", cd = true, spellOnly = true,
          help = "Plays for any enemy cast while this spell is ready, including uninterruptible casts." },
        { key = "castUnit", label = "Watch casts from", kind = "choice", cd = true, spellOnly = true,
          values = { { 0, "Focus" }, { 2, "Target" } } },
        { key = "castAny", label = "Also play while on cooldown", kind = "bool", cd = true, spellOnly = true, switch = true },
        { key = "procSound", label = "Sound on proc", kind = "sound", cd = true, spellOnly = true,
          help = "Plays once when the game highlights this spell, even if the glow is hidden." },
        { key = "overrideSound", label = "Sound on spell replacement", kind = "sound", cd = true, spellOnly = true,
          help = "Plays once when another spell replaces this one." },
        { key = "overrideSoundSpell", label = "Only for this replacement", kind = "spell", cd = true, spellOnly = true,
          anySpell = true, help = "Enter the new spell's name or ID, or leave blank for any replacement." },
        -- dynamic: only where another buff of the bar fits (CooldownManagerPlaces.lua).
        { key = "share", label = "Share this place", kind = "share", aura = true, dynamic = true, clears = { "share", "shareStyle", "shareMaster" },
          help = "Buffs share this spot, with the one that expires first shown while several are active." },
        { key = "shareMaster", label = "Master buff", kind = "placeChoice", aura = true, dynamic = true },
        { key = "shareStyle", label = "Use style from", kind = "placeChoice", aura = true, dynamic = true },
        { key = "stackIcon", label = "Change icon at stacks", kind = "number", stack = true, off = true, step = 1, max = 99,
          op = "stackIconOp", offRule = "The icon change is off.", help = "Enter the stack count for the icon below, or 0 to keep the original." },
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
function Page.CountdownShown(fields, barValue)
    return Shown(fields, timeField, barValue)
end
local function Effective(fields, key, barSetting)
    if fields and fields[key] ~= nil then return fields[key] end
    return barSetting(key)
end
-- Where an added buff or debuff is tracked by its key (EntryFill.lua); rows of another specialization name no unit.
local KEY_UNIT = { a = "player", d = "target", g = "group" }
local TIMER_DIM = "Needs \"Track on\" set to \"Me\"."
function Page.GateSpellRow(row, fields, barValue, barSetting, item)
    local key, enabled = row.field.key
    if key == "ttsText" then
        enabled = fields and fields.tts == true or false
        row.play:SetEnabled(enabled)
    elseif key == "castUnit" or key == "castAny" then
        enabled = fields and fields.castSound and fields.castSound ~= "" or false
    elseif key == "formOutside" or key == "glowWithout" or key == "glowAbove" then
        local parent = key == "formOutside" and "formRule" or key == "glowWithout" and "actionGlowRequireSpell" or "glowHealth"
        enabled = fields and (fields[parent] or 0) > 0 or false
    elseif key == "auraCountdown" then
        enabled = Shown(fields, timeField, barValue) and not barSetting("numbers")
    elseif key == "textTop" then
        enabled = Shown(fields, timeField, barValue) and Shown(fields, stacksField, barValue)
    elseif key == "threshold" or key == "tenthsSeconds" then
        enabled = Shown(fields, timeField, barValue) or Page.OnActionBars(key, fields)
    elseif key == "blackNoCharges" then
        enabled = Effective(fields, "blackCooldown", barSetting)
    elseif key == "readyAlpha" then
        enabled = not Effective(fields, "hideReady", barSetting)
    elseif key == "readyResources" then
        enabled = Effective(fields, "readyGlow", barSetting)
            or not item and Effective(fields, "fullChargeGlow", barSetting)
    elseif row.field.timer then
        -- The runtime starts own timers only for what it tracks on you (AuraTimers.lua Classify).
        local chosen, pop = fields and fields.auraUnit or 1, Page.popover
        local unit = KEY_UNIT[CDM.EntryKind(pop.key)] or pop.unit
        enabled = chosen == 2 or chosen == 1 and unit ~= "target" and unit ~= "both" and unit ~= "group"
        row.dimmed = not enabled and TIMER_DIM or nil
    else
        return true
    end
    if row.choice then
        row.choice:SetEnabled(enabled)
    elseif row.on then
        row.on:SetEnabled(enabled)
        row.off:SetEnabled(enabled)
    else
        if row.minus then
            row.minus:SetEnabled(enabled)
            row.value:SetEnabled(enabled)
            row.plus:SetEnabled(enabled)
        end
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

function Page.SpellRowLabel(field, resources, aura, fields)
    if field.key == "tts" and fields and fields.ttsText and fields.ttsText ~= "" then
        return resources and "Speak with enough resources" or "Speak when ready"
    end
    return aura and field.auraLabel or resources and RESOURCE_LABELS[field.key] or field.label
end

-- Rows follow their section; a field no section names keeps its row last.
local function Sort(sections)
    local byKey = {}
    for _, field in ipairs(FIELDS) do byKey[field.key] = field end
    for i = #FIELDS, 1, -1 do FIELDS[i] = nil end
    for _, section in ipairs(sections) do
        section.fields = {}
        for key in section.keys:gmatch("%S+") do
            local field = byKey[key]
            if field then
                field.section, FIELDS[#FIELDS + 1], byKey[key] = section, field, nil
                section.fields[#section.fields + 1] = field
            end
        end
    end
    for _, field in ipairs(ALL_FIELDS) do
        if byKey[field.key] then
            local fallback = sections[2]
            field.section, FIELDS[#FIELDS + 1] = fallback, field
            fallback.fields[#fallback.fields + 1] = field
        end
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
    -- onPlace: still works for a buff on another one's place (CooldownManagerPlaces.lua).
    local sections = {
        { tab = "quick", label = "Quick settings", keys = "share shareMaster shareStyle timeText readyGlow auraGlow" },
        { tab = "display", label = "Appearance",
          keys = "potionItem showGCD chargeSwipe chargeEdge swipe desat blackCooldown blackNoCharges hideReady hideCooling "
              .. "hideAvailableCharges usableOnly procOnly reserve formRule formOutside readyAlpha cdAlpha "
              .. "showMissing barColor barText icon" },
        { tab = "display", label = "Buff and stacks",
          keys = "showAura auraCountdown replaceAura itemAura auraUnit stackIcon stackIconOp stackIconFile stackColorAt pandemic "
              .. "activeBorder totemCoverage totemPulse" },
        { tab = "display", label = "Text", keys = "stackText textTop threshold tenthsSeconds" },
        { tab = "display", label = "Readiness", keys = "readyMode powerAlpha powerDesat" },
        { tab = "display", label = "Custom timer", keys = "timerDuration timerSpell" },
        { tab = "glow", label = "Glow",
          keys = "glowStyle glowColor procGlow coolingGlow activeSeconds missingGlow readyResources fullChargeGlow stackGlow stackGlowOp" },
        { tab = "glow", label = "Sound", onPlace = true,
          keys = "sound lossSound usedSound chargeSound castSound castUnit castAny procSound overrideSound overrideSoundSpell tts ttsText" },
        { tab = "glow", label = "Action bars", onPlace = true,
          keys = "actionUsableGlow actionGlowSpell actionGlowUnit actionGlowMode actionGlowRequireSpell "
              .. "glowWithout glowHealth glowAbove glowHero actionAuraDisplay "
              .. "actionAuraGlow" },
        { tab = "talents", label = "Show only if I know all of these", add = "+ Add requirement", onPlace = true,
          keys = "requireSpell1 requireSpell2 requireSpell3" },
        { tab = "talents", label = "Hide if I know any of these", add = "+ Add exclusion", onPlace = true,
          keys = "excludeSpell1 excludeSpell2 excludeSpell3" },
    }
    Sort(sections)
    Page.POPOVER_SECTIONS, Page.POPOVER_SWATCHES = sections, SWATCHES
end

-- The attached editor keeps the scope, quick settings and tabs out of the
-- scrolling area. Only the current page contributes to the scroll range.
local Tr = P.Tr
local TAB_ORDER = { "display", "glow", "talents" }
local TAB_GAP = 6

-- Give translated captions the full available width even at small menu
-- scales. The centered host label otherwise has only its measured width.
local function FitCaption(button)
    local label = P.HM.GetControlLabel(button)
    if not label then return end
    label:ClearAllPoints()
    label:SetPoint("LEFT", button, "LEFT", 3, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -3, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
end

Page.FitSpellCaption = FitCaption

local function SwitchTab(self)
    local pop = Page.popover
    if self.tab == pop.tab or P.Combat() or not Page.FlushPopoverInputs() then return end
    Page.ClosePopups(pop)
    pop.tab = self.tab
    pop.scroll:SetVerticalScroll(0)
    Page.PaintPopover()
end

local function PageBody(parent, width)
    local body = CreateFrame("Frame", nil, parent)
    body:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    body:SetSize(width, 1)
    return body
end

function Page.BuildSpellTabs(pop, width)
    pop.scroll, pop.content = Page.ScrollArea(pop, width - 40)
    FitCaption(pop.remove)
    pop.pages = { quick = PageBody(pop, width - 24) }
    pop.pages.quick:ClearAllPoints()
    pop.tabs = {
        display = Page.Button(pop, "Display", 100, 26, SwitchTab),
        glow = Page.Button(pop, "Glow & Sound", 100, 26, SwitchTab),
        talents = Page.Button(pop, "Talents", 100, 26, SwitchTab),
    }
    pop.tab = "display"
    pop.pointer = P.ArrowIcon(pop, "up", 16)
    pop.pointer:ClearAllPoints()
    pop.pointer:Hide()
    for _, key in ipairs(TAB_ORDER) do
        pop.pages[key] = PageBody(pop.content, width - 40)
        local button = pop.tabs[key]
        button.tab = key
        FitCaption(button)
        local line = button:CreateTexture(nil, "OVERLAY")
        line:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
        line:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
        line:SetHeight(2)
        button.underline = line
    end
    local hint = Page.Label(pop.pages.talents, "GameFontDisableSmall", "Talent or spell name or ID", "muted")
    hint:SetPoint("TOPLEFT", pop.pages.talents, "TOPLEFT", 0, -3)
end

function Page.LayoutSpellTabs(pop, width, limit)
    local pages = pop.pages
    local hasGlow = pages.glow.rowsHeight > 0
    local count = hasGlow and 3 or 2
    local x, y = 12, pop.quickTop + pages.quick.rowsHeight + 5
    local w = (width - 24 - (count - 1) * TAB_GAP) / count
    -- A buff on another one's place has nothing under Display.
    local noDisplay = pop.placeOwner and pages.display.rowsHeight == 0
    local active = not hasGlow and pop.tab == "glow" and "display" or noDisplay and pop.tab == "display" and "glow" or pop.tab
    pop.tabs.display:SetEnabled(not noDisplay)
    local r, g, b = Page.Accent()
    for _, key in ipairs(TAB_ORDER) do
        local button, selected = pop.tabs[key], key == active
        button:SetShown(hasGlow or key ~= "glow")
        if button:IsShown() then
            button:SetWidth(w)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", pop, "TOPLEFT", x, -y)
            button:SetActive(selected)
            button.underline:SetColorTexture(r, g, b, 1)
            button.underline:SetShown(selected)
            x = x + w + TAB_GAP
        end
        pages[key]:SetShown(selected)
    end
    pop.top = y + 32
    pop.scroll:ClearAllPoints()
    pop.scroll:SetPoint("TOPLEFT", pop, "TOPLEFT", 12, -pop.top)
    pop.scroll:SetPoint("BOTTOMRIGHT", pop, "BOTTOMRIGHT", -26, 10)
    local height = pages[active].rowsHeight
    pop.content:SetHeight(math.max(1, height))
    pop.fullHeight = math.min(limit, pop.top + height + 12)
    pop:SetHeight(math.min(pop.fullHeight, pop.spellRoom or limit))
end

local function ScopeClick(self)
    local spec = self == Page.popover.spec
    if spec == (Page.spellSpecScope == true) or P.Combat() or not Page.FlushPopoverInputs() then return end
    Page.ClosePopups(Page.popover)
    Page.spellSpecScope = spec
    Page.popover.draft = nil
    Page.PaintPopover()
end

local function ScopeTip(self)
    if self == Page.popover.spec then
        Page.ShowTip(self, self.caption, Tr("Reset a setting for this specialization to use the shared value again."))
    else
        Page.ShowTip(self, Tr("All specs"), Tr("Changes apply on every bar unless a specialization has its own setting."))
    end
end

function Page.BuildSpellScope(pop, width)
    pop.scope = Page.Label(pop, "GameFontHighlightSmall", "")
    pop.scope:SetWidth(90)
    pop.scope:SetWordWrap(true)
    pop.scope:SetMaxLines(2)
    pop.all = Page.Button(pop, "All specs", 105, 22, ScopeClick)
    pop.spec = Page.Button(pop, "", width - 233, 22, ScopeClick)
    for _, button in ipairs({ pop.all, pop.spec }) do
        FitCaption(button)
        button:HookScript("OnEnter", ScopeTip)
        button:HookScript("OnLeave", Page.HideTip)
    end
end

-- The same popup is reused for every preview icon. Ignore a late menu
-- response once another spell, specialization or profile owns it.
function Page.PinSpellChoice(pop)
    if not pop.dot then return end
    local key, spec, scope, profile = pop.key, Page.Spec(), Page.spellSpecScope, P.Suite.DB
    return function()
        return pop:IsShown() and pop.key == key and Page.Spec() == spec
            and Page.spellSpecScope == scope and P.Suite.DB == profile
    end
end
function Page.SpellContext(pop, kind, fields, barSetting)
    pop.dot = kind == "m"
    pop.move:SetShown(not pop.dot)
    pop.remove:SetShown(not pop.dot)
    Page.DotActions(pop)
    local barKind = not pop.dot and Page.Kind(pop.slot)
    pop.bars = pop.dot and P.Get(Page.ID, "multiDotStyle") ~= 1 or barKind == CDM.KIND.AURA_BAR
        or barKind == CDM.KIND.COOLDOWN and barSetting("cooldownDuration") == true
    pop.item = kind == "i" or kind == "e"
    pop.placeOwner, pop.placeStyle, pop.stylePartner, pop.countdownSource = Page.PlaceOwner(pop.key)
    pop.resources = pop.family == CDM.FAMILY.COOLDOWN and not pop.item and kind ~= "t" and Page.ResourceMode(pop.key, fields)
    return barKind
end
function Page.PaintSpellScope(pop)
    local id, name = Page.Spec()
    local personal = Page.spellSpecScope == true
    Page.SetRaw(pop.scope, Tr("Edit for"))
    pop.spec.caption = name and string.format(Tr("%s only"), name) or Tr("This spec")
    Page.ButtonText(pop.spec, pop.spec.caption)
    pop.spec:SetEnabled(id ~= nil)
    pop.all:SetActive(not personal)
    pop.spec:SetActive(personal)
    local height = math.max(22, pop.scope:GetStringHeight() or 14)
    pop.scope:ClearAllPoints()
    local top = 82
    pop.scope:SetPoint("TOPLEFT", pop, "TOPLEFT", 12, -top)
    pop.scope:SetHeight(height)
    pop.all:ClearAllPoints()
    pop.all:SetPoint("LEFT", pop.scope, "RIGHT", 6, 0)
    pop.spec:ClearAllPoints()
    pop.spec:SetPoint("LEFT", pop.all, "RIGHT", 8, 0)
    pop.quickTop = top + 8 + height
    pop.pages.quick:ClearAllPoints()
    pop.pages.quick:SetPoint("TOPLEFT", pop, "TOPLEFT", 12, -pop.quickTop)
end

-- Point to the clicked icon, accounting for the menu scale and for the
-- screen clamp. A spell-list row has its icon at the left edge.
function Page.SpellPointer(pop)
    local anchor = pop.anchor
    local arrow = pop.pointer
    local scale = Page.Scale(anchor) / Page.Scale(pop)
    local x = (anchor.grid and 18 or anchor:GetWidth() / 2) * scale
    local origin, left = anchor:GetLeft(), pop:GetLeft()
    if Page.Public(origin) and Page.Public(left) and origin and left then x = x + origin * scale - left end
    local above = pop.liveCanvas and pop.liveAbove
    if pop.pointerX == x and pop.pointerAbove == above then return end
    pop.pointerX, pop.pointerAbove = x, above
    arrow:ClearAllPoints()
    arrow:SetPoint("CENTER", pop, above and "BOTTOMLEFT" or "TOPLEFT", math.max(10, math.min(pop:GetWidth() - 10, x)),
        above and -2 or 2)
    arrow:SetRotation(above and math.pi * 1.5 or math.pi * 0.5)
    arrow:SetVertexColor(Page.Accent())
    arrow:Show()
end

function Page.PositionSpellPopup(pop, anchor)
    local oldRoom = pop.spellRoom
    Page.PlacePopup(pop, anchor)
    if oldRoom ~= pop.spellRoom then
        pop:SetHeight(math.min(pop.fullHeight, pop.spellRoom or pop.fullHeight))
    end
    Page.SpellPointer(pop)
end
