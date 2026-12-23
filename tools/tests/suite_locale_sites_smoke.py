"""Chat prints and composed menu texts reach the reader translated.

* Every Print of the Suite core and addons passes translated text: a string
  literal as its first argument stays English (a slash command is a name).
* Text the locale tool sees built at runtime and handed to a translation
  sink (`suite_locale_tool.py dynamic`) cannot translate. Only the entries
  below may do that for internal identifiers and setting keys.
* Menu2's font strings and buttons translate what they are given (T.Font's
  SetText, T.Button). The options pages hand them English text; text in the
  reader's language already goes through P.SetTranslatedText or
  P.SetButtonText, so it is never looked up a second time.
"""
from pathlib import Path
import re
import subprocess
import sys

root = Path(sys.argv[1])
failures = []

PRINT = re.compile(r"\bPrint\(\s*(['\"])(.*?)\1")
for path in sorted(root.glob("MSUF_Suite*/**/*.lua")):
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = PRINT.search(line)
        if match and not match.group(2).startswith("/"):
            failures.append("%s:%d prints English text: %s" % (path.relative_to(root).as_posix(), number, line.strip()))

ALLOWED = (
    ("MSUF_Suite/Core/Catalog/", "field:enableKey"),
    # Native() computes the Blizzard binding command used by the secure character-window key bindings.
    # The adjacent binding.label/defaultLabel are independently translated.
    ("MSUF_Suite/Core/CharacterBindings.lua:", "field:override"),
)
# Match the exact expression reported by dynamic, since items and units also contain captions.
OPTION_KEYS = {
    # Legacy search aliases are separate from translated display names.
    ("Pages/Appearance/SkinningRegistry.lua", "field:index", "part .. ' skin'"),
    ("Pages/Chat/ChatRegistry.lua", "field:index", "'bubbles own' .. source"),
    ("Pages/CooldownManager/CooldownManagerWorkspace.lua", "field:index", "key .. ' look'"),
    # A sample character's realm suffix, as in Name-Realm.
    ("Pages/Appearance/TooltipPreviewBody.lua", "preview.compact:SetText#0", "name .. '-Ysera'"),
    # Panel key, tile row ID and scoped picker row ID. Labels live separately.
    ("Menu/EditorHomes.lua", "field:panel", "'home:' .. def . key"),
    ("Menu/EditorHomes.lua", "OnceSaid#1", "'tiles:' .. section . id"),
    ("Menu/EditorHomes.lua", "field:plan", "'picker:' .. home . key .. ':' .. tostring ( scope )"),
    # Normal and dimmed list row keys share the home label.
    ("Menu/EditorHomesList.lua", "Layout#3", "'home:' .. home . key"),
    ("Menu/EditorHomesList.lua", "Layout#3", "key .. ':dim'"),
    # Persistent fold state for the parts list.
    ("Menu/EditorShell.lua", "homes.ListModel#0", "'MSUF_Suite_EditorParts_' .. mod . id"),
    # ScopeLabel parses bar numbers to produce both the preview tag and the item name.
    ("Pages/ActionBars/ActionBarsLooks.lua", "P.ActionBarsScopeLabel#0", "'bar' .. index"),
    ("Pages/ActionBars/ActionBarsLooks.lua", "field:items", "'bar' .. index"),
    # Tab setting key and bar scope passed to ScopeLabel.
    ("Pages/ActionBars/ActionBarsPreviewFields.lua", "onTab#0", "'bar' .. bar .. 'Size'"),
    ("Pages/ActionBars/ActionBarsPreviewFields.lua", "P.ActionBarsScopeLabel#0", "'bar' .. bar"),
    # Window font and background setting keys.
    ("Pages/Appearance/SkinningHomesData.lua", "field:rules", "prefix .. 'nativeFont ' .. prefix .. 'softerWindow'"),
    # Skin chip identity. The name is supplied separately.
    ("Pages/Appearance/SkinningLooks.lua", "field:items", "'skin:' .. path"),
    # Addon part ID derived from the registry ID.
    ("Pages/Appearance/SkinningRegistryData.lua", "field:parts", "'addon' .. id : gsub ( '^%l' , string . upper )"),
    # Lookup and dependency keys for the module switch.
    ("Pages/Appearance/TooltipsAdapter.lua", "registry.Setting#0", "module .. ':enabled'"),
    ("Pages/Appearance/TooltipsAdapter.lua", "field:needsKey", "module .. ':enabled'"),
    # Anchor, style, icon, health and border setting lists parsed by EditorHomes.Rules.
    ("Pages/Appearance/TooltipsHomesData.lua", "field:rules",
     "( 'tooltipDetails:%sAnchor tooltipDetails:%sDirection tooltipDetails:%sCursorPoint%s' ) : format ( id , id , id , extra or '' )"),
    ("Pages/Appearance/TooltipsHomesData.lua", "field:rules",
     "Card ( '*Style lootSurface palette' ) .. ' itemTooltipStyle uiShape enabled'"),
    ("Pages/Appearance/TooltipsHomesData.lua", "field:rules",
     "Card ( 'icon' ) .. ' tooltipVisibility:itemHeaderIcon'"),
    ("Pages/Appearance/TooltipsHomesData.lua", "field:rules",
     "Card ( 'unitHealth unitHealthTexture unitHealthBackground unitBarsFit' ) .. ' tooltipDetails:hideHealth'"),
    ("Pages/Appearance/TooltipsHomesData.lua", "field:rules",
     "Card ( 'borderColor' ) .. ' tooltipDetails:borderColor'"),
    # Sort tile ID. The name comes from the tile definition.
    ("Pages/Bags/BagsLooks.lua", "field:items", "'sort' .. index"),
    # Glow and color setting keys for each reminder kind.
    ("Pages/BuffReminders/BuffRemindersHomesData.lua", "field:rules", "prefix .. 'glow ' .. prefix .. 'glowColor'"),
    # Reminder part ID and its area editor control ID.
    ("Pages/BuffReminders/BuffRemindersRegistryData.lua", "field:parts",
     "'kind' .. kind : sub ( 1 , 1 ) : upper ( ) .. kind : sub ( 2 )"),
    ("Pages/BuffReminders/BuffRemindersRegistryData.lua", "field:control", "kind .. 'Areas'"),
    # Header color and font setting keys.
    ("Pages/CharacterPanel/CharacterPanelHomesData.lua", "field:rules", "'header' .. name .. 'Color'"),
    ("Pages/CharacterPanel/CharacterPanelHomesData.lua", "field:rules", "'header' .. name .. 'Font'"),
    # Per-bubble switch setting indexed by section title.
    ("Pages/Chat/ChatHomesData.lua", "field:switches", "'bubbleOwn' .. key"),
    # Meter and reset setting lists vary by client.
    ("Pages/DamageMeter/DamageMeterHomesData.lua", "field:rules",
     "'*Type *Session *OwnSpells *AutoCurrent *SyncSession *HideHeaderTimer' .. MYTHIC"),
    ("Pages/DamageMeter/DamageMeterHomesData.lua", "field:rules",
     "'autoCurrent confirmReset instanceReset' .. ( RETAIL and ' mythicReset' or '' )"),
    # Window count tile ID. The name holds the formatted caption.
    ("Pages/DamageMeter/DamageMeterLooks.lua", "field:items", "'count' .. count"),
    # Slot part ID used to group settings.
    ("Pages/DataTexts/DataTextsHomesData.lua", "field:parts", "'place' .. slot"),
    # Selected bar scope and inspected slot part ID.
    ("Pages/DataTexts/DataTextsLooks.lua", "P.DataTextsShell.ui.mod.adapter.SetScope#0", "'bar' .. button . bar"),
    ("Pages/DataTexts/DataTextsShell.lua", "field:inspectedKey", "'place' .. slot"),
    # Chip key derived from the part ID. The name comes from the entry.
    ("Pages/Minimap/MinimapLooks.lua", "field:items", "'chip.' .. partKey"),
}

def is_option_key(path, sink, expression):
    prefix = "MSUF_Suite_Options/"
    return path.startswith(prefix) and (path[len(prefix):], sink, expression) in OPTION_KEYS


# A key exception must not hide a caption in the same table or the same expression elsewhere.
for site, expected in (
    (("Pages/DataTexts/DataTextsHomesData.lua", "field:parts", "'place' .. slot"), True),
    (("Pages/DataTexts/DataTextsHomesData.lua", "field:parts", "'Place ' .. slot"), False),
    (("Pages/DataTexts/DataTextsHomesData.lua", "field:text", "'place' .. slot"), False),
    (("Pages/Other.lua", "field:parts", "'place' .. slot"), False),
):
    if is_option_key("MSUF_Suite_Options/" + site[0], *site[1:]) != expected:
        failures.append("wrong dynamic key classification: " + repr(site))

run = subprocess.run([sys.executable, str(root / "tools" / "suite_locale_tool.py"), "dynamic"],
                     cwd=root, capture_output=True, text=True, encoding="utf-8")
if run.returncode != 0:
    failures.append("suite_locale_tool.py dynamic failed: " + run.stderr.strip()[-400:])
for line in run.stdout.splitlines():
    fields = line.split("\t")
    if len(fields) < 3:
        continue
    where, sink = fields[0], fields[2]
    path = where.rsplit(":", 1)[0]
    if len(fields) == 4 and is_option_key(path, sink, fields[3]):
        continue
    if not any(where.startswith(prefix) and sink == allowed for prefix, allowed in ALLOWED):
        failures.append("runtime-built text reaches a translation: " + line)

# Creators that translate their text argument, and the widgets they make.
CREATOR = r"(?:P\.T\.Font|T\.Font|P\.T\.Button|T\.Button|W\.TopButton|W\.RoleButton|P\.Text|Label|Button)"
CALL = re.compile(r"(?<![\w.:])" + CREATOR + r"\(")
MADE = re.compile(r"(?:local\s+)?([\w.]+)\s*=\s*\(?" + CREATOR + r"\(")
TRANSLATED = re.compile(r"\b(?:Tr|StatusText)\(")
# The section popup's title comes from callers in either form (some pass
# English, some a translated title).
CREATOR_ALLOWED = {("MSUF_Suite_Options/Menu/SectionActions.lua", "local heading = T.Font(popup")}


def Arguments(line, start):
    depth, at = 0, start
    while at < len(line):
        if line[at] == "(":
            depth += 1
        elif line[at] == ")":
            depth -= 1
            if depth == 0:
                return line[start:at + 1]
        at += 1
    return line[start:]


for path in sorted((root / "MSUF_Suite_Options").glob("**/*.lua")):
    rel = path.relative_to(root).as_posix()
    lines = path.read_text(encoding="utf-8").splitlines()
    made = {"entry.label"}
    for line in lines:
        for match in MADE.finditer(line):
            made.add(match.group(1))
    for number, line in enumerate(lines, 1):
        for match in CALL.finditer(line):
            if TRANSLATED.search(Arguments(line, match.end() - 1)) and not any(
                    rel == file and line.strip().startswith(text) for file, text in CREATOR_ALLOWED):
                failures.append("%s:%d a Menu2 creator gets translated text: %s" % (rel, number, line.strip()))
        for name in made:
            at = line.find(name + ":SetText(")
            if at >= 0 and (at == 0 or not (line[at - 1].isalnum() or line[at - 1] in "_.")) \
                    and TRANSLATED.search(Arguments(line, at + len(name) + len(":SetText"))):
                failures.append("%s:%d translated text is looked up again: %s" % (rel, number, line.strip()))

# The tile fallback needs the same nil guard as its label. Formatted captions need the raw setter.
for page, setter in (
    ("BuffReminders/BuffRemindersTiles", 'name:SetText(inHome and (mod.registry.Label(inHome, env.scope) or inHome.label) or "")'),
    ("DamageMeter/DamageMeterLooks", 'P.SetTranslatedText(slot.label.text, Tr("Window %d"):format(index)'),
    ("DataTexts/DataTextsPlaces", 'P.SetTranslatedText(title, Tr("Drag to move it. Pick below what place %d shows."):format(slot)'),
    ("BuffReminders/BuffRemindersPreview", 'P.SetTranslatedText(view.status, loadFailure and Tr("Cannot load %s: %s"):format('),
):
    source = (root / "MSUF_Suite_Options/Pages" / (page + ".lua")).read_text(encoding="utf-8")
    if setter not in source:
        failures.append(page + " lost its guarded or formatted caption")

# Search and Assistant metadata labels are English source text, like the
# captions Menu2's own widgets keep for search (_msuf2SearchText): the
# search shows them through its locale tables (SearchDisplayText) and keeps
# them as the control's identity (Menu2 RegisterControlMetadata). A label
# composed at runtime stays translated: no locale table holds the composition.
METADATA = re.compile(r"RegisterControlMetadata\(")
METADATA_COMPOSED = {
    ("MSUF_Suite_Options/Pages/DataTexts/DataTextsPreview.lua", 'Tr("Choose data for place %d"):format(slot)'),
    ("MSUF_Suite_Options/Pages/Minimap/MinimapEditors.lua", 'Tr("%s minimap style"):format(Tr(spec[2]))'),
    ("MSUF_Suite_Options/Pages/Minimap/MinimapPreview.lua", 'Tr("%s preview layer"):format(Tr(entry[2]))'),
    ("MSUF_Suite_Options/Pages/Navigation/Navigation.lua", 'Tr("%s Colors"):format(Tr(group.title))'),
    ("MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLife.lua", 'Tr("%s Colors"):format(Tr(group.title))'),
    ("MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLife.lua", 'Tr(group.title) .. " " .. Tr("Settings")'),
}
for path in sorted((root / "MSUF_Suite_Options").glob("**/*.lua")):
    rel = path.relative_to(root).as_posix()
    lines = path.read_text(encoding="utf-8").splitlines()
    for number, line in enumerate(lines, 1):
        for match in METADATA.finditer(line):
            call = Arguments(" ".join([line] + lines[number:number + 3]), match.end() - 1)
            if TRANSLATED.search(call) and not any(rel == file and text in call for file, text in METADATA_COMPOSED):
                failures.append("%s:%d a metadata label is translated: %s" % (rel, number, line.strip()))

if failures:
    sys.exit("\n".join(failures))
print("Suite locale sites: prints translated, no runtime-built text reaches a translation,"
      " menu text translated once passed")
