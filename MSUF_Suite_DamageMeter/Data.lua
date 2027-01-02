local _, P = ...
local NS, S = P.NS, P.Suite
-- Damage meter runtime. The DamageMeter/*.lua files share the private table
-- below. Loading them touches nothing in the client: frames, events and timers
-- exist only while the module is active and has something to show.
local D = { windows = {}, MAX = 5, KEYS = {}, OVERALL = 0, CURRENT = 1 }
P.DamageMeter = D
-- damageMeterEnabled is declared on the catalog entry (restored on disable).
-- eventUnits: the unit filter each registered event was registered with.
-- watchTypes: the session updates a shown window hears (Data.lua D.SyncWatch).
local M = { styleGen = 0, events = {}, eventUnits = {}, watchTypes = {} }
D.M = M
local Public, Finite = S.Public, S.Finite
-- The client's secret test (Platform.lua) for the per-row readers.
local IsSecret = NS.IsSecret
local floor, format = math.floor, string.format

-- Enum.DamageMeterType values are identical on every client (catalog choice
-- index = value + 1). Dps/Hps lead with the rate, like Blizzard's meter;
-- interrupts and dispels are plain counts. Damage and healing break down
-- into targets as well as spells.
local TYPE = Enum.DamageMeterType
D.TYPE = TYPE
D.perSecond = { [TYPE.Dps] = true, [TYPE.Hps] = true }
D.countOnly = { [TYPE.Interrupts] = true, [TYPE.Dispels] = true }
D.damageTypes = { [TYPE.DamageDone] = true, [TYPE.Dps] = true }
D.healingTypes = { [TYPE.HealingDone] = true, [TYPE.Hps] = true }
D.targetTypes = { [TYPE.DamageDone] = true, [TYPE.Dps] = true, [TYPE.HealingDone] = true, [TYPE.Hps] = true }
-- The threat mode's type value (Threat.lua); nil where the client has none.
D.THREAT = NS.DamageMeterThreatType
-- Catalog choice values (MSUF_Suite/Core/Catalog/DamageMeter.lua).
D.VISIBILITY, D.SESSION, D.ICON = NS.DamageMeterVisibility, NS.DamageMeterSession, NS.DamageMeterIconStyle
D.ROW_BORDER, D.TEXT_STYLE, D.VALUE_FORMAT = NS.DamageMeterRowBorder, NS.DamageMeterTextStyle, NS.DamageMeterValueFormat

-- Per-window setting names, built once so paint and visibility paths never
-- concatenate keys.
local suffixes = { "Type", "Session", "Width", "Height", "X", "Y", "Locked", "LoadVisibility", "GroupCondition", "RequireTarget",
    "HideDungeon", "HideDelve", "HideRaid",
    "HidePvP", "HideWorld", "HideHeaderTimer", "AutoCurrent", "SyncSession", "MythicSwap", "MythicType", "Scale", "ClickThrough",
    "RoleTank", "RoleHealer", "RoleDamager", "RaidRows", "AnchorWindow", "AnchorSide", "AnchorGap", "CombatType", "WipeType",
    "OwnSpells", "MapX", "MapY" }
for i = 1, D.MAX do
    local keys = {}
    for _, suffix in ipairs(suffixes) do keys[suffix] = "w" .. i .. suffix end
    D.KEYS[i] = keys
end

-- Plain junk (nil, NaN, infinity) becomes 0; secret values pass through for
-- C sinks. Runs for every value of every painted row: one secret test, no
-- Lua reader call.
local HUGE = math.huge
function D.Num(value)
    if IsSecret(value) then return value end
    if type(value) == "number" and value == value and value > -HUGE and value < HUGE then return value end
    return 0
end

function D.Count(list)
    if not Public(list) or type(list) ~= "table" then return 0 end
    local count = #list
    return not IsSecret(count) and count or 0
end

function D.EncounterActive()
    local active = C_InstanceEncounter.IsEncounterInProgress()
    return Public(active) and active == true
end

-- Ambiguate accepts secret names; its result goes directly to text sinks.
-- Character-count shortening remains limited to public strings.
function D.Short(name)
    local secret = IsSecret(name)
    if not secret and type(name) ~= "string" then return "" end
    local config = M.config
    if not (config and config.showRealm) then name = Ambiguate(name, "short") end
    if secret or IsSecret(name) then return name end
    local maxChars = config and config.nameMaxChars or 0
    if maxChars <= 0 then return name end
    local index, chars = 1, 0
    while index <= #name and chars < maxChars do
        local first = name:byte(index)
        local bytes = first < 128 and 1 or first < 224 and 2 or first < 240 and 3 or 4
        index = index + bytes
        chars = chars + 1
    end
    if index > #name then return name end
    return name:sub(1, index - 1) .. (config.nameEllipsis and "..." or "")
end

-- Build once per precision. The 12.2 formatter rejects a zero breakpoint
-- even before the first row is painted. Keep zero only for legacy options.
local useFormatter = NS.Client.requiresQuantityTag
local localizedAbbreviation
local englishConfigs = {}
-- Each precision owns a single formatter function. Both menu samples and
-- live windows can keep using their own choice without a mutable shared mode.
local caps = NS.Client.SecretCaps
local formatTag = caps and caps.Format or Enum.SecretTag and Enum.SecretTag.Quantity
local canFormat = caps and NS.Client.HasSecretCaps or formatTag and hassecrettag
local englishLocale = { locale = "enUS" }
local function DefaultNumber(value) return AbbreviateNumbers(value) end
if caps then
    DefaultNumber = function(value, secret)
        if secret == nil then secret = IsSecret(value) end
        if secret and not canFormat(value, formatTag) then return value end
        return AbbreviateNumbers(value)
    end
end
local function EnglishNumber(value)
    if caps and IsSecret(value) and not NS.Client.HasSecretCaps(value, caps.Format) then return value end
    return AbbreviateNumbers(value, englishLocale)
end
local function NumberFormatter(points, locale)
    points[#points + 1] = { breakpoint = useFormatter and 1 or 0, abbreviation = "",
        significandDivisor = 1, fractionDivisor = 1, abbreviationIsGlobal = false }
    if not useFormatter then
        local options = { locale = locale, breakpointData = points }
        return function(value) return AbbreviateNumbers(value, options) end
    end
    local create = C_StringUtil and C_StringUtil.CreateAbbreviatedNumberFormatter
    local formatter = create and create()
    if not (formatter and formatter.SetBreakpoints and formatter.FormatNumber) then return nil end
    formatter:SetBreakpoints(points)
    local fallback = locale and englishLocale or nil
    local fallbackNumber = caps and function(value) return value end or AbbreviateNumbers
    -- Rows already classified each amount. Standalone callers such as recap
    -- and threat supply just the number, which still needs its own check.
    return function(value, secret)
        if secret == nil then secret = IsSecret(value) end
        if secret then
            if not canFormat or not canFormat(value, formatTag) then
                return fallbackNumber(value, fallback)
            end
        elseif value > 0 and value < 1 then
            value = 0
        end
        return formatter:FormatNumber(value)
    end
end
local function LocalizedAbbreviation()
    if localizedAbbreviation then return localizedAbbreviation end
    if C_StringUtil and C_StringUtil.GetDefaultAbbreviationBreakpoints then
        local points = {}
        for _, point in ipairs(C_StringUtil.GetDefaultAbbreviationBreakpoints()) do
            -- Supply our own units tier, leaving the client's defaults untouched.
            if not useFormatter or (point.breakpoint > 1 and point.breakpoint < HUGE) then
                points[#points + 1] = point
            end
        end
        if #points > 0 or not useFormatter then localizedAbbreviation = NumberFormatter(points) end
    end
    return localizedAbbreviation
end
local function EnglishAbbreviation(c)
    local decimals, kDecimals = c.englishDecimals or -1, c.englishKDecimals or -1
    local key = decimals * 10 + kDecimals
    if englishConfigs[key] then return englishConfigs[key] end
    local points = {}
    for _, unit in ipairs({ { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
        local precision = unit[2] == "K" and kDecimals >= 0 and kDecimals or decimals
        if precision < 0 then
            points[#points + 1] = { breakpoint = unit[1] * 10, abbreviation = unit[2],
                significandDivisor = unit[1], fractionDivisor = 1, abbreviationIsGlobal = false }
            points[#points + 1] = { breakpoint = unit[1], abbreviation = unit[2],
                significandDivisor = unit[1] / 10, fractionDivisor = 10, abbreviationIsGlobal = false }
        else
            local fraction = 10 ^ precision
            points[#points + 1] = { breakpoint = unit[1], abbreviation = unit[2],
                significandDivisor = unit[1] / fraction, fractionDivisor = fraction, abbreviationIsGlobal = false }
        end
    end
    englishConfigs[key] = NumberFormatter(points, "enUS")
    return englishConfigs[key]
end

-- A localized integer never needs a custom breakpoint.
D.AbbreviateRate, D.AbbreviateInteger = DefaultNumber, DefaultNumber
function D.ConfigureAbbreviation(target, c)
    target, c = target or D, c or M.config
    if c.englishNumbers then
        local rate = EnglishAbbreviation(c) or EnglishNumber
        target.AbbreviateRate, target.AbbreviateInteger = rate, rate
    else
        target.AbbreviateRate, target.AbbreviateInteger = LocalizedAbbreviation() or DefaultNumber, DefaultNumber
    end
end

-- Other files capture this function at load time, before the first style.
function D.Abbreviate(value)
    return D.AbbreviateRate(value)
end

function D.Clock(seconds)
    seconds = floor(seconds)
    if seconds >= 3600 then return format("%d:%02d:%02d", floor(seconds / 3600), floor(seconds / 60) % 60, seconds % 60) end
    return format("%d:%02d", floor(seconds / 60), seconds % 60)
end

-- Match the saved choice order in Catalog/DamageMeter.lua. The module can
-- still draw its default formats if loaded by an earlier Suite core.
local TIMER_FORMAT = NS.DamageMeterTimerFormat or { PLAIN = 1, PARENTHESES = 2, BRACKETS = 3, BRACES = 4 }
D.TIMER_FORMAT = TIMER_FORMAT
local clockFormats = { [TIMER_FORMAT.PARENTHESES] = "(%s)", [TIMER_FORMAT.BRACKETS] = "[%s]", [TIMER_FORMAT.BRACES] = "{%s}" }
local clockShort = { [TIMER_FORMAT.PLAIN] = "%d:%02d", [TIMER_FORMAT.PARENTHESES] = "(%d:%02d)",
    [TIMER_FORMAT.BRACKETS] = "[%d:%02d]", [TIMER_FORMAT.BRACES] = "{%d:%02d}" }
local clockLong = { [TIMER_FORMAT.PLAIN] = "%d:%02d:%02d", [TIMER_FORMAT.PARENTHESES] = "(%d:%02d:%02d)",
    [TIMER_FORMAT.BRACKETS] = "[%d:%02d:%02d]", [TIMER_FORMAT.BRACES] = "{%d:%02d:%02d}" }
local clockShortTenths = { [TIMER_FORMAT.PLAIN] = "%d:%02d.%d", [TIMER_FORMAT.PARENTHESES] = "(%d:%02d.%d)",
    [TIMER_FORMAT.BRACKETS] = "[%d:%02d.%d]", [TIMER_FORMAT.BRACES] = "{%d:%02d.%d}" }
local clockLongTenths = { [TIMER_FORMAT.PLAIN] = "%d:%02d:%02d.%d", [TIMER_FORMAT.PARENTHESES] = "(%d:%02d:%02d.%d)",
    [TIMER_FORMAT.BRACKETS] = "[%d:%02d:%02d.%d]", [TIMER_FORMAT.BRACES] = "{%d:%02d:%02d.%d}" }

function D.CombatClock(seconds, timerFormat, tenths)
    local text = D.Clock(seconds)
    if tenths then text = text .. "." .. tenths end
    local wrapper = clockFormats[timerFormat]
    return wrapper and format(wrapper, text) or text
end

function D.SetCombatClock(fontString, seconds, timerFormat, tenths)
    seconds = floor(seconds)
    local fmt = timerFormat or TIMER_FORMAT.PLAIN
    if seconds >= 3600 then
        local h, m, s = floor(seconds / 3600), floor(seconds / 60) % 60, seconds % 60
        if tenths then
            fontString:SetFormattedText(clockLongTenths[fmt] or clockLongTenths[TIMER_FORMAT.PLAIN], h, m, s, tenths)
        else
            fontString:SetFormattedText(clockLong[fmt] or clockLong[TIMER_FORMAT.PLAIN], h, m, s)
        end
    else
        local m, s = floor(seconds / 60), seconds % 60
        if tenths then
            fontString:SetFormattedText(clockShortTenths[fmt] or clockShortTenths[TIMER_FORMAT.PLAIN], m, s, tenths)
        else
            fontString:SetFormattedText(clockShort[fmt] or clockShort[TIMER_FORMAT.PLAIN], m, s)
        end
    end
end

-- Blizzard ships localized meter strings with Blizzard_DamageMeter on every
-- client; S.BlizzardText falls back to the suite locale.

local typeGlobals = { "DAMAGE_METER_TYPE_DAMAGE_DONE", "DAMAGE_METER_TYPE_DPS", "DAMAGE_METER_TYPE_HEALING_DONE",
    "DAMAGE_METER_TYPE_HPS", "DAMAGE_METER_TYPE_ABSORBS", "DAMAGE_METER_TYPE_INTERRUPTS", "DAMAGE_METER_TYPE_DISPELS",
    "DAMAGE_METER_TYPE_DAMAGE_TAKEN", "DAMAGE_METER_TYPE_AVOIDABLE_DAMAGE_TAKEN", "DAMAGE_METER_TYPE_DEATHS",
    "DAMAGE_METER_TYPE_ENEMY_DAMAGE_TAKEN" }
function D.TypeName(meterType)
    local labels = NS.DamageMeterTypeLabels
    return S.BlizzardText(typeGlobals[meterType + 1], labels and labels[meterType + 1] or "")
end

function D.Blocked() return S.Text("Details are available after combat.") end

function D.SessionTypes()
    local sessionTypes = Enum.DamageMeterSessionType
    D.OVERALL, D.CURRENT = sessionTypes.Overall, sessionTypes.Current
end

-- GetSessionDurationSeconds is not SecretWhenInCombat; the value is still checked.
function D.Duration(sessionType)
    local value = C_DamageMeter.GetSessionDurationSeconds(sessionType)
    if Finite(value) and value >= 0 then return value end
end

-- A new Current session can lag the combat edge by a moment; the local
-- combat clock caps a stale reading from the previous fight.
function D.LiveDuration()
    local value = D.Duration(D.CURRENT)
    if not M.inCombat or not M.combatStart then return value end
    local elapsed = GetTime() - M.combatStart
    if not value or value > elapsed + 2 then return elapsed end
    return value
end

function S.DamageMeterAvailability()
    local ok, reason = C_DamageMeter.IsDamageMeterAvailable()
    if Public(ok) and ok == false then
        if Public(reason) and type(reason) == "string" and reason ~= "" then return false, reason end
        return false, S.Text("Combat meter data is unavailable")
    end
    return true
end

-- One C API call per paint. Edit Mode shows sample rows while there is no
-- data; a window the options page previews shows its sample fight (Preview.lua).
-- Approximate only the current pull, using the first observation of each
-- public recap ID. Never synthesize a timestamp for a historical segment.
local stamps = {}
function D.ClearDeaths()
    for key in pairs(stamps) do stamps[key] = nil end
end

function D.DeathSecond(win, source)
    local time = source.deathTimeSeconds
    if win.overall then return -1 end
    if Finite(time) and time >= 0 then return floor(time) end
    if not M.config.estimateDeaths or not M.inCombat or win.sessionID or win.sessionType ~= D.CURRENT then return -1 end
    local id = source.deathRecapID
    if not Finite(id) or id <= 0 then return -1 end
    if not stamps[id] then
        local duration = D.LiveDuration()
        if not duration or duration <= 0 then return -1 end
        stamps[id] = -2 - floor(duration)
    end
    return stamps[id]
end

local function Feigning(row)
    if not Public(row.classFilename) or row.classFilename ~= "HUNTER" then return false end
    local id = row.deathRecapID
    if not Public(id) or (id and id ~= 0) then return false end
    local guid = S.PublicText(row.sourceGUID)
    local token = guid and S.PublicText(UnitTokenFromGUID(guid))
    if not token or S.PublicText(UnitGUID(token)) ~= guid then return false end
    local feign = UnitIsFeignDeath(token)
    return Public(feign) and feign == true
end

-- Preserve the session's original indices unless a live feign is confirmed.
-- All readers (including tooltips) then use the same filtered snapshot.
local function DeathSession(win, session)
    local list = session.combatSources
    local keep, skipped = win.deathRows, 0
    for i = 1, D.Count(list) do
        if Public(list[i]) and list[i] and Feigning(list[i]) then
            if skipped == 0 then
                keep = keep or {}
                win.deathRows = keep
                for j = #keep, 1, -1 do keep[j] = nil end
                for j = 1, i - 1 do keep[j] = list[j] end
            end
            skipped = skipped + 1
        elseif skipped > 0 then
            keep[i - skipped] = list[i]
        end
    end
    if skipped == 0 then return session end
    local copy = win.deathSession or {}
    win.deathSession = copy
    for key in pairs(copy) do copy[key] = nil end
    for k, v in pairs(session) do copy[k] = v end
    copy.combatSources = keep
    return copy
end

-- Keep the allocated session maps for reuse. Only currently watched kinds reach
-- SessionUpdated. A key holds its sole recipient or true for a shared route.
local activeWatch, listeners = {}, {}
M.activeWatch, M.listeners = activeWatch, listeners
function D.SyncWatch()
    local watch, n = M.watchTypes, 0
    for kind, sessions in pairs(activeWatch) do
        for key in pairs(sessions) do sessions[key] = nil end
        activeWatch[kind] = nil
    end
    for i = 1, D.MAX do
        local win = D.windows[i]
        local kind = win and win.shown and not win.faded and win.meterType
        if kind and kind ~= D.THREAT then
            n = n + 1
            listeners[n] = win
            local sessions = watch[kind]
            if not sessions then
                sessions = {}
                watch[kind] = sessions
            end
            activeWatch[kind] = sessions
            local key = win.sessionID or 0
            sessions[key] = sessions[key] and true or win
            if win.damageTarget then
                local targets = watch[D.TYPE.EnemyDamageTaken]
                if not targets then targets = {} watch[D.TYPE.EnemyDamageTaken] = targets end
                activeWatch[D.TYPE.EnemyDamageTaken] = targets
                targets[key] = targets[key] and true or win
            end
        end
    end
    for i = #listeners, n + 1, -1 do listeners[i] = nil end
end

-- A filtered window must run its own target filter. Only the native input
-- is common, and the controller clears it at the end of this paint pass.
function D.SnapshotForWindow(windows, index, win, batch, snapshots)
    local meter = win.meterType
    if win.damageTarget and D.damageTypes[meter] and not M.forced and (M.inCombat or NS.IsCombatLocked()) then return end
    local raw
    for i = 1, index - 1 do
        local other = windows[i]
        if other and other.paintBatch == batch and other.meterType == meter and other.previewed == win.previewed
            and (meter == D.THREAT or other.sessionType == win.sessionType and other.sessionID == win.sessionID) then
            if other.damageTarget == win.damageTarget then return other.session, true end
            if snapshots and not raw then raw = snapshots[other] end
        end
    end
    return raw
end

function D.FetchSession(win, raw, snapshots)
    if win.previewed then return D.countOnly[win.meterType] and D.previewCounts or D.previewSample end
    if win.meterType == D.THREAT then
        local session = D.ThreatSession()
        if M.forced and D.Count(session.combatSources) == 0 then return D.Sample(D.THREAT) end
        return session
    end
    if not M.available then return nil end
    -- A pinned target can survive the pull. Its filter cannot display
    -- restricted data. Edit mode still needs a read to select sample rows.
    local filtered = win.damageTarget and D.damageTypes[win.meterType]
    if filtered and not M.forced and (M.inCombat or NS.IsCombatLocked()) then return nil end
    local session = raw
    if not session then
        if win.sessionID then
            session = C_DamageMeter.GetCombatSessionFromID(win.sessionID, win.meterType)
        else
            session = C_DamageMeter.GetCombatSessionFromType(win.sessionType, win.meterType)
        end
    end
    if snapshots and D.damageTypes[win.meterType] and Public(session) then snapshots[win] = session end
    -- Both native getters return a session table or nothing on Retail and
    -- Forever. Keep nil as-is without rechecking that contract every paint.
    if M.forced and D.Count(session and session.combatSources) == 0 then return D.Sample(win.meterType) end
    if win.meterType == TYPE.Deaths and M.config.hideFeign and not win.sessionID and win.sessionType == D.CURRENT
        and Public(session) and session then return DeathSession(win, session) end
    if filtered then return D.FilterSession(win, session) end
    return session
end

function D.FetchSource(win, guid, creature)
    if win.previewed then return D.PreviewSpells(win) end
    if win.damageTarget and D.damageTypes[win.meterType] then return D.FilterSource(win, guid, creature) end
    if not (guid or creature) then return nil end
    local source
    if win.sessionID then
        source = C_DamageMeter.GetCombatSessionSourceFromID(win.sessionID, win.meterType, guid, creature)
    else
        source = C_DamageMeter.GetCombatSessionSourceFromType(win.sessionType, win.meterType, guid, creature)
    end
    return Public(source) and type(source) == "table" and source or nil
end

-- The source getters refuse secret arguments from addon code. Only plain
-- identities go back into the API; in combat that leaves the local player's
-- own row, mapped to UnitGUID("player"). nil,nil means "blocked".
function D.Identity(source, win)
    local guid, creature = source.sourceGUID, source.sourceCreatureID
    if not Public(guid) or type(guid) ~= "string" or guid == "" then guid = nil end
    if not Finite(creature) or creature <= 0 then creature = nil end
    if not guid and not creature then
        local isLocal = source.isLocalPlayer
        if Public(isLocal) and isLocal == true then
            local own = UnitGUID("player")
            if Public(own) and type(own) == "string" and own ~= "" then guid = own end
        end
    end
    if not guid and not creature then guid = D.GroupIdentity(source, win) end
    return guid, creature
end

-- A sample player's Interrupts or Dispels after the 95 s sample fight, by rank (Edit Mode's
-- sample here, the options page's sample fight in Preview.lua).
function D.SampleCount(rank) return math.max(1, 15 - 2 * rank) end

-- A sample player's name on the player's own realm, as a server-qualified name reads, so Show server
-- names and the name length act on it through D.Short as on a real one. Samples are made after login,
-- when GetNormalizedRealmName has its value; GetRealmName stands in for a nil. WoW Forever keeps the
-- bare name (owner 2026-12-11).
function D.SampleName(name)
    if NS.Client.isForever then return name end
    return format("%s-%s", name, GetNormalizedRealmName() or GetRealmName())
end

local samples = {}
local sampleClasses = { "WARRIOR", "MAGE", "PRIEST", "HUNTER", "ROGUE", "DRUID", "PALADIN" }
-- Static sample sessions for Edit Mode (built once).
function D.Sample(meterType)
    if meterType == D.THREAT then return D.ThreatSample() end
    local kind = D.countOnly[meterType] and "count" or "amount"
    local sample = samples[kind]
    if sample then return sample end
    local names = _G.LOCALIZED_CLASS_NAMES_MALE
    local list, total = {}, 0
    for i, class in ipairs(sampleClasses) do
        local amount = kind == "count" and D.SampleCount(i) or floor(52e6 / (i + .35))
        list[i] = {
            name = D.SampleName(names[class] or class),
            classFilename = class,
            specIconID = 0,
            totalAmount = amount,
            amountPerSecond = amount / 95,
            isLocalPlayer = i == 3,
            deathRecapID = 0,
            deathTimeSeconds = 17 * i
        }
        total = total + amount
    end
    sample = { combatSources = list, maxAmount = list[1].totalAmount, totalAmount = total, durationSeconds = 95, isSample = true }
    samples[kind] = sample
    return sample
end

-- Identity test: never probe fields that C-returned sessions do not define.
function D.IsSample(session)
    return session ~= nil and (session == samples.count or session == samples.amount or session == D.threatSample
        or session == D.previewSample or session == D.previewCounts)
end

local groupIndex, groups = {}, {}
local function ByAmount(a, b) return a.amount > b.amount end
-- EnemyDamageTaken: one enemy's spells regrouped by the attacking unit. Plain
-- data only (scratch tables are reused); any secret field returns nil and the
-- caller falls back to the spell list rendered through sinks.
function D.GroupSpells(source)
    local spells = source and source.combatSpells
    if not Public(spells) then return nil end
    local count = D.Count(spells)
    if count == 0 then return nil end
    for key in pairs(groupIndex) do groupIndex[key] = nil end
    local n, sum = 0, 0
    for i = 1, count do
        local spell = spells[i]
        if not Public(spell) or type(spell) ~= "table" then return nil end
        local details = spell.combatSpellDetails
        if not Public(details) or type(details) ~= "table" then return nil end
        local name, amount = details.unitName, spell.totalAmount
        if not Public(name) or type(name) ~= "string" or name == "" or not Finite(amount) then return nil end
        local entry = groupIndex[name]
        if not entry then
            n = n + 1
            entry = groups[n] or {}
            groups[n], groupIndex[name] = entry, entry
            local class, spec = details.unitClassFilename, details.specIconID
            entry.name, entry.amount = name, 0
            entry.class = Public(class) and type(class) == "string" and class or ""
            entry.spec = Finite(spec) and spec or 0
        end
        entry.amount = entry.amount + amount
        sum = sum + amount
    end
    for i = #groups, n + 1, -1 do groups[i] = nil end
    table.sort(groups, ByAmount)
    return groups, n, sum
end

-- The DamageDone source exposes spells, not a per-target total. The inverse
-- EnemyDamageTaken session exposes each enemy's attackers. Build the target
-- totals once, on the first out-of-combat hover, and reuse them until the
-- meter reports new data. Secret or ambiguous identities fail closed.
local function TargetIndex(session)
    if not Public(session) then return nil end
    local sources = session and session.combatSources
    if type(sources) ~= "table" or not Public(sources) then return nil end
    local count = #sources
    if not Public(count) then return nil end
    local full, short = {}, {}
    for index = 1, count do
        local source = sources[index]
        if type(source) ~= "table" or not Public(source) then return nil end
        local name, class = source.name, source.classFilename
        if not Public(name) or type(name) ~= "string" or not Public(class) or type(class) ~= "string" then
            return nil
        end
        local player = { name = name, class = class, source = source }
        if full[name] ~= nil then full[name] = false else full[name] = player end
        local abbreviated = Ambiguate(name, "short")
        if not Public(abbreviated) or type(abbreviated) ~= "string" then return nil end
        if short[abbreviated] ~= nil then short[abbreviated] = false else short[abbreviated] = player end
    end
    return full, short
end

-- The player an attacker row names, or nil. A second result of true marks a
-- name that fits several players: unlike a pet, guardian, totem or NPC (which
-- fit none and are left out), it cannot be told apart.
local function TargetPlayer(full, short, name, class)
    local player = full[name]
    -- A complete realm-qualified name remains usable when its short form is
    -- ambiguous; only short-name lookups must fail closed in that case.
    if not player then
        if name:find("-", 1, true) then return nil, player == false end
        player = short[name]
    end
    if player == false then return nil, true end
    if not player or (class ~= "" and player.class ~= "" and player.class ~= class) then return nil end
    return player.name
end

local function EnemySession(win)
    local session
    if win.sessionID then
        session = C_DamageMeter.GetCombatSessionFromID(win.sessionID, TYPE.EnemyDamageTaken)
    else
        session = C_DamageMeter.GetCombatSessionFromType(win.sessionType, TYPE.EnemyDamageTaken)
    end
    return type(session) == "table" and Public(session) and session or nil
end

local function EnemySource(win, guid, creature)
    local function Fetch(sourceGUID, sourceCreatureID)
        if win.sessionID then
            return C_DamageMeter.GetCombatSessionSourceFromID(win.sessionID, TYPE.EnemyDamageTaken, sourceGUID,
                sourceCreatureID)
        end
        return C_DamageMeter.GetCombatSessionSourceFromType(win.sessionType, TYPE.EnemyDamageTaken, sourceGUID,
            sourceCreatureID)
    end
    -- The enemy view is keyed by creature ID on some clients. Prefer that
    -- lookup, then fall back to the exact identity used by Blizzard's UI.
    if creature then
        local detail = Fetch(nil, creature)
        if type(detail) == "table" and D.Count(detail.combatSpells) > 0 then return detail end
    end
    local detail = Fetch(guid, creature)
    if type(detail) == "table" and D.Count(detail.combatSpells) > 0 then return detail end
    if guid and creature then return Fetch(guid, nil) end
    return detail
end

D.TargetIndex, D.TargetPlayer = TargetIndex, TargetPlayer
D.EnemySession, D.EnemySource = EnemySession, EnemySource

local function BuildTargets(win)
    local full, short = TargetIndex(win.session)
    if not full then return nil end
    local enemies = EnemySession(win)
    local sources = enemies and enemies.combatSources
    if type(sources) ~= "table" or not Public(sources) then return nil end
    local count = #sources
    if not Public(count) then return nil end
    local players = {}
    for index = 1, count do
        local enemy = sources[index]
        if type(enemy) ~= "table" or not Public(enemy) then return nil end
        local target = enemy.name
        if not Public(target) or type(target) ~= "string" or target == "" then return nil end
        local guid, creature = D.Identity(enemy)
        if not guid and not creature then return nil end
        local detail = EnemySource(win, guid, creature)
        if type(detail) ~= "table" or not Public(detail) then return nil end
        local spells = detail.combatSpells
        if type(spells) ~= "table" or not Public(spells) then return nil end
        local spellCount = #spells
        if not Public(spellCount) then return nil end
        for spellIndex = 1, spellCount do
            local spell = spells[spellIndex]
            if type(spell) ~= "table" or not Public(spell) then return nil end
            local data = spell.combatSpellDetails
            if type(data) ~= "table" or not Public(data) then return nil end
            local attacker, class = data.unitName, data.unitClassFilename
            if not Public(attacker) or type(attacker) ~= "string"
                or not Public(class) or type(class) ~= "string" then return nil end
            if attacker ~= "" then
                local playerName = TargetPlayer(full, short, attacker, class)
                if playerName then
                    -- The enemy entry's spell total is the amount represented
                    -- by this attacker row in the native meter.
                    local amount = spell.totalAmount
                    if IsSecret(amount) or type(amount) ~= "number" or amount - amount ~= 0 then return nil end
                    if amount > 0 then
                        local player = players[playerName]
                        if not player then
                            player = { list = {}, index = {}, sum = 0 }
                            players[playerName] = player
                        end
                        local entry = player.index[target]
                        if not entry then
                            entry = { name = target, amount = 0, class = "", spec = 0 }
                            player.index[target] = entry
                            player.list[#player.list + 1] = entry
                        end
                        entry.amount = entry.amount + amount
                        player.sum = player.sum + amount
                    end
                end
            end
        end
    end
    for _, player in pairs(players) do
        table.sort(player.list, ByAmount)
        player.index = nil
    end
    return players
end

-- HealingDone/Hps source spells can contain one recipient in their unit
-- details. Aggregate those public values only when the tooltip is opened.
-- A secret field cannot be used as a table key or summed by addon Lua.
local function HealingTargets(detail)
    local spells = detail and detail.combatSpells
    if type(spells) ~= "table" or not Public(spells) then return nil end
    local count = #spells
    if not Public(count) then return nil end
    local index, list, sum = {}, {}, 0
    for i = 1, count do
        local spell = spells[i]
        if type(spell) ~= "table" or not Public(spell) then return nil end
        local data = spell.combatSpellDetails
        if not Public(data) then return nil end
        if type(data) == "table" then
            local name, amount = data.unitName, data.amount
            if not Public(name) or not Public(amount) then return nil end
            if type(name) == "string" and name ~= "" and Finite(amount) and amount > 0 then
                local entry = index[name]
                if not entry then
                    local class, spec = data.unitClassFilename, data.specIconID
                    entry = { name = name, amount = 0,
                        class = Public(class) and type(class) == "string" and class or "",
                        spec = Finite(spec) and spec or 0 }
                    index[name] = entry
                    list[#list + 1] = entry
                end
                entry.amount = entry.amount + amount
                sum = sum + amount
            end
        end
    end
    if #list == 0 then return nil end
    table.sort(list, ByAmount)
    return list, #list, sum
end

function D.InvalidateTargets()
    M.targetRevision = (M.targetRevision or 0) + 1
end

function D.TargetGroups(win, source, detail)
    if M.inCombat or NS.IsCombatLocked() or win.previewed then return nil end
    if win.damageTarget and source and source.targets then return source.targets, 1, source.totalAmount end
    if D.healingTypes[win.meterType] then return HealingTargets(detail) end
    if not D.damageTypes[win.meterType] then return nil end
    if not source then return nil end
    local name = source.name
    if not Public(name) or type(name) ~= "string" then return nil end
    local cache = win.targetCache
    if not cache or cache.revision ~= M.targetRevision or cache.sessionID ~= win.sessionID
        or cache.sessionType ~= win.sessionType then
        cache = { revision = M.targetRevision, sessionID = win.sessionID, sessionType = win.sessionType }
        win.targetCache = cache
    end
    -- The inverse view can arrive shortly after the damage view at a combat
    -- edge. A failed read gets a short cooldown instead of being cached for
    -- the rest of the fight/session.
    local now = GetTime()
    if not cache.players and (not cache.retryAt or now >= cache.retryAt) then
        local players = BuildTargets(win)
        if players and next(players) then
            cache.players, cache.retryAt = players, nil
        else
            cache.retryAt = now + 1
        end
    end
    local player = cache.players and cache.players[name]
    if not player then return nil end
    return player.list, #player.list, player.sum
end
