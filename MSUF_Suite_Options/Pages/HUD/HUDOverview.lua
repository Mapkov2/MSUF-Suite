local _, P = ...
-- The HUD page's first tab "All HUD": "What do you want on your screen?" with a card for every display of this client
-- (its picture, name and on/off switch; a click on the picture opens its tab) beside a screen with every display
-- that is on, each under its name (a click opens its tab). The pictures are the displays' own preview painters
-- (HUDOverviewPictures.lua). The switches write the module's own "enabled" (P.Set, one undo step each).
--   P.HUDOverview.Build(page, ui, panel, tabs) -> overview: the page's tab (HUDPage.lua), laid out like an editor (overview:Layout,
--   overview.columns from P.EditorShell.Columns), so the Layout button's orders hold here too: the cards take the
--   parts list and settings columns, the screen the preview's.
-- Cold path: built on the first visit; one paint per show (Layout owns it: Choose on a visit, OnShow on a return or a
-- menu reopen), a repaint after a write while the tab shows; nothing runs per frame. The pictures that need the
-- QualityOfLife add-on come in the frames after that paint (Queue below).
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local Pictures = P.HUDOverviewPictures
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Overview = {}
P.HUDOverview = Overview
local PAD, GAP, TITLE_ROOM, NAME_ROW, PICTURE_H, MIN_CARD, COLUMNS, WHEEL = 16, 10, 70, 34, 112, 180, 3, 40
-- Orders of the Layout button (Core 8 editor shell) with the preview before both other columns.
local PREVIEW_FIRST = { previewPartsSettings = true, previewSettingsParts = true }
-- Where each display stands on the screen: the point of the display on the point of the screen, as fractions.
-- AFK screen, Planner, Character and Fade out are no screen element (a full screen, two windows and a rule).
local SCREEN = {
    announcements = { "TOP", .5, .1 }, objectives = { "TOPRIGHT", .97, .28 }, questProgress = { "TOP", .5, .36 },
    lootToastFilter = { "TOPLEFT", .04, .46 }, skyriding = { "TOP", .5, .63 }, flightTimer = { "TOP", .5, .63 },
    xpBar = { "BOTTOM", .5, .93 },
}
-- The screen is a 1200 unit wide stand-in for the game's: displays keep their sizes relative to each other.
local SCREEN_WIDTH = 1200
local CARD_DIM = .42

local function Enabled(id) return P.Get(id, "enabled") == true end

------------------------------------------------------------------ cards
-- The switch of the list rows (ElementListOptions.lua), driven by the module's own enabled.
local SWITCH_TEXTS = { presenceTitle = "On or off", presenceHelp = "Shows or hides it on your screen." }
local SWITCH_MODEL = { GLOBAL = {} }
function SWITCH_MODEL.Presence(_, def) return "enabled", Enabled(def.id) end
function SWITCH_MODEL.Locked() return nil end
function SWITCH_MODEL.SetPresence(_, def, on)
    if not P.Available(def.id) then return false end
    return P.Set(def.id, "enabled", on == true) ~= false
end

local function Outline(self) P.PreviewInteraction.Outline(self, true) end
local function Unoutline(self) P.PreviewInteraction.Outline(self, false) end

local function Card(overview, parent, tab)
    local frame = T.Panel(parent, nil, T.colors.panel, T.colors.borderSoft)
    frame.tab = tab
    local picture = PixelLayoutRegion(CreateFrame("Button", nil, frame))
    picture:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    picture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, NAME_ROW)
    picture:SetClipsChildren(true)
    picture.content = PixelLayoutRegion(CreateFrame("Frame", nil, picture))
    picture.content:SetAllPoints(picture)
    picture.cover = PixelLayoutRegion(CreateFrame("Button", nil, picture))
    picture.cover:SetAllPoints(picture)
    picture.cover:SetFrameLevel(picture:GetFrameLevel() + 30)
    HM.SkipHistoryCheckpoint(picture.cover)
    HM.AllowCombatClick(picture.cover)
    picture.cover:SetScript("OnClick", function() overview:Open(tab.id) end)
    picture.cover:SetScript("OnEnter", Outline)
    picture.cover:SetScript("OnLeave", Unoutline)
    M.AddTooltip(picture.cover, Tr(tab.label), Tr("Click to change how it looks."), { hook = true })
    frame.picture = picture
    frame.name = T.Font(frame, "GameFontNormal", "", T.colors.title)
    frame.name:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 11)
    P.SetTranslatedText(frame.name, Tr(tab.label))
    local holder = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
    holder:SetAllPoints(frame)
    holder.texts, holder.model, holder.ui = SWITCH_TEXTS, SWITCH_MODEL, overview
    frame.switch = P.ElementList.Switch(holder, frame, { id = tab.registry })
    frame.switch:ClearAllPoints()
    frame.switch:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 9)
    return frame
end

------------------------------------------------------------------ pictures of the QualityOfLife add-on
-- The first paint leaves out the pictures whose painters come with that add-on (Pictures.Ready); the frames after it
-- load the add-on (one frame), then paint one display per frame (its card and its place on the screen). A queue stops
-- while the tab does not show (the menu closed, another tab): nothing loads meanwhile, its next show queues again.
local PaintCard, PaintSlot
local function Queue(overview, id)
    if overview.queued[id] then return end
    overview.queued[id] = true
    overview.queue[#overview.queue + 1] = id
    if overview.pumping then return end
    overview.pumping = true
    P.MenuTimer.After(0, overview.pump)
end

local function Pump(overview)
    overview.pumping = nil
    local queue = overview.queue
    local id = queue[1]
    if not id then return end
    if not overview.body:IsVisible() then
        overview.queue, overview.queued = {}, {}
        return
    end
    if Pictures.Ready(id) then
        table.remove(queue, 1)
        overview.queued[id] = nil
        PaintCard(overview, overview.cardOf[id])
        local slot = overview.slotOf[id]
        if slot and overview.screenScale then PaintSlot(overview, slot, overview.screenScale, overview.screenRatio) end
    elseif not Pictures.Load(id) then
        -- Refused (combat) or not installed: the next show tries again (K.Runtime stops after a failed load).
        overview.queue, overview.queued = {}, {}
        return
    end
    -- A load takes its own frame; the pictures follow, one per frame.
    if not queue[1] then return end
    overview.pumping = true
    P.MenuTimer.After(0, overview.pump)
end

-- The picture fits its card: scaled down to the card, centered, never above its natural size.
PaintCard = function(overview, frame)
    local id, picture = frame.tab.registry, frame.picture
    local region, width, height = Pictures.Draw(id, picture.content)
    if not Pictures.Ready(id) then Queue(overview, id) end
    local roomW, roomH = picture:GetWidth() or 0, picture:GetHeight() or 0
    if region and width and width > 0 and roomW > 0 then
        local scale = math.min(1, (roomW - 8) / width, (roomH - 8) / math.max(1, height))
        region:SetScale(math.max(.05, scale))
        region:ClearAllPoints()
        region:SetPoint("CENTER", picture.content, "CENTER", 0, 0)
    end
    local on = Enabled(id)
    picture.content:SetAlpha(on and 1 or CARD_DIM)
    local color = on and T.colors.title or T.colors.muted
    frame.name:SetTextColor(color[1], color[2], color[3], 1)
    P.ElementList.PaintSwitch(frame.switch, on, P.Available(id) and not P.Combat())
end

local function Fit(width)
    return math.max(1, math.min(COLUMNS, math.floor((width + GAP) / (MIN_CARD + GAP))))
end

local function LayoutCards(overview)
    local holder = overview.cardsFrame
    local width = math.floor((holder.clip:GetWidth() or 0) - 2 * PAD)
    if width < 40 then return end
    local columns = Fit(width)
    local cellWidth = math.floor((width - (columns - 1) * GAP) / columns)
    local cardHeight = PICTURE_H + NAME_ROW + 6
    for index, frame in ipairs(overview.cards) do
        local column, line = (index - 1) % columns, math.floor((index - 1) / columns)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", holder.content, "TOPLEFT", PAD + column * (cellWidth + GAP), -(TITLE_ROOM + line * (cardHeight + GAP)))
        frame:SetSize(cellWidth, cardHeight)
    end
    local lines = math.ceil(#overview.cards / columns)
    holder.contentHeight = TITLE_ROOM + lines * (cardHeight + GAP) + PAD
    P.BasicsPanel.Scroll(holder, holder.offset or 0)
    P.BasicsPanel.Thumb(holder, holder.clip, holder.contentHeight, holder.offset or 0)
end

local function BuildCards(overview, parent)
    local holder = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    P.BasicsPanel.Surface(holder)
    P.BasicsPanel.AttachScroll(holder)
    holder.clip:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -2)
    holder.clip:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -2, 2)
    holder.clip:SetScript("OnMouseWheel", function(_, delta)
        P.BasicsPanel.Scroll(holder, (holder.offset or 0) - delta * WHEEL)
        P.BasicsPanel.Thumb(holder, holder.clip, holder.contentHeight or 0, holder.offset or 0)
    end)
    holder.clip:HookScript("OnSizeChanged", function() LayoutCards(overview) end)
    local content = holder.content
    local title = T.Font(content, "GameFontNormalHuge", "", T.colors.title)
    title:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -14)
    P.SetTranslatedText(title, Tr("What do you want on your screen?"))
    local caption = T.Font(content, "GameFontHighlight", "", T.colors.muted)
    caption:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    caption:SetJustifyH("LEFT")
    P.SetTranslatedText(caption, Tr("Switch it on or off. Click a picture to change how it looks."))
    overview.cards, overview.cardOf = {}, {}
    for _, tab in ipairs(overview.tabs) do
        local card = Card(overview, content, tab)
        overview.cards[#overview.cards + 1], overview.cardOf[tab.registry] = card, card
    end
    overview.cardsFrame = holder
end

------------------------------------------------------------------ screen
local function Slot(overview, tab)
    local slot = PixelLayoutRegion(CreateFrame("Frame", nil, overview.stage))
    slot.tab = tab
    slot.content = PixelLayoutRegion(CreateFrame("Frame", nil, slot))
    slot.content:SetAllPoints(slot)
    slot.cover = PixelLayoutRegion(CreateFrame("Button", nil, slot))
    slot.cover:SetAllPoints(slot)
    slot.cover:SetFrameLevel(slot:GetFrameLevel() + 30)
    HM.SkipHistoryCheckpoint(slot.cover)
    HM.AllowCombatClick(slot.cover)
    slot.cover:SetScript("OnClick", function() overview:Open(tab.id) end)
    slot.cover:SetScript("OnEnter", Outline)
    slot.cover:SetScript("OnLeave", Unoutline)
    -- The name tag: a button over the theme's panel, which holds the text.
    local tag = PixelLayoutRegion(CreateFrame("Button", nil, overview.stage))
    tag.panel = T.Panel(tag, nil, T.colors.panel, T.colors.borderSoft)
    tag.panel:SetAllPoints(tag)
    tag.text = T.Font(tag.panel, "GameFontHighlightSmall", "", T.colors.text)
    tag.text:SetPoint("CENTER")
    P.SetTranslatedText(tag.text, Tr(tab.label))
    tag:SetSize(math.ceil(tag.text:GetStringWidth() or 60) + 20, 20)
    tag:SetPoint("BOTTOM", slot, "TOP", 0, 6)
    tag:SetFrameLevel(slot:GetFrameLevel() + 31)
    HM.SkipHistoryCheckpoint(tag)
    HM.AllowCombatClick(tag)
    tag:SetScript("OnClick", function() overview:Open(tab.id) end)
    slot.tag = tag
    return slot
end

-- scale: the screen's zoom; ratio: that zoom over Fit (the zoom tools); a zoom spreads the places from the centre.
PaintSlot = function(overview, slot, scale, ratio)
    local tab, stage = slot.tab, overview.stage
    local shown = Enabled(tab.registry)
    local region, width, height
    if shown then region, width, height = Pictures.Draw(tab.registry, slot.content) end
    shown = region ~= nil and (width or 0) > 0
    slot:SetShown(shown)
    slot.tag:SetShown(shown)
    if not shown then return end
    local place, stageWidth, stageHeight = SCREEN[tab.registry], stage:GetWidth(), stage:GetHeight()
    local fit = math.min(scale, ratio * (stageWidth - 16) / width)
    region:SetScale(fit)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", slot.content, "TOPLEFT", 0, 0)
    slot:SetSize(width * fit, height * fit)
    slot:ClearAllPoints()
    slot:SetPoint(place[1], stage, "TOPLEFT", stageWidth * (.5 + (place[2] - .5) * ratio),
        -stageHeight * (.5 + (place[3] - .5) * ratio))
end

local function PaintScreen(overview)
    local stage = overview.stage
    local width, height = stage:GetWidth() or 0, stage:GetHeight() or 0
    if not stage:IsVisible() or width < 40 then return end
    local fit = width / SCREEN_WIDTH
    local scale = overview.zoom:Scale(fit)
    overview.screenWidth, overview.screenHeight = width, height
    overview.screenScale, overview.screenRatio = scale, scale / fit
    for _, slot in ipairs(overview.slots) do PaintSlot(overview, slot, scale, scale / fit) end
    overview.zoomBar:Refresh()
end

local function BuildScreen(overview, parent)
    local stage = T.Panel(parent, nil, T.colors.panel, T.colors.borderSoft)
    stage:SetClipsChildren(true)
    -- The canvas look of the editors' previews where the host has it.
    local chrome = M.PreviewHelpers
    if chrome and chrome.ApplyPreviewChrome then chrome.ApplyPreviewChrome(stage, "canvas", T) end
    local hint = T.Panel(stage, nil, T.colors.panel, T.colors.borderSoft)
    hint.text = T.Font(hint, "GameFontNormal", "", T.colors.text)
    hint.text:SetPoint("LEFT", hint, "LEFT", 12, 0)
    P.SetTranslatedText(hint.text, Tr("Click something to change it"))
    hint:SetSize(math.ceil(hint.text:GetStringWidth() or 200) + 24, 30)
    hint:SetPoint("TOPLEFT", stage, "TOPLEFT", P.PreviewToolbar.INSET, -P.PreviewToolbar.INSET)
    hint:SetFrameLevel(stage:GetFrameLevel() + 40)
    -- The editors' zoom tools (Fit, -, the percent, +, 1:1) on the hint's row, at the right.
    overview.zoom = P.PreviewToolbar.NewZoom(function() PaintScreen(overview) end)
    overview.zoomBar = P.PreviewToolbar.New(stage, { actions = overview.zoom.actions })
    overview.zoomBar:SetPoint("TOPRIGHT", stage, "TOPRIGHT", -P.PreviewToolbar.INSET, -(P.PreviewToolbar.INSET + 4))
    overview.zoomBar:SetFrameLevel(stage:GetFrameLevel() + 40)
    overview.stage, overview.hint, overview.slots, overview.slotOf = stage, hint, {}, {}
    for _, tab in ipairs(overview.tabs) do
        if SCREEN[tab.registry] then
            local slot = Slot(overview, tab)
            overview.slots[#overview.slots + 1], overview.slotOf[tab.registry] = slot, slot
        end
    end
    -- Layout sets the stage's size; a size that settles later repaints once.
    stage:HookScript("OnSizeChanged", function(self)
        if self:GetWidth() ~= overview.screenWidth or self:GetHeight() ~= overview.screenHeight then PaintScreen(overview) end
    end)
end

------------------------------------------------------------------ the tab
local Methods = {}
Methods.__index = Methods

function Methods:Open(id) self.page.Choose(self.ui, id) end

-- Repaints the pictures, the switches and the screen (a write's refresher).
function Methods:Refresh()
    if not self.body:IsVisible() then return end
    self.painted = true
    for _, frame in ipairs(self.cards) do PaintCard(self, frame) end
    PaintScreen(self)
end

local function SameColumns(a, b)
    return a and a.list == b.list and a.inspector == b.inspector and a.preview == b.preview and a.order == b.order
end

-- The cards take the room of the parts list and the settings, the screen the preview's; it stands first in the two
-- orders that put the preview before both (Layout button). Places only on a new size or order and paints only what
-- this show has not painted yet.
function Methods:Layout()
    local width, height = math.floor(self.body:GetWidth() or 0), math.floor(self.body:GetHeight() or 0)
    if width < 200 then return end
    local c = P.EditorShell.Columns(width, true, nil, self.body)
    if SameColumns(self.columns, c) and height == self.laidHeight then
        if not self.painted then self:Refresh() end
        return
    end
    self.columns, self.laidHeight = c, height
    local gap = c.gap or 8
    local cardsWidth = c.list + gap + c.inspector
    local first = PREVIEW_FIRST[c.order]
    local cards, stage = self.cardsFrame, self.stage
    cards:ClearAllPoints()
    cards:SetPoint("TOPLEFT", self.body, "TOPLEFT", first and c.preview + gap or 0, 0)
    cards:SetPoint("BOTTOMLEFT", self.body, "BOTTOMLEFT", first and c.preview + gap or 0, 0)
    cards:SetWidth(cardsWidth)
    stage:ClearAllPoints()
    stage:SetPoint("TOPLEFT", self.body, "TOPLEFT", first and 0 or cardsWidth + gap, 0)
    stage:SetPoint("BOTTOMLEFT", self.body, "BOTTOMLEFT", first and 0 or cardsWidth + gap, 0)
    stage:SetWidth(c.preview)
    self.zoomBar:Layout(math.max(1, c.preview - 2 * P.PreviewToolbar.INSET - self.hint:GetWidth() - GAP))
    LayoutCards(self)
    self:Refresh()
end

-- page: P.HUDMenu (Choose); ui: the page's workspace (its tabs, ctx); panel: the tab's frame in the page body.
function Overview.Build(page, ui, panel, tabs)
    local overview = setmetatable({ page = page, ui = ui, ctx = ui.ctx, body = panel, tabs = tabs, queue = {}, queued = {} },
        Methods)
    overview.pump = function() Pump(overview) end
    BuildCards(overview, panel)
    BuildScreen(overview, panel)
    -- Choose lays out the first visit; a return or a menu reopen shows the panel (OnShow) and Choose's Layout then
    -- finds the show painted. Hidden, the next show paints anew.
    panel:HookScript("OnShow", function() overview:Layout() end)
    panel:HookScript("OnHide", function() overview.painted = false end)
    panel:HookScript("OnSizeChanged", function() overview:Layout() end)
    -- Menu2 runs a page's refreshers once right after building it: that run paints only what the show has not
    -- (a page built hidden); a run before the first Layout skips (Choose paints next).
    local skipFirst
    M.TrackRefresh(ui.ctx, function()
        local first = skipFirst
        skipFirst = false
        if first then overview:Layout() elseif overview.columns then overview:Refresh() end
    end)
    if skipFirst == nil then skipFirst = true end
    return overview
end
