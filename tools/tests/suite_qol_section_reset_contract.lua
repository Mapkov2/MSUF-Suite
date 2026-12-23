-- "Reset section" of Daily UI comforts covers every row the section shows, also the Blizzard window limit, which belongs
-- to another module. Switches of whole features stay, one Undo brings everything back, and combat refuses all of it.
-- Drives MSUF 8.0's real menu and the real options page through their own controls, on both clients.
-- usage: lua suite_qol_section_reset_contract.lua <root> [host]
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local host = arg[2] or root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local Support = assert(loadfile(root .. "/tools/tests/suite_test_support.lua"))()

local function AddMissingMethods(methods)
    for _, key in ipairs({ "SetThickness", "SetStartPoint", "SetEndPoint", "SetDrawBling", "SetSwipeColor", "SetSwipeTexture",
        "SetReverse", "SetEdgeScale", "SetMotionScriptsWhileDisabled", "SetCooldownFromDurationObject" }) do
        methods[key] = methods[key] or function() end
    end
    -- As in the client, a frame is visible only while its parents are.
    function methods:IsVisible()
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
    function methods:GetThumbTexture()
        self.testThumb = self.testThumb or self:CreateTexture(nil, "ARTWORK")
        return self.testThumb
    end
end

local function Open(flavor)
    local mw = MenuWorld.Open(host, flavor, { page = "gameplay", clientScriptBindings = true, tocMetadata = true,
        beforeCore = function(world) AddMissingMethods(world.widgets.Methods) end })
    local env, M = mw.env, mw.M
    local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 0 end
    env.C_SpecializationInfo.GetSpecialization = env.C_SpecializationInfo.GetSpecialization or function() return nil end
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
        DoesAddOnExist = function() return true end, GetAddOnEnableState = function() return 2 end,
        LoadAddOn = function(name)
            if not Support.LoadLocaleAddon(root, name, env) then return false, "MISSING" end
            loaded[name] = true
            return true
        end,
        GetNumAddOns = function() return 0 end,
    }
    local function Load(addon, namespace)
        for _, file in ipairs(Support.TocFiles(root, addon, "Mainline")) do
            if file:match("%.lua$") then assert(mw.world:LoadFile(root .. "/" .. addon .. "/" .. file, addon, namespace)) end
        end
        loaded[addon] = true
    end
    local NS, P = {}, {}
    Load("MSUF_Suite", NS)
    assert(NS.Database.Initialize(nil))
    env.MSUF_ForceReanchorAllUnitFrames_Once = function() end
    env.MSUF_UFCore_NotifyConfigChanged = function() end
    Support.InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    M.SyncExternalHistoryState()
    return mw, NS.Suite, P
end

local checks = 0
local function Run(flavor)
    local mw, S, P = Open(flavor)
    local env, M = mw.env, mw.M
    local function Check(value, message)
        checks = checks + 1
        assert(value, flavor .. ": " .. message)
    end
    local function Settle()
        mw:RunTimers()
        M.Theme.StopAllMenuAnimations()
    end
    local function Click(button)
        MenuWorld.FireScript(button, "OnClick", "LeftButton")
        Settle()
    end

    -- The section as the player opens it: its page, its category, its header.
    local group = assert(P.QoLView.FindFeature("dailyComfort"))
    local page = P.QoLView.GetFeaturePage(group)
    mw:Select(page)
    Settle()
    local cache = M.cache[page]
    cache.qualityOfLifeView:SelectCategory(group.category)
    Settle()
    local entry = P.HM.GetSectionEntry(cache.sections[P.QoLView.FeatureSectionId(group)])
    entry.header:GetScript("OnClick")(entry.header, "LeftButton")
    Settle()
    Check(entry.open and entry.outer:IsVisible(), "the section did not open")

    -- Every setting row drawn in it, whatever module it belongs to.
    local function Inside(frame)
        while frame and frame ~= entry.outer do frame = frame:GetParent() end
        return frame ~= nil
    end
    local rows = {}
    for _, widget in ipairs(cache.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        local id, key = tostring(record and record.settingKey):match("^msufsuite%.([%w_]+)%.([%w_]+)$")
        if id and Inside(widget) and widget:IsVisible() and not (id == group.id and key == group.switch) then
            rows[#rows + 1] = { id = id, key = key, name = id .. "." .. key, widget = widget, default = P.catalog[id].rules[key].default }
        end
    end
    local limit
    for _, row in ipairs(rows) do if row.name == "parallelWindows.windowLimit" then limit = row end end
    Check(#rows > 10 and limit, "the section does not show its rows and the window limit")

    local function Value(row) return S.Config(row.id)[row.key] end
    local function Change(row)
        if type(row.default) == "boolean" then
            row.widget:SetChecked(not row.default)
            Click(row.widget)
        else
            MenuWorld.FireScript(row.widget, "OnValueChanged", row.default + 3, true)
            Settle()
        end
    end
    -- Twice: a row can be locked until the switch below it is on.
    for _ = 1, 2 do
        for _, row in ipairs(rows) do if Value(row) == row.default and row.widget:IsEnabled() then Change(row) end end
    end
    for _, row in ipairs(rows) do
        row.changed = Value(row)
        Check(row.changed ~= row.default, row.name .. " did not change")
    end

    local question
    env.StaticPopup_ShowCustomGenericConfirmation = function(data) question = data end
    env.StaticPopup_Hide = function() question = nil end
    local function AskReset()
        question = nil
        entry._msufSuiteResetButton._msufSuiteOpenSectionPopup()
        local popup = assert(entry._msufSuiteResetButton._msuf2GetSectionPopup())
        MenuWorld.FireVisibilityScripts(popup)
        for _, child in ipairs({ popup:GetChildren() }) do
            if child:GetObjectType() == "Button" and child:GetText() == P.Tr("Reset section") then Click(child) end
        end
        Check(question and Value(limit) == limit.changed, "the reset did not ask first")
        return question.callback
    end
    local function AllChanged(message)
        for _, row in ipairs(rows) do Check(Value(row) == row.changed, message .. ": " .. row.name) end
    end
    local function Reset(message)
        for _, row in ipairs(rows) do
            -- A feature's own switch is no part of a reset, on this page as everywhere in the Suite.
            local wanted = row.default
            if row.key == "enabled" then wanted = row.changed end
            Check(Value(row) == wanted, message .. ": " .. row.name)
        end
    end

    -- A fight that starts while the question is open.
    local accept = AskReset()
    mw.world:EnterCombat()
    accept()
    Settle()
    AllChanged("a reset accepted in combat changed a setting")
    mw.world:LeaveCombat()
    P.Suite.Menu.Open(page)
    Settle()

    AskReset()()
    Settle()
    Reset("the section reset left a row of its section")
    Check(limit.widget:GetValue() == limit.default, "the window limit slider kept the old value")
    Check(S.Config(group.id)[group.switch] == P.catalog[group.id].rules[group.switch].default, "the reset changed the section's switch")
    Check(M.Undo(), "the section reset has no Undo")
    Settle()
    AllChanged("one Undo did not bring back the whole section")
    Check(M.Redo(), "the section reset has no Redo")
    Settle()
    Reset("Redo did not repeat the section reset")
end
for _, flavor in ipairs({ "Mainline", "Forever" }) do Run(flavor) end
print("Suite QoL section reset: rows of a second module, feature switches, one undo step and combat passed (" .. checks .. " checks)")
