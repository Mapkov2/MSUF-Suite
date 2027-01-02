-- Shared by the installer session tests (not a test itself). Loads the real
-- MSUF_Suite core in TOC order through Core/Installer.lua on a client model:
-- widget stubs that record what the installer shows, MSUF's profile and scale
-- API, and an optional Suite skin engine with the surface Profiles.lua uses.
local H = {}

local function Widget(kind)
    local w = { kind = kind, scripts = {}, shown = true, width = 0, height = 0 }
    local methods = {}
    function methods:SetScript(name, callback) self.scripts[name] = callback end
    function methods:GetScript(name) return self.scripts[name] end
    function methods:HookScript(name, callback)
        local previous = self.scripts[name]
        self.scripts[name] = function(...)
            if previous then previous(...) end
            callback(...)
        end
    end
    function methods:Show() self.shown = true end
    function methods:Hide()
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function methods:SetShown(value) if value then self:Show() else self:Hide() end end
    function methods:IsShown() return self.shown end
    function methods:IsVisible()
        local region = self
        while region do
            if not region.shown then return false end
            region = rawget(region, "parent")
        end
        return true
    end
    function methods:SetSize(width, height) self.width, self.height = width, height end
    function methods:SetWidth(width) self.width = width end
    function methods:SetHeight(height) self.height = height end
    function methods:GetWidth() return self.width end
    function methods:GetHeight() return self.height end
    function methods:GetParent() return rawget(self, "parent") end
    function methods:SetParent(parent) self.parent = parent end
    function methods:GetFrameLevel() return rawget(self, "level") or 1 end
    function methods:SetFrameLevel(level) self.level = level end
    function methods:SetFrameStrata(value) self.strata = value end
    function methods:GetFrameStrata() return self.strata end
    function methods:SetScale(value) self.scale = value end
    function methods:GetScale() return rawget(self, "scale") or 1 end
    function methods:GetEffectiveScale() return self:GetScale() end
    function methods:GetVerticalScroll() return rawget(self, "scrollOffset") or 0 end
    function methods:SetVerticalScroll(value) self.scrollOffset = value end
    function methods:GetVerticalScrollRange()
        return math.max(0, self.scrollChild:GetHeight() - self:GetHeight())
    end
    function methods:SetAlpha(value) self.alpha = value end
    function methods:GetAlpha() return rawget(self, "alpha") or 1 end
    function methods:SetVertexColor(...) self.color = { ... } end
    function methods:SetColorTexture(...) self.color = { ... } end
    function methods:SetTexture(value) self.texture = value end
    function methods:SetTexCoord(...) self.texCoords = { ... } end
    function methods:SetPoint(...) self.point = { ... } end
    function methods:ClearAllPoints() self.point = nil end
    function methods:SetText(text) self.text = text end
    function methods:SetFormattedText(fmt, ...) self.text = string.format(fmt, ...) end
    function methods:GetText() return self.text end
    function methods:SetMaxBytes(bytes) self.maxBytes = bytes end
    -- Blizzard's Slider: SetValue runs OnValueChanged when the value changes.
    function methods:SetMinMaxValues(low, high) self.low, self.high = low, high end
    function methods:SetValue(value)
        if self.low and type(value) == "number" then value = math.max(self.low, math.min(self.high, value)) end
        local old = self.value
        self.value = value
        if old ~= value and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value, false) end
    end
    function methods:GetValue() return self.value end
    function methods:SetScrollChild(child) self.scrollChild = child end
    function methods:GetScrollChild() return self.scrollChild end
    function methods:CreateFontString() return Widget("FontString") end
    function methods:CreateTexture() return Widget("Texture") end
    function methods:IsForbidden() return false end
    function methods:SetEnabled(value) self.enabled = value == true end
    function methods:IsEnabled() return rawget(self, "enabled") ~= false end
    local events = {}
    function methods:RegisterEvent(event) events[event] = true end
    function methods:UnregisterEvent(event) events[event] = nil end
    function methods:IsEventRegistered(event) return events[event] == true end
    setmetatable(w, { __index = function(_, key)
        if methods[key] then return methods[key] end
        -- A square bar clears its cached shape. It is an optional number, never a method.
        if key == "panelShape" then return nil end
        return function() end
    end })
    local function Region() return setmetatable({}, { __index = function() return function() end end }) end
    -- OptionsSliderTemplate's labels.
    w.Low, w.High, w.Text = Region(), Region(), Region()
    return w
end
H.Widget = Widget

local function TocFiles(root)
    local toc = assert(io.open(root .. "/MSUF_Suite/MSUF_Suite_Mainline.toc", "rb"))
    local text = toc:read("*a"):gsub("\r", "")
    toc:close()
    local files = {}
    for line in text:gmatch("[^\n]+") do
        line = line:match("^%s*(.-)%s*$")
        if line ~= "" and line:sub(1, 1) ~= "#" then files[#files + 1] = (line:gsub("\\", "/")) end
    end
    return files
end

-- options: root (required), forever, msuf (MSUF_NS: LOCALE and L for a locale
-- pack), uiHeight, addons (enable state by name),
-- frameFactory() (the frame profile MSUF's import creates), afterImport(name,
-- profile) (MSUF's runtime apply after the import).
function H.Setup(options)
    H.reported, H.chat, H.combat = {}, {}, false
    -- Every look at the clock is a second later, so no two clicks of a test are a double-click.
    local now = 0
    GetTime = function() now = now + 1 return now end
    GetTimePreciseSec = function() return GetTime() end
    securecallfunction = function(callback, ...)
        local results = { pcall(callback, ...) }
        if not results[1] then
            H.reported[#H.reported + 1] = tostring(results[2])
            return
        end
        return unpack(results, 2, table.maxn(results))
    end
    MSUF_NS = options.msuf or {}
    WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
    GameEvent = options.forever and { RegisterCamelotEvents = function() end } or nil
    SlashCmdList = {}
    InCombatLockdown = function() return H.combat end
    UnitAffectingCombat = function() return H.combat end
    UnitClass = function() return "Warrior", "WARRIOR" end
    C_ClassColor = { GetClassColor = function() return { r = 0.78, g = 0.61, b = 0.43 } end }
    UnitGUID = function() return "Player-1-0001" end
    UnitName = function() return "Tester" end
    GetRealmName = function() return "Realm" end
    GetServerTime = function() return 1000 end
    GetMoney = function() return 0 end
    C_EventUtils = { IsEventValid = function() return true end }
    EventUtil = { ContinueOnAddOnLoaded = function() end }
    local nativeCVars = {}
    C_CVar = {
        GetCVar = function(key) return nativeCVars[key] or "0" end,
        SetCVar = function(key, value) nativeCVars[key] = tostring(value) end,
    }
    -- Work the client runs on a later frame; H.RunTimers() is that frame.
    H.timers = {}
    C_Timer = {
        After = function(_, run) H.timers[#H.timers + 1] = { run = run } end,
        NewTimer = function(_, run)
            local timer = { run = run }
            function timer:Cancel() self.run = nil end
            H.timers[#H.timers + 1] = timer
            return timer
        end,
    }
    CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    IsMacClient = function() return false end
    -- Setup asks each module's client requirement (Forever's Auto-uprank reads the spell book).
    C_SpellBook = {}
    -- Storage packs unused profiles on a later frame, outside encounters.
    C_InstanceEncounter = { IsEncounterInProgress = function() return false end }
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) H.chat[#H.chat + 1] = message end }
    Enum = {}
    hooksecurefunc = function() end
    IsLoggedIn = function() return true end
    ReloadUI = function() end
    PlaySound = function() end
    CreateFrame = function(kind, name, parent)
        local w = Widget(kind)
        w.parent = parent
        if kind == "ScrollFrame" then w.ScrollBar = Widget("EventFrame") end
        if name then _G[name] = w end
        return w
    end
    UIParent = Widget("Frame")
    UIParent.height = options.uiHeight or 1440
    UIParent.width = options.uiWidth or 2560
    UIParent:SetScale(options.uiScale or 1)
    GetPhysicalScreenSize = function()
        return options.physicalWidth or UIParent:GetWidth(), options.physicalHeight or UIParent:GetHeight()
    end
    UISpecialFrames = {}
    GameTooltip = Widget("GameTooltip")
    EventRegistry = { TriggerEvent = function() end }
    H.addons, H.loaded = options.addons or {}, {}
    C_AddOns = {
        DoesAddOnExist = function(name) return H.addons[name] ~= nil end,
        GetAddOnEnableState = function(name) return H.addons[name] and 2 or 0 end,
        IsAddOnLoaded = function(name) return H.loaded[name] or false end,
        GetAddOnMetadata = function() return "1.0" end,
        LoadAddOn = function(name)
            local support = dofile(options.root .. "/tools/tests/suite_test_support.lua")
            if support.LoadLocaleAddon(options.root, name) then
                H.loaded[name] = true
                return true
            end
            -- The setup presets ship with the Suite; addons = { MSUF_Suite_Presets = false } removes them.
            if H.addons[name] ~= false and support.LoadPresetsAddon(options.root, name) then
                H.loaded[name] = true
                return true
            end
            if name == "MSUF_Suite_Skin" and H.addons[name] and H.skin then
                _G.MapkoSkin = H.skin
                H.loaded[name] = true
                return true
            end
            return false, "MISSING"
        end,
    }
    -- MSUF's codec: every bundled Suite string decodes to a minimal valid Suite profile.
    MSUF_EncodeCompactTable = function(value)
        local source = value and value.kind == "all" and value.payload and value.payload.saved
        return source and "MSUF3:fitted:" .. source or "MSUF3:x"
    end
    MSUF_TryDecodeCompactString = function(text)
        if type(text) ~= "string" or text:sub(1, 6) ~= "MSUF3:" then return nil end
        return { addon = "MSUF_Suite", format = 1, kind = "all", payload = H.SampleFrames(text),
            profile = { suite = { schema = 1, revision = 0, modules = {} } } }
    end
    -- MSUF: its profile store, the scale API and the transactional import.
    MSUF_GlobalDB = { profiles = { Default = { general = {} } } }
    MSUF_ActiveProfile = "Default"
    MSUF_DB = MSUF_GlobalDB.profiles.Default
    MSUF_ResetGlobalUiScale = function() end
    MSUF_ApplyMsufScale = function() end
    MSUF_SetGlobalUiScale = function() end
    H.appliedScales = {}
    MSUF_HostAPI = { version = 1, SetResourceStack = function() return false, false end,
        ApplyUIScaleProfile = function(spec)
            H.appliedScales[#H.appliedScales + 1] = spec
            return true
        end }
    MSUF_Profiles_ExportSelectionToString = function() return "MSUF3:frames" end
    MSUF_Profiles_ImportIntoNewProfile = function(name)
        local profile = options.frameFactory and options.frameFactory() or { general = {} }
        profile.general = profile.general or {}
        MSUF_GlobalDB.profiles[name] = profile
        MSUF_ActiveProfile, MSUF_DB = name, profile
        if options.afterImport then options.afterImport(name, profile) end
        return true
    end
    MSUF_SwitchProfile = function(name)
        if not MSUF_GlobalDB.profiles[name] then return false end
        MSUF_ActiveProfile, MSUF_DB = name, MSUF_GlobalDB.profiles[name]
        local suite = _G.MSUFSuite
        if suite and suite.OnMSUFProfileChanged then suite.OnMSUFProfileChanged(name, "PROFILE_SWITCH") end
        return true
    end
    MSUF_DeleteProfile = function(name)
        MSUF_GlobalDB.profiles[name] = nil
        local suite = _G.MSUFSuite
        if suite and suite.OnMSUFProfileLifecycle then suite.OnMSUFProfileLifecycle("delete", name) end
        return true
    end
    MSUF_GetDefaultProfileForNewCharacters = function() return options.default end
    MSUF_SetDefaultProfileForNewCharacters = function() return true end
    local Suite = {}
    for _, file in ipairs(TocFiles(options.root)) do
        if file:match("%.lua$") then assert(loadfile(options.root .. "/MSUF_Suite/" .. file))("MSUF_Suite", Suite) end
        if file == "Core/Installer.lua" then break end
    end
    _G.MSUFSuite = Suite
    assert(Suite.Database.Initialize(nil, nil))
    Suite.RootDB.installation = { revision = 3, status = "pending" }
    return Suite
end

-- A Suite skin engine: its profile store and ProfileIO.
-- The engine's profiles always carry every color (Database.SanitizeProfile fills them).
local function White() return setmetatable({}, { __index = function() return { 1, 1, 1, 1 } end }) end
function H.FakeSkin(profiles, active)
    local root = { profiles = profiles or { Default = { enabled = true } }, activeProfile = active or "Default" }
    local DB = {}
    function DB.GetRoot() return root end
    function DB.GetActiveProfileName() return root.activeProfile end
    function DB.GetProfile(name) return root.profiles[name] end
    function DB.SetProfile(name, profile) root.profiles[name] = profile; return true, name end
    function DB.CreateProfile(name, copy)
        if root.profiles[name] then return false, "profile-exists" end
        root.profiles[name] = { enabled = true, copied = copy == true }
        return true, name
    end
    function DB.SetActiveProfile(name)
        if not root.profiles[name] then return false, "missing-profile" end
        root.activeProfile = name
        return true, name
    end
    function DB.DeleteProfile(name)
        if not root.profiles[name] then return false, "missing-profile" end
        root.profiles[name] = nil
        return true, name
    end
    H.skin = {
        addonName = "MSUF_Suite_Skin", root = root, Database = DB,
        EnsureDatabaseReady = function() end,
        GetAPI = function() return nil end,
        ProfileIO = {
            ExportProfile = function() return "MSKIN1:x" end,
            PrepareProfile = function() return { enabled = true, icons = {}, theme = { look = "custom", colors = White() }, geometry = { radius = 4 } } end,
        },
        LookPresets = setmetatable({}, { __index = function(_, key) return key and { description = key } or nil end }),
        Theme = { StyleProfile = function(profile, look)
            if not profile.theme then return true end
            profile.theme.look, profile.geometry.radius, profile.theme.colors = look, 4, White()
            return true
        end },
        -- STYLE > Shapes hands every loaded engine its window and control shapes (Square: unchanged).
        Geometry = { SetSuiteShapes = function() return false end, Resolve = function() return {} end, ConfigureShape = function() end },
    }
    return H.skin
end

-- The screen frames until nothing is scheduled any more.
function H.RunTimers()
    for _ = 1, 200 do
        local timer = table.remove(H.timers, 1)
        if not timer then return end
        if timer.run then timer.run() end
    end
    error("the scheduled work never ends")
end

-- The first page's choice: "quick", "full", "import" or "existing".
function H.Way(frame, way)
    for _, tile in ipairs(frame.ways) do
        if tile:IsShown() and tile.way == way then
            tile.scripts.OnClick(tile)
            return H.RunTimers()
        end
    end
    error("the first page does not offer " .. way)
end

function H.Open(Suite, ...)
    assert(Suite.Installer.Open(...))
    local frame = assert(_G.MSUFSuiteInstallFrame, "the installer window is missing")
    if frame.ways[1]:IsShown() and Suite.Installer.state.page == 1 then H.Way(frame, "full") end
    H.RunTimers()
    return frame
end

-- The full setup: Continue through the pages to the review page, then Install.
function H.Install(Suite)
    local frame = H.Open(Suite)
    for _ = 1, 5 do frame.next.scripts.OnClick() end
    frame.next.scripts.OnClick()
    return frame
end

-- A click the player can make.
function H.Click(button)
    assert(button:IsVisible() and button:IsEnabled(), "the player cannot click this button")
    button.scripts.OnClick(button)
end

function H.Equal(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for key, value in pairs(a) do if not H.Equal(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

-- Opens the setup on one of its ways. H.Setup's window shows without its OnShow, which asks for the combat event.
function H.Begin(Suite, way)
    assert(Suite.Installer.Open())
    local frame = _G.MSUFSuiteInstallFrame
    frame.scripts.OnShow(frame)
    H.Way(frame, way)
    return frame
end

-- The client's combat start: the lockdown, then the event for a window that asked for it.
function H.StartCombat(frame)
    H.combat = true
    if frame:IsEventRegistered("PLAYER_REGEN_DISABLED") then frame.scripts.OnEvent(frame, "PLAYER_REGEN_DISABLED") end
end

-- Every saved profile by content, what is in use, the setup's page and whether the character has its setup.
function H.Saved(Suite)
    local DB, Copy, modules = Suite.Database, Suite.CopyValue, {}
    for name in pairs(Suite.RootDB.profiles) do modules[name] = Copy(DB.GetProfile(name).suite.modules) end
    return { frames = Copy(MSUF_GlobalDB.profiles), modules = modules, active = MSUF_ActiveProfile,
        suite = DB.GetActiveProfileName(), page = Suite.Installer.state.page,
        status = DB.GetCharacterInstallationStatus(), installation = Copy(Suite.RootDB.installation) }
end

-- MSUF frames with the fields the fitters of all ten presets read; saved tells one sample from another.
function H.SampleFrames(saved)
    local general = { barMode = "dark", darkBarGray = .2, menuFontKey = "GLOBAL", _fontScopeKey = "shared",
        castbarFocusBarHeight = 14, castbarFocusOffsetY = -20, bossCastbarHeight = 12,
        castbarPlayerOffsetY = -200, castbarPlayerBarHeight = 16 }
    local frames = { saved = saved, general = general, bars = { classPowerWidth = 340, classPowerHeight = 6 },
        auras3 = { perUnit = {} } }
    for index, key in ipairs({ "player", "target", "targettarget", "focus", "pet", "boss", "arena" }) do
        frames[key] = { healthColorMode = "DARK", portraitMode = "OFF", nameFontSize = 12, width = 200 + index, height = 30,
            offsetX = index, offsetY = -index }
        frames.auras3.perUnit[key] = { layout = {}, layoutShared = {} }
        frames.auras3.perUnit["boss" .. index] = { layout = {}, layoutShared = {} }
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }) do
        frames[key] = { gfBarMode = "GLOBAL", enabled = true, width = 120, height = 40, spacing = 2, offsetX = 1, offsetY = 2 }
    end
    return frames
end

-- Texts a player can paste. The bundle and the module turn chat off; the bundle and the frames carry the name Friend.
-- PART holds MSUF's unit frames only, SKINNED is the bundle with its skin, OLD one of the first bundles, and BARS holds
-- the action bars.
H.BUNDLE, H.FRAMES, H.MODULE = "MSUFS2:MSUF3:friend\nMSUFM1:MSUF3:modules", "MSUF3:friend", "MSUFM2:MSUF3:chat"
H.PART, H.BARS = "MSUF3:part", "MSUFM2:MSUF3:bars"
H.SKINNED, H.OLD = H.BUNDLE:gsub("MSUFS2", "MSUFS3") .. "\nMSKIN1:x", "MSUFS1:MSUF3:friend\nMSKIN1:old"

-- After H.Setup: a codec for the texts above and everything it encoded itself. Any other text is a shipped preset
-- with sample frames and no module settings of its own.
function H.UseCodec(Suite)
    local revision, chat, serial = Suite.Suite.MigrationRevision, { enabled = false }, 0
    local texts = {
        ["MSUF3:friend"] = { addon = "MSUF", kind = "all", profile = "Friend", payload = H.SampleFrames("friend") },
        ["MSUF3:part"] = { addon = "MSUF", kind = "unitframe", payload = H.SampleFrames("part") },
        ["MSUF3:modules"] = { addon = "MSUF_Suite", format = 1,
            profile = { suite = { schema = 1, revision = revision, modules = { chat = chat } } } },
        ["MSUF3:old"] = { addon = "MidnightSkin", format = 1, kind = "profile",
            payload = { suite = { schema = 1, revision = revision, modules = { chat = chat } } } },
        ["MSUF3:bars"] = { addon = "MSUF_Suite", format = 2, module = "actionbars", revision = revision, settings = {} },
        ["MSUF3:chat"] = { addon = "MSUF_Suite", format = 2, module = "chat", revision = revision, settings = chat },
    }
    MSUF_TryDecodeCompactString = function(text)
        if type(text) ~= "string" or text:sub(1, 6) ~= "MSUF3:" then return nil end
        if texts[text] then return Suite.CopyValue(texts[text]) end
        return { addon = "MSUF_Suite", format = 1, kind = "all", payload = H.SampleFrames("preset"),
            profile = { suite = { schema = 1, revision = revision, modules = {} } } }
    end
    MSUF_EncodeCompactTable = function(value)
        serial = serial + 1
        texts["MSUF3:encoded" .. serial] = Suite.CopyValue(value)
        return "MSUF3:encoded" .. serial
    end
    MSUF_Profiles_ExportSelectionToString = function()
        return MSUF_EncodeCompactTable({ addon = "MSUF", kind = "all", payload = MSUF_DB })
    end
end

-- After H.UseCodec: MSUF's import creates the profile, tells the Suite and switches; H.refuse is its reason not to.
-- staged: as a current MSUF, which prepares for four frames first. An older one imports in one step.
function H.UseImport(Suite, staged)
    H.refuse = nil
    MSUF_Profiles_ImportIntoNewProfile = function(name, text)
        if H.refuse then return false, H.refuse end
        MSUF_GlobalDB.profiles[name] = MSUF_TryDecodeCompactString(text).payload
        Suite.OnMSUFProfileLifecycle("create", name)
        return MSUF_SwitchProfile(name)
    end
    if not staged then return end
    function MSUF_HostAPI.Profiles_BeginImport(text, name)
        local job = { completed = 0, total = 5 }
        function job:Step()
            if H.refuse and self.completed == 2 then return true, false, H.refuse end
            self.completed = self.completed + 1
            -- MSUF leaves the macros of a text with the import that asked for them.
            local transfer = H.host and H.host.ProfileMacroTransfer
            if transfer and self.completed == 2 then transfer.incoming = H.macros end
            if self.completed < self.total then return false end
            return true, MSUF_Profiles_ImportIntoNewProfile(name, text)
        end
        function job:Preview()
            local envelope = MSUF_TryDecodeCompactString(text)
            return envelope.payload, envelope.profile, envelope.kind
        end
        return job
    end
end

-- MSUF's own transfer of key bindings, macros and the Edit Mode layout, as its Profiles page uses it. H.host.MSUF2
-- keeps the answers, H.asked is its question about the macros, H.made the macros the player got.
function H.UseTransfer(root, Suite)
    H.macros, H.made, H.asked, H.editMode, H.otherProfile = nil, {}, nil, false, false
    local menu = { Tr = function(text) return text end, Format = string.format, BlockCombatAction = function() return H.combat end }
    H.reviews = 0
    menu.ProfileWorkbenchUI = { ImportChanged = function() H.reviews = H.reviews + 1 end }
    function menu.ShowPrompt(_, spec)
        H.asked = spec
        return { SetFrameStrata = function(_, strata) spec.strata = strata end }
    end
    H.host = { MSUF2 = menu, Util = { IsSecret = function() return false end, InCombat = function() return H.combat end },
        Client = {}, SuiteLink = { Profiles = function() return Suite.API and Suite.API.Profiles or H.suiteProfiles end },
        ProfileRuntime = { Identity = function() return 1 end, IsCurrentIdentity = function() return not H.otherProfile end },
        Chat = function() end, RunEach = function(list, run, ...) for key, value in ipairs(list) do run(key, value, ...) end end,
        Require = function(name) return function(on) if name:find("SetImport") then H.editMode = on end end end }
    Constants = Constants or {}
    Constants.MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 }
    GetNumMacros = function() return 0, 0 end
    GetMacroInfo = function() end
    CreateMacro = function(name, _, _, character)
        H.made[#H.made + 1] = name
        return (character and 120 or 0) + #H.made
    end
    H.suiteProfiles = { CaptureBindings = function() end, OfferBindings = function() end, Available = function() return true end }
    assert(loadfile(root .. "/../MidnightSimpleUnitFrames-8.0/MidnightSimpleUnitFrames_Options/Shell/Menu2/Public/MSUF_Menu2_Profiles_Transfer.lua"))(
        "MidnightSimpleUnitFrames_Options", H.host)
    return menu.ProfileTransfer
end

return H
