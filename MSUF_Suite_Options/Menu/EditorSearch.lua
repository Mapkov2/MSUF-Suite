local _, P = ...
-- Sidebar and page share a registry index per language and AvailabilityStamp() (what HostAvailable depends on). Adapter hooks:
--   HostLabels[key] names a host setting without a catalog rule. HostAvailable(key) checks availability.
--   Searchable(rule, key) can exclude a rule. SearchHidden(rule, key) includes hidden rules with an editor home.
--   Words supplies extra terms per part as a table or function.
--   PartLabel(part, scope) supplies the current name for matching, results and paths.
--   SearchLabel and NamedParts keep scoped user names out of the shared language index.
local Tr = P.Tr
local EditorSearch = {}
P.EditorSearch = EditorSearch
local Impl = {}

local function Scopes(mod) return mod.registry.Scopes() end
local function ScopeLabel(mod, scope)
    local labels = mod.spec.scopeLabels
    if type(labels) == "function" then return labels(scope) end
    return labels and labels[scope] or nil
end

-- SetSource(nil) restores the page registry after a test override.
function Impl.Source(mod) return mod.searchState.override or mod.registry end

function Impl.SetSource(mod, source)
    mod.searchState.override, mod.searchState.index = source, nil
end

function Impl.Nav(mod)
    local hook = mod.adapter.Nav
    return hook and hook() or mod.nav
end

------------------------------------------------------------------ text
-- Expand dungeon shorthand before losing punctuation, matching Menu2's scoped queries.
local DUNGEON = { m = "mythic plus ", mythic = "mythic plus ", myhtic = "mythic plus " }
local ACCENTS = "aaaaaaaceeeeiiiidnooooo ouuuuyty"
local foldCase, accentMap = P.ElementList.Fold
local function Fold(text)
    if not accentMap then
        accentMap = {}
        for i = 1, #ACCENTS do
            local plain = ACCENTS:sub(i, i)
            if plain ~= " " then accentMap["\195" .. string.char(159 + i)] = plain end
        end
        accentMap["\195\159"] = "ss"
    end
    text = foldCase(tostring(text or "")):gsub("\195[\159-\191]", accentMap)
    text = text:gsub("%f[%w](m%a*)%s*%+", DUNGEON)
    return (text:gsub("[%p%s]+", " "):match("^%s*(.-)%s*$"))
end
EditorSearch.Fold = Fold
function Impl.Fold(_, text) return Fold(text) end

local function Both(english)
    local translated = Tr(english)
    if translated == english then return english end
    return translated .. " " .. english
end

------------------------------------------------------------------ index
-- Exclude rules without a control on this client.
local function SearchableRule(mod, spec, key)
    local rule = spec.rules[key]
    if not rule or not rule.label then return nil end
    -- A catalog-hidden rule is found when the module gives it a home; with an inspector row, by the menu search only.
    local hidden = mod.adapter.SearchHidden
    local globalOnly = rule.hidden and not (hidden and hidden(rule, key))
    if globalOnly and not P.EditorSearchHost.HasRow(mod, key) then return nil end
    local searchable = mod.adapter.Searchable
    if searchable and searchable(rule, key) == false then return nil end
    if spec.controlAvailable and not spec.controlAvailable(rule) then return nil end
    if rule.requires and P.Requires[rule.requires] and not P.Requires[rule.requires]() then return nil end
    return rule, globalOnly
end

-- Intern immutable ordered scopes in this build. Extending one row never changes a sibling.
local function AddKind(state, record, kind)
    if record.kinds and record.kinds[kind] then return end
    local prefix = record.kindList or false
    local nextKinds = state.scopes[prefix] or {}
    state.scopes[prefix] = nextKinds
    local value = nextKinds[kind]
    if not value then
        local list = prefix and { unpack(prefix) } or {}
        list[#list + 1] = kind
        local kinds = {}
        for _, name in ipairs(list) do kinds[name] = true end
        value = { kinds, list }
        nextKinds[kind] = value
    end
    record.kinds, record.kindList = value[1], value[2]
end

local function Words(mod, partKey)
    local words = mod.adapter.Words
    if type(words) == "function" then return words(partKey) end
    return words and words[partKey] or nil
end

local function PartInfo(mod, state, part)
    local info = state.parts[part.key]
    if info then return info end
    info = { key = part.key, part = part, label = Tr(part.label), english = part.label, order = #state.partList + 1 }
    info.fold, info.foldEnglish = Fold(info.label), Fold(part.label)
    info.words = " " .. info.fold .. " " .. info.foldEnglish .. " "
    info.hay = info.words .. Fold(Words(mod, part.key) or "") .. " "
    state.parts[part.key], state.partList[#state.partList + 1] = info, info
    return info
end

local function GroupInfo(mod, state, info, group)
    local sectionId = mod.prefix .. info.key .. "_" .. group.id
    local found = state.groups[sectionId]
    if found then return found end
    local title = group.title or group.id
    found = { id = group.id, group = group, partKey = info.key, title = Tr(title), fold = Fold(Both(title)),
        sectionId = sectionId, labels = {} }
    found.entryMeta = { __index = {
        partKey = info.key, groupId = group.id, sectionId = sectionId, info = info, groupInfo = found, host = false, position = false,
    } }
    state.groups[sectionId] = found
    return found
end

-- Search the wording of a merged widget from any underlying setting's existing identity.
local MERGED_SELECTOR = { choice = true, numberOff = true, pickOrOff = true, mirror = true,
    attachment = true, borderThickness = true, fadeOrTexture = true, position = true, auraSize = true }

local function AddTerms(words, record)
    if record.label then words[#words + 1] = record.label end
    if record.first then words[#words + 1] = record.first end
    for _, choice in ipairs(record.choices or {}) do
        local label = type(choice) == "table" and choice[1] or choice
        if type(label) == "string" then words[#words + 1] = label end
    end
    return words
end

local function ControlWords(state, record)
    if not record then return end
    if not record.control or not MERGED_SELECTOR[record.editor] then
        if not (record.label or record.first or record.choices) then return end
        -- One record can stand for the same setting on every scope: its keys share the list.
        state.controlWords[record] = state.controlWords[record] or AddTerms({}, record)
        return state.controlWords[record]
    end
    local group = record.group
    local controls = state.controlWords[group]
    if not controls then
        controls = {}
        state.controlWords[group] = controls
        for _, member in ipairs(group.records) do
            local id = member.control
            if id and MERGED_SELECTOR[member.editor] then controls[id] = AddTerms(controls[id] or {}, member) end
        end
    end
    return controls[record.control]
end

-- Host keys for one named control (e.g. RGB) share a hit within the same search scope.
-- Preview-only hits select the element directly. Keep global-only hits separate.
local function AddEntry(mod, state, info, groupInfo, key, rule, globalOnly)
    local labels = mod.adapter.HostLabels
    local english = rule and rule.label or labels and labels[key] or (P.EditorSearchHost.OwnerRule(key) or {}).label
    local byLabel = globalOnly and (groupInfo.globalLabels or {}) or groupInfo.labels
    if globalOnly then groupInfo.globalLabels = byLabel end
    local shared = not rule and byLabel[english]
    if shared then
        shared.keys[#shared.keys + 1] = key
        state.byKey[key] = shared
        return shared
    end
    local record = mod.registry.Setting(key)
    local visible = record and record.label or english
    local entry = setmetatable({ key = key, keys = { key }, rule = rule, label = Tr(visible), english = english, visible = visible,
        order = #state.entries + 1, extraWords = record and record.searchWords,
        controlWords = ControlWords(state, record), record = record,
        globalOnly = globalOnly or nil }, groupInfo.entryMeta)
    if not rule then byLabel[english], entry.host = entry, true end
    if mod.registry.PreviewEdited(record) then entry.position = true end
    state.entries[#state.entries + 1], state.byKey[key] = entry, entry
    return entry
end

function EditorSearch.LanguageStamp() return P.SearchLanguageStamp() end

local function Visit(mod, state, spec, part, group, kind, checkpoint)
    local info = PartInfo(mod, state, part)
    local groupInfo = GroupInfo(mod, state, info, group)
    for _, key in ipairs(state.source.SettingsFor(part, group, kind)) do
        if checkpoint then checkpoint() end
        -- An item's switch is indexed with its parent's checklist, not with the item.
        local entry = not (part.checklist and mod.registry.ItemOf(key)) and state.byKey[key]
        if entry == nil and not state.skipped[key] then
            local rule, globalOnly
            if not key:find(".", 1, true) then rule, globalOnly = SearchableRule(mod, spec, key) end
            local host = not rule and not spec.rules[key] and P.EditorSearchHost.HostAvailable(mod, key)
            if rule or host then
                entry = AddEntry(mod, state, info, groupInfo, key, rule, globalOnly or host == "owner")
            else
                state.skipped[key] = true
            end
        end
        if entry then AddKind(state, entry, kind) end
    end
end

local function CharacterCount(text)
    if not text:find("[\128-\255]") then return #text end
    local _, count = text:gsub("[^\128-\191]", "")
    return count
end

-- Folded words used by this page, grouped by length for bounded spelling comparisons.
local function NewVocabulary()
    local lengths, seen, textSeen = {}, {}, {}
    local function AddWord(word)
        if seen[word] then return end
        seen[word] = true
        local length = CharacterCount(word)
        if length >= 5 or length >= 2 and word:find("[\227-\237][\128-\191]") then
            local bucket = lengths[length] or {}
            lengths[length] = bucket
            bucket[#bucket + 1] = word
        end
    end
    local function Add(text)
        if not text or textSeen[text] then return end
        textSeen[text] = true
        for word in text:gmatch("%S+") do AddWord(word) end
    end
    return lengths, Add
end

-- The folded texts of the page's own search; the menu search reads only the entries, so it does without them.
-- Reuse folded captions and choices across scopes for search and spelling.
local function Finish(mod, state)
    if state.pageEntries then return state end
    local folded, translations, empty = {}, {}, {}
    local vocabulary, add = NewVocabulary()
    local function Term(text)
        local term = folded[text]
        if not term then
            term = Fold(text)
            folded[text] = term
            add(term)
        end
        return term
    end
    -- Setting keys are searchable identifiers. Only captions and choices go through translation.
    local function BilingualTerm(text)
        local term = translations[text]
        if not term then
            term = Fold(Both(text))
            translations[text] = term
            add(term)
        end
        return term
    end
    for _, part in ipairs(state.partList) do add(part.hay) end
    for _, group in pairs(state.groups) do add(group.fold) end
    state.vocabulary = vocabulary
    local kindWords = {}
    for _, kind in ipairs(Scopes(mod)) do
        local label = ScopeLabel(mod, kind)
        kindWords[kind] = label and BilingualTerm(label) or ""
    end
    local pageWords = BilingualTerm(P.EditorRegistry.Catalog(mod).title or mod.id)
    local pageEntries = {}
    for _, entry in ipairs(state.entries) do if not entry.globalOnly then pageEntries[#pageEntries + 1] = entry end end
    for _, entry in ipairs(pageEntries) do
        entry.fold, entry.foldEnglish, entry.foldVisible = Term(entry.label), Term(entry.english), Term(entry.visible)
        -- A previous caption still names this exact setting. Host query expansion
        -- can turn a percent sign into an extra word absent from the folded text.
        local first = entry.record and entry.record.first
        if first then entry.foldFirst, entry.foldFirstEnglish = Term(Tr(first)), Term(first) end
        entry.words = " " .. entry.fold .. " " .. BilingualTerm(entry.english) .. " "
        local words = { entry.words, entry.info.hay, entry.groupInfo.fold, pageWords }
        for _, kind in ipairs(entry.kindList) do words[#words + 1] = kindWords[kind] end
        words[#words + 1] = Term(entry.key) .. " "
        -- The registry's searchWords (English and translated): what the setting's former help named.
        if entry.extraWords then words[#words + 1] = BilingualTerm(entry.extraWords) .. " " end
        if entry.rule and entry.rule.help then words[#words + 1] = BilingualTerm(entry.rule.help) end
        for _, label in ipairs(entry.controlWords or empty) do words[#words + 1] = BilingualTerm(label) end
        for _, choice in ipairs(entry.rule and type(entry.rule.choices) == "table" and entry.rule.choices or empty) do
            if type(choice) == "string" then words[#words + 1] = BilingualTerm(choice) end
        end
        entry.hay = table.concat(words, " ") .. " "
        -- Reject groups with no possible matches before ranking individual rows.
        local group = entry.groupInfo
        local terms = group.searchTerms
        if not terms then terms = {} group.searchTerms = terms end
        for _, text in ipairs(words) do terms[text] = true end
    end
    for _, group in pairs(state.groups) do
        local seen, words = {}, {}
        for phrase in pairs(group.searchTerms or {}) do
            for word in phrase:gmatch("%S+") do
                if not seen[word] then seen[word], words[#words + 1] = true, word end
            end
        end
        group.searchHay = " " .. table.concat(words, " ") .. " "
        group.searchTerms = nil
    end
    state.pageEntries = pageEntries
    return state
end

-- A sliced build may be abandoned. Publish only after the registry traversal completes.
local function Index(mod, checkpoint)
    local available, index = mod.adapter.AvailabilityStamp, mod.searchState.index
    local stamp = EditorSearch.LanguageStamp() .. (available and available() or "")
    if index and index.stamp == stamp then return index end
    local source, spec = mod.search.Source(), P.EditorRegistry.Catalog(mod)
    local state = { stamp = stamp, entries = {}, byKey = {}, parts = {}, partList = {}, groups = {}, skipped = {},
        source = source, controlWords = {}, scopes = {} }
    for _, kind in ipairs(Scopes(mod)) do
        for _, part in ipairs(source.PartsFor(kind)) do
            local info = PartInfo(mod, state, part)
            AddKind(state, info, kind)
            -- The part's name on this scope (adapter.PartLabel) finds it too.
            local label = (mod.adapter.SearchLabel or mod.registry.Label)(part, kind, info, state)
            if label and label ~= part.label then
                -- A per-bar title can repeat on all twelve tabs. Index both languages once.
                local words = Fold(Both(label)) .. " "
                if not info.hay:find(" " .. words, 1, true) then info.hay = info.hay .. words end
            end
            for _, group in ipairs(source.GroupsFor(part, kind)) do Visit(mod, state, spec, part, group, kind, checkpoint) end
        end
    end
    state.skipped, state.controlWords, state.scopes = nil, nil, nil
    mod.searchState.index = state
    return state
end

function Impl.Entries(mod, checkpoint) return Finish(mod, Index(mod, checkpoint)).pageEntries end
function Impl.AllEntries(mod, checkpoint) return Index(mod, checkpoint).entries end
function Impl.EntryFor(mod, key) return Index(mod).byKey[key] end
function Impl.PartFor(mod, partKey) return Index(mod).parts[partKey] end
function Impl.GroupFor(mod, sectionId) return Index(mod).groups[sectionId] end
function Impl.KindLabel(mod, kind) return ScopeLabel(mod, kind) end

-- The scope a jump opens: the current one when the setting has it there.
function Impl.KindFor(mod, entry, current)
    if not entry then return current end
    local kinds = entry.kinds
    if current and kinds[current] then return current end
    for _, kind in ipairs(Scopes(mod)) do
        if kinds[kind] then return kind end
    end
    return current
end

------------------------------------------------------------------ query
-- Exact names and prefixes always lead. A query expands player terminology only when the
-- typed words did not already find the row. This is the shared parts and QoL matcher.
local PLAYER_WORDS = {
    { "hp", "health" }, { "mana", "power" }, { "cd", "cooldown" },
    { "nameplate", "plate" }, { "bag", "inventory" }, { "minimap", "map" },
    { "tooltip", "tip" }, { "scale", "size" }, { "font", "text" },
    { "border", "edge" }, { "color", "colour", caption = true }, { "randfarbe", "rahmenfarbe", caption = true },
    { "border color", "border colour", caption = true }, { "цвет рамки", "цвет границы", caption = true },
    { "рамки", "границы" }, { "hide", "show", "visibility" },
}
local EMPTY_ALIASES, captionForms, aliases = {}, {}
local function PlayerAliases()
    if not aliases then
        aliases = {}
        for _, group in ipairs(PLAYER_WORDS) do
            for _, word in ipairs(group) do
                local alternatives = {}
                for _, other in ipairs(group) do
                    if other ~= word then alternatives[#alternatives + 1] = " " .. other end
                end
                aliases[word] = alternatives
                if group.caption then captionForms[word] = group[1] end
            end
        end
    end
    return aliases
end

local function NextCharacter(text, at)
    local byte = text:byte(at)
    if not byte then return at end
    if byte < 128 then return at + 1 end
    if byte < 224 then return at + 2 end
    if byte < 240 then return at + 3 end
    return at + 4
end

-- A replacement, insertion, deletion or adjacent transposition of one UTF-8 character.
local function OneEdit(a, b)
    if math.abs(#a - #b) > 4 then return false end
    local i = 1
    while i <= #a and a:byte(i) == b:byte(i) do i = i + 1 end
    local byte = a:byte(i) or b:byte(i)
    while byte and byte >= 128 and byte < 192 do
        i = i - 1
        byte = a:byte(i)
    end
    local left, right = NextCharacter(a, i), NextCharacter(b, i)
    local tailA, tailB = a:sub(left), b:sub(right)
    if tailA == tailB or tailA == b:sub(i) or tailB == a:sub(i) then return true end
    if #a ~= #b or left > #a or right > #b then return false end
    local nextA, nextB = NextCharacter(a, left), NextCharacter(b, right)
    return a:sub(i, left - 1) == b:sub(right, nextB - 1)
        and a:sub(left, nextA - 1) == b:sub(i, right - 1) and a:sub(nextA) == b:sub(nextB)
end

-- Accordion pages supply completed records on first local use. Editor records collect their
-- distinct words while folding those same visible names and choices in the existing index.
local function Vocabulary(index)
    if index.vocabulary then return index.vocabulary end
    local lengths, add = NewVocabulary()
    for _, section in ipairs(index.sections) do
        add(section.hay)
        for _, entry in ipairs(section.settings) do add(entry.hay) end
    end
    index.vocabulary = lengths
    return lengths
end

local function Spellings(index, word)
    local length = CharacterCount(word)
    local minimum = word:find("[\227-\237][\128-\191]") and 2 or 5
    if length < math.max(2, minimum - 1) then return EMPTY_ALIASES end
    local lexicon, found = Vocabulary(index), {}
    for candidate, alternatives in pairs(PlayerAliases()) do
        if candidate ~= word and OneEdit(word, candidate) then
            for _, alias in ipairs(alternatives) do found[#found + 1] = alias .. " " end
        end
    end
    for size = math.max(minimum, length - 1), length + 1 do
        for _, candidate in ipairs(lexicon[size] or EMPTY_ALIASES) do
            if candidate ~= word and OneEdit(word, candidate) then found[#found + 1] = " " .. candidate .. " " end
        end
    end
    return found
end

local function WordTier(hay, term)
    if hay:find(term.prefix, 1, true) then return 4 end
    local aliases, spellings = term.aliases, term.spellings
    for i = 1, #aliases do
        if hay:find(aliases[i], 1, true) then return 4 end
    end
    for i = 1, #spellings do
        if hay:find(spellings[i], 1, true) then return 5 end
    end
end

local function CaptionTier(record, query, terms)
    if record.foldFirst == query or record.foldFirstEnglish == query then return 1 end
    if record.fold == query or record.foldEnglish == query or record.foldVisible == query then return 1 end
    if #terms == 0 then return end
    query = terms.subject or query
    if record.fold == query or record.foldEnglish == query or record.foldVisible == query then return 1 end
    local equivalent = captionForms[query]
    if equivalent and (captionForms[record.fold] == equivalent or captionForms[record.foldEnglish] == equivalent
        or captionForms[record.foldVisible] == equivalent) then return 2 end
    if record.fold:sub(1, #query) == query or record.foldEnglish:sub(1, #query) == query then return 2 end
    if record.words:find(" " .. query, 1, true) then return 3 end
    if #query >= 3 and record.words:find(query, 1, true) then return 4 end
    if terms.compact and OneEdit(query, record.fold) then return 4 end
end

local function WordMatch(record, terms)
    if #terms == 0 then return end
    local inLabel, tier = #terms > 1, 4
    for _, term in ipairs(terms) do
        local labelMatch = inLabel and WordTier(record.words, term)
        if not labelMatch then inLabel = false end
        local found = labelMatch or WordTier(record.hay, term)
        if not found then return end
        tier = math.max(tier, found)
    end
    return inLabel and (tier == 5 and 4 or 3) or tier
end
local function Tier(record, query, terms)
    return CaptionTier(record, query, terms) or WordMatch(record, terms)
end
EditorSearch.Tier = Tier

-- The part's name on the result's scope (registry.Label: adapter.PartLabel).
local function PartLabel(mod, info, kind)
    if info.names and info.names[kind] then return info.names[kind].label or info.label end
    return Tr(mod.registry.Label(info.part, kind) or info.english)
end

local function Path(mod, kind, info, groupInfo)
    local path, label = {}, ScopeLabel(mod, kind)
    if label then path[1] = Tr(label) end
    path[#path + 1] = PartLabel(mod, info, kind)
    if groupInfo then path[#path + 1] = groupInfo.title end
    return path
end

local function SettingResult(mod, entry, kind, tier)
    return { type = "setting", key = entry.key, keys = entry.keys, label = entry.label, partKey = entry.partKey,
        groupId = entry.groupId, sectionId = entry.sectionId, kind = kind, tier = tier,
        path = Path(mod, kind, entry.info, entry.groupInfo) }
end

-- Whether the part of a result is on now on the result's scope (its switch; a part without one is on).
local function On(mod, part, scope)
    return not mod.rows or select(2, mod.rows.Presence(part, scope)) ~= false
end

local function PartOn(mod, byKind, item)
    local byPart = byKind[item.kind]
    if not byPart then byPart = {} byKind[item.kind] = byPart end
    local on = byPart[item.info]
    if on == nil then
        on = On(mod, item.info.part, item.kind)
        byPart[item.info] = on
    end
    return on
end

-- Within a tier: parts that are on first, then the parts list order, then the shorter name.
local function Ranked(mod, buckets, limit, states)
    local out = {}
    for tier = 1, #buckets do
        local bucket = buckets[tier]
        table.sort(bucket, function(a, b)
            local onA, onB = PartOn(mod, states, a), PartOn(mod, states, b)
            if onA ~= onB then return onA end
            if a.order ~= b.order then return a.order < b.order end
            return #a.label < #b.label
        end)
        for _, item in ipairs(bucket) do
            if limit and #out >= limit then return out end
            out[#out + 1] = item
        end
    end
    return out
end

local function Buckets() return { {}, {}, {}, {}, {} } end

local function QueryWords(query, index, raw)
    local words = {}
    local groups = PlayerAliases()
    local subject, clauses, target = P.HM.ScopedSearch(raw or query)
    if subject then
        words.subject = Fold(subject)
        words.compact = #subject >= 6 and not subject:find(" ", 1, true) and subject:find("[\227-\237][\128-\191]") ~= nil
        words.target = target
        for _, clause in ipairs(clauses) do
            local word, alternatives = clause.word, {}
            for _, alias in ipairs(groups[word] or EMPTY_ALIASES) do alternatives[#alternatives + 1] = alias end
            for _, term in ipairs(clause.terms) do
                if term ~= word then alternatives[#alternatives + 1] = term:find("[\227-\237][\128-\191]") and term or " " .. term end
            end
            local prefix = word:find("[\227-\237][\128-\191]") and word or " " .. word
            words[#words + 1] = { word = word, prefix = prefix, aliases = alternatives, spellings = Spellings(index, word) }
        end
        return words
    end
    for word in query:gmatch("%S+") do
        words[#words + 1] = { word = word, prefix = " " .. word, aliases = groups[word] or EMPTY_ALIASES, spellings = Spellings(index, word) }
    end
    return words
end
EditorSearch.QueryWords = QueryWords

-- Nameplate types each store independent values and offer navigation to the other types.
-- Repeated views of the same bar/window setting share a registry record and select its current scope.
local function ResultIdentity(mod, entry)
    return mod.spec.searchPerStoredKey and entry or entry.record or entry
end
-- Only matching is cached. The current scope and enabled state still decide where each
-- result lands and how it ranks when the player opens another tab or toggles a part.
local function Matches(mod, state, query, raw)
    local matches = state.matches
    if matches and matches.query == raw then return matches end
    matches = { query = raw, entries = {}, parts = {}, tiers = {} }
    local words = QueryWords(query, state, raw)
    local module, key = (words.target or ""):match("^msufsuite%.([^.]+)%.(.+)$")
    local target = key and state.byKey[module == mod.id and key or module .. ":" .. key]
    local groups = {}
    for _, group in pairs(state.groups) do
        local eligible = true
        for _, term in ipairs(words) do
            if not group.searchHay:find(term.word, 1, true) and not WordTier(group.searchHay, term) then
                eligible = false
                break
            end
        end
        groups[group] = eligible
    end
    for _, entry in ipairs(state.pageEntries) do
        local tier = entry == target and 1 or CaptionTier(entry, query, words) or groups[entry.groupInfo] and WordMatch(entry, words)
        if tier then
            matches.entries[#matches.entries + 1] = entry
            matches.tiers[entry] = tier
        end
    end
    for _, info in ipairs(state.partList) do
        local tier = Tier(info, query, words)
        if tier then
            matches.parts[#matches.parts + 1] = info
            matches.tiers[info] = tier
        end
    end
    state.matches = matches
    return matches
end

local function Collect(mod, state, query, kind, raw)
    local settings, other, parts, otherParts = Buckets(), Buckets(), Buckets(), Buckets()
    local matches, chosen = Matches(mod, state, query, raw), {}
    for _, entry in ipairs(matches.entries) do
        local record = ResultIdentity(mod, entry)
        local held = chosen[record]
        -- A nearby bar's typo match must not replace the more specific stored key.
        local tier, previous = matches.tiers[entry], held and matches.tiers[held]
        if not held or tier < previous or tier == previous and entry.kinds[kind] and not held.kinds[kind] then
            chosen[record] = entry
        end
    end
    for _, entry in ipairs(matches.entries) do
        if chosen[ResultIdentity(mod, entry)] == entry then
            local here, tier = entry.kinds[kind], matches.tiers[entry]
            local targetKind = here and kind or entry.kindList[1]
            local bucket = (here and settings or other)[tier]
            bucket[#bucket + 1] = { entry = entry, info = entry.info, label = entry.label, order = entry.order,
                tier = tier, kind = targetKind }
        end
    end
    if state.names then mod.adapter.NamedParts(state, query, kind, parts, otherParts) end
    for _, info in ipairs(matches.parts) do
        local here, tier = info.kinds[kind], matches.tiers[info]
        local scope = here and kind or info.kindList[1]
        local name = info.names and info.names[scope]
        if not (name and name.matched) then
            local bucket = (here and parts or otherParts)[tier]
            bucket[#bucket + 1] = { info = info, label = info.label, order = info.order, tier = tier, kind = scope }
        end
    end
    return settings, other, parts, otherParts
end

local function PartResult(mod, item)
    local info = item.info
    return { type = "part", partKey = info.key, label = PartLabel(mod, info, item.kind), kind = item.kind, tier = item.tier,
        path = Path(mod, item.kind, info) }
end

-- Searches part names, setting names (translated and English), keys and the
-- parts' search words. Results of the given scope come first, as parts and
-- settings; matches only other scopes have are otherKinds. limit caps each
-- list (nil: every match).
function Impl.Query(mod, text, kind, limit)
    local result = { parts = {}, settings = {}, otherKinds = {} }
    if mod.adapter.NamedParts and P.Combat() then return result end
    local query = Fold(text)
    if query == "" then return result end
    local scopes = Scopes(mod)
    local valid = false
    for _, scope in ipairs(scopes) do if scope == kind then valid = true end end
    if not valid then kind = scopes[1] end
    local index = Finish(mod, Index(mod))
    local settings, other, parts, otherParts = Collect(mod, index, query, kind, text)
    local states = {}
    for _, item in ipairs(Ranked(mod, parts, limit, states)) do result.parts[#result.parts + 1] = PartResult(mod, item) end
    for _, item in ipairs(Ranked(mod, settings, limit, states)) do
        result.settings[#result.settings + 1] = SettingResult(mod, item.entry, item.kind, item.tier)
    end
    for _, item in ipairs(Ranked(mod, otherParts, limit, states)) do result.otherKinds[#result.otherKinds + 1] = PartResult(mod, item) end
    for _, item in ipairs(Ranked(mod, other, limit, states)) do
        if limit and #result.otherKinds >= limit then break end
        result.otherKinds[#result.otherKinds + 1] = SettingResult(mod, item.entry, item.kind, item.tier)
    end
    return result
end

-- Opens a result (Enter in the search box): the setting, or the part as a
-- list click opens it (its remembered tab, Basics first), on the result's
-- scope. False in combat.
function Impl.Open(mod, result)
    local nav = mod.search.Nav()
    if not result or P.Combat() then return false end
    if result.type == "part" then return nav.SelectPart(result.partKey, { kind = result.kind, view = true }) ~= false end
    return nav.Reveal(result.key, { kind = result.kind }) == true
end

------------------------------------------------------------------ the parts list's view
-- The search a hit opens through: the module's own, or the one its adapter names (SearchApi: a contract, or a page
-- that searches several modules, HUD).
function Impl.Api(mod)
    local hook = mod.adapter.SearchApi
    return hook and hook() or mod.search
end

local COLOR_MARK, OTHER_TABS = ":::", "Other tabs"
EditorSearch.COLOR_MARK = COLOR_MARK
local NONE = {}

-- The tab an other-scope hit sits on: what leads the path of a hit another module's search brought (its HUD tab),
-- else the scope's label.
local function TabOf(mod, hit)
    if hit.hudModule then return type(hit.path) == "table" and hit.path[1] or nil end
    local label = ScopeLabel(mod, hit.kind)
    return label and Tr(label) or nil
end

-- The unit of a hit's part in `units` (made on its first hit): one per part and scope, and per module for
-- the hits another module's search brought (hit.hudModule).
local function UnitOf(host, units, byId, hit, other)
    local owner = hit.hudModule
    local id = (owner and owner.id or "") .. "\031" .. tostring(hit.kind) .. "\031" .. hit.partKey
    local unit = byId[id]
    if not unit then
        unit = { partKey = hit.partKey, kind = hit.kind, owner = owner, other = other, settings = {}, tier = hit.tier,
            seq = #units + 1, tab = other and host.tabOf(hit) or nil }
        byId[id], units[#units + 1] = unit, unit
    end
    unit.tier = math.min(unit.tier, hit.tier)
    return unit
end

local function AddHit(host, units, byId, hit, other)
    local unit = UnitOf(host, units, byId, hit, other)
    if hit.type == "part" then
        unit.hit, unit.label, unit.partHit = hit, hit.label, true
        return
    end
    unit.settings[#unit.settings + 1] = hit
    local path = hit.path
    unit.label = unit.label or hit.partLabel or type(path) == "table" and path[#path - 1] or hit.label
end

-- The list group a part sits in (a checklist item sits in its parent's).
local function ListGroup(mod, partKey)
    local part = mod.registry.Part(partKey)
    local parent = part and part.checklistParent
    return part and (parent or part).listGroup
end

-- One unit per part with hits, in the query's rank: the hits of the current scope (`here`), then the ones only other
-- scopes, or the other tabs of a page, have (`other`). A unit: partKey, label, kind, tab (what leads the path of an
-- other hit), owner (the module of a hit another module's search brought), hit (what Open takes: the part's own,
-- else one made for it), partHit (its name matched), tier (its best hit's), seq, group (its list group, own hits
-- only), settings = { setting hit, ... }. `host` = { groupOf(partKey) -> the part's list group, tabOf(hit) -> the
-- tab an other-scope hit sits on }; a setting hit may carry partLabel (its part's name) for the unit's heading.
local function Units(host, result)
    local here, other = {}, {}
    local byHere, byOther = {}, {}
    for _, hit in ipairs(result.parts or NONE) do AddHit(host, here, byHere, hit, false) end
    for _, hit in ipairs(result.settings or NONE) do AddHit(host, here, byHere, hit, false) end
    for _, hit in ipairs(result.otherKinds or NONE) do AddHit(host, other, byOther, hit, true) end
    for _, units in ipairs({ here, other }) do
        for _, unit in ipairs(units) do
            unit.hit = unit.hit or { type = "part", partKey = unit.partKey, kind = unit.kind, hudModule = unit.owner,
                label = unit.label, tier = unit.tier }
            if not unit.other then unit.group = host.groupOf(unit.partKey) end
        end
    end
    return here, other
end
EditorSearch.Units = Units

-- Show the translated group for source-specific offsets in place of a preview value.
local function Value(mod, hit)
    local owner, key = hit.hudModule or mod, hit.key
    local rule, record = owner.rows.Rule(key), owner.registry.Setting(key)
    if not rule then return nil end
    if rule.color or record and record.color then return COLOR_MARK end
    if record and (owner.registry.PreviewEdited(record) or record.previewOnly) then
        return record.searchGroup and hit.path[#hit.path] or nil
    end
    local on, spec = P.EditorSearchHost.OnValue(record, rule), P.catalog[owner.id]
    if on ~= true then return P.EditorSearchHost.RenamedState(owner, key, on) end
    local value = spec and spec.rules[key] and P.Get(owner.id, key)
    local text = owner.rows.Format(key, value)
    return text ~= "" and text or nil, value ~= false and (not record or record.off == nil or record.off ~= value)
end

-- What the parts list's search field needs (Menu/ElementListSearch.lua, model.SEARCH): Scope(), Units(text) ->
-- here, other; Open(hit) -> opened; Value(hit) -> text or nil; `other`, the title of the other-scope section.
-- Optional texts (English; a page without a parts list, Menu/PageSearch.lua): hint (the field's placeholder),
-- count ("%d ... · %d ..." of the count line) and empty (the line for no match).
function Impl.List(mod)
    local state = mod.searchState
    if state.list then return state.list end
    local texts = mod.spec.searchTexts or NONE
    local list = { other = texts.otherKinds or OTHER_TABS }
    local host = { tabOf = function(hit) return TabOf(mod, hit) end, groupOf = function(key) return ListGroup(mod, key) end }
    function list.Scope() return P.EditorRegistry.Scope(mod) end
    function list.Units(text) return Units(host, mod.search.Api().Query(text, list.Scope())) end
    function list.Open(hit) return mod.search.Api().Open(hit) end
    function list.On(unit)
        local owner = unit.owner or mod
        local part = owner.registry.Part(unit.partKey)
        return not part or On(owner, part, unit.kind)
    end
    function list.Value(hit) return Value(mod, hit) end
    state.list = list
    return list
end

function EditorSearch.New(mod)
    mod.searchState = mod.searchState or {}
    local search = P.EditorRegistry.Bind(Impl, mod)
    search.Fold = Fold
    if type(mod.spec.scopes) == "table" then search.KINDS = mod.spec.scopes end
    mod.search = search
    return search
end
