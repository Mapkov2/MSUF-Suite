local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local Stats, Filters, Data = P.GroupFinderStatistics, P.GroupFinderFilters, P.GroupFinderResultData
local Rows, Panel = P.GroupFinderResultRows, P.GroupFinderPanel
local M = { CanApplyFilters = Filters.Eligible, ApplyFilters = Filters.Apply }
local ID, IN_COMBAT = "groupFinderTools", { inCombat = true }
-- Listened to only while the search panel is shown.
local SHOWN_EVENTS = { "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_RESULT_UPDATED", "GROUP_ROSTER_UPDATE",
    "PLAYER_ROLES_ASSIGNED", "LFG_ROLE_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP" }
local PARTY_EVENTS = { GROUP_ROSTER_UPDATE = true, PLAYER_ROLES_ASSIGNED = true, LFG_ROLE_UPDATE = true }
local SCOPES = { "Session", "Character", "Account" }
-- Listings path: a listing changed, so only the rows and the match line repaint.
local function Listings()
    if not M.frame or not M.active or not Rows.shown then return end
    Rows.Repaint(M.config)
    Panel.Count()
end
-- Panel path: the whole layout, listings included.
local function Draw()
    if not M.frame then return end
    if not M.active or not Rows.shown then M.frame:Hide()
    return end
    M.listings:Cancel()
    local c = M.config
    S.QoLColor(M.back, S.QoLStyle(c).background, .96)
    Rows.Repaint(c)
    local eligible = Filters.Eligible()
    local y = -32 - Panel.Draw(c, c.filters and eligible)
    M.reason:SetShown(c.filters and not eligible)
    if c.filters and not eligible then
        M.reason:ClearAllPoints()
        M.reason:SetPoint("TOPLEFT", 8, y)
        y = y - 48
    end
    M.stats:SetShown(c.statistics)
    if c.statistics then
        M.stats:ClearAllPoints()
        M.stats:SetPoint("TOPLEFT", 0, y)
        M.scope:SetText(S.Text(SCOPES[c.scope]))
        M.lines:SetText(Stats.Lines(c.scope))
        y = y - 140
    end
    M.frame:SetHeight(4 - y)
    M.frame:SetShown(c.filters or c.statistics)
end
local function CycleScope()
    if M.active and not NS.InCombat() then S.Set(ID, "scope", M.config.scope % 3 + 1) end
end
local function Reset()
    if not M.active or NS.InCombat() then return end
    local scope, profile = M.config.scope, NS.DB
    S.Confirm("suite-application-statistics", S.Text("Reset the selected application statistics?"), function()
        if M.active and NS.DB == profile and M.config.scope == scope then Stats.Reset(scope)
        Draw() end
    end)
end
local function BuildStats(frame)
    local stats = S.CreateFrame("Frame", nil, frame)
    stats:SetSize(252, 140)
    local title = Panel.Text(stats, 12)
    title:SetPoint("TOPLEFT", 8, -4)
    title:SetText(S.Text("Application statistics"))
    M.scope = Panel.Button(stats, "Statistics scope", 104, CycleScope)
    M.scope:SetPoint("TOPLEFT", 8, -22)
    M.reset = Panel.Button(stats, "Reset statistics", 124, Reset)
    M.reset:SetPoint("TOPLEFT", 120, -22)
    M.lines = Panel.Text(stats, 11)
    M.lines:SetPoint("TOPLEFT", 8, -52)
    M.lines:SetPoint("TOPRIGHT", -8, -52)
    M.lines:SetWordWrap(true)
    M.stats = stats
end
local function OpenSettings() S.Open(ID) end
-- Built on the first search panel show, not at login.
local function Build()
    if M.frame then return end
    local frame = S.CreateFrame("Frame", nil, LFGListFrame.SearchPanel)
    frame:SetPoint("TOPLEFT", LFGListFrame, "TOPRIGHT", 8, -26)
    frame:SetSize(252, 205)
    M.back = S.CreateTexture(frame, nil, "BACKGROUND")
    M.back:SetAllPoints(frame)
    M.frame = frame
    local title = Panel.Text(frame, 12)
    title:SetPoint("TOPLEFT", 8, -10)
    title:SetText(S.Text("Group finder panel"))
    Panel.Button(frame, "Settings", 80, OpenSettings):SetPoint("TOPRIGHT", -8, -6)
    Panel.Build(frame)
    M.reason = Panel.Text(frame, 11)
    M.reason:SetSize(236, 42)
    M.reason:SetWordWrap(true)
    M.reason:SetText(S.Text("Saved filters require a dungeon search at maximum level, outside combat."))
    BuildStats(frame)
    local skin = M.context:Skin()
    if skin then
        skin:SkinFrame(frame)
        Panel.Style(skin)
    end
end
local function Event(_, event, id, status, old)
    if event == "LFG_LIST_APPLICATION_STATUS_UPDATED" then
        if M.config.statistics and Stats.Changed(id, status, old) then M.job:Request() end
    elseif event == "ADDON_LOADED" then
        M:Refresh()
    else
        if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
            Data.Clear()
            return M.listings:Request()
        elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
            Data.Drop(id)
            return M.listings:Request()
        elseif PARTY_EVENTS[event] then Data.me = nil end
        M.job:Request()
    end
end
local function Shown()
    if not M.active then return end
    Rows.state.config, Rows.shown = M.config, true
    Build()
    Panel.LoadDungeons()
    if not Filters.searched then Filters.Searched() end
    for _, event in ipairs(SHOWN_EVENTS) do M.context:Event(event, Event, IN_COMBAT) end
    M.job:Request()
end
local function Hidden()
    if not Rows.shown then return end
    Rows.shown = false
    Data.Clear()
    -- Roster and role events are not observed while closed.
    Data.me = nil
    for _, event in ipairs(SHOWN_EVENTS) do M.context:RemoveEvent(event) end
end
local function CategoryChanged()
    if Rows.shown then M.job:Request() end
end
local function Searched()
    if not Rows.shown then return end
    Filters.Searched()
    Data.Clear()
    M.job:Request()
end
local function Attach()
    if M.attached or not _G.LFGListFrame then return end
    M.attached = true
    LFGListFrame.SearchPanel:HookScript("OnShow", Shown)
    LFGListFrame.SearchPanel:HookScript("OnHide", Hidden)
    hooksecurefunc("LFGListSearchPanel_SetCategory", CategoryChanged)
    hooksecurefunc("LFGListSearchPanel_DoSearch", Searched)
    hooksecurefunc("LFGListSearchEntry_Update", Rows.Paint)
end
function M:Refresh()
    Attach()
    if self.attached then self.context:RemoveEvent("ADDON_LOADED") end
    if self.config.statistics then
        if not self.tracking then Stats.Start() end
        self.tracking = true
        self.context:Event("LFG_LIST_APPLICATION_STATUS_UPDATED", Event, IN_COMBAT)
    else
        self.tracking = nil
        self.context:RemoveEvent("LFG_LIST_APPLICATION_STATUS_UPDATED")
    end
    if self.attached and not Rows.shown and LFGListFrame.SearchPanel:IsVisible() then Shown() end
    if Rows.shown then
        Rows.state.config = self.config
        self.job:Request()
    end
end
function M:Enable()
    self.job = self.context:Coalesce(.05, Draw)
    self.listings = self.context:Coalesce(.05, Listings)
    self.context:Event("ADDON_LOADED", Event)
    self:Refresh()
end
function M:Disable()
    self.tracking = nil
    Hidden()
    Rows.HideAll()
    if self.frame then self.frame:Hide() end
    for id in pairs(Stats.applications) do Stats.applications[id] = nil end
end
S.Install(ID, M)
