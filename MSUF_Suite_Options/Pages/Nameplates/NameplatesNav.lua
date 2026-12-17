local _, P = ...
-- Navigation of the Nameplates page: the shared editor navigation
-- (Menu/EditorNav.lua: Reveal, RevealSection, SelectPart, Current,
-- SearchTarget, AttachPage) on the plate kinds, and the old entry points of
-- the accordion page routed to it. The nameplate parts: a part with an
-- element row is selected through the preview editor (its row in the parts
-- list opens and scrolls into view), the editor expands and leaves Compare
-- plate types for a jump, the plate kind switches through the top bar, and a
-- geometry key selects its element in the preview (P.NameplatesPreviewFocusKey
-- when the preview offers it, else the element). MSUF's search hits and links
-- reach it through the page's missing-section resolver, which asks
-- NameplatesSearchHost.ResolveSection first (one reveal per hit).
local ID = "nameplates"
local mod = P.EditorShell.Module(ID)
local Nav = P.EditorNav.New(mod)
P.NameplatesNav = Nav
local Registry = P.NameplatesRegistry
local A = mod.adapter

local function Kind() return P.NameplatesWorkspace.Kind() end

-- The inspector shows while the editor does: open it, and leave Compare
-- plate types, so a jump can always show its control.
function A.Expand(ui)
    local expander = ui.expander
    if expander and not expander.expanded then expander:Open("NAMEPLATES_PREVIEW") end
    if ui.personalPreviewEnabled then P.NameplatesWorkspace.Open(Kind()) end
    if ui.groupPreviewEnabled then P.NameplatesMultiPreview.Set(ui, false) end
end

-- The settings instead of the look tab (HOMES-SEAM adapter.ShowSettings): All nameplates gives way to the plate
-- type shown last.
function A.ShowSettings()
    local Workspace = P.NameplatesWorkspace
    if Workspace.Tab() ~= Kind() then Workspace.Open(Kind()) end
end

-- "Applies to" of the Whole nameplate ("For all nameplates" on the look tab opens it): its size, font, distance and
-- stacking apply to every plate type, its look and display to the one shown. nil: the editor's own wording.
function A.AppliesText(part, kind)
    if part.key ~= mod.spec.global then return nil end
    local all, shared, own = Registry.AllBits(), false, false
    for _, group in ipairs(Registry.GroupsFor(part, kind)) do
        for _, key in ipairs(Registry.SettingsFor(part, group, kind)) do
            local _, bits = Registry.Setting(key)
            if bits == all then shared = true else own = true end
        end
    end
    if shared and own then
        return P.Tr("Applies to: %s plates, some settings to every type"):format(P.Tr(P.NameplatesWorkspace.Label(kind)))
    end
end

-- A part with an element row: the preview selects it, its folded group in
-- the parts list opens and its row scrolls into view. The whole nameplate and
-- parts without a row stay with the inspector (inspectedKey).
function A.Select(ui, part, show)
    local Elements = P.NameplatesElements
    local def = Elements.BY_KEY[part.key]
    if not def then
        if ui.body._selectedHandle then ui:Select(nil) end
        return false
    end
    Elements.Inspect(ui, def, show)
    P.ElementList.Reveal(ui.elementPanel, def)
    return true
end

-- The view onto a list pick or a search hit (EditorNav opts.view): the part's element, part nil the whole plate (Fit),
-- as for the parts of the whole plate (Visibility, Opacity). The compact strip and Compare plate types keep their view.
function A.Focus(ui, part)
    if ui.compact or ui.groupPreviewEnabled or not ui.body:IsVisible() then return end
    local def = part and P.NameplatesElements.BY_KEY[part.key]
    if def and def.wholePlate then part, def = nil, nil end
    local handle = def and P.NameplatesElementPanel.Handle(ui, def)
    local shown = handle and handle:IsVisible() and handle or nil
    P.PreviewToolbar.FocusPart(P.NameplatesPreviewLayout.View(ui), part and part.key, { shown })
end

-- The editor's scope (Menu/EditorRegistry.lua Scope): the plate kind shown.
function A.Scope() return P.NameplatesWorkspace.Kind() end
function A.SetScope(kind) P.NameplatesWorkspace.Open(kind) end

-- The search contracts replace P.NameplatesNav; hits open through it.
function A.Nav() return P.NameplatesNav end

-- The element of a geometry setting in the preview: its X, Y, size or layer
-- field (the preview's own focus when it has one), else the element.
function A.SelectInPreview(partKey, key, ui)
    local focus = P.NameplatesPreviewFocusKey
    if key and type(focus) == "function" then
        local override = P.Suite.NameplateText.SizeOverrides[key]
        if focus(override and P.NameplateFonts.UsesSharedFont(Kind()) and override or key) then return true end
    end
    ui = ui or Nav.ui
    local def = P.NameplatesElements.BY_KEY[partKey]
    if def and ui then P.NameplatesElements.Inspect(ui, def, true) end
    return true
end

------------------------------------------------------------------ search targets
-- One section per part group, for search rows and the host's exact lookup.
function P.NameplateSearchTarget(rule)
    -- The status items (NameplatesStatus.Item) still come from the section specs.
    P.NameplateStyleSections.ensure()
    return Nav.SearchTarget(rule)
end

------------------------------------------------------------------ old entry points
-- A key the registry knows: a stored key, or the setting's older name (enemyBorderSize asked on the Neutral tab),
-- which names the setting of the plate type shown (scope, else the current one).
local function Known(key, scope)
    if not key or Registry.PartOf(key) then return key end
    local stored = Registry.Stored(scope or Kind(), key)
    return stored and Registry.PartOf(stored) and stored or nil
end

function P.OpenNameplateSetting(key)
    key = Known(key)
    if not key then return false end
    return Nav.Reveal(key)
end

-- The status parts: the icons and markers, and every status item (the extra text lines sit under Text).
local STATUS_GROUPS = { status = true, icons = true }
local function StatusPart(key)
    local part = key and Registry.PartOf(key)
    local def = part and P.NameplatesElements.BY_KEY[part.key]
    if part and (STATUS_GROUPS[part.listGroup] or def and def.statusItem) then return part end
end

function P.NameplateStatusTarget(_, key)
    key = Known(key)
    local part, group = StatusPart(key), nil
    if part then part, group = Registry.PartOf(key) end
    return part, group
end

-- A cross-page jump supplies the side. The editor also knows the more
-- specific plate type (neutral or friendly NPC), which takes precedence.
function P.OpenNameplateStatusItem(side, key, scope)
    scope = scope or side
    key = Known(key, scope)
    if not StatusPart(key) then return nil end
    return Nav.Reveal(key, { kind = scope })
end

function P.OpenNameplateStatusSection(side, item, scope)
    scope = scope or side
    local part = item and Registry.Part(item)
    if not part then
        for _, candidate in ipairs(Registry.PartsFor(scope or Kind())) do
            if candidate.listGroup == "status" then part = candidate break end
        end
    end
    return part and Nav.SelectPart(part.key, { tab = "all", kind = scope }) or nil
end

function P.OpenNameplateCastDetail(side, tab, scope)
    if tab == "spell" then return Nav.SelectPart("castText", { tab = "all", kind = scope or side }) end
    return Nav.SelectPart("cast", { tab = "all", group = "interrupt", kind = scope or side })
end

-- Returns no frame: callers that focused an accordion find none to focus.
function P.SelectNameplatesEnemyTab(tab)
    local part = tab == "text" and "name" or tab == "target" and "target"
        or (tab == "elements" or tab == "markers") and "raidIcon" or "plate"
    Nav.SelectPart(part, { tab = "all", group = part == "plate" and "look" or nil })
end
