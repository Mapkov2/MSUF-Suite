local _, P = ...
local NS, S, D = P.NS, P.Suite, P.DamageMeter
local M = D.M
local floor, min = math.floor, math.min
-- Where the sample fight's clock starts.
local SAMPLE_SECONDS = 95
local CLASS = { "WARRIOR", "MAGE", "PALADIN", "PRIEST", "DRUID" }
local SPEC = { 132355, 135932, 135920, 135940, 136096 }
-- "Hover a bar" and "Breakdown open": the top player's abilities (a warrior), in the hover
-- tooltip sized as D.ShowTip draws it (Breakdown.lua TIP_WIDTH, TIP_PAD, TIP_ROW) and in the breakdown.
local SPELLS = { 12294, 1680, 6343, 772, 6603 }
local TIP_WIDTH, TIP_PAD, TIP_ROW = 260, 6, 17
-- Each sample player's pace in the live sample (a share of its rate per second): the bars
-- move apart and the order can change, as in a fight.
local PACE = { 1, 1.35, .8, 1.5, 1.1 }
-- The sample players, made on first use (their names carry the realm, known after login:
-- D.SampleName). "In a raid" has more: the five classes again, each one dealing a little less.
local sources = {}
local function Source(i)
    local source = sources[i]
    if source then return source end
    local name = D.SampleName(S.Text("Player %d"):format(i))
    if i <= #CLASS then
        source = { name = name, classFilename = CLASS[i], specIconID = SPEC[i], totalAmount = 125000 - (i - 1) * 18000,
            amountPerSecond = 12500 - (i - 1) * 1800, deathTimeSeconds = 95 - i, isLocalPlayer = i == 3,
            percent = 100 - (i - 1) * 16, points = 125000 - (i - 1) * 18000, rank = i }
    else
        local first = Source((i - 1) % #CLASS + 1)
        local amount = floor(53000 * .9 ^ (i - #CLASS))
        source = { name = name, classFilename = first.classFilename, specIconID = first.specIconID,
            totalAmount = amount, amountPerSecond = floor(amount / 10), deathTimeSeconds = math.max(1, 95 - i),
            percent = math.max(1, floor(amount / 1250)), points = amount, rank = i }
    end
    sources[i] = source
    return source
end

-- Interrupts and Dispels: the same player counting what Edit Mode's sample counts (D.SampleCount),
-- one more every 95 / count seconds at its pace.
local countSources = {}
local function CountSource(i)
    local source = countSources[i]
    if source then return source end
    local count = D.SampleCount(i)
    source = setmetatable({ totalAmount = count, amountPerSecond = count / SAMPLE_SECONDS }, { __index = Source(i) })
    countSources[i] = source
    return source
end

-- The sample players `elapsed` seconds into the live sample (0: the still sample), largest
-- first, in `fight`, a session (combatSources, maxAmount, totalAmount); `counted` (a count-only
-- meter) counts instead of amounts. One table per player, kept on the fight: a tick allocates nothing.
local function Larger(a, b)
    -- table.sort is not stable: players with the same amount would change rows at every tick.
    if a.totalAmount == b.totalAmount then return a.rank < b.rank end
    return a.totalAmount > b.totalAmount
end
local function Players(fight, count, elapsed, counted)
    local live = fight.combatSources
    if not live or #live ~= count or fight.counted ~= counted then
        live = {}
        for i = 1, count do
            local base = counted and CountSource(i) or Source(i)
            live[i] = setmetatable({ base = base }, { __index = base })
        end
        fight.combatSources, fight.counted = live, counted
    end
    local total = 0
    for _, player in ipairs(live) do
        local base = player.base
        local amount = floor(base.totalAmount + base.amountPerSecond * PACE[(base.rank - 1) % #PACE + 1] * elapsed)
        player.totalAmount, player.points = amount, amount
        player.amountPerSecond = floor(base.amountPerSecond * amount / base.totalAmount)
        total = total + amount
    end
    table.sort(live, Larger)
    fight.maxAmount, fight.totalAmount = live[1] and live[1].totalAmount or 0, total
    return live
end

-- The sample fight's clock, shared by the menu sample and the windows on the screen (one fight,
-- one time): the elapsed time its rows last repainted at.
local paintedAt
-- The session the windows on the screen fetch while the options page shows them the sample
-- (D.FetchSession, D.IsSample); its durationSeconds is the clock their timers show.
-- A count-only window fetches the same fight's counts.
local screen, screenCounts = { durationSeconds = SAMPLE_SECONDS }, {}
D.previewSample, D.previewCounts = screen, screenCounts

-- With Show group total the first row is the total and the players follow.
local function PaintRows(win, elapsed)
    local session = win.sampleFight
    local players = Players(session, win.sampleCount or #CLASS, elapsed or 0, D.countOnly[win.meterType])
    local top = (win.menuStyle or M.style).totalRow and D.PaintTotal(win, session, #players) or 0
    for i, row in ipairs(win.rows) do
        local player = i > top and players[i - top]
        if player then D.PaintSource(row, player, i - top, session, win, nil, win.menuStyle) end
    end
end
local settings = {}
-- When disabled, compile the same authoritative configuration into the
-- ordinary style cache. This never enables the module or swaps its state.
local function Style()
    if M.active then return end
    local c = S.Config("damageMeter")
    local changed = M.style == nil or M.config ~= c
    for key in pairs(S.catalog.damageMeter.rules) do
        if settings[key] ~= c[key] then settings[key], changed = c[key], true end
    end
    if M.style and c.iconSkin ~= "CUSTOM" then
        changed = changed or M.style.iconSkin ~= P.NS.HostBridge.IconSkinLook(c.iconSkin, M.style.iconShape)
    end
    -- A Shapes edit changes no meter setting.
    changed = changed or M.style.shapeRevision ~= NS.Shape.Revision()
    if changed then
        M.config = c
        M.styleGen = M.styleGen + 1
        D.BuildStyle()
    end
end

local function Passive(frame, scripts)
    for script in pairs(scripts) do frame:SetScript(script, nil) end
end
local function Create(parent, index)
    local win = D.NewWindow(parent, index)
    win.menuPreview, win.sampleFight = true, {}
    Passive(win.header, D.headerScripts)
    Passive(win.body, D.bodyScripts)
    Passive(win.grip, D.gripScripts)
    win.frame:SetScript("OnEnter", nil)
    win.frame:SetScript("OnLeave", nil)
    win.frame:SetScript("OnSizeChanged", nil)
    win.frame:SetClampedToScreen(false)
    win.frame:SetMovable(false)
    win.frame:SetResizable(false)
    for _, button in pairs(win.buttons) do
        button:SetScript("OnClick", nil)
        button:SetScript("OnEnter", nil)
        button:SetScript("OnLeave", nil)
    end
    parent.damageMeterMenuPreview = win
    return win
end

-- Rows for every sample player (a raid sample has more than five).
local function EnsureRows(win, count)
    for i = #win.rows + 1, count do
        local row = D.CreateRow(win.body, win, "list")
        Passive(row, D.listScripts)
        win.rows[i] = row
    end
end

-- A player's sample abilities (SPELLS), largest first, as a fetched source holds them (combatSpells,
-- maxAmount, totalAmount): in counts for a count-only meter's player.
local function SpellSource(player)
    local total = player.totalAmount
    local top, spells = floor(total * .4), {}
    for i = 1, #SPELLS do
        local amount = floor(top * .7 ^ (i - 1))
        spells[i] = { spellID = SPELLS[i], totalAmount = amount, amountPerSecond = floor(amount / SAMPLE_SECONDS) }
    end
    return { combatSpells = spells, maxAmount = top, totalAmount = total }
end

-- The top player's abilities, one table per kind of meter: the menu sample's breakdown and, on the
-- screen, a window with Show only my spells (D.FetchSource).
local topSpells = {}
function D.PreviewSpells(win)
    local player = D.countOnly[win.meterType] and CountSource(1) or Source(1)
    topSpells[player] = topSpells[player] or SpellSource(player)
    return topSpells[player]
end

-- "Breakdown open": the breakdown a click on the top player's row opens (Breakdown.lua D.ShowPanel,
-- D.RenderBreakdown): back arrow, name, the tabs where the meter has them, the spell rows. With Show
-- only my spells the window always shows it, as the player's own (no back arrow). The window's
-- scripts come off its panel, tabs and rows; the tick never repaints it.
local function Details(win, enabled)
    if not enabled then
        D.CloseBreakdown(win, true)
        return
    end
    if not win.panel then
        local panel = D.EnsurePanel(win)
        Passive(panel, D.panelScripts)
        panel.targetsTab:SetScript("OnClick", nil)
        panel.spellsTab:SetScript("OnClick", nil)
        for i = 1, #SPELLS do
            local row = D.CreateRow(panel, win, "spell")
            Passive(row, D.spellScripts)
            win.bdRows[i] = row
        end
    end
    local player = D.countOnly[win.meterType] and CountSource(1) or Source(1)
    local bd, own = win.bd, D.WantsOwnSpells(win)
    bd.name, bd.class, bd.view, bd.source = player.name, player.classFilename, "spells", D.PreviewSpells(win)
    bd.own = own
    if own then bd.name, bd.class = UnitName("player"), UnitClassBase("player") or "" end
    D.ShowPanel(win, false)
    D.RenderBreakdown(win)
end

local function PreviewFight(win)
    if win.meterType == D.THREAT then
        win.title:SetText(D.TypeName(win.meterType))
        win.buttons.session.label:SetText(S.BlizzardText("DAMAGE_METER_CURRENT_SESSION_SHORT", "C"))
    else
        D.UpdateTitle(win)
    end
    local shown = (win.menuStyle or M.style).headerClock and not win.hideHeaderTimer and not win.overall
    D.SetTimerText(win, shown and (win.previewDuration or win.sampleSeconds or SAMPLE_SECONDS) or nil)
end

function D.SelectPreviewSession(win, value, sessionID, duration)
    win.cfgSession, win.sessionID, win.previewDuration = value, sessionID, duration
    win.overall = value == D.SESSION.OVERALL
    PreviewFight(win)
    if win.refreshFightPreview then win.refreshFightPreview() end
end

function S.DamageMeterTogglePreviewSession(win, refresh)
    if not win.menuPreview or win.meterType == D.THREAT then return end
    win.refreshFightPreview = refresh
    D.ToggleWindowSession(win)
end

-- "Hover a bar": the hover tooltip of the top player as D.ShowTip draws it (Breakdown.lua), from
-- sample abilities; built when the sample is drawn, never live-updated (as in the game).
local function TipFrame(win, parent)
    local tip = win.sampleTip
    if tip then return tip end
    tip = S.CreateFrame("Frame", nil, parent)
    tip:SetWidth(TIP_WIDTH)
    local background = S.CreateTexture(tip, nil, "BACKGROUND")
    tip.bg = background
    background:SetAllPoints(tip)
    background:SetColorTexture(.05, .05, .05, .92)
    tip.title = S.CreateFontString(tip, nil, "OVERLAY")
    tip.title:SetJustifyH("LEFT")
    tip.title:SetWordWrap(false)
    tip.rows = {}
    win.sampleTip = tip
    return tip
end

local function TipRows(tip, win, player, count)
    local source = SpellSource(player)
    for i = 1, #SPELLS do
        local row = tip.rows[i]
        if i <= count then
            if not row then
                row = D.CreateRow(tip, win, "tip")
                tip.rows[i] = row
            end
            local y = -(TIP_PAD + 18 + (i - 1) * TIP_ROW)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", tip, "TOPLEFT", TIP_PAD, y)
            row:SetPoint("TOPRIGHT", tip, "TOPRIGHT", -TIP_PAD, y)
            D.PaintSpell(row, source.combatSpells[i], source, win.meterType, player.classFilename)
            row:Show()
        elseif row then
            row:Hide()
        end
    end
end

local function HoverTip(win, parent, shown)
    local c, tip = win.menuConfig or M.config, win.sampleTip
    win.tipShown = shown == true and c.hoverTooltip == true and win.meterType ~= D.THREAT and win.rows[1] ~= nil
    if not win.tipShown then
        if tip then tip:Hide() end
        return
    end
    tip = TipFrame(win, parent)
    D.ShapeTip(tip, win.menuStyle or M.style)
    tip:SetFrameLevel(win.frame:GetFrameLevel() + 30)
    D.FontStyle(tip.title, 12, "details", win.menuStyle)
    tip.title:ClearAllPoints()
    tip.title:SetPoint("TOPLEFT", tip, "TOPLEFT", TIP_PAD, -TIP_PAD + (win.menuStyle or M.style).baseline)
    tip.title:SetPoint("TOPRIGHT", tip, "TOPRIGHT", -TIP_PAD, -TIP_PAD + (win.menuStyle or M.style).baseline)
    local players = win.sampleFight.combatSources
    local player = players and players[1] or Source(1)
    tip.title:SetFormattedText("%s - %s", D.Short(player.name), D.TypeName(win.meterType))
    local count = min(#SPELLS, c.tooltipRows or #SPELLS)
    TipRows(tip, win, player, count)
    tip:SetHeight(TIP_PAD * 2 + 16 + count * TIP_ROW)
    tip:SetScale(c.tooltipScale / 100)
    -- Screen center has no screen here: the tooltip sits on the window's center.
    if c.tooltipAnchor == 2 then
        tip:ClearAllPoints()
        tip:SetPoint("CENTER", win.frame, "CENTER")
    else
        D.PositionTip(tip, win, win.rows[1])
    end
    tip:Show()
end

-- The sample's box grows to hold the hover tooltip (the page clips what lies outside it).
local function HoldTip(win, parent)
    local tip, frame = win.sampleTip, win.frame
    -- Rectangles resolve on the anchors already set (a fixture without them skips this).
    if not (win.tipShown and tip and tip.GetLeft and frame.GetLeft) then return end
    local scale = tip:GetScale()
    local l, t, r, b, fl, ft = tip:GetLeft(), tip:GetTop(), tip:GetRight(), tip:GetBottom(), frame:GetLeft(), frame:GetTop()
    if not (l and t and r and b and fl and ft and win.previewWidth) then return end
    local _, _, _, px, py = frame:GetPoint(1)
    local left, top = -(px or 0), py or 0
    local right, bottom = left + win.previewWidth, top + win.previewHeight
    left, right = math.min(left, l * scale - fl), math.max(right, r * scale - fl)
    top, bottom = math.min(top, ft - t * scale), math.max(bottom, ft - b * scale)
    win.previewWidth, win.previewHeight = right - left, bottom - top
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", -left, top)
end

-- Role, combat and keystone menus put "Keep selected meter" before the meter list.
local function SampleMeter(c, keys, key)
    if key and (key == keys.RoleTank or key == keys.RoleHealer or key == keys.RoleDamager
        or key == keys.MythicType or key == keys.CombatType or key == keys.WipeType) and c[key] > 1 then
        return c[key] - 2
    end
    return c[keys.Type] - 1
end

-- Keep the sample fight chosen from the header across a temporary Fight dropdown trial.
local function SampleSession(win, index, key, value)
    local stored = M.config[key]
    if win.index ~= index or win.savedPreviewSession ~= stored then
        win.savedPreviewSession, win.cfgSession = stored, stored
        win.sessionID, win.previewDuration, win.beforeSession = nil, nil, nil
    end
    if value ~= stored then
        win.beforeSession = win.beforeSession or { win.cfgSession, win.sessionID, win.previewDuration }
        win.cfgSession, win.sessionID, win.previewDuration = value, nil, nil
    elseif win.beforeSession then
        local before = win.beforeSession
        win.cfgSession, win.sessionID, win.previewDuration = before[1], before[2], before[3]
        win.beforeSession = nil
    end
    win.overall = win.cfgSession == D.SESSION.OVERALL
end

-- Only the Screen marker needs the variant journal. Consume this layout's
-- resolver once, even when the saved offsets need no projection.
local function ResolveScreenOffsets(win)
    local index = win.index
    win.previewX, win.previewY, win.previewOffsetScale =
        D.PreviewWindowOffsets(index, win.menuConfig or M.config, D.KEYS[index], win.previewZoom)
    win.resolveScreenOffsets = nil
end

-- kind: the page's sample ("details", "hover", "raid" or nil); details stays the breakdown flag.
function S.DamageMeterDrawMenuPreview(parent, index, details, kind, draft, key)
    Style()
    local win = parent.damageMeterMenuPreview or Create(parent, index)
    details = details == true
    kind = details and "details" or kind
    -- Menu/DropdownPreview reuses the draft table as focus moves between choices.
    if win.index ~= index or win.styleGen ~= M.styleGen or win.detailsSample ~= details or win.previewSample ~= kind
        or draft or win.menuConfig or win.raidRows ~= D.RaidRows(win) then
        win.menuConfig, win.menuKey = draft, key
        win.menuStyle = draft and D.BuildStyle(draft) or nil
        win.detailsSample, win.previewSample, win.previewRaid = details, kind, kind == "raid"
        local c, keys = draft or M.config, D.KEYS[index]
        SampleSession(win, index, keys.Session, c[keys.Session])
        win.index, win.meterType, win.ownSpells = index, SampleMeter(c, keys, key), c[keys.OwnSpells] == true
        -- The page fits the stage to the window at its own scale.
        win.previewZoom = c[keys.Scale] / 100
        win.resolveScreenOffsets = ResolveScreenOffsets
        local height
        height, win.raidRows = D.WindowHeight(win) -- The page sizes only the width while Rows in raids decide the height.
        win.frame:SetSize(c[keys.Width], height)
        D.StyleWindowLayout(win)
        win.sampleCount = win.previewRaid and min(40, win.capacity) or kind == "looks" and min(8, win.capacity) or #CLASS
        local rows = win.sampleCount + D.TotalSlot(win, win.sampleCount)
        win.sampleRows = rows
        EnsureRows(win, rows)
        D.LayoutMenuTimer(win, parent)
        PreviewFight(win)
        -- Turning smooth fill on shows it: the bars ease in from empty.
        local smooth = (win.menuStyle or M.style).smoothFill
        if smooth and not win.smoothShown then
            for _, row in ipairs(win.rows) do row.bar:SetValue(0) end
        end
        win.smoothShown = smooth
        for i, row in ipairs(win.rows) do
            D.AnchorRow(row, win.body, i)
            D.StyleRow(row)
            row:SetShown(i <= win.capacity and i <= rows)
        end
        PaintRows(win, paintedAt)
        Details(win, details or D.WantsOwnSpells(win))
        HoverTip(win, parent, kind == "hover" and not win.bd.open)
        HoldTip(win, parent)
        win.status:Hide()
        win.frame:Show()
        -- Demonstrate changes on the sample only, including dropdown drafts.
        if kind ~= "looks" and D.PrepareEntrance(win, c) then
            win.entrance.group:Play()
        end
    end
    return win
end

------------------------------------------------------------------ the windows on the screen
-- Whether the sample's rows repaint `elapsed` seconds into the fight: once per Update interval
-- in combat, as the game paints them (Controller.lua D.RequestPaint).
local function Due(elapsed)
    local last = paintedAt
    if not last or elapsed < last or elapsed - last >= (M.config.refreshRate or 1) then
        paintedAt = elapsed
        return true
    end
    return false
end

-- The screen's sessions at the fight's clock.
local function Advance()
    local elapsed = paintedAt or 0
    Players(screen, #CLASS, elapsed)
    Players(screenCounts, #CLASS, elapsed, true)
end

-- The windows showing the sample repaint through the module's own paint (D.PaintDirty).
local function PaintScreen()
    Advance()
    for i = 1, M.config.windowCount do
        local win = D.windows[i]
        if win and win.previewed then win.dirty = true end
    end
    D.PaintDirty()
end

-- The meter windows on the screen show the options page's sample fight (out of combat only):
-- `which` = true for every configured window (forced and unlocked, as in Edit Mode), a window
-- index for that window alone (shown whatever its rules; the others keep their data and rules),
-- false for none. Combat start (Controller.lua CombatStart), M:Disable and a lower window count
-- (D.EvaluateVisibility) end it as well. Returns false when refused.
function S.DamageMeterPreview(which)
    if which ~= true and not (type(which) == "number" and D.KEYS[which]) then which = false end
    if which and (not M.active or NS.InCombat()) then return false end
    if (M.preview or false) == which then return true end
    M.preview = which
    D.InvalidateTargets()
    if not M.active then return true end
    for i = 1, D.MAX do
        local win = D.windows[i]
        if win then
            D.CloseBreakdown(win, true)
            win.offset, win.timerSecond = 0, false
        end
    end
    D.HideTip()
    local overallDamage = D.EvaluateVisibility(nil, nil, true)
    Advance()
    D.MarkAll()
    D.PaintDirty(overallDamage)
    return true
end

-- The options page's one motion driver (DamageMeterPreviewGeometry.lua) runs the sample fight:
-- the header timer and the floating timer show `seconds`, tenths with Show tenths, as
-- D.SetTimerText and D.UpdateTimer draw them; `elapsed` seconds into the fight the rows repaint
-- through D.PaintSource once per Update interval. The menu sample always, and while
-- S.DamageMeterPreview is on the windows on the screen too, on the same clock. Returns whether
-- the menu sample's rows repainted. Pass the second result to the remaining windows of this tick.
function S.DamageMeterTickMenuPreview(win, seconds, elapsed, due)
    if not (win and win.menuPreview and seconds) then return end
    win.sampleSeconds = seconds
    if due == nil then
        screen.durationSeconds = seconds
        due = elapsed ~= nil and Due(elapsed)
        if M.preview then
            if due then PaintScreen() else D.UpdateTimers() end
        end
    end
    local painted = due and not win.bd.open
    if painted then PaintRows(win, elapsed) end
    if (win.menuStyle or M.style).headerClock and not win.hideHeaderTimer and not win.overall then D.SetTimerText(win, win.previewDuration or seconds) end
    local frame, c = win.sampleTimer, win.menuConfig or M.config
    if frame and win.previewTimerShown and frame.text then
        -- One write per shown change (D.LayoutMenuTimer clears the memo when it writes).
        local second, tenths = math.floor(seconds), c.timerDecimals and math.floor((seconds % 1) * 10) or false
        if second ~= frame.clockSecond or tenths ~= frame.clockTenths or c.timerFormat ~= frame.clockFormat then
            frame.clockSecond, frame.clockTenths, frame.clockFormat = second, tenths, c.timerFormat
            D.SetCombatClock(frame.text, second, c.timerFormat, tenths or nil)
        end
    end
    return painted, due
end
