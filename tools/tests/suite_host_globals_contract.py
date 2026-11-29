"""The Suite reads MSUF's globals through the host bridge (docs/ARCHITECTURE.md, Ownership).

A read of an MSUF global (`_G.MSUF_*`, `_G["MSUF_..."]`) belongs in
MSUF_Suite/Core/HostBridge*.lua; feature addons ask the bridge's named
getters (Core/HostBridgeRuntime.lua and its siblings). The core files that
still read some directly are frozen in tools/suite_host_globals_baseline.json
with their count: a count may only shrink, a file the baseline does not list
may read none, and a file outside the core needs a reason there (the shared
runtime's load-time reads, which its test fixtures load without a bridge). Writes
(`_G.MSUF_x = ...`) are the host's own API registrations and do not count.

Usage: python tools/tests/suite_host_globals_contract.py <repo root>
"""
import json
import re
import sys
from pathlib import Path

root = Path(sys.argv[1]).resolve()
sys.path.insert(0, str(root / "tools"))
from quality_ratchet import strip_source  # noqa: E402  (strings and comments never count)

# `_G.MSUF_x` in code without strings; `_G["MSUF_x"]` in code without comments
# (the name is the string). A trailing `=` makes it a write.
DOT = re.compile(r"(?<![\w.])_G\s*\.\s*MSUF_\w+(\s*=(?!=))?")
INDEX = re.compile(r"(?<![\w.])_G\s*\[\s*([\"'])MSUF_[^\"']*\1\s*\](\s*=(?!=))?")
BRIDGE = re.compile(r"^MSUF_Suite/Core/HostBridge\w*\.lua$")
recorded = json.loads((root / "tools/suite_host_globals_baseline.json").read_text(encoding="utf-8"))
baseline, reasons = recorded["files"], recorded.get("reasons", {})

counts = {}
for folder in sorted(root.glob("MSUF_Suite*")):
    for path in sorted(folder.rglob("*.lua")):
        rel = path.relative_to(root).as_posix()
        if "/Libs/" in rel or BRIDGE.match(rel):
            continue
        code, plain = strip_source(path.read_text(encoding="utf-8-sig"))
        reads = sum(1 for match in DOT.finditer(code) if match.group(1) is None)
        reads += sum(1 for match in INDEX.finditer(plain) if match.group(2) is None)
        if reads:
            counts[rel] = reads

problems = []
for rel, reads in sorted(counts.items()):
    allowed = baseline.get(rel, 0)
    if reads > allowed:
        problems.append(f"{rel} reads MSUF globals {reads} times (allowed {allowed}); "
                        "ask a named getter of the host bridge (MSUF_Suite/Core/HostBridgeRuntime.lua)")
for rel in sorted(baseline):
    if not rel.startswith("MSUF_Suite/") and not str(reasons.get(rel, "")).strip():
        problems.append(f"{rel}: an addon outside the core stays in the baseline only with a reason; "
                        "route it through the bridge")
    if counts.get(rel, 0) < baseline[rel]:
        problems.append(f"{rel} now reads {counts.get(rel, 0)} (baseline {baseline[rel]}); lower the baseline")
if problems:
    print("\n".join("FAIL " + problem for problem in problems))
    sys.exit(1)
outside = sum(1 for rel in counts if not rel.startswith("MSUF_Suite/"))
print(f"host globals: {sum(counts.values())} direct reads in {len(counts)} files ({outside} outside the core, "
      "each with a reason)")
