-- MSUF registers most controls of its options window while they are hidden
-- (M6.3c S3). For the internal client and a target under that window the skin
-- checks the target once, keeps the request and paints at the first show,
-- where every check runs again; a painted control that is hidden waits for its
-- next show after a profile or master switch, and a settings pass leaves its
-- hidden surfaces stale until then (S3d). Every other client keeps the full
-- path. Loads the real Safety, CombatGate, Registry, SuiteOwnership, PublicAPI,
-- PublicAPIControls, PublicAPIMethods and HostBridgeMenu. SUITE_S3_OVERLAY
-- names a folder whose files replace the real ones (the mutation run,
-- suite_skin_hidden_options_mutations.py).
local root = assert(arg[1], "Suite root required")
local overlay = os.getenv("SUITE_S3_OVERLAY")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Noop() end
local function Load(relative, ...)
    local path = root .. "/" .. relative
    local handle = overlay and io.open(overlay .. "/" .. relative, "rb")
    if handle then
        handle:close()
        path = overlay .. "/" .. relative
    end
    assert(loadfile(path))(...)
end

securecallfunction = function(callback, ...) return callback(...) end
InCombatLockdown = function() return false end
debugprofilestop = function() return 0 end
CreateFrame = function()
    return { RegisterEvent = Noop, UnregisterEvent = Noop, SetScript = Noop }
end

-- Every option table below carries this group, so its reads count the
-- option copies (SanitizeSpec reads each value through Safety.Public).
local PROBE = "s3-copy-probe"
local copies = 0
local function Public(value)
    if value == PROBE then copies = copies + 1 end
    return true
end

-- Painting is recorded, not rendered: one row per control paint.
local paints, owners = {}, {}
local function PaintsOf(target)
    local count = 0
    for _, paint in ipairs(paints) do
        if paint.target == target then count = count + 1 end
    end
    return count
end
local function LastSpec(target)
    for index = #paints, 1, -1 do
        if paints[index].target == target then return paints[index].spec end
    end
end
local cleaned, NS = {}, nil
NS = { Client = { hasSecrets = false }, Public = Public,
    addonName = "MSUF_Suite_Skin", publicAPIMajor = 2, publicAPIMinor = 6,
    IsCombatLocked = function() return false end,
    Clamp = function(value, low, high) return math.max(low, math.min(high, tonumber(value) or low)) end,
    ControlSkin = {
        states = {},
        GetOwner = function(target) return owners[target] end,
        DisableOwner = function(owner)
            for target, holder in pairs(owners) do
                if holder == owner then owners[target] = nil end
            end
        end,
        -- A registered surface is registered and painted again, as SkinOwnedButton does.
        ApplyButton = function(target, owner, spec)
            paints[#paints + 1] = { target = target, spec = spec }
            owners[target] = owner
            local surface = NS.Registry.GetSurface(target)
            if surface then
                NS.Registry.RegisterSurface(target, surface, surface.tokens)
                surface.refresh(surface)
            end
            return {}
        end,
    },
    WindowActionSkin = { DisableOwner = Noop, GetOwner = Noop },
    ScrollBarSkin = { GetState = Noop },
    IconSkin = { DisableOwner = Noop, GetOwner = Noop },
    Cosmetics = { GetOwner = Noop, RestoreOwner = Noop },
    Surface = { SetActive = function() return true end, SetNativeStateSync = Noop,
        SetVisible = function(target, visible)
            if not visible then cleaned[target] = true end
            return true
        end },
    DB = { enabled = true, addonSkins = { registered = true } },
}
for _, file in ipairs({ "Safety", "CombatGate" }) do
    Load("MSUF_Suite/Appearance/" .. file .. ".lua", "MSUF_Suite_Skin", NS)
end
-- Platform's safe script hook (MSUF_Suite/Core/Platform.lua) takes the plain
-- HookScript for a frame without GetScript, as every frame below is.
NS.Safety.HookScript = function(frame, script, callback) frame:HookScript(script, callback) end
Load("MSUF_Suite_Skin/Core/Registry.lua", "MSUF_Suite_Skin", NS)
-- Queued jobs run at once here; the settings passes are the real ones.
NS.Registry.QueueJob = function(job) job() end
for _, file in ipairs({ "SuiteOwnership", "PublicAPIControls", "PublicAPI", "PublicAPIMethods" }) do
    Load("MSUF_Suite_Skin/Core/" .. file .. ".lua", "MSUF_Suite_Skin", NS)
end
local Suite = { HostBridge = {}, IsSecret = function() return false end }
Load("MSUF_Suite/Core/HostBridgeMenu.lua", "MSUF_Suite", Suite)
MSUFSuite = Suite

-- A frame whose protection reads are counted while it is watched.
local protectionReads = 0
local function Frame(parent)
    local frame = { parent = parent, shown = true, hooks = {}, children = {} }
    if parent then parent.children[#parent.children + 1] = frame end
    function frame:IsForbidden() return false end
    function frame:IsProtected()
        if self.watched then protectionReads = protectionReads + 1 end
        return self.protected == true, false
    end
    function frame:GetParent() return self.parent end
    function frame:IsShown() return self.shown end
    function frame:IsVisible() return self.shown and (self.parent == nil or self.parent:IsVisible()) end
    function frame:HookScript(event, handler)
        local list = self.hooks[event] or {}
        list[#list + 1] = handler
        self.hooks[event] = list
    end
    frame.SetHighlightTexture, frame.SetPushedTexture, frame.CreateTexture = Noop, Noop, Noop
    return frame
end
-- The client fires OnShow on each shown descendant when its parent shows.
local function FireShow(frame)
    for _, child in ipairs(frame.children) do
        if child.shown then
            for _, handler in ipairs(child.hooks.OnShow or {}) do handler(child) end
            FireShow(child)
        end
    end
end
local function ShowWindow(window)
    window.shown = true
    FireShow(window)
end
local function Watch(frame)
    frame.watched, protectionReads = true, 0
    return frame
end
local function Options(role)
    return { role = role, motionGroup = PROBE }
end

NS.PublicAPI.Activate()
NS.PublicAPI.OnPlayerLogin()
local api = NS.PublicAPI.API
local host = assert(api:RegisterAddon("MidnightSimpleUnitFrames"))
local foreign = assert(api:RegisterAddon("S3Foreign"))
local window = Frame(nil)
window.shown = false
MSUF2_Window = window

-- 1. A hidden internal target: one target check, no option copy, no paint.
local button = Watch(Frame(window))
local accepted, reason = host:SkinButton(button, Options("buttonPrimary"))
Check(accepted and reason == "applied", "hidden internal target was refused")
Check(PaintsOf(button) == 0, "hidden internal target painted at registration")
Check(host:GetTargetStatus(button) == "pending-visible", "hidden internal target did not wait for its show")
Check(protectionReads == 1, "hidden internal target repeated its protection check")
Check(copies == 0, "hidden registration copied the options")
Check(#button.hooks.OnShow == 1, "hidden internal target lacks its one show hook")
Check(host:SetActive(button, true) and host:Refresh(button) and PaintsOf(button) == 0,
    "a setter painted the hidden control")

-- 2. Its first show runs every check, copies the options and paints once:
-- the visibility read and the full target check each read the protection.
protectionReads = 0
ShowWindow(window)
Check(PaintsOf(button) == 1, "first show did not paint the waiting control")
Check(protectionReads == 2, "first show skipped the target checks")
Check(copies == 1, "first show did not copy the options once")
local spec = LastSpec(button)
Check(spec.role == "buttonPrimary" and spec.motion == false and spec.active == true and spec.motionGroup == PROBE,
    "first show lost the requested state")
Check(host:GetTargetStatus(button) == "applied", "first show left the control waiting")

-- 3. A check that fails at the first show hands the control back: no paint,
-- no error, the claim is free again.
window.shown = false
local risky = Watch(Frame(window))
Check(select(2, host:SkinButton(risky, Options("button"))) == "applied", "hidden risky target was refused")
risky.protected = true
ShowWindow(window)
local status, why = host:GetTargetStatus(risky)
Check(PaintsOf(risky) == 0 and status == "failed" and why == "protected-target",
    "a failing first-show check kept the control")
risky.protected = false
Check(foreign:SkinButton(risky, Options("button")), "a failed first show kept its claim")

-- 4. A foreign client keeps the full path, also for a hidden target under the
-- options window; so does an internal target outside it.
window.shown = false
local foreignButton = Watch(Frame(window))
copies = 0
Check(foreign:SkinButton(foreignButton, Options("button")), "foreign registration was refused")
Check(PaintsOf(foreignButton) == 1 and foreign:GetTargetStatus(foreignButton) == "applied",
    "foreign client lost its eager paint")
Check(protectionReads == 3 and copies == 1, "foreign client lost the full path")
local outside = Frame(Frame(nil))
outside.parent.shown = false
Check(host:SkinButton(outside, Options("button")) and PaintsOf(outside) == 1,
    "internal target outside the options window lost its eager paint")

-- One checked copy per constant option table, a separate spec per control.
window.shown = true
local shared = Options("button")
local first, second = Frame(window), Frame(window)
copies = 0
Check(host:SkinButton(first, shared) and host:SkinButton(second, shared), "visible registrations were refused")
Check(copies == 1, "constant options table sanitized twice")
Check(LastSpec(first) ~= LastSpec(second), "cached spec shared between controls")
LastSpec(first).active = true
Check(LastSpec(second).active == nil, "cached spec shared between controls")

-- 5. A registration released before its first show leaves nothing, and one
-- that never shows costs no paint on a profile switch or a skin switch.
window.shown = false
local gone, waiting = Frame(window), Frame(window)
Check(select(2, host:SkinButton(gone, Options("button"))) == "applied", "hidden gone target was refused")
Check(select(2, host:SkinButton(waiting, Options("button"))) == "applied", "hidden waiting target was refused")
Check(select(2, host:Release(gone)) == "released", "release before the first show failed")
NS.Registry.NotifyListeners("profile", "switch")
NS.DB.enabled = false
NS.Registry.NotifyListeners("adapter", "master")
Check(host:GetTargetStatus(waiting) == "suspended" and owners[waiting] == nil, "skin off kept a waiting control")
NS.DB.enabled = true
NS.Registry.NotifyListeners("adapter", "master")
Check(host:GetTargetStatus(waiting) == "pending-visible", "skin on painted a hidden waiting control")
Check(PaintsOf(gone) == 0 and PaintsOf(waiting) == 0, "a waiting control painted while hidden")
ShowWindow(window)
Check(PaintsOf(gone) == 0 and host:GetTargetStatus(gone) == "released", "released hidden skin was resurrected")
Check(foreign:SkinButton(gone, Options("button")), "release before first show left a claim")
Check(PaintsOf(waiting) == 1, "a waiting control missed its first show")

-- A painted control that is hidden waits for its next show after a profile
-- switch, with one show hook; it then repaints once.
local painted = first
local before = PaintsOf(painted)
window.shown = false
NS.Registry.NotifyListeners("profile", "switch")
NS.Registry.NotifyListeners("profile", "back")
Check(PaintsOf(painted) == before, "profile switch repainted a hidden control")
Check(host:GetTargetStatus(painted) == "pending-visible" and #painted.hooks.OnShow == 1,
    "profile switch did not leave one show hook")
ShowWindow(window)
Check(PaintsOf(painted) == before + 1, "a hidden painted control did not repaint at its show")

-- 6. A settings pass (profile or master switch, theme or colors) leaves a
-- hidden options surface of the internal client stale with one show hook; its
-- show repaints it once. Foreign, outside, unclaimed and visible surfaces
-- repaint in the pass.
local repaints = {}
local function Painted(target)
    local tokens = { "accent" }
    repaints[target] = 0
    NS.Registry.RegisterSurface(target, { target = target, tokens = tokens, refresh = function(state)
        repaints[state.target] = repaints[state.target] + 1
    end }, tokens)
end
window.shown = true
local options, nested, foreignShown, loose = Frame(window), Frame(Frame(window)), Frame(window), Frame(window)
local outsider = Frame(Frame(nil))
Check(host:SkinButton(options, Options("button")) and host:SkinButton(nested, Options("button"))
    and foreign:SkinButton(foreignShown, Options("button")) and host:SkinButton(outsider, Options("button")),
    "painted registrations were refused")
for _, target in ipairs({ options, nested, foreignShown, outsider, loose }) do Painted(target) end
window.shown, outsider.parent.shown = false, false
Check(NS.Registry.RefreshAll() and NS.Registry.RefreshToken("accent"), "a settings pass was refused")
Check(repaints[options] == 0 and repaints[nested] == 0, "a settings pass repainted a hidden options surface")
Check(repaints[foreignShown] == 2, "a settings pass skipped a foreign surface")
Check(repaints[outsider] == 2, "a settings pass skipped a surface outside the options window")
Check(repaints[loose] == 2, "a settings pass skipped an unclaimed surface")
Check(#options.hooks.OnShow == 1 and #nested.hooks.OnShow == 1, "a settings pass hooked a show twice")
ShowWindow(window)
Check(repaints[options] == 1 and repaints[nested] == 1, "a stale options surface missed its show")
window.shown = false
ShowWindow(window)
Check(repaints[options] == 1 and repaints[nested] == 1, "a stale options surface repainted twice")
NS.Registry.RefreshAll()
Check(repaints[options] == 2 and repaints[nested] == 2, "a settings pass skipped a visible options surface")

-- A profile switch (the pass, then the client sync) repaints a hidden options
-- control once at its show: the reconcile's paint clears the stale mark.
window.shown = false
NS.Registry.RefreshAll()
NS.Registry.NotifyListeners("profile", "switch")
Check(repaints[options] == 2 and host:GetTargetStatus(options) == "pending-visible",
    "a settings pass repainted a hidden options surface")
ShowWindow(window)
Check(repaints[options] == 3, "a stale surface painted twice at its show")

-- 7. Skin off still cleans at once; a disable or a release before the next
-- show leaves no repaint behind.
window.shown = false
NS.Registry.RefreshAll()
Check(select(2, host:Release(nested)) == "released", "release of a stale surface failed")
NS.DB.enabled = false
NS.Registry.RefreshAll()
NS.Registry.NotifyListeners("adapter", "master")
Check(cleaned[options] and host:GetTargetStatus(options) == "suspended", "skin off did not clean a stale surface at once")
local held, heldNested = repaints[options], repaints[nested]
ShowWindow(window)
Check(repaints[options] == held and repaints[nested] == heldNested, "a released or disabled surface repainted at its show")
NS.DB.enabled = true
NS.Registry.NotifyListeners("adapter", "master")
Check(host:GetTargetStatus(options) == "applied" and repaints[options] == held + 1, "skin on did not repaint a shown control")

-- A client release frees a control that never showed, and a stale one.
window.shown = false
local unseen = Frame(window)
Check(select(2, host:SkinButton(unseen, Options("button"))) == "applied", "hidden unseen target was refused")
NS.Registry.RefreshAll()
held = repaints[options]
Check(host:Unregister(), "client release failed")
ShowWindow(window)
Check(PaintsOf(unseen) == 0 and owners[unseen] == nil, "client release left a waiting control")
Check(repaints[options] == held, "a released or disabled surface repainted at its show")
Check(foreign:SkinButton(unseen, Options("button")), "client release left a claim")

print("Suite skin hidden options: " .. checks .. " checks passed")
