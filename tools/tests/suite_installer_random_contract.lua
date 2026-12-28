-- A player who clicks anything: random sessions through the real setup. After every action no client error, never a
-- dead end, and no profile that changed without the button that says so.
-- usage: lua suite_installer_random_contract.lua <root> [sessions per client] [first seed]
local root = assert(arg[1], "Suite root required")
local SESSIONS, SEED = tonumber(arg[2]) or 12, tonumber(arg[3]) or 1
local ACTIONS = 45
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local Equal = H.Equal
local START, REVIEW, COMPLETE = 1, 6, 8
local random, actions, resumed, done = math.random, 0, 0, { install = 0, import = 0, existing = 0 }
local trail, where = {}, ""

local function Check(value, message)
    if value then return end
    error(where .. ": " .. message .. "\n  after " .. table.concat(trail, " > "), 0)
end

local function Pick(list) return list[random(#list)] end

local function Setup(forever)
    local widgets = {}
    local preview, transfer = { Open = function() end, Render = function() return true end }, nil
    local suite = H.Setup({ root = root, forever = forever, msuf = { HostAPI = { GetSetupPreview = function() return preview end,
        GetProfileTransfer = function() return transfer end, PlaySetupSound = function() end } } })
    function preview.Prepare(frames) return suite.CopyValue(frames) end
    H.UseCodec(suite)
    H.UseImport(suite, true)
    transfer = H.UseTransfer(root, suite)
    MSUF_GlobalDB.profiles.Default = H.SampleFrames("mine")
    MSUF_DB = MSUF_GlobalDB.profiles.Default
    local create = CreateFrame
    CreateFrame = function(...)
        local widget = create(...)
        widgets[#widgets + 1] = widget
        return widget
    end
    ReloadUI = function() trail[#trail + 1] = "(reload)" end
    return suite, widgets
end

-- H.Saved for many calls: a stored profile, which is packed, is read again only after it was written again.
local function Saved(suite, last)
    local DB, Copy, now = suite.Database, suite.CopyValue, { raw = {}, modules = {} }
    for name, raw in pairs(suite.RootDB.profiles) do
        now.raw[name] = raw
        now.modules[name] = last and type(raw) == "string" and last.raw[name] == raw and last.modules[name]
            or Copy(DB.GetProfile(name).suite.modules)
    end
    now.frames, now.active, now.suite = Copy(MSUF_GlobalDB.profiles), MSUF_ActiveProfile, DB.GetActiveProfileName()
    now.status = DB.GetCharacterInstallationStatus()
    return now
end

-- What the player can click in the window now.
local function Clickable(window, widgets)
    local list = {}
    for _, widget in ipairs(widgets) do
        if widget.scripts.OnClick and widget:IsVisible() and widget:IsEnabled() then
            local owner = widget
            while owner and owner ~= window do owner = owner:GetParent() end
            if owner then list[#list + 1] = widget end
        end
    end
    return list
end

local function Label(widget)
    local caption = rawget(widget, "caption") or rawget(widget, "title") or rawget(widget, "label")
    local text = type(caption) == "table" and caption:GetText()
    return type(text) == "string" and text ~= "" and text or widget.kind
end

local TEXTS = { H.BUNDLE, H.FRAMES, H.PART, H.MODULE, H.BARS, H.OLD, H.SKINNED, "some words", "", "MSKIN1:x", ("x"):rep(3000) }
-- Parts of the picture a player can click: MSUF's frames, a module and one the search or a preset may leave out.
local PARTS = { "frames", "minimap", "chat" }

-- Two of five players came for their text and take the direct way half of the time: a text, its import, and on.
local function TowardImport(suite, window)
    if window.startView == "ways" then
        trail[#trail + 1] = "want import"
        H.Way(window, "import")
    elseif window.import.reading or window.import.job then
        trail[#trail + 1] = "frames"
        H.RunTimers()
    elseif window.import.found and window.next:IsEnabled() then
        trail[#trail + 1] = "import it"
        window.next.scripts.OnClick(window.next)
        if H.asked == nil then H.RunTimers() end
    else
        local text = TEXTS[random(6)]
        trail[#trail + 1] = "paste " .. text:sub(1, 12)
        suite.InstallerStart.SetImport(window, text)
    end
end

local function Session(suite, widgets)
    local installer, state = suite.Installer, suite.Installer.state
    local function Nothing() end
    local quick = { quick = true, onBack = Nothing, onInstall = Nothing, onLater = Nothing, onImport = Nothing }
    local first = { onBack = Nothing, onInstall = Nothing, onLater = Nothing, onImport = Nothing,
        modeLabels = function() return "Quick setup", "Full setup" end }
    local function Open()
        local way = random(4)
        trail[#trail + 1] = "open " .. way
        installer.deferred = nil
        if way == 1 then installer.Open(nil, false, suite.InstallerProfiles.DefaultLayout, quick)
        elseif way == 2 then installer.Open(nil, false, nil, first)
        elseif way == 3 then installer.Open(Nothing)
        else installer.Open() end
        local window = MSUFSuiteInstallFrame
        if window:IsShown() then window.scripts.OnShow(window) end
        return window
    end
    -- Combat closes the first setup only for a while: it comes back where it was.
    local after, left
    suite.Suite.started = true
    suite.CombatGate = { RunOrDefer = function(_, run) after = run end }
    local function ComeBack()
        local run = after
        after = nil
        if run then run() end
        if not MSUFSuiteInstallFrame:IsShown() then return false end
        trail[#trail + 1] = "peace"
        resumed = resumed + 1
        Check(state.page == left.page and state.selected == left.selected and Equal(state.overrides, left.overrides),
            "combat forgot where the first setup was")
        MSUFSuiteInstallFrame.scripts.OnShow(MSUFSuiteInstallFrame)
        return true
    end
    local window, before = Open(), Saved(suite)
    local wantsImport = random(5) <= 2
    -- changing: the action may install or take over a profile. An old profile stays as it was, except for the Suite
    -- settings an install into the active profile announces.
    local page
    local function Unchanged(changing, inPlace)
        local now = Saved(suite, before)
        local finished = changing and (now.active ~= before.active or state.page == COMPLETE and page ~= COMPLETE)
        for name, frames in pairs(before.frames) do
            Check(Equal(now.frames[name], frames), "the frames of " .. name .. " changed")
            Check(finished and inPlace and name == before.active or Equal(now.modules[name], before.modules[name]),
                "the modules of " .. name .. " changed")
        end
        for name in pairs(now.frames) do
            Check(before.frames[name] or finished and name == now.active, "a profile " .. name .. " came out of nothing")
        end
        for name in pairs(now.modules) do Check(now.frames[name], "modules of " .. name .. " without frames") end
        Check(finished or now.active == before.active and now.suite == before.suite, "the active profile changed by itself")
        Check(now.frames[now.active] and now.modules[now.suite], "the active profile is missing")
        if state.page == COMPLETE and window:IsShown() then
            Check(now.status == "complete" and now.active == now.suite, "the last page without a finished setup")
        end
        before = now
        return finished
    end
    for _ = 1, ACTIONS do
        actions = actions + 1
        local roll, changing, inPlace, expected = random(100), false, false, nil
        page = state.page
        local way = page == START and window.startView or "install"
        -- Most players wait for a text to be read and for its import.
        if (window.import.reading or window.import.job) and random(2) == 1 then roll = 100 end
        local pasting = window.import.page:IsVisible() and not window.import.found and not window.import.reading and random(3) > 1
        if not window:IsShown() then
            H.combat, H.refuse = false, nil
            H.RunTimers()
            Unchanged(false)
            if not ComeBack() then window = Open() end
            before = Saved(suite, before)
        elseif H.asked and random(2) == 1 then
            local answer = Pick({ "onAccept", "onCancel" })
            trail[#trail + 1] = "macros " .. answer
            local asked = H.asked
            H.asked = nil
            asked[answer]()
        elseif wantsImport and page == START and window.startView ~= "existing" and random(2) == 1 then
            changing = window.import.job ~= nil or window.import.found ~= nil
            TowardImport(suite, window)
        elseif roll <= 62 and not pasting then
            local list = Clickable(window, widgets)
            local button = random(2) == 1 and window.next:IsVisible() and window.next:IsEnabled() and window.next or Pick(list)
            trail[#trail + 1] = Label(button)
            changing = button == window.next or button == window.install
            inPlace = changing and state.page >= 2 and state.keepFrames
            if button == window.next and state.page == REVIEW then
                expected = {}
                for id, enabled in pairs(state.overrides) do expected[id] = enabled end
            end
            local label = Label(button)
            button.scripts.OnClick(button)
            if (button == window.next or button == window.back) and page > START and page < COMPLETE then
                -- Only an install can be refused and stay.
                Check(state.page ~= page or not window:IsShown() or label:find("Install"), label .. " does nothing on page " .. page)
            end
        elseif roll <= 72 and window.import.page:IsVisible() or pasting then
            local text = Pick(TEXTS)
            trail[#trail + 1] = "paste " .. text:sub(1, 12)
            suite.InstallerStart.SetImport(window, text)
        elseif roll <= 76 and window.import.page:IsVisible() then
            local name = Pick({ "Default", "", "  Mine ", "New", ("n"):rep(80) })
            trail[#trail + 1] = "name " .. name:sub(1, 8)
            window.import.name:SetText(name)
            window.import.name.scripts.OnTextChanged(window.import.name, true)
        elseif roll <= 79 and window.moduleFilter:IsVisible() then
            trail[#trail + 1] = "search"
            window.moduleFilter:SetText(Pick({ "chat", "zzz", "" }))
            window.moduleFilter.scripts.OnTextChanged(window.moduleFilter, true)
        elseif roll <= 82 and window.layoutPreview:IsVisible() then
            local part = Pick(PARTS)
            trail[#trail + 1] = "picture " .. part
            window.layoutPreview.navigate(part)
        elseif roll <= 86 then
            local list = Clickable(window, widgets)
            local button = Pick(list)
            trail[#trail + 1] = "hover " .. Label(button)
            if button.scripts.OnEnter then button.scripts.OnEnter(button) end
            if random(3) > 1 and button.scripts.OnLeave then button.scripts.OnLeave(button) end
        elseif roll <= 90 then
            trail[#trail + 1] = "wait"
            local timer = table.remove(H.timers, 1)
            changing = window.import.job ~= nil
            if timer and timer.run then timer.run() end
        elseif roll <= 92 or before.status == nil and roll <= 94 then
            trail[#trail + 1] = "combat"
            left = { page = state.page, selected = state.selected, overrides = suite.CopyValue(state.overrides) }
            H.StartCombat(window)
            Check(not window:IsShown(), "combat left the window open")
        elseif roll <= 94 then
            trail[#trail + 1] = "escape"
            window:Hide()
        elseif roll <= 96 then
            trail[#trail + 1] = "refuse"
            H.refuse = not H.refuse and "refused" or nil
        else
            trail[#trail + 1] = "frames"
            changing = window.import.job ~= nil
            H.RunTimers()
        end
        Check(#H.reported == 0, "client error " .. tostring(H.reported[1]))
        if Unchanged(changing, inPlace) then
            done[way] = done[way] + 1
            if expected then
                for id, enabled in pairs(expected) do
                    local module = suite.DB.suite.modules[id]
                    Check(module == nil or module.enabled == enabled, id .. " is not as chosen")
                end
            end
        end
        if window:IsShown() then
            local pages = 0
            for page = START, COMPLETE do if window.pages[page]:IsVisible() then pages = pages + 1 end end
            Check(pages == 1 and window.pages[state.page]:IsVisible(), pages .. " pages are open")
            Check(#Clickable(window, widgets) > 0 or window.import.asking and H.asked, "no button is left")
            Check(window.next:IsVisible() or state.page == START and window.startView == "ways", "a page without its button")
            local reading = window.import.reading or window.import.job
            Check(not reading or #H.timers > 0, "a text or an import stands still")
        else
            H.RunTimers()
            Unchanged(false)
            Check(not window.import.job and not window.import.reading and not window.import.box.scripts.OnUpdate,
                "a closed window goes on working")
        end
    end
    window:Hide()
    H.RunTimers()
    H.combat, H.refuse, H.asked = false, nil, nil
end

for _, forever in ipairs({ false, true }) do
    local suite, widgets
    for index = 0, SESSIONS - 1 do
        -- A fresh account every few sessions; the ones between start with what the last player left.
        if index % 3 == 0 then suite, widgets = Setup(forever) end
        if os.getenv("TRAIL") and #trail > 0 then print(where, table.concat(trail, " > ")) end
        where, trail = (forever and "Forever" or "Retail") .. " seed " .. SEED + index, {}
        math.randomseed(SEED + index)
        -- Neighboring seeds begin almost alike on Windows, and every player would take the same way in.
        math.randomseed(random(2 ^ 15) * 2 ^ 15 + random(2 ^ 15))
        local ok, why = pcall(Session, suite, widgets)
        assert(ok, why)
    end
end
assert(SESSIONS < 40 or done.install > 0 and done.import > 0 and done.existing > 0,
    ("the random players finished %d setups, %d imports and took %d profiles"):format(done.install, done.import, done.existing))
print(("Suite installer random: %d sessions, %d actions, %d installs, %d imports, %d existing profiles, %d fights passed"):format(
    SESSIONS * 2, actions, done.install, done.import, done.existing, resumed))
