local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Bind editor labels and expose the selected layout cells to the preview.
local Preview, K, KIND, min = C.Preview, C.Const, C.Const.KIND, math.min

------------------------------------------------------------------ live bar labels
-- Options outline each bar; Edit Mode explains empty bars without catching
-- mover drags. Only options labels select a bar; combat removes the overlays.
local labels, selectBar = {}, nil
Preview.labels = labels
local function LabelClick(self)
    if Preview.mode and selectBar and not NS.InCombat() then selectBar(self.slot) end
end
local function NewLabel(bar)
    local frame = S.CreateFrame("Button", nil, bar.frame)
    frame:Hide()
    frame.slot = bar.key
    frame:SetAllPoints(bar.frame)
    frame:SetFrameLevel(bar.frame:GetFrameLevel() + 20)
    frame:SetScript("OnClick", LabelClick)
    local top, bottom, left, right = S.CreateTexture(frame, nil, "OVERLAY"), S.CreateTexture(frame, nil, "OVERLAY"),
        S.CreateTexture(frame, nil, "OVERLAY"), S.CreateTexture(frame, nil, "OVERLAY")
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(1)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    left:SetWidth(1)
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(1)
    for _, edge in ipairs({ top, bottom, left, right }) do edge:SetColorTexture(.85, .74, .46, .85) end
    frame.label = S.CreateFontString(frame, nil, "OVERLAY")
    frame.label:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 2, 2)
    frame.label:SetJustifyH("LEFT")
    return frame
end
-- Combat entry and preview teardown share this path.
function Preview.HideLabels()
    if Preview.editor then S.Dispatch(Preview.editor, false) end
    for _, frame in pairs(labels) do
        if frame.labelShown then
            frame.labelShown = false
            frame:Hide()
        end
    end
end
function Preview.PaintLabels(syncEditor)
    local options = Preview.mode ~= nil and selectBar ~= nil
    if not (options or Preview.mode == "edit") or not C.M.active or C.state.inCombat or NS.InCombat() then
        Preview.HideLabels()
        return
    end
    for _, slot in ipairs(NS.CDM.SLOTS) do
        local bar, view = C.bars[slot.key], C.views[slot.key]
        local plan = C.plans[slot.key]
        local empty = plan and plan.entries[1] and plan.entries[1].src == "p"
        local show = bar and bar.shown and view and view.on and (options or empty)
        local frame = labels[slot.key]
        if show then
            if not frame then
                frame = NewLabel(bar)
                labels[slot.key] = frame
            end
            local name = view.name
            if not name or name == "" then name = NS.Text(slot.title) end
            if empty then name = string.format(S.Text("%s - empty bar: add spells"), name) end
            if frame.selectable ~= options then
                frame:EnableMouse(options)
                frame.selectable = options
            end
            if frame.labelName ~= name or frame.labelTextGen ~= C.state.textGen then
                S.SetStyledFont(frame.label, C.state.font, 12, C.state.fontFlags,
                    C.state.fontRendering, C.state.fontShadow, C.state.fontShadowOpacity, C.state.fontShadowDistance)
                frame.label:SetText(name)
                frame.labelName, frame.labelTextGen = name, C.state.textGen
            end
            if not frame.labelShown then
                frame.labelShown = true
                frame:Show()
            end
        elseif frame and frame.labelShown then
            frame.labelShown = false
            frame:Hide()
        end
    end
    if syncEditor and Preview.editor then S.Dispatch(Preview.editor, true) end
end

function Preview.LabelBars(select, editor)
    if selectBar == select and Preview.editor == editor then return end
    if Preview.editor and Preview.editor ~= editor then S.Dispatch(Preview.editor, false) end
    selectBar, Preview.editor = select, editor
    if Preview.mode == "edit" and not editor then Preview.Simulate(false) end
    Preview.PaintLabels(true)
end

-- The editor borrows only the current layout's own icon and fixed cell anchors.
-- Cells exist for buff previews even if their current auras are unavailable.
local function EditorEntry(out, index, region, entry)
    out.items[index], out.keys[index] = region, entry.src ~= "p" and entry.key or false
    local tile = out.tiles[index] or {}
    out.tiles[index] = tile
    tile.key, tile.family = out.keys[index], entry.family
    tile.name, tile.texture, tile.unit = K.EntryLabel(entry), entry.ov and entry.ov.icon or entry.texture, entry.unit
    tile.aura = entry.family == K.FAMILY.AURA or entry.hasAura == true
end

function Preview.EditorBar(slot, out)
    if not Preview.editor or not Preview.mode or not C.M.active or C.state.inCombat or NS.InCombat() then return false end
    local bar, plan, view = C.bars[slot], C.plans[slot], C.views[slot]
    if not (bar and bar.shown and not bar.hidden and plan and view and view.on) then return false end
    local entries, count = plan.entries, 0
    local cooldown = view.kind == KIND.COOLDOWN
    local cap = cooldown and view.maxIcons
    local limited = cap and cap > 0 and min(#entries, cap) or #entries
    for i = 1, limited do
        local entry = entries[i]
        local region = cooldown and entry.icon or not cooldown and bar.cells[i]
        if region and (not cooldown or region.layShown) then
            count = count + 1
            EditorEntry(out, count, region, entry)
        end
    end
    for i = count + 1, out.count or 0 do out.items[i], out.keys[i] = nil, nil end
    out.anchor, out.count = bar.frame, count
    out.kind = cooldown and view.cooldownDuration and KIND.AURA_BAR or view.kind
    return true
end
