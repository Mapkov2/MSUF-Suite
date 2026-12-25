local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local combat, earlyCombat, queued, hooks, alphaWrites, mouseWrites, poolWalks = false, false, 0, 0, 0, 0, 0
local data, methods = {}, {}
local cleanupFrame
local staleCombat, startupLayout
local function Widget(alpha, click, motion)
    local frame = setmetatable({}, {
        __index = function(self, key) return methods[key] or data[self][key] end,
        __newindex = function(_, key) error("addon wrote native field " .. key) end,
    })
    data[frame] = { alpha = alpha, click = click, motion = motion, hooks = {} }
    return frame
end
function methods:GetAlpha() return data[self].alpha end
function methods:SetAlpha(value)
    data[self].alpha = value
    alphaWrites = alphaWrites + 1
    local callback = data[self].hooks.SetAlpha
    if callback then callback(self, value) end
end
function methods:IsMouseClickEnabled() return data[self].click end
function methods:IsMouseMotionEnabled() return data[self].motion end
function methods:EnableMouse(value)
    assert(not combat and (not earlyCombat or startupLayout), "protected mouse write during combat")
    data[self].click, data[self].motion = value, value
    mouseWrites = mouseWrites + 1
end
function methods:SetMouseClickEnabled(value)
    assert(not combat and not earlyCombat, "protected mouse write during combat")
    data[self].click = value
    mouseWrites = mouseWrites + 1
end
function methods:SetMouseMotionEnabled(value)
    assert(not combat and not earlyCombat, "protected mouse write during combat")
    data[self].motion = value
    mouseWrites = mouseWrites + 1
end
function methods:GetShownBar() return data[self].shown end
function methods:ApplyPendingBarToShow()
    local d = data[self]
    -- XP OnShow occurs before GetShownBar observes the new assignment.
    d.shown = d.pending
    d.pending = nil
    local callback = d.hooks.ApplyPendingBarToShow
    if callback then callback(self) end
end
function methods:UpdateDividers(count)
    local d = data[self]
    for divider in pairs(d.active) do d.active[divider] = nil end
    for i = 1, count do
        d.dividers[i] = d.dividers[i] or Widget(.6, false, false)
        d.active[d.dividers[i]] = true
    end
    local callback = d.hooks.UpdateDividers
    if callback then callback(self) end
end
hooksecurefunc = function(frame, method, callback)
    assert(not data[frame].hooks[method], "duplicate hook")
    data[frame].hooks[method] = callback
    hooks = hooks + 1
end
local secret = setmetatable({}, { __eq = function() error("secret alpha compared") end,
    __tostring = function() error("secret alpha converted") end })
local function Container(forever)
    local container, xp, rep, tick = Widget(.75), Widget(.8, false, true), Widget(.9, true, true), Widget(.7, true, false)
    data[xp].ExhaustionTick = tick
    data[container].bars = { [4] = xp, [1] = rep }
    data[container].shown = xp
    data[container].BarFrameTexture = Widget(secret)
    if forever then
        local active = {}
        data[container].active, data[container].dividers = active, {}
        data[container].HorizontalDividersPool = { EnumerateActive = function()
            poolWalks = poolWalks + 1
            return next, active, nil
        end }
        container:UpdateDividers(9)
    end
    return container, xp, rep, tick
end
local nativeUpdate = methods.UpdateDividers
-- xpOnly: the player keeps Blizzard's other bars (the second switch off).
local function Load(forever, xpOnly)
    methods.UpdateDividers = forever and nativeUpdate or nil
    local ns = { Client = { isForever = forever }, Text = function(text) return text end,
        AddQoLVisualStyle = function() end }
    assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", ns)
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/QualityOfLifeIndicators.lua"))("MSUF_Suite", ns)
    local defaults = {}
    for key, rule in pairs(ns.SuiteCatalog.xpBar.rules) do defaults[key] = rule.default end
    assert(defaults.hideBlizzard == true, "the Blizzard XP toggle is not default on")
    assert(defaults.hideBlizzardTracking == true, "a new profile keeps Blizzard's reputation bar in the XP bar's place")
    assert(ns.SuiteCatalog.xpBar.rules.hideBlizzardTracking.enableKey == "hideBlizzard", "the second switch does not follow the first")
    local rule = ns.SuiteCatalog.xpBar.rules.hideBlizzard
    assert(rule.label == "Hide Blizzard experience bar" and type(rule.default) == "boolean", "missing XP toggle")
    local module = { config = defaults }
    if xpOnly then defaults.hideBlizzardTracking = false end
    cleanupFrame = nil
    local private = { NS = { IsSecret = function(v) return rawequal(v, secret) end, IsCombatLocked = function() return combat end,
        InCombat = function(event)
            return combat or earlyCombat or staleCombat and event ~= "PLAYER_REGEN_ENABLED"
        end },
        Suite = { Queue = function(id) assert(id == "xpBar"); queued = queued + 1 end,
            CreateFrame = function()
                local frame = { events = {} }
                function frame:SetScript(_, callback) self.callback = callback end
                function frame:RegisterEvent(event) self.events[event] = true end
                function frame:UnregisterEvent(event) self.events[event] = nil end
                cleanupFrame = frame
                return frame
            end } }
    local main, xp, rep, tick = Container(forever)
    local secondary, xp2, rep2 = Container(forever)
    data[secondary].shown = rep2
    StatusTrackingBarManager = Widget(1, false, false)
    data[StatusTrackingBarManager].barContainers = { main, secondary }
    StatusTrackingBarInfo = { BarsEnum = { Experience = 4 } }
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/NativeExperienceBar.lua"))("MSUF_Suite_QualityOfLife", private)
    return private.NativeExperienceBar, module, main, xp, rep, tick, secondary, xp2, rep2, private.NS, ns
end
-- The defaults hide every Blizzard bar, whichever one its strip picks; the first switch alone shows them all again.
for _, forever in ipairs({ false, true }) do
    local native, module, _, xp, rep, _, _, xp2, rep2 = Load(forever)
    local function Hidden(want, message)
        native.Sync(module, true)
        assert((StatusTrackingBarManager:GetAlpha() == 0) == want and (xp:GetAlpha() == 0) == want and (rep:GetAlpha() == 0) == want
            and (xp2:GetAlpha() == 0) == want and (rep2:GetAlpha() == 0) == want, message)
    end
    Hidden(true, "Hide Blizzard experience bar left a Blizzard bar")
    module.config.hideBlizzard = false
    Hidden(false, "the switch off kept Blizzard bars hidden")
    module.config.hideBlizzard = true
    Hidden(true, "the switch on again left a Blizzard bar")
    native.Sync(module, false)
end
-- Saved profiles hold the old default as false: it moves once, a player's own choice stays.
do
    local migrate = select(11, Load(false)).MigrateBlizzardBars
    local function Check(hide, all, edited, wantHide, wantAll)
        local xp = { hideBlizzard = hide, hideBlizzardTracking = all }
        if edited == true then edited = { hideBlizzardTracking = true } end
        migrate({ xpBar = xp }, { moduleState = edited and { xpBar = { edited = edited } } })
        assert(xp.hideBlizzard == wantHide and xp.hideBlizzardTracking == wantAll,
            ("migrating %s/%s gave %s/%s"):format(tostring(hide), tostring(all), tostring(xp.hideBlizzard), tostring(xp.hideBlizzardTracking)))
    end
    Check(true, false, false, true, true)
    Check(true, false, true, true, false)
    Check(false, false, false, false, true)
    Check(false, true, true, true, true)
    Check(false, true, false, true, true)
    Check(false, true, { hideBlizzard = true, hideBlizzardTracking = true }, true, true)
    Check(false, true, { hideBlizzard = true }, false, true)
    Check(false, true, { hideBlizzard = true, hideBlizzardTracking = 0 }, false, true)
    Check(false, true, { hideBlizzard = "false" }, true, true)
    migrate({}, {})
end
do
    local native, module, _, xp, _, _, _, _, _, ns = Load(true)
    local before = queued
    earlyCombat, startupLayout, ns.startingBeforeLockdown = true, true, true
    combat = true
    native.Sync(module, true)
    assert(queued == before + 1 and StatusTrackingBarManager:GetAlpha() == 1,
        "the reload scope bypassed actual lockdown")
    combat = false
    native.Sync(module, true)
    assert(queued == before + 1 and StatusTrackingBarManager:GetAlpha() == 0 and xp:GetAlpha() == 0,
        "Forever combat reload left Blizzard tracking chrome over the ActionBar")
    ns.startingBeforeLockdown, earlyCombat, startupLayout = nil, false, nil
end
for _, forever in ipairs({ false, true }) do
    hooks, alphaWrites, mouseWrites, poolWalks = 0, 0, 0, 0
    local native, module, main, xp, rep, tick, secondary, xp2, rep2 = Load(forever, true)
    native.Sync(module, true)
    assert(xp:GetAlpha() == 0 and xp2:GetAlpha() == 0, "both XP children must be hidden")
    assert(main.BarFrameTexture:GetAlpha() == 0, "the XP frame border remained visible")
    assert(secondary.BarFrameTexture:GetAlpha() == secret and rep2:GetAlpha() == .9,
        "the secondary reputation bar was suppressed")
    assert(not xp:IsMouseMotionEnabled() and not tick:IsMouseClickEnabled(), "invisible XP still accepts the mouse")
    assert(main:GetAlpha() == .75 and main:GetShownBar() == xp, "native container selection/fading was changed")
    if forever then
        for divider in pairs(data[main].active) do assert(divider:GetAlpha() == 0, "floating XP divider") end
        main:UpdateDividers(19)
        for divider in pairs(data[main].active) do assert(divider:GetAlpha() == 0, "new keyboard XP divider remained visible") end
        main:UpdateDividers(9)
        for divider in pairs(data[main].active) do assert(divider:GetAlpha() == 0, "layout restored XP dividers") end
    end

    local artifact, artifactTick = Widget(.67, true, false), Widget(.53, false, true)
    data[artifact].Tick = artifactTick
    data[main].bars[3] = artifact
    module.config.hideBlizzardTracking = true
    native.Sync(module, true)
    assert(xp:GetAlpha()==0 and rep:GetAlpha()==0 and artifact:GetAlpha()==0 and xp2:GetAlpha()==0 and rep2:GetAlpha()==0,
        'all-progress mode did not hide all native bars')
    assert(secondary.BarFrameTexture:GetAlpha()==0 and not rep:IsMouseClickEnabled()
        and not artifactTick:IsMouseMotionEnabled(),'all-progress mode retained chrome/mouse')
    if forever then
        for divider in pairs(data[secondary].active)do assert(divider:GetAlpha()==0,'all-progress secondary divider visible')end
    end
    assert(StatusTrackingBarManager:GetAlpha() == 0, "all-progress manager left native frame artwork visible")
    -- Child animation/skinning can repaint chrome; the ancestor still hides it.
    main.BarFrameTexture:SetAlpha(1)
    assert(StatusTrackingBarManager:GetAlpha() == 0, "child repaint exposed native progress chrome")
    main.BarFrameTexture:SetAlpha(secret)
    module.config.hideBlizzardTracking=false
    native.Sync(module,true)
    assert(StatusTrackingBarManager:GetAlpha() == 1, "all-to-XP retained the hidden manager")
    assert(xp:GetAlpha()==0 and xp2:GetAlpha()==0 and rep:GetAlpha()==.9 and rep2:GetAlpha()==.9
        and artifact:GetAlpha()==.67,'all to XP-only failed to restore non-XP bars')
    assert(not artifact:IsMouseMotionEnabled() and artifact:IsMouseClickEnabled()
        and artifactTick:IsMouseMotionEnabled() and not artifactTick:IsMouseClickEnabled(),
        'all to XP-only lost split mouse state')
    assert(main.BarFrameTexture:GetAlpha()==0 and secondary.BarFrameTexture:GetAlpha()==secret,
        'all to XP-only restored wrong container chrome')
    if forever then
        for divider in pairs(data[secondary].active)do assert(divider:GetAlpha()==.6,'all to XP-only lost secondary divider state')end
    end

    local a, m, p, h = alphaWrites, mouseWrites, poolWalks, hooks
    for _ = 1, 100 do native.Sync(module, true) end
    assert(alphaWrites == a and mouseWrites == m and poolWalks == p and hooks == h,
        "unchanged settings repeat native writes, hooks or divider walks")
    -- Native fades can finish in combat: only alpha sinks follow the swap.
    combat = true
    data[main].pending = rep
    main:ApplyPendingBarToShow()
    assert(main.BarFrameTexture:GetAlpha() == secret and rep:GetAlpha() == .9, "combat swap hid reputation")
    if forever then
        for _, divider in ipairs(data[main].dividers) do assert(divider:GetAlpha() == .6, "divider alpha not restored") end
    end
    data[secondary].pending = xp2
    secondary:ApplyPendingBarToShow()
    assert(secondary.BarFrameTexture:GetAlpha() == 0, "deferred secondary XP swap retained its border")
    module.config.hideBlizzard = false
    native.Sync(module, true)
    assert(queued > 0 and xp:GetAlpha() == 0, "combat lifecycle did not defer")
    combat, earlyCombat = false, true
    local q = queued
    native.Sync(module, true)
    assert(queued == q + 1, "the early combat edge did not defer")
    earlyCombat = false
    native.Sync(module, true)
    assert(xp:GetAlpha() == .8 and xp2:GetAlpha() == .8, "toggle off did not restore XP alpha")
    assert(not xp:IsMouseClickEnabled() and xp:IsMouseMotionEnabled(), "split XP mouse flags not restored")
    assert(tick:IsMouseClickEnabled() and not tick:IsMouseMotionEnabled(), "split rested mouse flags not restored")
    assert(secondary.BarFrameTexture:GetAlpha() == secret, "toggle off did not restore the border snapshot")
    module.config.hideBlizzard = true
    native.Sync(module, true)
    native.Sync(module, false)
    assert(xp:GetAlpha() == .8 and secondary.BarFrameTexture:GetAlpha() == secret, "module disable did not restore")
    a, p = alphaWrites, poolWalks
    data[main].pending = xp
    main:ApplyPendingBarToShow()
    assert(alphaWrites == a and poolWalks == p, "disabled native hooks did work")
    StatusTrackingBarManager = nil
    StatusTrackingBarInfo = nil
    native.Sync(module, true)
    StatusTrackingBarManager = Widget(1, false, false)
    data[StatusTrackingBarManager].barContainers = { main, secondary }
    StatusTrackingBarInfo = { BarsEnum = { Experience = 4 } }
    native.AddonLoaded(module, "ADDON_LOADED", "OtherAddon")
    assert(xp:GetAlpha() == .8, "unrelated addon load suppressed XP")
    native.AddonLoaded(module, "ADDON_LOADED", forever and "Blizzard_StatusTrackingBar" or "Blizzard_ActionBar")
    assert(xp:GetAlpha() == 0, "late native addon was not adopted")
    -- Stop/Fail releases the module context in combat; restoration cannot
    -- depend on the controller calling an inactive module's Disable again.
    combat = true
    native.Sync(module, false)
    assert(cleanupFrame and cleanupFrame.events.PLAYER_REGEN_ENABLED, "combat disable has no cleanup event")
    -- The native lockdown is over before PLAYER_REGEN_ENABLED is delivered.
    combat, earlyCombat, staleCombat = false, false, true
    cleanupFrame.callback(cleanupFrame, "PLAYER_REGEN_ENABLED")
    staleCombat = false
    assert(xp:GetAlpha() == .8 and not cleanupFrame.events.PLAYER_REGEN_ENABLED,
        "combat disable stranded native state or retained an idle listener")
    native.Sync(module, true)
    combat = true
    native.Sync(module, false)
    combat = false
    native.Sync(module, true)
    cleanupFrame.callback()
    assert(xp:GetAlpha() == 0 and not cleanupFrame.events.PLAYER_REGEN_ENABLED,
        "an old cleanup undid a later valid enable")
    native.Sync(module, false)
end
-- Native layout and animation completion can change alpha without
-- traversing an addon's Lua SetAlpha post-hook.
for _, forever in ipairs({ false, true }) do
    local native, module, main, xp, rep, tick, secondary, xp2, rep2 = Load(forever, true)
    native.Sync(module, true)
    data[xp].alpha, data[main.BarFrameTexture].alpha = 1, 1
    if forever then for divider in pairs(data[main].active) do data[divider].alpha = 1 end end
    data[main].pending = xp
    main:ApplyPendingBarToShow()
    assert(xp:GetAlpha() == 0 and main.BarFrameTexture:GetAlpha() == 0, "native repaint exposed XP or border")
    if forever then for divider in pairs(data[main].active) do assert(divider:GetAlpha() == 0) end end
    assert(rep2:GetAlpha() == .9 and main:GetAlpha() == .75)
    -- With only XP showing we can also suppress the ancestor. A reputation
    -- or honor selection must release it immediately, even during combat.
    combat = true
    secondary:ApplyPendingBarToShow()
    assert(StatusTrackingBarManager:GetAlpha() == 0, "lone native XP left its manager visible")
    data[StatusTrackingBarManager].alpha, data[xp].alpha = 1, 1
    if forever then main:UpdateDividers(9) else data[main].pending = xp; main:ApplyPendingBarToShow() end
    assert(StatusTrackingBarManager:GetAlpha() == 0 and xp:GetAlpha() == 0, "layout repaint revealed XP")
    data[secondary].pending = rep2
    secondary:ApplyPendingBarToShow()
    assert(StatusTrackingBarManager:GetAlpha() == 1 and rep2:GetAlpha() == .9, "XP-only mode hid a second bar")
    combat = false
    data[xp].alpha = 1
    native.Sync(module, true)
    assert(xp:GetAlpha() == 0, "world entry trusted stale alpha")
    local nextXP = Widget(1, false, true)
    data[main].bars[4], data[main].shown = nextXP, nextXP
    native.Sync(module, true)
    assert(nextXP:GetAlpha() == 0 and xp:GetAlpha() == .8 and tick:IsMouseClickEnabled(), "XP replacement not adopted")
    module.config.hideBlizzardTracking = true
    native.Sync(module, true)
    data[StatusTrackingBarManager].alpha = 1
    native.Sync(module, true)
    assert(StatusTrackingBarManager:GetAlpha() == 0, "manager was revealed")
    native.Sync(module, false)
    assert(nextXP:GetAlpha() == 1 and nextXP:IsMouseMotionEnabled())
end
-- Late native/skin alpha writes must not reveal an already adopted bar.
-- These occur without another settings refresh or a container selection edge.
for _, forever in ipairs({ false, true }) do
    local native, module, main, xp, rep, tick, secondary, xp2, rep2 = Load(forever, true)
    native.Sync(module, true)
    local m = mouseWrites
    combat = true
    local a = alphaWrites
    xp:SetAlpha(secret)
    assert(xp:GetAlpha() == 0, "a late alpha write revealed hidden Blizzard XP")
    assert(alphaWrites == a + 2, "XP alpha enforcement recursed or repeated writes")
    main.BarFrameTexture:SetAlpha(secret)
    assert(main.BarFrameTexture:GetAlpha() == 0, "a late alpha write revealed XP chrome")
    rep:SetAlpha(.42)
    assert(rep:GetAlpha() == .42, "XP-only suppression intercepted reputation alpha")
    if forever then
        for divider in pairs(data[main].active) do
            divider:SetAlpha(.35)
            assert(divider:GetAlpha() == 0, "a pooled divider alpha reset revealed XP chrome")
        end
    end
    assert(mouseWrites == m, "alpha enforcement changed protected mouse state in combat")
    combat = false
    native.Sync(module, false)
    assert(xp:GetAlpha() == secret and main.BarFrameTexture:GetAlpha() == secret,
        "disable lost the latest native alpha, including secret snapshots")
    if forever then
        for divider in pairs(data[main].active) do
            assert(divider:GetAlpha() == .35, "disable restored stale pooled divider alpha")
        end
    end
    xp:SetAlpha(.8)
    main.BarFrameTexture:SetAlpha(.55)
    assert(xp:GetAlpha() == .8 and main.BarFrameTexture:GetAlpha() == .55,
        "disabled hooks continued suppressing native alpha")
    module.config.hideBlizzardTracking = true
    native.Sync(module, true)
    combat = true
    StatusTrackingBarManager:SetAlpha(secret)
    rep:SetAlpha(.27)
    rep2:SetAlpha(.31)
    assert(StatusTrackingBarManager:GetAlpha() == 0 and rep:GetAlpha() == 0 and rep2:GetAlpha() == 0,
        "all-progress mode allowed a late native alpha reset")
    combat = false
    module.config.hideBlizzardTracking = false
    native.Sync(module, true)
    assert(StatusTrackingBarManager:GetAlpha() == secret and rep:GetAlpha() == .27 and rep2:GetAlpha() == .31,
        "all-to-XP mode lost the latest native alpha requests")
    assert(xp:GetAlpha() == 0, "all-to-XP mode revealed XP")
    local h = hooks
    native.Sync(module, false)
    native.Sync(module, true)
    assert(hooks == h, "re-enabling installed duplicate alpha hooks")
    native.Sync(module, false)
end
print("suite_xp_native_contract: OK (Retail/Forever, combat swaps, late alpha writes, restore, bounded native work)")
