"""What loads with the core (docs/ARCHITECTURE.md, "Core load rule").

The MSUF_Suite core loads at every login; feature code belongs in its
load-on-demand addon. Every Lua file the core TOC lists therefore belongs to
one group of tools/suite_core_manifest.json, whose reason says why that code
must be present before any module loads. A new core file fails until it is
placed in a group, and a manifest entry the TOC no longer lists fails as
stale. The "unreviewed" group holds the files that loaded with the core when
the rule began (2026-11-29); it may only shrink. A core file above
LARGE_BYTES (bundled data such as the setup presets, now MSUF_Suite_Presets)
fails unless large_files names its runtime reader.

Usage: python tools/tests/suite_core_manifest_contract.py <repo root>
"""
import json
import sys
from pathlib import Path

# The files that loaded with the core when the rule began; none may join later.
UNREVIEWED = {"Core/ForeverMailSubject.lua", "Core/CombatRating.lua", "Core/UnitMount.lua", "Core/InventoryLists.lua",
              "Core/CharacterHeader.lua", "Core/SpellRange.lua", "Core/MinimizedWindows.lua"}
LARGE_BYTES = 64 * 1024

root = Path(sys.argv[1]).resolve()
manifest = json.loads((root / "tools/suite_core_manifest.json").read_text(encoding="utf-8"))
toc = (root / "MSUF_Suite/MSUF_Suite_Mainline.toc").read_text(encoding="utf-8-sig")
loaded = [line.strip().replace("\\", "/") for line in toc.splitlines()
          if line.strip() and not line.startswith("#") and line.strip().endswith(".lua")]

problems, owner = [], {}
for name, group in manifest["groups"].items():
    if not str(group.get("reason", "")).strip():
        problems.append(f"group {name} gives no reason")
    for path in group["files"]:
        if path in owner:
            problems.append(f"{path} is in both {owner[path]} and {name}")
        owner[path] = name
for path in loaded:
    if path not in owner:
        problems.append(f"{path} loads with the core but is in no group of tools/suite_core_manifest.json; "
                        "say why it must load before any module, or move it to its feature addon")
for path in owner:
    if path not in loaded:
        problems.append(f"{path} is in tools/suite_core_manifest.json but not in the core TOC")
unreviewed = manifest["groups"]["unreviewed"]["files"]
for path in unreviewed:
    if path not in UNREVIEWED:
        problems.append(f"{path} joined the unreviewed group; a new core file needs a reviewed group and reason")
large = manifest.get("large_files", {})
for path in loaded:
    size = (root / "MSUF_Suite" / path).stat().st_size
    if size > LARGE_BYTES and not str(large.get(path, "")).strip():
        problems.append(f"{path} has {size} bytes (over {LARGE_BYTES}); bundled data loads on demand "
                        "unless large_files names the runtime code that needs it at login")
for path in large:
    if path not in loaded:
        problems.append(f"large_files entry {path} is not in the core TOC")

if problems:
    print("\n".join("FAIL " + problem for problem in problems))
    sys.exit(1)
print(f"core manifest: {len(loaded)} core files in {len(manifest['groups'])} groups, "
      f"{len(unreviewed)} unreviewed")
