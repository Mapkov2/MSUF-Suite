-- A detached addon button is Edit Mode layout: dropping it, swapping two and Detach or Collect are one undo step each.
-- Written without one, the next unrelated step took the move along and its Undo put the button back.
local root = assert(arg[1], "repository root required"):gsub("\\", "/")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local World = dofile(root .. "/tools/tests/suite_search_world.lua")
local ALPHA, BETA = "LibDBIcon10_Alpha", "LibDBIcon10_Beta"

for _, client in ipairs({ "Mainline", "Forever" }) do
    local function check(value, message) if not value then error(client .. ": " .. message, 0) end end

    -- The drawer's writes, each inside one open change of MSUF's Edit Mode undo service.
    local W = H.New(root, client)
    W.UIParent.center = { 683, 384 }
    local S = W.S
    local function Place(name)
        local position = S.ModuleState("minimap").detachedButtons[name]
        return position and ("%d,%d"):format(position.x, position.y) or "drawer"
    end
    local function Both() return Place(ALPHA) .. " " .. Place(BETA) end
    local steps, before = {}, nil
    W.G.MSUF_EM2.Undo = {
        BeginChange = function(category, key, action)
            check(before == nil, "a change began inside another one")
            before = Both()
            steps[#steps + 1] = { name = category .. ":" .. key .. ":" .. action }
            return true
        end,
        CommitChange = function()
            local step = steps[#steps]
            step.before, step.after, before = before, Both(), nil
            return true
        end,
    }
    local function Step(name, from, to)
        local step = steps[#steps] or {}
        check(#steps == 1 and step.name == name and step.before == from and step.after == to and Both() == to,
            ("%s is not one step from %s to %s (%d steps, now %s)"):format(name, from, to, #steps, Both()))
        steps[1] = nil
    end
    local alpha, beta = W.Button(ALPHA, W.map, 31, 31), W.Button(BETA, W.map, 31, 31)
    H.Enable(W, { captured = true })
    S.ModuleState("minimap").detachedButtons = { [ALPHA] = { x = 0, y = 0 }, [BETA] = { x = 100, y = 0 } }
    W.Suite.OnProfileChanged("Undo")
    W.Advance(1)
    S.SetEditMode(true)
    local function Drop(button, x, y)
        local holder = button:GetParent()
        assert(holder.grip:IsShown(), "no drag grip in Edit Mode")
        W.Fire(holder.grip, "OnDragStart")
        holder.center = { 683 + x, 384 + y }
        W.Fire(holder.grip, "OnDragStop")
        W.Advance(1)
    end
    beta:GetParent().center = { 783, 384 }
    Drop(alpha, 200, 50)
    Step("external:Alpha:Move", "0,0 100,0", "200,50 100,0")
    Drop(alpha, 95, 5)
    Step("external:Alpha:Move", "200,50 100,0", "100,0 200,50")
    local actions = {}
    W.G.MenuUtil = { CreateContextMenu = function(_, generator)
        generator(nil, { CreateTitle = function() end, CreateButton = function(_, label, callback) actions[label] = callback end })
    end }
    assert(S.MinimapButtonLayoutMenu())
    actions["Collect: Alpha"]()
    Step("external:Alpha:Change", "100,0 200,50", "drawer 200,50")
    actions["Detach: Beta"] = nil
    assert(S.MinimapButtonLayoutMenu())
    actions["Detach: Alpha"]()
    Step("external:Alpha:Change", "drawer 200,50", "0,0 200,50")

    -- The same call against MSUF's real history: the button and the next frame are two steps.
    local host = World(root, root .. "/../MidnightSimpleUnitFrames-8.0", client, "enUS")
    local Suite, history, undo = host.Suite, host.world.core.History, host.env.MSUF_EM2.Undo
    local state, frames = Suite.Suite.ModuleState("minimap"), history.EnsureDB()
    state.detachedButtons = { [ALPHA] = { x = 0, y = 0 } }
    frames.player = frames.player or {}
    frames.player.offsetX = 0
    local function Now() return Suite.Suite.ModuleState("minimap").detachedButtons[ALPHA].x .. " " .. history.EnsureDB().player.offsetX end
    assert(history.StartHistorySession("edit_mode"))
    local count = #history.historyUndo
    Suite.HostBridge.EditModeStep("Alpha", "Move", function() state.detachedButtons[ALPHA] = { x = 200, y = 50 } end)
    check(#history.historyUndo == count + 1, "the dropped button is no step of its own")
    assert(undo.BeginChange("unit", "player", "Move"))
    frames.player.offsetX = 25
    assert(undo.CommitChange())
    check(#history.historyUndo == count + 2 and Now() == "200 25", "the frame's move is no step of its own")
    check(history.Undo() and Now() == "200 0", "undoing the frame's move also moved the button")
    check(history.Undo() and Now() == "0 0", "the dropped button cannot be undone")
end
print("Detached minimap buttons are undo steps of their own on Retail and Forever")
