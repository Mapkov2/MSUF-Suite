local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Pooled native displays for the CDM and the matching enemy nameplates.
local K, Public, D = C.Const, S.Public, NS.CDM.MultiDot
local V = {}
C.MultiDotDisplay = V

-- Slots own all aura decisions. The backing art and the public enemy label
-- are siblings of the container, never observers of its private children.
local FILTER, NONE = "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", { maxDuration = 0 }
local pool, root, board, counter, plan, span, rootShown, editing = {}, nil, nil, nil, nil, 0, false, nil
local function Layer(parent)
    local f = S.CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    return f
end
local function Text(label, size)
    local state = C.state
    S.SetStyledFont(label, state.font, size, state.fontFlags, state.fontRendering,
        state.fontShadow, state.fontShadowOpacity, state.fontShadowDistance)
    label:SetTextColor(1, 1, 1)
end
local function Label(parent, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Text(fs, size)
    return fs
end
local function Back(parent)
    local bg = parent:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(parent)
    bg:SetColorTexture(.025, .04, .065, 1)
    return bg
end
local function Container(parent)
    local frame = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
    frame:SetEnabled(false)
    NS.Client.RealAurasOnly(frame)
    frame:SetAllPoints(parent)
    frame:EnableMouse(false)
    return { frame = frame }
end
local function Box(parent, w, h, x, y)
    parent:ClearAllPoints()
    parent:SetPoint("TOPLEFT", parent:GetParent(), "TOPLEFT", x, -y)
    parent:SetSize(w, h)
end
local function Border(button, cell, anchor)
    local ring = CreateFrame("Frame", nil, button)
    cell.edges = {}
    ring:SetAllPoints(anchor or button)
    ring:SetFrameLevel(button:GetFrameLevel() + 4)
    for _, edge in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local strip = ring:CreateTexture(nil, "OVERLAY")
        cell.edges[#cell.edges + 1] = strip
        if edge == "LEFT" or edge == "RIGHT" then
            strip:SetPoint("TOP" .. edge)
            strip:SetPoint("BOTTOM" .. edge)
            strip:SetWidth(2)
        else
            strip:SetPoint(edge .. "LEFT")
            strip:SetPoint(edge .. "RIGHT")
            strip:SetHeight(2)
        end
    end
    return ring
end
-- Only configured cells get a sensor. Blizzard drives the child scripts,
-- just as for CDM kit alerts. Never inspect a button, aura or duration.
local heard, queued, scheduled = {}, {}, false
local hidden
-- Ancestors (including UIParent) also show/hide every child. Discard
-- edges already heard in this frame, regardless of script order.
local function Visibility(off)
    hidden = off
    if not plan or not plan.hasAlerts then return end
    for cell in pairs(queued) do queued[cell] = nil end
    for i = 1, plan.limit do
        local rec = pool[i] and pool[i].dots
        if rec and rec.unit then C.Alerts.Hush(rec) end
    end
end
local function Alert(cell, field)
    local rec, look = cell.owner, cell.look
    local unit = rec.unit
    if hidden or not unit or rec.serial ~= cell.serial or S.editMode or not look or cell.off then return end
    local value = look.ov[field]
    if not value or value == "" then return end
    local now = GetTime()
    if now < rec.hushUntil or look[field] and now - look[field] < 1 then return end
    local dead = UnitIsDeadOrGhost(unit)
    if not Public(dead) or dead ~= false then return end
    local attack = UnitCanAttack("player", unit)
    if Public(attack) and attack == true then
        look[field] = now
        C.Alerts.Play(value)
    end
end
local soundWake = C.NewWake(function()
    scheduled = false
    for cell, field in pairs(queued) do
        queued[cell] = nil
        Alert(cell, field)
    end
end)
local function Sound(sensor, field)
    local cell = heard[sensor]
    if hidden or not cell then return end
    local rec = cell.owner
    if not rec.unit or not cell.look or not cell.look.alerts or cell.off or GetTime() < rec.hushUntil then return end
    if queued[cell] and queued[cell] ~= field and cell.serial == rec.serial then
        queued[cell] = nil
        return
    end
    queued[cell], cell.serial = field, rec.serial
    if not scheduled then scheduled = true C.Wake(soundWake, 0) end
end
local function Gain(sensor) Sound(sensor, "sound") end
local function Loss(sensor) Sound(sensor, "lossSound") end
local function Listen(cell, button)
    local sensor = K.Child("Frame", button)
    sensor:SetAllPoints(button)
    cell.sensor, heard[sensor] = sensor, cell
    sensor:SetScript("OnShow", Gain)
    sensor:SetScript("OnHide", Loss)
end

local G = C.AuraGlows
local function Lines(glow, level)
    if not glow.lines then glow.lines = C.GlowLines.New(glow.frame, false, level) end
end
-- The menu passes sample stacks and time only. Its buttons are ordinary
-- Suite widgets and share the glow renderer with the native tracker.
function S.CooldownManagerMultiDotSample(frame, look, stacks, pandemic, hover)
    if not look then
        if frame.gOn then G.ApplyGlow({}, frame, {}) end
        return
    end
    local ov = look.ov
    local lo, hi = G.StackRange(ov.stackGlow, ov.stackGlowOp)
    local on = hover or pandemic or not stacks and ov.missingGlow
        or stacks and (ov.auraGlow or lo and stacks >= lo and (not hi or stacks <= hi))
    if not on and not frame.gOn then return end
    local level = frame:GetFrameLevel() + 2
    frame.glow = frame.glow or G.NewGlow(frame, frame, level)
    local style = hover or not stacks and look.lk.cfg.multiDotLow and 4 or ov.glowStyle
    if style and K.GLOW[style] and K.GLOW[style].lines then Lines(frame.glow, level) end
    look.lk.px = K.Px()
    local atlas = style and K.GLOW[style] and K.GLOW[style].atlas
    G.ApplyGlow(look, frame, { auraGlow = not not on, glowStyle = style,
        glowColor = pandemic and not atlas and look.ringColor or ov.glowColor })
end
local function Edges(part, hex)
    local r, g, b = K.HexRGB(hex)
    for _, edge in ipairs(part.edges) do edge:SetColorTexture(r, g, b, 1) end
end
-- The native earliest-expiring slot owns the window and the animation.
-- Only the inner border belongs to us. Its anchor is our own public label.
local function LabelGlow(cell, button, enabled)
    local glow = cell.labelGlow
    if enabled and not glow then
        glow = {}
        glow.frame = Border(cell.ring, glow, cell.owner.tag)
        if button.AddPandemicActiveAnimation then
            glow.pulse = K.Pulse(glow.frame, K.GLOW[3].pulse)
        end
        cell.labelGlow = glow
    end
    if not glow then return end
    if enabled then Edges(glow, plan.ringColor) end
    if glow.enabled == enabled then return end
    glow.enabled = enabled
    glow.frame:SetShown(enabled)
    if not glow.pulse then return end
    if enabled then
        button:AddPandemicActiveAnimation(glow.pulse)
    else
        button:RemovePandemicActiveAnimation(glow.pulse)
        glow.pulse:Stop()
    end
end
local function Pandemic(cell, button, look)
    local ring = look.pandemic and (not cell.small or plan.timer)
    if (ring or cell.small and plan.labelGlow) and not cell.ring then
        cell.ring = Border(cell.window or button, cell)
        if not cell.window then
            cell.ring:Hide()
            button:AddPandemicRegion(cell.ring)
        end
    end
    if not cell.ring then return end
    if cell.small then LabelGlow(cell, button, plan.labelGlow) end
    local custom = ring and look.pStyle and look.pStyle ~= 4
    if custom then
        local level = button:GetFrameLevel() + 4
        cell.pan = cell.pan or G.NewGlow(button, cell.ring, level, nil, true)
        if look.lines then Lines(cell.pan, level) end
    end
    if cell.pan then G.ApplyPandemic(look, cell, custom and look.ov or { pandemic = false }) end
    -- The outer region's visibility belongs exclusively to the client.
    Edges(cell, look.ringColor)
    for _, edge in ipairs(cell.edges) do edge:SetShown(ring and not custom) end
end
local function Effects(cell, button, look)
    local ov, level = look.ov, button:GetFrameLevel() + 2
    local parent = cell.window or button
    if look.alerts and not cell.sensor then Listen(cell, button) end
    if ov.activeBorder and ov.activeBorder ~= "" then
        if not cell.active then
            cell.active = {}
            cell.active.frame = Border(parent, cell.active)
            cell.active.frame:SetFrameLevel(level)
        end
        Edges(cell.active, ov.activeBorder)
        cell.active.frame:Show()
    elseif cell.active then cell.active.frame:Hide() end
    -- In the filtered view, start the animation when its parent becomes
    -- visible, not at aura gain while the entire window is still hidden.
    if ov.auraGlow and not cell.glow then cell.glow = G.NewGlow(button, parent, level, nil, cell.window ~= nil) end
    if cell.glow then
        if ov.auraGlow and look.lines then Lines(cell.glow, level) end
        G.ApplyGlow(look, cell, ov)
    end
    if ov.stackGlow and ov.stackGlow > 0 and not cell.stack then
        cell.stack = G.NewStack(button, parent, level, nil, nil, cell.window ~= nil)
    end
    if cell.stack then
        if look.lines then Lines(cell.stack.glow, level) end
        G.ApplyStack(look, cell, ov)
        if not cell.stack.bound then G.BindStack(button, cell.stack) end
    end
    if look.stacks then
        if not cell.count then
            cell.count = cell.textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            cell.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
        end
        Text(cell.count, math.max(9, plan.timeSize - 2))
        cell.count:Show()
        if not cell.countBound then button:SetApplicationCount(cell.count) cell.countBound = true end
    elseif cell.countBound then
        button:ClearApplicationCount()
        cell.count:Hide()
        cell.countBound = nil
    end
end
local function Missing(cell, look)
    local anchor = cell.anchor
    local level = anchor:GetFrameLevel()
    if look.ov.missingGlow then
        if not cell.miss then
            cell.miss = { glow = G.NewGlow(anchor, anchor, level) }
            cell.miss.glow.frame:SetClipsChildren(true)
        end
        if look.lines and not plan.multiDotLow then Lines(cell.miss.glow, level) end
    end
    if cell.miss then
        G.ApplyGlow(look, cell.miss, look.missing)
        if cell.miss.gOn and K.GLOW[look.missing.glowStyle].atlas then
            cell.miss.glow.flip:SetSize(plan.w, plan.h)
        end
        local anim = cell.miss.glow.anim
        if anim then
            anim:Stop()
            local rec = cell.owner
            rec.loops = rec.loops or {}
            rec.loops[#rec.loops + 1] = anim
        end
    end
end
local function Disable(rec, cell)
    cell.anchor:Hide()
    if rec.frame.SetAuraSlotEnabled then rec.frame:SetAuraSlotEnabled(cell.key, false)
    else rec.frame:SetAuraSlotCandidateFilters(cell.key, NONE) end
    cell.off = true
end
local function PrepareArt(cell, button)
    if not cell.button then
        button:SetMouseClickEnabled(false)
        button:SetMouseMotionEnabled(false)
        button:SetAllPoints(cell.anchor)
        cell.button = button
        if cell.owner.refreshOnly then
            -- One native window per spell. Only Blizzard changes its visibility.
            -- The sound sensor stays on the button and follows actual gain/loss.
            local window = CreateFrame("Frame", nil, button)
            window:SetAllPoints(button)
            window:Hide()
            button:AddPandemicRegion(window)
            cell.window = window
            cell.title = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        end
    end
    if cell.window then
        Text(cell.title, plan.labelSize)
        D.Title(plan, cell.title, cell.owner.frame)
        cell.title:SetText(D.Caption(plan, cell.owner.index))
    end
    -- Label only needs the slot's native window, no icon or countdown updates.
    if cell.small and not plan.timer then
        if cell.bound then
            button:ClearIcon()
            button:ClearDurationText()
            cell.icon:Hide()
            cell.bg:Hide()
            cell.text:Hide()
            cell.bound, cell.timeBound = nil, nil
        end
        return false
    end
    if not cell.icon then
        local parent = cell.window or button
        cell.bg = Back(parent)
        local icon = parent:CreateTexture(nil, "ARTWORK")
        icon:SetTexCoord(.08, .92, .08, .92)
        icon:SetPoint("LEFT", button, "LEFT", 0, 0)
        cell.icon = icon
        local textLayer = CreateFrame("Frame", nil, parent)
        cell.textLayer = textLayer
        textLayer:SetAllPoints(button)
        textLayer:SetFrameLevel(button:GetFrameLevel() + 5)
        cell.text = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    elseif not cell.bound then
        cell.bg:Show()
        cell.icon:Show()
    end
    return true
end
local function Style(cell, button)
    local look = cell.look
    if not PrepareArt(cell, button) then return Pandemic(cell, button, look) end
    local small, bars = cell.small, plan.bars and not cell.small
    local h, icon = small and 20 or plan.h, cell.icon
    cell.bg:SetAlpha((small or cell.window) and plan.background or 1)
    icon:SetSize(h, h)
    if bars then
        local bar = cell.bar
        if not bar then
            bar = CreateFrame("StatusBar", nil, cell.window or button)
            cell.bar = bar
            bar:SetStatusBarTexture(K.WHITE)
            bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
        end
        bar:SetStatusBarColor(K.HexRGB(look.barColor))
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", button, "TOPLEFT", h, 0)
        bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
        bar:Show()
        if not cell.barBound then
            button:SetDurationBar(bar, { direction = Enum.StatusBarTimerDirection.RemainingTime })
            cell.barBound = true
        end
    elseif cell.barBound then
        button:ClearDurationBar()
        cell.bar:Hide()
        cell.barBound = false
    end
    local time = cell.text
    time:ClearAllPoints()
    if bars or small then time:SetPoint("RIGHT", button, "RIGHT", -3, 0)
    else time:SetPoint("CENTER", button, "CENTER", 0, 0) end
    Text(time, small and 13 or plan.timeSize)
    if not cell.bound then button:SetIcon(icon) end
    if small or look.countdown then
        time:Show()
        button:SetDurationText(time, look.time)
        cell.timeBound = true
    elseif cell.timeBound then
        button:ClearDurationText()
        cell.timeBound = nil
        time:Hide()
    else time:Hide() end
    if not small then Effects(cell, button, look) end
    Pandemic(cell, button, look)
    cell.bound = true
end
local function Cell(rec, i, candidate, look)
    local cell = rec[i]
    -- Scripts can only be attached in initializeFrame. Upgrade a silent
    -- slot once, reusing the new slot on every subsequent sound change.
    if cell and look and look.alerts and not cell.sensor then
        Disable(rec, cell)
        cell = nil
    end
    if not cell then
        local anchor = Layer(rec.frame:GetParent())
        local key = look.alerts and "alert" .. i or "dot" .. i
        if rec.refreshOnly then key = look.alerts and "refreshAlert" .. i or "refresh" .. i end
        cell = { anchor = anchor, small = rec.small, owner = rec, key = key }
        rec[i] = cell
        if not rec.small then
            local shadow = anchor:CreateTexture(nil, "ARTWORK")
            shadow:SetPoint("LEFT", anchor, "LEFT", 0, 0)
            shadow:SetTexCoord(.08, .92, .08, .92)
            shadow:SetDesaturated(true)
            cell.shadow = shadow
            cell.dash = Label(anchor, 13)
            cell.dash:SetPoint("CENTER")
            cell.dash:SetText("–")
        end
    end
    if not candidate then
        if not cell.off then Disable(rec, cell) end
        return
    end
    cell.look = look
    if rec.small then
        cell.anchor:SetAllPoints(rec.frame)
    else
        local x = plan.left + (i - 1) * plan.dx
        local y = plan.top + (i - 1) * plan.dy
        Box(cell.anchor, plan.w, plan.h, x, y)
        Text(cell.dash, 13)
        cell.shadow:SetSize(plan.h, plan.h)
        cell.shadow:SetAlpha(look.showMissing and plan.missing or 0)
        cell.dash:SetText(look.showMissing and "–" or "")
        cell.shadow:SetTexture(look.art)
        if not rec.refreshOnly then Missing(cell, look) end
    end
    cell.anchor:Show()
    if not cell.button then
        rec.frame:AddAuraSlot(cell.key, FILTER, {
            candidateFilters = candidate, sortMethod = AuraContainerSortMethod.ExpirationOnly,
            initializeFrame = function(button) Style(cell, button) end,
        })
    else
        rec.frame:SetAuraSlotCandidateFilters(cell.key, candidate)
        if cell.off and rec.frame.SetAuraSlotEnabled then rec.frame:SetAuraSlotEnabled(cell.key, true) end
        cell.off = nil
        Style(cell, cell.button)
    end
end

function V.Place(x, y)
    if not root or not plan then return false end
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", x or plan.x, y or plan.y)
    return true
end
function V.Frame() return root end
local function Art(id)
    local value = C_Spell.GetSpellTexture(id)
    if Public(value) then return value end
end
local function Timer(look)
    local r, g, b = K.HexRGB(look.warnColor)
    return { textFormatter = K.CountdownFormatter(look.warn, r, g, b, look.tenths or 5, 0) }
end
local function Appearance(p, id)
    local look = D.Spell(p, p.fields[id])
    local ov = look.ov
    look.art, look.time = Art(id), Timer(look)
    look.alerts = ov.sound and ov.sound ~= "" or ov.lossSound and ov.lossSound ~= ""
    look.panAll, look.pStyle = look.pandemic, K.GlowSpec(ov, 4)
    if not K.GLOW[look.pStyle].atlas or ov.glowColor and ov.glowColor ~= "" then
        look.pR, look.pG, look.pB = K.HexRGB(look.ringColor)
    end
    look.lines = K.GLOW[look.pStyle].lines
    look.missing = { auraGlow = ov.missingGlow, glowColor = ov.glowColor, glowStyle = p.multiDotLow and 4 or look.pStyle }
    return look
end
function V.Begin(p)
    local all = {}
    D.Layout(p, p, #p.ids)
    p.looks, p.px = {}, C.state.px or 1
    for i, id in ipairs(p.ids) do
        local candidate = NS.CDM.MultiDotFamily(id, all)
        if not candidate then return false end
        local look = Appearance(p, id)
        if look.alerts then p.hasAlerts = true end
        look.candidate = candidate
        p.looks[i] = look
    end
    p.union = { includeSpellIDs = all }
    if p.timer then p.time = Timer(p) end
    if not root then
        root = Layer(UIParent)
        root:SetScript("OnHide", function() Visibility(true) end)
        root:SetScript("OnShow", function() Visibility(false) end)
        root:SetClampedToScreen(true)
        root:SetFrameStrata("MEDIUM")
        -- Scale only the contents. The edit-mode anchor stays in UIParent units.
        board = Layer(root)
        board:SetAllPoints(root)
        counter = Label(board, 12)
        counter:SetPoint("TOP", board, "TOP", 0, 0)
    else
        Text(counter, 12)
    end
    counter:SetShown(p.header > 0)
    root:Hide()
    rootShown = false
    plan, span = p, 0
    V.Place()
    return true
end
-- The client's Shown restriction stays with a region. Never reparent or
-- drive it from Lua. Keep the inactive layout disabled for reuse on toggles.
local function SelectLayout(rec, index)
    if rec.refreshOnly == plan.refreshOnly then return end
    if rec.refreshOnly ~= nil then
        local other = rec.other or {}
        for j = 1, math.max(#rec, #other) do
            if rec[j] and not rec[j].off then Disable(rec, rec[j]) end
            rec[j], other[j] = other[j], rec[j]
        end
        rec.other = other
    end
    rec.refreshOnly, rec.index = plan.refreshOnly, index
end
local function ForgetSensors(rec)
    if not rec then return end
    for _, cell in ipairs(rec) do
        if cell.sensor then heard[cell.sensor], queued[cell] = nil, nil end
    end
end
local function Accessible(rec)
    if not rec then return true end
    for i = 1, #rec do
        local button = rec[i].button
        if button then
            local ok = button:CanBeAccessedInContext()
            if not Public(ok) or not ok then return false end
        end
    end
    return true
end
function V.Prepare(i, retry, restricted)
    local col = pool[i]
    if col and restricted then return false end
    if col and (not Accessible(col.dots) or not Accessible(col.dots.other) or (plan.plateAura and not Accessible(col.timer))) then
        -- Only after a quiet, unrestricted retry. Never touch sealed children.
        if not retry then return false end
        V.Unbind(i)
        ForgetSensors(col.dots)
        ForgetSensors(col.dots.other)
        col = nil
    end
    if not col then
        local holder = Layer(board)
        holder:Hide()
        col = { holder = holder, bg = Back(holder), title = Label(holder, plan.labelSize), dots = Container(holder) }
        pool[i] = col
    else
        Text(col.title, plan.labelSize)
    end
    Box(col.holder, plan.width, plan.height, D.Place(plan, i))
    col.bg:SetAlpha(plan.refreshOnly and 0 or plan.background)
    col.title:SetShown(not plan.refreshOnly)
    D.Title(plan, col.title, col.holder)
    SelectLayout(col.dots, i)
    col.dots.loops = nil
    for j, look in ipairs(plan.looks) do Cell(col.dots, j, look.candidate, look) end
    for j = #plan.looks + 1, #col.dots do Cell(col.dots, j) end
    if plan.mark and not col.tag then
        col.tag = Layer(UIParent)
        col.tag:Hide()
        col.tag:SetFrameStrata("LOW")
        col.tagBG = Back(col.tag)
        col.number = Label(col.tag, plan.labelSize)
        col.number:SetPoint("CENTER")
    end
    if plan.mark then
        col.tag:SetSize(plan.labelSize * 2, plan.labelSize + 6)
        col.tagBG:SetAlpha(plan.background)
        Text(col.number, plan.labelSize)
    end
    if plan.plateAura then
        if not col.timer then
            local warn = Layer(UIParent)
            warn:Hide()
            warn:SetSize(56, 20)
            warn:SetFrameStrata("LOW")
            col.timer = Container(warn)
            col.timer.small, col.warn = true, warn
        end
        col.timer.tag = col.tag
        Cell(col.timer, 1, plan.union, plan)
    end
    return true
end

function V.CanAnchor(bar)
    if bar.CanBeAccessedInContext then
        local ok = bar:CanBeAccessedInContext()
        if not Public(ok) or not ok then return false end
    end
    return true
end
local function Anchor(frame, bar, label)
    frame:ClearAllPoints()
    -- Keep the number next to the health bar and the timer beside it,
    -- leaving the area below the health bar clear for casts.
    local gap = not label and plan.mark and plan.labelSize * 2 + 5 or 3
    if plan.right then frame:SetPoint("LEFT", bar, "RIGHT", gap, 0)
    else frame:SetPoint("RIGHT", bar, "LEFT", -gap, 0) end
    frame:Show()
    return true
end
function V.Bind(i, unit, id, bar)
    local col = pool[i]
    -- A refresh caption is built before combat inside a restricted button.
    -- Its nameplate always uses the same slot, including on replacement.
    local title = D.Caption(plan, plan.refreshOnly and i or id)
    if not plan.refreshOnly then col.title:SetText(title) end
    local rec = col.dots
    rec.unit, rec.serial = unit, (rec.serial or 0) + 1
    if plan.hasAlerts then C.Alerts.Hush(rec) end
    if rec.loops then for _, anim in ipairs(rec.loops) do anim:Play() end end
    rec.frame:SetUnit(unit)
    col.bound = true
    rec.frame:SetEnabled(true)
    col.holder:Show()
    if bar and plan.mark then
        col.number:SetText(title)
        Anchor(col.tag, bar, true)
        col.tagged = true
    elseif col.tagged then
        col.tag:Hide()
        col.tag:ClearAllPoints()
        col.tagged = nil
    end
end
function V.Warn(i, unit, bar)
    local col = pool[i]
    -- Warning activation may be deferred to a later frame.
    if NS.Safety.IsForbidden(bar) or not V.CanAnchor(bar) then return false end
    Anchor(col.warn, bar)
    col.timer.frame:SetUnit(unit)
    col.timer.frame:SetEnabled(true)
    col.warning = true
    return true
end
function V.Unbind(i)
    local col = pool[i]
    if not col then return end
    local rec = col.dots
    rec.unit = nil
    if rec.loops then for _, anim in ipairs(rec.loops) do anim:Stop() end end
    if col.bound or editing then col.holder:Hide() end
    if col.bound then rec.frame:SetEnabled(false) end
    if col.warning then
        col.warn:Hide()
        col.warn:ClearAllPoints()
        col.timer.frame:SetEnabled(false)
    end
    if col.tagged then
        col.tag:Hide()
        col.tag:ClearAllPoints()
    end
    col.bound, col.warning, col.tagged = nil, nil, nil
end
local function SizeBoard()
    local w, h = D.Bounds(plan, span)
    local scale = 1
    if span > 5 then
        local sw, sh = UIParent:GetSize()
        if Public(sw) and Public(sh) and sw and sh and sw > 0 and sh > 0 then
            scale = math.min(1, sw / w, sh / h)
        end
    end
    if plan.scale ~= scale then
        board:SetScale(scale)
        plan.scale = scale
    end
    root:SetSize(w * scale, h * scale)
end
function V.Count(n, shown, last)
    if shown == 0 then
        if rootShown then
            rootShown = false
            root:Hide()
        end
        return
    end
    -- Reserve the whole burst once. The limited bind queue can then fill it
    -- without shifting the first enemies on each subsequent frame.
    last = math.max(last, math.min(n, plan.limit))
    if last > span then
        span = last
        SizeBoard()
    end
    if plan.header > 0 and (plan.total ~= n or plan.displayed ~= shown) then
        counter:SetText(D.Count(n, shown))
        plan.total, plan.displayed = n, shown
    end
    if not rootShown then
        rootShown = true
        root:Show()
    end
end
-- Edit Mode only paints the public backing art. It never simulates or
-- interrogates a native aura slot, even if a pull interrupts the preview.
local function Sample(cell, seconds)
    if not cell or cell.off then return end
    local look = cell.look
    if seconds and plan.refreshOnly and plan.bars then
        cell.sampleBG = cell.sampleBG or Back(cell.anchor)
        cell.sampleBG:SetAlpha(plan.background)
        cell.sampleBG:Show()
    elseif cell.sampleBG then cell.sampleBG:Hide() end
    cell.shadow:SetDesaturated(not seconds)
    cell.shadow:SetAlpha(seconds and 1 or look.showMissing and plan.missing or 0)
    Text(cell.dash, seconds and plan.timeSize or 13)
    cell.dash:SetText(seconds and look.countdown and tostring(seconds) or not seconds and look.showMissing and "–" or "")
    if seconds and seconds < look.warn then cell.dash:SetTextColor(K.HexRGB(look.warnColor))
    else cell.dash:SetTextColor(1, 1, 1) end
    if seconds and plan.bars then
        local fill = cell.fill
        if not fill then
            fill = cell.anchor:CreateTexture(nil, "BORDER")
            fill:SetPoint("LEFT", cell.shadow, "RIGHT")
            cell.fill = fill
        end
        fill:SetColorTexture(K.HexRGB(look.barColor))
        fill:SetSize((plan.w - plan.h) * seconds / 18, plan.h)
        fill:Show()
    elseif cell.fill then cell.fill:Hide() end
end
function V.Hide()
    if not root then return end
    if rootShown then
        rootShown = false
        root:Hide()
    end
    if editing then
        for i = 1, editing do
            local col = pool[i]
            col.holder:Hide()
            if plan.refreshOnly then col.title:Hide() end
            for _, cell in ipairs(col.dots) do Sample(cell) end
        end
        editing = nil
    end
    span = 0
end
function V.Edit()
    editing = plan.limit > 5 and plan.limit or 3
    local groups = plan.refreshOnly and math.min(#plan.ids, editing - 1)
    for i = 1, editing do
        local col = pool[i]
        col.title:SetText(D.Caption(plan, i))
        local visible = false
        for j, cell in ipairs(col.dots) do
            local seconds
            if groups then
                if not cell.off then seconds = D.RefreshSample(i, j, groups) end
            else
                seconds = i == 1 and (j == 1 and 13 or 10 - j) or i == 2 and j == math.min(2, #plan.ids) and 1.8 or nil
            end
            if seconds then visible = true end
            Sample(cell, seconds)
        end
        if groups then col.title:SetShown(visible) end
        col.holder:Show()
    end
    V.Count(editing, editing, editing)
end
