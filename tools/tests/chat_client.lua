-- The whole Chat module on the real Suite core, module runtime and MSUF host, in the host's offline client
-- (tools/tests/client_world.lua). For contracts that need every Suite table to be the one players run: a table
-- written out in a test can offer a function the real one lacks, and then hides the call that fails.
local Fixture = {}

local function Pack(...) return { n = select("#", ...), ... } end

-- Blizzard's message window (Blizzard_SharedXML/ScrollingMessageFrame.lua and CircularBuffer.lua, the same files on
-- Retail and WoW Forever): the newest line comes last, back-filled lines go behind the oldest one while there is
-- room, and a predicate that raises is reported and keeps its line.
local function MessageWindow(frame, isolated, limit)
    local lines = {}
    frame.lines = lines
    function frame:GetMaxLines() return limit end
    function frame:GetNumMessages() return #lines end
    function frame:GetMessageInfo(index)
        local line = lines[index]
        if line then return unpack(line, 1, line.n) end
    end
    function frame:AddMessage(...)
        if #lines >= limit then table.remove(lines, 1) end
        lines[#lines + 1] = Pack(...)
    end
    function frame:BackFillMessage(...)
        if #lines < limit then table.insert(lines, 1, Pack(...)) end
    end
    function frame:RemoveMessagesByPredicate(predicate)
        for index = #lines, 1, -1 do
            if isolated(predicate, unpack(lines[index], 1, lines[index].n)) then table.remove(lines, index) end
        end
    end
    function frame:TransformMessages(predicate, transform)
        for index, line in ipairs(lines) do
            if isolated(predicate, unpack(line, 1, line.n)) then
                lines[index] = Pack(isolated(transform, unpack(line, 1, line.n)))
            end
        end
    end
end

-- A logged-in client of one flavor ("Mainline" is Retail) with every Suite module off. `Secret(kind)` makes a value
-- as strict as the client's secret ones, `reported` holds the Lua errors the player would see.
function Fixture.New(root, flavor)
    local host = root .. "/../MidnightSimpleUnitFrames-8.0"
    local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
    local Secrets = dofile(host .. "/tools/tests/classpower_secrets.lua")
    local World = assert(loadfile(host .. "/tools/tests/client_world.lua"))()
    Secrets.Install()
    local world = World.New(host, flavor)
    local env = world.env
    local client = { env = env, reported = {}, namespaces = {}, titles = {}, Secret = Secrets.New }
    env.issecretvalue = Secrets.IsSecret
    world:Boot()
    local failure = world:FirstFailure()
    assert(failure == nil, "MSUF did not boot: " .. tostring(failure and failure.message))

    -- securecallfunction and the call of a post-hook: an error is reported and the caller goes on.
    local function Isolated(fn, ...)
        local arguments = Pack(...)
        local results = Pack(xpcall(function() return fn(unpack(arguments, 1, arguments.n)) end, debug.traceback))
        if results[1] then return unpack(results, 2, results.n) end
        client.reported[#client.reported + 1] = results[2]
    end
    env.securecall, env.securecallfunction = Isolated, Isolated
    env.hooksecurefunc = function(target, name, hook)
        if type(target) == "string" then target, name, hook = env, target, name end
        local native = target[name]
        target[name] = function(...)
            native(...)
            Isolated(hook, ...)
        end
    end
    -- The world answers a global it does not know with a stand-in. These have no value in the client until a window,
    -- a drag or a selection gives them one.
    local names = getmetatable(env)
    local Unknown = names.__index
    function names.__index(globals, key)
        if key == "MOVING_CHATFRAME" or type(key) == "string" and key:find("^ChatFrame%d") then return nil end
        return Unknown(globals, key)
    end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.Constants = setmetatable({ ChatFrameConstants = { MaxChatWindows = 10 } }, { __index = env.Constants })
    env.CHAT_FRAMES, env.ChatTypeInfo, env.ChatFrameUtil = {}, {}, setmetatable({}, { __index = World.Stub })
    local handlers = {}
    env.LinkUtil = {
        RegisterLinkHandler = function(kind, handler) handlers[kind] = handler end,
        IsLinkHandlerRegistered = function(kind) return handlers[kind] ~= nil end,
    }
    env.GetChatWindowInfo = function(id) return client.titles[id] or "", 14 end
    env.FCF_IsChatWindowIndexActive = function(id) return client.titles[id] ~= nil end
    local methods = world.widgets.Methods
    function methods:HasFocus() return self.focused == true end
    function methods:SetPassThroughButtons() end

    local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
    local function Load(addon)
        if loaded[addon] then return true end
        loaded[addon], client.namespaces[addon] = true, {}
        for _, file in ipairs(Support.TocFiles(root, addon)) do
            local ok, why = world:LoadFile(root .. "/" .. addon .. "/" .. file, addon, client.namespaces[addon])
            assert(ok, addon .. "/" .. file .. ": " .. tostring(why))
        end
        return true
    end
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        GetNumAddOns = function() return 0 end,
        GetAddOnEnableState = function() return 2 end,
        IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        LoadAddOn = Load,
    }
    Load("MSUF_Suite")
    client.NS, client.S = env.MSUFSuite, env.MSUFSuite.Suite
    assert(client.NS.Client.isForever == (flavor == "Forever"), "the Suite did not recognize " .. flavor)
    assert(client.NS.Database.Initialize(nil), "the Suite database did not initialize")
    for _, id in ipairs(client.S.order) do client.S.Config(id).enabled = false end
    client.S.Start()

    local dock = env.CreateFrame("Frame", "GeneralDockManager", env.UIParent)
    dock.DOCKED_CHAT_FRAMES = {}
    env.GENERAL_CHAT_DOCK = dock
    -- One of the player's docked chat windows with its tab, input box and button column. titles[id] is its name.
    function client:Window(id, title)
        local name = "ChatFrame" .. id
        local frame = env.CreateFrame("ScrollingMessageFrame", name, env.UIParent)
        MessageWindow(frame, Isolated, 128)
        frame.buttonFrame = env.CreateFrame("Frame", name .. "ButtonFrame", frame)
        frame.editBox = env.CreateFrame("EditBox", name .. "EditBox", frame)
        function frame:GetID() return id end
        function frame:GetName() return name end
        function frame.buttonFrame:GetName() return name .. "ButtonFrame" end
        local tab = env.CreateFrame("Button", name .. "Tab", env.UIParent)
        tab.Text = tab:CreateFontString()
        env[name], env[name .. "Tab"], env[name .. "EditBox"] = frame, tab, frame.editBox
        self.titles[id], frame.isDocked = title, 1
        env.CHAT_FRAMES[#env.CHAT_FRAMES + 1] = name
        dock.DOCKED_CHAT_FRAMES[#dock.DOCKED_CHAT_FRAMES + 1] = frame
        if not dock.selected then
            dock.selected, env.SELECTED_CHAT_FRAME, env.SELECTED_DOCK_FRAME = frame, frame, frame
        end
        return frame
    end
    -- An event with everything that waits for the next frame.
    function client:Fire(...)
        world:FireEvent(...)
        world.widgets:RunTimers()
    end
    -- One setting as the options page writes it, applied.
    function client:Set(id, key, value)
        assert(self.S.Set(id, key, value), id .. "." .. key .. " was refused")
        world.widgets:RunTimers()
    end
    return client
end

return Fixture
