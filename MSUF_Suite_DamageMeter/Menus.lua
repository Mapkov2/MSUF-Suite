local _, P = ...
local NS, S = P.NS, P.Suite
-- Context menus share their entries across the original and styled renderers.
-- The meter type picker keeps its direct choices below three category headings.
-- Meter and fight picks apply at once, also in combat; the
-- matching settings are written out of combat. Window-level settings (lock,
-- hides, new/close window) are writes only and stay disabled in combat.
local D = P.DamageMeter
local M = D.M
local Public, Finite = S.Public, S.Finite
local format, max, min = string.format, math.max, math.min
local HIDES = { "HideDungeon", "HideDelve", "HideRaid", "HidePvP", "HideWorld" }
-- Blizzard's grouping of meter types; Absorbs joins the healing group.
local TYPE = D.TYPE
local GROUPS = {
    { "DAMAGE_METER_CATEGORY_DAMAGE", "Damage",
        { TYPE.DamageDone, TYPE.Dps, TYPE.DamageTaken, TYPE.AvoidableDamageTaken, TYPE.EnemyDamageTaken } },
    { "DAMAGE_METER_CATEGORY_HEALING", "Healing", { TYPE.HealingDone, TYPE.Hps, TYPE.Absorbs } },
    { "DAMAGE_METER_CATEGORY_ACTIONS", "Actions", { TYPE.Interrupts, TYPE.Dispels, TYPE.Deaths } },
}
-- WoW Forever's threat (Threat.lua) fills the damage group's free sixth tile.
if D.THREAT then table.insert(GROUPS[1][3], D.THREAT) end
-- Menu entry data per window, created once.
local function Choices(win)
    local data = win.menuData
    if data then return data end
    data = { current = { win = win, value = D.SESSION.CURRENT }, overall = { win = win, value = D.SESSION.OVERALL },
        keys = {} }
    data.keys.Locked = { win = win, suffix = "Locked" }
    data.keys.OwnSpells = { win = win, suffix = "OwnSpells" }
    for _, suffix in ipairs(HIDES) do data.keys[suffix] = { win = win, suffix = suffix } end
    win.menuData = data
    return data
end

function D.Persist(key, value)
    return D.PersistMany({ [key] = value })
end

-- A multi-window selection changes runtime state first and commits once.
-- In combat, even a return to the saved value must replace an older queue entry.
function D.PersistMany(writes)
    if not next(writes) then return false end
    if M.inCombat or NS.IsCombatLocked() then
        M.pendingWrites = M.pendingWrites or {}
        for key, value in pairs(writes) do M.pendingWrites[key] = value end
        return false
    end
    for key, value in pairs(writes) do
        if M.config[key] ~= value then return S.SetMany(M.id, writes) == true end
    end
    return false
end

-- Returns true when saved picks were applied (the controller then refreshed).
function D.FlushWrites()
    local writes = M.pendingWrites
    if not writes or NS.IsCombatLocked() then return false end
    M.pendingWrites = nil
    return S.SetMany(M.id, writes) == true
end

local function Changed(win)
    D.CloseBreakdown(win, true)
    win.offset, win.timerSecond, win.dirty = 0, false, true
    D.UpdateTitle(win)
end
-- The meter a window shows, at once and unsaved: a pick below or an overlay
-- (Navigation.lua). A batch (role, Mythic+ or overlay picks) restyles its
-- headers and syncs watch and events once on commit. Returns true on a change.
function D.ShowMeter(win, meterType, batched, restoreWipe)
    if win.meterType == meterType then return false end
    if not (restoreWipe and win.sessionID and D.damageTypes[meterType]) then D.ClearTarget(win) end
    win.meterType = meterType
    -- A retained slot gets a fresh layout on return. Do no hidden header or row work.
    if restoreWipe and not win.shown and win.styleGen ~= M.styleGen then
        win.offset = 0
        return true
    end
    if M.style.numberFormat == D.VALUE_FORMAT.COLUMNS then
        for _, row in pairs(win.rows) do row.styleGen = nil end
    end
    if not batched then
        if win.styleGen == M.styleGen then D.StyleHeader(win) end
        D.SyncWatch()
        -- Threat listens only while a shown window shows it.
        D.UpdateEvents()
    end
    Changed(win)
    return true
end

-- A role or Mythic+ pick (writes) under an overlay changes only the saved
-- meter, which shows when the overlay ends. A pick by hand ends the overlay.
function D.SetWindowType(win, meterType, writes)
    if not writes and M.loginPicks then M.loginPicks[win] = true end
    if writes and win.overlay then
        if win.cfgType ~= meterType then win.cfgType, writes[D.KEYS[win.index].Type] = meterType, meterType + 1 end
        return
    end
    if win.meterType == meterType and not win.overlay then return end
    win.overlay, win.cfgType = nil, meterType
    D.ShowMeter(win, meterType, writes ~= nil)
    if writes then
        writes[D.KEYS[win.index].Type] = meterType + 1
    elseif not D.Persist(D.KEYS[win.index].Type, meterType + 1) and win.shown and not win.faded then
        D.Paint(win)
        D.UpdateTimers()
    end
end

-- value: a D.SESSION choice; a historic sessionID pins the window and keeps
-- Current as the saved fallback.
function D.SetWindowSession(win, value, sessionID, duration)
    if win.menuPreview then
        D.SelectPreviewSession(win, value, sessionID, duration)
    else
        D.SelectSession(win, value, sessionID, duration)
    end
end

local function NextSession(win)
    return win.overall and D.SESSION.CURRENT or D.SESSION.OVERALL
end

function D.ToggleWindowSession(win)
    if win.meterType ~= D.THREAT then D.SetWindowSession(win, NextSession(win)) end
end

local TYPE_WIDTH, TYPE_PAD, TYPE_GAP, TYPE_ROW, TYPE_HEADING = 376, 10, 6, 24, 20
local TYPE_TILE = (TYPE_WIDTH - TYPE_PAD * 2 - TYPE_GAP) / 2
local function MixColor(first, second, amount)
    return { first[1] + (second[1] - first[1]) * amount,
        first[2] + (second[2] - first[2]) * amount,
        first[3] + (second[3] - first[3]) * amount, 1 }
end
-- The MSUF Forever look's colors: with them the picker accent is the border.
local FOREVER_LOOK = NS.DamageMeterLookPresets[NS.DamageMeterLook.FOREVER]
local function MenuPalette()
    local config = M.config
    local look = NS.DamageMeterDropdownLooks[config.dropdownStyle]
    local c = NS.DamageMeterLookPresets[look] or config
    local br, bg, bb = S.RGB(c.bgColor)
    local hr, hg, hb = S.RGB(c.headerColor)
    local rr, rg, rb = S.RGB(c.borderColor)
    local tr, tg, tb = S.RGB(c.titleColor)
    local ar, ag, ab = S.RGB(c.barColor)
    local background, header, text = { br, bg, bb }, { hr, hg, hb }, { tr, tg, tb }
    local border = { rr, rg, rb }
    local accent
    if c.borderColor == FOREVER_LOOK.borderColor and c.barColor == FOREVER_LOOK.barColor then
        accent = border
    elseif NS.Client.isForever and c.barColor == "598ccc" then
        accent = { .95, .74, .36 }
    else
        accent = { ar, ag, ab }
    end
    if rr + rg + rb < .24 then border = MixColor(background, text, .28) end
    local idle = MixColor(background, header, .8)
    return {
        accent = accent,
        text = text,
        border = border,
        panel = { br, bg, bb, max(.94, c.bgAlpha / 100) },
        idle = idle,
        hover = MixColor(idle, accent, .14),
        selected = MixColor(idle, accent, .30)
    }
end
local function TypeTileStyle(button, palette, selected, hovered)
    local color = selected and palette.selected or hovered and palette.hover or palette.idle
    button.bg:SetColorTexture(unpack(color))
    button.accent:SetColorTexture(palette.accent[1], palette.accent[2], palette.accent[3],
        selected and 1 or hovered and .85 or .48)
    local text = palette.text
    local opacity = selected and 1 or .9
    button.label:SetTextColor(text[1] * opacity, text[2] * opacity, text[3] * opacity)
end
function D.HideTypeMenu()
    local panel = D.typePanel
    if not panel then return end
    panel:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    panel:Hide()
    panel.win, panel.owner = nil, nil
end

local function TypePicked(button, mouseButton)
    local panel = button:GetParent()
    if mouseButton == "RightButton" then
        if D.ToggleFavorite(button.meterType) then D.LayoutFavorites(panel) end
        return
    end
    local win = panel.win
    D.HideTypeMenu()
    if win then D.SetWindowType(win, button.meterType) end
end
local function TypeEntered(button)
    local panel = button:GetParent()
    if not panel.win then return end
    TypeTileStyle(button, panel.palette, panel.win.meterType == button.meterType, true)
end
local function TypeLeft(button)
    local panel = button:GetParent()
    if not panel.win then return end
    TypeTileStyle(button, panel.palette, panel.win.meterType == button.meterType, false)
end
local function TypeOutside(panel, event, button)
    if event == "GLOBAL_MOUSE_DOWN" and not panel:IsMouseOver() then
        -- The header button toggles on release. Other owners open by right click.
        if Public(button) and button == "LeftButton" and panel.owner == panel.win.buttons.type and panel.owner:IsMouseOver() then return end
        D.HideTypeMenu()
    end
end
local function TypeFontString(parent)
    local fontString = S.CreateFontString(parent, nil, "OVERLAY")
    -- A new FontString has no font: SetText before SetFont raises in WoW.
    -- OpenTypeMenu applies the configured meter font after panel creation.
    S.SetFont(fontString, nil, 11, "")
    return fontString
end

local function PickerButton(panel, label, glyph)
    local button = S.CreateFrame("Button", nil, panel)
    button:SetSize(TYPE_TILE, TYPE_ROW)
    button.bg = S.CreateTexture(button, nil, "BACKGROUND")
    button.bg:SetAllPoints(button)
    button.accent = S.CreateTexture(button, nil, "ARTWORK")
    button.accent:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    button.accent:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    button.accent:SetWidth(2)
    button.label = TypeFontString(button)
    button.label:SetPoint("LEFT", button, "LEFT", 9, 0)
    button.label:SetPoint("RIGHT", button, "RIGHT", -14, 0)
    button.label:SetJustifyH("LEFT")
    button.label:SetWordWrap(false)
    button.label:SetText(label)
    button.arrow = TypeFontString(button)
    button.arrow:SetPoint("RIGHT", button, "RIGHT", -5, 0)
    button.arrow:SetText(glyph)
    return button
end

-- One meter type tile: the index-th of its group, two per row below y.
local function TypeTile(panel, index, meterType, y, collection)
    local button = PickerButton(panel, D.TypeName(meterType), ">")
    button.meterType, button.groupIndex, button.baseY = meterType, index, y
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetPoint("TOPLEFT", panel, "TOPLEFT", TYPE_PAD + ((index - 1) % 2) * (TYPE_TILE + TYPE_GAP),
        y - math.floor((index - 1) / 2) * (TYPE_ROW + TYPE_GAP))
    button:SetScript("OnClick", TypePicked)
    button:SetScript("OnEnter", TypeEntered)
    button:SetScript("OnLeave", TypeLeft)
    local tiles = collection or panel.buttons
    tiles[meterType] = button
    return button
end
D.CreateTypeTile, D.StyleTypeTile = TypeTile, TypeTileStyle

local function SessionLabel(value)
    if value == D.SESSION.OVERALL then return S.BlizzardText("DAMAGE_METER_OVERALL_SESSION", "Overall") end
    return S.BlizzardText("DAMAGE_METER_CURRENT_SESSION", "Current fight")
end

local function PaintSessionChoice(button, hovered)
    local panel = button:GetParent()
    local win = panel.win
    if win then TypeTileStyle(button, panel.palette, not win.sessionID and win.cfgSession == button.sessionChoice, hovered) end
end

local function ChooseSession(button)
    local win = button:GetParent().win
    if not win then return end
    D.HideTypeMenu()
    D.SetWindowSession(win, button.sessionChoice)
end

local function SessionTile(panel, value, glyph, x)
    local button = PickerButton(panel, SessionLabel(value), glyph)
    button.sessionChoice = value
    button:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", x, 36)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", ChooseSession)
    button:SetScript("OnEnter", function(tile) PaintSessionChoice(tile, true) end)
    button:SetScript("OnLeave", function(tile) PaintSessionChoice(tile, false) end)
    return button
end

-- Blizzard's three groups, each a heading above its tiles; returns the
-- height they take.
local function AddTypeGroups(panel)
    local y = -TYPE_PAD
    for groupIndex, group in ipairs(GROUPS) do
        local heading = TypeFontString(panel)
        heading.baseY = y
        heading:SetPoint("TOPLEFT", panel, "TOPLEFT", TYPE_PAD, y)
        heading:SetText(S.BlizzardText(group[1], group[2]))
        heading:SetJustifyH("LEFT")
        panel.headings[groupIndex] = heading
        y = y - TYPE_HEADING
        for index, meterType in ipairs(group[3]) do TypeTile(panel, index, meterType, y) end
        y = y - math.ceil(#group[3] / 2) * (TYPE_ROW + TYPE_GAP) - 5
    end
    return -y + TYPE_PAD - 5
end

local function EnsureTypePanel()
    local panel = D.typePanel
    if panel then return panel end
    panel = S.CreateFrame("Frame", nil, UIParent)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetScript("OnEvent", TypeOutside)
    -- Also when the whole UI hides around it: the picker would come back deaf to a click elsewhere.
    panel:SetScript("OnHide", D.HideTypeMenu)
    panel.buttons, panel.headings = {}, {}
    panel.sessionButtons = {
        SessionTile(panel, D.SESSION.CURRENT, "C", TYPE_PAD),
        SessionTile(panel, D.SESSION.OVERALL, "O", TYPE_PAD + TYPE_TILE + TYPE_GAP),
    }
    panel.bg = S.CreateTexture(panel, nil, "BACKGROUND")
    panel.bg:SetAllPoints(panel)
    panel.bg:SetColorTexture(.055, .062, .067, .97)
    -- OpenTypeMenu paints the plate and places the 1-pixel outline (S.PlaceEdges).
    panel.edges = {}
    for i = 1, 4 do panel.edges[i] = S.CreateTexture(panel, nil, "BORDER") end
    panel.baseHeight = AddTypeGroups(panel)
    panel:SetSize(TYPE_WIDTH, panel.baseHeight)
    panel:Hide()
    D.typePanel = panel
    return panel
end
function D.OpenTypeMenu(win, owner)
    S.CloseStyledContextMenu()
    local panel = EnsureTypePanel()
    if panel:IsShown() and panel.win == win and panel.owner == owner then
        D.HideTypeMenu()
        return
    end
    panel.win, panel.owner = win, owner
    panel.palette = MenuPalette()
    panel.bg:SetColorTexture(unpack(panel.palette.panel))
    local border = panel.palette.border
    S.PlaceEdges(panel.edges, panel, 1, border[1], border[2], border[3], 1)
    if panel.styleGen ~= M.styleGen then
        panel.styleGen = M.styleGen
        for _, heading in ipairs(panel.headings) do D.FontStyle(heading, 11, "details") end
        for _, button in pairs(panel.buttons) do
            D.FontStyle(button.label, 11, "details")
            D.FontStyle(button.arrow, 11, "details")
        end
    end
    for _, heading in ipairs(panel.headings) do heading:SetTextColor(unpack(panel.palette.accent)) end
    for meterType, button in pairs(panel.buttons) do
        TypeTileStyle(button, panel.palette, win.meterType == meterType, false)
        button.arrow:SetTextColor(unpack(panel.palette.accent))
    end
    local sessions = win.meterType ~= D.THREAT
    panel.sessionHeight = sessions and TYPE_ROW + TYPE_GAP or 0
    for _, button in ipairs(panel.sessionButtons) do
        button:SetShown(sessions)
        if sessions then
            D.FontStyle(button.label, 11, "details")
            D.FontStyle(button.arrow, 11, "details")
            button.arrow:SetTextColor(unpack(panel.palette.accent))
            PaintSessionChoice(button, false)
        end
    end
    D.LayoutFavorites(panel)
    panel:ClearAllPoints()
    local x, y = GetCursorPosition()
    local scale = panel:GetEffectiveScale()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if owner == win.buttons.type then
        local gap = (owner:GetWidth() + 4) * owner:GetEffectiveScale()
        if x + gap + panel:GetWidth() * scale < width * scale then x = x + gap else x = x - gap - panel:GetWidth() * scale end
    end
    panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", max(8, min(x / scale, width - panel:GetWidth() - 8)),
        max(8, min(y / scale, height - panel:GetHeight() - 8)))
    panel:RegisterEvent("GLOBAL_MOUSE_DOWN")
    panel:Show()
end

local function SessionSelected(data) return not data.win.sessionID and data.win.cfgSession == data.value end
local function SessionChosen(data) D.SetWindowSession(data.win, data.value, nil, nil) end
local function PinSelected(data) return data.win.sessionID == data.id end
local function PinChosen(data) D.SetWindowSession(data.win, D.SESSION.CURRENT, data.id, data.duration) end
local previewFights = { { sessionID = 1, durationSeconds = 43 }, { sessionID = 2, durationSeconds = 128 },
    { sessionID = 3, durationSeconds = 76 } }
-- An entry greyed for combat says why on hover (Blizzard's menu and S.StyledContextMenu both take SetTooltip).
local function CombatReason(tooltip) tooltip:AddLine(S.Text("Not available in combat."), 1, 1, 1) end
local function CombatLocked(item)
    item:SetEnabled(false)
    item:SetTooltip(CombatReason)
end

-- The 20 most recent fights (oldest first), then Current and Overall.
local function SessionMenu(_, root, win)
    if not win.menuPreview and win.meterType ~= D.THREAT then
        local locked = M.inCombat or NS.IsCombatLocked()
        local summary = root:CreateButton(S.Text("Fight summary"), D.OpenFightSummary, win)
        if locked then CombatLocked(summary) end
        local compare = root:CreateButton(S.Text("Compare pulls"), D.OpenPullCompare, win)
        if locked then CombatLocked(compare) end
        root:CreateDivider()
    end
    local list = win.menuPreview and previewFights or C_DamageMeter.GetAvailableCombatSessions()
    local count = D.Count(list)
    if count > 0 then
        for i = max(1, count - 19), count do
            local entry = list[i]
            local id = type(entry) == "table" and entry.sessionID
            if Finite(id) then
                local name, duration = entry.name, entry.durationSeconds
                if not Public(name) or type(name) ~= "string" or name == "" then
                    name = format(S.BlizzardText("DAMAGE_METER_COMBAT_NUMBER", "Fight %d"), id)
                end
                if Finite(duration) and duration > 0 then name = format("%s [%s]", name, D.Clock(duration)) else duration = nil end
                root:CreateRadio(name, PinSelected, PinChosen, { win = win, id = id, duration = duration })
            end
        end
        root:CreateDivider()
    end
    local data = Choices(win)
    root:CreateRadio(SessionLabel(D.SESSION.CURRENT), SessionSelected, SessionChosen, data.current)
    root:CreateRadio(SessionLabel(D.SESSION.OVERALL), SessionSelected, SessionChosen, data.overall)
end

-- Every per-window key of the catalog (window 1 section) moves on close.
function D.WindowSuffixes()
    local list = D.suffixes
    if list then return list end
    list = {}
    for _, rule in ipairs(S.catalog[M.id].controls) do
        if rule.window == 1 then list[#list + 1] = rule.key:sub(3) end
    end
    D.suffixes = list
    return list
end

local function RemovalValues(c, index, count)
    local rules, values = S.catalog[M.id].rules, { windowCount = count - 1 }
    for slot = index, count do
        local to, from = D.KEYS[slot], "w" .. (slot + 1)
        for _, suffix in ipairs(D.WindowSuffixes()) do
            local key = to[suffix] or ("w" .. slot .. suffix)
            if slot < count then values[key] = c[from .. suffix] else values[key] = rules[key].default end
        end
        local parent = slot < count and D.AnchorParent(slot + 1)
        if parent and parent.index == index then
            values[to.AnchorWindow] = 1
            values[to.X], values[to.Y] = D.WindowScreenPosition(D.windows[slot + 1])
        elseif parent and parent.index > index then
            values[to.AnchorWindow] = parent.index
        end
    end
    if c.timerWindow >= index and c.timerWindow <= count then values.timerWindow = c.timerWindow - 1 end
    return values
end

local function ShiftEdited(index, count)
    local state = S.ModuleState(M.id)
    local edited = state and state.edited
    if type(edited) ~= "table" then return end
    for slot = index, count do
        local to, from = "w" .. slot, "w" .. (slot + 1)
        for _, suffix in ipairs(D.WindowSuffixes()) do
            edited[to .. suffix] = slot < count and edited[from .. suffix] or nil
        end
    end
end

local windowRemovals = 0

-- Refresh reuses these objects in their new slots, including their pinned fights.
function D.CloseWindow(win)
    if not M.active or M.inCombat or NS.InCombat() then return false end
    local c, index, list = M.config, win.index, D.windows
    local count = c.windowCount
    if index < 2 or index > count or list[index] ~= win then return false end
    local values = RemovalValues(c, index, count)
    for slot = index, count - 1 do
        local moved = list[slot + 1]
        list[slot] = moved
        if moved then moved.index = slot end
    end
    list[count], win.index = win, count
    if not S.SetMany(M.id, values) then
        for slot = count, index + 1, -1 do
            local moved = list[slot - 1]
            list[slot] = moved
            if moved then moved.index = slot end
        end
        list[index], win.index = win, index
        return false
    end
    -- The minimap stores Off followed by the numbered slots. Keep it
    -- attached to the same window when slots are compacted.
    if M.editClosedWindow == win then M.editClosedWindow = nil end
    local map = S.Config("minimap")
    local selected = map and map.meterWindow
    if selected and selected > index and selected <= count + 1 then
        S.Set("minimap", "meterWindow", selected == index + 1 and 1 or selected - 1)
    end
    ShiftEdited(index, count)
    if M.loginPicks then M.loginPicks[win] = nil end
    windowRemovals = windowRemovals + 1
    D.SetShown(win, false)
    win.cfgType, win.cfgSession, win.sessionID, win.pinDuration = nil, nil, nil, nil
    D.ClearTarget(win)
    -- SetMany refreshed before the removal was final. A reduced slot can still own a wipe.
    if win.overlay then
        win.overlay, M.overlaid = nil, false
        for i = 1, D.MAX do
            local other = list[i]
            if other and other.cfgType and other.overlay then M.overlaid = true break end
        end
        if not M.overlaid then D.UpdateEvents() end
    elseif M.expireOnly then
        D.UpdateEvents()
    end
    return true
end

-- Capture the target before asking; closing and reopening a slot can reuse its frame.
function S.DamageMeterPrepareCloseWindow(index)
    local win = M.active and D.windows[index]
    if not win or index < 2 or index > M.config.windowCount then return end
    local c, count, removals = M.config, M.config.windowCount, windowRemovals
    return function()
        if c ~= M.config or count ~= c.windowCount or removals ~= windowRemovals then return false end
        return D.CloseWindow(win)
    end
end

local function KeyChecked(data) return M.config[D.KEYS[data.win.index][data.suffix]] == true end
local function KeyToggled(data)
    local key = D.KEYS[data.win.index][data.suffix]
    if not NS.IsCombatLocked() then S.Set(M.id, key, not M.config[key]) end
end
local function NewWindow()
    local count = M.config.windowCount
    if count < D.MAX and not NS.IsCombatLocked() then S.Set(M.id, "windowCount", count + 1) end
end
local function CloseChosen(win) D.CloseWindow(win) end
local function OpenOptions() S.Open(M.id) end
local function SettingsMenu(_, root, win)
    local c, data, rules, keys = M.config, Choices(win), S.catalog[M.id].rules, D.KEYS[win.index]
    local locked = M.inCombat or NS.IsCombatLocked()
    local item = root:CreateCheckbox(S.BlizzardText("DAMAGE_METER_LOCK_WINDOW", rules[keys.Locked].label), KeyChecked, KeyToggled,
        data.keys.Locked)
    if locked then CombatLocked(item) end
    if win.meterType ~= D.THREAT then
        item = root:CreateCheckbox(S.Text(rules[keys.OwnSpells].label), KeyChecked, KeyToggled, data.keys.OwnSpells)
        if locked then CombatLocked(item) end
    end
    root:CreateDivider()
    for _, suffix in ipairs(HIDES) do
        item = root:CreateCheckbox(S.Text(rules[keys[suffix]].label), KeyChecked, KeyToggled, data.keys[suffix])
        if locked then CombatLocked(item) end
    end
    root:CreateDivider()
    D.ReportMenu(root, win)
    if win.index == 1 then
        item = root:CreateButton(S.BlizzardText("DAMAGE_METER_SHOW_NEW_WINDOW", "New window"), NewWindow)
        if locked then CombatLocked(item) elseif c.windowCount >= D.MAX then item:SetEnabled(false) end
    else
        item = root:CreateButton(S.BlizzardText("DAMAGE_METER_HIDE_WINDOW", "Close window"), CloseChosen, win)
        if locked then CombatLocked(item) elseif c[keys.Locked] then item:SetEnabled(false) end
    end
    item = root:CreateButton(S.Text("Open settings"), OpenOptions)
    if locked then CombatLocked(item) end
end

local function ResetNow()
    C_DamageMeter.ResetAllCombatSessions()
end
-- Resets every tracked fight. Confirms first unless skipConfirm or the
-- confirmReset setting is off. The question is Blizzard's generic
-- confirmation (S.Confirm, MSUF_Suite_Modules/Dialogs.lua): StaticPopupDialogs
-- is Blizzard's table, read by its own dialog code, so the Suite adds no
-- entry to it. The label is the format's argument, never part of the format.
local RESET_QUESTION = "damageMeterReset"
function S.DamageMeterReset(skipConfirm)
    local config = M.config or S.Config("damageMeter")
    if skipConfirm or not config.confirmReset then
        ResetNow()
        return true
    end
    S.Confirm(RESET_QUESTION, {
        text = "%s?", text_arg1 = S.BlizzardText("DAMAGE_METER_RESET_ALL_SESSIONS", "Reset all sessions"),
        acceptText = S.Text("Reset"), cancelText = S.BlizzardText("CANCEL", "Cancel"),
        callback = ResetNow,
    })
    return true
end

function D.OpenDropdown(owner, generator, win)
    D.HideTypeMenu()
    if M.config.dropdownStyle ~= NS.DamageMeterDropdownStyle.ORIGINAL then
        return S.StyledContextMenu(owner, MenuPalette(), generator, win)
    end
    return S.ContextMenu(owner, generator, win)
end

function S.DamageMeterOpenPreviewFight(win, owner, refresh)
    if not win.menuPreview or win.meterType == D.THREAT then return end
    win.refreshFightPreview = refresh
    D.OpenDropdown(owner, SessionMenu, win)
end

local menus = { session = SessionMenu, settings = SettingsMenu }
function D.HeaderButtonClick(button)
    local win, kind = button.win, button.kind
    if kind == "sessionToggle" then
        D.ToggleWindowSession(win)
        if GameTooltip:GetOwner() == button then GameTooltip:SetText(SessionLabel(NextSession(win))) end
        return
    end
    if kind == "reset" then
        S.DamageMeterReset(false)
        return
    end
    if kind == "type" then
        D.OpenTypeMenu(win, button)
        return
    end
    if kind == "target" then D.OpenTargetMenu(win, button) return end
    D.OpenDropdown(button, menus[kind], win)
end

local function ButtonLabel(kind)
    local rules = S.catalog[M.id].rules
    if kind == "target" then return S.Text("Filter damage by target") end
    if kind == "type" then return S.Text(rules.w1Type.label) end
    if kind == "session" then return S.Text(rules.w1Session.label) end
    if kind == "reset" then return S.BlizzardText("DAMAGE_METER_RESET_ALL_SESSIONS", "Reset all sessions") end
    return S.Text("Window settings")
end
function D.HeaderButtonEnter(button)
    D.HoverEnter(button)
    if NS.Safety.IsForbidden(GameTooltip) then return end
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(button.kind == "sessionToggle" and SessionLabel(NextSession(button.win)) or ButtonLabel(button.kind))
    GameTooltip:Show()
end

function D.HeaderButtonLeave(button)
    NS.Safety.HideOwnedTooltip(button)
    D.HoverLeave(button)
end
