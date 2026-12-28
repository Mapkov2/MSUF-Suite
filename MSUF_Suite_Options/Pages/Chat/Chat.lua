local _, P = ...
-- The Chat page (pattern v2): Parts | Preview | Inspector on the shared editor
-- shell (Menu/EditorShell.lua). The registry (ChatRegistry*.lua) places every
-- setting of the five modules the page shows; ChatEditor.lua is the adapter
-- (other modules' rows, host rows, action rows) and ChatEditorPreview.lua
-- puts the chat preview into the preview column. This file keeps the row
-- builders of the settings that have no catalog rule (P.ChatRows) and the page.
local Tr = P.Tr
local PAGE, ID = "suite_chat", "chat"
P.Gates[ID] = function(rule)
    -- The fade acts only while a delay is set; 0 is off, which an enableKey cannot say.
    if rule.key == "idleAlpha" or rule.key == "idleFadeDuration" or rule.key == "idleIgnoreProgress"
        or rule.key == "idleFadeIn" then
        if P.Get(ID, "idleSeconds") <= 0 then
            return false, Tr('Choose a value above 0 for "%s".'):format(Tr("Fade after inactivity (seconds)")),
                "idleSeconds", "choice"
        end
        return true
    end
    if rule.key == "fontShadow" or rule.key == "fontShadowOpacity"
        or rule.key == "fontShadowDistance" then
        if P.Get(ID, "fontRendering") == P.Suite.FontRendering.SLUG then
            return false, Tr("Choose %s for \"%s\"."):format(
                Tr("Smooth") .. " / " .. Tr("Sharp / pixel"), Tr("Font rendering")), "fontRendering", "choice"
        end
        return true
    end
    if rule.key == "inputPushMessages" and P.Get(ID, "inputTop") then
        return false, Tr("Turn off \"%s\" to change this."):format(Tr(P.catalog[ID].rules.inputTop.label)), "inputTop", true
    end
    return true
end
local Rows = {}
P.ChatRows = Rows

function Rows.ArrowBlockReason()
    if P.Get(ID, "enabled") and P.Get(ID, "saveInputHistory") then
        return P.catalog.chatComfort.rules.chatArrows.tooltip
    end
end

P.Gates.chatComfort = function(rule)
    local reason = rule.key == "chatArrows" and Rows.ArrowBlockReason()
    if reason then return false, reason, "saveInputHistory", true end
    return true
end

function Rows.CraftingWindow(section)
    local row = P.Meta(PAGE, ID, "ownTradeskillsWindow", "setting", section)
    row.id, row.label, row.kind = "ownTradeskillsWindow", Tr("Crafting filter chat window"), "dropdown"
    row.settingKey = row.id
    row.values = function()
        local values = { { value = 0, text = Tr("All chat windows") } }
        for index = 1, math.min(Constants.ChatFrameConstants.MaxChatWindows, 12) do
            local title = P.Suite.PublicText((GetChatWindowInfo(index)))
            if title and title ~= "" then
                values[#values + 1] = { value = index, text = ("%s (%d)"):format(title, index) }
            end
        end
        return values
    end
    row.get = function() return P.Get(ID, row.id) end
    row.enableKey, row.key = "ownTradeskillsOnly", row.id
    row.isEnabled = function(explain) return P.RuleEnabled(ID, row, nil, explain) end
    row.set = function(value) if row.isEnabled() then P.Set(ID, row.id, value) end end
    return row
end

function Rows.GuildMemberAlert(section)
    local key = "guildMemberNotify"
    local function Current()
        local value = C_CVar.GetCVar(key)
        if P.Suite.Public(value) and type(value) == "string" then return value == "1" end
    end
    local row = P.Meta(PAGE, ID, key, "setting", section)
    row.id, row.label, row.kind = key, Tr("Guild login messages"), "toggle"
    row.historyMode, row.get = "none", Current
    row.set = function(value)
        if P.Combat() then return end
        local current = Current()
        if current ~= nil and current ~= value then C_CVar.SetCVar(key, value and "1" or "0") end
    end
    return row
end

function Rows.SystemMessageColor(section)
    local key = "nativeSystemChatColor"
    local skin = P.Suite.Skin
    local row = P.Meta(PAGE, ID, key, "setting", section)
    row.id, row.label, row.kind = key, Tr("Blizzard color for system messages"), "toggle"
    row.historyMode = "none"
    row.get = function() return skin.GetNativeSystemChatColor() == true end
    row.set = function(value)
        return P.SkinPageKit.Change(P.SkinPageKit.LoadedEngine(), row.label, "theme." .. key,
            function() return skin.SetNativeSystemChatColor(value) end)
    end
    row.isEnabled = function(explain)
        if P.Combat() then return false, explain and P.StatusLine("combat") end
        if skin.GetNativeSystemChatColor() == nil then return false, explain and Tr("Enable skinning to edit the system message color.") end
        return true
    end
    return row
end

local TIMESTAMP_KEYS = {
    "TIMESTAMP_FORMAT_HHMM", "TIMESTAMP_FORMAT_HHMMSS",
    "TIMESTAMP_FORMAT_HHMM_AMPM", "TIMESTAMP_FORMAT_HHMMSS_AMPM",
    "TIMESTAMP_FORMAT_HHMM_24HR", "TIMESTAMP_FORMAT_HHMMSS_24HR",
}
local function TimestampValues()
    local values = { { value = "none", text = Tr("Off") } }
    local example = { year = 2010, month = 12, day = 15, hour = 15, min = 27, sec = 32 }
    local when = time(example)
    for _, key in ipairs(TIMESTAMP_KEYS) do
        local format = _G[key]
        if type(format) == "string" and format ~= "" then
            local label = TimeUtil.BetterDate(format, when) or format
            values[#values + 1] = { value = format, text = label }
        end
    end
    return values
end

-- Blizzard's own timestamp setting (all chat windows).
function Rows.Timestamp(section)
    local row = P.Meta(PAGE, ID, "timestamp", "setting", section)
    row.id, row.label, row.kind = "timestamp", Tr("Timestamps (Blizzard setting)"), "dropdown"
    row.values = TimestampValues
    local function Held()
        local chat = P.S.instances.chat
        return chat and chat.active and P.Get(ID, "hideNativeTimestamps")
    end
    row.isEnabled = function(explain)
        if not Held() then return true end
        return false, explain and Tr('Turn off "%s" to change this.'):format(Tr(P.catalog[ID].rules.hideNativeTimestamps.label))
    end
    row.get = function()
        local current = C_CVar.GetCVar("showTimestamps")
        if Held() then current = P.S.CVarBaseline(ID, "showTimestamps", current) end
        return P.Suite.PublicText(current) or "none"
    end
    row.set = function(value) if type(value) == "string" and not Held() then C_CVar.SetCVar("showTimestamps", value) end end
    row.settingKey = "showTimestamps"
    -- The draft carries a sample format, never a native settings write.
    row.previewModule, row.previewKey = ID, function() return "showTimestamps" end
    row.previewValues = function(value) return { previewTimestamp = value } end
    return row
end

-- Saved history: clear it, search it, or open the whisper archive.
function Rows.History(clear, whispers)
    if P.Combat() then return end
    if not P.S.instances.chat then C_AddOns.LoadAddOn("MSUF_Suite_Chat") end
    local chat = P.S.instances.chat
    if not chat then return end
    if clear then chat:ClearHistory() else chat:OpenHistory(whispers) end
end

function Rows.ClearHistory()
    P.Confirm("clear-chat-history",
        Tr("Delete this character's saved messages in all chat windows, whisper archive and typed lines? This cannot be undone."),
        function() Rows.History(true) end)
end

-- The whisper messenger runs in the Chat addon; the button opens or closes
-- its window while the module is on.
local MESSENGER = "chatMessenger"
function Rows.ToggleMessenger()
    if P.Combat() then return end
    local messenger = P.S.instances[MESSENGER]
    if messenger and messenger.active then messenger:Toggle() end
end

function Rows.MessengerReady() return not P.Combat() and P.S.Status(MESSENGER) == "Active" end

------------------------------------------------------------------ tabs
-- Looks | Chat | Whisper windows | Speech bubbles (ChatHomesData tabs): Looks is the look page (ChatLooks.lua),
-- the others list their homes and show that view in the preview. The first visit opens Looks, later the last tab.
local TABS = { "looks", "Looks", "chat", "Chat", "whispers", "Whisper windows", "bubbles", "Speech bubbles" }
local VIEWS = { looks = "chat", chat = "chat", whispers = "messenger", bubbles = "bubbles" }
local shown -- the page copy on screen (Maximize builds a second one)

local function TabState() return P.Suite.HostBridge.GetPersistentMenuState(P.M, "MSUF_Suite_ChatTabs") end
local function CurrentTab()
    local tab = TabState().tab
    return VIEWS[tab] and tab or "looks"
end

-- A tab picked on the bar: a home of another tab (the last part, a reveal's home) gives way to the tab's first home
-- (a jump to a home's tab selects its own part). True when it selected a part (the selection painted the shell).
local function FollowTab(page, tab)
    local mod, ui = P.ChatEditor.mod, page.ui
    local homes = tab ~= "looks" and P.EditorHomes.Of(mod)
    if not homes then return false end
    local focus = mod.inspector.Part(ui)
    local home = focus and (ui.homeShownFor == focus and ui.homeShown or homes.HomeOf(focus))
    if home and home.tab == tab then return false end
    local scope = P.EditorRegistry.Scope(mod) or "all"
    for _, candidate in ipairs(homes.List()) do
        if candidate.tab == tab and P.EditorHomesList.Shows(mod, candidate, scope, mod.rows.SuiteFont()) then
            local part = P.EditorHomesList.FocusPart(mod, ui, candidate)
            return part ~= nil and mod.nav.SelectPart(part.key) ~= false
        end
    end
    return false
end

local function ShowTab(page, tab, follow)
    TabState().tab, page.tab = tab, tab
    if page.looks then page.looks:SetActive(tab == "looks", tab ~= "looks") end
    local chat = P.ChatEditorPreview.Current()
    if chat then
        chat.bubbleSample = tab == "bubbles"
        if not P.ChatPreviewExtras.Show(chat, VIEWS[tab]) then P.ChatPreviewExtras.Show(chat, "chat") end
        P.ChatEditorPreview.SetShowMeShown(chat, tab == "chat", tab == "looks")
    end
    page.ui.topActions.resetChat:SetShown(tab == "chat")
    if page.ui.refreshActions then page.ui.refreshActions() end
    if page.selector then page.selector:Refresh() end
    if tab ~= "looks" and not (follow and FollowTab(page, tab)) then page.ui:Paint() end
end

local function TabBar(ctx, head, page, width, remaining)
    local values = {}
    for index = 1, #TABS, 2 do values[#values + 1] = { value = TABS[index], text = Tr(TABS[index + 1]) } end
    local function Set(tab) ShowTab(page, tab, true) end
    page.selector = P.EditorTopBar.OneRow(ctx, head, { values = values, get = CurrentTab, set = Set,
        meta = P.Meta(PAGE, ID, "view.tab", "ephemeral") }, width, remaining)
end

-- The homes layer asks for the tab and opens the one of a jump's home (search hit, preview click, nav).
-- (The registry copied the adapter when it registered: the module's own adapter gets them too.)
for _, adapter in ipairs({ P.ChatEditor.adapter, P.ChatEditor.mod and P.ChatEditor.mod.adapter or nil }) do
    adapter.HomesTab = function() return CurrentTab() end
    adapter.SetHomesTab = function(_, tab) if shown then ShowTab(shown, tab) end end
end

-- The chat window moves in MSUF Edit Mode (the menu's own Edit Mode button, top right).
local function Build(ctx)
    local function CurrentPreview() return P.ChatEditorPreview.Current() end
    local function Windows() return P.ChatPreviewWindows end
    local tabs = {
        { label = "+ " .. Tr("Create new chat tab"), role = "success", enabled = Windows().CanCreate,
            press = function() end, hover = Windows().SecureCreate },
        { label = Tr("Rename chat tab"), enabled = Windows().CanEdit, press = Windows().OpenRenameMenu },
        { label = Tr("Delete chat tabs"), role = "destructive", enabled = Windows().CanDelete, press = Windows().OpenDeleteMenu },
    }
    local actions = { page = PAGE, module = ID, searchMore = true, buttons = {
        { id = "resetChat", label = "Reset Chat", role = "destructive",
            shown = function() return CurrentTab() == "chat" end,
            click = function() P.M.ShowPageResetConfirm(PAGE) end },
    }, switch = { page = PAGE, shown = function() return CurrentTab() == "looks" end }, flow = true }
    local page = {}
    actions.more = function(menu)
        if P.Get(ID, "hideCombatLogTab") then
            local restore = menu:CreateButton("|cff45dfab+ " .. Tr("Add Combat Log tab") .. "|r", function()
                Windows().RestoreLog(CurrentPreview())
            end)
            restore:SetEnabled(not P.Combat())
        end
        for _, item in ipairs(tabs) do
            local label = item.label
            if item.role == "success" then label = "|cff45dfab" .. label .. "|r" end
            if item.role == "destructive" then label = "|cffff6868" .. label .. "|r" end
            local entry = menu:CreateButton(label, function()
                if P.Combat() or not item.enabled() then return end
                item.press(CurrentPreview(), page.ui.topActions.more)
            end)
            entry:SetEnabled(item.enabled())
            if item.hover and item.enabled() then entry:SetOnEnter(item.hover) end
        end
        if CurrentTab() == "looks" then
            menu:CreateButton(Tr("MSUF Forever"), function()
                if not P.Combat() then P.LookPage.Apply(page.looks, 3) end
            end)
        end
    end
    page.ui = P.EditorShell.Attach(ctx, { module = ID, previewMinimum = 320, compactHeight = 480, title = "Chat", height = 640,
        room = function(width) return math.max(width <= 700 and 300 or 0, P.EditorTopBar.Room(width, actions)) end,
        actions = function(head, shell, width, remaining)
            TabBar(ctx, head, page, width, remaining)
            shell.selector = page.selector
            P.EditorTopBar.Actions(ctx, head, shell, actions)
        end,
        preview = function(ui, parent) return P.ChatEditorPreview.Build(ui, parent) end })
    shown = page
    page.looks = P.LookPage.AttachShell(page.ui, P.ChatLooks.Spec())
    page.ui.body:HookScript("OnShow", function() shown = page end)
    -- Maximize and Restore show the other copy: it catches up with a tab picked in the copy that was on screen (its
    -- preview is the current one again by now, ChatEditorPreview.Build).
    page.ui.preview.chat.viewport:HookScript("OnShow", function()
        if not P.Combat() then ShowTab(page, CurrentTab(), true) end
    end)
    P.M.TrackRefresh(ctx, function() page.looks:Refresh() end)
    ShowTab(page, CurrentTab(), true)
    P.MergedRows.Watch(ctx, ID)
end

P.RegisterPage({ key = PAGE, label = "Chat", title = "Chat", build = Build, icon = { 4, 0 },
    nav = "interface", navOrder = 5,
    aliases = { "chat", "chatframes", "chatframe" } })
