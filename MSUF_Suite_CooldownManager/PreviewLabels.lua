local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Bind editor labels and expose the selected layout cells to the preview.
local Preview, K, KIND, min = C.Preview, C.Const, C.Const.KIND, math.min

-- A preview icon also reads the owner's visibility and identity. Reuse its
-- combined choices until the bar content or a dropdown trial changes.
local function SharedLook(item, own, look, time)
    if item.fields and item.own == own and item.look == look and item.time == time then return item.fields end
    local fields = {}
    for k, v in pairs(own or C.EMPTY) do
        if not NS.CDM.PLACE_STYLE_FIELDS[k] then fields[k] = v end
    end
    for k, v in pairs(look or C.EMPTY) do
        if NS.CDM.PLACE_STYLE_FIELDS[k] then fields[k] = v end
    end
    if time == K.CHOICE.YES or time == K.CHOICE.NO then fields.timeText = time end
    item.own, item.look, item.fields, item.time = own, look, fields, time
    return fields
end

-- Keep the place in the same cell. A trial for either buff shows that
-- buff's icon, name and fields together, including on a compact bar.
function Preview.PlaceChoice(source, holder, key, choices, texture, name)
    local trial = holder.spellPreview
    local focus = trial and trial.key or holder.placeFocus
    if source.partner and focus == source.partner then
        key = source.partner
        local entry = C.entries[key] or C.Resolve.Describe(key)
        if entry then texture, name = entry.texture, entry.name end
    end
    local ov = trial and trial.key == key and trial.fields or choices[key]
    if not source.partner then
        local time
        local member = holder.hosts[focus] == key and focus or key
        if member == source.master then
            local master = trial and trial.key == source.master and trial.fields or choices[source.master]
            time = master and master.timeText
        end
        ov = SharedLook(source, ov, trial and trial.key == source.key and trial.fields or choices[source.key], time)
    end
    if type(ov) ~= "table" then ov = C.EMPTY end
    if source.partner then
        if ov.icon then texture = ov.icon end
        if ov.barText and ov.barText ~= "" then name = ov.barText end
    end
    return key, ov, texture or K.QUESTION_ICON, name or ""
end

------------------------------------------------------------------ menu glow sample
-- The dropdown borrows one painted menu region. Never follow a live entry:
-- the editor can be showing a different spec or an unlearned spell.
local focused
function Preview.ClearGlowFocus(holder)
    if not holder or holder ~= focused then return end
    local target = holder.glowTarget
    holder.glowTarget, holder.glowIndex, holder.glowKey, focused = nil, nil, nil, nil
    target.pvGlow = nil
    C.Effects.SampleGlow(target)
    if target.simFx then Preview.Glows(target.entry) end
    if holder.reflowing then holder.glowReflow(holder, false) end
end

-- A pooled icon must never take the previous spell's sample with it.
function Preview.CheckGlowFocus(holder, slot, kind, count)
    local i = holder.glowIndex
    if slot ~= holder.slot or kind ~= holder.kind or i > count or holder.keys[i] ~= holder.glowKey then
        Preview.ClearGlowFocus(holder)
    end
end

local function PaintGlowFocus(holder, i, style, reflow)
    local target, view = holder.items[i], C.views[holder.slot]
    local ov = holder.kind == KIND.AURA_BAR and target.sampleOv or holder.fakes[i].ov
    if focused == holder and holder.glowTarget == target and target.pvGlow == style then return end
    if focused and focused.glowTarget ~= target then Preview.ClearGlowFocus(focused) end
    -- Timer rows have no fake entry. The line painter reads the slot for
    -- speed and thickness, just as on a standalone icon.
    if holder.kind == KIND.AURA_BAR then
        target.entry = target.entry or {}
        target.entry.slot = holder.slot
    end
    focused, holder.glowTarget, holder.glowIndex, holder.glowKey = holder, target, i, holder.keys[i]
    local first = not target.pvGlow
    target.pvGlow, holder.glowReflow = style, reflow
    if first and holder.reflowing then reflow(holder, false) end
    local choice = { glowStyle = style, glowColor = ov.glowColor }
    C.Effects.SampleGlow(target, K.GlowSpec(choice, view.glowStyle, view.glowTint, view.glowR, view.glowG, view.glowB))
end

function Preview.SetGlowFocus(holder, slot, key, style, reflow)
    if not holder then return end
    if holder.shown and holder.slot == slot and key and (style == 0 or K.GLOW[style])
        and not C.state.inCombat and not NS.InCombat() then
        for i = 1, holder.count do
            local owner = holder.keys[i]
            local source = holder.placeStyles and holder.placeStyles[owner]
            if (source and source.key or owner) == key or source and source.partner == key then
                return PaintGlowFocus(holder, i, style, reflow)
            end
        end
    end
    Preview.ClearGlowFocus(holder)
end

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
    if focused then Preview.ClearGlowFocus(focused) end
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
        local first = plan and plan.entries[1]
        local empty = first and first.src == "p" and not first.blank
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
local function Texture(entry) return entry.ov and entry.ov.icon or entry.categoryTexture or entry.texture end
local function EditorEntry(out, index, region, entry)
    out.items[index], out.keys[index] = region, (entry.src ~= "p" or entry.blank) and entry.key or false
    local tile = out.tiles[index] or {}
    out.tiles[index] = tile
    tile.key, tile.family = out.keys[index], entry.family
    tile.name, tile.texture, tile.unit = K.EntryLabel(entry), Texture(entry), entry.unit
    tile.aura = entry.family == K.FAMILY.AURA or entry.hasAura == true
    -- Buffs that share this place (Resolve.Share), as in the Spells list.
    local mates, names = entry.previewMates or entry.mates or C.EMPTY, nil
    for i = 1, #mates do
        local name = S.PublicText(mates[i].name) or mates[i].key
        names = names and names .. ", " .. name or name
    end
    tile.guests, tile.guestTexture = names, mates[1] and (Texture(mates[1]) or K.QUESTION_ICON)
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
    out.anchor, out.count, out.layoutView = bar.frame, count, view
    out.kind = cooldown and view.cooldownDuration and KIND.AURA_BAR or view.kind
    return true
end

-- In the normal editor every icon stays clickable. The combat example and
-- animation can collapse a slot without changing the saved order.
local function HasFilter(ov)
    return ov.hideCooling or ov.hideReady or ov.formRule or ov.procOnly or ov.usableOnly
        or ov.requireSpell1 or ov.requireSpell2 or ov.requireSpell3 or ov.excludeSpell1 or ov.excludeSpell2 or ov.excludeSpell3
end
function Preview.NeedsLayout(view, slot, holder)
    if view.hideReady or view.hideOutOfStock or view.hideNoCharges or view.itemCountRest or (view.maxIcons or 0) > 0 then return true end
    local choices = holder.editor and holder.editor.choices or C.Choices()
    for i, key in ipairs(holder.keys) do
        if key and (holder.dim[i] or key:sub(1,1) == "x" or choices[key] and HasFilter(choices[key])) then return true end
    end
    return false
end

local function Position(fake, view, editor, unknown)
    local real, ov, icon = fake.real, fake.ov, fake.icon
    -- The held samples of hidden icons choose them (PreviewStates.lua).
    if fake.pvHide ~= nil then return not fake.pvHide or fake.pvKeep, not fake.pvHide end
    if not editor and (unknown or real and real.known == false or not C.Resolve.ConditionsAllow(ov)) then return false, false end
    if fake.blank then return true, false end
    local cool = icon.simCooling
    local hide = cool and ov.hideCooling or not cool and not ov.hideCooling and K.Pick(ov, view, "hideReady")
    if cool and view.hideNoCharges and icon.simMax then hide = true end
    if real then hide = hide or real.formHidden or real.empty or ov.usableOnly and real.unusable end
    if not real and not editor and ov.formRule then hide = hide or C.DisplayRules.FormHidden(ov) end
    if hide or ov.procOnly and not icon.simProc then return C.Layout.KeepGap(fake, view), false end
    return true, true
end

function Preview.GridOffset(holder, view, width, height)
    local point = C.Layout.Point(view)
    local vertical = point == "LEFT" or point == "RIGHT"
    local align = view.align == K.ALIGN.START and 0 or view.align == K.ALIGN.END and 1 or .5
    if view.cooldownDuration then align = .5 end
    local x = (holder.pvW - width) * (vertical and (point == "RIGHT" and 1 or 0) or align)
    local y = (holder.pvH - height) * (vertical and align or (point == "BOTTOM" and 1 or 0))
    return C.Layout.Snap(x), C.Layout.Snap(-y)
end

function Preview.CombatLayout(holder, place)
    local view, slots, count = holder.layoutView, 0, holder.count
    for i = 1, count do
        local fake = holder.fakes[i]
        local keep, shown = Position(fake, view, holder.editor, holder.keys[i] and holder.dim[i])
        if keep then slots = slots + 1 end
        fake.pvIndex = shown and slots or nil
        if fake.sampleView.itemCountRest or fake.icon.hideStock then C.DisplayRules.StockSample(fake) end
    end
    holder.reflowOut = holder.reflowOut or {}
    local out = holder.reflowOut
    local actual = holder.fakes[1] and holder.fakes[1].sampleView or view
    local width, height, limit = C.Layout.Offsets(actual, slots, out)
    local x, y = Preview.GridOffset(holder, view, width, height)
    local seen = 0
    for i = 1, count do
        local fake, icon = holder.fakes[i], holder.icons[i]
        local index = fake.pvIndex
        local show = index and index <= limit or false
        if show then
            seen = seen + 1
            if C.Layout.MixedRows(actual) then
                local w, h = C.Layout.Footprint(actual, index)
                if icon.w ~= w or icon.h ~= h then C.Icons.StyleIcon(icon, actual, w, h) end
            end
            place(icon, holder, x + out[2 * index - 1], y + out[2 * index])
        end
        C.Layout.Shown(icon, show)
    end
    holder.compacted, holder.allHidden = seen ~= count, seen == 0
end
