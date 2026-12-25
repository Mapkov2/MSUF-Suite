"""Causal regressions for explicitly registered menu boundaries and native reuse."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(sys.argv[1]).resolve()
LUA = os.environ.get("MSUF_LUA51", r"C:\Users\Marco\AppData\Local\Temp\msuf-lua51\portable\lua.exe")
TEST = ROOT / "tools/tests/suite_skin_menu_coverage_contract.lua"
CASES = (
    ("refresh before explicit adoption", "Rendering/MenuMotion.lua", '    Observe(state, state.root)\n',
     '    state.observed[state.root] = true\n', "profile discovery failed to bind the visible prepared window"),
    ("first catalog opening", "Rendering/MenuMotion.lua", '    state.rootHidden = nil\n',
     '', "cold-prepared window stayed dormant after its first catalog paint"),
    ("owner handoff", "Rendering/MenuMotion.lua", 'state.owner, state.cacheOwner = next(state.owners), nil',
     '-- stale owner retained', 'menu retained released latest owner'),
    ("nested content exclusion", "Rendering/ContentMotion.lua",
     'if blocked then return false end',
     '-- active ancestor ignored', 'child faded under active ancestor'),
    ("shared list boundary", "Rendering/ContentMotion.lua",
     'Descendant(active.target, frame, parent)', 'Descendant(active.target, frame)',
     'sibling fades climbed past the shared list'),
    ("nested row opening", "Rendering/ContentMotion.lua",
     'watch.opening = Content.DeferToOpening(frame, RowOpeningFinished)',
     'watch.opening = nil', 'covered row started a disposable fade'),
    ("row owner release", "Rendering/ContentMotion.lua",
     'if watch.opening then CancelRowOpening(watch, frame) end\n    return next(watch.pending)',
     'return next(watch.pending)', 'released row replayed under a new owner'),
    ("foreign content owner", "Rendering/ContentMotion.lua",
     'if record and record.owner ~= nil and record.owner ~= owner then return false end',
     '-- foreign ownership ignored', "refused foreign owner stopped another owner's descendant"),
    ("window opening setting", "Rendering/ContentMotion.lua", 'if window then return Motion.WindowEnabled() end',
     '-- window setting ignored', 'window Off also affected menus or let the window fade'),
    ("window body opening", "Rendering/ContentMotion.lua",
     'return not IsWindowWatch(Content.watchers[source])',
     'return true', 'window Off let its body fade on inherited show'),
    ("window release scope", "Rendering/MenuMotion.lua", 'Content.Watch(state.root, owner, state.owners[owner] == "window")',
     'Content.Watch(state.root, owner)', "targeted release lost a shared window or another window's transition owner"),
    ("pooled list boundary", "Rendering/MenuMotion.lua",
     'if leaf then\n',
     'if false then\n', 'pooled row was scanned for full-menu rediscovery'),
    ("modern ScrollFrame delegation", "Rendering/LegacyScrollMotion.lua",
     'if not renderOnly and Safety.HasMethod(bar, "CanInterpolateScroll") then',
     'if false then', 'native modern ScrollFrame controller was smoothed twice'),
    ("legacy thumb drag", "Rendering/LegacyScrollMotion.lua",
     'if Safety.CanCreateRegions(bar) and Safety.Read(bar, "IsMouseOver") == true then',
     'if false then', 'legacy thumb drag retained smoothing'),
    ("legacy bar mouse handler", "Rendering/LegacyScrollMotion.lua",
     'Safety.HookScript(bar, "OnHide", BarHidden)',
     'Safety.HookScript(bar, "OnHide", BarHidden) bar:HookScript("OnMouseUp", BarHidden)',
     "legacy bar got a mouse handler Forever's SmartNavigation reads"),
    ("legacy hidden press watch", "Rendering/LegacyScrollMotion.lua",
     'if available then', 'if true then',
     'hiding the last legacy bar kept watching every mouse press'),
    ("legacy combat press watch", "Rendering/LegacyScrollMotion.lua",
     'StopAll(true) Watch()', 'StopAll(true)', 'unsafe legacy bar kept watching every mouse press'),
    ("legacy hidden history", "Rendering/LegacyScrollMotion.lua",
     'for state in pairs(Legacy.active) do', 'for _, state in pairs(Legacy.states) do',
     'combat touched historical hidden legacy scrolls'),
    ("legacy finished lifecycle", "Rendering/LegacyScrollMotion.lua",
     'if group.owner.current and group.owner.current.group == group then Legacy.active[group.owner] = nil end',
     '-- completed animation left active', 'completed legacy animation retained active combat work'),
    ("legacy released press watch", "Rendering/LegacyScrollMotion.lua",
     '        if not Owned(bar) then shownBars[bar] = nil end\n', '',
     'a released legacy owner kept watching every mouse press'),
    ("legacy drag release", "Rendering/LegacyScrollMotion.lua",
     'events:UnregisterEvent("GLOBAL_MOUSE_UP")',
     '-- release watch left registered', 'legacy drag kept watching after the mouse release'),
    ("Ace root classification", "Adapters/AddonMenus.lua",
     'state.root = state.root or force == true or roots[Safety.Field(widget, "type")] == true',
     'state.root = true', 'ordinary Ace widget was styled as an independent window'),
    ("Ace in-place upgrade", "Adapters/AddonMenus.lua",
     'if hooks[key] == method then return end',
     'if hooks[key] ~= nil then return end', 'in-place Ace upgrade lost menu observers'),
    ("Ace child pool owner", "Adapters/AddonMenus.lua",
     'NS.ContentMotion.Unwatch(state.contentOwner, Safety.Field(widget, "content"))',
     '-- pooled child retains stale content owner', 'pooled Ace TabGroup cannot fade under a different config root'),
    ("Ace master disable", "Adapters/AddonMenus.lua",
     'if not Enabled() then Release(state) return end',
     'if not Enabled() then return end', 'master disable retained external menu skins'),
)


def run(environment):
    return subprocess.run([LUA, str(TEST), str(ROOT), "Mainline"], cwd=ROOT,
                          env=environment, capture_output=True, text=True)


baseline = run(dict(os.environ))
assert baseline.returncode == 0, baseline.stdout + baseline.stderr
for name, path, old, new, expected in CASES:
    source = (ROOT / "MSUF_Suite_Skin" / path).read_text(encoding="utf-8")
    assert source.count(old) == 1, (name, source.count(old))
    with tempfile.TemporaryDirectory(prefix="suite-menu-coverage-") as temporary:
        target = Path(temporary) / path
        target.parent.mkdir(parents=True)
        target.write_text(source.replace(old, new, 1), encoding="utf-8")
        result = run(dict(os.environ, SUITE_TRANSITION_OVERRIDE_ROOT=temporary))
        output = result.stdout + result.stderr
        assert result.returncode != 0 and expected in output, name + ": " + output
    print("ok   " + name)
print(f"Suite menu coverage mutations: {len(CASES)} causal regressions detected")
