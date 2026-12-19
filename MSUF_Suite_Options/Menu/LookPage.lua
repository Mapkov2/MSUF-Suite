local _, P = ...
-- The look page of a Suite module (the first tab of a page in the approved pattern, LOOKS-SEAM.md): the
-- column "Pick a look for ..." with its look cards (Current look first, the others from the page), rows of
-- picture tiles and of on/off chips below them (or row.make's or item.make's own, marked by row.mark), an
-- optional wide "For all ..." button, and the place of the page's own live preview beside it. A look writes the
-- same keys for every card (spec.keys) in one undo step;
-- "Current look" brings back what those keys held before the first pick of the session. Marks follow the
-- saved values: a card or tile is marked while every value it writes is the saved one.
-- Cold path only: built on first show, pictures repaint after a write while the page shows.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Page = {}
P.LookPage = Page
Page.CURRENT = "current"
local CURRENT, PICK = Page.CURRENT, {}
local PAD, GAP, NAME_ROW, MIN_CARD, MIN_TILE, CHIP_H, WIDE_H = 16, 10, 34, 200, 110, 30, 58
local TITLE_ROOM, ROW_TITLE, WHEEL = 64, 30, 40

------------------------------------------------------------------ memory and values
-- One memory per module for the session: what the look keys held when the look page first showed (values), the
-- card picked last (picked), and the active profile they belong to (a profile switch starts over; Undo and Redo
-- replace the module tables but keep the profile).
local memories = {}
local function Memory(id)
    local profile = P.Suite.Database.GetActiveProfileName()
    local memory = memories[id]
    if not memory or memory.profile ~= profile then
        memory = { profile = profile }
        memories[id] = memory
    end
    return memory
end
-- A page whose keys changed (Data Bars: a bar added or removed) needs nothing: the snapshot follows them itself (kept
-- keys keep their first value, new ones are taken when first seen). Only the picked card goes, its values changed.
function Page.Forget(id)
    local memory = memories[id]
    if memory then memory.picked = nil end
end

-- A page whose keys are not rules of one catalog module (Tooltips: card fields of several modules) reads and writes
-- them itself: spec.get(key) and spec.write(label, values, cardKey) -> true (cardKey nil for a tile).
local custom = {}
local function Value(id, key)
    local spec = custom[id]
    if spec then return spec.get(key) end
    return P.Get(id, key)
end

local function Matches(id, values, extra)
    if not values then return false end
    for key, value in pairs(values) do
        if key ~= extra and Value(id, key) ~= value then return false end
    end
    return true
end
Page.Matches = Matches

-- Only the settings of spec.keys(): Current look brings back exactly those, so a card never writes others.
local function Within(spec, values)
    local allowed, kept = {}, {}
    for _, key in ipairs(spec.keys()) do allowed[key] = true end
    for key, value in pairs(values) do
        if allowed[key] then kept[key] = value end
    end
    return kept
end

-- The values a card writes (cached for the session; a look's values do not change while the menu runs).
local function CardValues(page, key)
    local memory = Memory(page.spec.id)
    if key == CURRENT then return memory.values end
    local cache = page.values
    if cache[key] == nil then
        local values = page.spec.values(key)
        cache[key] = values and Within(page.spec, values) or false
    end
    return cache[key] or nil
end
Page.CardValues = CardValues

-- An explicit pick wins ties after a change. On open and after Undo a named
-- look takes priority over the snapshot, which also matches every setting on first show.
function Page.Selected(page)
    local id, memory = page.spec.id, Memory(page.spec.id)
    -- An extra may have a preset starting value without deciding which card is marked.
    local picked, extra = memory.picked, page.spec.extraKey
    if picked and Matches(id, CardValues(page, picked), extra) then return picked end
    for _, card in ipairs(page.spec.looks or {}) do
        if card.key ~= picked and Matches(id, CardValues(page, card.key), extra) then return card.key end
    end
    local inherited = page.spec.inheritedLook and page.spec.inheritedLook()
    if inherited then return inherited end
    if not memory.values or Matches(id, memory.values, extra) then return CURRENT end
end

-- Current look: what the look keys held when the look page first showed for the profile (kept across tab changes,
-- Undo and Redo; a profile switch takes it again). Keys added later (a new bar) are taken when first seen, so the
-- others keep their first value; keys gone drop.
local function Snapshot(page)
    local spec = page.spec
    local memory = spec.keys and Memory(spec.id)
    if not memory then return end
    local keys = spec.keys()
    if memory.values and memory.shape == keys then return end
    local values, taken, wanted = memory.values or {}, memory.taken or {}, {}
    for _, key in ipairs(keys) do
        wanted[key] = true
        if not taken[key] then taken[key], values[key] = true, Value(spec.id, key) end
    end
    for key in pairs(taken) do
        if not wanted[key] then taken[key], values[key] = nil, nil end
    end
    memory.values, memory.taken, memory.shape = values, taken, keys
end

-- Writes values as one undo step named label; nothing (and no step) when they are all saved already. The whole
-- set goes out, so a look setting that already holds its choice still keeps its visual settings from Custom.
local function Write(id, label, values, cardKey)
    if Matches(id, values) then return true end
    if custom[id] then return custom[id].write(label, values, cardKey) == true end
    return P.SetMany(id, values, label) == true
end

-- Applies a look card: one undo step "<scope>, Look: <card>".
function Page.Apply(page, key)
    if P.Combat() then return false end
    local spec = page.spec
    local memory = Memory(spec.id)
    local values = CardValues(page, key)
    if not values then return false end
    Snapshot(page)
    if key == CURRENT and spec.keepMatchingLook and Matches(spec.id, values) then return true end
    local before = memory.values
    local card = page.byKey[key]
    local label = Tr("%s, Look: %s"):format(Tr(spec.scope), Tr(card and card.name or key))
    local ok = Write(spec.id, P.TranslatedStepLabel(label), values, key)
    if not ok then return false end
    memory.values, memory.picked = before, key
    page:Refresh(PICK)
    return true
end

-- Applies a tile of a tiles row: one undo step "<row title>: <tile>". A tile with click() runs it instead (never
-- marked: it writes nothing here).
function Page.ApplyTile(page, row, item)
    if P.Combat() then return false end
    if item.click then
        item.click()
        page:Refresh()
        return true
    end
    local ok = Write(page.spec.id, Tr("%s: %s"):format(Tr(row.title or page.spec.scope), Tr(item.name)), item.values)
    if ok then page:Refresh(true) end
    return ok
end

------------------------------------------------------------------ widgets
local function Paint(frame, selected, hover)
    local colors, mark = T.colors, (selected or frame.mixed) and (frame.markColor or T.colors.accent) or nil
    -- frame.mixed: the outline without the selected fill; frame.markColor replaces the accent. A choice (frame.choice:
    -- tiles, the Shape row) draws outline and tint itself, as the menu skin drops the backdrop's border color.
    if frame.choice then P.PreviewInteraction.ChoiceMark(frame, mark) selected, mark = false, nil end
    T.ApplyBackdrop(frame, selected and colors.header or colors.panel, mark or hover and colors.border or colors.borderSoft)
end

local function Surface(parent)
    local frame = PixelLayoutRegion(CreateFrame("Button", nil, parent, "BackdropTemplate"))
    frame:RegisterForClicks("LeftButtonUp")
    HM.SkipHistoryCheckpoint(frame)
    frame:SetScript("OnEnter", function(self) self.hover = true Paint(self, self.selected, true) end)
    frame:SetScript("OnLeave", function(self) self.hover = nil Paint(self, self.selected, false) end)
    Paint(frame, false, false)
    return frame
end

local function SetSelected(frame, selected)
    frame.selected = selected == true
    Paint(frame, frame.selected, frame.hover)
end
Page.Surface, Page.SetSelected = Surface, SetSelected

local function Label(parent, template, color)
    -- Keep the explanation lighter than the title beside it.
    local role = template == "GameFontHighlightSmall" and "caption" or nil
    local text = T.Font(parent, template, "", color, role)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

function Page.Stone(frame)
    local stone = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    stone:SetAllPoints(frame)
    stone:SetTexture("Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\PreviewBackgrounds\\dark_stone.blp")
    stone:SetVertexColor(.65, .65, .65)
end

-- A card: its picture (painted by the page), the name and the grey note or "Selected".
local function Card(page, parent, card)
    local frame = Surface(parent)
    frame.card = card
    frame.picture = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
    frame.picture:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    frame.picture:SetClipsChildren(true)
    if page.spec.stone then Page.Stone(frame.picture) end
    frame.name = Label(frame, "GameFontNormalLarge", T.colors.title)
    if page.spec.boldCards then frame.name:SetFontObject("GameFontNormalLarge") end
    frame.name:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 11)
    frame.note = Label(frame, "GameFontHighlightSmall", T.colors.muted)
    frame.note:SetJustifyH("RIGHT")
    frame.note:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 11)
    frame.note:SetPoint("LEFT", frame.name, "RIGHT", 6, 0)
    P.SetTranslatedText(frame.name, Tr(card.name))
    frame:SetScript("OnClick", function() Page.Apply(page, card.key) end)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(frame, P.Meta(page.spec.page, page.spec.id, "look." .. card.key, "action"), card.name, "button")
    end
    return frame
end

local function Tile(page, parent, row, item)
    local frame = Surface(parent)
    frame.item, frame.choice = item, true
    frame.picture = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
    frame.picture:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    frame.picture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 26)
    frame.picture:SetClipsChildren(true)
    if item.texture then
        local icon = frame.picture:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(item.texture)
        icon:SetSize(item.textureWidth or 48, item.textureHeight or 32)
        icon:SetPoint("CENTER")
    end
    frame.name = T.Font(frame, "GameFontHighlight", "", T.colors.text)
    frame.name:SetPoint("BOTTOM", frame, "BOTTOM", 0, 9)
    P.SetTranslatedText(frame.name, Tr(item.name))
    frame:SetScript("OnClick", function() Page.ApplyTile(page, row, item) end)
    return frame
end

-- An on/off chip: a box with a tick and the label; it writes its one setting through the page's normal path.
local function ChipValue(item, on)
    local value
    if on then value = item.on else value = item.off end
    if value == nil then value = on end
    return value
end

-- true, false, or "mixed" (item.get only: e.g. on for some bars, off for others).
local function ChipOn(page, item)
    if item.get then
        local state = item.get()
        if state == "mixed" then return state end
        return state == true
    end
    return Value(page.spec.id, item.key) == ChipValue(item, true)
end

-- The host checkbox artwork also serves tiles whose whole surface is clickable.
-- Keep it passive so the existing button owns focus, tooltips and history.
local CHECK_PATH = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\msuf_"
function T.MenuCheck(parent)
    local media = T.media or {}
    local function Layer(texture, size, index, anchor)
        local art = PixelLayoutRegion(parent:CreateTexture(nil, "ARTWORK", nil, index))
        art:SetTexture(texture)
        art:SetSize(size, size)
        if anchor then art:SetPoint("CENTER", anchor, "CENTER") end
        return art
    end
    local box = Layer(media.checkBoxEdge or CHECK_PATH .. "checkbox_edge.tga", 23, 0)
    local fill = Layer(media.checkBoxFill or CHECK_PATH .. "checkbox_fill.tga", 21, 1, box)
    return box, fill, Layer(media.checkTickMedium or media.checkTick or CHECK_PATH .. "check_tick_medium.tga", 15, 2, box)
end

function T.PaintMenuCheck(box, fill, tick, on, mixed, enabled)
    local colors, active = T.colors, on or mixed
    local bg = active and colors.checkActive or colors.checkInactive
    local edge = active and colors.checkActiveEdge or colors.checkInactiveEdge
    if enabled == false then bg, edge = colors.disabledSurface, colors.disabledEdge end
    bg, edge = bg or colors.panel, edge or colors.border
    fill:SetVertexColor(bg[1], bg[2], bg[3], active and 0.98 or 0.8)
    box:SetVertexColor(edge[1], edge[2], edge[3], active and 0.88 or 1)
    tick:SetAlpha(enabled == false and 0.58 or 1)
    tick:SetShown(on == true)
end

-- A mixed chip turns on.
local function Toggle(page, item)
    if P.Combat() or item.blocked and item.blocked() then return end
    local on = ChipOn(page, item) ~= true
    local id = page.spec.id
    if item.set then item.set(on)
    elseif custom[id] then custom[id].write(Tr(item.name), { [item.key] = ChipValue(item, on) })
    else P.Set(id, item.key, ChipValue(item, on)) end
    page:Refresh(true)
end

local function Chip(page, parent, item)
    local frame = Surface(parent)
    frame.item = item
    frame.box, frame.checkFill, frame.tick = T.MenuCheck(frame)
    frame.box:SetPoint("LEFT", frame, "LEFT", 7, 0)
    frame.dash = frame:CreateTexture(nil, "OVERLAY")
    frame.dash:SetSize(11, 3)
    frame.dash:SetPoint("CENTER", frame.box, "CENTER")
    frame.text = T.Font(frame, "GameFontHighlight", "", T.colors.text)
    frame.text:SetPoint("LEFT", frame.box, "RIGHT", 6, 0)
    P.SetTranslatedText(frame.text, Tr(item.name))
    frame:SetScript("OnClick", function() Toggle(page, item) end)
    -- A chip that cannot be used now (item.blocked returns the reason) tells why.
    frame:HookScript("OnEnter", function(self)
        local tip = GameTooltip
        if not (self.reason and tip) then return end
        tip:SetOwner(self, "ANCHOR_RIGHT")
        tip:SetText(Tr(item.name), 1, 1, 1, 1, true)
        tip:AddLine(Tr(self.reason), 1, 0.82, 0, true)
        tip:Show()
    end)
    frame:HookScript("OnLeave", function(self)
        local tip = GameTooltip
        if tip and tip:IsOwned(self) then tip:Hide() end
    end)
    return frame
end

-- A switch card (the HUD overview): a small picture and the name; the switch turns the thing on or off, a click
-- elsewhere on the card opens it (item.open), or switches it when there is nothing to open.
local function SwitchCard(page, parent, item)
    local frame = Surface(parent)
    frame.item = item
    frame.picture = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
    frame.picture:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    frame.picture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, NAME_ROW)
    frame.picture:SetClipsChildren(true)
    frame.name = Label(frame, "GameFontNormal", T.colors.title)
    frame.name:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 11)
    P.SetTranslatedText(frame.name, Tr(item.name))
    local switch = CreateFrame("Button", nil, frame)
    switch:SetSize(34, 18)
    switch:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 8)
    switch.track = switch:CreateTexture(nil, "ARTWORK")
    switch.track:SetAllPoints()
    switch.knob = switch:CreateTexture(nil, "OVERLAY")
    switch.knob:SetSize(12, 12)
    switch:SetScript("OnClick", function() Toggle(page, item) end)
    frame.switch = switch
    frame:SetScript("OnClick", function()
        if not item.open then return Toggle(page, item) end
        if not P.Combat() then HM.Navigate(item.open) end
    end)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(switch, P.Meta(page.spec.page, page.spec.id, item.key or item.name, "toggle"), item.name, "toggle")
    end
    return frame
end

local function PaintSwitch(frame, on)
    local colors, switch = T.colors, frame.switch
    local track = on and colors.accent or colors.borderSoft
    switch.track:SetColorTexture(track[1], track[2], track[3], 1)
    switch.knob:SetColorTexture(1, 1, 1, on and 1 or 0.6)
    switch.knob:ClearAllPoints()
    switch.knob:SetPoint(on and "RIGHT" or "LEFT", switch, on and "RIGHT" or "LEFT", on and -3 or 3, 0)
    local name = on and colors.title or colors.muted
    frame.name:SetTextColor(name[1], name[2], name[3], 1)
end

local function WideButton(page, parent, wide)
    local frame = Surface(parent)
    frame.title = Label(frame, "GameFontNormalLarge", T.colors.title)
    frame.title:SetPoint("LEFT", frame, "LEFT", 20, 0)
    P.SetTranslatedText(frame.title, Tr(wide.title))
    frame.caption = Label(frame, "GameFontHighlightSmall", T.colors.muted)
    frame.caption:SetPoint("LEFT", frame.title, "RIGHT", 12, -1)
    frame.caption:SetPoint("RIGHT", frame, "RIGHT", -36, 0)
    P.SetTranslatedText(frame.caption, Tr(wide.caption or ""))
    frame.arrow = T.Font(frame, "GameFontNormalLarge", "›", T.colors.text)
    frame.arrow:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    frame:SetScript("OnClick", function() if not P.Combat() then HM.Navigate(wide.click) end end)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(frame, P.Meta(page.spec.page, page.spec.id, "look.wide", "action"), wide.title, "button")
    end
    SetSelected(frame, true)
    return frame
end

------------------------------------------------------------------ building
local function Heading(parent, title, caption)
    local head = { title = Label(parent, "GameFontNormal", T.colors.title) }
    P.SetTranslatedText(head.title, Tr(title or ""))
    if caption then
        head.caption = Label(parent, "GameFontHighlightSmall", T.colors.muted)
        head.caption:SetPoint("LEFT", head.title, "RIGHT", 8, 0)
        P.SetTranslatedText(head.caption, Tr(caption))
    end
    return head
end

-- The cards a client has: Current look, then the page's looks whose values exist (none on a page without looks).
local function Cards(page)
    if not page.spec.looks then return {} end
    local list = { { key = CURRENT, name = "Current look" } }
    for _, card in ipairs(page.spec.looks) do
        if CardValues(page, card.key) then list[#list + 1] = card end
    end
    return list
end

local function BuildHeading(page)
    local content, spec = page.holder.content, page.spec
    page.title = T.Font(content, "GameFontNormalHuge", "", T.colors.title, T.EditorRole("editorTitle"))
    page.title:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -14)
    P.SetTranslatedText(page.title, Tr(spec.title))
    page.caption = Label(content, "GameFontHighlight", T.colors.muted)
    page.caption:SetPoint("TOPLEFT", page.title, "BOTTOMLEFT", 0, -6)
    P.SetTranslatedText(page.caption, Tr(spec.caption or ""))
end

local function Build(page)
    local content, spec = page.holder.content, page.spec
    if spec.controls then page.controls = spec.controls(content) end
    page.cards = {}
    for _, card in ipairs(Cards(page)) do
        page.byKey[card.key] = card
        page.cards[#page.cards + 1] = Card(page, content, card)
    end
    page.rows = {}
    for _, row in ipairs(spec.rows or {}) do
        local built = { row = row, head = Heading(content, row.title, row.caption), items = {} }
        for _, item in ipairs(row.items) do
            local available = not item.available or item.available()
            if available then
                local make = item.make or row.make or row.kind == "chips" and Chip or row.kind == "switches" and SwitchCard
                built.items[#built.items + 1] = make and make(page, content, item) or Tile(page, content, row, item)
            end
        end
        page.rows[#page.rows + 1] = built
    end
    if spec.wide then page.wide = WideButton(page, spec.wide.fixed and page.frame or content, spec.wide) end
    page.built = true
end

------------------------------------------------------------------ layout
local function Grid(frames, content, top, width, columns, height, first, last)
    local cellWidth = math.floor((width - (columns - 1) * GAP) / columns)
    first, last = first or 1, last or #frames
    for index = first, last do
        local frame = frames[index]
        local column, line = (index - first) % columns, math.floor((index - first) / columns)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", content, "TOPLEFT", PAD + column * (cellWidth + GAP), -(top + line * (height + GAP)))
        frame:SetSize(cellWidth, height)
        -- Card painters read these bounds immediately, before opposite anchors necessarily settle.
        if frame.card then frame.picture:SetSize(math.max(1, cellWidth - 12), height - NAME_ROW - 6) end
    end
    local lines = math.ceil((last - first + 1) / columns)
    return top + lines * height + math.max(0, lines - 1) * GAP, cellWidth
end

local function Fit(width, minimum, most)
    return math.max(1, math.min(most, math.floor((width + GAP) / (minimum + GAP))))
end

local function FlowChips(frames, content, top, width, compact, height)
    height = height or CHIP_H
    local x, y = 0, top
    for _, frame in ipairs(frames) do
        local w = math.ceil((frame.text.GetUnboundedStringWidth or frame.text.GetStringWidth)(frame.text) or 0) + (compact and 42 or 46)
        w = math.min(width, w)
        if x > 0 and x + w > width then x, y = 0, y + height + 8 end
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", content, "TOPLEFT", PAD + x, -y)
        frame:SetSize(w, height)
        x = x + w + (compact and 4 or 8)
    end
    return #frames > 0 and y + height or top
end

local function LayoutRows(page, top, width)
    local spec = page.spec
    for _, built in ipairs(page.rows) do
        if #built.items > 0 then
            local row = built.row
            if row.title then
                built.head.title:ClearAllPoints()
                built.head.title:SetPoint("TOPLEFT", page.holder.content, "TOPLEFT", PAD, -(top + 14))
                top = top + 14 + ROW_TITLE
            end
            if row.kind == "chips" then
                top = FlowChips(built.items, page.holder.content, top, width, row.compact, spec.boldCards and 34 or CHIP_H)
            elseif row.kind == "switches" then
                top = Grid(built.items, page.holder.content, top, width, Fit(width, row.minWidth or MIN_CARD, row.columns or 3),
                    row.height or (spec.pictureHeight or 118) + NAME_ROW + 6)
            else
                top = Grid(built.items, page.holder.content, top, width, Fit(width, row.minWidth or MIN_TILE, row.columns or 4),
                    row.height or 84)
            end
        end
    end
    return top
end

function Page.Layout(page)
    if not page.built then return end
    local clipW = page.holder.clip:GetWidth() or 0
    local width = math.floor((clipW > 0 and clipW or math.max(0, (page.frame:GetWidth() or 0) - 2)) - 2 * PAD)
    if width < 40 then return end
    local spec = page.spec
    local columns = Fit(width, spec.minCardWidth or MIN_CARD, spec.columns or 2)
    local cardHeight = spec.cardHeight or (spec.pictureHeight or 118) + NAME_ROW + 6
    local count = math.min(spec.primaryCards or #page.cards, #page.cards)
    local top = TITLE_ROOM
    if page.controls then
        top = Grid(page.controls, page.holder.content, top, width, columns, 50) + GAP
    end
    local cellWidth
    top, cellWidth = Grid(page.cards, page.holder.content, top, width, columns, cardHeight, 1, count)
    -- Cards and tiles change size with the width: their pictures repaint once for the new size.
    local resized = page.laidWidth ~= nil and page.laidWidth ~= width
    page.cardWidth, page.cardHeight, page.laidWidth = cellWidth, cardHeight, width
    top = LayoutRows(page, top, width)
    if page.wide then
        page.wide:ClearAllPoints()
        page.wide:SetSize(width, WIDE_H)
        if spec.wide.fixed then
            page.wide:SetPoint("BOTTOMLEFT", page.frame, "BOTTOMLEFT", PAD, PAD)
        else
            page.wide:SetPoint("TOPLEFT", page.holder.content, "TOPLEFT", PAD, -(top + 24))
            top = top + 24 + WIDE_H
        end
    end
    if count < #page.cards then
        local extra = Grid(page.cards, page.holder.content, top + GAP, width, columns, cardHeight, count + 1)
        if spec.moreCards then
            for i = count + 1, #page.cards do page.cards[i]:Hide() end
        else top = extra end
    end
    page.holder.contentHeight = top + PAD
    P.BasicsPanel.Scroll(page.holder, page.holder.offset or 0)
    P.BasicsPanel.Thumb(page.holder, page.holder.clip, page.holder.contentHeight, page.holder.offset or 0)
    if page.paintPending or resized then page:Refresh(true) end
end

-- Places the look column across the list and inspector slots; returns looksX, looksWidth, previewX.
function Page.Place(page, columns, top, bottom)
    -- The Suite's fallback columns (older hosts) carry no gap or listX: parts list first, then the preview.
    local gap = columns.gap or (columns.previewX - columns.list)
    local looksWidth = columns.list + gap + columns.inspector
    local previewFirst = (columns.preview or 0) > 0 and not columns.stacked
        and columns.previewX < math.min(columns.listX or 0, columns.inspectorX)
    local looksX = previewFirst and columns.preview + gap or 0
    local previewX = previewFirst and 0 or (columns.stacked and columns.previewX or looksWidth + gap)
    local frame, parent = page.frame, page.frame:GetParent()
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", looksX, -(top or 0))
    frame:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", looksX, bottom or 0)
    frame:SetWidth(looksWidth)
    if page.built and frame:IsVisible() and (not page.cardWidth or page.paintPending
        or (page.holder.clip:GetWidth() or 0) < 1 and page.laidWidth ~= math.floor(looksWidth - 2 - 2 * PAD)) then page:Layout() end
    return looksX, looksWidth, previewX
end

------------------------------------------------------------------ marks and pictures
-- Every picture of the page in paint order (cards, then tiles and switch cards): { frame, row paint or nil }.
local function Pictures(page)
    local list = page.pictures
    if list then return list end
    list = {}
    if page.spec.paint then
        for _, frame in ipairs(page.cards) do list[#list + 1] = { frame } end
    end
    for _, built in ipairs(page.rows) do
        local rowPaint = built.row.paint
        if rowPaint and built.row.kind ~= "chips" then
            for _, frame in ipairs(built.items) do list[#list + 1] = { frame, rowPaint } end
        end
    end
    page.pictures = list
    return list
end

local function PaintPicture(page, frame, rowPaint)
    -- Tiles draw what they would write; switch cards draw their thing as it is.
    if rowPaint then return rowPaint(frame.item, frame.picture, frame.item.values) end
    local key, memory = frame.card.key, Memory(page.spec.id)
    -- Current look draws the saved settings before a pick, afterwards what they were.
    local values = key == CURRENT and memory.values or key ~= CURRENT and CardValues(page, key) or nil
    page.spec.paint(frame.card, frame.picture, values)
end

-- BATCH pictures now, the rest one batch per frame; a newer paint drops the older chain, a hidden page stops and
-- paints when it shows again (nothing runs while the menu is closed).
local BATCH = 6
local function PaintFrom(page, first, token)
    if page.paintToken ~= token then return end
    if P.Combat() or not page.frame:IsVisible() then
        page.paintPending = true
        return
    end
    local list = Pictures(page)
    -- Keep Current look immediate. Spread sibling repaints across frames even after initial construction.
    local limit = not page.picturesBuilt and page.spec.firstPaintBatch or BATCH
    if page.picking then limit = first == 1 and 1 or page.spec.firstPaintBatch or 2 end
    local last = math.min(#list, first + limit - 1)
    for index = first, last do PaintPicture(page, list[index][1], list[index][2]) end
    if page.paintToken ~= token then return end
    if last < #list then
        if not page.picking then
            C_Timer.After(0, function() PaintFrom(page, last + 1, token) end)
            return
        end
        page.nextPicture = last + 1
        if not page.paintQueued then
            page.paintQueued = true
            C_Timer.After(0, page.continuePaint)
        end
    else
        page.picturesBuilt = true
    end
end

local function PaintPictures(page)
    page.nextPicture = nil
    page.paintToken = (page.paintToken or 0) + 1
    PaintFrom(page, 1, page.paintToken)
end

local function PaintMarks(page)
    local id, selected = page.spec.id, Page.Selected(page)
    if page.controls then
        for _, control in ipairs(page.controls) do control:Refresh() end
    end
    for _, frame in ipairs(page.cards) do
        local card = frame.card
        local mine = card.key == selected
        SetSelected(frame, mine)
        local note = mine and "Selected" or card.key == CURRENT and (page.spec.before or "As it was before") or card.note or ""
        P.SetTranslatedText(frame.note, Tr(note))
        local color = mine and T.colors.accent or T.colors.muted
        frame.note:SetTextColor(color[1], color[2], color[3], 1)
    end
    for _, built in ipairs(page.rows) do
        local kind, mark = built.row.kind, built.row.mark
        for _, frame in ipairs(built.items) do
            local switched = kind == "chips" or kind == "switches"
            local state = switched and ChipOn(page, frame.item) or not switched and Matches(id, frame.item.values)
            local on, mixed = state == true, state == "mixed"
            frame.mixed = mixed or nil
            if mark then mark(frame, on) elseif frame.switch then PaintSwitch(frame, on) else SetSelected(frame, on) end
            if frame.box then
                -- Muted while it cannot be used (item.blocked: the reason, shown as its tooltip).
                if page.spec.boldCards then
                    local ink = on and T.colors.text or T.colors.muted
                    frame.text:SetTextColor(ink[1], ink[2], ink[3], 1)
                end
                frame.reason = frame.item.blocked and frame.item.blocked() or nil
                frame:SetAlpha(frame.reason and 0.45 or 1)
                T.PaintMenuCheck(frame.box, frame.checkFill, frame.tick, on, mixed, not frame.reason)
                frame.dash:SetShown(mixed)
                local accent = T.colors.title or T.colors.text
                frame.dash:SetColorTexture(accent[1], accent[2], accent[3], 1)
            end
        end
    end
end

-- Marks always; the pictures when the saved settings changed since they were painted (or force). A hidden or
-- not yet laid out page paints when it shows.
-- Keep preset decoding out of the click handler. A hidden page resumes on its next visible refresh.
local function Prepare(page)
    if page.preparing or not page.frame:IsVisible() or P.Combat() then return end
    page.preparing = true
    C_Timer.After(0, function()
        if not page.frame:IsVisible() or P.Combat() then
            page.preparing = nil
            return
        end
        local ready = page.spec.prepare()
        page.preparing = nil
        if not ready then return Prepare(page) end
        Build(page)
        page:Layout()
        page:Refresh()
    end)
end

function Page.Refresh(page, force)
    if not page.built and page.title and page.spec.prepare then return Prepare(page) end
    if not page.built or not page.frame:IsVisible() or not page.cardWidth or P.Combat() then
        page.paintPending = true
        return
    end
    Snapshot(page)
    PaintMarks(page)
    if force or page.paintPending or page.revision ~= P.dataRevision then
        page.paintPending, page.revision = nil, P.dataRevision
        page.picking = force == PICK
        PaintPictures(page)
    end
end

------------------------------------------------------------------ creation
-- spec: LOOKS-SEAM.md. parent: the editor's body (the look column is placed in it by Page.Place).
function Page.New(parent, spec)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    P.BasicsPanel.Surface(frame)
    if spec.get and spec.write then custom[spec.id] = spec end
    local page = setmetatable({ frame = frame, spec = spec, byKey = {}, values = {} }, { __index = Page })
    -- A newer refresh replaces the resume position of the one outstanding timer.
    function page.continuePaint()
        page.paintQueued = nil
        local first = page.nextPicture
        if first then PaintFrom(page, first, page.paintToken) end
    end
    page.holder = frame
    P.BasicsPanel.AttachScroll(frame)
    frame.clip:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -2)
    frame.clip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, spec.wide and spec.wide.fixed and WIDE_H + PAD or 2)
    frame.clip:SetScript("OnMouseWheel", function(_, delta)
        P.BasicsPanel.Scroll(frame, (frame.offset or 0) - delta * WHEEL)
        P.BasicsPanel.Thumb(frame, frame.clip, frame.contentHeight or 0, frame.offset or 0)
    end)
    frame.clip:HookScript("OnSizeChanged", function() page:Layout() end)
    frame:SetScript("OnShow", function()
        if not page.title then BuildHeading(page) end
        if not page.built then
            if page.spec.prepare then return Prepare(page) end
            Build(page)
        end
        page:Layout()
        page:Refresh()
    end)
    frame:Hide()
    return page
end

------------------------------------------------------------------ editor shell pages
-- Look column for shared editor shell pages: replaces the parts list and settings while active.
-- The columns a Layout order change is heading to (8.0 host: ui.orderMotion slides the columns without a layout;
-- its channels' targets are the parts list, settings and preview left edges), else the laid out ones.
function Page.OrderTarget(ui)
    local columns, driver = ui.columns, ui.orderMotion
    if not (columns and driver and driver.order) then return columns end
    local channels, target = driver.channels, ui.looksTarget or {}
    ui.looksTarget = target
    for key, value in pairs(columns) do target[key] = value end
    target.listX, target.inspectorX, target.previewX = channels[1].target, channels[2].target, channels[3].target
    return target
end

local function FollowShell(page, columns)
    local ui = page.shell
    columns = columns or ui.columns
    if not page.active or not columns then return end
    ui.elementPanel:Hide()
    ui.inspector:Hide()
    local _, _, previewX = page:Place(columns, 0, columns.stacked and columns.visible + columns.gap or 0)
    local column = ui.previewColumn
    if column and not columns.stacked then
        column:ClearAllPoints()
        column:SetPoint("TOPLEFT", ui.body, "TOPLEFT", previewX, 0)
        column:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", previewX, 0)
        column:SetWidth(columns.preview)
    end
end

function Page.AttachShell(ui, spec)
    local page = Page.New(ui.body, spec)
    page.shell, ui.lookPage = ui, page
    -- Every shell layout (size, Layout button order, host or fallback) ends in ui:Paint().
    local paint = ui.Paint
    function ui:Paint(...)
        -- The parts list and the settings are hidden under the looks: they paint when they come back.
        if not page.active and not page.quiet then paint(self, ...) end
        FollowShell(page)
    end
    -- A Layout order change slides the preview column without a layout (8.0 host): the looks go to the order's
    -- places at once; otherwise the preview column slides as the host does it.
    local shift = ui.shiftPreview
    ui.shiftPreview = function(self, x)
        if page.active then return FollowShell(page, Page.OrderTarget(self)) end
        if shift then return shift(self, x) end
        local column = self.previewColumn
        if not column then return end
        column:ClearAllPoints()
        column:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, 0)
        column:SetPoint("BOTTOMLEFT", self.body, "BOTTOMLEFT", x, 0)
    end
    return page
end

-- paintFollows: the caller paints the shell right after (a scope change: EditorShell SetScope ends in ui:Paint), so
-- the list and the settings coming back are laid out here and painted once, there.
function Page.SetActive(page, active, paintFollows)
    active = active == true
    if page.active == active then return end
    page.active = active
    page.frame:SetShown(active)
    local ui = page.shell
    if ui then
        -- Hidden at once (also before the shell has a size): a hidden list is not laid out by the page's refresh.
        ui.elementPanel:SetShown(not active)
        ui.inspector:SetShown(not active)
        page.quiet = not active and paintFollows == true or nil
        ui:Layout()
        page.quiet = nil
    end
end
