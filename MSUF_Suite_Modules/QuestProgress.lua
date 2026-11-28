local _, P = ...
local NS, S = P.NS, P.Suite
local D, O = P.QuestProgressData, P.Objectives
local Art = NS.QuestProgressArt
local ID = "questProgress"
local IN_COMBAT = { inCombat = true }
local M = {}

local function Reflow(self)
    local height = 0
    for _, row in ipairs(self.visible) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.host, "TOPLEFT", 0, -height)
        height = height + row:GetHeight() + self.config.spacing
    end
    self.host:SetHeight(math.max(1, height - self.config.spacing))
    self.host:SetShown(height > 0)
end

local function Remove(self, index)
    local row = table.remove(self.visible, index)
    row.item = nil
    row.pulse:Stop()
    row:Hide()
end

local ScheduleExpiry
local function Expire(self)
    local now = GetTime()
    for i = #self.visible, 1, -1 do
        local deadline = self.visible[i].item.deadline
        if deadline and deadline <= now then Remove(self, i) end
    end
    Reflow(self)
    ScheduleExpiry(self)
end

ScheduleExpiry = function(self)
    local deadline
    for _, row in ipairs(self.visible) do
        local due = row.item.deadline
        if due and (not deadline or due < deadline) then deadline = due end
    end
    if deadline then
        self.context:After(math.max(0, deadline - GetTime()), Expire)
    else
        self.context:Cancel(Expire)
    end
end

local function PreClick(row, button)
    local item, target = row.item
    if button == "LeftButton" and item and not item.preview and not NS.InCombat() then
        target = O.QuestProgressButton(item.questID)
    end
    row:SetAttribute("type", target and "click" or nil)
    row:SetAttribute("clickbutton", target)
end

local function MakeRow(self)
    local row = S.CreateFrame("Button", nil, self.host, "InsecureActionButtonTemplate")
    row:SetAttribute("useOnKeyDown", false)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("PreClick", PreClick)
    row:HookScript("OnClick", function(button, mouseButton)
        if mouseButton ~= "RightButton" or S.editMode then return end
        for i, visible in ipairs(self.visible) do
            if visible == button then Remove(self, i) break end
        end
        Reflow(self)
        ScheduleExpiry(self)
    end)
    row:SetScript("OnEnter", function(button)
        local item = button.item
        if item and item.deadline then
            item.deadline = math.max(item.deadline, GetTime() + 2)
            ScheduleExpiry(self)
        end
    end)
    Art.Build(row, S.CreateTexture, S.CreateFontString, S.CreateFrame)
    local highlight = S.CreateTexture(row, nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, .09)

    row:Hide()
    return row
end

local function Paint(self, row, motion, previous)
    Art.Paint(row, self.config, row.item, motion, previous)
    row:EnableMouse(self.config.clickable and not S.editMode)
    row:Show()
end

local function SameObjective(a, b)
    if a.preview ~= b.preview or a.questID ~= b.questID then return false end
    if a.objectiveIndex and b.objectiveIndex then return a.objectiveIndex == b.objectiveIndex end
    return a.label == b.label and (not a.required or not b.required or a.required == b.required)
end

local function Find(self, item)
    for i, row in ipairs(self.visible) do
        if SameObjective(row.item, item) then return i, row end
    end
end

local function Display(self, item)
    local motion = self.config.animate and not S.editMode
    local _, existing = Find(self, item)
    if existing then
        local previous = existing.item
        if item.complete and not item.required then item.current, item.required = previous.current, previous.required end
        existing.item = item
        Paint(self, existing, motion, previous.current)
        return
    end
    if #self.visible >= self.config.maxNotices then Remove(self, 1) end
    for _, row in ipairs(self.rows) do
        if not row.item then
            row.item = item
            self.visible[#self.visible + 1] = row
            Paint(self, row, motion)
            return
        end
    end
end

local function Flush(self)
    local pending = self.pending
    self.pending = {}
    if S.editMode or #pending == 0 then return end
    local now = GetTime()
    local hints = now - self.lastHint <= .35 and self.hints or {}
    local quests, complete, visible
    for _, item in ipairs(pending) do
        if item.parsed then
            quests = quests or D.Quests(hints)
            D.Associate(item, quests, hints, self.types)
        end
        if self.config.showCompleted or not item.complete then
            item.deadline = now + self.config.duration
            Display(self, item)
            visible, complete = true, complete or item.complete
        else
            local index = Find(self, item)
            if index then Remove(self, index) end
        end
    end
    if visible then Art.PlaySound(self.config, complete) end
    Reflow(self)
    ScheduleExpiry(self)
end

local function OnMessage(self, _, id, message)
    if not S.Finite(id) or S.editMode then return end
    local spec = self.types[id]
    if not spec then return end
    local text = S.PublicText(message)
    if not text then return end
    self.pending[#self.pending + 1] = D.Notice(spec, text)
    self.flush:Request()
end

local function OnWatch(self, _, id)
    if not S.Finite(id) or id <= 0 then return end
    local now = GetTime()
    if now - self.lastHint > .35 then self.hints = {} end
    self.hints[id], self.lastHint = true, now
end

local function Sample(self, count)
    Display(self, {
        label = S.Text("Supplies gathered"), questTitle = S.Text("A Supply Run"),
        current = count, required = 6, complete = count == 6, preview = true,
        deadline = not S.editMode and GetTime() + self.config.duration or nil,
    })
    Reflow(self)
    ScheduleExpiry(self)
end

local function FinishPreview(self)
    if S.editMode then return end
    for _, row in ipairs(self.visible) do
        if row.item.preview then
            Sample(self, 6)
            Art.PlaySound(self.config, true)
            return
        end
    end
end

function M:Preview()
    if S.editMode then return end
    Sample(self, 4)
    Art.PlaySound(self.config, false)
    self.context:After(.8, FinishPreview)
end

function M:HideEditPreview()
    for i = #self.visible, 1, -1 do
        if not self.visible[i].item.deadline then Remove(self, i) end
    end
    Reflow(self)
end

function M:Refresh()
    local c = self.config
    self.host:SetWidth(c.width)
    self.host:SetScale(c.scale / 100)
    self.host:ClearAllPoints()
    self.host:SetPoint("TOP", UIParent, "TOP", c.x, c.y)
    D.SyncFilter(self)
    if S.editMode then
        for i = #self.visible, 1, -1 do Remove(self, i) end
        Sample(self, 4)
    else
        for i = #self.visible, 1, -1 do
            local item = self.visible[i].item
            if not item.deadline or (item.complete and not item.preview and not c.showCompleted) then Remove(self, i) end
        end
        while #self.visible > c.maxNotices do Remove(self, 1) end
        for _, row in ipairs(self.visible) do Paint(self, row) end
        Expire(self)
    end
end

function M:Enable()
    self.types, self.pending, self.hints, self.lastHint = D.BuildTypes(), {}, {}, -1
    if not self.host then
        self.host = S.CreateFrame("Frame", "MSUFSuiteQuestProgress", UIParent)
        self.host:SetFrameStrata("HIGH")
        self.host:SetClampedToScreen(true)
        self.host:Hide()
        self.rows, self.visible = {}, {}
        for i = 1, Art.MAX_NOTICES do self.rows[i] = MakeRow(self) end
    end
    self.flush = self.context:Coalesce(0, Flush)
    self.context:Event("UI_INFO_MESSAGE", OnMessage, IN_COMBAT)
    self.context:Event("QUEST_WATCH_UPDATE", OnWatch, IN_COMBAT)
    self:Refresh()
end

function M:Disable()
    D.ReleaseFilter(self)
    if not self.visible then return end
    for i = #self.visible, 1, -1 do Remove(self, i) end
    self.host:Hide()
    self.pending, self.hints = {}, {}
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "notices", {
        label = "Quest Progress Notices", order = 627, getFrame = function() return self.host end,
        xKey = "x", yKey = "y", point = "TOP",
    })
end

S.Install(ID, M)
