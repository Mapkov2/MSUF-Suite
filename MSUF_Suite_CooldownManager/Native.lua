local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Blizzard's cooldown viewers. BLIZZARD.OFF turns them off through the
-- reversible CVar. BLIZZARD.INVISIBLE keeps them running at alpha 0, so
-- frames anchored to them (MSUF unit frames, class power, castbars) stay
-- where they are. Nothing here calls a viewer method or writes a viewer
-- field: the only writes are SetAlpha through the context and item mouse
-- (off while they run invisibly, Blizzard's own state again when that ends).
local Native = {}
C.Native = Native
local M = C.M
local CDM = NS.CDM
local K = C.Const
local Public = S.Public
local CanAccessFrame = NS.Safety.CanAccessFrame
local Timers = C.AuraTimers
local OFF, INVISIBLE = K.BLIZZARD.OFF, K.BLIZZARD.INVISIBLE
local CVAR = "cooldownViewerEnabled"
-- Lets S.RestoreSaved put the CVar back after a crash or a disable.
M.cvars = M.cvars or {}
M.cvars[CVAR] = true
local VIEWERS = { "EssentialCooldownViewer", "UtilityCooldownViewer", "BuffIconCooldownViewer", "BuffBarCooldownViewer" }
-- MSUF resolves only these three names.
local EXPORTED = { EssentialCooldownViewer = "ess", UtilityCooldownViewer = "uti", BuffIconCooldownViewer = "buf" }
local PROMOTED = "MSUF frames are attached to Blizzard's cooldown bars, so they keep running invisibly."
local APEX_PROMOTED = "Rogue Apex Now needs Blizzard's cooldown bars, so they keep running invisibly."
local TIMERS_PROMOTED = "Summon and totem bars need Blizzard's cooldown bars, so they keep running invisibly."

local hooked = {}
local active, guard, applied = false, false, nil
local hookedApex, apexRequired, sourceCVar = nil, false, false
local sourceGeneration, pendingApply
-- The module's context releases all properties at disable. Keep alpha ownership
-- separate so a denied viewer can be restored safely after that release.
local alphaOwner

local function ID() return M.id or "cooldownManager" end

local function Viewer(name)
    local frame = _G[name]
    if CanAccessFrame(frame) then return frame end
    return nil, not Public(frame) or type(frame) == "table" and not NS.Safety.IsForbidden(frame)
end

-- Apex Now 0.3.2 observes Blizzard's buff/cooldown item frames. Keeping
-- these sources alive also preserves its independent yellow action text.
local function ApexNeedsViewers()
    local addon = _G.RogueApexNow
    if not Public(addon) or type(addon) ~= "table" then return false end
    local apexDB = addon.db
    if not Public(apexDB) or type(apexDB) ~= "table" then return false end
    return Public(apexDB.enabled) and apexDB.enabled == true
        or Public(apexDB.shadowTechniquesGlow) and apexDB.shadowTechniquesGlow == true
end

-- An MSUF that knows these bars (Layout.MSUFAnchor) follows our Essential
-- bar itself, so Blizzard's bars can stay off.
function Native.Mode()
    local config = M.config
    local mode = type(config) == "table" and config.blizzard == INVISIBLE and INVISIBLE or OFF
    if mode == OFF and ApexNeedsViewers() then return INVISIBLE, S.Text(APEX_PROMOTED) end
    if mode == OFF and Timers.NeedsSources() then return INVISIBLE, S.Text(TIMERS_PROMOTED) end
    if mode == OFF then
        local wants, follows = C.Layout.MSUFAnchor()
        if wants and not follows then return INVISIBLE, S.Text(PROMOTED) end
    end
    return mode
end

local function ApexChanged()
    local required = ApexNeedsViewers()
    if required == apexRequired then return end
    apexRequired = required
    if M.active then S.Dispatch(S.Apply, ID()) end
end

local function HookApex()
    local addon = _G.RogueApexNow
    if not Public(addon) or type(addon) ~= "table" or addon == hookedApex then return end
    local apply = addon.ApplySettings
    if not Public(apply) or type(apply) ~= "function" then return end
    hookedApex = addon
    hooksecurefunc(addon, "ApplySettings", ApexChanged)
end

local function ApexLoaded(_, _, name)
    if not Public(name) or name ~= "RogueApexNow" then return end
    HookApex()
    ApexChanged()
end

function Native.WatchApex(ctx)
    apexRequired = ApexNeedsViewers()
    HookApex()
    ctx:Event("ADDON_LOADED", ApexLoaded)
end

------------------------------------------------------------------ hooks (invisible)
local pendingAlpha = setmetatable({}, { __mode = "k" })
local Listen
local function CanFade(viewer)
    if not CanAccessFrame(viewer) then return false end
    if not NS.InCombat() then return true end
    local check = NS.PublicFunction(viewer.IsProtected)
    if not check then return false end
    local protected = check(viewer)
    return Public(protected) and protected == false
end
local function AlphaHook(viewer, alpha)
    if not active or guard then return end
    if Public(alpha) and alpha == 0 then return end
    if not Public(viewer) or type(viewer) ~= "table" then return end
    if not CanFade(viewer) then
        if not pendingAlpha[viewer] then
            pendingAlpha[viewer] = true
            Listen()
        end
        return
    end
    pendingAlpha[viewer] = nil
    guard = true
    viewer:SetAlpha(0)
    guard = false
end
-- Items whose mouse is off, with their viewer (weak keys: released items
-- may go).
local silenced = setmetatable({}, { __mode = "k" })
local timerHooks = setmetatable({}, { __mode = "k" })
local function SourceHook(item)
    if active and M.active and Timers.NeedsSources() then
        if CanAccessFrame(item) then Timers.Source(item) end
        Timers.SourceBar(item, true)
    end
end
local function WatchTimer(item)
    if not Timers.NeedsSources() or timerHooks[item] then return end
    -- Only acquired CDM items carry this method (selection frames do not).
    local refresh = item.RefreshTotemData
    if not Public(refresh) or refresh == nil then return end
    timerHooks[item] = true
    hooksecurefunc(item, "RefreshTotemData", function() SourceHook(item) end)
    local bar, update = item.Bar, item.RefreshCooldownInfo
    if Public(bar) and type(bar) == "table" and Public(update) and update ~= nil then
        -- Capture the public acquisition reference: callback self may become
        -- secret through Blizzard's internal maps. No addon tick is registered.
        local function Mirror()
            if active and M.active and Timers.NeedsSources() then Timers.SourceBar(item) end
        end
        local function BindMirror()
            if active and M.active and Timers.NeedsSources() then Timers.SourceBar(item, true) end
        end
        hooksecurefunc(item, "RefreshCooldownInfo", Mirror)
        hooksecurefunc(item, "OnActiveStateChanged", BindMirror)
        hooksecurefunc(item, "ResetCooldownData", BindMirror)
    end
end
local function Mute(viewer, item)
    item:EnableMouse(false)
    silenced[item] = viewer
    WatchTimer(item)
end
local function RestoreMouse(viewer, item)
    local tips = viewer.tooltipsShown
    item:SetMouseClickEnabled(false)
    item:SetMouseMotionEnabled(Public(tips) and tips == true)
    silenced[item] = nil
end

local pendingAccess = setmetatable({}, { __mode = "k" })
local accessDriver, listening

local function ResumeAccess(_, event)
    if NS.InCombat() then
        if event == "PLAYER_REGEN_ENABLED" and not NS.IsCombatLocked() and NS.CombatGate then
            NS.CombatGate.RunOrDefer("cdm:native-access", ResumeAccess)
        end
        return
    end
    if NS.CombatGate then NS.CombatGate.Cancel("cdm:native-access") end
    for viewer, fade in pairs(pendingAlpha) do
        if fade ~= active then pendingAlpha[viewer] = nil
        elseif CanAccessFrame(viewer) then
            pendingAlpha[viewer] = nil
            if fade then AlphaHook(viewer, 1) else alphaOwner:RestoreProperty(viewer, "SetAlpha") end
        end
    end
    if pendingApply then Native.Apply() end
    for item, viewer in pairs(pendingAccess) do
        if CanAccessFrame(item) and CanAccessFrame(viewer) then
            pendingAccess[item] = nil
            if active then
                local index = item.layoutIndex
                if Public(index) and type(index) == "number" then
                    Mute(viewer, item)
                    SourceHook(item)
                end
            elseif silenced[item] then
                RestoreMouse(viewer, item)
            end
        end
    end
    if not pendingApply and not next(pendingAccess) and not next(pendingAlpha) then
        listening = false
        accessDriver:UnregisterEvent("PLAYER_REGEN_ENABLED")
        accessDriver:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    end
end

Listen = function()
    if listening then return end
    if not accessDriver then
        accessDriver = CreateFrame("Frame")
        accessDriver:SetScript("OnEvent", ResumeAccess)
    end
    accessDriver:RegisterEvent("PLAYER_REGEN_ENABLED")
    accessDriver:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    listening = true
end
local function DeferAccess(viewer, item)
    if not Public(item) or type(item) ~= "table" or not Public(viewer) or type(viewer) ~= "table" then return end
    if pendingAccess[item] == viewer then return end
    pendingAccess[item] = viewer
    Listen()
end

local function AcquireHook(viewer, item)
    if not active then return end
    if NS.InCombat() or not CanAccessFrame(item) or not CanAccessFrame(viewer) then
        DeferAccess(viewer, item)
    else
        Mute(viewer, item)
    end
end
-- Installed once per viewer; inert whenever the invisible mode is not applied.
local function Hook(viewer)
    if hooked[viewer] then return end
    hooked[viewer] = true
    hooksecurefunc(viewer, "SetAlpha", AlphaHook)
    hooksecurefunc(viewer, "OnAcquireItemFrame", AcquireHook)
end
-- Items acquired before the hook existed: acquired items carry a layout
-- index, Edit Mode's selection frame does not.
local function Silence(viewer, ...)
    for i = 1, select("#", ...) do
        local child = select(i, ...)
        if CanAccessFrame(child) then
            local index = child.layoutIndex
            if Public(index) and type(index) == "number" then Mute(viewer, child) end
        else
            DeferAccess(viewer, child)
        end
    end
end
-- Back to the state Blizzard gives its items (clicks off, motion for the
-- viewer's tooltip setting), so its tooltips work without a re-acquire.
local function Unmute()
    local locked = NS.InCombat()
    for item, viewer in pairs(silenced) do
        if not locked and CanAccessFrame(item) and CanAccessFrame(viewer) then RestoreMouse(viewer, item) else DeferAccess(viewer, item) end
    end
end

-- A rebuild may add timers while invisible mode is already applied. Seed
-- existing items once per route generation; acquire hooks cover new ones.
local function SeedTimerSources(viewer, ...)
    for i = 1, select("#", ...) do
        local item = select(i, ...)
        if CanAccessFrame(item) then
            local index = item.layoutIndex
            if Public(index) and type(index) == "number" then
                WatchTimer(item)
                Timers.Source(item)
                Timers.SourceBar(item, true)
            end
        else
            DeferAccess(viewer, item)
        end
    end
end

local function RestoreAlpha()
    active = false
    for viewer in pairs(hooked) do
        if not NS.InCombat() and CanAccessFrame(viewer) then
            pendingAlpha[viewer] = nil
            alphaOwner:RestoreProperty(viewer, "SetAlpha")
        else
            pendingAlpha[viewer] = false
            Listen()
        end
    end
    Unmute()
end

-- Don't commit a generation until all temporarily restricted parents can
-- supply their children. Absent and permanently forbidden viewers are skipped.
local function ParentsReady()
    for i = 1, #VIEWERS do
        local _, blocked = Viewer(VIEWERS[i])
        if blocked then return false end
    end
    return true
end

------------------------------------------------------------------ takeover
-- Out of combat (Enable/Refresh). Only mode transitions do work.
function Native.Apply()
    if NS.InCombat() then
        S.Queue(ID())
        return
    end
    local ctx = M.context
    if not ctx then return end
    local mode = Native.Mode()
    local seed = mode == INVISIBLE and Timers.NeedsSources() and sourceGeneration ~= Timers.generation
    if (seed or mode ~= applied and mode == INVISIBLE) and not ParentsReady() then
        pendingApply = true
        Listen()
        return
    end
    pendingApply = nil
    if applied == nil then S.RestoreCVar("nativeCooldownVisibility", CVAR) end
    if mode ~= applied and mode == INVISIBLE then
        alphaOwner = alphaOwner or S.NewContext(ID())
        active = true
        for i = 1, #VIEWERS do
            local viewer = Viewer(VIEWERS[i])
            if viewer then
                Hook(viewer)
                pendingAlpha[viewer] = nil
                alphaOwner:Alpha(viewer, 0)
            end
        end
        -- Back from off: the viewers return and re-acquire under the hook.
        if applied == OFF then S.RestoreCVar(ID(), CVAR) end
        for i = 1, #VIEWERS do
            local viewer = Viewer(VIEWERS[i])
            if viewer then Silence(viewer, viewer:GetChildren()) end
        end
    elseif mode ~= applied then
        if applied == INVISIBLE then RestoreAlpha() end
        ctx:CVar(CVAR, "0")
    end
    applied = mode
    -- The saved CVar may already be off at login. Native sources need it on;
    -- use the same reversible owner as mode 1, after the alpha hooks exist.
    local required = mode == INVISIBLE and (ApexNeedsViewers() or Timers.NeedsSources())
    if mode == OFF then
        sourceCVar = false
    elseif required ~= sourceCVar then
        if required then ctx:CVar(CVAR, "1") else S.RestoreCVar(ID(), CVAR) end
        sourceCVar = required
    end
    if seed then
        sourceGeneration = Timers.generation
        for i = 1, #VIEWERS do
            local viewer = Viewer(VIEWERS[i])
            if viewer then SeedTimerSources(viewer, viewer:GetChildren()) end
        end
    end
end

function Native.Release()
    pendingApply = nil
    local ctx = M.context
    if ctx then ctx:RemoveEvent("ADDON_LOADED") end
    if applied == INVISIBLE and ctx then RestoreAlpha() end
    active = false
    if applied == OFF or sourceCVar then S.RestoreCVar(ID(), CVAR) end
    sourceCVar, sourceGeneration = false, nil
    applied = nil
end

function Native.Applied() return applied end

-- MSUF (without the suite provider) is attached to Blizzard's Essential bar,
-- which runs invisibly: our Essential bar then sits on top of it.
function Native.FollowViewer()
    if applied ~= INVISIBLE then return false end
    local wants, follows = C.Layout.MSUFAnchor()
    return wants and not follows
end

------------------------------------------------------------------ first-run capture
local Number = S.Number
-- A stand-in view for Layout.Point.
local pointProbe = {}

-- Writes the x/y settings that put the Essential bar's center at (cx, cy)
-- (UIParent units from its bottom left) for a w x h bar: x/y place the
-- bar's growth edge relative to the screen center.
local function CaptureOffsets(values, config, cx, cy, w, h, uiW, uiH)
    local keys = CDM.KEYS.ess
    pointProbe.kind = K.KIND.COOLDOWN
    pointProbe.vertical = keys.vertical and config[keys.vertical] == true or false
    pointProbe.grow = keys.grow and config[keys.grow] or nil
    local dx, dy = K.EdgeOffset(C.Layout.Point(pointProbe), w, h)
    values[keys.x] = K.Clamp(keys.x, cx - uiW / 2 + dx)
    values[keys.y] = K.Clamp(keys.y, cy - uiH / 2 + dy)
end

-- Center and size of Blizzard's shown Essential bar in UIParent units.
local function Read(viewer, ui)
    local shown = viewer:IsShown()
    if not Public(shown) or shown ~= true then return nil end
    local cx, cy = viewer:GetCenter()
    local w, h, scale = viewer:GetWidth(), viewer:GetHeight(), viewer:GetEffectiveScale()
    if not (Number(cx) and Number(cy) and Number(w) and Number(h) and Number(scale)) or scale <= 0 then return nil end
    local k = scale / ui
    return cx * k, cy * k, w * k, h * k
end

-- First activation, out of combat, before the CVar is touched: the Essential
-- bar goes where Blizzard's Essential bar was, or with its top edge 222 units
-- below the screen center (under MSUF's default unit frames and castbar).
-- Sizes stay ours. Returns settings plus captured=true for S.SetMany.
function Native.Capture()
    if NS.InCombat() then return nil end
    local ui = UIParent:GetEffectiveScale()
    local uiW, uiH = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Number(ui) and Number(uiW) and Number(uiH)) or ui <= 0 then return nil end
    local config = type(M.config) == "table" and M.config or {}
    local values = {}
    local viewer = Viewer("EssentialCooldownViewer")
    local cx, cy, w, h
    if viewer then cx, cy, w, h = Read(viewer, ui) end
    if not cx then
        w, h = 1, 36
        cx, cy = uiW / 2, uiH / 2 - 222 - h / 2
    end
    CaptureOffsets(values, config, cx, cy, w, h, uiW, uiH)
    values.captured = true
    return values
end

------------------------------------------------------------------ MSUF anchor export
-- Our bar for one of the three viewer names MSUF stores, while the module
-- is active and the bar is shown; nil otherwise.
function Native.AnchorFrame(viewerName)
    local slot = type(viewerName) == "string" and EXPORTED[viewerName]
    if not slot or not M.active then return nil end
    local view, bar = C.views[slot], C.bars[slot]
    if not view or not view.on or not bar or not bar.shown then return nil end
    return bar.anchorFrame
end
