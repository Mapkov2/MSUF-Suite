local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
-- Shared icon interactions for the docked editor and the live Suite bars.
-- A pooled button handles each drawn entry, plus one button adds spells.
local Page = P.CDMPage
local M, UIParent = P.M, UIParent
local ID, PAGE = Page.ID, Page.PAGE
local KIND, ALIGN, GROW = P.Suite.CDM.KIND, P.Suite.CDM.ALIGN, P.Suite.CDM.GROW
local SECTION = "suite_cooldownManager_preview"
-- The + tile beside the drawing (canvas units).
local PLUS, PLUS_GAP = 28, 6
Page.PREVIEW_SECTION, Page.PREVIEW_PLUS, Page.PREVIEW_PLUS_GAP = SECTION, PLUS, PLUS_GAP
local max, min, floor, abs = math.max, math.min, math.floor, math.abs

-- A pooled, invisible button lies on every drawn icon (or buff bar row):
-- hover outline and tooltip, click (left or right) for the spell's popover
-- under the icon, middle-click to remove, drag to reorder or onto a bar
-- chip. Sample icons of an empty bar and the + tile open the spell picker.
-- Nothing runs per frame except a drag; hovering allocates nothing.
local function Ring(hit, on)
    if hit.ringOn == on then return end
    hit.ringOn = on
    local lines = hit.lines
    for i = 1, #lines do lines[i]:SetShown(on) end
end
-- Popover state (Widgets calls it through Light).
local function HitLight(self, on)
    self.opened = on == true
    Ring(self, self.opened or self.hovered == true)
end
local function BarSlot(ui) return ui.slot or Page.selected end

local function SelectBar(ui)
    return not ui.slot or ui.slot == Page.selected and not (Page.ui and Page.ui.scope == "all") or Page.Select(ui.slot)
end

local function HitTile(hit)
    if hit.liveTile then return hit.liveTile end
    local grid = hit.key and hit.ui.grid
    return grid and grid:Tile(hit.key) or nil
end
local function HitName(hit, tile)
    return tile and Page.Public(tile.name) and tile.name or hit.key
end

local function HitEnter(self)
    local ui = self.ui
    if P.Combat() or ui.drag.active or Page.previewDragging then return end
    self.hovered = true
    self.hover:Show()
    Ring(self, true)
    local tips = ui.tips
    if not self.key then
        Page.ShowTip(self, tips.sampleTitle, tips.sample)
        return
    end
    local tile = HitTile(self)
    local state = self.dimmed and tips.unlearned or tile and (tile.hidden and Page.HiddenText(tile.hiddenBy) or Page.PlaceText(tile)) or nil
    Page.ShowTip(self, HitName(self, tile), tips.hint, state, Page.CustomLine(self.key))
end
local function HitLeave(self)
    self.hovered = false
    self.hover:Hide()
    Ring(self, self.opened == true)
    Page.HideTip(self)
end

-- Drag within the drawing; an icon of a live bar also drops on another live
-- bar of its family. Read the flow at drag start and on bar changes.
local function DragCancel(drag)
    drag.host:SetScript("OnUpdate", nil)
    local hit, active = drag.hit, drag.active
    if hit then hit.dim:SetShown(hit.dimmed == true) end
    local count, origin = drag.count, drag.origin
    if count and origin and active then
        count:ClearAllPoints()
        count:SetPoint(origin[1], origin[2], origin[3], origin[4], origin[5])
    end
    drag.count, drag.origin, drag.xKey, drag.yKey, drag.sx, drag.sy = nil, nil, nil, nil, nil, nil
    drag.hit, drag.active, drag.key, drag.family, drag.name = nil, nil, nil, nil, nil
    drag.dropHit, drag.dropAfter, drag.dropSlot, drag.chip, drag.markTarget = nil, nil, nil, nil, nil
    drag.dropUi, drag.flowUi = nil, nil
    drag.marker:Hide()
    if active then
        Page.previewDragging = nil
        Page.HideGhost()
        Page.HighlightChip(nil)
    end
end
local function Flow(drag, ui)
    drag.flowUi = ui
    local view = ui.layoutView
    local cooldown = ui.kind == KIND.COOLDOWN and not view.cooldownDuration
    local later = cooldown and view.laterPerRow or 0
    drag.perRow = nil
    if (cooldown or ui.kind == KIND.AURA_ICON) and view.centerFirst and view.align == ALIGN.CENTER then
        drag.perRow = view.perRow
        drag.laterPerRow = later > 0 and later or view.perRow
    end
    if cooldown and ui.hitCount >= 2 then
        local vertical = view.vertical
        -- With one icon per occupied row, alignment can shift the centers farther sideways than along the stack.
        if view.perRow == 1 and (later <= 1 or ui.hitCount == 2) then
            local sign = vertical and 1 or -1
            drag.axis = vertical and "x" or "y"
            drag.sign = view.grow == GROW.UP and -sign or sign
        else
            drag.axis, drag.sign = vertical and "y" or "x", vertical and -1 or 1
        end
        return
    end
    local axis, sign = "x", 1
    if ui.kind == KIND.AURA_BAR then axis, sign = "y", -1 end
    local first, second = ui.hits[1], ui.hits[2]
    if ui.hitCount >= 2 and first and second then
        local x1, y1 = first:GetCenter()
        local x2, y2 = second:GetCenter()
        if Page.Public(x1) and Page.Public(y1) and Page.Public(x2) and Page.Public(y2)
            and type(x1) == "number" and type(y1) == "number" and type(x2) == "number" and type(y2) == "number" then
            local dx, dy = x2 - x1, y2 - y1
            if abs(dx) >= abs(dy) then
                axis, sign = "x", dx >= 0 and 1 or -1
            else
                axis, sign = "y", dy >= 0 and 1 or -1
            end
        end
    end
    drag.axis, drag.sign = axis, sign
end
-- Center-out icons alternate sides of the midpoint in list order.
-- Each hit's outer half inserts after it; its inner half inserts before it.
local function TargetSign(drag, target)
    if not drag.perRow or target.plus then return drag.sign end
    local ordinal = target.index - 1
    if ordinal >= drag.perRow then ordinal = (ordinal - drag.perRow) % drag.laterPerRow end
    return ordinal > 0 and ordinal % 2 == 0 and -drag.sign or drag.sign
end
local function DragStart(drag)
    local hit = drag.hit
    local tile = HitTile(hit)
    drag.active, drag.key = true, hit.key
    Page.previewDragging = true
    drag.family = tile and tile.family or Page.Family(BarSlot(hit.ui))
    drag.name = HitName(hit, tile)
    Page.ClosePopups()
    Page.HideTip(hit)
    Page.ShowGhost(tile and tile.texture or nil)
    hit.dim:Show()
    Flow(drag, hit.ui)
end
local function Mark(drag, target, after)
    if drag.markTarget == target and drag.markAfter == after then return end
    drag.markTarget, drag.markAfter = target, after
    local marker = drag.marker
    if not target then
        marker:Hide()
        return
    end
    marker:ClearAllPoints()
    local lead = after == (drag.targetSign > 0)
    if drag.axis == "y" and not target.plus then
        marker:SetSize(max(8, (tonumber((target:GetWidth())) or 20) + 4), 2)
        marker:SetPoint("CENTER", target, lead and "TOP" or "BOTTOM", 0, 0)
    else
        marker:SetSize(2, max(8, (tonumber((target:GetHeight())) or 20) + 4))
        marker:SetPoint("CENTER", target, (lead and not target.plus) and "RIGHT" or "LEFT", 0, 0)
    end
    marker:Show()
end
-- The icon (or + tile) of ui under the cursor.
local function Under(ui)
    for i = 1, ui.hitCount do
        local hit = ui.hits[i]
        if hit:IsMouseOver() then return hit end
    end
    if ui.plus.pvShown and ui.plus:IsMouseOver() then return ui.plus end
end
-- Whether a drop on target lands after it, in the flow of target's bar.
local function After(drag, target, x, y)
    if target.plus then return false end
    local cx, cy = target:GetCenter()
    local scale = Page.Scale(target)
    if not (Page.Public(cx) and Page.Public(cy) and type(cx) == "number" and type(cy) == "number") then return false end
    local delta = drag.axis == "y" and (y / scale - cy) or (x / scale - cx)
    return delta * drag.targetSign > 0
end
local function DragTarget(drag, x, y)
    local ui = drag.hit.ui
    local chip = Page.ChipUnderCursor()
    if chip == BarSlot(ui) then chip = nil end
    if drag.chip ~= chip then
        drag.chip = chip
        Page.HighlightChip(chip)
    end
    drag.dropSlot, drag.dropUi = chip, nil
    if chip then
        drag.dropHit = nil
        Mark(drag, nil)
        return
    end
    local into, target = ui, Under(ui)
    -- A live icon off its own bar: another live bar on screen.
    if not target and ui.slot then
        into, target = Page.ScreenDropTarget(ui.slot, drag.family)
        if into then drag.dropSlot, drag.dropUi = into.slot, into end
    end
    if target and target ~= drag.dropHit then
        if drag.flowUi ~= into then Flow(drag, into) end
        drag.targetSign = TargetSign(drag, target)
    end
    local after = target and After(drag, target, x, y) or false
    drag.dropHit, drag.dropAfter = target, after
    Mark(drag, target, after)
end
-- With the Stacks or Cooldown number part picked, a press on that drawn text drags the bar's X and Y of it
-- (every icon shares them): the pressed text follows the cursor, one write on release. The countdown is a
-- cooldown icon's own swipe text or a buff row's duration.
local TEXT_DRAG = {
    stacks = { "stackX", "stackY", function(part) return part.count end },
    number = { "cdX", "cdY", function(part) return part.dur or part.cd and part.cd:GetCountdownFontString() end },
}
local function TextPress(drag, hit)
    local page, icon = Page.ui, hit.region
    local part, spec = icon and (icon.part or icon), page and TEXT_DRAG[page.inspectedKey]
    local text = spec and part and spec[3](part)
    if hit.ui.slot or not text or not P.PreviewInteraction.UnderGlyph(text) then return end
    local slot = Page.selected
    local keys = P.Suite.CDM.KEYS[slot]
    local xKey, yKey = keys[spec[1]], keys[spec[2]]
    if not (xKey and Page.Relevant(slot, spec[1]) and P.RuleEnabled(ID, P.catalog[ID].rules[xKey])) then return end
    local origin = { text:GetPoint(1) }
    if not (Page.Public(origin[4]) and Page.Public(origin[5]) and type(origin[4]) == "number" and type(origin[5]) == "number") then return end
    drag.count, drag.origin, drag.xKey, drag.yKey = text, origin, xKey, yKey
    drag.x0, drag.y0 = tonumber(P.Get(ID, xKey)) or 0, tonumber(P.Get(ID, yKey)) or 0
end
local function Offset(key, value)
    local rule = P.catalog[ID].rules[key]
    return max(rule.min, min(rule.max, floor(value + 0.5)))
end
local function TextMove(drag, x, y)
    local count, origin = drag.count, drag.origin
    local scale = Page.Scale(count)
    -- Global scaling multiplies the offsets (CDM Settings SCALED): a drawn unit is that many setting units.
    local unit = (tonumber(P.Get(ID, "globalScale")) or 100) / 100
    drag.sx = Offset(drag.xKey, drag.x0 + (x - drag.x) / scale / unit)
    drag.sy = Offset(drag.yKey, drag.y0 + (y - drag.y) / scale / unit)
    count:ClearAllPoints()
    count:SetPoint(origin[1], origin[2], origin[3], origin[4] + (drag.sx - drag.x0) * unit, origin[5] + (drag.sy - drag.y0) * unit)
end
local function TextDrop(drag)
    local xKey, yKey, sx, sy = drag.xKey, drag.yKey, drag.sx, drag.sy
    local changed = sx ~= nil and not P.Combat() and (sx ~= drag.x0 or sy ~= drag.y0)
    -- A written offset places the text again (the runtime restyles): it stays where it was dropped.
    if changed then drag.origin = nil end
    DragCancel(drag)
    if changed then P.SetMany(ID, { [xKey] = sx, [yKey] = sy }) end
end
local function DragDrop(drag)
    if drag.count then return TextDrop(drag) end
    local ui = drag.hit.ui
    local key, family, name, slot = drag.key, drag.family, drag.name, drag.dropSlot
    local target, after, into = drag.dropHit, drag.dropAfter, drag.dropUi or ui
    local targetKey = target and not target.plus and target.key
    local nextHit = targetKey and target.index < into.hitCount and into.hits[target.index + 1]
    local beforeKey = nextHit and nextHit.key or nil
    DragCancel(drag)
    if not (slot or targetKey or target == ui.plus) or not SelectBar(ui) then return end
    if targetKey then
        local grid = Page.ui and Page.ui.grid
        if not after then
            beforeKey = targetKey
        elseif into == ui and grid and grid.mSlot == BarSlot(ui) and grid.mSpec == Page.Spec() and grid:Tile(targetKey) then
            beforeKey = grid:NextKey(targetKey)
        end
    end
    Page.CommitDrop(key, family, name, slot, beforeKey)
end
local function DragUpdate(host)
    local drag = host.drag
    if P.Combat() or not drag.hit then
        DragCancel(drag)
        return
    end
    local x, y = Page.Cursor()
    if not x then return end
    if not drag.active then
        local scale = Page.Scale(host)
        local dx, dy = (x - drag.x) / scale, (y - drag.y) / scale
        if dx * dx + dy * dy < 9 then return end
        if not drag.count then
            DragStart(drag)
        else
            drag.active, Page.previewDragging = true, true
            Page.ClosePopups()
            Page.HideTip(drag.hit)
        end
    end
    if drag.count then return TextMove(drag, x, y) end
    Page.MoveGhost(x, y)
    DragTarget(drag, x, y)
end

local function HitDown(self, button)
    self.suppressClick = nil
    if button ~= "LeftButton" or not self.key or P.Combat() then return end
    local x, y = Page.Cursor()
    if not x then return end
    local drag = self.ui.drag
    DragCancel(drag)
    drag.hit, drag.x, drag.y = self, x, y
    TextPress(drag, self)
    drag.host:SetScript("OnUpdate", DragUpdate)
end
local function HitUp(self, button)
    if button ~= "LeftButton" then return end
    local drag = self.ui.drag
    if drag.active and drag.hit == self then
        self.suppressClick = true
        DragDrop(drag)
    elseif drag.hit == self then
        DragCancel(drag)
    end
end
local function OpenHit(self, button)
    if self.plus then
        if self.pvShown and not P.Combat() and SelectBar(self.ui) then Page.TogglePicker(self) end
        return
    end
    local key = self.key
    if P.Combat() or key == nil or not SelectBar(self.ui) or self.key ~= key then return end
    if not key then
        Page.TogglePicker(self)
        return
    end
    local page = Page.ui
    if page and page.looks and page.mod.inspector.Part(page).key ~= "spells" then Page.FocusSection("spells") end
    local tile = HitTile(self)
    if button == "MiddleButton" then
        Page.ClosePopups()
        Page.RemoveWithUndo(Page.selected, key, tile and Page.Public(tile.name) and tile.name or nil)
        return
    end
    if tile and button == "RightButton" then return Page.OpenSpellMenu(self, tile) end
    if tile then Page.TogglePopover(tile, self) end
end
local function AddTargets(targets, ui)
    for i = 1, ui.hitCount do targets[#targets + 1] = ui.hits[i] end
    if ui.plus and ui.plus.pvShown then targets[#targets + 1] = ui.plus end
end

local function PickLabel(hit)
    local name = hit.plus and hit.ui.tips.plusTitle or hit.key and HitName(hit, HitTile(hit)) or hit.ui.tips.sampleTitle
    if hit.ui.slot then return Page.BarName(hit.ui.slot) .. " - " .. tostring(name) end
    return tostring(name)
end

local function PickKey(hit)
    return tostring(BarSlot(hit.ui)) .. "/" .. tostring(hit.plus or hit.key or hit.index)
end

-- The preview draws counts, keybinds and timer-bar captions on one button.
-- The inspector binds the c1 rule to the selected bar through Page.KeyFn.
local function DetailSection(suffix)
    return suffix:sub(1, 3) == "bar" and "barstyle" or "text"
end
local function DetailLabel(suffix)
    local rule = P.catalog[ID].rules[P.Suite.CDM.KEYS.c1[suffix]]
    return rule.label
end
local function PickDetail(hit)
    local icon = hit.region
    if not icon or hit.ui.slot or hit.plus or hit.key == nil or not hit:IsVisible() then return false end
    local slot, key = Page.selected, hit.key
    local function Collect(add)
        local function Painted(region, suffix)
            if region and Page.Relevant(slot, suffix) then add(region, suffix) end
        end
        local part = icon.part or icon
        local bar = part.bar or icon.timerBar
        Painted(part.count, "stackSize")
        Painted(icon.keyText, "keybindSize")
        Painted(part.dur, Page.Relevant(slot, "cdSize") and "cdSize" or "barTime")
        if icon.part then Painted(part.name, "barName") end
        if bar then
            if not icon.part then Painted(bar.name, "barName") end
            Painted(bar.spark, "barSpark")
        end
        local cd = icon.chargeTime and icon.chargeCd or icon.cd
        if cd and cd.GetCountdownFontString and cd:IsVisible() and icon.lastTime ~= false then
            Painted(cd:GetCountdownFontString(), "cdSize")
        end
    end
    local function Open(suffix)
        if P.Combat() or slot ~= Page.selected or hit.key ~= key or hit.region ~= icon or not hit:IsVisible() then return end
        if not Page.Relevant(slot, suffix) then return end
        Page.ClosePopups()
        local section = DetailSection(suffix)
        if Page.ui and Page.ui.looks then return Page.ui.mod.nav.Reveal(Page.Key(suffix)) end
        local field = P.Suite.CDM.KEYS.c1[suffix]
        if not P.PreviewInteraction.RevealDetail(PAGE, ID, field, "suite_cooldownManager_" .. section) then
            Page.FocusSection(section)
        end
    end
    return P.PreviewInteraction.PickDetails(Collect, DetailLabel, Open)
end

local function HitClick(self, button)
    if self.suppressClick then
        self.suppressClick = nil
        return
    end
    if P.Combat() then return end
    if button ~= "LeftButton" then return OpenHit(self, button) end
    local targets = {}
    if self.ui.slot then Page.ScreenPickTargets(targets, AddTargets) else AddTargets(targets, self.ui) end
    -- Resolve the card before opening a child. A deferred selection happens
    -- under the picker, so never re-test the cursor over its rows.
    local function Open(hit) OpenHit(hit, button) end
    if P.PreviewInteraction.TryOverlapPicker({ clicked = self, handles = targets, select = Open,
        label = PickLabel, groupKey = PickKey }) then return end
    if not PickDetail(self) then Open(self) end
end

local function HitHide(self)
    local drag = self.ui.drag
    if drag.hit == self then DragCancel(drag) end
    if self.hovered then HitLeave(self) end
end

local HIT_SIDES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
    { "TOPRIGHT", "BOTTOMRIGHT" } }

local function NewHit(ui, index)
    local hit = CreateFrame("Button", nil, ui.canvas)
    hit:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    hit.ui, hit.index, hit.lines, hit.Light = ui, index, {}, HitLight
    hit.dim = hit:CreateTexture(nil, "ARTWORK")
    hit.dim:SetAllPoints(hit)
    hit.dim:SetColorTexture(0, 0, 0, 0.5)
    hit.dim:Hide()
    local r, g, b = Page.Accent()
    hit.hover = hit:CreateTexture(nil, "OVERLAY")
    hit.hover:SetAllPoints(hit)
    hit.hover:SetColorTexture(r, g, b, 0.16)
    hit.hover:Hide()
    -- Outline: top, bottom, left, right.
    for i = 1, 4 do
        local line = hit:CreateTexture(nil, "OVERLAY", nil, 1)
        line:SetPoint(HIT_SIDES[i][1], hit, HIT_SIDES[i][1], 0, 0)
        line:SetPoint(HIT_SIDES[i][2], hit, HIT_SIDES[i][2], 0, 0)
        if i <= 2 then line:SetHeight(2) else line:SetWidth(2) end
        line:SetColorTexture(r, g, b, 1)
        line:Hide()
        hit.lines[i] = line
    end
    -- Same marks as the spell tiles, with the full reason in the tooltip.
    hit.mark = hit:CreateTexture(nil, "OVERLAY", nil, 2)
    hit.mark:SetSize(6, 6)
    hit.mark:SetPoint("TOPRIGHT", hit, "TOPRIGHT", -2, -2)
    hit.mark:SetColorTexture(r, g, b, 1)
    hit.mark:Hide()
    hit.ruleMark = Page.NewHiddenEye(hit)
    hit.ringOn, hit.markOn, hit.ruleOn = false, false, false
    hit:SetScript("OnEnter", HitEnter)
    hit:SetScript("OnLeave", HitLeave)
    hit:SetScript("OnMouseDown", HitDown)
    hit:SetScript("OnMouseUp", HitUp)
    hit:SetScript("OnClick", HitClick)
    hit:SetScript("OnHide", HitHide)
    if ui.zoom then ui.zoom.input:Button(hit) end
    return hit
end

local function PlusEnter(self)
    if P.Combat() or self.ui.drag.active or Page.previewDragging then return end
    self.hover:Show()
    Page.ShowTip(self, self.ui.tips.plusTitle, self.ui.tips.plus)
end
local function PlusLeave(self)
    self.hover:Hide()
    Page.HideTip(self)
end
local function NewPlus(ui)
    local plus = PixelLayoutRegion(CreateFrame("Button", nil, ui.canvas))
    plus:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    plus.ui, plus.plus = ui, true
    local fill = plus:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(plus)
    fill:SetColorTexture(0.05, 0.07, 0.11, 0.92)
    local r, g, b = Page.Accent()
    for i = 1, 2 do
        local line = plus:CreateTexture(nil, "ARTWORK")
        line:SetPoint("CENTER", plus, "CENTER", 0, 0)
        line:SetSize(i == 1 and 12 or 2, i == 1 and 2 or 12)
        line:SetColorTexture(r, g, b, 1)
    end
    plus.hover = plus:CreateTexture(nil, "OVERLAY")
    plus.hover:SetAllPoints(plus)
    plus.hover:SetColorTexture(r, g, b, 0.2)
    plus.hover:Hide()
    plus:SetScript("OnEnter", PlusEnter)
    plus:SetScript("OnLeave", PlusLeave)
    plus:SetScript("OnClick", HitClick)
    if ui.zoom then ui.zoom.input:Button(plus) end
    plus:Hide()
    plus.pvShown = false
    if not ui.slot and M.RegisterControlMetadata then
        M.RegisterControlMetadata(plus, P.Meta(PAGE, ID, "preview.add", "action", SECTION), "Add spells", "button")
    end
    return plus
end

local function BadgePoint(ui)
    local cdm = P.Suite.CDM
    local keys = cdm.KEYS[BarSlot(ui)]
    local get = ui.slot and P.Get or P.PreviewValue
    if not get(ID, keys.barIcon) or get(ID, keys.barIconSide) == cdm.BAR_ICON_SIDE.RIGHT then return "BOTTOMRIGHT" end
    return get(ID, keys.fillAxis) > 2 and "TOPLEFT" or "BOTTOMLEFT"
end

-- The marks follow the spell options in effect for this specialization and
-- the spell list's tiles (which know what a bar rule hides); called after
-- either changes. Writes on change only.
local function PaintMarks(ui, spec, spells)
    ui.firstGuest = nil
    if ui.hitCount == 0 then return spells end
    spells = spells or Page.EffectiveSpells(spec)
    local grid = ui.grid
    local point = ui.kind ~= KIND.AURA_BAR and "BOTTOMRIGHT"
    for i = 1, ui.hitCount do
        local hit = ui.hits[i]
        local key = hit.key
        local own = key and spells[key] ~= nil or false
        local tile = key and grid and grid:Tile(key)
        local hidden = tile ~= nil and tile ~= false and tile.hidden == true
        if hit.markOn ~= own then
            hit.markOn = own
            hit.mark:SetShown(own)
        end
        if hit.ruleOn ~= hidden then
            hit.ruleOn = hidden
            hit.ruleMark:SetShown(hidden)
        end
        local drawn = tile or hit.liveTile
        local texture = drawn and Page.Plain(drawn.guestTexture)
        if texture then
            if not point then point = BadgePoint(ui) end
            if not ui.slot then
                hit.guestTexture, hit.nextGuest = texture, ui.firstGuest
                ui.firstGuest = hit
            end
        elseif hit.guestTexture then
            hit.guestTexture, hit.nextGuest = nil, nil
        end
        Page.PaintPlaceBadge(hit, texture, hit, point)
    end
    return spells
end
local function AddOnLeft(ui, anchor, size)
    if not ui.slot then return false end
    local right, width = anchor:GetRight(), UIParent:GetWidth()
    if not Page.Public(right) or not Page.Public(width) or type(right) ~= "number" or type(width) ~= "number" then return false end
    return (right + size + PLUS_GAP) * Page.Scale(anchor) > width * Page.Scale(UIParent)
end

local function SizePlus(ui, region, dockScale)
    -- As tall as one drawn icon (or row), within 16 and PLUS.
    local plus, size = ui.plus, PLUS
    local height = region and region:GetHeight()
    if Page.Public(height) and type(height) == "number" and height > 0 then
        local scale = dockScale or ui.slot and 1 or ui.handle.scale * (tonumber((ui.stage:GetScale())) or 1)
        size = max(16, min(PLUS, floor(height * scale + 0.5)))
    end
    if plus.size ~= size then
        plus.size = size
        plus:SetSize(size, size)
    end
    return size
end

-- Keep requested guests even when the previous hit size was temporarily unreadable.
function Page.RefitPreviewIcons(ui, frame)
    SizePlus(ui, ui.hitCount > 0 and frame.items[1], ui.handle.scale * ui.stageScale)
    local hit = ui.firstGuest
    if not hit then return end
    local point = ui.kind == KIND.AURA_BAR and BadgePoint(ui) or "BOTTOMRIGHT"
    while hit do
        Page.PaintPlaceBadge(hit, hit.guestTexture, hit, point)
        hit = hit.nextGuest
    end
end

-- Lays the buttons over what the runtime drew (see Preview.lua for the
-- holder fields). Writes only what changed.
local function PaintHits(ui, frame, editable, spec, spells)
    local items, keys, dims = frame and frame.items, frame and frame.keys, frame and frame.dim
    local tiles, anchor = frame and frame.tiles, frame and (frame.anchor or frame)
    local count = editable and type(items) == "table" and type(keys) == "table" and tonumber(frame.count) or 0
    local layer = ui.handle or ui.canvas
    local level = (tonumber((layer:GetFrameLevel())) or 0) + 4
    local shown = 0
    for i = 1, count do
        local region = items[i]
        if not region then break end
        local hit = ui.host:Acquire("hit", i)
        if hit.region ~= region then
            hit.region = region
            hit:ClearAllPoints()
            hit:SetAllPoints(region)
        end
        if hit.level ~= level then
            hit.level = level
            hit:SetFrameLevel(level)
        end
        local key = keys[i]
        if key == nil then key = false end
        if hit.key ~= key and ui.drag.hit == hit then DragCancel(ui.drag) end
        hit.key, hit.liveTile = key, tiles and tiles[i] or nil
        local dim = type(dims) == "table" and dims[i] == true
        if hit.dimmed ~= dim then
            hit.dimmed = dim
            hit.dim:SetShown(dim)
        end
        shown = i
    end
    if ui.drag.hit and ui.drag.hit.index > shown then DragCancel(ui.drag) end
    for i = shown + 1, #ui.hits do
        local hit = ui.hits[i]
        hit.key, hit.liveTile, hit.guestTexture, hit.nextGuest = nil, nil, nil, nil
    end
    ui.host:ReleaseAll("hit", shown + 1)
    ui.hitCount, ui.kind = shown, frame and frame.kind or KIND.COOLDOWN
    ui.layoutView = frame and frame.layoutView
    local plus, show = ui.plus, editable and frame ~= nil
    if show then
        local size = SizePlus(ui, shown > 0 and items[1])
        local left = AddOnLeft(ui, anchor, size)
        if plus.frame ~= anchor or plus.left ~= left then
            plus.frame, plus.left = anchor, left
            plus:ClearAllPoints()
            plus:SetPoint(left and "RIGHT" or "LEFT", anchor, left and "LEFT" or "RIGHT", left and -PLUS_GAP or PLUS_GAP, 0)
        end
        if plus.level ~= level then
            plus.level = level
            plus:SetFrameLevel(level)
        end
    end
    if plus.pvShown ~= show then
        plus.pvShown = show
        plus:SetShown(show)
    end
    return PaintMarks(ui, spec, spells)
end
-- An open popover follows its entry to the icon that holds it now.
local function FollowPopover(ui)
    local pop = Page.popover
    local anchor = pop and pop:IsShown() and pop.anchor
    if not (anchor and anchor.ui == ui and anchor.lines) then return end
    for i = 1, ui.hitCount do
        local hit = ui.hits[i]
        if hit.key == pop.key then
            Page.MovePopover(hit)
            local tile = hit.liveTile
            if tile and (pop.hasAura ~= tile.aura or pop.unit ~= tile.unit or pop.auraHelpful ~= tile.auraHelpful) then
                pop.auraHelpful = tile.auraHelpful
                pop.hasAura, pop.unit = tile.aura, tile.unit
                Page.PaintPopover()
            end
            return
        end
    end
    -- A sample that hides this spell's icon keeps its options open.
    local frame = ui.readyHolder
    if frame and frame.compacted then
        for i = 1, frame.count do if frame.keys[i] == pop.key then return end end
    end
    pop:Hide()
end

-- Icon buttons are pooled per drawn item; the + tile and the drag driver
-- (its OnUpdate runs only during a drag) are made once per layout.
local function BuildDrag(ui)
    local canvas = ui.canvas
    ui.hits, ui.hitCount = ui.host:List("hit"), 0
    ui.plus = NewPlus(ui)
    local drag = {}
    drag.host = CreateFrame("Frame", nil, canvas)
    drag.host:SetSize(1, 1)
    drag.host:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, 0)
    drag.host:SetFrameLevel((tonumber((canvas:GetFrameLevel())) or 0) + 40)
    drag.host.drag = drag
    drag.host:SetScript("OnHide", function() DragCancel(drag) end)
    drag.marker = drag.host:CreateTexture(nil, "OVERLAY")
    drag.marker:SetColorTexture(Page.Accent())
    drag.marker:Hide()
    ui.drag = drag
end


-- Exports for the preview (CooldownManagerPreview.lua).
Page.NewPreviewHit = NewHit
Page.BuildPreviewIcons = BuildDrag
Page.PaintPreviewIcons = PaintHits
Page.PaintPreviewMarks = PaintMarks
Page.FollowPreviewPopover = FollowPopover
Page.CancelPreviewDrag = DragCancel
