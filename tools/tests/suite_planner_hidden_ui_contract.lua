-- The Adventure planner while the whole UI is hidden: Alt+Z (binding TOGGLEUI), a cinematic or a movie hides
-- UIParent. The client then runs OnHide on every visible frame below it and OnShow when it returns, while the
-- frames' own shown flags stay set, and Hide on a frame nobody sees runs no OnHide.
local root = assert(arg[1], "suite root required")
local cases = {}
local function Case(run) cases[#cases + 1] = run end

local function World(flavor, childrenFirst)
    local saved = arg
    arg = { root, "--fixture", "-", flavor }
    local W = assert(loadfile(root .. "/tools/tests/suite_planner_board_contract.lua"))()
    arg = saved
    local Plan, Board = W.Plan, W.Plan.Board
    function W.Check(value, message) assert(value, flavor .. ": " .. message) end
    function W.Equal(actual, expected, message)
        W.Check(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
    -- The order in which the client visits the frames is not documented: both orders must work.
    function W.ShowUI(shown)
        local script, frames = shown and "OnShow" or "OnHide", {}
        if shown then UIParent.shown = true end
        for _, frame in ipairs(W.E.frames) do
            if frame ~= UIParent and W.Descendant(frame, UIParent) and frame:IsVisible() then frames[#frames + 1] = frame end
        end
        UIParent.shown = shown
        for i = 1, #frames do
            local frame = frames[childrenFirst and #frames + 1 - i or i]
            if frame.scripts[script] then frame.scripts[script](frame) end
        end
    end
    function W.AltZ() W.ShowUI(false) W.ShowUI(true) end
    local Draw = Board.Draw
    W.draws = 0
    function Board.Draw(...) W.draws = W.draws + 1 return Draw(...) end
    function W.Open(tab)
        W.Check(Plan.Window.Open(tab), "the planner did not open")
        W.Check(Board.window:IsVisible() and #Board.window.filtered == 2, "fixture: " .. tab .. " shows two rows")
        return Board.window
    end
    function W.Tab(key)
        for i, entry in ipairs(Board.window.spec.tabs) do if entry.key == key then return Board.window.tabs[i] end end
    end
    W.owner:Enable()
    W.st.Flush()
    Plan.Account().characters.bob = { name = "Bob - Realm", at = W.st.time, character = "Bob", realm = "Realm",
        classFile = "WARRIOR", reset = W.st.reset, region = "EU" }
    Plan.Notes.Save("custom:alpha", "Alpha", "[ ] Pull boss", 0)
    Plan.Notes.Save("custom:beta", "Beta", "[ ] Check food", 0)
    return W
end

-- Nothing changed meanwhile: the page is as it was, works, and is not drawn again.
Case(function(W)
    local window = W.Open("notes")
    W.Equal(W.draws, 1, "opening draws the page once")
    window.buttons[2]:Click("LeftButton")
    local detail = window.details:GetText()
    W.Check(window.selected == "custom:beta" and detail:find("Check food", 1, true), "fixture: Beta is selected")
    W.draws = 0
    W.ShowUI(false)
    W.Check(window:IsShown() and not window:IsVisible(), "fixture: a hidden UI keeps the window's own shown flag")
    W.ShowUI(true)
    W.Check(window:IsVisible() and window.owner == W.owner and #window.filtered == 2, "the planner came back without its rows")
    W.Check(window.selected == "custom:beta" and window.details:GetText() == detail, "the planner came back without its details")
    W.Equal(W.draws, 0, "an unchanged planner was drawn again")
    window.buttons[1]:Click("LeftButton")
    W.Equal(window:Selected().key, "custom:alpha", "the rows are dead after a hidden UI")
    window.search:SetText("beta")
    W.AltZ()
    W.Check(window.search:GetText() == "beta" and #window.filtered == 1, "a hidden UI dropped the search")
end)

Case(function(W)
    local window = W.Open("characters")
    W.AltZ()
    W.Check(window.matrix.model ~= nil and window.matrix.headers[1].character ~= nil, "the overview came back without its characters")
    W.Tab("notes"):Click()
    W.Equal(W.Plan.Window.tab, "notes", "the pages are dead after a hidden UI")
end)

-- Updates under the hidden UI wait for its return and then draw once.
Case(function(W)
    local window, Plan = W.Open("notes"), W.Plan
    W.draws = 0
    W.ShowUI(false)
    Plan.Notes.Save("custom:gamma", "Gamma", "[ ] New", 0)
    for _ = 1, 3 do Plan.Changed() end
    W.owner:Refresh()
    W.st.Flush()
    W.Equal(W.draws, 0, "a planner nobody sees was drawn")
    W.ShowUI(true)
    W.Equal(W.draws, 1, "the changes were not drawn once when the UI came back")
    W.Equal(#window.filtered, 3, "the planner came back with old rows")
    W.AltZ()
    W.Equal(W.draws, 1, "a drawn change was drawn again at the next return")
end)

-- Nothing of the planner runs or holds the keyboard under a hidden UI, and an interrupted fold is finished.
Case(function(W)
    local function Scripts()
        local found = 0
        for _, frame in ipairs(W.E.frames) do
            if W.Descendant(frame, W.Plan.Board.window) and frame.scripts.OnUpdate then found = found + 1 end
        end
        return found
    end
    W.animations.hold = true
    for tab, scroller in pairs({ notes = function(window) return window.listScroll end,
        characters = function(window) return window.matrix.scroller end }) do
        local window = W.Open(tab)
        window.maximize:Click()
        scroller(window).max, window.search.focused = 400, true
        scroller(window):Wheel(-1)
        W.Check(Scripts() == 1 and window.resizeMotion:IsPlaying(), "fixture: the list and the window move")
        W.ShowUI(false)
        W.Check(Scripts() == 0 and not window.resizeMotion:IsPlaying(), "a hidden planner still moves")
        W.Check(not window.search:HasFocus(), "a hidden planner still takes the keyboard")
        W.ShowUI(true)
        W.Check(window.maximized and window:GetAlpha() == 1, "a hidden UI undid Maximize")
        window.maximize:Click()
        W.Check(not window.maximized, "Maximize is dead after a hidden UI")
        W.Plan.Board.Close(W.owner)
    end
end)

Case(function(W)
    local window = W.Open("characters")
    local view, section = window.matrix
    for _, band in ipairs(view.bands) do
        if band.activity and band.activity.key == "character" then section = band end
    end
    local cell = view.cells[section.index + 1][1]
    cell.scripts.OnEnter(cell)
    W.Check(GameTooltip:IsOwned(cell), "fixture: a cell shows its tooltip")
    W.AltZ()
    W.Check(not GameTooltip:IsOwned(cell), "a cell kept its tooltip through a hidden UI")
    W.animations.hold = true
    local rows = #view.rows
    section.toggle:Click()
    W.Check(window.foldActive and #view.rows == rows, "fixture: the section is folding")
    W.AltZ()
    W.Check(not window.foldActive and view.rows and #view.rows < rows, "a section that folded when the UI went away came back open")
end)

-- A running exit still ends as an exit.
Case(function(W)
    local window = W.Open("notes")
    W.animations.hold = true
    window.close:Click()
    W.Check(window:IsShown() and window.closeMotion:IsPlaying(), "fixture: the exit motion plays")
    W.AltZ()
    W.Check(not window:IsShown() and window.owner == nil and #window.items == 0, "a hidden UI undid the close button")
    W.Check(not window.restoreBar:IsShown(), "the close button left the minimized bar")
end)

Case(function(W)
    local window = W.Open("notes")
    W.animations.hold = true
    window.minimize:Click()
    W.ShowUI(false)
    W.Check(not window:IsShown() and window.owner == nil, "a hidden UI undid Minimize")
    W.ShowUI(true)
    window.closeMotion.scripts.OnFinished(window.closeMotion)
    W.Check(window.restoreBar:IsVisible(), "Minimize lost its bar under a hidden UI")
    W.animations.hold = nil
    W.AltZ()
    window.restoreBar:Click()
    W.Check(window:IsVisible() and W.Plan.Window.tab == "notes" and #window.filtered == 2, "the minimized planner did not come back")
end)

-- Every way out also works under a hidden UI and leaves nothing behind.
local EXITS = {
    ["a fight"] = { function(W) W.st.Event("PLAYER_REGEN_DISABLED") end,
        function(W) W.st.Event("PLAYER_REGEN_ENABLED") W.st.Flush() end },
    ["leaving the world"] = { function(W) W.st.Event("PLAYER_LEAVING_WORLD") end,
        function(W) W.st.Event("PLAYER_ENTERING_WORLD") W.st.Flush() end },
    ["switching the module off"] = { function(W) W.owner.active = false W.owner:Disable() end,
        function(W) W.owner.active = true W.owner:Enable() W.st.Flush() end },
    ["/plan"] = { function() SlashCmdList.MSUFPLANNER() end },
    ["a profile switch"] = { function(W) W.profile, W.NS.DB = W.NS.DB, {} W.Plan.Changed() end, function(W) W.NS.DB = W.profile end },
}
for what, exit in pairs(EXITS) do
    Case(function(W)
        for _, tab in ipairs({ "notes", "characters" }) do
            local window = W.Open(tab)
            local frames = #W.E.frames
            W.ShowUI(false)
            W.Plan.Changed()
            W.animations.hold = true -- a motion nobody sees may never finish
            exit[1](W)
            W.animations.hold = nil
            W.ShowUI(true)
            W.Check(not window:IsShown(), what .. " under a hidden UI left the planner open")
            W.Check(window.owner == nil and window.spec == nil and window.profile == nil and window.refreshPending == nil,
                what .. " under a hidden UI kept the planner's owner")
            W.Check(#window.items == 0 and #window.filtered == 0 and window.matrix.model == nil, what .. " under a hidden UI kept the rows")
            W.Check(not window.restoreBar:IsShown(), what .. " under a hidden UI left the minimized bar")
            if exit[2] then exit[2](W) end
            W.draws = 0
            W.Open(tab)
            W.Equal(W.draws, 1, "opening after " .. what .. " draws the page once")
            -- The same way out after the UI came back.
            W.AltZ()
            exit[1](W)
            W.Check(not window:IsShown() and window.owner == nil, what .. " after a hidden UI left the planner open")
            if exit[2] then exit[2](W) end
            W.Equal(#W.E.frames, frames, "a hidden UI makes the planner build new frames")
        end
    end)
end

-- /plan bound to a key opens the planner while nobody sees it: drawn once, when the UI returns.
Case(function(W)
    W.Open("characters")
    W.Plan.Board.Close(W.owner)
    W.ShowUI(false)
    W.draws = 0
    W.Check(W.Plan.Window.Open("notes") and W.draws == 0, "a planner nobody sees was drawn at its opening")
    W.ShowUI(true)
    W.Check(W.Plan.Board.window:IsVisible() and W.draws == 1 and #W.Plan.Board.window.filtered == 2,
        "a planner opened under a hidden UI came back empty")
end)

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    for _, run in ipairs(cases) do
        run(World(flavor, false))
        run(World(flavor, true))
    end
end
print("suite_planner_hidden_ui_contract: " .. #cases .. " cases ok")
