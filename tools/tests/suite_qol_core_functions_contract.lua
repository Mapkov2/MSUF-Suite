-- Quality of Life tools that use a function of the Suite core, on both clients. The complete real core, shared runtime
-- and Quality of Life addon load on MSUF 8.0: MSUFSuite and its module controller are two tables, as in the client, and
-- hand-made fixture tables cannot show that a tool asks the wrong one.
local root = assert(arg[1], "suite root required")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local World = assert(loadfile(host .. "/tools/tests/client_world.lua"), "an MSUF 8.0 checkout is required")()
local function Noop() end

local function Client(flavor)
    local world = World.New(host, flavor)
    local env, client = world.env, world.client
    -- MSUF's options are load on demand and stay out.
    world:LoadGraph("MidnightSimpleUnitFrames", World.Graph(world.root, World.CoreTOC(client.tocSuffix), "enUS",
        client.isForever and "camelot" or nil), world.core)
    assert(not world:FirstFailure(), "MSUF did not load")
    -- The client fixtures of the test support become globals of this world.
    local Support = setfenv(assert(loadfile(root .. "/tools/tests/suite_test_support.lua")), env)()
    local C = { flavor = flavor, env = env, locked = false, said = {}, slash = Support.SlashRegistry(),
        dialogs = Support.StaticPopups(), clock = Support.Clock() }
    function C.Fire(...) return world:FireEvent(...) end
    env.NUM_BAG_SLOTS, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4, 5
    env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) C.said[#C.said + 1] = text end }
    env.C_ChatInfo = { InChatMessagingLockdown = function() return C.locked end }
    local loaded = {}
    local function Load(addon)
        if loaded[addon] then return true end
        loaded[addon] = true
        local namespace = {}
        for _, file in ipairs(Support.TocFiles(root, addon)) do
            local path = root .. "/" .. addon .. "/" .. file
            if path:find("%.lua$") then assert(world:LoadFile(path, addon, namespace)) end
        end
        return true
    end
    env.C_AddOns = { LoadAddOn = Load, GetAddOnMetadata = Noop, GetNumAddOns = function() return 0 end,
        IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end, GetAddOnEnableState = function() return 2 end }
    Load("MSUF_Suite")
    local NS = env.MSUFSuite
    assert(NS.Database.Initialize(nil), "the Suite profile did not initialize")
    C.S = NS.Suite
    for _, id in ipairs(C.S.order) do C.S.Config(id).enabled = false end
    C.S.Start()
    Load("MSUF_Suite_Modules")
    -- The list window has its own contracts; here only what a tool hands it counts.
    C.S.ToolListWindow = { Open = function(_, spec) C.window = spec end, Refresh = Noop, Close = Noop }
    return C
end

-- /msufrolls <item> and "Start roll" open a round that counts the group's /roll results for 30 seconds. While the client
-- locks chat those lines cannot be read: no round starts, and a line of that time does not count.
local function ManualRolls(C)
    local env, S = C.env, C.S
    env.RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
    env.GetNumGroupMembers = function() return 2 end
    env.UnitFullName = function(unit) return unit == "player" and "Marco" or "Roller" end
    assert(S.Set("manualRolls", "enabled", true))
    local rolls = S.instances.manualRolls
    local function Said(text)
        return assert(C.said[#C.said], "nothing was said"):find(text, 1, true) ~= nil
    end
    local function Counted(line)
        C.Fire("CHAT_MSG_SYSTEM", line)
        return C.window and #C.window.rows(rolls) or 0
    end

    C.locked = true
    assert(C.slash.Type("/msufrolls Big Sword"), "the command is missing")
    assert(Said("A roll round cannot start while system chat is restricted here."), "a refused round does not say why")
    assert(Counted("Roller rolls 46 (1-100)") == 0 and not rolls.running, "a round started while the client locks chat")

    C.locked = false
    assert(C.slash.Type("/msufrolls Big Sword"))
    assert(Said("Roll now for Big Sword.") and C.window.title == "Manual rolls", "the command did not start a round")
    assert(Counted("Roller rolls 46 (1-100)") == 1, "a group member's roll did not count")
    C.locked = true
    assert(Counted("Marco rolls 90 (1-100)") == 1, "a line counted while the client locks chat")
    C.locked = false
    C.clock.Advance(31)
    assert(Said("Highest roll for Big Sword: Roller (46)"), "the round did not end after 30 seconds")

    C.window.actions[1].run(rolls)
    local question = assert(C.dialogs.Last("GENERIC_INPUT_BOX"), "Start roll does not ask for the item")
    question:GetEditBox():SetText("Big Axe")
    C.dialogs.Accept(question)
    assert(Said("Roll now for Big Axe.") and Counted("Marco rolls 90 (1-100)") == 1, "Start roll did not start a round")
    assert(S.Set("manualRolls", "enabled", false))
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local C = Client(flavor)
    ManualRolls(C)
end
print("ok Quality of Life tools reach the core's functions on both clients")
