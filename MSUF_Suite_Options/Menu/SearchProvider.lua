local _, P = ...
local M, Suite = P.M, P.Suite
local Tr = P.Tr

-- English words stay searchable next to the translated text.
local function AddWords(list, text)
    if type(text) ~= "string" or text == "" then return end
    list[#list + 1] = text
    local translated = Tr(text)
    if translated ~= text then list[#list + 1] = translated end
end

P.AddSearchWords = AddWords

function P.SearchLanguageStamp() return Tr("Look") .. "\031" .. Tr("Colors") .. "\031" .. Tr("When shown") end

local choiceLists = setmetatable({}, { __mode = "k" })
function P.SearchChoiceLabels(choices)
    if type(choices) ~= "table" then return end
    local locale = P.SearchLanguageStamp()
    local cached = choiceLists[choices]
    if cached and cached.locale == locale then return cached.words end
    local words = {}
    for _, choice in ipairs(choices) do AddWords(words, choice) end
    choiceLists[choices] = { locale = locale, words = words }
    return words
end

if type(M.RegisterSearchProvider) ~= "function" then return end
local EMPTY_ROWS = {}

-- Each host caps a provider's rows. Keep ordinary modules separate from
-- dynamic bars, partitioned by configured ordinal rather than numeric ID.
-- The host collects sorted provider names once per invalidated rebuild, so
-- the base callback generates every row once and the fixed siblings reuse it.
local ROWS_PER_PROVIDER, EXTRA_PROVIDERS = 4000, 2
local BARS_PER_GROUP = 16
local TRIM_CHECKPOINT_ROWS = 64
local GROUP_COUNT = math.ceil(Suite.DataTextBarLimit / BARS_PER_GROUP)
-- Hosts without per-build storage read the last complete synchronous snapshot.
local legacy = {}
-- Only real, available settings contribute these subjects. Both languages
-- work regardless of the active menu language. Keep each list within the
-- host's twelve-phrase limit and let the host reject ambiguous matches.
local subjects = {
    ["msufsuite.quests.enabled"] = not Suite.Client.isForever and { "questhelper", "quest helper", "quest helpers" } or nil,
    ["msufsuite.cursorEffects.enabled"] = { "gcd ring", "cursor ring", "mauszeiger ring" },
    ["msufsuite.groupDeathAlert.enabled"] = { "death alert", "death announcer", "death announcements", "todesmelder" },
    ["msufsuite.xpBar.enabled"] = { "exp bar", "experience bar", "erfahrungsleiste" },
    ["msufsuite.actionTracker.enabled"] = { "last casts", "recent casts", "last spells", "letzte zauber" },
    ["msufsuite.chatProfileLinks.enabled"] = { "raidprogress", "progressstand", "raidfortschritt" },
    ["msufsuite.minimap.shape"] = {
        "minimap square", "square minimap", "round minimap", "minimap round", "minimap circle", "minimap rectangle",
        "minimap eckig", "minimap rund", "minikarte eckig", "minikarte quadratisch", "minikarte rund", "minimap shape",
    },
    ["msufsuite.minimap.rotate"] = {
        "rotate minimap", "minimap rotate", "minimap rotation", "minimap spinning", "minimap north up",
        "minikarte drehen", "minimap drehen", "minikarte rotation", "minikarte norden oben",
    },
    ["msufsuite.chat.messageTimeVisible"] = {
        "chat fade delay", "chat messages disappear too soon", "chat messages disappear soon", "chat fade later",
        "chat messages stay longer", "keep chat messages longer", "chat messages visible longer", "chat visibility time",
        "chat später ausblenden", "chat länger sichtbar", "chat nachrichten länger anzeigen", "chat nachrichten verschwinden schnell",
    },
    ["msufsuite.chat.messageFadeDuration"] = {
        "chat fade slower", "chat fade faster", "chat fade speed", "chat fade duration", "chat message fade duration",
        "chat messages fade slower", "chat langsamer ausblenden", "chat schneller ausblenden", "chat ausblenddauer",
    },
    ["msufsuite.minimap.mapOpacity"] = {
        "transparent map", "map transparency", "transparent minimap", "minimap transparent", "minimap transparency",
        "minimap opacity", "minikarte durchsichtig", "minimap durchsichtig", "minikarte transparenz", "minimap transparenz",
    },
    ["msufsuite.bags.windowX"] = {
        "move bags", "bags move", "move bag window", "bag position", "bags position", "move inventory",
        "taschen verschieben", "taschenposition", "inventar verschieben", "taschen position",
    },
    ["msufsuite.minimap.drawerKeep"] = {
        "minimap buttons hiding", "minimap buttons missing", "minimap buttons", "show minimap buttons",
        "minimap icons missing", "minimap buttons weg", "minikarte symbole fehlen",
    },
    ["msufsuite.minimap.drawerHide"] = {
        "hide minimap buttons", "hide addon buttons", "hide minimap icons",
        "minimap clutter", "minikarte knöpfe ausblenden", "minimap buttons verstecken", "minikartensymbole ausblenden",
    },
    ["msufsuite.bags.inventoryView"] = {
        "one bag", "one big bag", "single bag", "combine bags", "combined bags", "merge bags", "all bags together",
        "taschen zusammenfassen", "taschen zusammenlegen", "eine tasche", "taschen kombinieren", "taschen verbinden",
    },
    ["msufsuite.bags.sortMode"] = {
        "sort bags", "sort items", "bag sorting", "auto sort bags", "sort inventory", "taschen sortieren",
        "taschen automatisch sortieren", "taschen automatisch sortiern", "inventar sortieren", "taschen sortierung",
    },
    ["msufsuite.bags.hideSearchBar"] = {
        "bag search bar", "bags search bar", "hide bag search bar", "show bag search bar", "bag search missing",
        "bag search", "taschensuche", "suchleiste taschen", "taschen suchleiste", "taschen suche",
    },
    ["msufsuite.nameplates.plateMaxDistanceMode"] = {
        "nameplate distance", "nameplates distance", "nameplate range", "maximum nameplate distance", "nameplate draw distance",
        "namensplaketten reichweite", "sichtweite namensplaketten", "namensplaketten entfernung",
    },
    ["msufsuite.chat.timestampFormat"] = {
        "chat timestamps", "chat timestamp format", "timestamps chat", "chat time format", "message timestamps",
        "chat zeitstempel", "zeitstempel chat", "uhrzeit chat", "chat uhrzeit",
    },
    -- The warning threshold enables the color control. A question about when
    -- numbers turn red should still reach an editable field with warnings off.
    ["msufsuite.cooldownManager.thresholdSeconds"] = {
        "cooldown text red when nearly ready", "cooldown text turns red", "red cooldown text", "countdown warning time",
        "cooldown warning threshold", "cooldown numbers turn red", "rote cooldown zahlen", "cooldown warnschwelle",
        "cooldown text red", "cooldown numbers red", "cooldown zahlen rot", "cooldown zahlen werden rot",
    },
    ["msufsuite.cooldownManager.thresholdColor"] = {
        "cooldown warning color", "countdown warning color", "expiring cooldown color", "low cooldown color", "cdm warning color",
        "cooldown warnfarbe", "ablaufende cooldowns farbe",
    },
    ["msufsuite.nameplates.plateSimpleFriendlyPlayer"] = {
        "friendly nameplates clutter", "friendly nameplates much clutter", "simplify friendly nameplates",
        "friendly plates clutter", "simplify friendly plates", "freundliche namensplaketten vereinfachen",
    },
    ["msufsuite.nameplates.playerGuildNames"] = {
        "guild tags", "hide guild tags", "guild tags over heads", "hide guild tags over peoples heads",
        "hide guild names", "nameplate guild names", "gildennamen ausblenden", "gildennamen namensplaketten",
    },
    ["msufsuite.actionbars.procGlow"] = {
        "actionbar glow", "actionbar glows", "action bar glow", "action bar glows", "proc glow", "glowing action buttons",
        "actionbar procs", "aktionsleisten leuchten", "aktionsleiste leuchteffekt", "spell alert glow", "extra actionbar glows",
    },
    ["msufsuite.cooldownManager.ess_cdText"] = {
        "cd numbers icons", "cooldown numbers icons", "cooldown numbers", "cd numbers", "cdm countdown",
        "cooldown text icons", "countdown icons", "cooldown zahlen", "zahlen cooldowns", "abklingzeit zahlen",
    },
    ["msufsuite.cooldownManager.ess_swipeAlpha"] = {
        "cooldown spiral", "cd spiral", "hide cooldown swipe", "cooldown swipe opacity", "cdm swipe opacity",
        "cooldown spirale", "cooldown spiral wegmachen", "cooldown spirale ausblenden", "abklinganimation ausblenden",
    },
    ["msufsuite.chat.toolbarLocked"] = {
        "lock chat", "unlock chat", "lock chat position", "chat locked", "chat keeps moving", "chat position lock",
        "chat fixieren", "chat sperren", "chat entsperren", "chatfenster fixieren",
    },
    ["msufsuite.chat.fontSize"] = {
        "chat font size", "chat text tiny", "chat text small", "chat text bigger", "chat text size", "chat letters bigger",
        "chat schrift klein", "chat schrift größer", "chatschrift vergrößern", "chat schriftgröße",
    },
}
-- Show the actual choices beside a conversational hit. They are hints,
-- never writes, and use the same translations and client choices as the editor.
local optionKeys = {
    ["msufsuite.bags.inventoryView"] = { 5, 2 },
    ["msufsuite.minimap.shape"] = { 1, 2 },
    ["msufsuite.minimap.rotate"] = { 2, 3 },
    ["msufsuite.actionbars.procGlow"] = { 3, 2 },
    ["msufsuite.nameplates.playerGuildNames"] = { 3, 2 },
    ["msufsuite.nameplates.plateSimpleFriendlyPlayer"] = { 2, 3 },
    ["msufsuite.nameplates.plateMaxDistanceMode"] = { 2 },
}
local function AddSubjects(row)
    if not row.settingKey or row.kind == "section" or row.queryAliases then return end
    local phrases = subjects[row.settingKey]
    if not phrases then return end
    row.queryAliases = phrases
    if row.settingKey == "msufsuite.chat.messageTimeVisible" or row.settingKey == "msufsuite.chat.messageFadeDuration" then
        row.searchOptions = Tr("Fade individual messages")
    elseif row.settingKey == "msufsuite.cooldownManager.thresholdSeconds" then
        row.searchOptions = Tr("Warning countdown color")
    elseif row.settingKey == "msufsuite.cooldownManager.thresholdColor" then
        row.searchOptions = Tr("Warning countdown below (seconds)")
    end
    local options = optionKeys[row.settingKey]
    local spec = options and P.catalog[row.suiteModuleId]
    local rule = spec and spec.rules[row.suiteRuleKey]
    if not rule or not rule.choices then return end
    local labels = {}
    for _, index in ipairs(options) do
        if rule.choices[index] then labels[#labels + 1] = Tr(rule.choices[index]) end
    end
    if #labels > 0 then row.searchOptions = table.concat(labels, " / ") end
end
-- A native or unavailable control has no Suite route. Show its answer
-- in search without opening a different setting.
local function AddAnswer(rows, page, label, help, phrases)
    rows[#rows + 1] = { pageKey = page, kind = "faq", label = label, help = help,
        noOpen = true, queryPhrases = phrases, keywords = phrases }
end

local function AddPageHelp(rows, page)
    local label, help, phrases
    if page == "suite_nameplates" then
        label = Tr("Name above my character")
        help = Tr("In WoW settings, open Nameplates and turn off your own name under Names.")
        phrases = { "hide my name above my character", "hide my overhead name", "hide own name above character",
            "hide name above my head", "my name above my head", "own overhead name", "hide my name over my head",
            "eigenen namen über spielerfigur wegmachen", "eigenen namen ausblenden", "namen über meinem kopf ausblenden",
            "eigenen namen über dem charakter ausblenden", "name über meinem charakter" }
    elseif page == "suite_qualityOfLife" and Suite.Client.isForever then
        AddAnswer(rows, page, Tr("Cursor highlight"), Tr("Cursor highlight is available only in Retail"),
            subjects["msufsuite.cursorEffects.enabled"])
        label = Tr("Character profile links")
        help = Tr("Character profile links are available only in Retail")
        phrases = { "raidprogress", "progressstand", "raid progress", "raidfortschritt", "raid fortschritt", "bewerber fortschritt" }
    elseif page == "suite_chat" then
        label = Tr("Chat channel colors")
        help = Tr("In WoW chat settings, open Channels and click the color next to a channel.")
        phrases = { "channel colors", "chat channel colors", "chat channel colours", "channel colours", "color chat channels",
            "chatkanäle farbig", "kanalfarben", "chat kanalfarben", "chat kanal farben", "chatkanäle farbig einstellen" }
    else
        return
    end
    AddAnswer(rows, page, label, help, phrases)
end

-- The host owns the expanded text and exact target once it has read an editor row.
-- Keep actions and availability per result without pinning its keyword and choice builders.
local function ResultData(row, sections)
    local section = row.sectionId
    local meta = sections[section]
    if not meta or meta.__index.suiteModuleId ~= row.suiteModuleId or meta.__index.pageKey ~= row.pageKey then
        meta = { __index = { pageKey = row.pageKey, sectionId = section, suiteModuleId = row.suiteModuleId, suiteEditorRow = true } }
        if section then sections[section] = meta end
    end
    local result = setmetatable({
        kind = row.kind, label = row.label, settingKey = row.settingKey, suiteRuleKey = row.suiteRuleKey,
        foldKey = row.foldKey, foldName = row.foldName, foldSection = row.foldSection, inactive = row.inactive,
    }, meta)
    if row.searchSwitch then
        result.searchSwitch, result.suiteSwitchModule, result.suiteSwitchKey = row.searchSwitch, row.suiteSwitchModule, row.suiteSwitchKey
    end
    if row.searchOptions then result.searchOptions = row.searchOptions end
    return result
end

local function Partition(checkpoint, appendEditorRows, snapshot)
    local ordinal = {}
    for index, bar in ipairs(Suite.DataTextBarIDs(P.S.Config("dataTexts"))) do
        ordinal[tostring(bar)] = math.ceil(index / BARS_PER_GROUP)
    end
    local rows, baseCount = P.SearchRows(checkpoint, appendEditorRows), 0
    -- Keep ordinary builds in one array. A large dynamic-bar profile needs a
    -- separate base bucket so it can release the large input array promptly.
    local base = #rows <= 2 * ROWS_PER_PROVIDER and rows or {}
    local groups, overflow, sections = {}, {}, {}
    for read, row in ipairs(rows) do
        if checkpoint then checkpoint() end
        if row.kind == "page" and M.Search and M.Search.Rank then
            -- Appended answers pass through the same checkpoint and partition.
            AddPageHelp(rows, row.pageKey)
        else
            AddSubjects(row)
            if snapshot ~= legacy and row.suiteEditorRow then row.searchResultData = ResultData(row, sections) end
        end
        local bar = row.pageKey == "suite_dataTexts" and
            ((row.suiteRuleKey or ""):match("^bar(%d+)") or (row.sectionId or ""):match("^suite_dataTexts_bar(%d+)"))
        local group = bar and ordinal[bar]
        if group then
            local rows = groups[group]
            if not rows then
                rows = {}
                groups[group] = rows
            end
            rows[#rows + 1] = row
        elseif not bar then
            local page = math.floor(baseCount / ROWS_PER_PROVIDER)
            if page == 0 then
                if base ~= rows or baseCount + 1 ~= read then base[baseCount + 1] = row end
            else
                local bucket = overflow[page]
                if not bucket then
                    bucket = {}
                    overflow[page] = bucket
                end
                bucket[#bucket + 1] = row
            end
            baseCount = baseCount + 1
        end
    end
    if base == rows then
        for index = #rows, math.min(baseCount, ROWS_PER_PROVIDER) + 1, -1 do
            rows[index] = nil
            if checkpoint and index % TRIM_CHECKPOINT_ROWS == 0 then checkpoint() end
        end
    end
    -- Sibling providers see either the old complete partition or the new one.
    snapshot.barGroups, snapshot.controlOverflow = groups, overflow
    return base
end

-- Cooperative hosts request each sibling once per build. Transfer its rows to the
-- active walk. Synchronous hosts can still read their complete snapshot repeatedly.
local function RegisterSibling(name, index, key)
    local function Collect()
        local buckets = legacy[key]
        return buckets and buckets[index] or EMPTY_ROWS
    end
    local function Take(_, shared)
        if not shared then return Collect(), true end
        local snapshot = shared[legacy]
        local buckets = snapshot and snapshot[key]
        if not buckets then return EMPTY_ROWS, true end
        local result = buckets[index]
        buckets[index] = nil
        return result or EMPTY_ROWS, true
    end
    local function Begin() return Take end
    M.RegisterSearchProvider(name, Collect, nil, Begin)
end

function P.RegisterSuiteSearch(contextChanged)
    local function CollectBase(checkpoint, shared)
        -- The first later context check must compare against what we actually collected.
        local _, appendEditorRows = contextChanged()
        local snapshot = legacy
        if shared then
            snapshot = {}
            shared[legacy] = snapshot
        end
        if not appendEditorRows then
            snapshot.barGroups, snapshot.controlOverflow = nil, nil
            return EMPTY_ROWS
        end
        return Partition(checkpoint, appendEditorRows, snapshot)
    end
    -- The host owns the job and its deadline. Abandoning the step also drops
    -- its coroutine, including its private rows and all loop positions.
    local function BeginBase()
        return coroutine.wrap(function(due, shared)
            local work = 0
            local function Checkpoint()
                work = work + 1
                if work == 4 then
                    work = 0
                    if due() then due = coroutine.yield(nil, false) end
                end
            end
            return CollectBase(Checkpoint, shared), true
        end)
    end
    P.searchRegistered = M.RegisterSearchProvider("MSUF_Suite", CollectBase, contextChanged, BeginBase) == true
    for index = 1, EXTRA_PROVIDERS do
        RegisterSibling("MSUF_Suite.Controls." .. index, index, "controlOverflow")
    end
    for index = 1, GROUP_COUNT do
        RegisterSibling("MSUF_Suite.DataTexts." .. string.format("%02d", index), index, "barGroups")
    end
    if M.InvalidateSearchProvider then
        function P.InvalidateSearch() M.InvalidateSearchProvider("MSUF_Suite") end
    else
        -- Registering again clears the host's cached rows of every provider; the
        -- DataText siblings read the partition the base collector refills first.
        function P.InvalidateSearch() M.RegisterSearchProvider("MSUF_Suite", CollectBase, contextChanged, BeginBase) end
    end
end
