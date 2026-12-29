local _, P = ...
-- MSUF's menu search on an editor page. Rows come from the module's registry
-- through its search (EditorSearch.Entries): one per setting, on the section
-- of its part and group (<prefix><part>_<group>), and one per part, so a
-- setting is found before its All settings panel was ever built. Every hit
-- opens on one path through the module's navigation: the target resolver
-- below notes the setting, the page's missing-section resolver (EditorNav)
-- asks ResolveSection first, and that reveals it once, on the right scope.
-- Old section ids from saved favourites and links reach the navigation
-- through the registry's LegacySection. A preview-edited setting (X/Y, size,
-- layer; a catalog rule or a host key), a host color (registry flag color), a
-- host key without a control and a part's own switch (the parts list's switch, a
-- checklist item's checkbox) have no exact control: their hit lands where the
-- navigation reveals it.
-- Menu/Search.lua asks P.EditorSearchHost.AppendRows for every module page.
-- P.EditorSearchHost.New(mod) returns mod.searchHost (P.NameplatesSearchHost)
-- and registers the target resolver (spec.searchResolver names it). Module
-- hooks (mod.adapter, optional): TargetKey(target) -> key (targets that name
-- no setting key), Redirect(target, key, record) -> page, focus, route (a hit
-- another page shows).
local Tr = P.Tr
local EditorSearchHost = {}
P.EditorSearchHost = EditorSearchHost
local Impl = {}

-- Editor index helpers (P.EditorSearch builds its index with them).
-- Whether the inspector builds a row for the key (an overlay, a shared control or its own). A noControl
-- record (a data bar's "Hide place N") is found through its part's row instead.
function EditorSearchHost.HasRow(mod, key)
    local record = mod.registry.Setting(key)
    return record ~= nil and not record.noControl
        and (mod.registry.RowId(record, key) or mod.registry.RowId(record, key, true)) ~= nil
end

-- The catalog rule of another module's setting the page shows ("<module>:<key>"), or nil.
function EditorSearchHost.OwnerRule(key)
    local owner, field = key:match("^([^:]+):(.+)$")
    local spec = owner and P.catalog[owner]
    return spec and spec.rules[field] or nil
end

-- What a toggle's shown name calls On: the stored true, or false for a "Hide ..." rule its record names by the line
-- it hides (off = true). nil: the name stands for a choice several settings make together, which is never On or Off.
local CHOICE_NAMES = { choice = true, fadeOrTexture = true }
function EditorSearchHost.OnValue(record, rule)
    if type(rule.default) ~= "boolean" or rule.choices or not record or not record.label or record.label == rule.label then return true end
    if CHOICE_NAMES[record.editor] then return nil end
    return record.off ~= true
end

-- The state text of a toggle whose name does not stand for the stored true, and whether it is on.
function EditorSearchHost.RenamedState(mod, key, onValue)
    if onValue == nil then return nil end
    local owner, field = key:match("^([^:]+):(.+)$")
    local on = P.Get(owner or mod.id, field or key) == onValue
    return Tr(on and "On" or "Off"), on
end

function EditorSearchHost.HostAvailable(mod, key)
    local labels = mod.adapter.HostLabels
    if not (labels and labels[key]) then
        -- Another module's setting with its own row here is named by its rule ("owner": menu search only).
        local rule = EditorSearchHost.OwnerRule(key)
        return rule ~= nil and rule.label ~= nil and EditorSearchHost.HasRow(mod, key) and "owner"
    end
    local hook = mod.adapter.HostAvailable
    if hook then return hook(key) == true end
    return true
end

------------------------------------------------------------------ rows
local function RowKind(rule)
    if rule.color then return "color" end
    if rule.font or rule.texture or rule.border or rule.choices then return "dropdown" end
    local default = type(rule.default)
    return default == "boolean" and "toggle" or default == "number" and "slider" or default == "string" and "textinput" or nil
end

-- While AppendRows runs: translations, part names, the scope count, each scope's name and each kind
-- list's text, asked once; the search words of each place and setting, which its rows share.
local memo
local NONE = {}
local function Translate(text)
    if not memo then return Tr(text) end
    local translated = memo.tr[text]
    if translated == nil then
        translated = Tr(text)
        memo.tr[text] = translated
    end
    return translated
end

-- English words stay searchable next to their translation (a host that reads word lists adds that itself).
local function Add(list, text)
    if type(text) ~= "string" or text == "" then return end
    list[#list + 1] = text
    if memo.sets then return end
    local translated = Translate(text)
    if translated ~= text then list[#list + 1] = translated end
end

local function KindLabel(mod, kind)
    local label = memo and memo.labels[kind]
    if label == nil then
        label = mod.search.KindLabel(kind) or false
        if memo then memo.labels[kind] = label end
    end
    return label or nil
end

-- The scopes a setting has when it is not on all of them.
local function KindsText(mod, kindList)
    local text = memo and memo.kinds[kindList]
    if text ~= nil then return text or nil end
    if #kindList < (memo and memo.scopes or #mod.registry.Scopes()) then
        local names = {}
        for i = 1, #kindList do
            local label = KindLabel(mod, kindList[i])
            if label then names[#names + 1] = Translate(label) end
        end
        text = #names > 0 and table.concat(names, ", ") or nil
    end
    if memo then memo.kinds[kindList] = text or false end
    return text
end

-- The part's name on the scope a hit opens (registry.Label: adapter.PartLabel).
local function PartLabel(mod, info)
    local label = memo and memo.parts[info]
    if not label then
        label = Translate(mod.registry.Label(info.part, mod.search.KindFor(info, P.EditorRegistry.Scope(mod))) or info.english)
        if memo then memo.parts[info] = label end
    end
    return label
end

local function Breadcrumb(mod, kindList, ...)
    local path = table.concat({ ... }, " > ")
    local kinds = KindsText(mod, kindList)
    return kinds and (kinds .. " > " .. path) or path
end

local function Words(mod, partKey)
    local words = mod.adapter.Words
    if type(words) == "function" then return words(partKey) end
    return words and words[partKey] or nil
end

-- A part or a group of it on one scope list: its search words and its path.
local function Place(mod, info, groupInfo, kindList)
    local at = groupInfo or info
    local places = memo.places[at]
    if not places then places = {} memo.places[at] = places end
    local place = places[kindList]
    if place then return place end
    local list = {}
    Add(list, memo.title)
    Add(list, info.english)
    if groupInfo then Add(list, groupInfo.group.title or groupInfo.id) end
    for _, kind in ipairs(kindList) do Add(list, KindLabel(mod, kind)) end
    local words = Words(mod, info.key)
    if words then list[#list + 1] = words end
    place = { words = list, path = groupInfo and Breadcrumb(mod, kindList, PartLabel(mod, info), groupInfo.title) }
    places[kindList] = place
    return place
end

-- What a setting is called and offers, the same for its copies on other scopes. A host that reads word lists gets a
-- dropdown's choices once more by themselves (choiceLabels).
local function SettingWords(mod, entry, rule, kind)
    local choices = rule and type(rule.choices) == "table" and not (memo.sets and kind == "dropdown") and rule.choices or NONE
    local help, labels = rule and rule.help or "", entry.controlWords or NONE
    local byLabels = memo.settings[labels]
    if not byLabels then byLabels = {} memo.settings[labels] = byLabels end
    local byChoices = byLabels[choices]
    if not byChoices then byChoices = {} byLabels[choices] = byChoices end
    local id = (entry.english or "") .. "\031" .. (entry.extraWords or "") .. "\031" .. help
    local list = byChoices[id]
    if list then return list end
    list = {}
    byChoices[id] = list
    Add(list, entry.english)
    Add(list, entry.extraWords)
    for i = 1, #labels do Add(list, labels[i]) end
    Add(list, help)
    for i = 1, #choices do Add(list, choices[i]) end
    return list
end

local function SetWords(row, own, place, setting)
    if memo.sets then
        row.keywords, row.keywordSets = own, { place.words, setting }
        return row
    end
    own = own or {}
    for _, list in ipairs({ place.words, setting }) do
        for i = 1, #list do own[#own + 1] = list[i] end
    end
    row.keywords = own
    return row
end

local function ChoiceLabels(rule)
    local choices = rule and rule.choices
    if not choices then return nil end
    local labels = memo.choices[choices]
    if labels == nil then
        labels = P.SearchChoiceLabels(choices) or false
        memo.choices[choices] = labels
    end
    return labels or nil
end

-- The setting's identity is the catalog's (P.Meta on its part and group). The
-- row names its setting key and section, not the control id: the host then
-- finds the built control by its key and runs the control's own search
-- preparation, which reveals it inside the inspector.
local function SettingOwner(mod, spec, entry)
    if entry.rule then return spec, entry.key, entry.rule end
    local owner, key = entry.key:match("^([^:]+):(.+)$")
    -- A fed module's setting, or another module's setting this page shows.
    local feed = owner and P.catalog[owner]
    if feed and feed.rules[key] then return feed, key, feed.rules[key] end
    return spec, entry.key, nil
end

local function SettingRow(mod, page, spec, entry)
    local owner, key, rule = SettingOwner(mod, spec, entry)
    local kind, on = rule and RowKind(rule) or "control", true
    if not kind then return nil end
    if kind == "toggle" then on = EditorSearchHost.OnValue(entry.record, rule) end
    if on == nil then kind = "dropdown" end
    local place = Place(mod, entry.info, entry.groupInfo, entry.kindList)
    local label, source = entry.label, entry.visible
    if key == "enabled" and rule then
        local title = Tr(owner.title)
        if label ~= title then label = title .. " - " .. label end
    elseif page.key == "suite_tooltips" then
        if source == "X" then source = "Horizontal offset"
        elseif source == "Y" then source = "Vertical offset" end
        if source ~= entry.visible then label = Tr(source) end
    end
    local own
    if owner ~= spec then own = {} Add(own, owner.title) end
    if mod.id == "chat" and rule and rule.key == "tabPanel" then own = own or {} Add(own, "Tabs inside chat frame") end
    -- The identity P.Meta gives the built control; its other fields are not the row's.
    return SetWords({
        pageKey = page.key, kind = kind, label = label, section = place.path,
        help = rule and rule.help and Translate(rule.help) or nil, choiceLabels = ChoiceLabels(rule),
        suiteModuleId = owner.id, suiteRuleKey = rule and key or nil,
        settingKey = rule and "msufsuite." .. owner.id .. "." .. key or nil,
        suiteSwitchInverted = on == false or nil,
        searchSourceLabel = not rule and source or nil,
        sectionId = entry.sectionId, anchorText = kind == "color" and place.path or nil, suiteEditorRow = true,
    }, own, place, SettingWords(mod, entry, rule, kind))
end

local function PartRow(mod, page, info)
    return SetWords({ pageKey = page.key, kind = "section", label = PartLabel(mod, info), section = KindsText(mod, info.kindList),
        suiteModuleId = mod.id, sectionId = mod.prefix .. info.key }, nil, Place(mod, info, nil, info.kindList), nil)
end

-- Copies of one setting (the same name in the same part and group on another scope: a
-- nameplate type, an action bar, a window; or in a sibling part spec.searchFoldPart names,
-- the addon skins) become one menu result: each copy keeps its own row and target, and
-- the host folds rows of one foldKey, listing their foldName. A name twice on one scope stays two results.
local function FoldName(mod, entry, family)
    if family then return PartLabel(mod, entry.info) end
    return KindsText(mod, entry.kindList)
end

-- A copy for one scope may carry the scope in its name ("Enemy: Debuffs layer"); without it the
-- copies of all scopes are one setting. Returns the English rest, or nil.
local function ScopeFree(mod, entry)
    local kind = #entry.kindList == 1 and KindLabel(mod, entry.kindList[1])
    if not kind then return nil end
    local english = entry.english
    if type(english) == "string" and #english > #kind + 2 and english:sub(1, #kind + 2) == kind .. ": " then return english:sub(#kind + 3), kind end
end

local function Folds(mod, entries, checkpoint)
    local foldPart, byId, families = mod.spec.searchFoldPart, {}, {}
    for _, entry in ipairs(entries) do
        if checkpoint then checkpoint() end
        local family = foldPart and foldPart(entry.partKey)
        local rest, kind = ScopeFree(mod, entry)
        if rest then memo.scopeFree[entry] = Translate(kind) .. ": " end
        local id = mod.id .. "\031" .. (family and ("*" .. family) or entry.partKey) .. "\031" .. (entry.groupId or "")
            .. "\031" .. (rest or entry.english or "")
        local list = byId[id]
        if not list then list = { id = id, part = family ~= nil } byId[id] = list end
        list[#list + 1] = entry
        families[entry] = family
    end
    -- Names only for copies (most settings have one place).
    local folds = {}
    for _, list in pairs(byId) do
        if #list > 1 then
            local seen, clash = {}, false
            for _, entry in ipairs(list) do
                local name = FoldName(mod, entry, families[entry])
                if not name or seen[name] then clash = true break end
                seen[name] = true
                folds[entry] = { list.id, name, part = list.part }
            end
            if clash then for _, entry in ipairs(list) do folds[entry] = nil end end
        end
    end
    return folds
end

-- The switch of a Quality of Life feature has its own result (Menu/Search.lua: its words,
-- its on/off button and its route), so the editor adds no second row for it.
local function FeatureSwitches()
    local switches = {}
    for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
        switches["msufsuite." .. feature.id .. "." .. feature.switch] = true
    end
    return switches
end

-- The menu search asks for each module of a page; true when the rows are ours.
function Impl.AppendRows(mod, rows, page, spec, checkpoint)
    if spec.id ~= mod.id then return false end
    local parts, include, switches = {}, mod.adapter.SidebarSearchable, FeatureSwitches()
    local entries = mod.search.AllEntries(checkpoint)
    memo = { scopes = #mod.registry.Scopes(), labels = {}, kinds = {}, scopeFree = {}, tr = {}, parts = {}, places = {},
        settings = {}, choices = {}, title = spec.title, sets = P.supportsKeywordSets }
    local folds = Folds(mod, entries, checkpoint)
    for _, entry in ipairs(entries) do
        if checkpoint then checkpoint() end
        if not parts[entry.partKey] then
            parts[entry.partKey] = true
            rows[#rows + 1] = PartRow(mod, page, entry.info)
        end
        -- The global sidebar may use one representative for an instance family. In-page search keeps all its keys.
        if not include or include(entry.key) ~= false then
            local row = SettingRow(mod, page, spec, entry)
            if row and row.settingKey and switches[row.settingKey] then row = nil end
            local fold = row and folds[entry]
            if fold then
                -- The folded result lists the foldNames, so its path leaves them out.
                row.foldKey, row.foldName = fold[1], fold[2]
                row.foldSection = fold.part and Breadcrumb(mod, entry.kindList, entry.groupInfo.title)
                    or Breadcrumb(mod, NONE, PartLabel(mod, entry.info), entry.groupInfo.title)
                -- The fold names the scopes, so a scope-named copy shows the shared name.
                local prefix = memo.scopeFree[entry]
                if prefix and row.label:sub(1, #prefix) == prefix then row.label = row.label:sub(#prefix + 1) end
            end
            rows[#rows + 1] = row
        end
    end
    memo = nil
    return true
end

-- Every module with an editor registry: its rows (Menu/Search.lua); false
-- when the page's module has none. A port that registered its data alone
-- (P.EditorRegistry.Register, REGISTRY_FORMAT) gets its editor parts here,
-- on the first search, so its settings and target resolver are there before
-- the page was ever built.
function EditorSearchHost.AppendRows(rows, page, spec, checkpoint)
    local mod = spec and P.EditorRegistry.Modules()[spec.id]
    if not (mod and mod.registry) then return EditorSearchHost.Fed(page, spec) end
    if not mod.searchHost then P.EditorShell.Ensure(mod) end
    local host = mod.searchHost
    if not host then return false end
    -- adapter.PrepareSearch() (DataTexts: register the configured bars) and adapter.SearchRows(rows,
    -- page) (rows of module actions that are not settings) are optional.
    local prepare, extra = mod.adapter.PrepareSearch, mod.adapter.SearchRows
    if prepare then prepare() end
    local result = host.AppendRows(rows, page, spec, checkpoint)
    if result and extra then extra(rows, page) end
    return result
end

-- A catalog module whose settings another module's registry on the same page
-- shows (spec.feeds, e.g. Chat's chatComfort): its rows come with that
-- registry's, so the menu search builds none of its own (true).
function EditorSearchHost.Fed(page, spec)
    for _, mod in pairs(P.EditorRegistry.Modules()) do
        for _, id in ipairs(mod.registry and mod.spec.feeds or {}) do
            -- A separately installed helper still owns its catalog controls
            -- when its editor addon cannot contribute any rows on this client.
            if id == spec.id and page and mod.page == page.key and P.Available(mod.id) then return true end
        end
    end
    return false
end

------------------------------------------------------------------ opening
-- A part and group (or part) section id of these rows, or nil for any other id.
local function NewSection(mod, sectionId)
    local prefix = mod.prefix
    if type(sectionId) ~= "string" or sectionId:sub(1, #prefix) ~= prefix then return nil end
    local group = mod.search.GroupFor(sectionId)
    if group then return mod.search.PartFor(group.partKey), group end
    local rest = sectionId:sub(#prefix + 1)
    if not rest:find("_", 1, true) then return mod.search.PartFor(rest), nil end
end

-- The first setting of a group on that scope, any scope if none has it.
local function FirstEntry(mod, info, group, kind)
    local fallback
    for _, entry in ipairs(mod.search.AllEntries()) do
        if entry.partKey == info.key and entry.groupInfo == group then
            if entry.kinds[kind] then return entry end
            fallback = fallback or entry
        end
    end
    return fallback
end

local function SuiteKey(mod, target)
    local key = type(target) == "table" and type(target.settingKey) == "string"
        and target.settingKey:match("^msufsuite%." .. mod.id .. "%.(.+)$")
    return key or nil
end

-- The setting a target names: its Suite setting key, the module's own answer
-- (adapter.TargetKey), or for host settings, which carry none, the row of
-- that group and label.
local function TargetKey(mod, target)
    local key = SuiteKey(mod, target)
    if key then return key end
    if type(target.settingKey) == "string" then
        local owner, field = target.settingKey:match("^msufsuite%.([^.]+)%.(.+)$")
        local hosted = owner and (owner .. ":" .. field)
        if hosted and mod.registry.Setting(hosted) then return hosted end
    end
    local hook = mod.adapter.TargetKey
    key = hook and hook(target)
    if key then return key end
    local group = mod.search.GroupFor(target.sectionId or "")
    if not group or type(target.label) ~= "string" then return nil end
    local previous = group.labels[target.label]
    if previous then return previous.key end
    for _, entry in pairs(group.labels) do
        if entry.label == target.label or entry.english == target.label or Tr(entry.english) == target.label then
            return entry.key
        end
    end
end

local function Copy(target)
    local copy = {}
    for field, value in pairs(target) do copy[field] = value end
    return copy
end

-- The hit being opened (its setting key) and where it landed: MSUF asks the
-- missing-section resolver again while it scrolls to the hit and prepares the
-- found row, so each hit reveals once.
local function View(nav)
    local kind, part, tab = nav.Current()
    return tostring(kind) .. "\031" .. tostring(part) .. "\031" .. tostring(tab)
end

local function Landed(mod, field, value, nav)
    local landed = mod.hostState.landed
    return landed ~= nil and landed[field] == value and landed.view == View(nav)
end

-- Named search resolver: runs before MSUF selects the page. A hit another
-- page shows goes there (adapter.Redirect); any other hit notes its setting
-- for ResolveSection. A preview-edited setting has no control, so its hit
-- lands on what the navigation reveals.
function Impl.ResolveTarget(mod, page, target)
    local state = mod.hostState
    state.pending, state.pendingScope, state.landed = nil, nil, nil
    if page ~= mod.page or type(target) ~= "table" then return end
    -- The native host runs each named resolver in order. A former page owner may already have
    -- rewritten this exact setting as a part, preview, or palette target before this callback.
    if target.suiteRevealOwner == mod.id and mod.registry.Setting(target.suiteRevealKey) then
        state.pending = target.suiteRevealKey
        return
    end
    local key = TargetKey(mod, target)
    local record = key and mod.registry.Setting(key)
    if not record or record.font == "suite" and not mod.rows.SuiteFont() then
        local redirect = mod.adapter.Redirect
        local destination, focus, route
        if redirect then destination, focus, route = redirect(target, key, record) end
        if destination then return destination, focus, route end
        if not record then return end
    end
    state.pending = key
    -- A stored bar key names its exact scope. A favorite can open that row without indexing the
    -- settings of every other imported bar. Search results still use the full index.
    local kind = mod.spec.storedScope and mod.spec.storedScope(key)
    local sectionId, position, host, entry
    if kind then
        local part, group = mod.registry.HomeOf(key)
        sectionId, position = mod.registry.SectionId(part, group), mod.registry.PreviewEdited(record)
        state.pendingScope = kind
    else
        entry = mod.search.EntryFor(key)
        if not entry then
            -- A warm overlay action can retain its control identity but lose its section in the
            -- host catalog. Restore the owning group so selecting it also restores the right scope.
            if target.sectionId or not target.controlId then return end
            local part, group = mod.registry.PartOf(key)
            if not group then return end
            local focus = Copy(target)
            focus.sectionId = mod.registry.SectionId(part, group)
            focus.suiteRevealOwner, focus.suiteRevealKey = mod.id, key
            return page, focus
        end
        sectionId, position, host = entry.sectionId, entry.position, entry.host
        kind = mod.search.KindFor(entry, P.EditorRegistry.Scope(mod))
    end
    -- A combination tile can also write a setting that keeps its own control in another section.
    local homes = P.EditorHomes.Of(mod)
    local tiles = homes and homes.Index().tileKeys
    local combination = tiles and (tiles[record[1]] or tiles[key])
    local tiled
    if combination and not (entry and entry.rule and entry.rule.color) then
        local part = mod.registry.HomeOf(key)
        local _, home = homes.Place(part, key)
        _, tiled = homes.GroupOf(home.panel, key, kind, mod.rows.SuiteFont(), part)
    end
    -- The inspector scrolls its own rows. An exact host target would also scroll the entire page.
    -- A separate control also written by a combination tile needs its identity to distinguish the two.
    local landed = mod.adapter.searchInColumn and not combination or tiled or position or record.color or host and record.noControl
        or record.control and record.control ~= key or mod.registry.SwitchOnly(record, key)
    local blocked = record.showWhen and P.MergedRows.HiddenBy(mod.id, record, key, kind)
    if not (landed or blocked or target.sectionId ~= sectionId) then return end
    local copy = Copy(target)
    copy.sectionId = sectionId
    if landed or blocked then
        copy.suiteRevealOwner, copy.suiteRevealKey = mod.id, key
        copy.settingKey, copy.controlId, copy.controlPath, copy.identityKey = nil, nil, nil, nil
    end
    return page, copy
end

-- Reveals what a section id names: the noted setting, the first setting of a
-- group, a status offset, an old section id the registry places (before a
-- part of the same name), or a part. Returns the section id that shows.
local function Open(mod, nav, sectionId, key, storedScope)
    local ui = mod.nav.ui
    local action = ui and ui.revealMore and sectionId:match("^" .. mod.prefix .. "more_(.+)$")
    if action and ui.revealMore(action) then return "view.more" end
    if key and storedScope then
        nav.Reveal(key, { kind = storedScope, quiet = true })
        return sectionId, key
    end
    local current = (nav.Current())
    local info, group = NewSection(mod, sectionId)
    local entry = key and mod.search.EntryFor(key)
    local sectionOnly = not key
    if sectionOnly then
        entry = group and FirstEntry(mod, info, group, current)
            or mod.search.EntryFor(sectionId:match("^" .. mod.prefix .. "status_offset_(.+)$") or "")
        key = entry and entry.key
    end
    if key then
        nav.Reveal(key, { kind = mod.search.KindFor(entry, current), quiet = true, beacon = mod.adapter.searchInColumn,
            sectionOnly = sectionOnly })
        return entry and entry.sectionId or sectionId, key
    end
    if mod.search.Source().LegacySection(sectionId) then
        nav.RevealSection(sectionId)
        return sectionId
    end
    if not info then return nil end
    nav.SelectPart(info.key, { kind = info.kinds[current] and current or info.kindList[1], tab = "all", view = true })
    return sectionId
end

-- The page's missing-section resolver asks this first. True and the section
-- id that shows when the navigation took the section; a section MSUF asks
-- for again while it shows opens no second time.
function Impl.ResolveSection(mod, sectionId)
    if type(sectionId) ~= "string" then return false end
    local nav, state = mod.search.Nav(), mod.hostState
    if Landed(mod, "sectionId", sectionId, nav) then return true, state.landed.shown end
    local key, scope = state.pending, state.pendingScope
    state.pending, state.pendingScope, state.landed = nil, nil, nil
    local shown, revealed = Open(mod, nav, sectionId, key, scope)
    if not shown then return false end
    state.landed = { sectionId = sectionId, shown = shown, key = revealed, view = View(nav) }
    return true, shown
end

-- A found row's preparation before MSUF focuses it (EditorSettingRows):
-- revealed already when its section was missing, else revealed here once.
-- The key a prepare reveals: the hit's own setting, else the one the hit just
-- landed on (ResolveTarget strips the setting from the target), else the row's
-- first key. A row of several settings (one control) would otherwise reveal
-- its first setting instead of the hit.
local function PrepareKey(mod, row, target)
    local key = SuiteKey(mod, target)
    if key then return key end
    local landed = mod.hostState.landed
    for _, candidate in ipairs(landed and row.keys or {}) do
        if candidate == landed.key then return candidate end
    end
    return row.keys[1]
end

local function Prepare(mod, row, target)
    local nav, key, state = mod.search.Nav(), PrepareKey(mod, row, target), mod.hostState
    if Landed(mod, "key", key, nav) then return true end
    nav.Reveal(key, { quiet = true })
    state.landed = state.landed or {}
    state.landed.key, state.landed.view = key, View(nav)
    return true
end

function EditorSearchHost.New(mod)
    mod.hostState = {}
    local host = P.EditorRegistry.Bind(Impl, mod)
    mod.searchHost = host
    mod.rows.Prepare = function(row, target) return Prepare(mod, row, target) end
    local name = mod.spec.searchResolver or ("MSUF_Suite." .. mod.id .. "EditorSearch")
    P.Suite.HostBridge.RegisterSearchTargetResolver(P.M, name, host.ResolveTarget)
    return host
end

-- Hand the ready editor collector to the cold host search provider.
P.AppendEditorSearchRows = EditorSearchHost.AppendRows
