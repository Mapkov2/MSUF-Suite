local _, P = ...
local Tr = P.Tr
local ID, PAGE = "navigation", "suite_qualityOfLife"
local KEYS = { markerSize = 2, cardWidth = 2, navigatorX = 2, navigatorY = 2, beamHeight = 2, fontSize = 2 }
-- Sizes and the direction display offset are edited in the preview (grips,
-- drag, the fields under it: NavigationPreview.lua), never in a tab.
local IN_PREVIEW = { markerSize = true, cardWidth = true, beamHeight = true, fontSize = true,
    navigatorX = true, navigatorY = true }

local function TabRules(rules)
    local list = {}
    for _, rule in ipairs(rules) do
        if not IN_PREVIEW[rule.key] then list[#list + 1] = rule end
    end
    return list
end
local TAB_LABELS = { "Basics", "Appearance", "Destinations", "Sounds", "Guides" }
-- A column narrower than this lists the action buttons one per row.
local TWO_BUTTON_COLUMNS_FROM = 440

local function Enabled()
    return P.S.Status(ID) == "Active" and not P.Combat()
end

local function Import()
    P.AskText("navigation-import", P.Tr("Paste one /way command per line; nothing is tracked until you choose a place."),
        function(text)
            local navigation = P.S.Navigation
            if not navigation or not Enabled() then return end
            local _, message = navigation.Import(text)
            if message then P.S.Print(message) end
        end, 6500)
end

local function Actions(ctx, parent, section, y, width)
    local buttons = {
        { "Saved places", function() P.S.Navigation.OpenPlaces() end },
        { "Save my position", function() P.S.Navigation.SaveHere() end },
        { "Import waypoints", Import },
        { "Stop navigation", function() P.S.Navigation.Clear() end },
        { "Plan current route", function() P.S.Navigation.PlanRoute() end },
        { "Next route step", function() P.S.Navigation.NextStep() end },
        { "Preview navigation sound", function() P.S.Navigation.Play(P.S.Config(ID), true) end },
    }
    if P.Suite.Client.isForever then
        buttons[#buttons + 1] = { "Cozy Sleeping Bag", function() P.S.Navigation.OpenSleepingBag() end }
    end
    local columns = width >= TWO_BUTTON_COLUMNS_FROM and 2 or 1
    for index, button in ipairs(buttons) do
        local column, row = (index - 1) % columns, math.floor((index - 1) / columns)
        P.Button(ctx, parent, button[1], 16 + column * width / columns, y - row * 35,
            columns == 1 and width or width / columns - 6,
            button[2], Enabled, P.Meta(PAGE, ID, "action." .. index, "action", section))
    end
    return y - math.ceil(#buttons / columns) * 35 - 10
end

local function NavigationTabs(ctx, parent, sectionId, width, sections, y, selectTab)
    local picker = { ctx = ctx, header = parent, width = width, selected = 1, spec = { page = PAGE, module = ID } }
    local values = {}
    for index in ipairs(sections) do
        values[index] = { value = index, text = Tr(TAB_LABELS[index]),
            meta = P.Meta(PAGE, ID, "tab." .. index, "action", sectionId) }
    end
    local row, choose = P.MenuWorkspace.WrappingTabs(picker, values, function(index)
        picker.selected = index
        selectTab(index)
        return true
    end)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
    for _, item in ipairs(row.items) do
        local index = item.id
        item.button:SetScript("OnClick", function()
            if P.Combat() then return end
            choose(index)
            P.Refresh()
        end)
    end
    P.M.TrackRefresh(ctx, function()
        local enabled = not P.Combat()
        for _, item in ipairs(row.items) do item.button:SetEnabled(enabled) end
    end)
    return row, choose
end

-- The tabs of the settings below the action buttons; returns the tab choice and the settings' bottom y.
local function BuildTabs(ctx, parent, group, sectionId, width, sections, keywords, register, y, onResize)
    local panels, choose = {}, nil
    local function Select(index)
        if choose then choose(index) end
    end
    local tabs, active, lastBottom
    local function Bottom()
        return y - tabs:GetHeight() - 8 - panels[active]:GetHeight()
    end
    local function Layout()
        if not active then return end
        local bottom = Bottom()
        if bottom == lastBottom then return end
        local ready = lastBottom ~= nil
        lastBottom = bottom
        if ready then onResize(bottom) end
    end
    tabs, choose = NavigationTabs(ctx, parent, sectionId, width, sections, y, function(index)
        active = index
        for number, panel in ipairs(panels) do panel:SetShown(number == index) end
        Layout()
    end)
    local content = CreateFrame("Frame", nil, parent)
    content:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", -16, -8)
    content:SetSize(width, 1)
    for index, section in ipairs(sections) do
        local panel = CreateFrame("Frame", nil, content)
        panel:SetPoint("TOPLEFT")
        panel:SetSize(width, 32)
        panels[index] = panel
        local bottom, entries = P.QoLColumns.RuleGrid(ctx, panel, PAGE, ID, TabRules(section.rules), -4, width - 32, sectionId)

        register(group, sectionId, entries, keywords, function() Select(index) end)
        panel:SetHeight(math.max(40, -bottom + 8))
    end
    Select(1)
    tabs:HookScript("OnSizeChanged", Layout)
    return Select, lastBottom
end

-- The waypoint preview on the left, the action buttons and the settings tabs on the right
-- (QualityOfLife/QoLPreviewColumns.lua).
function P.BuildNavigationDetails(ctx, parent, group, sectionId, width, sections, allRules, keywords, register, resize)
    local chooseTab
    local bottom = P.QoLColumns.Build(ctx, parent, width, resize, {
        preview = function(column, y, columnWidth, stageHeight)
            return P.BuildNavigationPreview(ctx, column, columnWidth, function(key)
                if chooseTab then chooseTab(KEYS[key] or 1) end
            end, y, stageHeight)
        end,
        settings = function(column, y, columnWidth, onResize)
            y = Actions(ctx, column, sectionId, y, columnWidth - 32)
            local tabsBottom
            chooseTab, tabsBottom = BuildTabs(ctx, column, group, sectionId, columnWidth, sections, keywords, register, y,
                onResize)
            return tabsBottom
        end,
    })
    local shortcut = P.AttachRuleColors(parent, group.title, ID, allRules)
    if shortcut then
        P.M.RegisterControlMetadata(shortcut, P.Meta(PAGE, ID, "action.colors.enabled", "action", sectionId),
            Tr("%s Colors"):format(Tr(group.title)), "button")
    end
    return bottom, -bottom + 12, shortcut
end
