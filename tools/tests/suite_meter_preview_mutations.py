"""Reject broken interaction paths in memory, without changing the checkout.

Each case loads one file with a mutation and runs the contract that must catch it. Pass 3
(pattern v2 editor page): the accordion-era page cases targeted the deleted
suite_meter_preview_editor_contract.lua and code that no longer exists; they are replaced by
cases on the editor page (suite_damage_meter_preview_geometry_contract.lua: every click selects,
the live sample driver, samples, Shift + corner scale, value columns, combat) and on the runtime
sample (suite_meter_menu_preview_contract.lua: growth cadence, In a raid).
"""
import json
import os
from pathlib import Path
import subprocess
import sys

root = Path(sys.argv[1]).resolve().as_posix()
lua = os.environ.get("MSUF_LUA51", r"C:\Users\Marco\AppData\Local\Temp\msuf-lua51\portable\lua.exe")
CANVAS = "MSUF_Suite_Options/Menu/PreviewCanvas.lua"
PAGE = "MSUF_Suite_Options/Pages/DamageMeter/"
RUNTIME = "MSUF_Suite_DamageMeter/"
LIFECYCLE, GEOMETRY = "suite_preview_canvas_lifecycle_contract.lua", "suite_damage_meter_preview_geometry_contract.lua"
MENU, ICONS = "suite_meter_menu_preview_contract.lua", "suite_meter_icon_layout_contract.lua"
cases = [
    (CANVAS, 'if not ui.header:IsShown() or not ui.ctx.wrapper:IsShown() then return end', '',
     LIFECYCLE, "preview visibility lifecycle cases failed"),
    (CANVAS, 'ui.ctx.wrapper:HookScript("OnShow", Request)', '', LIFECYCLE, "preview visibility lifecycle cases failed"),
    (CANVAS, 'C_Timer.After(0, Replay)', '', LIFECYCLE, "preview visibility lifecycle cases failed"),
    (CANVAS, 'if queued then return end', '', LIFECYCLE, "preview visibility lifecycle cases failed"),
    (CANVAS, 'ui.refreshPreview = Request', 'ui.refreshPreview = Refresh', LIFECYCLE, "preview visibility lifecycle cases failed"),
    (CANVAS, 'if not ui.header:IsVisible() and not ui.ctx.wrapper:IsVisible() then return end', '',
     LIFECYCLE, "preview visibility lifecycle cases failed"),
    # The editor page (DamageMeterPreview*.lua).
    (PAGE + "DamageMeterPreviewEditor.lua", 'window = 0, header = 1, bars = 2', 'window = 0, header = 7, bars = 2',
     GEOMETRY, "the header surface can intercept an element hit"),
    (PAGE + "DamageMeterPreviewEditor.lua",
     '                E.Select(preview, handle)\n                if not moved', '                if not moved',
     GEOMETRY, "a click on the sessionToggle button did not select it"),
    (PAGE + "DamageMeterPreviewGeometry.lua", '    if not win.detailsSample then return true end\n', '',
     GEOMETRY, "the sample bars do not grow while the rows show"),
    (PAGE + "DamageMeterPreviewGeometry.lua", 'if not win or preview.screenMode then return false end',
     'if not win then return false end', GEOMETRY, "the motion driver runs in the Screen view"),
    (PAGE + "DamageMeterPreviewGeometry.lua",
     'if handle.metaId == "body" and Geometry.RaidHeight(preview) then axes, hKey = "x", nil end', '',
     GEOMETRY, "the raid window still resizes its height"),
    (PAGE + "DamageMeterPreviewGeometry.lua", 'if resize.scale and Shifted() then', 'if false then',
     GEOMETRY, "Shift did not turn the grips into the scale"),
    (PAGE + "DamageMeterPreviewGeometry.lua", 'local edges = resize.edges and Columns(handle)',
     'local edges = false and Columns(handle)', GEOMETRY, "the total column's edge grip did not write its width"),
    (PAGE + "DamageMeterPreviewProperties.lua",
     'if field == "height" and handle.metaId == "body" and geometry.RaidHeight(preview) then key = nil end', '',
     GEOMETRY, "the raid window shows a height field"),
    (PAGE + "DamageMeterPreviewNav.lua", 'buttons = "buttons", tooltip = "hover" }', 'buttons = "buttons" }',
     GEOMETRY, "tooltipScale did not select the hover tooltip"),
    (PAGE + "DamageMeterPreviewNav.lua", 'function A.OpenLayer(_, anchor)\n    local preview = Nav.preview\n',
     'function A.OpenLayer(_, anchor)\n    local preview = nil\n',
     GEOMETRY, "adapter.OpenLayer did not open the layer popup"),
    # The runtime sample (MSUF_Suite_DamageMeter/Preview.lua, Window.lua, Rows.lua).
    (RUNTIME + "Preview.lua", 'if not last or elapsed < last or elapsed - last >= (M.config.refreshRate or 1) then',
     'if true then', MENU, "the rows repainted faster than the Update interval"),
    (RUNTIME + "Preview.lua", 'win.sampleCount = win.previewRaid and min(40, win.capacity) or kind == "looks" and min(8, win.capacity) or #CLASS',
     'win.sampleCount = #CLASS', MENU, "In a raid did not draw the raid rows"),
    (RUNTIME + "Window.lua", 'local rows = (M.inRaid or win.previewRaid) and', 'local rows = M.inRaid and',
     MENU, "In a raid did not draw the raid rows"),
    (RUNTIME + "Rows.lua", "if holder:GetFrameLevel() ~= level then holder:SetFrameLevel(level) end", "",
     ICONS, "row border did not follow its bar slot"),
    (RUNTIME + "Rows.lua", 'row.track = S.CreateTexture(bar, nil, "BACKGROUND")',
     'row.track = S.CreateTexture(row, nil, "BACKGROUND")', ICONS, "bar track did not follow its selected draw plane"),
    (RUNTIME + "Rows.lua", 'list and c.iconOffsetX or 0, list and c.iconOffsetY or 0', '0, 0',
     ICONS, "class/spec icons did not share their position"),
    (RUNTIME + "Window.lua", 'local elementSize = c[kind .. "Size"] > 0 and c[kind .. "Size"] or size', 'local elementSize = size',
     MENU, "individual header size did not reach runtime"),
    (RUNTIME + "Window.lua", '+ c.buttonsOffsetX + c[kind .. "OffsetX"]', '+ c.buttonsOffsetX',
     MENU, "individual header offsets did not reach runtime"),
    (RUNTIME + "Window.lua", 'c.titleSize > 0 and c.titleSize or c.headerFontSize', 'c.headerFontSize',
     MENU, "individual header font size did not reach runtime: title"),
    (RUNTIME + "Window.lua", 'win.timer:SetPoint("RIGHT", win.header, "RIGHT",', 'win.timer:SetPoint("RIGHT", win.firstButton, "RIGHT",',
     MENU, "header text retains a sibling anchor chain"),
    (RUNTIME + "Rows.lua", 'value:SetPoint("RIGHT", bar, "RIGHT", -3 + vx, style.baseline + vy)',
     'value:SetPoint("RIGHT", bar, "RIGHT", -3, style.baseline)', MENU, "value offset did not reach native rows"),
]
for target, before, after, test, expected in cases:
    script = f'''
arg = {{ {json.dumps(root)}, "Mainline" }}
local original = loadfile
loadfile = function(path)
    if path:gsub("\\\\", "/"):sub(-{len(target)}) == {json.dumps(target)} then
        local file = assert(io.open(path, "rb"))
        local source = file:read("*a"):gsub("\\r\\n", "\\n"); file:close()
        local a, z = assert(source:find({json.dumps(before)}, 1, true))
        return assert(loadstring(source:sub(1, a - 1) .. {json.dumps(after)} .. source:sub(z + 1), "@" .. path))
    end
    return original(path)
end
assert(original(arg[1] .. "/tools/tests/{test}"))()
'''
    run = subprocess.run([lua, "-"], input=script, cwd=root, capture_output=True, text=True, errors="replace")
    assert run.returncode and expected in run.stderr, f"{target} ({before}): unexpected mutation result\n{run.stderr[-1500:]}"
print(f"Meter preview: {len(cases)} interaction/runtime regressions rejected without modifying source")
