local _, P = ...
-- Check optional host helpers and load each module before calling its API.
local Suite = assert(_G.MSUFSuite, "MSUF_Suite is required")
local M = assert(_G.MSUF2, "MSUF options are required")
P.Suite, P.S, P.M = Suite, Suite.Suite, M
local widgets, theme = M.Widgets, M.Theme
local setDisabledReason = widgets.SetControlDisabledReason
P.supportsDropdownPreview = widgets.BindDropdownPreview ~= nil
P.W, P.T = setmetatable({}, { __index = widgets }), setmetatable({}, { __index = theme })
-- Menu2's widget protocol (MSUF_Suite/Core/HostBridgeMenu.lua): the pages set
-- and read Menu2's per-widget state only through these functions.
P.HM = Suite.HostBridge.Menu2(M)
P.catalog, P.order = Suite.SuiteCatalog, Suite.SuiteOrder
-- listeners: owner -> profile callback, heard while the window is open (Register.lua). MenuTimer tasks end with it.
P.pages, P.listeners, P.MenuTimer = {}, {}, M.MenuTimer or C_Timer
local S, T, HM = P.S, P.T, P.HM
-- The Suite uses the host's spacing scale, one shared indent and compact heights for tools, steppers and list rows.
T.spacing = theme.spacing or { hairline = 1, optical = 2, xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32 }
T.indent, T.sliderRow = T.spacing.lg, 50
T.controlHeights = { switch = 28, switchList = 16, slider = 24, input = 26, inputCompact = 20, tab = 24, button = 24,
    buttonCompact = 22, buttonMini = 20, swatch = 18 }
-- Editor typography applies only to menu controls, never to gameplay samples.
function T.EditorRole(role, fallback) return theme.editorType and theme.editorType[role] and role or fallback end
local SMALL_TEMPLATES = { GameFontHighlightSmall = true, GameFontDisableSmall = true }
local function ApplyMenuFont(label, role) if label then theme.ApplyMenuFont(label, nil, role) end end
function T.Font(parent, template, text, color, role)
    if role == "supporting" or (not role and SMALL_TEMPLATES[template]) then
        role, color = "card", color == theme.colors.muted and theme.colors.text or color
    end
    return theme.Font(parent, template, text, color, role)
end
-- Settings use card weight at the host's settings size. Action buttons and older hosts keep "card".
-- HostBridgeMenu.lua's StyleDropdownField left-aligns dropdown titles on every host.
function P.SettingFontRole() return theme.SETTING_CARD_ROLE or "card" end
function P.StyleMenuControl(widget, role)
    local title, label = HM.GetControlTitle(widget), HM.GetControlLabel(widget)
    role = role or P.SettingFontRole()
    ApplyMenuFont(title, role)
    if label ~= title then ApplyMenuFont(label, role) end
    if HM.StyleDropdownField then HM.StyleDropdownField(widget) end
    return widget
end
function T.Button(parent, text, width, height, opts) return P.StyleMenuControl(theme.Button(parent, text, width, height, opts), "card") end
function P.W.Dropdown(parent, label, values, width) return P.StyleMenuControl(widgets.Dropdown(parent, label, values, width)) end
function P.W.SettingsRows(ctx, parent, spec)
    spec.colGap = spec.colGap or T.spacing.lg -- the host's own default is 18
    for _, row in ipairs(spec.rows or {}) do if (row.kind or row.type) == "slider" then row.height = row.height or T.sliderRow end end
    local grid = widgets.SettingsRows(ctx, parent, spec)
    for _, row in ipairs(grid and grid.controls and spec.rows or {}) do
        local widget = grid.controls[row.id]
        if widget and row.dynamicChoices and widget.SetValues then widget:SetValues(row.values) end
        if widget and row.isEnabled then
            if setDisabledReason then setDisabledReason(widget, function() return select(2, row.isEnabled(true)) end) end
            M.TrackRefresh(ctx, function() widgets.SetControlEnabled(widget, row.isEnabled() == true) end)
        end
        local dropdown = P.supportsDropdownPreview and row.kind == "dropdown" and widget
        if dropdown and row.previewSample then widgets.BindDropdownPreview(dropdown, row.previewSample)
        elseif dropdown and row.previewModule then P.BindDropdownPreview(dropdown, row) end
    end
    if grid then for _, widget in pairs(grid.list or grid.controls) do P.StyleMenuControl(widget) end end
    return grid
end

function P.Tr(text, plainSeparators)
    if type(text) ~= "string" then return text end
    local translated = M.Tr and M.Tr(text) or text
    return plainSeparators == true and Suite.PlainSeparators(translated) or translated
end
local Tr = P.Tr

-- The core painter is available before optional module runtimes load.
P.StylePreviewFont = S.SetStyledFont

-- The Suite Core provider owns history and Workbench payloads alike. Its
-- decoder also accepts older root-shaped Options points.
function P.CaptureHistoryState() return Suite.SuiteProfiles.CaptureWorkbenchSkin() end
function P.RestoreHistoryState(state)
    local ok = Suite.SuiteProfiles.RestoreWorkbenchSkin(Suite.CopyValue(state), "MSUF2_SUITE_HISTORY")
    if ok then P.Refresh() end
    return ok
end
function P.WithHistory(label, source, fn, scope)
    if type(fn) ~= "function" then return false end
    if P.historyRegistered and type(M.RunWithHistory) == "function" then
        return M.RunWithHistory(label or "Suite change", source or "suite:options", fn, scope)
    end
    return fn()
end

-- One visual preset across the Suite's visible modules and the embedded skin.
-- Layout, visibility and gameplay behavior stay with their current settings.
function P.ApplyForeverStyle()
    if P.Combat() then return false end
    -- Load the dormant skin database before the history snapshot so undo also
    -- includes its palette even when Skinning was previously switched off.
    Suite.Skin.EnsureEngine()
    return P.WithHistory("MSUF Forever suite look", "suite:forever-look", function()
        if not S.ApplyGlobalLook("foreverGlass") then return false end
        if Suite.Skin.EnsureEngine() then
            local skin = Suite.Skin.LoadedEngine()
            if skin and skin.Theme and skin.Theme.ApplyLook then
                if skin.Theme.ApplyLook("foreverGlass") == false then return false end
            end
        end
        P.Refresh()
        return true
    end)
end

function P.DataTextPlaceModeKey(key)
    local place, field = key:match("^(bar%d+Slot%d+)(%a+Color)$")
    if field == "LabelColor" or field == "ValueColor" then return place .. "TextColorMode" end
end
-- Palette colors return a sibling key builder and shared key, e.g. bar3BorderColor maps to borderColor.
function P.DataTextColorKeys(key)
    if not key:find("Color", -5, true) then return nil end
    local bar, name = key:match("^(bar%d+)(%u%l+Color)$")
    local shared = bar and name:sub(1, 1):lower() .. name:sub(2) or key
    if not Suite.DataTextPaletteColors[shared] then return nil end
    return function(other) return bar and bar .. other:sub(1, 1):upper() .. other:sub(2) or other end, shared
end
local function DataTextLookColor(K, shared)
    local looks = Suite.DataTextLooks
    local palette = looks[P.Get("dataTexts", K("look"))] or looks[P.catalog.dataTexts.rules.look.default]
    return palette[Suite.DataTextPaletteColors[shared]]
end

function P.Get(id, key)
    local K, shared
    if id == "dataTexts" then K, shared = P.DataTextColorKeys(key) end
    -- Until the player picks colors, a Data Bars color is its look's (DataTextEffectiveStyle).
    if K and not P.Get(id, K("customColors")) then return DataTextLookColor(K, shared) end
    local value = S.Config(id)[key]
    if value == nil then value = P.catalog[id].rules[key].default end
    return value
end

-- Editor marks live in the profile's module state. Only settings edited here count as changed.
function P.MarkEdited(id, values)
    local state = S.ModuleState(id)
    if not state then return end
    local edited = state.edited
    if type(edited) ~= "table" then edited = {} state.edited = edited end
    for key in pairs(values) do edited[key] = true end
end
function P.Edited(id, key)
    local state = S.ModuleState(id)
    return state and type(state.edited) == "table" and state.edited[key] == true or false
end

-- Every write goes through the controller; the page repaints afterwards. The
-- last refusal per module is shown in that module's status line.
P.feedback, P.dataRevision = {}, 0

-- One undoable write with its edited marks. A Shapes write that moves MSUF's frames too gets a step over every addon.
local function Write(id, label, source, write, marks)
    local ok, reason
    P.WithHistory(label, source, function()
        ok, reason = write()
        if ok then P.MarkEdited(id, marks) end
        return ok
    end, (id ~= "shapes" or not Suite.Shape.MovesCore(marks)) and "provider:MSUF_Suite" or nil)
    if ok == nil then ok, reason = false, "Finish combat before editing the suite" end
    P.feedback[id] = not ok and reason or nil
    P.Refresh()
    return ok, reason
end

-- The look setting a setting follows: the module's one (look.key), or, where the catalog entry names one per setting
-- (look.keyFor: a plate type's own look), that one. nil: no look governs the setting. A look setting follows itself.
function P.LookKeyOf(look, key, editing)
    -- Chat presets seed timestamps, but changing the switch keeps the chosen look.
    if editing and key == "allTimestamps" and look == P.catalog.chat.look then return nil end
    if look.keyFor then return look.keyFor(key) end
    return look.key
end

-- Suite looks paint extra colors after the module preset. All swatches share one read-only result per revision.
local paletteCache = {}
local function LookColor(id, look, key, choice)
    local db, config, looks = Suite.DB and Suite.DB.suite, S.Config(id), Suite.SuiteLooks
    local index = looks.PaletteOf(config, db and db.moduleLooks and db.moduleLooks[id])
    if not index or look.custom and choice == look.custom then return end
    local cached = paletteCache[id]
    if not cached or cached.index ~= index or cached.config ~= config or cached.revision ~= P.dataRevision then
        cached = { index = index, config = config, revision = P.dataRevision, values = looks.PaletteColors(id, index, config) }
        paletteCache[id] = cached
    end
    if not look.key or not cached.values[look.key] or cached.values[look.key] == choice then return cached.values[key] end
end
function P.LookValue(id, key, reset)
    if id == "dataTexts" then
        local K, shared = P.DataTextColorKeys(key)
        if K then return DataTextLookColor(K, shared) end
    end
    local look = P.catalog[id].look
    local lookKey = look and P.LookKeyOf(look, key)
    local rule = P.catalog[id].rules[key]
    if id == "cooldownManager" and (rule.suffix == "x" or rule.suffix == "y") then return Suite.CDM.PlaceDefault(S.Config(id), key, reset) end
    local choice = lookKey and P.Get(id, lookKey)
    local preset = choice and look.presets and look.presets[choice]
    local value = look and look.extra and rule.color and LookColor(id, look, key, choice) or preset and preset[key]
    -- A reset puts the colors of the palette back, never the palette itself.
    if value == nil then value = key == "palette" and P.Get(id, key) or rule.default end
    return value
end

-- Choosing a preset writes its own settings. Editing a visual setting selects Custom.
function P.ChoiceEdits(id, key, value)
    if id == "dataTexts" and value == Suite.DataTextDock.FREE then
        local prefix = key:match("^(bar%d+)Dock$")
        if prefix and P.Get(id, key) ~= value then return Suite.DataTextFreePositionValues(prefix) end
    end
    local look = P.catalog[id].look
    local lookKey = look and P.LookKeyOf(look, key, true)
    if not lookKey then return nil end
    if key == lookKey then
        local preset = look.presets and look.presets[tonumber(value)]
        if not preset then return nil end
        local values = { [key] = value }
        for setting, choice in pairs(preset) do
            if P.LookKeyOf(look, setting) == key then values[setting] = choice end
        end
        -- Choosing Jundies is an explicit request to use the nameplate skin.
        -- Older Forever profiles started with this optional module disabled.
        if id == "nameplates" and tonumber(value) == 1 then values.enabled = true end
        return Suite.SuiteLooks.DropExtras(id, S.Config(id), values)
    end
    if look.custom and look.visualKeys and look.visualKeys[key] and P.Get(id, lookKey) ~= look.custom then
        return { [key] = value, [lookKey] = look.custom }
    end
end

function P.Set(id, key, value)
    -- Batch dependent settings with the edit so Undo and combat refusal are atomic.
    if id == "objectives" and key == "headerAccentColor" and P.Get(id, "headerTint") == "" then
        -- Older tracker headings shared the accent until the first color edit.
        local previous = P.Get(id, key)
        if previous ~= value then return P.SetMany(id, { headerTint = previous, headerAccentColor = value }) end
    elseif id == "actionbars" then
        local bar = key:match("^(bar%d+)CooldownSize$")
        if bar and P.Get(id, key) ~= value then return P.SetMany(id, { [key] = value, [bar .. "CooldownAutoSize"] = false }) end
    elseif id == "minimap" then
        -- Both Colors and the section picker select the edited color's source.
        local box = key:match("^(info%a+Box)Color$")
        if box and P.Get(id, box) == 2 then return P.SetMany(id, { [key] = value, [box] = 3 }) end
    elseif id == "announcements" and key == "frameColor" and P.Get(id, "frameColorSource") ~= 3 then
        return P.SetMany(id, { frameColor = value, frameColorSource = 3 })
    end
    local modeKey = id == "dataTexts" and P.DataTextPlaceModeKey(key)
    if modeKey and P.Get(id, modeKey) ~= Suite.DataTextPlaceColorMode.CUSTOM then
        return P.SetMany(id, { [key] = value, [modeKey] = Suite.DataTextPlaceColorMode.CUSTOM })
    end
    -- First palette edit keeps the other look colors without marking them edited.
    local K = id == "dataTexts" and P.DataTextColorKeys(key)
    if K and not P.Get(id, K("customColors")) then
        local values = { [K("customColors")] = true }
        for color in pairs(Suite.DataTextPaletteColors) do values[K(color)] = P.Get(id, K(color)) end
        values[key] = value
        return Write(id, M.HistoryStepLabel and P.RuleStepLabel(id, key) or P.catalog[id].rules[key].label,
            "suite:" .. id .. ".multiple", function() return S.SetMany(id, values) end,
            { [key] = true, [K("customColors")] = true })
    end
    local values = P.ChoiceEdits(id, key, value)
    if values then return P.SetMany(id, values) end
    return P.SetSingle(id, key, value, M.HistoryStepLabel and P.RuleStepLabel(id, key) or P.catalog[id].rules[key].label)
end
function P.SetSingle(id, key, value, label)
    return Write(id, label, "suite:" .. id .. "." .. key, function() return S.Set(id, key, value) end, { [key] = true })
end
function P.WithCustomLooks(id, values)
    local look = P.catalog[id].look
    if look and look.custom and look.visualKeys and type(values) == "table" then
        -- Every look whose visual setting is edited (and is not itself chosen in this write) goes to Custom.
        local custom
        for key in pairs(values) do
            local lookKey = look.visualKeys[key] and P.LookKeyOf(look, key, true)
            if lookKey and values[lookKey] == nil and (not custom or custom[lookKey] == nil)
                and P.Get(id, lookKey) ~= look.custom then
                custom = custom or {}
                custom[lookKey] = look.custom
            end
        end
        if custom then
            for setting, value in pairs(values) do custom[setting] = value end
        end
        values = Suite.SuiteLooks.DropExtras(id, S.Config(id), custom or values)
    end
    return values
end

function P.SetMany(id, values, label)
    values = P.WithCustomLooks(id, values)
    -- label: the undo step's name (translated), else "<module> settings".
    return Write(id, label or Tr("%s settings"):format(Tr(P.catalog[id].title)), "suite:" .. id .. ".multiple",
        function() return S.SetMany(id, values) end, values)
end

-- Cache availability per refresh so P.RuleEnabled avoids repeated AddOn calls and disabled status strings.
-- Register.lua and Controls.lua start a fresh pass before each Suite page or Colors category refresh.
local availableOk, availableWhy = {}, {}
function P.ForgetAvailability() for id in pairs(availableOk) do availableOk[id], availableWhy[id] = nil, nil end end
function P.Available(id)
    local ok = availableOk[id]
    if ok == nil then
        local why
        ok, why = S.Availability(id)
        ok = ok == true
        availableOk[id], availableWhy[id] = ok, why
    end
    return ok, availableWhy[id]
end
function P.InvalidateSearch() end

-- Repaints the visible suite page; controller changes queued in combat reach
-- the menu through Suite.Options.RefreshAll (set in Register.lua). Pages whose shape follows a setting rebuild first.
local SHAPES = { "RefreshSkinPageShape", "RefreshDataTextPageShape", "RefreshModulePageShape" }
function P.Refresh()
    P.dataRevision = (P.dataRevision or 0) + 1
    if rawget(P, "RefreshMinimapPreview") then P.RefreshMinimapPreview() end
    P.ForgetAvailability()
    if rawget(P, "SearchValuesWritten") then P.SearchValuesWritten() else P.InvalidateSearch() end
    for _, shape in ipairs(SHAPES) do if rawget(P, shape) then P[shape]() end end
    if M.RequestRefresh then M.RequestRefresh(nil, "suite") end
end

-- Combat refuses from PLAYER_REGEN_DISABLED on, while InCombatLockdown() is
-- still false (Suite.InCombat); the page resets of older menus ask this too.
function P.Combat() return Suite.InCombat() end

-- One question per key. Forever loads the runtime out of combat for gamepad navigation.
-- Until the runtime takes over, the pages own the generic dialogs here.
local GENERIC_CONFIRMATION, GENERIC_INPUT_BOX = "GENERIC_CONFIRMATION", "GENERIC_INPUT_BOX"
local questions, answerSessions = {}, {}
function P.ProfileGuard()
    local profile, epoch = Suite.DB, Suite.Registry.profiles
    return function() return profile == Suite.DB and epoch == Suite.Registry.profiles and not P.Combat() end
end

local function BoundAnswer(key, onAccept, prompt)
    local session = { profile = Suite.DB, epoch = Suite.Registry.profiles }
    answerSessions[key] = session
    if prompt then prompt.cancelCallback = function() if answerSessions[key] == session then answerSessions[key] = nil end end end
    return function(...)
        if answerSessions[key] ~= session or session.profile ~= Suite.DB or session.epoch ~= Suite.Registry.profiles or P.Combat() then return end
        answerSessions[key] = nil
        return onAccept(...)
    end
end
local function SuiteDialogs()
    if not S.Confirm and Suite.Client.isForever and not P.Combat() then C_AddOns.LoadAddOn("MSUF_Suite_Modules") end
    return S.Confirm ~= nil
end
local function CloseQuestion(key)
    local earlier = questions[key]
    if not earlier then return end
    questions[key] = nil
    StaticPopup_Hide(earlier.which, earlier.data)
end
function P.RebindQuestion(key)
    local session = answerSessions[key]
    if session and session.profile == Suite.DB then session.epoch = Suite.Registry.profiles end
end
function P.HideQuestion(key)
    if not answerSessions[key] then return end
    answerSessions[key] = nil
    if questions[key] then CloseQuestion(key) else S.HideQuestion("options:" .. key) end
    return true
end
function P.Confirm(key, text, onAccept, acceptLabel, cancelLabel, trackCancel)
    CloseQuestion(key)
    local data = { text = "%s", text_arg1 = text, acceptText = acceptLabel, cancelText = cancelLabel or acceptLabel and Tr("Cancel") or nil }
    data.callback = BoundAnswer(key, onAccept, trackCancel and data)
    if SuiteDialogs() then return S.Confirm("options:" .. key, data) end
    questions[key] = { which = GENERIC_CONFIRMATION, data = data }
    StaticPopup_ShowCustomGenericConfirmation(data)
end

-- A name or other short text in Blizzard's generic input box, one per key like P.Confirm (S.AskText once the
-- Modules runtime is loaded). onAccept gets the text; maxLetters bounds the edit box (Blizzard's default is 24),
-- maxBytes in bytes as the name rules count them, so a CJK or Cyrillic name the box takes is one they take. The
-- box belongs to Blizzard's shared dialog frame, whose own code never sets a byte limit: the limit is set after
-- it shows and the previous one comes back when it hides, however it closes (as MerchantList.lua's SetNumeric).
function P.AskText(key, text, onAccept, maxLetters, maxBytes)
    CloseQuestion(key)
    local data = { text = "%s", text_arg1 = text, callback = BoundAnswer(key, onAccept), maxLetters = maxLetters }
    local previousBytes
    local function Hidden(dialog)
        if previousBytes then dialog:GetEditBox():SetMaxBytes(previousBytes) end
        previousBytes = nil
    end
    local onHide = maxBytes and Hidden or nil
    local dialog
    if SuiteDialogs() then
        dialog = S.AskText("options:" .. key, data, onHide)
    else
        questions[key] = { which = GENERIC_INPUT_BOX, data = data }
        dialog = StaticPopup_Show(GENERIC_INPUT_BOX, nil, nil, data, nil, onHide)
    end
    if dialog and maxBytes then
        local edit = dialog:GetEditBox()
        previousBytes = edit:GetMaxBytes()
        -- The limit counts the terminating zero byte too.
        edit:SetMaxBytes(maxBytes + 1)
    end
    return dialog
end

-- Use the runtime menu when available and keep the standard context menu arguments.
function P.ContextMenu(owner, generator, ...)
    if SuiteDialogs() then return S.ContextMenu(owner, generator, ...) end
    return MenuUtil.CreateContextMenu(owner, generator, ...)
end

function P.AnchoredContextMenu(owner, generator, reopen)
    if not (SuiteDialogs() and S.StyledContextMenu) then return P.ContextMenu(owner, generator) end
    if reopen then S.CloseOwnedContextMenu(owner) end
    local c = T.colors
    local palette = { panel = { c.panel[1], c.panel[2], c.panel[3], 1 }, border = c.border, accent = c.accent,
        text = c.text, idle = c.panel, hover = c.panel2, selected = c.panel2, scale = owner:GetEffectiveScale() / UIParent:GetEffectiveScale() }
    return S.StyledContextMenu(owner, palette, generator)
end

-- Save the frames, Suite and skin together. Check combat both when asking and when the name comes back.
function P.SaveSetupAs()
    if P.Combat() then return false end
    P.AskText("save-setup", Tr("Name for the new profile:"), function(name)
        if P.Combat() then return end
        local ok, reason = Suite.SuiteProfiles.SaveAs(name)
        if M.ShowStatusFeedback then
            M.ShowStatusFeedback(ok and Tr("Setup saved as a new profile")
                or Suite.StatusText(reason or "That did not work.", Tr), ok and "ok" or "warning", 2)
        end
    end, Suite.Database.MAX_PROFILE_NAME_BYTES, Suite.Database.MAX_PROFILE_NAME_BYTES)
    return true
end

-- Clearing all character gold and account history is outside Undo, so ask first.
function P.ClearCharacterGold()
    P.Confirm("clear-character-gold",
        Tr("Clear the saved gold balances of all your characters and their gold history? This cannot be undone."),
        function()
            if P.Combat() then return end
            Suite.ClearCharacterGold()
            P.Refresh()
        end, Tr("Clear"), Tr("Cancel"))
    return true
end

local STATUS_FORMS = { set = "Set in %s", turnOn = "Turn on %s", client = "Not available on this client.",
    combat = "Not available in combat." }
function P.StatusLine(form, name)
    if name then return Tr(STATUS_FORMS[form]):format(name) .. " \226\128\186" end
    return Tr(STATUS_FORMS[form])
end
P.Requires, P.Gates, P.SearchPreparers, P.ChoiceGates = {}, {}, {}, {}
-- [id](rule, key): the setting that decides a rule's requiresChoice now, where the page can put another one in its place.
P.ChoiceKeys = {}

-- Resolve maps a template key to the active bar/window. Only the enable preference survives unavailable modules.
local function RuleKey(resolve, key) return resolve and resolve(key) or key end
local function RuleLabel(id, key)
    local rule = P.catalog[id].rules[key]
    return rule and rule.label and Tr(rule.label) or key
end
-- With explain: the reason, and for a switch that is off the key to turn on (an inspector line links it).
local function Blocked(explain, template, label, key, isOff, choice)
    if not explain then return false end
    return false, label and Tr(template):format(label) or Tr(template), key, isOff, choice
end
function P.RuleEnabled(id, rule, resolve, explain, editWhileOff)
    if P.Combat() then return false, explain and P.StatusLine("combat") or nil end
    if rule.key == "enabled" then return true end
    local available, why = P.Available(id)
    if not available then return false, explain and (why and Tr(why) or P.StatusLine("client")) or nil end
    if not (editWhileOff or rule.editWhileOff) and not P.Get(id, "enabled") then
        return Blocked(explain, "Turn on \"%s\" to change this.", explain and Tr(P.catalog[id].title), "enabled", false)
    end
    local seen, current = 0, rule
    while current and current.enableKey and seen < 4 do
        local key = RuleKey(resolve, current.enableKey)
        if not P.Get(id, key) then
            return Blocked(explain, "Turn on \"%s\" to change this.", explain and RuleLabel(id, current.enableKey), key, false)
        end
        current = P.catalog[id].rules[current.enableKey]
        seen = seen + 1
    end
    if rule.disabledBy and P.Get(id, RuleKey(resolve, rule.disabledBy)) then
        return Blocked(explain, "Turn off \"%s\" to change this.", explain and RuleLabel(id, rule.disabledBy), RuleKey(resolve, rule.disabledBy), true)
    end
    local choice, live = rule.requiresChoice, P.ChoiceKeys[id]
    local choiceKey = choice and (live and live(rule, choice.key) or choice.key)
    -- orKey: a second choice that may hold one of the values instead.
    if choice and not choice.values[P.Get(id, RuleKey(resolve, choiceKey))]
        and not (choice.orKey and choice.values[P.Get(id, RuleKey(resolve, choice.orKey))]) then
        if not explain then return false end
        local choices, labels = P.catalog[id].rules[choiceKey], {}
        for value, label in ipairs(choices and choices.choices or {}) do
            if choice.values[value] then labels[#labels + 1] = Tr(label) end
        end
        if #labels > 0 then
            local want = table.concat(labels, " / ")
            return false, Tr("Choose %s for \"%s\"."):format(want, RuleLabel(id, choiceKey)), RuleKey(resolve, choiceKey), "choice", want
        end
        return Blocked(explain, "Unavailable with the current settings.")
    end
    if rule.requires and P.Requires[rule.requires] and not P.Requires[rule.requires]() then
        return false, explain and P.StatusLine("client") or nil
    end
    local gate = P.Gates[id]
    if gate then
        local ok, reason, needKey, isOff, needVal = gate(rule, RuleKey(resolve, rule.key))
        if ok == false then return Blocked(explain, reason or "Unavailable with the current settings.", nil, needKey, isOff, needVal) end
    end
    return true
end

-- Control identities for Menu2's search and runtime catalog. Suite settings
-- live in MSUFSuiteDB, so the setting keys carry their own namespace.
function P.Meta(pageKey, id, key, classification, sectionId)
    classification = classification or "setting"
    local exact = { sectionId = sectionId }
    if classification == "setting" then exact.settingKey = "msufsuite." .. id .. "." .. key
    else exact.historyMode = "none" end
    if M.ControlMeta then return M.ControlMeta(pageKey, "suite", id .. "." .. key, classification, exact) end
    exact.classification, exact.pageKey = classification, pageKey
    return exact
end

-- Use the outer frame so the disclosure animation can own the body's alpha.
local function DimSectionWithSwitch(toggle, outer)
    if toggle._msufSuiteDimsSection then return end
    local setChecked, lastChecked = toggle.SetChecked
    toggle._msufSuiteDimsSection = true
    function toggle:SetChecked(checked)
        checked = checked and true or false
        setChecked(self, checked)
        if lastChecked ~= checked then outer:SetAlpha(checked and 1 or 0.6) end
        lastChecked = checked
    end
end

function P.BindSectionSwitch(ctx, body, spec)
    local toggle = P.W.SectionSwitch(body, spec.label, spec.displayLabel)
    local entry = HM.GetSectionEntry(body)
    if spec.dim ~= false and entry and entry.outer and entry.outer.SetAlpha then
        DimSectionWithSwitch(toggle, entry.outer)
    end
    M.BindBoolWidget(ctx, toggle, spec.get, spec.set, spec.meta)
    toggle:SetChecked(spec.get() and true or false)
    return toggle
end

-- Menu2's T.Font and T.Button translate text. Send translations, composed text and data through
-- T.SetTranslatedText or the raw setter on older hosts to avoid a second lookup.
function P.SetTranslatedText(fontString, text)
    if T.SetTranslatedText then return T.SetTranslatedText(fontString, text or "") end
    local raw = HM.GetRawSetText(fontString) or fontString.SetText
    return raw(fontString, text or "")
end
function P.SetButtonText(button, text)
    local label = HM.GetControlLabel(button)
    if label then return P.SetTranslatedText(label, text) end
    return button:SetText(text or "")
end

-- Expressway and Friz Quadrata lack these glyphs. Use textured carets and the accent-colored undo mark.
local CARET = "Interface\\ChatFrame\\ChatFrameExpandArrow"
local TURN = { right = 0, up = math.pi * 0.5, left = math.pi, down = math.pi * 1.5 }
function P.FoldArrow(arrow, open)
    if Suite.HostBridge.MenuArrow(arrow, open, "nav") then return arrow end
    arrow:SetTexture(CARET)
    arrow:SetRotation(open and TURN.up or TURN.right)
    local color = open and (T.colors.accent or T.colors.text) or T.colors.muted
    arrow:SetVertexColor(color[1], color[2], color[3], 1)
    return arrow
end
function P.ArrowIcon(button, direction, size)
    local icon = button:CreateTexture(nil, "OVERLAY")
    icon:SetSize(size or 10, size or 10)
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    icon:SetTexture(T.media and T.media.collapseArrow or CARET)
    icon:SetRotation(TURN[direction] or 0)
    local color = T.colors.text
    icon:SetVertexColor(color[1], color[2], color[3], 1)
    return icon
end
function P.ResetIcon(parent, size)
    local icon = parent:CreateTexture(nil, "OVERLAY")
    icon:SetSize(size, size)
    local undo = T.media and T.media.historyUndo
    if undo then
        icon:SetTexture(undo)
        if icon.SetDesaturated then icon:SetDesaturated(true) end
    else
        icon:SetTexture(CARET)
        icon:SetRotation(TURN.left)
    end
    local color = T.colors.accent or T.colors.text
    icon:SetVertexColor(color[1], color[2], color[3], 1)
    return icon
end
-- Hides the title Menu2 puts above a dropdown or segment control.
function P.HideControlTitle(widget) local title = HM.GetControlTitle(widget) if title then title:Hide() end end

-- English text; Menu2's font string translates it.
function P.Text(parent, text, x, y, width, color, role)
    if role == "editorSection" or role == "editorLabel" then role = T.EditorRole(role, "card") end
    local label = T.Font(parent, "GameFontHighlight", text or "", color or T.colors.text, role or "card")
    label:SetPoint("TOPLEFT", x or 16, y or 0)
    label:SetWidth(width or 300)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(true)
    return label
end

function P.SectionHeading(parent, text, y, width, fallback)
    local label = P.Text(parent, text, T.indent, y, width, nil, T.EditorRole("editorSection", fallback or "section"))
    return y - math.max(20, math.ceil(label:GetStringHeight() or 0) + T.spacing.xs)
end

-- Concise copy is authored alongside the full explanation, never cut mid-sentence.
function P.Help(summary, details) return { summary = summary, details = details } end
function P.Description(parent, text, x, y, width, title)
    local details
    if type(text) == "table" then
        details, text = text.details, text.summary
        -- Older hosts keep all instructions visible until they support detail help.
        if not P.W.DescriptionDetails then text, details = details, nil end
    end
    if P.W.Description then
        local label = P.W.Description(parent, text, x, y, width, title, details)
        if label then theme.StyleFontString(label, T.colors.text, nil, "section") end
        Suite.HostBridge.RefreshMenuDescriptionHelp(label, details)
        return label
    end
    return P.Text(parent, text, x, y, width, nil, "section")
end

function P.MoveToolbar(label) return Suite.HostBridge.MoveToolbar(M, label) end
function P.BindMoveToolbar(...) return Suite.HostBridge.BindMoveToolbar(M, ...) end

-- Buttons follow the page's enable rules: pass `enabled` (function) to gate.
function P.Button(ctx, parent, label, x, y, width, onClick, enabled, meta, options)
    local height = options and options.height or T.controlHeights.button
    local button = T.Button(parent, label, width or 180, height)
    if not (options and options.height) then button:SetHitRectInsets(0, 0, 0, -T.spacing.optical) end -- 26 high before: same click area
    if options then
        if options.role then T.ApplyButtonRole(button, options.role) end
        local text = HM.GetControlLabel(button)
        if options.fontRole then ApplyMenuFont(text, options.fontRole) end
        if text and options.wrap then
            text:SetWordWrap(true)
            button:SetHeight(math.max(height, math.ceil(text:GetStringHeight()) + 16))
        end
    end
    button:SetPoint("TOPLEFT", x, y)
    local navigationOnly = options and options.navigationOnly
    button:SetScript("OnClick", function()
        if P.Combat() then return end
        onClick()
        if not navigationOnly then P.Refresh() end
    end)
    if meta and M.RegisterControlMetadata then M.RegisterControlMetadata(button, meta, label, "button") end
    M.TrackRefresh(ctx, function()
        button:SetEnabled((not enabled or enabled()) and not P.Combat() and true or false)
        P.ReconcileSecure(button)
    end)
    return button
end

-- One SecureActionButtonTemplate in UIParent covers the hovered page button.
-- The hardware click uses fixed text (/editmode), a native target or its
-- fallback macro resolved at PreClick. PLAYER_REGEN_DISABLED detaches before
-- lockdown and the "[combat] hide" driver backs it up.
local function BindSecureMacro(button, macro)
    button.secureMacro = Suite.PublicFunction(macro) or false
    button.secureMacroText = not button.secureMacro and Suite.PublicText(macro) or false
end
local secure
local function SecureDetach()
    if not secure or InCombatLockdown() then return end
    secure.owner, secure.target, secure.macro, secure.macroText = nil, nil, nil, nil
    secure:Hide()
    secure:ClearAllPoints()
end
local function SecureForward(owner, script)
    local handler = owner and owner:GetScript(script)
    if handler then handler(owner) end
end
-- From the combat start until its end no hover attaches the overlay again;
-- the lockdown itself begins only after the PLAYER_REGEN_DISABLED handlers.
local function SecureCombat(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        self.combat = false
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local owner = self.owner
    self.combat = true
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    SecureDetach()
    SecureForward(owner, "OnLeave")
end
local function SecureOverlay()
    if secure then return secure end
    secure = CreateFrame("Button", nil, _G.UIParent, "SecureActionButtonTemplate")
    secure.combat = false
    secure:RegisterForClicks("LeftButtonUp")
    -- SecureActionButton_OnClick acts on the press while ActionButtonUseKeyDown
    -- is on; the overlay registers the release, which must be the click.
    secure:SetAttribute("useOnKeyDown", false)
    secure:SetAttribute("type1", "macro")
    -- The covered button keeps its hover look and tooltip.
    secure:SetScript("OnEnter", function(self) SecureForward(self.owner, "OnEnter") end)
    secure:SetScript("OnLeave", function(self)
        local owner = self.owner
        SecureDetach()
        SecureForward(owner, "OnLeave")
    end)
    secure:SetScript("PreClick", function(self) if self.macro and not InCombatLockdown() then self:SetAttribute("macrotext1", self.macro()) end end)
    -- The covered button's own pick follows, so a menu row closes its menu.
    secure:SetScript("PostClick", function(self)
        if self.owner and self.owner.secureClick then SecureForward(self.owner, "OnClick") end
    end)
    secure:SetScript("OnEvent", SecureCombat)
    secure:HookScript("OnShow", function(self) self:RegisterEvent("PLAYER_REGEN_DISABLED") end)
    secure:HookScript("OnHide", function(self) self:UnregisterEvent("PLAYER_REGEN_DISABLED") end)
    secure:Hide()
    RegisterStateDriver(secure, "visibility", "[combat] hide")
    return secure
end
local function SecureAttach(button)
    if P.Combat() or secure and secure.combat then return end
    if not button:IsVisible() or not button.secureReady() then
        if secure and secure.owner == button then SecureDetach() end
        return
    end
    local target = button.secureClick and button.secureClick()
    local macro = not target and button.secureMacro or nil
    local text = not target and button.secureMacroText or nil
    if not (target or macro or text) then
        if secure and secure.owner == button then SecureDetach() end
        return
    end
    local overlay = SecureOverlay()
    if overlay.owner == button and overlay:IsShown() and overlay.target == target and overlay.macro == macro and overlay.macroText == text then return end
    overlay.owner, overlay.target, overlay.macro, overlay.macroText = button, target, macro, text
    overlay:SetAttribute("type1", target and "click" or "macro")
    overlay:SetAttribute("clickbutton1", target)
    overlay:SetAttribute("macrotext1", text)
    overlay:SetFrameStrata(button:GetFrameStrata())
    overlay:SetFrameLevel(button:GetFrameLevel() + 5)
    overlay:ClearAllPoints()
    overlay:SetAllPoints(button)
    overlay:Show()
end
function P.ReconcileSecure(button) if secure and secure.owner == button then SecureAttach(button) end end
function P.SecureMacroButton(ctx, parent, label, x, y, width, macro, enabled, meta)
    local button = T.Button(parent, label, width or 180, 26)
    button:SetPoint("TOPLEFT", x, y)
    BindSecureMacro(button, macro)
    button.secureReady = function() return not enabled or enabled() and true or false end
    button:HookScript("OnEnter", SecureAttach)
    button:HookScript("OnHide", function(self) if secure and secure.owner == self then SecureDetach() end end)
    if meta and M.RegisterControlMetadata then M.RegisterControlMetadata(button, meta, label, "button") end
    M.TrackRefresh(ctx, function()
        button:SetEnabled(button.secureReady() and not P.Combat())
        P.ReconcileSecure(button)
    end)
    return button
end
function P.SecureClick(button, target, hover, macro)
    button.secureClick = target
    BindSecureMacro(button, macro)
    if hover and button.secureReady then SecureAttach(button) return end
    button.secureReady = function() return button:IsEnabled() == true end
    if hover then SecureAttach(button) else button:HookScript("OnEnter", SecureAttach) end
    button:HookScript("OnHide", function(self) if secure and secure.owner == self then SecureDetach() end end)
end
function P.FinishBody(b, body, bottomY, pad)
    HM.SetSectionCursor(body, math.min(bottomY, -39))
    if b.FinishSection then b:FinishSection(body, pad or 12) end
end
function P.ReloadRequired(id) local state = S.states[id] return state ~= nil and state.reloadRequired ~= nil end
function P.StatusText(id)
    local reason = P.feedback[id]
    if reason then return Suite.StatusText(reason, Tr) end
    local ok, why = P.Available(id)
    if not ok then return Suite.StatusText(why or "Unavailable on this client", Tr) end
    return Suite.StatusText(S.Status(id), Tr)
end
function P.RegisterPage(spec)
    assert(type(spec.key) == "string" and type(spec.build) == "function", "invalid suite page")
    P.pages[#P.pages + 1] = spec
end
function P.EditModeReady() return S.OpenEditMode ~= nil end
function P.OpenEditMode(id, element, showPopup)
    if P.Combat() or not S.OpenEditMode then return false end
    return S.OpenEditMode(id, element, showPopup, showPopup)
end
function P.MoveOnScreen(id, element, showPopup)
    if P.OpenEditMode(id, element, showPopup) and M.frame and M.frame.Hide
        and not Suite.HostBridge.EnteringToolbarMove() then M.frame:Hide() end
end
function P.SkinningEnabled()
    local skin = Suite.Skin.LoadedEngine()
    if skin and type(skin.DB) == "table" then return skin.DB.enabled == true end
    return Suite.Skin.enabled == true
end
