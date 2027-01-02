local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local Rules, Data, Stats = P.GroupFinderRules, P.GroupFinderResultData, P.GroupFinderStatistics
-- Suite marks on Blizzard's listing rows: the leader's score, battle res and
-- Bloodlust icons and a veil over a listing that fails a client-side rule.
-- Leave Blizzard's data provider and row geometry alone. Only an explicit
-- decline can be covered with a click-to-reveal button.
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

-- Blizzard sets isApplication on finished rows too. Never obstruct an
-- application spinner, cancel action or invite, even on a reused result ID.
local function Declined(data, id, state, pass)
    if not state.now or not data or not data.listed then return end
    local record = Stats.Declined(data.guid, state.now)
    if not record then return end
    -- Only the count immediately following a repaint may reuse its check.
    -- Pooled row hooks always validate the live listing.
    if pass and record.pass == pass and record.resultID == id then return record.confirmed and record or nil end
    -- A pooled row may acquire a new party before its update event drops
    -- the cached result. Verify the identity only on a rejection hit.
    local info = C_LFGList.GetSearchResultInfo(id)
    local guid = S.PublicText(S.PublicField(info, "partyGUID"))
    local gone = guid and info.isDelisted
    if guid ~= data.guid or not S.Public(gone) or gone ~= false then
        Data.Drop(id)
        return nil, true
    end
    local _, status, pending = C_LFGList.GetApplicationInfo(id)
    local confirmed = S.Public(pending) and not pending and S.Public(status) and (status == "declined" or status == "none")
    if pass then record.pass, record.resultID, record.confirmed = pass, id, confirmed end
    if confirmed then
        if not state.deadline or record.expires < state.deadline then state.deadline = record.expires end
        return record
    end
end

local function Reveal(button)
    if button.record then button.record.revealed = true end
    button:Hide()
end

local function Cover(overlay)
    local button = S.CreateFrame("Button", nil, overlay)
    button:SetAllPoints(overlay)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", Reveal)
    local fill = S.CreateTexture(button, nil, "BACKGROUND")
    fill:SetAllPoints(button)
    fill:SetColorTexture(.09, .06, .07, 1)
    local label = S.CreateFontString(button, nil, "OVERLAY")
    S.SetFont(label, nil, 12, "")
    label:SetPoint("LEFT", 6, 0)
    label:SetPoint("RIGHT", -6, 0)
    label:SetJustifyH("CENTER")
    label:SetTextColor(1, .72, .68)
    label:SetText(S.Text("Declined · Click to show"))
    overlay.cover = button
    return button
end

local function History(overlay, previous, declined, hide)
    local mark = overlay.history
    if not mark then
        mark = S.CreateTexture(overlay, nil, "OVERLAY")
        mark:SetPoint("TOPLEFT", 3, -3)
        mark:SetPoint("BOTTOMLEFT", 3, 3)
        overlay.history = mark
    end
    if (previous or declined) and mark.red ~= (declined ~= nil) then
        mark.red = declined ~= nil
        mark:SetWidth(mark.red and 5 or 3)
        if mark.red then mark:SetColorTexture(1, .22, .18, 1) else mark:SetColorTexture(1, .72, .12, 1) end
    end
    mark:SetShown(previous ~= nil or declined ~= nil)
    if hide and declined and not declined.revealed then
        local button = overlay.cover or Cover(overlay)
        button.record = declined
        button:Show()
    elseif overlay.cover then
        overlay.cover.record = nil
        overlay.cover:Hide()
    end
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

local function Paint(row, state, pass)
    local overlay, applied = overlays[row], row.isApplication
    local data = not state.off and S.Public(applied) and (not applied or state.now)
        and Data.Read(row.resultID, applied or state.historyOnly, state.ageNow)
    local declined, stale = Declined(data, row.resultID, state, pass)
    if not data or stale or not declined and (applied or state.historyOnly and not state.config.history and not state.ageNow) then
        if overlay then overlay.expires = nil; overlay:Hide() end
        return
    end
    overlay = overlay or Overlay(row)
    overlay.expires = declined and declined.expires
    if state.ageNow or overlay.age then ListingAge(overlay, not applied and data.listedAt, state) end
    local details = not applied and state.config.listingMarks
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
    local previous = state.config.history and Stats.Previous(data.guid) or nil
    if state.config.history or declined or overlay.history then History(overlay, previous, declined, state.hideDeclined) end
    overlay.veil:SetShown(not applied and state.rules and Rules.Fails(data, state.config, state.me))
    overlay:Show()
    visible = true
end

-- True while either marks or a client-side filter rule can paint onto rows.
function Rows.Active(config)
    return config ~= nil and (config.history == true or config.listingMarks == true or config.listingAge == true
        or (config.filters == true and (config.hideDeclined or Rules.Active(config))))
end

-- Recomputes the shared paint state: one lockdown check per batch repaint and
-- one per row Blizzard updates (the hook path), so a state never goes stale.
-- Listings turn secret in chat messaging lockdown; then nothing is shown.
local function Prepare(config)
    local state = Rows.state
    state.config = config
    state.off = NS.ChatLocked()
        or LFGListFrame.CategorySelection.selectedCategory ~= GROUP_FINDER_CATEGORY_ID_DUNGEONS
    local hide = config.filters and config.hideDeclined
    state.rules = config.filters and Rules.Active(config)
    state.now = nil
    if not state.off and (config.history or config.listingMarks or hide) then state.now = Stats.DeclineTime() end
    state.hideDeclined = hide and state.now ~= nil
    state.ageNow = not state.off and config.listingAge and GetTime() or nil
    state.off = state.off or not (config.history or config.listingMarks or state.ageNow or state.rules or state.hideDeclined)
    state.historyOnly = not config.listingMarks and not state.rules
    state.me = not state.off and not state.historyOnly and Data.Me() or nil
end

local repaintPass = 0
local function PaintPrepared(row) Paint(row, Rows.state, Rows.state.pass) end

-- hooksecurefunc("LFGListSearchEntry_Update"): runs after Blizzard filled the
-- row. Pooled rows start hidden in 12.2, so the row's shown state is not asked.
function Rows.Paint(row)
    if not Rows.shown then return end
    if not Rows.Active(Rows.state.config) then
        if visible then Rows.HideAll() end
        return
    end
    local state = Rows.state
    local deadline = state.deadline
    state.pass = nil
    local old = deadline and overlays[row]
    local retiring = old and old.expires == deadline
    Prepare(state.config)
    Paint(row, state)
    -- A pooled row scrolled in with an earlier expiry or replaced the one
    -- that set the deadline. The coalesced listings job rebuilds the minimum.
    return state.deadline ~= deadline or retiring and old.expires ~= deadline
end

function Rows.Repaint(config)
    Rows.state.config, Rows.state.deadline, Rows.state.pass = config, nil, nil
    if not Rows.Active(config) then
        if visible then Rows.HideAll() end
        Rows.state.off, Rows.state.me, Rows.state.now = true, nil, nil
        return
    end
    Prepare(config)
    if Rows.state.hideDeclined then
        repaintPass = repaintPass + 1
        Rows.state.pass = repaintPass
    end
    LFGListFrame.SearchPanel.ScrollBox:ForEachFrame(PaintPrepared)
end

-- Matches and listings in the current result list while a client-side rule is
-- on, else nil.
function Rows.Count()
    local state, panel = Rows.state, LFGListFrame.SearchPanel
    local pass = state.pass
    state.pass = nil
    local results = panel.results
    if state.off or not (state.rules or state.hideDeclined) or not S.Public(panel.searching)
        or panel.searching or type(results) ~= "table" then return nil end
    local match = 0
    for _, id in ipairs(results) do
        -- Counting only declines needs no member or role data for off-screen rows.
        local data = Data.Read(id, not state.rules, state.ageNow)
        if not (state.hideDeclined and Declined(data, id, state, pass) or state.rules and Rules.Fails(data, state.config, state.me)) then
            match = match + 1
        end
    end
    return match, #results
end

function Rows.HideAll()
    visible = false
    for _, overlay in pairs(overlays) do overlay:Hide() end
end
