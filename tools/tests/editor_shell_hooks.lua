-- The editor shell's pass-4 hooks, checked on one module page (loaded by
-- suite_editor_shell_contract.lua, which passes its context):
--   (i) part labels: adapter.PartLabel names a part in the parts list, the
--       breadcrumb and the page search results, read again on every paint;
--   (j) action chips: adapter.Actions draws chips left of the shared ones,
--       a click acts once, a disabled one does nothing, a write repaints them;
--   (k) host colors (registry flag color): no row, the hit lands on the :::;
--       registry topBar: the hit lands on that top-bar widget;
--   (l) scopes: a scope switch drops a picked part the new scope lacks; a part
--       selected without a scope opens on a scope that holds it;
--   (m) a list click, a breadcrumb, a page search hit and a scope switch
--       select the part's element in the preview (adapter.Select with show);
--   (n) search landing: a hit with no control (preview-edited, host color,
--       host key without a control) lands on what the navigation reveals;
--   (p) colors that wait for the Custom style: the ::: note and the chip;
--   (o) two-way selection (owner, 2026-12-01): a click on any preview element
--       opens its part in the inspector and the parts list; a click on a part
--       in the list selects its element in the preview (SYNC: per page).
-- (o) The preview side of each editor page, as its own contracts drive it: the elements drawn now
-- ({ part = key or nil when the page keeps the mapping private, click = fn }) and the part of the
-- element the preview has selected (nil: none). One entry per page; the HUD tabs share theirs.
local SYNC = {}
local function Clicked(frame, mw)
    for _, script in ipairs({ "OnMouseDown", "OnMouseUp", "OnClick" }) do
        local run = frame:GetScript(script)
        if run then run(frame, "LeftButton") end
    end
    if mw then mw:RunTimers(50) end
end
SYNC.nameplates = {
    elements = function(ui, P)
        local list = {}
        for _, h in ipairs(ui.handles or {}) do
            local def = h:IsVisible() and ui:CanMoveHandle(h) and P.NameplatesElements.ForHandle(h)
            if def then list[#list + 1] = { part = def.key, click = function() h:GetScript("OnClick")(h, "LeftButton") end } end
        end
        return list
    end,
    selected = function(ui, P)
        local h = ui.body._selectedHandle
        local def = h and P.NameplatesElements.ForHandle(h)
        return def and def.key
    end,
}
SYNC.minimap = {
    elements = function(ui, P)
        local list, pv = {}, ui.minimapPreview
        for _, h in ipairs(pv and pv.handles or {}) do
            local part = h:IsVisible() and h:IsMouseEnabled() and P.MinimapAdapter.PartOfHandle(h.previewKey)
            if part then list[#list + 1] = { part = part, click = function() h:GetScript("OnClick")(h, "LeftButton") end } end
        end
        return list
    end,
    selected = function(ui, P)
        local h = ui.minimapPreview and ui.minimapPreview.body._selectedHandle
        return h and P.MinimapAdapter.PartOfHandle(h.previewKey)
    end,
}
local function MeterPart(P, meta)
    if meta and meta.window and not P.DamageMeterWindow.OwnTab() then return P.EditorRegistry.Module("damageMeter").spec.global end
    return meta and meta.part
end
SYNC.damageMeter = {
    elements = function(ui, P, mw)
        local list, pv = {}, ui.preview and ui.preview.meter
        -- This world fires no OnShow: the page's watcher would paint the sample in the game.
        -- Without the meter's runtime (this world) the page draws no window sample: its own
        -- contract (suite_damage_meter_preview_geometry_contract) runs this check on its sample.
        if not (pv and pv.win) then return nil end
        for _, h in ipairs(pv and pv.handles or {}) do
            local meta = P.DamageMeterPreviewMeta.HANDLES[h.metaId or ""]
            if meta and h:IsVisible() and not h.openSample then
                list[#list + 1] = { part = MeterPart(P, meta), click = function() Clicked(h, mw) end }
            end
        end
        return list
    end,
    selected = function(ui, P)
        local pv = ui.preview and ui.preview.meter
        local h = pv and pv.viewport._selectedHandle
        local meta = h and P.DamageMeterPreviewMeta.HANDLES[h.metaId or ""]
        if pv and pv.picked and pv.picked.handle == h then return pv.picked.part end
        return MeterPart(P, meta)
    end,
}
SYNC.chat = {
    elements = function(ui, P, mw)
        local list, chat = {}, ui.preview and ui.preview.chat
        for _, h in ipairs(chat and chat.handles or {}) do
            local meta = P.ChatPreviewMeta.handles[P.ChatEditorPreview.HandleId(h) or ""]
            if meta and h:IsVisible() and h.hitVisible ~= false then
                list[#list + 1] = { part = meta.part, click = function() Clicked(h, mw) end }
            end
        end
        return list
    end,
    selected = function(_, P, mod)
        local chat = P.ChatEditorPreview.Current()
        return chat and chat.viewport._selectedHandle and (mod.adapter.CurrentPart())
    end,
}
-- A click on an element whose part the tab lacks opens the tab's whole row (SkinningEditor ClickTarget).
SYNC.skinning = {
    elements = function(ui, P, _, mod)
        local list, pv = {}, ui.skinPreview
        for id, frame in pairs(pv and pv.handles or {}) do
            local meta, link = P.SkinningPreviewMeta.handles[id], pv.links[frame]
            -- A click opens the element's own part, on its tab (the addon window: the addon shown).
            if meta and link and frame:IsVisible() then
                list[#list + 1] = { part = id == "addonLook" and pv.stagePart or meta.part, click = link }
            end
        end
        return list
    end,
    selected = function(ui, P, mod)
        local pv = ui.skinPreview
        local meta = pv and pv.selected and P.SkinningPreviewMeta.handles[pv.selected]
        return meta and meta.part or mod.spec.global
    end,
}
SYNC.actionbars = {
    elements = function(ui, P)
        local list, pv = {}, ui.preview and ui.preview.ui
        for id, info in pairs(pv and P.ActionBarsPreviewMeta.handles or {}) do
            local region = P.ActionBarPreview.Region(pv, id)
            if region and region:IsVisible() and id ~= "canvas" then
                list[#list + 1] = { part = info.part, click = function() pv.onSelect(id) end }
            end
        end
        return list
    end,
    selected = function(ui, P)
        local pv = ui.preview and ui.preview.ui
        local info = pv and pv.selectedHandle and P.ActionBarsPreviewMeta.handles[pv.selectedHandle]
        return info and info.part
    end,
}
SYNC.dataTexts = {
    elements = function(ui)
        local list, pv = {}, ui.preview
        for index, slot in ipairs(pv and pv.slots or {}) do
            if slot:IsVisible() then
                list[#list + 1] = { part = "place" .. index, click = function() slot:GetScript("OnClick")(slot) end }
            end
        end
        return list
    end,
    selected = function(ui)
        local pv = ui.preview
        local target = pv and pv.selection and pv.selection._suitePreviewTarget
        for index, slot in ipairs(pv and pv.slots or {}) do
            if target == slot then return "place" .. index end
        end
        return target and (ui.inspectedKey or "bar")
    end,
}
-- Bags: the sample's buttons named by a plain handle path (BagsPreviewMeta: "search", "freeJump", ...).
SYNC.bags = {
    elements = function(ui, P, mw)
        local list, view = {}, ui.preview
        local sample = view and view.preview
        for _, handle in pairs(sample and P.BagsPreviewMeta.handles or {}) do
            -- A handle with a hit region of its own (the border's bands) is clicked there, not on its frame.
            local frame = not handle.hit and handle.frame:match("^%a+$") and sample[handle.frame]
            if type(frame) == "table" and frame.IsVisible and frame:IsVisible() and frame:GetScript("OnClick") then
                list[#list + 1] = { part = handle.part, click = function() Clicked(frame, mw) end }
            end
        end
        return list
    end,
    selected = function(ui) return ui.preview and ui.preview.selectedPart end,
}
SYNC.tooltipAppearance = {
    elements = function(ui, _, mw)
        local list, pv = {}, ui.preview and ui.preview.preview
        -- Without the skin's item tooltip card (this world) the page builds no preview.
        if not pv then return nil end
        for _, h in ipairs(pv.kit and pv.kit.list or {}) do
            if h:IsVisible() and h:IsMouseEnabled() and h ~= pv.anchorSurface then
                list[#list + 1] = { click = function() pv.kit:Release() Clicked(h, mw) end }
            end
        end
        return list
    end,
    selected = function(_, _, mod) return (mod.adapter.CurrentPart()) end,
}
-- The HUD tabs: each tab's sample (or indicator) keeps its clickable buttons in geo.buttons.
local function HudGeo(P, mod)
    local page = P.HUDMenu and P.HUDMenu.ui
    local shared = page and page.hudPreviews and page.hudPreviews[mod.id]
    local indicator = page and page.indicatorPreviews and page.indicatorPreviews[mod.id]
    return shared and shared.preview.geo or indicator and indicator.geo
end
local HUD = {
    elements = function(_, P, mw, mod)
        local list, geo = {}, HudGeo(P, mod)
        for _, button in pairs(geo and geo.buttons or {}) do
            if button:IsShown() and button.entry and button:GetScript("OnClick") then
                list[#list + 1] = { part = button.entry.part, click = function() Clicked(button, mw) end }
            end
        end
        -- An indicator whose runtime this world lacks draws nothing (its own contract has the runtime).
        if #list == 0 then return nil end
        return list
    end,
    selected = function(_, P, mod)
        local geo = HudGeo(P, mod)
        local button = geo and geo.selected and geo.buttons[geo.selected]
        return button and button.entry and button.entry.part
    end,
}
for _, id in ipairs({ "objectives", "announcements", "questProgress", "afkScreen", "xpBar", "skyriding" }) do
    SYNC[id] = HUD
end

-- Both directions on every scope; nil when the page draws no sample in this world.
local function SyncCheck(t, sync)
    local mod, ui, Nav, Registry, P, mw, Check = t.mod, t.ui, t.Nav, t.Registry, t.P, t.mw, t.Check
    local model, picked, shown, others = ui.elementPanel.model, 0, 0, false
    local function Selected() return sync.selected(ui, P, mod) end
    for _, scope in ipairs(t.scopes) do
        t.SetScope(scope)
        -- (a) a click on a preview element opens its part in the inspector and the list.
        local elements, owners = sync.elements(ui, P, mw, mod), {}
        if not elements then return nil end
        for _, element in ipairs(elements) do
            if element.part then owners[element.part], others = true, others or element.part ~= t.global.key end
            element.click()
            mw:RunTimers(50)
            local selected, _, current = Selected(), nil, nil
            _, current = Nav.Current()
            local row = model.Current(ui)
            local part = selected and Registry.Part(selected)
            local owner = part and (part.checklistParent or part)
            local marked = part and (not part.checklistParent or ui.checklistItem == part)
            -- A homes page marks the row of the part's home (Menu/EditorHomesList.lua) in the list.
            local homes = P.EditorHomes.Of(mod)
            local listed = homes and row ~= nil and row.home == homes.HomeOf(owner)
                or not homes and (row == nil and owner == t.global or row ~= nil and row.key == owner.key)
            local ok = owner and current == owner.key and marked and (element.part == nil or element.part == selected) and listed
            if Check(ok, ("(o) %s: a click on the %s element opened %s (preview %s, list %s)"):format(scope,
                tostring(element.part), tostring(current), tostring(selected), tostring(row and row.key))) then
                picked = picked + 1
            end
        end
        -- (b) a click on a part in the list selects its element in the preview. A homes page: a click on a home's row
        -- selects the part the click focuses (EditorHomesList FocusPart).
        local homes = P.EditorHomes.Of(mod)
        for _, row in ipairs(homes and ui.elementPanel.rows or {}) do
            local home = not row.def.dim and row.def.home
            if home and row:IsShown() then
                t.Click(row)
                mw:RunTimers(50)
                local part = P.EditorHomesList.FocusPart(mod, ui, home)
                local drawn = false
                for _, element in ipairs(sync.elements(ui, P, mw, mod) or {}) do drawn = drawn or part and element.part == part.key end
                if part and part ~= t.global and (drawn or owners[part.key]) then
                    shown = shown + 1
                    Check(Selected() == part.key, ("(o) %s: the list click on %s selected %s in the preview"):format(
                        scope, home.key, tostring(Selected())))
                end
            end
        end
        -- (b3) a list row's hover lifts the marks the inspector hid (EditorShell model.Hover), as a list pick does:
        -- an outline drawn while they were hidden shows once the row is entered.
        local column, surface, shell = ui.previewColumn, ui.preview and ui.preview.frame, model.parts or model
        if column and surface and mod.adapter.Hover and shell.Hover then
            local Interaction = P.PreviewInteraction
            Interaction.SetHighlightSuppressed(column, true)
            Interaction.Outline(surface, true)
            local edges = surface._suitePreviewSelectionEdges
            local hidden = edges ~= nil and edges.shown == false
            shell.Hover(ui, { key = "noSuchPart" }, true)
            shell.Hover(ui, { key = "noSuchPart" }, false)
            Check(hidden and edges.shown == true, ("(o) %s: a list row's hover left the preview's marks hidden"):format(scope))
            Interaction.Outline(surface, false)
        end
        -- (b2) the pointer over a home row with no switch part shows the part a click on it focuses, and leaving clears
        -- that part (EditorHomesList model.Hover passes it to the page's own list model, model.parts).
        local base, seen = model.parts, {}
        local hover = base and base.Hover
        if base then
            base.Hover = function(_, def, entering) seen[#seen + 1] = tostring(def.key) .. (entering and "+" or "-") end
        end
        for _, row in ipairs(base and homes and ui.elementPanel.rows or {}) do
            local def = row.def
            local home = row:IsShown() and not def.base and not def.dim and def.home
            local part = home and not home.sharedScope and P.EditorHomesList.FocusPart(mod, ui, home)
            if part then
                for i = #seen, 1, -1 do seen[i] = nil end
                model.Hover(ui, def, true)
                model.Hover(ui, def, false)
                Check(seen[1] == part.key .. "+" and seen[2] == part.key .. "-" and seen[3] == nil,
                    ("(o) %s: the pointer over %s showed %s"):format(scope, home.key, table.concat(seen, " ")))
            end
        end
        if base then base.Hover = hover end
        for _, part in ipairs(homes and {} or Registry.PartsFor(scope)) do
            local row = part ~= t.global and t.RowOf(part.key)
            if row and row:IsShown() then
                t.Click(row)
                mw:RunTimers(50)
                local drawn = false
                for _, element in ipairs(sync.elements(ui, P, mw, mod) or {}) do drawn = drawn or element.part == part.key end
                -- A part with an element of its own on this scope: the list click selects it (revealing it).
                if drawn or owners[part.key] then
                    shown = shown + 1
                    Check(Selected() == part.key, ("(o) %s: the list click on %s selected %s in the preview"):format(
                        scope, part.key, tostring(Selected())))
                end
            end
        end
    end
    return picked, shown, others
end

local Hooks = { SYNC = SYNC, SyncCheck = SyncCheck }
-- Exercise the shared inspector, chips and folds before AFK replaces the two
-- columns. Then attach the real preset editor and repeat navigation on it.
function Hooks.DeferAFK(P, mod, resolvers)
    local editor, page, shell, holder = P.AFKEditor
    local attach, header = editor.Attach, editor.Header
    editor.Attach = function(owner, ui) page, shell = owner, ui end
    editor.Header = function(_, bar) holder = bar end
    local ui = mod.nav.Ui(true)
    editor.Attach, editor.Header = attach, header
    assert(ui and ui == shell and page and holder, "AFK did not mount its own editor and header")
    return function()
        attach(page, ui)
        local ed = assert(ui.afkEditor)
        header(ed, holder)
        local choose = P.HUDMenu.Choose
        local resolve = assert(P.HM.GetMissingSectionResolver(page.ctx.entry))
        local target = assert(resolvers["MSUF_Suite.HUDOverflowAction"])
        local id, focus = target(mod.page, { settingKey = "msufsuite.afkScreen.layout" })
        assert(id == mod.page and focus.sectionId == "suite_hud_afkScreen_afk_shown", "AFK layout lost its section")
        choose(page, "all")
        assert(resolve(focus.sectionId) == ed.list and ed.list:IsVisible(), "AFK layout did not reach the preset tiles")
        choose(page, "all")
        assert(resolve("suite_hud_afkScreen_module") == ed.contents and ed.enabled:IsVisible(), "saved AFK link missed the editor")
        choose(page, "objectives")
        local search = P.EditorRegistry.Module("objectives").search.Api()
        local entry, found = assert(mod.search.EntryFor("layout"))
        for _, hit in ipairs(search.Query(entry.label).otherKinds) do
            if hit.hudModule == mod and hit.key == "layout" then found = hit end
        end
        assert(found and search.Open(found) and page.selected == mod.id, "HUD page search missed the AFK layout")
        local width, height = ui.body:GetWidth(), ui.body:GetHeight()
        for _, w in ipairs({ 1472, 1200, 1072, 996, 916, 900, 760, 612 }) do
            ui.body:SetSize(w, 624)
            ui:Layout()
            assert(not ui.elementPanel:IsShown() and not ui.inspector:IsShown(), "AFK showed a generic editor column")
            assert(ed.list:IsVisible() and ed.contents:IsVisible() and ed.style:IsVisible(), "AFK lost a column at " .. w)
            assert(ed.tiles[P.Get(mod.id, "layout")].stripe:IsVisible(), "AFK search did not show the selected preset")
        end
        ui.body:SetSize(width, height)
        ui:Layout()
    end
end

function Hooks.Run(t)
    local mod, ui, Nav, Registry, Rows, Inspector = t.mod, t.ui, t.Nav, t.Registry, t.Rows, t.Inspector
    local P, mw, Check, Click, SetScope, RowOf = t.P, t.mw, t.Check, t.Click, t.SetScope, t.RowOf
    local inspector, panel, scopes, global = ui.inspector, ui.elementPanel, t.scopes, t.global
    local homes = P.EditorHomes.Of(mod)
    local function Repaint()
        P.Refresh()
        mw:RunTimers(200)
    end

    -- (i) part labels
    do
        local scope = scopes[#scopes]
        SetScope(scope)
        local part
        for _, candidate in ipairs(Registry.PartsFor(scope)) do
            local row = candidate ~= global and RowOf(candidate.key)
            if not part and row and panel.model.Applies(ui, row.def) then part = candidate end
        end
        if part then
            local own, name = mod.adapter.PartLabel, "Renamed contract part"
            mod.adapter.PartLabel = function(candidate, kind)
                if candidate == part and kind == scope then return name end
                return own and own(candidate, kind)
            end
            P.ElementList.Layout(panel)
            local row = RowOf(part.key)
            local home = homes and homes.HomeOf(part)
            if home then
                -- A homes page names homes (their data labels) in the list and the column title: a renamed part
                -- keeps its home's name there; the page search below still names the part.
                Check(row.label == home.label and row.text:GetText() == home.label, "(i) a renamed part renamed its home's row")
                Nav.SelectPart(part.key, { kind = scope })
                Check(inspector.title:GetText() == home.label, "(i) the column title is not the home's name")
            else
                Check(row.label == name and row.text:GetText() == name, "(i) the parts list did not read adapter.PartLabel")
                Nav.SelectPart(part.key, { kind = scope })
                Check(inspector.title:GetText() == name, "(i) the breadcrumb did not read adapter.PartLabel")
            end
            local hit
            for _, found in ipairs(mod.search.Query(part.label, scope).parts) do
                if found.partKey == part.key then hit = found end
            end
            Check(hit == nil or hit.label == name and hit.path[#hit.path] == name, "(i) a page search result kept the old name")
            mod.adapter.PartLabel = own
            Repaint()
            Check(RowOf(part.key).label ~= name and inspector.title:GetText() ~= name, "(i) the old name did not come back")
        end
    end

    -- (j) action chips
    do
        local actions, clicked, enabled = mod.adapter.Actions, 0, true
        mod.adapter.Actions = function(part, scope)
            local list = actions and actions(part, scope) or {}
            if part ~= global then return list end
            local own = { { id = "contractAction", label = "Contract action", tooltip = { "Contract action", "A test." },
                click = function() clicked = clicked + 1 end, enabled = function() return enabled end } }
            for _, action in ipairs(list) do own[#own + 1] = action end
            return own
        end
        -- The first scope that has the global part (the CDM's spell list is on each bar, not on All bars).
        local actionScope = scopes[1]
        for _, scope in ipairs(scopes) do
            if Registry.HasScope(global.applies, scope) then actionScope = scope break end
        end
        SetScope(actionScope)
        Nav.SelectPart(global.key, { kind = actionScope })
        inspector.part = nil
        Inspector.Refresh(ui, true)
        local chip = inspector.actionChips and inspector.actionChips.contractAction
        if Check(chip and chip:IsShown(), "(j) adapter.Actions drew no chip") then
            local _, _, _, x = chip:GetPoint(1)
            for _, id in ipairs({ "colors", "outline", "layer" }) do
                local shared = inspector.chips[id]
                local _, _, _, sharedX = shared and shared:IsShown() and shared:GetPoint(1)
                Check(not sharedX or x < sharedX, "(j) an action chip is not left of the " .. id .. " chip")
            end
            Check(inspector.chipsWidth >= chip:GetWidth(), "(j) the chip line does not count the action chips")
            Click(chip)
            Check(clicked == 1, "(j) the action chip did not act")
            enabled = false
            Repaint()
            Click(chip)
            Check(clicked == 1 and chip:GetAlpha() < 0.5, "(j) a disabled action chip acted")
        end
        mod.adapter.Actions = actions
        Repaint()
        Check(not (chip and chip:IsShown()), "(j) a chip stayed after its action went")
    end

    -- (k) host colors and top-bar settings
    for _, scope in ipairs(scopes) do
        for _, part in ipairs(Registry.PartsFor(scope)) do
            for _, group in ipairs(Registry.GroupsFor(part, scope)) do
                for _, key in ipairs(Registry.SettingsFor(part, group, scope)) do
                    local record = Registry.Setting(key)
                    if record.color and not Registry.Dropped(key) then
                        Check(Registry.RowId(record, key, Rows.SuiteFont()) == nil, "(k) the host color has a row: " .. key)
                        if Check(Nav.Reveal(key, { kind = scope, quiet = true }), "(k) Reveal failed: " .. key) then
                            local _, partKey = Nav.Current()
                            local current = homes and mod.allSettings.Current(ui)
                            local row = current and current.rowByKey[key]
                            if homes then
                                -- A homes page: the host color is behind its section's ::: (a palette page: a row).
                                local dots
                                for _, group in ipairs(not row and current and current.order or {}) do
                                    local colors = group.registry.dotColors
                                    for _, other in ipairs(colors and colors.keys or {}) do
                                        if other == key then dots = group.header.colorDots end
                                    end
                                end
                                Check(row and row.frame:IsVisible() or dots and dots:IsVisible(), "(k) " .. key .. " has no row or ::: in its home")
                            else
                                Check(partKey == part.key and inspector.chips.colors:IsShown(), "(k) " .. key .. " missed the :::")
                            end
                        end
                    elseif record.topBar then
                        Check(Nav.Reveal(key, { kind = scope, quiet = true }) and ui[record.topBar] ~= nil,
                            "(k) " .. key .. " did not land on the top bar's " .. record.topBar)
                    end
                end
            end
        end
    end

    -- (l) scopes: a picked part gives way on a scope that lacks it; a part opens where it is.
    local function Lacking(scope)
        for _, part in ipairs(Registry.Parts()) do
            if part ~= global and not Registry.HasScope(part.applies, scope) then
                for _, other in ipairs(scopes) do
                    if Registry.HasScope(part.applies, other) then return part, other end
                end
            end
        end
    end
    if mod.spec.scopes and #scopes > 1 then
        local part, home = Lacking(scopes[1])
        if part then
            SetScope(scopes[1])
            Check(Nav.SelectPart(part.key), "(l) SelectPart failed: " .. part.key)
            local kind, partKey = Nav.Current()
            Check(partKey == (part.checklistParent or part).key and (not part.checklistParent or ui.checklistItem == part) and Registry.HasScope(part.applies, kind), "(l) " .. part.key .. " opened on " .. tostring(kind))
            if ui.mod == mod and ui.inspectedKey == part.key then
                SetScope(scopes[1])
                Check(ui.inspectedKey == nil, "(l) the scope switch kept " .. part.key .. ", which " .. scopes[1] .. " lacks")
            end
            Check(home ~= nil)
        end
    end

    -- (m) every way to pick a part selects its element in the preview (adapter.Select with show):
    -- a list click, a breadcrumb, a page search hit on a part, the inspected part after a scope switch.
    local select = mod.adapter.Select
    if select then
        local calls = {}
        mod.adapter.Select = function(view, part, show)
            calls[#calls + 1] = { part = part.key, show = show }
            return select(view, part, show)
        end
        local function Picked(how, key)
            local last = calls[#calls]
            Check(last and last.part == key and last.show == true, "(m) " .. how .. " did not select " .. key .. " in the preview")
            calls = {}
        end
        SetScope(scopes[1])
        local part
        for _, candidate in ipairs(Registry.PartsFor(scopes[1])) do
            local row = candidate ~= global and RowOf(candidate.key)
            if not part and row and panel.model.Applies(ui, row.def) then part = candidate end
        end
        if part then
            calls = {}
            Click(RowOf(part.key))
            Picked("a list click", part.key)
            local crumb
            for _, button in ipairs(inspector.crumbs) do if button.target and button:IsShown() then crumb = button end end
            if crumb then
                local target = crumb.target
                calls = {}
                Click(crumb)
                Picked("a breadcrumb", target)
            end
            local hit
            for _, found in ipairs(mod.search.Query(part.label, scopes[1]).parts) do
                if found.partKey == part.key then hit = found end
            end
            if hit then
                calls = {}
                mod.search.Open(hit)
                Picked("a page search hit", part.key)
            end
        end
        -- The shell's scope switch keeps a picked part that the new scope holds selected in the preview.
        local other, both = scopes[2], nil
        for _, candidate in ipairs(Registry.PartsFor(scopes[1])) do
            if not both and other and candidate ~= global and Registry.HasScope(candidate.applies, other) then both = candidate end
        end
        if ui.mod == mod and both then
            SetScope(scopes[1])
            Nav.SelectPart(both.key, { kind = scopes[1] })
            if ui.inspectedKey == both.key then
                calls = {}
                -- Action bars remember the actual bar selection across a visit to All bars.
                local saved = ui.barPlaces and ui.barPlaces[other]
                local expected = saved and saved.key or both.key
                SetScope(other)
                Check(ui.inspectedKey == expected, "(m) lost the selection of " .. other)
                Picked("a scope switch", expected)
                SetScope(scopes[1])
            end
        end
        mod.adapter.Select = select
    end

    -- (p) colors that wait for another style (CONSISTENCY 8): the ::: says why (adapter.ColorsNote) and the
    -- part offers "Use Custom style"; its click is one write, after which neither shows.
    local note, actions = mod.adapter.ColorsNote, mod.adapter.Actions
    -- A HUD tab whose other color source is the skin (Tracker, Banner) must offer both. A Look that writes its preset
    -- into the same colors (Skyriding) paints them in every style: nothing waits there.
    local look = P.catalog[mod.id] and P.catalog[mod.id].look
    local hudLook = mod.page == "suite_hud" and look
    Check(not (hudLook and look.skinSource) or note and actions,
        "(p) the colors wait for the Custom style, but the tab offers no ::: note or chip")
    if hudLook and look.presets then
        assert(P.Get(mod.id, look.key) ~= look.custom, "(p) probe: the tab starts on a stock style")
        for _, part in ipairs(note and Registry.PartsFor(scopes[1]) or {}) do
            Check(not note(part, scopes[1]), "(p) " .. part.key .. ": its colors paint in every style, but the ::: says: "
                .. tostring(note(part, scopes[1])))
        end
    end
    if note and actions then
        local card = mod.id == "questProgress"
        local key = card and "cardStyle" or look and look.key or "look"
        local savedStyle = P.Get(mod.id, key)
        -- The XP palette now starts on Custom. Exercise switching to it from a stock style.
        local xpCustom = mod.id == "xpBar" and savedStyle == 4
        if xpCustom then assert(P.SetMany(mod.id, { look = 1 })) end
        if card then assert(P.SetMany(mod.id, { cardStyle = 3 })) end
        local waited = 0
        for _, part in ipairs(Registry.PartsFor(scopes[1])) do
            if note(part, scopes[1]) then
                waited = waited + 1
                local chip
                for _, action in ipairs(actions(part, scopes[1]) or {}) do
                    if action.id == (card and "cardStyle" or "customStyle") then chip = action end
                end
                if Check(chip, "(p) " .. part.key .. ": colors wait, but no Use Custom style chip") then
                    local styleKey = key
                    local before, writes, set = P.Get(mod.id, styleKey), 0, P.Set
                    P.Set = function(...)
                        writes = writes + 1
                        return set(...)
                    end
                    chip.click()
                    P.Set = set
                    Check(writes == 1 and not note(part, scopes[1]) and not actions(part, scopes[1]),
                        "(p) " .. part.key .. ": Use Custom style did not make the colors work in one write")
                    P.SetMany(mod.id, { [styleKey] = before })
                end
            end
        end
        if card then assert(P.SetMany(mod.id, { cardStyle = savedStyle })) end
        if xpCustom then assert(P.SetMany(mod.id, { look = savedStyle })) end
        Check(waited > 0, "(p) no part's colors wait for the Custom style")
    end

    -- (o) two-way selection between the preview and the parts list
    local sync = SYNC[mod.id]
    if sync and ui.elementPanel then
        local picked, shown, others = SyncCheck(t, sync)
        Check(picked == nil or picked > 0, "(o) no preview element was clicked")
        Check(picked == nil or shown > 0 or not others, "(o) no list click selected an element in the preview")
    end

    -- (n) search landing of hits without a control
    local resolve = t.resolvers[mod.spec.searchResolver or ("MSUF_Suite." .. mod.id .. "EditorSearch")]
    local landed = 0
    for _, entry in ipairs(resolve and mod.search.Entries() or {}) do
        local record = Registry.Setting(entry.key)
        local noControl = Registry.PreviewEdited(record) or record.color or entry.host and record.noControl
        if noControl and not (record.font == "suite" and not Rows.SuiteFont()) then
            local target = { sectionId = entry.sectionId, label = entry.label,
                settingKey = entry.rule and ("msufsuite." .. mod.id .. "." .. entry.key) or nil }
            local page = resolve(mod.page, target)
            if Check(page == mod.page, "(n) the hit on " .. entry.key .. " did not land") then landed = landed + 1 end
        end
    end
    return landed
end
return Hooks
