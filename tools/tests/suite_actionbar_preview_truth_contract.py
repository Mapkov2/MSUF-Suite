"""Action bar preview truth (editor pattern v2) on Retail and WoW Forever.

Runs tools/tests/actionbars_preview_truth_check.lua once per client on the real options fixture:
no caption or name tag, an off or missing bar draws nothing, text click areas follow drawn text,
'Range warning on' reaches the keybind, the rotation recommendation sample (Retail), a launcher
keeps its flyout arrow, and selection by preview handle (ActionBarsPreviewMeta.lua).
"""
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from run_suite_tests import LUA

ROOT = Path(sys.argv[1]).resolve()
for flavor in ("Mainline", "Forever"):
    run = subprocess.run([LUA, str(ROOT / "tools/tests/actionbars_preview_truth_check.lua"), str(ROOT), flavor],
                         cwd=ROOT, capture_output=True, text=True)
    print((run.stdout + run.stderr).strip())
    if run.returncode:
        raise SystemExit(1)
