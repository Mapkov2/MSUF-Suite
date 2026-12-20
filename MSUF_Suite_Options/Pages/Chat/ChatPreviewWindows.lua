local _, P = ...
-- The chat window actions of the Chat page (pattern v2: link rows in the
-- inspector, ChatEditor.lua): create, rename and delete chat tabs, and open
-- a detached chat window's mover. `ui` is the chat preview (it repaints after
-- a change); every action refuses in combat.
local E, S, Tr = {}, P.S, P.Tr
P.ChatPreviewWindows = E

local function Busy(ui) return P.Combat() or ui ~= nil and ui.inCombat end
local function Repaint(ui) if ui and ui.runtimeRefresh then ui.runtimeRefresh() end end

local function OpenDetached(index)
    if P.Combat() or not S.ChatOpenDetachedMover(index) then return end
    P.M.frame:Hide()
end

local DELETE_TABS = { title = Tr("Delete chat tabs"), action = Tr("Delete selected tabs"),
    key = "chat-delete-tabs", question = Tr("Delete these chat tabs?") }

local function CanHideLog()
    if S.ChatCanHideCombatLog and not P.Get("chat", "hideCombatLogTab") then return S.ChatCanHideCombatLog() end
end

function E.CanDelete()
    if P.Combat() then return false end
    return E.CanEdit() or CanHideLog() or false
end

function E.RestoreLog(ui)
    if Busy(ui) or not P.Get("chat", "hideCombatLogTab") then return end
    if P.Set("chat", "hideCombatLogTab", false) then Repaint(ui) end
end

function E.OpenDeleteMenu(ui, button)
    if Busy(ui) or not button then return end
    local rows = {}
    S.ChatDeletableTabs(rows)
    for _, item in ipairs(rows) do item.text = item.title .. "  #" .. item.index end
    if CanHideLog() then rows[#rows + 1] = { hideLog = true, text = Tr("Combat Log (hide only)") } end
    if #rows == 0 then return end
    P.OpenDeletePicker(button, rows, DELETE_TABS, function(picks)
        if Busy(ui) then return end
        local close, hide = {}, false
        for _, row in ipairs(picks) do
            if row.hideLog then hide = true else close[#close + 1] = row end
        end
        if #close > 0 then S.ChatDeleteTabs(close) end
        if hide then
            local eligible, selected = CanHideLog()
            if eligible and P.Set("chat", "hideCombatLogTab", true) and selected and P.M.ShowStatusFeedback then
                P.M.ShowStatusFeedback(Tr("The Combat Log tab will hide when you switch tabs."), "ok", 3)
            end
        end
        Repaint(ui)
    end)
end

local function Rename(ui, row)
    if Busy(ui) then return false end
    local dialog = P.AskText("chat-rename-tab", Tr("Rename chat tab"), function(name)
        if S.ChatRenameTab(row, name) then
            Repaint(ui)
        elseif P.M.ShowStatusFeedback then
            P.M.ShowStatusFeedback(Tr("Action failed"), "danger", 1.5)
        end
    end, 31)
    if not dialog then return false end
    local edit = dialog:GetEditBox()
    edit:SetText(row.title)
    edit:HighlightText()
    return true
end

local function FindTab(id, generation)
    local rows = {}
    S.ChatDeletableTabs(rows)
    for _, row in ipairs(rows) do
        if row.index == id and row.generation == generation then return row end
    end
end

function E.RenamePreviewTab(ui, tab)
    if not tab.previewTabID or Busy(ui) then return false end
    local row = FindTab(tab.previewTabID, tab.previewTabGeneration)
    return row and Rename(ui, row) or false
end

function E.OpenRenameMenu(ui, button)
    if Busy(ui) or not button then return end
    local rows = {}
    if S.ChatDeletableTabs(rows) == 0 then return end
    P.AnchoredContextMenu(button, function(_, root)
        root:CreateTitle(Tr("Rename chat tab"))
        for _, row in ipairs(rows) do
            root:CreateButton(row.title .. "  #" .. row.index, function()
                if Busy(ui) then return end
                local current = FindTab(row.index, row.generation)
                if current then Rename(ui, current) end
            end)
        end
    end)
end

function E.CanCreate() return not P.Combat() and S.ChatCanCreateTab ~= nil and S.ChatCanCreateTab() and true or false end
function E.CanEdit() return not P.Combat() and S.ChatDeletableTabs ~= nil and S.ChatDeletableTabs() > 0 end

function E.CreateTab(ui)
    if Busy(ui) or not S.ChatCreateTab then return end
    S.ChatCreateTab(function()
        if ui and ui.header and ui.header:IsVisible() then P.M.frame:Hide() end
    end)
end

-- Detached (floating) chat windows: a menu of them; a click opens its mover.
local detached = {}
function E.HasDetached()
    return not P.Combat() and S.ChatDetachedWindows ~= nil and S.ChatDetachedWindows(detached) > 0
        and P.S.Status("chat") == "Active"
end

function E.OpenDetachedMenu(button)
    if P.Combat() or not button or not S.ChatDetachedWindows then return end
    local count = S.ChatDetachedWindows(detached)
    if count == 0 then return end
    P.AnchoredContextMenu(button, function(_, root)
        root:CreateTitle(Tr("Detached chat windows"))
        for index = 1, count do
            local row = detached[index]
            root:CreateButton(row.title .. "  #" .. row.index, function() OpenDetached(row.index) end)
        end
    end)
end
