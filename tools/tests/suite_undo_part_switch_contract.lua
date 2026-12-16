-- The switch can delegate to another part or to a module-specific batch.
local root = assert(arg[1]):gsub("\\", "/")
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
local M, P = F.M, F.P
for id, part in pairs({ bags = "freeSlots", nameplates = "plate" }) do
    assert(M.SelectPage("suite_" .. id))
    local panel = P.EditorRegistry.Modules()[id].nav.ui.elementPanel
    local found
    for _, def in ipairs(panel.model.LIST) do
        if def.key == part then found = def break end
    end
    assert(found and M.SyncExternalHistoryState())
    local _, before = panel.model.Presence(panel.ui, found)
    local steps = #M.historyUndo
    assert(P.ElementList.TogglePresence(panel, found) and #M.historyUndo == steps + 1)
    local entry = M.historyUndo[#M.historyUndo]
    local shown = M.historyControls.label and M.historyControls.label:GetText() or entry.label
    assert(shown:find(P.Tr(found.label), 1, true), found.label .. " was recorded as " .. shown)
    assert(select(2, panel.model.Presence(panel.ui, found)) ~= before)
    assert(M.Undo() and select(2, panel.model.Presence(panel.ui, found)) == before)
end
