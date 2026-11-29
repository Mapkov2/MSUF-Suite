local _, P = ...
local S, D = P.Suite, P.DamageMeter
local M = D.M
local CLASS = { "WARRIOR", "MAGE", "PALADIN", "PRIEST", "DRUID" }
local SPEC = { 132355, 135932, 135920, 135940, 136096 }
local sample = { maxAmount = 125000, totalAmount = 440000 }
local sources = {}
for i = 1, #CLASS do
    sources[i] = { name = S.Text("Player %d"):format(i), classFilename = CLASS[i],
        specIconID = SPEC[i], totalAmount = 125000 - (i - 1) * 18000,
        amountPerSecond = 12500 - (i - 1) * 1800, deathTimeSeconds = 95 - i,
        percent = 100 - (i - 1) * 16, points = 125000 - (i - 1) * 18000, rank = i }
end
local settings = {}
-- When disabled, compile the same authoritative configuration into the
-- ordinary style cache. This never enables the module or swaps its state.
local function Style()
    if M.active then return end
    local c, changed = S.Config("damageMeter"), M.style == nil
    for key in pairs(S.catalog.damageMeter.rules) do
        if settings[key] ~= c[key] then settings[key], changed = c[key], true end
    end
    if M.style and c.iconSkin ~= "CUSTOM" then
        changed = changed or M.style.iconSkin ~= P.NS.HostBridge.IconSkinLook(c.iconSkin)
    end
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
    win.menuPreview = true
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
    for i = 1, #CLASS do
        local row = D.CreateRow(win.body, win, "list")
        Passive(row, D.listScripts)
        win.rows[i] = row
    end
    parent.damageMeterMenuPreview = win
    return win
end

local function Details(win, enabled)
    if not enabled then
        if win.panel then win.panel:Hide() end
        return
    end
    local panel = D.EnsurePanel(win)
    Passive(panel, D.panelScripts)
    for _, button in ipairs({ panel.targetsTab, panel.spellsTab }) do
        button:SetScript("OnClick", nil)
    end
    D.StyleBreakdownPanel(win)
    panel.title:SetText(S.Text("Targets"))
    panel.back:Hide()
    panel.targetsTab:Hide()
    panel.spellsTab:Hide()
    panel.message:Hide()
    for i = 1, #CLASS do
        local row = win.bdRows[i]
        if not row then
            row = D.CreateRow(panel, win, "spell")
            Passive(row, D.spellScripts)
            win.bdRows[i] = row
        end
        D.AnchorRow(row, panel, i + 1)
        D.StyleRow(row)
        D.PaintSource(row, sources[i], i, sample, win)
        row:SetShown(i < win.capacity)
    end
    panel:Show()
end

local function PreviewFight(win)
    if win.meterType == D.THREAT then
        win.title:SetText(D.TypeName(win.meterType))
        win.buttons.session.label:SetText(S.BlizzardText("DAMAGE_METER_CURRENT_SESSION_SHORT", "C"))
    else
        D.UpdateTitle(win)
    end
    D.SetTimerText(win, M.style.headerClock and not win.overall and (win.previewDuration or 95) or nil)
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

function S.DamageMeterDrawMenuPreview(parent, index, details)
    Style()
    local win = parent.damageMeterMenuPreview or Create(parent, index)
    details = details == true
    if win.index ~= index or win.styleGen ~= M.styleGen or win.detailsSample ~= details then
        win.detailsSample = details
        local c, keys = M.config, D.KEYS[index]
        local savedSession = c[keys.Session]
        if win.index ~= index or win.savedPreviewSession ~= savedSession then
            win.savedPreviewSession, win.cfgSession = savedSession, savedSession
            win.sessionID, win.previewDuration = nil, nil
            win.overall = savedSession == D.SESSION.OVERALL
        end
        win.index, win.meterType = index, c[keys.Type] - 1
        -- The page fits the stage to the window at its own scale.
        win.previewZoom = c[keys.Scale] / 100
        win.frame:SetSize(c[keys.Width], (D.WindowHeight(win)))
        D.StyleWindowLayout(win)
        D.LayoutMenuTimer(win, parent)
        PreviewFight(win)
        -- Turning smooth fill on shows it: the bars ease in from empty.
        if M.style.smoothFill and not win.smoothShown then
            for _, row in ipairs(win.rows) do row.bar:SetValue(0) end
        end
        win.smoothShown = M.style.smoothFill
        for i, row in ipairs(win.rows) do
            D.AnchorRow(row, win.body, i)
            D.StyleRow(row)
            D.PaintSource(row, sources[i], i, sample, win)
            row:SetShown(i <= win.capacity)
        end
        Details(win, details)
        win.status:Hide()
        win.frame:Show()
    end
    return win
end
