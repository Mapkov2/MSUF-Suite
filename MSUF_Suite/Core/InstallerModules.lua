local _, Suite = ...
-- The first-run picker separates primary modules from optional QoL helpers.
-- This view only stages choices; Installer owns the profile transaction.
local List = {}
Suite.InstallerModules = List
local Text, A = Suite.Text, Suite.InstallerAppearance

-- A module choice overrides the factory value. Absent modules have no value.
function List.Enabled(profile, id, overrides)
    local config = profile.suite.modules[id]
    if not config then return nil end
    local override = overrides and overrides[id]
    if override ~= nil then return override == true end
    return config.enabled == true
end

local function Blocked(window, id) return window.quick and window.quickBlocked[id] end

-- Whether the player chose something else than the preset. A module another addon owns is off without a choice.
function List.Changed(window, profile, overrides, id)
    return profile ~= nil and overrides[id] ~= nil and not Blocked(window, id) and List.Enabled(profile, id) ~= overrides[id]
end

-- How many of the offered modules are on and how many differ from the preset; group: only that tab.
function List.Count(window, profile, overrides, group)
    local on, changed, total = 0, 0, 0
    for _, row in ipairs(group and window.moduleGroups[group] or window.moduleRows) do
        total = total + 1
        if profile and List.Enabled(profile, row.id, overrides) then on = on + 1 end
        if List.Changed(window, profile, overrides, row.id) then changed = changed + 1 end
    end
    return on, changed, total
end

local function Title(id)
    local spec = Suite.SuiteCatalog[id]
    return Text(spec and spec.title or id)
end

-- What the module does, for the dock: the row under the mouse, else the chosen one.
function List.Describe(window, id)
    id = id or window.moduleFocus
    local spec = id and Suite.SuiteCatalog[id]
    if not spec then
        window.dockTitle:SetText(Text("Modules"))
        window.dockText:SetText(Text("Point at a module to read what it does."))
        return
    end
    local available, reason = Suite.Suite.Availability(id)
    window.dockTitle:SetText(Title(id))
    window.dockText:SetText(not available and reason and Suite.StatusText(tostring(reason), Text)
        or type(spec.description) == "string" and Text(spec.description) or "")
end

local function PaintRow(window, row)
    row.back:SetShown(row.hovered == true or row.id == window.moduleFocus)
end

function List.Paint(window, profile, overrides)
    for _, row in ipairs(window.moduleRows) do
        local enabled = profile ~= nil and List.Enabled(profile, row.id, overrides) == true
        local blocked = Blocked(window, row.id)
        row:SetEnabled(not blocked)
        row:SetAlpha(blocked and .55 or 1)
        A.SetOn(row, enabled)
        A.Tone(row.caption, enabled and "text" or "muted")
        row.dot:SetShown(List.Changed(window, profile, overrides, row.id))
        PaintRow(window, row)
    end
    for index, key in ipairs({ "modules", "qol" }) do
        window.moduleTabs[index].caption:SetText(("%s (%d)"):format(Text(key == "modules" and "Modules" or "Quality of Life"),
            (List.Count(window, profile, overrides, key))))
    end
    local _, changed = List.Count(window, profile, overrides)
    window.moduleChanged:SetText(changed > 0 and Text("%d changed from the preset"):format(changed) or Text("Nothing changed from the preset"))
    A.Enable(window.moduleReset, changed > 0)
    List.Describe(window)
end

local function ModuleRow(window, content, id, toggle)
    local row = A.Switch(content, 0, 0, 372, Title(id), function() toggle(id) end, 10)
    row.id = id
    row.back = A.Fill(row, 0, 0, 372, 28, "pillBase")
    row.back:SetDrawLayer("BACKGROUND", -1)
    row.back:Hide()
    row.dot = A.Dot(row)
    row.dot:SetPoint("RIGHT", row, "RIGHT", -56, 0)
    row.searchText = (Title(id) .. " " .. (Suite.SuiteCatalog[id] and Suite.SuiteCatalog[id].title or "") .. " " .. id):lower()
    row:HookScript("OnEnter", function(self)
        self.hovered = true
        PaintRow(window, self)
        List.Describe(window, id)
    end)
    row:HookScript("OnLeave", function(self)
        self.hovered = false
        PaintRow(window, self)
        List.Describe(window)
    end)
    return row
end

local function MatchesFilter(row, query)
    return query == "" or row.searchText:find(query, 1, true) ~= nil
end

-- The rows of the chosen tab, or of both while a search is typed.
function List.Layout(window)
    local query, scroll = window.moduleFilterText:lower(), window.moduleScroll
    local content, shown = scroll:GetScrollChild(), 0
    A.Choose(window.moduleTabs, window.moduleTab == "qol" and 2 or 1)
    for _, row in ipairs(window.moduleRows) do row:Hide() end
    for _, row in ipairs(query ~= "" and window.moduleRows or window.moduleGroups[window.moduleTab]) do
        if MatchesFilter(row, query) then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -shown * 30)
            row:Show()
            if window.moduleFocusPending and row.id == window.moduleFocus then
                window.moduleFocusPending = shown * 30
            end
            shown = shown + 1
        end
    end
    content:SetHeight(math.max(scroll:GetHeight(), shown * 30))
    window.moduleNone:SetShown(shown == 0)
    local target = window.moduleFocusPending
    if type(target) == "number" then
        scroll:SetVerticalScroll(math.min(target, math.max(0, content:GetHeight() - scroll:GetHeight())))
    end
    window.moduleFocusPending = nil
end

function List.Focus(window, id)
    for key, group in pairs(window.moduleGroups) do
        for _, row in ipairs(group) do
            if row.id == id then
                -- A filter that does not match would keep the chosen row hidden: the click wins.
                if not MatchesFilter(row, window.moduleFilterText:lower()) then
                    window.moduleFilterText = ""
                    window.moduleFilter:SetText("")
                end
                window.moduleTab, window.moduleFocus, window.moduleFocusPending = key, id, true
                List.Layout(window)
                return true
            end
        end
    end
    return false
end

local function BuildSearch(window, page)
    window.moduleFilterText = ""
    window.moduleFilter = A.Input(page, A.PAD, 186, A.CONTENT, 32, Text("Search modules"), function(text)
        text = text:match("^%s*(.-)%s*$") or ""
        -- Focus stores the cleared query itself: only a changed query relists and returns to the top.
        if text == window.moduleFilterText then return end
        window.moduleFilterText = text
        List.Layout(window)
        window.moduleScroll:SetVerticalScroll(0)
    end)
    window.moduleNone = A.Text(page, 14, A.PAD + 10, 236, A.CONTENT - 20, 40, "muted")
    window.moduleNone:SetText(Text("No module matches this search."))
end

function List.Offered(spec)
    return not (spec and (spec.settingsOnly or spec.available and not spec.available()))
end

function List.Build(window, page, toggle, reset)
    window.moduleTab, window.moduleRows, window.moduleGroups = "modules", {}, { modules = {}, qol = {} }
    window.moduleTabs = A.Segments(page, A.PAD, 146, A.CONTENT, { "", "" }, function(index)
        window.moduleTab = index == 2 and "qol" or "modules"
        List.Layout(window)
        window.moduleScroll:SetVerticalScroll(0)
        Suite.Skin.AnimateContent(window.moduleScroll:GetScrollChild(), window.moduleTab, "installerMotion")
    end)
    BuildSearch(window, page)
    window.moduleScroll = A.List(page, A.PAD, 230, 372, 390)
    local content = window.moduleScroll:GetScrollChild()
    for _, id in ipairs(Suite.SuiteOrder) do
        local spec = Suite.SuiteCatalog[id]
        -- The catalog's client requirement: a module this client cannot run is not offered; settings only
        -- (Shapes) are no module to turn on.
        if List.Offered(spec) then
            local row = ModuleRow(window, content, id, toggle)
            window.moduleRows[#window.moduleRows + 1] = row
            local group = window.moduleGroups[spec and spec.addon == "MSUF_Suite_QualityOfLife" and "qol" or "modules"]
            group[#group + 1] = row
        end
    end
    window.moduleChanged = A.Text(page, 14, 908, A.DOCK + 18, 308, 20, "soft")
    window.moduleReset = A.Action(page, 908, A.DOCK + 40, 308, 24, Text("Reset modules to the preset"), reset, "link")
    window.moduleHint = A.Text(page, 13, 908, A.DOCK + 72, 308, 40, "muted")
    window.moduleHint:SetText(Text("Click an element in the preview to find its module."))
    List.Layout(window)
end

------------------------------------------------------------------ quick setup
-- A first install stages only the requested exceptions to the preset. The full setup still exposes the whole
-- catalog, scaling and review.
function List.FindBlocked(window)
    local blocked, notices = {}, {}
    for _, row in ipairs(window.moduleRows) do
        local spec = Suite.SuiteCatalog[row.id]
        for _, name in ipairs(spec and spec.conflicts or {}) do
            if Suite.Client.IsAddOnLoaded(name) then
                blocked[row.id] = name
                notices[#notices + 1] = Text(spec.title) .. " - " .. Text("Managed by %s"):format(name)
                break
            end
        end
    end
    window.quickBlocked, window.quickNotice = blocked, table.concat(notices, "  /  ")
end

-- A module another addon owns stays off in the quick setup, in the preview and in what Install writes. The
-- draft itself is left alone: the full setup shows the preset's own choice again.
function List.PreviewChoices(window, overrides)
    if not window.quick then return overrides end
    local choices = overrides
    for id in pairs(window.quickBlocked) do
        if overrides[id] ~= false then
            if choices == overrides then choices = Suite.CopyValue(overrides) end
            choices[id] = false
        end
    end
    return choices
end

local QUICK = { "cast", "actionbars", "cooldownManager", "buffReminders" }

function List.BuildQuick(window, page, toggle)
    window.quickButtons = {}
    for _, id in ipairs(QUICK) do
        local spec = Suite.SuiteCatalog[id]
        if id == "cast" or spec and not (spec.available and not spec.available()) then
            local index = #window.quickButtons
            local row = A.Switch(page, A.PAD + (index % 2) * 204, 536 + math.floor(index / 2) * 32, 188,
                id == "cast" and Text("Player Castbar") or Text(spec.title), function() toggle(id) end)
            row.key = id
            window.quickButtons[index + 1] = row
        end
    end
    window.quickHint = A.Text(page, 12, A.PAD, 604, A.CONTENT, 32, "muted")
end

-- frames: the MSUF frames the preview shows; profile and choices: the staged Suite profile.
function List.PaintQuick(window, frames, profile, choices)
    local notice = window.quickNotice
    for _, row in ipairs(window.quickButtons) do
        local on, available = false, false
        row:SetShown(window.quick)
        if row.key == "cast" then
            available = type(frames) == "table" and frames.general ~= nil
            on = available and frames.general.enablePlayerCastbar ~= false
        elseif window.quick then
            -- A module whose addon is off cannot run yet. Its choice is written all the same, so the switch shows it.
            local ok, reason = Suite.Suite.Availability(row.key)
            local value = profile and List.Enabled(profile, row.key, choices)
            available, on = value ~= nil and not window.quickBlocked[row.key], value == true
            if not ok and reason and notice == "" then notice = row.caption:GetText() .. " - " .. Suite.StatusText(reason, Text) end
        end
        A.Enable(row, available)
        A.SetOn(row, on)
    end
    window.quickHint:SetText(window.quick and notice or "")
end
