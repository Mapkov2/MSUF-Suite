-- The nameplate crowd-control switches carry one whole translated label per
-- aura group (Catalog/Nameplates.lua). A label joined from two translated
-- fragments keeps the English word order in every language.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local LABELS = {
    enemyNpcControl = "Enemy NPC Crowd control",
    enemyPlayerControl = "Enemy player Loss of control",
    friendlyPlayerControl = "Friendly player Loss of control",
}
local LOCALES = { "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }

local Suite = H.Setup({ root = root, forever = true })
for key, english in pairs(LABELS) do
    local rule = assert(Suite.Suite.catalog.nameplates.rules[key], key .. " is missing")
    assert(rule.label == english, key .. " reads " .. tostring(rule.label) .. " in English")
end
-- User names belong to one plate type and row. Keep the actual registry, picker and layer paths.
local function Noop() end
local function Translate(text)
    if text == "Health" then return "Gesundheit" end
    return text
end
local function Widget(_, text)
    local widget = { text = Translate(text), CreateTexture = function() return { SetAllPoints = Noop, SetColorTexture = Noop } end,
        GetHeight = function() return 32 end, GetWidth = function() return 16 end,
        GetFont = function(self) return nil, self.size or 14, "" end,
        GetStringHeight = function(self)
            self.measures = (self.measures or 0) + 1
            local _, size = self:GetFont()
            return size * math.ceil(#self.text * size / (2 * self.width))
        end,
        SetHeight = function(self, height) self.height = height end,
        SetWidth = function(self, width) self.width = width end,
        SetPoint = Noop, SetScript = Noop, SetShown = Noop, SetScale = Noop,
        ClearAllPoints = Noop, SetWordWrap = Noop, SetNonSpaceWrap = Noop, SetMaxLines = Noop }
    return widget
end

local function NamePicker(ns)
    local db, rules = ns.Suite.Config("nameplates"), ns.Suite.catalog.nameplates.rules
    local p = { Suite = ns, S = ns.Suite, catalog = ns.Suite.catalog, Tr = Translate, W = {}, SearchPreparers = {},
        T = { Button = Widget, colors = { accent = { 1, 1, 1 } }, controlHeights = { input = 24 } },
        M = { TrackRefresh = function(ctx, fn) ctx[#ctx + 1] = fn end },
        ElementList = { Switch = Widget, PaintSwitch = Noop }, HM = { GetControlLabel = function(tile) return tile end },
        SetTranslatedText = function(tile, value) tile.text = value end, Combat = function() return false end }
    function p.Get(_, key) if db[key] ~= nil then return db[key] end return rules[key].default end
    local function Load(name)
        assert(loadfile(root .. "/MSUF_Suite_Options/" .. name .. ".lua"))("MSUF_Suite_Options", p)
    end
    for _, file in ipairs({ "EditorRegistry", "EditorHomes", "EditorHomesList" }) do Load("Menu/" .. file) end
    for _, file in ipairs({ "EditorLayers", "RegistryData", "RegistryData2", "RegistryData3", "HomesData",
        "Registry", "Elements", "EditorGeometry", "LayerRows" }) do Load("Pages/Nameplates/Nameplates" .. file) end
    Load("Menu/PreviewLayerMenu")
    local mod, none = p.EditorRegistry.Module("nameplates"), {}
    mod.rows = { Rule = function(key) return rules[key] end, Presence = function() return none, false end }
    local home = p.EditorHomes.Of(mod).HomeOf("CustomOne")
    assert(home.picker and home.key == "auras" and home.label == "Debuffs")
    local function Build(scope, width)
        local refresh, row, tiles = {}, { widgets = {}, frame = Widget() }, {}
        p.EditorHomesList.PickerRow(mod, { ctx = refresh, scope = scope, controlWidth = width or 410 }, row, { home = home })
        for _, tile in ipairs(row.widgets) do tiles[tile.part.key] = tile end
        return tiles, function() for _, fn in ipairs(refresh) do fn() end end, row
    end
    return p, mod, db, Build, Load
end

local function CheckSearch(ns)
    local p, mod, db, _, Load = NamePicker(ns)
    local selected, locked
    p.EditorShell = { Module = p.EditorRegistry.Module }
    p.ElementList.Fold, p.HM.ScopedSearch = string.lower, Noop
    p.EditorSearchHost = { HasRow = Noop, HostAvailable = Noop }
    p.NameplateBarTextures, p.Requires = { LegacyRule = Noop }, {}
    p.SearchLanguageStamp = function() return "deDE" end
    p.Tr = function(text) return text == "Custom aura row 1" and "Eigene Reihe 1" or Translate(text) end
    p.Combat = function() return locked end
    mod.nav = { SelectPart = function(part, opts) selected = opts.kind .. "." .. part end }
    Load("Menu/EditorSearch")
    Load("Pages/Nameplates/NameplatesSearch")
    local search = p.NameplatesSearch
    -- An embedded search keeps its text and scope while a result is open.
    -- Exercise the real pooled part rows, LayoutResults, view cache and activation.
    local function CheckOpenList()
        local list, api = p.ElementList, search.List()
        local function Region()
            local w = Widget()
            w.Show, w.Hide, w.SetJustifyH, w.SetTextColor = Noop, Noop, Noop, Noop
            w.SetAllPoints, w.ClearFocus, w.GetStringHeight = Noop, Noop, function() return 14 end
            return w
        end
        p.T.Font, p.T.colors.text, p.T.colors.muted = Region, { 1, 1, 1 }, { 1, 1, 1 }
        p.PreviewInteraction, p.EditorChips = { Outline = Noop }, { FlashWidget = Noop }
        p.HM.SkipHistoryCheckpoint = Noop
        list.BOTTOM, list.ROW, list.Scroll = 0, 24, Noop
        list.Place = function(row, _, y) row:Show() return y + 24 end
        list.Accent = function() return p.T.colors.text end
        local file = assert(loadfile(root .. "/MSUF_Suite_Options/Menu/ElementListSearch.lua"))
        setfenv(file, setmetatable({ CreateFrame = Region }, { __index = _G }))("MSUF_Suite_Options", p)
        local panel = { model = { SEARCH = api, GROUPS = {} }, texts = {}, rows = {}, headers = {}, positions = {},
            rowByKey = {}, query = "nordlicht", clip = Region(), content = Region(),
            find = { raw = "Nordlicht", box = Region(), footer = Region(), open = {}, order = {}, words = { "nordlicht" },
                real = {}, realSet = {}, used = {}, pool = { part = {}, setting = {}, line = {}, more = {} },
                color = "|cff00ff00" } }
        local calls, units, config = 0, api.Units, p.S.Config
        api.Units = function(...) calls = calls + 1 return units(...) end
        mod.scope = "enemy"
        local function Layout(expected)
            list.LayoutResults(panel, 320)
            local row = panel.find.first
            if not expected then
                assert(not row and #panel.find.order == 0, "embedded list retained a removed name")
                return
            end
            assert(row, "embedded list missed renamed CustomOne at unchanged query and scope")
            local hit = row.target.hit
            assert(hit.kind == expected and hit.partKey == "CustomOne" and row.target.label == "Nordlicht",
                "embedded list points at wrong scope or label")
            assert(row.heading.text:find("Nordlicht", 1, true) and #panel.find.order == 1, "wrong visible result")
            selected = nil
            list.PickPart(panel, row)
            assert(selected == expected .. ".CustomOne" and panel.query == "nordlicht", "wrong embedded navigation")
        end
        db.auraEnemyCustom1Name = ""
        Layout()
        local index = mod.searchState.index
        Layout()
        assert(calls == 1, "unchanged empty layout searched twice")
        db.auraEnemyCustom1Name = "Nordlicht"
        Layout("enemy")
        Layout("enemy")
        assert(calls == 2, "unchanged open result searched twice")
        db.auraEnemyCustom1Name = "Suedwind"
        search.Query("Suedwind", "enemy") -- A separate query must not certify the old embedded view.
        Layout()
        db.auraEnemyCustom1Name = "Nordlicht"
        Layout("enemy")
        db.auraEnemyCustom1Name = ""
        Layout()
        local profile = { auraNeutralCustom1Name = "Nordlicht" }
        p.S.Config = function(id) if id == "nameplates" then return profile end return config(id) end
        Layout("neutral")
        local count = calls
        locked, selected = true, nil
        local prior = panel.find.first
        profile.auraNeutralCustom1Name, profile.auraFriendlyCustom1Name = nil, "Nordlicht"
        list.LayoutResults(panel, 320)
        list.PickPart(panel, prior)
        assert(not selected and calls == count, "locked list searched or opened")
        locked = false
        Layout("friendly")
        p.S.Config = config
        Layout()
        assert(mod.searchState.index == index, "embedded search rebuilt the language index")
        api.Units = units
    end
    CheckOpenList()
    local function Find(query, current, expected, label)
        local result = search.Query(query, current)
        local found
        for _, list in ipairs({ result.parts, result.settings, result.otherKinds }) do
            for _, hit in ipairs(list) do
                if hit.partKey == "CustomOne" and hit.type == "part" then
                    assert(not found and hit.kind == expected, query .. " returned " .. hit.kind .. " from " .. current)
                    assert((list == result.parts) == (expected == current), query .. " wrong tab")
                    assert(hit.label == label and hit.path[2] == label, query .. " title/path: " .. hit.label)
                    assert(hit.path[1] == mod.spec.scopeLabels[expected], query .. " wrong path")
                    found = hit
                elseif hit.partKey == "CustomOne" and query == "Nordlicht" then
                    assert(hit.kind == expected, "name leaked into another scope's settings")
                end
            end
        end
        assert((found ~= nil) == (expected ~= nil), query .. " unexpected match count")
        if found then
            selected = nil
            assert(search.Open(found) and selected == expected .. ".CustomOne", query .. " navigation")
        end
        return found
    end
    db.auraEnemyCustom1Name, db.auraNeutralCustom1Name = "Health", "Suedstern"
    db.auraFriendlyCustom1Name, db.auraFriendlyNpcCustom1Name = "Lirwen", "Zorvax"
    Find("Health", "enemy", "enemy", "Health")
    Find("Gesundheit", "enemy")
    Find("Suedstern", "enemy", "neutral", "Suedstern")
    Find("Lirwen", "friendlyNpc", "friendly", "Lirwen")
    Find("Zorvax", "friendly", "friendlyNpc", "Zorvax")
    local index = mod.searchState.index
    Find("Nordlicht", "neutral")
    db.auraEnemyCustom1Name = "Nordlicht"
    local hit = Find("Nordlicht", "neutral", "enemy", "Nordlicht")
    locked, selected = true, nil
    assert(not search.Open(hit) and not selected)
    locked = false
    db.auraEnemyCustom1Name = ""
    Find("Nordlicht", "neutral")
    Find("Eigene Reihe 1", "enemy", "enemy", "Eigene Reihe 1")
    local config = p.S.Config
    p.S.Config = function(id)
        if id == "nameplates" then return { auraEnemyCustom1Name = "Westwind" } end
        return config(id)
    end
    Find("Westwind", "neutral", "enemy", "Westwind")
    p.S.Config = config
    Find("Westwind", "neutral")
    assert(mod.searchState.index == index, "renaming rebuilt the language index")
    db.auraNeutralCustom1Name, db.auraFriendlyCustom1Name, db.auraFriendlyNpcCustom1Name = "", "", ""
end

local function CheckHeight(ns)
    local p, _, db, Build = NamePicker(ns)
    local key = "auraEnemyCustom1Name"
    local get = p.HM.GetControlLabel
    p.HM.GetControlLabel = Noop
    db[key] = "Health"
    local plain, sync = Build("enemy", 410)
    assert(plain.CustomOne.text == "Health", "plain button without a separate label")
    db[key] = ""
    sync()
    assert(plain.CustomOne.text == "Custom aura row 1", "plain button reset")
    p.HM.GetControlLabel = get
    db[key] = ""
    -- With a switch, 410 leaves 107 for text. Both titles wrap (119 and 168).
    local long = "ABCDEFGHIJKLMNOPQRSTUVWX"
    local narrow, repaint, narrowRow = Build("enemy", 410)
    assert(narrow.CustomOne.width == 107 and narrow.CustomOne.height == 36, "narrow baseline")
    narrowRow.height, db[key] = 200, long
    repaint()
    assert(narrow.CustomOne.text == long and narrow.CustomOne.height == 36 and narrowRow.height == 200,
        "equal line count changed the row")
    db[key] = ""
    -- At 450 each of three tiles has 146, minus 12 padding and 13 switch space.
    local tiles, refresh, row = Build("enemy", 450)
    assert(tiles.CustomOne.width == 121 and tiles.CustomOne.height == 32 and #row.widgets == 8,
        "growth case must start with one line in three tile rows")
    local function Measurements()
        local count = 0
        for _, tile in pairs(tiles) do count = count + tile.measures end
        return count
    end
    local initial, height = Measurements(), tiles.CustomOne.height
    row.height = 200
    db[key] = long
    refresh()
    assert(Measurements() == initial + 1, "one rename measured " .. (Measurements() - initial) .. " labels")
    assert(tiles.CustomOne.height == 36 and row.height == 212 and row.frame.height == 212, "long title did not expand")
    local tall = row.height
    refresh()
    assert(Measurements() == initial + 1 and row.height == tall, "stable picker measured again")
    db[key] = "X"
    refresh()
    assert(Measurements() == initial + 2 and tiles.CustomOne.height == height and row.height == 200
        and row.frame.height == 200, "short title left stale height")
    for _, tile in pairs(tiles) do tile.size = 28 end
    refresh()
    assert(tiles.CustomOne.height == 64 and row.height == 296 and Measurements() == initial + 2 + #row.widgets,
        "font change left stale heights")
    for _, tile in pairs(tiles) do tile.size = 14 end
    refresh()
    assert(tiles.CustomOne.height == height and row.height == 200 and Measurements() == initial + 2 + 2 * #row.widgets,
        "restored font left stale heights")
    db[key] = long
    local wide = Build("enemy", 750)
    assert(wide.CustomOne.width == 221 and wide.CustomOne.text == long and wide.CustomOne.height == height,
        "old width leaked into rebuilt picker")
    db[key] = ""
end

local function CheckMenuNames(ns)
    local p, mod, db, _, Load = NamePicker(ns)
    p.EditorShell = { Module = p.EditorRegistry.Module, Ensure = Noop }
    p.ElementList.Fold, p.HM.ScopedSearch, p.HM.SkipHistoryCheckpoint = string.lower, Noop, Noop
    p.NameplateBarTextures, p.NameplateFonts, p.Requires = { LegacyRule = Noop }, { HostTypography = Noop }, {}
    p.SearchLanguageStamp = function() return "deDE" end
    p.QualityOfLifeSearchFeatures, p.SearchChoiceLabels = {}, Noop
    local bridge = ns.HostBridge
    ns.HostBridge = { RegisterSearchTargetResolver = Noop }
    Load("Menu/EditorSearchHost")
    Load("Menu/EditorSearch")
    Load("Pages/Nameplates/NameplatesSearch")
    Load("Menu/EditorTopBar")
    p.EditorSearchHost.New(mod)
    local part, spec = mod.registry.Part("CustomOne"), p.EditorRegistry.Catalog(mod)
    p.T.spacing = { xs = 4, sm = 8, md = 12, optical = 2 }
    p.T.controlHeights = { button = 24, buttonMini = 20, inputCompact = 20 }
    Load("Menu/EditorSettingRows")
    Load("Menu/EditorChips")
    Load("Menu/EditorOverlay")
    local settings, overlay = p.EditorSettingRows.New(mod), p.EditorOverlay.New(mod)
    local step
    p.SetMany = function(_, _, label) step = label return true end
    p.BasicsPanel = { Scroll = Noop, Opened = Noop }
    mod.allSettings = { LockPart = Noop }
    local ui = { inspector = { GetRight = Noop, IsShown = Noop } }
    local frame = Widget()
    frame.GetParent, frame.GetLeft, frame.Show = function() return frame end, Noop, Noop
    frame.title, frame.contents = {}, { ["spellList:CustomOne"] = { frame = { Show = Noop } } }
    overlay.ui, overlay.frame, overlay.Layout = ui, frame, Noop
    local writes, set = 0, p.SetTranslatedText
    function p.SetTranslatedText(region, value)
        if region == frame.title then writes = writes + 1 end
        set(region, value)
    end
    frame.IsVisible = function() return true end
    local content = frame.contents["spellList:CustomOne"]
    content.overlay, content.part, content.shown, content.specialRefreshers = "spellList", part, {}, {}
    local scopes = { enemy = "Enemy", neutral = "Neutral", friendly = "Friendly", friendlyNpc = "FriendlyNpc" }
    local function CheckScoped(scope, name)
        local inspector = { kind = scope, ui = ui, part = part, tabsTop = 0, contentTop = 0 }
        p.EditorChips.UpdateOffCover(mod, inspector, { key = part.key, label = part.label }, part, 0, 0, 0, 0, 0)
        assert(inspector.offLabel == name, scope .. " off hint: " .. inspector.offLabel)
        assert(overlay.Open(ui, "spellList", part, scope))
        assert(frame.title.text:find(" › " .. name .. " › ", 1, true), frame.title.text)
        step = nil
        assert(settings.SetPresence(part, scope, true) and step:find(", " .. name .. ": ", 1, true), step)
        local key, previous = "aura" .. scopes[scope] .. "Custom1Name", writes
        overlay.Refresh()
        assert(writes == previous, "unchanged title was repainted")
        local old = db[key]
        db[key] = "Renamed"
        overlay.Refresh()
        assert(frame.title.text:find(" › Renamed › ", 1, true), "stale open title: " .. frame.title.text)
        db[key] = old
        overlay.Refresh()
        assert(frame.title.text:find(" › " .. name .. " › ", 1, true), "stale restored title: " .. frame.title.text)
    end
    for scope, prefix in pairs(scopes) do
        db["aura" .. prefix .. "Custom1Name"] = scope == "enemy" and "Health" or prefix .. "Own"
    end
    for scope, prefix in pairs(scopes) do
        mod.scope = scope
        local rows, sections, title = {}, {}
        assert(mod.searchHost.AppendRows(rows, { key = mod.page }, spec))
        for _, row in ipairs(rows) do
            if row.suiteRuleKey then sections[row.suiteRuleKey] = row.section end
            if row.kind == "section" and row.sectionId == mod.prefix .. part.key then title = row.label end
        end
        assert(title == part.label, "global search used a scoped name from " .. scope)
        for _, key in pairs(scopes) do
            local path = assert(sections["aura" .. key .. "Custom1Size"])
            assert(path:find(part.label, 1, true), scope .. " changed " .. key .. " to " .. path)
        end
        local question = p.EditorTopBar.ResetQuestion(mod, part, scope, {}, nil, Noop)
        assert(question:find(db["aura" .. prefix .. "Custom1Name"], 1, true), question)
        CheckScoped(scope, db["aura" .. prefix .. "Custom1Name"])
    end
    for _, prefix in pairs(scopes) do db["aura" .. prefix .. "Custom1Name"] = "" end
    CheckScoped("neutral", part.label)
    ns.HostBridge = bridge
end

local function CheckNames(ns)
    CheckSearch(ns)
    CheckMenuNames(ns)
    CheckHeight(ns)
    local p, mod, db, Build = NamePicker(ns)
    local model, names, count = ns.NameplateAuraDisplay, {}, 0
    local function Verify(scope, container, tile, name)
        local prefix = model.Prefix(scope, container)
        local key, layer = prefix .. "Name", prefix .. "Layer"
        local part = mod.registry.PartOf(key)
        local title = name or part.label
        mod.scope = scope.key
        assert(part.key == container.element and tile.part == part and mod.registry.PartOf(layer) == part)
        assert(tile.text == title, key .. " picker expected " .. title .. ", got " .. tostring(tile.text))
        assert(p.NameplatesElements.Label(p.NameplatesElements.BY_KEY[part.key]) == title, key .. " element")
        local handle = { _key = scope.side .. "." .. container.element, _npScope = scope.key, IsVisible = function() return true end }
        local opts = p.NameplatesEditorGeometry.LayerOptions({ body = { _selectedHandle = handle } })
        local label, raw = opts.label(handle)
        assert(label == title and not not raw == (name ~= nil), key .. " preview action")
        local seen = 0
        p.NameplatesLayerRows.Each(function(kind, label, info)
            if info.key == layer then
                assert(kind == scope.key and label == (name or container.label) and info.value == db[layer], key .. " layer")
                local descriptor = p.PreviewLayerMenu.Descriptor({ module = "nameplates", label = label, info = info })
                assert(descriptor.id == "suite.nameplates." .. layer and descriptor.label == label
                    and not not descriptor.rawLabel == (name ~= nil), key .. " provider")
                opts.layer = function() return info end
                opts.candidates = function() return {} end
                local focus = p.PreviewLayerMenu.Focus(function() return opts end).resolve()
                assert(focus.id == descriptor.id and focus.label == title, key .. " preview descriptor")
                seen = seen + 1
            end
        end)
        assert(seen == 1, key .. " lost its layer")
    end
    for _, scope in ipairs(model.Scopes) do
        local tiles, refresh = Build(scope.key)
        for _, container in ipairs(model.Containers) do
            if container.kind == "custom" then
                count = count + 1
                local prefix = model.Prefix(scope, container)
                local name = count == 1 and "Health" or scope.key .. "-" .. container.key
                local tile = tiles[container.element]
                db[prefix .. "Layer"] = count + 10
                Verify(scope, container, tile)
                db[prefix .. "Name"] = name
                refresh()
                Verify(scope, container, tile, name)
                db[prefix .. "Name"] = ""
                refresh()
                Verify(scope, container, tile)
                db[prefix .. "Name"] = name
                names[prefix] = name
            end
        end
    end
    assert(count == 12)
    for _, scope in ipairs(model.Scopes) do
        local tiles = Build(scope.key)
        for _, c in ipairs(model.Containers) do
            if c.kind == "custom" then Verify(scope, c, tiles[c.element], names[model.Prefix(scope, c)]) end
        end
    end
end

CheckNames(Suite)
CheckNames(H.Setup({ root = root, forever = false }))
for _, locale in ipairs(LOCALES) do
    local L = {}
    Suite = H.Setup({ root = root, forever = true, msuf = { LOCALE = locale, L = L } })
    for key, english in pairs(LABELS) do
        local translated = rawget(L, english)
        assert(type(translated) == "string" and translated ~= english,
            locale .. " has no whole translation of '" .. english .. "'")
        local label = Suite.Suite.catalog.nameplates.rules[key].label
        assert(label == translated, locale .. " " .. key .. " reads '" .. tostring(label) .. "', its translation is '"
            .. translated .. "'")
    end
    assert(#H.reported == 0, "a call raised: " .. tostring(H.reported[1]))
end
print("nameplate aura labels contract: ok")
