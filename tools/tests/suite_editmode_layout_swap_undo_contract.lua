-- The Cooldown Manager swaps its bar layout with the specialization, also while MSUF Edit Mode is open. States captured
-- before the swap must not write the other specialization's layout, but they are no reason to refuse: a move of the
-- minimap or of an MSUF frame, made before or after the swap, still undoes, and Discard ends without a warning.
-- Runs MSUF 8.0's Edit Mode and history with the Suite's core and movers on both clients.
local root = assert(arg[1], "repository root required"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local World = assert(loadfile(host .. "/tools/tests/client_world.lua"))()
local CDM, MAP = "cooldownManager", "external:msufsuite.minimap:map"

local function Open(flavor)
    local world = World.New(host, flavor)
    world.env.MAX_BOSS_FRAMES = 5
    world:Boot()
    local failure = world:FirstFailure()
    assert(not failure, failure and failure.message)
    local env, core, loaded = world.env, world.core, { MidnightSimpleUnitFrames = true }
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.C_AddOns = {
        GetAddOnMetadata = function() return nil end, GetNumAddOns = function() return 0 end,
        IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    }
    core.PublicGlobals.MSUF_InitProfiles()
    local function Load(addon)
        local ns = {}
        for line in io.lines(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc") do
            line = line:match("^%s*(.-)%s*$")
            if line ~= "" and line:sub(1, 1) ~= "#" then
                local ok, why = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, ns)
                assert(ok, tostring(why))
            end
        end
        loaded[addon] = true
    end
    Load("MSUF_Suite")
    local Suite = env.MSUFSuite
    assert(Suite.Database.Initialize(nil))
    Suite.Suite.Normalize(Suite.DB)
    assert(Suite.ProfileVariants.Register())
    Load("MSUF_Suite_Modules")
    return env, core, Suite.Suite
end

local function Session(flavor)
    local env, core, S = Open(flavor)
    local em, H, api, warnings = env.MSUF_EM2, core.History, env.MSUF_EditModeAPI, {}
    core.Chat = function(_, text) warnings[#warnings + 1] = tostring(text) end
    S.Apply = function() return true end
    for id, elementID in pairs({ minimap = "map", [CDM] = "ess" }) do
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        frame:SetSize(100, 100)
        frame:SetPoint("CENTER")
        S.states[id].active, S.Config(id).enabled = true, true
        assert(S.RegisterOwnedMover(id, elementID, { label = id, xKey = id == CDM and "ess_x" or "x",
            yKey = id == CDM and "ess_y" or "y", getFrame = function() return frame end, quickPosition = false }))
    end
    local map, bars = S.Config("minimap"), S.Config(CDM)
    map.x, bars.ess_x = -20, 100
    api._BeginSession(true)
    assert(H.StartHistorySession("edit_mode"))
    api._NotifySessionStarted()
    em.State.IsActive, em.State.GetProvider = function() return true end, function() return "msuf" end
    local s = { warnings = warnings }
    function s.Map() return S.Config("minimap").x end
    function s.MoveMap() assert(em.ExternalElements.Nudge(MAP, 30, 0) and s.Map() == 10, "the minimap did not move") end
    function s.Player() return env.MSUF_DB.player.offsetX end
    function s.MovePlayer()
        assert(em.Undo.BeginChange("unit", "player", "Move") == true)
        env.MSUF_DB.player.offsetX = s.Player() + 40
        em.Undo.CommitChange()
    end
    -- CooldownManager/Settings.lua SpecPositions: the states go stale, the settings follow a frame later.
    function s.Swap()
        S.InvalidateEditStates(CDM)
        assert(S.SetMany(CDM, { ess_x = -300 }))
    end
    s.Undo = em.Undo.DoUndo
    function s.Discard() -- MSUF_EditMode_State.lua CancelAll
        local restored, discarded = H.CancelHistorySurface("edit_mode", true, true)
        H.EndHistorySession("edit_mode")
        api._EndSession("discard", discarded)
        return restored
    end
    return s
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local function Check(ok, what, s)
        if not ok then error(flavor .. ": " .. what .. (s.warnings[1] and " (" .. s.warnings[1] .. ")" or ""), 2) end
    end
    local s = Session(flavor)
    local player = s.Player()
    s.MoveMap()
    s.Swap()
    s.MovePlayer()
    Check(s.Undo() == true and s.Player() == player, "a player frame moved after the swap did not undo", s)
    Check(s.Undo() == true and s.Map() == -20, "a minimap moved before the swap did not undo", s)
    s.MoveMap()
    s.Swap()
    Check(s.Discard() and s.Map() == -20 and #s.warnings == 0, "Discard after the swap", s)
end
print("suite edit mode layout swap undo: ok")
