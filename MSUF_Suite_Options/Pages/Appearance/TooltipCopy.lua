local _, P = ...
-- The tooltip kinds are the editor's scopes (the top bar's tabs, TooltipsRegistry.lua),
-- the way Nameplates lists Enemy, Neutral and Friendly; "Copy Items to…" (a top bar
-- action) hands one kind's own settings to another (not from All tooltips: nothing there is one kind's). Only what the profile stores per kind is
-- copied: the type's style, and the content order of unit and creature
-- tooltips. The look every kind shares (the card, the bars, the colors) and the
-- detail switches (one key for every kind) are never written.
local M, HM, Tr, Kit = P.M, P.HM, P.Tr, P.SkinPageKit
local DETAILS, ALL_SCOPE, PAGE = "tooltipDetails", "all", "suite_tooltips"
local Copy = {}
P.TooltipKinds = Copy

-- The kinds, in the order of their buttons; the labels are the samples' own.
Copy.KINDS = {
    { id = "item", label = "Items" }, { id = "spell", label = "Spells" }, { id = "unit", label = "Units" },
    { id = "creature", label = "Enemy unit" }, { id = "quest", label = "Quests" }, { id = "loot", label = "Loot" },
}
Copy.LABELS = {}
for _, kind in ipairs(Copy.KINDS) do Copy.LABELS[kind.id] = kind.label end

-- What the copy can hand over (Copy.Plan decides per pair of kinds).
Copy.CATEGORIES = {
    { key = "style", label = "Tooltip styles by type" },
    { key = "order", label = "Tooltip content order" },
}
-- Creature shares the unit's style, so it is no style kind of its own.
local STYLE_KINDS = { item = true, spell = true, unit = true, quest = true, loot = true }

-- What the copy writes: styles = { [kind] = "custom" | "suite" }, order = { key = value }
-- for the categories in `selected`; `available` names the categories that have
-- something to hand over for this pair.
function Copy.Plan(preview, source, target, selected)
    local plan, available = { styles = {}, order = {} }, {}
    if source == target then return plan, available end
    if STYLE_KINDS[source] and STYLE_KINDS[target] then
        available.style = true
        local value = preview.card.TypeStyle(source)
        -- A target that already resolves to it keeps its own setting (an "inherit" stays one).
        if selected.style and preview.card.TypeStyle(target) ~= value then plan.styles[target] = value end
    end
    local Content = P.Suite.TooltipContent
    local unitOrder, creatureOrder = P.Get(DETAILS, Content.Fields.unit), P.Get(DETAILS, Content.Fields.creature)
    if source == "unit" and target == "creature" then
        available.order = true
        if selected.order then
            plan.order[Content.Fields.creature] = unitOrder == "" and "" or table.concat(Content.Order("creature", unitOrder), ",")
        end
    elseif source == "creature" and target == "unit" and creatureOrder ~= "" then
        available.order = true
        if selected.order then plan.order[Content.Fields.unit] = table.concat(Content.Order("unit", creatureOrder), ",") end
    end
    return plan, available
end

-- Applies the copy in one undo step; says so when nothing differs.
function Copy.Apply(preview, source, target, selected)
    if P.Combat() or source == target then return false end
    local plan = Copy.Plan(preview, source, target, selected)
    for field, value in pairs(plan.order) do
        if P.Get(DETAILS, field) == value then plan.order[field] = nil end
    end
    local style = plan.styles[target]
    if not style and not next(plan.order) then
        if M.ShowStatusFeedback then M.ShowStatusFeedback(Tr("Nothing was copied."), "warning", 2) end
        return false
    end
    local caption = Tr("Tooltip settings")
    if M.HistoryStepLabel then
        local what = Tr(style and "Tooltip styles by type" or "Tooltip content order")
        caption = P.TranslatedStepLabel(Tr("Copied to %s"):format(Tr(Copy.LABELS[target])) .. " · " .. what)
    end
    return P.WithHistory(caption, "suite:tooltips.copy", function()
        if style then
            local field = target == "creature" and "unitStyle" or target .. "Style"
            local label = Tr(Copy.LABELS[target])
            if Kit.Change(preview.skin, label, "theme.tooltipLayout." .. field, function()
                return preview.card.SetTypeStyle(target, style)
            end) == false then return false end
        end
        if next(plan.order) then return P.SetMany(DETAILS, plan.order) ~= false end
        return true
    end) ~= false
end

local function KindLabel(kind) return Tr(Copy.LABELS[kind]) end

-- The popup lays its targets out in one row and does not wrap them. Each target is as wide as the
-- translated name needs, and the popup as wide as the five that show at once (every kind but the
-- source); beyond the largest popup the targets shrink together. `names` = { { id, text } }, `measure`
-- = the width a target needs for a text. Returns the width of every target and the popup's width.
local TARGET_GAP, TARGET_MARGIN, TARGET_MIN, POPUP_MIN, POPUP_MAX = 6, 16, 64, 430, 720
function Copy.PopupLayout(names, measure)
    local widths, sum, narrowest = {}, 0, math.huge
    for _, name in ipairs(names) do
        local width = math.max(TARGET_MIN, math.ceil(measure(name.text)))
        widths[name.id], sum, narrowest = width, sum + width, math.min(narrowest, width)
    end
    local gaps, row = (#names - 2) * TARGET_GAP, sum - narrowest
    local room = POPUP_MAX - 2 * TARGET_MARGIN - gaps
    if row > room then
        for id, width in pairs(widths) do widths[id] = math.floor(width * room / row) end
        row = room
    end
    return widths, math.max(POPUP_MIN, row + gaps + 2 * TARGET_MARGIN)
end

-- Wires the button to the shared Copy popup. Without one (an older host) the
-- button opens a menu of the kinds, which copies everything it can.
local function BuildPopup(ctx, head, button, preview)
    HM.SkipHistoryCheckpoint(button)
    local choice, categories, all, aim = {}, {}, {}, {}
    local targets = {}
    for index, kind in ipairs(Copy.KINDS) do targets[index] = kind.id end
    for _, category in ipairs(Copy.CATEGORIES) do choice[category.key], all[category.key] = true, true end
    local function Aim(kind)
        local shown = preview()
        aim.kind = kind
        categories = select(2, Copy.Plan(shown, Copy.Current(shown), kind, all))
    end
    local shared = M.UnitSectionsShared
    if not (shared and shared.MakeScopeCopyPopup) then
        button:SetScript("OnClick", function(anchor)
            if P.Combat() then return end
            local from = Copy.Current(preview())
            P.ContextMenu(anchor, function(_, menu)
                for _, kind in ipairs(Copy.KINDS) do
                    if kind.id ~= from then
                        menu:CreateButton(KindLabel(kind.id), function() Copy.Apply(preview(), from, kind.id, all) end)
                    end
                end
            end)
        end)
        return
    end
    local names, measure = {}, P.T.MeasureTabWidth
    for index, kind in ipairs(Copy.KINDS) do names[index] = { id = kind.id, text = KindLabel(kind.id) } end
    local widths, width = Copy.PopupLayout(names, function(text) return measure and measure(text, TARGET_MIN) + 4 or 112 end)
    local popup = shared.MakeScopeCopyPopup(button, {
        controlDomain = "suite", controlPageKey = ctx.key, controlPath = "tooltips.copy", width = width,
        targetWidth = 112, targetWidths = widths, categoryWidth = 184, categoryColumnWidth = 215,
        copyTitle = Tr("Tooltips"),
        onPair = function(from, to) categories = select(2, Copy.Plan(preview(), from, to, all)) end,
        categories = Copy.CATEGORIES, scopes = choice, targets = targets,
        sourceKey = function() return Copy.Current(preview()) end, sourceLabel = KindLabel, targetLabelText = KindLabel,
        selectedTarget = function() return aim.kind end, onTargetClick = Aim,
        isTargetVisible = function(kind, from) return kind ~= from end,
        isCategoryAvailable = function(key) return categories[key] == true end,
        runLabel = "Copy selected", runWidth = 128,
        onRun = function(api, panel)
            local from, to = Copy.Current(preview()), aim.kind
            if api and api.from then from, to = api.source, api.target end
            if to and Copy.Apply(preview(), from, to, choice) then
                if M.ShowStatusFeedback then M.ShowStatusFeedback(Tr("Copied to %s"):format(KindLabel(to)), "ok", 1.8) end
                panel:Hide()
            end
        end,
    })
    button:SetScript("OnClick", function(anchor)
        if P.Combat() then return end
        local from = Copy.Current(preview())
        Aim(aim.kind and aim.kind ~= from and aim.kind or from == targets[1] and targets[2] or targets[1])
        popup.Show(anchor)
    end)
    head:HookScript("OnHide", popup.Hide)
    return popup
end

-- The kind the editor shows (its scope).
function Copy.Current()
    local mod = P.EditorRegistry.Module("tooltipAppearance")
    return P.EditorRegistry.Scope(mod) or "item"
end

-- The button names the shown kind ("Copy Items to…") and waits on All tooltips and in combat.
function Copy.Gate()
    local button, current = Copy.button, Copy.Current()
    if not button then return end
    button:SetShown(current ~= ALL_SCOPE)
    Copy.reset:SetShown(current == "unit")
    Copy.reset:SetEnabled(not P.Combat())
    P.SetButtonText(button, current == "unit" and Tr("Copy...") or P.EditorTopBar.CopyCaption(current ~= ALL_SCOPE and KindLabel(current) or nil))
    if Copy.shell.fitHeader then Copy.shell.fitHeader() end
    button:SetEnabled(current ~= ALL_SCOPE and not P.Combat())
end

-- A tab change closes the copy popup (its source kind changed) and gates the button.
function Copy.Refresh()
    if Copy.popup then Copy.popup.Hide() end
    Copy.Gate()
end

-- The kinds' labels, for the copy button's widest caption.
local function Labels()
    local labels = {}
    for index, kind in ipairs(Copy.KINDS) do labels[index] = KindLabel(kind.id) end
    return labels
end

-- The top bar's "Copy Items to…" (EditorShell.Attach's actions).
-- `source` = fn -> { card, skin } (the tooltip card the copy reads and writes).
-- Units and Enemies share their style, bars and some lines. Reset only Units' own settings.
local function ResetUnits()
    if P.Combat() or Copy.Current() ~= "unit" then return end
    local mod = P.EditorRegistry.Module("tooltipAppearance")
    local registry, keys, shared = mod.registry, {}, {}
    local part = registry.Part("lines")
    for _, scope in ipairs({ "creature", "unit" }) do
        for _, group in ipairs(registry.GroupsFor(part, scope)) do
            for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
                if scope == "creature" then shared[key] = true
                elseif not shared[key] and mod.rows.Changed(key) then keys[#keys + 1] = key end
            end
        end
    end
    if #keys > 0 then
        P.WithHistory(Tr("Reset Units"), "suite:tooltips.resetUnits", function() return mod.rows.Reset(keys) end)
    end
end

function Copy.Actions(ctx, head, source, shell)
    local copy = P.EditorTopBar.CopyButton(head, Labels())
    local reset = P.Button(ctx, head, Tr("Reset Units"), 0, 0, 112, ResetUnits, nil, nil, { role = "danger" })
    local spec = { buttons = { { id = "reset" }, { id = "copy" } } }
    shell.topActions = { reset = reset, copy = copy }
    -- The page's module switch (Menu/ModuleSwitch.lua) on All tooltips; the header fit puts it at the edge.
    if P.ModuleSwitch.Has(PAGE) then
        local switch = P.ModuleSwitch.Bind(ctx, head, PAGE)
        spec.switch = { page = PAGE, shown = function() return Copy.Current() == ALL_SCOPE end }
        shell.topActions.switch, shell.enableSwitch = switch, switch
    end
    shell.actionSpec = spec
    local popup = BuildPopup(ctx, head, copy, source)
    local function Activate()
        Copy.shell, Copy.button, Copy.reset, Copy.popup = shell, copy, reset, popup
        Copy.Gate()
    end
    head:HookScript("OnShow", Activate)
    Activate()
    M.TrackRefresh(ctx, Copy.Gate)
    Copy.Gate()
    return copy
end
