"""Action bars registry contract (editor pattern v2) on Retail and WoW Forever.

Runs tools/tests/actionbars_registry_check.lua once per client: every catalog rule of the page
(actionbars, hosted keyAudit and autoUprank) is mapped exactly once or dropped with a reason,
the global part keeps <= 25 rows and <= 4 groups, basics <= 8 per part on every bar, group order,
legacy section ids resolve, geometry keys carry no basics and have a preview handle.
"""
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from run_suite_tests import LUA

ROOT = Path(sys.argv[1]).resolve()
for client in ("retail", "forever"):
    run = subprocess.run([LUA, str(ROOT / "tools/tests/actionbars_registry_check.lua"), str(ROOT), client],
                         cwd=ROOT, capture_output=True, text=True)
    print((run.stdout + run.stderr).strip())
    if run.returncode:
        raise SystemExit(1)
print("Action bars registry contract: Retail and Forever passed")
