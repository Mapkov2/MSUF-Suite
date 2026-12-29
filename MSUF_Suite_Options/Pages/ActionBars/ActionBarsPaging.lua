local _, P = ...
local Suite, S, M, W, Tr = P.Suite, P.S, P.M, P.W, P.Tr
local ID, PAGE, SECTION = "actionbars", "suite_actionbars", "suite_actionbars_paging_rules"
local NO_RULE, LAST_MANUAL_PAGE, LAST_FORM_PAGE = 0, 6, 11
local TRIGGERS = {
    { value = "[mod:shift]", modifier = "Shift" },
    { value = "[mod:ctrl]", modifier = "Ctrl" },
    { value = "[mod:alt]", modifier = "Alt" },
    { value = "[@target,harm]", label = "Hostile target" },
    { value = "[@target,help]", label = "Friendly target" },
    { value = "[combat]", label = "In combat" },
    { value = "[mounted]", label = "Mounted" },
}

-- Bar 1's older one-number rows (Page while holding Shift, ...) come first in the bar's page driver
-- (MSUF_Suite_ActionBars/Paging.lua AB.PageDriver): while one is set, this trigger's page is greyed here and a
-- link opens that row, so a change here never goes without effect. Both keys stay (no profile is rewritten).
local OLDER = { ["[mod:shift]"] = "pageShift", ["[mod:ctrl]"] = "pageCtrl", ["[mod:alt]"] = "pageAlt",
    ["[@target,harm]"] = "pageHostile", ["[@target,help]"] = "pageFriendly" }
local LINK = "  \226\128\186"

-- Driver precedence on bar 1, independent of the display order in the trigger dropdown.
local DRIVER_ORDER = { "[mod:shift]", "[mod:ctrl]", "[mod:alt]", "[@target,help]", "[@target,harm]" }
local Page = {}
P.ActionBarPagingPage = Page

-- The older row that holds `trigger` on bar `index`, or nil. The page driver drops a page another bar owns.
function Page.OlderKey(index, trigger, config, claims)
    local key = index == 1 and OLDER[trigger]
    local page = key and tonumber(P.Get(ID, key)) or 0
    if page <= 0 then return nil end
    config = config or S.Config(ID)
    if Suite.ActionBarPagingPageAllowed(config, 1, page, claims or Suite.ActionBarPageClaims(config)) then return key, page end
end

local function TriggerChoices()
    local choices, labels = {}, {}
    for _, trigger in ipairs(TRIGGERS) do
        local label = trigger.modifier and Tr("Hold %s"):format(Tr(trigger.modifier)) or Tr(trigger.label)
        choices[#choices + 1] = { value = trigger.value, text = label, translate = false }
        labels[trigger.value] = label
    end
    return choices, labels
end

-- Editable rules are an ordered list of the supported triggers, each used once.
-- Compound conditions, unconditional fallbacks and other macro syntax stay in the manual editor.
local function ReadRules(text, labels)
    if not text:find("%S") then return {} end
    local parsed = Suite.ParseActionBarPaging(text)
    if not parsed or parsed.final then return nil end
    local rules, seen = {}, {}
    for clause in parsed.driver:gmatch("[^;]+") do
        local trigger, page = clause:match("^%s*(%b[]) (%d+)$")
        if not trigger or not labels[trigger] or seen[trigger] then return nil end
        rules[#rules + 1] = { trigger = trigger, page = tonumber(page) }
        seen[trigger] = true
    end
    return rules
end

local function PageLabel(page, index)
    if page == Suite.ActionBarHomePages[index] then return Tr("Page %d (normal page)"):format(page) end
    if index == 1 and page > LAST_MANUAL_PAGE then return Tr("Page %d (form page)"):format(page) end
    return Tr("Page %d"):format(page)
end

local function ChoicesFor(index)
    local choices = { { value = NO_RULE, text = Tr("No rule"), translate = false } }
    local home = Suite.ActionBarHomePages[index]
    if not home then return choices end
    local config = S.Config(ID)
    local claims = Suite.ActionBarPageClaims(config)
    local last = index == 1 and LAST_FORM_PAGE or math.max(LAST_MANUAL_PAGE, home)
    for page = 1, last do
        if page == home or page >= 2 and page <= (index == 1 and LAST_FORM_PAGE or LAST_MANUAL_PAGE) then
            local allowed, reason, a, b = Suite.ActionBarPagingPageAllowed(config, index, page, claims)
            choices[#choices + 1] = { value = page, text = PageLabel(page, index), translate = false,
                disabled = not allowed, tooltip = not allowed and Tr(reason):format(a, b) or nil }
        end
    end
    return choices
end

local function Find(rules, trigger)
    for index, rule in ipairs(rules or {}) do
        if rule.trigger == trigger then return index, rule.page end
    end
end

local function UpdatedText(rules, trigger, page)
    local match = Find(rules, trigger)
    local clauses = {}
    for index, rule in ipairs(rules) do
        local target = index == match and page or rule.page
        if target ~= NO_RULE then clauses[#clauses + 1] = rule.trigger .. " " .. target end
    end
    if not match and page ~= NO_RULE then clauses[#clauses + 1] = trigger .. " " .. page end
    return table.concat(clauses, "; ")
end

local function Status(rules, labels, index)
    if not Suite.ActionBarHomePages[index] then return Tr("Custom paging is not available for this bar.") end
    local config, lines, overrides, claims = S.Config(ID), {}
    if index == 1 then
        for _, trigger in ipairs(DRIVER_ORDER) do
            if (tonumber(config[OLDER[trigger]]) or 0) > 0 then
                claims = claims or Suite.ActionBarPageClaims(config)
                local _, page = Page.OlderKey(index, trigger, config, claims)
                if page then
                    overrides = overrides or {}
                    overrides[trigger] = true
                    lines[#lines + 1] = labels[trigger] .. " \226\128\186 " .. PageLabel(page, index)
                end
            end
        end
    end
    if not rules or #rules > 0 then
        local parsed, why, a, b = Suite.ActionBarPaging(config, index, claims)
        if parsed == false then
            lines[#lines + 1] = Tr("This bar is off; its paging applies once it is on.")
        elseif not parsed then
            lines[#lines + 1] = Tr("Not applied: %s"):format(Tr(why):format(a, b))
        end
        if not rules and parsed ~= nil then lines[#lines + 1] = Tr("Edit this bar's rule under Macro conditions.") end
        for _, rule in ipairs(rules or {}) do
            if not (overrides and overrides[rule.trigger]) then
                lines[#lines + 1] = labels[rule.trigger] .. " \226\128\186 " .. PageLabel(rule.page, index)
            end
        end
    elseif #lines == 0 then
        return Tr("No page switching rules set.")
    end
    return table.concat(lines, "\n")
end

-- The visible reason under a greyed "Switch to page": "Set in <older row> ›" opens that row. link:Paint(key, top)
-- shows it for `key` (nil hides it) at `top` and returns the y the status text starts at.
function Page.OlderLink(body, top, width)
    local T = P.T
    local link = CreateFrame("Button", nil, body)
    link:SetPoint("TOPLEFT", body, "TOPLEFT", 16, top)
    link:SetSize(width, 16)
    link.text = T.Font(link, "GameFontHighlightSmall", "", T.colors.accent or T.colors.text)
    link.text:SetPoint("LEFT", link, "LEFT", 0, 0)
    link.text:SetJustifyH("LEFT")
    P.HM.SkipHistoryCheckpoint(link)
    link:SetScript("OnClick", function(self)
        if self.key and not P.Combat() then P.EditorRegistry.Module(ID).nav.Reveal(self.key) end
    end)
    function link.Paint(self, key, y)
        self.key = key
        self:SetShown(key ~= nil)
        if not key then
            self.reason = nil
            return y
        end
        self.reason = Tr("Set in \"%s\""):format(Tr(P.catalog[ID].rules[key].label))
        P.SetTranslatedText(self.text, self.reason .. LINK)
        return y - 20
    end
    link:Hide()
    return link
end

local function EditorLayout(body, width)
    local title = "Switch the actions on this bar when a condition is met. The first matching rule wins."
    local help = P.Description(body, title, 16, -18, width)
    local y = -30 - math.max(14, math.ceil(help:GetStringHeight() or 14))
    local wide = width >= 460
    local cell = wide and math.floor((width - 12) / 2) or width
    local targetX, targetY = wide and 28 + cell or 16, wide and y or y - 52
    return y, cell, targetX, targetY
end

-- The guided paging editor in `body` (the Page switching part's inline row,
-- below the bar's manual paging text). Returns the bottom y; resize(bottom, browsed)
-- follows a status text that grows or shrinks (browsed: by another trigger, without a write).
function Page.Editor(ctx, body, selected, width, resize)
    width = math.max(240, width or 410)
    local y, cell, targetX, targetY = EditorLayout(body, width)
    local triggerChoices, labels = TriggerChoices()
    local trigger = triggerChoices[1].value
    local cachedText, rules
    local function Key() return "bar" .. selected() .. "Paging" end
    local function Read()
        local text = P.Get(ID, Key()) or ""
        if text ~= cachedText then
            cachedText, rules = text, ReadRules(text, labels)
        end
        return rules
    end
    local function Enabled()
        local rule = P.catalog[ID].rules[Key()]
        return rule and not rule.hidden and Read() ~= nil and P.RuleEnabled(ID, rule)
    end
    local function TargetPage()
        local _, override = Page.OlderKey(selected(), trigger)
        if override then return override end
        local _, page = Find(Read(), trigger)
        return page or NO_RULE
    end
    local function SetPage(page)
        if not Enabled() or Page.OlderKey(selected(), trigger) or type(page) ~= "number" or page == TargetPage() then return end
        if page ~= NO_RULE then
            local config = S.Config(ID)
            if not Suite.ActionBarPagingPageAllowed(config, selected(), page, Suite.ActionBarPageClaims(config)) then return end
        end
        P.Set(ID, Key(), UpdatedText(Read(), trigger, page))
    end
    local target, Refresh
    local condition = M.BindDropdownAt(ctx, body, Tr("When to switch"), 16, y, triggerChoices, cell,
        function() return trigger end, function(value)
            if not labels[value] then return end
            trigger = value
            target:SetValue(TargetPage())
            Refresh(true)
        end, P.Meta(PAGE, ID, "paging.trigger", "ephemeral", SECTION))
    target = M.BindDropdownAt(ctx, body, Tr("Switch to page"), targetX, targetY,
        function() return ChoicesFor(selected()) end, cell, TargetPage, SetPage,
        P.Meta(PAGE, ID, "paging.destination", "ephemeral", SECTION))
    P.StyleMenuControl(condition)
    P.StyleMenuControl(target)
    local statusY = targetY - 54
    local older = Page.OlderLink(body, statusY, width)
    if W.SetControlDisabledReason then W.SetControlDisabledReason(target, function() return older.reason end) end
    local status = P.Text(body, "", 16, statusY, width)
    local lastBottom
    function Refresh(browsed)
        local enabled = Enabled() and true or false
        local top = older:Paint(Page.OlderKey(selected(), trigger), statusY)
        W.SetControlEnabled(condition, enabled)
        W.SetControlEnabled(target, enabled and not older.key)
        status:ClearAllPoints()
        status:SetPoint("TOPLEFT", body, "TOPLEFT", 16, top)
        P.SetTranslatedText(status, Status(Read(), labels, selected()))
        local bottom = top - math.max(14, math.ceil(status:GetStringHeight() or 14))
        if lastBottom ~= bottom then
            lastBottom = bottom
            if resize then resize(bottom, browsed) end
        end
    end
    M.TrackRefresh(ctx, Refresh)
    Refresh()
    return lastBottom
end
