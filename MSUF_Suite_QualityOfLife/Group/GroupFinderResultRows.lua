local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local Rules, Data = P.GroupFinderRules, P.GroupFinderResultData
-- Suite marks on Blizzard's listing rows: the leader's score, battle res and
-- Bloodlust icons and a veil over a listing that fails a client-side rule.
-- Rows cannot be removed without taint, so they are dimmed, never hidden.
-- Each pooled row gets one overlay of ours; no field is written on a row.
local Rows = { state = {} }
P.GroupFinderResultRows = Rows
local overlays = setmetatable({}, { __mode = "k" })
local visible = false
local ICONS = { battleRes = "Interface\\Icons\\Spell_Nature_Reincarnation", bloodlust = "Interface\\Icons\\Spell_Nature_BloodLust" }
-- The panel's battle res and Bloodlust filters show the same marks.
Rows.ICONS = ICONS
local ICON_X = { battleRes = -62, bloodlust = -48 }

local function Overlay(row)
    local overlay = S.CreateFrame("Frame", nil, row)
    overlay:SetAllPoints(row)
    overlay:SetFrameLevel(row:GetFrameLevel() + 8)
    overlay:EnableMouse(false)
    local veil = S.CreateTexture(overlay, nil, "OVERLAY")
    veil:SetPoint("TOPLEFT", 3, -2)
    veil:SetPoint("BOTTOMRIGHT", -3, 0)
    veil:SetColorTexture(0, 0, 0, .55)
    overlay.veil = veil
    -- The strip above Blizzard's role icons, right of the title, is empty.
    local score = S.CreateFontString(overlay, nil, "OVERLAY")
    S.SetFont(score, nil, 11, "OUTLINE")
    score:SetJustifyH("RIGHT")
    score:SetSize(36, 12)
    score:SetPoint("TOPRIGHT", -8, -3)
    overlay.score = score
    for kind, texture in pairs(ICONS) do
        local icon = S.PrepareIconTexture(S.CreateTexture(overlay, nil, "OVERLAY"), true)
        icon:SetTexture(texture)
        icon:SetSize(12, 12)
        icon:SetPoint("TOPRIGHT", ICON_X[kind], -3)
        overlay[kind] = icon
    end
    overlays[row] = overlay
    return overlay
end

local function ScoreColor(score)
    local color = C_ChallengeMode.GetDungeonScoreRarityColor(score)
    local r, g, b = S.PublicField(color, "r"), S.PublicField(color, "g"), S.PublicField(color, "b")
    if S.Finite(r) and S.Finite(g) and S.Finite(b) then return r, g, b end
    return 1, 1, 1
end

local function ListingAge(overlay, listedAt, state)
    local now = state.ageNow
    local text = overlay.age
    if not listedAt or not now then
        if text then text:Hide() end
        return
    end
    if not text then
        text = S.CreateFontString(overlay, nil, "OVERLAY")
        S.SetFont(text, nil, 10, "OUTLINE")
        text:SetPoint("TOPRIGHT", -78, -3)
        text:SetTextColor(.75, .83, .91)
        overlay.age = text
    end
    local minutes = math.max(0, math.floor((now - listedAt) / 60))
    local due = listedAt + (minutes + 1) * 60
    if not state.deadline or due < state.deadline then state.deadline = due end
    text:SetText(minutes == 0 and "<1m" or minutes .. "m")
    text:Show()
end

local function Paint(row, state)
    local overlay, applied = overlays[row], row.isApplication
    -- Own sign-ups keep Blizzard's spinner and cancel button uncovered.
    local data = not state.off and S.Public(applied) and not applied and Data.Read(row.resultID, state.historyOnly, state.ageNow)
    if not data then
        if overlay then overlay:Hide() end
        return
    end
    overlay = overlay or Overlay(row)
    if state.ageNow or overlay.age then ListingAge(overlay, data.listedAt, state) end
    local details = state.config.listingMarks
    -- A score of 0 is no score: a column of zeros would read as a defect.
    local score = details and data.score and data.score > 0
    overlay.score:SetShown(score)
    if score then
        overlay.score:SetText(math.floor(data.score))
        overlay.score:SetTextColor(ScoreColor(data.score))
    end
    for kind in pairs(ICONS) do
        overlay[kind]:SetShown(details and Rules.Brings(data.classes, data.complete, kind) == true)
    end
    if state.config.history and not overlay.history then
        local mark = S.CreateTexture(overlay, nil, "OVERLAY")
        mark:SetPoint("TOPLEFT", 3, -3)
        mark:SetPoint("BOTTOMLEFT", 3, 3)
        mark:SetWidth(3)
        mark:SetColorTexture(1, .72, .12, 1)
        overlay.history = mark
    end
    if overlay.history then overlay.history:SetShown(state.config.history == true and P.GroupFinderStatistics.Previous(data.guid) ~= nil) end
    overlay.veil:SetShown(not state.historyOnly and state.config.filters and Rules.Fails(data, state.config, state.me))
    overlay:Show()
    visible = true
end

-- True while either marks or a client-side filter rule can paint onto rows.
function Rows.Active(config)
    return config ~= nil and (config.history == true or config.listingMarks == true or config.listingAge == true
        or (config.filters == true and Rules.Active(config)))
end

-- Recomputes the shared paint state: one lockdown check per batch repaint and
-- one per row Blizzard updates (the hook path), so a state never goes stale.
-- Listings turn secret in chat messaging lockdown; then nothing is shown.
local function Prepare(config)
    local state = Rows.state
    state.config = config
    state.off = NS.ChatLocked()
        or LFGListFrame.CategorySelection.selectedCategory ~= GROUP_FINDER_CATEGORY_ID_DUNGEONS
    state.ageNow = not state.off and config.listingAge and GetTime() or nil
    state.historyOnly = not config.listingMarks and not (config.filters and Rules.Active(config))
    state.me = not state.off and not state.historyOnly and Data.Me() or nil
end

local function PaintPrepared(row) Paint(row, Rows.state) end

-- hooksecurefunc("LFGListSearchEntry_Update"): runs after Blizzard filled the
-- row. Pooled rows start hidden in 12.2, so the row's shown state is not asked.
function Rows.Paint(row)
    if not Rows.shown then return end
    if not Rows.Active(Rows.state.config) then
        if visible then Rows.HideAll() end
        return
    end
    local due = Rows.state.deadline
    Prepare(Rows.state.config)
    Paint(row, Rows.state)
    return due ~= Rows.state.deadline
end

function Rows.Repaint(config)
    Rows.state.config, Rows.state.deadline = config, nil
    if not Rows.Active(config) then
        if visible then Rows.HideAll() end
        Rows.state.off, Rows.state.me = true, nil
        return
    end
    Prepare(config)
    LFGListFrame.SearchPanel.ScrollBox:ForEachFrame(PaintPrepared)
end

-- Matches and listings in the current result list while a client-side rule is
-- on, else nil.
function Rows.Count()
    local state, panel = Rows.state, LFGListFrame.SearchPanel
    local results = panel.results
    if state.off or not state.config.filters or not Rules.Active(state.config) or not S.Public(panel.searching)
        or panel.searching or type(results) ~= "table" then return nil end
    local match = 0
    for _, id in ipairs(results) do
        if not Rules.Fails(Data.Read(id, false, state.ageNow), state.config, state.me) then match = match + 1 end
    end
    return match, #results
end

function Rows.HideAll()
    visible = false
    for _, overlay in pairs(overlays) do overlay:Hide() end
end
