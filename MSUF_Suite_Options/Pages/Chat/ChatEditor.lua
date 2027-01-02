local _, P = ...
-- The Chat page's adapter for the shared editor shell (pattern v2). The page
-- shows five catalog modules: chat's own settings are plain registry keys,
-- the other four modules' are "<module>:<rule>" (ChatRegistry.lua gives each
-- the editor id of its module), Blizzard CVars are "cvar:<name>" and the MSUF
-- Skin theme value is "skin:theme.<key>" (host rows, P.ChatRows in Chat.lua).
-- Here: the other modules' rows, switches and search names; the host rows;
-- the old page's actions as link rows under the setting they belong to
-- (detached windows, tab actions, saved history, the messenger and the keyword
-- tool); the merged rows (Pages/MergedRows.lua and the background choice);
-- the channel sounds by name;
-- the Outline chip; the list's blockers and search words.
-- Nothing runs at load besides tables; rows build when their group opens.
local M, Tr = P.M, P.Tr
local PAGE, ID = "suite_chat", "chat"
local Editor = { adapter = { searchInColumn = true, simpleParts = true } }
P.ChatEditor = Editor
local A = Editor.adapter
local FEEDS = { chatComfort = true, chatMessenger = true, keywordAlerts = true, guildChatPrivacy = true }

-- "<module>:<rule>" of another catalog module -> module, rule (nil for the rest).
local function Split(key)
    local module, rule = tostring(key or ""):match("^(%a+):(.+)$")
    if module and FEEDS[module] then return module, rule end
end
Editor.Split = Split

local function ForeignRule(key)
    local module, name = Split(key)
    local spec = module and P.catalog[module]
    return spec and spec.rules[name], module, name
end
Editor.ForeignRule = ForeignRule

------------------------------------------------------------------ search
local HOST_LABELS = { ["cvar:showTimestamps"] = "Timestamps (Blizzard setting)",
    ["cvar:guildMemberNotify"] = "Guild login messages",
    ["skin:theme.nativeSystemChatColor"] = "Blizzard color for system messages",
    ["skin:color.blizzardYellow"] = "System message color (shared skin yellow)" }
-- Names of the settings without a chat rule (the search's host entries).
A.HostLabels = setmetatable({}, { __index = function(_, key)
    if HOST_LABELS[key] then return HOST_LABELS[key] end
    local record = Editor.mod and Editor.mod.registry.Setting(key)
    if record and record.label then return record.label end
    local rule = ForeignRule(key)
    return rule and rule.label or nil
end })

function A.HostAvailable(key)
    local rule, module = ForeignRule(key)
    if not rule then return HOST_LABELS[key] ~= nil end
    return not rule.hidden and P.Available(module) == true
end

-- Old targets of the other modules (and the former QoL Daily comfort card).
-- Saved control-only targets of the preview's X/Y keys (their old identity).
local positionControls
local function PositionKey(controlId)
    if not controlId then return nil end
    if not positionControls then
        positionControls = {}
        P.ChatPreviewPositions.Initialize()
        for key in pairs(P.ChatPreviewPositions.keys) do
            local meta = P.Meta(PAGE, ID, key, "setting")
            if meta.controlId then positionControls[meta.controlId] = key end
        end
    end
    return positionControls[controlId]
end

function A.TargetKey(target)
    local module, rule = (type(target.settingKey) == "string" and target.settingKey or ""):match("^msufsuite%.([^.]+)%.(.+)$")
    if module == "dailyComfort" then module = "chatComfort" end
    if module and FEEDS[module] then return module .. ":" .. rule end
    if not module then return PositionKey(target.controlId) end
end

A.Words = { sidebar = "buttons icons friends channels voice text to speech chat menu newest messages",
    messenger = "whisper window", bubbles = "speech bubble nearby yell party raid creature emote",
    behavior = "wheel mouse arrows scroll class colors whispers fade comfort",
    history = "scrollback save archive search whispers lines",
    sounds = "whisper bnet party raid guild officer instance alert audio",
    keywordAlerts = "keyword notices alerts words match",
    spam = "spam filter block phrases repeat public channels",
    crafting = "crafting tradeskill professions filter",
    guildPrivacy = "guild privacy cover hide blur communities",
    -- The parts list's former group title.
    messages = "chat window", highlight = "chat window", timestamps = "chat window", links = "chat window", input = "chat window" }
A.RowShown = P.MergedRows.RowShown(ID)

------------------------------------------------------------------ switches
-- A part of another module: its module's own switch ("enabled").
function A.WritePresence(part, _, on)
    local module, name = Split(part.presenceKey)
    if not module then return nil end
    if P.Combat() or not P.Available(module) then return false end
    return P.Set(module, name, on == true) ~= false
end

------------------------------------------------------------------ list
local OUTLINE = { window = "borderSize", tabBackgrounds = "tabBorderSize", bubbles = "bubbleBorder" }
function A.Outline(part) return OUTLINE[part.key] end

-- Why a part that is on does not show (a hint code).
function A.Blocker(_, part)
    local key = part.key
    if key == "sidebar" then
        if P.Get(ID, "sidebarPanel") and P.Get(ID, "panelAlpha") <= 0 then return "H1" end
    elseif key == "tabBackgrounds" then
        if not P.Get(ID, "tabPanel") then return "H5" end
    end
end

function A.ReasonText(reason)
    local mod = Editor.mod
    local text = mod and mod.registry.Hint(reason)
    if text then return Tr(text) end
    local rule = type(reason) == "string" and mod and mod.rows.Rule(reason)
    return rule and Tr("Off because: %s"):format(Tr(rule.label)) or nil
end

------------------------------------------------------------------ rows
local function NumberRow(env, row, module, rule)
    local data = P.RuleRow(PAGE, module, rule, nil, env.sectionId)
    if not (data and data.set) then return 0 end
    local y = Editor.mod.rows.NumberField(env, row, { label = data.label, get = data.get, set = data.set, min = rule.min,
        max = rule.max, step = rule.step or 1, enabled = function() return P.RuleEnabled(module, rule) == true end })
    if M.RegisterControlMetadata then M.RegisterControlMetadata(row.box, data, data.label, "textinput") end
    return y
end

-- Link-row buttons under a control: { label, onClick, enabled, key, role }.
local function Buttons(env, row, y, list)
    for _, item in ipairs(list) do
        local button
        -- Menus open at the button that was clicked (Editor.lastButton).
        button = P.Button(env.ctx, row.frame, item[1], 16, y - 4, env.controlWidth - 16,
            function() Editor.lastButton = button item[2]() end, item[3],
            P.Meta(PAGE, item.module or ID, item.key, "action", env.sectionId), item.role and { role = item.role } or nil)
        row.widgets[#row.widgets + 1] = button
        y = y - 32
    end
    return y
end

local function Ready(id) return function() return not P.Combat() and P.S.instances[id] and P.S.instances[id].active == true end end

-- A setting of another module on this page: its module's own row (a record's label names a switch after the
-- feature instead of the rule's "Enable module").
local function ForeignRow(env, row, spec)
    local rule, module = ForeignRule(spec.keys[1])
    if not rule then return 0 end
    if spec.number then return NumberRow(env, row, module, rule) end
    local built
    if spec.record.label then
        local data = P.RuleRow(PAGE, module, rule, nil, env.sectionId)
        if not data then return 0 end
        data.label = Tr(spec.record.label)
        built = { rows = { data }, pending = { rule }, strings = {} }
    end
    local y, entries, grid = P.RuleGrid(env.ctx, row.frame, PAGE, module, { rule }, 0, env.controlWidth, nil, env.sectionId, 1, built)
    P.EditorSettingRows.Remember(row, entries, grid)
    return y
end

-- The whisper messenger's enable row: the list's switch turns the module on, the row only opens its window.
local function MessengerOpen(env, row)
    return Buttons(env, row, 0, { { "Open whisper messenger", function() P.ChatRows.ToggleMessenger() end,
        function() return P.ChatRows.MessengerReady() end, key = "open", module = "chatMessenger" } })
end

-- "Background texture" and "Fade background edges to transparent" in one dropdown: the first choice is the fade
-- (panelGradient on), any texture turns it off and sets the texture. keys = { panelGradient, panelTexture }.
local FADE_CHOICE = "__FADE__"
local function FadeOrTexture(env, row, spec)
    local gradient, texture = spec.keys[1], spec.keys[2]
    local proxy = Editor.mod.rows.Proxy(P.catalog[ID].rules[texture])
    local data = P.RuleRow(PAGE, ID, proxy, nil, env.sectionId)
    if not data then return 0 end
    local textures = data.values
    data.label = Tr(spec.record.label)
    data.values = function()
        local values = { { value = FADE_CHOICE, text = Tr(spec.record.first) } }
        for _, entry in ipairs(textures()) do values[#values + 1] = entry end
        return values
    end
    data.get = function()
        if P.Get(ID, gradient) then return FADE_CHOICE end
        return P.Get(ID, texture)
    end
    P.MapDropdown(data, ID, texture, function(value)
        if value == FADE_CHOICE then return { [gradient] = true }, gradient end
        return { [gradient] = false, [texture] = value or "" }
    end)
    local y, entries, grid = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { proxy }, 0, env.controlWidth, nil, env.sectionId, 1,
        { rows = { data }, pending = { proxy }, strings = {} })
    P.EditorSettingRows.Remember(row, entries, grid)
    return y
end

-- A channel's sound picked by name (the Buff Reminders sound list); the stored sound kit number stays the truth
-- (0 = off). A number that no name holds keeps playing and shows as Custom (<number>); the last entry asks for one.
local SOUND_KITS = { { "Raid warning", "RAID_WARNING" }, { "Ready check", "READY_CHECK" }, { "Quest log", "IG_QUEST_LOG_OPEN" },
    { "Alarm clock", "ALARM_CLOCK_WARNING_3" }, { "Map ping", "MAP_PING" }, { "Whisper", "TELL_MESSAGE" } }
local CUSTOM_KIT = "custom"
-- Any sound kit number in the rule's range, typed into the text prompt; anything else, and Cancel, store nothing.
local function AskSoundKit(key)
    local rule = P.catalog[ID].rules[key]
    P.AskText("chat-sound-kit", Tr("Sound kit number from %d to %d:"):format(rule.min, rule.max), function(text)
        local number = tonumber(text)
        if number and number % 1 == 0 and number >= rule.min and number <= rule.max and not P.Combat() then
            P.Set(ID, key, number)
        end
    end, #tostring(rule.max))
end
local function SoundKitData(key, sectionId)
    local proxy = Editor.mod.rows.Proxy(P.catalog[ID].rules[key])
    local data = P.RuleRow(PAGE, ID, proxy, nil, sectionId)
    data.kind = "dropdown"
    data.values = function()
        local stored, values, named = P.Get(ID, key), { { value = 0, text = Tr("Off") } }, false
        for _, sound in ipairs(SOUND_KITS) do
            local kit = SOUNDKIT[sound[2]]
            if kit then
                values[#values + 1] = { value = kit, text = Tr(sound[1]) }
                named = named or kit == stored
            end
        end
        if stored ~= 0 and not named then values[#values + 1] = { value = stored, text = Tr("Custom (%s)"):format(stored) } end
        values[#values + 1] = { value = CUSTOM_KIT, text = Tr("Custom number…") }
        return values
    end
    data.set = function(value)
        if value == CUSTOM_KIT then return AskSoundKit(key) end
        P.Set(ID, key, tonumber(value) or 0)
    end
    return data, proxy
end

local function SoundKitRow(env, row, spec)
    local data, proxy = SoundKitData(spec.keys[1], env.sectionId)
    local y, entries, grid = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { proxy }, 0, env.controlWidth, nil, env.sectionId, 1,
        { rows = { data }, pending = { proxy }, strings = {} })
    P.EditorSettingRows.Remember(row, entries, grid)
    return y
end

-- A host setting (CVar, Skin theme value, the crafting window list): its row builder.
local function HostRow(build, tip)
    return function(env, row, spec)
        local data = P.ChatRows[build](env.sectionId)
        local grid = P.W.SettingsRows(env.ctx, row.frame, { x = 16, y = 0, width = env.controlWidth, columns = 1,
            rows = { data } })
        local widget = grid.controls[data.id]
        if widget then row.widgets[#row.widgets + 1] = widget end
        row.hostKeys = spec.keys
        if tip and widget and tip() then M.AddTooltip(widget, data.label, tip(), { hook = true }) end
        return grid.bottomY
    end
end

-- A chat setting's own control.
local function RuleControl(env, row, key)
    local rule = P.catalog[ID].rules[key]
    local y, entries, grid = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { Editor.mod.rows.Proxy(rule) }, 0, env.controlWidth, nil,
        env.sectionId, 1)
    P.EditorSettingRows.Remember(row, entries, grid)
    return y
end

local function Windows() return P.ChatPreviewWindows end

local ACTION_ROWS = {
    windowMoveRow = {
        { "Detached chat windows", function() Windows().OpenDetachedMenu(Editor.lastButton) end,
            function() return Windows().HasDetached() end, key = "preview.floating" },
    },
    inputAnimationRow = {
        { "Preview input animation", function() P.ChatEditorPreview.PlayInput() end, function()
            return not P.Combat() and (P.Get(ID, "animateInput") or P.Get(ID, "inputPushMessages") and not P.Get(ID, "inputTop"))
        end, key = "previewInputAnimation" },
    },
    historyRow = {
        { "Search saved chat", function() P.ChatRows.History(false) end, nil, key = "searchHistory" },
        { "Open whisper archive", function() P.ChatRows.History(false, true) end, nil, key = "whisperArchive" },
        { "Clear saved chat history", function() P.ChatRows.ClearHistory() end, nil, key = "clearHistory" },
    },
}

local function ResizeActions(row, room, y)
    for i = 2, #row.widgets do
        local button = row.widgets[i]
        button:SetWidth(room - 16)
        button:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16, y - 4)
        y = y - 32
    end
    return y
end

-- A chat setting with the old page's actions under it (link rows).
local function ActionRow(id)
    return function(env, row, spec)
        local y = RuleControl(env, row, spec.keys[1])
        row.resizeActions = ResizeActions
        return Buttons(env, row, y, ACTION_ROWS[id])
    end
end

-- History's presence row: the parts list's switch toggles saving, the row holds the history actions.
local function HistoryActions(env, row)
    return Buttons(env, row, 0, ACTION_ROWS.historyRow)
end

local function KeywordTool(env, row)
    return Buttons(env, row, 0, { { P.OwnedTools.keywordAlerts or "Manage keyword alerts", function()
        local tool = P.S.instances.keywordAlerts
        if tool and tool.active then tool:Open() end
    end, Ready("keywordAlerts"), key = "open", module = "keywordAlerts" } })
end

-- The native switch chooses the source. System messages otherwise use the skin's shared yellow.
function A.HostColor(key)
    local skin = P.SkinPageKit.LoadedEngine()
    if not skin then return nil, Tr("Enable skinning to edit the system message color.") end
    if P.Suite.Skin.GetNativeSystemChatColor() then return nil, Tr("Turn off native system message colors first.") end
    if not skin.Adapters or skin.Adapters.GetStatus("chatFrames") ~= "applied" then
        return nil, Tr("Enable chat windows, tabs and system text in Skinning first.")
    end
    local row = P.SkinPageKit.SkinColorRow(skin, "blizzardYellow", HOST_LABELS[key])
    return P.SkinColorTarget(skin, row, row.id)
end

local GUILD_TIP = function() return OPTION_TOOLTIP_GUILDMEMBER_ALERT end
local SYSTEM_TIP = function() return Tr("Uses Blizzard yellow for system messages, including guild login messages.") end
function A.OverlayRowSpec(key, spec)
    if key == "spamPhrases" then spec.editor = "testPhrases" end
end

local function TestPhrases(env, row)
    local y = RuleControl(env, row, "spamPhrases")
    local frame = row.frame
    local result = P.Text(frame, "", 16, y - 70, env.controlWidth, P.T.colors.accent)
    P.Text(frame, "Test blocked phrases with a sample message", 16, y - 6, env.controlWidth)
    local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", 20, y - 32)
    box:SetSize(env.controlWidth - 8, 26)
    box:SetAutoFocus(false)
    box:SetMaxBytes(2048)
    P.StyleMenuControl(box)
    local function Test()
        if P.Combat() then return end
        local text = P.S.PublicText(box:GetText())
        if not text or text == "" then
            result:SetText("")
            return
        end
        local match = P.Suite.TestChatPhrases(P.Get(ID, "spamPhrases") or "", text)
        result:SetText(match and Tr("Matched phrase: %s"):format((match:gsub("|", "||"))) or Tr("No matching phrase"))
    end
    box:SetScript("OnEnterPressed", function()
        Test()
        box:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function()
        box:SetText("")
        box:ClearFocus()
    end)
    box:SetScript("OnTextChanged", Test)
    box:SetScript("OnHide", function()
        box:SetText("")
        result:SetText("")
    end)
    M.TrackRefresh(env.ctx, function() if box:IsVisible() then Test() end end)
    return y - 106
end

A.Editors = {
    testPhrases = TestPhrases,
    timeToggle = function(env, row) return RuleControl(env, row, "allTimestamps") end,
    chatComfort = ForeignRow, chatMessenger = ForeignRow, keywordAlerts = ForeignRow, guildChatPrivacy = ForeignRow,
    timestampRow = HostRow("Timestamp"), guildMemberAlertRow = HostRow("GuildMemberAlert", GUILD_TIP),
    systemMessageColorRow = HostRow("SystemMessageColor", SYSTEM_TIP), craftingWindowRow = HostRow("CraftingWindow"),
    ["tool:keywordAlerts"] = KeywordTool, messengerOpen = MessengerOpen, fadeOrTexture = FadeOrTexture,
    windowMoveRow = ActionRow("windowMoveRow"), inputAnimationRow = ActionRow("inputAnimationRow"),
    historyRow = HistoryActions, soundKit = SoundKitRow,
}
-- The merged rows: choice, numberOff, pickOrOff, mirror, aggregate (the registry flag `editor`).
for id, build in pairs(P.MergedRows.Editors) do A.Editors[id] = build end

------------------------------------------------------------------ basics
-- One basics row of another module's setting: uses its own module and registry label.
local function ForeignBasicRow(key, record)
    local rule, module = ForeignRule(key)
    if not rule or rule.hidden then return end
    local part, group = Editor.mod.registry.PartOf(key)
    local section = part and group and Editor.mod.registry.SectionId(part, group) or PAGE
    local data = P.RuleRow(PAGE, module, rule, nil, section)
    if not data then return end
    if record and record.label then data.label = Tr(record.label) end
    return { data }
end

A.BasicsRows = {
    chatMessenger = ForeignBasicRow,
    chatComfort = ForeignBasicRow,
    keywordAlerts = ForeignBasicRow,
    guildChatPrivacy = ForeignBasicRow,
    timestampRow = function() return { P.ChatRows.Timestamp(PAGE .. "_timestamps_text") } end,
    soundKit = function(key) return { (SoundKitData(key, PAGE .. "_sounds_sounds")) } end,
}

------------------------------------------------------------------ install
-- After Register: rows of the other modules' switches and rules.
function Editor.Install(mod)
    Editor.mod = mod
    local rows = mod.rows
    local baseRule, basePresence = rows.Rule, rows.Presence
    function rows.Rule(key)
        local rule = ForeignRule(key)
        if rule then return rule end
        return baseRule(key)
    end
    local lists = {}
    function rows.Presence(part, scope)
        local module, name = Split(part.presenceKey)
        if not module then return basePresence(part, scope) end
        local list = lists[part.key] or {}
        lists[part.key], list[1] = list, nil
        if not P.Available(module) then return list, nil, false end
        list[1] = part.presenceKey
        -- Foreign switches follow the same whole-part override as EditorSettingRows.Presence.
        local on = mod.adapter.Presence and mod.adapter.Presence(part, scope)
        if on == nil then on = P.Get(module, name) end
        return list, on == true, false
    end
    function rows.ResetValues(key)
        local rule, module, name = ForeignRule(key)
        if rule then return P.Get(module, name), rule.default, rule end
        return P.Get(ID, key), rows.LookValue(key)
    end
    local baseChanged, baseReset = rows.Changed, rows.Reset
    -- The other modules' settings: changed against their default, reset in their module.
    function rows.Changed(key)
        local rule, module, name = ForeignRule(key)
        if not rule then return baseChanged(key) end
        -- A module's own switch is the part's switch, never part of its reset.
        return not rule.hidden and name ~= "enabled" and P.Get(module, name) ~= rule.default
    end
    -- A sidebar icon's reset also clears its "moved" mark (no row), so it returns to the sidebar.
    function rows.Reset(keys)
        local own, other, done = {}, {}, true
        for _, key in ipairs(keys) do
            local _, module, name = ForeignRule(key)
            if module then
                other[module] = other[module] or {}
                other[module][#other[module] + 1] = name
            else
                own[#own + 1] = key
                local icon = key:match("^(sidebarButton%d)[XY]$")
                if icon then own[#own + 1] = icon .. "Moved" end
            end
        end
        if #own > 0 then done = baseReset(own) ~= false end
        for module, names in pairs(other) do done = P.ResetRules(module, nil, nil, names) ~= false and done end
        return done
    end
    local spam = P.catalog[ID].rules.spamPhrases
    rows.OVERLAY_TITLES.spamPhrases = spam and spam.label or "Blocked phrases"
end
