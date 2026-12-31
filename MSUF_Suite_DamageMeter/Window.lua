local _, P = ...
local NS, S = P.NS, P.Suite
-- Unprotected UIParent children can repaint in combat. Save geometry only outside combat.
-- Use Edit Mode's BOTTOMRIGHT offsets from UIParent.
local D = P.DamageMeter
local M = D.M
local Public, Finite, IsSecret = S.Public, S.Finite, NS.IsSecret
local floor, max, min, format = math.floor, math.max, math.min, string.format
local GRIP = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
local ORDER = { "settings", "reset", "session", "type", "target" }
local EDGE = { TOP = { "TOPLEFT", "TOPRIGHT" }, BOTTOM = { "BOTTOMLEFT", "BOTTOMRIGHT" } }
local DARK_HEADER = NS.DamageMeterHeaderButtonStyle.DARK
local DARK_GLYPH = .82

local function HeaderButton(win, kind)
    local button = S.CreateFrame("Button", nil, win.header)
    button.win, button.kind = win, kind
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", D.HeaderButtonClick)
    button:SetScript("OnEnter", D.HeaderButtonEnter)
    button:SetScript("OnLeave", D.HeaderButtonLeave)
    button:SetScript("OnHide", NS.Safety.HideOwnedTooltip)
    local icon = S.CreateTexture(button, nil, "ARTWORK")
    button.icon = icon
    if kind == "settings" and D.Atlas(icon, "common-dropdown-a-button-settings-shadowless") then
        button.iconScale = 1
        icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    elseif kind == "reset" and D.Atlas(icon, "common-icon-undo") then
        button.iconScale = .8
        icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    elseif kind == "type" then
        -- Three bars of falling length: a small meter glyph from plain textures.
        icon:Hide()
        button.bars = {}
        for i = 1, 3 do button.bars[i] = S.CreateTexture(button, nil, "ARTWORK") end
    else
        icon:Hide()
        button.label = S.CreateFontString(button, nil, "OVERLAY")
        button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
        D.FontStyle(button.label, 11)
        if kind == "settings" then button.label:SetText("*")
        elseif kind == "reset" then button.label:SetText("R")
        elseif kind == "target" then button.label:SetText("T") end
    end
    return button
end

function D.NewWindow(parent, index)
    local win = { index = index, rows = {}, paintedRows = 0, offset = 0, count = 0, capacity = 0,
        bd = { offset = 0 }, dirty = true, buttons = {}, hover = false }
    local frame = S.CreateFrame("Frame", nil, parent)
    frame.win, win.frame = win, frame
    frame:Hide()
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetDontSavePosition(true)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", D.HoverEnter)
    frame:SetScript("OnLeave", D.HoverLeave)
    frame:SetScript("OnSizeChanged", D.WindowSized)
    win.bg = S.CreateTexture(frame, nil, "BACKGROUND")
    local header = S.CreateFrame("Button", nil, frame)
    header.win, win.header = win, header
    header:SetFrameLevel(frame:GetFrameLevel() + 3)
    header:RegisterForDrag("LeftButton")
    header:RegisterForClicks("RightButtonUp")
    for script, handler in pairs(D.headerScripts) do header:SetScript(script, handler) end
    win.headerBg = S.CreateTexture(header, nil, "BACKGROUND")
    win.headerBg:SetAllPoints(header)
    win.title = S.CreateFontString(header, nil, "OVERLAY")
    win.title:SetJustifyH("LEFT")
    win.title:SetWordWrap(false)
    D.FontStyle(win.title, 11, "header") -- A window that never showed gets title text too, which raises without a font.
    win.timer = S.CreateFontString(header, nil, "OVERLAY")
    win.timer:SetJustifyH("RIGHT")
    for _, kind in ipairs(ORDER) do win.buttons[kind] = HeaderButton(win, kind) end
    win.buttons.sessionToggle = HeaderButton(win, "sessionToggle")
    local body = S.CreateFrame("Frame", nil, frame)
    body.win, win.body = win, body
    body:SetFrameLevel(frame:GetFrameLevel() + 1)
    body:EnableMouse(true)
    body:EnableMouseWheel(true)
    for script, handler in pairs(D.bodyScripts) do body:SetScript(script, handler) end
    win.status = S.CreateFontString(body, nil, "OVERLAY")
    win.status:SetPoint("LEFT", body, "LEFT", 8, 0)
    win.status:SetPoint("RIGHT", body, "RIGHT", -8, 0)
    win.status:SetJustifyH("CENTER")
    -- Border strips live on their own frame above the header and the rows.
    -- They frame a box just outside the window (an anchor only, never drawn).
    local border = S.CreateFrame("Frame", nil, frame)
    border:SetAllPoints(frame)
    border:SetFrameLevel(frame:GetFrameLevel() + 10)
    win.border, win.edges = border, {}
    for i = 1, 4 do win.edges[i] = S.CreateTexture(border, nil, "OVERLAY") end
    win.borderBox = S.CreateTexture(border, nil, "OVERLAY")
    win.borderBox:Hide()
    local grip = S.CreateFrame("Button", nil, frame)
    grip.win, win.grip = win, grip
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(frame:GetFrameLevel() + 12)
    grip:SetNormalTexture(GRIP .. "Up")
    grip:SetHighlightTexture(GRIP .. "Highlight")
    grip:SetPushedTexture(GRIP .. "Down")
    for script, handler in pairs(D.gripScripts) do grip:SetScript(script, handler) end
    S.WindowGrip.Bind(grip)
    grip:Hide()
    return win
end

function D.EnsureWindow(index)
    local win = D.windows[index]
    if not win then
        win = D.NewWindow(UIParent, index)
        D.windows[index] = win
    end
    return win
end

-- SessionUpdated uses M.watchTypes[meter type][sessionID] to skip unrelated events.
-- Use 0 for Current and Overall. Rebuild when visibility, meter or pinned fight changes.
-- A missing entry loses updates. A stale one only adds a window walk (4,092 of 38,586 events changed a window).
function D.SyncWatch()
    local watch = M.watchTypes
    for _, sessions in pairs(watch) do
        for key in pairs(sessions) do sessions[key] = nil end
    end
    for i = 1, D.MAX do
        local win = D.windows[i]
        local kind = win and win.shown and not win.faded and win.meterType
        if kind then
            local sessions = watch[kind]
            if not sessions then
                sessions = {}
                watch[kind] = sessions
            end
            sessions[win.sessionID or 0] = true
            if win.damageTarget then
                local targets = watch[D.TYPE.EnemyDamageTaken]
                if not targets then targets = {} watch[D.TYPE.EnemyDamageTaken] = targets end
                targets[win.sessionID or 0] = true
            end
        end
    end
end

-- Runtime session state; historic session IDs are never saved.
function D.ApplySession(win, value, sessionID, duration, batched)
    D.ClearTarget(win)
    win.cfgSession, win.sessionID = value, sessionID
    win.pinDuration = sessionID and duration or nil
    local overall = value == D.SESSION.OVERALL
    win.sessionType = overall and D.OVERALL or D.CURRENT
    win.overall = not sessionID and overall
    if not batched then D.SyncWatch() D.SyncClock() end -- Only Current has a running header clock.
end

-- Settings are the authority; runtime picks and overlays survive a Refresh
-- while the saved value is unchanged.
function D.SyncWindow(win, journal)
    local c, keys = M.config, D.KEYS[win.index]
    local meterType = c[keys.Type] - 1
    if meterType ~= win.cfgType then
        if M.loginPicks and win.cfgType then M.loginPicks[win] = true end
        D.ClearTarget(win)
        win.cfgType, win.meterType, win.overlay = meterType, meterType, nil
        D.SyncWatch()
        D.CloseBreakdown(win, true)
        win.offset, win.dirty = 0, true
    end
    win.ownSpells = c[keys.OwnSpells] == true -- read per paint (D.Paint, Breakdown.lua D.ShowOwnSpells)
    local value = c[keys.Session]
    if value ~= win.cfgSession then
        D.ApplySession(win, value, nil, nil)
        D.CloseBreakdown(win, true)
        win.offset, win.dirty = 0, true
    end
    local scale = c[keys.Scale] / 100
    if scale ~= win.cfgScale or win.pendingOffsetScale then D.ApplyScale(win, c, keys, scale) end
    return D.PlaceWindow(win, journal)
end

-- A lower-numbered parent makes all saved and imported anchor graphs acyclic.
function D.AnchorParent(index)
    local value = M.config[D.KEYS[index].AnchorWindow]
    local parent = Finite(value) and value - 1 or 0
    if parent > 0 and parent < index then return D.windows[parent] end
end

-- Half a unit counts as a whole one, as in the height a resize saves (D.SaveGeometry).
function D.Capacity(height, style)
    style = style or M.style
    local capacity = floor((height - style.headerSpace - 1.5 + style.spacing) / (style.barHeight + style.spacing))
    return capacity < 0 and 0 or capacity > 40 and 40 or capacity
end

-- The options preview's "In a raid" sample (win.previewRaid, Preview.lua) counts as a raid.
function D.RaidRows(win)
    local rows = (M.inRaid or win.previewRaid) and (win.menuConfig or M.config)[D.KEYS[win.index].RaidRows]
    return Finite(rows) and rows > 0 and rows or nil
end

-- The header buttons shown, counted from the right: Target only for the damage
-- meters, and no Session button on a threat window, which has no fights.
local function HeaderSlots(c, meterType)
    if c.headerSelectors == false then return 2 end
    local slots = D.damageTypes[meterType] and c.targetSelector and #ORDER or #ORDER - 1
    return meterType == D.THREAT and slots - 1 or slots
end

local function SessionToggleWidth(win)
    return (win.menuConfig or M.config).headerSessionShortcuts and win.meterType ~= D.THREAT and 12 or 0
end

local function PositionHeaderText(win, buttonsShown)
    local c, style = win.menuConfig or M.config, win.menuStyle or M.style
    local size = min(c.headerIconSize, c.headerHeight)
    local occupied = buttonsShown and (HeaderSlots(c, win.meterType) * (size + 2) + SessionToggleWidth(win)) or 0
    local timerRight = -5 - occupied
    local timerSize = c.headerTimerSize > 0 and c.headerTimerSize or c.headerFontSize
    win.hideHeaderTimer = c[D.KEYS[win.index].HideHeaderTimer]
    local titleSpace = style.headerClock and not win.hideHeaderTimer and (timerSize * 3 + 4) or 0
    win.title:ClearAllPoints()
    win.timer:ClearAllPoints()
    win.timer:SetPoint("RIGHT", win.header, "RIGHT", timerRight + c.headerTimerOffsetX, style.baseline + c.headerTimerOffsetY)
    win.title:SetPoint("LEFT", win.header, "LEFT", 6 + c.titleOffsetX, style.baseline + c.titleOffsetY)
    win.title:SetPoint("RIGHT", win.header, "RIGHT", timerRight - titleSpace + c.titleOffsetX, style.baseline + c.titleOffsetY)
end

local function ApplyHeaderControls(win, layoutChanged)
    local c = win.menuConfig or M.config
    local shown = not win.faded and (not c.headerMouseover or win.hover or M.forced or win.menuPreview)
    local alpha = shown and 1 or 0
    local changed = alpha ~= win.buttonAlpha
    if changed or layoutChanged then
        win.buttonAlpha = alpha
        -- Keep button frames shown so open settings/fight menus stay anchored,
        -- while truly hiding every draw region (icon, label, bars) at alpha 0.
        for _, button in pairs(win.buttons) do
            if changed then button:SetAlpha(alpha) end
            D.SetHeaderButtonVisualsShown(button, shown)
        end
        if changed then layoutChanged = true end
    end
    if layoutChanged then PositionHeaderText(win, shown) end
end

local function PaintHeaderAtlas(button, dark)
    if (button.darkGlyph == true) == dark then return end
    button.darkGlyph = dark
    button.icon:SetDesaturated(dark)
    local tint = dark and DARK_GLYPH or 1
    button.icon:SetVertexColor(tint, tint, tint)
end

local function StyleSessionToggle(win, occupied, r, g, b)
    local c, width = win.menuConfig or M.config, SessionToggleWidth(win)
    local button = win.buttons.sessionToggle
    button.configuredShown = c.headerVisible ~= false and width > 0
    button:SetShown(button.configuredShown)
    if not button.configuredShown then return end
    button:SetSize(width - 1, min(c.headerIconSize, c.headerHeight))
    button:ClearAllPoints()
    button:SetPoint("RIGHT", win.header, "RIGHT", -3 - occupied + c.buttonsOffsetX, c.buttonsOffsetY)
    D.FontStyle(button.label, max(8, c.headerFontSize - 1), "header", win.menuStyle)
    button.label:SetTextColor(r, g, b)
    button.label:ClearAllPoints()
    button.label:SetPoint("CENTER", button, "CENTER", 0, (win.menuStyle or M.style).baseline)
end

function D.StyleHeader(win)
    local c = win.menuConfig or M.config
    local size = min(c.headerIconSize, c.headerHeight)
    local r, g, b = S.RGB(c.titleColor)
    local dark = c.headerButtonStyle == DARK_HEADER
    local glyphR, glyphG, glyphB = r, g, b
    if dark then glyphR, glyphG, glyphB = DARK_GLYPH, DARK_GLYPH, DARK_GLYPH end
    local slots, gap = HeaderSlots(c, win.meterType), 0
    for index, kind in ipairs(ORDER) do
        local button = win.buttons[kind]
        -- The buttons after the unused Session button close its slot.
        local unused = kind == "session" and win.meterType == D.THREAT
        if unused then gap = 1 end
        local slot = index - gap
        button.configuredShown = c.headerVisible ~= false and slot <= slots and not unused
        button:SetShown(button.configuredShown)
        button:ClearAllPoints()
        local elementSize = c[kind .. "Size"] > 0 and c[kind .. "Size"] or size
        button:SetSize(elementSize, elementSize)
        -- Every element has a stable slot; moving/resizing one never drags
        -- its siblings, the title or the combat timer through an anchor chain.
        button:SetPoint("RIGHT", win.header, "RIGHT", -3 - (slot - 1) * (size + 2)
            + c.buttonsOffsetX + c[kind .. "OffsetX"], c.buttonsOffsetY + c[kind .. "OffsetY"])
        if button.iconScale then
            button.icon:SetSize(elementSize * button.iconScale, elementSize * button.iconScale)
            PaintHeaderAtlas(button, dark)
        end
        if button.label then
            D.FontStyle(button.label, c[kind .. "Size"] > 0 and max(8, floor(elementSize * .6)) or max(8, c.headerFontSize - 1), "header", win.menuStyle)
            button.label:SetTextColor(glyphR, glyphG, glyphB)
            button.label:ClearAllPoints()
            button.label:SetPoint("CENTER", button, "CENTER", 0, (win.menuStyle or M.style).baseline)
        end
        if button.bars then
            local width, thick = elementSize * .7, max(1, floor(elementSize / 9 + .5))
            for i, bar in ipairs(button.bars) do
                bar:ClearAllPoints()
                bar:SetSize(width * (1.3 - .3 * i), thick)
                bar:SetPoint("LEFT", button, "CENTER", -width / 2, (2 - i) * (thick + 2))
                bar:SetColorTexture(glyphR, glyphG, glyphB, 1)
            end
        end
    end
    StyleSessionToggle(win, slots * (size + 2), glyphR, glyphG, glyphB)
    D.FontStyle(win.title, c.titleSize > 0 and c.titleSize or c.headerFontSize, "header", win.menuStyle)
    win.title:SetTextColor(r, g, b)
    win.title:SetShown(c.showTitle ~= false)
    D.FontStyle(win.timer, c.headerTimerSize > 0 and c.headerTimerSize or c.headerFontSize, "header", win.menuStyle)
    win.timer:SetTextColor(r, g, b)
    ApplyHeaderControls(win, true)
end

-- The outline sits outside the window: S.PlaceEdges frames the box that
-- reaches size pixels past each side, so the strips cover the same pixels
-- as an outline drawn around the window itself.
function D.StyleBorder(win)
    local c, box, spec = win.menuConfig or M.config, win.borderBox, (win.menuStyle or M.style).windowBorder
    local top = win.border
    if c.borderArea == 2 and c.headerVisible ~= false then top = win.header end
    if c.borderArea == 3 then top = win.body end
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", top, "TOPLEFT", -spec.size - spec.gap, spec.size + spec.gap)
    box:SetPoint("BOTTOMRIGHT", win.border, "BOTTOMRIGHT", spec.size + spec.gap, -spec.size - spec.gap)
    if not D.ShapeBorder(win, spec) then D.PaintBorder(win.border, win.edges, box, spec) end
    NS.PaintGlowBorder(win, win.border, box, spec.size > 0)
end

-- Layout pass: runs when the style generation changed (after Refresh).
function D.StyleWindowLayout(win)
    local c, style = win.menuConfig or M.config, win.menuStyle or M.style
    local frame, header, body = win.frame, win.header, win.body
    win.styleGen = M.styleGen
    local height, rows = D.WindowHeight(win)
    header:ClearAllPoints()
    local headerPoint = c.headerVisible ~= false and c.headerOutside and "BOTTOM" or "TOP"
    header:SetPoint(headerPoint .. "LEFT", frame, "TOPLEFT", 0, 0)
    header:SetPoint(headerPoint .. "RIGHT", frame, "TOPRIGHT", 0, 0)
    header:SetHeight(c.headerVisible ~= false and c.headerHeight or 0)
    header:SetShown(c.headerVisible ~= false)
    D.PaintSurface(win.headerBg, style.headerTexture, c.headerColor, c.headerAlpha)
    win.bg:ClearAllPoints()
    win.bg:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    win.bg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    D.PaintSurface(win.bg, style.bgTexture, c.bgColor, c.bgAlpha)
    D.ShapeWindow(win)
    D.StyleHeadingEdges(win, c)
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 1, -1)
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    D.StyleHeader(win)
    D.StyleHeaderSeparator(win)
    if win.faded then
        win.bg:Hide()
        D.SyncFadedHeaderChrome(win, c, true)
    end
    D.StyleBorder(win)
    D.FontStyle(win.status, style.leftSize, nil, style)
    win.status:SetTextColor(.8, .8, .8)
    win.status:ClearAllPoints()
    win.status:SetPoint("LEFT", body, "LEFT", 8, style.baseline)
    win.status:SetPoint("RIGHT", body, "RIGHT", -8, style.baseline)
    win.capacity = rows or D.Capacity(height, style)
    for slot, row in pairs(win.rows) do D.AnchorRow(row, body, slot) end
    -- Keep the current fade state through a style refresh. Resetting it would
    -- make ApplyHover fetch and paint once before Refresh's batched paint.
    win.titleText, win.statusText, win.timerSecond = nil, nil, false
end

function D.StyleWindow(win)
    D.StyleWindowLayout(win)
    local keys, rules = D.KEYS[win.index], S.catalog[M.id].rules
    win.frame:SetResizeBounds(rules[keys.Width].min, rules[keys.Height].min,
        rules[keys.Width].max, rules[keys.Height].max)
    D.UpdateTitle(win)
    -- Other windows can still have their old visibility. EvaluateVisibility updates events after the full pass.
    local faded = win.faded
    D.ApplyHover(win, true)
    if win.shown and faded ~= win.faded then D.SyncWatch() end
end

function D.WindowTitle(win, ranking)
    local text = D.TypeName(win.meterType)
    local filter = not ranking and D.WantsOwnSpells(win) and S.Text("My spells") or win.damageTarget and win.damageTarget.name
    if filter then text = format("%s: %s", text, filter) end
    if win.meterType == D.THREAT then
        -- Threat reads the watched enemy, never a fight session.
        local enemy = D.ThreatEnemyName()
        if enemy then text = format("%s - %s", text, enemy) end
    elseif win.overall then
        local overall = S.BlizzardText("DAMAGE_METER_OVERALL_SESSION", "Overall")
        text = (win.menuConfig or M.config).overallTitlePrefix and format("%s %s", overall, text) or format("%s (%s)", text, overall)
    end
    return text
end

function D.UpdateTitle(win)
    local text = D.WindowTitle(win)
    if text ~= win.titleText then
        win.titleText = text
        win.title:SetText(text)
    end
    local label = win.buttons.session.label
    if win.sessionID then
        label:SetText("#")
    elseif SessionToggleWidth(win) > 0 then
        label:SetText("v")
    elseif win.overall then
        label:SetText(S.BlizzardText("DAMAGE_METER_OVERALL_SESSION_SHORT", "O"))
    else
        label:SetText(S.BlizzardText("DAMAGE_METER_CURRENT_SESSION_SHORT", "C"))
    end
    local toggle = win.buttons.sessionToggle
    local glyph = win.overall and "O" or "C"
    if toggle.glyph ~= glyph then
        toggle.glyph = glyph
        toggle.label:SetText(glyph)
    end
end

-- Memoized per displayed second; nil clears the timer.
function D.SetTimerText(win, seconds)
    if seconds then seconds = floor(seconds) end
    if seconds == win.timerSecond then return end
    win.timerSecond = seconds
    local timerFormat = (win.menuConfig or M.config).headerTimerFormat or D.TIMER_FORMAT.PARENTHESES
    if seconds and seconds > 0 then
        D.SetCombatClock(win.timer, seconds, timerFormat)
    else
        win.timer:SetText("")
    end
end

function D.SetShown(win, show)
    if show then
        if win.styleGen ~= M.styleGen then D.StyleWindow(win) end
        if win.entrance and (M.forced or win.previewed) then D.StopEntrance(win) end
        local opening = not win.shown
        if opening then
            if not win.titleText then D.UpdateTitle(win) end
            win.filteredCache, win.targetCache = nil, nil
            win.shown, win.dirty = true, true
            D.SyncWatch()
            win.frame:Show()
        end
        D.ApplyHover(win, nil, opening)
    elseif win.shown then
        D.StopEntrance(win)
        win.shown, win.hover = false, false
        D.SyncWatch()
        if D.typePanel and D.typePanel.win == win then D.HideTypeMenu() end
        D.CloseBreakdown(win, true)
        D.HideTip()
        win.frame:Hide()
    end
end

local function Separator(row, edge)
    local line = row.separator
    if not line then
        line = S.CreateTexture(row, nil, "OVERLAY")
        line:SetColorTexture(1, 1, 1, .35)
        line:SetHeight(1)
        row.separator = line
    end
    if row.separatorEdge ~= edge then
        row.separatorEdge = edge
        line:ClearAllPoints()
        line:SetPoint(EDGE[edge][1], row, EDGE[edge][1], 0, 0)
        line:SetPoint(EDGE[edge][2], row, EDGE[edge][2], 0, 0)
    end
    line:Show()
end

function D.UpdateStatus(win, count)
    local text = ""
    if not M.available and not win.previewed and win.meterType ~= D.THREAT then
        text = M.reason or ""
    elseif count == 0 then
        if win.damageTarget and not win.session then
            text = S.Text((M.inCombat or NS.IsCombatLocked()) and "Targets after combat" or "Target data unavailable")
        elseif win.meterType == D.TYPE.AvoidableDamageTaken then
            local notice = _G.DAMAGE_METER_AVOIDABLE_DAMAGE_NOT_ACTIVE
            text = type(notice) == "string" and notice or ""
        end
    end
    if text ~= win.statusText then
        win.statusText = text
        win.status:SetText(text)
    end
end

local function CreateListRow(win, slot)
    local row = D.CreateRow(win.body, win, "list")
    win.rows[slot] = row
    D.AnchorRow(row, win.body, slot)
    return row
end

-- Cover small lists and standard window sizes. Very tall windows keep lazy
-- overflow so a large configured height cannot pre-allocate every raid row.
local INITIAL_ROWS = 12
function D.PrepareRows(win)
    if not M.available or M.forced or M.inCombat or win.faded or win.bd.open then return end
    for slot = 1, min(INITIAL_ROWS, win.capacity) do
        local row = win.rows[slot]
        if not row then
            row = CreateListRow(win, slot)
            row:Hide()
        end
        if row.styleGen ~= M.styleGen then D.StyleRow(row) end
    end
end

-- Content pass over the visible slots only; uses the cached session, so
-- scrolling and resizing never refetch.
function D.Render(win)
    local session = win.session
    local sources = session and session.combatSources
    local count = D.Count(sources)
    local top = M.style.totalRow and D.PaintTotal(win, session, count) or 0 -- the group total's slot (PinnedRows.lua)
    local capacity = win.capacity - top
    win.count = count
    local offset = min(win.offset, D.MaxOffset(win, count))
    win.offset = offset
    local pinSlot, pinIndex = 0, 0
    -- One secret test of the shared bar maximum per paint (D.PaintSource).
    local secretMax = session and IsSecret(session.maxAmount)
    if M.style.showPlayer and count > capacity and capacity > 0 then
        local own = D.LocalIndex(sources, count, win.ownIndex)
        win.ownIndex = own
        if own > 0 and own <= offset then
            pinSlot, pinIndex = 1, own
        elseif own > offset + capacity then
            pinSlot, pinIndex = capacity, own
        end
    end
    -- The pinned top row shifts the offset by one; a pinned bottom row may
    -- occupy the last slot when the scrollable sources are already exhausted.
    local shown = max(pinSlot, min(capacity, count - offset + (pinSlot == 1 and 1 or 0)))
    local previousShown = win.paintedRows or 0
    local rows = win.rows
    for slot = 1, shown do
        local index = offset + slot
        if slot == pinSlot then index = pinIndex elseif pinSlot == 1 then index = offset + slot - 1 end
        local row = rows[slot + top] or CreateListRow(win, slot + top)
        row.index = index
        D.PaintSource(row, sources[index], index, session, win, secretMax)
        if slot == pinSlot then
            local edge = slot == 1 and "BOTTOM" or "TOP"
            if not row.sepShown or row.separatorEdge ~= edge then
                Separator(row, edge)
                row.sepShown = true
            end
        elseif row.sepShown then
            row.sepShown = nil
            row.separator:Hide()
        end
        if slot + top > previousShown then row:Show() end
    end
    for slot = shown + top + 1, win.paintedRows do
        local row = rows[slot]
        row.index = nil
        row:Hide()
    end
    win.paintedRows = shown + top
    D.UpdateStatus(win, count)
end

function D.Paint(win, session, reuseSession)
    -- A clean window must hear session updates again (see Controller.lua);
    -- a threat window never hears them.
    if M.sessionMuted and win.meterType ~= D.THREAT then D.ResumeSessionUpdates() end
    win.dirty = false
    if (win.ownSpells or win.bd.own) and D.ShowOwnSpells(win) or win.bd.open then
        D.RefreshBreakdown(win)
        return
    end
    if reuseSession then win.session = session else win.session = D.FetchSession(win) end
    D.Render(win)
end

function D.Scroll(win, delta)
    if not Public(delta) or type(delta) ~= "number" or delta == 0 then return end
    local last = D.MaxOffset(win, win.count)
    local step = min(2, win.count - last) -- A low window scrolls one row, so none is passed.
    local offset = min(last, max(0, win.offset + (delta > 0 and -step or step)))
    if offset ~= win.offset then
        win.offset = offset
        D.HideTip()
        D.Render(win)
    end
end

-- Hover state drives Mouseover visibility, header buttons on mouseover and
-- the resize grip, which stays while held. OnEnter/OnLeave plus IsMouseOver on leave; no polling.
function D.HoverEnter(region)
    local win = region.win
    if win.hover then return end
    win.hover = true
    D.ApplyHover(win)
end

function D.HoverLeave(region)
    local win = region.win
    if not win.hover or win.frame:IsMouseOver() or win.header:IsMouseOver() then return end
    win.hover = false
    D.ApplyHover(win)
end

function D.ApplyHover(win, deferred, opening)
    local fade = M.uiHidden or D.HUDHidden(win)
        or (D.WindowVisibility(win.index) == D.VISIBILITY.MOUSEOVER and not M.forced and not win.hover and not win.mapHover and not win.previewed)
    D.ApplyOpacity(win, fade)
    if not fade and (opening or win.faded) then D.PlayEntrance(win) end
    if fade ~= win.faded then
        local c = win.menuConfig or M.config
        win.faded, win.dirty = fade, true
        win.body:SetShown(not fade)
        win.border:SetShown(not fade)
        win.bg:SetShown(not fade and (c.bgAlpha or 0) > 0)
        D.SyncFadedHeaderChrome(win, c, fade)
        if not fade then
            win.filteredCache, win.targetCache = nil, nil
            D.InvalidateTargets()
        end
        if not deferred then
            local resumeIdentities = not fade and not M.dataVisible
            D.SyncWatch()
            D.UpdateEvents()
            if resumeIdentities and M.dataVisible and M.config.combatDetails then
                D.SeedIdentities(true)
                M.partySeeded = true
            end
        end
        -- Faded windows skip painting; catch up once they are revealed.
        if not deferred and not fade and win.shown and win.dirty then
            D.PrepareRows(win)
            D.Paint(win)
        end
        if not deferred and not fade and win.shown then D.UpdateTimers() end
        if not deferred and fade and not D.HasDirtyVisible() then D.CancelPaint() end
        if not deferred then
            if fade then D.UpdateTimer() end
            D.SyncClock()
        end
    end
    ApplyHeaderControls(win)
    win.grip:SetShown((win.hover or win.sizing) and D.CanMove(win))
end

-- Edit Mode and the preview unlock every window for placement.
function D.CanMove(win)
    return not M.inCombat and not NS.IsCombatLocked() and (M.forced or not M.config[D.KEYS[win.index].Locked])
end

-- Click-through (the window's Click through choice): the window's own frames
-- stop taking the mouse, so clicks reach the game under it. D.EvaluateVisibility
-- asks at every combat edge. Edit Mode and the options preview keep the window
-- usable, and so does a Mouseover window, which needs the mouse to appear.
local CLICK_THROUGH = NS.DamageMeterClickThrough
local function WantsPassive(win)
    local mode = M.config[D.KEYS[win.index].ClickThrough]
    if mode == CLICK_THROUGH.NEVER or M.forced or D.WindowVisibility(win.index) == D.VISIBILITY.MOUSEOVER then return false end
    return mode == CLICK_THROUGH.ALWAYS or M.inCombat == true
end

local function SetMouse(win, enabled)
    win.frame:EnableMouse(enabled)
    win.header:EnableMouse(enabled)
    win.body:EnableMouse(enabled)
    win.grip:EnableMouse(enabled)
    for _, button in pairs(win.buttons) do button:EnableMouse(enabled) end
    for _, row in pairs(win.rows) do row:EnableMouse(enabled) end
    local panel = win.panel
    if not panel then return end
    panel:EnableMouse(enabled)
    panel.targetsTab:EnableMouse(enabled)
    panel.spellsTab:EnableMouse(enabled)
    for _, row in pairs(win.bdRows) do row:EnableMouse(enabled) end
end

function D.ApplyMouse(win)
    local passive = WantsPassive(win)
    if passive == (win.passive == true) then return end
    win.passive = passive
    SetMouse(win, not passive)
    -- A frame that stops taking the mouse may never report the pointer leaving.
    if passive and win.hover then
        win.hover = false
        D.ApplyHover(win)
    end
end

local function Round(value) return floor(value + .5) end
function D.ScreenOffsets(frame)
    local right, bottom = frame:GetRight(), frame:GetBottom()
    local parentRight, parentBottom = UIParent:GetRight(), UIParent:GetBottom()
    -- Return frame units. During a zoom-only overlay the profile still uses its base scale.
    local screenScale, frameScale = UIParent:GetEffectiveScale(), frame:GetEffectiveScale()
    if not (Finite(right) and Finite(bottom) and Finite(parentRight) and Finite(parentBottom)
        and Finite(screenScale) and Finite(frameScale) and frameScale > 0) then return end
    local ratio = screenScale / frameScale
    return right - parentRight * ratio, bottom - parentBottom * ratio
end

function D.SaveGeometry(win, sized)
    local frame, keys = win.frame, D.KEYS[win.index]
    local x, y = D.ScreenOffsets(frame)
    if not x then
        D.RestoreWindow(win)
        return
    end
    local values = {}
    if sized then
        local width, height = frame:GetWidth(), frame:GetHeight()
        if Finite(width) then values[keys.Width] = Round(width) end
        if Finite(height) then
            local own, rows = D.WindowHeight(win)
            -- Rows in raids decide the height: the top edge stays, the dragged bottom returns to them.
            if rows then y = y + height - own else values[keys.Height] = Round(height) end
        end
    end
    if win.index ~= M.mapIndex and not D.AnchorParent(win.index) then
        values[keys.X], values[keys.Y] = D.StoredWindowPosition(win, keys, x, y)
    end
    if not next(values) or not S.SetMany(M.id, values) then D.RestoreWindow(win) end
end

function D.DragStart(header)
    local win = header.win
    if win.index == M.mapIndex or D.AnchorParent(win.index) or not D.CanMove(win) then return end
    win.moving = true
    D.HideTip()
    win.frame:StartMoving()
end

function D.DragStop(header)
    local win = header.win
    if not win.moving then return end
    win.moving = false
    win.frame:StopMovingOrSizing()
    D.SaveGeometry(win, false)
end

function D.GripDown(grip, button)
    local win = grip.win
    if button ~= "LeftButton" or not D.CanMove(win) then return end
    win.sizing = true
    D.HideTip()
    win.frame:StartSizing("BOTTOMRIGHT")
end

function D.GripUp(grip)
    local win = grip.win
    if not win.sizing then return end
    win.sizing = false
    win.frame:StopMovingOrSizing()
    D.SaveGeometry(win, true)
end

-- A frame that hides never hears the button go up, so a held drag ends here.
-- Combat saves nothing: the window goes back to its settings.
local function CancelDrag(win)
    win.frame:StopMovingOrSizing()
    D.PlaceWindow(win)
    D.WindowSized(win.frame, nil, D.WindowHeight(win))
    win.moving, win.sizing = false, false
end
function D.HeaderHidden(header) if header.win.moving then CancelDrag(header.win) end end
function D.GripHidden(grip) if grip.win.sizing then CancelDrag(grip.win) end end

-- Live resizing: recompute how many rows fit and repaint from the cache.
-- Only a held corner counts. A placed window has the rows of its settings: whole pixels can
-- make it a little lower, and the client reports that once D.PlaceWindow is over.
function D.WindowSized(frame, _, height)
    local win = frame.win
    if not win.sizing or win.styleGen ~= M.styleGen or not Finite(height) then return end
    local capacity = D.Capacity(height)
    if capacity ~= win.capacity then D.SetCapacity(win, capacity) end
end

function D.HeaderClick(header, button) if button == "RightButton" then D.OpenTypeMenu(header.win, header) end end

function D.BodyWheel(body, delta) D.Scroll(body.win, delta) end

function D.BodyMouseUp(body, button) if button == "RightButton" then D.OpenTypeMenu(body.win, body) end end

D.headerScripts = {
    OnDragStart = D.DragStart,
    OnDragStop = D.DragStop,
    OnHide = D.HeaderHidden,
    OnClick = D.HeaderClick,
    OnEnter = D.HoverEnter,
    OnLeave =
        D.HoverLeave
}
D.bodyScripts = { OnMouseWheel = D.BodyWheel, OnMouseUp = D.BodyMouseUp, OnEnter = D.HoverEnter, OnLeave = D.HoverLeave }
D.gripScripts = { OnMouseDown = D.GripDown, OnMouseUp = D.GripUp, OnHide = D.GripHidden, OnEnter = D.HoverEnter, OnLeave = D.HoverLeave }
