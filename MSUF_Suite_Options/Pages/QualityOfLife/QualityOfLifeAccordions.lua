local _, P = ...
local V, W, HM, Tr = P.QoLView, P.W, P.HM, P.Tr
local RESET_SEARCH = "qolSectionReset"
-- Picker and placement controls own hidden rules excluded from allRules.
local SECTION_RESET_EXTRAS = {
    actionTracker = { "frameAnchor" },
    battleRes = { "frameAnchor" },
    cursorEffects = { "gcdOutside" },
    fishingComfort = { "rod", "lure" },
    groupFinderTools = { "activities" },
    dungeonPortals = { "customPortals" },
    lootRolls = {}, lootWindow = {},
}
for _, element in ipairs(P.Suite.LootRollElements) do
    local keys = SECTION_RESET_EXTRAS.lootRolls
    keys[#keys + 1], keys[#keys + 2] = element.xKey, element.yKey
end
for _, layer in ipairs(P.catalog.lootWindow.layers) do
    if not layer.fixed then
        local keys = SECTION_RESET_EXTRAS.lootWindow
        keys[#keys + 1], keys[#keys + 2] = layer[1] .. "X", layer[1] .. "Y"
    end
end
-- Rows of another module drawn in the section (P.BuildQoLComfortActions). That module's switch stays, like the section's.
local SECTION_RESET_GUESTS = {
    dailyComfort = { id = "parallelWindows", keys = { "windowLimit" } },
}

local function ResetSection(group, rules)
    local extras, guest = SECTION_RESET_EXTRAS[group.id], SECTION_RESET_GUESTS[group.id]
    if not guest then return P.ResetRules(group.id, rules, nil, extras) end
    -- One click: one undo step, and one refresh of the page after both.
    return P.WithHistory("Reset section", "suite:" .. group.id .. ".section-reset", function()
        return P.S.ResetKeys(guest.id, P.CollectResetValues(guest.id, nil, nil, guest.keys))
            and P.ResetRules(group.id, rules, nil, extras)
    end)
end

local function ResetMeta(group, sectionId)
    return P.Meta(V.GetFeaturePage(group), group.id, "action.reset." .. group.switch, "action", sectionId)
end

function V.FeatureTitle(group)
    local title = Tr(group.title)
    if group.title:match(" %(Retail.-%)$") or group.title:match(" %(Forever%)$") then
        -- Chinese writes it in full-width brackets without a space, Korean at times without the space.
        title = title:match("^(.+)\239\188\136.+\239\188\137$") or title:gsub(" ?%b()$", "")
    end
    return title
end

-- A helper of the other client (its title's client suffix) gives the one N12 reason; any other reason
-- (class, addon, conflict) stays its own.
local function UnavailableReason(group, why)
    local client, forever = group.title:match(" %((%a+)[^)]*%)$"), P.Suite.Client.isForever
    if client == "Retail" and forever or client == "Forever" and not forever then return Tr("Not available on this client.") end
    return P.Suite.StatusText(why, Tr)
end

-- An unavailable helper's title is muted, with the reason after it.
local function RefreshTitle(ctx, group, label)
    P.M.TrackRefresh(ctx, function()
        local ok, why = P.Available(group.id)
        local title = V.FeatureTitle(group)
        if not ok and why then title = Tr("%s: %s"):format(title, UnavailableReason(group, why)) end
        label:SetAlpha(ok and 1 or 0.55)
        P.SetTranslatedText(label, title)
    end)
end

local function Reveal(ui, panel, record, force, expand)
    if P.Combat() or not ui:SelectCategory(panel.category.id) then return nil end
    ui.retained = record.group
    ui:Layout()
    if not record.hasDetails or expand == false then return record.row end
    local entry = HM.GetSectionEntry(record.body)
    if force == false then
        entry.SetOpenByUser(not entry.open)
    else
        W.FocusCollapsibleSection(record.body, { scroll = false, flash = false })
    end
    if entry.open then P.EnsureSectionContent(record.body) end
    return record.body
end

local function BuildSimple(ui, panel, record)
    local row = P.Suite.HostBridge.MenuFlowSection(panel.builder, 32, 8)
    local c = P.T.colors
    local rule = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 24, 0)
    rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -16, 0)
    rule:SetHeight(1)
    rule:SetColorTexture((c.borderSoft or c.border)[1], (c.borderSoft or c.border)[2], (c.borderSoft or c.border)[3], 0.35)
    local hover = row:CreateTexture(nil, "BACKGROUND", nil, 0)
    hover:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -1)
    hover:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -12, 1)
    hover:SetColorTexture((c.text or { 1, 1, 1 })[1], (c.text or { 1, 1, 1 })[2], (c.text or { 1, 1, 1 })[3], 0.05)
    hover:Hide()
    row:EnableMouse(true)
    row:HookScript("OnEnter", function() hover:Show() end)
    row:HookScript("OnLeave", function() hover:Hide() end)
    local label = P.T.Font(row, "GameFontHighlightSmall", V.FeatureTitle(record.group), P.T.colors.text, "caption")
    label:SetPoint("LEFT", row, "LEFT", 30, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -88, 0)
    label:SetJustifyH("LEFT")
    local toggle = W.SwitchAt(row, Tr(record.group.title), 0, 0, 0, "HIDDEN")
    toggle:ClearAllPoints()
    toggle:SetPoint("RIGHT", row, "RIGHT", -22, 0)
    toggle:HookScript("OnEnter", function() hover:Show() end)
    toggle:HookScript("OnLeave", function() hover:Hide() end)
    record.row, record.toggle = row, toggle
    record.flow = panel.builder.layoutEntries[#panel.builder.layoutEntries]
    record.keywords = V.BindFeatureSwitch(ui.ctx, record.group, record.sectionId,
        function(group) ui.retained = group end, toggle)
    RefreshTitle(ui.ctx, record.group, label)
end

-- Travel has custom actions and interactive previews alongside the standard rows.
-- Gate the rows as well as intercepting clicks. The disclosure animation owns body alpha.
local function BindTravelDetails(ctx, body, record)
    local cover = CreateFrame("Frame", nil, body)
    cover:SetAllPoints(body)
    cover:EnableMouse(true)
    cover:SetScript("OnMouseDown", function()
        if P.T.PlayNeonFlash then P.T.PlayNeonFlash(record.toggle, "warning", { beacon = true, pulses = 2 }) end
    end)
    if P.M.ForwardMenuScrollWheel then
        cover:EnableMouseWheel(true)
        cover:SetScript("OnMouseWheel", function(_, delta) P.M.ForwardMenuScrollWheel(delta) end)
    end
    local shade = cover:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(cover)
    -- The section already dims and gated labels use the disabled text color.
    shade:SetColorTexture(0, 0, 0, 0.14)
    local locked
    P.M.TrackRefresh(ctx, function()
        local off = not V.GroupEnabled(record.group)
        if locked == off then return end
        local gates = P.M.ControlGates
        if gates and gates.Apply and (off or locked) then gates.Apply(body, "suiteTravel", not off) end
        locked = off
        if off then cover:SetFrameLevel(body:GetFrameLevel() + 40) end
        cover:SetShown(off)
    end)
end

local function BuildAccordion(ui, panel, record)
    local group = record.group
    local function Content(body)
        record.details = body
        local width = HM.GetSectionWidth(body) or ui.width
        local function Resize(bottom)
            record.detailHeight = math.max(72, -bottom + 12)
            P.FinishBody(panel.builder, body, bottom)
        end
        local y, height, colors = V.BuildFeatureDetails(ui.ctx, body, group, record.sectionId,
            width, record.sections, record.allRules, record.keywords, Resize)
        record.detailHeight, record.colorShortcut = height, colors
        if record.category == "travel" then BindTravelDetails(ui.ctx, body, record) end
        return y
    end
    local function Shell(body)
        local entry = HM.GetSectionEntry(body)
        record.body, record.row, record.flow = body, entry.outer, entry
        record.keywords, record.toggle = V.BindFeatureSwitch(ui.ctx, group, record.sectionId,
            function(feature) ui.retained = feature end, nil, body)
        if #record.allRules > 0 then
            -- The detail rules leave the feature switch out of the reset.
            local more = P.AttachSectionReset(ui.ctx, body, V.FeatureTitle(group), function()
                return ResetSection(group, record.allRules)
            end)
            if more then
                local meta = ResetMeta(group, record.sectionId)
                meta.searchPrepareKind, meta.searchPrepareValue = RESET_SEARCH, record.sectionId
                meta.prepareExactSearchTarget = function()
                    if not group.reveal(true) then return false end
                    more._msufSuiteOpenSectionPopup()
                    return true
                end
                P.M.RegisterControlMetadata(more, meta, "Reset section", "button")
            end
        end
        HM.SetSectionEnsureVisible(entry, function()
            ui.retained = group
            ui:SelectCategory(panel.category.id)
        end)
        RefreshTitle(ui.ctx, group, entry.label)
    end
    -- Hidden category panels remain hidden until filtering and layout settle.
    record.body = P.LazySection(panel.builder, record.sectionId, V.FeatureTitle(group), false, {
        head = Shell, content = Content, deferWhileHidden = true,
        finish = function(body, y) P.FinishBody(panel.builder, body, y) end,
    })
end

function V.BuildAccordionRecord(ui, panel, group)
    local sections, rules = V.FeatureRules(group)
    local record = { group = group, sectionId = V.FeatureSectionId(group), sections = sections, allRules = rules,
        hasDetails = V.HasDetails(group, rules), category = panel.category.id, tab = group.tab, title = group.title }
    if record.hasDetails then BuildAccordion(ui, panel, record) else BuildSimple(ui, panel, record) end
    record.reveal = function(force, expand) return Reveal(ui, panel, record, force, expand) end
    panel.records[group], ui.rows[record.sectionId] = record, record
    return record
end

-- Old favourites can identify the removed Settings button without a section.
-- Preserve those identities as navigation, including reset-button bookmarks.
local oldActions
local function Actions()
    if oldActions then return oldActions end
    oldActions = {}
    for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
        for _, page in ipairs({ "suite_qualityOfLife", V.GetFeaturePage(feature) }) do
            for _, action in ipairs({ "settings", "reset" }) do
                local meta = P.Meta(page, feature.id, "action." .. action .. "." .. feature.switch,
                    "action", V.FeatureSectionId(feature))
                if meta.controlId then oldActions[meta.controlId] = feature end
            end
        end
    end
    return oldActions
end

function V.ResolveAccordionTarget(_, target)
    local control = target and target.controlId
    if not control or not control:find("action", 1, true) then return end
    local feature = Actions()[control]
    if not feature then return end
    local copy = {}
    for key, value in pairs(target) do copy[key] = value end
    copy.pageKey, copy.sectionId = V.GetFeaturePage(feature), V.FeatureSectionId(feature)
    if target.prepareKind ~= RESET_SEARCH or control ~= ResetMeta(feature, copy.sectionId).controlId then
        copy.controlId, copy.controlPath, copy.identityKey, copy.actionKey, copy.settingKey = nil, nil, nil, nil, nil
    end
    return copy.pageKey, copy, {}
end
P.EditorTargets.QoLAccordions = V.ResolveAccordionTarget
