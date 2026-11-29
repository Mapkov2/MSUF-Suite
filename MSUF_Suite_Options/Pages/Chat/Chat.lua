local _, P = ...
local M, Tr, HM = P.M, P.Tr, P.HM
local PAGE, ID = "suite_chat", "chat"
P.Gates[ID] = function(rule)
    if rule.key == "panelTexture" then return not P.Get(ID, "panelGradient") end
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
local function CraftingWindowRow()
    local row = P.Meta(PAGE, ID, "ownTradeskillsWindow", "setting", PAGE .. "_tools")
    row.id, row.label, row.kind = "ownTradeskillsWindow", Tr("Crafting filter chat window"), "dropdown"
    row.settingKey = row.id
    row.values = function()
        local values = { { value = 0, text = Tr("All chat windows") } }
        for index = 1, math.min(Constants.ChatFrameConstants.MaxChatWindows, 12) do
            local title = P.S.PublicText((GetChatWindowInfo(index)))
            if title and title ~= "" then
                values[#values + 1] = { value = index, text = ("%s (%d)"):format(title, index) }
            end
        end
        return values
    end
    row.get = function() return P.Get(ID, row.id) end
    row.set = function(value) P.Set(ID, row.id, value) end
    return row
end

local function GuildMemberAlertRow()
    local key = "guildMemberNotify"
    local function Current()
        local value = C_CVar.GetCVar(key)
        if P.Suite.Public(value) and type(value) == "string" then return value == "1" end
    end
    local row = P.Meta(PAGE, ID, key, "setting", PAGE .. "_tools")
    row.id, row.label, row.kind = key, Tr("Guild login messages"), "toggle"
    row.historyMode, row.get = "none", Current
    row.set = function(value)
        if P.Combat() then return end
        local current = Current()
        if current ~= nil and current ~= value then C_CVar.SetCVar(key, value and "1" or "0") end
    end
    return row
end

local function SystemMessageColorRow()
    local key = "nativeSystemChatColor"
    local skin = P.Suite.Skin
    local row = P.Meta(PAGE, ID, key, "setting", PAGE .. "_tools")
    row.id, row.label, row.kind = key, Tr("Blizzard color for system messages"), "toggle"
    row.historyMode = "none"
    row.get = function() return skin.GetNativeSystemChatColor() == true end
    row.set = skin.SetNativeSystemChatColor
    row.isEnabled = function() return skin.GetNativeSystemChatColor() ~= nil and not P.Combat() end
    return row
end

-- Build native timestamps and history controls only when Chat tools opens.
local function ToolsExtra(ctx, body, y, width)
    local function TimestampValues()
        local TIMESTAMP_KEYS = {
            "TIMESTAMP_FORMAT_HHMM", "TIMESTAMP_FORMAT_HHMMSS",
            "TIMESTAMP_FORMAT_HHMM_AMPM", "TIMESTAMP_FORMAT_HHMMSS_AMPM",
            "TIMESTAMP_FORMAT_HHMM_24HR", "TIMESTAMP_FORMAT_HHMMSS_24HR",
        }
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
    local function History(clear, whispers)
        if P.Combat() then return end
        if not P.S.instances.chat then C_AddOns.LoadAddOn("MSUF_Suite_Chat") end
        local chat = P.S.instances.chat
        if not chat then return end
        if clear then chat:ClearHistory() else chat:OpenHistory(whispers) end
    end
    local row = P.Meta(PAGE, ID, "timestamp", "setting", PAGE .. "_tools")
    row.id, row.label, row.kind = "timestamp", Tr("Timestamps (Blizzard setting)"), "dropdown"
    row.values = TimestampValues
    row.get = function() return C_CVar.GetCVar("showTimestamps") or "none" end
    row.set = function(value) if type(value) == "string" then C_CVar.SetCVar("showTimestamps", value) end end
    row.settingKey = "showTimestamps"
    local guildAlert, systemColor = GuildMemberAlertRow(), SystemMessageColorRow()
    local grid = P.W.SettingsRows(ctx, body, {
        x = 16, y = y, width = width, columns = 2,
        rows = { guildAlert, systemColor, row, CraftingWindowRow() },
    })
    if OPTION_TOOLTIP_GUILDMEMBER_ALERT then
        M.AddTooltip(grid.controls[guildAlert.id], guildAlert.label, OPTION_TOOLTIP_GUILDMEMBER_ALERT, { hook = true })
    end
    M.AddTooltip(grid.controls[systemColor.id], systemColor.label,
        Tr("Uses Blizzard yellow for system messages, including guild login messages."), { hook = true })
    P.Button(ctx, body, "Clear saved chat history", 16, grid.bottomY, width, function()
        P.Confirm("clear-chat-history",
            Tr("Clear the saved chat history of this character in every chat window? This cannot be undone."), function() History(true) end)
    end, function() return not P.Combat() end, P.Meta(PAGE, ID, "clearHistory", "action", PAGE .. "_tools"))
    P.Button(ctx, body, "Search saved chat", 16, grid.bottomY - 36, width, function() History(false) end,
        function() return not P.Combat() end, P.Meta(PAGE, ID, "searchHistory", "action", PAGE .. "_tools"))
    P.Button(ctx, body, "Open whisper archive", 16, grid.bottomY - 72, width, function() History(false, true) end,
        function() return not P.Combat() end, P.Meta(PAGE, ID, "whisperArchive", "action", PAGE .. "_tools"))
    return grid.bottomY - 112
end

local function ImmersiveButton(ctx)
    return function(body, y, width)
        local half = math.floor((width - 8) / 2)
        local button = P.T.Button(body, "Immersive", half, 26)
        button:SetPoint("TOPLEFT", body, "TOPLEFT", 16, y)
        button:SetScript("OnClick", function()
            if not P.Combat() then P.Set(ID, "look", 7) end
        end)
        if M.RegisterControlMetadata then
            M.RegisterControlMetadata(button, P.Meta(PAGE, ID, "look.7", "action", PAGE .. "_look"), "Immersive", "button")
        end
        M.TrackRefresh(ctx, function()
            button:SetAlpha(P.Get(ID, "look") == 7 and 1 or 0.65)
            button:SetEnabled(P.RuleEnabled(ID, P.catalog[ID].rules.look))
        end)
        local compact = P.T.Button(body, "Compact", half, 26)
        compact:SetPoint("TOPLEFT", body, "TOPLEFT", 24 + half, y)
        compact:SetScript("OnClick", function()
            if not P.Combat() then P.Set(ID, "look", 8) end
        end)
        if M.RegisterControlMetadata then
            M.RegisterControlMetadata(compact, P.Meta(PAGE, ID, "look.8", "action", PAGE .. "_look"), "Compact", "button")
        end
        M.TrackRefresh(ctx, function()
            compact:SetAlpha(P.Get(ID, "look") == 8 and 1 or 0.65)
            compact:SetEnabled(P.RuleEnabled(ID, P.catalog[ID].rules.look))
        end)
        return y - 38
    end
end

-- The storage and filter sections sit with the other message tools.
local function BuildMessageSections(ctx, b)
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_historyRules", Tr("What to save"),
        P.SectionRules(ID, "historyRules"))
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_spamFilterRules", Tr("Public chat spam filter"),
        P.SectionRules(ID, "spamFilterRules"))
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_sounds", Tr("Channel sounds"),
        P.SectionRules(ID, "sounds"), {
            help = "A channel plays a sound kit ID or a sound file (the file wins) for new messages. A burst plays once. Whisper is under Chat tools.",
        })
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_highlight", Tr("Keyword highlight"),
        P.SectionRules(ID, "highlight"), {
            help = "Words from your list are colored inside chat messages, whatever their capitals. Links and URLs stay as they are.",
        })
end

local function BuildAppearance(ctx, b)
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_text", Tr("Message text"),
        P.ChatWorkspace.RulesOutsideVisibility(ID, "text"), {
            open = true,
            help = "The default font follows MSUF Fonts while the default size follows Blizzard's chat size. Choose Blizzard chat font to keep its own face. Slug has no shadow.",
        })
end

local function BuildInputTools(ctx, b)
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_input", Tr("Input line"),
        P.SectionRules(ID, "input"), {
            open = true,
            help = "The native input box keeps autocomplete, links and chat commands.",
            extra = function(body, y, width)
                P.Button(ctx, body, "Preview input animation", 16, y, width, function()
                    local ui = ctx.chatPreviewUI
                    if ui then P.S.ChatPreviewInputAnimation(ui.parts.input, P.S.Config(ID), ui.parts) end
                end, function()
                    return not P.Combat() and (P.Get(ID, "animateInput")
                        or P.Get(ID, "inputPushMessages") and not P.Get(ID, "inputTop"))
                end,
                    P.Meta(PAGE, ID, "previewInputAnimation", "action", PAGE .. "_input"))
                return y - 36
            end,
        })
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_tools", Tr("Chat tools"),
        P.SectionRules(ID, "tools"), {
            open = true,
            help = "Timestamps use Blizzard's chat setting across all chat windows. Copy is off by default; when enabled, drag its button in the preview, choose a message, then press Ctrl+C. The displayed timestamp is included when timestamps are on. The message tools leave the Combat Log alone (its own settings can add a timestamp to every line); its lines still wake the idle fade. Saved history belongs to this character.",
            extra = function(body, y, width) return ToolsExtra(ctx, body, y, width) end,
        })
end

-- The whisper messenger runs in the Chat addon; the button opens or closes
-- its window while the module is on.
local MESSENGER = "chatMessenger"
local function ToggleMessenger()
    if P.Combat() then return end
    local messenger = P.S.instances[MESSENGER]
    if messenger and messenger.active then messenger:Toggle() end
end

local function BuildMessenger(ctx, b)
    local rules = P.SectionRules(MESSENGER, MESSENGER .. "_module")
    P.ModuleCard(ctx, b, PAGE, MESSENGER, {
        { "Open whisper messenger", ToggleMessenger,
            function() return not P.Combat() and P.S.Status(MESSENGER) == "Active" end, key = "open" },
    }, {
        title = "Whisper messenger", open = false, rules = rules,
        help = "Replies go to the selected tab. Restricted whispers and whispers during chat lockdown stay in Blizzard chat. Shift-drag the Whispers button to move it.",
        reset = function() return P.ResetRules(MESSENGER, rules) end,
    })
end

local function Build(ctx)
    local b, workspace, preview = P.ChatWorkspace.Begin(ctx)
    P.ModuleCard(ctx, b, PAGE, ID, {
        { "Move on screen", function() P.OpenEditMode(ID, "window") end,
            function() return P.EditModeReady() and P.S.Status(ID) == "Active" end, key = "edit" },
    })
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_look", Tr("Choose a look"),
        P.SectionRules(ID, "look"), {
            open = true,
            help = P.Help("Choose a look, then adjust its colors.", "Clean Modern is the Retail default; MSUF Forever is the Forever default. Midnight Blue keeps the original blue glass. Open a section's three-dot menu to change its colors, or use MSUF Colors for the full palette. Your own color changes become Custom."),
            extra = P.LookPresetButtons(ctx, PAGE, ID, PAGE .. "_look", ImmersiveButton(ctx)),
        })
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_window", Tr("Chat window"),
        P.ChatWorkspace.RulesOutsideVisibility(ID, "window"), {
            open = false,
            help = "A click-through surface follows each Blizzard chat window. Blizzard and MSUF Edit Mode keep their normal move and resize controls.",
        })
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_tabs", Tr("Tabs and accent"),
        P.SectionRules(ID, "tabs"), {
            help = "Tabs stay clickable and keep Blizzard's dock and unread state. The dark strip connects them to the message panel.",
        })
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_sidebar", Tr("Button sidebar"),
        P.SectionRules(ID, "sidebar"), {
            help = "MSUF icons replace the scattered Blizzard chat controls. Friends, channels, text to speech and the chat menu keep their Blizzard actions; the bottom icon jumps to the newest message. Turn this off to restore the native buttons.",
        })
    BuildAppearance(ctx, b)
    local comfort = P.ChatWorkspace.RulesOutsideVisibility("chatComfort", "chatComfort_module")
    P.ModuleCard(ctx, b, PAGE, "chatComfort", nil, {
        title = "Chat behavior", open = false, rules = comfort,
        reset = function() return P.ResetRules("chatComfort", comfort) end,
    })
    BuildMessenger(ctx, b)
    BuildInputTools(ctx, b)
    BuildMessageSections(ctx, b)
    P.ChatWorkspace.BuildVisibility(ctx, b)
    P.ChatWorkspace.Helpers(ctx, b, workspace)
    P.ChatPreviewPositions.CoordinateSection(ctx, b, PAGE .. "_bubbles", Tr("Speech bubbles"), P.SectionRules(ID, "bubbles"), {
        help = "Bubbles outside instances can take the MSUF look; Blizzard locks the ones inside instances. Each source keeps Blizzard's look or uses the MSUF one: the shared look or its own font, size, colors, spacing and width. A bubble is matched to the line it shows right after that line arrives. Turning bubbles off inside instances uses Blizzard's bubble settings and gives them back when you leave or turn it off.",
    })
    P.ChatWorkspace.Finish(workspace, preview)
end

P.RegisterPage({ key = PAGE, label = "Chat", title = "Chat", build = Build, icon = { 4, 0 },
    nav = "interface", navOrder = 5,
    aliases = { "chat", "chatframes", "chatframe" } })
