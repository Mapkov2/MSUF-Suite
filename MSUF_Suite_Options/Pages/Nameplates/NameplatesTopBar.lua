local _, P = ...
-- The Nameplates page's top bar (plan D7), right of the tabs (NameplatesWorkspace.Header, the shared
-- Menu/EditorTopBar.lua header), as drawn: Layout, "Reset Enemy" and "Copy…" on a plate type's tab, Layout alone
-- on All nameplates. "Reset Enemy" opens a menu: the plate type's reset, the bar and castbar texture resets and
-- Layout templates (they were in More). Compare plate types is the All nameplates tab now. All nameplates has the
-- big module switch at the edge instead (Menu/ModuleSwitch.lua), with Layout left of it.
-- The page search is the field under "Parts" (Menu/ElementListSearch.lua).
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PAGE, ID = "suite_nameplates", "nameplates"
local TopBar = {}
P.NameplatesTopBar = TopBar
local GAP, EDGE, TOP, HEIGHT = 6, 12, -14, 24
local COPY_LABEL, RESET_LABEL, MIN_WIDTH, PADDING = "Copy…", "Reset %s", 72, 26
local KINDS = { "enemy", "neutral", "friendly", "friendlyNpc" }
local RESETS = { { "bars", "Reset nameplate bars" }, { "cast", "Reset nameplate castbar textures" } }

local function Workspace() return P.NameplatesWorkspace end

-- Captions keep their widest translation whole.
local function TextWidth(text)
    local probe = TopBar.measure
    if not probe then
        probe = UIParent:CreateFontString(nil, "OVERLAY")
        probe:Hide()
        TopBar.measure = probe
    end
    if not (T.ApplyMenuFont and T.ApplyMenuFont(probe, nil, "card") ~= false and probe:GetFont()) then
        probe:SetFontObject("GameFontHighlightSmall")
    end
    probe:SetText(text)
    local measure = probe.GetUnboundedStringWidth or probe.GetStringWidth
    return math.ceil(measure(probe) or 0)
end

function TopBar.ResetCaption(kind)
    local label = Workspace().Label(kind)
    -- Core also uses "Reset %s" for completed resets and "Enemy" for a reaction.
    local host = P.Suite.HostBridge.Namespace()
    local action = host and host.LOCALE == "deDE" and rawget(P.Suite.L, "msufsuite.nameplates.resetAction")
    if action then return action:format(Tr(label == "Enemy" and "enemy" or label)) end
    return Tr(RESET_LABEL):format(Tr(label))
end

function TopBar.ResetWidth()
    local width = MIN_WIDTH
    for _, kind in ipairs(KINDS) do width = math.max(width, TextWidth(TopBar.ResetCaption(kind)) + PADDING) end
    return width
end

function TopBar.CopyWidth() return math.max(MIN_WIDTH, TextWidth(Tr(COPY_LABEL)) + PADDING) end

-- The two buttons or the module switch, and their gaps (the tabs end left of them and of Layout).
function TopBar.Room()
    local copy, switch = TopBar.CopyWidth(), P.ModuleSwitch
    local buttons = copy + GAP + TopBar.ResetWidth()
    if switch.Has(PAGE) then buttons = math.max(buttons, switch.Width(PAGE)) end
    return EDGE + buttons + GAP, copy
end

-- The tab shown: the buttons of a plate type, the module switch on All nameplates, none on Personal (Layout moves
-- to the edge).
function TopBar.RefreshTab(ui)
    local kind = Workspace().Tab() == Workspace().Kind()
    local switch = ui.enableSwitch
    if switch then P.W.SetControlShown(switch, Workspace().Tab() == Workspace().ALL) end
    if ui.copy then ui.copy:SetShown(kind) end
    if ui.reset then
        ui.reset:SetShown(kind)
        P.SetButtonText(ui.reset, TopBar.ResetCaption(Workspace().Kind()))
    end
    local anchor = ui.copyAnchor
    if anchor then
        anchor:ClearAllPoints()
        if kind and ui.reset then anchor:SetPoint("RIGHT", ui.reset, "LEFT", 0, 0)
        elseif switch and switch:IsShown() then anchor:SetPoint("RIGHT", switch.text, "LEFT", 0, 0)
        else anchor:SetPoint("TOPRIGHT", ui.copyAnchor:GetParent(), "TOPRIGHT", -EDGE + GAP + 1, TOP) end
    end
end
TopBar.RefreshCopy = TopBar.RefreshTab

---------------------------------------------------------------- the Reset menu
-- The settings the plate type's tab shows (the editor registry's parts and groups on that scope) that no other
-- plate type's tab shows: a setting shared with another type (castbar textures, aura rows, Friendly NPCs on the
-- friendly side) stays.
function TopBar.KindRules(kind)
    local registry, catalog, shownBy = P.EditorRegistry.Get(ID), P.catalog[ID].rules, {}
    for _, scope in ipairs(KINDS) do
        for _, part in ipairs(registry.PartsFor(scope)) do
            for _, group in ipairs(part.groups) do
                for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
                    local shown = shownBy[key] or {}
                    shownBy[key], shown[scope] = shown, true
                end
            end
        end
    end
    local rules = {}
    for key, shown in pairs(shownBy) do
        local rule, only = catalog[key], shown[kind] == true
        for _, scope in ipairs(KINDS) do
            if scope ~= kind and shown[scope] then only = false end
        end
        if only and rule and not rule.cvar and not rule.previewOnly then rules[#rules + 1] = rule end
    end
    return rules
end

-- Every setting of the plate type back to its default, after a question; one undo step.
local function ResetKind(kind)
    local rules = TopBar.KindRules(kind)
    P.Confirm("nameplates.resetKind", Tr("Reset %s to defaults?"):format(Tr(Workspace().Label(kind))),
        function() P.ResetRules(ID, rules) end)
end

local function ResetAll()
    if P.Combat() then return end
    P.Confirm("nameplates.resetAll", Tr("Reset all nameplate types and shared settings to defaults?"), function()
        if P.Combat() then return end
        local ok = P.WithHistory(Tr("Reset all nameplates"), "page:reset:" .. PAGE, function() return P.S.Reset(ID) end)
        if ok then P.Refresh() end
    end)
end

local function ResetMenu(ui, button, menu)
    local kind = Workspace().Kind()
    menu:CreateButton(TopBar.ResetCaption(kind), function() ResetKind(kind) end)
    if ui.preview and ui.preview.mod.spec.homes then
        menu:CreateButton(Tr("Reset all nameplates"), ResetAll)
    end
    -- The two resets MSUF's Bars and Castbar pages had for the Suite's rows (they ask first, one undo step).
    for _, reset in ipairs(RESETS) do
        menu:CreateButton(Tr(reset[2]), function() P.NameplateBarTextures.ConfirmReset(reset[1]) end)
    end
    local preview = ui.preview
    if preview then
        local templates = menu:CreateButton(Tr("Layout templates"), function()
            P.NameplatesLayoutTemplates.Open(preview, button)
        end)
        if templates and templates.SetEnabled and not P.NameplatesLayoutTemplates.Available(preview) then
            templates:SetEnabled(false)
        end
    end
end

local function BuildReset(ui, head)
    local button = P.W.RoleButton and P.W.RoleButton(head, TopBar.ResetCaption(Workspace().Kind()), "destructive",
        TopBar.ResetWidth(), HEIGHT) or T.Button(head, TopBar.ResetCaption(Workspace().Kind()), TopBar.ResetWidth(), HEIGHT)
    HM.SkipHistoryCheckpoint(button)
    button:SetPoint("RIGHT", ui.copy, "LEFT", -GAP, 0)
    button:SetScript("OnClick", function(self)
        if P.Combat() then return end
        P.AnchoredContextMenu(self, function(_, menu) ResetMenu(ui, self, menu) end)
    end)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(button, P.Meta(PAGE, ID, "view.reset", "ephemeral"), "Reset", "button")
    end
    ui.reset = button
    return button
end

local function BuildCopy(ui, head, width)
    -- Green like the ActionBars copy: it is the page's main action.
    local copy = P.W.RoleButton and P.W.RoleButton(head, Tr(COPY_LABEL), "success", width, HEIGHT)
        or T.Button(head, COPY_LABEL, width, HEIGHT)
    local label = HM.GetControlLabel(copy)
    if label then label:SetWordWrap(false) end
    copy:SetPoint("TOPRIGHT", head, "TOPRIGHT", -EDGE, TOP)
    ui.copy = copy
    return copy
end

-- Builds the right side of the bar in `head` (the page's sticky header); ui.copyAnchor places Layout.
function TopBar.Build(ctx, head, ui)
    local _, copy = TopBar.Room()
    BuildCopy(ui, head, copy)
    BuildReset(ui, head)
    if P.ModuleSwitch.Has(PAGE) then
        local switch = P.ModuleSwitch.Bind(ctx, head, PAGE, P.Meta(PAGE, ID, "enabled", "setting", PAGE .. "_module"))
        switch:SetPoint("TOPRIGHT", head, "TOPRIGHT", -EDGE, TOP + 1)
        ui.enableSwitch = switch
        ui.actionSpec = { switch = { reveal = function() Workspace().Select(ui, Workspace().ALL) end } }
    end
    local anchor = CreateFrame("Frame", nil, head)
    anchor:SetSize(1, HEIGHT)
    ui.copyAnchor = anchor
    TopBar.RefreshTab(ui)
end

-- Plate type tabs carry a dot while a type differs from its Look. No check
-- for that exists yet (a look switches to Custom on the first edit), so the
-- dot waits for TopBar.Differs(kind) from another package.
function TopBar.PaintDots(ui)
    local differs, buttons = TopBar.Differs, ui.selector and ui.selector.buttons
    if type(differs) ~= "function" or type(buttons) ~= "table" then return end
    for index, kind in ipairs(KINDS) do
        local button = buttons[index + 1] -- after All nameplates
        if button then
            if not button.kindDot then
                button.kindDot = button:CreateTexture(nil, "OVERLAY")
                button.kindDot:SetSize(5, 5)
                button.kindDot:SetPoint("TOPRIGHT", button, "TOPRIGHT", -4, -4)
                local accent = T.colors.accent or T.colors.text
                button.kindDot:SetColorTexture(accent[1], accent[2], accent[3], 1)
            end
            button.kindDot:SetShown(differs(kind) == true)
        end
    end
end
