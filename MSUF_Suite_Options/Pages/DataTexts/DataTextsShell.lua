local _, P = ...
-- The DataTexts page on the shared editor shell (Suite pattern v2, Menu/EditorShell.lua):
-- Parts | Preview | Inspector. The scope tabs are "All bars" (always first: the shared settings
-- only) and then each configured bar (that bar's own settings only; DataTextsRegistry). The top bar
-- holds "+ Add bar", "Delete bars" (the one place a bar is deleted) and the module switch; bars move in MSUF
-- Edit Mode (the menu's own Edit Mode button, top right). The preview is P.DataTextsPreview (true
-- preview: only what is on); a click on an element selects its part, on the tab where that part
-- lives. The preset gallery ("+ Add bar", a bar's "Apply preset to this bar" chip) opens as the
-- editor's wide overlay over the list and the inspector; Back, Done and Esc close it.
-- Performance: built on page open; repaints follow writes (page refreshers) and selection.
local M, Tr, HM = P.M, P.Tr, P.HM
local ID, PAGE = "dataTexts", "suite_dataTexts"
local Registry, Page, Editors = P.DataTextsRegistry, P.DataTextPage, P.DataTextsShellEditors
local Shell = {}
P.DataTextsShell = Shell
local Adapter = {}
local workspaceState = {}

local function Mod() return P.EditorRegistry.Module(ID) end
local function Scope() return P.EditorRegistry.Scope(Mod()) end

------------------------------------------------------------------ page state
-- look: the "Add bar" gallery's style; key: the bar the next build opens (a bar just added);
-- part: the part the next build selects again (a write that changed the page's shape rebuilt it).
local function WorkspaceState()
    local config = P.S.Config(ID)
    if workspaceState.config ~= config then
        -- History replaces the config and rebuilds the page even when the bar list did not change.
        local ui = Shell.ui
        local keep = workspaceState.profile == P.Suite.DB and ui and ui.scope == Mod().scope
        workspaceState.config, workspaceState.profile = config, P.Suite.DB
        workspaceState.shared = keep and workspaceState.shared or nil
        workspaceState.key, workspaceState.look, workspaceState.part = nil, nil, keep and ui.inspectedKey or nil
    end
    return workspaceState
end
Page.WorkspaceState = WorkspaceState

-- Before a rebuild (P.RefreshDataTextPageShape): the selected part stays selected.
function Shell.Remember()
    local ui = Shell.ui
    if ui and ui.body and ui.body:IsVisible() and not (ui.dataTextLooks and ui.dataTextLooks.active) then
        WorkspaceState().part = ui.inspectedKey or "bar"
    end
end

------------------------------------------------------------------ scopes
local function ValidScope(scope)
    if scope == "allBars" then return true end
    local bar = Registry.BarOf(scope)
    for _, id in ipairs(Registry.Bars()) do if id == bar then return true end end
    return false
end

-- The bar the preview paints: the scope's bar; on All bars a bar that uses the shared style (the last
-- one shown first, a shown bar before a hidden one). The overview can also edit an independent bar.
local function PreviewBar()
    local bar = Registry.Bar()
    if bar then return bar end
    local pick, pickShown
    for _, id in ipairs(Registry.Bars()) do
        if not Registry.OwnStyle(id) then
            local shown = P.Get(ID, "bar" .. id .. "Enabled") == true
            if id == Page.selectedBar and shown then return id end
            if not pick or shown and not pickShown then pick, pickShown = id, shown end
        end
    end
    local looks = Shell.ui and Shell.ui.dataTextLooks
    if not pickShown and looks and looks.active then
        for _, id in ipairs(Registry.Bars()) do
            if P.Get(ID, "bar" .. id .. "Enabled") then return id end
        end
    end
    return pick
end
Shell.PreviewBar = PreviewBar

-- What the preview says where it draws no bar (on All bars only): every bar has its own style, with the
-- bars named, or the bar it would draw is off.
local function PreviewNote()
    if Registry.Bar() then return nil end
    local bar = PreviewBar()
    if bar then
        local on = P.Get(ID, "enabled") ~= false
        if on and P.Get(ID, "bar" .. bar .. "Enabled") == true then return nil end
        return Tr("Nothing to draw: %s is off."):format(on and Page.BarName(bar) or Tr(P.catalog[ID].title))
    end
    local names = {}
    for _, id in ipairs(Registry.Bars()) do names[#names + 1] = Page.BarName(id) end
    return Tr("Every bar has its own style (%s). Open a bar's tab to see it."):format(table.concat(names, ", "))
end

-- A place is named with its data on a bar ("Place 2 · Clock"): the parts list, the breadcrumb and
-- both searches read it on every paint (registry.Label).
function Adapter.PartLabel(part, scope)
    local slot, bar = part.row and part.row.index, Registry.BarOf(scope)
    if slot and bar then return Registry.PlaceLabel(slot, bar) end
end

function Adapter.OnScope(scope)
    P.DataTextsSourcePicker.Close()
    local bar = Registry.BarOf(scope)
    if bar then Page.selectedBar = bar end
    Registry.SetBar(bar)
    local ui = Shell.ui
    if not ui then return end
    ui.returnToLooks = nil
    -- From the looks, or from a place this bar does not fill: its first filled place, else Places itself (an empty
    -- place is off, and its cover would lock the source tiles and the +).
    local slot = bar and tonumber((ui.inspectedKey or ""):match("^place(%d+)$"))
    if bar and (ui.dataTextLooks and ui.dataTextLooks.active or slot and not Registry.PlaceSource(bar, slot)) then
        slot = P.DataTextsPlaces.Selected(nil, bar)
        local filled = Registry.PlaceSource(bar, slot) ~= nil
        ui.inspectedKey = filled and "place" .. slot or "places"
        if ui.preview then ui.preview.selectedSlot = filled and slot or nil end
    end
    if ui.detailButtons then ui.detailButtons() end
    P.DataTextsLooks.Show(ui, scope == "allBars", true)
    if ui.preview then ui.preview:Refresh() end
    P.DataTextsShellFields.Refresh(ui)
end

function Adapter.Expand(ui)
    ui.returnToLooks = nil
    P.DataTextsLooks.Show(ui, false)
end

------------------------------------------------------------------ switches
local function PlaceSwitch(part, scope, on)
    local bar, slot = Registry.BarOf(scope), part.row and part.row.index
    if not (bar and slot) then return nil end
    if not on then
        if not P.SetMany(ID, P.Suite.DataTextRemoveSlotValues(P.S.Config(ID), bar, slot)) then return false end
        local ui = Shell.ui
        if ui and ui.inspectedKey == part.key and Registry.Bar() == bar and not Registry.PlaceSource(bar, slot) then
            Shell.SelectElement("places")
        end
        return true
    end
    -- Turning a place on asks for its data (the picker writes it).
    local ui = Shell.ui
    local anchor = ui and (ui.inspector or ui.body)
    if anchor then P.DataTextsSourcePicker.Open(anchor, bar, slot, function() P.Refresh() end) end
    return true
end

function Adapter.WritePresence(part, scope, on) return PlaceSwitch(part, scope, on) end

------------------------------------------------------------------ data-specific rows
-- The registry gives source-specific rows a showWhen condition on the place's data.
local ConditionShown = P.MergedRows.RowShown(ID)

function Adapter.RowShown(spec, scope)
    local key = spec.keys and spec.keys[1]
    if key then
        local _, bar, slot = Registry.TemplateOf(key)
        if slot and P.DataTextsPlaces.Selected(Shell.ui, bar) ~= slot then return false end
    end
    if not (spec.record and spec.record.showWhen) then return nil end
    local _, bar = Registry.TemplateOf(spec.keys[1])
    local showWhen = spec.record.showWhen:gsub("%*", tostring(bar or Registry.BarOf(scope) or ""))
    return ConditionShown({ record = { showWhen = showWhen } }, scope) ~= false
end

local function HoldsSource(key, sources)
    local _, bar, slot = Registry.TemplateOf(key)
    local source = bar and slot and Registry.PlaceSource(bar, slot)
    return type(source) == "string" and (" " .. sources .. " "):find(" " .. source .. " ", 1, true) ~= nil
end

local VISIBILITY = P.Suite.DataTextVisibility
local DECIDED = {
    [VISIBILITY.OUT_OF_COMBAT] = { HideInCombat = true, HideOutOfCombat = true },
    [VISIBILITY.IN_COMBAT] = { HideInCombat = true, HideOutOfCombat = true, HideOutOfCombatNoTarget = true },
}
function Shell.Decided(key)
    local prefix, suffix = key:match("^(bar%d+)LoadCond(%w+)$")
    local decided = prefix and DECIDED[P.Get(ID, prefix .. "Visibility")]
    return decided ~= nil and decided[suffix] == true
end
P.Gates[ID] = function(_, key)
    if Shell.Decided(key) then
        return false, Tr("Set in \"%s\""):format(Tr("Visibility")), key:match("^(bar%d+)") .. "Visibility", "choice"
    end
    if key:find("^bar%d+Slot%d+LabelMode$") then
        local _, bar, slot = Registry.TemplateOf(key)
        local source = bar and slot and Registry.PlaceSource(bar, slot)
        if not source or source == "progressBar" or source == "microMenu" then return false, Tr("Unavailable with the current settings.") end
    end
    local record = key:find("^bar%d+Slot%d+%u") and Mod().registry.Setting(key)
    local sources = record and record.sources
    if type(sources) ~= "string" or HoldsSource(key, sources) then return true end
    return false, (Mod().registry.Hint(record.hint))
end
local function SelectedSlot(ui)
    local key = ui and ui.inspectedKey
    return type(key) == "string" and tonumber(key:match("^place(%d+)$")) or nil
end

local function NamesSignature()
    local names = {}
    for _, bar in ipairs(Registry.Bars()) do names[#names + 1] = bar .. "=" .. Page.BarName(bar) end
    return table.concat(names, "\31")
end

-- A place's data or a bar's name changed: All settings rows and search follow live.
-- Switching a place into Custom color reveals its section picker.
local function WatchSources(ctx, ui)
    local last, lastNames, lastPlace, lastMode
    local CUSTOM = P.Suite.DataTextPlaceColorMode.CUSTOM
    M.TrackRefresh(ctx, function()
        local bar = Registry.Bar()
        local parts = {}
        for slot = 1, P.Suite.DataTextSlotLimit do parts[slot] = tostring(bar and Registry.PlaceSource(bar, slot)) end
        local signature = table.concat(parts, ",")
        if signature ~= last then
            last = signature
            local searchState = Mod().searchState
            if searchState then searchState.index = nil end
            local panel = Mod().allSettings.Current(ui)
            if panel and panel.frame:IsVisible() then Mod().allSettings.Layout(ui, panel) end
        end
        local names = NamesSignature()
        if lastNames ~= nil and names ~= lastNames then
            local searchState = Mod().searchState
            if searchState then searchState.index = nil end
            P.InvalidateSearch()
            ui.detailButtons()
        end
        lastNames = names
        local slot = bar and SelectedSlot(ui)
        local placeId = slot and (bar .. ":" .. slot) or nil
        local mode = slot and P.Get(ID, "bar" .. bar .. "Slot" .. slot .. "TextColorMode") or nil
        if placeId and placeId == lastPlace and mode == CUSTOM and lastMode ~= CUSTOM
            and ui.inspector and ui.inspector:IsVisible() then
            local key = "bar" .. bar .. "Slot" .. slot .. "ValueColor"
            local _, group = Mod().allSettings.Reveal(ui, key, { focus = false })
            if group then P.EditorHomesList.FlashColor(group, key) end
        end
        lastPlace, lastMode = placeId, mode
    end)
end

------------------------------------------------------------------ menu search
-- The menu search sees the bars configured now, and each bar's actions (the Whole data bar's
-- chips; a hit opens that bar).
function Adapter.PrepareSearch() Registry.Sync() end
-- A place's name switch lives in its Data panel only; the sixteen-bar search budget has no room for it.
function Adapter.Searchable(_, key) return not key:match("^bar%d+Slot%d+LabelMode$") end

-- A bar is deleted from the top bar's "Delete bars" only (its search row: Menu/SearchActions.lua). The page has no
-- Move button: saved links to it open the page or the bar. Each configured bar keeps its own search identity and scope.
function Adapter.Redirect(target)
    local control = target.controlId
    if type(control) ~= "string" then return end
    -- Earlier generic favourites carried a settings section. Keep the currently selected bar when opening them.
    if target.sectionId == PAGE .. "_bar_shown" and control == P.Meta(PAGE, ID, "action.moveBar", "action").controlId then
        return PAGE, { pageKey = PAGE, label = target.label }
    end
    local scope = control:match("%.(bar%d+)%.")
    if not scope then return end
    local action
    for _, key in ipairs({ "move", "shared", "addPlace", "remove" }) do
        if control == P.Meta(PAGE, ID, scope .. "." .. key, "action").controlId then action = key break end
    end
    if not action then return end
    Registry.Sync()
    if not ValidScope(scope) then return end
    if action == "shared" then
        return PAGE, { pageKey = PAGE, sectionId = PAGE .. "_appearance", label = target.label }
    end
    local section = PAGE .. "_" .. scope
    if action == "move" then return PAGE, { pageKey = PAGE, sectionId = section, label = target.label } end
    if action == "addPlace" then section = section .. "_places"
    else control = P.Meta(PAGE, ID, "view.more", "ephemeral", section).controlId end
    return PAGE, { pageKey = PAGE, controlId = control, sectionId = section, label = target.label }
end
local BAR_ACTIONS = { { "rename", "Rename bar" }, { "manage", "Apply preset to this bar" }, { "duplicate", "Duplicate bar" } }
function Adapter.SearchRows(rows, page)
    for _, bar in ipairs(Registry.Bars()) do
        local section = PAGE .. "_bar" .. bar
        local name = Page.BarName(bar)
        local show = P.Meta(PAGE, ID, "bar" .. bar .. "Enabled", "setting", section)
        rows[#rows + 1] = { pageKey = page.key, kind = "toggle", label = Tr("Show bar"), section = name,
            keywords = { "DataTexts", name, "Show bar", "Hide bar", Tr("Hide bar") }, suiteModuleId = ID,
            suiteRuleKey = "bar" .. bar .. "Enabled", settingKey = show.settingKey, sectionId = section,
            editorAction = true }
        for _, action in ipairs(BAR_ACTIONS) do
            local meta = P.Meta(PAGE, ID, "bar" .. bar .. "." .. action[1], "action", section)
            rows[#rows + 1] = { pageKey = page.key, kind = "button", label = Tr(action[2]), section = name,
                keywords = { "DataTexts", name, action[2] }, suiteModuleId = ID, controlId = meta.controlId,
                sectionId = section, editorAction = true }
        end
    end
end

------------------------------------------------------------------ chips
-- The bar's and the places' action chips (DataTextsShellChips.lua).
Adapter.Actions = P.DataTextsShellChips.Actions

-- MSUF's outline gear on the Border part: the shared or this bar's own border size.
function Adapter.Outline(part, scope)
    if part.key ~= "border" then return nil end
    local bar = Registry.BarOf(scope)
    return bar and P.Suite.DataTextBarStyleKey(bar, "borderSize") or "borderSize"
end

-- The Layer chip (EditorChips) selects the bar in the preview, then opens MSUF's layer overview for it (an older
-- host: the Suite's own layer menu).
function Adapter.LayerOptions(ui) return P.DataTextsShellFields.LayerOptions(ui or Shell.ui) end
function Adapter.OpenLayer(ui, anchor) return P.DataTextsShellFields.OpenLayer(ui or Shell.ui, anchor) end

------------------------------------------------------------------ preview
-- A click on a preview element selects its part, on the tab where the part lives: a bar element
-- on All bars opens the shown bar's tab; a shared style element on a bar tab opens All bars.
function Shell.SelectElement(partKey)
    local mod = Mod()
    local part = mod.nav and mod.nav.ui and partKey and mod.registry.Part(partKey)
    if part and Shell.ui and Shell.ui.dataTextLooks and Shell.ui.dataTextLooks.active and PreviewBar() and not P.Combat() then
        mod.adapter.SetScope("bar" .. PreviewBar())
    end
    if not part or P.Combat() then return false end
    local scope = Scope()
    if not mod.registry.HasScope(part.applies, scope) then
        local bar = PreviewBar()
        local target = bar and mod.registry.HasScope(part.applies, "bar" .. bar) and "bar" .. bar or "allBars"
        if not mod.registry.HasScope(part.applies, target) then return false end
        mod.adapter.SetScope(target)
    end
    if part.key == "bagBadge" then return mod.nav.Reveal(Registry.StyleKey(Registry.Bar(), "bagBadge"), { quiet = true }) end
    if part.row.index then return mod.nav.SelectPart(part.key, { group = "data" }) end
    return mod.nav.SelectPart(part.key)
end

function Shell.SelectPlace(slot)
    if slot then return Shell.SelectElement("place" .. slot) end
end

-- A setting's element in the preview: its place, else its style element, else the whole bar; the
-- selection bar focuses the setting's exact field.
function Adapter.SelectInPreview(partKey, key, ui)
    ui = ui or Shell.ui
    if not ui then return false end
    local slot = type(partKey) == "string" and tonumber(partKey:match("^place(%d+)$"))
    ui.inspectedKey = partKey ~= "bar" and partKey or nil
    if ui.preview then ui.preview:SetSelectedSlot(slot) end
    -- The Layer chip opens its popup next (adapter.OpenLayer): no field takes the keyboard then.
    local record = key and Mod().registry.Setting(key)
    P.DataTextsShellFields.Refresh(ui, not (record and record.geometry == "layer") and key or nil)
    return true
end

function Adapter.Hover(ui, partKey, entering)
    local slot = type(partKey) == "string" and tonumber(partKey:match("^place(%d+)$"))
    if not (ui and ui.preview and slot) then return end
    local button = ui.preview.slots and ui.preview.slots[slot]
    if button and button.hover then button.hover:SetShown(entering == true and button:IsShown()) end
end

-- The view onto a list pick or a search hit (EditorNav opts.view): a place's data text; part nil: the whole bar.
function Adapter.Focus(ui, part)
    local preview = ui.preview
    if not (preview and preview.view and preview.host:IsVisible()) then return end
    local slot = part and tonumber(part.key:match("^place(%d+)$"))
    local button = slot and preview.slots[slot]
    P.PreviewToolbar.FocusPart(preview.view, part and part.key, { button and button:IsShown() and button or nil })
end

-- Both Add data controls open the picker for the first free place, then select what was added.
function Shell.AddData(anchor)
    local bar = Registry.Bar()
    if not bar or P.Combat() then return end
    local slot = Registry.FirstFreePlace(bar)
    if slot then P.DataTextsSourcePicker.Open(anchor, bar, slot, function() Shell.SelectPlace(slot) end) end
end

Adapter.groupButtons = { places = {
    label = "Add data", style = P.T.SkinSuccessButton, always = true,
    open = function(_, button) Shell.AddData(button) end,
    available = function(_, button)
        local bar = Registry.Bar()
        if not bar then return false end
        local slot = Registry.FirstFreePlace(bar)
        button:SetEnabled(slot ~= nil and not P.Combat())
        P.SetButtonText(button, slot and Registry.PlaceLabel(slot, bar) or Tr("This bar is full."))
        return true
    end,
} }

-- Reserve two lines below the zoom tools. The drawn bar is only an example
-- on All bars. The scope change goes through the same path as a tab click.
local SCOPE_HEIGHT = 44
local function ScopeHeader(view)
    local T = P.T
    local info = CreateFrame("Frame", nil, view.host)
    info:SetPoint("BOTTOMLEFT", view.viewport, "TOPLEFT", 0, 3)
    info:SetPoint("BOTTOMRIGHT", view.viewport, "TOPRIGHT", 0, 3)
    info:SetHeight(SCOPE_HEIGHT - 4)
    local jump = T.Button(info, "All bars", 96, 26)
    jump:SetPoint("RIGHT")
    HM.SkipHistoryCheckpoint(jump)
    jump:SetScript("OnClick", function()
        if view.disposed or not info:IsVisible() or P.Combat() or not Shell.ui or Shell.ui.preview ~= view then return end
        local target = info.target
        if not target or not ValidScope(target) then return end
        if target ~= "allBars" and (Registry.Bar() or Registry.BarOf(target) ~= PreviewBar()) then return end
        if target == "allBars" and Scope() == target then
            HM.Navigate(P.DataTextsLooks.Show, Shell.ui, true)
        else
            HM.Navigate(Mod().adapter.SetScope, target)
        end
    end)
    local function Line(y, color)
        local text = T.Font(info, "GameFontHighlightSmall", "", color)
        text:SetPoint("LEFT", info, "LEFT", 1, y)
        text:SetPoint("RIGHT", jump, "LEFT", -6, y)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        return text
    end
    info.title, info.detail, info.jump = Line(9, T.colors.text), Line(-9, T.colors.muted), jump
    info:EnableMouse(true)
    local function Title() return info.heading end
    local function Body() return info.names end
    local function HideTooltip(owner)
        if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    end
    info:SetScript("OnHide", HideTooltip)
    jump:HookScript("OnHide", HideTooltip)
    M.AddTooltip(info, Title, Body)
    M.AddTooltip(jump, function() return info.destination end, Body, { hook = true })
    view.scopeInfo = info
    return info
end

local function BarNames(bars)
    if #bars == 0 then return Tr("None") end
    return table.concat(bars, ", ")
end

local function PaintScope(view, sample)
    local info = view.scopeInfo or ScopeHeader(view)
    local bar = Registry.Bar()
    local part = view.options.selectedPart()
    local name = sample and Page.BarName(sample) or Tr("None")
    local preview = Tr("Preview") .. " - " .. name
    local target = sample and "bar" .. sample
    local heading, detail, names
    if bar then
        heading = Tr("Applies to: %s"):format(name)
        detail = Registry.OwnStyle(bar) and Tr("Own style") or Tr("Uses the shared style")
        names, target = detail, "allBars"
    elseif part == "dataOptions" or part == "minimized" then
        heading = Tr("Global") .. " - " .. Tr(part == "dataOptions" and "Data options" or "Minimized windows")
        detail, names = preview, preview
    else
        local shared, own, enabled = {}, {}, 0
        for _, id in ipairs(Registry.Bars()) do
            local list = Registry.OwnStyle(id) and own or shared
            if list == shared and P.Get(ID, "bar" .. id .. "Enabled") then enabled = enabled + 1 end
            list[#list + 1] = Page.BarName(id)
        end
        heading = Tr("Shared style (%d/%d bars)"):format(#shared, #shared + #own)
        detail = preview .. " - " .. Tr("%d on"):format(enabled)
        names = preview .. "\n" .. Tr("Applies to: %s"):format(BarNames(shared))
        if #own > 0 then names = names .. "\n" .. Tr("Own style") .. " - " .. BarNames(own) end
    end
    local looks = Shell.ui and Shell.ui.dataTextLooks
    local back = not bar and looks and not looks.active and Shell.ui.selector and not Shell.ui.selector.buttons
    if back then target = "allBars" end
    info.target, info.heading, info.names = target, heading, names
    info.destination = back and Tr("Looks") or bar and Tr("All bars") or Tr("Edit") .. " - " .. name
    local title = looks and looks.active and Tr("Click a bar to change only that one") or heading
    P.SetTranslatedText(info.title, title)
    P.SetTranslatedText(info.detail, detail)
    P.SetButtonText(info.jump, back and Tr("Looks") or bar and Tr("All bars") or Tr("Edit"))
    info.detail:SetShown(not view.overviewActive)
    info.jump:SetShown(target ~= nil and not view.overviewActive)
    info.jump:SetEnabled(target ~= nil and not P.Combat())
end

local function Preview(ctx, ui, parent)
    if not Registry.Bar() and not WorkspaceState().shared then
        ui.elementPanel:Hide()
        ui.inspector:Hide()
    end
    if #Registry.Bars() == 0 then return nil end
    return P.DataTextsPreview.Build(ctx, parent, PreviewBar, { x = 0, y = 0, width = 420, height = 420,
        scopeInfo = PaintScope, scopeHeight = SCOPE_HEIGHT,
        note = PreviewNote, onContent = function(height) P.EditorShell.PreviewHeight(ui, height) end,
        selectedSlot = function() return SelectedSlot(ui) end,
        selectedPart = function() return ui.inspectedKey or "bar" end,
        onSelect = function(slot) Shell.SelectPlace(slot) end,
        onElement = function(partKey) Shell.SelectElement(partKey) end,
        onMove = function(from, to) Editors.MoveSlot(Registry.Bar() or PreviewBar(), from, to) end })
end

------------------------------------------------------------------ gallery overlay
local function GalleryOpen()
    local overlay = Mod().overlay
    local current = overlay and overlay.IsOpen() and overlay.Current()
    return current and (current.overlay == "addBar" or current.overlay == "presets") or false
end

-- "+ Add bar" (target nil) or a bar's "Apply preset to this bar" (target = bar id).
function Page.OpenGallery(target)
    local ui, mod = Shell.ui, Mod()
    if P.Combat() or not (ui and mod.overlay) then return false end
    if ui.dataTextLooks.active then ui.returnToLooks = true end
    P.DataTextsLooks.Show(ui, false)
    -- "Add bar" is the module's ("All bars › Whole data bar › Add bar"); it keeps the shown tab.
    local id, scope = "addBar", "allBars"
    if target then
        id, scope = "presets", "bar" .. target
        if not ValidScope(scope) then return false end
        if Scope() ~= scope then mod.adapter.SetScope(scope) end
    end
    return mod.overlay.Open(ui, id, "bar", scope) ~= nil
end

function Page.CloseGallery()
    if not GalleryOpen() then return false end
    Mod().overlay.Close()
    return true
end

-- The bar a preset was applied to shows next (its tab, its whole bar part).
function Page.ShowBar(bar)
    Page.CloseGallery()
    local scope = bar and "bar" .. bar
    if not (scope and ValidScope(scope) and Shell.ui) then return end
    Mod().adapter.SetScope(scope)
    Mod().nav.SelectPart("bar")
end

Adapter.Overlays = {
    addBar = function(ui, holder, _, y, width)
        return P.DataTextPresetPage.BuildInto(ui.ctx, holder.frame, y, width, nil, WorkspaceState)
    end,
    presets = function(ui, holder, variant, y, width)
        return P.DataTextPresetPage.BuildInto(ui.ctx, holder.frame, y, width, Registry.BarOf(variant), WorkspaceState)
    end,
}
-- One "Add bar" gallery; one preset gallery per bar.
function Adapter.OverlayVariant(id, scope) return id == "addBar" and "add" or scope end

------------------------------------------------------------------ top bar
-- Left to right as on every page: the page's own buttons, then the module switch.
-- What a place shows. Only bars 1 to 3 have standard contents (Catalog PhysicalDefault); an added bar keeps its own.
local CONTENT = { [""] = true, Broker = true, Currency = true, Stat = true, Hidden = true }
local function ResetBar()
    local bar, current = Registry.Bar(), P.ProfileGuard()
    if not bar or P.Combat() then return end
    local config = P.S.Config(ID)
    local ids, name = config.barIds, Page.BarName(bar)
    P.Confirm("datatext-reset-bar", Tr("Reset %s to defaults?"):format(name), function()
        if not current() or config ~= P.S.Config(ID) or config.barIds ~= ids or Page.BarName(bar) ~= name then return end
        local prefix = "bar" .. bar
        P.ResetRules(ID, P.Suite.DataTextBarControls(config, bar), nil, nil, function(values)
            values[prefix .. "Enabled"], values[prefix .. "Name"] = nil, nil
            for key in pairs(values) do if bar > 3 and CONTENT[key:match("^" .. prefix .. "Slot%d+(%a*)$")] then values[key] = nil end end
        end)
    end, Tr("Reset"))
end

function Page.CopyBar(bar)
    bar = bar or Registry.Bar()
    if not bar or P.Combat() then return end
    local config = P.S.Config(ID)
    local target = P.Suite.DataTextNextBarID(config)
    if target then Page.ChangeBars(P.Suite.DataTextDuplicateBarValues(config, bar, target), target) end
end

local function TopSpec(ui)
    local section = PAGE .. "_bar_shown"
    local function CountBelow(limit) return #Registry.Bars() < limit end
    return { page = PAGE, module = ID,
        searchMore = true,
        more = function(menu, action)
            if action == "deleteBars" or not CountBelow(1) then
                local item = menu:CreateButton(Tr("Delete bars"), function()
                    if not P.Combat() and not CountBelow(1) then Page.OpenBarRemoval(ui.topActions.more, Registry.Bar()) end
                end)
                if CountBelow(1) then item:SetEnabled(false) end
            end
        end,
        buttons = {
            { id = "resetBar", label = Tr("Reset %s"):format(Page.BarName(Registry.Bar() or Registry.MAX_BARS)), role = "destructive", click = ResetBar,
              meta = P.Meta(PAGE, ID, "action.resetBar", "action", section) },
            { id = "copyBar", label = "Copy...", click = function() Page.CopyBar() end, enabled = function() return CountBelow(Registry.MAX_BARS) end,
              meta = P.Meta(PAGE, ID, "action.copyBar", "action", section) },
            { id = "addBar", label = "+", role = "success", click = function() Page.OpenGallery(nil) end,
              enabled = function() return CountBelow(Registry.MAX_BARS) end,
              meta = P.Meta(PAGE, ID, "action.addBar", "action", PAGE .. "_bar_look") },
        },
        switch = { page = PAGE, shown = function() return Registry.Bar() == nil end,
            meta = P.Meta(PAGE, ID, "enabled", "setting", section) } }
end

------------------------------------------------------------------ build
local function Restore(mod, state)
    local key = state.part
    state.part = nil
    local part = key and mod.registry.Part(key)
    if part and mod.registry.HasScope(part.applies, mod.scope) then mod.nav.SelectPart(part.key) end
end

function Adapter.CanRenameScope(scope) return Registry.BarOf(scope) ~= nil end
function Adapter.RenameScope(scope)
    local bar = Registry.BarOf(scope)
    if bar then return Page.OpenBarRename(bar) end
end

-- The parts list shows filled places. Both searches can still open any place.
function Adapter.Listed(part, scope)
    local slot = part and part.row and part.row.index
    return not slot or Registry.PlaceListed(Registry.BarOf(scope), slot)
end

local function Byte(value) return math.floor(math.max(0, math.min(1, tonumber(value) or 0)) * 255 + 0.5) end
-- Editing either text color also selects Custom. Each picker session owns its mode and color for Cancel.
function Adapter.HostColor(key)
    local rule = Mod().rows.Rule(key)
    local modeKey = key:match("^(bar%d+Slot%d+)") .. "TextColorMode"
    local CUSTOM = P.Suite.DataTextPlaceColorMode.CUSTOM
    local config, profile, epoch = P.S.Config(ID), P.Suite.DB, P.ColorHistoryEpoch()
    local barIds = config.barIds
    local function Current()
        return epoch == P.ColorHistoryEpoch() and profile == P.Suite.DB and config == P.S.Config(ID)
            and barIds == config.barIds
    end
    return {
        label = Tr(rule.label),
        sourceSettingKey = "msufsuite." .. ID .. "." .. rule.key,
        settingKey = "msufsuite." .. ID .. "." .. rule.key,
        get = function() return P.RGB(Current() and P.Get(ID, rule.key) or config[rule.key]) end,
        set = function(r, g, b)
            if P.Combat() or not Current() then return false end
            local hex = string.format("%02x%02x%02x", Byte(r), Byte(g), Byte(b))
            if P.Get(ID, modeKey) ~= CUSTOM then return P.SetMany(ID, { [rule.key] = hex, [modeKey] = CUSTOM }) end
            return P.Set(ID, rule.key, hex)
        end,
        captureState = function()
            local records = profile.suite.moduleLooks
            return { values = { [rule.key] = P.Get(ID, rule.key), [modeKey] = P.Get(ID, modeKey) },
                hadRecords = records ~= nil, look = records and records[ID], hadEdits = P.S.ModuleState(ID).edited ~= nil,
                colorEdited = P.Edited(ID, rule.key), modeEdited = P.Edited(ID, modeKey) }
        end,
        restoreState = function(saved)
            if P.Combat() or not Current() or not P.S.ResetKeys(ID, saved.values) then return end
            local records, state = profile.suite.moduleLooks, P.S.ModuleState(ID)
            if records then
                records[ID] = saved.look
                if not saved.hadRecords and not next(records) then profile.suite.moduleLooks = nil end
            end
            if state.edited then
                if saved.colorEdited then state.edited[rule.key] = true end
                if saved.modeEdited then state.edited[modeKey] = true end
                if not saved.hadEdits and not next(state.edited) then state.edited = nil end
            end
            P.Refresh()
        end,
    }
end

-- Back, Done and Escape all close the same gallery. Restore the view that opened it.
local function GalleryBack(overlay)
    if overlay.dataTextBack then return end
    overlay.dataTextBack = overlay.Close
    function overlay.Close()
        local ui = overlay.ui
        overlay.dataTextBack()
        if ui and ui.returnToLooks and ui == Shell.ui and not Registry.Bar() then
            ui.returnToLooks = nil
            P.DataTextsLooks.Show(ui, true)
        end
    end
end

local function Hooks(ui)
    GalleryBack(ui.mod.overlay)
    -- Cached rows do not receive writes while they are hidden (another place selected, the looks shown). Refresh
    -- them when they become visible, and reflow if the source-specific controls changed height.
    local paint, previous, scope, shown = ui.Paint
    function ui:Paint(...)
        paint(self, ...)
        local panel = self.mod.allSettings.Current(self)
        if not (panel and panel.frame:IsVisible()) then
            previous, shown = nil, nil
            return
        end
        local places = panel.part.home and panel.part.home.key == "places"
        if shown == panel and not self.dataTextRowsStale and (not places or previous == panel.focus and scope == panel.kind) then return end
        shown, previous, scope, self.dataTextRowsStale = panel, panel.focus, panel.kind, nil
        local bar = places and Registry.BarOf(scope)
        local row = bar and panel.rowByKey[scope .. "Slot" .. P.DataTextsPlaces.Selected(self, bar)]
        local height = row and row.height
        self.mod.allSettings.Refresh(self)
        if row and row.height ~= height then self.mod.allSettings.Layout(self, panel) end
    end
    local keys = ui.elementPanel.keys
    if keys then
        keys:HookScript("OnSpacePressed", function()
            if ui == Shell.ui and ui.inspectedKey == "places" and ui.elementPanel:IsVisible() then
                Shell.AddData(ui.inspector)
            end
        end)
    end
    local refresh = ui.RefreshSelection
    function ui:RefreshSelection()
        refresh(self)
        if self.preview then self.preview:SetSelectedSlot(SelectedSlot(self)) end
        P.DataTextsShellFields.Refresh(self)
    end
end

local function BuildEditor(ctx)
    local mod, state = Mod(), WorkspaceState()
    if type(state.key) == "number" then mod.scope = "bar" .. state.key end
    state.key = nil
    -- Undo can remove the selected bar. Its remembered part would reopen details over All bars.
    if not ValidScope(mod.scope) then mod.scope, state.part = "allBars", nil end
    P.EditorNav.SetScopeValidator(ctx, ValidScope)
    Shell.ui = nil
    Adapter.OnScope(mod.scope)
    local ui = P.EditorShell.Attach(ctx, { module = ID, title = "Data Bars", height = 660, compactScopesAbove = 8,
        preview = function(shell, parent) return Preview(ctx, shell, parent) end,
        room = function(width) -- the module switch (All bars) takes the room of a bar's Reset and Copy
            local spec = TopSpec()
            spec.switch = nil
            return P.EditorTopBar.Room(width, spec)
        end,
        actions = function(head, shell)
            P.EditorTopBar.Actions(ctx, head, shell, TopSpec(shell))
            P.DataTextsLooks.Header(shell)
        end })
    Shell.ui, ctx.dataTextShell = ui, ui
    Hooks(ui)
    if ui.head then
        local function Buttons() P.DataTextsLooks.DetailButtons(ui) end
        ui.detailButtons = Buttons
        ui.head:HookScript("OnSizeChanged", Buttons)
        Buttons()
    end
    P.MergedRows.Watch(ctx, ID)
    WatchSources(ctx, ui)
    P.DataTextsShellFields.Attach(ui)
    P.DataTextsShellMotion.Attach(ui)
    P.DataTextsLooks.Attach(ctx, ui)
    Restore(mod, state)
    return ui
end

-- Preset section ids (the presets' search rows, the Skin page's micro menu link) open the gallery:
-- suite_dataTexts_presets -> "+ Add bar", suite_dataTexts_bar<N>_presets -> that bar's presets.
local function PresetSection(section)
    if section == PAGE .. "_presets" then return "add" end
    local bar = tonumber(section:match("^" .. PAGE .. "_bar(%d+)_presets$") or "")
    if bar and ValidScope("bar" .. bar) then return bar end
end

-- Wraps the editor's resolver: a preset id opens the gallery overlay, any other id closes it.
local function InstallResolver(ctx)
    local entry = ctx.entry
    if not entry then return end
    local resolve = HM.GetMissingSectionResolver(entry)
    HM.SetMissingSectionResolver(entry, function(section)
        if type(section) ~= "string" or P.Combat() then return nil end
        local target = PresetSection(section)
        if not target then
            Page.CloseGallery()
            local mod = Mod()
            if not mod.hostState.pending then
                local _, group, info = Registry.LegacyTarget(section)
                if info and info.bar and mod.nav.RevealSection(section) then
                    local panel = mod.allSettings.Current(mod.nav.ui)
                    local shown = panel and panel.groups[group]
                    return shown and shown.frame or mod.nav.ui.inspector
                end
            end
            return resolve and resolve(section) or nil
        end
        if not Page.OpenGallery(target ~= "add" and target or nil) then return nil end
        return Mod().overlay.frame
    end)
end

function Shell.Build(ctx)
    Registry.Sync()
    local ui = BuildEditor(ctx)
    InstallResolver(ctx)
    return ui
end

-- The section an old search target or link opens (P.DataTextSearchTarget kept for Menu/Search.lua).
function P.DataTextSearchTarget(rule)
    local mod = Mod()
    if not mod.nav then return nil end
    return mod.nav.SearchTarget(rule)
end

Adapter.Editors = Editors.EDITORS
Adapter.BasicsRows = Editors.BASICS
local _, registered = P.EditorShell.Register(ID, Registry.spec, Adapter)
registered.rows.OVERLAY_TITLES.addBar, registered.rows.OVERLAY_TITLES.presets = "Add bar", "Apply preset to this bar"
Shell.adapter = Adapter

P.Suite.HostBridge.RegisterPageBack(M, PAGE, function()
    if GalleryOpen() then return Page.CloseGallery end
end)
