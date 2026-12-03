local _, P = ...
-- The tooltip kinds are the editor's scopes (the top bar's tabs, TooltipsRegistry.lua),
-- the way Nameplates lists Enemy, Neutral and Friendly; Copy settings to (a top bar
-- action) hands one kind's own settings to another (not from All tooltips: nothing there is one kind's). Only what the profile stores per kind is
-- copied: the type's style, and the content order of unit and creature
-- tooltips. The look every kind shares (the card, the bars, the colors) and the
-- detail switches (one key for every kind) are never written.
local W, M, HM, Tr, Kit = P.W, P.M, P.HM, P.Tr, P.SkinPageKit
local DETAILS, ALL_SCOPE = "tooltipDetails", "all"
local Copy = {}
P.TooltipKinds = Copy

-- The kinds, in the order of their buttons; the labels are the samples' own.
Copy.KINDS = {
    { id = "item", label = "Items" }, { id = "spell", label = "Spells" }, { id = "unit", label = "Units" },
    { id = "creature", label = "Enemy unit" }, { id = "quest", label = "Quests" }, { id = "loot", label = "Loot" },
}
Copy.LABELS = {}
for _, kind in ipairs(Copy.KINDS) do Copy.LABELS[kind.id] = kind.label end

-- What Copy settings to can hand over (Copy.Plan decides per pair of kinds).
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
    return P.WithHistory(Tr("Tooltip settings"), "suite:tooltips.copy", function()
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
        categories = Copy.CATEGORIES, scopes = choice, targets = targets,
        sourceKey = function() return Copy.Current(preview()) end, sourceLabel = KindLabel, targetLabelText = KindLabel,
        selectedTarget = function() return aim.kind end, onTargetClick = Aim,
        isTargetVisible = function(kind, from) return kind ~= from end,
        isCategoryAvailable = function(key) return categories[key] == true end,
        runLabel = "Copy Selected", runWidth = 128,
        onRun = function(_, panel)
            if aim.kind and Copy.Apply(preview(), Copy.Current(preview()), aim.kind, choice) then
                if M.ShowStatusFeedback then M.ShowStatusFeedback(Tr("Copied to %s"):format(KindLabel(aim.kind)), "ok", 1.8) end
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

-- A green button wide enough for its translated caption.
local function CopyButton(head)
    local label = "Copy settings to"
    local button = W.RoleButton and W.RoleButton(head, label, "success", 120, 24) or P.T.Button(head, label, 120, 24)
    local text = HM.GetControlLabel(button)
    if text then
        text:SetWordWrap(false)
        local measure = text.GetUnboundedStringWidth or text.GetStringWidth
        button:SetWidth(math.max(120, math.ceil(measure(text) or 0) + 26))
    end
    button:SetPoint("TOPRIGHT", head, "TOPRIGHT", -12, -14)
    return button
end

-- The kind the editor shows (its scope).
function Copy.Current()
    local mod = P.EditorRegistry.Module("tooltipAppearance")
    return P.EditorRegistry.Scope(mod) or "item"
end

-- The button waits on All tooltips and in combat.
function Copy.Gate()
    if Copy.button then Copy.button:SetEnabled(Copy.Current() ~= ALL_SCOPE and not P.Combat()) end
end

-- A tab change closes the copy popup (its source kind changed) and gates the button.
function Copy.Refresh()
    if Copy.popup then Copy.popup.Hide() end
    Copy.Gate()
end

-- The top bar's Copy settings to (EditorShell.Attach's actions).
-- `source` = fn -> { card, skin } (the tooltip card the copy reads and writes).
function Copy.Actions(ctx, head, source)
    local copy = CopyButton(head)
    Copy.button = copy
    Copy.popup = BuildPopup(ctx, head, copy, source)
    M.TrackRefresh(ctx, Copy.Gate)
    Copy.Gate()
    return copy
end
