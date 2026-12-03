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
    if rule.key == "idleAlpha" or rule.key == "idleFadeDuration" or rule.key == "idleIgnoreProgress" then
        return P.Get(ID, "idleSeconds") > 0
    end
    if rule.key == "fontShadow" or rule.key == "fontShadowOpacity"
        or rule.key == "fontShadowDistance" then
        return P.Get(ID, "fontRendering") ~= P.Suite.FontRendering.SLUG
    end
    return true
end
local Rows = {}
P.ChatRows = Rows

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
    row.set = function(value) P.Set(ID, row.id, value) end
    row.isEnabled = function() return P.Get(ID, "ownTradeskillsOnly") == true and not P.Combat() end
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
    row.set = skin.SetNativeSystemChatColor
    row.isEnabled = function() return skin.GetNativeSystemChatColor() ~= nil and not P.Combat() end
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
    row.get = function() return C_CVar.GetCVar("showTimestamps") or "none" end
    row.set = function(value) if type(value) == "string" then C_CVar.SetCVar("showTimestamps", value) end end
    row.settingKey = "showTimestamps"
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
        Tr("Clear the saved chat history of this character in every chat window? This cannot be undone."),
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

local function Build(ctx)
    local actions = { page = PAGE, module = ID, buttons = { { id = "move", label = "Move in Edit Mode",
        click = function() P.OpenEditMode(ID, "window") end,
        enabled = function() return P.EditModeReady() and P.S.Status(ID) == "Active" end,
        meta = P.Meta(PAGE, ID, "edit", "action", "suite_chat_window_size") } } }
    P.EditorShell.Attach(ctx, { module = ID, title = "Chat", height = 640,
        room = function(width) return P.EditorTopBar.Room(width, actions) end,
        actions = function(head, shell) P.EditorTopBar.Actions(ctx, head, shell, actions) end,
        preview = function(ui, parent) return P.ChatEditorPreview.Build(ui, parent) end })
    P.MergedRows.Watch(ctx, ID)
end

P.RegisterPage({ key = PAGE, label = "Chat", title = "Chat", build = Build, icon = { 4, 0 },
    nav = "interface", navOrder = 5,
    aliases = { "chat", "chatframes", "chatframe" } })
