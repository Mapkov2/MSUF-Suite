"""Each S3/S3d regression of the hidden options path must fail its contract in a source overlay."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1]).resolve()
lua = os.environ.get("MSUF_LUA51", r"C:\Users\Marco\AppData\Local\Temp\msuf-lua51\portable\lua.exe")
contract = root / "tools/tests/suite_skin_hidden_options_contract.lua"
api = "MSUF_Suite_Skin/Core/PublicAPI.lua"
methods = "MSUF_Suite_Skin/Core/PublicAPIMethods.lua"
registry = "MSUF_Suite_Skin/Core/Registry.lua"
cases = [
    ("no-deferral", api, '    if DeferHidden(scope, target, entry) then return true, "applied" end', "",
     "hidden internal target painted at registration"),
    ("first-show-unchecked", api, "    local safe, reason = ValidateEntry(entry, checked)",
     "    local safe, reason = ValidateEntry(entry, true)", "first show skipped the target checks"),
    ("foreign-short-path", methods, '    if scope and scope.client.name == "MidnightSimpleUnitFrames" then',
     "    if scope then", "foreign client lost the full path"),
    ("eager-copy", methods, "{ aspect = aspect, make = make, options = options }", "make(facade, options)",
     "hidden registration copied the options"),
    ("released-claim", api, "    if claims[target] == entry then claims[target] = nil end", "",
     "a failed first show kept its claim"),
    ("painted-repaints", api, "    if entry.release or not (entry.surface or entry.control or entry.icon)",
     "    if entry.applied or entry.release or not (entry.surface or entry.control or entry.icon)",
     "profile switch repainted a hidden control"),
    ("second-hook", api, "IsOptionsSurface(target) then return false end\n    if not showHooks[target] then",
     "IsOptionsSurface(target) then return false end\n    if true then", "profile switch did not leave one show hook"),
    ("no-cache", api, "    local spec = key and checkedSpecs[key]", "    local spec = nil",
     "constant options table sanitized twice"),
    ("shared-spec", api, "    return CopyTable(spec)", "    return spec", "cached spec shared between controls"),
    ("no-window-walk", "MSUF_Suite/Core/HostBridgeMenu.lua", "        if frame == root then return true end", "",
     "hidden internal target painted at registration"),
    ("pass-repaints-hidden", registry, "        if state and WaitsForShow(target, known) then", "        if false then",
     "a settings pass repainted a hidden options surface"),
    ("foreign-skipped", api, ' or entry.scope.client.name ~= "MidnightSimpleUnitFrames" then return false end',
     " then return false end", "a settings pass skipped a foreign surface"),
    ("outside-skipped", api, "        under = NS.SuiteOwnership.IsOptionsSurface(parent)", "        under = true",
     "a settings pass skipped a surface outside the options window"),
    ("visible-skipped", api, " or visible ~= false then return false end", " then return false end",
     "a settings pass skipped a visible options surface"),
    ("hook-per-pass", api, "visible ~= false then return false end\n    if not showHooks[target] then",
     "visible ~= false then return false end\n    if true then", "a settings pass hooked a show twice"),
    ("no-show-repaint", api, "    if state and state.stale then Registry.RefreshTarget(target) end", "",
     "a stale options surface missed its show"),
    ("disabled-repaints", api, "    local state = entry.applied and Registry.surfaces[target]",
     "    local state = Registry.surfaces[target]", "a released or disabled surface repainted at its show"),
    ("stale-kept", registry, "        state.stale = nil\n        NS.Safety.Dispatch", "        NS.Safety.Dispatch",
     "a stale options surface repainted twice"),
    ("register-keeps-stale", registry, "    -- Every caller paints the surface right after this.\n    state.stale = nil\n", "",
     "a stale surface painted twice at its show"),
]
for name, relative, old, new, expected in cases:
    source = (root / relative).read_text(encoding="utf-8")
    assert source.count(old) == 1, f"{name}: mutation anchor changed"
    with tempfile.TemporaryDirectory(prefix="suite-s3-") as directory:
        target = Path(directory) / relative
        target.parent.mkdir(parents=True)
        target.write_text(source.replace(old, new, 1), encoding="utf-8")
        env = dict(os.environ, SUITE_S3_OVERLAY=directory)
        result = subprocess.run([lua, str(contract), str(root)], cwd=root, env=env,
                                capture_output=True, text=True, errors="replace")
        output = result.stdout + result.stderr
        assert result.returncode and expected in output, f"{name}: expected causal failure {expected!r}\n{output}"
        print(f"rejected {name}: {expected}")
print(f"S3 hidden options: {len(cases)} causal mutations rejected")
