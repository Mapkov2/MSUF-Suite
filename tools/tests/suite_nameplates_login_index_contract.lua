-- The Nameplates page's one-time indexes at login (Menu/EditorContent.lua PreloadEditors ->
-- NameplatesRegistry.BuildIndexes): the registry index, the stored-key index and the plate types' view plans.
-- 1. Menu.lua starts the preload only on MSUF's login preload, out of combat; a later attach, combat or disabled
--    Suite Options leave the work to the first Suite page.
-- 2. A refused editor load builds nothing.
-- 3. The first Nameplates click reuses the tables built at login, a second step keeps them, and they are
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
    local loaded, frames, preloads = { MidnightSimpleUnitFrames_Options = false }, {}, 0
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
    if world.late then Suite.Menu.EndLogin() end
    loaded.MidnightSimpleUnitFrames_Options = true
    frames[1].fn(frames[1], "ADDON_LOADED", "MidnightSimpleUnitFrames_Options")
    assert(not next(frames[1].events), "the watcher kept an event after the host options loaded")
    return preloads
end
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
    assert(P.NameplatesWorkspace.ui, "the Nameplates page built no editor")
end

local function World()
    local P, menu = Support.MenuOptions(root, flavor)
    P.S.Config("nameplates").enabled = true
    return P, menu
end

-- Today: nothing is built before the click; the first click builds all three.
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
assert(today.registry and today.legacyOf and today.plans, "the first Nameplates click did not build its indexes")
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
print(("ok Nameplates login indexes (%s): 4 login-window cases, refused load, %d dump lines identical"):format(flavor,
    #after))
