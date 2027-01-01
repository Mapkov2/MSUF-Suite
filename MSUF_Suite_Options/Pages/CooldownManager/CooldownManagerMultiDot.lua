local _, P = ...
-- Multi-DoT owns a tab, not a spell bar. Its sandbox uses only sample times
-- and textures. Moving it writes a single position change on release.
local Page, S, Tr = P.CDMPage, P.S, P.Tr
local CDM, ID = P.Suite.CDM, Page.ID
local D = CDM.MultiDot
local min, max, floor = math.min, math.max, math.floor
local outline = { "OUTLINE", "THICKOUTLINE", "" }

function Page.OpenMultiDot()
    return Page.OpenHome("multiDot", "multiDot")
end
function Page.SetMultiDot(on)
    if P.Combat() or on and not S.Availability(ID) then return false end
    if on and not P.Get(ID, "enabled") then
        return P.SetMany(ID, { enabled = true, multiDotEnabled = true }, Tr("Multi-DoT"))
    end
    return P.Set(ID, "multiDotEnabled", on)
end

local function Text(fs, p, size, seconds)
    local cfg = p.cfg
    if P.StylePreviewFont then
        P.StylePreviewFont(fs, p.font, size, outline[cfg.fontOutline] or "OUTLINE", cfg.fontRendering,
            cfg.fontShadow, cfg.fontShadowOpacity, cfg.fontShadowDistance)
    end
    if seconds and seconds < p.warn then fs:SetTextColor(P.RGB(p.warnColor))
    else fs:SetTextColor(1, 1, 1) end
end
local function Back(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(frame)
    return bg
end
local function Cell(parent)
    local frame = CreateFrame("Frame", nil, parent)
    local cell = { frame = frame, edges = {} }
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetTexCoord(.08, .92, .08, .92)
    icon:SetPoint("LEFT")
    cell.icon, cell.time = icon, Page.Label(frame, "GameFontHighlight")
    cell.fill = frame:CreateTexture(nil, "BORDER")
    cell.fill:SetPoint("LEFT", icon, "RIGHT")
    for _, edge in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local strip = frame:CreateTexture(nil, "OVERLAY")
        if edge == "LEFT" or edge == "RIGHT" then
            strip:SetPoint("TOP" .. edge)
            strip:SetPoint("BOTTOM" .. edge)
            strip:SetWidth(2)
        else
            strip:SetPoint(edge .. "LEFT")
            strip:SetPoint(edge .. "RIGHT")
            strip:SetHeight(2)
        end
        cell.edges[#cell.edges + 1] = strip
    end
    return cell
end
local function PaintCell(cell, p, art, seconds, small)
    local w, h = small and 56 or p.w, small and 20 or p.h
    cell.frame:SetSize(w, h)
    cell.frame:Show()
    cell.icon:SetSize(h, h)
    Page.SetIcon(cell.icon, art)
    cell.icon:SetDesaturated(not seconds)
    cell.icon:SetAlpha(seconds and 1 or p.missing)
    local bar = p.bars and not small and seconds ~= nil
    cell.fill:SetShown(bar)
    if bar then
        cell.fill:SetSize((w - h) * seconds / 18, h)
        cell.fill:SetColorTexture(P.RGB(p.barColor))
    end
    local text = cell.time
    text:ClearAllPoints()
    if small or bar then text:SetPoint("RIGHT", -3, 0) else text:SetPoint("CENTER") end
    Text(text, p, small and 13 or seconds and p.timeSize or 13, seconds)
    Page.SetRaw(text, seconds and tostring(seconds) or "–")
    local glow = p.pandemic and seconds ~= nil and seconds <= 3
    for _, edge in ipairs(cell.edges) do
        edge:SetShown(glow)
        if glow then edge:SetColorTexture(P.RGB(p.ringColor)) end
    end
end

local function Place(view, x, y)
    view.x = min(view.limitX, max(-view.limitX, floor(x + .5)))
    view.y = min(view.limitY, max(-view.limitY, floor(y + .5)))
    view.group:ClearAllPoints()
    view.group:SetPoint("CENTER", view.area, "CENTER", view.x / view.scale, view.y / view.scale)
end
local function Stop(view)
    view:SetScript("OnUpdate", nil)
    view.dragX, view.owner = nil, nil
end
local function Drag(view)
    if P.Combat() or not view:IsVisible() then Stop(view) return end
    local x, y = Page.Cursor()
    if not x or not view.dragX then return end
    view.dx, view.dy = floor((x - view.dragX) / view.unit + .5), floor((y - view.dragY) / view.unit + .5)
    Place(view, view.startX + view.dx, view.startY + view.dy)
end
local function Begin(button)
    local view = button.view
    if P.Combat() or not view:IsVisible() then return end
    view.dragX, view.dragY = Page.Cursor()
    if not view.dragX then return end
    view.startX, view.startY = view.x, view.y
    view.savedX, view.savedY = P.Get(ID, "multiDotX"), P.Get(ID, "multiDotY")
    view.dx, view.dy = 0, 0
    view.owner, view.unit = S.Config(ID), Page.Scale(view)
    view:SetScript("OnUpdate", Drag)
end
local function Drop(button)
    local view = button.view
    if not view.dragX then return end
    Drag(view)
    local owner = view.owner
    Stop(view)
    if not owner or P.Combat() or owner ~= S.Config(ID) or not view:IsVisible() then return end
    -- The miniature may be clamped to the canvas. Apply the pointer delta
    -- to the actual position and never overwrite an axis the user left alone.
    if view.savedX ~= P.Get(ID, "multiDotX") or view.savedY ~= P.Get(ID, "multiDotY") then return end
    local x = view.dx ~= 0 and min(4000, max(-4000, view.savedX + view.dx)) or nil
    local y = view.dy ~= 0 and min(3000, max(-3000, view.savedY + view.dy)) or nil
    if x or y then P.SetMany(ID, { multiDotX = x, multiDotY = y }, Tr("Multi-DoT")) end
end
local function Cycle(button)
    local view = button.view
    if P.Combat() or view.dragX then return end
    local i = button.index
    view.states[i] = (view.states[i] or (i - 1) % 4 + 1) % 4 + 1
    view.ui.PaintPreview()
end

local function CreateEnemy(view, i)
    local holder = CreateFrame("Button", nil, view.group)
    holder.view, holder.index = view, i
    holder:RegisterForDrag("LeftButton")
    holder:SetScript("OnDragStart", Begin)
    holder:SetScript("OnDragStop", Drop)
    holder:SetScript("OnClick", Cycle)
    holder.title = Page.Label(holder, "GameFontHighlight")
    holder.bg = Back(holder)
    holder.cells = { Cell(holder), Cell(holder) }
    view.columns[i] = holder
    return holder
end
local function ChangeCount(view, delta)
    if P.Combat() then return end
    view.count = min(20, max(1, view.count + delta))
    view.ui.PaintPreview()
end
local function Build(ui)
    local view = CreateFrame("Frame", nil, ui.canvas)
    view.ui, view.columns, view.states = ui, {}, {}
    view:SetAllPoints(ui.canvas)
    view:SetScript("OnHide", Stop)
    view.area = CreateFrame("Frame", nil, view)
    view.area:SetPoint("TOPLEFT", 0, -42)
    view.area:SetPoint("BOTTOMRIGHT", 0, 34)
    view.group = CreateFrame("Frame", nil, view.area)
    view.countText = Page.Label(view.group, "GameFontHighlightSmall")
    view.countText:SetPoint("TOP")
    local plate = CreateFrame("Button", nil, view)
    plate:SetSize(94, 12)
    plate:SetPoint("TOP", view, "TOP", 0, -12)
    plate.view, plate.index = view, 2
    plate:SetScript("OnClick", Cycle)
    Back(plate):SetColorTexture(.67, .20, .22, 1)
    view.plate = plate
    view.tag = CreateFrame("Frame", nil, plate)
    view.tagBG, view.marker = Back(view.tag), Page.Label(view.tag, "GameFontHighlight")
    view.marker:SetPoint("CENTER")
    view.timer = Cell(plate)
    view.timer.bg = Back(view.timer.frame)
    view.minus = Page.Button(view, "−", 28, 24, function() ChangeCount(view, -1) end)
    view.minus:SetPoint("BOTTOMLEFT", 4, 1)
    view.number = Page.Label(view, "GameFontHighlight")
    view.number:SetPoint("LEFT", view.minus, "RIGHT", 4, 0)
    view.number:SetWidth(30)
    view.plus = Page.Button(view, "+", 28, 24, function() ChangeCount(view, 1) end)
    view.plus:SetPoint("LEFT", view.number, "RIGHT", 4, 0)
    view.move = Page.Button(view, "Move in Edit Mode", 156, 24, function()
        if not P.Combat() and S.CooldownManagerMultiDotReady and S.CooldownManagerMultiDotReady() then
            P.MoveOnScreen(ID, "multiDot", true)
        end
    end)
    view.move:SetPoint("BOTTOMRIGHT", -4, 1)
    view.notice = Page.Label(view, "GameFontHighlight")
    view.notice:SetPoint("CENTER", view.area, "CENTER")
    view.notice:SetJustifyH("CENTER")
    ui.dotPreview = view
    return view
end
local function Texture(id)
    local tex = id and C_Spell.GetSpellTexture(id)
    if Page.Public(tex) then return tex end
end
local function Times(view, i, second)
    local state = view.states[i] or (i - 1) % 4 + 1
    if state == 1 then return 13, second and 8 or nil end
    if state == 2 then
        if second then return nil, 1.8 end
        return 1.8
    end
    if state == 4 then return 2.4, second and 11 or nil end
end
local function Plate(view, p, i)
    local plate = view.plate
    local a, b = Times(view, i, p.b)
    local first = a and (not b or a <= b)
    local seconds, art = first and a or b, first and p.artA or p.artB
    plate.index = i
    plate:SetShown(p.mark or p.timer)
    local point, side, sign = "RIGHT", "LEFT", -1
    if p.right then point, side, sign = "LEFT", "RIGHT", 1 end
    local tag = view.tag
    tag:SetShown(p.mark)
    if p.mark then
        tag:ClearAllPoints()
        tag:SetSize(2 * p.labelSize, p.labelSize + 6)
        tag:SetPoint(point, plate, side, sign * 3, 0)
        view.tagBG:SetColorTexture(.025, .04, .065, p.background)
        Text(view.marker, p, p.labelSize)
        Page.SetRaw(view.marker, D.Caption(p, i))
    end
    local timer = view.timer
    if p.timer and seconds then
        timer.bg:SetColorTexture(.025, .04, .065, p.background)
        timer.frame:ClearAllPoints()
        timer.frame:SetPoint(point, plate, side, sign * (p.mark and 2 * p.labelSize + 5 or 3), 0)
        PaintCell(timer, p, art, seconds, true)
    else timer.frame:Hide() end
end

local function Repaint(ui)
    if ui.scope == "multiDot" and ui.live and not P.Combat() then ui.PaintPreview() end
end
function Page.PaintDotPreview(ui, width, height)
    local view = ui.dotPreview or Build(ui)
    if not view:IsShown() or ui.overviewGroup and ui.overviewGroup:IsShown() then Page.ReleaseOverview(ui) end
    if ui.targets:IsShown() then ui.targets:Hide() end
    ui.simulate:Hide()
    ui.snap:Hide()
    view:Show()
    local cfg = P.PreviewConfig(ID, ui.previewBody, Repaint, ui)
    local a, b = CDM.MultiDotIDs(cfg.multiDotSpells, Page.Spec())
    local p = D.Layout({ cfg = cfg, a = a, b = b }, cfg, b)
    p.font = S.ResolveFont and S.ResolveFont(cfg.font) or S.GlobalFontPath and S.GlobalFontPath()
    p.artA, p.artB = Texture(a), Texture(b)
    local n = view.count or max(3, cfg.multiDotThreshold)
    view.count = n
    Page.SetRaw(view.number, tostring(n))
    view.minus:SetEnabled(n > 1)
    view.plus:SetEnabled(n < 20)
    view.move:SetWidth(min(180, max(84, width - 112)))
    view.move:SetEnabled(a ~= nil and cfg.multiDotEnabled and P.EditModeReady()
        and S.CooldownManagerMultiDotReady and S.CooldownManagerMultiDotReady(true) or false)
    local notice
    if not a then notice = Tr("No DoTs selected")
    elseif n < cfg.multiDotThreshold then notice = Tr("Show from this many enemies") .. "  " .. cfg.multiDotThreshold end
    view.notice:SetShown(notice ~= nil)
    view.group:SetShown(not notice)
    if notice then
        view.plate:Hide()
        view.notice:SetWidth(width - 18)
        Page.SetRaw(view.notice, notice)
        return
    end
    local shown = min(p.limit, n)
    local w, h = D.Bounds(p, shown)
    local fit = min(1, (width - 16) / w, max(32, height - 90) / h)
    view.scale = ui.zoom:Scale(fit)
    view.group:SetSize(w, h)
    view.group:SetScale(view.scale)
    view.limitX = max(0, floor((width - w * view.scale) * .5))
    view.limitY = max(0, floor((height - 76 - h * view.scale) * .5))
    Place(view, cfg.multiDotX, cfg.multiDotY)
    ui.zoomBar:Refresh()
    view.countText:SetShown(p.header > 0)
    Text(view.countText, p, 12)
    Page.SetRaw(view.countText, D.Count(n, shown))
    for i = 1, shown do
        local col = view.columns[i] or CreateEnemy(view, i)
        local x, y = D.Place(p, i)
        col:Show()
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", view.group, "TOPLEFT", x, -y)
        col:SetSize(p.width, p.height)
        col.bg:SetColorTexture(.025, .04, .065, p.background)
        D.Title(p, col.title, col)
        Text(col.title, p, p.labelSize)
        Page.SetRaw(col.title, D.Caption(p, i))
        local t1, t2 = Times(view, i, b)
        for j = 1, 2 do
            local cell = col.cells[j]
            if j == 1 or b then
                cell.frame:ClearAllPoints()
                cell.frame:SetPoint("TOPLEFT", col, "TOPLEFT", p.left + (j - 1) * p.dx, -p.top - (j - 1) * p.dy)
                local seconds = t1
                if j == 2 then seconds = t2 end
                PaintCell(cell, p, j == 1 and p.artA or p.artB, seconds)
            else cell.frame:Hide() end
        end
    end
    for i = shown + 1, #view.columns do view.columns[i]:Hide() end
    Plate(view, p, min(2, shown))
end
