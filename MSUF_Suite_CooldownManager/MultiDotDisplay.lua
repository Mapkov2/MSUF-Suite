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
local pool, root, counter, plan, span = {}, nil, nil, nil, 0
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
local function Border(button, cell)
    local ring = CreateFrame("Frame", nil, button)
    cell.edges = {}
    ring:SetAllPoints(button)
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
local function Style(cell, button)
    local small, bars = cell.small, plan.bars and not cell.small
    local h = small and 20 or plan.h
    local icon = cell.icon
    if not icon then
        button:SetMouseClickEnabled(false)
        button:SetMouseMotionEnabled(false)
        button:SetAllPoints(cell.anchor)
        cell.bg = Back(button)
        icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetTexCoord(.08, .92, .08, .92)
        icon:SetPoint("LEFT", button, "LEFT", 0, 0)
        cell.icon, cell.button = icon, button
        local textLayer = CreateFrame("Frame", nil, button)
        textLayer:SetAllPoints(button)
        textLayer:SetFrameLevel(button:GetFrameLevel() + 3)
        cell.text = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    end
    cell.bg:SetAlpha(small and plan.background or 1)
    icon:SetSize(h, h)
    if bars then
        local bar = cell.bar
        if not bar then
            bar = CreateFrame("StatusBar", nil, button)
            cell.bar = bar
            bar:SetStatusBarTexture(K.WHITE)
            bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
        end
        bar:SetStatusBarColor(K.HexRGB(plan.barColor))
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
    button:SetDurationText(time, plan.time)
    if plan.pandemic and not cell.ring then
        cell.ring = Border(button, cell)
        button:AddPandemicRegion(cell.ring)
    end
    if cell.ring then
        local r, g, b = K.HexRGB(plan.ringColor)
        for _, edge in ipairs(cell.edges) do edge:SetColorTexture(r, g, b, 1) end
        cell.ring:SetAlpha(plan.pandemic and 1 or 0)
    end
    cell.bound = true
end
local function Cell(rec, i, candidate, art)
    local cell = rec[i]
    if not cell then
        local anchor = Layer(rec.frame:GetParent())
        cell = { anchor = anchor, small = rec.small, key = "dot" .. i }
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
        cell.anchor:Hide()
        if rec.frame.SetAuraSlotEnabled then rec.frame:SetAuraSlotEnabled(cell.key, false)
        else rec.frame:SetAuraSlotCandidateFilters(cell.key, NONE) end
        cell.off = true
        return
    end
    if rec.small then
        cell.anchor:SetAllPoints(rec.frame)
    else
        local x = plan.left + (i - 1) * plan.dx
        local y = plan.top + (i - 1) * plan.dy
        Box(cell.anchor, plan.w, plan.h, x, y)
        Text(cell.dash, 13)
        cell.shadow:SetSize(plan.h, plan.h)
        cell.shadow:SetAlpha(plan.missing)
        cell.shadow:SetTexture(art)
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
function V.Begin(p)
    local all = {}
    p.first = NS.CDM.MultiDotFamily(p.a, all)
    if p.b then p.second = NS.CDM.MultiDotFamily(p.b, all) end
    if p.b and not p.second then return false end
    p.union = { includeSpellIDs = all }
    p.artA, p.artB = Art(p.a), p.b and Art(p.b)
    D.Layout(p, p, p.b)
    local r, g, b = K.HexRGB(p.warnColor)
    p.time = { textFormatter = K.CountdownFormatter(p.warn, r, g, b, 5, 0) }
    if not root then
        root = Layer(UIParent)
        root:SetClampedToScreen(true)
        root:SetFrameStrata("MEDIUM")
        counter = Label(root, 12)
        counter:SetPoint("TOP", root, "TOP", 0, 0)
    else
        Text(counter, 12)
    end
    counter:SetShown(p.header > 0)
    root:Hide()
    plan, span = p, 0
    V.Place()
    return true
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
    if col and (not Accessible(col.dots) or (plan.timer and not Accessible(col.timer))) then
        -- Only after a quiet, unrestricted retry. Never touch sealed children.
        if not retry then return false end
        V.Unbind(i)
        col = nil
    end
    if not col then
        local holder = Layer(root)
        holder:Hide()
        col = { holder = holder, bg = Back(holder), title = Label(holder, plan.labelSize), dots = Container(holder) }
        pool[i] = col
    else
        Text(col.title, plan.labelSize)
    end
    Box(col.holder, plan.width, plan.height, D.Place(plan, i))
    col.bg:SetAlpha(plan.background)
    D.Title(plan, col.title, col.holder)
    Cell(col.dots, 1, plan.first, plan.artA)
    if plan.second or col.dots[2] then Cell(col.dots, 2, plan.second, plan.artB) end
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
    if plan.timer then
        if not col.timer then
            local warn = Layer(UIParent)
            warn:Hide()
            warn:SetSize(56, 20)
            warn:SetFrameStrata("LOW")
            col.timer = Container(warn)
            col.timer.small, col.warn = true, warn
        end
        Cell(col.timer, 1, plan.union)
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
    local title = D.Caption(plan, id)
    col.title:SetText(title)
    col.dots.frame:SetUnit(unit)
    col.dots.frame:SetEnabled(true)
    col.holder:Show()
    if bar and plan.mark then
        col.number:SetText(title)
        Anchor(col.tag, bar, true)
    end
    col.bound = true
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
    col.holder:Hide()
    if col.bound then col.dots.frame:SetEnabled(false) end
    if col.warning then
        col.warn:Hide()
        col.warn:ClearAllPoints()
        col.timer.frame:SetEnabled(false)
    end
    if col.tag then col.tag:Hide() col.tag:ClearAllPoints() end
    col.bound, col.warning = nil, nil
end
function V.Count(n, shown, last)
    if shown == 0 then root:Hide() return end
    if last > span then
        span = last
        root:SetSize(D.Bounds(plan, span))
    end
    if plan.header > 0 then counter:SetText(D.Count(n, shown)) end
    root:Show()
end
-- Edit Mode only paints the public backing art. It never simulates or
-- interrogates a native aura slot, even if a pull interrupts the preview.
local editing
local function Sample(cell, seconds)
    if not cell or cell.off then return end
    cell.shadow:SetDesaturated(not seconds)
    cell.shadow:SetAlpha(seconds and 1 or plan.missing)
    Text(cell.dash, seconds and plan.timeSize or 13)
    cell.dash:SetText(seconds and tostring(seconds) or "–")
    if seconds and seconds < plan.warn then cell.dash:SetTextColor(K.HexRGB(plan.warnColor))
    else cell.dash:SetTextColor(1, 1, 1) end
    if seconds and plan.bars then
        local fill = cell.fill
        if not fill then
            fill = cell.anchor:CreateTexture(nil, "BORDER")
            fill:SetPoint("LEFT", cell.shadow, "RIGHT")
            cell.fill = fill
        end
        fill:SetColorTexture(K.HexRGB(plan.barColor))
        fill:SetSize((plan.w - plan.h) * seconds / 18, plan.h)
        fill:Show()
    elseif cell.fill then cell.fill:Hide() end
end
function V.Hide()
    if not root then return end
    root:Hide()
    if editing then
        for i = 1, 3 do
            local col = pool[i]
            col.holder:Hide()
            Sample(col.dots[1])
            Sample(col.dots[2])
        end
        editing = nil
    end
    span = 0
end
function V.Edit()
    editing = true
    for i = 1, 3 do
        local col = pool[i]
        col.title:SetText(D.Caption(plan, i))
        Sample(col.dots[1], i == 1 and 13 or i == 2 and not plan.b and 1.8 or nil)
        Sample(col.dots[2], i == 1 and 8 or i == 2 and 1.8 or nil)
        col.holder:Show()
    end
    V.Count(3, 3, 3)
end
