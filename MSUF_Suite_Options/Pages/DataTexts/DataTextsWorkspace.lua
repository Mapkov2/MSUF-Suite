local _, P = ...
local W, M, T, Tr, HM = P.W, P.M, P.T, P.Tr, P.HM
local PAGE, ID = "suite_dataTexts", "dataTexts"
local function HoverBar(item)
    local runtime = P.S.instances[ID]
    if runtime then runtime:SetDeleteHover(item and item.bar) end
end

local DELETE_BARS = { title = Tr("Delete bars"), action = Tr("Delete selected bars"),
    key = "datatext-delete-bars", question = Tr("Delete these bars?"), hover = HoverBar }
local Page = { selectedBar = 1, selections = {} }
P.DataTextPage = Page
-- What stays of the old bar workspace once the page runs on the editor shell
-- (DataTextsShell.lua): bar names, adding and removing bars, the micro menu
-- links and the gallery buttons. The shell owns the workspace state.
local function WorkspaceState() return Page.WorkspaceState() end

local function OpenMenuTarget(page, id, key, kind, section)
    local bridge = M.SearchBridge
    if not bridge or not bridge.OpenSearchTarget then return end
    bridge.OpenSearchTarget(page, "", nil, nil, {}, P.Meta(page, id, key, kind, section))
end

local MENU_ACTION = { role = "success", fontRole = "heading", height = 48, wrap = true }
local function OpenMicroMenuPreset()
    OpenMenuTarget(PAGE, ID, "preset.microMenu", "action", PAGE .. "_presets")
end

function Page.MicroMenuPresetLink(ctx, body, y, width, prepare)
    if not ctx.searchRows then
        local question = P.Text(body, "Prefer a single menu button?", 16, y - 8, width, nil, P.T.EditorRole("editorSection", "heading"))
        y = y - math.max(20, math.ceil(question:GetStringHeight() or 20)) - 14
        local help = P.Text(body, "Opens the same game menus as the Modern data bar.", 16, y, width, nil, "section")
        y = y - math.max(18, math.ceil(help:GetStringHeight() or 18)) - 12
    end
    local button = P.SkinSearchButton(ctx, body, "Open the micro menu button preset", 16, y, width,
        OpenMicroMenuPreset, function() return P.Suite.Client.AddOnEnabled("MSUF_Suite_DataTexts") end,
        P.Meta("suite_skin", "skin", "micro.dataTexts", "action", "suite_skin_micro"), MENU_ACTION)
    if button then HM.SetSearchTargetPrepare(button, prepare) end
    return y - (button and button:GetHeight() or MENU_ACTION.height) - 14
end

function Page.OpenMicroMenuSkin()
    OpenMenuTarget("suite_skin", "skin", "skins.microMenu", "setting", "suite_skin_micro")
end

-- A bar the player cleared the name of reads "Bar N", as in Edit Mode, layer
-- overview and search (NS.DataTextBarName).
function Page.BarName(bar)
    return P.Suite.DataTextBarName(P.S.Config(ID), bar)
end

function Page.OpenBarRename(bar)
    if P.Combat() or not bar then return nil end
    local current = Page.BarName(bar)
    local dialog = P.AskText("datatext-rename-bar", Tr("Rename bar"), function(text)
        P.Set(ID, "bar" .. bar .. "Name", P.Suite.DataTextCleanBarName(text, 64))
    end, 64, 64)
    local edit = dialog and dialog:GetEditBox()
    if edit then
        edit:SetText(current)
        edit:HighlightText()
    end
    return dialog
end
local barRevision = 0

-- A page button with its search identity (the preset gallery's cards).
function Page.Button(ctx, body, label, x, y, width, click, key, section, _, enabled)
    return P.Button(ctx, body, label, x, y, width, click, enabled or function() return true end,
        P.Meta(PAGE, ID, key, "action", section))
end

-- Both lists follow bar ID order. Compare the raw names without formatting labels on every color write.
local function ColorTabsChanged(tabs, bars)
    if #tabs ~= #bars then return true end
    local config = P.S.Config(ID)
    for i = 1, #bars do
        local tab = tabs[i]
        if tab.bar ~= bars[i] or tab.name ~= config[tab.key] then return true end
    end
end

local function Rebuild(page)
    local rebuilt = M.activeKey == page and M.RebuildPageKeepingScroll and M.RebuildPageKeepingScroll(page)
    if not rebuilt and M.InvalidatePage then M.InvalidatePage(page) end
end
-- The configured bars changed (added, removed, another profile, a bar's own style, the places a
-- bar lists): the registry registers its scopes again and the open page rebuilds with them.
-- MSUF's Colors page follows the bars and names its tabs were built for (Menu/Colors.lua).
function P.RefreshDataTextPageShape()
    local registry = P.DataTextsRegistry
    if P.Combat() or not registry then return end
    local changed = registry.Sync()
    if Page.colorTabs and ColorTabsChanged(Page.colorTabs, registry.Bars()) then
        Page.colorTabs = nil
        Rebuild("opt_colors")
    end
    if not changed then return end
    barRevision = barRevision + 1
    -- The part the editor shows stays selected (an own style switched on, data added to a place).
    P.DataTextsShell.Remember()
    Rebuild(PAGE)
end

function Page.ChangeBars(values, bar)
    local state = WorkspaceState()
    local previous, previousView = Page.selectedBar, state.key
    if bar then Page.selectedBar = bar end
    state.key = bar
    if P.SetMany(ID, values) then return true end
    Page.selectedBar, state.key = previous, previousView
    return false
end

local function RemoveBars(ids, removed)
    local kept, values, nextBar = {}, {}, nil
    for _, bar in ipairs(ids) do
        if removed[bar] then
            values["bar" .. bar .. "Enabled"] = false
        else
            kept[#kept + 1] = bar
            if not nextBar and bar > Page.selectedBar then nextBar = bar end
        end
    end
    values.barIds = #kept > 0 and table.concat(kept, ",") or "0"
    local selected = Page.selectedBar
    if removed[selected] then selected = nextBar or kept[#kept] end
    Page.ChangeBars(values, selected)
end

function Page.OpenBarRemoval(anchor, selected)
    if P.Combat() then return end
    local config = P.S.Config(ID)
    local ids, revision = P.Suite.DataTextBarIDs(config), barRevision
    local signature, rows = table.concat(ids, ","), {}
    for _, bar in ipairs(ids) do
        local name = Page.BarName(bar)
        rows[#rows + 1] = { bar = bar, name = name, text = name .. "  #" .. bar, selected = bar == selected }
    end
    P.OpenDeletePicker(anchor, rows, DELETE_BARS, function(picks)
        if config ~= P.S.Config(ID) or revision ~= barRevision
            or signature ~= table.concat(P.Suite.DataTextBarIDs(config), ",") then return end
        local removed = {}
        for _, item in ipairs(picks) do
            if Page.BarName(item.bar) ~= item.name then return end
            removed[item.bar] = true
        end
        RemoveBars(ids, removed)
    end)
end
