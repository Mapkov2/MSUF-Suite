local _, NS = ...
-- Validated entry keys, lists, spell choices and specialization layouts.
-- Loaded after the settings schema; callers keep the same CDM codec API.
local CDM = NS.CDM
local rules = NS.SuiteCatalog.cooldownManager.rules

------------------------------------------------------------------ entry keys and data codec
-- Entry keys: b<cooldownID> Blizzard entry, s<spellID> spell, i<itemID> item,
-- e<slot> equipment slot, t<slot> totem slot, a<spellID> helpful aura on the
-- player, d<spellID> harmful aura on the target, g<spellID> own external
-- defensive.
local ENTRY_KINDS = { x = true, b = true, s = true, i = true, e = true, t = true, a = true, d = true, g = true }
-- Totem slots a key may name (Blizzard's MAX_TOTEMS is 4; room for more).
CDM.TOTEM_SLOTS = 8
-- The picker and compact player aura filters use the same lasting buffs.
-- Crafted and fleeting versions share the aura across ranks.
CDM.POTION_BUFFS = {
    1236616, -- Light's Potential
    1236994, -- Potion of Recklessness
    1295132, -- Liquid Luster (the lasting aura)
    1236998, -- Draught of Rampant Abandon
    1238443, -- Potion of Zealotry
}
-- One aura entry for several spells of one effect. The key's number is not a
-- spell and never reaches a spell API: `spell` gives the icon and tooltip,
-- `ids` are the player auras looked for, from any caster, in one icon or bar
-- (the haste buff: Bloodlust, Heroism, Time Warp, Ancient Hysteria,
-- Netherwinds, Primal Rage, the drums and Fury of the Aspects; not the
-- Sated lockouts, which the Bloodlust lockout card reports).
CDM.HASTE_KEY = "a2000002825"
CDM.AURA_GROUPS = {
    [2000374968] = { spell = 374968, name = "Time Spiral",
        ids = { 375226, 375229, 375230, 375234, 375238, 375240, 375252, 375253, 375254, 375255, 375256, 375257, 375258 } },
    [2000002825] = { spell = 2825, name = "Bloodlust (any source)",
        ids = { 2825, 32182, 80353, 90355, 160452, 264667, 309658, 390386 } },
}
function CDM.ValidEntryKey(key)
    if type(key) ~= "string" or #key < 2 or #key > 16 then return false end
    local kind, number = key:match("^(%l)(%d+)$")
    if not kind or not ENTRY_KINDS[kind] then return false end
    number = tonumber(number)
    if not number or number <= 0 or number >= 2147483648 then return false end
    if kind == "e" and number > 19 or kind == "t" and number > CDM.TOTEM_SLOTS then return false end
    return true
end
function CDM.EntryKind(key) return key:sub(1, 1) end
function CDM.EntryID(key) return tonumber(key:sub(2)) end
function CDM.IsAuraKey(key)
    local kind = key:sub(1, 1)
    return kind == "a" or kind == "d" or kind == "g"
end

local function Bool01(value) return type(value) == "boolean" end
local function Range(min, max)
    return function(value)
        return type(value) == "number" and value == value and value >= min and value <= max
            and math.floor(value) == value
    end
end
-- The typed spell and the chosen talent entry share the same six slots.
-- The spell ID supplies a localized label even when editing another loadout.
local Positive = Range(1, 2147483647)
function CDM.TalentParts(value)
    if type(value) ~= "string" or #value > 32 then return end
    local node, entry, spell = value:match("^(%d+):(%d+):(%d+)$")
    node, entry, spell = tonumber(node), tonumber(entry), tonumber(spell)
    if Positive(node) and Positive(entry) and Positive(spell) then return spell, node, entry end
end
local function Condition(value) return Positive(value) or CDM.TalentParts(value) ~= nil end
local COUNTDOWN_UNITS = 1 / CDM.COUNTDOWN_STEP
local function CountdownSeconds(value)
    return type(value) == "number" and value >= 0 and value <= CDM.COUNTDOWN_MAX
        and math.floor(value * COUNTDOWN_UNITS + .5) / COUNTDOWN_UNITS == value
end
local function Hex(value) return type(value) == "string" and #value == 6 and not value:find("[^%x]") end
-- A per-spell color, or "" for the inherited setting's default color.
local function OwnHex(value) return value == "" or Hex(value) end
local function Sound(value)
    if type(value) ~= "string" or #value > 120 then return false end
    if value == "" then return true end
    return value:find("^lsm:.+") ~= nil or value:find("^kit:%d+$") ~= nil or value:find("^file:%d+$") ~= nil
end
-- A saved bar style's name: no escape sequences ("|") or control characters.
local function Label(value) return type(value) == "string" and #value <= 40 and not value:find("[|%c]") end
-- A bar's own name for the entry: the same, up to 40 whole UTF-8 characters
-- (its box counts letters, not bytes); "" is a specialization's explicit
-- spell name. Older builds cut a name at 40 bytes, also inside a character:
-- the second result is then the length of the part before it.
local function BarName(value)
    if type(value) ~= "string" or #value > 160 or value:find("[|%c]") then return false end
    local i = value:find("[\128-\255]")
    if not i then return #value <= 40 end
    local count = i - 1
    while i <= #value do
        local lead = value:byte(i)
        if count >= 40 or lead > 244 or lead >= 128 and lead < 194 then return false end
        local more = lead < 128 and 0 or lead < 224 and 1 or lead < 240 and 2 or 3
        for j = 1, more do
            local b = value:byte(i + j)
            if not b then return false, #value == 40 and i - 1 or nil end
            if b < 128 or b > 191 then return false end
            -- Overlong forms, surrogates and codes past the last character.
            if j == 1 and (lead == 224 and b < 160 or lead == 237 and b > 159
                or lead == 240 and b < 144 or lead == 244 and b > 143) then return false end
        end
        i, count = i + more + 1, count + 1
    end
    return true
end
-- The other buffs on this buff's place, as entry keys ("b12 a345"); "" is a
-- specialization's explicit nobody.
CDM.SHARE_MAX = 4
local function Mates(value)
    if type(value) ~= "string" or #value > 17 * CDM.SHARE_MAX then return false end
    local count = 0
    for key in value:gmatch("%S+") do
        count = count + 1
        if count > CDM.SHARE_MAX or not CDM.ValidEntryKey(key) then return false end
    end
    return true
end
-- Per-spell choice values; absent (the menu's 0) is the bar's setting.
-- timeText and stackText: 2 show, 3 hide; textTop: 2 stacks on top,
-- 3 countdown on top (K.Choice reads 2 as yes and 3 as no).
CDM.CHOICE = { BAR = 1, YES = 2, NO = 3 }
-- desat: 2 never, 3 always. swipe: 1 normal, 2 reversed, 3 hidden.
-- stackGlowOp: at least, exactly, more than, below or at most the stackGlow count
-- (stackIconOp the same for stackIcon).
-- actionGlowMode: 1 while the buff is present, 2 the stack comparison.
CDM.READY_MODE = { AUTO = 1, RESOURCES = 2, COOLDOWN = 3 }
CDM.DESAT = { NEVER = 2, ALWAYS = 3 }
CDM.SWIPE = { NORMAL = 1, REVERSED = 2, HIDDEN = 3 }
CDM.AURA_COUNTDOWN = { AURA = 1, COOLDOWN = 2 }
CDM.STACK_OP = { AT_LEAST = 1, EXACTLY = 2, MORE_THAN = 3, BELOW = 4, AT_MOST = 5 }
CDM.ACTION_GLOW = { PRESENT = 1, STACKS = 2 }
-- actionAuraDisplay: what the action-bar buttons show of the aura beside its
-- glow: 1 nothing more (absent), 2 its icon, 3 the full aura (icon, duration
-- swipe, duration text and stacks), 4 the duration swipe, 5 the duration
-- text, 6 the stacks.
CDM.ACTION_AURA = { GLOW = 1, ICON = 2, FULL = 3, SWIPE = 4, TIME = 5, STACKS = 6 }
-- actionAuraGlow: whether those buttons glow: 1 yes (absent), 2 no (only the
-- display shows; without a display nothing does).
CDM.ACTION_AURA_GLOW = { SHOW = 1, HIDE = 2 }
-- glowStyle (1 Blizzard alert, 2 Marching ants, 3 Pulse, 4 Border, 5 Pixel, 6 Autocast) and
-- glowColor style every glow of the entry: ready, spell alert, "glow while
-- active" and the stack glow; absent, the bar's glow style and tint apply.
-- A specialization stores glowStyle 0 for "the bar's style" and glowColor
-- or stackColor "" for the bar's (default) color explicitly, so it does not
-- inherit the shared choice. Older builds drop these and inherit.
-- stackGlow: glow while the aura has at least N applications (0 = off).
-- stackIcon: the aura shows the texture stackIconFile from N applications (0 = off).
-- stackColorAt: stack text in stackColor from N applications (0 = off).
-- potionItem: the item a potion, healthstone or bandage icon stands for: an
-- item ID, POTION_BEST the best one in the bags (0 = the icon's own way).
CDM.POTION_BEST = 1
local function PlaceMember(key)
    return key == "" or CDM.ValidEntryKey(key)
end
CDM.SPELL_FIELDS = {
    readyMode = Range(1, 3), powerAlpha = Range(0, 100), powerDesat = Bool01,
    procGlow = Bool01, readyGlow = Bool01, readyResources = Bool01, fullChargeGlow = Bool01,
    chargeSwipe = Bool01, chargeEdge = Bool01, auraGlow = Bool01, pandemic = Bool01, glowStyle = Range(0, 6), glowColor = OwnHex,
    desat = Range(1, 3), hideReady = Bool01, hideAvailableCharges = Bool01, readyAlpha = Range(0, 100), cdAlpha = Range(0, 100),
    showAura = Bool01, auraCountdown = Range(1, 2), replaceAura = Range(0, 2147483647),
    swipe = Range(1, 3), sound = Sound, lossSound = Sound, tts = Bool01, ttsText = BarName,
    threshold = CountdownSeconds, thresholdColor = OwnHex, tenthsSeconds = CountdownSeconds,
    icon = Range(1, 2147483647), showMissing = Bool01, totemCoverage = Bool01,
    totemPulse = Bool01,
    stackGlow = Range(0, 99), stackGlowOp = Range(1, 5), stackColorAt = Range(0, 99), stackColor = OwnHex,
    stackIcon = Range(0, 99), stackIconOp = Range(1, 5), stackIconFile = Range(1, 2147483647),
    -- Where a buff-bar aura is looked for: 1 automatic (audited native aura
    -- identities, then cast polarity), 2 the player, 3 the target, 4 both.
    auraUnit = Range(1, 5),
    timerDuration = Range(0, 600), timerSpell = Range(1, 2147483647),
    -- Countdown and charge/stack text: 1 the bar's setting, 2 show, 3 hide.
    -- textTop: 1 the bar's setting, 2 stacks on top, 3 countdown on top.
    timeText = Range(1, 3), stackText = Range(1, 3), textTop = Range(1, 3),
    showGCD = Bool01, actionGlowSpell = Range(1, 2147483647), actionGlowMode = Range(1, 2),
    actionGlowRequireSpell = Range(1, 2147483647), actionGlowUnit = Range(1, 2), actionUsableGlow = Bool01,
    actionAuraDisplay = Range(1, 6), actionAuraGlow = Range(1, 2),
    requireSpell1 = Condition, requireSpell2 = Condition, requireSpell3 = Condition,
    excludeSpell1 = Condition, excludeSpell2 = Condition, excludeSpell3 = Condition,
    -- Cooldown icons that show only while usable or during the spell alert;
    -- the border while the buff is active ("": the bar's border); a glow on
    -- a missing buff's stand-in; an item's use buff on its icon; the bar
    -- color and name of buff bars and timer bars ("": the bar's color, the
    -- spell's name); sounds when the cooldown starts and a charge returns.
    usableOnly = Bool01, procOnly = Bool01, activeBorder = OwnHex, missingGlow = Bool01, itemAura = Bool01,
    barColor = OwnHex, barText = BarName, usedSound = Sound, chargeSound = Sound,
    -- Zero lets a specialization accept any replacement over a shared filter.
    hideCooling = Bool01, coolingGlow = Bool01, blackCooldown = Bool01, blackNoCharges = Bool01, reserve = Range(1, 3),
    formRule = Range(0, 2147483647), formOutside = Bool01, activeSeconds = Range(0, 600),
    glowHealth = Range(0, 99), glowAbove = Bool01, glowHero = Range(0, 2147483647), glowWithout = Bool01,
    castSound = Sound, castUnit = Range(1, 2), castAny = Bool01,
    procSound = Sound, overrideSound = Sound, overrideSoundSpell = Range(0, 2147483647),
    potionItem = Range(0, 2147483647),
    share = Mates, shareStyle = PlaceMember, shareMaster = PlaceMember,
}
-- Tracking, placeholder visibility, action bars, talent conditions and alerts
-- still belong to the original buff.
CDM.PLACE_STYLE_FIELDS = {
    auraGlow = true, glowStyle = true, glowColor = true, stackGlow = true, stackGlowOp = true,
    swipe = true, pandemic = true, activeBorder = true, barColor = true, barText = true,
    stackIcon = true, stackIconOp = true, stackIconFile = true, stackText = true, stackColorAt = true, stackColor = true,
    timeText = true, threshold = true, thresholdColor = true, tenthsSeconds = true, textTop = true,
}
-- A saved key can be absent, unavailable or on a different place in this spec.
-- A master and one partner use their own appearances. Keep the saved
-- shared style intact for when the pair returns to expiry order.
function CDM.PlaceStyleKey(owner, fields, hosts, away)
    local key = fields and fields.shareStyle
    if not key or hosts[key] ~= owner or away[key] or away[owner] then key = owner end
    local master = fields and fields.shareMaster
    if not master or hosts[master] ~= owner or away[master] or away[owner] then return key end
    local partner
    for member, host in pairs(hosts) do
        if host == owner and member ~= owner and not away[member] then
            -- Only a master borrowing another buff's look needs a separate countdown.
            if partner then return key, nil, master ~= key and master or nil end
            partner = member
        end
    end
    return partner and owner or key, partner
end
-- What an absent per-spell field means where no bar setting stands behind it.
CDM.SPELL_DEFAULTS = { stackColor = "ff5a3c", replaceAura = 0 }
CDM.LIMITS = { specs = 64, entries = 120, hidden = 400, spells = 600 }

local function ValidSpec(value) return type(value) == "number" and value > 0 and value < 100000 and math.floor(value) == value end

-- The parts of CDM.CleanLists, each filling its part of out from data.
local function CleanShared(data, out)
    if type(data.shared) == "table" then
        for slot, list in pairs(data.shared) do
            local index = CDM.SLOT_INDEX[slot]
            if index and CDM.SLOTS[index].custom and type(list) == "table" then
                local clean, seen = {}, {}
                for i = 1, math.min(#list, CDM.LIMITS.entries) do
                    local key = list[i]
                    -- Blizzard record IDs are specialization-specific; shared
                    -- groups accept explicit spells, received auras and items.
                    if CDM.ValidEntryKey(key) and CDM.EntryKind(key) ~= "b" and not seen[key] then
                        clean[#clean + 1], seen[key] = key, true
                    end
                end
                out.shared[slot] = clean
            end
        end
    end
end
local function CleanSpecs(data, out)
    local specCount = 0
    if type(data.specs) == "table" then
        for spec, slots in pairs(data.specs) do
            if ValidSpec(spec) and type(slots) == "table" and specCount < CDM.LIMITS.specs then
                local cleanSlots, any = {}, false
                for slotKey, list in pairs(slots) do
                    if CDM.SLOT_INDEX[slotKey] and type(list) == "table" then
                        local clean, seen = {}, {}
                        for i = 1, math.min(#list, CDM.LIMITS.entries) do
                            local key = list[i]
                            if CDM.ValidEntryKey(key) and not seen[key] then
                                seen[key] = true
                                clean[#clean + 1] = key
                            end
                        end
                        -- Cross-spec additions inherit that spec's live defaults.
                        -- A manual reorder/import materializes an ordinary list.
                        if list.inherit == true and (slotKey == "ess" or slotKey == "uti"
                            or slotKey == "def" or slotKey == "buf" or slotKey == "bar") then clean.inherit = true end
                        cleanSlots[slotKey] = clean
                        any = true
                    end
                end
                if any then
                    out.specs[spec] = cleanSlots
                    specCount = specCount + 1
                end
            end
        end
    end
end
local function CleanHidden(data, out)
    if type(data.hidden) == "table" then
        for spec, set in pairs(data.hidden) do
            if ValidSpec(spec) and type(set) == "table" then
                local clean, count = {}, 0
                for key, flag in pairs(set) do
                    if flag == true and CDM.ValidEntryKey(key) and count < CDM.LIMITS.hidden then
                        clean[key] = true
                        count = count + 1
                    end
                end
                if count > 0 then out.hidden[spec] = clean end
            end
        end
    end
end
-- A copied Blizzard layout is a complete selection for each built-in bar.
-- Older saved lists have no replace map and retain append-new-spells.
local function CleanReplace(data, out)
    if type(data.replace) == "table" then
        for spec, slots in pairs(data.replace) do
            if ValidSpec(spec) and type(slots) == "table" and out.specs[spec] then
                local clean = {}
                for slot, flag in pairs(slots) do
                    if flag == true and CDM.SLOT_INDEX[slot] and out.specs[spec][slot] then
                        clean[slot] = true
                    end
                end
                if next(clean) then out.replace[spec] = clean end
            end
        end
    end
end

-- Returns a clean copy; anything malformed is dropped rather than rejected.
function CDM.CleanLists(data)
    local out = { v = 1, specs = {}, hidden = {}, replace = {}, shared = {} }
    if type(data) ~= "table" then return out end
    CleanShared(data, out)
    CleanSpecs(data, out)
    CleanHidden(data, out)
    CleanReplace(data, out)
    if type(data.autoBars) == "table" then
        local n = 0
        for spec, slot in pairs(data.autoBars) do
            if ValidSpec(spec) and type(slot) == "string" and CDM.SLOT_INDEX[slot] then
                out.autoBars = out.autoBars or {}
                out.autoBars[spec] = slot
                n = n + 1
                if n >= CDM.LIMITS.specs then break end
            end
        end
    end
    return out
end

-- m<ID> is an option key only. A tracker never becomes a draggable bar
-- entry, nor does it inherit a regular target debuff's d<ID> overrides.
local DOT_FIELDS = {
    auraGlow=true, missingGlow=true, glowStyle=true, glowColor=true, pandemic=true,
    sound=true, lossSound=true, showMissing=true, timeText=true, stackText=true,
    threshold=true, thresholdColor=true, tenthsSeconds=true, barColor=true, activeBorder=true,
    stackGlow=true, stackGlowOp=true,
    requireSpell1=true, requireSpell2=true, requireSpell3=true,
    excludeSpell1=true, excludeSpell2=true, excludeSpell3=true,
}
function CDM.MultiDotOption(key, field)
    return type(key) == "string" and #key <= 10 and key:match("^m[1-9]%d*$") ~= nil
        and (not field or DOT_FIELDS[field] == true)
end
local function CleanSpellMap(source)
    local out = {}
    if type(source) ~= "table" then return out end
    local count = 0
    for key, fields in pairs(source) do
        if count >= CDM.LIMITS.spells then break end
        local regular = CDM.ValidEntryKey(key)
        if (regular or CDM.MultiDotOption(key)) and type(fields) == "table" then
            local clean, any = {}, false
            for field, value in pairs(fields) do
                local valid = CDM.SPELL_FIELDS[field]
                if valid and (regular or DOT_FIELDS[field]) then
                    local ok, whole = valid(value)
                    if whole then value = value:sub(1, whole) end
                    if ok or whole then clean[field], any = value, true end
                end
            end
            if any then
                out[key] = clean
                count = count + 1
            end
        end
    end
    return out
end

-- v1's e map is the shared base. v2 adds sparse per-spec differences: clearing
-- a spec choice resumes inheritance, without overwriting the shared value.
function CDM.CleanSpells(data)
    local out = { v = 2, e = {}, s = {} }
    if type(data) ~= "table" then return out end
    out.e = CleanSpellMap(data.e)
    if type(data.s) == "table" then
        local count = 0
        for spec, fields in pairs(data.s) do
            if count >= CDM.LIMITS.specs then break end
            if ValidSpec(spec) then
                local clean = CleanSpellMap(fields)
                -- A secondary group keeps its emptied map, else it would be copied from the primary one again.
                if next(clean) or CDM.SpecGroup(spec) == 2 then out.s[spec], count = clean, count + 1 end
            end
        end
    end
    return out
end

-- The Suite's own choices per specialization, under the user's: every field
-- the user stores wins (0 = off included, Page.StoresOff), a reset returns
-- to it. Keys name Blizzard's records (b + cooldownID).
CDM.SPEC_SPELLS = {
    -- Subtlety Rogue: Unseen Blade (Trickster) shows icon 5927656 from 4
    -- stacks, when Coup de Grace is ready.
    [261] = { b37083 = { stackIcon = 4, stackIconFile = 5927656 } },
}
-- out[key]: under's fields with over's on top, for every key of `keys`.
local function Merge(out, keys, under, over)
    for key in pairs(keys) do
        local merged = {}
        for field, value in pairs(under[key] or {}) do merged[field] = value end
        for field, value in pairs(over[key] or {}) do merged[field] = value end
        out[key] = merged
    end
end
-- Called on a settings/spec change, never from cooldown events. Unmodified
-- entries reuse the base table; only entries with spec or Suite choices need
-- a merge.
function CDM.EffectiveSpells(data, spec)
    local base = type(data) == "table" and type(data.e) == "table" and data.e or {}
    local selected = type(data) == "table" and type(data.s) == "table" and data.s[spec]
    local suite = CDM.SPEC_SPELLS[CDM.BaseSpec(spec)]
    if type(selected) ~= "table" or not next(selected) then selected = nil end
    if not selected and not suite then return base end
    local out = {}
    for key, fields in pairs(base) do out[key] = fields end
    if suite then Merge(out, suite, suite, base) end
    if selected then Merge(out, selected, out, selected) end
    return out
end

-- WoW Forever has one specialization per class and two talent groups (dual
-- specialization). The secondary group keeps its lists, spell choices and
-- bar layout under its specialization plus SECONDARY_SPEC; the primary group
-- keeps the plain specialization, so saved data from before stays its own.
-- Presets, guide rows and Blizzard's catalog read the base specialization.
CDM.SECONDARY_SPEC = 50000
function CDM.BaseSpec(spec)
    local offset = CDM.SECONDARY_SPEC
    if type(spec) == "number" and spec > offset and spec < 2 * offset then return spec - offset end
    return spec
end

-- A saved list, even an empty one, overrides the preset for one talent group.
CDM.MAX_DOTS = 6
local retailDots = { [103] = "155722,1079", [258] = "589,34914,335467", [259] = "703,1943",
    [262] = "188389", [263] = "188389", [265] = "980" }
local foreverDots = {
    ROGUE = "703,1943", PRIEST = "589,2944", WARLOCK = "172,348", DRUID = "8921,5570",
    SHAMAN = "8050", HUNTER = "1978", WARRIOR = "772",
}
function CDM.MultiDotPreset(spec)
    if not spec then return end
    if not NS.Client.isForever or CDM.BaseSpec(spec) == 259 then return retailDots[CDM.BaseSpec(spec)] end
    local _, class = UnitClass("player")
    if NS.Public(class) then return foreverDots[class] end
end
local function ParseDots(value)
    if not value or value == "-" then return end
    local ids, seen = {}, {}
    for part in (value .. ","):gmatch("([^,]*),") do
        local token = part:match("^%s*(%d+)%s*$")
        if not token or #token > 9 or #ids == CDM.MAX_DOTS then return end
        local id = tonumber(token)
        if id == 0 or seen[id] then return end
        ids[#ids + 1], seen[id] = id, true
    end
    return ids
end
function CDM.MultiDotIDs(text, spec)
    if not spec then return end
    local value = ("|" .. (text or "")):match("|" .. spec .. "=([^|]*)")
    local ids = ParseDots(value or CDM.MultiDotPreset(spec))
    if ids then return unpack(ids) end
end

-- The editor and the display must agree when two ranks cover the same DoT.
function CDM.MultiDotFamily(id, all)
    local set = { [id] = true }
    if NS.Client.isForever then
        local aliases = NS.HostBridge.ForeverAuraAliases(id)
        if aliases then for _, spell in ipairs(aliases) do set[spell] = true end end
    end
    for spell in pairs(set) do if all[spell] then return end end
    for spell in pairs(set) do all[spell] = true end
    return { includeSpellIDs = set }
end
function CDM.SetMultiDotIDs(text, spec, value)
    if not spec then return end
    local keep = ("|" .. (text or "")):gsub("|" .. spec .. "=[^|]*", "")
    if value == nil then return keep:sub(2) end
    local list = "-"
    if not value:match("^%s*$") then
        local ids = ParseDots(value)
        if not ids then return end
        if NS.Client.isForever then
            local all = {}
            for _, id in ipairs(ids) do if not CDM.MultiDotFamily(id, all) then return end end
        end
        list = table.concat(ids, ",")
    end
    local result = spec .. "=" .. list .. keep
    if #result <= 2048 then return result end
end
function CDM.SpecGroup(spec) return CDM.BaseSpec(spec) ~= spec and 2 or 1 end
function CDM.GroupSpec(spec, group)
    spec = CDM.BaseSpec(spec)
    if group == 2 and type(spec) == "number" then return spec + CDM.SECONDARY_SPEC end
    return spec
end
-- The storage key of the player's specialization: on WoW Forever the active
-- talent group's (Blizzard_PlayerSpells Camelot ClassTalentsFrame reads
-- C_SpecializationInfo.GetActiveSpecGroup, 1 primary, 2 secondary). The
-- group cannot change in combat: there the last key stands, unread.
function CDM.PlayerSpecKey(spec, last)
    if spec == nil or not NS.Client.isForever then return spec end
    if last ~= nil and CDM.BaseSpec(last) == spec and NS.InCombat() then return last end
    local group = C_SpecializationInfo.GetActiveSpecGroup()
    return CDM.GroupSpec(spec, NS.Public(group) and group == 2 and 2 or 1)
end
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = Copy(item) end
    return out
end
-- A secondary group starts as a copy of the primary one. Its spell map marks first use.
-- Return true when the caller needs to save the decoded copies, even for an older list-only group.
function CDM.SeedGroup(lists, spells, spec)
    local base = CDM.BaseSpec(spec)
    if base == spec or spells.s[spec] then return false end
    if lists.specs[spec] or lists.hidden[spec] or lists.replace[spec] then
        spells.s[spec] = {}
        return true
    end
    local auto = lists.autoBars
    if not (lists.specs[base] or lists.hidden[base] or lists.replace[base] or spells.s[base] or auto and auto[base]) then return false end
    if auto and not auto[spec] then auto[spec] = auto[base] end
    lists.specs[spec], lists.hidden[spec] = Copy(lists.specs[base]), Copy(lists.hidden[base])
    lists.replace[spec], spells.s[spec] = Copy(lists.replace[base]), Copy(spells.s[base]) or {}
    return true
end

-- "Save bar layout per specialization" (runtime Settings.lua): spec is the
-- specialization the flat settings hold now, specs[id] every other one's
-- layout per bar, by setting suffix ("assist": the assisted icon's x/y and anchor).
-- The layout is where a bar sits and how it is arranged: attachment,
-- growth, rows, spacing and size. r marks Essential x/y saved as an offset
-- from Blizzard's bar (essOnViewer). Places of the first format (x, y and
-- the attach target as a) read as that part of the layout.
CDM.LAYOUT_SUFFIXES = { "x", "y", "anchor", "anchorFrame", "side", "gap", "align", "grow", "vertical", "perRow",
    "spacing", "size", "height", "centerFirst", "laterPerRow", "laterSize", "barWidth", "barHeight",
    "followCursor", "mouseX", "mouseY", "emptyX", "emptyY" }
CDM.PLACE_KEYS = { assist = { x = "assistIconX", y = "assistIconY", anchor = "assistIconAnchor" } }
for _, slot in ipairs(CDM.SLOTS) do
    local keys, place = CDM.KEYS[slot.key], {}
    for _, suffix in ipairs(CDM.LAYOUT_SUFFIXES) do place[suffix] = keys[suffix] end
    CDM.PLACE_KEYS[slot.key] = place
end
local function Valid(rule, value)
    if type(rule.default) == "boolean" then return type(value) == "boolean" end
    if type(rule.default) == "string" then return type(value) == "string" and #value <= rule.maxLength end
    return type(value) == "number" and value >= rule.min and value <= rule.max and math.floor(value) == value
end
local function CleanPlace(place, keys)
    if type(place) ~= "table" then return nil end
    local clean, any = {}, false
    for suffix, key in pairs(keys) do
        local value = place[suffix]
        if value == nil and suffix == "anchor" then value = place.a end
        if value ~= nil and Valid(rules[key], value) then clean[suffix], any = value, true end
    end
    if not any then return nil end
    if keys.anchor then clean.r = place.r == true or nil end
    return clean
end
function CDM.CleanPositions(data)
    local out = { v = 2, specs = {} }
    if type(data) ~= "table" then return out end
    if ValidSpec(data.spec) then out.spec = data.spec end
    if type(data.specs) ~= "table" then return out end
    local count = 0
    for spec, places in pairs(data.specs) do
        if count >= CDM.LIMITS.specs then break end
        if ValidSpec(spec) and type(places) == "table" then
            local clean = {}
            for slot, keys in pairs(CDM.PLACE_KEYS) do
                local place = CleanPlace(places[slot], keys)
                -- base: the bar's settings when this layout began to wait (PlaceUntouched).
                if place and spec == out.spec then place.base = CleanPlace(places[slot].base, keys) end
                clean[slot] = place
            end
            if next(clean) then out.specs[spec], count = clean, count + 1 end
        end
    end
    return out
end
-- A profile variant that sets one of a bar's layout settings holds the bar: its settings stay as they are through a
-- specialization change, and the layout of the incoming one waits in positionsData.
function CDM.PlaceHeld(held, slot)
    for _, key in pairs(CDM.PLACE_KEYS[slot]) do
        if held[key] then return true end
    end
    return false
end
-- Whether one of the waiting layouts belongs to a bar no variant holds any more.
function CDM.PlaceReleased(waits, held)
    for slot in pairs(waits) do
        if not CDM.PlaceHeld(held, slot) then return true end
    end
    return false
end
-- Whether nobody placed the bar since its layout began to wait. Older builds noted no base: the saved layout counts.
function CDM.PlaceUntouched(wait, layout, keys)
    local base = wait.base
    if not base then return true end
    for suffix in pairs(keys) do
        if layout[suffix] ~= base[suffix] then return false end
    end
    return base.r == layout.r
end

local Codec = {}
CDM.Codec = Codec
-- Empty strings mean "no customization". Decoding never raises; a damaged
-- string yields the empty structure.
local function Decode(text, Clean)
    if type(text) ~= "string" or text == "" then return Clean(nil) end
    local decode = _G.MSUF_TryDecodeCompactString
    return Clean(type(decode) == "function" and decode(text) or nil)
end
function Codec.DecodeLists(text) return Decode(text, CDM.CleanLists) end
function Codec.DecodeSpells(text) return Decode(text, CDM.CleanSpells) end
function Codec.DecodePositions(text) return Decode(text, CDM.CleanPositions) end
-- Bars a profile variant fills (variantLists, in the lists format): a bar it
-- names for a specialization takes that list as its complete contents; every
-- other bar and specialization keeps the profile's. Keyed by specialization,
-- so Retail and WoW Forever never reach each other's bars. lists: a decoded
-- copy the caller owns.
function CDM.VariantLists(lists, text)
    if type(text) ~= "string" or text == "" then return lists end
    for spec, slots in pairs(Codec.DecodeLists(text).specs) do
        local own, replace = lists.specs[spec] or {}, lists.replace[spec] or {}
        lists.specs[spec], lists.replace[spec] = own, replace
        for slot, list in pairs(slots) do own[slot], replace[slot] = list, true end
    end
    return lists
end
local function Empty(tbl)
    for _, value in pairs(tbl) do
        if type(value) ~= "table" or next(value) ~= nil then return false end
    end
    return true
end
local function Encode(clean, check)
    if check then return "" end
    local encode = _G.MSUF_EncodeCompactTable
    if type(encode) ~= "function" then return nil, "MSUF codec unavailable" end
    local text = encode(clean, "MSUF3")
    if type(text) ~= "string" then return nil, "Could not store the list" end
    if #text > 60000 then return nil, "Too many entries" end
    return text
end
-- A preset captures bar styling only. Never copy contents, anchors or logic.
CDM.BAR_STYLE_KEYS = { "barWidth", "barHeight", "barColor", "barTexture", "barClass", "barBgAlpha", "barIcon",
    "barIconSide", "barName", "barTime", "barFill", "barSmooth", "fillAxis", "barSpark", "barStackColor",
    "barStackColorAt", "barStackColor2", "barStackColorAt2", "barStackColor3", "barStackColorAt3", "barStackMarks",
    "barStackEach", "barChargeDim", "barChargeSegments", "spacing", "border", "borderTexture", "borderColor", "borderClass",
    "showIconBorder", "cdText", "cdSize", "cdX", "cdY", "stackText", "stackSize", "stackPos", "stackX", "stackY" }
local function StyleValue(rule, value)
    if not rule or type(value) ~= type(rule.default) then return false end
    if type(value) == "string" then
        if rule.default:match("^%x%x%x%x%x%x$") then return Hex(value) end
        return #value <= (rule.maxLength or 100) and not value:find("[|%c]")
    end
    return type(value) == "boolean" or Valid(rule, value)
end
local function Styles(data)
    local result, count = {}, 0
    if type(data) ~= "table" then return result end
    for name, style in pairs(data) do
        if Label(name) and name:find("%S") and type(style) == "table" then
            local clean = {}
            for _, key in ipairs(CDM.BAR_STYLE_KEYS) do
                local rule = rules[CDM.KEYS.c1[key]]
                if StyleValue(rule, style[key]) then clean[key] = style[key] end
            end
            if next(clean) then result[name], count = clean, count + 1 end
            if count == 20 then break end
        end
    end
    return result
end
function Codec.DecodeStyles(text) return Decode(text, Styles) end
function Codec.EncodeStyles(data)
    local clean = Styles(data)
    return Encode(clean, not next(clean))
end
function Codec.EncodeLists(data)
    local clean = CDM.CleanLists(data)
    return Encode(clean, Empty(clean.specs) and Empty(clean.hidden) and Empty(clean.replace) and Empty(clean.shared) and not clean.autoBars)
end
function Codec.EncodeSpells(data)
    local clean = CDM.CleanSpells(data)
    return Encode(clean, next(clean.e) == nil and next(clean.s) == nil)
end
-- A shared switch can reach every specialization. An individual switch can
-- only reach its own phrase or the shared one, even after a field reset.
local function HasPhrase(fields)
    return fields and fields.ttsText and fields.ttsText ~= ""
end
function Codec.QuietImportedSpeech(config)
    if not config or not config.spellsData or config.spellsData == "" then return true end
    local data, changed = Codec.DecodeSpells(config.spellsData), false
    for _, base in pairs(data.e) do
        if HasPhrase(base) and base.tts then base.tts, changed = false, true end
    end
    for _, map in pairs(data.s) do
        for key, fields in pairs(map) do
            local base = data.e[key]
            if HasPhrase(fields) then
                -- A later All Specs opt-in must not enable an unseen local phrase.
                if fields.tts ~= false then fields.tts, changed = false, true end
                if base and base.tts then base.tts, changed = false, true end
            elseif fields.tts and HasPhrase(base) then
                fields.tts, changed = false, true
            end
        end
    end
    if not changed then return true end
    local encoded, why = Codec.EncodeSpells(data)
    if not encoded then return false, why end
    config.spellsData = encoded
    return true
end
-- Runtime activation and in-place imports open the same pair of list and spell records.
-- The third result distinguishes a group with no data to inherit from one already opened.
function Codec.SeedTalentGroup(listsData, spellsData, spec)
    local lists, spells = Codec.DecodeLists(listsData), Codec.DecodeSpells(spellsData)
    if not CDM.SeedGroup(lists, spells, spec) then return nil, nil, spells.s[spec] == nil end
    return Codec.EncodeLists(lists), (Codec.EncodeSpells(spells))
end
function Codec.EncodePositions(data)
    local clean = CDM.CleanPositions(data)
    return Encode(clean, clean.spec == nil and next(clean.specs) == nil)
end

------------------------------------------------------------------ sound kit files
-- Retail SoundKitEntry.db2, build 12.1.0.69933: the FileDataID behind each
-- kit offered by Blizzard's Cooldown Viewer. Forever 1.60.1.70009 has the
-- same files: 67 mappings match its SoundKitEntry.db2, and the remaining 26
-- Short sound files are present in its CASC although their kits are absent
-- from that table. Each mapped kit has one file.
-- Files can be played by the same runtime path as SharedMedia and registered
-- with C_UnitAuras.AddAuraSound; unknown kits play through
-- C_Sound.PlaySoundWithOptions, as Blizzard's viewer plays them. The CDM's
-- alerts (Alerts.lua) and the QoL warning sounds (QoL Bootstrap.lua) share it.
-- Data: https://wago.tools/db2/SoundKitEntry/csv?build=12.1.0.69933
-- PATCH CHECK: After Retail or Forever patches, compare Blizzard's
-- CooldownViewerSoundAlertData.lua with SoundKitEntry.db2 in both clients;
-- also check that the Forever Short files remain in CASC. Update this map
-- when kits or FileDataIDs change, then test cooldown-ready and aura gain/loss
-- playback in each game client. These IDs are client assets, not user files.
CDM.SoundKitFiles = {
    [316401] = 7466002, [316406] = 7466004, [316407] = 7466006, [316409] = 7466010,
    [316411] = 7466012, [316412] = 7466014, [316413] = 7466016, [316414] = 7466018,
    [316415] = 7466020, [316419] = 7466026, [316425] = 7466036, [316430] = 7466046,
    [316433] = 7466048, [316434] = 7466050, [316436] = 7466054, [316442] = 7466062,
    [316446] = 7466070, [316447] = 7466072, [316453] = 7466082, [316460] = 7466092,
    [316476] = 7466096, [316477] = 7466098, [316482] = 7466108, [316484] = 7466112,
    [316486] = 7466116, [316492] = 7466124, [316493] = 7466126, [316501] = 7466138,
    [316509] = 7466148, [316528] = 7466899, [316531] = 7466901, [316532] = 7466903,
    [316535] = 7466911, [316536] = 7466913, [316540] = 7466915, [316712] = 7466945,
    [316713] = 7466947, [316715] = 7466951, [316717] = 7466955, [316718] = 7466957,
    [316719] = 7466959, [316722] = 7466965, [316723] = 7466967, [316731] = 7467017,
    [316733] = 7467021, [316735] = 7467023, [316736] = 7467025, [316737] = 7467027,
    [316738] = 7467029, [316739] = 7467031, [316740] = 7467033, [316745] = 7464792,
    [316746] = 7464794, [316748] = 7464798, [316749] = 7464800, [316765] = 7467074,
    [316766] = 7467076, [316768] = 7467080, [316769] = 7467082, [316770] = 7467072,
    [316771] = 7467084, [316773] = 7467088, [316774] = 7467090, [316775] = 7467092,
    [316776] = 7467094, [316778] = 7467098, [316779] = 7467100, [353387] = 7962208,
    [353388] = 7962210, [353389] = 7962212, [353392] = 7962218, [353393] = 7962222,
    [353395] = 7962224, [353397] = 7962228, [353399] = 7962230, [353400] = 7962232,
    [353402] = 7962234, [353404] = 7962236, [353405] = 7962238, [353406] = 7962240,
    [353407] = 7962242, [353408] = 7962244, [353410] = 7962246, [353417] = 7962256,
    [353419] = 7962258, [353420] = 7962260, [353421] = 7962262, [353423] = 7962266,
    [353424] = 7962220, [353425] = 7962248, [353426] = 7962268, [353427] = 7962270,
    [353428] = 7962272,
}

------------------------------------------------------------------ movement spells
-- Movement spells per classID, Retail 12.1 IDs: the Cooldown Manager picker's
-- Movement group (Presets.lua; Forever has its own) and the Movement ability
-- cue's class choices (Options Pages/QualityOfLife/QualityOfLife.lua).
CDM.MovementSpells = {
    [1] = { 100, 6544, 3411, 385952 }, -- Charge, Heroic Leap, Intervene, Shield Charge
    [2] = { 1044, 190784 },            -- Blessing of Freedom, Divine Steed
    [3] = { 781, 186257 },             -- Disengage, Aspect of the Cheetah
    [4] = { 2983, 36554, 195457 },     -- Sprint, Shadowstep, Grappling Hook
    [5] = { 73325, 121536 },           -- Leap of Faith, Angelic Feather
    [6] = { 212552, 48265 },           -- Wraith Walk, Death's Advance
    [7] = { 192063, 79206, 2645, 192077 }, -- Gust of Wind, Spiritwalker's Grace, Ghost Wolf, Wind Rush Totem
    [8] = { 1953, 212653 },            -- Blink, Shimmer
    [9] = { 48020, 111400 },           -- Demonic Circle: Teleport, Burning Rush
    [10] = { 109132, 115008, 119996, 116841 }, -- Roll, Chi Torpedo, Transcendence: Transfer, Tiger's Lust
    [11] = { 1850, 106898, 77761, 77764, 102401, 252216 }, -- Dash, Stampeding Roar (three), Wild Charge, Tiger Dash
    [12] = { 195072, 198793 },         -- Fel Rush, Vengeful Retreat
    [13] = { 358267 },                 -- Hover
}
