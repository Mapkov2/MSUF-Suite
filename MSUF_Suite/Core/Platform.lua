local _, Suite = ...
local type = type
local MSUF = assert(_G.MSUF_NS, "MSUF_Suite requires MSUF")

-- MSUF has finalized its saved menu language before this dependent addon runs.
-- Load the optional language addon before any Suite title or binding is captured.
-- It depends on MSUF alone, avoiding a cycle while Suite loads.
local localeAddonName, localeAddonReason
do
    local translated = { deDE = true, esES = true, esMX = true, frFR = true, itIT = true,
        koKR = true, ptBR = true, ruRU = true, zhCN = true, zhTW = true }
    if translated[MSUF.LOCALE or ""] then
        localeAddonName = "MSUF_Suite_Locales"
        local loaded
        loaded, localeAddonReason = C_AddOns.LoadAddOn(localeAddonName)
    end
end

-- Adopt Suite-owned regions at creation, including on hosts without the shared helper.
function Suite.PixelLayoutRegion(region, policy, ...)
    local host = MSUF.PublicGlobals and MSUF.PublicGlobals.MSUF_PixelLayoutRegion
    if host then return host(region, policy, ...) end
    if type(policy) == "string" then return region[policy](region, ...) end
    if policy ~= true and region and region.SetRoundLayoutToNearestPixel
        and not (region.IsProtected and region:IsProtected() and Suite.InCombat()) then
        region:SetRoundLayoutToNearestPixel(true)
    end
    return region
end

-- Fast path for freshly created, childless owned regions (textures, FontStrings, empty frames).
function Suite.PixelLayoutLeaf(region, policy)
    local util = MSUF.Util
    local leaf = util and util.PreparePixelLayoutLeaf
    if leaf then return leaf(region, policy) end
    return Suite.PixelLayoutRegion(region, policy)
end

-- Keep the client's sampling on spell and item art. A fixed tile gets the
-- usual trim. Bars own their zoom and align the whole row in screen pixels.
function Suite.PrepareIconTexture(texture, crop)
    if texture and crop then texture:SetTexCoord(.08, .92, .08, .92) end
    return texture
end

-- Optional when an older Core hosts the Suite. The texture owner alone
-- touches motion regions, including layers created after an idle transition.
function Suite.SetHealthMotionFactor(factor)
    local layers = MSUF.TextureLayer
    if layers and layers.SetHealthMotionFactor then layers.SetHealthMotionFactor(factor) end
end

-- Standalone Suite HUDs use Core's common strata as well as its level.
-- Their owner calls this on creation or settings changes only. Native windows
-- and children with their own ordering policy never enter this path.
function Suite.ApplyHUDLayer(frame, layer, detail)
    local layers = MSUF.UF and MSUF.UF.Layers
    if layers and layers.ApplyHUDLayer then return layers.ApplyHUDLayer(frame, layer, detail) end
    return false
end

-- Only Suite-owned surfaces use the shared 1..30 MSUF layer slots. Auto (-1)
-- preserves their existing levels, including older profiles and clients.
function Suite.ApplyOwnedLayer(frame, layer, detail)
    local layers = MSUF.UF and MSUF.UF.Layers
    if layers and type(layers.ApplyOwnedSurface) == "function" then
        if Suite.IsSecret(layer) then return false end
        return layers.ApplyOwnedSurface(frame, layer == 0 and -1 or layer, detail)
    end
    return false
end

-- The preview translates absolute levels to local coordinates. Its origin
-- is separate from the user's layer value (old profiles use 0 for Auto).
function Suite.LayerOrigin()
    local layers = MSUF.UF and MSUF.UF.Layers
    if layers and layers.ElementLevel then return layers.ElementLevel(0, 0, 0) end
    return 0
end

-- Public level mapping for independently owned child artwork. Auto uses the
-- caller's current parent-relative default, including on older MSUF hosts.
function Suite.OwnedElementLevel(layer, detail)
    if Suite.IsSecret(layer) or type(layer) ~= "number" or layer < 1 then return nil end
    local layers = MSUF.UF and MSUF.UF.Layers
    if layers and type(layers.ElementLevel) == "function" then return layers.ElementLevel(layer, 0, detail) end
end

-- Child artwork stays inside its parent's 32-level slot. On Auto, restore
-- its relative level only after the parent actually returned to legacy mode.
function Suite.ApplyOwnedChildLayer(frame, parent, layer, detail, parentRestored)
    if not (frame and frame.GetFrameLevel and frame.SetFrameLevel and parent and parent.GetFrameLevel) then return false end
    local layers = MSUF.UF and MSUF.UF.Layers
    if not (layers and type(layers.ApplyOwnedSurface) == "function") then return false end
    local wanted
    if Suite.IsSecret(layer) then return false end
    if type(layer) == "number" and layer >= 1 then
        wanted = Suite.OwnedElementLevel(layer, detail)
        if wanted == nil then return false end
    elseif parentRestored then
        wanted = parent:GetFrameLevel() + detail
    else
        return false
    end
    if frame:GetFrameLevel() ~= wanted then
        frame:SetFrameLevel(wanted)
        return true
    end
    return false
end

-- Use the host flavor when available. Forever also loads the Mainline TOC.
local host = type(MSUF.Client) == "table" and MSUF.Client or nil

-- Blizzard_Game only registers Camelot events on Forever.
local function HasForeverMarker()
    local gameEvent = _G.GameEvent
    return type(gameEvent) == "table" and type(gameEvent.RegisterCamelotEvents) == "function"
end

local isMainline, isForever
if host and type(host.Flavor) == "string" then
    isMainline = host.Flavor == "Mainline"
    isForever = host.IsForever == true
else
    -- The marker places Forever whatever project ID the client reports.
    isForever = HasForeverMarker()
    isMainline = isForever or _G.WOW_PROJECT_ID ~= nil and _G.WOW_PROJECT_ID == _G.WOW_PROJECT_MAINLINE
end

local eventValidity = {}
local function SupportsEvent(event)
    if type(event) ~= "string" or event == "" then return false end
    local valid = eventValidity[event]
    if valid ~= nil then return valid end
    valid = C_EventUtils.IsEventValid(event) == true
    eventValidity[event] = valid
    return valid
end

local interface = GetBuildInfo and select(4, GetBuildInfo())
local is1202OrLater = type(interface) == "number" and interface >= 120200
local hasSecrets = type(issecretvalue) == "function"
-- Both secret systems use interface 120200.
local caps = is1202OrLater and hasallsecretcaps and Enum.SecretCapability
Suite.Client = {
    flavor = isForever and "Forever" or isMainline and "Mainline" or "Unknown",
    isMainline = isMainline,
    isForever = isForever,
    modernEquipment = isMainline and not isForever,
    hasSecrets = hasSecrets,
    requiresQuantityTag = is1202OrLater,
    restrictsCooldownViewerItems = is1202OrLater and not caps,
    SecretCaps = caps or nil,
    HasSecretCaps = caps and hasallsecretcaps or nil,
    SupportsEvent = host and type(host.SupportsEvent) == "function" and host.SupportsEvent or SupportsEvent,
}

-- Alpha requires Color. Only secret 0..1 numbers need the native conversion.
if caps then
    local client, ramp = Suite.Client, C_CurveUtil.CreateColorCurve()
    ramp:AddPoint(0, CreateColor(0, 0, 0, 0))
    ramp:AddPoint(1, CreateColor(1, 1, 1, 1))
    local function ScalarColor(value)
        if issecretvalue(value) then return ramp:Evaluate(value).r end
        return value
    end
    client.ScalarColor = ScalarColor
    function client.HealthAlpha(unit, predicted, curve) return ScalarColor(UnitHealthPercent(unit, predicted, curve)) end
    function client.PowerAlpha(unit, power, unmodified, curve) return ScalarColor(UnitPowerPercent(unit, power, unmodified, curve)) end
    function client.DurationAlpha(timer, curve) return ScalarColor(timer:EvaluateRemainingDuration(curve)) end
end

-- Use the host navigation on Forever. Registering addon windows with Blizzard's
-- controls manager taints input and triggers SmartNavigation on every child creation.
local function ForeverGamepadUI()
    local input = _G.InputUtil
    return isForever and input and type(input.IsGamepadUIEnabled) == "function"
        and input.IsGamepadUIEnabled() == true
end

-- Classic MSUF hosts the Suite on Forever; an older host has no navigation.
local function PadNavigation()
    local navigation = isForever and _G.MSUF_PadNavigation or nil
    return type(navigation) == "table" and navigation or nil
end

function Suite.Client.HasControllerNavigation()
    return PadNavigation() ~= nil
end

function Suite.Client.PauseControllerWindow(frame)
    local navigation = PadNavigation()
    if navigation and frame then navigation.Release(frame) end
end

function Suite.Client.ResumeControllerWindow(frame)
    local navigation = PadNavigation()
    if navigation and frame then navigation.Activate(frame) end
end

function Suite.Client.AttachControllerWindow(frame)
    local navigation = PadNavigation()
    if navigation and frame then navigation.Attach(frame) end
end

function Suite.Client.RaiseControllerCursor()
    if not isForever or ForeverGamepadUI() then return end
    if type(_G.CanAutoSetGamePadCursorControl) == "function"
        and type(_G.SetGamePadCursorControl) == "function"
        and CanAutoSetGamePadCursorControl(true)
    then
        SetGamePadCursorControl(true)
    end
end

-- Forever SmartNavigation.lua:929 walks every new frame's parent chain during
-- gamepad navigation. AuraContainerFrameProviders.lua:76 creates buttons with
-- private parents. Delay slot creation until the panel list is empty.
function Suite.Client.AuraBuildBlocked()
    if not Suite.Client.isForever then return false end
    local navigation = SmartNavigation
    local panels = type(navigation) == "table" and navigation.activePanels
    return type(panels) == "table" and panels[1] ~= nil
end

-- Forever removes listed panels in SmartNavigation:RemovePanelInfo, or
-- replaces the list in ResetVars. Wake pending builds after either native
-- call and outside its secure stack. A listed panel has no periodic check.
local waitingBuilds, runningBuilds = {}, {}
local observedNavigation, buildArmed

local function RunWaitingBuilds()
    buildArmed = nil
    if next(waitingBuilds) == nil or Suite.Client.AuraBuildBlocked() then return end
    waitingBuilds, runningBuilds = runningBuilds, waitingBuilds
    for owner, callback in pairs(runningBuilds) do
        runningBuilds[owner] = nil
        Suite.Dispatch(callback, owner)
    end
end

local function WakeAuraBuilds()
    if buildArmed or next(waitingBuilds) == nil or Suite.Client.AuraBuildBlocked() then return end
    buildArmed = true
    C_Timer.After(0, RunWaitingBuilds)
end

function Suite.Client.AfterAuraBuild(owner, callback)
    waitingBuilds[owner] = callback
    local navigation = SmartNavigation
    if navigation ~= observedNavigation and navigation and not Suite.Safety.IsForbidden(navigation) then
        if navigation.RemovePanelInfo then hooksecurefunc(navigation, "RemovePanelInfo", WakeAuraBuilds) end
        if navigation.ResetVars then hooksecurefunc(navigation, "ResetVars", WakeAuraBuilds) end
        observedNavigation = navigation
    end
    WakeAuraBuilds()
end

function Suite.Client.CancelAuraBuild(owner)
    waitingBuilds[owner], runningBuilds[owner] = nil, nil
end

-- Blizzard's Edit Mode feeds every aura container sample auras while it is
-- open (EditModeManager.lua:95 C_UnitAuras.SwitchAuraDataProvider; each
-- container listens for AURA_DATA_PROVIDER_SWITCH, Blizzard_AuraContainer.lua
-- :88-91, :132). On 12.1.5 and Forever a container can keep its real auras
-- (SetEditModePreviewEnabled, Blizzard_ManagedAuraContainer.lua:49-61; the
-- template turns the preview on, Blizzard_CustomAuraContainer.xml:11): true
-- once that is done. 12.1.0 has no such switch (false): there a container
-- shows the samples, which match none of the Suite's spell lists, so its
-- glows, stack colours and cues pause until Edit Mode closes.
function Suite.Client.RealAurasOnly(container)
    if not container.SetEditModePreviewEnabled then return false end
    container:SetEditModePreviewEnabled(false)
    return true
end

-- Which MSUF build hosts the suite, for diagnostics; every integration below
-- probes the capability it needs instead.
Suite.Host = { build = host and "Classic" or "Main" }

function Suite.Client.IsAddOnLoaded(name)
    local loaded, finished = C_AddOns.IsAddOnLoaded(name)
    if finished ~= nil then return finished == true end
    return loaded == true
end

-- A disabled language addon leaves Suite text English without changing MSUF.
local localeAddonLoaded = not localeAddonName or Suite.Client.IsAddOnLoaded(localeAddonName)
Suite.Defaults = {}
Suite.L = localeAddonLoaded and type(MSUF.L) == "table" and MSUF.L or {}
Suite.Safety = {}

-- These delimiters decorate Suite-authored labels. A custom font can lack
-- the middle dot or bullet. Translate the full template before swapping the
-- separator, and insert user data only after this step.
function Suite.PlainSeparators(text)
    return (text:gsub(" · ", " - "):gsub(" • ", " - "))
end

-- A missing or empty translation stays English.
function Suite.Text(english, plainSeparators)
    local value = Suite.L[english]
    local text = type(value) == "string" and value ~= "" and value or english
    if plainSeparators == true then return Suite.PlainSeparators(text) end
    return text
end

-- Statuses and refusal reasons are stored and returned as English text and
-- translated once, where they are shown. A status that names an addon or a
-- module is built here, so its display can translate the English format and
-- fill in the names again.
local statusSources = {}
function Suite.FormatStatus(format, ...)
    local text = format:format(...)
    if not statusSources[text] then statusSources[text] = { format, ... } end
    return text
end

-- A status in the reader's language. translate(english) defaults to
-- Suite.Text; the options pages pass their menu translation.
function Suite.StatusText(text, translate)
    translate = translate or Suite.Text
    local source = statusSources[text]
    if not source then return translate(text) end
    return translate(source[1]):format(unpack(source, 2))
end

------------------------------------------------------------------ secret values
-- Retail and Forever return secret values from many getters in combat. A
-- secret must never be compared, used in arithmetic, used as a table key or
-- passed to tonumber; it may only flow into C sinks such as SetText. These
-- readers live here (always loaded) so the options pages share them with the
-- module runtime (MSUF_Suite_Modules/Runtime.lua aliases them as S.*).
-- The readers below sit on event hot paths (health, damage meter, cooldowns),
-- so each tests the secret flag inline instead of calling Public. The hottest
-- module paths call Suite.IsSecret themselves: on a client with secrets it is
-- the client's issecretvalue, so a test costs one C call and no Lua call.
local IsSecret = hasSecrets and issecretvalue or function() return false end

local function Public(value)
    return not IsSecret(value)
end

-- A readable number: not secret, not NaN.
local function Number(value)
    return not IsSecret(value) and type(value) == "number" and value == value
end

-- A readable number that is also not infinite.
local function Finite(value)
    return not IsSecret(value) and type(value) == "number" and value - value == 0
end

-- Readable text: a non-empty, non-secret string, else nil.
local function PublicFunction(value)
    return not IsSecret(value) and type(value) == "function" and value or nil
end
Suite.PublicFunction = PublicFunction
Suite.HasSecretValues = PublicFunction(hasanysecretvalues)
local function PublicText(value)
    return not IsSecret(value) and type(value) == "string" and value ~= "" and value or nil
end

-- The first result of a client text API as readable text.
local function ReadText(fn, ...)
    return PublicText((fn(...)))
end

Suite.IsSecret, Suite.Public, Suite.Number, Suite.Finite = IsSecret, Public, Number, Finite
Suite.PublicText, Suite.ReadText = PublicText, ReadText

------------------------------------------------------------------ shared media
-- Settings store colors as six hex digits (validated by the controller).
-- Shared by the module runtime (S.RGB), the minimap style and the menu.
function Suite.RGB(hex)
    if type(hex) ~= "string" or #hex ~= 6 then return 1, 1, 1 end
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255,
        (tonumber(hex:sub(3, 4), 16) or 255) / 255,
        (tonumber(hex:sub(5, 6), 16) or 255) / 255
end

-- LibSharedMedia when another addon loaded it, else nil.
function Suite.SharedMedia()
    local stub = _G.LibStub
    return type(stub) == "table" and type(stub.GetLibrary) == "function" and stub:GetLibrary("LibSharedMedia-3.0", true) or nil
end

function Suite.ResolveActionBarMediaBorder(key)
    if not PublicText(key) then return nil end
    if key:find("Interface\\", 1, true) == 1 then return key end
    local media = Suite.SharedMedia()
    return media and PublicText(media:Fetch("border", key, true))
end

-- The preview can draw the configured bar even when the action bar module is disabled.
function Suite.PaintActionBarMediaBorder(record, button, path, config, r, g, b)
    local frame = record.mediaBorderFrame
    if not path then
        if frame then frame:Hide() end
        return
    end
    if not frame then
        frame = Suite.PixelLayoutRegion(CreateFrame("Frame", nil, button, "BackdropTemplate"))
        frame:EnableMouse(false)
        record.mediaBorderFrame = frame
    end
    local level = button:GetFrameLevel()
    if Finite(level) then frame:SetFrameLevel(level + 8) end
    local padding = config.mediaBorderPadding
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", button, "TOPLEFT", -padding, padding)
    frame:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", padding, -padding)
    -- SetBackdrop retains this descriptor. Mutating it in place would make
    -- Blizzard treat the changed material or thickness as already installed.
    local backdrop = record.mediaBackdrop
    if not backdrop or backdrop.edgeFile ~= path or backdrop.edgeSize ~= config.mediaBorderSize then
        backdrop = { edgeFile = path, edgeSize = config.mediaBorderSize }
        Suite.PixelLayoutRegion(frame, "SetBackdrop", backdrop)
        record.mediaBackdrop = backdrop
    end
    frame:SetBackdropBorderColor(r, g, b, 1)
    frame:Show()
end

-- Runtime and previews resolve MSUF/SharedMedia keys. "" delegates to the caller's default.
function Suite.ResolveFont(key)
    if not PublicText(key) then return nil end
    local resolve = _G.MSUF_ResolveFontKeyPath or _G.MSUF_GetFontPathForKey
    local path = type(resolve) == "function" and PublicText(resolve(key))
    if path then return path end
    -- Imported file paths belong to the source client. Even a SetFont probe
    -- can raise on a missing file. Let the host recognize late registrations
    -- on the next font apply without changing the saved selection.
    if key:find("\\", 1, true) or key:find("/", 1, true) then return Suite.GlobalFontPath() end
    local media = Suite.SharedMedia()
    return media and PublicText(media:Fetch("font", key, true)) or nil
end

function Suite.ResolveChatFont(key)
    if key == "__BLIZZARD_CHAT_FONT__" then return nil end
    return Suite.ResolveFont(key) or Suite.GlobalFontPath()
end
-- Texture keys are MSUF/SharedMedia statusbar keys; "" means the caller's default.
function Suite.ResolveTexture(key, fallback)
    if not PublicText(key) then return fallback end
    local resolve = _G.MSUF_ResolveStatusbarTextureKey
    if type(resolve) == "function" then
        local path = PublicText(resolve(key))
        if path then return path end
    end
    if key:find("Interface\\", 1, true) == 1 then return key end
    local media = Suite.SharedMedia()
    return media and PublicText(media:Fetch("statusbar", key, true)) or fallback
end

function Suite.IsCombatLocked()
    return InCombatLockdown() == true
end

-- The client sends PLAYER_REGEN_DISABLED before InCombatLockdown() turns
-- true and PLAYER_REGEN_ENABLED after it turns false. A handler that decides
-- "in combat" while running for one of those events passes the event here.
-- Code that runs inside another PLAYER_REGEN_DISABLED handler without
-- knowing it asks without an event: MSUF Edit Mode closes for combat in its
-- handler, and the modules re-apply right there (S.SetEditMode). The
-- player's combat flag already marks that window as combat starting:
-- Blizzard's own REGEN handlers read UnitAffectingCombat("player")
-- (EditModeActionBarMixin:UpdateVisibility, upstream/live ActionBar.lua),
-- and it is never secret (UnitDocumentation.lua, live and forever).
function Suite.InCombat(event)
    if event == "PLAYER_REGEN_DISABLED" then return true end
    if event == "PLAYER_REGEN_ENABLED" then return false end
    return InCombatLockdown() == true or UnitAffectingCombat("player") == true
end

-- Restricted actions raise ADDON_ACTION_BLOCKED when an addon calls them at
-- the wrong time, and no Lua code can catch that: callers ask first and
-- show Suite.RestrictedNotice() instead. Chat messages are blocked during chat
-- messaging lockdown, which also covers communication-restricted maps such
-- as dungeons and raids.
function Suite.ChatLocked()
    return C_ChatInfo.InChatMessagingLockdown() == true
end

-- Raid markers, countdowns and ready checks (HasRestrictions) are blocked
-- while combat, an encounter, a keystone, a PvP match or a restricted map
-- applies addon restrictions.
local GROUP_ACTION_LIMITS = { "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map" }
function Suite.GroupActionsRestricted()
    if InCombatLockdown() then return true end
    local kinds = Enum.AddOnRestrictionType
    for i = 1, #GROUP_ACTION_LIMITS do
        if C_RestrictedActions.IsAddOnRestrictionActive(kinds[GROUP_ACTION_LIMITS[i]]) then return true end
    end
    return false
end

function Suite.RestrictedNotice()
    return Suite.Text("Blizzard blocks this right now. Try again after combat, the encounter or the keystone.")
end

-- Runs code whose failure must not stop its caller (module callbacks, data
-- ticks, deferred jobs) the way Blizzard's CallbackRegistry runs callbacks:
-- the error is reported to the error handler (BugSack) and the caller goes
-- on. Nothing is swallowed. Returns the results, or nothing after an error.
Suite.Dispatch = securecallfunction

-- Dispatch returns nothing when the call raised. Routing a call through
-- Finish tells the two apart: Dispatch(Suite.Finish, fn, ...) returns true
-- and fn's results, or nothing.
function Suite.Finish(callback, ...)
    return true, callback(...)
end

-- MSUF's own media: the default font and bar texture of Suite surfaces.
Suite.MSUFMedia = {
    font = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Fonts\\Expressway SemiBold.ttf",
    barTexture = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Bars\\MSUF_Lucent_v2.tga",
}

-- The global MSUF Fonts selection is the baseline for Suite-owned text.
-- Resolve it when styling, not at addon load: profile and menu changes may
-- replace the selected face while the Suite is already visible.
function Suite.GlobalFontPath()
    local path = type(_G.MSUF_GetFontPath) == "function" and _G.MSUF_GetFontPath() or nil
    return Public(path) and type(path) == "string" and path ~= ""
        and path or Suite.MSUFMedia.font
end

-- A refused font may leave the previous face in place. Compare normalized paths.
local function FontFileKey(path)
    return (path:gsub("/", "\\"):lower())
end

function Suite.FontFileApplied(fontString, path)
    local current = fontString:GetFont()
    return type(current) == "string" and type(path) == "string" and FontFileKey(current) == FontFileKey(path)
end

function Suite.Safety.IsForbidden(frame)
    if IsSecret(frame) then return true end
    if not frame then return false end
    local check = frame.IsForbidden
    if type(check) ~= "function" then return false end
    if IsSecret(check) then return true end
    local forbidden = check(frame)
    return IsSecret(forbidden) or forbidden == true
end
local function CheckTooltipOwner(owner, hide)
    local tip = GameTooltip
    if Suite.Safety.IsForbidden(tip) or not tip then return false end
    local owned = tip:IsOwned(owner)
    if not Public(owned) or owned ~= true then return false end
    if hide then tip:Hide() end
    return true
end
function Suite.Safety.IsTooltipOwned(owner) return CheckTooltipOwner(owner, false) end
function Suite.Safety.HideOwnedTooltip(owner) CheckTooltipOwner(owner, true) end

-- Some native frames deny addon reads for the current restriction state.
function Suite.Safety.CanAccessFrame(frame)
    if IsSecret(frame) or type(frame) ~= "table" or Suite.Safety.IsForbidden(frame) then return false end
    local check = frame.CanBeAccessedInContext
    if IsSecret(check) then return false end
    if type(check) ~= "function" then return true end
    local allowed = check(frame)
    return not IsSecret(allowed) and allowed == true
end

-- Reads a public member from a native frame or a plain data table.
function Suite.Safety.Field(owner, key)
    if not Public(owner) or type(owner) ~= "table" or not canaccesstable(owner) then return nil end
    if Suite.Safety.IsForbidden(owner) then return nil end
    local value = owner[key]
    if Public(value) then return value end
    return nil
end

-- 12.x geometry getters can return secret anchors that stay writable. A region whose anchoring
-- the client restricts (IsAnchoringRestricted) must not be re-anchored from addon code.
function Suite.Safety.CanAnchor(region)
    if Suite.Safety.IsForbidden(region) or not region then return false end
    local check = region.IsAnchoringRestricted
    if not PublicFunction(check) then return Public(check) end
    local restricted = check(region)
    return not IsSecret(restricted) and not restricted
end

-- HookScript post-hooks securely only a script that has a handler. On a script
-- without one it is SetScript (warcraft.wiki.gg API ScriptRegion HookScript,
-- patch 3.0.8): the callback becomes the frame's own handler, runs inside
-- whatever shows, hides or resizes the frame, and that caller goes on tainted.
-- WoW Forever's bank opens the bags in its OnShow (Gethe forever 733304dd,
-- Mainline/BankFrameTemplates.lua BankFrameBaseMixin:OnShow), then buys the free
-- first tab with the protected C_Bank.PurchaseBankTab (Camelot/BankFrame.lua
-- PurchaseFirstSlot): a bag child with a skin handler made it forbidden.
-- On ordinary frames without a handler, visibility and size follow the
-- corresponding setters. Native action trees keep those methods intact. The
-- callback gets the frame. A repeated call with the same callback (pooled frames
-- renew their hooks on every lease) follows once.
-- shortcut: a later SetParent, a script reset of the followed ancestor and
-- anchor-driven size changes are not followed; hook those where a caller needs them.
local VISIBILITY_METHODS = { "Show", "Hide", "SetShown" }
local SIZE_METHODS = { "SetSize", "SetWidth", "SetHeight" }
local FOLLOWED_SCRIPTS = { OnShow = true, OnHide = true, OnSizeChanged = true }
-- Hooked object -> script, method or visibility group -> relays.
local followers = setmetatable({}, { __mode = "k" })
-- Followed frame -> script -> callbacks, and the frame's last visibility.
local watchers = setmetatable({}, { __mode = "k" })

-- Newer clients also define a seventh container for the keyring.
-- Resolve the names at binding time so absent bags and late loads are safe.
local CONTAINER_NAMES = {}
for index = 1, 7 do CONTAINER_NAMES[index] = "ContainerFrame" .. index end

-- On Forever, BankFrame opens the bags before PurchaseFirstSlot. The
-- spellbook and confirmation dialogs also build controls whose data will
-- later be used by a protected click. Even a secure method hook on an
-- instance can affect that path. Check identity at binding time, including
-- children reached before the skin's dedicated adapters have run.
function Suite.Safety.NativeLayoutRoot(frame)
    if not Suite.Public(frame) or not frame then return false end
    if frame == BankFrame or frame == PlayerSpellsFrame or frame == ContainerFrameCombinedBags
        or frame == StaticPopup1 or frame == StaticPopup2 or frame == StaticPopup3 or frame == StaticPopup4 then
        return true
    end
    for index = 1, #CONTAINER_NAMES do
        if frame == _G[CONTAINER_NAMES[index]] then return true end
    end
    return false
end

local function PreserveMethods(frame)
    for _ = 1, 24 do
        if not Suite.Public(frame) then return true end
        if not frame or frame == UIParent or frame == WorldFrame then return false end
        if Suite.Safety.IsForbidden(frame) or Suite.Safety.NativeLayoutRoot(frame) then return true end
        local layout = frame.layoutType
        if not Suite.Public(layout) or layout == "MenuProxyTemplate" then return true end
        local parent = frame.GetParent
        if not PublicFunction(parent) then return false end
        frame = parent(frame)
    end
    return true
end

local function FanOut(relays)
    return function()
        for index = 1, #relays do relays[index]() end
    end
end

local function Follow(object, key, relay, isScript)
    local byKey = followers[object]
    if not byKey then byKey = {} followers[object] = byKey end
    local relays = byKey[key]
    if not relays then
        relays = {}
        byKey[key] = relays
        local dispatch = FanOut(relays)
        if isScript then
            object:HookScript(key, dispatch)
        elseif key == VISIBILITY_METHODS then
            for index = 1, #key do hooksecurefunc(object, key[index], dispatch) end
        else
            hooksecurefunc(object, key, dispatch)
        end
    end
    relays[#relays + 1] = relay
end

-- Test doubles without GetScript or IsVisible keep the plain post-hook.
local function HasHandler(object, script)
    return object.GetScript == nil or object.IsVisible == nil or object:GetScript(script) ~= nil
end

-- Each callback is its own error boundary, as separate script hooks would be.
local function Notify(frame, callbacks)
    for index = 1, #callbacks do securecallfunction(callbacks[index], frame) end
end

-- Gamepad toggles the bag X and the spellbook size control independently
-- of the window. Only their own visibility edges are needed by the caption.
-- Never extend that exception to the action buttons or their ancestors.
local function CaptionControl(frame)
    local getter = frame.GetParent
    if not PublicFunction(getter) then return false end
    local parent = getter(frame)
    if not Suite.Public(parent) or not parent or Suite.Safety.IsForbidden(parent) then return false end
    if Suite.Safety.NativeLayoutRoot(parent) then
        if parent == StaticPopup1 or parent == StaticPopup2 or parent == StaticPopup3 or parent == StaticPopup4 then return false end
        local close, toggle = parent.CloseButton, parent.MaximizeMinimizeButton
        return Suite.Public(close) and close == frame or Suite.Public(toggle) and toggle == frame
    end
    if not Suite.Safety.CanAccessFrame(PlayerSpellsFrame) then return false end
    local toggle = PlayerSpellsFrame.MaximizeMinimizeButton
    if not Suite.Public(toggle) or toggle ~= parent then return false end
    local small, large = toggle.MinimizeButton, toggle.MaximizeButton
    return Suite.Public(small) and small == frame or Suite.Public(large) and large == frame
end

-- A native handler hears all parent visibility edges. Follow methods only
-- below that handler on ordinary widgets and the caption controls above.
local function FollowVisibility(frame, watcher)
    local visible = frame:IsVisible()
    if not IsSecret(visible) then watcher.visible = visible end
    local function relay()
        local now = frame:IsVisible()
        if IsSecret(now) or now == watcher.visible then return end
        watcher.visible = now
        -- One-sided observers still need the opposite edge for the next show.
        local callbacks = now and watcher.OnShow or watcher.OnHide
        if #callbacks > 0 then Notify(frame, callbacks) end
    end
    local needShow, needHide = true, true
    local passive = PreserveMethods(frame)
    local object = frame
    for _ = 1, 24 do
        if not Suite.Public(object) or not object or Suite.Safety.IsForbidden(object) then return end
        if needShow and HasHandler(object, "OnShow") then
            Follow(object, "OnShow", relay, true)
            needShow = false
        end
        if needHide and HasHandler(object, "OnHide") then
            Follow(object, "OnHide", relay, true)
            needHide = false
        end
        if not (needShow or needHide) then return end
        if not passive or object == frame and CaptionControl(frame) then
            -- All three setters signal the same visibility check. Keep partial
            -- objects on per-method lists even if a missing setter appears later.
            local hooks = followers[object]
            if hooks and hooks[VISIBILITY_METHODS] or
                not (hooks and (hooks.Show or hooks.Hide or hooks.SetShown))
                and object.Show and object.Hide and object.SetShown then
                Follow(object, VISIBILITY_METHODS, relay)
            else
                for index = 1, #VISIBILITY_METHODS do
                    local method = VISIBILITY_METHODS[index]
                    if object[method] then Follow(object, method, relay) end
                end
            end
        end
        if object == UIParent or object == WorldFrame then return end
        local parent = object.GetParent
        if not PublicFunction(parent) then return end
        object = parent(object)
    end
end

local function FollowSize(frame, watcher)
    local function relay() Notify(frame, watcher.OnSizeChanged) end
    for index = 1, #SIZE_METHODS do
        local method = SIZE_METHODS[index]
        if frame[method] then Follow(frame, method, relay) end
    end
end

-- Use this, not frame:HookScript, for OnShow, OnHide and OnSizeChanged of any
-- frame the Suite does not own. owned = true is reserved for callers that
-- proved the target belongs to an addon-owned options surface (MSUF2_Window).
function Suite.Safety.HookScript(frame, script, callback, owned)
    if owned == true or not FOLLOWED_SCRIPTS[script] or HasHandler(frame, script) then
        return frame:HookScript(script, callback)
    end
    local watcher = watchers[frame]
    if not watcher then
        watcher = { OnShow = {}, OnHide = {}, OnSizeChanged = {} }
        watchers[frame] = watcher
    end
    local callbacks = watcher[script]
    for index = 1, #callbacks do
        if callbacks[index] == callback then return end
    end
    if script == "OnSizeChanged" then
        if #callbacks == 0 and not PreserveMethods(frame) then FollowSize(frame, watcher) end
    elseif #watcher.OnShow + #watcher.OnHide == 0 then
        FollowVisibility(frame, watcher)
    end
    callbacks[#callbacks + 1] = callback
end

function Suite.Client.HasAddOn(name)
    return C_AddOns.DoesAddOnExist(name) == true
end

-- Match Blizzard's current-character AddOns checkbox. The GUID argument is
-- used by upstream/live's Blizzard_SharedXMLBase/AddOnUtil.lua; nil means the
-- all-characters list, so avoid it when a player GUID is available.
-- Enum.AddOnEnableState.None is 0 on both clients.
-- Returns true, or false and the reason; a third result, true, tells an AddOn
-- that is not installed at all from one switched off in the AddOns list.
function Suite.Client.AddOnEnabled(name)
    if not Suite.Client.HasAddOn(name) then
        return false, Suite.FormatStatus("Install %s to use this module", name), true
    end
    local guid = UnitGUID("player")
    if not Public(guid) then return false, "AddOn state unavailable in combat" end
    local state = C_AddOns.GetAddOnEnableState(name, guid)
    if type(state) == "number" and state > 0 then return true end
    return false, Suite.FormatStatus("Disabled in Blizzard's AddOns list: %s", name)
end

-- Blizzard's text for a C_AddOns.LoadAddOn failure reason (ADDON_DISABLED,
-- ADDON_MISSING...), as Blizzard's AddOnUtil.lua shows it; the translated
-- fallback when there is no reason.
function Suite.Client.LoadReasonText(reason, fallback)
    local text = type(reason) == "string" and _G["ADDON_" .. reason]
    if type(text) == "string" then return text end
    return tostring(reason or fallback)
end

function Suite.PrintChatMessage(frame, text) frame:AddMessage(text) end
function Suite.Print(message) Suite.PrintChatMessage(DEFAULT_CHAT_FRAME, "MSUF Suite: " .. tostring(message)) end

-- Listeners are configuration-only. Registering one allocates no frame and
-- profile notifications never pass through MapkoSkin's registry. profiles
-- counts the profile notifications, so a listener added later can tell one it missed.
local listeners = {}
Suite.Registry = { profiles = 0 }
function Suite.Registry.AddListener(owner, callback)
    assert(PublicFunction(callback), "profile listener must be callable")
    listeners[owner] = callback
end
function Suite.Registry.RemoveListener(owner)
    listeners[owner] = nil
end
-- One failing listener is reported and does not stop the others.
function Suite.Registry.NotifyListeners(domain, reason)
    if domain == "profile" then Suite.Registry.profiles = Suite.Registry.profiles + 1 end
    local dispatch = Suite.Dispatch
    for owner, callback in pairs(listeners) do dispatch(callback, owner, domain, reason) end
end
function Suite.OnProfileChanged(name)
    Suite.Registry.NotifyListeners("profile", name)
end

-- A missing translation must not suppress setup or any enabled module. On
-- Forever the completed registration, rather than LoadAddOn's result, wins.
if not localeAddonLoaded and localeAddonReason ~= "DISABLED" then
    Suite.Print(Suite.Text("Cannot load %s: %s"):format("MSUF Suite - Locales",
        Suite.Client.LoadReasonText(localeAddonReason, Suite.Text("not installed"))))
end
