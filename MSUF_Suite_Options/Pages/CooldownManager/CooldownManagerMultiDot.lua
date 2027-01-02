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

local invalid = "Enter up to six different debuff IDs, separated by commas."
local function Current(spec)
    return { CDM.MultiDotIDs(P.Get(ID, "multiDotSpells"), spec) }
end
local function Save(spec, value)
    if not spec or P.Combat() then return end
    local text = CDM.SetMultiDotIDs(P.Get(ID, "multiDotSpells"), spec, value)
    return text and P.Set(ID, "multiDotSpells", text)
end
local function PickerRows(row, spec)
    local seen, n = {}, 0
    local function Reserve(id)
        if seen[id] then return false end
        if P.Suite.Client.isForever then return CDM.MultiDotFamily(id, seen) end
        seen[id] = true
        return true
    end
    for _, id in ipairs(Current(spec)) do Reserve(id) end
    local function Offer(id, header)
        if seen[id] then return end
        local name = Page.Plain(C_Spell.GetSpellName(id))
        if type(name) ~= "string" or name == "" or not Reserve(id) then return end
        if not seen[header] then
            n = n + 1
            row(n, "header", Tr(header))
            seen[header] = true
        end
        n = n + 1
        row(n, "entry", name, id, Page.Plain(C_Spell.GetSpellTexture(id)), true, nil, CDM.FAMILY.AURA, id)
    end
    for _, id in ipairs({ CDM.MultiDotIDs("", spec) }) do Offer(id, "Multi-DoT") end
    Page.PickerStock.EachBookSpell(function(id) Offer(id, "Spellbook") end)
    return n
end
local function Add(button)
    local spec = Page.Spec()
    if P.Combat() or not spec or #Current(spec) >= CDM.MAX_DOTS then return end
    local owner, list = S.Config(ID), P.Get(ID, "multiDotSpells")
    Page.TogglePicker(button, {
        title = "Tracked DoTs",
        Rows = function(row) return PickerRows(row, spec) end,
        Pick = function(id)
            if P.Combat() or Page.Spec() ~= spec or S.Config(ID) ~= owner or P.Get(ID, "multiDotSpells") ~= list then return end
            local ids = Current(spec)
            ids[#ids + 1] = id
            if not Save(spec, table.concat(ids, ",")) then return invalid end
        end,
    })
end
function Page.DotControls(parent, y, width, plus)
    local half = plus and width or (width - 6) / 2
    local preset = Page.Button(parent, "Use preset", half, 24, function()
        local spec = Page.Spec()
        if CDM.MultiDotPreset(spec) then Save(spec, nil) end
    end)
    if plus then
        preset:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y - 54)
        return plus, preset
    end
    local add = Page.Button(parent, "Add", half, 24, Add)
    add:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y - 54)
    preset:SetPoint("LEFT", add, "RIGHT", 6, 0)
    return add, preset
end
function Page.DotTip(tile)
    if tile.plus then return Page.ShowTip(tile, Tr("Add spells"), Tr("Tracked DoTs")) end
    Page.ShowTip(tile, tile.name, Page.Identity(tile.key),
        Tr("Left-click: settings \194\183 Drag: reorder \194\183 Middle-click: remove", true), Page.CustomLine(tile.key))
end
-- A DoT row uses the same controls as the other bars but only its spec's
-- ordered debuff IDs can be changed. Never send these keys to CommitDrop.
local function OwnsList(grid)
    return not P.Combat() and grid.spec == Page.Spec() and grid.owner == S.Config(ID)
        and grid.listText == P.Get(ID, "multiDotSpells")
end
function Page.DotClick(tile, mouse)
    local grid = tile.grid
    if not OwnsList(grid) then return end
    if tile.plus then return Add(tile) end
    if not tile.key then return end
    if mouse ~= "MiddleButton" then return Page.TogglePopover(tile) end
    local ids = Current(grid.spec)
    if ids[tile.index] ~= CDM.EntryID(tile.key) then return end
    Page.ClosePopups()
    table.remove(ids, tile.index)
    Save(grid.spec, table.concat(ids, ","))
end
function Page.DropDot(grid, tile, target, after)
    if not target or target.grid ~= grid or not OwnsList(grid) then return end
    local ids, from = Current(grid.spec), tile.index
    if not tile.key or ids[from] ~= CDM.EntryID(tile.key) then return end
    local to = target.plus and #ids + 1 or target.index + (after and 1 or 0)
    if to > from then to = to - 1 end
    if to == from or to < 1 or to > #ids then return end
    table.insert(ids, to, table.remove(ids, from))
    Save(grid.spec, table.concat(ids, ","))
end
local function Change(button)
    local pop, spec = Page.popover, Page.Spec()
    if P.Combat() or not pop.dot or not pop:IsShown() or pop.dotSpec ~= spec or pop.dotOwner ~= S.Config(ID) then return end
    local ids, index, step = Current(spec), pop.dotIndex, button.step
    if not index or "m" .. tostring(ids[index]) ~= pop.key then return end
    if step == 0 then table.remove(ids, index)
    elseif ids[index + step] then ids[index], ids[index + step] = ids[index + step], ids[index]
    else return end
    pop:Hide()
    Save(spec, table.concat(ids, ","))
end
function Page.DotActions(pop)
    if pop.dot and not pop.dotActions then
        local prev = Page.Button(pop, "‹", 44, 24, Change)
        local nextDot = Page.Button(pop, "›", 44, 24, Change)
        local remove = Page.Button(pop, "Remove", pop:GetWidth() - 128, 24, Change)
        prev:SetPoint("TOPLEFT", pop, "TOPLEFT", 12, -52)
        nextDot:SetPoint("LEFT", prev, "RIGHT", 8, 0)
        remove:SetPoint("LEFT", nextDot, "RIGHT", 8, 0)
        prev.step, nextDot.step, remove.step = -1, 1, 0
        P.M.AddTooltip(prev, Tr("Move earlier"), Tr("Tracked DoTs"), { hook = true })
        P.M.AddTooltip(nextDot, Tr("Move later"), Tr("Tracked DoTs"), { hook = true })
        pop.dotActions = { prev, nextDot, remove }
    end
    if not pop.dotActions then return end
    for _, action in ipairs(pop.dotActions) do action:SetShown(pop.dot) end
    if not pop.dot then return end
    pop.dotSpec, pop.dotOwner, pop.dotIndex = Page.Spec(), S.Config(ID), nil
    local ids = Current(pop.dotSpec)
    for i, id in ipairs(ids) do if pop.key == "m" .. id then pop.dotIndex = i end end
    pop.dotActions[1]:SetEnabled(pop.dotIndex and pop.dotIndex > 1 or false)
    pop.dotActions[2]:SetEnabled(pop.dotIndex and pop.dotIndex < #ids or false)
end

function Page.DotDefault(key)
    if key == "pandemic" then return P.Get(ID, "multiDotPandemic") end
    if key == "threshold" then return P.Get(ID, "multiDotWarning") end
    if key == "tenthsSeconds" then return 5 end
    if key == "glowStyle" then return 4 end
    return key == "timeText" or key == "showMissing"
end
local function Text(fs, p, size, seconds, look)
    local cfg = p.cfg
    if P.StylePreviewFont then
        P.StylePreviewFont(fs, p.font, size, outline[cfg.fontOutline] or "OUTLINE", cfg.fontRendering,
            cfg.fontShadow, cfg.fontShadowOpacity, cfg.fontShadowDistance)
    end
    look = look or p
    if seconds and seconds < look.warn then fs:SetTextColor(P.RGB(look.warnColor))
    else fs:SetTextColor(1, 1, 1) end
end
local function Back(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(frame)
    return bg
end
local function Edges(frame)
    local edges = {}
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
        edges[#edges + 1] = strip
    end
    return edges
end
local function Cell(parent, clickable)
    local frame = CreateFrame(clickable and "Button" or "Frame", nil, parent)
    local cell = { frame = frame, edges = Edges(frame) }
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetTexCoord(.08, .92, .08, .92)
    icon:SetPoint("LEFT")
    cell.icon, cell.time = icon, Page.Label(frame, "GameFontHighlight")
    cell.fill = frame:CreateTexture(nil, "BORDER")
    cell.fill:SetPoint("LEFT", icon, "RIGHT")
    return cell
end
local function SampleEffects(cell, p, look, seconds, pandemic)
    local ov, frame = look.ov, cell.frame
    local stacks = seconds and (frame.index == 1 and 3 or 2)
    if look.stacks and stacks then
        if not cell.stacks then
            cell.stacks = Page.Label(frame, "GameFontHighlightSmall")
            cell.stacks:SetPoint("BOTTOMRIGHT", -1, 1)
        end
        Text(cell.stacks, p, max(9, p.timeSize - 2))
        Page.SetRaw(cell.stacks, tostring(stacks))
        cell.stacks:Show()
    elseif cell.stacks then cell.stacks:Hide() end
    if S.CooldownManagerMultiDotSample then
        local hover = Page.dotGlowKey == frame.key and Page.dotGlowStyle or nil
        S.CooldownManagerMultiDotSample(frame, look, stacks, pandemic, hover)
    elseif pandemic then return look.ringColor
    elseif seconds and ov.auraGlow or not seconds and ov.missingGlow then
        return ov.glowColor and ov.glowColor ~= "" and ov.glowColor or "ffd200"
    end
    if seconds and ov.activeBorder ~= "" then return ov.activeBorder end
end
local function PaintCell(cell, p, art, seconds, small, style)
    local look = style or p
    local ov = style and look.ov
    local w, h = small and 56 or p.w, small and 20 or p.h
    cell.frame:SetSize(w, h)
    cell.frame:Show()
    cell.icon:SetSize(h, h)
    Page.SetIcon(cell.icon, art)
    cell.icon:SetDesaturated(not seconds)
    cell.icon:SetAlpha(seconds and 1 or look.showMissing == false and 0 or p.missing)
    local bar = p.bars and not small and seconds ~= nil
    cell.fill:SetShown(bar)
    if bar then
        cell.fill:SetSize((w - h) * seconds / 18, h)
        cell.fill:SetColorTexture(P.RGB(look.barColor))
    end
    local text = cell.time
    text:ClearAllPoints()
    if small or bar then text:SetPoint("RIGHT", -3, 0) else text:SetPoint("CENTER") end
    Text(text, p, small and 13 or seconds and p.timeSize or 13, seconds, look)
    text:SetShown(not style or seconds ~= nil and look.countdown or not seconds and look.showMissing)
    local value = seconds and (look.tenths and seconds >= look.tenths and math.ceil(seconds) or seconds)
    Page.SetRaw(text, value and tostring(value) or "–")
    local glow = look.pandemic and seconds ~= nil and seconds <= 3
    local color
    if ov then color = SampleEffects(cell, p, look, seconds, glow)
    elseif glow then color = look.ringColor end
    for _, edge in ipairs(cell.edges) do
        edge:SetShown(color ~= nil and color ~= false)
        if color then edge:SetColorTexture(P.RGB(color)) end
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
    if view.refreshGroups then
        view.states[i] = ((view.states[i] or i - 1) - 1) % (view.refreshGroups + 1)
    else
        view.states[i] = (view.states[i] or (i - 1) % 4 + 1) % 4 + 1
    end
    view.ui.PaintPreview()
end
local function OpenSpell(button, mouse)
    if P.Combat() or button.view.dragX then return end
    if mouse == "RightButton" then return Cycle(button) end
    local name = C_Spell.GetSpellName(button.spell)
    button.name = Page.Public(name) and type(name) == "string" and name or tostring(button.spell)
    Page.TogglePopover(button)
end
local function SpellCell(holder)
    local cell = Cell(holder, true)
    local button = cell.frame
    button.view, button.index = holder.view, holder.index
    button.multiDot, button.family, button.unit = true, CDM.FAMILY.AURA, "target"
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", Begin)
    button:SetScript("OnDragStop", Drop)
    button:SetScript("OnClick", OpenSpell)
    button:SetScript("OnHide", function(self)
        if self.gOn then S.CooldownManagerMultiDotSample(self) end
    end)
    local light = button:CreateTexture(nil, "HIGHLIGHT")
    light:SetAllPoints(button)
    light:SetColorTexture(1, 1, 1, .2)
    return cell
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
    holder.cells = {}
    view.columns[i] = holder
    return holder
end
local function ChangeCount(view, delta)
    if P.Combat() then return end
    view.count = min(D.MAX_ENEMIES, max(1, view.count + delta))
    view.ui.PaintPreview()
end
local function Build(ui)
    local view = CreateFrame("Frame", nil, ui.canvas)
    view.ui, view.columns, view.states = ui, {}, {}
    view:SetAllPoints(ui.canvas)
    view:SetScript("OnHide", function(self)
        Stop(self)
        local pop = Page.popover
        if pop and pop.dot and pop:IsShown() then pop:Hide() end
    end)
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
    view.add = Page.Button(view, "Add spells", 156, 24, Add)
    view.add:SetPoint("BOTTOMRIGHT", -4, 1)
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
function Page.RefreshDots(grid)
    local spec, owner = Page.Spec(), S.Config(ID)
    local list, spells = P.Get(ID, "multiDotSpells"), P.Get(ID, "spellsData")
    local changed = grid.listText ~= list or grid.spec ~= spec or grid.owner ~= owner
    if not changed and grid.spellText == spells and grid.height and not grid.loading then return grid.height end
    if changed then grid:CancelDrag() end
    grid.spec, grid.owner, grid.listText, grid.spellText = spec, owner, list, spells
    local entries, pop, waiting = {}, Page.popover, false
    local opened = pop and pop:IsShown() and pop.dot and pop.anchor and pop.anchor.grid == grid
    if opened and changed then pop:Hide() opened = false end
    for i, id in ipairs({ CDM.MultiDotIDs(list, spec) }) do
        local name = Page.Plain(C_Spell.GetSpellName(id))
        if type(name) ~= "string" or name == "" then name, waiting = tostring(id), true end
        entries[i] = { key = "m" .. id, texture = Texture(id), family = CDM.FAMILY.AURA, unit = "target",
            name = name }
    end
    local count, _, loading = grid:PaintTiles(entries, "multiDot", opened and pop.key, opened, spec)
    local _, stride = grid:Layout(count)
    local add = count < CDM.MAX_DOTS
    grid.plus:SetShown(add)
    grid.message:Hide()
    grid.height, grid.loading = (count + (add and 1 or 0)) * stride + 4, loading or waiting
    grid.host:SetHeight(grid.height)
    return grid.height
end
local function Seconds(view, i, j, count)
    if view.refreshGroups then return D.RefreshSample(i, j, view.refreshGroups, view.states[i]) end
    local state = view.states[i] or (i - 1) % 4 + 1
    if state == 1 then return j == 1 and 13 or 10 - j end
    if state == 2 and j == min(count, 2) then return 1.8 end
    if state == 4 then return j == 1 and 2.4 or 13 - j end
end
-- The sample has explicit refresh states. Live plates use Blizzard's window.
local function LabelGlow(view, p, seconds)
    local on = p.labelGlow and seconds ~= nil and seconds <= 3
    local glow = view.labelGlow
    if not on then
        if glow then glow:Hide() end
        return
    end
    if not glow then
        glow = CreateFrame("Frame", nil, view.tag)
        glow:Hide()
        glow:SetAllPoints(view.tag)
        glow.edges = Edges(glow)
        local engine = P.Suite.GlowEngine
        local pulse = engine.Pulse(glow, engine.Styles[3].pulse)
        glow:SetScript("OnShow", function() pulse:Play() end)
        glow:SetScript("OnHide", function() pulse:Stop() end)
        view.labelGlow = glow
    end
    for _, edge in ipairs(glow.edges) do edge:SetColorTexture(P.RGB(p.ringColor)) end
    glow:Show()
end
local function Plate(view, p, i)
    local plate = view.plate
    local seconds, art
    for j, look in ipairs(p.looks) do
        local time = Seconds(view, i, j, #p.looks)
        if time and (not seconds or time < seconds) then seconds, art = time, look.art end
    end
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
    LabelGlow(view, p, seconds)
    local timer = view.timer
    if p.timer and seconds then
        timer.bg:SetColorTexture(.025, .04, .065, p.background)
        timer.frame:ClearAllPoints()
        timer.frame:SetPoint(point, plate, side, sign * (p.mark and 2 * p.labelSize + 5 or 3), 0)
        PaintCell(timer, p, art, seconds, true)
    else timer.frame:Hide() end
end

local function Enemies(view, p, shown)
    local groups = p.refreshOnly and min(#p.looks, max(1, shown - 1)) or nil
    if view.refreshGroups ~= groups then view.refreshGroups, view.states = groups, {} end
    for i = 1, shown do
        local col = view.columns[i] or CreateEnemy(view, i)
        local x, y = D.Place(p, i)
        col:Show()
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", view.group, "TOPLEFT", x, -y)
        col:SetSize(p.width, p.height)
        col.bg:SetShown(not p.refreshOnly)
        col.bg:SetColorTexture(.025, .04, .065, p.background)
        D.Title(p, col.title, col)
        Text(col.title, p, p.labelSize)
        Page.SetRaw(col.title, D.Caption(p, i))
        local visible = false
        for j, look in ipairs(p.looks) do
            local cell = col.cells[j] or SpellCell(col)
            col.cells[j] = cell
            local frame = cell.frame
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", col, "TOPLEFT", p.left + (j - 1) * p.dx, -p.top - (j - 1) * p.dy)
            frame.spell, frame.key, frame.texture = look.id, "m" .. look.id, look.art
            local seconds = Seconds(view, i, j, #p.looks)
            if not p.refreshOnly or seconds then
                if p.refreshOnly then
                    cell.bg = cell.bg or Back(frame)
                    cell.bg:SetColorTexture(.025, .04, .065, p.background)
                    cell.bg:Show()
                elseif cell.bg then cell.bg:Hide() end
                PaintCell(cell, p, look.art, seconds, false, look)
                visible = true
            else
                frame:Hide()
            end
        end
        col.title:SetShown(visible)
        for j = #p.looks + 1, #col.cells do col.cells[j].frame:Hide() end
    end
    for i = shown + 1, #view.columns do view.columns[i]:Hide() end
    Plate(view, p, min(2, shown))
end
local function Repaint(ui)
    if ui.scope == "multiDot" and ui.live and not P.Combat() then ui.PaintPreview() end
end
function Page.DotGlow(key, value)
    if key == Page.dotGlowKey and value == Page.dotGlowStyle then return end
    Page.dotGlowKey, Page.dotGlowStyle = key, value
    if Page.ui and Page.ui.dotPreview and Page.ui.dotPreview:IsShown() then Repaint(Page.ui) end
end
local function RefreshDotPopover(pop)
    if not (pop and pop.dot and pop:IsShown()) then return end
    if not pop.anchor or not pop.anchor:IsVisible() then return pop:Hide() end
    Page.PaintPopover()
    Page.PositionSpellPopup(pop, pop.anchor)
end
function Page.PaintDotPreview(ui, width, height)
    local view = ui.dotPreview or Build(ui)
    if not view:IsShown() or ui.overviewGroup and ui.overviewGroup:IsShown() then Page.ReleaseOverview(ui) end
    if ui.targets:IsShown() then ui.targets:Hide() end
    ui.simulate:Hide()
    ui.snap:Hide()
    view:Show()
    local cfg = P.PreviewConfig(ID, ui.previewBody, Repaint, ui)
    local spec, profile = Page.Spec(), S.Config(ID)
    local ids = { CDM.MultiDotIDs(cfg.multiDotSpells, spec) }
    local a, pop = ids[1], Page.popover
    if pop and pop.dot and pop:IsShown() and
        (view.spec ~= spec or view.list ~= cfg.multiDotSpells or view.profile ~= profile) then pop:Hide() end
    view.spec, view.list, view.profile = spec, cfg.multiDotSpells, profile
    local p = D.Layout({ cfg = cfg, looks = {} }, cfg, #ids)
    p.font = S.ResolveFont and S.ResolveFont(cfg.font) or S.GlobalFontPath and S.GlobalFontPath()
    local n = view.count or max(3, cfg.multiDotThreshold)
    if cfg.multiDotLimit ~= view.limit then
        -- Simulated enemies and visible slots differ in low resource mode.
        if cfg.multiDotLimit > 5 or view.limit then n = max(cfg.multiDotThreshold, cfg.multiDotLimit) end
        view.limit = cfg.multiDotLimit
    end
    view.count = n
    Page.SetRaw(view.number, tostring(n))
    view.minus:SetEnabled(n > 1)
    view.plus:SetEnabled(n < D.MAX_ENEMIES)
    view.add:SetWidth(min(180, max(84, width - 112)))
    view.add:SetEnabled(spec ~= nil and #ids < CDM.MAX_DOTS)
    local notice
    if not a then notice = Tr("No DoTs selected")
    elseif n < cfg.multiDotThreshold then notice = Tr("Show from this many enemies") .. "  " .. cfg.multiDotThreshold end
    view.notice:SetShown(notice ~= nil)
    view.group:SetShown(not notice)
    if notice then
        view.plate:Hide()
        view.notice:SetWidth(width - 18)
        Page.SetRaw(view.notice, notice)
        return RefreshDotPopover(pop)
    end
    local shown = min(p.limit, n)
    local choices = Page.EffectiveSpells(spec)
    local trial = cfg.spellPreview
    for j, id in ipairs(ids) do
        local key = "m" .. id
        local look = D.Spell(p, trial and trial.slot == "multiDot" and trial.key == key and trial.fields or choices[key])
        look.id, look.art = id, Texture(id)
        p.looks[j] = look
    end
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
    Enemies(view, p, shown)
    RefreshDotPopover(pop)
end
