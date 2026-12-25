local _, Suite = ...
-- The first-run picker separates primary modules from optional QoL helpers.
-- This view only stages choices; Installer owns the profile transaction.
local List = {}
Suite.InstallerModules = List
local Text = Suite.Text

-- A module choice overrides the factory value. Absent modules have no value.
function List.Enabled(profile, id, overrides)
    local config = profile.suite.modules[id]
    if not config then return nil end
    local override = overrides and overrides[id]
    if override ~= nil then return override == true end
    return config.enabled == true
end

function List.Paint(f, profile, overrides)
    for _, row in ipairs(f.moduleRows) do
        local enabled = profile ~= nil and List.Enabled(profile, row.id, overrides) == true
        local blocked = f.quick and f.quickBlocked[row.id]
        row:SetEnabled(not blocked)
        row:SetAlpha(blocked and .55 or 1)
        Suite.InstallerAppearance.Style(row, enabled)
        local tag = Text(enabled and "On" or "Off")
        row.state:SetText(overrides[row.id] ~= nil and ("* " .. tag) or tag)
    end
    if f.moduleReset then
        local dirty = next(overrides) ~= nil
        f.moduleReset:SetAlpha(dirty and 1 or 0.45)
        f.moduleReset:SetEnabled(dirty)
    end
end

-- Counts the modules step 4 offers on this client.
function List.Summary(frame, profile, overrides, useRaidEssentials)
    local enabled = 0
    for _, row in ipairs(frame.moduleRows) do
        if profile and List.Enabled(profile, row.id, overrides) then enabled = enabled + 1 end
    end
    local summary = Text("%d / %d enabled"):format(enabled, #frame.moduleRows)
    if not Suite.Client.isForever and profile and List.Enabled(profile, "cooldownManager", overrides) then
        summary = summary .. " - " .. (useRaidEssentials and Text("MSUF spec cooldowns") or Text("Blizzard cooldowns"))
    end
    return summary
end

local function ModuleRow(parent, id, panel, label, toggle)
    local card = panel(parent, 0, 0, 250, 22, true)
    card.id = id
    card.label = label(card, "GameFontHighlightSmall", 10, -4, 188, 16)
    card.label:SetText(Text((Suite.SuiteCatalog[id] and Suite.SuiteCatalog[id].title) or id))
    card.state = label(card, "GameFontNormalSmall", 198, -4, 42, 16)
    card.state:SetJustifyH("RIGHT")
    card.focus = label(card, "GameFontNormalSmall", 0, -4, 8, 16, "section")
    card.focus:SetText(">")
    card.focus:Hide()
    card:SetScript("OnClick", function() toggle(id) end)
    card:HookScript("OnEnter", function(self)
        local spec = Suite.SuiteCatalog[id]
        if not spec or Suite.Safety.IsForbidden(GameTooltip) then return end
        local tooltip = GameTooltip
        tooltip:SetOwner(self, "ANCHOR_RIGHT")
        tooltip:SetText(Text(spec.title or id))
        if type(spec.description) == "string" and spec.description ~= "" then
            tooltip:AddLine(Text(spec.description), 0.78, 0.84, 0.89, true)
        end
        local available, reason = Suite.Suite.Availability(id)
        if not available and reason then
            tooltip:AddLine(Suite.StatusText(tostring(reason), Text), 1, 0.45, 0.4, true)
        end
        tooltip:Show()
    end)
    card:HookScript("OnLeave", Suite.Safety.HideOwnedTooltip)
    card:HookScript("OnHide", Suite.Safety.HideOwnedTooltip)
    return card
end

local function MatchesFilter(row, query)
    if query == "" then return true end
    local text = row.searchText or ""
    return text:find(query, 1, true) ~= nil
end

function List.Show(window, shown)
    local scroll = window.moduleScroll
    scroll:SetShown(shown)
    if window.moduleFilterBox then window.moduleFilterBox:SetShown(shown) end
    if window.moduleReset then window.moduleReset:SetShown(shown) end
    window.moduleLegend:SetShown(shown)
    for key, tab in pairs(window.moduleTabs) do
        tab:SetShown(shown)
        window.moduleTabStyle(tab, key == window.moduleTab)
    end
    local query = (window.moduleFilterText or ""):lower()
    local source = query ~= "" and window.moduleRows or window.moduleGroups[window.moduleTab]
    local group = {}
    for _, row in ipairs(source) do
        if MatchesFilter(row, query) then group[#group + 1] = row end
    end
    local perColumn = math.max(1, math.ceil(#group / 2))
    Suite.Skin.RegisterMenu(scroll, "installerMotion")
    local content = scroll:GetScrollChild()
    content:SetSize(508, math.max(172, perColumn * 25))
    for _, row in ipairs(window.moduleRows) do
        row:Hide()
        row.focus:SetShown(shown and row.id == window.moduleFocus)
    end
    for index, row in ipairs(group) do
        local column = index > perColumn and 1 or 0
        local line = column == 0 and index - 1 or index - perColumn - 1
        row:ClearAllPoints()
        row:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", column * 258, content:GetHeight() - 22 - line * 25)
        row:SetShown(shown)
        if shown and window.moduleFocusPending and row.id == window.moduleFocus then
            scroll:SetVerticalScroll(math.min(line * 25, math.max(0, content:GetHeight() - scroll:GetHeight())))
            window.moduleFocusPending = nil
        end
    end
    if shown then Suite.Skin.AnimateContent(content, window.moduleTab, "installerMotion") end
end

function List.Focus(window, id)
    for key, group in pairs(window.moduleGroups) do
        for _, row in ipairs(group) do
            if row.id == id then
                -- A filter that does not match would keep the chosen row hidden: the click wins.
                if not MatchesFilter(row, (window.moduleFilterText or ""):lower()) then
                    window.moduleFilterText = ""
                    window.moduleFilter:SetText("")
                end
                window.moduleTab, window.moduleFocus, window.moduleFocusPending = key, id, true
                return true
            end
        end
    end
    return false
end

local function BuildFilterBar(window, panel, label, navButton, scroll, onReset)
    local box = panel(window, 36, 260, 342, 24)
    local input = CreateFrame("EditBox", nil, box)
    input:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -2)
    input:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 2)
    input:SetAutoFocus(false)
    input:SetFontObject("GameFontHighlightSmall")
    local hint = label(box, "GameFontDisableSmall", 8, -5, 320, 14, "muted")
    hint:SetText(Text("Filter modules…"))
    window.moduleFilterText = ""
    local function Sync()
        local raw = input:GetText()
        local text = raw:match("^%s*(.-)%s*$") or ""
        hint:SetShown(text == "")
        -- Focus stores the cleared query itself: only a changed query relists and returns to the top.
        if text == window.moduleFilterText then return end
        window.moduleFilterText = text
        if scroll:IsShown() then
            List.Show(window, true)
            scroll:SetVerticalScroll(0)
        end
    end
    input:SetScript("OnTextChanged", Sync)
    input:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then self:SetText("") end
        self:ClearFocus()
    end)
    input:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    window.moduleFilterBox, window.moduleFilter = box, input
    local reset = navButton(window, 386, 260, 158, Text("Reset defaults"), function()
        if onReset then onReset() end
    end)
    reset:SetHeight(24)
    window.moduleReset = reset
    window.moduleLegend = label(window, "GameFontHighlightSmall", 36, -424, 508, 14, "muted")
    window.moduleLegend:SetText(Text("* = changed from the preset"))
end

function List.Offered(spec)
    return not (spec and (spec.settingsOnly or spec.available and not spec.available()))
end

function List.Build(window, panel, label, navButton, style, toggle, onReset)
    -- ScrollFrameTemplate supplies native wheel input and a draggable bar on
    -- Retail and Forever. Content never extends into the footer/navigation.
    local scroll = CreateFrame("ScrollFrame", nil, window, "ScrollFrameTemplate")
    scroll:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 36, 82)
    scroll:SetSize(508, 172)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(508, 172)
    scroll:SetScrollChild(content)
    window.moduleScroll, window.moduleRows = scroll, {}
    window.moduleTab, window.moduleTabStyle = "modules", style
    window.moduleGroups, window.moduleTabs = { modules = {}, qol = {} }, {}
    for _, id in ipairs(Suite.SuiteOrder) do
        local spec = Suite.SuiteCatalog[id]
        -- The catalog's client requirement: a module this client cannot run is not offered; settings only
        -- (Shapes) are no module to turn on.
        if List.Offered(spec) then
            local row = ModuleRow(content, id, panel, label, toggle)
            local title = (spec and spec.title) or id
            row.searchText = (Text(title) .. " " .. title .. " " .. id):lower()
            window.moduleRows[#window.moduleRows + 1] = row
            local group = window.moduleGroups[spec and spec.addon == "MSUF_Suite_QualityOfLife" and "qol" or "modules"]
            group[#group + 1] = row
        end
    end
    for index, key in ipairs({ "modules", "qol" }) do
        local tab = navButton(window, 36 + (index - 1) * 258, 292, 250,
            Text(key == "modules" and "Modules" or "Quality of Life"), function()
                window.moduleTab = key
                List.Show(window, true)
                scroll:SetVerticalScroll(0)
            end)
        window.moduleTabs[key] = tab
    end
    BuildFilterBar(window, panel, label, navButton, scroll, onReset)
end

-- A first install stages only the requested exceptions to the preset. The
-- advanced installer still exposes the full catalog, scaling and review.
local function BlockedModules(window)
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
    window.quickBlocked = blocked
    window.quickNotice = table.concat(notices, "  /  ")
end

-- Trying another preset does not select it. Its conflicts still apply, but
-- previewing it must not write choices into that preset's draft.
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

function List.PrepareQuick(window, layout, overrides, factory)
    if not window.quick then return end
    if not window.quickLayout then BlockedModules(window) end
    window.quickLayout = layout
    window.quickProfile = factory()
    if not window.quickProfile then return end
    local modules = window.quickProfile.suite.modules
    for id in pairs(window.quickBlocked) do
        if modules[id] then overrides[id] = false end
    end
end

local function QuickButtons(window, toggle)
    local buttons = {}
    local function Add(id, name, click)
        local button = Suite.InstallerAppearance.Button(window, 36 + #buttons * 129, 136, 121, "", click)
        button.caption:SetFontObject("GameFontHighlightSmall")
        button.caption:SetSize(117, 30)
        button.key, button.title = id, name
        button:HookScript("OnEnter", function(self)
            if not self.reason or Suite.Safety.IsForbidden(GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.reason)
            GameTooltip:Show()
        end)
        button:HookScript("OnLeave", Suite.Safety.HideOwnedTooltip)
        button:HookScript("OnHide", Suite.Safety.HideOwnedTooltip)
        buttons[#buttons + 1] = button
    end
    Add("cast", Text("Player Castbar"), function()
        local frames = window.layoutPreview.frameColorFrames
        if type(frames) == "table" and frames.general then
            Suite.InstallerFrameColors.SetPlayerCastbar(frames.general.enablePlayerCastbar == false)
            Suite.Installer.Refresh()
        end
    end)
    for _, id in ipairs({ "actionbars", "cooldownManager", "buffReminders" }) do
        local spec = Suite.SuiteCatalog[id]
        if spec and not (spec.available and not spec.available()) then
            Add(id, Text(spec.title), function() toggle(id) end)
        end
    end
    return buttons
end

function List.PaintQuick(window, second, toggle, enabled)
    local visible = window.quick and second
    if visible then
        window.quickButtons = window.quickButtons or QuickButtons(window, toggle)
        if window.quickNotice ~= "" then window.body:SetText(window.quickNotice) end
    end
    for _, button in ipairs(window.quickButtons or {}) do
        button:SetShown(visible)
        if visible then
            local id, on, available = button.key
            if id == "cast" then
                local frames = window.layoutPreview.frameColorFrames
                available = type(frames) == "table" and frames.general ~= nil
                on = available and frames.general.enablePlayerCastbar ~= false
            else
                local ok, reason = Suite.Suite.Availability(id)
                button.reason = not ok and reason and Suite.StatusText(reason, Text) or nil
                local value = window.quickProfile and enabled(window.quickProfile, id)
                available, on = ok and value ~= nil and not window.quickBlocked[id], ok and value
            end
            button:SetEnabled(available == true)
            button:SetAlpha(available and 1 or .55)
            Suite.InstallerAppearance.Style(button, on == true)
            button.caption:SetText(button.title .. "|n" .. Text(on and "On" or "Off"))
        end
    end
end
