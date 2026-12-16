-- The view onto a picked part (Menu/PreviewToolbar.lua FocusPart, MSUF 8.0's editors) on one editor page, run by
-- suite_editor_shell_contract.lua with the page open. VIEWS names every page whose preview has zoom tools and a pan;
-- such a page has adapter.Focus and a view, every other page has neither. On a listed page a list pick of a part
-- with a drawn element zooms in on it and the whole object's row goes back to Fit. The rule itself (centring, the
-- larger part, the same part again, a pick in the preview, Escape, combat, a zoom set by hand) is checked once on
-- the Minimap (suite_minimap_basics_view_contract.lua 4b).
local c = ...
local P, ui, mod, panel, Check, ID = c.P, c.ui, c.mod, c.panel, c.Check, c.ID

local function Hud()
    local page = P.HUDMenu.ui
    local shared = page and page.hudPreviews and page.hudPreviews[ID]
    return shared and shared.preview.view
end
-- Each getter takes the editor copy (ui); the pages that keep one module pointer read the copy it names.
local VIEWS = {
    minimap = function(copy) return copy.minimapPreview and copy.minimapPreview.state end,
    actionbars = function() return P.ActionBarsAdapter.preview.zoom end,
    bags = function() return P.BagsAdapter.preview.zoom end,
    chat = function() return P.ChatEditorPreview.Current().zoom end,
    dataTexts = function(copy) return copy.preview and copy.preview.view end,
    nameplates = function(copy) return copy.view end,
    objectives = Hud, announcements = Hud, questProgress = Hud, afkScreen = Hud,
}
local listed = VIEWS[ID] ~= nil
local view = listed and VIEWS[ID](ui) or nil
if not Check((mod.adapter.Focus ~= nil) == listed and (view ~= nil) == listed, ID .. ": the view onto a part is not wired as listed")
    or not view then
    return
end
-- The zoom the rule asks of the page's view (a page whose sample needs its runtime, Bags, paints nothing here).
local model, set, asked, zoomed = panel.model, view.Set, nil, nil
view.Set = function(zoom)
    asked = zoom
    return set(zoom)
end
model.SelectGlobal(ui)
-- A homes page's row is a home: its pick brings the part it focuses into view (EditorHomesList FocusPart). A homes
-- page where no home focuses a part drawn on its own (Data Bars: Places focuses the whole bar) keeps the whole
-- object at Fit on every pick.
local homes = P.EditorHomes.Of(mod)
local still = homes ~= nil
for _, row in ipairs(panel.rows) do
    if not zoomed and model.Inspect(ui, row.def, true) then
        local focus = homes and mod.inspector.Part(ui)
        local want = homes and (focus and focus.key) or not homes and row.def.key
        if want and view.part == want then zoomed = want end
        if view.part ~= nil then still = false end
    end
end
-- The AFK screen lists its whole screen alone.
Check(#panel.rows == 0 or zoomed and asked and asked ~= view.Fit()
    or not zoomed and still and (asked == nil or asked == view.Fit()), ID .. ": no list pick brought its part into view")
model.SelectGlobal(ui)
Check(view.part == nil and asked == nil, ID .. ": the whole object did not go back to Fit")
view.Set = set
-- (vii) picks the part again in each copy of the page after Maximize and Restore.
return VIEWS[ID], zoomed
