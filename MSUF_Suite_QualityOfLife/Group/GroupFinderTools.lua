local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local Stats, Filters, Data = P.GroupFinderStatistics, P.GroupFinderFilters, P.GroupFinderResultData
local Rows, Panel = P.GroupFinderResultRows, P.GroupFinderPanel
local M = { CanApplyFilters = Filters.Eligible, ApplyFilters = Filters.Apply }
local ID, IN_COMBAT = "groupFinderTools", { inCombat = true }
-- Listened to only while the search panel is shown.
local SHOWN_EVENTS = { "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_RESULT_UPDATED", "LFG_LIST_SEARCH_FAILED",
    "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "LFG_ROLE_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_LEVEL_UP" }
local PARTY_EVENTS = { GROUP_ROSTER_UPDATE = true, PLAYER_ROLES_ASSIGNED = true, LFG_ROLE_UPDATE = true }
local SCOPES = { "Session", "Character", "Account" }
local CELLS = { "Applied", "Invited", "Accepted", "Declined", "Cancelled", "Full/expired" }
local G = Panel.GRID
-- The statistics section: its header line, then two rows of cells, a count over its name.
local ROW = G.title + 2 + G.small
local STATS = G.pill + 6 + ROW + 6 + ROW
local function Expire(self)
    self.declineAt = nil
    if self.active and Rows.shown then self.job:Request() end
end
-- One deadline for the visible marks and the filtered match count. The
-- context moves an existing deadline rather than allocating another timer.
local function Schedule(at)
    if at == M.declineAt then return end
    M.declineAt = at
    if at then M.context:After(math.max(0, at - GetTime()), Expire)
    else M.context:Cancel(Expire) end
end
local function RowUpdated(row)
    if Rows.Paint(row) then M.listings:Request() end
end
-- Listings path: a listing changed, so only the rows and the match line repaint.
local function Listings()
    if not M.frame or not M.active or not Rows.shown then return end
    Rows.Repaint(M.config)
    Panel.Count()
    Schedule(Rows.state.deadline)
end
-- The statistics: the scope switch sized to its name and one count per cell,
-- a zero one quiet; returns the section height.
local function Statistics(scope)
    M.scope.label:SetText(S.Text(SCOPES[scope]))
    Panel.Fit(M.scope)
    for i, count in ipairs(Stats.Counts(scope)) do
        M.cells[i]:SetText(count)
        Panel.texts[M.cells[i]] = count > 0 and "text" or "muted"
    end
    return STATS
end
local function Paint(style)
    S.QoLColor(M.back, style.background, .96)
    Panel.Paint(style)
end
-- The frame in the window shape of STYLE > Shapes (target "groupFinder",
-- ShapeArt.WindowFor: its own choice, else the Skin's Round all windows, else
-- the global family), the controls in its control shape (Panel.Shape): the
-- fill is clipped to it and a shaped outline replaces the square lines.
-- Square while following the page keeps today's look, the shell of the
-- Blizzard window beside it with the Skin on; its own Square draws square.
-- Runs on show and refresh; the same shape and look return at once.
local function Shape()
    local skin, style = NS.Skin, S.QoLStyle(M.config)
    Panel.Shape(skin, style)
    local geometry = NS.ShapeArt.WindowFor("groupFinder")
    if not (geometry or NS.Shape.IsExplicit("groupFinder")) then geometry = skin.GetOwnedWindowGeometry() end
    if geometry == M.shape and style == M.edgeStyle then return end
    if geometry or M.mask then M.mask = skin.MaskOwnedWindow(M.frame, M.mask, geometry, M.back) end
    -- A refused mask keeps the square look; the next refresh retries.
    local rounded = M.mask and M.mask.active == true
    local r, g, b = S.RGB(style.border)
    S.PlaceEdges(M.edges, M.frame, rounded and 0 or 1, r, g, b)
    if rounded then
        M.outline = M.outline or Panel.Ring(M.frame)
        skin.ShapeOwnedTexture(M.outline, geometry, true)
        M.outline:SetVertexColor(r, g, b)
    end
    if M.outline then M.outline:SetShown(rounded) end
    M.shape, M.edgeStyle = rounded and geometry or nil, style
end
-- Panel path: the whole layout, listings included. Sections stack from the
-- header down; the frame ends one inset below the last one shown.
local function Draw()
    if not M.frame then return end
    if not M.active or not Rows.shown then
        Panel.HideTip()
        M.frame:Hide()
        return
    end
    M.listings:Cancel()
    local c = M.config
    Rows.Repaint(c)
    local eligible = Filters.Eligible()
    local y = -G.header
    local body = Panel.Draw(c, c.filters and eligible)
    Schedule(Rows.state.deadline)
    if body > 0 then y = y - body - G.section end
    M.reason:SetShown(c.filters and not eligible)
    if c.filters and not eligible then
        M.reason:ClearAllPoints()
        M.reason:SetPoint("TOPLEFT", G.inset, y)
        y = y - math.ceil(M.reason:GetStringHeight()) - G.section
    end
    M.stats:SetShown(c.statistics)
    if c.statistics then
        M.stats:ClearAllPoints()
        M.stats:SetPoint("TOPLEFT", G.inset, y)
        y = y - Statistics(c.scope) - G.section
    end
    if c.history and not M.history then
        M.history = Panel.Control(M.frame, "pill", G.pill, Stats.ShowHistory)
        M.history.label:SetText(S.Text("Mythic+ application history"))
        M.history:SetWidth(G.width)
        Stats.repaint = Listings
        Shape()
    end
    if M.history then M.history:SetShown(c.history == true) end
    if c.history then
        M.history:ClearAllPoints()
        M.history:SetPoint("TOPLEFT", G.inset, y)
        y = y - G.pill - G.section
    end
    Paint(S.QoLStyle(c))
    M.frame:SetHeight(G.inset - G.section - y)
    M.frame:SetShown(c.filters or c.statistics or c.history == true)
    if Panel.hovered and not Panel.hovered:IsVisible() then Panel.HideTip() end
end
local function CycleScope()
    if M.active and not NS.InCombat() then S.Set(ID, "scope", M.config.scope % 3 + 1) end
end
local function Reset()
    if not M.active or NS.InCombat() then return end
    local scope, profile = M.config.scope, NS.DB
    S.Confirm("suite-application-statistics", { text = S.Text("Reset the selected application statistics?"), callback = function()
        if M.active and NS.DB == profile and M.config.scope == scope then Stats.Reset(scope)
        Draw() end
    end })
end
-- A cell of the statistics grid: the count over its name.
local function Cell(parent, index, name)
    local count = Panel.Text(parent, G.title)
    count:SetPoint("TOPLEFT", (index - 1) % 3 * (G.third + G.gap), -(G.pill + 6) - math.floor((index - 1) / 3) * (ROW + 6))
    local label = Panel.Text(parent, G.small, "muted")
    label:SetPoint("TOPLEFT", count, "BOTTOMLEFT", 0, -2)
    label:SetWidth(G.third)
    label:SetText(S.Text(name))
    return count
end
-- The statistics header line: the caption, then the scope switch and Reset.
local function BuildStats(frame)
    local stats = S.CreateFrame("Frame", nil, frame)
    stats:SetSize(G.width, STATS)
    M.reset = Panel.Control(stats, "pill", G.pill, Reset)
    M.reset.label:SetText(S.Text("Reset"))
    Panel.Fit(M.reset)
    M.reset:SetPoint("TOPRIGHT")
    Panel.Tooltip(M.reset, S.Text("Reset statistics"))
    M.scope = Panel.Control(stats, "pill", G.pill, CycleScope)
    M.scope:SetPoint("TOPRIGHT", M.reset, "TOPLEFT", -G.gap, 0)
    local caption = Panel.Text(stats, G.small, "muted")
    caption:SetPoint("LEFT", stats, "TOPLEFT", 0, -G.pill / 2)
    caption:SetPoint("RIGHT", M.scope, "LEFT", -8, 0)
    caption:SetText(S.Text("Application statistics"))
    M.cells = {}
    for i, name in ipairs(CELLS) do M.cells[i] = Cell(stats, i, name) end
    M.stats = stats
end
local function OpenSettings() S.Open(ID) end
-- Built on the first search panel show, not at login.
local function Build()
    if M.frame then return end
    local frame = S.CreateFrame("Frame", nil, LFGListFrame.SearchPanel)
    -- Flush with the top of Blizzard's window, the frame the Skin's shell
    -- covers (PVEFrame; LFGListFrame ends a pixel inside it), one gap beside it.
    frame:SetPoint("TOPLEFT", PVEFrame, "TOPRIGHT", G.outer, 0)
    frame:SetSize(G.width + 2 * G.inset, 205)
    M.back = S.CreateTexture(frame, nil, "BACKGROUND")
    M.back:SetAllPoints(frame)
    M.edges = Panel.Edges(frame)
    M.frame = frame
    local settings = Panel.Control(frame, "pill", G.pill, OpenSettings)
    settings.label:SetText(S.Text("Settings"))
    Panel.Fit(settings)
    settings:SetPoint("RIGHT", frame, "TOPRIGHT", -G.inset, -G.header / 2)
    local title = Panel.Text(frame, G.title, "text")
    title:SetPoint("LEFT", frame, "TOPLEFT", G.inset, -G.header / 2)
    title:SetPoint("RIGHT", settings, "LEFT", -8, 0)
    title:SetText(S.Text("Group Finder panel"))
    Panel.Build(frame)
    M.reason = Panel.Text(frame, G.body, "muted")
    M.reason:SetWidth(G.width)
    M.reason:SetWordWrap(true)
    M.reason:SetText(S.Text("Saved filters require a dungeon search at maximum level, outside combat."))
    BuildStats(frame)
end
local function Event(_, event, id, status, old)
    if event == "LFG_LIST_APPLICATION_STATUS_UPDATED" then
        if Stats.Changed(id, status, old, M.config) and Rows.shown then M.job:Request() end
    elseif event == "ADDON_LOADED" then
        M:Refresh()
    else
        if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
            Data.Clear()
            if Rows.Active(M.config) then return M.listings:Request() end
            return
        elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
            Data.Drop(id)
            if Rows.Active(M.config) then return M.listings:Request() end
            return
        elseif event == "LFG_LIST_SEARCH_FAILED" then
            Filters.Failed()
        elseif PARTY_EVENTS[event] then
            Data.me = nil
        end
        M.job:Request()
    end
end
local function Shown()
    if not M.active then return end
    Rows.state.config, Rows.shown = M.config, true
    Build()
    -- New dungeon chips first, so they take the shape too.
    Panel.LoadDungeons(M.config)
    Shape()
    if not Filters.searched then Filters.Searched() end
    for _, event in ipairs(SHOWN_EVENTS) do M.context:Event(event, Event, IN_COMBAT) end
    M.job:Request()
end
local function Hidden()
    Panel.HideTip()
    Schedule(nil)
    Rows.state.deadline = nil
    if not Rows.shown then return end
    Rows.shown = false
    Panel.list:Hide()
    Data.Clear()
    -- Roster and role events are not observed while closed.
    Data.me = nil
    for _, event in ipairs(SHOWN_EVENTS) do M.context:RemoveEvent(event) end
end
-- Blizzard searches right after it sets the category (LFGList.lua
-- LFGListCategorySelection_StartFindGroup), before the panel shows: the
-- filter saved here is the one that search uses.
local function CategoryChanged(_, category)
    if category == GROUP_FINDER_CATEGORY_ID_DUNGEONS and M.active then
        -- My party is read fresh: roster events are not observed while closed.
        if not Rows.shown then Data.me = nil end
        Filters.Apply(true)
    end
    if Rows.shown then M.job:Request() end
end
-- Every search records its filter, also the one that opens the panel.
local function Searched()
    if not M.active then return end
    Filters.Searched()
    if not Rows.shown then return end
    Data.Clear()
    M.job:Request()
end
local function Attach()
    if M.attached or not _G.LFGListFrame then return end
    M.attached = true
    LFGListFrame.SearchPanel:HookScript("OnShow", Shown)
    -- The search panel has no OnHide of its own: a plain HookScript would make
    -- ours its handler, which runs inside whoever hides the panel and taints it.
    NS.Safety.HookScript(LFGListFrame.SearchPanel, "OnHide", Hidden)
    hooksecurefunc("LFGListSearchPanel_SetCategory", CategoryChanged)
    hooksecurefunc("LFGListSearchPanel_DoSearch", Searched)
    hooksecurefunc("LFGListSearchEntry_Update", RowUpdated)
end
function M:Refresh()
    Attach()
    if Rows.shown and not Panel.Offers(self.config) then Panel.LoadDungeons(self.config) end
    if self.frame then Shape() end
    if self.attached then self.context:RemoveEvent("ADDON_LOADED") end
    Stats.HistoryEnabled(self.config.history)
    local hiding = self.config.filters and self.config.hideDeclined
    if self.hiding and not hiding then Stats.ResetReveals() end
    self.hiding = hiding
    if self.config.statistics or self.config.history or self.config.listingMarks or hiding then
        if not self.tracking then Stats.Start(self.config) end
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
    Stats.HistoryEnabled(false)
    Stats.ClearDeclines()
    self.tracking = nil
    Hidden()
    Rows.HideAll()
    if self.frame then self.frame:Hide() end
    for id in pairs(Stats.applications) do Stats.applications[id] = nil end
end
S.Install(ID, M)
