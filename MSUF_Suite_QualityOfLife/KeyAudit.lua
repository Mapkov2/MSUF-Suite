local _, P = ...
local NS, S = P.NS, P.Suite
local M = { rows = {} }
local function BindingName(command)
    return S.PublicText(_G["BINDING_NAME_" .. command]) or command
end
local function Binding(rows, command, first, second)
    if S.PublicText(command) and (S.PublicText(first) or S.PublicText(second)) then
        local context = C_KeyBindings.GetBindingContextForAction(command)
        if not S.Public(context) then context = nil end
        local keys, overridden = {}, false
        for index = 1, 2 do
            local key = index == 1 and first or second
            if S.PublicText(key) then
                local effective = GetBindingAction(key, true, context)
                local changed = S.PublicText(effective) and effective ~= "" and effective ~= command
                overridden = overridden or changed
                keys[#keys + 1] = changed and S.Text("%s -> %s"):format(key, BindingName(effective)) or key
            end
        end
        if not M.onlyIssues or overridden then
            rows[#rows + 1] = { key = "binding:" .. command, label = BindingName(command), overridden = overridden,
                detail = table.concat(keys, "\n") .. "\n" .. S.Text(overridden
                    and "Another route currently overrides this binding. Suite paging can do this intentionally."
                    or "This binding currently follows its saved command.") }
        end
    end
end
local function Bindings(rows)
    local count = GetNumBindings()
    if not S.Finite(count) then return end
    for i = 1, math.min(count, 3000) do
        local command, _, first, second = GetBinding(i)
        Binding(rows, command, first, second)
    end
    -- GetBinding leaves out the hidden commands of MSUF and the Suite.
    for _, group in ipairs(NS.HostBridge.KeyBindingGroups()) do
        for _, command in ipairs(group.commands) do Binding(rows, command, GetBindingKey(command)) end
    end
end
local function Scan()
    if NS.InCombat() then return end
    local rows = S.ActionKeyAuditRows and S.ActionKeyAuditRows(M.onlyIssues) or {}
    Bindings(rows)
    M.rows = rows
    S.ToolListWindow.Refresh(M)
end
local function Summary(self, filtered)
    local unbound, overridden = 0, 0
    for _, row in ipairs(filtered) do
        if row.unbound then unbound = unbound + 1 end
        if row.overridden then overridden = overridden + 1 end
    end
    local scope = self.onlyIssues and S.Text("Issues only") or S.Text("All entries")
    return S.Text("%s · %d shown · %d unbound · %d overridden", true):format(scope, #filtered, unbound, overridden)
end
local savedOnlyIssues
local function RefreshReview(manual)
    local saved = M.config.onlyIssues == true
    if saved ~= savedOnlyIssues then
        savedOnlyIssues = saved
        M.onlyIssues = saved
    elseif not manual and #M.rows == 0 then
        return
    end
    Scan()
end
local function ManualRefresh() RefreshReview(true) end
function M:Open()
    savedOnlyIssues = self.config.onlyIssues == true
    self.onlyIssues = savedOnlyIssues
    Scan()
    return S.ToolListWindow.Open(self, { title = "Action and key review", rows = function() return self.rows end,
        help = "A snapshot of your keys and Suite action bars; refresh after changes.",
        noMatches = "No matching entries. Enable Suite action bars to include action slots.",
        status = Summary,
        actions = {
            { label = "Refresh review", run = ManualRefresh, role = "primary" },
            { label = "Only issues / all", run = function()
                savedOnlyIssues = M.config.onlyIssues == true
                M.onlyIssues = not M.onlyIssues
                Scan()
            end },
            { label = "Quick keybind", run = function()
                if not NS.InCombat() and S.OpenQuickKeybind then
                    S.ToolListWindow.Close(M)
                    S.OpenQuickKeybind()
                end
            end, enabled = function() return not NS.InCombat() and S.OpenQuickKeybind ~= nil end },
            { label = "Action bar settings", run = function() S.Open("actionbars") end },
        } })
end
function M:Enable() end
function M:Refresh()
    -- Check the profile even when the last scan was empty or a parent hides the list.
    if S.ToolListWindow.ValidateVisible(self) then
        RefreshReview(false)
    elseif savedOnlyIssues ~= nil and savedOnlyIssues ~= (self.config.onlyIssues == true) then
        -- A second hidden change can restore the old value and still supersede a temporary choice.
        savedOnlyIssues = nil
    end
end
function M:Disable() wipe(self.rows) S.ToolListWindow.Close(self) end
S.Install("keyAudit", M)
