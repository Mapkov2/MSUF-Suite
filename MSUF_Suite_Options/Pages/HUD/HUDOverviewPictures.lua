local _, P = ...
-- The pictures of the All HUD tab (HUDOverview.lua): each display drawn by its own preview painter at its natural
-- size into a frame the tab owns, the same sample as its tab shows. HUD features: the tab preview's renderers
-- (P.HUDPreview.PaintStill); Experience bar, Skyriding, Loot notice and Flight timer: the runtime's preview painters;
-- AFK screen, Fade out, Planner and Character get a small drawing with the game's own textures.
--   P.HUDOverviewPictures.Draw(id, frame) -> region, width, height (nil while a painter is not loaded or its sample hides)
--   P.HUDOverviewPictures.Ready(id), .Load(id) -> the painter is there / load its add-on (QualityOfLife)
-- Cold path: called on show and after a write while the tab shows; every region is made once per frame.
local S, T, Tr = P.S, P.T, P.Tr
local V, K = P.HUDPreview, P.PreviewCanvas
local Pictures = {}
P.HUDOverviewPictures = Pictures
local ADDON = "MSUF_Suite_QualityOfLife"
local STILLS = { objectives = "quests", announcements = "zone", questProgress = "progress" }
local XP_SAMPLE, SKY_SAMPLE = { xp = 62, rested = 25 }, { vigor = 4.5, speed = 760 }
local NATURAL = { fixedScale = 1, scale = 1, width = 4000, height = 4000 }
-- The tab's own loot samples (HUDFeaturePreviewTravel.lua): the first the notice's filter lets through.
local LOOT = {
    { id = 19019, kind = "loot", quality = 5, label = "Thunderfury, Blessed Blade of the Windseeker", icon = 135349, quantity = 1 },
    { id = 32458, kind = "mount", quality = 4, label = "Ashes of Al'ar", icon = 132188, quantity = 1 },
    { id = 8491, kind = "pet", quality = 1, label = "Cat Carrier (Black Tabby)", icon = 132599, quantity = 1 },
}
local STOPS, ROUTE = { "Stormwind", "Lakeshire", "Darkshire" }, { names = {} }

local function Holder(frame, key)
    local holder = frame[key]
    if not holder then
        holder = CreateFrame("Frame", nil, frame)
        holder:SetPoint("TOPLEFT")
        frame[key] = holder
    end
    holder:Show()
    return holder
end

local function Still(id, frame)
    local canvas = Holder(frame, "overviewStill")
    frame.overviewState = frame.overviewState or V.Still(canvas)
    local width, height = V.PaintStill(frame.overviewState, id, STILLS[id])
    return canvas, width, height
end

local RUNTIME = {}
function RUNTIME.xpBar(parent)
    local config = S.Config("xpBar")
    if parent:GetParent().card then
        config = setmetatable({ width = 250, height = 28 }, { __index = config })
    end
    return S.DrawExperienceBarPreview(parent, config, XP_SAMPLE, NATURAL)
end
function RUNTIME.skyriding(parent)
    local host, width, height = S.DrawSkyridingPreview(parent, S.Config("skyriding"), SKY_SAMPLE, NATURAL)
    return host, width, height
end
function RUNTIME.lootToastFilter(parent)
    local host
    for _, item in ipairs(LOOT) do
        item.name = Tr(item.label)
        host = S.DrawLootToastFilterPreview(parent, S.Config("lootToastFilter"), item)
        if host:IsShown() then break end
    end
    return host, host:GetWidth(), host:GetHeight()
end
function RUNTIME.flightTimer(parent)
    for index, name in ipairs(STOPS) do ROUTE.names[index] = Tr(name) end
    ROUTE.destination = ROUTE.names[#STOPS]
    local host = S.DrawFlightTimerPreview(parent, S.Config("flightTimer"), ROUTE, false)
    return host, host:GetWidth(), host:GetHeight()
end
local EXPORTS = { xpBar = "DrawExperienceBarPreview", skyriding = "DrawSkyridingPreview",
    lootToastFilter = "DrawLootToastFilterPreview", flightTimer = "DrawFlightTimerPreview" }

------------------------------------------------------------------ drawings
local function Fill(holder, index, x, y, width, height, color, alpha)
    holder.fills = holder.fills or {}
    local fill = holder.fills[index]
    if not fill then
        fill = holder:CreateTexture(nil, "ARTWORK")
        holder.fills[index] = fill
    end
    fill:ClearAllPoints()
    fill:SetPoint("TOPLEFT", x, -y)
    fill:SetSize(width, height)
    fill:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return fill
end

local function Icon(holder, key, texture, x, y, size)
    local icon = holder[key]
    if not icon then
        icon = P.Suite.PrepareIconTexture(holder:CreateTexture(nil, "OVERLAY"), true)
        holder[key] = icon
    end
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", x, -y)
    icon:SetSize(size, size)
    icon:SetTexture(texture)
    return icon
end

local function Text(holder, key, text, x, y, color, wrapWidth)
    local label = holder[key]
    if not label then
        label = T.Font(holder, "GameFontHighlightSmall", "", color)
        label:SetJustifyH("LEFT")
        if wrapWidth then
            label:SetWidth(wrapWidth)
            label:SetWordWrap(true)
        end
        holder[key] = label
    end
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", x, -y)
    P.SetTranslatedText(label, Tr(text))
    return label
end

local PANEL, LINE, MUTED, ACCENT = { .05, .06, .07 }, { .55, .58, .62 }, { .78, .81, .85 }, { .33, .74, .66 }
local DRAW = {}
-- Fade out: the HUD's bars, dimmed; the eye of the "while out of combat" rule.
function DRAW.hudVisibility(holder)
    Fill(holder, 1, 0, 0, 200, 80, PANEL, .0)
    Fill(holder, 2, 20, 52, 50, 5, { .2, .6, .3 }, .35)
    Fill(holder, 3, 130, 52, 50, 5, { .7, .2, .2 }, .35)
    Fill(holder, 4, 70, 66, 60, 5, LINE, .25)
    Icon(holder, "eye", "Interface\\Icons\\Spell_Shadow_DetectInvisibility", 88, 12, 24):SetAlpha(.7)
    return 200, 80
end
-- Planner: the weekly list (boxes and lines).
function DRAW.planningTools(holder)
    Fill(holder, 1, 30, 0, 140, 92, PANEL, .95)
    Text(holder, "title", "This week", 38, 6, T.colors.text)
    for row = 1, 4 do
        local y = 18 + row * 14
        Fill(holder, 1 + row * 3, 38, y, 7, 7, row < 3 and ACCENT or MUTED, row < 3 and 1 or .5)
        Fill(holder, 2 + row * 3, 52, y + 2, 70, 3, MUTED, .7)
        Fill(holder, 3 + row * 3, 136, y + 2, 22, 3, { .82, .69, .44 }, .8)
    end
    return 200, 92
end
local function Portrait(holder, x, y, size)
    local portrait = holder.portrait or holder:CreateTexture(nil, "ARTWORK")
    holder.portrait = portrait
    portrait:ClearAllPoints()
    portrait:SetPoint("TOPLEFT", x, -y)
    portrait:SetSize(size, size)
    SetPortraitTexture(portrait, "player")
end
-- Character: the player's portrait between the equipped items of both columns.
local LEFT_SLOTS, RIGHT_SLOTS = { 1, 3, 5, 9 }, { 10, 6, 7, 8 }
function DRAW.characterPanel(holder)
    Fill(holder, 1, 50, 0, 100, 92, PANEL, .95)
    Portrait(holder, 78, 22, 44)
    for index, slot in ipairs(LEFT_SLOTS) do
        Icon(holder, "left" .. index, GetInventoryItemTexture("player", slot) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot",
            56, 4 + (index - 1) * 22, 18)
    end
    for index, slot in ipairs(RIGHT_SLOTS) do
        Icon(holder, "right" .. index, GetInventoryItemTexture("player", slot) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot",
            126, 4 + (index - 1) * 22, 18)
    end
    return 200, 92
end
-- AFK screen: its dark screen in small, the portrait for its turning model (a model per card costs a model load on
-- every open), its gold headings and the first equipped items.
local GOLD = { .82, .69, .44 }
function DRAW.afkScreen(holder)
    Fill(holder, 1, 0, 0, 240, 80, { .004, .008, .014 }, .95)
    Fill(holder, 2, 8, 20, 70, 1, GOLD, .72)
    local columnWidth = 86
    Fill(holder, 3, 146, 20, columnWidth, 1, GOLD, .72)
    Text(holder, "name", "", 8, 6, T.colors.text):SetText(UnitName("player") or "")
    Text(holder, "afk", "AFK", 146, 4, T.colors.text)
    Text(holder, "away", "AWAY FROM KEYBOARD", 146, 24, GOLD, columnWidth)
    Portrait(holder, 98, 18, 44)
    for index, slot in ipairs(LEFT_SLOTS) do
        Icon(holder, "slot" .. index, GetInventoryItemTexture("player", slot) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot",
            8 + (index - 1) * 18, 30, 14)
    end
    return 240, 80
end

-- False while id's painter waits for the QualityOfLife add-on: Draw leaves it out, Load loads the add-on (the tab
-- does that in a later frame, after its first paint).
function Pictures.Ready(id) return not RUNTIME[id] or S[EXPORTS[id]] ~= nil end
function Pictures.Load(id) return K.Runtime(ADDON, EXPORTS[id]) end

-- The display's picture in frame at its natural size: the region it is drawn in and that size; nil while its painter
-- is not loaded or its sample hides (a Loot notice whose filter lets no sample through, a hidden Flight timer).
function Pictures.Draw(id, frame)
    if STILLS[id] then return Still(id, frame) end
    if RUNTIME[id] then
        if not S[EXPORTS[id]] then return nil end
        local holder = Holder(frame, "overviewRuntime")
        local host, width, height, dx, dy = RUNTIME[id](holder)
        if not host:IsShown() then
            holder:Hide()
            return nil
        end
        holder:SetSize(math.max(1, width or 1), math.max(1, height or 1))
        host:ClearAllPoints()
        host:SetPoint("CENTER", holder, "CENTER", dx or 0, dy or 0)
        return holder, width, height
    end
    if DRAW[id] then
        local holder = Holder(frame, "overviewDrawing")
        local width, height = DRAW[id](holder)
        holder:SetSize(width, height)
        return holder, width, height
    end
end
