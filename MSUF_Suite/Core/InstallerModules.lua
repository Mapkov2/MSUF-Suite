local _, Suite = ...
-- The first-run picker separates primary modules from optional QoL helpers.
-- This view only stages choices; Installer owns the profile transaction.
local List = {}
Suite.InstallerModules = List
local Text = Suite.Text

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
    card:SetScript("OnEnter", function(self)
        local spec = Suite.SuiteCatalog[id]
        if not spec then return end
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
    card:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
    if input.SetAutoFocus then input:SetAutoFocus(false) end
    if input.SetFontObject then input:SetFontObject("GameFontHighlightSmall") end
    local hint = label(box, "GameFontDisableSmall", 8, -5, 320, 14, "muted")
    hint:SetText(Text("Filter modules…"))
    window.moduleFilterText = ""
    local function Sync()
        local raw = input.GetText and input:GetText() or ""
        window.moduleFilterText = raw:match("^%s*(.-)%s*$") or ""
        hint:SetShown(window.moduleFilterText == "")
        if scroll:IsShown() then
            List.Show(window, true)
            scroll:SetVerticalScroll(0)
        end
    end
    input:SetScript("OnTextChanged", Sync)
    input:SetScript("OnEscapePressed", function(self)
        if self.SetText and self.GetText and self:GetText() ~= "" then self:SetText("") end
        if self.ClearFocus then self:ClearFocus() end
    end)
    input:SetScript("OnEnterPressed", function(self) if self.ClearFocus then self:ClearFocus() end end)
    window.moduleFilterBox, window.moduleFilter = box, input
    local reset = navButton(window, 386, 260, 158, Text("Reset defaults"), function()
        if onReset then onReset() end
    end)
    reset:SetHeight(24)
    window.moduleReset = reset
    window.moduleLegend = label(window, "GameFontHighlightSmall", 36, -424, 508, 14, "muted")
    window.moduleLegend:SetText(Text("* = changed from the preset"))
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
        -- The catalog's client requirement: a module this client cannot run is not offered.
        if not (spec and spec.available and not spec.available()) then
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
        tab:SetScript("OnLeave", function(self) style(self, key == window.moduleTab) end)
        window.moduleTabs[key] = tab
    end
    BuildFilterBar(window, panel, label, navButton, scroll, onReset)
end
