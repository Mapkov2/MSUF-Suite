local _, P = ...
-- The custom aura groups in the nameplate preview (split from
-- NameplatesAdvancedAuras.lua): each group's sample icons, texts and duration
-- bars as the runtime draws them (P.Suite.NameplateAuraDisplay's plan), and
-- the live follow of a resize grip (UI.LiveSize).
local UI = P.NameplatesAdvancedAuras
local Model, Style = P.Suite.NameplateAuraDisplay, P.Suite.NameplateStyle
local Tr = P.Tr
local previews = setmetatable({}, { __mode = "k" })
local EMPTY = {}
local OUTLINE = { "", "OUTLINE", "THICKOUTLINE" }

local function SampleIcon(parent)
    local frame = CreateFrame("Frame", nil, parent)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(frame)
    local swipe = frame:CreateTexture(nil, "OVERLAY")
    swipe:SetColorTexture(0, 0, 0, .4)
    swipe:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
    swipe:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
    local textHost = CreateFrame("Frame", nil, frame)
    textHost:SetAllPoints(frame)
    textHost:SetFrameLevel(frame:GetFrameLevel() + 1)
    return { frame = frame, icon = icon, swipe = swipe, border = Style.CreateBorder(frame),
        Time = textHost:CreateFontString(nil, "OVERLAY"), Stack = textHost:CreateFontString(nil, "OVERLAY") }
end

local function SampleText(part, plan, c, field, sample)
    local values, label, text = c.look, part[field], c.text[field]
    P.StylePreviewFont(label, plan.font, text.size, P.Suite.PrefixedTextArgs(values, "auraText", OUTLINE[values.auraTextOutline or 2]))
    label:ClearAllPoints()
    label:SetPoint(text.point, part.frame, text.point, text.x, text.y)
    label:SetTextColor(P.RGB(values["aura" .. field .. "Color"]))
    label:SetText(sample)
    label:SetShown(values["aura" .. field .. "Text"] and c[field == "Time" and "timeText" or "stackText"])
end

local function PaintIcon(part, plan, c, index, row, missing)
    local values = c.look
    part.frame:SetSize(c.width, c.height)
    local icon = C_Spell.GetSpellTexture(row.id)
    part.icon:SetTexture(P.Suite.Public(icon) and icon or 134400)
    part.icon:SetTexCoord(c.crop, 1 - c.crop, c.crop, 1 - c.crop)
    -- The plates' aura shape (AuraDisplay.lua StylePart).
    if (part.shape or "RECTANGLE") ~= plan.iconShape then
        part.shape = plan.iconShape
        P.Suite.HostBridge.ApplyIconShape(part.frame, part.shape, part.icon, nil, part.icon, part.swipe)
    end
    local look = c.iconSkin and plan.iconLook
    if look or part.skinned then
        part.skinned = P.Suite.HostBridge.PaintIconSkin(part.frame, look or nil, c.width, c.height, part.icon, true)
    end
    part.icon:SetDesaturated(missing)
    part.icon:SetAlpha(c.barOnly and not missing and 0 or 1)
    part.frame:SetAlpha(missing and c.missingAlpha / 100 or c.alpha)
    part.swipe:SetHeight(c.height * .35)
    part.swipe:SetAlpha(values.auraSwipeAlpha / 100)
    part.swipe:SetShown(not c.barOnly and values.auraSwipe and c.swipe and not missing)
    SampleText(part, plan, c, "Time", index == 1 and (c.timeDecimals > 2 and "2.4" or "7") or "12")
    SampleText(part, plan, c, "Stack", index == 1 and "3" or "2")
    if missing then
        part.Time:Hide()
        part.Stack:Hide()
    end
    local bar = part.durationBar
    if c.durationBar and not missing then
        bar = bar or part.frame:CreateTexture(nil, "OVERLAY")
        part.durationBar = bar
        local edge, y = c.durationBarTop and "TOPLEFT" or "BOTTOMLEFT", c.durationBarTop and -1 or 1
        bar:ClearAllPoints()
        bar:SetPoint(edge, part.frame, edge, 1, y)
        bar:SetSize((c.width - 2) * (c.durationBarElapsed and .35 or .65), c.durationBarHeight)
        bar:SetColorTexture(P.RGB(c.durationBarColor))
        bar:Show()
    elseif bar then
        bar:Hide()
    end
    local color
    if index == 1 and values.auraPandemicHighlight and c.pandemic then color = values.auraPandemicColor
    elseif index == 2 and values.auraDispelHighlight and c.dispel then color = "66aaff" end
    Style.PaintBorder(part.border, part.frame, color and not missing and values.auraHighlightSize or 0, color)
    part.frame:Show()
end

local function PaintIcons(record, parent, plan, c, exclusions, visible)
    local limit = c.fixed and c.count or math.min(c.max, 3)
    local count = 0
    for index, row in ipairs(c.rows) do
        local missing = c.fixed and index == limit and limit > 1
        if (not missing or c.missing) and not (exclusions and exclusions[row.id]) then
            count = count + 1
            local part = record.icons[count] or SampleIcon(parent)
            record.icons[count] = part
            PaintIcon(part, plan, c, count, row, missing)
            local x, y = Model.SlotOffset(c, c.fixed and index or count)
            part.frame:ClearAllPoints()
            part.frame:SetPoint(c.flowPoint, parent, c.flowPoint, x, y)
            if visible and not missing then visible[row.id] = true end
        end
        if count == limit then break end
    end
    for index = count + 1, #record.icons do record.icons[index].frame:Hide() end
end

local function PaintTextHandle(record, sample, plan, c, facts, previewText)
    local part = record.icons[1]
    if not part or not part.frame:IsShown() then return end
    local prefix = facts.sharedText and "aura" or c.prefix
    local text = c.text[previewText]
    if facts.sharedText then
        local key = prefix .. previewText
        text.point = P.Suite.AnchorPoints[c.look[key .. "Point"]]
        text.x, text.y = c.look[key .. "X"], c.look[key .. "Y"]
    end
    SampleText(part, plan, c, previewText, previewText == "Time" and "7" or "3")
    local label = part[previewText]
    label:Show()
    local handles = record.textHandles or {}
    record.textHandles = handles
    local handle = handles[previewText]
    local key = prefix .. previewText
    if not handle then
        handle = CreateFrame("Button", nil, record.frame)
        handle:SetFrameLevel(part.frame:GetFrameLevel() + 3)
        handles[previewText] = handle
        local id = sample.prefix .. "." .. c.element .. previewText
        facts.editor:Bind(handle, id, Tr(previewText == "Time" and "Cooldown text" or "Stack count"), key .. "X", key .. "Y", c.prefix)
    else
        handle._legacyX, handle._legacyY = key .. "X", key .. "Y"
    end
    -- The group's own text or the shared one: the handle follows the plate type's keys of either.
    handle._npSetting = key .. "Size"
    facts.editor:Rekey(handle)
    handle:ClearAllPoints()
    handle:SetPoint("CENTER", label, "CENTER", 0, 0)
    handle:SetSize(math.max(16, label:GetStringWidth()), math.max(16, text.size))
    handle:Show()
end

local function PaintContainer(record, sample, plan, c, facts, visible)
    if facts.editor and c.kind == "custom" then
        if record.scope ~= c.scope then record.scope, record.nameKey = c.scope, c.prefix .. "Name" end
        local name = Model.CustomName(c.look, record.nameKey)
        if name ~= record.name then
            record.name = name
            if record.bound then
                record.frame._scopeLabel = name or Tr(c.label)
                facts.editor:Rekey(record.frame)
            end
        end
    end
    local previewText = facts.element == c.element .. "Time" and "Time" or facts.element == c.element .. "Stack" and "Stack"
    local selected = previewText or facts.element == c.element
    local shown = (c.enabled or selected) and facts.show ~= false and (c.kind ~= "dots" or facts.target == true or selected)
        and (not facts.editor or facts.editor:LayerOn(c.element))
    record.frame:SetShown(shown)
    for _, handle in pairs(record.textHandles or EMPTY) do handle:Hide() end
    if not shown then return end
    record.frame:ClearAllPoints()
    record.frame:SetPoint(c.point, sample.bar, c.relative, c.x, c.y)
    record.frame:SetSize(c.gridWidth, c.gridHeight)
    local exclusions = plan.exclusions[facts.scope or sample.prefix]
    local lane = not selected and not c.filtersOnly and visible and c.hideDuplicates and (c.helpful and visible.buff or visible.debuff)
    if (selected or c.filtersOnly) and #c.rows == 0 then
        c.rows[1], c.count = { id = c.helpful and 139 or 172 }, 1
    end
    -- What UI.LiveSize lays out again during a grip gesture.
    record.plan, record.c = plan, c
    record.liveSize = c.width .. ":" .. (tonumber(c.look[c.prefix .. "HeightPercent"]) or 100)
    record.excluded = not selected and not c.filtersOnly and exclusions and exclusions[c.key] or nil
    PaintIcons(record, record.frame, plan, c, record.excluded, lane)
    if previewText and facts.editor then PaintTextHandle(record, sample, plan, c, facts, previewText) end
end

-- A resize grip on a custom aura group (NameplatesEditorGeometry.lua): the
-- group's icons follow the candidate icon size (and height percent) while the
-- grip moves. Only this group's few icons are laid out again, once per changed
-- value, from the plan of the last paint; the release writes and repaints.
function UI.LiveSize(frame, size, percent)
    local record = frame and frame._npAuraRecord
    local base = record and record.c
    if not (base and tonumber(size) and frame:IsShown()) then return false end
    local values = base.look
    percent = tonumber(percent) or tonumber(values[base.prefix .. "HeightPercent"]) or 100
    local live = size .. ":" .. percent
    if record.liveSize == live then return true end
    record.liveSize = live
    local c = setmetatable({ width = math.max(1, math.floor(size + .5)) }, { __index = base })
    c.height = math.max(1, math.floor(c.width * percent / 100 + .5))
    c.durationBarHeight = math.min(c.height, tonumber(values[base.prefix .. "DurationBarHeight"]) or c.height)
    PaintIcons(record, frame, record.plan, c, record.excluded)
    return true
end

local function HidePreview(state)
    for _, record in pairs(state.containers) do record.frame:Hide() end
end

function UI.Preview(sample, config, facts)
    local state = previews[sample]
    facts = facts or {}
    local kind = facts.scope or sample.prefix
    local editing = facts.element and not Model.NativeElement(facts.element)
    local on = (Model.Active(config, kind) or editing) and config.look ~= 2 and config[sample.prefix]
    if not on and not state then return end
    local plan = Model.Plan(on and config or {}, facts)
    plan.iconShape = P.Suite.ShapeArt.Follow("nameplates", config.uiShape) or "RECTANGLE"
    if plan.iconSkin then plan.iconLook = P.Suite.HostBridge.IconSkinLook(nil, plan.iconShape, nil, true) end
    plan.font = P.Suite.ResolveFont(plan.looks[kind].auraFont) or P.Suite.GlobalFontPath()
    if not state then
        state = { containers = {} }
        previews[sample] = state
    end
    local visible = on and plan.exclusions[kind] and { buff = {}, debuff = {} }
    state.exclusions = visible or nil
    if on then
        for _, c in ipairs(plan.scopes[kind]) do
            local record = state.containers[c.key]
            if not record then
                record = { frame = CreateFrame(sample.static and "Frame" or "Button", nil, sample.cell), icons = {} }
                record.frame._npAuraRecord = record
                state.containers[c.key] = record
            end
            PaintContainer(record, sample, plan, c, facts, visible)
        end
    end
    if not on then HidePreview(state) end
    return on and state or nil
end

function UI.Render(editor, sample, metrics)
    local facts = sample.auraPreviewFacts or {}
    sample.auraPreviewFacts = facts
    facts.scope = metrics.scope
    facts.target = sample.state and sample.state.target or not sample.static and editor.showAll
    facts.show = not (metrics.namesOnly or metrics.skinDisabled) and editor:LayerOn("auras")
    facts.element = not sample.static and sample.prefix == editor.sampleKind and editor.auraSample or nil
    facts.editor, facts.sharedText = not sample.static and editor or nil, editor.sharedAuraText
    local state = UI.Preview(sample, metrics.view, facts)
    sample.auraPreviewState = state
    if not state or state.bound or sample.static then return end
    local scope = Model.Scope(sample.prefix)
    for _, container in ipairs(Model.Containers) do
        local record = state.containers[container.key]
        if record then
            local prefix = Model.Prefix(scope, container)
            record.bound = true
            editor:Bind(record.frame, sample.prefix .. "." .. container.element,
                record.name or Tr(container.label), prefix .. "OffsetX", prefix .. "OffsetY", prefix, { scopeLabel = true })
        end
    end
    state.bound = true
end
