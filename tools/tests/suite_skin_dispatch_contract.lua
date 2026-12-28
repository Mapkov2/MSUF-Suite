-- Code that other addons register through the skin's public API runs through
-- Safety.Dispatch. The client's securecallfunction reports an error to the
-- error handler and returns nothing; this harness models exactly that. A
-- failing adapter or theme listener is reported and the others still run.
local root = assert(arg[1], "repository root required")

local reported = {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2)
end
-- Retail and Forever always have C_Timer; this stand-in runs at once.
C_Timer = { After = function(_, callback) callback() end }
dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)

local function Frame()
    return {
        IsForbidden = function() return false end,
        IsProtected = function() return false, false end,
    }
end

local NS = {
    DB = { enabled = true, skins = {} },
    Client = { HasAddOn = function() return false end },
    IsCombatLocked = function() return false end,
    CombatGate = { RunOrDefer = function() error("no combat in this contract") end },
    WindowControls = { TrackFocus = function() end, DisableOwner = function() end, Attach = function() end },
    Cosmetics = { RestoreOwner = function() end },
    Surface = { Attach = function(frame) return frame end, SetVisible = function() end },
    Checkmarks = { TrackControlTree = function() end },
}
for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "Core/Registry.lua", "Core/SuiteOwnership.lua",
    "Adapters/Blizzard.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS)
end

local Adapters = NS.Adapters
local applied = {}
local function Definition(id, apply, resolve)
    return {
        id = id,
        resolve = resolve or function() return Frame() end,
        apply = apply or function() applied[#applied + 1] = id; return true end,
    }
end
assert(Adapters.Register(Definition("before")))
assert(Adapters.Register(Definition("broken-apply", function() error("foreign apply failed") end)))
assert(Adapters.Register(Definition("broken-resolve", nil, function() error("foreign resolve failed") end)))
assert(Adapters.Register(Definition("after")))

assert(Adapters.ApplyAll() == true)
assert(#applied == 2 and applied[1] == "before" and applied[2] == "after",
    "a failing adapter stopped the adapters after it")
assert(#reported == 2 and reported[1]:find("foreign apply failed", 1, true)
    and reported[2]:find("foreign resolve failed", 1, true), "adapter errors were not reported")
assert(Adapters.status["broken-apply"].state == "error", "a failed apply was reported as applied")
assert(Adapters.status["broken-resolve"].state == "missing")
assert(Adapters.status.after.state == "applied")

local heard = {}
NS.Registry.AddListener({}, function() error("foreign listener failed") end)
NS.Registry.AddListener({}, function(_, domain, key) heard[#heard + 1] = domain .. ":" .. key end)
NS.Registry.AddListener({}, function(_, domain, key) heard[#heard + 1] = domain .. ":" .. key end)
assert(NS.Registry.NotifyListeners("theme", "look") == true)
do
    local timers, calls, deferred = {}, 0, 0
    local timer, gate, isLocked = C_Timer, NS.CombatGate, NS.IsCombatLocked
    C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)
    NS.CombatGate = { RunOrDefer = function() deferred = deferred + 1 end }
    NS.IsCombatLocked = function() return false end
    NS.Registry.QueueJob(function() calls = calls + 1 end)
    NS.Registry.FlushStartupLayout()
    assert(calls == 1, "startup did not finish queued skin work before lockdown")
    NS.Registry.QueueJob(function() calls = calls + 1 end)
    NS.Registry.FlushStartupLayout()
    assert(calls == 2 and #timers == 2, "startup lost a fresh burst after canceling its drained timer")
    NS.IsCombatLocked = function() return true end
    timers[1]()
    timers[2]()
    assert(calls == 2 and deferred == 0, "startup queued a second skin refresh during lockdown")
    C_Timer, NS.CombatGate, NS.IsCombatLocked = timer, gate, isLocked
end
assert(#heard == 2, "a failing theme listener stopped the others")
assert(#reported == 3 and reported[3]:find("foreign listener failed", 1, true))

local function Reported(text)
    for index = 1, #reported do
        if reported[index]:find(text, 1, true) then return true end
    end
    return false
end

-- Only the affected native families are loaded in the unlocked reload
-- pass. Installed-but-disabled and already loaded targets are skipped.
do
    local client, windows, loader = NS.Client, NS.GenericWindows, C_AddOns
    local lock, groupFinder, enums = NS.IsCombatLocked, C_LFGList, Enum
    local loaded = { Blizzard_Professions = true }
    local calls = {}
    local categories = { profession = true, group = false }
    local style = 0
    C_LFGList = { GetPremadeGroupFinderStyle = function() return style end }
    Enum = { PremadeGroupFinderStyle = { Vanilla = 1 } }
    NS.Client = {
        isForever = true,
        HasAddOn = function() return true end,
        IsAddOnLoaded = function(addon) return loaded[addon] == true end,
    }
    NS.GenericWindows = { IsCategoryEnabled = function(name) return categories[name] end }
    C_AddOns = { LoadAddOn = function(addon)
        calls[#calls + 1] = addon
        loaded[addon] = true
    end }
    NS.DB.skins.playerSpells, NS.DB.skins.blizzardWindows = true, true
    NS.IsCombatLocked = function() return true end
    Adapters.PrepareReloadWindows()
    assert(#calls == 0, "reload preparation ran in actual lockdown")
    NS.IsCombatLocked = function() return false end
    Adapters.PrepareReloadWindows()
    assert(#calls == 1 and calls[1] == "Blizzard_PlayerSpells", "reload preparation ignored a loaded or disabled window")
    categories.group = true
    Adapters.PrepareReloadWindows()
    assert(#calls == 1, "a different LFG mode loaded the Vanilla window")
    style, loaded.Blizzard_Professions = 1, nil
    Adapters.PrepareReloadWindows()
    assert(not loaded.Blizzard_GroupFinder_VanillaStyle,
        "the skin took over the secure Forever Group Finder load")
    assert(#calls == 2 and loaded.Blizzard_Professions,
        "reload preparation missed professions or loaded an unexpected window")
    NS.Client.isForever = false
    loaded.Blizzard_PlayerSpells = nil
    Adapters.PrepareReloadWindows()
    assert(#calls == 2, "reload preparation ran on Retail")
    NS.DB.skins.playerSpells, NS.DB.skins.blizzardWindows = nil, nil
    NS.Client, NS.GenericWindows, C_AddOns, NS.IsCombatLocked = client, windows, loader, lock
    C_LFGList, Enum = groupFinder, enums
end

-- A skin reload that starts in combat can arm the Social UI's native opening.
do
    local calls, interactions = 0, 0
    local windows, gate, isLocked = NS.GenericWindows, NS.CombatGate, NS.IsCombatLocked
    local social = true
    NS.GenericWindows = {
        IsCategoryEnabled = function(name) return name == "social" and social end,
        PrepareInteractionWindows = function(owner)
            assert(owner == "blizzardWindows")
            interactions = interactions + 1
        end,
    }
    NS.CombatGate = { RunOrDefer = function() return false, "combat" end }
    NS.IsCombatLocked = function() return true end
    NS.SocialUISkin = { Apply = function(owner)
        assert(owner == "blizzardWindows", "combat startup changed the Social UI skin owner")
        calls = calls + 1
    end }
    NS.DB.skins.worldMap = false
    Adapters.Apply("blizzardWindows")
    assert(calls == 1, "single adapter apply did not arm the Social UI during combat")
    Adapters.ApplyAll()
    assert(calls == 2, "combat startup did not arm the Social UI")
    social = false
    Adapters.ApplyAll()
    social = true
    NS.DB.skins.blizzardWindows = false
    Adapters.Apply("blizzardWindows")
    NS.DB.skins.blizzardWindows, NS.DB.enabled = nil, false
    Adapters.ApplyAll()
    assert(calls == 2, "combat startup ignored the Social UI skin toggles")
    assert(interactions == 3, "combat startup missed the NPC/mail catalog or armed it with the skin disabled")
    NS.DB.skins.worldMap, NS.DB.enabled, NS.SocialUISkin = nil, true, nil
    NS.GenericWindows, NS.CombatGate, NS.IsCombatLocked = windows, gate, isLocked
end

-- The icon tree and window controls that follow an adapter's own callbacks
-- belong to the same boundary: ApplyAll reports them and goes on.
applied, reported = {}, {}
local tree = Definition("tree-fails")
tree.trackIconTree = true
assert(Adapters.Register(tree))
assert(Adapters.Register(Definition("after-tree")))
NS.Checkmarks.TrackControlTree = function(_, id)
    if id == "tree-fails" then error("icon tree failed") end
end
assert(Adapters.ApplyAll() == true)
assert(applied[#applied] == "after-tree" and Adapters.status["after-tree"].state == "applied",
    "an adapter whose icon tree raised stopped the adapters after it")
assert(Adapters.status["tree-fails"].state == "error" and Reported("icon tree failed"),
    "an icon tree error was not reported on its adapter")
NS.Checkmarks.TrackControlTree = function() end

-- Every sub-skin of the Blizzard window adapter is its own boundary, when it
-- applies and when it releases.
local PART_NAMES = { "DeepWindows", "SemanticHUD", "SharedChrome", "UIPanelButtons", "CommonMenus",
    "Commerce", "CharacterPanel", "InspectPanel", "SocialUISkin", "MajorWindows", "LegacyWindows",
    "CommonArt", "ForeverGroupFinder", "ForeverLegacyTree" }
local partCalls = {}
for _, name in ipairs(PART_NAMES) do
    NS[name] = {
        Apply = function()
            partCalls[name .. ":apply"] = true
            if name == "SharedChrome" then error("shared chrome apply failed") end
            return true
        end,
        Disable = function()
            partCalls[name .. ":disable"] = true
            if name == "SharedChrome" then error("shared chrome disable failed") end
            return true
        end,
    }
end
local genericReleased = false
NS.GenericWindows = {
    ApplyAll = function() return true, "applied" end,
    IsCategoryEnabled = function() return true end,
    Disable = function() genericReleased = true; return true end,
}
NS.TutorialPointers = { Enable = function() end, Disable = function() end }
NS.MacroWindow = { Start = function() end }
NS.Client.isForever = false
NS.BlizzardCatalog = Frame()
reported = {}
assert(Adapters.Apply("blizzardWindows") == true,
    "a failing window part stopped the Blizzard window adapter")
for _, name in ipairs(PART_NAMES) do
    assert(partCalls[name .. ":apply"], "a failing window part stopped " .. name)
end
assert(Adapters.GetStatus("blizzardWindows") == "partial" and Reported("shared chrome apply failed"),
    "a failing window part was not reported as a partial apply")
NS.DB.skins.blizzardWindows = false
reported = {}
Adapters.Apply("blizzardWindows")
for _, name in ipairs(PART_NAMES) do
    assert(partCalls[name .. ":disable"], "a failing window part kept " .. name .. " skinned")
end
assert(genericReleased and Adapters.GetStatus("blizzardWindows") == "error"
    and Reported("shared chrome disable failed"),
    "a window part that failed to release was not reported")

-- Every part module loads before Blizzard.lua, so no part is probed for
-- being loaded: a part that raises before it starts (here its module table
-- is gone) is reported like any raising part, and the parts after it still
-- apply and release.
local commonMenus = NS.CommonMenus
NS.CommonMenus = nil
partCalls = {}
NS.DB.skins.blizzardWindows = true
reported = {}
Adapters.Apply("blizzardWindows")
for _, name in ipairs(PART_NAMES) do
    assert(name == "CommonMenus" or partCalls[name .. ":apply"],
        "a raising window part stopped " .. name)
end
assert(Adapters.GetStatus("blizzardWindows") == "partial" and Reported("a nil value"),
    "a window part without its module was not reported as a partial apply")
NS.DB.skins.blizzardWindows = false
reported = {}
Adapters.Apply("blizzardWindows")
for _, name in ipairs(PART_NAMES) do
    assert(name == "CommonMenus" or partCalls[name .. ":disable"],
        "a raising window part kept " .. name .. " skinned")
end
assert(Adapters.GetStatus("blizzardWindows") == "error" and Reported("a nil value"),
    "a window part without its module released as complete")
NS.CommonMenus = commonMenus

-- Login stages: each one is its own boundary, so the later stages and the
-- API clients still start.
local frames = {}
CreateFrame = function()
    local frame = { events = {} }
    function frame:SetScript(_, script) self.script = script end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    frames[#frames + 1] = frame
    return frame
end
local stages = {}
local function Stage(name)
    return function() stages[#stages + 1] = name end
end
local tooltipCore, appearanceListener = { Tooltips = { RefreshTheme = Stage("tooltips") } }, nil
local life = {
    Safety = NS.Safety,
    Registry = { AddListener = function(_, callback) appearanceListener = callback end },
    SuiteCore = function() return tooltipCore end,
    Client = {},
    InitializeLocalization = function() end,
    Database = { Initialize = function() end },
    Theme = { RefreshDynamicLook = Stage("look") },
    BlizzardYellow = { Apply = function() error("gold text failed") end },
    Checkmarks = { Apply = Stage("checkmarks") },
    Typography = { ApplyConfigured = Stage("typography") },
    Adapters = { ApplyAll = Stage("adapters") },
    PublicAPI = { OnDatabaseReady = function() end, OnPlayerLogin = Stage("api") },
}
reported = {}
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Lifecycle.lua"))("MSUF_Suite_Skin", life)
local lifecycle = frames[#frames]
lifecycle.script(lifecycle, "PLAYER_LOGIN")
assert(table.concat(stages, ",") == "look,checkmarks,typography,adapters,api"
    and Reported("gold text failed"), "a failing login stage stopped the stages after it")
appearanceListener(life, "theme", "look")
assert(stages[#stages] == "tooltips", "appearance changes missed the Suite tooltip consumer")

-- Normal skin login warms the hidden LoD panel through the native callback,
-- after PLAYER_LOGIN dispatch. Enabled profile and real-lockdown gates are
-- sampled at execution, including opt-in after a disabled startup.
do
    local previousTimer, previousAddOns, previousEvents, previousSpells = C_Timer, C_AddOns, EventUtil, PlayerSpellsFrame
    local function NativeSpellsLogin(forever, masterEnabled, adapterEnabled, enterCombat, failPreparation)
        local timers, jobs = {}, {}
        local locked, loaded, loads, paints, continuation = false, false, 0, 0
        local loadReason = forever and "Forever" or "Retail"
        PlayerSpellsFrame = nil
        C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
        dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)
        EventUtil = { ContinueOnAddOnLoaded = function(addon, callback)
            assert(addon == "Blizzard_PlayerSpells" and not continuation)
            continuation = callback
        end }
        local function NativeLoad()
            loaded, PlayerSpellsFrame = true, Frame()
            continuation()
        end
        C_AddOns = { LoadAddOn = function(addon)
            assert(not locked and not loaded and addon == "Blizzard_PlayerSpells")
            loads = loads + 1
            if not failPreparation then NativeLoad() end
        end }
        local function Noop() end
        local engine = {
            SuiteCore = function() return tooltipCore end,
            SpellLearning = { SyncTrainerNotice = Noop },
            DB = { enabled = masterEnabled, skins = { playerSpells = adapterEnabled } },
            Client = { isMainline = true, isForever = forever,
                HasAddOn = function(addon) return addon == "Blizzard_PlayerSpells" end,
                IsAddOnLoaded = function() return loaded end },
            IsCombatLocked = function() return locked end,
            CombatGate = { RunOrDefer = function(key, callback) jobs[key] = callback end },
            Safety = NS.Safety,
            InitializeLocalization = Noop,
            Database = { Initialize = Noop },
            PublicAPI = { OnDatabaseReady = Noop, OnPlayerLogin = Noop },
            Theme = { RefreshDynamicLook = Noop },
            BlizzardYellow = { Apply = Noop },
            Checkmarks = { Apply = Noop, TrackControlTree = Noop },
            Typography = { ApplyConfigured = Noop },
            Registry = { AddListener = Noop, RefreshAll = Noop, NotifyListeners = Noop },
            WindowControls = NS.WindowControls,
            PlayerSpellsSkin = {
                Apply = function(frame)
                    assert(not locked and frame == PlayerSpellsFrame)
                    paints = paints + 1
                    return true
                end,
                Disable = Noop,
            },
        }
        assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/Blizzard.lua"))("MSUF_Suite_Skin", engine)
        assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Lifecycle.lua"))("MSUF_Suite_Skin", engine)
        local adapters = engine.Adapters
        adapters.order = { "playerSpells" }
        local frame = frames[#frames]
        frame.script(frame, "PLAYER_LOGIN")
        assert(loads == 0 and paints == 0 and #timers == 1, loadReason .. " nested its native addon load in login")
        locked = enterCombat
        timers[1]()
        if enterCombat then
            assert(loads == 0 and jobs["adapters:prepare-combat-windows"], loadReason .. " attempted preparation during lockdown")
            locked = false
            jobs["adapters:prepare-combat-windows"]()
        elseif not masterEnabled then
            assert(loads == 0, loadReason .. " warmed a master-disabled skin")
            adapters.SetMasterEnabled(true)
        elseif not adapterEnabled then
            assert(loads == 0, loadReason .. " warmed a disabled PlayerSpells skin")
            adapters.SetEnabled("playerSpells", true)
        end
        if failPreparation then
            assert(loads == 1 and paints == 0 and not adapters.Apply("playerSpells"))
            assert(loads == 1 and adapters.GetStatus("playerSpells") == "waiting",
                "a refused warmup retried the Blizzard load or lost the native fallback")
            NativeLoad()
        end
        assert(loads == 1 and paints == 1 and adapters.GetStatus("playerSpells") == "applied",
            loadReason .. " did not prepare once through native ADDON_LOADED")
        adapters.PrepareCombatWindows()
        assert(loads == 1 and paints == 1, loadReason .. " repeated an already prepared pass")
    end
    NativeSpellsLogin(true, true, true, false)
    NativeSpellsLogin(false, true, true, true)
    NativeSpellsLogin(true, true, false, false)
    NativeSpellsLogin(false, false, true, false)
    NativeSpellsLogin(true, true, true, false, true)
    C_Timer, C_AddOns, EventUtil, PlayerSpellsFrame = previousTimer, previousAddOns, previousEvents, previousSpells
end

-- The profession category owns only its native crafting and book windows.
do
    local priorAddOns = C_AddOns
    local function CheckProfessionPreparation(forever, category, failCrafting, lockAfterCrafting)
        local loads, loaded, jobs = {}, {}, {}
        local locked = false
        C_AddOns = { LoadAddOn = function(addon)
            assert(not locked, "profession addon loaded during lockdown")
            loads[#loads + 1] = addon
            if addon ~= "Blizzard_Professions" or not failCrafting then loaded[addon] = true end
            if addon == "Blizzard_Professions" and lockAfterCrafting then locked = true end
        end }
        local engine = {
            DB = { enabled = true, skins = {} },
            Client = { isForever = forever, HasAddOn = function() return true end,
                IsAddOnLoaded = function(addon) return loaded[addon] == true end },
            IsCombatLocked = function() return locked end,
            Safety = NS.Safety,
            CombatGate = { RunOrDefer = function(key, callback) jobs[key] = callback end },
            WindowControls = NS.WindowControls,
            GenericWindows = { IsCategoryEnabled = function(key) return key == "profession" and category end },
        }
        assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/Blizzard.lua"))("MSUF_Suite_Skin", engine)
        local adapters = engine.Adapters
        assert(adapters.Replace(Definition("blizzardWindows", function() return true, "partial" end)))
        assert(adapters.Apply("blizzardWindows") and #loads == 0,
            "native professions loaded before the login boundary")
        locked = true
        adapters.PrepareCombatWindows()
        assert(#loads == 0, "native professions loaded before unlock")
        locked = false
        local function RunDeferredPreparation()
            local callback = assert(jobs["adapters:prepare-combat-windows"])
            jobs["adapters:prepare-combat-windows"] = nil
            callback()
        end
        if category then
            RunDeferredPreparation()
        else
            assert(not next(jobs), "disabled profession category kept a combat job")
            assert(adapters.Apply("blizzardWindows") and #loads == 0, "disabled professions loaded anyway")
            category = true
            assert(adapters.Apply("blizzardWindows"), "enabled profession category was not reapplied")
        end
        if lockAfterCrafting then
            assert(locked and #loads == 1, "crafting load did not exercise the nested combat edge")
            locked = false
            RunDeferredPreparation()
        end
        assert(loads[1] == "Blizzard_Professions" and #loads == (forever and 1 or 2)
            and (forever or loads[2] == "Blizzard_ProfessionsBook"),
            "wrong native profession addons prepared for the client")
        adapters.PrepareCombatWindows()
        adapters.Apply("blizzardWindows")
        assert(#loads == (forever and 1 or 2), "profession warmup retried an attempted native addon")
    end
    CheckProfessionPreparation(true, true, true)
    CheckProfessionPreparation(false, false, false, true)
    C_AddOns = priorAddOns
end

-- Deferred combat jobs: each job is its own boundary within one drain.
-- CombatGate times its drain (about 4 ms per frame); these jobs cost nothing.
debugprofilestop = function() return 0 end
local locked = false
InCombatLockdown = function() return locked end
local gate = { Safety = NS.Safety, IsCombatLocked = function() return locked end }
assert(loadfile(root .. "/MSUF_Suite/Appearance/CombatGate.lua"))("MSUF_Suite_Skin", gate)
local gateFrame = frames[#frames]
local ran = {}
locked = true
for index = 1, 6 do
    gate.CombatGate.RunOrDefer("job" .. index, function()
        ran[#ran + 1] = index
        if index == 2 or index == 5 then error("deferred job " .. index .. " failed") end
    end)
end
assert(gateFrame.events.PLAYER_REGEN_ENABLED and gate.CombatGate.GetPendingCount() == 6)
locked = false
reported = {}
gateFrame.script(gateFrame, "PLAYER_REGEN_ENABLED")
assert(#ran == 6 and #reported == 2, "a failing deferred job stopped the drain")
assert(gate.CombatGate.GetPendingCount() == 0 and not gateFrame.events.PLAYER_REGEN_ENABLED,
    "the drain left jobs or its event behind")

-- Checkmark tree walks: a visit that raises is reported and releases the
-- shared walk state; the Settings row walk restores its state the same way.
local function NoAction() return false end
local marks = {
    Safety = NS.Safety,
    DB = { enabled = true },
    IsCombatLocked = function() return false end,
    Registry = { AddListener = function() end, RegisterRootFlush = assert },
    Theme = { GetColor = function() return 1, 1, 1, 1 end },
    -- BlizzardYellow loads before, WindowActionSkin after these files; no
    -- button here is a window action.
    BlizzardYellow = { TrackDropdown = function() end },
    WindowActionSkin = { HasOwnedStates = NoAction, GetExplicitKind = NoAction, IsApplied = NoAction },
}
for _, file in ipairs({ "Core/Checkmarks.lua", "Core/CheckmarksMenus.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", marks)
end
local brokenRoot = Frame()
brokenRoot.GetNormalTexture = function() error("button texture failed") end
reported = {}
local changed, nodes = marks.Checkmarks.TrackControlTree(brokenRoot, "walk-contract")
assert(changed == false and nodes == 0 and Reported("button texture failed"),
    "a raising tree visit escaped the walk")
local healthy = Frame()
healthy.GetChildren = function() return Frame(), Frame() end
reported = {}
changed, nodes = marks.Checkmarks.TrackControlTree(healthy, "walk-contract")
assert(nodes == 3 and #reported == 0, "the walk after a failed one did not visit the whole tree")

EventRegistry = { RegisterCallback = function() end, UnregisterCallback = function() end }
ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
ButtonGroupBaseMixin = { Event = { Selected = "Selected" } }
local categories = Frame()
categories.ScrollBox = {
    RegisterCallback = function() end,
    UnregisterCallback = function() end,
    ForEachFrame = function() error("category rows failed") end,
}
reported = {}
assert(marks.Checkmarks.TrackSettingsCategories(categories, "settings-contract", {}) == true
    and Reported("category rows failed"), "a raising Settings row walk escaped")
EventRegistry, ScrollBoxListMixin, ButtonGroupBaseMixin = nil, nil, nil

-- The master switch: each stage is its own boundary, so a stage that raises
-- is reported and the later stages and the listeners still run.
local masterStages = {}
local function MasterStage(name)
    return function() masterStages[#masterStages + 1] = name end
end
NS.BlizzardYellow = { Apply = function() error("gold text stage failed") end }
NS.Checkmarks.Apply = MasterStage("checkmarks")
NS.Typography = { ApplyConfigured = MasterStage("typography") }
local masterOwner, masterHeard = {}, nil
NS.Registry.AddListener(masterOwner, function(_, domain, key)
    if domain == "adapter" then masterHeard = key end
end)
reported = {}
assert(Adapters.SetMasterEnabled(true) and table.concat(masterStages, ",") == "checkmarks,typography"
    and masterHeard == "master" and Reported("gold text stage failed"),
    "a failing master switch stage stopped the stages after it")

assert(Adapters.SetBlizzardWindowsEnabled(false) and NS.DB.enabled and masterHeard == "blizzardWindowsEnabled",
    "native switch disabled the public engine")
assert(Adapters.GetStatus("after") == "disabled", "native switch left a native adapter on")
assert(Adapters.SetMasterEnabled(false) and Adapters.SetMasterEnabled(true) and NS.DB.blizzardWindowsEnabled == false,
    "master cycle lost the native window preference")

-- Blizzard's windows chosen in the setup keep the preset's Micro Bar; the switch on the Skinning page alone takes it along.
do
    local icons, skins, menu, micro = NS.DB.icons, NS.DB.skins, _G.MicroMenu, NS.MicroMenuSkin
    local bar
    NS.DB.icons, NS.DB.skins = { microMenu = {} }, { microMenu = true }
    _G.MicroMenu = Frame()
    NS.MicroMenuSkin = { Apply = function() bar = true return true end, Disable = function() bar = false return true end }
    for _, keep in ipairs({ false, true }) do
        NS.DB.icons.microMenu.keepWithBlizzardWindows = keep
        assert(Adapters.SetBlizzardWindowsEnabled(true) and bar == true, "the Micro Bar does not start with the windows")
        assert(Adapters.SetBlizzardWindowsEnabled(false) and bar == keep, "Blizzard's windows and the Micro Bar: " .. tostring(keep))
    end
    NS.DB.icons, NS.DB.skins, _G.MicroMenu, NS.MicroMenuSkin = icons, skins, menu, micro
end

-- Profile activation and the look: each stage is its own boundary, and the
-- Suite's look callback is foreign code.
local engine = {
    Client = { isForever = false },
    FontFaces = { "friz", "arial", "morpheus", "skurri", "sharedMedia", "custom" },
    IsCombatLocked = function() return false end,
}
-- The skin's profile names follow the Suite's rule (MSUF_Suite/Core/Database.lua).
dofile(root .. "/tools/tests/suite_test_support.lua").SuiteProfileNames(root)
MSUFSuite.Suite = MSUFSuite.Suite or {}
assert(loadfile(root .. "/MSUF_Suite/Core/WindowGrip.lua"))("MSUF_Suite", MSUFSuite)
engine.SuiteCore = function() return MSUFSuite end
for _, file in ipairs({ "Core/Defaults.lua", "Core/DefaultsLooks.lua", "Core/Database.lua", "Core/DatabaseProfiles.lua", "../tools/fixtures/appearance_safety.lua",
    "Core/Registry.lua", "Core/Theme.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", engine)
end
engine.RootDB = { activeProfile = "Default", profiles = {
    Default = engine.CopyValue(engine.Defaults), Raid = engine.CopyValue(engine.Defaults) } }
engine.DB = engine.RootDB.profiles.Default
local savedSuiteDB = MSUFSuiteDB
for _, suiteWindows in ipairs({ true, false }) do
    MSUFSuiteDB = { skinEnabled = suiteWindows }
    for _, normalize in ipairs({ engine.Database.Normalize, engine.Database.SanitizeProfile }) do
        local migrated = normalize({ enabled = false })
        assert(migrated.enabled == suiteWindows and migrated.blizzardWindowsEnabled == false, "old switch migration")
        migrated.enabled = true
        assert(normalize(migrated).blizzardWindowsEnabled == false, "lost saved native preference")
    end
end
MSUFSuiteDB = savedSuiteDB
local profileStages = {}
engine.Typography = {
    Restore = function() end,
    ApplyConfigured = function() error("typography stage failed") end,
}
engine.Adapters = { ApplyAll = function() profileStages[#profileStages + 1] = "adapters" end }
local engineOwner, engineHeard = {}, {}
engine.Registry.AddListener(engineOwner, function(_, domain, key)
    engineHeard[#engineHeard + 1] = domain .. ":" .. key
end)
reported = {}
assert(engine.Database.SetActiveProfile("Raid") and profileStages[1] == "adapters"
    and engineHeard[1] == "profile:activate" and Reported("typography stage failed"),
    "a failing profile stage stopped the stages after it")
-- The factory reset applies its profile through the same stages, announced
-- as a theme reset.
engineHeard, profileStages = {}, {}
engine.Database.ApplyActiveSettings("reset", "theme")
assert(profileStages[1] == "adapters" and engineHeard[1] == "theme:reset",
    "the shared profile apply did not run its stages or announce a theme reset")
_G.MSUFSuite = { Database = _G.MSUFSuite.Database,
    Suite = { ApplyGlobalLook = function() error("suite look failed") end } }
reported, engineHeard = {}, {}
assert(engine.Theme.ApplyLook("midnight") and engine.DB.theme.look == "midnight"
    and engineHeard[1] == "theme:look" and Reported("suite look failed"),
    "a failing Suite look stopped the skin look")
_G.MSUFSuite = nil

print("Suite skin dispatch: failing foreign adapters and listeners are reported and isolated")
