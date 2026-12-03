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

local hooked = {}
local active, guard, applied = false, false, nil
local hookedApex, apexRequired, sourceCVar = nil, false, false
local sourceGeneration

local function ID() return M.id or "cooldownManager" end

local function Viewer(name)
    local frame = _G[name]
    if type(frame) == "table" and not NS.Safety.IsForbidden(frame) then return frame end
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
    if mode == OFF and Timers.NeedsSources() then return INVISIBLE end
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
local function AlphaHook(viewer, alpha)
    if not active or guard then return end
    if Public(alpha) and alpha == 0 then return end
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
local accessDriver

local function ResumeAccess()
    if NS.IsCombatLocked() then return end
    for item, viewer in pairs(pendingAccess) do
        if CanAccessFrame(item) then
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
    if not next(pendingAccess) then
        accessDriver:UnregisterEvent("PLAYER_REGEN_ENABLED")
        accessDriver:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    end
end

local function DeferAccess(viewer, item)
    if not Public(item) or type(item) ~= "table" then return end
    pendingAccess[item] = viewer
    if not accessDriver then
        accessDriver = CreateFrame("Frame")
        accessDriver:SetScript("OnEvent", ResumeAccess)
    end
    accessDriver:RegisterEvent("PLAYER_REGEN_ENABLED")
    accessDriver:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end

local function AcquireHook(viewer, item)
    if not active then return end
    if NS.IsCombatLocked() or not CanAccessFrame(item) then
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
    for item, viewer in pairs(silenced) do
        if CanAccessFrame(item) then RestoreMouse(viewer, item) else DeferAccess(viewer, item) end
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

local function RestoreAlpha(ctx)
    active = false
    for i = 1, #VIEWERS do
        local viewer = Viewer(VIEWERS[i])
        if viewer then ctx:RestoreProperty(viewer, "SetAlpha") end
    end
    Unmute()
end

------------------------------------------------------------------ takeover
-- Out of combat (Enable/Refresh). Only mode transitions do work.
function Native.Apply()
    if NS.IsCombatLocked() then
        S.Queue(ID())
        return
    end
    local ctx = M.context
    if not ctx then return end
    -- On takeover, restore the player's native setting before saving our
    -- own override. The layout module then follows this Apply.
    if applied == nil then S.RestoreCVar("nativeCooldownVisibility", CVAR) end
    local mode = Native.Mode()
    if mode ~= applied and mode == INVISIBLE then
        active = true
        for i = 1, #VIEWERS do
            local viewer = Viewer(VIEWERS[i])
            if viewer then
                Hook(viewer)
                ctx:Alpha(viewer, 0)
            end
        end
        -- Back from off: the viewers return and re-acquire under the hook.
        if applied == OFF then S.RestoreCVar(ID(), CVAR) end
        for i = 1, #VIEWERS do
            local viewer = Viewer(VIEWERS[i])
            if viewer then Silence(viewer, viewer:GetChildren()) end
        end
    elseif mode ~= applied then
        if applied == INVISIBLE then RestoreAlpha(ctx) end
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
    if required and Timers.NeedsSources() and sourceGeneration ~= Timers.generation then
        sourceGeneration = Timers.generation
        for i = 1, #VIEWERS do
            local viewer = Viewer(VIEWERS[i])
            if viewer then SeedTimerSources(viewer, viewer:GetChildren()) end
        end
    end
end

function Native.Release()
    local ctx = M.context
    if ctx then ctx:RemoveEvent("ADDON_LOADED") end
    if applied == INVISIBLE and ctx then RestoreAlpha(ctx) end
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
    if NS.IsCombatLocked() then return nil end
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
