local _, P = ...
local NS, S = P.NS, P.Suite
local Sources = P.DataTextSources
local NO_VALUE = P.NO_VALUE

-- Clicks, mouse wheel and tooltips for additional DataText sources.
-- Ordinary place buttons let bars move and resize in combat. Protected clicks run
-- on secure buttons that the Suite lays out only outside combat.
--   * Hearthstone and Specialization places borrow one secure overlay while
--     the pointer rests on them out of combat. It lives in UIParent above the
--     place, never inside a bar, and runs its SecureActionButtonTemplate click
--     (item, toy or a click on Blizzard's talent micro button); the Suite only
--     adds PreClick and PostClick.
--   * Durability, Coordinates, Zone, Currency, Crests, Friends and Guild use
--     the overlay to click S.PanelButton. Without a button they use S.TogglePanel
--     (Standard.Click for built-in places).
--   * The Gold, Session, Today and Bags places run the macro that opens every
--     bag through Blizzard's bag buttons (S.OpenBagsMacro).
--   * Under WoW Forever's Gamepad UI (S.GamepadUI) the bag places click the
--     backpack button, and the Date, Time and Professions places borrow the
--     overlay as well (Sources.gamepadPanelSources): no window opens from the
--     Suite's own code there, and a place without its button opens nothing.
--   * Dungeon portals and the micro menu open a popup of secure rows.
-- PLAYER_REGEN_DISABLED releases the out-of-combat overlays and popup.
-- CombatMenu.lua prepares a separate, detached micro menu for lockdown.
local Actions = {}
P.DataTextActions = Actions

local OVERLAY_KINDS = { hearth = true, specialization = true, currency = true, crests = true, specLoot = true }
-- Places whose window a Blizzard button opens (S.PanelButton): built-in
-- sources by source, additional ones by kind.
local PANEL_SOURCES = Sources.panelSources
local PANEL_KINDS = { currency = "currency", crests = "currency", friends = "friends", guild = "guild" }
local GAMEPAD_SOURCES, GAMEPAD_KINDS = Sources.gamepadPanelSources, Sources.gamepadPanelKinds
local SPEC_BUTTON = NS.Client.isForever and "TalentMicroButton" or "PlayerSpellsMicroButton"
local ROW_LIMIT = 100
local POPUP_COLUMN_WIDTH = 236
local POPUP_ROW_WIDTH = POPUP_COLUMN_WIDTH - 4
local overlay, popup

local function Locked()
    return NS.IsCombatLocked()
end

------------------------------------------------------------------ secure overlay
-- The window a place opens through a Blizzard button (S.PanelButton), or nil.
local function PanelOf(button)
    local binding, gamepad = button.extra, S.GamepadUI()
    if binding then return PANEL_KINDS[binding.kind] or gamepad and GAMEPAD_KINDS[binding.kind] or nil end
    return PANEL_SOURCES[button.source] or gamepad and GAMEPAD_SOURCES[button.source] or nil
end

-- The left-button action of a place: type, item, toy and click target.
local function SecureAction(button)
    local binding, panel = button.extra, PanelOf(button)
    if panel then
        if panel == "bags" and not S.GamepadUI() then return "macro" end
        local target = S.PanelButton(panel)
        if target then return "click", nil, nil, target end
        return nil
    end
    if not binding then return nil end
    if binding.kind == "hearth" then
        local item = binding.hearth
        if not item then return nil end
        if item.toy then return "toy", nil, item.id end
        return "item", "item:" .. item.id
    end
    local native = _G[SPEC_BUTTON]
    if native then return "click", nil, nil, native end
end

local function OverlayEnter(self)
    if self.owner then Actions.enter(self.owner) end
end

local function OverlayLeave(self)
    local owner = self.owner
    Actions.Detach()
    if owner then Actions.leave(owner) end
end

-- Which bag buttons open the bags depends on the moment of the click.
local function OverlayPreClick(self)
    if self:GetAttribute("type1") == "macro" and not Locked() then self:SetAttribute("macrotext", S.OpenBagsMacro()) end
end

-- The next random Hearthstone variant after a use. On WoW Forever a
-- right-click on the bags also lists the cheapest items; that list needs the
-- backpack the click just opened.
local function OverlayPostClick(self, mouse)
    local owner = self.owner
    if not owner then return end
    if owner.extra then
        if owner.extra.kind == "hearth" then Sources.PrepareHearths() end
    elseif mouse == "RightButton" and owner.source == "bags" and NS.Client.isForever and not S.GamepadUI() then
        local cheapest = S.instances.cheapestItem
        if cheapest and cheapest.active and not NS.InCombat() then cheapest:OpenCandidates() end
    end
end

local function Overlay()
    if overlay then return overlay end
    overlay = S.CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    overlay:RegisterForClicks("AnyUp")
    overlay:SetAttribute("useOnKeyDown", false)
    overlay:SetScript("OnEnter", OverlayEnter)
    overlay:SetScript("OnLeave", OverlayLeave)
    overlay:SetScript("PreClick", OverlayPreClick)
    overlay:SetScript("PostClick", OverlayPostClick)
    overlay:Hide()
    RegisterStateDriver(overlay, "visibility", "[combat] hide")
    Actions.overlay = overlay
    return overlay
end

local function Overlaid(button)
    local binding = button.extra
    return binding ~= nil and OVERLAY_KINDS[binding.kind] == true or PanelOf(button) ~= nil
end

-- Puts the secure overlay over a Hearthstone, Specialization or window
-- place; force writes the action again for the place that already has it.
function Actions.Attach(button, force)
    if Locked() or S.editMode or not Overlaid(button) then return false end
    if not force and overlay and overlay.owner == button and overlay:IsShown() then return true end
    local kind, item, toy, target = SecureAction(button)
    if not kind then return false end
    local frame = Overlay()
    frame.owner = button
    frame:SetAttribute("type1", kind)
    frame:SetAttribute("item1", item)
    frame:SetAttribute("toy1", toy)
    frame:SetAttribute("clickbutton1", target)
    -- Every mouse button of a window place opens its window, as Blizzard's
    -- buttons do (their OnClick ignores the button); the unsuffixed
    -- attributes cover the others.
    frame:SetAttribute("type", (target or kind == "macro") and kind or nil)
    frame:SetAttribute("clickbutton", target)
    frame:SetFrameStrata(button:GetFrameStrata())
    frame:SetFrameLevel(button:GetFrameLevel() + 5)
    frame:ClearAllPoints()
    frame:SetAllPoints(button)
    frame:Show()
    return true
end

-- In combat only the bookkeeping changes; the overlay is hidden already and
-- its points are released after combat (Actions.Resume).
function Actions.Detach()
    if not overlay then return end
    overlay.owner = nil
    if Locked() then return end
    overlay:Hide()
    overlay:ClearAllPoints()
end

function Actions.Owner()
    return overlay and overlay.owner
end

-- Whether the overlay over this place now holds the pointer.
function Actions.Covers(button)
    return overlay ~= nil and overlay.owner == button and overlay:IsShown() and overlay:IsMouseOver()
end

-- Settings or a new Hearthstone choice changed the attached place.
function Actions.Refresh()
    local button = overlay and overlay.owner
    if not button or Locked() then return end
    if not button:IsVisible() or not Actions.Attach(button, true) then Actions.Detach() end
end

------------------------------------------------------------------ secure popup
local function PlayMenuSound(open)
    PlaySound(open and SOUNDKIT.IG_MAINMENU_OPEN or SOUNDKIT.IG_MAINMENU_QUIT)
end

local function ClosePopup(silent)
    if not popup or Locked() then return end
    local binding = popup.owner and popup.owner.extra
    local sound = not silent and binding and binding.menuSound and popup:IsShown()
    popup.owner = nil
    popup:Hide()
    popup:ClearAllPoints()
    if sound then PlayMenuSound(false) end
end
Actions.ClosePopup = ClosePopup

-- Leaving the popup, one of its rows or its place closes it once the pointer
-- rests on none of them: rows and the gaps between them belong to the popup.
-- The place of a faded bar takes no pointer and does not count.
local function CheckLeave()
    if not popup or not popup:IsShown() or Locked() then return end
    local owner = popup.owner
    if popup:IsMouseOver() or owner and owner.bar.mouseEnabled ~= false and owner:IsMouseOver() then return end
    ClosePopup()
end

-- Each leave restarts the short wait (ctx:After moves the deadline).
local function WatchLeave()
    P.DataTexts.context:After(.15, CheckLeave)
end

-- A used entry closes the popup (out of combat, right after its action). A
-- plain row (the game menu, S.MicroMenuEntries) has no secure action: its
-- own action runs here, after the popup closed.
local function RowPostClick(row)
    local action = row.action
    ClosePopup(action ~= nil)
    if action and not NS.InCombat() then action() end
end

-- The open list: fill(row, index) sets up entry index of popupEntries; the
-- popupSlots rows show the entries after popupOffset. The mouse wheel moves
-- a list longer than its rows by one entry, out of combat (the rows are
-- secure): the rows stay in place and take the entries now in view.
local fillPopup, popupEntries, popupSlots, popupOffset = nil, 0, 0, 0
local function PopupWheel(_, delta)
    if Locked() then return end
    local offset = math.max(0, math.min(popupEntries - popupSlots, popupOffset - (delta > 0 and 1 or -1)))
    if offset == popupOffset then return end
    popupOffset = offset
    for i = 1, popupSlots do fillPopup(popup.rows[i], offset + i) end
end

local function CreatePopup(template)
    local frame = S.CreateFrame("Frame", nil, UIParent, template)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame.rows = {}
    frame.fill = S.CreateTexture(frame, nil, "BACKGROUND")
    frame.fill:SetAllPoints(frame)
    frame.fill:SetColorTexture(.04, .05, .07, .97)
    frame:Hide()
    return frame
end

local function Popup()
    if popup then return popup end
    popup = CreatePopup()
    popup:SetScript("OnLeave", WatchLeave)
    popup:SetScript("OnMouseWheel", PopupWheel)
    RegisterStateDriver(popup, "visibility", "[combat] hide")
    Actions.popup = popup
    return popup
end

-- The portal and travel rows mark the row under the pointer: with the Suite
-- skin's hover colour and style while the skin is on (as its own buttons:
-- outline, soft or solid fill, or off; intensity scales it), else a soft
-- light fill. The marks sit on the HIGHLIGHT layer, so the client shows them
-- without a script on the secure rows. The look is read once per opened
-- popup and a row repaints only when it changed.
local NO_HOVER = { color = { 0, 0, 0, 0 } }
local PLAIN_HOVER = { color = { 1, 1, 1, .1 } }
local EDGES = { { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
    { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }
local skinHover = { color = {} }
local function PopupSkin()
    local skin = P.DataTexts.context:Skin()
    return skin and skin:IsEnabled() and skin or nil
end

local function HoverLook(skin)
    if not skin then return PLAIN_HOVER end
    local style = skin:GetAppearance("hoverStyle")
    local intensity = skin:GetAppearance("hoverIntensity")
    local r, g, b, a = skin:GetColor("hover")
    if not (S.Finite(r) and S.Finite(g) and S.Finite(b)) then return PLAIN_HOVER end
    a = (S.Finite(a) and a or 1) * (S.Finite(intensity) and intensity or 1)
        * (style == "softFill" and .28 or style == "off" and 0 or 1)
    local color, outline = skinHover.color, style == "outline" or style == nil
    if color[1] ~= r or color[2] ~= g or color[3] ~= b or color[4] ~= a or skinHover.outline ~= outline then
        skinHover = { color = { r, g, b, a }, outline = outline }
    end
    return skinHover
end

local function PaintHover(row, look)
    if row.hoverLook == look then return end
    row.hoverLook = look
    local r, g, b, a = look.color[1], look.color[2], look.color[3], look.color[4]
    row.hoverFill:SetColorTexture(r, g, b, look.outline and 0 or a)
    for _, edge in ipairs(row.hoverEdges) do edge:SetColorTexture(r, g, b, look.outline and a or 0) end
end

local function Row(frame, index, width)
    local row = frame.rows[index]
    if row then
        if row.popupWidth ~= width then
            row.popupWidth = width
            row:SetWidth(width)
            if row.centered == false then row.label:SetWidth(math.max(1, width - 28)) end
        end
        return row
    end
    row = S.CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
    row.popupWidth = width
    row:RegisterForClicks("AnyUp")
    row:SetAttribute("useOnKeyDown", false)
    row:SetScript("OnLeave", WatchLeave)
    row:SetScript("PostClick", RowPostClick)
    if width then row:SetWidth(width) end
    row:SetHeight(24)
    row.icon = S.PrepareIconTexture(S.CreateTexture(row, nil, "ARTWORK"), true)
    row.icon:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.icon:SetSize(22, 22)
    row.label = S.CreateFontString(row, nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetWordWrap(false)
    row.cooldown = S.CreateFrame("Cooldown", nil, row, "CooldownFrameTemplate")
    row.cooldown:SetAllPoints(row.icon)
    row.hoverFill = S.CreateTexture(row, nil, "HIGHLIGHT")
    row.hoverFill:SetAllPoints(row)
    row.hoverEdges = {}
    for i, edge in ipairs(EDGES) do
        local texture = S.CreateTexture(row, nil, "HIGHLIGHT")
        texture:SetPoint(edge[1], row, edge[1])
        texture:SetPoint(edge[2], row, edge[2])
        if edge[3] then texture:SetHeight(1) else texture:SetWidth(1) end
        row.hoverEdges[i] = texture
    end
    frame.rows[index] = row
    return row
end

local function PlaceRowLabel(row, centered)
    if row.centered == centered then return end
    row.centered = centered
    row.label:ClearAllPoints()
    if centered then
        row.label:SetWidth(0)
        row.label:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.label:SetJustifyH("CENTER")
    else
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.label:SetWidth(math.max(1, row.popupWidth - 28))
        row.label:SetJustifyH("LEFT")
    end
end

-- Whether the popup opens below the place (more room there than above it,
-- as on a bar docked to the top of the screen) and the height it has there,
-- in UIParent units.
local function PopupSide(button)
    local top, bottom = button:GetTop(), button:GetBottom()
    local screen = UIParent:GetHeight()
    if not S.Finite(top) or not S.Finite(bottom) then return false, screen end
    local scale = button:GetEffectiveScale() / UIParent:GetEffectiveScale()
    top, bottom = top * scale, bottom * scale
    if bottom > screen - top then return true, bottom end
    return false, screen - top
end

-- Opens the popup above or below a place; entries that do not fit one
-- column there wrap into further columns, as many as the screen is wide.
-- A list those columns cannot hold there takes the screen's height (the
-- clamp moves the popup over its place); entries beyond its rows scroll
-- into them with the mouse wheel. fill(row, index) sets up each entry;
-- hover marks the row under the pointer (HoverLook). A supplied panel uses
-- a single column across its full width.
local function OpenPopup(button, count, fill, hover, panel)
    if Locked() then return end
    count = math.min(count, ROW_LIMIT)
    if count == 0 then
        ClosePopup()
        return
    end
    local frame = Popup()
    frame.owner = button
    frame.fill:SetColorTexture(.04, .05, .07, .97)
    if frame.border then for _, edge in ipairs(frame.border) do edge:Hide() end end
    local anchor = panel or button
    local below, room = PopupSide(anchor)
    local perColumn = math.max(1, math.min(count, math.floor((room - 11) / 26)))
    local panelWidth = panel and panel:GetWidth() * panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local columns = panel and 1 or math.max(1, math.floor((UIParent:GetWidth() - 4) / POPUP_COLUMN_WIDTH))
    local slots = count
    if count > columns * perColumn then
        local tallest = math.max(1, math.floor((UIParent:GetHeight() - 8) / 26))
        perColumn = math.max(perColumn, math.min(tallest, math.ceil(count / columns)))
        slots = math.min(count, columns * perColumn)
    end
    fillPopup, popupEntries, popupSlots, popupOffset = fill, count, slots, 0
    frame:ClearAllPoints()
    if below then
        frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    else
        frame:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 3)
    end
    local width = panelWidth or 4 + math.ceil(slots / perColumn) * POPUP_COLUMN_WIDTH
    local rowWidth = panelWidth and math.max(1, panelWidth - 8) or POPUP_ROW_WIDTH
    frame:SetSize(width, perColumn * 26 + 8)
    local look = hover and HoverLook(PopupSkin()) or NO_HOVER
    for i = 1, slots do
        local row = Row(frame, i, rowWidth)
        local column, line = math.floor((i - 1) / perColumn), (i - 1) % perColumn
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", 4 + column * POPUP_COLUMN_WIDTH, -4 - line * 26)
        fill(row, i)
        PaintHover(row, look)
        row:Show()
    end
    for i = slots + 1, #frame.rows do frame.rows[i]:Hide() end
    -- Only a list longer than its rows takes the wheel; otherwise the wheel
    -- stays with the camera.
    frame:EnableMouseWheel(slots < count)
    frame:Show()
    return frame
end

local portals
local function FillPortal(row, index)
    local spell = portals[index]
    row:SetAttribute("type", "spell")
    row:SetAttribute("spell", spell.id)
    row:SetAttribute("clickbutton", nil)
    row:SetAttribute("item", nil)
    row:SetAttribute("toy", nil)
    row.action = nil
    -- A micro menu row may have shown a disabled micro button before.
    row:SetEnabled(true)
    row.icon:SetTexture(spell.icon)
    PlaceRowLabel(row, false)
    row.label:SetFontObject(GameFontHighlightSmall)
    row.label:SetText(spell.name)
    row.label:SetTextColor(1, 1, 1)
    local duration = C_Spell.GetSpellCooldownDuration(spell.id)
    if duration then row.cooldown:SetCooldownFromDurationObject(duration) else row.cooldown:Clear() end
end

function Actions.PortalMenu(button)
    if Locked() or not NS.Client.modernEquipment then return end
    -- LearnedDungeonPortals belongs to the optional QualityOfLife addon.
    if not S.LearnedDungeonPortals then C_AddOns.LoadAddOn("MSUF_Suite_QualityOfLife") end
    if not S.LearnedDungeonPortals then return end
    portals = S.LearnedDungeonPortals()
    OpenPopup(button, #portals, FillPortal, true)
end

local travelHearths
local function FillTravel(row, index)
    local item = travelHearths[index]
    if not item then
        FillPortal(row, index - #travelHearths)
        return
    end
    row:SetAttribute("type", item.toy and "toy" or "item")
    row:SetAttribute("item", not item.toy and "item:" .. item.id or nil)
    row:SetAttribute("toy", item.toy and item.id or nil)
    row:SetAttribute("spell", nil)
    row:SetAttribute("clickbutton", nil)
    row.action = nil
    row:SetEnabled(true)
    local name, _, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(item.id)
    PlaceRowLabel(row, false)
    row.label:SetFontObject(GameFontHighlightSmall)
    row.label:SetText(S.PublicText(name) or S.Text("Hearthstone"))
    row.label:SetTextColor(1, 1, 1)
    row.icon:SetTexture(S.Finite(icon) and icon or 134414)
    local start, duration = C_Item.GetItemCooldown(item.id)
    if S.Finite(start) and S.Finite(duration) then row.cooldown:SetCooldown(start, duration) else row.cooldown:Clear() end
end

function Actions.TravelMenu(button)
    if Locked() then return end
    travelHearths, portals = Sources.OwnedHearths(), {}
    if NS.Client.modernEquipment then
        if not S.LearnedDungeonPortals then C_AddOns.LoadAddOn("MSUF_Suite_QualityOfLife") end
        if S.LearnedDungeonPortals then portals = S.LearnedDungeonPortals() end
    end
    OpenPopup(button, #travelHearths + #portals, FillTravel, true)
end

local function MicroMenuPanel(button)
    local bar = button.bar
    if bar.vertical then return nil end
    for _, slot in ipairs(bar.slots) do
        if slot ~= button and slot.source then return nil end
    end
    return bar.frame
end

local micro = {}
local function FillMicro(row, index)
    local entry = micro[index]
    row:SetAttribute("type", entry.button and "click" or nil)
    row:SetAttribute("clickbutton", entry.button)
    row:SetAttribute("spell", nil)
    row:SetAttribute("item", nil)
    row:SetAttribute("toy", nil)
    row.action = entry.action
    row:SetEnabled(entry.enabled and not (row.combatMicro and entry.action))
    row.icon:SetTexture(nil)
    row.cooldown:Clear()
    PlaceRowLabel(row, true)
    row.label:SetText(entry.label)
    row.entryEnabled = entry.enabled
end

local function MicroBorder(frame)
    if frame.border then return frame.border end
    local border = {}
    for i, edge in ipairs(EDGES) do
        local texture = S.CreateTexture(frame, nil, "BORDER")
        texture:SetPoint(edge[1], frame, edge[1])
        texture:SetPoint(edge[2], frame, edge[2])
        if edge[3] then texture:SetHeight(1) else texture:SetWidth(1) end
        border[i] = texture
    end
    frame.border = border
    return border
end

local function PaintMicroRow(row, skin, look)
    local enabled = row.entryEnabled and not (row.action and (row.combatMicro or NS.InCombat()))
    if skin then
        row.label:SetTextColor(skin:GetColor(enabled and "text" or "muted"))
        S.SetStyledFont(row.label, skin:GetFont(), 11, "", 1, false)
    else
        local shade = enabled and 1 or .5
        row.label:SetFontObject(GameFontHighlightSmall)
        row.label:SetTextColor(shade, shade, shade)
    end
    PaintHover(row, look)
end

local function PaintMicro(frame, skin)
    if skin and not skin:IsEnabled() then skin = nil end
    local look = HoverLook(skin)
    if skin then
        local r, g, b, a = skin:GetColor("popup")
        frame.fill:SetColorTexture(r, g, b, (a or 1) * (skin:GetAppearance("shellOpacity") or 1))
        local br, bg, bb, ba = skin:GetColor("border")
        local alpha = (ba or 1) * (skin:GetAppearance("borderOpacity") or 1)
        for _, edge in ipairs(frame.border) do
            edge:SetColorTexture(br, bg, bb, alpha)
            edge:Show()
        end
    else
        frame.fill:SetColorTexture(.04, .05, .07, .97)
        for _, edge in ipairs(frame.border) do edge:Hide() end
    end
    frame.microSkin, frame.microHover = skin, look
    for _, row in ipairs(frame.rows) do
        if row:IsShown() then PaintMicroRow(row, skin, look) end
    end
end

local function FillStyledMicro(row, index)
    FillMicro(row, index)
    local frame = row:GetParent()
    PaintMicroRow(row, frame.microSkin, frame.microHover or PLAIN_HOVER)
end

Actions.MicroMenuPanel = MicroMenuPanel

-- The Suite's micro menu (S.MicroMenuEntries, the same entries as the
-- Minimap's middle-click flyout), clicked by the secure rows, plus the plain
-- game menu row.
function Actions.MicroMenu(button)
    if NS.InCombat() then return end
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    local sound = button.extra.menuSound
    local owner = sound and popup and popup:IsShown() and popup.owner
    local wasMicroMenu = owner and owner.extra and owner.extra.kind == "microMenu"
    local frame = OpenPopup(button, S.MicroMenuEntries(micro, true), FillStyledMicro, false, MicroMenuPanel(button))
    if frame then
        MicroBorder(frame)
        PaintMicro(frame, PopupSkin())
        if sound and not wasMicroMenu then PlayMenuSound(true) end
    end
end

local MICRO_COLORS = { "popup", "border", "text", "muted" }

local function CombatLookChanged(frame, skin)
    local look = frame.combatLook
    local dirty = not frame.microPrepared or frame.microSkin ~= skin or look.fontRevision ~= S.FontRevision
    look.fontRevision = S.FontRevision
    if not skin then return dirty end
    local hover, font = HoverLook(skin), skin:GetFont()
    local shell, border = skin:GetAppearance("shellOpacity"), skin:GetAppearance("borderOpacity")
    if look.hover ~= hover or look.font ~= font or look.shell ~= shell or look.border ~= border then
        look.hover, look.font, look.shell, look.border = hover, font, shell, border
        dirty = true
    end
    for i, token in ipairs(MICRO_COLORS) do
        local index = 4 * (i - 1)
        local r, g, b, a = skin:GetColor(token)
        if look[index + 1] ~= r or look[index + 2] ~= g or look[index + 3] ~= b or look[index + 4] ~= a then
            look[index + 1], look[index + 2], look[index + 3], look[index + 4] = r, g, b, a
            dirty = true
        end
    end
    return dirty
end

local function CombatMenuSound(frame, open)
    -- Ancestor visibility changes do not open or dismiss the popup.
    if open == frame.soundOpen or not open and frame:IsShown() then return end
    frame.soundOpen = open
    local launcher = Actions.combatMicroLaunchers[frame:GetAttribute("launcherID")]
    if launcher and launcher.menuSound then PlayMenuSound(open) end
end

local CLOSE_MICRO = [[ control:UnregisterAutoHide(); control:Hide() ]]
function Actions.PrepareCombatMicro()
    local count = S.MicroMenuEntries(micro, true)
    if count == 0 then return end
    local frame = Actions.combatMicroPopup
    if not frame then
        frame = CreatePopup("SecureHandlerBaseTemplate")
        Actions.combatMicroPopup = frame
        frame:SetScript("OnShow", function(self) CombatMenuSound(self, true) end)
        frame:SetScript("OnHide", function(self) CombatMenuSound(self, false) end)
        MicroBorder(frame)
        frame.combatLook = {}
    end
    local skin = PopupSkin()
    local styleDirty = CombatLookChanged(frame, skin)
    local height = math.min(26, math.max(1, math.floor((UIParent:GetHeight() - 8) / count)))
    frame:Hide()
    frame.soundOpen = false
    local countChanged, heightChanged = frame.microCount ~= count, frame.microRowHeight ~= height
    if countChanged or heightChanged then frame:SetHeight(count * height + 8) end
    for i = 1, count do
        local row = Row(frame, i)
        if not row.combatMicro then
            row.combatMicro = true
            row:SetScript("OnLeave", nil)
            row:SetScript("PostClick", nil)
            SecureHandlerWrapScript(row, "OnClick", frame, "return nil, true", CLOSE_MICRO)
        end
        if heightChanged or not row.microLaidOut then
            row:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4 - (i - 1) * height)
            row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4 - (i - 1) * height)
            row:SetHeight(math.max(1, height - 1))
            row.microLaidOut = true
        end
        local entry = micro[i]
        if row.microButton ~= entry.button or row.action ~= entry.action or row.entryEnabled ~= entry.enabled
            or row.microLabel ~= entry.label then
            FillMicro(row, i)
            row.microButton, row.microLabel = entry.button, entry.label
            styleDirty = true
        end
        row:Show()
    end
    for i = count + 1, #frame.rows do frame.rows[i]:Hide() end
    if styleDirty or countChanged then PaintMicro(frame, skin) end
    frame.microPrepared = true
    frame.microCount, frame.microRowHeight = count, height
    return frame
end

------------------------------------------------------------------ combat
-- PLAYER_REGEN_DISABLED, before lockdown starts: release every secure frame.
function Actions.Release()
    Actions.Detach()
    ClosePopup()
end

-- PLAYER_REGEN_ENABLED: drop points kept by a late release and offer the
-- overlay again to the place the pointer rests on.
function Actions.Resume()
    if overlay and not overlay.owner then overlay:ClearAllPoints() end
    local button = Actions.hovered
    if button and button:IsVisible() and button:IsMouseOver() then Actions.Attach(button) end
end

------------------------------------------------------------------ interactions
function Actions.Wheel(button, delta)
    local binding = button.extra
    if not binding or binding.kind ~= "audio" then return end
    local key = Sources.AUDIO[S.Config("dataTexts").audioChannel or 1]
    local value = tonumber(C_CVar.GetCVar(key))
    if S.Finite(value) then C_CVar.SetCVar(key, math.max(0, math.min(1, value + delta * .05))) end
end

-- Broker plugins and the volume react at any time; places that open
-- Blizzard windows or secure popups wait until combat ends.
function Actions.Click(button, mouse)
    local binding = button.extra
    local kind = binding.kind
    if kind == "broker" then
        local object = Sources.BrokerObject(binding)
        if object and type(object.OnClick) == "function" then S.Dispatch(NS.Finish, object.OnClick, button, mouse) end
    elseif kind == "audio" then
        Actions.Wheel(button, mouse == "RightButton" and -1 or 1)
    elseif Locked() then
        return
    elseif OVERLAY_KINDS[kind] or PanelOf(button) then
        -- The overlay performs this click; a click that reaches the place
        -- found it detached, so attach it for the next one. A window place
        -- without Blizzard's button opens its window right away (not under
        -- the Gamepad UI: S.TogglePanel).
        if not Actions.Attach(button) and PANEL_KINDS[kind] then S.TogglePanel(PANEL_KINDS[kind]) end
    elseif kind == "vault" then
        if NS.WeeklyRewards.Available() then WeeklyRewards_ShowUI() end
    elseif kind == "professions" then
        ToggleProfessionsBook()
    elseif kind == "portals" then
        Actions.PortalMenu(button)
    elseif kind == "microMenu" then
        if mouse == "LeftButton" and popup and popup.owner == button and popup:IsShown() then
            ClosePopup()
        else
            Actions.MicroMenu(button)
        end
    elseif kind == "travel" then
        Actions.TravelMenu(button)
    else
        Sources.Click(kind, button, mouse)
    end
end

-- An OnTooltipShow plugin fills the Suite's tooltip below the source name
-- and the place's text. A plugin with its own OnEnter draws its own tooltip;
-- the Suite adds none beside it.
local function BrokerTooltip(button, binding, title)
    local object = Sources.BrokerObject(binding)
    if object and type(object.OnTooltipShow) == "function" then
        GameTooltip:SetOwner(button, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(title, 1, .82, .36)
        GameTooltip:AddLine(button.text or NO_VALUE, 1, 1, 1)
        S.Dispatch(NS.Finish, object.OnTooltipShow, GameTooltip)
        GameTooltip:Show()
        return true
    end
    if object and type(object.OnEnter) == "function" then
        S.Dispatch(NS.Finish, object.OnEnter, button)
        return true
    end
end

local function CrestLines(config)
    local selected = config.crestMode == NS.DataTextCrestMode.SELECTED
    GameTooltip:AddLine(selected and S.Text("Selected crest currencies") or S.Text("Seasonal upgrade resources observed this login"), 1, 1, 1)
    if not selected and Sources.seasonItem then GameTooltip:AddLine(Sources.seasonItem, .7, .7, .7) end
    for _, cost in ipairs(Sources.CrestTooltipCosts()) do
        if cost.name then
            GameTooltip:AddDoubleLine(cost.order .. ": " .. cost.name, S.Text("%d available"):format(cost.quantity), 1, .82, .36, 1, 1, 1)
            if cost.cap then
                GameTooltip:AddDoubleLine("  " .. S.Text("Earned / season cap"), cost.earned .. " / " .. cost.cap, .8, .8, .8, 1, 1, 1)
            end
        end
    end
end

-- The whole tooltip of an additional source; title is its source name.
function Actions.Tooltip(button, title, redraw)
    local binding = button.extra
    local kind = binding.kind
    if kind == "microMenu" and popup and popup.owner == button and popup:IsShown() then return end
    if kind == "portals" or kind == "travel" then
        if kind == "travel" then Actions.TravelMenu(button) else Actions.PortalMenu(button) end
        return
    end
    if kind == "broker" and BrokerTooltip(button, binding, title) then return end
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    if kind == "currency" and binding.currency > 0 then
        GameTooltip:SetCurrencyByID(binding.currency)
    elseif kind == "hearth" and binding.hearth then
        GameTooltip:SetItemByID(binding.hearth.id)
    else
        GameTooltip:ClearLines()
        GameTooltip:AddLine(title, 1, .82, .36)
        if kind ~= "crests" or #binding.icons == 0 then GameTooltip:AddLine(button.text or NO_VALUE, 1, 1, 1) end
        if kind == "vault" then
            P.VaultDataText.Tooltip(button)
        elseif kind == "supplies" then
            P.SuppliesDataText.Tooltip(GameTooltip)
        elseif kind == "crests" then
            CrestLines(S.Config("dataTexts"))
        elseif kind ~= "audio" then
            -- A provider's own detail lines (Social.lua, Stats.lua).
            Sources.AddLines(kind, GameTooltip, button, redraw)
        end
    end
    P.DataTextClickHint(GameTooltip, button)
    GameTooltip:Show()
end

function Actions.Leave(button)
    local binding = button.extra
    if not binding then return end
    if binding.kind == "vault" then P.VaultDataText.Leave(button) end
    if binding.kind == "broker" then
        local object = Sources.BrokerObject(binding)
        if object and type(object.OnLeave) == "function" then S.Dispatch(NS.Finish, object.OnLeave, button) end
    end
    if popup and popup.owner == button then WatchLeave() end
end

function Actions.GoldTooltip(tooltip)
    local config = S.Config("dataTexts")
    if not config.showTokenPrice or not NS.Client.modernEquipment then return end
    local price = C_WowTokenPublic.GetCurrentMarketPrice()
    if S.Finite(price) then tooltip:AddDoubleLine(S.Text("WoW Token"), S.MoneyText(price)) end
end

function Actions.Disable()
    P.DataTexts.context:Cancel(CheckLeave)
    Actions.hovered = nil
    Actions.Detach()
    ClosePopup()
end
