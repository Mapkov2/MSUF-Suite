-- Real adapter and motion entrypoints. Rendering/texture streaming still needs
-- native acceptance; this contract pins who may animate the map's render tree.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message) assert(value, message) checks = checks + 1 end
local function Noop() end

local function Run(flavor)
    arg[2], arg[3] = flavor, "coverage"
    local H = assert(loadfile(root .. "/tools/tests/suite_skin_menu_transitions_contract.lua"))()
    arg[3] = nil
    local NS, Frame, Load = H.NS, H.Frame, H.Load
    Load("../MSUF_Suite/Appearance/CombatGate.lua")
    local jobs = {}
    NS.DB.skins = {}
    NS.Registry.QueueJob = function(callback) jobs[callback] = true end
    NS.Registry.NotifyListeners = Noop
    NS.WindowControls = { TrackFocus = Noop, Attach = Noop, DisableOwner = Noop, RefreshFrame = Noop }
    UIPanelWindows = { WorldMapFrame = { area = "left" } }
    NS.BlizzardCatalog = { FindByFrame = function() return { category = "map" } end }
    Load("Rendering/WindowControlPolicy.lua")
    NS.WindowMotion = { Watch = Noop, Unwatch = Noop }
    NS.Theme = { GetWindowAnimationMode = function() return "subtle" end }
    NS.Checkmarks.TrackControlTree = Noop
    NS.QuestText = { Activate = Noop, Deactivate = Noop }
    NS.Cosmetics = { Fade = Noop, RestoreOwner = Noop }
    NS.ScrollBarSkin = { SetScrollMotionProvider = Noop }
    NS.GenericWindows.SetScrollMotionProvider = Noop
    NS.SocialUISkin = { SetMotionProvider = Noop }
    NS.GenericWindows.SetCollapseMotionProvider = Noop
    NS.GenericWindows.SetMenuMotionProvider = function(track, release)
        NS.GenericWindows.TrackMenuMotion = track
        NS.GenericWindows.Disable = function(owner) release(owner) return true end
    end
    local painted = {}
    NS.Surface = { Attach = function(target, spec)
        painted[target] = spec
        return { spec = spec }
    end, SetVisible = Noop }
    NS.Surface.Ensure = NS.Surface.Attach
    NS.ControlSkin = { MarkFixedButtonSpec = function(spec) return spec end, ApplyButton = function() return {} end }
    EventRegistry = Frame()
    QuestLogQuests_Update = nil
    Load("Adapters/AdapterKit.lua")
    Load("Rendering/ScrollMotion.lua")
    Load("Rendering/LegacyScrollMotion.lua")
    Load("Rendering/CollapseCollectionRows.lua")
    Load("Rendering/CollapseCollections.lua")
    NS.CommunitiesSkin = {}
    NS.ForeverGroupFinder = { IsActivityList = function() return false end }
    NS.GenericWindows.IsPrivateMenuBranch = Noop
    Load("Rendering/MenuMotion.lua")
    Load("Adapters/WorldMapQuests.lua")
    Load("Adapters/WorldMap.lua")
    local Content, Menus, Legacy = NS.ContentMotion, NS.MenuMotion, NS.LegacyScrollMotion

    local function Flush()
        for _ = 1, 5 do
            if not next(jobs) then return end
            local pending = jobs
            jobs = {}
            for callback in pairs(pending) do callback() end
        end
        assert(not next(jobs), "map motion rediscovery did not settle")
    end
    local function Scroll(parent)
        local scroll, child = Frame(parent, true), Frame(nil, true)
        scroll.kind, scroll.scrollChild, scroll.Child = "ScrollFrame", child, child
        child.parent, scroll.children = scroll, { child }
        return scroll, child
    end
    local map = Frame(UIParent, true)
    function map:GetName() return "WorldMapFrame" end
    local canvasScroll, canvas = Scroll(map)
    -- A template without scroll scripts scrolls through SetVerticalScroll.
    -- The setter lives on the widget metatable, as on a real frame.
    local function SetterOnly(scroll)
        scroll.scripts.OnVerticalScroll, scroll.scripts.OnScrollRangeChanged = nil, nil
        local setter = scroll.SetVerticalScroll
        scroll.SetVerticalScroll = nil
        setmetatable(scroll, { __index = { SetVerticalScroll = setter,
            GetVerticalScrollRange = function(self) return self.range or 300 end } })
        return setter
    end
    local pan = SetterOnly(canvasScroll)
    -- MapCanvasScrollControllerMixin: the canvas eases its own pan and zoom.
    canvasScroll.SetNormalizedVerticalScroll = Noop
    local quest = Frame(map, true)
    function quest:GetName() return "QuestMapFrame" end
    local questScroll = Scroll(quest)
    local plainScroll = Scroll(quest)
    SetterOnly(plainScroll)
    map.ScrollContainer, map.QuestLog = canvasScroll, quest
    map.children, quest.children = { canvasScroll, quest }, { questScroll, plainScroll }
    canvas.smartNavigationIgnored = true
    map.OverscrollBG = Frame(map, true)
    map.children[#map.children + 1] = map.OverscrollBG
    local exploration, details = Frame(canvas, true), Frame(canvas, true)
    canvas.children = { exploration, details }
    exploration.alpha, details.alpha = 0, 0
    local updates = 0
    local function Loaded(frame) updates = updates + 1 frame.alpha = 1 end
    exploration:SetScript("OnUpdate", Loaded)
    details:SetScript("OnUpdate", Loaded)
    _G.WorldMapFrame, _G.QuestMapFrame = map, quest
    map:SetScript("OnShow", function() EventRegistry:TriggerEvent("WorldMapOnShow") end)
    map:Hide()
    quest:Hide()

    Check(NS.Adapters.Apply("worldMap"), flavor .. ": map skin failed to apply")
    map:Show()
    map:Fire("OnShow")
    Flush()
    Check(not Content.records[map], flavor .. ": cold open animated the map while detail tiles were loading")
    Check(not Menus.states[map] and not Menus.observers[canvas] and not Menus.observers[map.OverscrollBG],
        flavor .. ": motion discovery entered native map content")
    Check(exploration.alpha == 0 and details.alpha == 0, "skin overrode native texture-loading alpha")
    details:Fire("OnUpdate")
    exploration:Fire("OnUpdate")
    Check(updates == 2 and exploration.alpha == 1 and details.alpha == 1,
        "skin replaced native texture-loading scripts")

    -- Reopening the same map with the quest log visible reuses the loaded detail layer.
    map:Hide()
    map:Show()
    map:Fire("OnShow")
    quest:Show()
    quest:Fire("OnShow")
    Flush()
    Check(not Content.records[map] and details.alpha == 1, flavor .. ": reopen animated the loaded map")
    Check(Content.records[quest] and Content.records[quest].group:IsPlaying(), flavor .. ": quest opening fade missing")
    Content.records[quest].group:Finish()
    Check(painted[map] and painted[quest], flavor .. ": map or quest chrome was removed")
    Check(Legacy.states[questScroll] ~= nil, flavor .. ": quest list lost its scroll motion")
    -- Other menus can still encounter a map canvas during discovery.
    Check(Menus.TrackTarget(canvasScroll, "worldMap"), flavor .. ": canvas was not treated as a leaf")
    Check(Legacy.states[canvasScroll] == nil, flavor .. ": native map canvas was adopted as a legacy list")
    -- Pooled pins stay canvas children: walking them spends the discovery budget.
    for _, state in pairs(Menus.states) do
        for index = 1, state.length or 0 do
            Check(state.records[index].frame ~= canvas, flavor .. ": motion discovery entered native map content")
        end
    end
    Check(not painted[canvas] and not painted[exploration] and not painted[details],
        flavor .. ": semantic map content was skinned")

    -- A zoom jumps the canvas offset with its scale; a translation there slides the map.
    canvasScroll:SetVerticalScroll(64)
    -- A script hook here would become the canvas's own OnVerticalScroll handler.
    Check(not canvasScroll.hooks.OnVerticalScroll and not canvasScroll.hooks.OnScrollRangeChanged,
        flavor .. ": map canvas was given a scroll script")
    Check(Legacy.states[canvasScroll] == nil and canvasScroll.SetVerticalScroll == pan,
        flavor .. ": native map movement received a render translation")
    plainScroll:SetVerticalScroll(64)
    Check(not plainScroll.hooks.OnVerticalScroll and not plainScroll.hooks.OnScrollRangeChanged,
        flavor .. ": script-less list was given a scroll script")
    questScroll.scrollOffset = 32
    questScroll:Fire("OnVerticalScroll", 32)
    Flush()
    local travel = Legacy.states[plainScroll].current
    Check(travel ~= nil and travel.group:IsPlaying(), flavor .. ": setter-followed list lost its scroll motion")
    Check(Legacy.states[questScroll].current.group:IsPlaying(), flavor .. ": quest motion stopped working")
    -- A resized list: the next setter call must snap as the range event would.
    plainScroll.range = 900
    plainScroll:SetVerticalScroll(200)
    Check(not travel.group:IsPlaying() and Legacy.states[plainScroll].offset == 200,
        flavor .. ": a setter scroll after a resize eased across the old range")

    Check(NS.Adapters.SetEnabled("worldMap", false), "map skin failed to disable")
    Flush()
    Check(not NS.CombatGate.IsPending("world-map-quest-layout"), "disabled map retained a quest layout job")
    Check(not Content.HasOpeningFade(map) and not Content.HasOpeningFade(quest),
        "disable retained map opening motion")
    Check(not next(Legacy.states[questScroll].owners), "disable retained quest scroll ownership")
    Check(not Legacy.states[canvasScroll] or not next(Legacy.states[canvasScroll].owners),
        "disable retained native canvas ownership")
    Check(NS.Adapters.SetEnabled("worldMap", true), "map skin failed to re-enable")
    Flush()
    Check(next(Legacy.states[questScroll].owners), "re-enable lost quest scroll ownership")
    Check(not Content.HasOpeningFade(map) and Content.HasOpeningFade(quest), "re-enable changed map motion scope")
    Check(NS.Adapters.SetEnabled("worldMap", false), "final map release failed")
    _G.WorldMapFrame, _G.QuestMapFrame = nil, nil
    Check(H.ForeignWrites() == 0, "map motion wrote native geometry or alpha")
end

Run("Mainline")
Run("Forever")
print("Suite world map motion: " .. checks .. " checks passed (Mainline and Forever)")
