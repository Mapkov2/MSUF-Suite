local root, host, flavor, mode = assert(arg[1]), assert(arg[2]), arg[3] or "Mainline", arg[4] or "contract"
local function Read(path)
    local f = assert(io.open(path, "rb")); local s = f:read("*a"); f:close(); return s:gsub("\r\n", "\n")
end
local World = assert(loadfile(host .. "/tools/tests/client_world.lua"))()
local world = World.New(host, flavor)
local loadOriginal = world.LoadFile
function world:LoadFile(path, addon, ns)
    local base, rel
    if path:sub(1, #host + 1) == host .. "/" then base, rel = os.getenv("MSUF_HISTORY_HOST_BASE"), path:sub(#host + 2)
    elseif path:sub(1, #root + 1) == root .. "/" then base, rel = os.getenv("MSUF_HISTORY_SUITE_BASE"), path:sub(#root + 2) end
    if base and rel then
        local target = base .. "/" .. rel
        local file = io.open(target, "rb")
        if file then file:close(); path = target end
    end
    return loadOriginal(self, path, addon, ns)
end
world.env.MAX_BOSS_FRAMES = 5
-- Uncreated, named Core frames are nil until CreateFrame registers them.
local globals = getmetatable(world.env)
local fallback = globals.__index
globals.__index = function(t, key)
    if type(key) == "string" and key:match("^MidnightSimpleUnitFrames_") then return nil end
    return fallback(t, key)
end
assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))().InstallNativeUnitInputs(world)
world:Boot()
local failure = world:FirstFailure()
assert(not failure, tostring(failure and failure.file) .. ": " .. tostring(failure and failure.message))
local env, core = world.env, world.core
env.InCombatLockdown = function() return false end
env.UnitAffectingCombat = function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
env.C_AddOns = {
    GetAddOnMetadata = function() return nil end,
    IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end,
    LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
local frames = { general = {} }
env.MSUF_GlobalDB = { profiles = { Default = frames }, global = {} }
env.MSUF_DB, env.MSUF_ActiveProfile = frames, "Default"
local H, W, F, V = core.History, core.ProfileWorkbench, core.ProfileFields, core.ProfileVariants
local counts = { rootCapture = 0, rootRestore = 0, workbenchCapture = 0, workbenchRestore = 0,
    optionsCapture = 0, optionsRestore = 0, baseSettings = 0 }
local registerExternal = F.RegisterExternal
F.RegisterExternal = function(key, provider)
    local capture, restore = provider.Snapshot, provider.Restore
    provider.Snapshot = function(...) counts.rootCapture = counts.rootCapture + 1; return capture(...) end
    provider.Restore = function(...) counts.rootRestore = counts.rootRestore + 1; return restore(...) end
    return registerExternal(key, provider)
end
local workbenchOwner
local registerWorkbench = W.RegisterProvider
W.RegisterProvider = function(key, provider)
    local capture, restore = provider.Capture, provider.Restore
    workbenchOwner = provider
    local view = provider.CaptureHistoryView
    if view then
        provider.CaptureHistoryView = function(...) counts.workbenchCapture = counts.workbenchCapture + 1 return view(...) end
    end
    provider.Capture = function(...) counts.workbenchCapture = counts.workbenchCapture + 1; return capture(...) end
    provider.Restore = function(...) counts.workbenchRestore = counts.workbenchRestore + 1; return restore(...) end
    return registerWorkbench(key, provider)
end
local registerHistory = core.HistoryProviders.Register
core.HistoryProviders.Register = function(key, capture, restore, ...)
    if key == "MSUF_Suite" then
        local c, r = capture, restore
        capture = function(...) counts.optionsCapture = counts.optionsCapture + 1; return c(...) end
        restore = function(...) counts.optionsRestore = counts.optionsRestore + 1; return r(...) end
    end
    return registerHistory(key, capture, restore, ...)
end
local function Load(addon, ns)
    for line in Read(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc"):gmatch("[^\n]+") do
        line = line:match("^%s*(.-)%s*$")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local ok, why = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, ns)
            assert(ok, addon .. "/" .. line .. ": " .. tostring(why))
        end
    end
    loaded[addon] = true
end
Load("MSUF_Suite", {})
local Suite = assert(env.MSUFSuite)
assert(Suite.Database.Initialize(nil))
Suite.Suite.Normalize(Suite.DB)
assert(Suite.ProfileVariants.Register())
local baseSettings = Suite.ProfileVariants.BaseSettings
Suite.ProfileVariants.BaseSettings = function(...) counts.baseSettings = counts.baseSettings + 1; return baseSettings(...) end
local options = {}
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", options)
local function Reset() for key in pairs(counts) do counts[key] = 0 end end
local function Print(label)
    local keys = {}; for key in pairs(counts) do keys[#keys + 1] = key end; table.sort(keys)
    local out = { label }; for _, key in ipairs(keys) do out[#out + 1] = key .. "=" .. counts[key] end
    print(table.concat(out, " "))
end
if mode == "legacy" then
    local legacy = {}
    local legacyBase = assert(arg[5], "frozen original Suite source required")
    local ok, why = world:LoadFile(legacyBase .. "/MSUF_Suite_Options/Menu/Bridge.lua", "LegacyOptions", legacy)
    assert(ok, why)
    legacy.Refresh = function() end
    local state = assert(legacy.CaptureHistoryState())
    local name = Suite.Database.GetActiveProfileName()
    local oldProfile = state.root.profiles[name]
    local function ResetLegacy()
        Suite.RootDB.skinEnabled, Suite.Skin.enabled = true, true
        Suite.DB.suite.moduleState = { minimap = { detachedButtons = { "keep" } } }
    end
    local function Result()
        return { skin = Suite.RootDB.skinEnabled, layout = Suite.CopyValue(Suite.DB.suite.moduleState.minimap.detachedButtons) }
    end
    for _, explicit in ipairs({ false, true }) do
        if explicit then state.root.skinEnabled, oldProfile.layoutState = false, {}
        else state.root.skinEnabled, oldProfile.layoutState = nil, nil end
        ResetLegacy()
        assert(legacy.RestoreHistoryState(Suite.CopyValue(state)))
        local expected = Result()
        ResetLegacy()
        local saved = Suite.CopyValue(state)
        assert(options.RestoreHistoryState(state))
        assert(F.Equal(expected, Result()), "legacy Options absence/false/empty semantics changed")
        assert(F.Equal(state, saved), "legacy reader changed its saved point")
    end
    print("PASS real old/new Options readers: absent flags/layout preserved; false/empty restored")
    return
end
local overlayBase
if mode == "overlay" or mode == "overlay-contract" then
    overlayBase = Suite.DB.suite.modules.objectives.width
    Suite.DB.suite.modules.loot.quickLoot = true
    frames.profileVariants = { version = 1, entries = { { name = "History overlay", conditions = {}, patch = {
        { path = { "suiteModules", "objectives", "width" }, value = overlayBase + 100 },
        { path = { "player", "width" }, value = 321 },
    } } } }
    assert(V.Resolve(frames) and Suite.DB.suite.modules.objectives.width == overlayBase + 100, "real overlay did not resolve")
end
if mode == "refusal" then
    assert(H.RegisterHistoryProvider("refusing-owner", function() return false end, function() return true end))
    local before = F.CopySnapshot(env.MSUF_DB)
    local ok, point = pcall(H.CaptureGuidedTourRestorePoint)
    assert(ok and point == nil, "guided capture refusal raised instead of returning nil")
    assert(F.Equal(before, env.MSUF_DB), "capture refusal changed core settings")
    print("PASS guided capture refusal")
    return
end
Reset()
local point = assert(H.CaptureGuidedTourRestorePoint())
Print("CAPTURE " .. flavor)
if mode == "contract" or mode == "overlay-contract" then
    local owner = assert(workbenchOwner)
    local view = assert(owner.CaptureHistoryView, "missing immediate history view")()
    local detached = assert(owner.Capture())
    assert(F.Equal(view, detached) and F.Equal(view.suite, point.externalProviders["workbench:suiteSkin"].suite), "history view lost data")
    local modules = Suite.DB.suite.modules
    assert(detached.suite.modules ~= modules and point.externalProviders["workbench:suiteSkin"].suite.modules ~= modules)
    assert((view.suite.modules ~= modules) == (overlayBase ~= nil), "history copied normal modules or borrowed a variant")
    local valid = assert(owner.OwnsSnapshot(detached))
    local width = detached.suite.modules.objectives.width
    detached.suite.modules.objectives.width = math.huge
    assert(owner.OwnsSnapshot(detached) == nil, "in-place corruption bypassed history validation")
    detached.suite.modules.objectives.width = width
    assert(owner.OwnsSnapshot(detached) == valid)
    local copy, count = Suite.CopyValue, 0
    Suite.CopyValue = function(value, ...)
        if value == detached.suite or value == detached.suite.modules or value == detached.suite.modules.nameplates then count = count + 1 end
        return copy(value, ...)
    end
    detached.suite.modules.objectives.width = width + 1
    assert(owner.OwnsSnapshot(detached))
    Suite.CopyValue = copy
    assert(count == 0, "a single edit copied unrelated modules during ownership validation")
    detached.suite.schema = 2
    assert(owner.OwnsSnapshot(detached) == nil, "matching modules bypassed schema validation")
end
local width = Suite.DB.suite.modules.objectives.width
if overlayBase then
    local captured = point.externalProviders["workbench:suiteSkin"]
    assert(captured.suite.modules.objectives.width == overlayBase and captured.suite.modules.loot.quickLoot == true,
        "canonical history captured overlaid value or lost automation")
    Suite.DB.suite.modules.objectives.titleSize = Suite.DB.suite.modules.objectives.titleSize + 1
else Suite.DB.suite.modules.objectives.width = width + 20 end
Reset()
assert(H.RestoreGuidedTourRestorePoint(point))
assert(Suite.DB.suite.modules.objectives.width == width)
Print("RESTORE " .. flavor)
for _ = 1, 6 do assert(H.CaptureGuidedTourRestorePoint()) end
local minimum = math.huge
for _ = 1, 2 do
    collectgarbage("collect"); collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 10 do assert(H.CaptureGuidedTourRestorePoint()) end
    minimum = math.min(minimum, (collectgarbage("count") - before) / 10)
    collectgarbage("restart")
end
print(("ALLOCATION %s %.6f KiB/snapshot"):format(flavor, minimum))
if mode == "contract" or mode == "overlay-contract" then
    Reset(); assert(H.CaptureGuidedTourRestorePoint())
    assert(counts.workbenchCapture == 1 and counts.optionsCapture == 0 and counts.rootCapture == 0,
        "current Suite settings still have overlapping history capture owners")
end
-- MSUF Edit Mode keeps an undo session while the menu is hidden or not loaded. A Suite setting changed there outside a
-- gesture belongs to no step: Undo of the next step leaves it alone.
if mode == "contract" then
    local S, Undo, player = Suite.Suite, env.MSUF_EM2.Undo, env.MSUF_DB.player
    local meter = S.Config("damageMeter")
    meter.enabled = false
    local old, offset = meter.w1Width, player.offsetX or 0
    assert(S.Set("damageMeter", "w1Width", old + 11) and H.GetHistoryState().undoCount == 0, "a write without a session made a step")
    assert(H.StartHistorySession("edit_mode"))
    assert(S.SetMany("damageMeter", { w1Width = old + 22 }) and S.Set("damageMeter", "w1Height", meter.w1Height + 5))
    local height = meter.w1Height
    assert(Undo.BeginChange("unit", "player", "Move"))
    player.offsetX = offset + 40
    -- A write inside the gesture is part of its step.
    assert(S.Set("damageMeter", "w1Scale", 120))
    Undo.CommitChange()
    assert(H.GetHistoryState().undoCount == 1, "the writes beside the gesture made steps of their own")
    assert(Undo.DoUndo())
    assert((env.MSUF_DB.player.offsetX or 0) == offset and S.Config("damageMeter").w1Scale == 100, "Undo kept its own step")
    assert(S.Config("damageMeter").w1Width == old + 22 and S.Config("damageMeter").w1Height == height,
        "Undo of the player's move took back the meter's size")
    -- The group finder panel's "Reset filters" beside Edit Mode, then the same reset inside a gesture.
    local filters, tools = { activities = "", minimumRating = 0 }, "groupFinderTools"
    local function Set() assert(S.SetMany(tools, { activities = "1", minimumRating = 2000 })) end
    local function IsSet() return S.Config(tools).activities == "1" and S.Config(tools).minimumRating == 2000 end
    Set()
    assert(IsSet() and S.ResetKeys(tools, filters) and not IsSet())
    assert(Undo.BeginChange("unit", "player", "Move"))
    env.MSUF_DB.player.offsetX = offset + 40
    Undo.CommitChange()
    assert(Undo.DoUndo() and (env.MSUF_DB.player.offsetX or 0) == offset)
    assert(S.Config(tools).activities == "" and S.Config(tools).minimumRating == 0, "Undo of the player's move took back Reset filters")
    Set()
    assert(Undo.BeginChange("unit", "player", "Move"))
    assert(S.ResetKeys(tools, filters))
    Undo.CommitChange()
    assert(not IsSet() and Undo.DoUndo() and IsSet(), "a reset inside a gesture is not part of its step")
end
print("PASS real Core+Suite history probe " .. flavor)
