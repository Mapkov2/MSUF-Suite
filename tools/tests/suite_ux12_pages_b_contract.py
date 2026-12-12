"""UX12 pages B: the wording and structure fixes of the Nameplates, Minimap, Damage Meter, Chat, Bags, Experience bar,
Character panel and Loot pages that a source read proves (the behaviour has its own Lua contracts).

usage: python tools/tests/suite_ux12_pages_b_contract.py <suite root>
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parents[2])
OPTIONS = ROOT / "MSUF_Suite_Options" / "Pages"
CATALOG = ROOT / "MSUF_Suite" / "Core" / "Catalog"
LABEL = re.compile(r'\b(?:B\.)?(?:Number|Bool|Choice|String|Color|Font|Texture)\(\s*[^,]+,\s*"([^"]+)"')
# N14 / N16 / N15: no magic value, developer word or three-dot placeholder in a label.
BANNED = re.compile(r"offset|padding|\([^)]*(=|;|\b0\b|disables|follows|matches)[^)]*\)|Use shared setting|\.\.\.", re.I)
failures = []


def read(path):
    return path.read_text(encoding="utf-8")


def check(ok, message):
    if not ok:
        failures.append(message)


# Labels of the page catalogs: 45 characters at most, the unit at the end, no magic value or developer word.
for name in ("Chat.lua", "Bags.lua", "Minimap.lua", "DamageMeter.lua", "ExperienceBar.lua", "LootRolls.lua",
             "Nameplates.lua", "NameplateExtras.lua", "NameplateAuras.lua"):
    for number, line in enumerate(read(CATALOG / name).splitlines(), 1):
        for label in LABEL.findall(line):
            check(len(label) <= 45, f"{name}:{number} label over 45 characters: {label}")
            check(not BANNED.search(label), f"{name}:{number} label breaks the wording rules: {label}")

# E17: the selection bars of these pages say what their reset resets.
for rel, call in (("DamageMeter/DamageMeterPreviewEditor.lua", 'DropOpenSettings(preview.selection, nil, "Reset position")'),
                  ("ExperienceBar/XPBarPreviewEditor.lua", 'DropOpenSettings(bar, nil, "Reset position")'),
                  ("QualityOfLife/QoLLayerEditor.lua", 'DropOpenSettings(bar, nil, "Reset position")')):
    check(call in read(OPTIONS / rel), f"E17: {rel} selection bar reset is not captioned Reset position")

# E40 / D2: the Minimap and Chat pages have no Move in Edit Mode button (the toolbar's Edit Mode moves them).
for rel in ("Minimap/Minimap.lua", "Chat/Chat.lua", "Bags/Bags.lua", "Bags/BagsPreviewFields.lua"):
    check("Move in Edit Mode" not in read(OPTIONS / rel), f"E40: {rel} still offers Move in Edit Mode")

# E20 / E22 / F20: Damage Meter labels name what they act on.
meter = read(CATALOG / "DamageMeter.lua")
for label in ('"When to show"', '"Tooltip position"', '"Tooltip rows"', '"Tooltip scale (%)"', '"Bar spacing (px)"',
              '"Add an ellipsis (…) to shortened names"', '"Same as All windows"'):
    check(label in meter, f"E20/E22: Damage Meter catalog lacks {label}")

# E25: each inventory tool's button names its tool.
tools = read(OPTIONS / "ToolIntegration.lua")
labels = [re.search(key + r' = "([^"]+)"', tools).group(1)
          for key in ("inventoryArchive", "restockPlanner", "craftShopping", "bankTransfer")]
check(len(set(labels)) == len(labels), f"E25: inventory tool buttons share a label: {labels}")
check("Open inventory tool" not in read(OPTIONS / "Bags" / "BagsAdapter.lua"), "E25: a Bags tool button reads Open inventory tool")

# E8: the sale rule's item quality is picked by the game's own names over the rule's range, as the HUD loot lists do.
adapter = read(OPTIONS / "Bags" / "BagsAdapter.lua")
check(all(part in adapter for part in ('local QUALITY_KEY = "lootVendorRules:maxQuality"', "for quality = rule.min, rule.max do",
                                       "ITEM_QUALITY0_DESC, ITEM_QUALITY1_DESC, ITEM_QUALITY2_DESC, ITEM_QUALITY3_DESC",
                                       "names[quality] or tostring(quality)", "translate = false",
                                       'data.kind, data.values = "dropdown", QualityChoices(rule)')),
      "E8: Highest allowed quality is not picked by the game's quality names over the rule's range")

# Pattern: a part's switch is its one entry, no second "Enable module" row under When shown.
panel = read(OPTIONS / "CharacterPanel" / "CharacterPanelRegistryData.lua")
for key in ("reputationBar:enabled", "skin:characterDetails.enabled", "skin:characterStats.enabled"):
    row = re.search(r'\{ "' + re.escape(key) + r'"[^}]*\}', panel).group(0)
    check("presence = true" in row and "noControl = true" in row and "basics" not in row,
          f"pattern: {key} shows a row besides its part switch")

if failures:
    print("\n".join(failures))
    sys.exit(1)
print("ok suite_ux12_pages_b_contract")
