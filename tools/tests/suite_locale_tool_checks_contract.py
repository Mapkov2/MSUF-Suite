"""Checks of tools/suite_locale_tool.py verify that reading the files alone
cannot show: strict UTF-8, a key listed twice (the runtime keeps the first
translation), lone % signs in format strings, pipes the client reads as an
escape (|h ends a link, |r resets color; || shows a pipe) and a dropped
trailing space that joins the next text.

Usage: python tools/tests/suite_locale_tool_checks_contract.py [repo root]
"""

import importlib.util
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

ROOT = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("suite_locale_tool", ROOT / "tools" / "suite_locale_tool.py")
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)
failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


def problems(locale, english, text):
    return " | ".join(tool.check_entry(locale, english, text))


# Long literals must yield the same key as Lua on CRLF worktrees and LF checkouts.
for ending in ("\n", "\r\n", "\r", "\n\r"):
    tokens = tool.lex("[[First" + ending + "Second]]")
    check([token.value for token in tokens if token.kind == "str"] == ["First\nSecond"],
          "long-string newlines differ from Lua 5.1: " + repr(ending))

# The current release needs translations even before any pack has them.
# An older translated entry is still rendered through Menu2 while bundled.
with tempfile.TemporaryDirectory() as folder:
    root = Path(folder)
    data = root / "MSUF_Suite_Options/Menu/ChangelogData.lua"
    data.parent.mkdir(parents=True)
    pack = root / "MSUF_Suite/Locales/deDE.lua"
    pack.parent.mkdir(parents=True)
    pack.write_text('T("Earlier update", "Früheres Update")\nT("Retired", "Entfernt")\n', encoding="utf-8")
    data.write_text('entries[#entries + 1] = {}\n"Current update",\n'
                    'entries[#entries + 1] = {}\n{ text = "Earlier update", link = {} },\n'
                    '"Untranslated archive",\n', encoding="utf-8")
    entries = [(text, line) for text, _, line, _ in tool.editor_text(root)]
    check(entries == [("Current update", 2), ("Earlier update", 4)],
          f"lost a translated release or accepted a retired string: {entries}")

# A trailing space joins the following text; full-width CJK punctuation needs none.
check(problems("deDE", "Loot: ", "Beute: ") == "", "a correct translation with its trailing space was flagged")
check("ends with a space" in problems("deDE", "Loot: ", "Beute:"), "a dropped trailing space was not flagged")
check("ends with a space" not in problems("zhCN", "Loot: ", "拾取："), "a full-width colon needs no space")
# A lone % breaks string.format only in a format string.
check("lone %" in problems("deDE", "%d%% done", "%d%, fertig"), "a lone % in a format string was not flagged")
check("lone %" not in problems("ruRU", "Opacity (percent)", "Непрозрачность (%)"), "a plain label may show a %")
check(tool.specifiers("Hide % sign") == [], "plain percent prose was treated as a format")
check(tool.specifiers("At 100% health") == [], "plain health percent was treated as a format")
check(tool.specifiers("% s") == ["% s"], "a space flag on a real format was lost")
check(tool.specifiers("%.1f%% of pull") == ["%.1f", "%%"], "a doubled percent was mistaken for prose")
check(tool.specifiers("%s: %d%%") == ["%s", "%d", "%%"], "real formats were lost")
# Pipes the client reads as an escape.
check("pipes differ" in problems("deDE", "Usage: /mark tank||healer", "Verwendung: /mark tank|healer"),
      "a translation that unescaped a pipe was not flagged")
check("pipes differ" not in problems("deDE", "Usage: /mark tank||healer", "Verwendung: /mark tank||healer"),
      "an escaped pipe was flagged")
check(tool.english_problems("Usage: /mark tank|healer"), "|h without a link was not flagged in English")
check(tool.english_problems("/keys [self|raid]"), "|r without a color was not flagged in English")
check(not tool.english_problems("|cff00ff00Ready|r and a|b, Primary | secondary, Vertical bar |"),
      "complete escapes or displayed pipes were flagged")
check(not tool.english_problems("%d%% done"), "a format string with %% was flagged")

# Regenerating translations must retain the data read by Suite search.
with tempfile.TemporaryDirectory() as directory:
    old_locale_dir = tool.LOCALE_DIR
    tool.LOCALE_DIR = Path(directory)
    try:
        locale = "koKR"
        path = tool.locale_path(locale)
        metadata = {
            "msufsuite.search.particles": "최근 방금",
            "msufsuite.search.actionTracker": '기록 "최근";주문 시전',
        }
        raw = "".join(f"L[{tool.lua_quote(key)}] = {tool.lua_quote(value)}\n" for key, value in metadata.items())
        path.write_text(raw + 'T("Spell history", "주문 기록")\n', encoding="utf-8")
        translations = tool.read_locale(locale)
        translations["Party deaths"] = "파티원 사망"
        tool.write_locale(locale, translations)
        check(tool.pack_entries(tool.read_source(path)) == metadata, "regenerating a pack lost search metadata")
        check(tool.read_locale(locale) == translations, "search metadata contaminated translation entries")
        rewritten = path.read_bytes()
        tool.write_locale(locale, tool.read_locale(locale))
        check(path.read_bytes() == rewritten, "rewriting search metadata is not stable")
    finally:
        tool.LOCALE_DIR = old_locale_dir


# A catalog's summary ranks settings; help summaries on pages are visible prose.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    catalog = tree / "MSUF_Suite/Core/Catalog/Test.lua"
    catalog.parent.mkdir(parents=True)
    catalog.write_text('local _, NS = ...\nNS.Text(data.summary)\nlocal spec = { summary = "width height privateKey" }\n', encoding="utf-8")
    page = tree / "MSUF_Suite_Options/Pages/Test.lua"
    page.parent.mkdir(parents=True)
    page.write_text('local _, P = ...\nP.Tr(help.summary)\nlocal help = { summary = "Visible help summary" }\n', encoding="utf-8")
    catalog.write_text(catalog.read_text(encoding="utf-8") +
        'B.Color("accent", "Visible color label", "ffffff")\n' +
        'B.Texture("fill", "Visible texture label", "")\n' +
        'NS.Text("Complete " .. "literal sentence.")\n' +
        'NS.Text("Dynamic fragment " .. userName)\n', encoding="utf-8")
    renderer = tree / "MSUF_Suite/Core/Renderer.lua"
    renderer.write_text('local function Color(layer, role) return role end\nColor("OVERLAY", "ARTWORK")\n' +
        'local function Font(key, label) NS.Text(key) end\n', encoding="utf-8")
    catalog.write_text(catalog.read_text(encoding="utf-8") +
        'local Font = B.Font\nFont("private" .. suffix, "Visible font label")\n', encoding="utf-8")
    caption = tree / "MSUF_Suite/Core/Catalog/Caption.lua"
    caption.write_text('local function Font(text) NS.Text(text) end\nFont("Visible real font caption")\n', encoding="utf-8")
    nameplates = tree / "MSUF_Suite_Nameplates/Feedback.lua"
    nameplates.parent.mkdir(parents=True)
    nameplates.write_text('local _, P = ...\nP.NS.Text("Interrupted by %s")\nNS.Text("Set a hostile focus")\n', encoding="utf-8")
    projection = tree / "MSUF_Suite/Core/Projection.lua"
    projection.write_text('local Display = {}\nfunction Display.Text(config) return config[selector] end\n'
                          'local translated = NS.Text("Visible translator caption")\nNS.Text(translated)\n', encoding="utf-8")
    addon_names = tree / "MSUF_Suite/Core/AddonSkinCatalog.lua"
    addon_names.write_text('local _, Suite = ...\nSuite.AddonSkinDefinitions = { '
                           '{ label = "Journey Guides", help = "Visible addon skin help" } }\n', encoding="utf-8")
    catalog.write_text(catalog.read_text(encoding="utf-8") +
                       'NS.Text(entry.label)\nNS.Text(entry.help)\n'
                       'local control = { label = "Visible addon skin control" }\nNS.Text(control.label)\n', encoding="utf-8")
    preview = tree / "MSUF_Suite_Options/Pages/Nameplates/NameplatesPreview.lua"
    preview.parent.mkdir(parents=True, exist_ok=True)
    preview.write_text('local function Get(config, key) NS.Text(key) end\n'
                       'Get(config, scope .. "OffsetX")\nGet(config, scope .. " visible label")\n', encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    # A wildcard read of a control row must distinguish storage keys from a visible caption.
    controls = tree / "MSUF_Suite_Options/Menu/Controls.lua"
    controls.parent.mkdir(parents=True, exist_ok=True)
    controls.write_text('local row = { sourceSettingKey = "msufsuite." .. id .. "." .. rule.key, '
                        'settingKey = "msufsuite." .. id .. "." .. key, '
                        'label = "msufsuite." .. label .. " is active" }', encoding="utf-8")
    page = tool.LuaFile(tree, controls)
    extractor.apply_table(tool.LIST(tool.STR), page, next(i for i, t in enumerate(page.tokens) if t.op("{")),
                          page.main, "field:rows")
    hits = [row for row in extractor.dynamic if row[0] == page.rel]
    check(len(hits) == 1 and "is active" in hits[0][3], "confused a picker setting key with a visible caption")
    for module, suffix in (("ActionBars", "Visibility"), ("DamageMeter", "Outline")):
        path = tree / ("MSUF_Suite_Options/Pages/%s/%s.lua" % (module, module))
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text('local key = role .. "' + suffix + '"', encoding="utf-8")
        page = tool.LuaFile(tree, path)
        check(tool.schema_identifier(page, "field:ChoiceKeys", [suffix]), "lost choice key for " + module)
        check(not tool.schema_identifier(page, "field:label", [suffix])
              and not tool.schema_identifier(page, "field:ChoiceKeys", ["Visible " + suffix]),
              "a choice key hid a label in " + module)
    for rel, sink, key in (("Core/CDMInspection.lua", "field:target", "msufsuite.cooldownManager."),
                           ("Core/Catalog/HUD.lua", "B.String#0", "Message"),
                           ("Core/ShapeArt.lua", "Art.RoundedMaterial#0", "rounded_clean_mask_s")):
        path = tree / "MSUF_Suite" / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("", encoding="utf-8")
        page = tool.LuaFile(tree, path)
        check(tool.schema_identifier(page, sink, [key]), "lost metadata classification in " + rel)
        check(not tool.schema_identifier(page, "field:label", [key])
              and not tool.schema_identifier(page, sink, ["Visible text "]),
              "metadata hid a visible caption in " + rel)
    # Appearance stores an internal path next to each translated row label.
    for file, slot, caption, prefix in (
        ("Appearance", "Row#2", "Row#1", "icons.microMenu."),
        ("AppearanceAddons", "Kit.Row#2", "Kit.Row#1", "addonSkins."),
        ("AppearanceKit", "Row#2", "Row#1", "controlAlert."),
        ("AppearanceKit", "TrackSetting#1", "TrackSetting#0", "color."),
        ("AppearanceTooltipRows", "Kit.Row#2", "Kit.Row#1", "theme.tooltipLayout."),
    ):
        path = tree / "MSUF_Suite_Options/Pages/Appearance" / (file + ".lua")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("", encoding="utf-8")
        page = tool.LuaFile(tree, path)
        check(tool.schema_identifier(page, slot, [prefix]), "lost appearance setting ID in " + file)
        check(not tool.schema_identifier(page, caption, [prefix])
              and not tool.schema_identifier(page, slot, ["Visible label "])
              and not tool.schema_identifier(page, "field:label", [prefix]), "hidden caption in " + file)
    lookups = [row for row in extractor.dynamic if row[2] == "Get#1"]
    check(len(lookups) == 1 and "visible label" in lookups[0][3], "confused a preview lookup with a caption")
    found = extractor.found
    check("Visible color label" in found and "Visible texture label" in found, "catalog color or texture labels disappeared")
    check("Visible font label" in found, "catalog font label disappeared")
    check("Visible real font caption" in found, "a real local Font caption was hidden by a builder exception")
    check(not any(row[2].endswith("Font#0") for row in extractor.dynamic), "catalog font key became translated text")
    check("Complete literal sentence." in found, "static literal concatenation lost the whole translation key")
    check(any(row[-1] == "literal" for row in extractor.dynamic), "dynamic fragment stopped being rejected")
    check("ARTWORK" not in found and "OVERLAY" not in found, "rendering color helpers were treated as catalog labels")
    check("width height privateKey" not in found, "catalog ranking keys were treated as translated prose")
    check("Visible help summary" in found, "authored help summary stopped being translated")
    check("Journey Guides" not in found, "an addon product name became translated prose")
    check("Visible addon skin help" in found and "Visible addon skin control" in found,
          "addon name classification hid real help or controls")
    check("Set a hostile focus" in found, "nameplate runtime feedback was excluded from locale extraction")
    check(not any(definition.name == "Display.Text" for definition in extractor.param_sinks),
          "a translator was resolved to an unrelated Text projection")

# CopyValue preserves a projection's shape. Following its recursive memo
# implementation creates unrelated list nesting instead of following callers.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    database = tree / "MSUF_Suite/Core/Database.lua"
    database.parent.mkdir(parents=True)
    database.write_text('''local _, Suite = ...
local function CopyTable(value, seen)
    if seen[value] then return seen[value] end
    local result = {}
    seen[value] = result
    for key, item in pairs(value) do
        if type(item) == "table" then item = CopyTable(item, seen) end
        result[key] = item
    end
    return result
end
local function Copy(value, seen)
    if type(value) ~= "table" then return value end
    return CopyTable(value, seen or {})
end
Suite.CopyValue = Copy
local rows = { { "privateRowId", "Copied positional caption" } }
local copied = Suite.CopyValue(rows, { "Private memo entry" })
Suite.Text(copied[1][2])
local direct = CopyTable({ { "privateRowId", "Direct copied caption" } }, {})
Suite.Text(direct[1][2])
''', encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    check("Copied positional caption" in extractor.found, "a copied nested caption lost its translation path")
    check("Direct copied caption" in extractor.found, "a recursive copy lost its direct nested caption")
    check("Private memo entry" not in extractor.found, "the copier's memo was interpreted as displayed data")
    check(len(extractor.seen) < 100, "recursive copying expanded translation shapes without a bound")

# Keyed getters preserve the selected field for this invocation. Unrelated
# calls with a table as their parent must not recursively broaden that path.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    getter = tree / "MSUF_Suite_AdventurePlanner/PlanningTools.lua"
    getter.parent.mkdir(parents=True)
    getter.write_text('''local _, P = ...
local Plan = {}
function Plan.Table(parent, key)
    if type(parent[key]) ~= "table" then parent[key] = {} end
    return parent[key]
end
local root = {
    private = { "Private getter sibling" },
    group = { rows = { "Selected getter caption" } },
}
local group = Plan.Table(root, "group")
local rows = Plan.Table(group, "rows")
P.Suite.Text(rows[1])
Plan.Table(root, "private")
''', encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    check("Selected getter caption" in extractor.found, "a nested getter lost its selected caption")
    check("Private getter sibling" not in extractor.found, "a getter selected an unrelated field")
    check(len(extractor.seen) < 100, "keyed getters expanded translation paths without a bound")

# A diagnostic field lookup must retain the key on each call, especially
# when one lookup supplies the object for another.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    diagnostic = tree / "MSUF_Suite/Core/DevQuestTurnIn.lua"
    diagnostic.parent.mkdir(parents=True)
    diagnostic.write_text('''local _, Suite = ...
local function Field(object, key)
    if not Readable(object) then return end
    local value = object[key]
    if Suite.Public(value) then return value end
end
local function Show(root)
    local child = Field(root, "child")
    Suite.Text(Field(child, "label"))
end
Show({ child = { label = "Selected diagnostic caption", other = "Unrelated diagnostic caption" } })
''', encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    check(set(extractor.found) == {"Selected diagnostic caption"}, "diagnostic lookup did not keep its selected field")
    check(len(extractor.seen) < 30, "nested diagnostic lookups expanded translation paths without a bound")

# Non-string arguments pass through the translator at that invocation only.
# Following its fallback return must not feed one call's shape into other calls.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    bridge = tree / "MSUF_Suite_Options/Menu/Bridge.lua"
    bridge.parent.mkdir(parents=True)
    bridge.write_text('''local _, P = ...
local M = P.M
function P.Tr(text, plainSeparators)
    if type(text) ~= "string" then return text end
    local translated = M.Tr and M.Tr(text) or text
    if plainSeparators == true then return Suite.PlainSeparators(translated) end
    return translated
end
local translated = P.Tr({ "Selected translation caption", "Unselected translation caption" })
P.Tr(translated[1])
P.Tr({ "Unrelated translation caption" })
''', encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    check(set(extractor.found) == {"Selected translation caption"}, "translator return leaked into another invocation")
    with patch.object(tool, "MAX_PROJECTIONS", 2, create=True):
        try:
            tool.Extractor(tree).run()
        except ValueError as exc:
            check("2 projections" in str(exc) and "Menu/Bridge.lua:" in str(exc),
                  "a stopped scan did not report its input and limit")
        else:
            check(False, "projection exhaustion returned an incomplete result as successful")

# Only the nested row can supply the requested field. Large mixed lists
# must not consume one projection per scalar for every requested field.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    bridge = tree / "MSUF_Suite_Options/Menu/Bridge.lua"
    bridge.parent.mkdir(parents=True)
    bridge.write_text('local _, P = ...\nlocal rows = { ' + ('17, false, "metadata", ' * 60)
                      + '{ "Nested row caption" } }\n'
                      + 'P.Tr(rows[selected][1])\n', encoding="utf-8")
    with patch.object(tool, "MAX_PROJECTIONS", 32):
        extractor = tool.Extractor(tree).run()
    check(set(extractor.found) == {"Nested row caption"}, "mixed list lost its only caption")


# Numeric summary ranks share their field name with authored help prose.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    source = tree / "MSUF_Suite_Options/Menu/Controls.lua"
    source.parent.mkdir(parents=True)
    source.write_text('''local _, P = ...
function P.SummaryPriority(id, key)
    local ranks = P.catalog[id].summary
    return ranks[key]
end
local numeric = { summary = P.SummaryPriority("privateModule", "privateKey") }
P.numeric = numeric
local prose = { summary = "Visible summary sentence" }
P.Tr(prose.summary)
''', encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    check("Visible summary sentence" in extractor.found, "numeric summary handling hid authored help")
    check(len(extractor.seen) < 100, "numeric summary rank recursively expanded prose shapes")

# Runtime modules read model captions exported by the core namespace.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    model = tree / "MSUF_Suite/Core/Captions.lua"
    model.parent.mkdir(parents=True)
    model.write_text('local _, NS = ...\nlocal Captions = {}\nNS.Captions = Captions\n'
                     'Captions.RangeLabels = { "Visible shared model caption" }\n', encoding="utf-8")
    module = tree / "MSUF_Suite_Nameplates/Feedback.lua"
    module.parent.mkdir(parents=True)
    module.write_text('local _, P = ...\nlocal NS = P.NS\nNS.Text(NS.Captions.RangeLabels[state])\n', encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    check("Visible shared model caption" in extractor.found, "a runtime reader lost its core model captions")

# Native-setting dropdown values stay internal while their captions translate.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    page = tree / "MSUF_Suite_Options/Pages/Nameplates/NameplatesHostOptions.lua"
    page.parent.mkdir(parents=True)
    page.write_text('''local _, P = ...
local function Choice(state, section, key, label, options)
    local row = { label = P.Tr(label), values = {} }
    for _, option in ipairs(options) do
        row.values[#row.values + 1] = { value = option[1], text = P.Tr(option[2]) }
    end
    row.get = function() return options[1][1] end
    return row
end
P.row = Choice({}, "general", "anchor", "Visible dropdown label", { { "ABBREV", "Visible option caption" } })
P.Tr(P.row.get())
''', encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    check("Visible option caption" in extractor.found, "dropdown option captions lost their translation path")
    check("ABBREV" not in extractor.found, "dropdown identifiers were translated as captions")

# Appearance's native orientation enums are mapped to their display labels.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    page = tree / "MSUF_Suite_Options/Pages/Appearance/Appearance.lua"
    page.parent.mkdir(parents=True)
    page.write_text('''local _, P = ...
local Kit = P.SkinPageKit
local ConfigRow = Kit.ConfigRow
ConfigRow(nil, nil, nil, nil, nil, nil, nil, { "HORIZONTAL", "VERTICAL" })
''', encoding="utf-8")
    kit = page.with_name("AppearanceKit.lua")
    kit.write_text('''local _, P = ...
local Kit = {}
P.SkinPageKit = Kit
local CHOICE_LABELS = { VERTICAL = "Vertical", HORIZONTAL = "Horizontal" }
function Kit.ConfigRow(a, b, c, d, e, f, g, values)
    for _, value in ipairs(values) do P.Tr(CHOICE_LABELS[value] or value) end
end
''', encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    check("HORIZONTAL" not in extractor.found and "VERTICAL" not in extractor.found,
          "native orientation enums were treated as their visible labels")
    check("Horizontal" in extractor.found and "Vertical" in extractor.found,
          "mapped orientation labels disappeared")
    real_kit = (ROOT / "MSUF_Suite_Options/Pages/Appearance/AppearanceKit.lua").read_text(encoding="utf-8-sig")
    for native, label in tool.DISPLAY_ENUM_LABELS[(page.relative_to(tree).as_posix(), "ConfigRow#7")].items():
        check(native + ' = "' + label + '"' in real_kit, "orientation mapping no longer matches AppearanceKit")

# A private table's named fields cannot borrow the translation shape of
# an unrelated global field. This is the real ProfileVariants UseBase shape:
# a forward function result is projected through a private snapshot wrapper.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    source = tree / "MSUF_Suite/Core/FieldOwnership.lua"
    source.parent.mkdir(parents=True)
    source.write_text("""
local _, NS = ...
local Project
local function CheckedValue(value) return value end
local function UseBase(modules)
    local snapshot
    if enabled then
        local projected = Project(modules)
        snapshot = { projectedValues = projected }
    else
        snapshot = NS.UnknownSnapshot()
        if not snapshot then return end
    end
    for _, value in pairs(snapshot.projectedValues) do Consume(value) end
end
Project = function(source)
    local result = {}
    for key, value in pairs(source) do result[key] = CheckedValue(value) end
    return result
end
CheckedValue("Private enum payload")
CheckedValue("Private setting key")
UseBase(storedModules)
for _, label in pairs(NS.visible.projectedValues) do NS.Text(label) end
NS.visible = { projectedValues = { "Visible global list label" } }

local record = { caption = "Visible local record label" }
NS.Text(record.caption)
local function Render(row) NS.Text(row.caption) end
Render({ caption = "Visible parameter record label" })
NS.Text(NS.unknown.caption)
NS.caption = "Visible opaque namespace label"
local returned = { caption = "Visible returned record label" }
local function Get() return returned end
NS.Text(Get().caption)
local exported = { caption = "Visible exported record label" }
NS.exported = exported
local passed = { caption = "Visible passed record label" }
Render(passed)
local aliased = { caption = "Visible alias record label" }
local alias = aliased
NS.Text(alias.caption)
local captured = { caption = "Visible closure record label" }
local function Callback() NS.Text(captured.caption) end
Callback()
NS.Render = function(text) NS.Text(text) end
NS.Render("Visible global callback label")
local function Identity(value) return value end
NS.Text(Identity("Visible identity label"))
NS.SetInternalMode(Identity("Internal identity argument"))
local function Second(a, b) return a, b end
local _, caption = Second("Internal multi-return argument", "Visible multi-return label")
NS.Text(caption)

local mixed = {}
mixed = NS.GetRow()
NS.Text(mixed.opaqueCaption)
NS.opaqueCaption = "Visible opaque reassignment label"
local function RenderChild(row) NS.Text(row.childCaption) end
local nested = { items = { childCaption = "Visible escaped subtable label" } }
RenderChild(nested.items)
local written = {}
written.items = { childCaption = "Visible assigned subtable label" }
RenderChild(written.items)
""", encoding="utf-8")
    extractor = tool.Extractor(tree).run()
    for label in ("Visible global list label", "Visible local record label", "Visible parameter record label",
                  "Visible opaque namespace label", "Visible returned record label", "Visible exported record label",
                  "Visible passed record label", "Visible alias record label", "Visible closure record label",
                  "Visible global callback label", "Visible identity label", "Visible multi-return label", "Visible opaque reassignment label",
                  "Visible escaped subtable label", "Visible assigned subtable label"):
        check(label in extractor.found, "field ownership lost " + label)
    for value in ("Private enum payload", "Private setting key", "Internal identity argument", "Internal multi-return argument"):
        check(value not in extractor.found, "an unrelated global field tainted " + value)

# Sinks that feed each other wrap one more level per pass: a recursive walk
# hands an element of its parameter back to itself, and same-named fields pass
# a value around (selected -> region -> view -> selected). Both never reached
# a fixed point; the scan must finish and keep the captions they show.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    walker = tree / "MSUF_Suite/Core/Walker.lua"
    walker.parent.mkdir(parents=True)
    walker.write_text('''local _, NS = ...
local function Walk(node)
    NS.Text(node[1])
    for _, child in ipairs(node) do Walk(child) end
end
Walk({ "Visible walked caption" })
''', encoding="utf-8")
    page = tree / "MSUF_Suite_Options/Pages/Selection.lua"
    page.parent.mkdir(parents=True)
    page.write_text('''local _, P = ...
local state = P.state
P.Tr(state.selected)
state.selected = state.region
state.region = state.view[1]
state.view = state.selected
P.state = { selected = "Visible selected caption", view = { "Visible view caption" } }
''', encoding="utf-8")
    try:
        extractor = tool.Extractor(tree).run()
    except ValueError as exc:
        check(False, "sinks that feed each other did not reach a fixed point: %s" % exc)
    else:
        check(set(extractor.found) == {"Visible walked caption", "Visible selected caption", "Visible view caption"},
              "a growth cycle lost or invented captions: %s" % sorted(extractor.found))
        check(extractor.cycles >= 2 and len(extractor.seen) < 30, "growth cycles expanded translation shapes without a bound")

# A recursive return flow wraps one more level per pass: the shell's Presence
# returns keys[1] of mod.rows.Presence(), a bound row whose last name also
# names model.Presence, which returns Presence() again (keys[1][1]...). The
# shape-keyed memo never repeats, so the scan recursed without a bound; each
# result must follow such a flow once and keep the reason it shows.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    menu = tree / "MSUF_Suite_Options/Menu"
    menu.mkdir(parents=True)
    (menu / "Registry.lua").write_text('''local _, P = ...
local Registry = {}
function Registry.Bind(impl, mod)
    local obj = {}
    for name, value in pairs(impl) do
        obj[name] = function(...) return value(mod, ...) end
    end
    return obj
end
P.Registry = Registry
''', encoding="utf-8")
    (menu / "Rows.lua").write_text('''local _, P = ...
local Impl = {}
function Impl.Presence(mod, part)
    return { "Visible presence reason" }, part.on
end
function P.AttachRows(mod) mod.rows = P.Registry.Bind(Impl, mod) end
''', encoding="utf-8")
    (menu / "Shell.lua").write_text('''local _, P = ...
local function Presence(mod, def)
    local keys, on = mod.rows.Presence(def.part)
    local key = keys[1]
    if not key then return nil end
    return key, on == true
end
function P.Model(mod)
    local model = {}
    function model.Presence(_, def) return Presence(mod, def) end
    function model.On(_, def)
        local key, on = Presence(mod, def)
        if key and not on then return false, key end
        return true
    end
    return model
end
''', encoding="utf-8")
    try:
        extractor = tool.Extractor(tree).run()
    except (RecursionError, ValueError) as exc:
        check(False, "a recursive return flow did not finish: %s" % type(exc).__name__)
    else:
        check(set(extractor.found) == {"Visible presence reason"},
              "a recursive return flow lost or invented text: %s" % sorted(extractor.found))
        check(extractor.cycles >= 1 and not any(extractor.returning.values()),
              "a recursive return flow was not refused once or stayed in progress")

# A local that reads itself one level deeper (value = value[part], a path
# walk) feeds its own binding a list-wrapped shape on every pass, so the
# shape-keyed memo never repeats and the scan recursed without a bound; the
# binding must follow such a flow once and keep the text its value shows.
with tempfile.TemporaryDirectory() as directory:
    tree = Path(directory)
    page = tree / "MSUF_Suite_Options/Pages/Walk.lua"
    page.parent.mkdir(parents=True)
    page.write_text('''local _, P = ...
local function Default(id, defaults)
    local value = defaults
    for part in id:gmatch("[^.]+") do
        if type(value) ~= "table" then return "Visible missing default" end
        value = value[part]
    end
    return value
end
P.Tr(Default("a.b", P.defaults))
''', encoding="utf-8")
    try:
        extractor = tool.Extractor(tree).run()
    except (RecursionError, ValueError) as exc:
        check(False, "a self-indexing local did not finish: %s" % type(exc).__name__)
    else:
        check(set(extractor.found) == {"Visible missing default"},
              "a self-indexing local lost or invented text: %s" % sorted(extractor.found))
        check(extractor.cycles >= 1 and not any(extractor.resolving.values()),
              "a self-indexing local was not refused once or stayed in progress")

# File-level checks run against a temporary locale folder.
with tempfile.TemporaryDirectory() as folder:
    saved = tool.LOCALE_DIR, tool.LOCALES
    tool.LOCALE_DIR, tool.LOCALES = Path(folder), ("deDE",)
    try:
        head = tool.HEADER.format(name=tool.LOCALE_NAMES["deDE"], locale="deDE").encode("utf-8")
        body = 'T("Loot: ", "Beute: ")\nT("Loot: ", "Zweite: ")\nT("Bag", "Tasche \xff")\n'.encode("latin-1")
        (Path(folder) / "deDE.lua").write_bytes(head + body)
        for ending in (b"\n", b"\r\n"):
            (Path(folder) / "deDE.lua").write_bytes(head.replace(b"\n", ending))
            found = " | ".join(tool.verify([], quiet=True))
            check("the header" not in found, "a correct LF/CRLF locale header was rejected")
        (Path(folder) / "deDE.lua").write_bytes(head.replace(b"MSUF Suite", b"Broken namespace", 1))
        found = " | ".join(tool.verify([], quiet=True))
        check("the header" in found, "a changed namespace header was accepted")
        (Path(folder) / "deDE.lua").write_bytes(head + body)
        entries = tool.read_locale("deDE")
        check(entries.get("Loot: ") == "Beute: ", "the first entry of a key must win, like the runtime's T()")
        found = " | ".join(tool.verify([], quiet=True))
        check("listed again" in found, "a duplicate key was not reported")
        check("invalid UTF-8" in found, "invalid UTF-8 was not reported")
        for newline in (b"\n", b"\r\n"):
            canonical = head.replace(b"\n", newline)
            (Path(folder) / "deDE.lua").write_bytes(canonical)
            check(not tool.verify([], quiet=True), "canonical LF/CRLF header rejected")
            changed = canonical.replace(b"_G.MSUF_NS", b"_G.OTHER_NS", 1)
            (Path(folder) / "deDE.lua").write_bytes(changed)
            found = " | ".join(tool.verify([], quiet=True))
            check("header" in found, "changed namespace accepted after newline normalization")
    finally:
        tool.LOCALE_DIR, tool.LOCALES = saved

# A status a module addon writes into S.states (reloadRequired) reaches
# Suite.StatusText through the core's S.Status, directly or through a
# module constant: the extraction lists it, so verify asks every pack for it.
records, _ = tool.extract(ROOT)
extracted = {record.english for record in records}
for english in ("Reload the UI to restore Blizzard's action bars", "Reload the UI to restore Blizzard's minimap layout"):
    check(english in extracted, "the module status %r is not extracted for translation" % english)

for english in ("MYTHIC+ OVER TIME", "At full health the bar is hidden and takes no clicks.",
                "Turning it on starts from a copy of the shared style.", "Lakeshire", "No matching loot"):
    check(english in extracted, "displayed editor text missing from locale extraction: " + english)
for token in ("{range} {unit}", "0b121b", "<dynamic-or-native>", "\\x1fglobal", "\\x1fnone", "/msufraid", "GameFontNormalSmall", "BackgroundPaddingX", "[%H:%M]"):
    check(token not in extracted, "runtime identifier or timestamp example included in locale packs: " + token)

# Keep native SetFont arguments out of packs without dropping the labels displayed beside them.
for flag in ("OUTLINE", "OUTLINE,SLUG", "THICKOUTLINE", "THICKOUTLINE,SLUG", "MONOCHROME", "MONOCHROME,OUTLINE",
             "MONOCHROME,SLUG", "THICKOUTLINE,MONOCHROME", "OUTLINE,MONOCHROME,SLUG", "THICKOUTLINE,MONOCHROME,SLUG"):
    check(flag not in extracted, "native font flags extracted for translation: " + flag)
for label in ("Outline", "Thick outline", "Monochrome", "Monochrome outline + SLUG"):
    check(label in extracted, "missing outline caption: " + label)

# The editor pages' data tables reach the translation sinks with their keys too:
# keys, key paths, hint ids, search words and preview-tool notes are no text,
# while words through a translator and preview labels are.
META = "MSUF_Suite_Options/Pages/HUD/HUDPreviewMeta.lua"
for text, sink, rel in (("skin:color.accent", "field:SkinningRegistryData", "x.lua"), ("*Alpha", "field:presence", "x.lua"),
                        ("point:*CountPoint [BOTTOMRIGHT]", "field:handles", "x.lua"), ("bar1", "Family#0", "x.lua"),
                        ("alchemy", "Bool#0", "x.lua"), ("actionBar look", "field:look", "x.lua"),
                        ("WINDOW", "field:hint", "x.lua"), ("BOTTOMLEFT", "Text#4", "x.lua"),
                        ("only while surgeAutoSize is off", "field:note", META)):
    check(tool.not_text(text, sink, rel), "%r (%s) is extracted as text" % (text, sink))
for text, sink, rel in (("above", "S.Text#0", "x.lua"), ("off", "Tr#0", "x.lua"), ("Hover a bar", "field:label", META),
                        ("Hide in combat", "field:label", "x.lua"), ("Not loaded", "field:reason", "x.lua")):
    check(not tool.not_text(text, sink, rel), "%r (%s) is no longer extracted" % (text, sink))
# Registry part labels the data flow cannot follow (HUD tabs) and tooltip content groups.
for english in ("Whole tracker", "Second Wind", "Aura countdown", "Guild details"):
    check(english in extracted, "the part label %r is not extracted for translation" % english)
for english in ("skin:color.accent", "WINDOW", "alchemy", "BugSack"):
    check(english not in extracted, "the key %r is extracted for translation" % english)
for name in ("Questie", "Pre-Midnight", "ModernUI2010"):
    check(tool.proper_noun_like(name), "%s counts as prose" % name)

# A squircle is a rounded square; prior packs called it a squirrel or a circle.
shape_labels = {"deDE": "Abgerundetes Quadrat", "esES": "Cuadrado redondeado",
                "esMX": "Cuadrado redondeado", "frFR": "Carré arrondi",
                "itIT": "Quadrato arrotondato", "ptBR": "Quadrado arredondado"}
for locale, label in shape_labels.items():
    entries = tool.read_locale(locale)
    for key in ("Squircle", "Squircle n=6", "Squircle  n=6"):
        suffix = " n=6" if "n=6" in key else ""
        check(" ".join(entries[key].split()) == label + suffix,
              "%s: %s is not the translated rounded-square shape" % (locale, key))
# First-run setup labels its preset selector before the optional skin addon loads.
preset = next((record for record in records if record.english == "Preset"), None)
check(preset and any(rel == "MSUF_Suite/Core/Installer.lua" for rel, _, _ in preset.uses),
      "missing installer preset label")
check(preset and ("deDE" in preset.msuf or tool.read_locale("deDE").get("Preset") == "Vorlage"),
      "installer preset label is not translated in German")

# Localized native features must not leave their English names inside translated help.
native_terms = ("Burning Rush", "Great Vault", "Raid Manager")
for locale in tool.LOCALES:
    for english, text in tool.read_locale(locale).items():
        for term in native_terms:
            if term in english:
                check(term not in text, "%s leaves %s inside translated text: %s" % (locale, term, english))

for failure in failures:
    print("FAIL " + failure)
print("suite locale tool checks: %s" % ("ok" if not failures else "%d failures" % len(failures)))
sys.exit(1 if failures else 0)
