"""Source contracts for the page layouts that the headless menu cannot paint."""
from pathlib import Path

root = Path(__file__).resolve().parents[2]
pages = root / "MSUF_Suite_Options" / "Pages"
checks = {
    "../Menu/ElementList": ["PlaceSubtitle(row, space, width)", "or row.sub and -3"],
    "../Menu/EditorHomesList": ["local wrap = rowWidth >= 190", "font:SetWordWrap(wrap)", "kind = def.home.sharedScope", 'return Tr("Shared")'],
    "ActionBars/ActionBarsHomesData": ['"highlights", sharedScope = "all"', '"usable", sharedScope = "all"'],
    "ActionBars/ActionBarsAdapter": ['cooldownText = "cooldownNumbers", flyouts = "flyoutArrow"',
                                    'return -2 * (TILE_H + TILE_GAP)', 'scope == "all" or part.key ~= "actionBar"'],
    "ActionBars/ActionBars": ['rows:CreateRadio', '{ "Button size", "Size" }'],
    "ActionBars/ActionBarsRegistryData": ['"*Buttons", B12, "bar_layout", number = true',
                                         '"*Spacing", B12, "bar_layout", number = true'],
    "ActionBars/ActionBarsPreviewEditor": ["ui.snap = P.PreviewSnap.Button", 'or not ui.selectedHandle then ui.selectedHandle = "canvas"'],
    "ActionBars/ActionBarsPreviewMotion": ["or ui.sampleState ~= nil", "not ui.explicitDefault"],
    "CooldownManager/CooldownManagerLooks": ['"Bars on my screen", compact = true'],
    "CooldownManager/CooldownManagerPreview": ["line:SetShown(Page.note"],
    "CooldownManager/CooldownManagerColumn": ["ui.status:Hide()", "ui.snap:GetWidth()"],
    "BuffReminders/BuffReminders": ['switch = { page = PAGE, shown = function() return CurrentTab() == "reminders" end', "ui.preview:Select(ui.inspectedKey)\n        ui:Layout()",
                                    "menu:CreateButton(Tr(action[1])"],
    "BuffReminders/BuffRemindersPreview": ["view.snap = P.PreviewSnap.Button", "view.zoom:Scale(", "viewport:SetClipsChildren(false)",
                                           "label:SetText(P.ReminderEditor.Identity("],
    "BuffReminders/BuffRemindersTiles": ['part.key ~= "demonChoiceWarning"', "table.remove(order, index)", 'mod.nav.Reveal("remindBeforeMinutes")'],
    "DamageMeter/DamageMeterLooks": ['"1.42M"', 'win.timer:SetText("2:34")', "pairs(win.buttons) do button:Hide()"],
    "../../MSUF_Suite_DamageMeter/Preview": ['kind == "looks" and min(8, win.capacity)'],
    "DataTexts/DataTextsShell": ['Tr("%d on"):format(enabled)'],
    "DataTexts/DataTextsLooks": ['if def.home.key ~= "places"', "Registry.PlaceListed(bar, slot)"],
    "DataTexts/DataTextsPlaces": ['local short = { bags = "Bags", guild ='],
    "DataTexts/DataTextsShellFields": ['{ "Width", "X", "Y" }'],
    "DataTexts/DataTextsHomesData": [f'"{key}", sharedScope = "allBars"' for key in
                                    ("background", "border", "accent", "separators", "text", "labels", "icons")],
    "Minimap/MinimapLooks": ["T.ApplyBackdrop(tag", "item.grid:CreateTexture", "ui.tools.motion:Refresh()", "P.PreviewSnap.Button(ui.body)"],
    "Minimap/MinimapPreviewPaint": ['ui.looks and key == "drawer"', "if ui.looks then single = nil"],
    "Minimap/MinimapPreview": ["ui.fitWidth * 0.62"],
    "Minimap/MinimapHomesData": ['switch = "artwork"'],
    "Minimap/Minimap": ['label = "Reset Minimap"', 'P.Confirm("minimap-reset"'],
    "Appearance/SkinningLooks": ['record.kind == "close"', 'fixed = true, title = "Change the style myself"',
                                 'preview.ReplayWindow', "P.PreviewSnap.Button(preview.column)"],
    "Appearance/SkinningPreviewGrips": ["and not preview.showMerchant end"],
}

missing = []
for name, fragments in checks.items():
    source = (pages / (name + ".lua")).read_text(encoding="utf-8")
    missing.extend((name, fragment) for fragment in fragments if fragment not in source)
assert not missing, missing
