local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
-- Cooldown manager page, pooled editors: popups (they close with the menu, on
-- combat and on a click elsewhere) and the spell tiles. The spell picker is
-- in CooldownManagerPicker.lua.
local Page, HM = P.CDMPage, P.HM
local S, M, W, T, Tr = P.S, P.M, P.W, P.T, P.Tr
local CDM = P.Suite.CDM
local FAMILY, OVERFLOW_OFF = CDM.FAMILY, CDM.OVERFLOW.OFF
local ID = Page.ID
local SLOTS, KEYS = CDM.SLOTS, CDM.KEYS
local TILE, LIST_HEIGHT, GAP = 36, 42, 6
local floor, max, min, format = math.floor, math.max, math.min, string.format
local Public, Plain, EntryKey, SetIcon = Page.Public, Page.Plain, Page.EntryKey, Page.SetIcon
local Accent, SetRaw = Page.Accent, Page.SetRaw

------------------------------------------------------------------ popups
local function Button(parent, text, width, height, onClick)
    local button = T.Button(parent, text or "", width, height or 22, { noSearch = true })
    HM.SkipHistoryCheckpoint(button)
    if T.CenterButtonLabel then T.CenterButtonLabel(button) end
    if onClick then button:SetScript("OnClick", onClick) end
    return button
end
local function Label(parent, template, text, colorName)
    local label = T.Font(parent, template or "GameFontHighlightSmall", text or "", T.colors and T.colors[colorName or "text"])
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end
-- Captions built from data skip the locale lookup and the search index.
local ButtonText = P.SetButtonText
Page.Button, Page.Label, Page.ButtonText = Button, Label, ButtonText
-- X and Y of an element on the screen are set where it is moved (MSUF Edit Mode):
-- one muted line replaces their rows and each key's search hit lands on it.
-- spec = { text, page, id, section, keys }; Buff Reminders' Position uses it too.
function Page.PositionNote(body, y, width, spec)
    local note = P.Text(body, spec.text, 16, y - 6, width, T.colors.muted)
    for _, key in ipairs(spec.keys) do
        local hit = CreateFrame("Frame", nil, body)
        hit:SetAllPoints(note)
        if M.RegisterControlMetadata then
            M.RegisterControlMetadata(hit, P.Meta(spec.page, spec.id, key, "setting", spec.section),
                P.catalog[spec.id].rules[key].label)
        end
    end
    return y - 30
end
-- A button that opens a list carries Menu2's dropdown chevron; its caption
-- ends before the chevron.
local CHEVRON = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\msuf_dropdown_chevron_down.tga"
-- These compact list buttons sit in 20 px popover rows; a caption cut short
-- there shows in full on hover. Buttons with their own tooltip hook it later.
local function ChevronCaptionEnter(self)
    local label = HM.GetControlLabel(self)
    if not (label and label.IsTruncated and label:IsTruncated()) then return end
    Page.ShowTip(self, label:GetText())
end
local function ChevronCaptionLeave(self) Page.HideTip(self) end
function Page.Chevron(button)
    local chevron = button:CreateTexture(nil, "OVERLAY")
    chevron:SetTexture(CHEVRON)
    chevron:SetSize(10, 10)
    chevron:SetPoint("RIGHT", button, "RIGHT", -5, 0)
    local muted = T.colors and T.colors.muted
    if muted then chevron:SetVertexColor(muted[1], muted[2], muted[3], 0.95) end
    local label = HM.GetControlLabel(button)
    if label then
        label:ClearAllPoints()
        label:SetPoint("LEFT", button, "LEFT", 4, 0)
        label:SetPoint("RIGHT", chevron, "LEFT", -2, 0)
        if label.SetWordWrap then label:SetWordWrap(false) end
        button:HookScript("OnEnter", ChevronCaptionEnter)
        button:HookScript("OnLeave", ChevronCaptionLeave)
    end
    button.chevron = chevron
    return button
end

local function Cursor() return GetCursorPosition() end
local function Scale(frame)
    local scale = frame:GetEffectiveScale()
    return scale > 0 and scale or 1
end
Page.Cursor, Page.Scale = Cursor, Scale
local tipHideHooked = setmetatable({}, { __mode = "k" })
local HideTip = P.Suite.Safety.HideOwnedTooltip
local function ShowTip(owner, title, first, second, third)
    local tip = GameTooltip
    if P.Suite.Safety.IsForbidden(tip) then return end
    if owner and not tipHideHooked[owner] and owner.HookScript then
        tipHideHooked[owner] = true
        owner:HookScript("OnHide", HideTip)
    end
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    tip:SetText(title or "", 1, 1, 1)
    if first and first ~= "" then tip:AddLine(first, 0.82, 0.82, 0.82, true) end
    if second and second ~= "" then tip:AddLine(second, 0.82, 0.82, 0.82, true) end
    if third and third ~= "" then
        local r, g, b = Accent()
        tip:AddLine(third, r, g, b, true)
    end
    tip:Show()
end
Page.ShowTip, Page.HideTip = ShowTip, HideTip

-- Popups close with the menu, on combat and on clicks elsewhere while open.
local watch
local function AnyPopup()
    for i = 1, #Page.popups do if Page.popups[i]:IsShown() then return true end end
    return false
end
local function MouseOver(frame)
    return frame and frame.IsShown and frame:IsShown() and frame.IsMouseOver and frame:IsMouseOver() and true or false
end
local function OnWatchEvent(_, event)
    if event ~= "GLOBAL_MOUSE_DOWN" then
        Page.ClosePopups()
        return
    end
    if (W.IsColorContextPickerOpen and W.IsColorContextPickerOpen()) or MouseOver(_G.MSUF2NativeDropdownList) then return end
    for i = 1, #Page.popups do if MouseOver(Page.popups[i]) then return end end
    for i = 1, #Page.popups do
        local popup = Page.popups[i]
        if popup:IsShown() and not MouseOver(popup.anchor) then popup:Hide() end
    end
end
local function Watch()
    local open = AnyPopup()
    if open and not watch then
        watch = CreateFrame("Frame")
        watch:SetScript("OnEvent", OnWatchEvent)
    end
    if not watch then return end
    if open then
        watch:RegisterEvent("PLAYER_REGEN_DISABLED")
        watch:RegisterEvent("GLOBAL_MOUSE_DOWN")
    else
        watch:UnregisterAllEvents()
    end
end
local function PopupShown() Watch() end
local function PopupHidden(self)
    if self:IsShown() then self:Hide() end
    if self.OnClosed then self:OnClosed() end
    HideTip(self)
    Watch()
end
function Page.NewPopup(width, height, opts)
    local parent = M.frame or _G.UIParent
    local panel = M.CreateMenuPopupPanel and M.CreateMenuPopupPanel(parent, opts or {}) or nil
    if not panel then
        panel = CreateFrame("Frame", nil, parent)
        panel:SetFrameStrata("FULLSCREEN_DIALOG")
        local fill = panel:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints(panel)
        local r, g, b = Page.Color("glassPopup", 0.02, 0.03, 0.06)
        fill:SetColorTexture(r, g, b, opts and opts.solid and 1 or 0.97)
        panel:EnableMouse(true)
    end
    panel:SetSize(width, height)
    panel:SetClampedToScreen(true)
    panel:Hide()
    panel:HookScript("OnShow", PopupShown)
    panel:HookScript("OnHide", PopupHidden)
    Page.popups[#Page.popups + 1] = panel
    return panel
end
function Page.ClosePopups(keep)
    -- The shared copy dialog handles its own outside clicks and combat events.
    if Page.settingsCopy and Page.settingsCopy ~= keep then Page.settingsCopy:Hide() end
    for i = 1, #Page.popups do
        local popup = Page.popups[i]
        if popup ~= keep and popup:IsShown() then popup:Hide() end
    end
    if Page.dropdownOpen and W.CloseDropdown then W.CloseDropdown({ immediate = true }) end
    Page.dropdownOpen = nil
end
-- Closes the popups whose anchor went out of sight (a closed spell list),
-- then those anchored inside them; the preview keeps its own open.
function Page.CloseOrphans()
    for _ = 1, 2 do
        for i = 1, #Page.popups do
            local popup = Page.popups[i]
            local anchor = popup.anchor
            if popup:IsShown() and anchor and anchor.IsVisible and not anchor:IsVisible() then popup:Hide() end
        end
    end
end
-- Popups of the live bars open beside their bar (CooldownManagerScreen.lua).
function Page.PlacePopup(popup, anchor)
    popup.anchor = anchor
    if Page.PlaceLivePopup(popup, anchor) then return end
    popup.liveCanvas, popup.spellRoom = nil, nil
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
end

local function Wheel(self, delta)
    self:SetVerticalScroll(max(0, min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 48)))
end
-- Rows and controls cover a scroll viewport and would swallow the wheel:
-- they hand it to the scroll frame's current handler, so the host stays the
-- sole owner of scrolling and its easing.
local function ForwardWheel(self, delta)
    local scroll = self.wheelScroll
    local handler = scroll:GetScript("OnMouseWheel")
    if handler then handler(scroll, delta) end
end
function Page.ForwardWheel(frame, scroll)
    frame.wheelScroll = scroll
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", ForwardWheel)
end
function Page.ScrollArea(parent, width)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", Wheel)
    if T.StyleScrollFrame then T.StyleScrollFrame(scroll, parent) end
    return scroll, content
end
local function ClearFocus(self) self:ClearFocus() end
Page.ClearFocusScript = ClearFocus
function Page.SearchBox(parent, width, placeholder, onChange)
    local box = PixelLayoutRegion(CreateFrame("EditBox", nil, parent, "InputBoxTemplate"))
    box:SetSize(width, 22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(60)
    if T.SkinEditBox then T.SkinEditBox(box) end
    box.placeholder = Label(box, "GameFontDisableSmall", placeholder, "muted")
    box.placeholder:SetPoint("LEFT", box, "LEFT", 6, 0)
    box:SetScript("OnEscapePressed", ClearFocus)
    box:SetScript("OnEnterPressed", ClearFocus)
    box:SetScript("OnTextChanged", function(self, userInput)
        self.placeholder:SetShown((self:GetText() or "") == "")
        onChange(self, userInput)
    end)
    return box
end
-- Plain, lower-case search text; protected names never reach string functions.
-- Spell IDs (base, override and the tooltip's) make Blizzard entries
-- findable by the ID players know; rows without them are found by name and key.
local function SearchID(id)
    if Public(id) and type(id) == "number" and id > 0 then return " " .. format("%d", id) end
    return ""
end
function Page.SearchText(name, key, spell, override, tooltip)
    local text = Public(name) and P.Suite.InventoryRules.Fold(name) or ""
    if tooltip == spell or tooltip == override then tooltip = nil end
    return text .. " " .. (key or "") .. SearchID(spell) .. SearchID(override) .. SearchID(tooltip)
end
function Page.Query(box)
    local text = box:GetText() or ""
    return (P.Suite.InventoryRules.Fold(text):gsub("^%s+", ""):gsub("%s+$", ""))
end

------------------------------------------------------------------ spell tiles
local Grid = {}
Grid.__index = Grid

local function PaintEdge(tile, lit)
    -- List labels stay light. Use the hover surface behind them because
    -- pillActive may be nearly white and assumes a matching text change.
    if tile.stripe then
        local color = T.colors[lit and "pillHover" or "pillBase"] or T.colors.panel
        tile.edge:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
        if lit then tile.stripe:SetColorTexture(Accent()) end
        tile.stripe:SetShown(lit)
    elseif lit then
        local r, g, b = Accent()
        tile.edge:SetColorTexture(r, g, b, 1)
    else
        tile.edge:SetColorTexture(0.12, 0.15, 0.20, 1)
    end
end
-- Marks what the popover belongs to: a spell tile, or a preview icon (which
-- brings its own Light).
local function Light(anchor, on)
    if not anchor then return end
    if anchor.edge then
        PaintEdge(anchor, on)
    elseif anchor.Light then
        anchor:Light(on)
    end
end
Page.Light = Light
local function PopoverOn(anchor)
    local popover = Page.popover
    return popover ~= nil and popover:IsShown() and popover.anchor == anchor
end

-- Why a listed entry is not shown in play (runtime rows may say which rule
-- hides it: "cap", "ready", "empty" or "totem"); already translated.
function Page.HiddenText(hiddenBy)
    if hiddenBy == "cap" then return Tr("Beyond this bar's Maximum icons.") end
    if hiddenBy == "ready" then return Tr("Hidden while ready (Hide icons that are ready).") end
    if hiddenBy == "charges" then return Tr("Hide when no charges are ready") end
    if hiddenBy == "empty" then return Tr("None in your bags right now.") end
    if hiddenBy == "totem" then return Tr("Shows while this totem slot is in use.") end
    return Tr("Hidden right now by a bar rule.")
end
local function HiddenStatus(reason)
    if reason == "charges" then return Tr("Hidden · On cooldown") end
    if reason == "empty" then return Tr("Hidden · Not in bags") end
    if reason == "cap" then return Tr("Hidden · Icon limit reached") end
    if reason == "ready" then return Tr("Hidden · Ready") end
    if reason == "totem" then return Tr("Hidden · Empty totem slot") end
    return Tr("Hidden")
end

function Page.NewHiddenEye(parent, list)
    local eye = parent:CreateTexture(nil, "OVERLAY", nil, 2)
    eye:SetTexture("Interface\\AddOns\\MSUF_Suite\\Media\\HiddenEye")
    eye:SetSize(14, 14)
    eye:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", list and 46 or 1, list and 5 or 1)
    eye:Hide()
    return eye
end

local function TileEnter(self)
    if self.grid.dragTile then return end
    PaintEdge(self, true)
    if self.multiDot then return Page.DotTip(self) end
    if self.plus then
        ShowTip(self, Tr("Add spells"), format(Tr("Pick cooldowns, buffs, trinkets or custom IDs for %s."), Page.BarName(Page.selected)))
        return
    end
    local state = not self.known and Tr("Not learned right now.") or self.hidden and Page.HiddenText(self.hiddenBy)
        or Page.PlaceText(self)
    ShowTip(self, Public(self.name) and self.name or self.key, Page.Identity(self.key) .. (state and ("\n" .. state) or ""),
        Tr("Left-click: spell options \194\183 Middle-click: remove \194\183 Drag: reorder or onto a bar", true)
            .. "\n" .. Tr("Right-click: copy or paste settings, duplicate, delete"),
        Page.CustomLine(self.key))
end
local function TileLeave(self)
    PaintEdge(self, PopoverOn(self))
    HideTip(self)
end
local function TileDown(self, button)
    self.suppressClick = nil
    if button ~= "LeftButton" or self.plus or not self.key or P.Combat() then return end
    local x, y = Cursor()
    if not x then return end
    local grid = self.grid
    grid.pressTile, grid.pressX, grid.pressY = self, x, y
    grid.host:SetScript("OnUpdate", grid.onUpdate)
end
local function TileUp(self, button)
    if button ~= "LeftButton" then return end
    local grid = self.grid
    if grid.dragTile then
        self.suppressClick = true
        grid:Drop()
    else
        grid:CancelDrag()
    end
end
local function TileClick(self, button)
    if self.suppressClick then
        self.suppressClick = nil
        return
    end
    if P.Combat() then return end
    if self.multiDot then return Page.DotClick(self, button) end
    if self.plus then
        Page.TogglePicker(self)
        return
    end
    if not self.key then return end
    if button == "MiddleButton" then
        Page.ClosePopups()
        Page.RemoveWithUndo(Page.selected, self.key, Public(self.name) and self.name or nil)
        return
    end
    if button == "RightButton" then return Page.OpenSpellMenu(self, self) end
    Page.TogglePopover(self)
end

-- The same tile and drag handlers in the tall, single-column spell list.
local function ListTile(tile, width)
    tile:SetWidth(width)
    tile.stripe = tile:CreateTexture(nil, "BORDER")
    tile.stripe:SetPoint("TOPLEFT")
    tile.stripe:SetPoint("BOTTOMLEFT")
    tile.stripe:SetWidth(3)
    tile.icon:ClearAllPoints()
    tile.icon:SetPoint("LEFT", tile, "LEFT", 5, 0)
    tile.icon:SetSize(TILE - 4, TILE - 4)
    if tile.plus then
        local text = Label(tile, "GameFontHighlight", "+ Add a spell, item or trinket", "accent")
        if tile.multiDot then SetRaw(text, "+ " .. Tr("Add spells")) end
        text:SetPoint("CENTER")
        text:SetWidth(width - 8)
        text:SetJustifyH("CENTER")
        tile.icon:Hide()
        return
    end
    tile.title = Label(tile, "GameFontHighlight")
    tile.title:SetPoint("TOPLEFT", tile, "TOPLEFT", 46, -4)
    tile.title:SetWidth(width - 85)
    tile.detail = Label(tile, "GameFontHighlightSmall", "", "muted")
    -- Uncheck to remove the entry from its owning list.
    local remove = CreateFrame("Button", nil, tile)
    tile.remove = remove
    remove:SetSize(23, 23)
    remove:SetPoint("RIGHT", tile, "RIGHT", -7, 0)
    HM.SkipHistoryCheckpoint(remove)
    local box, fill, tick = T.MenuCheck(remove)
    box:SetPoint("CENTER", remove, "CENTER")
    T.PaintMenuCheck(box, fill, tick, true)
    remove:SetScript("OnClick", function()
        if tile.key and not P.Combat() then TileClick(tile, "MiddleButton") end
    end)
    M.AddTooltip(remove, Tr("Remove spell"))
end

local function NewTile(grid, index, plus)
    local tile = PixelLayoutRegion(CreateFrame("Button", nil, grid.host))
    tile:SetSize(TILE, grid.rowHeight)
    tile:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    tile.grid, tile.index, tile.plus, tile.multiDot = grid, index, plus, grid.multiDot
    tile.edge = tile:CreateTexture(nil, "BACKGROUND")
    tile.edge:SetAllPoints(tile)
    tile.icon = P.Suite.PrepareIconTexture(tile:CreateTexture(nil, "ARTWORK"), true)
    tile.icon:SetPoint("TOPLEFT", tile, "TOPLEFT", 1, -1)
    tile.icon:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -1, 1)
    local r, g, b = Accent()
    if plus then
        tile.icon:SetColorTexture(0.05, 0.07, 0.11, 1)
        for i = 1, grid.list and 0 or 2 do
            local line = tile:CreateTexture(nil, "OVERLAY")
            line:SetPoint("CENTER", tile, "CENTER", 0, 0)
            line:SetSize(i == 1 and 14 or 2, i == 1 and 2 or 14)
            line:SetColorTexture(r, g, b, 1)
        end
    else
        -- The options dot and the hidden eye can both be present.
        tile.mark = tile:CreateTexture(nil, "OVERLAY")
        tile.mark:SetSize(7, 7)
        tile.mark:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -2, -2)
        tile.mark:SetColorTexture(r, g, b, 1)
        tile.ruleMark = Page.NewHiddenEye(tile, grid.list)
    end
    if grid.list then
        ListTile(tile, grid.width)
        if grid.scroll then Page.ForwardWheel(tile, grid.scroll) end
    end
    PaintEdge(tile, false)
    tile:SetScript("OnMouseDown", TileDown)
    tile:SetScript("OnMouseUp", TileUp)
    tile:SetScript("OnClick", TileClick)
    tile:SetScript("OnEnter", TileEnter)
    tile:SetScript("OnLeave", TileLeave)
    return tile
end

local function EntryFamily(entry, slot)
    local family = Plain(entry.family)
    if family == FAMILY.COOLDOWN or family == FAMILY.AURA then return family end
    return CDM.IsAuraKey(entry.key) and FAMILY.AURA or Page.Family(slot)
end

function Page.CreateTileGrid(_, parent, x, y, width, list, multiDot)
    local grid = setmetatable({ tiles = {}, byKey = {}, count = 0, width = width, list = list, multiDot = multiDot }, Grid)
    grid.rowHeight = list and LIST_HEIGHT or TILE
    local host = CreateFrame("Frame", nil, parent)
    host:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    host:SetSize(width, grid.rowHeight)
    grid.host = host
    grid.plus = NewTile(grid, 0, true)
    grid.message = Label(host, "GameFontHighlightSmall", "", "muted")
    grid.message:SetPoint("LEFT", grid.plus, "RIGHT", 10, 0)
    grid.message:SetWidth(max(80, width - TILE - 20))
    grid.message:SetWordWrap(true)
    local r, g, b = Accent()
    grid.marker = host:CreateTexture(nil, "OVERLAY")
    grid.marker:SetSize(2, TILE + 6)
    grid.marker:SetColorTexture(r, g, b, 1)
    if list then
        grid.marker:SetSize(width, 2)
        grid.message:ClearAllPoints()
        grid.message:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -46)
        grid.message:SetWidth(width)
    end
    grid.marker:Hide()
    grid.onUpdate = function() grid:Update() end
    -- A closed list ends its drag and closes what its tiles opened; the page
    -- itself hiding closes everything (Page.Deactivate).
    host:SetScript("OnHide", function()
        grid:CancelDrag()
        Page.CloseOrphans()
    end)
    return grid
end
-- The tile of an entry on the selected bar, and the entry after it in the
-- bar's list (nil when it is last). The preview reads both.
function Grid:Tile(key) return key and self.byKey[key] or nil end
-- The workspace grid marks the opened tile (its own Pick); the docked page has nothing to mark.
function Grid:Pick() end
function Grid:NextKey(key)
    local tile = self.byKey[key]
    local nextTile = tile and tile.index < self.count and self.tiles[tile.index + 1] or nil
    return nextTile and nextTile.key or nil
end

-- Look and layout sliders reuse the list without moving tiles.
local function BarsSignature()
    local sig = P.Get(ID, "raidEssentials") == false and 1 or 0
    for i = 1, #SLOTS do
        local info = SLOTS[i]
        sig = sig * 2 + (Page.IsOn(info.key) and 1 or 0)
        if info.custom then
            sig = sig * 8 + (tonumber(P.Get(ID, KEYS[info.key].kind)) or 1) * 2 + (Page.SharedList(info.key) and 1 or 0)
        end
    end
    return sig
end
function Grid:Same(slot, blocked, spec, fromScreen)
    local k = KEYS[slot]
    -- The catalog generation comes with the cooldown manager addon.
    local gen = S.CooldownManagerGeneration and S.CooldownManagerGeneration() or 0
    spec = spec or Page.Spec() or 0
    local lists, spells = P.Get(ID, "listsData"), P.Get(ID, "spellsData")
    local cap = k.maxIcons and P.Get(ID, k.maxIcons) or 0
    local hide = k.hideReady and P.Get(ID, k.hideReady) or false
    local route = k.overflow and P.Get(ID, k.overflow) or OVERFLOW_OFF
    local target = SLOTS[route - 1]
    local chain = target and KEYS[target.key].overflow and P.Get(ID, KEYS[target.key].overflow) or OVERFLOW_OFF
    local name, moved = k.name and P.Get(ID, k.name), target and Page.BarName(target.key)
    local sig, running, source = BarsSignature(), Page.Running(), S.CooldownManagerBarEntries
    local same = self.valid == true and self.mSlot == slot and self.mBlocked == blocked and self.mGen == gen
        and self.mSpec == spec and self.mLists == lists and self.mSpells == spells and self.mCap == cap
        and self.mHide == hide and self.mSig == sig and self.mRunning == running and self.mSource == source
        and self.mRoute == route and self.mChain == chain and self.mName == name and self.mMoved == moved
    if not blocked then Page.RefreshEmptyRules(self, slot, same, spec, fromScreen) end
    self.valid = true
    self.mSlot, self.mBlocked, self.mGen, self.mSpec, self.mLists, self.mSpells = slot, blocked, gen, spec, lists, spells
    self.mCap, self.mHide, self.mSig, self.mRunning, self.mSource = cap, hide, sig, running, source
    self.mRoute, self.mChain, self.mName, self.mMoved = route, chain, name, moved
    return same
end

function Page.PaintTileRule(tile, hidden, hiddenBy, slot, spec, spells)
    if tile.hidden ~= hidden then
        tile.ruleMark:SetShown(hidden)
        if tile.detail then
            local indent = hidden and 18 or 0
            tile.detail:ClearAllPoints()
            tile.detail:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 46 + indent, 5)
            tile.detail:SetWidth(tile.grid.width - 85 - indent)
            if hidden then tile.detail:SetTextColor(1, .75, .40)
            else tile.detail:SetTextColor(Page.MutedColor()) end
        end
    end
    tile.hidden, tile.hiddenBy = hidden, hiddenBy
    if tile.detail then
        local state = hidden and HiddenStatus(hiddenBy) or Page.PlaceText(tile)
        SetRaw(tile.detail, state or Page.CustomLine(tile.key, spec, spells) or tile.multiDot and Page.Identity(tile.key) or Page.ShortName(slot))
    end
end

-- Retry the tile on the next refresh while the client is loading its icon.
local function PaintTile(tile, entry, key, slot, spells, lit, spec)
    tile.key, tile.name, tile.texture = key, Page.MarkedName(key, entry.name), entry.texture
    tile.known, tile.family = Plain(entry.known) ~= false, EntryFamily(entry, slot)
    tile.auraHelpful = Plain(entry.auraHelpful)
    tile.unit, tile.movedTo = Plain(entry.unit), Plain(entry.movedTo)
    tile.placeOf, tile.guests, tile.guestTexture = Plain(entry.placeOf), Plain(entry.guests), Plain(entry.guestTexture)
    Page.PaintPlaceBadge(tile, tile.guestTexture, tile.icon)
    -- A cooldown that tracks a buff shows it on the icon (stack options).
    tile.aura = tile.family == FAMILY.AURA or Plain(entry.hasAura) == true
    SetIcon(tile.icon, tile.texture)
    tile.icon:SetAlpha(key:sub(1, 1) == "x" and .18 or 1)
    tile.icon:SetDesaturated(not tile.known)
    tile:SetAlpha(tile.known and 1 or 0.55)
    tile.mark:SetShown(spells[key] ~= nil)
    if tile.title then SetRaw(tile.title, Plain(tile.name) or key) end
    Page.PaintTileRule(tile, Plain(entry.hidden) == true, Plain(entry.hiddenBy), slot, spec, spells)
    PaintEdge(tile, lit)
    tile:Show()
    return Public(tile.texture) and tile.texture == nil
end

-- Pool by display position. Only tracker rows have private m<ID> keys.
function Grid:PaintTiles(entries, slot, openKey, fromGrid, spec)
    -- Own options in effect for this specialization, as the runtime reads them.
    local spells = entries and Page.EffectiveSpells(spec)
    local count, openTile, loading = 0, nil, false
    local byKey = self.byKey
    for key in pairs(byKey) do byKey[key] = nil end
    for i = 1, entries and #entries or 0 do
        local entry = entries[i]
        local key = self.multiDot and entry.key or EntryKey(entry)
        if key then
            count = count + 1
            local tile = self.tiles[count]
            if not tile then
                tile = NewTile(self, count, false)
                self.tiles[count] = tile
            end
            if byKey[key] == nil then byKey[key] = tile end
            if PaintTile(tile, entry, key, slot, spells, fromGrid and key == openKey, spec) then loading = true end
            if key == openKey then openTile = tile end
        end
    end
    for i = count + 1, #self.tiles do
        local tile = self.tiles[i]
        tile.key = nil
        tile:Hide()
    end
    self.count = count
    return count, openTile, loading, spells
end

-- Rows of tiles with the + tile last; returns the tiles per row.
function Grid:Layout(count)
    local perRow = self.list and 1 or max(1, floor((self.width + GAP) / (TILE + GAP)))
    for i = 1, count + 1 do
        local tile = i <= count and self.tiles[i] or self.plus
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT", self.host, "TOPLEFT", ((i - 1) % perRow) * (TILE + GAP), -floor((i - 1) / perRow) * (self.rowHeight + GAP))
    end
    return perRow, self.rowHeight + GAP
end
function Grid:PaintHitMarks(spells)
    local ui = self.ui
    if ui and ui.PaintHitMarks then ui.PaintHitMarks(spells) end
end
-- Menu refreshes check their own target. ScreenSpec already checked the live editor's target.
function Grid:Refresh() return self:RefreshChecked(false, Page.EditorBlocked()) end
function Grid:RefreshChecked(fromScreen, blocked, spec)
    local slot = Page.selected
    local popover = Page.popover
    if popover and popover.dot then popover = nil end
    if self:Same(slot, blocked, spec, fromScreen) then
        -- Bar values shown as hints in the open popover may have changed.
        if popover and popover:IsShown() then Page.PaintPopover() end
        return self.height
    end
    local entries = not blocked and Page.Entries(slot) or nil
    local origin = popover and popover.anchor
    local fromLive = origin and origin.ui and origin.ui.slot ~= nil
    local openKey = not fromLive and popover and popover:IsShown() and popover.slot == slot and popover.key or nil
    -- A popover opened from the preview stays on its preview icon.
    local fromGrid = openKey ~= nil and popover.anchor ~= nil and popover.anchor.grid == self
    local count, openTile, loading, spells = self:PaintTiles(entries, slot, openKey, fromGrid, spec)
    local perRow = self:Layout(count)
    self.plus:SetShown(entries ~= nil)
    if blocked then
        SetRaw(self.message, blocked)
    elseif count == 0 then
        -- A catalog the game has not sent yet is not an empty selection.
        SetRaw(self.message, Page.CatalogUnavailable() or Tr("No spells yet. Click + to add some."))
    else
        self.message:SetText("")
    end
    self.message:SetShown(count == 0)
    if popover and popover:IsShown() then
        if fromLive then
            -- Overflow entries may exist on the HUD without a tile in this grid.
            Page.PaintPopover()
        elseif openTile then
            popover.hasAura, popover.unit = openTile.aura, openTile.unit
            if fromGrid then Page.PlacePopup(popover, openTile) end
            Page.PaintPopover()
        else
            popover:Hide()
        end
    end
    local rows = floor(count / perRow) + 1
    local height = rows * (self.rowHeight + GAP) - GAP + (self.list and count == 0 and 80 or 0)
    self.host:SetHeight(height)
    -- The scrolled spell list: its scroll child follows any refresh, also one while its home is hidden.
    if self.scroll then self.host:GetParent():SetHeight(height) end
    self.height = height
    if loading then self.valid = false end
    self:PaintHitMarks(spells)
    return height
end

-- The dragged icon under the cursor, shared by the list and the preview.
function Page.ShowGhost(texture)
    local ghost = Page.ghost
    if not ghost then
        ghost = CreateFrame("Frame", nil, _G.UIParent)
        ghost:SetFrameStrata("TOOLTIP")
        ghost:SetSize(TILE, TILE)
        ghost.icon = P.Suite.PrepareIconTexture(ghost:CreateTexture(nil, "ARTWORK"), true)
        ghost.icon:SetAllPoints(ghost)
        ghost:SetAlpha(0.8)
        Page.ghost = ghost
    end
    SetIcon(ghost.icon, texture)
    ghost:Show()
end
function Page.MoveGhost(x, y)
    local ghost = Page.ghost
    if not ghost then return end
    local uiScale = Scale(_G.UIParent)
    ghost:ClearAllPoints()
    ghost:SetPoint("CENTER", _G.UIParent, "BOTTOMLEFT", x / uiScale, y / uiScale)
end
function Page.HideGhost()
    if Page.ghost then Page.ghost:Hide() end
end
-- A drop onto another bar (its chip, or the bar on screen) moves the entry
-- there; a drop on this bar or a live bar puts it before beforeKey (last
-- without one). One history entry.
function Page.CommitDrop(key, family, name, slot, beforeKey)
    if slot then
        local ok, reason = Page.MoveEntry(key, slot, beforeKey, family)
        if ok then Page.Note(format(Tr("Moved %s to %s."), name, Page.BarName(slot))) else Page.Fail(reason) end
        return ok
    end
    if beforeKey == key then return true end
    local ok, reason = Page.MoveEntry(key, Page.selected, beforeKey, family)
    if not ok then Page.Fail(reason) end
    return ok
end

-- Drag: 3 px threshold, OnUpdate only while the left button is held.
function Grid:Update()
    if P.Combat() then
        self:CancelDrag()
        return
    end
    local x, y = Cursor()
    if not x then return end
    if not self.dragTile then
        local scale = Scale(self.host)
        local dx, dy = (x - self.pressX) / scale, (y - self.pressY) / scale
        if dx * dx + dy * dy < 9 then return end
        self:StartDrag()
    end
    Page.MoveGhost(x, y)
    self:Target(x, y)
end
function Grid:StartDrag()
    local tile = self.pressTile
    self.dragTile = tile
    Page.ClosePopups()
    Page.ShowGhost(tile.texture)
    tile:SetAlpha(0.3)
end
function Grid:Target(cursorX, cursorY)
    self.dropTile, self.dropAfter, self.dropSlot = nil, nil, nil
    local chipSlot = not self.multiDot and Page.ChipUnderCursor()
    if chipSlot and chipSlot ~= Page.selected then
        self.dropSlot = chipSlot
        self.marker:Hide()
        Page.HighlightChip(chipSlot)
        return
    end
    Page.HighlightChip(nil)
    for i = 1, self.count do
        local tile = self.tiles[i]
        if tile:IsMouseOver() then
            local left, width = tile:GetLeft(), tile:GetWidth()
            local after = type(left) == "number" and type(width) == "number"
                and cursorX / Scale(tile) > left + width / 2 or false
            if self.list then after = cursorY / Scale(tile) < tile:GetTop() - self.rowHeight / 2 end
            self.dropTile, self.dropAfter = tile, after
            self.marker:ClearAllPoints()
            if self.list then
                self.marker:SetPoint("CENTER", tile, after and "BOTTOM" or "TOP", 0, after and -GAP / 2 or GAP / 2)
            else
                self.marker:SetPoint("CENTER", tile, after and "RIGHT" or "LEFT", after and GAP / 2 or -GAP / 2, 0)
            end
            self.marker:Show()
            return
        end
    end
    if self.plus:IsShown() and self.plus:IsMouseOver() then
        self.dropTile, self.dropAfter = self.plus, false
        self.marker:ClearAllPoints()
        self.marker:SetPoint("CENTER", self.plus, self.list and "TOP" or "LEFT", self.list and 0 or -GAP / 2, self.list and GAP / 2 or 0)
        self.marker:Show()
        return
    end
    self.marker:Hide()
end
function Grid:Drop()
    local tile, target, after, slot = self.dragTile, self.dropTile, self.dropAfter, self.dropSlot
    local key, family, name = tile.key, tile.family, Public(tile.name) and tile.name or tile.key
    self:CancelDrag()
    if self.multiDot then return Page.DropDot(self, tile, target, after) end
    if slot then
        Page.CommitDrop(key, family, name, slot)
        return
    end
    if not target then return end
    local beforeKey
    if target ~= self.plus then
        if after then beforeKey = self:NextKey(target.key) else beforeKey = target.key end
    end
    Page.CommitDrop(key, family, name, nil, beforeKey)
end
function Grid:CancelDrag()
    self.host:SetScript("OnUpdate", nil)
    local tile = self.dragTile
    if tile then tile:SetAlpha(tile.known and 1 or 0.55) end
    local dragging = tile ~= nil
    self.pressTile, self.dragTile, self.dropTile, self.dropAfter, self.dropSlot = nil, nil, nil, nil, nil
    self.marker:Hide()
    if dragging then
        Page.HideGhost()
        Page.HighlightChip(nil)
    end
end
