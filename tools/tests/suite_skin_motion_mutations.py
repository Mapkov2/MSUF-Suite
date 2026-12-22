"""The lifecycle contract must fail when each reviewed defect is restored."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(sys.argv[1]).resolve()
LUA = os.environ.get("MSUF_LUA51", r"C:\Users\Marco\AppData\Local\Temp\msuf-lua51\portable\lua.exe")
CONTRACT = ROOT / "tools/tests/suite_skin_motion_contract.lua"
CASES = [
    ("friends-native-tint", "Rendering/TabMotion.lua",
     'hooksecurefunc(region, "SetVertexColor", NativeTint)', '-- no late tint observer',
     "late Friends art visible before click: Left"),
    ("friends-native-opacity", "Rendering/TabMotion.lua",
     'hooksecurefunc(region, "SetAlpha", NativeOpacity)', '-- no late opacity observer',
     "late Friends art visible before click: Middle"),
    ("passive-tooltip-hover", "Rendering/SurfaceMotion.lua",
     'if control or Safety.Read(target, "IsMouseMotionEnabled") == true then HookAll(target, hoverHooks) end',
     'HookAll(target, hoverHooks)', "passive tooltip became a mouse target"),
    ("idle-driver", "Rendering/Motion.lua", 'clock:SetScript("OnUpdate", nil)',
     '-- driver wrongly left attached', "hover leave retained a driver"),
    ("combat-pressed", "Rendering/Motion.lua",
     'for record in pairs(Motion.engaged) do StopUnsafe(record) end',
     '-- settled gestures wrongly left pressed', "combat left an idle pressed control stuck"),
    ("disabled-hover", "Rendering/SurfaceMotion.lua",
     'return not Safety.HasMethod(target, "IsEnabled") or Safety.Read(target, "IsEnabled") == true',
     'return true', "disabled tooltip hover restarted motion"),
    ("native-disable-hook", "Rendering/SurfaceMotion.lua",
     'OnHide = Hide,', 'OnHide = Hide, OnDisable = Hide,',
     "secret enabled state met an add-on script"),
    ("native-glyph-disable-hook", "Rendering/GlyphMotion.lua",
     'OnHide = GlyphMotion.Stop, OnClick = Click', 'OnHide = GlyphMotion.Stop, OnDisable = GlyphMotion.Stop, OnClick = Click',
     "secret enabled state met an add-on script"),
    ("late-visible-adoption", "Rendering/SurfaceMotion.lua",
     '    Paint(record)\nend\nNS.Surface.SetMotionProvider',
     '    Paint(record)\n    if record.window then Show(state.target) end\nend\nNS.Surface.SetMotionProvider',
     "late visible-window adoption restarted a fade without OnShow"),
    ("window-press-hooks", "Rendering/SurfaceMotion.lua",
     'if control then HookAll(target, pressHooks) end', 'HookAll(target, pressHooks)',
     "frame got a press hook Forever's SmartNavigation reads"),
    ("single-opening-alpha", "Rendering/SurfaceMotion.lua",
     'Motion.Set(record, 7, 1, completeFade and 1 or 0)', 'Motion.Set(record, 7, 1, 0)',
     "native opening multiplied root and surface alpha fades"),
    ("content-retarget-opacity", "Rendering/ContentMotion.lua",
     'record.alpha:SetFromAlpha(from)', 'record.alpha:SetFromAlpha(0)',
     "content-ready retarget flashed back to transparent"),
    ("repaint-reveal-alpha", "Rendering/SurfaceMotion.lua",
     'record.paintedFillAlpha = Safety.Read(state.fill, "GetAlpha")',
     'record.paintedFillAlpha = Safety.Read(state.fill, "GetAlpha")\n        record.fillAlpha = record.paintedFillAlpha',
     "material repaint compounded reveal opacity"),
    ("repaint-highlight-alpha", "Rendering/SurfaceMotion.lua",
     'and 0 or state.highlightAlpha', 'and 0 or tonumber(Safety.Read(state.highlight, "GetAlpha")) or 1',
     "off did not restore native static hover"),
    ("stale-highlight-alpha", "Rendering/Surface.lua",
     'state.highlightAlpha = hover[4] * hoverScale', 'state.highlightAlpha = state.highlightAlpha or hover[4] * hoverScale',
     "material repaint lost static highlight opacity"),
    ("native-update-order", "Rendering/SurfaceMotion.lua", 'Travel(group.selected, record)',
     '-- native new-before-old updates wrongly ignored', "new-before-old selection skipped travel"),
    ("current-position", "Rendering/SurfaceMotion.lua", '(previous.carryX or 0) * ratio',
     '0', "rapid selection jumped"),
    ("static-hover", "Rendering/SurfaceMotion.lua",
     'if state.kind ~= "button" then NS.Surface.RefreshInteractiveHover(state, state.geometry) end',
     '-- static hover wrongly left transparent', "turning off motion erased ordinary standalone hover"),
    ("host-duplicate", "Core/PublicAPI.lua", 'if spec.motion == nil then spec.motion = false end',
     '-- host motion default removed', "host shell received duplicate open motion"),
    ("content-release", "Core/PublicAPIMethods.lua", 'local content = PublicAPI.StopContent(ContentOwner(scope, target), target)',
     'local content = false', "content-only target release was asymmetric"),
    ("content-pending", "Rendering/ContentMotion.lua", 'if Content.active[record] then record.group:Stop() end\n    record.token = nil',
     'record.token = nil', "pending results kept fading"),
    ("content-dedup", "Rendering/ContentMotion.lua", 'local unchanged = record and record.token == token',
     'local unchanged = false', "duplicate completed paint restarted fade"),
    ("opening-cover", "Rendering/ContentMotion.lua",
     'if cover and not NS.IsCombatLocked() and Safety.Dispatch(cover, frame) == true then',
     'if false then', "a covered opening still faded the window"),
    ("opening-cover-combat", "Rendering/ContentMotion.lua",
     'if cover and not NS.IsCombatLocked() and Safety.Dispatch(cover, frame) == true then',
     'if cover and Safety.Dispatch(cover, frame) == true then', "the opening cover ran in combat"),
    ("palette-retarget", "Rendering/Motion.lua", 'if not (preservePalette and record.palette) then',
     'if true then', "rapid palette retarget lost the displayed color"),
    ("descendant-owner", "Core/PublicAPIMethods.lua",
     'if entry and entry.menu then return entry.owner end',
     'if false then return entry.owner end', "descendant signal and watcher used different owners"),
    ("host-palette-policy", "Rendering/PaletteMotion.lua",
     ' or state.spec.paletteMotion == true and Motion.Enabled()',
     '', "host palette motion duplicated host gestures"),
    ("palette-picker", "Rendering/PaletteMotion.lua", 'record.epoch ~= Palette.epoch and ',
     '',  "direct color-picker edit retained palette interpolation"),
]


def run(env):
    return subprocess.run([LUA, str(CONTRACT), str(ROOT), "Mainline"], cwd=ROOT,
                          env=env, capture_output=True, text=True, errors="replace")


baseline = run(dict(os.environ))
assert baseline.returncode == 0, baseline.stdout + baseline.stderr
with tempfile.TemporaryDirectory(prefix="suite-motion-red-") as temporary:
    scratch = Path(temporary).resolve()
    assert scratch.parent == Path(tempfile.gettempdir()).resolve()
    for name, file, before, after, expected in CASES:
        original = (ROOT / "MSUF_Suite_Skin" / file).read_text(encoding="utf-8")
        assert original.count(before) == 1, name + ": mutation anchor changed"
        override = scratch / name
        target = override / file
        target.parent.mkdir(parents=True)
        target.write_text(original.replace(before, after), encoding="utf-8")
        env = dict(os.environ, SUITE_MOTION_OVERRIDE_ROOT=str(override))
        result = run(env)
        output = result.stdout + result.stderr
        assert result.returncode != 0 and expected in output, name + ": " + output
print("Suite skin motion: %d red-without-fix cases passed" % len(CASES))
