"""Real behavior contracts must reject lost inventory safety boundaries."""
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

root = Path(sys.argv[1]).resolve()
lua = os.environ.get("MSUF_LUA", r"C:\Users\Marco\AppData\Local\Temp\msuf-lua51\portable\lua.exe")
test = "tools/tests/suite_inventory_tools_contract.lua"
mutations = [
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryArchive.lua", "if not complete or not S.Finite(now)", "if not S.Finite(now)", "partial snapshot", "unreadable scan preserves complete snapshot"),
    ("MSUF_Suite_QualityOfLife/RestockPlanner.lua", "if not complete then", "if false then", "unknown stock", "incomplete bags have no invented deficit"),
    ("MSUF_Suite_QualityOfLife/CraftShopping.lua", "if not complete then", "if false then", "unknown shopping", "craft missing amount waits for complete bags"),
    ("MSUF_Suite_QualityOfLife/Merchant/Merchant.lua", "S.InventoryProtection:HasProtectedJunk()", "false", "native bulk exclusion", "native bulk sale cannot bypass protection"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "not S.Public(refundable) or refundable ~= false", "false", "refundable bank item", "refund confirmation stays native"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "if not HasSpace(destination) then", "if false then", "full destination", "full bank refusal"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "and not seen[guid] and", "and", "duplicate physical stack", "duplicate stack excluded from bank preview"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "or info.isFiltered == true", "or false", "stale native filter", "filtered stack excluded from bank preview"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "pending.dirty = true", "pending.dirty = false", "synchronous transfer acknowledgement", "updates during issuance are reconciled before returning"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "S.Public(targeting) and targeting == false", "true", "spell targeting", "active spell targeting blocks bank preview"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "not expected.guid or expected.guid == guid", "true", "changed stack identity", "same-ID replacement is skipped at confirmation"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "or bankType ~= preview.bankType", "or false", "changed batch bank type", "changed destination never moves approved stacks"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "if not S.Public(info) then return false end", "if not S.Public(info) then return true end", "unknown acknowledgement", "unknown slot is not an acknowledgement"),
    ("MSUF_Suite_QualityOfLife/Inventory/InventoryTransfers.lua", "if not Use(item, preview.direction, bankType) then break end", "Use(item, preview.direction, bankType)", "native batch refusal", "first refused native action stops the batch"),
    ("MSUF_Suite_QualityOfLife/Mail/MailTemplates.lua", "if address ~= entry.recipient then", "if false then", "changed recipient", "edited recipient blocks attachment"),
    ("MSUF_Suite_QualityOfLife/Mail/MailTemplates.lua", "math.min(item.count, need)", "item.count", "exact attachment quantity", "exact material quantity split"),
    ("MSUF_Suite_Modules/ToolListWindow.lua", "window.profile == NS.DB", "true", "stale profile action", "stale profile action refused"),
]
with tempfile.TemporaryDirectory(prefix="suite-inventory-mutations-") as directory:
    tree = Path(directory)
    paths = ["MSUF_Suite/Core/InventoryRules.lua", "MSUF_Suite/Core/InventoryLists.lua", "MSUF_Suite_Modules/ToolListWindow.lua",
             "MSUF_Suite/Core/Platform.lua", "MSUF_Suite/Core/SessionGold.lua", "tools/tests/suite_test_support.lua",
             test, "tools/tests/suite_inventory_tools_fixture.lua"]
    # Quality of Life groups its files in domain folders; the fixture resolves them through its TOC.
    paths += [next((root / "MSUF_Suite_QualityOfLife").rglob(name + ".lua")).relative_to(root).as_posix()
              for name in ["SharedItems", "RestockAuction", "InventoryToolsUI", "InventoryData", "InventoryArchive", "InventoryProtection",
                           "RestockPlanner", "CraftShopping", "InventoryTransfers", "MailTemplates", "Merchant"]]
    paths += ["MSUF_Suite_QualityOfLife/MSUF_Suite_QualityOfLife_Mainline.toc", "tools/tests/addon_file.lua"]
    for relative in paths:
        dest = tree / relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(root / relative, dest)
    def run():
        return subprocess.run([lua, str(tree / test), str(tree)], capture_output=True, text=True)
    baseline = run()
    if baseline.returncode != 0:
        raise RuntimeError(baseline.stdout + baseline.stderr)
    for relative, before, after, label, expected in mutations:
        path = tree / relative
        original = path.read_bytes()
        text = original.decode("utf-8")
        if text.count(before) != 1:
            raise RuntimeError(label + " must have one mutation anchor")
        path.write_bytes(text.replace(before, after, 1).encode("utf-8"))
        result = run()
        path.write_bytes(original)
        lines = result.stderr.splitlines()
        failure = lines[0] if lines else ""
        error_at = re.search(r":(\d+): ", failure)
        source = failure[:error_at.start()].rsplit(": ", 1)[-1] if error_at else ""
        message = failure[error_at.end():] if error_at else ""
        assertion_trace = f"{source}:{error_at.group(1)}: in function 'eq'" if error_at else ""
        matches = (
            Path(source).name == Path(test).name
            and re.fullmatch(rf"{re.escape(expected)}: .+ ~= .+", message)
            and len(lines) > 3
            and lines[1] == "stack traceback:"
            and lines.count("stack traceback:") == 1
            and lines[2].strip() == "[C]: in function 'assert'"
            and lines[3].strip() == assertion_trace
        )
        if result.returncode == 0:
            raise RuntimeError(label + " survived regression")
        if not matches:
            raise RuntimeError(f"{label}: expected {expected!r}\n{result.stdout}{result.stderr}")
        print("rejected " + label)
print("inventory safety mutations: %d/%d rejected" % (len(mutations), len(mutations)))
