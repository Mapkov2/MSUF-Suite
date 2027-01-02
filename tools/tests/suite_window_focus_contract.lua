-- Native-window focus, geometry and lifecycle through the real control seam.
local root = assert(arg[1], "Suite root required")
local file = assert(io.open(root .. "/tools/tests/suite_window_controls_contract.lua", "rb"))
local source = file:read("*a")
file:close()
local stop = assert(source:find('assert(loadfile(arg[2] or root .. "/MSUF_Suite_Skin/Rendering/WindowControls.lua"))', 1, true))
local fixture = "issecretvalue = function(value) return type(value) == 'table' and value.secret == true end\n"
    .. source:sub(1, stop - 1) .. [[
return { NS = NS, Frame = Frame, frames = createdFrames, jobs = combatJobs, nextFrame = NextFrame }
]]
local checks = 0
local function Check(value, message) assert(value, message); checks = checks + 1 end
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    _G.combat, _G.combatEdge = false, false
    local H = assert(loadstring(fixture, "@window_focus_fixture"))()
    local NS, Frame = H.NS, H.Frame
    NS.Client.isForever = flavor == "Forever"
    NS.DB.theme = { look = "midnight", windowFocusDimming = true }
    -- Database.lua always normalizes this group (square outlines here).
    NS.DB.geometry = { roundWindows = false }
    NS.DB.windowControls.enabled = false
    -- No Suite-painted bag shell here: every tracked root is walked (WindowFocus.Track).
    NS.SuiteOwnership = { OwnsWindowGeometry = function() return true end, IsBagShell = function() return false end }
    local listeners, nativeHooks, veils = {}, {}, {}
    local gamepadTarget, gamepadCallbacks
    EventRegistry = {
        RegisterCallback = function(_, event, callback, owner)
            gamepadCallbacks = { event = event, callback = callback, owner = owner }
        end,
        UnregisterCallback = function() gamepadCallbacks = nil end,
    }
    GamepadMode = flavor == "Forever" and { FrameControlsManager = {
        GetActiveFrame = function() return gamepadTarget end,
    } } or nil
    local manager = {}
    function manager:GetOpenMenu() return self.root end
    function manager:OpenMenu(_, description)
        self.root = description.root
        for _, callback in ipairs(description.acquired) do callback(self.root) end
    end
    manager.OpenContextMenu = manager.OpenMenu
    Menu = { GetManager = function() return manager end }
    NS.Registry.AddListener = function(owner, callback) listeners[owner] = callback end
    local parentHook = hooksecurefunc
    hooksecurefunc = function(target, method, callback)
        if type(target) == "string" then return parentHook(target, method) end
        local native = assert(target[method])
        nativeHooks[#nativeHooks + 1] = { target, method }
        target[method] = function(...) local result = native(...); callback(...); return result end
    end
    local function Load(path) assert(loadfile(root .. "/MSUF_Suite_Skin/" .. path))("MSUF_Suite_Skin", NS) end
    -- Geometry captures the flavor at load time. The shared controls fixture
    -- initialized it before this loop selected its client.
    Load("Rendering/Geometry.lua")
    Load("Adapters/Catalog.lua")
    Load("Rendering/WindowControlUpdates.lua")
    Load("Rendering/WindowControls.lua")
    NS.WindowFocusVisual = {
        Create = function()
            local overlay = Frame(nil, UIParent)
            overlay:EnableMouse(false)
            local record = { overlay = overlay, rect = {}, shows = 0 }
            veils[#veils + 1] = record
            return record
        end,
        Show = function(record, rect, _, layer, level)
            local first = not record.dim
            record.dim, record.shows = true, record.shows + 1
            record.rect.left, record.rect.bottom = rect.left, rect.bottom
            record.rect.width, record.rect.height = rect.width, rect.height
            local point = record.overlay.point
            if not point then point = {}; record.overlay.point = point end
            point[1], point[2], point[3], point[4], point[5] = "BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect.left, rect.bottom
            record.overlay:SetSize(rect.width, rect.height)
            record.overlay:SetFrameStrata(layer)
            record.overlay:SetFrameLevel(level)
            if first then record.overlay:Show() end
        end,
        Hide = function(record) if record.dim then record.dim = false; record.overlay:Hide() end end,
        Refresh = function() end,
    }
    NS.FocusVeil = { SetWindowFocusProvider = function(opened, closed)
        NS.menuOpened, NS.menuClosed = opened, closed
    end }
    NS.Registry.GetSurface = function() return nil end
    Load("Rendering/WindowFocusContour.lua")
    Load("Rendering/WindowFocusGeometry.lua")
    Load("Rendering/WindowFocusLayers.lua")
    Load("Rendering/WindowFocusChrome.lua")
    Load("Rendering/WindowFocusPopups.lua")
    local settled, install = nil, NS.WindowControls.SetFocusProvider
    NS.WindowControls.SetFocusProvider = function(track, release, callback)
        settled = callback
        return install(track, release, callback)
    end
    Load("Rendering/WindowFocus.lua")
    local F, W = NS.WindowFocus, NS.WindowControls
    local driver = H.frames[#H.frames]
    -- The Suite core alone: the load-on-demand Modules runtime (Suite.CreateFrame) may be absent.
    local core = { Suite = {}, Finite = function(value) return type(value) == "number" end }
    function core.PixelLayoutRegion(art)
        function art:SetAllPoints(other) self.anchor = other end
        local create = art.CreateTexture
        function art:CreateTexture()
            local texture = create(self)
            function texture:SetWidth(width) self.width = width end
            return texture
        end
        return art
    end
    PixelUtil = { GetPixelToUIUnitFactor = function() return 1 end }
    assert(loadfile(root .. "/tools/fixtures/window_caption.lua"))("MSUF_Suite", core)
    NS.SuiteCore = function() return core end
    NS.Theme.GetColor = function() return .1, .2, .3, 1 end
    local foci, held = {}, false
    GetMouseFoci = function() return foci end
    IsMouseButtonDown = function() return held end
    local function Tick()
        if driver.scripts.OnUpdate then driver.scripts.OnUpdate(driver, 0.016) end
    end
    local function Click(frame, behind)
        foci[1], foci[2] = frame, behind
        if driver.events and driver.events.GLOBAL_MOUSE_DOWN then driver.scripts.OnEvent(driver, "GLOBAL_MOUSE_DOWN") end
    end
    local function Native(name, left, bottom, width, height)
        local frame = Frame(name, UIParent)
        _G[name] = frame
        frame.left, frame.bottom, frame.width, frame.height = left, bottom, width, height
        frame.top = bottom + height
        function frame:GetBottom() return self.bottom end
        function frame:IsVisible() return self.shown and self.parent.shown end
        function frame:Raise() self.frameLevel = self:GetFrameLevel() + 1 end
        function frame:StartSizing() self.sizing = true end
        frame.NineSlice = Frame(nil, frame)
        frame.NineSlice:SetFrameLevel(name == "PlayerSpellsFrame" and 5500 or 500)
        return frame
    end
    local function Dimmed(frame)
        local state = assert(F.records[frame])
        for _, record in ipairs(state.veils) do if record.dim then return true end end
        return false
    end
    local function Intersects(a, b)
        return a.left < b.left + b.width and b.left < a.left + a.width
            and a.bottom < b.bottom + b.height and b.bottom < a.bottom + a.height
    end
    local a = Native("CharacterFrame", 100, 100, 500, 500)
    local b = Native("ProfessionsFrame", 350, 250, 500, 450)
    local c = Native("PlayerSpellsFrame", 1100, 200, 500, 500)
    Check(not W.Attach(a, "windows") and F.records[a], "move-disabled window was not registered for focus")
    Check(not driver.events or not driver.events.GLOBAL_MOUSE_DOWN, "single window installed a global input listener")
    Check(F.records[a].outline == nil, "disabled outlines allocated artwork")
    NS.DB.theme.windowOutline = 1
    listeners[F](F, "appearance", "windowOutline")
    local outline = F.records[a].outline
    Check(outline and outline:IsShown() and outline:GetParent() == UIParent and outline.anchor == a and not outline.mouseEnabled,
        "a standalone native window did not get a passive outline")
    NS.DB.theme.windowOutline = 2
    listeners[F](F, "appearance", "windowOutline")
    Check(F.records[a].outline == outline and outline[1].height == 2 and outline[4].width == 2,
        "changing thickness did not resize the existing outline")
    -- Outline work of a fight waits in the real gate. The player's combat flag
    -- can outlast the regen event: the work then waits for the flag.
    local function AfterFight(change)
        local stub, timer, waits = NS.CombatGate, C_Timer.NewTimer, {}
        local gateNS = { IsCombatLocked = NS.IsCombatLocked, Safety = NS.Safety }
        assert(loadfile(root .. "/MSUF_Suite/Appearance/CombatGate.lua"))("MSUF_Suite", gateNS)
        local gateFrame = H.frames[#H.frames]
        NS.CombatGate = gateNS.CombatGate
        C_Timer.NewTimer = function(_, callback)
            waits[#waits + 1] = callback
            return { Cancel = function() end }
        end
        _G.combat = true
        change()
        _G.combat, _G.combatEdge = false, true
        for _, frame in ipairs({ driver, gateFrame }) do
            if frame.events and frame.events.PLAYER_REGEN_ENABLED then
                frame.scripts.OnEvent(frame, "PLAYER_REGEN_ENABLED")
            end
        end
        for _ = 1, 3 do if waits[1] then table.remove(waits, 1)() end end
        _G.combatEdge = false
        while waits[1] do table.remove(waits, 1)() end
        Check(NS.CombatGate.GetPendingCount() == 0, "outline work still waits after the fight")
        NS.CombatGate, C_Timer.NewTimer = stub, timer
    end
    AfterFight(function()
        a:Hide()
        a:Show()
        Check(not outline:IsShown(), "an outline was painted in combat")
    end)
    Check(outline:IsShown(), "a window opened in combat has no outline after the fight")
    Check(not driver.events.PLAYER_REGEN_ENABLED, "the outline waits for the end of another fight")
    AfterFight(function() a:Hide(); a:Show(); a:Hide() end)
    Check(not outline:IsShown(), "a window closed in combat got its outline back")
    a:Show()
    AfterFight(function() a:Hide(); a:Show(); F.ReleaseOwner("windows") end)
    Check(not outline:IsShown(), "a released window got its outline back after the fight")
    F.Track(a, "windows")
    Check(outline:IsShown(), "a window tracked again has no outline")
    -- The base look can already paint rounded corners with Round all windows
    -- off. Focus is registered before the adapter supplies its first shell.
    do
        local record = F.records[a]
        local shape, inset, paints
        local shell = { target = a, visible = true, spec = { role = "shell", radius = 8, inset = 0 } }
        local original = NS.Registry.GetSurface
        NS.Registry.GetSurface = function(target) if target == a then return shell end end
        NS.WindowFocusVisual.PaintRoundOutline = function(target, art, _, _, _, _, _, _, _, _, _, geometry, offset)
            Check(target == a, "rounded another window")
            shape, inset, paints = geometry, offset, (paints or 0) + 1
            art = art or Frame(nil, UIParent)
            art:SetFrameStrata(record.strata)
            art:SetFrameLevel(record.level)
            art:SetScale(target:GetEffectiveScale())
            art:Show()
            return art
        end
        local g = NS.DB.geometry
        g.family, g.radius, g.border = "round", 12, 1
        local function Paint()
            shell.geometry = NS.Geometry.Resolve(shell.spec)
            local observe = NS.Registry.surfaceObservers and NS.Registry.surfaceObservers[a]
            if observe then observe(shell) end
        end
        Paint()
        Check(not outline:IsShown() and shape == shell.geometry,
            "a late rounded shell kept the rectangular window outline")
        NS.WindowFocusVisual.PaintTooltipOutline = function(target)
            Check(target == a, "tooltip border attached to another window")
            return Frame(nil, UIParent)
        end
        NS.DB.theme.windowOutlineMatchTooltip = true
        listeners[F](F, "appearance", "windowOutlineMatchTooltip")
        Check(not NS.Registry.surfaceObservers and record.tooltipOutline:IsShown()
            and not outline:IsShown() and not record.roundOutline:IsShown(), "tooltip left the old outline active")
        NS.DB.theme.windowOutlineMatchTooltip = false
        listeners[F](F, "appearance", "windowOutlineMatchTooltip")
        Check(NS.Registry.surfaceObservers[a] and not record.tooltipOutline:IsShown()
            and record.roundOutline:IsShown(), "window outline did not resume after tooltip mode")
        local first = paints
        Paint()
        Check(first == paints, "a stable window repaint rebuilt its outline")
        local function Reopen(change)
            local before, art = paints, record.roundOutline
            a:Hide()
            Check(not art:IsShown() and not NS.Registry.surfaceObservers, "hidden outline still watched its shell")
            if change then change() end
            a:Show()
            Check(record.roundOutline == art and art:IsShown() and NS.Registry.surfaceObservers[a],
                "reopening lost the outline or its paint observer")
            Check(paints == before + (change and 1 or 0), "wrong paint count on reopen")
        end
        Reopen()
        Reopen(function() a.scale = .75 end)
        Reopen()
        Reopen(function() a.scale = 1 end)
        Reopen(function() PixelUtil.GetPixelToUIUnitFactor = function() return .8 end end)
        Reopen(function() PixelUtil.GetPixelToUIUnitFactor = function() return 1 end end)
        Reopen(function() NS.DB.theme.windowOutline = 4 end)
        Reopen(function() NS.DB.theme.windowOutline = 2 end)
        local tint = NS.Theme.GetColor
        Reopen(function() NS.Theme.GetColor = function() return .1, .2, .3, .7 end end)
        Reopen(function() NS.Theme.GetColor = tint end)
        Reopen(function() shell.spec.inset = 2 end)
        Check(inset == 2, "hidden inset change ignored")
        Reopen(function() shell.spec.inset = 0 end)
        Reopen(function()
            a.BorderFrame = Frame(nil, a)
            a.BorderFrame:SetFrameStrata("DIALOG")
            a.BorderFrame.NineSlice = Frame(nil, a.BorderFrame)
            a.BorderFrame.NineSlice:SetFrameLevel(850)
        end)
        Check(record.roundOutline:GetFrameLevel() == 880 and record.roundOutline:GetFrameStrata() == "DIALOG",
            "retained outline was below a late native border")
        Reopen(function() a.BorderFrame = nil end)
        Check(record.roundOutline:GetFrameLevel() == 530, "removed border kept its old level")
        for _, family in ipairs({ "round", "continuous", "squircle" }) do
            g.family = family
            for _, role in ipairs({ "shell", "popup" }) do
                shell.spec.role = role
                for _, radius in ipairs(NS.WindowRadii) do
                    g.roundWindows, g.windowRadius = true, radius
                    Paint()
                    Check(shape == shell.geometry and not outline:IsShown(), "wrong outline after a radius change")
                    Reopen()
                end
                g.roundWindows = false
                for step = 1, 5 do
                    NS.Geometry.SetSuiteShapes("rounded", "square", step, 1, true, true)
                    Paint()
                    Check(shape == shell.geometry and shape.radius == NS.Geometry.SuiteWindowRadius("rounded", step),
                        "a shape step reused the previous outline")
                    Reopen()
                end
                NS.Geometry.SetSuiteShapes(nil, nil)
            end
        end
        local discovery = record.scaleAtDiscovery
        record.scaleAtDiscovery = 1
        a:SetScale(1.3)
        Check(record.roundOutline:GetScale() == 1.3, "solo scale change missed the ring")
        a:SetScale(1)
        Check(record.roundOutline:GetScale() == 1, "return to the discovered scale retained a stretched ring")
        record.scaleAtDiscovery = discovery
        -- Shop and Help paint on a child. A stale child must never own
        -- the root's observer or override a replacement surface.
        local slice = a.NineSlice
        shell.target, shell.spec.parentShell = slice, true
        NS.Registry.GetSurface = function(node) if node == shell.target then return shell end end
        shell.spec.role, shell.spec.radius = "shell", 4
        shell.geometry = NS.Geometry.Resolve(shell.spec)
        NS.Registry.surfaceObservers[a](shell, a)
        Check(shape == shell.geometry and not NS.Registry.surfaceObservers[slice], "late child paint missed its window")
        Reopen()
        a:Hide()
        slice.parent = b
        a:Show()
        Check(outline:IsShown() and not record.roundOutline:IsShown(), "retained a reparented shell")
        a:Hide()
        slice.parent, a.NineSlice = a, Frame(nil, a)
        a:Show()
        Check(outline:IsShown() and not record.roundOutline:IsShown(), "retained a replaced shell")
        a.NineSlice = slice
        NS.Registry.surfaceObservers[a](shell, a)
        Check(record.roundOutline:IsShown(), "restored child shell was ignored")
        slice.parent = b
        a:SetScale(.9)
        Check(outline:IsShown() and not record.roundOutline:IsShown(), "rescaled an abandoned child shell")
        slice.parent = a
        NS.Registry.surfaceObservers[a](shell, a)
        a:SetScale(1)
        Check(record.roundOutline:IsShown() and record.roundOutline:GetScale() == 1, "restored child lost its scale")
        AfterFight(function() a:SetScale(1.2) end)
        Check(record.roundOutline:GetScale() == 1.2, "a window scaled in combat kept the ring's old size")
        a:SetScale(1)
        shell.target, shell.spec.parentShell = a, nil
        shell.spec.radius = 12
        Paint()
        Check(shape == shell.geometry, "returning to a direct root left the previous child shape")
        shell.spec.inset = 3
        Paint()
        Check(inset == 3, "the ring ignored the shell inset")
        shell.spec.shape = "square"
        g.roundWindows = true
        Paint()
        Check(outline:IsShown() and not record.roundOutline:IsShown(), "explicit square shell retained a curved outline")
        local owned = NS.Geometry.Resolve({ role = "panel", shape = "slant2", radius = 16 })
        core.Skin = { GetOwnedWindowContour = function(target) if target == a then return owned, 1 end end }
        F.OwnedContourChanged(a)
        Check(shape == owned and inset == 1 and not outline:IsShown(), "owned contour was ignored by the outline")
        core.Skin, NS.Registry.GetSurface = nil, original
        record.static = true -- Bags owns the root and has switched to Square.
        F.OwnedContourChanged(a)
        Check(outline:IsShown() and not record.roundOutline:IsShown(), "a square bag inherited rounded window art")
        record.static = false
        F.OwnedContourChanged(a)
        Check(not outline:IsShown() and record.roundOutline:IsShown(), "a window without a shell lost the global shape")
        g.roundWindows = false
        F.OwnedContourChanged(a)
        Check(outline:IsShown() and not record.roundOutline:IsShown(), "a released contour retained a ring")
    end
    W.Attach(b, "windows")
    Check(F.active.frame == b and Dimmed(a) and not Dimmed(b), "newly opened window did not become active")
    Check(driver.events.GLOBAL_MOUSE_DOWN and not driver.scripts.OnUpdate, "focus needs an idle updater or misses input")
    for _, record in ipairs(F.records[a].veils) do
        Check(not record.dim or not Intersects(record.rect, F.records[b].rect), "inactive veil crosses active window")
    end
    local withFocusBatch = assert(F.WithBatch, "missing synchronous multi-window focus batch")
    local relayouts, layout = 0, NS.WindowFocusChrome.UpdateWindows
    NS.WindowFocusChrome.UpdateWindows = function(...)
        relayouts = relayouts + 1
        return layout(...)
    end
    withFocusBatch(function()
        b:Hide()
        Check(not F.records[b].focusVisible, "batch retained hidden window in focus inventory")
        Check(not NS.Registry.surfaceObservers[b] and NS.Registry.surfaceObservers[a], "hidden root retained its observer")
        withFocusBatch(function() b:Show() end)
        Check(NS.Registry.surfaceObservers[b], "reopened root did not watch its shell")
        Check(relayouts == 0, "nested native close sequence repainted before it finished")
    end)
    Check(relayouts == 1 and F.active.frame == b and Dimmed(a), "focus failed to settle synchronously once")
    NS.WindowFocusChrome.UpdateWindows = layout
    -- A second window's show settles in the frame's geometry pass, after the
    -- rest of its opening stack (WindowControls' OnShow restores scale and place).
    b:Hide()
    NS.WindowFocusChrome.UpdateWindows = function(...)
        relayouts = relayouts + 1
        return layout(...)
    end
    relayouts = 0
    b:Show()
    b:SetScale(1.25)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 360, -330)
    Check(relayouts == 0 and driver.scripts.OnUpdate and driver.events.GLOBAL_MOUSE_DOWN,
        "a show reconciled before its opening stack finished")
    Tick()
    Check(relayouts == 1 and F.active.frame == b and Dimmed(a) and not driver.scripts.OnUpdate,
        "a show did not settle once in its frame")
    NS.WindowFocusChrome.UpdateWindows = layout
    b:Hide()
    b:Show()
    Click(b)
    Check(F.active.frame == b and Dimmed(a), "input on the opening window waited for the geometry driver")
    Tick()
    b:SetScale(1); Tick()
    b.geometryWrites, b.point = nil, nil
    local shell = Frame(nil, a)
    shell.left, shell.bottom, shell.width, shell.height = 100, 80, 940, 552
    function shell:GetBottom() return self.bottom end
    function shell:IsVisible() return self.shown and a:IsVisible() end
    F.Present(a, shell)
    Check(not outline:IsShown(), "native outline remained behind the presented Character Panel")
    Check(F.records[a].rect.width == 940 and F.records[a].rect.bottom == 80 and F.records[a].footprintCount == 1,
        "the presented Character Panel dimmed only its stock-sized native host")
    local child, nested = Frame(nil, shell, "Button"), Frame(nil, nil, "Button")
    nested.parent = child
    Click(nested)
    Check(F.active.frame == a and Dimmed(b) and not Dimmed(a), "hosted surface input did not focus its native root")
    F.Present(a, nil)
    Check(F.records[a].rect.width == 500, "closing the hosted shell retained the wide footprint on native tabs")
    Click(Frame(nil, UIParent), Frame(nil, b))
    Check(F.active.frame == a, "click through an untracked top popup stole focus")
    if flavor == "Forever" then
        Check(gamepadCallbacks and gamepadCallbacks.event == "Gamepad.RefreshFrameFocus",
            "Forever native focus callback was not registered")
        gamepadTarget = Frame(nil, b)
        gamepadCallbacks.callback(gamepadCallbacks.owner)
        Check(F.active.frame == b, "native gamepad focus did not follow its nested root")
        gamepadTarget = Frame(nil, UIParent)
        gamepadCallbacks.callback(gamepadCallbacks.owner)
        Check(F.active.frame == b, "untracked gamepad focus changed native-window MRU")
        gamepadTarget = nested
        gamepadCallbacks.callback(gamepadCallbacks.owner)
    else Check(not gamepadCallbacks, "gamepad provider was invented on Mainline") end
    b:Raise(); Tick()
    W.Attach(b, "windows")
    Check(F.active.frame == a, "native Raise or repeat skinning changed last-used focus")
    listeners[F](F, "profile")
    W.DisableOwner("windows")
    Check(not NS.Registry.surfaceObservers, "released roots still watch surface paints")
    Check(not F.active and not Dimmed(a) and not Dimmed(b) and not driver.events.GLOBAL_MOUSE_DOWN,
        "owner disable left focused windows, veils or global input alive")
    W.Attach(a, "windows"); W.Attach(b, "windows")
    Check(F.active.frame == a, "profile owner refresh changed MRU order")
    a:Hide()
    Check(F.active.frame == b and not Dimmed(b), "hiding focused window did not restore its predecessor")
    Check(not gamepadCallbacks, "single remaining window retained a gamepad callback")
    a:Show(); Tick() -- the show settles in the frame's geometry pass
    Check(F.active.frame == a and Dimmed(b), "reopened window did not become active")

    -- Implicitly protected roots and Suite-owned bags still participate;
    -- focus never creates geometry or changes alpha on the native targets.
    c.protected = true
    _G.combatEdge = true
    W.Attach(c, "windows")
    Check(F.active.frame == c and Dimmed(a) and not Dimmed(c), "protected combat window missed focus")
    Click(nested)
    Check(Dimmed(c), "protected native window could not be dimmed in combat")
    for _, record in ipairs(F.records[c].veils) do
        Check(record.overlay.parent == UIParent and record.overlay.point[2] == UIParent
            and not record.overlay.mouseEnabled and record.overlay.frameLevel > 5500,
            "protected root received an anchored, interactive or low veil")
    end
    -- These windows have no native OnSizeChanged (CharacterFrame.xml and the others):
    -- the client resizes them through a size setter.
    local function Resize(frame)
        frame:SetSize(frame.width, frame.height)
        if frame == c then settled() end
        Tick()
    end
    local secret = setmetatable({ secret = true }, { __add = function() error("secret arithmetic") end,
        __mul = function() error("secret arithmetic") end, __lt = function() error("secret comparison") end })
    c.width = secret
    Resize(c)
    Check(not Dimmed(c), "secret inactive bounds retained their previous veil")
    c.width = 500
    a.left = secret
    Resize(a)
    Check(not Dimmed(b) and not Dimmed(c), "secret active bounds retained a stale clipping hole")
    a.left = 100
    a.IsForbidden = function() return true end
    local oldLeft = a.GetLeft
    a.GetLeft = function() error("forbidden geometry read") end
    Resize(a)
    Check(not Dimmed(b) and not Dimmed(c), "forbidden active window left other veils active")
    a.IsForbidden, a.GetLeft = function() return false end, oldLeft
    Resize(a)

    -- Native unskinned context menus and pooled submenus can live above the
    -- active root's bounds; they keep clear even with dropdown dimming off.
    -- MenuTemplateBase has native nop OnShow and OnHide (Blizzard_Menu/Menu.xml).
    local function Menu(...)
        local frame = Native(...)
        frame.scripts.OnShow, frame.scripts.OnHide = function() end, function() end
        return frame
    end
    local existingMenu = Menu("ExistingUnskinnedMenu", 1120, 250, 130, 100)
    manager.root = existingMenu -- opened before this addon could observe its description
    NS.DB.theme.windowFocusDimming = false
    listeners[F](F, "motion")
    NS.DB.theme.windowFocusDimming = true
    listeners[F](F, "motion")
    Tick()
    Check(existingMenu.hooks.OnHide and #existingMenu.hooks.OnHide == 1,
        "an already-open menu had no per-lease hide observer")
    existingMenu:Hide()
    manager.root = nil
    existingMenu.GetLeft = function() error("closed preexisting menu geometry read") end
    Tick()
    Check(Dimmed(c), "closing a preexisting menu left a stale popup exclusion")
    local popup = Menu("UnskinnedMenu", 1120, 250, 130, 100)
    local submenu = Menu("UnskinnedSubmenu", 1280, 300, 130, 100)
    local description = { root = popup, acquired = {}, released = {} }
    function description:AddMenuAcquiredCallback(callback) self.acquired[#self.acquired + 1] = callback end
    function description:AddMenuReleasedCallback(callback) self.released[#self.released + 1] = callback end
    function description:AddMenuChangedCallback(callback) self.changed = callback end
    function description:AddMenuResponseCallback(callback) self.response = callback end
    NS.DB.theme.dropdownDimming = false
    manager:OpenContextMenu(a, description)
    -- Forever Menu.lua:1325 calls the proxy's SetSize during a secure LFG
    -- category pick. Even a setter relay on a frame with no size script is unsafe.
    local function CheckProxy(frame)
        Check(not frame.hooks.OnSizeChanged, "native menu acquired an addon size script")
        for _, hook in ipairs(nativeHooks) do
            if hook[1] == frame then
                Check(hook[2] ~= "SetSize" and hook[2] ~= "SetHeight" and hook[2] ~= "SetWidth",
                    "native menu size setter hooked before protected Search: " .. hook[2])
            end
        end
    end
    CheckProxy(popup)
    Tick()
    for _, record in ipairs(F.records[c].veils) do
        Check(not record.dim or not Intersects(record.rect, { left = 1120, bottom = 250, width = 130, height = 100 }),
            "inactive raised window shaded an unskinned context menu")
    end
    for _, acquired in ipairs(description.acquired) do acquired(submenu) end
    Tick()
    CheckProxy(submenu)
    submenu:SetSize(1, 1)
    submenu:SetSize(200, 100)
    Check(not driver.scripts.OnUpdate, "raw menu size writes scheduled addon work")
    description.response()
    Check(driver.scripts.OnUpdate, "menu response missed layout refresh")
    Tick()
    description.changed()
    Check(driver.scripts.OnUpdate, "description update missed layout refresh")
    Tick()
    for _, record in ipairs(F.records[c].veils) do
        Check(not record.dim or not Intersects(record.rect, { left = 1280, bottom = 300, width = 200, height = 100 }),
            "in-place menu layout escaped the popup clipping rectangle")
    end
    for _, released in ipairs(description.released) do released(submenu) end
    -- A reset proxy can lack even the native visibility handlers. Its
    -- acquire/release notifications still cover the new lifetime.
    submenu.hooks, submenu.scripts = {}, {}
    for _, acquired in ipairs(description.acquired) do acquired(submenu) end
    CheckProxy(submenu)
    Check(not next(submenu.hooks), "reset submenu acquired scripts on empty slots")
    for _, hook in ipairs(nativeHooks) do
        Check(hook[1] ~= submenu, "reset submenu acquired native method hooks")
    end
    NS.DB.theme.windowFocusDimming = false
    listeners[F](F, "motion")
    for _, released in ipairs(description.released) do released(popup); released(submenu) end
    manager:OpenMenu(a, description)
    for _, acquired in ipairs(description.acquired) do acquired(submenu) end
    NS.DB.theme.windowFocusDimming = true
    listeners[F](F, "motion")
    Tick()
    for _, record in ipairs(F.records[c].veils) do
        Check(not record.dim or not Intersects(record.rect, { left = 1280, bottom = 300, width = 200, height = 100 }),
            "reenabling focus missed an already-open unskinned submenu")
    end
    for _, released in ipairs(description.released) do released(popup); released(submenu) end
    do
        local backing, paints, oldEnsure, edge = {}, 0, NS.Surface.Ensure, _G.combatEdge
        _G.combatEdge = false
        NS.Surface.Ensure = function(target, spec)
            Check(spec.appearanceToken == "dropdown" and spec.resolveFill == NS.DropdownFill, "wrong menu material")
            paints = paints + 1
            backing[paints] = target
            target.surface = target.surface or {}
            return target.surface
        end
        local function Style(frame, atlas)
            local art, fill = Frame(nil, frame, "Texture"), Frame(nil, frame, "Texture")
            art.alpha, fill.alpha = .925, .8
            function art:GetAtlas() return atlas end
            function fill:GetPoint() return "TOPLEFT", art end
            function frame:GetRegions() return fill, art end
            local function Refuse() error("attached to a compositor") end
            frame.AttachFrame, frame.AttachTemplate, frame.AttachTexture, frame.AttachFontString = Refuse, Refuse, Refuse, Refuse
            frame.frameLevel, frame.scale = 520, .85
            return art, fill
        end
        local classic = flavor == "Forever"
        local art, fill = Style(popup, classic and "common-dropdown-classic-b-bg" or "common-dropdown-c-bg")
        local child = Style(submenu, classic and "common-dropdown-classic-bg" or "common-dropdown-bg")
        manager:OpenContextMenu(a, description)
        Check(art.alpha == 0 and fill.alpha == (classic and 0 or .8) and paints == 1, "native menu art or duplicate paint")
        Check(backing[1]:GetParent() ~= UIParent and backing[1]:GetParent() ~= popup and backing[1].scale == .85
            and backing[1].frameLevel == 519, "backing lost its independent fullscreen parent, scale or layer")
        submenu.shown = false
        for _, acquired in ipairs(description.acquired) do acquired(submenu) end
        submenu:Show()
        Tick() -- focus geometry may finish before the deferred menu paint
        H.nextFrame()
        Check(child.alpha == 0 and paints == 2, "pooled submenu without an OnShow slot missed its material")
        for _, released in ipairs(description.released) do released(popup); released(submenu) end
        Check(art.alpha == .925 and fill.alpha == .8 and child.alpha == .925 and not backing[1].shown
            and not backing[2].shown and not backing[1].point, "release left art hidden or orphaned the backing")
        manager:OpenMenu(a, description)
        Check(backing[3] == backing[1] and not backing[1].surface.closedMenu and backing[2].surface.closedMenu,
            "reopen lost the backing or activated a closed submenu")
        NS.DB.blizzardWindowsEnabled = false
        listeners[NS.WindowFocusPopups](nil, "adapter", "blizzardWindowsEnabled")
        Check(art.alpha == .925 and not backing[1].shown, "disabled skin left a menu covered")
        NS.DB.blizzardWindowsEnabled = true
        for _, released in ipairs(description.released) do released(popup) end
        _G.combat = true
        manager:OpenMenu(a, description)
        _G.combat = false
        Check(art.alpha == .925 and paints == 3, "new combat menu did not retain native art")
        for _, released in ipairs(description.released) do released(popup) end
        NS.Surface.Ensure, _G.combatEdge = oldEnsure, edge
    end
    manager.root = nil
    Tick()
    local bag = Native("ContainerFrameCombinedBags", 1500, 10, 350, 400)
    local slot = Frame(nil, bag, "Button")
    slot.GetSlotAndBagID = function() error("focus queried a bag slot") end
    function bag:GetChildren() return self.NineSlice, slot end
    W.Attach(bag, "bags")
    Check(not next(slot.hooks), "focus installed scripts on an inventory action")
    Tick()
    local beforeX = bag.left
    bag.left = bag.left - 32
    settled()
    Tick()
    Check(F.records[bag].rect.left == beforeX - 32, "native bag placement missed deferred focus refresh")
    for _, hook in ipairs(nativeHooks) do
        Check(hook[1] ~= slot and hook[1] ~= bag and hook[1] ~= c, "focus replaced a native action or window method " .. hook[2])
    end
    Check(F.active.frame == bag, "Suite bag geometry ownership suppressed focus tracking")
    -- Only the six explicit SetScale calls above wrote to the native root.
    Check(a.geometryWrites == 6 and not b.geometryWrites and not c.geometryWrites and not bag.geometryWrites,
        "focus changed native geometry")
    _G.combatEdge = false

    Click(nested)
    held = true
    a:StartMoving()
    Check(driver.scripts.OnUpdate and driver.events.GLOBAL_MOUSE_UP, "native engine movement had no bounded geometry driver")
    a.left = 650
    Tick()
    Check(F.records[a].rect.left == 650, "engine movement left stale active-window clipping")
    local function DragBudget()
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 300 do Tick() end
        local growth = collectgarbage("count") - before
        collectgarbage("restart")
        return growth
    end
    local growth = math.min(DragBudget(), DragBudget())
    Check(growth < 4, "steady native dragging allocated " .. growth .. " KiB")
    held = false
    driver.scripts.OnEvent(driver, "GLOBAL_MOUSE_UP")
    Tick() -- settle the one post-release native layout pass
    Check(not driver.scripts.OnUpdate and not driver.events.GLOBAL_MOUSE_UP, "mouse release left a movement updater")
    local before = F.active
    b:SetScale(0.8); Tick()
    Check(F.active == before and F.records[b].rect.width == 400 and not driver.scripts.OnUpdate,
        "native scaling changed focus or left stale bounds/idle work")
    -- Root writes that keep the scale and layer of the last walk only move the
    -- window; a rescaled, raised or restrata'd root is walked again.
    local walks = 0
    function b:GetChildren() walks = walks + 1 end
    function b:GetNumChildren() return 0 end
    F.RefreshChrome(b); Tick()
    Check(walks == 1 and Dimmed(b), "a dimmed window was not walked once")
    walks = 0
    for _ = 1, 10 do
        b:SetScale(b:GetScale()); Tick()
        b:SetFrameLevel(b:GetFrameLevel()); b:SetFrameStrata(b:GetFrameStrata()); Tick()
    end
    print(("10 root writes keeping scale and layer: %d walks"):format(walks))
    Check(walks == 0 and Dimmed(b), "a root write that kept its scale and layer walked the window again")
    b:SetScale(1.2); Tick()
    Check(walks == 1, "a rescaled root was not walked exactly once")
    b:SetScale(0.8); Tick()
    walks = 0
    b:Raise(); Tick()
    Check(walks == 1, "a raised root reused the walk of its old level")
    b:SetFrameStrata("HIGH"); Tick()
    Check(walks == 2, "a root in another strata reused the walk of its old layer")
    b.strata, b.GetChildren, b.GetNumChildren, b.geometryWrites = nil, nil, nil, nil
    F.RefreshChrome(b); Tick()
    local nativeLeft, nativeWidth = a.GetLeft, UIParent.width
    a.GetLeft = function(self) return UIParent:GetWidth() / 2 - self:GetWidth() / 2 end
    a:SetScale(a.scale); Tick()
    UIParent.width = UIParent.width + 200
    if driver.events.UI_SCALE_CHANGED then driver.scripts.OnEvent(driver, "UI_SCALE_CHANGED") end
    Tick()
    Check(F.records[a].rect.left == a:GetLeft(), "UIParent scale change left stale centered-window bounds")
    a.GetLeft, UIParent.width = nativeLeft, nativeWidth
    if driver.events.DISPLAY_SIZE_CHANGED then driver.scripts.OnEvent(driver, "DISPLAY_SIZE_CHANGED") end
    Tick()
    Check(F.records[a].rect.left == a:GetLeft(), "display resize did not refresh absolute window clipping")
    NS.DB.theme.windowFocusDimming = false
    listeners[F](F, "motion")
    Check(not Dimmed(a) and not Dimmed(b) and not Dimmed(c) and not driver.events.GLOBAL_MOUSE_DOWN,
        "focus feature disable left artwork or global input active")
    NS.DB.theme.windowFocusDimming = true
    listeners[F](F, "motion")
    Check(F.active == before and Dimmed(b), "reenabling focus lost the existing last-used window")

    -- Historical hidden roots cannot enlarge settings, owner release or combat work.
    a:Hide(); b:Hide(); c:Hide(); bag:Hide()
    if NS.Client.isForever then
        local learning = Native("MSUFSuiteSpellLearningFrame", 1170, 260, 390, 420)
        c:Show()
        W.TrackFocus(learning, "spellLearning")
        Tick()
        Check(not Dimmed(c) and not Dimmed(learning), "opening Spells to Learn darkened the spellbook")
        Click(c)
        c.left, learning.left = 320, 828
        Tick()
        Check(not Dimmed(learning), "dragging the spellbook left a veil over its companion")
        Click(learning)
        Tick()
        Check(not Dimmed(c), "dragging the learning panel darkened its book")
        b:Show()
        Click(c)
        Tick()
        Check(Dimmed(b) and not Dimmed(learning), "the spellbook pair changed focus for another window")
        learning:Hide()
        Click(b)
        Tick()
        Check(Dimmed(c), "a closed companion suppressed ordinary spellbook dimming")
        b:Hide()
        c:Hide()
    end
    local reads = 0
    for index = 1, 128 do
        local hidden = Native("ProfessionsFrame", 100, 100, 500, 500)
        hidden:Hide()
        W.TrackFocus(hidden, "history")
        hidden.GetLeft = function() reads = reads + 1; error("hidden native geometry read") end
        hidden.IsVisible = function() reads = reads + 1; return false end
    end
    local nativeHooksBefore, veilCount = #nativeHooks, #veils
    for _ = 1, 1000 do listeners[F](F, "profile"); W.DisableOwner("history") end
    Check(reads == 0 and #nativeHooks == nativeHooksBefore and #veils == veilCount
        and not driver.scripts.OnUpdate and not driver.events.GLOBAL_MOUSE_DOWN
        and not driver.events.UI_SCALE_CHANGED and not driver.events.DISPLAY_SIZE_CHANGED,
        "closed window history caused reads, allocations or idle callbacks")
    local forbidden = Native("ProfessionsFrame", 0, 0, 400, 400)
    forbidden.IsForbidden = function() return true end
    forbidden.GetName = function() error("forbidden native frame inspected") end
    Check(not F.Track(forbidden, "forbidden"), "forbidden native root was adopted")

    -- Parking keeps the native page shown below the screen, without OnHide.
    NS.DB.windowControls.enabled = true
    local bags = Native("ContainerFrameCombinedBags", 1420, 200, 400, 500)
    local book = Native("PlayerSpellsFrame", 60, 200, 960, 500)
    book.protected = true
    function book:GetBottom() return self:GetTop() - self:GetHeight() end
    Check(W.TrackFocus(bags, "bags") and W.Attach(book, "playerSpells"), "missing focus pair")
    local state, record = W.states[book], F.records[book]
    local function Minimize(controls)
        Click(controls.minimize)
        controls.minimize:GetScript("OnClick")(controls.minimize, "LeftButton")
        if driver.events.GLOBAL_MOUSE_UP then driver.scripts.OnEvent(driver, "GLOBAL_MOUSE_UP") end
        Tick()
    end
    local function ParkBook()
        Minimize(state)
        Check(book:IsVisible() and book:GetTop() < 0 and state.restore:IsVisible(), "book did not park")
        Check(F.active.frame == bags and not Dimmed(bags) and not driver.events.GLOBAL_MOUSE_DOWN,
            "parked spellbook kept the only visible window dimmed")
        Check(not record.focusVisible and not (record.outlineArt and record.outlineArt:IsShown()), "parked outline remained")
    end
    Tick()
    Check(F.active == record and Dimmed(bags), "opening the book did not dim the bag")
    _G.combatEdge = true
    state.minimize:GetScript("OnClick")(state.minimize, "LeftButton")
    _G.combatEdge = false
    Check(not state.park and F.active == record and Dimmed(bags), "combat refusal withdrew the book")
    ParkBook()
    W.TrackFocus(book, "playerSpells")
    Tick()
    Check(F.active.frame == bags and not Dimmed(bags), "tracking revived a parked book")
    state.restore:GetScript("OnClick")(state.restore, "LeftButton")
    Tick()
    Check(book:GetTop() > 0 and F.active == record and Dimmed(bags), "restoring lost spellbook focus")
    ParkBook()
    book:Hide()
    H.nextFrame()
    Tick()
    Check(not state.park and not record.focusVisible and F.active.frame == bags and not Dimmed(bags),
        "closing a parked book reactivated it")
    book:Show()
    Tick()
    Check(F.active == record and Dimmed(bags), "reopening the closed book lost focus")
    book:Hide()
    Check(F.active.frame == bags and not Dimmed(bags) and not driver.events.GLOBAL_MOUSE_DOWN,
        "ordinary close left a duplicate focus entry")

    Load("Adapters/CatalogGlass.lua")
    UIPanelWindows.CalendarFrame = { area = "doublewide" }
    local calendar = Native("CalendarFrame", 15, 376, 659, 624)
    local holiday = Native("CalendarViewHolidayFrame", 674, 656, 320, 320)
    holiday:SetParent(calendar)
    calendar.GetBottom, holiday.GetBottom = book.GetBottom, book.GetBottom
    function holiday:GetTop() return calendar:GetTop() - 24 end
    Check(W.Attach(calendar, "calendar") and W.TrackFocus(holiday, "holiday"), "missing calendar focus pair")
    local panel, child = W.states[calendar], F.records[holiday]
    local function OnlyBag()
        Check(F.active == F.records[bags] and not Dimmed(bags) and not driver.events.GLOBAL_MOUSE_DOWN
            and not F.records[calendar].focusVisible and not child.focusVisible, "calendar detail kept focus off screen")
    end
    local function RestoreCalendar(included)
        panel.restore:GetScript("OnClick")(panel.restore, "LeftButton")
        Tick()
        Check(not panel.park and calendar:GetTop() > 0 and F.records[calendar].focusVisible and Dimmed(bags)
            and (child.focusVisible == true) == included, "restore lost or revived a calendar detail")
    end
    holiday:Hide()
    Minimize(panel)
    OnlyBag()
    RestoreCalendar(false)
    holiday:Show()
    Tick()
    Check(F.active == child and Dimmed(bags), "holiday did not take independent focus")
    Minimize(panel)
    Check(panel.park and panel.restore:IsVisible() and holiday:IsVisible() and holiday:GetTop() == -120, "holiday did not follow calendar")
    OnlyBag()
    W.TrackFocus(calendar, "calendar")
    local parentReads, getParent = 0, holiday.GetParent
    function holiday:GetParent()
        parentReads = parentReads + 1
        return getParent(self)
    end
    W.TrackFocus(holiday, "holiday")
    holiday.GetParent = getParent
    Tick()
    OnlyBag()
    holiday:Hide()
    holiday:Show()
    Tick()
    OnlyBag()
    RestoreCalendar(true)
    Minimize(panel)
    W.DisableOwner("holiday")
    RestoreCalendar(false)
    Check(W.TrackFocus(holiday, "holiday") and child.focusVisible, "holiday owner could not rejoin")
    holiday:Hide()
    calendar:Hide()
    OnlyBag()

    if not NS.Client.isForever then
        local character = Native("CharacterFrame", 60, 300, 500, 500)
        character.activeSubframe = "TokenFrame"
        character.GetBottom = book.GetBottom
        local page = Native("TokenFrame", 60, 300, 500, 500)
        page:SetParent(character)
        function page:GetTop() return self.parent:GetTop() end
        local log = Native("CurrencyTransferLog", 565, 400, 340, 400)
        log:SetParent(page)
        log.GetTop, log.GetBottom = page.GetTop, book.GetBottom
        Check(W.Attach(character, "character") and W.TrackFocus(log, "currency"), "missing currency focus pair")
        local controls, transfer = W.states[character], F.records[log]
        Tick()
        Check(F.active == transfer and Dimmed(bags) and not F.records[page], "currency log lacked independent focus")
        local function CheckParked()
            Check(controls.park and controls.restore:IsVisible() and character:GetTop() == -96
                and log:IsVisible() and log:GetTop() == -96, "currency page did not follow its parked character")
            Check(not transfer.focusVisible and F.active == F.records[bags] and not Dimmed(bags)
                and not driver.events.GLOBAL_MOUSE_DOWN, "parked character kept the currency transfer log focused")
        end
        Minimize(controls)
        CheckParked()
        Check(W.TrackFocus(log, "currency"), "parked currency log lost ownership")
        log:Hide()
        log:Show()
        Tick()
        CheckParked()
        controls.restore:GetScript("OnClick")(controls.restore, "LeftButton")
        Tick()
        Check(not controls.park and log:GetTop() > 0 and transfer.focusVisible and Dimmed(bags)
            and F.active == F.records[character], "restoring character lost its open currency log")
        page:SetParent(UIParent)
        Minimize(controls)
        Check(controls.park and transfer.focusVisible and F.active == transfer and Dimmed(bags),
            "parking a character withdrew a detached currency log")
        controls.restore:GetScript("OnClick")(controls.restore, "LeftButton")
        log:Hide()
        character:Hide()
        Tick()
        OnlyBag()
    end
    Check(parentReads == 1, "parked holiday track read the native parent twice")
end
print("Window focus controller: " .. checks .. " checks passed")
