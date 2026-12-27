"""The first-move/corner/undo regressions must fail without changing source files."""
import os
from pathlib import Path
import subprocess
import sys

root = Path(sys.argv[1])
lua = os.environ.get("MSUF_LUA51", r"C:\Users\Marco\AppData\Local\Temp\msuf-lua51\portable\lua.exe")
# A fixture or startup failure must not count as catching a regression.
expected = {
    "nativeClamp": "native clamp keeps an invisible left margin",
    "firstMove": "the active chat has no mover before its first Suite anchor",
    "adoptAnchor": "first completed move did not adopt the anchor",
    "undoAnchor": "capture lost native ownership",
}
for mutation in (None, *expected):
    command = [lua, str(root / "tools/tests/suite_chat_audit_contract.lua"), str(root)]
    if mutation:
        command.extend(("Mainline", mutation))
    result = subprocess.run(command, capture_output=True, text=True, timeout=45)
    if mutation is None and result.returncode:
        raise AssertionError(result.stdout + result.stderr)
    if mutation and not result.returncode:
        raise AssertionError(f"corner regression survived: {mutation}")
    if mutation and expected[mutation] not in result.stderr:
        raise AssertionError(f"unexpected failure for {mutation}: {result.stderr}")
print("Chat corner baseline passes; four native-margin/ownership/undo regressions fail")
