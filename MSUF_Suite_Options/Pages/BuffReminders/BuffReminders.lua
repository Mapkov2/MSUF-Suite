local _, P = ...
-- The Buff Reminders page (Suite editor pattern v2) on the shared editor shell (Menu/EditorShell.lua):
-- Reminders | Icons and place | When shown. BuffRemindersRegistry.lua registers the parts and settings at load,
-- BuffRemindersHomesData.lua puts them into the homes of the three tabs, BuffRemindersAdapter.lua has the module
-- hooks and the editors that host the page's own builders, BuffRemindersTiles.lua draws the tiles. This file keeps
-- the gates, the tab bar, the top bar and the layout of the tab "Reminders": its tiles and settings take the room
-- of the parts list and the settings column (the list is not needed there), the preview keeps its width.
local M, W, Tr = P.M, P.W, P.Tr
local PAGE, ID = "suite_buffReminders", "buffReminders"
-- The recommended consumables use Retail's items and equipment rules.
P.Requires.modernEquipment = function() return P.Suite.Client.modernEquipment == true end
P.Requires.foreverEquipment = function() return P.Suite.Client.isForever == true end

-- Class reminders and Warlock demon checks apply to their own class.
P.Gates[ID] = function(rule)
    local expected = rule.foreverClass
    if expected then
        local _, class = UnitClass("player")
        return P.Suite.Client.isForever == true and P.Suite.Public(class) and class == expected
    end
    local only = rule.onlyClass or (rule.section == "demons" and "WARLOCK" or nil)
    if only then
        local _, class = UnitClass("player")
        if P.Suite.Public(class) and type(class) == "string" and class ~= "" and class ~= only then
            return false, "Applies to another class."
        end
    end
    if rule.key == "readyCheckRaidBuffNames" then return P.Suite.Client.modernEquipment == true end
    if rule.key == "campfireBuff" or rule.key == "personalBuffWarningSeconds" then return P.Suite.Client.isForever == true end
    return true
end

------------------------------------------------------------------ top bar
local function TopSpec()
    local action = P.PlannerAction("preparation")
    local section = PAGE .. "_buffReminders_module"
    return { page = PAGE, module = ID,
        buttons = { { id = "planner", label = action[1], click = action[2], enabled = action[3],
            meta = P.Meta(PAGE, ID, "action." .. action.key, "action", section) } },
        switch = { label = "Enable Buff Reminders", get = function() return P.Get(ID, "enabled") end,
            set = function(value) P.Set(ID, "enabled", value) end, meta = P.Meta(PAGE, ID, "enabled", "setting", section) } }
end

------------------------------------------------------------------ tabs
-- The tab shown last stays (menu state); each tab opens on its first home, "Reminders" on the tile picked last.
local TABS = { { value = "reminders", text = "Reminders" }, { value = "icons", text = "Icons and place" },
    { value = "shown", text = "When shown" } }
local FIRST = { icons = "icons", shown = "hide" }
local DEFAULT_TILE = "classBuff"

local function TabState() return P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_BuffRemindersTabs") end
local function CurrentTab()
    local tab = TabState().tab
    return (tab == "icons" or tab == "shown") and tab or "reminders"
end

-- The reminders tab: the settings column takes the parts list's room too, the preview stands where it stood.
local function Takeover(ui)
    if not P.EditorHomes.Of(ui.mod) then return end -- the tiles that need the room come with the homes
    local columns = ui.columns
    ui.elementPanel:SetShown(CurrentTab() ~= "reminders")
    if CurrentTab() ~= "reminders" or not columns or columns.stacked then return end
    -- The Suite's fallback columns (older hosts) carry no gap or listX: parts list first, then the preview.
    local gap = columns.gap or (columns.previewX - columns.list)
    local width = columns.list + gap + columns.inspector
    local previewFirst = (columns.preview or 0) > 0
        and columns.previewX < math.min(columns.listX or 0, columns.inspectorX)
    local x = previewFirst and columns.preview + gap or 0
    local inspector = ui.inspector
    inspector:ClearAllPoints()
    inspector:SetPoint("TOPLEFT", ui.body, "TOPLEFT", x, 0)
    inspector:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", x, 0)
    inspector:SetWidth(width)
    local column = ui.previewColumn
    if column and (columns.preview or 0) > 0 then
        local previewX = previewFirst and 0 or width + gap
        column:ClearAllPoints()
        column:SetPoint("TOPLEFT", ui.body, "TOPLEFT", previewX, 0)
        column:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", previewX, 0)
        column:SetWidth(columns.preview)
    end
end

-- keep: the jump that asked brings its own part.
local function ShowTab(page, tab, keep)
    local state = TabState()
    local changed = state.tab ~= tab
    state.tab = tab
    if page.selector then page.selector:Refresh() end
    local ui = page.ui
    if not ui or not changed and not keep then return end
    if not keep then
        ui.inspectedKey = tab == "reminders" and (state.tile or DEFAULT_TILE) or FIRST[tab]
        ui.preview:Select(ui.inspectedKey) -- the preview's frame follows the new pick
    end
    ui.homeShown = nil
    ui:Layout()
end

local function TabBar(ctx, head, page)
    local values = {}
    for index, tab in ipairs(TABS) do values[index] = { value = tab.value, text = Tr(tab.text) } end
    page.selector = W.ScopeOverrideBar(ctx, head, { values = values, width = 460, maxRight = 460, label = "",
        labelWidth = 0, startX = 16, getValue = CurrentTab, setValue = function(tab) ShowTab(page, tab) end })
    M.BindSegment(ctx, page.selector, CurrentTab, function(tab) ShowTab(page, tab) end, P.Meta(PAGE, ID, "view.tab", "ephemeral"))
end

-- Hooks that need the page: the homes layer asks for the tab and opens the one of a jump's home (search hit,
-- preview click, nav); the tile picked last is where the tab "Reminders" opens next time. They join the module's
-- adapter in the page's Attach. Adapter.page: the page copy on screen (Maximize builds a second one).
local Adapter = P.BuffRemindersAdapter
local selectInPreview = Adapter.Select
local HOOKS = {
    HomesTab = function() return CurrentTab() end,
    SetHomesTab = function(_, tab)
        if Adapter.page then ShowTab(Adapter.page, tab, true) end
    end,
    Select = function(ui, part, show)
        if part and part.listGroup ~= "icons" and part.listGroup ~= "shown" and part.listGroup ~= "global" then
            TabState().tile = part.key
        end
        return selectInPreview(ui, part, show)
    end,
}

------------------------------------------------------------------ page
local function Build(ctx)
    local page = {}
    page.ui = P.EditorShell.Attach(ctx, { module = ID, title = "Buff Reminders", height = 640, adapter = HOOKS,
        actions = function(head, shell)
            TabBar(ctx, head, page)
            P.EditorTopBar.Actions(ctx, head, shell, TopSpec())
        end,
        room = function(width) return P.EditorTopBar.Room(width, TopSpec()) end,
        preview = function(shell, parent) return P.BuffRemindersPreview.New(shell, parent) end })
    Adapter.page = page
    page.showTab = function(tab) ShowTab(page, tab) end
    local ui = page.ui
    if ui then
        local paint = ui.Paint
        function ui:Paint(...)
            Takeover(self)
            paint(self, ...)
            self.preview:ShowFields()
        end
        ui.body:HookScript("OnShow", function() Adapter.page = page end)
        ui.inspectedKey = CurrentTab() == "reminders" and (TabState().tile or DEFAULT_TILE) or FIRST[CurrentTab()]
        ui:Layout()
    end
end

P.RegisterPage({ key = PAGE, label = "Buff Reminders", title = "Buff Reminders", build = Build, icon = { 7, 1 },
    nav = "combat", navOrder = 3,
    aliases = { "buffreminders", "buffs", "reminders", "consumables", "poisons", "deadly poison", "instant poison" } })
