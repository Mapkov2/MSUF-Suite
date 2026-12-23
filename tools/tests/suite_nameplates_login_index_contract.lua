-- The Nameplates page's one-time indexes at login (Menu/EditorContent.lua PreloadEditors ->
-- NameplatesRegistry.BuildIndexes): the registry index, the stored-key index and the plate types' view plans.
-- 1. Join the host's login preload even if it is already loaded. A late attach stays cold until menu open.
-- 2. Combat skips preloading. A refused editor load builds nothing and a later menu open retries it.
-- 3. Opening Enemy and All reuses the tables built at login, a second step keeps them, and they are
--    byte-identical to what that click builds without the preload (two worlds, the same page build).
-- lua suite_nameplates_login_index_contract.lua <repo root> [flavor]
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
-- Forever loads the Mainline TOCs too (MenuOptions passes its flavor on to TocFiles).
local tocFiles = Support.TocFiles
function Support.TocFiles(path, addon) return tocFiles(path, addon) end

------------------------------------------------------------------ 1. the login window (Menu.lua, stubs)
local function BootMenu(world)
    local loaded, frames, preloads = { MidnightSimpleUnitFrames_Options = world.ready }, {}, 0
    local Suite = {
        Client = { IsAddOnLoaded = function(name) return loaded[name] == true end, LoadReasonText = tostring },
        InCombat = function() return world.combat == true end,
        Text = function(text) return text end,
        Print = function() error("the quiet attach printed") end,
    }
    local env = setmetatable({ SlashCmdList = {} }, { __index = _G })
    env.CreateFrame = function()
        local frame = { events = {} }
        function frame:SetScript(_, fn) self.fn = fn end
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        frames[#frames + 1] = frame
        return frame
    end
    env.C_AddOns = { LoadAddOn = function(name)
        assert(name == "MSUF_Suite_Options", "unexpected load " .. name)
        if world.optionsDisabled then return false, "DISABLED" end
        loaded[name] = true
        Suite.Menu.EditorNamespace = { PreloadEditors = function() preloads = preloads + 1 end }
        Suite.Menu.attached = true
        return true
    end }
    setfenv(assert(loadfile(root .. "/MSUF_Suite/Core/Menu.lua")), env)("MSUF_Suite", Suite)
    Suite.Menu.Watch()
    if world.ready then return preloads end
    if world.late then Suite.Menu.EndLogin() end
    loaded.MidnightSimpleUnitFrames_Options = true
    frames[1].fn(frames[1], "ADDON_LOADED", "MidnightSimpleUnitFrames_Options")
    assert(not next(frames[1].events), "the watcher kept an event after the host options loaded")
    return preloads
end
assert(BootMenu({ ready = true }) == 1, "already loaded host missed login preload")
assert(BootMenu({}) == 1, "MSUF's login preload did not preload the editors")
assert(BootMenu({ combat = true }) == 0, "the editors preloaded in combat")
assert(BootMenu({ late = true }) == 0, "an attach after the login window preloaded the editors")
assert(BootMenu({ optionsDisabled = true }) == 0, "disabled Suite Options preloaded the editors")

------------------------------------------------------------------ 2./3. two real worlds
local function Upvalue(fn, wanted)
    for index = 1, 60 do
        local name, value = debug.getupvalue(fn, index)
        if not name then return nil end
        if name == wanted then return value end
    end
end

-- The three indexes of one world (nil where not built yet), read where the lazy paths keep them.
local function Indexes(P)
    return { registry = P.EditorRegistry.Modules().nameplates.index,
        legacyOf = Upvalue(Upvalue(P.NameplatesRegistry.Stored, "LegacyName"), "legacyOf"),
        plans = Upvalue(P.Suite.NameplateKinds.Resolve, "plans") }
end

-- A canonical text of a table graph: keys sorted, a table seen before named by its first path, a function by its
-- source line. Equal texts mean equal indexes, also across two worlds.
local function Dump(value)
    local out, seen = {}, {}
    local function Before(a, b)
        if type(a) ~= type(b) then return type(a) == "number" end
        return a < b
    end
    local function Walk(v, path)
        local kind = type(v)
        if kind == "function" then
            local info = debug.getinfo(v, "S")
            out[#out + 1] = path .. " = function " .. info.short_src .. ":" .. info.linedefined
        elseif kind ~= "table" then
            out[#out + 1] = path .. " = " .. kind .. " " .. tostring(v)
        elseif seen[v] then
            out[#out + 1] = path .. " = @" .. seen[v]
        else
            seen[v] = path
            local keys = {}
            for key in pairs(v) do
                assert(type(key) == "string" or type(key) == "number", path .. " has a " .. type(key) .. " key")
                keys[#keys + 1] = key
            end
            table.sort(keys, Before)
            out[#out + 1] = path .. " = table " .. #keys
            for _, key in ipairs(keys) do Walk(v[key], path .. "[" .. tostring(key) .. "]") end
        end
    end
    Walk(value, "")
    return out
end

local function FirstClick(P, menu)
    assert(menu.M.SelectPage("suite_nameplates"), "the Nameplates page did not open")
    menu:RunTimers(1000)
    local preview = assert(P.NameplatesWorkspace.ui, "the Nameplates page built no editor").preview
    local enemy = Indexes(P)
    assert(enemy.registry and enemy.legacyOf, "Enemy did not build its own indexes")
    -- The single sample uses its own snapshot. The overview publishes the runtime views for the first time.
    assert(P.NameplatesWorkspace.Open("all"), "All nameplates did not open")
    local page = assert(preview.looksPage)
    if not page.title then page.frame:GetScript("OnShow")(page.frame) end
    menu:RunTimers(1000)
    assert(page.picturesBuilt, "the overview did not finish drawing the samples")
    local all = Indexes(P)
    assert(all.registry == enemy.registry and all.legacyOf == enemy.legacyOf, "All rebuilt the Enemy indexes")
    assert(all.plans and (not enemy.plans or enemy.plans == all.plans), "All did not initialize or reuse the plate plans")
end

local function World()
    local P, menu = Support.MenuOptions(root, flavor)
    P.S.Config("nameplates").enabled = true
    return P, menu
end

-- With login preload off, loading the host alone should still leave the companion cold.
-- The first show starts the session immediately. Its quiet editor work waits until the next frame.
local function CheckMenuOpen()
    local P, menu = World()
    local runtime = menu.M.MenuRuntime
    local addons, combat = menu.env.C_AddOns, P.Combat
    local load, attempts = addons.LoadAddOn, 0
    local presetLoads = 0
    addons.LoadAddOn = function(name, ...)
        if name == "MSUF_Suite_Presets" then presetLoads = presetLoads + 1 end
        if name == "MSUF_Suite_EditorContent" then
            attempts = attempts + 1
            if attempts == 1 then return false, "DISABLED" end
        end
        return load(name, ...)
    end
    assert(not rawget(P, "NameplatesRegistry"), "bare attach built editor code")
    P.Combat = function() return true end
    runtime:Resume("menu-show")
    assert(attempts == 0 and presetLoads == 0, "preloaded while in combat")
    menu:RunTimers(1000)
    P.Combat = combat
    runtime:Resume("menu-show")
    assert(P.Suite.Options.RefreshAll and attempts == 0, "editor loading blocked the first menu show")
    assert(presetLoads == 1, "the first Looks click would still load the entire presets addon")
    P.Combat = function() return true end
    menu:RunTimers(1000)
    assert(attempts == 0, "editor loading ran after combat started")
    P.Combat = combat
    runtime:Resume("menu-show")
    runtime:Quiesce("menu-hide")
    menu:RunTimers(1000)
    assert(not P.Suite.Options.RefreshAll and attempts == 0, "a closed menu still loaded its editors")
    runtime:Resume("menu-show")
    runtime:Resume("menu-show")
    assert(attempts == 0, "a repeated resume loaded the editors synchronously")
    menu:RunTimers(1000)
    assert(attempts == 1 and not rawget(P, "NameplatesRegistry"), "the quiet preload was lost or duplicated")
    runtime:Resume("menu-show")
    menu:RunTimers(1000)
    assert(attempts == 2 and rawget(P, "NameplatesRegistry"), "menu open did not retry the failed preload")
    local built = Indexes(P)
    assert(built.registry and built.legacyOf and built.plans, "menu open missed the indexes")
    assert(not P.NameplatesWorkspace.ui, "preload built a hidden editor")
    local build = P.NameplatesRegistry.BuildIndexes
    P.NameplatesRegistry.BuildIndexes = function() error("repeated preload") end
    local pending = runtime:PendingTaskCount()
    runtime:Resume("menu-show")
    assert(runtime:PendingTaskCount() == pending, "a warm resume queued more editor work")
    menu:RunTimers(1000)
    P.NameplatesRegistry.BuildIndexes = build
    FirstClick(P, menu)
    assert(attempts == 2, "first editor click loaded the companion again")
    assert(presetLoads == 1, "repeated menu opens reloaded the presets")
    local clicked = Indexes(P)
    for key, value in pairs(built) do assert(clicked[key] == value, key) end
end
CheckMenuOpen()

-- A Suite page can load immediately while the first Home warm-up is pending.
do
    local P, menu = World()
    local addons, attempts = menu.env.C_AddOns, 0
    local load = addons.LoadAddOn
    addons.LoadAddOn = function(name, ...)
        if name == "MSUF_Suite_EditorContent" then attempts = attempts + 1 end
        return load(name, ...)
    end
    menu.M.MenuRuntime:Resume("menu-show")
    assert(attempts == 0 and menu.M.SelectPage("suite_minimap"), "a cold Suite page failed to open")
    assert(attempts == 1, "an on-demand page waited for preload")
    menu:RunTimers(1000)
    assert(attempts == 1 and Indexes(P).registry, "a direct page load lost the indexes or loaded twice")
end

-- Without either preload, the first visits to Enemy and All still build all three.
local P, menu = World()
local cold = Indexes(P)
assert(not (cold.registry or cold.legacyOf or cold.plans), "an index was built before the first Nameplates click")
local loadEditors = P.LoadEditors
P.LoadEditors = function() return false end
P.PreloadEditors()
P.LoadEditors = loadEditors
cold = Indexes(P)
assert(not (cold.registry or cold.legacyOf or cold.plans), "a refused editor load still built an index")
FirstClick(P, menu)
local today = Indexes(P)
assert(today.registry and today.legacyOf and today.plans, "the first overview did not build its indexes")
today = Dump(today)

-- With the login preload: built before the click, and the click keeps those tables.
P, menu = World()
P.PreloadEditors()
local login = Indexes(P)
assert(login.registry and login.legacyOf and login.plans, "the login preload did not build the indexes")
FirstClick(P, menu)
local after = Indexes(P)
for name, built in pairs(login) do
    assert(after[name] == built, "the first Nameplates click rebuilt the " .. name .. " index")
end
-- A second step (or the runtime's first Resolve before the preload: the plans exist) keeps every table.
P.NameplatesRegistry.BuildIndexes()
for name, built in pairs(Indexes(P)) do
    assert(after[name] == built, "a second BuildIndexes replaced the " .. name .. " index")
end
after = Dump(after)

for line = 1, math.max(#today, #after) do
    assert(today[line] == after[line], ("index differs at line %d: today %s, preload %s"):format(line,
        tostring(today[line]), tostring(after[line])))
end
print(("ok Nameplates login indexes (%s): 5 login-window cases, menu open, refused load, %d dump lines identical"):format(flavor,
    #after))
